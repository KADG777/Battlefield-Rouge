class_name ZoneDirector
extends Node
## Runs one zone from start to finish:
##   1. bakes navigation and applies old buffs. Only zone 0 offers an entry
##      buff; later zones start combat immediately;
##   2. when every guard is dead, opens the capture building for striking.
##      The boss zone keeps the core shut until the boss dies, then one blade strike
##      finishes it. The six small enemies do not gate that;
##   3. a small zone then spawns reinforcements from the rear. They never
##      close the building or move its progress. At 100% the flag goes up,
##      a shockwave sends every living minion running for the rear spawns,
##      and a pedestal appears. Interact at the pedestal offers the clear
##      buff; choosing it loads the next zone. The boss zone has none of
##      that: the flag wins the run;
##   4. on the player's death, shows the end screen and restarts from zone 1.
## Only this node and RunState change run state (see ARCHITECTURE.md).

## The two halves of a zone, then the finish (Cut-001b AC-01).
enum Phase { CLEAR_GUARDS, CLOCK_POINT, FLAG_PLANTED, BUFF_SELECT, BOSS_STANDING }

signal objective_changed(text: String)
signal phase_changed(phase: Phase)
signal enemies_changed(alive: int, total: int)
## A reinforcement was placed in the zone. Emitted after placement for
## listeners; it never changes the spawn order or the run's timing.
signal reinforcement_spawned(position: Vector3)

const BUFF_SELECT := preload("res://ui/boon_picker/boon_picker.tscn")
const RESONANCE_SELECT := preload("res://ui/boon_picker/resonance_picker.tscn")
const DOOR_MARKER := preload("res://zone/door/door_reward_marker.tscn")
const RESONANCE_FALLBACK_DUST := 60
const RUN_END := preload("res://ui/run_end.tscn")
const ENEMY_SCENE := preload("res://actors/enemy/enemy.tscn")
const BUFF_CHOICES := 3
## Seconds between the flag going up and the boss victory screen. A small zone
## does not pause on its own; the pedestal waits for interact.
const FLAG_RAISE_TIME := 1.4
## Beside the building, clear of the 2.4 m objective and inside a short walk.
const PEDESTAL_OFFSET := Vector3(3.0, 0.0, 2.2)
## A reinforcement marker this close to the player is never chosen. A marker the
## player can see (inside this half angle with a clear WORLD ray at marker
## height) is avoided too, so a wave does not pop in where the player is looking.
const MIN_SPAWN_DISTANCE := 14.0
const SPAWN_VIEW_HALF_ANGLE_DEG := 65.0
const SPAWN_MARKER_HEIGHT := 1.2
## Contains the normal enemy body, with extra room to avoid cross-wave stacking.
const SPAWN_CLEARANCE_RADIUS := 0.6
const SPAWN_CLEARANCE_HEIGHT := 2.0

@export var navigation_region: NavigationRegion3D
@export var capture_point: CapturePoint
## The boss zone. The core stays locked while the boss lives. Its death opens
## the core; one blade strike then plants the flag. The small enemies do not
## gate it, and this zone never spawns reinforcements or a shockwave.
@export var is_boss_zone := false
## Small zones only. Null on the boss zone, which never spawns reinforcements.
@export var reinforcement_config: ReinforcementConfig
## Maps choose the actor family; the legacy default keeps standalone fixtures
## and authored test scenes independent from the Sloth integration draft.
@export var reinforcement_scene: PackedScene = ENEMY_SCENE

