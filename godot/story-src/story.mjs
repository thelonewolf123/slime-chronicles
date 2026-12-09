// ---------------------------------------------------------------------------
// SLIME CHRONICLES — story, cast and content data (original work).
// Build: node godot/story-src/build.mjs  ->  godot/data/story/story.json
//
// Line:   { s: speaker, t: text, choices?: [{ text, id }], if?: flag, unless?: flag }
//         `if` / `unless` show a line only when a flag (e.g. 'choice_spare') is set / unset.
// Quest:  id, title, objective, type, target, count, at (place key), radius,
//         intro (lines when the quest starts), outro (lines when it completes),
//         spawns [{ enemy, at, offset, count, spread, boss }],
//         pickups [{ kind, spots: [[x,z]...] }],
//         reward { skills: [], form, resources: {}, flag, hp_max, mana_max },
//         skip_if (flag: quest is skipped when set), card (chapter title card on start)
// Types:  talk (target npc) · reach (at + radius) · devour (target kind, count)
//         kill (target enemy kind, count) · build (target building) · choice
//         (intro ends in a choice; completes when it is made)
// ---------------------------------------------------------------------------

const C = 'res://assets/models/characters/'

export const SPEAKERS = {
  Sage: '#9fe8ff', Haru: '#5fd0ff', Lyra: '#ffc98a', 'Elder Bram': '#e3d2ff', Marta: '#ffb38a',
  Nettle: '#c8e6a0', Pell: '#ffe08a', Gloamfang: '#b9b0ff', Vesper: '#ff9f6e', Ysolde: '#fff0b8',
  'The Hollow King': '#e8c46a', Narrator: '#d8d8e0', 'Stone Warden': '#c9ccd2', Rootmaw: '#d99a4e',
}

// --- skills -------------------------------------------------------------------
export const SKILLS = {
  water_bolt: { name: 'Aqua Bolt', action: 'attack', mana: 6, cooldown: 0.35, damage: 18, element: 'water', desc: 'A pressurised orb of water.' },
  flame_burst: { name: 'Foxfire Burst', action: 'skill', mana: 18, cooldown: 4, damage: 40, element: 'fire', radius: 5, desc: 'A ring of fire around you.' },
  gale_step: { name: 'Gale Step', action: 'dash', mana: 10, cooldown: 1.1, damage: 0, element: 'wind', desc: 'Dash on the wind. Hold jump mid-air to glide.' },
  earthshatter: { name: 'Earthshatter', action: 'burst', mana: 35, cooldown: 10, damage: 85, element: 'earth', radius: 8, desc: 'Stone spikes burst from the ground.' },
}

// --- forms (mimicry of devoured guardians) -------------------------------------
export const FORMS = {
  slime: { name: 'Slime', model: null, speed: 7.5, jump: 10.5, hp_mult: 1, damage_taken: 1, attack: null, desc: 'Your own body. Every skill. The only shape that can talk, devour and build.' },
  wolf: { name: 'Gloamfang', model: C + 'thornwolf.glb', height: 1.5, tint: { Main: '=#3b3450', Main_Light: '=#8d86a8' }, speed: 12, jump: 12, damage_taken: 1.25,
    attack: { name: 'Rend', kind: 'melee', range: 3, arc: 80, damage: 22, cooldown: 0.35 }, skill: { name: 'Shadow Pounce', kind: 'pounce', range: 16, damage: 70, cooldown: 5 },
    desc: 'Fast and fragile. Hunts; does not hold a line.' },
  warden: { name: 'Stone Warden', model: C + 'warden.glb', height: 3.0, tint: { 'Atlas.001': '=#9fa4a6' }, speed: 4.5, jump: 0, damage_taken: 0.45,
    attack: { name: 'Stone Fist', kind: 'melee', range: 4.5, arc: 70, damage: 45, cooldown: 0.9 }, skill: { name: 'Quake Slam', kind: 'nova', radius: 9, damage: 90, cooldown: 8 },
    desc: 'Slow, heavy, nearly unbreakable. Cannot jump.' },
  rootmaw: { name: 'Rootmaw', model: C + 'mossback.glb', height: 2.2, tint: { Dino_Main: '=#6b4a2e', Dino_Secondary: '=#c9a25a' }, speed: 8.5, jump: 8, damage_taken: 0.75,
    attack: { name: 'Gore', kind: 'melee', range: 3.4, arc: 60, damage: 30, cooldown: 0.6 }, skill: { name: 'Rampage', kind: 'charge', speed: 26, time: 0.7, damage: 60, cooldown: 6 },
    desc: 'A charging grove-beast. Fast in a straight line, clumsy everywhere else.' },
}
export const FORM_RULES = { switch_time: 0.6, cooldown: 3, essence_max: 100, essence_drain: 4, essence_regen: 8, overheat: 20 }

