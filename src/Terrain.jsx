import { useMemo, useRef } from 'react'
import { useFrame } from '@react-three/fiber'
import { RigidBody, CuboidCollider } from '@react-three/rapier'
import * as THREE from 'three'
import { WORLD_HALF, WATER_LEVEL, getHeight, getBiome, seededRandom } from './worldgen'

const SIZE = WORLD_HALF * 2
const SEGMENTS = 200
const WALL_HALF = 200
const WALL_INSET = WORLD_HALF - 5

// Palette — three.Color converts these sRGB hex values into linear space, which
// is what vertex colours and the standard material expect.
const C_SAND = new THREE.Color('#d9c58f')
const C_WATER_SAND = new THREE.Color('#b9a877')
const C_GRASS_A = new THREE.Color('#7cbf4a')
const C_GRASS_B = new THREE.Color('#5fa83a')
const C_FOREST = new THREE.Color('#4e8a35')
const C_FOREST_DARK = new THREE.Color('#3f742c')
const C_ROCK_LIGHT = new THREE.Color('#8a8a86')
const C_ROCK_DARK = new THREE.Color('#6d6a66')
const C_SNOW = new THREE.Color('#f4f7fb')

const clamp01 = (v) => (v < 0 ? 0 : v > 1 ? 1 : v)
const smoothstep = (a, b, x) => {
  const t = clamp01((x - a) / (b - a))
  return t * t * (3 - 2 * t)
}

/** Base biome colour for one vertex. Writes into `out`. */
function biomeColor(biome, h, rnd, out) {
  switch (biome) {
    case 'water':
      out.copy(C_SAND).lerp(C_WATER_SAND, 0.65)
      break
    case 'sand':
      out.copy(C_SAND).lerp(C_WATER_SAND, 0.18 * rnd)
      break
    case 'forest':
      out.copy(C_FOREST).lerp(C_FOREST_DARK, rnd * 0.55)
      break
    case 'rock':
      out.copy(C_ROCK_LIGHT).lerp(C_ROCK_DARK, 0.25 + rnd * 0.6)
      break
    case 'snow':
      out.copy(C_SNOW).lerp(C_ROCK_LIGHT, 0.08 * rnd)
      break
    case 'grass':
    default:
      out.copy(C_GRASS_A).lerp(C_GRASS_B, 0.15 + rnd * 0.7)
      break
  }
  return out
}

export default function Terrain() {
  const waterMat = useRef(null)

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

    for (let i = 0; i < count; i++) {
      const x = position.getX(i)
      const z = position.getZ(i)
      const h = getHeight(x, z)
      position.setY(i, h)

      const biome = getBiome(x, z, h)
      biomeColor(biome, h, rnd(), color)

      // Smooth rock blend as the terrain climbs into the mountain ring.
      const rockT = smoothstep(58, 84, h)
      if (rockT > 0) {
        rock.copy(C_ROCK_LIGHT).lerp(C_ROCK_DARK, 0.3 + rnd() * 0.55)
        color.lerp(rock, rockT)
      }

      // Smooth snow cap on the highest ridges and the Skyreach summit.
      const snowT = smoothstep(102, 124, h)
      if (snowT > 0) color.lerp(C_SNOW, snowT)

      // Soft sandy shore where grass meets the waterline.
      if (h < WATER_LEVEL + 2.4 && biome !== 'water' && biome !== 'sand') {
        color.lerp(C_SAND, 1 - smoothstep(WATER_LEVEL + 0.3, WATER_LEVEL + 2.4, h))
      }

      colors[i * 3] = color.r
      colors[i * 3 + 1] = color.g
      colors[i * 3 + 2] = color.b
    }

    geo.setAttribute('color', new THREE.BufferAttribute(colors, 3))
    geo.computeVertexNormals()
    geo.computeBoundingSphere()
    return geo
  }, [])

  // Subtle living-water shimmer — colour/emissive only, no extra geometry.
  useFrame((state) => {
    const mat = waterMat.current
    if (!mat) return
    const t = state.clock.elapsedTime
    mat.emissiveIntensity = 0.07 + Math.sin(t * 0.8) * 0.035
    mat.opacity = 0.73 + Math.sin(t * 0.55 + 1.3) * 0.035
    mat.color.setHex(0x4fb3d9).offsetHSL(0, 0, Math.sin(t * 0.4) * 0.02)
  })

  return (
    <>
      {/* Walkable terrain surface — trimesh collider generated from the mesh. */}
      <RigidBody type="fixed" colliders="trimesh" friction={1} restitution={0}>
        <mesh geometry={geometry} receiveShadow castShadow={false}>
          <meshStandardMaterial
            vertexColors
            roughness={0.95}
            metalness={0}
            flatShading={false}
          />
        </mesh>
      </RigidBody>

      {/* Water sheet covering the whole world. No collider. */}
      <mesh rotation-x={-Math.PI / 2} position-y={WATER_LEVEL} receiveShadow={false}>
        <planeGeometry args={[SIZE, SIZE, 1, 1]} />
        <meshStandardMaterial
          ref={waterMat}
          color="#4fb3d9"
          emissive="#2e7f9e"
          emissiveIntensity={0.07}
          transparent
          opacity={0.75}
          roughness={0.1}
          metalness={0.1}
          depthWrite={false}
        />
      </mesh>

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
