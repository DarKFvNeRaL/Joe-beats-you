extends Node2D
## Character renderer with sprite and procedural modes behind one interface:
##
## - kind == "player": Joe's SpriteFrames animations, with pixel-art filtering.
## - kind == "punk": thug idle, walk, jab, Punch 1, and stun/knockdown reaction sprites.
## - other kinds: procedural placeholders authored in 640x360 design units
##   (base_scale = 3 -> 1080p).
## Sprite modes use feet-anchored Sprite2D children and base_scale = 1.
##
## Fighter pushes pose fields every frame; this node only presents them.

const FRAMES: SpriteFrames = preload("res://assets/characters/joe_palette/joe_frames.tres")
const SPRITE_FRAME_SCALE := 0.75  # imported 307x539 source frames render at the established size
const JUMP_POSE_SIZE_MULTIPLIER := 1.0  # keep airborne poses at the idle render scale
const JOE_FRAME_BASELINE := 512.0
const ENEMY_PUNK_FRAME_BASELINE := 235.0
const ENEMY_PUNK_IDLE_TEXTURES := [
	preload("res://assets/characters/enemy_punk/idle/000.png"),
	preload("res://assets/characters/enemy_punk/idle/001.png"),
	preload("res://assets/characters/enemy_punk/idle/002.png"),
	preload("res://assets/characters/enemy_punk/idle/003.png"),
	preload("res://assets/characters/enemy_punk/idle/004.png"),
]
const ENEMY_PUNK_WALK_TEXTURES := [
	preload("res://assets/characters/enemy_punk/walk/000.png"),
	preload("res://assets/characters/enemy_punk/walk/001.png"),
	preload("res://assets/characters/enemy_punk/walk/002.png"),
	preload("res://assets/characters/enemy_punk/walk/003.png"),
	preload("res://assets/characters/enemy_punk/walk/004.png"),
	preload("res://assets/characters/enemy_punk/walk/005.png"),
	preload("res://assets/characters/enemy_punk/walk/006.png"),
	preload("res://assets/characters/enemy_punk/walk/007.png"),
	preload("res://assets/characters/enemy_punk/walk/008.png"),
	preload("res://assets/characters/enemy_punk/walk/009.png"),
	preload("res://assets/characters/enemy_punk/walk/010.png"),
	preload("res://assets/characters/enemy_punk/walk/011.png"),
	preload("res://assets/characters/enemy_punk/walk/012.png"),
	preload("res://assets/characters/enemy_punk/walk/013.png"),
	preload("res://assets/characters/enemy_punk/walk/014.png"),
	preload("res://assets/characters/enemy_punk/walk/015.png"),
	preload("res://assets/characters/enemy_punk/walk/016.png"),
	preload("res://assets/characters/enemy_punk/walk/017.png"),
	preload("res://assets/characters/enemy_punk/walk/018.png"),
	preload("res://assets/characters/enemy_punk/walk/019.png"),
	preload("res://assets/characters/enemy_punk/walk/020.png"),
	preload("res://assets/characters/enemy_punk/walk/021.png"),
	preload("res://assets/characters/enemy_punk/walk/022.png"),
]
const ENEMY_PUNK_JAB_TEXTURES := [
	preload("res://assets/characters/enemy_punk/jab/000.png"),
	preload("res://assets/characters/enemy_punk/jab/001.png"),
	preload("res://assets/characters/enemy_punk/jab/002.png"),
	preload("res://assets/characters/enemy_punk/jab/003.png"),
	preload("res://assets/characters/enemy_punk/jab/004.png"),
	preload("res://assets/characters/enemy_punk/jab/005.png"),
	preload("res://assets/characters/enemy_punk/jab/006.png"),
	preload("res://assets/characters/enemy_punk/jab/007.png"),
	preload("res://assets/characters/enemy_punk/jab/008.png"),
]
const ENEMY_PUNK_STRONG_PUNCH_TEXTURES := [
	preload("res://assets/characters/enemy_punk/punch_1/000.png"),
	preload("res://assets/characters/enemy_punk/punch_1/001.png"),
	preload("res://assets/characters/enemy_punk/punch_1/002.png"),
	preload("res://assets/characters/enemy_punk/punch_1/003.png"),
	preload("res://assets/characters/enemy_punk/punch_1/004.png"),
	preload("res://assets/characters/enemy_punk/punch_1/005.png"),
	preload("res://assets/characters/enemy_punk/punch_1/006.png"),
	preload("res://assets/characters/enemy_punk/punch_1/007.png"),
	preload("res://assets/characters/enemy_punk/punch_1/008.png"),
	preload("res://assets/characters/enemy_punk/punch_1/009.png"),
	preload("res://assets/characters/enemy_punk/punch_1/010.png"),
	preload("res://assets/characters/enemy_punk/punch_1/011.png"),
]
const ENEMY_PUNK_LIGHT_STUN_TEXTURES := [
	preload("res://assets/characters/enemy_punk/reactions/light_stun/000.png"),
	preload("res://assets/characters/enemy_punk/reactions/light_stun/001.png"),
]
const ENEMY_PUNK_HARD_STUN_TEXTURES := [
	preload("res://assets/characters/enemy_punk/reactions/hard_stun/000.png"),
]
const ENEMY_PUNK_KNOCKDOWN_TEXTURES := [
	preload("res://assets/characters/enemy_punk/reactions/knockdown/000.png"),
	preload("res://assets/characters/enemy_punk/reactions/knockdown/001.png"),
]
const ENEMY_PUNK_KNOCKDOWN_AIR_HOLD := 0.18
const ENEMY_PUNK_KNOCKDOWN_LIFT := 48.0
const ENEMY_PUNK_JAB_ASCENT_UNITS := 6.0
const ENEMY_PUNK_JAB_PEAK_HOLD_UNITS := 11.0
const ENEMY_PUNK_JAB_TOTAL_UNITS := (
	ENEMY_PUNK_JAB_ASCENT_UNITS * 2.0 + ENEMY_PUNK_JAB_PEAK_HOLD_UNITS
)
const ENEMY_PUNK_STRONG_PUNCH_ASCENT_UNITS := 11.0
const ENEMY_PUNK_STRONG_PUNCH_PEAK_HOLD_UNITS := 4.0
const ENEMY_PUNK_STRONG_PUNCH_TOTAL_UNITS := 26.0
const ENEMY_PUNK_IDLE_SEQUENCE := [0, 1, 2, 3, 4, 3, 2, 1]
const ENEMY_PUNK_IDLE_FPS := 3.0  # halved from 6 fps
const ENEMY_PUNK_WALK_FPS := 23.0
const ENEMY_PUNK_FRAME_SCALE := 1.0  # normalized visible sprite frames render 1:1

