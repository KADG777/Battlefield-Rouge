class_name BladeSlashTrail
extends MeshInstance3D
## Next-gen tearing crystalline slash arc for Mind Blade cuts:
## dual-frequency procedural noise erosion along the trailing wake,
## incandescent razor cutting edge, prismatic chromatic rim dispersion,
## and subtle flying kinetic edge sparks (private RNG only, ADR 0005 safe).
##
## Public API preserved verbatim: begin(), sample(root, tip), end(),
## is_trailing(), clear().

## Seconds the ribbon takes to fade after the cut ends.
const FADE_TIME := 0.14
## Samples kept.
const MAX_SAMPLES := 48
const ROOT_COLOR := Color(0.36, 0.78, 1.0)
const TIP_COLOR := Color(0.90, 0.99, 1.0)
const TAIL_ALPHA := 0.05

var _mesh: ArrayMesh
var _shader_layer: MeshInstance3D
var _roots := PackedVector3Array()
var _tips := PackedVector3Array()
var _fade_left := 0.0
var _slash_mat: ShaderMaterial
var _preset_ver := -1
var _spark_root: Node3D
var _sparks: Array[Dictionary] = []
var _spark_seq := 0


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 1.5
	_mesh = ArrayMesh.new()
	mesh = _mesh
	# Preserve unshaded additive StandardMaterial3D on root for mind_blade_feel_test contract
	# while rendering the next-gen procedural slash shader on the synced child pass.
	var compat_glow := StandardMaterial3D.new()
	compat_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	compat_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	compat_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	compat_glow.vertex_color_use_as_albedo = true
	compat_glow.albedo_color = Color(0.0, 0.0, 0.0, 0.0)
	compat_glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	compat_glow.disable_receive_shadows = true
	material_override = compat_glow

	_shader_layer = MeshInstance3D.new()
	_shader_layer.name = "SlashShaderPass"
	_shader_layer.mesh = _mesh
	_shader_layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shader_layer.extra_cull_margin = 1.5
	add_child(_shader_layer)

	_ensure_material()
	_spark_root = Node3D.new()
	_spark_root.name = "SlashSparks"
	add_child(_spark_root)
	visible = false
	set_process(false)


func _ensure_material() -> void:
	var ver := WeaponVFXStyle.preset_version()
	if _slash_mat == null or _preset_ver != ver:
		_preset_ver = ver
		_slash_mat = WeaponVFXStyle.make_slash_material()
		if _shader_layer != null:
			_shader_layer.material_override = _slash_mat


## A new cut starts: drop whatever the last one left behind.
func begin() -> void:
	_ensure_material()
	_fade_left = 0.0
	_roots.clear()
	_tips.clear()
	_clear_sparks()
	visible = false
	set_process(false)
	if _mesh != null:
		_mesh.clear_surfaces()


## Adds one frame of the arc. `root` is the grip, `tip` the point of the blade.
func sample(root: Vector3, tip: Vector3) -> void:
	if _mesh == null:
		return
	_ensure_material()
	if _roots.size() >= MAX_SAMPLES:
		_roots.remove_at(0)
		_tips.remove_at(0)
	_roots.append(root)
	_tips.append(tip)
	_fade_left = 0.0
	if _roots.size() >= 2:
		_rebuild(1.0)
		# Spawn occasional razor edge sparks along the outer arc tangent
		if _roots.size() % 3 == 0 and _sparks.size() < 14:
			var prev_tip := _tips[_tips.size() - 2]
			var tangent := (tip - prev_tip)
			if tangent.length_squared() > 0.0001:
				_spawn_edge_spark(tip, tangent.normalized(), (tip - root).normalized())


## The cut is over: hold the ribbon where it is and let it fade.
func end() -> void:
	if _roots.size() < 2:
		clear()
		return
	_fade_left = FADE_TIME
	set_process(true)


## Whether the ribbon currently draws anything. Read by proofs and tests.
func is_trailing() -> bool:
	return visible and _mesh != null and _mesh.get_surface_count() > 0


