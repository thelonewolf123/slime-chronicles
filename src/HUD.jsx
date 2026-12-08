import { useEffect, useRef, useState } from 'react'
import { useGame } from './store'
import { hasSave } from './save'
import { QUESTS, SKILLS, chapterAt } from './story/index'

// ---------------------------------------------------------------------------
// Genshin-inspired DOM overlay. All panels are inline-styled; the <style> tag
// only carries keyframes (fade / glow / toast / pulse).
// ---------------------------------------------------------------------------

const CREAM = '#f5ecd7'
const GOLD = '#e8c46a'
const NAVY = 'rgba(20,24,40,0.72)'
const BORDER = '1px solid rgba(232,196,106,0.5)'

const ELEMENT_COLORS = {
  water: '#5fc9ff',
  wind: '#7fe0b5',
  fire: '#ff8a4c',
  earth: '#d0a35c',
}

const SKILL_ORDER = ['waterBolt', 'galeDash', 'flameBurst', 'earthSpike']

const PANEL = {
  background: NAVY,
  border: BORDER,
  borderRadius: 12,
  boxShadow: '0 10px 30px rgba(0,0,0,0.35), inset 0 1px 0 rgba(245,236,215,0.06)',
  backdropFilter: 'blur(6px)',
  WebkitBackdropFilter: 'blur(6px)',
}

const CONTROLS = [
  ['WASD', 'Move'],
  ['Mouse', 'Look — click to lock'],
  ['Space', 'Jump / Glide'],
  ['LMB', 'Attack'],
  ['E', 'Skill'],
  ['Q', 'Ultimate'],
  ['Shift', 'Dash'],
  ['F', 'Devour / Talk'],
]

const KEYFRAMES = `
@keyframes hudFade { from { opacity: 0; transform: translateY(8px) } to { opacity: 1; transform: translateY(0) } }
@keyframes hudGlow {
  0%, 100% { box-shadow: 0 0 18px rgba(232,196,106,0.35), 0 0 44px rgba(232,196,106,0.12) }
  50% { box-shadow: 0 0 30px rgba(232,196,106,0.75), 0 0 68px rgba(232,196,106,0.32) }
}
@keyframes hudToast {
  0% { opacity: 0; transform: translate(-50%, -10px) }
  10% { opacity: 1; transform: translate(-50%, 0) }
  82% { opacity: 1; transform: translate(-50%, 0) }
  100% { opacity: 0; transform: translate(-50%, -6px) }
}
@keyframes hudPulse { 0%, 100% { opacity: 0.45 } 50% { opacity: 1 } }
@keyframes hudRise { from { opacity: 0; transform: translate(-50%, 10px) } to { opacity: 1; transform: translate(-50%, 0) } }
`

const clamp01 = (n) => Math.max(0, Math.min(1, Number.isFinite(n) ? n : 0))

function hpFillColor(ratio) {
  const r = Math.round(224 + (123 - 224) * ratio)
  const g = Math.round(82 + (216 - 82) * ratio)
  const b = Math.round(79 + (143 - 79) * ratio)
  return `rgb(${r},${g},${b})`
}

function barFillStyle(ratio) {
  return { width: `${ratio * 100}%`, height: '100%', borderRadius: 999, background: hpFillColor(ratio), transition: 'width 160ms linear, background 200ms linear' }
}

