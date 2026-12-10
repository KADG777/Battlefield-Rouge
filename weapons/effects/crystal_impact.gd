class_name CrystalImpact
extends Node3D
## Layered crystal-armor & weakpoint-crit impact burst:
##   - 8 primary cleaved obsidian PrismMesh shards with PBR + glowing fracture
##     seam shader (direct children of CrystalImpact, preserving obsidian_pistol_test)
##   - Sibling _CrystalBurstOverlay (spawned on parent like GlintLight) providing
##     instant AgX white-hot star flash, refracting prism shock-rings (double
##     chromatic dispersion on weakpoint crit), and velocity-stretched spark needles.
## Preserves all deterministic private-RNG tests (seed_used, scale_used,
## shard_velocities, alive, deflect_alive) per ADR 0005.

const MAX_ALIVE := 24
const SHARDS := 8
const LIFETIME := 0.45
const SEED := 0x0B51D
## A headshot spray is bigger and starts faster.
const HEADSHOT_SCALE := 1.45
## Short unshadowed point light so the hit reads at range.
const GLINT_TIME := 0.075
const GLINT_ENERGY := 4.4
const GLINT_RANGE := 2.4
const GLINT_COLOR := Color(0.56, 0.88, 1.0)
const CRIT_GLINT_COLOR := Color(1.0, 0.82, 0.42)
const DEFLECT_COLOR := Color(1.0, 0.84, 0.44)

static var alive := 0
static var deflect_alive := 0
static var _spawn_seq := 0
static var _shard_prism_a: PrismMesh
static var _shard_prism_b: PrismMesh


class GlintLight extends OmniLight3D:
	var _left := GLINT_TIME
	var _total := GLINT_TIME
	var _peak := GLINT_ENERGY

	func _init(color: Color, energy: float, range_m: float, duration: float) -> void:
		process_mode = Node.PROCESS_MODE_PAUSABLE
		light_color = color
		light_energy = energy
		omni_range = range_m
		shadow_enabled = false
		_left = duration
		_total = maxf(duration, 0.001)
		_peak = energy

	func _process(delta: float) -> void:
		if get_tree().paused:
			return
		_left = maxf(_left - delta, 0.0)
		if _left <= 0.0:
			queue_free()
			return
		light_energy = _peak * (_left / _total)


