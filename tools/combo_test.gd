extends Node
## Headless regression test for the player four-hit combo and hit reactions.

const PLAYER_SCRIPT := preload("res://scripts/player.gd")
const ENEMY_SCRIPT := preload("res://scripts/enemy.gd")
const HIT_DELTA := 0.18


func _ready() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	var player := PLAYER_SCRIPT.new() as Fighter
	var enemy := ENEMY_SCRIPT.new() as Fighter
	player.position = Vector2(1000.0, 825.0)
	enemy.position = Vector2(1060.0, 825.0)
	add_child(player)
	add_child(enemy)
	await get_tree().process_frame

	player.facing = 1
	player.position = Vector2(1000.0, 825.0)
	player.lane_y = 825.0
	enemy.position = Vector2(1060.0, 825.0)
	enemy.lane_y = 825.0
	enemy.max_health = 40
	enemy.health = 40
	enemy.invuln_timer = 0.0
	player.spawn_timer = 0.0
	enemy.spawn_timer = 0.0

	if not _check(InputMap.has_action("attack"), "attack action was not registered"):
		return
	if not _check_jab_animation_timing(player):
		return
	if not _check_strong_punch_animation(player):
		return
	if not _check_head_kick_animation(player):
		return
	if not _check_air_kick_animation(player):
		return
	if not _check_air_kick_input_flow(player):
		return
	enemy.position = Vector2(1060.0, 825.0)
	enemy.lane_y = 825.0
	var enemy_x_before_jabs := enemy.position.x

	player.start_attack("jab", player._lookup_attack("jab"))
	if not _queue_followup(player):
		return
	player._tick_attack(HIT_DELTA)
	if not _check(enemy.health == 35, "first jab did not hit for 5 damage"):
		return
	if not _check(is_zero_approx(enemy.knockback.x),
			"first jab should apply no pushback"):
		return
	enemy._move_knockback(1.0 / 60.0)
	if not _check(is_equal_approx(enemy.position.x, enemy_x_before_jabs),
			"first jab moved the enemy's world position"):
		return
	if not _check(enemy.state == Fighter.State.HURT and is_equal_approx(enemy.hurt_timer, 0.52),
			"first jab did not apply 0.52s soft hitstun"):
		return
	if not _check(enemy.hurt_reaction_index == 0,
			"first jab did not select source stun frame 2"):
		return
	enemy._update_visual()
	if not _check(is_equal_approx(enemy.hit_shake_timer, 0.52)
			and enemy.art.position.length_squared() > 0.0001,
			"first jab shake should last for its 0.52s soft stun"):
		return
	var punk_sprite := enemy.art.get("_sprite") as Sprite2D
	var light_stun_frames: Array = enemy.art.get("_enemy_punk_light_stun_frames")
	if not _check(light_stun_frames[0].get_image().get_data()
			!= light_stun_frames[1].get_image().get_data(),
			"jab 1/frame 2 and jab 2/frame 1 should use distinct replacement poses"):
		return
	enemy.art.call("_update_punk_sprite", 0.0)
	if not _check(punk_sprite.texture == light_stun_frames[0],
			"first jab should display source stun frame 2"):
		return
	_advance_to_attack_end(player)
	if not _check(player.attack_name == "jab_2" and player.combo_step == 1,
			"second jab did not follow the first"):
		return

	player.combo_queued = true
	player._tick_attack(HIT_DELTA)
	if not _check(enemy.health == 30, "second jab did not re-hit through combo i-frames"):
		return
	if not _check(is_zero_approx(enemy.knockback.x),
			"second jab should apply no pushback"):
		return
	enemy._move_knockback(1.0 / 60.0)
	if not _check(is_equal_approx(enemy.position.x, enemy_x_before_jabs),
			"second jab moved the enemy's world position"):
		return
	if not _check(enemy.state == Fighter.State.HURT and is_equal_approx(enemy.hurt_timer, 0.52),
			"second jab did not apply 0.52s soft hitstun"):
		return
	if not _check(enemy.hurt_reaction_index == 1,
			"second jab did not select source stun frame 1"):
		return
	enemy._update_visual()
	if not _check(is_equal_approx(enemy.hit_shake_timer, 0.52)
			and enemy.art.position.length_squared() > 0.0001,
			"second jab shake should last for its 0.52s soft stun"):
		return
	enemy.art.call("_update_punk_sprite", 0.0)
	if not _check(punk_sprite.texture == light_stun_frames[1],
			"second jab should display source stun frame 1"):
		return
	_advance_to_attack_end(player)
	if not _check(player.attack_name == "strong_punch" and player.combo_step == 2,
			"strong punch did not follow the second jab"):
		return

	player.combo_queued = true
	player._tick_attack(HIT_DELTA)
	if not _check(enemy.health == 22, "strong punch did not hit for 8 damage"):
		return
	if not _check(is_equal_approx(absf(enemy.knockback.x), 700.0),
			"third combo hit should push substantially farther than either jab"):
		return
	if not _check(is_equal_approx(enemy.hit_shake_timer, 0.70),
			"strong-punch shake should last through its 0.70s hard stun"):
		return
	if not _check(enemy.state == Fighter.State.HURT and is_equal_approx(enemy.hurt_timer, 0.70),
			"strong punch did not apply 0.70s hitstun"):
		return
	enemy._update_visual()
	enemy.art.call("_update_punk_sprite", 0.0)
	var hard_stun_frames: Array = enemy.art.get("_enemy_punk_hard_stun_frames")
	var knockdown_frames: Array = enemy.art.get("_enemy_punk_knockdown_frames")
	if not _check(enemy.hard_stun and punk_sprite.texture == hard_stun_frames[0]
			and hard_stun_frames[0].get_image().get_data()
			!= knockdown_frames[0].get_image().get_data(),
			"strong punch should use source frame 3, distinct from knockdown frame 4"):
		return
	_advance_to_attack_end(player)
	if not _check(player.attack_name == "head_kick" and player.combo_step == 3,
			"head kick did not follow the strong punch"):
		return

	player._tick_attack(HIT_DELTA)
	if not _check(enemy.health == 12, "head kick did not hit for 10 damage"):
		return
	if not _check(enemy.state == Fighter.State.KNOCKDOWN
			and is_equal_approx(enemy.knockdown_timer, 1.05),
			"head kick did not apply a 1.05s knockdown"):
		return
	if not _check(is_zero_approx(enemy.hit_shake_timer),
			"head-kick knockdown should not shake the enemy"):
		return
	if not _check(enemy.knockdown_arc and enemy.jump_velocity > 950.0,
			"head kick should start the 180px upward knockdown arc"):
		return
	enemy._update_visual()
	var headkick_sprite := enemy.art.get("_sprite") as Sprite2D
	var headkick_frames: Array = enemy.art.get("_enemy_punk_knockdown_frames")
	enemy.art.call("_update_punk_sprite", 0.0)
	if not _check(headkick_sprite.texture == headkick_frames[0],
			"head kick should start with airborne frame 4"):
		return
	var headkick_arc_start_x := enemy.position.x
	for ascent_tick in range(23):
		enemy._tick_timers(1.0 / 60.0)
		enemy._tick_jump(1.0 / 60.0)
		enemy._move_knockback(1.0 / 60.0)
		enemy._update_visual()
		enemy.art.call("_update_punk_sprite", 0.0)
	if not _check(enemy.jump_height > 175.0 and enemy.jump_height < 181.0
			and enemy.art.position.y < -175.0
			and absf(enemy.position.x - headkick_arc_start_x) > 180.0
			and headkick_sprite.texture == headkick_frames[0],
			"head kick should keep moving through the 400x180 airborne arc"):
		return
	var headkick_bounce_starts := 0
	var headkick_was_bouncing := enemy.knockdown_bouncing
	var headkick_bounce_peak := 0.0
	var headkick_bounce_uses_grounded_frame := false
	for descent_tick in range(60):
		if enemy.jump_height <= 0.0 and enemy.jump_velocity <= 0.0:
			break
		enemy._tick_timers(1.0 / 60.0)
		enemy._tick_jump(1.0 / 60.0)
		enemy._move_knockback(1.0 / 60.0)
		if enemy.knockdown_bouncing and not headkick_was_bouncing:
			headkick_bounce_starts += 1
		headkick_was_bouncing = enemy.knockdown_bouncing
		if enemy.knockdown_bouncing:
			headkick_bounce_peak = maxf(headkick_bounce_peak, enemy.jump_height)
		enemy._update_visual()
		enemy.art.call("_update_punk_sprite", 0.0)
		if enemy.knockdown_bouncing:
			headkick_bounce_uses_grounded_frame = headkick_sprite.texture == headkick_frames[1]
	var headkick_arc_distance := absf(enemy.position.x - headkick_arc_start_x)
	if not _check(is_zero_approx(enemy.jump_height)
			and is_zero_approx(enemy.jump_velocity)
			and headkick_bounce_starts == 1 and absf(headkick_bounce_peak - 10.0) < 0.5
			and headkick_bounce_uses_grounded_frame
			and not enemy.knockdown_bounce_pending and not enemy.knockdown_bouncing
			and headkick_sprite.texture == headkick_frames[1]
			and absf(headkick_arc_distance - 400.0) < 2.0,
			"nonfatal head-kick knockdown should rebound once by 10px and settle on frame 5"):
		return
	if not _check(is_equal_approx(enemy.knockdown_timer, 1.5),
			"enemy should begin a full 1.5s grounded hold after its rebound completes"):
		return
	if not _check(is_zero_approx(enemy.combo_rehit_timer),
			"finisher left a combo re-hit lock on the downed target"):
		return
	_advance_to_attack_end(player)
	if not _check(player.state == Fighter.State.IDLE and player.attack_name.is_empty(),
			"finisher did not return the player to idle"):
		return
	enemy._update_visual()
	if not _check(bool(enemy.art.get("knocked_down")), "knockdown pose was not sent to fighter art"):
		return
	enemy._tick_timers(1.49)
	enemy._update_visual()
	if not _check(enemy.state == Fighter.State.KNOCKDOWN
			and bool(enemy.art.get("knocked_down")),
			"enemy should stay down for the full 1.5s after rebound"):
		return
	enemy._tick_timers(0.02)
	enemy._update_visual()
	if not _check(enemy.state == Fighter.State.IDLE
			and not bool(enemy.art.get("knocked_down")), "enemy did not recover after the ground hold"):
		return
	# Reposition after verifying the long arc so the independent air-kick
	# hitbox check starts in range.
	enemy.position = Vector2(1060.0, 825.0)
	enemy.lane_y = 825.0
	enemy.knockback = Vector2.ZERO

	# A full ground combo plus the flying kick deals 36 damage; a regular thug
	# must remain alive with a little health left, and the kick must knock down.
	var head_kick: Dictionary = player._lookup_attack("head_kick")
	var flying_kick: Dictionary = player._lookup_attack("kick")
	var headkick_arc_launch := float(head_kick.get("knockback", 0.0))
	var flying_kick_arc_launch := float(flying_kick.get("knockback", 0.0))
	if not _check(bool(head_kick.get("knockdown", false))
			and bool(head_kick.get("knockdown_arc", false))
			and bool(flying_kick.get("knockdown", false))
			and bool(flying_kick.get("knockdown_arc", false))
			and is_equal_approx(headkick_arc_launch, 545.5)
			and is_equal_approx(flying_kick_arc_launch, headkick_arc_launch),
			"head and flying kicks should share the same 400x180 knockdown arc"):
		return
	player.jump_height = 100.0
	player.start_attack("kick", flying_kick)
	player._tick_attack(0.18)
	Engine.time_scale = 1.0
	if not _check(enemy.health == 4 and not enemy.dead,
			"40 HP thug should survive the 36-damage combo plus flying kick"):
		return
	if not _check(enemy.state == Fighter.State.KNOCKDOWN
			and is_equal_approx(enemy.knockdown_timer, 1.05)
			and enemy.knockdown_arc
			and enemy.knockdown_bounce_pending and not enemy.knockdown_bouncing,
			"surviving flying kick should schedule the same rebound as a KO"):
		return
	var flying_arc_start_x := enemy.position.x
	var kick_arc_delta := 1.0 / 60.0
	enemy._tick_jump(kick_arc_delta)
	enemy._move_knockback(kick_arc_delta)
	enemy._update_visual()
	if not _check(absf(enemy.position.x - flying_arc_start_x) > 5.0,
			"flying-kick arc should move horizontally from its first airborne frame"):
		return
	if not _check(is_equal_approx(enemy.art.modulate.a, 1.0),
			"hit invulnerability should not make the enemy blink"):
		return
	var down_frames: Array = enemy.art.get("_enemy_punk_knockdown_frames")
	var down_sprite := enemy.art.get("_sprite") as Sprite2D
	enemy.art.call("_update_punk_sprite", 0.0)
	if not _check(down_sprite.texture == down_frames[0],
			"flying kick should show airborne frame 4 through its arc"):
		return
	var flying_bounce_starts := 0
	var flying_was_bouncing := enemy.knockdown_bouncing
	var flying_bounce_peak := 0.0
	var flying_bounce_uses_grounded_frame := false
	for kick_tick_index in range(60):
		if enemy.jump_height <= 0.0 and enemy.jump_velocity <= 0.0:
			break
		enemy._tick_jump(kick_arc_delta)
		enemy._move_knockback(kick_arc_delta)
		if enemy.knockdown_bouncing and not flying_was_bouncing:
			flying_bounce_starts += 1
		flying_was_bouncing = enemy.knockdown_bouncing
		if enemy.knockdown_bouncing:
			flying_bounce_peak = maxf(flying_bounce_peak, enemy.jump_height)
		enemy._update_visual()
		enemy.art.call("_update_punk_sprite", 0.0)
		if enemy.knockdown_bouncing:
			flying_bounce_uses_grounded_frame = down_sprite.texture == down_frames[1]
	var flying_arc_distance := absf(enemy.position.x - flying_arc_start_x)
	if not _check(is_zero_approx(enemy.jump_height)
			and is_zero_approx(enemy.jump_velocity)
			and flying_bounce_starts == 1 and absf(flying_bounce_peak - 10.0) < 0.5
			and flying_bounce_uses_grounded_frame
			and not enemy.knockdown_bouncing and not enemy.knockdown_bounce_pending
			and down_sprite.texture == down_frames[1]
			and absf(flying_arc_distance - headkick_arc_distance) < 2.0
			and absf(flying_arc_distance - 400.0) < 2.0,
			"surviving flying-kick knockdown should share the arc and rebound once by 10px"):
		return

	var player_down_info := {
		"knockdown": true, "knockdown_arc": true, "knockdown_duration": 1.05,
	}
	player.position = Vector2(1800.0, 825.0)
	player.lane_y = 825.0
	player.invuln_timer = 0.0
	if not _check(player.take_hit(0, Vector2(-545.5, 0.0), enemy, player_down_info),
			"player knockdown test hit should be accepted"):
		return
	Engine.time_scale = 1.0
	if not _check(player.team == Fighter.Team.PLAYER
			and player.state == Fighter.State.KNOCKDOWN
			and player.knockdown_bounce_pending,
			"player knockdowns should schedule the same rebound as enemy knockdowns"):
		return
	var player_arc_start_x := player.position.x
	var player_bounce_starts := 0
	var player_was_bouncing := player.knockdown_bouncing
	var player_bounce_peak := 0.0
	var player_bounce_art_peak := 0.0
	for player_arc_tick in range(60):
		if player.jump_height <= 0.0 and player.jump_velocity <= 0.0:
			break
		player._tick_jump(1.0 / 60.0)
		player._move_knockback(1.0 / 60.0)
		if player.knockdown_bouncing and not player_was_bouncing:
			player_bounce_starts += 1
		player_was_bouncing = player.knockdown_bouncing
		if player.knockdown_bouncing:
			player_bounce_peak = maxf(player_bounce_peak, player.jump_height)
		player._update_visual()
		if player.knockdown_bouncing:
			player_bounce_art_peak = maxf(player_bounce_art_peak, -player.art.position.y)
	var player_arc_distance := absf(player.position.x - player_arc_start_x)
	if not _check(is_zero_approx(player.jump_height)
			and is_zero_approx(player.jump_velocity)
			and player_bounce_starts == 1 and absf(player_bounce_peak - 10.0) < 0.5
			and absf(player_bounce_art_peak - 10.0) < 1.0
			and not player.knockdown_bouncing and not player.knockdown_bounce_pending
			and absf(player_arc_distance - 400.0) < 2.0,
			"player should visibly rebound once by 10px after a nonfatal knockdown"):
		return

	Engine.time_scale = 1.0
	print("PLAYER_COMBO_OK: fourth combo uses six linked head-kick frames and holds source frame 4 for 0.25s; jump+attack retains the seven-pose air kick; shared knockdowns and 1.5s post-rebound prone hold preserved")
	get_tree().quit(0)