function TitleScreen() {
  const chapter = chapterAt(useGame((s) => s.questIndex))
  const [saved] = useState(() => hasSave())
  return (
    <div
      style={{
        position: 'absolute',
        inset: 0,
        pointerEvents: 'auto',
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        background:
          'radial-gradient(ellipse at 50% 38%, rgba(36,42,72,0.55) 0%, rgba(20,24,40,0.94) 55%, rgba(12,15,26,0.99) 100%)',
        animation: 'hudFade 700ms ease both',
      }}
    >
      <div style={{ width: 'min(680px, 90vw)', textAlign: 'center', fontFamily: 'system-ui, sans-serif' }}>
        <div style={{ color: GOLD, letterSpacing: 5, fontSize: 12, textTransform: 'uppercase', opacity: 0.9 }}>
          Chapter {chapter.number}
        </div>
        <h1
          style={{
            fontFamily: 'Georgia, serif',
            fontWeight: 400,
            fontSize: 'clamp(44px, 7vw, 76px)',
            margin: '10px 0 6px',
            color: CREAM,
            letterSpacing: 1,
            textShadow: '0 0 28px rgba(232,196,106,0.35)',
          }}
        >
          Slime Chronicles
        </h1>
        <div style={{ fontFamily: 'Georgia, serif', fontStyle: 'italic', color: GOLD, fontSize: 19, opacity: 0.95 }}>
          {chapter.title}
        </div>

        {saved ? (
          <div style={{ marginTop: 34, display: 'flex', gap: 16, justifyContent: 'center' }}>
            <button
              onClick={() => useGame.getState().continueGame()}
              style={{
                padding: '14px 58px',
                fontFamily: 'Georgia, serif',
                fontSize: 20,
                letterSpacing: 3,
                color: '#1b1a14',
                background: 'linear-gradient(180deg, #f4dda2, #e8c46a)',
                border: '1px solid rgba(255,244,214,0.8)',
                borderRadius: 999,
                cursor: 'pointer',
                animation: 'hudGlow 2.8s ease-in-out infinite',
              }}
            >
              Continue
            </button>
            <button
              onClick={() => useGame.getState().startGame()}
              style={{
                padding: '14px 58px',
                fontFamily: 'Georgia, serif',
                fontSize: 20,
                letterSpacing: 3,
                color: CREAM,
                background: 'transparent',
                border: BORDER,
                borderRadius: 999,
                cursor: 'pointer',
              }}
            >
              New Game
            </button>
          </div>
        ) : (
          <button
            onClick={() => useGame.getState().startGame()}
            style={{
              marginTop: 34,
              padding: '14px 58px',
              fontFamily: 'Georgia, serif',
              fontSize: 20,
              letterSpacing: 3,
              color: '#1b1a14',
              background: 'linear-gradient(180deg, #f4dda2, #e8c46a)',
              border: '1px solid rgba(255,244,214,0.8)',
              borderRadius: 999,
              cursor: 'pointer',
              animation: 'hudGlow 2.8s ease-in-out infinite',
            }}
          >
            Begin
          </button>
        )}

        <div
          style={{
            ...PANEL,
            marginTop: 42,
            padding: '18px 22px',
            display: 'grid',
            gridTemplateColumns: 'repeat(auto-fit, minmax(210px, 1fr))',
            gap: '9px 26px',
            textAlign: 'left',
          }}
        >
          {CONTROLS.map(([key, label]) => (
            <div key={key} style={{ display: 'flex', alignItems: 'center', gap: 10, fontSize: 12.5, color: 'rgba(245,236,215,0.78)' }}>
              <span
                style={{
                  minWidth: 52,
                  padding: '3px 8px',
                  textAlign: 'center',
                  fontFamily: 'system-ui, sans-serif',
                  fontSize: 10.5,
                  letterSpacing: 1,
                  color: GOLD,
                  border: '1px solid rgba(232,196,106,0.4)',
                  borderRadius: 6,
                  background: 'rgba(232,196,106,0.07)',
                }}
              >
                {key}
              </span>
              {label}
            </div>
          ))}
        </div>
      </div>
    </div>
  )
}

function Bars({ hp, maxHp, mana, maxMana }) {
  const hpRatio = clamp01(hp / (maxHp || 1))
  const manaRatio = clamp01(mana / (maxMana || 1))
  return (
    <div style={{ position: 'absolute', left: '50%', bottom: 26, transform: 'translateX(-50%)', width: 360 }}>
      <div style={{ ...PANEL, padding: '10px 14px', display: 'flex', flexDirection: 'column', gap: 9 }}>
        <div>
          <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 10.5, letterSpacing: 1.4, marginBottom: 4, color: 'rgba(245,236,215,0.72)' }}>
            <span style={{ color: '#a9e6b6' }}>HP</span>
            <span style={{ fontVariantNumeric: 'tabular-nums' }}>
              {Math.ceil(hp)} / {Math.ceil(maxHp)}
            </span>
          </div>
          <div style={{ height: 10, borderRadius: 999, background: 'rgba(255,255,255,0.1)', boxShadow: 'inset 0 1px 3px rgba(0,0,0,0.55)', overflow: 'hidden' }}>
            <div style={barFillStyle(hpRatio)} />
          </div>
        </div>
        <div>
          <div style={{ display: 'flex', justifyContent: 'space-between', fontSize: 10.5, letterSpacing: 1.4, marginBottom: 4, color: 'rgba(245,236,215,0.72)' }}>
            <span style={{ color: '#a9d2ff' }}>MANA</span>
            <span style={{ fontVariantNumeric: 'tabular-nums' }}>
              {Math.ceil(mana)} / {Math.ceil(maxMana)}
            </span>
          </div>
          <div style={{ height: 10, borderRadius: 999, background: 'rgba(255,255,255,0.1)', boxShadow: 'inset 0 1px 3px rgba(0,0,0,0.55)', overflow: 'hidden' }}>
            <div style={{ width: `${manaRatio * 100}%`, height: '100%', borderRadius: 999, background: 'linear-gradient(180deg, #8ec8ff, #6fb7ff)', transition: 'width 160ms linear' }} />
          </div>
        </div>
      </div>
    </div>
  )
}

