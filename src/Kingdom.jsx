import { Suspense, useEffect, useLayoutEffect, useMemo, useRef } from 'react'
import { useFrame } from '@react-three/fiber'
import { Html } from '@react-three/drei'
import { CuboidCollider, RigidBody } from '@react-three/rapier'
import * as THREE from 'three'
import { useGame } from './store'
import { BUILDINGS, KINGDOM, RESOURCES, QUESTS, questIndexOf } from './story/index'
import { placePos } from './world/places'
import { getHeight, seededRandom } from './worldgen'
import { usePropTemplates } from './world/SettlementRenderer'
import { addBox, removeShapes } from './world/occluders'
import CreatureModel from './CreatureModel'

// ---------------------------------------------------------------------------
// Hollowhaven: the player's kingdom. Buildings from story/buildings.js are
// placed around KINGDOM.place, each on its own plot. Unbuilt plots show a
// glowing ring and a cost label while their unlock quest has started; built
// buildings rise into place, collide, occlude the camera and produce.
// ---------------------------------------------------------------------------

const DEG = Math.PI / 180
const TAU = Math.PI * 2
const WALK_SPEED = 1.6
const CITIZEN_RADIUS = 28
const POND_CLEAR = 16

const LYRA_TINTS = [
  { Hair_Brown: '=#3b2a1e', LightGreen: '=#9fe3a8', Green: '=#4f9e63' },
  { Hair_Brown: '=#5a3b22', LightGreen: '=#c8f0b0', Green: '=#3f8a52' },
  { Hair_Brown: '=#2e2a3a', LightGreen: '=#a8e6d0', Green: '=#4a8f7a' },
]

// Bram's texture is dark already; any multiply tint turns it near-black, so
// the second half of the crowd uses Lyra's rig with work-clothes colours.
const WORKER_TINTS = [
  { Hair_Brown: '=#8a5a32', LightGreen: '=#b98a5a', Green: '=#6b4a2e', Brown_02: '=#3b3026' },
  { Hair_Brown: '=#d9c9a0', LightGreen: '=#8fa8c8', Green: '=#4f6688', Brown_02: '=#2e2a2a' },
  { Hair_Brown: '=#1e1a1a', LightGreen: '=#c88f8f', Green: '=#8a4f4f', Brown_02: '=#3a2e26' },
]

/** World position of a building's plot. */
export function plotSpot(key) {
  const b = BUILDINGS[key]
  return placePos(KINGDOM.place, b.at)
}

/** A plot is open once its unlock quest has started (or the story is over). */
export function plotOpen(key, questIndex) {
  const b = BUILDINGS[key]
  if (!b) return false
  return questIndex >= questIndexOf(b.unlock) || questIndex >= QUESTS.length
}

function costLabel(cost) {
  const parts = Object.keys(cost ?? {}).map((k) => `${cost[k]} ${RESOURCES[k]?.name ?? k}`)
  return parts.length ? parts.join(' · ') : 'Free'
}

// --- built buildings -------------------------------------------------------

function Building({ entry, animate }) {
  const group = useRef()
  const rise = useRef(animate ? 0 : 1)

  // Start collapsed before the first paint so the rise never flashes in full.
  useLayoutEffect(() => {
    if (animate && group.current) group.current.scale.y = 0.05
  }, [animate])

  useFrame((_, dt) => {
    if (rise.current >= 1) return
    rise.current = Math.min(1, rise.current + dt / 1.2)
    const e = 1 - Math.pow(1 - rise.current, 3)
    if (group.current) group.current.scale.y = 0.05 + 0.95 * e
  })

  return (
    <group ref={group}>
      {entry.pieces.map((p) => (
        <primitive key={p.key} object={p.object} position={p.pos} rotation={[0, p.yaw, 0]} scale={p.scale} />
      ))}
    </group>
  )
}

// --- plots -----------------------------------------------------------------