// --- enemies -------------------------------------------------------------------
// archetype: pack (flanks, howls for help) · charger (telegraphed rush) · brute (slow, slam AoE)
//            caster (keeps distance, fires bolts) · boss (phases at 66% / 33%: faster, adds)
export const ENEMIES = {
  wolf: { name: 'Fang Wolf', model: C + 'thornwolf.glb', height: 1.25, archetype: 'pack', hp: 55, damage: 8, speed: 6.8, weakness: 'fire', drops: 'beast_core' },
  frostfang: { name: 'Frostfang', model: C + 'thornwolf.glb', height: 1.4, tint: { Main: '=#cfe6f2', Main_Light: '=#ffffff' }, archetype: 'pack', hp: 80, damage: 14, speed: 7.2, weakness: 'fire', resist: 'water', drops: 'beast_core' },
  boar: { name: 'Bristleback', model: C + 'mossback.glb', height: 1.5, tint: { Dino_Main: '=#6d4c37', Dino_Secondary: '=#a8805a' }, archetype: 'charger', hp: 90, damage: 18, speed: 5, drops: 'beast_core' },
  shellback: { name: 'Shellback', model: C + 'mossback.glb', height: 1.8, tint: { Dino_Main: '=#5d6670', Dino_Secondary: '=#9aa3ad' }, archetype: 'brute', hp: 160, damage: 22, speed: 3.6, resist: 'water', weakness: 'earth', drops: 'stone_heart' },
  rotling: { name: 'Rotling', model: C + 'mossback.glb', height: 1.2, tint: { Dino_Main: '=#3d4a2a', Dino_Secondary: '=#7a5a8a' }, archetype: 'pack', hp: 45, damage: 9, speed: 6, weakness: 'fire', drops: 'rot_seed' },
  hollowed: { name: 'Hollowed', model: C + 'bram.glb', height: 1.8, tint: { Wizard_Texture: '=#3a3340' }, archetype: 'caster', hp: 70, damage: 12, speed: 4.2, weakness: 'water', drops: 'ash_shard' },
  ash_sentinel: { name: 'Ash Sentinel', model: C + 'warden.glb', height: 2.6, tint: { 'Atlas.001': '=#5a3a2e' }, archetype: 'brute', hp: 200, damage: 26, speed: 3.4, weakness: 'water', resist: 'fire', drops: 'ash_shard' },
  // bosses
  stone_warden: { name: 'The Stone Warden', model: C + 'warden.glb', height: 3.6, tint: { 'Atlas.001': '=#9fa4a6' }, archetype: 'boss', base: 'brute', hp: 600, damage: 28, speed: 3.8, resist: 'water', weakness: 'fire', drops: 'warden_core', boss: true },
  rootmaw: { name: 'Rootmaw, the Rotted Grove', model: C + 'mossback.glb', height: 3.4, tint: { Dino_Main: '=#4a3420', Dino_Secondary: '=#7a5a8a' }, archetype: 'boss', base: 'charger', hp: 750, damage: 30, speed: 5.5, weakness: 'fire', drops: 'rootmaw_core', boss: true, adds: 'rotling' },
  gloamfang: { name: 'Gloamfang, Last of the Old Pack', model: C + 'thornwolf.glb', height: 2.2, tint: { Main: '=#3b3450', Main_Light: '=#8d86a8' }, archetype: 'boss', base: 'pack', hp: 700, damage: 24, speed: 9, weakness: 'earth', drops: 'gloam_core', boss: true, adds: 'wolf' },
  vesper: { name: 'Vesper of the Ash Court', model: C + 'bram.glb', height: 2.0, tint: { Wizard_Texture: '#e0c2d0' }, archetype: 'boss', base: 'caster', hp: 800, damage: 26, speed: 5, weakness: 'water', resist: 'fire', drops: 'ember_heart', boss: true, adds: 'hollowed' },
  hollow_king: { name: 'The Hollow King', model: C + 'warden.glb', height: 4.4, tint: { 'Atlas.001': '=#2a2530' }, archetype: 'boss', base: 'brute', hp: 1500, damage: 34, speed: 4.6, drops: 'hollow_crown', boss: true, adds: 'hollowed' },
}

// --- devourables ---------------------------------------------------------------
export const COLLECTIBLES = {
  glowmoss: { name: 'Glowmoss', look: 'moss', color: '#a6ff7a', mana: 10 },
  windcrystal: { name: 'Wind Crystal', look: 'crystal', color: '#9fffe0', mana: 20 },
  amberroot: { name: 'Amberroot', look: 'herb', color: '#ffb347', heal: 25 },
  emberbloom: { name: 'Emberbloom', look: 'herb', color: '#ff6a3d', mana: 15 },
  frostcap: { name: 'Frostcap', look: 'moss', color: '#cfefff', heal: 15 },
  beast_core: { name: 'Beast Core', look: 'core', color: '#ff9a7a', heal: 10, mana: 5 },
  stone_heart: { name: 'Stone Heart', look: 'ore', color: '#c9ccd2', mana: 10 },
  rot_seed: { name: 'Rot Seed', look: 'core', color: '#9a7aff', mana: 8 },
  ash_shard: { name: 'Ash Shard', look: 'crystal', color: '#ff8a4c', mana: 12 },
  warden_core: { name: "Warden's Core", look: 'core', color: '#e8eef5', mana: 60 },
  rootmaw_core: { name: "Rootmaw's Heart", look: 'core', color: '#d99a4e', mana: 60 },
  gloam_core: { name: "Gloamfang's Shadow", look: 'core', color: '#b9b0ff', mana: 60 },
  ember_heart: { name: 'Ember Heart', look: 'core', color: '#ff6a3d', mana: 60 },
  hollow_crown: { name: 'The Hollow Crown', look: 'core', color: '#e8c46a', mana: 100 },
  // nation resources: devouring sends them to Hollowhaven's stores
  deadwood: { name: 'Deadwood', look: 'log', color: '#8a6a4a', resources: { wood: 6 } },
  stone_chunk: { name: 'Loose Stone', look: 'ore', color: '#a9a49c', resources: { stone: 5 } },
  wild_berries: { name: 'Wild Berries', look: 'herb', color: '#d6406a', heal: 8, resources: { food: 4 } },
}
// Enemy kills also feed the stores (food from beasts, essence from the crown's servants).
export const KILL_RESOURCES = { wolf: { food: 3 }, frostfang: { food: 4 }, boar: { food: 6 }, shellback: { stone: 8 }, rotling: { wood: 3 }, hollowed: { essence: 3 }, ash_sentinel: { stone: 10, essence: 4 } }
// Respawning resource pickups scattered through the world (count per biome).
export const RESOURCE_NODES = { respawn: 240, deadwood: { biome: ['forest', 'grass'], count: 90 }, stone_chunk: { biome: ['grass', 'rock'], count: 70 }, wild_berries: { biome: ['grass', 'forest'], count: 60 } }
// Roaming monsters that live in the world regardless of the story (respawn when far away).
export const ROAMERS = [
  { enemy: 'wolf', at: 'meadow', offset: [30, 20], count: 2 }, { enemy: 'boar', at: 'meadow', offset: [-30, 10], count: 2 },
  { enemy: 'wolf', at: 'forestEdge', offset: [0, 0], count: 3 }, { enemy: 'boar', at: 'northRoad', offset: [20, -10], count: 2 },
  { enemy: 'shellback', at: 'trailhead', offset: [10, 20], count: 1 }, { enemy: 'frostfang', at: 'fells', offset: [40, 20], count: 2 },
  { enemy: 'rotling', at: 'hollowGrove', offset: [-20, 20], count: 3, from: 'c2_grove' }, { enemy: 'hollowed', at: 'cinderfen', offset: [30, 10], count: 2, from: 'c4_fen' },
]

