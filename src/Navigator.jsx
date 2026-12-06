import { useEffect, useRef } from 'react'
import { shared, useGame } from './store'
import { WORLD_HALF, WATER_LEVEL, getHeight, getBiome } from './worldgen'
import { PLACES } from './world/places'

const MAP_ICONS = Object.values(PLACES).filter((p) => p.icon)

// ---------------------------------------------------------------------------
// Navigator: Genshin-style minimap (top-right) + compass strip (top-centre).
// Everything is drawn on two canvases from one rAF loop that reads the mutable
// `shared` object, so there are no React re-renders per frame.
//
// One mapping is used for everything: world (x, z) -> camera space, where
// forward = (sin yaw, cos yaw) and right = (-cos yaw, sin yaw) (three.js, +y up).
// Screen up = camera forward, screen right = camera right. North = world +z.
// ---------------------------------------------------------------------------

const MAP_PX = 190
const MAP_VIEW = 220             // world units across the minimap diameter
const MAP_SCALE = MAP_PX / MAP_VIEW
const TERRAIN_RES = 512
const COMPASS_W = 420
const COMPASS_H = 34
const COMPASS_FOV = 180          // degrees visible across the strip
const GOLD = '#f5d27a'
const LABELS = { 0: 'N', 45: 'NE', 90: 'E', 135: 'SE', 180: 'S', 225: 'SW', 270: 'W', 315: 'NW' }

// --- terrain image, built once per session ---------------------------------
let terrainCanvas = null
function buildTerrain() {
  if (terrainCanvas) return terrainCanvas
  const n = TERRAIN_RES
  const k = (WORLD_HALF * 2) / n
  const hs = new Float32Array(n * n)
  for (let v = 0; v < n; v++) {
    for (let u = 0; u < n; u++) {
      hs[v * n + u] = getHeight(u * k - WORLD_HALF, v * k - WORLD_HALF)
    }
  }
  const c = document.createElement('canvas')
  c.width = c.height = n
  const ctx = c.getContext('2d')
  const img = ctx.createImageData(n, n)
  const px = img.data
  const hex = (h) => [parseInt(h.slice(1, 3), 16), parseInt(h.slice(3, 5), 16), parseInt(h.slice(5, 7), 16)]
  const C = {
    water: hex('#5ab4e0'), sand: hex('#e8d9a8'), snow: hex('#f2f4f6'),
    rock: hex('#a7a29a'), forest: hex('#5e9e4a'), grass: hex('#8fcf6a'),
  }
  for (let v = 0; v < n; v++) {
    for (let u = 0; u < n; u++) {
      const h = hs[v * n + u]
      let col
      if (h < WATER_LEVEL) col = C.water
      else if (h < WATER_LEVEL + 2) col = C.sand
      else if (h > 85) col = C.snow
      else if (h > 40) col = C.rock
      else if (getBiome(u * k - WORLD_HALF, v * k - WORLD_HALF) === 'forest') col = C.forest
      else col = C.grass
      // Hillshade from the height gradient (light from the north-west).
      const hl = hs[v * n + Math.max(0, u - 1)]
      const hr = hs[v * n + Math.min(n - 1, u + 1)]
      const hu = hs[Math.max(0, v - 1) * n + u]
      const hd = hs[Math.min(n - 1, v + 1) * n + u]
      let shade = h < WATER_LEVEL ? 1 : 1 + ((hl - hr) + (hd - hu)) * 0.035
      shade = Math.min(1.2, Math.max(0.72, shade))
      const i = (v * n + u) * 4
      px[i] = Math.min(255, col[0] * shade)
      px[i + 1] = Math.min(255, col[1] * shade)
      px[i + 2] = Math.min(255, col[2] * shade)
      px[i + 3] = 255
    }
  }
  ctx.putImageData(img, 0, 0)
  terrainCanvas = c
  return c
}

// Camera-relative components of a world-space direction.
function camSpace(dx, dz, sinY, cosY) {
  return [-cosY * dx + sinY * dz, sinY * dx + cosY * dz] // [right, forward]
}

function diamond(ctx, x, y, r, fill) {
  ctx.beginPath()
  ctx.moveTo(x, y - r); ctx.lineTo(x + r, y); ctx.lineTo(x, y + r); ctx.lineTo(x - r, y)
  ctx.closePath()
  ctx.fillStyle = fill
  ctx.fill()
  ctx.lineWidth = 1.5
  ctx.strokeStyle = 'rgba(40,30,10,0.85)'
  ctx.stroke()
}

