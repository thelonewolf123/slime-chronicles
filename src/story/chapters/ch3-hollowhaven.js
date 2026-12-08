// ---------------------------------------------------------------------------
// Chapter 3: Hollowhaven. Original story.
// Quest format: see story/index.js.
//
// The kingdom is founded on old foundation stones in the hollow where Haru
// woke. The third guardian, Gloamfang, killed Lyra's brother; it is also the
// first guardian to say sorry. The pattern turns personal.
// ---------------------------------------------------------------------------

export default {
  number: 3,
  title: 'Hollowhaven',
  quests: [
    {
      id: 'ch3-refugees',
      title: 'Cooking Smoke',
      objective: 'Return to Emberfall',
      type: 'reach', target: 'village', radius: 32, count: 1,
      intro: [
        { speaker: 'Echo', text: 'Smoke over Emberfall. Not fire smoke. Cooking smoke, a lot of it. People are camping where nobody camps.' },
      ],
      outro: [
        { speaker: 'Lyra', text: 'They came in last night. Herders from the Greyfells. Nineteen of them, and most of their sheep.' },
        { speaker: 'Lyra', text: 'Bram\'s trying to find them room. There isn\'t any. The council\'s been arguing in the inn for four hours.' },
      ],
    },
    {
      id: 'ch3-nettle',
      title: 'Kindness Runs Out of Floor',
      objective: 'Talk to Nettle, the herders\' matriarch (press F)',
      type: 'talk', target: 'nettle', count: 1,
      intro: [],
      outro: [
        { speaker: 'Nettle', text: 'So you\'re the jelly that talks. I\'m Nettle. That\'s Pell behind my skirt, pretending he isn\'t staring.' },
        { speaker: 'Pell', text: 'I\'m not staring. Do you have a mouth? How do you talk without a mouth?' },
        { speaker: 'Haru', text: 'Honestly, Pell, I\'ve been afraid to ask.' },
        { speaker: 'Nettle', text: 'A wolf the size of a hay barn came down off the fells. Grey as dusk, quiet as a held breath. Gloamfang, my husband called it. It took the dogs and half the flock in one night.' },
        { speaker: 'Nettle', text: 'Emberfall\'s kind. But kindness runs out of floor. We need a place, not a favour.' },
      ],
    },
    {
      id: 'ch3-hollow',
      title: 'Nobody\'s Hollow',
      objective: 'Go back to the Mossy Hollow where you woke',
      type: 'reach', target: 'spawn', radius: 22, count: 1,
      intro: [
        { speaker: 'Haru', text: 'Echo. The hollow where I woke up. It\'s sheltered, there\'s a pond, and nobody lives there.' },
        { speaker: 'Echo', text: 'Nobody lives there now. There are foundation stones under the moss. Old ones. Laid in a ring.' },
        { speaker: 'Haru', text: '...You knew that already, didn\'t you.' },
        { speaker: 'Echo', text: 'I noticed it. I did not know what it meant. Go and look.' },
      ],
      outro: [
        { speaker: 'Echo', text: 'Cut stone, a hand\'s depth under the soil. Someone built here once, and built carefully.' },
        { speaker: 'Haru', text: 'Good drainage, out of the wind, fresh water, an hour from the road. Whoever picked this spot knew what they were doing.' },
        { speaker: 'Echo', text: 'You sound pleased.' },
        { speaker: 'Haru', text: 'I sound like a man who\'s finally been handed a project he actually wants.' },
      ],
    },
    {
      id: 'ch3-hearth',
      title: 'The Founding Hearth',
      objective: 'Light the old hearthstone in the hollow (press F at the glowing plot)',
      type: 'build', target: 'hearth', count: 1,
      grant: { timber: 40, stone: 10 },
      intro: [
        { speaker: 'Echo', text: 'A settlement begins with a fire people can gather at. The old hearthstone is still here, near the middle of the ring. Light it.' },
      ],
      outro: [
        { speaker: 'Echo', text: 'The hearth is lit. A place exists tonight that did not exist this morning. What will you call it?' },
        { speaker: 'Haru', text: 'Hollowhaven. It isn\'t clever. It\'s a hollow, and it should be a haven. Clever names are for people with time.' },
        { speaker: 'Echo', text: 'Hollowhaven. Recorded. Your timber, stone and glimmer are shown at the top right. Plots you can build on glow around the hollow.' },
        { speaker: 'Echo', text: 'Monsters you defeat leave essence behind. I can condense it into stone and timber-fibre. Technically, you are now a quarry.' },
        { speaker: 'Haru', text: 'I\'ve had worse job titles.' },
      ],
    },
    {
      id: 'ch3-lodge',
      title: 'A Roof First',
      objective: 'Build the Herders\' Lodge (40 timber)',
      type: 'build', target: 'lodge', count: 1,
      grant: { timber: 30, stone: 20 },
      intro: [
        { speaker: 'Echo', text: 'The first cart from Timberhold left forty planks by the road. Marta\'s note says: "Don\'t waste them on anything decorative."' },
      ],
      outro: [
        { speaker: 'Nettle', text: 'A roof. A real one, with the rain on the outside. Pell. Say thank you.' },
        { speaker: 'Pell', text: 'Thank you! How do you build things? Do you, like, spit out the planks?' },
        { speaker: 'Haru', text: '...Let\'s call it a trade secret.' },
      ],
    },
    {
      id: 'ch3-works',
      title: 'Tools That Bite',
      objective: 'Build the Stoneworks (30 timber, 40 stone). Defeat monsters for stone.',
      type: 'build', target: 'stoneworks', count: 1,
      intro: [
        { speaker: 'Nettle', text: 'Roofs keep out the rain. They don\'t keep out wolves. If that grey thing follows us down, we\'ll want spears.' },
        { speaker: 'Echo', text: 'A Stoneworks would arm the herders, and I could sharpen what you are. Every shape you take would strike harder.' },
        { speaker: 'Echo', text: 'A Quarry Yard and a Sawmill would also keep stone and timber coming while you are away. Their plots are open now.' },
      ],
      outro: [
        { speaker: 'Echo', text: 'Stoneworks complete. Every form now strikes fifteen percent harder.' },
        { speaker: 'Pell', text: 'Nana says the old stones here are "king\'s stones". She won\'t say what king.' },
        { speaker: 'Nettle', text: 'Because I don\'t know, Pell. Nobody\'s known for three hundred years. That\'s what makes it a story and not a history.' },
      ],
    },
    {
      id: 'ch3-fells',
      title: 'The Greyfells',
      objective: 'Climb to the Greyfell Downs in the north',
      type: 'reach', target: 'fells', radius: 34, count: 1,
      intro: [
        { speaker: 'Lyra', text: 'I\'m coming with you to the Greyfells. Don\'t argue.' },
        { speaker: 'Lyra', text: '...My brother Kestrel went up there two winters ago, tracking a grey wolf. We found his bow. Only his bow.' },
        { speaker: 'Haru', text: 'Lyra. The charm. The one I ate. That was his.' },
        { speaker: 'Lyra', text: 'I know. I gave it to you because you were going to need it more than a memory did. Let\'s go.' },
      ],
      outro: [
        { speaker: 'Echo', text: 'Frostfang tracks. Fresh. Five, maybe six. They are moving us the way herding dogs move sheep.' },
        { speaker: 'Lyra', text: 'Then let\'s not be sheep.' },
      ],
    },
    {
      id: 'ch3-frostfangs',
      title: 'Not Sheep',
      objective: 'Defeat the Frostfangs on the Greyfells',
      type: 'kill', target: 'frostfang', count: 5,
      spawns: [{ type: 'frostfang', count: 6, at: 'fells' }],
      intro: [
        { speaker: 'Echo', text: 'Their pelts shed water. Fire bites deeper. Try your borrowed shapes: number keys 1 to 3, or R to cycle.' },
      ],
      outro: [
        { speaker: 'Echo', text: 'Note: a borrowed shape wears out. Watch its essence. If it runs dry you are forced back into your own body, and that shape must rest before you can wear it again.' },
        { speaker: 'Lyra', text: 'The den\'s up the ridge, to the west. It\'s watching us. I can feel it watching us.' },
      ],
    },
    {
      id: 'ch3-den',
      title: 'The Tally',
      objective: 'Find Gloamfang\'s den on the western ridge',
      type: 'reach', target: 'gloamDen', radius: 30, count: 1,
      intro: [],
      outro: [
        { speaker: 'Gloamfang', text: '...the drop. The little poured thing. Kept things should not walk free.' },
        { speaker: 'Gloamfang', text: 'The herders\' flocks were the King\'s flocks. Everything on these fells was the King\'s. I only collect.' },
        { speaker: 'Echo', text: 'Its coat sheds water. It is weak to earth. The Warden\'s fists would reach it. Press 2.' },
      ],
    },
    {
      id: 'ch3-boss',
      title: 'Gloamfang',
      objective: 'Defeat Gloamfang, Tally of the Fells',
      type: 'kill', target: 'gloamfang', count: 1,
      spawns: [{ type: 'gloamfang', count: 1, at: 'gloamDen' }],
      form: 'gloamfang',
      grant: { timber: 40, glimmer: 30 },
      intro: [],
      outro: [
        { speaker: 'Gloamfang', text: '...I am so tired of collecting. Three hundred years of tally, for a king who never came to count.' },
        { speaker: 'Gloamfang', text: 'There was a boy. With a bow. He did not run. I am... sorry. Tell the fox I am sorry.' },
        { speaker: 'Lyra', text: '...It heard you. I heard you.' },
        { speaker: 'Echo', text: 'Form unlocked: [Gloamfang]. Press 4. Your fastest shape and your most fragile. It hunts. It does not hold a line.' },
        { speaker: 'Haru', text: 'Three guardians, and every one was told to keep something for a king. Echo, I think we\'re building on that king\'s floor.' },
        { speaker: 'Echo', text: 'Yes. I think we are.' },
      ],
    },
  ],
}
