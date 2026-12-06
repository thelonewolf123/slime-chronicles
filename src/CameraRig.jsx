import { useFrame } from '@react-three/fiber'
import { Vector3 } from 'three'
import { shared, useGame } from './store'

const desired = new Vector3()
const look = new Vector3()

// Third-person chase camera following shared.followPos / followYaw
export default function CameraRig() {
  useFrame(({ camera }, dt) => {
    const inCar = useGame.getState().mode === 'car'
    const dist = inCar ? 13 : 7
    const height = inCar ? 5.5 : 3.5
    const yaw = shared.followYaw
    desired.set(
      shared.followPos.x - Math.sin(yaw) * dist,
      shared.followPos.y + height,
      shared.followPos.z - Math.cos(yaw) * dist,
    )
    camera.position.lerp(desired, 1 - Math.exp(-6 * dt))
    look.copy(shared.followPos).setY(shared.followPos.y + 1.2)
    camera.lookAt(look)
  })
  return null
}
