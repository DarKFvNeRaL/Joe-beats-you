extends Node2D
## Character renderer with two modes behind one interface:
##
## - kind == "player": sprite mode — source-animation frames from
##   assets/characters/joe_307x539, loaded through a SpriteFrames resource.
##   Pixel-art filtering and one uniform frame scale/feet anchor are applied
##   here, so base_scale remains 1.
## - any other kind: the original procedural placeholder drawing,
##   authored in 640x360 design units (base_scale = 3 -> 1080p).
##
## Fighter pushes pose fields every frame; this node only presents them.

const FRAMES: SpriteFrames = preload("res://assets/characters/joe_307x539/joe_frames.tres")
const SPRITE_FRAME_SCALE := 0.75  # 307x539 import (512px max) -> legacy ~220px character height

# Pose-matched contact shadows, projected below the feet (screen-south).
const SHADOW_SQUASH := 0.18   # silhouette height -> flat ground smear
const SHADOW_ALPHA := 0.5     # all pose-matched silhouettes are 50% opaque
const SHADOW_SOUTH_OFFSET := 0.0  # starts at the feet and extends down-screen
const AIR_KICK_POSE_DURATION := 0.50  # whiff-only visual hold; combat stays 0.34s
const JAB_ANIMATION_SPEED_MULTIPLIER := 1.15  # presentation only; combat timings unchanged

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
var attacking := false
var attack_active := false
var attack_hit := false
var attack_progress := 0.0
var attack_name := ""
var airborne := false
var jump_h := 0.0     # physical jump height in px (pushed by fighter.gd)
var jump_v := 0.0     # physical jump velocity (pushed by fighter.gd)
var flash := false
var anim_time := 0.0

# sprite mode
var _sprite: Sprite2D
var _shader_mat: ShaderMaterial
var _idle_tex: Texture2D
var _walk: Array = []
var _jab: Array = []
var _fly_kick: Array = []
var _jump: Array = []
var _frame_clock := 0.0
var _air_kick_pose_remaining := 0.0
var _air_kick_was_active := false
var _airborne_seen := false
var _jump_start_pending := false
var land_t := -1.0           # s since touchdown, physics-synced by
                             # fighter from anim_time (<0 = airborne)


func _setup_mode() -> void:
	if kind != "player" or _sprite != null:
		return
	base_scale = 1.0
	_idle_tex = _get_animation_frame("idle", 0)
	_walk = _get_animation_frames("walk")
	_jab = _get_animation_frames("jab")
	_fly_kick = _get_animation_frames("fly_kick")
	_jump = _get_animation_frames("jump")
	if _idle_tex == null:
		push_warning("Joe SpriteFrames missing — run tools/prep_sprites.cjs and tools/build_joe_spriteframes.gd")
		return

	_sprite = Sprite2D.new()
	_sprite.centered = false
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.scale = Vector2.ONE * SPRITE_FRAME_SCALE
	_set_sprite_pose(_idle_tex)
	add_child(_sprite)

	# 2.5D shading: pseudo-normal diffuse + specular reflections +
	# rim, computed from the sprite's own luminance
	# (shaders/fighter_25d.gdshader — all amounts are uniforms).
	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = load("res://shaders/fighter_25d.gdshader")
	_shader_mat.set_shader_parameter("facing", float(facing))
	_sprite.material = _shader_mat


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


func _set_sprite_pose(texture: Texture2D) -> void:
	if _sprite == null or texture == null:
		return
	_sprite.texture = texture
	var draw_size := Vector2(texture.get_width(), texture.get_height()) * SPRITE_FRAME_SCALE
	_sprite.position = Vector2(-draw_size.x * 0.5, -draw_size.y)


func _process(delta: float) -> void:
	if kind == "player":
		_update_sprite(delta)
	else:
		# Procedural mode: _draw content must be re-issued to animate
		# (the original art never called this — poses froze after frame 1).
		queue_redraw()


