extends Node
## Regression test: punk idle and walk frames play in order, while groups
## queue only one living enemy at a time with a KO-to-entry delay.

const SHARED_SCALE_MANIFEST_PATH := "res://assets/characters/shared_sprite_scale.json"


func _ready() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	var scale_file := FileAccess.open(SHARED_SCALE_MANIFEST_PATH, FileAccess.READ)
	assert(scale_file != null, "shared character-size manifest should exist")
	var scale_value: Variant = JSON.parse_string(scale_file.get_as_text())
	assert(scale_value is Dictionary, "shared character-size manifest should be valid JSON")
	var scale_manifest: Dictionary = scale_value
	var punk_size_factor := float(scale_manifest.get("scale_factor", 0.0))
	assert(punk_size_factor > 0.0
		and is_equal_approx(float(scale_manifest.get("target_height_px_1080p", 0.0)), 223.0)
		and scale_manifest.get("scale_scope") == "enemy_punk_only"
		and scale_manifest.get("joe_size_policy") == "source_pipeline_geometry",
		"the 223-unit cap applies to punk PNGs only; Joe retains source-pipeline sizes")
	var expected_standing_size := roundf(235.0 * punk_size_factor)
	var expected_stun_size := roundf(201.0 * punk_size_factor)
	var expected_grounded_size := roundf(221.0 * punk_size_factor)

	var main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	await get_tree().process_frame

	var hud := main.get("hud") as Control
	assert(hud != null, "main scene should bind its HUD")
	_test_hud_shine(hud)

	var player = main.get("player") as Fighter
	assert(player != null, "main scene should create the player")
	var camera = main.get("camera") as Camera2D
	assert(ProjectSettings.get_setting("physics/common/physics_interpolation"),
		"physics interpolation should smooth render frames between physics ticks")
	assert(camera.process_callback == Camera2D.CAMERA2D_PROCESS_PHYSICS,
		"camera follow should run on the physics tick")
	player.position.x = 360.25
	player.call("_update_visual")
	assert(is_equal_approx(player.position.x, 360.25),
		"fighter X should stay continuous so camera/parallax speed does not quantize")
	player.position.x = 1260.0
	main.call("_check_spawn_triggers")
	assert((main.get("enemy_spawn_queue") as Array).size() == 3,
		"first group should queue three enemies")
	main.call("_advance_enemy_spawn_queue", 0.0)
	assert(main.get("enemies_alive") == 1, "only the first enemy should enter")

	var world = main.get("world") as Node2D
	var first_enemy: Enemy
	for child in world.get_children():
		if child is Enemy and not (child as Enemy).dead:
			first_enemy = child as Enemy
	assert(first_enemy != null, "first enemy instance should exist")
	assert(first_enemy.max_health == 40 and first_enemy.health == 40,
		"regular punk should have enough HP to take 36 combo-plus-flying-kick damage")
	var bruiser_health_check := Enemy.new()
	bruiser_health_check.configure("bruiser")
	assert(bruiser_health_check.max_health == 48,
		"bruiser should also survive the full combo plus flying kick")
	bruiser_health_check.free()
	var punk_art: Node2D = first_enemy.art
	assert(punk_art.get("kind") == "punk", "thug archetype should use the punk art")
	var idle_textures: Array = punk_art.get("_enemy_punk_idle_frames")
	assert(idle_textures.size() == 5, "punk idle should load all five supplied frames")
	var expected_idle_order := [0, 1, 2, 3, 4, 3, 2, 1]
	for expected_index in expected_idle_order:
		punk_art.call("_update_punk_sprite", 0.0)
		var punk_sprite: Sprite2D = punk_art.get("_sprite")
		assert(punk_sprite.texture == idle_textures[expected_index],
			"punk idle should ping-pong through 1-2-3-4-5-4-3-2")
		punk_art.call("_update_punk_sprite", 1.0 / 3.0 + 0.001)

	var walk_textures: Array = punk_art.get("_enemy_punk_walk_frames")
	assert(walk_textures.size() == 23, "punk walk should load all 23 supplied frames")
	punk_art.set("moving", true)
	punk_art.set("_enemy_punk_walk_clock", 0.0)
	var punk_sprite: Sprite2D = punk_art.get("_sprite")
	for expected_index in range(walk_textures.size()):
		punk_art.call("_update_punk_sprite", 0.0)
		assert(punk_sprite.texture == walk_textures[expected_index],
			"punk walk should play source frames 1 through 23 in order")
		punk_art.call("_update_punk_sprite", 1.0 / 23.0 + 0.001)
	punk_art.call("_update_punk_sprite", 0.0)
	assert(punk_sprite.texture == walk_textures[0], "punk walk should loop back to frame 1")
	punk_art.set("moving", false)

	var jab_textures: Array = punk_art.get("_enemy_punk_jab_frames")
	assert(jab_textures.size() == 9, "punk jab should load all nine supplied frames")
	var punk_jab_attack: Dictionary = Enemy.ATTACKS["thug_jab"]
	assert(is_equal_approx(float(punk_jab_attack.get("duration", 0.0)), 0.44)
		and is_equal_approx(float(punk_jab_attack.get("active_start", 0.0)), 0.15)
		and is_equal_approx(float(punk_jab_attack.get("active_end", 0.0)), 0.26),
		"new punk jab art must keep the existing 0.44s duration and active window")
	var strong_punch_textures: Array = punk_art.get("_enemy_punk_strong_punch_frames")
	assert(strong_punch_textures.size() == 12,
		"punk Punch 1 should load all twelve supplied frames")
	var light_stun_textures: Array = punk_art.get("_enemy_punk_light_stun_frames")
	assert(light_stun_textures.size() == 2,
		"punk should load both jab-specific stun response slots")
	assert((light_stun_textures[0] as Texture2D).get_image().get_data()
		!= (light_stun_textures[1] as Texture2D).get_image().get_data(),
		"jab 1/frame 2 and jab 2/frame 1 should use distinct replacement poses")
	var hard_stun_textures: Array = punk_art.get("_enemy_punk_hard_stun_frames")
	assert(hard_stun_textures.size() == 1,
		"hard stun should load its dedicated pose")
	var knockdown_textures: Array = punk_art.get("_enemy_punk_knockdown_frames")
	assert(knockdown_textures.size() == 2,
		"knockdown should play a midair fall then grounded pose")
	for frame_set in [
		idle_textures, walk_textures, jab_textures, strong_punch_textures,
		light_stun_textures, hard_stun_textures, knockdown_textures,
	]:
		for frame_value in frame_set:
			var frame_texture := frame_value as Texture2D
			assert(frame_texture != null and frame_texture.get_width() == 372
				and frame_texture.get_height() == 241,
				"every runtime punk PNG must use the shared 372x241 canvas")

	for frame_set in [light_stun_textures, hard_stun_textures]:
		for frame_value in frame_set:
			var visible_rect: Rect2i = (frame_value as Texture2D).get_image().get_used_rect()
			assert(absf(float(visible_rect.size.y) - expected_stun_size) <= 2.0
				and absf(float(visible_rect.position.y + visible_rect.size.y) - 235.0) <= 1.0,
				"punk stun reactions should use the punk-only target at y=235")
	for frame_set in [
		idle_textures, walk_textures, jab_textures, strong_punch_textures,
	]:
		for frame_value in frame_set:
			var enlarged_rect: Rect2i = (frame_value as Texture2D).get_image().get_used_rect()
			assert(absf(float(enlarged_rect.size.y) - expected_standing_size) <= 2.0
				and absf(float(enlarged_rect.position.y + enlarged_rect.size.y) - 235.0) <= 1.0,
				"punk idle, walk, jab, and punch frames should use the punk-only scale at the baseline")
	for knockdown_index in range(knockdown_textures.size()):
		var downed_rect: Rect2i = (
			(knockdown_textures[knockdown_index] as Texture2D).get_image().get_used_rect()
		)
		var expected_downed_size := expected_stun_size if knockdown_index == 0 else expected_grounded_size
		assert(absf(float(maxi(downed_rect.size.x, downed_rect.size.y)) - expected_downed_size) <= 2.0
			and absf(float(downed_rect.position.y + downed_rect.size.y) - 235.0) <= 1.0,
			"airborne and grounded poses should keep their relative sizes after punk-only scaling")

	var punk_runtime_sprite := punk_art.get("_sprite") as Sprite2D
	var punk_ghost_sprite := punk_art.get("_ghost_sprite") as Sprite2D
	assert(punk_runtime_sprite != null and punk_ghost_sprite != null
		and punk_runtime_sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST
		and punk_ghost_sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"punk and pose-ghost sprites should use sharp nearest-neighbor sampling")
	assert(is_equal_approx(float(punk_art.get("_sprite_draw_scale")), 1.0),
		"punk textures should render at their baked game resolution without GPU rescaling")

	# Compare standing and attack silhouettes with Joe at the same lane, not
	# transparent texture canvas sizes. Reactions are intentionally 15% smaller.
	player.lane_y = 900.0
	player.position.y = 900.0
	player.call("_update_visual")
	var fixed_player_art_scale: Vector2 = player.art.scale
	for lane_y_test in [player.lane_top, player.lane_bottom]:
		player.lane_y = lane_y_test
		player.position.y = lane_y_test
		player.call("_update_visual")
		assert(is_equal_approx(player.art.scale.x, fixed_player_art_scale.x)
			and is_equal_approx(player.art.scale.y, fixed_player_art_scale.y),
			"walking to a different depth lane must not zoom the character art")
	player.lane_y = 900.0
	player.position.y = 900.0
	player.call("_update_visual")
	first_enemy.lane_y = 900.0
	first_enemy.position.y = 900.0
	first_enemy.call("_update_visual")
	# Joe's generated frame sizes are intentionally not normalized against the punk.
	var grounded_pose_width := _alpha_width(knockdown_textures[1] as Texture2D)
	var standing_pose_height := _alpha_height(idle_textures[0] as Texture2D)
	assert(absf(grounded_pose_width - expected_grounded_size) <= 2.0
		and absf(standing_pose_height - expected_standing_size) <= 2.0,
		"standing and final grounded frames should preserve their relative sizes after punk-only scaling")

	var bruiser_art = load("res://scripts/art/fighter_art.gd").new()
	bruiser_art.set("kind", "bruiser")
	assert(is_equal_approx(float(bruiser_art.get("base_scale")), 3.0),
		"procedural bruiser art should keep the 3x design-coordinate scale")
	# The bruiser is vector-drawn, not part of the shared PNG animation pass.
	bruiser_art.free()

	punk_art.set("attacking", true)
	punk_art.set("attack_name", "thug_jab")
	var jab_ascent_units := 6.0
	var jab_peak_hold_units := 11.0
	var jab_total_units := jab_ascent_units * 2.0 + jab_peak_hold_units
	var jab_peak_index := jab_textures.size() - 1
	var jab_regular_frames := jab_peak_index
	var jab_units_per_frame := jab_ascent_units / float(jab_regular_frames)
	for expected_index in range(jab_regular_frames):
		var ascent_units := (float(expected_index) + 0.5) * jab_units_per_frame
		punk_art.set("attack_progress", ascent_units / jab_total_units)
		punk_art.call("_update_punk_sprite", 0.0)
		assert(punk_sprite.texture == jab_textures[expected_index],
			"new punk jab should ascend through all nine frames in order")
	for peak_units in [6.05, 11.5, 16.95]:
		punk_art.set("attack_progress", float(peak_units) / jab_total_units)
		punk_art.call("_update_punk_sprite", 0.0)
		assert(punk_sprite.texture == jab_textures[jab_peak_index],
			"new punk jab should hold source frame 9 as its peak")
	for active_time in [0.15, 0.26]:
		punk_art.set("attack_progress", float(active_time) / 0.44)
		punk_art.call("_update_punk_sprite", 0.0)
		assert(punk_sprite.texture == jab_textures[jab_peak_index],
			"punk jab peak frame 9 should cover the unchanged active hit window")
	for recovery_step in range(jab_regular_frames):
		var recovery_units := (
			jab_ascent_units + jab_peak_hold_units
			+ (float(recovery_step) + 0.5) * jab_units_per_frame
		)
		var recovery_index := jab_peak_index - 1 - recovery_step
		punk_art.set("attack_progress", recovery_units / jab_total_units)
		punk_art.call("_update_punk_sprite", 0.0)
		assert(punk_sprite.texture == jab_textures[recovery_index],
			"new punk jab should reverse through frames 8 to 1 in order")
	punk_art.set("attack_progress", 0.999)
	punk_art.call("_update_punk_sprite", 0.0)
	assert(punk_sprite.texture == jab_textures[0],
		"new punk jab should finish recovery on frame 1")

	punk_art.set("attack_name", "thug_strong_punch")
	for ascent_step in range(11):
		var ascent_progress := (float(ascent_step) + 0.5) / 26.0
		punk_art.set("attack_progress", ascent_progress)
		punk_art.call("_update_punk_sprite", 0.0)
		assert(punk_sprite.texture == strong_punch_textures[ascent_step],
			"Punch 1 should ascend through frames 1 to 11 in order")
	for peak_units in [11.5, 12.5, 13.5, 14.5]:
		var peak_progress: float = float(peak_units) / 26.0
		punk_art.set("attack_progress", peak_progress)
		punk_art.call("_update_punk_sprite", 0.0)
		assert(punk_sprite.texture == strong_punch_textures[11],
			"Punch 1 should hold peak frame 12 for four frame-units")
	for recovery_step in range(11):
		var recovery_progress: float = (15.0 + float(recovery_step) + 0.5) / 26.0
		var expected_index: int = 10 - recovery_step
		punk_art.set("attack_progress", recovery_progress)
		punk_art.call("_update_punk_sprite", 0.0)
		assert(punk_sprite.texture == strong_punch_textures[expected_index],
			"Punch 1 should reverse through frames 11 to 1 in order")
	for active_progress in [0.40 / 0.90, 0.50 / 0.90]:
		punk_art.set("attack_progress", active_progress)
		punk_art.call("_update_punk_sprite", 0.0)
		assert(punk_sprite.texture == strong_punch_textures[11],
			"Punch 1 frame 12 should cover the entire active hit window")
	punk_art.set("attacking", false)
	punk_art.set("attack_name", "")
	punk_art.set("hurt", true)
	punk_art.set("hard_stun", false)
	punk_art.set("hurt_reaction_index", 0)
	punk_art.set("hurt_elapsed", 0.10)
	punk_art.call("_update_punk_sprite", 0.0)
	assert(punk_sprite.texture == light_stun_textures[0],
		"first jab should use source stun frame 2")
	punk_art.set("hurt_elapsed", 0.20)
	punk_art.call("_update_punk_sprite", 0.0)
	assert(punk_sprite.texture == light_stun_textures[0],
		"first jab should hold source stun frame 2 for its hitstun")
	punk_art.set("hurt_reaction_index", 1)
	punk_art.set("hurt_elapsed", 0.10)
	punk_art.call("_update_punk_sprite", 0.0)
	assert(punk_sprite.texture == light_stun_textures[1],
		"second jab should use source stun frame 1")
	punk_art.set("hurt_elapsed", 0.20)
	punk_art.call("_update_punk_sprite", 0.0)
	assert(punk_sprite.texture == light_stun_textures[1],
		"second jab should hold source stun frame 1 for its hitstun")
	punk_art.set("hard_stun", true)
	punk_art.call("_update_punk_sprite", 0.0)
	assert(punk_sprite.texture == hard_stun_textures[0],
		"strong punch should use reaction frame 3")
	assert((hard_stun_textures[0] as Texture2D).get_image().get_data()
		!= (knockdown_textures[0] as Texture2D).get_image().get_data(),
		"strong-punch frame 3 should differ from airborne knockdown frame 4")

	punk_art.set("hard_stun", false)
	punk_art.set("knocked_down", true)
	punk_art.set("knockdown_elapsed", 0.0)
	punk_art.call("_update_punk_sprite", 0.0)
	assert(punk_sprite.texture == knockdown_textures[0],
		"knockdown should start with the midair fall pose")
	var airborne_sprite_y: float = punk_sprite.position.y
	var grounded_sprite_y := -235.0 * float(punk_art.get("_sprite_draw_scale"))
	assert(airborne_sprite_y < grounded_sprite_y,
		"midair knockdown pose should have a visual-only lift")
	punk_art.set("knockdown_elapsed", 0.30)
	punk_art.call("_update_punk_sprite", 0.0)
	assert(punk_sprite.texture == knockdown_textures[1],
		"knockdown should settle into the full ground pose")
	assert(is_equal_approx(punk_sprite.position.y, grounded_sprite_y),
		"grounded knockdown pose should return to the foot baseline")
	punk_art.set("hurt", false)
	punk_art.set("knocked_down", false)
	punk_art.set("hurt_elapsed", 0.0)
	punk_art.set("knockdown_elapsed", 0.0)
	punk_art.call("_update_punk_sprite", 0.0)

	# The thug must earn the strong follow-up with two confirmed jab hits.
	player.position = Vector2(580.0, 900.0)
	player.lane_y = 900.0
	player.health = player.max_health
	player.invuln_timer = 0.0
	player.spawn_timer = 0.0
	player.dead = false
	first_enemy.spawn_timer = 0.0
	first_enemy.position = Vector2(500.0, 900.0)
	first_enemy.lane_y = 900.0
	first_enemy.facing = 1
	first_enemy.attack_cooldown = 0.0
	first_enemy.landed_jabs = 0
	first_enemy.state = Fighter.State.IDLE
	player.health = player.max_health
	player.state = Fighter.State.IDLE
	player.attack = {}

	# A whiff, an invulnerability rejection, and armor must not feed the combo.
	player.position.x = 1000.0
	first_enemy.start_attack("thug_jab", Enemy.ATTACKS["thug_jab"])
	first_enemy._tick_attack(0.16)
	Engine.time_scale = 1.0
	assert(first_enemy.attack_hit_ids.is_empty(), "out-of-range jab should whiff")
	assert(first_enemy.landed_jabs == 0, "a jab attempt must not count as a hit")
	first_enemy._finish_attack()

	player.position.x = 580.0
	player.invuln_timer = 0.5
	var health_before_rejection: int = player.health
	first_enemy.start_attack("thug_jab", Enemy.ATTACKS["thug_jab"])
	first_enemy._tick_attack(0.16)
	Engine.time_scale = 1.0
	assert(first_enemy.landed_jabs == 0 and player.health == health_before_rejection,
		"an invulnerability-rejected jab must not count")
	first_enemy._finish_attack()

	player.invuln_timer = 0.0
	player.state = Fighter.State.ATTACK
	player.attack = {"armor": true}
	first_enemy.start_attack("thug_jab", Enemy.ATTACKS["thug_jab"])
	first_enemy._tick_attack(0.16)
	Engine.time_scale = 1.0
	assert(first_enemy.attack_hit_ids.has(player), "armored target should overlap the jab")
	assert(first_enemy.landed_jabs == 0 and player.health == health_before_rejection,
		"an armor-rejected jab must not count as landed")
	first_enemy._finish_attack()

	player.state = Fighter.State.IDLE
	player.attack = {}
	player.invuln_timer = 0.0
	for jab_count in range(2):
		player.invuln_timer = 0.0
		first_enemy.attack_cooldown = 0.0
		first_enemy._update_control(0.0)
		assert(first_enemy.attack_name == "thug_jab",
			"thug should use a jab until two jabs have landed")
		first_enemy._tick_attack(0.16)
		Engine.time_scale = 1.0
		if jab_count == 0:
			player._update_visual()
			player.art.call("_update_sprite", 0.0)
			assert(is_equal_approx(player.art.modulate.a, 1.0),
				"player should remain fully visible during hit invulnerability")
			var player_ghost := player.art.get("_ghost_sprite") as Sprite2D
			assert(player_ghost.texture == null,
				"hit reactions should not leave a blinking pose afterimage")
		assert(first_enemy.landed_jabs == jab_count + 1,
			"only a confirmed jab hit should advance the strong-punch counter")
		first_enemy._finish_attack()
	assert(player.health == player.max_health - 4,
		"each landed jab should deal the regular two damage")
	first_enemy.attack_cooldown = 0.0
	player.invuln_timer = 0.0
	var health_before_strong: int = player.health
	first_enemy._update_control(0.0)
	assert(first_enemy.attack_name == "thug_strong_punch",
		"strong punch should unlock after two landed jabs")
	assert(first_enemy.landed_jabs == 0,
		"throwing the strong punch should consume the two-jab setup")
	assert(is_equal_approx(float(first_enemy.attack.get("duration")), 0.90)
		and is_equal_approx(float(first_enemy.attack.get("active_start")), 0.40)
		and is_equal_approx(float(first_enemy.attack.get("active_end")), 0.50),
		"strong punch should last 0.90s and land during the held peak")
	first_enemy._tick_attack(0.45)
	Engine.time_scale = 1.0
	assert(player.health == health_before_strong - 4,
		"strong punch should hit harder than the two-damage jab")
	assert(is_equal_approx(player.hurt_timer, 0.42),
		"strong punch should cause more hitstun than a jab")
	first_enemy._finish_attack()

	# Route actual player attack metadata to the punk's three reaction states.
	var strong_combo: Dictionary = player.call("_lookup_attack", "strong_punch")
	assert(bool(strong_combo.get("hard_stun", false)),
		"player strong punch should tag the hard-stun reaction")
	first_enemy.invuln_timer = 0.0
	assert(first_enemy.take_hit(0, Vector2.ZERO, player, {"hitstun": 0.52}),
		"soft-stun test hit should be accepted")
	Engine.time_scale = 1.0
	assert(is_equal_approx(first_enemy.hit_shake_timer, 0.52),
		"soft-stun shake should match the 0.52s hitstun")
	assert(first_enemy.state == Fighter.State.HURT and not first_enemy.hard_stun,
		"ordinary hitstun should stay on the light-stun path")
	first_enemy._update_visual()
	punk_art.call("_update_punk_sprite", 0.0)
	assert(not bool(punk_art.get("hard_stun")),
		"light hitstun state should reach the punk renderer")
	var reaction_ghost := punk_art.get("_ghost_sprite") as Sprite2D
	assert(reaction_ghost.texture == null and is_equal_approx(punk_art.modulate.a, 1.0),
		"enemy hit reaction should remain fully visible without a fading afterimage")
	var shake_start := punk_art.position
	assert(absf(shake_start.x) <= 10.0 and absf(shake_start.y) <= 4.0,
		"enemy hit shake should stay within its visible offset limits")
	first_enemy._tick_hit_shake(1.0 / 60.0)
	first_enemy._update_visual()
	var shake_step_one := punk_art.position
	assert(shake_step_one.x > 8.0 and shake_step_one.x <= 10.0,
		"enemy hit shake should use the slower horizontal oscillation")
	first_enemy._tick_hit_shake(1.0 / 60.0)
	first_enemy._update_visual()
	var shake_step_two := punk_art.position
	assert(shake_step_one.distance_to(shake_step_two) > 8.0
		and is_equal_approx(punk_art.modulate.a, 1.0),
		"enemy should visibly shake on hit without blinking")

	first_enemy.invuln_timer = 0.0
	assert(first_enemy.take_hit(0, Vector2.ZERO, player, strong_combo),
		"strong-stun test hit should be accepted")
	Engine.time_scale = 1.0
	assert(first_enemy.hard_stun and first_enemy.state == Fighter.State.HURT,
		"strong punch should mark a distinct hard-stun reaction")
	assert(is_equal_approx(first_enemy.hit_shake_timer, 0.70),
		"strong-punch shake should match its 0.70s hard stun")
	first_enemy._update_visual()
	assert(bool(punk_art.get("hard_stun")),
		"hard-stun classification should reach the punk renderer")

	var head_kick_attack: Dictionary = player.call("_lookup_attack", "head_kick")
	# Put the target right of Joe with a clear runway so the ballistic range
	# assertion is not shortened by the stage's left boundary.
	player.position.x = 1000.0
	first_enemy.position.x = 1500.0
	first_enemy.invuln_timer = 0.0
	assert(first_enemy.take_hit(0, Vector2.ZERO, player, head_kick_attack),
		"knockdown test hit should be accepted")
	Engine.time_scale = 1.0
	assert(first_enemy.state == Fighter.State.KNOCKDOWN,
		"head kick should route the punk into knockdown state")
	assert(is_zero_approx(first_enemy.hit_shake_timer),
		"head kick should stop hit shake during knockdown")
	first_enemy._update_visual()
	assert(bool(punk_art.get("knocked_down")),
		"knockdown state should reach the punk renderer")
	assert(first_enemy.knockdown_arc and first_enemy.jump_velocity > 950.0,
		"head kick should launch the punk into the 180px vertical arc")
	var headkick_start_x := first_enemy.position.x
	for arc_up_tick in range(23):
		first_enemy._tick_jump(1.0 / 60.0)
		first_enemy._move_knockback(1.0 / 60.0)
	first_enemy._update_visual()
	punk_art.call("_update_punk_sprite", 0.0)
	assert(first_enemy.jump_height > 175.0 and first_enemy.jump_height < 181.0
		and punk_art.position.y < -175.0
		and absf(first_enemy.position.x - headkick_start_x) > 180.0
		and punk_sprite.texture == knockdown_textures[0],
		"head-kick frame 4 should rise and keep moving through the 400x180 arc")
	var down_bounce_starts := 0
	var down_was_bouncing := first_enemy.knockdown_bouncing
	var down_bounce_peak := 0.0
	var down_bounce_uses_grounded_frame := false
	for arc_down_tick in range(60):
		if first_enemy.jump_height <= 0.0 and first_enemy.jump_velocity <= 0.0:
			break
		first_enemy._tick_jump(1.0 / 60.0)
		first_enemy._move_knockback(1.0 / 60.0)
		if first_enemy.knockdown_bouncing and not down_was_bouncing:
			down_bounce_starts += 1
		down_was_bouncing = first_enemy.knockdown_bouncing
		if first_enemy.knockdown_bouncing:
			down_bounce_peak = maxf(down_bounce_peak, first_enemy.jump_height)
		first_enemy._update_visual()
		punk_art.call("_update_punk_sprite", 0.0)
		if first_enemy.knockdown_bouncing:
			down_bounce_uses_grounded_frame = punk_sprite.texture == knockdown_textures[1]
	var headkick_arc_distance := absf(first_enemy.position.x - headkick_start_x)
	assert(is_zero_approx(first_enemy.jump_height)
		and is_zero_approx(first_enemy.jump_velocity)
		and down_bounce_starts == 1 and absf(down_bounce_peak - 10.0) < 0.5
		and down_bounce_uses_grounded_frame
		and punk_sprite.texture == knockdown_textures[1]
		and absf(headkick_arc_distance - 400.0) < 2.0,
		"nonfatal head-kick knockdown should rebound once by 10px on grounded frame 5")

	var death_start_x := first_enemy.position.x
	var death_tick := 1.0 / 60.0
	first_enemy.health = 1
	first_enemy.invuln_timer = 0.0
	assert(first_enemy.take_hit(1, Vector2(420.0, 0.0), player, {}),
		"lethal ordinary hit should trigger the enemy's flight death")
	Engine.time_scale = 1.0
	first_enemy.call("_update_visual")
	punk_art.call("_update_punk_sprite", 0.0)
	var death_launch_speed := absf(first_enemy.knockback.x)
	assert(first_enemy.knockdown_arc
		and is_equal_approx(death_launch_speed, float(head_kick_attack.get("knockback", 0.0)))
		and first_enemy.jump_velocity > 950.0,
		"enemy death should use the knockdown launch distance and 180px arc")
	assert(punk_sprite.texture == knockdown_textures[0],
		"enemy death should start with the same airborne frame 4 as knockdown")
	assert(is_equal_approx(first_enemy.art.rotation, 0.0),
		"enemy death should keep the dedicated prone poses upright")
	var death_bounce_starts := 0
	var death_was_bouncing := first_enemy.knockdown_bouncing
	var death_bounce_peak := 0.0
	var death_bounce_shows_grounded := false
	for death_flight_tick in range(60):
		first_enemy._tick_jump(death_tick)
		first_enemy._move_knockback(death_tick)
		if first_enemy.knockdown_bouncing and not death_was_bouncing:
			death_bounce_starts += 1
		death_was_bouncing = first_enemy.knockdown_bouncing
		if first_enemy.knockdown_bouncing:
			death_bounce_peak = maxf(death_bounce_peak, first_enemy.jump_height)
		first_enemy.call("_update_visual")
		punk_art.call("_update_punk_sprite", 0.0)
		if first_enemy.knockdown_bouncing:
			death_bounce_shows_grounded = punk_sprite.texture == knockdown_textures[1]
		if is_zero_approx(first_enemy.jump_height) and is_zero_approx(first_enemy.jump_velocity):
			break
	var death_distance := absf(first_enemy.position.x - death_start_x)
	assert(is_zero_approx(first_enemy.jump_height)
		and is_zero_approx(first_enemy.jump_velocity)
		and death_bounce_starts == 1 and absf(death_bounce_peak - 20.0) < 0.5
		and death_bounce_shows_grounded
		and punk_sprite.texture == knockdown_textures[1],
		"enemy death should bounce once by 20px, then settle on the flipped prone pose")
	assert(absf(death_distance - headkick_arc_distance) < 1.0,
		"enemy death should travel the same full-arc distance as a head-kick knockdown")
	assert(bool(punk_art.get("knocked_down")),
		"dead enemy should remain in its grounded knockdown presentation")
	assert(main.get("enemies_alive") == 0, "KO should clear the active-enemy count")
	main.call("_advance_enemy_spawn_queue", 1.64)
	assert(main.get("enemies_alive") == 0, "next enemy must respect the KO gap")
	main.call("_advance_enemy_spawn_queue", 0.02)
	assert(main.get("enemies_alive") == 1, "second enemy should enter after the gap")
	assert((main.get("enemy_spawn_queue") as Array).size() == 1,
		"third enemy should remain queued")

	player.health = 1
	player.invuln_timer = 0.0
	assert(player.take_hit(1, Vector2.ZERO, first_enemy, {}),
		"lethal hit should trigger Joe's existing KO fall")
	Engine.time_scale = 1.0
	var player_ko_bounce_starts := 0
	var player_ko_was_bouncing: bool = player.knockdown_bouncing
	var player_ko_bounce_peak := 0.0
	var player_ko_bounce_art_peak := 0.0
	var player_ko_bounce_after_fall := false
	for player_ko_tick in range(45):
		player._physics_process(1.0 / 60.0)
		if player.knockdown_bouncing and not player_ko_was_bouncing:
			player_ko_bounce_starts += 1
			player_ko_bounce_after_fall = (
				player.corpse_timer >= 0.20
				and absf(player.art.rotation - deg_to_rad(85.0)) < 0.01
			)
		player_ko_was_bouncing = player.knockdown_bouncing
		if player.knockdown_bouncing:
			player_ko_bounce_peak = maxf(player_ko_bounce_peak, player.jump_height)
			player_ko_bounce_art_peak = maxf(player_ko_bounce_art_peak, -player.art.position.y)
	assert(player.dead and player_ko_bounce_starts == 1
		and absf(player_ko_bounce_peak - 20.0) < 0.5
		and absf(player_ko_bounce_art_peak - 20.0) < 1.0
		and player_ko_bounce_after_fall
		and is_zero_approx(player.jump_height)
		and is_zero_approx(player.jump_velocity),
		"Joe should rebound once by 20px after his existing KO fall/tilt")

	print("CAMERA_PARALLAX_SMOOTHNESS_OK: continuous X + physics interpolation")
	print("PUNK_SIZE_POLICY_OK: punk cap is independent; Joe keeps source-pipeline PNG sizes")
	print("BRUISER_ART_SCOPE_OK: procedural bruiser remains outside the punk PNG size pass")
	print("PUNK_IDLE_ORDER_OK: 1-2-3-4-5-4-3-2 repeat at 3 fps (half speed)")
	print("PUNK_WALK_ORDER_OK: 1-23 repeat at 23 fps")
	print("PUNK_JAB_WINDOW_OK: 9 frames; frame 9 peak covers the unchanged hit window")
	print("PUNK_STRONG_PUNCH_OK: 1-12, peak held 4x, then 11-1; hit aligned to peak")
	print("PUNK_STUN_OK: jab 1 uses source frame 2, jab 2 uses frame 1; hard stun uses frame 3")
	print("PUNK_KNOCKDOWN_OK: source frame 4 airborne -> 10px rebound on flipped prone frame 5")
	print("PUNK_DEATH_OK: shared flight, one 20px rebound, then flipped prone frame 5")
	print("PLAYER_KO_REBOUND_OK: Joe's existing fall/tilt, then one 20px rebound")
	print("PUNK_KNOCKDOWN_SCALE_OK: final grounded body length preserves its relative size")
	print("PUNK_CANVAS_SIZE_OK: all runtime PNGs are 372x241 at sharp sampling")
	print("PUNK_FRAME_SCALE_OK: punk-only factor %.8f; standing %.0fpx, stun/air %.0fpx, prone %.0fpx; baseline y=235" % [punk_size_factor, expected_standing_size, expected_stun_size, expected_grounded_size])
	print("PUNK_HIT_VISUALS_OK: shake tracks stun and is off during knockdown; no invulnerability blink or hit afterimage")
	print("ENEMY_HP_CAPACITY_OK: thug 40 / bruiser 48; both survive 36-damage sequence")
	print("PUNK_REACTION_ROUTING_OK: jab 1 -> new frame 2, jab 2 -> new frame 1, hard stun -> frame 3, knockdown -> frame 4 then prone frame 5")
	print("PUNK_COMBO_OK: whiffs/blocked hits ignored; after two landed jabs, 4 damage + stronger hitstun")
	print("ENEMY_SPAWN_PACING_OK: one active enemy; queued, delayed entries")
	print("HUD_SHINE_OK: 1s diagonal sweep over avatar, then HP display, every 5s")
	get_tree().quit()


