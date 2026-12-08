// ---------------------------------------------------------------------------
// Chapter 5: The Hollow Crown. Original story.
// Quest format: see story/index.js.
//
// The King wakes beneath Hollowhaven. Echo reveals what it is and why it
// chose an overworked man. Haru refuses the crown: the kingdom is a council.
// After the last quest, every plot stays open (free building).
// ---------------------------------------------------------------------------

export default {
  number: 5,
  title: 'The Hollow Crown',
  quests: [
    {
      id: 'ch5-tremor',
      title: 'Humming Ground',
      objective: 'Hurry home to Hollowhaven',
      type: 'reach', target: 'spawn', radius: 26, count: 1,
      grant: { timber: 40, stone: 60 },
      intro: [
        { speaker: 'Echo', text: 'Tremors under Hollowhaven. The pond is steaming at the edges. Go home.' },
      ],
      outro: [
        { speaker: 'Nettle', text: 'The ground\'s been humming since sundown. The goats won\'t go in the lodge. Goats know things.' },
        { speaker: 'Bram', text: 'I came as soon as I saw the ash stop. Haru, I owe you the quieter-night answer.' },
        { speaker: 'Bram', text: 'My grandmother didn\'t just sing about the Well. She worked in the King\'s kitchens as a girl. She said the Hall ate from every hill, and the hill folk starved politely.' },
        { speaker: 'Bram', text: 'She said when the King died, his mage sealed him under his own floor. And that one day a drop would come back up out of the Well to finish it.' },
        { speaker: 'Haru', text: 'And you didn\'t tell me because...?' },
        { speaker: 'Bram', text: 'Because you were happy building. I\'m old enough to know how rare that is.' },
        { speaker: 'Echo', text: 'Bram did not come alone. Emberfall sent two carts behind him: timber and cut stone.' },
      ],
    },
    {
      id: 'ch5-tower',
      title: 'The Watch',
      objective: 'Build the Watchtower (50 timber, 60 stone)',
      type: 'build', target: 'watchtower', count: 1,
      intro: [
        { speaker: 'Lyra', text: 'If something climbs out of the ground, I want to see it first. Build me a tower, Haru. I\'ll keep the watch.' },
      ],
      outro: [
        { speaker: 'Lyra', text: 'Captain Lyra of the Hollowhaven Watch. Kestrel would have laughed himself sick.' },
        { speaker: 'Echo', text: 'Watchtower complete. Your maximum health has increased.' },
      ],
    },
    {
      id: 'ch5-sanctum',
      title: 'Steady Shapes',
      objective: 'Build the Form Sanctum (80 stone, 40 glimmer)',
      type: 'build', target: 'sanctum', count: 1,
      intro: [
        { speaker: 'Echo', text: 'Vesper\'s knowledge is in you now. She knew how to steady a borrowed shape. A Sanctum would let your forms last longer and recover faster.' },
        { speaker: 'Haru', text: 'Then we build it. If I\'m going downstairs to argue with a dead king, I want every tool I\'ve got.' },
      ],
      outro: [
        { speaker: 'Echo', text: 'Sanctum complete. Every form holds more essence and recovers faster after it gives out.' },
      ],
    },
    {
      id: 'ch5-hollowed',
      title: 'Out of the Walls',
      objective: 'Drive the Hollowed out of Hollowhaven',
      type: 'kill', target: 'hollowed', count: 6,
      spawns: [{ type: 'hollowed', count: 7, at: 'spawn' }],
      intro: [
        { speaker: 'Pell', text: 'Haru! They\'re climbing out of the old walls!' },
        { speaker: 'Echo', text: 'Velmoor\'s courtiers. Hollowed. They have been under the floor as long as he has. Water undoes them.' },
      ],
      outro: [
        { speaker: 'Nettle', text: 'They were people once. They looked so hungry.' },
        { speaker: 'Haru', text: 'They were hungry for a very long time. Echo, where\'s the door?' },
        { speaker: 'Echo', text: 'The Well. West of the hollow, under the oldest stones.' },
      ],
    },
    {
      id: 'ch5-well',
      title: 'The Hollow Well',
      objective: 'Go down to the Hollow Well, west of Hollowhaven',
      type: 'reach', target: 'wellspring', radius: 24, count: 1,
      intro: [],
      outro: [
        { speaker: 'Echo', text: 'Haru. Before you go down. There is something I should have said at the pond.' },
        { speaker: 'Echo', text: 'I am not a skill. I am what the Well has left of a voice. When the King drank it down, I was the part that did not want to be kept.' },
        { speaker: 'Echo', text: 'I chose you because you knew what it was to be used up by something that never once said "enough". I thought you might know when to stop.' },
        { speaker: 'Haru', text: '...That\'s the nicest thing anyone\'s ever said about my overtime.' },
        { speaker: 'Hollow King', text: 'WHO... DIGS... IN MY FLOOR.' },
      ],
    },
    {
      id: 'ch5-king',
      title: 'The Hollow King',
      objective: 'Defeat Auden, the Hollow King',
      type: 'kill', target: 'hollowKing', count: 1,
      spawns: [{ type: 'hollowKing', count: 1, at: 'wellspring' }],
      form: 'hollowKing',
      grant: { timber: 100, stone: 100, glimmer: 60 },
      intro: [],
      outro: [
        { speaker: 'Hollow King', text: '...mine. The wind was mine. The grove. The flocks. The fire. The floor...' },
        { speaker: 'Haru', text: 'None of it was yours. You were just the one holding it when everyone else let go.' },
        { speaker: 'Hollow King', text: '...then who... holds it... now...' },
        { speaker: 'Haru', text: 'Nobody. Everybody. We\'ll work it out at a meeting. There will be minutes.' },
        { speaker: 'Echo', text: 'Form unlocked: [Hollow King]. Press 6. The strongest shape you will ever have. It feeds on you while you wear it.' },
        { speaker: 'Haru', text: 'Then I\'ll wear it rarely.' },
      ],
    },
    {
      id: 'ch5-council',
      title: 'No Crown',
      objective: 'Speak with Elder Bram in Hollowhaven (press F)',
      type: 'talk', target: 'bram', count: 1,
      intro: [],
      outro: [
        { speaker: 'Bram', text: 'The hill folk are saying you\'ll be king now. They\'ve started calling the hollow "the Slime\'s Seat".' },
        { speaker: 'Haru', text: 'Then let\'s stop them. No king, no seat. A council. Nettle for the herders, Marta for the workers, Lyra for the Watch, you for Emberfall.' },
        { speaker: 'Lyra', text: 'And you?' },
        { speaker: 'Haru', text: 'I\'ll schedule the deliveries. It\'s what I\'m good at.' },
        { speaker: 'Echo', text: 'The Well runs clear for the first time in three hundred years. Every plot in Hollowhaven is open. Keep building.' },
        { speaker: 'Echo', text: 'The story ends here. The kingdom doesn\'t.' },
      ],
    },
  ],
}