func _update_sprite(delta: float) -> void:
	if _sprite == null:
		return

	_sprite.flip_h = facing == -1
	if airborne:
		if not _airborne_seen:
			_airborne_seen = true
			_jump_start_pending = true
		if attacking:
			_jump_start_pending = false  # an attack pose supersedes takeoff
	else:
		_airborne_seen = false
		_jump_start_pending = false
	_tick_air_kick_pose_hold(delta)
	var bob := 0.0

	var picked := false   # a branch below chose a texture this tick

	if attacking and attack_name == "jab" and not _jab.is_empty():
		# Drive the supplied guard -> extension -> recover poses through the
		# existing 0.3467s attack; the two middle poses cover its active
		# window. Armor, lockout and hit timing stay unchanged.
		var progress := clampf(attack_progress * JAB_ANIMATION_SPEED_MULTIPLIER,
				0.0, 0.999)
		var jidx := int(progress * float(_jab.size()))
		if _jab.size() == 4:
			if progress < 0.20:
				jidx = 0
			elif progress < 0.35:
				jidx = 1
			elif progress < 0.58:
				jidx = 2
			else:
				jidx = 3
			# Keep a punch pose during the original hit window even though
			# the visual wind-up advances 15% faster.
			if attack_active:
				jidx = clampi(jidx, 1, 2)
		_set_sprite_pose(_jab[jidx])
		_frame_clock = 0.0
		picked = true
	elif attacking and attack_name == "kick" and not _fly_kick.is_empty():
		# Hold the supplied extended middle kick pose for the entire attack.
		# Animation is presentational; timing/damage/hitboxes stay in game logic.
		var kidx := mini(1, _fly_kick.size() - 1)
		_set_sprite_pose(_fly_kick[kidx])
		_frame_clock = 0.0
		picked = true
	elif airborne and not attacking and not hurt \
			and _air_kick_pose_remaining > 0.0 and not _fly_kick.is_empty():
		# A missed kick gets a presentation-only extension to 0.50s total.
		# On-hit attacks end on their original 0.34s combat duration.
		var kidx := mini(1, _fly_kick.size() - 1)
		_set_sprite_pose(_fly_kick[kidx])
		_frame_clock = 0.0
		picked = true
	elif airborne and not attacking and _jump.size() >= 4:
		# Generated sequence: [IDLE, source 1, source 2, source 4, IDLE].
		# Show takeoff source 1 for one render frame, then hold source 2
		# unchanged for the rest of the airtime. Source 3 is omitted.
		var jidx := 1 if _jump_start_pending else 2
		_jump_start_pending = false
		_set_sprite_pose(_jump[jidx])
		_frame_clock = 0.0
		picked = true

	# Grounded landing absorb: show raw source frame 4 for 0.10s,
	# then return to idle. `land_t` is physics-synced; movement stays locked
	# for 0.15s, so a held direction takes over cleanly after the pose.
	if not picked and land_t >= 0.0 and land_t < 0.10 \
			and not attacking and not moving and _jump.size() >= 3:
		_set_sprite_pose(_jump[_jump.size() - 2])
		_frame_clock = 0.0
		picked = true

	if not picked:
		if moving and not _walk.is_empty():
			_frame_clock += delta * FRAMES.get_animation_speed("walk")
			var idx := int(_frame_clock) % _walk.size()
			_set_sprite_pose(_walk[idx])
		else:
			_frame_clock = 0.0
			_set_sprite_pose(_idle_tex)
			# Breathing is UPPER BODY ONLY (shader displaces fragments
			# above the hip line): bobbing the node moved the feet and the
			# baked floor shadow too — he looked like he was levitating.
			bob = sin(anim_time * 3.0) * 2.0

	if _shader_mat != null:
		# Key light stays fixed in screen space when Joe turns; bob is
		# non-zero only in the idle branch above.
		_shader_mat.set_shader_parameter("facing", float(facing))
		_shader_mat.set_shader_parameter("idle_bob", bob)
	queue_redraw()

	# Hit flash via overbright self-modulate (parent modulate carries alpha).
	self_modulate = Color(3.0, 3.0, 3.0, 1.0) if flash else Color.WHITE


