class_name Enemy
extends Fighter
## Basic beat 'em up enemy with approach / space-out / attack AI.
## Two kinds: "thug" (fast, weak) and "bruiser" (slow, heavy hits).
## Distances are in 1080p units. Regular thugs have 40 HP and bruisers 48 HP,
## so either can survive the player's 28-damage ground combo plus one 8-damage flying kick.

const ATTACKS: Dictionary = {
	"thug_jab": {
		"duration": 0.44, "active_start": 0.15, "active_end": 0.26,
		"damage": 2, "knockback": 240.0, "reach": 96.0, "lane_range": 60.0,
		"lunge": 72.0, "combo_next": "",
	},
	"thug_strong_punch": {
		# Longer wind-up/recovery for the 12-frame punch; impact window is centered
		# on the held peak pose. Damage and knockback stay unchanged.
		"duration": 0.90, "active_start": 0.40, "active_end": 0.50,
		"damage": 4, "knockback": 420.0, "reach": 112.0, "lane_range": 60.0,
		"lunge": 72.0, "hitstun": 0.42, "combo_next": "",
	},
	"bruiser_smash": {
		"duration": 0.62, "active_start": 0.24, "active_end": 0.38,
		"damage": 4, "knockback": 600.0, "reach": 114.0, "lane_range": 72.0,
		"lunge": 36.0, "combo_next": "",
	},
}

@export var kind: String = "thug"

var attack_cooldown := 0.0
var landed_jabs := 0
var aggro_range := 1380.0
var preferred_range := 108.0


func configure(new_kind: String) -> void:
	kind = new_kind
	if kind == "bruiser":
		max_health = 48
		move_speed = 228.0
		depth_speed = 252.0
		body_width = 102.0
	else:
		max_health = 40
		move_speed = 354.0
		depth_speed = 300.0
		body_width = 78.0


func _ready() -> void:
	team = Team.ENEMY
	configure(kind)
	super._ready()
	attack_cooldown = randf_range(1.0, 1.6)
	landed_jabs = 0
	if art != null:
		# The uploaded punk replaces the common thug's look; this changes no stats.
		art.kind = "bruiser" if kind == "bruiser" else "punk"
		# Visual-only sizing keeps both enemy archetypes close to Joe's
		# standing height; combat stats, hitboxes, and timing remain unchanged.
		art.size_mult = 1.50 if kind == "bruiser" else 1.0


func _on_attack_landed(_target: Fighter) -> void:
	if kind == "thug" and attack_name == "thug_jab":
		landed_jabs += 1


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
		var atk_name := "bruiser_smash"
		if kind != "bruiser":
			atk_name = "thug_strong_punch" if landed_jabs >= 2 else "thug_jab"
			if atk_name == "thug_strong_punch":
				# Spend the two confirmed jabs when the stronger follow-up is thrown.
				landed_jabs = 0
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
