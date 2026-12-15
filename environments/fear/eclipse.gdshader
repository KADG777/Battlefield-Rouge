shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

// One soft corona inside the brass astrolabe. No screen reads or light probes.
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x + 0.00001);
	float disc = 0.566;
	float d = r - disc;
	float crescent = smoothstep(0.55, 0.576, length(p - vec2(-0.064, -0.058)));
	float flares = sin(17.0*a + sin(6.0*a)*1.6) * sin(39.0*a + 5.0*r);
	float glow = exp(-max(d,0.0) * (10.5 + 2.0*flares));
	float rim = exp(-abs(d)*115.0);
	vec3 night = mix(vec3(0.008,0.003,0.028),vec3(0.108,0.034,0.24),pow(min(r/disc,1.0),5.0));
	vec3 lilac = vec3(0.55,0.32,1.0);
	vec3 ice = vec3(0.79,0.87,1.0);
	vec3 inner = mix(night,ice*1.48,crescent);
	ALBEDO = mix(inner,lilac*(0.82+0.35*glow),smoothstep(-0.002,0.002,d)) + ice*rim;
	ALPHA = min(glow*1.4,1.0)*(1.0-smoothstep(0.82,1.0,r));
}
