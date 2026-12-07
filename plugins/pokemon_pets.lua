-- mod-version:3
-- Pokemon Pets for Lite XL
-- Roaming animated pixel-art Pokemon companions aware of every editor section
-- (File Explorer, AI Sidebar, Code Editor, Git & GitHub, LeetCode, YouTube, Settings,
-- Terminal, Visualizers, StatusBar) with PokéAPI Gen-5 animated GIF fetching,
-- offline instant pixel sprites, drag-and-drop placement, and a unified Settings toggle.

local core     = require "core"
local common   = require "core.common"
local config   = require "core.config"
local command  = require "core.command"
local style    = require "core.style"
local system   = require "system"
local process  = require "process"
local RootView = require "core.rootview"
local builtins = require "libraries.pokemon_sprites_builtin"

--------------------------------------------------------------------------------
-- 1. Configuration & Unified Lite XL Settings Registration
--------------------------------------------------------------------------------

config.plugins.pokemon_pets = common.merge({
  enabled              = true,
  roam_all_sections    = true,
  pet_size             = 32,
  walk_speed           = 42,
  fetch_online_sprites = true,
  show_speech_bubbles  = true,
  dodge_typing         = true,
}, config.plugins.pokemon_pets)

local STATE_FILE  = USERDIR .. PATHSEP .. "pokemon_pets_state.lua"
local CACHE_DIR   = USERDIR .. PATHSEP .. "pokemon_cache"
local FETCHER_PY  = USERDIR .. PATHSEP .. "scripts" .. PATHSEP .. "pokemon_fetcher.py"

local _cached_py_bin = nil
local function resolve_python_bin()
  if _cached_py_bin then return _cached_py_bin end
  if PLATFORM == "Windows" then
    for _, p in ipairs({
      "C:\\Python314\\python.exe",
      "C:\\Python313\\python.exe",
      "C:\\Python312\\python.exe",
      "C:\\Python311\\python.exe",
      "C:\\Python310\\python.exe",
    }) do
      if system.get_file_info(p) then _cached_py_bin = p; return p end
    end
  end
  _cached_py_bin = "python"
  return _cached_py_bin
end

local BUBBLE_BG_DARK  = {  22,  26,  34, 232 }
local BUBBLE_BD_DARK  = {  88, 166, 255, 220 }
local BUBBLE_BG_LIGHT = { 248, 250, 254, 240 }
local BUBBLE_BD_LIGHT = {  60, 130, 215, 220 }
local BUBBLE_TEXT_DK  = { 238, 244, 252, 255 }
local BUBBLE_TEXT_LT  = {  24,  28,  36, 255 }
local SHADOW_COL      = {   0,   0,   0,  75 }
local HEART_COL       = { 245,  88, 120, 255 }
local SLEEP_COL       = { 150, 200, 255, 230 }

local function lum(c)
  if type(c) ~= "table" then return 0 end
  return (c[1] or 0) * 0.299 + (c[2] or 0) * 0.587 + (c[3] or 0) * 0.114
end

--------------------------------------------------------------------------------
-- 2. Sprite Loading, Cache & PokéAPI Upgrade Engine
--------------------------------------------------------------------------------

local sprite_cache   = {}
local fetch_inflight = {}
local _bubble_font   = nil

local function get_bubble_font()
  if _bubble_font then return _bubble_font end
  local sz = math.max(9, math.floor((style.font and style.font.get_size and style.font:get_size() or 14) * 0.78))
  pcall(function()
    if style.font and style.font.copy then
      _bubble_font = style.font:copy(sz)
    end
  end)
  _bubble_font = _bubble_font or style.font
  return _bubble_font
end

local function sprite_cache_key(query, shiny)
  local q = tostring(query or "pikachu"):lower():gsub("[^%w%-]+", "")
  return q .. (shiny and "_shiny" or "")
end

local function load_cached_sprite_file(cache_path)
  if not system.get_file_info(cache_path) then return nil end
  local chunk = loadfile(cache_path)
  if not chunk then return nil end
  local ok, data = pcall(chunk)
  if ok and type(data) == "table" and not data.error and data.frames and #data.frames > 0 then
    return data
  end
  return nil
end

