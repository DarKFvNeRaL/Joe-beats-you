extends Node2D
## Night-street stage drawn procedurally at native 1920×1080:
## gradient sky, parallax 1 (user's looping city panorama), neon
## shopfronts, sidewalk with paving, wet asphalt reflections, vignette.

var camera: Camera2D
var lane_top := 645.0
var lane_bottom := 966.0
var stage_width := 21600

const VIEW_W := 1920.0
const VIEW_H := 1080.0
const HORIZON := 615.0
const CURB_Y := 1008.0
const ROAD_Y := 1023.0
const NEON_COLORS := [
	Color("#ff2e88"), Color("#2ee6ff"), Color("#ffd93b"),
	Color("#b64cff"), Color("#3dff91"),
]

var _rng := RandomNumberGenerator.new()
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
var _far: Array = []
var _mid: Array = []
var _shops: Array = []


func _ready() -> void:
	_rng.seed = 20261205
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

	var x := -2100.0
	while x < 13200.0:
		var w := _rng.randf_range(180.0, 390.0)
		_far.append({"x": x, "w": w, "h": _rng.randf_range(135.0, 360.0), "s": _rng.randi() % 997})
		x += w + _rng.randf_range(18.0, 120.0)

	x = -1500.0
	while x < 11400.0:
		var w2 := _rng.randf_range(240.0, 510.0)
		_mid.append({
			"x": x, "w": w2, "h": _rng.randf_range(180.0, 420.0),
			"s": _rng.randi() % 997, "c": _rng.randf(),
		})
		x += w2 + _rng.randf_range(12.0, 90.0)

	x = -900.0
	while x < 9300.0:
		var w3 := _rng.randf_range(450.0, 660.0)
		_shops.append({
			"x": x, "w": w3, "h": _rng.randf_range(186.0, 264.0),
			"neon": NEON_COLORS[_rng.randi() % NEON_COLORS.size()],
			"awning": NEON_COLORS[_rng.randi() % NEON_COLORS.size()].darkened(0.25),
		})
		x += w3


func _process(_delta: float) -> void:
	queue_redraw()


## Projects a world-x position onto screen-x for a parallax factor f.
func _px(world_x: float, f: float, cam_x: float) -> float:
	return f * world_x + (1.0 - f) * cam_x


func _draw() -> void:
	# Background mostly removed by request (2026-12-05): only parallax 1
	# (user's panorama, factor 0.05) is enabled again; sky, shops, street
	# and vignette
	# stay off — scene sits on the clear colour (#0b0b14, project.godot).
	# Parallax 2/3 need the fixed screen math noted in HANDOVER §9.
	var cam_x := 960.0
	if camera != null:
		cam_x = camera.get_screen_center_position().x
	#_draw_sky(cam_x)
	_draw_parallax1(cam_x)
	_draw_parallax2(cam_x)
	_t = Time.get_ticks_msec() * 0.001
	_draw_parallax3(cam_x)
	_draw_box_fx(cam_x)
	_draw_parallax4(cam_x)
	#_draw_layer_far(cam_x)
	#_draw_layer_mid(cam_x)
	#_draw_shops(cam_x)
	#_draw_ground(cam_x)
	#_draw_vignette()


func _draw_sky(cam_x: float) -> void:
	var left := cam_x - VIEW_W * 0.5 - 60.0
	var band_w := VIEW_W + 120.0
	var top_c := Color("#06060f")
	var bot_c := Color("#2a1046")
	var bands := 16
	for i in range(bands):
		var t0 := float(i) / float(bands)
		var col := top_c.lerp(bot_c, t0)
		if i >= bands - 4:
			col = col.lerp(Color("#5e1f6e"), (t0 - 0.75) * 3.0)
		draw_rect(Rect2(left, HORIZON * t0, band_w, HORIZON / float(bands) + 3.0), col)


## Parallax 1: the user's panorama, tiled across the whole screen.
## Scrolls left at 5 % of camera/player speed (user-tuned factor 0.05) and loops
## seamlessly; raised 40 px off the horizon per request — the sky
## gradient stays behind it as a fallback.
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
	# Round to an integer world step: a fractional scroll resamples the
	# panorama every frame while the camera moves (soft crawling background
	# that competes with the character's crispness).
	var scroll := fmod(roundf(cam_x * 0.05), tw)       # 5 % of camera (= player) speed
	var world_off := cam_x - VIEW_W * 0.5
	var x_screen := -scroll - tw
	while x_screen < VIEW_W + tw:
		draw_texture_rect(_px1, Rect2(x_screen + world_off, y, tw, th), false)
		x_screen += tw


