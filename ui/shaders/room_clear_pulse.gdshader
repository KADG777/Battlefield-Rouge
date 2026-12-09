shader_type canvas_item;
// Hades-style final-kill room-clear impact overlay in Restrained Matte Obsidian Crystal style.
// Keeps the aiming center clean while projecting a faceted octagonal crystal shockwave
// and an obsidian peripheral tension vignette across the hitstop window.

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 1.5) = 0.0;
uniform vec3 accent_color : source_color = vec3(0.88, 0.68, 0.36);
uniform float aspect_ratio = 1.7778;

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

	// Octagonal crystal distance field (8 crisp faceted sides, rotated 22.5 deg).
	float wedge = TAU_ / 8.0;
	float local_ang = mod(ang + wedge * 0.5, wedge) - wedge * 0.5;
	float oct_r = r * cos(local_ang) / cos(wedge * 0.5);

	// 1. Primary expanding faceted shockwave ring (fast punch out, damped settle).
	float ease_p = 1.0 - pow(1.0 - progress, 2.6);
	float ring_radius = mix(0.14, 1.85, ease_p);
	float ring_fade = sin(clamp(progress, 0.0, 1.0) * 3.14159265) * (1.0 - smoothstep(0.62, 1.0, progress));
	float primary_ring = band(oct_r - ring_radius, mix(0.022, 0.007, ease_p));
	// Secondary inner facet echo trailing just behind the shock front.
	float echo_radius = max(0.06, ring_radius - 0.11);
	float echo_ring = band(oct_r - echo_radius, 0.0065) * 0.52;

	// Vertex diamond ticks at the 8 octagon corners along the wave front.
	float corner_mask = 1.0 - smoothstep(0.02, 0.12, abs(abs(local_ang) - wedge * 0.5));
	float corner_glint = band(oct_r - ring_radius, 0.036) * corner_mask * 0.85;

	// Subtle radial hairline fracture lines near the screen periphery during peak hitstop.
	float spoke_ang = mod(ang + TAU_ / 16.0, TAU_ / 8.0) - TAU_ / 16.0;
	float spokes = (1.0 - smoothstep(0.004, 0.015, abs(spoke_ang)))
		* smoothstep(0.58, 0.92, raw_r)
		* (1.0 - smoothstep(1.22, 1.48, raw_r))
		* (1.0 - smoothstep(0.12, 0.58, progress));

	// 2. Dark matte obsidian peripheral vignette (peaks during hitstop hold, lifts smoothly).
	float vig_env = smoothstep(0.0, 0.08, progress) * (1.0 - smoothstep(0.28, 0.88, progress));
	float vig_mask = smoothstep(0.54, 1.38, raw_r) * vig_env;
	// Subtle dark faceted rim framing the viewport corners.
	float corner_bevel = smoothstep(1.02, 1.42, oct_r) * vig_env * 0.32;

	// Restrained palette: dark obsidian shadow + muted desaturated crystal rim + crisp silver-accent glint.
	vec3 obsidian = vec3(0.035, 0.042, 0.058);
	vec3 muted_accent = mix(vec3(0.76, 0.80, 0.86), accent_color, 0.58);
	vec3 glint_color = mix(muted_accent, vec3(0.95, 0.96, 0.98), 0.35);

	float wave_energy = (primary_ring * 0.78 + echo_ring + corner_glint + spokes * 0.42) * ring_fade;
	float vig_alpha = clamp((vig_mask * 0.48 + corner_bevel) * intensity, 0.0, 0.58);
	float wave_alpha = clamp(wave_energy * 0.62 * intensity, 0.0, 0.68);

	float out_alpha = clamp(vig_alpha + wave_alpha * (1.0 - vig_alpha * 0.35), 0.0, 0.78);
	vec3 out_rgb = mix(obsidian, glint_color, clamp(wave_alpha / max(out_alpha, 0.001), 0.0, 1.0));
	// Add a crisp subtle refraction tint right on the wave edge.
	out_rgb = mix(out_rgb, muted_accent, clamp(echo_ring * ring_fade, 0.0, 0.55));

	COLOR = vec4(out_rgb, out_alpha);
}
