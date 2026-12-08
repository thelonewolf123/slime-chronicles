// ---------------------------------------------------------------------------
// Forms: shapes Haru can take after devouring a guardian's core.
// A quest's `form` field unlocks one. Switch like weapons in a shooter:
// keys 1-6 pick a slot, R (gamepad Back/View) cycles to the next one.
//
//   slot        number key that selects it
//   model       { url, height, tint } for CreatureModel (null = the slime)
//   clips       animation names per state, fallbacks in order
//   move        speed, jump velocity (0 = cannot jump), glide / dash allowed
//   damageTaken multiplier on incoming damage
//   essence     { max, drain/s while worn, regen/s while resting,
//                 overheat s locked out after it runs dry }; null = unlimited
//   hpDrain     HP lost per second while worn
//   primary     LMB / J      secondary   E
//     kind  melee   cone in front:  range, arc (degrees)
//           nova    ring around you: radius
//           bolt    projectile:      speed, pierce, color
//           charge  rush forward:    speed, time (s), hits everything in the path
//           pounce  leap onto the nearest enemy within `range` and `cone` degrees
//     damage, element (matches enemy weakness / resist), cooldown (s),
//     essence = extra essence spent per use (the form's "ammo")
//   memory      what the guardian left behind (shown on the form card)
// ---------------------------------------------------------------------------

const C = '/models/characters/'

export const FORM_RULES = {
  morphTime: 0.6,       // seconds to change shape; no attacks while morphing
  switchCooldown: 3,    // seconds before another switch is allowed
  groundedOnly: true,   // shapes can only change with your body on the ground
  slimeOnlyInteract: true, // talking, devouring and building need the slime body
}

export const FORMS = {
  slime: {
    name: 'Slime',
    slot: 1,
    color: '#5fd0ff',
    desc: 'Your own body. Every elemental skill, glide and dash. Can talk, devour and build.',
    model: null,
    move: { speed: 7, jump: 10, glide: true, dash: true },
    damageTaken: 1,
    essence: null,
    hpDrain: 0,
    primary: null,   // uses SKILLS (Aqua Bolt, Foxfire Burst, Earthshatter)
    secondary: null,
  },

  warden: {
    name: 'Stone Warden',
    slot: 2,
    color: '#c9ccd2',
    desc: 'Slow, heavy, nearly unbreakable. Cannot jump. Smashes armour that magic skids off.',
    model: { url: C + 'warden.glb', height: 3.2, tint: { 'Atlas.001': '=#9fa4a6' } },
    clips: { idle: ['Idle'], walk: ['Walk'], run: ['Run', 'Walk'], attack: ['Attack'] },
    move: { speed: 4.2, jump: 0, glide: false, dash: false },
    damageTaken: 0.45,
    essence: { max: 100, drain: 3, regen: 8, overheat: 25 },
    hpDrain: 0,
    primary: { name: 'Stone Fist', kind: 'melee', range: 4.5, arc: 70, damage: 42, element: 'earth', cooldown: 0.9, essence: 0 },
    secondary: { name: 'Quake Slam', kind: 'nova', radius: 9, damage: 95, element: 'earth', cooldown: 8, essence: 18 },
    memory: 'We were set to guard the wind for everyone. Then he asked us to keep it.',
  },

  rootmaw: {
    name: 'Rootmaw',
    slot: 3,
    color: '#d99a4e',
    desc: 'A charging grove-boar. Fast in a straight line, clumsy everywhere else.',
    model: { url: C + 'mossback.glb', height: 2.3, tint: { Dino_Main: '#6b4a2e', Dino_Secondary: '#c9a25a' } },
    clips: { idle: ['Idle'], walk: ['Walk'], run: ['Run', 'Walk'], attack: ['Punch'] },
    move: { speed: 8.5, jump: 8, glide: false, dash: false },
    damageTaken: 0.75,
    essence: { max: 100, drain: 4, regen: 8, overheat: 20 },
    hpDrain: 0,
    primary: { name: 'Gore', kind: 'melee', range: 3.4, arc: 60, damage: 30, element: null, cooldown: 0.6, essence: 0 },
    secondary: { name: 'Rampage', kind: 'charge', speed: 26, time: 0.7, damage: 60, element: null, cooldown: 6, essence: 15 },
    memory: 'The hunger was never mine. They fed it into me like water into a ditch.',
  },

  gloamfang: {
    name: 'Gloamfang',
    slot: 4,
    color: '#a99bff',
    desc: 'The fastest shape and the most fragile. Hunts; does not hold a line.',
    model: { url: C + 'thornwolf.glb', height: 1.7, tint: { Main: '#3b3450', Main_Light: '#8d86a8' } },
    clips: { idle: ['Idle'], walk: ['Walk'], run: ['Gallop', 'Walk'], attack: ['Attack'] },
    move: { speed: 12, jump: 13, glide: false, dash: false },
    damageTaken: 1.3,
    essence: { max: 100, drain: 5, regen: 9, overheat: 18 },
    hpDrain: 0,
    primary: { name: 'Rend', kind: 'melee', range: 3, arc: 80, damage: 17, element: 'wind', cooldown: 0.3, essence: 0 },
    secondary: { name: 'Shadow Pounce', kind: 'pounce', range: 18, cone: 25, damage: 75, element: 'wind', cooldown: 5, essence: 15 },
    memory: 'Three hundred years of tally for a king who never came to count.',
  },

  vesper: {
    name: 'Vesper',
    slot: 5,
    color: '#ff8a4c',
    desc: 'The court mage\'s shape. Piercing fire lances that cost essence per cast.',
    model: { url: C + 'bram.glb', height: 1.95, tint: { Wizard_Texture: '#e0c2d0' } },
    clips: { idle: ['Idle'], walk: ['Walk'], run: ['Run'], attack: ['Staff_Attack', 'Spell1'] },
    move: { speed: 6.5, jump: 9, glide: false, dash: false },
    damageTaken: 1.15,
    essence: { max: 100, drain: 1.5, regen: 7, overheat: 22 },
    hpDrain: 0,
    primary: { name: 'Ember Lance', kind: 'bolt', speed: 46, pierce: true, color: '#ff8a4c', damage: 32, element: 'fire', cooldown: 0.55, essence: 3 },
    secondary: { name: 'Ash Nova', kind: 'nova', radius: 6.5, damage: 55, element: 'fire', cooldown: 7, essence: 20 },
    memory: 'Nobody wants to wear the person who came before them. That is how you know to listen.',
  },

  hollowKing: {
    name: 'Hollow King',
    slot: 6,
    color: '#e8c46a',
    desc: 'The strongest shape you will ever have. It feeds on you while you wear it.',
    model: { url: C + 'warden.glb', height: 3.6, tint: { 'Atlas.001': '=#2a2530' } },
    clips: { idle: ['Idle'], walk: ['Walk'], run: ['Run', 'Walk'], attack: ['Attack'] },
    move: { speed: 7, jump: 10, glide: false, dash: false },
    damageTaken: 0.55,
    essence: { max: 100, drain: 6, regen: 5, overheat: 40 },
    hpDrain: 3,
    primary: { name: 'Crown Cleave', kind: 'melee', range: 5.5, arc: 120, damage: 70, element: null, cooldown: 1.1, essence: 0 },
    secondary: { name: 'Sovereign Decree', kind: 'nova', radius: 14, damage: 150, element: null, cooldown: 12, essence: 30 },
    memory: 'Then who holds it now?',
  },
}

/** Form keys in slot order. */
export const FORM_ORDER = Object.keys(FORMS).sort((a, b) => FORMS[a].slot - FORMS[b].slot)
