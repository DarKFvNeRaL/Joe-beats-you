extends Node2D
## Stage backdrop built from the user's parallax textures and runtime box FX.

var camera: Camera2D

const VIEW_W := 1920.0
const VIEW_H := 1080.0
const HORIZON := 615.0

var _px1: Texture2D   # parallax 1: user's looping city panorama
var _px2: Texture2D   # parallax 2: user's neon city layer (transparent sky)
var _px3: Texture2D   # parallax 3: user's street/shops layer (fills the black band)
var _px4: Texture2D   # parallax 4: user's road strip (bottom band, foreground)
# --- user-requested box FX (devil-neon glow + drifting facade shadows) ---
var _t := 0.0                      # shared clock (s)
var _glow_tex: GradientTexture2D   # soft radial blob (runtime, no files)
# parallax-3 geometry cache (set while p3 draws, reused by _draw_box_fx):
var _s3 := 0.0
var _tw3 := 0.0
var _y3 := 0.0
var _th3 := 0.0


func _ready() -> void:
	# Mips for the panorama too (it minifies 2158 -> 1920; plain LINEAR
	# shimmers on the skyline detail).
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_px1 = load("res://assets/stage/parallax1.png")
	_px2 = load("res://assets/stage/parallax2.png")
	_px3 = load("res://assets/stage/parallax3.png")
	_px4 = load("res://assets/stage/parallax4.png")

	# FX texture generated at runtime — no files added, art untouched.
	_glow_tex = GradientTexture2D.new()
	var glow_gr := Gradient.new()
	glow_gr.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	glow_gr.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	_glow_tex.gradient = glow_gr
	_glow_tex.fill = GradientTexture2D.FILL_RADIAL
	_glow_tex.fill_from = Vector2(0.5, 0.5)
	_glow_tex.fill_to = Vector2(0.5, 0.0)
	_glow_tex.width = 128
	_glow_tex.height = 128


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var cam_x := 960.0
	if camera != null:
		cam_x = camera.get_screen_center_position().x
	_draw_parallax1(cam_x)
	_draw_parallax2(cam_x)
	_t = Time.get_ticks_msec() * 0.001
	_draw_parallax3(cam_x)
	_draw_box_fx(cam_x)
	_draw_parallax4(cam_x)


func _draw_parallax1(cam_x: float) -> void:
	if _px1 == null:
		return
	var tw := VIEW_W * 0.85 * 1.1                      # +10 % all-layers zoom (0.935x, user request)
	var th := tw * float(_px1.get_height()) / float(_px1.get_width())
	var y := HORIZON - th - 265.0                      # 265 px up from horizon (40+30+30+20+50+40+30+10+15 per user)
	# This node draws in WORLD coordinates (screen = world - cam + 960), so
	# the desired screen-space positions must be converted — otherwise the
	# camera drags the image at full speed and the factor is meaningless
	# (the bug behind "still moving at the same speed").
	# Keep the parallax offset continuous. These filtered, mipmapped
	# backgrounds handle fractional pixels cleanly; rounding created a
	# staircase of 1px jumps as the camera followed the walking player.
	var scroll := fposmod(cam_x * 0.05, tw)             # 5 % of camera (= player) speed
	var world_off := cam_x - VIEW_W * 0.5
	var x_screen := -scroll - tw
	while x_screen < VIEW_W + tw:
		draw_texture_rect(_px1, Rect2(x_screen + world_off, y, tw, th), false)
		x_screen += tw


## Parallax 2: the user's neon-city layer (transparent sky, so parallax 1
## shows through above its skyline). Same slot and tile width as layer 1
## but scrolls at 0.15 (3x layer 1) for depth, using a continuous
## fractional-pixel offset for smooth motion.
func _draw_parallax2(cam_x: float) -> void:
	if _px2 == null:
		return
	var tw := VIEW_W * 1.15 * 1.15 * 1.35 * 1.15 * 1.2 * 0.9 * 0.9 * 1.1  # +10 % all-layers (2.196x)
	var th := tw * float(_px2.get_height()) / float(_px2.get_width())
	var y := (VIEW_H - th) * 0.5 - 205.0               # centred, raised 205 px total (20+30+50+15+40+20+20+10 per user)
	var scroll := fposmod(cam_x * 0.10, tw)             # 10 % of camera speed (2x layer 1, user request)
	var world_off := cam_x - VIEW_W * 0.5
	var x_screen := -scroll - tw
	while x_screen < VIEW_W + tw:
		draw_texture_rect(_px2, Rect2(x_screen + world_off, y, tw, th), false)
		x_screen += tw


