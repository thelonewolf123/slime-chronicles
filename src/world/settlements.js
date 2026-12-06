// ---------------------------------------------------------------------------
// Settlements: villages and camps built from PROPS (world/props.js).
//
//   place    key in PLACES; every position below is local to its centre
//   pieces   { prop, at: [x, z], face?: 'center' | degrees, scale? }
//            face 'center' turns the front door toward the settlement centre
//   lights   { at: [x, z], y, color, intensity, distance, flicker? }
//            Lights are always mounted (a changing light count would force
//            every shader in the scene to recompile and hitch the game).
//
// Add a settlement: add a PLACES entry (with flatten + clear), then an
// object here. SettlementRenderer.jsx renders and collides it automatically.
// ---------------------------------------------------------------------------

const TAU = Math.PI * 2
const DEG = Math.PI / 180

/** A ring of fence segments around the centre, skipping gaps (degree ranges). */
function fenceRing(radius, gaps = [], segment = 7.4) {
  const n = Math.floor((TAU * radius) / segment)
  const out = []
  for (let i = 0; i < n; i++) {
    const a = ((i + 0.5) / n) * TAU
    const deg = (a / DEG) % 360
    if (gaps.some(([g0, g1]) => deg >= g0 && deg <= g1)) continue
    out.push({
      prop: 'fence',
      at: [Math.cos(a) * radius, Math.sin(a) * radius],
      face: Math.atan2(-Math.cos(a), -Math.sin(a)) / DEG,
    })
  }
  return out
}

/** Small clusters of barrels and crates. */
function clutter(x, z, pattern = 'bbc') {
  const offs = [[0, 0], [1.4, 0.3], [0.5, 1.3], [-1.2, 0.8]]
  return [...pattern].map((c, i) => ({
    prop: c === 'b' ? 'barrel' : 'crate',
    at: [x + offs[i][0], z + offs[i][1]],
    face: i * 37,
  }))
}

export const SETTLEMENTS = [
  {
    id: 'emberfall',
    place: 'village',
    pieces: [
      // Ring of buildings around the plaza
      { prop: 'inn', at: [0, -25], face: 'center' },
      { prop: 'blacksmith', at: [20, -16], face: 'center' },
      { prop: 'house_a', at: [25, 6], face: 'center' },
      { prop: 'house_b', at: [13, 23], face: 'center' },
      { prop: 'house_stone', at: [-8, 25], face: 'center' },
      { prop: 'stable', at: [-24, 12], face: 'center' },
      { prop: 'belltower', at: [-21, -15], face: 'center' },
      // Plaza
      { prop: 'bonfire', at: [0, 0] },
      { prop: 'market_stalls', at: [9, -9], face: -40 },
      { prop: 'market_stand', at: [11, 9], face: 'center' },
      { prop: 'cart', at: [-13, 3], face: 70 },
      { prop: 'torch', at: [-14, -6] },
      { prop: 'torch', at: [6, 14] },
      { prop: 'torch', at: [15, 0] },
      { prop: 'torch', at: [-5, -15] },
      ...clutter(16, -22, 'bbcc'),
      ...clutter(-18, 18, 'cbb'),
      ...clutter(20, 14, 'bc'),
      // Fence with the main gate facing west (toward the Mossy Hollow)
      ...fenceRing(37, [[160, 200], [80, 96]]),
    ],
    lights: [{ at: [0, 0], y: 1.8, color: '#ff9a3c', intensity: 30, distance: 26, flicker: true }],
  },
  {
    id: 'timberhold',
    place: 'timberhold',
    pieces: [
      { prop: 'sawmill', at: [0, -18], face: 'center' },
      { prop: 'house_stone', at: [-17, -6], face: 'center' },
      { prop: 'house_a', at: [17, -5], face: 'center' },
      { prop: 'stable', at: [-15, 16], face: 'center' },
      { prop: 'house_b', at: [16, 17], face: 'center' },
      { prop: 'bonfire', at: [0, 3] },
      { prop: 'cart', at: [6, -7], face: 15 },
      { prop: 'market_stand', at: [-6, 11], face: 'center' },
      { prop: 'torch', at: [-7, -4] },
      { prop: 'torch', at: [7, 8] },
      ...clutter(-6, -12, 'cccb'),
      ...clutter(9, -14, 'bbc'),
      ...clutter(-21, 4, 'bc'),
      // Palisade with gates east (toward Emberfall) and south (toward the grove)
      ...fenceRing(33, [[0, 14], [340, 360], [255, 285]]),
    ],
    lights: [{ at: [0, 3], y: 1.8, color: '#ffa04a', intensity: 26, distance: 24, flicker: true }],
  },
]

/** Resolve a piece's yaw in radians. */
export function pieceYaw(piece) {
  if (piece.face === 'center') return Math.atan2(-piece.at[0], -piece.at[1])
  return (piece.face ?? 0) * DEG
}
