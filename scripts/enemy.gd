class_name Enemy
extends Fighter
## Basic beat 'em up enemy with approach / space-out / attack AI.
## Two kinds: "thug" (fast, weak) and "bruiser" (slow, heavy hits).
## Distances are in 1080p units. Difficulty passes 2026-12-05: enemy
## damage halved vs original (4/9 -> 2/4), cooldowns up ~80%, enemy HP
## down ~30% (thug 22->16, bruiser 45->32) — user asked for "even easier".

const ATTACKS: Dictionary = {
	"thug_punch": {
		"duration": 0.44, "active_start": 0.15, "active_end": 0.26,
		"damage": 2, "knockback": 240.0, "reach": 96.0, "lane_range": 60.0,
		"lunge": 72.0, "combo_next": "",
	},
	"bruiser_smash": {
		"duration": 0.62, "active_start": 0.24, "active_end": 0.38,
		"damage": 4, "knockback": 600.0, "reach": 114.0, "lane_range": 72.0,
		"lunge": 36.0, "combo_next": "",
	},
}

@export var kind: String = "thug"

var attack_cooldown := 0.0
var aggro_range := 1380.0
var preferred_range := 108.0


func configure(new_kind: String) -> void:
	kind = new_kind
	if kind == "bruiser":
		max_health = 32
		move_speed = 228.0
		depth_speed = 252.0
		body_width = 102.0
	else:
		max_health = 16
		move_speed = 354.0
		depth_speed = 300.0
		body_width = 78.0


func _ready() -> void:
	team = Team.ENEMY
	configure(kind)
	super._ready()
	attack_cooldown = randf_range(1.0, 1.6)
	if art != null:
		art.kind = kind
		art.size_mult = 1.28 if kind == "bruiser" else 1.0


func _update_control(delta: float) -> void:
	super._update_control(delta)
	attack_cooldown -= delta
	if dead:
		return
	if state != State.IDLE and state != State.WALK:
		return

	var player := _find_player()
	if player == null or player.dead:
		move_dir = Vector2.ZERO
		return

	var dx: float = player.position.x - position.x
	var dl: float = player.lane_y - lane_y
	var adx := absf(dx)
	var adl := absf(dl)

	if adx > aggro_range:
		move_dir = Vector2.ZERO
		return

	# Light separation so enemies don't stack on one spot.
	var sep := 0.0
	for other in get_tree().get_nodes_in_group("fighters"):
		if other == self or other == player or not (other is Fighter):
			continue
		var o := other as Fighter
		if o.dead:
			continue
		var odx: float = position.x - o.position.x
		if absf(odx) < 96.0 and absf(lane_y - o.lane_y) < 48.0:
			sep += 0.6 if odx >= 0.0 else -0.6

	# Attack when in range, aligned on the lane, and off cooldown.
	if adx <= preferred_range and adl <= 48.0 and attack_cooldown <= 0.0 and player.invuln_timer <= 0.05:
		move_dir = Vector2.ZERO
		var atk_name := "bruiser_smash" if kind == "bruiser" else "thug_punch"
		start_attack(atk_name, ATTACKS[atk_name], 0)
		attack_cooldown = randf_range(2.5, 3.5) if kind == "bruiser" else randf_range(1.8, 2.8)
		return

	# Otherwise close the gap, or back off while recovering.
	var mx := 0.0
	if adx > preferred_range:
		mx = 1.0 if dx > 0.0 else -1.0
	elif adx < preferred_range * 0.5 and attack_cooldown > 0.4:
		mx = -1.0 if dx > 0.0 else 1.0
	var my := 0.0
	if adl > 24.0:
		my = 1.0 if dl > 0.0 else -1.0
	move_dir = Vector2(mx + sep, my).limit_length(1.0)

	if adx > 6.0:
		facing = 1 if dx > 0.0 else -1


func _find_player() -> Fighter:
	var p := get_tree().get_first_node_in_group("player")
	return p as Fighter
