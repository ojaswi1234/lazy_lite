-- mod-version:3
-- Iron Man (Dark): J.A.R.V.I.S. Arc HUD
-- Inspired by Tony Stark's Mark LXXXV armor, the Palladium/Vibranium Arc Reactor,
-- F.R.I.D.A.Y. telemetry matrices, and holographic helmet HUD overlays.
--
-- Color Psychology:
--   - Stealth titanium-navy (#0B111A) replaces pure black to prevent halation while
--     projecting high-tech aerospace focus.
--   - Body code uses calm cryo-ice (#D4ECF7) instead of fatiguing neon white/cyan.
--   - Arc Cyan (#00E5FF), Titanium Gold (#F5B841), and Hot-Rod Crimson (#EF5E5B)
--     create instantaneous hierarchical chunking like a Stark visor display.

local style  = require "core.style"
local common = require "core.common"

local function c(hex) return { common.color(hex) } end

-- Surfaces (Carbon-Titanium Visor Substrate)
style.background          = c "#0B111A" -- Deep Stark stealth titanium navy
style.background2         = c "#070C13" -- HUD panel housing
style.background3         = c "#131E2E" -- Active armor plate highlight
style.text                = c "#D4ECF7" -- Cryo-ice HUD readout
style.dim                 = c "#7391B0" -- Blueprint grid text
style.accent              = c "#00E5FF" -- Arc Reactor Plasma Cyan

-- Caret & selection
style.caret               = c "#00E5FF" -- Glowing Arc caret
style.caret_width         = 2 * SCALE
style.selection           = c "#1B354D" -- Hologram targeting lock
style.line_highlight      = c "#101926"

-- Line numbers
style.line_number         = c "#4F6B8A"
style.line_number2        = c "#00E5FF" -- Active HUD scanline row

-- Dividers & scrollbars
style.divider             = c "#152233"
style.scrollbar           = c "#1F334A"
style.scrollbar2          = c "#3B5E82"
style.scrollbar_track     = c "#070C13"

-- Diagnostics & Drag Overlays
style.nagbar              = c "#EF4444"
style.nagbar_text         = c "#FFFFFF"
style.nagbar_dim          = { common.color "rgba(0, 0, 0, 0.50)" }
style.drag_overlay        = { common.color "rgba(0, 229, 255, 0.14)" }
style.drag_overlay_tab    = c "#00E5FF"
style.good                = c "#6CE5B1"
style.warn                = c "#F5B841"
style.error               = c "#EF5E5B"
style.modified            = c "#00E5FF"

-- Tabs & Titlebar
style.tab_bar_background  = c "#070B11"
style.tab_width           = 200 * SCALE
style.tab_height          = 32 * SCALE
style.titlebar_background = c "#05090E"
style.titlebar_text       = c "#C5DFEE"

-- Syntax tokens (HUD Semantic Hierarchy)
style.syntax["normal"]   = c "#D4ECF7" -- Cryo-ice telemetry text
style.syntax["symbol"]   = c "#95C3DE" -- Sub-system identifier
style.syntax["comment"]  = c "#708DA8" -- CAD blueprint annotation
style.syntax["keyword"]  = c "#F5B841" -- Mark III/LXXXV Titanium Gold
style.syntax["keyword2"] = c "#EF5E5B" -- Hot-Rod Crimson Alloy
style.syntax["number"]   = c "#FF9E57" -- Repulsor Thruster Amber
style.syntax["literal"]  = c "#FF9E57"
style.syntax["string"]   = c "#6CE5B1" -- Bio-telemetry Emerald
style.syntax["operator"] = c "#78BFE0" -- HUD targeting reticle
style.syntax["function"] = c "#38D9F5" -- Arc Reactor Core Cyan
style.syntax["type"]     = c "#7AA8FF" -- F.R.I.D.A.Y. Hologram Cobalt
style.syntax["link"]     = c "#00E5FF"

-- Plugin & Guide Tokens
style.linter_warning     = c "#F5B841"
style.bracketmatch_color = c "#00E5FF"
style.guide              = c "#132030"
style.guide_highlight    = c "#244363"
style.guide_width        = 1

-- Mossy Plugin Chrome Integration
style.mossy = {
  sidebar_bg       = c "#070C13",
  sidebar_text     = c "#A7C4DA",
  sidebar_muted    = c "#6D8CA8",
  active_row       = c "#122133",
  active_row_text  = c "#E6F7FF",
  hover_row        = c "#0E1826",

  activity_bg      = c "#05090E",
  activity_icon    = c "#5E7B96",
  activity_icon_hl = c "#00E5FF", -- Arc Reactor Glow

  status_bg        = c "#0E1B2B", -- Sleek JARVIS telemetry bar
  status_text      = c "#4DF3FF", -- Hologram cyan readout

  terminal_bg      = c "#070B11",
  terminal_text    = c "#D4ECF7",
  indent_guide     = c "#132030",
  border           = c "#192A40",
}

-- Persona metadata for theme_fx plugin
style.theme_fx = {
  family    = "ironman",
  variant   = "dark",
  label     = "IRON MAN #128",
  subtitle  = "\"I'M GOING TO WIN.\"  —  TONY STARK (IRON MAN #128)",
  glyph     = "\u{f0e7}", -- Arc energy icon
  primary   = c "#00E5FF", -- Arc Reactor Cyan
  secondary = c "#F5B841", -- Mark Gold
  tertiary  = c "#EF5E5B", -- Hot-Rod Crimson
}

style.log["INFO"]  = { icon = "i", color = style.text }
style.log["WARN"]  = { icon = "!", color = style.warn }
style.log["ERROR"] = { icon = "!", color = style.error }

style.padding  = { x = 12 * SCALE, y = 6 * SCALE }
style.tab_font = style.font