// --- the nation ------------------------------------------------------------------
export const RESOURCES = { wood: 'Timber', stone: 'Stone', food: 'Food', essence: 'Essence' }
// Hand-built villages. The world clears props inside `clear`, flattens the
// ground within `flatten` (blending out to `clear`) and lays bare brown soil to
// a ragged edge around `soil`; `paths` are trodden-earth strips from the centre
// [angle in degrees from +X towards +Z, length]. Buildings: [model, x, z,
// yaw degrees, scale?] relative to the place. NPC routine spots stay open.
const MD = 'res://assets/models/'
export const VILLAGES = {
  emberfall: { place: 'village', clear: 44, flatten: 34, soil: 36, smoke: [[-12, 11.6, -16], [3, 1.2, -3], [0, 5.4, -23], [-22, 5.4, 4]],
    paths: [[200, 46], [270, 44], [90, 40], [345, 38]],
    buildings: [
      [MD + 'buildings/longhouse.glb', 0, -23, 0], [MD + 'buildings/longhouse.glb', -22, 4, 90],
      [MD + 'buildings/longhouse.glb', 21, 17, -35], [MD + 'buildings/longhouse.glb', -15, 25, 20],
      [MD + 'buildings/storage_shed.glb', 19, -15, -60], [MD + 'buildings/storage_shed.glb', -27, -10, 70],
      [MD + 'buildings/lean_to.glb', 27, 3, -90], [MD + 'buildings/lean_to.glb', 6, 25, 180], [MD + 'buildings/lean_to.glb', -19, -22, 40],
      [MD + 'buildings/hearth.glb', 3, -3, 15, 1.3], [MD + 'buildings/drying_rack.glb', 12, 9, 30], [MD + 'buildings/drying_rack.glb', -12, -7, -20],
      [MD + 'village/bell_tower.glb', -12, -16, 10], [MD + 'village/well.glb', 3, 10, 0],
    ],
    // Split-rail fence around the edge with gaps where the paths leave.
    fence: { radius: 33, model: MD + 'village/fence.glb', gaps: [200, 270, 90, 345] } },
}

// founded_after: the settlers (and the colony sim) arrive once this quest is done;
// before that Mossy Hollow is empty wilderness, as the opening chapters describe.
export const KINGDOM = { name: 'Hollowhaven', place: 'spawn', founded_after: 'c3_refugees' }
// plot: offset from the kingdom centre. produce: resources per `every` seconds.
export const BUILDINGS = {
  hearth: { name: 'The Hearthstone', plot: [0, 0], cost: {}, size: [5, 5], style: 'hearth', desc: 'The first fire of a new home. Monsters who share it are bound to you.' },
  lodge: { name: 'Burrow Lodge', plot: [-14, 8], cost: { wood: 20 }, size: [8, 6], style: 'house', housing: 6, desc: 'Shelter for the first families.' },
  sawmill: { name: 'Sawmill', plot: [16, 10], cost: { wood: 15, stone: 5 }, size: [7, 5], style: 'workshop', produce: { wood: 4 }, every: 20, desc: 'Marta’s design. Timber, steadily.' },
  quarry: { name: 'Quarry', plot: [18, -12], cost: { wood: 20 }, size: [7, 7], style: 'quarry', produce: { stone: 3 }, every: 20, desc: 'Stone for walls that will need to hold.' },
  garden: { name: 'Moss Gardens', plot: [-16, -10], cost: { wood: 10, stone: 5 }, size: [9, 7], style: 'farm', produce: { food: 4 }, every: 20, desc: 'Glowmoss and amberroot, grown on purpose.' },
  cottages: { name: 'Cottages', plot: [-6, 20], cost: { wood: 30, stone: 15 }, size: [10, 6], style: 'house', housing: 10, desc: 'Real roofs. Real doors. Pell insists on round windows.' },
  den: { name: 'Pack Den', plot: [8, 24], cost: { wood: 20, stone: 20, food: 15 }, size: [8, 8], style: 'den', housing: 6, unlock: 'choice_spare', desc: 'For the wolves who chose the hearth over the hunt.' },
  market: { name: 'Market Square', plot: [4, -22], cost: { wood: 40, stone: 30, food: 20 }, size: [12, 8], style: 'market', produce: { essence: 2 }, every: 30, desc: 'Emberfall traders, timidly at first.' },
  watchtower: { name: 'Watchtower', plot: [-24, -24], cost: { wood: 35, stone: 40 }, size: [5, 5], style: 'tower', desc: 'Lyra’s Watch. Sees trouble before it arrives.' },
  sanctum: { name: 'Well Sanctum', plot: [26, 26], cost: { stone: 60, essence: 30 }, size: [9, 9], style: 'sanctum', desc: 'Where Ysolde can rest, once she is free.' },
}

