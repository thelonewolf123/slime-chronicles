import { useLayoutEffect, useMemo, useRef } from 'react'
import { useFrame } from '@react-three/fiber'
import { useGLTF } from '@react-three/drei'
import { RigidBody, CuboidCollider, CylinderCollider, BallCollider } from '@react-three/rapier'
import * as THREE from 'three'
import { WORLD_HALF, WATER_LEVEL, LANDMARKS, getHeight, getBiome, seededRandom } from './worldgen'

// Spatial instancing / culling
const CELL = 140            // cell edge, world units
const DRAW_DIST = 420        // trees & rocks (fog hides the cut-off)
const DRAW_DIST_SMALL = 130  // flowers, mushrooms, pebbles
const SHADOW_DIST = 110      // only nearby cells cast sun shadows
const THIN_NEAR = 150        // full density inside this distance
const THIN_FAR = 280         // 55% density until here, 30% beyond

// ---------------------------------------------------------------------------
// Nature: Quaternius stylised glTF nature (instanced), the Emberfall village,
// the Skyreach Shrine and the Glimmer Pond decorations.
// Everything is laid out once with seededRandom(777) and getHeight().
// ---------------------------------------------------------------------------

const RNG_SEED = 777
const TAU = Math.PI * 2

const TREE_TARGET = 1600
const BUSH_TARGET = 900
const FERN_TARGET = 500
const PLANT_TARGET = 400
const FLOWER_TARGET = 1500
const CLOVER_MUSHROOM_TARGET = 600
const ROCK_TARGET = 350
const PEBBLE_TARGET = 500
const DEAD_TREE_TARGET = 40
const TWISTED_TARGET = 12

const MODEL_DIR = '/models/nature/'
const modelUrl = (name) => `${MODEL_DIR}${name}.gltf`

const COMMON_TREES = [
  'CommonTree_1',
  'CommonTree_2',
  'CommonTree_3',
  'CommonTree_4',
  'CommonTree_5',
]

const PINES = ['Pine_1', 'Pine_2', 'Pine_3', 'Pine_4', 'Pine_5']

const TWISTED = ['TwistedTree_1', 'TwistedTree_2', 'TwistedTree_3']
const DEAD_TREES = ['DeadTree_1', 'DeadTree_2']
const BUSHES = ['Bush_Common', 'Bush_Common_Flowers']
const PLANTS = ['Plant_1_Big', 'Plant_7_Big']
const FLOWER_GROUPS = ['Flower_3_Group', 'Flower_4_Group']
const ROCKS = ['Rock_Medium_1', 'Rock_Medium_2', 'Rock_Medium_3']
const PEBBLES = ['Pebble_Round_1', 'Pebble_Round_2', 'Pebble_Round_3']

const NATURE_URLS = [
  ...COMMON_TREES,
  ...PINES,
  ...TWISTED,
  ...DEAD_TREES,
  ...BUSHES,
  'Fern_1',
  ...PLANTS,
  ...FLOWER_GROUPS,
  'Clover_1',
  'Mushroom_Common',
  'Mushroom_Laetiporus',
  ...ROCKS,
  ...PEBBLES,
].map(modelUrl)

const C_WALL = new THREE.Color('#efe2c4')
const C_ROOF = new THREE.Color('#b5523b')
const C_STONE = new THREE.Color('#b9b3a6')

const CLEARINGS = [
  [LANDMARKS.spawn, 25],
  [LANDMARKS.village, 50],
  [LANDMARKS.shrine, 40],
  [LANDMARKS.pond, 18],
]

function isClear(x, z) {
  for (let i = 0; i < CLEARINGS.length; i++) {
    const [at, r] = CLEARINGS[i]
    if (Math.hypot(x - at[0], z - at[1]) < r) return false
  }
  return true
}

const dist2 = (x, z, [lx, lz]) => Math.hypot(x - lx, z - lz)