function SkillBar({ skills, cooldowns }) {
  return (
    <div
      style={{
        position: 'absolute',
        right: 24,
        bottom: 24,
        ...PANEL,
        padding: '12px 14px 10px',
        display: 'flex',
        gap: 12,
      }}
    >
      {SKILL_ORDER.map((key) => {
        const skill = SKILLS[key]
        const unlocked = !!skills?.[key]
        const color = ELEMENT_COLORS[skill.element] || GOLD
        const frac = unlocked ? clamp01(cooldowns?.[key] ?? 0) : 0
        const seconds = frac > 0.001 ? skill.cooldown * frac : 0
        return (
          <div key={key} style={{ width: 66, display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 5 }}>
            <div
              title={`${skill.name} (${skill.key}) — ${skill.desc}`}
              style={{
                position: 'relative',
                width: 58,
                height: 58,
                borderRadius: '50%',
                background: unlocked ? 'rgba(14,19,34,0.92)' : 'rgba(16,18,26,0.82)',
                border: `2px solid ${unlocked ? color : 'rgba(245,236,215,0.2)'}`,
                boxShadow: unlocked ? `0 0 12px ${color}55, inset 0 0 14px ${color}22` : 'inset 0 0 10px rgba(0,0,0,0.5)',
                display: 'flex',
                alignItems: 'center',
                justifyContent: 'center',
                filter: unlocked ? 'none' : 'grayscale(1)',
                overflow: 'hidden',
              }}
            >
              <span
                style={{
                  fontFamily: 'system-ui, sans-serif',
                  fontSize: skill.key.length > 2 ? 10 : 13,
                  fontWeight: 600,
                  letterSpacing: 0.5,
                  color: unlocked ? CREAM : 'rgba(245,236,215,0.35)',
                  opacity: frac > 0.001 ? 0.4 : 1,
                  userSelect: 'none',
                }}
              >
                {skill.key}
              </span>

              {frac > 0.001 && (
                <>
                  <div
                    style={{
                      position: 'absolute',
                      inset: 0,
                      borderRadius: '50%',
                      pointerEvents: 'none',
                      background: `conic-gradient(rgba(5,8,16,0.82) 0deg ${frac * 360}deg, rgba(5,8,16,0) ${frac * 360}deg 360deg)`,
                    }}
                  />
                  <span
                    style={{
                      position: 'absolute',
                      bottom: 8,
                      width: '100%',
                      textAlign: 'center',
                      fontSize: 9.5,
                      fontWeight: 600,
                      color: GOLD,
                      fontVariantNumeric: 'tabular-nums',
                      pointerEvents: 'none',
                    }}
                  >
                    {seconds < 10 ? seconds.toFixed(1) : Math.round(seconds)}
                  </span>
                </>
              )}

              {!unlocked && (
                <span
                  style={{
                    position: 'absolute',
                    bottom: 2,
                    right: 3,
                    fontSize: 11,
                    color: 'rgba(245,236,215,0.55)',
                    filter: 'grayscale(1)',
                    pointerEvents: 'none',
                  }}
                >
                  🔒
                </span>
              )}
            </div>
            <div
              style={{
                fontFamily: 'system-ui, sans-serif',
                fontSize: 9.5,
                lineHeight: 1.2,
                textAlign: 'center',
                color: unlocked ? color : 'rgba(245,236,215,0.3)',
                textShadow: unlocked ? `0 0 8px ${color}55` : 'none',
              }}
            >
              {skill.name}
            </div>
          </div>
        )
      })}
    </div>
  )
}

