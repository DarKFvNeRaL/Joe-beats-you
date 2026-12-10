class_name Fighter
extends CharacterBody2D
## Base class for player and enemies.
##
## 2.5D model: `position.y` is the *depth lane* (far = small y, near = big y)
## and drives y-sorting only; character size stays fixed across lanes. Jumping
## is a purely visual offset (`jump_height`) and never fights with the depth axis.
##
## The game runs natively at 1920×1080; all spatial values are in 1080p
## units (the old 640×360 design values ×3). Timings and damage are
## resolution-independent and unchanged.

signal died(fighter: Fighter)
signal health_changed(current: int, maximum: int)

enum Team { PLAYER, ENEMY }
enum State { IDLE, WALK, ATTACK, HURT, KNOCKDOWN, DEAD }

## Character art is drawn in 640×360 design units and scaled up by this.
const DESIGN_SCALE := 3.0
const CHARACTER_SIZE_MULTIPLIER := 1.10  # visual-only +10% for every pose
const JUMP_GRAVITY := 2646.0  # 10% lower; jump apex is preserved via launch speed
const KNOCKDOWN_ARC_HORIZONTAL_SPEED := 545.5  # ~400px over 44 airborne movement ticks at 60Hz
const KNOCKDOWN_ARC_LAUNCH_VELOCITY := 998.0  # ~180px apex over ~0.75s at 60Hz
const KNOCKDOWN_BOUNCE_LAUNCH_VELOCITY := 252.0  # one ~10px rebound for surviving knockdowns
const ENEMY_KNOCKDOWN_GROUND_HOLD_AFTER_REBOUND := 1.5
const KNOCKDOWN_KO_BOUNCE_LAUNCH_VELOCITY := 348.0  # one ~20px rebound after death
const PLAYER_KO_GROUND_CONTACT_TIME := 0.20  # finish the existing fall/tilt before rebounding
const ENEMY_HIT_SHAKE_AMPLITUDE := 10.0  # visible horizontal art-only offset in world pixels
const ENEMY_HIT_SHAKE_VERTICAL_AMPLITUDE := 4.0
const ENEMY_HIT_SHAKE_HORIZONTAL_FREQUENCY := 14.0
const ENEMY_HIT_SHAKE_VERTICAL_FREQUENCY := 18.0
const ART_SCRIPT := preload("res://scripts/art/fighter_art.gd")

@export var team: Team = Team.ENEMY
@export var max_health: int = 24
@export var move_speed: float = 390.0
@export var depth_speed: float = 315.0
@export var body_width: float = 78.0
@export var lane_top: float = 828.0
@export var lane_bottom: float = 1080.0
@export var bounds_x: Vector2 = Vector2(30.0, 7170.0)

var health: int = 1
var state: State = State.IDLE
var facing: int = 1
var lane_y: float = 825.0
var jump_height: float = 0.0
var jump_velocity: float = 0.0
var _was_air := false        # landing-edge detector for art.land_t
var _land_anchor := 0.0      # anim_time at touchdown
var move_dir := Vector2.ZERO
var knockback := Vector2.ZERO
var hurt_timer := 0.0
var hurt_elapsed := 0.0
var hurt_reaction_index := 0
var hard_stun := false
var knockdown_timer := 0.0
var knockdown_elapsed := 0.0
var knockdown_arc := false
var knockdown_bounce_pending := false
var knockdown_bouncing := false
var hit_shake_timer := 0.0
var hit_shake_duration := 0.0
var invuln_timer := 0.0
var combo_rehit_attacker_id := 0
var combo_rehit_timer := 0.0
var anim_time := 0.0
var spawn_timer := 0.35
var corpse_timer := 0.0
var dead := false

var attack: Dictionary = {}
var attack_time := 0.0
var attack_name := ""
var combo_step := 0
var combo_queued := false
var attack_hit_ids := {}
var lunge_velocity := 0.0

