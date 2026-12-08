---
name: blender-assets
description: Create original low-poly 3D assets (rigged, animated characters and creatures, props, buildings) for Slime Chronicles with Blender run headless from Python, exported as .glb for the Godot game. Use when asked to make, model, build or animate a character, enemy, creature, NPC, prop or other 3D asset for this game, or to change an existing generated asset.
---

# Blender assets for Slime Chronicles

Every asset is a **Python generator script** run in Blender without a UI.
The script is the source of truth: change the script and rebuild, never
hand-edit the .glb.

- Blender: `blender` (Homebrew cask, `/Applications/Blender.app`). Check with `blender -b --version`.
- Helper kit: `.claude/skills/blender-assets/scripts/lowpoly.py`. It covers parts, mirroring, the rig, rigid binding, animation, GLB export and preview renders.
- Generators: `godot/asset-src/<name>.py`. Use `godot/asset-src/goblin.py` as the reference example.
- Output: characters and creatures go in `godot/assets/models/characters/<name>.glb`. Props go in `godot/assets/models/nature/` or a new folder under `assets/models/`.

## Workflow

1. **Design first, in one or two sentences.** Cover silhouette, proportions, palette and gear. Keep it original: generic fantasy archetypes (goblin, golem, wisp) are fine. Never recreate a named character, creature design or look from an existing game, anime or film, even renamed.
2. **Write the generator** in `godot/asset-src/<name>.py`. Copy the header of `goblin.py`, which handles the `sys.path` insert and the `--` arguments.
3. **Build it and render previews.** Run this from `godot/`:
   ```bash
   blender -b -P asset-src/<name>.py -- assets/models/characters/<name>.glb <scratchpad>/<name>.png 2>&1 | grep -E "EXPORTED|Error|Traceback"
   ```
4. **Look at the previews** with the Read tool. Each preview sheet shows front, 3/4 and side views. Render key poses as well as the rest pose: an attack windup, a mid-stride walk frame and the last frame of the death. Check that parts touch, that nothing floats or clips badly, that the silhouette reads from the 3/4 view, and that the joints don't separate when posed. Iterate until it looks right. The side view catches most mistakes.
5. **Check it in Godot.** Run these from `godot/`:
   ```bash
   godot --headless --import
   godot --headless res://tools/check_model.tscn -- res://assets/models/characters/<name>.glb
   godot res://tools/shot_model.tscn --resolution 1280x720 -- res://assets/models/characters/<name>.glb <scratchpad>/<name>_godot.png <height>
   ```
   - `check_model` lists the animations, the triangle count, whether the mesh is skinned, and the material names.
   - `shot_model` renders three copies, playing Idle, Walk and Attack, all facing the camera. Confirm the model faces the camera.
6. **Wire it into the game** only if asked. Characters are data-driven from `godot/story-src/story.mjs`, as in this example:
   `goblin: { name: 'Goblin', model: C + 'goblin.glb', height: 1.3, tint: { Skin: '=#8a6a9a' }, archetype: 'pack', ... }`
   - Then run `node story-src/build.mjs` to validate it.
   - The `tint` keys are material names, and `=#hex` replaces the colour. So one model can have several variants.
7. **Test and ship.** Run the regression tests listed in `godot/README.md`, then re-export the web build as that README describes.

## Conventions (the game depends on these)

- **Facing:** the model faces **−Y in Blender**, which is +Z in Godot. `enemy.gd` turns models with `atan2(dir.x, dir.z)`.
- **Ground and scale:** feet sit on Z=0 and units are metres. Godot rescales each model to the `height` set in story.mjs, so proportions matter more than absolute size.
- **Animation names:** these are the short names, after any `|`. `CreatureModel` loops only names that start with Idle, Walk, Run or Gallop.
  - Enemies need `Idle`, `Walk`, `Run` (or `Gallop`), `Attack`, `HitReact` and `Death`. They can also have `Idle_2`, a taunt or howl.
  - NPCs need `Idle` and `Walk`. They can also have `Run`, `Wave` and `Sit`.
  - The animation lengths in the game are 0.5–2 s at 24 fps. Death ends lying on the ground.
