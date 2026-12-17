class_name DebrisBurst
extends Node3D
## Layered physical stone/obsidian chips, velocity-stretched HDR sparks, and
## soft shader-driven dust wisps for bullet impacts and enemy shatters.
## Uses private seeded RNG streams exclusively (ADR 0005 deterministic).

const PUFF := preload("res://assets/vfx/puff.png")
const SEED := 90210
const MAX_ALIVE := 12
## Fixed seeds for the two bursts that must replay identically (ADR 0005).
const DEATH_SEED := 0xD3A7
const SPARK_SEED := 0x5A42

static var alive := 0
static var _rng := RandomNumberGenerator.new()
static var _seeded := false
static var _bit_counter := 0

var _bits: Array[Dictionary] = []
var _age := 0.0
var _life := 0.0
## Size multiplier this burst was spawned with, for tests.
var scale_used := 1.0
## Seed of the private generator this burst used, for tests.
var seed_used := 0
## Set only by spawn_death() / spawn_sparks(): their private generator, so they
## never move the shared burst sequence.
var _local_rng: RandomNumberGenerator


## A cone of droplets (`flesh`) or chips and dust (world) around `normal`.
static func spawn(parent: Node, point: Vector3, normal: Vector3, flesh: bool) -> DebrisBurst:
	if alive >= MAX_ALIVE:
		return null
	if not _seeded:
		_rng.seed = SEED
		_seeded = true
	var burst := _begin(parent, point, 1.0, 0)
	if flesh:
		for i in 6:
			burst._add_bit(normal, 55.0, 1.6, 4.8, 0.045, 9.0, 0.45, Color(0.7, 0.08, 0.06), false)
	else:
		for i in 5:
			burst._add_bit(normal, 70.0, 1.5, 4.2, 0.055, 12.0, 0.5, Color(0.24, 0.21, 0.18), false)
		for i in 3:
			burst._add_bit(normal, 80.0, 0.2, 0.8, 0.28, -0.4, 0.6, Color(0.62, 0.57, 0.48, 0.48), true)
	return burst


static func spawn_death(parent: Node, point: Vector3, direction: Vector3,
		p_scale := 1.0, p_seed := DEATH_SEED) -> DebrisBurst:
	var burst := _begin(parent, point, p_scale, p_seed)
	if burst == null:
		return null
	var spray := (Vector3.UP * 2.0 + direction).normalized()
	for i in 22:
		burst._add_scaled_bit(spray, 100.0, 2.0, 4.8, 0.14, 11.0, 0.6, Color(0.55, 0.08, 0.08), false)
	for i in 6:
		burst._add_scaled_bit(spray, 120.0, 0.8, 2.6, 0.15, 9.0, 0.65, Color(0.22, 0.08, 0.12), false)
	for i in 4:
		burst._add_scaled_bit(spray, 110.0, 1.0, 2.8, 0.11, 10.0, 0.55, Color(0.45, 0.78, 0.96), false)
	for i in 4:
		burst._add_scaled_bit(spray, 110.0, 0.9, 2.6, 0.11, 10.0, 0.55, Color(0.95, 0.72, 0.34), false)
	for i in 6:
		burst._add_scaled_bit(spray, 80.0, 0.4, 1.3, 0.44, -0.3, 0.7, Color(0.45, 0.32, 0.36, 0.42), true)
	return burst


static func spawn_sparks(parent: Node, point: Vector3, direction: Vector3,
		p_scale := 1.0, p_seed := SPARK_SEED) -> DebrisBurst:
	var burst := _begin(parent, point, p_scale, p_seed)
	if burst == null:
		return null
	for i in 8:
		burst._add_scaled_bit(direction, 65.0, 2.0, 4.0, 0.025, 12.0, 0.28, Color(1.0, 0.82, 0.35), false, true)
	for i in 5:
		burst._add_scaled_bit(direction, 55.0, 1.0, 2.5, 0.042, 10.0, 0.4, Color(0.28, 0.55, 0.78), false, false)
	return burst


func lifetime() -> float:
	return _life


func bit_velocities() -> PackedVector3Array:
	var out := PackedVector3Array()
	for bit in _bits:
		out.append(bit["velocity"])
	return out


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	_age += delta
	if _age >= _life:
		queue_free()
		return
	for bit in _bits:
		var node: MeshInstance3D = bit.node
		bit.velocity.y -= bit.gravity * delta
		node.position += bit.velocity * delta
		var t := clampf(_age / bit.life, 0.0, 1.0)
		if bit.dust:
			node.scale = Vector3.ONE * bit.base * lerpf(0.85, 2.25, t)
			if bit.mat != null:
				(bit.mat as ShaderMaterial).set_shader_parameter("progress", t)
		elif bit.spark:
			var vel: Vector3 = bit.velocity
			var spd := vel.length()
			if spd > 0.1:
				var d := vel / spd
				var u := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
				node.basis = Basis.looking_at(d, u)
			if bit.mat != null:
				(bit.mat as ShaderMaterial).set_shader_parameter("thermal_cool", clampf(t * 0.92, 0.0, 1.0))
			var s := maxf(1.0 - t * t, 0.04)
			var stretch := clampf(spd * 0.095, 0.14, 0.52)
			node.scale = Vector3(0.018 * s, 0.018 * s, maxf(bit.base * 0.95, stretch) * s)
		else:
			node.rotation += bit.spin * delta
			node.scale = Vector3.ONE * bit.base * maxf(1.0 - t * t, 0.04)


