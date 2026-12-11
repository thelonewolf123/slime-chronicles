# Marrowborn: Development Log

Newest entries first. Every test listed here was actually run; results are copied from the runs.

---

## Current status
- **Milestone:** M0 Foundations (in progress)
- **Branch:** `reboot/main` (from `m0-foundation` @ `a6fefae`)
- **Legacy safety:** tags `legacy/slime-chronicles-v1` (`main` @ `5b927fe`) and `legacy/slime-chronicles-wip` (`a6fefae`). `main` and `site/` are untouched.

---

## 2026-12-12: The Great Hall stuck at the frame

**Report:** "how many days will it take for the town hall to be completed? It's stuck in the frame stage."

The Great Hall's five stages need 10 stone, then 6 logs (frame), then 24 + 12 + 10 planks. Simulating the chapter showed it stall at the frame forever, for three reasons:

- **Logs and planks were one need.** The council compared `log + plank` against what sites lacked. With dozens of planks in the stores it stopped marking trees, even though the frame needs logs. It now also checks logs on their own: logs still needed across every remaining stage of every site, plus a sixth of any plank shortfall (the sawpit turns 1 log into 6 planks). Logs lying felled near camp count as on the way.
- **The sawpit ate the frame's logs.** It saws until there are 60 planks. `WorkshopSystem._spare_inputs` now stops a craft from taking stock below `ConstructionSystem.still_needed` (materials for all remaining stages of unfinished sites).
- **Felled logs beyond 40 m were never hauled.** The haul scan is 40 m from camp, but the village fells up to 70 m out. Logs from a tree the village fells, or one Ethan fells within 70 m of camp, are now flagged `fetch` and brought in from any distance.
- **The camp trees can run out** (stumps are permanent now). The council then marks the nearest forest trees within 70 m (`mark_wild_tree`).

**Result:** a fed village finishes the hall about 3 days after staking (it never finished before). Full suite 32/32. Starving villagers work much slower, so feeding the camp matters.

**Test:** new `test_hall_build` checks that the hall completes within 8 days, the sawpit leaves the frame's logs alone, and no felled logs are left beyond the haul radius.

---

## 2026-12-11: Progress saves on its own (Continue was loading an old save)

**Report:** "townhall progress is not getting saved properly: when I close the game it was waiting for logs, when I open it again it's at the rocks stage."

- **Cause:** Continue loads only the `main` slot. The 5-minute autosave wrote the rotating `auto_1..3` slots, which Continue never reads, and `main` was only written from the pause menu, settings and a story skip. Closing the tab therefore threw away everything since the last menu save.
- **Fix (`game.gd`):**
  - `main` is kept current: saved at least once a minute in play, and 3 s after any building milestone (`site_stage`, `building_built`, `building_repaired`, `site_staked`, `tree_felled`, `tree_planted`).
  - It is also saved when leaving: window close, app focus out or pause, and in the browser the tab being hidden or `pagehide`.
  - Timed saves wait while the player is locked (a conversation or cutscene). Leaving always saves.
  - The rotating autosaves are kept as backups.
- **Test:** new `test_save_progress` checks that a hearth's stage reaches the slot with no manual save, the slot stays within a minute, closing saves at that tick, and Continue restores the site exactly.

---

## 2026-12-11: Cutting reach fix

**Report:** "I keep pressing C but it's not working."

- **Big trees were out of reach.** Forest trees are scaled 1.3–3.4×, and their trunk collision (up to 0.8 × scale) stopped Ethan farther away than the 3 m reach from the trunk centre. Reach is now 2.2 m from the trunk's edge (`NatureSystem.trunk_radius`), in both the player's targeting and the `cut_tree` validator.
- **Tapping C now chops.** Each tap lands a swing (at most one per 0.4 s), and progress holds for 1.5 s between taps. Holding still works (one swing per 0.55 s, about 3 s per tree). A press with no tree near says "Walk right up to a tree trunk to cut it".
- Checked with a probe that stands Ethan at the collision edge of the six largest nearby trees and presses the real C key: each tree in reach fell (one probe picked a closer neighbour first). `test_trees` and `test_forestry` pass; full suite 31/31.

---

## 2026-12-10: Cut any tree, plant fastwood, and stumps stay

**Request:** "use forest trees for log, mc can cut trees, if a tree is removed only the trunk should be there, a permanent change; mc should be able to plant a fast-growing tree that is full size in 30 days anywhere there is soil."

### What changed
- **Cutting (hold C, `scripts/player/woodcutter.gd`):**
  - Ethan can fell any standing tree within 3 m: the camp's, a planted one, or any of the ~9,000 baked forest trees.
  - Holding for 3 s brings it down. Letting go early leaves it standing.
  - Three logs drop beside it, to pick up with G.
  - The HUD shows the hint, then "Cutting… n%".
- **Permanent stumps (`NatureSystem`):**
  - Every felled tree leaves a stump forever. The 6-day stump → sapling regrowth is gone, so new trees only come from planting.
  - A forest tree joins the save only once it's touched (cut or marked) with `wild: true`. The save holds the changes, not the whole forest.
  - Its baked model stays until it falls. Then it's hidden for good and a stump is drawn in its place.
- **Marking (M) now reaches the whole forest.** Marking a forest tree beyond the camp ring posts a fell job like any camp tree (`mark_wild_tree`).
- **Planting (hold P):**
  - A fastwood sapling goes 1.6 m ahead of Ethan.
  - The ground must be grass, forest floor or soil (`World.plant_ground`). Sand, rock, snow, paths, water's edge and slopes steeper than about 35° are refused.
  - The sim checks spacing (2.5 m from any tree or stump), and keeps saplings off buildings, stores and fields. Fields laid out later avoid planted trees too.
  - Growth runs exactly 30 days from the planting tick (a knee-high sapling, then a young tree filling out). It can't be cut until it's grown.
  - A young tree felled early gives fewer logs (1 below half grown, 2 from half, 3 when grown).
- **Founding no longer depends on the tree store being empty.** Adoption uses a `trees_adopted` flag, so trees cut before the camp existed don't block the camp ring being adopted.

### Tests
- New `test_trees`:
  - a forest tree is cut by holding C, only its record joins the save, 3 logs drop, the prop is hidden and a stump drawn
  - it's still a stump after 20 days and a trip home, after save/load, and can't be cut again
  - a marked forest tree is felled by a villager
  - planting on soil, spacing, refusals on rock and beyond the valley
  - 0.50 grown at 15 days, a sapling at 29, standing at 30, then cut
- `test_forestry`: the regrowth check now expects a stump 20 days later.
- `bash tools/run_tests.sh`: 30 passed, 0 failed (includes `test_alive` and the `test_story` fix from the entry below).

---

## 2026-12-10: Villagers that notice, remember and react (docs/NPC_AI.md)

**Request:** "npc don't feel alive … if mc accidentally attack an npc they join together and attack mc … if mc kills the person, village become suspicious — implement all of it, use your recommendations, record the voice as well."

### What was built (details in `docs/NPC_AI.md` §9)
- **Three new sim systems,** all deterministic, all changed only by commands:
  - `SocialSystem`: memories, opinion of Ethan, gossip, arguments, greet, antagonise, gift.
  - `CrimeSystem`: hits, knock-downs, deaths, witnesses, reports, searches, grief, funerals and graves, suspicion and village states, confession, atonement.
  - `DangerSystem`: alarms, fear, injuries, Wen's treatment.
- **Routines:** each villager has habits (stories by the fire, the night watch, cooking, whittling, a child at play), and everyone comes to funerals.
- **Brain:** `VillagerBrain` on every villager body, a Beehave tree on top of the sim:
  - sight and hearing, being hit, escalation, allies joining in, fleeing or fighting
  - Rowan defending against beasts, beasts hunting villagers
  - keeping away from Ethan when they distrust him
  - barks and overheard conversations, with speech bubbles and positional voice
