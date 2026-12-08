import { Suspense } from 'react'
import { Canvas, useThree } from '@react-three/fiber'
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
import Navigator from './Navigator'
import Atmosphere from './Atmosphere'
import GamepadInput from './GamepadInput'
import Forms from './Forms'
import Effects from './Effects'
import Grass from './Grass'
import Settlements from './world/SettlementRenderer'
import Kingdom from './Kingdom'
import ShaderWarmup from './ShaderWarmup'

// Dev-only: expose the three.js scene for debugging in the browser console
function DevHandle() {
  const scene = useThree((s) => s.scene)
  const camera = useThree((s) => s.camera)
  const gl = useThree((s) => s.gl)
  if (import.meta.env.DEV) { window.__scene = scene; window.__camera = camera; window.__gl = gl }
  return null
}

export default function App() {
  return (
    <KeyboardControls map={keyMap}>
      <Canvas shadows dpr={[1, 1.25]} gl={{ antialias: false, powerPreference: 'high-performance' }} camera={{ fov: 60, near: 0.1, far: 2000, position: [0, 12, -14] }}>
        <Atmosphere />
        <DevHandle />
        <Suspense fallback={null}>
          <Physics gravity={[0, -25, 0]}>
            <Terrain />
            <Nature />
            <Settlements />
            <Kingdom />
            <Player />
            <Enemies />
            <Story />
          </Physics>
          <Grass />
          <Magic />
          <Effects />
          <ShaderWarmup />
        </Suspense>
        <GamepadInput />
        <Forms />
        <CameraRig />
      </Canvas>
      <HUD />
      <Navigator />
    </KeyboardControls>
  )
}
