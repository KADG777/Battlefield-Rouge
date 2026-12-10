shader_type spatial;
render_mode depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Sorrow Cathedral Lancet Glass Shader
// Recessed leaded gothic tracery + rain-streaked backlit obsidian-frosted glass
// tuned for AgX HDR radiance so apse windows anchor the sunken basilica depth.

uniform vec4 glass_dark : source_color = vec4(0.035, 0.055, 0.085, 1.0);
uniform vec4 glass_glow : source_color = vec4(0.46, 0.72, 0.86, 1.0);
uniform vec4 lead_color : source_color = vec4(0.025, 0.032, 0.042, 1.0);
uniform float glow_energy : hint_range(0.0, 3.5) = 1.35;
uniform float diamond_scale = 3.2;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = v_world_pos.xy * diamond_scale;
	// Diamond leaded quarry lattice
	vec2 d1 = vec2(p.x + p.y * 0.75, p.x - p.y * 0.75);
	vec2 f = abs(fract(d1) - 0.5);
	float dist_lead = min(0.5 - f.x, 0.5 - f.y);
	float aa = max(fwidth(dist_lead), 0.015);
	float lead = 1.0 - smoothstep(0.035, 0.075 + aa, dist_lead);

	vec2 cell = floor(d1);
	float pane_var = mix(0.76, 1.18, hash21(cell));

	// Vertical rain shimmer running down the glass
	float rain_col = floor(v_world_pos.x * 16.0);
	float rain_t = fract(v_world_pos.y * 0.55 + TIME * (0.28 + hash21(vec2(rain_col, 3.1)) * 0.25) + hash21(vec2(rain_col, 7.7)));
	float streak = smoothstep(0.86, 1.0, rain_t) * 0.16;

	// Vertical cathedral radiance gradient (brighter high in the arch, deeper toward sill)
	float arch_grad = smoothstep(7.2, 15.2, v_world_pos.y);
	float center_beam = exp(-pow(v_world_pos.x * 0.32, 2.0));
	float lum = (0.38 + 0.62 * arch_grad) * (0.65 + 0.35 * center_beam) * pane_var;

	vec3 col = mix(glass_dark.rgb, glass_glow.rgb, clamp(lum * 0.82 + streak, 0.0, 1.0));
	col = mix(col, lead_color.rgb, lead);

	ALBEDO = mix(glass_dark.rgb * 0.8, lead_color.rgb, lead);
	METALLIC = mix(0.12, 0.72, lead);
	ROUGHNESS = mix(0.14, 0.48, lead);
	SPECULAR = 0.85;
	EMISSION = mix(col * glow_energy * (0.52 + 0.48 * lum), vec3(0.0), lead);
}