var objective := ""
var phase := Phase.CLEAR_GUARDS
var enemies_total := 0
## The zone's boss, if it has one. The HUD reads its health.
var boss: Enemy
## Zone number and buff count when this zone started, for the end screen;
## RunState is already reset by the time player_died reaches us.
var zone_index := 0
## "enter" only when zone 0 offers a buff before combat; "clear" after each
## small zone. Empty while fighting, or once the offer has been taken.
var selection_context := ""
var selection_count := 0
var selection: CanvasLayer
## Present after a small zone plants its flag, until the clear buff is taken.
var buff_pedestal: BuffPedestal
## World positions of reinforcements, in spawn order. Tests compare this.
var reinforcement_spawn_log: Array[Vector3] = []
## Guards placed with the scene. Only they gate the building. Reinforcements
## are tracked apart so a later wave cannot close it again.
var _guards: Array[Enemy] = []
var _reinforcements: Array[Enemy] = []
var _spawn_points: Array[Node3D] = []
var _cover_points: Array[CoverPoint] = []
var _vantage_points: Array[Node3D] = []
## Shared by every enemy in this zone so two do not reserve the same spot.
var _firing_board := FiringPositionBoard.new()
var _tactical_queries := TacticalQuery3D.new(2, 16)
var _attack_tokens := AttackTokenPool.new(2)
var _player: Player
var _ended := false
var death_shatter: PlayerDeathShatter
var _combat_started := false
var _capture_handled := false
var _transitioning := false
var _reinforcing := false
var _reinforce_wait := 0.0
var _reinforcement_serial := 0
var _shockwave_played := false
## Markers already used by the current wave, so two enemies do not share one.
var _wave_used_markers: Array[Node3D] = []
var _spawn_clearance_shape: CapsuleShape3D
var _offer_rng := RandomNumberGenerator.new()
var reward_sin := 0
var reward_type: int = -1
var reward_marker: DoorRewardMarker
var _reward_offer: Array[BoonData] = []
var _standard_nav_map: RID = RID()
var _standard_nav_links: Array[NavigationLink3D] = []
var _boss_region: NavigationRegion3D
var _boss_nav_map: RID = RID()
var _steering_serial := 0


func _enter_tree() -> void:
	add_to_group("zone_director")


func _exit_tree() -> void:
	_tactical_queries.clear()
	_attack_tokens.clear()
	_cleanup_standard_nav_links()
	_cleanup_boss_nav_map()


func get_tactical_query_queue() -> TacticalQuery3D:
	return _tactical_queries


func get_attack_token_pool() -> AttackTokenPool:
	return _attack_tokens


func get_standard_navigation_map() -> RID:
	if _standard_nav_map.is_valid():
		return _standard_nav_map
	if navigation_region != null:
		return navigation_region.get_navigation_map()
	return RID()


func get_boss_navigation_map() -> RID:
	return _boss_nav_map if _boss_nav_map.is_valid() else RID()


func get_navigation_map_for_actor(actor: Enemy) -> RID:
	if actor == null or actor.is_flying:
		return RID()
	if actor.is_boss and _boss_nav_map.is_valid() and is_instance_valid(_boss_region) \
			and _boss_region.navigation_mesh != null \
			and _boss_region.navigation_mesh.get_polygon_count() > 0:
		return _boss_nav_map
	return get_standard_navigation_map()


func _cleanup_boss_nav_map() -> void:
	if is_instance_valid(_boss_region):
		_boss_region.set_navigation_map(RID())
	if _boss_nav_map.is_valid():
		NavigationServer3D.free_rid(_boss_nav_map)
		_boss_nav_map = RID()


func _cleanup_standard_nav_links() -> void:
	for link in _standard_nav_links:
		if is_instance_valid(link):
			link.set_navigation_map(RID())
	_standard_nav_links.clear()


func _wire_standard_nav_links() -> void:
	_cleanup_standard_nav_links()
	if not _standard_nav_map.is_valid():
		return
	var parent_node := get_parent()
	if parent_node == null:
		return
	for node in parent_node.find_children("*", "NavigationLink3D", true, false):
		var link := node as NavigationLink3D
		if link == null:
			continue
		link.force_update_transform()
		link.set_navigation_map(_standard_nav_map)
		_standard_nav_links.append(link)


func get_navigation_links() -> Array[NavigationLink3D]:
	return _standard_nav_links