func _check_jab_animation_timing(player: Fighter) -> bool:
	var art = player.art
	var frames: Array = art.get("_jab")
	var sprite := art.get("_sprite") as Sprite2D
	if not _check(frames.size() == 7 and sprite != null,
			"seven jab frames were not initialized for the weighted playback check"):
		return false

	for jab_name in ["jab", "jab_2"]:
		var jab_attack: Dictionary = player._lookup_attack(jab_name)
		if not _check(is_equal_approx(float(jab_attack.get("duration", 0.0)), 0.3467)
				and is_equal_approx(float(jab_attack.get("whiff_duration", 0.0)), 0.3467)
				and is_equal_approx(float(jab_attack.get("active_start", 0.0)), 0.11)
				and is_equal_approx(float(jab_attack.get("active_end", 0.0)), 0.23),
				jab_name + " timing should stay 0.3467s with the active window on frame 7"):
			return false

	var second_frames: Array = art.call("_attack_frames", "jab_2")
	if not _check(second_frames.size() == frames.size(),
			"jab_2 should continue using the new jab frames through the existing fallback"):
		return false
	for index in range(frames.size()):
		if not _check(second_frames[index] == frames[index],
				"jab_2 should display the same new jab source sequence"):
			return false

	art.set("attacking", true)
	art.set("attack_name", "jab")
	var cases := [
		{"progress": 0.0, "frame": 0, "active": false},
		{"progress": 1.01 / 19.0, "frame": 1, "active": false},
		{"progress": 5.99 / 19.0, "frame": 5, "active": false},
		{"progress": 6.01 / 19.0, "frame": 6, "active": false},
		{"progress": 12.99 / 19.0, "frame": 6, "active": false},
		{"progress": 13.01 / 19.0, "frame": 5, "active": false},
		{"progress": 14.01 / 19.0, "frame": 4, "active": false},
		{"progress": 18.01 / 19.0, "frame": 0, "active": false},
		{"progress": 0.11 / 0.3467, "frame": 6, "active": true},
		{"progress": 0.23 / 0.3467, "frame": 6, "active": true},
	]
	for sample in cases:
		art.set("attack_progress", sample["progress"])
		art.set("attack_active", sample["active"])
		art.call("_update_sprite", 0.0)
		if not _check(sprite.texture == frames[sample["frame"]],
				"jab did not play 1..7 (7x hold) then retract 6..1, with hits on frame 7"):
			return false
	art.set("attacking", false)
	art.set("attack_name", "")
	art.set("attack_active", false)
	art.call("_update_sprite", 0.0)
	return true


