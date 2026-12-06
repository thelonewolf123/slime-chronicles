import { useCallback, useMemo, useRef, useState } from 'react'
import { useFrame } from '@react-three/fiber'
import { Html, useKeyboardControls } from '@react-three/drei'
import * as THREE from 'three'
import { shared, useGame } from './store'
import { CHAPTER } from './storyData'
import { LANDMARKS, WIND_CRYSTALS, getHeight } from './worldgen'

// ---------------------------------------------------------------------------
// Story layer: quest NPCs, devourable collectibles, the objective light beam
// and the F-key interaction router. All per-frame work reads the store with
// getState() so it never re-renders React.
// ---------------------------------------------------------------------------

const TAU = Math.PI * 2

// 7 glowmoss clumps in a ring 15..20 units around Glimmer Pond.
const GLOWMOSS = Array.from({ length: 7 }, (_, i) => {
  const a = (i / 7) * TAU + 0.55
  const r = 15 + ((i * 0.6180339887) % 1) * 5
  const x = LANDMARKS.pond[0] + Math.cos(a) * r
  const z = LANDMARKS.pond[1] + Math.sin(a) * r
  return {
    id: `glowmoss-${i}`,
    kind: 'glowmoss',
    x,
    z,
    y: getHeight(x, z),
    rot: i * 1.37,
    phase: i * 0.9,
    lit: i === 0 || i === 4,
  }
})

const CRYSTALS = WIND_CRYSTALS.map(([x, z], i) => ({
  id: `windcrystal-${i}`,
  kind: 'windcrystal',
  x,
  z,
  y: getHeight(x, z),
  phase: i * 1.9,
}))

const TALK_LINES = {
  lyra: { speaker: 'Lyra', text: 'Emberfall is just east of here!' },
  bram: { speaker: 'Elder Bram', text: 'The winds of Skyreach must return...' },
}

const NPC_DEFS = {
  lyra: {
    id: 'lyra',
    name: 'Lyra',
    fur: '#e07a2a',
    ear: '#c85f18',
    cloak: '#3f7a4a',
    label: '#ffc98a',
    bow: true,
  },
  bram: {
    id: 'bram',
    name: 'Elder Bram',
    fur: '#d8d4cb',
    ear: '#b5afa4',
    cloak: '#6b4c8a',
    label: '#e3d2ff',
    staff: true,
  },
}

// Lyra appears for the ambush (index 3) and stays at the forest edge through
// the talk quest, then relocates to Emberfall. Bram is always in the village.
function npcSpot(id, questIndex) {
  if (id === 'lyra') {
    if (questIndex >= 6) return [LANDMARKS.village[0] - 6, LANDMARKS.village[1] + 8]
    if (questIndex >= 3) return [LANDMARKS.forestEdge[0] + 6, LANDMARKS.forestEdge[1] + 4]
    return null
  }
  return [LANDMARKS.village[0], LANDMARKS.village[1] - 10]
}

// --- fox-folk built from primitives ---------------------------------------

