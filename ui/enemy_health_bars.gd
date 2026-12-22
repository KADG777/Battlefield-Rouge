class_name EnemyHealthBars
extends Control
## Projects room enemies in the HUD without modifying their combat state.

const MAX_RANGE := 32.0
const NEAR_RANGE := 18.0
const AIM_COSINE := 0.9902680687 # cos(8 degrees)
const REVEAL_TIME := 0.10
const BAR_SIZE := Vector2(58, 5)
const ELITE_BAR_SIZE := Vector2(76, 6)
const MINIBOSS_BAR_SIZE := Vector2(132, 9)
const TRACK_COLOR := CrystalStyle.GROOVE_FILL
const CASING_COLOR := CrystalStyle.OBSIDIAN_DEEP
const SLATE_BEVEL_LIGHT := CrystalStyle.COLD_SLATE_RIM
const BEVEL_SHADOW := Color(0.008, 0.010, 0.016, 0.90)
const DEFAULT_FILL := CrystalStyle.WARNING_CRIMSON
const TRAIL_COLOR := Color("e2d9cd")
const SHIELD_COLOR := Color("62a9cc")
const SHIELD_SHEEN := Color("a8dcf0")
const ELITE_CORE_COLOR := CrystalStyle.DUAL_BRONZE_CORE
const ELITE_RIM_COLOR := CrystalStyle.DUAL_BRONZE_RIM
const MINIBOSS_BRONZE_CORE := CrystalStyle.BOSS_BRONZE_CORE
const MINIBOSS_BRONZE_RIM := CrystalStyle.DUAL_BRONZE_RIM
const MINIBOSS_PRISM_CORE := Color("9ac5da")
const MINIBOSS_PRISM_RIM := Color("d7edf7")

class Entry:
	var enemy: WeakRef
	var trail := HealthTrail.new()
	var hitboxes: Array[WeakRef] = []
	var head_shape: WeakRef
	var was_damaged := false
	var unobstructed := false
	var alpha := 0.0

var _player: Player
var _room: Node
var _fill := DEFAULT_FILL
var _tracked: Dictionary[int, Entry] = {}
var _shown: Dictionary[int, Dictionary] = {}
var _ray := PhysicsRayQueryParameters3D.new()


func _init() -> void:
	name = "EnemyHealthBars"
	mouse_filter = MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_ray.collision_mask = CollisionLayers.WORLD
	_ray.hit_from_inside = true


func setup(player: Player, room: Node, enemies: Array[Enemy] = [], accent := DEFAULT_FILL) -> void:
	_player = player
	_room = room
	_fill = accent
	_player.health.died.connect(_on_player_died)
	Events.enemy_registered.connect(_track)
	if enemies.is_empty():
		for node in room.find_children("*", "CharacterBody3D", true, false):
			_track(node)
	else:
		for enemy in enemies:
			_track(enemy)


func tracked_count() -> int:
	return _tracked.size()


## Snapshot of the bars being drawn, keyed by enemy instance ID.
func visible_entries() -> Dictionary[int, Dictionary]:
	if not _can_show():
		return {}
	return _shown.duplicate(true)


func _track(node: Node3D) -> void:
	var enemy := node as Enemy
	if enemy == null or enemy.is_boss or enemy.health == null or enemy.health.is_dead() \
			or not is_instance_valid(_player) or _player.health.is_dead() \
			or not _room.is_ancestor_of(enemy):
		return
	var id := enemy.get_instance_id()
	if _tracked.has(id):
		return
	var entry := Entry.new()
	entry.enemy = weakref(enemy)
	entry.trail.reset(enemy.health.health)
	for child in enemy.find_children("*", "StaticBody3D", true, false):
		var hitbox := child as Hitbox
		if hitbox == null or hitbox.health != enemy.health:
			continue
		entry.hitboxes.append(weakref(hitbox))
		if hitbox.name == &"HeadHitbox":
			for shape in hitbox.get_children():
				if shape is CollisionShape3D and shape.shape != null:
					entry.head_shape = weakref(shape)
					break
	_tracked[id] = entry
	enemy.health.damaged.connect(_on_enemy_damaged.bind(id))
	enemy.health.shield_changed.connect(_on_enemy_shield_changed.bind(id))
	enemy.health.died.connect(_on_enemy_died.bind(id), CONNECT_ONE_SHOT)
	enemy.tree_exiting.connect(_untrack.bind(id), CONNECT_ONE_SHOT)


