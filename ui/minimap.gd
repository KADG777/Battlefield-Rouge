class_name Minimap
extends Control
## Circular player-centred radar minimap. "Up" is where the player faces; the
## map turns with the player instead of the player icon. Supports ZoneDirector
## (top-right legacy HUD), RealmStage (top-left RealmHUD), and ClimaxCombatHUD.
## Reads room/zone state and actors (ui -> zone -> actors) and never writes them.
##
## Level geometry is read once on setup: every StaticBody3D under the map's
## Geometry node with a BoxShape3D becomes a world XZ quad. Floors and overhead
## ceilings are skipped. Each frame only transforms and clips those cached quads.

## Map radius in metres. Enemies farther than this are not drawn in Zone mode
## and appear as inner-rim directional pips in Realm/Climax mode.
const RANGE_METERS := 28.0
const DEFAULT_STAGE_RANGE_METERS := 38.0
const DISC_COLOR := Color(0.020, 0.024, 0.034, 0.66)
const RIM_COLOR := Color(0.76, 0.65, 0.46, 0.78)
const RIM_WIDTH := 1.6
const GEOMETRY_COLOR := Color(0.56, 0.60, 0.68, 0.56)
const PLAYER_COLOR := Color("f4f1e8")
const ENEMY_RADIUS := 4.2
const ELITE_RADIUS := 5.0
const MINIBOSS_RADIUS := 6.2
const ENEMY_COLOR := Color("ff4752")
const STRAGGLER_THRESHOLD := 3
const STRAGGLER_RING_COLOR := Color("ffcf6b")
const ELITE_RING_COLOR := Color("ffd75e")
const MINIBOSS_RING_COLOR := Color("f5be4f")
## Retreating minions stay on the map, just fainter.
const ENEMY_FLEE_ALPHA := 0.4
const BOSS_RADIUS := 9.2
const BOSS_COLOR := Color("ff3b48")
const MARKER_RADIUS := 5.0
const PEDESTAL_RADIUS := 4.5
const ORB_COLOR := Color("d6b26f")
const EXIT_COLOR := Color("54c8a2")
const RIFT_RADIUS := 4.8
const RIFT_COLOR := Color("b48cf6")
const RIFT_OUTLINE_COLOR := Color("e8cf90")
const PULSE_TIME := 1.2
const PULSE_COLOR := Color("c4474b")
const VIEW_CONE_RADIUS := 0.55
const VIEW_CONE_ALPHA := 0.10
## A box this large on both XZ sides is floor, not cover.
const MAX_FOOTPRINT := 60.0
const MIN_OBSTACLE_TOP_Y := 0.25
const MAX_OBSTACLE_MIN_Y := 3.2
const CIRCLE_SEGMENTS := 32
const OUTLINE_WIDTH := 1.2

var _director: ZoneDirector
var _stage: RealmStage
var _room: Node
var _boss_override: Enemy
var _player: Player
var _range_meters := RANGE_METERS
var _show_out_of_range_enemies := false
var _accent_rim := Color.TRANSPARENT
var _tracked: Dictionary[int, WeakRef] = {}
var _geometry: Array[PackedVector2Array] = []
var _pulses: Array[Dictionary] = []
var _circle := PackedVector2Array()
var _circle_radius := 0.0
var _circle_center := Vector2.ZERO
var _beacon_phase := 0.0


func _exit_tree() -> void:
	if Events.enemy_registered.is_connected(_on_enemy_registered):
		Events.enemy_registered.disconnect(_on_enemy_registered)


## The legacy Zone HUD calls this once. Geometry is read here, not every frame.
func setup(director: ZoneDirector, player: Player) -> void:
	_director = director
	_stage = null
	_room = director.get_parent() if director != null else null
	_boss_override = null
	_player = player
	_range_meters = RANGE_METERS
	_show_out_of_range_enemies = false
	_accent_rim = Color.TRANSPARENT
	_tracked.clear()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_read_geometry_from(_room, false)
	if director != null and not director.reinforcement_spawned.is_connected(add_reinforcement):
		director.reinforcement_spawned.connect(add_reinforcement)
	queue_redraw()


