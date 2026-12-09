extends SceneTree
## Set consistent pixel-art import settings on the generated 307x539 frames.
## Nearest filtering is applied to the runtime Sprite2D (not a PNG import flag).

const TARGET_DIR := "res://assets/characters/joe_307x539"


func _initialize() -> void:
	var count := _visit(TARGET_DIR)
	if count <= 0:
		push_error("No PNG import sidecars found under " + TARGET_DIR)
		quit(1)
		return
	print("PNG_IMPORT_FIXED: ", count, " files; max_size=512, no mipmaps, lossless, nearest at runtime")
	quit(0)


func _visit(path: String) -> int:
	var dir := DirAccess.open(path)
	if dir == null:
		push_error("Cannot open " + path)
		return 0
	var changed := 0
	for file in dir.get_files():
		if file.ends_with(".png.import"):
			var import_path := path.path_join(file)
			var cfg := ConfigFile.new()
			if cfg.load(import_path) != OK:
				push_error("Cannot read " + import_path)
				continue
			cfg.set_value("params", "compress/mode", 0)
			cfg.set_value("params", "compress/high_quality", false)
			cfg.set_value("params", "mipmaps/generate", false)
			cfg.set_value("params", "mipmaps/limit", -1)
			cfg.set_value("params", "process/size_limit", 512)
			if cfg.save(import_path) == OK:
				changed += 1
			else:
				push_error("Cannot save " + import_path)
	for subdir in dir.get_directories():
		if subdir.begins_with("."):
			continue
		changed += _visit(path.path_join(subdir))
	return changed
