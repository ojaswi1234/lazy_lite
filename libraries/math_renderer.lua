-- Pure Lua LaTeX Math & Unicode Symbol Compiler
-- Converts $...$, $$...$$, \(...\), \[...\], and outside-code LaTeX commands
-- into crisp Unicode mathematical typography without corrupting code blocks or currency.

local M = {}

local SUP_MAP = {
  ["0"] = "⁰", ["1"] = "¹", ["2"] = "²", ["3"] = "³", ["4"] = "⁴",
  ["5"] = "⁵", ["6"] = "⁶", ["7"] = "⁷", ["8"] = "⁸", ["9"] = "⁹",
  ["+"] = "⁺", ["-"] = "⁻", ["="] = "⁼", ["("] = "⁽", [")"] = "⁾",
  ["a"] = "ᵃ", ["b"] = "ᵇ", ["c"] = "ᶜ", ["d"] = "ᵈ", ["e"] = "ᵉ",
  ["f"] = "ᶠ", ["g"] = "ᵍ", ["h"] = "ʰ", ["i"] = "ⁱ", ["j"] = "ʲ",
  ["k"] = "ᵏ", ["l"] = "ˡ", ["m"] = "ᵐ", ["n"] = "ⁿ", ["o"] = "ᵒ",
  ["p"] = "ᵖ", ["r"] = "ʳ", ["s"] = "ˢ", ["t"] = "ᵗ", ["u"] = "ᵘ",
  ["v"] = "ᵛ", ["w"] = "ʷ", ["x"] = "ˣ", ["y"] = "ʸ", ["z"] = "ᶻ",
}

local SUB_MAP = {
  ["0"] = "₀", ["1"] = "₁", ["2"] = "₂", ["3"] = "₃", ["4"] = "₄",
  ["5"] = "₅", ["6"] = "₆", ["7"] = "₇", ["8"] = "₈", ["9"] = "₉",
  ["+"] = "₊", ["-"] = "₋", ["="] = "₌", ["("] = "₍", [")"] = "₎",
  ["a"] = "ₐ", ["e"] = "ₑ", ["h"] = "ₕ", ["i"] = "ᵢ", ["j"] = "ⱼ",
  ["k"] = "ₖ", ["l"] = "ₗ", ["m"] = "ₘ", ["n"] = "ₙ", ["o"] = "ₒ",
  ["p"] = "ₚ", ["r"] = "ᵣ", ["s"] = "ₛ", ["t"] = "ₜ", ["u"] = "ᵤ",
  ["v"] = "ᵥ", ["x"] = "ₓ",
}

local BB_MAP = {
  R = "ℝ", N = "ℕ", Z = "ℤ", Q = "ℚ", C = "ℂ", P = "ℙ", H = "ℍ", E = "𝔼",
}

local FRAC_MAP = {
  ["1/2"] = "½", ["1/3"] = "⅓", ["2/3"] = "⅔",
  ["1/4"] = "¼", ["3/4"] = "¾", ["1/5"] = "⅕",
  ["1/6"] = "⅙", ["1/8"] = "⅛",
}

