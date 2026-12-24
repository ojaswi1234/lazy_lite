-- mod-version:3
-- Comprehensive Universal Multi-Stack Snippet Library for Lite XL
-- Covers: React, Next.js, Vue 3, Svelte, Express, FastAPI, Flask, Django,
--         Spring Boot, Go, Rust, C/C++, Java, SQL, Docker, K8s, GitHub Actions,
--         Tailwind CSS, and HTML5.

local core = require "core"

-- [AUTO-GENERATED CACHED COLORS FOR GC OPTIMIZATION]
local _COLOR_CACHE = {
  [0] = {103,232,249},
  [1] = {59,7,100},
  [2] = {238,242,255},
  [3] = {76,5,25},
  [4] = {139,92,246},
  [5] = {82,82,91},
  [6] = {8,51,68},
  [7] = {253,242,248},
  [8] = {253,244,255},
  [9] = {156,163,175},
  [10] = {24,24,27},
  [11] = {129,140,248},
  [12] = {76,29,149},
  [13] = {74,4,78},
  [14] = {46,16,101},
  [15] = {20,83,45},
  [16] = {2,44,34},
  [17] = {196,181,253},
  [18] = {2,6,23},
  [19] = {254,215,170},
  [20] = {74,222,128},
  [21] = {204,251,241},
  [22] = {12,74,110},
  [23] = {55,48,163},
  [24] = {125,211,252},
  [25] = {190,18,60},
  [26] = {254,249,195},
  [27] = {127,29,29},
  [28] = {251,191,36},
  [29] = {31,41,55},
  [30] = {159,18,57},
  [31] = {167,243,208},
  [32] = {251,113,133},
  [33] = {239,246,255},
  [34] = {209,213,219},
  [35] = {254,243,199},
  [36] = {217,119,6},
  [37] = {240,171,252},
  [38] = {21,128,61},
  [39] = {39,39,42},
  [40] = {29,78,216},
  [41] = {241,245,249},
  [42] = {236,253,245},
  [43] = {124,58,237},
  [44] = {209,250,229},
  [45] = {240,249,255},
  [46] = {6,78,59},
  [47] = {168,85,247},
  [48] = {107,114,128},
  [49] = {23,37,84},
  [50] = {6,182,212},
  [51] = {34,197,94},
  [52] = {254,240,138},
  [53] = {220,252,231},
  [54] = {15,118,110},
  [55] = {112,26,117},
  [56] = {63,98,18},
  [57] = {52,211,153},
  [58] = {157,23,77},
  [59] = {225,29,72},
  [60] = {186,230,253},
  [61] = {59,130,246},
  [62] = {165,180,252},
  [63] = {187,247,208},
  [64] = {251,207,232},
  [65] = {14,165,233},
  [66] = {245,243,255},
  [67] = {49,46,129},
  [68] = {232,121,249},
  [69] = {224,231,255},
  [70] = {136,19,55},
  [71] = {253,224,71},
  [72] = {253,164,175},
  [73] = {249,168,212},
  [74] = {234,179,8},
  [75] = {63,63,70},
  [76] = {67,56,202},
  [77] = {8,47,73},
  [78] = {45,212,191},
  [79] = {91,33,182},
  [80] = {250,232,255},
  [81] = {153,27,27},
  [82] = {132,204,22},
  [83] = {30,41,59},
  [84] = {5,46,22},
  [85] = {56,189,248},
  [86] = {255,228,230},
  [87] = {216,180,254},
  [88] = {244,244,245},
  [89] = {100,116,139},
  [90] = {79,70,229},
  [91] = {6,95,70},
  [92] = {250,250,250},
  [93] = {251,146,60},
  [94] = {71,85,105},
  [95] = {96,165,250},
  [96] = {75,85,99},
  [97] = {94,234,212},
  [98] = {3,7,18},
  [99] = {101,163,13},
  [100] = {244,114,182},
  [101] = {109,40,217},
  [102] = {254,205,211},
  [103] = {110,231,183},
  [104] = {131,24,67},
  [105] = {199,210,254},
  [106] = {254,252,232},
  [107] = {19,78,74},
  [108] = {194,65,12},
  [109] = {233,213,255},
  [110] = {202,138,4},
  [111] = {163,230,53},
  [112] = {20,184,166},
  [113] = {5,150,105},
  [114] = {51,65,85},
  [115] = {253,186,116},
  [116] = {3,105,161},
  [117] = {30,58,138},
  [118] = {26,46,5},
  [119] = {124,45,18},
  [120] = {217,249,157},
  [121] = {80,7,36},
  [122] = {240,253,244},
  [123] = {148,163,184},
  [124] = {4,47,46},
  [125] = {21,94,117},
  [126] = {54,83,20},
  [127] = {22,78,99},
  [128] = {99,102,241},
  [129] = {239,68,68},
  [130] = {113,113,122},
  [131] = {69,26,3},
  [132] = {226,232,240},
  [133] = {236,252,203},
  [134] = {224,242,254},
  [135] = {219,234,254},
  [136] = {237,233,254},
  [137] = {190,24,93},
  [138] = {4,120,87},
  [139] = {250,245,255},
  [140] = {30,64,175},
  [141] = {146,64,14},
  [142] = {252,165,165},
  [143] = {253,230,138},
  [144] = {14,116,144},
  [145] = {254,226,226},
  [146] = {255,241,242},
  [147] = {153,246,228},
  [148] = {161,98,7},
  [149] = {180,83,9},
  [150] = {133,77,14},
  [151] = {147,197,253},
  [152] = {217,70,239},
  [153] = {247,254,231},
  [154] = {250,204,21},
  [155] = {167,139,250},
  [156] = {16,185,129},
  [157] = {240,253,250},
  [158] = {17,94,89},
  [159] = {8,145,178},
  [160] = {248,113,113},
  [161] = {17,24,39},
  [162] = {234,88,12},
  [163] = {219,39,119},
  [164] = {236,72,153},
  [165] = {9,9,11},
  [166] = {220,38,38},
  [167] = {77,124,15},
  [168] = {254,242,242},
  [169] = {190,242,100},
  [170] = {207,250,254},
  [171] = {66,32,6},
  [172] = {67,20,7},
  [173] = {221,214,254},
  [174] = {134,25,143},
  [175] = {154,52,18},
  [176] = {245,208,254},
  [177] = {252,211,77},
  [178] = {229,231,235},
  [179] = {165,243,252},
  [180] = {243,232,255},
  [181] = {126,34,206},
  [182] = {88,28,135},
  [183] = {162,28,175},
  [184] = {191,219,254},
  [185] = {15,23,42},
  [186] = {255,237,213},
  [187] = {185,28,28},
  [188] = {2,132,199},
  [189] = {249,115,22},
  [190] = {192,132,252},
  [191] = {245,158,11},
  [192] = {252,231,243},
  [193] = {161,161,170},
  [194] = {37,99,235},
  [195] = {147,51,234},
  [196] = {22,163,74},
  [197] = {255,251,235},
  [198] = {55,65,81},
  [199] = {228,228,231},
  [200] = {113,63,18},
  [201] = {236,254,255},
  [202] = {34,211,238},
  [203] = {254,202,202},
  [204] = {13,148,136},
  [205] = {107,33,168},
  [206] = {30,27,75},
  [207] = {120,53,15},
  [208] = {249,250,251},
  [209] = {22,101,52},
  [210] = {255,247,237},
  [211] = {243,244,246},
  [212] = {203,213,225},
  [213] = {212,212,216},
  [214] = {69,10,10},
  [215] = {248,250,252},
  [216] = {7,89,133},
  [217] = {244,63,94},
  [218] = {192,38,211},
  [219] = {134,239,172},
}
local config = require "core.config"
local snippets = nil
if config.plugins.snippets ~= false then
  local ok_sn, sn_mod = pcall(require, "plugins.snippets")
  if ok_sn then snippets = sn_mod end
end
if config.plugins.lsp_snippets ~= false then pcall(require, "plugins.lsp_snippets") end
if config.plugins.emmet ~= false then pcall(require, "plugins.emmet") end
local autocomplete = nil
if config.plugins.autocomplete ~= false then
  local ok_ac, ac_mod = pcall(require, "plugins.autocomplete")
  if ok_ac then autocomplete = ac_mod end
end

