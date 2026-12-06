import {
  EffectComposer,
  SMAA,
  Bloom,
  BrightnessContrast,
  ToneMapping,
  Vignette,
} from '@react-three/postprocessing'
import { ToneMappingMode } from 'postprocessing'

// ---------------------------------------------------------------------------
// Effects: soft anime-style post stack. Bloom lifts the sunlit highlights,
// a touch of contrast keeps the palette crisp (HueSaturation is avoided: it
// pushes saturated greens negative, which turns foliage pixels black), ACES tone mapping
// rolls off the sky, and a gentle vignette focuses the frame.
// ---------------------------------------------------------------------------
export default function Effects() {
  return (
    <EffectComposer multisampling={0}>
      <SMAA />
      <Bloom
        mipmapBlur
        luminanceThreshold={0.85}
        luminanceSmoothing={0.2}
        intensity={0.9}
      />
      <BrightnessContrast contrast={0.06} />
      <ToneMapping mode={ToneMappingMode.ACES_FILMIC} />
      <Vignette offset={0.25} darkness={0.45} />
    </EffectComposer>
  )
}