local SYMBOLS = {
  -- Arrows (all directions, double, long, extensible defaults, harpoons, negated)
  rightarrow = "→", ["to"] = "→", longrightarrow = "⟶", xrightarrow = "⟶",
  leftarrow = "←", gets = "←", longleftarrow = "⟵", xleftarrow = "⟵",
  leftrightarrow = "↔", longleftrightarrow = "⟷", xleftrightarrow = "⟷",
  Rightarrow = "⇒", implies = "⇒", Longrightarrow = "⟹", xRightarrow = "⟹",
  Leftarrow = "⇐", impliedby = "⇐", Longleftarrow = "⟸", xLeftarrow = "⟸",
  Leftrightarrow = "⇔", iff = "⇔", Longleftrightarrow = "⟺", xLeftrightarrow = "⟺",
  mapsto = "↦", longmapsto = "⟼", xmapsto = "⟼",
  uparrow = "↑", downarrow = "↓", updownarrow = "↕",
  Uparrow = "⇑", Downarrow = "⇓", Updownarrow = "⇕",
  nearrow = "↗", searrow = "↘", swarrow = "↙", nwarrow = "↖",
  hookrightarrow = "↪", hookleftarrow = "↩", xhookrightarrow = "↪", xhookleftarrow = "↩",
  twoheadrightarrow = "↠", twoheadleftarrow = "↞",
  rightharpoonup = "⇀", rightharpoondown = "⇁",
  leftharpoonup = "↼", leftharpoondown = "↽",
  rightleftharpoons = "⇌", leftrightharpoons = "⇌",
  rightleftarrows = "⇄", leftrightarrows = "⇆",
  nrightarrow = "↛", nleftarrow = "↚",
  leadsto = "⇝", rightsquigarrow = "⇝",

  -- Relational & Comparison
  le = "≤", leq = "≤", leqslant = "≤",
  ge = "≥", geq = "≥", geqslant = "≥",
  neq = "≠", ne = "≠",
  approx = "≈", simeq = "≃", cong = "≅", sim = "∼",
  equiv = "≡", notequiv = "≢",
  propto = "∝",
  ll = "≪", gg = "≫",
  prec = "≺", succ = "≻", preceq = "≼", succeq = "≽",
  doteq = "≐", triangleq = "≜", asymp = "≍",
  mid = "∣", nmid = "∤", parallel = "∥", nparallel = "∦",
  perp = "⊥", angle = "∠",

  -- Operators & Arithmetic
  times = "×", div = "÷", pm = "±", mp = "∓",
  cdot = "⋅", cdotp = "⋅", centerdot = "⋅",
  cdots = "⋯", ldots = "…", vdots = "⋮", ddots = "⋱", dots = "…",
  ast = "∗", star = "⋆", circ = "∘", bullet = "•",
  oplus = "⊕", ominus = "⊖", otimes = "⊗", oslash = "⊘", odot = "⊙",
  setminus = "∖", smallsetminus = "∖",
  dagger = "†", ddagger = "‡",
  prime = "′",

  -- Set Theory & Logic
  ["in"] = "∈", notin = "∉", ni = "∋", owns = "∋",
  subset = "⊂", subseteq = "⊆", nsubset = "⊄", subsetneq = "⊊",
  supset = "⊃", supseteq = "⊇", nsupset = "⊅", supsetneq = "⊋",
  cup = "∪", bigcup = "⋃", cap = "∩", bigcap = "⋂",
  uplus = "⊎", sqcup = "⊔", sqcap = "⊓",
  emptyset = "∅", varnothing = "∅",
  forall = "∀", exists = "∃", nexists = "∄",
  neg = "¬", lnot = "¬",
  land = "∧", wedge = "∧", bigwedge = "⋀",
  lor = "∨", vee = "∨", bigvee = "⋁",
  top = "⊤", bot = "⊥",
  vdash = "⊢", dashv = "⊣", models = "⊨",
  therefore = "∴", because = "∵",

  -- Calculus & Big Ops
  sum = "∑", prod = "∏", coprod = "∐",
  int = "∫", iint = "∬", iiint = "∭", oint = "∮",
  partial = "∂", nabla = "∇", infty = "∞",
  aleph = "ℵ", ell = "ℓ", hbar = "ℏ", wp = "℘", Re = "ℜ", Im = "ℑ",
  degree = "°", checkmark = "✓",

  -- Greek Lowercase
  alpha = "α", beta = "β", gamma = "γ", delta = "δ",
  epsilon = "ϵ", varepsilon = "ε", zeta = "ζ", eta = "η",
  theta = "θ", vartheta = "ϑ", iota = "ι", kappa = "κ",
  lambda = "λ", mu = "μ", nu = "ν", xi = "ξ",
  pi = "π", varpi = "ϖ", rho = "ρ", varrho = "ϱ",
  sigma = "σ", varsigma = "ς", tau = "τ", upsilon = "υ",
  phi = "φ", varphi = "ϕ", chi = "χ", psi = "ψ", omega = "ω",

  -- Greek Uppercase
  Alpha = "Α", Beta = "Β", Gamma = "Γ", Delta = "Δ",
  Epsilon = "Ε", Zeta = "Ζ", Eta = "Η", Theta = "Θ",
  Iota = "Ι", Kappa = "Κ", Lambda = "Λ", Mu = "Μ",
  Nu = "Ν", Xi = "Ξ", Pi = "Π", Rho = "Ρ",
  Sigma = "Σ", Tau = "Τ", Upsilon = "Υ", Phi = "Φ",
  Chi = "Χ", Psi = "Ψ", Omega = "Ω",

  -- Brackets & Delimiters
  langle = "⟨", rangle = "⟩",
  lceil = "⌈", rceil = "⌉",
  lfloor = "⌊", rfloor = "⌋",
  lbrace = "{", rbrace = "}",
  Vert = "‖",
}

