# Marrowborn: Asset Pipeline

> Procedural, script-first 3D assets made with headless Blender and exported to GLB for Godot. The style is defined in `ART_DIRECTION.md`.

## 1. Environment (verified 2026-12-09)
- Blender **5.3.1** at `/opt/homebrew/bin/blender` (`/Applications/Blender.app`). Check with `blender -b --version`.
- Godot **4.7.2** at `/opt/homebrew/bin/godot`.
- Existing helper kit: `lowpoly.py` (parts, mirroring, rig, binding, animation, GLB export, preview renders), currently at `.claude/skills/blender-assets/scripts/lowpoly.py`.

## 2. Principles
1. **The generator script is the source of truth.** Change the script and rebuild. Never hand-edit a `.glb`.
2. **Everything is reproducible from the repository.** Generators, the helper library, saved `.blend` sources and exported GLBs are all committed.
3. **Validate in Godot** before an asset is used: animations, triangle budget, materials, scale and facing.
4. **Original designs only**, following `ART_DIRECTION.md` §4. No recreations of existing IP.

## 3. Layout

```
godot/asset-src/                     (.gdignore: Godot never imports this folder)
  lib/lowpoly.py                     helper library (canonical copy, moved from .claude in M0)
  lib/kit_building.py                modular building-stage kit (M4)
  lib/kit_nature.py                  trees, rocks, plants (M3)
  creatures/<id>.py                  thistlehound.py, mireback.py, gnawling.py, ossuant.py, germ_parts.py
  citizens/<people>.py               human.py, tollen.py, wed.py (variants via tint and shape keys)
  buildings/<id>.py                  longhouse.py, sawpit.py, headgate.py ... (built from kit_building)
  props/<id>.py                      log.py, plank_bundle.py, stone_block.py, tools.py
  nature/<id>.py                     brakewood_trees.py, rocks.py
  blend/<category>/<id>.blend        saved sources (written by each generator)
  build_all.sh                       rebuilds every asset (or one category)
godot/assets/models/<category>/<id>.glb   exported game assets
godot/tools/check_model.gd           (exists) lists animations, triangles, skinning, materials
godot/tools/shot_model.gd            (exists) renders the model in-engine
godot/tools/test_assets.gd           (new, M0) validates every GLB against data/defs/assets.json budgets
```

**Legacy:** `godot/asset-src/goblin.py` currently imports `lowpoly.py` from `.claude/skills/...`, which is **untracked in git**. In M0, `lowpoly.py` is copied to `asset-src/lib/` and generators import from there, so builds are reproducible from a clean clone. The skill keeps working by pointing at the same file.

## 4. Generator contract