function FoxFolk({ def, x, z }) {
  const group = useRef()
  const baseY = useMemo(() => getHeight(x, z), [x, z])
  const yawOffset = def.id === 'bram' ? 0.5 : -0.4

  useFrame((state, dt) => {
    const g = group.current
    if (!g) return
    const t = state.clock.elapsedTime
    g.position.y = baseY + Math.sin(t * 1.6 + (def.id === 'bram' ? 1.1 : 0)) * 0.045

    const dx = shared.playerPos.x - x
    const dz = shared.playerPos.z - z
    const target = Math.hypot(dx, dz) < 10 ? Math.atan2(dx, dz) : g.rotation.y
    let diff = target - g.rotation.y
    diff = Math.atan2(Math.sin(diff), Math.cos(diff))
    g.rotation.y += diff * Math.min(1, dt * 7)
  })

  return (
    <group ref={group} position={[x, baseY, z]} rotation={[0, yawOffset, 0]}>
      {/* robe */}
      <mesh castShadow receiveShadow position={[0, 0.58, 0]}>
        <coneGeometry args={[0.44, 1.16, 7]} />
        <meshStandardMaterial color={def.cloak} roughness={0.92} flatShading />
      </mesh>
      {/* shoulders / chest fur */}
      <mesh castShadow position={[0, 1.12, 0]}>
        <sphereGeometry args={[0.3, 10, 8]} />
        <meshStandardMaterial color={def.fur} roughness={0.9} flatShading />
      </mesh>
      {/* head */}
      <mesh castShadow position={[0, 1.5, 0.02]}>
        <icosahedronGeometry args={[0.3, 0]} />
        <meshStandardMaterial color={def.fur} roughness={0.88} flatShading />
      </mesh>
      {/* snout */}
      <mesh castShadow position={[0, 1.42, 0.27]} rotation={[Math.PI / 2, 0, 0]}>
        <coneGeometry args={[0.13, 0.3, 6]} />
        <meshStandardMaterial color="#f2e7d8" roughness={0.9} flatShading />
      </mesh>
      <mesh position={[0, 1.41, 0.43]}>
        <sphereGeometry args={[0.045, 6, 6]} />
        <meshStandardMaterial color="#241d1a" roughness={0.5} />
      </mesh>
      {/* eyes */}
      <mesh position={[-0.12, 1.56, 0.25]}>
        <sphereGeometry args={[0.038, 6, 6]} />
        <meshStandardMaterial color="#191411" />
      </mesh>
      <mesh position={[0.12, 1.56, 0.25]}>
        <sphereGeometry args={[0.038, 6, 6]} />
        <meshStandardMaterial color="#191411" />
      </mesh>
      {/* ears */}
      <mesh castShadow position={[-0.16, 1.8, -0.02]} rotation={[0, 0, 0.2]}>
        <coneGeometry args={[0.095, 0.34, 4]} />
        <meshStandardMaterial color={def.ear} roughness={0.85} flatShading />
      </mesh>
      <mesh castShadow position={[0.16, 1.8, -0.02]} rotation={[0, 0, -0.2]}>
        <coneGeometry args={[0.095, 0.34, 4]} />
        <meshStandardMaterial color={def.ear} roughness={0.85} flatShading />
      </mesh>
      {/* tail */}
      <mesh castShadow position={[0.03, 0.76, -0.36]} rotation={[0.95, 0, 0.15]}>
        <capsuleGeometry args={[0.12, 0.5, 4, 8]} />
        <meshStandardMaterial color={def.ear} roughness={0.9} flatShading />
      </mesh>
      <mesh position={[0.03, 0.42, -0.54]}>
        <sphereGeometry args={[0.13, 8, 6]} />
        <meshStandardMaterial color="#f4ead9" roughness={0.9} flatShading />
      </mesh>

      {def.bow && (
        <group position={[0, 1.02, -0.3]} rotation={[0, 0, 0.55]}>
          <mesh castShadow>
            <torusGeometry args={[0.44, 0.028, 5, 14, Math.PI]} />
            <meshStandardMaterial color="#6b4a2a" roughness={0.7} />
          </mesh>
          <mesh rotation={[0, 0, Math.PI / 2]}>
            <cylinderGeometry args={[0.008, 0.008, 0.86, 4]} />
            <meshStandardMaterial color="#e9e2cf" roughness={0.6} />
          </mesh>
        </group>
      )}

      {def.staff && (
        <group position={[0.44, 0, 0.12]} rotation={[0.06, 0, -0.1]}>
          <mesh castShadow position={[0, 0.92, 0]}>
            <cylinderGeometry args={[0.035, 0.05, 1.75, 6]} />
            <meshStandardMaterial color="#5b4026" roughness={0.85} flatShading />
          </mesh>
          <mesh position={[0, 1.84, 0]}>
            <icosahedronGeometry args={[0.12, 0]} />
            <meshStandardMaterial
              color="#ffd27d"
              emissive="#ffb347"
              emissiveIntensity={1.6}
              roughness={0.3}
              flatShading
            />
          </mesh>
          <pointLight position={[0, 1.84, 0]} color="#ffc46b" intensity={5} distance={7} decay={2} />
        </group>
      )}

      {/* name label */}
      <Html
        position={[0, 2.28, 0]}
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
            color: def.label,
            whiteSpace: 'nowrap',
            textShadow: '0 0 6px #000, 0 1px 3px #000',
          }}
        >
          {def.name}
        </div>
      </Html>
    </group>
  )
}

