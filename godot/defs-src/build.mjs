// Validate the data-definition modules and write godot/data/defs/*.json.
//
// Usage: node godot/defs-src/build.mjs [--src <dir>] [--check]
//   --src <dir>  folder holding items.mjs, skills.mjs, needs.mjs, tuning.mjs
//                (defaults to the folder containing this script)
//   --check      validate only, do not write any JSON
import { existsSync, mkdirSync, writeFileSync } from 'node:fs'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { resolve } from 'node:path'

const here = fileURLToPath(new URL('.', import.meta.url))

function parseArgs(argv) {
  const out = { src: here, check: false }
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i]
    if (a === '--check') out.check = true
    else if (a === '--src') {
      const v = argv[++i]
      if (!v) { console.error('--src needs a directory'); process.exit(1) }
      out.src = resolve(v)
    } else if (a.startsWith('--src=')) out.src = resolve(a.slice(6))
    else { console.error(`unknown argument: ${a}`); process.exit(1) }
  }
  return out
}

const args = parseArgs(process.argv.slice(2))
const load = (f) => import(pathToFileURL(resolve(args.src, f)).href)

const { ITEMS } = await load('items.mjs')
const { SKILLS, SKILL_MAX } = await load('skills.mjs')
const { NEEDS, TEMPERAMENT } = await load('needs.mjs')
const { TUNING } = await load('tuning.mjs')
// assets are optional so older fixture folders keep working.
const { ASSETS = {} } = existsSync(resolve(args.src, 'assets.mjs'))
  ? await load('assets.mjs')
  : {}
// citizens are optional too, so fixtures without a cast still build.
const { PEOPLES = {}, CITIZENS = {} } = existsSync(resolve(args.src, 'citizens.mjs'))
  ? await load('citizens.mjs')
  : {}
// recipes are optional as well; fixtures predate workshops.
const { RECIPES = {}, WORKSHOPS = {} } = existsSync(resolve(args.src, 'recipes.mjs'))
  ? await load('recipes.mjs')
  : {}
// designs are optional too; fixtures predate construction.
const hasDesigns = existsSync(resolve(args.src, 'designs.mjs'))
const { DESIGNS = {}, DESIGN_ALIASES = {} } = hasDesigns
  ? await load('designs.mjs')
  : {}
// concepts are optional; fixtures predate knowledge (M6).
const hasConcepts = existsSync(resolve(args.src, 'concepts.mjs'))
const { CONCEPTS = {}, FINDING_NAMES = {} } = hasConcepts
  ? await load('concepts.mjs')
  : {}
// version describes the output format, so it always comes from this folder.
const { DEFS_VERSION } = await import(new URL('./version.mjs', import.meta.url).href)

const ITEM_CATEGORIES = ['material', 'food', 'seed', 'tool', 'fluid']
const FAMILIES = ['labor', 'craft', 'care', 'mind', 'war']
const ASSET_CATEGORIES = ['prop', 'creature', 'citizen', 'building', 'nature']
const ID_RE = /^[a-z][a-z0-9_]*$/

const errs = []
const need = (ok, msg) => { if (!ok) errs.push(msg) }
const isStr = (v) => typeof v === 'string' && v.length > 0
const isNum = (v) => typeof v === 'number' && Number.isFinite(v)
const isInt = (v) => Number.isInteger(v)

// --- skills -------------------------------------------------------------------
for (const [id, s] of Object.entries(SKILLS)) {
  const w = `skill ${id}`
  need(ID_RE.test(id), `${w}: bad id`)
  need(s && isStr(s.name), `${w}: name`)
  need(s && FAMILIES.includes(s.family), `${w}: family ${s && s.family}`)
}