## RealmHUD calls this once to track RealmStage enemies, boss, orbs, and exits.
func setup_stage(stage: RealmStage, player: Player, range_m: float = DEFAULT_STAGE_RANGE_METERS, accent: Color = Color.TRANSPARENT) -> void:
	_director = null
	_stage = stage
	_room = stage
	_boss_override = stage.boss if stage != null else null
	_player = player
	_range_meters = maxf(range_m, 10.0)
	_show_out_of_range_enemies = true
	_accent_rim = accent
	_tracked.clear()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_read_geometry_from(stage, true)
	if stage != null:
		for actor in stage.enemies:
			_register_tracked_actor(actor)
		for escort in stage.boss_escorts:
			_register_tracked_actor(escort)
		if is_instance_valid(stage.boss):
			_register_tracked_actor(stage.boss)
	if not Events.enemy_registered.is_connected(_on_enemy_registered):
		Events.enemy_registered.connect(_on_enemy_registered)
	queue_redraw()


## ClimaxCombatHUD calls this once to track enemies/boss inside an arbitrary room node.
func setup_room(room: Node, player: Player, boss_node: Enemy = null, range_m: float = 34.0, accent: Color = Color.TRANSPARENT) -> void:
	_director = null
	_stage = null
	_room = room
	_boss_override = boss_node
	_player = player
	_range_meters = maxf(range_m, 10.0)
	_show_out_of_range_enemies = true
	_accent_rim = accent
	_tracked.clear()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_read_geometry_from(room, true)
	if is_instance_valid(room):
		for node in room.find_children("*", "CharacterBody3D", true, false):
			_register_tracked_actor(node)
	_register_tracked_actor(boss_node)
	if not Events.enemy_registered.is_connected(_on_enemy_registered):
		Events.enemy_registered.connect(_on_enemy_registered)
	queue_redraw()


func _process(delta: float) -> void:
	_beacon_phase = fmod(_beacon_phase + delta * 3.4, TAU)
	for i in range(_pulses.size() - 1, -1, -1):
		_pulses[i]["age"] = float(_pulses[i]["age"]) + delta
		if float(_pulses[i]["age"]) >= PULSE_TIME:
			_pulses.remove_at(i)
	queue_redraw()


## Screen position of a world point on this control. The player is the centre
## and their forward is up.
func to_map(world: Vector3) -> Vector2:
	var centre := size * 0.5
	if _player == null:
		return centre
	var to := Vector2(world.x - _player.global_position.x, world.z - _player.global_position.z)
	var right := Vector2(_player.global_basis.x.x, _player.global_basis.x.z).normalized()
	var forward := Vector2(-_player.global_basis.z.x, -_player.global_basis.z.z).normalized()
	return centre + Vector2(to.dot(right), -to.dot(forward)) * _map_scale()


## Where an out-of-range objective's arrow sits: just inside the rim.
func rim_position(world: Vector3) -> Vector2:
	var centre := size * 0.5
	var at := to_map(world)
	var offset := at - centre
	var limit := _map_scale() * _range_meters - MARKER_RADIUS - 2.0
	if offset.length() <= limit:
		return at
	return centre + offset.normalized() * limit


## Living enemies within map range. For tests and proofs.
func visible_enemy_count() -> int:
	var count := 0
	for enemy in _living_enemies():
		if _flat_distance(enemy.global_position) <= _range_meters:
			count += 1
	return count


func geometry_count() -> int:
	return _geometry.size()


func pulse_count() -> int:
	return _pulses.size()


## A reinforcement appeared: pulse at its spot, or on the rim if it is far.
func add_reinforcement(position: Vector3) -> void:
	_pulses.append({"position": position, "age": 0.0})


