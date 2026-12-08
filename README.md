# Slime Chronicles

An anime-style open-world action RPG in the browser. You wake up reborn as a slime,
devour things to learn magic, and work through a five-chapter story with voiced dialogue.
Defeat the guardians who stand in your way and take their forms, and build your own
kingdom from the ground up.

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
| Talk / devour / build | F | Y |
| Change form | 1–6, R cycles | Back / View |
| Kingdom panel | K | |
| Mute | M | |
| Start / continue | Enter | Start |

## Forms

Guardian forms switch like weapons in a shooter. Press 1–6 to pick a slot, or R to
cycle to the next unlocked one (gamepad Back/View). A change takes 0.6 s, during
which you cannot attack, and there is a 3 s cooldown between switches. You must be
on the ground to change shape. Worn forms drain essence over time; when it runs dry
you snap back to slime and that form stays locked for a while. Talking, devouring
and building only work in your slime body.

## Kingdom

Hollowhaven grows once the Founding Hearth is lit. Monsters drop timber, stone and
glimmer; quests unlock plots, and production buildings add resources over time.
Glowing plots mark what can be built next; stand on one in slime form and press F.

## Extending the game

The world and story are data. Most additions don't touch the game code.

| To add | Edit |
|---|---|
| A place on the map (terrain levelling, clearings, minimap icon) | `src/world/places.js` |
| A building or prop model | `src/world/props.js` |
| A village | `src/world/settlements.js` |
| A chapter | `src/story/chapters/chN-*.js`, then list it in `src/story/index.js` |
| Monsters, NPCs, pickups, skills | `src/story/enemies.js`, `npcs.js`, `collectibles.js`, `skills.js` |
| Forms and their attacks | `src/story/forms.js` |
| Kingdom buildings and resources | `src/story/buildings.js` |
| A voice for a new speaker | `src/story/cast.js` |

Voice lines are pre-generated MP3s in `public/voices/`. `scripts/gen-voices.mjs`
regenerates them with an external text-to-speech helper that is not part of this repo.

## Credits

3D models by Quaternius (CC0) and others; see [CREDITS.md](CREDITS.md).
