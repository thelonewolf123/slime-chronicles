# NPC AI: What Exists Today, and How to Make the Valley Feel Alive

Status: design doc written 2026-12-10, **implemented the same day** (see §9 for what was built and where).
Scope: the villagers (the six story characters and five others), plus how they react to Ethan, to each other and to danger.

---

## 1. Summary

- **What works:** the villagers already run on a deterministic colony sim, and it does a lot well.
  - They have needs (food, rest, social, purpose) and a mood.
  - A utility AI picks between eating, sleeping, chatting, working and resting.
  - They take jobs from a job board, forage, build on their own, ask Ethan for help, and go gathering with him.
- **Why they still feel lifeless:** they barely react to anything outside their needs.
  - They don't notice Ethan unless he talks to them.
  - They can't be hurt, can't defend themselves and never die.
  - They don't gossip and keep no grudges.
  - They have nothing like the witness, reputation and crime systems that make Red Dead Redemption 2 or GTA towns feel aware.
  - Several fields that would support this already exist on every villager but nothing uses them: `fear`, `loyalty`, `safety`, `memory`, and per-villager `trust`.
- **What the research suggests:** "Beehive" is almost certainly **Beehave** (bitbrain/beehave), a behaviour-tree addon for Godot.
  - It's a good fit for the moment-to-moment layer: perceiving, reacting, fighting, fleeing, barking.
  - It's a poor fit for the life simulation. That has to stay deterministic so saves and tests stay exact.
  - The plan is to keep both: the sim decides what a villager is doing with their day, and a behaviour tree on each nearby NPC decides how they react right now.

---

## 2. Research

### 2.1 Beehave (the "Beehive" plugin)

| | |
|---|---|
| What it is | A behaviour-tree addon for Godot. Trees are built from nodes in the scene tree and attached to an actor. Every tick, each leaf returns SUCCESS, FAILURE or RUNNING. |
| Tooling | A runtime debug view in the editor, and a performance monitor. |
| Version and license | 2.9.2, listed for Godot 4.5. MIT license. |
| Risk | This project runs Godot 4.7.2, which is newer than the listed 4.5. A forum user mentioned compatibility issues on a new Godot release, so check the issue tracker and try it in a branch first. |
| Repository | github.com/bitbrain/beehave |

**How it fits here.**
- **The problem:** a Beehave tree runs every frame on a node, using frame time and whatever randomness the actions use.
- **Why that matters:** our simulation (`Sim`, `SimWorld`, the systems) must give exactly the same result every time:
  - saves reload bit-for-bit
  - tests replay with the same seed
  - the village keeps living while it's off screen
- **The rule this gives us:**
  - Behaviour trees run only in the presentation layer, on NPC nodes near the player.
  - They change the world only by sending sim commands, never by writing state directly.
  - Anything that has to persist (a grudge, a death, suspicion) is sim data.
- **Alternative:** a small hand-written behaviour-tree or state machine in GDScript, about 300 lines, with no dependency risk. Recommendation: try Beehave first for its debugger. If it misbehaves on 4.7, fall back to the hand-written version with the same tree layout.

### 2.2 What makes RDR2 and GTA NPCs feel real (design reference)

These are the patterns widely credited for those games' "living world" feel. They're our targets, and none of this is copied content.

1. **Perception, not omniscience.** NPCs react to what they see and hear (a gunshot, a fight, a body, someone running), within limited sight cones and hearing radii.
2. **Witnesses carry the news.** A crime only matters if someone saw it and reports it, or the body is found. Silence a witness, or have none, and nobody knows. That gives the player real choices.
3. **Graded responses by personality.** Bold people confront, timid people flee or cower, friends of the victim join in, children and the elderly hide.
4. **Escalation and cool-down.** A shove draws "Hey, watch it!", a second one starts a fight, a killing brings the law or a mob. Tension then fades over time unless it's fed.
5. **Reputation that follows you.** RDR2's honour and town recognition change greetings, prices and who will help you.
6. **Ambient life between players' actions.** Personal routines, chores, NPC-to-NPC conversations, arguments, greetings, reactions to weather, and small "barks" (one-line comments on what's happening).
7. **Memory.** NPCs remember what you did to them specifically, and their friends hear about it.

---

## 3. Architecture today

