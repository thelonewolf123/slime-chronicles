// ---------------------------------------------------------------------------
// Chapter 2: The Silent Sawmill. Original story.
// Quest format: see story/index.js.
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
        { speaker: 'Echo', text: 'The winds of Skyreach flow again. Emberfall has rung its bell three times. Translation: a celebration.' },
        { speaker: 'Haru', text: 'A party? For me? Nobody threw me a party in nine years of overtime.' },
      ],
      outro: [
        { speaker: 'Lyra', text: 'There\'s our hero! The whole village saw the clouds move again. Even the stable cat came out.' },
        { speaker: 'Lyra', text: 'But Elder Bram has been pacing by the fire all morning. Something\'s wrong.' },
      ],
    },
    {
      id: 'ch2-bram',
      title: 'Empty Carts',
      objective: 'Speak with Elder Bram (press F)',
      type: 'talk', target: 'bram', count: 1,
      intro: [],
      outro: [
        { speaker: 'Bram', text: 'Timberhold, the lumber camp by the northern lake, sends us timber every week. Three weeks now: no carts, no letters.' },
        { speaker: 'Bram', text: 'Without timber we cannot rebuild the granary before the frost. Will you take the Old North Road and see what has happened?' },
        { speaker: 'Lyra', text: 'I\'m coming too. Somebody has to stop you from eating the scenery.' },
      ],
    },
    {
      id: 'ch2-road',
      title: 'The Old North Road',
      objective: 'Follow the Old North Road west of the Mossy Hollow',
      type: 'reach', target: 'northRoad', radius: 26, count: 1,
      intro: [
        { speaker: 'Echo', text: 'Route plotted. The Old North Road begins north-west of the hollow where you first woke up.' },
      ],
      outro: [
        { speaker: 'Lyra', text: 'Cart tracks... and claw marks. Big ones. Fresh, too.' },
        { speaker: 'Echo', text: 'Thornwolf scent detected. A pack has claimed this road.' },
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
        { speaker: 'Haru', text: 'Four wolves. A month ago I was scared of a paper jam.' },
        { speaker: 'Lyra', text: 'The camp is just past the lake. Let\'s hope someone\'s still there.' },
      ],
    },
    {
      id: 'ch2-timberhold',
      title: 'Timberhold',
      objective: 'Reach the lumber camp of Timberhold',
      type: 'reach', target: 'timberhold', radius: 30, count: 1,
      intro: [],
      outro: [
        { speaker: 'Echo', text: 'Settlement detected. Population: eleven. Morale: very low.' },
        { speaker: 'Marta', text: 'Stop right there! ...A slime? Lyra, is this your doing?' },
      ],
    },
    {
      id: 'ch2-marta',
      title: 'The Foreman',
      objective: 'Talk to Marta (press F)',
      type: 'talk', target: 'marta', count: 1,
      intro: [],
      outro: [
        { speaker: 'Marta', text: 'Name\'s Marta. I run this camp. The saw stopped turning the day the Hollow Grove went quiet.' },
        { speaker: 'Marta', text: 'Our amberroot stones drive the saw. Something in the grove drank their light, and three of them rolled down to the lakeshore.' },
        { speaker: 'Marta', text: 'If that belly of yours really holds mana, bring their light back.' },
        { speaker: 'Echo', text: 'Analysis: amberroot stores nature mana. Devouring it will recharge the stones through you.' },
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
        { speaker: 'Echo', text: 'Nature mana integrated. Your body has learned to knit itself together. Maximum health increased.' },
        { speaker: 'Marta', text: 'Listen to that. The saw\'s humming again! Now, the grove. Whatever lives in there won\'t be happy you took its meal.' },
      ],
    },
    {
      id: 'ch2-grove',
      title: 'The Hollow Grove',
      objective: 'Enter the Hollow Grove south-west of Timberhold',
      type: 'reach', target: 'hollowGrove', radius: 30, count: 1,
      intro: [],
      outro: [
        { speaker: 'Rootmaw', text: 'SMALL... WET... THING. THE GROVE... IS... MY... TABLE.' },
        { speaker: 'Haru', text: 'Great. A giant boar with a monologue.' },
        { speaker: 'Echo', text: 'Rootmaw\'s hide is dry resin. Foxfire will burn straight through it.' },
      ],
    },
    {
      id: 'ch2-boss',
      title: 'Rootmaw',
      objective: 'Defeat Rootmaw, the grove devourer',
      type: 'kill', target: 'rootmaw', count: 1,
      spawns: [{ type: 'rootmaw', count: 1, at: 'hollowGrove' }],
      intro: [],
      outro: [
        { speaker: 'Echo', text: 'Corruption purged. The grove is breathing again.' },
        { speaker: 'Lyra', text: 'You set a forest monster on fire without burning down the forest. Bram owes you dinner.' },
        { speaker: 'Marta', text: 'Timberhold owes you more than that. The first cart leaves at dawn.' },
        { speaker: 'Haru', text: 'Two devourers in one week. Should I be worried that I have the most in common with the villains?' },
        { speaker: 'Echo', text: 'Chapter Two complete. Timber flows to Emberfall once more.' },
      ],
    },
  ],
}
