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
# --- background FX (phases A/B; all code-generated, no asset changes) ---
var _t := 0.0             # shared clock (s) for every FX below
var _p2_flick := 1.0      # parallax 2 flicker dip (shared layer -> glows)
# cached layer geometry, set while the layer draws, reused by the FX draws:
var _s2 := 0.0
var _tw2 := 0.0
var _y2 := 0.0
var _th2 := 0.0
var _s3 := 0.0
var _tw3 := 0.0
var _y3 := 0.0
var _th3 := 0.0
var _y3_bot := 0.0        # screen y of p3 content bottom (reflection band)
var _glow_tex: GradientTexture2D    # soft radial blob (glows + road sweep)
var _streak_tex: GradientTexture2D  # vertical fade (wet-street reflections)
# Neon glow anchors: [layer, art_fx, art_fy, w, h, r, g, b, alpha, phase]
const GLOWS := [
	[2, 0.504, 0.591, 300.0, 340.0, 0.60, 0.80, 1.00, 0.22, 0.0],  # billboard screens
	[2, 0.580, 0.500, 140.0, 200.0, 1.00, 0.70, 0.30, 0.30, 1.7],  # HOTEL sign
	[2, 0.855, 0.557, 200.0, 220.0, 1.00, 0.40, 0.90, 0.30, 3.1],  # KAZE sign
	[3, 0.041, 0.584, 260.0, 140.0, 0.30, 0.90, 1.00, 0.35, 0.8],  # TECH 1
	[3, 0.137, 0.584, 260.0, 140.0, 0.30, 0.90, 1.00, 0.35, 2.2],  # TECH 2
	[3, 0.309, 0.584, 220.0, 130.0, 1.00, 0.30, 0.15, 0.35, 4.0],  # ramen sign
	[3, 0.480, 0.699, 340.0, 200.0, 1.00, 0.30, 0.90, 0.30, 1.2],  # fashion store
	[3, 0.614, 0.578, 170.0, 160.0, 1.00, 0.35, 0.75, 0.38, 5.0],  # oni neon
	[3, 0.743, 0.700, 240.0, 170.0, 1.00, 0.40, 0.85, 0.32, 2.7],  # bar neon
	[3, 0.967, 0.744, 170.0, 160.0, 1.00, 0.40, 0.70, 0.35, 0.4],  # devil mask
]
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

	# FX textures: generated at runtime (no files added, no assets touched).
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
	_streak_tex = GradientTexture2D.new()
	var streak_gr := Gradient.new()
	streak_gr.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)])
	streak_gr.offsets = PackedFloat32Array([0.0, 1.0])
	_streak_tex.gradient = streak_gr
	_streak_tex.fill = GradientTexture2D.FILL_LINEAR
	_streak_tex.fill_from = Vector2(0.5, 0.0)
	_streak_tex.fill_to = Vector2(0.5, 1.0)
	_streak_tex.width = 64
	_streak_tex.height = 128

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
	_t = Time.get_ticks_msec() * 0.001
	#_draw_sky(cam_x)
	_draw_parallax1(cam_x)
	_draw_parallax2(cam_x)
	_draw_parallax3(cam_x)
	_draw_neon_glows(cam_x)
	_draw_reflections(cam_x)
	_draw_parallax4(cam_x)
	_draw_road_sweep()
	#_draw_layer_far(cam_x)
	#_draw_layer_mid(cam_x)
	#_draw_shops(cam_x)
	#_draw_ground(cam_x)
	_draw_vignette()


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
	# A1: skyline "breathing" — brightness pulse only (no resample, no shimmer).
	var breath := 1.0 + 0.03 * sin(_t * TAU / 7.0)
	var mod1 := Color(breath, breath, breath, 1.0)
	var x_screen := -scroll - tw
	while x_screen < VIEW_W + tw:
		draw_texture_rect(_px1, Rect2(x_screen + world_off, y, tw, th), false, mod1)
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
	# A2: neon "hum" (slow sine) + rare deterministic flicker dips; the dip
	# factor is shared with this layer's glow overlays via _p2_flick.
	var hum := 1.0 + 0.04 * sin(_t * TAU / 6.0)
	var slot := int(floor(_t / 0.65))
	_p2_flick = 1.0
	if hash(slot * 7919) % 100 < 5 and _t - float(slot) * 0.65 < 0.12:
		_p2_flick = 0.55
	hum *= _p2_flick
	var mod2 := Color(hum, hum, hum, 1.0)
	_s2 = scroll
	_tw2 = tw
	_y2 = y
	_th2 = th
	var x_screen := -scroll - tw
	while x_screen < VIEW_W + tw:
		draw_texture_rect(_px2, Rect2(x_screen + world_off, y, tw, th), false, mod2)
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
	_y3_bot = y + 2611.0 * (th / 2896.0)              # content bottom row (reflection band)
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