func _bake_zone_navigation() -> void:
	_cleanup_standard_nav_links()
	_cleanup_boss_nav_map()
	if navigation_region == null:
		return
	var parent_node := get_parent() as Node3D
	if parent_node != null:
		parent_node.force_update_transform()
	_standard_nav_map = navigation_region.get_navigation_map()
	if _standard_nav_map.is_valid():
		NavigationServer3D.map_set_cell_size(_standard_nav_map, GroundLocomotion3D.STANDARD_CELL_SIZE)
		NavigationServer3D.map_set_cell_height(_standard_nav_map, GroundLocomotion3D.STANDARD_CELL_HEIGHT)
	if navigation_region.navigation_mesh != null:
		# Duplicate so runtime parameter alignment never mutates a shared resource.
		var std_nav := navigation_region.navigation_mesh.duplicate() as NavigationMesh
		GroundLocomotion3D.apply_standard_nav_mesh_params(std_nav)
		navigation_region.navigation_mesh = std_nav
	navigation_region.force_update_transform()
	navigation_region.bake_navigation_mesh(false)
	_wire_standard_nav_links()
	if _standard_nav_map.is_valid():
		NavigationServer3D.map_force_update(_standard_nav_map)

	if is_boss_zone and is_instance_valid(boss) and not boss.is_flying \
			and navigation_region.navigation_mesh != null:
		var boss_radius := GroundLocomotion3D.extract_body_capsule_radius(boss, -1.0)
		_boss_nav_map = NavigationServer3D.map_create()
		NavigationServer3D.map_set_up(_boss_nav_map, Vector3.UP)
		NavigationServer3D.map_set_cell_size(_boss_nav_map, GroundLocomotion3D.BOSS_CELL_SIZE)
		NavigationServer3D.map_set_cell_height(_boss_nav_map, GroundLocomotion3D.BOSS_CELL_HEIGHT)
		NavigationServer3D.map_set_active(_boss_nav_map, true)

		_boss_region = NavigationRegion3D.new()
		_boss_region.name = "BossNavigationRegion"
		var boss_nav := navigation_region.navigation_mesh.duplicate() as NavigationMesh
		GroundLocomotion3D.apply_boss_nav_mesh_params(boss_nav, boss_radius)
		_boss_region.navigation_mesh = boss_nav
		_boss_region.set_navigation_map(_boss_nav_map)
		add_child(_boss_region)
		_boss_region.global_transform = navigation_region.global_transform
		_boss_region.set_navigation_map(_boss_nav_map)
		_boss_region.force_update_transform()
		_boss_region.bake_navigation_mesh(false)
		if _standard_nav_map.is_valid():
			NavigationServer3D.map_force_update(_standard_nav_map)
		NavigationServer3D.map_force_update(_boss_nav_map)


func _ready() -> void:
	zone_index = RunState.zone_index
	_offer_rng.seed = RunState.zone_seed() ^ 0x0FFE2
	reward_sin = _offer_rng.randi_range(0, 3)
	# Nothing has drawn a random number yet; everything the zone draws from here
	# on follows from the run's seed, and every time in it counts from here (AC-07).
	seed(RunState.zone_seed())
	SimClock.restart()

	for node in get_tree().get_nodes_in_group("player"):
		if get_parent().is_ancestor_of(node):
			_player = node as Player
			break
	_player.boons.rng.seed = RunState.zone_seed() ^ 0xB001
	_player.boons.restore(RunState.boons)
	_player.boons.loadout_changed.connect(_save_boons)
	for buff: Buff in RunState.buffs:
		_player.stats.apply_buff(buff)

	for node in _nodes_in_zone("cover_point"):
		_cover_points.append(node as CoverPoint)
	for node in _nodes_in_zone("vantage_point"):
		if node is Node3D:
			_vantage_points.append(node as Node3D)
	for node in _nodes_in_zone("reinforcement_spawn"):
		_spawn_points.append(node as Node3D)
	# A hand sort, not sort_custom: that helper did not put the same names in
	# the same order on two loads of this scene, so the seeded pick drifted.
	for i in _spawn_points.size():
		for j in range(i + 1, _spawn_points.size()):
			if String(_spawn_points[j].name) < String(_spawn_points[i].name):
				var swap := _spawn_points[i]
				_spawn_points[i] = _spawn_points[j]
				_spawn_points[j] = swap
	for node in _nodes_in_zone("enemy"):
		var enemy := node as Enemy
		_guards.append(enemy)
		_player.boons.register_enemy(enemy)
		_watch_departure(enemy)
		if enemy.is_boss:
			boss = enemy
	enemies_total = _guards.size()
	_bake_zone_navigation()
	for enemy in _guards:
		if enemy.has_method("set_steering_serial"):
			enemy.set_steering_serial(_steering_serial)
			_steering_serial += 1
		if enemy.has_method("bind_navigation_map"):
			enemy.bind_navigation_map(get_navigation_map_for_actor(enemy))
		if enemy.has_method("set_tactical_context"):
			enemy.set_tactical_context(_tactical_queries, _attack_tokens, _vantage_points)
	# Flush queued agent_set_map bindings synchronously so first-run and restarted
	# runs observe identical map_iteration_id on Tick 1 (AC-07).
	if _standard_nav_map.is_valid():
		NavigationServer3D.map_force_update(_standard_nav_map)
	if _boss_nav_map.is_valid():
		NavigationServer3D.map_force_update(_boss_nav_map)

	Events.enemy_killed.connect(_on_enemy_killed)
	Events.player_died.connect(_on_player_died)
	capture_point.captured.connect(_on_point_captured)
	# One entry choice per run, on the first zone only. A fixture that starts
	# later (FX-002 opens on the boss) is not zone 0, so it fights immediately.
	# Enemies are earlier siblings, so their _ready and @onready nodes have
	# already finished; setup() only stores the player and cover points.
	# The clear choice pauses the tree and the entry UI used to unpause the
	# next zone. Zones that skip that UI must clear the pause themselves.
	if zone_index == 0:
		_offer_buff("enter")
	else:
		get_tree().paused = false
		_start_combat()


