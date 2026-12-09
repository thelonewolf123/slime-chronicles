// ---------------------------------------------------------------------------
// MARROWBORN — asset budgets.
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
  log: { path: 'res://assets/models/props/log.glb', category: 'prop', max_tris: 250, anims: [], materials: ['Bark', 'Heartwood'] },
  plank_bundle: { path: 'res://assets/models/props/plank_bundle.glb', category: 'prop', max_tris: 300, anims: [], materials: ['Timber', 'Rope'] },
  berries_basket: { path: 'res://assets/models/props/berries_basket.glb', category: 'prop', max_tris: 900, anims: [], materials: ['Wicker', 'Berry', 'Leaf'] },
  crate: { path: 'res://assets/models/props/crate.glb', category: 'prop', max_tris: 400, anims: [], materials: ['Timber', 'TimberDark'] },
  stockpile_marker: { path: 'res://assets/models/props/stockpile_marker.glb', category: 'prop', max_tris: 300, anims: [], materials: ['Timber', 'Cloth', 'Rope'] },
  marrow_shard: { path: 'res://assets/models/props/marrow_shard.glb', category: 'prop', max_tris: 300, anims: [], materials: ['Marrow', 'Slate'] },
  goblin: {
    path: 'res://assets/models/characters/goblin.glb',
    category: 'creature',
    max_tris: 15000,
    anims: ['Idle', 'Walk', 'Run', 'Attack', 'HitReact', 'Death'],
    materials: [],
  },
  citizen_human: {
    path: 'res://assets/models/citizens/citizen_human.glb',
    category: 'citizen',
    max_tris: 6000,
    anims: ['Idle', 'Walk', 'Run', 'Work', 'Eat', 'Sleep', 'Talk', 'Death'],
    materials: ['Skin', 'Hair', 'Tunic'],
  },
  citizen_tollen: {
    path: 'res://assets/models/citizens/citizen_tollen.glb',
    category: 'citizen',
    max_tris: 6000,
    anims: ['Idle', 'Walk', 'Run', 'Work', 'Eat', 'Sleep', 'Talk', 'Death'],
    materials: ['Skin', 'Hair', 'Tunic'],
  },
  citizen_wed: {
    path: 'res://assets/models/citizens/citizen_wed.glb',
    category: 'citizen',
    max_tris: 6000,
    anims: ['Idle', 'Walk', 'Run', 'Work', 'Eat', 'Sleep', 'Talk', 'Death'],
    materials: ['Skin', 'Hair', 'Tunic'],
  },
}