// Alpha-cut textures store black RGB in their transparent pixels. Mipmapping
// averages that black into the leaves, so distant foliage turns near-black.
// Fix once per texture: repaint transparent pixels with the average opaque colour.
const bleedFixed = new WeakSet()
function fixAlphaBleed(texture) {
  if (!texture || bleedFixed.has(texture) || !texture.image) return
  bleedFixed.add(texture)
  const img = texture.image
  const w = img.width, h = img.height
  if (!w || !h) return
  const canvas = document.createElement('canvas')
  canvas.width = w
  canvas.height = h
  const ctx = canvas.getContext('2d', { willReadFrequently: true })
  ctx.drawImage(img, 0, 0)
  const data = ctx.getImageData(0, 0, w, h)
  const px = data.data
  let r = 0, g = 0, b = 0, n = 0
  for (let i = 0; i < px.length; i += 4) {
    if (px[i + 3] > 200) { r += px[i]; g += px[i + 1]; b += px[i + 2]; n++ }
  }
  if (!n) return
  r = (r / n) | 0; g = (g / n) | 0; b = (b / n) | 0
  for (let i = 0; i < px.length; i += 4) {
    if (px[i + 3] < 128) { px[i] = r; px[i + 1] = g; px[i + 2] = b }
  }
  ctx.putImageData(data, 0, 0)
  texture.image = canvas
  texture.needsUpdate = true
}

// ---------------------------------------------------------------------------
// Instanced glTF: one instancedMesh per mesh-part of a model.
// ---------------------------------------------------------------------------
function InstancedGLTF({ url, items }) {
  const { scene } = useGLTF(url)

  const parts = useMemo(() => {
    scene.updateMatrixWorld(true)
    const out = []

    scene.traverse((obj) => {
      if (!obj.isMesh || !obj.geometry) return

      const geometry = obj.geometry.clone().applyMatrix4(obj.matrixWorld)
      const source = Array.isArray(obj.material) ? obj.material[0] : obj.material
      if (!source) return

      const materialName = source.name || ''
      const material = source
      const hasAlphaMap =
        !!material.map &&
        (material.alphaTest > 0 ||
          material.transparent ||
          /leaves|flowers|grass|leaf/i.test(materialName))

      if (hasAlphaMap) {
        material.alphaTest = 0.5
        material.transparent = false
        material.side = THREE.DoubleSide
      }
      material.envMapIntensity = 0.6
      // Quaternius COLOR_0 holds wind/AO masks for their engine shader, not albedo:
      // multiplying it in turns foliage near-black.
      material.vertexColors = false
      if (material.alphaTest > 0 || /leaves|leaf|flowers|grass|bark/i.test(materialName)) fixAlphaBleed(material.map)
      // Bark textures carry alpha-cut branch cards: without alphaTest they render as black quads
      if (/bark/i.test(materialName) && material.map) {
        material.alphaTest = 0.5
        material.transparent = false
        material.side = THREE.DoubleSide
      }
      if (/leaves|leaf|flowers|grass/i.test(materialName) && material.map) {
        // Soft anime translucency: let foliage glow faintly with its own texture
        material.emissive = new THREE.Color('#ffffff')
        material.emissiveMap = material.map
        material.emissiveIntensity = 0.42
        material.roughness = 0.9
      }
      material.needsUpdate = true

      out.push({ geometry, material })
    })

    return out
  }, [scene])

  // Split instances into spatial cells. Each cell becomes its own instancedMesh
  // with a real bounding sphere, so three.js frustum-culls off-screen cells and
  // we can distance-cull / shadow-cull per cell every frame.
  const cells = useMemo(() => {
    const map = new Map()
    for (const item of items) {
      const cx = Math.floor(item.position[0] / CELL)
      const cz = Math.floor(item.position[2] / CELL)
      const key = cx + ',' + cz
      let c = map.get(key)
      if (!c) map.set(key, (c = { key, x: (cx + 0.5) * CELL, z: (cz + 0.5) * CELL, items: [] }))
      c.items.push(item)
    }
    return [...map.values()]
  }, [items])

  // Small props (flowers, mushrooms, pebbles) vanish sooner than trees.
  const small = useMemo(() => {
    let r = 0
    for (const p of parts) {
      if (!p.geometry.boundingSphere) p.geometry.computeBoundingSphere()
      r = Math.max(r, p.geometry.boundingSphere.radius)
    }
    return r < 1.6
  }, [parts])

  const groupRefs = useRef([])

  useLayoutEffect(() => {
    const dummy = new THREE.Object3D()
    cells.forEach((cell, ci) => {
      const group = groupRefs.current[ci]
      if (!group) return
      group.children.forEach((mesh) => {
        for (let i = 0; i < cell.items.length; i++) {
          const item = cell.items[i]
          dummy.position.set(item.position[0], item.position[1], item.position[2])
          dummy.rotation.set(0, item.rotationY || 0, 0)
          dummy.scale.setScalar(item.scale ?? 1)
          dummy.updateMatrix()
          mesh.setMatrixAt(i, dummy.matrix)
        }
        mesh.count = cell.items.length
        mesh.instanceMatrix.needsUpdate = true
        mesh.computeBoundingSphere()
      })
    })
  }, [cells, parts])

  const drawDist = small ? DRAW_DIST_SMALL : DRAW_DIST
  const shadowDist = small ? 0 : SHADOW_DIST
  const tick = useRef(0)
  useFrame(({ camera }) => {
    // Re-evaluate a few times a second; cells are big so this is plenty.
    if ((tick.current = (tick.current + 1) % 6) !== 0) return
    const px = camera.position.x
    const pz = camera.position.z
    cells.forEach((cell, ci) => {
      const group = groupRefs.current[ci]
      if (!group) return
      const d = Math.hypot(cell.x - px, cell.z - pz) - CELL * 0.71
      group.visible = d < drawDist
      const cast = d < shadowDist
      // Distance thinning: instances are in random order, so drawing only the
      // first N of a far cell keeps an even spread. Fog hides the sparser rows.
      const n = cell.items.length
      const keep = d < THIN_NEAR ? n : Math.ceil(n * (d < THIN_FAR ? 0.55 : 0.3))
      for (const mesh of group.children) {
        mesh.castShadow = cast
        mesh.count = keep
      }
    })
  })

  if (!items.length) return null

  return (
    <group>
      {cells.map((cell, ci) => (
        <group key={cell.key} ref={(el) => { groupRefs.current[ci] = el }} userData={{ noReflect: small }}>
          {parts.map((part, i) => (
            <instancedMesh
              key={i}
              args={[part.geometry, part.material, cell.items.length]}
              castShadow={!small}
              receiveShadow
            />
          ))}
        </group>
      ))}
    </group>
  )
}

