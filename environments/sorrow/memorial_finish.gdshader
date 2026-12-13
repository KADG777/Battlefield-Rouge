shader_type spatial;
render_mode cull_disabled;

uniform float court_time = 0.0;

void vertex() {
	// Floating offerings have their own batch, at the current water level.
	if (UV.y > 0.5) {
		float phase = court_time * 1.23 + VERTEX.x * 0.73 + VERTEX.z * 0.38;
		VERTEX.y += 0.018 + 0.014 * sin(phase);
		VERTEX.xz += 0.036 * vec2(cos(phase), sin(phase));
	}
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.42;
	METALLIC = 0.22;
	EMISSION = COLOR.rgb * UV.x;
}
