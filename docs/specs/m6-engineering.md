# M6 Engineering: knowledge held by people

Roadmap: M6. Design: GDD §8 (8.1–8.5), SIMULATION_ARCHITECTURE §5.6–5.7.

## 1. Data

`defs-src/concepts.mjs` → `data/defs/concepts.json`. Each concept:

| field | meaning |
|---|---|
| `name`, `summary` | journal text (Wren's vague memory) |
| `field` | knowledge field (hydraulics, construction) |
| `fidelity` | 0..1, how well Wren remembers it |
| `trigger` | `start` (already worked out), `drought_wilt`, `proposal` |
| `specialist` | `{skill, min}` the person it can be pitched to |
| `start_holders` | citizen keys who know the designs at founding (`trigger: start`) |
| `grants` | design ids the specialist learns when the concept is proven |
| `requirements` | text plus materials, labour and tool (shown to the player) |
| `experiment` | `{design, test_days, pass_gain, failure_modes[]}` |
| `proposal` | `{from_design, min_curiosity, after_days}` (citizen-invented concepts) |

A design's `known` names the concept that grants it (`start` = common knowledge).
Line designs (`line: {min, max, width}`) are staked by two end points. Their
footprint length is the distance between those points.

## 2. State

`world.store("knowledge")`:

- `concepts[id]`: `{state, specialist, findings[], attempts, site, test, history[], refused{cid: tick}}`
- `records[design]`: the tick it was written down

Citizen records get `knows: {design: proficiency 0..1}`. Old saves without the
field are treated as knowing nothing, and the start holders are filled in lazily.

Concept states: `latent → remembered → accepted → experiment → (failed → accepted) → testing → known`.
A known concept becomes `lost` when no present citizen knows its designs and no
record exists. Lost goes back to `remembered` (Wren still holds the idea, and
findings are kept).

## 3. Pipeline

1. **Trigger.** `drought_wilt`: in the dry season a field tile has health below 60 and moisture below 20, and the river is running (`flags.river.flow > 0`).
2. **Pitch** (`pitch_concept {concept, citizen, approach}`, player). Approaches: `puzzle` (curiosity), `craft` (pride), `harvest` (diligence).
   - score = 0.35·min(skill/8, 1) + 0.35·temperament[axis] + 0.30·trust/100
   - The citizen accepts at ≥ 0.6.
   - A refusal costs 3 trust, adds a memory, and blocks pitching to that citizen for one day.
   - Bek: puzzle 0.73 accepts, craft 0.55 refuses, harvest 0.73 accepts.
3. **Requirements.** These are fixed by data and shown in the Knowledge panel: a test line from the river intake down to a field; stone and planks; diggers with picks.
4. **Experiment.** A `test_channel` (a line design, 6–30 m, stages Dig, Lining and Headgate) is staked while the concept is `accepted`.
   - Validation: the start must be within 4 m of the river intake, the end within 3 m of a field, and the line must not cross a field.
   - Citizens build it through normal construction: deliveries, then staged work.
5. **Outcome.** This is evaluated when the test channel completes.
   - gradient g = (h_start − h_end) / length. Gradient factor: 1 for 0.5%–4%, falling to 0 at 0% and at 8%.
   - joinery = max(carpentry, masonry·0.5)/10 of the specialist. Once the `better_joinery` finding exists, the best carpenter present does the gate instead.
   - Hard failures are checked in order:
     - gradient factor < 0.5 → `too_shallow` (finding `steeper_fall`) or `too_steep` (`gentler_slope`)
     - joinery < 0.3 → `gate_leaks` (`better_joinery`)
   - Otherwise quality q = 0.3·skill + 0.2·fidelity + 0.2·joinery + 0.3·gradient + 0.1·findings + rng(±0.05), where skill = engineering/10.
   - q ≥ 0.7 is a success, q ≥ 0.5 partial (flow strength 0.5), and lower is `poor_layout` (finding `contour_staking`).
   - On a failure the site is removed, half its materials are left as salvage, and the concept returns to `accepted`.
6. **Testing**, over `test_days` = 3. Hourly samples: mean moisture of fed field tiles minus mean moisture of unfed field tiles (or the fed tiles' baseline when there are no unfed fields). The test passes when the mean gain is ≥ 15.
7. **Design granted.** The specialist knows `channel` at proficiency 1.0 (master). The test channel stays and keeps flowing.
8. **Dissemination.**
   - `teach {teacher, student, design}`: two reserved jobs, a lesson for the teacher and an attend job for the student, meet at the lesson spot. Progress only accrues while both are there.
     - Lesson hours = 4 × (1.2 − teaching/20) × (1.2 − 0.4·curiosity of the student).
     - The student learns at proficiency 0.5.
   - `record_design {design, scribe}`: the scribe needs scholarship ≥ 3. It is the same lesson, taught by a holder, and it writes `records[design]`.
   - A design with a record can be staked even with no holder present (the scribe reads the plan), and is never lost.
9. **Proposals.** A master holder whose curiosity is ≥ `min_curiosity` proposes the concept `after_days` after learning it (Bek proposes `concept_lift_wheel`). The proposal is recorded as a future concept and is not buildable in the slice.

## 4. Water (IrrigationSystem, hourly)

- `flags.river = {pos, flow}` is the intake on the running brook. Founding finds a walkable spot 30–140 m from camp and at least 3 m above it. M10 ties `flow` to the Ossuant outcome; in the test bed it is a flag.
- A segment (a complete line site) flows when either:
  - it has an intake (`test_channel`), its start is within 4 m of the river, and its experiment worked; or
  - its start is within 2.5 m of a flowing segment's line and it does not run uphill (h_end ≤ h_start + 0.2).
- Strength is the river flow × experiment quality, carried through the network as the minimum along the way.
- A flowing segment whose end is within 3 m of a field **feeds** it. Every tile then gets moisture ≥ 50 + 35·strength and `irrigated = true`.
- Capacity: flow × 4 fields. Above that, strength is shared out.
- Harvest yield is now health-based: grain = round(1 + 3·health/100), so healthy tiles yield 4 as before.

## 5. Player surface

- **Knowledge panel (N).** It lists the concepts and their states:
  - pitch buttons per eligible specialist and approach;
  - requirements, experiment results with their findings, test progress;
  - holders, Teach (pick a student) and Record (Nessa);
  - proposals.
- **Build tool.** "Test channel" appears while an experiment is possible, and "Channel" once someone knows it or it is recorded. The first confirm sets the start; the second stakes the line. The ghost shows length and fall (%).
- **Views.** Trench, lined channel and water ribbon pieces tiled along each line, a headgate at intake starts, and a spring pool at the river intake. The field lens marks irrigated tiles.

## 6. Acceptance (test_knowledge_irrigation)

- Concept remembered on a dry-season wilt.
- A craft pitch to Bek is refused (trust drops); a puzzle pitch is accepted.
- Requirements are shown. A level test line fails `too_shallow`.
- A good gradient line built by Bek alone fails `gate_leaks` (finding `better_joinery`).
- The retry succeeds and the 3-day test passes.
- Bek knows `channel`; fed fields hold higher moisture and harvest more grain than an unfed control field.
- Bek teaches Harl, and Harl knows `channel`. Bek proposes the lift-wheel.
- In a separate world, Bek departs untaught: the design is lost and `channel` can no longer be staked. With a record from Nessa it survives instead.
- Sawpit retrofitted: Sabine holds it from founding, and staking it fails once no holder is present.
- The run is deterministic, and the knowledge survives a save and load.