# Pose-matched contact shadows, projected below the feet (screen-south).
const SHADOW_SQUASH := 0.18   # silhouette height -> flat ground smear
const SHADOW_ALPHA := 0.5     # all pose-matched silhouettes are 50% opaque
const SHADOW_SOUTH_OFFSET := 0.0  # starts at the feet and extends down-screen
const POSE_BLEND_DURATION := 0.055
const POSE_GHOST_ALPHA := 0.12
const POSE_START_ALPHA := 0.94
const ANIMATION_SPEED_MULTIPLIER := 0.8  # visual-only; walking remains unscaled
const AIR_KICK_POSE_DURATION := 0.50 / ANIMATION_SPEED_MULTIPLIER  # legacy held-pose fallback
const JOE_JUMP_KICK_PEAK_HEIGHT_START := 0.70  # reserve the upper arc for the held peak
const LANDING_POSE_HOLD_DURATION := 0.10 / ANIMATION_SPEED_MULTIPLIER
# Retain the old presentation rate only for a legacy four-frame jab resource.
# The seven-frame jab maps directly to its unchanged attack duration.
const JAB_ANIMATION_SPEED_MULTIPLIER := 1.15 * ANIMATION_SPEED_MULTIPLIER
const JAB_ASCENT_UNITS := 6.0
const JAB_PEAK_HOLD_UNITS := 7.0
const JAB_TOTAL_UNITS := JAB_ASCENT_UNITS * 2.0 + JAB_PEAK_HOLD_UNITS
const JOE_POWER_PUNCH_ASCENT_UNITS := 6.0
const JOE_POWER_PUNCH_PEAK_HOLD_UNITS := 11.0
const JOE_POWER_PUNCH_TOTAL_UNITS := (
	JOE_POWER_PUNCH_ASCENT_UNITS * 2.0 + JOE_POWER_PUNCH_PEAK_HOLD_UNITS
)
const JOE_HEAD_KICK_PEAK_HOLD_UNITS := 11.0
# The ground combo's dedicated six-frame clip holds full extension on source
# frame 4 for exactly 0.25s (0.14–0.39s) of the unchanged 0.52s move.
const JOE_COMBO_HEAD_KICK_FRAME_2_PROGRESS := 0.10
const JOE_COMBO_HEAD_KICK_FRAME_3_PROGRESS := 0.19
const JOE_COMBO_HEAD_KICK_PEAK_START_PROGRESS := 0.14 / 0.52
const JOE_COMBO_HEAD_KICK_PEAK_END_PROGRESS := 0.39 / 0.52
const JOE_COMBO_HEAD_KICK_FRAME_5_END_PROGRESS := 0.87

var fighter
var kind := "thug":
	set(value):
		if kind == value:
			return
		kind = value
		_setup_mode()
var size_mult := 1.0
var base_scale := 3.0      # design-unit multiplier; sprites use 1.0
var facing := 1
var moving := false
var hurt := false
var hard_stun := false
var hurt_elapsed := 0.0
var hurt_reaction_index := 0
var knocked_down := false
var knockdown_arc := false
var knockdown_bouncing := false
var knockdown_elapsed := 0.0
var attacking := false
var attack_active := false
var attack_hit := false
var attack_progress := 0.0
var attack_name := ""
var airborne := false
var jump_h := 0.0     # physical jump height in px (pushed by fighter.gd)
var jump_v := 0.0     # physical jump velocity (pushed by fighter.gd)
var jump_apex_height_estimate := 0.0  # predicted from fighter jump physics each tick
var anim_time := 0.0

# sprite mode
var _sprite: Sprite2D
var _ghost_sprite: Sprite2D
var _shader_mat: ShaderMaterial
var _ghost_shader_mat: ShaderMaterial
var _pose_blend_remaining := 0.0
var _idle_tex: Texture2D
var _idle_loop: Array = []
var _idle_clock := 0.0
var _sprite_draw_scale := SPRITE_FRAME_SCALE
var _enemy_punk_idle_frames: Array = []
var _enemy_punk_idle_clock := 0.0
var _enemy_punk_walk_frames: Array = []
var _enemy_punk_walk_clock := 0.0
var _enemy_punk_jab_frames: Array = []
var _enemy_punk_strong_punch_frames: Array = []
var _enemy_punk_light_stun_frames: Array = []
var _enemy_punk_hard_stun_frames: Array = []
var _enemy_punk_knockdown_frames: Array = []
var _punk_knockdown_lift := 0.0
var _walk: Array = []
var _jab: Array = []
var _jab_2: Array = []
var _strong_punch: Array = []
var _head_kick: Array = []
var _combo_head_kick: Array = []
var _fly_kick: Array = []
var _jump: Array = []
var _jump_up: Array = []
var _jump_apex_height := 0.0
var _jump_apex_seen := false
var _knockdown: Array = []
var _frame_clock := 0.0
var _knockdown_clock := 0.0
var _knockdown_was_active := false
var _air_kick_pose_remaining := 0.0
var _air_kick_was_active := false
var _air_kick_visual_active := false
var _airborne_seen := false
var _jump_start_pending := false
var land_t := -1.0           # s since touchdown, physics-synced by
                             # fighter from anim_time (<0 = airborne)


func _setup_mode() -> void:
	if _sprite != null:
		return
	if kind == "player":
		base_scale = 1.0
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_sprite_draw_scale = SPRITE_FRAME_SCALE
		_idle_loop = _get_animation_frames("idle")
		_idle_tex = _get_animation_frame("idle", 0)
		_walk = _get_animation_frames("walk")
		_jab = _get_animation_frames("jab")
		_jab_2 = _get_animation_frames("jab_2")
		_strong_punch = _get_animation_frames("strong_punch")
		_head_kick = _get_animation_frames("head_kick")
		_combo_head_kick = _get_animation_frames("head_kick_combo")
		_fly_kick = _get_animation_frames("fly_kick")
		_jump = _get_animation_frames("jump")
		_jump_up = _get_animation_frames("jump_up")
		_knockdown = _get_animation_frames("knockdown")
		if _idle_tex == null:
			push_warning("Joe SpriteFrames missing — run python tools/prep_sprites.py and tools/build_joe_spriteframes.gd")
			return
	elif kind == "punk":
		base_scale = 1.0
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_sprite_draw_scale = ENEMY_PUNK_FRAME_SCALE
		_enemy_punk_idle_frames = ENEMY_PUNK_IDLE_TEXTURES.duplicate()
		_enemy_punk_walk_frames = ENEMY_PUNK_WALK_TEXTURES.duplicate()
		_enemy_punk_jab_frames = ENEMY_PUNK_JAB_TEXTURES.duplicate()
		_enemy_punk_strong_punch_frames = ENEMY_PUNK_STRONG_PUNCH_TEXTURES.duplicate()
		_enemy_punk_light_stun_frames = ENEMY_PUNK_LIGHT_STUN_TEXTURES.duplicate()
		_enemy_punk_hard_stun_frames = ENEMY_PUNK_HARD_STUN_TEXTURES.duplicate()
		_enemy_punk_knockdown_frames = ENEMY_PUNK_KNOCKDOWN_TEXTURES.duplicate()
		if (
			_enemy_punk_idle_frames.is_empty()
			or _enemy_punk_walk_frames.is_empty()
			or _enemy_punk_jab_frames.is_empty()
			or _enemy_punk_strong_punch_frames.is_empty()
			or _enemy_punk_light_stun_frames.is_empty()
			or _enemy_punk_hard_stun_frames.is_empty()
			or _enemy_punk_knockdown_frames.size() != 2
		):
			push_warning("Enemy punk runtime animation frames are missing.")
			return
		_idle_tex = _enemy_punk_idle_frames[0]
	else:
		# Procedural placeholder drawings use 640x360 design coordinates.
		base_scale = 3.0
		return

	# A second, low-alpha sprite holds the previous pose briefly whenever
	# the crisp main sprite changes frame. Added first so it renders behind it.
	_ghost_sprite = Sprite2D.new()
	_ghost_sprite.name = "PoseGhost"
	_ghost_sprite.centered = false
	_ghost_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ghost_sprite.scale = Vector2.ONE * _sprite_draw_scale
	_ghost_sprite.modulate = Color(1.0, 1.0, 1.0, 0.0)
	add_child(_ghost_sprite)

	_sprite = Sprite2D.new()
	_sprite.centered = false
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2.ONE * _sprite_draw_scale
	_set_sprite_pose(_idle_tex)
	add_child(_sprite)

	if kind == "player":
		# 2.5D shading: pseudo-normal diffuse + specular reflections + rim,
		# computed from Joe's sprite luminance.
		_shader_mat = ShaderMaterial.new()
		_shader_mat.shader = load("res://shaders/fighter_25d.gdshader")
		_shader_mat.set_shader_parameter("facing", float(facing))
		_shader_mat.set_shader_parameter("idle_bob", 0.0)
		_sprite.material = _shader_mat
		_ghost_shader_mat = ShaderMaterial.new()
		_ghost_shader_mat.shader = _shader_mat.shader
		_ghost_shader_mat.set_shader_parameter("facing", float(facing))
		_ghost_shader_mat.set_shader_parameter("idle_bob", 0.0)
		_ghost_sprite.material = _ghost_shader_mat


