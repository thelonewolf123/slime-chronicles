import ch1 from './chapters/ch1-rebirth.js'
import ch2 from './chapters/ch2-timberhold.js'
import ch3 from './chapters/ch3-hollowhaven.js'
import ch4 from './chapters/ch4-ash.js'
import ch5 from './chapters/ch5-crown.js'

export { SKILLS } from './skills.js'
export { ENEMIES } from './enemies.js'
export { NPCS } from './npcs.js'
export { COLLECTIBLES } from './collectibles.js'
export { FORMS, FORM_ORDER, FORM_RULES } from './forms.js'
export { BUILDINGS, BUILDING_ORDER, KINGDOM, RESOURCES } from './buildings.js'

// ---------------------------------------------------------------------------
// The story: chapters in play order. To add a chapter, write
// chapters/chN-name.js and append it here. Quests run back to back across
// chapters; a chapter-complete screen shows between them.
//
// Quest fields:
//   id, title, objective       unique id (NPC `appears` refer to it) and HUD text
//   type, target, count        reach  -> place key, within `radius`
//                              devour -> COLLECTIBLES key
//                              kill   -> ENEMIES key
//                              talk   -> NPCS key
//                              build  -> BUILDINGS key (done as soon as it stands)
//   spawns   [{ type, count, at }]  enemies alive while the quest is active
//   reward   SKILLS key unlocked on completion
//   bonus    { maxHp, maxMana } stat increase on completion
//   form     FORMS key unlocked on completion (a devoured guardian's shape)
//   grant    { timber, stone, glimmer } added to Hollowhaven on completion
//   intro / outro  dialogue lines { speaker, text } (speakers need a CAST voice)
// ---------------------------------------------------------------------------

export const CHAPTERS = [ch1, ch2, ch3, ch4, ch5]

/** Every quest in play order, each tagged with its chapter. */
export const QUESTS = CHAPTERS.flatMap((chapter) => chapter.quests.map((q) => ({ ...q, chapter })))

const INDEX = new Map(QUESTS.map((q, i) => [q.id, i]))
if (INDEX.size !== QUESTS.length) throw new Error('Duplicate quest id in story/chapters')

/** Global index of a quest id (throws on typos so data errors show up early). */
export function questIndexOf(id) {
  const i = INDEX.get(id)
  if (i === undefined) throw new Error(`Unknown quest id "${id}"`)
  return i
}

/** Chapter the player is in at a given quest index (last chapter after the end). */
export function chapterAt(index) {
  return QUESTS[Math.min(index, QUESTS.length - 1)].chapter
}
