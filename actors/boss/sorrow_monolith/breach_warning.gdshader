shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled;

instance uniform float countdown : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	float radius = length(UV - vec2(0.5)) * 2.0;
	float edge = smoothstep(0.92, 0.961, radius) * (1.0 - smoothstep(0.974, 1.0, radius));
	float inward = 1.0 - smoothstep(0.018, 0.035, abs(radius - countdown * 0.87));
	float disk = 1.0 - smoothstep(0.97, 1.0, radius);
	ALBEDO = mix(vec3(0.85, 0.015, 0.023), vec3(1.0, 0.30, 0.16), max(edge, inward * 0.8));
	ALPHA = min(0.96, edge * 0.83 + inward * 0.60 + disk * (0.17 + 0.18 * (1.0 - countdown)));
}
