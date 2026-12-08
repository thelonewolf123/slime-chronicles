// ---------------------------------------------------------------------------
// Voice cast: one TTS voice and delivery per dialogue speaker.
// scripts/gen-voices.mjs reads this to voice every line in every chapter;
// it fails loudly if a speaker has no entry, so add new characters here.
// ---------------------------------------------------------------------------

const BRAM = {
  voice: 'Charon',
  instructions: 'An old village elder and wizard: deep, slow, gravelly and kind, with the weight of many years. Speaks with gentle authority and a touch of mystery.',
}

const KING = {
  voice: 'Orus',
  instructions: 'A long-dead king whose hunger outlived him: hollow, echoing and slow, as if speaking from the bottom of a well. Possessive and bewildered rather than shouting; every word clings.',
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
  Nettle: {
    voice: 'Sulafat',
    instructions: 'A sharp-tongued grandmother and sheep herder from the hill country in her seventies: dry, unsentimental, quick, a little superstitious, fiercely protective of her grandson. Warmth shows only at the edges.',
  },
  Pell: {
    voice: 'Zephyr',
    instructions: 'A curious twelve-year-old herder boy: eager, fast-talking, asks questions before he finishes the last one, honest and unafraid. Natural, not cartoonish.',
  },
  Gloamfang: {
    voice: 'Algieba',
    instructions: 'An enormous, ancient wolf spirit: quiet, low and patient rather than roaring, like someone counting in the dark. Weary underneath the menace.',
  },
  Vesper: {
    voice: 'Despina',
    instructions: 'A court mage who has stayed alive three hundred years by will alone: precise, cool, exhausted and proud, every word measured. Anger breaks through as sharpness, never shouting.',
  },
  'Hollow King': KING,
  Auden: KING,
  Rootmaw: {
    voice: 'Fenrir',
    instructions: 'A monstrous, ancient boar spirit corrupted by hunger: guttural, slow, snarling and greedy, each word dragged out between heavy breaths. Menacing and primal.',
  },
}
