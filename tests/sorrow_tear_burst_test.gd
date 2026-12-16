extends Node3D
## Verifies Sorrow 3-tear Tear Burst anchoring, grounding, cooldown semantics,
## sorrow_shards blast origin, flying-target handling, and FPS sightline VFX caps.

const GUN_CARD := "res://buffs/resources/sorrow/sorrow_gun_needles.tres"
const SHARDS_CARD := "res://buffs/resources/sorrow/sorrow_shards.tres"
const FLOOD_CARD := "res://buffs/resources/sorrow/sorrow_flood.tres"

var _player: Player
var _manager: BoonManager
var _effect: SorrowEffect
var _checks := 0
var _failed := 0


class Target extends CharacterBody3D:
	var health: Health
	var boon_time_scale := 1.0


func _ready() -> void:
	await get_tree().process_frame
	await _run()
	print("SORROW TEAR BURST: %d checks, %d failed" % [_checks, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _run() -> void:
	_build_static_box("MainFloor", Vector3(0.0, -0.5, -10.0), Vector3(80.0, 1.0, 80.0))
	_build_static_box("ElevatedPlatform", Vector3(12.0, 1.7, -8.0), Vector3(8.0, 1.0, 8.0))

	_player = (load("res://actors/player/player.tscn") as PackedScene).instantiate() as Player
	_player.position = Vector3.ZERO
	add_child(_player)
	_player.set_physics_process(false)
	_player.weapon.set_process(false)
	_player.melee.set_process(false)
	_player.dash.set_physics_process(false)
	_manager = _player.boons
	_manager.set_physics_process(false)
	_check("equip sorrow gun core", _manager.equip(load(GUN_CARD) as BoonData))
	_effect = _manager.effect_for(load("res://buffs/effects/sorrow_effect.gd")) as SorrowEffect
	_effect.tear_magnet = false

	# Wait for Jolt physics frame 0+ so StaticBody3D floor colliders are active.
	for _i in 3:
		await get_tree().physics_frame

	await _test_grounding_and_single_pool()
	await _test_missing_position_and_shards_anchor()
	await _test_rapid_fire_cooldown_and_charge_integrity()
	await _test_flying_target_no_midair_pool()
	await _test_elevated_platform_grounding()
	await _test_sightline_caps_and_near_camera_damping()


func _test_grounding_and_single_pool() -> void:
	_clear_fx()
	var enemy := _target(Vector3(0.0, 0.0, -8.0))
	await get_tree().physics_frame
	SorrowSplash._last_fire.clear()
	_effect._charge = SorrowEffect.CHARGE_MAX

	var headshot_pos := Vector3(0.0, 1.55, -8.0)
	_effect.on_event(&"hit_after", {
		"kind": &"gun",
		"target": enemy,
		"dealt": 35.0,
		"position": headshot_pos,
		"proc_depth": 0,
	})
	await get_tree().physics_frame
	await get_tree().physics_frame

	var pools := _find_pools()
	var rings := _find_rings()
	var bursts := _find_bursts()
	_check("tear burst spawns exactly one unified water pool (no double puddle)", pools.size() == 1,
		"pools=%d" % pools.size())
	var all_pools_grounded := not pools.is_empty()
	for pool_node in pools:
		var p := pool_node.global_position
		if p.y < 0.0 or p.y > 0.16:
			all_pools_grounded = false
	if not pools.is_empty():
		var p := pools[0].global_position
		var xz_err := Vector2(p.x - enemy.global_position.x, p.z - enemy.global_position.z).length()
		_check("tear burst pool anchors horizontally on struck enemy", xz_err < 0.15,
			"pos=%s" % [p])
		_check("all tear burst pools snap cleanly to ground instead of floating at headshot height",
			all_pools_grounded, "ys=%s" % [pools.map(func(n: Node3D): return snappedf(n.global_position.y, 0.001))])
	_check("tear burst spawns immediate ground ripple ring", rings.size() >= 1, "rings=%d" % rings.size())
	var all_rings_grounded := not rings.is_empty()
	for ring_node in rings:
		if ring_node.global_position.y < 0.0 or ring_node.global_position.y > 0.18:
			all_rings_grounded = false
	if not rings.is_empty():
		_check("all tear burst ripple rings snap to ground (not chest height)",
			all_rings_grounded, "ys=%s" % [rings.map(func(n: Node3D): return snappedf(n.global_position.y, 0.001))])
	_check("tear burst spawns compact impact core", bursts.size() == 1, "bursts=%d" % bursts.size())
	if not bursts.is_empty():
		var b := bursts[0]
		_check("impact core anchors at true hit point (not eye-height +0.45 offset)",
			b.global_position.distance_to(headshot_pos) < 0.25, "burst_pos=%s" % [b.global_position])
		var sphere_r := _burst_sphere_radius(b)
		_check("impact core sphere radius is tightly capped (<= 1.35m)",
			sphere_r > 0.0 and sphere_r <= 1.35, "radius=%.2f" % sphere_r)
	enemy.queue_free()


func _test_missing_position_and_shards_anchor() -> void:
	_clear_fx()
	_check("equip sorrow shards", _manager.equip(load(SHARDS_CARD) as BoonData))
	# Place struck enemy 18m away (outside 13m tear burst splash from player_neighbor at 1.5m).
	var struck := _target(Vector3(0.0, 0.0, -18.0))
	var enemy_neighbor := _target(Vector3(1.5, 0.0, -18.0))
	var player_neighbor := _target(Vector3(1.5, 0.0, 0.0))
	await get_tree().physics_frame

	var en_hp_before := enemy_neighbor.health.health
	var pl_hp_before := player_neighbor.health.health
	SorrowSplash._last_fire.clear()
	_effect._charge = SorrowEffect.CHARGE_MAX

	# Deliberately omit "position" key from hit_after ctx.
	_effect.on_event(&"hit_after", {
		"kind": &"gun",
		"target": struck,
		"dealt": 35.0,
		"proc_depth": 0,
	})
	await get_tree().physics_frame

	_check("sorrow_shards damages neighbor near struck enemy when ctx.position is absent",
		enemy_neighbor.health.health < en_hp_before and _effect.erosion_layers(enemy_neighbor) >= 2,
		"hp=%.1f->%.1f layers=%d" % [en_hp_before, enemy_neighbor.health.health, _effect.erosion_layers(enemy_neighbor)])
	_check("sorrow_shards never falls back to player.global_position",
		is_equal_approx(player_neighbor.health.health, pl_hp_before) and _effect.erosion_layers(player_neighbor) == 0,
		"player_neighbor_hp=%.1f->%.1f layers=%d" % [pl_hp_before, player_neighbor.health.health, _effect.erosion_layers(player_neighbor)])

	var pools := _find_pools()
	if not pools.is_empty():
		var p := pools[0].global_position
		_check("tear burst VFX stays on struck enemy even when ctx.position is absent",
			Vector2(p.x, p.z).distance_to(Vector2(0.0, -18.0)) < 0.2, "pool_pos=%s" % [p])
	struck.queue_free()
	enemy_neighbor.queue_free()
	player_neighbor.queue_free()


func _test_rapid_fire_cooldown_and_charge_integrity() -> void:
	_clear_fx()
	var struck := _target(Vector3(-8.0, 0.0, -8.0))
	# 4.2m away: inside base 6.5m & tear burst 13m splash, OUTSIDE sorrow_shards 3.0m AoE!
	var neighbor := _target(Vector3(-3.8, 0.0, -8.0))
	await get_tree().physics_frame

	SorrowSplash._last_fire.clear()
	_effect._charge = 0
	# Shot 1: ordinary splash starts the 0.18s target cooldown.
	_effect.on_event(&"hit_after", {
		"kind": &"gun",
		"target": struck,
		"dealt": 30.0,
		"position": struck.global_position + Vector3.UP,
		"proc_depth": 0,
	})
	var hp_after_normal := neighbor.health.health
	_check("ordinary shot 1 triggers base splash", hp_after_normal < 900.0, "hp=%.1f" % hp_after_normal)

	# Shot 2 within 0.05s (< 0.18s COOLDOWN) with full 3 tear charge MUST fire Tear Burst,
	# NOT silently eat charge with 0 splash damage.
	SorrowSplash.advance_clock(0.05)
	_effect._charge = SorrowEffect.CHARGE_MAX
	_effect.on_event(&"hit_after", {
		"kind": &"gun",
		"target": struck,
		"dealt": 30.0,
		"position": struck.global_position + Vector3.UP,
		"proc_depth": 0,
	})
	var hp_after_burst := neighbor.health.health
	_check("full tear burst bypasses ordinary 0.18s cooldown and deals real splash damage",
		hp_after_burst < hp_after_normal - 15.0 and _effect._charge == 0,
		"hp=%.1f->%.1f charge=%d" % [hp_after_normal, hp_after_burst, _effect._charge])

	# Shot 3 on same frame (e.g. shotgun multi-pellet) must be blocked by cooldown (no double trigger).
	_effect.on_event(&"hit_after", {
		"kind": &"gun",
		"target": struck,
		"dealt": 30.0,
		"position": struck.global_position + Vector3.UP,
		"proc_depth": 0,
	})
	_check("same-frame follow-up pellet respects cooldown after tear burst",
		is_equal_approx(neighbor.health.health, hp_after_burst),
		"hp=%.1f vs %.1f" % [neighbor.health.health, hp_after_burst])

	# Invalid hit (missing target & origin) must NEVER consume charge.
	_effect._charge = SorrowEffect.CHARGE_MAX
	_effect._cast_splash({"kind": &"gun", "dealt": 30.0, "proc_depth": 0}, SorrowEffect.GUN)
	_check("invalid splash context preserves full tear charge",
		_effect._charge == SorrowEffect.CHARGE_MAX, "charge=%d" % _effect._charge)

	struck.queue_free()
	neighbor.queue_free()


func _test_flying_target_no_midair_pool() -> void:
	_clear_fx()
	var flyer := _target(Vector3(-4.0, 4.5, -8.0))
	await get_tree().physics_frame
	SorrowSplash._last_fire.clear()
	_effect._charge = SorrowEffect.CHARGE_MAX

	_effect.on_event(&"hit_after", {
		"kind": &"gun",
		"target": flyer,
		"dealt": 35.0,
		"position": Vector3(-4.0, 4.6, -8.0),
		"proc_depth": 0,
	})
	await get_tree().physics_frame

	var pools := _find_pools()
	var rings := _find_rings()
	_check("high-altitude flying target spawns no mid-air horizontal water puddle",
		pools.is_empty(), "pools=%d" % pools.size())
	_check("high-altitude flying target spawns compact spatial ring instead",
		rings.size() >= 1, "rings=%d" % rings.size())
	if not rings.is_empty():
		var ring := rings[0]
		var quad := ring.mesh as PlaneMesh
		var half_w := quad.size.x * 0.5 if quad != null else 99.0
		_check("aerial spatial ring stays compact (half_size <= 3.4m) and has no tall crest wall",
			half_w <= 3.4 and ring.get_node_or_null("SorrowBreakingCrest") == null,
			"half_w=%.2f" % half_w)
	flyer.queue_free()


func _test_elevated_platform_grounding() -> void:
	_clear_fx()
	# ElevatedPlatform top surface is at y = 1.7 + 0.5 = 2.2
	var high_enemy := _target(Vector3(12.0, 2.2, -8.0))
	await get_tree().physics_frame
	SorrowSplash._last_fire.clear()
	_effect._charge = SorrowEffect.CHARGE_MAX

	_effect.on_event(&"hit_after", {
		"kind": &"gun",
		"target": high_enemy,
		"dealt": 35.0,
		"position": Vector3(12.0, 3.5, -8.0),
		"proc_depth": 0,
	})
	await get_tree().physics_frame

	var pools := _find_pools()
	var rings := _find_rings()
	var max_pool_err := 99.0
	if not pools.is_empty():
		max_pool_err = 0.0
		for p in pools:
			max_pool_err = maxf(max_pool_err, absf(p.global_position.y - 2.24))
	_check("elevated platform tear burst grounds all pools on platform surface (y~2.2)",
		not pools.is_empty() and max_pool_err < 0.16,
		"ys=%s" % [pools.map(func(n: Node3D): return snappedf(n.global_position.y, 0.001))])
	var max_ring_err := 99.0
	if not rings.is_empty():
		max_ring_err = 0.0
		for r in rings:
			max_ring_err = maxf(max_ring_err, absf(r.global_position.y - 2.24))
	_check("elevated platform tear burst grounds all ripple rings on platform surface (y~2.2)",
		not rings.is_empty() and max_ring_err < 0.18,
		"ys=%s" % [rings.map(func(n: Node3D): return snappedf(n.global_position.y, 0.001))])
	high_enemy.queue_free()


func _test_sightline_caps_and_near_camera_damping() -> void:
	_clear_fx()
	_check("equip sorrow flood (20.8m gameplay tear burst radius)", _manager.equip(load(FLOOD_CARD) as BoonData))
	var mid_enemy := _target(Vector3(0.0, 0.0, -8.0))
	var far_enemy := _target(Vector3(0.0, 0.0, -25.0)) # 17m from mid_enemy, inside 20.8m gameplay radius!
	await get_tree().physics_frame

	# Mid-range burst (~8m)
	var far_before := far_enemy.health.health
	SorrowSplash._last_fire.clear()
	_effect._charge = SorrowEffect.CHARGE_MAX
	_effect.on_event(&"hit_after", {
		"kind": &"gun",
		"target": mid_enemy,
		"dealt": 35.0,
		"position": Vector3(0.0, 1.2, -8.0),
		"proc_depth": 0,
	})
	await get_tree().physics_frame

	_check("flood tear burst preserves full 20.8m gameplay damage radius",
		far_enemy.health.health < far_before, "far_hp=%.1f->%.1f" % [far_before, far_enemy.health.health])
	var mid_bursts := _find_bursts()
	var mid_ring := _closest_ring(mid_enemy.global_position)
	var mid_core_r := _burst_sphere_radius(mid_bursts[0]) if not mid_bursts.is_empty() else 99.0
	var mid_ring_quad := mid_ring.mesh as PlaneMesh if mid_ring != null else null
	var mid_ring_half := mid_ring_quad.size.x * 0.5 if mid_ring_quad != null else 99.0
	var mid_ring_alpha := _shader_alpha_scale(mid_ring) if mid_ring != null else 99.0
	_check("flood tear burst visual ripple half-size stays strictly capped (<= 9.5m, not 50m)",
		mid_ring_half <= 9.5, "mid_ring_half=%.2f" % mid_ring_half)
	_check("flood tear burst visual core radius stays strictly capped (<= 1.35m)",
		mid_core_r <= 1.35, "mid_core_r=%.2f" % mid_core_r)

	mid_enemy.free()
	far_enemy.free()

	# Close-range point-blank burst (~2.2m from player camera)
	_clear_fx()
	var close_enemy := _target(Vector3(0.0, 0.0, -2.2))
	await get_tree().physics_frame
	SorrowSplash._last_fire.clear()
	_effect._charge = SorrowEffect.CHARGE_MAX
	_effect.on_event(&"hit_after", {
		"kind": &"gun",
		"target": close_enemy,
		"dealt": 35.0,
		"position": Vector3(0.0, 1.35, -2.2),
		"proc_depth": 0,
	})
	await get_tree().physics_frame

	var near_bursts := _find_bursts()
	var near_ring := _closest_ring(close_enemy.global_position)
	var near_core_r := _burst_sphere_radius(near_bursts[0]) if not near_bursts.is_empty() else 99.0
	var near_ring_alpha := _shader_alpha_scale(near_ring) if near_ring != null else 99.0
	_check("close-range tear burst adaptively shrinks eye-height core radius",
		near_core_r < mid_core_r and near_core_r <= 0.95,
		"near=%.2f mid=%.2f" % [near_core_r, mid_core_r])
	_check("close-range tear burst adaptively lowers ripple opacity to protect crosshair sightline",
		near_ring_alpha < mid_ring_alpha and near_ring_alpha <= 0.65,
		"near_alpha=%.2f mid_alpha=%.2f" % [near_ring_alpha, mid_ring_alpha])

	# Tear pickup at full charge must NOT spawn an eye-level >= 1.0m blinding sphere on the player!
	_clear_fx()
	_effect._charge = 2
	var tear := (load("res://objects/tear_crystal.tscn") as PackedScene).instantiate() as TearCrystal
	tear.position = _player.global_position + Vector3(0.0, 0.4, 0.0)
	add_child(tear)
	_effect.tears.append(tear)
	_effect._pickup(tear)
	await get_tree().physics_frame
	var pickup_bursts := _find_bursts()
	var blinding := false
	for b in pickup_bursts:
		if b.global_position.y >= _player.global_position.y + 0.85 and _burst_sphere_radius(b) >= 0.85:
			blinding = true
	_check("3rd tear pickup does not spawn a blinding eye-height volumetric sphere on the player",
		not blinding, "pickup_bursts=%d" % pickup_bursts.size())

	var burst_sound := SorrowSoundBank.get_sound(&"tear_burst")
	_check("tear_burst deterministic PCM sound is synthesized",
		burst_sound != null and burst_sound.data.size() > 1000,
		"bytes=%d" % (burst_sound.data.size() if burst_sound != null else 0))

	var slope_probe := Node3D.new()
	BoonVfxStyle.orient_to_normal(slope_probe, Vector3(0.25, 0.96, 0.10).normalized())
	_check("slope orientation keeps right-handed basis determinant (+1)",
		is_equal_approx(slope_probe.basis.determinant(), 1.0),
		"det=%.3f" % slope_probe.basis.determinant())
	slope_probe.free()

	close_enemy.queue_free()


func _build_static_box(node_name: String, center: Vector3, box_size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = CollisionLayers.WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = box_size
	shape.shape = box
	body.add_child(shape)
	body.position = center
	add_child(body)
	return body


func _target(point: Vector3) -> Target:
	var actor := Target.new()
	actor.position = point
	actor.health = Health.new()
	actor.health.name = "Health"
	actor.health.team = 1
	actor.health.max_health = 900.0
	actor.add_child(actor.health)
	var hitbox := Hitbox.new()
	hitbox.body_part = Hitbox.BodyPart.BODY
	hitbox.name = "Hitbox"
	hitbox.position = Vector3.UP * 1.0
	actor.add_child(hitbox)
	add_child(actor)
	_manager.register_enemy(actor)
	return actor


func _clear_fx() -> void:
	for node in _find_pools():
		node.free()
	for node in _find_rings():
		node.free()
	for node in _find_bursts():
		node.free()
	for child in get_children():
		if child is BoonVfxParticles:
			child.free()


func _find_pools() -> Array[SorrowWaterFx]:
	var out: Array[SorrowWaterFx] = []
	for child in get_children():
		if child is SorrowWaterFx and not (child as SorrowWaterFx)._is_streak:
			out.append(child as SorrowWaterFx)
	return out


func _find_rings() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for child in get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			var mat := mi.material_override as ShaderMaterial
			if mat != null and mat.shader != null and mat.shader.resource_path.ends_with("vfx_boon_sorrow_ripple.gdshader"):
				out.append(mi)
	return out


func _closest_ring(ref_pos: Vector3) -> MeshInstance3D:
	var best: MeshInstance3D = null
	var best_d := INF
	for ring in _find_rings():
		var d := ring.global_position.distance_to(ref_pos)
		if d < best_d:
			best_d = d
			best = ring
	return best


func _find_bursts() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for child in get_children():
		if child is Node3D and _burst_sphere_radius(child as Node3D) > 0.0:
			out.append(child as Node3D)
	return out


func _burst_sphere_radius(burst: Node3D) -> float:
	for child in burst.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh is SphereMesh:
			return ((child as MeshInstance3D).mesh as SphereMesh).radius
	return 0.0


func _shader_alpha_scale(mesh_node: MeshInstance3D) -> float:
	if mesh_node == null:
		return 1.0
	var mat := mesh_node.material_override as ShaderMaterial
	if mat == null:
		return 1.0
	var val = mat.get_shader_parameter("alpha_scale")
	return float(val) if val != null else 1.0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failed += 1
	print("%s %s%s" % ["PASS" if ok else "FAIL", label, "" if detail.is_empty() else "  (" + detail + ")"])