```
┌──────────────────────── Sim (deterministic, saved) ─────────────────────────┐
│  SimWorld stores: citizens, jobs, items, containers, sites, fields, forage, │
│  flags.village …   Systems tick on a cadence (DT = 10 ticks, HOUR = 450).   │
│  CitizenSystem · JobSystem · VillageSystem · ForageSystem · KnowledgeSystem │
│  ConstructionSystem · FarmSystem · FoodSystem · WorkshopSystem · …          │
│  Changes only via commands (Sim.execute / Sim.validate); events → sim_event │
└──────────────────────────────────────────────────────────────────────────────┘
             ▲ commands                                   │ state + events
             │                                             ▼
┌──────────────────────── Presentation (per frame, not saved) ─────────────────┐
│  NPC nodes (6 story characters): follow their citizen record, play anims,    │
│  hold position for story cues.  CitizenBody (other 5 villagers).             │
│  Story / NpcDirector / VillageRequests / DialogueUI / Subtitles / HUD        │
│  TimeControl (speed, rest)                                                   │
└──────────────────────────────────────────────────────────────────────────────┘
```

- One day is 10,800 ticks (18 real minutes at 1×). One game hour is 450 ticks.
- Actor 0 is the system and actor −1 is the player. Commands sent by villagers would use the citizen's id.

### 3.1 The citizen record (the data a villager has)

| Field | Meaning | Used today? |
|---|---|---|
| `key`, `name`, `people`, `role`, age (from defs) | Identity. The cast keys are mira, ben, elsie, tom, clara, nina (age 8), garth, ivy, wen, rowan, hana. | Yes |
| `pos`, `target`, `path`, `activity`, `until`, `partner`, `hold_until` | Movement and current activity. | Yes |
| `needs` {food, rest, social, safety, purpose} (0–100) | Decay per day: food 60, rest 70, social 35, purpose 25. Safety doesn't decay; it drifts toward 70. | Safety is effectively unused |
| `mood` (0–100) | A weighted blend of the needs, −45 when starving, +5 after a hot meal. | Yes |
| `health` (0–100) | Only starvation lowers it. | Partly (no injuries, no death) |
| `temperament` {diligence, boldness, warmth, curiosity, pride} | Personality, 0 to 1. | Diligence (work drive) and the pitch axes. Boldness and warmth are unused. |
| `skills` | Hauling, felling, masonry, teaching and so on. | Yes (job rates) |
| `knows` | Mastery of the ideas Ethan taught. | Yes |
| `trust` (per villager, 0–100) | Moved by knowledge pitches, lessons and refusals. | Partly |
| `loyalty`, `fear` | Placeholders. | **No** |
| `opinions` {citizen_id: −100..100} | Rises by 1 per chat. Never falls. | Partly |
| `memory` (last 8 notes) | "talked with X", "departed". | Stored, never read or shown |
| `status` | present or departed (leaves after 2 unhappy days). | Yes |
| `starving`, `unhappy`, `meal_bonus_until`, `bed` | Counters and links. | Yes |

---

## 4. What exists today

### 4.1 Daily life (CitizenSystem, every 10 ticks)

| Behaviour | Detail |
|---|---|
| Utility decisions (`_decide`) | Scores each option and picks the best one. **Eat:** when food is low. **Sleep:** at night (21:00 to 5:30), or for a daytime nap when rest drops below 35. **Socialise:** with the partner they like most. **Work:** a waiting job scores 0.35, plus a purpose drive, plus how urgent the village's top need is, scaled by diligence. **Rest:** sit by the fire, or near their own sleeping spot. **Wander:** 30% of idle choices. |
| Sleep and wake | Each villager wakes at a fixed time between 5:30 and 7:00, so the camp stirs gradually. Beds recover rest 25% faster than the ring around the fire. |
| Eating | At the camp stores, or the nearest stockpile with food. Cooked meals give a mood bonus. |
| Socialising | Two villagers meet halfway (kept clear of fires) and talk for half an hour. Social need rises, opinions rise by 1, and each gets a memory. |
| Children | Nina plays rather than works, except for lessons booked for her. |
| Departure | Two days of mood below 25 and the villager leaves the settlement. |
| Fire safety | Walk targets are kept out of lit hearths (`ConstructionSystem.clear_spot`), and paths bend around fires (`around_fires`). |
| Holds | `citizen_hold` freezes a villager in the sim while a story cue or conversation needs them. |