// --- items --------------------------------------------------------------------
for (const [id, it] of Object.entries(ITEMS)) {
  const w = `item ${id}`
  need(ID_RE.test(id), `${w}: bad id`)
  if (!it) { need(false, `${w}: definition`); continue }
  need(isStr(it.name), `${w}: name`)
  need(ITEM_CATEGORIES.includes(it.category), `${w}: category ${it.category}`)
  need(isInt(it.stack) && it.stack >= 1, `${w}: stack must be int >= 1`)
  need(isNum(it.bulk) && it.bulk > 0, `${w}: bulk must be > 0`)
  need(isNum(it.weight) && it.weight >= 0, `${w}: weight must be >= 0`)
  need(isNum(it.spoil_days) && it.spoil_days >= 0, `${w}: spoil_days must be >= 0`)
  need(Array.isArray(it.tags), `${w}: tags must be an array`)

  if (it.category === 'food') need(isNum(it.nutrition) && it.nutrition > 0, `${w}: food needs nutrition > 0`)

  if (it.category === 'tool') {
    const t = it.tool
    need(t && typeof t === 'object', `${w}: tool needs a tool block`)
    if (t && typeof t === 'object') {
      need(isStr(t.kind), `${w}: tool.kind`)
      need(isNum(t.power) && t.power > 0, `${w}: tool.power must be > 0`)
      need(isInt(t.durability) && t.durability > 0, `${w}: tool.durability must be int > 0`)
      need(SKILLS[t.skill], `${w}: tool.skill ${t.skill}`)
    }
  } else {
    need(!('tool' in it), `${w}: non-tool item must not have tool`)
  }
}

// --- needs --------------------------------------------------------------------
for (const [id, n] of Object.entries(NEEDS)) {
  const w = `need ${id}`
  need(ID_RE.test(id), `${w}: bad id`)
  if (!n) { need(false, `${w}: definition`); continue }
  need(isStr(n.name), `${w}: name`)
  need(isNum(n.decay_per_day) && n.decay_per_day >= 0, `${w}: decay_per_day must be >= 0`)
  need(isNum(n.critical) && n.critical >= 0 && n.critical <= 100, `${w}: critical must be 0..100`)
}
need(Array.isArray(TEMPERAMENT), 'temperament must be an array')
for (const t of TEMPERAMENT || []) need(isStr(t), `temperament entry ${t}`)

// --- peoples and citizens -----------------------------------------------------
for (const [id, p] of Object.entries(PEOPLES)) {
  const w = `people ${id}`
  need(ID_RE.test(id), `${w}: bad id`)
  if (!p) { need(false, `${w}: definition`); continue }
  need(isStr(p.model), `${w}: model`)
  need(isNum(p.speed) && p.speed > 0, `${w}: speed must be > 0`)
  // Citizen models are being authored in parallel, so a missing one is a warning.
  if (Object.keys(ASSETS).length > 0 && !ASSETS[p.model]) {
    console.warn(`warning: people ${id}: model ${p.model} is not an asset yet`)
  }
}

const TEMPERAMENT_AXES = Array.isArray(TEMPERAMENT) ? [...TEMPERAMENT].sort() : []
for (const [id, c] of Object.entries(CITIZENS)) {
  const w = `citizen ${id}`
  need(ID_RE.test(id), `${w}: bad id`)
  if (!c) { need(false, `${w}: definition`); continue }
  need(isStr(c.name), `${w}: name`)
  need(PEOPLES[c.people], `${w}: people ${c.people}`)
  need(isStr(c.role), `${w}: role`)
  need(isNum(c.age) && c.age > 0, `${w}: age must be > 0`)
  need(c.arrives === 'start' || c.arrives === 'conditional', `${w}: arrives ${c.arrives}`)
  need(isStr(c.line), `${w}: line`)

  const t = c.temperament
  need(t && typeof t === 'object', `${w}: temperament`)
  if (t && typeof t === 'object') {
    const keys = Object.keys(t).sort()
    need(keys.join(',') === TEMPERAMENT_AXES.join(','),
      `${w}: temperament keys must be exactly ${TEMPERAMENT.join(', ')}`)
    for (const axis of TEMPERAMENT_AXES) {
      need(isNum(t[axis]) && t[axis] >= 0 && t[axis] <= 1, `${w}: temperament.${axis} must be 0..1`)
    }
  }

  const sk = c.skills
  need(sk && typeof sk === 'object' && !Array.isArray(sk), `${w}: skills`)
  if (sk && typeof sk === 'object' && !Array.isArray(sk)) {
    need(Object.keys(sk).length > 0, `${w}: needs at least one skill`)
    for (const [sid, level] of Object.entries(sk)) {
      need(SKILLS[sid], `${w}: unknown skill ${sid}`)
      need(isNum(level) && level >= 0 && level <= SKILL_MAX, `${w}: skill ${sid} must be 0..${SKILL_MAX}`)
    }
  }
}

