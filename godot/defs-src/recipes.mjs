// ---------------------------------------------------------------------------
// MARROWBORN — workshop recipes.
//
//   workshop:   "" for hand work at the camp stores, else a WORKSHOPS id
//   inputs:     item id -> units consumed per craft
//   outputs:    item id -> units produced per craft
//   work_hours: nominal hours at baseline effort (power 1, skill 0)
//   skill:      skill that earns XP for the craft
//   tool:       tool kind required ("" = bare hands)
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
export const WORKSHOPS = {
  sawpit: { name: 'Sawpit', model: 'sawpit', input_stacks: 2 },
};
