// ---------------------------------------------------------------------------
// GOD'S HEIR — story, cast and content data. Adapted from STORY.md (repo root):
// the Prologue and Act I up to the first great battle, Stoneback at the dam.
// Build: node godot/story-src/build.mjs  ->  godot/data/story/story.json
//
// Line:   { s: speaker, t: text, choices?: [{ text, id }], if?: flag, unless?: flag,
//           bg?: 'flood' | 'black' }   bg darkens the screen behind the line
//         (the Prologue's flood and the dark before waking).
//         `if` / `unless` show a line only when a flag (e.g. 'choice_spare') is set / unset.
// Quest:  id, title, objective, type, target, count, at (place key), radius,
//         intro (lines when the quest starts), outro (lines when it completes),
//         spawns [{ enemy, at, offset, count, spread, boss }],
//         pickups [{ kind, spots: [[x,z]...] }], pickups_if_missing (only spawn
//         the pickups when none of that kind is lying in the world already),
//         hour (set the clock when the quest starts), wake_after_intro (spawned
//         enemies stay dormant through the intro),
//         reward { skills: [], form, resources: {}, items: {}, flag, hp_max, mana_max },
//         skip_if (flag: quest is skipped when set), card (chapter title card on start)
// Types:  talk (target npc) · reach (at + radius) · devour (target kind, count)
//         kill (target enemy kind, count) · build (target design) · choice
// Organs: absorbing a creature's remains grows the organs listed on the
//         collectible (ORGANS below); an organ can grant a skill or a form.
// ---------------------------------------------------------------------------

const C = 'res://assets/models/characters/'
const CIT = 'res://assets/models/citizens/'

export const TITLE = "God's Heir"

export const SPEAKERS = {
  Narrator: '#d8d8e0', Ethan: '#9fe3d0', 'Ethan (thought)': '#7fb8aa', 'Unknown Voice': '#c9a8ff',
  'Rescue Worker': '#ffb38a', Refugee: '#d9c7a8', 'Another Refugee': '#c7b48f',
  Mira: '#ffc98a', Ben: '#ffe08a', Elsie: '#c8e6a0', 'Old Tom': '#e3d2ff', Clara: '#9fd8ff', Nina: '#ffb0c8',
  Stoneback: '#c9ccd2',
}

// --- skills -------------------------------------------------------------------
// action: which button. kind 'lash' is a short-range whip (no projectile).
export const SKILLS = {
  tendril_lash: { name: 'Jelly Lash', action: 'attack', kind: 'lash', mana: 0, cooldown: 0.42, damage: 16, range: 4.4, arc: 75, element: 'physical', desc: 'Lash out a whip of jelly at whatever is in front of you.' },
  scurry: { name: 'Scurry', action: 'dash', mana: 8, cooldown: 0.9, damage: 0, element: 'physical', desc: 'A scavenger’s sprint. Dart out of the way.' },
  thorn_burst: { name: 'Thorn Burst', action: 'skill', mana: 16, cooldown: 4, damage: 38, element: 'thorn', radius: 5, desc: 'Thorns burst from your hide in a ring.' },
  stone_surge: { name: 'Stone Surge', action: 'burst', mana: 35, cooldown: 10, damage: 85, element: 'earth', radius: 8, desc: 'Stone rises from the ground at your call.' },
  // Legacy: not granted by the story (kept for the combat regression tests).
  water_bolt: { name: 'Lifeblood Spit', action: 'attack', mana: 6, cooldown: 0.35, damage: 18, element: 'water', desc: 'A pressurised orb of lifeblood.' },
}

// --- organs (grown by absorbing remains) ----------------------------------------
export const ORGANS = {
  voice: { name: 'Clicking Throat', desc: 'A scavenger’s voice box, rebuilt. You can speak.' },
  scurry_legs: { name: 'Scurrier Legs', skill: 'scurry', desc: 'Quick, wiry legs folded under your body. Dash with them.' },
  thorn_hide: { name: 'Thorn Hide', skill: 'thorn_burst', desc: 'Your skin remembers the hounds’ thorns and can throw them.' },
  stone_marrow: { name: 'Stone Marrow', skill: 'stone_surge', form: 'stoneback', desc: 'Stoneback’s strength. Command the ground; wear its shape.' },
}