NATURE_URLS.forEach((url) => useGLTF.preload(url))

// ---------------------------------------------------------------------------
// Placement
// ---------------------------------------------------------------------------
function buildNature(rnd) {
  const buckets = new Map()
  const treeColliders = []
  const rockColliders = []

  const pick = (arr) => arr[(rnd() * arr.length) | 0]

  const add = (name, x, y, z, rotationY, scale) => {
    const url = modelUrl(name)
    let list = buckets.get(url)
    if (!list) buckets.set(url, (list = []))
    list.push({ position: [x, y, z], rotationY, scale })
  }

  const randWorld = () => [
    (rnd() * 2 - 1) * (WORLD_HALF - 20),
    (rnd() * 2 - 1) * (WORLD_HALF - 20),
  ]

  const randDisc = (radius) => {
    const a = rnd() * TAU
    const r = Math.sqrt(rnd()) * radius
    return [Math.cos(a) * r, Math.sin(a) * r]
  }

  const nearForestEdge = (x, z) => dist2(x, z, LANDMARKS.forestEdge) < 80

  // --- Trees: dense forest, sparse open grass ------------------------------
  let trees = 0
  for (let i = 0; i < 70000 && trees < TREE_TARGET; i++) {
    const [x, z] = randWorld()
    if (!isClear(x, z)) continue

    const h = getHeight(x, z)
    if (h < WATER_LEVEL + 1.4) continue

    const biome = getBiome(x, z, h)
    if (biome === 'grass') {
      if (rnd() > 0.06) continue
    } else if (biome !== 'forest') {
      continue
    }

    const scale = 1.3 + rnd() * 0.9
    const pineChance = h > 25 ? 0.7 : biome === 'forest' ? 0.45 : 0.32
    const name = rnd() < pineChance ? pick(PINES) : pick(COMMON_TREES)

    add(name, x, h - 0.1, z, rnd() * TAU, scale)
    trees++

    if (Math.hypot(x, z) < 300 || nearForestEdge(x, z)) {
      treeColliders.push({ x, y: h, z, radius: 0.6 * scale })
    }
  }

  // --- Twisted landmark giants --------------------------------------------
  let twisted = 0
  for (let i = 0; i < 8000 && twisted < TWISTED_TARGET; i++) {
    const [x, z] = randDisc(350)
    if (!isClear(x, z)) continue

    const h = getHeight(x, z)
    if (h < WATER_LEVEL + 1.4) continue

    const biome = getBiome(x, z, h)
    if (biome !== 'grass' && biome !== 'forest') continue

    const scale = 1.0 + rnd() * 0.3
    add(pick(TWISTED), x, h - 0.1, z, rnd() * TAU, scale)
    twisted++

    if (Math.hypot(x, z) < 300 || nearForestEdge(x, z)) {
      treeColliders.push({ x, y: h, z, radius: 1.5 * scale })
    }
  }

  // One guaranteed giant at the Whisperwood edge (offset from the landmark).
  {
    const x = LANDMARKS.forestEdge[0] - 25
    const z = LANDMARKS.forestEdge[1] + 15
    const h = getHeight(x, z)
    add(pick(TWISTED), x, h - 0.1, z, rnd() * TAU, 1.2)
    treeColliders.push({ x, y: h, z, radius: 1.5 * 1.2 })
  }

  // --- Bushes --------------------------------------------------------------
  let bushes = 0
  for (let i = 0; i < 30000 && bushes < BUSH_TARGET; i++) {
    const [x, z] = randWorld()
    if (!isClear(x, z)) continue

    const h = getHeight(x, z)
    if (h < WATER_LEVEL + 1.4) continue

    const biome = getBiome(x, z, h)
    if (biome !== 'grass' && biome !== 'forest') continue

    add(rnd() < 0.5 ? 'Bush_Common' : 'Bush_Common_Flowers', x, h - 0.05, z, rnd() * TAU, 0.9 + rnd() * 0.7)
    bushes++
  }

  // --- Ferns (forest floor) -----------------------------------------------
  let ferns = 0
  for (let i = 0; i < 20000 && ferns < FERN_TARGET; i++) {
    const [x, z] = randWorld()
    if (!isClear(x, z)) continue

    const h = getHeight(x, z)
    if (h < WATER_LEVEL + 1.4) continue
    if (getBiome(x, z, h) !== 'forest') continue

    add('Fern_1', x, h, z, rnd() * TAU, 0.3 + rnd() * 0.1)
    ferns++
  }

  // --- Broad-leaf undergrowth plants --------------------------------------
  let plants = 0
  for (let i = 0; i < 16000 && plants < PLANT_TARGET; i++) {
    const [x, z] = randWorld()
    if (!isClear(x, z)) continue

    const h = getHeight(x, z)
    if (h < WATER_LEVEL + 1.4) continue

    const biome = getBiome(x, z, h)
    if (biome !== 'grass' && biome !== 'forest') continue

    add(pick(PLANTS), x, h, z, rnd() * TAU, 0.45 + rnd() * 0.15)
    plants++
  }

  // --- Flower groups: denser around spawn and Glimmer Pond ----------------
  const [pondX, pondZ] = LANDMARKS.pond
  const [spawnX, spawnZ] = LANDMARKS.spawn
  let flowers = 0
  for (let i = 0; i < 24000 && flowers < FLOWER_TARGET; i++) {
    const [x, z] = randDisc(300)
    if (!isClear(x, z)) continue

    const h = getHeight(x, z)
    if (h < WATER_LEVEL + 1.4) continue
    if (getBiome(x, z, h) !== 'grass') continue

    const dPond = Math.hypot(x - pondX, z - pondZ)
    const dSpawn = Math.hypot(x - spawnX, z - spawnZ)
    const keep = dPond < 45 ? 1 : dSpawn < 50 ? 0.85 : dPond < 90 ? 0.7 : 0.35
    if (rnd() > keep) continue

    add(pick(FLOWER_GROUPS), x, h, z, rnd() * TAU, 0.45 + rnd() * 0.15)
    flowers++
  }

  // --- Clover + mushrooms (forest floor) ----------------------------------
  let cloverMushrooms = 0
  for (let i = 0; i < 20000 && cloverMushrooms < CLOVER_MUSHROOM_TARGET; i++) {
    const [x, z] = randWorld()
    if (!isClear(x, z)) continue

    const h = getHeight(x, z)
    if (h < WATER_LEVEL + 1.4) continue
    if (getBiome(x, z, h) !== 'forest') continue

    const roll = rnd()
    const name = roll < 0.35 ? 'Clover_1' : roll < 0.7 ? 'Mushroom_Common' : 'Mushroom_Laetiporus'
    add(name, x, h, z, rnd() * TAU, 0.8 + rnd() * 0.7)
    cloverMushrooms++
  }

  // --- Rocks (larger on the rock biome) -----------------------------------
  let rocks = 0
  for (let i = 0; i < 14000 && rocks < ROCK_TARGET; i++) {
    const [x, z] = randWorld()
    if (!isClear(x, z)) continue

    const h = getHeight(x, z)
    if (h < WATER_LEVEL + 1.4) continue

    const biome = getBiome(x, z, h)
    if (biome !== 'grass' && biome !== 'rock') continue

    const scale = biome === 'rock' ? 2 + rnd() * 2 : 0.6 + rnd() * 1.9
    const y = h - scale * 0.15
    add(pick(ROCKS), x, y, z, rnd() * TAU, scale)
    rocks++

    if (scale > 1.4 && Math.hypot(x, z) < 300) {
      rockColliders.push({ x, y: y + scale * 0.7, z, radius: scale * 0.8 })
    }
  }

  // --- Pebbles -------------------------------------------------------------
  let pebbles = 0
  for (let i = 0; i < 18000 && pebbles < PEBBLE_TARGET; i++) {
    const [x, z] = randWorld()
    if (!isClear(x, z)) continue

    const h = getHeight(x, z)
    if (h < WATER_LEVEL + 1.4) continue

    const biome = getBiome(x, z, h)
    if (biome !== 'grass' && biome !== 'rock') continue

    const scale = 0.7 + rnd() * 1.2
    add(pick(PEBBLES), x, h - scale * 0.05, z, rnd() * TAU, scale)
    pebbles++
  }

  // --- Dead trees near the mountains --------------------------------------
  let deadTrees = 0
  for (let i = 0; i < 20000 && deadTrees < DEAD_TREE_TARGET; i++) {
    const [x, z] = randWorld()
    if (!isClear(x, z)) continue

    const h = getHeight(x, z)
    if (h < WATER_LEVEL + 1.4) continue
    if (getBiome(x, z, h) !== 'rock') continue
    if (Math.hypot(x, z) < 340 && h < 55) continue

    add(pick(DEAD_TREES), x, h - 0.1, z, rnd() * TAU, 1.0 + rnd() * 0.6)
    deadTrees++
  }

  const groups = []
  for (const [url, items] of buckets) groups.push({ url, items })
  groups.sort((a, b) => a.url.localeCompare(b.url))

  return { groups, treeColliders, rockColliders }
}

