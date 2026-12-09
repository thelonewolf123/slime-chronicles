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
  axe_iron: { path: 'res://assets/models/props/axe_iron.glb', category: 'prop', max_tris: 200, anims: [], materials: ['Timber', 'Iron'] },
  pick_iron: { path: 'res://assets/models/props/pick_iron.glb', category: 'prop', max_tris: 200, anims: [], materials: ['Timber', 'Iron'] },
  saw_iron: { path: 'res://assets/models/props/saw_iron.glb', category: 'prop', max_tris: 250, anims: [], materials: ['Timber', 'Iron'] },
  brakewood_tree: { path: 'res://assets/models/nature/brakewood_tree.glb', category: 'nature', max_tris: 1500, anims: [], materials: ['Bark', 'Leaf'] },
  brakewood_stump: { path: 'res://assets/models/nature/brakewood_stump.glb', category: 'nature', max_tris: 300, anims: [], materials: ['Bark', 'Heartwood'] },
  brakewood_sapling: { path: 'res://assets/models/nature/brakewood_sapling.glb', category: 'nature', max_tris: 300, anims: [], materials: ['Bark', 'Leaf'] },
  outcrop: { path: 'res://assets/models/nature/outcrop.glb', category: 'nature', max_tris: 600, anims: [], materials: ['Stone', 'StoneDark'] },
  sawpit: { path: 'res://assets/models/buildings/sawpit.glb', category: 'building', max_tris: 2000, anims: [], materials: ['Timber', 'Iron'] },
  // M4 construction kit: cumulative stages, then the finished building.
  hearth_s0: { path: 'res://assets/models/buildings/hearth_s0.glb', category: 'building', max_tris: 700, anims: [], materials: ['Timber', 'Stone'] },
  hearth: { path: 'res://assets/models/buildings/hearth.glb', category: 'building', max_tris: 1000, anims: [], materials: ['Timber', 'Stone'] },
  lean_to_s0: { path: 'res://assets/models/buildings/lean_to_s0.glb', category: 'building', max_tris: 700, anims: [], materials: ['Timber', 'Rope'] },
  lean_to: { path: 'res://assets/models/buildings/lean_to.glb', category: 'building', max_tris: 900, anims: [], materials: ['Timber', 'Rope'] },
  longhouse_s0: { path: 'res://assets/models/buildings/longhouse_s0.glb', category: 'building', max_tris: 900, anims: [], materials: ['Timber', 'Stone'] },
  longhouse_s1: { path: 'res://assets/models/buildings/longhouse_s1.glb', category: 'building', max_tris: 1200, anims: [], materials: ['Timber', 'Stone'] },
  longhouse_s2: { path: 'res://assets/models/buildings/longhouse_s2.glb', category: 'building', max_tris: 2400, anims: [], materials: ['Timber', 'Stone'] },
  longhouse_s3: { path: 'res://assets/models/buildings/longhouse_s3.glb', category: 'building', max_tris: 2400, anims: [], materials: ['Timber', 'Stone'] },
  longhouse: { path: 'res://assets/models/buildings/longhouse.glb', category: 'building', max_tris: 5000, anims: [], materials: ['Timber', 'Thatch'] },
  storage_shed_s0: { path: 'res://assets/models/buildings/storage_shed_s0.glb', category: 'building', max_tris: 700, anims: [], materials: ['Timber', 'TimberDark'] },
  storage_shed_s1: { path: 'res://assets/models/buildings/storage_shed_s1.glb', category: 'building', max_tris: 1200, anims: [], materials: ['Timber', 'TimberDark'] },
  storage_shed: { path: 'res://assets/models/buildings/storage_shed.glb', category: 'building', max_tris: 2500, anims: [], materials: ['Timber', 'TimberDark'] },
  drying_rack_s0: { path: 'res://assets/models/buildings/drying_rack_s0.glb', category: 'building', max_tris: 500, anims: [], materials: ['Timber', 'Rope'] },
  drying_rack: { path: 'res://assets/models/buildings/drying_rack.glb', category: 'building', max_tris: 700, anims: [], materials: ['Timber', 'Cloth'] },
  sawpit_s0: { path: 'res://assets/models/buildings/sawpit_s0.glb', category: 'building', max_tris: 600, anims: [], materials: ['Timber', 'Soil'] },
  scaffold: { path: 'res://assets/models/buildings/scaffold.glb', category: 'building', max_tris: 400, anims: [], materials: ['Timber', 'Rope'] },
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
