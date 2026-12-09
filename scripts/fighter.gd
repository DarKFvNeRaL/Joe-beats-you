class_name Fighter
extends CharacterBody2D
## Base class for player and enemies.
##
## 2.5D model: `position.y` is the *depth lane* (far = small y, near = big y)
## and drives y-sorting + depth scaling. Jumping is a purely visual offset
## (`jump_height`) so it never fights with the depth axis.
##
## The game runs natively at 1920×1080; all spatial values are in 1080p
## units (the old 640×360 design values ×3). Timings and damage are
## resolution-independent and unchanged.

signal died(fighter: Fighter)
signal health_changed(current: int, maximum: int)

enum Team { PLAYER, ENEMY }
enum State { IDLE, WALK, ATTACK, HURT, DEAD }

## Character art is drawn in 640×360 design units and scaled up by this.
const DESIGN_SCALE := 3.0
const JUMP_GRAVITY := 2646.0  # 10% lower; jump apex is preserved via launch speed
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
var invuln_timer := 0.0
var anim_time := 0.0
var flash_timer := 0.0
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
		if team == Team.ENEMY and corpse_timer > 1.5:
			queue_free()
		else:
			_update_visual()
		return

	_tick_timers(delta)
	_tick_jump(delta)
	_update_control(delta)

	match state:
		State.HURT:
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
	if flash_timer > 0.0:
		flash_timer -= delta
	if spawn_timer > 0.0:
		spawn_timer -= delta
	if state == State.HURT:
		hurt_timer -= delta
		if hurt_timer <= 0.0:
			state = State.IDLE


func _tick_jump(delta: float) -> void:
	if jump_height > 0.0 or jump_velocity > 0.0:
		jump_velocity -= JUMP_GRAVITY * delta
		jump_height += jump_velocity * delta
		if jump_height <= 0.0:
			jump_height = 0.0
			jump_velocity = 0.0
			_on_land()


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
	position.x = clampf(position.x + knockback.x * delta, bounds_x.x, bounds_x.y)
	position.y = lane_y
	knockback = knockback.move_toward(Vector2.ZERO, 4500.0 * delta)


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
		if t.dead or t.team == team or t.invuln_timer > 0.0:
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
		t.take_hit(int(attack.get("damage", 4)), kb, self)
		# Screen shake on hit removed by request (camera trauma stays 0).


func take_hit(damage: int, kb: Vector2, attacker: Fighter) -> void:
	if dead or invuln_timer > 0.0:
		return
	if state == State.ATTACK and bool(attack.get("armor", false)):
		return

	health = maxi(health - damage, 0)
	health_changed.emit(health, max_health)
	knockback = kb
	hurt_timer = 0.30
	invuln_timer = 0.55
	state = State.HURT
	attack = {}
	attack_name = ""
	combo_step = 0
	combo_queued = false
	flash_timer = 0.12

	if attacker != null and attacker.position.x != position.x:
		facing = 1 if attacker.position.x > position.x else -1

	Hitstop.freeze(0.09 if damage >= 10 else 0.05)

	if health <= 0:
		_die()


func _die() -> void:
	state = State.DEAD
	dead = true
	corpse_timer = 0.0
	knockback = Vector2.ZERO
	move_dir = Vector2.ZERO
	invuln_timer = 9999.0
	died.emit(self)


func revive(at_position: Vector2) -> void:
	dead = false
	health = max_health
	state = State.IDLE
	position = at_position
	lane_y = position.y
	knockback = Vector2.ZERO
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
	# Pixel-snap (anti-shimmer): with linear texture filtering, sub-pixel
	# positions resample the sprite differently every frame while moving.
	position.x = roundf(position.x)
	position.y = roundf(position.y)
	art.position.y = -roundf(jump_height)
	art.facing = facing
	art.moving = state == State.WALK
	art.hurt = state == State.HURT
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
	art.flash = flash_timer > 0.0
	art.airborne = jump_height > 1.5
	art.jump_h = jump_height
	art.jump_v = jump_velocity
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

	var depth_n := clampf((lane_y - lane_top) / maxf(lane_bottom - lane_top, 1.0), 0.0, 1.0)
	var depth_scale := lerpf(0.90, 1.15, depth_n)
	# art.base_scale: 3.0 for procedural design-unit art, 1.0 for pre-scaled sprites
	art.scale = Vector2(depth_scale, depth_scale) * art.size_mult * art.base_scale

	var alpha := 1.0
	if spawn_timer > 0.0:
		alpha = 1.0 - clampf(spawn_timer / 0.35, 0.0, 1.0)
	elif invuln_timer > 0.0 and not dead:
		alpha = 0.5 if fmod(invuln_timer, 0.16) < 0.08 else 1.0
	art.modulate = Color(1.0, 1.0, 1.0, alpha)

	if dead:
		art.rotation = deg_to_rad(85.0) * minf(corpse_timer * 5.0, 1.0)
		if team == Team.ENEMY:
			art.modulate = Color(1.0, 1.0, 1.0, 1.0 - clampf((corpse_timer - 0.8) * 1.6, 0.0, 1.0))
