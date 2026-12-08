import { useEffect, useRef } from 'react'
import { useFrame } from '@react-three/fiber'
import { shared, useGame } from './store'
import { hasSave } from './save'
import { padFamily } from './inputHints'

// ---------------------------------------------------------------------------
// Standard-mapping gamepad support (Xbox / PlayStation).
//   - polls navigator.getGamepads() each frame
//   - buttons are translated into synthetic keydown/keyup events on window so
//     drei's <KeyboardControls> and the HUD dialogue handler pick them up
//   - the left stick also drives the analog values in shared.pad
//   - the right stick orbits the camera while the game is playing
// ---------------------------------------------------------------------------

const KEY_FOR_CODE = {
  Space: ' ',
  KeyJ: 'j',
  KeyF: 'f',
  ShiftLeft: 'Shift',
  KeyE: 'e',
  KeyQ: 'q',
  KeyR: 'r',
  KeyK: 'k',
  Enter: 'Enter',
  KeyW: 'w',
  KeyS: 's',
  KeyA: 'a',
  KeyD: 'd',
}

const ALL_CODES = Object.keys(KEY_FOR_CODE)

// [code, gamepad button indices] — either index being down holds the key.
const BUTTON_MAP = [
  { code: 'Space', buttons: [0] },      // A / Cross     jump, advance dialogue
  { code: 'KeyJ', buttons: [2] },       // X / Square    attack
  { code: 'KeyF', buttons: [3] },       // Y / Triangle  interact / devour / talk
  { code: 'ShiftLeft', buttons: [1] },  // B / Circle    dash
  { code: 'KeyE', buttons: [5, 7] },    // RB / RT       skill
  { code: 'KeyQ', buttons: [4, 6] },    // LB / LT       burst
  { code: 'Enter', buttons: [9] },      // Start/Options
  { code: 'KeyR', buttons: [8] },       // Back/View     cycle form
  { code: 'KeyK', buttons: [11] },      // R3  kingdom panel
]

// D-pad -> digital movement keys.
const DPAD_MAP = [
  [12, 'KeyW'],
  [13, 'KeyS'],
  [14, 'KeyA'],
  [15, 'KeyD'],
]

const PAD_DEADZONE = 0.2
const STICK_DEADZONE = 0.5
const LOOK_DEADZONE = 0.15
const PITCH_MIN = -0.2
const PITCH_MAX = 1.2

function dispatchKey(type, code) {
  window.dispatchEvent(
    new KeyboardEvent(type, { code, key: KEY_FOR_CODE[code], bubbles: true }),
  )
}

function radialDeadzone(x, y, deadzone) {
  const mag = Math.hypot(x, y)
  if (mag < deadzone) return [0, 0]
  const scale = Math.min(1, (mag - deadzone) / (1 - deadzone))
  return [(x / mag) * scale, (y / mag) * scale]
}

function axisDeadzone(value, deadzone) {
  const mag = Math.abs(value)
  if (mag < deadzone) return 0
  return Math.sign(value) * Math.min(1, (mag - deadzone) / (1 - deadzone))
}

function buttonDown(button) {
  if (!button) return false
  return button.pressed || button.value > 0.5
}

