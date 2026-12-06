import { useEffect, useRef } from 'react'
import { useGame, shared, HALF_WORLD, CELL, GRID, ROAD } from './store'

const MAP_SIZE = 180
const MAP_RADIUS = MAP_SIZE / 2
const WORLD_RADIUS = 160
const SCALE = MAP_RADIUS / WORLD_RADIUS

const pill = {
  background: 'rgba(0, 0, 0, 0.62)',
  color: '#fff',
  borderRadius: 10,
  padding: '8px 16px',
  fontFamily: 'system-ui, -apple-system, "Segoe UI", sans-serif',
  backdropFilter: 'blur(4px)',
  WebkitBackdropFilter: 'blur(4px)',
}

const centered = {
  position: 'absolute',
  display: 'flex',
  alignItems: 'center',
  justifyContent: 'center',
}

function Minimap() {
  const canvasRef = useRef(null)

  useEffect(() => {
    const canvas = canvasRef.current
    if (!canvas) return
    const ctx = canvas.getContext('2d')
    let frame = 0

    const draw = () => {
      const cx = MAP_RADIUS
      const cy = MAP_RADIUS
      const yaw = shared.followYaw

      // world delta (dx, dz) -> screen point, rotated so heading points up
      const toScreen = (dx, dz) => {
        const rx = dx * Math.cos(yaw) - dz * Math.sin(yaw)
        const ry = dx * Math.sin(yaw) + dz * Math.cos(yaw)
        return [cx - rx * SCALE, cy - ry * SCALE]
      }

      ctx.clearRect(0, 0, MAP_SIZE, MAP_SIZE)

      ctx.save()
      ctx.beginPath()
      ctx.arc(cx, cy, MAP_RADIUS, 0, Math.PI * 2)
      ctx.clip()

      // background
      ctx.fillStyle = '#16301a'
      ctx.fillRect(0, 0, MAP_SIZE, MAP_SIZE)

      // road grid
      ctx.strokeStyle = 'rgba(150, 155, 150, 0.45)'
      ctx.lineWidth = Math.max(1, ROAD * SCALE)
      ctx.lineCap = 'butt'
      const originX = shared.followPos.x
      const originZ = shared.followPos.z
      for (let k = 1; k < GRID; k++) {
        const line = -HALF_WORLD + k * CELL

        // line along world z at x = line
        let [x1, y1] = toScreen(line - originX, -HALF_WORLD - originZ)
        let [x2, y2] = toScreen(line - originX, HALF_WORLD - originZ)
        ctx.beginPath()
        ctx.moveTo(x1, y1)
        ctx.lineTo(x2, y2)
        ctx.stroke()

        // line along world x at z = line
        ;[x1, y1] = toScreen(-HALF_WORLD - originX, line - originZ)
        ;[x2, y2] = toScreen(HALF_WORLD - originX, line - originZ)
        ctx.beginPath()
        ctx.moveTo(x1, y1)
        ctx.lineTo(x2, y2)
        ctx.stroke()
      }

      // cars
      const carId = useGame.getState().carId
      for (const [id, rb] of shared.cars) {
        if (!rb) continue
        const t = rb.translation()
        const [sx, sy] = toScreen(t.x - originX, t.z - originZ)
        if (Math.hypot(sx - cx, sy - cy) > MAP_RADIUS + 4) continue
        ctx.beginPath()
        ctx.arc(sx, sy, 3, 0, Math.PI * 2)
        ctx.fillStyle = id === carId ? '#3b9dff' : '#ffffff'
        ctx.fill()
      }

      // player triangle
      ctx.beginPath()
      ctx.moveTo(cx, cy - 7)
      ctx.lineTo(cx - 5, cy + 5)
      ctx.lineTo(cx + 5, cy + 5)
      ctx.closePath()
      ctx.fillStyle = '#ffd400'
      ctx.fill()

      ctx.restore()

      // ring
      ctx.beginPath()
      ctx.arc(cx, cy, MAP_RADIUS - 1, 0, Math.PI * 2)
      ctx.strokeStyle = 'rgba(0, 0, 0, 0.7)'
      ctx.lineWidth = 2
      ctx.stroke()

      frame = requestAnimationFrame(draw)
    }

    frame = requestAnimationFrame(draw)
    return () => cancelAnimationFrame(frame)
  }, [])

  return (
    <canvas
      ref={canvasRef}
      width={MAP_SIZE}
      height={MAP_SIZE}
      style={{
        width: MAP_SIZE,
        height: MAP_SIZE,
        borderRadius: '50%',
        display: 'block',
      }}
    />
  )
}