Every generator:
```bash
blender -b -P godot/asset-src/<category>/<id>.py -- <out.glb> [preview.png] [--blend <out.blend>]
```
- Is run from `godot/`. Exits non-zero on error.
- Prints `EXPORTED <path> tris=<n>` on success.
- Saves a `.blend` next to its category in `asset-src/blend/` (unless `--no-blend` is passed).
- Follows these conventions (the game depends on them):
  - Faces **−Y in Blender**, which is +Z in Godot. Feet or base at Z=0. Units are metres.
  - Animation names: `Idle`, `Walk`, `Run`, `Attack`, `HitReact`, `Death` for creatures; `Idle`, `Walk`, `Work_*`, `Carry_Walk`, `Sit`, `Sleep` for citizens. The loop rule is in `creature_model.gd`.
  - Materials are named for their part; the names double as tint keys.
  - Collision: buildings and props include a simplified `-col` mesh (Godot's import suffix) or a box hint. Creatures use capsule collision set in code.
  - LOD: generators may emit `<id>_lod1.glb` with the decimate ratio from defs. Godot's automatic mesh LOD is also enabled on import.

## 5. Pipeline steps
1. **Design note:** a 1–2 sentence silhouette and palette brief in the generator's docstring.
2. **Generate:** `blender -b -P ... -- out.glb preview.png`.
3. **Inspect previews** (front, 3/4 and side, plus key poses). Iterate.
4. **Import:** `godot --headless --import` from `godot/`.
5. **Validate:** `godot --headless res://tools/check_model.tscn -- res://assets/models/<cat>/<id>.glb` and `test_assets` (budgets, required animations, materials).
6. **In-engine shot:** `godot res://tools/shot_model.tscn --resolution 1280x720 -- <glb> <png> <height>`. Check facing, scale and shading.
7. **Integrate:** reference the asset by path from defs (`defs-src/creatures.mjs`, `buildings.mjs`, ...) and rebuild defs.
8. **Test:** run the regression suite and a real playable run (not only headless).

## 6. Asset schedule by milestone
| Milestone | Assets |
|---|---|
| M0 | Pipeline set-up, `lowpoly.py` moved into the repo, `test_assets` validator, one smoke-test asset (`props/stone_block`) |
| M1 | Item props: `log`, `plank_bundle`, `stone_block`, `berries_basket`, `crate`, stockpile cell marker |
| M2 | Citizens: human (2 body variants), Tollen, Wed, with Idle, Walk, Sit, Sleep, Carry_Walk, Work_* |
| M3 | Brakewood trees plus stumps (fell states), stone outcrop, axe, pick, saw, `sawpit` |
| M4 | Building-stage kit; `lean_to`, `longhouse` (5 stages), `storage_shed`, `hearth` |
| M5 | Field tiles (tilled, sown, growing ×3, ripe, wilted), grain, `drying_rack` |
| M6 | `test_channel`, `channel` pieces, `headgate` (closed and open) |
| M7 | The Germ base body and modular trait parts; the Ossuant Mantle |
| M8 | Thistlehound, Mireback, Gnawling, Ossuant (boss) |
| M10 | Wending Vale landmark set: the Weir dam, Gnaw Warrens cliffs, Sallow Terrace ruins |

## 7. Sculta modelling (citizens, since 2026-12-09)

Citizens are modelled in **Sculta** (headless Rust CSG/mesh engine, `sculta` CLI 0.4.6, `npm i -g sculta-3d`); Blender only rigs, weights and animates them.

```
asset-src/citizens/sculta/
  anatomy.py        builder: emits a Sculta-Pipe script, runs it twice (measure, then decimate to budget), checks every part is closed
  body.py           parametric anatomy mapped onto each rig's joints: torso, limbs, hands (fingers, knuckles, nails), feet (arch, toes, nails), veins ray-cast onto the skin
  head.py           sculpted head + neck as ONE radial-displacement loft (sockets, almond lids, nose, lips, ears); hair and lips are offset shells with soft zone edges
  outfit.py         tunic, belt, collar, trousers, and the shared assembly
  species_<id>.py   proportions (rig joints, girth), colours, triangle budget, outfit
  closeup.py        Eevee close-up renders for review
asset-src/sculta-out/citizen_<id>.{sculta,glb}   generated (the .sculta script is the exact Sculta source)
```

- `python3 asset-src/citizens/sculta/anatomy.py <id> [--preview] [--only=head,arms,legs,core,clothes]` (about 2 min per citizen).
- `blender -b -P asset-src/citizens/citizen_<id>.py -- <out.glb> [preview.png]` rebuilds the Sculta GLB first when it is missing or older than the builder, then imports it (`lp.import_sculta`). It welds the near-duplicate vertices that boolean seams leave (bone heat fails without this) and bone-heats the skin. Clothes, hair, lips and nails copy weights from the nearest skin, with arm bones excluded for clothes. Eyes are rigid to `head`.
- Gotchas in this Sculta build: lists are **not** accepted as meshes (chain `add()`); `loft()` resamples sections to `segs` (default 24, so pass `segs=128`); `load()` is disabled in the CLI sandbox; strict mode rejects voxel-scale self-intersections, so the builder runs `--no-strict` and checks watertight/manifold itself.
- Budget: about 80k triangles per citizen (`defs-src/assets.mjs`), with Godot mesh LOD on import. Citizens render with `toon = false`.

### 7.1 Other Sculta assets
| Asset | Source | Output | Notes |
|---|---|---|---|
| Slime | `godot/asset-src/slime/slime.sculta` | `assets/models/slime/slime.glb` | Parts `body` and `core`. The body is deformed at runtime by `SlimeBody` (soft-body shader), so keep it smooth and evenly tessellated. |
| Stoneback (boss and form) | `godot/asset-src/creatures/stoneback_sculta.py` (generates `sculta-out/stoneback.sculta`), rigged by `godot/asset-src/creatures/stoneback.py` | `assets/models/characters/stoneback.glb` | Stone golem, about 5.3k tris. Each boulder is a part named `<bone>__<n>`, bound rigidly to that bone. The glowing back roots use material `RootGlow`, which `stoneback.gd` pulses. Animations: Idle, Walk, Raise, Attack, HitReact (stuck), Punch, Wave, Death. Build: `blender -b -P asset-src/creatures/stoneback.py` (rebuilds the Sculta parts when they are stale). |
| Bell tower, well, fence | `godot/asset-src/village/*.sculta` | `assets/models/village/*.glb` | Emberfall set dressing, placed by `VILLAGES` in `story-src/story.mjs`. |

Build any of them with `sculta eval --strict --json --scene --out <glb> <file>.sculta`, then `godot --headless --import`. Sculta comments start with `#`; `//` is a syntax error.
