extends Node2D
## Night-street stage drawn procedurally: gradient sky, parallax skylines,
## neon shopfronts, sidewalk with paving, wet asphalt reflections, vignette.

var camera: Camera2D
var lane_top := 215.0
var lane_bottom := 322.0
var stage_width := 2400

const HORIZON := 205.0
const CURB_Y := 336.0
const ROAD_Y := 341.0
const NEON_COLORS := [
	Color("#ff2e88"), Color("#2ee6ff"), Color("#ffd93b"),
	Color("#b64cff"), Color("#3dff91"),
]

var _rng := RandomNumberGenerator.new()
var _stars: Array = []
var _far: Array = []
var _mid: Array = []
var _shops: Array = []


func _ready() -> void:
	_rng.seed = 20261205

	for i in range(90):
		_stars.append({
			"x": _rng.randf_range(-900.0, 3800.0),
			"y": _rng.randf_range(3.0, 95.0),
			"b": _rng.randf_range(0.25, 0.95),
			"p": _rng.randf_range(0.0, TAU),
		})

	var x := -700.0
	while x < 4400.0:
		var w := _rng.randf_range(60.0, 130.0)
		_far.append({"x": x, "w": w, "h": _rng.randf_range(45.0, 120.0), "s": _rng.randi() % 997})
		x += w + _rng.randf_range(6.0, 40.0)

	x = -500.0
	while x < 3800.0:
		var w2 := _rng.randf_range(80.0, 170.0)
		_mid.append({
			"x": x, "w": w2, "h": _rng.randf_range(60.0, 140.0),
			"s": _rng.randi() % 997, "c": _rng.randf(),
		})
		x += w2 + _rng.randf_range(4.0, 30.0)

	x = -300.0
	while x < 3100.0:
		var w3 := _rng.randf_range(150.0, 220.0)
		_shops.append({
			"x": x, "w": w3, "h": _rng.randf_range(62.0, 88.0),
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
	var cam_x := 320.0
	if camera != null:
		cam_x = camera.get_screen_center_position().x
	_draw_sky(cam_x)
	_draw_stars(cam_x)
	_draw_layer_far(cam_x)
	_draw_layer_mid(cam_x)
	_draw_shops(cam_x)
	_draw_ground(cam_x)
	_draw_vignette()


func _draw_sky(cam_x: float) -> void:
	var left := cam_x - 340.0
	var top_c := Color("#06060f")
	var bot_c := Color("#2a1046")
	var bands := 16
	for i in range(bands):
		var t0 := float(i) / float(bands)
		var col := top_c.lerp(bot_c, t0)
		if i >= bands - 4:
			col = col.lerp(Color("#5e1f6e"), (t0 - 0.75) * 3.0)
		draw_rect(Rect2(left, HORIZON * t0, 680.0, HORIZON / float(bands) + 1.0), col)


func _draw_stars(cam_x: float) -> void:
	var tw := Time.get_ticks_msec() * 0.001
	for s in _stars:
		var x := _px(float(s["x"]), 0.06, cam_x)
		if x < -20.0 or x > 660.0:
			continue
		var b: float = float(s["b"]) * (0.7 + 0.3 * sin(tw * 2.0 + float(s["p"])))
		draw_rect(Rect2(x, float(s["y"]), 2.0, 2.0), Color(1.0, 1.0, 1.0, b))


func _draw_layer_far(cam_x: float) -> void:
	for b in _far:
		var x := _px(float(b["x"]), 0.25, cam_x)
		var w: float = b["w"]
		if x + w < -10.0 or x > 650.0:
			continue
		var h: float = b["h"]
		draw_rect(Rect2(x, HORIZON - h, w, h), Color(0.07, 0.07, 0.16))
		draw_rect(Rect2(x, HORIZON - h, w, 2.0), Color(0.12, 0.10, 0.22))


func _draw_layer_mid(cam_x: float) -> void:
	for b in _mid:
		var x := _px(float(b["x"]), 0.5, cam_x)
		var w: float = b["w"]
		if x + w < -10.0 or x > 650.0:
			continue
		var h: float = b["h"]
		var base := Color(0.10, 0.09, 0.20).lerp(Color(0.13, 0.10, 0.26), float(b["c"]))
		draw_rect(Rect2(x, HORIZON - h, w, h), base)
		draw_rect(Rect2(x, HORIZON - h, w, 2.0), Color(0.16, 0.13, 0.30))
		var cols := int(w / 16.0)
		var rows := int(h / 18.0)
		var seedv: int = b["s"]
		for c in range(cols):
			for r in range(rows):
				if (seedv + c * 7 + r * 13) % 3 != 0:
					continue
				var wx := x + 8.0 + float(c) * 16.0
				var wy := HORIZON - h + 10.0 + float(r) * 18.0
				var lit := Color(1.0, 0.85, 0.4, 0.55) if (seedv + c + r) % 2 == 0 else Color(0.4, 0.9, 1.0, 0.4)
				draw_rect(Rect2(wx, wy, 7.0, 9.0), lit)


func _draw_shops(cam_x: float) -> void:
	for sh in _shops:
		var x: float = sh["x"]
		var w: float = sh["w"]
		if x + w < cam_x - 350.0 or x > cam_x + 350.0:
			continue
		var h: float = sh["h"]
		var top := HORIZON - h
		var neon: Color = sh["neon"]
		var awning: Color = sh["awning"]

		# Facade + cornice
		draw_rect(Rect2(x, top, w, h), Color(0.16, 0.13, 0.22))
		draw_rect(Rect2(x - 3.0, top, w + 6.0, 6.0), Color(0.22, 0.18, 0.30))
		# Door + glowing window
		draw_rect(Rect2(x + w * 0.5 - 12.0, HORIZON - 44.0, 24.0, 44.0), Color(0.08, 0.07, 0.12))
		draw_rect(Rect2(x + 14.0, HORIZON - 52.0, w * 0.3, 34.0), Color(1.0, 0.82, 0.45, 0.35))
		draw_rect(Rect2(x + 14.0, HORIZON - 52.0, w * 0.3, 34.0), Color(1, 1, 1, 0.15), false, 1.0)
		# Striped awning
		var stripes := int(w / 16.0)
		for s in range(stripes):
			draw_rect(Rect2(x + float(s) * 16.0, HORIZON - 64.0, 8.0, 12.0), awning)
		draw_rect(Rect2(x, HORIZON - 64.0, w, 3.0), awning.darkened(0.35))
		# Neon sign + vertical tube + spill glow
		var sy := top + 10.0
		draw_rect(Rect2(x + 10.0, sy, w - 20.0, 16.0), Color(0.05, 0.05, 0.09))
		draw_rect(Rect2(x + 12.0, sy + 2.0, w - 24.0, 12.0), Color(neon.r, neon.g, neon.b, 0.25))
		draw_rect(Rect2(x + 14.0, sy + 4.0, w - 28.0, 8.0), neon)
		draw_rect(Rect2(x + w - 14.0, top + 30.0, 4.0, h - 40.0), neon)
		draw_rect(Rect2(x + 10.0, sy + 16.0, w - 20.0, 10.0), Color(neon.r, neon.g, neon.b, 0.12))


func _draw_ground(cam_x: float) -> void:
	var left := cam_x - 350.0
	var right := cam_x + 350.0
	var w := right - left

	# Sidewalk
	draw_rect(Rect2(left, HORIZON, w, CURB_Y - HORIZON), Color(0.26, 0.26, 0.32))
	draw_rect(Rect2(left, HORIZON, w, 16.0), Color(0.0, 0.0, 0.0, 0.35))
	var y := HORIZON + 18.0
	while y < CURB_Y:
		draw_rect(Rect2(left, y, w, 1.0), Color(0.0, 0.0, 0.0, 0.18))
		y += 30.0
	var vx := floorf(left / 64.0) * 64.0
	while vx < right:
		draw_rect(Rect2(vx, HORIZON, 1.0, CURB_Y - HORIZON), Color(0.0, 0.0, 0.0, 0.14))
		vx += 64.0
	# Lane guides
	draw_rect(Rect2(left, lane_top - 1.0, w, 1.0), Color(1, 1, 1, 0.05))
	draw_rect(Rect2(left, lane_bottom, w, 1.0), Color(0.0, 0.0, 0.0, 0.12))

	# Curb + road
	draw_rect(Rect2(left, CURB_Y, w, 5.0), Color(0.42, 0.42, 0.48))
	draw_rect(Rect2(left, CURB_Y, w, 1.0), Color(0.60, 0.60, 0.66))
	draw_rect(Rect2(left, ROAD_Y, w, 360.0 - ROAD_Y), Color(0.08, 0.08, 0.11))
	var dx := floorf(left / 90.0) * 90.0
	while dx < right:
		draw_rect(Rect2(dx, 351.0, 40.0, 2.0), Color(1, 1, 1, 0.22))
		dx += 90.0

	# Wet neon reflections on the asphalt
	for sh in _shops:
		var x: float = sh["x"]
		if x + sh["w"] < left or x > right:
			continue
		var neon: Color = sh["neon"]
		draw_rect(Rect2(x + 18.0, ROAD_Y, 30.0, 360.0 - ROAD_Y), Color(neon.r, neon.g, neon.b, 0.10))
		draw_rect(Rect2(x + sh["w"] * 0.6, ROAD_Y, 16.0, 360.0 - ROAD_Y), Color(neon.r, neon.g, neon.b, 0.07))


func _draw_vignette() -> void:
	for i in range(5):
		var a := 0.16 * float(5 - i) / 5.0
		draw_rect(Rect2(float(i) * 8.0, 0.0, 8.0, 360.0), Color(0, 0, 0, a))
		draw_rect(Rect2(640.0 - 8.0 - float(i) * 8.0, 0.0, 8.0, 360.0), Color(0, 0, 0, a))
	for i in range(4):
		draw_rect(Rect2(0.0, 360.0 - 6.0 - float(i) * 6.0, 640.0, 6.0), Color(0, 0, 0, 0.05 * float(4 - i)))
