-- Offline Built-in 16x16 Pixel-Art Pokemon Sprites (with 2-frame walk/idle animations)
-- Compiled once at module load into cached RLE {x, y, w, color} rectangles so Frame 1
-- renders with zero allocations and zero network latency before PokéAPI upgrades arrive.

local M = {}

local PAL = {
  ["."] = nil,
  K = {  24,  24,  32, 255 }, -- outline black
  W = { 248, 248, 252, 255 }, -- pure white
  Y = { 250, 208,  45, 255 }, -- pikachu yellow
  y = { 215, 160,  22, 255 }, -- dark gold
  R = { 235,  62,  52, 255 }, -- red / cheek / fire
  O = { 245, 132,  48, 255 }, -- orange
  o = { 205,  90,  25, 255 }, -- dark orange
  C = { 248, 224, 155, 255 }, -- cream / belly
  T = {  95, 200, 175, 255 }, -- bulbasaur teal
  t = {  62, 150, 130, 255 }, -- dark teal
  G = {  82, 195,  88, 255 }, -- leaf green
  g = {  48, 138,  58, 255 }, -- dark green
  B = {  86, 178, 232, 255 }, -- squirtle / mudkip blue
  b = {  54, 128, 185, 255 }, -- deep blue
  S = { 165, 108,  68, 255 }, -- shell / eevee brown
  s = { 118,  72,  42, 255 }, -- dark brown
  E = { 196, 148,  92, 255 }, -- eevee light brown
  P = { 126,  92, 178, 255 }, -- gengar purple
  p = {  88,  58, 132, 255 }, -- gengar shadow
  M = { 188, 226, 248, 255 }, -- ice / mudkip belly
}