function QuestTracker({ questIndex, questProgress, quests }) {
  const quest = quests[questIndex]
  if (!quest) return null
  return (
    <div
      key={quest.id}
      style={{
        position: 'absolute',
        top: 24,
        left: 24,
        maxWidth: 310,
        ...PANEL,
        padding: '12px 16px 13px',
        animation: 'hudFade 400ms ease both',
      }}
    >
      <div style={{ display: 'flex', alignItems: 'center', gap: 9 }}>
        <span
          style={{
            width: 9,
            height: 9,
            background: GOLD,
            transform: 'rotate(45deg)',
            boxShadow: '0 0 10px rgba(232,196,106,0.9)',
            flex: 'none',
          }}
        />
        <span style={{ fontFamily: 'Georgia, serif', fontSize: 16, color: CREAM, letterSpacing: 0.3 }}>
          {quest.title}
        </span>
      </div>
      <div style={{ fontSize: 12, lineHeight: 1.5, color: 'rgba(245,236,215,0.72)', marginTop: 7, paddingLeft: 18 }}>
        {quest.objective}
      </div>
      {quest.count > 1 && (
        <div style={{ fontSize: 11.5, color: GOLD, marginTop: 7, paddingLeft: 18, fontVariantNumeric: 'tabular-nums', letterSpacing: 0.5 }}>
          {Math.min(questProgress, quest.count)} / {quest.count}
        </div>
      )}
    </div>
  )
}

function BossBar({ boss }) {
  if (!boss) return null
  const ratio = clamp01(boss.hp / (boss.maxHp || 1))
  return (
    <div
      style={{
        position: 'absolute',
        top: 62,
        left: '50%',
        transform: 'translateX(-50%)',
        width: 'min(520px, 66vw)',
        textAlign: 'center',
      }}
    >
      <div
        style={{
          fontFamily: 'Georgia, serif',
          fontSize: 15,
          letterSpacing: 3,
          textTransform: 'uppercase',
          color: CREAM,
          textShadow: '0 1px 8px rgba(0,0,0,0.9)',
          marginBottom: 6,
        }}
      >
        {boss.name}
      </div>
      <div
        style={{
          height: 12,
          borderRadius: 999,
          background: 'rgba(8,10,16,0.72)',
          border: '1px solid rgba(224,82,79,0.55)',
          boxShadow: '0 0 16px rgba(224,82,79,0.25)',
          overflow: 'hidden',
        }}
      >
        <div
          style={{
            width: `${ratio * 100}%`,
            height: '100%',
            borderRadius: 999,
            background: 'linear-gradient(180deg, #ff7a66, #b3272c)',
            transition: 'width 180ms linear',
          }}
        />
      </div>
    </div>
  )
}

function DialogueBox({ dialogue, revealed, dlgText, onAdvance }) {
  const line = dialogue.lines[dialogue.index]
  if (!line) return null
  const isEcho = line.speaker === 'Echo'
  const typing = revealed < dlgText.length
  return (
    <div
      onClick={onAdvance}
      style={{
        position: 'absolute',
        left: '50%',
        bottom: 128,
        transform: 'translateX(-50%)',
        width: 'min(720px, 92vw)',
        pointerEvents: 'auto',
        cursor: 'pointer',
        ...PANEL,
        padding: '16px 22px 14px',
        animation: 'hudFade 240ms ease both',
        userSelect: 'none',
      }}
    >
      <div
        style={{
          display: 'inline-block',
          padding: '2px 12px 3px',
          marginTop: -28,
          marginBottom: 8,
          background: 'rgba(14,18,32,0.95)',
          border: BORDER,
          borderRadius: 999,
          fontFamily: 'Georgia, serif',
          fontSize: 13,
          letterSpacing: 1.2,
          color: isEcho ? '#a8d8f0' : GOLD,
          fontStyle: isEcho ? 'italic' : 'normal',
          boxShadow: '0 2px 10px rgba(0,0,0,0.4)',
        }}
      >
        {line.speaker}
      </div>
      <div
        style={{
          fontFamily: 'system-ui, sans-serif',
          fontSize: 14.5,
          lineHeight: 1.6,
          color: 'rgba(245,236,215,0.94)',
          minHeight: 46,
        }}
      >
        {dlgText.slice(0, revealed)}
        <span style={{ opacity: typing ? 0.85 : 0 }}>|</span>
      </div>
      <div
        style={{
          marginTop: 8,
          textAlign: 'right',
          fontSize: 10.5,
          letterSpacing: 1.2,
          color: 'rgba(232,196,106,0.7)',
          animation: 'hudPulse 1.8s ease-in-out infinite',
        }}
      >
        ▼ Space / Click
      </div>
    </div>
  )
}

