extends Node2D
## Procedural placeholder fighter art: a blocky brawler drawn with
## primitive shapes. Swap this out for real sprite sheets later —
## the Fighter only pushes pose fields into it.

var fighter
var kind := "thug"
var size_mult := 1.0
var facing := 1
var moving := false
var hurt := false
var attacking := false
var attack_active := false
var attack_progress := 0.0
var attack_name := ""
var airborne := false
var flash := false
var anim_time := 0.0


func _palette() -> Dictionary:
	match kind:
		"player":
			return {
				"jacket": Color("#2f6df6"), "pants": Color("#1b2a55"),
				"skin": Color("#e8b88a"), "hair": Color("#241a12"),
				"shoe": Color("#101018"), "band": Color("#ff3355"),
			}
		"bruiser":
			return {
				"jacket": Color("#7a3fd0"), "pants": Color("#2c2138"),
				"skin": Color("#c98a5e"), "hair": Color("#16161c"),
				"shoe": Color("#101018"), "band": Color("#16161c"),
			}
		_:
			return {
				"jacket": Color("#2f9e5a"), "pants": Color("#233026"),
				"skin": Color("#d9a06b"), "hair": Color("#1c1c22"),
				"shoe": Color("#101018"), "band": Color("#1c1c22"),
			}


func _draw() -> void:
	if fighter == null:
		return
	var pal := _palette()
	var f := float(facing)
	var lean := -4.0 * f if hurt else 0.0

	# Shadow (stays planted while the body rises with a jump).
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.38))
	draw_circle(Vector2.ZERO, 11.0, Color(0.0, 0.0, 0.0, 0.35))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var hip_y := -13.0
	var shoulder_y := -29.0
	var arm_y := shoulder_y + 3.0
	var walk_phase := anim_time * 11.0
	var swing := sin(walk_phase) if moving else 0.0
	var breathe := sin(anim_time * 3.0) * 0.6

	# --- legs ---
	if airborne and attack_name == "kick":
		_draw_limb(
			Vector2(lean, hip_y),
			Vector2(f * 19.0 + lean, hip_y + 3.0),
			6.0, pal["pants"], pal["shoe"]
		)
		_draw_limb(
			Vector2(lean, hip_y),
			Vector2(-f * 7.0 + lean, hip_y + 8.0),
			5.0, pal["pants"], pal["shoe"]
		)
	elif airborne:
		_draw_limb(Vector2(-3.0 + lean, hip_y), Vector2(-7.0 + lean, hip_y + 7.0), 5.0, pal["pants"], pal["shoe"])
		_draw_limb(Vector2(3.0 + lean, hip_y), Vector2(8.0 + lean, hip_y + 5.0), 5.0, pal["pants"], pal["shoe"])
	else:
		var leg_swing := swing * 5.0 * f
		_draw_limb(Vector2(-3.0 + lean, hip_y), Vector2(-3.0 + leg_swing + lean, 0.0), 5.0, pal["pants"], pal["shoe"])
		_draw_limb(Vector2(3.0 + lean, hip_y), Vector2(3.0 - leg_swing + lean, 0.0), 5.0, pal["pants"], pal["shoe"])

	# --- torso ---
	var tw := 15.0
	draw_rect(Rect2(-tw * 0.5 + lean, shoulder_y + breathe * 0.3, tw, hip_y - shoulder_y + 4.0), pal["jacket"])
	draw_rect(Rect2(-1.0 + lean, shoulder_y + breathe * 0.3, 2.0, hip_y - shoulder_y + 4.0), pal["jacket"].darkened(0.4))
	draw_rect(Rect2(-tw * 0.5 + lean, hip_y - 2.0, tw, 3.0), Color(0.1, 0.1, 0.12))

	# --- head ---
	var head_y := shoulder_y - 7.0 + breathe * 0.5
	draw_circle(Vector2(lean, head_y - 1.5), 7.5, pal["hair"])
	draw_circle(Vector2(lean, head_y + 1.5), 6.5, pal["skin"])
	if kind == "player":
		draw_rect(Rect2(lean - 7.0, head_y - 3.0, 14.0, 3.0), pal["band"])
	draw_rect(Rect2(lean + 2.0 * f - 1.0, head_y, 2.0, 2.0), Color(0.1, 0.1, 0.12))

	# --- arms ---
	if attacking and attack_name == "special":
		# Spinning special: both arms flung out, motion arc.
		var spin := attack_progress * TAU * 2.0
		_draw_limb(
			Vector2(lean, arm_y),
			Vector2(cos(spin) * 17.0 + lean, arm_y + sin(spin) * 6.0),
			5.0, pal["jacket"], pal["skin"]
		)
		_draw_limb(
			Vector2(lean, arm_y),
			Vector2(cos(spin + PI) * 17.0 + lean, arm_y + sin(spin + PI) * 6.0),
			5.0, pal["jacket"], pal["skin"]
		)
		draw_arc(Vector2(lean, arm_y), 17.0, spin - 1.2, spin, 10, Color(1, 1, 1, 0.35), 2.0)
	elif attacking:
		var p := clampf(attack_progress, 0.0, 1.0)
		var ext := sin(p * PI)
		_draw_limb(
			Vector2(4.0 * f + lean, arm_y),
			Vector2((6.0 + 20.0 * ext) * f + lean, arm_y + 2.0 - 4.0 * ext),
			5.0, pal["jacket"], pal["skin"]
		)
		_draw_limb(
			Vector2(-4.0 * f + lean, arm_y),
			Vector2(-6.0 * f + lean, arm_y + 8.0),
			5.0, pal["jacket"], pal["skin"]
		)
	elif hurt:
		_draw_limb(Vector2(4.0 * f + lean, arm_y), Vector2(10.0 * f + lean, arm_y - 6.0), 5.0, pal["jacket"], pal["skin"])
		_draw_limb(Vector2(-4.0 * f + lean, arm_y), Vector2(-8.0 * f + lean, arm_y - 4.0), 5.0, pal["jacket"], pal["skin"])
	else:
		var arm_swing := swing * 4.0 * f if moving else 0.0
		_draw_limb(
			Vector2(5.0 * f + lean, arm_y),
			Vector2(6.0 * f + arm_swing + lean, arm_y + 13.0),
			5.0, pal["jacket"], pal["skin"]
		)
		_draw_limb(
			Vector2(-5.0 * f + lean, arm_y),
			Vector2(-6.0 * f - arm_swing + lean, arm_y + 13.0),
			5.0, pal["jacket"], pal["skin"]
		)

	# Hit flash.
	if flash:
		draw_rect(Rect2(-9.0, -44.0, 18.0, 44.0), Color(1.0, 1.0, 1.0, 0.55))


func _draw_limb(from: Vector2, to: Vector2, width: float, col: Color, tip: Color) -> void:
	draw_line(from, to, col, width)
	draw_circle(to, width * 0.55, tip)