func _check_strong_punch_animation(player: Fighter) -> bool:
	var art = player.art
	var frames: Array = art.get("_strong_punch")
	var sprite := art.get("_sprite") as Sprite2D
	var strong_attack := player._lookup_attack("strong_punch")
	var duration := float(strong_attack.get("duration", 0.0))
	if not _check(frames.size() == 9,
			"power-punch SpriteFrames did not contain the requested nine poses"):
		return false
	if not _check(sprite != null, "player sprite was not initialized for strong-punch test"):
		return false
	if not _check(is_equal_approx(duration, 0.575),
			"power-punch move duration was not increased by 15% to 0.575s"):
		return false
	var ascent_units := 6.0
	var peak_hold_units := 11.0
	var total_units := ascent_units * 2.0 + peak_hold_units
	var ascent_duration := duration * ascent_units / total_units
	var peak_hold := duration * peak_hold_units / total_units
	var recovery_duration := duration * ascent_units / total_units
	if not _check(is_equal_approx(ascent_duration, 0.15)
			and is_equal_approx(peak_hold, 0.275)
			and is_equal_approx(recovery_duration, 0.15)
			and peak_hold > duration / total_units * 10.0,
			"power punch did not use the agreed 6/11/6-unit rise/hold/recovery"):
		return false
	var active_start := float(strong_attack.get("active_start", 0.0))
	var active_end := float(strong_attack.get("active_end", 0.0))
	if not _check(is_equal_approx(active_start, 0.10)
			and is_equal_approx(active_end, 0.24),
			"redistributing power-punch art changed its existing active hit window"):
		return false

	art.set("attacking", true)
	art.set("attack_name", "strong_punch")
	var peak_index := frames.size() - 1
	var regular_frame_count := peak_index
	var units_per_frame := ascent_units / float(regular_frame_count)
	var cases: Array[Dictionary] = []
	for frame_index in range(regular_frame_count):
		var ascent_midpoint := (float(frame_index) + 0.5) * units_per_frame
		cases.append({
			"progress": ascent_midpoint / total_units,
			"frame": frame_index,
		})
	cases.append({
		"progress": (ascent_units + 0.05) / total_units,
		"frame": peak_index,
	})
	cases.append({
		"progress": (ascent_units + peak_hold_units * 0.5) / total_units,
		"frame": peak_index,
	})
	cases.append({
		"progress": (ascent_units + peak_hold_units - 0.05) / total_units,
		"frame": peak_index,
	})
	for recovery_step in range(regular_frame_count):
		var recovery_midpoint := (float(recovery_step) + 0.5) * units_per_frame
		cases.append({
			"progress": (ascent_units + peak_hold_units + recovery_midpoint) / total_units,
			"frame": peak_index - 1 - recovery_step,
		})
	cases.append({"progress": 0.999, "frame": 0})
	for sample in cases:
		var sample_progress := float(sample["progress"])
		var elapsed := sample_progress * duration
		var sample_active := elapsed >= active_start and elapsed <= active_end
		art.set("attack_progress", sample_progress)
		art.set("attack_active", sample_active)
		art.call("_update_sprite", 0.0)
		if not _check(sprite.texture == frames[sample["frame"]],
				"power-punch pose timing did not play 1..9, hold 9, then 8..1"):
			return false
	art.set("attacking", false)
	art.set("attack_name", "")
	art.set("attack_active", false)
	art.call("_update_sprite", 0.0)
	return true


