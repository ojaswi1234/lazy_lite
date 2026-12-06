#!/usr/bin/env python3
"""
Private Presenter Console for Lite XL PPTX Viewer.
Runs as an isolated OS window with Windows WDA_EXCLUDEFROMCAPTURE (0x11)
so Speaker Notes remain completely hidden from screen shares (Zoom/Meet/Teams/OBS)
and recordings, while also supporting dual-display and optional LAN Phone Companion
mode for in-person single-screen/mirrored-projector presentations.
"""

import argparse
import ctypes
import ctypes.wintypes
import html
import http.server
import json
import os
import queue
import socket
import socketserver
import sys
import threading
import time
import tkinter as tk
from tkinter import font as tkfont

WDA_MONITOR = 0x00000001
WDA_EXCLUDEFROMCAPTURE = 0x00000011

PRESENTER_HTML = """<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1">
<title>Private Presenter Notes</title>
<style>
  :root { color-scheme: dark; }
  body { margin: 0; background: #0f1218; color: #ebf0f5; font-family: -apple-system, Segoe UI, Roboto, sans-serif; display: flex; flex-direction: column; min-height: 100vh; }
  header { padding: 12px 16px; background: #161b24; border-bottom: 1px solid #2a3342; display: flex; justify-content: space-between; align-items: center; }
  .badge { font-size: 13px; font-weight: 700; color: #5eb3ff; }
  .timer { font-variant-numeric: tabular-nums; font-size: 14px; color: #9aa7b8; }
  main { flex: 1; padding: 16px; display: flex; flex-direction: column; gap: 12px; }
  .title { font-size: 18px; font-weight: 700; color: #ffffff; }
  .notes { flex: 1; background: #161b24; border: 1px solid #2a3342; border-radius: 10px; padding: 16px; font-size: 18px; line-height: 1.55; white-space: pre-wrap; overflow-y: auto; }
  .next { font-size: 13px; color: #9aa7b8; background: #131720; border: 1px solid #232b38; border-radius: 8px; padding: 10px 12px; }
  footer { padding: 12px 16px; background: #161b24; border-top: 1px solid #2a3342; display: grid; grid-template-columns: 1fr 1fr 1fr; gap: 10px; }
  button { background: #222a36; color: #eef3f8; border: 1px solid #354154; border-radius: 8px; padding: 14px 8px; font-size: 16px; font-weight: 600; cursor: pointer; }
  button.primary { background: #1d6fd6; border-color: #3f91f7; color: #fff; }
  button:active { transform: scale(0.98); }
</style>
</head>
<body>
<header>
  <span class="badge" id="slideCounter">Slide 1 / 1</span>
  <span class="timer" id="timer">00:00</span>
</header>
<main>
  <div class="title" id="slideTitle">Presentation</div>
  <div class="notes" id="notesBox">No speaker notes recorded for this slide.</div>
  <div class="next" id="nextInfo">Next: —</div>
</main>
<footer>
  <button onclick="sendCmd('prev')">&larr; Prev</button>
  <button onclick="sendCmd('blank')">Blank</button>
  <button class="primary" onclick="sendCmd('next')">Next &rarr;</button>
</footer>
<script>
let lastVer = -1;
function fmtTime(sec) {
  sec = Math.max(0, Math.floor(sec || 0));
  const m = String(Math.floor(sec / 60)).padStart(2, '0');
  const s = String(sec % 60).padStart(2, '0');
  return m + ':' + s;
}
async function poll() {
  try {
    const r = await fetch('/state?v=' + lastVer);
    if (r.ok) {
      const d = await r.json();
      if (d.ver !== lastVer) {
        lastVer = d.ver;
        document.getElementById('slideCounter').textContent = `Slide ${d.slide} / ${d.total}` + (d.blank ? ' (BLANK)' : '');
        document.getElementById('slideTitle').textContent = d.title || `Slide ${d.slide}`;
        const n = (d.notes || '').trim();
        document.getElementById('notesBox').textContent = n || 'No speaker notes recorded for this slide.';
        document.getElementById('nextInfo').textContent = d.next_title ? ('Next: ' + d.next_title) : 'End of presentation';
      }
      document.getElementById('timer').textContent = fmtTime(d.elapsed);
    }
  } catch (e) {}
}
async function sendCmd(cmd) {
  try {
    await fetch('/cmd', {
      method: 'POST',
      headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({cmd})
    });
    setTimeout(poll, 120);
  } catch (e) {}
}
setInterval(poll, 350);
poll();
</script>
</body>
</html>
"""


