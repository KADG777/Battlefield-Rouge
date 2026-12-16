shader_type canvas_item;
// Single-pass cinematic stage-clear 3D screen-space post-processing shader.
// Mounts behind HUD chrome (after CrystalBackBufferCopy in RealmHud) so it operates
// strictly on the rendered 3D battlefield without blurring or desaturating HUD text.
// Effects: high-contrast obsidian desaturation, 10-tap radial motion blur + peripheral
// optical defocus (mipmap + golden-angle bokeh jitter), subtle edge chromatic aberration,
// oppressive obsidian vignette, and a restrained integrated octagonal crystal rim.

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 1.5) = 0.0;
uniform vec3 accent_color : source_color = vec3(0.88, 0.68, 0.36);
uniform float aspect_ratio = 1.7778;
uniform float hold_ratio : hint_range(0.10, 0.75) = 0.19;
uniform float slowmo_ratio : hint_range(0.25, 0.90) = 0.66;
uniform float tier_level : hint_range(0.0, 2.0) = 0.0;

// Live per-frame cinematic effect envelopes driven by RoomClearFeedback.
uniform float desaturate : hint_range(0.0, 1.0) = 0.0;
uniform float radial_blur : hint_range(0.0, 1.0) = 0.0;
uniform float defocus : hint_range(0.0, 1.0) = 0.0;
uniform float chromatic_aberration : hint_range(0.0, 1.0) = 0.0;
uniform float vignette : hint_range(0.0, 1.0) = 0.0;

const float TAU_ = 6.28318530718;
const float GOLDEN_ANGLE = 2.39996322973;

float band(float d, float w) {
	float feather = 0.005;
	return 1.0 - smoothstep(w - feather, w + feather, abs(d));
}