func _get_animation_frame(animation: StringName, frame_index: int) -> Texture2D:
	if not FRAMES.has_animation(animation):
		return null
	if frame_index < 0 or frame_index >= FRAMES.get_frame_count(animation):
		return null
	return FRAMES.get_frame_texture(animation, frame_index)


func _get_animation_frames(animation: StringName) -> Array:
	var textures: Array = []
	if not FRAMES.has_animation(animation):
		return textures
	for frame_index in range(FRAMES.get_frame_count(animation)):
		var texture := FRAMES.get_frame_texture(animation, frame_index)
		if texture != null:
			textures.append(texture)
	return textures


func _attack_frames(name: String) -> Array:
	match name:
		"jab":
			return _jab
		"jab_2":
			return _jab_2 if not _jab_2.is_empty() else _jab
		"strong_punch":
			return _strong_punch if not _strong_punch.is_empty() else _jab
		"head_kick":
			return (
				_combo_head_kick if not _combo_head_kick.is_empty()
				else (_head_kick if not _head_kick.is_empty() else _fly_kick)
			)
	return []


func _set_sprite_pose(
		texture: Texture2D,
		x_offset: float = 0.0,
		y_offset: float = 0.0,
		size_multiplier: float = 1.0
	) -> void:
	if _sprite == null or texture == null:
		return
	var pose_scale := _sprite_draw_scale * size_multiplier
	var next_scale := Vector2.ONE * pose_scale
	var draw_size := Vector2(texture.get_width(), texture.get_height()) * pose_scale
	var next_position := Vector2(
		-draw_size.x * 0.5 + x_offset,
		-_sprite_foot_baseline() * pose_scale + y_offset
	)
	var next_flip_h := facing == -1
	var pose_changed := (
		_sprite.texture != texture
		or _sprite.position.distance_squared_to(next_position) > 0.0001
		or _sprite.scale.distance_squared_to(next_scale) > 0.0001
		or _sprite.flip_h != next_flip_h
	)
	if hurt or knocked_down:
		_clear_pose_blend()
	elif pose_changed and _sprite.texture != null and _ghost_sprite != null:
		_ghost_sprite.texture = _sprite.texture
		_ghost_sprite.position = _sprite.position
		_ghost_sprite.flip_h = _sprite.flip_h
		_ghost_sprite.scale = _sprite.scale
		if _ghost_shader_mat != null:
			_ghost_shader_mat.set_shader_parameter(
				"facing", -1.0 if _sprite.flip_h else 1.0
			)
			if _shader_mat != null:
				_ghost_shader_mat.set_shader_parameter(
					"idle_bob", _shader_mat.get_shader_parameter("idle_bob")
				)
		_ghost_sprite.modulate = Color(1.0, 1.0, 1.0, POSE_GHOST_ALPHA)
		_sprite.modulate = Color(1.0, 1.0, 1.0, POSE_START_ALPHA)
		_pose_blend_remaining = POSE_BLEND_DURATION
	_sprite.texture = texture
	_sprite.position = next_position
	_sprite.scale = next_scale


func _sprite_foot_baseline() -> float:
	return JOE_FRAME_BASELINE if kind == "player" else ENEMY_PUNK_FRAME_BASELINE


func _clear_pose_blend() -> void:
	_pose_blend_remaining = 0.0
	if _ghost_sprite != null:
		_ghost_sprite.texture = null
		_ghost_sprite.modulate = Color(1.0, 1.0, 1.0, 0.0)
	if _sprite != null:
		_sprite.modulate = Color.WHITE


func _tick_pose_blend(delta: float) -> void:
	if _pose_blend_remaining <= 0.0 or _ghost_sprite == null or _sprite == null:
		return
	_pose_blend_remaining = maxf(_pose_blend_remaining - delta, 0.0)
	var blend := 1.0 - _pose_blend_remaining / POSE_BLEND_DURATION
	var ghost_alpha := POSE_GHOST_ALPHA * (1.0 - blend)
	var sprite_alpha := lerpf(POSE_START_ALPHA, 1.0, blend)
	_ghost_sprite.modulate = Color(1.0, 1.0, 1.0, ghost_alpha)
	_sprite.modulate = Color(1.0, 1.0, 1.0, sprite_alpha)
	if _pose_blend_remaining <= 0.0:
		_ghost_sprite.texture = null
		_ghost_sprite.modulate = Color(1.0, 1.0, 1.0, 0.0)
		_sprite.modulate = Color.WHITE


func _process(delta: float) -> void:
	if kind == "player":
		_update_sprite(delta)
	elif kind == "punk":
		_update_punk_sprite(delta)
	else:
		# Procedural mode: _draw content must be re-issued to animate
		# (the original art never called this — poses froze after frame 1).
		queue_redraw()


