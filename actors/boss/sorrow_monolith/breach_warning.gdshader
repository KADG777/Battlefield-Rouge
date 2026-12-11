shader_type spatial;
render_mode blend_mix, depth_draw_never, unshaded, shadows_disabled, cull_disabled;

instance uniform float countdown : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float radius = length(p);
	if (radius > 1.0) {
		discard;
	}
	float ang = atan(p.y, p.x);
	float caustic = 0.5 + 0.5 * sin(ang * 10.0 + TIME * 3.8 + radius * 16.0) * cos(ang * 6.0 - TIME * 2.9 - radius * 12.0);
	float outer_rim = smoothstep(0.90, 0.955, radius) * (1.0 - smoothstep(0.975, 1.0, radius));
	float target_r = mix(0.08, 0.89, clamp(countdown, 0.0, 1.0));
	float inward = 1.0 - smoothstep(0.016, 0.042, abs(radius - target_r));
	float inner_caustic = (1.0 - smoothstep(0.94, 1.0, radius)) * smoothstep(0.15, 0.90, radius) * caustic;
	float urgency = 1.0 - clamp(countdown, 0.0, 1.0);
	vec3 deep_warn = vec3(0.76, 0.06, 0.12);
	vec3 hot_rim = vec3(1.0, 0.36, 0.18);
	vec3 aqua_glint = vec3(0.32, 0.86, 1.0);
	vec3 col = mix(deep_warn, hot_rim, max(outer_rim, inward * 0.88));
	col = mix(col, aqua_glint, inner_caustic * 0.28 * (1.0 - urgency * 0.5));
	ALBEDO = col;
	ALPHA = clamp(
		outer_rim * 0.90
		+ inward * 0.78
		+ inner_caustic * (0.14 + 0.20 * urgency)
		+ (1.0 - smoothstep(0.96, 1.0, radius)) * (0.12 + 0.16 * urgency),
		0.0,
		0.96
	);
}
