// Validate story.mjs and write godot/data/story/story.json.
import { mkdirSync, writeFileSync, readFileSync, existsSync } from 'node:fs'
import * as S from './story.mjs'

const meta = JSON.parse(readFileSync(new URL('../data/world/meta.json', import.meta.url)))
const items = JSON.parse(readFileSync(new URL('../data/defs/items.json', import.meta.url)))
const errs = []
const need = (ok, msg) => { if (!ok) errs.push(msg) }
const places = meta.places
const qids = new Set()
const allLines = []
const lines = (arr, where) => (arr || []).forEach((l, i) => {
  need(l.s && l.t, `${where}[${i}] needs s and t`)
  need(S.SPEAKERS[l.s], `${where}[${i}] unknown speaker ${l.s}`)
  allLines.push(l)
})
for (const ch of S.CHAPTERS) for (const q of ch.quests) {
  const w = q.id
  need(!qids.has(q.id), `duplicate quest ${q.id}`); qids.add(q.id)
  need(q.title && q.objective && q.type, `${w}: title/objective/type`)
  if (q.type === 'talk') need(S.NPCS[q.target], `${w}: npc ${q.target}`)
  if (q.type === 'kill') need(S.ENEMIES[q.target], `${w}: enemy ${q.target}`)
  if (q.type === 'devour') need(S.COLLECTIBLES[q.target], `${w}: collectible ${q.target}`)
  if (q.type === 'build') need(S.BUILDINGS[q.target], `${w}: building ${q.target}`)
  if (q.at) need(places[q.at], `${w}: place ${q.at}`)
  for (const sp of q.spawns || []) { need(S.ENEMIES[sp.enemy], `${w}: spawn ${sp.enemy}`); need(places[sp.at], `${w}: spawn place ${sp.at}`) }
  for (const p of q.pickups || []) need(S.COLLECTIBLES[p.kind], `${w}: pickup ${p.kind}`)
  for (const k of q.reward?.skills || []) need(S.SKILLS[k], `${w}: skill ${k}`)
  if (q.reward?.form) need(S.FORMS[q.reward.form], `${w}: form ${q.reward.form}`)
  if (q.reward?.items) for (const k of Object.keys(q.reward.items)) need(items[k], `${w}: reward item ${k}`)
  lines(q.intro, `${w}.intro`); lines(q.outro, `${w}.outro`)
}
for (const [id, n] of Object.entries(S.NPCS)) {
  lines([n.line], `npc ${id}`)
  for (const a of n.appears) { need(qids.has(a.from), `npc ${id}: from ${a.from}`); need(places[a.at], `npc ${id}: place ${a.at}`); if (a.line) lines([a.line], `npc ${id}`)
    for (const r of a.routine || []) need(places[r[1]], `npc ${id}: routine place ${r[1]}`) }
}
for (const [k, c] of Object.entries(S.COLLECTIBLES)) for (const o of c.organs || []) need(S.ORGANS[o], `collectible ${k}: organ ${o}`)
for (const [k, o] of Object.entries(S.ORGANS)) { if (o.skill) need(S.SKILLS[o.skill], `organ ${k}: skill ${o.skill}`); if (o.form) need(S.FORMS[o.form], `organ ${k}: form ${o.form}`) }
need(places[S.START.place], `start place ${S.START.place}`)
for (const key of ['ribs', 'vertebrae']) for (const b of S.SETPIECES[key] || []) need(places[b[0]], `setpiece ${key}: place ${b[0]}`)
if (S.SETPIECES.dam) need(places[S.SETPIECES.dam.place], `setpiece dam: place ${S.SETPIECES.dam.place}`)
for (const [k, e] of Object.entries(S.ENEMIES)) { if (e.drops) need(S.COLLECTIBLES[e.drops], `enemy ${k}: drops ${e.drops}`); if (e.adds) need(S.ENEMIES[e.adds], `enemy ${k}: adds`) }
for (const [id, v] of Object.entries(S.VILLAGES)) { need(places[v.place], `village ${id}: place ${v.place}`); for (const b of v.buildings) need(existsSync(new URL('../' + b[0].replace('res://', ''), import.meta.url)), `village ${id}: model ${b[0]}`) }
for (const r of S.ROAMERS) { need(S.ENEMIES[r.enemy], `roamer ${r.enemy}`); need(places[r.at], `roamer place ${r.at}`) }
if (errs.length) { console.error(errs.join('\n')); process.exit(1) }

const out = { title: S.TITLE, start: S.START, organs: S.ORGANS, setpieces: S.SETPIECES, speakers: S.SPEAKERS, skills: S.SKILLS, forms: S.FORMS, form_rules: S.FORM_RULES, enemies: S.ENEMIES,
  collectibles: S.COLLECTIBLES, kill_resources: S.KILL_RESOURCES, resource_nodes: S.RESOURCE_NODES, roamers: S.ROAMERS,
  resources: S.RESOURCES, kingdom: S.KINGDOM, villages: S.VILLAGES, buildings: S.BUILDINGS, npcs: S.NPCS, chapters: S.CHAPTERS }
mkdirSync(new URL('../data/story/', import.meta.url), { recursive: true })
writeFileSync(new URL('../data/story/story.json', import.meta.url), JSON.stringify(out))
const q = S.CHAPTERS.reduce((n, c) => n + c.quests.length, 0)
console.log(`story OK: ${S.CHAPTERS.length} chapters, ${q} quests, ${allLines.length} lines, ${Object.keys(S.NPCS).length} npcs, ${Object.keys(S.ENEMIES).length} enemies`)
