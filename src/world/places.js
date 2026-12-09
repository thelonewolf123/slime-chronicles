// ---------------------------------------------------------------------------
// Named places in the world. This is the one table to edit to grow the map.
//
//   at       [x, z] world position of the centre
//   icon     minimap marker: 'house' (settlement) or 'shrine'; omit for none
//   name     label shown on the minimap next to its icon
//   flatten  { r, h }  level the terrain to height `h` inside radius `r`
//            (h: 'auto' keeps the natural height at the centre)
//   clear    radius kept free of trees, rocks and ambient monsters
//   forest   radius forced to forest biome (dense trees)
//   carve    { r, depth } dig a basin (water fills anything below WATER_LEVEL)
//
// Flattening is applied in the order the places are listed here.
// Quests, NPCs, spawns and settlements all refer to places by their key.
// ---------------------------------------------------------------------------

export const PLACES = {
  // --- God's Heir, Act I (STORY.md). The camp is the old 'spawn' clearing. ---
  spawn: { name: 'The Camp', at: [0, 0], flatten: { r: 45, h: 3 }, clear: 42, icon: 'house' },
  sinkhole: { name: 'The Sinkhole', at: [50, 20], clear: 16 },
  sinkholeMouth: { name: 'Sinkhole Mouth', at: [60, 23] },
  riverbed: { name: 'The Dry Riverbed', at: [70, 62], clear: 14 },
  crossing: { name: 'Refugee Crossing', at: [62, 128], clear: 22 },
  terraces: { name: 'The Old Terraces', at: [-26, -22] },
  waterTrace: { name: 'Damp Stones', at: [49, -104], clear: 10 },
  dam: { name: "Stoneback's Dam", at: [55, -168], clear: 30, icon: 'shrine' },
  // --- legacy places: kept as plain wilderness (tests and the nav grid use them) ---
  pond: { name: 'Stagnant Pool', at: [38, -34], flatten: { r: 45, h: 2 }, carve: { r: 13, depth: 5 }, clear: 18 },
  meadow: { name: 'Boar Meadow', at: [-40, 55] },
  forestEdge: { name: 'Whisperwood', at: [150, -110], forest: 90 },
  village: { name: 'Emberfall', at: [260, 40], flatten: { r: 55, h: 6 }, clear: 50 },
  trailhead: { name: 'Skyreach Trail', at: [40, -230] },
  shrine: { name: 'Skyreach Shrine', at: [-230, -330], flatten: { r: 38, h: 102 }, clear: 40 },
  northRoad: { name: 'Old North Road', at: [-120, 120] },
  timberhold: { name: 'Timberhold', at: [-250, 150], flatten: { r: 50, h: 2.5 }, clear: 44 },
  hollowGrove: { name: 'Hollow Grove', at: [-330, 40], forest: 60 },
  fells: { name: 'Greyfell Downs', at: [40, 290] },
  gloamDen: { name: 'Gloamfang\'s Den', at: [-60, 340], flatten: { r: 40, h: 'auto' }, clear: 34 },
  cinderfen: { name: 'Cinderfen', at: [295, -225] },
  ashSpire: { name: 'Ashen Spire', at: [340, -130], flatten: { r: 34, h: 'auto' }, clear: 30 },
  wellspring: { name: 'The Hollow Well', at: [-70, -80], flatten: { r: 34, h: 'auto' }, clear: 30 },
}

/** Back-compat shorthand: key -> [x, z] */
export const LANDMARKS = Object.fromEntries(Object.entries(PLACES).map(([k, p]) => [k, p.at]))

/** World position of `place` plus a local offset [dx, dz]. */
export function placePos(place, offset = [0, 0]) {
  const p = PLACES[place]
  if (!p) throw new Error(`Unknown place "${place}"`)
  return [p.at[0] + offset[0], p.at[1] + offset[1]]
}

/** Places that must stay free of props / ambient monsters: [[x, z], radius][] */
export const CLEARINGS = Object.values(PLACES)
  .filter((p) => p.clear)
  .map((p) => [p.at, p.clear])
