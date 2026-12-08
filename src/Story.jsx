import { useCallback, useMemo, useRef, useState } from 'react'
import { useFrame } from '@react-three/fiber'
import { Html, useGLTF, useKeyboardControls } from '@react-three/drei'
import * as THREE from 'three'
import { shared, useGame } from './store'
import { BUILDINGS, COLLECTIBLES, FORM_RULES, NPCS, QUESTS, RESOURCES, questIndexOf } from './story/index'
import { plotSpot, plotOpen } from './Kingdom'
import { PLACES, placePos } from './world/places'
import { getHeight } from './worldgen'
import CreatureModel from './CreatureModel'

// ---------------------------------------------------------------------------
// Story layer: quest NPCs, devourable pickups, the objective light beam and
// the F-key interaction router. Everything is driven by the registries in
// src/story (NPCS, COLLECTIBLES, QUESTS); nothing here names a character,
// item or quest. All per-frame work reads the store with getState() so it
// never re-renders React.
// ---------------------------------------------------------------------------

Object.values(NPCS).forEach((n) => useGLTF.preload(n.model.url))

// Every pickup in the world, flattened: { id, kind, x, y, z, rot, phase }
const PICKUPS = Object.entries(COLLECTIBLES).flatMap(([kind, def]) =>
  def.spots.map(([x, z], i) => ({ id: `${kind}-${i}`, kind, x, z, y: getHeight(x, z), rot: i * 1.37, phase: i * 0.9 })),
)

// Last quest index that devours each kind: pickups vanish once it is over.
const LAST_DEVOUR = {}
QUESTS.forEach((q, i) => {
  if (q.type === 'devour') LAST_DEVOUR[q.target] = i
})

// NPC appearance schedule resolved to quest indices once (throws on typos).
const NPC_SCHEDULE = Object.entries(NPCS).map(([id, def]) => ({
  id,
  def: { ...def, id },
  steps: def.appears.map((a) => ({ from: questIndexOf(a.from), pos: placePos(a.at, a.offset), line: a.line })),
}))

/** Where NPC `id` stands at quest index `qi`, or null if not in the world yet. */
function npcSpot(id, qi) {
  const entry = NPC_SCHEDULE.find((n) => n.id === id)
  let spot = null
  for (const s of entry?.steps ?? []) if (qi >= s.from) spot = s.pos
  return spot
}

/** What NPC `id` says at quest index `qi`: the newest scheduled line, else their default. */
function npcLine(id, qi) {
  const entry = NPC_SCHEDULE.find((n) => n.id === id)
  let line = null
  for (const s of entry?.steps ?? []) if (qi >= s.from && s.line) line = s.line
  return line ?? NPCS[id].line
}

/** "40 Timber, 10 Stone" for a cost object, or "free" for none. */
function costText(cost) {
  const parts = Object.keys(cost ?? {}).map((k) => `${cost[k]} ${RESOURCES[k].name}`)
  return parts.length ? parts.join(', ') : 'free'
}

/** "12 Timber, 30 Stone" for only the resources the player is short of. */
function missingText(g, cost) {
  const parts = []
  for (const k of Object.keys(cost ?? {})) {
    const missing = cost[k] - (g.resources[k] ?? 0)
    if (missing > 0) parts.push(`${missing} ${RESOURCES[k].name}`)
  }
  return parts.join(', ')
}

// --- quest NPCs (animated Quaternius characters) ---------------------------

function NpcCharacter({ def, x, z }) {
  const group = useRef()
  const clip = useRef('Idle')
  const label = useRef()
  const baseY = useMemo(() => getHeight(x, z), [x, z])

  useFrame((state, dt) => {
    const g = group.current
    if (!g) return
    g.position.y = baseY
    // Hide the name tag while the camera is passing through the character.
    if (label.current) {
      const cd = state.camera.position.distanceTo(g.position)
      label.current.style.opacity = String(Math.min(1, Math.max(0, (cd - 3) / 2)))
    }

    const dx = shared.playerPos.x - x
    const dz = shared.playerPos.z - z
    const d = Math.hypot(dx, dz)

    clip.current = d < 6 ? def.greet ?? ['Idle'] : ['Idle']

    const target = d < 10 ? Math.atan2(dx, dz) : g.rotation.y
    let diff = target - g.rotation.y
    diff = Math.atan2(Math.sin(diff), Math.cos(diff))
    g.rotation.y += diff * Math.min(1, dt * 7)
  })

  return (
    <group ref={group} position={[x, baseY, z]} rotation={[0, def.yaw ?? 0, 0]}>
      <CreatureModel url={def.model.url} height={def.model.height} tint={def.model.tint} clipRef={clip} />

      {/* name label */}
      <Html
        position={[0, def.model.height + 0.45, 0]}
        center
        distanceFactor={24}
        zIndexRange={[20, 0]}
        style={{ pointerEvents: 'none', userSelect: 'none' }}
      >
        <div
          ref={label}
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

const LOOKS = { moss: Glowmoss, crystal: Crystal }

function Glowmoss({ data, color, suckRef, onGone }) {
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
          emissive={color}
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
              color={color}
              emissive={color}
              emissiveIntensity={1.5}
              roughness={0.45}
              flatShading
            />
          </mesh>
        </group>
      ))}
    </group>
  )
}

