import { Suspense, useEffect, useRef } from 'react'
import { useFrame } from '@react-three/fiber'
import { RigidBody, BallCollider, useRapier } from '@react-three/rapier'
import { useGLTF, useKeyboardControls } from '@react-three/drei'
import * as THREE from 'three'
import { shared, useGame } from './store'
import { sfx } from './audio'
import { getHeight, WATER_LEVEL } from './worldgen'
import CreatureModel from './CreatureModel'
import { FORMS, FORM_RULES } from './story/index'

// ---------------------------------------------------------------------------
// The player: a cute translucent slime.
//   - ball collider (feet origin at the rigid body centre, ball sits +0.7)
//   - camera-relative WASD, Space jump / glide, Shift gale dash
//   - squash & stretch driven by vertical speed and landings
// Frame data is published through `shared`.
// ---------------------------------------------------------------------------

const SPAWN_Y = getHeight(0, 0) + 3
const GLIDE_SPEED = 11
const DASH_SPEED = 26
const DASH_TIME = 0.18
const DASH_COOLDOWN = 1.2
const DASH_MANA = 12
const GROUND_RAY_LEN = 0.85

// Horizontal movement smoothing (higher rate = snappier).
const ACCEL = 14
const DECEL = 9
const AIR_CONTROL = 0.45
const FACING_RATE = 10
const SQUASH_RATE = 18

// module-scope temps, reused every frame
const moveDir = new THREE.Vector3()
const forward = new THREE.Vector3()
const facingDir = new THREE.Vector3()
const respawnPoint = new THREE.Vector3(0, getHeight(0, 0) + 1.5, 0)

// Warm the form models so switching shapes doesn't hitch.
for (const key of Object.keys(FORMS)) {
  const model = FORMS[key].model
  if (model?.url) useGLTF.preload(model.url)
}

