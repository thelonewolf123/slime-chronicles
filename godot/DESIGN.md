# Slime Chronicles: Godot architecture

Godot 4.7, GDScript (tabs, static typing), Compatibility renderer (exported to the web), Jolt physics.
Everything is built in code. There are no hand-made .tscn files except `scenes/main.tscn` (root + `scripts/main.gd`).

## Autoloads
| Name | File | Role |
|---|---|---|
| `Inputs` | scripts/core/inputs.gd | Input actions; `Inputs.label(action)`, `Inputs.prompt(action, text)`, `Inputs.mode` |
| `Events` | scripts/core/events.gd | Global signal bus (read it for every signal) |
| `Data` | scripts/core/data.gd | Content from data/story/story.json: `Data.quests`, `Data.enemy(kind)`, `Data.npc(id)`, `Data.building(id)`, `Data.form(id)`, `Data.skill(id)`, `Data.places`, `Data.resolve_lines(lines)` |
| `Game` | scripts/core/game.gd | Save state `Game.state` and helpers; refs `Game.player`, `Game.world`, `Game.nav`, `Game.story`; `Game.kingdom_centre()`, `Game.design_position(design)` |
| `Audio` | scripts/core/audio.gd | SFX/music/voice (listens to Events.sfx and Events.dialogue_line_shown) |

## Physics layers
1 = world (terrain, props, buildings, NPCs) · 2 = player · 3 (bit value 4) = enemies.

## Key classes
- `World` (scripts/world/world.gd): `height_at(x,z)`, `place_position(key) -> Vector3`, `places`.
- `Nav` (scripts/world/nav.gd): `find_path(from: Vector3, to: Vector3) -> PackedVector3Array` (empty if unreachable), `is_walkable(p: Vector3) -> bool`.
- `DayNight` (scripts/world/daynight.gd): advances `Game.state.time`; `hour() -> int`; emits `Events.hour_changed`.
- `Player` (scripts/player/player.gd): CharacterBody3D slime. `input_locked`, `camera_rig`, `teleport(pos)`, `respawn_point`, `facing() -> Vector3`, `move_speed`, `jump_velocity`, child `Body` (slime visual), child `Interactor`, child `Forms`.
- `Forms` (scripts/player/forms.gd): form switching and form attacks. `current() -> String`, `is_slime() -> bool`.
- `CameraRig`: `yaw`, `pitch`, `forward_flat()`, `right_flat()`, `lock_target`, `shake(s)`.
- `Interactable` component: `prompt_text`, `radius`, `require_facing`, `hold_time`, `enabled`, signal `interacted(player)`.
- `CreatureModel`: `setup(path, height, tint)`, `play(names)`, `play_once(names, after)`, `has_anim(short)`.
- `NPC` (scripts/npc/npc.gd): `npc_id`, `display_name`, `talked` signal, schedule-driven.
- `Enemy` (scripts/enemy/enemy.gd): `configure(kind)`, `take_hit(amount, element, from)`, `hp`, `max_hp`, `state`, `is_boss`.
- `Devourable` (scripts/core/devourable.gd): `kind`, `display_name`, `look`, `color`, `id`, `heal`, `mana`, `resources`.
- `Story` (scripts/story/story.gd): quest runtime. `current() -> Dictionary`, `marker() -> Vector3` (Vector3.INF if none).
- `BuildingWorldView` (scripts/view/building_world_view.gd): draws finished sites; legacy designs use `LegacyBuildingArt.build(style, w, d)`.
- `LegacyBuildingArt` (scripts/view/legacy_building_art.gd): the old Kingdom's procedural building meshes, as static builders.
- `HUD`, `DialogueUI`, `Menus` (scripts/ui/*).

## Content (data/story/story.json)
Built from `story-src/story.mjs` by `node story-src/build.mjs`, which validates every reference.
The schema is documented in the header of story.mjs.

## Tests
`godot --headless res://tools/<test>.tscn` (scene-based so the autoloads exist). `tools/shot.tscn -- <dir>` renders screenshots.