var art: Node2D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	add_to_group("fighters")
	health = max_health
	lane_y = position.y
	art = ART_SCRIPT.new()
	art.name = "Art"
	art.fighter = self
	add_child(art)
	health_changed.emit(health, max_health)


func _physics_process(delta: float) -> void:
	if dead:
		corpse_timer += delta
		_tick_hit_shake(delta)
		if team == Team.ENEMY:
			# Enemy KOs use the shared launch/fall arc before rebounding.
			_tick_jump(delta)
			_move_knockback(delta)
		elif corpse_timer >= PLAYER_KO_GROUND_CONTACT_TIME:
			# Preserve Joe's existing fall/tilt, then apply the same small rebound.
			_tick_jump(delta)
		if team == Team.ENEMY and corpse_timer > 1.5:
			queue_free()
		else:
			_update_visual()
		return

	_tick_timers(delta)
	_tick_jump(delta)
	_update_control(delta)

	match state:
		State.HURT, State.KNOCKDOWN:
			_move_knockback(delta)
		State.ATTACK:
			_tick_attack(delta)
		_:
			_move_free(delta)

	_update_visual()


func _tick_timers(delta: float) -> void:
	anim_time += delta
	if anim_time > 10000.0:
		anim_time = 0.0
	if invuln_timer > 0.0:
		invuln_timer -= delta
	if spawn_timer > 0.0:
		spawn_timer -= delta
	if combo_rehit_timer > 0.0:
		combo_rehit_timer = maxf(combo_rehit_timer - delta, 0.0)
		if combo_rehit_timer <= 0.0:
			combo_rehit_attacker_id = 0
	if state == State.HURT:
		hurt_timer -= delta
		hurt_elapsed += delta
		if hurt_timer <= 0.0:
			hurt_timer = 0.0
			hurt_elapsed = 0.0
			hurt_reaction_index = 0
			hard_stun = false
			state = State.IDLE
	elif state == State.KNOCKDOWN:
		knockdown_timer -= delta
		knockdown_elapsed += delta
		if knockdown_timer <= 0.0:
			knockdown_timer = 0.0
			var enemy_still_rebounding := (
				team == Team.ENEMY
				and (knockdown_bounce_pending or knockdown_bouncing
					or jump_height > 0.0 or jump_velocity > 0.0)
			)
			if not enemy_still_rebounding:
				knockdown_elapsed = 0.0
				knockdown_arc = false
				jump_height = 0.0
				jump_velocity = 0.0
				hurt_timer = 0.0
				hurt_reaction_index = 0
				hard_stun = false
				state = State.IDLE
				knockdown_bounce_pending = false
				knockdown_bouncing = false

	_tick_hit_shake(delta)


func _tick_hit_shake(delta: float) -> void:
	hit_shake_timer = maxf(hit_shake_timer - delta, 0.0)


func _tick_jump(delta: float) -> void:
	# Knockdowns without a flight arc are already grounded, so start their
	# rebound on the next physics tick. Arc knockdowns start it on contact below.
	if jump_height <= 0.0 and jump_velocity <= 0.0 and knockdown_bounce_pending:
		_start_knockdown_bounce()
		_on_land()
		return

	if jump_height > 0.0 or jump_velocity > 0.0:
		var landing_is_rebound := knockdown_bouncing
		jump_velocity -= JUMP_GRAVITY * delta
		jump_height += jump_velocity * delta
		if jump_height <= 0.0:
			jump_height = 0.0
			if knockdown_bounce_pending:
				_start_knockdown_bounce()
			else:
				jump_velocity = 0.0
				knockdown_bouncing = false
			if not landing_is_rebound:
				_on_land()
			elif team == Team.ENEMY and state == State.KNOCKDOWN:
				# Start the grounded recovery only after the rebound has completed.
				knockdown_timer = ENEMY_KNOCKDOWN_GROUND_HOLD_AFTER_REBOUND


