extends SceneTree
## Headless runtime verification for the normalized Joe SpriteFrames setup.

const EXPECTED_IMPORTED_SIZE := Vector2(291, 512)
const EXPECTED_RENDER_SCALE := Vector2(0.75, 0.75)
const EXPECTED_WALK_FPS := 27.54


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

	var frames: SpriteFrames = load("res://assets/characters/joe_307x539/joe_frames.tres")
	var expected_counts := {
		"idle": 1, "walk": 29, "jab": 4, "fly_kick": 3,
		"jump": 5, "source_reference": 2,
	}
	for animation in expected_counts:
		if not frames.has_animation(animation):
			push_error("Missing SpriteFrames animation: " + animation)
			quit(1)
			return
		if frames.get_frame_count(animation) != expected_counts[animation]:
			push_error("Unexpected frame count for " + animation)
			quit(1)
			return
	if not is_equal_approx(frames.get_animation_speed("walk"), EXPECTED_WALK_FPS):
		push_error("Walk animation speed was %s, expected %s" % [
			frames.get_animation_speed("walk"), EXPECTED_WALK_FPS])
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

	var color_lock := main.get_node_or_null("PixelArtColorLock") as CanvasModulate
	if color_lock == null or color_lock.color != Color.WHITE:
		push_error("Missing identity-white CanvasModulate color lock")
		quit(1)
		return

	print("JOE_SPRITEFRAMES_RUNTIME_OK: imported=291x512, render_scale=0.75, nearest, CanvasModulate=white")
	print("ANIMATIONS_OK: idle 1, walk 29 @ 27.54 fps, jab 4, fly_kick 3, jump 5, source_reference 2")
	quit(0)
