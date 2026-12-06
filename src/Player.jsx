import { Suspense, useEffect, useRef } from 'react'
import { useFrame } from '@react-three/fiber'
import { useAnimations, useGLTF, useKeyboardControls } from '@react-three/drei'
import { RigidBody, CapsuleCollider } from '@react-three/rapier'
import { shared, useGame } from './store'

const WALK_SPEED = 6
const SPRINT_SPEED = 11
const BACKWARD_SPEED = 4
const TURN_SPEED = 2.8
const JUMP_VELOCITY = 8
const GROUNDED_EPSILON = 0.05
const FALL_LIMIT = -20

// Kenney Mini Characters model (CC0) with built-in animation clips
const CHARACTER_URL = '/models/characters/character-male-a.glb'
const CHARACTER_SCALE = 2.6
useGLTF.preload(CHARACTER_URL)

function Character({ animRef }) {
  const group = useRef(null)
  const { scene, animations } = useGLTF(CHARACTER_URL)
  const { actions } = useAnimations(animations, group)

  useEffect(() => {
    scene.traverse((o) => {
      if (o.isMesh) o.castShadow = true
    })
  }, [scene])

  // Cross-fade to whichever clip the controller asks for
  useEffect(() => {
    let current = null
    animRef.current = (name) => {
      if (name === current || !actions[name]) return
      actions[name].reset().fadeIn(0.15).play()
      if (current && actions[current]) actions[current].fadeOut(0.15)
      current = name
    }
    animRef.current('idle')
  }, [actions, animRef])

  return (
    <group ref={group} scale={CHARACTER_SCALE}>
      <primitive object={scene} />
    </group>
  )
}

export default function Player() {
  const body = useRef(null)
  const model = useRef(null)
  const animRef = useRef(null)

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

  useFrame((_, delta) => {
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

    // Pick the animation clip for the current movement state
    const airborne = Math.abs(linvel.y) > 1.5
    const clip = airborne ? 'jump' : speed === 0 ? 'idle' : speed > WALK_SPEED ? 'sprint' : 'walk'
    animRef.current?.(clip)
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
        <Suspense fallback={null}>
          <Character animRef={animRef} />
        </Suspense>
      </group>
    </RigidBody>
  )
}
