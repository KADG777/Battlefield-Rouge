shader_type canvas_item;

uniform float amount = 0.0;
uniform float pulse_time = 0.0;

void fragment() {
	vec2 from_center = UV * 2.0 - 1.0;
	float radius = length(from_center);
	float pulse = 0.84 + 0.16 * sin(pulse_time * 9.5);
	float wave = sin(from_center.y * 26.0 + pulse_time * 18.0) * 0.025;
	float rim = smoothstep(0.56, 1.32, radius + wave);

	// Opposing directional chevron ticks along the four outer margins cue control inversion.
	float edge_x = smoothstep(0.76, 0.96, abs(from_center.x)) * (1.0 - smoothstep(0.45, 0.72, abs(from_center.y)));
	float edge_y = smoothstep(0.76, 0.96, abs(from_center.y)) * (1.0 - smoothstep(0.45, 0.72, abs(from_center.x)));
	float scan_x = smoothstep(0.55, 0.95, cos(from_center.y * 34.0 - sign(from_center.x) * pulse_time * 10.0));
	float scan_y = smoothstep(0.55, 0.95, cos(from_center.x * 34.0 - sign(from_center.y) * pulse_time * 10.0));
	float ticks = clamp(edge_x * scan_x + edge_y * scan_y, 0.0, 1.0) * 0.24;

	vec3 deep_violet = vec3(0.24, 0.03, 0.22);
	vec3 panic_magenta = vec3(0.96, 0.14, 0.56);
	vec3 tint = mix(deep_violet, panic_magenta, clamp(ticks * 2.4 + rim * 0.35 * pulse, 0.0, 1.0));
	float alpha = (0.46 * rim * pulse + ticks) * amount;
	COLOR = vec4(tint, clamp(alpha, 0.0, 0.72));
}