// --- cast ------------------------------------------------------------------------
// appears: [{ from: questId, at: place, offset: [dx,dz], line?, routine? }]
// routine: [[hour, place, dx, dz, activity], ...] activity: wander|work|stand|sit|sleep|patrol
export const NPCS = {
  lyra: { name: 'Lyra', model: C + 'lyra.glb', height: 1.75, color: '#ffc98a', greet: 'Wave',
    line: { s: 'Lyra', t: "If you're going to stare, at least tell me what you're thinking." },
    appears: [
      { from: 'c1_wolves', at: 'meadow', offset: [6, -8], line: { s: 'Lyra', t: 'Emberfall is east. Follow the smoke from the bell tower.' } },
      { from: 'c1_emberfall', at: 'village', offset: [-6, 8], line: { s: 'Lyra', t: "Bram's by the fire. He pretends he isn't curious. He is." },
        routine: [[6, 'village', -6, 8, 'wander'], [10, 'village', 30, -10, 'patrol'], [19, 'village', -4, 4, 'sit'], [23, 'village', -12, 14, 'sleep']] },
      { from: 'c2_road', at: 'northRoad', offset: [5, -4], line: { s: 'Lyra', t: 'Stay off the ruts. The wolves follow the carts.' } },
      { from: 'c2_timberhold', at: 'timberhold', offset: [-5, 6], line: { s: 'Lyra', t: 'Marta shouted at me when I was six. She still does. It is comforting.' } },
      { from: 'c3_hearth', at: 'spawn', offset: [8, 12], line: { s: 'Lyra', t: 'I keep counting the roofs. There are more every time I look.' },
        routine: [[6, 'spawn', 8, 12, 'wander'], [9, 'spawn', -24, -24, 'patrol'], [18, 'spawn', 2, 4, 'sit'], [23, 'spawn', -10, 10, 'sleep']] },
      { from: 'c4_fen', at: 'cinderfen', offset: [-6, 6], line: { s: 'Lyra', t: "The water's warm. Nothing about that is right." } },
      { from: 'c5_tremor', at: 'spawn', offset: [8, 12], line: { s: 'Lyra', t: 'Whatever comes out of the ground, the Watch sees it first.' } },
    ] },
  bram: { name: 'Elder Bram', model: C + 'bram.glb', height: 1.85, color: '#e3d2ff', greet: 'Spell1',
    line: { s: 'Elder Bram', t: "My grandmother sang about a drop that walked. I wish I'd listened to the second verse." },
    appears: [
      { from: 'c1_emberfall', at: 'village', offset: [0, -10], routine: [[7, 'village', 0, -10, 'stand'], [12, 'village', 6, -2, 'sit'], [21, 'village', -2, -18, 'sleep']] },
      { from: 'c5_tremor', at: 'spawn', offset: [-5, 12], line: { s: 'Elder Bram', t: 'I have not walked this far in years. Worth it, to see a town where there was only moss.' } },
    ] },
  marta: { name: 'Marta', model: C + 'lyra.glb', height: 1.72, color: '#ffb38a', greet: 'Wave',
    tint: { Hair_Brown: '=#b9b2a4', LightGreen: '=#8a4b2c', Green: '=#4a2c1c', Brown_02: '=#3b3b44' },
    line: { s: 'Marta', t: "Keep clear of the saw blade, slime. It doesn't care what you're made of." },
    appears: [
      { from: 'c2_timberhold', at: 'timberhold', offset: [-2, -6], routine: [[6, 'timberhold', -2, -6, 'work'], [20, 'timberhold', 6, 4, 'sit'], [23, 'timberhold', -8, 8, 'sleep']] },
      { from: 'c4_market', at: 'spawn', offset: [16, 6], line: { s: 'Marta', t: 'Your sawyers cut green wood. I made them stack it in the rain. They will not do it again.' } },
    ] },
  nettle: { name: 'Nettle', model: C + 'lyra.glb', height: 1.58, color: '#c8e6a0', greet: 'Idle',
    tint: { Hair_Brown: '=#e6e1d6', LightGreen: '=#7f8f5e', Green: '=#4c5a36', Brown_02: '=#4a3a2a' },
    line: { s: 'Nettle', t: "Sheep don't care who's king. That's the most sensible thing about them." },
    appears: [
      { from: 'c3_refugees', at: 'village', offset: [10, 6], line: { s: 'Nettle', t: 'Kindness runs out of floor, slime. It always does.' } },
      { from: 'c3_hearth', at: 'spawn', offset: [-12, 8], line: { s: 'Nettle', t: "Pell's counting the stones in the old walls again. He's up to four hundred." },
        routine: [[6, 'spawn', -16, -10, 'work'], [13, 'spawn', -12, 8, 'sit'], [17, 'spawn', -16, -10, 'work'], [22, 'spawn', -14, 8, 'sleep']] },
    ] },
  pell: { name: 'Pell', model: C + 'lyra.glb', height: 1.3, color: '#ffe08a', greet: 'Wave',
    tint: { Hair_Brown: '=#d9a441', LightGreen: '=#6d8f4a', Green: '=#4b5f34', Brown_02: '=#5a4630' },
    line: { s: 'Pell', t: 'When you eat something, does it taste like anything? Is that a rude question?' },
    appears: [
      { from: 'c3_refugees', at: 'village', offset: [12, 8] },
      { from: 'c3_hearth', at: 'spawn', offset: [-9, 10], routine: [[7, 'spawn', -9, 10, 'wander'], [12, 'pond', -10, 8, 'wander'], [18, 'spawn', -4, 6, 'sit'], [21, 'spawn', -12, 9, 'sleep']] },
      { from: 'c4_ash', at: 'pond', offset: [-12, 10] },
      { from: 'c4_fen', at: 'spawn', offset: [-9, 10] },
    ] },
  gloamfang: { name: 'Gloamfang', model: C + 'thornwolf.glb', height: 2.0, color: '#b9b0ff', greet: 'Idle_2',
    tint: { Main: '=#3b3450', Main_Light: '=#8d86a8' },
    line: { s: 'Gloamfang', t: 'The pups sleep without one eye open now. I had forgotten that was possible.' },
    appears: [
      { from: 'c3_den_after', at: 'spawn', offset: [8, 24], skip_unless: 'choice_spare', routine: [[0, 'spawn', 8, 24, 'stand'], [20, 'spawn', -24, -24, 'patrol']] },
    ] },
  ysolde: { name: 'Ysolde', model: C + 'lyra.glb', height: 1.9, color: '#fff0b8', greet: 'Idle',
    tint: { Hair_Brown: '=#fff3c4', LightGreen: '=#fff7dc', Green: '=#e8d9a0', Brown_02: '=#d8c890' }, glow: '#fff0b8',
    line: { s: 'Ysolde', t: 'Three hundred years of dark, and the first thing I see is a slime who asks if I am hungry.' },
    appears: [
      { from: 'c5_free', at: 'wellspring', offset: [0, 6] },
      { from: 'c5_epilogue', at: 'spawn', offset: [26, 20] },
    ] },
}

// --- extra pickups placed in the world from the start (one-off, tracked) ----------
const ring = (cx, cz, n, r) => Array.from({ length: n }, (_, i) => [Math.round(cx + Math.cos((i / n) * 6.283 + 0.4) * r), Math.round(cz + Math.sin((i / n) * 6.283 + 0.4) * r)])

// --- chapters ------------------------------------------------------------------------
// The Sage of Solitude: a skill Haru was granted on dying a virgin at 32 (the
// old joke says thirty untouched years make a wizard; he overshot). It speaks
// in his head: analytical, deadpan, quietly fond of him.
const E = (t) => ({ s: 'Sage', t })
const H = (t) => ({ s: 'Haru', t })
const N = (t) => ({ s: 'Narrator', t })
const L = (t) => ({ s: 'Lyra', t })
const B = (t) => ({ s: 'Elder Bram', t })
const M = (t) => ({ s: 'Marta', t })