### 4.2 Work (JobSystem, VillageSystem, ForageSystem, KnowledgeSystem)

| Behaviour | Detail |
|---|---|
| Job board | Job kinds: haul, fell, quarry, supply, craft, deliver, build, repair. Farming: till, sow, water, harvest, pull pests. Lessons: lesson, attend. Plus forage. Claims are scored by skill and distance. Tools are fetched and returned. Jobs time out. |
| Hauling | Loose items within 40 m of camp, near the gathering party, or flagged `fetch` (foraged) get carried to the stockpiles. |
| Village council | Hourly from 7:00 to 18:00, when autonomy is on. It marks trees and outcrops when short of wood or stone, stakes a lean-to or longhouse when short of beds, builds a sawpit once that idea is known, and lays out an 8×8 m field. It skips designs the story keeps for Ethan. |
| Foraging | When short of firewood, food or stone, villagers gather the nearest untaken wild find within 130 m and carry it home. |
| Village trust | Starts at 15. Tiers: Wary (0), Accepted (25), Trusted (50), Kin (75). Earned from quests (+6), solved requests (+8), hauling (+0.5, capped at 3 a day), and knowledge grants and pitches. An expired request costs 2. |
| Requests | The most urgent need is voiced by the villager who cares most: Mira for food, Ben for firewood, Clara for shelter, Elsie for fields. They show "!" from 7:00 to 20:00. A request lapses after 24 h if never accepted, and costs trust if accepted and still unsolved after 48 h. |
| Gathering party | From Accepted (1 helper), Trusted (3) and Kin (4). Helpers follow Ethan, work within 25 m of him and carry what he drops. They go home at 19:00 or when hungry or tired. |
| Knowledge | Ethan pitches ideas to villagers. Acceptance depends on temperament. Lessons spread skills. Big ideas need village trust: irrigation needs Trusted, the lift-wheel needs Kin. |

### 4.3 Presentation (NPC nodes, CitizenBody)

| Behaviour | Detail |
|---|---|
| Following the sim | Each NPC chases a point about 1.4 m ahead along its sim path, so walking is smooth. It runs to catch up and jumps only when off-screen. |
| Animations | Idle, Walk, Run, Work (facing the job), Eat, Talk (facing the partner), Sleep (lying down, with "Zz"). |
| Stuck fallback | If an NPC is blocked within 4 m of its spot for about 1 s, it acts from where it stands. |
| Ethan's interactions | Greet radius 5 m. Interact to talk. Name labels within 12 m. A "!" for story cues and requests. |
| Dialogue | `Story.play_lines` with choices. The dialogue closes if the speaker walks too far away. |
| Ground guard | NPCs found under the terrain are snapped back to the surface. |

### 4.4 Around the NPCs

- **Time:** speeds of 1×, 2×, 4× and 8×. Resting at a fire or bed from 19:00 to 05:00 skips to 6:00. Talking, getting hurt or nearby danger drops time back to 1×.
- **Hints:** each tutorial hint shows for 7 s and stops once that action has been used 3 times.
- **The world:** dropped items persist. Wild finds stay taken; deadwood regrows in 3 days, berries in 4, stone never.

### 4.5 What's missing

| Missing | Effect on feel |
|---|---|
| Perception | Villagers never look at Ethan, a fight, a corpse or a noise. |
| Combat involving villagers | Ethan's attacks only hit the `enemies` group, so villagers are invulnerable and reactionless. |
| Danger to villagers | Enemies never target villagers, so `safety` and `fear` mean nothing. |
| Death and grief | Nobody can die (apart from leaving), so there's no loss and no funerals. |
| Memory and gossip | Notes are stored but never read. Nobody tells anyone anything. |
| Reputation with Ethan | Village trust is one number. Individuals don't remember Ethan helping or hurting them. |
| Negative relationships | Opinions only go up. There are no rivals, arguments or grudges. |
| Ambient barks | Villagers say nothing unless spoken to. |
| Group behaviour | No crowds gathering at events and no mutual defence. |

---

## 5. Proposed features: making them feel alive

Each feature lists its behaviour, the data it needs, and where it lives: **sim** (deterministic, saved) or **node** (per frame, behaviour tree). An acceptance test is listed where useful.