func _physics_process(delta: float) -> void:
	_tactical_queries.step_physics_frame(Engine.get_physics_frames())
	_attack_tokens.prune()
	if _reinforcing and reinforcement_config != null:
		var interval := reinforcement_config.interval_seconds
		if interval > 0.0:
			_reinforce_wait += delta
			while _reinforce_wait + 0.000001 >= interval:
				_reinforce_wait -= interval
				_spawn_wave()
	# A press made during another node's physics step is visible to later nodes
	# through `is_action_pressed` immediately, but `is_action_just_pressed` stays
	# false until the next frame — and the fixture bot releases the key at the
	# start of that frame. A test that presses, awaits `physics_frame`, then
	# releases resumes before this step and clears the held state, while
	# `is_action_just_pressed` remains true for the frame. Accept either.
	if phase == Phase.FLAG_PLANTED and buff_pedestal != null and selection_context.is_empty() \
			and not _ended and not _transitioning and is_instance_valid(_player) \
			and not _player.health.is_dead() \
			and (Input.is_action_pressed(&"interact") or Input.is_action_just_pressed(&"interact")) \
			and buff_pedestal.in_range(_player):
		_offer_buff("clear")


func _start_combat() -> void:
	if _combat_started or _ended:
		return
	_combat_started = true
	for enemy in _guards:
		enemy.setup(_player, _cover_points, _firing_board)
	if is_boss_zone:
		_set_phase(Phase.BOSS_STANDING, "打倒 Boss")
	else:
		_set_phase(Phase.CLEAR_GUARDS, "消灭所有敌人")
		if _guards.is_empty():
			_open_capture_point()
	enemies_changed.emit(_guards.size(), enemies_total)


func _on_enemy_killed(enemy: Node) -> void:
	if enemy in _guards:
		_guards.erase(enemy)
		enemies_changed.emit(_guards.size(), enemies_total)
		if is_boss_zone:
			if enemy == boss and _combat_started and not _ended:
				_open_boss_core()
			return
		if enemy is Enemy and (enemy as Enemy).is_elite and _combat_started and not _ended:
			RunState.add_mind_dust(RunState.DUST_ELITE_KILL)
		if _guards.is_empty() and _combat_started and not _ended:
			_open_capture_point()
		return
	if enemy in _reinforcements:
		_reinforcements.erase(enemy)


func _open_boss_core() -> void:
	if phase != Phase.BOSS_STANDING or _ended:
		return
	RunState.add_mind_dust(RunState.DUST_BOSS_KILL)
	capture_point.open()
	_set_phase(Phase.CLOCK_POINT, "砸碎城市核心，按 %s" % KeyHint.of("melee"))


func _open_capture_point() -> void:
	if phase != Phase.CLEAR_GUARDS:
		return
	RunState.add_mind_dust(RunState.DUST_ROOM_CLEAR)
	Events.zone_cleared.emit(zone_index)
	capture_point.open()
	_set_phase(Phase.CLOCK_POINT, "前往据点，按 %s 挥刃敲钟" % KeyHint.of("melee"))
	_begin_reinforcements()