// --- forms ----------------------------------------------------------------------
// 'slime' is the id of Ethan's own body (kept for save compatibility).
export const FORMS = {
  slime: { name: 'Little One', model: null, speed: 7.5, jump: 10.5, hp_mult: 1, damage_taken: 1, attack: null, desc: 'Your own body. The only shape that can talk, absorb and build.' },
  stoneback: { name: 'Stoneback', model: C + 'stoneback.glb', height: 2.8, speed: 4.8, jump: 0, damage_taken: 0.45,
    attack: { name: 'Stone Maul', kind: 'melee', range: 4.5, arc: 70, damage: 45, cooldown: 0.9 }, skill: { name: 'Quake', kind: 'nova', radius: 9, damage: 90, cooldown: 8 },
    desc: 'A walking mountain. Slow, heavy, nearly unbreakable. Cannot jump.' },
}
export const FORM_RULES = { switch_time: 0.6, cooldown: 3, essence_max: 100, essence_drain: 4, essence_regen: 8, overheat: 20 }

// --- enemies -------------------------------------------------------------------
// archetype: pack (flanks, howls for help) · charger (telegraphed rush) · brute (slow, slam AoE)
//            caster (keeps distance, fires bolts) · thief (goes for the camp stores, flees
//            with what it grabs) · boss (phases at 66% / 33%)
// script: optional subclass of Enemy (Stoneback's armour and ground control).
const SCAV_TINT = { Main: '=#5e5040', Main_Light: '=#a8957a' }
export const ENEMIES = {
  scavenger: { name: 'Scavenger', model: C + 'thornwolf.glb', height: 0.8, tint: SCAV_TINT, archetype: 'pack', hp: 34, damage: 6, speed: 6.4, drops: 'scavenger_remains' },
  raider: { name: 'Scavenger', model: C + 'thornwolf.glb', height: 0.8, tint: SCAV_TINT, archetype: 'thief', hp: 30, damage: 5, speed: 7.0, drops: 'scavenger_remains' },
  thornhound: { name: 'Thornhound', model: C + 'thornwolf.glb', height: 1.4, tint: { Main: '=#46552f', Main_Light: '=#a3915e' }, archetype: 'pack', hp: 58, damage: 9, speed: 6.9, resist: 'thorn', drops: 'thornhound_remains' },
  // boss
  stoneback: { name: 'Stoneback, the Dam-King', model: C + 'stoneback.glb', height: 4.6,
    archetype: 'boss', base: 'brute', hp: 1000, damage: 24, speed: 3.4, resist: 'earth', drops: '', boss: true, script: 'res://scripts/enemy/stoneback.gd' },
}

// --- absorbables ------------------------------------------------------------------
// organs: grown the first time one is absorbed. resources: physical items
// (legacy keys wood/stone/food/essence, or item ids such as firewood) dropped
// where it was absorbed, for the camp to haul.
export const COLLECTIBLES = {
  scavenger_remains: { name: 'Scavenger Remains', look: 'core', color: '#d9a27a', heal: 8, mana: 6, organs: ['voice', 'scurry_legs'] },
  thornhound_remains: { name: 'Thornhound Remains', look: 'core', color: '#a7c46a', heal: 12, mana: 8, organs: ['thorn_hide'] },
  stoneback_core: { name: "Stoneback's Heart-Stone", look: 'ore', color: '#c9ccd2', mana: 60, organs: ['stone_marrow'] },
  lifeblood_seep: { name: 'Lifeblood Seep', look: 'moss', color: '#ff7a8a', mana: 14 },
  wet_silt: { name: 'Damp Silt', look: 'moss', color: '#7fb6c9', mana: 10 },
  deadwood: { name: 'Deadwood', look: 'log', color: '#8a6a4a', resources: { firewood: 4 } },
  stone_chunk: { name: 'Loose Stone', look: 'ore', color: '#a9a49c', resources: { stone: 3 } },
  wild_berries: { name: 'Wild Berries', look: 'herb', color: '#d6406a', heal: 8, resources: { berries: 4 } },
}
export const KILL_RESOURCES = { thornhound: { food: 2 } }
// Respawning resource pickups scattered through the world (count per biome).
// Wild finds live in the sim (ForageSystem): regrow_days 0 = never comes back.
export const RESOURCE_NODES = { deadwood: { biome: ['forest', 'grass', 'soil'], count: 90, regrow_days: 3 }, stone_chunk: { biome: ['grass', 'rock', 'soil'], count: 70, regrow_days: 0 }, wild_berries: { biome: ['grass', 'forest'], count: 60, regrow_days: 4 } }
// Roaming creatures (respawn when far away). `from`: they appear once that quest starts.
export const ROAMERS = [
  { enemy: 'scavenger', at: 'riverbed', offset: [6, 40], count: 2, from: 'c1_refugees' },
  { enemy: 'scavenger', at: 'waterTrace', offset: [0, 26], count: 3, from: 'c2_camp' },
  { enemy: 'thornhound', at: 'crossing', offset: [-10, 50], count: 2, from: 'c2_camp' },
  { enemy: 'thornhound', at: 'meadow', offset: [0, 0], count: 2, from: 'c2_camp' },
  { enemy: 'scavenger', at: 'dam', offset: [0, 40], count: 2, from: 'c3_trace' },
]

