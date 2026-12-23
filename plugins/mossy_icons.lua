-- mod-version:3
-- ~/.config/lite-xl/plugins/mossy_icons.lua
-- Centralised icon registry. Requires a Nerd Font installed as a terminal/system font.
-- Install Fira Code Nerd Font from: https://github.com/ryanoasis/nerd-fonts

local M = {}

-- File extension → Nerd Font glyph (Unicode)
M.ext = {
  -- Go
  go      = "\u{e627} ",
  mod     = "\u{e6ad} ",
  -- Web
  html    = "\u{e736} ",
  css     = "\u{e749} ",
  js      = "\u{e74e} ",
  ts      = "\u{e628} ",
  jsx     = "\u{e7ba} ",
  tsx     = "\u{e7ba} ",
  json    = "\u{e60b} ",
  yaml    = "\u{e615} ",
  toml    = "\u{e615} ",
  xml     = "\u{e619} ",
  -- Scripting
  lua     = "\u{e620} ",
  py      = "\u{e606} ",
  rb      = "\u{e739} ",
  sh      = "\u{e795} ",
  bash    = "\u{e795} ",
  zsh     = "\u{e795} ",
  fish    = "\u{e795} ",
  -- Systems
  c       = "\u{e61e} ",
  cpp     = "\u{e61d} ",
  h       = "\u{e61e} ",
  hpp     = "\u{e61d} ",
  rs      = "\u{e7a8} ",
  java    = "\u{e738} ",
  kt      = "\u{e634} ",
  swift   = "\u{e755} ",
  -- Data & Spreadsheets
  sql     = "\u{e706} ",
  db      = "\u{f1c0} ",
  sqlite  = "\u{f1c0} ",
  sqlite3 = "\u{f1c0} ",
  csv     = "\u{eefc} ",
  tsv     = "\u{f0ce} ",
  parquet = "\u{f0ce} ",
  xls     = "\u{f1c3} ",
  xlsx    = "\u{f1c3} ",
  xlsm    = "\u{f1c3} ",
  xlsb    = "\u{f1c3} ",
  ods     = "\u{f1c3} ",
  -- Docs & Presentations
  md      = "\u{e73e} ",
  txt     = "\u{f15c} ",
  log     = "\u{f15c} ",
  pdf     = "\u{f1c1} ",
  doc     = "\u{f1c2} ",
  docx    = "\u{f1c2} ",
  odt     = "\u{f1c2} ",
  rtf     = "\u{f1c2} ",
  ppt     = "\u{f1c4} ",
  pptx    = "\u{f1c4} ",
  odp     = "\u{f1c4} ",
  key     = "\u{f1c4} ",
  ipynb   = "\u{ebaf} ",
  -- Config / DevOps / Styles / Infra
  env     = "\u{f462} ",
  ini     = "\u{f013} ",
  cfg     = "\u{f013} ",
  conf    = "\u{f013} ",
  lock    = "\u{f023} ",
  lockb   = "\u{f023} ",
  scss    = "\u{e749} ",
  sass    = "\u{e749} ",
  less    = "\u{e749} ",
  tf      = "\u{f1b3} ",
  tfvars  = "\u{f1b3} ",
  hcl     = "\u{f1b3} ",
  proto   = "\u{e615} ",
  graphql = "\u{e615} ",
  gql     = "\u{e615} ",
  bat     = "\u{e795} ",
  cmd     = "\u{e795} ",
  ps1     = "\u{e795} ",
  -- Images
  png     = "\u{f1c5} ",
  jpg     = "\u{f1c5} ",
  jpeg    = "\u{f1c5} ",
  svg     = "\u{f1c5} ",
  gif     = "\u{f1c5} ",
  ico     = "\u{f1c5} ",
  webp    = "\u{f1c5} ",
  avif    = "\u{f1c5} ",
  -- Archives
  zip     = "\u{f410} ",
  tar     = "\u{f410} ",
  gz      = "\u{f410} ",
}

