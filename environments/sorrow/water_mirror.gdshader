shader_type spatial;
// Stay in the opaque pass: Godot Forward+ SSR reflects into this surface.
// ALPHA/screen-texture refraction would remove it from that pass.
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://environments/sorrow/rain_layout.gdshaderinc"
uniform vec4 water_color : source_color = vec4(0.010, 0.024, 0.038, 1.0);
uniform vec4 foam_color : source_color = vec4(0.18, 0.28, 0.34, 1.0);
uniform vec4 rim_emission_color : source_color = vec4(0.03, 0.10, 0.16, 1.0);
uniform vec4 deep_glow_color : source_color = vec4(0.014, 0.032, 0.052, 1.0);
uniform float roughness_base : hint_range(0.02, 0.20) = 0.068;
uniform float micro_ripple_strength : hint_range(0.0, 0.04) = 0.014;
uniform vec2 basin_radii = vec2(0.0);
uniform float hall_width = 0.;
uniform float hall_end = 0.;
uniform float clock = 0.0;
uniform vec4 ripples[32]; // x/z position, birth time, strength
uniform bool rain_enabled = true;
uniform float rain_strength : hint_range(0.0, 1.0) = 0.26;
// x/z center, radius (zero for an empty slot), and birth time.
uniform vec4 whirlpools[3];
uniform float whirlpool_lifetime = 15.0;
uniform float whirlpool_depth = 0.60;
varying vec3 water_pos;

// Derivative of a damped concentric wave packet; normals bend the actual
// reflected image, rather than painting a bright decal on a flat mirror.
vec3 ring(vec2 offset, float age, float strength, float speed, float life) {
	if (age < 0.0 || age >= life) { return vec3(0.0); }
	float d = length(offset);
	float front = d - age * speed;
	float envelope = exp(-front * front * 9.0) * pow(1.0 - age / life, 2.0);
	float wave = sin(front * 24.0);
	float slope = (24.0 * cos(front * 24.0) - 18.0 * front * wave) * envelope;
	vec2 normal = offset / max(d, 0.025) * slope * strength * 0.009;
	return vec3(normal, envelope * abs(wave) * strength);
}

float funnel_strength(float born) {
	float age = clock - born;
	return smoothstep(0.0, 0.55, age) * smoothstep(0.0, 0.55, whirlpool_lifetime - age);
}

// Multi-scale wind-capillary surface shimmer to break up harsh sun-disk blobs
vec2 capillary_slope(vec2 p, float t) {
	vec2 g1 = vec2(
		cos(p.x * 1.45 + p.y * 0.62 + t * 0.72),
		sin(p.y * 1.38 - p.x * 0.54 - t * 0.64)
	) * 0.55;
	vec2 g2 = vec2(
		cos(p.x * 3.90 - p.y * 2.40 - t * 1.25),
		cos(p.y * 4.15 + p.x * 2.10 + t * 1.05)
	) * 0.30;
	vec2 g3 = vec2(
		sin(p.x * 8.60 + p.y * 6.30 + t * 1.90),
		cos(p.y * 9.20 - p.x * 5.80 - t * 1.65)
	) * 0.15;
	return (g1 + g2 + g3) * micro_ripple_strength;
}

void vertex() {
	if (basin_radii.x > 0.0) {
		float t = VERTEX.z / (2.0 * basin_radii.y) + 0.5;
		VERTEX.z = mix(hall_end, basin_radii.y, t);
		float z = VERTEX.z / basin_radii.y;
		float width = sqrt(max(0.0, 1.0 - z * z));
		if (z < 0.0) { width = max(width, hall_width / basin_radii.x); }
		VERTEX.x *= width;
	}
	for (int i = 0; i < 3; i++) {
		vec4 funnel = whirlpools[i];
		vec2 offset = VERTEX.xz - funnel.xy;
		if (dot(offset, offset) < funnel.z * funnel.z) {
			float t = length(offset) / funnel.z;
			float basin = 1.0 - smoothstep(0.0, 1.0, t);
			float shoulder = smoothstep(0.22, 0.68, t) * (1.0 - smoothstep(0.70, 1.0, t));
			VERTEX.y += (shoulder * 0.13 - whirlpool_depth * basin * basin) * funnel_strength(funnel.w);
		}
	}
	water_pos = VERTEX;
}