// --- the settlement ------------------------------------------------------------------
// Where a new game begins (the bottom of the sinkhole) and at what hour.
export const START = { place: 'sinkhole', offset: [-3, 0], hour: 7.2 }
export const RESOURCES = { wood: 'Timber', stone: 'Stone', food: 'Food', essence: 'Lifeblood' }
// No hand-built villages in Act I: the valley is empty until the refugees come.
export const VILLAGES = {}
// founded_after: the refugees (and the colony sim) settle once this quest is done.
export const KINGDOM = { name: 'The Camp', place: 'spawn', founded_after: 'c1_thorns' }
// Build-quest targets (the designs themselves live in defs-src/designs.mjs).
export const BUILDINGS = {
  hearth: { name: 'Hearth', desc: 'The first fire in the valley in years.' },
  longhouse: { name: 'Great Hall', desc: 'Uneven walls, a leaky roof. Theirs.' },
  storage_shed: { name: 'Storehouse', desc: 'Somewhere the scavengers cannot reach the food.' },
}

// --- set pieces (built in code by scripts/world/setpieces.gd) ----------------------
// bones: the First God's remains breaking the surface. [place, dx, dz, yaw°, scale]
// dam: Stoneback's dam across the gorge, with its reservoir behind it.
export const SETPIECES = {
  ribs: [['sinkhole', 0, 0, 20, 1.0], ['dam', -34, 6, 70, 1.6], ['crossing', 26, -18, 140, 1.3]],
  vertebrae: [['riverbed', 16, -20, 95, 1.2], ['crossing', -24, 8, 80, 1.4], ['dam', 28, 8, 110, 1.5]],
  dam: { place: 'dam', dz: -20, width: 26, height: 8.5, thickness: 5, water: 15.6, reservoir: [[40, -262], [70, -192]] },
}

