// ---------------------------------------------------------------------------
// Input-specific labels for every hint the player sees.
//
// The HUD shows keyboard labels until a controller is used; then it switches
// to the controller's own button names (Xbox or PlayStation, detected from
// the gamepad id). Story text is written with keyboard keys; localize()
// rewrites those phrases for display only (voice lines are not affected).
// Button layout matches GamepadInput.jsx BUTTON_MAP.
// ---------------------------------------------------------------------------

export const KEYBOARD = {
  move: 'WASD', look: 'Mouse', jump: 'Space', attack: 'LMB', skill: 'E', burst: 'Q',
  dash: 'Shift', interact: 'F', formCycle: 'R', formSlots: '1–6 / R', kingdom: 'K',
  advance: 'Space', start: 'Enter', mute: 'M',
}

export const XBOX = {
  move: 'L-Stick', look: 'R-Stick', jump: 'A', attack: 'X', skill: 'RB', burst: 'LB',
  dash: 'B', interact: 'Y', formCycle: 'View', formSlots: 'View', kingdom: 'R3',
  advance: 'A', start: 'Menu', mute: 'M',
}

export const PLAYSTATION = {
  move: 'L-Stick', look: 'R-Stick', jump: '✕', attack: '□', skill: 'R1', burst: 'L1',
  dash: '○', interact: '△', formCycle: 'Create', formSlots: 'Create', kingdom: 'R3',
  advance: '✕', start: 'Options', mute: 'M',
}

/**
 * 'playstation' for Sony pads, else 'xbox'. Chrome and Firefox both put the
 * Sony vendor id 054c in the id. Don't match the bare name "Wireless
 * Controller": Xbox pads report "Xbox Wireless Controller".
 */
export function padFamily(id = '') {
  return /054c|sony|dualsense|dualshock|playstation/i.test(id) ? 'playstation' : 'xbox'
}

/** Label table for the current input mode ('keyboard' | 'gamepad'). */
export function labelsFor(mode, family) {
  if (mode !== 'gamepad') return KEYBOARD
  return family === 'playstation' ? PLAYSTATION : XBOX
}

// Phrase rewrites, most specific first. Each replacer gets the label table.
const RULES = [
  [/\[F\]/g, (L) => `[${L.interact}]`],
  [/\[1\] Return to slime form/g, (L) => `[${L.formCycle}] Cycle back to slime form`],
  [/\(press 1\)/g, (L) => `(${L.formCycle} to cycle back)`],
  [/Move with W A S D\. Drag the mouse to look around\./g, (L) => `Move with ${L.move}. Look around with ${L.look}.`],
  [/Left mouse button\./g, (L) => `Press ${L.attack}.`],
  [/Shift to dash\. Hold Space in the air to glide\./g, (L) => `${L.dash} to dash. Hold ${L.jump} in the air to glide.`],
  [/Hold Space mid-air to glide/g, (L) => `Hold ${L.jump} mid-air to glide`],
  [/Press 2 to wear it, 1 to come back\./g, (L) => `Press ${L.formCycle} to cycle into it and back.`],
  [/number keys 1 to 3, or R to cycle/g, (L) => `${L.formCycle} cycles through them`],
  [/Press 2 for the Warden/g, (L) => `Cycle to the Warden with ${L.formCycle}`],
  [/Its Quake Slam, on E,/g, (L) => `Its Quake Slam, on ${L.skill},`],
  [/Press ([2-6])\./g, (L) => `Cycle to it with ${L.formCycle}.`],
  [/Press E\./g, (L) => `Press ${L.skill}.`],
  [/Press Q\./g, (L) => `Press ${L.burst}.`],
  [/\bpress F\b/g, (L) => `press ${L.interact}`],
]

/** Rewrite keyboard references in `text` for the given label table. */
export function localize(text, labels) {
  if (!text || labels === KEYBOARD) return text
  let out = text
  for (const [re, fn] of RULES) out = out.replace(re, () => fn(labels))
  return out
}