- **Decisions** (from §8): only Garth, Ivy, Wen, Rowan and Hana can die, the story cast is knocked out, and Nina is never harmed. Exile is soft. Rowan is the watch.
- **Beehave:** vendored in `addons/beehave` (MIT, commit fe58915) with two local patches so the debugger messages stay quiet when no debugger is attached.
- **Voices:** 381 new recordings (barks, conversations, Mira's mood lines), with new cast entries for six villagers.

### Fixes found along the way
- **Stuck chat partners:** a villager could be pulled into a chat while mid-job and then stand there "socialising" for good. Partners must now be free.
- **Beehave sequences:** a plain `SequenceComposite` resumes a running action without re-checking its condition, so a reaction never ended. Branches use `SequenceReactiveComposite`.
- **Out-of-date sources:** `defs-src/citizens.mjs` and `concepts.mjs` lagged the generated JSON. They are now in sync, so `node defs-src/build.mjs` reproduces it exactly, plus the new `essential` flags.
- **NPCs stuck far from the sim:** an NPC wedged more than 4 m from its sim spot now scrambles toward it, or reappears there when Ethan can't see.

### Tests
- New `test_alive` (≈60 checks): greet, gift, gossip, hits, child immunity, knock-down, witnessed killing and report, village turning suspicious, Rowan shadowing, funeral and attendance, confession, unseen killing and search, alarm, injury and Wen's care, Wen's stories, night watch, the Beehave brain, escalation and allies, a beast hunting Elsie.
- `test_npc_life`: the catch-up check now allows a few more seconds after its ten-hour jump.
- `test_story`: when staking a building, the test now searches out to 26 m. With voiced lines the scenes run longer, the village builds more around its centre, and every spot within 12 m was taken.
- `bash tools/run_tests.sh` with the new voices: 28 passed, 1 failed (`test_story`, stuck staking the storage shed). After the test fix, `test_story` passed on its own (story complete). The suite has not been re-run as a whole since.

---

## 2026-12-10: Wild finds are part of the world (infinite-stone glitch)

**Player report:** "pick up loose stone, go to camp, come back, it's available again — world should feel real, if I drop something it should stay, if a villager picks it up it should be gone."

### Cause
- Loose stone, deadwood and berry bushes were `Devourable` scenery made by the `Spawner`, not sim state.
- Walking more than 120 m away freed them, and coming back re-created every node fresh.
- Each node also respawned on a 240 s timer.

### Fix (`scripts/sim/systems/forage_system.gd`, `ForageSystem`)
- **Saved records:** each find is a record in the sim store `forage`, saved with the world:
  - its kind, position and yield
  - `regrow_days`: stone 0 (never), deadwood 3, berries 4, in `story.json`
  - whether it's taken, when it regrows and who took it
- **Seeding:** the Spawner hands its deterministic list over once (`forage_seed`, ids from 1), including for old saves. After that it only shows finds nobody has taken. A find a villager takes vanishes, and a regrown one reappears.
- **Taking:** absorbing a find sends `forage_take`. A find can't be taken twice ("someone already took it"). The 240 s respawn timer and the `respawn` key are gone.
- **Villagers forage:** when the village is autonomous and short of firewood or food (urgency 0.4 or more), or open sites lack stone, a `forage` job goes to the nearest untaken find within 130 m. Finds keep 50 m or more away from the village. Daytime only, at most 2 open jobs.
- **Carrying it home:** the gatherer drops the yield marked `fetch`, so the haul scan carries it home from beyond its usual 40 m radius.
- **NPCs blocked short of their spot** (a building's collision the sim doesn't model) stop after about 1 s without progress, within 4 m, and act from there instead of walking into the wall (`NPC.SIM_STUCK_TIME`). `test_npc_life` C accepts that, and allows walkers a 3.5 m trail.
- **Already true, now tested:** what Ethan drops stays where he left it. Only food spoils, and anything within 40 m of camp gets hauled to the stores.

### Tests
- New `test_forage`:
  - the world has 220 finds in the sim
  - absorbing a stone takes it, it drops 3 stone, and walking 260 m away and back doesn't bring it back
  - the stone is still gone 5 days later, and still taken after save and load
  - deadwood regrows after 3 days, not after 2
  - with the woodpile empty, a villager (Garth) walks about 100 m, gathers deadwood, and the firewood reaches the stores
  - stone dropped far out is still there a day later

---

## 2026-12-10: Fast-forward, rest until morning, hints that teach then fade

### Time speed (`scripts/core/time_control.gd`, `TimeControl`)
- **Speeds:** 1×, 2×, 4× and 8×, set through `Sim.speed`, so the clock, light, villagers, crops and building all run faster together.
- **Controls:** T on the keyboard, or Pause › Time (the controller's way, since every pad button is taken). A "▶▶ ×4" badge shows top-right.
- **Drops back to 1× on its own:** when a dialogue opens or Ethan is hurt, or when danger is near (a live enemy within 10 m, or one hunting within 30 m). It also refuses to speed up in those cases.
- **Doesn't block:** background subtitles and a story character waiting with a "!". Either could last as long as a quest waits, which would block fast-forward for ages.

### Rest until morning
- **Where and when:** at night (19:00 to 05:00), within 3.5 m of a lit hearth or a finished lean-to or longhouse, Interact shows "Rest until morning".
- **How it runs:** the sim plays at 72× (`Sim.max_steps_per_frame` 14) behind a dimmed screen with a clock. A night takes about 6 s.
- **Effects:** Ethan heals to full and refills lifeblood. He wakes at 6:00, or early when attacked, when danger nears, or on Dash / B.

### Hints are a tutorial now
- **The complaint:** "after picking up something it keeps showing press X to drop."
- **Each hint shows for 7 s per situation** (picking up, carrying, being next to the stores). It never shows again once that action has been used 3 times (`settings.hints_seen`). Placement controls stay up while placing until 3 placements.
- **Setting:** Controls › "Always show button hints" brings them all back.

### Fix found on the way
- **Before:** picking up a loose item a villager had claimed for hauling failed with "Item Is Reserved", even though the hint offered it.
- **Now:** Ethan's pick-up wins and the villager's job is called off.

### Tests
- New `test_time`:
  - T and Pause › Time cycle the speed, and ×8 runs about 80 ticks a second
  - talking or getting hurt drops back to ×1, and time won't speed up mid-conversation
  - no resting in the day or away from a fire
  - a full night simulated (about 3800 ticks), waking at 6:00 healed and unlocked
  - hints show, time out, stay hidden once learned, come back with the setting, and count real pick-ups and drops
- `test_village` waits for the party line on the HUD.

---

## 2026-12-10: Villagers stop looking mindless

Player report: villagers sleep, suddenly wake up and walk, stand in the fire, "a mindless idiot". Each symptom had a concrete cause:

| Symptom | Cause | Fix |
|---|---|---|
| Vanish to sleep, pop up and walk | A sleeping NPC hid its model; everyone woke at exactly 6:00 | Lie down with the model's own `Sleep` animation. Each villager wakes at a fixed time between 5:30 and 7:00 (`_wake_tick`), and the night window now ends at 5:30. |
| Stand in the fire | Cooking jobs walked to the hearth's centre; nav paths ignore buildings | `ConstructionSystem.clear_spot` keeps walk targets out of fires (job walks) and out of all buildings (idle, sleep, eat, chat spots). `CitizenSystem.around_fires` bends paths around a lit hearth. |
| Walk, stop, walk | The sim moves people in one-second steps, and the body jogged to each step then stopped | NPCs and generic bodies chase a point about 1.4 m ahead along the sim path, at a speed that tracks the gap (`NPC.sim_chase_point`), so walking is continuous. |
| Pacing about at random | Idle choice re-walked to a random point every half hour; "work" with no job was mimed at a random spot | New `rest`: settle by the fire (or near their own sleeping spot) for 0.8 to 1.6 h. Strolls are 30% of idle choices and last an hour. |
| Same pose for everything | Story NPCs played Interact/PickUp/Punch, which the villager model doesn't have | Use the model's `Work`, `Eat`, `Talk` and `Sleep` clips. |
| Cook can't reach a hearth once kept out of it | Crafting needed 1.5 m from the workshop centre; the hearth edge is further | `JobSystem._work_reach` adds the fire clearance, and `_walk_to` compares against the cleared spot so the walk isn't re-planned every tick. |
| Walk through the fire to chat | The chat walk set a straight line, skipping the fire routing | Both partners use `_aim`. `around_fires` re-checks each detour leg (`_detour`). |
| Called over at midnight | A request's "!" (and the hold it places) kept the asker up all night | Request cues only show from 7:00 to 20:00. |

### Tests
- `test_npc_life` section F simulates a night and a day with a lit hearth:
  - nobody inside or walking through the fire
  - wake-ups spread over at least 30 minutes, none before 5:30
  - almost no afternoon naps
  - wandering under 25% of idle time (measured: 8%)
- `test_timber` logistics now measures the time to store 6 logs instead of a one-day count (near 2430 ticks against far 4740). Busy villagers finish every tree with either pile, so the old count came out about 7 against 8.
- `test_pad` waits up to about 1 s for the pick-up hint, since items appear on the sim's next step. It was flaky with a fixed 10 frames.

---

## 2026-12-10: NPC AI: one cast, a village that plans, requests, a gathering party, trust-gated ideas (village plan steps 2–5)

### One cast: the story characters are the villagers
- **Before:** the camp had two groups of people.
  - The story NPCs (Mira, Ben, Elsie, Old Tom, Clara, Nina) followed fixed timetables and only pretended to work.
  - The colony sim's 11 citizens did the real work, but under the old story's names.
- **Renaming:** `citizens.json` now uses the God's Heir cast, keeping each old role's skills and temperament:
  - mira, ben, elsie, tom, clara and nina (age 8, a child)
  - garth (digger), ivy, wen (healer), rowan (watch) and hana (cook)
  - `concepts.json`, the tests and a few strings were updated; "Wren" and "the Germ" became Ethan and "the little slime".
- **NPC nodes follow the sim:** once the camp exists, an `NPC` node with a matching citizen walks to that citizen's sim position and acts out its activity (`NPC._process_village`).
  - Activities: working at the job, eating, sleeping in bed, socialising facing a partner, following Ethan.
  - It runs to catch up and jumps only when unseen.
  - `CitizenWorldView` no longer draws a duplicate generic body for these six.
- **Holds:** story moments (the "!" cue, talking, a line on screen) pause the villager in the sim with the new `citizen_hold` command, so nobody walks off mid-conversation.
- **Fall guard:** NPCs can no longer drop under the terrain (Ben fell to y −7453 once).

### Better villager decisions (`CitizenSystem._decide`)
- **Work:** waiting jobs pull villagers in (`WORK_BASE` 0.35, plus purpose, plus the village's most urgent need, scaled by diligence). Before, an idle camp with a full "purpose" meter ignored the board.
- **Naps:** daytime naps only happen when rest drops below 35.
- **Children:** they play instead of working, but still attend their own lessons.

### The council: the village builds on its own (`VillageSystem._council`, hourly, 7:00 to 18:00)
- **Wood:** short of wood for open sites or fuel, it marks the nearest standing trees (and an outcrop when a site needs stone).
- **Shelter:** short of beds, it stakes a lean-to (or a Great Hall).
- **Fields:** with nothing planted and seed in store, it lays out an 8×8 m grain field.
- **Sawpit:** once Ethan's sawpit idea is mastered, it builds one itself, so logs become planks.
- **Story buildings:** designs the story will still ask Ethan to build stay his (`village_policy.reserved`, set by `Story._village_policy`).
- **Autonomy:** the council is off in bare sim tests and switched on by the story.
- **On screen:** plans appear as toasts and in the journal ("Working on by themselves").

### Requests: the village brings its problems to Ethan
- **Who asks:** the most urgent need (0.5 or more), at most once every 36 h each, is voiced by the person who cares most: Ben for firewood, Elsie for fields, Clara for shelter, Mira for food.
- **Asking:** that person shows the "!" and calls Ethan over, and the HUD shows "Village · Ben wants a word with you". Talking to them plays the ask, the request becomes active, and the HUD tracks progress.
- **Outcome:** when the need eases they thank him with +8 trust. An active request left unsolved for 48 h costs 2. Story scenes always take priority over a request cue.
- **Code:** `scripts/story/village_requests.gd`.

### Gathering party
- **Joining:** from Accepted, talking to an adult villager offers "Come gather with me". Party size by trust: 1 at Accepted, 3 at Trusted, 4 at Kin.
- **Behaviour:** members follow Ethan and take work within 25 m of him first, felling what he marks and carrying what he drops, such as firewood from absorbed deadwood, back to the stores. Haul jobs now also cover items near the party.
- **Going home:** at 19:00, when hungry or worn out, or when sent home.
- **On screen:** the HUD lists the party.
- **Fix:** dialogue choices now reach `Events.choice_made`; they were only emitted on the dialogue box itself.

### Big ideas need trust
- Irrigation needs Trusted and the lift-wheel needs Kin before a villager will hear the pitch (`concepts.json` `village_trust`). The sawpit stays open to everyone.

### Tests
- New `test_npc_life`:
  - the cast are villagers, with no duplicate bodies
  - NPCs stand where the sim has them
  - five adults work the board
  - a cue holds a villager, and releasing it lets them go
- `test_village` grew:
  - the council marks trees, stakes a shelter and lays out a field, but not the storehouse kept for Ethan
  - Ben's firewood request: ask, "!", HUD, accept, solve, +8
  - the party: join through the dialogue choice, the size cap, following 70 m out, carrying firewood home, going home at dusk
  - irrigation gated until Trusted
- **Adjusted for busier villagers:**
  - Drought: deaths are counted as events, because farmers now re-sow withered tiles quickly.
  - Forestry: logs split into firewood count as felled timber.
  - Distance: the logistics test runs one day instead of two, now that work starts on day one.
  - Irrigation: the pipeline test starts with a Trusted village.

---

## 2026-12-10: Village trust and needs (village plan, step 1 of 5)

The plan: Ethan helps the village with its problems and slowly earns its trust. Trust unlocks help (gathering helpers, then bigger ideas). The village also grows on its own: Ethan speeds it up and brings knowledge from his world, such as irrigation.
- **No outside AI library:** LimboAI, Beehave and the GOAP addons give each scene node its own brain. The colony sim keeps citizens as plain-data records on fixed ticks, saved and replayed exactly, so the village's planning is written in-house on top of the existing needs, job board, construction, farms and knowledge systems.

### `VillageSystem` (`scripts/sim/systems/village_system.gd`)
- **Record:** lives in `flags.village`, created once the camp is founded. Trust starts at 15.
- **Tiers:**
  - **Wary** (0)
  - **Accepted** (25): one gathering helper
  - **Trusted** (50): a party of three and bigger ideas
  - **Kin** (75): asked about plans

  The unlocks are only described so far; they arrive in steps 4 and 5.
- **Trust sources:**
  - Finishing a quest for the camp: +6, or the quest's own `trust` value.
  - Storing items in the stockpile: +0.5 each, capped at +3 a day.
  - An idea accepted: +2. An idea mastered: +5. An idea refused: −1.
  - `Game.earn_trust(delta, reason, kind)` and the `village_trust` command are open to any other source.
- **Needs**, read every in-game hour and ranked at dawn:
  - food: days in the stores
  - firewood: against 2 a head
  - shelter: beds against people
  - fields: unplanted or dry
- **Events:** `village_trust`, `village_tier` and `village_dawn`.

### On screen
- Toasts for trust changes of 1 or more and for tier changes.
- A VILLAGE trust row in the stores panel.
- A **Village** section in the journal: a trust bar, the current tier and what the next one brings, and what the village needs, most urgent first. The empty "Organs" section (unused in this story) is now hidden, so the journal fits at 720p.

### Tests
- New `test_village`: the wary start, needs reading and ranking, food easing when the stores fill, tier up and down with toasts, the hauling cap, quest trust, the journal section, and trust surviving save and Continue.

### Next steps
2. Village problems become requests that villagers bring to Ethan.
3. The village plans and stakes its own buildings, fields and gathering.
4. Gathering party: helpers follow Ethan, with party size set by trust.
5. Big ideas need trust, and the council favours what Ethan has taught.

---

## 2026-12-10: Controller-only play, hidden stores panel, carry hints

### Whole game on a gamepad
- Pad A now presses any focused button (title, pause, settings, dialogue choices, option lists) and pad B backs out. Godot's `ui_accept` / `ui_cancel` were keyboard-only (`Inputs._build`).
- The knowledge panel used to open only with the N key. It is now in the pause menu (**Knowledge**) and puts focus on its first button when it opens.
- Placing a field: D-pad up / down resizes it. The keyboard still uses `[` `]` or the mouse wheel.
- The "press B again" toast for line buildings now shows the real button for the device.

### Stores panel
- The CARRYING / IN STOCKPILES panel is hidden during play. It shows for 5 s after the player picks up, drops or stores something, or stakes a stockpile, and stays up while the build picker or a placement is active.

### Button hints
- A bottom-right hint shows what the buttons do at that spot, each with a key chip in the device's labels:
  - **Pick up Firewood ×4** while standing over a ground item (D-Pad Down / G), for example after absorbing deadwood.
  - **Drop Firewood**, or **Store Firewood in the stores** inside a stockpile ring, while carrying (D-Pad Left / X).
  - Place / Rotate / Resize field / Cancel during building placement.

### Also
- The skill shows as **Jelly Lash** now; the id `tendril_lash` is unchanged. No voiced line used the old name.

### Tests
- New `test_pad` drives everything with pad events only: title, New Game, the whole Prologue with A, pause, Knowledge, Settings (slider on the D-pad), backing out with B, pick-up and drop with their hints, and the panel hiding.
- Full suite: **24 passed, 0 failed**.

---

## 2026-12-09: Smart story scenes (nobody talks from across the map)

Before this, every quest intro opened a dialogue box the moment the quest began, wherever Ethan was. Now every intro and outro goes through `Story._stage`, and who is in the scene decides when and how it plays:

- **Someone in the world speaks** (an NPC, or a creature such as the Stoneback):
  - **Waiting:** the scene waits. The NPC drops their routine, shows a bobbing "!", turns to Ethan and calls him over (barks like "Over here!") once he is within 34 m. The objective reads "Talk to Elsie" and the marker points at her.
  - **Starting:** the scene starts when he is within 6 m of the NPC (20 m for a creature), or when he talks to the NPC (F). It also has to be a calm moment: no fight within 18 m, no hostile within 10 m (an idle one only holds it for 4 s), and Ethan on the ground.
  - **Camera:** it eases to an over-the-shoulder shot of whoever is speaking (`Events.scene_focus`), pulls in for conversations and looks up at the boss. Speakers turn to face Ethan on their lines.
- **Nobody in the world** (narration, the inner voice, distant shouts):
  - Up to 4 lines play as **subtitles** (`scripts/ui/subtitles.gd`) while play goes on.
  - Longer scenes, or ones with a choice, wait for a calm moment.
- **Lines on a backdrop** (the Prologue flood): a cutscene at once.
- **Overrides** per quest: `intro_scene`/`outro_scene` (`cutscene`, `ambient`, `talk`) and `intro_with`/`outro_with` (an NPC id, or `none`).

### Supporting changes
- Quest enemies now arrive after the intro has played (bosses with `wake_after_intro` still stand there dormant). Kills and pickups made before the intro still count.
- A fallen boss's body stays for the scenes that follow.
- The old "pending outro" path is folded into staging. `outro_pending()` and `marker()` still work.
- A story line and a skill description that still mentioned tendrils were reworded to match the tendril-free slime.

### Voices
- All 164 story lines are voiced (`story-src/gen-voices.mjs`, Gemini TTS).
- New cast in `story-src/cast.mjs`: Ethan, his inner voice, Mira, Ben, Elsie, Old Tom, Clara, Nina, the Stoneback, the rescue worker, the refugees and the Unknown Voice. Ethan's thoughts and the Unknown Voice get a light echo.
- Subtitles stay up until their spoken line ends (`Audio.voice_playing()`).

### Tests
- `test_intro` has a new section H:
  - Elsie does not talk from 128 m away.
  - She waits with her cue, the objective and the marker, and calls Ethan over from 20 m.
  - Walking up starts her scene, the camera frames her, and controls return afterwards.
  - Narration plays as subtitles without locking input.
  - Ben's scene waits while a thornhound attacks and starts after the fight.
- `test_story` walks to whoever a scene waits beside. Both endings complete.
- Full suite: **23 passed, 0 failed**.

---

## 2026-12-09: God's Heir story draft (Prologue to Stoneback)

Adopted `STORY.md` ("God's Heir") as the game's story, as a first draft that runs up to the first boss. Branch `story/gods-heir` (from `main`), not committed yet. STORY.md now takes precedence over the names in NAMING_BIBLE where they conflict.

### What changed
- **Story** (`godot/story-src/story.mjs`, rewritten; build: 4 chapters, 21 quests, 164 lines, 6 NPCs, 4 enemies):
  - Prologue: the flood, then Ethan wakes in the sinkhole.
  - Chapter 1: scavenger, first absorb, refugees and thornhounds.
  - Chapter 2: the camp, the hearth, the Great Hall, the night raid, the storehouse.
  - Chapter 3: Elsie's fields, the water trace, the dam, then the **Stoneback** fight and an Absorb/Spare choice. Ends on "to be continued".
- **Ethan's body**: a semi-transparent sky-blue slime with a darker blue heart showing through. The tendrils were tried, then removed at the user's request; Tendril Lash now flicks out a blue jelly whip.
  - **Tendril Lash** is the starting attack: a cone that hits up to 3 enemies.
  - Absorbing remains grows **organs** (`Game.grant_organ`, `state.organs`, a Journal section). Each organ unlocks a skill or form: Scurry dash, Thorn Burst, Stone Surge and the Stoneback form.
- **New enemy types**:
  - `thief`: raiders go for the camp stores, steal food and run home.
  - `stoneback.gd`: the boss, armoured at the front, weak at the rear roots, exposed for 2.8 s after a slam. Its Rising Earth and Stone Cage pillars are solid.
- **World** (`src/world/valley.js`): a dry riverbed from the reservoir and dam gorge down past the sinkhole crater, with a dry-earth band, dead-tree scatter and new places. Set pieces (`setpieces.gd`): the God's rib arches, vertebrae, the dam with its reservoir, and a pulsing lifeblood glow in the sinkhole.
- **Presentation**: full-screen rain/flood and black backdrops behind the dialogue for the Prologue, "(thought)" lines in italics, the "Lifeblood" bar, and a boss status line.
- **Fix**: enemies now drop their remains *before* `enemy_killed` fires, so a quest that ends on the kill no longer spawns a second, fallback copy of the remains.

### Stoneback model
- A stone golem modelled in Sculta from a reference image and rigged in Blender: 108 rigid boulder parts, about 5.3k tris. Used for both the boss and the player form.
- Its glowing back roots (material `RootGlow`) replace the runtime capsules, and `stoneback.gd` pulses them.
- Enemies now play `Raise`, when the model has it, during the slam windup.
- `lowpoly.import_sculta` now gives each part its own mesh copy. Sculta shares one mesh between mirrored parts, and Blender cannot apply a transform to shared mesh data.

### Tests
- `tools/test_story.gd -- spare` and `-- absorb`: both play through to `game_complete`.
- `tools/test_intro.gd` was rewritten for the new opening and boss: **0 fails**.
- `test_combat` and `test_aquabolt` now use `thornhound` and the `stoneback` form.
- `tools/shot_story.gd` is a new windowed screenshot tour. It needs `--always-on-top` on macOS, or a covered window stops redrawing.

### Not done yet
- No voice lines were generated (the TTS is paid).

---

## 2026-12-09: M0 started: audit verified, checkpoint, creative identity

### Audit re-verification
The earlier audit's findings were re-checked against the repository and still hold: Godot 4.7.2, typed GDScript, GL Compatibility, Jolt; `godot/` is the live project; `src/` is the legacy three.js build that `scripts/bake-world.mjs` still imports (`src/worldgen.js`, `src/world/places.js`); autoloads are Inputs, Events, Data, Game, Audio; there is one untyped `Game.state`; JSON saves turn ints into floats; `kingdom.gd` is instant-build; `tools/*.gd` tests delete `user://save.json`.
New finding: `godot/asset-src/goblin.py` imports `lowpoly.py` from the **untracked** `.claude/skills/blender-assets/scripts/`, so assets aren't reproducible from a clean clone.

### Git
- `git tag legacy/slime-chronicles-v1 main`, `git tag legacy/slime-chronicles-wip m0-foundation`, `git checkout -b reboot/main`.
- There were no uncommitted user changes besides the untracked `.claude/` and the new docs.

### Docs created and updated
`NAMING_BIBLE.md` (new, canonical), `ART_DIRECTION.md` (new), `SIMULATION_ARCHITECTURE.md` (new; extracted from the migration doc §4–§8), `ASSET_PIPELINE.md` (new), `DEV_LOG.md` (new), and updates to `NEW_GAME_CONCEPT.md`, `GAME_DESIGN_DOCUMENT.md`, `TECHNICAL_MIGRATION.md` and `DEVELOPMENT_ROADMAP.md` (renumbered to the directive's M0–M10).

### Decisions
- Title: **Marrowborn** (35 candidates explored; *Germline* rejected because an existing Steam game uses the name and a similar premise).
- Retired the legacy word "Hollow" (it was in Slime Chronicles names), so marrow-dead land is now **Sere** and its creatures **the Sered**.
- Cultural title registers: Writ → French, Forge → German, Dreaming → Japanese, Common → English.
- Roadmap changes from the directive are documented in `DEVELOPMENT_ROADMAP.md`, "Changes from the directive's initial roadmap".

### Environment checked
- `blender -b --version` → Blender 5.3.1. `godot --version` → 4.7.2.stable.official.

### Next
M0 tasks 0.4–0.10 (save isolation, test runner, Sim core, SaveService, Defs, legacy wiring, asset pipeline).

---

## 2026-12-09: M0 Foundations complete

### Built
- **Test save isolation (0.4):** `Game.use_save_root()` / `use_test_save_root(name)` and a `--save-root=` user arg. Every legacy test and `shot.gd` now writes under `user://test_saves/<name>/`. No tool deletes `user://save.json` any more.
- **Sim core (0.6):** `godot/scripts/sim/`: `SimRng` (named seeded streams plus a stateless FNV-1a `roll`; 64-bit state saved as strings), `SimClock` (10,800 ticks per day, 450 per hour, dry/wet seasons of 6 days), `IdAllocator`, `SimWorld` (stores keyed by int id, flags, outbox, canonical `state_hash()`), `SimCommand` plus `CommandRegistry` (the only write path; validated), `SimSystem` (cadence), and the `Sim` autoload (fixed 10 Hz, up to 8 steps per frame, backlog capped at 2 s).
- **SaveService (0.7):** `Saves` autoload with the envelope `{format:"marrowborn-save", save_version, defs_version, game_version, created_utc, summary, sections}`. Writes are atomic (tmp → verify → `.bak` → rename) and loads fall back to `.bak`. `SaveMigrations` handles v0 (the legacy flat state) → v1 by wrapping it as `sections.legacy`. Newer versions are refused and left untouched.
- **Defs pipeline (0.8):** `godot/defs-src/{items,skills,needs,tuning,assets}.mjs` → `build.mjs` (validates ids, categories, tool → skill references and asset budgets; `--check`; `--src`) → `godot/data/defs/*.json` plus a manifest. `Defs` autoload. A broken fixture proves the validator fails. Web export now includes `data/defs/*` and excludes `defs-src/` and `asset-src/`.
- **Legacy wiring (0.9):** `Game.save()` writes slot `main` with sections `legacy` and `sim`. `Game.load_save()` reads the slot, or imports `user://save.json` read-only, coercing ints. `Game.begin_sim()` creates or continues the world. `DayNight` now reads time from `Sim.world.clock`, and `skip_to` sets it.
- **Asset pipeline (0.10):** `lowpoly.py` is vendored into `godot/asset-src/lib/` (plus `save_blend`), which fixes clean-clone reproducibility. `asset-src/.gdignore` added. The smoke asset `props/stone_block.py` is deterministic (68 tris), with `.blend` source at `asset-src/blend/props/` and GLB at `assets/models/props/`. `tools/test_assets.gd` validates load, triangle budget, animations and materials against `defs/assets`.
- **Runner (0.5):** `godot/tools/run_tests.sh [--quick] [--live]`: defs build plus broken fixture, compile, test_defs, test_sim, test_saves, test_assets, test_nav, test_save, test_combat, test_story, an optional windowed test_live, and a real-save fingerprint guard. Exit code 1 on any failure.

### Tests actually run (all on this machine)
- Full suite run 3×, all passing (11/11, 11/11, then 12/12 after adding test_assets). The third run was done with a **planted sentinel** `save.json` and `saves/sentinel.json` in the real user folder: byte-identical afterwards (sentinel removed again).
- `test_sim` 7/7: determinism (10k ticks, same seed equal, different seed different), mid-run save/load continuity, events, command validation, clock, RNG round trip.
- `test_saves` 11/11: isolated root, hash round trip, int keys, RNG continues, `.bak` written and used, newer refused untouched, legacy import with int types, legacy file untouched after save, Continue uses slot.
- `test_live` (windowed, Metal), run 4×: new game → sim ticks in real time → save → quit to a fresh boot → Continue restores sim tick and player position. Baseline in `docs/perf-baseline.md`.

### Bugs found and fixed
- `Sim._process` dropped its whole accumulator whenever 8 steps were taken in one frame, so on a 25–40 ms/frame scene the sim ran about 26% slow (74 ticks in 10 s). It now carries the backlog, capped at 2 s. `test_live.sim_realtime` caught this.
- Earlier in M0: RNG state lost precision as a JSON double, and `state_hash` differed across save/load because JSON turns ints into floats (now canonicalised).

### Known gaps (not done)
- Autosave rotation and the slot picker (roadmap 0.7b) are moved to M1.
- `shot_model` renders the stone block brighter than its `#9a958c` albedo (the imported materials are correct, so it's probably the preview rig's light and exposure). To revisit with the ART_DIRECTION lighting rig in M4.
- The legacy scene costs 25–38 ms per frame with about 400 draw calls and 13.8k nodes, which is a risk for the web target (see perf baseline).
- `.claude/skills/` is still untracked. It no longer matters for asset builds.

### Next
M1 Physical economy: an item and container model in the sim, world item stacks, carrying, stockpiles, and `test_items_invariants`.

---

## 2026-12-09: M1 Physical economy complete

### Built
- `scripts/sim/items.gd` (`Items`: static item and container rules) and `scripts/sim/systems/items_system.gd` (commands `spawn_item`, `pickup`, `drop`, `stake_stockpile`, `remove_stockpile`, `transfer`, `spawn_in_container`, `consume_stockpiled`). Stacks respect `stack` from defs; stockpiles have cell capacity (π r² / 0.81 cells); the Germ carries 4 stacks. Reservations (`reserved`) are ready for M3 jobs.
- `scripts/sim/sim_setup.gd` (`SimSetup.install/prepare_world`) is the one place systems are registered. `Sim.execute()` gives UI actions a same-tick answer, still through the command registry.
- Legacy bridge: `Game.add_resources` now spawns physical stacks on the ground where the creature or devourable was. `can_afford`/`pay` read and consume stockpiled items. Old saves' counters are moved into a stockpile once (`migrate_legacy_resources`). `state.resources` no longer changes.
- Views and controls: `ItemWorldView` (GLB per item via `defs.items.model`; stack counts; stockpile ring and marker), `CarryController` (G/D-pad down pick up, X/D-pad left drop, B/D-pad right stake). The HUD shows CARRYING plus IN STOCKPILES instead of the old counters.
- Assets (Blender headless, `.blend` plus GLB, budgets in `defs/assets`): `log` 84 tris, `plank_bundle` 168, `berries_basket` 688, `crate` 288, `stockpile_marker` 288, `marrow_shard` 114 (emissive), and `stone_block` recoloured to slate. `asset-src/build_all.sh` rebuilds everything.
- Autosave rotation (`Saves.autosave`, `auto_1..3`, every 5 real minutes while playing).
- Defs: `marrow_shard` item; `model` per item, validated against assets.

### Tests actually run
- `test_items` 10/10, including a 3,000-operation fuzz (pickup, drop, transfer) with invariants and per-def conservation checked every 100 operations, and save/load hash equality afterwards.
- `test_live` (windowed): stake through the real input action, items visible, pickup through input ×2, stored in the stockpile, and the stockpile totals identical after save → fresh boot → Continue. Screenshots reviewed.
- `test_saves` 12/12 (new: `autosave_rotation`). Full `run_tests.sh` 13/13.

### Known gaps
- Items in the carry container aren't shown on the Germ's body yet (they're in the HUD only).
- Ground items don't spoil yet (M5).
- The slot picker UI is deferred to M10.

---

## 2026-12-09: M2 Citizen agents complete

### Built
- `defs-src/citizens.mjs`: the 12-person slice cast (§13) with people, role, temperament, skills and a voice line; `PEOPLES` maps each people to a model and speed. Validated in `build.mjs`. Fennick arrives conditionally (not spawned yet).
- `CitizenSystem` (cadence 10 ticks): five needs decaying per defs; mood; utility choice between eat, sleep, socialise, work and wander. Eating walks to the camp stores and consumes **one real food item** (highest nutrition first). Sleep runs 21:00–06:00. Socialising pairs citizens by opinion: each half-hour conversation adds +1 opinion and one memory. Starvation hurts health and mood, and two days below mood 25 means the citizen **leaves for good**.
- `found_settlement` command: the camp stockpile with real starter food (40 berries, 30 roots, 20 dried meat) and 11 citizens. The live game founds it beside the legacy kingdom centre.
- Views: `CitizenWorldView` plus `CitizenBody` (CreatureModel with toon shading and a per-citizen tunic/hair tint, smooth follow, activity animations, LOD near/mid/far at 40/110 m, name tags, and Talk giving need-aware lines).
- Assets (Blender headless, rigged, 8 animations each): `citizen_human`, `citizen_tollen`, `citizen_wed`. Two fix passes after reviewing renders: the human waist gap, the Tollen apron, and Sleep arms pointing up.

### Tests actually run
- `test_citizens` 10/10: founding, decay, eating consumes exactly as many items as `citizen_ate` events, night sleep, socialising, bounded opinion growth, starvation departure (departed citizens freeze), determinism, mid-run save continuity, item invariants.
- `test_citizens_lod`: two days with and without the view in the tree give identical state hashes (the views are read-only).
- `test_live` (windowed): 11 citizen bodies visible at camp, and the population persists across save → Continue. Screenshot reviewed. Full suite 15/15.

### Bugs found and fixed
- Conversations ended the instant two citizens met, so they re-paired every second (an opinion of 82 in two days, duplicate memories). Fixed: sessions last half an hour with one gain each; a new test guards it.
- `ItemWorldView` rebuilt its stockpile ring mesh and material on every sync, about +100 ms per frame. Found with a stepwise profile in a real window and fixed.

### Known gaps
- Movement is straight-line; NavGrid pathing is moved to M3.
- Trust, loyalty and fear exist but nothing changes them yet (M9). Ambition and knowledge are not modelled yet (M6, M9).
- Frame rate dropped from ≈50 to ≈33 FPS because of citizen draw calls (see perf baseline); the optimisation is planned for M10.

---

## 2026-12-09: M3 Work and logistics complete

Spec: `docs/specs/m3-work-logistics.md`.

### Built
- `SimNav`: headless A* over the baked `nav.bin` (the same grid as the legacy `Nav`). Citizens follow saved waypoint paths.
- `JobSystem`: job board with utility claiming (priority, skill and distance), timeouts that release reservations and drop carried goods, skill XP, and tool fetching, wear and breakage. Kinds: `haul`, `supply`, `fell`, `quarry`, `craft`. Each citizen has a one-stack carry container and a one-slot tool container.
- `NatureSystem`: at founding, adopts the real baked trees and rocks within 60 m (from `props.json`). Mark commands; felling gives a stump, 2–3 logs and regrowth (sapling after 6 days, standing about 8 days later); quarrying takes 4 stone per job from a finite outcrop.
- `WorkshopSystem` plus `defs/recipes`: the sawpit (log → 6 planks + 2 firewood, needs a saw and carpentry) keeps working until 60 planks are stockpiled. With no sawpit, hand-splitting (log → 6 firewood) runs as a fallback. Supply jobs bring logs to the sawpit; craft jobs work it.
- Starting supplies: 2 iron axes, a pick, a saw and a stone axe in the camp stores.
- Views: `NatureWorldView` (hides the adopted legacy props through the new `World.set_prop_hidden`, draws Brakewood trees, stumps, saplings and outcrops batched with MultiMesh, marking ribbons, collision), `WorkshopWorldView`, and citizens visibly carrying items and tools. **M** marks or unmarks the nearest tree or rock.
- Assets: `brakewood_tree` / `_stump` / `_sapling`, `outcrop`, `axe_iron`, `pick_iron`, `saw_iron`, `sawpit`.

### Tests actually run
- `test_jobs` 7/7 (paths, hauling, no double claims, timeouts, tools, determinism, save continuity).
- `test_forestry` 9/9 (adoption, felling, hauling the logs, tool wear and breaking, regrowth, quarrying, determinism, continuity).
- `test_timber` (sawpit placed; **6 marked trees turn into stockpiled planks with no further input**; logistics: with the stockpile ~8 m from the trees 6 logs were stored in a day, at 45 m 0; determinism; continuity).
- `test_live` windowed: legacy props replaced, sawpit visible, a tree marked through the real **M** input, felled in about a game day, and the stump persists across Continue. Passed twice in a row. Full suite 18/18 plus live.

### Problems found
- **Tooling:** when `opencode-delegate` hits its timeout, it kills only the client, while the OpenCode server session **keeps editing files**. Two runaway sessions were found by watching `opencode session list` timestamps and stopped with `opencode session delete`. They left two debug scenes, which were removed. From now on I check sessions after every timeout.
- The hauling test's conservation check became wrong once logs turned into planks and firewood. The test now hauls planks, which nothing consumes. The live test's persistence check raced against a citizen eating, so sim time is now frozen while comparing.
- Per-node nature rendering cost about 4,800 draw calls; it was rewritten with MultiMesh (about 2,000).

### Known gaps
- The camp sawpit is placed by a temporary command until M4 construction.
- The Germ can't fell or quarry itself yet (M7 abilities).
- Frame rate is still ≈32 FPS on the M1 Pro (see baseline); the M10 optimisation pass is planned.

---

## 2026-12-09: M4 Construction complete

Spec: `docs/specs/m4-construction.md`.

### Built
- `defs-src/designs.mjs`: slice designs (hearth, lean-to, longhouse with 5 stages, storage shed, drying rack, sawpit), each with staged materials, work-hours, skill, provides and decay. The 8 legacy story buildings are converted to two-stage designs (Frame/Finish) with their legacy plots; `sawmill` is an alias of `sawpit`. Thatch is replaced by planks until M5 provides a source.
- `ConstructionSystem`: `stake_site` (validates known design, footprint overlap and walkability), `cancel_site` (spills delivered materials), and `place_complete` (system-only: founding and save migration). Deliver and build jobs per stage, completion effects (beds, storage stockpile, workshop, hearth), decay → repair jobs, and below 20 condition the building's functions are suspended. Citizens sleep in free beds (25% faster rest). The Germ can deliver by dropping materials inside a footprint.
- **The legacy `kingdom.gd` (913 lines) and its plot system are deleted.** Its procedural building art moved unchanged to the view-only `LegacyBuildingArt`. Removed with it: instant purchasing, the timed "production" of wood, stone, food and essence (fake counters), and the decorative population. The legacy story's build quests now complete through real construction (`Events.building_built` is re-emitted from the sim). Old saves' `built` lists become completed buildings at their plots once.
- Views and tools: `BuildingWorldView` (stage models, a scaffold for legacy designs, progress and needs labels, repair hint, collision). `StakeTool` (B): a picker of known designs plus Stockpile, a translucent ghost that turns red where the sim would refuse, R to rotate, confirm or cancel.
- Assets: a frontier building kit with 15 stage and final models (longhouse ×5, lean-to ×2, hearth ×2 with emissive embers, storage shed ×3, drying rack ×2, sawpit pit stage, scaffold).

### Tests actually run
- `test_construction` 12/12: the camp sawpit is a building; stake validation; the longhouse rises through 5 stages consuming exactly its materials; the storage shed creates a stockpile; the player delivers; a **new orphaned-delivery regression** (confirmed to fail without the fix); cancel spills; citizens sleep in the longhouse; decay → repair; suspension below 20; determinism; save continuity.
- `test_story` (32 legacy quests) completes again, **now through real construction**: every build quest stakes the design, materials are delivered, and citizens build it.
- `test_live` windowed: lean-to staked through the StakeTool, built by citizens, visible, persists across Continue. Full suite 20/20.

### Bugs found and fixed
- **An orphaned deliver job blocked a site forever:** its berry stack was eaten after the job was posted, so the job could never be claimed, and no new one was posted while it existed. `JobSystem` now drops open jobs whose item vanished or was reserved elsewhere. Found by adding diagnostics to the story test.
- `test_story` had a parse error that made Godot hang (it never quits). `run_tests.sh` now has a per-test watchdog (`TEST_TIMEOUT`, default 600 s).
- Another OpenCode session stalled at the timeout and was stopped with `opencode session delete`.

### Known gaps
- Designs are all "known from the start"; M6 adds knowledge gating.
- Food has no production until M5, so in long fast-forwards citizens can starve and leave (correct behaviour; seen in the story diagnostics before the fix).

---

## 2026-12-09: M5 Agriculture complete

Spec: `docs/specs/m5-agriculture.md` (drought damage and watering numbers were tuned during implementation; the spec records the final values).

### Built
- `WeatherSystem`: a seeded daily rain roll (wet season 70%, dry 8%), hourly soil moisture (rain +6; dry hours −1.0 dry season / −0.4 wet season), and the nearest walkable shore found headlessly from `height.bin` (44 m from the camp). There is a `set_weather` system command for tests.
- `FarmSystem` (its own job steps, registered through a new `JobSystem.register_step`, so `job_system.gd` does not grow):
  - `designate_field`, validated against nav, sites, stockpiles and other fields; sites can no longer be staked on fields.
  - 2×2 m tiles, each with its own fertility, moisture, state, growth, health and pests.
  - Till (hoe), sow (fetches seed from a stockpile; wet season or the first 2 dry days), water (walk to the shore, then the field), harvest (grain ×4, seed, thatch, which is now the real thatch source) and pull pests.
  - Growth over 5 days scaled by fertility and moisture; drought (−25 health/day); rootworm once per wet season, which spreads; rot when left ripe; fertility drain and fallow recovery.
- `FoodSystem`: spoilage by `spoil_days`, faster on the ground and slower in sheltered storage-shed stockpiles. Food age moves with stacks and blends by count, so shuffling food does not refresh it.
- Workshops: orders per kind (hearth: 15 meals; rack: dry all raw meat), recipe choice by available inputs (the hearth uses `cook_meal` or `cook_stew`), hand-work recipes without a tool, and passive curing (`dry_meat` hangs for 24 h). The hearth and drying rack designs now provide these workshops. Cooked meals give +5 mood for 6 h.
- Views: `FieldWorldView` (tile models per state, MultiMesh through the new shared `AssetBatches`, corner stakes, pest tags, summary label). The **lens (L)** shows moisture or fertility. The grass shader now clears grass on fields. `WeatherView` adds rain particles at the camera and the sun dims under rain. StakeTool has a "Field" entry (resize with `[` `]` or the wheel, R swaps sides), and the HUD shows day, season and weather.
- Assets (Blender, generated): hoe, grain sack, seed pouch, roots, raw meat, dried meat, cooked meal, water bucket, thatch bundle, and 6 field tile states. Shared CLI helpers were added to `lowpoly.py` plus a `fieldtile.py` builder.

### Tests actually run
- `test_agriculture` 24/24:
  - Water found; field validation; no building on fields.
  - Spoilage: ground food rots first, berries rot in the open, shelter keeps food, age survives moves.
  - The hearth cooks, and citizens eat meals and get the mood bonus.
  - Drying takes exactly 24.0 h.
  - Rain soaks fields; one rootworm outbreak, then pulled.
  - Drought wilts (health 44.8) and kills; watering keeps health at 89.4.
  - Full 14-day season: 16 tilled, 32 sown (a second crop), 17 harvested, 52 grain stockpiled, seed returned, thatch stockpiled.
  - Determinism and save continuity.
- `test_live` windowed (29 checks):
  - A field designated through the B tool, then tilled, sown and growing.
  - Tiles drawn, lens overlay, wilted look and rain visible.
  - Fields persist across Continue.
  - Screenshots: `fields.png`, `fields_wilted.png`, `fields_lens.png`, `rain.png`.
- Full suite 21/21, including the 32-quest legacy story.

### Bugs found and fixed
- `JobSystem.create_job` dropped any field outside its fixed list, so farm jobs lost their tile list and finished instantly. Extra fields are now kept.
- **Citizens only ate from the founding stockpile.** If it was removed or emptied they starved while food sat elsewhere, and abandoned jobs 152 times in two days in `test_timber`. They now walk to the nearest stockpile that has food and eat from that one (no global consumption).
- The legacy "food" counter mapped to berries, which now rot within days, so an old save's food would vanish. It now maps to preserved dried meat, as do the legacy designs' food costs.
- `test_timber`'s logistics check only passed by rng luck in a one-day window. It now uses two days.
- `tools/compile` now also loads `tools/*.gd`. A test script with a parse error used to hang a windowed run silently.

### Known gaps
- One crop (grain); there is no crop defs table yet (seed is `seed_<crop>` by convention).
- The HUD season/weather line only refreshes on stockpile events, so it can show stale weather.
- Day 0 work is slow (purpose starts near full); citizens mostly start working the next morning (M2 behaviour, unchanged).
- In the story regression, one hearth build timed out once before succeeding on retry (it was waiting on firewood).
- No frost or winter (the slice climate is frost-free by design).

---

## 2026-12-09: M6 Engineering complete

Spec: `docs/specs/m6-engineering.md`.

### Built
- **Concepts** (`defs-src/concepts.mjs`, validated in `build.mjs`): sawpit (retrofitted: Sabine holds it from founding), irrigation, and lift-wheel (citizen-invented). A design's `known` names the concept that grants it. Line designs (`line`, `intake`, `experiment`) are new, and design stages may cost labour only.
- **`KnowledgeSystem`.** State lives in `flags.knowledge` plus a `lessons` store; citizens gain `knows: {design: proficiency}`. The full pipeline:
  - Trigger: a dry-season wilt.
  - Pitch: three approaches scored from skill, temperament and trust. A refusal costs trust and blocks that citizen for a day.
  - Requirements, then the experiment: a staked `test_channel` built by citizens through normal construction.
  - Deterministic evaluation from gradient (real terrain heights), joinery, skill, fidelity, findings and seeded noise. Failure modes are `too_shallow` / `too_steep` / `gate_leaks` / `poor_layout`, each adding a named finding.
  - A 3-day test period that measures fed against unfed field moisture.
  - The design is granted to the specialist.
  - Lessons (reserved teacher and student jobs that meet at the works) and records (the scribe needs scholarship ≥ 3).
  - Loss when no holder or record remains; the concept reverts to remembered.
  - Proposals: Bek proposes the lift-wheel 2 days after mastering channels.
- **`IrrigationSystem`.**
  - `flags.river` intake: founding finds an upslope spot; M10 ties it to Ossuant.
  - Flow propagates through the network (intake with a working headgate, then branches that do not run uphill).
  - Fed fields get a moisture floor of 50 + 35·strength; capacity is shared beyond flow × 4 fields.
- Harvest yield is now health-based: healthy tiles still give 4.
- Jobs can be `reserved_for` one citizen.
- **Player surface.**
  - The Knowledge panel (N) has pitch buttons per specialist, requirements, failure text, findings, test progress, holders, teach (cycle teacher and student) and record. It toasts on remembered, failed, worked, granted, taught, recorded, lost and proposed.
  - Build tool: knowledge-gated entries and two-press line staking. The start snaps to the brook, and a length and fall readout shows (the target range appears after a gradient finding).
- **`ChannelWorldView`.** 1 m sections are tiled per stage (stakes, trench, lined), with water where a channel flows, a headgate and the spring pool. Grass is cleared along channels (shader limit raised to 64 rects). The lens highlights irrigated tiles.
- **Assets** (Blender, generated): channel_stakes, channel_trench, channel_lined, channel_water, headgate, spring_pool.

### Tests actually run
- **`test_knowledge_irrigation`, 52 checks, all passing.**
  - The idea is remembered on a wilt. The craft pitch is refused (trust down, cooldown); the puzzle pitch is accepted. Harl is rejected as unskilled.
  - Attempt 1 fails `too_shallow` (level line). Attempt 2 fails `gate_leaks` (good 1.3% fall, Bek's joinery 0.2). Attempt 3 succeeds (quality 1.03).
  - The test passes with gain 85. Fed field 89.8 against control 4.8.
  - Branch channel staked. Bek taught Harl. Bek proposed the lift-wheel.
  - Yield over 9 dry days: fed 32 grain against control 0.
  - Loss: Bek departs untaught and the channel is lost; Sabine departs and the sawpit is lost and its stake rejected. Nessa's record survives Bek and can be taught from.
  - Determinism and save continuity.
- **`test_live` windowed, 37 checks.** The panel opens with N; the pitch goes through the panel button; the test channel is staked with the build tool's two presses; citizens build it and water flows; lined, water, headgate and spring are drawn; the field is irrigated; knowledge persists through Continue. Screenshots: `knowledge.png`, `knowledge_accepted.png`, `channel.png`, `channel_lens.png`.
- **Full suite 22/22.**

### Bugs found and fixed
- `JobSystem._drive` crashed when a step finished another job (a lesson ends both partners' jobs). It now skips vanished jobs.
- World stores re-key every record to int on load, so string-keyed state must live in flags. Caught while designing; knowledge uses `flags.knowledge`.
- The live test's stump check failed once the fast-forwards grew long enough for the stump to regrow. It now compares against the state at save time.

### Known gaps
- In the live test the irrigation idea starts as remembered with both findings preset. The drought trigger and the failures are covered headless only.
- The test bed moves the brook flag to a surveyed spot. There is no in-game survey action yet (GDD: Marrow Sense / Sounding).
- Passive apprenticeship (learning by working beside a holder) is not built; teaching and records are.
- Skeptics cannot yet be won over by demonstration. Wren's fidelity is fixed per concept (Dissonance arrives in M7).
- The lift-wheel is recorded only and cannot be built in the slice.
- The Knowledge panel is keyboard and mouse only (no pad binding), with unstyled buttons.

---

## 2026-12-09: Citizens remodelled in Sculta (realistic anatomy)

Asset modelling moves to **Sculta** (see `ASSET_PIPELINE.md` §7). The three citizen models are rebuilt with realistic anatomy; Blender still rigs and animates them, and the rigs and animations are unchanged.

### Built
- `asset-src/citizens/sculta/`: a Python builder that emits Sculta-Pipe. Anatomy is parametric and mapped onto each rig's joints.
  - Hands: five jointed fingers with knuckles, a thumb, thenar and hypothenar pads, dorsal knuckles and tendons, and nail plates.
  - Feet: a lofted foot with heel, medial arch and ball, five jointed toes, and toenails.
  - Limbs: deltoid, biceps, triceps, forearm and calf masses; malleoli; the Achilles tendon.
  - Veins: dorsal hand network, cephalic, basilic and median cubital veins, dorsal foot arch, great saphenous. Each is ray-cast onto the skin surface.
  - Head and neck: one radial-displacement loft. It has eye sockets, almond lids over real eyeballs (white, iris, pupil), brow ridge, cheekbones, nose with alae, lips, chin, jaw angle, SCM and larynx; the ears are fused on. Hair and lips are offset shells with soft zone edges, so the hairline is natural.
  - Smoothing: forms are voxel-fused, then Catmull-Clark subdivided, fine detail is added, and each region is decimated to budget. The regions are boolean-unioned into one watertight `Skin`.
- Species (barefoot now, so the toes and foot veins read; Boots are gone):
  - human: tunic, belt, rolled trousers.
  - Tollen: broad and stocky, with a curved leather apron and a copper ear ring.
  - Wed: slender, with a long robe and lichen on the shoulders.
- `lowpoly.py`: `sculta_asset` (rebuilds when stale), `import_sculta`, weight transfer for clothes, hair, nails and lips (arm bones excluded for clothes), and a voxel-proxy fallback.
- `citizen_body.gd`: citizens render with `toon = false`.
- `assets.mjs`: citizen `max_tris` raised from 6000 to 90000. The models are about 82–88k tris each.

### Bugs found and fixed
- Sculta 0.4.6 does not accept lists as meshes (chained `add()` instead). `loft()` resamples to 24 segments unless given `segs`, which caused faceting.
- Bone heat failed on the Tollen skin. The cause was near-duplicate vertices left at the boolean seams; they are now welded before weighting. The proxy fallback had fused arms to hips and stretched them.
- Clothes copied weights from the hands hanging beside the skirt. Arm bones are now excluded and stripped for clothes.
- Thigh tops showed through the tunic, kneecaps through the trousers, and the shin loft's end cap showed as an ankle ring.

### Known gaps
- Triangle cost is about 14× the old citizens. `test_live` reported avg 37 fps on an M1 Pro with the new models; no earlier baseline was recorded. The web build has not been profiled.
- No finger bones: fingers follow the forearm.
- The Wed robe stays a tube in the Sleep pose.
- Faces share one sculpt (scaled per species). Lip and hairline edges are slightly jagged after decimation.

---

## 2026-12-09: Opening-chapter polish: Sage of Solitude, Emberfall, jelly slime, controller, voices

Player report: odd colonists in the intro, Lyra's outro starting from across the map, Emberfall still grassland, a plain sphere for a slime, rough controller handling, and unnatural voices. The player also asked for Echo to become a sage skill, granted because the hero died a virgin at 32.

### Fixed / built
- **Colony timing:** the colony (citizens, camp stores, sawpit) used to be founded at Mossy Hollow on a new game. Now it is founded when the herders agree to come (`KINGDOM.founded_after: 'c3_refugees'`, `Game.ensure_settlement()`). The colony HUD panel is hidden until then.
- **Outros wait for their speaker:** a quest whose outro is spoken by someone standing in the world (an NPC) now waits until the player is within 9 m of them. While it waits, the objective reads "Talk to Lyra" and the marker points at her. Further kills no longer start it early. A save taken while waiting resumes correctly.
- **Emberfall:** added `VILLAGES` in story.mjs. The world clears props in a 44 m radius, flattens the core and lays brown soil with a ragged edge and trodden paths, so no grass grows there. The village has four longhouses, sheds, lean-tos, drying racks and a hearth with live fire, a Sculta bell tower and well, a split-rail fence with gates, and chimney smoke. Colony buildings now also paint soil and clear grass under their footprint (`World.paint_soil`, grass clear sources).
- **Slime:** new Sculta model (`asset-src/slime/slime.sculta`) with a glowing core and `SlimeBody` soft-body physics. Fourteen spring nodes respond to acceleration, ground contact (flatten and bulge), landings, hits and shot recoil, plus idle breathing. A vertex shader deforms the surface and rebuilds the normals; the eyes ride the surface and blink. Uniform arrays did not update on the Compatibility renderer, so the shader uses constant node directions and 14 plain uniforms.
- **Controller:** radial stick deadzone with a response curve, a turn boost at full tilt, slower pitch, light smoothing, RT to fire (hold to keep firing), LT to lock on, right-stick flick to switch targets, aim assist (13° cone, line of sight), camera auto-follow behind the direction of travel, and rumble on hits, landings and shots.
- **Sage of Solitude:** replaces Echo in all 41 lines (the speaker is "Sage"). The opening now states Haru's age (32) and the "thirty untouched years make a wizard" joke. The Well and Ysolde beats were rewritten to fit a skill, and the epilogue gets a closing Sage line. "Great Sage", "Unique Skill" and the Notice/Answer speech tics were avoided under NAMING_BIBLE rule 4 (no borrowed terminology).
- **Voices:** all 176 lines were regenerated.
  - Before: loudness ranged from −12.6 to −24.9 LUFS across clips, Echo spoke at about 1.7 words/s, and clips started and ended hard on the speech.
  - Now: each line's direction includes the line it answers, with a conversational-pace instruction. Loudness is normalized to −16 LUFS, with a 70 ms lead-in, a fade and a 0.22 s tail. The Sage has a subtle inner-voice room effect.

### Tests
- `tools/test_intro`: empty opening, Sage opening, Lyra's outro waits and plays on approach, Emberfall soil/level/cleared/buildings, colony founded after c3_refugees, soft-body slime, stick curve, triggers and hold-to-fire. Added to `run_tests.sh`.
- `test_story` walks to a waiting outro's speaker; `test_live` founds the camp explicitly.

### Known gaps
- Emberfall's buildings reuse the colony models (longhouse, sheds); the village has no unique art yet.
- Aim assist and camera follow are tuned by numbers, not yet by hands-on play with a pad.