func _on_enemy_damaged(_amount: float, _part: Hitbox.BodyPart, _source: Node, id: int) -> void:
	var entry := _tracked.get(id) as Entry
	if entry == null:
		return
	var enemy := entry.enemy.get_ref() as Enemy
	var health := enemy.health
	if health.is_dead():
		return
	entry.was_damaged = entry.was_damaged or health.health < health.max_health
	if get_tree().paused:
		return
	entry.trail.advance(health.health, 0.0)
	if _shown.has(id):
		var bar := _shown[id]
		bar.health = entry.trail.current
		bar.delayed = entry.trail.delayed
		bar.max_health = health.max_health
		bar.shield = health.shield_points
		if entry.was_damaged:
			bar.alpha = 1.0
		queue_redraw()


func _on_enemy_died(_source: Node, id: int) -> void:
	_untrack(id)


## A shield-only hit never emits `damaged`, so the reveal and the cyan shield
## strip refresh here instead.
func _on_enemy_shield_changed(points: float, id: int) -> void:
	var entry := _tracked.get(id) as Entry
	if entry == null:
		return
	var enemy := entry.enemy.get_ref() as Enemy
	var health := enemy.health
	if health.is_dead():
		return
	entry.was_damaged = entry.was_damaged or points < health.max_shield
	if get_tree().paused:
		return
	if _shown.has(id):
		var bar := _shown[id]
		bar.shield = points
		bar.max_shield = health.max_shield
		if entry.was_damaged:
			bar.alpha = 1.0
		queue_redraw()


func _untrack(id: int) -> void:
	_tracked.erase(id)
	if _shown.erase(id):
		queue_redraw()


func _on_player_died(_source: Node) -> void:
	_tracked.clear()
	_shown.clear()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_shown.clear()
		queue_redraw()


func _can_show() -> bool:
	if is_instance_valid(_player) and _player.boons != null and _player.boons.hides_enemy_warnings():
		return false
	return is_inside_tree() and not get_tree().paused and is_visible_in_tree() \
		and is_instance_valid(_player) and not _player.health.is_dead()


func _can_target(enemy: Enemy, entry: Entry) -> bool:
	if enemy.is_boss or (enemy is FearWisp and enemy.dormant):
		return false
	if entry.hitboxes.is_empty():
		return true
	for reference in entry.hitboxes:
		var hitbox := reference.get_ref() as Hitbox
		if is_instance_valid(hitbox) and (hitbox.collision_layer & CollisionLayers.HITBOXES) != 0:
			return true
	return false


func _anchor(enemy: Enemy, entry: Entry) -> Vector3:
	if entry.head_shape != null:
		var collision := entry.head_shape.get_ref() as CollisionShape3D
		if is_instance_valid(collision):
			var sphere := collision.shape as SphereShape3D
			if sphere != null:
				var local_up := collision.global_basis.transposed() * Vector3.UP
				return collision.global_position + Vector3.UP * sphere.radius * local_up.length()
			var bounds := collision.shape.get_debug_mesh().get_aabb()
			var world_bounds: AABB = collision.global_transform * bounds
			return Vector3(collision.global_position.x, world_bounds.end.y, collision.global_position.z)
	return enemy.global_position + Vector3.UP * (enemy.eye_height + 0.55)


func _physics_process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not _can_show() or _tracked.is_empty():
		return
	var space := camera.get_world_3d().direct_space_state
	_ray.from = camera.get_camera_transform().origin
	for id in _tracked.keys():
		var entry := _tracked[id]
		var enemy := entry.enemy.get_ref() as Enemy
		if not is_instance_valid(enemy) or enemy.health.is_dead():
			_untrack(id)
			continue
		entry.unobstructed = false
		if not _can_target(enemy, entry):
			continue
		_ray.to = _anchor(enemy, entry)
		if _ray.from.distance_squared_to(_ray.to) <= MAX_RANGE * MAX_RANGE \
				and not camera.is_position_behind(_ray.to):
			entry.unobstructed = space.intersect_ray(_ray).is_empty()


func _process(delta: float) -> void:
	var needs_redraw := not _shown.is_empty()
	_shown.clear()
	var camera := get_viewport().get_camera_3d()
	var show_bars := camera != null and _can_show()
	for id in _tracked.keys():
		var entry := _tracked[id]
		var enemy := entry.enemy.get_ref() as Enemy
		if not is_instance_valid(enemy) or enemy.health.is_dead():
			_untrack(id)
			continue
		var health := enemy.health
		entry.trail.advance(health.health, delta)
		entry.was_damaged = entry.was_damaged or health.health < health.max_health
		if show_bars and entry.unobstructed and _can_target(enemy, entry):
			_project(id, entry, enemy, camera, delta)
		else:
			entry.alpha = 0.0
	if needs_redraw or not _shown.is_empty():
		queue_redraw()


