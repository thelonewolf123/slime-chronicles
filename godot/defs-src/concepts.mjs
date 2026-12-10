// ---------------------------------------------------------------------------
// MARROWBORN — concepts (M6 knowledge). See docs/specs/m6-engineering.md.
//
// A concept is an idea Wren half-remembers. It becomes a buildable design only
// when a specialist accepts it, an experiment proves it, and someone holds it.
// ---------------------------------------------------------------------------

export const CONCEPTS = {
  concept_sawpit: {
    name: 'Sawpit',
    summary: 'Two sawyers, one above and one below a log on trestles over a pit, rip it into planks.',
    field: 'construction',
    fidelity: 0.9,
    // Worked out on the road before the slice begins: Sabine already holds it.
    trigger: 'start',
    specialist: { skill: 'carpentry', min: 4 },
    start_holders: ['clara'],
    grants: ['sawpit'],
  },
  concept_irrigation: {
    name: 'Irrigation',
    summary: 'Water can be led downhill along a gentle fall from the brook to the fields, through a gate that sets the flow.',
    field: 'hydraulics',
    fidelity: 0.8,
    trigger: 'drought_wilt',
    specialist: { skill: 'engineering', min: 4 },
    requirements: {
      text: 'A test line from the brook intake down to a field, falling gently all the way. Stone and planks for the lining and headgate. Diggers with picks.',
      materials: { stone: 6, plank: 10 },
      labour: 2,
      tool: 'pick',
    },
    experiment: {
      design: 'test_channel',
      test_days: 3,
      pass_gain: 15,
      failure_modes: {
        too_shallow: { finding: 'steeper_fall', text: 'The water barely moved, stood in the ditch and silted it up. The line needs a steeper fall.' },
        too_steep: { finding: 'gentler_slope', text: 'The water ran too fast and tore the bed out. The line needs a gentler slope.' },
        gate_leaks: { finding: 'better_joinery', text: 'The headgate leaked around its boards and the channel never filled. A carpenter should fit the gate.' },
        poor_layout: { finding: 'contour_staking', text: 'The channel wandered off its line and spilled. Stake it more carefully along the contour.' },
      },
    },
    grants: ['channel'],
    village_trust: 'trusted',   // the village must trust Ethan this far (VillageSystem tiers)
  },
  concept_lift_wheel: {
    name: 'Lift-wheel',
    summary: 'A wheel of buckets, turned by the current, could raise brook water to terraces above the channel.',
    field: 'hydraulics',
    fidelity: 0.0,
    // Invented by a citizen, not remembered by Wren (GDD 8.5).
    trigger: 'proposal',
    specialist: { skill: 'engineering', min: 6 },
    proposal: { from_design: 'channel', min_curiosity: 0.8, after_days: 2 },
    grants: [],
    village_trust: 'kin',
  },
}

export const FINDING_NAMES = {
  steeper_fall: 'Give the line a steeper fall',
  gentler_slope: 'Give the line a gentler slope',
  better_joinery: 'A carpenter fits the headgate',
  contour_staking: 'Stake along the contour',
}