func _register_tracked_actor(node: Node) -> void:
	var enemy := node as Enemy
	if enemy == null or not is_instance_valid(enemy):
		return
	if enemy.health != null and enemy.health.is_dead():
		return
	_tracked[enemy.get_instance_id()] = weakref(enemy)


func _on_enemy_registered(node: Node3D) -> void:
	if _room == null or not is_instance_valid(_room) or not is_instance_valid(node):
		return
	if not _room.is_ancestor_of(node):
		return
	_register_tracked_actor(node)
	if _stage != null and _stage.current_wave() > 1 and node is Enemy and not (node as Enemy).is_boss:
		add_reinforcement(node.global_position)


func _living_enemies() -> Array[Enemy]:
	if _director != null:
		return _director.living_enemies()
	var result: Array[Enemy] = []
	var seen: Dictionary[int, bool] = {}
	var stale: Array[int] = []
	for id in _tracked:
		var wr: WeakRef = _tracked[id]
		var enemy := wr.get_ref() as Enemy if wr != null else null
		if enemy == null or not is_instance_valid(enemy) or (enemy.health != null and enemy.health.is_dead()):
			stale.append(id)
			continue
		seen[id] = true
		result.append(enemy)
	for id in stale:
		_tracked.erase(id)
	if _stage != null:
		for actor in _stage.enemies:
			_append_unique_living(actor, seen, result)
		for escort in _stage.boss_escorts:
			_append_unique_living(escort, seen, result)
		_append_unique_living(_stage.boss, seen, result)
	elif is_instance_valid(_boss_override):
		_append_unique_living(_boss_override, seen, result)
	return result


func _append_unique_living(enemy: Enemy, seen: Dictionary[int, bool], out: Array[Enemy]) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	if enemy.health != null and enemy.health.is_dead():
		return
	var id := enemy.get_instance_id()
	if seen.has(id):
		return
	seen[id] = true
	_tracked[id] = weakref(enemy)
	out.append(enemy)


func _read_geometry_from(root: Node, filter_stage_planes: bool) -> void:
	_geometry.clear()
	if root == null or not is_instance_valid(root):
		return
	var geometry := root.get_node_or_null("Geometry")
	if geometry == null:
		return
	_read_geometry_branch(geometry, filter_stage_planes)


func _read_geometry_branch(node: Node, filter_stage_planes: bool) -> void:
	# Integrated architecture nests StaticBody nodes under its mesh modules.
	# Only physical obstacles belong on the minimap, never floors or safety walls.
	var body := node as StaticBody3D
	if body != null and (body.collision_layer & CollisionLayers.WORLD) != 0 \
			and String(body.name) != "Floor" and not body.is_in_group("sloth_walkable") \
			and not bool(body.get_meta("walkable_surface", false)):
		for child in body.get_children():
			var shape_node := child as CollisionShape3D
			if shape_node == null or not (shape_node.shape is BoxShape3D):
				continue
			var box_size := (shape_node.shape as BoxShape3D).size
			if box_size.x > MAX_FOOTPRINT and box_size.z > MAX_FOOTPRINT:
				break
			var xform := shape_node.global_transform
			if filter_stage_planes:
				var half_y := (absf(xform.basis.x.y) * box_size.x + absf(xform.basis.y.y) * box_size.y + absf(xform.basis.z.y) * box_size.z) * 0.5
				var max_y := xform.origin.y + half_y
				var min_y := xform.origin.y - half_y
				if max_y <= MIN_OBSTACLE_TOP_Y or min_y >= MAX_OBSTACLE_MIN_Y:
					break
			var quad := PackedVector2Array()
			for corner in [Vector3(-0.5, 0.0, -0.5), Vector3(0.5, 0.0, -0.5),
					Vector3(0.5, 0.0, 0.5), Vector3(-0.5, 0.0, 0.5)]:
				var world := xform * Vector3(corner.x * box_size.x, 0.0, corner.z * box_size.z)
				quad.append(Vector2(world.x, world.z))
			_geometry.append(quad)
			break
	for child in node.get_children():
		_read_geometry_branch(child, filter_stage_planes)


