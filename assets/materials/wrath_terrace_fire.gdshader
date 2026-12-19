shader_type spatial;
render_mode unshaded;

// Viewed through the actual iron grate. The hottest coal sits low in the throat.
uniform float furnace_time = 0.0;
uniform float heat = 1.0;

float coal_hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1091, 0.1137, 0.1013));
	q += dot(q, q.yzx + 26.4);
	return fract((q.x + q.z) * q.y);
}

float smoke(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(coal_hash(cell), coal_hash(cell + vec2(1.0, 0.0)), f.x),
		mix(coal_hash(cell + vec2(0.0, 1.0)), coal_hash(cell + 1.0), f.x), f.y);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float d = length(q);
	vec2 flow = vec2(q.x * 6.5, q.y * 3.3 + furnace_time * 0.87);
	flow.x += 1.25 * smoke(flow * 0.69) + sin(flow.y) * 0.28;
	float plume = smoke(flow) * 0.61 + smoke(flow * 2.5) * 0.26 + smoke(flow * 6.5) * 0.13;
	float fire = smoothstep(0.08, 0.93, plume + 0.32 * q.y + 0.18 - 0.35 * d * d);
	vec3 color = mix(vec3(0.19, 0.008, 0.002), vec3(1.55, 0.24, 0.035), fire);
	color += vec3(1.9, 1.18, 0.34) * fire * fire * fire;
	color *= 1.0 - smoothstep(0.78, 1.0, d);
	ALBEDO = mix(vec3(0.018, 0.012, 0.014), color, heat);
}
