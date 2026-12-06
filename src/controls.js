// Keyboard map for drei <KeyboardControls>. Mouse: left button = attack, drag/pointer-lock = camera.
export const keyMap = [
  { name: 'forward', keys: ['KeyW', 'ArrowUp'] },
  { name: 'backward', keys: ['KeyS', 'ArrowDown'] },
  { name: 'left', keys: ['KeyA', 'ArrowLeft'] },
  { name: 'right', keys: ['KeyD', 'ArrowRight'] },
  { name: 'jump', keys: ['Space'] },             // jump; hold mid-air to glide (after Gale Step)
  { name: 'dash', keys: ['ShiftLeft', 'ShiftRight'] }, // Gale Step
  { name: 'attack', keys: ['KeyJ'] },            // alternative to left mouse
  { name: 'skill', keys: ['KeyE'] },             // Foxfire Burst
  { name: 'burst', keys: ['KeyQ'] },             // Earthshatter
  { name: 'interact', keys: ['KeyF'] },          // devour / talk
]
