// ---------------------------------------------------------------------------
// Story NPCs.
//
//   name       label above the head (also used in "[F] Talk to ...")
//   model      { url, height, tint } for CreatureModel
//   greet      clip(s) played while the player is close, then 'Idle'
//   line       what they say when talked to outside their quest
//   appears    [{ from: questId, at: placeKey, offset: [dx, dz] }, ...]
//              The NPC stands at the last entry whose quest has started;
//              before the first entry they are not in the world.
// ---------------------------------------------------------------------------

const C = '/models/characters/'

export const NPCS = {
  lyra: {
    name: 'Lyra',
    label: '#ffc98a',
    model: { url: C + 'lyra.glb', height: 1.75 },
    greet: ['Wave', 'Idle'],
    line: { speaker: 'Lyra', text: 'Emberfall is just east of here!' },
    appears: [
      { from: 'ambush', at: 'forestEdge', offset: [6, 4] },
      { from: 'village', at: 'village', offset: [-6, 8] },
      { from: 'ch2-road', at: 'northRoad', offset: [5, -4] },
      { from: 'ch2-timberhold', at: 'timberhold', offset: [-5, 6] },
    ],
  },
  bram: {
    name: 'Elder Bram',
    label: '#e3d2ff',
    model: { url: C + 'bram.glb', height: 1.85 },
    greet: ['Spell1', 'Idle'],
    line: { speaker: 'Elder Bram', text: 'The winds of Skyreach must return...' },
    appears: [{ from: 'awaken', at: 'village', offset: [0, -10] }],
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
    appears: [{ from: 'ch2-timberhold', at: 'timberhold', offset: [-2, -6] }],
  },
}