### 5.1 Perception (node, feeding sim facts)

- **Sight:** a 110° cone, 25 m by day and 10 m at night (more near fires). It's blocked by terrain and building colliders, checked with a cheap raycast every 0.3 s.
- **Hearing:** each event has a radius.

  | Event | Radius |
  |---|---|
  | Combat hit | 20 m |
  | Scream | 35 m |
  | Ethan's skill or burst | 25 m |
  | Tree falling | 30 m |
  | Normal footsteps | 3 m |

- **Head look-at:** NPCs turn their heads to track Ethan within 6 m, and to track anything loud.
- **Stimuli:** each perceived stimulus is `{kind, source, pos, time, seen|heard}`. Important ones are sent to the sim as `witness` commands, so they persist and can spread.
- **Acceptance:** an NPC whose back is turned 10 m away doesn't react to a quiet action, but does react to a hit.

### 5.2 Personal memory and opinion of Ethan (sim)

- **Per-villager memories:** a list of events, `{tick, kind, subject, about, weight, source: seen|told|found}`, capped at about 24, with older weak memories forgotten first.
- **Kinds:**

  | Positive | Negative | Neutral |
  |---|---|---|
  | `helped_me` | `hit_me` | `saw_kill` |
  | `fed_camp` | `hit_friend` | `found_body` |
  | `saved_me` | `stole` | `heard_rumour` |
  | `gift` | `killed` | |

- **Opinion of Ethan:** a per-villager number from −100 to 100, the sum of weighted memories decaying over days. Village trust stays as the aggregate, derived from opinions plus quests.
- **Opinions of each other** can fall: arguments, a friend who hurt them, competing for the same job or bed.
- **Show memory:** the journal's villager page lists what each one remembers ("Ben remembers you carried firewood for him"). Barks reference memories.

### 5.3 Gossip (sim)

- **Spreading:** during a chat, each villager may pass on their heaviest unshared memory.
  - The listener stores it as `told`, at 60% of its weight.
  - Their warmth raises the chance they pass it on, and their curiosity raises the chance they listen.
- **Distortion:** each retelling can blur the detail. "Ethan killed Ivy" can become "Ethan had something to do with Ivy". That's a deterministic roll on the sim rng.
- **Speed:** news reaches the whole camp in about a day, or faster at the evening fire.
- **Acceptance:** one witness and no intervention means 80% of the village has the memory within 24 game hours.

### 5.4 Being hit: accident, escalation, mutual defence (node → sim)

Today Ethan's attacks don't touch villagers. This change makes villagers hittable: the `villagers` group gets `take_hit`, and health lives on the citizen record.

| Step | Behaviour |
|---|---|
| First hit (accident) | Flinch animation, a "Hey! Watch it, little slime!" bark, memory `hit_me` at low weight, opinion −5. No hostility. A forgiveness window of 20 s starts. |
| Second hit within the window | Anger. Bold villagers (boldness ≥ 0.6) confront: they face Ethan, shout, and push back for minor damage. Timid ones flee toward camp shouting. |
| Third hit, or real damage | Hostile. The villager fights (bold) or flees (timid) until Ethan backs off 15 m or they're hurt. |
| Allies join in | Witnesses within 15 m who like the victim (opinion ≥ 20, boldness ≥ 0.4) join the fight. **Outside camp** (gathering party, foraging) the whole party turns on Ethan together. Children and Granny Wen never fight: they hide or run for help. |
| Calming down | Hostility fades after 30 s with no further hits and Ethan at a distance. Memories and opinion penalties remain. |
| Story characters | Required story characters are knocked out instead of killed ("down" state). They recover after an hour and keep the memory. |

- **Villager stats:** health 100. Fists do small damage. Anyone holding a tool (axe, pick, hoe) gets a weapon bonus. Rowan, the watch, is the trained fighter.
- **Acceptance:** one hit gives a bark with no hostility. Three hits within 20 s by a bold villager turns them hostile. With 3 party members out gathering, all 3 engage.

### 5.5 Killing a villager: suspicion and consequences (sim)

