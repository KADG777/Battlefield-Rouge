shader_type spatial;
render_mode cull_disabled;

// UV.x is the inlay glow, UV.y selects brass instead of enamel or cloth.
void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = COLOR.rgb;
	METALLIC = UV.y * 0.57;
	ROUGHNESS = mix(0.68, 0.32, UV.y);
	EMISSION = COLOR.rgb * UV.x;
}
