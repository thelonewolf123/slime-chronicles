// ---------------------------------------------------------------------------
// Chapter 4: Ash That Falls Upward. Original story.
// Quest format: see story/index.js.
//
// The kingdom grows into a town that trades. The "villain" is the court mage
// who has held the dead King's hunger down for three centuries by poisoning
// the guardians, and every guardian Haru devoured was a lock he ate.
// ---------------------------------------------------------------------------

export default {
  number: 4,
  title: 'Ash That Falls Upward',
  quests: [
    {
      id: 'ch4-market',
      title: 'A Town That Trades',
      objective: 'Build a Market in Hollowhaven (40 timber, 20 glimmer)',
      type: 'build', target: 'market', count: 1,
      intro: [
        { speaker: 'Echo', text: 'Hollowhaven now holds nineteen herders, four Timberhold sawyers, two Emberfall cousins, and one very persistent goat.' },
        { speaker: 'Haru', text: 'People are arriving faster than roofs are going up. A town that only takes in and never trades out runs dry. We need a market.' },
        { speaker: 'Echo', text: 'Cottages are open to build as well. Every roof lets more people stay.' },
      ],
      outro: [
        { speaker: 'Marta', text: 'Market\'s open, and the first thing anybody sold was a carving of you. Badly done. They gave you teeth.' },
        { speaker: 'Haru', text: 'Marta? You came all the way from Timberhold?' },
        { speaker: 'Marta', text: 'Somebody has to make sure your sawyers aren\'t cutting green wood. And I wanted to see it. A town a slime built. You don\'t see that every day.' },
      ],
    },
    {
      id: 'ch4-ash',
      title: 'Falling Up',
      objective: 'Pell found something at the pond. Talk to him (press F)',
      type: 'talk', target: 'pell', count: 1,
      intro: [],
      outro: [
        { speaker: 'Pell', text: 'Look. It\'s ash, but it\'s falling up. Off the pond, every morning. It always drifts east.' },
        { speaker: 'Pell', text: 'Nana says ash that falls up means somebody\'s burning a promise.' },
        { speaker: 'Echo', text: 'Fire mana. Very old, very tightly woven. It is being pulled east, toward the Cinderfen.' },
        { speaker: 'Haru', text: 'Pulled. Like it\'s being collected.' },
        { speaker: 'Echo', text: 'Like the guardians collected.' },
      ],
    },
    {
      id: 'ch4-fen',
      title: 'The Cinderfen',
      objective: 'Follow the ash east to the Cinderfen',
      type: 'reach', target: 'cinderfen', radius: 32, count: 1,
      intro: [
        { speaker: 'Lyra', text: 'The Cinderfen. Nobody goes there. The water\'s warm and nothing grows except things that shouldn\'t.' },
      ],
      outro: [
        { speaker: 'Echo', text: 'Shellbacks. Water and fire skid off their plates. You will need weight to break them.' },
        { speaker: 'Haru', text: 'Weight. So, the Warden. Got it.' },
      ],
    },
    {
      id: 'ch4-shells',
      title: 'Weight',
      objective: 'Break the Shellbacks in the Cinderfen (try the Stone Warden form)',
      type: 'kill', target: 'shellback', count: 4,
      spawns: [{ type: 'shellback', count: 5, at: 'cinderfen' }],
      intro: [
        { speaker: 'Echo', text: 'Bolts and flame will barely scratch them. Press 2 for the Warden and use its fists. Its Quake Slam, on E, hits all of them at once.' },
      ],
      outro: [
        { speaker: 'Lyra', text: 'Did you just punch a turtle the size of a cart into the marsh?' },
        { speaker: 'Haru', text: 'I\'m as surprised as you are.' },
        { speaker: 'Echo', text: 'The ash is gathering at a tower on the eastern ridge. Things made of ash stand guard. Water undoes them. Fire only feeds them.' },
      ],
    },
    {
      id: 'ch4-sentinels',
      title: 'Ash Sentinels',
      objective: 'Break the Ash Sentinels guarding the Ashen Spire',
      type: 'kill', target: 'ashSentinel', count: 3,
      spawns: [{ type: 'ashSentinel', count: 3, at: 'ashSpire' }],
      intro: [],
      outro: [
        { speaker: 'Vesper', text: 'Stop. Please. You\'ve done enough damage for one lifetime. Possibly for three.' },
      ],
    },
    {
      id: 'ch4-spire',
      title: 'The Last Mage',
      objective: 'Climb to the Ashen Spire',
      type: 'reach', target: 'ashSpire', radius: 20, count: 1,
      intro: [],
      outro: [
        { speaker: 'Vesper', text: 'I am Vesper. I was court mage of Velmoor when Velmoor had a court. That was three hundred and twelve years ago.' },
        { speaker: 'Vesper', text: 'The King was Auden. He wanted to keep everything. The wind, the grove, the flocks. When he died, he did not stop wanting.' },
        { speaker: 'Vesper', text: 'So I bound his hunger into the guardians. Spread it thin. Kept him asleep under his own floor. And every guardian you devour, slime, is a lock you have eaten.' },
        { speaker: 'Haru', text: '...You poisoned them. For three hundred years.' },
        { speaker: 'Vesper', text: 'I held a door shut for three hundred years. Don\'t you dare call it poison. Show me you can hold it better, or let me take that body apart and rebuild the lock.' },
      ],
    },
    {
      id: 'ch4-boss',
      title: 'Vesper',
      objective: 'Defeat Vesper, Last Mage of Velmoor',
      type: 'kill', target: 'vesper', count: 1,
      spawns: [{ type: 'vesper', count: 1, at: 'ashSpire' }],
      form: 'vesper',
      grant: { timber: 60, stone: 40 },
      intro: [],
      outro: [
        { speaker: 'Vesper', text: '...Good. You\'re strong enough. I wasn\'t sure. I\'m so tired, Haru. I didn\'t choose to stay this long. I just kept not being finished.' },
        { speaker: 'Vesper', text: 'Take my shape. You\'ll need to throw fire the way I learned to. And go home. He wakes under your hearth.' },
        { speaker: 'Haru', text: 'I don\'t want to wear you.' },
        { speaker: 'Vesper', text: 'Nobody wants to wear the person who came before them. That\'s how you know you should listen.' },
        { speaker: 'Echo', text: 'Form unlocked: [Vesper]. Press 5. Her lances pierce through a whole line, and every cast spends essence. Count your shots.' },
        { speaker: 'Echo', text: 'The ash has stopped rising. Something under Hollowhaven has stopped holding its breath.' },
      ],
    },
  ],
}
