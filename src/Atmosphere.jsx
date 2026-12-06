import { useEffect, useMemo, useRef } from 'react'
import { useFrame } from '@react-three/fiber'
import { Sky, Clouds, Cloud, Sparkles } from '@react-three/drei'
import * as THREE from 'three'
import { seededRandom } from './worldgen'
import { shared } from './store'

// ---------------------------------------------------------------------------
// Atmosphere: sky, fog, ambient fill and the sun that follows the player so the
// shadow map stays centred on the action. Plus drifting volumetric clouds and
// floating pollen/firefly sparkles for the lush anime look.
// ---------------------------------------------------------------------------

const CLOUD_COUNT = 10
const CLOUD_SEED = 4242

function makeCloudLayout() {
  const rnd = seededRandom(CLOUD_SEED)
  const clouds = []

  for (let i = 0; i < CLOUD_COUNT; i++) {
    // Spread clouds across the sky, avoiding the extreme corners.
    const angle = (i / CLOUD_COUNT) * Math.PI * 2 + (rnd() - 0.5) * 0.55
    const radius = 180 + rnd() * 260
    const x = Math.cos(angle) * radius
    const z = Math.sin(angle) * radius
    const y = 160 + rnd() * 60
    const scale = 26 + rnd() * 22

    clouds.push({
      key: `cloud-${i}`,
      seed: Math.floor(rnd() * 10000) + 1,
      position: [x, y, z],
      scale,
      volume: 30 + rnd() * 30,
      speed: 0.1,
    })
  }

  return clouds
}

export default function Atmosphere() {
  const sunRef = useRef(null)
  const cloudsRef = useRef(null)
  const sparklesRef = useRef(null)

  const sunTarget = useMemo(() => new THREE.Object3D(), [])
  const cloudLayout = useMemo(makeCloudLayout, [])

  // Route the sun's shadow frustum toward the target we add to the scene.
  useEffect(() => {
    if (sunRef.current) sunRef.current.target = sunTarget
  }, [sunTarget])

  useFrame((_, delta) => {
    // Sun + shadow camera track the player, offset for a warm low-ish angle.
    const light = sunRef.current
    if (light) {
      const p = shared.playerPos
      light.position.set(p.x + 60, p.y + 110, p.z - 45)
      light.target.position.copy(p)
      light.target.updateMatrixWorld()
    }

    // Whole cloud bank drifts slowly overhead.
    if (cloudsRef.current) {
      cloudsRef.current.rotation.y += delta * 0.004
    }

    // Pollen / fireflies hang around the player wherever they go.
    if (sparklesRef.current) {
      const p = shared.playerPos
      sparklesRef.current.position.set(p.x, p.y + 8, p.z)
    }
  })

  return (
    <>
      <Sky
        distance={4500}
        sunPosition={[300, 160, -220]}
        turbidity={2.2}
        rayleigh={0.9}
        mieCoefficient={0.004}
        mieDirectionalG={0.85}
      />
      <fog attach="fog" args={['#cfe6f5', 140, 950]} />

      <hemisphereLight args={['#e3f3ff', '#6f9c4f', 0.85]} />
      <ambientLight intensity={0.15} />

      <directionalLight
        ref={sunRef}
        castShadow
        intensity={2.4}
        color="#fff1d6"
        position={[60, 110, -45]}
        shadow-mapSize={[2048, 2048]}
        shadow-bias={-0.0004}
        shadow-normalBias={0.04}
        shadow-camera-near={1}
        shadow-camera-far={500}
        shadow-camera-left={-90}
        shadow-camera-right={90}
        shadow-camera-top={90}
        shadow-camera-bottom={-90}
      />
      <primitive object={sunTarget} />

      <group ref={cloudsRef}>
        <Clouds material={THREE.MeshLambertMaterial} limit={400}>
          {cloudLayout.map((c) => (
            <Cloud
              key={c.key}
              seed={c.seed}
              position={c.position}
              scale={c.scale}
              bounds={[40, 8, 40]}
              volume={c.volume}
              color="#ffffff"
              opacity={0.9}
              speed={0.1}
              growth={4}
            />
          ))}
        </Clouds>
      </group>

      <Sparkles
        ref={sparklesRef}
        count={300}
        scale={[80, 20, 80]}
        size={3}
        speed={0.3}
        color="#fff6c2"
        opacity={0.6}
      />
    </>
  )
}