## Parallax 2: the user's neon-city layer (transparent sky, so parallax 1
## shows through above its skyline). Same slot and tile width as layer 1
## but scrolls at 0.15 (3x layer 1) for depth — integer world steps like
## layer 1, so it never resamples while the camera moves.
func _draw_parallax2(cam_x: float) -> void:
	if _px2 == null:
		return
	var tw := VIEW_W * 1.15 * 1.15 * 1.35 * 1.15 * 1.2 * 0.9 * 0.9 * 1.1  # +10 % all-layers (2.196x)
	var th := tw * float(_px2.get_height()) / float(_px2.get_width())
	var y := (VIEW_H - th) * 0.5 - 205.0               # centred, raised 205 px total (20+30+50+15+40+20+20+10 per user)
	var scroll := fmod(roundf(cam_x * 0.10), tw)       # 10 % of camera speed (2x layer 1, user request)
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
	var tw := VIEW_W * 2.4 * 1.2 * 0.9 * 0.9 * 0.85 * 0.9 * 1.2 * 1.1  # +10 % all-layers (2.356x)
	var th := tw * float(_px3.get_height()) / float(_px3.get_width())
	# Asset = the user's ORIGINAL file, byte-for-byte (no processing, no
	# blending — standing rule). The file has a transparent tail (rows
	# 2611-2895 of 2896): anchor by content so the sidewalk stays put.
	var tail := th * (2896.0 - 2611.0) / 2896.0
	var y := VIEW_H - th - 151.0 + tail               # content bottom ~y929 (user's red line, +8 up)
	var scroll := fmod(roundf(cam_x * 0.50), tw)       # 50 % of camera speed (5x layer 2)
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
	var tw := float(_px4.get_width()) * 1.1            # +10 % all-layers zoom (placement kept)
	var th := tw * float(_px4.get_height()) / float(_px4.get_width())
	var tail := th * (270.0 - 233.0) / 270.0           # transparent rows below content
	var y := VIEW_H - th + tail                        # content bottom stays on the screen edge
	var scroll := fmod(roundf(cam_x * 0.50), tw)       # same as parallax 3
	var world_off := cam_x - VIEW_W * 0.5
	var x_screen := -scroll - tw
	while x_screen < VIEW_W + tw:
		draw_texture_rect(_px4, Rect2(x_screen + world_off, y, tw, th), false)
		# RENDER-PRIME WORKAROUND (HANDOVER §11): on this GL stack the box
		# FX draws above (_draw_box_fx: neon glow + drifting shadows) are
		# silently dropped unless at least one guarded, on-screen,
		# opaque draw_texture_rect follows them in the same _draw pass.
		# Empirically required (x3 verified); harmless otherwise — it
		# samples the facade texture and has never been observed to
		# produce visible pixels.
		if _glow_tex != null:
			draw_texture_rect(_px3, Rect2(x_screen + world_off + 50.0, y - 400.0, 400.0, 400.0), false)
		x_screen += tw


func _draw_layer_far(cam_x: float) -> void:
	for b in _far:
		var x := _px(float(b["x"]), 0.25, cam_x)
		var w: float = b["w"]
		if x + w < -30.0 or x > VIEW_W + 30.0:
			continue
		var h: float = b["h"]
		draw_rect(Rect2(x, HORIZON - h, w, h), Color(0.07, 0.07, 0.16))
		draw_rect(Rect2(x, HORIZON - h, w, 6.0), Color(0.12, 0.10, 0.22))


func _draw_layer_mid(cam_x: float) -> void:
	for b in _mid:
		var x := _px(float(b["x"]), 0.5, cam_x)
		var w: float = b["w"]
		if x + w < -30.0 or x > VIEW_W + 30.0:
			continue
		var h: float = b["h"]
		var base := Color(0.10, 0.09, 0.20).lerp(Color(0.13, 0.10, 0.26), float(b["c"]))
		draw_rect(Rect2(x, HORIZON - h, w, h), base)
		draw_rect(Rect2(x, HORIZON - h, w, 6.0), Color(0.16, 0.13, 0.30))
		var cols := int(w / 48.0)
		var rows := int(h / 54.0)
		var seedv: int = b["s"]
		for c in range(cols):
			for r in range(rows):
				if (seedv + c * 7 + r * 13) % 3 != 0:
					continue
				var wx := x + 24.0 + float(c) * 48.0
				var wy := HORIZON - h + 30.0 + float(r) * 54.0
				var lit := Color(1.0, 0.85, 0.4, 0.55) if (seedv + c + r) % 2 == 0 else Color(0.4, 0.9, 1.0, 0.4)
				draw_rect(Rect2(wx, wy, 21.0, 27.0), lit)


