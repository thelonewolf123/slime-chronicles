// ---------------------------------------------------------------------------
// MARROWBORN — building designs (M4 construction).
//
//   name:          label shown to the player
//   footprint:     [w, d] in metres, centred on the site position
//   known:         "start" (M4) or a concept id (M6)
//   stages:        built in order; materials are item id -> whole units
//   provides:      beds, storage_stacks, workshop, hearth, drying
//   decay_per_day: condition points per game day (0 = no decay)
//   model_stages:  one asset id per stage plus the finished building
//   legacy:        legacy story buildings only (plot offset, art style)
//
// M4 note: there is no thatch source until M5 fields, so both the lean-to roof
// and the longhouse thatch stage use planks instead of thatch.
// ---------------------------------------------------------------------------

// Legacy cost keys convert with Game.LEGACY_ITEMS.
const LEGACY_ITEMS = {
  wood: 'plank',
  stone: 'stone',
  food: 'dried_meat',   // preserved: a stage's food must not rot before delivery
  essence: 'marrow_shard',
}

// Literal copy of the legacy story building table (data/story/story.json):
// cost / plot / size / style. The alias "sawmill" is not a design; it resolves
// to the slice sawpit below.
const LEGACY_BUILDINGS = {
  lodge: { name: 'Burrow Lodge', plot: [-14, 8], cost: { wood: 20 }, size: [8, 6], style: 'house' },
  quarry: { name: 'Quarry', plot: [18, -12], cost: { wood: 20 }, size: [7, 7], style: 'quarry' },
  garden: { name: 'Moss Gardens', plot: [-16, -10], cost: { wood: 10, stone: 5 }, size: [9, 7], style: 'farm' },
  cottages: { name: 'Cottages', plot: [-6, 20], cost: { wood: 30, stone: 15 }, size: [10, 6], style: 'house' },
  den: { name: 'Pack Den', plot: [8, 24], cost: { wood: 20, stone: 20, food: 15 }, size: [8, 8], style: 'den' },
  market: { name: 'Market Square', plot: [4, -22], cost: { wood: 40, stone: 30, food: 20 }, size: [12, 8], style: 'market' },
  watchtower: { name: 'Watchtower', plot: [-24, -24], cost: { wood: 35, stone: 40 }, size: [5, 5], style: 'tower' },
  sanctum: { name: 'Well Sanctum', plot: [26, 26], cost: { stone: 60, essence: 30 }, size: [9, 9], style: 'sanctum' },
}

// Frame takes 60% of the converted cost, Finish the remaining 40%. Both round
// up and keep at least one of every item that appears.
function splitCost(cost, fraction) {
  const out = {}
  for (const [key, units] of Object.entries(cost)) {
    const item = LEGACY_ITEMS[key]
    if (!item) continue
    out[item] = (out[item] || 0) + Math.max(1, Math.ceil(units * fraction))
  }
  return out
}

function legacyStage(name, materials) {
  const units = Object.values(materials).reduce((sum, n) => sum + n, 0)
  return {
    name,
    materials,
    work_hours: Math.max(1, units / 10),
    skill: 'carpentry',
  }
}

function legacyDesign(building) {
  return {
    name: building.name,
    footprint: building.size,
    known: 'start',
    stages: [
      legacyStage('Frame', splitCost(building.cost, 0.6)),
      legacyStage('Finish', splitCost(building.cost, 0.4)),
    ],
    provides: {},
    decay_per_day: 0,
    model_stages: ['scaffold', 'scaffold', `legacy_${building.style}`],
    legacy: { plot: building.plot, style: building.style },
  }
}

