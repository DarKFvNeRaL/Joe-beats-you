shader_type canvas_item;
// 2.5D fighter shading for Joe's sprite frames.
//
// The sprite's own luminance acts as a height field: a Sobel-ish tap
// builds pseudo-normals, which drive
//   - half-Lambert diffuse   (volume / "3D look"),
//   - Blinn-Phong specular   (the light's reflection / gloss),
//   - a cool sky bounce      (upward slopes pick up blue),
//   - a cool silhouette rim  (alpha transition band),
// so flat comic art reads with depth without touching the texture.
//
// The key light lives in SCREEN space: `facing` (+1/-1, pushed from
// fighter_art.gd next to flip_h) negates normal.x when the sprite is
// mirrored, so the light does not swap sides when Joe turns around.
//
// All amounts are uniforms — tune the look without touching code.

uniform vec2 light_dir = vec2(-0.5, -0.85);      // screen space, y+
uniform float diffuse_amt : hint_range(0.0, 1.0) = 0.28;
uniform float specular_amt : hint_range(0.0, 1.0) = 0.032;
uniform float shininess : hint_range(4.0, 128.0) = 12.0;
uniform float rim_amt : hint_range(0.0, 1.0) = 0.04;
uniform float normal_strength : hint_range(0.0, 4.0) = 0.92;
uniform float sky_tint : hint_range(0.0, 1.0) = 0.144;
uniform float contrast : hint_range(0.8, 1.4) = 1.012;
uniform float facing = 1.0;

// Sprite stacking: darkened copies of the sprite offset toward its
// back (texture left = the art's back, constant under flip_h) build an
// extruded "thickness" wall behind the fighter.
uniform int stack_layers : hint_range(0, 8) = 3;
uniform float stack_shade : hint_range(0.0, 0.5) = 0.12;
uniform float stack_fade : hint_range(0.0, 0.5) = 0.15;

// Idle breathing, upper body only: fragments above the hip line sample
// with a small vertical offset (px, pushed by fighter_art only while
// idle) so the fists/head/torso move while the legs, feet and the
// baked floor shadow stay planted — a whole-sprite bob reads as
// levitation because the shadow floats with the body.
uniform float idle_bob = 0.0;
uniform float idle_hip = 0.575;

varying vec4 v_modulate;

void vertex() {
	// Pure modulate (modulate x self_modulate), no texture yet —
	// fragment-stage COLOR already has the texture multiplied in.
	v_modulate = COLOR;
}

float lum_of(vec4 c) {
	return dot(c.rgb, vec3(0.299, 0.587, 0.114)) * c.a;
}

void fragment() {
	// Upper-body idle displacement (see idle_bob/idle_hip).
	float dy = (idle_bob != 0.0 && UV.y < idle_hip)
		? idle_bob * TEXTURE_PIXEL_SIZE.y : 0.0;
	vec2 uv = UV + vec2(0.0, dy);

	vec4 tex = texture(TEXTURE, uv);
	vec2 e = TEXTURE_PIXEL_SIZE;

	float hR = lum_of(texture(TEXTURE, uv + vec2(e.x, 0.0)));
	float hL = lum_of(texture(TEXTURE, uv - vec2(e.x, 0.0)));
	float hD = lum_of(texture(TEXTURE, uv + vec2(0.0, e.y)));
	float hU = lum_of(texture(TEXTURE, uv - vec2(0.0, e.y)));

	// Pseudo-normal: brightness = height. Screen y grows downward,
	// so (hU - hD) points "up" the brightness slope.
	vec3 n = normalize(vec3(
		(hL - hR) * normal_strength * facing,
		(hU - hD) * normal_strength,
		1.0));

	vec3 L = normalize(vec3(light_dir, 0.6));
	float half_lambert = 0.55 + 0.45 * dot(n, L);
	float diff = mix(1.0, half_lambert, diffuse_amt);

	// Blinn specular — the key light's reflection.
	vec3 H = normalize(L + vec3(0.0, 0.0, 1.0));
	float spec = pow(max(dot(n, H), 0.0), shininess) * specular_amt;

	// Cool bounce on slopes facing up-screen.
	float sky = clamp(-n.y, 0.0, 1.0) * sky_tint;

	float a = tex.a;
	vec3 col = tex.rgb * diff;
	col = mix(col, col * vec3(0.88, 0.95, 1.12) + vec3(0.015, 0.03, 0.06), sky * a);
	col += vec3(0.95, 0.97, 1.0) * spec * a;

	// Cool rim along the silhouette (alpha transition band only).
	float edge = 4.0 * a * (1.0 - a);
	col += vec3(0.45, 0.62, 1.0) * edge * rim_amt * 0.5;

	col = (col - 0.5) * contrast + 0.5;
	col = clamp(col, 0.0, 1.0);

	// --- sprite stacking (premultiplied): main sprite first, then each
	// farther layer added UNDER the accumulated result, so the order is
	// main > layer1 > ... > layerN. Sampling UV + i px displaces the
	// content toward texture-left = the character's back. ---
	vec4 acc = vec4(col * a, a);
	for (int i = 1; i <= 8; i++) {
		if (i > stack_layers) {
			break;
		}
		vec2 suv = uv + vec2(float(i) * TEXTURE_PIXEL_SIZE.x, 0.0);
		if (suv.x > 1.0) {
			break;   // never clamp past the right edge (fist-at-edge frames)
		}
		vec4 s = texture(TEXTURE, suv);
		s.rgb *= max(1.0 - stack_shade * float(i), 0.0);
		s.a *= max(1.0 - stack_fade * float(i), 0.0);
		vec4 pm = vec4(s.rgb * s.a, s.a);
		acc = acc + pm * (1.0 - acc.a);
	}
	float oa = max(acc.a, 1e-4);
	COLOR = vec4(acc.rgb / oa, acc.a) * v_modulate;
}
