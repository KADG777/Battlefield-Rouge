shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float ior : hint_range(1.1, 1.8) = 1.38;
uniform float refraction_strength : hint_range(0.0, 0.15) = 0.055;
uniform vec3 deep_tint : source_color = vec3(0.28, 0.52, 0.68);
uniform vec3 rim_color : source_color = vec3(0.76, 0.94, 1.0);
uniform float fresnel_power : hint_range(1.5, 8.0) = 4.2;
uniform float rim_energy : hint_range(0.0, 3.0) = 1.25;
uniform float caustic_energy : hint_range(0.0, 3.0) = 0.72;
uniform float song : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_local_pos;
varying vec3 v_local_norm;

void vertex() {
	v_local_pos = VERTEX;
	v_local_norm = NORMAL;
}

void fragment() {
	vec3 n_view = normalize(NORMAL);
	vec3 v_view = normalize(VIEW);
	float ndotv = clamp(dot(n_view, v_view), 0.0, 1.0);

	// Schlick Fresnel for clear liquid water interface (IOR ~ 1.38).
	float f0 = pow((ior - 1.0) / (ior + 1.0), 2.0);
	float fresnel = f0 + (1.0 - f0) * pow(1.0 - ndotv, fresnel_power);

	// Optical lens distortion of the whale skin & eyelid behind the pendant drop.
	vec2 refract_off = n_view.xy * refraction_strength * (0.65 + 0.55 * (1.0 - ndotv));
	vec2 uv_r = clamp(SCREEN_UV - refract_off * 0.96, vec2(0.002), vec2(0.998));
	vec2 uv_g = clamp(SCREEN_UV - refract_off * 1.00, vec2(0.002), vec2(0.998));
	vec2 uv_b = clamp(SCREEN_UV - refract_off * 1.06, vec2(0.002), vec2(0.998));
	vec3 bg = vec3(
		textureLod(screen_tex, uv_r, 0.25).r,
		textureLod(screen_tex, uv_g, 0.25).g,
		textureLod(screen_tex, uv_b, 0.25).b
	);

	// Crystal-clear water transmission: slight abyssal blue-teal absorption in thick lower bulb.
	float bulb_depth = smoothstep(0.02, -0.24, v_local_pos.y) * smoothstep(0.0, 0.85, ndotv);
	vec3 transmission = mix(vec3(0.92, 0.97, 1.0), deep_tint, 0.28 * bulb_depth);
	vec3 refracted = bg * transmission;

	// Subtle dark refraction boundary just inside the Fresnel rim (real water meniscus lensing).
	float inner_ring = smoothstep(0.18, 0.42, ndotv) * (1.0 - smoothstep(0.42, 0.72, ndotv));
	refracted *= mix(1.0, 0.68, inner_ring * 0.55);

	// Focused internal refractive caustic crescent concentrated tightly along the lower belly.
	float lower_crescent = smoothstep(-0.14, -0.27, v_local_pos.y)
		* smoothstep(0.22, 0.68, ndotv)
		* (1.0 - smoothstep(0.68, 0.96, ndotv));
	vec3 caustic = mix(vec3(0.45, 0.82, 1.0), rim_color, 0.65)
		* pow(lower_crescent, 1.4) * (caustic_energy + song * 0.35);

	// Crisp narrow cold-cyan/moonlight Fresnel edge reflection.
	float tight_rim = pow(1.0 - ndotv, fresnel_power);
	vec3 rim = rim_color * tight_rim * (rim_energy + song * 0.45);

	// Keep diffuse ALBEDO near-black so lighting never makes the tear look milky or painted;
	// PBR clearcoat & specular still catch razor-sharp environment/light glints.
	ALBEDO = vec3(0.008, 0.018, 0.028);
	METALLIC = 0.02;
	ROUGHNESS = 0.018;
	SPECULAR = 1.0;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.015;
	EMISSION = refracted * (1.0 - tight_rim * 0.75) + rim + caustic;
	ALPHA = 1.0;
}