// ---------------------------------------------------------------------------
// Hand-built landmarks (village, shrine, pond)
// ---------------------------------------------------------------------------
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
    const nature = buildNature(rnd)
    const village = makeVillageLayout(rnd)
    const shrine = makeShrineLayout(rnd)
    const lilies = makePondLayout(rnd)
    return { ...nature, village, shrine, lilies }
  }, [rnd])

  const { groups, treeColliders, rockColliders } = layouts
  const { houses, campfire, fence } = layouts.village
  const { summitY, pillars } = layouts.shrine
  const lilies = layouts.lilies

  const fenceRef = useRef(null)
  const crystalRef = useRef(null)
  const dummy = useMemo(() => new THREE.Object3D(), [])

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
      {/* Instanced glTF nature                                              */}
      {/* ---------------------------------------------------------------- */}
      {groups.map((g) => (
        <InstancedGLTF key={g.url} url={g.url} items={g.items} />
      ))}

      {/* Tree + rock colliders — one fixed body for all nature props. */}
      <RigidBody type="fixed" colliders={false} friction={1}>
        {treeColliders.map((t, i) => (
          <CylinderCollider
            key={`tree-col-${i}`}
            args={[4, t.radius]}
            position={[t.x, t.y + 4, t.z]}
          />
        ))}
        {rockColliders.map((r, i) => (
          <BallCollider key={`rock-col-${i}`} args={[r.radius]} position={[r.x, r.y, r.z]} />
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
