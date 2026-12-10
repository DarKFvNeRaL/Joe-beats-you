extends Control
## HUD: HP frame, score, lives, foe counter, banners and the
## title / pause / game-over / win overlays. Laid out natively at 1920×1080.

const PLAYER_AVATAR_PATH := "res://assets/ui/joe_avatar.png"
const HEALTH_FRAME_PATH := "res://assets/ui/hp_frame.png"
const HEALTH_SEGMENT_PATHS := [
	"res://assets/ui/hp_segments/01.png",
	"res://assets/ui/hp_segments/02.png",
	"res://assets/ui/hp_segments/03.png",
	"res://assets/ui/hp_segments/04.png",
	"res://assets/ui/hp_segments/05.png",
	"res://assets/ui/hp_segments/06.png",
	"res://assets/ui/hp_segments/07.png",
	"res://assets/ui/hp_segments/08.png",
	"res://assets/ui/hp_segments/09.png",
	"res://assets/ui/hp_segments/10.png",
]
# Keep the full 2172×724 source canvas; size/center its original artwork bounds.
const HEALTH_FRAME_CONTENT_RECT := Rect2(14.0, 17.0, 2143.0, 659.0)
const HEALTH_FRAME_WIDTH := 369.0 * 0.70 # 30% smaller; Joe's portrait stays unchanged
const SHINE_INTERVAL := 5.0
const SHINE_PASS_DURATION := 1.0
const SHINE_SHADER_SOURCE := """
shader_type canvas_item;
uniform float shine_progress : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 mask_texture = texture(TEXTURE, UV);
	float diagonal = UV.x + UV.y * 0.35;
	float sweep_center = mix(-0.25, 1.55, shine_progress);
	float distance_to_band = abs(diagonal - sweep_center);
	float core = 1.0 - smoothstep(0.012, 0.060, distance_to_band);
	float halo = 1.0 - smoothstep(0.025, 0.160, distance_to_band);
	float shine_alpha = mask_texture.a * clamp(core * 0.50 + halo * 0.18, 0.0, 0.72);
	COLOR = vec4(1.0, 0.98, 0.90, shine_alpha);
}
"""

var main: Node2D
var banner_label := ""
var banner_time := 0.0
var _player_avatar: Texture2D
var _health_frame: Texture2D
var _health_segments: Array[Texture2D] = []
var _shine_shader: Shader
var _avatar_shine_overlay: TextureRect
var _health_frame_shine_overlay: TextureRect
var _health_segment_shine_overlays: Array[TextureRect] = []
var _shine_elapsed := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_player_avatar = load(PLAYER_AVATAR_PATH) as Texture2D
	_health_frame = load(HEALTH_FRAME_PATH) as Texture2D
	for path in HEALTH_SEGMENT_PATHS:
		var segment := load(path) as Texture2D
		if segment != null:
			_health_segments.append(segment)

	_shine_shader = Shader.new()
	_shine_shader.code = SHINE_SHADER_SOURCE
	if _player_avatar != null:
		_avatar_shine_overlay = _create_shine_overlay(
			"AvatarShine", _player_avatar, Rect2(30.0, 24.0, 132.0, 132.0)
		)
	if _health_frame != null:
		var frame_rect := _get_health_frame_rect()
		_health_frame_shine_overlay = _create_shine_overlay(
			"HealthFrameShine", _health_frame, frame_rect
		)
		for i in range(_health_segments.size()):
			_health_segment_shine_overlays.append(_create_shine_overlay(
				"HealthSegmentShine%d" % i, _health_segments[i], frame_rect
			))


func _create_shine_overlay(node_name: String, texture: Texture2D, rect: Rect2) -> TextureRect:
	var overlay := TextureRect.new()
	overlay.name = node_name
	overlay.texture = texture
	overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	overlay.stretch_mode = TextureRect.STRETCH_SCALE
	overlay.position = rect.position
	overlay.size = rect.size
	overlay.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.material = ShaderMaterial.new()
	(overlay.material as ShaderMaterial).shader = _shine_shader
	overlay.visible = false
	add_child(overlay)
	return overlay


func _touch() -> bool:
	return DisplayServer.is_touchscreen_available()


func bind(main_node: Node2D) -> void:
	main = main_node


func banner(text: String, duration: float = 1.4) -> void:
	banner_label = text
	banner_time = duration


func _process(delta: float) -> void:
	_update_shine(delta)
	if banner_time > 0.0:
		banner_time -= delta
		if banner_time <= 0.0:
			banner_label = ""
	queue_redraw()


func _update_shine(delta: float) -> void:
	if GameState.phase != GameState.Phase.PLAYING:
		_shine_elapsed = 0.0
		_set_shine_overlay(_avatar_shine_overlay, false, 0.0)
		_set_health_shine(false, 0.0)
		return

	_shine_elapsed += delta
	var avatar_active := false
	var health_active := false
	var progress := 0.0
	if _shine_elapsed >= SHINE_INTERVAL:
		var cycle_position := fposmod(_shine_elapsed - SHINE_INTERVAL, SHINE_INTERVAL)
		if cycle_position < SHINE_PASS_DURATION:
			avatar_active = true
			progress = cycle_position / SHINE_PASS_DURATION
		elif cycle_position < SHINE_PASS_DURATION * 2.0:
			health_active = true
			progress = (cycle_position - SHINE_PASS_DURATION) / SHINE_PASS_DURATION

	_set_shine_overlay(_avatar_shine_overlay, avatar_active, progress)
	_set_health_shine(health_active, progress)


