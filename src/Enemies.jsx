import { useEffect, useMemo, useRef, useState } from 'react'
import { useFrame } from '@react-three/fiber'
import { Billboard, Html, useGLTF } from '@react-three/drei'
import * as THREE from 'three'
import { useGame, shared } from './store'
import { sfx } from './audio'
import { ENEMIES, QUESTS } from './story/index'
import { CLEARINGS, PLACES } from './world/places'
import { getBiome, getHeight, seededRandom } from './worldgen'
import CreatureModel from './CreatureModel'

// ---------------------------------------------------------------------------
// Enemy roster.  All movement is kinematic: positions are integrated in
// useFrame and the feet are snapped to getHeight(x, z).  No rapier bodies.
// ---------------------------------------------------------------------------

const LEASH = 45
const BAR_W = 1.2
const HIT_FLASH = 0.15
const RESPAWN_MS = 40000
const SLAM_RADIUS = 6
const SLAM_DAMAGE = 30

// Load every monster model up front so a quest spawn never suspends the scene.
new Set(Object.values(ENEMIES).map((e) => e.model.url)).forEach((u) => useGLTF.preload(u))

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
    if (CLEARINGS.some(([at, radius]) => Math.hypot(x - at[0], z - at[1]) < radius + 10)) continue
    if (getBiome(x, z) !== 'grass') continue
    out.push({ x, z })
  }
  return out
})()