// --- cast ------------------------------------------------------------------------
// appears: [{ from: questId, at: place, offset: [dx,dz], line?, routine? }]
// routine: [[hour, place, dx, dz, activity], ...] activity: wander|work|stand|sit|sleep|patrol
const camp = (dx, dz, work = [dx, dz]) => [[6, 'spawn', dx, dz, 'wander'], [8, 'spawn', work[0], work[1], 'work'], [19, 'spawn', 2, 4, 'sit'], [23, 'spawn', dx, dz, 'sleep']]
export const NPCS = {
  mira: { name: 'Mira', model: CIT + 'citizen_human.glb', height: 1.72, color: '#ffc98a', greet: 'Talk',
    tint: { Hair: '=#2a1a12', Tunic: '=#5a6b8a', Trousers: '=#3a3a44' },
    line: { s: 'Mira', t: 'Walls, stores, guards. In that order, if you want my opinion. You always get it.' },
    appears: [
      { from: 'c1_refugees', at: 'crossing', offset: [-4, 6] },
      { from: 'c2_camp', at: 'spawn', offset: [4, 6], routine: camp(4, 6, [-8, 10]) },
    ] },
  ben: { name: 'Ben', model: CIT + 'citizen_human.glb', height: 1.9, color: '#ffe08a', greet: 'Talk',
    tint: { Hair: '=#8a5a2a', Tunic: '=#7a4a2a', Trousers: '=#4a3a2a' },
    line: { s: 'Ben', t: 'I carried the big log. Make sure the story says I carried the big log.' },
    appears: [
      { from: 'c1_refugees', at: 'crossing', offset: [3, 7] },
      { from: 'c2_camp', at: 'spawn', offset: [-6, 4], routine: camp(-6, 4, [10, -8]) },
    ] },
  elsie: { name: 'Elsie', model: CIT + 'citizen_human.glb', height: 1.66, color: '#c8e6a0', greet: 'Talk',
    tint: { Hair: '=#c9a060', Tunic: '=#6b8a4a', Trousers: '=#4a5a36' },
    line: { s: 'Elsie', t: 'Seeds want three things. Sun, soil and water. We have two.' },
    appears: [
      { from: 'c1_refugees', at: 'crossing', offset: [7, 3] },
      { from: 'c2_camp', at: 'terraces', offset: [0, 0], routine: [[6, 'terraces', 0, 0, 'work'], [18, 'spawn', -3, 6, 'sit'], [22, 'spawn', -10, 8, 'sleep']] },
    ] },
  tom: { name: 'Old Tom', model: CIT + 'citizen_human.glb', height: 1.7, color: '#e3d2ff', greet: 'Talk',
    tint: { Hair: '=#d8d4cc', Tunic: '=#5a4a3a', Trousers: '=#3a3028' },
    line: { s: 'Old Tom', t: 'Cut with the grain, lad. Everything goes easier with the grain. Even people.' },
    appears: [
      { from: 'c1_refugees', at: 'crossing', offset: [-8, 2] },
      { from: 'c2_camp', at: 'spawn', offset: [-12, -6], routine: camp(-12, -6, [14, 10]) },
    ] },
  clara: { name: 'Clara', model: CIT + 'citizen_human.glb', height: 1.68, color: '#9fd8ff', greet: 'Talk',
    tint: { Hair: '=#1a1a1a', Tunic: '=#3a6a7a', Trousers: '=#2a3a44' },
    line: { s: 'Clara', t: 'A wall is just a promise made of stone. Make it level and it keeps the promise.' },
    appears: [
      { from: 'c1_refugees', at: 'crossing', offset: [0, 10] },
      { from: 'c2_camp', at: 'spawn', offset: [10, 2], routine: camp(10, 2, [-14, 12]) },
    ] },
  nina: { name: 'Nina', model: CIT + 'citizen_human.glb', height: 1.3, color: '#ffb0c8', greet: 'Talk',
    tint: { Hair: '=#6a3a1a', Tunic: '=#a05a6a', Trousers: '=#5a3a44' },
    line: { s: 'Nina', t: 'You saved me from the thorn dogs. I am going to keep watch for you now. Forever.' },
    appears: [
      { from: 'c1_refugees', at: 'crossing', offset: [2, -3] },
      { from: 'c2_camp', at: 'spawn', offset: [6, 10], routine: [[7, 'spawn', 6, 10, 'wander'], [12, 'spawn', 14, -14, 'wander'], [20, 'spawn', 3, 5, 'sit'], [22, 'spawn', 8, 12, 'sleep']] },
    ] },
}

// --- chapters ------------------------------------------------------------------------
const N = (t, bg) => (bg ? { s: 'Narrator', t, bg } : { s: 'Narrator', t })
const E = (t) => ({ s: 'Ethan', t })
const T = (t, bg) => (bg ? { s: 'Ethan (thought)', t, bg } : { s: 'Ethan (thought)', t })
const V = (t, bg) => (bg ? { s: 'Unknown Voice', t, bg } : { s: 'Unknown Voice', t })
const M = (t) => ({ s: 'Mira', t })
const B = (t) => ({ s: 'Ben', t })
const O = (t) => ({ s: 'Old Tom', t })
const S = (t) => ({ s: 'Stoneback', t })
const F = (s, t) => ({ s, t, bg: 'flood' })
// Pickup rings for gathering quests.
const ring = (cx, cz, n, r, a0 = 0.4) => Array.from({ length: n }, (_, i) => [Math.round(cx + Math.cos((i / n) * 6.283 + a0) * r), Math.round(cz + Math.sin((i / n) * 6.283 + a0) * r)])