function drawMinimap(ctx, dpr, t) {
  const R = MAP_PX / 2
  const p = shared.playerPos
  const yaw = shared.camYaw
  const sinY = Math.sin(yaw), cosY = Math.cos(yaw)

  ctx.setTransform(dpr, 0, 0, dpr, 0, 0)
  ctx.clearRect(0, 0, MAP_PX, MAP_PX)
  ctx.save()
  ctx.beginPath()
  ctx.arc(R, R, R, 0, Math.PI * 2)
  ctx.clip()
  ctx.fillStyle = '#5ab4e0'
  ctx.fillRect(0, 0, MAP_PX, MAP_PX)

  // Terrain: affine map from image pixel (u, v) to screen, same math as toMap().
  if (terrainCanvas) {
    const k = (WORLD_HALF * 2) / TERRAIN_RES
    const s = MAP_SCALE * k
    const ox = -WORLD_HALF - p.x
    const oz = -WORLD_HALF - p.z
    const a = -s * cosY, c = s * sinY      // screen x = a*u + c*v + e
    const b = -s * sinY, d = -s * cosY     // screen y = b*u + d*v + f
    const e = R + MAP_SCALE * (-cosY * ox + sinY * oz)
    const f = R - MAP_SCALE * (sinY * ox + cosY * oz)
    ctx.setTransform(a * dpr, b * dpr, c * dpr, d * dpr, e * dpr, f * dpr)
    ctx.imageSmoothingEnabled = true
    ctx.drawImage(terrainCanvas, 0, 0)
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0)
  }

  const toMap = (x, z) => {
    const [r, fw] = camSpace(x - p.x, z - p.z, sinY, cosY)
    return [R + r * MAP_SCALE, R - fw * MAP_SCALE]
  }
  const inside = (sx, sy, pad = 0) => (sx - R) ** 2 + (sy - R) ** 2 < (R - pad) ** 2

  // Landmarks (any place with an `icon` in world/places.js).
  ctx.font = '600 9px system-ui, sans-serif'
  ctx.textAlign = 'center'
  for (const p of MAP_ICONS) {
    const [px, py] = toMap(p.at[0], p.at[1])
    if (!inside(px, py, 6)) continue
    if (p.icon === 'house') {
      ctx.fillStyle = '#9a5b34'
      ctx.fillRect(px - 5, py - 3, 10, 8)
      ctx.beginPath(); ctx.moveTo(px - 7, py - 3); ctx.lineTo(px, py - 9); ctx.lineTo(px + 7, py - 3); ctx.closePath()
      ctx.fillStyle = '#c0392b'; ctx.fill()
    } else {
      diamond(ctx, px, py, 5, '#c9a8ff')
    }
    ctx.lineWidth = 3; ctx.strokeStyle = 'rgba(20,18,12,0.75)'
    ctx.strokeText(p.name, px, py + 16); ctx.fillStyle = '#f5ecd7'; ctx.fillText(p.name, px, py + 16)
  }

  // Enemies.
  ctx.fillStyle = '#ff4d4d'
  for (const en of shared.enemies.values()) {
    if (!en || en.alive === false || !en.position) continue
    const [ex, ey] = toMap(en.position.x, en.position.z)
    if (!inside(ex, ey, 4)) continue
    ctx.beginPath(); ctx.arc(ex, ey, 3, 0, Math.PI * 2); ctx.fill()
  }

  // Quest target: diamond inside, triangle pinned to the rim when outside.
  const qt = shared.questTarget
  if (qt) {
    const [qx, qy] = toMap(qt[0], qt[1])
    const pulse = 1 + 0.15 * Math.sin(t * 0.005)
    if (inside(qx, qy, 10)) {
      diamond(ctx, qx, qy, 6.5 * pulse, GOLD)
    } else {
      const ang = Math.atan2(qy - R, qx - R)
      const rx = R + Math.cos(ang) * (R - 11)
      const ry = R + Math.sin(ang) * (R - 11)
      ctx.save()
      ctx.translate(rx, ry)
      ctx.rotate(ang)
      ctx.beginPath(); ctx.moveTo(8 * pulse, 0); ctx.lineTo(-5, -6); ctx.lineTo(-5, 6); ctx.closePath()
      ctx.fillStyle = GOLD; ctx.fill()
      ctx.lineWidth = 1.5; ctx.strokeStyle = 'rgba(40,30,10,0.85)'; ctx.stroke()
      ctx.restore()
    }
  }

  // Player arrowhead (facing forward = up).
  const f = shared.playerFacing
  const [fr, ff] = camSpace(Math.sin(f), Math.cos(f), sinY, cosY)
  ctx.save()
  ctx.translate(R, R)
  ctx.rotate(Math.atan2(fr, ff))
  ctx.beginPath(); ctx.moveTo(0, -9); ctx.lineTo(6.5, 7); ctx.lineTo(0, 3.5); ctx.lineTo(-6.5, 7); ctx.closePath()
  ctx.fillStyle = '#ffffff'; ctx.fill()
  ctx.lineWidth = 2; ctx.strokeStyle = '#2bb3e6'; ctx.stroke()
  ctx.restore()

  ctx.restore() // clip

  // North label on the rim.
  const [nr, nf] = camSpace(0, 1, sinY, cosY)
  const nx = R + nr * (R - 12)
  const ny = R - nf * (R - 12)
  ctx.beginPath(); ctx.arc(nx, ny, 9, 0, Math.PI * 2)
  ctx.fillStyle = 'rgba(20,25,35,0.8)'; ctx.fill()
  ctx.fillStyle = GOLD
  ctx.font = 'bold 11px Georgia, serif'
  ctx.textAlign = 'center'; ctx.textBaseline = 'middle'
  ctx.fillText('N', nx, ny + 0.5)
}

