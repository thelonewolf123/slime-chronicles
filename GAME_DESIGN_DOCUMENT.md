# Marrowborn: Game Design Document

> Status: **v1, adopted for development**. The world and lore are in `NEW_GAME_CONCEPT.md`. **Every name and term follows `NAMING_BIBLE.md`.** The visual style is in `ART_DIRECTION.md`. Milestones refer to `DEVELOPMENT_ROADMAP.md` (M0–M10).
> The **vertical slice** scope is marked ★ throughout. Everything else is the long-term design, so that early systems are built to grow into it.

---

## 1. Vision

A third-person fantasy action RPG in which you rebuild a dead god's body from the monsters you consume, combined with a physically simulated civilization that you build through work, logistics and knowledge.

### Design pillars
1. **Change the world through actions, not menus.** If something happens in the world, it has a physical cause in the world.
2. **Your body is a build.** Evolution is combinatorial and visible. It changes how you move, fight, explore and work.
3. **People, not units.** Citizens are individuals with skills, needs, memories and their own minds.
4. **Knowledge is held by people.** Technology lives in citizens' heads and in written records. It spreads, gets lost and gets stolen.
5. **The world existed before you.** Monsters, kingdoms and economies run whether or not you are watching.
6. **Two inheritances.** Personal evolution and civilization each do things the other cannot, all the way to the end (§12).

### Anti-goals
- No build menu with instant placement. No global resource counters at the top of the screen.
- No research tree screen. No "+5% damage" upgrades presented as evolution.
- No LLM dependency for anything authoritative.
- No feature that looks simulated but has no consequences.

---

## 2. Core loops

### Moment to moment (seconds)
Move, fight, dodge, guard, absorb, carry, chop, dig, talk. The same body that fights also works: a trait that helps in combat usually helps in labour or traversal too.

### Session loop (30–90 minutes)
1. **A problem appears in the world.** Food is running short, a wall is half finished, Gnawlings raided the stockpile, the fields are drying, a citizen is unhappy.
2. **You investigate it physically.** Go there, look, ask people.
3. **You solve it with your body, your people, your knowledge, or all three.** Hunt, haul, assign, teach, design an experiment, fight a Sovereign.
4. **The world responds.** Output changes, people remember, ecosystems shift, neighbours notice.
5. **New capability opens new problems.** The river flows again, so now you need channels. Channels are built, so now Mireback herds move in.

### Long loop (hours to tens of hours)
**Evolve** (patterns, grafts, Mantles, Viscera) ↔ **Build** (settlement, then town, kingdom, empire) ↔ **Shape the world** (territory, diplomacy, technology spreading).

---

## 3. Protagonist and evolution

### 3.1 The body
The Germ's **Anatomy** has organ slots. At the start the Germ has a Core and two weak Limb slots. Slots unlock through growth milestones (absorbing enough total pattern mass) and through story events.

| Slot | Example traits | Affects |
|---|---|---|
| **Core** | Stone Marrow, Tide Heart | Health, marrow reserve, element affinity |
| **Limbs** (up to 4) | Rush Legs, Burrow Claws, Tendril Lash, Wing Membranes (later) | Movement verbs, melee style, labour verbs (dig, climb, haul) |
| **Hide** | Thistle Hide, Mire Plates | Armour, resistances, contact effects |
| **Senses** | Pack Nose, Marrow Eye, Tremor Sense | Detection, tracking, survey ability (finding deposits!) |
| **Glands** | Echo Throat, Venom Sac, Glowcap Spores | Voice and social interaction, status effects, utility |
| **Viscera** (endgame, 0→5) | Pulse, Membrane, Keel, Nerve, Dream | New rules of play (§3.7) |

The character model is assembled from modular parts for each grafted trait. Players should be able to read your build from your silhouette.

### 3.2 Absorption: Unravel and Reconcile
- **Unravel (ordinary creatures):** after defeating a creature, hold Absorb on the body for 1.5–4 seconds, depending on its size. You can be interrupted. The first time you unravel a species you gain its **Pattern** and its traits become available. Unravelling more of the same species raises **Pattern Fidelity**, which improves the trait's base power (with diminishing returns).
- **Reconcile (Sovereigns):** a defeated Sovereign leaves its **pattern core**. Absorbing it starts **Reconciliation**, a short duel inside your mind against the Sovereign's will, in an abstract arena that reflects its nature. Win, and you gain its Mantle and signature traits. Lose, and you take Dissonance and can try again later.
- **Choice:** some Sovereigns can be **spared**. Sparing one keeps the ecosystem and territory stable and may make it an ally. Absorbing one gives you power but leaves a power vacuum (§10.4).

