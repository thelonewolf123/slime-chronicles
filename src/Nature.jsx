import { useLayoutEffect, useMemo, useRef } from 'react'
import { useFrame } from '@react-three/fiber'
import { RigidBody, CuboidCollider, CylinderCollider, BallCollider } from '@react-three/rapier'
import * as THREE from 'three'
import { WORLD_HALF, WATER_LEVEL, LANDMARKS, getHeight, getBiome, seededRandom } from './worldgen'

// ---------------------------------------------------------------------------
// Nature: deterministic low-poly trees, grass, flowers, rocks, the Emberfall
// village, the Skyreach Shrine and the Glimmer Pond decorations.
// Everything is laid out once with seededRandom(777) and getHeight().
// ---------------------------------------------------------------------------

const RNG_SEED = 777
const TREE_TARGET = 1800
const GRASS_TARGET = 25000
const FLOWER_TARGET = 3000
const ROCK_TARGET = 400
const RING_ROCK_TARGET = 50

const C_TRUNK = new THREE.Color('#7a5230')
const C_CANOPY_A = new THREE.Color('#5cae3f')
const C_CANOPY_B = new THREE.Color('#3f8f32')
const C_PINE = new THREE.Color('#2f6b3a')
const C_PINE_DARK = new THREE.Color('#24512d')
const C_ROCK_A = new THREE.Color('#8d8d8d')
const C_ROCK_B = new THREE.Color('#6e6e6e')
const C_WALL = new THREE.Color('#efe2c4')
const C_ROOF = new THREE.Color('#b5523b')
const C_STONE = new THREE.Color('#b9b3a6')

const GRASS_GREENS = [
  new THREE.Color('#6fbf4a'),
  new THREE.Color('#559f38'),
  new THREE.Color('#7fca55'),
  new THREE.Color('#4c8f33'),
]

const FLOWER_COLORS = [
  new THREE.Color('#f7f4ec'),
  new THREE.Color('#f2a6c4'),
  new THREE.Color('#f6d85a'),
  new THREE.Color('#b08be8'),
]

const dist2 = (x, z, [lx, lz]) => Math.hypot(x - lx, z - lz)

function makeTreeLayout(rnd) {
  const trees = []
  const maxAttempts = 40000

  for (let i = 0; i < maxAttempts && trees.length < TREE_TARGET; i++) {
    const x = (rnd() * 2 - 1) * (WORLD_HALF - 20)
    const z = (rnd() * 2 - 1) * (WORLD_HALF - 20)

    // Keep landmarks clear.
    if (dist2(x, z, LANDMARKS.spawn) < 25) continue
    if (dist2(x, z, LANDMARKS.village) < 50) continue
    if (dist2(x, z, LANDMARKS.shrine) < 40) continue

    const h = getHeight(x, z)
    const biome = getBiome(x, z, h)
    if (biome !== 'forest' && biome !== 'grass') continue
    if (biome === 'grass' && rnd() > 0.08) continue // sparse in open grass

    const pineChance = biome === 'forest' ? 0.55 : 0.25
    const kind = rnd() < pineChance ? 'pine' : 'broadleaf'
    const scale = 0.8 + rnd() * 0.8
    const rot = rnd() * Math.PI * 2
    const colorT = rnd()

    trees.push({ x, z, y: h, scale, rot, kind, colorT })
  }

  // Split once so each instanced part only walks the trees it needs.
  const broadleaf = []
  const pine = []
  for (const t of trees) (t.kind === 'pine' ? pine : broadleaf).push(t)

  // Only trees near the playable start / forest edge get physics colliders.
  const colliderTrees = trees.filter(
    (t) => Math.hypot(t.x, t.z) < 250 || dist2(t.x, t.z, LANDMARKS.forestEdge) < 60,
  )

  return { trees, broadleaf, pine, colliderTrees }
}

