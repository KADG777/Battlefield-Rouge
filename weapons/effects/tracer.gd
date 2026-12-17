class_name Tracer
extends MeshInstance3D
## Volumetric shader-driven ballistic streak that flies from muzzle to impact
## and frees itself. Uses a cached 3-fin crossed mesh with vfx_weapon_ballistic
## (HDR incandescent core, axial plasma flow, noise-dissolving tail, electric
## filaments). Zero physics, zero global RNG consumption (ADR 0005).

enum Style { STANDARD, PELLET }

const SPEED := 190.0
const LENGTH := 5.0
const THICKNESS := 0.020
const VISUAL_WIDTH := 0.108
## Longest path drawn, so a shot into the sky does not chase the horizon.
const MAX_PATH := 120.0
## The player's default tracer colour; realm tints come from Projectile.REALM_TINTS.
const DEFAULT_TINT := Color(1.0, 0.86, 0.55, 0.92)

static var _contract_box: BoxMesh

var _from := Vector3.ZERO
var _direction := Vector3.FORWARD
var _distance := 0.0
var _travelled := 0.0
var _trail_length := LENGTH
var _width_scale := 1.0


static func _box_mesh() -> BoxMesh:
	if _contract_box == null:
		_contract_box = BoxMesh.new()
		_contract_box.size = Vector3(THICKNESS, THICKNESS, 1.0)
	return _contract_box


static func spawn(parent: Node, from: Vector3, to: Vector3,
		tint: Color = DEFAULT_TINT, style: Style = Style.STANDARD) -> Tracer:
	var path := to - from
	if path.length() < 0.5:
		return null
	var tracer := Tracer.new()
	tracer._from = from
	tracer._direction = path.normalized()
	tracer._distance = minf(path.length(), MAX_PATH)
	tracer._width_scale = float(WeaponVFXStyle.params()["tracer_width_scale"])
	if style == Style.PELLET:
		# Many streaks share a muzzle. Draw a short first segment wholly in
		# front of it, then let the tails clear the moving view immediately.
		tracer._travelled = 0.32
		tracer._trail_length = 2.8
		tracer._width_scale *= 0.42
	var mat := WeaponVFXStyle.make_ballistic_material(
		tint, -1.0, 0.0, 1.0, 0.74, "tracer"
	)
	tracer.mesh = _box_mesh()
	tracer.material_override = mat
	tracer.transparency = 1.0
	tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var streak := MeshInstance3D.new()
	streak.name = "VolumetricStreak"
	streak.mesh = WeaponVFXStyle.cross_streak_mesh()
	streak.material_override = mat
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var w := VISUAL_WIDTH * tracer._width_scale
	streak.scale = Vector3(w, w, 1.0)
	tracer.add_child(streak)

	parent.add_child(tracer)
	tracer._place()
	return tracer


func _process(delta: float) -> void:
	_travelled += SPEED * delta
	if _travelled - _trail_length >= _distance:
		queue_free()
		return
	_place()


## Streak between the tail and the head of the flight, along the shot line.
func _place() -> void:
	var head := minf(_travelled, _distance)
	var tail := maxf(_travelled - _trail_length, 0.0)
	var length := head - tail if head > tail else 0.01
	var up := Vector3.UP if absf(_direction.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var basis := Basis.looking_at(_direction, up)
	# Stretch the local flight axis. World-axis scaling after rotation skews
	# the streak away from its path when the player turns or pitches the gun.
	basis.z *= length
	global_transform = Transform3D(basis, _from + _direction * (head + tail) * 0.5)
