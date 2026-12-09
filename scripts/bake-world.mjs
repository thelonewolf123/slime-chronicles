// ---------------------------------------------------------------------------
// Bake the procedural world into files the Godot project loads.
//
//   godot/data/world/height.bin   float32 LE, N x N samples, row-major (z rows,
//                                 x columns), sample (i, j) at
//                                 x = -HALF + i*STEP, z = -HALF + j*STEP
//   godot/data/world/biome.bin    uint8 per sample: 0 water 1 sand 2 grass
//                                 3 forest 4 rock 5 snow
//   godot/data/world/props.json   { models: [name...], items: [[m, x, y, z, rotY, scale], ...] }
//                                 m indexes `models`. `solid` lists which models
//                                 get collision.
//   godot/data/world/nav.bin      uint8 per sample: 0 blocked (water, cliff,
//                                 trunk or rock), 1 open, 2 rough (forest,
//                                 steep), same grid as height.bin
//   godot/data/world/meta.json    { half, step, size, water, places }
//
// Deterministic: same seeds as the three.js build, so the world matches.
// Run: node scripts/bake-world.mjs
// ---------------------------------------------------------------------------
import { mkdirSync, writeFileSync } from 'node:fs'
import { WORLD_HALF, WATER_LEVEL, getHeight, getBiome, seededRandom } from '../src/worldgen.js'
import { PLACES, CLEARINGS } from '../src/world/places.js'
import { riverbedAt } from '../src/world/valley.js'

const OUT = new URL('../godot/data/world/', import.meta.url)
mkdirSync(OUT, { recursive: true })

const STEP = 2
const N = (WORLD_HALF * 2) / STEP + 1
const BIOMES = ['water', 'sand', 'grass', 'forest', 'rock', 'snow', 'soil', 'path']

// --- height + biome --------------------------------------------------------
const height = new Float32Array(N * N)
const biome = new Uint8Array(N * N)
for (let j = 0; j < N; j++) {
  const z = -WORLD_HALF + j * STEP
  for (let i = 0; i < N; i++) {
    const x = -WORLD_HALF + i * STEP
    const h = getHeight(x, z)
    height[j * N + i] = h
    biome[j * N + i] = BIOMES.indexOf(getBiome(x, z, h))
  }
}
writeFileSync(new URL('height.bin', OUT), Buffer.from(height.buffer))
writeFileSync(new URL('biome.bin', OUT), Buffer.from(biome))

// --- props -------------------------------------------------------------------
const rnd = seededRandom(20260)
const TAU = Math.PI * 2
const models = []
const items = []
const idx = (name) => { let k = models.indexOf(name); if (k < 0) { k = models.length; models.push(name) } return k }
const pick = (arr) => arr[(rnd() * arr.length) | 0]
const r2 = (v) => Math.round(v * 100) / 100
const add = (name, x, y, z, rot, scale) => items.push([idx(name), r2(x), r2(y), r2(z), r2(rot), r2(scale)])

const COMMON = ['CommonTree_1', 'CommonTree_2', 'CommonTree_3', 'CommonTree_4', 'CommonTree_5']
const PINES = ['Pine_1', 'Pine_2', 'Pine_3', 'Pine_4', 'Pine_5']
const TWISTED = ['TwistedTree_1', 'TwistedTree_2', 'TwistedTree_3']
const DEAD = ['DeadTree_1', 'DeadTree_2']
const BUSHES = ['Bush_Common', 'Bush_Common_Flowers']
const PLANTS = ['Plant_1_Big', 'Plant_7_Big', 'Fern_1']
const FLOWERS = ['Flower_3_Group', 'Flower_4_Group', 'Clover_1', 'Mushroom_Common', 'Mushroom_Laetiporus']
const ROCKS = ['Rock_Medium_1', 'Rock_Medium_2', 'Rock_Medium_3']
const PEBBLES = ['Pebble_Round_1', 'Pebble_Round_2', 'Pebble_Round_3']
const SOLID = [...COMMON, ...PINES, ...TWISTED, ...DEAD, ...ROCKS]

const clear = (x, z) => CLEARINGS.every(([at, r]) => Math.hypot(x - at[0], z - at[1]) >= r)
const randWorld = () => [(rnd() * 2 - 1) * (WORLD_HALF - 20), (rnd() * 2 - 1) * (WORLD_HALF - 20)]

// Scatter `target` items. place(x, z, h, biome) returns false to reject.
function scatter(target, tries, place) {
  let n = 0
  for (let i = 0; i < tries && n < target; i++) {
    const [x, z] = randWorld()
    if (!clear(x, z)) continue
    const h = getHeight(x, z)
    if (h < WATER_LEVEL + 1.4) continue
    if (place(x, z, h, getBiome(x, z, h)) !== false) n++
  }
}

