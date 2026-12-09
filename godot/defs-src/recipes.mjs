// ---------------------------------------------------------------------------
// MARROWBORN — workshop recipes.
//
//   workshop:   "" for hand work at the camp stores, else a WORKSHOPS id
//   inputs:     item id -> units consumed per craft
//   outputs:    item id -> units produced per craft
//   work_hours: nominal hours at baseline effort (power 1, skill 0)
//   skill:      skill that earns XP for the craft
//   tool:       tool kind required ("" = bare hands)
//   passive_hours: optional; after the work the inputs cure this long on the
//                  workshop (drying) before the outputs appear
// ---------------------------------------------------------------------------

export const RECIPES = {
  sawpit_planks: {
    workshop: 'sawpit',
    inputs: { log: 1 },
    outputs: { plank: 6, firewood: 2 },
    work_hours: 2,
    skill: 'carpentry',
    tool: 'saw',
  },
  cook_meal: {
    workshop: 'hearth',
    inputs: { grain: 2, root: 1 },
    outputs: { cooked_meal: 3 },
    work_hours: 1,
    skill: 'cooking',
    tool: '',
  },
  cook_stew: {
    workshop: 'hearth',
    inputs: { grain: 2, raw_meat: 1 },
    outputs: { cooked_meal: 4 },
    work_hours: 1,
    skill: 'cooking',
    tool: '',
  },
  dry_meat: {
    workshop: 'drying_rack',
    inputs: { raw_meat: 2 },
    outputs: { dried_meat: 2 },
    work_hours: 0.2,
    passive_hours: 24,   // hangs on the rack this long before the output appears
    skill: 'cooking',
    tool: '',
  },
  split_firewood: {
    workshop: '',
    inputs: { log: 1 },
    outputs: { firewood: 6 },
    work_hours: 1,
    skill: 'felling',
    tool: 'axe',
  },
};

//   name:         label shown to the player
//   model:        asset id (defs-src/assets.mjs) used to render the workshop
//   input_stacks: stacks the input container can hold
//   orders:       item id -> keep this many stockpiled (work stops above it)
//   racks:        optional; batches that can cure at once (passive recipes)
export const WORKSHOPS = {
  sawpit: { name: 'Sawpit', model: 'sawpit', input_stacks: 2, orders: { plank: 60 } },
  hearth: { name: 'Hearth', model: 'hearth', input_stacks: 3, orders: { cooked_meal: 15 } },
  drying_rack: { name: 'Drying Rack', model: 'drying_rack', input_stacks: 2, orders: { dried_meat: 999 }, racks: 4 },
};
