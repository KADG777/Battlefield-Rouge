shader_type spatial;
render_mode blend_premul_alpha, unshaded, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform float age = 0.0;
uniform float heat : hint_range(0.0, 1.0) = 0.55;
uniform float curl : hint_range(0.0, 1.0) = 0.0;
uniform float proximity_fade_distance : hint_range(0.05, 1.5) = 0.36;

varying float v_life;
varying float v_seed;
varying vec4 v_color;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.54;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	for (int i = 0; i < 3; i++) {
		v += amp * vnoise(p);
		p = rot * p * 2.08 + vec2(13.7, 7.3);
		amp *= 0.48;
	}
	return v;
}

// AGX-calibrated blackbody radiation ramp with rich ember-to-soot dynamic range.
vec3 blackbody_ramp(float t) {
	vec3 soot = vec3(0.025, 0.022, 0.026);
	vec3 dark_crimson = vec3(0.30, 0.022, 0.006);
	vec3 furnace_red = vec3(0.84, 0.11, 0.012);
	vec3 molten_amber = vec3(1.00, 0.40, 0.042);
	vec3 hot_gold = vec3(1.00, 0.78, 0.34);
	vec3 ivory_core = vec3(1.00, 0.95, 0.80);

	if (t < 0.22) {
		return mix(soot, dark_crimson, smoothstep(0.0, 0.22, t));
	} else if (t < 0.48) {
		return mix(dark_crimson, furnace_red, smoothstep(0.22, 0.48, t)) * 0.92;
	} else if (t < 0.74) {
		return mix(furnace_red, molten_amber, smoothstep(0.48, 0.74, t)) * 1.18;
	} else if (t < 0.90) {
		return mix(molten_amber, hot_gold, smoothstep(0.74, 0.90, t)) * 1.38;
	}
	return mix(hot_gold, ivory_core, smoothstep(0.90, 1.0, t)) * 1.55;
}

void vertex() {
	v_life = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	v_seed = INSTANCE_CUSTOM.z;
	v_color = COLOR;

	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	float sz = length(MODEL_MATRIX[2].xyz);
	float roll = INSTANCE_CUSTOM.x;
	float cr = cos(roll);
	float sr = sin(roll);

	mat4 bb = INV_VIEW_MATRIX;
	bb[3] = MODEL_MATRIX[3];
	mat4 rot_z = mat4(
		vec4(cr, sr, 0.0, 0.0),
		vec4(-sr, cr, 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0),
		vec4(0.0, 0.0, 0.0, 1.0)
	);
	mat4 scale_m = mat4(
		vec4(sx, 0.0, 0.0, 0.0),
		vec4(0.0, sy, 0.0, 0.0),
		vec4(0.0, 0.0, sz, 0.0),
		vec4(0.0, 0.0, 0.0, 1.0)
	);
	MODELVIEW_MATRIX = VIEW_MATRIX * bb * rot_z * scale_m;
}

void fragment() {
	float h = 1.0 - UV.y;
	float x = (UV.x - 0.5) * 2.0;

	// Tangential curl bend driven by Wrath's waist rotation.
	float lean = curl * 0.45 * h * h;
	vec2 p = vec2(x - lean, h);

	float t_flow = age * mix(1.4, 2.4, heat) + v_seed * 23.1;

	// Dual-layer fBm domain warping creates crisp licking flame tongues & wispy tips.
	vec2 q = vec2(
		fbm(p * vec2(2.3, 1.8) + vec2(v_seed * 6.7, -t_flow * 1.55)),
		fbm(p * vec2(2.5, 2.0) + vec2(3.9 + v_seed * 4.1, -t_flow * 2.05))
	);
	float n_main = fbm(p * vec2(3.4, 2.4) + (q - 0.5) * 2.05 + vec2(0.0, -t_flow * 2.6));
	float n_wisp = fbm(p * vec2(6.5, 4.8) + (q - 0.5) * 1.45 + vec2(2.3, -t_flow * 3.5));

	// Tapered jagged flame silhouette with soft root & curling apex.
	float half_width = mix(0.68, 0.09, pow(h, 0.78));
	float sway = (q.x - 0.5) * mix(0.24, 0.85, h);
	float radial = abs(p.x + sway) / max(half_width, 0.06);
	float base_fade = smoothstep(0.0, 0.16, h);
	float top_fade = 1.0 - smoothstep(0.56, 0.98, h);
	float envelope = (1.0 - smoothstep(0.20, 0.98, radial)) * base_fade * top_fade;

	// Progressive fluid erosion into dark smoky wisps across particle lifetime.
	float life_fade = smoothstep(0.0, 0.12, v_life) * (1.0 - smoothstep(0.45, 1.0, v_life));
	float raw_field = envelope * (0.38 + 0.98 * n_main + 0.34 * n_wisp) - v_life * 0.36;
	float mask = smoothstep(0.18, 0.52, raw_field) * life_fade * v_color.a;
	if (mask <= 0.003) {
		discard;
	}

	// True soft-particle proximity fade against scene depth (eliminates hard armor seams).
	float raw_depth = texture(depth_tex, SCREEN_UV).x;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
	vec4 view_scene = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_scene.xyz /= view_scene.w;
	float scene_depth = -view_scene.z;
	float frag_depth = -VERTEX.z;
	float soft_fade = (raw_depth <= 0.000001)
		? 1.0
		: smoothstep(0.0, proximity_fade_distance, max(0.0, scene_depth - frag_depth));

	// Tight incandescent core only near inner base; rapid transition through amber -> crimson -> dark soot.
	float inner_core = (1.0 - smoothstep(0.0, 0.65, radial)) * (1.0 - smoothstep(0.08, 0.62, h));
	float temp = clamp(
		(raw_field * 0.82 + inner_core * 0.58) * (1.0 - v_life * 0.68) * mix(0.76, 1.12, heat),
		0.0,
		1.0
	);
	vec3 rgb = blackbody_ramp(temp);

	// Calibrated premultiplied alpha prevents multi-particle whiteout while letting
	// outer/aged smoke wisps genuinely darken and frame the glowing inner flames.
	float soot_alpha = smoothstep(0.42, 0.06, temp) * 0.72;
	float fire_alpha = smoothstep(0.14, 0.78, temp) * 0.44;
	float out_alpha = clamp((soot_alpha + fire_alpha) * mask * soft_fade, 0.0, 0.94);
	vec3 premul_rgb = rgb * mask * soft_fade * mix(0.54, 0.76, heat);

	ALBEDO = premul_rgb;
	ALPHA = out_alpha;
}