func _update_punk_sprite(delta: float) -> void:
	if _sprite == null or _enemy_punk_idle_frames.is_empty():
		return
	if hurt or knocked_down:
		_clear_pose_blend()
	else:
		_tick_pose_blend(delta)
	var is_dead := fighter != null and bool(fighter.get("dead"))
	var is_idle := (
		not is_dead and not moving and not attacking and not hurt
		and not knocked_down and not airborne
	)
	var selected_texture: Texture2D = _enemy_punk_idle_frames[0]
	var sprite_y_offset := 0.0
	if not knocked_down:
		_punk_knockdown_lift = 0.0

	if is_dead and not _enemy_punk_knockdown_frames.is_empty():
		# Enemy KOs use the same airborne-to-grounded pair as knockdowns.
		# Fighter supplies the horizontal launch and vertical arc; use new frame 4
		# in the air, then settle on the flipped user-supplied prone frame 5.
		_enemy_punk_idle_clock = 0.0
		_enemy_punk_walk_clock = 0.0
		_punk_knockdown_lift = 0.0
		var death_frame := 0 if not knockdown_bouncing and (jump_h > 1.5 or jump_v > 0.0) else 1
		selected_texture = _enemy_punk_knockdown_frames[
			mini(death_frame, _enemy_punk_knockdown_frames.size() - 1)
		]
	elif is_idle:
		_enemy_punk_idle_clock = fposmod(
			_enemy_punk_idle_clock + delta * ENEMY_PUNK_IDLE_FPS,
			float(ENEMY_PUNK_IDLE_SEQUENCE.size())
		)
		var sequence_index := int(floor(_enemy_punk_idle_clock))
		var idle_index := int(ENEMY_PUNK_IDLE_SEQUENCE[sequence_index])
		selected_texture = _enemy_punk_idle_frames[idle_index]
		_enemy_punk_walk_clock = 0.0
	elif not is_dead and knocked_down and not _enemy_punk_knockdown_frames.is_empty():
		_enemy_punk_idle_clock = 0.0
		_enemy_punk_walk_clock = 0.0
		var knockdown_index := 0
		if knockdown_arc:
			# Fighter drives the flight and one rebound for every knockdown,
			# fatal or not. Use new frame 4 in flight, then hold prone frame 5 after landing.
			_punk_knockdown_lift = 0.0
			if knockdown_bouncing or (not airborne and jump_v <= 0.0):
				knockdown_index = 1
		else:
			# The air-kick fall keeps its existing brief visual lift and timing.
			var fall_clock := knockdown_elapsed * ANIMATION_SPEED_MULTIPLIER
			if fall_clock >= ENEMY_PUNK_KNOCKDOWN_AIR_HOLD:
				knockdown_index = 1
				_punk_knockdown_lift = 0.0
			else:
				_punk_knockdown_lift = ENEMY_PUNK_KNOCKDOWN_LIFT
			sprite_y_offset = -_punk_knockdown_lift
		selected_texture = _enemy_punk_knockdown_frames[knockdown_index]
	elif not is_dead and hurt and hard_stun and not _enemy_punk_hard_stun_frames.is_empty():
		_enemy_punk_idle_clock = 0.0
		_enemy_punk_walk_clock = 0.0
		selected_texture = _enemy_punk_hard_stun_frames[0]
	elif not is_dead and hurt and not _enemy_punk_light_stun_frames.is_empty():
		_enemy_punk_idle_clock = 0.0
		_enemy_punk_walk_clock = 0.0
		var light_index := clampi(
			hurt_reaction_index, 0, _enemy_punk_light_stun_frames.size() - 1
		)
		selected_texture = _enemy_punk_light_stun_frames[light_index]
	elif (
		not is_dead and attacking and attack_name == "thug_jab"
		and not _enemy_punk_jab_frames.is_empty()
	):
		_enemy_punk_idle_clock = 0.0
		_enemy_punk_walk_clock = 0.0
		var jab_index := 0
		if _enemy_punk_jab_frames.size() == 9:
			# Play 1..9, hold the final frame as the peak for eleven units,
			# then return 8..1. The six-unit rise and fall preserve the 0.44s move.
			var jab_units := (
				clampf(attack_progress, 0.0, 0.999) * ENEMY_PUNK_JAB_TOTAL_UNITS
			)
			var peak_index := _enemy_punk_jab_frames.size() - 1
			if jab_units < ENEMY_PUNK_JAB_ASCENT_UNITS:
				var ascent_step := int(floor(
					jab_units * float(peak_index) / ENEMY_PUNK_JAB_ASCENT_UNITS
				))
				jab_index = clampi(ascent_step, 0, peak_index - 1)
			elif jab_units < (
				ENEMY_PUNK_JAB_ASCENT_UNITS + ENEMY_PUNK_JAB_PEAK_HOLD_UNITS
			):
				jab_index = peak_index
			else:
				var recovery_units := (
					jab_units - ENEMY_PUNK_JAB_ASCENT_UNITS
					- ENEMY_PUNK_JAB_PEAK_HOLD_UNITS
				)
				var recovery_step := int(floor(
					recovery_units * float(peak_index) / ENEMY_PUNK_JAB_ASCENT_UNITS
				))
				recovery_step = clampi(recovery_step, 0, peak_index - 1)
				jab_index = peak_index - 1 - recovery_step
		else:
			# Compatibility path for a legacy three-pose jab resource.
			var jab_progress := clampf(
				attack_progress * ANIMATION_SPEED_MULTIPLIER, 0.0, 0.999
			)
			if attack_progress >= 0.80:
				jab_index = mini(2, _enemy_punk_jab_frames.size() - 1)
			elif jab_progress >= 0.25:
				jab_index = mini(1, _enemy_punk_jab_frames.size() - 1)
		selected_texture = _enemy_punk_jab_frames[jab_index]
	elif (
		not is_dead and attacking and attack_name == "thug_strong_punch"
		and not _enemy_punk_strong_punch_frames.is_empty()
	):
		_enemy_punk_idle_clock = 0.0
		_enemy_punk_walk_clock = 0.0
		# Weighted timeline: 1..11, hold peak frame 12 for four units, then 11..1.
		var punch_progress := clampf(attack_progress, 0.0, 0.999)
		var punch_units := punch_progress * ENEMY_PUNK_STRONG_PUNCH_TOTAL_UNITS
		var punch_index := 0
		if punch_units < ENEMY_PUNK_STRONG_PUNCH_ASCENT_UNITS:
			punch_index = int(floor(punch_units))
		elif punch_units < (
			ENEMY_PUNK_STRONG_PUNCH_ASCENT_UNITS
			+ ENEMY_PUNK_STRONG_PUNCH_PEAK_HOLD_UNITS
		):
			punch_index = _enemy_punk_strong_punch_frames.size() - 1
		else:
			var recovery_units := punch_units - ENEMY_PUNK_STRONG_PUNCH_ASCENT_UNITS - ENEMY_PUNK_STRONG_PUNCH_PEAK_HOLD_UNITS
			var recovery_step := int(floor(recovery_units))
			punch_index = _enemy_punk_strong_punch_frames.size() - 2 - recovery_step
		punch_index = clampi(punch_index, 0, _enemy_punk_strong_punch_frames.size() - 1)
		selected_texture = _enemy_punk_strong_punch_frames[punch_index]
	elif not is_dead and moving and not _enemy_punk_walk_frames.is_empty():
		_enemy_punk_idle_clock = 0.0
		_enemy_punk_walk_clock = fposmod(
			_enemy_punk_walk_clock + delta * ENEMY_PUNK_WALK_FPS,
			float(_enemy_punk_walk_frames.size())
		)
		var walk_index := int(floor(_enemy_punk_walk_clock))
		selected_texture = _enemy_punk_walk_frames[walk_index]
	else:
		_enemy_punk_idle_clock = 0.0
		_enemy_punk_walk_clock = 0.0
	_set_sprite_pose(selected_texture, 0.0, sprite_y_offset)
	_sprite.flip_h = facing == -1
	self_modulate = Color.WHITE
	queue_redraw()