-- Special filenames (matched before extension lookup)
M.names = {
  [".gitignore"]           = "\u{e702} ",
  [".gitattributes"]       = "\u{e702} ",
  [".env"]                 = "\u{f462} ",
  ["Makefile"]             = "\u{e779} ",
  ["makefile"]             = "\u{e779} ",
  ["Dockerfile"]           = "\u{e7b0} ",
  ["docker-compose.yml"]   = "\u{e7b0} ",
  ["package.json"]         = "\u{e718} ",
  ["package-lock.json"]    = "\u{e718} ",
  ["go.mod"]               = "\u{e627} ",
  ["go.sum"]               = "\u{e627} ",
  ["README.md"]            = "\u{f48a} ",
  ["LICENSE"]              = "\u{f022} ",
  ["LICENSE.md"]           = "\u{f022} ",
  ["init.lua"]             = "\u{e620} ",
  [".luarc.json"]          = "\u{e620} ",
  ["tsconfig.json"]        = "\u{e628} ",
  ["rust-toolchain"]       = "\u{e7a8} ",
  ["Cargo.toml"]           = "\u{e7a8} ",
  ["Cargo.lock"]           = "\u{e7a8} ",
}

-- Directory icons
M.folder_open   = "\u{f115} "
M.folder_closed = "\u{f114} "
M.file_default  = "\u{f15b} "

-- Development & AI folder icon pairs: outline/subtle when closed -> filled/active when open
local F_MIDDLEWARE = { closed = "\u{f09fe} ", open = "\u{f0328} " } -- md-layers_outline <-> md-layers
local F_CONTROLLER = { closed = "\u{f1542} ", open = "\u{f062e} " } -- md-tune_variant <-> md-tune
local F_ROUTES     = { closed = "\u{f046a} ", open = "\u{f0e8} "  } -- md-routes <-> fa-sitemap
local F_API        = { closed = "\u{eb2d} ",  open = "\u{f1e6} "  } -- cod-plug <-> fa-plug
local F_HOOKS      = { closed = "\u{f062f} ", open = "\u{f062f} " } -- md-webhook
local F_DATABASE   = { closed = "\u{f1632} ", open = "\u{f01bc} " } -- md-database_outline <-> md-database
local F_STATIC     = { closed = "\u{f02ef} ", open = "\u{f02f9} " } -- md-image_multiple_outline <-> md-image_multiple
local F_CLIENT     = { closed = "\u{f0a07} ", open = "\u{f0379} " } -- md-monitor_dashboard <-> md-monitor
local F_SERVER     = { closed = "\u{f048b} ", open = "\u{f473} "  } -- md-server <-> oct-server
local F_COMPONENTS = { closed = "\u{f03d7} ", open = "\u{f03d6} " } -- md-package_variant_closed <-> md-package_variant
local F_MODELS     = { closed = "\u{f01a7} ", open = "\u{f01a6} " } -- md-cube_outline <-> md-cube
local F_UTILS      = { closed = "\u{f19fd} ", open = "\u{f19fc} " } -- md-folder_wrench_outline <-> md-folder_wrench
local F_CONFIG     = { closed = "\u{f1080} ", open = "\u{f107f} " } -- md-folder_cog_outline <-> md-folder_cog
local F_AUTH       = { closed = "\u{f10ec} ", open = "\u{f08ac} " } -- md-folder_key_outline <-> md-folder_key
local F_SECURITY   = { closed = "\u{f0499} ", open = "\u{f0498} " } -- md-shield_outline <-> md-shield
local F_TESTS      = { closed = "\u{f0096} ", open = "\u{f0093} " } -- md-flask_outline <-> md-flask
local F_STYLES     = { closed = "\u{f0e0c} ", open = "\u{f03d8} " } -- md-palette_outline <-> md-palette
local F_FONTS      = { closed = "\u{f031} ",  open = "\u{f031} "  } -- fa-font
local F_DOCS       = { closed = "\u{f0b64} ", open = "\u{f14f7} " } -- md-book_outline <-> md-book_open_variant
local F_SRC        = { closed = "\u{f0174} ", open = "\u{f0169} " } -- md-code_tags <-> md-code_braces
local F_BUILD      = { closed = "\u{f120e} ", open = "\u{f003c} " } -- md-archive_outline <-> md-archive
local F_DOCKER     = { closed = "\u{e7b0} ",  open = "\u{e7b0} "  } -- dev-docker
local F_CLOUD      = { closed = "\u{f0163} ", open = "\u{f015f} " } -- md-cloud_outline <-> md-cloud
local F_NETWORK    = { closed = "\u{f0c81} ", open = "\u{f0870} " } -- md-folder_network_outline <-> md-folder_network
local F_GIT        = { closed = "\u{f062c} ", open = "\u{e5fb} "  } -- md-source_branch <-> custom-folder_git_branch
local F_GITHUB     = { closed = "\u{ea84} ",  open = "\u{e5fd} "  } -- cod-github <-> custom-folder_github
local F_VSCODE     = { closed = "\u{e8da} ",  open = "\u{e8da} "  } -- dev-vscode
local F_NPM        = { closed = "\u{e71e} ",  open = "\u{e5fa} "  } -- dev-npm <-> custom-folder_npm
local F_PYTHON     = { closed = "\u{e606} ",  open = "\u{e606} "  } -- python
local F_AI_CORE    = { closed = "\u{ec10} ",  open = "\u{f51b} "  } -- cod-sparkle <-> oct-sparkle_fill
local F_AGENTS     = { closed = "\u{f167a} ", open = "\u{f06a9} " } -- md-robot_outline <-> md-robot
local F_ML_BRAIN   = { closed = "\u{f133d} ", open = "\u{f133c} " } -- md-head_cog_outline <-> md-head_cog
local F_PROMPTS    = { closed = "\u{f0336} ", open = "\u{f06e8} " } -- md-lightbulb_outline <-> md-lightbulb_on
local F_SKILLS     = { closed = "\u{ebcf} ",  open = "\u{f0068} " } -- cod-wand <-> md-auto_fix
local F_MCP        = { closed = "\u{f061a} ", open = "\u{f1913} " } -- md-chip <-> md-integrated_circuit_chip
local F_AI_TOOLS   = { closed = "\u{ebcf} ",  open = "\u{ef15} "  } -- cod-wand <-> fa-wand_sparkles
local F_DATASETS   = { closed = "\u{f12e4} ", open = "\u{f12e3} " } -- md-folder_table_outline <-> md-folder_table
local F_NOTEBOOKS  = { closed = "\u{ebaf} ",  open = "\u{ebbf} "  } -- cod-notebook <-> cod-notebook_template
local F_GPU        = { closed = "\u{f061a} ", open = "\u{f2db} "  } -- md-chip <-> fa-microchip

