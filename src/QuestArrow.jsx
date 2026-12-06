import { useRef } from 'react'
import { useFrame } from '@react-three/fiber'
import { shared, useGame } from './store'

// ---------------------------------------------------------------------------
// Floating 3D arrow that hovers beside the player and points at the active
// quest objective (shared.questTarget = [x, z], set by Story.jsx).
//   - always drawn on top (depthTest off + high renderOrder)
//   - gentle bob + opacity pulse; hides when idle or when the player arrives
// ---------------------------------------------------------------------------

const ARROW_COLOR = '#ffb81f'
const ORBIT_RADIUS = 2.0
const ARRIVE_DIST = 6
const TURN_RATE = 10
const BASE_OPACITY = 0.9

export default function QuestArrow() {
  const groupRef = useRef(null)
  const headMat = useRef(null)
  const shaftMat = useRef(null)

  useFrame((frame, delta) => {
    const group = groupRef.current
    if (!group) return

    const game = useGame.getState()
    const target = shared.questTarget
    if (game.phase !== 'playing' || !target) {
      group.visible = false
      return
    }

    const playerPos = shared.playerPos
    const dx = target[0] - playerPos.x
    const dz = target[1] - playerPos.z
    const dist = Math.hypot(dx, dz)
    if (dist < ARRIVE_DIST) {
      group.visible = false
      return
    }

    const t = frame.clock.elapsedTime
    const inv = 1 / dist

    group.visible = true
    group.position.set(
      playerPos.x + dx * inv * ORBIT_RADIUS,
      playerPos.y + 0.9 + 0.1 * Math.sin(t * 3),
      playerPos.z + dz * inv * ORBIT_RADIUS,
    )

    // Shortest-angle exponential lerp so the arrow swings instead of snapping.
    const dt = Math.min(delta, 0.05)
    const targetYaw = Math.atan2(dx, dz)
    let diff = targetYaw - group.rotation.y
    diff = Math.atan2(Math.sin(diff), Math.cos(diff))
    group.rotation.y += diff * (1 - Math.exp(-TURN_RATE * dt))

    // Subtle pulse between 0.75 and 0.95.
    const opacity = 0.92 + 0.08 * Math.sin(t * 5)
    if (headMat.current) headMat.current.opacity = opacity
    if (shaftMat.current) shaftMat.current.opacity = opacity
  })

  return (
    <group ref={groupRef} visible={false} scale={1.7}>
      {/* Chevron head: cone laid flat, tip toward local +z */}
      <mesh position={[0, 0, 0.4]} rotation={[Math.PI / 2, 0, 0]} renderOrder={999}>
        <coneGeometry args={[0.35, 0.8, 4]} />
        <meshBasicMaterial
          ref={headMat}
          color={ARROW_COLOR}
          transparent
          opacity={BASE_OPACITY}
          depthTest={false}
          depthWrite={false}
          toneMapped={false}
        />
      </mesh>

      {/* Shaft trailing behind the head */}
      <mesh position={[0, 0, -0.32]} renderOrder={999}>
        <boxGeometry args={[0.18, 0.06, 0.6]} />
        <meshBasicMaterial
          ref={shaftMat}
          color={ARROW_COLOR}
          transparent
          opacity={BASE_OPACITY}
          depthTest={false}
          depthWrite={false}
          toneMapped={false}
        />
      </mesh>
    </group>
  )
}
