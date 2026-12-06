extends Node
## Smoke test — temporarily autoloaded via project.godot during validation.
## Plays a full run headlessly: starts from title, holds move_right, taps
## attack while foes are alive, exercises pause on/off, reports the result.
## Uses Input.action_press/release ONLY (parse_input_event wipes held states).

var frame := 0
var reported := false
var _held: Dictionary = {}


func _press(action: String) -> void:
	if not _held.get(action, false):
		Input.action_press(action)
		_held[action] = true


func _release(action: String) -> void:
	if _held.get(action, false):
		Input.action_release(action)
		_held[action] = false


func _main():
	return get_node_or_null("/root/Main")


func _process(_delta: float) -> void:
	frame += 1
	var gs := get_node_or_null("/root/GameState")
	if gs == null:
		return
	var phase: int = gs.phase
	var main = _main()

	# Frame 5: tap pause (starts the game from TITLE; toggles pause in PLAYING).
	if frame == 5:
		_press("pause")
	elif frame == 6:
		_release("pause")
	elif frame == 7:
		_press("pause")
	elif frame == 8:
		_release("pause")

	var foes := 0
	var px := -1.0
	var php := -1.0
	if main != null:
		foes = main.enemies_alive
		if main.player != null and is_instance_valid(main.player):
			px = main.player.position.x
			php = main.player.health

	if phase == 1 and frame > 8:
		# Fight bot: approach the nearest living foe, stop at jab range,
		# punch on cooldown; walk right when the screen is clear.
		var nearest: Fighter = null
		var nearest_dx := 1e9
		if main != null:
			for c in main.world.get_children():
				if c is Fighter and c != main.player and not c.dead:
					var dx: float = main.player.position.x - c.position.x
					if absf(dx) < absf(nearest_dx):
						nearest_dx = dx
						nearest = c
		if nearest != null:
			if absf(nearest_dx) > 120.0:
				# nearest_dx = player.x - foe.x: positive => foe is LEFT.
				if nearest_dx > 0.0:
					_press("move_left")
					_release("move_right")
				else:
					_press("move_right")
					_release("move_left")
			else:
				_release("move_right")
				_release("move_left")
			if frame % 8 == 0:
				_press("attack")
			elif frame % 8 == 1:
				_release("attack")
		else:
			_release("attack")
			_release("move_left")
			_press("move_right")
	else:
		_release("attack")
		_release("move_right")
		_release("move_left")

	if phase == 3 and not reported:
		reported = true
		print("SMOKE_RESULT: WIN frame=", frame, " score=", gs.score)
		_finish()
	elif phase == 2 and not reported:
		reported = true
		print("SMOKE_RESULT: FAIL game_over frame=", frame, " score=", gs.score)
		_finish()
	elif frame > 28000 and not reported:
		# 21600 px stage: a full run needs ~17k frames (quit-after 30000).
		reported = true
		print("SMOKE_RESULT: FAIL timeout frame=", frame, " phase=", phase)
		_finish()

	if frame % 600 == 0 or (phase == 2 and not reported):
		print("SMOKE_DIAG f=", frame, " phase=", phase, " px=", int(px),
			" hp=", int(php), " foes=", foes, " score=", gs.score,
			" paused=", get_tree().paused)
		if main != null and main.player != null:
			var pl = main.player
			print("SMOKE_FOES f=", frame, " player lane=", int(pl.lane_y),
				" facing=", pl.facing, " atk_t=", "%.2f" % pl.attack_time,
				" atk=", pl.attack_name)
			for c in main.world.get_children():
				if c is Fighter and c != main.player and not c.dead:
					print("SMOKE_FOE f=", frame, " x=", int(c.position.x),
						" dx=", int(pl.position.x - c.position.x),
						" lane=", int(c.lane_y), " hp=", c.health)


func _finish() -> void:
	_release("attack")
	_release("move_right")
	_release("pause")
	get_tree().quit()
