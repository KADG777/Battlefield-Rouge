shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

#include "res://assets/shaders/vfx_boon_common.gdshaderinc"

// Sloth Refractive Amber Time-Lag Membrane & Clock-Tick Wave Shader
// Used for both SlothWave (ground temporal wave disc, mode_dome = 0.0)
// and SlothAmberField (refractive stasis dome, mode_dome = 1.0).
// Eliminates the 24 spinning orange boxes and flat yellow plastic bubble.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

uniform float progress : hint_range(0.0, 1.0) = 0.25;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float mode_dome : hint_range(0.0, 1.0) = 0.0;
uniform float style_mode : hint_range(0.0, 1.0) = 0.0;
uniform float time_offset = 0.0;
uniform vec4 amber_deep : source_color = vec4(0.32, 0.14, 0.02, 1.0);
uniform vec4 amber_gold : source_color = vec4(0.98, 0.68, 0.16, 1.0);
uniform vec4 glint_color : source_color = vec4(1.0, 0.94, 0.72, 1.0);
uniform float intensity : hint_range(0.0, 3.0) = 1.15;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float t = TIME * 0.42 + time_offset; // Slow viscous temporal clock.

	if (mode_dome < 0.5) {
		// GROUND TIME-LAG WAVE DISC (replaces 24 spinning boxes in SlothWave)
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		if (r >= 0.88) {
			discard;
		}
		float edge_kill = pow(smoothstep(0.88, 0.66, r), 1.5);
		vec2 dir = r > 1e-4 ? (p / r) : vec2(1.0, 0.0);
		float ang = atan(dir.y, dir.x);

		float wave_r = mix(0.14, 0.78, progress);
		float warp = vfx_fbm3(dir * 3.5 + vec2(t * 0.3, -t * 0.2));
		float r_w = r + (warp - 0.5) * 0.045;

		// Primary refractive wave lip + inner astrolabe clock-dial hairline + 12/60 ticks.
		float main_wave = exp(-pow((r_w - wave_r) / 0.068, 2.0));
		float inner_ring = exp(-pow((r_w - wave_r * 0.80) / 0.015, 2.0));
		float major_tick = smoothstep(0.92, 0.99, cos(ang * 12.0 + t * 0.35));
		float minor_tick = smoothstep(0.88, 0.98, cos(ang * 60.0 - t * 0.25)) * 0.45;
		float tick_band = exp(-pow((r_w - wave_r * 0.89) / 0.045, 2.0)) * (major_tick + minor_tick);

		// Suspended crystalline golden dust motes trapped inside the time-lag sheet.
		vec2 dust_cell = vfx_voronoi_caustics(p * 11.0 + vec2(t * 0.15, -t * 0.12), t * 0.4);
		float motes = smoothstep(0.16, 0.03, dust_cell.y) * smoothstep(wave_r + 0.04, wave_r - 0.18, r);
		float sheet = smoothstep(wave_r + 0.05, wave_r - 0.22, r_w) * smoothstep(0.0, 0.14, r);

		// Viscous golden screen-space temporal warp refraction (strictly zero before r=0.88).
		vec2 refract_off = (dir * main_wave * 0.018 + vec2(warp - 0.5) * 0.008) * mix(1.0, 1.45, style_mode) * fade * edge_kill;
		vec3 bg = vfx_refract_screen(screen_tex, SCREEN_UV, refract_off, mix(0.06, 0.36, style_mode));

		// B-A: Restrained refractive amber glass + carved clock-dial micro-ticks + suspended dust.
		vec3 ba_col = mix(bg * vec3(1.04, 0.93, 0.72), amber_deep.rgb * 0.7, clamp(sheet * 0.38, 0.0, 0.7))
			+ amber_gold.rgb * (main_wave * 0.92 + inner_ring * 0.78 + tick_band * 0.85)
			+ glint_color.rgb * (motes * 1.45 + main_wave * major_tick * 0.65);

		// B-B: High-contrast prismatic chrono-ripple with iridescent amber-cyan edge split.
		vec3 prism = vfx_prism_spectrum(r * 1.5 + ang * 0.159 - t * 0.4);
		vec3 bb_col = mix(bg * vec3(1.06, 0.90, 0.78), amber_deep.rgb, clamp(sheet * 0.32, 0.0, 0.65))
			+ mix(amber_gold.rgb, prism, 0.38) * (main_wave * 1.35 + inner_ring * 1.2 + tick_band * 1.35)
			+ mix(glint_color.rgb, prism, 0.25) * (motes * 1.9 + main_wave * 0.8);

		ALBEDO = mix(ba_col, bb_col, style_mode) * intensity;
		float a = clamp(sheet * 0.28 + main_wave * 0.76 + inner_ring * 0.68 + tick_band * 0.62 + motes * 0.7, 0.0, 0.92);
		ALPHA = a * fade * edge_kill;
	} else {
		// STASIS DOME (replaces flat yellow plastic SphereMesh in SlothAmberField)
		vec3 ndir = normalize(local_pos + vec3(1e-5));
		float az = atan(ndir.z, ndir.x);
		float el = ndir.y;
		float fres = vfx_fresnel(NORMAL, VIEW, mix(2.6, 1.9, style_mode));

		// Equatorial astrolabe clock band + hexagonal amber crystal lattice on grazing edge.
		vec2 hex = vfx_hex_grid(vec2(az * 4.2, el * 6.5 - t * 0.22));
		float hex_line = 1.0 - smoothstep(0.02, 0.075, hex.x);
		float eq_band = exp(-pow((el - 0.12) / 0.045, 2.0));
		float ticks = smoothstep(0.86, 0.98, cos(az * 24.0 + t * 0.4));
		float dust = vfx_fbm3(vec2(az * 3.0, el * 4.5 + t * 0.35));

		vec2 refract_off = NORMAL.xy * 0.020 * mix(1.0, 1.5, style_mode) * (0.35 + 0.65 * fres) * fade;
		vec3 bg = vfx_refract_screen(screen_tex, SCREEN_UV, refract_off, mix(0.05, 0.38, style_mode));

		// Ground skirt fade so the dome settles smoothly on the stone floor.
		float ground_skirt = smoothstep(-0.22, 0.08, el);

		vec3 ba_col = mix(bg * vec3(1.03, 0.95, 0.80), amber_deep.rgb * 0.65, clamp(fres * 0.45, 0.0, 0.72))
			+ amber_gold.rgb * (fres * 1.15 + hex_line * fres * 0.72 + eq_band * (0.55 + 0.65 * ticks))
			+ glint_color.rgb * (pow(fres, 3.0) * 0.85 + dust * eq_band * 0.45);

		vec3 prism = vfx_prism_spectrum(az * 0.318 + el * 1.4 - t * 0.35);
		vec3 bb_col = mix(bg * vec3(1.05, 0.92, 0.86), amber_deep.rgb * 0.8, clamp(fres * 0.4, 0.0, 0.7))
			+ mix(amber_gold.rgb, prism, 0.42) * (fres * 1.6 + hex_line * (0.35 + 0.9 * fres) + eq_band * (0.85 + ticks))
			+ mix(glint_color.rgb, prism, 0.25) * (pow(fres, 2.2) * 1.25);

		ALBEDO = mix(ba_col, bb_col, style_mode) * intensity;
		float a = clamp(0.10 + fres * 0.62 + hex_line * fres * 0.35 + eq_band * 0.42, 0.0, 0.86);
		ALPHA = a * fade * ground_skirt;
	}
}
