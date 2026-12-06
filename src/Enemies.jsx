import { useEffect, useMemo, useRef, useState } from 'react'
import { useFrame } from '@react-three/fiber'
import { Billboard, Html } from '@react-three/drei'
import * as THREE from 'three'
import { useGame, shared } from './store'
import { CHAPTER, ENEMIES } from './storyData'
import { LANDMARKS, getBiome, getHeight, seededRandom } from './worldgen'

// ---------------------------------------------------------------------------
// Enemy roster.  All movement is kinematic: positions are integrated in
// useFrame and the feet are snapped to getHeight(x, z).  No rapier bodies.
// ---------------------------------------------------------------------------

const RADIUS = { mossback: 1.2, thornwolf: 1.1, warden: 3 }
const ATTACK_RANGE = { mossback: 2, thornwolf: 2, warden: 4.5 }
const AGGRO_RANGE = { mossback: 18, thornwolf: 18, warden: 40 }
const LEASH = 45
const HP_BAR_Y = { mossback: 2.35, thornwolf: 2.15, warden: 8.6 }
const BAR_W = 1.2
const HIT_FLASH = 0.15
const RESPAWN_MS = 40000
const SLAM_RADIUS = 6
const SLAM_DAMAGE = 30

let numberSeq = 0

// 14 deterministic boars, 80..300 units out, on grass, clear of Emberfall.
const AMBIENT_HOMES = (() => {
  const rng = seededRandom(0x51ab1e)
  const out = []
  let attempts = 0
  while (out.length < 14 && attempts < 8000) {
    attempts++
    const a = rng() * Math.PI * 2
    const r = 80 + rng() * 220
    const x = Math.cos(a) * r
    const z = Math.sin(a) * r
    if (Math.hypot(x - LANDMARKS.village[0], z - LANDMARKS.village[1]) < 60) continue
    if (Math.hypot(x - LANDMARKS.spawn[0], z - LANDMARKS.spawn[1]) < 40) continue
    if (Math.hypot(x - LANDMARKS.pond[0], z - LANDMARKS.pond[1]) < 32) continue
    if (getBiome(x, z) !== 'grass') continue
    out.push({ x, z })
  }
  return out
})()

function questSpawnList(questIndex) {
  const quest = CHAPTER.quests[questIndex]
  if (!quest || !quest.spawns) return []
  const rng = seededRandom(0x0b0a55 + questIndex * 977)
  const list = []
  for (const spawn of quest.spawns) {
    const at = LANDMARKS[spawn.at] ?? LANDMARKS.spawn
    for (let i = 0; i < spawn.count; i++) {
      let x = at[0]
      let z = at[1]
      if (spawn.type !== 'warden') {
        const a = rng() * Math.PI * 2
        const r = Math.sqrt(rng()) * 12
        x += Math.cos(a) * r
        z += Math.sin(a) * r
      }
      list.push({ id: `quest-${questIndex}-${spawn.at}-${i}`, kind: spawn.type, x, z })
    }
  }
  return list
}

function injectDamageStyle() {
  if (typeof document === 'undefined' || document.getElementById('enemy-dmg-style')) return
  const el = document.createElement('style')
  el.id = 'enemy-dmg-style'
  el.textContent = `
    @keyframes enemyDmgFloat {
      0%   { transform: translateY(8px) scale(0.65); opacity: 0; }
      18%  { transform: translateY(-4px) scale(1.12); opacity: 1; }
      100% { transform: translateY(-46px) scale(1); opacity: 0; }
    }
    .enemy-dmg {
      animation: enemyDmgFloat 0.9s ease-out forwards;
      font-family: system-ui, -apple-system, sans-serif;
      font-weight: 800;
      letter-spacing: 0.02em;
      text-shadow: 0 2px 5px rgba(0, 0, 0, 0.75);
      white-space: nowrap;
    }
  `
  document.head.appendChild(el)
}

