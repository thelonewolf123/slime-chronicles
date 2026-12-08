class_name SimCommand
extends RefCounted

## A request to change the world. Player input, citizen AI, story and the
## optional LLM all go through commands.

var kind: String
var actor: int = 0       ## -1 = player, 0 = system/story, >0 = entity id
var args: Dictionary = {}


func _init(p_kind: String = "", p_args: Dictionary = {}, p_actor: int = 0) -> void:
	kind = p_kind
	args = p_args
	actor = p_actor
