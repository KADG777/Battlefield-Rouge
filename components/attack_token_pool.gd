class_name AttackTokenPool
extends RefCounted
## Lightweight deterministic Attack Token pool hosted by the active arena
## controller (with standalone fallback) to cap simultaneous melee/rush
## commitments through narrow corridors and prevent multi-enemy pileups.
##
## Guarantees zero token leaks across death, stun, time-stop, retreat, and
## tree-exit paths via explicit release + automatic validity pruning.
## Zero global randf() calls and zero cross-run static mutable state (AC-07).

const DEFAULT_MAX_TOKENS := 2
const DEFAULT_TOKEN_TTL := 3.5

var max_tokens := DEFAULT_MAX_TOKENS
var _leases: Dictionary = {} # owner_id: int -> Dictionary


func _init(p_max_tokens: int = DEFAULT_MAX_TOKENS) -> void:
	max_tokens = maxi(1, p_max_tokens)


func clear() -> void:
	_leases.clear()


func active_count() -> int:
	prune()
	return _leases.size()


func available_count() -> int:
	return maxi(0, max_tokens - active_count())


func has_token(owner: Object) -> bool:
	if not is_instance_valid(owner):
		return false
	prune()
	return _leases.has(owner.get_instance_id())


## Attempts to acquire (or renew) an attack token for `owner`.
## Returns true if granted, false when concurrency limit is reached.
func try_acquire(
	owner: Object,
	channel: StringName = &"melee_rush",
	max_duration: float = DEFAULT_TOKEN_TTL
) -> bool:
	if not _is_owner_eligible(owner):
		if owner != null:
			_leases.erase(owner.get_instance_id())
		return false
	prune()
	var oid := owner.get_instance_id()
	var now := SimClock.now()
	var ttl := maxf(0.25, max_duration)
	if _leases.has(oid):
		var lease: Dictionary = _leases[oid]
		lease["channel"] = channel
		lease["acquired_at"] = now
		lease["max_duration"] = ttl
		return true
	if _leases.size() >= max_tokens:
		return false
	_leases[oid] = {
		"owner": owner,
		"channel": channel,
		"acquired_at": now,
		"max_duration": ttl,
	}
	return true


func release(owner: Object) -> void:
	if owner == null:
		return
	_leases.erase(owner.get_instance_id())


## Removes leases whose owners were freed, exited tree, died, were stunned,
## time-stopped, or exceeded their TTL.
func prune() -> void:
	if _leases.is_empty():
		return
	var now := SimClock.now()
	var stale: Array[int] = []
	for oid in _leases:
		var lease: Dictionary = _leases[oid]
		var owner: Object = lease.get("owner")
		if not _is_owner_eligible(owner):
			stale.append(int(oid))
			continue
		var acquired_at := float(lease.get("acquired_at", 0.0))
		var max_dur := float(lease.get("max_duration", DEFAULT_TOKEN_TTL))
		if now - acquired_at >= max_dur or now < acquired_at:
			stale.append(int(oid))
	for oid: int in stale:
		_leases.erase(oid)


static func _is_owner_eligible(owner: Object) -> bool:
	if not is_instance_valid(owner):
		return false
	if owner is Node:
		var node := owner as Node
		if not node.is_inside_tree():
			return false
		var hp := node.get_node_or_null("Health") as Health
		if hp != null and hp.is_dead():
			return false
	if "boon_stunned" in owner and bool(owner.get("boon_stunned")):
		return false
	if "boon_time_scale" in owner and float(owner.get("boon_time_scale")) <= 0.0:
		return false
	if "state" in owner:
		# Enemy.State.DEAD == 4, Enemy.State.FLEE == 5; avoid importing Enemy.
		var st := int(owner.get("state"))
		if st == 4 or st == 5:
			return false
	return true