function makeGrassLayout(rnd) {
  const tufts = []
  const flowers = []
  const R = 300

  // Tufts: polar sampling keeps every attempt inside the 300u circle.
  for (let i = 0; i < 130000 && tufts.length < GRASS_TARGET; i++) {
    const a = rnd() * Math.PI * 2
    const r = Math.sqrt(rnd()) * R
    const x = Math.cos(a) * r
    const z = Math.sin(a) * r
    const h = getHeight(x, z)
    const biome = getBiome(x, z, h)
    if (biome !== 'grass' && biome !== 'forest') continue
    if (h < WATER_LEVEL + 0.7) continue

    tufts.push({
      x,
      z,
      y: h,
      w: 0.8 + rnd() * 0.6,
      height: 0.6 + rnd() * 0.5,
      rot: rnd() * Math.PI * 2,
      color: (rnd() * GRASS_GREENS.length) | 0,
    })
  }

  for (let i = 0; i < 30000 && flowers.length < FLOWER_TARGET; i++) {
    const a = rnd() * Math.PI * 2
    const r = Math.sqrt(rnd()) * R
    const x = Math.cos(a) * r
    const z = Math.sin(a) * r
    const h = getHeight(x, z)
    const biome = getBiome(x, z, h)
    if (biome !== 'grass' && biome !== 'forest') continue
    if (h < WATER_LEVEL + 0.7) continue

    flowers.push({
      x,
      z,
      y: h + 0.28,
      scale: 0.8 + rnd() * 0.7,
      color: (rnd() * FLOWER_COLORS.length) | 0,
    })
  }

  return { tufts, flowers }
}

function makeRockLayout(rnd) {
  const rocks = []

  for (let i = 0; i < 8000 && rocks.length < ROCK_TARGET; i++) {
    const x = (rnd() * 2 - 1) * (WORLD_HALF - 15)
    const z = (rnd() * 2 - 1) * (WORLD_HALF - 15)
    const h = getHeight(x, z)
    const biome = getBiome(x, z, h)
    if (biome !== 'grass' && biome !== 'rock') continue

    const scale = 0.6 + rnd() * 2.4
    rocks.push({
      x,
      z,
      y: h + scale * 0.35,
      scale,
      rx: rnd() * 0.5,
      ry: rnd() * Math.PI * 2,
      rz: rnd() * 0.5,
      colorT: rnd(),
    })
  }

  // A handful of big boulders hugging the mountain ring.
  for (let i = 0; i < RING_ROCK_TARGET; i++) {
    const a = rnd() * Math.PI * 2
    const r = 390 + rnd() * 165
    const x = Math.cos(a) * r
    const z = Math.sin(a) * r
    const h = getHeight(x, z)
    const scale = 4 + rnd() * 3
    rocks.push({
      x,
      z,
      y: h + scale * 0.3,
      scale,
      rx: rnd() * 0.4,
      ry: rnd() * Math.PI * 2,
      rz: rnd() * 0.4,
      colorT: rnd(),
    })
  }

  const colliderRocks = rocks.filter(
    (r) => r.scale > 1.5 && Math.hypot(r.x, r.z) < 300,
  )

  return { rocks, colliderRocks }
}

function makeVillageLayout(rnd) {
  const [vx, vz] = LANDMARKS.village
  const houses = []
  const count = 8
  const radius = 22

  for (let i = 0; i < count; i++) {
    const angle = (i / count) * Math.PI * 2
    const x = vx + Math.cos(angle) * radius
    const z = vz + Math.sin(angle) * radius
    houses.push({
      x,
      z,
      y: getHeight(x, z),
      angle,
      facing: -Math.PI / 2 - angle, // local +z points back toward the campfire
      lean: (rnd() - 0.5) * 0.02,
    })
  }

  const [cx, cz] = LANDMARKS.village
  const campfireY = getHeight(cx, cz)

  const fence = []
  const posts = 40
  for (let i = 0; i < posts; i++) {
    const a = (i / posts) * Math.PI * 2
    const x = vx + Math.cos(a) * 35
    const z = vz + Math.sin(a) * 35
    fence.push({ x, z, y: getHeight(x, z), rot: -a })
  }

  return { houses, campfire: { x: cx, z: cz, y: campfireY }, fence }
}

