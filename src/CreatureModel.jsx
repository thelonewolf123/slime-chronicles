import { useEffect, useMemo, useRef } from 'react'
import { useFrame } from '@react-three/fiber'
import { useGLTF } from '@react-three/drei'
import * as THREE from 'three'
import { clone as cloneSkinned } from 'three/examples/jsm/utils/SkeletonUtils.js'

// ---------------------------------------------------------------------------
// CreatureModel: one animated, rigged GLB character (Quaternius, CC0/CC-BY).
//   url       model path under /public
//   height    world height the model is scaled to (feet stay at y = 0)
//   clipRef   ref whose .current is the clip to play: a name like 'Idle',
//             'Walk', 'Run', 'Attack', 'Death' (armature prefixes are ignored).
//             An array lists fallbacks: ['Gallop', 'Run'].
//   once      clip names that play a single time and hold the last frame
//   tint      { materialName: '#hex' } multiplies, '=#hex' replaces the texture
//   flashRef  ref whose .current (0..1) pulses a white hit flash
//   yaw       extra rotation if the model faces the wrong way (radians)
// ---------------------------------------------------------------------------

const ONCE_DEFAULT = ['Death']

export const CHARACTER_URLS = {
  mossback: '/models/characters/mossback.glb',
  thornwolf: '/models/characters/thornwolf.glb',
  warden: '/models/characters/warden.glb',
  lyra: '/models/characters/lyra.glb',
  bram: '/models/characters/bram.glb',
}
Object.values(CHARACTER_URLS).forEach((u) => useGLTF.preload(u))

const shortName = (n) => n.split('|').pop()

export default function CreatureModel({ url, height = 1.8, clipRef, once = ONCE_DEFAULT, tint, flashRef, yaw = 0, castShadow = true }) {
  const gltf = useGLTF(url)

  // Independent copy per instance (skinned meshes need SkeletonUtils.clone),
  // with its own materials so tints and hit flashes don't leak across enemies.
  const { root, scale, offsetY, materials } = useMemo(() => {
    const root = cloneSkinned(gltf.scene)
    const materials = []
    root.traverse((o) => {
      if (!o.isMesh) return
      o.castShadow = castShadow
      o.receiveShadow = true
      o.frustumCulled = false // skinned bounds are unreliable once animated
      const list = Array.isArray(o.material) ? o.material : [o.material]
      const cloned = list.map((m) => {
        const c = m.clone()
        // '#hex' multiplies the texture; '=#hex' replaces it with a flat colour.
        const hex = tint?.[m.name]
        if (hex?.startsWith('=')) { c.map = null; c.color = new THREE.Color(hex.slice(1)) }
        else if (hex) c.color = new THREE.Color(hex)
        if (c.emissive) c.userData.baseEmissive = c.emissive.clone()
        materials.push(c)
        return c
      })
      o.material = Array.isArray(o.material) ? cloned : cloned[0]
    })
    root.updateMatrixWorld(true)
    const box = new THREE.Box3().setFromObject(root)
    const h = Math.max(0.001, box.max.y - box.min.y)
    const scale = height / h
    return { root, scale, offsetY: -box.min.y * scale, materials }
  }, [gltf.scene, height, tint, castShadow])

  // Mixer + clips indexed by their short name.
  const mixer = useMemo(() => new THREE.AnimationMixer(root), [root])
  const actions = useMemo(() => {
    const map = new Map()
    for (const clip of gltf.animations) {
      const name = shortName(clip.name)
      if (map.has(name)) continue // some packs duplicate clips with and without prefixes
      const action = mixer.clipAction(clip)
      if (once.includes(name)) {
        action.setLoop(THREE.LoopOnce, 1)
        action.clampWhenFinished = true
      }
      map.set(name, action)
    }
    return map
  }, [gltf.animations, mixer, once])

  useEffect(() => () => mixer.stopAllAction(), [mixer])

  const current = useRef(null)
  const flashOn = useRef(false)

  useFrame((_, delta) => {
    // Resolve the requested clip (first available of the fallbacks).
    const want = clipRef?.current ?? 'Idle'
    const names = Array.isArray(want) ? want : [want]
    let next = null
    for (const n of names) {
      if (actions.has(n)) { next = actions.get(n); break }
    }
    if (!next) next = actions.get('Idle') ?? actions.values().next().value
    if (next && next !== current.current) {
      next.reset().setEffectiveWeight(1).fadeIn(0.18).play()
      current.current?.fadeOut(0.18)
      current.current = next
    }
    mixer.update(Math.min(delta, 0.05))

    // Hit flash via emissive, only touching materials while it's active.
    const f = flashRef?.current ?? 0
    if (f > 0.001 || flashOn.current) {
      for (const m of materials) {
        if (!m.emissive) continue
        if (f > 0.001) m.emissive.setRGB(f, f, f)
        else m.emissive.copy(m.userData.baseEmissive)
      }
      flashOn.current = f > 0.001
    }
  })

  return (
    <group rotation={[0, yaw, 0]}>
      <primitive object={root} scale={scale} position={[0, offsetY, 0]} />
    </group>
  )
}