func _check_head_kick_animation(player: Fighter) -> bool:
	var art = player.art
	var frames: Array = art.get("_combo_head_kick")
	var sprite := art.get("_sprite") as Sprite2D
	var head_kick := player._lookup_attack("head_kick")
	var duration := float(head_kick.get("duration", 0.0))
	if not _check(frames.size() == 6,
			"ground combo head-kick clip did not load all six supplied poses"):
		return false
	if not _check(is_equal_approx(sprite.scale.x, 0.75)
			and is_equal_approx(sprite.scale.y, 0.75),
			"ground combo head kick should keep Joe's established pose size"):
		return false
	if not _check(is_equal_approx(duration, 0.52), "head-kick move duration changed unexpectedly"):
		return false
	var peak_start_progress := 0.14 / duration
	var peak_end_progress := 0.39 / duration
	var peak_hold_seconds := duration * (peak_end_progress - peak_start_progress)
	var active_start := float(head_kick.get("active_start", 0.0))
	var active_end := float(head_kick.get("active_end", 0.0))
	if not _check(is_equal_approx(duration, 0.52)
			and absf(peak_hold_seconds - 0.25) < 0.001
			and peak_start_progress * duration < active_start
			and peak_end_progress * duration > active_end,
			"ground combo head-kick frame 4 should hold 0.25s across the hit window"):
		return false
	if not _check(is_equal_approx(active_start, 0.16)
			and is_equal_approx(active_end, 0.31),
			"head-kick active hit window changed unexpectedly"):
		return false
	for frame_index in range(frames.size()):
		var expected_path := "res://assets/characters/joe_palette/combo_head_kick/%03d.png" % frame_index
		var texture := frames[frame_index] as Texture2D
		if not _check(texture != null and texture.resource_path == expected_path,
				"ground combo head-kick poses were not kept in numeric source order"):
			return false

	var previous_texture := sprite.texture
	art.set("attacking", true)
	art.set("attack_name", "head_kick")
	var cases := [
		{"progress": 0.0, "active": false, "frame": 0},
		{"progress": 0.10, "active": false, "frame": 1},
		{"progress": 0.19, "active": false, "frame": 2},
		{"progress": 0.14 / duration, "active": false, "frame": 3},
		{"progress": 0.50, "active": false, "frame": 3},
		{"progress": 0.74, "active": false, "frame": 3},
		{"progress": 0.39 / duration, "active": false, "frame": 4},
		{"progress": 0.87, "active": false, "frame": 5},
		{"progress": 0.999, "active": false, "frame": 5},
		{"progress": 0.16 / duration, "active": true, "frame": 3},
		{"progress": 0.31 / duration, "active": true, "frame": 3},
	]
	var transition_blend_checked := false
	for sample in cases:
		art.set("attack_progress", sample["progress"])
		art.set("attack_active", sample["active"])
		art.call("_update_sprite", 0.0)
		if not _check(sprite.texture == frames[sample["frame"]],
				"ground combo head kick should hold frame 4 at the peak, then finish on frame 6"):
			return false
		if not _check(is_equal_approx(sprite.scale.x, 0.75)
				and is_equal_approx(sprite.scale.y, 0.75),
				"ground combo head-kick should not inherit the airborne jump size increase"):
			return false
		if not transition_blend_checked:
			var ghost := art.get("_ghost_sprite") as Sprite2D
			if not _check(ghost != null and ghost.texture == previous_texture
					and is_equal_approx(ghost.modulate.a, 0.12)
					and is_equal_approx(sprite.modulate.a, 0.94),
					"head-kick pose change did not start a subtle ghost crossfade"):
				return false
			art.call("_tick_pose_blend", 0.0275)
			if not _check(is_equal_approx(ghost.modulate.a, 0.06)
					and is_equal_approx(sprite.modulate.a, 0.97),
					"pose crossfade did not interpolate alpha over time"):
				return false
			transition_blend_checked = true
	art.set("facing", 1)
	art.set("attacking", false)
	art.set("attack_name", "")
	art.set("attack_active", false)
	art.call("_update_sprite", 0.0)
	return true


