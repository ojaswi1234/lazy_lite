-- plugins/ag_modules/ag_voice_helpers.lua
-- Pure, lightweight voice/TTS/stall helper module extracted from antigravity_sidebar.lua.
-- Zero UI globals or side effects so it can be unit-tested independently.

local M = {}

local FILLER_WORDS = {
  um = true, uh = true, er = true, erm = true, ah = true, eh = true,
  mm = true, hmm = true, hm = true, ["you know"] = true, ["i mean"] = true,
}

function M.clean_fillers(t)
  if not t or #t == 0 then return t end
  local orig = t
  local trailing = t:match("([%.!?,;:]+)%s*$") or ""
  t = t:gsub("[%s%.!?,;:]+$", "")
  local words = {}
  for w in t:gmatch("%S+") do table.insert(words, w) end
  local out = {}
  local i = 1
  local function norm(w)
    return w:lower():gsub("[^%a%s]", " "):gsub("%s+", " "):gsub("^%s*(.-)%s*$", "%1")
  end
  while i <= #words do
    local lw = norm(words[i])
    if FILLER_WORDS[lw] then
      i = i + 1
    elseif i < #words and FILLER_WORDS[norm(words[i] .. " " .. words[i + 1])] then
      i = i + 2
    else
      table.insert(out, words[i])
      i = i + 1
    end
  end
  local cleaned = table.concat(out, " ")
  if #cleaned:gsub("%s", "") == 0 then return orig end
  return cleaned .. trailing
end

function M.filter_tts_text(text)
  if not text or text == "" then return "" end
  local s = tostring(text)
  s = s:gsub("[^\n]*[Aa]uto%-switched[^\n]*\n?", "")
  s = s:gsub("[^\n]*endpoint degraded[^\n]*\n?", "")
  s = s:gsub("%*%([^%)]*%)%*", "")
  s = s:gsub("<details[^>]*>.-</details>", "")
  s = s:gsub("<summary[^>]*>.-</summary>", "")
  s = s:gsub("<details[^>]*>.-$", "")
  s = s:gsub("[^\n]*%[STATUS[^\n]*\n?", "")
  s = s:gsub("[^\n]*[Rr]unning %d+ team agents[^\n]*\n?", "")
  s = s:gsub("[^\n]*^%s*[%*#]*%s*Team Swarm:[^\n]*\n?", "")
  s = s:gsub("%[LITEXL:[^%]]*%]", "")
  s = s:gsub("%[LITEXL:[^\n]*$", "")
  s = s:gsub("%[IMAGE_GEN:[^%]]*%]", "")
  s = s:gsub("%[AGENT%]%s*", ""):gsub("%[MCP%]%s*", ""):gsub("%[INFO%]%s*", ""):gsub("%[WARNING%]%s*", ""):gsub("%[DIAGNOSTIC%]%s*", "")
  s = s:gsub("%[APPROVE%]", ""):gsub("%[REJECT%]", "")
  s = s:gsub("%[HITL_APPROVAL_REQUIRED%]", "")
  s = s:gsub("%[START_CODING[^%]]*%]", "")
  s = s:gsub("%[END_CODING%]", "")
  s = s:gsub("%[TUTOR_BOARD[^%]]*%][%s%S]-%[/TUTOR_BOARD%]", "")
  s = s:gsub("%[TUTOR_BOARD[^%]]*%][%s%S]-$", "")
  s = s:gsub("```[%s%S]-```", " ")
  s = s:gsub("```[%s%S]-$", " ")
  s = s:gsub("%*%*([^%*]+)%*%*", "%1")
  s = s:gsub("%*([^%*]+)%*", "%1")
  s = s:gsub("`([^`]+)`", "%1")
  s = s:gsub("^#+%s*", ""):gsub("\n#+%s*", "\n")
  return s
end

function M.format_elapsed(sec)
  local s = math.max(0, tonumber(sec) or 0)
  if s < 10 then
    return string.format("%.1fs", s)
  end
  return string.format("%.0fs", s)
end

function M.get_stall_info(view, now_t)
  if not view or (view._is_stall_ui_allowed and not view:_is_stall_ui_allowed()) then
    return nil
  end
  local now = now_t or (system and system.get_time and system.get_time()) or os.time()

  if view._voice_processing and view._voice_proc_started_at then
    local p_age = now - view._voice_proc_started_at
    if p_age >= 8.0 then
      return {
        kind = "voice_processing_stall",
        is_stall = true,
        elapsed = p_age,
        label = string.format("Transcription stalled (%s) — retrying or restart", M.format_elapsed(p_age)),
        actions = {
          { id = "voice_restart", label = "Restart" },
          { id = "voice_stop",    label = "Stop" },
        },
      }
    end
  end

  if view.voice_active and not view._voice_processing then
    local last_ev = view._voice_last_evt_at or view._voice_started_at or now
    local silence_ev = now - last_ev
    if silence_ev >= 3.5 then
      return {
        kind = "voice_mic_stall",
        is_stall = true,
        elapsed = silence_ev,
        label = string.format("Mic stalled (%s) — no audio events", M.format_elapsed(silence_ev)),
        actions = {
          { id = "voice_restart", label = "Restart" },
          { id = "voice_stop",    label = "Stop" },
        },
      }
    elseif not view._voice_ready and (now - (view._voice_started_at or now)) >= 0.4 then
      local start_age = now - (view._voice_started_at or now)
      return {
        kind = "voice_starting",
        is_stall = false,
        elapsed = start_age,
        label = string.format("Starting microphone (%s)...", M.format_elapsed(start_age)),
        actions = {
          { id = "voice_stop", label = "Cancel" },
        },
      }
    end
  end

  if view._tts_synthesizing and not view.tts_speaking and view._tts_synth_started_at then
    local tts_age = now - view._tts_synth_started_at
    if tts_age >= 6.0 then
      return {
        kind = "tts_stall",
        is_stall = true,
        elapsed = tts_age,
        label = string.format("Speech synthesis stalled (%s)", M.format_elapsed(tts_age)),
        actions = {
          { id = "tts_restart", label = "Reset" },
          { id = "tts_stop",    label = "Stop" },
        },
      }
    end
  end

  local st = (view.interview_active and view.interview_tab) or (view.state and view:state())
  if st and st.process and st.status == "running" then
    local last_c = st._last_chunk_at or st._chat_start_time or now
    local idle_c = now - last_c
    if idle_c >= 12.0 then
      return {
        kind = "ai_stream_stall",
        is_stall = true,
        elapsed = idle_c,
        label = string.format("No AI output for %s — waiting or stalled", M.format_elapsed(idle_c)),
        actions = {
          { id = "ai_stop", label = "Stop" },
        },
      }
    end
  end

  return nil
end

return M
