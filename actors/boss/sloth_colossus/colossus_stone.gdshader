shader_type spatial;

uniform vec4 limestone : source_color = vec4(0.78, 0.73, 0.63, 1.0);
varying vec3 local_vertex;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float weathering(vec2 p) {
	vec2 f = fract(p);
	vec2 cell = floor(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1, 0)), f.x),
		mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	local_vertex = VERTEX;
}

void fragment() {
	vec2 p = vec2(local_vertex.x + 0.61 * local_vertex.z, local_vertex.y + 0.33 * local_vertex.z);
	float mineral = weathering(p * 5.5) * 0.70 + weathering(p * 29.0) * 0.30;
	float fracture = abs(sin((p.y + p.x * 0.36 + weathering(p * 2.7) * 0.24) * 31.0));
	float seam = (1.0 - smoothstep(0.0, 0.075, fracture)) * smoothstep(0.51, 0.80, mineral);
	ALBEDO = limestone.rgb * (mix(0.71, 1.08, mineral) - 0.24 * seam);
	ROUGHNESS = 0.87;
}