export default function GamepadInput() {
  const held = useRef({})          // code -> currently held (dispatched down)
  const hadPad = useRef(false)     // pad was detected last frame
  const announced = useRef(false)  // "Controller connected" toast shown once
  const actionPrev = useRef(false) // edge tracking for A / Start

  // Detach cleanly: never leave a synthetic key stuck down.
  useEffect(() => {
    return () => {
      for (const code of ALL_CODES) {
        if (held.current[code]) dispatchKey('keyup', code)
      }
      held.current = {}
      shared.pad.connected = false
      shared.pad.moveX = 0
      shared.pad.moveY = 0
    }
  }, [])

  // Keyboard / mouse use switches the HUD back to keyboard labels.
  useEffect(() => {
    const toKeyboard = () => useGame.getState().setInput('keyboard', useGame.getState().padFamily)
    const onKeyDown = (e) => { if (e.isTrusted) toKeyboard() }
    const onMouseDown = () => toKeyboard()
    const onMouseMove = (e) => {
      if (Math.abs(e.movementX) + Math.abs(e.movementY) > 4) toKeyboard()
    }
    window.addEventListener('keydown', onKeyDown)
    window.addEventListener('mousedown', onMouseDown)
    window.addEventListener('mousemove', onMouseMove)
    return () => {
      window.removeEventListener('keydown', onKeyDown)
      window.removeEventListener('mousedown', onMouseDown)
      window.removeEventListener('mousemove', onMouseMove)
    }
  }, [])

  useFrame((_, delta) => {
    const dt = Math.min(delta, 0.1)
    let gamepads = null
    try {
      gamepads = navigator.getGamepads?.() ?? null
    } catch {
      gamepads = null
    }
    // GamepadList is not iterable in every browser, so index it.
    let pad = null
    if (gamepads) {
      for (let i = 0; i < gamepads.length; i += 1) {
        if (gamepads[i]) { pad = gamepads[i]; break }
      }
    }

    const desired = {}

    // --- disconnected ------------------------------------------------------
    if (!pad) {
      for (const code of ALL_CODES) {
        if (held.current[code]) {
          dispatchKey('keyup', code)
          held.current[code] = false
        }
      }
      shared.pad.connected = false
      shared.pad.moveX = 0
      shared.pad.moveY = 0
      actionPrev.current = false
      if (hadPad.current) useGame.getState().setInput('keyboard', useGame.getState().padFamily)
      hadPad.current = false
      return
    }

    if (!hadPad.current) {
      hadPad.current = true
      useGame.getState().setInput('gamepad', padFamily(pad.id))
      if (!announced.current) {
        announced.current = true
        useGame.getState().showToast('Controller connected')
      }
    }

    const buttons = pad.buttons ?? []
    const axes = pad.axes ?? []

    // Any real input counts as "controller in use" (setInput no-ops if unchanged).
    if (buttons.some(buttonDown) || axes.some((a) => Math.abs(a) > 0.5)) {
      useGame.getState().setInput('gamepad', padFamily(pad.id))
    }

    // --- buttons -----------------------------------------------------------
    for (const { code, buttons: indices } of BUTTON_MAP) {
      if (indices.some((i) => buttonDown(buttons[i]))) desired[code] = true
    }

    // --- d-pad -------------------------------------------------------------
    for (const [index, code] of DPAD_MAP) {
      if (buttonDown(buttons[index])) desired[code] = true
    }

    // --- left stick (digital movement) ------------------------------------
    const ax = axes[0] ?? 0
    const ay = axes[1] ?? 0
    if (ay < -STICK_DEADZONE) desired.KeyW = true
    if (ay > STICK_DEADZONE) desired.KeyS = true
    if (ax < -STICK_DEADZONE) desired.KeyA = true
    if (ax > STICK_DEADZONE) desired.KeyD = true

    // --- analog pad values -------------------------------------------------
    const [mx, my] = radialDeadzone(ax, ay, PAD_DEADZONE)
    shared.pad.connected = true
    shared.pad.moveX = mx
    shared.pad.moveY = -my

    // --- synthetic key events (edge triggered) ----------------------------
    for (const code of ALL_CODES) {
      const want = desired[code] === true
      const isHeld = held.current[code] === true
      if (want && !isHeld) {
        dispatchKey('keydown', code)
        held.current[code] = true
      } else if (!want && isHeld) {
        dispatchKey('keyup', code)
        held.current[code] = false
      }
    }

    // --- right stick camera -----------------------------------------------
    if (useGame.getState().phase === 'playing') {
      const lookX = axisDeadzone(axes[2] ?? 0, LOOK_DEADZONE)
      const lookY = axisDeadzone(axes[3] ?? 0, LOOK_DEADZONE)
      shared.camYaw -= lookX * 2.6 * dt
      const pitch = shared.camPitch + lookY * 1.8 * dt
      shared.camPitch = pitch < PITCH_MIN ? PITCH_MIN : pitch > PITCH_MAX ? PITCH_MAX : pitch
    }

    // --- menu actions (A / Start), edge triggered -------------------------
    const action = buttonDown(buttons[0]) || buttonDown(buttons[9])
    if (action && !actionPrev.current) {
      const state = useGame.getState()
      if (state.phase === 'title') { if (hasSave()) state.continueGame(); else state.startGame() }
      else if (state.phase === 'dead') state.respawn()
      else if (state.phase === 'chapterEnd') state.continueStory()
    }
    actionPrev.current = action
  })

  return null
}