local SNIPPET_PACKS = {
  -- ==========================================================================
  -- 1. REACT, NEXT.JS & TYPESCRIPT / JAVASCRIPT
  -- ==========================================================================
  {
    files = { "%.jsx$", "%.tsx$", "%.js$", "%.ts$", "%.mjs$", "%.cjs$" },
    snippets = {
      -- React Components
      { trigger = "rfce", desc = "React Functional Component (Default Export)", template = "import React from 'react';\n\nfunction ${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}}() {\n\treturn (\n\t\t<div>\n\t\t\t${0:Content}\n\t\t</div>\n\t);\n}\n\nexport default ${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}};\n" },
      { trigger = "rafce", desc = "React Arrow Function Component (Default Export)", template = "import React from 'react';\n\nconst ${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}} = () => {\n\treturn (\n\t\t<div>\n\t\t\t${0:Content}\n\t\t</div>\n\t);\n};\n\nexport default ${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}};\n" },
      { trigger = "rfc", desc = "React Functional Component (Named Export)", template = "import React from 'react';\n\nexport const ${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}} = () => {\n\treturn (\n\t\t<div>\n\t\t\t${0:Content}\n\t\t</div>\n\t);\n};\n" },
      { trigger = "rafc", desc = "React Arrow Component (Named Export)", template = "export const ${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}} = () => {\n\treturn (\n\t\t<div>\n\t\t\t${0:Content}\n\t\t</div>\n\t);\n};\n" },
      { trigger = "rcc", desc = "React Class Component", template = "import React, { Component } from 'react';\n\nexport default class ${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}} extends Component {\n\trender() {\n\t\treturn (\n\t\t\t<div>\n\t\t\t\t${0:Content}\n\t\t\t</div>\n\t\t);\n\t}\n}\n" },
      { trigger = "rconst", desc = "React Class Constructor with State", template = "constructor(props) {\n\tsuper(props);\n\tthis.state = {\n\t\t${1:key}: ${2:value}\n\t};\n}" },
      
      -- TypeScript React Components
      { trigger = "tsrfce", desc = "TypeScript React Functional Component", template = "import React from 'react';\n\ninterface ${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}}Props {\n\t${2:children}?: React.ReactNode;\n}\n\nfunction ${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}}({ ${3:} }: ${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}}Props) {\n\treturn (\n\t\t<div>\n\t\t\t${0:Content}\n\t\t</div>\n\t);\n}\n\nexport default ${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}};\n" },
      { trigger = "tsrafce", desc = "TypeScript React Arrow Component", template = "import React from 'react';\n\ninterface ${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}}Props {\n\t${2:children}?: React.ReactNode;\n}\n\nconst ${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}}: React.FC<${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}}Props> = ({ ${3:} }) => {\n\treturn (\n\t\t<div>\n\t\t\t${0:Content}\n\t\t</div>\n\t);\n};\n\nexport default ${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}};\n" },

      -- React Hooks
      { trigger = "useState", desc = "React useState hook", template = "const [${1:state}, set${1/(.*)/${1:/capitalize}/}] = useState(${2:initialState});$0" },
      { trigger = "usf", desc = "React useState shorthand", template = "const [${1:state}, set${1/(.*)/${1:/capitalize}/}] = useState(${2:initialState});$0" },
      { trigger = "useEffect", desc = "React useEffect hook", template = "useEffect(() => {\n  ${0:}\n}, [${1:deps}]);" },
      { trigger = "uef", desc = "React useEffect shorthand", template = "useEffect(() => {\n  ${0:}\n}, [${1:deps}]);" },
      { trigger = "useMemo", desc = "React useMemo hook", template = "const ${1:memoized} = useMemo(() => {\n  return ${0:};\n}, [${2:deps}]);" },
      { trigger = "umm", desc = "React useMemo shorthand", template = "const ${1:memoized} = useMemo(() => ${0:compute}, [${2:deps}]);" },
      { trigger = "useCallback", desc = "React useCallback hook", template = "const ${1:callback} = useCallback((${2:params}) => {\n  ${0:}\n}, [${3:deps}]);" },
      { trigger = "ucb", desc = "React useCallback shorthand", template = "const ${1:callback} = useCallback((${2:params}) => {\n  ${0:}\n}, [${3:deps}]);" },
      { trigger = "useRef", desc = "React useRef hook", template = "const ${1:ref} = useRef(${2:null});$0" },
      { trigger = "urf", desc = "React useRef shorthand", template = "const ${1:ref} = useRef(${2:null});$0" },
      { trigger = "useContext", desc = "React useContext hook", template = "const ${1:value} = useContext(${2:Context});$0" },
      { trigger = "ucc", desc = "React useContext shorthand", template = "const ${1:value} = useContext(${2:Context});$0" },
      { trigger = "useReducer", desc = "React useReducer hook", template = "const [${1:state}, ${2:dispatch}] = useReducer(${3:reducer}, ${4:initialState});$0" },
      { trigger = "urd", desc = "React useReducer shorthand", template = "const [${1:state}, ${2:dispatch}] = useReducer(${3:reducer}, ${4:initialState});$0" },

      -- Next.js 14 App Router
      { trigger = "nextpage", desc = "Next.js App Router Page Component", template = "export default function ${1:$TM_FILENAME_BASE}() {\n  return (\n    <main className=\"container mx-auto p-4\">\n      <h1 className=\"text-2xl font-bold\">${1:$TM_FILENAME_BASE}</h1>\n      ${0:}\n    </main>\n  );\n}\n" },
      { trigger = "nextlayout", desc = "Next.js App Router Layout Component", template = "export default function ${1:Root}Layout({\n  children,\n}: {\n  children: React.ReactNode;\n}) {\n  return (\n    <div className=\"min-h-screen flex flex-col\">\n      ${0:}\n      <main className=\"flex-1\">{children}</main>\n    </div>\n  );\n}\n" },
      { trigger = "nextloading", desc = "Next.js Loading UI component", template = "export default function Loading() {\n  return (\n    <div className=\"flex items-center justify-center min-h-[50vh]\">\n      <div className=\"animate-spin rounded-full h-8 w-8 border-b-2 border-primary\" />\n    </div>\n  );\n}\n" },
      { trigger = "nexterror", desc = "Next.js Error boundary component", template = "'use client';\n\nimport { useEffect } from 'react';\n\nexport default function Error({\n  error,\n  reset,\n}: {\n  error: Error & { digest?: string };\n  reset: () => void;\n}) {\n  useEffect(() => {\n    console.error(error);\n  }, [error]);\n\n  return (\n    <div className=\"p-6 text-center\">\n      <h2 className=\"text-xl font-semibold mb-4\">Something went wrong!</h2>\n      <button\n        onClick={() => reset()}\n        className=\"px-4 py-2 bg-red-600 text-white rounded-md hover:bg-red-700\"\n      >\n        Try again\n      </button>\n    </div>\n  );\n}\n" },
      { trigger = "nextapi", desc = "Next.js App Router Route Handler (API)", template = "import { NextResponse } from 'next/server';\n\nexport async function GET(request: Request) {\n  return NextResponse.json({ message: '${1:Hello World}' });\n}\n\nexport async function POST(request: Request) {\n  const data = await request.json();\n  return NextResponse.json({ success: true, data });\n}\n" },
      { trigger = "useClient", desc = "'use client' directive", template = "'use client';\n$0" },
      { trigger = "useServer", desc = "'use server' directive", template = "'use server';\n$0" },

      -- Imports & Exports
      { trigger = "imr", desc = "import React from 'react'", template = "import React from 'react';\n$0" },
      { trigger = "imrd", desc = "import ReactDOM from 'react-dom/client'", template = "import ReactDOM from 'react-dom/client';\n$0" },
      { trigger = "imrc", desc = "import React, { useState, useEffect }", template = "import React, { useState, useEffect } from 'react';\n$0" },
      { trigger = "imp", desc = "import module from 'path'", template = "import ${1:module} from '${2:path}';\n$0" },
      { trigger = "imd", desc = "import { destructured } from 'path'", template = "import { ${1:exports} } from '${2:path}';\n$0" },
      { trigger = "exp", desc = "export default name", template = "export default ${1:name};\n$0" },
      { trigger = "exd", desc = "export { destructured } from 'path'", template = "export { ${1:exports} } from '${2:path}';\n$0" },
      { trigger = "enf", desc = "export const func = () => {}", template = "export const ${1:name} = (${2:params}) => {\n  ${0:}\n};\n" },

      -- Console Statements
      { trigger = "clg", desc = "console.log()", template = "console.log(${1:val});$0" },
      { trigger = "cle", desc = "console.error()", template = "console.error(${1:err});$0" },
      { trigger = "clw", desc = "console.warn()", template = "console.warn(${1:msg});$0" },
      { trigger = "clt", desc = "console.table()", template = "console.table(${1:data});$0" },
      { trigger = "ct", desc = "console.time() / timeEnd()", template = "console.time('${1:timer}');\n${0:}\nconsole.timeEnd('${1:timer}');" },

      -- Core JavaScript / TypeScript
      { trigger = "fn", desc = "Named Function", template = "function ${1:name}(${2:params}) {\n  ${0:}\n}" },
      { trigger = "afn", desc = "Arrow Function", template = "const ${1:name} = (${2:params}) => {\n  ${0:}\n};" },
      { trigger = "asyncfn", desc = "Async Function", template = "async function ${1:name}(${2:params}) {\n  try {\n    ${0:}\n  } catch (err) {\n    console.error(err);\n  }\n}" },
      { trigger = "prom", desc = "New Promise", template = "new Promise((resolve, reject) => {\n  ${0:}\n});" },
      { trigger = "trycatch", desc = "try-catch block", template = "try {\n  ${0:}\n} catch (err) {\n  console.error(err);\n}" },
      { trigger = "forof", desc = "for-of loop", template = "for (const ${1:item} of ${2:iterable}) {\n  ${0:}\n}" },
      { trigger = "forin", desc = "for-in loop", template = "for (const ${1:key} in ${2:object}) {\n  ${0:}\n}" },
      { trigger = "fori", desc = "for-index loop", template = "for (let ${1:i} = 0; ${1:i} < ${2:n}; ${1:i}++) {\n  ${0:}\n}" },
      { trigger = "fetch", desc = "fetch API request", template = "const res = await fetch('${1:https://api.example.com}', {\n\tmethod: '${2|GET,POST,PUT,PATCH,DELETE|}',\n\theaders: { 'Content-Type': 'application/json' },\n});\nconst data = await res.json();\n$0" },
      { trigger = "clo", desc = "console.log('label', value)", template = "console.log('${1:value}', ${1:value});$0" },
      { trigger = "nfn", desc = "Named arrow function", template = "const ${1:name} = (${2:params}) => {\n\t$0\n};" },
      { trigger = "anfn", desc = "Anonymous arrow function", template = "(${1:params}) => {\n\t$0\n}" },
      { trigger = "sto", desc = "setTimeout()", template = "setTimeout(() => {\n\t$0\n}, ${1:1000});" },
      { trigger = "sti", desc = "setInterval()", template = "setInterval(() => {\n\t$0\n}, ${1:1000});" },
      { trigger = "req", desc = "const module = require()", template = "const ${1:module} = require('${2:module}');$0" }
    }
  },

  -- ==========================================================================
  -- 2. VUE.JS 3 (SINGLE FILE COMPONENTS & COMPOSITION API)
  -- ==========================================================================
  {
    files = { "%.vue$" },
    snippets = {
      { trigger = "vbase", desc = "Vue 3 SFC boilerplate (<script setup>)", template = "<template>\n  <div class=\"${1:container}\">\n    ${0:<h1>Hello Vue 3</h1>}\n  </div>\n</template>\n\n<script setup lang=\"ts\">\nimport { ref } from 'vue';\n\n</script>\n\n<style scoped>\n\n</style>\n" },
      { trigger = "vbase-setup", desc = "Vue 3 SFC standard setup", template = "<template>\n  <div>\n    ${0:}\n  </div>\n</template>\n\n<script setup>\nimport { ref, onMounted } from 'vue';\n\n</script>\n\n<style scoped>\n\n</style>\n" },
      { trigger = "vref", desc = "Vue ref() state", template = "const ${1:name} = ref(${2:initialValue});$0" },
      { trigger = "vreactive", desc = "Vue reactive() state", template = "const ${1:state} = reactive({\n  ${2:key}: ${3:value},\n});$0" },
      { trigger = "vcomputed", desc = "Vue computed() property", template = "const ${1:name} = computed(() => {\n  return ${2:};\n});$0" },
      { trigger = "vwatch", desc = "Vue watch() effect", template = "watch(${1:source}, (${2:newVal}, ${3:oldVal}) => {\n  ${0:}\n});" },
      { trigger = "vwatchEffect", desc = "Vue watchEffect()", template = "watchEffect(() => {\n  ${0:}\n});" },
      { trigger = "vonMounted", desc = "Vue onMounted lifecycle hook", template = "onMounted(() => {\n  ${0:}\n});" },
      { trigger = "vonUnmounted", desc = "Vue onUnmounted lifecycle hook", template = "onUnmounted(() => {\n  ${0:}\n});" },
      { trigger = "vfor", desc = "v-for directive", template = "v-for=\"(${1:item}, ${2:index}) in ${3:items}\" :key=\"${2:index}\"$0" },
      { trigger = "vif", desc = "v-if directive", template = "v-if=\"${1:condition}\"$0" },
      { trigger = "velse", desc = "v-else directive", template = "v-else$0" },
      { trigger = "vmodel", desc = "v-model directive", template = "v-model=\"${1:model}\"$0" },
      { trigger = "vprops", desc = "defineProps() definition", template = "const props = defineProps<{\n  ${1:propName}: ${2:string};\n}>();$0" },
      { trigger = "vemits", desc = "defineEmits() definition", template = "const emit = defineEmits<{\n  (e: '${1:change}', ${2:value}: ${3:any}): void;\n}>();$0" }
    }
  },

  -- ==========================================================================
  -- 3. SVELTE
  -- ==========================================================================
  {
    files = { "%.svelte$" },
    snippets = {
      { trigger = "svbase", desc = "Svelte Component boilerplate", template = "<script lang=\"ts\">\n  export let ${1:name}: string = '${2:world}';\n</script>\n\n<main>\n  <h1>Hello {${1:name}}!</h1>\n  ${0:}\n</main>\n\n<style>\n  main {\n    padding: 1rem;\n  }\n</style>\n" },
      { trigger = "onMount", desc = "Svelte onMount lifecycle", template = "onMount(() => {\n  ${0:}\n});" },
      { trigger = "onDestroy", desc = "Svelte onDestroy lifecycle", template = "onDestroy(() => {\n  ${0:}\n});" },
      { trigger = "createEventDispatcher", desc = "Svelte dispatch event", template = "const dispatch = createEventDispatcher();\ndispatch('${1:event}', { ${2:data} });$0" }
    }
  },

  -- ==========================================================================
  -- 4. NODE.JS & EXPRESS BACKEND
  -- ==========================================================================
  {
    files = { "%.js$", "%.ts$", "%.mjs$" },
    snippets = {
      { trigger = "exps", desc = "Express Server Boilerplate", template = "const express = require('express');\nconst app = express();\nconst PORT = process.env.PORT || ${1:3000};\n\napp.use(express.json());\n\napp.get('/', (req, res) => {\n\tres.json({ message: 'API is running' });\n});\n\napp.listen(PORT, () => {\n\tconsole.log(`Server running on http://localhost:\\${PORT}`);\n});\n$0" },
      { trigger = "router", desc = "Express Router module", template = "const express = require('express');\nconst router = express.Router();\n\nrouter.get('/', async (req, res) => {\n  try {\n    ${0:res.json({ success: true });}\n  } catch (err) {\n    res.status(500).json({ error: err.message });\n  }\n});\n\nmodule.exports = router;\n" },
      { trigger = "middleware", desc = "Express Middleware function", template = "const ${1:middlewareName} = (req, res, next) => {\n  ${0:}\n  next();\n};\n\nmodule.exports = ${1:middlewareName};\n" }
    }
  },

  -- ==========================================================================
  -- 5. PYTHON (FASTAPI, FLASK, DJANGO & CORE PYTHON)
  -- ==========================================================================
  {
    files = { "%.py$", "%.pyw$" },
    snippets = {
      -- FastAPI
      { trigger = "fapi", desc = "FastAPI Application Boilerplate", template = "from fastapi import FastAPI, HTTPException\nfrom pydantic import BaseModel\n\napp = FastAPI(title=\"${1:My API}\", version=\"1.0.0\")\n\n@app.get(\"/\")\ndef root():\n    return {\"message\": \"API is online\"}\n\n$0" },
      { trigger = "fapiroute", desc = "FastAPI APIRouter module", template = "from fastapi import APIRouter, HTTPException, status\n\nrouter = APIRouter(prefix=\"/${1:items}\", tags=[\"${1:items}\"])\n\n@router.get(\"/\")\ndef get_all():\n    return [${0:}]\n" },
      { trigger = "pydantic", desc = "Pydantic BaseModel schema", template = "from pydantic import BaseModel, Field\nfrom typing import Optional\n\nclass ${1:ItemSchema}(BaseModel):\n    ${2:id}: int\n    ${3:name}: str\n    ${4:description}: Optional[str] = None\n$0" },

      -- Flask
      { trigger = "flask", desc = "Flask App Boilerplate", template = "from flask import Flask, jsonify, request\n\napp = Flask(__name__)\n\n@app.route(\"/\")\ndef index():\n    return jsonify({\"message\": \"Hello from Flask\"})\n\nif __name__ == \"__main__\":\n    app.run(debug=True, port=${1:5000})\n$0" },
      { trigger = "flaskroute", desc = "Flask route handler", template = "@app.route(\"/${1:api}\", methods=[\"${2|GET,POST,PUT,PATCH,DELETE|}\"])\ndef ${3:handler}():\n\t${0:return jsonify({\"status\": \"ok\"})}" },

      -- Django
      { trigger = "djmodel", desc = "Django ORM Model", template = "from django.db import models\n\nclass ${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}}(models.Model):\n\t${2:title} = models.CharField(max_length=200)\n\tcreated_at = models.DateTimeField(auto_now_add=True)\n\tupdated_at = models.DateTimeField(auto_now=True)\n\n\tdef __str__(self):\n\t\treturn self.${2:title}\n\n\tclass Meta:\n\t\tverbose_name_plural = \"${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}}s\"\n$0" },
      { trigger = "djview", desc = "Django Functional View", template = "from django.shortcuts import render, get_object_or_404, redirect\nfrom django.http import JsonResponse\n\ndef ${1:my_view}(request):\n    ${0:return render(request, \"${2:index.html}\", {})}\n" },

      -- Core Python
      { trigger = "def", desc = "Python function definition", template = "def ${1:name}(${2:params}):\n    ${3:pass}\n$0" },
      { trigger = "asyncdef", desc = "Python async function", template = "async def ${1:name}(${2:params}):\n    ${3:pass}\n$0" },
      { trigger = "class", desc = "Python class definition", template = "class ${1:ClassName}:\n    def __init__(self, ${2:params}):\n        ${3:pass}\n$0" },
      { trigger = "init", desc = "Python __init__ constructor", template = "def __init__(self, ${1:params}):\n    ${2:pass}\n$0" },
      { trigger = "ifmain", desc = "Python if __name__ == '__main__'", template = "if __name__ == \"__main__\":\n    ${1:main()}\n$0" },
      { trigger = "try", desc = "Python try-except block", template = "try:\n    ${1:pass}\nexcept ${2:Exception} as ${3:e}:\n    ${4:raise e}\n$0" },
      { trigger = "tryf", desc = "Python try-except-finally block", template = "try:\n    ${1:pass}\nexcept ${2:Exception} as ${3:e}:\n    ${4:raise e}\nfinally:\n    ${5:pass}\n$0" },
      { trigger = "for", desc = "Python for-in loop", template = "for ${1:item} in ${2:iterable}:\n    ${3:pass}\n$0" },
      { trigger = "fori", desc = "Python range index loop", template = "for ${1:i} in range(${2:n}):\n    ${3:pass}\n$0" },
      { trigger = "with", desc = "Python with-open statement", template = "with open(${1:\"filename\"}, \"${2:r}\") as ${3:f}:\n    ${4:data = f.read()}\n$0" },
      { trigger = "prop", desc = "Python @property getter", template = "@property\ndef ${1:name}(self):\n    return self._${1:name}\n$0" },
      { trigger = "pr", desc = "Python print statement", template = "print(f\"${1:message}\")$0" },
      { trigger = "lambda", desc = "Python lambda expression", template = "lambda ${1:x}: ${2:x}" },
      { trigger = "listcomp", desc = "Python list comprehension", template = "[${1:x} for ${1:x} in ${2:iterable} if ${3:True}]" },
      { trigger = "dictcomp", desc = "Python dictionary comprehension", template = "{${1:k}: ${2:v} for ${1:k}, ${2:v} in ${3:iterable}}" },
      { trigger = "docstr", desc = "Python docstring template", template = "\"\"\"${1:Description}\n\nArgs:\n    ${2:arg}: ${3:desc}\n\nReturns:\n    ${4:desc}\n\"\"\"$0" }
    }
  },

  -- ==========================================================================
  -- 6. JAVA & SPRING BOOT
  -- ==========================================================================
  {
    files = { "%.java$" },
    snippets = {
      { trigger = "psvm", desc = "Java main method (public static void main)", template = "public static void main(String[] args) {\n\t$0\n}" },
      { trigger = "main", desc = "Java main method", template = "public static void main(String[] args) {\n\t$0\n}" },
      { trigger = "sout", desc = "System.out.println()", template = "System.out.println(${1:val});$0" },
      { trigger = "serr", desc = "System.err.println()", template = "System.err.println(${1:err});$0" },
      { trigger = "ctor", desc = "Java constructor", template = "${1|public,private,protected|} ${2:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}}(${3:}) {\n\t$0\n}" },
      { trigger = "class", desc = "Java class", template = "${1|public,private|} class ${2:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}} {\n\t$0\n}" },
      { trigger = "iface", desc = "Java interface", template = "public interface ${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}} {\n\t$0\n}" },
      { trigger = "record", desc = "Java record", template = "public record ${1:Name}(${2:String id}) {}$0" },
      { trigger = "foreach", desc = "Java enhanced for-each loop", template = "for (${1:var} ${2:item} : ${3:items}) {\n\t$0\n}" },
      { trigger = "tryres", desc = "Java try-with-resources", template = "try (${1:var res = open()}) {\n\t$0\n} catch (${2:Exception} e) {\n\te.printStackTrace();\n}" },
      { trigger = "jtest", desc = "JUnit 5 @Test method", template = "@Test\nvoid ${1:shouldWork}() {\n\t$0\n}" },
      { trigger = "sbcontroller", desc = "Spring Boot @RestController", template = "package ${1:com.example.demo.controller};\n\nimport org.springframework.web.bind.annotation.*;\nimport org.springframework.http.ResponseEntity;\n\n@RestController\n@RequestMapping(\"/api/${2:v1}\")\npublic class ${3:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}}Controller {\n\n\t@GetMapping\n\tpublic ResponseEntity<?> getAll() {\n\t\treturn ResponseEntity.ok($0);\n\t}\n}\n" },
      { trigger = "sbservice", desc = "Spring Boot @Service class", template = "package ${1:com.example.demo.service};\n\nimport org.springframework.stereotype.Service;\n\n@Service\npublic class ${2:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}}Service {\n\t$0\n}\n" },
      { trigger = "sbrepo", desc = "Spring Data JPA @Repository interface", template = "package ${1:com.example.demo.repository};\n\nimport org.springframework.data.jpa.repository.JpaRepository;\nimport org.springframework.stereotype.Repository;\n\n@Repository\npublic interface ${2:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}}Repository extends JpaRepository<${3:ItemEntity}, ${4:Long}> {\n}\n" },
      { trigger = "sbentity", desc = "JPA @Entity definition", template = "package ${1:com.example.demo.model};\n\nimport jakarta.persistence.*;\n\n@Entity\n@Table(name = \"${2:items}\")\npublic class ${3:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}}Entity {\n\n\t@Id\n\t@GeneratedValue(strategy = GenerationType.IDENTITY)\n\tprivate Long id;\n\n\tprivate String name;\n\n\tpublic Long getId() { return id; }\n\tpublic void setId(Long id) { this.id = id; }\n\tpublic String getName() { return name; }\n\tpublic void setName(String name) { this.name = name; }\n}\n" },
      { trigger = "fori", desc = "Java index for loop", template = "for (int ${1:i} = 0; ${1:i} < ${2:n}; ${1:i}++) {\n\t$0\n}" },
      { trigger = "trycatch", desc = "Java try-catch block", template = "try {\n\t$0\n} catch (${1:Exception} e) {\n\te.printStackTrace();\n}" }
    }
  },

  -- ==========================================================================
  -- 7. GO (GOLANG, GIN & FIBER)
  -- ==========================================================================
  {
    files = { "%.go$" },
    snippets = {
      { trigger = "main", desc = "Go main package & entrypoint", template = "package main\n\nimport \"fmt\"\n\nfunc main() {\n\tfmt.Println(\"Hello, World!\")\n\t$0\n}" },
      { trigger = "gin-app", desc = "Gin Web Server Boilerplate", template = "package main\n\nimport (\n\t\"github.com/gin-gonic/gin\"\n)\n\nfunc main() {\n\tr := gin.Default()\n\tr.GET(\"/\", func(c *gin.Context) {\n\t\tc.JSON(200, gin.H{\"message\": \"Gin API is running\"})\n\t})\n\tr.Run(\":${1:8080}\")\n}\n$0" },
      { trigger = "fiber-app", desc = "Fiber Web Server Boilerplate", template = "package main\n\nimport (\n\t\"github.com/gofiber/fiber/v2\"\n)\n\nfunc main() {\n\tapp := fiber.New()\n\n\tapp.Get(\"/\", func(c *fiber.Ctx) error {\n\t\treturn c.JSON(fiber.Map{\"message\": \"Fiber API is running\"})\n\t})\n\n\tapp.Listen(\":${1:3000}\")\n}\n$0" },
      { trigger = "func", desc = "Go function with return", template = "func ${1:name}(${2:params}) ${3:error} {\n\t$0\n}" },
      { trigger = "fn", desc = "Go simple function", template = "func ${1:name}(${2:params}) {\n\t$0\n}" },
      { trigger = "meth", desc = "Go method on struct receiver", template = "func (${1:r} *${2:Type}) ${3:name}(${4:params}) ${5:error} {\n\t$0\n}" },
      { trigger = "iferr", desc = "Go if err != nil check", template = "if err != nil {\n\treturn ${1:err}\n}\n$0" },
      { trigger = "ife", desc = "Go if-else condition", template = "if ${1:condition} {\n\t$2\n} else {\n\t$0\n}" },
      { trigger = "forr", desc = "Go for range loop", template = "for ${1:k}, ${2:v} := range ${3:items} {\n\t$0\n}" },
      { trigger = "fori", desc = "Go standard index loop", template = "for ${1:i} := 0; ${1:i} < ${2:n}; ${1:i}++ {\n\t$0\n}" },
      { trigger = "struct", desc = "Go struct definition", template = "type ${1:Name} struct {\n\t${2:Field} ${3:string} `json:\"${4:field}\"`\n}\n$0" },
      { trigger = "interface", desc = "Go interface definition", template = "type ${1:Name} interface {\n\t${2:Method}(${3:params}) ${4:error}\n}\n$0" },
      { trigger = "go", desc = "Go anonymous goroutine", template = "go func() {\n\t$0\n}()" },
      { trigger = "test", desc = "Go unit test function", template = "func Test${1:Name}(t *testing.T) {\n\t$0\n}" },
      { trigger = "pln", desc = "Go fmt.Println", template = "fmt.Println(${1:val})$0" }
    }
  },

  -- ==========================================================================
  -- 8. RUST (AXUM, ACTIX & CORE RUST)
  -- ==========================================================================
  {
    files = { "%.rs$" },
    snippets = {
      { trigger = "fnmain", desc = "Rust main function", template = "fn main() {\n    println!(\"Hello, world!\");\n    $0\n}" },
      { trigger = "axum-app", desc = "Axum Web Server Boilerplate", template = "use axum::{routing::get, Json, Router};\nuse serde_json::{json, Value};\n\n#[tokio::main]\nasync fn main() {\n    let app = Router::new().route(\"/\", get(root));\n    let listener = tokio::net::TcpListener::bind(\"0.0.0.0:${1:3000}\").await.unwrap();\n    println!(\"Axum listening on :${1:3000}\");\n    axum::serve(listener, app).await.unwrap();\n}\n\nasync fn root() -> Json<Value> {\n    Json(json!({ \"message\": \"Axum API is running\" }))\n}\n$0" },
      { trigger = "actix-app", desc = "Actix Web Server Boilerplate", template = "use actix_web::{get, App, HttpResponse, HttpServer, Responder};\n\n#[get(\"/\")]\nasync fn index() -> impl Responder {\n    HttpResponse::Ok().json(serde_json::json!({ \"message\": \"Actix is running\" }))\n}\n\n#[actix_web::main]\nasync fn main() -> std::io::Result<()> {\n    HttpServer::new(|| App::new().service(index))\n        .bind((\"127.0.0.1\", ${1:8080}))?\n        .run()\n        .await\n}\n$0" },
      { trigger = "fn", desc = "Rust function", template = "fn ${1:name}(${2:params}) -> ${3:Result<(), Box<dyn std::error::Error>>} {\n    $0\n}" },
      { trigger = "struct", desc = "Rust struct", template = "#[derive(Debug, Clone, serde::Serialize, serde::Deserialize)]\npub struct ${1:Name} {\n    pub ${2:field}: ${3:String},\n}\n$0" },
      { trigger = "enum", desc = "Rust enum", template = "#[derive(Debug, PartialEq, Eq, Clone)]\npub enum ${1:Name} {\n    ${2:Variant},\n}\n$0" },
      { trigger = "impl", desc = "Rust impl block", template = "impl ${1:Type} {\n    pub fn new(${2:params}) -> Self {\n        Self {\n            $0\n        }\n    }\n}" },
      { trigger = "trait", desc = "Rust trait definition", template = "pub trait ${1:Name} {\n    fn ${2:method}(&self) -> ${3:()};\n}\n$0" },
      { trigger = "match", desc = "Rust match expression", template = "match ${1:expr} {\n    Ok(${2:val}) => ${3:val},\n    Err(${4:e}) => return Err(${4:e}.into()),\n}\n$0" },
      { trigger = "test", desc = "Rust unit test", template = "#[test]\nfn test_${1:name}() {\n    assert_eq!(${2:1 + 1}, ${3:2});\n    $0\n}" },
      { trigger = "pln", desc = "println! macro", template = "println!(\"${1:{}}\", ${2:val});$0" }
    }
  },

  -- ==========================================================================
  -- 9A. C (Pure C — strictly separated from C++)
  -- ==========================================================================
  {
    files = { "%.c$", "%.h$" },
    snippets = {
      { trigger = "main", desc = "C main entrypoint", template = "int main(int argc, char *argv[]) {\n\t$0\n\treturn 0;\n}" },
      { trigger = "inc", desc = "#include <system.h>", template = "#include <${1|stdio.h,stdlib.h,string.h,stdint.h,stdbool.h,math.h,ctype.h,time.h,limits.h,assert.h|}>\n$0" },
      { trigger = "incq", desc = "#include \"local.h\"", template = "#include \"${1:header.h}\"\n$0" },
      { trigger = "pragma", desc = "#pragma once header guard", template = "#pragma once\n$0" },
      { trigger = "guard", desc = "C header include guard", template = "#ifndef ${1:${TM_FILENAME_BASE/(.*)/${1:/upcase}/}_H}\n#define ${1:${TM_FILENAME_BASE/(.*)/${1:/upcase}/}_H}\n\n$0\n\n#endif /* ${1:${TM_FILENAME_BASE/(.*)/${1:/upcase}/}_H} */" },
      { trigger = "printf", desc = "printf statement", template = "printf(\"${1:%s}\\n\", ${2:val});$0" },
      { trigger = "scanf", desc = "scanf input", template = "scanf(\"${1|%d,%ld,%f,%lf,%c,%s|}\", &${2:var});$0" },
      { trigger = "fprintf", desc = "fprintf to stream", template = "fprintf(${1|stderr,stdout,fp|}, \"${2:%s}\\n\", ${3:val});$0" },
      { trigger = "fopen", desc = "Safe fopen/fclose block", template = "FILE *${1:fp} = fopen(\"${2:file.txt}\", \"${3|r,w,a,rb,wb|}\");\nif (!${1:fp}) {\n\tperror(\"fopen\");\n\treturn 1;\n}\n$0\nfclose(${1:fp});" },
      { trigger = "fgets", desc = "Read line with fgets", template = "char ${1:buf}[${2:256}];\nwhile (fgets(${1:buf}, sizeof(${1:buf}), ${3|stdin,fp|})) {\n\t$0\n}" },
      { trigger = "malloc", desc = "Dynamic allocation with NULL check", template = "${1:int} *${2:arr} = malloc(${3:n} * sizeof(*${2:arr}));\nif (!${2:arr}) {\n\treturn 1;\n}\n$0\nfree(${2:arr});" },
      { trigger = "for", desc = "C for loop", template = "for (int ${1:i} = 0; ${1:i} < ${2:n}; ${1:i}++) {\n\t$0\n}" },
      { trigger = "fori", desc = "C index for-loop", template = "for (size_t ${1:i} = 0; ${1:i} < ${2:n}; ${1:i}++) {\n\t$0\n}" },
      { trigger = "while", desc = "C while loop", template = "while (${1:condition}) {\n\t$0\n}" },
      { trigger = "if", desc = "C if statement", template = "if (${1:condition}) {\n\t$0\n}" },
      { trigger = "ifelse", desc = "C if-else statement", template = "if (${1:condition}) {\n\t$2\n} else {\n\t$0\n}" },
      { trigger = "switch", desc = "C switch statement", template = "switch (${1:expr}) {\n\tcase ${2:val}:\n\t\t$0\n\t\tbreak;\n\tdefault:\n\t\tbreak;\n}" },
      { trigger = "struct", desc = "C typedef struct definition", template = "typedef struct {\n\t${2:int} ${3:field};\n} ${1:Name};$0" },
      { trigger = "fn", desc = "C function definition", template = "${1:void} ${2:func_name}(${3:int arg}) {\n\t$0\n}" }
    }
  },

  -- ==========================================================================
  -- 9B. C++ (Modern C++ — strictly separated from pure C)
  -- ==========================================================================
  {
    files = { "%.cpp$", "%.cc$", "%.cxx$", "%.hpp$", "%.hxx$", "%.hh$", "%.c%+%+$", "%.h%+%+$", "%.inl$" },
    snippets = {
      { trigger = "main", desc = "C++ main entrypoint", template = "int main(int argc, char *argv[]) {\n\t$0\n\treturn 0;\n}" },
      { trigger = "inc", desc = "#include <stl_header>", template = "#include <${1|iostream,vector,string,unordered_map,map,unordered_set,set,algorithm,memory,numeric,queue,stack,utility,chrono,fstream,sstream|}>\n$0" },
      { trigger = "incq", desc = "#include \"local.hpp\"", template = "#include \"${1:header.hpp}\"\n$0" },
      { trigger = "pragma", desc = "#pragma once header guard", template = "#pragma once\n$0" },
      { trigger = "guard", desc = "C++ header include guard", template = "#ifndef ${1:${TM_FILENAME_BASE/(.*)/${1:/upcase}/}_HPP}\n#define ${1:${TM_FILENAME_BASE/(.*)/${1:/upcase}/}_HPP}\n\n$0\n\n#endif // ${1:${TM_FILENAME_BASE/(.*)/${1:/upcase}/}_HPP}" },
      { trigger = "cout", desc = "std::cout stream", template = "std::cout << ${1:\"message\"} << '\\n';$0" },
      { trigger = "cerr", desc = "std::cerr stream", template = "std::cerr << ${1:\"error\"} << '\\n';$0" },
      { trigger = "cin", desc = "std::cin stream", template = "std::cin >> ${1:var};$0" },
      { trigger = "for", desc = "C++ for loop", template = "for (int ${1:i} = 0; ${1:i} < ${2:n}; ++${1:i}) {\n\t$0\n}" },
      { trigger = "fori", desc = "C++ index for-loop", template = "for (std::size_t ${1:i} = 0; ${1:i} < ${2:n}; ++${1:i}) {\n\t$0\n}" },
      { trigger = "foreach", desc = "Range-based for loop (C++)", template = "for (const auto &${1:item} : ${2:container}) {\n\t$0\n}" },
      { trigger = "while", desc = "C++ while loop", template = "while (${1:condition}) {\n\t$0\n}" },
      { trigger = "if", desc = "C++ if statement", template = "if (${1:condition}) {\n\t$0\n}" },
      { trigger = "ifelse", desc = "C++ if-else statement", template = "if (${1:condition}) {\n\t$2\n} else {\n\t$0\n}" },
      { trigger = "switch", desc = "C++ switch statement", template = "switch (${1:expr}) {\n\tcase ${2:val}:\n\t\t$0\n\t\tbreak;\n\tdefault:\n\t\tbreak;\n}" },
      { trigger = "try", desc = "C++ try-catch block", template = "try {\n\t$1\n} catch (const std::exception &${2:e}) {\n\tstd::cerr << ${2:e}.what() << '\\n';\n\t$0\n}" },
      { trigger = "class", desc = "C++ class definition", template = "class ${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}} {\npublic:\n\t${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}}();\n\t~${1:${TM_FILENAME_BASE/(.*)/${1:/pascalcase}/}}();\n\nprivate:\n\t$0\n};" },
      { trigger = "struct", desc = "C++ struct definition", template = "struct ${1:Name} {\n\t${2:int} ${3:field}{};\n};$0" },
      { trigger = "ns", desc = "C++ namespace", template = "namespace ${1:name} {\n\n$0\n\n} // namespace ${1:name}" },
      { trigger = "tmpl", desc = "C++ template declaration", template = "template <typename ${1:T}>\n$0" },
      { trigger = "lambda", desc = "C++ lambda expression", template = "auto ${1:fn} = [${2|&,=,,| }](${3:int x}) {\n\t$0\n};" },
      { trigger = "vector", desc = "std::vector initialization", template = "std::vector<${1:int}> ${2:vec};$0" },
      { trigger = "umap", desc = "std::unordered_map", template = "std::unordered_map<${1:std::string}, ${2:int}> ${3:mp};$0" },
      { trigger = "map", desc = "std::map", template = "std::map<${1:int}, ${2:int}> ${3:mp};$0" },
      { trigger = "set", desc = "std::set", template = "std::set<${1:int}> ${2:st};$0" },
      { trigger = "pair", desc = "std::pair", template = "std::pair<${1:int}, ${2:int}> ${3:p};$0" },
      { trigger = "uptr", desc = "std::unique_ptr", template = "auto ${1:ptr} = std::make_unique<${2:Type}>(${3});$0" },
      { trigger = "sptr", desc = "std::shared_ptr", template = "auto ${1:ptr} = std::make_shared<${2:Type}>(${3});$0" },
      { trigger = "sort", desc = "std::sort container", template = "std::sort(${1:vec}.begin(), ${1:vec}.end());$0" },
      { trigger = "fastio", desc = "Fast C++ competitive I/O", template = "std::ios::sync_with_stdio(false);\nstd::cin.tie(nullptr);\n$0" },
      { trigger = "cp", desc = "C++ competitive programming template", template = "#include <bits/stdc++.h>\nusing namespace std;\n\nint main() {\n\tios::sync_with_stdio(false);\n\tcin.tie(nullptr);\n\t$0\n\treturn 0;\n}" },
      { trigger = "fn", desc = "C++ function definition", template = "${1:void} ${2:func_name}(${3:int arg}) {\n\t$0\n}" }
    }
  },

  -- ==========================================================================
  -- 10. SQL & DATABASE
  -- ==========================================================================
  {
    files = { "%.sql$" },
    snippets = {
      { trigger = "select", desc = "SQL SELECT query", template = "SELECT ${1:*}\nFROM ${2:table_name}\nWHERE ${3:condition};$0" },
      { trigger = "insert", desc = "SQL INSERT statement", template = "INSERT INTO ${1:table_name} (${2:columns})\nVALUES (${3:values});$0" },
      { trigger = "update", desc = "SQL UPDATE statement", template = "UPDATE ${1:table_name}\nSET ${2:column} = ${3:value}\nWHERE ${4:condition};$0" },
      { trigger = "delete", desc = "SQL DELETE statement", template = "DELETE FROM ${1:table_name}\nWHERE ${2:condition};$0" },
      { trigger = "create-table", desc = "SQL CREATE TABLE DDL", template = "CREATE TABLE ${1:table_name} (\n    id SERIAL PRIMARY KEY,\n    ${2:name} VARCHAR(255) NOT NULL,\n    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP\n);$0" },
      { trigger = "join", desc = "SQL INNER JOIN query", template = "SELECT ${1:t1.*, t2.*}\nFROM ${2:table1} t1\nINNER JOIN ${3:table2} t2 ON t1.${4:id} = t2.${5:t1_id}\nWHERE ${6:condition};$0" },
      { trigger = "index", desc = "SQL CREATE INDEX", template = "CREATE INDEX idx_${1:table}_${2:col} ON ${1:table}(${2:col});$0" }
    }
  },

  -- ==========================================================================
  -- 11. DEVOPS (DOCKER, KUBERNETES, GITHUB ACTIONS)
  -- ==========================================================================
  {
    files = { "Dockerfile", "%.dockerfile$", "docker%-compose%.ya?ml$", "%.ya?ml$" },
    snippets = {
      { trigger = "docker-node", desc = "Production Node.js Dockerfile", template = "FROM node:20-alpine AS builder\nWORKDIR /app\nCOPY package*.json ./\nRUN npm ci\nCOPY . .\nRUN npm run build\n\nFROM node:20-alpine AS runner\nWORKDIR /app\nENV NODE_ENV=production\nCOPY --from=builder /app ./ \nEXPOSE ${1:3000}\nCMD [\"npm\", \"start\"]\n" },
      { trigger = "docker-python", desc = "Production Python Dockerfile", template = "FROM python:3.12-slim\nWORKDIR /app\nENV PYTHONUNBUFFERED=1\nCOPY requirements.txt .\nRUN pip install --no-cache-dir -r requirements.txt\nCOPY . .\nEXPOSE ${1:8000}\nCMD [\"uvicorn\", \"main:app\", \"--host\", \"0.0.0.0\", \"--port\", \"${1:8000}\"]\n" },
      { trigger = "docker-go", desc = "Multi-Stage Go Dockerfile", template = "FROM golang:1.22-alpine AS builder\nWORKDIR /app\nCOPY go.mod go.sum ./\nRUN go mod download\nCOPY . .\nRUN CGO_ENABLED=0 GOOS=linux go build -o /server .\n\nFROM alpine:latest\nWORKDIR /\nCOPY --from=builder /server /server\nEXPOSE ${1:8080}\nCMD [\"/server\"]\n" },
      { trigger = "compose-web-db", desc = "Docker Compose (App + Postgres)", template = "version: '3.8'\n\nservices:\n  app:\n    build: .\n    ports:\n      - \"${1:3000}:${1:3000}\"\n    environment:\n      - DATABASE_URL=postgres://user:password@db:5432/app_db\n    depends_on:\n      - db\n\n  db:\n    image: postgres:16-alpine\n    restart: always\n    environment:\n      POSTGRES_USER: user\n      POSTGRES_PASSWORD: password\n      POSTGRES_DB: app_db\n    ports:\n      - \"5432:5432\"\n    volumes:\n      - pgdata:/var/lib/postgresql/data\n\nvolumes:\n  pgdata:\n" },
      { trigger = "k8s-dep", desc = "Kubernetes Deployment YAML", template = "apiVersion: apps/v1\nkind: Deployment\nmetadata:\n  name: ${1:app-name}\n  labels:\n    app: ${1:app-name}\nspec:\n  replicas: ${2:3}\n  selector:\n    matchLabels:\n      app: ${1:app-name}\n  template:\n    metadata:\n      labels:\n        app: ${1:app-name}\n    spec:\n      containers:\n      - name: ${1:app-name}\n        image: ${3:image:tag}\n        ports:\n        - containerPort: ${4:8080}\n" },
      { trigger = "k8s-svc", desc = "Kubernetes Service YAML", template = "apiVersion: v1\nkind: Service\nmetadata:\n  name: ${1:app-name}-svc\nspec:\n  selector:\n    app: ${1:app-name}\n  ports:\n  - protocol: TCP\n    port: ${2:80}\n    targetPort: ${3:8080}\n  type: ${4:ClusterIP}\n" },
      { trigger = "gha-ci", desc = "GitHub Actions CI Workflow", template = "name: CI\n\non:\n  push:\n    branches: [ main ]\n  pull_request:\n    branches: [ main ]\n\njobs:\n  test:\n    runs-on: ubuntu-latest\n    steps:\n    - uses: actions/checkout@v4\n    - name: Set up Environment\n      uses: actions/setup-node@v4\n      with:\n        node-version: 20\n    - run: npm ci\n    - run: npm test\n    - run: npm run build\n" }
    }
  }
}