scatter(9000, 90000, (x, z, h, b) => {
  if (b === 'grass' ? rnd() > 0.06 : b !== 'forest') return false
  const s = 1.3 + rnd() * 0.9
  add(rnd() < (h > 25 ? 0.7 : b === 'forest' ? 0.45 : 0.32) ? pick(PINES) : pick(COMMON), x, h - 0.1, z, rnd() * TAU, s)
})
scatter(40, 8000, (x, z, h, b) => {
  if (b !== 'forest') return false
  add(pick(TWISTED), x, h - 0.2, z, rnd() * TAU, 2.2 + rnd() * 1.2)
})
scatter(260, 20000, (x, z, h, b) => {
  if (b !== 'rock' || (Math.hypot(x, z) < 340 && h < 55)) return false
  add(pick(DEAD), x, h - 0.1, z, rnd() * TAU, 1.2 + rnd() * 0.8)
})
scatter(1400, 14000, (x, z, h, b) => {
  if (b !== 'grass' && b !== 'rock') return false
  const s = b === 'rock' ? 2 + rnd() * 2 : 0.6 + rnd() * 1.9
  add(pick(ROCKS), x, h - s * 0.15, z, rnd() * TAU, s)
})
scatter(3000, 30000, (x, z, h, b) => {
  if (b !== 'grass' && b !== 'forest') return false
  add(pick(BUSHES), x, h - 0.05, z, rnd() * TAU, 0.9 + rnd() * 0.8)
})
scatter(2600, 26000, (x, z, h, b) => {
  if (b !== 'forest' && !(b === 'grass' && rnd() < 0.3)) return false
  add(pick(PLANTS), x, h, z, rnd() * TAU, 0.8 + rnd() * 0.7)
})
scatter(3200, 32000, (x, z, h, b) => {
  if (b !== 'grass' && b !== 'forest') return false
  add(pick(FLOWERS), x, h, z, rnd() * TAU, 0.8 + rnd() * 0.6)
})
scatter(1600, 18000, (x, z, h, b) => {
  if (b !== 'grass' && b !== 'rock') return false
  add(pick(PEBBLES), x, h - 0.05, z, rnd() * TAU, 0.7 + rnd() * 1.2)
})

// God's Heir: leafless trees and bare rocks along the dry valley. Their own
// random stream, so the scatter above keeps its sequence.
{
  const vr = seededRandom(7331)
  let placed = 0
  for (let i = 0; i < 6000 && placed < 260; i++) {
    const x = 20 + vr() * 110, z = -160 + vr() * 420
    const r = riverbedAt(x, z)
    if (r.d < r.w + 3 || r.d > r.w + 40 || !clear(x, z)) continue
    const h = getHeight(x, z)
    if (h < WATER_LEVEL + 1.4) continue
    const roll = vr()
    if (roll < 0.55) add(DEAD[(vr() * DEAD.length) | 0], x, h - 0.1, z, vr() * TAU, 1.1 + vr() * 0.9)
    else add(ROCKS[(vr() * ROCKS.length) | 0], x, h - 0.2, z, vr() * TAU, 0.8 + vr() * 1.6)
    placed++
  }
}

writeFileSync(new URL('props.json', OUT), JSON.stringify({ models, solid: models.filter((m) => SOLID.includes(m)), items }))

// --- navigation grid ---------------------------------------------------------
// Blocked: underwater, slopes steeper than ~40 degrees, or inside a solid prop.
const nav = new Uint8Array(N * N)
for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) {
  const k = j * N + i
  const h = height[k]
  if (h < WATER_LEVEL + 0.3) { nav[k] = 0; continue }
  const hx = height[j * N + Math.min(N - 1, i + 1)] - height[j * N + Math.max(0, i - 1)]
  const hz = height[Math.min(N - 1, j + 1) * N + i] - height[Math.max(0, j - 1) * N + i]
  const slope = Math.hypot(hx, hz) / (2 * STEP)
  nav[k] = slope > 0.85 ? 0 : (slope > 0.55 || biome[k] === 3) ? 2 : 1
}
const solidSet = new Set(models.map((m, i) => (SOLID.includes(m) ? i : -1)).filter((i) => i >= 0))
for (const [m, x, , z, , s] of items) {
  if (!solidSet.has(m)) continue
  const isRock = models[m].startsWith('Rock')
  const r = isRock ? 1.2 * s : 0.5 * s
  const i0 = Math.floor((x - r + WORLD_HALF) / STEP), i1 = Math.ceil((x + r + WORLD_HALF) / STEP)
  const j0 = Math.floor((z - r + WORLD_HALF) / STEP), j1 = Math.ceil((z + r + WORLD_HALF) / STEP)
  for (let j = Math.max(0, j0); j <= Math.min(N - 1, j1); j++) for (let i = Math.max(0, i0); i <= Math.min(N - 1, i1); i++) {
    const cx = -WORLD_HALF + i * STEP, cz = -WORLD_HALF + j * STEP
    if (Math.hypot(cx - x, cz - z) <= r) nav[j * N + i] = 0
  }
}
writeFileSync(new URL('nav.bin', OUT), Buffer.from(nav))

// --- meta ----------------------------------------------------------------------
const places = Object.fromEntries(Object.entries(PLACES).map(([k, p]) => [k, { name: p.name, at: p.at, y: r2(getHeight(p.at[0], p.at[1])) }]))
writeFileSync(new URL('meta.json', OUT), JSON.stringify({ half: WORLD_HALF, step: STEP, size: N, water: WATER_LEVEL, biomes: BIOMES, places }, null, 1))

console.log(`height ${N}x${N}, props ${items.length} (${models.length} models)`)
