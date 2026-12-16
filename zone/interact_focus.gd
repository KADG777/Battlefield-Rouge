class_name InteractFocus
extends RefCounted
## Unified gaze-and-distance focus arbiter for competing interactables in RealmStage.
## Keeps single-candidate interactions permissive (no camera-aim requirement when alone)
## while strictly resolving overlapping targets (e.g. Boss PortableKeepsakeBox vs exit portal,
## or multi-door choices) by player view direction first and relative proximity second.

enum Kind {
	NONE = 0,
	TALENT_ORB = 1,
	SHOP_PEDESTAL = 2,
	REST_ALTAR = 3,
	RIFT_PORTAL = 4,
	KEEPSAKE_BOX = 5,
	EXIT_DOOR = 6,
}

## Minimum gaze alignment dot required when competing targets are present and at least
## one candidate lies in front of the player's camera/facing direction.
const COMPETING_MIN_DOT := 0.35
const GAZE_WEIGHT := 1.0
const DIST_RATIO_PENALTY := 0.22


static func empty_result() -> Dictionary:
	return {
		"kind": Kind.NONE,
		"index": -1,
		"target": null,
		"dot": -1.0,
		"distance": INF,
		"score": -INF,
		"competing_count": 0,
	}


static func make_candidate(
	kind: int,
	position: Vector3,
	distance: float,
	max_range: float,
	index: int = -1,
	target: Node3D = null,
	priority: float = 0.0
) -> Dictionary:
	return {
		"kind": kind,
		"position": position,
		"distance": distance,
		"max_range": maxf(max_range, 0.001),
		"index": index,
		"target": target,
		"priority": priority,
	}


static func player_view_origin(player: Node3D) -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3.ZERO
	if player.has_method("eye_position"):
		var eye: Variant = player.call("eye_position")
		if eye is Vector3:
			return eye
	return player.global_position + Vector3(0.0, 1.6, 0.0)


static func player_view_forward(player: Node3D) -> Vector3:
	if player == null or not is_instance_valid(player):
		return Vector3.FORWARD
	if player.has_method("view_forward"):
		var fwd: Variant = player.call("view_forward")
		if fwd is Vector3 and fwd.length_squared() > 0.0001:
			return fwd.normalized()
	var fallback := -player.global_basis.z
	if fallback.length_squared() > 0.0001:
		return fallback.normalized()
	return Vector3.FORWARD


## Computes gaze alignment in [-1, 1], weighting horizontal yaw heavily (0.75) while keeping
## 3D pitch sensitivity (0.25) so looking slightly down at a chest vs up at a portal feels natural.
static func gaze_alignment(view_origin: Vector3, view_forward: Vector3, target_pos: Vector3) -> float:
	var fwd := view_forward.normalized() if view_forward.length_squared() > 0.0001 else Vector3.FORWARD
	var delta_3d := target_pos - view_origin
	var dot_3d := 1.0 if delta_3d.length_squared() < 0.0025 else fwd.dot(delta_3d.normalized())

	var flat_fwd := Vector2(fwd.x, fwd.z)
	if flat_fwd.length_squared() < 0.0001:
		return clampf(dot_3d, -1.0, 1.0)
	flat_fwd = flat_fwd.normalized()

	var flat_delta := Vector2(delta_3d.x, delta_3d.z)
	var dot_flat := 1.0 if flat_delta.length_squared() < 0.0025 else flat_fwd.dot(flat_delta.normalized())
	return clampf(dot_flat * 0.75 + dot_3d * 0.25, -1.0, 1.0)


static func pick_for_player(player: Node3D, candidates: Array[Dictionary]) -> Dictionary:
	if player == null or not is_instance_valid(player) or candidates.is_empty():
		return empty_result()
	return pick(player_view_origin(player), player_view_forward(player), candidates)


static func pick(view_origin: Vector3, view_forward: Vector3, candidates: Array[Dictionary]) -> Dictionary:
	if candidates.is_empty():
		return empty_result()

	var count := candidates.size()
	if count == 1:
		var solo := candidates[0]
		var solo_pos: Vector3 = solo.get("position", view_origin)
		var solo_dist := float(solo.get("distance", 0.0))
		var solo_range := maxf(float(solo.get("max_range", 1.0)), 0.001)
		var solo_dot := gaze_alignment(view_origin, view_forward, solo_pos)
		var solo_score := solo_dot * GAZE_WEIGHT \
			- clampf(solo_dist / solo_range, 0.0, 1.0) * DIST_RATIO_PENALTY \
			+ float(solo.get("priority", 0.0))
		return {
			"kind": int(solo.get("kind", Kind.NONE)),
			"index": int(solo.get("index", -1)),
			"target": solo.get("target", null),
			"dot": solo_dot,
			"distance": solo_dist,
			"score": solo_score,
			"competing_count": 1,
		}

	var scored: Array[Dictionary] = []
	var has_front_facing := false
	for cand in candidates:
		var pos: Vector3 = cand.get("position", view_origin)
		var dist := float(cand.get("distance", INF))
		var max_r := maxf(float(cand.get("max_range", 1.0)), 0.001)
		var prio := float(cand.get("priority", 0.0))
		var dot := gaze_alignment(view_origin, view_forward, pos)
		var score := dot * GAZE_WEIGHT - clampf(dist / max_r, 0.0, 1.0) * DIST_RATIO_PENALTY + prio
		if dot >= COMPETING_MIN_DOT:
			has_front_facing = true
		scored.append({
			"kind": int(cand.get("kind", Kind.NONE)),
			"index": int(cand.get("index", -1)),
			"target": cand.get("target", null),
			"dot": dot,
			"distance": dist,
			"score": score,
			"competing_count": count,
		})

	var best: Dictionary = empty_result()
	for item in scored:
		var dot := float(item["dot"])
		if has_front_facing and dot < COMPETING_MIN_DOT:
			continue
		if _is_better(item, best):
			best = item
	return best


static func _is_better(candidate: Dictionary, current: Dictionary) -> bool:
	if int(current.get("kind", Kind.NONE)) == Kind.NONE:
		return true
	var c_score := float(candidate["score"])
	var b_score := float(current["score"])
	if not is_equal_approx(c_score, b_score):
		return c_score > b_score
	var c_dot := float(candidate["dot"])
	var b_dot := float(current["dot"])
	if not is_equal_approx(c_dot, b_dot):
		return c_dot > b_dot
	return float(candidate["distance"]) < float(current["distance"])
