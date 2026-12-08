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
import { CAST } from '../src/story/cast.js'
import { CHAPTERS, NPCS } from '../src/story/index.js'

const run = promisify(execFile)
const root = path.dirname(path.dirname(fileURLToPath(import.meta.url)))
const outDir = path.join(root, 'public', 'voices')
const cacheDir = path.join(root, '.voice-cache')

// Every line in every chapter, plus each NPC's idle lines (default and per story step).
const lines = []
for (const chapter of CHAPTERS) {
  for (const q of chapter.quests) for (const part of [q.intro, q.outro]) for (const l of part || []) lines.push(l)
}
for (const npc of Object.values(NPCS)) {
  if (npc.line) lines.push(npc.line)
  for (const step of npc.appears || []) if (step.line) lines.push(step.line)
}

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
