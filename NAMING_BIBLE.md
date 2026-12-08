# Marrowborn: Naming Bible

> **Canonical source for every name, term and title.** The GDD, story, data definitions (`godot/defs-src/`) and code all use the spellings and IDs here. If a name changes, change it here first and then everywhere else in the same commit.
> Status: v1, proposed. Names marked *(tentative)* can still change before the vertical slice.

---

## 0. Rules

1. **Names are short. Titles carry the weight.** Ordinary people have ordinary, pronounceable names of one or two syllables where possible. Rulers, Sovereigns, gods, legends and eventually the protagonist have **titles**.
2. **Each culture renders titles in its own register.** Only titles and liturgy use real-world languages. Characters do not "speak German" or "speak Japanese". The game always shows the English meaning alongside.
   | Register | Used by | Language | Feel |
   |---|---|---|---|
   | Common | Most people, the player's settlement, the Tollen | English | Plain, descriptive, earthy |
   | Writ | The Ascendancy of Calder (court and Church) | French | Courtly, ecclesiastical, formal |
   | Forge | The Skarn of the Cinder Thrones | German | Compound, weighty, martial |
   | Dreaming | The Wed and their chronicles of Sovereigns and the Progenitor | Japanese | Liturgical, archaic, poetic |
   | Wind | The Rusk | English, in a sung style | "The Wind That Answers" |
3. **Every foreign-language title is checked** for grammar, natural phrasing and connotation. Each one lists its original script, pronunciation, literal meaning and notes. Literary or archaic forms are marked as such.
4. **No borrowed terminology.** Terms reserved by the inspirations (their power systems, ranks, techniques and signature mechanics) are never used.
5. **Legacy names are not canon.** Nothing from "Slime Chronicles" carries over (Haru, Lyra, Bram, Hollowhaven, Emberfall, the Hollow King, Gloamfang, and so on). The legacy word "Hollow" was retired for that reason, and marrow-dead land is now **Sere**.
6. **IDs:** `snake_case`, ASCII, stable forever once shipped. Display names can change; IDs can't (use `defs_aliases.json` if one must).

---

## 1. Game title

### 1.1 Exploration (35 candidates)

