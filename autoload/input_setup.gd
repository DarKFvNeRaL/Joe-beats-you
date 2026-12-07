extends Node
## Registers the game's input actions in code so project.godot stays
## free of hand-written InputEvent serialisations (version-proof).
## On touchscreen devices it also spawns the on-screen stick + A/B/C pad.

const TouchControls := preload("res://scripts/ui/touch_controls.gd")

func _ready() -> void:
	# Spawn the touch pad on EVERY platform; it stays invisible until the
	# first touch (desktop never produces one), so keyboard play is untouched.
	var layer := CanvasLayer.new()
	layer.layer = 100
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var pad := TouchControls.new()
	pad.visible = false
	layer.add_child(pad)
	add_child(layer)


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bind("move_left", [KEY_A, KEY_LEFT])
	_bind("move_right", [KEY_D, KEY_RIGHT])
	_bind("move_up", [KEY_W, KEY_UP])
	_bind("move_down", [KEY_S, KEY_DOWN])
	_bind("attack", [KEY_Z, KEY_J])
	_bind("jump", [KEY_X, KEY_K])
	_bind("special", [KEY_C, KEY_L])
	_bind("pause", [KEY_ENTER, KEY_ESCAPE])


func _bind(action: String, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event(action, ev)