// --- devourables ----------------------------------------------------------

function Glowmoss({ data, suckRef, onGone }) {
  const group = useRef()
  const shrooms = [
    [-0.17, 0.04, 0.2, 0.17],
    [0.16, -0.06, 0.15, 0.13],
    [0.01, 0.15, 0.26, 0.1],
  ]

  useFrame((state, dt) => {
    const g = group.current
    if (!g) return
    const suck = suckRef.current[data.id]
    if (suck) {
      suck.t += dt
      const k = Math.min(1, suck.t / 0.3)
      const p = shared.playerPos
      g.position.set(data.x + (p.x - data.x) * k, data.y + (p.y - data.y) * k, data.z + (p.z - data.z) * k)
      g.scale.setScalar(Math.max(0.001, 1 - k * 0.97))
      if (k >= 1) {
        delete suckRef.current[data.id]
        onGone(data.id)
      }
      return
    }
    const b = 1 + Math.sin(state.clock.elapsedTime * 1.7 + data.phase) * 0.05
    g.scale.setScalar(b)
  })

  return (
    <group ref={group} position={[data.x, data.y, data.z]} rotation={[0, data.rot, 0]}>
      {/* moss clump base */}
      <mesh castShadow receiveShadow position={[0, 0.04, 0]}>
        <icosahedronGeometry args={[0.34, 0]} />
        <meshStandardMaterial
          color="#2f7a4a"
          emissive="#7dffb0"
          emissiveIntensity={0.9}
          roughness={0.8}
          flatShading
        />
      </mesh>
      {shrooms.map(([sx, sz, h, r], i) => (
        <group key={i} position={[sx, 0, sz]}>
          <mesh castShadow position={[0, h * 0.5, 0]}>
            <cylinderGeometry args={[r * 0.35, r * 0.45, h, 6]} />
            <meshStandardMaterial color="#d8f5df" roughness={0.7} flatShading />
          </mesh>
          <mesh castShadow position={[0, h, 0]} scale={[1, 0.55, 1]}>
            <sphereGeometry args={[r, 8, 6]} />
            <meshStandardMaterial
              color="#7dffb0"
              emissive="#7dffb0"
              emissiveIntensity={1.5}
              roughness={0.45}
              flatShading
            />
          </mesh>
        </group>
      ))}
      {data.lit && <pointLight position={[0, 0.5, 0]} color="#7dffb0" intensity={7} distance={7} decay={2} />}
    </group>
  )
}

function WindCrystal({ data, suckRef, onGone }) {
  const group = useRef()

  useFrame((state, dt) => {
    const g = group.current
    if (!g) return
    const baseY = data.y + 1.5
    const suck = suckRef.current[data.id]
    if (suck) {
      suck.t += dt
      const k = Math.min(1, suck.t / 0.3)
      const p = shared.playerPos
      g.position.set(data.x + (p.x - data.x) * k, baseY + (p.y - baseY) * k, data.z + (p.z - data.z) * k)
      g.scale.setScalar(Math.max(0.001, 1 - k * 0.97))
      if (k >= 1) {
        delete suckRef.current[data.id]
        onGone(data.id)
      }
      return
    }
    g.rotation.y += dt * 0.9
    g.position.y = baseY + Math.sin(state.clock.elapsedTime * 1.5 + data.phase) * 0.16
  })

  return (
    <group ref={group} position={[data.x, data.y + 1.5, data.z]}>
      <mesh castShadow>
        <octahedronGeometry args={[0.5, 0]} />
        <meshStandardMaterial
          color="#9fffe0"
          emissive="#9fffe0"
          emissiveIntensity={1.7}
          roughness={0.15}
          metalness={0.1}
          transparent
          opacity={0.95}
          flatShading
        />
      </mesh>
      <mesh scale={0.45}>
        <octahedronGeometry args={[0.5, 0]} />
        <meshBasicMaterial color="#e8fff6" transparent opacity={0.55} />
      </mesh>
      <pointLight color="#9fffe0" intensity={9} distance={12} decay={2} />
    </group>
  )
}