local FUNCTION_NAMES = {
  log = true, ln = true, lg = true, exp = true,
  sin = true, cos = true, tan = true, cot = true, sec = true, csc = true,
  arcsin = true, arccos = true, arctan = true,
  sinh = true, cosh = true, tanh = true, coth = true,
  lim = true, limsup = true, liminf = true, sup = true, inf = true,
  max = true, min = true, arg = true, det = true, dim = true,
  gcd = true, lcm = true, deg = true, ker = true, Pr = true,
  mod = true, bmod = true, hom = true,
}

local TEXT_WRAPPERS = {
  text = true, textrm = true, textbf = true, textit = true, texttt = true, textsf = true,
  mathrm = true, mathbf = true, mathit = true, mathcal = true, mathsf = true, mathtt = true,
  operatorname = true, mbox = true, boldsymbol = true, bm = true,
}

local STRIP_NOISE = {
  displaystyle = true, textstyle = true, scriptstyle = true, scriptscriptstyle = true,
  limits = true, nolimits = true, left = true, right = true,
  big = true, Big = true, bigg = true, Bigg = true,
  bigl = true, bigr = true, Bigl = true, Bigr = true,
  ["not"] = false, -- handled separately above
}

local ESCAPED_PUNCT = {
  ["{"] = "{", ["}"] = "}", ["|"] = "‖", ["%"] = "%",
  ["&"] = "&", ["_"] = "_", ["#"] = "#", ["$"] = "$",
  [","] = " ", [";"] = " ", [":"] = " ", ["!"] = "", [" "] = " ",
}

local BARE_SPACE_CMDS = { quad = "  ", qquad = "    " }

local EXT_ARROWS = {
  xrightarrow = { pre = "─[", sep = " / ", post = "]→", bare = "⟶" },
  xleftarrow  = { pre = "←[", sep = " / ", post = "]─", bare = "⟵" },
  xleftrightarrow = { pre = "←[", sep = " / ", post = "]→", bare = "⟷" },
  xRightarrow = { pre = "═[", sep = " / ", post = "]⇒", bare = "⟹" },
  xLeftarrow  = { pre = "⇐[", sep = " / ", post = "]═", bare = "⟸" },
  xLeftrightarrow = { pre = "⇐[", sep = " / ", post = "]⇒", bare = "⟺" },
  xmapsto     = { pre = "↦[", sep = " / ", post = "]→", bare = "⟼" },
  xhookrightarrow = { pre = "↪[", sep = " / ", post = "]→", bare = "↪" },
  xhookleftarrow  = { pre = "←[", sep = " / ", post = "]↩", bare = "↩" },
}

local function skip_ws(s, pos)
  while pos <= #s and s:byte(pos) <= 32 do
    pos = pos + 1
  end
  return pos
end

local function read_delimited(s, pos, open_ch, close_ch)
  pos = skip_ws(s, pos)
  if s:sub(pos, pos) ~= open_ch then return nil, pos end
  local depth = 0
  local start = pos + 1
  local i = pos
  while i <= #s do
    local ch = s:sub(i, i)
    if ch == "\\" then
      i = i + 2
    elseif ch == open_ch then
      depth = depth + 1
      i = i + 1
    elseif ch == close_ch then
      depth = depth - 1
      if depth == 0 then
        return s:sub(start, i - 1), i + 1
      end
      i = i + 1
    else
      i = i + 1
    end
  end
  return s:sub(start), #s + 1
