// ---------------------------------------------------------------------------
// Chapter 1 script. Original story.
//
// Quest types (progress is reported through useGame.getState().progress(type, target)):
//   reach   - player within `radius` of LANDMARKS[target]     (checked by Story.jsx)
//   devour  - press F on a devourable of kind `target`         (glowmoss, windcrystal)
//   kill    - enemy of kind `target` dies                      (mossback, thornwolf, warden)
//   talk    - press F next to NPC `target`                     (lyra, bram)
//
// `spawns` lists enemies that Enemies.jsx creates while this quest is active.
// `reward` unlocks a skill key in useGame.skills when the quest completes.
// Dialogue lines: { speaker, text }. Speaker 'Echo' is the slime's inner system voice.
// ---------------------------------------------------------------------------

export const SKILLS = {
  waterBolt: { name: 'Aqua Bolt', element: 'water', key: 'LMB', mana: 6, cooldown: 0.35, damage: 18, desc: 'Fire a pressurised water orb.' },
  flameBurst: { name: 'Foxfire Burst', element: 'fire', key: 'E', mana: 25, cooldown: 6, damage: 45, desc: 'Explode in a ring of fire around you.' },
  galeDash: { name: 'Gale Step', element: 'wind', key: 'Shift', mana: 12, cooldown: 1.2, damage: 0, desc: 'Dash on a gust of wind. Hold Space mid-air to glide.' },
  earthSpike: { name: 'Earthshatter', element: 'earth', key: 'Q', mana: 60, cooldown: 14, damage: 120, desc: 'Ultimate: stone spikes erupt in a wide area.' },
}

// Enemy element weaknesses take 2x damage
export const ENEMIES = {
  mossback: { name: 'Mossback Boar', hp: 50, damage: 8, speed: 5, weakness: 'fire', color: '#6f8f3a' },
  thornwolf: { name: 'Thornwolf', hp: 70, damage: 12, speed: 8, weakness: 'fire', color: '#4b3b5c' },
  warden: { name: 'Hollow Stone Warden', hp: 1800, damage: 30, speed: 3.5, weakness: 'water', color: '#7a7f8c', boss: true },
}

