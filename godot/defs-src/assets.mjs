// ---------------------------------------------------------------------------
// SLIME CHRONICLES — asset budgets.
//
//   path:      res:// path of the exported .glb
//   category:  prop · creature · citizen · building · nature
//   max_tris:  triangle budget for the whole model
//   anims:     animation names the model must provide
//   materials: material names the model must use
// ---------------------------------------------------------------------------

export const ASSETS = {
  stone_block: {
    path: 'res://assets/models/props/stone_block.glb',
    category: 'prop',
    max_tris: 300,
    anims: [],
    materials: ['Stone', 'StoneDark'],
  },
  goblin: {
    path: 'res://assets/models/characters/goblin.glb',
    category: 'creature',
    max_tris: 15000,
    anims: ['Idle', 'Walk', 'Run', 'Attack', 'HitReact', 'Death'],
    materials: [],
  },
}