## Parallax 3: the user's street/shops layer — fills the black band under
## the neon city (bottom-anchored: its transparent tail was cropped in the
## asset prep, so the tile's bottom edge IS the screen bottom). Nearest
## layer: drawn last (in front of layer 2's base), scroll 0.50 = 5x layer 2.
func _draw_parallax3(cam_x: float) -> void:
	if _px3 == null:
		return
	var tw := VIEW_W * 2.4 * 1.2 * 0.9 * 0.9 * 0.85 * 0.9 * 1.2 * 1.1 * 1.15 * 0.7  # 30 % zoom-out; content bottom stays at y=929
	var th := tw * float(_px3.get_height()) / float(_px3.get_width())
	# Asset = the user's ORIGINAL file, byte-for-byte (no processing, no
	# blending — standing rule). The file has a transparent tail (rows
	# 2611-2895 of 2896): anchor by content so the sidewalk stays put.
	var tail := th * (2896.0 - 2611.0) / 2896.0
	var y := VIEW_H - th - 221.0 + tail               # content bottom y859: moved 70px up from y929
	var scroll := fposmod(cam_x * 0.50, tw)             # 50 % of camera speed (5x layer 2)
	var world_off := cam_x - VIEW_W * 0.5
	_s3 = scroll
	_tw3 = tw
	_y3 = y
	_th3 = th
	var x_screen := -scroll - tw
	while x_screen < VIEW_W + tw:
		draw_texture_rect(_px3, Rect2(x_screen + world_off, y, tw, th), false)
		x_screen += tw


func _draw_parallax4(cam_x: float) -> void:
	if _px4 == null:
		return
	# Native 1:1: the user's file is 3243x270 — road pixels map straight
	# to screen pixels. Content = rows 58-232; the 37 transparent rows
	# below it are skipped so the road bottom lands on the screen edge
	# (content fills game y 905-1080 = the user's red band). Asset is
	# byte-for-byte (no processing — standing rule); scroll factor matches
	# parallax 3.
	var tw := float(_px4.get_width()) * 1.1 * 1.3 * 1.15  # +15 % more; bottom content anchor stays fixed
	var th := tw * float(_px4.get_height()) / float(_px4.get_width())
	var tail := th * (270.0 - 233.0) / 270.0           # transparent rows below content
	var y := VIEW_H - th + tail                        # content bottom stays on the screen edge
	var scroll := fposmod(cam_x * 0.50, tw)             # same as parallax 3
	var world_off := cam_x - VIEW_W * 0.5
	var x_screen := -scroll - tw
	while x_screen < VIEW_W + tw:
		draw_texture_rect(_px4, Rect2(x_screen + world_off, y, tw, th), false)
		x_screen += tw


func _draw_box_fx(cam_x: float) -> void:
	if _glow_tex == null or _tw3 <= 0.0:
		return
	var world_off := cam_x - VIEW_W * 0.5
	var row_scale := _th3 / 2896.0
	# --- drifting shadows on the marked facade (drawn first, under the glow) ---
	var box_c := 0.9505                    # centre fx of the oni column (image-10 box)
	for i in range(2):
		var speed := 7.0 + float(i) * 4.0  # 7s / 11s drift periods
		var phase := 0.0 if i == 0 else 2.4
		var fx := box_c + 0.006 * sin(_t * TAU / speed + phase)
		var a := 0.42 + 0.12 * sin(_t * TAU / 5.0 + phase)  # DIAGNOSTIC loud
		var row := 1920.0 + float(i) * 200.0
		var cy := _y3 + row * row_scale
		var w := 140.0
		var h := 200.0
		var cx := fmod(world_off - _s3 + fx * _tw3, _tw3)
		if cx < 0.0:
			cx += _tw3
		for k in range(-1, 2):
			var x := cx + float(k) * _tw3
			if x + w * 0.5 < 0.0 or x - w * 0.5 > float(VIEW_W):
				continue
			draw_texture_rect(_glow_tex, Rect2(x - w * 0.5, cy - h * 0.5, w, h), false,
					Color(0, 0, 0, a))
	# --- glow on the devil neon (on top of the shadows) ---
	var pulse := 0.5 + 0.5 * sin(_t * TAU / 3.0)
	var ga := 0.45 + 0.30 * pulse   # DIAGNOSTIC loud — tune down once confirmed
	var gw := 420.0
	var gh := 420.0
	var gcy := _y3 + 0.7027 * _th3
	var gcx := fmod(world_off - _s3 + 0.9505 * _tw3, _tw3)
	if gcx < 0.0:
		gcx += _tw3
	for k in range(-1, 2):
		var x := gcx + float(k) * _tw3
		if x + gw * 0.5 < 0.0 or x - gw * 0.5 > float(VIEW_W):
			continue
		draw_texture_rect(_glow_tex, Rect2(x - gw * 0.5, gcy - gh * 0.5, gw, gh), false,
				Color(1.0, 0.55, 0.85, ga))
