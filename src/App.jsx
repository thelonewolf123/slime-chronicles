import { Suspense } from 'react'
import { Canvas } from '@react-three/fiber'
import { KeyboardControls, Sky } from '@react-three/drei'
import { Physics } from '@react-three/rapier'
import { keyMap } from './controls'
import CameraRig from './CameraRig'
import Terrain from './Terrain'
import Nature from './Nature'
import Player from './Player'
import Magic from './Magic'
import Enemies from './Enemies'
import Story from './Story'
import HUD from './HUD'

export default function App() {
  return (
    <KeyboardControls map={keyMap}>
      <Canvas shadows dpr={[1, 1.5]} camera={{ fov: 60, near: 0.1, far: 2000, position: [0, 12, -14] }}>
        <Sky sunPosition={[300, 180, -200]} turbidity={3} rayleigh={1.2} />
        <fog attach="fog" args={['#cfe3f0', 120, 900]} />
        <hemisphereLight args={['#dff1ff', '#4a6b3a', 0.7]} />
        <directionalLight castShadow position={[150, 220, -100]} intensity={1.8} color="#fff4e0"
          shadow-mapSize={[2048, 2048]} shadow-camera-left={-120} shadow-camera-right={120}
          shadow-camera-top={120} shadow-camera-bottom={-120} shadow-camera-far={700} />
        <Suspense fallback={null}>
          <Physics gravity={[0, -25, 0]}>
            <Terrain />
            <Nature />
            <Player />
            <Enemies />
            <Story />
          </Physics>
          <Magic />
        </Suspense>
        <CameraRig />
      </Canvas>
      <HUD />
    </KeyboardControls>
  )
}