### 3.3 Grafting and synthesis
- You graft traits at a **Well** or a **Nest**, a safe resting place you can build in your settlement. Grafting takes in-game time, not a menu click: the Germ cocoons for an hour of game time, so where and when you regraft matters.
- Each trait has a **lineage** (Beast, Stone, Tide, Flame, Breath, Spark, Sere, Viscera). Traits from compatible lineages graft cleanly. Incompatible ones cost **Coherence upkeep** and add **Dissonance** over time.
- **Synthesis:** specific combinations unlock emergent abilities, recorded in the *Journal of the Body*. They are discovered by experimenting, not shown in advance. Examples:
  - Thistle Hide + Pack Lungs → **Burr Howl** (a howl that launches thorns in a cone)
  - Mire Plates + Burrow Claws → **Mudswim** (move under soft ground)
  - Echo Throat + Tremor Sense → **Sounding** (sonar pulse that reveals hidden deposits and enemies)
  - Stone Marrow + Rush Legs → **Avalanche Charge** (a charge that leaves a wall behind you)

### 3.4 Mantles (full transformations)
A Mantle is a complete reconstruction of a Sovereign's body: a different character with its own movement, moveset and *labour profile*.
- **Costs Coherence over time.** At zero Coherence the Mantle collapses and you are left stunned in base form.
- **Locked out after collapse** for a cooldown that shrinks with Attunement.
- **Loss of control:** using a Mantle while Dissonance is high risks **Bleed**. The Sovereign's instincts briefly take over: you attack the nearest creature, or refuse to retreat. Citizens who see this lose trust.

★ **The Ossuant Mantle (slice):** a 4 m bone-and-river-stone colossus.
- **Combat:** slow, heavy hits with super-armour while attacking. *Weir Slam* raises a curved stone wall that blocks projectiles and channels charging enemies.
- **Traversal:** cannot jump or swim. Walks through rivers. Shoulders through brittle rock walls.
- **Labour:** carries an entire log pile or 8 stone blocks at once. **Digs channels:** dragging the Mantle's claws along a line you mark carves a trench. *This is how the player can personally speed up the irrigation project.*
- **Limits:** 45 s at 0 Attunement, rising to 3 minutes at max. Collapsing leaves you stunned for 3 s.

### 3.5 Attunement and Integration
- Every trait and Mantle has **Attunement 0–5**. You gain XP by *using* it, in combat and in labour alike. A Mantle used to dig channels gains Attunement too.
- Higher Attunement means lower Coherence cost, longer duration, extra moves, and fewer Bleed risks.
- **Integration (at Attunement 5):** permanently fuse the trait into your base body. Its Coherence upkeep becomes zero and it no longer occupies a graft slot, but it can never be removed. Its lineage permanently shifts your compatibility. Integration is a real build decision.

### 3.6 Limiting resources
| Resource | Timescale | Spent by | Restored by |
|---|---|---|---|
| **Marrow** | seconds | Active abilities | Natural regeneration, Wells, eating marrow-rich items |
| **Coherence** | minutes | Mantles, incompatible grafts | Base form, rest |
| **Dissonance** | hours to days | Absorbing, Mantles, incompatible grafts, Viscera use | **Anchors**: time with bonded citizens, being at home, records of your past (§12) |
| **Health** | seconds | Damage | Regeneration traits, food, healers |

**Dissonance thresholds:** at 25% you get occasional voice distortion and NPCs comment. At 50%, Bleed risk appears and you sometimes misremember earth knowledge, so concept fidelity drops. At 75%, the dialogue options you have with people get worse and Bleed episodes get severe. At 100% you have a **Breakdown**: a forced Bleed, citizens flee, and loyalty takes a large hit.
**Anchor capacity** (from bonds) sets how much Dissonance you can carry without penalties. *A larger, more loyal civilization literally allows a more alien protagonist.*

### 3.7 Viscera powers (late game; design targets)
These change the rules of play rather than doing more damage.

| Power | Gameplay verbs | Consequence / limit |
|---|---|---|
| **Pulse (time)** | *Slow* a local area (dodge-reading, catching projectiles). *Still* a target or object (frozen waterfalls become bridges, a collapsing wall held in place). *Recur*: rewind an object or small area by a few seconds (unbreak a bridge, restore a fallen wall). *Quicken*: speed up time in a small area (grow a field a season faster, cure a mortar). | Every use **ages** the affected area's marrow. Quickened fields lose fertility. Overuse leaves *Stale Zones* where time stutters. |
| **Membrane (space)** | *Fold*: blink and short teleport. *Cut*: a slicing line through space that cuts terrain, armour and Sovereign hide alike. *Pocket*: carry a building's worth of goods. *Gate*: anchored portals between two built Gatehouses. | Cuts leave *Seams* that leak Sere. Gates need a maintained Gatehouse and trained marrowwrights at both ends. |
| **Keel (gravity)** | Walk on walls and ceilings. Make an area weightless (move megaliths, lift armies of enemies). Make an area crushing (pin a Sovereign, collapse fortifications). | Changes to gravity disturb local water flow and structures. Misuse can collapse your own buildings. |
| **Nerve (causality)** | *Precede*: an attack lands before you swing. *Redirect*: one incoming consequence goes to another target. *Sever*: cut the link between an action and its result, so a bridge does not fall even though its supports broke. | **Debt:** severed consequences return later, somewhere. The world sim records them and they come due as events. |
| **Dream (reality)** | **Enclaves**: write a bounded pocket where one law is altered (permanent spring, no gravity, timeless vault, a field that never frosts). Enclaves persist and your citizens can live and work inside them. In combat, a temporary Enclave rewrites the arena's rules. | Each Enclave permanently draws on your Anchor capacity and the region's marrow. Too many make the world thin. |