function drawCompass(ctx, dpr) {
  const W = COMPASS_W, H = COMPASS_H
  const cx = W / 2
  const pxPerDeg = W / COMPASS_FOV
  const yaw = shared.camYaw
  const sinY = Math.sin(yaw), cosY = Math.cos(yaw)
  const toRel = (dx, dz) => {
    const [r, fw] = camSpace(dx, dz, sinY, cosY)
    return (Math.atan2(r, fw) * 180) / Math.PI // + = to the camera's right
  }

  ctx.setTransform(dpr, 0, 0, dpr, 0, 0)
  ctx.clearRect(0, 0, W, H)
  ctx.textAlign = 'center'
  ctx.textBaseline = 'middle'

  // Heading h (deg, clockwise from N). With +y up and N = +z, E is world -x.
  for (let h = 0; h < 360; h += 15) {
    const rad = (h * Math.PI) / 180
    const rel = toRel(-Math.sin(rad), Math.cos(rad))
    if (Math.abs(rel) > COMPASS_FOV / 2) continue
    const x = cx + rel * pxPerDeg
    const label = LABELS[h]
    if (label) {
      ctx.font = `${label.length === 1 ? 'bold 14px' : '12px'} Georgia, serif`
      ctx.fillStyle = h === 0 ? GOLD : '#e9eef5'
      ctx.fillText(label, x, H / 2 - 2)
    } else {
      ctx.fillStyle = 'rgba(233,238,245,0.55)'
      ctx.fillRect(x - 0.5, H / 2 - 4, 1, 6)
    }
  }

  // Quest marker.
  const qt = shared.questTarget
  if (qt) {
    const dx = qt[0] - shared.playerPos.x
    const dz = qt[1] - shared.playerPos.z
    const dist = Math.round(Math.hypot(dx, dz))
    const rel = toRel(dx, dz)
    const edge = W / 2 - 46
    let x = cx + rel * pxPerDeg
    const out = Math.abs(rel * pxPerDeg) > edge
    if (out) x = cx + Math.sign(rel) * edge
    diamond(ctx, x, 9, 5.5, GOLD)
    if (out) {
      const sgn = Math.sign(rel)
      ctx.beginPath()
      ctx.moveTo(x + sgn * 15, 9); ctx.lineTo(x + sgn * 9, 4); ctx.lineTo(x + sgn * 9, 14); ctx.closePath()
      ctx.fillStyle = GOLD; ctx.fill()
    }
    ctx.font = 'bold 10px system-ui, sans-serif'
    ctx.fillStyle = GOLD
    ctx.fillText(`${dist} m`, x, H - 7)
  }

  // Centre caret.
  ctx.beginPath(); ctx.moveTo(cx - 5, 0); ctx.lineTo(cx + 5, 0); ctx.lineTo(cx, 6); ctx.closePath()
  ctx.fillStyle = '#ffffff'; ctx.fill()
}

function NavigatorPanels() {
  const mapRef = useRef(null)
  const compassRef = useRef(null)

  useEffect(() => {
    const dpr = Math.min(window.devicePixelRatio || 1, 2)
    const map = mapRef.current
    const compass = compassRef.current
    map.width = MAP_PX * dpr; map.height = MAP_PX * dpr
    compass.width = COMPASS_W * dpr; compass.height = COMPASS_H * dpr
    const mctx = map.getContext('2d')
    const cctx = compass.getContext('2d')

    // Building the terrain image takes a moment: do it after first paint.
    const buildTimer = setTimeout(buildTerrain, 50)

    let raf = 0
    const loop = (t) => {
      drawMinimap(mctx, dpr, t)
      drawCompass(cctx, dpr)
      raf = requestAnimationFrame(loop)
    }
    raf = requestAnimationFrame(loop)
    return () => { cancelAnimationFrame(raf); clearTimeout(buildTimer) }
  }, [])

  return (
    <>
      <canvas
        ref={mapRef}
        style={{
          position: 'fixed', top: 16, right: 16, width: MAP_PX, height: MAP_PX,
          borderRadius: '50%', border: '3px solid rgba(245,210,122,0.75)',
          boxShadow: '0 4px 18px rgba(0,0,0,0.35)', pointerEvents: 'none', zIndex: 20,
        }}
      />
      <canvas
        ref={compassRef}
        style={{
          position: 'fixed', top: 14, left: '50%', transform: 'translateX(-50%)',
          width: COMPASS_W, height: COMPASS_H, borderRadius: 17,
          background: 'rgba(15,20,30,0.45)', pointerEvents: 'none', zIndex: 20,
          WebkitMaskImage: 'linear-gradient(90deg, transparent, #000 16%, #000 84%, transparent)',
          maskImage: 'linear-gradient(90deg, transparent, #000 16%, #000 84%, transparent)',
        }}
      />
    </>
  )
}

export default function Navigator() {
  const phase = useGame((s) => s.phase)
  if (phase !== 'playing' && phase !== 'dialogue') return null
  return <NavigatorPanels />
}
