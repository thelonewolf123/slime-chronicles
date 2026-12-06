import { useEffect, useMemo, useRef } from 'react'
import { useFrame } from '@react-three/fiber'
import { RigidBody, CuboidCollider } from '@react-three/rapier'
import * as THREE from 'three'
import { Water } from 'three/examples/jsm/objects/Water.js'
import { WORLD_HALF, WATER_LEVEL, getHeight, getBiome, seededRandom } from './worldgen'

const SIZE = WORLD_HALF * 2
const SEGMENTS = 200
const WALL_HALF = 200
const WALL_INSET = WORLD_HALF - 5

// Palette — three.Color converts these sRGB hex values into linear space, which
// is what vertex colours and the standard material expect.
// Anime-ish: saturated but soft, sunny meadows and cool blue-tinted rock.
const C_SAND = new THREE.Color('#ecd9a0')
const C_WATER_SAND = new THREE.Color('#e5d29a')
const C_SHORE_FOAM = new THREE.Color('#efe6c8')
const C_GRASS_A = new THREE.Color('#6cc04a')
const C_GRASS_B = new THREE.Color('#8fd65a')
const C_GRASS_LUSH = new THREE.Color('#a6d65c')
const C_GRASS_DEEP = new THREE.Color('#3f8a34')
const C_FOREST = new THREE.Color('#4f9a3a')
const C_FOREST_DARK = new THREE.Color('#3d7d2e')
const C_ROCK_LIGHT = new THREE.Color('#9a9590')
const C_ROCK_DARK = new THREE.Color('#7b7671')
const C_ROCK_BLUE = new THREE.Color('#8a93a0')
const C_SNOW = new THREE.Color('#ffffff')
const C_SNOW_SHADE = new THREE.Color('#e6eefb')

const clamp01 = (v) => (v < 0 ? 0 : v > 1 ? 1 : v)
const smoothstep = (a, b, x) => {
  const t = clamp01((x - a) / (b - a))
  return t * t * (3 - 2 * t)
}

/** Base biome colour for one vertex. Writes into `out`. */
function biomeColor(biome, h, rnd, out) {
  switch (biome) {
    case 'water':
      out.copy(C_SHORE_FOAM).lerp(C_WATER_SAND, 0.35 * rnd)
      break
    case 'sand':
      out.copy(C_SAND).lerp(C_WATER_SAND, 0.2 * rnd)
      break
    case 'forest':
      out.copy(C_FOREST).lerp(C_FOREST_DARK, rnd * 0.55)
      break
    case 'rock':
      out.copy(C_ROCK_LIGHT).lerp(C_ROCK_DARK, 0.25 + rnd * 0.6)
      break
    case 'snow':
      out.copy(C_SNOW).lerp(C_SNOW_SHADE, 0.2 + rnd * 0.35)
      break
    case 'grass':
    default:
      out.copy(C_GRASS_A).lerp(C_GRASS_B, 0.15 + rnd * 0.7)
      break
  }
  return out
}

// Coarse grid of cells that contain any water, for reflection culling.
const WATER_CELL = 40
const REFLECT_RANGE = 260
function buildWaterCells() {
  const cells = []
  for (let cx = -SIZE / 2; cx < SIZE / 2; cx += WATER_CELL) {
    for (let cz = -SIZE / 2; cz < SIZE / 2; cz += WATER_CELL) {
      let wet = false
      for (let i = 0; i < 5 && !wet; i++) {
        for (let j = 0; j < 5 && !wet; j++) {
          if (getHeight(cx + (i + 0.5) * WATER_CELL / 5, cz + (j + 0.5) * WATER_CELL / 5) < WATER_LEVEL) wet = true
        }
      }
      if (wet) cells.push([cx + WATER_CELL / 2, cz + WATER_CELL / 2])
    }
  }
  return cells
}
function nearWater(cells, x, z) {
  const r2 = REFLECT_RANGE * REFLECT_RANGE
  for (const c of cells) if ((c[0] - x) ** 2 + (c[1] - z) ** 2 < r2) return true
  return false
}

