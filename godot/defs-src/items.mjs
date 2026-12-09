// ---------------------------------------------------------------------------
// MARROWBORN — item definitions.
//
//   category: material · food · seed · tool · fluid
//   stack:    max units per stack (integer)
//   bulk:     space units taken by a single item
//   weight:   kilograms per single item
//   spoil_days: days until spoiled, 0 = never
//   nutrition: food only, restores this much Food need
//   tool:     { kind, power, durability, skill } for tool items only
//   model:    optional asset id (defs-src/assets.mjs) used to show the item in the world
// ---------------------------------------------------------------------------

export const ITEMS = {
  log: { name: 'Log', category: 'material', stack: 4, bulk: 3, weight: 60, spoil_days: 0, tags: ['wood', 'building'], model: 'log' },
  plank: { name: 'Plank', category: 'material', stack: 20, bulk: 0.4, weight: 8, spoil_days: 0, tags: ['wood', 'building'], model: 'plank_bundle' },
  firewood: { name: 'Firewood', category: 'material', stack: 20, bulk: 0.3, weight: 4, spoil_days: 0, tags: ['fuel'], model: 'log' },
  stone: { name: 'Stone', category: 'material', stack: 10, bulk: 0.5, weight: 25, spoil_days: 0, tags: ['building'], model: 'stone_block' },
  thatch: { name: 'Thatch Bundle', category: 'material', stack: 20, bulk: 0.3, weight: 3, spoil_days: 0, tags: ['building'], model: 'thatch_bundle' },

  marrow_shard: { name: 'Marrow Shard', category: 'material', stack: 20, bulk: 0.1, weight: 1, spoil_days: 0, tags: ['marrow'], model: 'marrow_shard' },

  berries: { name: 'Berries', category: 'food', stack: 30, bulk: 0.05, weight: 0.2, spoil_days: 3, tags: ['raw'], nutrition: 6, model: 'berries_basket' },
  root: { name: 'Wild Root', category: 'food', stack: 30, bulk: 0.08, weight: 0.3, spoil_days: 8, tags: ['raw'], nutrition: 8, model: 'root_pile' },
  raw_meat: { name: 'Raw Meat', category: 'food', stack: 10, bulk: 0.2, weight: 2, spoil_days: 2, tags: ['raw'], nutrition: 10, model: 'raw_meat' },
  cooked_meal: { name: 'Cooked Meal', category: 'food', stack: 10, bulk: 0.1, weight: 0.8, spoil_days: 3, tags: ['meal'], nutrition: 30, model: 'cooked_meal' },
  dried_meat: { name: 'Dried Meat', category: 'food', stack: 20, bulk: 0.1, weight: 0.6, spoil_days: 40, tags: ['preserved'], nutrition: 14, model: 'dried_meat' },
  grain: { name: 'Grain', category: 'food', stack: 50, bulk: 0.05, weight: 0.5, spoil_days: 120, tags: ['raw'], nutrition: 5, model: 'grain_sack' },

  seed_grain: { name: 'Seed Grain', category: 'seed', stack: 50, bulk: 0.05, weight: 0.5, spoil_days: 0, tags: ['seed'], model: 'seed_pouch' },
  water_bucket: { name: 'Bucket of Water', category: 'fluid', stack: 1, bulk: 0.5, weight: 10, spoil_days: 0, tags: ['water'], model: 'water_bucket' },

  axe_iron: { name: 'Iron Axe', category: 'tool', stack: 1, bulk: 0.4, weight: 2.5, spoil_days: 0, tags: ['tool'], tool: { kind: 'axe', power: 1.0, durability: 400, skill: 'felling' } },
  axe_stone: { name: 'Stone Axe', category: 'tool', stack: 1, bulk: 0.4, weight: 2, spoil_days: 0, tags: ['tool', 'crude'], tool: { kind: 'axe', power: 0.6, durability: 120, skill: 'felling' } },
  pick_iron: { name: 'Iron Pick', category: 'tool', stack: 1, bulk: 0.4, weight: 3, spoil_days: 0, tags: ['tool'], tool: { kind: 'pick', power: 1.0, durability: 400, skill: 'masonry' } },
  hoe_iron: { name: 'Iron Hoe', category: 'tool', stack: 1, bulk: 0.4, weight: 2, spoil_days: 0, tags: ['tool'], tool: { kind: 'hoe', power: 1.0, durability: 500, skill: 'farming' }, model: 'hoe_iron' },
  saw_iron: { name: 'Iron Saw', category: 'tool', stack: 1, bulk: 0.4, weight: 1.5, spoil_days: 0, tags: ['tool'], tool: { kind: 'saw', power: 1.0, durability: 600, skill: 'carpentry' } },
};