func _start_knockdown_bounce() -> void:
	knockdown_bounce_pending = false
	knockdown_bouncing = true
	jump_velocity = (
		KNOCKDOWN_KO_BOUNCE_LAUNCH_VELOCITY
		if dead else KNOCKDOWN_BOUNCE_LAUNCH_VELOCITY
	)


func _on_land() -> void:
	pass


func _update_control(_delta: float) -> void:
	pass


func _move_free(delta: float) -> void:
	var vx := move_dir.x * move_speed
	if absf(move_dir.x) > 0.01:
		facing = 1 if move_dir.x > 0.0 else -1
	if absf(move_dir.y) > 0.01:
		lane_y = clampf(lane_y + move_dir.y * depth_speed * delta, lane_top, lane_bottom)
	position.x = clampf(position.x + vx * delta, bounds_x.x, bounds_x.y)
	position.y = lane_y

	var walking := absf(move_dir.x) > 0.01 or absf(move_dir.y) > 0.01
	if walking:
		state = State.WALK
	elif state == State.WALK:
		state = State.IDLE


func _move_air_control(delta: float) -> void:
	# Move with currently held controls without changing State.ATTACK or its
	# hit timing. With no input, the kick adds no automatic forward drift.
	if absf(move_dir.x) > 0.01:
		facing = 1 if move_dir.x > 0.0 else -1
	if absf(move_dir.y) > 0.01:
		lane_y = clampf(lane_y + move_dir.y * depth_speed * delta,
				lane_top, lane_bottom)
	position.x = clampf(position.x + move_dir.x * move_speed * delta,
				bounds_x.x, bounds_x.y)
	position.y = lane_y


func _move_knockback(delta: float) -> void:
	if knockdown_arc:
		# Keep horizontal motion alive for the whole flight. Applying the usual
		# ground knockback friction here made the punk stop in mid-air before it
		# reached the arc's landing point.
		if not knockdown_bouncing and (jump_height > 0.0 or jump_velocity > 0.0):
			position.x = clampf(position.x + knockback.x * delta, bounds_x.x, bounds_x.y)
		else:
			knockback = Vector2.ZERO
	else:
		position.x = clampf(position.x + knockback.x * delta, bounds_x.x, bounds_x.y)
		knockback = knockback.move_toward(Vector2.ZERO, 4500.0 * delta)
	position.y = lane_y


func start_attack(atk_name: String, atk: Dictionary, step: int = 0) -> void:
	if atk.is_empty():
		return
	state = State.ATTACK
	attack_name = atk_name
	attack = atk
	attack_time = 0.0
	combo_step = step
	combo_queued = false
	attack_hit_ids.clear()
	lunge_velocity = float(atk.get("lunge", 0.0)) * float(facing)


func _tick_attack(delta: float) -> void:
	attack_time += delta

	if bool(attack.get("air_control", false)) and jump_height > 0.0:
		_move_air_control(delta)
	elif absf(lunge_velocity) > 3.0:
		position.x = clampf(position.x + lunge_velocity * delta, bounds_x.x, bounds_x.y)
		lunge_velocity = move_toward(lunge_velocity, 0.0, 2100.0 * delta)
	position.y = lane_y

	var active_start := float(attack.get("active_start", 0.0))
	var active_end := float(attack.get("active_end", 0.0))
	if attack_time >= active_start and attack_time <= active_end:
		_collect_hits()

	var duration := float(attack.get("duration", 0.3))
	var whiff_duration := float(attack.get("whiff_duration", -1.0))
	if whiff_duration >= 0.0 and attack_hit_ids.is_empty():
		duration = minf(duration, whiff_duration)
	if attack_time >= duration:
		_finish_attack()


func _finish_attack() -> void:
	var next := String(attack.get("combo_next", ""))
	if combo_queued and next != "":
		var next_atk := _lookup_attack(next)
		if not next_atk.is_empty():
			start_attack(next, next_atk, combo_step + 1)
			return
	state = State.IDLE
	attack = {}
	attack_name = ""
	combo_step = 0
	combo_queued = false