// ---------------------------------------------------------------------------
// Manager: ambient boars + the current quest's scripted spawns.
// ---------------------------------------------------------------------------
export default function Enemies() {
  const questIndex = useGame((s) => s.questIndex)
  const questEnemies = useMemo(() => questSpawnList(questIndex), [questIndex])

  useEffect(() => {
    injectDamageStyle()
  }, [])

  return (
    <group>
      {AMBIENT_HOMES.map((home, i) => (
        <Enemy key={`ambient-${i}`} id={`ambient-${i}`} kind="mossback" home={[home.x, home.z]} ambient />
      ))}
      {questEnemies.map((e) => (
        <Enemy key={e.id} id={e.id} kind={e.kind} home={[e.x, e.z]} />
      ))}
    </group>
  )
}

// ---------------------------------------------------------------------------
// One enemy.
// ---------------------------------------------------------------------------
function Enemy({ id, kind, home, ambient = false }) {
  const cfg = ENEMIES[kind]
  const maxHp = cfg.hp
  const radius = RADIUS[kind]
  const attackRange = ATTACK_RANGE[kind]
  const aggroRange = AGGRO_RANGE[kind]

  const group = useRef()
  const visual = useRef()
  const hpBar = useRef()
  const hpFill = useRef()
  const telegraph = useRef()
  const legs = useRef([])
  const arms = useRef([])

  const pos = useRef()
  if (!pos.current) pos.current = new THREE.Vector3(home[0], getHeight(home[0], home[1]), home[1])
  const homeV = useMemo(() => new THREE.Vector3(home[0], 0, home[1]), [home[0], home[1]])
  const wanderTarget = useRef()
  if (!wanderTarget.current) wanderTarget.current = new THREE.Vector3(home[0], 0, home[1])
  const kb = useRef()
  if (!kb.current) kb.current = new THREE.Vector3()
  const telegraphPos = useRef()
  if (!telegraphPos.current) telegraphPos.current = new THREE.Vector3()

  const hp = useRef(maxHp)
  const alive = useRef(true)
  const flash = useRef(0)
  const deathT = useRef(-1)
  const respawnAt = useRef(0)
  const wanderTimer = useRef(Math.random() * 3)
  const attackCooldown = useRef(0)
  const windup = useRef(0)
  const aggro = useRef(false)
  const yaw = useRef(0)
  const walkPhase = useRef(0)
  const armSwing = useRef(0)
  const slamTimer = useRef(6)
  const telegraphT = useRef(0)
  const bossClock = useRef(0)
  const glowOn = useRef(false)
  const mounted = useRef(true)
  const entryRef = useRef(null)
  const takeDamageRef = useRef(null)

  const [numbers, setNumbers] = useState([])

  // --- materials ----------------------------------------------------------
  const mats = useMemo(() => {
    const mk = (color, extra = {}) =>
      new THREE.MeshStandardMaterial({
        color,
        roughness: 0.92,
        metalness: 0.04,
        transparent: true,
        opacity: 1,
        ...extra,
      })
    if (kind === 'mossback') {
      return {
        body: mk('#5c6933'),
        moss: mk('#7fa03f', { roughness: 1 }),
        snout: mk('#49542a'),
        tusk: mk('#efe6cf', { roughness: 0.6 }),
        leg: mk('#454f27'),
        eye: mk('#120d05'),
      }
    }
    if (kind === 'thornwolf') {
      return {
        body: mk('#3b2c4f'),
        accent: mk('#5a4275'),
        thorn: mk('#2a1e38'),
        eye: mk('#ffb3ea', { emissive: '#ff2fb8', emissiveIntensity: 3, roughness: 0.4 }),
      }
    }
    return {
      stone: mk('#7a7f8c', { roughness: 0.98 }),
      dark: mk('#5f646f', { roughness: 1 }),
      core: mk('#8dffe9', { emissive: '#1fe0c0', emissiveIntensity: 2.4, roughness: 0.35, metalness: 0.2 }),
    }
  }, [kind])

  const glowMats = useMemo(() => {
    if (kind === 'mossback') return [mats.body, mats.moss, mats.leg]
    if (kind === 'thornwolf') return [mats.body, mats.accent, mats.thorn]
    return [mats.stone, mats.dark]
  }, [kind, mats])

  const allMats = useMemo(() => Object.values(mats), [mats])

  useEffect(() => {
    mounted.current = true
    return () => {
      mounted.current = false
      for (const m of allMats) m.dispose()
    }
  }, [allMats])

  const setOpacity = (o) => {
    for (const m of allMats) m.opacity = o
  }

  // --- damage / death -----------------------------------------------------
  const die = () => {
    alive.current = false
    deathT.current = 0
    windup.current = 0
    armSwing.current = 0
    if (entryRef.current) entryRef.current.alive = false
    if (hpBar.current) hpBar.current.visible = false
    if (telegraph.current) telegraph.current.visible = false
    telegraphT.current = 0
    if (kind === 'warden') useGame.getState().setBoss(null)
    const game = useGame.getState()
    game.progress('kill', kind)
    game.regenMana(15)
    game.heal(10)
    if (ambient) respawnAt.current = performance.now() + RESPAWN_MS
  }

  const takeDamage = (rawAmount, element) => {
    if (!alive.current || !mounted.current) return
    const weak = element === cfg.weakness
    const dmg = Math.max(1, Math.round(rawAmount * (weak ? 2 : 1)))
    hp.current = Math.max(0, hp.current - dmg)
    flash.current = HIT_FLASH

    const px = shared.playerPos.x
    const pz = shared.playerPos.z
    let dx = pos.current.x - px
    let dz = pos.current.z - pz
    const len = Math.hypot(dx, dz) || 1
    const force = kind === 'warden' ? 0.6 : 4.5
    kb.current.x += (dx / len) * force
    kb.current.z += (dz / len) * force

    const numId = ++numberSeq
    setNumbers((ns) => [...ns, { id: numId, amount: dmg, crit: weak }])
    setTimeout(() => {
      if (mounted.current) setNumbers((ns) => ns.filter((n) => n.id !== numId))
    }, 950)

    if (hp.current <= 0) die()
  }
  takeDamageRef.current = takeDamage

  // --- registration in shared.enemies -------------------------------------
  useEffect(() => {
    const entry = {
      kind,
      position: pos.current,
      radius,
      alive: true,
      takeDamage: (amount, element) => takeDamageRef.current(amount, element),
    }
    entryRef.current = entry
    shared.enemies.set(id, entry)
    return () => {
      shared.enemies.delete(id)
      if (kind === 'warden') useGame.getState().setBoss(null)
    }
  }, [id, kind, radius])

  // --- main loop ----------------------------------------------------------
  useFrame((state, rawDelta) => {
    const g = group.current
    if (!g) return
    const dt = Math.min(rawDelta, 0.05)
    const t = state.clock.elapsedTime

    if (flash.current > 0) flash.current = Math.max(0, flash.current - dt)

    if (!alive.current) {
      if (deathT.current >= 0) {
        deathT.current += dt
        const k = Math.min(1, deathT.current / 0.6)
        if (visual.current) visual.current.scale.setScalar(Math.max(0.001, 1 - k))
        setOpacity(1 - k)
        if (k >= 1) {
          deathT.current = -1
          g.visible = false
        }
      }
      if (ambient && respawnAt.current > 0 && performance.now() >= respawnAt.current) {
        respawnAt.current = 0
        hp.current = maxHp
        alive.current = true
        if (entryRef.current) entryRef.current.alive = true
        pos.current.set(homeV.current.x, getHeight(homeV.current.x, homeV.current.z), homeV.current.z)
        kb.current.set(0, 0, 0)
        windup.current = 0
        attackCooldown.current = 0
        aggro.current = false
        setOpacity(1)
        if (visual.current) {
          visual.current.scale.setScalar(1)
          visual.current.position.y = 0
        }
        g.visible = true
        g.position.copy(pos.current)
      }
      return
    }

    const game = useGame.getState()
    const playing = game.phase === 'playing'
    const px = shared.playerPos.x
    const pz = shared.playerPos.z
    const dxp = px - pos.current.x
    const dzp = pz - pos.current.z
    const pd = Math.hypot(dxp, dzp)

    if (attackCooldown.current > 0) attackCooldown.current = Math.max(0, attackCooldown.current - dt)

    let moveX = 0
    let moveZ = 0
    let moving = false
    let moveSpeed = 0

    const homeDist = Math.hypot(pos.current.x - homeV.current.x, pos.current.z - homeV.current.z)
    const leashing = playing && homeDist > LEASH

    if (playing) {
      if (leashing) aggro.current = false
      else if (pd < aggroRange) aggro.current = true

      if (!leashing) {
        if (windup.current > 0) {
          windup.current -= dt
          if (windup.current <= 0) {
            windup.current = 0
            if (pd <= attackRange + 0.7) game.damagePlayer(cfg.damage)
            attackCooldown.current = 1.4
            armSwing.current = 0.35
          }
        } else if (aggro.current && attackCooldown.current <= 0 && pd <= attackRange) {
          windup.current = 0.5
        }
      }

      const attacking = windup.current > 0
      if (!attacking) {
        if (leashing) {
          const hdx = homeV.current.x - pos.current.x
          const hdz = homeV.current.z - pos.current.z
          const hd = Math.hypot(hdx, hdz) || 1
          moveX = hdx / hd
          moveZ = hdz / hd
          moving = true
          moveSpeed = cfg.speed
        } else if (aggro.current) {
          if (pd > attackRange * 0.88) {
            moveX = dxp / (pd || 1)
            moveZ = dzp / (pd || 1)
            moving = true
            moveSpeed = cfg.speed
          }
        } else {
          wanderTimer.current -= dt
          if (wanderTimer.current <= 0) {
            wanderTimer.current = 2 + Math.random() * 4
            const a = Math.random() * Math.PI * 2
            const r = 2 + Math.random() * 8
            wanderTarget.current.set(homeV.current.x + Math.cos(a) * r, 0, homeV.current.z + Math.sin(a) * r)
          }
          const wdx = wanderTarget.current.x - pos.current.x
          const wdz = wanderTarget.current.z - pos.current.z
          const wd = Math.hypot(wdx, wdz)
          if (wd > 0.7) {
            moveX = wdx / wd
            moveZ = wdz / wd
            moving = true
            moveSpeed = cfg.speed * 0.32
          }
        }
      }
    }

    // Warden slam: telegraph under the player, resolve 1 s later.
    if (kind === 'warden' && playing) {
      if (telegraphT.current > 0) {
        telegraphT.current -= dt
        if (telegraph.current) {
          const pulse = 1 + Math.sin(t * 18) * 0.025
          telegraph.current.scale.set(pulse, 1, pulse)
        }
        if (telegraphT.current <= 0) {
          const sdx = shared.playerPos.x - telegraphPos.current.x
          const sdz = shared.playerPos.z - telegraphPos.current.z
          if (Math.hypot(sdx, sdz) <= SLAM_RADIUS) game.damagePlayer(SLAM_DAMAGE)
          if (telegraph.current) telegraph.current.visible = false
          telegraphT.current = 0
        }
      } else {
        slamTimer.current -= dt
        if (slamTimer.current <= 0 && pd < 60) {
          slamTimer.current = 6
          telegraphT.current = 1
          telegraphPos.current.set(px, getHeight(px, pz), pz)
          if (telegraph.current) {
            telegraph.current.position.copy(telegraphPos.current)
            telegraph.current.position.y += 0.06
            telegraph.current.scale.set(1, 1, 1)
            telegraph.current.visible = true
          }
        }
      }
    }

    // Integrate movement + knockback.
    if (moving) {
      pos.current.x += (moveX * moveSpeed + kb.current.x) * dt
      pos.current.z += (moveZ * moveSpeed + kb.current.z) * dt
    } else {
      pos.current.x += kb.current.x * dt
      pos.current.z += kb.current.z * dt
    }
    const damp = Math.exp(-8 * dt)
    kb.current.x *= damp
    kb.current.z *= damp
    pos.current.y = getHeight(pos.current.x, pos.current.z)
    g.position.copy(pos.current)

    // Face movement direction (yaw 0 = +z).
    if (moving) {
      const targetYaw = Math.atan2(moveX, moveZ)
      const diff = Math.atan2(Math.sin(targetYaw - yaw.current), Math.cos(targetYaw - yaw.current))
      yaw.current += diff * Math.min(1, dt * 12)
      g.rotation.y = yaw.current
    }

    // --- animation --------------------------------------------------------
    if (moving) walkPhase.current += dt * (kind === 'warden' ? 2.6 : 9)

    const windK = windup.current > 0 ? 1 - windup.current / 0.5 : 0
    if (visual.current) {
      const scale = 1 + windK * (kind === 'warden' ? 0.07 : 0.17)
      visual.current.scale.setScalar(scale)
      if (kind === 'warden') {
        visual.current.position.y = 0.06 + Math.sin(t * 1.2) * 0.08
      } else if (kind === 'thornwolf') {
        visual.current.position.y = moving ? Math.abs(Math.sin(walkPhase.current * 1.6)) * 0.06 : 0
      }
    }

    if (kind !== 'warden') {
      for (let i = 0; i < legs.current.length; i++) {
        const leg = legs.current[i]
        if (!leg) continue
        const target = moving ? Math.sin(walkPhase.current + (i % 2 === 0 ? 0 : Math.PI)) * 0.55 : 0
        leg.rotation.x += (target - leg.rotation.x) * Math.min(1, dt * 12)
      }
    } else {
      if (armSwing.current > 0) armSwing.current = Math.max(0, armSwing.current - dt)
      const swing = armSwing.current > 0 ? Math.sin((1 - armSwing.current / 0.35) * Math.PI) : 0
      const armRot = -swing * 1.7 - windK * 1.3
      for (const arm of arms.current) if (arm) arm.rotation.x = armRot
      mats.core.emissiveIntensity = 2.2 + Math.sin(t * 3) * 0.55 + windK * 1.5
    }

    // Hit flash / wind-up glow.
    const flashK = flash.current > 0 ? flash.current / HIT_FLASH : 0
    if (flashK > 0 || windK > 0 || glowOn.current) {
      if (flashK > 0) {
        for (const m of glowMats) {
          m.emissive.setRGB(1, 1, 1)
          m.emissiveIntensity = 1.3 * flashK
        }
      } else if (windK > 0) {
        for (const m of glowMats) {
          m.emissive.setRGB(1, 0.14, 0.05)
          m.emissiveIntensity = 0.75 * windK
        }
      } else {
        for (const m of glowMats) {
          m.emissive.setRGB(0, 0, 0)
          m.emissiveIntensity = 0
        }
      }
      glowOn.current = flashK > 0 || windK > 0
    }

    // HP bar.
    if (kind !== 'warden' && hpFill.current) {
      const ratio = Math.max(0, hp.current / maxHp)
      if (hpBar.current) hpBar.current.visible = ratio < 0.999
      hpFill.current.scale.x = Math.max(0.001, ratio)
      hpFill.current.position.x = -(BAR_W * (1 - ratio)) / 2
      hpFill.current.material.color.set(ratio > 0.5 ? '#7dff9a' : ratio > 0.25 ? '#ffd166' : '#ff5c5c')
    }

    // Boss HUD (throttled ~10 Hz, the only per-frame React state write).
    if (kind === 'warden') {
      bossClock.current += dt
      if (bossClock.current >= 0.1) {
        bossClock.current = 0
        useGame.getState().setBoss({ name: cfg.name, hp: Math.ceil(hp.current), maxHp })
      }
    }
  })

  const barY = HP_BAR_Y[kind]

  return (
    <>
      <group ref={group} position={[home[0], getHeight(home[0], home[1]), home[1]]}>
        <group ref={visual}>
          {kind === 'mossback' && (
            <>
              <mesh castShadow receiveShadow position={[0, 0.92, 0]} material={mats.body}>
                <boxGeometry args={[1.05, 0.95, 1.75]} />
              </mesh>
              <mesh castShadow position={[-0.18, 1.42, -0.2]} material={mats.moss}>
                <icosahedronGeometry args={[0.42, 0]} />
              </mesh>
              <mesh castShadow position={[0.22, 1.38, 0.34]} material={mats.moss}>
                <icosahedronGeometry args={[0.32, 0]} />
              </mesh>
              <mesh castShadow position={[-0.06, 1.4, 0.62]} material={mats.moss}>
                <icosahedronGeometry args={[0.25, 0]} />
              </mesh>
              <mesh castShadow position={[-0.3, 1.38, -0.62]} material={mats.moss}>
                <icosahedronGeometry args={[0.28, 0]} />
              </mesh>

              <mesh castShadow position={[0, 1.02, 0.98]} material={mats.body}>
                <boxGeometry args={[0.78, 0.72, 0.72]} />
              </mesh>
              <mesh castShadow position={[0, 0.9, 1.36]} material={mats.snout}>
                <boxGeometry args={[0.46, 0.38, 0.36]} />
              </mesh>

              <mesh castShadow position={[-0.22, 0.8, 1.44]} rotation={[Math.PI / 2, 0, 0.28]} material={mats.tusk}>
                <coneGeometry args={[0.075, 0.42, 6]} />
              </mesh>
              <mesh castShadow position={[0.22, 0.8, 1.44]} rotation={[Math.PI / 2, 0, -0.28]} material={mats.tusk}>
                <coneGeometry args={[0.075, 0.42, 6]} />
              </mesh>

              <mesh castShadow position={[-0.28, 1.46, 0.93]} rotation={[-0.25, 0, 0.22]} material={mats.body}>
                <coneGeometry args={[0.14, 0.3, 4]} />
              </mesh>
              <mesh castShadow position={[0.28, 1.46, 0.93]} rotation={[-0.25, 0, -0.22]} material={mats.body}>
                <coneGeometry args={[0.14, 0.3, 4]} />
              </mesh>

              <mesh position={[-0.25, 1.12, 1.31]} material={mats.eye}>
                <sphereGeometry args={[0.055, 6, 6]} />
              </mesh>
              <mesh position={[0.25, 1.12, 1.31]} material={mats.eye}>
                <sphereGeometry args={[0.055, 6, 6]} />
              </mesh>

              {[
                [-0.36, -0.58],
                [0.36, -0.58],
                [-0.36, 0.62],
                [0.36, 0.62],
              ].map(([x, z], i) => (
                <group
                  key={i}
                  ref={(el) => {
                    legs.current[i] = el
                  }}
                  position={[x, 0.55, z]}
                >
                  <mesh castShadow position={[0, -0.26, 0]} material={mats.leg}>
                    <boxGeometry args={[0.24, 0.55, 0.24]} />
                  </mesh>
                </group>
              ))}
            </>
          )}

          {kind === 'thornwolf' && (
            <>
              <mesh castShadow receiveShadow position={[0, 0.85, 0]} material={mats.body}>
                <boxGeometry args={[0.72, 0.62, 1.6]} />
              </mesh>
              <mesh castShadow position={[0, 1.08, 0.3]} material={mats.accent}>
                <boxGeometry args={[0.6, 0.24, 0.75]} />
              </mesh>

              <mesh castShadow position={[0, 1.02, 0.98]} material={mats.body}>
                <boxGeometry args={[0.5, 0.46, 0.55]} />
              </mesh>
              <mesh castShadow position={[0, 0.94, 1.34]} material={mats.accent}>
                <boxGeometry args={[0.28, 0.26, 0.42]} />
              </mesh>

              <mesh castShadow position={[-0.18, 1.34, 0.88]} rotation={[0.18, 0, -0.22]} material={mats.accent}>
                <coneGeometry args={[0.12, 0.38, 4]} />
              </mesh>
              <mesh castShadow position={[0.18, 1.34, 0.88]} rotation={[0.18, 0, 0.22]} material={mats.accent}>
                <coneGeometry args={[0.12, 0.38, 4]} />
              </mesh>

              <mesh position={[-0.13, 1.08, 1.23]} material={mats.eye}>
                <sphereGeometry args={[0.06, 8, 8]} />
              </mesh>
              <mesh position={[0.13, 1.08, 1.23]} material={mats.eye}>
                <sphereGeometry args={[0.06, 8, 8]} />
              </mesh>

              {[-0.55, -0.22, 0.1, 0.42].map((z, i) => (
                <mesh
                  key={i}
                  castShadow
                  position={[0, 1.22, z]}
                  rotation={[-0.24, 0, 0]}
                  material={mats.thorn}
                >
                  <coneGeometry args={[0.09, 0.34 + (i % 2) * 0.08, 5]} />
                </mesh>
              ))}

              <mesh castShadow position={[0, 0.95, -0.92]} rotation={[Math.PI / 2, 0, 0]} material={mats.accent}>
                <coneGeometry args={[0.12, 0.62, 5]} />
              </mesh>

              {[
                [-0.26, -0.52],
                [0.26, -0.52],
                [-0.26, 0.6],
                [0.26, 0.6],
              ].map(([x, z], i) => (
                <group
                  key={i}
                  ref={(el) => {
                    legs.current[i] = el
                  }}
                  position={[x, 0.52, z]}
                >
                  <mesh castShadow position={[0, -0.25, 0]} material={mats.body}>
                    <boxGeometry args={[0.18, 0.52, 0.2]} />
                  </mesh>
                </group>
              ))}
            </>
          )}

          {kind === 'warden' && (
            <>
              <mesh castShadow receiveShadow position={[-0.82, 0.95, 0]} material={mats.stone}>
                <boxGeometry args={[1.0, 1.9, 1.12]} />
              </mesh>
              <mesh castShadow receiveShadow position={[0.82, 0.95, 0]} material={mats.stone}>
                <boxGeometry args={[1.0, 1.9, 1.12]} />
              </mesh>
              <mesh castShadow position={[0, 2.08, 0]} material={mats.dark}>
                <boxGeometry args={[2.6, 0.7, 1.6]} />
              </mesh>

              <mesh castShadow receiveShadow position={[0, 3.75, 0]} material={mats.stone}>
                <boxGeometry args={[3, 3.5, 2]} />
              </mesh>
              <mesh position={[0, 3.9, 1.02]} material={mats.dark}>
                <boxGeometry args={[2.25, 2.2, 0.16]} />
              </mesh>

              <mesh castShadow position={[0, 3.95, 1.14]} material={mats.core}>
                <octahedronGeometry args={[0.56, 0]} />
              </mesh>
              <mesh position={[-0.72, 4.48, 1.09]} rotation={[0, 0, 0.6]} material={mats.core}>
                <boxGeometry args={[0.09, 0.9, 0.06]} />
              </mesh>
              <mesh position={[0.68, 3.3, 1.09]} rotation={[0, 0, -0.7]} material={mats.core}>
                <boxGeometry args={[0.08, 0.75, 0.06]} />
              </mesh>
              <mesh position={[0.3, 4.62, 1.09]} rotation={[0, 0, 1.1]} material={mats.core}>
                <boxGeometry args={[0.07, 0.5, 0.06]} />
              </mesh>

              <mesh castShadow position={[0, 5.95, 0.08]} material={mats.stone}>
                <boxGeometry args={[1.35, 1.3, 1.3]} />
              </mesh>
              <mesh position={[0, 6.22, 0.74]} material={mats.dark}>
                <boxGeometry args={[1.22, 0.28, 0.18]} />
              </mesh>
              <mesh position={[-0.32, 6.06, 0.76]} material={mats.core}>
                <boxGeometry args={[0.22, 0.09, 0.05]} />
              </mesh>
              <mesh position={[0.32, 6.06, 0.76]} material={mats.core}>
                <boxGeometry args={[0.22, 0.09, 0.05]} />
              </mesh>

              <mesh castShadow position={[-1.78, 5.05, 0]} material={mats.dark}>
                <boxGeometry args={[1.0, 0.9, 1.4]} />
              </mesh>
              <mesh castShadow position={[1.78, 5.05, 0]} material={mats.dark}>
                <boxGeometry args={[1.0, 0.9, 1.4]} />
              </mesh>

              <group
                ref={(el) => {
                  arms.current[0] = el
                }}
                position={[-2.24, 5.15, 0]}
              >
                <mesh castShadow position={[0, -1.35, 0]} material={mats.stone}>
                  <boxGeometry args={[1.05, 2.9, 1.15]} />
                </mesh>
                <mesh castShadow position={[0, -2.95, 0.05]} material={mats.dark}>
                  <boxGeometry args={[1.28, 0.82, 1.32]} />
                </mesh>
              </group>
              <group
                ref={(el) => {
                  arms.current[1] = el
                }}
                position={[2.24, 5.15, 0]}
              >
                <mesh castShadow position={[0, -1.35, 0]} material={mats.stone}>
                  <boxGeometry args={[1.05, 2.9, 1.15]} />
                </mesh>
                <mesh castShadow position={[0, -2.95, 0.05]} material={mats.dark}>
                  <boxGeometry args={[1.28, 0.82, 1.32]} />
                </mesh>
              </group>
            </>
          )}
        </group>

        {kind !== 'warden' && (
          <Billboard ref={hpBar} position={[0, barY, 0]} visible={false}>
            <mesh>
              <planeGeometry args={[BAR_W + 0.1, 0.15]} />
              <meshBasicMaterial color="#0b0e13" transparent opacity={0.78} depthWrite={false} />
            </mesh>
            <mesh ref={hpFill} position={[0, 0, 0.002]}>
              <planeGeometry args={[BAR_W, 0.095]} />
              <meshBasicMaterial color="#7dff9a" transparent depthWrite={false} />
            </mesh>
          </Billboard>
        )}

        {numbers.map((n) => (
          <Html
            key={n.id}
            position={[0, barY + 0.55, 0]}
            center
            zIndexRange={[30, 0]}
            style={{ pointerEvents: 'none' }}
          >
            <div
              className="enemy-dmg"
              style={{ color: n.crit ? '#ffd166' : '#f4f7ff', fontSize: n.crit ? 22 : 16 }}
            >
              {n.amount}
              {n.crit ? '!' : ''}
            </div>
          </Html>
        ))}
      </group>

      {kind === 'warden' && (
        <group ref={telegraph} visible={false}>
          <mesh rotation={[-Math.PI / 2, 0, 0]}>
            <circleGeometry args={[SLAM_RADIUS, 48]} />
            <meshBasicMaterial
              color="#ff2a1a"
              transparent
              opacity={0.32}
              depthWrite={false}
              side={THREE.DoubleSide}
            />
          </mesh>
          <mesh rotation={[-Math.PI / 2, 0, 0]} position={[0, 0.01, 0]}>
            <ringGeometry args={[SLAM_RADIUS - 0.22, SLAM_RADIUS, 48]} />
            <meshBasicMaterial color="#ff7058" transparent opacity={0.9} depthWrite={false} side={THREE.DoubleSide} />
          </mesh>
        </group>
      )}
    </>
  )
}
