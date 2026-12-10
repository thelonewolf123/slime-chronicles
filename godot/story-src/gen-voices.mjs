// Voice every line of the Godot story (data/story/story.json) with the
// livehint.ai/social TTS helper (cached by content, so reruns are free).
//   node --env-file=../../livehint.ai/social/.env story-src/gen-voices.mjs   (from godot/)
// Writes assets/voices/<hash>.mp3 and assets/voices/manifest.json: "Speaker|text" -> file.
import { execFile } from 'node:child_process'
import { mkdir, rm, writeFile, readFile } from 'node:fs/promises'
import { promisify } from 'node:util'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { speak } from '../../../livehint.ai/social/src/tts.js'
import { CAST } from './cast.mjs'

const run = promisify(execFile)
const godot = path.dirname(path.dirname(fileURLToPath(import.meta.url)))
const outDir = path.join(godot, 'assets', 'voices')
const cacheDir = path.join(godot, '..', '.voice-cache')
const story = JSON.parse(await readFile(path.join(godot, 'data', 'story', 'story.json'), 'utf8'))

// Every line keeps the line spoken just before it in the same scene, so the
// delivery can react to it instead of reading each sentence cold.
const lines = []
for (const ch of story.chapters) for (const q of ch.quests) for (const scene of [q.intro || [], q.outro || []])
  scene.forEach((l, i) => lines.push({ ...l, prev: i > 0 ? scene[i - 1] : null }))
for (const n of Object.values(story.npcs)) { lines.push(n.line); for (const a of n.appears) if (a.line) lines.push(a.line) }
// Villagers' own barks, overheard conversations and village-mood lines
// (data/defs/barks.json), spoken under each citizen's display name.
const barks = JSON.parse(await readFile(path.join(godot, 'data', 'defs', 'barks.json'), 'utf8'))
const citizens = JSON.parse(await readFile(path.join(godot, 'data', 'defs', 'citizens.json'), 'utf8')).citizens
const who = (key) => citizens[key]?.name ?? key
const BARK = 'A short line said out loud in passing, in the moment, not to an audience; it can be overheard from a few steps away.'
for (const [key, triggers] of Object.entries(barks.lines))
  for (const [trigger, texts] of Object.entries(triggers))
    for (const t of texts) lines.push({ s: who(key), t, note: `${BARK} Situation: ${trigger.replace(/_/g, ' ')}.` })
for (const convo of [...barks.convos, ...barks.suspicious_convos])
  convo.forEach(([key, t], i) => lines.push({ s: who(key), t, prev: i > 0 ? { s: who(convo[i - 1][0]), t: convo[i - 1][1] } : null, note: BARK }))
for (const l of barks.dialogue) lines.push(l)
const unique = [...new Map(lines.map((l) => [`${l.s}|${l.t}`, l])).values()]

// Shared direction: conversational, acted, at a natural speaking rate.
const NATURAL = 'Perform it like a voice actor in a scene, talking to someone, not reading aloud. Natural conversational pace (around 150 words per minute), relaxed breathing, real pauses only where a person would pause, contractions and rhythm of everyday speech.'
const direction = (l, cast) => {
  let d = `${cast.instructions} ${NATURAL}`
  if (l.prev) d += ` This line answers ${l.prev.s}, who just said: "${l.prev.t.replace(/[[\]]/g, '')}"`
  if (l.note) d += ` ${l.note}`
  return d
}
// The inner voices sit "inside the head": a little closer and roomier.
const FX = { Sage: 'highpass=f=90,aecho=0.85:0.55:28|46:0.18|0.10', Narrator: 'highpass=f=70',
  'Ethan (thought)': 'highpass=f=90,aecho=0.85:0.55:24|40:0.14|0.08', 'Unknown Voice': 'highpass=f=60,aecho=0.8:0.7:90|160:0.35|0.22' }
// Level every clip to the same loudness, add a breath of lead-in and a soft tail
// so lines neither jump in volume nor start/stop on a hard edge.
const post = (speaker) => [FX[speaker], 'adelay=70', 'loudnorm=I=-16:TP=-1.5:LRA=9', 'afade=t=in:d=0.03', 'apad=pad_dur=0.22']
  .filter(Boolean).join(',')

await rm(outDir, { recursive: true, force: true })
await mkdir(outDir, { recursive: true })
const manifest = {}
let fresh = 0
for (const [i, l] of unique.entries()) {
  const cast = CAST[l.s]
  if (!cast) throw new Error(`No voice for speaker "${l.s}"`)
  const r = await speak(l.t.replace(/[[\]]/g, ''), { voice: cast.voice, instructions: direction(l, cast) }, cacheDir)
  const name = path.basename(r.file).replace(/\.\w+$/, '.mp3')
  await run('ffmpeg', ['-v', 'error', '-y', '-i', r.file, '-af', post(l.s), '-ar', '24000', '-ac', '1', '-b:a', '64k', path.join(outDir, name)])
  manifest[`${l.s}|${l.t}`] = name
  if (!r.cached) fresh++
  console.log(`${String(i + 1).padStart(3)}/${unique.length} ${r.cached ? 'cached' : 'new   '} ${l.s}: ${l.t.slice(0, 50)}`)
}
await writeFile(path.join(outDir, 'manifest.json'), JSON.stringify(manifest, null, 1))
console.log(`\n${unique.length} lines (${fresh} new) -> assets/voices/manifest.json`)