function DeadScreen({ onRespawn }) {
  return (
    <div
      style={{
        position: 'absolute',
        inset: 0,
        pointerEvents: 'auto',
        display: 'flex',
        flexDirection: 'column',
        alignItems: 'center',
        justifyContent: 'center',
        gap: 18,
        background: 'radial-gradient(ellipse at center, rgba(70,10,16,0.78) 0%, rgba(26,5,9,0.94) 70%, rgba(12,2,5,0.98) 100%)',
        animation: 'hudFade 600ms ease both',
        fontFamily: 'system-ui, sans-serif',
      }}
    >
      <div style={{ fontFamily: 'Georgia, serif', fontSize: 'clamp(32px, 5vw, 48px)', color: '#f0c9c0', letterSpacing: 1, textShadow: '0 0 26px rgba(190,50,50,0.5)' }}>
        You have dissolved...
      </div>
      <button
        onClick={onRespawn}
        style={{
          padding: '12px 42px',
          fontFamily: 'Georgia, serif',
          fontSize: 17,
          letterSpacing: 2,
          color: '#1b1a14',
          background: 'linear-gradient(180deg, #f4dda2, #e8c46a)',
          border: '1px solid rgba(255,244,214,0.8)',
          borderRadius: 999,
          cursor: 'pointer',
          animation: 'hudGlow 2.8s ease-in-out infinite',
        }}
      >
        Reform
      </button>
      <div style={{ fontSize: 11.5, color: 'rgba(245,236,215,0.5)', letterSpacing: 0.8 }}>
        Your essence scatters into the earth...
      </div>
    </div>
  )
}

