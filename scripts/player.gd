extends Fighter
## The player: 3-hit punch combo, air kick, and a health-costing special.
## Distances/knockback are in 1080p units; timings and damage unchanged.

const COMBO: Dictionary = {
	"jab": {
		"duration": 0.3467, "active_start": 0.08, "active_end": 0.20,
		"damage": 5, "knockback": 210.0, "reach": 102.0, "lane_range": 60.0,
		"lunge": 0.0, "combo_next": "hook", "armor": true,
	},
	"hook": {
		"duration": 0.28, "active_start": 0.07, "active_end": 0.17,
		"damage": 6, "knockback": 270.0, "reach": 108.0, "lane_range": 60.0,
		"lunge": 78.0, "combo_next": "upper",
	},
	"upper": {
		"duration": 0.44, "active_start": 0.10, "active_end": 0.22,
		"damage": 11, "knockback": 690.0, "reach": 120.0, "lane_range": 72.0,
		"lunge": 120.0, "combo_next": "",
	},
	"kick": {
		"duration": 0.34, "active_start": 0.07, "active_end": 0.18,
		"damage": 8, "knockback": 360.0, "reach": 120.0, "lane_range": 66.0,
		"lunge": 90.0, "combo_next": "",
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
	move_speed = 444.0
	depth_speed = 336.0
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

	# Uninterruptible jab + full freeze (user): while attacking, every
	# input is ignored — no mash-restart (the 0.3467s animation always
	# plays out frame 0 to end), no walk/jump/special (the fighter only
	# runs _tick_attack during State.ATTACK, so position and lane are
	# frozen), and the jab carries armor so incoming hits can't break it
	# either (take_hit returns early on armored attacks).
	if state == State.ATTACK:
		return

	if state != State.IDLE and state != State.WALK:
		return

	move_dir = Vector2(
		Input.get_axis("move_left", "move_right"),
		Input.get_axis("move_up", "move_down")
	)
	if move_dir.length_squared() > 1.0:
		move_dir = move_dir.normalized()
	if land_lock > 0.0:
		move_dir = Vector2.ZERO   # frozen: no walk/lane movement

	# Jump is locomotion -> locked during the freeze; jab is not ->
	# still allowed (it cancels the landing absorb cleanly).
	if Input.is_action_just_pressed("jump") and land_lock <= 0.0 \
			and jump_height <= 0.0 and jump_velocity <= 0.0:
		jump_velocity = 990.0
	elif Input.is_action_just_pressed("attack"):
		if jump_height > 0.0:
			start_attack("kick", COMBO["kick"])
		else:
			start_attack("jab", COMBO["jab"])
	elif Input.is_action_just_pressed("special") and health > 6:
		health = maxi(health - 5, 1)
		health_changed.emit(health, max_health)
		start_attack("special", COMBO["special"])


func _lookup_attack(atk_name: String) -> Dictionary:
	return COMBO.get(atk_name, {})


func _on_land() -> void:
	land_lock = 0.15   # plant: walk + jump locked for 0.15s (jab allowed)
	if state == State.ATTACK and attack_name == "kick":
		_finish_attack()
