import { useEffect } from 'react'
import { useThree } from '@react-three/fiber'
import * as THREE from 'three'

// ---------------------------------------------------------------------------
// Compiles every shader in the scene once, right after loading, including
// objects that are currently hidden (far nature cells, spell effects, enemy
// HP bars). Otherwise each program compiles the first time it is drawn,
// which stalls the frame (100-350 ms hitches when walking into a new area,
// casting a spell for the first time or starting a quest).
// ---------------------------------------------------------------------------

export default function ShaderWarmup() {
  const { gl, scene, camera } = useThree()

  useEffect(() => {
    let cancelled = false
    // Wait two frames so every Suspense child has mounted its meshes.
    const id = requestAnimationFrame(() =>
      requestAnimationFrame(() => {
        if (cancelled) return
        const hidden = []
        scene.traverse((o) => {
          if (!o.visible) {
            hidden.push(o)
            o.visible = true
          }
        })
        const t0 = performance.now()
        // compile() creates every program synchronously; compileAsync only
        // waits for the driver to finish, so visibility can be restored now.
        const done = gl.compileAsync ? gl.compileAsync(scene, camera) : (gl.compile(scene, camera), Promise.resolve())
        // The water mirror renders into a plain render target (different
        // colour space than the post-processing buffers), so every material
        // the water reflects needs a second program variant: build those too.
        const prevTarget = gl.getRenderTarget()
        const mirrorLike = new THREE.WebGLRenderTarget(4, 4, { type: THREE.HalfFloatType }) // same as three's Water
        gl.setRenderTarget(mirrorLike)
        gl.compile(scene, camera)
        gl.setRenderTarget(prevTarget)
        mirrorLike.dispose()
        for (const o of hidden) o.visible = false
        done.then(() => {
          if (import.meta.env.DEV) console.info(`[warmup] ${gl.info.programs.length} shader programs ready in ${(performance.now() - t0) | 0} ms`)
        })
      }),
    )
    return () => {
      cancelled = true
      cancelAnimationFrame(id)
    }
  }, [gl, scene, camera])

  return null
}