export const CHAPTERS = [
  {
    id: 'c1', title: 'A Drop of Rebirth', subtitle: 'Chapter I',
    quests: [
      { id: 'c1_wake', title: 'Something Like Waking', type: 'reach', at: 'spawn', radius: 999, card: true,
        objective: 'Move with your new body',
        intro: [
          N("Haru Takeda's last shift ended at 2:14 a.m., with a delivery list half-finished and a truck horn that went on far too long."),
          N('He was thirty-two. He had never been kissed, never been on a second date, and never once missed a delivery window.'),
          N('Then: cold. Wet. A hollow full of moss, and a sky he did not recognise.'),
          E('Reincarnation complete. Age at previous death: thirty-two. Romantic history: none on record.'),
          E('The old saying holds that thirty untouched years make a wizard. You kept going. Skill acquired: [Sage of Solitude].'),
          H('Who said that? Where am I? Why can\'t I feel my hands?'),
          E('You do not have hands. You have a membrane, a core, and roughly four litres of very determined water. You are a slime.'),
          E('And I am the Sage of Solitude. Every quiet evening you ever spent alone, condensed into a mind that lives in yours. I analyse. I advise. I judge very little.'),
          H('So my loneliness turned into a superpower.'),
          E('It turned into a very attentive roommate. Try moving. Lean the way you want to go. This body runs on intention.'),
        ],
        outro: [] },
      { id: 'c1_moss', title: 'Taste of a New World', type: 'devour', target: 'glowmoss', count: 4,
        objective: 'Devour glowmoss in the hollow (hold F)',
        pickups: [{ kind: 'glowmoss', spots: ring(0, 0, 6, 14) }],
        intro: [
          E('Analysis: the glowing moss is saturated with mana. Get close and hold on to it. Let it in.'),
          H('You want me to eat moss.'),
          E('Devour it. There is a difference. Eating ends in your stomach. Devouring ends in you. Also, you no longer have a stomach.'),
        ],
        outro: [
          E('Absorption complete. Everything you devour, you understand a little. Moss understands water. So, now, do you.'),
          E('Water mana compressed. You can fire it now: [Aqua Bolt]. Press attack.'),
          H('I just shot water out of my face.'),
          E('Out of your everything. You do not have a face either. I render the eyes for your comfort.'),
        ],
        reward: { skills: ['water_bolt'] } },
      { id: 'c1_wolves', title: 'Teeth in the Meadow', type: 'kill', target: 'wolf', count: 3, at: 'meadow',
        objective: 'Something is howling in Boar Meadow. Go and see.',
        spawns: [{ enemy: 'wolf', at: 'meadow', offset: [0, 0], count: 3, spread: 6 }],
        intro: [
          E('Sound detected, south of here. Several canids, and they are excited. That is not wind.'),
          L('— get BACK, you mangy — somebody! Anybody!'),
          E('And one human, cornered. Wolves do not usually hunt this close to the hollow. Something is pushing them.'),
          H('I am a puddle. What am I supposed to do?'),
          E('You are a puddle that shoots. Recommended action: go.'),
        ],
        outro: [
          L('...Did a slime just save my life?'),
          L("I'm Lyra. Hunter, mostly. Emberfall's that way. I owe you, and I hate owing anything."),
          L('Can you understand me? Blink if you can. Do slimes blink?'),
          H('I can understand you. I can also talk, apparently.'),
          L('Of course you can. Today is just like that.'),
          L("Come to Emberfall. Elder Bram collects strange things. You're the strangest thing I've ever seen."),
        ] },
      { id: 'c1_emberfall', title: 'Emberfall', type: 'talk', target: 'bram',
        objective: 'Follow Lyra to Emberfall and speak with Elder Bram',
        intro: [], outro: [
          B('A slime that speaks. Lyra said so, and I assumed she had hit her head again.'),
          B('Tell me, little one. Do you remember anything from before the moss?'),
          H('A city. Trucks. A schedule I never finished. Then nothing.'),
          B('Hm. There is an old song in this valley about a drop of water that walked out of the Hollow Well and became a king. Most people think it is a song for children.'),
          B('Most people are wrong about most songs.'),
          B('The wind has gone still on Skyreach these last weeks. The shrine crystals that keep it moving have scattered. Bring three back and I will believe you are more than a curiosity.'),
        ] },
      { id: 'c1_crystals', title: 'The Stilled Winds', type: 'devour', target: 'windcrystal', count: 3,
        objective: 'Devour the wind crystals along the Skyreach Trail',
        pickups: [{ kind: 'windcrystal', spots: [[10, -270], [-90, -300], [-170, -345]] }],
        intro: [E('Three crystals, scattered up the trail, all humming at the same pitch. You will hear them before you see them.')],
        outro: [
          E('Wind mana integrated: [Gale Step]. Dash on the wind, and hold jump in the air to glide.'),
          H('I can fly.'),
          E('You can fall slowly and with confidence. Please do not let it go to your membrane.'),
        ],
        reward: { skills: ['gale_step'], mana_max: 20 } },
      { id: 'c1_shrine', title: 'The Warden of Skyreach', type: 'kill', target: 'stone_warden', count: 1, at: 'shrine',
        objective: 'Reach Skyreach Shrine and silence what guards it',
        spawns: [{ enemy: 'stone_warden', at: 'shrine', offset: [0, -6], count: 1, boss: true }],
        intro: [
          E('Inference: the crystals were not scattered by accident. Something at the shrine pushed them out.'),
          N('At the summit, a statue that is not a statue turns its head.'),
          { s: 'Stone Warden', t: 'The wind belongs to the crown. The crown says: no one passes.' },
          H('What crown? There\'s no king here.'),
          { s: 'Stone Warden', t: 'There is always a king. You simply have not met him yet.' },
        ],
        outro: [
          E('Its core is still warm. Devour it, and you will understand stone the way you understand water.'),
          E('Additionally, the Warden\'s shape is now on record. Form unlocked: [Stone Warden]. Press form cycle to wear it.'),
          E('Shapes cost essence. Wear one too long and it will throw you off. Choose when to be heavy.'),
          E('Earth mana surging: [Earthshatter]. Press burst.'),
        ],
        reward: { skills: ['earthshatter'], form: 'warden', hp_max: 25 } },
      { id: 'c1_report', title: 'The Second Verse', type: 'talk', target: 'bram',
        objective: 'Return to Elder Bram in Emberfall',
        outro: [
          B('The Warden served a crown. Three hundred years ago the Hollow King ruled this valley from beneath the Well.'),
          B('He was sealed, they say, by a spirit of light, and the spirit was sealed with him. A lock needs two halves.'),
          B('The second verse of my grandmother\'s song goes: "and the drop drank the dark, and the dark had a name."'),
          B('I do not like that verse. I like it less now that you are standing in my kitchen.'),
          L('He means: welcome to Emberfall. He just says it badly.'),
        ],
        reward: { flag: 'chapter1_done' } },
    ],
  },
  {
    id: 'c2', title: 'The Rot Beneath the Pines', subtitle: 'Chapter II',
    quests: [
      { id: 'c2_road', title: 'The Old North Road', type: 'kill', target: 'wolf', count: 4, at: 'northRoad', card: true,
        objective: 'Clear the wolves from the Old North Road',
        spawns: [{ enemy: 'wolf', at: 'northRoad', offset: [0, 0], count: 4, spread: 8 }],
        intro: [
          L("Timberhold hasn't sent a cart in two weeks. Marta runs the camp. She'd walk through a wall before she'd miss a delivery."),
          H('I know a thing or two about missed deliveries.'),
          L('Then you know it means something is wrong.'),
        ],
        outro: [L('These were starving. Wolves don\'t starve in summer unless something is eating the forest out from under them.')] },
      { id: 'c2_timberhold', title: 'Timberhold', type: 'talk', target: 'marta',
        objective: 'Find Marta at the Timberhold lumber camp',
        outro: [
          M('Lyra. And... is that a slime? Wearing an expression?'),
          M("Fine. I've stopped asking questions this month. The trees in Hollow Grove are rotting from the root. Purple. Soft. My cutters went in and two came back."),
          M('The rot spreads at night. By the new moon it will reach the camp.'),
          M('The amberroot by the river keeps it off, if you have enough of it in you. Bring me three and I\'ll show you where to go.'),
        ] },
      { id: 'c2_amber', title: 'Amberroot', type: 'devour', target: 'amberroot', count: 3,
        objective: 'Devour amberroot along the river near Timberhold',
        pickups: [{ kind: 'amberroot', spots: [[-210, 165], [-282, 169], [-218, 123]] }],
        intro: [E('Amberroot is bitter and stubborn. Rot cannot hold where it grows. Neither, it turns out, can doubt.')],
        outro: [
          E('Fire mana extracted from the root\'s warmth: [Foxfire Burst]. Press skill.'),
          M('You glow a little now. Orange. Suits you.'),
        ],
        reward: { skills: ['flame_burst'] } },
      { id: 'c2_grove', title: 'Hollow Grove', type: 'kill', target: 'rotling', count: 5, at: 'hollowGrove',
        objective: 'Burn back the rotlings in Hollow Grove',
        spawns: [{ enemy: 'rotling', at: 'hollowGrove', offset: [0, 0], count: 5, spread: 10 }],
        intro: [E('Rotlings. Not animals. The rot itself, walking. Recommendation: fire, Haru. Lots of it.')],
        outro: [E('Their trail leads deeper in. Follow the purple.')] },
      { id: 'c2_rootmaw', title: 'Rootmaw', type: 'kill', target: 'rootmaw', count: 1, at: 'hollowGrove',
        objective: 'Destroy the heart of the rot',
        spawns: [{ enemy: 'rootmaw', at: 'hollowGrove', offset: [12, 10], count: 1, boss: true }],
        intro: [
          N('In the centre of the grove, something enormous wears the forest like a coat.'),
          { s: 'Rootmaw', t: 'Hungry. Always hungry. They poured it into me like water into a ditch.' },
          E('Somebody made this. Somebody fed it the hunger on purpose.'),
        ],
        outro: [
          E('Its heart remembers being a grove-beast. Form unlocked: [Rootmaw]. It charges like a falling tree, and turns like one too.'),
          E('And beneath the hunger, a mark. A crown, pressed into the root. The same crown the Warden served.'),
        ],
        reward: { form: 'rootmaw', hp_max: 25 } },
      { id: 'c2_report', title: 'Green Wood', type: 'talk', target: 'marta',
        objective: 'Tell Marta the grove is clean',
        outro: [
          M('The purple is going grey. Grey I can cut.'),
          M('You have done more for this camp in two days than the Duke has in ten years. If you ever need timber, slime, you will have it.'),
          M('And if anyone in Emberfall calls you a monster, send them to me.'),
        ],
        reward: { resources: { wood: 30 }, flag: 'chapter2_done' } },
    ],
  },
  {
    id: 'c3', title: 'Hollowhaven', subtitle: 'Chapter III',
    quests: [
      { id: 'c3_refugees', title: 'Nineteen and Most of the Sheep', type: 'talk', target: 'nettle', card: true,
        objective: 'Speak with the herders who arrived in Emberfall',
        intro: [L("Herders came down from Greyfell overnight. Nineteen people and most of their sheep. Emberfall's floor is full.")],
        outro: [
          { s: 'Nettle', t: "So you're the slime. Lyra says you're kind. I say kindness runs out of floor." },
          { s: 'Nettle', t: 'Something hunts the Downs now. Not wolves. Wolves leave bones. This leaves nothing.' },
          { s: 'Pell', t: 'Gran, ask it if it eats sheep.' },
          { s: 'Nettle', t: "Pell. Manners." },
          H('I don\'t eat sheep. I have a hollow, south of here. There\'s room. More room than anyone is using.'),
          { s: 'Nettle', t: 'A hollow full of moss is not a home.' },
          H('Not yet.'),
        ] },
      { id: 'c3_hearth', title: 'The First Fire', type: 'build', target: 'hearth',
        objective: 'Light the old hearthstone in Mossy Hollow (press F at the glowing plot)',
        intro: [E('There is a stone in the hollow, older than Emberfall. People cooked on it once. Light it, and a place becomes a home.')],
        outro: [
          E('The hearth is bound to you now. Anyone who shares its warmth is bound to you too, if they choose to be.'),
          E('Monsters especially. They notice that sort of thing. Build, and they will come.'),
          { s: 'Nettle', t: 'Well. It is warm. I will grant it that.' },
          { s: 'Pell', t: 'Can we call it Hollowhaven? Please? I have been thinking about it the whole walk.' },
        ],
        reward: { resources: { wood: 20, stone: 10 } } },
      { id: 'c3_lodge', title: 'A Roof', type: 'build', target: 'lodge',
        objective: 'Build the Burrow Lodge (Timber from devoured branches and Marta\'s gift)',
        intro: [{ s: 'Nettle', t: 'Sheep can sleep under sky. People can, for a while. Not forever.' }],
        outro: [{ s: 'Nettle', t: 'Nineteen beds. I counted twice. ...Thank you, slime.' }] },
      { id: 'c3_quarry', title: 'Stone for Walls', type: 'build', target: 'quarry',
        objective: 'Build the Quarry',
        intro: [L('If something is hunting the Downs, it will hunt here eventually. Walls first. Thank-yous later.')],
        outro: [] },
      { id: 'c3_fells', title: 'Greyfell Downs', type: 'kill', target: 'frostfang', count: 4, at: 'fells',
        objective: 'Find what hunts the Downs',
        spawns: [{ enemy: 'frostfang', at: 'fells', offset: [0, 0], count: 4, spread: 10 }],
        intro: [L("Kestrel's bow was found up there last week. Kestrel wasn't.")],
        outro: [
          E('These are only the outer pack. Their leader is old. Very old. Its scent is everywhere and nowhere.'),
          L('There\'s a den north of here. My father told me never to go there.'),
        ] },
      { id: 'c3_den', title: "Gloamfang's Den", type: 'reach', at: 'gloamDen', radius: 14,
        objective: "Enter Gloamfang's Den",
        intro: [], outro: [
          N('In the den, a wolf the size of a cart rises from a nest of three hundred years of bones.'),
          { s: 'Gloamfang', t: 'A drop. A drop that walks. So the song was true.' },
          { s: 'Gloamfang', t: 'My pack served the Hollow King. When he was sealed we kept his borders. Three hundred years of tally for a king who never came to count.' },
          { s: 'Gloamfang', t: 'Now his crown stirs and calls us hungry again. I cannot stop the hunger in my pack. I can only lead it.' },
          { s: 'Gloamfang', t: 'Fight me, drop, and end it. Or offer me something I have not had in three centuries.' },
          { s: 'Gloamfang', t: 'Choose.', choices: [{ text: 'Offer the hearth. Your pack can come home.', id: 'spare' }, { text: 'Fight. Your pack has killed too many.', id: 'fight' }] },
        ] },
      { id: 'c3_den_fight', title: 'The Old Pack', type: 'kill', target: 'gloamfang', count: 1, at: 'gloamDen', skip_if: 'choice_spare',
        objective: 'Defeat Gloamfang',
        spawns: [{ enemy: 'gloamfang', at: 'gloamDen', offset: [0, -8], count: 1, boss: true }],
        intro: [{ s: 'Gloamfang', t: 'Then let it be teeth. It always was.' }],
        outro: [
          { s: 'Gloamfang', t: 'Good. A clean end. Better than... the crown would have given.' },
          E('Form unlocked: [Gloamfang]. Your fastest shape and your most fragile. It hunts. It does not hold a line.'),
        ],
        reward: { form: 'wolf' } },
      { id: 'c3_den_spare', title: 'The Hearth Oath', type: 'reach', at: 'gloamDen', radius: 30, skip_if: 'choice_fight',
        objective: 'Share the hearth with Gloamfang',
        intro: [
          { s: 'Gloamfang', t: 'The hearth. You would give a wolf a fire.' },
          H('I would give anyone a fire who stops eating people.'),
          { s: 'Gloamfang', t: 'Then bind me. I feel the crown\'s pull loosen already.' },
          N('Gloamfang lowers his head. The hearthbond takes, warm and strange, and the old wolf\'s eyes clear for the first time in three hundred years.'),
          { s: 'Gloamfang', t: 'Take my shape when you need it. You will run as we ran before the crown.' },
          E('Form unlocked: [Gloamfang]. The pack will come to Hollowhaven. Build them a den.'),
        ],
        outro: [], reward: { form: 'wolf', flag: 'pack_joined' } },
      { id: 'c3_den_after', title: 'Room for Everyone', type: 'build', target: 'cottages',
        objective: 'Build Cottages for Hollowhaven\'s growing families',
        intro: [{ s: 'Pell', t: 'More people came while you were gone! Some of them are wolves. Gran is pretending not to be scared.', if: 'choice_spare' },
          { s: 'Pell', t: 'More people came while you were gone. They heard Hollowhaven has walls.', unless: 'choice_spare' }],
        outro: [{ s: 'Nettle', t: 'A town. A real one. I stopped believing I would see another.' }],
        reward: { flag: 'chapter3_done' } },
    ],
  },
  {
    id: 'c4', title: 'Ash and Ember', subtitle: 'Chapter IV',
    quests: [
      { id: 'c4_market', title: 'Traders', type: 'build', target: 'market', card: true,
        objective: 'Build a Market Square so Emberfall\'s traders will come',
        intro: [
          M('Timberhold sends its regards and six carts of timber. You will need them. Build a market and the Emberfall traders will follow the money.'),
          L('They are scared of you. The money is stronger than the scared.'),
        ],
        outro: [N('By the end of the week, there are stalls. By the end of the month, there are arguments over the stalls. Hollowhaven is a real town.')] },
      { id: 'c4_ash', title: 'Grey Snow', type: 'talk', target: 'pell',
        objective: 'Pell found something at the pond',
        intro: [{ s: 'Pell', t: 'Haru! It is snowing! Except it is grey. And warm. Come look!' }],
        outro: [
          { s: 'Pell', t: 'It tastes like a campfire. Do not tell Gran I tasted it.' },
          E('Ash, carried from the east. Cinderfen is burning, and fens do not burn on their own.'),
        ] },
      { id: 'c4_fen', title: 'Cinderfen', type: 'kill', target: 'hollowed', count: 5, at: 'cinderfen',
        objective: 'Find the source of the ash in Cinderfen',
        spawns: [{ enemy: 'hollowed', at: 'cinderfen', offset: [0, 0], count: 5, spread: 12 }],
        intro: [E('People. Or what is left of them. Hollowed. The crown takes the will out of them and leaves the bones walking.')],
        outro: [L('Their clothes are court colours. Three hundred years old. Someone kept them... like this.')] },
      { id: 'c4_sentinels', title: 'The Ashen Stair', type: 'kill', target: 'ash_sentinel', count: 2, at: 'ashSpire',
        objective: 'Break the sentinels guarding the Ashen Spire',
        spawns: [{ enemy: 'ash_sentinel', at: 'ashSpire', offset: [0, 10], count: 2, spread: 6 }],
        intro: [E('Water against the fire-wrought. Stone against the stone. Choose your shape.')],
        outro: [] },
      { id: 'c4_vesper', title: 'Vesper', type: 'kill', target: 'vesper', count: 1, at: 'ashSpire',
        objective: 'Confront the mage of the Ashen Spire',
        spawns: [{ enemy: 'vesper', at: 'ashSpire', offset: [0, -4], count: 1, boss: true }],
        intro: [
          { s: 'Vesper', t: 'A slime. The song promised a king, and the valley sends me a slime.' },
          { s: 'Vesper', t: 'I was his court mage. I sealed him, with the light-spirit, three hundred years ago. And then I kept the fire burning so the seal would hold.' },
          { s: 'Vesper', t: 'But the seal is failing, and fire is all I have left. If I must burn the valley to keep him under it, I will.' },
          H('There has to be another way.'),
          { s: 'Vesper', t: 'Then prove it to my flame.' },
        ],
        outro: [
          { s: 'Vesper', t: '...You hold back. Why?' },
          H('Because you were trying to protect people. Badly. But trying.'),
          { s: 'Vesper', t: 'The seal needs a new lock. The spirit, Ysolde, is the other half. Free her and the King wakes. Leave her and he wakes anyway, slower, and angrier.' },
          { s: 'Vesper', t: 'Take my heart. My fire. You will need it more than I will.' },
        ],
        reward: { hp_max: 25, mana_max: 20, flag: 'chapter4_done' } },
    ],
  },
  {
    id: 'c5', title: 'The Hollow Crown', subtitle: 'Chapter V',
    quests: [
      { id: 'c5_tremor', title: 'Tremor', type: 'build', target: 'watchtower', card: true,
        objective: 'Build the Watchtower before the King wakes',
        intro: [
          N('The ground under Hollowhaven shivers. The pond goes still. Every bird in the valley leaves at once.'),
          L('Whatever comes out of the ground, the Watch sees it first. Build me a tower.'),
          B('I walked here from Emberfall. Do not look so surprised. Every town in the valley will need to stand behind this one.'),
        ],
        outro: [L('The Watch is up. I can see the Well from here. It is glowing.')] },
      { id: 'c5_well', title: 'The Hollow Well', type: 'reach', at: 'wellspring', radius: 12,
        objective: 'Descend to the Hollow Well',
        intro: [E('This body\'s oldest memory begins here, Haru. Before it was a slime, it was a drop in that well. I only just found the record.')],
        outro: [
          N('Chains of black glass, wrapped around a figure made of patient light.'),
          { s: 'Ysolde', t: 'You came. And you carry a voice inside you, a patient one, grown out of a lonely life. Lonely people make the best listeners.' },
          { s: 'Ysolde', t: 'These chains are the King\'s hunger, made solid. Nothing can break them. Something can devour them.' },
          { s: 'Ysolde', t: 'When I am free he wakes. I am sorry. That was always the price.' },
        ] },
      { id: 'c5_free', title: 'Drink the Dark', type: 'kill', target: 'hollowed', count: 6, at: 'wellspring',
        objective: 'Hold the Well while you devour the chains',
        spawns: [{ enemy: 'hollowed', at: 'wellspring', offset: [0, 0], count: 6, spread: 14 }],
        intro: [E('The chains are calling his servants. Hold them off. I will handle the devouring; you handle the not-dying.')],
        outro: [
          { s: 'Ysolde', t: 'Free. Light, it has been so long.' },
          { s: 'Ysolde', t: 'And now he comes.' },
        ] },
      { id: 'c5_king', title: 'The Hollow King', type: 'kill', target: 'hollow_king', count: 1, at: 'wellspring',
        objective: 'Defeat the Hollow King',
        spawns: [{ enemy: 'hollow_king', at: 'wellspring', offset: [0, -10], count: 1, boss: true }],
        intro: [
          { s: 'The Hollow King', t: 'A drop. A drop that walks. My Warden fell to you. My grove. My hound. My mage.' },
          { s: 'The Hollow King', t: 'You have been collecting my kingdom, little drop. Did you think I would not notice?' },
          H('I wasn\'t collecting anything. I was helping.'),
          { s: 'The Hollow King', t: 'That is what kings call it, too.' },
          { s: 'Gloamfang', t: 'The pack stands with the hearth!', if: 'choice_spare' },
        ],
        outro: [
          { s: 'The Hollow King', t: 'Three hundred years. And at the end of it... a slime.' },
          { s: 'The Hollow King', t: 'Then who holds the valley now?' },
          H('Nobody holds it. Everybody lives in it. That\'s the difference.'),
        ] },
      { id: 'c5_epilogue', title: 'Hollowhaven', type: 'build', target: 'sanctum',
        objective: 'Build the Well Sanctum, so Ysolde has a home',
        intro: [
          E('His crown is just a crown now. You could wear it. You could devour it and be him, a little.'),
          E('Or you could put it in a box and never open the box. I would advise the box.'),
          { s: 'Ysolde', t: 'I have nowhere to go, slime. The Well was my prison and my home.' },
          H('Hollowhaven has room. It is sort of the point of it.'),
        ],
        outro: [
          N('In the second spring of Hollowhaven, a sanctum of white stone rises beside the pond.'),
          N('Wolves sleep by the hearth. Herders argue in the market. Pell is up to nine hundred stones.'),
          E('You never did finish that delivery schedule, Haru.'),
          H('I think I finished a better one.'),
          E('For the record: thirty-two years alone, and then a nation of friends within two springs. The old saying never mentioned that part.'),
          N('Thank you for playing Slime Chronicles.'),
        ],
        reward: { flag: 'game_complete' } },
    ],
  },
]