function Plot({ data, spot, phase }) {
  const mat = useRef()
  const glow = useRef()
  const y = getHeight(spot[0], spot[1]) + 0.08

  useFrame((state) => {
    const t = state.clock.elapsedTime
    const k = 0.5 + 0.5 * Math.sin(t * 2.2 + phase)
    if (mat.current) mat.current.opacity = 0.25 + 0.3 * k
    if (glow.current) glow.current.scale.setScalar(1 + 0.05 * k)
  })

  return (
    <group position={[spot[0], y, spot[1]]}>
      <mesh ref={glow} rotation={[-Math.PI / 2, 0, 0]}>
        <ringGeometry args={[3.2, 3.8, 48]} />
        <meshBasicMaterial
          ref={mat}
          color="#ffd873"
          transparent
          opacity={0.4}
          blending={THREE.AdditiveBlending}
          depthWrite={false}
          side={THREE.DoubleSide}
        />
      </mesh>
      <Html
        position={[0, 2.2, 0]}
        center
        distanceFactor={24}
        zIndexRange={[20, 0]}
        style={{ pointerEvents: 'none', userSelect: 'none' }}
      >
        <div
          style={{
            fontFamily: 'system-ui, sans-serif',
            fontSize: 13,
            fontWeight: 700,
            letterSpacing: '0.06em',
            color: '#ffe6a3',
            whiteSpace: 'nowrap',
            textAlign: 'center',
            textShadow: '0 0 6px #000, 0 1px 3px #000',
          }}
        >
          <div>{data.name}</div>
          <div style={{ fontSize: 11, fontWeight: 600, color: '#f0d9a8' }}>{costLabel(data.cost)}</div>
        </div>
      </Html>
    </group>
  )
}

// --- citizens --------------------------------------------------------------

function Citizen({ index }) {
  const group = useRef()
  const clip = useRef('Idle')
  const [cx, cz] = useMemo(() => placePos(KINGDOM.place), [])
  const pond = useMemo(() => placePos('pond'), [])
  const rng = useMemo(() => seededRandom(0xc1712e + index * 7919), [index])

  const pick = (s) => {
    for (let i = 0; i < 24; i++) {
      const a = rng() * TAU
      const r = 5 + rng() * (CITIZEN_RADIUS - 5)
      const x = cx + Math.cos(a) * r
      const z = cz + Math.sin(a) * r
      if (Math.hypot(x - pond[0], z - pond[1]) > POND_CLEAR) {
        s.tx = x
        s.tz = z
        return
      }
    }
    s.tx = cx
    s.tz = cz
  }

  const state = useRef(null)
  if (!state.current) {
    const s = { x: cx, z: cz, tx: cx, tz: cz, wait: 0, yaw: 0 }
    for (let i = 0; i < 24; i++) {
      const a = rng() * TAU
      const r = 5 + rng() * (CITIZEN_RADIUS - 5)
      const x = cx + Math.cos(a) * r
      const z = cz + Math.sin(a) * r
      if (Math.hypot(x - pond[0], z - pond[1]) > POND_CLEAR) {
        s.x = x
        s.z = z
        break
      }
    }
    pick(s)
    s.yaw = Math.atan2(s.tx - s.x, s.tz - s.z)
    state.current = s
  }

  useFrame((_, dt) => {
    const g = group.current
    const s = state.current
    if (!g) return
    const step = Math.min(dt, 0.1)

    if (s.wait > 0) {
      s.wait -= step
      clip.current = 'Idle'
      if (s.wait <= 0) pick(s)
    } else {
      const dx = s.tx - s.x
      const dz = s.tz - s.z
      const d = Math.hypot(dx, dz)
      if (d < 0.25) {
        s.wait = 2 + rng() * 4
        clip.current = 'Idle'
      } else {
        const move = Math.min(d, WALK_SPEED * step)
        s.x += (dx / d) * move
        s.z += (dz / d) * move
        s.yaw = Math.atan2(dx, dz)
        clip.current = 'Walk'
      }
    }

    let diff = s.yaw - g.rotation.y
    diff = Math.atan2(Math.sin(diff), Math.cos(diff))
    g.rotation.y += diff * Math.min(1, step * 6)
    g.position.set(s.x, getHeight(s.x, s.z), s.z)
  })

  const lyra = index % 2 === 0
  const tint = lyra ? LYRA_TINTS[(index >> 1) % LYRA_TINTS.length] : WORKER_TINTS[(index >> 1) % WORKER_TINTS.length]
  const s = state.current

  return (
    <group ref={group} position={[s.x, getHeight(s.x, s.z), s.z]} rotation={[0, s.yaw, 0]}>
      <Suspense fallback={null}>
        <CreatureModel
          url="/models/characters/lyra.glb"
          height={lyra ? 1.55 : 1.68}
          tint={tint}
          clipRef={clip}
        />
      </Suspense>
    </group>
  )
}