-- Register All Snippets using native LSP Snippet parser with interactive tabstops

-- ==========================================================================
-- VS CODE EQUIVALENT CONTROL FLOW SNIPPETS
-- ==========================================================================
table.insert(SNIPPET_PACKS, {
  files = { "%.js$", "%.ts$", "%.jsx$", "%.tsx$", "%.mjs$", "%.cjs$" },
  snippets = {
    { trigger = "for", desc = "For Loop", template = "for (let ${1:i} = 0; ${1:i} < ${2:array}.length; ${1:i}++) {\n  const ${3:element} = ${2:array}[${1:i}];\n  $0\n}" },
    { trigger = "forin", desc = "For-In Loop", template = "for (const ${1:key} in ${2:object}) {\n  if (Object.hasOwnProperty.call(${2:object}, ${1:key})) {\n    const ${3:element} = ${2:object}[${1:key}];\n    $0\n  }\n}" },
    { trigger = "forof", desc = "For-Of Loop", template = "for (const ${1:iterator} of ${2:object}) {\n  $0\n}" },
    { trigger = "while", desc = "While Loop", template = "while (${1:condition}) {\n  $0\n}" },
    { trigger = "if", desc = "If Statement", template = "if (${1:condition}) {\n  $0\n}" },
    { trigger = "ifelse", desc = "If-Else Statement", template = "if (${1:condition}) {\n  $2\n} else {\n  $0\n}" },
    { trigger = "try", desc = "Try-Catch Statement", template = "try {\n  $1\n} catch (${2:error}) {\n  $0\n}" },
    { trigger = "switch", desc = "Switch Statement", template = "switch (${1:key}) {\n  case ${2:value}:\n    $0\n    break;\n  default:\n    break;\n}" }
  }
})