void fragment() {
	float fx_activity = max(max(desaturate, radial_blur), max(max(defocus, chromatic_aberration), max(vignette, intensity * 0.05)));
	if (fx_activity <= 0.0005) {
		COLOR = textureLod(screen_texture, SCREEN_UV, 0.0);
	} else {
		vec2 uv = SCREEN_UV - vec2(0.5);
		vec2 p = vec2(uv.x * aspect_ratio, uv.y) * 2.0;
		float r = length(p);
		float raw_r = length(uv) * 2.0;
		float dist = length(uv);
		float ang = atan(p.y, p.x + 0.00001);

		float boss_w = smoothstep(1.5, 2.0, tier_level);
		float miniboss_w = smoothstep(0.5, 1.0, tier_level);

		// Keep a compact readable aiming core while strongly blurring and streaking the periphery.
		float edge_radial = smoothstep(0.06, 0.56, dist);
		float edge_defocus = smoothstep(0.10, 0.66, dist);

		// 1. Single-pass 10-tap radial motion blur + Vogel-disk optical defocus + mipmap LOD.
		float mip_lod = defocus * mix(0.42, 2.75, edge_defocus);
		vec2 streak_step = uv * (radial_blur * 0.115 * (0.20 + 0.80 * edge_radial));
		float bokeh_px = defocus * mix(2.0, 14.0, edge_defocus);
		vec2 bokeh_scale = SCREEN_PIXEL_SIZE * bokeh_px;

		vec3 accum = vec3(0.0);
		float weight_sum = 0.0;
		for (int i = 0; i < 10; i++) {
			float fi = float(i);
			float frac = fi / 9.0;
			// Center-weighted radial taper keeps motion streaks clean and directional.
			float w = mix(1.35, 0.55, frac);
			// Golden-angle disk offset provides lush optical bokeh even when radial_blur is reduced.
			float disk_r = sqrt((fi + 0.5) / 10.0);
			float disk_a = fi * GOLDEN_ANGLE;
			vec2 disk_off = vec2(cos(disk_a), sin(disk_a)) * disk_r * bokeh_scale;
			vec2 sample_uv = clamp(SCREEN_UV - streak_step * frac + disk_off, vec2(0.001), vec2(0.999));
			float sample_lod = mip_lod * mix(0.85, 1.12, frac);
			accum += textureLod(screen_texture, sample_uv, sample_lod).rgb * w;
			weight_sum += w;
		}
		vec3 col = accum / max(weight_sum, 0.001);

		// 2. Subtle peripheral chromatic aberration (cool/warm optical prism fringe at edges).
		if (chromatic_aberration > 0.001) {
			float ca_zone = smoothstep(0.16, 0.70, dist);
			vec2 ca_shift = uv * (chromatic_aberration * 0.019 * ca_zone);
			float ca_lod = mip_lod * 0.82;
			float r_tap = textureLod(screen_texture, clamp(SCREEN_UV + ca_shift, vec2(0.001), vec2(0.999)), ca_lod).r;
			float b_tap = textureLod(screen_texture, clamp(SCREEN_UV - ca_shift, vec2(0.001), vec2(0.999)), ca_lod).b;
			vec3 ca_col = vec3(r_tap, col.g, b_tap);
			col = mix(col, ca_col, 0.78 * clamp(chromatic_aberration, 0.0, 1.0));
		}

		// 3. High-contrast obsidian monochrome desaturation with subtle high-luminance gleam retention.
		float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
		float contrast_luma = clamp((luma - 0.42) * (1.0 + 0.36 * desaturate) + 0.39, 0.0, 1.0);
		vec3 obsidian_grade = mix(
			vec3(0.84, 0.89, 0.98),
			vec3(1.05, 1.01, 0.96),
			smoothstep(0.22, 0.86, contrast_luma)
		) * contrast_luma;
		// Preserve a whisper of hot highlight / golden gleam so crystal sparks stay dramatic.
		float highlight_keep = smoothstep(0.76, 1.08, luma) * 0.16;
		float eff_desat = clamp(desaturate * (1.0 - highlight_keep), 0.0, 0.97);
		vec3 graded = mix(col, obsidian_grade, eff_desat);

		// 4. Deep obsidian peripheral vignette.
		float vig_mask = smoothstep(0.32 - boss_w * 0.06, 1.24, raw_r) * vignette;
		vec3 obsidian_shadow = vec3(0.020, 0.024, 0.036);
		graded = mix(graded, obsidian_shadow, clamp(vig_mask * 0.76, 0.0, 0.84));

		// 5. Restrained integrated octagonal crystal hairline shock-rim (secondary accent only).
		float hr = clamp(hold_ratio, 0.10, 0.75);
		float sr = clamp(max(slowmo_ratio, hr + 0.10), 0.25, 0.92);
		float hold_t = clamp(progress / hr, 0.0, 1.0);
		float rel_t = clamp((progress - sr) / max(1.0 - sr, 0.001), 0.0, 1.0);
		float in_release = step(sr, progress);

		float wedge = TAU_ / 8.0;
		float local_ang = mod(ang + wedge * 0.5, wedge) - wedge * 0.5;
		float oct_r = r * cos(local_ang) / cos(wedge * 0.5);

		float ring_r = mix(
			mix(0.32, 1.04, 1.0 - pow(1.0 - hold_t, 2.6)) + (progress - hr) * 0.14 * step(hr, progress),
			mix(1.10, 2.05, pow(rel_t, 1.25)),
			in_release
		);
		float ring_env = smoothstep(0.0, 0.035, progress) * (1.0 - smoothstep(0.45, 0.92, rel_t));
		float rim_line = band(oct_r - ring_r, mix(0.0055, 0.003, rel_t)) * ring_env;
		float corner_mask = 1.0 - smoothstep(0.015, 0.085, abs(abs(local_ang) - wedge * 0.5));
		float corner_glint = band(oct_r - ring_r, 0.014) * corner_mask * ring_env * (0.55 + miniboss_w * 0.18 + boss_w * 0.18);

		vec3 muted_accent = mix(vec3(0.82, 0.86, 0.92), accent_color, 0.36);
		float rim_alpha = clamp((rim_line * 0.09 + corner_glint * 0.14) * min(intensity, 1.2), 0.0, 0.15);
		graded = mix(graded, muted_accent, rim_alpha);

		COLOR = vec4(graded, 1.0);
	}
}