export const CHAPTER = {
  number: 1,
  title: 'A Single Drop of Rebirth',
  quests: [
    {
      id: 'awaken',
      title: 'Strange New Body',
      objective: 'Squish your way to the glimmering pond',
      type: 'reach', target: 'pond', radius: 14, count: 1,
      intro: [
        { speaker: '???', text: 'The last thing Haru Takeda remembered was the hum of the office printer at 2 a.m. ... and then, a very loud truck horn.' },
        { speaker: 'Echo', text: 'Confirmation: reincarnation complete. Individual "Haru Takeda" has been reconstructed as a Slime.' },
        { speaker: 'Haru', text: 'A... slime? I don\'t have hands. I don\'t have EYES. Why can I still see?!' },
        { speaker: 'Echo', text: 'I am Echo, your inner guidance skill. Your body perceives through magical resonance. Suggestion: move with W A S D. Drag the mouse to look around.' },
        { speaker: 'Echo', text: 'Moisture detected to the north-east. A slime body dries out. Proceed to the pond.' },
      ],
      outro: [
        { speaker: 'Haru', text: 'Oh, that\'s nice. Like a bath after a forty-hour week.' },
        { speaker: 'Echo', text: 'The moss around the pond is saturated with water mana. Your unique skill [Devour] can absorb it.' },
      ],
    },
    {
      id: 'glowmoss',
      title: 'You Are What You Eat',
      objective: 'Devour glowmoss around the pond (press F)',
      type: 'devour', target: 'glowmoss', count: 5,
      reward: 'waterBolt',
      intro: [
        { speaker: 'Echo', text: 'Approach the glowing moss and press F to Devour it.' },
      ],
      outro: [
        { speaker: 'Echo', text: 'Analysis complete. Water mana compressed. New skill acquired: [Aqua Bolt].' },
        { speaker: 'Echo', text: 'Click the left mouse button to fire. Enemies weak to Water take double damage.' },
        { speaker: 'Haru', text: 'I\'m a water gun now. A squishy, sentient water gun. Sure. Why not.' },
      ],
    },
    {
      id: 'boars',
      title: 'First Hunt',
      objective: 'Defeat Mossback Boars in the western meadow',
      type: 'kill', target: 'mossback', count: 3,
      spawns: [{ type: 'mossback', count: 4, at: 'meadow' }],
      intro: [
        { speaker: 'Echo', text: 'Hostile lifeforms detected in the meadow to the west: Mossback Boars. They are slow but sturdy.' },
        { speaker: 'Haru', text: 'Wait, a little blob of jelly is supposed to fight boars?' },
        { speaker: 'Echo', text: 'Affirmative. Defeated monsters release essence. Your body will grow stronger.' },
      ],
      outro: [
        { speaker: 'Echo', text: 'Essence absorbed. Maximum mana increased.' },
        { speaker: 'Echo', text: 'Alert: a distress signal of fire mana was detected near the Whisperwood to the east.' },
      ],
    },
    {
      id: 'ambush',
      title: 'Smoke in the Whisperwood',
      objective: 'Head to the edge of the Whisperwood',
      type: 'reach', target: 'forestEdge', radius: 30, count: 1,
      intro: [
        { speaker: 'Haru', text: 'Someone\'s in trouble? I may be a slime now, but I\'m not ignoring that.' },
      ],
      outro: [
        { speaker: 'Lyra', text: 'Thornwolves! Three of them... I can\'t hold them back much longer!' },
        { speaker: 'Lyra', text: 'Is that... a slime? Get out of here, little one, they\'ll eat you!' },
        { speaker: 'Haru', text: 'Funny, I was about to say the same thing to them.' },
      ],
    },
    {
      id: 'wolves',
      title: 'Thorns and Fangs',
      objective: 'Defeat the Thornwolves attacking the fox-folk scout',
      type: 'kill', target: 'thornwolf', count: 3,
      spawns: [{ type: 'thornwolf', count: 3, at: 'forestEdge' }],
      intro: [],
      outro: [
        { speaker: 'Lyra', text: '...You actually did it. A slime that fights with water magic. The elders won\'t believe me.' },
      ],
    },
    {
      id: 'lyra',
      title: 'An Unlikely Friend',
      objective: 'Talk to Lyra (press F)',
      type: 'talk', target: 'lyra', count: 1,
      reward: 'flameBurst',
      intro: [],
      outro: [
        { speaker: 'Lyra', text: 'I\'m Lyra, scout of Emberfall village. And you are...?' },
        { speaker: 'Haru', text: 'Haru. Formerly an office worker. Currently... this.' },
        { speaker: 'Lyra', text: 'Well, Haru, take this foxfire charm. Fox-folk carry them for luck. You can, um, eat it? I suppose?' },
        { speaker: 'Echo', text: 'Foxfire charm devoured. Fire mana analysed. New skill acquired: [Foxfire Burst]. Press E.' },
        { speaker: 'Lyra', text: 'You ATE it. Okay. Come to Emberfall, east of here. Elder Bram must hear about you.' },
      ],
    },
    {
      id: 'village',
      title: 'Emberfall',
      objective: 'Travel to Emberfall village in the east',
      type: 'reach', target: 'village', radius: 40, count: 1,
      intro: [],
      outro: [
        { speaker: 'Echo', text: 'Settlement detected. Population: thirty-two fox-folk. Hostility: none. Curiosity: extreme.' },
      ],
    },
    {
      id: 'bram',
      title: 'The Elder\'s Request',
      objective: 'Speak with Elder Bram (press F)',
      type: 'talk', target: 'bram', count: 1,
      intro: [],
      outro: [
        { speaker: 'Bram', text: 'A slime that speaks and wields two elements. The old songs told of such a thing... a "Drop of Rebirth".' },
        { speaker: 'Bram', text: 'For a moon now, the wind has died on Mount Skyreach. The Shrine\'s guardian, the Stone Warden, has gone hollow and mad.' },
        { speaker: 'Bram', text: 'Without the mountain winds our crops wither. Climb the southern trail, gather the scattered wind crystals, and calm the Warden.' },
        { speaker: 'Lyra', text: 'I\'ll be cheering for you from down here. Very loudly. From a safe distance.' },
      ],
    },
    {
      id: 'crystals',
      title: 'The Stilled Winds',
      objective: 'Devour the wind crystals on the Skyreach trail',
      type: 'devour', target: 'windcrystal', count: 3,
      reward: 'galeDash',
      intro: [
        { speaker: 'Echo', text: 'Three sources of wind mana detected on the mountain path to the south-west.' },
      ],
      outro: [
        { speaker: 'Echo', text: 'Wind mana integrated. New skill acquired: [Gale Step]. Press Shift to dash. Hold Space in the air to glide.' },
        { speaker: 'Haru', text: 'A flying slime. My old boss would never believe this.' },
      ],
    },
    {
      id: 'summit',
      title: 'Skyreach Shrine',
      objective: 'Reach the shrine at the summit of Mount Skyreach',
      type: 'reach', target: 'shrine', radius: 30, count: 1,
      intro: [],
      outro: [
        { speaker: 'Echo', text: 'Warning. Massive earth mana reaction. The guardian is awakening.' },
        { speaker: 'Warden', text: 'INTRUDER... THE WIND... IS... MINE...' },
        { speaker: 'Echo', text: 'The Warden\'s core is dry and cracked. Water magic will be highly effective.' },
      ],
    },
    {
      id: 'boss',
      title: 'The Hollow Warden',
      objective: 'Defeat the Hollow Stone Warden',
      type: 'kill', target: 'warden', count: 1,
      spawns: [{ type: 'warden', count: 1, at: 'shrine' }],
      reward: 'earthSpike',
      intro: [],
      outro: [
        { speaker: 'Echo', text: 'Guardian core stabilised. Devouring residual earth mana... New ultimate acquired: [Earthshatter]. Press Q.' },
        { speaker: 'Warden', text: '...The wind... returns. Thank you... small one. Watch... over... this land...' },
        { speaker: 'Haru', text: 'I came here as a burnt-out office worker. I think I\'m starting to like this world.' },
        { speaker: 'Echo', text: 'Chapter One complete. The winds of Skyreach blow again.' },
      ],
    },
  ],
}
