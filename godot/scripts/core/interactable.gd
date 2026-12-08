class_name Interactable
extends Node3D
## Attach as a child of anything the player can use (NPCs, chests, shrines).
## The player's Interactor discovers these through the "interactables" group.

signal interacted(player: Node3D)

@export var prompt_text: String = "Talk"
@export var radius: float = 2.4
@export var require_facing: bool = true
@export var enabled: bool = true
@export var priority: int = 0
@export var hold_time: float = 0.0


func _ready() -> void:
	add_to_group("interactables")


func interact(player: Node3D) -> void:
	interacted.emit(player)
