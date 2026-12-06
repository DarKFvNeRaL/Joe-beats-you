extends Node
## Global game state: phase, score, lives, camera trauma, pause toggle.

enum Phase { TITLE, PLAYING, GAME_OVER, WIN }

signal score_changed(value: int)
signal lives_changed(value: int)
signal phase_changed(value: Phase)

var phase: Phase = Phase.TITLE
var score := 0
var lives := 3
var trauma := 0.0
var _pause_armed := true


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func reset() -> void:
	score = 0
	lives = 3
	trauma = 0.0
	_pause_armed = true
	set_phase(Phase.TITLE)
	score_changed.emit(score)
	lives_changed.emit(lives)


func set_phase(p: Phase) -> void:
	if phase == p:
		return
	phase = p
	# A press that caused this transition (title -> playing on pause/accept)
	# must not also toggle pause in the same instant — otherwise the game
	# starts already-paused. Re-arms on the next released frame.
	_pause_armed = false
	phase_changed.emit(p)


func add_score(value: int) -> void:
	score += value
	score_changed.emit(score)


func consume_life() -> int:
	lives -= 1
	lives_changed.emit(lives)
	return lives


func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


func _process(_delta: float) -> void:
	# Pause toggle runs even while the tree is paused.
	var down := Input.is_action_pressed("pause")
	if not down:
		_pause_armed = true
	elif _pause_armed and phase == Phase.PLAYING and Input.is_action_just_pressed("pause"):
		get_tree().paused = not get_tree().paused
		_pause_armed = false