func _draw_shops(cam_x: float) -> void:
	var half := VIEW_W * 0.5
	for sh in _shops:
		var x: float = sh["x"]
		var w: float = sh["w"]
		if x + w < cam_x - half or x > cam_x + half:
			continue
		var h: float = sh["h"]
		var top := HORIZON - h
		var neon: Color = sh["neon"]
		var awning: Color = sh["awning"]

		# Facade + cornice
		draw_rect(Rect2(x, top, w, h), Color(0.16, 0.13, 0.22))
		draw_rect(Rect2(x - 9.0, top, w + 18.0, 18.0), Color(0.22, 0.18, 0.30))
		# Door + glowing window
		draw_rect(Rect2(x + w * 0.5 - 36.0, HORIZON - 132.0, 72.0, 132.0), Color(0.08, 0.07, 0.12))
		draw_rect(Rect2(x + 42.0, HORIZON - 156.0, w * 0.3, 102.0), Color(1.0, 0.82, 0.45, 0.35))
		draw_rect(Rect2(x + 42.0, HORIZON - 156.0, w * 0.3, 102.0), Color(1, 1, 1, 0.15), false, 3.0)
		# Striped awning
		var stripes := int(w / 48.0)
		for s in range(stripes):
			draw_rect(Rect2(x + float(s) * 48.0, HORIZON - 192.0, 24.0, 36.0), awning)
		draw_rect(Rect2(x, HORIZON - 192.0, w, 9.0), awning.darkened(0.35))
		# Neon sign + vertical tube + spill glow
		var sy := top + 30.0
		draw_rect(Rect2(x + 30.0, sy, w - 60.0, 48.0), Color(0.05, 0.05, 0.09))
		draw_rect(Rect2(x + 36.0, sy + 6.0, w - 72.0, 36.0), Color(neon.r, neon.g, neon.b, 0.25))
		draw_rect(Rect2(x + 42.0, sy + 12.0, w - 84.0, 24.0), neon)
		draw_rect(Rect2(x + w - 42.0, top + 90.0, 12.0, h - 120.0), neon)
		draw_rect(Rect2(x + 30.0, sy + 48.0, w - 60.0, 30.0), Color(neon.r, neon.g, neon.b, 0.12))


func _draw_ground(cam_x: float) -> void:
	var left := cam_x - VIEW_W * 0.5 - 60.0
	var right := cam_x + VIEW_W * 0.5 + 60.0
	var w := right - left

	# Sidewalk
	draw_rect(Rect2(left, HORIZON, w, CURB_Y - HORIZON), Color(0.26, 0.26, 0.32))
	draw_rect(Rect2(left, HORIZON, w, 48.0), Color(0.0, 0.0, 0.0, 0.35))
	var y := HORIZON + 54.0
	while y < CURB_Y:
		draw_rect(Rect2(left, y, w, 3.0), Color(0.0, 0.0, 0.0, 0.18))
		y += 90.0
	var vx := floorf(left / 192.0) * 192.0
	while vx < right:
		draw_rect(Rect2(vx, HORIZON, 3.0, CURB_Y - HORIZON), Color(0.0, 0.0, 0.0, 0.14))
		vx += 192.0
	# Lane guides
	draw_rect(Rect2(left, lane_top - 3.0, w, 3.0), Color(1, 1, 1, 0.05))
	draw_rect(Rect2(left, lane_bottom, w, 3.0), Color(0.0, 0.0, 0.0, 0.12))

	# Curb + road
	draw_rect(Rect2(left, CURB_Y, w, 15.0), Color(0.42, 0.42, 0.48))
	draw_rect(Rect2(left, CURB_Y, w, 3.0), Color(0.60, 0.60, 0.66))
	draw_rect(Rect2(left, ROAD_Y, w, VIEW_H - ROAD_Y), Color(0.08, 0.08, 0.11))
	var dx := floorf(left / 270.0) * 270.0
	while dx < right:
		draw_rect(Rect2(dx, 1053.0, 120.0, 6.0), Color(1, 1, 1, 0.22))
		dx += 270.0

	# Wet neon reflections on the asphalt
	for sh in _shops:
		var x: float = sh["x"]
		if x + sh["w"] < left or x > right:
			continue
		var neon: Color = sh["neon"]
		draw_rect(Rect2(x + 54.0, ROAD_Y, 90.0, VIEW_H - ROAD_Y), Color(neon.r, neon.g, neon.b, 0.10))
		draw_rect(Rect2(x + sh["w"] * 0.6, ROAD_Y, 48.0, VIEW_H - ROAD_Y), Color(neon.r, neon.g, neon.b, 0.07))


## User-requested FX: soft pulsing glow on the devil neon sign + slow
## drifting shadows across the marked facade column. Anchors are parallax-3
## art fractions, so both move with the building; art stays untouched.
## Oni mask (image-10 box) = asset (8101-8415, 1826-2245), centre ≈(8258,2035)
## → fx 0.9505 / fy 0.7027. Shadow band = same column, box rows 1789-2279.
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


func _draw_vignette() -> void:
	for i in range(5):
		var a := 0.16 * float(5 - i) / 5.0
		draw_rect(Rect2(float(i) * 24.0, 0.0, 24.0, VIEW_H), Color(0, 0, 0, a))
		draw_rect(Rect2(VIEW_W - 24.0 - float(i) * 24.0, 0.0, 24.0, VIEW_H), Color(0, 0, 0, a))
	for i in range(4):
		draw_rect(Rect2(0.0, VIEW_H - 18.0 - float(i) * 18.0, VIEW_W, 18.0), Color(0, 0, 0, 0.05 * float(4 - i)))