| # | Title | Origin | Literal meaning | Pronunciation | Relevance | Ambiguity / issues |
|---|---|---|---|---|---|---|
| 1 | **Marrowborn** | English | "born of marrow" | MAR-oh-born | Marrow is the world's magic and the protagonist's origin | No game with this exact name found. Similar: *Marrow* (2016), *Thistledown: Marrowroot*, *Marrow Meadows*. Moderate risk of confusion. |
| 2 | Germline | English (biology) | the cell line that carries heredity | JERM-line | Fits the premise exactly | ❌ **Rejected:** an active Steam game called *Germline* (an idle growth game that starts from a single founder cell). Too close. |
| 3 | **Heir to the Worldbody** | English | heir of the world's body | air · WURLD-bod-ee | States the stakes: you inherit a god | Long; reads like a subtitle |
| 4 | **The Last Pulse** | English | the dead god's final heartbeat | — | Time Viscera, the dying world | Generic thriller sound |
| 5 | Worldbody | English (coined) | the world is a body | WURLD-bod-ee | The core myth | Clunky as a standalone brand |
| 6 | Godmarrow | English | the marrow of a god | GOD-mar-oh | Magic and origin | Sounds harsh. "God" in titles narrows the audience. |
| 7 | Firstcell | English | the first cell | — | The protagonist | Sounds like a telecoms brand |
| 8 | Inheritor | English | one who inherits | in-HAIR-ih-tor | Two inheritances (body and culture) | Used by other media; generic |
| 9 | Heartfall | English | the falling of a heart | — | The Stilling | Sounds like a romance novel |
| 10 | After the Stilling | English | — | — | Sets the era | Passive. Needs the lore to make sense. |
| 11 | Anatomy of a God | English | — | — | Builds the body | Reads like a book; long |
| 12 | Kethra | Coined | the world's name | KETH-rah | The world | Means nothing to a new player |
| 13 | The Living Crown | English | — | — | Body plus kingdom | Generic fantasy |
| 14 | Grafted | English | — | GRAF-ted | The evolution system | Covers evolution only; body-horror tone |
| 15 | Ichorwake | English | ichor (divine blood) + wake | IK-or-wake | The god's blood awakens | "Ichor" is a common fantasy term; awkward |
| 16 | Sovereign Seed | English | — | — | A seed that grows into a ruler | Generic |
| 17 | Bone & Banner | English | body + civilization | — | Both progression systems | Too casual; sounds like a strategy board game |
| 18 | Root and Realm | English | — | — | Origin + kingdom | Soft, generic |
| 19 | Markgeboren | German (coined compound) | "marrow-born"; *Mark* also means "march, borderland" | MARK-guh-boh-ren | A lovely double meaning: born of marrow, born on the frontier (the game starts in an ownerless borderland) | Opaque to non-German speakers. The pun is lost in translation. |
| 20 | Weltenleib | German | "body of worlds", world-body | VEL-ten-lype | The core myth | Hard to say and spell for English speakers |
| 21 | Urkeim | German | "primordial germ" | OOR-kime | The protagonist | "Keim" also means bacteria; sounds clinical |
| 22 | Erbe | German | inheritance, heir | AIR-buh | The inheritance theme | Too common a word; unsearchable |
| 23 | Herzschlag | German | heartbeat | HAIRTS-shlahk | The Pulse | Common word, hard to pronounce |
| 24 | Das Werden | German | "the becoming" | dahs VAIR-den | Evolution as a process | Philosophical, abstract |
| 25 | **Shinzui** | Japanese 神髄 | "quintessence, true essence". The characters literally read **god + marrow**. | SHIN-zoo-ee | Exceptional fit: it means "essence" (what you absorb) and is literally written "god-marrow" | Everyday word (e.g., 武道の神髄, "the essence of martial arts"). An old Go game *Shinzui Taikyoku Igo* exists. Its meaning is invisible without explanation outside Japan. |
| 26 | Mebuki | Japanese 芽吹き | budding, sprouting | meh-BOO-kee | The tiny beginning | Gentle; civilization absent |
| 27 | Banshō | Japanese 万象 | all phenomena, all creation | BAHN-shoh | The endgame (Heir of All Things) | Obscure. The macron gets lost. |
| 28 | Kodō | Japanese 鼓動 | heartbeat, pulse | KOH-doh | The Pulse | Common word; many existing uses |
| 29 | Gensho | Japanese 原初 | primordial, origin | GEN-shoh | The Progenitor | Abstract |
| 30 | Moelle | French | marrow | MWAHL | Marrow | Hard to pronounce in English; sounds soft |
| 31 | L'Héritier | French | the heir | lay-ree-TYAY | The inheritance theme | Generic, hard to search |
| 32 | Souche | French | rootstock, lineage, strain; also a tree stump | SOOSH | Lineage, the founding of a line, forestry | Unclear meaning in English; risks mispronunciation |
| 33 | Genèse | French | genesis | zhuh-NEZ | Origin | Overused |
| 34 | L'Éveil | French | the awakening | lay-VAY | The opening | Generic |
| 35 | Le Dernier Architecte | French | the last architect | luh dair-NYAY ar-shee-TEKT | The engineer fantasy | Long; misses the evolution side |

### 1.2 Shortlist

| Rank | Title | Why it is on the list |
|---|---|---|
| 1 | **Marrowborn** | Short, sayable in every target language, unique as a game title. It names both the magic and the protagonist's origin. It can carry sequels ("Marrowborn: The Thinning"). |
| 2 | **Shinzui (神髄)** | The best *meaning* of any candidate (god-marrow / essence). Ideal as a Japanese-market logotype or a stylised subtitle mark. |
| 3 | **Heir to the Worldbody** | The clearest statement of stakes. Strong as a subtitle. |
| 4 | **Weltenleib** | A beautiful world-body concept, but pronunciation is a barrier. |
| 5 | **The Last Pulse** | Evocative of the dying world and the time powers, but generic. |

### 1.3 Recommendation
**MARROWBORN.** Recommended pairing: the English logotype *Marrowborn*, with **神髄** as a small calligraphic mark in the key art. Inside the fiction, *shinzui* is what Wed liturgy calls the essence you take from a creature.
**Before committing:** a trademark search (USPTO, EUIPO, JPO), a Steam, console and store search, and domain checks. The web search on 2026-12-09 found no exact match. **Germline** was rejected because a similar game already exists.