def get_lan_ip():
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.settimeout(0.3)
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
        s.close()
        if ip and not ip.startswith("127."):
            return ip
    except Exception:
        pass
    try:
        return socket.gethostbyname(socket.gethostname())
    except Exception:
        return "127.0.0.1"


def apply_capture_protection(tk_root):
    """Apply Windows WDA_EXCLUDEFROMCAPTURE so screen-share / OBS cannot capture this window."""
    if sys.platform != "win32":
        return "unsupported", "Non-Windows OS"
    try:
        u32 = ctypes.windll.user32
        tk_root.update_idletasks()
        inner_hwnd = tk_root.winfo_id()
        hwnd = u32.GetParent(inner_hwnd) or inner_hwnd
        ok = u32.SetWindowDisplayAffinity(ctypes.wintypes.HWND(hwnd), ctypes.wintypes.DWORD(WDA_EXCLUDEFROMCAPTURE))
        if ok:
            return "capture_hidden", "Hidden from screen share & capture"
        ok_mon = u32.SetWindowDisplayAffinity(ctypes.wintypes.HWND(hwnd), ctypes.wintypes.DWORD(WDA_MONITOR))
        if ok_mon:
            return "monitor_hidden", "Blackened in screen share (WDA_MONITOR)"
        return "failed", f"Win32 error {ctypes.GetLastError()}"
    except Exception as e:
        return "failed", str(e)


class SharedPresenterState:
    def __init__(self, send_fn):
        self.lock = threading.Lock()
        self.ver = 1
        self.slide = 1
        self.total = 1
        self.title = "Presentation"
        self.notes = ""
        self.next_title = ""
        self.blank = False
        self.deck_notes = {}
        self.deck_titles = {}
        self.start_ts = time.time()
        self.paused_elapsed = 0.0
        self.timer_running = True
        self.send_fn = send_fn

    def elapsed_sec(self):
        with self.lock:
            if self.timer_running:
                return self.paused_elapsed + (time.time() - self.start_ts)
            return self.paused_elapsed

    def toggle_timer(self):
        with self.lock:
            if self.timer_running:
                self.paused_elapsed += time.time() - self.start_ts
                self.timer_running = False
            else:
                self.start_ts = time.time()
                self.timer_running = True

    def reset_timer(self):
        with self.lock:
            self.paused_elapsed = 0.0
            self.start_ts = time.time()

    def load_pptx_deck(self, pptx_path):
        if not pptx_path or not os.path.exists(pptx_path):
            return
        try:
            from pptx import Presentation
            prs = Presentation(pptx_path)
            notes_map = {}
            titles_map = {}
            for idx, slide in enumerate(prs.slides, start=1):
                title_txt = ""
                try:
                    if slide.shapes.title and slide.shapes.title.text:
                        title_txt = slide.shapes.title.text.strip().splitlines()[0][:80]
                except Exception:
                    pass
                titles_map[idx] = title_txt or f"Slide {idx}"
                n_txt = ""
                try:
                    if slide.has_notes_slide and slide.notes_slide.notes_text_frame:
                        n_txt = slide.notes_slide.notes_text_frame.text.strip()
                except Exception:
                    pass
                notes_map[idx] = n_txt
            with self.lock:
                self.deck_notes = notes_map
                self.deck_titles = titles_map
                if self.total <= 1 and len(notes_map) > 0:
                    self.total = len(notes_map)
                if not self.notes and self.slide in notes_map:
                    self.notes = notes_map[self.slide]
                if not self.next_title and (self.slide + 1) in titles_map:
                    self.next_title = titles_map[self.slide + 1]
                self.ver += 1
        except Exception:
            pass

    def update_from_event(self, evt):
        with self.lock:
            self.slide = int(evt.get("slide") or self.slide)
            self.total = max(1, int(evt.get("total") or self.total))
            t = evt.get("title")
            self.title = t if t else self.deck_titles.get(self.slide, f"Slide {self.slide}")
            n = evt.get("notes")
            if n is not None and n != "":
                self.notes = str(n)
                self.deck_notes[self.slide] = self.notes
            else:
                self.notes = self.deck_notes.get(self.slide, "")
            nt = evt.get("next_title")
            if nt:
                self.next_title = str(nt)
            elif self.slide < self.total:
                self.next_title = self.deck_titles.get(self.slide + 1, f"Slide {self.slide + 1}")
            else:
                self.next_title = ""
            if "blank" in evt:
                self.blank = bool(evt["blank"])
            self.ver += 1

    def snapshot(self):
        with self.lock:
            el = self.paused_elapsed + (time.time() - self.start_ts if self.timer_running else 0.0)
            return {
                "ver": self.ver,
                "slide": self.slide,
                "total": self.total,
                "title": self.title,
                "notes": self.notes,
                "next_title": self.next_title,
                "blank": self.blank,
                "elapsed": el,
            }