func _set_health_shine(active: bool, progress: float) -> void:
	_set_shine_overlay(_health_frame_shine_overlay, active, progress)
	var visible_segments := 0
	if active and main != null and is_instance_valid(main):
		var player = main.get("player")
		if player != null and is_instance_valid(player):
			var hp_ratio := clampf(
				float(player.get("health")) / float(maxi(int(player.get("max_health")), 1)),
				0.0, 1.0
			)
			visible_segments = ceili(hp_ratio * float(_health_segment_shine_overlays.size()))
	for i in range(_health_segment_shine_overlays.size()):
		_set_shine_overlay(
			_health_segment_shine_overlays[i], active and i < visible_segments, progress
		)


func _set_shine_overlay(overlay: TextureRect, active: bool, progress: float) -> void:
	if overlay == null:
		return
	overlay.visible = active
	if active:
		var shine_material := overlay.material as ShaderMaterial
		if shine_material != null:
			shine_material.set_shader_parameter("shine_progress", clampf(progress, 0.0, 1.0))
		overlay.queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var phase := GameState.phase
	var score_value := GameState.score
	var lives_value := GameState.lives

	if phase == GameState.Phase.PLAYING:
		_draw_health()
		_draw_score(font, score_value)
		_draw_lives(font, lives_value)
		_draw_foes(font)

	if banner_time > 0.0 and banner_label != "":
		var a := clampf(banner_time / 0.35, 0.0, 1.0)
		draw_string(font, Vector2(963.0, 333.0), banner_label, HORIZONTAL_ALIGNMENT_CENTER, -1, 72, Color(0, 0, 0, a * 0.8))
		draw_string(font, Vector2(960.0, 330.0), banner_label, HORIZONTAL_ALIGNMENT_CENTER, -1, 72, Color(1.0, 0.85, 0.25, a))

	match phase:
		GameState.Phase.TITLE:
			_draw_title(font)
		GameState.Phase.GAME_OVER:
			_draw_game_over(font, score_value)
		GameState.Phase.WIN:
			_draw_win(font, score_value)

	if get_tree().paused and phase == GameState.Phase.PLAYING:
		draw_rect(Rect2(0, 0, 1920, 1080), Color(0.02, 0.02, 0.06, 0.55))
		draw_string(font, Vector2(963.0, 513.0), "PAUSED", HORIZONTAL_ALIGNMENT_CENTER, -1, 90, Color(0, 0, 0, 0.8))
		draw_string(font, Vector2(960.0, 510.0), "PAUSED", HORIZONTAL_ALIGNMENT_CENTER, -1, 90, Color(1.0, 0.85, 0.25))
		draw_string(font, Vector2(960.0, 630.0), "TAP TO RESUME" if _touch() else "ENTER / ESC TO RESUME", HORIZONTAL_ALIGNMENT_CENTER, -1, 39, Color(0.8, 0.82, 0.95))


func _get_health_frame_rect() -> Rect2:
	var frame_scale := HEALTH_FRAME_WIDTH / HEALTH_FRAME_CONTENT_RECT.size.x
	var content_height := HEALTH_FRAME_CONTENT_RECT.size.y * frame_scale
	var content_y := 24.0 + (132.0 - content_height) * 0.5
	return Rect2(
		180.0 - HEALTH_FRAME_CONTENT_RECT.position.x * frame_scale,
		content_y - HEALTH_FRAME_CONTENT_RECT.position.y * frame_scale,
		float(_health_frame.get_width()) * frame_scale,
		float(_health_frame.get_height()) * frame_scale
	)


func _draw_health() -> void:
	if main == null:
		return
	var p = main.get("player")
	if p == null or not is_instance_valid(p):
		return

	if _player_avatar != null:
		draw_texture_rect(_player_avatar, Rect2(30, 24, 132, 132), false)
	if _health_frame == null:
		return

	var frame_rect := _get_health_frame_rect()
	# The full source canvas remains intact. The sloped black opening is derived
	# from the convex hull of all segment alpha; its bounds are Rect2(181, 258, 1795, 181).
	# Layer 01 is leftmost red; drawing the first N leaves red for last.
	draw_texture_rect(_health_frame, frame_rect, false)
	var hp_ratio := clampf(float(p.health) / float(maxi(int(p.max_health), 1)), 0.0, 1.0)
	var visible_segments := ceili(hp_ratio * float(_health_segments.size()))
	for i in range(visible_segments):
		draw_texture_rect(_health_segments[i], frame_rect, false)


