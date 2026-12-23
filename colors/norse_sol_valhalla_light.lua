-- mod-version:3
-- Norse Mythology (Light): Sol & Valhalla Marble
-- Inspired by Skoll (chaser of the Sun), Sol's golden chariot, Freya's amber tears,
-- Asgardian marble halls, and carved Elder Futhark runestones.
--
-- Color Psychology:
--   - Warm sunlit vellum (#F4EFE3) eliminates blinding #FFFFFF lightbox glare.
--   - Deep obsidian-carved ink (#262B34) delivers crisp daylight contrast without harshness.
--   - Grounded earth, fjord cobalt, and amethyst inks allow rapid cognitive code scanning.

local style  = require "core.style"
local common = require "core.common"

local function c(hex) return { common.color(hex) } end

-- Surfaces (Valhalla Vellum & Sunlit Runestone)
style.background          = c "#F4EFE3" -- Warm Asgardian parchment
style.background2         = c "#EAE2D0" -- Runestone sidebar
style.background3         = c "#DDD2BA" -- Active chiselled surface
style.text                = c "#262B34" -- Obsidian epigraphic ink
style.dim                 = c "#575043" -- Weathered slate
style.accent              = c "#824D00" -- Skoll burnished amber gold

-- Caret & selection
style.caret               = c "#A63D2B" -- Tyr iron-red caret
style.caret_width         = 2 * SCALE
style.selection           = c "#DED0B2" -- Warm golden-vellum highlight
style.line_highlight      = c "#ECE5D4"

-- Line numbers
style.line_number         = c "#706654"
style.line_number2        = c "#6B4200" -- Sun-gold active line

-- Dividers & scrollbars
style.divider             = c "#D3C7AE"
style.scrollbar           = c "#CEC1A6"
style.scrollbar2          = c "#A6987C"
style.scrollbar_track     = c "#EAE2D0"

-- Diagnostics & Drag Overlays
style.nagbar              = c "#B22222"
style.nagbar_text         = c "#FFFFFF"
style.nagbar_dim          = { common.color "rgba(0, 0, 0, 0.45)" }
style.drag_overlay        = { common.color "rgba(130, 77, 0, 0.14)" }
style.drag_overlay_tab    = c "#824D00"
style.good                = c "#2B662A"
style.warn                = c "#965A00"
style.error               = c "#B22222"
style.modified            = c "#156594"

-- Tabs & Titlebar
style.tab_bar_background  = c "#E5DCC8"
style.tab_width           = 200 * SCALE
style.tab_height          = 32 * SCALE
style.titlebar_background = c "#DDD3BC"
style.titlebar_text       = c "#2C313B"

-- Syntax tokens (Daylight High-Legibility Nordic Inks)
style.syntax["normal"]   = c "#262B34"
style.syntax["symbol"]   = c "#3A4454"
style.syntax["comment"]  = c "#645C4B" -- Weathered stone ash
style.syntax["keyword"]  = c "#7B369E" -- Odinic royal amethyst
style.syntax["keyword2"] = c "#B0422C" -- Tyr forged crimson
style.syntax["number"]   = c "#8E4F00" -- Skoll solar bronze
style.syntax["literal"]  = c "#8E4F00"
style.syntax["string"]   = c "#3B6B33" -- Yggdrasil midgard pine
style.syntax["operator"] = c "#556173" -- Mjolnir forged iron
style.syntax["function"] = c "#156594" -- Thor fjord cobalt
style.syntax["type"]     = c "#0F7468" -- Jormungandr deep sea-teal
style.syntax["link"]     = c "#156594"

-- Plugin & Guide Tokens
style.linter_warning     = c "#B87A14"
style.bracketmatch_color = c "#7B369E"
style.guide              = c "#DFD6C2"
style.guide_highlight    = c "#B8A889"
style.guide_width        = 1

-- Mossy Plugin Chrome Integration (Full Cohesive Daylight Light Mode)
style.mossy = {
  sidebar_bg       = c "#EAE2D0",
  sidebar_text     = c "#323842",
  sidebar_muted    = c "#585143",
  active_row       = c "#DCD1B8",
  active_row_text  = c "#1D2229",
  hover_row        = c "#E3DAC5",

  activity_bg      = c "#E0D6C0",
  activity_icon    = c "#5A5244",
  activity_icon_hl = c "#824D00", -- Skoll Solar Gold highlight

  status_bg        = c "#D8CCA9", -- Warm sun-gold brass bar
  status_text      = c "#242932", -- Crisp dark ink

  terminal_bg      = c "#EFE9DA", -- Soft parchment terminal
  terminal_text    = c "#262B34",
  indent_guide     = c "#DFD6C2",
  border           = c "#CFC2A8",
}

-- Persona metadata for theme_fx plugin
style.theme_fx = {
  family      = "norse",
  variant     = "light",
  label       = "GRIMNISMAL · YGGDRASIL",
  subtitle    = "\"GREEN OVER WEIRD'S WELL IT STANDS FOREVER\"  —  GRIMNISMAL",
  glyph       = "\u{f185}", -- Solar Skoll icon
  primary     = c "#B87A14", -- Valhalla gold
  secondary   = c "#156594", -- Thor fjord blue
  tertiary    = c "#0F7468", -- Jormungandr teal
  badge_color = c "#144F75", -- Deep fjord ink for statusbar contrast
}

style.log["INFO"]  = { icon = "i", color = style.text }
style.log["WARN"]  = { icon = "!", color = style.warn }
style.log["ERROR"] = { icon = "!", color = style.error }

style.padding  = { x = 12 * SCALE, y = 6 * SCALE }
style.tab_font = style.font
