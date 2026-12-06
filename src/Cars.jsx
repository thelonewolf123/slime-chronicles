import { Suspense, useEffect, useMemo, useRef } from 'react'
import { RigidBody, CuboidCollider } from '@react-three/rapier'
import { useGLTF, useKeyboardControls } from '@react-three/drei'
import { useFrame } from '@react-three/fiber'
import { Box3, Color, Quaternion, Vector3 } from 'three'
import { CELL, HALF_WORLD, ROAD, shared, useGame } from './store'

// Module-scope temps (never allocate in the frame loop)
const _quat = new Quaternion()
const _forward = new Vector3()
const _right = new Vector3()
const _lat = new Vector3()
const _tmp = new Vector3()

// Road center lines: x/z = -HALF_WORLD + k * CELL for k = 1..15
const ROADS = Array.from({ length: 15 }, (_, i) => -HALF_WORLD + (i + 1) * CELL)
const PARK_OFFSET = ROAD / 2 - 1.3
const LANE_OFFSET = ROAD / 4 - 0.5
const EDGE = HALF_WORLD - 8
const HINT = 'Press F to steal car'

// Kenney Car Kit models (CC0), served from /public/models/cars
const CAR_SCALE = 1.8
const PARKED_MODELS = ['sedan', 'sedan-sports', 'hatchback-sports', 'suv', 'suv-luxury', 'taxi', 'van', 'police']
const TRAFFIC_MODELS = ['sedan', 'suv', 'taxi', 'van', 'truck', 'delivery', 'ambulance', 'garbage-truck', 'firetruck', 'police']
const carUrl = (model) => `/models/cars/${model}.glb`
new Set([...PARKED_MODELS, ...TRAFFIC_MODELS]).forEach((m) => useGLTF.preload(carUrl(m)))
const pick = (rand, list) => list[Math.floor(rand() * list.length)]

