import { createNoise2D } from 'simplex-noise'

// ---------------------------------------------------------------------------
// Terrain maths shared by every module. Pure functions, no React / three.
// World spans x,z in [-WORLD_HALF, WORLD_HALF]. +y is up.
// ---------------------------------------------------------------------------

export const WORLD_HALF = 600
export const WATER_LEVEL = -1.2

// Named places used by the story, enemies and props: [x, z]
export const LANDMARKS = {
  spawn: [0, 0],               // Mossy hollow where the slime awakens
  pond: [38, -34],             // Glimmer Pond (glowmoss grows around it)
  meadow: [-40, 55],           // Mossback boar meadow
  forestEdge: [150, -110],     // Whisperwood edge, where Lyra is ambushed
  village: [260, 40],          // Emberfall village (flat)
  trailhead: [40, -230],       // Start of the mountain trail
  shrine: [-230, -330],        // Skyreach Shrine on the summit (boss arena)
}

// Wind crystals along the trail to the summit: [x, z]
export const WIND_CRYSTALS = [
  [10, -270],
  [-90, -300],
  [-170, -345],
]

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

/** Terrain height at world (x, z). Deterministic. */
export function getHeight(x, z) {
  const r = Math.hypot(x, z)

  // Rolling grassy hills
  let h = 3 + fbm(x * 0.004, z * 0.004) * 14 + fbm(x * 0.02, z * 0.02, 2) * 1.5

  // Mountain ring near the world border
  const ring = smoothstep(380, 560, r)
  h += ring * (40 + ridged(x * 0.006, z * 0.006) * 150)

  // Skyreach peak with a flat summit plateau for the boss arena
  const ds = dist(x, z, LANDMARKS.shrine)
  const peak = Math.cos(Math.min(1, ds / 230) * Math.PI) * 0.5 + 0.5
  h += peak * 95 + ridged(x * 0.01, z * 0.01) * 12 * peak
  h = flatten(h, x, z, LANDMARKS.shrine, 38, 102)

  // Gentle starting hollow and village plateau
  h = flatten(h, x, z, LANDMARKS.spawn, 45, 3)
  h = flatten(h, x, z, LANDMARKS.village, 55, 6)

  // Glimmer Pond depression (dips below WATER_LEVEL)
  // Flatten the banks first so the glowmoss ring (radius 14-20) stays dry
  h = flatten(h, x, z, LANDMARKS.pond, 45, 2)
  const dp = dist(x, z, LANDMARKS.pond)
  h -= (1 - smoothstep(0, 13, dp)) * 5

  return h
}

/** Biome helper for colouring and prop placement: 'water'|'sand'|'grass'|'forest'|'rock'|'snow' */
export function getBiome(x, z, h = getHeight(x, z)) {
  if (h < WATER_LEVEL + 0.2) return 'water'
  if (h < WATER_LEVEL + 1.2) return 'sand'
  if (h > 115) return 'snow'
  // slope estimate
  const e = 1.5
  const slope = Math.hypot(getHeight(x + e, z) - getHeight(x - e, z), getHeight(x, z + e) - getHeight(x, z - e)) / (2 * e)
  if (slope > 0.9 || h > 70) return 'rock'
  const forestNoise = noise(x * 0.008 + 100, z * 0.008 - 50)
  if (forestNoise > 0.25 || dist(x, z, LANDMARKS.forestEdge) < 90) return 'forest'
  return 'grass'
}

/** Seeded random generator factory for deterministic prop placement */
export const seededRandom = mulberry32
