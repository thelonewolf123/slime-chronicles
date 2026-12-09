// ---------------------------------------------------------------------------
// GOD'S HEIR — the dry valley of Act I (see STORY.md, Chapters 1-3).
//
// Terrain features layered over the base heightfield by worldgen.js:
//   RIVERBED  the old river's scar. A polyline of [x, z, bed height, bed
//             half-width]; the bed descends from Stoneback's dam to the south.
//             Low ground near it is lifted above the water line: the valley is
//             dry, as the story describes.
//   RIDGES    cliffs. Segments [[x0, z0], [x1, z1], top height, falloff].
//             They wall in the dam, its reservoir and the boss arena.
//   CRATER    the sinkhole where Ethan wakes: a pit ringed by a steep rim,
//             open towards the riverbed.
// Godot builds the set pieces on top (bones, the dam wall, the reservoir):
// godot/scripts/world/setpieces.gd, data in godot/story-src/story.mjs.
// ---------------------------------------------------------------------------

export const RIVERBED = [
  [55, -252, 12.0, 14],   // reservoir floor (behind the dam)
  [55, -205, 10.5, 14],
  [55, -188, 9.5, 12],    // the dam line
  [55, -166, 9.0, 24],    // boss arena below the dam
  [52, -138, 7.6, 9],
  [47, -98, 6.0, 7],
  [57, -56, 4.6, 7],
  [64, -16, 3.6, 7],
  [68, 24, 2.8, 7],       // beside the sinkhole
  [70, 70, 2.0, 7],
  [62, 130, 1.3, 8],
  [45, 190, 0.7, 8],
  [25, 250, 0.2, 8],
]

const DAM_TOP = 34
export const RIDGES = [
  // The gorge walls either side of the dam (a 24 m gap at x 43..67).
  [[-10, -176], [36, -188], DAM_TOP, 11],
  [[74, -188], [122, -176], DAM_TOP, 11],
  // The reservoir's walls, and its far end.
  [[36, -188], [34, -262], DAM_TOP, 11],
  [[74, -188], [76, -262], DAM_TOP, 11],
  [[34, -264], [76, -264], DAM_TOP, 11],
  // Lower bluffs flanking the arena, so the fight stays in the gorge mouth.
  [[24, -150], [30, -186], 18, 9],
  [[86, -150], [80, -186], 18, 9],
]

export const CRATER = { at: [50, 20], r: 7.5, rim: 8, width: 6, gap: 15, gapHalf: 32 }

const smoothstep = (a, b, x) => {
  const t = Math.min(1, Math.max(0, (x - a) / (b - a)))
  return t * t * (3 - 2 * t)
}

// Closest point on the riverbed: { d, bed, w } (distance, bed height, half-width).
export function riverbedAt(x, z) {
  let best = { d: Infinity, bed: 0, w: 7 }
  for (let i = 0; i < RIVERBED.length - 1; i++) {
    const [ax, az, ah, aw] = RIVERBED[i]
    const [bx, bz, bh, bw] = RIVERBED[i + 1]
    const vx = bx - ax, vz = bz - az
    const len2 = vx * vx + vz * vz
    const t = Math.max(0, Math.min(1, ((x - ax) * vx + (z - az) * vz) / len2))
    const px = ax + vx * t, pz = az + vz * t
    const d = Math.hypot(x - px, z - pz)
    if (d < best.d) best = { d, bed: ah + (bh - ah) * t, w: aw + (bw - aw) * t }
  }
  return best
}

function segDist(x, z, [ax, az], [bx, bz]) {
  const vx = bx - ax, vz = bz - az
  const t = Math.max(0, Math.min(1, ((x - ax) * vx + (z - az) * vz) / (vx * vx + vz * vz)))
  return Math.hypot(x - (ax + vx * t), z - (az + vz * t))
}

// Shape height h at (x, z). `ridgeNoise` adds rock texture to the cliffs.
export function shapeValley(h, x, z, ridgeNoise = 0) {
  const r = riverbedAt(x, z)

  // Dry the land: nothing near the valley sits under the water line.
  const dry = 1 - smoothstep(60, 90, r.d)
  if (dry > 0 && h < 0.4) h += (0.4 - h) * dry

  // The bed, a 3 m bank, then a long blend back into the natural ground.
  const target = r.bed + 3.2 * smoothstep(r.w, r.w + 5, r.d)
  const blend = smoothstep(r.w + 8, r.w + 34, r.d)
  h = target + (h - target) * blend

  // Cliffs.
  for (const [a, b, top, fall] of RIDGES) {
    const d = segDist(x, z, a, b)
    if (d > fall * 1.6) continue
    const k = 1 - smoothstep(0, fall, d)
    const cliff = top + ridgeNoise * 5 * k
    if (cliff * k + h * (1 - k) > h) h = h + (cliff - h) * k
  }

  // The sinkhole: a pit floor a little below the bank, inside a steep rim
  // that opens towards the riverbed.
  const c = CRATER
  const dc = Math.hypot(x - c.at[0], z - c.at[1])
  if (dc < c.r + c.width * 2.2) {
    const floor = riverbedAt(c.at[0], c.at[1]).bed + 1.2
    const inner = 1 - smoothstep(c.r * 0.6, c.r, dc)
    h = h + (floor - h) * inner
    let ang = (Math.atan2(z - c.at[1], x - c.at[0]) * 180) / Math.PI - c.gap
    ang = ((ang + 540) % 360) - 180
    const open = smoothstep(c.gapHalf * 0.6, c.gapHalf, Math.abs(ang))
    const ring = Math.exp(-(((dc - c.r - c.width * 0.5) / (c.width * 0.6)) ** 2))
    h += ring * c.rim * open
  }
  return h
}

// Biome override: the bed is sand, the valley floor is cracked dry earth.
export function valleyBiome(x, z, h) {
  const r = riverbedAt(x, z)
  if (r.d < r.w + 1.5 && h < r.bed + 1.0) return 'sand'
  // Dry earth from the river out past the camp; a ragged edge back to grass.
  if (r.d < r.w + 78 + Math.sin(x * 0.045) * 10 + Math.cos(z * 0.06) * 9) return 'soil'
  return null
}