class _CrystalBurstOverlay extends Node3D:
	var _age := 0.0
	var _life := 0.34
	var _is_headshot := false
	var _is_deflect := false
	var _flash: MeshInstance3D
	var _flash_mat: ShaderMaterial
	var _ring: MeshInstance3D
	var _ring_mat: ShaderMaterial
	var _crit_ring: MeshInstance3D
	var _crit_ring_mat: ShaderMaterial
	var _sparks: Array[MeshInstance3D] = []
	var _vels: Array[Vector3] = []
	var _scale_used := 1.0

	func setup(
		point: Vector3,
		normal: Vector3,
		headshot: bool,
		deflect: bool,
		seed_val: int
	) -> void:
		process_mode = Node.PROCESS_MODE_PAUSABLE
		global_position = point + normal * 0.04
		_is_headshot = headshot
		_is_deflect = deflect
		_scale_used = HEADSHOT_SCALE if headshot else 1.0
		_life = 0.28 if deflect else (0.38 if headshot else 0.30)

		var p := WeaponVFXStyle.params()
		var is_arc := WeaponVFXStyle.is_deadzone_arc()
		var outward := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
		var up_ref := Vector3.UP if absf(outward.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
		var ring_basis := Basis.looking_at(outward, up_ref)
		var phase := fmod(float(seed_val) * 3.71, 48.0)

		var outer_c: Color
		var mid_c: Color
		var core_c := Color(1.0, 0.99, 0.96)
		var hdr := float(p["impact_hdr"])
		if deflect:
			outer_c = Color(1.0, 0.54, 0.12)
			mid_c = DEFLECT_COLOR
			hdr *= 1.1
		elif headshot:
			outer_c = Color(1.0, 0.28, 0.06) if is_arc else Color(1.0, 0.56, 0.12)
			mid_c = Color(1.0, 0.86, 0.34)
			hdr *= float(p["crit_hdr_mul"]) * 1.15
		else:
			outer_c = Color(0.18, 0.64, 1.0)
			mid_c = Color(0.50, 0.94, 1.0)

		# 1. Instant AgX white-hot star flash
		_flash_mat = WeaponVFXStyle.make_impact_burst_material(
			outer_c, mid_c, core_c, 0.0, hdr * 1.25, true, phase
		)
		_flash_mat.set_shader_parameter("progress", 0.06)
		_flash = MeshInstance3D.new()
		_flash.mesh = WeaponVFXStyle.unit_quad_mesh()
		_flash.material_override = _flash_mat
		var base_f := 0.92 if headshot else (0.48 if deflect else 0.56)
		_flash.scale = Vector3.ONE * base_f * (1.22 if is_arc else 1.0)
		_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_flash)

		# 2. Primary refracting prism shockwave ring
		_ring_mat = WeaponVFXStyle.make_impact_burst_material(
			outer_c, mid_c, core_c, 1.0, hdr * 0.96, false, phase + 2.3
		)
		_ring_mat.set_shader_parameter("progress", 0.14)
		_ring_mat.set_shader_parameter("ring_thickness", 0.15 if headshot else 0.13)
		_ring = MeshInstance3D.new()
		_ring.mesh = WeaponVFXStyle.unit_quad_mesh()
		_ring.material_override = _ring_mat
		_ring.basis = ring_basis
		var base_r := 1.18 if headshot else (0.64 if deflect else 0.72)
		_ring.scale = Vector3.ONE * base_r * (1.18 if is_arc else 1.0)
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_ring)

		# 3. Secondary counter-tilted dispersion ring on weakpoint crit
		if headshot:
			_crit_ring_mat = WeaponVFXStyle.make_impact_burst_material(
				Color(0.24, 0.86, 1.0) if is_arc else Color(0.64, 0.36, 1.0),
				Color(1.0, 0.88, 0.42), core_c, 1.0, hdr * 0.92, false, phase + 7.9
			)
			_crit_ring_mat.set_shader_parameter("progress", 0.22)
			_crit_ring_mat.set_shader_parameter("dispersion", float(p["dispersion"]) * 1.8)
			_crit_ring = MeshInstance3D.new()
			_crit_ring.mesh = WeaponVFXStyle.unit_quad_mesh()
			_crit_ring.material_override = _crit_ring_mat
			_crit_ring.basis = ring_basis.rotated(ring_basis.x, 0.42)
			_crit_ring.scale = Vector3.ONE * (1.42 if is_arc else 1.24)
			_crit_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_crit_ring)

		# 4. Velocity-stretched HDR spark needles (especially dramatic on weakpoint crits)
		if not deflect:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_val + 0x7711
			var spark_n := (12 if headshot else 6)
			if is_arc:
				spark_n = int(round(float(spark_n) * 1.45))
			var sp_mat := WeaponVFXStyle.make_ballistic_material(
				mid_c, hdr * 1.15, 0.0, 1.45 if headshot else 0.85, 0.62,
				"cimp_overlay_sparks_" + ("crit" if headshot else "body")
			)
			for j in spark_n:
				var sp := MeshInstance3D.new()
				sp.mesh = WeaponVFXStyle.cross_streak_mesh()
				sp.material_override = sp_mat
				sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var sc := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.3, 1.1), rng.randf_range(-1, 1))
				var dir := (outward * 1.35 + sc).normalized()
				var u := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
				sp.basis = Basis.looking_at(dir, u)
				var slen := rng.randf_range(0.24, 0.56) * (1.35 if headshot else 0.95)
				sp.position = dir * rng.randf_range(0.06, 0.22)
				sp.scale = Vector3(0.030 if headshot else 0.022, 0.030 if headshot else 0.022, slen)
				add_child(sp)
				_sparks.append(sp)
				_vels.append(dir * rng.randf_range(3.6, 8.2) * _scale_used)

	func _process(delta: float) -> void:
		if get_tree().paused:
			return
		_age += delta
		if _age >= _life:
			queue_free()
			return
		var t := clampf(_age / _life, 0.0, 1.0)
		var ft := clampf(_age / 0.16, 0.0, 1.0)
		_flash.visible = ft < 1.0
		if _flash.visible:
			_flash_mat.set_shader_parameter("progress", ft)
		var rt := clampf(_age / 0.30, 0.0, 1.0)
		_ring.visible = rt < 1.0
		if _ring.visible:
			_ring_mat.set_shader_parameter("progress", clampf(0.12 + rt * 0.88, 0.0, 1.0))
			var base_r := 1.18 if _is_headshot else (0.64 if _is_deflect else 0.72)
			_ring.scale = Vector3.ONE * (base_r * lerpf(0.75, 1.42, pow(rt, 0.65)))
		if _crit_ring != null:
			var ct := clampf(_age / 0.34, 0.0, 1.0)
			_crit_ring.visible = ct < 1.0
			if _crit_ring.visible:
				_crit_ring_mat.set_shader_parameter("progress", clampf(0.18 + ct * 0.82, 0.0, 1.0))
				_crit_ring.scale = Vector3.ONE * (1.32 * lerpf(0.7, 1.55, pow(ct, 0.6)))
		for j in _sparks.size():
			_vels[j].y -= 8.5 * delta
			_sparks[j].position += _vels[j] * delta
			var st := maxf(1.0 - t * 1.35, 0.0)
			_sparks[j].visible = st > 0.02
			if _sparks[j].visible:
				_sparks[j].scale = Vector3(0.028 * st, 0.028 * st, 0.40 * st * _scale_used)


