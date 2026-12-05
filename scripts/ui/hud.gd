extends Control
## HUD: health bar, score, lives, foe counter, banners and the
## title / pause / game-over / win overlays.

var main: Node2D
var score := 0
var lives := 3
var banner_label := ""
var banner_time := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameState.score_changed.connect(_on_score_changed)
	GameState.lives_changed.connect(_on_lives_changed)
	score = GameState.score
	lives = GameState.lives


func bind(main_node: Node2D) -> void:
	main = main_node


func banner(text: String, duration: float = 1.4) -> void:
	banner_label = text
	banner_time = duration


func _on_score_changed(value: int) -> void:
	score = value


func _on_lives_changed(value: int) -> void:
	lives = value


func _process(delta: float) -> void:
	if banner_time > 0.0:
		banner_time -= delta
		if banner_time <= 0.0:
			banner_label = ""
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var phase := GameState.phase

	if phase == GameState.Phase.PLAYING:
		_draw_health(font)
		_draw_score(font)
		_draw_lives(font)
		_draw_foes(font)

	if banner_time > 0.0 and banner_label != "":
		var a := clampf(banner_time / 0.35, 0.0, 1.0)
		var bpos := Vector2(321.0, 111.0)
		draw_string(font, bpos, banner_label, HORIZONTAL_ALIGNMENT_CENTER, -1, 24, Color(0, 0, 0, a * 0.8))
		draw_string(font, Vector2(320.0, 110.0), banner_label, HORIZONTAL_ALIGNMENT_CENTER, -1, 24, Color(1.0, 0.85, 0.25, a))

	match phase:
		GameState.Phase.TITLE:
			_draw_title(font)
		GameState.Phase.GAME_OVER:
			_draw_game_over(font)
		GameState.Phase.WIN:
			_draw_win(font)

	if get_tree().paused and phase == GameState.Phase.PLAYING:
		draw_rect(Rect2(0, 0, 640, 360), Color(0.02, 0.02, 0.06, 0.55))
		draw_string(font, Vector2(321.0, 171.0), "PAUSED", HORIZONTAL_ALIGNMENT_CENTER, -1, 30, Color(0, 0, 0, 0.8))
		draw_string(font, Vector2(320.0, 170.0), "PAUSED", HORIZONTAL_ALIGNMENT_CENTER, -1, 30, Color(1.0, 0.85, 0.25))
		draw_string(font, Vector2(320.0, 210.0), "ENTER / ESC TO RESUME", HORIZONTAL_ALIGNMENT_CENTER, -1, 13, Color(0.8, 0.82, 0.95))


func _draw_health(font: Font) -> void:
	if main == null:
		return
	var p = main.get("player")
	if p == null or not is_instance_valid(p):
		return
	var hp: int = p.health
	var hp_max: int = p.max_health
	var pct := clampf(float(hp) / float(maxi(hp_max, 1)), 0.0, 1.0)

	draw_rect(Rect2(10, 10, 164, 14), Color(0.0, 0.0, 0.0, 0.55))
	var col := Color(0.25, 0.85, 0.35)
	if pct <= 0.5:
		col = Color(0.95, 0.8, 0.2)
	if pct <= 0.25:
		col = Color(0.95, 0.25, 0.2)
	draw_rect(Rect2(12, 12, 160.0 * pct, 10), col)
	draw_rect(Rect2(10, 10, 164, 14), Color(1, 1, 1, 0.35), false, 1.0)
	draw_string(font, Vector2(14, 22), "HP", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.85))


func _draw_score(font: Font) -> void:
	var txt := "SCORE " + str(score).lpad(6, "0")
	draw_string(font, Vector2(470, 24), txt, HORIZONTAL_ALIGNMENT_RIGHT, 160, 16, Color(0, 0, 0, 0.7))
	draw_string(font, Vector2(469, 23), txt, HORIZONTAL_ALIGNMENT_RIGHT, 160, 16, Color.WHITE)


