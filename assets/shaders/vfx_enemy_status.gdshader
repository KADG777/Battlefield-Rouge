shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/vfx_enemy_common.gdshaderinc"

// Matte Obsidian x Faceted Crystal Enemy Status & Elite Halo Shader.
// Noise-modulated CLEARCOAT in [0.25, 0.62] replaces flat glazed candy coat.
// 0 = Erosion water-crystal growth clinging to enemy
// 1 = CrystalSlumber faceted frost-obsidian freeze cage
// 2 = Elite / Miniboss / Affix carved obsidian-gold crown halo
uniform int status_mode = 0;
uniform float preset_surge : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 1.0) = 1.0;
uniform vec4 primary_color : source_color = vec4(0.12, 0.65, 0.95, 1.0);
uniform vec4 rim_color : source_color = vec4(0.75, 0.96, 1.0, 1.0);

varying vec3 v_local;

void vertex() {
	v_local = VERTEX;
}

void fragment() {
	float t = TIME;
	float surge = preset_surge;
	float hdr = mix(1.0, 1.38, surge);

	vec3 n = vfx_flat_facet_normal(VERTEX, NORMAL);
	vec3 view_dir = normalize(VIEW);
	if (dot(n, view_dir) < 0.0) {
		n = -n;
	}
	NORMAL = n;
	float ndv = clamp(dot(n, view_dir), 0.0, 1.0);
	float fres = vfx_fresnel(ndv, 2.9);
	vec3 n_w = normalize((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 v_w = normalize((INV_VIEW_MATRIX * vec4(view_dir, 0.0)).xyz);
	float glint = vfx_studio_glint(reflect(-v_w, n_w));
	float micro_grain = vfx_fbm3(v_local * 8.5);

	if (status_mode == 0) {
		// EROSION: Creeping abyssal water-crystal fracture veins
		vec2 vor = vfx_voronoi2(v_local.xy * 7.5 + vec2(v_local.z * 5.0, -t * 1.4));
		float vein = 1.0 - smoothstep(0.02, 0.22, vor.y);
		float pulse = 0.78 + 0.22 * sin(t * 5.2 + v_local.y * 8.0);
		ALBEDO = vec3(0.012, 0.036, 0.062);
		METALLIC = 0.20;
		ROUGHNESS = mix(0.24, 0.48, micro_grain);
		CLEARCOAT = mix(0.25, 0.60, clamp((1.0 - micro_grain) * 0.6 + fres * 0.4, 0.0, 1.0));
		CLEARCOAT_ROUGHNESS = 0.22;
		EMISSION = (primary_color.rgb * (vein * 1.9 + 0.55) + rim_color.rgb * (fres * 2.4 + glint * 0.45))
			* pulse * (0.65 + 0.45 * intensity) * hdr;
		ALPHA = clamp(0.62 + fres * 0.34 + vein * 0.22, 0.0, 0.96);

	} else if (status_mode == 1) {
		// CRYSTAL SLUMBER: Translucent refractive stasis ice-obsidian prism cage
		vec2 frost = vfx_voronoi2(v_local.xy * 5.0 + vec2(0.0, v_local.z * 4.5));
		float internal_crack = 1.0 - smoothstep(0.01, 0.14, frost.y);
		ALBEDO = mix(vec3(0.032, 0.10, 0.14), primary_color.rgb * 0.36, 0.45);
		METALLIC = 0.18;
		ROUGHNESS = mix(0.22, 0.46, micro_grain);
		SPECULAR = 0.72;
		CLEARCOAT = mix(0.25, 0.62, clamp((1.0 - micro_grain) * 0.6 + fres * 0.4, 0.0, 1.0));
		CLEARCOAT_ROUGHNESS = 0.18;
		EMISSION = (primary_color.rgb * (internal_crack * 1.6 + 0.42) + rim_color.rgb * (fres * 2.2 + glint * 0.50)) * hdr;
		ALPHA = clamp((0.38 + fres * 0.48 + internal_crack * 0.26) * clamp(intensity, 0.0, 1.0), 0.0, 0.92);

	} else {
		// ELITE / MINIBOSS / AFFIX HALO: Carved matte obsidian crown ring with inlaid HDR filigree
		float ang = atan(v_local.z, v_local.x);
		float notch = smoothstep(0.25, 0.88, cos(ang * 8.0 + t * 1.8) * 0.5 + 0.5);
		float bevel = pow(1.0 - abs(n.y), 1.6);
		ALBEDO = vec3(0.022, 0.024, 0.032);
		METALLIC = 0.74;
		ROUGHNESS = mix(0.24, 0.46, micro_grain);
		CLEARCOAT = mix(0.25, 0.58, clamp((1.0 - micro_grain) * 0.55 + bevel * 0.45, 0.0, 1.0));
		CLEARCOAT_ROUGHNESS = 0.20;
		EMISSION = (primary_color.rgb * (0.95 + notch * 1.45) + rim_color.rgb * (fres * 1.85 + glint * 0.45 + bevel * 0.45)) * clamp(intensity, 0.0, 1.5) * hdr;
		ALPHA = clamp((0.88 + fres * 0.12) * clamp(intensity, 0.0, 1.0), 0.0, 1.0);
	}
}
