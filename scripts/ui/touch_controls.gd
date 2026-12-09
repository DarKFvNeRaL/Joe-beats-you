extends Control
## On-screen touch controls (user spec: full 360° virtual stick, bottom-left,
## digital output — "no progressive movement" — plus A/B/C bottom-right =
## attack / jump / special, mirroring keyboard Z/X/C). Any tap acts as Enter
## on menu screens (title / game over / win / paused): "Tap works as enter".
##
## Spawned by the InputSetup autoload on EVERY platform but invisible until
## the first touch (desktop never produces one → keyboard play untouched).
## Events are handled from both _input and _gui_input (idempotent guards),
## so delivery does not depend on GUI/coordinate quirks; menu-confirm release
## is delayed 150 ms so is_action_just_pressed cannot miss a fast tap.

const STICK_C := Vector2(270.0, 820.0)
const STICK_R := 150.0
const KNOB_R := 68.0
const DEADZONE := 0.30 # fraction of STICK_R

const BTNS: Array = [
	{"label": "A", "pos": Vector2(1755.0, 905.0), "r": 88.0, "action": "attack"},
	{"label": "B", "pos": Vector2(1565.0, 955.0), "r": 88.0, "action": "jump"},
	{"label": "C", "pos": Vector2(1660.0, 725.0), "r": 88.0, "action": "special"},
]

var _stick_idx := -1
var _stick_drag := Vector2.ZERO # raw finger offset from stick centre (visual)
var _stick_vec := Vector2.ZERO # digital 8-way output (drives Input actions)
var _move_state := {"left": false, "right": false, "up": false, "down": false}
var _btn_idx := {} # touch index -> action string
var _menu_idx := {} # touch index -> true while it holds a menu confirm
var _menu_release_at := -1.0 # delayed ui_accept/pause release (see header)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 100
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	# Release the menu confirm only after it has been held long enough for
	# at least one physics tick to observe is_action_just_pressed.
	if _menu_release_at >= 0.0 and Time.get_ticks_msec() * 0.001 >= _menu_release_at:
		_menu_release_at = -1.0
		Input.action_release("ui_accept")
		Input.action_release("pause")


func _input(event: InputEvent) -> void:
	_handle_touch(event)


func _gui_input(event: InputEvent) -> void:
	_handle_touch(event)


func _handle_touch(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touch_down(event.index, event.position)
		else:
			_touch_up(event.index)
	elif event is InputEventScreenDrag:
		if event.index == _stick_idx:
			_stick_move(event.position)


func _menu_confirm_active() -> bool:
	# Title / game over / win: a tap IS Enter. Paused: a tap resumes.
	return GameState.phase != GameState.Phase.PLAYING or get_tree().paused


func _arm_menu_release() -> void:
	_menu_release_at = Time.get_ticks_msec() * 0.001 + 0.15


func _touch_down(idx: int, pos: Vector2) -> void:
	if not visible:
		visible = true # first touch anywhere reveals the pad
	if idx == _stick_idx or _btn_idx.has(idx) or _menu_idx.has(idx):
		return
	# Menu screens: any tap confirms (start / restart / resume).
	if _menu_confirm_active():
		_menu_idx[idx] = true
		_menu_release_at = -1.0
		Input.action_press("ui_accept")
		if get_tree().paused:
			Input.action_press("pause")
	# Buttons first (small targets, right side).
	for b in BTNS:
		var c: Vector2 = b["pos"]
		var r: float = b["r"]
		if pos.distance_to(c) <= r * 1.15:
			_btn_idx[idx] = b["action"]
			Input.action_press(b["action"])
			Input.action_press("ui_accept") # A also confirms menus
			queue_redraw()
			return
	# Stick zone: lower-left quadrant of the screen.
	if pos.x < 1920.0 * 0.45 and pos.y > 1080.0 * 0.40:
		_stick_idx = idx
		_stick_move(pos)
		queue_redraw()


func _touch_up(idx: int) -> void:
	if _menu_idx.erase(idx) and _menu_idx.is_empty():
		_arm_menu_release()
	if idx == _stick_idx:
		_stick_idx = -1
		_stick_drag = Vector2.ZERO
		_stick_set(Vector2.ZERO)
		queue_redraw()
	elif _btn_idx.has(idx):
		var action: String = _btn_idx[idx]
		_btn_idx.erase(idx)
		Input.action_release(action)
		if action == "attack":
			_arm_menu_release() # A held ui_accept too
		queue_redraw()


func _stick_move(pos: Vector2) -> void:
	var delta := pos - STICK_C
	_stick_drag = delta.limit_length(STICK_R - KNOB_R)
	# Digital 8-way output: full speed the moment the finger passes the
	# deadzone — deliberately NOT proportional to tilt.
	var dz := DEADZONE * STICK_R
	var v := Vector2.ZERO
	if absf(delta.x) > dz:
		v.x = signf(delta.x)
	if absf(delta.y) > dz:
		v.y = signf(delta.y)
	_stick_set(v)


func _stick_set(v: Vector2) -> void:
	if v == _stick_vec:
		return
	_stick_vec = v
	_set_move("move_left", v.x < 0.0)
	_set_move("move_right", v.x > 0.0)
	_set_move("move_up", v.y < 0.0)
	_set_move("move_down", v.y > 0.0)
	queue_redraw()


func _set_move(action: String, on: bool) -> void:
	var key := action.substr(5) # "move_left" -> "left"
	if _move_state.get(key, false) == on:
		return
	_move_state[key] = on
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _draw() -> void:
	# --- virtual stick ---
	draw_circle(STICK_C, STICK_R, Color(1, 1, 1, 0.12))
	draw_arc(STICK_C, STICK_R, 0.0, TAU, 64, Color(1, 1, 1, 0.35), 4.0)
	draw_circle(STICK_C + _stick_drag, KNOB_R, Color(1, 1, 1, 0.38))
	# --- A / B / C ---
	var font := ThemeDB.fallback_font
	for b in BTNS:
		var c: Vector2 = b["pos"]
		var r: float = b["r"]
		var pressed := _btn_idx.values().has(b["action"])
		var fill := Color(1.0, 0.35, 0.55, 0.5) if pressed else Color(1, 1, 1, 0.15)
		draw_circle(c, r, fill)
		draw_arc(c, r, 0.0, TAU, 48, Color(1, 1, 1, 0.4), 4.0)
		var lbl: String = b["label"]
		var size := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_CENTER, -1, 64)
		draw_string(font, c + Vector2(-size.x * 0.5, 22.0), lbl,
				HORIZONTAL_ALIGNMENT_CENTER, -1, 64, Color(1, 1, 1, 0.92))