func _update_sprite(delta: float) -> void:
	if _sprite == null:
		return
	if hurt or knocked_down:
		_clear_pose_blend()
	else:
		_tick_pose_blend(delta)

	var jump_apex_reached_this_frame := false
	if airborne:
		var estimated_apex_height := maxf(jump_h, jump_apex_height_estimate)
		if not _airborne_seen:
			_airborne_seen = true
			_jump_start_pending = true
			_jump_apex_height = estimated_apex_height
			_jump_apex_seen = false
		else:
			# Use the physics-predicted apex rather than the highest height seen
			# so far; otherwise a rising jump normalizes itself to 100% every tick.
			_jump_apex_height = maxf(_jump_apex_height, estimated_apex_height)
		if jump_v <= 0.0 and not _jump_apex_seen:
			_jump_apex_seen = true
			jump_apex_reached_this_frame = true
		if attacking:
			_jump_start_pending = false  # an attack pose supersedes takeoff
	else:
		_airborne_seen = false
		_jump_start_pending = false
		_jump_apex_height = 0.0
		_jump_apex_seen = false
	_tick_air_kick_pose_hold(delta)
	if not knocked_down:
		_knockdown_clock = 0.0
		_knockdown_was_active = false

	var picked := false   # a branch below chose a texture this tick

	if knocked_down and not _knockdown.is_empty():
		if not _knockdown_was_active:
			_knockdown_clock = 0.0
		_knockdown_was_active = true
		_knockdown_clock += delta * FRAMES.get_animation_speed("knockdown")
		var down_idx := mini(int(_knockdown_clock), _knockdown.size() - 1)
		_set_sprite_pose(_knockdown[down_idx])
		_frame_clock = 0.0
		picked = true
	elif attacking and attack_name in ["jab", "jab_2", "strong_punch", "head_kick"]:
		var attack_frames := _attack_frames(attack_name)
		if not attack_frames.is_empty():
			var is_jab := attack_name == "jab" or attack_name == "jab_2"
			var speed_multiplier := (
				JAB_ANIMATION_SPEED_MULTIPLIER if is_jab else ANIMATION_SPEED_MULTIPLIER
			)
			var progress := clampf(attack_progress * speed_multiplier, 0.0, 0.999)
			var frame_idx := int(progress * float(attack_frames.size()))
			frame_idx = clampi(frame_idx, 0, attack_frames.size() - 1)
			if attack_name == "strong_punch" and attack_frames.size() == 9:
				# Play source frames 1..9, hold frame 9 for eleven units, then
				# retract 8..1. Rise and recovery each use six weighted units.
				var power_units := (
					clampf(attack_progress, 0.0, 0.999) * JOE_POWER_PUNCH_TOTAL_UNITS
				)
				var peak_index := attack_frames.size() - 1
				if power_units < JOE_POWER_PUNCH_ASCENT_UNITS:
					var ascent_step := int(floor(
						power_units * float(peak_index) / JOE_POWER_PUNCH_ASCENT_UNITS
					))
					frame_idx = clampi(ascent_step, 0, peak_index - 1)
				elif power_units < (
					JOE_POWER_PUNCH_ASCENT_UNITS + JOE_POWER_PUNCH_PEAK_HOLD_UNITS
				):
					frame_idx = peak_index
				else:
					var recovery_units := (
						power_units - JOE_POWER_PUNCH_ASCENT_UNITS
						- JOE_POWER_PUNCH_PEAK_HOLD_UNITS
					)
					var recovery_step := int(floor(
						recovery_units * float(peak_index) / JOE_POWER_PUNCH_ASCENT_UNITS
					))
					recovery_step = clampi(recovery_step, 0, peak_index - 1)
					frame_idx = peak_index - 1 - recovery_step
			elif attack_name == "head_kick" and attack_frames.size() == 6:
				# Ground combo source order is 1..6. Hold full-extension frame 4
				# for exactly 0.25s across the existing hit window, then play 5-6.
				var combo_kick_progress := clampf(attack_progress, 0.0, 0.999)
				if combo_kick_progress < JOE_COMBO_HEAD_KICK_FRAME_2_PROGRESS:
					frame_idx = 0
				elif combo_kick_progress < JOE_COMBO_HEAD_KICK_FRAME_3_PROGRESS:
					frame_idx = 1
				elif combo_kick_progress < JOE_COMBO_HEAD_KICK_PEAK_START_PROGRESS:
					frame_idx = 2
				elif combo_kick_progress < JOE_COMBO_HEAD_KICK_PEAK_END_PROGRESS:
					frame_idx = 3
				elif combo_kick_progress < JOE_COMBO_HEAD_KICK_FRAME_5_END_PROGRESS:
					frame_idx = 4
				else:
					frame_idx = 5
			elif attack_name == "head_kick" and attack_frames.size() >= 2:
				# Compatibility path for the prior seven-frame head-kick clip.
				# Rise through the poses, hold its final peak, then reverse to frame 1.
				var head_kick_peak_index := attack_frames.size() - 1
				var head_kick_ascent_units := float(head_kick_peak_index)
				var head_kick_total_units := (
					head_kick_ascent_units * 2.0 + JOE_HEAD_KICK_PEAK_HOLD_UNITS
				)
				var head_kick_units := (
					clampf(attack_progress, 0.0, 0.999) * head_kick_total_units
				)
				if head_kick_units < head_kick_ascent_units:
					frame_idx = int(floor(head_kick_units))
				elif head_kick_units < (
					head_kick_ascent_units + JOE_HEAD_KICK_PEAK_HOLD_UNITS
				):
					frame_idx = head_kick_peak_index
				else:
					var recovery_step := int(floor(
						head_kick_units - head_kick_ascent_units
						- JOE_HEAD_KICK_PEAK_HOLD_UNITS
					))
					frame_idx = maxi(head_kick_peak_index - 1 - recovery_step, 0)
			elif attack_name == "strong_punch" and attack_frames.size() == 3:
				# Legacy three-frame strong-punch fallback.
				if progress < 0.20:
					frame_idx = 0
				elif attack_progress < 0.80:
					frame_idx = 1
				else:
					frame_idx = 2
			elif is_jab and attack_frames.size() == 7:
				# Play source frames 1..7, hold frame 7 for seven units, then
				# retract 6..1. Nineteen weighted units fill the whole 0.3467s jab.
				var jab_units := clampf(attack_progress, 0.0, 0.999) * JAB_TOTAL_UNITS
				var jab_peak_index := attack_frames.size() - 1
				if jab_units < JAB_ASCENT_UNITS:
					frame_idx = int(floor(jab_units))
				elif jab_units < JAB_ASCENT_UNITS + JAB_PEAK_HOLD_UNITS:
					frame_idx = jab_peak_index
				else:
					var recovery_step := int(floor(
						jab_units - JAB_ASCENT_UNITS - JAB_PEAK_HOLD_UNITS
					))
					frame_idx = jab_peak_index - 1 - recovery_step
			elif is_jab and attack_frames.size() == 4:
				# Compatibility path for a not-yet-rebuilt legacy resource.
				if progress < 0.20:
					frame_idx = 0
				elif progress < 0.35:
					frame_idx = 1
				elif progress < 0.58:
					frame_idx = 2
				else:
					frame_idx = 3
			var has_weighted_peak := (
				(is_jab and attack_frames.size() == 7)
				or (attack_name == "strong_punch" and attack_frames.size() == 9)
				or (attack_name == "head_kick" and attack_frames.size() >= 2)
			)
			if attack_active and attack_frames.size() >= 3 and not has_weighted_peak:
				frame_idx = clampi(frame_idx, 1, attack_frames.size() - 2)
			_set_sprite_pose(attack_frames[frame_idx])
			_frame_clock = 0.0
			picked = true
	elif attacking and attack_name == "kick":
		# The jump kick follows physical height: authored frames rise to source 8,
		# hold across the upper arc, then reverse as Joe descends. Keep the idle
		# render scale; the kick's reach comes from its authored pose, not zoom.
		if _head_kick.size() == 7:
			_set_sprite_pose(
				_head_kick[_jump_kick_pose_index()], 0.0, 0.0,
				JUMP_POSE_SIZE_MULTIPLIER
			)
		elif not _fly_kick.is_empty():
			# Legacy three-pose fallback for projects without the new jump-kick art.
			var legacy_kick_index := mini(1, _fly_kick.size() - 1)
			_set_sprite_pose(_fly_kick[legacy_kick_index])
		_frame_clock = 0.0
		picked = true
	elif airborne and not attacking and not hurt \
			and _air_kick_visual_active and _head_kick.size() == 7:
		# Continue the authored ascent/descent cycle until touchdown, even if the
		# attack itself hit or recovered before Joe landed.
		_set_sprite_pose(
			_head_kick[_jump_kick_pose_index()], 0.0, 0.0,
			JUMP_POSE_SIZE_MULTIPLIER
		)
		_frame_clock = 0.0
		picked = true
	elif airborne and not attacking and not hurt \
			and _air_kick_pose_remaining > 0.0 and not _fly_kick.is_empty():
		# Preserve the old whiff-only visual extension when only fly-kick art exists.
		var legacy_kick_index := mini(1, _fly_kick.size() - 1)
		_set_sprite_pose(_fly_kick[legacy_kick_index])
		_frame_clock = 0.0
		picked = true
	elif airborne and not attacking and _jump_up.size() == 7:
		# Map the seven authored poses to jump height, with source frame 7 shown
		# on the first apex tick. The same height mapping reverses 6..1 on descent.
		# All use the idle render scale; source-authored pose bounds remain intact.
		var jump_index := 0
		if _jump_start_pending:
			jump_index = 0
			_jump_start_pending = false
		elif jump_apex_reached_this_frame:
			jump_index = _jump_up.size() - 1
		else:
			var apex_height := maxf(_jump_apex_height, 1.0)
			var jump_progress := clampf(jump_h / apex_height, 0.0, 1.0)
			# Divide the jump height into seven bands; the final band holds the
			# peak pose as Joe approaches and leaves the apex.
			var height_band := int(floor(
				jump_progress * float(_jump_up.size())
			))
			jump_index = clampi(height_band, 0, _jump_up.size() - 1)
		_set_sprite_pose(
			_jump_up[jump_index], 0.0, 0.0, JUMP_POSE_SIZE_MULTIPLIER
		)
		_frame_clock = 0.0
		picked = true
	elif airborne and not attacking and _jump.size() >= 4:
		# Backward-compatible fallback for projects without New jump up art.
		# Keep source 1 for takeoff, source 2 held in air, and source 4 landing.
		var jidx := 1 if _jump_start_pending else 2
		_jump_start_pending = false
		_set_sprite_pose(_jump[jidx])
		_frame_clock = 0.0
		picked = true

	# Keep the existing landing-absorb hold, but finish the new no-attack jump
	# on source frame 1 instead of switching to the retired legacy landing pose.
	# `land_t` is physics-synced; gameplay movement/timing is unchanged.
	if not picked and land_t >= 0.0 and land_t < LANDING_POSE_HOLD_DURATION \
			and not attacking and not moving \
			and (_jump_up.size() == 7 or _jump.size() >= 3):
		var landing_texture: Texture2D
		var landing_size_multiplier := 1.0
		if _air_kick_visual_active and _head_kick.size() == 7:
			landing_texture = _head_kick[0]
			landing_size_multiplier = JUMP_POSE_SIZE_MULTIPLIER
		elif _jump_up.size() == 7:
			landing_texture = _jump_up[0]
			landing_size_multiplier = JUMP_POSE_SIZE_MULTIPLIER
		else:
			landing_texture = _jump[_jump.size() - 2]
		_set_sprite_pose(landing_texture, 0.0, 0.0, landing_size_multiplier)
		_frame_clock = 0.0
		picked = true

	if picked:
		_idle_clock = 0.0
	if not picked:
		if moving and not _walk.is_empty():
			_idle_clock = 0.0
			_frame_clock += delta * FRAMES.get_animation_speed("walk")
			var idx := int(_frame_clock) % _walk.size()
			_set_sprite_pose(_walk[idx])
		else:
			_frame_clock = 0.0
			if not _idle_loop.is_empty():
				_idle_clock = fposmod(
					_idle_clock + delta * FRAMES.get_animation_speed("idle"),
					float(_idle_loop.size())
				)
				var idle_index := int(floor(_idle_clock))
				_set_sprite_pose(_idle_loop[idle_index])
			else:
				_idle_clock = 0.0
				_set_sprite_pose(_idle_tex)

	# Update flip after _set_sprite_pose so the ghost captures the old facing.
	_sprite.flip_h = facing == -1
	if _shader_mat != null:
		# The 23 authored idle poses provide the full idle motion; do not layer
		# the legacy shader bob on top of them.
		_shader_mat.set_shader_parameter("facing", float(facing))
		_shader_mat.set_shader_parameter("idle_bob", 0.0)
	queue_redraw()
	self_modulate = Color.WHITE


