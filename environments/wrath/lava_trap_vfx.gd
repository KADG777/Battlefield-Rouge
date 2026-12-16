class_name LavaTrapVfx
extends Node3D
## Sharp obsidian-crystal eruption and molten sear burst when an enemy is
## knocked into Wrath lava. Deterministic (no global RNG consumption).

const LIFETIME := 0.72
const SHARD_COUNT := 7
const RING_SIDES := 8

var _elapsed := 0.0
var _shards: Array[Dictionary] = []
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _shard_mat: StandardMaterial3D
var _flash: OmniLight3D


static func spawn(parent: Node, world_position: Vector3) -> LavaTrapVfx:
	if parent == null or not is_instance_valid(parent):
		return null
	var vfx := LavaTrapVfx.new()
	vfx.name = "LavaTrapVfx"
	if parent is Node3D:
		vfx.position = (parent as Node3D).to_local(world_position + Vector3(0.0, 0.14, 0.0))
	parent.add_child(vfx)
	vfx.global_position = world_position + Vector3(0.0, 0.14, 0.0)
	vfx._play_sear_sfx()
	return vfx


func _ready() -> void:
	_build_ring()
	_build_shards()
	_build_flash()


func _process(delta: float) -> void:
	_elapsed += delta
	var t := clampf(_elapsed / LIFETIME, 0.0, 1.0)
	if is_instance_valid(_ring):
		var ring_t := clampf(_elapsed / 0.42, 0.0, 1.0)
		var ring_scale := lerpf(0.35, 2.35, 1.0 - pow(1.0 - ring_t, 2.2))
		_ring.scale = Vector3(ring_scale, maxf(0.18, 1.0 - ring_t * 0.72), ring_scale)
		_ring.rotation.y += delta * 1.4
		if _ring_mat != null:
			_ring_mat.albedo_color.a = clampf(1.0 - ring_t, 0.0, 1.0) * 0.88
			_ring_mat.emission_energy_multiplier = lerpf(4.8, 0.0, ring_t)
	if _shard_mat != null:
		_shard_mat.emission_energy_multiplier = lerpf(5.2, 0.4, t)
	for entry: Dictionary in _shards:
		var node := entry["node"] as MeshInstance3D
		if not is_instance_valid(node):
			continue
		var vel: Vector3 = entry["vel"]
		vel.y -= 13.5 * delta
		entry["vel"] = vel
		node.position += vel * delta
		node.rotation += (entry["spin"] as Vector3) * delta
		var shrink := clampf(1.0 - maxf(0.0, (t - 0.35) / 0.65), 0.04, 1.0)
		node.scale = (entry["base_scale"] as Vector3) * shrink
	if is_instance_valid(_flash):
		var flash_t := clampf(_elapsed / 0.30, 0.0, 1.0)
		_flash.light_energy = lerpf(5.8, 0.0, flash_t * flash_t)
	if _elapsed >= LIFETIME:
		queue_free()


func _build_ring() -> void:
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_ring_mat.albedo_color = Color(0.18, 0.06, 0.05, 0.9)
	_ring_mat.roughness = 0.28
	_ring_mat.metallic = 0.35
	_ring_mat.emission_enabled = true
	_ring_mat.emission = Color("ff5d1f")
	_ring_mat.emission_energy_multiplier = 4.8
	_ring = MeshInstance3D.new()
	_ring.mesh = _make_faceted_ring_mesh()
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)