local function compile_grid(grid)
  local h = #grid
  local w = #grid[1]
  local cells = {}
  for y = 1, h do
    local row_str = grid[y]
    local row = {}
    for x = 1, w do
      row[x] = row_str:sub(x, x)
    end
    cells[y] = row
  end

  local rects = {}
  for y = 1, h do
    local row_y = cells[y]
    for x = 1, w do
      local ch = row_y[x]
      local col = ch and PAL[ch]
      if col then
        local rw = 1
        while x + rw <= w and row_y[x + rw] == ch do
          rw = rw + 1
        end
        local rh = 1
        while y + rh <= h do
          local row_chk = cells[y + rh]
          local ok = true
          for xx = x, x + rw - 1 do
            if row_chk[xx] ~= ch then ok = false; break end
          end
          if not ok then break end
          rh = rh + 1
        end
        for yy = y, y + rh - 1 do
          local row_clr = cells[yy]
          for xx = x, x + rw - 1 do
            row_clr[xx] = false
          end
        end
        rects[#rects + 1] = { x - 1, y - 1, rw, rh, col }
      end
    end
  end
  return rects
end

local function def_sprite(id, name, frames_ascii)
  local compiled = {}
  for i, f in ipairs(frames_ascii) do
    compiled[i] = compile_grid(f)
  end
  return {
    format = 2,
    id = id,
    name = name,
    shiny = false,
    w = #frames_ascii[1][1],
    h = #frames_ascii[1],
    frames = compiled,
    is_builtin = true,
  }
end

M.STARTERS = {
  pikachu = def_sprite(25, "Pikachu", {
    {
      "..K..........K..",
      ".KYK........KYK.",
      ".KYyK..KK..KyYK.",
      "..KYYKYYYYKYYK..",
      "..KYYYYYYYYYYK..",
      ".KYYKYYYYYYKYYK.",
      ".KYRKYYKYKKYRYK.",
      "..KYYYYYYYYYYK..",
      "...KYYYYYYYYK...",
      "..KYYYYYYYYYYK..",
      ".KYYYYYYYYYYYYK.",
      ".KyYYYYYYYYYYyK.",
      "..KYYYYYYYYYYK..",
      "...KYYKKKKYYK...",
      "...KYK....KYK...",
      "...KK......KK...",
    },
    {
      "................",
      "..K..........K..",
      ".KYK........KYK.",
      ".KYyK..KK..KyYK.",
      "..KYYKYYYYKYYK..",
      "..KYYYYYYYYYYK..",
      ".KYYKYYYYYYKYYK.",
      ".KYRKYYKYKKYRYK.",
      "..KYYYYYYYYYYK..",
      "...KYYYYYYYYK...",
      "..KYYYYYYYYYYK..",
      ".KYYYYYYYYYYYYK.",
      ".KyYYYYYYYYYYyK.",
      "..KYYKKKKYYKK...",
      "..KYK......KYK..",
      "..KK........KK..",
    },
  }),

  charmander = def_sprite(4, "Charmander", {
    {
      "......KKKK......",
      ".....KOOOOK.....",
      "....KOOOOOOK....",
      "...KOOKOOOKOK...",
      "...KOOOOOOOOK...",
      "....KOOOOOOK....",
      "....KOCCCCOK..K.",
      "...KOOCCCCOOKKYK",
      "...KOCCCCCCOKORK",
      "...KOCCCCCCOKOK.",
      "....KOOCCOOOKK..",
      "....KOOOOOOOK...",
      "....KOOOOOOOK...",
      "....KOO..OOK....",
      "....KWK..KWK....",
      "....KK....KK....",
    },
    {
      "................",
      "......KKKK......",
      ".....KOOOOK.....",
      "....KOOOOOOK....",
      "...KOOKOOOKOK...",
      "...KOOOOOOOOK...",
      "....KOOOOOOK..K.",
      "....KOCCCCOK.KYK",
      "...KOOCCCCOOKORK",
      "...KOCCCCCCOKOK.",
      "....KOOCCOOOKK..",
      "....KOOOOOOOK...",
      "....KOOOOOOOK...",
      "...KOO....OOK...",
      "...KWK....KWK...",
      "...KK......KK...",
    },
  }),

  bulbasaur = def_sprite(1, "Bulbasaur", {
    {
      ".....KK..KK.....",
      "....KGGKKGGK....",
      "...KGGGGGGGGK...",
      "..KGGgGGGGgGGK..",
      "..KGGGGGGGGGGK..",
      ".KKKKTTTTTTKKKK.",
      "KTTTTTRTTTTRTTTK",
      "KTTTTTTTTTTTTTTK",
      "KTTTtTTTTTTtTTTK",
      "KTTTTTTKKTTTTTTK",
      ".KTTTTTTTTTTTTK.",
      ".KTTtTTTTTTtTTK.",
      "..KTTKKKKKKTTK..",
      "..KTTK....KTTK..",
      "..KTWK....KWTK..",
      "..KKK......KKK..",
    },
    {
      "................",
      ".....KK..KK.....",
      "....KGGKKGGK....",
      "...KGGGGGGGGK...",
      "..KGGgGGGGgGGK..",
      "..KGGGGGGGGGGK..",
      ".KKKKTTTTTTKKKK.",
      "KTTTTTRTTTTRTTTK",
      "KTTTTTTTTTTTTTTK",
      "KTTTtTTTTTTtTTTK",
      "KTTTTTTKKTTTTTTK",
      ".KTTTTTTTTTTTTK.",
      "..KTTtTTTTtTTK..",
      "..KTTK....KTTK..",
      "...KTWK..KWTK...",
      "...KKK....KKK...",
    },
  }),

  squirtle = def_sprite(7, "Squirtle", {
    {
      ".....KKKKK......",
      "....KBBBBBK.....",
      "...KBBBBBBBK....",
      "...KBKBBBBKBK...",
      "...KBBBBBBBBK...",
      "....KBBBBBBK....",
      "...KBCCCCCCBK...",
      "..KBBCCCCCCBBSK.",
      "..KBBCCCCCCBBSSK",
      "..KBBCCCCCCBBSSK",
      "...KBCCCCCCBSSK.",
      "...KBBBBBBBBBKK.",
      "...KBBBBBBBBBK..",
      "....KBB..BBK....",
      "....KBB..BBK....",
      "....KKK..KKK....",
    },
    {
      "................",
      ".....KKKKK......",
      "....KBBBBBK.....",
      "...KBBBBBBBK....",
      "...KBKBBBBKBK...",
      "...KBBBBBBBBK...",
      "....KBBBBBBK....",
      "...KBCCCCCCBK...",
      "..KBBCCCCCCBBSK.",
      "..KBBCCCCCCBBSSK",
      "..KBBCCCCCCBBSSK",
      "...KBCCCCCCBSSK.",
      "...KBBBBBBBBBKK.",
      "...KBB....BBK...",
      "..KBBK....KBBK..",
      "..KKK......KKK..",
    },
  }),

  eevee = def_sprite(133, "Eevee", {
    {
      ".KK..........KK.",
      "KESK........KSEK",
      "KESSK..KK..KSSEK",
      ".KESKKEEEEKKSEK.",
      "..KEEEEEEEEEEEK.",
      "..KEKKEEEEKKEEK.",
      "..KEEEEEEEEEEEK.",
      "...KEEKCCKEEEK..",
      "..KCCCCCCCCCCK..",
      "..KCCCSSSSCCCK..",
      "...KSSSSSSSSK...",
      "...KEEEEEEEEK...",
      "..KSEEEEEEESK...",
      "...KEEK..KEEK...",
      "...KESK..KSEK...",
      "...KKK....KKK...",
    },
    {
      "................",
      ".KK..........KK.",
      "KESK........KSEK",
      "KESSK..KK..KSSEK",
      ".KESKKEEEEKKSEK.",
      "..KEEEEEEEEEEEK.",
      "..KEKKEEEEKKEEK.",
      "..KEEEEEEEEEEEK.",
      "...KEEKCCKEEEK..",
      "..KCCCCCCCCCCK..",
      "..KCCCSSSSCCCK..",
      "...KSSSSSSSSK...",
      "...KEEEEEEEEK...",
      "..KEEK....KEEK..",
      "..KESK....KSEK..",
      "..KKK......KKK..",
    },
  }),

  gengar = def_sprite(94, "Gengar", {
    {
      ".KK....KK....KK.",
      "KPPK..KPPK..KPPK",
      "KPPPKKPPPPKKPPPK",
      ".KPPPPPPPPPPPPK.",
      ".KPPPPPPPPPPPPK.",
      "KPPPRKPPPPKRPPPK",
      "KPPPRRPPPPRRPPPK",
      "KPPPPPPPPPPPPPPK",
      "KPPPWWWWWWWWPPPK",
      "KPPPWKWWWWKWPPPK",
      "KPPPPWWWWWWPPPPK",
      ".KPPPPPPPPPPPPK.",
      ".KPPpPPPPPPpPPK.",
      "..KPPK....KPPK..",
      "..KPPK....KPPK..",
      "..KKK......KKK..",
    },
    {
      "................",
      ".KK....KK....KK.",
      "KPPK..KPPK..KPPK",
      "KPPPKKPPPPKKPPPK",
      ".KPPPPPPPPPPPPK.",
      ".KPPPPPPPPPPPPK.",
      "KPPPRKPPPPKRPPPK",
      "KPPPRRPPPPRRPPPK",
      "KPPPPPPPPPPPPPPK",
      "KPPPWWWWWWWWPPPK",
      "KPPPWKWWWWKWPPPK",
      "KPPPPWWWWWWPPPPK",
      ".KPPPPPPPPPPPPK.",
      "..KPPK....KPPK..",
      "...KPPK..KPPK...",
      "...KKK....KKK...",
    },
  }),

  mudkip = def_sprite(258, "Mudkip", {
    {
      "......KKK.......",
      ".....KBBBK......",
      "....KBBBBBK.....",
      "....KBBBBBK.....",
      "...KBBBBBBBK....",
      ".KKKBBBBBBBK....",
      "KOOOKBKBBKBK....",
      "KOOOKBBBBBBK....",
      ".KKKBBMMMMBK....",
      "....KBBBBBBK....",
      "...KBBBBBBBBK...",
      "...KBMBBBBMBK...",
      "....KBBBBBBK....",
      "....KBB..BBK....",
      "....KBK..KBK....",
      "....KK....KK....",
    },
    {
      "................",
      "......KKK.......",
      ".....KBBBK......",
      "....KBBBBBK.....",
      "....KBBBBBK.....",
      "...KBBBBBBBK....",
      ".KKKBBBBBBBK....",
      "KOOOKBKBBKBK....",
      "KOOOKBBBBBBK....",
      ".KKKBBMMMMBK....",
      "....KBBBBBBK....",
      "...KBBBBBBBBK...",
      "...KBMBBBBMBK...",
      "...KBB....BBK...",
      "..KBK......KBK..",
      "..KK........KK..",
    },
  }),
}

-- Indexed order for random/preset spawning
M.DEFAULT_ROSTER = { "pikachu", "mudkip", "charmander", "eevee", "bulbasaur", "squirtle", "gengar" }

-- Known elemental types for fast offline trait assignment across iconic species
M.SPECIES_TYPES = {
  pikachu    = { "electric" }, raichu = { "electric" }, jolteon = { "electric" }, shinx = { "electric" },
  charmander = { "fire" }, charmeleon = { "fire" }, charizard = { "fire", "flying" },
  vulpix     = { "fire" }, ninetales = { "fire" }, flareon = { "fire" }, growlithe = { "fire" },
  arcanine   = { "fire" }, cyndaquil = { "fire" }, torchic = { "fire" }, chimchar = { "fire" },
  tepig      = { "fire" }, fuecoco = { "fire" }, chandelure = { "ghost", "fire" },
  bulbasaur  = { "grass", "poison" }, ivysaur = { "grass", "poison" }, venusaur = { "grass", "poison" },
  chikorita  = { "grass" }, treecko = { "grass" }, turtwig = { "grass" }, snivy = { "grass" },
  rowlet     = { "grass", "flying" }, sprigatito = { "grass" }, scyther = { "bug", "flying" },
  squirtle   = { "water" }, wartortle = { "water" }, blastoise = { "water" }, mudkip = { "water" },
  totodile   = { "water" }, piplup = { "water" }, oshawott = { "water" }, froakie = { "water" },
  greninja   = { "water", "dark" }, vaporeon = { "water" }, lapras = { "water", "ice" },
  gyarados   = { "water", "flying" }, quaxly = { "water" },
  gengar     = { "ghost", "poison" }, gastly = { "ghost", "poison" }, haunter = { "ghost", "poison" },
  mimikyu    = { "ghost", "fairy" }, dragapult = { "dragon", "ghost" }, sableye = { "dark", "ghost" },
  mew        = { "psychic" }, mewtwo = { "psychic" }, alakazam = { "psychic" }, abra = { "psychic" },
  espeon     = { "psychic" }, gardevoir = { "psychic", "fairy" }, lugia = { "psychic", "flying" },
  metagross  = { "steel", "psychic" }, latias = { "dragon", "psychic" }, latios = { "dragon", "psychic" },
  eevee      = { "normal" }, snorlax = { "normal" }, ditto = { "normal" }, togepi = { "fairy" },
  sylveon    = { "fairy" }, tinkaton = { "fairy", "steel" },
  lucario    = { "fighting", "steel" }, riolu = { "fighting" }, scizor = { "bug", "steel" },
  machamp    = { "fighting" }, rayquaza = { "dragon", "flying" }, dragonite = { "dragon", "flying" },
  garchomp   = { "dragon", "ground" }, hydreigon = { "dark", "dragon" }, tyranitar = { "rock", "dark" },
  umbreon    = { "dark" }, absol = { "dark" }, darkrai = { "dark" }, zoroark = { "dark" },
  ["25"] = { "electric" }, ["4"] = { "fire" }, ["1"] = { "grass", "poison" },
  ["7"]  = { "water" }, ["133"] = { "normal" }, ["94"] = { "ghost", "poison" },
  ["258"] = { "water" }, ["151"] = { "psychic" }, ["150"] = { "psychic" }, ["249"] = { "psychic", "flying" },
  ["282"] = { "psychic", "fairy" }, ["384"] = { "dragon", "flying" }, ["448"] = { "fighting", "steel" },
}

local FLOATER_SPECIES = {
  gastly = true, haunter = true, gengar = true, mew = true, mewtwo = true,
  lugia = true, rayquaza = true, dragonite = true, latias = true, latios = true,
  chandelure = true, darkrai = true, butterfree = true, hydreigon = true, dragapult = true,
}

local HOPPER_SPECIES = {
  pikachu = true, mudkip = true, torchic = true, froakie = true, scorbunny = true,
  togepi = true, mimikyu = true, shinx = true, sprigatito = true, eevee = true,
}

function M.infer_types(query, spr)
  if spr and type(spr.types) == "table" and #spr.types > 0 then
    return spr.types
  end
  local q = tostring(query or ""):lower():gsub("^%s*(.-)%s*$", "%1")
  if M.SPECIES_TYPES[q] then return M.SPECIES_TYPES[q] end
  if spr and spr.id and M.SPECIES_TYPES[tostring(spr.id)] then
    return M.SPECIES_TYPES[tostring(spr.id)]
  end
  return { "normal" }
end

function M.infer_move_style(query, types)
  local q = tostring(query or ""):lower()
  if FLOATER_SPECIES[q] then return "float" end
  if HOPPER_SPECIES[q] then return "hop" end
  for _, t in ipairs(types or {}) do
    if t == "ghost" or t == "psychic" then return "float" end
  end
  return "walk"
end

function M.get(query)
  if type(query) ~= "string" and type(query) ~= "number" then return M.STARTERS.pikachu end
  local q = tostring(query):lower():gsub("^%s*(.-)%s*$", "%1")
  if M.STARTERS[q] then return M.STARTERS[q] end
  for _, spr in pairs(M.STARTERS) do
    if tostring(spr.id) == q then return spr end
  end
  return M.STARTERS.pikachu
end

return M
