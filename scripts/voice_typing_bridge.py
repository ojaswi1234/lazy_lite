#!/usr/bin/env python3
"""
scripts/voice_typing_bridge.py - High-Fidelity Real-Time Voice Typing & Auto-Submit Engine
Captures microphone audio with circular pre-roll buffering, dynamic noise-floor tracking,
software AGC normalization, and low-latency speech recognition via Groq Whisper large-v3-turbo.

Key Features:
- 800ms circular pre-roll buffer with full speech-onset preservation (no clipped consonants).
- Dynamic noise floor tracking with debounced VAD (Voice Activity Detection).
- Native sample-rate fallback with automatic resampling to 16 kHz mono PCM16.
- Software Automatic Gain Control (AGC) peak normalization for faint laptop/desktop mics.
- Groq whisper-large-v3-turbo with persistent HTTP connection pool & local fallback.
- Hallucination & punctuation-only filtering preserving short real answers ("yes"/"no"/"ok").
- Blocking stdin command loop (avoids Windows PeekNamedPipe + buffered readline stalls).
"""

import os
import sys
import json
import time
import io
import wave
import base64
import queue
import threading
import argparse
import collections
import tempfile
from statistics import median
from typing import Optional, Dict, Any, Tuple

# Ensure line-buffered UTF-8 output on Windows
if hasattr(sys.stdout, 'reconfigure'):
    sys.stdout.reconfigure(encoding='utf-8', line_buffering=True)
if hasattr(sys.stderr, 'reconfigure'):
    sys.stderr.reconfigure(encoding='utf-8', line_buffering=True)

_DIAG_PATH = os.path.join(tempfile.gettempdir(), "lite-xl-voice-diagnostics.log")
_DIAG_LOCK = threading.Lock()
_DIAG_LAST_LEVEL = 0.0

def log_diagnostic(event: str, **kwargs):
    payload = {"ts": time.strftime("%Y-%m-%dT%H:%M:%S"), "event": event}
    payload.update(kwargs)
    try:
        with _DIAG_LOCK:
            with open(_DIAG_PATH, "a", encoding="utf-8") as f:
                f.write(json.dumps(payload, ensure_ascii=False) + "\n")
    except Exception:
        pass
def log_event(event: str, **kwargs):
    global _DIAG_LAST_LEVEL
    payload = {"event": event}
    payload.update(kwargs)
    if event != "level" or time.time() - _DIAG_LAST_LEVEL >= 2.0:
        if event == "level": _DIAG_LAST_LEVEL = time.time()
        log_diagnostic(event, **kwargs)
    try:
        sys.stdout.write(json.dumps(payload) + "\n")
        sys.stdout.flush()
    except Exception:
        pass

def load_keys():
    config_dir = os.path.dirname(os.path.abspath(__file__))
    keys_file = os.path.join(config_dir, "ai_api_keys.json")
    keys = {}
    if os.path.exists(keys_file):
        try:
            with open(keys_file, "r", encoding="utf-8") as f:
                keys = json.load(f)
        except Exception:
            keys = {}
    # Normalize string/dict values and fallback to env
    norm = {}
    for k, v in (keys.items() if isinstance(keys, dict) else []):
        if isinstance(v, str):
            norm[k] = v.strip()
        elif isinstance(v, dict):
            norm[k] = str(v.get("api_key") or v.get("key") or "").strip()
    keys = norm
    for k in ["groq", "gemini", "cloudflare"]:
        if not keys.get(k):
            if k == "cloudflare":
                combined = os.environ.get("CLOUDFLARE_WORKERS_AI_KEY", "").strip()
                if combined:
                    keys["cloudflare"] = combined
                else:
                    cf_acct = os.environ.get("CLOUDFLARE_ACCOUNT_ID", "").strip()
                    cf_tok = os.environ.get("CLOUDFLARE_API_TOKEN", "").strip()
                    if cf_acct and cf_tok:
                        keys["cloudflare"] = f"{cf_acct}|{cf_tok}"
            else:
                env_val = os.environ.get(f"{k.upper()}_API_KEY") or os.environ.get("GOOGLE_API_KEY" if k == "gemini" else "")
                if env_val:
                    keys[k] = env_val.strip()
    return keys


def _parse_cloudflare_key(raw: str) -> Tuple[str, str]:
    """Parses Cloudflare Workers AI credentials stored as 'ACCOUNT_ID|API_TOKEN'."""
    val = str(raw or "").strip()
    if "|" not in val:
        return "", ""
    acct_id, token = val.split("|", 1)
    return acct_id.strip(), token.strip()

# -- Voice Capture Engine ------------------------------------------------------
# Strong Whisper silence hallucinations (reject regardless of reported logprob)
HALLUCINATION_PHRASES = {
    "thanks for watching", "thank you for watching", "subscribe",
    "subtitles", "subtitles by", "amara.org", "music", "applause",
    "foreign", "thank you very much for watching", "please subscribe",
    "like and subscribe",
}
# Short conversational phrases that may be real answers ("yes", "no", "ok") or
# brief silence hallucinations; only drop when BOTH short (<1.0s) and uncertain.
NOISE_PHRASES = {
    "you", "thank you", "thanks", "thank you very much", "bye",
    "bye bye", "goodbye", "okay", "ok", "um", "uh", "hmm", "hm", "ah", "oh",
    "so", "yeah", "yes", "no", "am", "the", "a", "i", "...", "please",
    "sorry", "i'm sorry",
}


def _has_alnum(text: str) -> bool:
    return any(ch.isalnum() for ch in (text or ""))


def _resample_pcm16_mono(raw_bytes: bytes, src_rate: int, dst_rate: int = 16000) -> bytes:
    """Lightweight linear resampling from native device sample rate to 16 kHz mono PCM16."""
    if src_rate == dst_rate or not raw_bytes:
        return raw_bytes
    try:
        import numpy as np
        src = np.frombuffer(raw_bytes, dtype=np.int16).astype(np.float32)
        if src.size == 0:
            return raw_bytes
        dst_len = max(1, int(round(src.size * (dst_rate / float(src_rate)))))
        x_src = np.linspace(0.0, 1.0, src.size, endpoint=False)
        x_dst = np.linspace(0.0, 1.0, dst_len, endpoint=False)
        dst = np.interp(x_dst, x_src, src)
        return np.clip(dst, -32768, 32767).astype(np.int16).tobytes()
    except Exception:
        return raw_bytes


