import { create } from 'zustand'
import { Vector3 } from 'three'
import { CHAPTER } from './storyData'

// ---------------------------------------------------------------------------
// Reactive game state (UI, story, stats). Read in frame loops with
// useGame.getState() to avoid re-renders.
// ---------------------------------------------------------------------------
export const useGame = create((set, get) => ({
  phase: 'title',          // 'title' | 'playing' | 'dialogue' | 'dead' | 'chapterEnd'
  hp: 100, maxHp: 100,
  mana: 60, maxMana: 60,
  skills: { waterBolt: false, flameBurst: false, galeDash: false, earthSpike: false },
  cooldowns: { waterBolt: 0, flameBurst: 0, galeDash: 0, earthSpike: 0 }, // 0..1 remaining fraction, for HUD
  questIndex: 0,
  questProgress: 0,
  dialogue: null,          // { lines: [{speaker,text}], index, onDone }
  toast: '',               // short message at screen centre
  interactHint: '',        // e.g. "F  Devour Glowmoss"
  boss: null,              // { name, hp, maxHp } while a boss is active

  // --- lifecycle ---------------------------------------------------------
  startGame: () => {
    set({ phase: 'playing' })
    const q = CHAPTER.quests[0]
    get().openDialogue(q.intro)
  },

  // --- dialogue ----------------------------------------------------------
  openDialogue: (lines, onDone) => {
    if (!lines || lines.length === 0) { onDone?.(); return }
    set({ phase: 'dialogue', dialogue: { lines, index: 0, onDone } })
  },
  advanceDialogue: () => {
    const d = get().dialogue
    if (!d) return
    if (d.index + 1 < d.lines.length) {
      set({ dialogue: { ...d, index: d.index + 1 } })
    } else {
      set({ dialogue: null, phase: get().phase === 'dialogue' ? 'playing' : get().phase })
      d.onDone?.()
    }
  },

  // --- quests ------------------------------------------------------------
  currentQuest: () => CHAPTER.quests[get().questIndex] ?? null,

  /** Report a story event. Advances the active quest when it matches. */
  progress: (type, target, amount = 1) => {
    const q = get().currentQuest()
    if (!q || q.type !== type || q.target !== target) return
    const p = get().questProgress + amount
    if (p < q.count) { set({ questProgress: p }); return }
    set({ questProgress: q.count })
    get().completeQuest()
  },

  completeQuest: () => {
    const q = get().currentQuest()
    if (!q) return
    if (q.reward) set((s) => ({ skills: { ...s.skills, [q.reward]: true } }))
    if (q.type === 'kill') set((s) => ({ maxMana: s.maxMana + 20, maxHp: s.maxHp + 20, hp: s.maxHp + 20 }))
    get().openDialogue(q.outro, () => {
      const next = get().questIndex + 1
      if (next >= CHAPTER.quests.length) {
        set({ phase: 'chapterEnd', questIndex: next })
        return
      }
      set({ questIndex: next, questProgress: 0 })
      get().showToast(`New quest: ${CHAPTER.quests[next].title}`)
      get().openDialogue(CHAPTER.quests[next].intro)
    })
  },

  // --- stats -------------------------------------------------------------
  damagePlayer: (amount) => {
    if (get().phase !== 'playing') return
    const hp = Math.max(0, get().hp - amount)
    set({ hp })
    if (hp <= 0) set({ phase: 'dead' })
  },
  heal: (amount) => set((s) => ({ hp: Math.min(s.maxHp, s.hp + amount) })),
  spendMana: (amount) => {
    if (get().mana < amount) return false
    set({ mana: get().mana - amount })
    return true
  },
  regenMana: (amount) => set((s) => ({ mana: Math.min(s.maxMana, s.mana + amount) })),
  respawn: () => {
    shared.respawnRequested = true
    set((s) => ({ phase: 'playing', hp: s.maxHp, mana: s.maxMana }))
  },

  // --- UI helpers --------------------------------------------------------
  showToast: (toast) => {
    set({ toast })
    clearTimeout(get()._toastTimer)
    set({ _toastTimer: setTimeout(() => set({ toast: '' }), 2600) })
  },
  setInteractHint: (interactHint) => { if (get().interactHint !== interactHint) set({ interactHint }) },
  setCooldowns: (cooldowns) => set({ cooldowns }),
  setBoss: (boss) => set({ boss }),
}))

// ---------------------------------------------------------------------------
// Mutable per-frame data shared between systems (never triggers renders).
// ---------------------------------------------------------------------------
export const shared = {
  playerPos: new Vector3(0, 5, 0),
  playerVel: new Vector3(),
  playerFacing: 0,            // radians, yaw the slime faces
  playerGrounded: false,
  respawnRequested: false,    // Player.jsx teleports to last checkpoint and clears it
  camYaw: 0,                  // set by CameraRig from mouse; 0 looks toward +z
  camPitch: 0.35,
  // Enemies register here: id -> { kind, position: Vector3, radius, alive, takeDamage(amount, element) }
  enemies: new Map(),
  questTarget: null,          // [x, z] of the active objective, or null (set by Story.jsx)
  pad: { connected: false, moveX: 0, moveY: 0 }, // analog left stick from gamepad.js (moveY +1 = forward)
}

if (import.meta.env.DEV) window.__game = { shared, useGame }
