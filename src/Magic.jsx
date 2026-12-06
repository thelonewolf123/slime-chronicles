import { useEffect, useMemo, useRef } from 'react'
import { useFrame } from '@react-three/fiber'
import { useKeyboardControls } from '@react-three/drei'
import { sfx } from './audio'
import * as THREE from 'three'
import { shared, useGame } from './store'
import { SKILLS } from './story/index'
import { getHeight } from './worldgen'

// ---------------------------------------------------------------------------
// Magic: every skill cast, projectile and visual effect in one frame loop.
// Rendered inside <Canvas> but outside <Physics> - pure three.js maths only.
// All meshes live in fixed pools and are toggled with .visible, so casting
// never triggers a React render. Game state is read through useGame.getState().
// ---------------------------------------------------------------------------

const BOLT_COUNT = 40
const PARTICLE_COUNT = 120
const SPIKE_COUNT = 16
const TRAIL_PER_BOLT = 3

const BOLT_SPEED = 40
const BOLT_LIFE = 1.5
const AUTO_TARGET_RANGE = 30
const AUTO_TARGET_COS = Math.cos((70 * Math.PI) / 180) // 70 degree cone

const FIRE_RADIUS = 7
const FIRE_DAMAGE_RADIUS = 7.5
const SPIKE_RADIUS = 10
const SPIKE_DAMAGE_RADIUS = 11

// --- reusable temps (no per-frame allocation) ------------------------------
const tmpA = new THREE.Vector3()
const tmpB = new THREE.Vector3()
const tmpC = new THREE.Vector3()
const tmpD = new THREE.Vector3()
const tmpEnemy = new THREE.Vector3()

const clamp01 = (x) => (x < 0 ? 0 : x > 1 ? 1 : x)