func _tick_air_kick_pose_hold(delta: float) -> void:
	var air_kick_active := airborne and attacking and attack_name == "kick"
	if air_kick_active and not _air_kick_was_active:
		_air_kick_pose_remaining = AIR_KICK_POSE_DURATION
		_air_kick_visual_active = _head_kick.size() == 7
	if air_kick_active:
		_air_kick_was_active = true
	elif _air_kick_was_active:
		# The legacy pose keeps its whiff-only extension. New authored jump-kick
		# poses keep following jump height after hit/recovery, through touchdown.
		if attack_hit or hurt or not airborne:
			_air_kick_pose_remaining = 0.0
		_air_kick_was_active = false

	if _air_kick_visual_active and (
			hurt or (not airborne and (
				land_t < 0.0 or land_t >= LANDING_POSE_HOLD_DURATION
			))
	):
		_air_kick_visual_active = false

	if _air_kick_pose_remaining > 0.0:
		if not airborne or hurt:
			_air_kick_pose_remaining = 0.0
		else:
			_air_kick_pose_remaining = maxf(_air_kick_pose_remaining - delta, 0.0)


func _jump_kick_pose_index() -> int:
	if _head_kick.size() != 7:
		return 0
	var peak_index := _head_kick.size() - 1
	var apex_height := maxf(_jump_apex_height, 1.0)
	var jump_progress := clampf(jump_h / apex_height, 0.0, 1.0)
	if jump_progress >= JOE_JUMP_KICK_PEAK_HEIGHT_START:
		return peak_index
	var ascent_progress := jump_progress / JOE_JUMP_KICK_PEAK_HEIGHT_START
	return clampi(int(floor(ascent_progress * float(peak_index))), 0, peak_index - 1)