function Crystal({ data, color, suckRef, onGone }) {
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
          color={color}
          emissive={color}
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
    </group>
  )
}

// --- quest marker ---------------------------------------------------------

function markerSpot(quest, qi, playerPos, eaten) {
  if (!quest) return null
  switch (quest.type) {
    case 'reach':
      return PLACES[quest.target]?.at ?? null
    case 'devour': {
      // Nearest pickup still uneaten, else the area hint.
      let best = null
      let bestD = Infinity
      for (const p of PICKUPS) {
        if (p.kind !== quest.target || eaten.has(p.id)) continue
        const d = Math.hypot(playerPos.x - p.x, playerPos.z - p.z)
        if (d < bestD) {
          bestD = d
          best = [p.x, p.z]
        }
      }
      const def = COLLECTIBLES[quest.target]
      const hint = def?.hint
      // Clusters (glowmoss round the pond) point at their area until you're
      // close. Spread-out pickups (wind crystals up a trail) always point at
      // the nearest one, or the beacon would sit on an empty trailhead.
      if (best && hint && def.cluster && bestD > 40) return PLACES[hint].at
      return best ?? (hint ? PLACES[hint].at : null)
    }
    case 'talk':
      return npcSpot(quest.target, qi)
    case 'kill':
      return PLACES[quest.spawns?.[0]?.at]?.at ?? null
    case 'build':
      return BUILDINGS[quest.target] ? plotSpot(quest.target) : null
    default:
      return null
  }
}

// --- main story component -------------------------------------------------