func _draw_score(font: Font, score_value: int) -> void:
	var txt := "SCORE " + str(score_value).lpad(6, "0")
	draw_string(font, Vector2(1410, 72), txt, HORIZONTAL_ALIGNMENT_RIGHT, 480, 48, Color(0, 0, 0, 0.7))
	draw_string(font, Vector2(1407, 69), txt, HORIZONTAL_ALIGNMENT_RIGHT, 480, 48, Color.WHITE)


func _draw_lives(font: Font, lives_value: int) -> void:
	var txt := "LIVES " + str(maxi(lives_value, 0))
	draw_string(font, Vector2(42, 1056), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 42, Color(0, 0, 0, 0.7))
	draw_string(font, Vector2(39, 1053), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 42, Color(0.55, 0.9, 1.0))


func _draw_foes(font: Font) -> void:
	# Shown whenever enemies are present (groups stream in invisibly —
	# this counter must not read as a wave announcement).
	if main == null or int(main.get("enemies_alive")) <= 0:
		return
	var txt := "FOES " + str(main.get("enemies_alive"))
	draw_string(font, Vector2(1410, 132), txt, HORIZONTAL_ALIGNMENT_RIGHT, 480, 39, Color(0, 0, 0, 0.7))
	draw_string(font, Vector2(1407, 129), txt, HORIZONTAL_ALIGNMENT_RIGHT, 480, 39, Color(1.0, 0.55, 0.55))


func _draw_title(font: Font) -> void:
	draw_rect(Rect2(0, 0, 1920, 1080), Color(0.02, 0.02, 0.06, 0.55))
	draw_string(font, Vector2(966.0, 426.0), "JOE BEATS YOU", HORIZONTAL_ALIGNMENT_CENTER, -1, 102, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(960.0, 420.0), "JOE BEATS YOU", HORIZONTAL_ALIGNMENT_CENTER, -1, 102, Color(1.0, 0.2, 0.55))
	var t := Time.get_ticks_msec() * 0.001
	if fmod(t, 1.0) < 0.62:
		draw_string(font, Vector2(960.0, 570.0), "TAP TO START" if _touch() else "PRESS ENTER", HORIZONTAL_ALIGNMENT_CENTER, -1, 48, Color.WHITE)
	if _touch():
		draw_string(font, Vector2(960.0, 696.0), "STICK MOVE    A ATTACK    B JUMP    C SPECIAL", HORIZONTAL_ALIGNMENT_CENTER, -1, 33, Color(0.75, 0.78, 0.9))
	else:
		draw_string(font, Vector2(960.0, 696.0), "WASD / ARROWS MOVE    Z ATTACK    X JUMP    C SPECIAL", HORIZONTAL_ALIGNMENT_CENTER, -1, 33, Color(0.75, 0.78, 0.9))
		draw_string(font, Vector2(960.0, 756.0), "ENTER / ESC PAUSES THE GAME", HORIZONTAL_ALIGNMENT_CENTER, -1, 33, Color(0.55, 0.58, 0.72))


func _draw_game_over(font: Font, score_value: int) -> void:
	draw_rect(Rect2(0, 0, 1920, 1080), Color(0.05, 0.0, 0.02, 0.6))
	draw_string(font, Vector2(963.0, 453.0), "GAME OVER", HORIZONTAL_ALIGNMENT_CENTER, -1, 108, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(960.0, 450.0), "GAME OVER", HORIZONTAL_ALIGNMENT_CENTER, -1, 108, Color(0.95, 0.2, 0.25))
	draw_string(font, Vector2(960.0, 585.0), "SCORE " + str(score_value).lpad(6, "0"), HORIZONTAL_ALIGNMENT_CENTER, -1, 48, Color.WHITE)
	var t := Time.get_ticks_msec() * 0.001
	if fmod(t, 1.0) < 0.62:
		draw_string(font, Vector2(960.0, 705.0), "TAP TO TRY AGAIN" if _touch() else "PRESS ENTER TO TRY AGAIN", HORIZONTAL_ALIGNMENT_CENTER, -1, 42, Color(1.0, 0.85, 0.25))


func _draw_win(font: Font, score_value: int) -> void:
	draw_rect(Rect2(0, 0, 1920, 1080), Color(0.0, 0.03, 0.05, 0.55))
	draw_string(font, Vector2(963.0, 423.0), "STAGE CLEAR!", HORIZONTAL_ALIGNMENT_CENTER, -1, 102, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(960.0, 420.0), "STAGE CLEAR!", HORIZONTAL_ALIGNMENT_CENTER, -1, 102, Color(1.0, 0.85, 0.25))
	draw_string(font, Vector2(960.0, 555.0), "FINAL SCORE " + str(score_value).lpad(6, "0"), HORIZONTAL_ALIGNMENT_CENTER, -1, 48, Color.WHITE)
	var t := Time.get_ticks_msec() * 0.001
	if fmod(t, 1.0) < 0.62:
		draw_string(font, Vector2(960.0, 675.0), "TAP TO PLAY AGAIN" if _touch() else "PRESS ENTER TO PLAY AGAIN", HORIZONTAL_ALIGNMENT_CENTER, -1, 42, Color(0.55, 0.9, 1.0))
