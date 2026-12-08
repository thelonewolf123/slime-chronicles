import { create } from 'zustand'
import { Vector3 } from 'three'
import { QUESTS, FORMS, BUILDINGS } from './story/index'
import { readSave, writeSave, clearSave } from './save'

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
  questIndex: 0,           // global index into QUESTS (all chapters, in order)
  endedChapter: null,      // chapter object shown on the chapter-complete screen
  questProgress: 0,
  dialogue: null,          // { lines: [{speaker,text}], index, onDone }
  toast: '',               // short message at screen centre
  inputMode: 'keyboard',   // 'keyboard' | 'gamepad'
  padFamily: 'xbox',       // 'xbox' | 'playstation'
  interactHint: '',        // e.g. "F  Devour Glowmoss"
  boss: null,              // { name, hp, maxHp } while a boss is active
  forms: { slime: true },  // unlocked form keys
  form: 'slime',           // current form key
  formHud: {},             // key -> { essence: 0..1, lockedFor: seconds } pushed by Forms.jsx for the HUD
  resources: { timber: 0, stone: 0, glimmer: 0 },
  built: {},               // building key -> true

  // --- lifecycle ---------------------------------------------------------
  startGame: () => {
    clearSave()
    set({ phase: 'playing' })
    get().openDialogue(QUESTS[0].intro)
  },

  // --- persistence -------------------------------------------------------
  saveGame: () => {
    const phase = get().phase
    if (phase !== 'playing' && phase !== 'chapterEnd') return
    writeSave({
      hp: get().hp,
      maxHp: get().maxHp,
      mana: get().mana,
      maxMana: get().maxMana,
      skills: get().skills,
      questIndex: get().questIndex,
      questProgress: get().questProgress,
      forms: get().forms,
      resources: get().resources,
      built: get().built,
      phase: phase === 'chapterEnd' ? 'chapterEnd' : 'playing',
      endedChapterIndex: phase === 'chapterEnd' ? get().questIndex - 1 : null,
      pos: [shared.playerPos.x, shared.playerPos.y, shared.playerPos.z],
    })
  },
  continueGame: () => {
    const data = readSave()
    if (!data) { get().startGame(); return }
    set({
      hp: data.hp,
      maxHp: data.maxHp,
      mana: data.mana,
      maxMana: data.maxMana,
      skills: { ...get().skills, ...data.skills },
      questIndex: data.questIndex,
      questProgress: data.questProgress,
      forms: { slime: true, ...data.forms },
      resources: { timber: 0, stone: 0, glimmer: 0, ...data.resources },
      built: data.built ?? {},
      form: 'slime',
    })
    shared.savedPos = data.pos ?? null
    shared.respawnRequested = true
    if (data.phase === 'chapterEnd' && QUESTS[data.endedChapterIndex]) {
      set({ phase: 'chapterEnd', endedChapter: QUESTS[data.endedChapterIndex].chapter })
    } else {
      set({ phase: 'playing' })
      const quest = get().currentQuest()
      if (quest) get().showToast(`Quest: ${quest.title}`)
      else get().showToast('Welcome back')
    }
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
  currentQuest: () => QUESTS[get().questIndex] ?? null,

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
    if (q.form) get().unlockForm(q.form)
    if (q.grant) get().addResources(q.grant)
    if (q.type === 'kill') set((s) => ({ maxMana: s.maxMana + 20, maxHp: s.maxHp + 20, hp: s.maxHp + 20 }))
    if (q.bonus) {
      set((s) => ({
        maxHp: s.maxHp + (q.bonus.maxHp ?? 0),
        hp: s.maxHp + (q.bonus.maxHp ?? 0),
        maxMana: s.maxMana + (q.bonus.maxMana ?? 0),
        mana: s.maxMana + (q.bonus.maxMana ?? 0),
      }))
    }
    get().openDialogue(q.outro, () => {
      const next = get().questIndex + 1
      const nextQuest = QUESTS[next]
      // End of a chapter (or of the whole story): show the chapter screen.
      if (!nextQuest || nextQuest.chapter !== q.chapter) {
        set({ phase: 'chapterEnd', endedChapter: q.chapter, questIndex: next, questProgress: 0 })
        get().saveGame()
        return
      }
      set({ questIndex: next, questProgress: 0 })
      get().saveGame()
      get().showToast(`New quest: ${nextQuest.title}`)
      get().openDialogue(nextQuest.intro)
    })
  },

  /** Leave the chapter-complete screen and start the next chapter. */
  continueStory: () => {
    const q = QUESTS[get().questIndex]
    if (!q) return
    set({ phase: 'playing', endedChapter: null })
    get().saveGame()
    get().showToast(`Chapter ${q.chapter.number}: ${q.chapter.title}`)
    get().openDialogue(q.intro)
  },

  // --- forms & kingdom ---------------------------------------------------
  unlockForm: (key) => {
    if (!FORMS[key] || get().forms[key]) return
    set((s) => ({ forms: { ...s.forms, [key]: true } }))
    get().showToast(`New form: ${FORMS[key].name} [${FORMS[key].slot}]`)
  },
  setForm: (key) => set({ form: key }),
  setFormHud: (formHud) => set({ formHud }),

  addResources: (obj) => {
    if (!obj) return
    set((s) => {
      const resources = { ...s.resources }
      let changed = false
      for (const key of ['timber', 'stone', 'glimmer']) {
        const amount = obj[key]
        if (typeof amount === 'number') { resources[key] += amount; changed = true }
      }
      return changed ? { resources } : {}
    })
  },
  canAfford: (cost) => {
    if (!cost) return true
    const resources = get().resources
    return Object.keys(cost).every((key) => (resources[key] ?? 0) >= cost[key])
  },
  kingdomBonus: () => {
    const bonus = { maxHp: 0, damage: 0, essence: 0, overheat: 0, manaRegen: 0 }
    for (const key of Object.keys(get().built)) {
      const effect = BUILDINGS[key]?.effect
      if (!effect) continue
      for (const field of Object.keys(bonus)) bonus[field] += effect[field] ?? 0
    }
    return bonus
  },
  population: () => {
    let total = 0
    for (const key of Object.keys(get().built)) total += BUILDINGS[key]?.housing ?? 0
    return total
  },
  build: (key) => {
    const b = BUILDINGS[key]
    if (!b || get().built[key] || !get().canAfford(b.cost)) return false
    set((s) => {
      const resources = { ...s.resources }
      for (const k of Object.keys(b.cost ?? {})) resources[k] -= b.cost[k]
      return { resources, built: { ...s.built, [key]: true } }
    })
    if (b.effect?.maxHp) set((s) => ({ maxHp: s.maxHp + b.effect.maxHp, hp: s.hp + b.effect.maxHp }))
    get().showToast(`${b.name} built`)
    get().saveGame() // before progress(): a quest outro switches to dialogue, which skips saving
    get().progress('build', key)
    return true
  },

  // --- stats -------------------------------------------------------------
  damagePlayer: (amount) => {
    if (get().phase !== 'playing') return
    const taken = amount * (FORMS[get().form]?.damageTaken ?? 1)
    const hp = Math.max(0, get().hp - taken)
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
  setInput: (inputMode, padFamily) => {
    if (get().inputMode === inputMode && get().padFamily === padFamily) return
    set({ inputMode, padFamily })
  },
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
  savedPos: null,             // [x, y, z] restored from a save, or null
  camYaw: 0,                  // set by CameraRig from mouse; 0 looks toward +z
  camPitch: 0.35,
  // Enemies register here: id -> { kind, position: Vector3, radius, alive, takeDamage(amount, element) }
  enemies: new Map(),
  questTarget: null,          // [x, z] of the active objective, or null (set by Story.jsx)
  pad: { connected: false, moveX: 0, moveY: 0 }, // analog left stick from gamepad.js (moveY +1 = forward)
  morphT: 0,          // seconds left of a shape change (no attacks while > 0)
  switchCd: 0,        // seconds before another shape change is allowed
  formEssence: {},    // form key -> current essence (absolute)
  formLock: {},       // form key -> seconds left before an exhausted form can be worn again
  formMove: null,     // active charge / pounce from Magic.jsx, consumed by Player.jsx
  formAttackT: 0,     // seconds left of the current form attack animation
}

if (import.meta.env.DEV) window.__game = { shared, useGame }

// Autosave every 15s and whenever the page is about to unload.
if (typeof window !== 'undefined') {
  setInterval(() => useGame.getState().saveGame(), 15000)
  window.addEventListener('beforeunload', () => useGame.getState().saveGame())
}