func _map_scale() -> float:
	return (minf(size.x, size.y) * 0.5 - RIM_WIDTH) / _range_meters


func _flat_distance(world: Vector3) -> float:
	if _player == null:
		return INF
	return Vector2(world.x - _player.global_position.x, world.z - _player.global_position.z).length()


func _draw() -> void:
	if (_director == null and _stage == null and _room == null) or _player == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var centre := size * 0.5
	var radius := minf(size.x, size.y) * 0.5
	# Minimal frameless translucent obsidian disc + razor-thin obsidian-gold ring
	draw_circle(centre + Vector2(0.0, 2.0), radius, Color(0.0, 0.0, 0.0, 0.34))
	draw_circle(centre, radius - 1.0, DISC_COLOR)
	# Subtle range ring inside translucent well
	draw_arc(centre, (radius - 2.0) * 0.52, 0.0, TAU, 48, Color(0.52, 0.48, 0.40, 0.18), 1.0, true)
	_draw_geometry(centre, radius - 2.0)
	# Thin outer obsidian shadow + refined gold hairline bezel
	draw_arc(centre, radius - 0.8, 0.0, TAU, 64, Color(0.010, 0.012, 0.018, 0.88), 2.4, true)
	var ring_col := RIM_COLOR.lerp(_accent_rim, 0.30) if _accent_rim.a > 0.0 else RIM_COLOR
	draw_arc(centre, radius - 1.0, 0.0, TAU, 64, ring_col, RIM_WIDTH, true)
	_draw_view_cone(centre, radius - 2.0)
	# Enemies first: the boss and the objectives always stay on top of a crowd.
	_draw_enemies(centre)
	_draw_objectives()
	_draw_pulses(centre, radius)
	_draw_player(centre)


func _draw_geometry(centre: Vector2, radius: float) -> void:
	var clip := _circle_polygon(centre, radius - RIM_WIDTH)
	for quad in _geometry:
		var mapped := PackedVector2Array()
		for point in quad:
			mapped.append(to_map(Vector3(point.x, 0.0, point.y)))
		for piece in Geometry2D.intersect_polygons(mapped, clip):
			var polygon := _drawable_polygon(piece)
			if polygon.size() >= 3:
				draw_colored_polygon(polygon, GEOMETRY_COLOR)


## Grazing the circular rim can produce a zero-area sliver or repeated points.
## Filter those screen-space fragments before CanvasItem tries to triangulate.
func _drawable_polygon(points: PackedVector2Array) -> PackedVector2Array:
	var clean := PackedVector2Array()
	for point in points:
		if clean.is_empty() or point.distance_squared_to(clean[-1]) > 0.0025:
			clean.append(point)
	if clean.size() > 1 and clean[0].distance_squared_to(clean[-1]) <= 0.0025:
		clean.remove_at(clean.size() - 1)
	if clean.size() < 3:
		return PackedVector2Array()
	var twice_area := 0.0
	for index in clean.size():
		twice_area += clean[index].cross(clean[(index + 1) % clean.size()])
	if absf(twice_area) < 0.5 or Geometry2D.triangulate_polygon(clean).is_empty():
		return PackedVector2Array()
	return clean


## Cached convex polygon for the circular clip; rebuilt only when the size moves.
func _circle_polygon(centre: Vector2, radius: float) -> PackedVector2Array:
	if _circle.size() == CIRCLE_SEGMENTS and is_equal_approx(_circle_radius, radius) \
			and _circle_center.is_equal_approx(centre):
		return _circle
	_circle = PackedVector2Array()
	for i in CIRCLE_SEGMENTS:
		var angle := TAU * float(i) / float(CIRCLE_SEGMENTS)
		_circle.append(centre + Vector2(cos(angle), sin(angle)) * radius)
	_circle_radius = radius
	_circle_center = centre
	return _circle