export default function Terrain() {
  const waterTime = useRef(0)
  const waterNormals = useMemo(() => {
    const loader = new THREE.TextureLoader()
    return loader.load('/textures/waternormals.jpg', (t) => {
      t.wrapS = t.wrapT = THREE.RepeatWrapping
    })
  }, [])

  // Real three.js Water: normal-mapped ripples, sun glints and distance fog.
  const water = useMemo(() => {
    const geo = new THREE.PlaneGeometry(SIZE, SIZE)
    const mesh = new Water(geo, {
      textureWidth: 512,
      textureHeight: 512,
      waterNormals,
      sunDirection: new THREE.Vector3(0.5, 0.8, -0.35).normalize(),
      sunColor: 0xfff2d6,
      waterColor: 0x1f8fb5,
      distortionScale: 2.2,
      fog: true,
    })
    mesh.rotation.x = -Math.PI / 2
    mesh.position.y = WATER_LEVEL

    const uniforms = mesh.material.uniforms
    uniforms.size.value = 6
    uniforms.waterColor.value.set('#2aa7c9')
    uniforms.alpha.value = 0.92
    mesh.material.transparent = true

    // The reflection is a second full scene render, so keep it cheap:
    //  - skip it entirely when no water lies within REFLECT_RANGE of the camera
    //  - refresh it every other frame (ripple distortion hides the lag)
    //  - leave grass and small props (userData.noReflect) out of the mirror
    const waterCells = buildWaterCells()
    const renderReflection = mesh.onBeforeRender.bind(mesh)
    let frame = 0
    let hidden = null
    mesh.onBeforeRender = (renderer, scene, camera, ...rest) => {
      if (!nearWater(waterCells, camera.position.x, camera.position.z)) return
      if ((frame = (frame + 1) % 2) !== 0) return
      if (!hidden) {
        hidden = []
        scene.traverse((o) => {
          if (o.userData.noReflect || o.material?.uniforms?.uHeightMap) hidden.push(o)
        })
      }
      const was = hidden.map((o) => o.visible)
      hidden.forEach((o) => { o.visible = false })
      renderReflection(renderer, scene, camera, ...rest)
      hidden.forEach((o, i) => { o.visible = was[i] })
    }

    return mesh
  }, [waterNormals])

  // Dispose the imperatively built water mesh (and its reflection render
  // target) when this component unmounts.
  useEffect(() => {
    return () => {
      water.material.uniforms.mirrorSampler.value?.dispose()
      water.material.dispose()
      water.geometry.dispose()
      waterNormals.dispose()
    }
  }, [water, waterNormals])

  // One mesh, one geometry, built once. Every vertex gets its height and colour
  // here so React never renders per-vertex elements.
  const geometry = useMemo(() => {
    const geo = new THREE.PlaneGeometry(SIZE, SIZE, SEGMENTS, SEGMENTS)
    geo.rotateX(-Math.PI / 2)

    const position = geo.attributes.position
    const count = position.count
    const colors = new Float32Array(count * 3)
    const rnd = seededRandom(0x5ee1)
    const color = new THREE.Color()
    const rock = new THREE.Color()
    const patch = new THREE.Color()

    for (let i = 0; i < count; i++) {
      const x = position.getX(i)
      const z = position.getZ(i)
      const h = getHeight(x, z)
      position.setY(i, h)

      const biome = getBiome(x, z, h)
      biomeColor(biome, h, rnd(), color)

      // Cheap sin/cos hash gives big soft patches so meadows aren't flat.
      const n1 = Math.sin(x * 0.021) * Math.cos(z * 0.017)
      const n2 = Math.sin((x + z) * 0.043 + 1.7) * 0.5
      const patchT = clamp01(n1 * 0.6 + n2 * 0.4) // 0..1
      if (biome === 'grass') {
        patch.copy(C_GRASS_LUSH)
        color.lerp(patch, patchT * 0.55)
        if (patchT < 0.2) color.lerp(C_GRASS_DEEP, (0.2 - patchT) * 1.6)
      } else if (biome === 'forest') {
        patch.copy(C_GRASS_LUSH)
        color.lerp(patch, patchT * 0.22)
      }

      // Smooth rock blend as the terrain climbs into the mountain ring.
      const rockT = smoothstep(58, 84, h)
      if (rockT > 0) {
        rock.copy(C_ROCK_LIGHT).lerp(C_ROCK_DARK, 0.3 + rnd() * 0.55)
        color.lerp(rock, rockT)
        // Cool bluish tint higher up the slopes.
        color.lerp(C_ROCK_BLUE, rockT * smoothstep(68, 96, h) * 0.4)
      }

      // Smooth snow cap on the highest ridges and the Skyreach summit.
      const snowT = smoothstep(102, 124, h)
      if (snowT > 0) {
        color.lerp(C_SNOW, snowT)
        color.lerp(C_SNOW_SHADE, snowT * rnd() * 0.35)
      }

      // Soft sandy shore where grass meets the waterline.
      if (h < WATER_LEVEL + 2.4 && biome !== 'water' && biome !== 'sand') {
        color.lerp(C_SAND, 1 - smoothstep(WATER_LEVEL + 0.3, WATER_LEVEL + 2.4, h))
      }

      // Bright wet-sand band right at the waterline reads as shore foam.
      const foamT = smoothstep(WATER_LEVEL - 0.9, WATER_LEVEL - 0.25, h) *
        (1 - smoothstep(WATER_LEVEL + 0.4, WATER_LEVEL + 0.9, h))
      if (foamT > 0) color.lerp(C_SHORE_FOAM, foamT * 0.85)

      colors[i * 3] = color.r
      colors[i * 3 + 1] = color.g
      colors[i * 3 + 2] = color.b
    }

    geo.setAttribute('color', new THREE.BufferAttribute(colors, 3))
    geo.computeVertexNormals()
    geo.computeBoundingSphere()
    return geo
  }, [])

  useFrame((_, dt) => {
    const uniforms = water.material.uniforms
    waterTime.current += dt * 0.5
    uniforms.time.value = waterTime.current
  })

  return (
    <>
      {/* Walkable terrain surface — trimesh collider generated from the mesh. */}
      <RigidBody type="fixed" colliders="trimesh" friction={1} restitution={0}>
        <mesh geometry={geometry} receiveShadow castShadow={false}>
          <meshStandardMaterial
            vertexColors
            roughness={1}
            metalness={0}
            flatShading={false}
            onBeforeCompile={(shader) => {
              // Soft anime wrap-light: lift the shadowed side instead of
              // letting indirect light fall to near-black.
              shader.fragmentShader = shader.fragmentShader.replace(
                '#include <lights_fragment_end>',
                `#include <lights_fragment_end>
                reflectedLight.indirectDiffuse += diffuseColor.rgb * 0.18;`
              )
            }}
          />
        </mesh>
      </RigidBody>

      {/* Real reflective/rippling water covering the whole world. No collider. */}
      <primitive object={water} receiveShadow={false} />

      {/* Invisible walls just inside the world edge keep players in bounds. */}
      <RigidBody type="fixed" colliders={false} friction={1}>
        <CuboidCollider args={[5, WALL_HALF, WORLD_HALF]} position={[WALL_INSET, WALL_HALF, 0]} />
        <CuboidCollider args={[5, WALL_HALF, WORLD_HALF]} position={[-WALL_INSET, WALL_HALF, 0]} />
        <CuboidCollider args={[WORLD_HALF, WALL_HALF, 5]} position={[0, WALL_HALF, WALL_INSET]} />
        <CuboidCollider args={[WORLD_HALF, WALL_HALF, 5]} position={[0, WALL_HALF, -WALL_INSET]} />
      </RigidBody>
    </>
  )
}
