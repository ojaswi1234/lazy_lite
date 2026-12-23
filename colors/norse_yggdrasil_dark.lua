-- mod-version:3
-- Norse Mythology (Dark): Yggdrasil Night
-- Inspired by Odin (Huginn & Muninn / Ash Cloak), Thor (Mjolnir Storm-Arc),
-- Loki (Shape-shifter Ember & Venom), Jormungandr (Midgard Sea-Serpent Teal),
-- Hati (Lunar Frost Silver), and the halls of Valhalla.
--
-- Color Psychology:
--   - Deep fjord slate (#0F141D) avoids #000000 halation & minimizes night-time HEV glare.
--   - Desaturated cool/sage base tokens lower visual fatigue across multi-hour sessions.
--   - High-arousal ember/gold accents are reserved cleanly for modifiers, warnings & literals.

local style  = require "core.style"
local common = require "core.common"

local function c(hex) return { common.color(hex) } end

-- Surfaces (Ginnungagap & Fjord Slate)
style.background          = c "#0F141D" -- Deep Nordic fjord night
style.background2         = c "#0B0F16" -- Shadowed slate sidebars / tabs
style.background3         = c "#18202E" -- Active rows / stone panels
style.text                = c "#D6DFEC" -- Hati lunar frost parchment
style.dim                 = c "#8092AB" -- Muted runestone grey
style.accent              = c "#63D2FF" -- Thor Mjolnir storm-arc cyan

-- Caret & selection
style.caret               = c "#E5B85A" -- Odinic Hearth / Valhalla gold
style.caret_width         = 2 * SCALE
style.selection           = c "#23364D" -- Deep glacial fjord selection
style.line_highlight      = c "#151C28"

-- Line numbers
style.line_number         = c "#586A85"
style.line_number2        = c "#E5B85A" -- Valhalla gold active line marker

-- Dividers & scrollbars
style.divider             = c "#1B2534"
style.scrollbar           = c "#27354A"
style.scrollbar2          = c "#4B617F"
style.scrollbar_track     = c "#0B0F16"

-- Diagnostics & Drag Overlays
style.nagbar              = c "#DC3545"
style.nagbar_text         = c "#FFFFFF"
style.nagbar_dim          = { common.color "rgba(0, 0, 0, 0.50)" }
style.drag_overlay        = { common.color "rgba(99, 210, 255, 0.14)" }
style.drag_overlay_tab    = c "#63D2FF"
style.good                = c "#8CD790"
style.warn                = c "#EBB55F"
style.error               = c "#FF7E67"
style.modified            = c "#63D2FF"

-- Tabs & Titlebar
style.tab_bar_background  = c "#0A0E14"
style.tab_width           = 200 * SCALE
style.tab_height          = 32 * SCALE
style.titlebar_background = c "#080B10"
style.titlebar_text       = c "#CBD6E6"

-- Syntax tokens (Mythic Semantic Chunking)
style.syntax["normal"]   = c "#D6DFEC" -- Máni frost silver-white
style.syntax["symbol"]   = c "#9BB8DA" -- Bifrost mist silver
style.syntax["comment"]  = c "#7587A1" -- Odin's grey wanderer cloak (WCAG AA muted)
style.syntax["keyword"]  = c "#C792EA" -- Seiðr / Bifrost twilight amethyst
style.syntax["keyword2"] = c "#FF7E67" -- Muspelheim ember / Surtr flame
style.syntax["number"]   = c "#EBB55F" -- Sköll solar amber / Draupnir gold
style.syntax["literal"]  = c "#EBB55F" -- Valhalla hearth gold
style.syntax["string"]   = c "#8CD790" -- Yggdrasil world-ash leaf sage
style.syntax["operator"] = c "#8FB8DF" -- Mjölnir forged steel
style.syntax["function"] = c "#63D2FF" -- Thor lightning-arc cyan
style.syntax["type"]     = c "#2ED8B6" -- Jörmungandr sea-serpent teal
style.syntax["link"]     = c "#63D2FF"

-- Plugin & Guide Tokens
style.linter_warning     = c "#EBB55F"
style.bracketmatch_color = c "#63D2FF"
style.guide              = c "#1A2332"
style.guide_highlight    = c "#3A4E6B"
style.guide_width        = 1

-- Mossy Plugin Chrome Integration
style.mossy = {
  sidebar_bg       = c "#0B0F16",
  sidebar_text     = c "#B5C3D6",
  sidebar_muted    = c "#7D8FA8",
  active_row       = c "#182130",
  active_row_text  = c "#E8EFFA",
  hover_row        = c "#131A26",

  activity_bg      = c "#080B10",
  activity_icon    = c "#6D7E96",
  activity_icon_hl = c "#63D2FF", -- Mjölnir storm glow

  status_bg        = c "#161F2D", -- Valhalla iron-slate bar
  status_text      = c "#E5B85A", -- Gold runes on iron

  terminal_bg      = c "#0A0E14",
  terminal_text    = c "#D6DFEC",
  indent_guide     = c "#1A2332",
  border           = c "#222E40",
}

-- Persona metadata for theme_fx plugin
style.theme_fx = {
  family    = "norse",
  variant   = "dark",
  label     = "HAVAMAL · HONOR",
  subtitle  = "\"CATTLE DIE, KINSMEN DIE; THE GOOD NAME NEVER DIES\"  —  HAVAMAL",
  glyph     = "\u{f186}", -- Lunar Hati icon
  primary   = c "#63D2FF", -- Mjolnir cyan
  secondary = c "#E5B85A", -- Valhalla gold
  tertiary  = c "#2ED8B6", -- Jormungandr teal
}

style.log["INFO"]  = { icon = "i", color = style.text }
style.log["WARN"]  = { icon = "!", color = style.warn }
style.log["ERROR"] = { icon = "!", color = style.error }

style.padding  = { x = 12 * SCALE, y = 6 * SCALE }
style.tab_font = style.font
