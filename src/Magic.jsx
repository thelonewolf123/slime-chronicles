import { useEffect, useMemo, useRef } from 'react'
import { useFrame } from '@react-three/fiber'
import { useKeyboardControls } from '@react-three/drei'
import { sfx } from './audio'
import * as THREE from 'three'
import { shared, useGame } from './store'
import { SKILLS, FORMS } from './story/index'
import { spendEssence } from './Forms'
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
// Light aim-assist only: bolts fly where the camera faces and bend onto an
// enemy only when it is already within a few degrees of that line.
const AUTO_TARGET_COS = Math.cos((6 * Math.PI) / 180) // 6 degree half-angle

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
    formCd: { primary: 0, secondary: 0 },
    lastForm: 'slime',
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
      const mat = boltMat.clone()
      mats.push(mat)
      const mesh = new THREE.Mesh(boltGeo, mat)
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
        mat,
        trail,
        trailMeshes,
        trailMat,
        damage: SKILLS.waterBolt.damage,
        element: 'water',
        pierce: false,
        hit: new Set(),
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
      ringRadius: FIRE_RADIUS,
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

  function spawnBolt(opts = {}) {
    const w = poolsRef.current
    if (!w) return
    const damage = opts.damage ?? SKILLS.waterBolt.damage
    const element = opts.element ?? 'water'
    const pierce = opts.pierce ?? false
    const color = opts.color ?? '#7fdcff'
    const speed = opts.speed ?? BOLT_SPEED

    const bolt = w.bolts[state.current.nextBolt]
    state.current.nextBolt = (state.current.nextBolt + 1) % w.bolts.length

    const origin = tmpA.set(shared.playerPos.x, shared.playerPos.y + 0.9, shared.playerPos.z)
    const camFwd = tmpB.set(Math.sin(shared.camYaw), 0, Math.cos(shared.camYaw))

    // Aim-assist: nearest living enemy within a narrow cone of the camera.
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
    bolt.damage = damage
    bolt.element = element
    bolt.pierce = pierce
    bolt.hit = new Set()
    bolt.mat.color.set(color)
    bolt.mat.emissive.set(color) // without this a fire lance still glows water-blue
    bolt.trailMat.color.set(color)
    bolt.mesh.visible = true
    bolt.mesh.position.copy(origin)
    bolt.vel.copy(tmpD).multiplyScalar(speed)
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
    const dmgMult = 1 + game.kingdomBonus().damage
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
    spawnBolt({ damage: SKILLS.waterBolt.damage * dmgMult })
  }

  function castFlame(game, edge) {
    const sk = SKILLS.flameBurst
    const s = state.current
    const w = poolsRef.current
    const dmgMult = 1 + game.kingdomBonus().damage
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
    w.ringRadius = FIRE_RADIUS
    w.ring.visible = true
    w.ring.position.set(shared.playerPos.x, shared.playerPos.y + 0.35, shared.playerPos.z)
    w.ring.scale.set(0.001, 1, 0.001)
    w.ring.material.color.set('#ff7a2a')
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
        enemy.takeDamage?.(SKILLS.flameBurst.damage * dmgMult, 'fire')
        sfx.hit()
      }
    }
  }

  function castEarth(game, edge) {
    const sk = SKILLS.earthSpike
    const s = state.current
    const w = poolsRef.current
    const dmgMult = 1 + game.kingdomBonus().damage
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
        enemy.takeDamage?.(SKILLS.earthSpike.damage * dmgMult, 'earth')
        sfx.hit()
      }
    }
  }

  // --- form attacks (non-slime shapes) ------------------------------------
  function castForm(game, def, slot, edge) {
    const a = def?.[slot]
    const s = state.current
    const w = poolsRef.current
    if (!a || s.formCd[slot] > 0) return

    const c = tmpB.set(Math.sin(shared.camYaw), 0, Math.cos(shared.camYaw))

    // Pounce resolves its target before spending essence.
    let pounce = null
    if (a.kind === 'pounce') {
      let bestDist = Infinity
      const coneCos = Math.cos(((a.cone ?? 45) / 2) * (Math.PI / 180))
      for (const enemy of shared.enemies.values()) {
        if (!enemy || !enemy.alive || !enemy.position) continue
        const dx = enemy.position.x - shared.playerPos.x
        const dz = enemy.position.z - shared.playerPos.z
        const d = Math.hypot(dx, dz)
        if (d < 0.001 || d > a.range) continue
        if ((dx * c.x + dz * c.z) / d < coneCos) continue
        if (d < bestDist) {
          bestDist = d
          pounce = { dx: dx / d, dz: dz / d, dist: d }
        }
      }
      if (!pounce) {
        if (edge) game.showToast('No prey in reach')
        return
      }
    }

    if (a.essence > 0 && !spendEssence(a.essence)) {
      if (edge) game.showToast('Not enough essence')
      return
    }

    const dmg = a.damage * (1 + game.kingdomBonus().damage)
    const f = tmpA.set(Math.sin(shared.playerFacing), 0, Math.cos(shared.playerFacing))

    if (a.kind === 'melee') {
      shared.playerFacing = shared.camYaw
      f.set(Math.sin(shared.playerFacing), 0, Math.cos(shared.playerFacing))
      const arcCos = Math.cos(((a.arc ?? 60) / 2) * (Math.PI / 180))
      let hitAny = false
      for (const enemy of [...shared.enemies.values()]) {
        if (!enemy || !enemy.alive || !enemy.position) continue
        const dx = enemy.position.x - shared.playerPos.x
        const dz = enemy.position.z - shared.playerPos.z
        const d = Math.hypot(dx, dz)
        if (d > a.range + (enemy.radius ?? 1)) continue
        if (d > 0.001 && (dx * f.x + dz * f.z) / d < arcCos) continue
        enemy.takeDamage?.(dmg, a.element)
        hitAny = true
      }
      const base = Math.atan2(f.x, f.z)
      const spread = (a.arc ?? 60) * (Math.PI / 180)
      for (let i = 0; i < 10; i++) {
        const ang = base + (Math.random() - 0.5) * spread
        const r = 0.8 + Math.random() * a.range * 0.7
        spawnParticle(
          shared.playerPos.x + Math.sin(ang) * r,
          shared.playerPos.y + 0.6 + Math.random() * 0.3,
          shared.playerPos.z + Math.cos(ang) * r,
          Math.sin(ang) * 1.5, 2 + Math.random() * 2, Math.cos(ang) * 1.5,
          0.35, def.color, 0, 0.7,
        )
      }
      if (hitAny) sfx.hit()
      else sfx.dash()
    } else if (a.kind === 'nova') {
      if (w) {
        w.ringActive = true
        w.ringT = 0
        w.ringRadius = a.radius
        w.ring.visible = true
        w.ring.position.set(shared.playerPos.x, shared.playerPos.y + 0.35, shared.playerPos.z)
        w.ring.scale.set(0.001, 1, 0.001)
        w.ring.material.color.set(def.color)
        w.ring.material.opacity = 0.9
        for (let i = 0; i < 16; i++) {
          const ang = Math.random() * Math.PI * 2
          const r = Math.random() * a.radius
          spawnParticle(
            shared.playerPos.x + Math.cos(ang) * r,
            shared.playerPos.y + 0.2 + Math.random() * 0.4,
            shared.playerPos.z + Math.sin(ang) * r,
            -Math.cos(ang) * 0.6, 1.5 + Math.random() * 1.6, -Math.sin(ang) * 0.6,
            0.7 + Math.random() * 0.4, def.color, 1.2, 0.8,
          )
        }
      }
      for (const enemy of [...shared.enemies.values()]) {
        if (!enemy || !enemy.alive || !enemy.position) continue
        if (enemy.position.distanceTo(shared.playerPos) <= a.radius) {
          enemy.takeDamage?.(dmg, a.element)
          sfx.hit()
        }
      }
      if (a.element === 'earth') sfx.earthSpike()
      else sfx.flameBurst()
    } else if (a.kind === 'bolt') {
      spawnBolt({
        damage: dmg,
        element: a.element,
        pierce: !!a.pierce,
        color: a.color ?? def.color,
        speed: a.speed,
      })
      if (a.element === 'fire') sfx.flameBurst()
      else sfx.waterBolt()
    } else if (a.kind === 'charge') {
      shared.formMove = {
        type: 'charge',
        dirX: c.x,
        dirZ: c.z,
        speed: a.speed,
        time: a.time,
        damage: dmg,
        element: a.element,
        radius: 2.6,
        hit: new Set(),
      }
      sfx.dash()
    } else if (a.kind === 'pounce' && pounce) {
      shared.formMove = {
        type: 'pounce',
        dirX: pounce.dx,
        dirZ: pounce.dz,
        speed: Math.max(8, (pounce.dist - 1.5) / 0.45),
        time: 0.45,
        damage: dmg,
        element: a.element,
        radius: 3,
        hit: new Set(),
      }
      sfx.dash()
    }

    s.formCd[slot] = a.cooldown
    shared.formAttackT = 0.45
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
      game.regenMana(4 * dt * (1 + game.kingdomBonus().manaRegen))
      s.cd.waterBolt = Math.max(0, s.cd.waterBolt - dt)
      s.cd.flameBurst = Math.max(0, s.cd.flameBurst - dt)
      s.cd.earthSpike = Math.max(0, s.cd.earthSpike - dt)
      s.formCd.primary = Math.max(0, s.formCd.primary - dt)
      s.formCd.secondary = Math.max(0, s.formCd.secondary - dt)
    }

    // Fresh form means fresh cooldowns.
    if (game.form !== s.lastForm) {
      s.formCd.primary = 0
      s.formCd.secondary = 0
      s.lastForm = game.form
    }

    const def = FORMS[game.form] ?? FORMS.slime

    // HUD cooldown fractions, ten times a second.
    s.hud += dt
    if (s.hud >= 0.1) {
      s.hud = 0
      game.setCooldowns({
        waterBolt: clamp01(s.cd.waterBolt / SKILLS.waterBolt.cooldown),
        flameBurst: clamp01(s.cd.flameBurst / SKILLS.flameBurst.cooldown),
        galeDash: 0,
        earthSpike: clamp01(s.cd.earthSpike / SKILLS.earthSpike.cooldown),
        formPrimary: clamp01(s.formCd.primary / (def.primary?.cooldown || 1)),
        formSecondary: clamp01(s.formCd.secondary / (def.secondary?.cooldown || 1)),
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

    if (playing && shared.morphT <= 0) {
      if (game.form === 'slime') {
        if (attackHeld) castBolt(game, attackEdge)
        if (skillEdge) castFlame(game, true)
        if (burstEdge) castEarth(game, true)
      } else {
        if (attackHeld && def.primary) castForm(game, def, 'primary', attackEdge)
        if (skillEdge && def.secondary) castForm(game, def, 'secondary', true)
        if (burstEdge) game.showToast('Earthshatter needs your slime body (press 1)')
      }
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
      for (const [id, enemy] of shared.enemies) {
        if (!enemy || !enemy.alive || !enemy.position) continue
        if (bolt.pierce && bolt.hit.has(id)) continue
        tmpEnemy.set(enemy.position.x, enemy.position.y + 1, enemy.position.z)
        const radius = enemy.radius ?? 1.2
        if (p.distanceTo(tmpEnemy) < radius + 0.4) {
          enemy.takeDamage?.(bolt.damage, bolt.element)
          sfx.hit()
          splash(p)
          if (bolt.pierce) {
            bolt.hit.add(id)
          } else {
            hit = true
            break
          }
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
      const r = Math.max(0.001, w.ringRadius * ease)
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
