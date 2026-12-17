class_name FiringPositionBoard
extends RefCounted
## One per zone. Enemies reserve the firing position they picked so the others
## do not crowd onto the same spot (issue #40). The zone director owns it and
## hands it to each enemy through setup(); a claim is dropped when its owner is
## freed, even if the owner forgot to release it.

var _claims: Dictionary = {}


func claim(owner: Object, point: Vector3) -> void:
	_claims[owner] = point


func release(owner: Object) -> void:
	_claims.erase(owner)


## Whether another owner has reserved a spot within `spacing` metres in 3D
## space (prevents cross-floor false blocking on stacked walkways/balconies).
## Freed owners are skipped without touching the dictionary.
func is_taken(point: Vector3, spacing: float, except: Object = null) -> bool:
	var spacing_sq := spacing * spacing
	for owner in _claims:
		if owner == except or not is_instance_valid(owner):
			continue
		var claimed: Vector3 = _claims[owner]
		if claimed.distance_squared_to(point) < spacing_sq:
			return true
	return false


## Returns all active 3D claimed positions excluding `except` for TacticalQuery3D
## spacing and ally-spread scoring.
func get_claimed_positions(except: Object = null) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for owner in _claims:
		if owner == except or not is_instance_valid(owner):
			continue
		positions.append(_claims[owner] as Vector3)
	return positions


## Returns the NavMesh path when `to` is genuinely reachable from `from`, or empty otherwise.
static func reachable_path(
	nav_map: RID,
	from: Vector3,
	to: Vector3,
	max_end_gap := 1.25,
	max_end_height := 1.35,
	navigation_layers := GroundLocomotion3D.NAV_LAYER_GROUND
) -> PackedVector3Array:
	if not nav_map.is_valid() or NavigationServer3D.map_get_iteration_id(nav_map) == 0 \
			or NavigationServer3D.map_get_regions(nav_map).is_empty():
		return PackedVector3Array()
	var path := GroundLocomotion3D.query_nav_path(nav_map, from, to, true, navigation_layers)
	if path.is_empty():
		return PackedVector3Array()
	var last := path[path.size() - 1]
	if Vector2(last.x - to.x, last.z - to.z).length() > max_end_gap or absf(last.y - to.y) > max_end_height:
		return PackedVector3Array()
	return path


static func is_path_reachable(
	nav_map: RID,
	from: Vector3,
	to: Vector3,
	max_end_gap := 1.25,
	max_end_height := 1.35,
	navigation_layers := GroundLocomotion3D.NAV_LAYER_GROUND
) -> bool:
	return not reachable_path(nav_map, from, to, max_end_gap, max_end_height, navigation_layers).is_empty()


static func path_length(path: PackedVector3Array) -> float:
	if path.size() < 2:
		return 0.0
	var total := 0.0
	for i in range(path.size() - 1):
		total += path[i].distance_to(path[i + 1])
	return total
