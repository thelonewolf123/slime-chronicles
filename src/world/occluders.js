// ---------------------------------------------------------------------------
// Camera occluders: simple solid shapes (tree trunks, rocks, buildings) in a
// spatial hash. CameraRig asks for the first hit between the player and the
// desired camera spot and pulls the camera in front of it, so the view never
// ends up inside a trunk, a rock or a house wall.
// Pure JS; no physics engine needed (CameraRig lives outside <Physics>).
// ---------------------------------------------------------------------------

const CELL = 24
const grid = new Map()
let stamp = 0

const key = (cx, cz) => cx * 73856093 ^ cz * 19349663

function insert(shape, minX, minZ, maxX, maxZ) {
  for (let cx = Math.floor(minX / CELL); cx <= Math.floor(maxX / CELL); cx++) {
    for (let cz = Math.floor(minZ / CELL); cz <= Math.floor(maxZ / CELL); cz++) {
      const k = key(cx, cz)
      let list = grid.get(k)
      if (!list) grid.set(k, (list = []))
      list.push(shape)
    }
  }
  return shape
}

/** Vertical cylinder from y0 to y1. */
export function addCylinder(x, z, r, y0, y1) {
  return insert({ t: 0, x, z, r, y0, y1, s: 0 }, x - r, z - r, x + r, z + r)
}

/** Sphere. */
export function addSphere(x, y, z, r) {
  return insert({ t: 1, x, y, z, r, s: 0 }, x - r, z - r, x + r, z + r)
}

/** Box with half extents (hx, hy, hz) centred at (x, y, z), turned by yaw. */
export function addBox(x, y, z, hx, hy, hz, yaw) {
  const R = Math.hypot(hx, hz)
  return insert({ t: 2, x, y, z, hx, hy, hz, c: Math.cos(yaw), sn: Math.sin(yaw), s: 0 }, x - R, z - R, x + R, z + R)
}

export function removeShapes(shapes) {
  const set = new Set(shapes)
  for (const [k, list] of grid) {
    const kept = list.filter((s) => !set.has(s))
    if (kept.length) grid.set(k, kept)
    else grid.delete(k)
  }
}

// --- ray tests: segment P + t*D, t in [0, 1]; return entry t or Infinity ----

function hitCircle(px, pz, dx, dz, cx, cz, r) {
  const fx = px - cx, fz = pz - cz
  const a = dx * dx + dz * dz
  const c = fx * fx + fz * fz - r * r
  if (c <= 0) return Infinity // started inside: ignore (player hugging it)
  if (a < 1e-9) return Infinity
  const b = fx * dx + fz * dz
  const disc = b * b - a * c
  if (disc < 0) return Infinity
  const t = (-b - Math.sqrt(disc)) / a
  return t >= 0 && t <= 1 ? t : Infinity
}

function hitShape(s, px, py, pz, dx, dy, dz, pad) {
  if (s.t === 0) {
    const t = hitCircle(px, pz, dx, dz, s.x, s.z, s.r + pad)
    if (t === Infinity) return t
    const y = py + dy * t
    return y >= s.y0 - pad && y <= s.y1 + pad ? t : Infinity
  }
  if (s.t === 1) {
    const r = s.r + pad
    const fx = px - s.x, fy = py - s.y, fz = pz - s.z
    const a = dx * dx + dy * dy + dz * dz
    const b = fx * dx + fy * dy + fz * dz
    const c = fx * fx + fy * fy + fz * fz - r * r
    if (c <= 0) return Infinity
    const disc = b * b - a * c
    if (disc < 0) return Infinity
    const t = (-b - Math.sqrt(disc)) / a
    return t >= 0 && t <= 1 ? t : Infinity
  }
  // Oriented box: move the segment into box space (inverse yaw), slab test.
  const ox = px - s.x, oz = pz - s.z
  const lx = s.c * ox - s.sn * oz, lz = s.sn * ox + s.c * oz, ly = py - s.y
  const ldx = s.c * dx - s.sn * dz, ldz = s.sn * dx + s.c * dz
  const h = [s.hx + pad, s.hy + pad, s.hz + pad]
  const o = [lx, ly, lz], d = [ldx, dy, ldz]
  if (Math.abs(lx) < h[0] && Math.abs(ly) < h[1] && Math.abs(lz) < h[2]) return Infinity
  let t0 = 0, t1 = 1
  for (let i = 0; i < 3; i++) {
    if (Math.abs(d[i]) < 1e-9) {
      if (Math.abs(o[i]) > h[i]) return Infinity
      continue
    }
    let a = (-h[i] - o[i]) / d[i], b = (h[i] - o[i]) / d[i]
    if (a > b) [a, b] = [b, a]
    if (a > t0) t0 = a
    if (b < t1) t1 = b
    if (t0 > t1) return Infinity
  }
  return t0
}

/**
 * First obstruction between `from` (the player) and `to` (the camera).
 * Returns a fraction 0..1 of the way to `to`, or 1 when the view is clear.
 */
export function firstHit(fx, fy, fz, tx, ty, tz, pad = 0.4) {
  const dx = tx - fx, dy = ty - fy, dz = tz - fz
  stamp++
  let best = 1
  const minX = Math.min(fx, tx), maxX = Math.max(fx, tx)
  const minZ = Math.min(fz, tz), maxZ = Math.max(fz, tz)
  for (let cx = Math.floor(minX / CELL); cx <= Math.floor(maxX / CELL); cx++) {
    for (let cz = Math.floor(minZ / CELL); cz <= Math.floor(maxZ / CELL); cz++) {
      const list = grid.get(key(cx, cz))
      if (!list) continue
      for (const s of list) {
        if (s.s === stamp) continue
        s.s = stamp
        const t = hitShape(s, fx, fy, fz, dx, dy, dz, pad)
        if (t < best) best = t
      }
    }
  }
  return best
}