func _draw_view_cone(centre: Vector2, radius: float) -> void:
	var fov := deg_to_rad(_player.view_camera.fov)
	var reach := radius * VIEW_CONE_RADIUS
	var points := PackedVector2Array([centre])
	for i in 9:
		var angle := -fov * 0.5 + fov * float(i) / 8.0
		points.append(centre + Vector2(sin(angle), -cos(angle)) * reach)
	points.append(centre)
	draw_colored_polygon(points, Color(PLAYER_COLOR, VIEW_CONE_ALPHA))


func _draw_objectives() -> void:
	if _director != null:
		var point := _director.capture_point
		if point != null and not point.is_captured():
			var color := CapturePoint.COLOR_LOCKED if point.locked else CapturePoint.COLOR_OPEN
			_draw_objective(point.global_position, color, point.locked)
		var pedestal := _director.buff_pedestal
		if is_instance_valid(pedestal):
			_draw_objective(pedestal.global_position, CapturePoint.COLOR_CAPTURED, false, PEDESTAL_RADIUS)
		var boss := _director.boss
		if is_instance_valid(boss) and not boss.health.is_dead():
			_draw_boss(boss.global_position)
		return

	if _stage != null:
		if is_instance_valid(_stage.boss) and _stage.boss.health != null and not _stage.boss.health.is_dead():
			_draw_boss(_stage.boss.global_position)
		if is_instance_valid(_stage.talent_orb) and _stage.orb_pending():
			_draw_objective(_stage.talent_orb.global_position, ORB_COLOR, false, PEDESTAL_RADIUS)
		if _stage.exit_ready:
			for door in _stage.exit_door_nodes:
				if is_instance_valid(door):
					_draw_objective(door.global_position, EXIT_COLOR, false, PEDESTAL_RADIUS)
		if is_showing_rift_portal():
			_draw_rift_portal(_stage.rift_portal.global_position)
		return

	if is_instance_valid(_boss_override) and _boss_override.health != null and not _boss_override.health.is_dead():
		_draw_boss(_boss_override.global_position)


## In range: filled dot, or a hollow ring while the building is locked.
## Out of range: a small triangle on the rim pointing that way.
func _draw_objective(world: Vector3, color: Color, hollow: bool, radius := MARKER_RADIUS) -> void:
	if _flat_distance(world) > _range_meters:
		_draw_rim_arrow(world, color)
		return
	var at := to_map(world)
	if hollow:
		draw_arc(at, radius, 0.0, TAU, 20, color, OUTLINE_WIDTH + 0.6, true)
	else:
		draw_circle(at, radius + 1.0, Color(0.0, 0.0, 0.0, 0.5))
		draw_circle(at, radius, color)


func is_showing_rift_portal() -> bool:
	if _stage == null or not is_instance_valid(_stage.rift_portal):
		return false
	if _stage.rift_portal.consumed:
		return false
	if _stage.has_method("is_rift_portal_combat_locked") and bool(_stage.call("is_rift_portal_combat_locked")):
		return false
	return true


