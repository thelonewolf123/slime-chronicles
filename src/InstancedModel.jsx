import { useLayoutEffect, useMemo, useRef } from 'react'
import * as THREE from 'three'
import { useGLTF } from '@react-three/drei'

const dummy = new THREE.Object3D()

// Collect every mesh of a GLB scene, baking its world transform into a cloned
// geometry so all instances can be drawn with a single instancedMesh each.
function collectParts(scene) {
  scene.updateMatrixWorld(true)
  const parts = []
  scene.traverse((child) => {
    if (!child.isMesh) return
    parts.push({
      geometry: child.geometry.clone().applyMatrix4(child.matrixWorld),
      material: child.material,
    })
  })
  return parts
}

export function getModelSize(scene) {
  const box = new THREE.Box3().setFromObject(scene)
  return box.getSize(new THREE.Vector3())
}

function InstancedPart({ geometry, material, transforms, castShadow, receiveShadow }) {
  const ref = useRef(null)

  useLayoutEffect(() => {
    const mesh = ref.current
    if (!mesh) return
    for (let i = 0; i < transforms.length; i++) {
      const t = transforms[i]
      dummy.position.set(t.position[0], t.position[1], t.position[2])
      dummy.rotation.set(0, t.rotationY || 0, 0)
      dummy.scale.set(t.scale[0], t.scale[1], t.scale[2])
      dummy.updateMatrix()
      mesh.setMatrixAt(i, dummy.matrix)
    }
    mesh.instanceMatrix.needsUpdate = true
    mesh.computeBoundingSphere()
  }, [transforms])

  return (
    <instancedMesh
      ref={ref}
      args={[geometry, material, transforms.length]}
      castShadow={castShadow}
      receiveShadow={receiveShadow}
      frustumCulled={false}
    />
  )
}

export function InstancedModel({ url, transforms, castShadow = true, receiveShadow = true }) {
  const { scene } = useGLTF(url)
  const parts = useMemo(() => collectParts(scene), [scene])

  if (!transforms || transforms.length === 0) return null

  return (
    <>
      {parts.map((part, i) => (
        <InstancedPart
          key={i}
          geometry={part.geometry}
          material={part.material}
          transforms={transforms}
          castShadow={castShadow}
          receiveShadow={receiveShadow}
        />
      ))}
    </>
  )
}
