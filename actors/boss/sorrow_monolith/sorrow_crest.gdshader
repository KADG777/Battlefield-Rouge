shader_type spatial;
render_mode cull_disabled, shadows_disabled, diffuse_burley, specular_schlick_ggx;

instance uniform float wave_radius = 0.0;
instance uniform float crest_height = 1.6;
instance uniform vec4 pool_shape;
instance uniform vec4 pool_x;
instance uniform vec4 pool_z;
instance uniform float visibility = 1.0;
instance uniform vec4 water_color : source_color = vec4(0.014, 0.045, 0.075, 1.0);
varying vec3 local_crest;
varying vec2 pool_coordinate;
varying float crest_peak;

void vertex() {
	float section = UV.y;
	float arc = UV.x * 6.283185;
	float swell = 0.82 + 0.13 * sin(arc * 7.0) + 0.04 * cos(arc * 17.0)
		+ 0.01 * sin(arc * 31.0 + wave_radius * 0.45);
	crest_peak = crest_height * swell;
	float height = VERTEX.y * crest_height * swell;
	float radius = max(0.02, wave_radius + section - height * 0.35);
	vec2 radial = VERTEX.xz;
	// Stretch the smooth profile normal along with the sloping water surface.
	float rise = -dot(NORMAL.xz, radial) * crest_peak;
	float run = NORMAL.y - rise * 0.35;
	NORMAL = normalize(vec3(-radial.x * rise, run, -radial.y * rise));
	VERTEX = vec3(VERTEX.x * radius, height, VERTEX.z * radius);
	local_crest = VERTEX;
	vec4 world = MODEL_MATRIX * vec4(VERTEX, 1.0);
	pool_coordinate = vec2(dot(pool_x, world), dot(pool_z, world));
}

void fragment() {
	if (pool_shape.x > 0.0) {
		bool inside_hall = pool_coordinate.y < 0.0 && pool_coordinate.y >= pool_shape.w
			&& abs(pool_coordinate.x) < pool_shape.z;
		if (!inside_hall && length(pool_coordinate / pool_shape.xy) > 1.0) { discard; }
	}
	float height = local_crest.y / crest_height;
	float lip = local_crest.y / max(0.01, crest_peak);
	float threads = sin(local_crest.x * 5.4 + local_crest.z * 3.1 + height * 24.0 - wave_radius * 4.3)
		+ 0.34 * sin(local_crest.z * 12.0 - local_crest.x * 6.0 - height * 17.0);
	vec3 surface_normal = normalize(NORMAL);
	NORMAL = dot(surface_normal, VIEW) < 0.0 ? -surface_normal : surface_normal;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float foam = smoothstep(0.85, 0.99, lip + 0.042 * threads)
		* mix(0.42, 0.75, smoothstep(-0.37, 0.86, threads));
	ALBEDO = mix(water_color.rgb, vec3(0.12, 0.17, 0.21), foam);
	METALLIC = mix(0.32, 0.02, foam);
	ROUGHNESS = mix(0.16, 0.5, foam);
	SPECULAR = mix(0.74, 0.34, foam);
	EMISSION = vec3(0.027, 0.041, 0.058) * (edge * 0.7 + height * 0.43)
		+ vec3(0.067, 0.084, 0.10) * foam;
	ALPHA = (0.46 + edge * 0.20 + foam * 0.24) * smoothstep(0.04, 0.42, lip) * visibility;
}
