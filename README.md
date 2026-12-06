# Slime Chronicles

An anime-style open-world action RPG in the browser. You wake up reborn as a slime,
devour things to learn magic, and work through a two-chapter story with voiced dialogue.

Built with React 19, React Three Fiber, drei, Rapier physics, three.js and zustand.

## Play locally

```bash
npm install
npm run dev
```

## Controls

| Action | Keyboard / mouse | Gamepad |
|---|---|---|
| Move | W A S D or arrow keys | Left stick / d-pad |
| Look | Click to lock the mouse, or right-drag | Right stick |
| Jump / glide | Space (hold in the air to glide) | A |
| Aqua Bolt | Left mouse button or J | X |
| Foxfire Burst | E | RB / RT |
| Gale Step (dash) | Shift | B |
| Earthshatter | Q | LB / LT |
| Talk / devour | F | Y |
| Mute | M | |
| Start / continue | Enter | Start |

## Extending the game

The world and story are data. Most additions don't touch the game code.

| To add | Edit |
|---|---|
| A place on the map (terrain levelling, clearings, minimap icon) | `src/world/places.js` |
| A building or prop model | `src/world/props.js` |
| A village | `src/world/settlements.js` |
| A chapter | `src/story/chapters/chN-*.js`, then list it in `src/story/index.js` |
| Monsters, NPCs, pickups, skills | `src/story/enemies.js`, `npcs.js`, `collectibles.js`, `skills.js` |
| A voice for a new speaker | `src/story/cast.js` |

Voice lines are pre-generated MP3s in `public/voices/`. `scripts/gen-voices.mjs`
regenerates them with an external text-to-speech helper that is not part of this repo.

## Credits

3D models by Quaternius (CC0) and others; see [CREDITS.md](CREDITS.md).