export default function Story() {
  const questIndex = useGame((s) => s.questIndex)
  const quest = QUESTS[questIndex] ?? null

  const [gone, setGone] = useState(() => new Set())
  const eatenRef = useRef(new Set())
  const suckRef = useRef({})

  const [, getControls] = useKeyboardControls()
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

  const npcs = useMemo(
    () =>
      NPC_SCHEDULE.flatMap(({ id, def }) => {
        const spot = npcSpot(id, questIndex)
        return spot ? [{ ...def, x: spot[0], z: spot[1] }] : []
      }),
    [questIndex],
  )

  // Pickups whose devour quests are not over yet.
  const pickups = useMemo(
    () => PICKUPS.filter((p) => (LAST_DEVOUR[p.kind] ?? -1) >= questIndex),
    [questIndex],
  )

  useFrame((state) => {
    const t = state.clock.elapsedTime
    const g = useGame.getState()
    const phase = g.phase
    const q = QUESTS[g.questIndex] ?? null

    // --- objective beam --------------------------------------------------
    if (beam.current) {
      const spot = markerSpot(q, g.questIndex, shared.playerPos, eatenRef.current)
      shared.questTarget = spot
      if (spot) {
        beam.current.visible = true
        beam.current.position.set(spot[0], getHeight(spot[0], spot[1]), spot[1])
        // Fade the pillar out as the camera nears it: up close the additive
        // cylinder would wash the whole screen gold.
        const camD = Math.hypot(state.camera.position.x - spot[0], state.camera.position.z - spot[1])
        const near = Math.min(1, Math.max(0, (camD - 3) / 9))
        if (beamMat.current) beamMat.current.opacity = (0.12 + 0.07 * (0.5 + 0.5 * Math.sin(t * 2.4))) * near
        if (ringMat.current) ringMat.current.opacity = 0.22 + 0.16 * (0.5 + 0.5 * Math.sin(t * 2.4 + 1))
        if (ring.current) ring.current.scale.setScalar(1 + 0.12 * Math.sin(t * 2.4))
      } else {
        beam.current.visible = false
      }
    } else {
      shared.questTarget = null
    }

    // --- reach quests ----------------------------------------------------
    if (phase === 'playing' && q && q.type === 'reach' && reachFired.current !== g.questIndex) {
      const spot = PLACES[q.target]?.at
      if (spot && Math.hypot(shared.playerPos.x - spot[0], shared.playerPos.z - spot[1]) < q.radius) {
        reachFired.current = g.questIndex
        g.progress('reach', q.target)
      }
    }

    // --- build quests ----------------------------------------------------
    // A building may already stand (built earlier); the quest then completes
    // on the first frame it runs. progress() switches to dialogue, so once.
    if (phase === 'playing' && q && q.type === 'build' && g.built[q.target]) {
      g.progress('build', q.target)
    }

    // --- interaction -----------------------------------------------------
    const fDown = !!getControls?.()?.interact
    if (phase !== 'playing') {
      g.setInteractHint('')
      // Treat F as held through the dialogue: the press that closes a dialogue
      // must be released before it can start a new interaction.
      prevInteract.current = true
      return
    }

    let best = null
    let bestD = Infinity
    for (const p of pickups) {
      if (eatenRef.current.has(p.id)) continue
      const d = Math.hypot(shared.playerPos.x - p.x, shared.playerPos.z - p.z)
      if (d < 3.5 && d < bestD) {
        bestD = d
        best = { type: 'devour', kind: p.kind, id: p.id, hint: `[F] Devour ${COLLECTIBLES[p.kind].name}` }
      }
    }
    for (const n of npcs) {
      const d = Math.hypot(shared.playerPos.x - n.x, shared.playerPos.z - n.z)
      if (d < 4 && d < bestD) {
        bestD = d
        best = { type: 'talk', id: n.id, hint: `[F] Talk to ${n.name}` }
      }
    }
    for (const key of Object.keys(BUILDINGS)) {
      if (g.built[key] || !plotOpen(key, g.questIndex)) continue
      const b = BUILDINGS[key]
      const [px, pz] = plotSpot(key)
      const d = Math.hypot(shared.playerPos.x - px, shared.playerPos.z - pz)
      if (d < 5 && d < bestD) {
        bestD = d
        const hint = g.canAfford(b.cost) ? `[F] Build ${b.name} (${costText(b.cost)})` : `${b.name}: need ${missingText(g, b.cost)}`
        best = { type: 'build', id: key, hint }
      }
    }

    // --- slime-only interaction ------------------------------------------
    if (FORM_RULES.slimeOnlyInteract && g.form !== 'slime' && best) {
      const verb = best.type === 'talk' ? 'talk' : best.type === 'devour' ? 'devour' : 'build'
      best.hint = `[1] Return to slime form to ${verb}`
    }

    g.setInteractHint(best ? best.hint : '')

    const pressed = fDown && !prevInteract.current
    prevInteract.current = fDown
    if (!pressed || !best) return

    if (FORM_RULES.slimeOnlyInteract && g.form !== 'slime') {
      g.showToast('Only your slime body can do that (press 1)')
      return
    }

    if (best.type === 'build') {
      if (g.build(best.id)) {
        const b = BUILDINGS[best.id]
        const [px, pz] = plotSpot(best.id)
        const [hx, hz] = plotSpot('hearth')
        const dx = hx - px
        const dz = hz - pz
        const len = Math.hypot(dx, dz)
        if (len > 0.001) {
          const hasCollider = b.pieces.some((p) => p.prop !== 'bonfire' && p.prop !== 'torch')
          if (hasCollider) {
            const tx = px + (dx / len) * 9
            const tz = pz + (dz / len) * 9
            shared.savedPos = [tx, getHeight(tx, tz) + 0.5, tz]
            shared.respawnRequested = true
          }
        }
      } else {
        g.showToast('Not enough materials')
      }
      return
    }

    if (best.type === 'devour') {
      if (!(q && q.type === 'devour' && q.target === best.kind)) {
        g.showToast('Echo: Not now.')
        return
      }
      eatenRef.current.add(best.id)
      suckRef.current[best.id] = { t: 0 }
      g.progress('devour', best.kind)
    } else if (q && q.type === 'talk' && q.target === best.id) {
      g.progress('talk', best.id)
    } else {
      const line = npcLine(best.id, g.questIndex)
      if (line) g.openDialogue([line])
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
        <NpcCharacter key={n.id} def={n} x={n.x} z={n.z} />
      ))}

      {/* devourable pickups */}
      {pickups.map((p) => {
        if (gone.has(p.id)) return null
        const def = COLLECTIBLES[p.kind]
        const Look = LOOKS[def.look]
        return <Look key={p.id} data={p} color={def.color} suckRef={suckRef} onGone={handleGone} />
      })}
    </>
  )
}