def _build_multipart_wav(wav_bytes: bytes, fields: Dict[str, str]):
    """Builds a minimal multipart/form-data body for urllib fallback when httpx is absent."""
    import uuid
    boundary = f"----LiteXLVoice{uuid.uuid4().hex}"
    parts = []
    for k, v in fields.items():
        parts.append(
            f"--{boundary}\r\n"
            f'Content-Disposition: form-data; name="{k}"\r\n\r\n'
            f"{v}\r\n".encode("utf-8")
        )
    parts.append(
        (
            f"--{boundary}\r\n"
            f'Content-Disposition: form-data; name="file"; filename="speech.wav"\r\n'
            f"Content-Type: audio/wav\r\n\r\n"
        ).encode("utf-8")
        + wav_bytes
        + f"\r\n--{boundary}--\r\n".encode("utf-8")
    )
    return b"".join(parts), f"multipart/form-data; boundary={boundary}"


class VoiceEngine:
    def __init__(
        self,
        backend: str = "auto",
        auto_submit: bool = True,
        silence_sec: float = 1.25,
        rms_threshold: Optional[float] = None,
        daemon: bool = False,
    ):
        self.backend_choice = backend
        self.auto_submit = auto_submit
        self.silence_sec = max(0.8, float(silence_sec or 1.25))
        self.user_threshold = rms_threshold
        self.daemon = daemon
        self.running = True
        self.listening_active = not daemon
        self.listen_evt = threading.Event()
        if self.listening_active:
            self.listen_evt.set()
        self.audio_queue = queue.Queue(maxsize=300)
        self.sample_rate = 16000
        self.channels = 1
        self.keys = load_keys()
        self._cf_account_id, self._cf_token = _parse_cloudflare_key(self.keys.get("cloudflare", ""))
        self.active_backend = self._resolve_backend()

        # Reusable HTTP/GenAI clients initialized asynchronously so mic opens without waiting ~1.4s
        self._http_client = None
        self._httpx_unavailable = False
        self.gemini_client = None
        self.local_model = None
        self._silero_sess = None
        self._silero_state = None
        self._silero_ctx = None
        self._silero_rem = None
        self._silero_sr = None
        self._silero_failed = False
        self._vad_engine = "rms"
        self._np = None
        self._init_error = None
        self._last_err_emit = 0.0
        self._speech_seq = 0
        self._pause_gen = 0
        self._reset_pending = False
        self._cf_retry_at = 0.0
        self._interim_inflight = threading.Event()
        self._final_inflight = threading.Event()
        self._pending_final = None
        self._client_ready_evt = threading.Event()
        self.continuous_mode = False
        # Cloud APIs may be rate-limited, but local Whisper benefits from
        # rolling partials because audio capture is already continuous.
        self.interim_enabled = (self.active_backend == "local")
        log_diagnostic("engine_init", backend_choice=self.backend_choice, active_backend=self.active_backend, daemon=self.daemon, auto_submit=self.auto_submit, silence_sec=self.silence_sec, has_cloudflare=bool(self._cf_account_id and self._cf_token), has_groq_key=bool(self.keys.get("groq")), has_gemini_key=bool(self.keys.get("gemini")))
        self._init_clients_fast_check()

    def _resolve_backend(self) -> str:
        has_cf = bool(self._cf_account_id and self._cf_token)
        if self.backend_choice == "cloudflare" or (self.backend_choice == "auto" and has_cf):
            return "cloudflare"
        if self.backend_choice == "groq" or (self.backend_choice == "auto" and self.keys.get("groq")):
            return "groq"
        elif self.backend_choice == "gemini":
            return "gemini"
        elif self.backend_choice == "local":
            return "local"
        return "sapi"

    def _classify_stt_error(self, exc: Exception) -> tuple:
        msg = str(exc).strip() or type(exc).__name__
        low = msg.lower()
        if "401" in low or "403" in low or "invalid api key" in low or "unauthorized" in low or "authentication" in low or "permission" in low:
            return "auth", True, f"STT authentication failed ({self.active_backend}): {msg[:180]}"
        if "429" in low or "rate limit" in low or "quota" in low or "resourceexhausted" in low:
            return "quota", False, f"STT rate limit or quota exceeded ({self.active_backend}): {msg[:180]}"
        if "timeout" in low or "connect" in low or "dns" in low or "network" in low or "socket" in low:
            return "network", False, f"STT network error ({self.active_backend}): {msg[:180]}"
        return "stt", False, f"{self.active_backend.capitalize()} transcription error: {msg[:180]}"

    def _init_clients_fast_check(self):
        if self.active_backend in ("cloudflare", "groq"):
            if self.active_backend == "cloudflare" and not (self._cf_account_id and self._cf_token):
                self._init_error = ("missing_key", "Cloudflare Workers AI credentials missing/invalid. Set 'ACCOUNT_ID|API_TOKEN' under Cloudflare (STT) in /api.")
                self._client_ready_evt.set()
                return
            if self.active_backend == "groq" and not self.keys.get("groq"):
                self._init_error = ("missing_key", "Groq API key not configured for Voice STT. Set it in /api.")
                self._client_ready_evt.set()
                return
            # Defer numpy/onnxruntime/httpx warm thread until AFTER PortAudio initializes
            # inside run() (concurrent Windows native DLL imports deadlock!).
            self._defer_warm_http = True
            return
        elif self.active_backend == "gemini":
            if not self.keys.get("gemini"):
                self._init_error = ("missing_key", "Gemini API key not configured for Voice STT. Set it in /api.")
                self._client_ready_evt.set()
                return
            threading.Thread(target=self._warm_gemini_client, daemon=True).start()
        elif self.active_backend == "local":
            # Defer faster-whisper until PortAudio has initialized. Concurrent
            # native DLL loading causes a 20+ second startup stall on Windows.
            log_diagnostic("local_model_deferred")
        else:
            self._init_error = (
                "missing_key",
                "Speech-to-text requires Cloudflare Workers AI or Groq credentials. Configure one via /api in the AI Sidebar.",
            )
            self._client_ready_evt.set()

    def _warm_http_client(self):
        # Pre-warm numpy, httpx, and bundled Silero VAD off the audio loop so the
        # first utterance never stalls 10+ seconds on cold DLL/module loads.
        try:
            import numpy as np
            self._np = np
        except Exception:
            self._np = None
        self._load_silero_vad()
        try:
            import httpx
            self._http_client = httpx.Client(timeout=20.0)
        except ImportError:
            self._httpx_unavailable = True
        except Exception:
            self._httpx_unavailable = True
        finally:
            self._client_ready_evt.set()

    def _load_silero_vad(self):
        if self._silero_sess is not None or self._silero_failed:
            return
        model_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "silero_vad_16k_op15.onnx")
        if not os.path.exists(model_path) or self._np is None:
            self._silero_failed = True
            return
        try:
            import onnxruntime as ort
            so = ort.SessionOptions()
            so.intra_op_num_threads = 1
            so.inter_op_num_threads = 1
            sess = ort.InferenceSession(model_path, sess_options=so, providers=["CPUExecutionProvider"])
            st = self._np.zeros((2, 1, 128), dtype=self._np.float32)
            ctx = self._np.zeros(64, dtype=self._np.float32)
            rem = self._np.zeros(0, dtype=self._np.float32)
            sr = self._np.array(self.sample_rate, dtype=self._np.int64)
            # Assign session LAST so audio thread never sees a half-initialized Silero state
            self._silero_state = st
            self._silero_ctx = ctx
            self._silero_rem = rem
            self._silero_sr = sr
            self._silero_sess = sess
            self._vad_engine = "silero"
            log_diagnostic("silero_vad_ready", model=os.path.basename(model_path))
        except Exception as exc:
            self._silero_failed = True
            self._vad_engine = "rms"
            log_diagnostic("silero_vad_unavailable", error=str(exc)[:180])

    def _reset_silero_state(self):
        if self._silero_sess is not None and self._np is not None:
            self._silero_state = self._np.zeros((2, 1, 128), dtype=self._np.float32)
            self._silero_ctx = self._np.zeros(64, dtype=self._np.float32)
            self._silero_rem = self._np.zeros(0, dtype=self._np.float32)

    def _silero_speech_prob(self, pcm16_bytes: bytes) -> Optional[float]:
        """Returns peak Silero v5 speech probability (0..1) over an 80ms 16kHz PCM16 chunk.
        Carries over trailing samples so zero frames are dropped between chunks."""
        sess = self._silero_sess
        np = self._np
        if sess is None or np is None or not pcm16_bytes:
            return None
        try:
            arr = np.frombuffer(pcm16_bytes, dtype=np.int16).astype(np.float32) / 32768.0
            rem = self._silero_rem
            if rem is not None and rem.size > 0:
                arr = np.concatenate([rem, arr])
            win = 512
            if arr.size < win:
                self._silero_rem = arr
                return None
            if self._silero_ctx is None or self._silero_ctx.shape[0] != 64:
                self._silero_ctx = np.zeros(64, dtype=np.float32)
            max_p = 0.0
            off = 0
            while off + win <= arr.size:
                chunk_f = arr[off:off + win]
                inp = np.concatenate([self._silero_ctx, chunk_f]).reshape(1, win + 64)
                out, new_state = sess.run(
                    None,
                    {"input": inp, "state": self._silero_state, "sr": self._silero_sr},
                )
                self._silero_state = new_state
                self._silero_ctx = chunk_f[-64:]
                p = float(out[0][0])
                if p > max_p:
                    max_p = p
                off += win
            self._silero_rem = arr[off:]
            return max_p
        except Exception:
            self._silero_failed = True
            self._silero_sess = None
            self._vad_engine = "rms"
            return None

    def _warm_gemini_client(self):
        try:
            from google import genai
            self.gemini_client = genai.Client(api_key=self.keys["gemini"])
        except ImportError as e:
            self._init_error = ("dependency", f"Missing 'google-genai' package for Voice STT: {e}")
        except Exception as e:
            self._init_error = ("auth", f"Failed to init Gemini client: {e}")
        finally:
            self._client_ready_evt.set()

    def _warm_local_model(self):
        """Load one resident, quantized model tuned for an older 8 GB machine."""
        try:
            from faster_whisper import WhisperModel
            # Keep one model/worker resident so repeated voice turns do not
            # duplicate model memory or oversubscribe the old CPU.
            cpu_threads = max(1, min(4, os.cpu_count() or 2))
            self.local_model = WhisperModel(
                "base.en",
                device="cpu",
                compute_type="int8",
                cpu_threads=cpu_threads,
                num_workers=1,
            )
            log_diagnostic("local_model_ready", model="base.en", compute_type="int8", cpu_threads=cpu_threads, workers=1)
        except Exception as e:
            self._init_error = ("dependency", f"Local STT (faster-whisper) failed to load: {e}")
        finally:
            self._client_ready_evt.set()

    def start_listening(self):
        if self._init_error:
            code, msg = self._init_error
            log_event("error", code=code, message=msg, fatal=True)
            return
        self._pause_gen += 1
        self._reset_pending = True
        self._drain_audio_queue()
        self.listening_active = True
        self.listen_evt.set()

    def pause_listening(self):
        self._pause_gen += 1
        self.listening_active = False
        self._reset_pending = True
        if self.daemon:
            self.listen_evt.clear()
        else:
            self.running = False
            self.listen_evt.set()

    def shutdown(self):
        self._pause_gen += 1
        self.listening_active = False
        self.running = False
        self.listen_evt.set()

    def _normalize_audio(self, audio_bytes: bytes) -> bytes:
        """Removes DC offset and applies SNR-safe gain without blasting quiet background noise."""
        try:
            np = self._np
            if np is None:
                import numpy as np
                self._np = np
            samples = np.frombuffer(audio_bytes, dtype=np.int16)
            if len(samples) == 0:
                return audio_bytes
            f = samples.astype(np.float32)
            f = f - float(np.mean(f))
            rms = float(np.sqrt(np.mean(f * f)))
            max_val = float(np.max(np.abs(f)))
            # Only boost genuine speech signals; avoid amplifying faint room hiss by 4.5x
            if rms > 180.0 and 650.0 <= max_val < 20000.0:
                gain = min(2.8, 22000.0 / max_val)
                boosted = np.clip(f * gain, -32768, 32767).astype(np.int16)
                return boosted.tobytes()
            return np.clip(f, -32768, 32767).astype(np.int16).tobytes()
        except Exception:
            pass
        return audio_bytes

    def _parse_whisper_verbose(self, data: Any, duration_sec: float, voiced_sec: Optional[float] = None) -> Tuple[str, bool]:
        """Filters Whisper verbose_json output using segment no_speech_prob / logprob / compression."""
        if not isinstance(data, dict):
            txt = str(data or "").strip()
            return txt, (len(txt.split()) < 2)

        raw_text = str(data.get("text") or "").strip()
        segments = data.get("segments")
        uncertain = False

        if isinstance(segments, list) and len(segments) > 0:
            kept_parts = []
            min_logprob = 0.0
            max_nosp = 0.0
            for seg in segments:
                if not isinstance(seg, dict):
                    continue
                stext = str(seg.get("text") or "").strip()
                if not stext:
                    continue
                try:
                    nosp = float(seg.get("no_speech_prob", 0.0) or 0.0)
                except (TypeError, ValueError):
                    nosp = 0.0
                try:
                    logprob = float(seg.get("avg_logprob", -0.2) or -0.2)
                except (TypeError, ValueError):
                    logprob = -0.2
                try:
                    comp = float(seg.get("compression_ratio", 1.0) or 1.0)
                except (TypeError, ValueError):
                    comp = 1.0

                if nosp > 0.72:
                    continue
                if nosp > 0.52 and logprob < -0.55:
                    continue
                if comp > 2.4 or logprob < -1.15:
                    continue
                kept_parts.append(stext)
                if logprob < min_logprob:
                    min_logprob = logprob
                if nosp > max_nosp:
                    max_nosp = nosp

            if not kept_parts:
                return "", True
            raw_text = " ".join(kept_parts).strip()
            if min_logprob < -0.75 or (max_nosp > 0.45 and len(raw_text.split()) <= 2):
                uncertain = True

        cleaned = raw_text.strip(" \t\r\n\"'")
        if not _has_alnum(cleaned):
            return "", True
        if cleaned.endswith("...") and len(cleaned) <= 12:
            return "", True
        norm_cmp = cleaned.rstrip(".!?,;:").lower()
        if norm_cmp in HALLUCINATION_PHRASES:
            return "", True
        # Only reject short conversational phrases when BOTH tiny AND low-confidence -
        # use voiced speech duration (excludes silence gaps) so fan noise hallucinations
        # like "Thank you." over 4s of silence are caught accurately.
        eff_dur = voiced_sec if (voiced_sec is not None and voiced_sec > 0) else duration_sec
        if norm_cmp in NOISE_PHRASES and eff_dur < 1.5 and (uncertain or duration_sec > eff_dur * 2.0):
            return "", True
        if len(cleaned) < 2:
            return "", True
        return cleaned, uncertain

    def _ensure_warm_http_started(self):
        if getattr(self, "_defer_warm_http", False):
            self._defer_warm_http = False
            threading.Thread(target=self._warm_http_client, daemon=True).start()

    def _post_cloudflare_whisper(self, wav_bytes: bytes) -> dict:
        self._ensure_warm_http_started()
        self._client_ready_evt.wait(timeout=5.0)
        started = time.monotonic()
        log_diagnostic("transcription_request", backend="cloudflare", bytes=len(wav_bytes))
        url = f"https://api.cloudflare.com/client/v4/accounts/{self._cf_account_id}/ai/run/@cf/openai/whisper-large-v3-turbo"
        headers = {
            "Authorization": f"Bearer {self._cf_token}",
            "Content-Type": "application/json",
        }
        payload = {
            "audio": base64.b64encode(wav_bytes).decode("ascii"),
            "language": "en",
        }
        raw_body = None
        if self._http_client is not None and not self._httpx_unavailable:
            resp = self._http_client.post(url, headers=headers, json=payload)
            log_diagnostic("transcription_response", backend="cloudflare", status=resp.status_code, elapsed_ms=round((time.monotonic() - started) * 1000))
            if resp.status_code != 200:
                raise RuntimeError(f"HTTP {resp.status_code}: {resp.text[:180]}")
            raw_body = resp.json()
        else:
            import urllib.request
            import urllib.error
            data_bytes = json.dumps(payload).encode("utf-8")
            req = urllib.request.Request(url, data=data_bytes, headers=headers, method="POST")
            try:
                with urllib.request.urlopen(req, timeout=15.0) as r:
                    body_txt = r.read().decode("utf-8", errors="replace")
                    log_diagnostic("transcription_response", backend="cloudflare", transport="urllib", status=getattr(r, "status", 200), elapsed_ms=round((time.monotonic() - started) * 1000))
                    raw_body = json.loads(body_txt)
            except urllib.error.HTTPError as he:
                err_body = he.read().decode("utf-8", errors="replace")
                log_diagnostic("transcription_response", backend="cloudflare", transport="urllib", status=he.code, elapsed_ms=round((time.monotonic() - started) * 1000))
                raise RuntimeError(f"HTTP {he.code}: {err_body[:180]}")

        if not isinstance(raw_body, dict) or raw_body.get("success") is False:
            errs = raw_body.get("errors") if isinstance(raw_body, dict) else None
            raise RuntimeError(f"Cloudflare AI error: {str(errs or raw_body)[:180]}")
        res = raw_body.get("result")
        return res if isinstance(res, dict) else {"text": str(res or "")}

    def _post_groq_whisper(self, wav_bytes: bytes) -> dict:
        self._ensure_warm_http_started()
        self._client_ready_evt.wait(timeout=5.0)
        started = time.monotonic()
        log_diagnostic("transcription_request", backend="groq", bytes=len(wav_bytes))
        url = "https://api.groq.com/openai/v1/audio/transcriptions"
        headers = {"Authorization": f"Bearer {self.keys['groq']}"}
        form_fields = {
            "model": "whisper-large-v3-turbo",
            "response_format": "verbose_json",
            "temperature": "0.0",
            "language": "en",
        }
        if self._http_client is not None and not self._httpx_unavailable:
            resp = self._http_client.post(
                url,
                headers=headers,
                data=form_fields,
                files={"file": ("speech.wav", wav_bytes, "audio/wav")},
            )
            log_diagnostic("transcription_response", backend="groq", status=resp.status_code, elapsed_ms=round((time.monotonic() - started) * 1000))
            if resp.status_code != 200:
                raise RuntimeError(f"HTTP {resp.status_code}: {resp.text[:180]}")
            return resp.json()

        import urllib.request
        import urllib.error

        body, ctype = _build_multipart_wav(wav_bytes, form_fields)
        req_headers = dict(headers)
        req_headers["Content-Type"] = ctype
        req = urllib.request.Request(url, data=body, headers=req_headers, method="POST")
        try:
            with urllib.request.urlopen(req, timeout=15.0) as r:
                body_txt = r.read().decode("utf-8", errors="replace")
                log_diagnostic("transcription_response", backend="groq", transport="urllib", status=getattr(r, "status", 200), elapsed_ms=round((time.monotonic() - started) * 1000))
                return json.loads(body_txt)
        except urllib.error.HTTPError as he:
            err_body = he.read().decode("utf-8", errors="replace")
            log_diagnostic("transcription_response", backend="groq", transport="urllib", status=he.code, elapsed_ms=round((time.monotonic() - started) * 1000))
            raise RuntimeError(f"HTTP {he.code}: {err_body[:180]}")

    def transcribe_audio_chunk(self, audio_bytes: bytes, is_interim: bool = False, voiced_sec: Optional[float] = None) -> Tuple[str, bool]:
        """Transcribes PCM 16-bit audio bytes and returns (text, uncertain)."""
        if not audio_bytes or len(audio_bytes) < 6400:  # Less than 0.2s
            return "", True

        duration_sec = len(audio_bytes) / float(self.sample_rate * 2)
        proc_bytes = self._normalize_audio(audio_bytes)

        # Allow automatic recovery back to Cloudflare after temporary cooldown
        if (
            self.active_backend == "groq"
            and self.backend_choice == "auto"
            and self._cf_account_id and self._cf_token
            and self._cf_retry_at > 0 and time.time() >= self._cf_retry_at
        ):
            self._cf_retry_at = 0.0
            self.active_backend = "cloudflare"

        # Backend 0: Cloudflare Workers AI (@cf/openai/whisper-large-v3-turbo, ~3.5 hrs/day free, 720 RPM)
        if self.active_backend == "cloudflare":
            try:
                wav_buffer = io.BytesIO()
                with wave.open(wav_buffer, 'wb') as wf:
                    wf.setnchannels(self.channels)
                    wf.setsampwidth(2)
                    wf.setframerate(self.sample_rate)
                    wf.writeframes(proc_bytes)
                data = self._post_cloudflare_whisper(wav_buffer.getvalue())
                return self._parse_whisper_verbose(data, duration_sec, voiced_sec=voiced_sec)
            except Exception as e:
                log_diagnostic("transcription_error", backend="cloudflare", error_type=type(e).__name__, message=str(e)[:240])
                code, fatal, msg = self._classify_stt_error(e)
                now = time.time()
                has_groq = bool(self.keys.get("groq"))
                if has_groq:
                    # Seamless fallback to Groq without spamming a scary error banner; retry CF in 5 min
                    self.active_backend = "groq"
                    self._cf_retry_at = 0.0 if fatal else (now + 300.0)
                    self._init_error = None
                    log_event("status", state="stt_fallback", backend="groq", reason=code)
                else:
                    if fatal or not is_interim or (now - self._last_err_emit >= 4.0):
                        self._last_err_emit = now
                        log_event("error", code=code, message=msg, fatal=bool(fatal))
                    if fatal:
                        self.shutdown()
                    else:
                        log_event("status", state="listening")
                    return "", True
                if self.active_backend != "groq":
                    return "", True

        # Backend 1: Groq Whisper large-v3-turbo via persistent HTTP multipart connection
        if self.active_backend == "groq":
            try:
                wav_buffer = io.BytesIO()
                with wave.open(wav_buffer, 'wb') as wf:
                    wf.setnchannels(self.channels)
                    wf.setsampwidth(2)
                    wf.setframerate(self.sample_rate)
                    wf.writeframes(proc_bytes)
                data = self._post_groq_whisper(wav_buffer.getvalue())
                return self._parse_whisper_verbose(data, duration_sec, voiced_sec=voiced_sec)
            except Exception as e:
                log_diagnostic("transcription_error", backend=self.active_backend, error_type=type(e).__name__, message=str(e)[:240])
                code, fatal, msg = self._classify_stt_error(e)
                now = time.time()
                if fatal or not is_interim or (now - self._last_err_emit >= 4.0):
                    self._last_err_emit = now
                    log_event("error", code=code, message=msg, fatal=fatal)
                # Auto-fallback: Groq quota/network failure -> already-loaded local model (if any).
                if code in ("quota", "network", "stt") and not fatal:
                    if self.local_model is not None:
                        self.active_backend = "local"
                        self._client_ready_evt.set()
                        log_event("status", state="stt_fallback", backend="local")
                    else:
                        # Avoid blocking/freezing the audio loop with a surprise CPU model load
                        # during a transient Groq hiccup; report error and stay alive for retry.
                        log_event("status", state="listening")
                        return "", True
                if fatal:
                    self.shutdown()
                    return "", True
                if self.active_backend == "local":
                    pass  # fall through to local branch below
                else:
                    return "", True

        # Backend 2: Gemini (also used as auto-fallback when Groq fails)
        if self.active_backend == "gemini":
            self._client_ready_evt.wait(timeout=5.0)
            if self._init_error:
                code, msg = self._init_error
                log_event("error", code=code, message=msg, fatal=True)
                self.shutdown()
                return "", True
            try:
                from google.genai import types
                wav_buffer = io.BytesIO()
                with wave.open(wav_buffer, 'wb') as wf:
                    wf.setnchannels(self.channels)
                    wf.setsampwidth(2)
                    wf.setframerate(self.sample_rate)
                    wf.writeframes(proc_bytes)
                wav_bytes = wav_buffer.getvalue()

                resp = self.gemini_client.models.generate_content(
                    model="gemini-2.5-flash",
                    contents=[
                        types.Part.from_bytes(data=wav_bytes, mime_type="audio/wav"),
                        "Transcribe the spoken audio verbatim in English. Return ONLY the transcribed text with no extra commentary or markdown formatting."
                    ]
                )
                text = resp.text.strip() if resp and resp.text else ""
                cleaned = text.strip(" \t\r\n\"'")
                if not _has_alnum(cleaned):
                    return "", True
                norm_cmp = cleaned.rstrip(".!?,;:").lower()
                if norm_cmp in HALLUCINATION_PHRASES:
                    return "", True
                if norm_cmp in NOISE_PHRASES and duration_sec < 1.8:
                    return "", True
                return cleaned, (len(cleaned) < 2)
            except Exception as e:
                log_diagnostic("transcription_error", backend=self.active_backend, error_type=type(e).__name__, message=str(e)[:240])
                code, fatal, msg = self._classify_stt_error(e)
                now = time.time()
                if fatal or not is_interim or (now - self._last_err_emit >= 4.0):
                    self._last_err_emit = now
                    log_event("error", code=code, message=msg, fatal=fatal)
                if fatal:
                    self.shutdown()
                return "", True

        # Backend 3: Local faster-whisper (zero API cost, works offline)
        if self.active_backend == "local":
            # Load lazily after capture/VAD has finished the first utterance.
            # This keeps the audio callback responsive on older machines.
            if self.local_model is None and not self._init_error:
                log_diagnostic("local_model_lazy_load_start")
                self._warm_local_model()
                log_diagnostic("local_model_lazy_load_done", loaded=self.local_model is not None, init_error=bool(self._init_error))
            self._client_ready_evt.wait(timeout=30.0)
            if self._init_error:
                code, msg = self._init_error
                log_event("error", code=code, message=msg, fatal=True)
                self.shutdown()
                return "", True
            if self.local_model is None:
                return "", True
            try:
                # faster-whisper accepts numpy float32 arrays directly
                import numpy as np
                samples = np.frombuffer(proc_bytes, dtype=np.int16).astype(np.float32) / 32768.0
                # Reject room noise before Whisper can turn it into a short
                # hallucination. Normal speech is well above this level.
                rms = float(np.sqrt(np.mean(samples * samples))) if samples.size else 0.0
                if rms < 0.004:
                    log_diagnostic("local_low_energy_filtered", rms=round(rms, 5), duration_sec=round(duration_sec, 2))
                    return "", True
                segments, _info = self.local_model.transcribe(
                    samples,
                    language="en",
                    beam_size=(1 if is_interim else 2),
                    best_of=(1 if is_interim else 2),
                    temperature=0.0,
                    vad_filter=False,
                    no_speech_threshold=0.6,
                    log_prob_threshold=-1.0,
                    compression_ratio_threshold=2.4,
                    condition_on_previous_text=False,
                )
                text = " ".join(seg.text for seg in segments).strip()
                cleaned = text.strip(" \t\r\n\"'")
                if not _has_alnum(cleaned):
                    return "", True
                # Whisper can hallucinate a short filler repeatedly on silence
                # (for example: "Oh. Oh. Oh."). Do not send that as a prompt.
                words = [w.strip(".!?,;:").lower() for w in cleaned.split()]
                # Silence may decode as the same short phrase repeatedly
                # (for example: "I love it. I love it."). Reject that pattern.
                repeated = False
                max_phrase = min(6, len(words) // 3)
                for phrase_len in range(1, max_phrase + 1):
                    if len(words) % phrase_len == 0:
                        repeats = len(words) // phrase_len
                        if repeats >= 3 and words == words[:phrase_len] * repeats:
                            repeated = True
                            break
                if repeated:
                    log_diagnostic("local_hallucination_filtered", words=len(words), token=" ".join(words[:6])[:48])
                    return "", True
                norm_cmp = cleaned.rstrip(".!?,;:").lower()
                if norm_cmp in HALLUCINATION_PHRASES:
                    return "", True
                if norm_cmp in NOISE_PHRASES and duration_sec < 1.0:
                    return "", True
                return cleaned, (len(cleaned) < 2)
            except Exception as e:
                log_diagnostic("transcription_error", backend="local", error_type=type(e).__name__, message=str(e)[:240])
                return "", True

        return "", True

    def _drain_audio_queue(self):
        while not self.audio_queue.empty():
            try:
                self.audio_queue.get_nowait()
            except queue.Empty:
                break

    def run(self):
        log_diagnostic("run_enter")
        if self._init_error:
            code, msg = self._init_error
            log_event("error", code=code, message=msg, fatal=True)
            return

        try:
            log_diagnostic("before_sounddevice_import")
            import sounddevice as sd
            log_diagnostic("after_sounddevice_import")
            from array import array
            import math
            log_diagnostic("dependencies_ok", sounddevice=getattr(sd, "__version__", "unknown"), rms_engine="array_math")
        except ImportError as e:
            log_event("error", code="dependency", message=f"Missing sounddevice or numpy: {e}", fatal=True)
            return

        try:
            log_diagnostic("before_query_devices")
            input_device = sd.query_devices(kind="input")
            log_diagnostic("after_query_devices")
            log_diagnostic("input_device", name=str(input_device.get("name", ""))[:120], max_input_channels=input_device.get("max_input_channels"), default_samplerate=input_device.get("default_samplerate"))
        except Exception as e:
            log_event("error", code="audio", message=f"No microphone input device available: {e}", fatal=True)
            return

        # PortAudio MUST NEVER share concurrent DLL imports with numpy/onnxruntime/httpx
        # on Windows (deadlocks or freezes Pa_StartStream for 15+ seconds).
        # Warm everything sequentially on the main thread right BEFORE opening the stream.
        if getattr(self, "_defer_warm_http", False):
            self._defer_warm_http = False
            self._warm_http_client()

        # Keep microphone capture independent from Whisper model loading.
        # The model is loaded on the first completed utterance, preventing
        # native DLL initialization from starving the PortAudio callback.
        chunk_duration = 0.08  # 80ms chunks (1280 samples at 16kHz)
        chunk_samples = int(self.sample_rate * chunk_duration)

        def audio_callback(indata, frames, time_info, status):
            if self.running and self.listening_active:
                try:
                    self.audio_queue.put_nowait(bytes(indata))
                except queue.Full:
                    try:
                        self.audio_queue.get_nowait()
                        self.audio_queue.put_nowait(bytes(indata))
                    except Exception:
                        pass

        if self.daemon:
            log_event("daemon_ready", backend=self.active_backend)

        while self.running:
            self.listen_evt.wait(timeout=0.2)
            if not self.running:
                break
            if not self.listening_active:
                continue

            self._drain_audio_queue()
            capture_rate = self.sample_rate
            try:
                stream = sd.RawInputStream(
                    samplerate=capture_rate,
                    blocksize=int(capture_rate * chunk_duration),
                    channels=self.channels,
                    dtype='int16',
                    callback=audio_callback
                )
            except Exception as first_err:
                native_rate = int(input_device.get("default_samplerate") or 48000)
                if native_rate != capture_rate:
                    try:
                        capture_rate = native_rate
                        stream = sd.RawInputStream(
                            samplerate=capture_rate,
                            blocksize=int(capture_rate * chunk_duration),
                            channels=self.channels,
                            dtype='int16',
                            callback=audio_callback
                        )
                        log_diagnostic("mic_native_rate_fallback", requested=self.sample_rate, capture_rate=capture_rate, first_error=str(first_err)[:160])
                    except Exception as e:
                        log_diagnostic("transcription_error", backend=self.active_backend, error_type=type(e).__name__, message=str(e)[:240])
                        log_event("error", code="audio", message=f"Failed to open microphone: {e}", fatal=True)
                        if self.daemon:
                            self.pause_listening()
                            continue
                        return
                else:
                    log_diagnostic("transcription_error", backend=self.active_backend, error_type=type(first_err).__name__, message=str(first_err)[:240])
                    log_event("error", code="audio", message=f"Failed to open microphone: {first_err}", fatal=True)
                    if self.daemon:
                        self.pause_listening()
                        continue
                    return

            # Fast live ambient calibration using initial frames while pre-roll already records
            noise_floor = 280.0
            calib_vals = []
            active_threshold = float(self.user_threshold) if self.user_threshold is not None else 180.0

            log_event("ready", backend=self.active_backend, threshold=round(active_threshold, 1), auto_submit=self.auto_submit, sample_rate=self.sample_rate, capture_rate=capture_rate, channels=self.channels)

            pre_roll_buffer = collections.deque(maxlen=10)
            speech_buffer = bytearray()
            speaking = False
            consecutive_sound_frames = 0
            voiced_frames = 0
            silence_start = None
            last_interim_time = 0.0
            last_level_emit = 0.0

            with stream:
                # Stream stays OPEN for the whole daemon lifetime - pause only gates
                # processing, never closes/reopens the device (kills reinit latency,
                # clipped onsets and noise-floor recalibration every turn).
                while self.running:
                    try:
                        chunk = self.audio_queue.get(timeout=0.08)
                    except queue.Empty:
                        continue

                    # Paused: drop audio silently, keep stream hot.
                    # Reset VAD state so a mid-speech pause doesn't leak stale
                    # buffer/pre-roll audio into the next utterance.
                    if not self.listening_active:
                        if speaking or self._reset_pending:
                            speaking = False
                            speech_buffer = bytearray()
                            consecutive_sound_frames = 0
                            voiced_frames = 0
                            silence_start = None
                            self._speech_seq += 1
                            self._reset_silero_state()
                            self._reset_pending = False
                        pre_roll_buffer.clear()
                        continue

                    if self._reset_pending:
                        self._reset_pending = False
                        speaking = False
                        speech_buffer = bytearray()
                        pre_roll_buffer.clear()
                        consecutive_sound_frames = 0
                        voiced_frames = 0
                        silence_start = None
                        self._reset_silero_state()

                    if capture_rate != self.sample_rate:
                        chunk = _resample_pcm16_mono(chunk, capture_rate, self.sample_rate)

                    samples = array("h")
                    samples.frombytes(chunk)
                    if len(samples) == 0:
                        continue

                    mean_sample = sum(samples) / len(samples)
                    rms = math.sqrt(sum((sample - mean_sample) ** 2 for sample in samples) / len(samples))

                    # Ambient noise calibration (~400ms), ignoring dead-zero startup frames
                    # and obvious immediate speech bursts so the threshold never locks high/low.
                    if len(calib_vals) < 5 and self.user_threshold is None:
                        if rms >= 1.0 and not (not calib_vals and rms > 900.0):
                            calib_vals.append(rms)
                            ordered = sorted(calib_vals)
                            noise_floor = float(ordered[len(ordered) // 3])
                            active_threshold = max(140.0, min(700.0, noise_floor + max(70.0, noise_floor * 0.35)))

                    now = time.time()
                    if now - last_level_emit >= 0.2:
                        last_level_emit = now
                        log_event("level", rms=round(rms, 1), speaking=speaking)

                    if not speaking and consecutive_sound_frames == 0 and rms < active_threshold * 0.95:
                        noise_floor = 0.95 * noise_floor + 0.05 * rms
                        if self.user_threshold is None:
                            active_threshold = max(140.0, min(700.0, noise_floor + max(70.0, noise_floor * 0.35)))

                    # Primary neural Silero VAD (immune to steady room fan/desk noise);
                    # falls back cleanly to RMS hysteresis if ONNX is unavailable.
                    speech_prob = self._silero_speech_prob(chunk) if self.user_threshold is None else None
                    if speech_prob is not None:
                        prob_thr = 0.45 if not speaking else 0.28
                        is_sound = (speech_prob >= prob_thr) and (rms >= 90.0)
                    else:
                        trigger_lvl = active_threshold if not speaking else (active_threshold * 0.80)
                        is_sound = (rms > trigger_lvl)

                    if is_sound:
                        consecutive_sound_frames += 1
                        if not speaking:
                            # Always retain onset frames (including frames 1 & 2 before VAD triggers)
                            # so initial consonants/syllables are never dropped.
                            pre_roll_buffer.append(chunk)
                            if consecutive_sound_frames >= 3:
                                speaking = True
                                self._speech_seq += 1
                                voiced_frames = consecutive_sound_frames
                                silence_start = None
                                speech_buffer = bytearray()
                                for p_chunk in pre_roll_buffer:
                                    speech_buffer.extend(p_chunk)
                                pre_roll_buffer.clear()
                                log_event("status", state="speaking")
                        else:
                            voiced_frames += 1
                            speech_buffer.extend(chunk)
                            silence_start = None

                            speech_duration = len(speech_buffer) / float(self.sample_rate * 2)
                            interim_gap = 1.2 if self.continuous_mode else 1.0
                            if self.interim_enabled and self.local_model is not None and speech_duration > 0.8 and (now - last_interim_time > interim_gap) and not self._interim_inflight.is_set():
                                last_interim_time = now
                                seq_snap = self._speech_seq
                                self._interim_inflight.set()
                                # Cap rolling local windows at 2.5s to bound CPU work while preserving
                                # enough context for phrase recognition.
                                max_interim_bytes = int(self.sample_rate * 2 * 2.5)
                                sub_bytes = bytes(speech_buffer[-max_interim_bytes:] if len(speech_buffer) > max_interim_bytes else speech_buffer)

                                def run_interim(b, s_seq):
                                    try:
                                        t, _ = self.transcribe_audio_chunk(b, is_interim=True)
                                        if t and self.running and self.listening_active and speaking and self._speech_seq == s_seq:
                                            log_event("interim", text=t)
                                    finally:
                                        self._interim_inflight.clear()

                                threading.Thread(target=run_interim, args=(sub_bytes, seq_snap), daemon=True).start()
                    else:
                        consecutive_sound_frames = 0
                        if not speaking:
                            pre_roll_buffer.append(chunk)
                        else:
                            speech_buffer.extend(chunk)
                            if silence_start is None:
                                silence_start = now
                            else:
                                elapsed_silence = now - silence_start
                                speech_duration = len(speech_buffer) / float(self.sample_rate * 2)
                                # Continuous/interview mode: allow natural thinking pauses (1.35s)
                                # without chopping answers in half mid-sentence.
                                if self.continuous_mode:
                                    needed_silence = 1.15 if speech_duration <= 1.2 else 1.35
                                else:
                                    needed_silence = self.silence_sec if speech_duration > 1.2 else max(self.silence_sec, 1.1)

                                if elapsed_silence >= needed_silence:
                                    speaking = False
                                    self._speech_seq += 1
                                    silence_start = None
                                    v_count = voiced_frames
                                    voiced_frames = 0

                                    # Reject spurious transient bursts with < 4 voiced frames before hitting network
                                    if v_count < 4:
                                        speech_buffer = bytearray()
                                        pre_roll_buffer.clear()
                                        log_event("status", state="listening")
                                        continue

                                    log_event("status", state="processing", voiced_frames=v_count, duration_sec=round(len(speech_buffer) / float(self.sample_rate * 2), 2), threshold=round(active_threshold, 1))
                                    # Trim excess trailing silence beyond ~0.35s so Whisper has clean audio bounds
                                    trailing_keep = int(self.sample_rate * 2 * max(0.0, needed_silence - 0.35))
                                    if len(speech_buffer) > trailing_keep + 6400 and trailing_keep > 0:
                                        final_bytes = bytes(speech_buffer[:-trailing_keep])
                                    else:
                                        final_bytes = bytes(speech_buffer)
                                    speech_buffer = bytearray()
                                    pre_roll_buffer.clear()

                                    voiced_sec = round(v_count * chunk_duration, 2)
                                    log_diagnostic("vad_final", vad=self._vad_engine, voiced_frames=v_count, voiced_sec=voiced_sec, bytes=len(final_bytes), duration_sec=round(len(final_bytes) / float(self.sample_rate * 2), 2), threshold=round(active_threshold, 1))
                                    self._reset_silero_state()

                                    # Run cloud/local transcription off the audio loop so queue draining,
                                    # level events, and PAUSE/QUIT stay instantaneously responsive.
                                    # Queue at most 1 follow-up utterance instead of silently dropping it.
                                    job = (final_bytes, v_count, voiced_sec, bool(self.auto_submit), self._pause_gen)
                                    if not self._final_inflight.is_set():
                                        self._final_inflight.set()

                                        def _run_final_loop(first_job):
                                            cur = first_job
                                            try:
                                                while cur is not None:
                                                    fb, vc, vs, auto_sub_flag, pgen = cur
                                                    cur = None
                                                    final_text, uncertain = self.transcribe_audio_chunk(fb, is_interim=False, voiced_sec=vs)
                                                    log_diagnostic("transcription_result", has_text=bool(final_text and final_text.strip()), uncertain=uncertain, text_length=len(final_text or ""))
                                                    if final_text and len(final_text.strip()) >= 2:
                                                        allow_submit = bool(auto_sub_flag and not uncertain and vc >= 3)
                                                        log_event(
                                                            "final",
                                                            text=final_text,
                                                            auto_submit=allow_submit,
                                                            uncertain=(not allow_submit and auto_sub_flag),
                                                            voiced_sec=vs,
                                                        )
                                                    elif self.listening_active and self._pause_gen == pgen:
                                                        log_event("status", state="listening")
                                                    if self._pending_final is not None:
                                                        cur = self._pending_final
                                                        self._pending_final = None
                                            finally:
                                                self._final_inflight.clear()

                                        threading.Thread(target=_run_final_loop, args=(job,), daemon=True).start()
                                    else:
                                        self._pending_final = job

            log_event("status", state="paused" if self.daemon else "stopped")

        try:
            if self._http_client is not None:
                self._http_client.close()
        except Exception:
            pass

def _apply_stdin_command(engine: VoiceEngine, cmd: str) -> bool:
    """Apply one bridge command. Returns False when the process should exit."""
    if cmd in ("LISTEN", "START"):
        engine.start_listening()
    elif cmd in ("PAUSE", "STOP"):
        engine.pause_listening()
    elif cmd == "AUTO_SUBMIT_ON":
        engine.auto_submit = True
    elif cmd == "AUTO_SUBMIT_OFF":
        engine.auto_submit = False
    elif cmd == "CONTINUOUS_ON":
        engine.continuous_mode = True
    elif cmd == "CONTINUOUS_OFF":
        engine.continuous_mode = False
    elif cmd.startswith("THRESHOLD "):
        try:
            engine.user_threshold = float(cmd.split(None, 1)[1])
            log_event("status", state="threshold_set", value=engine.user_threshold)
        except Exception:
            pass
    elif cmd in ("QUIT", "EXIT", "KILL"):
        engine.shutdown()
        return False
    return True


def stdin_watchdog(engine: VoiceEngine):
    """Read newline commands until the parent closes stdin.

    Blocking readline() is required. Lite XL's process:write sends
    AUTO_SUBMIT_* and LISTEN in a single write. PeekNamedPipe + readline()
    consumes the first line and leaves the rest in the Python buffer, where
    later peeks cannot see it, so LISTEN never starts the microphone.
    """
    while engine.running:
        try:
            line = sys.stdin.readline()
        except Exception as exc:
            log_diagnostic("stdin_error", error_type=type(exc).__name__, message=str(exc)[:200])
            engine.shutdown()
            break
        if not line:
            log_diagnostic("stdin_eof")
            engine.shutdown()
            break
        cmd = line.strip().upper()
        if not cmd:
            continue
        log_diagnostic("stdin_cmd", cmd=cmd[:48])
        if not _apply_stdin_command(engine, cmd):
            break

# -- Entrypoint ----------------------------------------------------------------
def main():
    parser = argparse.ArgumentParser(description="Lite XL Real-Time Voice Typing Engine")
    parser.add_argument("--backend", type=str, default="auto", choices=["auto", "cloudflare", "groq", "gemini", "local", "sapi"])
    parser.add_argument("--no-auto-submit", action="store_true", help="Disable auto-submit on silence")
    parser.add_argument("--silence", type=float, default=1.25, help="Seconds of silence before auto-submitting")
    parser.add_argument("--threshold", type=float, default=None, help="RMS audio volume threshold")
    parser.add_argument("--daemon", action="store_true", help="Keep warm in memory between LISTEN/PAUSE sessions")
    parser.add_argument("--test", action="store_true", help="Run a quick 3-second recording test")

    args = parser.parse_args()

    engine = VoiceEngine(
        backend=args.backend,
        auto_submit=not args.no_auto_submit,
        silence_sec=args.silence,
        rms_threshold=args.threshold,
        daemon=args.daemon,
    )

    if args.test:
        if engine._init_error:
            print(f"Init error ({engine._init_error[0]}): {engine._init_error[1]}")
            return
        print("Testing 3 seconds of voice capture & transcription...")
        try:
            import sounddevice as sd
            rec = sd.rec(int(3.0 * engine.sample_rate), samplerate=engine.sample_rate, channels=engine.channels, dtype='int16')
            sd.wait()
            raw = rec.tobytes()
            res, unc = engine.transcribe_audio_chunk(raw)
            print("Transcribed result:", res, f"(uncertain={unc})")
        except Exception as e:
            print(f"Mic test failed: {e}")
        return

    # Pre-warm audio & ML modules on the main thread BEFORE starting stdin_watchdog
    # so Windows pipe ReadFile + concurrent native DLL loads never stall/deadlock startup.
    if getattr(engine, "_defer_warm_http", False):
        try:
            import sounddevice as _sd  # noqa: F401
            _sd.query_devices(kind="input")
        except Exception:
            pass
        engine._defer_warm_http = False
        engine._warm_http_client()

    w_thread = threading.Thread(target=stdin_watchdog, args=(engine,), daemon=True)
    w_thread.start()

    log_diagnostic("main_before_run")

    # Keep unexpected runtime failures on the same JSONL channel as normal
    # bridge events. Lite XL otherwise sees only the unhelpful exit code.
    try:
        engine.run()
    except Exception as exc:
        log_event("error", code="runtime", message=f"Voice STT bridge crashed: {type(exc).__name__}: {exc}", fatal=True)
        raise

if __name__ == "__main__":
    main()