func _draw_lives(font: Font) -> void:
	var txt := "LIVES " + str(maxi(lives, 0))
	draw_string(font, Vector2(14, 352), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0, 0, 0, 0.7))
	draw_string(font, Vector2(13, 351), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.55, 0.9, 1.0))


func _draw_foes(font: Font) -> void:
	if main == null or not main.get("wave_active"):
		return
	var txt := "FOES " + str(main.get("enemies_alive"))
	draw_string(font, Vector2(470, 44), txt, HORIZONTAL_ALIGNMENT_RIGHT, 160, 13, Color(0, 0, 0, 0.7))
	draw_string(font, Vector2(469, 43), txt, HORIZONTAL_ALIGNMENT_RIGHT, 160, 13, Color(1.0, 0.55, 0.55))


func _draw_title(font: Font) -> void:
	draw_rect(Rect2(0, 0, 640, 360), Color(0.02, 0.02, 0.06, 0.55))
	draw_string(font, Vector2(322.0, 142.0), "JOE BEATS YOU", HORIZONTAL_ALIGNMENT_CENTER, -1, 34, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(320.0, 140.0), "JOE BEATS YOU", HORIZONTAL_ALIGNMENT_CENTER, -1, 34, Color(1.0, 0.2, 0.55))
	var t := Time.get_ticks_msec() * 0.001
	if fmod(t, 1.0) < 0.62:
		draw_string(font, Vector2(320.0, 190.0), "PRESS ENTER", HORIZONTAL_ALIGNMENT_CENTER, -1, 16, Color.WHITE)
	draw_string(font, Vector2(320.0, 232.0), "WASD / ARROWS MOVE    Z ATTACK    X JUMP    C SPECIAL", HORIZONTAL_ALIGNMENT_CENTER, -1, 11, Color(0.75, 0.78, 0.9))
	draw_string(font, Vector2(320.0, 252.0), "ENTER / ESC PAUSES THE GAME", HORIZONTAL_ALIGNMENT_CENTER, -1, 11, Color(0.55, 0.58, 0.72))


func _draw_game_over(font: Font) -> void:
	draw_rect(Rect2(0, 0, 640, 360), Color(0.05, 0.0, 0.02, 0.6))
	draw_string(font, Vector2(321.0, 151.0), "GAME OVER", HORIZONTAL_ALIGNMENT_CENTER, -1, 36, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(320.0, 150.0), "GAME OVER", HORIZONTAL_ALIGNMENT_CENTER, -1, 36, Color(0.95, 0.2, 0.25))
	draw_string(font, Vector2(320.0, 195.0), "SCORE " + str(score).lpad(6, "0"), HORIZONTAL_ALIGNMENT_CENTER, -1, 16, Color.WHITE)
	var t := Time.get_ticks_msec() * 0.001
	if fmod(t, 1.0) < 0.62:
		draw_string(font, Vector2(320.0, 235.0), "PRESS ENTER TO TRY AGAIN", HORIZONTAL_ALIGNMENT_CENTER, -1, 14, Color(1.0, 0.85, 0.25))


func _draw_win(font: Font) -> void:
	draw_rect(Rect2(0, 0, 640, 360), Color(0.0, 0.03, 0.05, 0.55))
	draw_string(font, Vector2(321.0, 141.0), "STAGE CLEAR!", HORIZONTAL_ALIGNMENT_CENTER, -1, 34, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(320.0, 140.0), "STAGE CLEAR!", HORIZONTAL_ALIGNMENT_CENTER, -1, 34, Color(1.0, 0.85, 0.25))
	draw_string(font, Vector2(320.0, 185.0), "FINAL SCORE " + str(score).lpad(6, "0"), HORIZONTAL_ALIGNMENT_CENTER, -1, 16, Color.WHITE)
	var t := Time.get_ticks_msec() * 0.001
	if fmod(t, 1.0) < 0.62:
		draw_string(font, Vector2(320.0, 225.0), "PRESS ENTER TO PLAY AGAIN", HORIZONTAL_ALIGNMENT_CENTER, -1, 14, Color(0.55, 0.9, 1.0))