func _check_air_kick_animation(player: Fighter) -> bool:
	var art = player.art
	var frames: Array = art.get("_head_kick")
	var sprite := art.get("_sprite") as Sprite2D
	if not _check(frames.size() == 7,
			"airborne kick is not using the seven supplied head-kick poses"):
		return false

	art.set("attacking", true)
	art.set("attack_name", "kick")
	art.set("attack_active", false)
	art.set("attack_hit", false)
	art.set("hurt", false)
	art.set("knocked_down", false)
	art.set("moving", false)
	art.set("airborne", true)
	art.set("jump_h", 20.0)
	art.set("jump_v", 500.0)
	art.set("_airborne_seen", true)
	art.set("_jump_start_pending", false)
	art.set("_jump_apex_height", 189.0)
	art.set("_jump_apex_seen", false)
	art.set("_air_kick_was_active", false)
	art.set("_air_kick_visual_active", false)
	art.set("_air_kick_pose_remaining", 0.0)
	art.set("land_t", -1.0)
	art.call("_update_sprite", 0.0)
	if not _check(sprite.texture == frames[0],
			"airborne kick did not start at source frame 1"):
		return false
	if not _check(is_equal_approx(sprite.scale.x, 0.75)
			and is_equal_approx(sprite.scale.y, 0.75),
			"airborne head-kick poses should match idle scale"):
		return false
	for pose_index in range(frames.size()):
		var pose_progress := 0.70 * (float(pose_index) + 0.5) / float(frames.size() - 1)
		if pose_index == frames.size() - 1:
			pose_progress = 0.76
		art.set("jump_h", 189.0 * pose_progress)
		art.set("jump_v", 100.0)
		art.call("_update_sprite", 0.0)
		if not _check(sprite.texture == frames[pose_index],
				"airborne kick frame %d was not selected by jump height" % pose_index):
			return false
		if not _check(is_equal_approx(sprite.scale.x, 0.75)
				and is_equal_approx(sprite.scale.y, 0.75),
				"every airborne head-kick frame must keep idle render scale"):
			return false

	art.set("jump_h", 189.0 * 0.69)
	art.set("jump_v", 100.0)
	art.call("_update_sprite", 0.0)
	if not _check(sprite.texture == frames[5],
			"airborne kick did not rise through source frame 7"):
		return false
	art.set("jump_h", 189.0 * 0.70)
	art.call("_update_sprite", 0.0)
	if not _check(sprite.texture == frames[6],
			"airborne kick did not reach source frame 8 at the peak band"):
		return false
	if not _check(is_equal_approx(sprite.scale.x, 0.75)
			and is_equal_approx(sprite.scale.y, 0.75),
			"airborne kick peak should stay at idle scale"):
		return false
	art.set("jump_h", 189.0 * 0.95)
	art.call("_update_sprite", 0.0)
	if not _check(sprite.texture == frames[6],
			"airborne kick peak frame 8 was not held over the wider upper-height band"):
		return false

	art.set("jump_h", 189.0 * 0.58)
	art.set("jump_v", -250.0)
	art.call("_update_sprite", 0.0)
	if not _check(sprite.texture == frames[4],
			"airborne kick did not reverse on descent"):
		return false
	if not _check(is_equal_approx(sprite.scale.x, 0.75)
			and is_equal_approx(sprite.scale.y, 0.75),
			"airborne kick descent should stay at idle scale"):
		return false
	art.set("jump_h", 189.0 * 0.40)
	art.call("_update_sprite", 0.0)
	if not _check(sprite.texture == frames[3],
			"airborne kick descent did not continue through the reverse sequence"):
		return false
	art.set("jump_h", 189.0 * 0.10)
	art.call("_update_sprite", 0.0)
	if not _check(sprite.texture == frames[0],
			"airborne kick did not return to source frame 1 before touchdown"):
		return false

	art.set("attacking", false)
	art.set("attack_name", "")
	art.set("attack_hit", true)
	art.call("_update_sprite", 0.0)
	if not _check(sprite.texture == frames[0],
			"airborne kick reverse stopped when the attack recovered"):
		return false
	art.set("airborne", false)
	art.set("jump_h", 0.0)
	art.set("jump_v", 0.0)
	art.set("land_t", 0.0)
	art.call("_update_sprite", 0.0)
	if not _check(sprite.texture == frames[0],
			"airborne kick did not finish and hold source frame 1 on landing"):
		return false
	if not _check(is_equal_approx(sprite.scale.x, 0.75)
			and is_equal_approx(sprite.scale.y, 0.75),
			"air-kick landing pose should match idle scale through its hold"):
		return false

	art.set("_air_kick_visual_active", false)
	art.set("_air_kick_was_active", false)
	art.set("_air_kick_pose_remaining", 0.0)
	art.set("attack_hit", false)
	art.set("land_t", -1.0)
	art.set("_airborne_seen", false)
	art.set("_jump_apex_height", 0.0)
	art.set("_jump_apex_seen", false)
	art.call("_update_sprite", 0.0)
	if not _check(is_equal_approx(sprite.scale.x, 0.75)
			and is_equal_approx(sprite.scale.y, 0.75),
			"air-kick scale did not reset to Joe's idle pose after landing"):
		return false
	return true


