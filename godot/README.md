# Slime Chronicles: Godot edition

An original slime-reincarnation action RPG. Haru Takeda wakes in a mossy hollow as a slime. He devours to learn, takes the shapes of the guardians he defeats, and builds Hollowhaven, a home for people and monsters alike. Five chapters, 32 quests, a choice that changes the story, and voice acting for every line.

Built with Godot 4.7 (Compatibility renderer) and exported to the web: `site/` at the repo root is what Vercel serves.

## Controls
| Action | Keyboard / mouse | Xbox | PlayStation |
|---|---|---|---|
| Move / look | WASD / mouse | L-stick / R-stick | L-stick / R-stick |
| Jump, glide (hold) | Space | A | ✕ |
| Attack (Aqua Bolt) | LMB | X | □ |
| Skill (Foxfire Burst) | E | RB | R1 |
| Ultimate (Earthshatter) | Q | LB | L1 |
| Dash (Gale Step) | Shift | B | ○ |
| Talk / devour (hold) / build | F | Y | △ |
| Change form | R | View | Create |
| Lock on | RMB | R3 | R3 |
| Journal and map | Tab | D-pad up | D-pad up |
| Pause | Esc | Menu | Options |

## Working on it
```
godot -e godot/project.godot                   # open the editor
node scripts/bake-world.mjs                   # re-bake terrain, props and the nav grid (from src/worldgen.js)
node godot/story-src/build.mjs                # validate the story and write data/story/story.json
(cd godot && node --env-file=../../livehint.ai/social/.env story-src/gen-voices.mjs)   # voice new lines
```

Tests run headless as scenes, so the autoloads exist:
```
cd godot
godot --headless res://tools/compile.tscn        # every script compiles
godot --headless res://tools/test_story.tscn -- spare   # plays all 32 quests (or -- fight)
godot --headless res://tools/test_combat.tscn    # real-input combat as the slime and the Warden
godot --headless res://tools/test_nav.tscn       # pathfinding between places
```

Release: `cd godot && godot --headless --export-release "Web" ../site/index.html`, then commit `site/` and push to main.

Architecture and APIs: [DESIGN.md](DESIGN.md). Story, cast and content: [story-src/story.mjs](story-src/story.mjs).

The previous three.js build is still in `src/` at the repo root and in git history.