var _age := 0.0
var _pieces: Array[MeshInstance3D] = []
var _velocities: Array[Vector3] = []
var _spin: Array[Vector3] = []
## For tests: the private seed this burst used and the size multiplier it got.
var seed_used := 0
var scale_used := 1.0
var is_deflect := false
var is_headshot := false
var _lifetime := LIFETIME


static func spawn(parent: Node, point: Vector3, normal: Vector3, headshot := false) -> Node3D:
	if parent == null or alive >= MAX_ALIVE:
		return null
	var burst := load("res://weapons/effects/crystal_impact.gd").new() as CrystalImpact
	parent.add_child(burst)
	burst.global_position = point + normal * 0.025
	burst.is_headshot = headshot
	burst.scale_used = HEADSHOT_SCALE if headshot else 1.0
	alive += 1
	burst._build(normal)
	var p := WeaponVFXStyle.params()
	var g_col := CRIT_GLINT_COLOR if headshot else GLINT_COLOR
	var g_eng := GLINT_ENERGY * (float(p["crit_hdr_mul"]) if headshot else 1.0) * float(p["hdr_scale"])
	_spawn_glint(parent, point, g_col, g_eng)
	_spawn_overlay(parent, point, normal, headshot, false, burst.seed_used)
	return burst


static func spawn_deflect(parent: Node, point: Vector3, normal: Vector3) -> Node3D:
	if parent == null or deflect_alive >= MAX_ALIVE:
		return null
	var burst := load("res://weapons/effects/crystal_impact.gd").new() as CrystalImpact
	parent.add_child(burst)
	burst.global_position = point + normal * 0.025
	burst.is_deflect = true
	burst._lifetime = 0.26
	deflect_alive += 1
	burst._build_deflect(normal)
	_spawn_glint(parent, point, DEFLECT_COLOR, 3.6 * float(WeaponVFXStyle.params()["hdr_scale"]))
	_spawn_overlay(parent, point, normal, false, true, burst.seed_used)
	return burst


## The velocities of every shard, for the determinism/randomisation test.
func shard_velocities() -> PackedVector3Array:
	var out := PackedVector3Array()
	for velocity in _velocities:
		out.append(velocity)
	return out


static func _ensure_prism_meshes() -> void:
	if _shard_prism_a == null:
		_shard_prism_a = PrismMesh.new()
		_shard_prism_a.left_to_right = 0.28
		_shard_prism_a.size = Vector3(0.068, 0.145, 0.042)
	if _shard_prism_b == null:
		_shard_prism_b = PrismMesh.new()
		_shard_prism_b.left_to_right = 0.72
		_shard_prism_b.size = Vector3(0.054, 0.125, 0.036)