local function request_sprite(query, shiny, on_loaded)
  local key = sprite_cache_key(query, shiny)
  if sprite_cache[key] then
    if on_loaded then on_loaded(sprite_cache[key]) end
    return sprite_cache[key]
  end

  local q_clean = tostring(query or "pikachu"):lower():gsub("[^%w%-]+", "")
  local cache_path = CACHE_DIR .. PATHSEP .. key .. ".lua"
  local cached = load_cached_sprite_file(cache_path)
  if cached then
    sprite_cache[key] = cached
    if on_loaded then on_loaded(cached) end
    return cached
  end

  local fallback = builtins.get(q_clean)
  if config.plugins.pokemon_pets.fetch_online_sprites ~= false
     and not fetch_inflight[key]
     and system.get_file_info(FETCHER_PY) then
    fetch_inflight[key] = true
    local cmd = {
      resolve_python_bin(), FETCHER_PY,
      q_clean, cache_path,
      "--max-size", "30",
      "--max-frames", "6",
    }
    if shiny then cmd[#cmd + 1] = "--shiny" end

    core.add_thread(function()
      local p = process.start(cmd, {
        stdout = process.REDIRECT_PIPE,
        stderr = process.REDIRECT_PIPE,
      })
      if p then
        while p:returncode() == nil do
          p:read_stdout(4096)
          p:read_stderr(4096)
          coroutine.yield(0.08)
        end
        p:read_stdout(4096)
        p:read_stderr(4096)
      end
      fetch_inflight[key] = nil
      local loaded = load_cached_sprite_file(cache_path)
      if loaded then
        sprite_cache[key] = loaded
        if on_loaded then on_loaded(loaded) end
        core.redraw = true
      end
    end)
  end

  return fallback
end

--------------------------------------------------------------------------------
-- 3. Dynamic Cross-Plugin Section Discovery
--------------------------------------------------------------------------------

local SECTION_LINES = {
  explorer   = { "Sorting folders!", "Sniffing project files!", "Keeping tree tidy!" },
  editor     = { "Guarding your code!", "Zero syntax bugs!", "Nice function!", "Refactor time!" },
  ai_sidebar = { "Co-piloting with AI!", "Brainstorming ideas!", "Prompt power!" },
  git        = { "No merge conflicts!", "Ready to push!", "Checking PRs!" },
  leetcode   = { "O(n) time incoming!", "Test cases passed!", "Edge cases checked!" },
  youtube    = { "Vibing to the stream!", "Lo-fi coding beats!" },
  settings   = { "Tuning Lite XL!", "Comfy editor config!" },
  terminal   = { "Watching builds run!", "All tests green!" },
  visualizer = { "Exploring architecture!", "Clean dependency graph!" },
  statusbar  = { "Patrolling the bar!", "All systems healthy!" },
}

local function classify_view(view)
  local name = (view.get_name and view:get_name()) or view.name or ""
  local lname = tostring(name):lower()
  if lname:find("slideshow") or view._slideshow or view.in_slideshow then
    return "slideshow", name
  end
  if lname == "treeview" or (view.hovered_item ~= nil and view.item_icon_width ~= nil) then
    return "explorer", "File Explorer"
  elseif lname:find("antigravity") or lname:find("aether") then
    return "ai_sidebar", "AI Sidebar"
  elseif lname:find("git graph") or lname:find("git timeline") then
    return "git", "Git & GitHub"
  elseif lname:find("leetcode") then
    return "leetcode", "LeetCode"
  elseif lname:find("youtube") then
    return "youtube", "YouTube"
  elseif lname == "settings" then
    return "settings", "Settings"
  elseif lname:find("terminal") then
    return "terminal", "Terminal"
  elseif lname:find("visualizer") or lname:find("mongodb") or lname:find("podman") or lname:find("ai plugins") then
    return "visualizer", name ~= "" and name or "Panel"
  end
  -- Treat code editors, markdown, diff views, pdf/pptx viewers cleanly as editor zones
  if view.doc or lname:find("empty") or lname:find("diff") or lname:find("markdown") then
    return "editor", "Code Editor"
  end
  if lname == "activitybar" or lname:find("toolbar") then
    return "chrome", name
  end
  return "editor", name ~= "" and name or "Workspace"
end

local function is_presentation_active()
  local v = core.active_view
  if not v then return false end
  if v.slideshow or v._slideshow or v.in_slideshow or v.is_fullscreen_slideshow then
    return true
  end
  return false
end

local function discover_sections()
  local zones = {}
  local has_slideshow = is_presentation_active()
  if has_slideshow then return zones, true end

  local root_view = core.root_view
  local root_node = root_view and root_view.root_node
  if not root_node then return zones, false end

  local sb_y = (core.status_view and core.status_view.visible ~= false)
    and core.status_view.position.y
    or (root_view.size.y)

  local function walk(node)
    if not node then return end
    if node.type == "leaf" then
      local v = node.active_view
      if v and v.visible ~= false and v.size and v.size.x > 64 * SCALE and v.size.y > 44 * SCALE then
        local kind, title = classify_view(v)
        if kind ~= "chrome" and kind ~= "slideshow" then
          local pad = 12 * SCALE
          local bot_offset = 3 * SCALE
          -- Avoid overlapping horizontal scrollbars when hovered or active
          if v.h_scrollbar and v.h_scrollbar.size and v.h_scrollbar.size.y then
            bot_offset = math.max(bot_offset, 6 * SCALE)
          end
          local x1 = v.position.x + pad
          local x2 = v.position.x + v.size.x - pad
          if x2 > x1 + 30 * SCALE then
            zones[#zones + 1] = {
              id      = kind .. ":" .. tostring(#zones + 1),
              kind    = kind,
              title   = title,
              x1      = x1,
              x2      = x2,
              floor_y = math.min(sb_y, v.position.y + v.size.y - bot_offset),
              view    = v,
            }
          end
        end
      end
    else
      walk(node.a)
      walk(node.b)
    end
  end

  walk(root_node)

  -- Status bar ledge spanning the full editor bottom
  if core.status_view and core.status_view.visible ~= false and root_view.size.x > 120 * SCALE then
    zones[#zones + 1] = {
      id      = "statusbar",
      kind    = "statusbar",
      title   = "Status Bar",
      x1      = 14 * SCALE,
      x2      = root_view.size.x - 14 * SCALE,
      floor_y = core.status_view.position.y,
      view    = core.status_view,
    }
  end

  return zones, false
end

--------------------------------------------------------------------------------
-- 4. Pet State Machine, Physics & Persistence
--------------------------------------------------------------------------------

local pet_state = {
  pets      = {},
  loaded    = false,
  last_t    = system.get_time(),
  drag_pet  = nil,
  hover_pet = nil,
  hidden    = false,
}

local function save_roster()
  local out = { "return {\n" }
  for _, pet in ipairs(pet_state.pets) do
    out[#out + 1] = string.format(
      "  { query = %q, name = %q, shiny = %s, zone_kind = %q, x_rel = %.4f, pinned = %s },\n",
      tostring(pet.query or "pikachu"),
      tostring(pet.name or "Pikachu"),
      tostring(pet.shiny == true),
      tostring(pet.zone_kind or "editor"),
      tonumber(pet.x_rel or 0.5),
      tostring(pet.pinned == true)
    )
  end
  out[#out + 1] = "}\n"
  local fp = io.open(STATE_FILE, "w")
  if fp then
    fp:write(table.concat(out))
    fp:close()
  end
end

local function spawn_pet(query, opts)
  opts = opts or {}
  local q = tostring(query or "pikachu"):lower():gsub("^%s*(.-)%s*$", "%1")
  if q == "" then q = "pikachu" end
  local shiny = (opts.shiny == true)
  local fallback = builtins.get(q)

  local pet = {
    uid         = tostring(math.random(100000, 999999)) .. tostring(#pet_state.pets + 1),
    query       = q,
    name        = opts.name or (fallback and fallback.name) or (q:sub(1, 1):upper() .. q:sub(2)),
    shiny       = shiny,
    sprite      = fallback,
    zone_kind   = opts.zone_kind or "editor",
    zone_id     = nil,
    x_rel       = opts.x_rel or (0.2 + math.random() * 0.6),
    dir         = (math.random() < 0.5) and -1 or 1,
    mode        = "walk", -- "walk" | "idle" | "sit" | "hop" | "portal"
    mode_timer  = 2.0 + math.random() * 4.0,
    roam_timer  = 10.0 + math.random() * 14.0,
    anim_time   = math.random() * 3.0,
    frame_idx   = 1,
    hop_t       = 0,
    hop_dur     = 0.45,
    portal      = nil,
    bubble      = nil,
    bubble_until= 0,
    heart_until = 0,
    pinned      = opts.pinned == true,
    screen_rect = nil,
  }

  pet.sprite = request_sprite(q, shiny, function(spr)
    pet.sprite = spr
    if spr.name and not opts.custom_name then
      pet.name = spr.name
    end
  end)

  pet_state.pets[#pet_state.pets + 1] = pet
  if not opts.skip_save then save_roster() end
  core.redraw = true
  return pet
end

local function load_initial_roster()
  if pet_state.loaded then return end
  pet_state.loaded = true
  local chunk = system.get_file_info(STATE_FILE) and loadfile(STATE_FILE)
  if chunk then
    local ok, list = pcall(chunk)
    if ok and type(list) == "table" and #list > 0 then
      for _, spec in ipairs(list) do
        spawn_pet(spec.query, {
          name        = spec.name,
          custom_name = true,
          shiny       = spec.shiny,
          zone_kind   = spec.zone_kind,
          x_rel       = spec.x_rel,
          pinned      = spec.pinned,
          skip_save   = true,
        })
      end
      return
    end
  end
  -- Default lively team distributed across Editor, Explorer, and StatusBar
  spawn_pet("pikachu",    { zone_kind = "editor",    x_rel = 0.72, skip_save = true })
  spawn_pet("mudkip",     { zone_kind = "explorer",  x_rel = 0.45, skip_save = true })
  spawn_pet("charmander", { zone_kind = "statusbar", x_rel = 0.35, skip_save = true })
  save_roster()
end

local function find_zone_for_pet(pet, zones)
  if #zones == 0 then return nil end
  if pet.zone_id then
    for _, z in ipairs(zones) do
      if z.id == pet.zone_id then return z end
    end
  end
  -- Match preferred kind next
  local candidates = {}
  for _, z in ipairs(zones) do
    if z.kind == pet.zone_kind then candidates[#candidates + 1] = z end
  end
  if #candidates > 0 then
    local chosen = candidates[1]
    pet.zone_id = chosen.id
    return chosen
  end
  -- Fallback: active editor or statusbar
  for _, z in ipairs(zones) do
    if z.kind == "editor" or z.kind == "statusbar" then
      pet.zone_id = z.id
      pet.zone_kind = z.kind
      return z
    end
  end
  pet.zone_id = zones[1].id
  pet.zone_kind = zones[1].kind
  return zones[1]
end

local function compute_sprite_screen_dims(spr)
  local target_px = (tonumber(config.plugins.pokemon_pets.pet_size) or 32) * SCALE
  local max_dim = math.max(1, spr.w, spr.h)
  local px = target_px / max_dim
  -- Snap cleanly if nearly integer to keep pixel art extra razor-sharp
  if px >= 1.5 and math.abs(px - math.floor(px + 0.5)) < 0.25 then
    px = math.floor(px + 0.5)
  end
  return spr.w * px, spr.h * px, px
end

local function say_section_bubble(pet, zone, custom_text)
  if config.plugins.pokemon_pets.show_speech_bubbles == false then return end
  if custom_text then
    pet.bubble = custom_text
  else
    local pool = SECTION_LINES[zone and zone.kind or "editor"] or SECTION_LINES.editor
    pet.bubble = pet.name .. ": " .. pool[math.random(1, #pool)]
  end
  pet.bubble_until = system.get_time() + 3.2
end

local function step_pets(zones)
  local cfg = config.plugins.pokemon_pets
  if cfg.enabled == false then return end
  if not pet_state.loaded then load_initial_roster() end
  if #zones == 0 then return end

  local now = system.get_time()
  local dt = math.min(0.05, math.max(0.001, now - (pet_state.last_t or now)))
  pet_state.last_t = now

  local needs_redraw = false
  local speed_px = (tonumber(cfg.walk_speed) or 42) * SCALE
  local can_roam = (cfg.roam_all_sections ~= false)

  for _, pet in ipairs(pet_state.pets) do
    local spr = pet.sprite
    if not spr or not spr.frames or #spr.frames == 0 then goto next_pet end
    local sw, sh = compute_sprite_screen_dims(spr)

    -- Advance sprite frame animation
    local fps = (pet.mode == "walk" or pet.mode == "portal") and 9 or (pet.mode == "sit" and 3 or 5)
    pet.anim_time = pet.anim_time + dt * fps
    local new_frame = (math.floor(pet.anim_time) % #spr.frames) + 1
    if new_frame ~= pet.frame_idx then
      pet.frame_idx = new_frame
      needs_redraw = true
    end

    if pet_state.drag_pet == pet then goto next_pet end

    -- Smooth cross-section jump arc
    if pet.mode == "portal" and pet.portal then
      local p = pet.portal
      p.t = p.t + dt / p.dur
      if p.t >= 1 then
        pet.mode = "idle"
        pet.mode_timer = 1.2 + math.random() * 2.0
        pet.zone_id = p.to_zone.id
        pet.zone_kind = p.to_zone.kind
        pet.x_rel = p.to_x_rel
        pet.portal = nil
        if config.plugins.pokemon_pets.show_speech_bubbles ~= false and math.random() < 0.45 then
          say_section_bubble(pet, p.to_zone)
        end
      end
      needs_redraw = true
      goto next_pet
    end

    local zone = find_zone_for_pet(pet, zones)
    if not zone then goto next_pet end
    local span = math.max(20 * SCALE, (zone.x2 - zone.x1) - sw)

    -- Dodge active editor cursor if typing near pet
    if cfg.dodge_typing ~= false and zone.kind == "editor" and zone.view == core.active_view and zone.view.doc then
      local line, col = zone.view.doc:get_selection()
      local ok_pos, cx, cy = pcall(zone.view.get_line_screen_position, zone.view, line, col)
      if ok_pos and cx and cy then
        local px = zone.x1 + pet.x_rel * span + sw * 0.5
        local py = zone.floor_y - sh * 0.5
        if math.abs(px - cx) < 52 * SCALE and math.abs(py - cy) < 42 * SCALE then
          pet.dir = (px < cx) and -1 or 1
          pet.mode = "walk"
          pet.mode_timer = 2.0
        end
      end
    end

    -- State transitions
    pet.mode_timer = pet.mode_timer - dt
    if can_roam and not pet.pinned and #zones > 1 then
      pet.roam_timer = pet.roam_timer - dt
      if pet.roam_timer <= 0 then
        pet.roam_timer = 12.0 + math.random() * 16.0
        local other_zones = {}
        for _, z in ipairs(zones) do
          if z.id ~= zone.id then other_zones[#other_zones + 1] = z end
        end
        if #other_zones > 0 then
          local dst = other_zones[math.random(1, #other_zones)]
          local sx = zone.x1 + pet.x_rel * span
          local dst_span = math.max(20 * SCALE, (dst.x2 - dst.x1) - sw)
          local tx_rel = 0.15 + math.random() * 0.70
          local tx = dst.x1 + tx_rel * dst_span
          pet.dir = (tx >= sx) and 1 or -1
          pet.mode = "portal"
          pet.portal = {
            t = 0, dur = 0.68,
            from_x = sx, from_y = zone.floor_y - sh,
            to_x = tx, to_y = dst.floor_y - sh,
            to_zone = dst, to_x_rel = tx_rel,
          }
          needs_redraw = true
          goto next_pet
        end
      end
    end

    if pet.mode == "hop" then
      pet.hop_t = pet.hop_t + dt / pet.hop_dur
      if pet.hop_t >= 1 then
        pet.mode = "idle"
        pet.hop_t = 0
        pet.mode_timer = 1.5 + math.random() * 2.5
      end
      needs_redraw = true
    elseif pet.mode == "walk" then
      local mult = (zone.kind == "youtube") and 1.25 or 1.0
      local dx_rel = (pet.dir * speed_px * mult * dt) / span
      local prev_px = math.floor(zone.x1 + pet.x_rel * span)
      pet.x_rel = pet.x_rel + dx_rel
      if pet.x_rel <= 0.02 then
        pet.x_rel = 0.02
        pet.dir = 1
      elseif pet.x_rel >= 0.98 then
        pet.x_rel = 0.98
        pet.dir = -1
      end
      if math.floor(zone.x1 + pet.x_rel * span) ~= prev_px then
        needs_redraw = true
      end
    elseif zone.kind == "youtube" and pet.mode == "idle" and pet.mode_timer < 0.8 then
      -- Energetic micro-hop when hanging out in YouTube player
      pet.mode = "hop"
      pet.hop_t = 0
      needs_redraw = true
    end

    if pet.mode_timer <= 0 and pet.mode ~= "hop" then
      local r = math.random()
      if r < 0.56 then
        pet.mode = "walk"
        if math.random() < 0.4 then pet.dir = -pet.dir end
        pet.mode_timer = 3.0 + math.random() * 5.0
      elseif r < 0.82 then
        pet.mode = "idle"
        pet.mode_timer = 1.5 + math.random() * 3.0
      else
        pet.mode = "sit"
        pet.mode_timer = 3.0 + math.random() * 4.5
      end
      needs_redraw = true
    end

    if (pet.bubble and now <= pet.bubble_until) or (now <= pet.heart_until) then
      needs_redraw = true
    end
    ::next_pet::
  end

  if needs_redraw then
    core.redraw = true
  end
end

--------------------------------------------------------------------------------
-- 5. Zero-Allocation Pixel-Art Rendering & Overlay UI
--------------------------------------------------------------------------------

local function draw_pet_sprite(pet, x, y, px, sw, sh)
  local spr = pet.sprite
  if not spr or not spr.frames or #spr.frames == 0 then return end
  local frame = spr.frames[pet.frame_idx] or spr.frames[1]
  if not frame then return end

  -- Subtle ground shadow ellipse
  renderer.draw_rect(x + sw * 0.16, y + sh - math.max(2, math.floor(2 * SCALE)), sw * 0.68, math.max(2, math.floor(3 * SCALE)), SHADOW_COL)

  -- Builtin/Gen-5 front sprites naturally face left (`dir < 0`); flip when walking right (`dir > 0`)
  local flip_x = (pet.dir > 0)
  for _, rect in ipairs(frame) do
    local rx = flip_x and (spr.w - (rect[1] + rect[3])) or rect[1]
    renderer.draw_rect(
      math.floor(x + rx * px),
      math.floor(y + rect[2] * px),
      math.ceil(rect[3] * px),
      math.ceil(px),
      rect[4]
    )
  end
end

local function draw_pets(zones)
  if config.plugins.pokemon_pets.enabled == false then return end
  if #zones == 0 or #pet_state.pets == 0 then return end

  local now = system.get_time()
  local is_light = lum(style.background) > 128
  local b_bg = is_light and BUBBLE_BG_LIGHT or BUBBLE_BG_DARK
  local b_bd = is_light and BUBBLE_BD_LIGHT or BUBBLE_BD_DARK
  local b_fg = is_light and BUBBLE_TEXT_LT  or BUBBLE_TEXT_DK
  local bf = get_bubble_font()

  for _, pet in ipairs(pet_state.pets) do
    local spr = pet.sprite
    if not spr then goto skip_draw end
    local sw, sh, px = compute_sprite_screen_dims(spr)
    local draw_x, draw_y

    if pet_state.drag_pet == pet and pet.drag_x and pet.drag_y then
      draw_x = pet.drag_x - sw * 0.5
      draw_y = pet.drag_y - sh * 0.5
    elseif pet.mode == "portal" and pet.portal then
      local p = pet.portal
      local arc = math.sin(math.min(1, p.t) * math.pi) * 28 * SCALE
      draw_x = p.from_x + (p.to_x - p.from_x) * p.t
      draw_y = p.from_y + (p.to_y - p.from_y) * p.t - arc
    else
      local zone = find_zone_for_pet(pet, zones)
      if not zone then goto skip_draw end
      local span = math.max(20 * SCALE, (zone.x2 - zone.x1) - sw)
      draw_x = zone.x1 + pet.x_rel * span
      draw_y = zone.floor_y - sh
      if pet.mode == "hop" then
        draw_y = draw_y - math.sin(pet.hop_t * math.pi) * 16 * SCALE
      end
    end

    draw_pet_sprite(pet, draw_x, draw_y, px, sw, sh)
    pet.screen_rect = { x = draw_x, y = draw_y, w = sw, h = sh }

    -- Sleeping micro indicator
    if pet.mode == "sit" then
      local drift = math.sin(now * 2.5) * 2 * SCALE
      renderer.draw_text(bf, "zZ", math.floor(draw_x + sw * 0.72), math.floor(draw_y - bf:get_height() + drift), SLEEP_COL)
    end

    -- Excited pixel-art heart on click (font-independent)
    if now <= pet.heart_until then
      local u = math.max(1, math.floor(1.5 * SCALE))
      local hx = math.floor(draw_x + sw * 0.5 - 3.5 * u)
      local hy = math.floor(draw_y - 8 * u - math.sin((pet.heart_until - now) * 3) * 2 * u)
      renderer.draw_rect(hx + u,     hy,         u * 2, u,     HEART_COL)
      renderer.draw_rect(hx + u * 4, hy,         u * 2, u,     HEART_COL)
      renderer.draw_rect(hx,         hy + u,     u * 7, u * 2, HEART_COL)
      renderer.draw_rect(hx + u,     hy + u * 3, u * 5, u,     HEART_COL)
      renderer.draw_rect(hx + u * 2, hy + u * 4, u * 3, u,     HEART_COL)
      renderer.draw_rect(hx + u * 3, hy + u * 5, u,     u,     HEART_COL)
    end

    -- Section-aware speech bubble
    if pet.bubble and now <= pet.bubble_until and config.plugins.pokemon_pets.show_speech_bubbles ~= false then
      local pad_x = 6 * SCALE
      local pad_y = 3 * SCALE
      local bw = bf:get_width(pet.bubble) + pad_x * 2
      local bh = bf:get_height() + pad_y * 2
      local bx = common.clamp(math.floor(draw_x + sw * 0.5 - bw * 0.5), 6 * SCALE, math.max(6 * SCALE, core.root_view.size.x - bw - 6 * SCALE))
      local by = math.max(6 * SCALE, math.floor(draw_y - bh - 5 * SCALE))
      renderer.draw_rect(bx - 1, by - 1, bw + 2, bh + 2, b_bd)
      renderer.draw_rect(bx, by, bw, bh, b_bg)
      renderer.draw_text(bf, pet.bubble, bx + pad_x, by + pad_y, b_fg)
    end
    ::skip_draw::
  end
end

--------------------------------------------------------------------------------
-- 6. RootView Hooks (Overlay Draw, Click-to-Pet, Drag Across Sections)
--------------------------------------------------------------------------------

local _latest_zones = {}

local orig_root_update = RootView.update
function RootView:update(...)
  orig_root_update(self, ...)
  local zones, hidden = discover_sections()
  _latest_zones = zones
  pet_state.hidden = hidden
  if not hidden then
    step_pets(zones)
  end
end

local orig_root_draw = RootView.draw
function RootView:draw(...)
  orig_root_draw(self, ...)
  if config.plugins.pokemon_pets.enabled == false or pet_state.hidden then return end
  if core.active_view == core.nag_view then return end
  core.push_clip_rect(0, 0, self.size.x, self.size.y)
  draw_pets(_latest_zones)
  core.pop_clip_rect()
end

local function hit_pet(mx, my)
  if config.plugins.pokemon_pets.enabled == false or pet_state.hidden then return nil end
  for i = #pet_state.pets, 1, -1 do
    local pet = pet_state.pets[i]
    local r = pet.screen_rect
    if r and mx >= r.x and mx <= (r.x + r.w) and my >= r.y and my <= (r.y + r.h) then
      return pet, i
    end
  end
  return nil
end

local orig_root_pressed = RootView.on_mouse_pressed
function RootView:on_mouse_pressed(button, x, y, clicks, ...)
  local pet, idx = hit_pet(x, y)
  if pet then
    if button == "left" then
      pet_state.drag_pet = pet
      pet.drag_start_x, pet.drag_start_y = x, y
      pet.drag_moved = false
      pet.drag_x, pet.drag_y = x, y
      return true
    elseif button == "right" then
      core.command_view:enter("Pet Action for " .. pet.name .. " (jump / shiny / pin / remove)", {
        submit = function(act)
          act = (act or ""):lower()
          if act == "remove" or act == "dismiss" then
            table.remove(pet_state.pets, idx)
            save_roster()
          elseif act == "shiny" then
            pet.shiny = not pet.shiny
            pet.sprite = request_sprite(pet.query, pet.shiny, function(s) pet.sprite = s end)
            save_roster()
          elseif act == "pin" then
            pet.pinned = not pet.pinned
            say_section_bubble(pet, nil, pet.pinned and "Pinned here!" or "Roaming free!")
            save_roster()
          elseif act == "jump" and #_latest_zones > 1 then
            pet.roam_timer = 0
            pet.pinned = false
          end
          core.redraw = true
        end,
      })
      return true
    end
  end
  return orig_root_pressed(self, button, x, y, clicks, ...)
end

local orig_root_moved = RootView.on_mouse_moved
function RootView:on_mouse_moved(x, y, dx, dy, ...)
  local dp = pet_state.drag_pet
  if dp then
    if math.abs(x - dp.drag_start_x) > 4 or math.abs(y - dp.drag_start_y) > 4 then
      dp.drag_moved = true
    end
    dp.drag_x, dp.drag_y = x, y
    core.request_cursor("hand")
    core.redraw = true
    return
  end
  if hit_pet(x, y) then
    core.request_cursor("hand")
  end
  return orig_root_moved(self, x, y, dx, dy, ...)
end

local orig_root_released = RootView.on_mouse_released
function RootView:on_mouse_released(button, x, y, ...)
  local dp = pet_state.drag_pet
  if dp and button == "left" then
    pet_state.drag_pet = nil
    if dp.drag_moved and #_latest_zones > 0 then
      -- Snap onto the dropped section's floor ledge!
      local best_z, best_dist = nil, math.huge
      for _, z in ipairs(_latest_zones) do
        local v = z.view
        if v and x >= v.position.x and x <= (v.position.x + v.size.x)
           and y >= v.position.y and y <= (v.position.y + v.size.y) then
          best_z = z
          break
        end
        local d = math.abs(y - z.floor_y)
        if d < best_dist then best_dist = d; best_z = z end
      end
      if best_z then
        local sw = compute_sprite_screen_dims(dp.sprite)
        local span = math.max(20 * SCALE, (best_z.x2 - best_z.x1) - sw)
        dp.zone_id = best_z.id
        dp.zone_kind = best_z.kind
        dp.x_rel = common.clamp((x - sw * 0.5 - best_z.x1) / span, 0.02, 0.98)
        say_section_bubble(dp, best_z)
        save_roster()
      end
    else
      -- Playful tap interaction
      dp.mode = "hop"
      dp.hop_t = 0
      dp.heart_until = system.get_time() + 1.4
      local z = find_zone_for_pet(dp, _latest_zones)
      say_section_bubble(dp, z)
    end
    dp.drag_x, dp.drag_y = nil, nil
    core.redraw = true
    return
  end
  return orig_root_released(self, button, x, y, ...)
end

--------------------------------------------------------------------------------
-- 7. Commands & Unified Lite XL Settings Section
--------------------------------------------------------------------------------

command.add(nil, {
  ["pokemon-pets:toggle"] = function()
    config.plugins.pokemon_pets.enabled = not (config.plugins.pokemon_pets.enabled ~= false)
    core.log("Pokemon Pets: %s", config.plugins.pokemon_pets.enabled and "Enabled" or "Disabled")
    core.redraw = true
  end,
  ["pokemon-pets:spawn-random"] = function()
    local roster = builtins.DEFAULT_ROSTER
    local q = roster[math.random(1, #roster)]
    local z = (#_latest_zones > 0) and _latest_zones[math.random(1, #_latest_zones)] or nil
    local p = spawn_pet(q, { zone_kind = z and z.kind or "editor" })
    say_section_bubble(p, z, p.name .. " joined!")
    core.log("Spawned %s!", p.name)
  end,
  ["pokemon-pets:spawn"] = function()
    core.command_view:enter("Spawn Pokemon (name or Dex #, e.g. lugia, rayquaza, 25)", {
      submit = function(txt)
        if txt and txt:match("%S") then
          local shiny = txt:lower():find("--shiny", 1, true) ~= nil
          local q = txt:gsub("%s*%-%-shiny%s*", ""):match("^%s*(.-)%s*$")
          local p = spawn_pet(q, { shiny = shiny })
          say_section_bubble(p, nil, "Wild " .. p.name .. " appeared!")
          core.log("Summoned %s (fetching sprite if online)...", p.name)
        end
      end,
      suggest = function(txt)
        return common.fuzzy_match({
          "pikachu", "charmander", "bulbasaur", "squirtle", "eevee", "gengar",
          "mudkip", "lugia", "rayquaza", "lucario", "dragonite", "tyranitar",
          "scizor", "gardevoir", "greninja", "mimikyu", "umbreon", "snorlax", "mew",
        }, txt)
      end,
    })
  end,
  ["pokemon-pets:scatter-across-sections"] = function()
    if #_latest_zones == 0 then return end
    for i, pet in ipairs(pet_state.pets) do
      local z = _latest_zones[((i - 1) % #_latest_zones) + 1]
      pet.zone_id = z.id
      pet.zone_kind = z.kind
      pet.x_rel = 0.2 + math.random() * 0.6
      say_section_bubble(pet, z)
    end
    save_roster()
    core.redraw = true
  end,
  ["pokemon-pets:dismiss-all"] = function()
    pet_state.pets = {}
    save_roster()
    core.log("Dismissed all Pokemon pets")
    core.redraw = true
  end,
})

config.plugins.pokemon_pets.config_spec = {
  name = "Pokemon Pets",
  {
    label = "Enable Pokemon Pets (Unified Toggle)",
    description = "Master toggle to show or hide roaming Pokemon companions across all editor sections.",
    path = "enabled",
    type = "toggle",
    default = true,
    on_apply = function(value)
      config.plugins.pokemon_pets.enabled = value
      if not value then pet_state.drag_pet = nil end
      core.redraw = true
    end,
  },
  {
    label = "Roam Across All Sections",
    description = "Allow pets to jump between File Explorer, Editor, AI Sidebar, Git, LeetCode, YouTube, Settings & StatusBar.",
    path = "roam_all_sections",
    type = "toggle",
    default = true,
  },
  {
    label = "Pet Size (px)",
    description = "Target pixel sprite size across panels.",
    path = "pet_size",
    type = "number",
    default = 32,
    min = 20,
    max = 64,
    step = 4,
  },
  {
    label = "Walk Speed (px/s)",
    description = "Horizontal roaming speed across section ledges.",
    path = "walk_speed",
    type = "number",
    default = 42,
    min = 15,
    max = 120,
    step = 5,
  },
  {
    label = "Fetch Online PokeAPI Sprites",
    description = "Download crisp Gen-5 animated sprites from PokeAPI CDN into local cache.",
    path = "fetch_online_sprites",
    type = "toggle",
    default = true,
  },
  {
    label = "Show Section Speech Bubbles",
    description = "Display playful context bubbles when tapping or hopping between plugins.",
    path = "show_speech_bubbles",
    type = "toggle",
    default = true,
  },
  {
    label = "Dodge Active Typing Cursor",
    description = "Scoot aside when you type near a pet inside the active code editor.",
    path = "dodge_typing",
    type = "toggle",
    default = true,
  },
  {
    label = "Spawn Random Pet",
    description = "Add another random starter companion to your editor.",
    path = "_action_spawn_random",
    type = "button",
    on_click = "pokemon-pets:spawn-random",
  },
  {
    label = "Summon Custom Pokemon",
    description = "Open prompt to summon any Pokemon by name or National Dex number.",
    path = "_action_spawn",
    type = "button",
    on_click = "pokemon-pets:spawn",
  },
  {
    label = "Dismiss All Pets",
    description = "Clear all currently active Pokemon companions.",
    path = "_action_dismiss",
    type = "button",
    on_click = "pokemon-pets:dismiss-all",
  },
}

return {
  spawn_pet = spawn_pet,
  state = pet_state,
}