function questSpawnList(questIndex) {
  const quest = QUESTS[questIndex]
  if (!quest || !quest.spawns) return []
  const rng = seededRandom(0x0b0a55 + questIndex * 977)
  const list = []
  for (const spawn of quest.spawns) {
    const at = PLACES[spawn.at]?.at ?? PLACES.spawn.at
    for (let i = 0; i < spawn.count; i++) {
      let x = at[0]
      let z = at[1]
      if (!ENEMIES[spawn.type]?.boss) {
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
  // Once the current quest is complete (its outro is playing), bring in the
  // next quest's enemies early so the outro's "they're attacking!" lines
  // happen with the monsters already on screen.
  const questDone = useGame((s) => {
    const q = QUESTS[s.questIndex]
    const next = QUESTS[s.questIndex + 1]
    return !!q && !!next && next.chapter === q.chapter && s.questProgress >= q.count
  })
  const questEnemies = useMemo(
    () => [...questSpawnList(questIndex), ...(questDone ? questSpawnList(questIndex + 1) : [])],
    [questIndex, questDone],
  )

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
  const radius = cfg.radius
  const attackRange = cfg.attackRange
  const aggroRange = cfg.aggroRange

  const group = useRef()
  const visual = useRef()
  const hpBar = useRef()
  const hpFill = useRef()
  const telegraph = useRef()
  const clip = useRef('Idle')
  const flash01 = useRef(0)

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
  const slamTimer = useRef(6)
  const telegraphT = useRef(0)
  const bossClock = useRef(0)
  const mounted = useRef(true)
  const entryRef = useRef(null)
  const takeDamageRef = useRef(null)

  const [numbers, setNumbers] = useState([])

  useEffect(() => {
    mounted.current = true
    return () => {
      mounted.current = false
    }
  }, [])

  // --- damage / death -----------------------------------------------------
  const die = () => {
    alive.current = false
    deathT.current = 0
    windup.current = 0
    if (entryRef.current) entryRef.current.alive = false
    if (hpBar.current) hpBar.current.visible = false
    if (telegraph.current) telegraph.current.visible = false
    telegraphT.current = 0
    if (cfg.boss) useGame.getState().setBoss(null)
    const game = useGame.getState()
    game.progress('kill', kind)
    if (cfg.loot) game.addResources(cfg.loot)
    game.regenMana(15)
    game.heal(10)
    if (ambient) respawnAt.current = performance.now() + RESPAWN_MS
  }

  const takeDamage = (rawAmount, element) => {
    if (!alive.current || !mounted.current) return
    const multiplier =
      element === cfg.weakness
        ? 2
        : element && cfg.resist && cfg.resist[element] !== undefined
          ? cfg.resist[element]
          : 1
    const dmg = multiplier === 0 ? 0 : Math.max(1, Math.round(rawAmount * multiplier))
    hp.current = Math.max(0, hp.current - dmg)
    flash.current = HIT_FLASH

    if (dmg > 0) {
      const px = shared.playerPos.x
      const pz = shared.playerPos.z
      let dx = pos.current.x - px
      let dz = pos.current.z - pz
      const len = Math.hypot(dx, dz) || 1
      const force = cfg.boss ? 0.6 : 4.5
      kb.current.x += (dx / len) * force
      kb.current.z += (dz / len) * force
    }

    const numId = ++numberSeq
    setNumbers((ns) => [
      ...ns,
      { id: numId, amount: dmg, crit: multiplier > 1, resisted: multiplier < 1 },
    ])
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
      if (cfg.boss) useGame.getState().setBoss(null)
    }
  }, [id, kind, radius])

  // --- main loop ----------------------------------------------------------
  useFrame((state, rawDelta) => {
    const g = group.current
    if (!g) return
    const dt = Math.min(rawDelta, 0.05)
    const t = state.clock.elapsedTime

    if (flash.current > 0) flash.current = Math.max(0, flash.current - dt)
    flash01.current = Math.max(0, Math.min(1, flash.current / HIT_FLASH))

    if (!alive.current) {
      clip.current = 'Death'
      if (deathT.current >= 0) {
        deathT.current += dt
        const k = Math.min(1, deathT.current / 0.6)
        // Let the death clip play, then shrink away over its last 35%.
        const shrink = Math.max(0, (k - 0.65) / 0.35)
        if (visual.current) visual.current.scale.setScalar(Math.max(0.001, 1 - shrink))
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
        pos.current.set(homeV.x, getHeight(homeV.x, homeV.z), homeV.z)
        kb.current.set(0, 0, 0)
        windup.current = 0
        attackCooldown.current = 0
        aggro.current = false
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

    const homeDist = Math.hypot(pos.current.x - homeV.x, pos.current.z - homeV.z)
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
          }
        } else if (aggro.current && attackCooldown.current <= 0 && pd <= attackRange) {
          windup.current = 0.5
        }
      }

      const attacking = windup.current > 0
      if (!attacking) {
        if (leashing) {
          const hdx = homeV.x - pos.current.x
          const hdz = homeV.z - pos.current.z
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
            wanderTarget.current.set(homeV.x + Math.cos(a) * r, 0, homeV.z + Math.sin(a) * r)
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
    if (cfg.slam && playing) {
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
          sfx.slamWarn()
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

    // Pick the animation clip now that movement and telegraphs are decided.
    if (windup.current > 0) {
      clip.current = cfg.clips?.attack ?? ['Punch', 'Attack', 'Bite']
    } else if (cfg.slam && telegraphT.current > 0) {
      clip.current = ['Attack']
    } else if (moving && moveSpeed >= cfg.speed * 0.6) {
      clip.current = cfg.clips?.run ?? (kind === 'mossback' ? ['Run', 'Walk'] : ['Run', 'Walk'])
    } else if (moving) {
      clip.current = ['Walk']
    } else {
      clip.current = ['Idle']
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
    if (moving) walkPhase.current += dt * (cfg.boss ? 2.6 : 9)

    const windK = windup.current > 0 ? 1 - windup.current / 0.5 : 0
    if (visual.current) {
      const scale = 1 + windK * (cfg.boss ? 0.07 : 0.17)
      visual.current.scale.setScalar(scale)
      if (cfg.boss) {
        visual.current.position.y = 0.06 + Math.sin(t * 1.2) * 0.08
      } else if (kind === 'thornwolf') {
        visual.current.position.y = moving ? Math.abs(Math.sin(walkPhase.current * 1.6)) * 0.06 : 0
      }
    }

    // Hit flash now lives inside CreatureModel (flashRef 0..1).

    // HP bar.
    if (!cfg.boss && hpFill.current) {
      const ratio = Math.max(0, hp.current / maxHp)
      if (hpBar.current) hpBar.current.visible = ratio < 0.999
      hpFill.current.scale.x = Math.max(0.001, ratio)
      hpFill.current.position.x = -(BAR_W * (1 - ratio)) / 2
      hpFill.current.material.color.set(ratio > 0.5 ? '#7dff9a' : ratio > 0.25 ? '#ffd166' : '#ff5c5c')
    }

    // Boss HUD (throttled ~10 Hz, the only per-frame React state write).
    if (cfg.boss) {
      bossClock.current += dt
      if (bossClock.current >= 0.1) {
        bossClock.current = 0
        useGame.getState().setBoss({ name: cfg.name, hp: Math.ceil(hp.current), maxHp })
      }
    }
  })

  const barY = cfg.hpBarY

  return (
    <>
      <group ref={group} position={[home[0], getHeight(home[0], home[1]), home[1]]}>
        <group ref={visual}>
          <CreatureModel
            url={cfg.model.url}
            height={cfg.model.height}
            tint={cfg.model.tint}
            clipRef={clip}
            flashRef={flash01}
          />
        </group>

        {!cfg.boss && (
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
              style={{
                color: n.resisted ? '#9aa0a8' : n.crit ? '#ffd166' : '#f4f7ff',
                fontSize: n.crit ? 22 : n.resisted ? 13 : 16,
              }}
            >
              {n.amount === 0 ? 'IMMUNE' : n.amount}
              {n.crit ? '!' : ''}
            </div>
          </Html>
        ))}
      </group>

      {cfg.slam && (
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