func _on_point_captured() -> void:
	if _ended or _capture_handled or not _combat_started or phase != Phase.CLOCK_POINT:
		return
	_capture_handled = true
	var flag_text := "旗已插上" if is_boss_zone \
		else "旗已插上，到增益台按 %s 领取增益" % KeyHint.of("interact")
	_set_phase(Phase.FLAG_PLANTED, flag_text)
	Events.point_captured.emit(zone_index)
	if not is_boss_zone:
		_stop_reinforcements()
		_play_shockwave()
		_spawn_pedestal()
	await get_tree().create_timer(FLAG_RAISE_TIME).timeout
	if _ended or _transitioning:
		return
	if RunState.is_last_zone():
		Events.run_won.emit()
		_show_end("胜利", "夺下城市核心，攻下全部 %d 个战区" % RunState.ZONE_SCENES.size())


## How many reinforcements are still in the scene, fleeing ones included.
func reinforcement_count() -> int:
	var count := 0
	for enemy in _reinforcements:
		if is_instance_valid(enemy) and enemy.state != Enemy.State.DEAD:
			count += 1
	return count


func _begin_reinforcements() -> void:
	if is_boss_zone or reinforcement_config == null or _spawn_points.is_empty() or _ended:
		return
	_reinforcing = true
	_reinforce_wait = 0.0
	_spawn_wave()


func _stop_reinforcements() -> void:
	_reinforcing = false


func _spawn_wave() -> void:
	if not _reinforcing or reinforcement_config == null or _spawn_points.is_empty():
		return
	var room := reinforcement_config.max_alive - reinforcement_count()
	var count := mini(reinforcement_config.per_wave, maxi(room, 0))
	_wave_used_markers.clear()
	for _i in count:
		_spawn_one()


func _spawn_one() -> void:
	var point := _pick_spawn_marker()
	if point == null:
		return
	var actor_scene := reinforcement_scene if reinforcement_scene != null else ENEMY_SCENE
	var enemy := actor_scene.instantiate() as Enemy
	_reinforcement_serial += 1
	enemy.name = "Reinforcement%d" % _reinforcement_serial
	# Place before _ready, including the new actors' cached home/visual state.
	enemy.position = (get_parent() as Node3D).to_local(point.global_position)
	get_parent().add_child(enemy)
	enemy.rotation.y = PI
	_reinforcements.append(enemy)
	reinforcement_spawn_log.append(enemy.global_position)
	_watch_departure(enemy)
	if enemy.has_method("set_steering_serial"):
		enemy.set_steering_serial(_steering_serial)
		_steering_serial += 1
	if enemy.has_method("bind_navigation_map"):
		var bound_map := get_navigation_map_for_actor(enemy)
		enemy.bind_navigation_map(bound_map)
		if bound_map.is_valid():
			NavigationServer3D.map_force_update(bound_map)
	if enemy.has_method("set_tactical_context"):
		enemy.set_tactical_context(_tactical_queries, _attack_tokens, _vantage_points)
	enemy.setup(_player, _cover_points, _firing_board)
	enemy.begin_hunt()
	reinforcement_spawned.emit(enemy.global_position)


## A marker out of the player's sight and at least MIN_SPAWN_DISTANCE away.
## Falls back to the farthest unused marker when every one is visible or close.
## The random pick uses the run's seeded global RNG; the fallback draws nothing.
func _pick_spawn_marker() -> Node3D:
	if _spawn_points.is_empty():
		return null
	if _wave_used_markers.size() >= _spawn_points.size():
		_wave_used_markers.clear()
	var candidates: Array[Node3D] = []
	for point in _spawn_points:
		if point in _wave_used_markers or _is_marker_occupied(point):
			continue
		if _spawn_distance(point) < MIN_SPAWN_DISTANCE:
			continue
		if _is_marker_visible(point):
			continue
		candidates.append(point)
	var marker: Node3D
	if not candidates.is_empty():
		marker = candidates.pick_random()
	else:
		marker = _farthest_unused_marker()
	if marker != null:
		_wave_used_markers.append(marker)
	return marker


func _spawn_distance(point: Node3D) -> float:
	if _player == null or not is_instance_valid(_player):
		return INF
	var delta := point.global_position - _player.global_position
	return Vector2(delta.x, delta.z).length()