function ChapterEndScreen({ skills }) {
  const learned = SKILL_ORDER.filter((k) => skills?.[k])
  const ended = useGame((s) => s.endedChapter) ?? chapterAt(QUESTS.length - 1)
  const next = QUESTS[useGame((s) => s.questIndex)]?.chapter
  return (
    <div
      style={{
        position: 'absolute',
        inset: 0,
        pointerEvents: 'auto',
        display: 'flex',
        alignItems: 'center',
        justifyContent: 'center',
        background:
          'radial-gradient(ellipse at 50% 40%, rgba(30,36,64,0.85) 0%, rgba(12,15,26,0.97) 65%, rgba(6,8,14,0.99) 100%)',
        animation: 'hudFade 900ms ease both',
        fontFamily: 'system-ui, sans-serif',
      }}
    >
      <div
        style={{
          ...PANEL,
          padding: '44px 48px 38px',
          width: 'min(620px, 90vw)',
          textAlign: 'center',
          boxShadow: '0 20px 60px rgba(0,0,0,0.5), inset 0 1px 0 rgba(245,236,215,0.08)',
        }}
      >
        <div style={{ color: GOLD, letterSpacing: 5, fontSize: 11, textTransform: 'uppercase' }}>
          Chapter {ended.number} Complete
        </div>
        <div
          style={{
            fontFamily: 'Georgia, serif',
            fontSize: 'clamp(26px, 4vw, 38px)',
            color: CREAM,
            margin: '12px 0 6px',
            letterSpacing: 0.5,
            textShadow: '0 0 26px rgba(232,196,106,0.35)',
          }}
        >
          {ended.title}
        </div>
        <div style={{ width: 76, height: 1, background: 'rgba(232,196,106,0.5)', margin: '18px auto 20px' }} />
        <div style={{ fontFamily: 'Georgia, serif', fontStyle: 'italic', color: GOLD, fontSize: 15, opacity: 0.95 }}>
          {next ? `Next: Chapter ${next.number}, ${next.title}` : 'To be continued...'}
        </div>
        {next && (
          <button
            onClick={() => useGame.getState().continueStory()}
            style={{
              marginTop: 22,
              padding: '11px 44px',
              fontFamily: 'Georgia, serif',
              fontSize: 17,
              letterSpacing: 2.5,
              color: '#1b1a14',
              background: 'linear-gradient(180deg, #f4dda2, #e8c46a)',
              border: '1px solid rgba(255,244,214,0.8)',
              borderRadius: 999,
              cursor: 'pointer',
              animation: 'hudGlow 2.8s ease-in-out infinite',
            }}
          >
            Continue
          </button>
        )}

        <div style={{ marginTop: 30, textAlign: 'left' }}>
          <div style={{ fontSize: 10.5, letterSpacing: 2.5, textTransform: 'uppercase', color: 'rgba(245,236,215,0.55)', marginBottom: 10 }}>
            Skills learned
          </div>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 7 }}>
            {learned.length === 0 && (
              <div style={{ fontSize: 12.5, color: 'rgba(245,236,215,0.45)' }}>No skills recorded.</div>
            )}
            {learned.map((k) => {
              const s = SKILLS[k]
              const color = ELEMENT_COLORS[s.element] || GOLD
              return (
                <div
                  key={k}
                  style={{
                    display: 'flex',
                    alignItems: 'center',
                    gap: 10,
                    padding: '8px 12px',
                    borderRadius: 8,
                    background: 'rgba(255,255,255,0.03)',
                    border: '1px solid rgba(232,196,106,0.14)',
                  }}
                >
                  <span style={{ width: 8, height: 8, borderRadius: '50%', background: color, boxShadow: `0 0 10px ${color}` }} />
                  <span style={{ fontFamily: 'Georgia, serif', fontSize: 14, color: CREAM, flex: 1 }}>{s.name}</span>
                  <span style={{ fontSize: 10, letterSpacing: 1.5, textTransform: 'uppercase', color }}>{s.element}</span>
                  <span style={{ fontSize: 10, color: 'rgba(245,236,215,0.4)' }}>{s.key}</span>
                </div>
              )
            })}
          </div>
        </div>
      </div>
    </div>
  )
}

