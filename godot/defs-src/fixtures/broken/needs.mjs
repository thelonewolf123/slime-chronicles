// ---------------------------------------------------------------------------
// SLIME CHRONICLES — needs and temperament defs.
//
//   decay_per_day: how many points a need loses over a full day
//   critical:      value at or below which the need counts as critical
// ---------------------------------------------------------------------------

export const NEEDS = {
  food: { name: 'Food', decay_per_day: 60, critical: 15 },
  rest: { name: 'Rest', decay_per_day: 70, critical: 10 },
  safety: { name: 'Safety', decay_per_day: 0, critical: 20 },
  social: { name: 'Social', decay_per_day: 35, critical: 15 },
  purpose: { name: 'Purpose', decay_per_day: 25, critical: 10 },
};

export const TEMPERAMENT = ['diligence', 'boldness', 'warmth', 'curiosity', 'pride']
