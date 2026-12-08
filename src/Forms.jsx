import { useEffect, useRef } from 'react'
import { useFrame } from '@react-three/fiber'
import { shared, useGame } from './store'
import { FORMS, FORM_ORDER, FORM_RULES } from './story/index'
import { sfx } from './audio'

// ---------------------------------------------------------------------------
// Form switching: keys 1-6 pick a slot, R cycles. Essence, locks, morph and
// switch cooldowns all live on the mutable `shared` object so frame loops can
// read them without re-rendering. HUD values are pushed into the store.
// ---------------------------------------------------------------------------

/** Maximum essence of a form, or Infinity when it never runs out. */
export function essenceMax(key) {
  return FORMS[key].essence
    ? FORMS[key].essence.max * (1 + useGame.getState().kingdomBonus().essence)
    : Infinity
}

/** Spend essence from the current form. Unlimited forms always succeed. */
export function spendEssence(amount) {
  const { form } = useGame.getState()
  if (FORMS[form].essence === null) return true
  const current = shared.formEssence[form] ?? essenceMax(form)
  if (current < amount) return false
  shared.formEssence[form] = current - amount
  return true
}

/** Try to wear a form. Returns true when the change started. */
export function requestForm(key) {
  const g = useGame.getState()
  const def = FORMS[key]
  if (!def) return false
  if (!g.forms[key]) { g.showToast('You have not learned that form yet'); return false }
  if (key === g.form) return false
  if (g.phase !== 'playing') return false
  if (shared.morphT > 0) return false
  if (shared.switchCd > 0) {
    g.showToast(`Shape still settling: ${shared.switchCd.toFixed(1)}s`)
    return false
  }
  if (FORM_RULES.groundedOnly && !shared.playerGrounded) {
    g.showToast('Land first to change shape')
    return false
  }
  if ((shared.formLock[key] ?? 0) > 0) {
    g.showToast(`${def.name} is spent: ${Math.ceil(shared.formLock[key])}s`)
    return false
  }
  g.setForm(key)
  shared.morphT = FORM_RULES.morphTime
  shared.switchCd = FORM_RULES.switchCooldown
  shared.formMove = null
  sfx.dash()
  return true
}

/** Drop back to the slime body, with the usual morph delay. */
function forceRevert(message) {
  const g = useGame.getState()
  g.setForm('slime')
  shared.morphT = FORM_RULES.morphTime
  shared.switchCd = FORM_RULES.switchCooldown
  shared.formMove = null
  g.showToast(message)
}

export default function Forms() {
  const hudAcc = useRef(0)

  // Keyboard: slots 1-6 and R to cycle.
  useEffect(() => {
    const onKeyDown = (e) => {
      if (e.repeat) return
      if (useGame.getState().phase !== 'playing') return

      if (e.code === 'KeyR') {
        const g = useGame.getState()
        const start = FORM_ORDER.indexOf(g.form)
        for (let i = 1; i <= FORM_ORDER.length; i += 1) {
          const key = FORM_ORDER[(start + i) % FORM_ORDER.length]
          if (!g.forms[key]) continue
          if ((shared.formLock[key] ?? 0) > 0) continue
          if (key !== g.form) requestForm(key)
          break
        }
        return
      }

      if (!e.code.startsWith('Digit')) return
      const slot = Number(e.code.slice(5))
      if (!Number.isFinite(slot)) return
      const key = FORM_ORDER.find((k) => FORMS[k].slot === slot)
      if (key) requestForm(key)
    }

    window.addEventListener('keydown', onKeyDown)
    return () => window.removeEventListener('keydown', onKeyDown)
  }, [])

  // Death always drops the shape immediately.
  useEffect(() => {
    const unsub = useGame.subscribe((state, prev) => {
      if (state.phase === 'dead' && prev?.phase !== 'dead') {
        useGame.getState().setForm('slime')
        shared.morphT = 0
        shared.formMove = null
      }
    })
    return unsub
  }, [])

  useFrame((_, delta) => {
    const dt = Math.min(delta, 0.05)
    const g = useGame.getState()
    if (g.phase !== 'playing') return

    shared.morphT = Math.max(0, shared.morphT - dt)
    shared.switchCd = Math.max(0, shared.switchCd - dt)
    shared.formAttackT = Math.max(0, shared.formAttackT - dt)

    const bonus = g.kingdomBonus()

    for (const key of FORM_ORDER) {
      if (!g.forms[key]) continue
      const e = FORMS[key].essence
      if (!e) continue

      const max = essenceMax(key)
      if (shared.formEssence[key] === undefined) shared.formEssence[key] = max

      if (key === g.form) {
        let essence = shared.formEssence[key] - e.drain * dt
        if (essence <= 0) {
          essence = 0
          shared.formLock[key] = e.overheat * Math.max(0.2, 1 + bonus.overheat)
          forceRevert(`${FORMS[key].name} gave out. Back to slime.`)
        }
        shared.formEssence[key] = essence
      } else if ((shared.formLock[key] ?? 0) > 0) {
        shared.formLock[key] = Math.max(0, shared.formLock[key] - dt)
      } else {
        shared.formEssence[key] = Math.min(max, shared.formEssence[key] + e.regen * dt)
      }
    }

    const worn = FORMS[g.form]
    if (worn?.hpDrain > 0) {
      const newHp = Math.max(1, g.hp - worn.hpDrain * dt)
      useGame.setState({ hp: newHp })
      if (newHp <= g.maxHp * 0.12) forceRevert('The crown is eating you. Back to slime.')
    }

    hudAcc.current += dt
    if (hudAcc.current >= 0.1) {
      hudAcc.current = 0
      const forms = {}
      for (const key of FORM_ORDER) {
        if (!g.forms[key]) continue
        const max = essenceMax(key)
        forms[key] = {
          essence: FORMS[key].essence ? (shared.formEssence[key] ?? max) / max : 1,
          lockedFor: shared.formLock[key] ?? 0,
        }
      }
      g.setFormHud({ forms, switchCd: shared.switchCd, morphT: shared.morphT })
    }
  })

  return null
}