export default function Player() {
  const bodyRef = useRef(null)
  const visual = useRef(null)
  const formVisual = useRef(null)
  const formClip = useRef(['Idle'])
  const form = useGame((st) => st.form)
  const { world, rapier } = useRapier()
  const [, getKeys] = useKeyboardControls()

  // Ray is created once and moved each frame (origin/dir are plain vectors).
  const rayRef = useRef(null)

  const state = useRef({
    dashTime: 0,
    dashCooldown: 0,
    dashDir: new THREE.Vector3(0, 0, 1),
    wasGrounded: true,
    landPulse: 0,
    checkpointTimer: 0,
    dashHeld: false,
    jumpHeld: false,
    vx: 0,
    vz: 0,
    visualSy: 1,
  })

  // Dev-only: window.__teleport(x, z) for testing.
  useEffect(() => {
    if (!import.meta.env.DEV) return
    window.__teleport = (x, z) => {
      respawnPoint.set(x, getHeight(x, z) + 1.5, z)
      shared.respawnRequested = true
    }
  }, [])

  // Keep the shared frame data roughly in sync before the physics engine wakes up.
  useEffect(() => {
    shared.playerPos.set(0, SPAWN_Y, 0)
  }, [])

  useFrame((frame, delta) => {
    const body = bodyRef.current
    if (!body || !world) return

    const dt = Math.min(delta, 0.05)
    const game = useGame.getState()
    const playing = game.phase === 'playing'
    const keys = getKeys()
    const s = state.current
    const def = FORMS[game.form] ?? FORMS.slime
    const morphing = shared.morphT > 0

    const pos = body.translation()
    const vel = body.linvel()

    // --- respawn -----------------------------------------------------------
    if (shared.respawnRequested || pos.y < -30) {
      if (shared.savedPos) { respawnPoint.set(shared.savedPos[0], shared.savedPos[1] + 0.5, shared.savedPos[2]); shared.savedPos = null }
      body.setTranslation(respawnPoint, true)
      body.setLinvel({ x: 0, y: 0, z: 0 }, true)
      shared.respawnRequested = false
      shared.playerPos.copy(respawnPoint)
      shared.playerVel.set(0, 0, 0)
      s.vx = 0
      s.vz = 0
      return
    }

    // --- ground probe ------------------------------------------------------
    let grounded = false
    if (rapier) {
      if (!rayRef.current) {
        rayRef.current = new rapier.Ray({ x: 0, y: 0, z: 0 }, { x: 0, y: -1, z: 0 })
      }
      const ray = rayRef.current
      // Start just below the ball's centre so the player's own collider is never hit.
      ray.origin.x = pos.x
      ray.origin.y = pos.y + 0.12
      ray.origin.z = pos.z
      ray.dir.x = 0
      ray.dir.y = -1
      ray.dir.z = 0
      const hit = world.castRay(
        ray,
        GROUND_RAY_LEN,
        true,
        undefined,
        undefined,
        undefined,
        body,
      )
      grounded = hit !== null && hit.timeOfImpact <= 0.4
    }

    // --- input -------------------------------------------------------------
    const yaw = shared.camYaw
    forward.set(Math.sin(yaw), 0, Math.cos(yaw))
    // Screen-right for a camera looking along `forward`.
    const rightX = -Math.cos(yaw)
    const rightZ = Math.sin(yaw)

    let inputX = 0
    let inputZ = 0
    if (playing) {
      const fwd = (keys.forward ? 1 : 0) - (keys.backward ? 1 : 0)
      const side = (keys.right ? 1 : 0) - (keys.left ? 1 : 0)
      inputX = rightX * side + forward.x * fwd
      inputZ = rightZ * side + forward.z * fwd
      const len = Math.hypot(inputX, inputZ)
      if (len > 1e-4) {
        inputX /= len
        inputZ /= len
      }
      // Controller left stick: analog direction and magnitude (gamepad.js).
      const pad = shared.pad
      if (pad.connected && (pad.moveX !== 0 || pad.moveY !== 0)) {
        inputX = rightX * pad.moveX + forward.x * pad.moveY
        inputZ = rightZ * pad.moveX + forward.z * pad.moveY
      }
    }
    moveDir.set(inputX, 0, inputZ)

    const hasInput = moveDir.lengthSq() > 1e-4
    let vy = vel.y

    // --- dash --------------------------------------------------------------
    if (s.dashCooldown > 0) s.dashCooldown = Math.max(0, s.dashCooldown - dt)
    const dashPressed = !!keys.dash && !s.dashHeld
    s.dashHeld = !!keys.dash
    if (playing && dashPressed && def.move.dash && game.skills.galeDash && s.dashCooldown <= 0 && s.dashTime <= 0) {
      if (useGame.getState().spendMana(DASH_MANA)) {
        s.dashTime = DASH_TIME
        s.dashCooldown = DASH_COOLDOWN
        sfx.dash()
        if (hasInput) {
          s.dashDir.copy(moveDir).normalize()
        } else {
          facingDir.set(Math.sin(shared.playerFacing), 0, Math.cos(shared.playerFacing))
          s.dashDir.copy(facingDir)
        }
      }
    }
    if (s.dashTime > 0) s.dashTime = Math.max(0, s.dashTime - dt)

    // --- form move (charge / pounce) --------------------------------------
    const m = shared.formMove
    const formMoving = playing && !!m && m.time > 0
    if (formMoving) {
      if (!m.started) {
        m.started = true
        if (m.type === 'pounce') vy = 9
        shared.playerFacing = Math.atan2(m.dirX, m.dirZ)
      }
      s.vx = m.dirX * m.speed
      s.vz = m.dirZ * m.speed
      const px = shared.playerPos.x
      const pz = shared.playerPos.z
      for (const [id, enemy] of shared.enemies) {
        if (!enemy || !enemy.alive || !enemy.position || m.hit.has(id)) continue
        const rx = enemy.position.x - px
        const rz = enemy.position.z - pz
        if (Math.hypot(rx, rz) < m.radius + (enemy.radius ?? 1)) {
          enemy.takeDamage?.(m.damage, m.element)
          m.hit.add(id)
          sfx.hit()
        }
      }
      m.time -= dt
      if (m.time <= 0) shared.formMove = null
    }

    // --- horizontal velocity ----------------------------------------------
    // The dash window is checked here, after this frame's timer decrement.
    const dashing = s.dashTime > 0
    let desiredX = 0
    let desiredZ = 0
    if (formMoving) {
      desiredX = s.vx
      desiredZ = s.vz
    } else if (playing) {
      if (dashing) {
        desiredX = s.dashDir.x * DASH_SPEED
        desiredZ = s.dashDir.z * DASH_SPEED
      } else if (hasInput) {
        const gliding = def.move.glide && game.skills.galeDash && keys.jump && vy < 0
        const speed = gliding ? GLIDE_SPEED : def.move.speed * (morphing ? 0.4 : 1)
        desiredX = moveDir.x * speed
        desiredZ = moveDir.z * speed
      }
    }

    if (dashing || formMoving) {
      // Dash and form moves stay snappy: snap the stored velocity.
      s.vx = desiredX
      s.vz = desiredZ
    } else {
      // Frame-rate independent exponential smoothing toward the desired velocity.
      const currentSpeed = Math.hypot(s.vx, s.vz)
      const desiredSpeed = Math.hypot(desiredX, desiredZ)
      let rate = desiredSpeed > currentSpeed ? ACCEL : DECEL
      if (!grounded) rate *= AIR_CONTROL
      const k = 1 - Math.exp(-rate * dt)
      s.vx += (desiredX - s.vx) * k
      s.vz += (desiredZ - s.vz) * k
    }

    // --- jump --------------------------------------------------------------
    const jumpPressed = !!keys.jump && !s.jumpHeld
    s.jumpHeld = !!keys.jump
    if (playing && grounded && jumpPressed && def.move.jump > 0 && !morphing) { vy = def.move.jump; sfx.jump() }

    // --- glide -------------------------------------------------------------
    if (playing && def.move.glide && game.skills.galeDash && keys.jump && vy < 0 && !dashing && !formMoving) {
      vy = Math.max(vy, -2.5)
    }

    // --- water buoyancy ----------------------------------------------------
    if (pos.y < WATER_LEVEL - 0.5) {
      vy += (1.8 - vy) * Math.min(1, dt * 3)
      s.vx *= 0.9
      s.vz *= 0.9
    }

    body.setLinvel({ x: s.vx, y: vy, z: s.vz }, true)

    // --- facing ------------------------------------------------------------
    // Dash keeps its snappy turn; otherwise we turn toward the direction we're
    // actually moving, which lags the stick just enough to feel less twitchy.
    if (dashing) {
      const target = Math.atan2(s.dashDir.x, s.dashDir.z)
      let diff = target - shared.playerFacing
      diff = Math.atan2(Math.sin(diff), Math.cos(diff))
      shared.playerFacing += diff * (1 - Math.exp(-20 * dt))
    } else if (Math.hypot(s.vx, s.vz) > 0.5) {
      const target = Math.atan2(s.vx, s.vz)
      let diff = target - shared.playerFacing
      diff = Math.atan2(Math.sin(diff), Math.cos(diff))
      shared.playerFacing += diff * (1 - Math.exp(-FACING_RATE * dt))
    }

    // --- squash & stretch --------------------------------------------------
    if (!s.wasGrounded && grounded) {
      s.landPulse = Math.min(0.28, Math.abs(vel.y) * 0.022)
      if (vel.y < -4) sfx.land(Math.abs(vel.y) / 18)
    }
    s.landPulse = Math.max(0, s.landPulse - dt * 2.6)
    s.wasGrounded = grounded

    const horizontalSpeed = Math.hypot(s.vx, s.vz)
    let sy = 1
    if (!grounded) {
      // Stretch with vertical speed, both rising and falling.
      sy = 1 + Math.min(0.3, Math.abs(vy) * 0.016)
    } else {
      const wobble = Math.sin(frame.clock.elapsedTime * 14) * 0.035
      sy = 1 + wobble * Math.min(1, horizontalSpeed / def.move.speed)
      sy -= s.landPulse
    }

    // Smooth the visual squash so pose changes don't pop.
    s.visualSy += (sy - s.visualSy) * (1 - Math.exp(-SQUASH_RATE * dt))

    // Morph pop: shrinks to nothing then springs back out.
    const mk = 1 - shared.morphT / FORM_RULES.morphTime
    const popScale = 0.35 + 0.65 * (1 - (1 - mk) ** 3)

    if (visual.current) {
      const bulge = 1 + (1 - s.visualSy) * 0.45
      visual.current.scale.set(bulge * popScale, s.visualSy * popScale, bulge * popScale)
      visual.current.rotation.y = shared.playerFacing
    }

    // --- form visuals ------------------------------------------------------
    const clips = def.clips ?? { idle: ['Idle'] }
    if (shared.formAttackT > 0) formClip.current = clips.attack ?? ['Idle']
    else if (horizontalSpeed > def.move.speed * 0.6) formClip.current = clips.run ?? ['Idle']
    else if (horizontalSpeed > 0.5) formClip.current = clips.walk ?? ['Idle']
    else formClip.current = clips.idle ?? ['Idle']

    if (formVisual.current) {
      formVisual.current.rotation.y = shared.playerFacing
      formVisual.current.scale.setScalar(popScale)
    }

    // --- checkpoint bookkeeping -------------------------------------------
    if (grounded && game.hp > 0) {
      s.checkpointTimer += dt
      if (s.checkpointTimer >= 3) {
        s.checkpointTimer = 0
        respawnPoint.set(pos.x, pos.y + 1, pos.z)
      }
    } else {
      s.checkpointTimer = 0
    }

    // --- publish shared frame data ---------------------------------------
    shared.playerGrounded = grounded
    shared.playerPos.set(pos.x, pos.y, pos.z)
    shared.playerVel.set(s.vx, vy, s.vz)
  })

  return (
    <RigidBody
      ref={bodyRef}
      colliders={false}
      position={[0, SPAWN_Y, 0]}
      enabledRotations={[false, false, false]}
      linearDamping={0.2}
      ccd
    >
      <BallCollider args={[0.7]} position={[0, 0.7, 0]} friction={0.2} />

      <group ref={formVisual} position={[0, 0, 0]}>
        {FORMS[form]?.model && (
          <Suspense fallback={null}>
            <CreatureModel
              url={FORMS[form].model.url}
              height={FORMS[form].model.height}
              tint={FORMS[form].model.tint}
              clipRef={formClip}
            />
          </Suspense>
        )}
      </group>

      <group ref={visual} position={[0, 0.66, 0]} visible={form === 'slime'}>
        {/* Glossy translucent dome */}
        <mesh castShadow scale={[1, 0.8, 1]}>
          <sphereGeometry args={[0.75, 40, 28]} />
          <meshPhysicalMaterial
            color="#5fd0ff"
            transmission={0.6}
            thickness={1}
            roughness={0.15}
            clearcoat={1}
            clearcoatRoughness={0.08}
            metalness={0}
            ior={1.35}
            emissive="#1a6a9a"
            emissiveIntensity={0.25}
          />
        </mesh>

        {/* Inner glow / highlight */}
        <mesh position={[-0.16, 0.18, 0.12]} scale={[0.7, 0.55, 0.7]}>
          <sphereGeometry args={[0.5, 20, 16]} />
          <meshBasicMaterial color="#d8f6ff" transparent opacity={0.16} depthWrite={false} />
        </mesh>

        {/* Eyes on the front (+z) of the dome */}
        {[1, -1].map((side) => (
          <group key={side} position={[side * 0.21, 0.14, 0.7]}>
            <mesh scale={[1, 1.3, 0.4]} castShadow>
              <sphereGeometry args={[0.1, 18, 14]} />
              <meshStandardMaterial color="#0b1620" roughness={0.25} metalness={0} />
            </mesh>
            <mesh position={[side * -0.02, 0.035, 0.05]}>
              <sphereGeometry args={[0.026, 10, 8]} />
              <meshBasicMaterial color="#ffffff" />
            </mesh>
          </group>
        ))}
      </group>
    </RigidBody>
  )
}
