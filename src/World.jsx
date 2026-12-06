import { useLayoutEffect, useMemo, useRef } from 'react'
import * as THREE from 'three'
import { RigidBody, CuboidCollider, CylinderCollider } from '@react-three/rapier'
import { BLOCK, ROAD, GRID, CELL, HALF_WORLD } from './store'

const SLAB_H = 0.3
const GROUND_SIZE = GRID * CELL + 200
const GROUND_HALF = GROUND_SIZE / 2
const PARK_BLOCKS = [GRID / 2 - 1, GRID / 2]
const WALL_EDGE = HALF_WORLD + 2
const WALL_HALF_LENGTH = HALF_WORLD + 4
const WALL_HALF_HEIGHT = 30
const LAMP_HEIGHT = 6
const LAMP_OFFSET = ROAD / 2 + 2
const DASH_STEP = 8.5

// Muted concrete / brick / glass tones for the towers
const BUILDING_PALETTE = [
  '#8d9094', '#9b8e7e', '#79828c', '#717c74', '#a08e7b',
  '#84817c', '#5f6a76', '#95897d', '#7f7d86', '#6e7a72',
]

// Seeded PRNG so the city is identical on every load
function mulberry32(seed) {
  let a = seed >>> 0
  return function random() {
    a |= 0
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

const blockCenter = (i) => -HALF_WORLD + CELL / 2 + i * CELL
const isParkBlock = (i, j) => PARK_BLOCKS.includes(i) && PARK_BLOCKS.includes(j)

function buildLayout() {
  const rand = mulberry32(0xc0ffee)
  const slabs = []
  const buildings = []
  const lanes = []
  const trees = []
  const lamps = []

  for (let i = 0; i < GRID; i++) {
    for (let j = 0; j < GRID; j++) {
      const cx = blockCenter(i)
      const cz = blockCenter(j)
      const park = isParkBlock(i, j)

      slabs.push({
        x: cx,
        z: cz,
        color: park
          ? new THREE.Color('#4c7a44').offsetHSL((rand() - 0.5) * 0.02, 0.02, (rand() - 0.5) * 0.05)
          : new THREE.Color('#bfc2c6').offsetHSL(0, 0, (rand() - 0.5) * 0.05),
      })

      // Central 2x2 blocks are a park: grass, trees, no buildings
      if (park) {
        const spots = []
        for (let n = 0; n < 6; n++) {
          let px = cx
          let pz = cz
          let placed = false
          for (let attempt = 0; attempt < 24 && !placed; attempt++) {
            px = cx + (rand() * 2 - 1) * (BLOCK / 2 - 6)
            pz = cz + (rand() * 2 - 1) * (BLOCK / 2 - 6)
            placed = spots.every((s) => (s.x - px) ** 2 + (s.z - pz) ** 2 > 49)
          }
          if (!placed) continue
          spots.push({ x: px, z: pz })
          trees.push({
            x: px,
            z: pz,
            trunkH: 3 + rand() * 1.5,
            trunkR: 0.22 + rand() * 0.14,
            folH: 5 + rand() * 2.5,
            folR: 1.8 + rand() * 0.9,
            color: new THREE.Color().setHSL(
              0.24 + rand() * 0.08,
              0.32 + rand() * 0.14,
              0.24 + rand() * 0.1,
            ),
          })
        }
        continue
      }

      // Buildings only on the checkerboard blocks
      if ((i + j) % 2 !== 0) continue

      // Split the block into four quadrants and fill 1-4 of them
      const slots = [
        [-10, -10],
        [10, -10],
        [-10, 10],
        [10, 10],
      ]
      for (let s = slots.length - 1; s > 0; s--) {
        const t = Math.floor(rand() * (s + 1))
        const tmp = slots[s]
        slots[s] = slots[t]
        slots[t] = tmp
      }

      const count = 1 + Math.floor(rand() * 4)
      for (let s = 0; s < count; s++) {
        const w = 10 + rand() * 8
        const d = 10 + rand() * 8
        const h = 15 + rand() * 75
        const [sx, sz] = slots[s]
        const color = new THREE.Color(BUILDING_PALETTE[Math.floor(rand() * BUILDING_PALETTE.length)])
        color.offsetHSL((rand() - 0.5) * 0.015, (rand() - 0.5) * 0.06, (rand() - 0.5) * 0.09)
        buildings.push({
          x: cx + sx + (rand() * 2 - 1) * (10 - w / 2),
          z: cz + sz + (rand() * 2 - 1) * (10 - d / 2),
          w,
          d,
          h,
          color,
        })
      }
    }
  }

  // Dashed lane markings along every internal road centre
  const dashStart = -HALF_WORLD + 4
  const dashEnd = HALF_WORLD - 4
  const nearIntersection = (t) => {
    const r = (((t + HALF_WORLD) % CELL) + CELL) % CELL
    return r < ROAD / 2 + 2 || r > CELL - ROAD / 2 - 2
  }
  for (let k = 1; k < GRID; k++) {
    const c = -HALF_WORLD + k * CELL
    for (let z = dashStart; z <= dashEnd; z += DASH_STEP) {
      if (!nearIntersection(z)) lanes.push({ x: c, z, alongX: false })
    }
    for (let x = dashStart; x <= dashEnd; x += DASH_STEP) {
      if (!nearIntersection(x)) lanes.push({ x, z: c, alongX: true })
    }
  }

  // Lamp posts on a deterministic subset of road corners
  for (let kx = 1; kx < GRID; kx++) {
    for (let kz = 1; kz < GRID; kz++) {
      if ((kx * 7 + kz * 11) % 5 !== 0) continue
      const cx = -HALF_WORLD + kx * CELL
      const cz = -HALF_WORLD + kz * CELL
      lamps.push({ x: cx + LAMP_OFFSET, z: cz + LAMP_OFFSET })
      lamps.push({ x: cx - LAMP_OFFSET, z: cz - LAMP_OFFSET })
    }
  }

  return { slabs, buildings, lanes, trees, lamps }
}

const dummy = new THREE.Object3D()
const scratchColor = new THREE.Color()

function fillInstances(mesh, items, apply) {
  if (!mesh) return
  for (let i = 0; i < items.length; i++) {
    dummy.position.set(0, 0, 0)
    dummy.rotation.set(0, 0, 0)
    dummy.scale.set(1, 1, 1)
    const color = apply(items[i], dummy)
    dummy.updateMatrix()
    mesh.setMatrixAt(i, dummy.matrix)
    if (color) {
      scratchColor.copy(color)
      mesh.setColorAt(i, scratchColor)
    }
  }
  mesh.instanceMatrix.needsUpdate = true
  if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true
}

export default function World() {
  const layout = useMemo(buildLayout, [])

  const slabsRef = useRef(null)
  const buildingsRef = useRef(null)
  const lanesRef = useRef(null)
  const trunksRef = useRef(null)
  const foliageRef = useRef(null)
  const polesRef = useRef(null)
  const headsRef = useRef(null)

  useLayoutEffect(() => {
    fillInstances(slabsRef.current, layout.slabs, (s, o) => {
      o.position.set(s.x, SLAB_H / 2, s.z)
      o.scale.set(BLOCK, SLAB_H, BLOCK)
      return s.color
    })

    fillInstances(buildingsRef.current, layout.buildings, (b, o) => {
      o.position.set(b.x, SLAB_H + b.h / 2, b.z)
      o.scale.set(b.w, b.h, b.d)
      return b.color
    })

    fillInstances(lanesRef.current, layout.lanes, (l, o) => {
      o.position.set(l.x, 0.03, l.z)
      o.rotation.y = l.alongX ? Math.PI / 2 : 0
      return null
    })

    fillInstances(trunksRef.current, layout.trees, (t, o) => {
      o.position.set(t.x, SLAB_H + t.trunkH / 2, t.z)
      o.scale.set(t.trunkR, t.trunkH, t.trunkR)
      return null
    })

    fillInstances(foliageRef.current, layout.trees, (t, o) => {
      o.position.set(t.x, SLAB_H + t.trunkH + t.folH / 2 - 0.5, t.z)
      o.scale.set(t.folR, t.folH, t.folR)
      return t.color
    })

    fillInstances(polesRef.current, layout.lamps, (l, o) => {
      o.position.set(l.x, SLAB_H + LAMP_HEIGHT / 2, l.z)
      o.scale.set(1, LAMP_HEIGHT, 1)
      return null
    })

    fillInstances(headsRef.current, layout.lamps, (l, o) => {
      o.position.set(l.x, SLAB_H + LAMP_HEIGHT, l.z)
      return null
    })
  }, [layout])

  return (
    <>
      {/* Asphalt ground with a solid collider whose top is at y = 0 */}
      <RigidBody type="fixed" colliders={false}>
        <CuboidCollider
          args={[GROUND_HALF, 5, GROUND_HALF]}
          position={[0, -5, 0]}
        />
        <mesh rotation={[-Math.PI / 2, 0, 0]} receiveShadow>
          <planeGeometry args={[GROUND_SIZE, GROUND_SIZE]} />
          <meshStandardMaterial color="#20242a" roughness={0.96} metalness={0} />
        </mesh>
      </RigidBody>

      {/* All city colliders live in this single fixed body */}
      <RigidBody type="fixed" colliders={false}>
        {layout.slabs.map((s, i) => (
          <CuboidCollider
            key={`slab-${i}`}
            args={[BLOCK / 2, SLAB_H / 2, BLOCK / 2]}
            position={[s.x, SLAB_H / 2, s.z]}
          />
        ))}

        {layout.buildings.map((b, i) => (
          <CuboidCollider
            key={`building-${i}`}
            args={[b.w / 2, b.h / 2, b.d / 2]}
            position={[b.x, SLAB_H + b.h / 2, b.z]}
          />
        ))}

        {layout.lamps.map((l, i) => (
          <CylinderCollider
            key={`lamp-${i}`}
            args={[LAMP_HEIGHT / 2, 0.18]}
            position={[l.x, SLAB_H + LAMP_HEIGHT / 2, l.z]}
          />
        ))}

        {/* Invisible world boundary */}
        <CuboidCollider
          args={[1, WALL_HALF_HEIGHT, WALL_HALF_LENGTH]}
          position={[WALL_EDGE, WALL_HALF_HEIGHT, 0]}
        />
        <CuboidCollider
          args={[1, WALL_HALF_HEIGHT, WALL_HALF_LENGTH]}
          position={[-WALL_EDGE, WALL_HALF_HEIGHT, 0]}
        />
        <CuboidCollider
          args={[WALL_HALF_LENGTH, WALL_HALF_HEIGHT, 1]}
          position={[0, WALL_HALF_HEIGHT, WALL_EDGE]}
        />
        <CuboidCollider
          args={[WALL_HALF_LENGTH, WALL_HALF_HEIGHT, 1]}
          position={[0, WALL_HALF_HEIGHT, -WALL_EDGE]}
        />
      </RigidBody>

      {/* Raised sidewalk / park slabs */}
      <instancedMesh
        ref={slabsRef}
        args={[null, null, layout.slabs.length]}
        receiveShadow
        frustumCulled={false}
      >
        <boxGeometry args={[1, 1, 1]} />
        <meshStandardMaterial color="#ffffff" roughness={0.9} metalness={0} />
      </instancedMesh>

      {/* Every building in one instanced draw call */}
      <instancedMesh
        ref={buildingsRef}
        args={[null, null, layout.buildings.length]}
        castShadow
        receiveShadow
        frustumCulled={false}
      >
        <boxGeometry args={[1, 1, 1]} />
        <meshStandardMaterial color="#ffffff" roughness={0.78} metalness={0.06} />
      </instancedMesh>

      {/* Dashed lane markings */}
      <instancedMesh
        ref={lanesRef}
        args={[null, null, layout.lanes.length]}
        frustumCulled={false}
      >
        <boxGeometry args={[0.4, 0.04, 3.5]} />
        <meshStandardMaterial color="#e9e9e4" roughness={0.9} metalness={0} />
      </instancedMesh>

      {/* Park trees: instanced trunks + instanced foliage */}
      <instancedMesh
        ref={trunksRef}
        args={[null, null, layout.trees.length]}
        castShadow
        receiveShadow
        frustumCulled={false}
      >
        <cylinderGeometry args={[0.85, 1, 1, 8]} />
        <meshStandardMaterial color="#5a4632" roughness={0.95} metalness={0} />
      </instancedMesh>

      <instancedMesh
        ref={foliageRef}
        args={[null, null, layout.trees.length]}
        castShadow
        receiveShadow
        frustumCulled={false}
      >
        <coneGeometry args={[1, 1, 10]} />
        <meshStandardMaterial color="#ffffff" roughness={0.9} metalness={0} />
      </instancedMesh>

      {/* Lamp posts */}
      <instancedMesh
        ref={polesRef}
        args={[null, null, layout.lamps.length]}
        castShadow
        frustumCulled={false}
      >
        <cylinderGeometry args={[0.14, 0.18, 1, 8]} />
        <meshStandardMaterial color="#3b3e42" roughness={0.6} metalness={0.55} />
      </instancedMesh>

      <instancedMesh
        ref={headsRef}
        args={[null, null, layout.lamps.length]}
        frustumCulled={false}
      >
        <sphereGeometry args={[0.3, 10, 8]} />
        <meshStandardMaterial
          color="#ffe2a8"
          emissive="#ffbf66"
          emissiveIntensity={0.8}
          roughness={0.4}
          metalness={0}
        />
      </instancedMesh>
    </>
  )
}
