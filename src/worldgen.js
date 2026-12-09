import { createNoise2D } from 'simplex-noise'

// ---------------------------------------------------------------------------
// Terrain maths shared by every module. Pure functions, no React / three.
// World spans x,z in [-WORLD_HALF, WORLD_HALF]. +y is up.
// ---------------------------------------------------------------------------

export const WORLD_HALF = 600
export const WATER_LEVEL = -1.2

// Places (landmarks) live in world/places.js; re-exported for older imports.
import { PLACES, LANDMARKS } from './world/places.js'
import { shapeValley, valleyBiome } from './world/valley.js'
export { PLACES, LANDMARKS }

function mulberry32(seed) {
  let a = seed >>> 0
  return () => {
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

const noise = createNoise2D(mulberry32(1337))
const noise2 = createNoise2D(mulberry32(4242))

const smoothstep = (a, b, x) => {
  const t = Math.min(1, Math.max(0, (x - a) / (b - a)))
  return t * t * (3 - 2 * t)
}

function fbm(x, z, octaves = 4) {
  let amp = 1, freq = 1, sum = 0, norm = 0
  for (let i = 0; i < octaves; i++) {
    sum += noise(x * freq, z * freq) * amp
    norm += amp
    amp *= 0.5
    freq *= 2
  }
  return sum / norm
}

function ridged(x, z) {
  let amp = 1, freq = 1, sum = 0, norm = 0
  for (let i = 0; i < 4; i++) {
    sum += (1 - Math.abs(noise2(x * freq, z * freq))) ** 2 * amp
    norm += amp
    amp *= 0.5
    freq *= 2.1
  }
  return sum / norm
}

const dist = (x, z, [lx, lz]) => Math.hypot(x - lx, z - lz)

// Flatten terrain toward `target` height inside radius r (soft edge)
function flatten(h, x, z, at, r, target) {
  const k = 1 - smoothstep(r * 0.6, r, dist(x, z, at))
  return h + (target - h) * k
}

// Natural terrain before any place shaping.
function baseHeight(x, z) {
  const r = Math.hypot(x, z)

  // Rolling grassy hills
  let h = 3 + fbm(x * 0.004, z * 0.004) * 14 + fbm(x * 0.02, z * 0.02, 2) * 1.5

  // Mountain ring near the world border
  const ring = smoothstep(380, 560, r)
  h += ring * (40 + ridged(x * 0.006, z * 0.006) * 150)

  // Skyreach peak (the shrine plateau is flattened from PLACES)
  const ds = dist(x, z, PLACES.shrine.at)
  const peak = Math.cos(Math.min(1, ds / 230) * Math.PI) * 0.5 + 0.5
  h += peak * 95 + ridged(x * 0.01, z * 0.01) * 12 * peak
  return h
}

// Pre-resolve place shaping once: flatten targets ('auto' = natural centre height).
const SHAPERS = Object.values(PLACES)
  .filter((p) => p.flatten || p.carve)
  .map((p) => ({
    at: p.at,
    flatten: p.flatten && { r: p.flatten.r, h: p.flatten.h === 'auto' ? baseHeight(p.at[0], p.at[1]) : p.flatten.h },
    carve: p.carve,
  }))

/** Terrain height at world (x, z). Deterministic. */
export function getHeight(x, z) {
  let h = baseHeight(x, z)
  for (const s of SHAPERS) if (s.flatten) h = flatten(h, x, z, s.at, s.flatten.r, s.flatten.h)
  // God's Heir: the dry riverbed, the gorge at the dam and the sinkhole.
  h = shapeValley(h, x, z, ridged(x * 0.03, z * 0.03))
  // Basins are dug after all levelling so their banks stay dry.
  for (const s of SHAPERS) if (s.carve) h -= (1 - smoothstep(0, s.carve.r, dist(x, z, s.at))) * s.carve.depth
  return h
}

const FOREST_PLACES = Object.values(PLACES).filter((p) => p.forest)
const inForestPlace = (x, z) => FOREST_PLACES.some((p) => dist(x, z, p.at) < p.forest)

/** Biome helper for colouring and prop placement: 'water'|'sand'|'grass'|'forest'|'rock'|'snow' */
export function getBiome(x, z, h = getHeight(x, z)) {
  if (h < WATER_LEVEL + 0.2) return 'water'
  if (h < WATER_LEVEL + 1.2) return 'sand'
  const valley = valleyBiome(x, z, h)
  if (h > 115) return 'snow'
  // slope estimate
  const e = 1.5
  const slope = Math.hypot(getHeight(x + e, z) - getHeight(x - e, z), getHeight(x, z + e) - getHeight(x, z - e)) / (2 * e)
  if (slope > 0.9 || h > 70) return 'rock'
  if (valley) return valley
  const forestNoise = noise(x * 0.008 + 100, z * 0.008 - 50)
  if (forestNoise > 0.25 || inForestPlace(x, z)) return 'forest'
  return 'grass'
}

/** Seeded random generator factory for deterministic prop placement */
export const seededRandom = mulberry32
