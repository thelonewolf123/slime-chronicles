// ---------------------------------------------------------------------------
// Chapter 2: The Silent Sawmill. Original story.
// Quest format: see story/index.js.
//
// The second guardian confirms the pattern (a hall that ate from the land),
// and the chapter ends on the seed of the kingdom: people with nowhere to go.
// ---------------------------------------------------------------------------

export default {
  number: 2,
  title: 'The Silent Sawmill',
  quests: [
    {
      id: 'ch2-bells',
      title: 'Bells of Emberfall',
      objective: 'Return to Emberfall',
      type: 'reach', target: 'village', radius: 32, count: 1,
      intro: [
        { speaker: 'Echo', text: 'The wind is back on Skyreach. Emberfall rang its bell three times this morning. By their custom, that is a celebration.' },
        { speaker: 'Haru', text: 'Nobody\'s ever rung a bell for me. I once got a mug that said "Team Player".' },
      ],
      outro: [
        { speaker: 'Lyra', text: 'There he is! The clouds moved again. Even the stable cat came out to look.' },
        { speaker: 'Lyra', text: 'Bram hasn\'t come out, though. He\'s been staring at the fire since dawn. Something about the carts.' },
      ],
    },
    {
      id: 'ch2-bram',
      title: 'Empty Carts',
      objective: 'Speak with Elder Bram (press F)',
      type: 'talk', target: 'bram', count: 1,
      intro: [],
      outro: [
        { speaker: 'Bram', text: 'Timberhold, the lumber camp on the northern lake, sends us a cart of timber every week. It has been three weeks. No carts. No letters.' },
        { speaker: 'Haru', text: 'Three missed deliveries and no notice? Where I come from that isn\'t a delay. That\'s an emergency.' },
        { speaker: 'Bram', text: 'Without timber the granary roof won\'t be mended before the frost. Take the Old North Road and find out why.' },
        { speaker: 'Lyra', text: 'I\'m coming. Somebody has to stop you eating the scenery. Also, I know the road.' },
      ],
    },
    {
      id: 'ch2-road',
      title: 'The Old North Road',
      objective: 'Follow the Old North Road west of the Mossy Hollow',
      type: 'reach', target: 'northRoad', radius: 26, count: 1,
      intro: [
        { speaker: 'Echo', text: 'The Old North Road starts north-west of the hollow where you woke.' },
      ],
      outro: [
        { speaker: 'Lyra', text: 'Cart ruts. And claw marks over the ruts. These carts never made it.' },
        { speaker: 'Echo', text: 'Thornwolf scent, some of it old and some of it very new. A pack is living on this road.' },
        { speaker: 'Lyra', text: 'Thornwolves don\'t come this far south. Something pushed them.' },
      ],
    },
    {
      id: 'ch2-wolves',
      title: 'Road Pack',
      objective: 'Drive off the Thornwolves on the North Road',
      type: 'kill', target: 'thornwolf', count: 4,
      spawns: [{ type: 'thornwolf', count: 5, at: 'northRoad' }],
      intro: [],
      outro: [
        { speaker: 'Haru', text: 'A month ago a printer jam made me cry in a stairwell.' },
        { speaker: 'Lyra', text: '...You\'re telling me what a printer is someday.' },
        { speaker: 'Lyra', text: 'Timberhold\'s just past the lake. Come on.' },
      ],
    },
    {
      id: 'ch2-timberhold',
      title: 'Timberhold',
      objective: 'Reach the lumber camp of Timberhold',
      type: 'reach', target: 'timberhold', radius: 30, count: 1,
      intro: [],
      outro: [
        { speaker: 'Echo', text: 'Eleven people. They have stopped cutting. The saw is cold.' },
        { speaker: 'Marta', text: 'That\'s far enough. Lyra, why is there a puddle following you? Why is the puddle looking at me?' },
      ],
    },
    {
      id: 'ch2-marta',
      title: 'The Foreman',
      objective: 'Talk to Marta (press F)',
      type: 'talk', target: 'marta', count: 1,
      intro: [],
      outro: [
        { speaker: 'Marta', text: 'Marta. I run this camp. When the camp runs, which it doesn\'t.' },
        { speaker: 'Marta', text: 'Our saw runs on amberroot, the old stones that soak up sunlight. Three weeks ago the Hollow Grove went quiet, and the stones went dark the same night.' },
        { speaker: 'Marta', text: 'Three of them rolled down to the lakeshore like something kicked them out of the way. I don\'t need a sermon. I need light in those stones.' },
        { speaker: 'Echo', text: 'Amberroot stores nature mana. If you devour it, you can carry the charge back through yourself.' },
        { speaker: 'Haru', text: 'So I\'m a battery now. Fine. I\'ve been worse. I\'ve been middle management.' },
      ],
    },
    {
      id: 'ch2-amber',
      title: 'Amberroot',
      objective: 'Devour the dimmed amberroot stones around the lake',
      type: 'devour', target: 'amberroot', count: 3,
      bonus: { maxHp: 30 },
      intro: [],
      outro: [
        { speaker: 'Echo', text: 'Nature mana integrated. Your body has learned to knit itself back together. Maximum health increased.' },
        { speaker: 'Marta', text: 'Listen to that. That\'s the saw. Three weeks of nothing, and now that.' },
        { speaker: 'Marta', text: 'Now go and look in the grove. Whatever drank our stones won\'t be happy you took its dinner.' },
      ],
    },
    {
      id: 'ch2-grove',
      title: 'The Hollow Grove',
      objective: 'Enter the Hollow Grove south-west of Timberhold',
      type: 'reach', target: 'hollowGrove', radius: 30, count: 1,
      intro: [],
      outro: [
        { speaker: 'Rootmaw', text: 'SMALL... WET... THING. THE GROVE... IS SET... FOR THE KING\'S... TABLE.' },
        { speaker: 'Haru', text: 'The king again. Echo?' },
        { speaker: 'Echo', text: 'Two guardians, one king. Its hide is dried resin. Fire will catch.' },
      ],
    },
    {
      id: 'ch2-boss',
      title: 'Rootmaw',
      objective: 'Defeat Rootmaw, the grove devourer',
      type: 'kill', target: 'rootmaw', count: 1,
      spawns: [{ type: 'rootmaw', count: 1, at: 'hollowGrove' }],
      form: 'rootmaw',
      intro: [],
      outro: [
        { speaker: 'Rootmaw', text: '...lighter. The hunger was never mine. They fed it into me, like water into a ditch.' },
        { speaker: 'Rootmaw', text: 'The King\'s Hall ate from this grove for a hundred years. Then the Hall fell... and the hunger had nowhere to go but us.' },
        { speaker: 'Echo', text: 'Corruption purged. Form unlocked: [Rootmaw]. Press 3. It charges like a falling tree, and turns like one too.' },
        { speaker: 'Lyra', text: 'They keep saying "the King". Emberfall\'s never had a king. Nobody round here has.' },
        { speaker: 'Marta', text: 'Somebody did. You don\'t build a hall that eats a forest for fun.' },
        { speaker: 'Marta', text: 'First cart leaves at dawn. And slime, there are herders on the road down from the Greyfells. Wolves ran them out. Emberfall\'s already full. Think on it.' },
        { speaker: 'Haru', text: 'People with nowhere to go, and a hollow with nobody in it. Huh.' },
      ],
    },
  ],
}