func _draw_rift_portal(world: Vector3) -> void:
	if _flat_distance(world) > _range_meters:
		_draw_rim_rift_arrow(world)
		return
	var at := to_map(world)
	var shadow_r := RIFT_RADIUS + 1.3
	var shadow_diamond := PackedVector2Array([
		at + Vector2(0.0, -shadow_r),
		at + Vector2(shadow_r, 0.0),
		at + Vector2(0.0, shadow_r),
		at + Vector2(-shadow_r, 0.0),
	])
	draw_colored_polygon(shadow_diamond, Color(0.0, 0.0, 0.0, 0.62))
	var pulse_r := RIFT_RADIUS + 2.0 + 1.0 * (0.5 + 0.5 * sin(_beacon_phase * 1.4))
	draw_arc(at, pulse_r, 0.0, TAU, 16, Color(RIFT_COLOR, 0.36), 1.0, true)
	var diamond := PackedVector2Array([
		at + Vector2(0.0, -RIFT_RADIUS),
		at + Vector2(RIFT_RADIUS, 0.0),
		at + Vector2(0.0, RIFT_RADIUS),
		at + Vector2(-RIFT_RADIUS, 0.0),
	])
	draw_colored_polygon(diamond, RIFT_COLOR)
	var outline := diamond.duplicate()
	outline.append(diamond[0])
	draw_polyline(outline, Color(RIFT_OUTLINE_COLOR, 0.94), 1.2, true)


func _draw_rim_rift_arrow(world: Vector3) -> void:
	var centre := size * 0.5
	var at := to_map(world)
	var direction := (at - centre).normalized()
	if direction.is_zero_approx():
		direction = Vector2.UP
	var base := centre + direction * (minf(size.x, size.y) * 0.5 - RIM_WIDTH - 11.0)
	var tip := base + direction * 8.5
	var side := direction.orthogonal() * 4.2
	var tri := PackedVector2Array([tip, base + side, base - side])
	draw_colored_polygon(tri, RIFT_COLOR)
	var outline := PackedVector2Array([tip, base + side, base - side, tip])
	draw_polyline(outline, Color(RIFT_OUTLINE_COLOR, 0.92), 1.1, true)


func _draw_boss(world: Vector3) -> void:
	if _flat_distance(world) > _range_meters:
		_draw_rim_arrow(world, BOSS_COLOR)
		return
	var at := to_map(world)
	var diamond := PackedVector2Array([at + Vector2(0.0, -BOSS_RADIUS), at + Vector2(BOSS_RADIUS, 0.0),
		at + Vector2(0.0, BOSS_RADIUS), at + Vector2(-BOSS_RADIUS, 0.0)])
	draw_colored_polygon(diamond, BOSS_COLOR)
	var outline := diamond.duplicate()
	outline.append(diamond[0])
	draw_polyline(outline, Color(1.0, 0.44, 0.28, 0.9), 1.6, true)


func _draw_rim_arrow(world: Vector3, color: Color) -> void:
	var centre := size * 0.5
	var at := to_map(world)
	var direction := (at - centre).normalized()
	if direction.is_zero_approx():
		direction = Vector2.UP
	var base := centre + direction * (minf(size.x, size.y) * 0.5 - RIM_WIDTH - 12.0)
	var tip := base + direction * 9.0
	var side := direction.orthogonal() * 4.5
	draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), color)


func _draw_rim_enemy_pip(world: Vector3, enemy: Enemy, alpha: float, straggler := false) -> void:
	var centre := size * 0.5
	var direction := (to_map(world) - centre).normalized()
	if direction.is_zero_approx():
		direction = Vector2.UP
	var rim := centre + direction * (minf(size.x, size.y) * 0.5 - RIM_WIDTH - 6.0)
	if straggler:
		var tip := rim + direction * 5.0
		var base := rim - direction * 3.0
		var side := direction.orthogonal() * 4.2
		draw_colored_polygon(PackedVector2Array([tip + direction * 1.2, base + side * 1.2, base - side * 1.2]),
			Color(0.0, 0.0, 0.0, 0.72 * alpha))
		draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]),
			Color(ENEMY_COLOR, 0.96 * alpha))
		draw_arc(rim, 6.2 + 2.0 * (0.5 + 0.5 * sin(_beacon_phase)), 0.0, TAU, 20,
			Color(STRAGGLER_RING_COLOR, 0.78 * alpha), 1.2, true)
		return
	var pip_radius := 3.5 if enemy.is_miniboss_elite else 2.8
	draw_circle(rim, pip_radius + 1.2, Color(0.0, 0.0, 0.0, 0.68 * alpha))
	draw_circle(rim, pip_radius, Color(ENEMY_COLOR, 0.94 * alpha))
	if enemy.is_miniboss_elite or enemy.is_elite:
		draw_arc(rim, pip_radius + 0.7, 0.0, TAU, 16, Color(ELITE_RING_COLOR, 0.92 * alpha), 1.2, true)