export default function Magic() {
  const group = useMemo(() => new THREE.Group(), [])
  const poolsRef = useRef(null)
  const [, getKeys] = useKeyboardControls()

  const state = useRef({
    cd: { waterBolt: 0, flameBurst: 0, earthSpike: 0 },
    hud: 0,
    prev: { attack: false, skill: false, burst: false },
    mouseDown: false,
    mouseEdge: false,
    nextBolt: 0,
    nextParticle: 0,
  })

  // --- build the pools once ------------------------------------------------
  useEffect(() => {
    const geos = []
    const mats = []
    const g = group

    // Aqua Bolt orbs --------------------------------------------------------
    const boltGeo = new THREE.SphereGeometry(0.25, 12, 10)
    const boltMat = new THREE.MeshStandardMaterial({
      color: '#7fdcff',
      emissive: '#2bb5ff',
      emissiveIntensity: 2,
      roughness: 0.2,
      metalness: 0.1,
      transparent: true,
      opacity: 0.95,
    })
    const glowGeo = new THREE.SphereGeometry(0.5, 10, 8)
    const glowMat = new THREE.MeshBasicMaterial({
      color: '#5fd0ff',
      transparent: true,
      opacity: 0.22,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
    })
    const trailGeo = new THREE.SphereGeometry(0.15, 8, 6)
    geos.push(boltGeo, glowGeo, trailGeo)
    mats.push(boltMat, glowMat)

    const bolts = []
    for (let i = 0; i < BOLT_COUNT; i++) {
      const mesh = new THREE.Mesh(boltGeo, boltMat)
      mesh.visible = false
      const glow = new THREE.Mesh(glowGeo, glowMat)
      mesh.add(glow)
      g.add(mesh)

      const trailMat = new THREE.MeshBasicMaterial({
        color: '#9fe8ff',
        transparent: true,
        opacity: 0.45,
        blending: THREE.AdditiveBlending,
        depthWrite: false,
      })
      mats.push(trailMat)

      const trail = []
      const trailMeshes = []
      for (let j = 0; j < TRAIL_PER_BOLT; j++) {
        const tm = new THREE.Mesh(trailGeo, trailMat)
        tm.visible = false
        const k = 1 - j * 0.24
        tm.scale.setScalar(k)
        g.add(tm)
        trailMeshes.push(tm)
        trail.push(new THREE.Vector3())
      }

      bolts.push({
        mesh,
        trail,
        trailMeshes,
        trailMat,
        active: false,
        life: 0,
        trailT: 0,
        vel: new THREE.Vector3(),
      })
    }

    // Shared particles (splash droplets / embers) ---------------------------
    const particleGeo = new THREE.SphereGeometry(0.12, 8, 6)
    geos.push(particleGeo)
    const particles = []
    for (let i = 0; i < PARTICLE_COUNT; i++) {
      const mat = new THREE.MeshBasicMaterial({
        color: '#9fe8ff',
        transparent: true,
        opacity: 1,
        blending: THREE.AdditiveBlending,
        depthWrite: false,
      })
      mats.push(mat)
      const mesh = new THREE.Mesh(particleGeo, mat)
      mesh.visible = false
      g.add(mesh)
      particles.push({
        mesh,
        active: false,
        t: 0,
        life: 1,
        gravity: 0,
        size: 1,
        vel: new THREE.Vector3(),
      })
    }

    // Earth spikes ----------------------------------------------------------
    const spikeGeo = new THREE.ConeGeometry(1.05, 3.2, 6)
    spikeGeo.translate(0, 1.6, 0) // base sits on the ground
    const spikeMat = new THREE.MeshStandardMaterial({
      color: '#a07a4a',
      emissive: '#5c3a1c',
      emissiveIntensity: 0.45,
      roughness: 0.95,
      metalness: 0.05,
      flatShading: true,
    })
    geos.push(spikeGeo)
    mats.push(spikeMat)
    const spikes = []
    for (let i = 0; i < SPIKE_COUNT; i++) {
      const mesh = new THREE.Mesh(spikeGeo, spikeMat)
      mesh.visible = false
      mesh.scale.set(0, 0.001, 0)
      g.add(mesh)
      spikes.push({ mesh, active: false, t: 0, delay: 0 })
    }

    // Foxfire ring ----------------------------------------------------------
    const ringGeo = new THREE.TorusGeometry(1, 0.05, 8, 64)
    ringGeo.rotateX(Math.PI / 2) // lie flat in the XZ plane
    const ringMat = new THREE.MeshBasicMaterial({
      color: '#ff7a2a',
      transparent: true,
      opacity: 0.9,
      blending: THREE.AdditiveBlending,
      depthWrite: false,
      side: THREE.DoubleSide,
    })
    geos.push(ringGeo)
    mats.push(ringMat)
    const ring = new THREE.Mesh(ringGeo, ringMat)
    ring.visible = false
    g.add(ring)

    poolsRef.current = {
      bolts,
      particles,
      spikes,
      ring,
      ringT: 0,
      ringActive: false,
    }

    return () => {
      g.clear()
      for (const geo of geos) geo.dispose()
      for (const mat of mats) mat.dispose()
      poolsRef.current = null
    }
  }, [group])

  // --- pointer input (left click only while the pointer is locked) ---------
  useEffect(() => {
    const onDown = (e) => {
      if (e.button !== 0) return
      if (useGame.getState().phase !== 'playing') return
      // The first click is used to acquire pointer lock - ignore it.
      if (document.pointerLockElement === null) return
      state.current.mouseDown = true
      state.current.mouseEdge = true
    }
    const release = () => {
      state.current.mouseDown = false
    }
    const onLockChange = () => {
      if (document.pointerLockElement === null) state.current.mouseDown = false
    }
    window.addEventListener('mousedown', onDown)
    window.addEventListener('mouseup', release)
    window.addEventListener('blur', release)
    document.addEventListener('pointerlockchange', onLockChange)
    return () => {
      window.removeEventListener('mousedown', onDown)
      window.removeEventListener('mouseup', release)
      window.removeEventListener('blur', release)
      document.removeEventListener('pointerlockchange', onLockChange)
    }
  }, [])

  // --- casting helpers -----------------------------------------------------
  function spawnParticle(x, y, z, vx, vy, vz, life, color, gravity, size) {
    const w = poolsRef.current
    if (!w) return
    const p = w.particles[state.current.nextParticle]
    state.current.nextParticle = (state.current.nextParticle + 1) % w.particles.length
    p.active = true
    p.t = 0
    p.life = life
    p.gravity = gravity
    p.size = size
    p.mesh.visible = true
    p.mesh.position.set(x, y, z)
    p.mesh.scale.setScalar(size)
    p.mesh.material.color.set(color)
    p.mesh.material.opacity = 1
    p.vel.set(vx, vy, vz)
  }

  function spawnBolt() {
    const w = poolsRef.current
    if (!w) return
    const bolt = w.bolts[state.current.nextBolt]
    state.current.nextBolt = (state.current.nextBolt + 1) % w.bolts.length

    const origin = tmpA.set(shared.playerPos.x, shared.playerPos.y + 0.9, shared.playerPos.z)
    const camFwd = tmpB.set(Math.sin(shared.camYaw), 0, Math.cos(shared.camYaw))

    // Auto-target: nearest living enemy inside a 70 degree cone of the camera.
    let best = null
    let bestDist = AUTO_TARGET_RANGE + 1
    for (const enemy of shared.enemies.values()) {
      if (!enemy || !enemy.alive || !enemy.position) continue
      tmpC.set(enemy.position.x - origin.x, 0, enemy.position.z - origin.z)
      const d = tmpC.length()
      if (d < 0.001 || d > AUTO_TARGET_RANGE) continue
      tmpC.divideScalar(d)
      if (tmpC.dot(camFwd) < AUTO_TARGET_COS) continue
      if (d < bestDist) {
        bestDist = d
        best = enemy
      }
    }

    if (best) {
      tmpD.set(best.position.x, best.position.y + 1, best.position.z).sub(origin).normalize()
    } else {
      tmpD.copy(camFwd)
    }

    bolt.active = true
    bolt.life = BOLT_LIFE
    bolt.trailT = 0
    bolt.mesh.visible = true
    bolt.mesh.position.copy(origin)
    bolt.vel.copy(tmpD).multiplyScalar(BOLT_SPEED)
    bolt.trailMat.opacity = 0.45
    for (let i = 0; i < TRAIL_PER_BOLT; i++) {
      bolt.trail[i].copy(origin)
      bolt.trailMeshes[i].position.copy(origin)
      bolt.trailMeshes[i].visible = false
    }
  }

  function killBolt(bolt) {
    bolt.active = false
    bolt.mesh.visible = false
    for (let i = 0; i < TRAIL_PER_BOLT; i++) bolt.trailMeshes[i].visible = false
  }

  function splash(pos) {
    for (let i = 0; i < 8; i++) {
      const a = Math.random() * Math.PI * 2
      const out = 3 + Math.random() * 5
      spawnParticle(
        pos.x, pos.y, pos.z,
        Math.cos(a) * out, 2 + Math.random() * 4, Math.sin(a) * out,
        0.4, '#9fe8ff', -16, 0.7 + Math.random() * 0.7,
      )
    }
  }

  function castBolt(game, edge) {
    const sk = SKILLS.waterBolt
    const s = state.current
    if (s.cd.waterBolt > 0) return
    if (!game.skills.waterBolt) {
      if (edge) game.showToast('Skill not yet learned')
      return
    }
    if (game.mana < sk.mana || !game.spendMana(sk.mana)) {
      if (edge) game.showToast('Not enough mana')
      return
    }
    s.cd.waterBolt = sk.cooldown
    sfx.waterBolt()
    spawnBolt()
  }

  function castFlame(game, edge) {
    const sk = SKILLS.flameBurst
    const s = state.current
    const w = poolsRef.current
    if (s.cd.flameBurst > 0) return
    if (!game.skills.flameBurst) {
      if (edge) game.showToast('Skill not yet learned')
      return
    }
    if (game.mana < sk.mana || !game.spendMana(sk.mana)) {
      if (edge) game.showToast('Not enough mana')
      return
    }
    s.cd.flameBurst = sk.cooldown
    sfx.flameBurst()
    if (!w) return

    // Expanding ring at the player's feet.
    w.ringActive = true
    w.ringT = 0
    w.ring.visible = true
    w.ring.position.set(shared.playerPos.x, shared.playerPos.y + 0.35, shared.playerPos.z)
    w.ring.scale.set(0.001, 1, 0.001)
    w.ring.material.opacity = 0.9

    // Rising embers.
    for (let i = 0; i < 12; i++) {
      const a = Math.random() * Math.PI * 2
      const r = 1.5 + Math.random() * 5.5
      const x = shared.playerPos.x + Math.cos(a) * r
      const z = shared.playerPos.z + Math.sin(a) * r
      const y = shared.playerPos.y + 0.2 + Math.random() * 0.4
      spawnParticle(
        x, y, z,
        -Math.cos(a) * (0.4 + Math.random() * 0.8),
        1.6 + Math.random() * 1.8,
        -Math.sin(a) * (0.4 + Math.random() * 0.8),
        0.9 + Math.random() * 0.6,
        Math.random() < 0.5 ? '#ffb066' : '#ff7a2a',
        1.2,
        0.8 + Math.random() * 0.9,
      )
    }

    // Damage once per cast.
    for (const enemy of [...shared.enemies.values()]) {
      if (!enemy || !enemy.alive || !enemy.position) continue
      if (enemy.position.distanceTo(shared.playerPos) <= FIRE_DAMAGE_RADIUS) {
        enemy.takeDamage?.(SKILLS.flameBurst.damage, 'fire')
        sfx.hit()
      }
    }
  }

  function castEarth(game, edge) {
    const sk = SKILLS.earthSpike
    const s = state.current
    const w = poolsRef.current
    if (s.cd.earthSpike > 0) return
    if (!game.skills.earthSpike) {
      if (edge) game.showToast('Skill not yet learned')
      return
    }
    if (game.mana < sk.mana || !game.spendMana(sk.mana)) {
      if (edge) game.showToast('Not enough mana')
      return
    }
    s.cd.earthSpike = sk.cooldown
    sfx.earthSpike()
    if (!w) return

    for (let i = 0; i < w.spikes.length; i++) {
      const spike = w.spikes[i]
      const a = (i / w.spikes.length) * Math.PI * 2 + Math.random() * 0.5
      const r = 3 + Math.random() * (SPIKE_RADIUS - 3)
      const x = shared.playerPos.x + Math.cos(a) * r
      const z = shared.playerPos.z + Math.sin(a) * r
      spike.active = true
      spike.t = 0
      spike.delay = Math.random() * 0.35 + i * 0.012
      spike.mesh.visible = true
      spike.mesh.position.set(x, getHeight(x, z) - 0.25, z)
      spike.mesh.rotation.y = Math.random() * Math.PI
      spike.mesh.scale.set(0.75 + Math.random() * 0.5, 0.001, 0.75 + Math.random() * 0.5)
    }

    // Damage once per cast.
    for (const enemy of [...shared.enemies.values()]) {
      if (!enemy || !enemy.alive || !enemy.position) continue
      if (enemy.position.distanceTo(shared.playerPos) <= SPIKE_DAMAGE_RADIUS) {
        enemy.takeDamage?.(SKILLS.earthSpike.damage, 'earth')
        sfx.hit()
      }
    }
  }

  // --- frame loop ----------------------------------------------------------
  useFrame((_, delta) => {
    const w = poolsRef.current
    if (!w) return
    const dt = Math.min(delta, 0.05)
    const game = useGame.getState()
    const s = state.current
    const playing = game.phase === 'playing'
    const keys = getKeys ? getKeys() : {}

    // Mana regen + cooldown timers.
    if (playing) {
      game.regenMana(4 * dt)
      s.cd.waterBolt = Math.max(0, s.cd.waterBolt - dt)
      s.cd.flameBurst = Math.max(0, s.cd.flameBurst - dt)
      s.cd.earthSpike = Math.max(0, s.cd.earthSpike - dt)
    }

    // HUD cooldown fractions, ten times a second.
    s.hud += dt
    if (s.hud >= 0.1) {
      s.hud = 0
      game.setCooldowns({
        waterBolt: clamp01(s.cd.waterBolt / SKILLS.waterBolt.cooldown),
        flameBurst: clamp01(s.cd.flameBurst / SKILLS.flameBurst.cooldown),
        galeDash: 0,
        earthSpike: clamp01(s.cd.earthSpike / SKILLS.earthSpike.cooldown),
      })
    }

    // Input with edge detection.
    const attackHeld = !!keys.attack || s.mouseDown
    const attackEdge = (!!keys.attack && !s.prev.attack) || s.mouseEdge
    const skillEdge = !!keys.skill && !s.prev.skill
    const burstEdge = !!keys.burst && !s.prev.burst
    s.mouseEdge = false
    s.prev.attack = !!keys.attack
    s.prev.skill = !!keys.skill
    s.prev.burst = !!keys.burst

    if (playing) {
      if (attackHeld) castBolt(game, attackEdge)
      if (skillEdge) castFlame(game, true)
      if (burstEdge) castEarth(game, true)
    }

    // --- aqua bolts --------------------------------------------------------
    for (const bolt of w.bolts) {
      if (!bolt.active) continue
      const p = bolt.mesh.position
      p.addScaledVector(bolt.vel, dt)
      bolt.life -= dt

      // Trail ring buffer, refreshed every 25 ms.
      bolt.trailT += dt
      if (bolt.trailT >= 0.025) {
        bolt.trailT = 0
        for (let i = TRAIL_PER_BOLT - 1; i > 0; i--) bolt.trail[i].copy(bolt.trail[i - 1])
        bolt.trail[0].copy(p)
      }
      bolt.trailMat.opacity = 0.45 * clamp01(bolt.life / 0.45)
      for (let i = 0; i < TRAIL_PER_BOLT; i++) {
        const tm = bolt.trailMeshes[i]
        tm.position.copy(bolt.trail[i])
        tm.visible = bolt.life > 0.05
      }

      // Ground impact.
      if (p.y < getHeight(p.x, p.z)) {
        splash(p)
        killBolt(bolt)
        continue
      }

      // Enemy impact.
      let hit = false
      for (const enemy of shared.enemies.values()) {
        if (!enemy || !enemy.alive || !enemy.position) continue
        tmpEnemy.set(enemy.position.x, enemy.position.y + 1, enemy.position.z)
        const radius = enemy.radius ?? 1.2
        if (p.distanceTo(tmpEnemy) < radius + 0.4) {
          enemy.takeDamage?.(SKILLS.waterBolt.damage, 'water')
          sfx.hit()
          splash(p)
          hit = true
          break
        }
      }
      if (hit) {
        killBolt(bolt)
        continue
      }

      if (bolt.life <= 0) killBolt(bolt)
    }

    // --- particles ---------------------------------------------------------
    for (const particle of w.particles) {
      if (!particle.active) continue
      particle.t += dt
      if (particle.t >= particle.life) {
        particle.active = false
        particle.mesh.visible = false
        continue
      }
      particle.vel.y += particle.gravity * dt
      particle.mesh.position.addScaledVector(particle.vel, dt)
      const k = 1 - particle.t / particle.life
      particle.mesh.material.opacity = k
      particle.mesh.scale.setScalar(particle.size * (0.5 + 0.5 * k))
    }

    // --- fire ring ---------------------------------------------------------
    if (w.ringActive) {
      w.ringT += dt
      const t = w.ringT
      const p = clamp01(t / 0.5)
      const ease = 1 - (1 - p) ** 3
      const r = Math.max(0.001, FIRE_RADIUS * ease)
      w.ring.scale.set(r, 1, r)
      w.ring.material.opacity = 0.9 * (1 - p) * (1 - p)
      if (t >= 0.5) {
        w.ringActive = false
        w.ring.visible = false
      }
    }

    // --- earth spikes ------------------------------------------------------
    for (const spike of w.spikes) {
      if (!spike.active) continue
      spike.t += dt
      const local = spike.t - spike.delay
      if (local < 0) {
        spike.mesh.visible = false
        continue
      }
      spike.mesh.visible = true

      if (local <= 0.25) {
        // Erupt with a slight overshoot.
        const p = local / 0.25
        const ease = 1 - (1 - p) ** 3
        const y = ease * (1 + 0.16 * Math.sin(Math.PI * p))
        spike.mesh.scale.y = Math.max(0.001, y)
      } else if (local <= 1.2) {
        spike.mesh.scale.y = 1
      } else {
        // Sink back into the earth.
        const p = clamp01((local - 1.2) / 0.35)
        const y = 1 - p
        spike.mesh.scale.y = Math.max(0.001, y)
        if (p >= 1) {
          spike.active = false
          spike.mesh.visible = false
        }
      }
    }
  })

  return <primitive object={group} />
}