function mulberry32(seed) {
  let a = seed >>> 0
  return function rand() {
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

function randomColor(rand) {
  return `#${new Color().setHSL(rand(), 0.6 + rand() * 0.3, 0.42 + rand() * 0.2).getHexString()}`
}

function isClearOfIntersections(along) {
  for (const road of ROADS) {
    if (Math.abs(along - road) <= 10) return false
  }
  return true
}

function makeSpawns() {
  const rand = mulberry32(20240607)
  const spawns = []

  // --- 50 parked cars, parallel to the road, offset from the center line ---
  while (spawns.length < 50) {
    const vertical = rand() < 0.5
    const line = ROADS[Math.floor(rand() * ROADS.length)]
    const side = rand() < 0.5 ? -1 : 1
    const along = -EDGE + rand() * EDGE * 2
    if (!isClearOfIntersections(along)) continue

    let x
    let z
    let yaw
    if (vertical) {
      x = line + side * PARK_OFFSET
      z = along
      yaw = rand() < 0.5 ? 0 : Math.PI
    } else {
      x = along
      z = line + side * PARK_OFFSET
      yaw = rand() < 0.5 ? Math.PI / 2 : -Math.PI / 2
    }

    spawns.push({
      id: `car-${spawns.length}`,
      position: [x, 1, z],
      yaw,
      color: randomColor(rand),
      model: pick(rand, PARKED_MODELS),
      traffic: false,
    })
  }

  // Always guarantee these two parked cars
  spawns[0] = {
    id: spawns[0].id,
    position: [4.5, 1, 14],
    yaw: 0,
    color: randomColor(rand),
    model: 'sedan-sports',
    traffic: false,
  }
  spawns[1] = {
    id: spawns[1].id,
    position: [-4.5, 1, -16],
    yaw: Math.PI,
    color: randomColor(rand),
    model: 'police',
    traffic: false,
  }

  // --- 20 traffic cars in a lane, heading along the road ---
  for (let i = 0; i < 20; i++) {
    const vertical = rand() < 0.5
    const line = ROADS[Math.floor(rand() * ROADS.length)]
    const dir = rand() < 0.5 ? -1 : 1
    const along = -EDGE + rand() * EDGE * 2

    let x
    let z
    let yaw
    if (vertical) {
      x = line + dir * LANE_OFFSET
      z = along
      yaw = dir > 0 ? 0 : Math.PI
    } else {
      x = along
      z = line + dir * LANE_OFFSET
      yaw = dir > 0 ? Math.PI / 2 : -Math.PI / 2
    }

    spawns.push({
      id: `traffic-${i}`,
      position: [x, 1, z],
      yaw,
      color: randomColor(rand),
      model: pick(rand, TRAFFIC_MODELS),
      traffic: true,
    })
  }

  return spawns
}

// Visual GLB plus a collider fitted to the model's bounding box
function CarBody({ model, wheelsRef }) {
  const { scene } = useGLTF(carUrl(model))
  const { clone, half } = useMemo(() => {
    const c = scene.clone(true)
    const wheels = []
    c.traverse((o) => {
      if (o.isMesh) o.castShadow = true
      if (o.name.startsWith('wheel')) wheels.push(o)
    })
    wheelsRef.current = wheels
    const size = new Box3().setFromObject(scene).getSize(new Vector3()).multiplyScalar(CAR_SCALE)
    return { clone: c, half: [size.x / 2, (size.y / 2) * 0.8, size.z / 2] }
  }, [scene, wheelsRef])

  return (
    <>
      <CuboidCollider args={half} position={[0, half[1] + 0.15, 0]} density={30} />
      <primitive object={clone} scale={CAR_SCALE} />
    </>
  )
}

function Car({ spawn, getKeys }) {
  const ref = useRef(null)
  const wheelsRef = useRef([])
  const wheelAngle = useRef(0)
  const speedRef = useRef(0)
  const timerRef = useRef(0)
  const trafficRef = useRef(spawn.traffic)
  const drivenRef = useRef(false)

  useEffect(() => {
    const rb = ref.current
    if (!rb) return undefined
    shared.cars.set(spawn.id, rb)
    return () => {
      shared.cars.delete(spawn.id)
    }
  }, [spawn.id])

  useFrame((_, rawDt) => {
    const rb = ref.current
    if (!rb) return

    const dt = Math.min(rawDt, 0.05)
    const translation = rb.translation()
    const linvel = rb.linvel()
    const state = useGame.getState()
    const controls = getKeys()

    // Fell through the world -> back to spawn
    if (translation.y < -10) {
      speedRef.current = 0
      rb.setTranslation({ x: spawn.position[0], y: spawn.position[1], z: spawn.position[2] }, true)
      rb.setLinvel({ x: 0, y: 0, z: 0 }, true)
      rb.setAngvel({ x: 0, y: 0, z: 0 }, true)
      return
    }

    const rot = rb.rotation()
    _quat.set(rot.x, rot.y, rot.z, rot.w)
    _forward.set(0, 0, 1).applyQuaternion(_quat)

    // Spin wheels with the measured forward speed
    const fwd = linvel.x * _forward.x + linvel.z * _forward.z
    wheelAngle.current += (fwd * dt) / (0.3 * CAR_SCALE)
    for (const w of wheelsRef.current) w.rotation.x = wheelAngle.current

    // --- Player driving ---
    if (state.carId === spawn.id) {
      drivenRef.current = true
      trafficRef.current = false

      let speed = speedRef.current
      if (controls.forward) {
        speed = Math.min(38, speed + 18 * dt)
      } else if (controls.backward) {
        if (speed > 0.5) speed = Math.max(-10, speed - 30 * dt)
        else speed = Math.max(-10, speed - 12 * dt)
      } else {
        speed *= 1 - 1.2 * dt
      }
      if (controls.jump) speed *= 1 - 3 * dt

      // Wall stop: measured forward speed collapsed compared to intent
      const f = linvel.x * _forward.x + linvel.y * _forward.y + linvel.z * _forward.z
      if (Math.abs(f) < Math.abs(speed) - 4) speed = f
      speedRef.current = speed

      const steer = (controls.left ? 1 : 0) - (controls.right ? 1 : 0)
      const steerScale = Math.max(-1, Math.min(1, speed / 8))
      rb.setAngvel({ x: 0, y: steer * 1.8 * steerScale, z: 0 }, true)

      _lat.set(linvel.x - _forward.x * f, 0, linvel.z - _forward.z * f)
      const keep = controls.jump ? 0.7 : 0.15
      rb.setLinvel(
        {
          x: _forward.x * speed + _lat.x * keep,
          y: linvel.y,
          z: _forward.z * speed + _lat.z * keep,
        },
        true,
      )

      shared.followPos.set(translation.x, translation.y, translation.z)
      shared.followYaw = Math.atan2(_forward.x, _forward.z)

      timerRef.current += dt
      if (timerRef.current >= 0.1) {
        timerRef.current = 0
        state.setSpeed(Math.round(Math.abs(speed) * 3.6))
      }
      return
    }

    // --- Traffic (never driven) ---
    if (trafficRef.current && !drivenRef.current) {
      let { x, y, z } = translation
      let teleported = false
      if (Math.abs(x) > HALF_WORLD - 10) {
        x = -Math.sign(x) * (HALF_WORLD - 16)
        teleported = true
      }
      if (Math.abs(z) > HALF_WORLD - 10) {
        z = -Math.sign(z) * (HALF_WORLD - 16)
        teleported = true
      }
      if (teleported) {
        rb.setTranslation({ x, y: Math.max(y, 1), z }, true)
        rb.setLinvel({ x: 0, y: 0, z: 0 }, true)
      }
      rb.setLinvel({ x: _forward.x * 10, y: linvel.y, z: _forward.z * 10 }, true)
      rb.setAngvel({ x: 0, y: 0, z: 0 }, true)
    }
  })

  return (
    <RigidBody
      ref={ref}
      colliders={false}
      position={spawn.position}
      rotation={[0, spawn.yaw, 0]}
      linearDamping={0.3}
      angularDamping={2}
      ccd
      enabledRotations={[false, true, false]}
    >
      <Suspense fallback={null}>
        <CarBody model={spawn.model} wheelsRef={wheelsRef} />
      </Suspense>
    </RigidBody>
  )
}

function CarController({ getKeys }) {
  const prevInteract = useRef(false)

  useFrame(() => {
    const pressed = !!getKeys().interact
    const edge = pressed && !prevInteract.current
    prevInteract.current = pressed

    const state = useGame.getState()

    if (state.mode === 'foot') {
      let nearestId = null
      let nearestDist = 6
      for (const [id, rb] of shared.cars) {
        const t = rb.translation()
        _tmp.set(t.x, t.y, t.z)
        const d = _tmp.distanceTo(shared.playerPos)
        if (d < nearestDist) {
          nearestDist = d
          nearestId = id
        }
      }

      if (nearestId !== null) {
        if (edge) state.enterCar(nearestId)
        else if (state.message !== HINT) state.setMessage(HINT)
      } else if (state.message === HINT) {
        state.setMessage('')
      }
      return
    }

    if (!edge || !state.carId) return
    const rb = shared.cars.get(state.carId)
    if (!rb) return

    const rot = rb.rotation()
    _quat.set(rot.x, rot.y, rot.z, rot.w)
    _right.set(1, 0, 0).applyQuaternion(_quat)

    const t = rb.translation()
    const lv = rb.linvel()
    shared.playerPos.set(t.x - _right.x * 2.5, t.y + 1, t.z - _right.z * 2.5)
    rb.setLinvel({ x: lv.x * 0.2, y: lv.y, z: lv.z * 0.2 }, true)

    state.setMessage('')
    state.exitCar()
  })

  return null
}

export default function Cars() {
  const spawns = useMemo(() => makeSpawns(), [])
  const [, getKeys] = useKeyboardControls()

  return (
    <>
      {spawns.map((spawn) => (
        <Car key={spawn.id} spawn={spawn} getKeys={getKeys} />
      ))}
      <CarController getKeys={getKeys} />
    </>
  )
}