## B5: soft glow blobs over the art's own neon signs. Anchors are art
## fractions, so they track their layer's scroll/zoom exactly. Pulses with
## a per-sign phase; p2 glows also inherit the layer's flicker dip.
func _draw_neon_glows(cam_x: float) -> void:
	if _glow_tex == null:
		return
	var world_off := cam_x - VIEW_W * 0.5
	for g in GLOWS:
		var layer := int(g[0])
		var tw: float
		var scroll: float
		var y_draw: float
		var th: float
		var asset_h: float
		var flick := 1.0
		if layer == 2:
			if _tw2 <= 0.0:
				continue
			tw = _tw2
			scroll = _s2
			y_draw = _y2
			th = _th2
			asset_h = 724.0
			flick = _p2_flick
		else:
			if _tw3 <= 0.0:
				continue
			tw = _tw3
			scroll = _s3
			y_draw = _y3
			th = _th3
			asset_h = 2896.0
		var pulse := 0.82 + 0.18 * sin(_t * TAU / 3.4 + float(g[9]))
		var a: float = float(g[8]) * pulse * flick
		if a <= 0.01:
			continue
		var w: float = float(g[3])
		var h: float = float(g[4])
		var cy := y_draw + float(g[2]) * (th / asset_h)
		var cx := fmod(world_off - scroll + float(g[1]) * tw, tw)
		if cx < 0.0:
			cx += tw
		var col := Color(float(g[5]), float(g[6]), float(g[7]), a)
		for k in range(-1, 2):
			var x := cx + float(k) * tw
			if x + w * 0.5 < 0.0 or x - w * 0.5 > float(VIEW_W):
				continue
			draw_texture_rect(_glow_tex, Rect2(x - w * 0.5, cy - h * 0.5, w, h), false, col)


## B6: wet-street reflection streaks under every parallax-3 glow — same x
## anchors, same pulse, fading down p3's bottom band (above the road layer).
func _draw_reflections(cam_x: float) -> void:
	if _streak_tex == null or _tw3 <= 0.0:
		return
	var world_off := cam_x - VIEW_W * 0.5
	var band_h := 170.0
	var top := _y3_bot - band_h
	for g in GLOWS:
		if int(g[0]) != 3:
			continue
		var pulse := 0.82 + 0.18 * sin(_t * TAU / 3.4 + float(g[9]))
		var a: float = float(g[8]) * pulse * 0.55
		if a <= 0.01:
			continue
		var w: float = float(g[3]) * 0.7
		var cx := fmod(world_off - _s3 + float(g[1]) * _tw3, _tw3)
		if cx < 0.0:
			cx += _tw3
		var col := Color(float(g[5]), float(g[6]), float(g[7]), a)
		for k in range(-1, 2):
			var x := cx + float(k) * _tw3
			if x + w * 0.5 < 0.0 or x - w * 0.5 > float(VIEW_W):
				continue
			draw_texture_rect(_streak_tex, Rect2(x - w * 0.5, top, w, band_h), false, col)


## B7: headlight sweep — a soft warm streak glides across the road band
## every 15 s (1.4 s pass, sine fade in/out). Screen-space, clipped to y.
func _draw_road_sweep() -> void:
	if _glow_tex == null:
		return
	var cyc := fmod(_t, 15.0)
	if cyc >= 1.4:
		return
	var p := cyc / 1.4
	var x := lerpf(-460.0, float(VIEW_W) + 460.0, p)
	var a := 0.30 * sin(p * PI)
	if a <= 0.0:
		return
	draw_texture_rect(_glow_tex, Rect2(x - 260.0, 950.0, 520.0, 90.0), false,
			Color(1.0, 0.95, 0.85, a))


## A3: vignette (was commented out) with a slow breathing strength.
func _draw_vignette() -> void:
	var k := 0.85 + 0.15 * sin(_t * TAU / 8.0)
	for i in range(5):
		var a := 0.16 * k * float(5 - i) / 5.0
		draw_rect(Rect2(float(i) * 24.0, 0.0, 24.0, VIEW_H), Color(0, 0, 0, a))
		draw_rect(Rect2(VIEW_W - 24.0 - float(i) * 24.0, 0.0, 24.0, VIEW_H), Color(0, 0, 0, a))
	for i in range(4):
		draw_rect(Rect2(0.0, VIEW_H - 18.0 - float(i) * 18.0, VIEW_W, 18.0),
				Color(0, 0, 0, 0.05 * k * float(4 - i)))
