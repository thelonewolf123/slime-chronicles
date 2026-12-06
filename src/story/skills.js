// ---------------------------------------------------------------------------
// Player skills. A quest's `reward` names one of these keys.
// ---------------------------------------------------------------------------

export const SKILLS = {
  waterBolt: { name: 'Aqua Bolt', element: 'water', key: 'LMB', mana: 6, cooldown: 0.35, damage: 18, desc: 'Fire a pressurised water orb.' },
  flameBurst: { name: 'Foxfire Burst', element: 'fire', key: 'E', mana: 25, cooldown: 6, damage: 45, desc: 'Explode in a ring of fire around you.' },
  galeDash: { name: 'Gale Step', element: 'wind', key: 'Shift', mana: 12, cooldown: 1.2, damage: 0, desc: 'Dash on a gust of wind. Hold Space mid-air to glide.' },
  earthSpike: { name: 'Earthshatter', element: 'earth', key: 'Q', mana: 60, cooldown: 14, damage: 120, desc: 'Ultimate: stone spikes erupt in a wide area.' },
}
