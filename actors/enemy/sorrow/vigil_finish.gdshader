shader_type spatial;
render_mode cull_disabled;

// UV.x marks luminous water inlays, UV.y marks the metal trim.
uniform float power = 0.0;

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = mix(0.37, 0.23, UV.y);
	METALLIC = UV.y * 0.56;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float crystal = max(COLOR.b - COLOR.r, 0.0);
	EMISSION = COLOR.rgb * (0.1 + UV.x * (1.0 + power * 1.25))
		+ vec3(0.12, 0.61, 0.94) * crystal * edge * (0.23 + power * 0.18);
}