export const CHAPTERS = [
  {
    id: 'p', title: 'The Last Drop', subtitle: 'Prologue',
    quests: [
      { id: 'p_flood', title: 'The Flood', type: 'reach', at: 'sinkhole', radius: 999, card: true,
        objective: 'Remember',
        intro: [
          N('The rain had not stopped for three days.', 'flood'),
          N('A small town stood between two rivers. The water had swallowed its roads, broken its bridges and flooded hundreds of homes.', 'flood'),
          N('Among the rescue teams was a civil engineer named Ethan. He had spent years designing drainage systems, flood barriers and water channels. He understood how water moved.', 'flood'),
          N('But nature did not care about his calculations.', 'flood'),
          F('Rescue Worker', 'Ethan! The eastern barrier is giving way! We need to get out!'),
          F('Ethan', "There's still a family in that house. Give me five minutes!"),
          F('Rescue Worker', "There's no five minutes! Look at the water!"),
          F('Ethan', 'Then help me get them out!'),
          N('The rescue team brought the family to safety. But the riverbank collapsed before Ethan could return. The water swallowed everything.', 'flood'),
          T('There had to be a better way to stop it.', 'flood'),
          N('Darkness followed.', 'black'),
          N('There was no heaven. No afterlife. No familiar voice welcoming him. Only darkness.', 'black'),
          N('Then came a heartbeat. Slow. Distant. Almost forgotten.', 'black'),
          N('Ethan opened his eyes. Except he no longer had eyes.'),
          N('He was a tiny, translucent creature, barely larger than a fist. Above him, enormous pale formations curved into the dark.'),
          N('They were not stone. They were bones.'),
          T('What... happened to me?'),
          V('Wake... little one.'),
          T("Who's there?"),
          N('No answer. Only the distant heartbeat.'),
        ],
        outro: [] },
      { id: 'p_crawl', title: 'Something Wakes Up', type: 'reach', at: 'sinkholeMouth', radius: 4,
        objective: 'Move your new body (lean the way you want to go)',
        intro: [
          N('He tried to move. Something soft dragged across the ground. It obeyed him, more or less.'),
          N('A strange liquid flowed through the earth beneath him. It pulsed whenever he moved.'),
        ],
        outro: [
          N('Far above, the world continued to die.'),
          N('And beneath its forgotten bones, something had begun to grow again.'),
        ] },
    ],
  },
  {
    id: 'c1', title: 'The Little One', subtitle: 'Chapter 1',
    quests: [
      { id: 'c1_emerge', title: 'The Sinkhole', type: 'reach', at: 'riverbed', radius: 16, card: true,
        objective: 'Climb out of the sinkhole and follow the dry riverbed',
        intro: [
          N('There was a way out: a slope of loose earth, and grey light above it.'),
          T('A sinkhole. Under a riverbed... a dry one.'),
        ],
        outro: [
          N('The land was dry. Trees stood without leaves. The river had become a long scar through the valley.'),
          N('His new body was weak, but it could sense something. Life. Small creatures moved nearby, carrying the same strange liquid he had felt underground.'),
          T('Lifeblood. I can smell it in them.'),
        ] },
      { id: 'c1_scavenger', title: 'Too Many Teeth', type: 'kill', target: 'scavenger', count: 1, at: 'riverbed',
        objective: 'Defend yourself (attack: Jelly Lash)',
        spawns: [{ enemy: 'scavenger', at: 'riverbed', offset: [4, 10], count: 1 }],
        intro: [
          N('A small scavenger approached. It looked like a rat with too many teeth and a throat that constantly clicked.'),
          N('It attacked.'),
          T('I can stretch. I can lash out. Okay. Okay!'),
        ],
        outro: [] },
      { id: 'c1_absorb', title: 'A New Organ', type: 'devour', target: 'scavenger_remains', count: 1,
        objective: 'Absorb the scavenger’s remains (hold interact)',
        pickups: [{ kind: 'scavenger_remains', spots: [[73, 72]] }], pickups_if_missing: true,
        intro: [N('After the creature fell, something inside him pulled at its remains.')],
        outro: [
          N('Its body dissolved into strands of light and entered his own.'),
          N('He felt something change. A new organ formed inside him. A voice.'),
          E('...Hello?'),
          N('He froze.'),
          E('Oh. I can talk.'),
          N('For the first time since waking, he laughed.'),
          N('There was more. Its legs were in him now too, wiry and quick. Press dash to scurry.'),
        ] },
      { id: 'c1_refugees', title: 'The Refugees', type: 'kill', target: 'thornhound', count: 4, at: 'crossing',
        objective: 'Someone is shouting downriver. Protect the refugees',
        spawns: [{ enemy: 'thornhound', at: 'crossing', offset: [0, -16], count: 4, spread: 7 }],
        intro: [
          N('A few hours later, Ethan heard shouting.'),
          N('A group of refugees was crossing the dry riverbed. Their wagon had broken, and several children were struggling to keep up.'),
          N('Behind them came a pack of enormous dogs covered in thorn-like growths.'),
          N('One of the children fell. Ethan moved between the child and the creatures.'),
          { s: 'Refugee', t: 'What is that thing?!' },
          { s: 'Another Refugee', t: 'Get away from it!' },
          N('The beasts charged.'),
        ],
        outro: [
          N('When the last beast fell, the refugees stared at him.'),
          M('Stay back!'),
          E("You're welcome."),
          B('Did... did that thing just speak?'),
          E("Yes. And I'd appreciate it if someone told me where I am."),
          M('What are you?'),
          E("That's a very good question."),
          M('Are you dangerous?'),
          E('I just saved your lives.'),
          B("That doesn't answer her question."),
          E('Fair enough.'),
          N('They had lost their homes in a border conflict. Their supplies were nearly gone, and the valley offered little shelter.'),
          N('Mira, their leader, decided they would stay for the night.'),
          M("We can't keep calling you 'that thing'."),
          B('Little One?'),
          M("That's ridiculous."),
          E("I've been called worse."),
          N('And so the refugees began calling him the Little One.'),
        ] },
      { id: 'c1_thorns', title: 'What the Thorns Remember', type: 'devour', target: 'thornhound_remains', count: 1,
        objective: 'Absorb a thornhound’s remains',
        pickups: [{ kind: 'thornhound_remains', spots: [[60, 116]] }], pickups_if_missing: true,
        intro: [
          T('The hounds left something behind. The pull again. It is like hunger, but it is not hunger.'),
          { s: 'Nina', t: 'Is it going to eat them? Mira, is it going to eat them?' },
          M('Nina. Come here.'),
        ],
        outro: [
          N('Thorns pricked up along his skin, then settled flat, waiting.'),
          T('Every creature I absorb, I keep something. Press skill and the thorns come out.'),
          T('I should be more worried about that than I am.'),
        ] },
    ],
  },
  {
    id: 'c2', title: 'A Place to Call Home', subtitle: 'Chapter 2',
    quests: [
      { id: 'c2_camp', title: 'The First Fire', type: 'reach', at: 'spawn', radius: 14, card: true,
        objective: 'Follow the refugees to their camp near the sinkhole',
        intro: [N('The refugees made camp near the sinkhole. They had little food, no proper shelter and no idea what waited beyond the valley.')],
        outro: [
          N('Ethan watched them struggle. He recognised the problem immediately.'),
          T('They need a permanent place to live. But first, they need a fire.'),
        ] },
      { id: 'c2_wood', title: 'Dry Branches', type: 'devour', target: 'deadwood', count: 3,
        objective: 'Gather deadwood around the camp (absorb it; the refugees haul it to the stores)',
        pickups: [{ kind: 'deadwood', spots: ring(0, 0, 5, 30) }],
        intro: [
          { s: 'Elsie', t: "There's deadwood all over this valley. Nothing here has had a leaf in years." },
          E("I'll bring it in. I can carry more than it looks like."),
        ],
        outro: [] },
      { id: 'c2_stone', title: 'A Ring of Stones', type: 'devour', target: 'stone_chunk', count: 3,
        objective: 'Gather loose stones for the hearth ring',
        pickups: [{ kind: 'stone_chunk', spots: ring(0, 0, 5, 34, 1.1) }],
        intro: [B('Stones for the ring. Big ones, Little One. I carry the logs, you carry the rocks.')],
        outro: [] },
      { id: 'c2_hearth', title: 'The Hearth', type: 'build', target: 'hearth',
        objective: 'Stake a hearth by the camp stores (stake key); the refugees build it',
        intro: [
          N('Ben carried the heavier logs. Mira organised the others. Elsie collected dry branches.'),
          M('Pick the spot. Close to the stores, away from the tents.'),
        ],
        outro: [
          N('Together, they built a small hearth. The first fire in the valley burned for the first time in years.'),
          B("Well, that's something."),
          M('Something isn\'t enough. We need walls before the rain comes.'),
          E("Then we'll build walls."),
          M('With what?'),
          E('Wood. Stone. A little planning.'),
          B('And a lot of work.'),
          E("That's usually how building things works."),
        ],
        reward: { items: { log: 6, plank: 40, stone: 10 } } },
      { id: 'c2_hall', title: 'The Great Hall', type: 'build', target: 'longhouse',
        objective: 'Stake the Great Hall; Old Tom, Clara and Ben will raise it',
        intro: [
          N('Over the next several days, the camp slowly changed. Trees were cut down. Stones were gathered. Logs were carried to a clearing.'),
          N('Old Tom knew how to cut timber. Clara understood basic construction. Ben was strong enough to move the largest logs.'),
          { s: 'Clara', t: 'Nine paces by six. Footings first, then the frame. If you stake it, we will build it.' },
        ],
        outro: [
          N('It was not beautiful. The walls were uneven, the roof leaked and the floor was little more than packed earth. But it was theirs.'),
          O("I've built better."),
          B("Then why didn't you build one?"),
          O('Because my back hurts.'),
          N('Everyone laughed. For the first time, the refugees felt they might survive.'),
        ] },
      { id: 'c2_raid', title: 'The Night Raid', type: 'kill', target: 'raider', count: 6, at: 'spawn', hour: 22.5,
        objective: 'Scavengers are raiding the camp stores. Drive them off',
        spawns: [{ enemy: 'raider', at: 'spawn', offset: [-20, 26], count: 6, spread: 10 }],
        intro: [
          N('Their peace did not last. Small scavengers began appearing around the stockpiles. They stole food, damaged tools and dragged away anything shiny.'),
          N('One night, they attacked in numbers.'),
          { s: 'Nina', t: "Wake up! They're taking the food!" },
          B('Get the children inside!'),
        ],
        outro: [
          N('The creatures scattered. More kept coming, until at last they did not.'),
          M('We cannot depend on you to protect everything.'),
          E('I know.'),
          M('Then we need walls. Guards. Somewhere to store our food.'),
          E('Agreed.'),
          M('You really think this place can become a proper settlement?'),
          E('I think it already has.'),
        ] },
      { id: 'c2_store', title: 'Somewhere to Store Our Food', type: 'build', target: 'storage_shed',
        objective: 'Stake a storehouse so the food is off the ground',
        intro: [M("A storehouse first. Walls take a season. Scavengers don't wait a season.")],
        outro: [
          N('A raised floor, plank walls and a door that latched. The scavengers came twice more that week and left with nothing.'),
          M('Guards next. Then walls. Then... we will see.'),
        ],
        reward: { flag: 'chapter2_done' } },
    ],
  },
  {
    id: 'c3', title: 'The River That Disappeared', subtitle: 'Chapter 3',
    quests: [
      { id: 'c3_fields', title: 'The Dying Fields', type: 'talk', target: 'elsie', card: true,
        objective: 'Elsie is worried about the terraces. Talk to her',
        intro: [N('Weeks passed. The settlement grew. But the valley had another problem. The fields were dying.')],
        outro: [
          N('Elsie had planted on the old terraces, but the soil was dry and the plants were turning yellow.'),
          { s: 'Elsie', t: "We're losing everything." },
          E('How long since the river dried up?'),
          O('About a hundred years. Maybe more.'),
          E("Rivers don't simply disappear."),
          B('Tell that to the river.'),
        ] },
      { id: 'c3_trace', title: 'Traces of Water', type: 'devour', target: 'wet_silt', count: 3,
        objective: 'Follow the old riverbed upstream and taste the silt for water',
        pickups: [{ kind: 'wet_silt', spots: [[57, -52], [48, -96], [52, -134]] }],
        intro: [
          T('Water does not vanish. It goes somewhere, or something stops it.'),
          T('The bed is sand on top. Underneath... the lifeblood in me can feel damp.'),
        ],
        outro: [
          N('He found traces of water beneath the stones. Something was blocking its path.'),
          N('Farther upstream, an enormous dam stood between the cliffs.'),
          N('And something lived there.'),
        ] },
      { id: 'c3_dam', title: 'The Dam', type: 'reach', at: 'dam', radius: 34,
        objective: 'Go upstream to the dam',
        intro: [], outro: [] },
      { id: 'c3_stoneback', title: 'The Dam-King', type: 'kill', target: 'stoneback', count: 1, at: 'dam', wake_after_intro: true,
        objective: 'Break through Stoneback’s armour (strike the glowing roots on its back)',
        spawns: [{ enemy: 'stoneback', at: 'dam', offset: [0, -8], count: 1 }],
        intro: [
          N('The creature was enormous. Its body resembled a walking mountain. Stone plates covered its back, and thick roots grew between its armour.'),
          N('It stood in front of the dam like a guardian, and watched Ethan approach.'),
          S('Another little thing comes to challenge me.'),
          E('You understand me?'),
          S('I understand the language of things that live.'),
          E('Then perhaps we can talk.'),
          S('Talk? You have come to take what is mine.'),
          E('The river belongs to everyone downstream.'),
          S('The river is dangerous. I stopped it.'),
          E('You dried an entire valley.'),
          S('Better a dry valley than a drowned one.'),
          T('It isn\'t simply evil. It built the dam to control the river. But its solution is killing the land.'),
          E('Let the water flow. We can build channels to control it.'),
          S('Little one, you speak as though the world listens to you.'),
          N('The creature attacked.'),
        ],
        outro: [
          N('The battle shook the valley. At last, Stoneback fell.'),
          N('But something unexpected happened. Ethan could feel the creature\'s memories. Its long existence. Its fear of the river. Its determination to protect the valley.'),
          N('He could absorb its power. Or he could let it live.'),
          S('Finish it, then.'),
          E('Why did you really build this dam?'),
          S('I watched the old settlements drown. I watched children disappear beneath the water.'),
          E('So you stopped the river.'),
          S('I thought I was saving them.'),
          E('You were. For a while.'),
          { s: 'Narrator', t: "The choice was Ethan's.", choices: [{ text: 'Absorb Stoneback. Take its strength.', id: 'absorb' }, { text: 'Spare Stoneback. Build the water system together.', id: 'spare' }] },
        ] },
      { id: 'c3_absorb', title: 'Strength Alone', type: 'devour', target: 'stoneback_core', count: 1, skip_if: 'choice_spare',
        objective: "Absorb Stoneback's heart-stone",
        pickups: [{ kind: 'stoneback_core', spots: [[55, -172]] }],
        intro: [S('Then take my strength. But remember... strength alone does not make a guardian.')],
        outro: [
          N('Stone and root unravelled into light. The weight of a mountain settled into him, and with it, a hundred years of watching the water.'),
          T('Stone Surge. Press burst. And its shape is mine now: press form cycle to wear it.'),
          N('Behind the dam, the water pressed against the sluice, waiting for someone to open it.'),
        ],
        reward: { flag: 'stoneback_absorbed', hp_max: 25 } },
      { id: 'c3_spare', title: 'An Ally at the Dam', type: 'reach', at: 'dam', radius: 999, skip_if: 'choice_absorb',
        objective: 'Make terms with Stoneback',
        intro: [
          S('You would trust me after all this?'),
          E("I'd rather have an ally than another dead monster."),
          N('Stoneback agreed to open the dam\'s sluice in exchange for protection from the scavengers.'),
          S('Then I will open the gate a hand\'s width. No more, until I see your channels hold.'),
          E("That's fair. That's actually how I'd do it."),
        ],
        outro: [], reward: { flag: 'stoneback_ally', hp_max: 25, mana_max: 20 } },
      { id: 'c3_end', title: 'The Return of Water', type: 'reach', at: 'dam', radius: 999,
        objective: 'To be continued',
        intro: [
          N('The river would return. But the water would not reach the fields evenly.'),
          T('Channels. Gates. A survey first. I know how to do this part.'),
          N('End of the first draft: Prologue to the battle at the dam. Act I continues in Chapter 4, The Return of Water.'),
        ],
        outro: [], reward: { flag: 'chapter3_done' } },
    ],
  },
]
