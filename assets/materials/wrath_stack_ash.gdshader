shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

varying float offset;

float noise(vec2 p) {
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float id = dot(floor(p), vec2(1.0, 71.0));
	vec4 n = fract(sin(id + vec4(0.0, 1.0, 71.0, 72.0)) * 13743.6);
	return mix(mix(n.x, n.y, f.x), mix(n.z, n.w, f.x), f.y);
}

void vertex() {
	// Face the observer around the vertical axis. Wind pushes all tops east.
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	vec3 world = MODEL_MATRIX[3].xyz;
	offset = dot(world.xz, vec2(0.73, 0.29));
	world += right * VERTEX.x * length(MODEL_MATRIX[0].xyz);
	world.y += VERTEX.y * length(MODEL_MATRIX[1].xyz);
	world.x += 6.0 * (1.0 - UV.y);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float h = 1.0 - UV.y;
	vec2 p = vec2(UV.x * 3.2 + offset, h * 4.5 - TIME * 0.43);
	float wisps = noise(p) * 0.6 + noise(p * 2.6) * 0.28 + noise(p * 6.7) * 0.12;
	float rim = abs(UV.x - 0.5 + (wisps - 0.5) * (0.15 + h * 0.46));
	float width = 0.047 + 0.28 * h;
	float plume = 1.0 - smoothstep(width * 0.29, width, rim);
	ALBEDO = mix(vec3(0.28, 0.065, 0.021), vec3(0.031, 0.021, 0.026), smoothstep(0.0, 0.18, h));
	ALPHA = plume * (0.16 + wisps * 0.65) * (1.0 - smoothstep(0.18, 0.98, h));
}
