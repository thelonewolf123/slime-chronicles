// ---------------------------------------------------------------------------
// Chapter 1: A Single Drop of Rebirth. Original story.
// Quest format: see story/index.js.
//
// Throughline planted here: the body was "poured" for Haru (by what?), the
// guardians were told to "keep" things for a king nobody remembers.
// ---------------------------------------------------------------------------

export default {
  number: 1,
  title: 'A Single Drop of Rebirth',
  quests: [
    {
      id: 'awaken',
      title: 'Strange New Body',
      objective: 'Squish your way to the glimmering pond',
      type: 'reach', target: 'pond', radius: 14, count: 1,
      intro: [
        { speaker: '???', text: 'Haru Takeda\'s last shift ended at 2:14 a.m., with a delivery schedule half-finished on his screen and a truck horn that went on far too long.' },
        { speaker: 'Echo', text: 'Reconstruction complete. Welcome back, Haru Takeda.' },
        { speaker: 'Haru', text: 'Back? Back where? Why is everything so tall? Why am I so... round?' },
        { speaker: 'Echo', text: 'You are a slime. Roughly four litres. You see through mana instead of eyes, which is why you can still see.' },
        { speaker: 'Haru', text: 'Okay. Okay. And you are?' },
        { speaker: 'Echo', text: 'Echo. A voice that came with the body. I will answer what I can. Move with W A S D. Drag the mouse to look around.' },
        { speaker: 'Echo', text: 'Your body is drying out. There is water to the north-east.' },
      ],
      outro: [
        { speaker: 'Haru', text: 'Oh. Oh, that\'s good. First time in six years my shoulders don\'t hurt. I don\'t have shoulders. Still counts.' },
        { speaker: 'Echo', text: 'The moss on this bank glows because it is soaked in water mana. You can take it in. The word for what you do is [Devour].' },
        { speaker: 'Haru', text: 'What I do. Echo, whose body was this before me?' },
        { speaker: 'Echo', text: '...Nobody\'s. It was poured for you.' },
      ],
    },
    {
      id: 'glowmoss',
      title: 'You Are What You Eat',
      objective: 'Devour glowmoss around the pond (press F)',
      type: 'devour', target: 'glowmoss', count: 5,
      reward: 'waterBolt',
      intro: [
        { speaker: 'Echo', text: 'Get close to the glowing moss and press F.' },
        { speaker: 'Haru', text: 'Poured. By who? You can\'t just say "poured" and move on.' },
        { speaker: 'Echo', text: 'I can, when I do not know the answer. Eat first. Questions keep.' },
      ],
      outro: [
        { speaker: 'Echo', text: 'Water mana compressed. You can fire it now: [Aqua Bolt]. Left mouse button.' },
        { speaker: 'Haru', text: 'Six years of spreadsheets and I come back as a water pistol.' },
        { speaker: 'Echo', text: 'The bolt goes where you look. Creatures weak to water take double damage. Some creatures shrug it off. Watch for that.' },
      ],
    },
    {
      id: 'boars',
      title: 'First Hunt',
      objective: 'Defeat Mossback Boars in the western meadow',
      type: 'kill', target: 'mossback', count: 3,
      spawns: [{ type: 'mossback', count: 4, at: 'meadow' }],
      intro: [
        { speaker: 'Echo', text: 'Mossback boars in the meadow to the west. Territorial, slow to turn, and they will charge.' },
        { speaker: 'Haru', text: 'Shouldn\'t we just... leave them alone?' },
        { speaker: 'Echo', text: 'They have been eating that meadow down to the roots for a month. Something is wrong with this land\'s mana, and they are starving because of it.' },
      ],
      outro: [
        { speaker: 'Echo', text: 'Their essence is yours now. Your mana pool has grown.' },
        { speaker: 'Haru', text: 'That felt less like hunting and more like cleaning up after somebody.' },
        { speaker: 'Echo', text: 'It may have been. A signal to the east: fire mana, used in short, frightened bursts. Someone is fighting near the Whisperwood.' },
      ],
    },
    {
      id: 'ambush',
      title: 'Smoke in the Whisperwood',
      objective: 'Head to the edge of the Whisperwood',
      type: 'reach', target: 'forestEdge', radius: 30, count: 1,
      intro: [
        { speaker: 'Haru', text: 'Frightened bursts. I can\'t not go, can I.' },
        { speaker: 'Echo', text: 'You could. You will not. I am starting to understand you.' },
      ],
      outro: [
        { speaker: 'Lyra', text: 'Stay back! There are three of them and I\'ve got two arrows and... is that a slime?' },
        { speaker: 'Lyra', text: 'Go! Shoo! They\'ll swallow you whole!' },
        { speaker: 'Haru', text: 'Funny. I\'ve been told I\'m the one who does the swallowing.' },
      ],
    },
    {
      id: 'wolves',
      title: 'Thorns and Fangs',
      objective: 'Defeat the Thornwolves attacking the scout',
      type: 'kill', target: 'thornwolf', count: 3,
      spawns: [{ type: 'thornwolf', count: 3, at: 'forestEdge' }],
      intro: [],
      outro: [
        { speaker: 'Lyra', text: '...You fought them off. A puddle fought them off. I need to sit down.' },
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
        { speaker: 'Lyra', text: 'Lyra. Scout for Emberfall. Officially I was tracking boars. Unofficially I froze when the wolves came. So... thank you.' },
        { speaker: 'Haru', text: 'Haru. I used to schedule deliveries for a warehouse. Now I\'m this.' },
        { speaker: 'Lyra', text: 'I understood about half of that. Here. A foxfire charm. My brother carved it. It\'s supposed to keep you safe.' },
        { speaker: 'Lyra', text: '...And you\'re eating it. Of course you are.' },
        { speaker: 'Echo', text: 'Fire mana analysed. New skill: [Foxfire Burst]. Press E.' },
        { speaker: 'Haru', text: 'I\'m sorry. I didn\'t mean to. It just sort of... went in.' },
        { speaker: 'Lyra', text: 'He\'d have laughed. Come to Emberfall, east of here. Elder Bram collects strange things. You\'d be the strangest.' },
      ],
    },
    {
      id: 'village',
      title: 'Emberfall',
      objective: 'Travel to Emberfall village in the east',
      type: 'reach', target: 'village', radius: 40, count: 1,
      intro: [],
      outro: [
        { speaker: 'Echo', text: 'Emberfall. Thirty-two fox-folk, one bell tower, a granary with a cracked roof. They are watching you from behind every door.' },
        { speaker: 'Haru', text: 'Fair. If a talking jelly rolled into my apartment block, I\'d hide too.' },
      ],
    },
    {
      id: 'bram',
      title: 'The Elder\'s Request',
      objective: 'Speak with Elder Bram (press F)',
      type: 'talk', target: 'bram', count: 1,
      intro: [],
      outro: [
        { speaker: 'Bram', text: 'Lyra says you ate her brother\'s charm. She also says you saved her life. I\'ll weigh those evenly.' },
        { speaker: 'Bram', text: 'My grandmother sang about a drop poured from the Well that would walk on its own. I took it for a lullaby.' },
        { speaker: 'Haru', text: 'Echo said this body was poured. Poured from what?' },
        { speaker: 'Bram', text: '...That\'s a question for a quieter night. Here\'s a louder one. The wind on Mount Skyreach has stopped, and our crops need it.' },
        { speaker: 'Bram', text: 'The Stone Warden has guarded the shrine up there longer than Emberfall has existed. Now it throws rocks at anyone who climbs.' },
        { speaker: 'Bram', text: 'Gather the wind crystals on the southern trail. Then go and ask the Warden, politely, what has gone wrong.' },
      ],
    },
    {
      id: 'crystals',
      title: 'The Stilled Winds',
      objective: 'Devour the wind crystals on the Skyreach trail',
      type: 'devour', target: 'windcrystal', count: 3,
      reward: 'galeDash',
      intro: [
        { speaker: 'Echo', text: 'Three wind crystals on the trail to the south-west. They fell from the shrine. The mountain is shedding them.' },
      ],
      outro: [
        { speaker: 'Echo', text: 'Wind mana integrated: [Gale Step]. Shift to dash. Hold Space in the air to glide.' },
        { speaker: 'Haru', text: 'I can fly. Badly. Slowly. Mostly downward. But still.' },
      ],
    },
    {
      id: 'summit',
      title: 'Skyreach Shrine',
      objective: 'Reach the shrine at the summit of Mount Skyreach',
      type: 'reach', target: 'shrine', radius: 30, count: 1,
      intro: [],
      outro: [
        { speaker: 'Echo', text: 'Earth mana reaction. Very large. It knows we are here.' },
        { speaker: 'Warden', text: 'THE WIND... IS KEPT. THE KING... SAID... KEEP IT.' },
        { speaker: 'Haru', text: 'There\'s a king? Bram didn\'t say anything about a king.' },
        { speaker: 'Echo', text: 'Bram may not know. Its core is cracked and dry. Water will reach it.' },
      ],
    },
    {
      id: 'boss',
      title: 'The Hollow Warden',
      objective: 'Defeat the Hollow Stone Warden',
      type: 'kill', target: 'warden', count: 1,
      spawns: [{ type: 'warden', count: 1, at: 'shrine' }],
      reward: 'earthSpike',
      form: 'warden',
      intro: [],
      outro: [
        { speaker: 'Warden', text: '...small one. You drank the hunger out of me. It is... quiet now.' },
        { speaker: 'Warden', text: 'We were set to guard the wind. For everyone. Then he asked us to keep it. For him.' },
        { speaker: 'Echo', text: 'Core devoured. Earth mana surging: [Earthshatter]. Press Q.' },
        { speaker: 'Echo', text: 'And something else. The Warden\'s shape is recorded in you. Form unlocked: [Stone Warden]. Press 2 to wear it, 1 to come back.' },
        { speaker: 'Echo', text: 'A borrowed shape has limits. It tires, it cannot do what a slime can, and changing takes a moment. Switch with care.' },
        { speaker: 'Haru', text: 'Echo. Who is "he"?' },
        { speaker: 'Echo', text: 'I do not know yet. I would like to.' },
      ],
    },
  ],
}