func _lookup_attack(_atk_name: String) -> Dictionary:
	return {}


func _on_attack_landed(_target: Fighter) -> void:
	pass


func _collect_hits() -> void:
	var reach := float(attack.get("reach", 90.0))
	var lane_range := float(attack.get("lane_range", 54.0))
	var omni := bool(attack.get("omni", false))

	var a_min_x := 0.0
	var a_max_x := 0.0
	if omni:
		a_min_x = position.x - reach
		a_max_x = position.x + reach
	elif facing == 1:
		a_min_x = position.x + body_width * 0.5 - 12.0
		a_max_x = a_min_x + reach
	else:
		a_max_x = position.x - body_width * 0.5 + 12.0
		a_min_x = a_max_x - reach
	var a_min_y := lane_y - lane_range
	var a_max_y := lane_y + lane_range

	for target in get_tree().get_nodes_in_group("fighters"):
		if target == self or not (target is Fighter):
			continue
		var t := target as Fighter
		if t.dead or t.team == team:
			continue
		var combo_rehit := (
			bool(attack.get("combo_rehit", false))
			and t.combo_rehit_timer > 0.0
			and t.combo_rehit_attacker_id == get_instance_id()
		)
		if t.invuln_timer > 0.0 and not combo_rehit:
			continue
		if t.jump_height > 78.0:
			continue
		if attack_hit_ids.has(t):
			continue
		var t_half := t.body_width * 0.5
		var overlap := (
			a_min_x < t.position.x + t_half
			and a_max_x > t.position.x - t_half
			and a_min_y < t.lane_y + 42.0
			and a_max_y > t.lane_y - 42.0
		)
		if not overlap:
			continue
		attack_hit_ids[t] = true
		var kb_dir := signf(t.position.x - position.x)
		if kb_dir == 0.0:
			kb_dir = float(facing)
		var kb := Vector2(kb_dir * float(attack.get("knockback", 180.0)), 0.0)
		var hit_landed: bool = t.take_hit(
			int(attack.get("damage", 4)), kb, self, attack
		)
		if hit_landed:
			_on_attack_landed(t)


func take_hit(
		damage: int, kb: Vector2, attacker: Fighter,
		attack_info: Dictionary = {}) -> bool:
	var combo_rehit := (
		attacker != null
		and bool(attack_info.get("combo_rehit", false))
		and combo_rehit_timer > 0.0
		and combo_rehit_attacker_id == attacker.get_instance_id()
	)
	if dead or (invuln_timer > 0.0 and not combo_rehit):
		return false
	if state == State.ATTACK and bool(attack.get("armor", false)):
		return false

	health = maxi(health - damage, 0)
	health_changed.emit(health, max_health)
	knockback = kb
	hurt_timer = maxf(float(attack_info.get("hitstun", 0.30)), 0.0)
	hurt_elapsed = 0.0
	hurt_reaction_index = maxi(int(attack_info.get("reaction_frame", 0)), 0)
	knockdown_timer = 0.0
	knockdown_elapsed = 0.0
	var knockdown := bool(attack_info.get("knockdown", false))
	knockdown_arc = knockdown and bool(attack_info.get("knockdown_arc", false))
	knockdown_bounce_pending = knockdown
	knockdown_bouncing = false
	hard_stun = bool(attack_info.get("hard_stun", false)) and not knockdown
	if knockdown:
		knockdown_timer = maxf(float(attack_info.get("knockdown_duration", 1.0)), 0.1)
		hurt_timer = 0.0
		jump_height = 0.0
		jump_velocity = KNOCKDOWN_ARC_LAUNCH_VELOCITY if knockdown_arc else 0.0
		if knockdown_arc:
			var arc_direction := signf(knockback.x)
			if is_zero_approx(arc_direction):
				if attacker != null and attacker.position.x != position.x:
					arc_direction = signf(position.x - attacker.position.x)
				else:
					arc_direction = -float(facing)
			knockback = Vector2(arc_direction * KNOCKDOWN_ARC_HORIZONTAL_SPEED, 0.0)
		state = State.KNOCKDOWN
	else:
		state = State.HURT
	hit_shake_duration = 0.0
	if team == Team.ENEMY and not knockdown:
		hit_shake_duration = hurt_timer
	hit_shake_timer = hit_shake_duration
	invuln_timer = maxf(
		float(attack_info.get("invulnerability", 0.55)), maxf(hurt_timer, knockdown_timer)
	)
	move_dir = Vector2.ZERO
	attack = {}
	attack_name = ""
	combo_step = 0
	combo_queued = false
	lunge_velocity = 0.0

	if bool(attack_info.get("combo_chain", false)) and attacker != null:
		combo_rehit_attacker_id = attacker.get_instance_id()
		combo_rehit_timer = maxf(float(attack_info.get("combo_window", 0.65)), 0.0)
	else:
		combo_rehit_attacker_id = 0
		combo_rehit_timer = 0.0

	if attacker != null and attacker.position.x != position.x:
		facing = 1 if attacker.position.x > position.x else -1

	Hitstop.freeze(0.09 if damage >= 10 else 0.05)

	if health <= 0:
		_die()
	return true