table.insert(SNIPPET_PACKS, {
  files = { "%.py$", "%.pyw$" },
  snippets = {
    { trigger = "for", desc = "For Loop", template = "for ${1:item} in ${2:iterable}:\n    $0" },
    { trigger = "while", desc = "While Loop", template = "while ${1:condition}:\n    $0" },
    { trigger = "if", desc = "If Statement", template = "if ${1:condition}:\n    $0" },
    { trigger = "ifelse", desc = "If-Else Statement", template = "if ${1:condition}:\n    $2\nelse:\n    $0" },
    { trigger = "try", desc = "Try-Except Statement", template = "try:\n    $1\nexcept ${2:Exception} as ${3:e}:\n    $0" },
    { trigger = "def", desc = "Function Definition", template = "def ${1:function_name}(${2:args}):\n    ${3:pass}\n    $0" },
    { trigger = "class", desc = "Class Definition", template = "class ${1:ClassName}:\n    def __init__(self, ${2:args}):\n        ${3:pass}\n        $0" }
  }
})

table.insert(SNIPPET_PACKS, {
  files = { "%.java$" },
  snippets = {
    { trigger = "for", desc = "For Loop", template = "for (int ${1:i} = 0; ${1:i} < ${2:array}.length; ${1:i}++) {\n    $0\n}" },
    { trigger = "while", desc = "While Loop", template = "while (${1:condition}) {\n    $0\n}" },
    { trigger = "if", desc = "If Statement", template = "if (${1:condition}) {\n    $0\n}" },
    { trigger = "ifelse", desc = "If-Else Statement", template = "if (${1:condition}) {\n    $2\n} else {\n    $0\n}" },
    { trigger = "switch", desc = "Switch Statement", template = "switch (${1:key}) {\n    case ${2:value}:\n        $0\n        break;\n    default:\n        break;\n}" },
    { trigger = "try", desc = "Try-Catch Statement", template = "try {\n    $1\n} catch (${2:Exception} e) {\n    $0\n}" }
  }
})

