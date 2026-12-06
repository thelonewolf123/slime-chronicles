// Generates voice acting for every dialogue line with the livehint.ai/social
// text-to-speech helper (OpenRouter, cached by content so reruns are free).
//
//   node --env-file=../livehint.ai/social/.env scripts/gen-voices.mjs
//
// Writes public/voices/<hash>.mp3|wav and public/voices/manifest.json, which
// maps "speaker|text" to the audio file the HUD plays for that line.
import { execFile } from 'node:child_process'
import { mkdir, rm, writeFile } from 'node:fs/promises'
import { promisify } from 'node:util'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

import { speak } from '../../livehint.ai/social/src/tts.js'
import { CHAPTER } from '../src/storyData.js'

const run = promisify(execFile)
const root = path.dirname(path.dirname(fileURLToPath(import.meta.url)))
const outDir = path.join(root, 'public', 'voices')
const cacheDir = path.join(root, '.voice-cache')

// One voice and delivery per character (Gemini TTS voice names).
const CAST = {
  '???': {
    voice: 'Iapetus',
    instructions: 'A storybook narrator: calm, warm and slightly wry, low and intimate, like the opening line of an anime episode. Unhurried, with a small dramatic pause before the punchline.',
  },
  Echo: {
    voice: 'Kore',
    instructions: 'An inner guidance system inside a fantasy hero\'s mind: composed, precise, softly synthetic and emotionless but gentle. Even pacing, crisp consonants, a faint hint of dry humour.',
  },
  Haru: {
    voice: 'Puck',
    instructions: 'A young Japanese office worker reborn as a slime: expressive anime protagonist energy, flustered and incredulous, quick reactions, comedic exasperation, then sincere when it matters.',
  },
  Lyra: {
    voice: 'Leda',
    instructions: 'A spirited young fox-girl ranger: bright, confident and playful, quick and teasing, warm underneath. Anime heroine energy.',
  },
  Bram: {
    voice: 'Charon',
    instructions: 'An old village elder and wizard: deep, slow, gravelly and kind, with the weight of many years. Speaks with gentle authority and a touch of mystery.',
  },
  'Elder Bram': null, // same as Bram
  Warden: {
    voice: 'Algenib',
    instructions: 'An ancient stone guardian awakening: enormous, booming, slow and menacing, every word heavy like grinding rock. Low and resonant.',
  },
}
CAST['Elder Bram'] = CAST.Bram

// Every line in the chapter, plus the NPC idle lines from Story.jsx.
const lines = []
for (const q of CHAPTER.quests) {
  for (const part of [q.intro, q.outro]) for (const l of part || []) lines.push(l)
}
lines.push({ speaker: 'Lyra', text: 'Emberfall is just east of here!' })
lines.push({ speaker: 'Elder Bram', text: 'The winds of Skyreach must return...' })

const unique = [...new Map(lines.map((l) => [`${l.speaker}|${l.text}`, l])).values()]
await rm(outDir, { recursive: true, force: true })
await mkdir(outDir, { recursive: true })

const manifest = {}
let fresh = 0
for (const [i, l] of unique.entries()) {
  const cast = CAST[l.speaker]
  if (!cast) throw new Error(`No voice cast for speaker "${l.speaker}"`)
  // [Devour] style tags read better without the brackets.
  const spoken = l.text.replace(/[[\]]/g, '')
  const r = await speak(spoken, { voice: cast.voice, instructions: cast.instructions }, cacheDir)
  // Ship compact mono MP3s (the API may return WAV/PCM).
  const name = path.basename(r.file).replace(/\.\w+$/, '.mp3')
  await run('ffmpeg', ['-v', 'error', '-y', '-i', r.file, '-ac', '1', '-b:a', '64k', path.join(outDir, name)])
  manifest[`${l.speaker}|${l.text}`] = `/voices/${name}`
  if (!r.cached) fresh++
  console.log(`${String(i + 1).padStart(2)}/${unique.length} ${r.cached ? 'cached' : 'new   '} ${r.duration.toFixed(1)}s ${l.speaker}: ${l.text.slice(0, 60)}`)
}

await writeFile(path.join(outDir, 'manifest.json'), `${JSON.stringify(manifest, null, 1)}\n`)
console.log(`\n${unique.length} lines (${fresh} newly spoken) -> public/voices/manifest.json`)