// item -> model references
for (const [id, it] of Object.entries(ITEMS)) if (it.model !== undefined) need(ASSETS[it.model], `item ${id}: model ${it.model} is not an asset`)

// --- assets -------------------------------------------------------------------
for (const [id, a] of Object.entries(ASSETS)) {
  const w = `asset ${id}`
  need(ID_RE.test(id), `${w}: bad id`)
  if (!a) { need(false, `${w}: definition`); continue }
  need(isStr(a.path) && a.path.startsWith('res://assets/models/') && a.path.endsWith('.glb'),
    `${w}: path must be res://assets/models/...glb`)
  need(ASSET_CATEGORIES.includes(a.category), `${w}: category ${a.category}`)
  need(isInt(a.max_tris) && a.max_tris > 0, `${w}: max_tris must be int > 0`)
  need(Array.isArray(a.anims) && a.anims.every(isStr), `${w}: anims must be strings`)
  need(Array.isArray(a.materials) && a.materials.every(isStr), `${w}: materials must be strings`)
}

// --- workshops and recipes ----------------------------------------------------
const toolKinds = new Set(
  Object.values(ITEMS)
    .filter((it) => it && it.category === 'tool' && it.tool)
    .map((it) => it.tool.kind),
)

for (const [id, w] of Object.entries(WORKSHOPS)) {
  const label = `workshop ${id}`
  need(ID_RE.test(id), `${label}: bad id`)
  if (!w) { need(false, `${label}: definition`); continue }
  need(isStr(w.name), `${label}: name`)
  need(isInt(w.input_stacks) && w.input_stacks >= 1, `${label}: input_stacks must be int >= 1`)
  need(isStr(w.model) && !!ASSETS[w.model], `${label}: model ${w.model} is not an asset`)
  if (w.orders !== undefined) {
    need(w.orders && typeof w.orders === 'object' && Object.entries(w.orders).every(([i, n]) => ITEMS[i] && isInt(n) && n > 0),
      `${label}: orders must map known items to whole targets`)
  }
  if (w.racks !== undefined) need(isInt(w.racks) && w.racks >= 1, `${label}: racks must be int >= 1`)
}

const isItemCounts = (v) => v && typeof v === 'object' && !Array.isArray(v) &&
  Object.keys(v).length > 0 &&
  Object.entries(v).every(([item_id, n]) => ITEMS[item_id] && isInt(n) && n > 0)

for (const [id, r] of Object.entries(RECIPES)) {
  const w = `recipe ${id}`
  need(ID_RE.test(id), `${w}: bad id`)
  if (!r) { need(false, `${w}: definition`); continue }
  need(typeof r.workshop === 'string' && (r.workshop === '' || !!WORKSHOPS[r.workshop]),
    `${w}: workshop ${r.workshop}`)
  need(isItemCounts(r.inputs), `${w}: inputs must map known items to whole units`)
  need(isItemCounts(r.outputs), `${w}: outputs must map known items to whole units`)
  need(isNum(r.work_hours) && r.work_hours > 0, `${w}: work_hours must be > 0`)
  need(SKILLS[r.skill], `${w}: skill ${r.skill}`)
  need(typeof r.tool === 'string' && (r.tool === '' || toolKinds.has(r.tool)), `${w}: tool ${r.tool}`)
  if (r.passive_hours !== undefined) need(isNum(r.passive_hours) && r.passive_hours > 0, `${w}: passive_hours must be > 0`)
}

// --- designs ------------------------------------------------------------------
const PROVIDES_KEYS = ['beds', 'storage_stacks', 'workshop', 'hearth', 'drying']