table.insert(SNIPPET_PACKS, {
  files = { "%.go$" },
  snippets = {
    { trigger = "for", desc = "For Loop", template = "for ${1:i} := 0; ${1:i} < ${2:count}; ${1:i}++ {\n\t$0\n}" },
    { trigger = "if", desc = "If Statement", template = "if ${1:condition} {\n\t$0\n}" },
    { trigger = "switch", desc = "Switch Statement", template = "switch ${1:var} {\ncase ${2:value}:\n\t$0\ndefault:\n}" }
  }
})

-- Remove redundant merged C/C++ control-flow pack (now cleanly split in 9A/9B)

table.insert(SNIPPET_PACKS, {
  files = { "%.rs$" },
  snippets = {
    { trigger = "for", desc = "For Loop", template = "for ${1:i} in ${2:0..10} {\n    $0\n}" },
    { trigger = "while", desc = "While Loop", template = "while ${1:condition} {\n    $0\n}" },
    { trigger = "if", desc = "If Statement", template = "if ${1:condition} {\n    $0\n}" },
    { trigger = "loop", desc = "Infinite Loop", template = "loop {\n    $0\n}" },
    { trigger = "match", desc = "Match Pattern", template = "match ${1:variable} {\n    ${2:pattern} => ${3:result},\n    _ => $0\n}" }
  }
})

-- ==========================================================================
-- FRIENDLY-SNIPPETS (VS CODE COMMUNITY SNIPPETS)
-- ==========================================================================