func _build(normal: Vector3) -> void:
	_ensure_prism_meshes()
	var rng := RandomNumberGenerator.new()
	_spawn_seq += 1
	seed_used = SEED + _spawn_seq
	rng.seed = seed_used
	var outward := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP

	# Physical mirror-faceted obsidian crystal shards with glowing cleaved fracture seams
	var dark_shard_mat := WeaponVFXStyle.make_crystal_shard_material(
		Color(0.28, 0.78, 1.0) if not is_headshot else Color(1.0, 0.74, 0.24),
		Color(0.46, 0.92, 1.0) if not is_headshot else Color(1.0, 0.88, 0.42),
		Color(0.022, 0.030, 0.048, 1.0),
		1.55 if is_headshot else 1.05,
		"cimp_dark_" + ("crit" if is_headshot else "body")
	)
	var bright_shard_mat := WeaponVFXStyle.make_crystal_shard_material(
		Color(0.48, 0.94, 1.0) if not is_headshot else Color(1.0, 0.46, 0.14),
		Color(0.86, 0.96, 1.0) if not is_headshot else Color(1.0, 0.94, 0.62),
		Color(0.045, 0.065, 0.098, 1.0),
		1.95 if is_headshot else 1.30,
		"cimp_glint_" + ("crit" if is_headshot else "body")
	)

	# Exactly SHARDS (8) direct PrismMesh children — preserves obsidian_pistol_test verbatim
	for i in SHARDS:
		var piece := MeshInstance3D.new()
		piece.mesh = _shard_prism_a if i % 2 == 0 else _shard_prism_b
		piece.material_override = dark_shard_mat if i % 2 == 0 else bright_shard_mat
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.rotation = Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU
		add_child(piece)
		_pieces.append(piece)
		var scatter := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.2, 1.2), rng.randf_range(-1, 1))
		_velocities.append((outward * 1.5 + scatter).normalized() * rng.randf_range(1.5, 4.0) * scale_used)
		_spin.append(Vector3(rng.randf_range(-9, 9), rng.randf_range(-9, 9), rng.randf_range(-9, 9)))


func _build_deflect(normal: Vector3) -> void:
	var p := WeaponVFXStyle.params()
	var is_arc := WeaponVFXStyle.is_deadzone_arc()
	var rng := RandomNumberGenerator.new()
	_spawn_seq += 1
	seed_used = SEED + _spawn_seq
	rng.seed = seed_used
	var outward := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP

	var spark_mat := WeaponVFXStyle.make_ballistic_material(
		DEFLECT_COLOR, float(p["impact_hdr"]) * 1.25, 0.0, 1.25, 0.60, "deflect_sparks"
	)

	for i in 10:
		var piece := MeshInstance3D.new()
		piece.mesh = WeaponVFXStyle.cross_streak_mesh()
		piece.material_override = spark_mat
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var scatter := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 1.0), rng.randf_range(-1, 1))
		var direction := (outward * 1.8 + scatter).normalized()
		var up := Vector3.UP if absf(direction.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
		piece.basis = Basis.looking_at(direction, up)
		var needle_len := rng.randf_range(0.26, 0.50) * (1.28 if is_arc else 1.0)
		piece.scale = Vector3(0.032, 0.032, needle_len)
		add_child(piece)
		_pieces.append(piece)
		_velocities.append(direction * rng.randf_range(3.2, 6.8))
		_spin.append(Vector3.ZERO)


static func _spawn_glint(parent: Node, point: Vector3, color: Color, energy: float) -> void:
	if not parent.is_inside_tree():
		return
	var light := GlintLight.new(color, energy, GLINT_RANGE, GLINT_TIME)
	parent.add_child(light)
	light.global_position = point


static func _spawn_overlay(
	parent: Node, point: Vector3, normal: Vector3,
	headshot: bool, deflect: bool, seed_val: int
) -> void:
	if not parent.is_inside_tree():
		return
	var overlay := _CrystalBurstOverlay.new()
	parent.add_child(overlay)
	overlay.setup(point, normal, headshot, deflect, seed_val)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	_age += delta
	if _age >= _lifetime:
		queue_free()
		return
	var t := clampf(_age / _lifetime, 0.0, 1.0)
	var shrink := (1.0 - t * t) * scale_used
	for i in _pieces.size():
		_velocities[i].y -= 6.0 * delta
		_pieces[i].position += _velocities[i] * delta
		if not is_deflect:
			_pieces[i].rotation += _spin[i] * delta
			_pieces[i].scale = Vector3.ONE * shrink
		else:
			var vel := _velocities[i]
			if vel.length_squared() > 0.01:
				var d := vel.normalized()
				var u := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
				_pieces[i].basis = Basis.looking_at(d, u)
			_pieces[i].scale = Vector3(0.032 * shrink, 0.032 * shrink, 0.38 * shrink)


func _exit_tree() -> void:
	if is_deflect:
		deflect_alive = maxi(deflect_alive - 1, 0)
	else:
		alive = maxi(alive - 1, 0)