func _draw_enemies(centre: Vector2) -> void:
	var limit := _map_scale() * _range_meters
	var non_boss: Array[Enemy] = []
	for enemy in _living_enemies():
		if is_instance_valid(enemy) and not enemy.is_boss:
			non_boss.append(enemy)
	var straggler_mode := non_boss.size() > 0 and non_boss.size() <= STRAGGLER_THRESHOLD
	var beacon_t := 0.5 + 0.5 * sin(_beacon_phase)
	for enemy in non_boss:
		var alpha := ENEMY_FLEE_ALPHA if enemy.state == Enemy.State.FLEE else 1.0
		if _flat_distance(enemy.global_position) > _range_meters:
			if _show_out_of_range_enemies or straggler_mode:
				_draw_rim_enemy_pip(enemy.global_position, enemy, alpha, straggler_mode)
			continue
		var at := to_map(enemy.global_position)
		if at.distance_to(centre) > limit:
			if _show_out_of_range_enemies or straggler_mode:
				_draw_rim_enemy_pip(enemy.global_position, enemy, alpha, straggler_mode)
			continue
		var r := MINIBOSS_RADIUS if enemy.is_miniboss_elite else (ELITE_RADIUS if enemy.is_elite else ENEMY_RADIUS)
		if straggler_mode:
			r += 0.8
			draw_arc(at, r + 2.4 + 3.2 * beacon_t, 0.0, TAU, 24,
				Color(STRAGGLER_RING_COLOR, (0.85 - 0.35 * beacon_t) * alpha), 1.4, true)
		draw_circle(at, r + 1.5, Color(0.0, 0.0, 0.0, 0.78 * alpha))
		draw_circle(at, r, Color(ENEMY_COLOR, alpha))
		if enemy.is_miniboss_elite:
			draw_arc(at, r + 0.7, 0.0, TAU, 20, Color(MINIBOSS_RING_COLOR, 0.95 * alpha), 1.5, true)
		elif enemy.is_elite:
			draw_arc(at, r + 0.6, 0.0, TAU, 16, Color(ELITE_RING_COLOR, 0.92 * alpha), 1.2, true)


func _draw_pulses(centre: Vector2, radius: float) -> void:
	for pulse in _pulses:
		var t := float(pulse.age) / PULSE_TIME
		var color := Color(PULSE_COLOR, (1.0 - t) * 0.85)
		var world: Vector3 = pulse.position
		if _flat_distance(world) <= _range_meters:
			draw_arc(to_map(world), 4.0 + 12.0 * t, 0.0, TAU, 24, color, 2.0, true)
		else:
			var direction := (to_map(world) - centre).normalized()
			if direction.is_zero_approx():
				direction = Vector2.UP
			var rim := centre + direction * (radius - RIM_WIDTH - 6.0)
			draw_circle(rim, 3.0 + 3.0 * (1.0 - t), color)


func _draw_player(centre: Vector2) -> void:
	var chevron := PackedVector2Array([centre + Vector2(0.0, -9.0), centre + Vector2(6.0, 6.0),
		centre + Vector2(0.0, 3.0), centre + Vector2(-6.0, 6.0)])
	var outline := chevron.duplicate()
	outline.append(chevron[0])
	draw_polyline(outline, Color(0.0, 0.0, 0.0, 0.8), 2.0, true)
	draw_colored_polygon(chevron, PLAYER_COLOR)