func _exit_tree() -> void:
	alive = maxi(alive - 1, 0)


func _add_bit(normal: Vector3, cone_degrees: float, speed_min: float, speed_max: float, size: float,
		gravity: float, life: float, color: Color, dust: bool, is_spark: bool = false) -> void:
	if normal.length_squared() < 0.0001:
		normal = Vector3.UP
	var rng := _local_rng if _local_rng != null else _rng
	_bit_counter += 1
	var variant := _bit_counter % 3

	# Keep exact 3 RNG draws in exact order so bit_velocities() determinism never shifts!
	var cone := deg_to_rad(cone_degrees)
	var side := normal.cross(Vector3.UP if absf(normal.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT).normalized()
	var direction := normal.rotated(side, rng.randf() * cone).rotated(normal, rng.randf() * TAU)
	var velocity := direction * rng.randf_range(speed_min, speed_max)

	var node := MeshInstance3D.new()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bit_mat: ShaderMaterial = null
	var base_scale := size
	var spin := Vector3.ZERO

	if dust:
		node.mesh = WeaponVFXStyle.unit_quad_mesh()
		var soot_col := Color(
			minf(color.r * 0.10, 0.055),
			minf(color.g * 0.10, 0.055),
			minf(color.b * 0.12, 0.065),
			1.0
		)
		var ash_col := Color(
			minf(color.r * 0.24, 0.16),
			minf(color.g * 0.24, 0.16),
			minf(color.b * 0.26, 0.17),
			1.0
		)
		var rim_col := color.lightened(0.22)
		var ember_col := Color(0.95, 0.58, 0.22) if color.s < 0.35 else color.lightened(0.35)
		bit_mat = WeaponVFXStyle.make_soot_smoke_material(
			soot_col, ash_col, rim_col, ember_col,
			clampf(color.a, 0.20, 0.46), true,
			fmod(float(_bit_counter) * 3.7, 48.0), 0.30
		)
		bit_mat.set_shader_parameter("progress", 0.08)
		node.material_override = bit_mat
		base_scale = size * 1.65
		node.scale = Vector3.ONE * base_scale
	elif is_spark:
		node.mesh = WeaponVFXStyle.cross_streak_mesh()
		var p := WeaponVFXStyle.params()
		bit_mat = WeaponVFXStyle.make_ballistic_material(
			color, float(p["impact_hdr"]) * 1.18, 0.0, 1.1, 0.55
		)
		bit_mat.set_shader_parameter("thermal_cool", 0.0)
		node.material_override = bit_mat
		var d := velocity.normalized() if velocity.length_squared() > 0.001 else Vector3.UP
		var u := Vector3.UP if absf(d.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
		node.basis = Basis.looking_at(d, u)
		base_scale = maxf(size * 12.0, 0.24)
		node.scale = Vector3(0.018, 0.018, base_scale)
	else:
		node.mesh = WeaponVFXStyle.obsidian_shard_mesh(variant)
		var is_stone := color.s < 0.35
		var rim := Color(0.55, 0.48, 0.40) if is_stone else color.lightened(0.25)
		var vein := Color(0.92, 0.56, 0.22) if is_stone else color.lightened(0.45)
		var base := Color(0.14, 0.12, 0.11, 1.0) if is_stone else Color(0.035, 0.042, 0.062, 1.0)
		node.material_override = WeaponVFXStyle.make_crystal_shard_material(
			rim, vein, base, 0.55 if is_stone else 1.25,
			"debris_chip_" + color.to_html(false)
		)
		base_scale = maxf(size * 1.85, 0.065)
		node.scale = Vector3.ONE * base_scale
		node.rotation = Vector3(float(variant) * 1.3, float(_bit_counter % 7) * 0.9, float(variant) * 0.8)
		spin = Vector3(5.0 + float(variant) * 2.5, -6.5 + float(_bit_counter % 5) * 2.2, 4.2)

	add_child(node)
	_bits.append({
		"node": node,
		"velocity": velocity,
		"gravity": gravity,
		"life": life,
		"dust": dust,
		"spark": is_spark,
		"base": base_scale,
		"mat": bit_mat,
		"spin": spin,
	})
	_life = maxf(_life, life)


func _add_scaled_bit(normal: Vector3, cone_degrees: float, speed_min: float, speed_max: float,
		size: float, gravity: float, life: float, color: Color, dust: bool, is_spark: bool = false) -> void:
	_add_bit(normal, cone_degrees, speed_min * scale_used, speed_max * scale_used,
		size * scale_used, gravity, life, color, dust, is_spark)


static func _begin(parent: Node, point: Vector3, p_scale: float, p_seed: int) -> DebrisBurst:
	if parent == null or alive >= MAX_ALIVE:
		return null
	var burst := DebrisBurst.new()
	alive += 1
	parent.add_child(burst)
	burst.global_position = point
	burst.scale_used = p_scale
	burst.seed_used = p_seed
	if p_seed != 0:
		burst._local_rng = RandomNumberGenerator.new()
		burst._local_rng.seed = p_seed
	return burst
