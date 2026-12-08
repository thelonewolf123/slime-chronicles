class_name SimSystem
extends RefCounted

## Base class for simulation systems. Systems run in registration order.

var id: String = "system"
var cadence: int = 1   ## run when tick % cadence == 0


## Register the commands this system understands, if any.
func register_commands(_registry: CommandRegistry) -> void:
	pass


## Advance the system by one tick.
func tick(_world: SimWorld) -> void:
	pass
