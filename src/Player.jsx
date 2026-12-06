import { useEffect, useRef } from 'react'
import { useFrame } from '@react-three/fiber'
import { useKeyboardControls } from '@react-three/drei'
import { RigidBody, CapsuleCollider } from '@react-three/rapier'
import { shared, useGame } from './store'

const WALK_SPEED = 6
const SPRINT_SPEED = 11
const BACKWARD_SPEED = 4
const TURN_SPEED = 2.8
const JUMP_VELOCITY = 8
const GROUNDED_EPSILON = 0.05
const FALL_LIMIT = -20

// Keep the limbs from snapping when starting/stopping
function dampAngle(object, target, dt) {
  if (!object) return
  object.rotation.x += (target - object.rotation.x) * Math.min(1, dt * 14)
}

export default function Player() {
  const body = useRef(null)
  const model = useRef(null)
  const legL = useRef(null)
  const legR = useRef(null)
  const armL = useRef(null)
  const armR = useRef(null)

  const yaw = useRef(0)
  const [, get] = useKeyboardControls()
  const mode = useGame((s) => s.mode)

  // Hide the character and disable physics while driving; restore on exit
  useEffect(() => {
    const rb = body.current

    if (mode === 'car') {
      if (rb) rb.setEnabled(false)
      if (model.current) model.current.visible = false
      return
    }

    if (rb) {
      rb.setEnabled(true)
      rb.setTranslation(
        { x: shared.playerPos.x, y: shared.playerPos.y, z: shared.playerPos.z },
        true,
      )
      rb.setLinvel({ x: 0, y: 0, z: 0 }, true)
    }
    if (model.current) model.current.visible = true
  }, [mode])

  useFrame((state, delta) => {
    const rb = body.current
    if (!rb || useGame.getState().mode !== 'foot') return

    const dt = Math.min(delta, 0.05)
    const input = get()

    // Tank-style heading: left/right rotate the character, forward/back move it
    if (input.left) yaw.current += TURN_SPEED * dt
    if (input.right) yaw.current -= TURN_SPEED * dt

    let speed = 0
    if (input.forward) speed = input.sprint ? SPRINT_SPEED : WALK_SPEED
    else if (input.backward) speed = -BACKWARD_SPEED

    const yawNow = yaw.current
    const dirX = Math.sin(yawNow)
    const dirZ = Math.cos(yawNow)

    const linvel = rb.linvel()
    rb.setLinvel(
      {
        x: dirX * speed,
        y: linvel.y,
        z: dirZ * speed,
      },
      true,
    )

    // Jump only when grounded (vertical velocity is essentially zero)
    if (input.jump && Math.abs(linvel.y) < GROUNDED_EPSILON) {
      rb.setLinvel({ x: dirX * speed, y: JUMP_VELOCITY, z: dirZ * speed }, true)
    }

    // Position / camera follow data
    let t = rb.translation()

    if (t.y < FALL_LIMIT) {
      rb.setTranslation({ x: 0, y: 3, z: 0 }, true)
      rb.setLinvel({ x: 0, y: 0, z: 0 }, true)
      t = { x: 0, y: 3, z: 0 }
    }

    shared.playerPos.set(t.x, t.y, t.z)
    shared.followPos.set(t.x, t.y, t.z)
    shared.followYaw = yawNow

    // Face the direction of travel
    if (model.current) model.current.rotation.y = yawNow

    // Swing limbs while moving, settle back to rest otherwise
    const moving = speed !== 0
    const freq = speed < 0 ? 7 : input.sprint ? 13 : 9
    const amp = moving ? (speed < 0 ? 0.45 : 0.7) : 0
    const swing = Math.sin(state.clock.elapsedTime * freq) * amp

    if (moving) {
      if (legL.current) legL.current.rotation.x = swing
      if (legR.current) legR.current.rotation.x = -swing
      if (armL.current) armL.current.rotation.x = -swing * 0.8
      if (armR.current) armR.current.rotation.x = swing * 0.8
    } else {
      dampAngle(legL.current, 0, dt)
      dampAngle(legR.current, 0, dt)
      dampAngle(armL.current, 0, dt)
      dampAngle(armR.current, 0, dt)
    }
  })

  return (
    <RigidBody
      ref={body}
      colliders={false}
      enabledRotations={[false, false, false]}
      position={[0, 2, 0]}
      linearDamping={0.5}
      ccd
    >
      <CapsuleCollider args={[0.5, 0.4]} />

      <group ref={model} position={[0, -0.9, 0]}>
        {/* Torso */}
        <mesh castShadow position={[0, 0.9, 0]}>
          <boxGeometry args={[0.6, 0.6, 0.3]} />
          <meshStandardMaterial color="#3f5d8c" roughness={0.8} metalness={0.05} />
        </mesh>

        {/* Head */}
        <mesh castShadow position={[0, 1.38, 0]}>
          <boxGeometry args={[0.36, 0.36, 0.36]} />
          <meshStandardMaterial color="#d9a679" roughness={0.85} metalness={0} />
        </mesh>

        {/* Left arm (pivot at shoulder) */}
        <group ref={armL} position={[-0.38, 1.15, 0]}>
          <mesh castShadow position={[0, -0.275, 0]}>
            <boxGeometry args={[0.16, 0.55, 0.18]} />
            <meshStandardMaterial color="#34507a" roughness={0.85} metalness={0.05} />
          </mesh>
        </group>

        {/* Right arm (pivot at shoulder) */}
        <group ref={armR} position={[0.38, 1.15, 0]}>
          <mesh castShadow position={[0, -0.275, 0]}>
            <boxGeometry args={[0.16, 0.55, 0.18]} />
            <meshStandardMaterial color="#34507a" roughness={0.85} metalness={0.05} />
          </mesh>
        </group>

        {/* Left leg (pivot at hip) */}
        <group ref={legL} position={[-0.16, 0.6, 0]}>
          <mesh castShadow position={[0, -0.3, 0]}>
            <boxGeometry args={[0.18, 0.6, 0.2]} />
            <meshStandardMaterial color="#232833" roughness={0.9} metalness={0} />
          </mesh>
        </group>

        {/* Right leg (pivot at hip) */}
        <group ref={legR} position={[0.16, 0.6, 0]}>
          <mesh castShadow position={[0, -0.3, 0]}>
            <boxGeometry args={[0.18, 0.6, 0.2]} />
            <meshStandardMaterial color="#232833" roughness={0.9} metalness={0} />
          </mesh>
        </group>
      </group>
    </RigidBody>
  )
}
