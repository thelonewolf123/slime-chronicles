class_name CommandRegistry
extends RefCounted

## Maps command kinds to validate/apply callables. Systems register the commands
## they understand, and every change to the world is routed through here.

var _handlers: Dictionary = {}   ## kind -> {"validate": Callable, "apply": Callable}


## Register handlers for kind. validate(world, cmd) -> String ("" = ok);
## apply(world, cmd) -> void.
func register(kind: String, validate: Callable, apply: Callable) -> void:
	_handlers[kind] = {"validate": validate, "apply": apply}


func has(kind: String) -> bool:
	return _handlers.has(kind)


## The reason cmd cannot run against world, or "" when it can.
func validate(world: SimWorld, cmd: SimCommand) -> String:
	if not has(cmd.kind):
		return "unknown command: %s" % cmd.kind
	var handler: Dictionary = _handlers[cmd.kind]
	var validate_callable: Callable = handler["validate"]
	return String(validate_callable.call(world, cmd))


## Validate then apply cmd. Returns "" on success, or the reason it was
## rejected; rejected commands never reach apply.
func apply(world: SimWorld, cmd: SimCommand) -> String:
	var reason: String = validate(world, cmd)
	if reason != "":
		return reason
	var handler: Dictionary = _handlers[cmd.kind]
	var apply_callable: Callable = handler["apply"]
	apply_callable.call(world, cmd)
	return ""
