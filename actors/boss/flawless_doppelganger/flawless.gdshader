shader_type spatial;
uniform vec4 base_color : source_color = vec4(0.91,0.94,0.97,1.0);
uniform float print_cutoff = -100.0;
uniform float emission_strength = 0.12;
uniform float guard = 0.0;
uniform float shattered = 0.0;
varying float world_y;
varying vec3 local_pos;
void vertex() {
 world_y = (MODEL_MATRIX * vec4(VERTEX,1.0)).y;
 local_pos = VERTEX;
}
void fragment() {
 if (world_y < print_cutoff) discard;
 float band = 1.0-smoothstep(0.0,0.08,abs(world_y-print_cutoff));
 float fresnel = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),4.0);
 float seam_a = abs(sin(local_pos.y*13.0 + local_pos.x*9.0 - local_pos.z*7.0));
 float seam_b = abs(cos(local_pos.y*7.5 - local_pos.x*11.5 + local_pos.z*10.5));
 float crack = (1.0 - smoothstep(0.0, 0.09, min(seam_a, seam_b))) * clamp(shattered, 0.0, 1.0);
 vec3 obsidian = vec3(0.06, 0.07, 0.09);
 vec3 gold_seam = vec3(0.95, 0.87, 0.70);
 ALBEDO = mix(base_color.rgb, obsidian, clamp(shattered, 0.0, 1.0) * 0.78);
 METALLIC = mix(0.74, 0.34, clamp(shattered, 0.0, 1.0));
 ROUGHNESS = mix(0.055, 0.42, clamp(shattered, 0.0, 1.0));
 SPECULAR = 0.85;
 vec3 base_em = vec3(0.88,0.95,1.0)*(emission_strength+band*4.0+fresnel*(0.12+guard));
 vec3 crack_em = gold_seam * (crack * 2.6 + fresnel * clamp(shattered, 0.0, 1.0) * 0.85);
 EMISSION = base_em + crack_em;
}