func _die() -> void:
	var death_direction := signf(knockback.x)
	if is_zero_approx(death_direction):
		death_direction = -float(facing)
	state = State.DEAD
	dead = true
	corpse_timer = 0.0
	knockback = Vector2.ZERO
	move_dir = Vector2.ZERO
	hurt_timer = 0.0
	hurt_elapsed = 0.0
	hurt_reaction_index = 0
	hard_stun = false
	knockdown_timer = 0.0
	knockdown_elapsed = 0.0
	knockdown_arc = team == Team.ENEMY
	knockdown_bounce_pending = true
	knockdown_bouncing = false
	jump_height = 0.0
	jump_velocity = 0.0
	if team == Team.ENEMY:
		# Every enemy KO follows the same full airborne arc as a head-kick
		# knockdown, regardless of which move dealt the final hit.
		knockback = Vector2(death_direction * KNOCKDOWN_ARC_HORIZONTAL_SPEED, 0.0)
		jump_velocity = KNOCKDOWN_ARC_LAUNCH_VELOCITY
	combo_rehit_timer = 0.0
	combo_rehit_attacker_id = 0
	attack = {}
	attack_name = ""
	combo_step = 0
	combo_queued = false
	invuln_timer = 9999.0
	died.emit(self)


func revive(at_position: Vector2) -> void:
	dead = false
	health = max_health
	state = State.IDLE
	position = at_position
	reset_physics_interpolation()
	lane_y = position.y
	knockback = Vector2.ZERO
	hurt_timer = 0.0
	hurt_elapsed = 0.0
	hurt_reaction_index = 0
	hard_stun = false
	knockdown_timer = 0.0
	knockdown_elapsed = 0.0
	knockdown_arc = false
	knockdown_bounce_pending = false
	knockdown_bouncing = false
	hit_shake_timer = 0.0
	hit_shake_duration = 0.0
	combo_rehit_timer = 0.0
	combo_rehit_attacker_id = 0
	attack = {}
	attack_name = ""
	combo_step = 0
	combo_queued = false
	jump_height = 0.0
	jump_velocity = 0.0
	invuln_timer = 1.8
	spawn_timer = 0.35
	corpse_timer = 0.0
	if art != null:
		art.rotation = 0.0
		art.modulate = Color.WHITE
	health_changed.emit(health, max_health)


