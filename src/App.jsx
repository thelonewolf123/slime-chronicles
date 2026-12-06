import { Suspense } from 'react'
import { Canvas } from '@react-three/fiber'
import { KeyboardControls } from '@react-three/drei'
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
import Atmosphere from './Atmosphere'
import Effects from './Effects'

export default function App() {
  return (
    <KeyboardControls map={keyMap}>
      <Canvas shadows dpr={[1, 1.5]} gl={{ antialias: false, powerPreference: 'high-performance' }} camera={{ fov: 60, near: 0.1, far: 2000, position: [0, 12, -14] }}>
        <Atmosphere />
        <Suspense fallback={null}>
          <Physics gravity={[0, -25, 0]}>
            <Terrain />
            <Nature />
            <Player />
            <Enemies />
            <Story />
          </Physics>
          <Magic />
          <Effects />
        </Suspense>
        <CameraRig />
      </Canvas>
      <HUD />
    </KeyboardControls>
  )
}
