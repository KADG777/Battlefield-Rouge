shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform float proximity_fade_distance : hint_range(0.05, 1.0) = 0.22;
uniform float energy : hint_range(0.2, 6.0) = 3.2;

varying vec4 v_color;
varying float v_life;

void vertex() {
	v_color = COLOR;
	v_life = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);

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
	vec2 d = (UV - 0.5) * 2.0;
	vec2 stretched = vec2(d.x * 1.38, d.y);
	float r = length(stretched);
	if (r >= 1.0) {
		discard;
	}
	float core = exp(-r * r * 6.4);
	float halo = pow(1.0 - r, 2.3) * 0.65;
	float spark = (core + halo) * v_color.a;

	float raw_depth = texture(depth_tex, SCREEN_UV).x;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
	vec4 view_scene = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_scene.xyz /= view_scene.w;
	float scene_depth = -view_scene.z;
	float frag_depth = -VERTEX.z;
	float soft_fade = (raw_depth <= 0.000001)
		? 1.0
		: smoothstep(0.0, proximity_fade_distance, max(0.0, scene_depth - frag_depth));

	ALBEDO = v_color.rgb * spark * energy * soft_fade;
	ALPHA = clamp(spark * soft_fade, 0.0, 1.0);
}