// --- quest marker ---------------------------------------------------------

function markerSpot(quest, playerPos, eaten) {
  if (!quest) return null
  if (quest.type === 'reach') {
    const spot = LANDMARKS[quest.target]
    return spot ? [spot[0], spot[1]] : null
  }
  if (quest.type === 'devour') {
    if (quest.target === 'glowmoss') return LANDMARKS.pond
    let best = null
    let bestD = Infinity
    for (const c of CRYSTALS) {
      if (eaten.has(c.id)) continue
      const d = Math.hypot(playerPos.x - c.x, playerPos.z - c.z)
      if (d < bestD) {
        bestD = d
        best = c
      }
    }
    return best ? [best.x, best.z] : LANDMARKS.trailhead
  }
  if (quest.type === 'talk') {
    const spot = npcSpot(quest.target, CHAPTER.quests.indexOf(quest))
    return spot
  }
  if (quest.type === 'kill') {
    const spot = LANDMARKS[quest.spawns?.[0]?.at] ?? LANDMARKS.meadow
    return spot
  }
  return null
}

// --- main story component -------------------------------------------------

export default function Story() {
  const questIndex = useGame((s) => s.questIndex)
  const quest = CHAPTER.quests[questIndex] ?? null

  const [gone, setGone] = useState(() => new Set())
  const eatenRef = useRef(new Set())
  const suckRef = useRef({})

  const [subscribeControls, getControls] = useKeyboardControls()
  void subscribeControls
  const prevInteract = useRef(false)
  const reachFired = useRef(-1)

  const beam = useRef()
  const beamMat = useRef()
  const ringMat = useRef()
  const ring = useRef()

  const handleGone = useCallback((id) => {
    setGone((prev) => {
      if (prev.has(id)) return prev
      const next = new Set(prev)
      next.add(id)
      return next
    })
  }, [])

  const npcs = useMemo(() => {
    const list = []
    for (const id of ['lyra', 'bram']) {
      const spot = npcSpot(id, questIndex)
      if (!spot) continue
      list.push({ ...NPC_DEFS[id], x: spot[0], z: spot[1], y: getHeight(spot[0], spot[1]) })
    }
    return list
  }, [questIndex])

  useFrame((state, dt) => {
    const t = state.clock.elapsedTime
    const g = useGame.getState()
    const phase = g.phase

    // --- objective beam --------------------------------------------------
    if (beam.current) {
      const spot = markerSpot(CHAPTER.quests[g.questIndex] ?? null, shared.playerPos, eatenRef.current)
      shared.questTarget = spot
      if (spot) {
        beam.current.visible = true
        beam.current.position.set(spot[0], getHeight(spot[0], spot[1]), spot[1])
        if (beamMat.current) beamMat.current.opacity = 0.12 + 0.07 * (0.5 + 0.5 * Math.sin(t * 2.4))
        if (ringMat.current) ringMat.current.opacity = 0.22 + 0.16 * (0.5 + 0.5 * Math.sin(t * 2.4 + 1))
        if (ring.current) {
          const s = 1 + 0.12 * Math.sin(t * 2.4)
          ring.current.scale.setScalar(s)
        }
      } else {
        beam.current.visible = false
      }
    }

    // --- reach quests ----------------------------------------------------
    const q = CHAPTER.quests[g.questIndex] ?? null
    if (phase === 'playing' && q && q.type === 'reach' && reachFired.current !== g.questIndex) {
      const spot = LANDMARKS[q.target]
      if (spot) {
        const d = Math.hypot(shared.playerPos.x - spot[0], shared.playerPos.z - spot[1])
        if (d < q.radius) {
          reachFired.current = g.questIndex
          g.progress('reach', q.target)
        }
      }
    }

    // --- interaction -----------------------------------------------------
    const controls = getControls ? getControls() : null
    const fDown = !!controls?.interact

    if (phase !== 'playing') {
      g.setInteractHint('')
      prevInteract.current = fDown
      return
    }

    let best = null
    let bestD = Infinity

    if (g.questIndex <= 1) {
      for (const m of GLOWMOSS) {
        if (eatenRef.current.has(m.id)) continue
        const d = Math.hypot(shared.playerPos.x - m.x, shared.playerPos.z - m.z)
        if (d < 3.5 && d < bestD) {
          bestD = d
          best = { type: 'devour', kind: 'glowmoss', id: m.id, hint: '[F] Devour Glowmoss' }
        }
      }
    }

    for (const c of CRYSTALS) {
      if (eatenRef.current.has(c.id)) continue
      const d = Math.hypot(shared.playerPos.x - c.x, shared.playerPos.z - c.z)
      if (d < 3.5 && d < bestD) {
        bestD = d
        best = { type: 'devour', kind: 'windcrystal', id: c.id, hint: '[F] Devour Wind Crystal' }
      }
    }

    for (const n of npcs) {
      const d = Math.hypot(shared.playerPos.x - n.x, shared.playerPos.z - n.z)
      if (d < 4 && d < bestD) {
        bestD = d
        best = { type: 'talk', id: n.id, hint: `[F] Talk to ${n.name}` }
      }
    }

    g.setInteractHint(best ? best.hint : '')

    const pressed = fDown && !prevInteract.current
    prevInteract.current = fDown

    if (pressed && best) {
      if (best.type === 'devour') {
        const allowed = q && q.type === 'devour' && q.target === best.kind
        if (!allowed) {
          g.showToast('Echo: Not now.')
        } else {
          eatenRef.current.add(best.id)
          suckRef.current[best.id] = { t: 0 }
          g.progress('devour', best.kind)
        }
      } else if (best.type === 'talk') {
        if (q && q.type === 'talk' && q.target === best.id) {
          g.progress('talk', best.id)
        } else {
          const line = TALK_LINES[best.id]
          if (line) g.openDialogue([line])
        }
      }
    }
  })

  return (
    <>
      {/* quest light beam */}
      {quest && (
        <group ref={beam}>
          <mesh position={[0, 30, 0]}>
            <cylinderGeometry args={[1.2, 1.2, 60, 18, 1, true]} />
            <meshBasicMaterial
              ref={beamMat}
              color="#ffd873"
              transparent
              opacity={0.16}
              blending={THREE.AdditiveBlending}
              depthWrite={false}
              side={THREE.DoubleSide}
            />
          </mesh>
          <mesh ref={ring} position={[0, 0.1, 0]} rotation={[-Math.PI / 2, 0, 0]}>
            <ringGeometry args={[1.0, 1.8, 32]} />
            <meshBasicMaterial
              ref={ringMat}
              color="#ffe6a3"
              transparent
              opacity={0.35}
              blending={THREE.AdditiveBlending}
              depthWrite={false}
              side={THREE.DoubleSide}
            />
          </mesh>
        </group>
      )}

      {/* NPCs */}
      {npcs.map((n) => (
        <FoxFolk key={n.id} def={n} x={n.x} z={n.z} />
      ))}

      {/* glowmoss: only early in the chapter */}
      {questIndex <= 1 &&
        GLOWMOSS.map(
          (m) => !gone.has(m.id) && <Glowmoss key={m.id} data={m} suckRef={suckRef} onGone={handleGone} />
        )}

      {/* wind crystals */}
      {CRYSTALS.map(
        (c) => !gone.has(c.id) && <WindCrystal key={c.id} data={c} suckRef={suckRef} onGone={handleGone} />
      )}
    </>
  )
}
