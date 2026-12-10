class_name SlothChargeMage
extends Enemy
## Stationary caster. Its single shot becomes independent when it leaves the staff.

const CHARGE_SECONDS := 6.0
const IMPACT_DAMAGE := 50.0
const BASE_HEALTH := 60.0
const CONTACT_RADIUS := 0.76
const LAUNCH_SPEED := 12.0
const ACCELERATION := 12.0
const GOLD := Color("ffc46a")
const HOT := Color("ff6f38")

var charge_elapsed := 0.0
var released := false
var _core_material := StandardMaterial3D.new()
var _ring_material := StandardMaterial3D.new()
var _segments: Array[MeshInstance3D] = []
var _core: MeshInstance3D
var _dial: Node3D
var _countdown: Label3D
var _assembly: Node3D
@onready var visual := $Model as SlothChargeMageVisual
@onready var _head: Hitbox = $HeadHitbox

class HomingOrb extends Node3D:
	var opponent: Player
	var caster: SlothChargeMage
	var dial: Node3D
	var speed := LAUNCH_SPEED

	func _physics_process(delta: float) -> void:
		if not is_instance_valid(opponent) or opponent.health.is_dead():
			queue_free()
			return
		var impact := opponent.global_position + Vector3.UP * 1.02
		speed += ACCELERATION * delta
		global_position = global_position.move_toward(impact, speed * delta)
		dial.rotation.z += delta * 4.5
		if global_position.distance_squared_to(impact) > CONTACT_RADIUS * CONTACT_RADIUS:
			return
		set_physics_process(false)
		opponent.health.apply_damage(IMPACT_DAMAGE, Hitbox.BodyPart.BODY, caster,
			{"ignore_dash_immunity": true, "tag": &"sloth_charge_orb"})
		CrystalBurst.spawn(get_parent(), global_position, 0, &"hit")
		queue_free()

func _ready() -> void:
	enemy_realm = &"sloth"
	health.max_health = BASE_HEALTH
	health.health = BASE_HEALTH
	health.damaged.connect(func(_amount: float, _part: Hitbox.BodyPart, _source: Node) -> void:
		_enable_charge())
	health.died.connect(_on_died)
	run_speed = 0.0
	_head.global_position = visual.head_center.global_position
	_audio.stream = ProceduralAudio.generate("clock_hit")
	_audio.volume_db = -10.0
	_audio.global_position = visual.staff_tip.global_position
	_build_visual()
	Events.enemy_registered.emit(self)


func _enable_charge() -> void:
	if state == State.IDLE and not health.is_dead():
		state = State.CHASE


func _physics_process(delta: float) -> void:
	if released:
		_head.global_position = visual.head_center.global_position
		return
	var opponent := target as Player
	if state == State.DEAD or not is_instance_valid(opponent) or opponent.health.is_dead():
		return
	if boon_stunned or boon_time_scale <= 0.0:
		return
	delta *= boon_time_scale
	if state == State.IDLE:
		var ray := PhysicsRayQueryParameters3D.create(_assembly.global_position, opponent.eye_position(), CollisionLayers.WORLD)
		if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			return
		_enable_charge()
	_face(opponent.global_position - global_position, delta)
	_head.global_position = visual.head_center.global_position
	charge_elapsed = minf(CHARGE_SECONDS, charge_elapsed + delta)
	_show_charge()
	if is_equal_approx(charge_elapsed, CHARGE_SECONDS):
		_launch(opponent)


func _launch(opponent: Player) -> void:
	released = true
	_core_material.emission = HOT
	_core_material.emission_energy_multiplier = 3.4
	_countdown.text = "锁定"
	_audio.global_position = visual.staff_tip.global_position
	_audio.play()
	var orb := HomingOrb.new()
	orb.name = "SlothHomingOrb"
	orb.opponent = opponent
	orb.caster = self
	orb.dial = _dial
	orb.position = get_parent_node_3d().to_local(_assembly.global_position)
	get_parent().add_child(orb, true)
	_assembly.reparent(orb)
	visual.play_release()


func _on_died(source: Node) -> void:
	state = State.DEAD
	$TorsoHitbox.collision_layer = CollisionLayers.NONE
	_head.collision_layer = CollisionLayers.NONE
	visual.die()
	if not released:
		_assembly.hide()
	set_physics_process(false)
	if is_instance_valid(source):
		Events.enemy_killed.emit(self)


func _show_charge() -> void:
	var progress := charge_elapsed / CHARGE_SECONDS
	visual.set_cast(progress)
	_core_material.emission_energy_multiplier = lerpf(0.36, 2.45, progress)
	_core.scale = Vector3.ONE * lerpf(0.88, 1.16, progress)
	_core.rotation.y = progress * TAU
	_countdown.text = "%.1f" % (CHARGE_SECONDS - charge_elapsed)
	for i in _segments.size():
		_segments[i].visible = charge_elapsed >= i + 1.0


func _build_visual() -> void:
	_core_material.albedo_color = Color("cc842c")
	_core_material.metallic = 0.36
	_core_material.roughness = 0.33
	_core_material.emission_enabled = true
	_core_material.emission = GOLD
	_core_material.emission_energy_multiplier = 0.36
	_ring_material.albedo_color = GOLD
	_ring_material.emission_enabled = true
	_ring_material.emission = GOLD
	_ring_material.emission_energy_multiplier = 1.22
	var frame := StandardMaterial3D.new()
	frame.albedo_color = Color("523c26")
	frame.roughness = 0.54
	frame.metallic = 0.63

	_assembly = Node3D.new()
	_assembly.name = "ChargeAssembly"
	_assembly.scale = Vector3.ONE * 0.90
	visual.staff_tip.add_child(_assembly)
	var central := SphereMesh.new()
	central.radius = 0.34
	central.height = 0.68
	central.radial_segments = 7
	central.rings = 3
	_core = _mount(_assembly, central, _core_material)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.48
	ring.outer_radius = 0.54
	ring.rings = 20
	ring.ring_segments = 6
	for tilt: float in [-0.65, 0.65]:
		_mount(_assembly, ring, frame).rotation = Vector3(0.46, 0, tilt)
	_dial = Node3D.new()
	_assembly.add_child(_dial)
	var tick_mark := BoxMesh.new()
	tick_mark.size = Vector3(0.105, 0.20, 0.09)
	for i in 6:
		var angle := -i * TAU / 6.0
		var tick := _mount(_dial, tick_mark, _ring_material)
		tick.position = Vector3(-sin(angle) * 0.53, cos(angle) * 0.53, 0)
		tick.rotation.z = angle
		tick.hide()
		_segments.append(tick)
	_countdown = Label3D.new()
	_countdown.position = Vector3.UP * 0.74
	_countdown.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_countdown.font_size = 64
	_countdown.pixel_size = 0.0046
	_countdown.outline_size = 11
	_countdown.modulate = Color("ffe2a0")
	_countdown.text = "6.0"
	_assembly.add_child(_countdown)


func _mount(parent: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	parent.add_child(part)
	return part
