class_name EnemyHealthBars
extends Control
## Projects room enemies in the HUD without modifying their combat state.

const MAX_RANGE := 32.0
const NEAR_RANGE := 18.0
const AIM_COSINE := 0.9902680687 # cos(8 degrees)
const REVEAL_TIME := 0.10
const BAR_SIZE := Vector2(58, 5)
const ELITE_BAR_SIZE := Vector2(72, 6)
const MINIBOSS_BAR_SIZE := Vector2(124, 9)
const TRACK_COLOR := Color(0.06, 0.06, 0.07, 0.85)
const DEFAULT_FILL := Color("f26464")
const SHIELD_COLOR := Color("73f1ff")
const ELITE_MARK_COLOR := Color("ffd75e")
const MINIBOSS_BORDER_COLOR := Color("f5be4f")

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
		"title": enemy.miniboss_title,
	}


func _draw() -> void:
	if not _can_show():
		return
	var font := get_theme_default_font()
	for bar in _shown.values():
		var elite: bool = bar.get("elite", false)
		var miniboss_el: bool = bar.get("miniboss_elite", false)
		var size: Vector2 = MINIBOSS_BAR_SIZE if miniboss_el else (ELITE_BAR_SIZE if elite else BAR_SIZE)
		var origin: Vector2 = (bar.position - Vector2(size.x * 0.5, size.y)).round()
		var inner := origin + Vector2.ONE
		var interior := size - Vector2(2, 2)
		var current := _fill_width(bar.health, bar.max_health, interior.x)
		var delayed := _fill_width(bar.delayed, bar.max_health, interior.x)
		if miniboss_el:
			draw_rect(Rect2(origin - Vector2(2, 2), size + Vector2(4, 4)), Color(MINIBOSS_BORDER_COLOR, 0.92 * bar.alpha), false, 1.5)
		draw_rect(Rect2(origin, size), Color(TRACK_COLOR, TRACK_COLOR.a * bar.alpha))
		draw_rect(Rect2(inner, Vector2(current, interior.y)), Color(_fill, bar.alpha))
		if delayed > current:
			draw_rect(Rect2(inner + Vector2(current, 0), Vector2(delayed - current, interior.y)),
				Color(Color.WHITE, bar.alpha))
		if miniboss_el:
			var mark := origin + Vector2(-9.0, size.y * 0.5)
			draw_colored_polygon(PackedVector2Array([
				mark + Vector2(0, -5), mark + Vector2(5, 0),
				mark + Vector2(0, 5), mark + Vector2(-5, 0)]), Color(MINIBOSS_BORDER_COLOR, bar.alpha))
			draw_colored_polygon(PackedVector2Array([
				mark + Vector2(0, -2.5), mark + Vector2(2.5, 0),
				mark + Vector2(0, 2.5), mark + Vector2(-2.5, 0)]), Color(SHIELD_COLOR, bar.alpha))
		elif elite:
			var mark := origin + Vector2(-5.0, size.y * 0.5)
			draw_colored_polygon(PackedVector2Array([
				mark + Vector2(0, -3), mark + Vector2(3, 0),
				mark + Vector2(0, 3), mark + Vector2(-3, 0)]), Color(ELITE_MARK_COLOR, bar.alpha))
		var shield_height := 4.0 if miniboss_el else 2.0
		var shield_gap := 6.0 if miniboss_el else 3.0
		if bar.max_shield > 0.0 or bar.shield > 0.0:
			var shield_origin := origin - Vector2(0, shield_gap)
			var shield_width := _fill_width(bar.shield, maxf(bar.max_shield, bar.shield), size.x)
			draw_rect(Rect2(shield_origin, Vector2(size.x, shield_height)), Color(TRACK_COLOR, TRACK_COLOR.a * bar.alpha))
			draw_rect(Rect2(shield_origin, Vector2(shield_width, shield_height)), Color(SHIELD_COLOR, bar.alpha))
		if miniboss_el and font != null:
			var tag_title := str(bar.get("title", ""))
			var label_text := "【精英试炼】%s" % (tag_title if not tag_title.is_empty() else "强化护盾精英")
			var font_size := 13
			var text_size := font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
			var plate_w := maxf(size.x + 16.0, text_size.x + 16.0)
			var plate_pos := Vector2(origin.x + size.x * 0.5 - plate_w * 0.5, origin.y - shield_gap - 22.0)
			draw_rect(Rect2(plate_pos, Vector2(plate_w, 18.0)), Color(0.06, 0.07, 0.10, 0.86 * bar.alpha))
			draw_rect(Rect2(plate_pos, Vector2(plate_w, 18.0)), Color(MINIBOSS_BORDER_COLOR, 0.80 * bar.alpha), false, 1.0)
			draw_string(font, Vector2(plate_pos.x, plate_pos.y + 13.5), label_text,
				HORIZONTAL_ALIGNMENT_CENTER, plate_w, font_size, Color(MINIBOSS_BORDER_COLOR, bar.alpha))


func _fill_width(value: float, maximum: float, width: float) -> float:
	return roundf(width * clampf(value / maxf(maximum, 0.001), 0.0, 1.0))