class CompanionHTTPServer:
    def __init__(self, state):
        self.state = state
        self.server = None
        self.thread = None
        self.url = None

    def start(self):
        if self.server is not None:
            return self.url
        state_ref = self.state

        class Handler(http.server.BaseHTTPRequestHandler):
            def log_message(self, format, *args):
                return

            def do_GET(self):
                if self.path.startswith("/state"):
                    payload = json.dumps(state_ref.snapshot()).encode("utf-8")
                    self.send_response(200)
                    self.send_header("Content-Type", "application/json; charset=utf-8")
                    self.send_header("Cache-Control", "no-store")
                    self.send_header("Content-Length", str(len(payload)))
                    self.end_headers()
                    self.wfile.write(payload)
                else:
                    body = PRESENTER_HTML.encode("utf-8")
                    self.send_response(200)
                    self.send_header("Content-Type", "text/html; charset=utf-8")
                    self.send_header("Content-Length", str(len(body)))
                    self.end_headers()
                    self.wfile.write(body)

            def do_POST(self):
                if self.path.startswith("/cmd"):
                    length = int(self.headers.get("Content-Length") or 0)
                    raw = self.rfile.read(min(length, 4096)) if length > 0 else b"{}"
                    try:
                        data = json.loads(raw.decode("utf-8"))
                        cmd = data.get("cmd")
                        if cmd in ("next", "prev", "blank", "goto"):
                            state_ref.send_fn(data)
                    except Exception:
                        pass
                    self.send_response(200)
                    self.send_header("Content-Type", "application/json")
                    self.end_headers()
                    self.wfile.write(b'{"ok":true}')
                else:
                    self.send_response(404)
                    self.end_headers()

        class ThreadingHTTP(socketserver.ThreadingMixIn, http.server.HTTPServer):
            daemon_threads = True

        self.server = ThreadingHTTP(("0.0.0.0", 0), Handler)
        port = self.server.server_address[1]
        self.url = f"http://{get_lan_ip()}:{port}/"
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        return self.url

    def stop(self):
        if self.server is not None:
            try:
                self.server.shutdown()
                self.server.server_close()
            except Exception:
                pass
            self.server = None
            self.url = None


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--pptx", default="")
    parser.add_argument("--slide", type=int, default=1)
    parser.add_argument("--total", type=int, default=1)
    args = parser.parse_args()

    out_lock = threading.Lock()

    def send_to_lua(obj):
        with out_lock:
            try:
                sys.stdout.write(json.dumps(obj) + "\n")
                sys.stdout.flush()
            except Exception:
                pass

    state = SharedPresenterState(send_to_lua)
    state.slide = max(1, args.slide)
    state.total = max(1, args.total)

    if args.pptx:
        threading.Thread(target=state.load_pptx_deck, args=(args.pptx,), daemon=True).start()

    inbox = queue.Queue()

    def stdin_reader():
        for raw in sys.stdin:
            line = raw.strip()
            if not line:
                continue
            try:
                msg = json.loads(line)
                inbox.put(msg)
            except Exception:
                pass
        inbox.put({"event": "quit"})

    threading.Thread(target=stdin_reader, daemon=True).start()

    companion = CompanionHTTPServer(state)

    root = tk.Tk()
    root.title("Private Presenter Notes")
    root.configure(bg="#11151c")
    root.geometry("680x440+60+60")
    root.minsize(420, 260)

    is_topmost = tk.BooleanVar(value=True)
    root.attributes("-topmost", True)
    try:
        root.attributes("-alpha", 0.96)
    except Exception:
        pass

    # Header bar
    hdr = tk.Frame(root, bg="#181e29", padx=12, pady=8)
    hdr.pack(fill="x")

    prot_lbl = tk.Label(
        hdr, text="Applying Capture Shield...", bg="#1e3a2b", fg="#7ce3a1",
        font=("Segoe UI", 9, "bold"), padx=8, pady=3
    )
    prot_lbl.pack(side="left")

    slide_lbl = tk.Label(
        hdr, text=f"  Slide {state.slide} / {state.total}",
        bg="#181e29", fg="#64a8ff", font=("Segoe UI", 11, "bold")
    )
    slide_lbl.pack(side="left", padx=(8, 0))

    timer_lbl = tk.Label(
        hdr, text="00:00", bg="#181e29", fg="#e6edf3", font=("Consolas", 12, "bold")
    )
    timer_lbl.pack(side="right", padx=(8, 0))

    def on_reset_timer():
        state.reset_timer()
        timer_lbl.config(text="00:00")

    tk.Button(
        hdr, text="Reset", command=on_reset_timer, bg="#222a38", fg="#9fb0c4",
        relief="flat", padx=7, pady=2, font=("Segoe UI", 8)
    ).pack(side="right", padx=3)

    tk.Button(
        hdr, text="Pause/Go", command=state.toggle_timer, bg="#222a38", fg="#9fb0c4",
        relief="flat", padx=7, pady=2, font=("Segoe UI", 8)
    ).pack(side="right", padx=3)

    def toggle_pin():
        cur = not is_topmost.get()
        is_topmost.set(cur)
        root.attributes("-topmost", cur)
        pin_btn.config(
            text="Pin: ON" if cur else "Pin: OFF",
            bg="#1d4d8f" if cur else "#222a38",
            fg="#ffffff" if cur else "#9fb0c4",
        )

    pin_btn = tk.Button(
        hdr, text="Pin: ON", command=toggle_pin, bg="#1d4d8f", fg="#ffffff",
        relief="flat", padx=8, pady=2, font=("Segoe UI", 8, "bold")
    )
    pin_btn.pack(side="right", padx=3)

    # Secondary bar (Slide title + font size + phone link)
    sub = tk.Frame(root, bg="#141922", padx=12, pady=6)
    sub.pack(fill="x")

    title_lbl = tk.Label(
        sub, text="Speaker Notes", bg="#141922", fg="#eef3f8",
        font=("Segoe UI", 11, "bold"), anchor="w"
    )
    title_lbl.pack(side="left", fill="x", expand=True)

    notes_font_size = [15]
    notes_font = tkfont.Font(family="Segoe UI", size=notes_font_size[0])

    def adj_font(delta):
        notes_font_size[0] = max(10, min(32, notes_font_size[0] + delta))
        notes_font.configure(size=notes_font_size[0])

    phone_bar = tk.Frame(root, bg="#15202e", padx=12, pady=5)
    phone_url_var = tk.StringVar(value="")

    phone_entry = tk.Label(
        phone_bar, textvariable=phone_url_var, bg="#15202e", fg="#7cc4ff",
        font=("Consolas", 9, "bold"), anchor="w"
    )
    phone_entry.pack(side="left", fill="x", expand=True)

    def copy_phone_url():
        u = phone_url_var.get().replace("Phone URL: ", "")
        if u:
            root.clipboard_clear()
            root.clipboard_append(u)

    tk.Button(
        phone_bar, text="Copy URL", command=copy_phone_url, bg="#1f344d", fg="#ffffff",
        relief="flat", padx=8, pady=2, font=("Segoe UI", 8)
    ).pack(side="right")

    phone_active = [False]

    def toggle_phone():
        if not phone_active[0]:
            url = companion.start()
            phone_active[0] = True
            phone_url_var.set("Phone URL: " + url + "  (Open on phone over same Wi-Fi)")
            phone_bar.pack(fill="x", after=sub)
            phone_btn.config(text="Phone: ON", bg="#1f6d4a", fg="#ffffff")
            send_to_lua({"event": "phone_url", "url": url})
        else:
            companion.stop()
            phone_active[0] = False
            phone_bar.pack_forget()
            phone_btn.config(text="Phone Sync", bg="#222a38", fg="#b8c4d4")

    phone_btn = tk.Button(
        sub, text="Phone Sync", command=toggle_phone, bg="#222a38", fg="#b8c4d4",
        relief="flat", padx=8, pady=2, font=("Segoe UI", 8, "bold")
    )
    phone_btn.pack(side="right", padx=3)

    tk.Button(
        sub, text="A+", command=lambda: adj_font(2), bg="#222a38", fg="#d2dce8",
        relief="flat", padx=7, pady=2, font=("Segoe UI", 9, "bold")
    ).pack(side="right", padx=2)
    tk.Button(
        sub, text="A-", command=lambda: adj_font(-2), bg="#222a38", fg="#d2dce8",
        relief="flat", padx=7, pady=2, font=("Segoe UI", 9, "bold")
    ).pack(side="right", padx=2)

    # Notes text area
    body = tk.Frame(root, bg="#11151c", padx=12, pady=8)
    body.pack(fill="both", expand=True)

    txt = tk.Text(
        body, wrap="word", bg="#161b24", fg="#f0f4f8", insertbackground="#ffffff",
        font=notes_font, relief="flat", padx=14, pady=12, highlightthickness=1,
        highlightbackground="#283244", state="disabled"
    )
    sb = tk.Scrollbar(body, command=txt.yview)
    txt.configure(yscrollcommand=sb.set)
    sb.pack(side="right", fill="y")
    txt.pack(side="left", fill="both", expand=True)

    # Next slide + nav footer
    ftr = tk.Frame(root, bg="#181e29", padx=12, pady=8)
    ftr.pack(fill="x")

    next_lbl = tk.Label(
        ftr, text="Next: —", bg="#181e29", fg="#8d9db2",
        font=("Segoe UI", 9), anchor="w"
    )
    next_lbl.pack(side="left", fill="x", expand=True)

    def emit_cmd(cmd_name):
        send_to_lua({"event": "cmd", "cmd": cmd_name})

    tk.Button(
        ftr, text="Close Notes", command=lambda: on_close(), bg="#2b2329", fg="#f09a9a",
        relief="flat", padx=10, pady=5, font=("Segoe UI", 9)
    ).pack(side="right", padx=3)
    tk.Button(
        ftr, text="Next >", command=lambda: emit_cmd("next"), bg="#1d6fd6", fg="#ffffff",
        relief="flat", padx=14, pady=5, font=("Segoe UI", 9, "bold")
    ).pack(side="right", padx=3)
    tk.Button(
        ftr, text="Blank", command=lambda: emit_cmd("blank"), bg="#242d3c", fg="#d0dae6",
        relief="flat", padx=10, pady=5, font=("Segoe UI", 9)
    ).pack(side="right", padx=3)
    tk.Button(
        ftr, text="< Prev", command=lambda: emit_cmd("prev"), bg="#242d3c", fg="#eef3f8",
        relief="flat", padx=12, pady=5, font=("Segoe UI", 9, "bold")
    ).pack(side="right", padx=3)

    # Keyboard shortcuts when presenter window has focus
    root.bind("<Right>", lambda e: emit_cmd("next"))
    root.bind("<space>", lambda e: emit_cmd("next"))
    root.bind("<Next>", lambda e: emit_cmd("next"))
    root.bind("<Left>", lambda e: emit_cmd("prev"))
    root.bind("<BackSpace>", lambda e: emit_cmd("prev"))
    root.bind("<Prior>", lambda e: emit_cmd("prev"))
    root.bind("b", lambda e: emit_cmd("blank"))
    root.bind("B", lambda e: emit_cmd("blank"))
    root.bind("<Escape>", lambda e: on_close())

    last_rendered_ver = [-1]

    def refresh_ui():
        snap = state.snapshot()
        if snap["ver"] != last_rendered_ver[0]:
            last_rendered_ver[0] = snap["ver"]
            blank_tag = " [BLANK]" if snap["blank"] else ""
            slide_lbl.config(text=f"  Slide {snap['slide']} / {snap['total']}{blank_tag}")
            title_lbl.config(text=snap["title"] or f"Slide {snap['slide']}")
            nt = snap["next_title"]
            next_lbl.config(text=("Next: " + nt) if nt else "End of deck")

            raw_notes = (snap["notes"] or "").strip()
            display_notes = raw_notes if raw_notes else "No speaker notes recorded for this slide."
            txt.configure(state="normal", fg="#f0f4f8" if raw_notes else "#6e7c90")
            txt.delete("1.0", "end")
            txt.insert("1.0", display_notes)
            txt.configure(state="disabled")

        el = int(max(0, snap["elapsed"]))
        timer_lbl.config(text=f"{el // 60:02d}:{el % 60:02d}")

    def on_close():
        send_to_lua({"event": "closed"})
        companion.stop()
        try:
            root.destroy()
        except Exception:
            pass

    root.protocol("WM_DELETE_WINDOW", on_close)

    # Apply Win32 capture protection once window handle is mapped
    def init_protection():
        mode, desc = apply_capture_protection(root)
        if mode == "capture_hidden":
            prot_lbl.config(text="HIDDEN FROM CAPTURE", bg="#19422b", fg="#79eb9f")
        elif mode == "monitor_hidden":
            prot_lbl.config(text="BLACKENED IN SHARE", bg="#3d3518", fg="#ffd666")
        else:
            prot_lbl.config(text="WINDOW MODE (SHARE SLIDES WINDOW ONLY)", bg="#4a2323", fg="#ff9999")
        send_to_lua({"event": "ready", "protection": mode, "detail": desc})

    root.after(80, init_protection)

    def tick():
        should_quit = False
        while True:
            try:
                msg = inbox.get_nowait()
            except queue.Empty:
                break
            ev = msg.get("event")
            if ev == "quit":
                should_quit = True
                break
            elif ev == "state":
                state.update_from_event(msg)
            elif ev == "phone_toggle":
                toggle_phone()
        if should_quit:
            companion.stop()
            try:
                root.destroy()
            except Exception:
                pass
            return
        refresh_ui()
        root.after(80, tick)

    root.after(80, tick)
    root.mainloop()


if __name__ == "__main__":
    main()
