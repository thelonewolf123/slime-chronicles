// ---------------------------------------------------------------------------
// Story NPCs.
//
//   name       label above the head (also used in "[F] Talk to ...")
//   model      { url, height, tint } for CreatureModel
//   greet      clip(s) played while the player is close, then 'Idle'
//   line       what they say when talked to outside their quest
//   appears    [{ from: questId, at: placeKey, offset: [dx, dz], line? }, ...]
//              The NPC stands at the last entry whose quest has started;
//              before the first entry they are not in the world. An entry's
//              `line` replaces the default line while that entry is active.
// ---------------------------------------------------------------------------

const C = '/models/characters/'

export const NPCS = {
  lyra: {
    name: 'Lyra',
    label: '#ffc98a',
    model: { url: C + 'lyra.glb', height: 1.75 },
    greet: ['Wave', 'Idle'],
    line: { speaker: 'Lyra', text: 'If you\'re going to stare, at least tell me what you\'re thinking.' },
    appears: [
      { from: 'ambush', at: 'forestEdge', offset: [6, 4], line: { speaker: 'Lyra', text: 'Emberfall\'s east of here. Follow the smoke from the bell tower.' } },
      { from: 'village', at: 'village', offset: [-6, 8], line: { speaker: 'Lyra', text: 'Bram\'s by the fire. He pretends he isn\'t curious. He is.' } },
      { from: 'ch2-road', at: 'northRoad', offset: [5, -4], line: { speaker: 'Lyra', text: 'Stay off the ruts. The wolves follow the carts.' } },
      { from: 'ch2-timberhold', at: 'timberhold', offset: [-5, 6], line: { speaker: 'Lyra', text: 'Marta shouted at me when I was six. She still shouts at me. It\'s comforting.' } },
      { from: 'ch3-refugees', at: 'village', offset: [-6, 8], line: { speaker: 'Lyra', text: 'Nineteen people and most of their sheep. Emberfall\'s floor is full.' } },
      { from: 'ch3-fells', at: 'fells', offset: [6, -6], line: { speaker: 'Lyra', text: 'Kestrel\'s bow was found right about here.' } },
      { from: 'ch4-market', at: 'spawn', offset: [8, 12], line: { speaker: 'Lyra', text: 'I keep counting the roofs. There are more every time.' } },
      { from: 'ch4-fen', at: 'cinderfen', offset: [-6, 6], line: { speaker: 'Lyra', text: 'The water\'s warm. Nothing about that is right.' } },
      { from: 'ch5-tremor', at: 'spawn', offset: [8, 12], line: { speaker: 'Lyra', text: 'Whatever comes up out of the ground, the Watch sees it first.' } },
    ],
  },
  bram: {
    name: 'Elder Bram',
    label: '#e3d2ff',
    model: { url: C + 'bram.glb', height: 1.85 },
    greet: ['Spell1', 'Idle'],
    line: { speaker: 'Elder Bram', text: 'My grandmother sang about a drop that walked. I wish I\'d listened to the second verse.' },
    appears: [
      { from: 'awaken', at: 'village', offset: [0, -10] },
      { from: 'ch5-tremor', at: 'spawn', offset: [-5, 12], line: { speaker: 'Elder Bram', text: 'I haven\'t walked this far in years. Worth it, to see a town where there was only moss.' } },
    ],
  },
  marta: {
    name: 'Marta',
    label: '#ffb38a',
    // Same rigged adventurer as Lyra, recoloured: grey hair, rust work clothes.
    model: {
      url: C + 'lyra.glb',
      height: 1.72,
      tint: { Hair_Brown: '=#b9b2a4', LightGreen: '=#8a4b2c', Green: '=#4a2c1c', Brown_02: '=#3b3b44' },
    },
    greet: ['Wave', 'Idle'],
    line: { speaker: 'Marta', text: 'Keep clear of the saw blade, slime. It doesn\'t care what you\'re made of.' },
    appears: [
      { from: 'ch2-timberhold', at: 'timberhold', offset: [-2, -6] },
      { from: 'ch4-market', at: 'spawn', offset: [-16, 4], line: { speaker: 'Marta', text: 'Your sawyers cut green wood twice. I made them stack it in the rain. They won\'t do it again.' } },
    ],
  },
  nettle: {
    name: 'Nettle',
    label: '#c8e6a0',
    // Lyra's rig again: white hair, moss-green shawl, weathered brown boots.
    model: {
      url: C + 'lyra.glb',
      height: 1.58,
      tint: { Hair_Brown: '=#e6e1d6', LightGreen: '=#7f8f5e', Green: '=#4c5a36', Brown_02: '=#4a3a2a' },
    },
    greet: ['Idle'],
    line: { speaker: 'Nettle', text: 'Sheep don\'t care who\'s king. That\'s the most sensible thing about them.' },
    appears: [
      { from: 'ch3-refugees', at: 'village', offset: [10, 6], line: { speaker: 'Nettle', text: 'Kindness runs out of floor, slime. It always does.' } },
      { from: 'ch3-hearth', at: 'spawn', offset: [-12, 8], line: { speaker: 'Nettle', text: 'Pell\'s counting the stones in the old walls again. He\'s up to four hundred.' } },
    ],
  },
  pell: {
    name: 'Pell',
    label: '#ffe08a',
    model: {
      url: C + 'lyra.glb',
      height: 1.3,
      tint: { Hair_Brown: '=#d9a441', LightGreen: '=#6d8f4a', Green: '=#4b5f34', Brown_02: '=#5a4630' },
    },
    greet: ['Wave', 'Idle'],
    line: { speaker: 'Pell', text: 'When you eat something, does it taste like anything? Is that a rude question?' },
    appears: [
      { from: 'ch3-refugees', at: 'village', offset: [12, 8] },
      { from: 'ch3-hearth', at: 'spawn', offset: [-9, 10] },
      { from: 'ch4-ash', at: 'pond', offset: [-12, 10] },
      { from: 'ch4-fen', at: 'spawn', offset: [-9, 10] },
    ],
  },
}