func _tick_air_kick_pose_hold(delta: float) -> void:
	var air_kick_active := airborne and attacking and attack_name == "kick"
	if air_kick_active and not _air_kick_was_active:
		_air_kick_pose_remaining = AIR_KICK_POSE_DURATION
	if air_kick_active:
		_air_kick_was_active = true
	elif _air_kick_was_active:
		# Extend only a genuine whiff that ends normally in midair. A hit,
		# interruption, or landing keeps the existing pose end unchanged.
		if attack_hit or hurt or not airborne:
			_air_kick_pose_remaining = 0.0
		_air_kick_was_active = false

	if _air_kick_pose_remaining > 0.0:
		if not airborne or hurt:
			_air_kick_pose_remaining = 0.0
		else:
			_air_kick_pose_remaining = maxf(_air_kick_pose_remaining - delta, 0.0)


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
	if kind == "player":
		# Use the exact texture currently on Joe, so the flattened shadow
		# follows idle/walk/jab/jump/kick poses. Flip the vertical projection
		# below the feet (positive screen Y = south) and counter the jump lift.
		if _sprite != null and _sprite.texture != null:
			var pose_tex: Texture2D = _sprite.texture
			var fx := 1.0 if facing == 1 else -1.0
			var sw := float(pose_tex.get_width()) * SPRITE_FRAME_SCALE
			var sh := float(pose_tex.get_height()) * SPRITE_FRAME_SCALE * SHADOW_SQUASH
			draw_set_transform(
				Vector2(0.0, SHADOW_SOUTH_OFFSET - position.y), 0.0,
				Vector2(fx, -1.0)
			)
			draw_texture_rect(
				pose_tex,
				Rect2(Vector2(-sw * 0.5, -sh), Vector2(sw, sh)),
				false, Color(0.0, 0.0, 0.0, SHADOW_ALPHA)
			)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	if fighter == null:
		return
	var pal := _palette()
	var f := float(facing)
	var lean := -4.0 * f if hurt else 0.0

	var hip_y := -13.0
	var shoulder_y := -29.0
	var arm_y := shoulder_y + 3.0
	var walk_phase := anim_time * 11.0
	var swing := sin(walk_phase) if moving else 0.0
	var breathe := sin(anim_time * 3.0) * 0.6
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
		var spin := attack_progress * TAU * 2.0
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
		var p := clampf(attack_progress, 0.0, 1.0)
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

	# Hit flash.
	if flash:
		draw_rect(Rect2(-9.0, -44.0, 18.0, 44.0), Color(1.0, 1.0, 1.0, 0.55))


func _draw_procedural_shadow(
		f: float, lean: float, hip_y: float, shoulder_y: float,
		arm_y: float, swing: float, breathe: float) -> void:
	# Enemy fighters are procedural, so redraw the current limb/torso/head
	# pose as one flattened silhouette. Negative Y scale flips the body below
	# the feet, toward screen-south; offset cancels the visual jump lift.
	var shadow := Color(0.0, 0.0, 0.0, SHADOW_ALPHA)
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
		var spin := attack_progress * TAU * 2.0
		_draw_limb(Vector2(lean, arm_y),
				Vector2(cos(spin) * 17.0 + lean, arm_y + sin(spin) * 6.0),
				5.0, shadow, shadow)
		_draw_limb(Vector2(lean, arm_y),
				Vector2(cos(spin + PI) * 17.0 + lean, arm_y + sin(spin + PI) * 6.0),
				5.0, shadow, shadow)
	elif attacking:
		var p := clampf(attack_progress, 0.0, 1.0)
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