func _palette() -> Dictionary:
	match kind:
		"player":
			return {
				"jacket": Color("#2f6df6"), "pants": Color("#1b2a55"),
				"skin": Color("#e8b88a"), "hair": Color("#241a12"),
				"shoe": Color("#101018"), "band": Color("#ff3355"),
			}
		"bruiser":
			return {
				"jacket": Color("#7a3fd0"), "pants": Color("#2c2138"),
				"skin": Color("#c98a5e"), "hair": Color("#16161c"),
				"shoe": Color("#101018"), "band": Color("#16161c"),
			}
		_:
			return {
				"jacket": Color("#2f9e5a"), "pants": Color("#233026"),
				"skin": Color("#d9a06b"), "hair": Color("#1c1c22"),
				"shoe": Color("#101018"), "band": Color("#1c1c22"),
			}


func _draw() -> void:
	if kind == "player" or kind == "punk":
		# Use the displayed sprite texture for a pose-matched ground shadow.
		# The sprite's bottom edge is aligned to the fighter's feet; flip the
		# silhouette consistently when the fighter turns around.
		if _sprite != null and _sprite.texture != null:
			var pose_tex: Texture2D = _sprite.texture
			var fx := 1.0 if facing == 1 else -1.0
			var pose_scale_x := _sprite.scale.x
			var pose_scale_y := _sprite.scale.y
			var sw := float(pose_tex.get_width()) * pose_scale_x
			var sprite_h := float(pose_tex.get_height()) * pose_scale_y
			var sh := sprite_h * SHADOW_SQUASH
			var pose_center_x := _sprite.position.x + sw * 0.5
			var shadow_rect_x := pose_center_x * fx - sw * 0.5
			var foot_baseline := _sprite_foot_baseline()
			var pose_foot_y := (
				_sprite.position.y
				+ foot_baseline * pose_scale_y
				+ _punk_knockdown_lift
			)
			var shadow_texture_y := -sh * foot_baseline / float(pose_tex.get_height())
			draw_set_transform(
				Vector2(0.0, SHADOW_SOUTH_OFFSET - position.y + pose_foot_y), 0.0,
				Vector2(fx, -1.0)
			)
			draw_texture_rect(
				pose_tex,
				Rect2(Vector2(shadow_rect_x, shadow_texture_y), Vector2(sw, sh)),
				false, Color(0.0, 0.0, 0.0, SHADOW_ALPHA)
			)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	if fighter == null:
		return
	var pal := _palette()
	if knocked_down:
		_draw_procedural_knockdown(pal)
		return
	var f := float(facing)
	var lean := -4.0 * f if hurt else 0.0

	var hip_y := -13.0
	var shoulder_y := -29.0
	var arm_y := shoulder_y + 3.0
	var walk_phase := anim_time * 11.0
	var swing := sin(walk_phase) if moving else 0.0
	var breathe := sin(anim_time * 3.0) * 0.6
	var visual_attack_progress := clampf(
		attack_progress * ANIMATION_SPEED_MULTIPLIER, 0.0, 1.0
	)
	_draw_procedural_shadow(f, lean, hip_y, shoulder_y, arm_y, swing, breathe)

	# --- legs ---
	if airborne and attack_name == "kick":
		_draw_limb(
			Vector2(lean, hip_y),
			Vector2(f * 19.0 + lean, hip_y + 3.0),
			6.0, pal["pants"], pal["shoe"]
		)
		_draw_limb(
			Vector2(lean, hip_y),
			Vector2(-f * 7.0 + lean, hip_y + 8.0),
			5.0, pal["pants"], pal["shoe"]
		)
	elif airborne:
		_draw_limb(Vector2(-3.0 + lean, hip_y), Vector2(-7.0 + lean, hip_y + 7.0), 5.0, pal["pants"], pal["shoe"])
		_draw_limb(Vector2(3.0 + lean, hip_y), Vector2(8.0 + lean, hip_y + 5.0), 5.0, pal["pants"], pal["shoe"])
	else:
		var leg_swing := swing * 5.0 * f
		_draw_limb(Vector2(-3.0 + lean, hip_y), Vector2(-3.0 + leg_swing + lean, 0.0), 5.0, pal["pants"], pal["shoe"])
		_draw_limb(Vector2(3.0 + lean, hip_y), Vector2(3.0 - leg_swing + lean, 0.0), 5.0, pal["pants"], pal["shoe"])

	# --- torso ---
	var tw := 15.0
	draw_rect(Rect2(-tw * 0.5 + lean, shoulder_y + breathe * 0.3, tw, hip_y - shoulder_y + 4.0), pal["jacket"])
	draw_rect(Rect2(-1.0 + lean, shoulder_y + breathe * 0.3, 2.0, hip_y - shoulder_y + 4.0), pal["jacket"].darkened(0.4))
	draw_rect(Rect2(-tw * 0.5 + lean, hip_y - 2.0, tw, 3.0), Color(0.1, 0.1, 0.12))

	# --- head ---
	var head_y := shoulder_y - 7.0 + breathe * 0.5
	draw_circle(Vector2(lean, head_y - 1.5), 7.5, pal["hair"])
	draw_circle(Vector2(lean, head_y + 1.5), 6.5, pal["skin"])
	if kind == "player":
		draw_rect(Rect2(lean - 7.0, head_y - 3.0, 14.0, 3.0), pal["band"])
	draw_rect(Rect2(lean + 2.0 * f - 1.0, head_y, 2.0, 2.0), Color(0.1, 0.1, 0.12))

	# --- arms ---
	if attacking and attack_name == "special":
		var spin := visual_attack_progress * TAU * 2.0
		_draw_limb(
			Vector2(lean, arm_y),
			Vector2(cos(spin) * 17.0 + lean, arm_y + sin(spin) * 6.0),
			5.0, pal["jacket"], pal["skin"]
		)
		_draw_limb(
			Vector2(lean, arm_y),
			Vector2(cos(spin + PI) * 17.0 + lean, arm_y + sin(spin + PI) * 6.0),
			5.0, pal["jacket"], pal["skin"]
		)
		draw_arc(Vector2(lean, arm_y), 17.0, spin - 1.2, spin, 10, Color(1, 1, 1, 0.35), 2.0)
	elif attacking:
		var p := visual_attack_progress
		var ext := sin(p * PI)
		_draw_limb(
			Vector2(4.0 * f + lean, arm_y),
			Vector2((6.0 + 20.0 * ext) * f + lean, arm_y + 2.0 - 4.0 * ext),
			5.0, pal["jacket"], pal["skin"]
		)
		_draw_limb(
			Vector2(-4.0 * f + lean, arm_y),
			Vector2(-6.0 * f + lean, arm_y + 8.0),
			5.0, pal["jacket"], pal["skin"]
		)
	elif hurt:
		_draw_limb(Vector2(4.0 * f + lean, arm_y), Vector2(10.0 * f + lean, arm_y - 6.0), 5.0, pal["jacket"], pal["skin"])
		_draw_limb(Vector2(-4.0 * f + lean, arm_y), Vector2(-8.0 * f + lean, arm_y - 4.0), 5.0, pal["jacket"], pal["skin"])
	else:
		var arm_swing := swing * 4.0 * f if moving else 0.0
		_draw_limb(
			Vector2(5.0 * f + lean, arm_y),
			Vector2(6.0 * f + arm_swing + lean, arm_y + 13.0),
			5.0, pal["jacket"], pal["skin"]
		)
		_draw_limb(
			Vector2(-5.0 * f + lean, arm_y),
			Vector2(-6.0 * f - arm_swing + lean, arm_y + 13.0),
			5.0, pal["jacket"], pal["skin"]
		)