-- Development & AI folder icons (matched case-insensitively on folder basename)
M.folders = {
  -- Middleware / Layers / Interceptors
  middleware      = F_MIDDLEWARE,
  middlewares     = F_MIDDLEWARE,
  interceptor     = F_MIDDLEWARE,
  interceptors    = F_MIDDLEWARE,
  filters         = F_MIDDLEWARE,
  pipes           = F_MIDDLEWARE,
  -- Controllers / Handlers
  controller      = F_CONTROLLER,
  controllers     = F_CONTROLLER,
  handler         = F_CONTROLLER,
  handlers        = F_CONTROLLER,
  actions         = F_CONTROLLER,
  -- Routes / Navigation
  route           = F_ROUTES,
  routes          = F_ROUTES,
  router          = F_ROUTES,
  routers         = F_ROUTES,
  routing         = F_ROUTES,
  -- API / Hooks / Plugins
  api             = F_API,
  apis            = F_API,
  endpoints       = F_API,
  graphql         = F_API,
  grpc            = F_API,
  rpc             = F_API,
  rest            = F_API,
  plugins         = F_API,
  plugin          = F_API,
  extensions      = F_API,
  hooks           = F_HOOKS,
  webhooks        = F_HOOKS,
  events          = F_HOOKS,
  listeners       = F_HOOKS,
  -- Database / Migrations / State
  database        = F_DATABASE,
  databases       = F_DATABASE,
  db              = F_DATABASE,
  sql             = F_DATABASE,
  migrations      = F_DATABASE,
  migration       = F_DATABASE,
  seeds           = F_DATABASE,
  seeders         = F_DATABASE,
  prisma          = F_DATABASE,
  drizzle         = F_DATABASE,
  schema          = F_DATABASE,
  schemas         = F_DATABASE,
  store           = F_DATABASE,
  stores          = F_DATABASE,
  repositories    = F_DATABASE,
  repos           = F_DATABASE,
  -- Static / Assets / Media
  static          = F_STATIC,
  public          = F_STATIC,
  assets          = F_STATIC,
  media           = F_STATIC,
  images          = F_STATIC,
  img             = F_STATIC,
  icons           = F_STATIC,
  uploads         = F_STATIC,
  -- Client / Frontend / UI / Views
  client          = F_CLIENT,
  clients         = F_CLIENT,
  frontend        = F_CLIENT,
  web             = F_CLIENT,
  webapp          = F_CLIENT,
  ui              = F_CLIENT,
  views           = F_CLIENT,
  pages           = F_CLIENT,
  templates       = F_CLIENT,
  screens         = F_CLIENT,
  layouts         = F_CLIENT,
  app             = F_CLIENT,
  -- Server / Backend / Services
  server          = F_SERVER,
  backend         = F_SERVER,
  service         = F_SERVER,
  services        = F_SERVER,
  workers         = F_SERVER,
  jobs            = F_SERVER,
  queues          = F_SERVER,
  -- Components / Packages / Libraries
  components      = F_COMPONENTS,
  component       = F_COMPONENTS,
  widgets         = F_COMPONENTS,
  modules         = F_COMPONENTS,
  packages        = F_COMPONENTS,
  lib             = F_COMPONENTS,
  libs            = F_COMPONENTS,
  libraries       = F_COMPONENTS,
  shared          = F_COMPONENTS,
  common          = F_COMPONENTS,
  -- Models / Entities / Types
  models          = F_MODELS,
  model           = F_MODELS,
  entities        = F_MODELS,
  entity          = F_MODELS,
  types           = F_MODELS,
  typings         = F_MODELS,
  interfaces      = F_MODELS,
  domain          = F_MODELS,
  dto             = F_MODELS,
  -- Utils / Helpers / Scripts
  utils           = F_UTILS,
  util            = F_UTILS,
  helpers         = F_UTILS,
  helper          = F_UTILS,
  tools           = F_UTILS,
  scripts         = F_UTILS,
  bin             = F_UTILS,
  -- Config / Settings
  config          = F_CONFIG,
  configs         = F_CONFIG,
  configuration   = F_CONFIG,
  settings        = F_CONFIG,
  [".config"]      = F_CONFIG,
  -- Auth / Security
  auth            = F_AUTH,
  authentication  = F_AUTH,
  certs           = F_AUTH,
  keys            = F_AUTH,
  secrets         = F_AUTH,
  security        = F_SECURITY,
  guards          = F_SECURITY,
  permissions     = F_SECURITY,
  -- Tests
  test            = F_TESTS,
  tests           = F_TESTS,
  ["__tests__"]   = F_TESTS,
  spec            = F_TESTS,
  specs           = F_TESTS,
  e2e             = F_TESTS,
  cypress         = F_TESTS,
  playwright      = F_TESTS,
  fixtures        = F_TESTS,
  mocks           = F_TESTS,
  -- Styles / Themes / Fonts
  styles          = F_STYLES,
  style           = F_STYLES,
  css             = F_STYLES,
  scss            = F_STYLES,
  themes          = F_STYLES,
  theme           = F_STYLES,
  colors          = F_STYLES,
  fonts           = F_FONTS,
  font            = F_FONTS,
  -- Docs
  docs            = F_DOCS,
  doc             = F_DOCS,
  documentation   = F_DOCS,
  wiki            = F_DOCS,
  -- Source / Build / Infra
  src             = F_SRC,
  source          = F_SRC,
  dist            = F_BUILD,
  build           = F_BUILD,
  out             = F_BUILD,
  output          = F_BUILD,
  target          = F_BUILD,
  release         = F_BUILD,
  docker          = F_DOCKER,
  [".docker"]     = F_DOCKER,
  containers      = F_DOCKER,
  infra           = F_CLOUD,
  terraform       = F_CLOUD,
  k8s             = F_CLOUD,
  kubernetes      = F_CLOUD,
  deploy          = F_CLOUD,
  cloud           = F_CLOUD,
  network         = F_NETWORK,
  networking      = F_NETWORK,
  proxy           = F_NETWORK,
  -- VCS / Editor / Runtime
  [".git"]         = F_GIT,
  [".github"]      = F_GITHUB,
  [".vscode"]      = F_VSCODE,
  node_modules    = F_NPM,
  venv            = F_PYTHON,
  [".venv"]        = F_PYTHON,
  ["__pycache__"] = F_PYTHON,
  -- AI / Agents / ML / Coding AI Tools
  ai              = F_AI_CORE,
  genai           = F_AI_CORE,
  llm             = F_AI_CORE,
  llms            = F_AI_CORE,
  openai          = F_AI_CORE,
  anthropic       = F_AI_CORE,
  gemini          = F_AI_CORE,
  copilot         = F_AI_CORE,
  [".gemini"]      = F_AI_CORE,
  [".claude"]      = F_AI_CORE,
  [".codex"]       = F_AI_CORE,
  [".cursor"]      = F_AI_CORE,
  [".cursorrules"] = F_AI_CORE,
  [".copilot"]     = F_AI_CORE,
  [".windsurf"]    = F_AI_CORE,
  [".aider"]       = F_AI_CORE,
  [".cline"]       = F_AI_CORE,
  [".roo"]         = F_AI_CORE,
  [".continue"]    = F_AI_CORE,
  [".antigravity"] = F_AI_CORE,
  [".agy"]         = F_AI_CORE,
  [".trae"]        = F_AI_CORE,
  [".kiro"]        = F_AI_CORE,
  [".opencode"]    = F_AI_CORE,
  [".codeium"]     = F_AI_CORE,
  agent           = F_AGENTS,
  agents          = F_AGENTS,
  subagent        = F_AGENTS,
  subagents       = F_AGENTS,
  [".agent"]       = F_AGENTS,
  [".agents"]      = F_AGENTS,
  assistant       = F_AGENTS,
  assistants      = F_AGENTS,
  bot             = F_AGENTS,
  bots            = F_AGENTS,
  ml              = F_ML_BRAIN,
  dl              = F_ML_BRAIN,
  nlp             = F_ML_BRAIN,
  cv              = F_ML_BRAIN,
  neural          = F_ML_BRAIN,
  rag             = F_ML_BRAIN,
  retrieval       = F_ML_BRAIN,
  embeddings      = F_ML_BRAIN,
  embedding       = F_ML_BRAIN,
  vectors         = F_ML_BRAIN,
  vector          = F_ML_BRAIN,
  vectordb        = F_ML_BRAIN,
  memory          = F_ML_BRAIN,
  reasoning       = F_ML_BRAIN,
  training        = F_ML_BRAIN,
  train           = F_ML_BRAIN,
  finetune        = F_ML_BRAIN,
  finetuning      = F_ML_BRAIN,
  inference       = F_ML_BRAIN,
  weights         = F_ML_BRAIN,
  checkpoints     = F_ML_BRAIN,
  checkpoint      = F_ML_BRAIN,
  prompts         = F_PROMPTS,
  prompt          = F_PROMPTS,
  instructions    = F_PROMPTS,
  rules           = F_PROMPTS,
  [".rules"]      = F_PROMPTS,
  guardrails      = F_PROMPTS,
  skill           = F_SKILLS,
  skills          = F_SKILLS,
  workflow        = F_SKILLS,
  workflows       = F_SKILLS,
  [".workflows"]  = F_SKILLS,
  mcp             = F_MCP,
  mcps            = F_MCP,
  ["mcp-servers"] = F_MCP,
  ["mcp_servers"] = F_MCP,
  ai_tools        = F_AI_TOOLS,
  ["ai-tools"]    = F_AI_TOOLS,
  agent_tools     = F_AI_TOOLS,
  ["agent-tools"] = F_AI_TOOLS,
  function_calling= F_AI_TOOLS,
  datasets        = F_DATASETS,
  dataset         = F_DATASETS,
  eval            = F_DATASETS,
  evals           = F_DATASETS,
  evaluation      = F_DATASETS,
  benchmarks      = F_DATASETS,
  notebooks       = F_NOTEBOOKS,
  notebook        = F_NOTEBOOKS,
  gpu             = F_GPU,
  cuda            = F_GPU,
  vllm            = F_GPU,
  ollama          = F_GPU,
  onnx            = F_GPU,
}

-- Resolve icon string for a given filename or directory
function M.get(name, is_dir, is_open)
  local base = name:match("([^/\\]+)$") or name
  if is_dir then
    local ficon = M.folders[base:lower()]
    if type(ficon) == "table" then
      return is_open and (ficon.open or ficon.closed) or (ficon.closed or ficon.open)
    elseif ficon then
      return ficon
    end
    return is_open and M.folder_open or M.folder_closed
  end
  if M.names[base] then return M.names[base] end
  local ext = base:match("%.([^%.]+)$")
  if ext and M.ext[ext:lower()] then return M.ext[ext:lower()] end
  return M.file_default
end

return M
