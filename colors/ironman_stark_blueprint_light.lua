-- mod-version:3
-- Iron Man (Light): Stark Lab Blueprint
-- Inspired by Tony Stark's sunlit Malibu workshop, white/titanium Mark XXXIX armor,
-- clean CAD schematic blueprints, and cobalt-gold engineering precision.
--
-- Color Psychology:
--   - Anti-glare titanium alabaster (#EEF4FA) avoids harsh #FFFFFF whiteout while
--     delivering clean, analytical architectural clarity in bright environments.
--   - Deep aerospace graphite-navy (#182538) + CAD cerulean & hot-rod crimson
--     provide maximum legibility with zero eye fatigue.

local style  = require "core.style"
local common = require "core.common"

local function c(hex) return { common.color(hex) } end

-- Surfaces (Titanium Alabaster & Holographic Schematic Paper)
style.background          = c "#EEF4FA" -- Anti-glare Malibu lab surface
style.background2         = c "#E2ECF6" -- Brushed alloy sidebar
style.background3         = c "#D0E0F0" -- Active CAD cell
style.text                = c "#182538" -- Deep aerospace navy ink
style.dim                 = c "#495E78" -- Schematic blueprint slate
style.accent              = c "#005E96" -- Deep Arc-Reactor Cerulean

-- Caret & selection
style.caret               = c "#B21E1E" -- Hot-Rod Red precision caret
style.caret_width         = 2 * SCALE
style.selection           = c "#C7DCF0" -- Crisp cyan-tinted CAD highlight
style.line_highlight      = c "#E4EEF8"

-- Line numbers
style.line_number         = c "#617892"
style.line_number2        = c "#005E96" -- Active cobalt line indicator

-- Dividers & scrollbars
style.divider             = c "#C5D5E6"
style.scrollbar           = c "#B8CCE0"
style.scrollbar2          = c "#88A4C2"
style.scrollbar_track     = c "#E2ECF6"

-- Diagnostics & Drag Overlays
style.nagbar              = c "#B91C1C"
style.nagbar_text         = c "#FFFFFF"
style.nagbar_dim          = { common.color "rgba(0, 0, 0, 0.45)" }
style.drag_overlay        = { common.color "rgba(0, 94, 150, 0.14)" }
style.drag_overlay_tab    = c "#005E96"
style.good                = c "#1D7348"
style.warn                = c "#9A5B04"
style.error               = c "#B21E1E"
style.modified            = c "#005E96"

-- Tabs & Titlebar
style.tab_bar_background  = c "#DCE7F3"
style.tab_width           = 200 * SCALE
style.tab_height          = 32 * SCALE
style.titlebar_background = c "#D2DFEE"
style.titlebar_text       = c "#1B2A3E"

-- Syntax tokens (Precision Engineering Daylight Palette)
style.syntax["normal"]   = c "#182538"
style.syntax["symbol"]   = c "#2B4260"
style.syntax["comment"]  = c "#59718A" -- Blueprint draft annotation
style.syntax["keyword"]  = c "#A61C1C" -- Hot-Rod Crimson Alloy
style.syntax["keyword2"] = c "#9A5B04" -- Brushed Titanium Gold
style.syntax["number"]   = c "#A64800" -- Repulsor Copper-Amber
style.syntax["literal"]  = c "#A64800"
style.syntax["string"]   = c "#1D7348" -- Telemetry Emerald
style.syntax["operator"] = c "#3E5D7C" -- CAD Calibration Steel
style.syntax["function"] = c "#006FA6" -- Deep Arc-Reactor Blue
style.syntax["type"]     = c "#097674" -- Holographic Diagnostic Teal
style.syntax["link"]     = c "#0077B6"

-- Plugin & Guide Tokens
style.linter_warning     = c "#B86E00"
style.bracketmatch_color = c "#0077B6"
style.guide              = c "#D8E4F0"
style.guide_highlight    = c "#AEC6DF"
style.guide_width        = 1

-- Mossy Plugin Chrome Integration (Full Cohesive Lab Blueprint Light Mode)
style.mossy = {
  sidebar_bg       = c "#E2ECF6",
  sidebar_text     = c "#213248",
  sidebar_muted    = c "#4D647E",
  active_row       = c "#CEDFEF",
  active_row_text  = c "#101B29",
  hover_row        = c "#DAE7F4",

  activity_bg      = c "#D6E3F0",
  activity_icon    = c "#4A627D",
  activity_icon_hl = c "#005E96", -- Arc Cerulean highlight

  status_bg        = c "#CFDCEB", -- Brushed titanium telemetry bar
  status_text      = c "#142336", -- Crisp navy telemetry text

  terminal_bg      = c "#EAF1F8", -- Light blueprint terminal
  terminal_text    = c "#182538",
  indent_guide     = c "#D8E4F0",
  border           = c "#C0D1E3",
}

-- Persona metadata for theme_fx plugin
style.theme_fx = {
  family      = "ironman",
  variant     = "light",
  label       = "STARK · BELIEVE",
  subtitle    = "\"YOU CAN REALIZE YOUR DREAM, AS LONG AS IT'S GOT ENOUGH NIGHTMARE IN IT.\"  —  IRON MAN",
  glyph       = "\u{f2db}", -- Microchip / Engineering core icon
  primary     = c "#0077B6", -- Arc Cerulean
  secondary   = c "#A61C1C", -- Hot-Rod Crimson
  tertiary    = c "#9A5B04", -- Titanium Gold
  badge_color = c "#004F80", -- Deep aerospace cerulean for statusbar contrast
}

style.log["INFO"]  = { icon = "i", color = style.text }
style.log["WARN"]  = { icon = "!", color = style.warn }
style.log["ERROR"] = { icon = "!", color = style.error }

style.padding  = { x = 12 * SCALE, y = 6 * SCALE }
style.tab_font = style.font
