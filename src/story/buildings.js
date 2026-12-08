// ---------------------------------------------------------------------------
// Hollowhaven: the kingdom Haru builds in the hollow where he woke.
// Every building has one plot. Walk to a glowing plot in slime form and
// press F to build it. A `build` quest targets a building key.
//
//   name      shown on the plot and in the kingdom panel
//   at        [x, z] local to the kingdom's place (KINGDOM.place)
//   face      'center' turns the front toward the hearth, or degrees
//   pieces    props from world/props.js: { prop, at: [dx, dz] (local to the
//             plot), face?, scale? }
//   cost      { timber, stone, glimmer }
//   unlock    quest id from which the plot can be built (story pacing)
//   housing   citizens it shelters
//   produce   { resource: amount } every `every` seconds while playing
//   effect    passive bonus: maxHp (flat), damage, essence, overheat,
//             manaRegen (multipliers added together, e.g. damage: 0.15)
//   blurb     one line for the plot hint / panel
// ---------------------------------------------------------------------------

export const RESOURCES = {
  timber: { name: 'Timber', color: '#c98d4e' },
  stone: { name: 'Stone', color: '#b9bcc4' },
  glimmer: { name: 'Glimmer', color: '#8fe8ff' },
}

export const KINGDOM = {
  name: 'Hollowhaven',
  place: 'spawn',
  founded: 'hearth', // the kingdom exists once this is built
}

export const BUILDINGS = {
  hearth: {
    name: 'Founding Hearth',
    at: [0, 7],
    pieces: [
      { prop: 'bonfire', at: [0, 0] },
      { prop: 'torch', at: [-3.5, -2] },
      { prop: 'torch', at: [3.5, -2] },
    ],
    cost: {},
    unlock: 'ch3-hearth',
    housing: 0,
    blurb: 'Light the old hearthstone. A place begins where people gather.',
  },
  lodge: {
    name: 'Herders\' Lodge',
    at: [-21, 12], face: 'center',
    pieces: [{ prop: 'house_a', at: [0, 0] }, { prop: 'barrel', at: [4.5, 3] }],
    cost: { timber: 40 },
    unlock: 'ch3-lodge',
    housing: 8,
    blurb: 'A roof for the Greyfell herders.',
  },
  stoneworks: {
    name: 'Stoneworks',
    at: [11, 24], face: 'center',
    pieces: [{ prop: 'blacksmith', at: [0, 0] }, { prop: 'crate', at: [-4.5, 3] }, { prop: 'crate', at: [-5.5, 4.2] }],
    cost: { timber: 30, stone: 40 },
    unlock: 'ch3-works',
    housing: 0,
    effect: { damage: 0.15 },
    blurb: 'Spears for the herders. Every form strikes 15% harder.',
  },
  quarry: {
    name: 'Quarry Yard',
    at: [-5, -28], face: 'center',
    pieces: [{ prop: 'cart', at: [0, 0], face: 30 }, { prop: 'crate', at: [3, 2] }, { prop: 'crate', at: [3.8, 3.2] }, { prop: 'barrel', at: [-3, 2] }],
    cost: { timber: 30 },
    unlock: 'ch3-works',
    housing: 0,
    produce: { stone: 1 }, every: 6,
    blurb: 'Cuts the old foundation stones loose. +1 stone every 6 s.',
  },
  sawmill: {
    name: 'Sawmill',
    at: [-22, -20], face: 'center',
    pieces: [{ prop: 'sawmill', at: [0, 0] }],
    cost: { timber: 20, stone: 30 },
    unlock: 'ch3-works',
    housing: 2,
    produce: { timber: 1 }, every: 5,
    blurb: 'Marta\'s design, smaller. +1 timber every 5 s.',
  },
  cottages: {
    name: 'Cottages',
    at: [-9, 25], face: 'center',
    pieces: [{ prop: 'house_b', at: [0, 0] }],
    cost: { timber: 60, stone: 20 },
    unlock: 'ch4-market',
    housing: 10,
    blurb: 'More roofs for the people still arriving.',
  },
  market: {
    name: 'Market',
    at: [-23, -3], face: 'center',
    pieces: [{ prop: 'market_stalls', at: [0, 0] }, { prop: 'market_stand', at: [4, 4] }, { prop: 'barrel', at: [-4, 3] }],
    cost: { timber: 40, glimmer: 20 },
    unlock: 'ch4-market',
    housing: 0,
    produce: { glimmer: 1 }, every: 10,
    blurb: 'Traffic turned into trade. +1 glimmer every 10 s.',
  },
  inn: {
    name: 'The Drowsy Drop',
    at: [30, -2], face: 'center',
    pieces: [{ prop: 'inn', at: [0, 0] }],
    cost: { timber: 80, stone: 50, glimmer: 30 },
    unlock: 'ch4-boss',
    housing: 6,
    effect: { manaRegen: 0.5 },
    blurb: 'An inn named, against his wishes, after Haru. Mana regenerates 50% faster.',
  },
  watchtower: {
    name: 'Watchtower',
    at: [27, 14], face: 'center',
    pieces: [{ prop: 'belltower', at: [0, 0] }],
    cost: { timber: 50, stone: 60 },
    unlock: 'ch5-tower',
    housing: 0,
    effect: { maxHp: 40 },
    blurb: 'Lyra\'s post. Maximum health +40.',
  },
  sanctum: {
    name: 'Form Sanctum',
    at: [10, -28], face: 'center',
    pieces: [{ prop: 'house_stone', at: [0, 0] }, { prop: 'torch', at: [-4, 3] }, { prop: 'torch', at: [4, 3] }],
    cost: { stone: 80, glimmer: 40 },
    unlock: 'ch5-sanctum',
    housing: 0,
    effect: { essence: 0.4, overheat: -0.4 },
    blurb: 'Vesper\'s craft. Forms hold 40% more essence and recover 40% faster.',
  },
}

export const BUILDING_ORDER = Object.keys(BUILDINGS)