func _check_air_kick_input_flow(player: Fighter) -> bool:
	var art = player.art
	var frames: Array = art.get("_head_kick")
	var sprite := art.get("_sprite") as Sprite2D
	if not _check(InputMap.has_action("jump") and InputMap.has_action("attack"),
			"jump or attack input action was not registered"):
		return false

	Input.action_release("jump")
	Input.action_release("attack")
	player.state = Fighter.State.IDLE
	player.attack = {}
	player.attack_name = ""
	player.attack_time = 0.0
	player.attack_hit_ids.clear()
	player.jump_height = 0.0
	player.jump_velocity = 0.0
	player.land_lock = 0.0
	player.move_dir = Vector2.ZERO
	player.position = Vector2(1000.0, 825.0)
	player.lane_y = 825.0
	for fighter_node in get_tree().get_nodes_in_group("fighters"):
		var other := fighter_node as Fighter
		if other != null and other != player:
			other.position = Vector2(5000.0, 825.0)
			other.lane_y = 825.0

	# Exercise the same input branch as a live game: X/K starts the jump, then
	# Z/J while the jump is rising routes to Player.COMBO["kick"].
	Input.action_press("jump")
	player._update_control(1.0 / 60.0)
	Input.action_release("jump")
	if not _check(player.jump_velocity > 0.0,
			"jump input did not start the player's jump"):
		return false
	player._tick_jump(1.0 / 60.0)
	if not _check(player.jump_height > 1.5,
			"player was not airborne before the air-kick input"):
		return false
	Input.action_press("attack")
	player._update_control(1.0 / 60.0)
	Input.action_release("attack")
	if not _check(player.state == Fighter.State.ATTACK
			and player.attack_name == "kick"
			and bool(player.attack.get("air_control", false)),
			"attack input while airborne did not start the existing air-kick move"):
		return false

	player._update_visual()
	art.call("_update_sprite", 0.0)
	if not _check(sprite.texture == frames[0]
			and bool(art.get("_air_kick_visual_active")),
			"live air-kick control path did not start on head-kick source frame 1"):
		return false
	if not _check(is_equal_approx(sprite.scale.x, 0.75)
			and is_equal_approx(sprite.scale.y, 0.75),
			"live air-kick input should keep Joe at idle scale"):
		return false
	var observed_frames: Array[int] = [0]
	var frame_ticks: Array[int] = [0, 0, 0, 0, 0, 0, 0]
	frame_ticks[0] = 1
	var step := 1.0 / 60.0
	for _frame in range(60):
		player._tick_timers(step)
		player._tick_jump(step)
		player._update_control(step)
		if player.state == Fighter.State.ATTACK:
			player._tick_attack(step)
		player._update_visual()
		art.call("_update_sprite", 0.0)
		var frame_index := frames.find(sprite.texture)
		if frame_index >= 0:
			frame_ticks[frame_index] += 1
			if observed_frames.back() != frame_index:
				observed_frames.append(frame_index)
		if player.jump_height <= 0.0 and player.jump_velocity <= 0.0:
			break

	var expected_sequence: Array[int] = [0, 1, 2, 3, 4, 5, 6, 5, 4, 3, 2, 1, 0]
	if not _check(observed_frames == expected_sequence,
			"live air-kick physics did not show all seven poses up to the held peak and back"):
		return false
	var longest_regular_frame := 0
	for frame_index in range(frames.size() - 1):
		longest_regular_frame = maxi(longest_regular_frame, frame_ticks[frame_index])
	if not _check(frame_ticks[frames.size() - 1] > longest_regular_frame,
			"air-kick peak pose was not held longer than each other source frame"):
		return false

	Input.action_release("jump")
	Input.action_release("attack")
	player.state = Fighter.State.IDLE
	player.attack = {}
	player.attack_name = ""
	player.attack_time = 0.0
	player.attack_hit_ids.clear()
	player.jump_height = 0.0
	player.jump_velocity = 0.0
	player.land_lock = 0.0
	player.move_dir = Vector2.ZERO
	player._was_air = false
	player._update_visual()
	art.set("_air_kick_visual_active", false)
	art.set("_air_kick_was_active", false)
	art.set("_air_kick_pose_remaining", 0.0)
	art.set("attack_hit", false)
	art.set("land_t", -1.0)
	art.set("_airborne_seen", false)
	art.set("_jump_apex_height", 0.0)
	art.set("_jump_apex_seen", false)
	art.set("jump_apex_height_estimate", 0.0)
	art.call("_update_sprite", 0.0)
	return true


func _advance_to_attack_end(player: Fighter) -> void:
	var duration := float(player.attack.get("duration", 0.3))
	var remaining := maxf(duration - player.attack_time, 0.0) + 0.001
	player._tick_attack(remaining)


func _queue_followup(player: Fighter) -> bool:
	Input.action_press("attack")
	player._update_control(1.0 / 60.0)
	Input.action_release("attack")
	return _check(player.combo_queued, "attack press was not queued during combo")


func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	Engine.time_scale = 1.0
	push_error("PLAYER_COMBO_FAIL: " + message)
	get_tree().quit(1)
	return false