function makeShrineLayout(rnd) {
  const [sx, sz] = LANDMARKS.shrine
  const summitY = getHeight(sx, sz)
  const pillars = []

  for (let i = 0; i < 8; i++) {
    const a = (i / 8) * Math.PI * 2
    const x = sx + Math.cos(a) * 18
    const z = sz + Math.sin(a) * 18
    const base = getHeight(x, z)
    const height = 3 + rnd() * 6
    // Broken tops: no two pillars quite the same.
    const broken = rnd() < 0.4
    pillars.push({
      x,
      z,
      base,
      height: broken ? height * (0.55 + rnd() * 0.3) : height,
      radius: 0.8 + rnd() * 0.25,
      tiltX: (rnd() - 0.5) * 0.16,
      tiltZ: (rnd() - 0.5) * 0.16,
      rot: rnd() * Math.PI,
    })
  }

  return { summit: [sx, sz], summitY, pillars }
}

function makePondLayout(rnd) {
  const [px, pz] = LANDMARKS.pond
  const pads = []
  for (let i = 0; i < 10; i++) {
    const a = rnd() * Math.PI * 2
    const r = Math.sqrt(rnd()) * 12
    pads.push({
      x: px + Math.cos(a) * r,
      z: pz + Math.sin(a) * r,
      radius: 0.6 + rnd() * 0.9,
      rot: rnd() * Math.PI * 2,
      colorT: rnd(),
    })
  }
  return pads
}

