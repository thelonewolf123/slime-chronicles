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

const lines = []
for (const ch of story.chapters) for (const q of ch.quests) for (const l of [...(q.intro || []), ...(q.outro || [])]) lines.push(l)
for (const n of Object.values(story.npcs)) { lines.push(n.line); for (const a of n.appears) if (a.line) lines.push(a.line) }
const unique = [...new Map(lines.map((l) => [`${l.s}|${l.t}`, l])).values()]

await rm(outDir, { recursive: true, force: true })
await mkdir(outDir, { recursive: true })
const manifest = {}
let fresh = 0
for (const [i, l] of unique.entries()) {
  const cast = CAST[l.s]
  if (!cast) throw new Error(`No voice for speaker "${l.s}"`)
  const r = await speak(l.t.replace(/[[\]]/g, ''), { voice: cast.voice, instructions: cast.instructions }, cacheDir)
  const name = path.basename(r.file).replace(/\.\w+$/, '.mp3')
  await run('ffmpeg', ['-v', 'error', '-y', '-i', r.file, '-ac', '1', '-b:a', '56k', path.join(outDir, name)])
  manifest[`${l.s}|${l.t}`] = name
  if (!r.cached) fresh++
  console.log(`${String(i + 1).padStart(3)}/${unique.length} ${r.cached ? 'cached' : 'new   '} ${l.s}: ${l.t.slice(0, 50)}`)
}
await writeFile(path.join(outDir, 'manifest.json'), JSON.stringify(manifest, null, 1))
console.log(`\n${unique.length} lines (${fresh} new) -> assets/voices/manifest.json`)
