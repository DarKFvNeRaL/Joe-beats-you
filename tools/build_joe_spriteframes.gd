extends SceneTree
## Build the SpriteFrames resource from normalized 307x539 source-animation outputs.

const ROOT := "res://assets/characters/joe_307x539"
const WALK_COUNT := 29
const JAB_COUNT := 4
const FLY_KICK_COUNT := 3
const JUMP_COUNT := 3
const WALK_FPS := 32.4 * 0.85  # 15% slower walk animation; movement speed is unchanged


func _initialize() -> void:
	var sprite_frames := SpriteFrames.new()
	sprite_frames.clear_all()

	var idle_paths: Array[String] = [ROOT.path_join("idle.png")]
	_add_animation(sprite_frames, "idle", idle_paths, 1.0, true)
	_add_animation(sprite_frames, "walk", _numbered_paths("walk", WALK_COUNT), WALK_FPS, true)
	_add_animation(sprite_frames, "jab", _numbered_paths("jab", JAB_COUNT), 1.0, false)
	_add_animation(sprite_frames, "fly_kick", _numbered_paths("fly_kick", FLY_KICK_COUNT), 1.0, false)

	# Keep the established runtime sequence: idle, takeoff, held-air,
	# landing (raw source frame 4), idle. Source frame 3 is retained in
	# source_reference below, not inserted into the playable jump sequence.
	var jump_paths: Array[String] = [ROOT.path_join("idle.png")]
	jump_paths.append_array(_numbered_paths("jump", JUMP_COUNT))
	jump_paths.append(ROOT.path_join("idle.png"))
	_add_animation(sprite_frames, "jump", jump_paths, 1.0, false)

	# Retain raw source-only poses in the resource for consistency/review.
	var source_reference_paths: Array[String] = [
		ROOT.path_join("source/idle.png"),
		ROOT.path_join("source/jump_003.png"),
	]
	_add_animation(sprite_frames, "source_reference", source_reference_paths, 1.0, false)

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
	print("IMPORTED_TEXTURE_SIZE: ", imported_size, " (PNG source canvas 307x539; import cap 512px)")
	for animation in sprite_frames.get_animation_names():
		print("  ", animation, ": ", sprite_frames.get_frame_count(animation),
			" frame(s), ", sprite_frames.get_animation_speed(animation), " fps")
	quit(0)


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
