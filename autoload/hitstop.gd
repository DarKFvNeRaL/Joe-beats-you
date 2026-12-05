extends Node
## Hit-stop ("freeze frames") on landed hits. Freezes the whole game
## by zeroing Engine.time_scale for a few milliseconds, then restores it.
## This node runs with PROCESS_MODE_ALWAYS so it can always unfreeze.

var _frozen := false
var _until_ms := 0


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func freeze(duration_sec: float) -> void:
	if duration_sec <= 0.0:
		return
	var until := Time.get_ticks_msec() + int(duration_sec * 1000.0)
	_until_ms = maxi(_until_ms, until)
	if not _frozen:
		_frozen = true
		Engine.time_scale = 0.0


func is_frozen() -> bool:
	return _frozen


func _process(_delta: float) -> void:
	if _frozen and Time.get_ticks_msec() >= _until_ms:
		_frozen = false
		_until_ms = 0
		Engine.time_scale = 1.0


func _exit_tree() -> void:
	Engine.time_scale = 1.0
