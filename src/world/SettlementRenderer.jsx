import { useEffect, useMemo, useRef } from 'react'
import { useFrame } from '@react-three/fiber'
import { useGLTF } from '@react-three/drei'
import { CuboidCollider, RigidBody } from '@react-three/rapier'
import * as THREE from 'three'
import { getHeight } from '../worldgen'
import { PLACES } from './places'
import { PROPS, PROP_URLS } from './props'
import { SETTLEMENTS, pieceYaw } from './settlements.js'
import { addBox, removeShapes } from './occluders'
import { addCameraFade } from './cameraFade'

// ---------------------------------------------------------------------------
// Renders every settlement in SETTLEMENTS from real building models, with
// solid colliders and camera occluders. Nothing here is settlement-specific:
// layouts live in world/settlements.js, models in world/props.js.
// ---------------------------------------------------------------------------

PROP_URLS.forEach((u) => useGLTF.preload(u))

const DRAW_DIST = 460 // fog hides everything well before this
const _box = new THREE.Box3()

/** Template for one prop: scale, base offset and local bounds. */
export function usePropTemplates() {
  const gltfs = useGLTF(PROP_URLS)
  return useMemo(() => {
    const byUrl = new Map(PROP_URLS.map((u, i) => [u, gltfs[i].scene]))
    const out = {}
    for (const [name, def] of Object.entries(PROPS)) {
      const scene = byUrl.get(def.url)
      scene.traverse((o) => {
        if (!o.isMesh) return
        o.castShadow = true
        o.receiveShadow = true
        for (const m of Array.isArray(o.material) ? o.material : [o.material]) addCameraFade(m)
      })
      scene.updateMatrixWorld(true)
      _box.setFromObject(scene)
      const h = Math.max(0.001, _box.max.y - _box.min.y)
      const scale = def.height / h
      out[name] = {
        def,
        scene,
        scale,
        baseY: -_box.min.y * scale,
        // bounds in scaled model space (before yaw)
        center: [((_box.min.x + _box.max.x) / 2) * scale, (def.height) / 2, ((_box.min.z + _box.max.z) / 2) * scale],
        half: [((_box.max.x - _box.min.x) / 2) * scale, def.height / 2, ((_box.max.z - _box.min.z) / 2) * scale],
      }
    }
    return out
  }, [gltfs])
}

function Settlement({ data, templates }) {
  const group = useRef()
  const lightRefs = useRef([])
  const [cx, cz] = PLACES[data.place].at

  // World-space placement of every piece, resolved once.
  const pieces = useMemo(
    () =>
      data.pieces.map((p, i) => {
        const tpl = templates[p.prop]
        if (!tpl) throw new Error(`Settlement ${data.id}: unknown prop "${p.prop}"`)
        const x = cx + p.at[0]
        const z = cz + p.at[1]
        const yaw = pieceYaw(p)
        const scale = tpl.scale * (p.scale ?? 1)
        const k = p.scale ?? 1
        // Rotate the local bounds centre by yaw to place the collider.
        const c = Math.cos(yaw), s = Math.sin(yaw)
        const [lx, ly, lz] = tpl.center
        const y = getHeight(x, z) - 0.12
        return {
          key: `${data.id}-${i}`,
          object: tpl.scene.clone(true),
          pos: [x, y + tpl.baseY * k, z],
          yaw,
          scale,
          def: tpl.def,
          box: {
            pos: [x + (c * lx + s * lz) * k, y + ly * k, z + (-s * lx + c * lz) * k],
            half: tpl.half.map((v, j) => v * k * (j === 1 ? 1 : tpl.def.inset ?? 0.85)),
          },
        }
      }),
    [data, templates, cx, cz],
  )

  // Camera occluders for the buildings.
  useEffect(() => {
    const shapes = pieces
      .filter((p) => p.def.occlude)
      .map((p) => addBox(p.box.pos[0], p.box.pos[1], p.box.pos[2], p.box.half[0], p.box.half[1], p.box.half[2], p.yaw))
    return () => removeShapes(shapes)
  }, [pieces])

  useFrame((state) => {
    const cam = state.camera.position
    if (group.current) group.current.visible = Math.hypot(cam.x - cx, cam.z - cz) < DRAW_DIST
    const t = state.clock.elapsedTime
    data.lights.forEach((l, i) => {
      const light = lightRefs.current[i]
      if (light && l.flicker) light.intensity = l.intensity * (0.85 + Math.sin(t * 9.1 + i) * 0.08 + Math.sin(t * 23.7) * 0.07)
    })
  })

  const solid = pieces.filter((p) => p.def.collider === 'box')

  return (
    <>
      <group ref={group}>
        {pieces.map((p) => (
          <primitive key={p.key} object={p.object} position={p.pos} rotation={[0, p.yaw, 0]} scale={p.scale} />
        ))}
      </group>
      <RigidBody type="fixed" colliders={false} friction={1}>
        {solid.map((p) => (
          <CuboidCollider key={p.key} args={p.box.half} position={p.box.pos} rotation={[0, p.yaw, 0]} />
        ))}
      </RigidBody>
      {/* Lights stay outside the culled group so the light count never changes. */}
      {data.lights.map((l, i) => (
        <pointLight
          key={i}
          ref={(el) => (lightRefs.current[i] = el)}
          position={[cx + l.at[0], getHeight(cx + l.at[0], cz + l.at[1]) + l.y, cz + l.at[1]]}
          color={l.color}
          intensity={l.intensity}
          distance={l.distance}
          decay={2}
        />
      ))}
    </>
  )
}

export default function Settlements() {
  const templates = usePropTemplates()
  return SETTLEMENTS.map((s) => <Settlement key={s.id} data={s} templates={templates} />)
}