func _project(id: int, entry: Entry, enemy: Enemy, camera: Camera3D, delta: float) -> void:
	var anchor := _anchor(enemy, entry)
	var view := camera.get_camera_transform()
	var offset := anchor - view.origin
	var distance_squared := offset.length_squared()
	var in_aim := (-view.basis.z).dot(offset.normalized()) >= AIM_COSINE
	var is_miniboss_el: bool = enemy.is_miniboss_elite
	if distance_squared > MAX_RANGE * MAX_RANGE or camera.is_position_behind(anchor) \
			or (not is_miniboss_el and not entry.was_damaged and distance_squared > NEAR_RANGE * NEAR_RANGE and not in_aim):
		entry.alpha = 0.0
		return
	var point := camera.unproject_position(anchor)
	if not get_viewport_rect().has_point(point):
		entry.alpha = 0.0
		return
	var health := enemy.health
	entry.alpha = 1.0 if (entry.was_damaged or is_miniboss_el) else move_toward(entry.alpha, 1.0, delta / REVEAL_TIME)
	_shown[id] = {
		"position": get_global_transform_with_canvas().affine_inverse() * point,
		"health": entry.trail.current,
		"delayed": entry.trail.delayed,
		"max_health": health.max_health,
		"shield": health.shield_points,
		"max_shield": health.max_shield,
		"alpha": entry.alpha,
		"elite": enemy.is_elite,
		"miniboss_elite": is_miniboss_el,
	}


func _draw() -> void:
	if not _can_show():
		return
	for bar in _shown.values():
		var alpha: float = bar.alpha
		var elite: bool = bar.get("elite", false)
		var miniboss_el: bool = bar.get("miniboss_elite", false)
		var size: Vector2 = MINIBOSS_BAR_SIZE if miniboss_el else (ELITE_BAR_SIZE if elite else BAR_SIZE)
		var lift := 28.0 if miniboss_el else (14.0 if elite else 4.0)
		var origin: Vector2 = (bar.position - Vector2(size.x * 0.5, size.y + lift)).round()
		_draw_crystal_health_bar(origin, size, bar, alpha, elite, miniboss_el)
		var has_shield: bool = bar.max_shield > 0.0 or bar.shield > 0.0
		var top_y := origin.y - (3.5 if miniboss_el else (2.0 if elite else 1.0))
		if has_shield:
			top_y = _draw_crystal_shield_bar(origin, size, bar, alpha, elite, miniboss_el)
		if miniboss_el:
			_draw_miniboss_emblems(origin, size, top_y, alpha)
		elif elite:
			var mark := origin + Vector2(-8.0, size.y * 0.5)
			_draw_faceted_diamond_alpha(mark, 4.2, 4.2, ELITE_CORE_COLOR, ELITE_RIM_COLOR, alpha)