**Earned access:** each Viscera lies at a remote site that needs a civilization-scale expedition and construction project to reach and stabilise (§12).

### 3.8 Base Germ abilities ★
- **Engulf** (melee pull and digest: weak damage, heals a little)
- **Tendril Lash** (mid-range whip, also used to grab and pull objects and to climb ledges)
- **Marrow Sense** (pulse that highlights marrow sources, creatures and resource nodes)
- **Roll** (dodge, with i-frames)
- **Carry** (store small items inside the body: 4 stacks at the start, more with growth)

---

## 4. Combat

The current Godot combat and enemy AI (archetypes, telegraphs, attack tokens, boss phases) is kept and extended.

- **Core verbs:** light attack, heavy attack, two ability slots (from traits), one Mantle toggle, **dodge-roll** (i-frames), and **guard** with a **timed parry** (new). Lock-on is kept.
- **Elements as recollections:** Heat, Tide, Bone, Breath, Spark, plus Sere (enemies). Weakness and resistance tables are kept from the current system.
- **Posture:** larger enemies have a posture meter. Parries, heavy hits and environmental hits break it and open a **Unravel window**, where you can start absorbing a Sovereign mid-fight to steal a trait early at a lower fidelity.
- **Environment as a weapon:** forms interact with terrain. A Stone Marrow slam cracks brittle ground, Tendril Lash pulls loose logs onto enemies, and Ossuant's wall channels charges.
- **Combat in the settlement:** raids happen *in the simulation*. Gnawlings target stockpiles, and guards and citizens respond according to their courage and skills.

### ★ Boss: Ossuant, the Weir Sovereign
- **Arena:** the dam lake. The water level is a mechanic.
- **Phase 1 (dam intact):** Ossuant fights from shallow water with sweeping tail strikes, and hurls river-stones that leave temporary cover. Its weak point is the marrow-glow at its spine, exposed after it slams.
- **Phase 2 (the cracking dam):** damage to the dam (redirected stones, Weir Slam reflections) floods the arena in stages. Ossuant gains speed in deeper water, while the player gains new platforms where the dam's stones fall.
- **Phase 3 (the river breaks free):** the dam bursts and the lake drains. Ossuant is exposed and enraged, and fights on the drained lakebed with collapsing mud and fish-flopping hazards. Breaking its posture lets you start Reconciliation.
- **Reconciliation:** an abstract duel in Ossuant's memory: a still lake under a stone sky. You must stop yourself from being walled in by "the habit of holding".
- **Consequence:** the river flows again downstream, permanently. See §10.4.

---

## 5. Exploration

- **The world is a body:** regions are named after anatomy in the old tongue (the Ribs, the Throat Marches, the Gut Fens). Biomes reflect the organ beneath them.
- **Traversal gating by anatomy, not keys:** Mudswim crosses bogs, Wing Membranes cross gorges, Tide Heart lets you breathe underwater, Stone Marrow pushes through brittle rock, Keel gives you wall-walking.
- **Surveying is a verb:** using Senses traits (Marrow Eye, Tremor Sense, Sounding), the player **finds and evaluates deposits**: clay, stone, ore, water tables and fertile soil. A deposit has hidden quality, size and difficulty that surveying reveals. *This is the first step of every industry.*
- **Points of interest:** abandoned villages (lore, salvage, possible settlements), Wells, Sovereign lairs, Sere scars, Drifted relics (otherworld artefacts left by past Drifted).

★ **Wending Vale (slice region, about 600 × 600 m):**
- The dried lower riverbed and the **sinkhole** where the Germ wakes up, which becomes the settlement site.
- **Brakewood**, a mixed forest for timber and the Thistlehound hunting ground.
- **The Sallow Terraces**, an abandoned farm village with dry, fertile terraces (the irrigation target).
- **The Reedmire**, marshland and Mireback grazing ground.
- **Gnawling warrens** in the broken cliffs.
- **The Weir**, Ossuant's dam lake up the valley.

---

## 6. Kingdom simulation

### 6.1 Principles
- **Everything is a physical thing at a physical place.** Items exist in stacks, in containers, at positions. There is no global stockpile number.
- **Everything is done by someone.** Gathering, hauling, building, farming and crafting are **jobs** performed by citizens or by the player.
- **The player directs, participates, or delegates.** Mark a tree to fell (a citizen comes) or fell it yourself. Lay out a building (citizens deliver and build) or carry the logs yourself.
- **Readable, not opaque.** Everything the sim does can be seen in the world: people carrying logs, half-built frames, wilting crops. Any UI is a *lens* on the world (overlays, a ledger kept by a literate citizen), never a control panel.

### 6.2 Settlement founding ★
The settlement starts at a **Hearth**, which the player and refugees *build* (gather stones, lay them out, light the fire). The Hearth defines the settlement's centre, the radius where citizens feel safe, and the first stockpile area.

