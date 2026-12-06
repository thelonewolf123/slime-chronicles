import { useEffect, useRef } from 'react'
import { useFrame, useThree } from '@react-three/fiber'
import * as THREE from 'three'
import { shared, useGame } from './store'
import { getHeight } from './worldgen'
import { firstHit } from './world/occluders'

// ---------------------------------------------------------------------------
// Genshin-style orbit camera driven by pointer lock.
//   - left click on the canvas locks the pointer (movement streams mousemove)
//   - right-button drag is the fallback when the lock is unavailable
//   - wheel zooms the orbit distance 4..14
// Frame data is read from `shared`; the smoothed camera position is local.
// ---------------------------------------------------------------------------

const MIN_DIST = 4
const MAX_DIST = 14
const DEFAULT_DIST = 8

const SENS_YAW = 0.0025
const SENS_PITCH = 0.002
const PITCH_MIN = -0.2
const PITCH_MAX = 1.2

const TARGET_HEIGHT = 1.2
const CAM_CLEARANCE = 1

// module-scope temps, reused every frame
const target = new THREE.Vector3()
const desired = new THREE.Vector3()

export default function CameraRig() {
  const { gl, camera } = useThree()

  const dist = useRef(DEFAULT_DIST)
  const smoothed = useRef(new THREE.Vector3())
  const initialized = useRef(false)
  const dragging = useRef(false)

  useEffect(() => {
    const el = gl.domElement
    if (!el) return

    const isPlaying = () => useGame.getState().phase === 'playing'

    const onMouseDown = (e) => {
      if (!isPlaying()) return
      if (e.button === 0) {
        // Pointer lock needs a user gesture; mousedown qualifies.
        const req = el.requestPointerLock?.()
        if (req && typeof req.catch === 'function') req.catch(() => {})
      } else if (e.button === 2) {
        dragging.current = true
      }
    }

    const onMouseUp = (e) => {
      if (e.button === 2) dragging.current = false
    }

    const onMouseMove = (e) => {
      const locked = document.pointerLockElement === el
      if (!locked && !dragging.current) return
      if (!isPlaying()) return
      shared.camYaw -= (e.movementX || 0) * SENS_YAW
      const pitch = shared.camPitch + (e.movementY || 0) * SENS_PITCH
      shared.camPitch = pitch < PITCH_MIN ? PITCH_MIN : pitch > PITCH_MAX ? PITCH_MAX : pitch
    }

    const onWheel = (e) => {
      e.preventDefault()
      const next = dist.current + e.deltaY * 0.006
      dist.current = next < MIN_DIST ? MIN_DIST : next > MAX_DIST ? MAX_DIST : next
    }

    const onContextMenu = (e) => e.preventDefault()

    // Dropping the lock (Esc) must also release the drag fallback.
    const onPointerLockChange = () => {
      if (document.pointerLockElement !== el) dragging.current = false
    }

    el.addEventListener('mousedown', onMouseDown)
    window.addEventListener('mouseup', onMouseUp)
    window.addEventListener('mousemove', onMouseMove)
    window.addEventListener('pointerlockchange', onPointerLockChange)
    el.addEventListener('wheel', onWheel, { passive: false })
    el.addEventListener('contextmenu', onContextMenu)

    return () => {
      el.removeEventListener('mousedown', onMouseDown)
      window.removeEventListener('mouseup', onMouseUp)
      window.removeEventListener('mousemove', onMouseMove)
      window.removeEventListener('pointerlockchange', onPointerLockChange)
      el.removeEventListener('wheel', onWheel)
      el.removeEventListener('contextmenu', onContextMenu)
      if (document.pointerLockElement === el) document.exitPointerLock?.()
    }
  }, [gl])

  useFrame((_, delta) => {
    const dt = Math.min(delta, 0.1)

    // Never hold the pointer captured while dialogue/title/death is up.
    if (useGame.getState().phase !== 'playing' && document.pointerLockElement === gl.domElement) {
      document.exitPointerLock?.()
    }

    const yaw = shared.camYaw
    const pitch = shared.camPitch
    const cosPitch = Math.cos(pitch)

    target.set(shared.playerPos.x, shared.playerPos.y + TARGET_HEIGHT, shared.playerPos.z)

    // Spherical offset; yaw 0 places the camera behind the target looking +z.
    desired.set(
      target.x - Math.sin(yaw) * cosPitch * dist.current,
      target.y + Math.sin(pitch) * dist.current,
      target.z - Math.cos(yaw) * cosPitch * dist.current,
    )

    // Don't let the camera dive into a hillside.
    const desiredFloor = getHeight(desired.x, desired.z) + CAM_CLEARANCE
    if (desired.y < desiredFloor) desired.y = desiredFloor

    // Don't let it end up inside a trunk, rock or building: pull in front.
    const hit = firstHit(target.x, target.y, target.z, desired.x, desired.y, desired.z)
    const blocked = hit < 1
    if (blocked) desired.lerpVectors(target, desired, Math.max(0.12, hit - 0.04))

    if (!initialized.current) {
      smoothed.current.copy(desired)
      initialized.current = true
    } else {
      // Frame-rate independent exponential smoothing.
      // Pull in fast when blocked (never glide through the obstacle), ease out slowly.
      const closer = desired.distanceToSquared(target) < smoothed.current.distanceToSquared(target)
      smoothed.current.lerp(desired, blocked && closer ? 1 - Math.exp(-40 * dt) : 1 - Math.exp(-12 * dt))
      const floor = getHeight(smoothed.current.x, smoothed.current.z) + CAM_CLEARANCE
      if (smoothed.current.y < floor) smoothed.current.y = floor
    }

    camera.position.copy(smoothed.current)
    camera.lookAt(target)
    camera.updateMatrixWorld()
  })

  return null
}