export default function HUD() {
  const phase = useGame((s) => s.phase)
  const hp = useGame((s) => s.hp)
  const maxHp = useGame((s) => s.maxHp)
  const mana = useGame((s) => s.mana)
  const maxMana = useGame((s) => s.maxMana)
  const skills = useGame((s) => s.skills)
  const cooldowns = useGame((s) => s.cooldowns)
  const questIndex = useGame((s) => s.questIndex)
  const questProgress = useGame((s) => s.questProgress)
  const dialogue = useGame((s) => s.dialogue)
  const toast = useGame((s) => s.toast)
  const interactHint = useGame((s) => s.interactHint)
  const boss = useGame((s) => s.boss)

  const [typeState, setTypeState] = useState({ key: '', revealed: 0 })
  const timerRef = useRef(null)
  const typingRef = useRef(false)

  const dlgText = dialogue?.lines?.[dialogue.index]?.text ?? ''
  const dlgIndex = dialogue?.index ?? -1
  const dialogueOpen = phase === 'dialogue' && !!dialogue

  // A new line resets the reveal automatically; no setState needed to reset.
  const lineKey = dlgIndex >= 0 ? `${dlgIndex}:${dlgText}` : ''
  const revealed = typeState.key === lineKey ? Math.min(typeState.revealed, dlgText.length) : 0

  // Typewriter: reveal characters over time, restarting per line.
  useEffect(() => {
    if (timerRef.current) {
      clearInterval(timerRef.current)
      timerRef.current = null
    }
    if (!dlgText) {
      typingRef.current = false
      return
    }
    typingRef.current = true
    let i = 0
    const key = `${dlgIndex}:${dlgText}`
    timerRef.current = setInterval(() => {
      i += 1
      setTypeState({ key, revealed: i })
      if (i >= dlgText.length && timerRef.current) {
        typingRef.current = false
        clearInterval(timerRef.current)
        timerRef.current = null
      }
    }, 18)
    return () => {
      if (timerRef.current) {
        clearInterval(timerRef.current)
        timerRef.current = null
      }
    }
  }, [dlgText, dlgIndex])

  // First press reveals the whole line; the next advances the dialogue.
  const advance = () => {
    if (!dialogue) return
    const key = `${dlgIndex}:${dlgText}`
    if (typingRef.current) {
      if (timerRef.current) {
        clearInterval(timerRef.current)
        timerRef.current = null
      }
      typingRef.current = false
      setTypeState({ key, revealed: dlgText.length })
      return
    }
    useGame.getState().advanceDialogue()
  }

  // Key handling only while a dialogue box is open.
  useEffect(() => {
    if (!dialogueOpen) return
    const onKeyDown = (e) => {
      if (e.repeat) return
      if (e.key === ' ' || e.key === 'Enter' || e.key.toLowerCase() === 'f') {
        e.preventDefault()
        advance()
      }
    }
    window.addEventListener('keydown', onKeyDown)
    return () => window.removeEventListener('keydown', onKeyDown)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [dialogueOpen, dlgText, dlgIndex])

  const inGame = phase === 'playing' || phase === 'dialogue'
  const hint = interactHint ? interactHint.replace(/^F\s+/, '[F] ') : ''

  return (
    <>
      <style>{KEYFRAMES}</style>
      <div
        style={{
          position: 'fixed',
          inset: 0,
          zIndex: 10,
          pointerEvents: 'none',
          fontFamily: 'system-ui, -apple-system, "Segoe UI", sans-serif',
          color: CREAM,
          overflow: 'hidden',
        }}
      >
        {phase === 'title' && <TitleScreen />}

        {inGame && (
          <QuestTracker questIndex={questIndex} questProgress={questProgress} quests={QUESTS} />
        )}

        {inGame && boss && <BossBar boss={boss} />}

        {inGame && <Bars hp={hp} maxHp={maxHp} mana={mana} maxMana={maxMana} />}

        {inGame && hint && (
          <div
            style={{
              position: 'absolute',
              left: '50%',
              bottom: 118,
              transform: 'translateX(-50%)',
              padding: '5px 14px',
              borderRadius: 999,
              background: 'rgba(20,24,40,0.72)',
              border: '1px solid rgba(232,196,106,0.4)',
              fontSize: 11.5,
              letterSpacing: 0.6,
              color: 'rgba(245,236,215,0.85)',
              whiteSpace: 'nowrap',
              animation: 'hudRise 200ms ease both',
              backdropFilter: 'blur(6px)',
              WebkitBackdropFilter: 'blur(6px)',
            }}
          >
            {hint}
          </div>
        )}

        {inGame && <SkillBar skills={skills} cooldowns={cooldowns} />}

        {dialogueOpen && (
          <DialogueBox dialogue={dialogue} revealed={revealed} dlgText={dlgText} onAdvance={advance} />
        )}

        {toast && (
          <div
            key={toast}
            style={{
              position: 'absolute',
              top: '17%',
              left: '50%',
              transform: 'translate(-50%, 0)',
              padding: '9px 24px',
              borderRadius: 999,
              background: 'rgba(20,24,40,0.82)',
              border: '1px solid rgba(232,196,106,0.55)',
              boxShadow: '0 6px 24px rgba(0,0,0,0.45), 0 0 18px rgba(232,196,106,0.15)',
              fontSize: 13,
              letterSpacing: 0.4,
              color: CREAM,
              whiteSpace: 'nowrap',
              animation: 'hudToast 2.6s ease forwards',
              backdropFilter: 'blur(6px)',
              WebkitBackdropFilter: 'blur(6px)',
            }}
          >
            {toast}
          </div>
        )}

        {phase === 'playing' && (
          <div
            style={{
              position: 'absolute',
              left: '50%',
              top: '50%',
              width: 5,
              height: 5,
              marginLeft: -2.5,
              marginTop: -2.5,
              borderRadius: '50%',
              background: 'rgba(245,236,215,0.9)',
              boxShadow: '0 0 5px rgba(0,0,0,0.8), 0 0 8px rgba(245,236,215,0.5)',
            }}
          />
        )}

        {phase === 'dead' && <DeadScreen onRespawn={() => useGame.getState().respawn()} />}

        {phase === 'chapterEnd' && <ChapterEndScreen skills={skills} />}
      </div>
    </>
  )
}