### 6.3 Player tools for direction (minimal UI)
- **Marking:** with a context action, the Germ marks a world object. Fell this tree, harvest this field, mine this face, haul this pile there. Marks become **work orders** on the JobBoard.
- **Staking:** to plan a structure, the player walks to a spot and places a **blueprint stake**, choosing from designs that are *known*: a short radial picker filtered to designs someone in the settlement knows (§8). A ghost outline appears in the world. Rotate, confirm. Nothing is built yet.
- **Asking:** talk to a citizen to request a role, a priority, or a personal favour. Citizens can refuse (§7.6).
- **Ledger:** once a literate citizen holds the Steward role, you can ask them for a summary of stores, shortages and who is doing what. It comes as a dialogue and an in-world book, not a dashboard. Before that, you learn the state of the settlement by looking.

### 6.4 Stockpiles and storage
- **Stockpile zones** are staked areas where items are placed in physical cells. Each cell holds one stack. Cells have capacity by item size (logs take a lot, berries little).
- **Storage buildings** (shed, granary, warehouse) improve capacity, protect from spoilage and weather, and can be locked against Gnawlings.
- **Unprotected stockpiles attract raids.** Gnawlings path to the nearest unguarded food or shiny item.

### 6.5 Hauling and logistics
- Items move only when **someone carries them**. Each person has a carry capacity based on race, strength and tools (a sling, a backframe, later carts and draft animals).
- **Haul jobs** are generated automatically: from production output to the nearest stockpile, and from stockpiles to construction sites and workshops that request inputs.
- **Reservation** prevents double-hauling: an item and its destination slot are reserved while a hauler is on the way.
- **Distance matters.** Haul time comes from actual path length on the nav grid. Roads (Phase 3) reduce travel cost. Settlements that ignore layout feel the cost.

---

## 7. Citizens

### 7.1 The individual
| Field | Description |
|---|---|
| **Identity** | Name, people (race), age, appearance seed, backstory tags |
| **Temperament** | 5 axes from −2 to +2: *Diligence, Boldness, Warmth, Curiosity, Pride* |
| **Quirks** | 1–2 tags (e.g., *Night Owl, Glutton, Loves Water, Distrusts Monsters, Storyteller*) |
| **Aptitudes** | Learning rate multipliers per skill family (e.g., Tollen: digging ×1.5) |
| **Skills** | 0–20 per skill: *Felling, Hauling, Carpentry, Masonry, Digging, Farming, Cooking, Healing, Crafting, Combat, Teaching, Scholarship, Engineering* |
| **Intellect** | Affects learning rate, experiment quality and whether they can come up with ideas |
| **Needs** | Food, Rest, Safety, Social, Purpose (each 0–100, decaying) |
| **Mood** | Derived from needs, events, and the environment (housing quality, beauty, danger) |
| **Relationships** | Opinion of other citizens (−100…100), tags (friend, rival, family, mentor) |
| **Opinion of the Germ** | **Trust** (do they believe you?), **Loyalty** (will they follow you?), **Fear** (are they afraid of you?) |
| **Memories** | Remembered facts with valence and decay: "the Germ saved my son", "the Germ went wild in the market" |
| **Ambition** | A personal goal (become a master carpenter, lead the guard, find their lost sister, see the sea) |
| **Knowledge** | Set of known designs and techniques, each with a proficiency level |
| **Role** | Preferred profession plus current assignment (can differ; mismatches affect mood) |

### 7.2 Daily life
Citizens run a **schedule template** (sleep, eat, work, social, free time) adjusted by temperament and quirks. Within the work blocks they pick **jobs** from the JobBoard by **utility score**:

```
score = priority(job) × fit(skill, role preference, quirks) × urgency(settlement need)
        ÷ travel_cost(path) × mood_modifier
```

Needs interrupt work. A hungry citizen eats from the nearest accessible food; an exhausted one goes to bed. If no food is reachable, they get unhappy and eventually leave or steal.

### 7.3 Skill growth and specialisation
- Skills rise by **doing** (XP per work tick, scaled by aptitude and intellect) and by **being taught** (a mentor with Teaching skill working alongside them).
- At skill 10 a citizen becomes a **Journeyman**: new methods, better quality, and eligible to experiment. At 15, a **Master**: can train others efficiently and may **independently improve** known designs (§8.5).
- Citizens can **change professions** if their mood, aptitude and an opening align, or at the player's request.

### 7.4 Social simulation
- Citizens socialise during free time: chatting raises Social and changes opinions depending on compatible temperaments.
- Friendships, rivalries, romances and mentorships form from repeated interactions.
- **Gossip** spreads memories. Something witnessed by one citizen can become known to others. *What you do in front of one person, the town eventually knows.*

### 7.5 Memory of the player
- Every meaningful interaction creates memories: help, gifts, promises kept or broken, displays of power, Bleed episodes, assignments against preference, deaths you could have prevented.
- Memories feed Trust, Loyalty and Fear. A citizen with high Fear and low Loyalty obeys but resents. High Trust and low Fear make for initiative and honest advice.

### 7.6 Consequences of poor leadership
| Condition | Response |
|---|---|
| Unmet needs (sustained) | Slower work, then refusing work, then leaving |
| Low loyalty | Ignores requests, does preferred work only |
| High fear + low loyalty | Obeys, but gossip turns hostile and spies can recruit them |
| Broken promises | Large Trust loss, spread by gossip |
| Ambition blocked | Mood penalty, may leave to pursue it elsewhere |
| A respected leader-type unhappy | **Challenges** you publicly, which becomes a dialogue event that can split the settlement |

