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
//   essential    story character: knocked down, never killed (CrimeSystem)
// ---------------------------------------------------------------------------

export const PEOPLES = {
  human: { model: 'citizen_human', speed: 1.4 },
  tollen: { model: 'citizen_tollen', speed: 1.2 },
  wed: { model: 'citizen_wed', speed: 1.3 },
  marrowkin: { model: 'goblin', speed: 1.6 },
};

export const CITIZENS = {
  mira: {
    name: "Mira",
    people: "human",
    role: "Refugee leader",
    age: 42,
    arrives: "start",
    temperament: {"diligence": 0.7, "boldness": 0.85, "warmth": 0.65, "curiosity": 0.5, "pride": 0.9},
    skills: {"teaching": 5, "hauling": 3},
    line: "We didn't walk this far to starve in a dry valley. Fire first, then walls.",
    essential: true,
  },
  garth: {
    name: "Garth",
    people: "human",
    role: "Digger",
    age: 41,
    arrives: "start",
    temperament: {"diligence": 0.9, "boldness": 0.6, "warmth": 0.55, "curiosity": 0.9, "pride": 0.4},
    skills: {"digging": 9, "engineering": 6, "masonry": 4},
    line: "Show me where the water should go and I'll dig it there.",
  },
  ben: {
    name: "Ben",
    people: "human",
    role: "Labourer",
    age: 34,
    arrives: "start",
    temperament: {"diligence": 0.8, "boldness": 0.5, "warmth": 0.5, "curiosity": 0.4, "pride": 0.5},
    skills: {"hauling": 9, "felling": 4, "digging": 4},
    line: "Point me at the heavy thing. I'll carry it.",
    essential: true,
  },
  elsie: {
    name: "Elsie",
    people: "human",
    role: "Farmer",
    age: 24,
    arrives: "start",
    temperament: {"diligence": 0.8, "boldness": 0.45, "warmth": 0.7, "curiosity": 0.5, "pride": 0.4},
    skills: {"farming": 8, "hauling": 4},
    line: "Give me water and a dry week, and I'll give you a harvest.",
    essential: true,
  },
  nina: {
    name: "Nina",
    people: "human",
    role: "Child",
    age: 8,
    arrives: "start",
    temperament: {"diligence": 0.25, "boldness": 0.6, "warmth": 0.6, "curiosity": 0.85, "pride": 0.35},
    skills: {"hauling": 1, "crafting": 2},
    line: "I'm keeping watch. Nobody told me to. I just am.",
  },
  clara: {
    name: "Clara",
    people: "human",
    role: "Builder",
    age: 36,
    arrives: "start",
    temperament: {"diligence": 0.75, "boldness": 0.55, "warmth": 0.5, "curiosity": 0.6, "pride": 0.5},
    skills: {"carpentry": 8, "crafting": 6, "masonry": 6},
    line: "Make it level and it keeps its promise.",
    essential: true,
  },
  tom: {
    name: "Old Tom",
    people: "human",
    role: "Timber cutter",
    age: 67,
    arrives: "start",
    temperament: {"diligence": 0.7, "boldness": 0.4, "warmth": 0.5, "curiosity": 0.45, "pride": 0.6},
    skills: {"felling": 9, "hauling": 4},
    line: "Cut with the grain. Everything goes easier with the grain.",
    essential: true,
  },
  ivy: {
    name: "Ivy",
    people: "human",
    role: "Record keeper",
    age: 27,
    arrives: "start",
    temperament: {"diligence": 0.6, "boldness": 0.35, "warmth": 0.45, "curiosity": 0.9, "pride": 0.35},
    skills: {"scholarship": 7, "teaching": 3},
    line: "If nobody writes it down, we'll forget how we survived.",
  },
  wen: {
    name: "Granny Wen",
    people: "human",
    role: "Healer",
    age: 71,
    arrives: "start",
    temperament: {"diligence": 0.7, "boldness": 0.5, "warmth": 0.95, "curiosity": 0.6, "pride": 0.5},
    skills: {"healing": 10, "teaching": 4},
    line: "Sit. Drink this. Don't argue with an old woman.",
  },
  rowan: {
    name: "Rowan",
    people: "human",
    role: "Watchman",
    age: 30,
    arrives: "start",
    temperament: {"diligence": 0.65, "boldness": 0.9, "warmth": 0.55, "curiosity": 0.4, "pride": 0.6},
    skills: {"combat": 8, "hauling": 3},
    line: "I'll take first watch. And second, if I have to.",
  },
  hana: {
    name: "Hana",
    people: "human",
    role: "Cook",
    age: 45,
    arrives: "start",
    temperament: {"diligence": 0.85, "boldness": 0.4, "warmth": 0.8, "curiosity": 0.5, "pride": 0.45},
    skills: {"cooking": 9, "farming": 3},
    line: "Bring me anything that grew or ran, and I'll make it a meal.",
  },
  fennick: {
    name: "Fennick",
    people: "marrowkin",
    role: "Scavenger",
    age: 19,
    arrives: "conditional",
    temperament: {"diligence": 0.5, "boldness": 0.7, "warmth": 0.45, "curiosity": 0.85, "pride": 0.3},
    skills: {"hauling": 3, "digging": 4, "crafting": 4},
    line: "You leave scraps out, I take scraps away — good trade, yes?",
  },
};
