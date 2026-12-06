import { Suspense } from 'react'
import { Canvas } from '@react-three/fiber'
import { KeyboardControls, Sky } from '@react-three/drei'
import { Physics } from '@react-three/rapier'
import { keyMap } from './controls'
import CameraRig from './CameraRig'
import World from './World'
import Player from './Player'
import Cars from './Cars'
import HUD from './HUD'

export default function App() {
  return (
    <KeyboardControls map={keyMap}>
      <Canvas shadows camera={{ fov: 65, near: 0.1, far: 1500, position: [0, 10, -15] }}>
        <Sky sunPosition={[200, 120, 100]} />
        <fog attach="fog" args={['#bcd3e6', 150, 700]} />
        <ambientLight intensity={0.55} />
        <directionalLight castShadow position={[120, 200, 80]} intensity={1.6}
          shadow-mapSize={[2048, 2048]} shadow-camera-left={-150} shadow-camera-right={150}
          shadow-camera-top={150} shadow-camera-bottom={-150} shadow-camera-far={600} />
        <Suspense fallback={null}>
          <Physics gravity={[0, -20, 0]}>
            <World />
            <Player />
            <Cars />
          </Physics>
        </Suspense>
        <CameraRig />
      </Canvas>
      <HUD />
    </KeyboardControls>
  )
}