---

## 2. The world

| ID | Name | Notes |
|---|---|---|
| `kethra` | **Kethra** (KETH-rah) | The world. In the myth, it is the body of the Progenitor. |
| `vael` | **Vael** (VAIL) | The main continent, the god's torso |
| `rimeheart` | **Rimeheart** | The northern ice continent; the Pulse lies beneath it |
| `sere_coast` | **the Sere Coast** | The southern lands, where marrow has failed |
| `the_fingers` | **the Fingers** | The eastern archipelago |
| `the_rim` | **the Rim** | The world-edge cliffs where the Membrane is thinnest |

### Regions of Vael
| ID | Name | Owner (start) | Notes |
|---|---|---|---|
| `wending_vale` | **Wending Vale** | Nobody (Ossuant's domain) | ★ Slice region |
| `tollenmarch` | **the Tollenmarch** | Tollenmarch Free Holds | Mountains and deep holds |
| `calder` | **Calder** | Ascendancy | Heartland plains, cathedral cities |
| `cinder_thrones` | **the Cinder Thrones** | Skarn city-states | Volcanic highlands |
| `wedwood` | **the Wedwood** | Wed Synod | Old lichen forest |
| `herdsea` | **the Herdsea** | Twelve Herds | Grass steppe |
| `gut_fens` | **the Gut Fens** | Sovereign domains | Southern marsh on the edge of the Sere |

### ★ Wending Vale locations
| ID | Name | Description |
|---|---|---|
| `the_sink` | **the Sink** | The sinkhole where the Mote wakes; the settlement site |
| `brakewater` | **Brakewater** | Default settlement name (the player can rename it) |
| `dry_reach` | **the Dry Reach** | The dried lower riverbed |
| `brakewood` | **Brakewood** | Mixed forest; Thistlehound ground |
| `sallow_terraces` | **the Sallow Terraces** | An abandoned terraced farm village (the irrigation target) |
| `reedmire` | **the Reedmire** | Marsh; Mireback grazing ground |
| `gnaw_warrens` | **the Gnaw Warrens** | Gnawling burrows in broken cliffs |
| `the_weir` | **the Weir** | Ossuant's dam lake |
| `wending_river` | **the Wending** | The river (the Weir holds it back) |

---

## 3. Myth, magic and cosmology

| ID | Term | Definition |
|---|---|---|
| `progenitor` | **the Progenitor** | The primordial organism whose body became the world |
| — | *Mother Ahn* | Folk name for the Progenitor (Common register) |
| — | *the God Beneath the World* | Common title for the Progenitor |
| — | **原初の母** *Gensho no Haha* (GEN-shoh noh HAH-hah) | "the Primordial Mother". Wed liturgical title. Natural phrasing. |
| `marrow` | **marrow** | The Progenitor's remembered life; the substance of magic. **The UI always says "marrow", never "mana".** |
| — | **神髄** *shinzui* | Wed liturgical word for the essence you take from a creature. A real word meaning "quintessence", whose characters literally mean god + marrow. |
| `well` | **Well** | A marrow spring |
| `thinning` | **the Thinning** | The slow, centuries-long failure of marrow |
| `sere` | **Sere** (SEER), adj./noun | Marrow-dead land: grey, dry, silent. A real English word meaning "withered". |
| `sered` | **the Sered** | Creatures warped by Sere land. Drawn to living marrow. |
| `drifted` | **the Drifted** | Souls from other worlds, caught at death by the Progenitor's dying Nerve |
| `recollection` | **recollection** | Coaxing marrow to recall one of the god's bodily functions; the act of casting |

### The five recollections (elements)
| ID | Name | Organ memory | In combat |
|---|---|---|---|
| `heat` | **Heat** | digestion | fire, burning |
| `tide` | **Tide** | blood | water, flow, healing |
| `bone` | **Bone** | skeleton | stone, structure |
| `breath` | **Breath** | lungs | wind, sound |
| `spark` | **Spark** | nerves | lightning, speed |
| `sere_el` | **Sere** | absence | enemy element; drains marrow |

### The five Viscera
| ID | Name | Governs | Dreaming register |
|---|---|---|---|
| `pulse` | **the Pulse** | time | **鼓動** *kodō* (KOH-doh), "heartbeat". Natural. |
| `membrane` | **the Membrane** | space | **境** *sakai* (sah-KAI), "boundary, border". Natural. |
| `keel` | **the Keel** | gravity | **重み** *omomi* (oh-MOH-mee), "weight, heaviness". Natural. |
| `nerve` | **the Nerve** | causality | **因果** *inga* (EEN-gah), "cause and effect". Note: a Buddhist term that also carries a sense of karmic retribution, which fits the "Debt" mechanic. |
| `dream` | **the Dream** | reality | **夢** *yume* (YOO-meh), "dream". Natural. |

---

## 4. Peoples

| ID | Name (singular / plural / adjective) | Name style | Example names |
|---|---|---|---|
| `human` | human / humans / human | Short Anglo-Celtic and Romance names in the frontier, French-styled names in Calder | Maeve, Cal, Nessa, Odile |
| `tollen` | Tollen / Tollen / Tollen | One syllable plus a clan name | Bek Durrow, Dunna Durrow, Grest |
| `skarn` | Skarn / Skarn / Skarnish | Hard consonants, often German-like | Varn, Ilse, Brandt |
| `wed` | Wed / the Wed / Wed | Soft names, plus "of the [moss/place]" | Ysmay of the Lichenward, Oru of the Long Moss |
| `rusk` | Rusk / Rusk / Ruskan | Short, clipped, ending in a consonant | Tarsk, Ivek, Hoth |
| `marrowkin` | Marrowkin / Marrowkin / Marrowkin | Named by species. Individuals choose names. | Fennick (Gnawling) |

---

## 5. Factions

| ID | Name | Register | Leader (name, then title) |
|---|---|---|---|
| `calder` | **the Ascendancy of Calder** | Writ | **Iolan Vey**, *l'Hiérarque Immortel* |
| `tollenmarch` | **the Tollenmarch Free Holds** | Common | **Grest**, *Keeper of the Long Count* |
| `cinder_thrones` | **the Cinder Thrones** | Forge | **Varn**, *der Glutkaiser* |
| `wed_synod` | **the Wed Synod** | Dreaming | **Oru of the Long Moss**, *千年の記憶* |
| `twelve_herds` | **the Twelve Herds** | Wind | **Tarsk**, *the Wind That Answers* |
| `sovereign_domains` | **the Sovereign Domains** | Varies | Each Sovereign rules its own |
| `player_settlement` | *player-named* (default **Brakewater**) | Common | The protagonist |

### Faiths
| ID | Name | People | Writ/Forge/Dreaming form |
|---|---|---|---|
| `writ_church` | **the Church of the Writ** | Calder | *l'Église de l'Écrit* (lay-GLEEZ duh lay-KREE), "the Church of the Writ". Natural. |
| `dreaming` | **the Dreaming** | Wed | — |
| `bone_ancestors` | **the Bone Ancestors** | Skarn | *die Knochenahnen* (KNOKH-en-AH-nen), "the bone ancestors". A valid German compound. |
| `deep_ledger` | **the Deep Ledger** | Tollen | — |
| `wind_rite` | **the Wind Rite** | Rusk | — |

---

## 6. Titles and epithets

### 6.1 Verified foreign-language titles

| Title (original) | Script | Pronunciation | Literal translation | English title | Bearer | Notes |
|---|---|---|---|---|---|---|
| **l'Hiérarque Immortel** | Latin | lee-ay-RARK ee-mor-TEL | "the immortal hierarch" | **the Undying Hierarch** | Iolan Vey | *Hiérarque* has a silent h, so the article elides to *l'*. The adjective comes after the noun, which is natural. |
| **la Sainte des Ruines** | Latin | lah SANT day RWEEN | "the saint of the ruins" | **the Saint of Ruin** | Odile Sarrant, Calder's inquisitor-general, who burned Sered villages to halt the Thinning | *des Ruines* (plural) is more natural than *de la Ruine* |
| **l'Hérésie qui marche** | Latin | lay-ray-ZEE kee MARSH | "the heresy that walks" | **the Walking Heresy** | Calder's name for the protagonist | A natural relative clause |
| **le Saint Égaré** | Latin | luh SAN tay-gah-RAY | "the strayed saint" | **the Stray Saint** | Calder's name for the protagonist if they share knowledge freely | *Égaré* means lost or strayed, as in a lost sheep. Fits the ecclesiastical register. |
| **le Dévoreur de mondes** | Latin | luh day-vor-UR duh MOND | "the devourer of worlds" | **the World-Devourer** | Calder's name for a protagonist who has suffered Breakdowns | Natural |
| **l'Empereur de Rien** | Latin | lahn-puh-RUR duh RYAN | "the emperor of nothing" | **the Emperor of Nothing** | Possible ending title ("Let It Rest") | Natural |
| **le Roi qui dévora le soleil** | Latin | luh RWAH kee day-vor-AH luh so-LAY | "the king who devoured the sun" | **the King Who Ate the Sun** | The historical Sovereign of the Long Dusk (Calder chronicles) | Uses the literary passé simple *dévora*, which is right for chronicles |
| **der Glutkaiser** | Latin | dair GLOOT-kai-zer | "the ember-emperor" | **the Ember Emperor** | Varn of the Cinder Thrones | *Glut* means embers or glowing heat. A valid compound. |
| **die Erste Verräterin** | Latin | dee AIR-stuh fair-RAY-ter-in | "the first (female) traitor" | **the First Betrayer** | Ilse Marr, the Ashen Drifted, who taught the Skarn to forge and left with the secret of the Viscera | *Verräterin* is the feminine form. As a fixed epithet, *Erste* is capitalised, as in German regnal names. |
| **der Dammbrecher** | Latin | dair DAHM-brekh-er | "the dam-breaker" | **Weirbreaker** | The protagonist, if Ossuant is absorbed (the Skarn rendering) | A valid agentive compound |
| **der Letzte Baumeister** | Latin | dair LETS-tuh BOW-my-ster | "the last master-builder" | **the Last Architect** | Possible late title for the protagonist (Skarn) | *Baumeister* means master builder or architect. Capitalised as an epithet. |
| **der Weltenfresser** | Latin | dair VEL-ten-fres-er | "the devourer of worlds" | **the World-Devourer** | The Skarn rendering of the same feared title | *fressen* is how beasts eat, which is deliberately bestial |
| **der König, der die Sonne fraß** | Latin | dair KER-nikh dair dee ZON-uh FRAHS | "the king who devoured the sun" | **the King Who Ate the Sun** | The Skarn rendering | *fraß* (the beast's eating, not *aß*) is chosen on purpose for a monster |
| **die Kaiserin der tausend Winter** | Latin | dee KAI-zer-in dair TOW-zent VIN-ter | "the empress of the thousand winters" | **the Empress of a Thousand Winters** | The Sovereign of Rimeheart | Natural. *Winter* is unchanged in the genitive plural. |
| **名も無き芽** | 名も無き芽 | nah moh NAH-kee meh | "a bud without even a name" | **the Nameless Sprout** | Ysmay's name for the newborn protagonist (Dreaming) | *名も無き* is a set literary phrase. *芽* (me) means bud or sprout. |
| **堰の主** | 堰の主 | seh-KEE noh NOO-shee | "master of the weir" | **Lord of the Weir** | Ossuant (Dreaming) | *主 (nushi)* is the traditional word for a great creature or spirit that rules a place (as in 沼の主, the lord of the marsh). Culturally precise. |
| **堰の友** | 堰の友 | seh-KEE noh TOH-moh | "friend of the weir" | **Weir-Friend** | The protagonist, if Ossuant is spared | Simple and natural |
| **千年の記憶** | 千年の記憶 | SEN-nen noh kee-OH-koo | "memory of a thousand years" | **Memory of a Thousand Years** | Oru of the Long Moss | Natural |
| **千の冬を統べる女帝** | 千の冬を統べる女帝 | SEN noh foo-YOO oh SOO-beh-roo joh-TAY | "the empress who rules a thousand winters" | **the Empress of a Thousand Winters** | The Sovereign of Rimeheart (Dreaming) | The verb *統べる* ("rule over") makes this more natural than a plain 千の冬の女帝 |
| **時の彼方に在る者** | 時の彼方に在る者 | toh-KEE noh kah-NAH-tah nee AH-roo MOH-noh | "one who exists beyond time" | **the One Beyond Time** | The Viscera-bound guardian of the Pulse | *在る* is a literary spelling of *ある* ("exist"), suited to liturgy |
| **太陽を喰らいし王** | 太陽を喰らいし王 | TAI-yoh oh koo-RAI-shee OH | "the king who devoured the sun" | **the King Who Ate the Sun** | The Wed chronicle form | *喰らいし* uses the classical past attributive *し*. Archaic, as is common in mythic Japanese. |
| **世界を喰らう者** | 世界を喰らう者 | SEH-kai oh koo-RAU MOH-noh | "one who devours the world" | **the World-Devourer** | The Wed rendering of the feared title | Natural |
| **万象を継ぐ者** | 万象を継ぐ者 | BAHN-shoh oh TSOO-goo MOH-noh | "one who inherits all creation" | **Heir of All Things** | The protagonist's highest title (Heart or Compact endings) | *万象* means all phenomena or all creation. Natural. |

### 6.2 Common-register titles
| Title | Bearer |
|---|---|
| **the Mote** | The protagonist, as the refugees first call it |
| **Waterwright** | The protagonist, in the Tollen Ledger after irrigation succeeds |
| **the Weir Sovereign** | Ossuant |
| **the Stone That Drinks the River** | Ossuant (Tollen) |
| **Keeper of the Long Count** | Grest, Ledger-Speaker of the Tollenmarch |
| **the Wind That Answers** | Tarsk, Khagan of the Twelve Herds |
| **the Ashen Drifted** | Ilse Marr (Common name) |
| **Sovereign of the Unburied** | Morhul, the Sered Sovereign of the Gut Fens |
| **the God Beneath the World** | The Progenitor |

### 6.3 Dynamic titles (the renown system)
- Every faction and community holds an **opinion record** of the protagonist built from **observed deeds** (sim events tagged with renown categories: *mercy, cruelty, knowledge-shared, knowledge-hoarded, marrow-drained, marrow-restored, Sovereign-slain, Sovereign-spared, Breakdown*, and so on).
- Each faction's **title table** (in `defs/titles`) maps deed thresholds to its own titles, in its own register. The same protagonist can be *Waterwright* to the Tollen, *l'Hérésie qui marche* to Calder, and *名も無き芽* to the Wed, all at once.
- Titles appear in NPC dialogue, envoy speech and the protagonist's Journal. Some titles replace others (from the Mote to Weirbreaker). Some are permanent (World-Devourer is never forgotten).

---

## 7. Protagonist

| ID | Name | Notes |
|---|---|---|
| `germ` | **the Germ**, biological class: *germ cell of the Progenitor* | A scholarly and code term. *Ambiguity:* "germ" also means a microbe in English; in-world, people say **the Mote**. |
| — | **Wren** | Default former-life name. The player chooses it. Gender-neutral; the former life's gender is the player's choice. |
| — | **the Mote** | The common in-world name for the protagonist at the start |

---

## 8. Evolution terminology

| ID | Term | Definition |
|---|---|---|
| `pattern` | **Pattern** | The living blueprint of a species, taken by unravelling |
| `fidelity` | **Pattern Fidelity** | How completely you know a pattern (0–1) |
| `trait` | **Trait** | One organ or characteristic within a pattern |
| `anatomy` | **Anatomy** | Your body plan of slots |
| `slot` | **Slot** | `core`, `limb`, `hide`, `senses`, `glands`, `viscera` |
| `graft` | **Graft / grafting** | Placing a trait in a slot (at a Nest) |
| `nest` | **Nest** | The safe place where grafting happens |
| `synthesis` | **Synthesis** | An emergent ability from specific trait combinations |
| `mantle` | **Mantle** | A full Sovereign transformation |
| `coherence` | **Coherence** | Short-term stability (limits Mantles and incompatible grafts) |
| `dissonance` | **Dissonance** | Long-term identity strain |
| `bleed` | **Bleed** | Temporary loss of control to an absorbed instinct |
| `breakdown` | **Breakdown** | A forced Bleed at 100% Dissonance |
| `anchor` | **Anchor** | A bond that stabilises identity (people, home, records) |
| `attunement` | **Attunement** | Mastery level 0–5 |
| `integration` | **Integration** | Permanent fusion of a mastered trait |
| `unravel` | **Unravel** | Channelled absorption of a defeated creature |
| `reconciliation` | **Reconciliation** | The inner duel to absorb a Sovereign |
| `lineage` | **Lineage** | The compatibility family: `beast`, `stone`, `tide`, `flame`, `breath`, `spark`, `sere`, `viscera` |
| `enclave` | **Enclave** | A persistent pocket of rewritten reality (Dream) |
| `world_scar` | **World Scar** | Lasting damage to land and marrow from misused Viscera powers |

---

## 9. Creatures

### ★ Slice creatures
| ID | Name | Type | Dreaming title | Pattern traits |
|---|---|---|---|---|
| `thistlehound` | **Thistlehound** | Pack predator | — | `pack_lungs`, `thistle_hide` |
| `mireback` | **Mireback** | Charging marsh grazer | — | `mire_plates`, `rush_legs` |
| `gnawling` | **Gnawling** | Semi-sapient scavenger | — | `echo_throat`, `burrow_claws` |
| `ossuant` | **Ossuant** (OSS-yoo-ant), *the Weir Sovereign* | Sovereign (boss) | 堰の主 *Seki no Nushi* | `stone_marrow`, `weir_heart`, plus the Mantle `ossuant_mantle` |

*Ossuant is a coined name echoing Latin os, ossis (bone). It is not a word in French or English.*

### World creatures and Sovereigns (later)
| ID | Name | Title |
|---|---|---|
| `rimeheart_sovereign` | **Isvaal** *(tentative)* | the Empress of a Thousand Winters |
| `pulse_guardian` | — (no name; unnameable) | the One Beyond Time |
| `morhul` | **Morhul** | Sovereign of the Unburied |
| `sun_eater` | **Gaur** *(historical)* | the King Who Ate the Sun |

---

## 10. Abilities

### ★ Slice abilities
| ID | Name | Source | Kind |
|---|---|---|---|
| `engulf` | **Engulf** | Base | Melee: pull and digest |
| `tendril_lash` | **Tendril Lash** | Base | Mid-range whip, grab, climb |
| `marrow_sense` | **Marrow Sense** | Base | Detection and survey pulse |
| `roll` | **Roll** | Base | Dodge |
| `carry` | **Carry** | Base | Store items inside the body |
| `howl` | **Pack Howl** | `pack_lungs` | Stagger plus stamina |
| `thorn_skin` | **Thistle Hide** (passive) | `thistle_hide` | Thorns damage melee attackers |
| `mire_guard` | **Mire Plates** (passive) | `mire_plates` | Armour; immune to mud slow |
| `rush` | **Rush** | `rush_legs` | Charge |
| `speak` | **Echo Voice** (passive) | `echo_throat` | Speech; unlocks dialogue |
| `dig` | **Burrow** | `burrow_claws` | Dig through soft ground; faster digging labour |
| `stone_body` | **Stone Marrow** (passive) | `stone_marrow` | Health and Bone resistance |
| `weir_slam` | **Weir Slam** | `ossuant_mantle` | Raises a stone wall |
| `riverstone_hurl` | **Riverstone Hurl** | `ossuant_mantle` | Thrown boulder |
| `trenchclaw` | **Trenchclaw** | `ossuant_mantle` | Carve a trench along a marked line |

### ★ Synthesis combinations
| ID | Name | Traits |
|---|---|---|
| `burr_howl` | **Burr Howl** | `thistle_hide` + `pack_lungs` |
| `mudswim` | **Mudswim** | `mire_plates` + `burrow_claws` |
| `sounding` | **Sounding** | `echo_throat` + Marrow Sense |
| `avalanche_charge` | **Avalanche Charge** | `stone_marrow` + `rush_legs` |

### Viscera power names (later)
| Viscera | Powers |
|---|---|
| Pulse | **Slow**, **Still**, **Recur**, **Quicken** |
| Membrane | **Fold**, **Cut**, **Pocket**, **Gate** |
| Keel | **Lighten**, **Burden**, **Tilt** |
| Nerve | **Precede**, **Redirect**, **Sever** (incurs **Debt**) |
| Dream | **Enclave** |

---

## 11. Artifacts and legendary objects
| ID | Name | Description |
|---|---|---|
| `the_writ` | **the Writ** (*l'Écrit*) | Calder's scripture: Iolan Vey's otherworld knowledge, partly corrupted |
| `deep_ledger_book` | **the Deep Ledger** | The Tollen record of every contribution |
| `weircore` | **the Weircore** | Ossuant's pattern core |
| `first_page` | **the First Page** | The first page of the settlement's ledger, written by Nessa (★ epilogue) |
| `hierarchs_graft` | **the Hierarch's Graft** | The Progenitor fragment inside Iolan Vey |
| `marrow_compass` | **the Marrow Compass** | A Drifted-made instrument that points to Wells |
| `drifted_relic` | **Drifted relic** | Any otherworld object (a steel spoon, a wristwatch). Valued, misunderstood. |

---

## 12. Historical events
| ID | Name | Years before the present | Dreaming / Writ / Forge name |
|---|---|---|---|
| `the_stilling` | **the Stilling** | ~10,000 | **大いなる静寂** *Ōinaru Seijaku* ("the Great Silence"). Natural. |
| `first_kindling` | **the First Kindling** | ~3,000 | — |
| `long_dusk` | **the Long Dusk** | ~1,900 | The decade when the King Who Ate the Sun swallowed the light of the Breath Wells |
| `ashen_departure` | **the Ashen Departure** | ~800 | Ilse Marr leaves the Skarn |
| `calder_founding` | **the Founding** (Calder Year 1) | 412 | *la Fondation* |
| `thinning_onset` | **the Thinning** | ~200 | — |
| `damming` | **the Damming of the Wending** | ~100 | — |
| `war_of_wells` | **the War of Wells** | 30 | *der Brunnenkrieg* (dair BROON-nen-kreek), "the well-war". A valid compound. |

---

## 13. ★ Slice cast
| ID | Name | People | Role |
|---|---|---|---|
| `maeve` | **Maeve Corran** | human | Refugee leader |
| `bek` | **Bek Durrow** | tollen | Digger; irrigation specialist |
| `dunna` | **Dunna Durrow** | tollen | Hauler |
| `ottilie` | **Ottilie Fenn** | human | Farmer |
| `harl` | **Harl Fenn** | human | Youth |
| `sabine` | **Sabine Roke** | human | Carpenter |
| `jory` | **Old Jory** (Jory Ashby) | human | Woodcutter |
| `nessa` | **Nessa Quill** | human | Scribe (former Calder novice) |
| `ysmay` | **Ysmay of the Lichenward** | wed | Healer and elder |
| `cal` | **Cal Breaker** | human | Guard |
| `ama` | **Ama Tull** | human | Cook and preserver |
| `fennick` | **Fennick** | marrowkin (gnawling) | Scavenger (joins conditionally) |

---

## 14. Items, buildings and designs (slice IDs)

**Items:** `log`, `plank`, `firewood`, `stone`, `thatch`, `berries`, `root`, `raw_meat`, `cooked_meal`, `dried_meat`, `grain`, `seed_grain`, `water_bucket`
**Tools:** `axe_iron`, `axe_stone`, `pick_iron`, `hoe_iron`, `saw_iron`
**Buildings and designs:** `hearth`, `stockpile`, `lean_to`, `longhouse`, `storage_shed`, `sawpit`, `drying_rack`, `field`, `test_channel`, `channel`, `headgate`, `nest`
**Concepts:** `concept_sawpit`, `concept_irrigation`, `concept_boiling_water` (later)
**Skills:** `felling`, `hauling`, `carpentry`, `masonry`, `digging`, `farming`, `cooking`, `healing`, `crafting`, `combat`, `teaching`, `scholarship`, `engineering`
**Needs:** `food`, `rest`, `safety`, `social`, `purpose`
**Temperament axes:** `diligence`, `boldness`, `warmth`, `curiosity`, `pride`
