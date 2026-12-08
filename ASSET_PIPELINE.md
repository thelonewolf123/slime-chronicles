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
