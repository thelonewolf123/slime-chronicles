extends Node
## Global signal bus. Systems talk through these instead of holding references.

signal toast(text: String)
signal interact_hint(text: String)          ## "" hides the prompt
signal dialogue_requested(lines: Array, source: Node)
signal dialogue_finished(source: Node)
signal dialogue_line_shown(line: Dictionary)   ## for voice playback
signal choice_made(id: String)
signal devoured(kind: String, at: Vector3)
signal enemy_killed(kind: String, at: Vector3)
signal player_damaged(amount: float)
signal player_died
signal player_respawned
signal input_mode_changed(mode: String, family: String)
# story / world
signal quest_started(quest: Dictionary)
signal quest_progress(quest: Dictionary, progress: int)
signal quest_completed(quest: Dictionary)
signal chapter_started(chapter: Dictionary)
signal objective_changed(quest: Dictionary)     ## HUD objective only (e.g. "Talk to Mira" while a scene waits)
signal subtitles_requested(lines: Array)        ## non-blocking lines: narration and inner voice during play
signal subtitles_finished
signal scene_focus(node: Node3D)                ## camera frames this speaker during a scene; null releases
signal npc_talked(npc_id: String)
signal building_built(building_id: String)
signal resources_changed
signal skill_unlocked(skill_id: String)
signal form_unlocked(form_id: String)
signal organ_gained(organ_id: String)        ## a new organ grew from absorbed remains
signal form_changed(form_id: String)
## A villager said something on their own (VillagerBrain.say).
signal villager_bark(key: String, trigger: String, text: String)
signal boss_changed(enemy: Node)               ## null hides the boss bar
signal hour_changed(hour: int)
signal sfx(name: String, at: Vector3)          ## Vector3.INF = non-positional
signal game_started(new_game: bool)
signal paused_changed(paused: bool)