for (const [id, d] of Object.entries(DESIGNS)) {
  const w = `design ${id}`
  need(ID_RE.test(id), `${w}: bad id`)
  if (!d) { need(false, `${w}: definition`); continue }
  need(isStr(d.name), `${w}: name`)
  need(Array.isArray(d.footprint) && d.footprint.length === 2 &&
    d.footprint.every((v) => isNum(v) && v > 0), `${w}: footprint must be [w, d] > 0`)
  need(isStr(d.known) && (d.known === 'start' || !!CONCEPTS[d.known]),
    `${w}: known must be "start" or a concept id (${d.known})`)
  if (d.line !== undefined) {
    const l = d.line || {}
    need(isNum(l.min) && isNum(l.max) && isNum(l.width) && l.min > 0 && l.max >= l.min && l.width > 0,
      `${w}: line must be {min, max, width} with 0 < min <= max`)
  }
  if (d.intake !== undefined) need(d.intake === true && d.line !== undefined, `${w}: intake must be true on a line design`)
  if (d.experiment !== undefined) {
    need(!!CONCEPTS[d.experiment], `${w}: experiment ${d.experiment} is not a concept`)
  }

  const stages = Array.isArray(d.stages) ? d.stages : []
  need(stages.length > 0, `${w}: stages must not be empty`)
  stages.forEach((s, i) => {
    const sw = `${w} stage ${i}`
    need(s && isStr(s.name), `${sw}: name`)
    // A stage may cost labour only (digging a channel): materials {}.
    const labourOnly = s && s.materials && typeof s.materials === 'object' && !Array.isArray(s.materials) && Object.keys(s.materials).length === 0
    need(labourOnly || isItemCounts(s && s.materials), `${sw}: materials must map known items to whole units`)
    need(isNum(s && s.work_hours) && s.work_hours > 0, `${sw}: work_hours must be > 0`)
    need(s && !!SKILLS[s.skill], `${sw}: skill ${s && s.skill}`)
  })

  const modelStages = Array.isArray(d.model_stages) ? d.model_stages : []
  need(modelStages.length === stages.length + 1,
    `${w}: model_stages must have stages + 1 entries (${stages.length + 1})`)
  for (const model of modelStages) {
    need(isStr(model), `${w}: model_stages entries must be ids`)
    // Assets are authored in parallel, so a missing model only warns. legacy_*
    // ids are drawn by code and never exist as assets.
    if (isStr(model) && !model.startsWith('legacy_') && !ASSETS[model]) {
      console.warn(`warning: design ${id}: model ${model} is not an asset yet`)
    }
  }

  const provides = d.provides || {}
  need(provides && typeof provides === 'object' && !Array.isArray(provides),
    `${w}: provides must be an object`)
  for (const [key, value] of Object.entries(provides)) {
    need(PROVIDES_KEYS.includes(key), `${w}: unknown provides key ${key}`)
    if (key === 'workshop') {
      need(typeof value === 'string' && !!WORKSHOPS[value], `${w}: workshop ${value}`)
    } else if (key === 'hearth' || key === 'drying') {
      need(value === true, `${w}: ${key} must be true`)
    } else {
      need(isInt(value) && value > 0, `${w}: ${key} must be int > 0`)
    }
  }

  need(isNum(d.decay_per_day) && d.decay_per_day >= 0, `${w}: decay_per_day must be >= 0`)

  if (d.legacy !== undefined) {
    const legacy = d.legacy || {}
    need(Array.isArray(legacy.plot) && legacy.plot.length === 2 && legacy.plot.every(isNum),
      `${w}: legacy.plot must be [x, z]`)
    need(isStr(legacy.style), `${w}: legacy.style`)
  }
}

