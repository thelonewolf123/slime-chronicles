// ---------------------------------------------------------------------------
// Voice cast: one TTS voice and delivery per dialogue speaker.
// scripts/gen-voices.mjs reads this to voice every line in every chapter;
// it fails loudly if a speaker has no entry, so add new characters here.
// ---------------------------------------------------------------------------

const BRAM = {
  voice: 'Charon',
  instructions: 'An old village elder and wizard: deep, slow, gravelly and kind, with the weight of many years. Speaks with gentle authority and a touch of mystery.',
}

export const CAST = {
  '???': {
    voice: 'Iapetus',
    instructions: 'A storybook narrator: calm, warm and slightly wry, low and intimate, like the opening line of an anime episode. Unhurried, with a small dramatic pause before the punchline.',
  },
  Echo: {
    voice: 'Kore',
    instructions: 'An inner guidance system inside a fantasy hero\'s mind: composed, precise, softly synthetic and emotionless but gentle. Even pacing, crisp consonants, a faint hint of dry humour.',
  },
  Haru: {
    voice: 'Puck',
    instructions: 'A young Japanese office worker reborn as a slime: expressive anime protagonist energy, flustered and incredulous, quick reactions, comedic exasperation, then sincere when it matters.',
  },
  Lyra: {
    voice: 'Leda',
    instructions: 'A spirited young fox-girl ranger: bright, confident and playful, quick and teasing, warm underneath. Anime heroine energy.',
  },
  Bram: BRAM,
  'Elder Bram': BRAM,
  Warden: {
    voice: 'Algenib',
    instructions: 'An ancient stone guardian awakening: enormous, booming, slow and menacing, every word heavy like grinding rock. Low and resonant.',
  },
  Marta: {
    voice: 'Gacrux',
    instructions: 'A tough, practical lumber-camp foreman in her fifties: brisk, gruff and dry-witted, a little suspicious at first, warm underneath. Speaks like someone used to shouting over a sawmill.',
  },
  Rootmaw: {
    voice: 'Fenrir',
    instructions: 'A monstrous, ancient boar spirit corrupted by hunger: guttural, slow, snarling and greedy, each word dragged out between heavy breaths. Menacing and primal.',
  },
}
