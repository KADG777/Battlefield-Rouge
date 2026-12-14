shader_type spatial;
render_mode unshaded, cull_disabled;
uniform bool tracery = false;
uniform float medallion = 0.0;
uniform float tint_shift = 0.0;

float hash(vec2 key) {
	return fract(sin(dot(key, vec2(87.7, 271.9))) * 43758.5453);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float angle = atan(p.y, p.x + 0.00001);
	vec2 diamonds = vec2(UV.x * 4.0 + UV.y * 9.0, UV.x * 4.0 - UV.y * 9.0);
	float lead = min(abs(fract(diamonds.x) - 0.5), abs(fract(diamonds.y) - 0.5));
	float rose_lead = min(abs(fract(r * 4.25) - 0.5), abs(fract(angle * 2.5465) - 0.5));
	float pane = hash(floor(diamonds) + vec2(tint_shift, 0.0));
	float petal = hash(floor(vec2(r * 5.0, angle * 2.5465)) + tint_shift);
	float pattern = mix(lead, rose_lead, medallion);
	float tint = mix(pane, petal, medallion);
	vec3 glass = mix(vec3(0.095, 0.025, 0.24), vec3(0.64, 0.30, 0.93), tint * tint);
	float shine = (1.12 - 0.32 * r) * (0.94 + 0.06 * sin(UV.x * 90.0 + UV.y * 60.0));
	vec3 seam = vec3(0.018, 0.009, 0.031);
	ALBEDO = mix(seam, glass * shine, smoothstep(0.045, 0.085, pattern));
	if (tracery) {
		// Fold each pane into radial petals with an enamel border.
		vec2 q = medallion > 0.5 ? p : vec2(p.x, (p.y+0.14)*2.4);
		float radius = length(q);
		float phi = atan(q.y, q.x+0.00001);
		float sector = medallion > 0.5 ? 12.0 : 6.0;
		float a = (fract(phi * sector / TAU + 0.5) - 0.5) * TAU / sector;
		vec2 petal_uv = radius * vec2(cos(a),sin(a));
		float d = length((petal_uv - vec2(0.51,0.0))*vec2(1.0,2.9));
		float cut = min(abs(d-0.32), min(abs(radius-0.87),abs(radius-0.18)));
		float aa = max(fwidth(cut), 0.002);
		vec3 ink = mix(vec3(0.046,0.022,0.24), vec3(0.47,0.14,0.85),tint);
		vec3 enamel = mix(ink,vec3(0.29,0.48,1.0),(1.0-smoothstep(0.12,0.34,d))*0.9);
		float light = 1.0 - smoothstep(0.1,1.1,radius);
		vec3 color = mix(seam,enamel * (0.62 + light*1.55),smoothstep(0.025,0.085,pattern));
		color = mix(color,vec3(1.32,0.80,0.46),1.0-smoothstep(0.007,0.015+aa,cut));
		ALBEDO = mix(color,vec3(1.32,0.96,1.68),1.0-smoothstep(0.12,0.16,radius));
	}
	EMISSION = ALBEDO * (0.45 + 0.45 * tint);
}