func _build_shards() -> void:
	var shard_mesh := _make_crystal_prism_mesh()
	_shard_mat = StandardMaterial3D.new()
	_shard_mat.albedo_color = Color("1e1114")
	_shard_mat.roughness = 0.24
	_shard_mat.metallic = 0.42
	_shard_mat.emission_enabled = true
	_shard_mat.emission = Color("ff6a26")
	_shard_mat.emission_energy_multiplier = 5.2
	for i in SHARD_COUNT:
		var angle := TAU * float(i) / float(SHARD_COUNT) + 0.37
		var radial := Vector3(cos(angle), 0.0, sin(angle))
		var shard := MeshInstance3D.new()
		shard.mesh = shard_mesh
		shard.material_override = _shard_mat
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var h_scale := 0.24 + 0.08 * float(i % 3)
		var w_scale := 0.12 + 0.04 * float((i + 1) % 3)
		var base_scale := Vector3(w_scale, h_scale, w_scale * 0.82)
		shard.scale = base_scale
		shard.position = radial * 0.22 + Vector3(0.0, 0.10, 0.0)
		shard.rotation = Vector3(0.45 * sin(angle), angle, 0.35 * cos(angle))
		add_child(shard)
		var out_speed := 2.4 + 0.65 * float(i % 3)
		var up_speed := 4.4 + 0.85 * float((i * 2) % 3)
		_shards.append({
			"node": shard,
			"vel": radial * out_speed + Vector3(0.0, up_speed, 0.0),
			"spin": Vector3(4.5 + float(i % 3) * 1.6, 5.2, -3.8 - float(i % 2) * 1.9),
			"base_scale": base_scale,
		})


func _build_flash() -> void:
	_flash = OmniLight3D.new()
	_flash.position = Vector3(0.0, 0.75, 0.0)
	_flash.light_color = Color("ff702e")
	_flash.light_energy = 5.8
	_flash.omni_range = 8.5
	_flash.shadow_enabled = false
	add_child(_flash)


func _play_sear_sfx() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = _build_sear_wav()
	player.volume_db = -8.0
	player.max_distance = 38.0
	add_child(player)
	player.play()


static func _make_crystal_prism_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var tip_top := Vector3(0.0, 1.15, 0.0)
	var tip_bottom := Vector3(0.0, -0.75, 0.0)
	var mid: Array[Vector3] = [
		Vector3(0.65, 0.12, 0.0),
		Vector3(0.18, 0.22, 0.62),
		Vector3(-0.56, 0.08, 0.34),
		Vector3(-0.48, 0.18, -0.45),
		Vector3(0.24, 0.05, -0.58),
	]
	for i in mid.size():
		var a := mid[i]
		var b := mid[(i + 1) % mid.size()]
		for p in [tip_top, a, b, tip_bottom, b, a]:
			st.add_vertex(p)
	st.generate_normals()
	return st.commit()


static func _make_faceted_ring_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in RING_SIDES:
		var a0 := TAU * float(i) / float(RING_SIDES)
		var a1 := TAU * float(i + 1) / float(RING_SIDES)
		var in0 := Vector3(cos(a0) * 0.62, 0.04, sin(a0) * 0.62)
		var in1 := Vector3(cos(a1) * 0.62, 0.04, sin(a1) * 0.62)
		var ridge0 := Vector3(cos(a0) * 0.92, 0.36, sin(a0) * 0.92)
		var ridge1 := Vector3(cos(a1) * 0.92, 0.36, sin(a1) * 0.92)
		var out0 := Vector3(cos(a0) * 1.16, 0.02, sin(a0) * 1.16)
		var out1 := Vector3(cos(a1) * 1.16, 0.02, sin(a1) * 1.16)
		for p in [in0, ridge1, in1, in0, ridge0, ridge1, ridge0, out1, ridge1, ridge0, out0, out1]:
			st.add_vertex(p)
	st.generate_normals()
	return st.commit()


static func _build_sear_wav() -> AudioStreamWAV:
	const RATE := 22050
	const DURATION := 0.38
	var samples := int(RATE * DURATION)
	var data := PackedByteArray()
	data.resize(samples * 2)
	var lfsr := 0x5A17
	for i in samples:
		var t := float(i) / float(RATE)
		var env := exp(-t * 8.5)
		lfsr = (lfsr >> 1) ^ (0xB400 if (lfsr & 1) != 0 else 0)
		var hiss := (float(lfsr & 0xFF) / 127.5 - 1.0) * 0.48
		var crack := sin(TAU * (165.0 - 95.0 * (t / DURATION)) * t) * 0.42
		var chime := sin(TAU * 690.0 * t) * exp(-t * 24.0) * 0.25
		var value := clampi(int((hiss + crack + chime) * env * 28000.0), -32767, 32767)
		data.encode_s16(i * 2, value)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav
