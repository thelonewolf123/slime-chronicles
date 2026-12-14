# Slime Chronicles: what breaks immersion, and what this pass adds

Played the Godot build (branch main, 060d1a0): the title screen, the prologue and the first
fights, then visited the camp, the fields, the dam and Stoneback by moving the slime there
(the later story beats were skipped, not played). Play-through stills are in
a local folder (not in the repo).

## What already works
Voiced dialogue, chapter cards, quest banners, damage numbers, knockback, a hurt vignette,
the slime's soft-body squash, rumble, rain particles, wind, night crickets, calm and boss music,
and a compass HUD. The story framing is strong.

## What broke immersion
1. Hits felt weightless: no flash on the enemy, no sparks, no pause on impact, no shake.
   Kills just ended; no burst, no sense of the essence you absorb.
2. The "Camera shake" setting in the menu did nothing (nothing read it).
3. Moving was silent: no footsteps or squelch, no dust when landing from a jump or a fall.
4. The world had no life sounds: no birds by day, no owls, rain was visible but silent.
5. Music was only "calm" or "boss"; ordinary fights kept the calm pad playing.
6. The air was empty: nothing drifting by day, no fireflies at night.
7. Arriving somewhere had no sense of place: the 22 named places are never shown.

## What this pass builds (branch immersion-pass)
- Combat feel: white hit flash (gold on a weakness), element-coloured sparks, a short hit-stop,
  camera shake; kills burst in the creature's colour with rising essence motes and a dust ring;
  bosses hit harder. Hit-stop always lets go, even under pause.
- The Camera shake toggle is honoured.
- Footsteps: a squelch for the slime, steps for other forms; dust puffs on jumps and landings.
- Ambience: birdsong with a dawn chorus, owls at night, a rain loop that fades with the weather,
  drifting light motes by day and fireflies by night (none while it rains).
- Fight music: a tense layer crossfades in when an enemy near you is fighting, and back out
  after things calm down. Boss music still wins.
- Place-name banners: "NEW PLACE" plus the name on the first visit, the name alone after that.
  They wait for dialogue and chapter cards, and never announce where a game starts.
- Tests: tools/test_immersion.tscn covers all of the above and runs in tools/run_tests.sh.

## Ideas for later
- Bloom: tried a soft world glow, but in the web (Compatibility) renderer it washed out the
  whole picture, so it is left out of this pass.
- Nights are very dark close to the ground (this was the case before the pass too); a little
  more moonlight on the ground would help night play.
- Narration subtitles linger; fade them once read.
- The calm music is a 32 s pad loop; a short melody and a few variations would help a lot.
- Per-surface footsteps (sand, grass, wood in the camp) and water splashes.
- Enemy idle sounds and a growl when they notice you.
- A light vignette and slower time on the final blow of a boss.
- NPC barks when the slime passes villagers.