func _is_marker_occupied(point: Node3D) -> bool:
	var zone_root := get_parent() as Node3D
	if zone_root == null or not zone_root.is_inside_tree():
		return true
	if _spawn_clearance_shape == null:
		_spawn_clearance_shape = CapsuleShape3D.new()
		_spawn_clearance_shape.radius = SPAWN_CLEARANCE_RADIUS
		_spawn_clearance_shape.height = SPAWN_CLEARANCE_HEIGHT
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _spawn_clearance_shape
	query.transform = Transform3D(Basis(), point.global_position + Vector3.UP * SPAWN_CLEARANCE_HEIGHT * 0.5)
	query.collision_mask = CollisionLayers.ENEMIES
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return not zone_root.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## True when the marker is inside the player's view cone and a WORLD-only ray
## from the eye reaches it. Actors and hitboxes do not block sight.
func _is_marker_visible(point: Node3D) -> bool:
	if _player == null or not is_instance_valid(_player):
		return false
	var eye := _player.eye_position()
	var target := point.global_position + Vector3.UP * SPAWN_MARKER_HEIGHT
	var direction := target - eye
	if direction.length_squared() < 0.0001:
		return true
	if _player.view_forward().angle_to(direction.normalized()) > deg_to_rad(SPAWN_VIEW_HALF_ANGLE_DEG):
		return false
	var query := PhysicsRayQueryParameters3D.create(eye, target, CollisionLayers.WORLD)
	return _player.get_world_3d().direct_space_state.intersect_ray(query).is_empty()


## Deterministic fallback: the farthest unused, unoccupied marker; ties keep the first in
## marker order, so no RNG is drawn.
func _farthest_unused_marker() -> Node3D:
	var best: Node3D = null
	var best_distance := -1.0
	for point in _spawn_points:
		if point in _wave_used_markers or _is_marker_occupied(point):
			continue
		var distance := _spawn_distance(point)
		if distance > best_distance:
			best = point
			best_distance = distance
	return best


func _watch_departure(enemy: Enemy) -> void:
	if not enemy.departed.is_connected(_on_enemy_departed):
		enemy.departed.connect(_on_enemy_departed.bind(enemy))


func _on_enemy_departed(enemy: Enemy) -> void:
	_guards.erase(enemy)
	_reinforcements.erase(enemy)


func _play_shockwave() -> void:
	if _shockwave_played or is_boss_zone or _spawn_points.is_empty():
		return
	_shockwave_played = true
	var timeout := 14.0
	if reinforcement_config != null:
		timeout = reinforcement_config.flee_timeout_seconds
	for enemy in _living_minions():
		enemy.begin_retreat(_nearest_spawn(enemy.global_position), timeout)
	_spawn_shockwave_fx()


