shader_type sky;

float cloud(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float seed = dot(cell, vec3(1.0, 37.0, 113.0));
	vec4 samples = seed + vec4(0.0, 37.0, 113.0, 150.0);
	vec4 x = mix(fract(sin(samples) * 4375.51), fract(sin(samples + 1.0) * 4375.51), f.x);
	return mix(mix(x.x, x.y, f.y), mix(x.z, x.w, f.y), f.z);
}

void sky() {
	float elevation = max(EYEDIR.y, 0.0);
	vec3 p = EYEDIR * vec3(4.10, 14.0, 4.10);
	float rolling = cloud(p) * 0.57 + cloud(p * 2.7) * 0.29 + cloud(p * 6.5) * 0.14;
	vec3 zenith = vec3(0.20, 0.35, 0.56);
	vec3 horizon = vec3(0.68, 0.86, 0.98);
	float silver = smoothstep(0.28, 0.74, rolling);
	float break_in_cloud = pow(max(dot(EYEDIR, normalize(vec3(-0.51, 0.38, -0.77))), 0.0), 14.0);
	vec3 daylight = mix(zenith, horizon, exp(-4.2 * elevation)) * (0.64 + 0.7 * silver)
		+ vec3(0.98, 0.86, 0.65) * break_in_cloud * (1.21 - silver);
	COLOR = mix(daylight, vec3(0.14, 0.22, 0.31), smoothstep(0.0, 0.46, -EYEDIR.y));
}