### ★ Slice citizens (12 at founding, up to 15)
| Name | People | Role | Notes |
|---|---|---|---|
| **Maeve Corran** | Human | Leader of the refugees | Cautious, proud. Starts at low Trust. Her Loyalty decides whether others stay. |
| **Bek Durrow** | Tollen | Digger | Curious, stubborn. **Irrigation specialist candidate.** Ambition: build something the Ledger remembers. |
| **Dunna Durrow** | Tollen | Hauler | Bek's aunt. Strong, warm, blunt. |
| **Ottilie Fenn** | Human | Farmer | Knows the Terraces' soil. Pessimist. Lost her husband in the raid. |
| **Harl Fenn** | Human | Youth, learning | Ottilie's son. Fast learner. Ambition: become a guard, against her wishes. |
| **Sabine Roke** | Human | Carpenter | Highly skilled and proud. Clashes with Bek. |
| **Old Jory** | Human | Woodcutter | Master feller, low stamina. Natural mentor. |
| **Nessa Quill** | Human | Former Calder scribe-novice | The only literate person, so the future Steward. *Secretly writes to someone.* (Arc II hook) |
| **Ysmay of the Lichenward** | Wed | Healer and elder | Slow, wise. Distrusts heavy marrow use. Her approval matters to the others. |
| **Cal Breaker** | Human | Ex-soldier, guard | Bold, temperamental. Possible future challenger. |
| **Ama Tull** | Human | Cook and preserver | Social hub. Her mood spreads. |
| **Fennick** | Gnawling (Marrowkin) | Scavenger | Joins only if you spare his warren's elder. Citizens initially distrust him. |
| *(+3 arrivals)* | Mixed | Varies | Arrive only if the settlement's reputation and housing allow it |

---

## 8. Modern knowledge and technology

### 8.1 Knowledge model
- **Concepts** live in Wren's memory. They are vague ideas ("water can be led downhill along a contour to fields").
- **Designs** are working, buildable solutions developed from concepts. They are held **by individual citizens** (and later by written records).
- **Techniques** are skills-level improvements (e.g., "pre-soaking seeds", "seasoning timber") that raise output or quality when known.

### 8.2 Where concepts come from
Concepts surface **in context**. When Wren encounters a relevant problem or situation, the concept is "remembered":
- Seeing crops wilt on dry terraces next to a river leads to **Irrigation**.
- Seeing two citizens struggle to saw a log leads to the **Sawpit**.
- Seeing a citizen fall sick after drinking marsh water leads to **Boiling water / sanitation**.

Concept **fidelity** depends on Wren's knowledge profile: hydraulics is high, medicine low. It also drops with Dissonance (an alien mind forgets home).

### 8.3 The pipeline
**Idea → Specialist → Requirements → Experiment → Prototype → Testing → Working Design → Dissemination**