// --- concepts -----------------------------------------------------------------
const TRIGGERS = ['start', 'drought_wilt', 'proposal']
for (const [id, c] of Object.entries(CONCEPTS)) {
  const w = `concept ${id}`
  need(ID_RE.test(id), `${w}: bad id`)
  need(isStr(c.name) && isStr(c.summary) && isStr(c.field), `${w}: name, summary, field`)
  need(isNum(c.fidelity) && c.fidelity >= 0 && c.fidelity <= 1, `${w}: fidelity must be 0..1`)
  need(TRIGGERS.includes(c.trigger), `${w}: trigger ${c.trigger}`)
  need(c.specialist && !!SKILLS[c.specialist.skill] && isNum(c.specialist.min), `${w}: specialist {skill, min}`)
  need(Array.isArray(c.grants) && c.grants.every((g) => !!DESIGNS[g]), `${w}: grants must list designs`)
  for (const g of c.grants || []) {
    need(DESIGNS[g] && DESIGNS[g].known === id, `${w}: granted design ${g} must have known: '${id}'`)
  }
  if (c.trigger === 'start') {
    need(Array.isArray(c.start_holders) && c.start_holders.length > 0 && c.start_holders.every((k) => !!CITIZENS[k]),
      `${w}: start_holders must list citizens`)
  }
  if (c.experiment) {
    const e = c.experiment
    need(DESIGNS[e.design] && DESIGNS[e.design].experiment === id, `${w}: experiment design ${e.design} must have experiment: '${id}'`)
    need(isNum(e.test_days) && e.test_days > 0 && isNum(e.pass_gain), `${w}: experiment test_days, pass_gain`)
    for (const [mode, f] of Object.entries(e.failure_modes || {})) {
      need(isStr(f.finding) && isStr(f.text) && !!FINDING_NAMES[f.finding], `${w}: failure ${mode} needs a named finding and text`)
    }
    need(c.requirements && isStr(c.requirements.text) && isItemCounts(c.requirements.materials), `${w}: requirements`)
  }
  if (c.trigger === 'proposal') {
    const p = c.proposal || {}
    need(!!DESIGNS[p.from_design] && isNum(p.min_curiosity) && isNum(p.after_days), `${w}: proposal {from_design, min_curiosity, after_days}`)
  }
}

for (const [alias, target] of Object.entries(DESIGN_ALIASES)) {
  need(ID_RE.test(alias), `design alias ${alias}: bad id`)
  need(!DESIGNS[alias], `design alias ${alias}: shadows a design`)
  need(!!DESIGNS[target], `design alias ${alias}: target ${target} is not a design`)
}

// --- tuning -------------------------------------------------------------------
if (!TUNING || typeof TUNING !== 'object') {
  need(false, 'tuning: missing TUNING object')
} else {
  for (const k of ['tick_seconds', 'ticks_per_day', 'days_per_season', 'germ_carry_stacks', 'stockpile_cell_bulk']) {
    need(isNum(TUNING[k]) && TUNING[k] > 0, `tuning.${k} must be > 0`)
  }
  need(Array.isArray(TUNING.seasons) && TUNING.seasons.length > 0, 'tuning.seasons must be a non-empty array')
}

if (errs.length) {
  console.error(errs.join('\n'))
  process.exit(1)
}

// --- output -------------------------------------------------------------------
const nItems = Object.keys(ITEMS).length
const nSkills = Object.keys(SKILLS).length
const nNeeds = Object.keys(NEEDS).length
const nAssets = Object.keys(ASSETS).length
const nCitizens = Object.keys(CITIZENS).length
const nRecipes = Object.keys(RECIPES).length
const nWorkshops = Object.keys(WORKSHOPS).length
const nDesigns = Object.keys(DESIGNS).length
const nConcepts = Object.keys(CONCEPTS).length
const summary = `defs OK v${DEFS_VERSION}: ${nItems} items, ${nSkills} skills, ${nNeeds} needs, ${nAssets} assets, ${nCitizens} citizens, ${nRecipes} recipes, ${nWorkshops} workshops, ${nDesigns} designs, ${nConcepts} concepts`

if (args.check) {
  console.log(summary)
  process.exit(0)
}

const outDir = new URL('../data/defs/', import.meta.url)
mkdirSync(outDir, { recursive: true })
const write = (name, value) => writeFileSync(new URL(`${name}.json`, outDir), JSON.stringify(value, null, 2) + '\n')

const files = ['items', 'skills', 'needs', 'tuning', 'assets', 'citizens', 'recipes']
if (hasDesigns) files.push('designs')
if (hasConcepts) files.push('concepts')

write('items', ITEMS)
write('skills', { skills: SKILLS, max: SKILL_MAX })
write('needs', { needs: NEEDS, temperament: TEMPERAMENT })
write('tuning', TUNING)
write('assets', ASSETS)
write('citizens', { peoples: PEOPLES, citizens: CITIZENS })
write('recipes', { recipes: RECIPES, workshops: WORKSHOPS })
if (hasDesigns) write('designs', { designs: DESIGNS, aliases: DESIGN_ALIASES })
if (hasConcepts) write('concepts', { concepts: CONCEPTS, findings: FINDING_NAMES })
write('manifest', { defs_version: DEFS_VERSION, files })

console.log(summary)