- **Death:** status `dead`. The body stays as a world object until buried.
- **Witnessed:** each witness gets `saw_kill` at the heaviest weight. They flee toward camp and *report* (a sim job, "report"). When they arrive, the village state jumps. A witness who is killed before reporting carries no news. That's deliberate: it's the dark choice in games like RDR2 and GTA.
- **Unwitnessed:** the absence is noticed. The victim misses meals or sleep, so friends grow worried. Searchers go out to their last known job spot. Finding the body adds `found_body`.
- **Evidence:** suspicion rises if Ethan was the last one seen with them (memory of the gathering party), if the victim went out with Ethan and didn't come back, or if Ethan's attack sounds were heard nearby.
- **Village states** (an aggregate of individual suspicion and opinion):

  | State | Effects |
  |---|---|
  | Calm | Normal life. |
  | Uneasy | Fewer greetings, children kept close, no new party members, requests paused. |
  | Suspicious | People whisper when Ethan passes. Rowan follows him around camp. Trust gains are halved. Knowledge pitches are refused. Doors and stores are "closed" to him. |
  | Hostile | Confronted on sight. Bold villagers attack and the rest flee. The village defends its stores. |
  | Exiled | Ethan isn't welcome. The story offers a reconciliation path, or a darker branch. |

- **Grief:** friends (opinion ≥ 20) lose mood for days and get a `mourning` activity at the grave. A funeral happens at dusk the next day and everyone attends. Gossip of the death is permanent.
- **Atonement:** tension decays slowly with time and kept distance. Faster routes: confess (dialogue), hand over gifts or food to the stores, take on a labour quest, attend the funeral. Each lowers suspicion and restores opinions partly, never fully.
- **Acceptance:** a witnessed kill makes the village Suspicious within 1 game hour (once the witness reaches camp). An unwitnessed kill with no evidence leaves it Uneasy at most, after the body is found.

### 5.6 Danger from the wild (sim + node)

- **Enemies hunt villagers:** villagers become valid enemy targets outside camp, and at camp during raids.
  - Safety drops sharply when a villager sees an enemy.
  - Fear rises, and timid villagers flee. A villager who stays in danger long enough is injured.
- **The alarm:** a scream or bell call spreads within 35 m. Villagers gather at the fire and Rowan takes up a defensive position. The party drops its work and returns to Ethan.
- **Injury and care:** an injured villager limps, can't work, and is tended by Wen (a new "treat" job), with herbs used up.
- **Gratitude:** saving a villager gives `saved_me`, the largest positive memory, which spreads by gossip.

### 5.7 Ambient life (sim schedules + node barks)

- **Personal routines:**

  | Villager | Routine |
  |---|---|
  | Mira | Walks the camp at dusk, checking stores and people (a "patrol" activity) |
  | Granny Wen | Tells stories at the fire after dinner, and the others gather |
  | Old Tom | Whittles on a log |
  | Nina | Plays tag with whoever is free, and follows Ethan around curiously |
  | Hana | Cooks at mealtimes |
  | Rowan | Keeps the night watch |