func _update_visual() -> void:
	if art == null:
		return
	# Keep world X continuous so camera follow and parallax move at a steady
	# rate; snapping it here quantized camera motion into alternating 5/6px
	# steps. Keep lane depth pixel-aligned as before.
	position.y = roundf(position.y)
	var shake_offset := Vector2.ZERO
	if team == Team.ENEMY and hit_shake_timer > 0.0:
		var shake_duration := maxf(hit_shake_duration, 0.001)
		var shake_elapsed := shake_duration - hit_shake_timer
		var shake_envelope := clampf(hit_shake_timer / shake_duration, 0.0, 1.0)
		shake_offset.x = (
			sin(shake_elapsed * TAU * ENEMY_HIT_SHAKE_HORIZONTAL_FREQUENCY)
			* ENEMY_HIT_SHAKE_AMPLITUDE * shake_envelope
		)
		shake_offset.y = (
			sin(shake_elapsed * TAU * ENEMY_HIT_SHAKE_VERTICAL_FREQUENCY + 1.1)
			* ENEMY_HIT_SHAKE_VERTICAL_AMPLITUDE * shake_envelope
		)
	art.position = Vector2(shake_offset.x, -roundf(jump_height) + shake_offset.y)
	art.facing = facing
	art.moving = state == State.WALK
	art.hurt = state == State.HURT or state == State.KNOCKDOWN
	art.hard_stun = state == State.HURT and hard_stun
	art.knocked_down = state == State.KNOCKDOWN
	art.knockdown_arc = knockdown_arc
	art.knockdown_bouncing = knockdown_bouncing
	art.hurt_elapsed = hurt_elapsed
	art.hurt_reaction_index = hurt_reaction_index
	art.knockdown_elapsed = knockdown_elapsed
	art.attacking = state == State.ATTACK
	art.attack_active = (
		state == State.ATTACK
		and attack_time >= float(attack.get("active_start", -1.0))
		and attack_time <= float(attack.get("active_end", -2.0))
	)
	art.attack_hit = not attack_hit_ids.is_empty()
	art.attack_progress = attack_time / maxf(float(attack.get("duration", 0.3)), 0.01)
	art.attack_name = attack_name
	art.anim_time = anim_time
	art.airborne = jump_height > 1.5
	art.jump_h = jump_height
	art.jump_v = jump_velocity
	# Estimate the eventual ballistic apex so sprite frames can progress across
	# the full ascent before the maximum height has actually been observed.
	art.jump_apex_height_estimate = (
		jump_height + pow(maxf(jump_velocity, 0.0), 2.0) / (2.0 * JUMP_GRAVITY)
	)
	# Physics-synced landing clock for the art's landing absorb
	# (render-side timers lagged a frame and could skip the landing pose).
	if art.airborne:
		_was_air = true
		art.land_t = -1.0
	elif _was_air:
		_was_air = false
		_land_anchor = anim_time
		art.land_t = 0.0
	elif art.land_t >= 0.0:
		art.land_t = anim_time - _land_anchor

	# Keep character size fixed across depth lanes: vertical movement affects
	# position and y-sorting only, not the art's zoom. The size multiplier is
	# uniform for all poses and does not change combat boxes.
	art.scale = (
		Vector2.ONE * art.size_mult * art.base_scale * CHARACTER_SIZE_MULTIPLIER
	)

	# Spawn fade is separate from hit feedback. Keep invulnerability invisible:
	# characters no longer blink or change alpha when hit.
	var alpha := 1.0
	if spawn_timer > 0.0:
		alpha = 1.0 - clampf(spawn_timer / 0.35, 0.0, 1.0)
	art.modulate = Color(1.0, 1.0, 1.0, alpha)

	if dead:
		if team == Team.ENEMY:
			# Enemy KOs settle into the same grounded pose as knockdowns. Keep
			# the art upright in world space so the prone sprite stays on ground.
			art.knocked_down = true
			art.rotation = 0.0
			art.modulate = Color(1.0, 1.0, 1.0, 1.0 - clampf((corpse_timer - 0.8) * 1.6, 0.0, 1.0))
		else:
			art.rotation = deg_to_rad(85.0) * minf(corpse_timer * 5.0, 1.0)