1. **Idea:** Wren holds a concept.
2. **Specialist:** pitch it to a citizen with a relevant skill. Their response depends on Curiosity, Pride and their Trust in Wren, and on how you explain it (dialogue choices that match their temperament). Skeptical specialists can be won over by demonstration.
3. **Requirements:** the specialist and the sim derive concrete needs: a site (e.g., a water source higher than the fields), materials (e.g., stone for sluice gates, timber for a channel lining), tools, and labour.
4. **Experiment:** build a **prototype structure** at a real location. Its outcome is computed deterministically from specialist skill + concept fidelity + material quality + site suitability + seeded randomness.
5. **Prototype results:** *Failure* (it collapses, leaks or silts up, but produces **Findings** that raise the next attempt's quality), *Partial* (it works poorly), or *Success*.
6. **Testing:** a working prototype must operate over game days while the sim measures its effect (e.g., field moisture). Problems found during testing can lead to improvements.
7. **Working Design:** the specialist now knows the Design. It can be built anywhere by anyone who knows it.
8. **Dissemination:** the Design spreads by **apprenticeship** (working together), **teaching** (lessons at a school, later), and **writing** (a literate citizen records it; later, copying and printing). *If the only person who knows a design dies or leaves before teaching it, it is lost* until it is rediscovered or recorded.

### 8.4 ★ Slice technology: irrigation
1. **Context:** after Ossuant falls, the river runs again, but the Sallow Terraces sit above it and stay dry. The crops fail. Wren remembers *contour channels* and *sluice gates*.
2. **Specialist:** **Bek** (Digging and Engineering) is curious, but proud of Tollen methods. Ottilie knows the soil and can *survey* which terraces drain well. Sabine can make gates but resents Bek's lead.
3. **Requirements:** a **survey** (the player uses Marrow Sense or Sounding to find a water level higher than the terraces upstream), stone for the headgate, timber for the gate and channel lining, two diggers, and tools.
4. **Experiment:** build a **test channel** and a headgate along a staked line. Possible outcomes: *the gradient is too steep* (erosion, Finding: gentler slope), *too shallow* (stagnation and silt, Finding: steeper), *the gate leaks* (Finding: better joinery, which Sabine can fix). The **Ossuant Mantle** can dig channel segments much faster and earns Attunement doing it.
5. **Testing:** over 3 game days the sim tracks moisture on the connected terraces.
6. **Effect:** irrigated fields keep moisture through dry spells, so crop growth and yield rise by about 60–80% and failure from drought stops. More food supports more citizens and new arrivals.
7. **Dissemination:** Bek can teach channel layout. When Nessa records it, it survives Bek. *(Arc II: a Tollenmarch envoy sees the channels and asks about them. Do you share, sell, or hide the design?)*

### 8.5 Citizens improve your ideas
Master-level specialists with high Curiosity occasionally **propose improvements** to known designs, which become new experiments. For example, Bek might propose a **lift-wheel** to raise water to higher terraces, an idea Wren never had. Later in the game this is how the civilization surpasses its founder: some technologies are *only* reachable through citizen innovation.

### 8.6 Technology spread between civilizations
- **Observable designs** (water channels, mills, bridges, wall layouts) can be copied by any faction whose traders, envoys or scouts see them, with some delay and lower quality.
- **Hidden techniques** (alloys, medicine recipes, accounting) spread only through teaching, defection, theft (spies) or trade agreements.
- Factions also develop technologies **independently** according to their own research focus.

### 8.7 Long-term technology fields
Agriculture (rotation, irrigation, fertiliser, selective breeding) · Construction (mortar, arches, surveying, cranes) · Water (mills, aqueducts, sanitation) · Materials (kilns, glass, smelting, alloys) · Medicine (hygiene, quarantine, anaesthesia from marrow-herbs, vaccination) · Transport (roads, carts, locks, canals, rail) · Economy (bookkeeping, currency, banking, contracts) · Military (formations, crossbows, fortification, gunpowder-equivalent "flashsalt") · Energy (water power, steam, and eventually the post-marrow age).

---

## 9. Economy and production

### 9.1 Items
Items are defined in data: **id, category, stack size, weight and bulk, spoil rate, quality range, tags** (fuel, food, building, tool). Every item in the world is an **ItemStack** {def, quantity, quality} inside a **container** (a stockpile cell, a citizen's hands, a building's input or output, the Germ's body, a cart).

### 9.2 Tools
Many jobs require a **tool** with durability. ★ The refugees bring **3 iron axes, 2 picks, 2 hoes and 1 saw**. Tools wear out. Crude **stone tools** can be made at a workbench (stone + wood, with lower efficiency). Tools are a real constraint early on.

### 9.3 ★ Slice production chain: timber
```
Standing tree ──(fell: Felling skill, axe)──▶ Logs at the stump
   ──(haul)──▶ Log stockpile
   ──(saw: Sawpit, 2 workers, saw)──▶ Planks (+ firewood)
   ──(haul)──▶ Plank stockpile / construction site
```
- Trees are real world objects (individual trees near the settlement become entities). Felled trees leave stumps. Forests regrow slowly, so overcutting thins Brakewood and changes where Thistlehounds hunt.
- **Sawpit** is the first concept → design (Wren knows it). Without it, carpenters split logs by hand: slower, and fewer planks per log.

### 9.4 ★ Food chain (supporting)
Gather (berries, roots) and hunt (Mireback meat) → **cook** at the Hearth or kitchen → eat. Farming (§9.6) becomes the stable source. Food **spoils**. Smoking and drying racks (a technique Ama knows) slow spoilage.

### 9.5 Construction
**Blueprint designs** define: footprint, required site conditions (flat enough, not flooded), and a series of **stages**, each with material requirements, work units and a required skill.

★ **Longhouse (slice):**
| Stage | Materials | Work | Skill |
|---|---|---|---|
| 1. Clear and level | none | 40 | Digging |
| 2. Stone footing | 12 stone | 60 | Masonry |
| 3. Timber frame | 16 logs | 120 | Carpentry |
| 4. Walls and roof | 30 planks, 20 thatch | 160 | Carpentry |
| 5. Fit-out (hearth, bunks) | 6 planks, 4 stone | 50 | Carpentry |

- Materials must be **hauled to the site** before each stage's work can start. Work progresses with each work tick, scaled by skill and tool quality.
- The building is **visible at each stage** (stakes, footing, frame, walled, finished).
- The player can haul, and can perform work directly (the Germ counts as a worker, and Ossuant counts as a very strong one).
- **Maintenance:** buildings decay slowly and need occasional repair jobs. Storms (Phase 3) speed this up.
- ★ Slice designs: Hearth, Stockpile zone, Lean-to (temporary shelter), Longhouse, Sawpit, Drying rack, Field, Test Channel / Channel / Headgate, Storage shed.

### 9.6 Agriculture
- **Fields** are staked plots made of tiles, each with soil **fertility** (0–1), **moisture** (0–1) and the current crop.
- Crops are defined in data with: growth days, ideal moisture range, frost tolerance, yield and a fertility draw.
- **Jobs:** till, sow, water (by hand: hauling water, which is slow), weed, harvest.
- **Seasons:** ★ the slice has a dry season and a wet season. Moisture comes from rain (seasonal), irrigation (constant) and hand-watering (labour-intensive).
- **Fertility** drops with each harvest and recovers through fallow time or (later) rotation and manure.

### 9.7 Shortages and surpluses
The sim tracks consumption per citizen per day. Shortages appear physically (empty granaries, hungry citizens), and citizens comment on them. Surpluses enable trade (Phase 3) and growth (new arrivals).

---

## 10. World simulation

### 10.1 Regions
The world is a graph of **regions**. Each has terrain, marrow level, resource deposits, an ecosystem state, and an owner (a faction, a Sovereign or nobody). Only the player's current region runs the full simulation. Other regions advance on **coarse daily ticks**.

### 10.2 Ecosystems
Each region tracks populations per species (predator/prey/scavenger), driven by food, habitat and marrow:
- Too many predators lead to prey crashes, then predators migrate into neighbouring regions (possibly your settlement).
- Overhunting or overcutting changes habitats.
- Marrow level affects monster spawning. The Thinning lowers it. Wells raise it.

### 10.3 Factions
Each faction is an aggregate agent with: territory, population, economy (production capacity by category), military strength, **known technologies**, **interests** (marrow, land, trade, faith), **opinion** of every other faction, and **leader personality**. They act on weekly ticks using utility AI: trade, expand, demand, ally, spy, declare war, copy technology.

### 10.4 Consequences of Sovereigns
When a Sovereign falls, its region's state changes:
- ★ **Ossuant absorbed:** the dam breaks and the river returns (the terraces can now be irrigated, and the Reedmire floods and expands). Mireback herds migrate down the valley. Thistlehounds follow them. Gnawlings lose their dry warrens and raid the settlement more for one season. The *Vale's marrow pool loses its keeper*, so stray Sered may appear months later (Arc II hook).
- **Ossuant spared (alternative):** Ossuant becomes an ally. It keeps the dam but agrees to open a sluice in exchange for the settlement keeping Gnawlings away from its lake. You get less water, but the ecosystem stays stable, and you get no Mantle. *The irrigation project then has to work with a smaller flow, which means better engineering.*
- Neighbouring factions react to a Sovereign's fall: new land is open to claim, and the person who did it gets a reputation.

### 10.5 Events
Weather and disasters (droughts, floods, storms, blights), migrations, Sere incursions, envoys, refugees, plagues, festivals. Events are generated *from sim state* (a drought makes your channels valuable; overcrowding makes plague more likely), not drawn from a random deck.

---

## 11. Diplomacy, trade and war (Phase 3+)

- **Reputation** per faction, based on what they *observe*: your technology, military, treatment of Marrowkin, use of marrow, and your Germ nature.
- **Envoys** are actual characters who travel to your settlement and talk with you and your citizens. What they see in town affects their report.
- **Trade:** physical caravans along routes, with goods exchanged at a market building. Roads and bridges change routes. Bandits and monsters threaten caravans.
- **Agreements:** trade pacts, knowledge exchanges, non-aggression, alliances, vassalage. Each is a set of enforceable sim rules.
- **Espionage:** spies (yours and theirs) are citizens with hidden loyalties. They copy designs, sabotage, recruit unhappy citizens, or report on the Germ.
- **War:** campaigns are simulated at army level (strength, supply, morale, technology modifiers). Battles near the player become **playable action battles** where your personal power matters greatly, but you can only be at one front.

---

## 12. How evolution and civilization reinforce each other

| Civilization → Evolution | Evolution → Civilization |
|---|---|
| **Anchor capacity** comes from bonds. Loyal citizens let you carry more Dissonance, so you can integrate more alien and more powerful traits. | **Labour forms:** Mantles and traits make you a super-worker (Ossuant digs and hauls, Burrow Claws mine, Wing Membranes survey). |
| **Viscera sites** need civilization projects: a heated shaft through glacier ice to the Pulse, a scaffold tower into the sky-rift to the Membrane, expeditions with supplies and specialists. | **Survey senses** find deposits, water tables and fertile soil, which starts every industry. |
| **Medicine and philosophy** (Wed healers, scholars, records) reduce Dissonance and build Anchors. A library of your own history literally keeps you sane. | **Pattern study:** naturalist citizens study your absorbed patterns to create materials (Mire Plate leather, Thistle-fibre rope), medicines, and tamed beasts. |
| **Craft** creates graft-enhancers: Skarn alloy implants, Tollen marrow-filters (a later trait-socket expansion). | **Viscera as infrastructure:** quickened fields, Gates, gravity cranes, Enclaves. These need maintained buildings and trained people, which ties them to the civilization. |
| **Defence and logistics** mean your kingdom holds its ground while you are away. You can only be in one place. | **Protection and deterrence:** Sovereign-class power changes diplomacy. Neighbours fear, court or ally with you. |
| **Stabilisers** (late technology: wards, reality anchors) let you use Viscera near your own fields without scarring them. | **World Scars:** misused powers damage land and marrow, so the civilization pays for your recklessness. |

**Late-game balance rule:** the strongest personal actions (Gates, Enclaves, quickened harvests, a war-winning Keel collapse) are *only sustainable* with civilization support. The strongest civilization actions (stopping the Thinning, winning a multi-front war, the Living Compact) *need* the Heir's powers at key moments. Neither progression can be ignored.

---

## 13. Narrative direction

### Tone
Wonder and grounded struggle. Body-horror exists but is handled with curiosity rather than gore. Dry humour from Wren's engineer's eye on a fantasy world ("this dam is structurally impressive and morally indefensible"). Real stakes for people.

### ★ Arc I: "Wending Vale" (introductory arc, 2–3 hours)
1. **Waking (tutorial):** the Germ awakens in the sinkhole. Engulf small creatures, learn Tendril Lash, Marrow Sense, rolling. First Unravel: a Gnawling scavenger, which gives **Echo Throat**. Your first word.
2. **The Refugees:** Thistlehounds attack a column of refugees on the dry riverbed. Save them. They are terrified of you. *Maeve's first decision is whether to trust you.* Their wagon is broken, so they stay the night in the sinkhole.
3. **The Hearth:** gather stones and wood with the refugees and build the Hearth together. You can't order them yet; you can only help and suggest. The citizen sim begins.
4. **Shelter before the wet season:** stake and build a **Longhouse** in stages (the timber chain: felling, hauling, Sawpit concept → design with Old Jory and Sabine). Gnawling raids hit the stockpile. Do you fight, guard, build a shed, or parley with the warren?
5. **The Dry Terraces:** Ottilie's crops on the Sallow Terraces are failing. Why is there no water? Following the dry riverbed leads to **the Weir** and **Ossuant**.
6. **Ossuant:** the boss fight. Then the choice: **absorb** (Reconciliation, Mantle, the river bursts free) or **spare** (an alliance and a smaller, managed flow).
7. **Water Work:** the irrigation project (§8.4) with Bek, Ottilie and Sabine. Experiment, fail, improve, succeed. The terraces turn green.
8. **Epilogue: Watchers.** A harvest celebration. Nessa finishes the first page of the settlement's ledger. On the ridge, a rider in Calder's colours watches the new channels shining in the sun, and rides away.

### Story system
Arcs are made of **beats** triggered by **world-state conditions** ("the Longhouse is complete", "the river is flowing", "Maeve's Trust ≥ 40"), not by a linear quest index. This way the story responds to the simulation and the order of beats can vary.

---

## 14. AI layer (optional, never authoritative)

- **Default:** all dialogue comes from **authored and templated lines** built from sim state (needs, memories, relationships, current job, recent events). The game is fully playable offline.
- **Optional LLM provider** (local first, e.g. Ollama on desktop; any OpenAI-compatible endpoint configured by the player). Used for:
  - Free-form conversation with key citizens and envoys.
  - Phrasing citizen suggestions ("we could raise water to the top terrace with a wheel").
  - Flavour for negotiations and generated event text.
- **The contract:** the LLM receives a **context snapshot** and may return speech plus **intent proposals** from a whitelist (propose an idea, request a role change, share a rumour, accept or decline a proposal). Every intent is **validated** by the sim as a normal Command. Invalid intents are dropped, and the line falls back to a template.
- No LLM call for routine behaviour. It is rate-limited, cached, and only triggered by player-initiated conversations or rare events.

---

## 15. Presentation and UI

- **HUD:** health, marrow, Coherence (only while in a Mantle), Dissonance (subtle, shown on the protagonist and in their voice rather than as a bar, until the player learns it). Compass and minimap carried over from the current build.
- **No global resource bar.** Settlement state is read in the world, through **overlays** (toggle a lens: stockpiles, jobs, moisture, fertility, ownership) and the Steward's ledger.
- **Journal of the Body:** traits, grafts, synthesis discoveries, Attunement.
- **Journal of the Settlement:** citizens (portraits, memories you know about, relationships), known designs and who holds them.

---

## 16. Vertical slice: definition of done ★

| Requirement | Slice content |
|---|---|
| One original protagonist | Wren / the Germ, with base abilities, grafting and one Mantle |
| One explorable region | Wending Vale (about 600 × 600 m, 6 points of interest) |
| One small settlement | Built at the sinkhole from the Hearth outward |
| 10–15 simulated citizens | 12 founders plus up to 3 arrivals, with full needs, skills, memory, and job utility |
| Three ordinary monsters | Thistlehound, Mireback, Gnawling, each with an ecological role |
| One significant boss | Ossuant, three phases plus Reconciliation, with an absorb/spare choice |
| One absorption progression | Patterns from all 4 creatures, about 8 traits, 3 synthesis combos, the Ossuant Mantle, Attunement, one Integration |
| Physical resource gathering | Trees, stone, berries, hunting, all as items |
| One production chain | Timber: fell → haul → sawpit → planks → build |
| One staged construction system | Blueprints with stages, delivery and work. Longhouse plus 8 other designs. |
| One meaningful technology | Irrigation, through the full pipeline, with measurable yield impact and dissemination |
| Small introductory arc | Arc I, 8 beats, world-state driven |

**Slice success test:** a new player can describe at least three things that happened in their settlement *that they did not directly cause*, and at least one decision they made with both their body and their people.