table.insert(SNIPPET_PACKS, {
  files = { "%.html$" },
  snippets = {
    { trigger = "!", desc = "HTML - Defines a template for a html5 document", template = "<!DOCTYPE html>\n<html lang=\"$1en\">\n<head>\n	<meta charset=\"UTF-8\">\n	<meta name=\"viewport\" content=\"width=${2:device-width}, initial-scale=${3:1.0}\">\n	<title>${5:Document}</title>\n</head>\n<body>\n	${6}\n</body>\n</html>" },
    { trigger = "doctype", desc = "HTML - Defines the document type", template = "<!DOCTYPE>\n$1" },
    { trigger = "a", desc = "HTML - Defines a hyperlink", template = "<a href=\"$1\">$2</a>$3" },
    { trigger = "abbr", desc = "HTML - Defines an abbreviation", template = "<abbr title=\"$1\">$2</abbr>$3" },
    { trigger = "address", desc = "HTML - Defines an address element", template = "<address>\n$1\n</address>" },
    { trigger = "area", desc = "HTML - Defines an area inside an image map", template = "<area shape=\"$1\" coords=\"$2\" href=\"$3\" alt=\"$4\">$5" },
    { trigger = "article", desc = "HTML - Defines an article", template = "<article>\n	$1\n</article>" },
    { trigger = "aside", desc = "HTML - Defines content aside from the page content", template = "<aside>\n	$1\n</aside>$2" },
    { trigger = "audio", desc = "HTML - Defines sounds content", template = "<audio controls>\n	$1\n</audio>" },
    { trigger = "b", desc = "HTML - Defines bold text", template = "<b>$1</b>$2" },
    { trigger = "base", desc = "HTML - Defines a base URL for all the links in a page", template = "<base href=\"$1\" target=\"$2\">$3" },
    { trigger = "bdi", desc = "HTML - Used to isolate text that is of unknown directionality", template = "<bdi>$1</bdi>$2" },
    { trigger = "bdo", desc = "HTML - Defines the direction of text display", template = "<bdo dir=\"$1\">\n$2\n</bdo>" },
    { trigger = "big", desc = "HTML - Used to make text bigger", template = "<big>$1</big>$2" },
    { trigger = "blockquote", desc = "HTML - Defines a long quotation", template = "<blockquote cite=\"$2\">\n	$1\n</blockquote>" },
    { trigger = "body", desc = "HTML - Defines the body element", template = "<body>\n	$0\n</body>" },
    { trigger = "br", desc = "HTML - Inserts a single line break", template = "<br>" },
    { trigger = "button", desc = "HTML - Defines a push button", template = "<button type=\"$1\">$2</button>$3" },
    { trigger = "canvas", desc = "HTML - Defines graphics", template = "<canvas id=\"$1\">$2</canvas>$3" },
    { trigger = "caption", desc = "HTML - Defines a table caption", template = "<caption>$1</caption>$2" },
    { trigger = "cite", desc = "HTML - Defines a citation", template = "<cite>$1</cite>$2" },
    { trigger = "code", desc = "HTML - Defines computer code text", template = "<code>$1</code>$2" },
    { trigger = "col", desc = "HTML - Defines attributes for table columns", template = "<col>$2" },
    { trigger = "colgroup", desc = "HTML - Defines group of table columns", template = "<colgroup>\n	$1\n</colgroup>" },
    { trigger = "command", desc = "HTML - Defines a command button [not supported]", template = "<command>$1</command>$2" },
    { trigger = "datalist", desc = "HTML - Defines a dropdown list", template = "<datalist>\n	$1\n</datalist>" },
    { trigger = "dd", desc = "HTML - Defines a definition description", template = "<dd>$1</dd>$2" },
    { trigger = "del", desc = "HTML - Defines deleted text", template = "<del>$1</del>$2" },
    { trigger = "details", desc = "HTML - Defines details of an element", template = "<details>\n	$1\n</details>" },
    { trigger = "dialog", desc = "HTML - Defines a dialog (conversation)", template = "<dialog>$1</dialog>$2" },
    { trigger = "dfn", desc = "HTML - Defines a definition term", template = "<dfn>$1</dfn>$2" },
    { trigger = "div", desc = "HTML - Defines a section in a document", template = "<div>\n	$1\n</div>" },
    { trigger = "dl", desc = "HTML - Defines a definition list", template = "<dl>\n	$1\n</dl>" },
    { trigger = "dt", desc = "HTML - Defines a definition term", template = "<dt>$1</dt>$2" },
    { trigger = "em", desc = "HTML - Defines emphasized text", template = "<em>$1</em>$2" },
    { trigger = "embed", desc = "HTML - Defines external interactive content ot plugin", template = "<embed src=\"$1\">$2" },
    { trigger = "fieldset", desc = "HTML - Defines a fieldset", template = "<fieldset>\n	$1\n</fieldset>" },
    { trigger = "figcaption", desc = "HTML - Defines a caption for a figure", template = "<figcaption>$1</figcaption>$2" },
    { trigger = "figure", desc = "HTML - Defines a group of media content, and their caption", template = "<figure>\n	$1\n</figure>" },
    { trigger = "footer", desc = "HTML - Defines a footer for a section or page", template = "<footer>\n	$1\n</footer>" },
    { trigger = "form", desc = "HTML - Defines a form", template = "<form>\n	$1\n</form>" },
    { trigger = "h1", desc = "HTML - Defines header 1", template = "<h1>$1</h1>$2" },
    { trigger = "h2", desc = "HTML - Defines header 2", template = "<h2>$1</h2>$2" },
    { trigger = "h3", desc = "HTML - Defines header 3", template = "<h3>$1</h3>$2" },
    { trigger = "h4", desc = "HTML - Defines header 4", template = "<h4>$1</h4>$2" },
    { trigger = "h5", desc = "HTML - Defines header 5", template = "<h5>$1</h5>$2" },
    { trigger = "h6", desc = "HTML - Defines header 6", template = "<h6>$1</h6>$2" },
    { trigger = "head", desc = "HTML - Defines information about the document", template = "<head>\n	$1\n</head>" },
    { trigger = "header", desc = "HTML - Defines a header for a section of page", template = "<header>\n	$1\n</header>" },
    { trigger = "hgroup", desc = "HTML - Defines information about a section in a document", template = "<hgroup>\n	$1\n</hgroup>" },
  }
})

table.insert(SNIPPET_PACKS, {
  files = { "%.css$" },
  snippets = {
    { trigger = "ai", desc = "initial value: stretch", template = "align-items: ${1|flex-start,flex-end,center,baseline,stretch,start,end,self-start,self-end|};" },
    { trigger = "aib", desc = "align-items: baseline", template = "align-items: baseline;" },
    { trigger = "aic", desc = "align-items: center", template = "align-items: center;" },
    { trigger = "aifs", desc = "align-items: flex-start", template = "align-items: flex-start;" },
    { trigger = "aife", desc = "align-items: flex-end", template = "align-items: flex-end;" },
    { trigger = "ais", desc = "align-items: stretch", template = "align-items: stretch;" },
    { trigger = "as", desc = "initial value: auto", template = "align-items: ${1|flex-start,flex-end,center,baseline,stretch,auto|};" },
    { trigger = "ani", desc = "animation: name duration timing-function delay direction count fill-mode play-state", template = "animation: ${1:name} ${2:1s} ${3|linear,ease-in-out,ease,ease-in,ease-out,step-start,step-end,steps,cubic-bezier|};" },
    { trigger = "anide", desc = "animation-delay", template = "animation-delay: ${0:1s};" },
    { trigger = "anidi", desc = "initial value: normal", template = "animation-direction: ${1|alternate,alternate-reverse,reverse,normal|};" },
    { trigger = "anidu", desc = "animation-duratuion", template = "animation-duration: ${0:1s};" },
    { trigger = "anifm", desc = "initial value: none", template = "animation-fill-mode: ${1|forwards,backwards,both,none|};" },
    { trigger = "aniic", desc = "initial value: 1", template = "animation-iteration-count: ${0:infinite};" },
    { trigger = "anin", desc = "animation-name", template = "animation-name: ${0:name};" },
    { trigger = "anips", desc = "initial value: running", template = "animation-play-state: ${1|paused,running|};" },
    { trigger = "anitf", desc = "initial value: ease", template = "animation-timing-function: ${1|linear,ease,ease-in-out,ease-in,ease-out,step-start,step-end,steps,cubic-bezier|};" },
    { trigger = "bg", desc = "background: image position/size repeat attachment box box", template = "background: ${0:#fff};" },
    { trigger = "bga", desc = "initial value: scroll", template = "background-attachment: ${1|fixed,scroll,local|};" },
    { trigger = "bgc", desc = "background-color", template = "background-color: ${0:#fff};" },
    { trigger = "bgcl", desc = "initial value: border-box", template = "background-clip: ${1|border-box,padding-box,content-box,text|};" },
    { trigger = "bgi", desc = "background-image", template = "background-image: url('${0:background.jpg}');" },
    { trigger = "bgo", desc = "initial value: padding-box", template = "background-origin: ${1|border-box,padding-box,content-box|};" },
    { trigger = "bgp", desc = "background-position", template = "background-position: ${1:left} ${2:top};" },
    { trigger = "bgr", desc = "initial value: repeat", template = "background-repeat: ${1|no-repeat,repeat-x,repeat-y,repeat,space,round|};" },
    { trigger = "bgrr", desc = "background-repeat: repeat", template = "background-repeat: repeat;" },
    { trigger = "bgrx", desc = "background-repeat: repeat-x", template = "background-repeat: repeat-x;" },
    { trigger = "bgry", desc = "background-repeat: repeat-y", template = "background-repeat: repeat-y;" },
    { trigger = "bgrn", desc = "background-repeat: no-repeat", template = "background-repeat: no-repeat;" },
    { trigger = "bgs", desc = "background-size", template = "background-size: ${0:cover};" },
    { trigger = "bor", desc = "border", template = "border: ${1:1px} ${2|solid,dashed,dotted,double,groove,ridge,inset,outset,none,hidden|} ${0:#000};" },
    { trigger = "born", desc = "border: none", template = "border: none;" },
    { trigger = "borc", desc = "border-color", template = "border-color: ${0:#000};" },
    { trigger = "bors", desc = "border-style", template = "border-style: ${1|solid,dashed,dotted,double,groove,ridge,inset,outset,none,hidden|};" },
    { trigger = "borw", desc = "border-width", template = "border-width: ${0:1px};" },
    { trigger = "borb", desc = "border-bottom", template = "border-bottom: ${1:1px} ${2|solid,dashed,dotted,double,groove,ridge,inset,outset,none,hidden|} ${0:#000};" },
    { trigger = "borl", desc = "border-left", template = "border-left: ${1:1px} ${2|solid,dashed,dotted,double,groove,ridge,inset,outset,none,hidden|} ${0:#000};" },
    { trigger = "borr", desc = "border-right", template = "border-right: ${1:1px} ${2|solid,dashed,dotted,double,groove,ridge,inset,outset,none,hidden|} ${0:#000};" },
    { trigger = "bort", desc = "border-top", template = "border-top: ${1:1px} ${2|solid,dashed,dotted,double,groove,ridge,inset,outset,none,hidden|} ${0:#000};" },
    { trigger = "br", desc = "border-radius", template = "border-radius: ${0:2px};" },
    { trigger = "bot", desc = "bottom", template = "bottom: ${0:0};" },
    { trigger = "bos", desc = "box-shadow: x-offset y-offset blur spread color", template = "box-shadow: ${1:1px} ${2:1px} ${3:1px} ${4:1px} ${0:rgba(0, 0, 0, .5)};" },
    { trigger = "boz", desc = "initial value: content-box", template = "box-sizing: ${1|border-box,content-box|};" },
    { trigger = "clr", desc = "clear", template = "clear: ${1|both,left,right,none|};" },
    { trigger = "col", desc = "color", template = "color: ${0:#000};" },
    { trigger = "con", desc = "content", template = "content: '$0';" },
    { trigger = "cur", desc = "initial value: auto", template = "cursor: ${1|auto,default,alias,cell,copy,crosshair,context-menu,help,grab,grabbing,move,none,no-drop,not-allowed,pointer,progress,e-resize,all-scroll,text,wait,vertical-text,zoom-in,zoom-out|};" },
    { trigger = "curp", desc = "cursor: pointer", template = "cursor: pointer;" },
    { trigger = "curd", desc = "cursor: default", template = "cursor: default;" },
    { trigger = "dis", desc = "display", template = "display: ${1|none,block,inline,inline-block,flex,inline-flex,list-item,table,inline-table,table-caption,table-cell,table-row,table-row-group,table-column|};" },
    { trigger = "disb", desc = "display: block", template = "display: block;" },
  }
})

