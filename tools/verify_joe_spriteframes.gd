extends SceneTree
## Headless runtime verification for the normalized Joe SpriteFrames setup.

const EXPECTED_IMPORTED_SIZE := Vector2(291, 512)
const EXPECTED_RENDER_SCALE := Vector2(0.75, 0.75)
const EXPECTED_WALK_FPS := 27.54
const EXPECTED_IDLE_FPS := 23.0
const IDLE_SOURCE_COUNT := 23
const JUMP_UP_SOURCE_COUNT := 7
const EXPECTED_NON_WALK_SPEED := 0.8
const OPTIONAL_ANIMATIONS := ["jab_2", "knockdown"]


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		push_error("Could not load main scene")
		quit(1)
		return
	var main := packed.instantiate()
	root.add_child(main)
	await process_frame

	var player = main.get("player")
	if player == null or player.art == null:
		push_error("Main scene did not create the player art")
		quit(1)
		return
	var sprite := player.art.get("_sprite") as Sprite2D
	if sprite == null or sprite.texture == null:
		push_error("Player Sprite2D or texture was not initialized")
		quit(1)
		return

	var frames: SpriteFrames = load("res://assets/characters/joe_palette/joe_frames.tres")
	var expected_head_kick_count := 7
	if not FileAccess.file_exists("res://assets/characters/joe_palette/head_kick/006.png"):
		expected_head_kick_count = 3
	var expected_counts := {
		"idle": 44, "walk": 29, "jab": 7, "strong_punch": 9,
		"head_kick": expected_head_kick_count, "head_kick_combo": 6,
		"fly_kick": 3, "jump": 5, "jump_up": 7,
	}
	for animation in frames.get_animation_names():
		if expected_counts.has(animation) or OPTIONAL_ANIMATIONS.has(animation):
			continue
		# Godot 4.3 retains its empty built-in animation when clear_all() is called.
		if animation == "default" and frames.get_frame_count(animation) == 0:
			continue
		push_error("Unexpected SpriteFrames animation: " + animation)
		quit(1)
		return
	for animation in expected_counts:
		if not frames.has_animation(animation):
			push_error("Missing SpriteFrames animation: " + animation)
			quit(1)
			return
		if frames.get_frame_count(animation) != expected_counts[animation]:
			push_error("Unexpected frame count for " + animation)
			quit(1)
			return
	for animation in OPTIONAL_ANIMATIONS:
		if frames.has_animation(animation) and frames.get_frame_count(animation) <= 0:
			push_error("Optional animation has no frames: " + animation)
			quit(1)
			return
	if not is_equal_approx(frames.get_animation_speed("walk"), EXPECTED_WALK_FPS):
		push_error("Walk animation speed was %s, expected %s" % [
			frames.get_animation_speed("walk"), EXPECTED_WALK_FPS])
		quit(1)
		return
	for animation in expected_counts:
		if animation == "walk":
			continue
		var expected_speed := (
			EXPECTED_IDLE_FPS if animation == "idle" else EXPECTED_NON_WALK_SPEED
		)
		if not is_equal_approx(frames.get_animation_speed(animation), expected_speed):
			push_error("Animation speed for %s was %s, expected %s" % [
				animation, frames.get_animation_speed(animation), expected_speed])
			quit(1)
			return
	if not frames.get_animation_loop("idle"):
		push_error("Joe idle animation is not looping")
		quit(1)
		return

	var expected_idle_order: Array[int] = []
	for source_index in range(IDLE_SOURCE_COUNT):
		expected_idle_order.append(source_index)
	for source_index in range(IDLE_SOURCE_COUNT - 2, 0, -1):
		expected_idle_order.append(source_index)
	for frame_index in range(expected_idle_order.size()):
		var expected_path := "res://assets/characters/joe_palette/idle_loop/%03d.png" % expected_idle_order[frame_index]
		var texture := frames.get_frame_texture("idle", frame_index)
		if texture == null or texture.resource_path != expected_path:
			push_error("Idle ping-pong order mismatch at frame %d: got %s, expected %s" % [
				frame_index, "<null>" if texture == null else texture.resource_path,
				expected_path])
			quit(1)
			return
	for frame_index in range(expected_head_kick_count):
		var expected_path := "res://assets/characters/joe_palette/head_kick/%03d.png" % frame_index
		var texture := frames.get_frame_texture("head_kick", frame_index)
		if texture == null or texture.resource_path != expected_path:
			push_error("Head-kick frame order mismatch at frame %d: got %s, expected %s" % [
				frame_index, "<null>" if texture == null else texture.resource_path,
				expected_path])
			quit(1)
			return
	if frames.get_animation_loop("head_kick"):
		push_error("Jump head-kick poses should be driven by jump height, not looped")
		quit(1)
		return
	for frame_index in range(6):
		var expected_path := "res://assets/characters/joe_palette/combo_head_kick/%03d.png" % frame_index
		var texture := frames.get_frame_texture("head_kick_combo", frame_index)
		if texture == null or texture.resource_path != expected_path:
			push_error("Ground combo head-kick frame order mismatch at frame %d: got %s, expected %s" % [
				frame_index, "<null>" if texture == null else texture.resource_path,
				expected_path])
			quit(1)
			return
	if frames.get_animation_loop("head_kick_combo"):
		push_error("Ground combo head-kick poses should not loop")
		quit(1)
		return
	for frame_index in range(JUMP_UP_SOURCE_COUNT):
		var expected_path := "res://assets/characters/joe_palette/jump_up/%03d.png" % frame_index
		var texture := frames.get_frame_texture("jump_up", frame_index)
		if texture == null or texture.resource_path != expected_path:
			push_error("Jump-up order mismatch at frame %d: got %s, expected %s" % [
				frame_index, "<null>" if texture == null else texture.resource_path,
				expected_path])
			quit(1)
			return
	if frames.get_animation_loop("jump_up"):
		push_error("Jump-up poses should be controlled by jump height, not looped")
		quit(1)
		return
	for animation in OPTIONAL_ANIMATIONS:
		if frames.has_animation(animation) and not is_equal_approx(
				frames.get_animation_speed(animation), EXPECTED_NON_WALK_SPEED
		):
			push_error("Optional animation speed for %s was %s, expected %s" % [
				animation, frames.get_animation_speed(animation), EXPECTED_NON_WALK_SPEED])
			quit(1)
			return

	if sprite.texture.get_size() != EXPECTED_IMPORTED_SIZE:
		push_error("Imported texture size was %s, expected %s" % [
			sprite.texture.get_size(), EXPECTED_IMPORTED_SIZE])
		quit(1)
		return
	if sprite.scale != EXPECTED_RENDER_SCALE:
		push_error("Sprite scale was %s, expected %s" % [sprite.scale, EXPECTED_RENDER_SCALE])
		quit(1)
		return
	if sprite.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST:
		push_error("Runtime Sprite2D is not using nearest filtering")
		quit(1)
		return
	var runtime_idle: Array = player.art.get("_idle_loop")
	if runtime_idle.size() != 44:
		push_error("Runtime Joe idle loop has %d frames, expected 44" % runtime_idle.size())
		quit(1)
		return
	var shader_mat := player.art.get("_shader_mat") as ShaderMaterial
	if shader_mat == null:
		push_error("Joe is missing the sprite shading material")
		quit(1)
		return
	var idle_bob = shader_mat.get_shader_parameter("idle_bob")
	if idle_bob != 0.0:
		push_error("Joe's authored idle frames must not have an extra shader bob")
		quit(1)
		return

	var runtime_jump_up: Array = player.art.get("_jump_up")
	if runtime_jump_up.size() != JUMP_UP_SOURCE_COUNT:
		push_error("Runtime jump-up has %d frames, expected %d" % [
			runtime_jump_up.size(), JUMP_UP_SOURCE_COUNT])
		quit(1)
		return
	player.art.set("attacking", false)
	player.art.set("hurt", false)
	player.art.set("knocked_down", false)
	player.art.set("moving", false)
	player.art.set("land_t", -1.0)
	player.art.set("airborne", true)
	player.art.set("jump_h", 8.0)
	player.art.set("jump_v", 500.0)
	player.art.set("_airborne_seen", false)
	player.art.set("_jump_start_pending", false)
	player.art.set("_jump_apex_height", 0.0)
	player.art.set("_jump_apex_seen", false)
	player.art.call("_update_sprite", 0.0)
	if sprite.texture != runtime_jump_up[0]:
		push_error("Jump-up should start on source frame 1")
		quit(1)
		return
	if (
		not is_equal_approx(sprite.scale.x, EXPECTED_RENDER_SCALE.x)
		or not is_equal_approx(sprite.scale.y, EXPECTED_RENDER_SCALE.y)
	):
		push_error("No-attack jump-up poses should remain at idle render scale")
		quit(1)
		return
	for frame_index in range(JUMP_UP_SOURCE_COUNT):
		player.art.set("_airborne_seen", true)
		player.art.set("_jump_start_pending", false)
		player.art.set("_jump_apex_height", 189.0)
		player.art.set("_jump_apex_seen", false)
		player.art.set("jump_h", (float(frame_index) + 0.5) * 189.0 / JUMP_UP_SOURCE_COUNT)
		player.art.set("jump_v", 100.0)
		player.art.call("_update_sprite", 0.0)
		if sprite.texture != runtime_jump_up[frame_index]:
			push_error("Jump-up frame %d was not selected in its height band" % frame_index)
			quit(1)
			return
		if sprite.scale != EXPECTED_RENDER_SCALE:
			push_error("Every no-attack jump-up frame must use idle render scale")
			quit(1)
			return
	player.art.set("_airborne_seen", true)
	player.art.set("_jump_start_pending", false)
	player.art.set("_jump_apex_height", 189.0)
	player.art.set("jump_h", 123.0)
	player.art.set("jump_v", 100.0)
	player.art.call("_update_sprite", 0.0)
	if sprite.texture != runtime_jump_up[4]:
		push_error("Jump-up ascent height did not advance to source frame 5")
		quit(1)
		return
	player.art.set("jump_h", 170.0)
	player.art.set("jump_v", 100.0)
	player.art.call("_update_sprite", 0.0)
	if sprite.texture != runtime_jump_up[6]:
		push_error("Last jump-up pose should occupy the top height band")
		quit(1)
		return
	player.art.set("jump_h", 188.0)
	player.art.set("jump_v", -1.0)
	player.art.set("_jump_apex_seen", false)
	player.art.call("_update_sprite", 0.0)
	if sprite.texture != runtime_jump_up[6]:
		push_error("Jump apex should use the last source frame")
		quit(1)
		return
	player.art.set("jump_h", 47.25)
	player.art.set("jump_v", -300.0)
	player.art.call("_update_sprite", 0.0)
	if sprite.texture != runtime_jump_up[1]:
		push_error("Jump-up poses did not reverse with jump height on descent")
		quit(1)
		return
	player.art.set("airborne", false)
	player.art.set("jump_h", 0.0)
	player.art.set("jump_v", 0.0)
	player.art.set("land_t", 0.0)
	player.art.call("_update_sprite", 0.0)
	if sprite.texture != runtime_jump_up[0]:
		push_error("New jump-up should land on source frame 1, not the legacy landing pose")
		quit(1)
		return
	if (
		not is_equal_approx(sprite.scale.x, EXPECTED_RENDER_SCALE.x)
		or not is_equal_approx(sprite.scale.y, EXPECTED_RENDER_SCALE.y)
	):
		push_error("Jump-up landing pose should remain at idle scale through the landing hold")
		quit(1)
		return
	player.art.set("land_t", 0.2)
	player.art.call("_update_sprite", 0.0)
	if sprite.scale != EXPECTED_RENDER_SCALE:
		push_error("Jump-up pose scale did not return to idle after landing")
		quit(1)
		return

	var color_lock := main.get_node_or_null("PixelArtColorLock") as CanvasModulate
	if color_lock == null or color_lock.color != Color.WHITE:
		push_error("Missing identity-white CanvasModulate color lock")
		quit(1)
		return

	print("JOE_SPRITEFRAMES_RUNTIME_OK: imported=291x512, render_scale=0.75, nearest, CanvasModulate=white")
	print("ANIMATIONS_OK: idle 23 fps ping-pong 1..23..2 (44 steps, no shader bob); walk 29 @ 27.54 fps; airborne head kick ", expected_head_kick_count, " frames; ground-combo head kick 6 frames; other clips retain established timing and frame counts")
	print("JUMP_UP_PLAYBACK_OK: 1..7..1 over jump height; idle-matched pose scale; source 7 at apex; source 1 held on landing; no legacy landing pose")
	quit(0)