// --- main kingdom ----------------------------------------------------------

export default function Kingdom() {
  const templates = usePropTemplates()
  const built = useGame((s) => s.built)
  const questIndex = useGame((s) => s.questIndex)
  const population = useGame((s) => s.population())

  // Buildings present on mount (a loaded save) appear at full size.
  const seen = useRef(new Set(Object.keys(built)))
  const prod = useRef({})

  const builtKeys = useMemo(() => Object.keys(BUILDINGS).filter((k) => built[k]), [built])
  const plotKeys = useMemo(
    () => Object.keys(BUILDINGS).filter((k) => !built[k] && plotOpen(k, questIndex)),
    [built, questIndex],
  )

  const buildings = useMemo(
    () =>
      builtKeys.map((key) => {
        const data = BUILDINGS[key]
        const [bx, bz] = plotSpot(key)
        const bYaw = data.face === 'center' ? Math.atan2(-data.at[0], -data.at[1]) : (data.face ?? 0) * DEG
        const c = Math.cos(bYaw)
        const s = Math.sin(bYaw)
        const pieces = data.pieces.map((p, i) => {
          const tpl = templates[p.prop]
          if (!tpl) throw new Error(`Building ${key}: unknown prop "${p.prop}"`)
          const x = bx + c * p.at[0] + s * p.at[1]
          const z = bz - s * p.at[0] + c * p.at[1]
          const yaw = bYaw + (typeof p.face === 'number' ? p.face * DEG : 0)
          const k = p.scale ?? 1
          const scale = tpl.scale * k
          const y = getHeight(x, z) - 0.12
          const [lx, ly, lz] = tpl.center
          return {
            key: `${key}-${i}`,
            object: tpl.scene.clone(true),
            pos: [x, y + tpl.baseY * k, z],
            yaw,
            scale,
            def: tpl.def,
            box: {
              pos: [x + (c * lx + s * lz) * k, y + ly * k, z + (-s * lx + c * lz) * k],
              half: tpl.half.map((v, j) => v * k * (j === 1 ? 1 : tpl.def.inset ?? 0.85)),
            },
          }
        })
        return { key, data, pieces }
      }),
    [builtKeys, templates],
  )

  const solids = useMemo(
    () => buildings.flatMap((b) => b.pieces.filter((p) => p.def.collider === 'box')),
    [buildings],
  )

  // Camera occluders for every standing building.
  useEffect(() => {
    const shapes = buildings
      .flatMap((b) => b.pieces)
      .filter((p) => p.def.occlude)
      .map((p) => addBox(p.box.pos[0], p.box.pos[1], p.box.pos[2], p.box.half[0], p.box.half[1], p.box.half[2], p.yaw))
    return () => removeShapes(shapes)
  }, [buildings])

  // Production: +N resources every `every` seconds while playing.
  useFrame((_, dt) => {
    if (useGame.getState().phase !== 'playing') return
    for (const key of builtKeys) {
      const b = BUILDINGS[key]
      if (!b.produce || !b.every) continue
      let t = (prod.current[key] ?? 0) + dt
      while (t >= b.every) {
        useGame.getState().addResources(b.produce)
        t -= b.every
      }
      prod.current[key] = t
    }
  })

  const founded = !!built[KINGDOM.founded]
  const n = founded ? Math.min(population, 10) : 0

  return (
    <>
      <Suspense fallback={null}>
        {buildings.map((b) => (
          <Building key={b.key} entry={b} animate={!seen.current.has(b.key)} />
        ))}
      </Suspense>

      {plotKeys.map((key, i) => (
        <Plot key={key} data={BUILDINGS[key]} spot={plotSpot(key)} phase={i * 1.37} />
      ))}

      <RigidBody type="fixed" colliders={false} friction={1}>
        {solids.map((p) => (
          <CuboidCollider key={p.key} args={p.box.half} position={p.box.pos} rotation={[0, p.yaw, 0]} />
        ))}
      </RigidBody>

      <Suspense fallback={null}>
        {Array.from({ length: n }, (_, i) => (
          <Citizen key={i} index={i} />
        ))}
      </Suspense>
    </>
  )
}