table.insert(SNIPPET_PACKS, {
  files = { "%.go$" },
  snippets = {
    { trigger = "im", desc = "Snippet for import statement", template = "import \"${1:package}\"" },
    { trigger = "ims", desc = "Snippet for a import block", template = "import (\n	\"${1:package}\"\n)" },
    { trigger = "co", desc = "Snippet for a constant", template = "const ${1:name} = ${2:value}" },
    { trigger = "cos", desc = "Snippet for a constant block", template = "const (\n	${1:name} = ${2:value}\n)" },
    { trigger = "tyf", desc = "Snippet for a type function declaration", template = "type ${1:name} func($3) $4" },
    { trigger = "tyi", desc = "Snippet for a type interface", template = "type ${1:name} interface {\n	$0\n}" },
    { trigger = "tys", desc = "Snippet for a struct declaration", template = "type ${1:name} struct {\n	$0\n}" },
    { trigger = "pkgm", desc = "Snippet for main package & function", template = "package main\n\nfunc main() {\n	$0\n}" },
    { trigger = "func", desc = "Snippet for function declaration", template = "func $1($2) $3 {\n	$0\n}" },
    { trigger = "var", desc = "Snippet for a variable", template = "var ${1:name} ${2:type}" },
    { trigger = "vars", desc = "Snippet for a variable", template = "var (\n	${1:name} ${2:type} = ${3:value}\n)" },
    { trigger = "switch", desc = "Snippet for switch statement", template = "switch ${1:expression} {\ncase ${2:condition}:\n	$0\n}" },
    { trigger = "sel", desc = "Snippet for select statement", template = "select {\ncase ${1:condition}:\n	$0\n}" },
    { trigger = "cs", desc = "Snippet for case clause", template = "case ${1:condition}:$0" },
    { trigger = "for", desc = "Snippet for a pure for loop", template = "for ${1}{\n	$0\n}" },
    { trigger = "fori", desc = "Snippet for a for loop", template = "for ${1:i} := ${2:0}; $1 < ${3:count}; $1${4:++} {\n	$0\n}" },
    { trigger = "forr", desc = "Snippet for a for range loop", template = "for ${1:_, }${2:v} := range ${3:v} {\n	$0\n}" },
    { trigger = "ch", desc = "Snippet for a channel", template = "chan ${1:type}" },
    { trigger = "map", desc = "Snippet for a map", template = "map[${1:type}]${2:type}" },
    { trigger = "in", desc = "Snippet for empty interface", template = "interface{}" },
    { trigger = "if", desc = "Snippet for if statement", template = "if ${1:condition} {\n	$0\n}" },
    { trigger = "el", desc = "Snippet for else branch", template = "else {\n	$0\n}" },
    { trigger = "ife", desc = "Snippet for if else", template = "if ${1:condition} {\n	$2\n} else {\n	$0\n}" },
    { trigger = "ir", desc = "Snippet for if err != nil", template = "if err != nil {\n	return ${1:nil}, ${2:err}\n}" },
    { trigger = "fp", desc = "Snippet for fmt.Println()", template = "fmt.Println(\"$1\")" },
    { trigger = "ff", desc = "Snippet for fmt.Printf()", template = "fmt.Printf(\"$1\", ${2:var})" },
    { trigger = "lp", desc = "Snippet for log.Println()", template = "log.Println(\"$1\")" },
    { trigger = "lf", desc = "Snippet for log.Printf()", template = "log.Printf(\"$1\", ${2:var})" },
    { trigger = "lv", desc = "Snippet for log.Printf() with variable content", template = "log.Printf(\"${1:var}: %#+v\\\\n\", ${1:var})" },
    { trigger = "tl", desc = "Snippet for t.Log()", template = "t.Log(\"$1\")" },
    { trigger = "tlf", desc = "Snippet for t.Logf()", template = "t.Logf(\"$1\", ${2:var})" },
    { trigger = "tlv", desc = "Snippet for t.Logf() with variable content", template = "t.Logf(\"${1:var}: %#+v\\\\n\", ${1:var})" },
    { trigger = "make", desc = "Snippet for make statement", template = "make(${1:type}, ${2:0})" },
    { trigger = "new", desc = "Snippet for new statement", template = "new(${1:type})" },
    { trigger = "pn", desc = "Snippet for panic", template = "panic(\"$0\")" },
    { trigger = "wr", desc = "Snippet for http Response", template = "${1:w} http.ResponseWriter, ${2:r} *http.Request" },
    { trigger = "hf", desc = "Snippet for http.HandleFunc()", template = "${1:http}.HandleFunc(\"${2:/}\", ${3:handler})" },
    { trigger = "hand", desc = "Snippet for http handler declaration", template = "func $1(${2:w} http.ResponseWriter, ${3:r} *http.Request) {\n	$0\n}" },
    { trigger = "rd", desc = "Snippet for http.Redirect()", template = "http.Redirect(${1:w}, ${2:r}, \"${3:/}\", ${4:http.StatusFound})" },
    { trigger = "herr", desc = "Snippet for http.Error()", template = "http.Error(${1:w}, ${2:err}.Error(), ${3:http.StatusInternalServerError})" },
    { trigger = "las", desc = "Snippet for http.ListenAndServe", template = "http.ListenAndServe(\"${1::8080}\", ${2:nil})" },
    { trigger = "sv", desc = "Snippet for http.Serve", template = "http.Serve(\"${1::8080}\", ${2:nil})" },
    { trigger = "go", desc = "Snippet for anonymous goroutine declaration", template = "go func($1) {\n	$0\n}($2)" },
    { trigger = "gf", desc = "Snippet for goroutine declaration", template = "go ${1:func}($0)" },
    { trigger = "df", desc = "Snippet for defer statement", template = "defer ${1:func}($0)" },
    { trigger = "tf", desc = "Snippet for Test function", template = "func Test$1(t *testing.T) {\n	$0\n}" },
    { trigger = "tm", desc = "Snippet for TestMain function", template = "func TestMain(m *testing.M) {\n	$1\n\n	os.Exit(m.Run())\n}" },
    { trigger = "bf", desc = "Snippet for Benchmark function", template = "func Benchmark$1(b *testing.B) {\n	for ${2:i} := 0; ${2:i} < b.N; ${2:i}++ {\n		$0\n	}\n}" },
    { trigger = "ef", desc = "Snippet for Example function", template = "func Example$1() {\n	$2\n	//Output:\n	$3\n}" },
    { trigger = "tdt", desc = "Snippet for table driven test", template = "func Test$1(t *testing.T) {\n	testCases := []struct {\n		desc	string\n		$2\n	}{\n		{\n			desc: \"$3\",\n			$4\n		},\n	}\n	for _, tC := range testCases {\n		t.Run(tC.desc, func(t *testing.T) {\n			$0\n		})\n	}\n}" },
  }
})