func _draw_crystal_health_bar(origin: Vector2, size: Vector2, bar: Dictionary,
		alpha: float, elite: bool, miniboss_el: bool) -> void:
	var pad := 3.5 if miniboss_el else (2.0 if elite else 1.0)
	var outer_rect := Rect2(origin - Vector2(pad, pad), size + Vector2(pad * 2.0, pad * 2.0))
	var outer_cuts := Vector4(5.0, 5.0, 3.5, 3.5) if miniboss_el \
		else (Vector4(3.0, 2.0, 3.0, 2.0) if elite else Vector4(2.0, 2.0, 2.0, 2.0))
	var shadow_offset := Vector2(2.0, 3.0) if miniboss_el else Vector2(1.0, 1.5)
	draw_colored_polygon(
		CrystalStyle.chamfer_polygon(Rect2(outer_rect.position + shadow_offset, outer_rect.size), outer_cuts),
		Color(0.006, 0.008, 0.012, (0.58 if miniboss_el else 0.45) * alpha))

	var outer_poly := CrystalStyle.chamfer_polygon(outer_rect, outer_cuts)
	draw_colored_polygon(outer_poly, Color(CASING_COLOR, CASING_COLOR.a * alpha))

	var lit_col := MINIBOSS_BRONZE_RIM if miniboss_el else (ELITE_RIM_COLOR if elite else SLATE_BEVEL_LIGHT)
	var lit_alpha := 0.88 if miniboss_el else (0.76 if elite else 0.62)
	var bevel_w := 1.4 if miniboss_el else (1.2 if elite else 1.0)
	_draw_chamfer_bevel(outer_poly, Color(lit_col, lit_alpha * alpha), Color(BEVEL_SHADOW, BEVEL_SHADOW.a * alpha), bevel_w)

	var trough_rect := Rect2(origin, size)
	var trough_cuts := Vector4(2.5, 2.5, 2.0, 2.0) if miniboss_el else Vector4(1.2, 1.2, 1.2, 1.2)
	var trough_poly := CrystalStyle.chamfer_polygon(trough_rect, trough_cuts)
	draw_colored_polygon(trough_poly, Color(TRACK_COLOR, TRACK_COLOR.a * alpha))
	if miniboss_el:
		var inner_loop := trough_poly.duplicate()
		inner_loop.append(trough_poly[0])
		draw_polyline(inner_loop, Color(0.006, 0.008, 0.012, 0.80 * alpha), 1.0, true)

	var inner := origin + Vector2.ONE
	var interior := size - Vector2(2.0, 2.0)
	var current := _fill_width(bar.health, bar.max_health, interior.x)
	var delayed := _fill_width(bar.delayed, bar.max_health, interior.x)
	if delayed > current:
		draw_rect(Rect2(inner + Vector2(current, 0.0), Vector2(delayed - current, interior.y)),
			Color(TRAIL_COLOR, 0.92 * alpha))
	if current > 0.5:
		var fill_rect := Rect2(inner, Vector2(current, interior.y))
		if current >= 3.0 and interior.y >= 3.0:
			draw_colored_polygon(CrystalStyle.chamfer_polygon(fill_rect, Vector4(1.0, 0.8, 1.0, 0.8)),
				Color(_fill, alpha))
		else:
			draw_rect(fill_rect, Color(_fill, alpha))
		var sheen_h := 1.5 if miniboss_el else 1.0
		draw_rect(Rect2(inner, Vector2(current, minf(sheen_h, interior.y * 0.45))),
			Color(_fill.lightened(0.24), (0.34 if miniboss_el else 0.24) * alpha))


func _draw_crystal_shield_bar(origin: Vector2, size: Vector2, bar: Dictionary,
		alpha: float, elite: bool, miniboss_el: bool) -> float:
	var shield_height := 4.5 if miniboss_el else (3.0 if elite else 2.5)
	var shield_gap := 10.5 if miniboss_el else (6.5 if elite else 4.5)
	var shield_origin := origin - Vector2(0.0, shield_gap)
	var pad := 1.5 if miniboss_el else 1.0
	var outer_rect := Rect2(shield_origin - Vector2(pad, pad),
		Vector2(size.x, shield_height) + Vector2(pad * 2.0, pad * 2.0))
	var cuts := Vector4(3.0, 3.0, 2.0, 2.0) if miniboss_el else Vector4(1.5, 1.5, 1.5, 1.5)
	var outer_poly := CrystalStyle.chamfer_polygon(outer_rect, cuts)
	draw_colored_polygon(outer_poly, Color(TRACK_COLOR, TRACK_COLOR.a * alpha))
	var rim_col := MINIBOSS_BRONZE_RIM.lerp(SLATE_BEVEL_LIGHT, 0.45) if miniboss_el else SLATE_BEVEL_LIGHT
	_draw_chamfer_bevel(outer_poly, Color(rim_col, (0.78 if miniboss_el else 0.55) * alpha),
		Color(BEVEL_SHADOW, 0.85 * alpha), 1.1 if miniboss_el else 0.9)
	var shield_width := _fill_width(bar.shield, maxf(bar.max_shield, bar.shield), size.x)
	if shield_width > 0.5:
		var fill_rect := Rect2(shield_origin, Vector2(shield_width, shield_height))
		if shield_width >= 3.0 and shield_height >= 3.0:
			draw_colored_polygon(CrystalStyle.chamfer_polygon(fill_rect, Vector4(1.2, 1.2, 1.0, 1.0)),
				Color(SHIELD_COLOR, alpha))
		else:
			draw_rect(fill_rect, Color(SHIELD_COLOR, alpha))
		draw_rect(Rect2(shield_origin, Vector2(shield_width, minf(1.2, shield_height * 0.40))),
			Color(SHIELD_SHEEN, 0.42 * alpha))
	return outer_rect.position.y