export default function Nature() {
  const rnd = useMemo(() => seededRandom(RNG_SEED), [])

  const layouts = useMemo(() => {
    const trees = makeTreeLayout(rnd)
    const grass = makeGrassLayout(rnd)
    const rocks = makeRockLayout(rnd)
    const village = makeVillageLayout(rnd)
    const shrine = makeShrineLayout(rnd)
    const lilies = makePondLayout(rnd)
    return { ...trees, ...grass, ...rocks, village, shrine, lilies }
  }, [rnd])

  const { broadleaf, pine, colliderTrees, tufts, flowers, rocks, colliderRocks } = layouts
  const { houses, campfire, fence } = layouts.village
  const { summitY, pillars } = layouts.shrine
  const lilies = layouts.lilies

  const trunkRef = useRef(null)
  const canopyRef = useRef(null)
  const pineTrunkRef = useRef(null)
  const pineConeLowRef = useRef(null)
  const pineConeHighRef = useRef(null)
  const grassRef = useRef(null)
  const flowerRef = useRef(null)
  const rockRef = useRef(null)
  const fenceRef = useRef(null)
  const crystalRef = useRef(null)

  const windUniform = useRef({ value: 0 })

  // Grass material with a small, self-contained wind vertex offset.
  const grassMaterial = useMemo(() => {
    const mat = new THREE.MeshStandardMaterial({
      color: '#ffffff',
      roughness: 1,
      metalness: 0,
      side: THREE.DoubleSide,
    })
    mat.onBeforeCompile = (shader) => {
      shader.uniforms.uNatureTime = windUniform.current
      shader.vertexShader = shader.vertexShader.replace(
        '#include <common>',
        '#include <common>\nuniform float uNatureTime;',
      )
      shader.vertexShader = shader.vertexShader.replace(
        '#include <begin_vertex>',
        `#include <begin_vertex>
        #ifdef USE_INSTANCING
          float windPhase = instanceMatrix[3].x * 0.21 + instanceMatrix[3].z * 0.17;
          float windBend = max(transformed.y + 0.5, 0.0);
          transformed.x += sin(uNatureTime * 1.5 + windPhase) * windBend * 0.18;
          transformed.z += cos(uNatureTime * 1.1 + windPhase * 1.3) * windBend * 0.12;
        #endif`,
      )
    }
    mat.customProgramCacheKey = () => 'nature-grass-wind'
    return mat
  }, [])

  const dummy = useMemo(() => new THREE.Object3D(), [])
  const color = useMemo(() => new THREE.Color(), [])

  // -------------------------------------------------------------------------
  // Instancing helpers
  // -------------------------------------------------------------------------
  useLayoutEffect(() => {
    const mesh = trunkRef.current
    if (!mesh) return
    for (let i = 0; i < broadleaf.length; i++) {
      const t = broadleaf[i]
      dummy.position.set(t.x, t.y + 2 * t.scale, t.z)
      dummy.rotation.set(0, t.rot, 0)
      dummy.scale.setScalar(t.scale)
      dummy.updateMatrix()
      mesh.setMatrixAt(i, dummy.matrix)
    }
    mesh.instanceMatrix.needsUpdate = true
  }, [broadleaf, dummy])

  useLayoutEffect(() => {
    const mesh = canopyRef.current
    if (!mesh) return
    for (let i = 0; i < broadleaf.length; i++) {
      const t = broadleaf[i]
      const spread = t.scale * (0.92 + t.colorT * 0.18)
      dummy.position.set(t.x, t.y + 4.3 * t.scale, t.z)
      dummy.rotation.set(0, t.rot * 1.7, 0)
      dummy.scale.set(spread, spread * 0.94, spread)
      dummy.updateMatrix()
      mesh.setMatrixAt(i, dummy.matrix)
      color.copy(C_CANOPY_A).lerp(C_CANOPY_B, t.colorT)
      mesh.setColorAt(i, color)
    }
    mesh.instanceMatrix.needsUpdate = true
    if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true
  }, [broadleaf, dummy, color])

  useLayoutEffect(() => {
    const mesh = pineTrunkRef.current
    if (!mesh) return
    for (let i = 0; i < pine.length; i++) {
      const t = pine[i]
      dummy.position.set(t.x, t.y + 1.5 * t.scale, t.z)
      dummy.rotation.set(0, t.rot, 0)
      dummy.scale.setScalar(t.scale)
      dummy.updateMatrix()
      mesh.setMatrixAt(i, dummy.matrix)
    }
    mesh.instanceMatrix.needsUpdate = true
  }, [pine, dummy])

  const fillPineCones = (ref, localY, radiusScale, heightScale) => {
    const mesh = ref.current
    if (!mesh) return
    for (let i = 0; i < pine.length; i++) {
      const t = pine[i]
      dummy.position.set(t.x, t.y + localY * t.scale, t.z)
      dummy.rotation.set(0, t.rot, 0)
      dummy.scale.set(t.scale * radiusScale, t.scale * heightScale, t.scale * radiusScale)
      dummy.updateMatrix()
      mesh.setMatrixAt(i, dummy.matrix)
      color.copy(C_PINE).lerp(C_PINE_DARK, t.colorT * 0.6)
      mesh.setColorAt(i, color)
    }
    mesh.instanceMatrix.needsUpdate = true
    if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true
  }

  useLayoutEffect(() => {
    fillPineCones(pineConeLowRef, 3, 1, 1)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [pine, dummy, color])

  useLayoutEffect(() => {
    fillPineCones(pineConeHighRef, 4.7, 0.72, 0.87)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [pine, dummy, color])

  useLayoutEffect(() => {
    const mesh = grassRef.current
    if (!mesh) return
    for (let i = 0; i < tufts.length; i++) {
      const t = tufts[i]
      dummy.position.set(t.x, t.y + t.height * 0.5, t.z)
      dummy.rotation.set(0, t.rot, 0)
      dummy.scale.set(t.w, t.height, t.w)
      dummy.updateMatrix()
      mesh.setMatrixAt(i, dummy.matrix)
      mesh.setColorAt(i, GRASS_GREENS[t.color])
    }
    mesh.instanceMatrix.needsUpdate = true
    if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true
  }, [tufts, dummy])

  useLayoutEffect(() => {
    const mesh = flowerRef.current
    if (!mesh) return
    for (let i = 0; i < flowers.length; i++) {
      const t = flowers[i]
      dummy.position.set(t.x, t.y, t.z)
      dummy.rotation.set(0, 0, 0)
      dummy.scale.setScalar(t.scale)
      dummy.updateMatrix()
      mesh.setMatrixAt(i, dummy.matrix)
      mesh.setColorAt(i, FLOWER_COLORS[t.color])
    }
    mesh.instanceMatrix.needsUpdate = true
    if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true
  }, [flowers, dummy])

  useLayoutEffect(() => {
    const mesh = rockRef.current
    if (!mesh) return
    for (let i = 0; i < rocks.length; i++) {
      const r = rocks[i]
      dummy.position.set(r.x, r.y, r.z)
      dummy.rotation.set(r.rx, r.ry, r.rz)
      dummy.scale.set(r.scale * 0.95, r.scale * 0.82, r.scale * 1.05)
      dummy.updateMatrix()
      mesh.setMatrixAt(i, dummy.matrix)
      color.copy(C_ROCK_A).lerp(C_ROCK_B, r.colorT)
      mesh.setColorAt(i, color)
    }
    mesh.instanceMatrix.needsUpdate = true
    if (mesh.instanceColor) mesh.instanceColor.needsUpdate = true
  }, [rocks, dummy, color])

  useLayoutEffect(() => {
    const mesh = fenceRef.current
    if (!mesh) return
    for (let i = 0; i < fence.length; i++) {
      const f = fence[i]
      dummy.position.set(f.x, f.y + 0.8, f.z)
      dummy.rotation.set(0, f.rot, 0)
      dummy.scale.setScalar(1)
      dummy.updateMatrix()
      mesh.setMatrixAt(i, dummy.matrix)
    }
    mesh.instanceMatrix.needsUpdate = true
  }, [fence, dummy])

  // -------------------------------------------------------------------------
  // Animation
  // -------------------------------------------------------------------------
  useFrame((state) => {
    const t = state.clock.elapsedTime
    windUniform.current.value = t

    const crystal = crystalRef.current
    if (crystal) {
      crystal.rotation.y = t * 0.55
      crystal.position.y = summitY + 6.2 + Math.sin(t * 1.35) * 0.45
      crystal.rotation.x = Math.sin(t * 0.8) * 0.12
    }
  })

  return (
    <group>
      {/* ---------------------------------------------------------------- */}
      {/* Broadleaf trees                                                    */}
      {/* ---------------------------------------------------------------- */}
      <instancedMesh
        ref={trunkRef}
        args={[undefined, undefined, broadleaf.length]}
        castShadow
        receiveShadow
        frustumCulled={false}
      >
        <cylinderGeometry args={[0.34, 0.52, 4, 6]} />
        <meshStandardMaterial color={C_TRUNK} roughness={0.95} metalness={0} flatShading />
      </instancedMesh>

      <instancedMesh
        ref={canopyRef}
        args={[undefined, undefined, broadleaf.length]}
        castShadow
        receiveShadow
        frustumCulled={false}
      >
        <icosahedronGeometry args={[2.4, 1]} />
        <meshStandardMaterial color="#ffffff" roughness={0.9} metalness={0} flatShading />
      </instancedMesh>

      {/* ---------------------------------------------------------------- */}
      {/* Pine trees                                                         */}
      {/* ---------------------------------------------------------------- */}
      <instancedMesh
        ref={pineTrunkRef}
        args={[undefined, undefined, pine.length]}
        castShadow
        receiveShadow
        frustumCulled={false}
      >
        <cylinderGeometry args={[0.28, 0.42, 3, 5]} />
        <meshStandardMaterial color={C_TRUNK} roughness={0.95} metalness={0} flatShading />
      </instancedMesh>

      <instancedMesh
        ref={pineConeLowRef}
        args={[undefined, undefined, pine.length]}
        castShadow
        receiveShadow
        frustumCulled={false}
      >
        <coneGeometry args={[2, 3, 7]} />
        <meshStandardMaterial color="#ffffff" roughness={0.9} metalness={0} flatShading />
      </instancedMesh>

      <instancedMesh
        ref={pineConeHighRef}
        args={[undefined, undefined, pine.length]}
        castShadow
        receiveShadow
        frustumCulled={false}
      >
        <coneGeometry args={[1.5, 2.6, 7]} />
        <meshStandardMaterial color="#ffffff" roughness={0.9} metalness={0} flatShading />
      </instancedMesh>

      {/* Tree colliders — a single fixed body for the whole forest. */}
      <RigidBody type="fixed" colliders={false} friction={1}>
        {colliderTrees.map((t, i) => (
          <CylinderCollider
            key={`tree-col-${i}`}
            args={[3, 0.5]}
            position={[t.x, t.y + 3, t.z]}
          />
        ))}
      </RigidBody>

      {/* ---------------------------------------------------------------- */}
      {/* Grass + flowers                                                    */}
      {/* ---------------------------------------------------------------- */}
      <instancedMesh
        ref={grassRef}
        args={[undefined, undefined, tufts.length]}
        material={grassMaterial}
        frustumCulled={false}
      >
        <coneGeometry args={[0.09, 1, 3, 1, true]} />
      </instancedMesh>

      <instancedMesh
        ref={flowerRef}
        args={[undefined, undefined, flowers.length]}
        frustumCulled={false}
      >
        <icosahedronGeometry args={[0.15, 0]} />
        <meshStandardMaterial color="#ffffff" roughness={0.7} metalness={0} flatShading />
      </instancedMesh>

      {/* ---------------------------------------------------------------- */}
      {/* Rocks                                                              */}
      {/* ---------------------------------------------------------------- */}
      <instancedMesh
        ref={rockRef}
        args={[undefined, undefined, rocks.length]}
        castShadow
        receiveShadow
        frustumCulled={false}
      >
        <dodecahedronGeometry args={[1, 0]} />
        <meshStandardMaterial color="#ffffff" roughness={0.95} metalness={0.02} flatShading />
      </instancedMesh>

      <RigidBody type="fixed" colliders={false} friction={1}>
        {colliderRocks.map((r, i) => (
          <BallCollider
            key={`rock-col-${i}`}
            args={[r.scale * 0.8]}
            position={[r.x, r.y, r.z]}
          />
        ))}
      </RigidBody>

      {/* ---------------------------------------------------------------- */}
      {/* Emberfall village                                                  */}
      {/* ---------------------------------------------------------------- */}
      <group>
        {houses.map((h, i) => (
          <group key={`house-${i}`} position={[h.x, h.y, h.z]} rotation={[h.lean, h.facing, 0]}>
            {/* Walls */}
            <mesh castShadow receiveShadow position={[0, 2, 0]}>
              <boxGeometry args={[6, 4, 6]} />
              <meshStandardMaterial color={C_WALL} roughness={0.85} metalness={0} />
            </mesh>
            {/* Roof */}
            <mesh castShadow receiveShadow position={[0, 5.75, 0]} rotation={[0, Math.PI / 4, 0]}>
              <coneGeometry args={[5, 3.5, 4]} />
              <meshStandardMaterial color={C_ROOF} roughness={0.8} metalness={0} flatShading />
            </mesh>
            {/* Door on the campfire-facing wall */}
            <mesh castShadow position={[0, 1.1, 3.04]}>
              <boxGeometry args={[1.2, 2.2, 0.25]} />
              <meshStandardMaterial color="#6b4a2f" roughness={0.9} metalness={0} />
            </mesh>
            {/* Warm window */}
            <mesh position={[2.2, 2.5, 3.02]}>
              <boxGeometry args={[1, 1, 0.12]} />
              <meshStandardMaterial
                color="#ffcf7a"
                emissive="#ff9a3c"
                emissiveIntensity={0.8}
                roughness={0.6}
              />
            </mesh>
          </group>
        ))}
      </group>

      <RigidBody type="fixed" colliders={false} friction={1}>
        {houses.map((h, i) => (
          <CuboidCollider
            key={`house-col-${i}`}
            args={[3, 2.6, 3]}
            position={[h.x, h.y + 2.6, h.z]}
          />
        ))}
      </RigidBody>

      {/* Campfire */}
      <group position={[campfire.x, campfire.y, campfire.z]}>
        {[0, 1, 2, 3].map((i) => {
          const a = (i / 4) * Math.PI
          return (
            <mesh
              key={`log-${i}`}
              castShadow
              position={[Math.cos(a) * 0.55, 0.28, Math.sin(a) * 0.55]}
              rotation={[Math.PI / 2, 0, a]}
            >
              <cylinderGeometry args={[0.18, 0.2, 2, 6]} />
              <meshStandardMaterial color="#5c3d24" roughness={0.95} metalness={0} flatShading />
            </mesh>
          )
        })}
        <mesh castShadow position={[0, 0.85, 0]}>
          <coneGeometry args={[0.65, 1.7, 6]} />
          <meshStandardMaterial
            color="#ffb457"
            emissive="#ff6a1c"
            emissiveIntensity={2.4}
            roughness={0.5}
            flatShading
          />
        </mesh>
        <mesh position={[0, 0.35, 0]}>
          <sphereGeometry args={[0.3, 6, 4]} />
          <meshStandardMaterial color="#ffd9a0" emissive="#ff9a3c" emissiveIntensity={3} />
        </mesh>
        <pointLight color="#ff9a3c" intensity={30} distance={25} position={[0, 1.6, 0]} />
      </group>

      {/* Fence posts around the village */}
      <instancedMesh
        ref={fenceRef}
        args={[undefined, undefined, fence.length]}
        castShadow
        frustumCulled={false}
      >
        <cylinderGeometry args={[0.16, 0.2, 1.6, 5]} />
        <meshStandardMaterial color="#7a5230" roughness={0.95} metalness={0} flatShading />
      </instancedMesh>

      {/* ---------------------------------------------------------------- */}
      {/* Skyreach Shrine                                                    */}
      {/* ---------------------------------------------------------------- */}
      <group>
        <mesh
          receiveShadow
          castShadow
          position={[layouts.shrine.summit[0], summitY + 0.3, layouts.shrine.summit[1]]}
        >
          <cylinderGeometry args={[6, 6.4, 0.6, 24]} />
          <meshStandardMaterial color={C_STONE} roughness={0.9} metalness={0.05} flatShading />
        </mesh>

        {pillars.map((p, i) => (
          <group key={`pillar-${i}`} position={[p.x, p.base, p.z]} rotation={[p.tiltX, p.rot, p.tiltZ]}>
            <mesh castShadow receiveShadow position={[0, p.height / 2, 0]}>
              <cylinderGeometry args={[p.radius * 0.82, p.radius, p.height, 6]} />
              <meshStandardMaterial color={C_STONE} roughness={0.92} metalness={0.05} flatShading />
            </mesh>
            {/* Rune band near the top */}
            <mesh position={[0, p.height * 0.78, 0]}>
              <cylinderGeometry args={[p.radius * 0.9, p.radius * 0.9, 0.28, 6, 1, true]} />
              <meshStandardMaterial
                color="#6ff7e8"
                emissive="#3fd8c6"
                emissiveIntensity={0.7}
                roughness={0.4}
                side={THREE.DoubleSide}
              />
            </mesh>
          </group>
        ))}

        <RigidBody type="fixed" colliders={false} friction={1}>
          {pillars.map((p, i) => (
            <CylinderCollider
              key={`pillar-col-${i}`}
              args={[p.height / 2, p.radius]}
              position={[p.x, p.base + p.height / 2, p.z]}
            />
          ))}
        </RigidBody>

        {/* Floating teal crystal above the platform */}
        <group
          ref={crystalRef}
          position={[layouts.shrine.summit[0], summitY + 6.2, layouts.shrine.summit[1]]}
        >
          <mesh castShadow>
            <octahedronGeometry args={[1.15, 0]} />
            <meshStandardMaterial
              color="#6ff7e8"
              emissive="#6ff7e8"
              emissiveIntensity={2.2}
              roughness={0.15}
              metalness={0.2}
              flatShading
            />
          </mesh>
          <mesh scale={1.9}>
            <octahedronGeometry args={[1.15, 0]} />
            <meshBasicMaterial color="#6ff7e8" transparent opacity={0.12} depthWrite={false} />
          </mesh>
          <pointLight color="#6ff7e8" intensity={22} distance={40} position={[0, 0, 0]} />
        </group>
      </group>

      {/* ---------------------------------------------------------------- */}
      {/* Glimmer Pond lilies                                                */}
      {/* ---------------------------------------------------------------- */}
      <group>
        {lilies.map((l, i) => (
          <mesh
            key={`lily-${i}`}
            position={[l.x, WATER_LEVEL + 0.02, l.z]}
            rotation={[-Math.PI / 2, 0, l.rot]}
          >
            <circleGeometry args={[l.radius, 10, 0.22, Math.PI * 1.55]} />
            <meshStandardMaterial
              color={colorToPondGreen(l.colorT)}
              roughness={0.75}
              metalness={0}
              side={THREE.DoubleSide}
            />
          </mesh>
        ))}
      </group>
    </group>
  )
}

// Small palette helper kept module-scope so lily colours stay deterministic.
function colorToPondGreen(t) {
  if (t < 0.33) return '#4c9a3c'
  if (t < 0.66) return '#5cae48'
  return '#3f8b32'
}
