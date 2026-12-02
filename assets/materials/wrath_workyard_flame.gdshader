shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform float flame_time = 0.0;
varying float phase;

void vertex() {
	phase = dot(MODEL_MATRIX[3].xz, vec2(0.73, 1.27));
	VERTEX.x += sin(flame_time * 5.1 + phase + UV.y * 4.0) * (1.0 - UV.y) * 0.09;
}

void fragment() {
	float y = 1.0 - UV.y;
	float curl = sin(y * 9.0 - flame_time * 5.8 + phase) * y * 0.21;
	float lick = 0.87 + 0.10 * sin(flame_time * 6.8 + phase + UV.x * 7.0);
	float width = (0.45 - 0.35 * y) * (1.0 - smoothstep(0.65, 1.0, y));
	float edge = abs(UV.x - 0.5 + curl) / max(width, 0.015);
	float body = (1.0 - smoothstep(0.59, 1.0, edge)) * smoothstep(0.0, 0.10, y);
	float core = (1.0 - smoothstep(0.12, 0.7, edge)) * (1.0 - y);
	vec3 color = mix(vec3(1.0, 0.115, 0.018), vec3(1.0, 0.74, 0.21), core);
	ALBEDO = color;
	EMISSION = color * (1.1 + core * 2.25);
	ALPHA = body * (1.0 - smoothstep(lick - 0.27, lick, y)) * 0.85;
}