end

local function read_atom_arg(s, pos)
  pos = skip_ws(s, pos)
  if pos > #s then return "", pos end
  if s:sub(pos, pos) == "{" then
    return read_delimited(s, pos, "{", "}")
  end
  if s:sub(pos, pos) == "\\" then
    local cmd = s:match("^\\([%a]+)", pos)
    if cmd then return "\\" .. cmd, pos + 1 + #cmd end
    return s:sub(pos, pos + 1), pos + 2
  end
  return s:sub(pos, pos), pos + 1
end

local function map_script_chars(str, cmap)
  if not str or str == "" then return "" end
  local out = {}
  for i = 1, #str do
    local ch = str:sub(i, i)
    if ch ~= " " then
      local mapped = cmap[ch]
      if not mapped then return nil end
      out[#out + 1] = mapped
    end
  end
  return table.concat(out)
end

local function is_simple_token(str)
  if not str or str == "" then return true end
  return not str:find("[%s%+%-%*/]")
end

local compile_expr

local function compile_matrix_env(env, body)
  body = body:gsub("\r?\n", " ")
  local rows = {}
  local start = 1
  while true do
    local s_pos, e_pos = body:find("\\\\", start, true)
    local row_raw = s_pos and body:sub(start, s_pos - 1) or body:sub(start)
    row_raw = row_raw:match("^%s*(.-)%s*$") or ""
    if row_raw ~= "" then
      local cells = {}
      for cell in (row_raw .. "&"):gmatch("(.-)&") do
        cells[#cells + 1] = compile_expr(cell:match("^%s*(.-)%s*$") or "")
      end
      if env == "aligned" or env == "align" or env == "align*" or env == "gather" or env == "gather*" then
        rows[#rows + 1] = table.concat(cells, " ")
      elseif env == "cases" then
        rows[#rows + 1] = table.concat(cells, ", ")
      else
        rows[#rows + 1] = "[" .. table.concat(cells, ", ") .. "]"
      end
    end
    if not s_pos then break end
    start = e_pos + 1
  end
  if env == "aligned" or env == "align" or env == "align*" or env == "gather" or env == "gather*" then
    return table.concat(rows, "\n")
  elseif env == "cases" then
    return "{ " .. table.concat(rows, " ; ") .. " }"
  elseif env == "vmatrix" then
    return "| " .. table.concat(rows, " ; ") .. " |"
  end
  return table.concat(rows, " ; ")
end

compile_expr = function(expr, depth)
  depth = depth or 0
  if not expr or expr == "" or depth > 12 then return expr or "" end

  -- Collapse environments like \begin{bmatrix}...\end{bmatrix}
  expr = expr:gsub("\\begin%s*{([^}]+)}(.-)\\end%s*{%1}", function(env, body)
    return compile_matrix_env(env, body)
  end)

  local out = {}
  local i = 1
  local n = #expr
  while i <= n do
    local ch = expr:sub(i, i)
    if ch == "\\" then
      local nxt = expr:sub(i + 1, i + 1)
      if nxt == "\\" then
        out[#out + 1] = "\n"
        i = i + 2
      elseif ESCAPED_PUNCT[nxt] ~= nil then
        out[#out + 1] = ESCAPED_PUNCT[nxt]
        i = i + 2
      else
        local cmd = expr:match("^\\([%a]+)", i)
        if not cmd then
          out[#out + 1] = expr:sub(i, math.min(n, i + 1))
          i = i + 2
        else
          local pos = i + 1 + #cmd
          if cmd == "not" then
            local p2 = skip_ws(expr, pos)
            local next_cmd = expr:match("^\\([%a]+)", p2)
            if next_cmd == "in" then out[#out + 1] = "∉"; i = p2 + 3
            elseif next_cmd == "equiv" then out[#out + 1] = "≢"; i = p2 + 6
            elseif next_cmd == "subset" then out[#out + 1] = "⊄"; i = p2 + 7
            elseif next_cmd == "supset" then out[#out + 1] = "⊅"; i = p2 + 7
            elseif next_cmd == "rightarrow" or next_cmd == "to" then out[#out + 1] = "↛"; i = p2 + 1 + #next_cmd
            elseif next_cmd == "leftarrow" then out[#out + 1] = "↚"; i = p2 + 1 + #next_cmd
            elseif expr:sub(p2, p2) == "=" then out[#out + 1] = "≠"; i = p2 + 1
            else out[#out + 1] = "¬"; i = pos end
          elseif EXT_ARROWS[cmd] then
            local spec = EXT_ARROWS[cmd]
            local below, p2 = read_delimited(expr, pos, "[", "]")
            local above, p3 = read_delimited(expr, p2, "{", "}")
            if not above and not below then
              out[#out + 1] = spec.bare
              i = pos
            else
              local lbl_parts = {}
              if above and above ~= "" then lbl_parts[#lbl_parts + 1] = compile_expr(above, depth + 1) end
              if below and below ~= "" then lbl_parts[#lbl_parts + 1] = compile_expr(below, depth + 1) end
              local lbl = table.concat(lbl_parts, spec.sep)
              out[#out + 1] = (lbl ~= "") and (spec.pre .. lbl .. spec.post) or spec.bare
              i = p3
            end
          elseif cmd == "frac" or cmd == "dfrac" or cmd == "tfrac" or cmd == "cfrac" then
            local num_raw, p2 = read_atom_arg(expr, pos)
            local den_raw, p3 = read_atom_arg(expr, p2)
            local num = compile_expr(num_raw, depth + 1):match("^%s*(.-)%s*$")
            local den = compile_expr(den_raw, depth + 1):match("^%s*(.-)%s*$")
            local key = num .. "/" .. den
            if FRAC_MAP[key] then
              out[#out + 1] = FRAC_MAP[key]
            else
              local ns = is_simple_token(num) and num or ("(" .. num .. ")")
              local ds = is_simple_token(den) and den or ("(" .. den .. ")")
              out[#out + 1] = ns .. "/" .. ds
            end
            i = p3
          elseif cmd == "binom" or cmd == "tbinom" or cmd == "dbinom" then
            local top_raw, p2 = read_atom_arg(expr, pos)
            local bot_raw, p3 = read_atom_arg(expr, p2)
            out[#out + 1] = "C(" .. compile_expr(top_raw, depth + 1) .. ", " .. compile_expr(bot_raw, depth + 1) .. ")"
            i = p3
          elseif cmd == "sqrt" then
            local deg, p2 = read_delimited(expr, pos, "[", "]")
            local body, p3 = read_atom_arg(expr, p2)
            local compiled = compile_expr(body, depth + 1):match("^%s*(.-)%s*$")
            local radical = (deg == "3" and "∛") or (deg == "4" and "∜") or "√"
            if deg and deg ~= "3" and deg ~= "4" then
              local dsup = map_script_chars(compile_expr(deg, depth + 1), SUP_MAP)
              radical = (dsup or ("(" .. deg .. ")")) .. "√"
            end
            out[#out + 1] = radical .. (is_simple_token(compiled) and compiled or ("(" .. compiled .. ")"))
            i = p3
          elseif cmd == "mathbb" then
            local arg, p2 = read_atom_arg(expr, pos)
            out[#out + 1] = BB_MAP[arg] or compile_expr(arg, depth + 1)
            i = p2
          elseif TEXT_WRAPPERS[cmd] then
            local arg, p2 = read_atom_arg(expr, pos)
            if cmd == "text" or cmd == "textrm" or cmd == "textbf" or cmd == "textit" or cmd == "mbox" then
              out[#out + 1] = (arg:gsub("\\([_{}%%&$#])", "%1"))
            else
              out[#out + 1] = compile_expr(arg, depth + 1)
            end
            i = p2
          elseif cmd == "overset" or cmd == "stackrel" then
            local top_raw, p2 = read_atom_arg(expr, pos)
            local base_raw, p3 = read_atom_arg(expr, p2)
            local top_s = compile_expr(top_raw, depth + 1)
            local base_s = compile_expr(base_raw, depth + 1)
            if base_s == "→" or base_s == "⟶" then
              out[#out + 1] = "─[" .. top_s .. "]→"
            elseif base_s == "←" or base_s == "⟵" then
              out[#out + 1] = "←[" .. top_s .. "]─"
            elseif base_s == "⇒" or base_s == "⟹" then
              out[#out + 1] = "═[" .. top_s .. "]⇒"
            elseif base_s == "=" then
              out[#out + 1] = "=[" .. top_s .. "]="
            else
              out[#out + 1] = base_s .. "(" .. top_s .. ")"
            end
            i = p3
          elseif cmd == "underset" then
            local sub_raw, p2 = read_atom_arg(expr, pos)
            local base_raw, p3 = read_atom_arg(expr, p2)
            out[#out + 1] = compile_expr(base_raw, depth + 1) .. "[" .. compile_expr(sub_raw, depth + 1) .. "]"
            i = p3
          elseif cmd == "vec" or cmd == "hat" or cmd == "bar" or cmd == "overline" or cmd == "tilde" or cmd == "underline" then
            local arg, p2 = read_atom_arg(expr, pos)
            local inner = compile_expr(arg, depth + 1)
            if cmd == "vec" then out[#out + 1] = "vec(" .. inner .. ")"
            elseif cmd == "hat" then out[#out + 1] = inner .. "^"
            elseif cmd == "tilde" then out[#out + 1] = "~" .. inner
            else out[#out + 1] = inner end
            i = p2
          elseif cmd == "pmod" then
            local arg, p2 = read_atom_arg(expr, pos)
            out[#out + 1] = " (mod " .. compile_expr(arg, depth + 1) .. ")"
            i = p2
          elseif cmd == "phantom" then
            local _, p2 = read_atom_arg(expr, pos)
            out[#out + 1] = " "
            i = p2
          elseif BARE_SPACE_CMDS[cmd] then
            out[#out + 1] = BARE_SPACE_CMDS[cmd]
            i = pos
          elseif STRIP_NOISE[cmd] ~= nil then
            -- If \left or \right is followed by delimiter like . or (, consume '.' silently
            if (cmd == "left" or cmd == "right") then
              local p2 = skip_ws(expr, pos)
              if expr:sub(p2, p2) == "." then pos = p2 + 1 end
            end
            i = pos
          elseif SYMBOLS[cmd] then
            out[#out + 1] = SYMBOLS[cmd]
            i = pos
          elseif FUNCTION_NAMES[cmd] then
            out[#out + 1] = cmd
            i = pos
          else
            -- Unknown TeX command: strip leading backslash so prose remains clean
            out[#out + 1] = cmd
            i = pos
          end
        end
      end
    elseif ch == "^" or ch == "_" then
      local is_sup = (ch == "^")
      local arg, p2 = read_atom_arg(expr, i + 1)
      local compiled = compile_expr(arg, depth + 1):match("^%s*(.-)%s*$")
      local mapped = map_script_chars(compiled, is_sup and SUP_MAP or SUB_MAP)
      if mapped and mapped ~= "" then
        out[#out + 1] = mapped
      else
        if is_sup then
          out[#out + 1] = is_simple_token(compiled) and ("^" .. compiled) or ("^(" .. compiled .. ")")
        else
          out[#out + 1] = is_simple_token(compiled) and ("_" .. compiled) or ("_(" .. compiled .. ")")
        end
      end
      i = p2
    elseif ch == "{" then
      local inner, p2 = read_delimited(expr, i, "{", "}")
      if inner then
        out[#out + 1] = compile_expr(inner, depth + 1)
        i = p2
      else
        i = i + 1
      end
    elseif ch == "~" then
      out[#out + 1] = " "
      i = i + 1
    else
      out[#out + 1] = ch
      i = i + 1
    end
  end

  local res = table.concat(out)
  res = res:gsub("  +", " ")
  return res
end

local function is_valid_inline_math(inner, text, open_pos, close_pos)
  if not inner or inner == "" or inner:find("\n", 1, true) then return false end
  local has_tex = inner:find("\\", 1, true) ~= nil
  -- Reject leading/trailing space around single $ (standard GFM rule), unless inner holds LaTeX commands (e.g. "$ \rightarrow $")
  if (inner:match("^%s") or inner:match("%s$")) and not has_tex then return false end
  -- Avoid currency ranges like "$5 and $10", "$50 or $60", "$100-$200"
  local after_close = text:sub(close_pos + 1, close_pos + 1)
  if inner:match("%d") and after_close ~= "" and after_close:match("[%d]") then
    return false
  end
  if inner:match("^%s*%d") and not inner:find("[\\^_{}=<>%+%*/]") then
    if inner:find("%s%d") or inner:find("and%s*$") or inner:find("to%s*$") or inner:match("%-%s*$") then
      return false
    end
  end
  return true
end

local function is_windows_path_at(s, bs)
  -- Walk backwards across the non-whitespace token containing bs; e.g. C:\Users\pi
  local j = bs - 1
  while j >= 1 and s:byte(j) > 32 do
    j = j - 1
  end
  local tok_prefix = s:sub(j + 1, bs)
  return tok_prefix:match("^[%a]:\\") ~= nil
end

local BARE_ONE_ARG = {
  sqrt = true, mathbb = true, text = true, textrm = true, textbf = true,
  textit = true, mathrm = true, mathbf = true, vec = true, hat = true,
  bar = true, overline = true, tilde = true, underline = true,
}

local BARE_TWO_ARG = {
  frac = true, dfrac = true, tfrac = true, cfrac = true,
  overset = true, stackrel = true, underset = true,
  binom = true, tbinom = true, dbinom = true,
}

-- Replace bare LaTeX commands outside math delimiters ONLY when macro name is in our known dictionary
local function compile_bare_macros(chunk)
  if not chunk:find("\\", 1, true) then return chunk end
  local out = {}
  local i = 1
  local n = #chunk
  while i <= n do
    local bs = chunk:find("\\", i, true)
    if not bs then
      out[#out + 1] = chunk:sub(i)
      break
    end
    if bs > i then
      out[#out + 1] = chunk:sub(i, bs - 1)
    end
    local cmd = chunk:match("^\\([%a]+)", bs)
    if cmd and not is_windows_path_at(chunk, bs) and (EXT_ARROWS[cmd] or SYMBOLS[cmd] or BARE_ONE_ARG[cmd] or BARE_TWO_ARG[cmd]) then
      local pos = bs + 1 + #cmd
      if EXT_ARROWS[cmd] then
        local spec = EXT_ARROWS[cmd]
        local below, p2 = read_delimited(chunk, pos, "[", "]")
        local above, p3 = read_delimited(chunk, p2, "{", "}")
        if above or below then
          local parts = {}
          if above and above ~= "" then parts[#parts + 1] = compile_expr(above, 1) end
          if below and below ~= "" then parts[#parts + 1] = compile_expr(below, 1) end
          local lbl = table.concat(parts, spec.sep)
          out[#out + 1] = (lbl ~= "") and (spec.pre .. lbl .. spec.post) or spec.bare
          i = p3
        else
          out[#out + 1] = spec.bare
          i = pos
        end
      elseif BARE_TWO_ARG[cmd] then
        local s2 = skip_ws(chunk, pos)
        if chunk:sub(s2, s2) == "{" then
          local a, p2 = read_delimited(chunk, s2, "{", "}")
          local s3 = skip_ws(chunk, p2)
          if chunk:sub(s3, s3) == "{" then
            local b, p3 = read_delimited(chunk, s3, "{", "}")
            out[#out + 1] = compile_expr("\\" .. cmd .. "{" .. a .. "}{" .. b .. "}", 0)
            i = p3
          else
            out[#out + 1] = chunk:sub(bs, bs + #cmd)
            i = pos
          end
        else
          out[#out + 1] = chunk:sub(bs, bs + #cmd)
          i = pos
        end
      elseif BARE_ONE_ARG[cmd] and chunk:sub(skip_ws(chunk, pos), skip_ws(chunk, pos)) == "{" then
        local arg, p2 = read_delimited(chunk, pos, "{", "}")
        out[#out + 1] = compile_expr("\\" .. cmd .. "{" .. arg .. "}", 0)
        i = p2
      elseif SYMBOLS[cmd] then
        -- Avoid eating relative path segments like foo\to\file
        local next_ch = chunk:sub(pos, pos)
        if next_ch == "\\" or next_ch == "/" then
          out[#out + 1] = chunk:sub(bs, pos - 1)
        else
          out[#out + 1] = SYMBOLS[cmd]
        end
        i = pos
      else
        out[#out + 1] = chunk:sub(bs, pos - 1)
        i = pos
      end
    else
      out[#out + 1] = "\\"
      i = bs + 1
    end
  end
  return table.concat(out)
end

local function compile_math_segment(text)
  if not text:find("[%$\\]") then return text end

  -- 1. Display math $$ ... $$
  text = text:gsub("%$%$([%s%S]-)%$%$", function(inner)
    return compile_expr(inner, 0):match("^%s*(.-)%s*$") or ""
  end)

  -- 2. Display math \[ ... \]
  text = text:gsub("\\%[([%s%S]-)\\%]", function(inner)
    return compile_expr(inner, 0):match("^%s*(.-)%s*$") or ""
  end)

  -- 3. Inline math \( ... \)
  text = text:gsub("\\%((.-)\\%)", function(inner)
    return compile_expr(inner, 0):match("^%s*(.-)%s*$") or ""
  end)

  -- 4. Inline math $ ... $ (balanced scan skipping escaped \$ and currency)
  if text:find("%$") then
    local out = {}
    local i = 1
    local n = #text
    while i <= n do
      local d1 = text:find("$", i, true)
      if not d1 then
        out[#out + 1] = text:sub(i)
        break
      end
      if d1 > 1 and text:sub(d1 - 1, d1 - 1) == "\\" then
        out[#out + 1] = text:sub(i, d1 - 2) .. "$"
        i = d1 + 1
      else
        local search_from = d1 + 1
        local d2 = nil
        while search_from <= n do
          local cand = text:find("$", search_from, true)
          if not cand then break end
          if text:sub(cand - 1, cand - 1) == "\\" then
            search_from = cand + 1
          else
            d2 = cand
            break
          end
        end
        if d2 then
          local inner = text:sub(d1 + 1, d2 - 1)
          if is_valid_inline_math(inner, text, d1, d2) then
            out[#out + 1] = text:sub(i, d1 - 1)
            out[#out + 1] = compile_expr(inner, 0)
            i = d2 + 1
          else
            out[#out + 1] = text:sub(i, d1)
            i = d1 + 1
          end
        else
          out[#out + 1] = text:sub(i)
          break
        end
      end
    end
    text = table.concat(out)
  end

  -- 5. Unwrapped known LaTeX commands outside math delimiters
  return compile_bare_macros(text)
end

-- Public API: compiles math outside inline `...` code spans
function M.compile_markdown_text(text)
  if not text or text == "" then return text end
  if not text:find("[%$\\]") then return text end

  local out = {}
  local i = 1
  local n = #text
  while i <= n do
    local tick_s = text:find("`", i, true)
    if not tick_s then
      out[#out + 1] = compile_math_segment(text:sub(i))
      break
    end
    if tick_s > i then
      out[#out + 1] = compile_math_segment(text:sub(i, tick_s - 1))
    end
    -- Count opening backtick fence length (` or `` etc.)
    local tick_e = tick_s
    while tick_e < n and text:sub(tick_e + 1, tick_e + 1) == "`" do
      tick_e = tick_e + 1
    end
    local fence = text:sub(tick_s, tick_e)
    local close_s, close_e = text:find(fence, tick_e + 1, true)
    if close_s then
      out[#out + 1] = text:sub(tick_s, close_e)
      i = close_e + 1
    else
      out[#out + 1] = text:sub(tick_s)
      break
    end
  end
  return table.concat(out)
end

M.compile_expr = compile_expr

return M