func _living_minions() -> Array[Enemy]:
	var found: Array[Enemy] = []
	for node in _nodes_in_zone("enemy"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_boss or enemy.state == Enemy.State.DEAD:
			continue
		found.append(enemy)
	return found


## Every living enemy in this zone, guards, reinforcements (also while they
## flee) and the boss. Read-only.
func living_enemies() -> Array[Enemy]:
	var found := _living_minions()
	if boss != null and is_instance_valid(boss) and not boss.health.is_dead():
		found.append(boss)
	return found


## Groups are global. A test can have two zones for a frame; this zone must
## not adopt the other one's guards or spawn markers.
func _nodes_in_zone(group_name: StringName) -> Array[Node]:
	var found: Array[Node] = []
	var root := get_parent()
	for node in get_tree().get_nodes_in_group(group_name):
		if root != null and root.is_ancestor_of(node):
			found.append(node)
	return found


func _nearest_spawn(from: Vector3) -> Vector3:
	var best := _spawn_points[0]
	var best_distance := INF
	for point in _spawn_points:
		var distance := Vector2(point.global_position.x - from.x, point.global_position.z - from.z).length_squared()
		if distance < best_distance:
			best = point
			best_distance = distance
	return best.global_position


func _spawn_shockwave_fx() -> void:
	var ring := MeshInstance3D.new()
	ring.name = "Shockwave"
	ring.mesh = EnemyVfxStyle.radial_wave_band_mesh(0.76, PI, 64, 5)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := EnemyVfxStyle.make_shockwave_material(
		1, Color(0.24, 0.78, 1.0), Color(0.92, 0.98, 1.0), Color(0.02, 0.06, 0.14), 0.0
	)
	material.set_shader_parameter("wave_radius", 1.0)
	material.set_shader_parameter("opacity", 1.0)
	ring.material_override = material
	get_parent().add_child(ring)
	ring.global_position = capture_point.global_position + Vector3(0.0, 0.16, 0.0)
	ring.scale = Vector3(1.0, 1.0, 1.0)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(ring, "scale", Vector3(24.0, 1.0, 24.0), 0.75)
	tween.tween_method(func(v: float) -> void:
		if is_instance_valid(material):
			material.set_shader_parameter("progress", v)
			material.set_shader_parameter("wave_radius", lerpf(1.0, 24.0, v))
			material.set_shader_parameter("opacity", clampf(1.0 - smoothstep(0.32, 1.0, v), 0.0, 1.0)),
		0.0, 1.0, 0.75)
	tween.chain().tween_callback(ring.queue_free)
	var audio := AudioStreamPlayer3D.new()
	audio.name = "ShockwaveAudio"
	audio.stream = ProceduralAudio.generate("shockwave")
	audio.max_distance = 80.0
	capture_point.add_child(audio)
	audio.play()
	audio.finished.connect(audio.queue_free)


func _spawn_pedestal() -> void:
	if buff_pedestal != null:
		return
	buff_pedestal = BuffPedestal.new()
	buff_pedestal.name = "BuffPedestal"
	# injected before add_child so the orb's _ready already knows who to face
	buff_pedestal.set_player(_player)
	get_parent().add_child(buff_pedestal)
	buff_pedestal.global_position = capture_point.global_position + PEDESTAL_OFFSET
	reward_marker = DOOR_MARKER.instantiate() as DoorRewardMarker
	var is_resonance := reward_type == DoorRewardMarker.Reward.RESONANCE
	reward_marker.reward = DoorRewardMarker.Reward.RESONANCE if is_resonance else reward_sin
	reward_marker.show_frame = true
	reward_marker.hint = "按 %s 开启心智共振" % KeyHint.of("interact") if is_resonance else "按 %s 领取门扉馈赠" % KeyHint.of("interact")
	buff_pedestal.add_child(reward_marker)
	reward_marker.position.y = 2.4
	buff_pedestal.show_reward_theme(Color("eddfb7") if is_resonance else BoonIdentity.COLORS[reward_sin])


func _offer_buff(context: String) -> void:
	if _ended or _transitioning or not selection_context.is_empty():
		return
	if context == "clear" and reward_type == DoorRewardMarker.Reward.RESONANCE:
		_offer_resonance(context)
		return
	selection_context = context
	selection_count += 1
	var stage_name := "Boss · 城市核心" if is_boss_zone else "小关 %d" % (zone_index + 1)
	var title := "进入%s前：选择心魔馈赠" % stage_name if context == "enter" \
		else "%s · %s的门扉馈赠" % [stage_name, BoonIdentity.SIN_NAMES[reward_sin]]
	_set_phase(Phase.BUFF_SELECT, title)
	selection = BUFF_SELECT.instantiate() as BoonPicker
	add_child(selection)
	_reward_offer = BoonOffers.pick(_player.boons, _offer_rng, BUFF_CHOICES,
		-1 if context == "enter" else reward_sin, [], context == "enter")
	selection.call("setup", _reward_offer, _player.boons, title, RunState.boon_rerolls)
	selection.connect("chosen", _on_boon_chosen)
	selection.connect("reroll_requested", _reroll_boons)
	selection.connect("skipped", _on_boon_skipped)


func _reroll_boons() -> void:
	if _ended or _transitioning or selection_context.is_empty() or not is_instance_valid(selection):
		return
	if not RunState.spend_boon_reroll():
		return
	_reward_offer = BoonOffers.pick(_player.boons, _offer_rng, BUFF_CHOICES,
		-1 if selection_context == "enter" else reward_sin, _reward_offer, selection_context == "enter")
	(selection as BoonPicker).update_offer(_reward_offer, RunState.boon_rerolls)
	(selection as BoonPicker).show_reroll_cost()


func _on_boon_chosen(boon: BoonData) -> void:
	if _ended or _transitioning or selection_context.is_empty():
		return
	var context := selection_context
	selection_context = ""
	selection = null
	RunState.record_boon_selection(context, boon)
	Events.boon_chosen.emit(boon)
	_finish_reward(context)


func _on_boon_skipped() -> void:
	if _ended or _transitioning or selection_context.is_empty():
		return
	var context := selection_context
	selection_context = ""
	selection = null
	_finish_reward(context)


func _offer_resonance(context: String) -> void:
	selection_context = context
	selection_count += 1
	var offers := BoonOffers.pick_resonance(_player.boons, _offer_rng, BUFF_CHOICES)
	if offers.is_empty():
		RunState.add_mind_dust(RESONANCE_FALLBACK_DUST)
		selection_context = ""
		_finish_reward(context)
		return
	var stage_name := "Boss · 城市核心" if is_boss_zone else "小关 %d" % (zone_index + 1)
	var title := "%s · 心智共振" % stage_name
	_set_phase(Phase.BUFF_SELECT, title)
	selection = RESONANCE_SELECT.instantiate() as ResonancePicker
	add_child(selection)
	(selection as ResonancePicker).setup(offers, _player.boons, title)
	selection.connect("upgraded", _on_resonance_upgraded)
	selection.connect("skipped", _on_boon_skipped)


func _on_resonance_upgraded(_boon: BoonData, _from_lv: int, _to_lv: int) -> void:
	if _ended or _transitioning or selection_context.is_empty():
		return
	var context := selection_context
	selection_context = ""
	selection = null
	RunState.boon_levels = _player.boons.export_levels()
	_finish_reward(context)


func _finish_reward(context: String) -> void:
	if context == "enter":
		_start_combat()
	else:
		_transitioning = true
		get_tree().paused = true
		if RunState.advance_zone():
			get_tree().change_scene_to_file.call_deferred(RunState.zone_scene())


func _on_player_died() -> void:
	if _ended:
		return
	_ended = true
	HitStop.restore()
	selection_context = ""
	if is_instance_valid(selection) and selection.has_method("dismiss_for_transition"):
		selection.call("dismiss_for_transition")
	selection = null
	get_tree().paused = false
	if is_instance_valid(_player) and is_inside_tree():
		death_shatter = PlayerDeathShatter.new()
		get_parent().add_child(death_shatter)
		death_shatter.completed.connect(_route_death_to_hub, CONNECT_ONE_SHOT)
		if not death_shatter.begin(_player, &"combat"):
			_route_death_to_hub()
	else:
		_route_death_to_hub()


func _route_death_to_hub() -> void:
	HitStop.restore()
	Engine.time_scale = 1.0
	if not is_inside_tree():
		return
	var tree := get_tree()
	if tree.current_scene != get_parent():
		return
	var fade: SceneFade = null
	if DisplayServer.get_name() != "headless":
		fade = SceneFade.new()
		fade.set_alpha(1.0)
		tree.root.add_child(fade)
	var hub_scene := load("res://levels/stasis_hub/stasis_hub.tscn") as PackedScene
	if hub_scene != null:
		var hub := hub_scene.instantiate() as StasisHub
		hub.hub_reason = "post_death"
		hub.standalone_departure_scene = RunState.zone_scene()
		var previous := tree.current_scene
		tree.paused = false
		tree.root.add_child(hub)
		tree.current_scene = hub
		if is_instance_valid(previous):
			previous.queue_free()
	if is_instance_valid(fade):
		fade.reveal(2, 0.34)


func _show_end(title: String, subtitle: String) -> void:
	if _ended:
		return
	_ended = true
	selection_context = ""
	if is_instance_valid(selection) and selection.has_method("dismiss_for_transition"):
		selection.call("dismiss_for_transition")
	selection = null
	var screen := RUN_END.instantiate()
	add_child(screen)
	screen.setup(title, subtitle)
	screen.restart_pressed.connect(_restart)


func _restart() -> void:
	RunState.start_new_run()
	get_tree().change_scene_to_file.call_deferred(RunState.zone_scene())


func _set_phase(new_phase: Phase, text: String) -> void:
	phase = new_phase
	phase_changed.emit(new_phase)
	_set_objective(text)


func _set_objective(text: String) -> void:
	objective = text
	objective_changed.emit(text)


func _save_boons(cards: Array[BoonData]) -> void:
	RunState.boons.assign(cards)
	RunState.changed.emit()