func _test_hud_shine(hud: Control) -> void:
	var original_phase := GameState.phase
	GameState.set_phase(GameState.Phase.PLAYING)
	var avatar_shine := hud.get_node_or_null("AvatarShine") as TextureRect
	var health_frame_shine := hud.get_node_or_null("HealthFrameShine") as TextureRect
	var first_health_segment_shine := hud.get_node_or_null("HealthSegmentShine0") as TextureRect
	assert(avatar_shine != null and health_frame_shine != null
		and first_health_segment_shine != null,
		"HUD should create alpha-masked shine overlays for the avatar and HP display")

	hud.call("_update_shine", 4.99)
	assert(not avatar_shine.visible and not health_frame_shine.visible,
		"the HUD shine should wait for the first 5s interval")
	hud.call("_update_shine", 0.02)
	assert(avatar_shine.visible and not health_frame_shine.visible,
		"the portrait sweep should begin at 5s before the HP sweep")
	var avatar_material := avatar_shine.material as ShaderMaterial
	assert(float(avatar_material.get_shader_parameter("shine_progress")) > 0.0,
		"portrait shine should move across the avatar")

	hud.call("_update_shine", 1.0)
	assert(not avatar_shine.visible and health_frame_shine.visible
		and first_health_segment_shine.visible,
		"the HP sweep should follow the portrait sweep")
	hud.call("_update_shine", 1.0)
	assert(not avatar_shine.visible and not health_frame_shine.visible
		and not first_health_segment_shine.visible,
		"the two 1s shine passes should finish before the next 5s cycle")
	GameState.set_phase(original_phase)
	hud.call("_update_shine", 0.0)


func _alpha_height(texture: Texture2D) -> float:
	var image := texture.get_image()
	return float(image.get_used_rect().size.y)


func _alpha_width(texture: Texture2D) -> float:
	var image := texture.get_image()
	return float(image.get_used_rect().size.x)
