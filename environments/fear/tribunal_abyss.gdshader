shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

float dust(vec2 p, float size) {
	vec2 cell = floor(p);
	vec2 seed = fract(sin(cell * mat2(vec2(54.1, 42.2), vec2(13.23, 54.87))) * 9761.3);
	float d = length(fract(p) - seed * 0.8 - 0.1);
	return (1.0 - smoothstep(0.0, size, d)) * seed.y;
}

void fragment() {
	vec2 p = (UV - 0.5) * 6.0;
	float r = length(p);
	float a = atan(p.y, p.x + 0.000001) + 3.6 * r;
	float mist = sin(a * 4.0 + cos(7.0 * a - 16.0 * r)) * 0.5 + 0.5;
	float rim = exp(-abs(r - 0.5 + 0.078 * sin(3.0 * a)) * 3.6);
	vec3 violet = vec3(0.14, 0.033, 0.46) * (0.35 + mist * 0.65) * rim;
	vec3 light = vec3(0.85, 0.63, 1.26) * (dust(p * 13.0, 0.074) + dust(p * 34.0, 0.13) * 0.65);
	ALBEDO = vec3(0.004, 0.001, 0.017) + (violet + light) * smoothstep(0.1, 0.55, r) * (1.0 - smoothstep(0.6, 2.25, r));
}