- **Style:** the default is **smooth anime**, as in `goblin.py`. The older faceted low-poly look is for props only.
  - The body is ONE fused skin: overlapping spheres and `limb` cones passed to `lp.skin()`. Voxel remesh, smoothing and decimation turn them into a seamless, curvy surface with automatic weights.
  - Face details, clothes and gear are smooth parts (`smooth=True`, `subdiv=1-2`) bound rigidly to bones.
  - Anime proportions: a big head, about 40% of the height. Big eyes made of a white, an iris, a pupil and a white `Shine` highlight, seated on the head with `lp.ellipsoid_point`. Expressive brows.
  - In Godot, pass `toon = true` to `CreatureModel.setup(...)`. That gives cel shading and an ink outline in a darkened shade of each material. Materials named Shine, Pupil, Iris and Mouth get no outline.
  - Either way, no textures: one material per colour, named for what it is (Skin, Leather, Cloth, ...), because those names are the tint keys.
  - Keep each palette small (6–12 colours), with saturated mid-tones. The game's lighting and tonemapping are ACES.
- **Triangle budget:**
  - Smooth anime characters: 8k–15k triangles. Tune with the `skin(..., tris=)` setting and the `subdiv` level.
  - Faceted characters: 1.5k–4k triangles.
  - Bosses: up to 8k.
  - Props scattered across the map (they're instanced in their thousands): under 500 triangles.
- **Rig:** `lp.skin` bodies get automatic weights. Everything else uses rigid binding (each part follows one bone), with no weight painting. For faceted rigid bodies, add a joint cap (a small sphere on the parent bone) wherever a joint would gape when it bends.

## lowpoly.py cheat sheet

```python
lp.reset()
m = lp.mat("Skin", "#6d9b3a", roughness=0.85, emission=None)
o = lp.part(kind, name, loc, scale, rot=(deg...), mat=m, bone="head", segments=8,
            depth=..., radius=..., radius2=...)
lp.limb(name, a, b, r_a, r_b, mat=, bone=)   # tapered cone between two points
lp.skin(name, [parts...], mat, voxel=0.007, smooth_iter=8, tris=7000)  # fused smooth body
lp.ellipsoid_point(center, radii, direction)  # seat eyes and studs on a curved surface
lp.mirror(o)                 # a copy mirrored across X; _L in the name or bone becomes _R
lp.deform(o, fn)             # move vertices: fn(Vector) -> Vector
arm = lp.rig([(name, head, tail, parent), ...], "Name")
lp.bind(arm, "NameBody")     # joins every part into one skinned mesh
lp.anim(arm, "Walk", 24, {frame: {bone: (rx, ry, rz) | {"rot": .., "loc": ..}}}, loop=True)
lp.export_glb(path)          # each NLA track becomes a named animation
lp.preview(png, "Attack", 7) # front, 3/4 and side views at a given frame
```

Part sizes:
- `sphere`/`ico`: `scale` is the three **radii**.
- `cube`: `scale` is the full extents.
- `cylinder`: `radius` and `depth`.
- `cone`: `radius` at the base and `radius2` at the tip, pointing +Z before rotation. Use it for tapered limbs.
- `torus`: `radius` (major) and `radius2` (minor). Use it for straps and rings.

Rotation helpers:
- `rot=(90, 0, 0)` points +Z toward −Y (forward).
- `rot=(0, 90, 0)` points +Z toward +X (the character's left).
- `rot=(130, 0, 0)` points forward and down.

## Gotchas

- **Bone rotation signs:** these are for bones built with roll 0, in local bone space.
  - An up-pointing bone (spine, chest, head) leans **forward with +X**.
  - A down-pointing limb (arm, leg) swings **forward with −X**, and +X at the knee bends it back.
  - A bone's `loc` is also local: for an upright hips bone, local +Y is world up, so a bob looks like `{"loc": (0, -0.03, 0)}`.
- **Self-contained keys:** every key in `lp.anim` resets any bone it doesn't mention. Build poses from a base dict, like `pose(**over)` in goblin.py, so a stance such as a hunch carries through every animation.
- **Actions in Blender 5.x:** actions are slotted. `lp.anim` stashes each action in its own NLA track, and `export_glb` uses `NLA_TRACKS` mode, so each animation exports separately. Don't switch to `ACTIONS` mode.
- **Fused skin:** a skin piece thinner than about 3× the voxel size disappears in the remesh. Smoothing also shrinks every skin piece a little, so seat face parts slightly into the surface.
- **Ears seen end-on:** an ear pointing at the camera looks like a dark patch in the side preview. Check the 3/4 view before treating it as a bug.
- **Godot import:** a new or changed .glb needs `godot --headless --import` before tests can load it.
- **Local test exports:** keep them in `godot/build/`. It has a `.gdignore`, so Godot won't import the build's own PNGs from it.