func _draw_miniboss_emblems(origin: Vector2, size: Vector2, top_y: float, alpha: float) -> void:
	var mid_y := origin.y + size.y * 0.5
	var left_mark := Vector2(origin.x - 11.0, mid_y)
	var right_mark := Vector2(origin.x + size.x + 11.0, mid_y)
	var lip_col := Color(MINIBOSS_BRONZE_RIM, 0.72 * alpha)
	draw_line(Vector2(origin.x - 6.0, mid_y), Vector2(origin.x - 3.5, mid_y), lip_col, 1.2, true)
	draw_line(Vector2(origin.x + size.x + 3.5, mid_y), Vector2(origin.x + size.x + 6.0, mid_y), lip_col, 1.2, true)
	for mark: Vector2 in [left_mark, right_mark]:
		_draw_faceted_diamond_alpha(mark, 5.4, 5.4, MINIBOSS_BRONZE_CORE, MINIBOSS_BRONZE_RIM, alpha)
		_draw_faceted_diamond_alpha(mark, 2.3, 2.3, MINIBOSS_PRISM_CORE, MINIBOSS_PRISM_RIM, alpha)

	var crest_center := Vector2(origin.x + size.x * 0.5, top_y - 7.0)
	var line_y := top_y - 2.4
	draw_line(Vector2(crest_center.x - 24.0, line_y - 0.5), Vector2(crest_center.x + 24.0, line_y - 0.5),
		Color(0.006, 0.008, 0.012, 0.88 * alpha), 1.5, true)
	draw_line(Vector2(crest_center.x - 21.0, line_y + 0.5), Vector2(crest_center.x + 21.0, line_y + 0.5),
		Color(MINIBOSS_BRONZE_RIM, 0.58 * alpha), 1.0, true)
	for side: float in [-1.0, 1.0]:
		var wing := crest_center + Vector2(side * 9.2, 1.6)
		_draw_faceted_diamond_alpha(wing, 3.4, 4.2, ELITE_CORE_COLOR, MINIBOSS_BRONZE_RIM, alpha)
	_draw_faceted_diamond_alpha(crest_center + Vector2(0.0, -1.0), 5.2, 6.6,
		MINIBOSS_BRONZE_CORE, MINIBOSS_BRONZE_RIM, alpha)
	_draw_faceted_diamond_alpha(crest_center + Vector2(0.0, -1.0), 2.3, 3.0,
		MINIBOSS_PRISM_CORE, MINIBOSS_PRISM_RIM, alpha)


func _draw_chamfer_bevel(poly: PackedVector2Array, lit: Color, shadow: Color, width: float) -> void:
	var mid := lit.lerp(shadow, 0.52)
	draw_line(poly[7], poly[0], lit, width, true)
	draw_line(poly[0], poly[1], lit, width, true)
	draw_line(poly[6], poly[7], Color(lit.r, lit.g, lit.b, lit.a * 0.82), width * 0.9, true)
	draw_line(poly[1], poly[2], mid, width * 0.85, true)
	draw_line(poly[5], poly[6], mid, width * 0.85, true)
	draw_line(poly[2], poly[3], shadow, width, true)
	draw_line(poly[3], poly[4], shadow, width, true)
	draw_line(poly[4], poly[5], shadow, width, true)


func _draw_faceted_diamond_alpha(center: Vector2, rx: float, ry: float,
		core: Color, rim: Color, alpha: float) -> void:
	var top := center + Vector2(0.0, -ry)
	var right := center + Vector2(rx, 0.0)
	var bot := center + Vector2(0.0, ry)
	var left := center + Vector2(-rx, 0.0)
	draw_colored_polygon(PackedVector2Array([
		top + Vector2(-0.8, -0.8),
		right + Vector2(0.8, -0.8),
		bot + Vector2(0.8, 0.8),
		left + Vector2(-0.8, 0.8),
	]), Color(0.01, 0.012, 0.018, 0.78 * alpha))
	draw_colored_polygon(PackedVector2Array([center, top, left]), Color(rim.lerp(core, 0.35), alpha))
	draw_colored_polygon(PackedVector2Array([center, top, right]), Color(core, alpha))
	draw_colored_polygon(PackedVector2Array([center, left, bot]), Color(core.darkened(0.32), alpha))
	draw_colored_polygon(PackedVector2Array([center, right, bot]), Color(core.darkened(0.56), alpha))


func _fill_width(value: float, maximum: float, width: float) -> float:
	return roundf(width * clampf(value / maxf(maximum, 0.001), 0.0, 1.0))