func _draw_procedural_knockdown(pal: Dictionary) -> void:
	# A simple grounded fallback pose for procedural enemies until a dedicated
	# downed sprite/animation is supplied. The actual state and recovery timing
	# are owned by Fighter; this only changes the presentation.
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.22))
	draw_circle(Vector2(0.0, 8.0), 25.0, Color(0.0, 0.0, 0.0, SHADOW_ALPHA))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var f := float(facing)
	var body_y := -7.0
	draw_rect(Rect2(-17.0, body_y - 5.0, 34.0, 11.0), pal["jacket"])
	draw_rect(Rect2(-15.0, body_y + 3.0, 30.0, 7.0), pal["pants"])
	draw_rect(Rect2(-33.0, body_y + 3.0, 14.0, 5.0), pal["shoe"])
	draw_rect(Rect2(19.0, body_y + 3.0, 14.0, 5.0), pal["shoe"])

	var head := Vector2(-f * 25.0, body_y - 1.0)
	draw_circle(head + Vector2(0.0, -1.5), 7.0, pal["hair"])
	draw_circle(head + Vector2(0.0, 1.0), 5.5, pal["skin"])
	if kind == "player":
		draw_rect(Rect2(head.x - 6.0, head.y - 3.0, 12.0, 2.5), pal["band"])

	_draw_limb(Vector2(f * 3.0, body_y - 2.0),
			Vector2(f * 14.0, body_y - 10.0), 4.0, pal["jacket"], pal["skin"])
	_draw_limb(Vector2(-f * 3.0, body_y + 1.0),
			Vector2(-f * 12.0, body_y + 9.0), 4.0, pal["jacket"], pal["skin"])
	_draw_limb(Vector2(f * 7.0, body_y + 6.0),
			Vector2(f * 23.0, body_y + 12.0), 5.0, pal["pants"], pal["shoe"])
	_draw_limb(Vector2(-f * 9.0, body_y + 6.0),
			Vector2(-f * 26.0, body_y + 10.0), 5.0, pal["pants"], pal["shoe"])


func _draw_procedural_shadow(
		f: float, lean: float, hip_y: float, shoulder_y: float,
		arm_y: float, swing: float, breathe: float) -> void:
	# Enemy fighters are procedural, so redraw the current limb/torso/head
	# pose as one flattened silhouette. Negative Y scale flips the body below
	# the feet, toward screen-south; offset cancels the visual jump lift.
	var shadow := Color(0.0, 0.0, 0.0, SHADOW_ALPHA)
	var visual_attack_progress := clampf(
		attack_progress * ANIMATION_SPEED_MULTIPLIER, 0.0, 1.0
	)
	draw_set_transform(
		Vector2(0.0, SHADOW_SOUTH_OFFSET - position.y), 0.0,
		Vector2(1.0, -SHADOW_SQUASH)
	)

	if airborne and attack_name == "kick":
		_draw_limb(Vector2(lean, hip_y), Vector2(f * 19.0 + lean, hip_y + 3.0), 6.0, shadow, shadow)
		_draw_limb(Vector2(lean, hip_y), Vector2(-f * 7.0 + lean, hip_y + 8.0), 5.0, shadow, shadow)
	elif airborne:
		_draw_limb(Vector2(-3.0 + lean, hip_y), Vector2(-7.0 + lean, hip_y + 7.0), 5.0, shadow, shadow)
		_draw_limb(Vector2(3.0 + lean, hip_y), Vector2(8.0 + lean, hip_y + 5.0), 5.0, shadow, shadow)
	else:
		var leg_swing := swing * 5.0 * f
		_draw_limb(Vector2(-3.0 + lean, hip_y), Vector2(-3.0 + leg_swing + lean, 0.0), 5.0, shadow, shadow)
		_draw_limb(Vector2(3.0 + lean, hip_y), Vector2(3.0 - leg_swing + lean, 0.0), 5.0, shadow, shadow)

	var tw := 15.0
	draw_rect(Rect2(-tw * 0.5 + lean, shoulder_y + breathe * 0.3,
			tw, hip_y - shoulder_y + 4.0), shadow)
	draw_rect(Rect2(-tw * 0.5 + lean, hip_y - 2.0, tw, 3.0), shadow)
	var head_y := shoulder_y - 7.0 + breathe * 0.5
	draw_circle(Vector2(lean, head_y), 7.5, shadow)

	if attacking and attack_name == "special":
		var spin := visual_attack_progress * TAU * 2.0
		_draw_limb(Vector2(lean, arm_y),
				Vector2(cos(spin) * 17.0 + lean, arm_y + sin(spin) * 6.0),
				5.0, shadow, shadow)
		_draw_limb(Vector2(lean, arm_y),
				Vector2(cos(spin + PI) * 17.0 + lean, arm_y + sin(spin + PI) * 6.0),
				5.0, shadow, shadow)
	elif attacking:
		var p := visual_attack_progress
		var ext := sin(p * PI)
		_draw_limb(Vector2(4.0 * f + lean, arm_y),
				Vector2((6.0 + 20.0 * ext) * f + lean, arm_y + 2.0 - 4.0 * ext),
				5.0, shadow, shadow)
		_draw_limb(Vector2(-4.0 * f + lean, arm_y),
				Vector2(-6.0 * f + lean, arm_y + 8.0),
				5.0, shadow, shadow)
	elif hurt:
		_draw_limb(Vector2(4.0 * f + lean, arm_y), Vector2(10.0 * f + lean, arm_y - 6.0), 5.0, shadow, shadow)
		_draw_limb(Vector2(-4.0 * f + lean, arm_y), Vector2(-8.0 * f + lean, arm_y - 4.0), 5.0, shadow, shadow)
	else:
		var arm_swing := swing * 4.0 * f if moving else 0.0
		_draw_limb(Vector2(5.0 * f + lean, arm_y),
				Vector2(6.0 * f + arm_swing + lean, arm_y + 13.0),
				5.0, shadow, shadow)
		_draw_limb(Vector2(-5.0 * f + lean, arm_y),
				Vector2(-6.0 * f - arm_swing + lean, arm_y + 13.0),
				5.0, shadow, shadow)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_limb(from: Vector2, to: Vector2, width: float, col: Color, tip: Color) -> void:
	draw_line(from, to, col, width)
	draw_circle(to, width * 0.55, tip)