-- Register All Snippets with STRICT per-(extension, trigger) deduplication
-- so duplicate triggers can never clutter the same language dropdown!
if snippets and snippets.add then
  local seen_ext_trigger = {}
  for _, pack in ipairs(SNIPPET_PACKS) do
    local files_list = pack.files or {}
    for _, snip in ipairs(pack.snippets) do
      local kept_files = {}
      for _, pat in ipairs(files_list) do
        local key = tostring(pat) .. "::" .. tostring(snip.trigger)
        if not seen_ext_trigger[key] then
          seen_ext_trigger[key] = true
          kept_files[#kept_files + 1] = pat
        end
      end
      if #kept_files > 0 then
        snippets.add {
          trigger = snip.trigger,
          format = "lsp",
          files = kept_files,
          info = "Snippet",
          desc = snip.desc .. "\n\nTemplate Preview:\n" .. snip.template,
          template = snip.template
        }
      end
    end
  end
end

-- Lazy-load official MIT-licensed VS Code snippet packs (friendly-snippets + golang/vscode-go)
if config.plugins.lsp_snippets ~= false then
  local ok_ls, ls_mod = pcall(require, "plugins.lsp_snippets")
  if ok_ls and ls_mod and ls_mod.add_paths then
    ls_mod.add_paths({ "snippets_official" })
  end
end

-- ============================================================================
-- TAILWIND CSS COMPREHENSIVE COLOR & UTILITY INTELLISENSE
-- ============================================================================
local TAILWIND_COLORS = {
  slate   = { [50]=_COLOR_CACHE[215], [100]=_COLOR_CACHE[41], [200]=_COLOR_CACHE[132], [300]=_COLOR_CACHE[212], [400]=_COLOR_CACHE[123], [500]=_COLOR_CACHE[89], [600]=_COLOR_CACHE[94], [700]=_COLOR_CACHE[114], [800]=_COLOR_CACHE[83], [900]=_COLOR_CACHE[185], [950]=_COLOR_CACHE[18] },
  gray    = { [50]=_COLOR_CACHE[208], [100]=_COLOR_CACHE[211], [200]=_COLOR_CACHE[178], [300]=_COLOR_CACHE[34], [400]=_COLOR_CACHE[9], [500]=_COLOR_CACHE[48], [600]=_COLOR_CACHE[96], [700]=_COLOR_CACHE[198], [800]=_COLOR_CACHE[29], [900]=_COLOR_CACHE[161], [950]=_COLOR_CACHE[98] },
  zinc    = { [50]=_COLOR_CACHE[92], [100]=_COLOR_CACHE[88], [200]=_COLOR_CACHE[199], [300]=_COLOR_CACHE[213], [400]=_COLOR_CACHE[193], [500]=_COLOR_CACHE[130], [600]=_COLOR_CACHE[5], [700]=_COLOR_CACHE[75], [800]=_COLOR_CACHE[39], [900]=_COLOR_CACHE[10], [950]=_COLOR_CACHE[165] },
  red     = { [50]=_COLOR_CACHE[168], [100]=_COLOR_CACHE[145], [200]=_COLOR_CACHE[203], [300]=_COLOR_CACHE[142], [400]=_COLOR_CACHE[160], [500]=_COLOR_CACHE[129], [600]=_COLOR_CACHE[166], [700]=_COLOR_CACHE[187], [800]=_COLOR_CACHE[81], [900]=_COLOR_CACHE[27], [950]=_COLOR_CACHE[214] },
  orange  = { [50]=_COLOR_CACHE[210], [100]=_COLOR_CACHE[186], [200]=_COLOR_CACHE[19], [300]=_COLOR_CACHE[115], [400]=_COLOR_CACHE[93], [500]=_COLOR_CACHE[189], [600]=_COLOR_CACHE[162], [700]=_COLOR_CACHE[108], [800]=_COLOR_CACHE[175], [900]=_COLOR_CACHE[119], [950]=_COLOR_CACHE[172] },
  amber   = { [50]=_COLOR_CACHE[197], [100]=_COLOR_CACHE[35], [200]=_COLOR_CACHE[143], [300]=_COLOR_CACHE[177], [400]=_COLOR_CACHE[28], [500]=_COLOR_CACHE[191], [600]=_COLOR_CACHE[36], [700]=_COLOR_CACHE[149], [800]=_COLOR_CACHE[141], [900]=_COLOR_CACHE[207], [950]=_COLOR_CACHE[131] },
  yellow  = { [50]=_COLOR_CACHE[106], [100]=_COLOR_CACHE[26], [200]=_COLOR_CACHE[52], [300]=_COLOR_CACHE[71], [400]=_COLOR_CACHE[154], [500]=_COLOR_CACHE[74], [600]=_COLOR_CACHE[110], [700]=_COLOR_CACHE[148], [800]=_COLOR_CACHE[150], [900]=_COLOR_CACHE[200], [950]=_COLOR_CACHE[171] },
  lime    = { [50]=_COLOR_CACHE[153], [100]=_COLOR_CACHE[133], [200]=_COLOR_CACHE[120], [300]=_COLOR_CACHE[169], [400]=_COLOR_CACHE[111], [500]=_COLOR_CACHE[82], [600]=_COLOR_CACHE[99], [700]=_COLOR_CACHE[167], [800]=_COLOR_CACHE[56], [900]=_COLOR_CACHE[126], [950]=_COLOR_CACHE[118] },
  green   = { [50]=_COLOR_CACHE[122], [100]=_COLOR_CACHE[53], [200]=_COLOR_CACHE[63], [300]=_COLOR_CACHE[219], [400]=_COLOR_CACHE[20], [500]=_COLOR_CACHE[51], [600]=_COLOR_CACHE[196], [700]=_COLOR_CACHE[38], [800]=_COLOR_CACHE[209], [900]=_COLOR_CACHE[15], [950]=_COLOR_CACHE[84] },
  emerald = { [50]=_COLOR_CACHE[42], [100]=_COLOR_CACHE[44], [200]=_COLOR_CACHE[31], [300]=_COLOR_CACHE[103], [400]=_COLOR_CACHE[57], [500]=_COLOR_CACHE[156], [600]=_COLOR_CACHE[113], [700]=_COLOR_CACHE[138], [800]=_COLOR_CACHE[91], [900]=_COLOR_CACHE[46], [950]=_COLOR_CACHE[16] },
  teal    = { [50]=_COLOR_CACHE[157], [100]=_COLOR_CACHE[21], [200]=_COLOR_CACHE[147], [300]=_COLOR_CACHE[97], [400]=_COLOR_CACHE[78], [500]=_COLOR_CACHE[112], [600]=_COLOR_CACHE[204], [700]=_COLOR_CACHE[54], [800]=_COLOR_CACHE[158], [900]=_COLOR_CACHE[107], [950]=_COLOR_CACHE[124] },
  cyan    = { [50]=_COLOR_CACHE[201], [100]=_COLOR_CACHE[170], [200]=_COLOR_CACHE[179], [300]=_COLOR_CACHE[0], [400]=_COLOR_CACHE[202], [500]=_COLOR_CACHE[50], [600]=_COLOR_CACHE[159], [700]=_COLOR_CACHE[144], [800]=_COLOR_CACHE[125], [900]=_COLOR_CACHE[127], [950]=_COLOR_CACHE[6] },
  sky     = { [50]=_COLOR_CACHE[45], [100]=_COLOR_CACHE[134], [200]=_COLOR_CACHE[60], [300]=_COLOR_CACHE[24], [400]=_COLOR_CACHE[85], [500]=_COLOR_CACHE[65], [600]=_COLOR_CACHE[188], [700]=_COLOR_CACHE[116], [800]=_COLOR_CACHE[216], [900]=_COLOR_CACHE[22], [950]=_COLOR_CACHE[77] },
  blue    = { [50]=_COLOR_CACHE[33], [100]=_COLOR_CACHE[135], [200]=_COLOR_CACHE[184], [300]=_COLOR_CACHE[151], [400]=_COLOR_CACHE[95], [500]=_COLOR_CACHE[61], [600]=_COLOR_CACHE[194], [700]=_COLOR_CACHE[40], [800]=_COLOR_CACHE[140], [900]=_COLOR_CACHE[117], [950]=_COLOR_CACHE[49] },
  indigo  = { [50]=_COLOR_CACHE[2], [100]=_COLOR_CACHE[69], [200]=_COLOR_CACHE[105], [300]=_COLOR_CACHE[62], [400]=_COLOR_CACHE[11], [500]=_COLOR_CACHE[128], [600]=_COLOR_CACHE[90], [700]=_COLOR_CACHE[76], [800]=_COLOR_CACHE[23], [900]=_COLOR_CACHE[67], [950]=_COLOR_CACHE[206] },
  violet  = { [50]=_COLOR_CACHE[66], [100]=_COLOR_CACHE[136], [200]=_COLOR_CACHE[173], [300]=_COLOR_CACHE[17], [400]=_COLOR_CACHE[155], [500]=_COLOR_CACHE[4], [600]=_COLOR_CACHE[43], [700]=_COLOR_CACHE[101], [800]=_COLOR_CACHE[79], [900]=_COLOR_CACHE[12], [950]=_COLOR_CACHE[14] },
  purple  = { [50]=_COLOR_CACHE[139], [100]=_COLOR_CACHE[180], [200]=_COLOR_CACHE[109], [300]=_COLOR_CACHE[87], [400]=_COLOR_CACHE[190], [500]=_COLOR_CACHE[47], [600]=_COLOR_CACHE[195], [700]=_COLOR_CACHE[181], [800]=_COLOR_CACHE[205], [900]=_COLOR_CACHE[182], [950]=_COLOR_CACHE[1] },
  fuchsia = { [50]=_COLOR_CACHE[8], [100]=_COLOR_CACHE[80], [200]=_COLOR_CACHE[176], [300]=_COLOR_CACHE[37], [400]=_COLOR_CACHE[68], [500]=_COLOR_CACHE[152], [600]=_COLOR_CACHE[218], [700]=_COLOR_CACHE[183], [800]=_COLOR_CACHE[174], [900]=_COLOR_CACHE[55], [950]=_COLOR_CACHE[13] },
  pink    = { [50]=_COLOR_CACHE[7], [100]=_COLOR_CACHE[192], [200]=_COLOR_CACHE[64], [300]=_COLOR_CACHE[73], [400]=_COLOR_CACHE[100], [500]=_COLOR_CACHE[164], [600]=_COLOR_CACHE[163], [700]=_COLOR_CACHE[137], [800]=_COLOR_CACHE[58], [900]=_COLOR_CACHE[104], [950]=_COLOR_CACHE[121] },
  rose    = { [50]=_COLOR_CACHE[146], [100]=_COLOR_CACHE[86], [200]=_COLOR_CACHE[102], [300]=_COLOR_CACHE[72], [400]=_COLOR_CACHE[32], [500]=_COLOR_CACHE[217], [600]=_COLOR_CACHE[59], [700]=_COLOR_CACHE[25], [800]=_COLOR_CACHE[30], [900]=_COLOR_CACHE[70], [950]=_COLOR_CACHE[3] }
}

local web_files = { "%.html$", "%.htm$", "%.jsx$", "%.tsx$", "%.vue$", "%.svelte$", "%.css$", "%.js$", "%.ts$" }
local tailwind_items = {}

for name, shades in pairs(TAILWIND_COLORS) do
  for shade, rgb in pairs(shades) do
    local hex = string.format("#%02x%02x%02x", rgb[1], rgb[2], rgb[3])
    
    local bg_key = string.format("bg-%s-%d", name, shade)
    tailwind_items[bg_key] = {
      info = "Tailwind",
      desc = string.format("Background color: %s (%s)\nRGB: rgb(%d, %d, %d)", bg_key, hex, rgb[1], rgb[2], rgb[3]),
      color = rgb
    }
    
    local text_key = string.format("text-%s-%d", name, shade)
    tailwind_items[text_key] = {
      info = "Tailwind",
      desc = string.format("Text color: %s (%s)\nRGB: rgb(%d, %d, %d)", text_key, hex, rgb[1], rgb[2], rgb[3]),
      color = rgb
    }

    local border_key = string.format("border-%s-%d", name, shade)
    tailwind_items[border_key] = {
      info = "Tailwind",
      desc = string.format("Border color: %s (%s)\nRGB: rgb(%d, %d, %d)", border_key, hex, rgb[1], rgb[2], rgb[3]),
      color = rgb
    }
  end
end

-- Layout & Display Utilities
local TAILWIND_LAYOUT = {
  ["flex"]            = "display: flex;",
  ["inline-flex"]     = "display: inline-flex;",
  ["grid"]            = "display: grid;",
  ["inline-grid"]     = "display: inline-grid;",
  ["block"]           = "display: block;",
  ["inline-block"]    = "display: inline-block;",
  ["hidden"]          = "display: none;",
  ["flex-col"]        = "flex-direction: column;",
  ["flex-row"]        = "flex-direction: row;",
  ["flex-wrap"]       = "flex-wrap: wrap;",
  ["flex-1"]          = "flex: 1 1 0%;",
  ["items-center"]    = "align-items: center;",
  ["items-start"]     = "align-items: flex-start;",
  ["items-end"]       = "align-items: flex-end;",
  ["justify-center"]  = "justify-content: center;",
  ["justify-between"] = "justify-content: space-between;",
  ["justify-start"]   = "justify-content: flex-start;",
  ["justify-end"]     = "justify-content: flex-end;",
  ["relative"]        = "position: relative;",
  ["absolute"]        = "position: absolute;",
  ["fixed"]           = "position: fixed;",
  ["sticky"]          = "position: sticky;",
  ["w-full"]          = "width: 100%;",
  ["w-screen"]        = "width: 100vw;",
  ["h-full"]          = "height: 100%;",
  ["h-screen"]        = "height: 100vh;",
  ["min-h-screen"]    = "min-height: 100vh;",
  ["rounded"]         = "border-radius: 0.25rem;",
  ["rounded-md"]      = "border-radius: 0.375rem;",
  ["rounded-lg"]      = "border-radius: 0.5rem;",
  ["rounded-xl"]      = "border-radius: 0.75rem;",
  ["rounded-2xl"]     = "border-radius: 1rem;",
  ["rounded-full"]    = "border-radius: 9999px;",
  ["shadow-sm"]       = "box-shadow: 0 1px 2px 0 rgb(0 0 0 / 0.05);",
  ["shadow"]          = "box-shadow: 0 1px 3px 0 rgb(0 0 0 / 0.1);",
  ["shadow-md"]       = "box-shadow: 0 4px 6px -1px rgb(0 0 0 / 0.1);",
  ["shadow-lg"]       = "box-shadow: 0 10px 15px -3px rgb(0 0 0 / 0.1);",
  ["shadow-xl"]       = "box-shadow: 0 20px 25px -5px rgb(0 0 0 / 0.1);",
  ["cursor-pointer"]  = "cursor: pointer;",
  ["overflow-hidden"] = "overflow: hidden;",
  ["overflow-auto"]   = "overflow: auto;",
  ["transition-all"]  = "transition-property: all; transition-timing-function: cubic-bezier(0.4, 0, 0.2, 1); transition-duration: 150ms;"
}

for class_name, css_val in pairs(TAILWIND_LAYOUT) do
  tailwind_items[class_name] = {
    info = "Tailwind",
    desc = string.format("Tailwind CSS Utility:\n%s {\n  %s\n}", class_name, css_val)
  }
end

-- Spacing scale (p-*, m-*, gap-*)
local SPACING = { [0]="0px", [1]="0.25rem", [2]="0.5rem", [3]="0.75rem", [4]="1rem", [5]="1.25rem", [6]="1.5rem", [8]="2rem", [10]="2.5rem", [12]="3rem", [16]="4rem", [20]="5rem", [24]="6rem" }
for k, v in pairs(SPACING) do
  local p_key = "p-" .. tostring(k)
  tailwind_items[p_key] = { info = "Tailwind", desc = string.format("Padding: %s (%s)", p_key, v) }
  local px_key = "px-" .. tostring(k)
  tailwind_items[px_key] = { info = "Tailwind", desc = string.format("Horizontal Padding: %s (%s)", px_key, v) }
  local py_key = "py-" .. tostring(k)
  tailwind_items[py_key] = { info = "Tailwind", desc = string.format("Vertical Padding: %s (%s)", py_key, v) }
  local m_key = "m-" .. tostring(k)
  tailwind_items[m_key] = { info = "Tailwind", desc = string.format("Margin: %s (%s)", m_key, v) }
  local gap_key = "gap-" .. tostring(k)
  tailwind_items[gap_key] = { info = "Tailwind", desc = string.format("Grid/Flex Gap: %s (%s)", gap_key, v) }
end

if autocomplete and autocomplete.add then
  autocomplete.add {
    name = "tailwind-intellisense",
    files = web_files,
    items = tailwind_items
  }
end

return {
  packs = SNIPPET_PACKS
}