void fragment() {
	vec3 waves = vec3(0.0);
	for (int i = 0; i < 32; i++) {
		waves += ring(water_pos.xz - ripples[i].xy, clock - ripples[i].z, ripples[i].w, 2.1, 2.4);
	}
	if (rain_enabled) {
		vec2 cell = floor(water_pos.xz / RAIN_CELL + rain_grid * 0.5);
		for (int x = -1; x <= 1; x++) {
			for (int z = -1; z <= 1; z++) {
				vec2 near_cell = cell + vec2(float(x), float(z));
				if (all(greaterThanEqual(near_cell, vec2(0.0))) && all(lessThan(near_cell, rain_grid))) {
					waves += ring(water_pos.xz - rain_point(near_cell), rain_phase(near_cell, clock) - RAIN_FALL, rain_strength, 0.65, RAIN_RING);
				}
			}
		}
	}
	vec2 breath = capillary_slope(water_pos.xz, clock);
	float foam = 0.0;
	float eddy = 0.0;
	vec2 funnel_slope = vec2(0.0);
	for (int i = 0; i < 3; i++) {
		vec4 funnel = whirlpools[i];
		vec2 offset = water_pos.xz - funnel.xy;
		if (dot(offset, offset) < funnel.z * funnel.z) {
			float dist = length(offset);
			float t = dist / funnel.z;
			float strength = funnel_strength(funnel.w);
			float rim = 1.0 - smoothstep(0.55, 1.0, t);
			vec2 outward = offset / max(dist, 0.045);
			float angle = atan(offset.y, offset.x + 0.00001);
			float phase = 3.0 * angle + t * 19.0 + clock * 3.9;
			float arm = cos(phase + 0.33 * sin(angle * 7.0 + t * 23.0 - clock * 1.7));
			float threads = 0.66 + 0.34 * cos(t * 56.0 - angle * 5.0 + clock * 0.9);
			foam = strength * smoothstep(0.38, 0.98, arm) * smoothstep(0.035, 0.14, t) * rim * threads;
			eddy = strength * (1.0 - smoothstep(0.04, 0.58, t)) * 0.93;
			float basin = 1.0 - smoothstep(0.0, 1.0, t);
			funnel_slope = outward * (whirlpool_depth * 12.0 * t * (1.0 - t) * basin / funnel.z) * strength;
			funnel_slope += vec2(-outward.y, outward.x) * foam * 0.085;
			break;
		}
	}
	vec2 slope = clamp(waves.xy + breath, vec2(-0.18), vec2(0.18)) + funnel_slope;
	vec3 view_n = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(normalize(vec3(-slope.x, 1.0, -slope.y)), 0.0)).xyz);
	NORMAL = view_n;

	float ndv = clamp(dot(view_n, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.6);
	float shallow_depth = (0.35 + 0.65 * pow(1.0 - ndv, 1.8)) * (1.0 - eddy * 0.85);
	float micro_shimmer = 0.5 + 0.5 * sin(water_pos.x * 1.15 - water_pos.z * 0.92 + clock * 0.45);

	// Subtle abyssal depth tinting: luminous deep-water sheen without flat dead black or white glare blobs
	float wave_crest = clamp(waves.z * 0.45, 0.0, 1.0);
	vec3 base_albedo = mix(water_color.rgb * (1.0 - eddy * 0.85), foam_color.rgb, clamp(foam * 0.72 + wave_crest * 0.09, 0.0, 0.85));
	ALBEDO = base_albedo;
	// Dielectric dark mirror water: crisp 128-step SSR with luminous midnight depth and zero sun-dot blobs
	METALLIC = mix(0.04, 0.0, foam);
	ROUGHNESS = clamp(mix(roughness_base, 0.36, foam) + wave_crest * 0.028, 0.038, 0.44);
	SPECULAR = mix(0.56, 0.26, foam);
	CLEARCOAT = 0.0;
	RIM = 0.06;
	RIM_TINT = 0.26;
	EMISSION = deep_glow_color.rgb * (shallow_depth * (0.42 + 0.22 * micro_shimmer))
		+ rim_emission_color.rgb * (fresnel * 0.22 + min(waves.z, 1.5) * 0.08)
		+ foam_color.rgb * foam * 0.18;
}
