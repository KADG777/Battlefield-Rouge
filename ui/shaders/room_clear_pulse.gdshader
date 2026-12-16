shader_type canvas_item;
// Hades-style final-kill room-clear impact overlay in Restrained Matte Obsidian Crystal style.
// Phase-synced to HitStop via `hold_ratio`: clamps peripheral obsidian tension and holds
// faceted octagonal fracture energy through the freeze, then releases cleanly across slow-mo.
// Keeps the aiming center clean with zero full-screen white flash.

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 1.5) = 0.0;
uniform vec3 accent_color : source_color = vec3(0.88, 0.68, 0.36);
uniform float aspect_ratio = 1.7778;
uniform float hold_ratio : hint_range(0.15, 0.75) = 0.42;
uniform float tier_level : hint_range(0.0, 2.0) = 0.0;

const float TAU_ = 6.28318530718;

float band(float d, float w) {
	float feather = 0.0055;
	return 1.0 - smoothstep(w - feather, w + feather, abs(d));
}

void fragment() {
	vec2 uv = UV - vec2(0.5);
	vec2 p = vec2(uv.x * aspect_ratio, uv.y) * 2.0;
	float r = length(p);
	float raw_r = length(uv) * 2.0;
	float ang = atan(p.y, p.x + 0.00001);

	float hr = clamp(hold_ratio, 0.15, 0.75);
	float hold_t = clamp(progress / hr, 0.0, 1.0);
	float rel_t = clamp((progress - hr) / max(1.0 - hr, 0.001), 0.0, 1.0);
	float in_release = step(hr, progress);

	float miniboss_w = smoothstep(0.5, 1.0, tier_level);
	float boss_w = smoothstep(1.5, 2.0, tier_level);

	// Octagonal crystal distance field (8 crisp faceted sides).
	float wedge = TAU_ / 8.0;
	float local_ang = mod(ang + wedge * 0.5, wedge) - wedge * 0.5;
	float oct_r = r * cos(local_ang) / cos(wedge * 0.5);

	// Counter-rotated (+22.5 deg) inner octagon for Boss monolith fracture tier.
	float alt_ang = mod(ang + wedge, wedge) - wedge * 0.5;
	float oct_r_rot = r * cos(alt_ang) / cos(wedge * 0.5);

	// 1. Primary faceted shockwave: punches rapidly to mid-radius (~0.72) and holds
	// crystalline tension through `hold_ratio`, then breaks free across slow-mo release.
	float hold_radius = mix(0.14, 0.72, 1.0 - pow(1.0 - hold_t, 3.0));
	float release_radius = mix(0.72, 1.95, pow(rel_t, 1.35));
	float ring_radius = mix(hold_radius, release_radius, in_release);
	float ring_width = mix(mix(0.022, 0.014, hold_t), 0.007, rel_t);
	float ring_fade = smoothstep(0.0, 0.04, progress) * (1.0 - smoothstep(0.66, 0.98, rel_t));
	float primary_ring = band(oct_r - ring_radius, ring_width);

	// Secondary inner facet echo trailing just behind the shock front.
	float echo_radius = max(0.06, ring_radius - 0.105);
	float echo_ring = band(oct_r - echo_radius, 0.0065) * 0.52;

	// Vertex diamond prism ticks at the 8 octagon corners along the wave front.
	float corner_mask = 1.0 - smoothstep(0.02, 0.115 + miniboss_w * 0.025, abs(abs(local_ang) - wedge * 0.5));
	float corner_glint = band(oct_r - ring_radius, 0.034 + miniboss_w * 0.012) * corner_mask * (0.85 + miniboss_w * 0.32);

	// Secondary release prism ring pulsing outward cleanly at the freeze -> slow-mo inflection.
	float rel_ring_r = mix(0.68, 1.88, 1.0 - pow(1.0 - rel_t, 2.0));
	float rel_ring_env = smoothstep(0.0, 0.08, rel_t) * (1.0 - smoothstep(0.32, 0.88, rel_t)) * in_release;
	float rel_ring = band(oct_r - rel_ring_r, mix(0.016, 0.006, rel_t)) * rel_ring_env * (0.68 + miniboss_w * 0.18);

	// Boss tier: counter-rotated inner octagonal monolith fracture ring.
	float boss_inner_r = mix(mix(0.10, 0.56, 1.0 - pow(1.0 - hold_t, 2.8)), mix(0.56, 1.72, pow(rel_t, 1.25)), in_release);
	float boss_inner_ring = band(oct_r_rot - boss_inner_r, 0.012) * boss_w * ring_fade * 0.72;
	float boss_corner_mask = 1.0 - smoothstep(0.018, 0.10, abs(abs(alt_ang) - wedge * 0.5));
	float boss_inner_ticks = band(oct_r_rot - boss_inner_r, 0.032) * boss_corner_mask * boss_w * ring_fade * 0.65;

	// Crisp peripheral obsidian bezel impact glint during the initial strike (0.0 .. 0.08).
	float impact_env = smoothstep(0.0, 0.02, progress) * (1.0 - smoothstep(0.035, 0.09, progress));
	float bezel_glint = band(oct_r - 1.18, 0.024) * impact_env * (0.55 + miniboss_w * 0.20 + boss_w * 0.15);

	// Razor hairline fracture spokes near the periphery, held taut through freeze.
	float spoke_ang = mod(ang + TAU_ / 16.0, TAU_ / 8.0) - TAU_ / 16.0;
	float spoke_env = smoothstep(0.015, 0.08, progress) * (1.0 - smoothstep(hr, min(1.0, hr + 0.24), progress));
	float spokes = (1.0 - smoothstep(0.0035, 0.014, abs(spoke_ang)))
		* smoothstep(0.58, 0.92, raw_r)
		* (1.0 - smoothstep(1.24, 1.50, raw_r))
		* spoke_env;

	// 2. Dark matte obsidian peripheral vignette: clamps fast, holds tension through freeze,
	// and lifts smoothly across the slow-mo release.
	float vig_env = smoothstep(0.0, 0.07, progress) * (1.0 - smoothstep(hr, 0.96, progress));
	float vig_mask = smoothstep(0.54 - boss_w * 0.06, 1.36, raw_r) * vig_env;
	// Faceted corner bevel rim framing viewport corners (strengthened for miniboss/boss).
	float corner_bevel = smoothstep(1.02 - miniboss_w * 0.05, 1.40, oct_r) * vig_env * (0.30 + miniboss_w * 0.12 + boss_w * 0.10);

	// Restrained palette: dark matte obsidian shadow + muted crystal rim + crisp silver-accent glint.
	vec3 obsidian = vec3(0.032, 0.038, 0.054);
	vec3 muted_accent = mix(vec3(0.76, 0.80, 0.86), accent_color, 0.58);
	vec3 glint_color = mix(muted_accent, vec3(0.95, 0.96, 0.98), 0.34);

	float wave_energy = (primary_ring * 0.78 + echo_ring + corner_glint + spokes * 0.44) * ring_fade
		+ rel_ring + boss_inner_ring + boss_inner_ticks + bezel_glint;
	float vig_alpha = clamp((vig_mask * (0.46 + boss_w * 0.08) + corner_bevel) * intensity, 0.0, 0.62);
	float wave_alpha = clamp(wave_energy * 0.58 * intensity, 0.0, 0.68);

	float out_alpha = clamp(vig_alpha + wave_alpha * (1.0 - vig_alpha * 0.35), 0.0, 0.78);
	vec3 out_rgb = mix(obsidian, glint_color, clamp(wave_alpha / max(out_alpha, 0.001), 0.0, 1.0));
	out_rgb = mix(out_rgb, muted_accent, clamp((echo_ring * ring_fade + rel_ring * 0.55), 0.0, 0.55));

	COLOR = vec4(out_rgb, out_alpha);
}