- **NPC-to-NPC conversations you can see:** short exchanges between villagers, drawn from line tables per topic (weather, food, gossip, the weather sitting in memory, Ethan). Shown as subtitles in a speech bubble within 8 m. A chat between two who dislike each other can become an argument, with angry gestures, opinion −3, and someone storming off.
- **Barks** (single lines, about a 30 s cooldown per villager, triggered by what's happening):
  - greeting Ethan, flavoured by opinion
  - hunger ("Is there nothing left in the stores?")
  - rain
  - a tree falling
  - Ethan absorbing something nearby ("…did it just eat that?")
  - Ethan's form changing
- **Weather and light:** in heavy rain villagers walk faster, shelter under roofs, and huddle around the fire. Torches are carried at night.
- **Small gestures:** stretching on waking, waving at someone passing, sitting on logs or benches (sit points on buildings), wiping their brow while working, warming their hands at the fire.

### 5.8 Reacting to Ethan (node + sim)

- **Context actions, as in RDR2:** near a villager, a short press is **Greet** and a held press is **Antagonise**.
  - Greet raises opinion by a little, at most once a day per villager.
  - Antagonise lowers it, and can start an argument or a confrontation.
  - On a controller both sit on Interact: tap and hold.
- **Recognition:**
  - Villagers stop and stare the first time they see a new Ethan form.
  - Children follow him.
  - Wary villagers keep their distance when village trust is below Accepted.
- **Personal space:** villagers step aside when Ethan pushes through, and grumble if he keeps bumping them.
- **Gifts:** dropping food or tools at a villager's feet gives `gift`.

### 5.9 Life cycle (sim)

- **Newcomers:** a refugee arrives when reputation and beds allow. Arrivals use the existing `arrives` field.
- **Departures:** these exist already. Add a goodbye scene, and gossip about why they left.
- **Births and ageing:** out of scope.

---

## 6. Technical plan

### 6.1 Layers

| Layer | Owns | Determinism |
|---|---|---|
| **Sim** | Memories, opinions, suspicion, village state, gossip, deaths, injuries, reports, schedules, safety and fear | Deterministic and saved. Changed only through commands. |
| **Node: Beehave tree on each NPC within 60 m** | Perception, look-at, barks, flinch, confront, fight, flee, hide, "down" state, play anims | Per frame, not saved. Sends commands such as `witness`, `npc_hit`, `npc_killed`, `bark_said`. |
| **Far NPCs (beyond 60 m)** | Only the sim. No tree runs. | |

### 6.2 Proposed tree for an NPC

```
Selector (root)
├─ Dead / Down            → play pose, do nothing
├─ Hostile                → Sequence: pick target → Selector(fight if bold | flee to camp)
├─ Danger seen            → Selector(raise alarm + flee | defend if Rowan)
├─ React to stimulus      → Sequence: turn/look → bark → (approach body | flinch | stare)
├─ Story cue / dialogue   → hold, face speaker (existing NPC cue code)
├─ Party member           → follow / work near Ethan (existing sim-driven)
└─ Follow sim             → existing _process_village (walk, anim, activity)
```

### 6.3 New sim pieces

- **`SocialSystem`** (hourly, plus per chat): memories, decay, gossip, opinion of Ethan, arguments.
- **`CrimeSystem`** (every 10 ticks): `npc_hit`, `npc_killed`, `witness`, report jobs, missing-person checks, body discovery, suspicion, village state, atonement.
- **`DangerSystem`:** safety and fear, alarms, injuries, Wen's "treat" job.
- **Citizen record additions:** `opinion_ethan`, a fuller `memory` and `health` with injury states, `down_until`, and `dead`. Plus new village-wide state for suspicion.
- **Story guard:** each required story character is flagged `essential`, which means they get knocked down instead of killed.

### 6.4 Performance

- Behaviour trees run only within 60 m, which is at most 11 villagers.
- Perception raycasts are staggered across frames, about 3 a frame.
- Gossip and memory work is hourly and small: 11 villagers × 24 memories each.

### 6.5 Tests (following the existing `tools/test_*.gd` style)

| Test | What it checks |
|---|---|
| `test_witness` | Field of view and hearing radii, and the `witness` command. |
| `test_hit_escalation` | Accident, then anger, then hostility. The forgiveness window. Party members join out in the wild. |
| `test_crime` | Witnessed versus unwitnessed kill. The report reaching camp. The village state. Grief and the funeral. Atonement decay. |
| `test_gossip` | Spread rate and distortion, deterministic under a fixed seed. |
| `test_danger` | An enemy near villagers, safety and fear, the alarm, Rowan defending, injury and treatment. |
| `test_ambient` | Routines happen at their hours. Barks respect cooldowns. |

---

## 7. Suggested order

1. **Perception and barks.** Look-at, greet barks and reaction barks. This is the biggest gain in "aliveness" for the least risk.
2. **Memory, opinion of Ethan, gossip,** shown in the journal.
3. **Being hit:** escalation, mutual defence, and knock-downs for essential characters.
4. **Death, witnesses, suspicion,** village states, grief and atonement.
5. **Danger from the wild,** alarms, injury and healing.
6. **Ambient routines and visible NPC-to-NPC conversations.**
7. **Greet and Antagonise,** gifts, and personal space.

Phase 1 decides it: either Beehave on Godot 4.7, or the hand-written tree with the same layout.

---

## 8. Open decisions

1. **Can story characters die?** The recommendation is that required story characters (Mira, Ben, Elsie, Clara, Old Tom) are knocked out, and only the other five can be killed. Nina, as a child, can never be harmed or targeted.
2. **How harsh is exile?** It could be a soft reset through an atonement quest, or a permanent darker story branch.
3. **Is Rowan the law?** RDR2 has sheriffs and bounty hunters. Here Rowan, the watch, could follow and confront Ethan, with no bounty system.
4. **Voice:** new barks would be text only unless more lines get voice recordings, which costs money.
5. **Beehave or hand-written:** decide after a 1-day try on Godot 4.7.

---

## 9. As built (2026-12-10)

The open decisions in §8 went with the recommendations: story characters are knocked out, only Garth, Ivy, Wen, Rowan and Hana can die, and Nina is never harmed. Exile is soft: storing food buys a hearing. Rowan is the watch, with no bounty system. Barks are voiced. Beehave 2.9.4-dev runs on Godot 4.7.

| Piece | Where | What it does |
|---|---|---|
| Social sim | `scripts/sim/systems/social_system.gd` | 24 structured memories per villager, opinion of Ethan (fades 0.15/h), gossip in chats (distorted, about 60% weight), arguments, commands `npc_greet` (once a day), `npc_antagonize`, `npc_gift` (takes what Ethan carries into the stores), `ethan_pos` |
| Crime sim | `scripts/sim/systems/crime_system.gd` | `npc_hit` with witnesses, knock-down (1 h) for essential characters, death and bodies, `saw_kill` and a `report` job, missing-person `search` job after 6 h, `found_body`, grief (2 days), funerals at 18:00 with graves, per-villager suspicion with decay, village states calm, uneasy, suspicious, hostile, exiled, `village_confess`, atonement by storing goods (capped daily) or food while exiled |
| Danger sim | `scripts/sim/systems/danger_system.gd` | `alarm` (35 m: safety down, fear up), fear decay, injury under 60 health (slower, no work), Wen's `treat` job, natural healing, `npc_hurt` from beasts |
| Routines | `CitizenSystem._routine` | Mira's dusk patrol, Wen's 20:00 stories with listeners, Tom whittling 15:00–17:00, Hana cooking 11:00 and 17:00, Rowan's night watch (sleeps 2:00–9:30) and shadowing Ethan when suspicious, Nina playing and tagging along; funerals pre-empt everything |
| Effects | `VillageSystem`, `KnowledgeSystem`, `VillageRequests` | uneasy: no requests or party offers; suspicious: ideas refused, trust gains halved; opinion below −20: they won't go out with Ethan |
| Brain | `scripts/npc/villager_brain.gd` | Beehave tree (reactive selector of reactive sequences): Down, Hostile (fight or flee), Beast (Rowan defends, others flee home), Startled, Wary (keeps 2.6 m off when opinion below −25), Life (ambient barks). Sight cone 110° at 25 m by day and 10 m at night with line of sight; hearing; witnesses; escalation (accident, angry, hostile within 20 s); allies within 15 m and the whole party out in the wild join; bodies get found; V greets or gives, Z antagonises; overheard conversations |
| Beasts | `scripts/enemy/enemy.gd` | `prey`: a beast picks a villager closer than Ethan, `_hurt_target` replaces `Game.damage`, Ethan killing it counts as saving them |
| Ethan's attacks | `forms.gd`, `player.gd` | melee, nova, charge, foxfire and rings also hit group `villagers` (lock-on and aim assist stay enemies-only) |
| UI | `village_mood.gd`, `hud.gd`, `menus.gd` | toasts for every village event, grave markers, Mira's confession dialogue, HUD village-state badge, journal **People** page (status, opinion, the three strongest memories) |
| Barks and voice | `data/defs/barks.json`, `story-src/gen-voices.mjs`, `cast.mjs` | 326 barks, 16 conversations, 4 suspicious conversations, Mira's mood lines; new voices for Garth, Ivy, Granny Wen, Rowan, Hana and Fennick; played positionally from the speaker |

Tests: `tools/test_alive.gd` covers each row above.

---

## Sources

- Beehave repository: https://github.com/bitbrain/beehave
- Beehave on the Godot Asset Library (version 2.9.2, Godot 4.5, MIT): https://godotengine.org/asset-library/asset/1349
- Beehave overview: https://gamefromscratch.com/beehave-behavior-trees-for-godot/
- Godot forum thread on NPC AI, mentioning compatibility issues: https://forum.godotengine.org/t/how-can-i-create-functional-npc-ai-for-a-2d-game/128646
- RDR2 and GTA patterns (section 2.2) are general design observations used as targets, not specifications taken from those games.
