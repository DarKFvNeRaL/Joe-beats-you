extends SceneTree
## Build Joe's SpriteFrames resource from the color-normalized 307x539 frames.

const ROOT := "res://assets/characters/joe_palette"
const IDLE_SOURCE_COUNT := 23
const IDLE_FPS := 23.0
const WALK_COUNT := 29
const JAB_COUNT := 7
const STRONG_PUNCH_COUNT := 9
const HEAD_KICK_LEGACY_COUNT := 3
const HEAD_KICK_NEW_COUNT := 7
const HEAD_KICK_COMBO_COUNT := 6
const FLY_KICK_COUNT := 3
const JUMP_COUNT := 3
const JUMP_UP_COUNT := 7
const WALK_FPS := 32.4 * 0.85
const NON_WALK_FPS := 0.8


func _initialize() -> void:
	var sprite_frames := SpriteFrames.new()
	sprite_frames.clear_all()

	# Ping-pong without repeating either endpoint: 1..23, then 22..2.
	_add_animation(sprite_frames, "idle", _idle_ping_pong_paths(), IDLE_FPS, true)
	_add_animation(sprite_frames, "walk", _numbered_paths("walk", WALK_COUNT), WALK_FPS, true)
	_add_animation(sprite_frames, "jab", _numbered_paths("jab", JAB_COUNT), NON_WALK_FPS, false)
	_add_animation(
		sprite_frames, "strong_punch", _numbered_paths("strong_punch", STRONG_PUNCH_COUNT),
		NON_WALK_FPS, false
	)
	# The processor packs source frames 1,2,3,4,5,7,8 into runtime 000..006.
	# If rebuilding without that new source, retain the legacy three-frame clip.
	var head_kick_count := HEAD_KICK_NEW_COUNT
	if not FileAccess.file_exists(ROOT.path_join("head_kick/006.png")):
		head_kick_count = HEAD_KICK_LEGACY_COUNT
	_add_animation(
		sprite_frames, "head_kick", _numbered_paths("head_kick", head_kick_count),
		NON_WALK_FPS, false
	)
	# The grounded fourth-combo kick has its own six-frame clip; keep the seven
	# New head-kick poses above for the separate airborne kick.
	_add_animation(
		sprite_frames, "head_kick_combo",
		_numbered_paths("combo_head_kick", HEAD_KICK_COMBO_COUNT),
		NON_WALK_FPS, false
	)
	_add_animation(
		sprite_frames, "fly_kick", _numbered_paths("fly_kick", FLY_KICK_COUNT),
		NON_WALK_FPS, false
	)

	# Keep the legacy jump animation as a fallback only. Active no-attack
	# jumps use jump_up and return to its source frame 1 on landing.
	var jump_paths: Array[String] = [ROOT.path_join("idle.png")]
	jump_paths.append_array(_numbered_paths("jump", JUMP_COUNT))
	jump_paths.append(ROOT.path_join("idle.png"))
	_add_animation(sprite_frames, "jump", jump_paths, NON_WALK_FPS, false)
	# The seven supplied jump-up poses are mapped to physical jump height by
	# fighter_art.gd, so frame 7 reaches the apex independent of render timing.
	_add_animation(
		sprite_frames, "jump_up", _numbered_paths("jump_up", JUMP_UP_COUNT),
		NON_WALK_FPS, false
	)

	var save_path := ROOT.path_join("joe_frames.tres")
	var error := ResourceSaver.save(sprite_frames, save_path)
	if error != OK:
		push_error("Could not save SpriteFrames resource: " + error_string(error))
		quit(1)
		return

	var reference_texture: Texture2D = sprite_frames.get_frame_texture("idle", 0)
	var imported_size := reference_texture.get_size()
	var uniform_import_sizes := true
	for animation in sprite_frames.get_animation_names():
		for frame_index in range(sprite_frames.get_frame_count(animation)):
			var texture: Texture2D = sprite_frames.get_frame_texture(animation, frame_index)
			if texture.get_size() != imported_size:
				push_error("Non-uniform imported frame size: %s frame %d is %s, expected %s" % [
					animation, frame_index, texture.get_size(), imported_size])
				uniform_import_sizes = false
	if not uniform_import_sizes:
		quit(1)
		return
	print("SPRITEFRAMES_BUILT: ", save_path)
	print("IMPORTED_TEXTURE_SIZE: ", imported_size, " (Joe color-normalized canvas; import cap 512px)")
	for animation in sprite_frames.get_animation_names():
		print("  ", animation, ": ", sprite_frames.get_frame_count(animation),
			" frame(s), ", sprite_frames.get_animation_speed(animation), " fps")
	quit(0)


func _idle_ping_pong_paths() -> Array[String]:
	var paths: Array[String] = []
	var folder := ROOT.path_join("idle_loop")
	for index in range(IDLE_SOURCE_COUNT):
		paths.append(folder.path_join("%03d.png" % index))
	for index in range(IDLE_SOURCE_COUNT - 2, 0, -1):
		paths.append(folder.path_join("%03d.png" % index))
	return paths


func _numbered_paths(folder: String, count: int) -> Array[String]:
	var paths: Array[String] = []
	for index in range(count):
		paths.append(ROOT.path_join(folder).path_join("%03d.png" % index))
	return paths


func _add_animation(
		sprite_frames: SpriteFrames, name: String, paths: Array[String],
		fps: float, loop: bool) -> void:
	if paths.is_empty():
		push_error("Animation has no frames: " + name)
		return
	sprite_frames.add_animation(name)
	sprite_frames.set_animation_speed(name, fps)
	sprite_frames.set_animation_loop(name, loop)
	for path in paths:
		var texture := load(path) as Texture2D
		if texture == null:
			push_error("Could not load frame texture: " + path)
			continue
		if texture.get_width() > 512 or texture.get_height() > 512:
			push_error("Imported frame exceeds 512px: %s (%dx%d)" % [
				path, texture.get_width(), texture.get_height()])
		sprite_frames.add_frame(name, texture)