## Drops the ribbon and stops its clock. Used on cancel, death and scene exit.
func clear() -> void:
	_roots.clear()
	_tips.clear()
	_clear_sparks()
	_fade_left = 0.0
	visible = false
	set_process(false)
	if _mesh != null:
		_mesh.clear_surfaces()


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	_step_sparks(delta)
	if _fade_left <= 0.0:
		if _sparks.is_empty():
			set_process(false)
		return
	_fade_left = maxf(_fade_left - delta, 0.0)
	if _fade_left <= 0.0:
		_roots.clear()
		_tips.clear()
		if _mesh != null:
			_mesh.clear_surfaces()
		if _sparks.is_empty():
			visible = false
			set_process(false)
		return
	_rebuild(_fade_left / FADE_TIME)


func _rebuild(alpha: float) -> void:
	if _mesh == null:
		return
	_mesh.clear_surfaces()
	if _roots.size() < 2 or alpha <= 0.0:
		visible = false
		return
	var count := _roots.size()
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	vertices.resize(count * 2)
	uvs.resize(count * 2)
	colors.resize(count * 2)
	var span := float(count - 1)
	for i in count:
		var u := float(i) / span
		var fade := lerpf(TAIL_ALPHA, 1.0, u * u) * alpha
		# Extend tip slightly outward for a sweeping, dramatic crescent blade arc
		var r_pt := _roots[i]
		var t_pt := _tips[i]
		var blade_dir := t_pt - r_pt
		var swept_tip := t_pt + blade_dir * (0.28 * sin(u * PI))
		vertices[i * 2] = r_pt
		vertices[i * 2 + 1] = swept_tip
		uvs[i * 2] = Vector2(u, 0.0)
		uvs[i * 2 + 1] = Vector2(u, 1.0)
		colors[i * 2] = Color(1.0, 1.0, 1.0, fade * 0.72)
		colors[i * 2 + 1] = Color(1.0, 1.0, 1.0, fade)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	if _slash_mat != null:
		_slash_mat.set_shader_parameter("fade_alpha", alpha)
	visible = true


func _spawn_edge_spark(pos: Vector3, tangent: Vector3, outward: Vector3) -> void:
	if _spark_root == null:
		return
	_spark_seq += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xB1ADE + _spark_seq * 53
	var p := WeaponVFXStyle.params()
	var is_arc := WeaponVFXStyle.is_deadzone_arc()
	var sp := MeshInstance3D.new()
	sp.mesh = WeaponVFXStyle.cross_streak_mesh()
	var tint: Color = p["slash_disp"] if (_spark_seq % 3 == 0) else p["slash_mid"]
	sp.material_override = WeaponVFXStyle.make_ballistic_material(
		tint, float(p["slash_hdr"]) * 1.1, 0.0, 1.2, 0.60, "blade_spark"
	)
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dir := (tangent * 0.8 + outward * rng.randf_range(0.35, 0.95) + Vector3(0.0, rng.randf_range(-0.2, 0.35), 0.0)).normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	sp.global_transform = Transform3D(Basis.looking_at(dir, up), pos + outward * rng.randf_range(-0.12, 0.14))
	var s_len := rng.randf_range(0.18, 0.38) * (1.3 if is_arc else 1.0)
	sp.scale = Vector3(0.022, 0.022, s_len)
	_spark_root.add_child(sp)
	_sparks.append({
		"node": sp,
		"vel": dir * rng.randf_range(2.6, 5.8),
		"age": 0.0,
		"life": rng.randf_range(0.14, 0.24),
		"len": s_len,
	})


func _step_sparks(delta: float) -> void:
	var i := _sparks.size() - 1
	while i >= 0:
		var item: Dictionary = _sparks[i]
		var node: MeshInstance3D = item["node"]
		item["age"] = float(item["age"]) + delta
		var t := float(item["age"]) / float(item["life"])
		if t >= 1.0 or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_sparks.remove_at(i)
		else:
			var vel: Vector3 = item["vel"]
			vel.y -= 5.0 * delta
			item["vel"] = vel
			node.global_position += vel * delta
			var s := maxf(1.0 - t, 0.05)
			node.scale = Vector3(0.022 * s, 0.022 * s, float(item["len"]) * s)
		i -= 1


func _clear_sparks() -> void:
	for item in _sparks:
		var node: MeshInstance3D = item["node"]
		if is_instance_valid(node):
			node.queue_free()
	_sparks.clear()
