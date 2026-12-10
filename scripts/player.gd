extends Fighter
## The player: a queued four-hit ground combo, air kick, and health-costing special.
## Spatial values are in 1080p units; move timing and damage are configured below.

const SOFT_HITSTUN := 0.52
const STRONG_HITSTUN := 0.70
const HEAD_KICK_KNOCKDOWN := 1.05
const AIR_KICK_KNOCKDOWN := 1.05
const KNOCKDOWN_ARC_KNOCKBACK := Fighter.KNOCKDOWN_ARC_HORIZONTAL_SPEED
const STRONG_PUNCH_BASE_DURATION := 0.46  # +15%; at 80% rate the move lasts 0.575s
const STRONG_PUNCH_ANIMATION_RATE := 0.8  # 20% slower; 80% rate takes 1.25x as long

const COMBO: Dictionary = {
	"jab": {
		"duration": 0.3467, "active_start": 0.11, "active_end": 0.23,
		"damage": 5, "knockback": 0.0, "reach": 102.0, "lane_range": 60.0,
		"lunge": 0.0, "combo_next": "jab_2", "armor": true,
		"whiff_duration": 0.3467, "hitstun": SOFT_HITSTUN, "combo_chain": true,
		"reaction_frame": 0,
	},
	"jab_2": {
		"duration": 0.3467, "active_start": 0.11, "active_end": 0.23,
		"damage": 5, "knockback": 0.0, "reach": 102.0, "lane_range": 60.0,
		"lunge": 0.0, "combo_next": "strong_punch", "armor": true,
		"whiff_duration": 0.3467, "hitstun": SOFT_HITSTUN,
		"combo_chain": true, "combo_rehit": true, "reaction_frame": 1,
	},
	"strong_punch": {
		"duration": STRONG_PUNCH_BASE_DURATION / STRONG_PUNCH_ANIMATION_RATE,
		"active_start": 0.10, "active_end": 0.24,
		"damage": 8, "knockback": 700.0, "reach": 116.0, "lane_range": 60.0,
		"lunge": 0.0, "combo_next": "head_kick",
		"hitstun": STRONG_HITSTUN, "hard_stun": true,
		"combo_chain": true, "combo_rehit": true,
	},
	"head_kick": {
		"duration": 0.52, "active_start": 0.16, "active_end": 0.31,
		"damage": 10, "knockback": KNOCKDOWN_ARC_KNOCKBACK, "reach": 132.0, "lane_range": 72.0,
		"lunge": 0.0, "combo_next": "", "knockdown": true,
		"knockdown_duration": HEAD_KICK_KNOCKDOWN, "combo_rehit": true,
		"knockdown_arc": true,
	},
	"kick": {
		"duration": 0.34, "active_start": 0.07, "active_end": 0.18,
		"damage": 8, "knockback": KNOCKDOWN_ARC_KNOCKBACK, "reach": 120.0, "lane_range": 66.0,
		"lunge": 0.0, "air_control": true, "combo_next": "",
		"knockdown": true, "knockdown_duration": AIR_KICK_KNOCKDOWN,
		"knockdown_arc": true,
	},
	"special": {
		"duration": 0.55, "active_start": 0.12, "active_end": 0.44,
		"damage": 10, "knockback": 720.0, "reach": 144.0, "lane_range": 108.0,
		"omni": true, "armor": true, "lunge": 0.0, "combo_next": "",
	},
}


var land_lock := 0.0   # 0.15s movement freeze after touchdown (user spec)


func _ready() -> void:
	team = Team.PLAYER
	max_health = 46
	move_speed = 319.68  # 28% below the original 444.0
	depth_speed = 241.92  # 28% below the original 336.0
	super._ready()
	add_to_group("player")
	if art != null:
		art.kind = "player"


func _update_control(delta: float) -> void:
	super._update_control(delta)
	if dead:
		return

	# Landing freeze (user): 0.15s of planted recovery after touchdown.
	# Ticks every frame — even during a jab or hurtstun — so the window
	# is always exactly ~0.15s from _on_land.
	if land_lock > 0.0:
		land_lock = maxf(land_lock - delta, 0.0)

	# Queue one follow-up press while a combo move is in progress. The base
	# fighter starts the next configured move when this attack recovers.
	# Air kicks and specials have no combo_next, so their controls stay as-is.
	if state == State.ATTACK:
		if Input.is_action_just_pressed("attack") \
				and String(attack.get("combo_next", "")) != "":
			combo_queued = true
		if attack_name == "kick" and jump_height > 0.0:
			move_dir = _read_move_input()
		return

	if state != State.IDLE and state != State.WALK:
		return

	move_dir = _read_move_input()
	if land_lock > 0.0:
		move_dir = Vector2.ZERO   # frozen: no walk/lane movement

	# Jump is locomotion -> locked during the freeze; jab is not ->
	# still allowed (it cancels the landing absorb cleanly).
	if Input.is_action_just_pressed("jump") and land_lock <= 0.0 \
			and jump_height <= 0.0 and jump_velocity <= 0.0:
		jump_velocity = 999.97  # +10% apex: ~172 -> ~189 px
	elif Input.is_action_just_pressed("attack"):
		if jump_height > 0.0:
			start_attack("kick", COMBO["kick"])
		else:
			start_attack("jab", COMBO["jab"])
	elif Input.is_action_just_pressed("special") and health > 6:
		health = maxi(health - 5, 1)
		health_changed.emit(health, max_health)
		start_attack("special", COMBO["special"])


func _read_move_input() -> Vector2:
	var direction := Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_up", "move_down")
	)
	if direction.length_squared() > 1.0:
		direction = direction.normalized()
	return direction


func _lookup_attack(atk_name: String) -> Dictionary:
	return COMBO.get(atk_name, {})


func _on_land() -> void:
	land_lock = 0.15   # plant: walk + jump locked for 0.15s (jab allowed)
	if state == State.ATTACK and attack_name == "kick":
		_finish_attack()
