shader_type spatial;
render_mode unshaded, cull_disabled;

uniform bool eclipse = false;
uniform float reveal : hint_range(0.0, 1.0) = 0.0;

float line(float x, float width) {
	float aa = max(fwidth(x), 0.001);
	return 1.0 - smoothstep(width - aa, width + aa, abs(x));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 color;
	if (eclipse) {
		float r = length(p);
		float a = atan(p.y, p.x + 0.00001);
		// The near-black disc is eclipsed slightly off axis, leaving a silver crescent.
		float light = length(p + vec2(0.081, -0.045));
		float rim = r - 0.60;
		float horizon = exp(-abs(rim) * 12.0);
		float sector = abs(fract(a * 8.0 / TAU + 0.5) - 0.5);
		float blade = abs(fract(a * 48.0 / TAU) - 0.5);
		float rays = smoothstep(0.32, 0.5, blade) * exp(-max(rim, 0.0) * 6.0);
		vec3 glass = mix(vec3(0.055, 0.013, 0.18), vec3(0.48, 0.12, 1.32), horizon);
		glass += vec3(0.5, 0.25, 1.1) * rays;
		glass += vec3(1.5, 1.03, 1.8) * line(rim, 0.012);
		glass += vec3(1.8, 1.47, 2.2) * (1.0 - smoothstep(0.59, 0.61, light));
		float lace = max(line(r - 0.89, 0.005), line(r - (0.83 - 0.49 * sector * sector), 0.006));
		glass = mix(glass, vec3(1.18, 0.8, 0.55), lace);
		float maria = sin(p.x * 11.0 + cos(p.y * 12.0)) * sin(p.y * 6.0 + sin(p.x * 20.0) * 1.5);
		vec3 pearl = vec3(1.5, 1.12, 1.7) * (1.0 - 0.21 * maria - 0.32 * r);
		float shade = 1.0 - smoothstep(0.581, 0.61, length(p - vec2(1.25, 0.26) * reveal));
		vec3 shadow = vec3(0.004, 0.001, 0.018) + vec3(0.075, 0.014, 0.16) * horizon;
		color = mix(mix(pearl, shadow, shade), glass, smoothstep(-0.012, 0.0, rim));
	} else {
		// Violet leaded glass with a tapered central lancet and a silver tear.
		vec2 weave = vec2(p.x * 2.5 + p.y * 4.0, p.x * 2.5 - p.y * 4.0);
		vec2 edge = abs(fract(weave) - 0.5);
		float seed = fract(sin(dot(floor(weave), vec2(23.71, 73.39))) * 451.53);
		float d = length((p - vec2(0.0, -0.12)) * vec2(1.42, 0.78));
		float petal = abs(p.x) + 0.61 * abs(p.y + 0.12);
		color = mix(vec3(0.033, 0.005, 0.12), vec3(0.38, 0.055, 0.94), seed);
		color += vec3(0.19, 0.23, 0.84) * (1.0 - smoothstep(0.06, 0.74, d));
		color *= 1.0 - 0.89 * line(min(edge.x, edge.y), 0.037);
		color = mix(color, vec3(0.86, 0.51, 0.38), max(line(petal - 0.46, 0.018), line(d - 0.62, 0.013)));
		color += vec3(0.72, 0.69, 1.5) * (1.0 - smoothstep(0.088, 0.134, petal));
	}
	ALBEDO = color;
	EMISSION = color * 0.66;
}