export const DESIGNS = {
  // --- M4 slice designs ------------------------------------------------------
  hearth: {
    name: 'Hearth',
    footprint: [2, 2],
    known: 'start',
    stages: [
      { name: 'Ring of stones', materials: { stone: 8 }, work_hours: 1, skill: 'masonry' },
      { name: 'Firebed', materials: { firewood: 6 }, work_hours: 0.5, skill: 'masonry' },
    ],
    provides: { hearth: true, workshop: 'hearth' },
    decay_per_day: 0.5,
    model_stages: ['hearth_s0', 'hearth_s0', 'hearth'],
  },
  lean_to: {
    name: 'Lean-to',
    footprint: [4, 3],
    known: 'start',
    stages: [
      { name: 'Frame', materials: { log: 2 }, work_hours: 1.5, skill: 'carpentry' },
      { name: 'Roof', materials: { plank: 8 }, work_hours: 1.5, skill: 'carpentry' },
    ],
    provides: { beds: 2 },
    decay_per_day: 1.0,
    model_stages: ['lean_to_s0', 'lean_to_s0', 'lean_to'],
  },
  longhouse: {
    name: 'Longhouse',
    footprint: [9, 6],
    known: 'start',
    stages: [
      { name: 'Footings', materials: { stone: 10 }, work_hours: 3, skill: 'masonry' },
      { name: 'Frame', materials: { log: 6 }, work_hours: 4, skill: 'carpentry' },
      { name: 'Walls', materials: { plank: 24 }, work_hours: 5, skill: 'carpentry' },
      { name: 'Roof frame', materials: { plank: 12 }, work_hours: 3, skill: 'carpentry' },
      // M4: thatch is not available yet, so the roof is boarded with planks.
      { name: 'Thatch', materials: { plank: 10 }, work_hours: 3, skill: 'carpentry' },
    ],
    provides: { beds: 8 },
    decay_per_day: 0.8,
    model_stages: [
      'longhouse_s0',
      'longhouse_s1',
      'longhouse_s2',
      'longhouse_s3',
      'longhouse_s3',
      'longhouse',
    ],
  },
  storage_shed: {
    name: 'Storage Shed',
    footprint: [5, 4],
    known: 'start',
    stages: [
      { name: 'Floor', materials: { plank: 10 }, work_hours: 2, skill: 'carpentry' },
      { name: 'Walls', materials: { plank: 14 }, work_hours: 2.5, skill: 'carpentry' },
      { name: 'Roof', materials: { plank: 8 }, work_hours: 2, skill: 'carpentry' },
    ],
    provides: { storage_stacks: 30 },
    decay_per_day: 0.6,
    model_stages: ['storage_shed_s0', 'storage_shed_s0', 'storage_shed_s1', 'storage_shed'],
  },
  drying_rack: {
    name: 'Drying Rack',
    footprint: [3, 2],
    known: 'start',
    stages: [
      { name: 'Posts', materials: { log: 2 }, work_hours: 1, skill: 'carpentry' },
      { name: 'Rails', materials: { plank: 4 }, work_hours: 0.5, skill: 'carpentry' },
    ],
    provides: { drying: true, workshop: 'drying_rack' },
    decay_per_day: 1.0,
    model_stages: ['drying_rack_s0', 'drying_rack_s0', 'drying_rack'],
  },
  sawpit: {
    name: 'Sawpit',
    footprint: [5, 4],
    known: 'concept_sawpit',
    stages: [
      { name: 'Pit', materials: { stone: 4 }, work_hours: 2, skill: 'digging' },
      { name: 'Trestles', materials: { log: 2, plank: 4 }, work_hours: 2, skill: 'carpentry' },
    ],
    provides: { workshop: 'sawpit' },
    decay_per_day: 0.5,
    model_stages: ['sawpit_s0', 'sawpit_s0', 'sawpit'],
  },

  // --- M6 irrigation: line designs, staked by two end points -----------------
  test_channel: {
    name: 'Test channel',
    footprint: [12, 1.4],          // nominal; the staked length replaces footprint[0]
    line: { min: 6, max: 30, width: 1.4 },
    intake: true,                  // starts at the brook with a headgate
    experiment: 'concept_irrigation',
    known: 'concept_irrigation',
    stages: [
      { name: 'Dig', materials: {}, work_hours: 2, skill: 'digging' },
      { name: 'Lining', materials: { plank: 6 }, work_hours: 1, skill: 'carpentry' },
      { name: 'Headgate', materials: { stone: 6, plank: 4 }, work_hours: 1, skill: 'masonry' },
    ],
    provides: {},
    decay_per_day: 0,
    model_stages: ['channel_stakes', 'channel_trench', 'channel_lined', 'channel_lined'],
  },
  channel: {
    name: 'Channel',
    footprint: [10, 1.2],
    line: { min: 4, max: 24, width: 1.2 },
    known: 'concept_irrigation',
    stages: [
      { name: 'Dig', materials: {}, work_hours: 1.5, skill: 'digging' },
      { name: 'Lining', materials: { plank: 4 }, work_hours: 0.75, skill: 'carpentry' },
    ],
    provides: {},
    decay_per_day: 0,
    model_stages: ['channel_stakes', 'channel_trench', 'channel_lined'],
  },

  // --- legacy story buildings (two-stage, converted costs) -------------------
  ...Object.fromEntries(
    Object.entries(LEGACY_BUILDINGS).map(([id, building]) => [id, legacyDesign(building)]),
  ),
}

// The story quest target "sawmill" is the M3 camp sawpit design.
export const DESIGN_ALIASES = { sawmill: 'sawpit' }