export default function HUD() {
  const wanted = useGame((s) => s.wanted)
  const mode = useGame((s) => s.mode)
  const speed = useGame((s) => s.speed)
  const message = useGame((s) => s.message)

  useEffect(() => {
    if (message !== 'Car stolen!') return
    const timer = setTimeout(() => {
      if (useGame.getState().message === 'Car stolen!') {
        useGame.getState().setMessage('')
      }
    }, 2500)
    return () => clearTimeout(timer)
  }, [message])

  return (
    <div
      style={{
        position: 'fixed',
        inset: 0,
        pointerEvents: 'none',
        zIndex: 10,
        fontFamily: 'system-ui, -apple-system, "Segoe UI", sans-serif',
      }}
    >
      {/* Top-right: wanted stars */}
      <div
        style={{
          position: 'absolute',
          top: 16,
          right: 20,
          fontSize: 30,
          fontWeight: 700,
          letterSpacing: 3,
          textShadow: '0 2px 6px rgba(0,0,0,0.85)',
          userSelect: 'none',
        }}
      >
        {[0, 1, 2, 3, 4].map((i) => (
          <span
            key={i}
            style={{
              color: i < wanted ? '#ffd400' : 'rgba(255,255,255,0.22)',
            }}
          >
            ★
          </span>
        ))}
      </div>

      {/* Top-left: controls help */}
      <div
        style={{
          position: 'absolute',
          top: 16,
          left: 20,
          ...pill,
          fontSize: 12,
          lineHeight: '18px',
          padding: '10px 14px',
        }}
      >
        <div>WASD / Arrows – move/drive</div>
        <div>Shift – sprint</div>
        <div>Space – jump / handbrake</div>
        <div>F – steal / exit car</div>
      </div>

      {/* Bottom-right: speedometer */}
      {mode === 'car' && (
        <div
          style={{
            position: 'absolute',
            right: 20,
            bottom: 20,
            ...pill,
            borderRadius: 14,
            padding: '10px 20px',
            textAlign: 'center',
            minWidth: 110,
          }}
        >
          <div
            style={{
              fontSize: 42,
              fontWeight: 800,
              lineHeight: 1,
              fontVariantNumeric: 'tabular-nums',
              textShadow: '0 2px 6px rgba(0,0,0,0.7)',
            }}
          >
            {Math.round(speed)}
          </div>
          <div
            style={{
              fontSize: 12,
              fontWeight: 600,
              letterSpacing: 2,
              opacity: 0.75,
              marginTop: 2,
            }}
          >
            KM/H
          </div>
        </div>
      )}

      {/* Bottom-center: message pill */}
      {message ? (
        <div
          style={{
            ...centered,
            bottom: 40,
            left: '50%',
            transform: 'translateX(-50%)',
            ...pill,
            fontSize: 15,
            fontWeight: 600,
            whiteSpace: 'nowrap',
          }}
        >
          {message}
        </div>
      ) : null}

      {/* Bottom-left: minimap */}
      <div
        style={{
          position: 'absolute',
          left: 20,
          bottom: 20,
          width: MAP_SIZE,
          height: MAP_SIZE,
          borderRadius: '50%',
          overflow: 'hidden',
          boxShadow: '0 4px 14px rgba(0,0,0,0.55)',
        }}
      >
        <Minimap />
      </div>
    </div>
  )
}
