// ---------------------------------------------------------------------------
// MARROWBORN — peoples and the slice cast (NAMING_BIBLE §4, §13).
//
// Each citizen:
//   name         display name
//   people       key in PEOPLES
//   role         short role label
//   age          years
//   arrives      "start" | "conditional"
//   temperament  the five axes from needs.mjs, each 0..1
//   skills       skill id -> level 0..SKILL_MAX
//   line         one-sentence greeting in their voice
// ---------------------------------------------------------------------------

export const PEOPLES = {
  human: { model: 'citizen_human', speed: 1.4 },
  tollen: { model: 'citizen_tollen', speed: 1.2 },
  wed: { model: 'citizen_wed', speed: 1.3 },
  marrowkin: { model: 'goblin', speed: 1.6 },
};

export const CITIZENS = {
  maeve: {
    name: 'Maeve Corran',
    people: 'human',
    role: 'Refugee leader',
    age: 38,
    arrives: 'start',
    temperament: { diligence: 0.70, boldness: 0.85, warmth: 0.65, curiosity: 0.50, pride: 0.90 },
    skills: { teaching: 5, hauling: 3 },
    line: "We didn't walk this far to turn back now — get the fire built and the walls up.",
  },
  bek: {
    name: 'Bek Durrow',
    people: 'tollen',
    role: 'Digger; irrigation specialist',
    age: 41,
    arrives: 'start',
    temperament: { diligence: 0.90, boldness: 0.60, warmth: 0.55, curiosity: 0.90, pride: 0.40 },
    skills: { digging: 9, engineering: 6, masonry: 4 },
    line: "Give me a line and a level and I'll put the river where it belongs.",
  },
  dunna: {
    name: 'Dunna Durrow',
    people: 'tollen',
    role: 'Hauler',
    age: 33,
    arrives: 'start',
    temperament: { diligence: 0.80, boldness: 0.50, warmth: 0.50, curiosity: 0.40, pride: 0.50 },
    skills: { hauling: 8, digging: 4 },
    line: "Point at the load, then step aside; I'll have it stacked before you blink.",
  },
  ottilie: {
    name: 'Ottilie Fenn',
    people: 'human',
    role: 'Farmer',
    age: 29,
    arrives: 'start',
    temperament: { diligence: 0.80, boldness: 0.45, warmth: 0.70, curiosity: 0.50, pride: 0.40 },
    skills: { farming: 8, hauling: 4 },
    line: 'Nothing grows unless someone kneels in the dirt and asks it to.',
  },
  harl: {
    name: 'Harl Fenn',
    people: 'human',
    role: 'Youth',
    age: 15,
    arrives: 'start',
    temperament: { diligence: 0.25, boldness: 0.60, warmth: 0.60, curiosity: 0.85, pride: 0.35 },
    skills: { hauling: 2, felling: 3, crafting: 3 },
    line: "Has anyone looked behind that ridge? No? Then I'm going.",
  },
  sabine: {
    name: 'Sabine Roke',
    people: 'human',
    role: 'Carpenter',
    age: 34,
    arrives: 'start',
    temperament: { diligence: 0.75, boldness: 0.55, warmth: 0.50, curiosity: 0.60, pride: 0.50 },
    skills: { carpentry: 8, crafting: 6 },
    line: 'Wood tells you what it wants to be; you only have to listen.',
  },
  jory: {
    name: 'Old Jory',
    people: 'human',
    role: 'Woodcutter',
    age: 61,
    arrives: 'start',
    temperament: { diligence: 0.70, boldness: 0.40, warmth: 0.50, curiosity: 0.45, pride: 0.60 },
    skills: { felling: 9, hauling: 4 },
    line: 'Stand clear of the trunk when she goes, and mind the widow-makers.',
  },
  nessa: {
    name: 'Nessa Quill',
    people: 'human',
    role: 'Scribe',
    age: 24,
    arrives: 'start',
    temperament: { diligence: 0.60, boldness: 0.35, warmth: 0.45, curiosity: 0.90, pride: 0.35 },
    skills: { scholarship: 7, teaching: 3 },
    line: "I'll write it down as it happens, so the ledger remembers what we did.",
  },
  ysmay: {
    name: 'Ysmay of the Lichenward',
    people: 'wed',
    role: 'Healer and elder',
    age: 70,
    arrives: 'start',
    temperament: { diligence: 0.70, boldness: 0.50, warmth: 0.95, curiosity: 0.60, pride: 0.50 },
    skills: { healing: 10, teaching: 4 },
    line: 'Sit by the fire, child, and let me see that hand.',
  },
  cal: {
    name: 'Cal Breaker',
    people: 'human',
    role: 'Guard',
    age: 27,
    arrives: 'start',
    temperament: { diligence: 0.65, boldness: 0.90, warmth: 0.55, curiosity: 0.40, pride: 0.60 },
    skills: { combat: 8, hauling: 3 },
    line: "Nothing gets past me tonight; you all sleep, I'll keep watch.",
  },
  ama: {
    name: 'Ama Tull',
    people: 'human',
    role: 'Cook and preserver',
    age: 52,
    arrives: 'start',
    temperament: { diligence: 0.85, boldness: 0.40, warmth: 0.80, curiosity: 0.50, pride: 0.45 },
    skills: { cooking: 9, farming: 3 },
    line: "There's a pot on the coals and enough for everyone, so come eat.",
  },
  fennick: {
    name: 'Fennick',
    people: 'marrowkin',
    role: 'Scavenger',
    age: 19,
    arrives: 'conditional',
    temperament: { diligence: 0.50, boldness: 0.70, warmth: 0.45, curiosity: 0.85, pride: 0.30 },
    skills: { hauling: 3, digging: 4, crafting: 4 },
    line: 'You leave scraps out, I take scraps away — good trade, yes?',
  },
};
