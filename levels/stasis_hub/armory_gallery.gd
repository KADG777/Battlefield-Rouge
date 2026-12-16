class_name ArmoryGallery
extends Node3D
## Hades-inspired 5-weapon physical gallery for StasisHub.
## Displays all 5 real 3D weapon views on individual Ultra-1 / Matte Obsidian Crystal
## pedestals arranged in a concave sanctuary crescent arc, supporting direct walk-up
## equip/swap, direct unlock+equip, empty-slot crystal resonance sigil for the currently
## held weapon, and one-key inspection into WeaponArmory for Aspects & upgrades.

enum SlotState {
	LOCKED_UNAFFORDABLE,
	LOCKED_AFFORDABLE,
	AVAILABLE_ON_DISPLAY,
	EQUIPPED_HELD,
}

const ARC_CENTER_LOCAL := Vector3(4.60, 0.0, 0.0)
const ARC_RADIUS := 5.50
const ARC_STEP_DEG := 14.6
const PLINTH_COLLIDER_SIZE := Vector3(0.76, 1.04, 0.76)
const DISPLAY_BASE_Y := 1.48
const PICKUP_VFX_DURATION := 0.42
const PICKUP_SHARD_COUNT := 8

const TARGET_SHOWCASE_SPANS := {
	"obsidian_pistol": 0.56,
	"rifle": 0.82,
	"shotgun": 0.80,
	"gatling": 0.94,
	"laser": 0.84,
}

const WEAPON_ACCENTS := {
	"obsidian_pistol": Color("d4b678"),
	"rifle": Color("82a9cc"),
	"shotgun": Color("c7865e"),
	"gatling": Color("cf9b5c"),
	"laser": Color("89b8d4"),
}

const PLATINUM := Color("e2dfd6")
const GOLD := Color("b48f4d")
const GOLD_BRIGHT := Color("e0bf7e")
const STEEL_COOL := Color("7d98b3")
const SLATE_SEAL := Color("363f4f")
const OBSIDIAN_SEAL_ALBEDO := Color("141922")


class WeaponSlot extends RefCounted:
	var weapon_id: String = ""
	var index: int = 0
	var local_pos: Vector3 = Vector3.ZERO
	var facing_yaw: float = 0.0
	var root: Node3D
	var display_pivot: Node3D
	var model_holder: Node3D
	var held_sigil: Node3D
	var held_sigil_outer: MeshInstance3D
	var held_sigil_inner: MeshInstance3D
	var held_sigil_mats: Array[StandardMaterial3D] = []
	var seal_cage: Node3D
	var seal_trim_mats: Array[StandardMaterial3D] = []
	var cradle_ring_mat: StandardMaterial3D
	var accent_trim_mat: StandardMaterial3D
	var light: OmniLight3D
	var name_label: Label3D
	var status_label: Label3D
	var state: SlotState = SlotState.LOCKED_UNAFFORDABLE
	var shown_aspect_id: String = ""
	var shown_aspect_rank: int = 1
	var shown_locked_skin: bool = false
	var focus_weight: float = 0.0
	var accent_color: Color = GOLD
	var affordable_action: bool = false


class PickupBurst extends RefCounted:
	var root: Node3D
	var slot_id: String = ""
	var elapsed: float = 0.0
	var ring: MeshInstance3D
	var ring_mat: StandardMaterial3D
	var shards: Array[MeshInstance3D] = []
	var shard_mats: Array[StandardMaterial3D] = []
	var shard_angles: Array[float] = []
	var shard_heights: Array[float] = []


var _slots: Array[WeaponSlot] = []
var _slots_by_id: Dictionary = {}
var _stone_mat: Material
var _wall_mat: Material
var _obsidian_mat: ShaderMaterial
var _obsidian_mirror_mat: StandardMaterial3D
var _dark_gold_mat: StandardMaterial3D
var _seal_bar_mat: StandardMaterial3D
var _locked_weapon_mat: StandardMaterial3D
var _bursts: Array[PickupBurst] = []


func build(wall_mat: Material, stone_mat: Material) -> void:
	_clear_all()
	_wall_mat = wall_mat if wall_mat != null else KeepsakeVisuals.make_stone_material(Color("dcd8cf"), 0.86)
	_stone_mat = stone_mat if stone_mat != null else KeepsakeVisuals.make_stone_material(Color("8c877f"), 0.88)
	_obsidian_mat = KeepsakeVisuals.make_obsidian_material(
		Color("121620"),
		Color("7c95b0"),
		Color("634e2c")
	)
	_obsidian_mirror_mat = _make_mat(Color("0e121a"), 0.36, 0.16)
	_dark_gold_mat = _make_mat(Color("8d703f"), 0.84, 0.28)
	_seal_bar_mat = _make_mat(Color("191f2a"), 0.52, 0.34)
	_locked_weapon_mat = _make_mat(OBSIDIAN_SEAL_ALBEDO, 0.28, 0.46, Color("3c4b61"), 0.12)

	_build_gallery_dais_and_crest()

	var ids := WeaponCatalog.IDS
	var half_span := float(ids.size() - 1) * 0.5
	for i in ids.size():
		var weapon_id := ids[i]
		var deg := (half_span - float(i)) * ARC_STEP_DEG
		var rad := deg_to_rad(deg)
		var pos := Vector3(
			ARC_CENTER_LOCAL.x - cos(rad) * ARC_RADIUS,
			0.0,
			ARC_CENTER_LOCAL.z + sin(rad) * ARC_RADIUS
		)
		# Local +X faces inward toward ARC_CENTER_LOCAL.
		var inward := Vector2(ARC_CENTER_LOCAL.x - pos.x, ARC_CENTER_LOCAL.z - pos.z)
		var yaw := atan2(-inward.y, inward.x)
		var slot := _build_slot(weapon_id, i, pos, yaw)
		_slots.append(slot)
		_slots_by_id[weapon_id] = slot


func _exit_tree() -> void:
	clear_vfx()


func slot_ids() -> Array[String]:
	var result: Array[String] = []
	for slot in _slots:
		result.append(slot.weapon_id)
	return result


func slot_count() -> int:
	return _slots.size()


func slot_node(weapon_id: String) -> Node3D:
	var slot := _slots_by_id.get(weapon_id, null) as WeaponSlot
	return null if slot == null else slot.root


func slot_display(weapon_id: String) -> Node3D:
	var slot := _slots_by_id.get(weapon_id, null) as WeaponSlot
	return null if slot == null else slot.model_holder


func slot_light(weapon_id: String) -> OmniLight3D:
	var slot := _slots_by_id.get(weapon_id, null) as WeaponSlot
	return null if slot == null else slot.light


func slot_state(weapon_id: String) -> SlotState:
	var slot := _slots_by_id.get(weapon_id, null) as WeaponSlot
	return SlotState.LOCKED_UNAFFORDABLE if slot == null else slot.state


func slot_world_position(weapon_id: String) -> Vector3:
	var slot := _slots_by_id.get(weapon_id, null) as WeaponSlot
	return global_position if slot == null or not is_instance_valid(slot.root) else slot.root.global_position


func is_slot_showing_weapon(weapon_id: String) -> bool:
	var slot := _slots_by_id.get(weapon_id, null) as WeaponSlot
	return slot != null and is_instance_valid(slot.model_holder) and slot.model_holder.get_child_count() > 0


func is_slot_showing_held_sigil(weapon_id: String) -> bool:
	var slot := _slots_by_id.get(weapon_id, null) as WeaponSlot
	return slot != null and is_instance_valid(slot.held_sigil) and slot.held_sigil.visible


func is_slot_sealed(weapon_id: String) -> bool:
	var slot := _slots_by_id.get(weapon_id, null) as WeaponSlot
	return slot != null and is_instance_valid(slot.seal_cage) and slot.seal_cage.visible


func active_vfx_count() -> int:
	return _bursts.size()


func refresh(meta: MetaProgressionStore, picked_up: bool) -> void:
	if meta == null:
		return
	var equipped := meta.equipped_weapon
	if not WeaponCatalog.is_valid(equipped):
		equipped = WeaponCatalog.DEFAULT_WEAPON_ID

	for slot in _slots:
		var wid := slot.weapon_id
		var spec := WeaponCatalog.get_spec(wid)
		var unlocked := meta.is_weapon_unlocked(wid)
		var can_unlock := not unlocked and meta.unlock_weapon_blocker(wid).is_empty()
		var is_held := picked_up and equipped == wid

		if is_held:
			slot.state = SlotState.EQUIPPED_HELD
		elif unlocked:
			slot.state = SlotState.AVAILABLE_ON_DISPLAY
		elif can_unlock:
			slot.state = SlotState.LOCKED_AFFORDABLE
		else:
			slot.state = SlotState.LOCKED_UNAFFORDABLE

		slot.affordable_action = _has_affordable_slot_action(meta, wid, unlocked)
		_sync_slot_model_and_overlays(slot, meta, spec)
		_sync_slot_inscriptions(slot, meta, spec)


func pick_target_slot(player_pos: Vector3, view_forward: Vector3, max_range := 2.95) -> String:
	var flat_fwd := Vector2(view_forward.x, view_forward.z)
	if flat_fwd.length_squared() < 0.0001:
		return ""
	flat_fwd = flat_fwd.normalized()

	var best_id := ""
	var best_score := -INF
	var max_range_sq := max_range * max_range

	for slot in _slots:
		if not is_instance_valid(slot.root):
			continue
		var delta := slot.root.global_position - player_pos
		var flat_delta := Vector2(delta.x, delta.z)
		var dist_sq := flat_delta.length_squared()
		if dist_sq > max_range_sq or dist_sq < 0.0001:
			continue
		var dist := sqrt(dist_sq)
		var dot := flat_fwd.dot(flat_delta / dist)
		var min_dot := 0.44 if dist < 1.45 else 0.56
		if dot < min_dot:
			continue
		var score := dot - dist * 0.14
		if score > best_score:
			best_score = score
			best_id = slot.weapon_id
	return best_id


func prompt_lines_for(weapon_id: String, meta: MetaProgressionStore, picked_up: bool) -> Dictionary:
	var slot := _slots_by_id.get(weapon_id, null) as WeaponSlot
	var spec := WeaponCatalog.get_spec(weapon_id)
	if slot == null or spec == null or meta == null:
		return {"primary": "", "secondary": ""}

	var key_interact := KeyHint.of("interact")
	var key_inspect := KeyHint.of("reconcile")
	var lv := meta.get_weapon_level(weapon_id)
	var eq_aspect := meta.get_equipped_aspect(weapon_id)
	var aspect_spec := WeaponAspectCatalog.get_spec(eq_aspect)
	var aspect_tag := ""
	if aspect_spec != null and not aspect_spec.is_original():
		aspect_tag = " · %s" % aspect_spec.display_name

	match slot.state:
		SlotState.EQUIPPED_HELD:
			var aspect_name := aspect_spec.display_name if aspect_spec != null else "原始形态"
			return {
				"primary": "[ %s ] %s Lv.%d（已携行）· 形态与强化" % [key_interact, spec.display_name, lv],
				"secondary": "当前形态：%s · 按 [ %s ] 调整武器形态或强化等级" % [aspect_name, key_interact],
			}
		SlotState.AVAILABLE_ON_DISPLAY:
			var verb := "装备" if picked_up else "拿取"
			var can_direct := meta.equip_weapon_blocker(weapon_id).is_empty() \
				or (not picked_up and meta.equipped_weapon == weapon_id)
			var primary := "[ %s ] %s %s Lv.%d%s  ·  [ %s ] 形态与强化" % [
				key_interact, verb, spec.display_name, lv, aspect_tag, key_inspect
			]
			if not can_direct:
				primary = "[ %s ] %s Lv.%d（只读存档 · 查看详情）" % [key_interact, spec.display_name, lv]
			return {
				"primary": primary,
				"secondary": spec.summary,
			}
		SlotState.LOCKED_AFFORDABLE:
			return {
				"primary": "[ %s ] 解封并装备 %s（%d 意志）  ·  [ %s ] 详情" % [
					key_interact, spec.display_name, spec.unlock_will_cost, key_inspect
				],
				"secondary": spec.summary,
			}
		_:
			var lock_detail := "封存 · 只读存档" if meta._read_only else "封存 · 需 %d 意志，当前 %d" % [
				spec.unlock_will_cost, meta.will_shards
			]
			return {
				"primary": "[ %s ] %s（%s）· 查看详情" % [key_interact, spec.display_name, lock_detail],
				"secondary": spec.summary,
			}


func play_pickup_vfx(weapon_id: String, accent_override := Color(-1, -1, -1)) -> void:
	var slot := _slots_by_id.get(weapon_id, null) as WeaponSlot
	if slot == null or not is_instance_valid(slot.root):
		return
	var accent := accent_override if accent_override.r >= 0.0 else slot.accent_color
	var fx := Node3D.new()
	fx.name = "ArmoryPickupVFX"
	fx.position = Vector3(0.0, DISPLAY_BASE_Y, 0.0)
	slot.root.add_child(fx)

	var ring_mat := StandardMaterial3D.new()
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.albedo_color = Color(accent.r, accent.g, accent.b, 0.88)
	ring_mat.metallic = 0.25
	ring_mat.roughness = 0.36
	ring_mat.emission_enabled = true
	ring_mat.emission = accent.lerp(PLATINUM, 0.35)
	ring_mat.emission_energy_multiplier = 0.95
	ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var ring := _build_ring_mesh(0.46, 0.39, 0.022, 8, ring_mat)
	fx.add_child(ring)

	var burst := PickupBurst.new()
	burst.root = fx
	burst.slot_id = weapon_id
	burst.ring = ring
	burst.ring_mat = ring_mat

	for i in PICKUP_SHARD_COUNT:
		var angle := TAU * float(i) / float(PICKUP_SHARD_COUNT)
		var h_off := 0.065 if (i % 2 == 0) else -0.065
		var shard_mat := StandardMaterial3D.new()
		shard_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		shard_mat.albedo_color = Color(0.13, 0.16, 0.22, 0.96)
		shard_mat.metallic = 0.38
		shard_mat.roughness = 0.28
		shard_mat.emission_enabled = true
		shard_mat.emission = accent.lerp(PLATINUM, 0.30)
		shard_mat.emission_energy_multiplier = 0.72

		var shard := _build_shard_mesh(0.030, 0.092, shard_mat)
		shard.position = Vector3(cos(angle) * 0.44, h_off, sin(angle) * 0.44)
		shard.rotation = Vector3(0.35, -angle, 0.25)
		fx.add_child(shard)
		burst.shards.append(shard)
		burst.shard_mats.append(shard_mat)
		burst.shard_angles.append(angle)
		burst.shard_heights.append(h_off)

	_bursts.append(burst)


func clear_vfx() -> void:
	for burst in _bursts:
		if is_instance_valid(burst.root):
			if burst.root.get_parent() != null:
				burst.root.get_parent().remove_child(burst.root)
			burst.root.queue_free()
	_bursts.clear()


func step(
	delta: float,
	elapsed: float,
	gate_notice_left: float,
	focused_weapon_id: String
) -> void:
	_step_bursts(delta)
	var pulse := 0.5 + 0.5 * sin(elapsed * 2.2)
	var beacon := 0.5 + 0.5 * sin(elapsed * 7.0)

	for slot in _slots:
		var is_focused := slot.weapon_id == focused_weapon_id
		slot.focus_weight = move_toward(slot.focus_weight, 1.0 if is_focused else 0.0, delta * 7.0)
		var fw := slot.focus_weight
		var phase := float(slot.index) * 0.92

		if is_instance_valid(slot.display_pivot):
			var hover_amp := 0.042 if slot.state == SlotState.AVAILABLE_ON_DISPLAY else 0.022
			var lift := 0.055 * fw if slot.state != SlotState.EQUIPPED_HELD else 0.0
			slot.display_pivot.position.y = DISPLAY_BASE_Y + lift + hover_amp * sin(elapsed * 1.65 + phase)
			var spin_speed := 0.36 if slot.state == SlotState.AVAILABLE_ON_DISPLAY else 0.14
			if is_focused:
				spin_speed += 0.28
			slot.display_pivot.rotation.y += delta * spin_speed

		if is_instance_valid(slot.held_sigil) and slot.held_sigil.visible:
			slot.held_sigil.position.y = 1.38 + 0.03 * sin(elapsed * 2.1 + phase)
			if is_instance_valid(slot.held_sigil_outer):
				slot.held_sigil_outer.rotation.y = elapsed * 0.55 + phase
			if is_instance_valid(slot.held_sigil_inner):
				slot.held_sigil_inner.rotation.y = -elapsed * 0.85 - phase
			for mat in slot.held_sigil_mats:
				mat.emission_energy_multiplier = lerpf(0.55, 1.05, pulse) + 0.45 * fw

		if is_instance_valid(slot.seal_cage) and slot.seal_cage.visible:
			slot.seal_cage.rotation.y = sin(elapsed * 0.55 + phase) * 0.12
			for smat in slot.seal_trim_mats:
				if slot.state == SlotState.LOCKED_AFFORDABLE:
					smat.albedo_color = GOLD_BRIGHT
					smat.emission = GOLD
					smat.emission_energy_multiplier = lerpf(0.65, 1.35, pulse) + 0.45 * fw
				else:
					smat.albedo_color = SLATE_SEAL
					smat.emission = STEEL_COOL
					smat.emission_energy_multiplier = 0.12 + 0.28 * fw

		_update_slot_lighting(slot, pulse, beacon, gate_notice_left, fw)


func _update_slot_lighting(
	slot: WeaponSlot,
	pulse: float,
	beacon: float,
	gate_notice_left: float,
	focus_weight: float
) -> void:
	var burst_boost := 0.0
	for burst in _bursts:
		if burst.slot_id == slot.weapon_id:
			var u := clampf(burst.elapsed / PICKUP_VFX_DURATION, 0.0, 1.0)
			burst_boost = maxf(burst_boost, 1.15 * sin(u * PI))

	var target_color := PLATINUM
	var base_energy := 0.26
	var ring_energy := 0.35

	match slot.state:
		SlotState.AVAILABLE_ON_DISPLAY:
			if gate_notice_left > 0.0:
				target_color = GOLD_BRIGHT.lerp(PLATINUM, beacon * 0.45)
				base_energy = lerpf(0.95, 1.85, beacon)
				ring_energy = lerpf(0.95, 1.65, beacon)
			elif slot.affordable_action:
				target_color = GOLD_BRIGHT
				base_energy = lerpf(0.52, 0.98, pulse)
				ring_energy = lerpf(0.65, 1.15, pulse)
			else:
				target_color = slot.accent_color.lerp(PLATINUM, 0.42)
				base_energy = lerpf(0.42, 0.58, pulse)
				ring_energy = lerpf(0.45, 0.65, pulse)
		SlotState.EQUIPPED_HELD:
			target_color = GOLD_BRIGHT if slot.affordable_action else STEEL_COOL.lerp(PLATINUM, 0.35)
			base_energy = lerpf(0.26, 0.46, pulse) if slot.affordable_action else 0.22
			ring_energy = lerpf(0.38, 0.68, pulse)
		SlotState.LOCKED_AFFORDABLE:
			target_color = GOLD
			base_energy = lerpf(0.50, 0.95, pulse)
			ring_energy = lerpf(0.62, 1.15, pulse)
		_:
			target_color = STEEL_COOL
			base_energy = 0.14
			ring_energy = 0.15

	if is_instance_valid(slot.light):
		slot.light.light_color = target_color
		slot.light.light_energy = base_energy + 0.55 * focus_weight + burst_boost
	if slot.cradle_ring_mat != null:
		slot.cradle_ring_mat.albedo_color = target_color.lerp(Color("222834"), 0.35)
		slot.cradle_ring_mat.emission = target_color
		slot.cradle_ring_mat.emission_energy_multiplier = ring_energy + 0.65 * focus_weight + burst_boost * 0.7
	if slot.accent_trim_mat != null:
		slot.accent_trim_mat.emission_enabled = focus_weight > 0.02 or slot.affordable_action or slot.state == SlotState.LOCKED_AFFORDABLE
		slot.accent_trim_mat.emission = GOLD_BRIGHT if (slot.affordable_action or slot.state == SlotState.LOCKED_AFFORDABLE) else target_color
		slot.accent_trim_mat.emission_energy_multiplier = (0.28 * pulse if slot.affordable_action else 0.0) + 0.45 * focus_weight


func _step_bursts(delta: float) -> void:
	for idx in range(_bursts.size() - 1, -1, -1):
		var burst := _bursts[idx]
		burst.elapsed += delta
		var u := clampf(burst.elapsed / PICKUP_VFX_DURATION, 0.0, 1.0)
		var ease_u := 1.0 - pow(1.0 - u, 3.0)
		var fade := clampf(1.0 - u, 0.0, 1.0)
		if is_instance_valid(burst.ring):
			var s := lerpf(1.0, 0.14, ease_u)
			burst.ring.scale = Vector3(s, 1.0, s)
			burst.ring.rotation.y = ease_u * 1.1
		if burst.ring_mat != null:
			burst.ring_mat.albedo_color.a = 0.88 * fade
			burst.ring_mat.emission_energy_multiplier = 0.95 * fade
		for i in burst.shards.size():
			var shard := burst.shards[i]
			if not is_instance_valid(shard):
				continue
			var angle := burst.shard_angles[i] + ease_u * 0.95
			var radius := lerpf(0.44, 0.04, ease_u)
			var h := lerpf(burst.shard_heights[i], 0.0, ease_u)
			shard.position = Vector3(cos(angle) * radius, h, sin(angle) * radius)
			shard.scale = Vector3.ONE * lerpf(1.0, 0.22, ease_u)
			var smat := burst.shard_mats[i]
			if smat != null:
				smat.albedo_color.a = 0.96 * fade
				smat.emission_energy_multiplier = 0.72 * fade
		if burst.elapsed >= PICKUP_VFX_DURATION:
			if is_instance_valid(burst.root):
				if burst.root.get_parent() != null:
					burst.root.get_parent().remove_child(burst.root)
				burst.root.queue_free()
			_bursts.remove_at(idx)


func _build_gallery_dais_and_crest() -> void:
	# Curved decorative obsidian-and-gold floor runner beneath the 5 pedestals (visual only, flush to floor).
	var runner := Node3D.new()
	runner.name = "GalleryFloorRunner"
	add_child(runner)

	var segments := 16
	var start_deg := 34.0
	var end_deg := -34.0
	for s in segments:
		var t0 := float(s) / float(segments)
		var t1 := float(s + 1) / float(segments)
		var a0 := deg_to_rad(lerpf(start_deg, end_deg, t0))
		var a1 := deg_to_rad(lerpf(start_deg, end_deg, t1))
		var amid := (a0 + a1) * 0.5
		var p0 := Vector3(ARC_CENTER_LOCAL.x - cos(a0) * ARC_RADIUS, 0.0, ARC_CENTER_LOCAL.z + sin(a0) * ARC_RADIUS)
		var p1 := Vector3(ARC_CENTER_LOCAL.x - cos(a1) * ARC_RADIUS, 0.0, ARC_CENTER_LOCAL.z + sin(a1) * ARC_RADIUS)
		var seg_len := p0.distance_to(p1) + 0.06
		var mid := (p0 + p1) * 0.5
		var inward := Vector2(ARC_CENTER_LOCAL.x - mid.x, ARC_CENTER_LOCAL.z - mid.z)
		var yaw := atan2(-inward.y, inward.x)

		var stone_band := _add_box(runner, "RunnerStone_%d" % s, Vector3(1.18, 0.016, seg_len),
			Vector3(mid.x, 0.008, mid.z), _obsidian_mirror_mat)
		stone_band.rotation.y = yaw

		var inner_r := ARC_RADIUS - 0.62
		var gold_pos := Vector3(
			ARC_CENTER_LOCAL.x - cos(amid) * inner_r,
			0.014,
			ARC_CENTER_LOCAL.z + sin(amid) * inner_r
		)
		var gold_inlay := _add_box(runner, "RunnerGold_%d" % s, Vector3(0.036, 0.010, seg_len * 0.95),
			gold_pos, _dark_gold_mat)
		gold_inlay.rotation.y = yaw

	# Low ceremonial obsidian crest stele behind the center pedestal (clear of west colonnade pillars).
	var crest := Node3D.new()
	crest.name = "GalleryCrest"
	crest.position = Vector3(-1.58, 0.0, 0.0)
	add_child(crest)

	# Jolt Frame-0 rule: set StaticBody3D position BEFORE add_child().
	var crest_body := StaticBody3D.new()
	crest_body.name = "Collider"
	crest_body.position = Vector3(0.0, 1.33, 0.0)
	crest_body.collision_layer = CollisionLayers.WORLD
	crest_body.collision_mask = 0
	var crest_col := CollisionShape3D.new()
	var crest_box := BoxShape3D.new()
	crest_box.size = Vector3(0.32, 2.66, 1.70)
	crest_col.shape = crest_box
	crest_body.add_child(crest_col)
	crest.add_child(crest_body)

	_add_box(crest, "CrestPlinth", Vector3(0.32, 0.24, 1.70), Vector3(0.0, 0.12, 0.0), _stone_mat)
	_add_box(crest, "CrestSlab", Vector3(0.18, 2.46, 1.38), Vector3(0.0, 1.42, 0.0), _wall_mat)
	_add_box(crest, "CrestObsidian", Vector3(0.08, 2.18, 1.12), Vector3(0.08, 1.42, 0.0), _obsidian_mat)
	_add_box(crest, "CrestTopTrim", Vector3(0.24, 0.05, 1.48), Vector3(0.0, 2.66, 0.0), _dark_gold_mat)
	_add_box(crest, "CrestGoldLine", Vector3(0.03, 0.024, 0.96), Vector3(0.125, 2.26, 0.0), _dark_gold_mat)

	var title_lbl := Label3D.new()
	title_lbl.name = "GalleryTitle"
	title_lbl.text = "ARSENAL · 武器陈列廊"
	title_lbl.font = EditorialStyle.font_sans(700)
	title_lbl.font_size = 38
	title_lbl.pixel_size = 0.0020
	title_lbl.outline_size = 0
	title_lbl.modulate = Color("ece4d2")
	title_lbl.position = Vector3(0.135, 2.39, 0.0)
	title_lbl.rotation.y = PI * 0.5
	crest.add_child(title_lbl)


func _build_slot(weapon_id: String, index: int, local_pos: Vector3, yaw: float) -> WeaponSlot:
	var slot := WeaponSlot.new()
	slot.weapon_id = weapon_id
	slot.index = index
	slot.local_pos = local_pos
	slot.facing_yaw = yaw
	slot.accent_color = WEAPON_ACCENTS.get(weapon_id, GOLD)

	var root := Node3D.new()
	root.name = "WeaponSlot_%s" % weapon_id
	root.position = local_pos
	root.rotation.y = yaw
	add_child(root)
	slot.root = root

	# Jolt Frame-0 rule: set StaticBody3D position BEFORE add_child().
	var body := StaticBody3D.new()
	body.name = "Collider"
	body.position = Vector3(0.0, PLINTH_COLLIDER_SIZE.y * 0.5, 0.0)
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = PLINTH_COLLIDER_SIZE
	col.shape = box
	body.add_child(col)
	root.add_child(body)

	slot.accent_trim_mat = _make_mat(Color("997a46"), 0.85, 0.26)
	slot.cradle_ring_mat = _make_mat(Color("303a4a"), 0.42, 0.24, PLATINUM, 0.35)

	# 1) Sculpted 4-tier octagonal temple-stone + obsidian pedestal
	_add_prism(root, "BasePlinth", 0.43, 0.47, 0.16, 8, Vector3(0.0, 0.08, 0.0), _stone_mat)
	_add_prism(root, "ObsidianWaist", 0.37, 0.40, 0.10, 8, Vector3(0.0, 0.21, 0.0), _obsidian_mirror_mat)
	_add_prism(root, "GoldCollar", 0.385, 0.385, 0.028, 8, Vector3(0.0, 0.27, 0.0), slot.accent_trim_mat)
	_add_prism(root, "MonolithCore", 0.28, 0.36, 0.62, 8, Vector3(0.0, 0.59, 0.0), _obsidian_mat)

	# 4 chamfered temple-stone corner ribs hugging the obsidian core
	for r_idx in 4:
		var ang := PI * 0.25 + float(r_idx) * PI * 0.5
		var rib := _add_box(root, "CornerRib_%d" % r_idx, Vector3(0.08, 0.60, 0.12),
			Vector3(cos(ang) * 0.31, 0.58, sin(ang) * 0.31), _wall_mat)
		rib.rotation.y = -ang + PI * 0.5
		var cap := _add_box(root, "RibCap_%d" % r_idx, Vector3(0.09, 0.024, 0.13),
			Vector3(cos(ang) * 0.31, 0.89, sin(ang) * 0.31), _dark_gold_mat)
		cap.rotation.y = -ang + PI * 0.5

	# Top mirror-obsidian cradle deck + luminous faceted emitter ring
	_add_prism(root, "CradleDeck", 0.36, 0.33, 0.07, 8, Vector3(0.0, 0.935, 0.0), _obsidian_mirror_mat)
	var emitter_ring := _build_ring_mesh(0.28, 0.22, 0.016, 8, slot.cradle_ring_mat)
	emitter_ring.name = "CradleEmitterRing"
	emitter_ring.position = Vector3(0.0, 0.985, 0.0)
	root.add_child(emitter_ring)

	# Front beveled obsidian inscription plaque facing +X (toward player)
	var plaque := Node3D.new()
	plaque.name = "Plaque"
	plaque.position = Vector3(0.355, 0.61, 0.0)
	plaque.rotation.z = deg_to_rad(-11.0)
	root.add_child(plaque)
	_add_box(plaque, "PlaqueBacking", Vector3(0.04, 0.24, 0.52), Vector3.ZERO, _obsidian_mirror_mat)
	_add_box(plaque, "PlaqueTopGold", Vector3(0.05, 0.018, 0.53), Vector3(0.004, 0.125, 0.0), slot.accent_trim_mat)
	_add_box(plaque, "PlaqueBotGold", Vector3(0.05, 0.014, 0.53), Vector3(0.004, -0.122, 0.0), _dark_gold_mat)

	var name_lbl := Label3D.new()
	name_lbl.name = "WeaponNameLabel"
	name_lbl.font = EditorialStyle.font_sans(700)
	name_lbl.font_size = 38
	name_lbl.pixel_size = 0.0018
	name_lbl.outline_size = 0
	name_lbl.modulate = PLATINUM
	name_lbl.position = Vector3(0.026, 0.036, 0.0)
	name_lbl.rotation.y = PI * 0.5
	plaque.add_child(name_lbl)
	slot.name_label = name_lbl

	var status_lbl := Label3D.new()
	status_lbl.name = "WeaponStatusLabel"
	status_lbl.font = EditorialStyle.font_sans(500)
	status_lbl.font_size = 28
	status_lbl.pixel_size = 0.00155
	status_lbl.outline_size = 0
	status_lbl.modulate = GOLD_BRIGHT
	status_lbl.position = Vector3(0.026, -0.052, 0.0)
	status_lbl.rotation.y = PI * 0.5
	plaque.add_child(status_lbl)
	slot.status_label = status_lbl

	# 2) Floating turntable pivot + normalized 3D weapon model holder
	var pivot := Node3D.new()
	pivot.name = "DisplayPivot"
	pivot.position = Vector3(0.0, DISPLAY_BASE_Y, 0.0)
	pivot.rotation.y = PI * 0.35 + float(index) * 0.35
	root.add_child(pivot)
	slot.display_pivot = pivot

	var holder := Node3D.new()
	holder.name = "WeaponDisplay"
	pivot.add_child(holder)
	slot.model_holder = holder

	# 3) Translucent crystal resonance sigil for EQUIPPED_HELD empty state
	slot.held_sigil = _build_held_sigil(slot)
	slot.held_sigil.visible = false
	root.add_child(slot.held_sigil)

	# 4) Dark-obsidian crystal stasis seal cage for LOCKED_* states
	slot.seal_cage = _build_seal_cage(slot)
	slot.seal_cage.visible = false
	root.add_child(slot.seal_cage)

	# 5) Per-slot pool light
	var light := OmniLight3D.new()
	light.name = "SlotLight"
	light.position = Vector3(0.18, 1.76, 0.0)
	light.omni_range = 2.6
	light.light_energy = 0.35
	root.add_child(light)
	slot.light = light

	return slot


func _build_held_sigil(slot: WeaponSlot) -> Node3D:
	var sigil := Node3D.new()
	sigil.name = "HeldCrystalSigil"
	sigil.position = Vector3(0.0, 1.38, 0.0)

	var accent := slot.accent_color.lerp(PLATINUM, 0.40)
	var prism_mat := KeepsakeVisuals.make_crystal_material(accent, 0.72, 0.34)
	var ring_mat := KeepsakeVisuals.make_crystal_material(PLATINUM, 0.62, 0.52)
	slot.held_sigil_mats.append(prism_mat)
	slot.held_sigil_mats.append(ring_mat)

	var core := MeshInstance3D.new()
	core.name = "ResonanceOctahedron"
	core.mesh = KeepsakeVisuals.build_octahedron_mesh(0.11, 0.32)
	core.material_override = prism_mat
	sigil.add_child(core)
	slot.held_sigil_inner = core

	var halo := _build_ring_mesh(0.24, 0.21, 0.012, 8, ring_mat)
	halo.name = "ResonanceHalo"
	halo.rotation_degrees = Vector3(24.0, 0.0, 16.0)
	sigil.add_child(halo)
	slot.held_sigil_outer = halo
	return sigil


func _build_seal_cage(slot: WeaponSlot) -> Node3D:
	var cage := Node3D.new()
	cage.name = "StasisSealCage"
	cage.position = Vector3(0.0, DISPLAY_BASE_Y, 0.0)

	var trim_mat := _make_mat(SLATE_SEAL, 0.78, 0.26, STEEL_COOL, 0.15)
	slot.seal_trim_mats.append(trim_mat)

	# Upper and lower octagonal dark-obsidian seal collars framing the sealed weapon
	for y_off: float in [-0.28, 0.28]:
		var collar := _build_ring_mesh(0.36, 0.325, 0.015, 8, trim_mat)
		collar.position = Vector3(0.0, y_off, 0.0)
		cage.add_child(collar)

	# 4 slender vertical crystal stanchions linking the collars
	for i in 4:
		var ang := PI * 0.25 + float(i) * PI * 0.5
		var bar := _add_box(cage, "SealBar_%d" % i, Vector3(0.022, 0.54, 0.022),
			Vector3(cos(ang) * 0.34, 0.0, sin(ang) * 0.34), _seal_bar_mat)
		bar.rotation.y = -ang

	# Front faceted obsidian lock diamond sigil facing +X
	var lock_diamond := MeshInstance3D.new()
	lock_diamond.name = "LockCrest"
	lock_diamond.mesh = KeepsakeVisuals.build_octahedron_mesh(0.068, 0.145)
	lock_diamond.material_override = trim_mat
	lock_diamond.position = Vector3(0.36, 0.0, 0.0)
	cage.add_child(lock_diamond)
	return cage


func _sync_slot_model_and_overlays(slot: WeaponSlot, meta: MetaProgressionStore, _spec: WeaponCatalog.WeaponSpec) -> void:
	if not is_instance_valid(slot.model_holder):
		return

	var is_held := slot.state == SlotState.EQUIPPED_HELD
	var is_locked := slot.state == SlotState.LOCKED_UNAFFORDABLE or slot.state == SlotState.LOCKED_AFFORDABLE

	if is_instance_valid(slot.held_sigil):
		slot.held_sigil.visible = is_held
	if is_instance_valid(slot.seal_cage):
		slot.seal_cage.visible = is_locked

	if is_held:
		_clear_holder(slot)
		return

	var eq_aspect := meta.get_equipped_aspect(slot.weapon_id)
	var eq_rank := meta.get_aspect_rank(eq_aspect)
	var needs_rebuild := slot.model_holder.get_child_count() == 0 or slot.shown_locked_skin != is_locked

	if needs_rebuild:
		_clear_holder(slot)
		var view_path := WeaponCatalog.view_scene_path(slot.weapon_id)
		if not view_path.is_empty() and ResourceLoader.exists(view_path):
			var scene := load(view_path) as PackedScene
			if scene != null:
				var model := scene.instantiate() as Node3D
				if model != null:
					slot.model_holder.add_child(model)
					_normalize_weapon_display(model, slot.weapon_id)
					if is_locked:
						_apply_locked_stasis_skin(model)
					else:
						WeaponAspectVisuals.apply_to_view(model, slot.weapon_id, eq_aspect, eq_rank)
					slot.shown_aspect_id = eq_aspect
					slot.shown_aspect_rank = eq_rank
					slot.shown_locked_skin = is_locked
	elif not is_locked and (slot.shown_aspect_id != eq_aspect or slot.shown_aspect_rank != eq_rank):
		var existing := slot.model_holder.get_child(0) as Node3D
		if existing != null:
			WeaponAspectVisuals.apply_to_view(existing, slot.weapon_id, eq_aspect, eq_rank)
		slot.shown_aspect_id = eq_aspect
		slot.shown_aspect_rank = eq_rank


func _sync_slot_inscriptions(slot: WeaponSlot, meta: MetaProgressionStore, spec: WeaponCatalog.WeaponSpec) -> void:
	if spec == null:
		return
	if is_instance_valid(slot.name_label):
		slot.name_label.text = spec.display_name
		slot.name_label.modulate = PLATINUM if slot.state != SlotState.LOCKED_UNAFFORDABLE else Color("9ea6b5")
	if is_instance_valid(slot.status_label):
		match slot.state:
			SlotState.EQUIPPED_HELD:
				slot.status_label.text = "Lv.%d · 已携行" % meta.get_weapon_level(slot.weapon_id)
				slot.status_label.modulate = GOLD_BRIGHT
			SlotState.AVAILABLE_ON_DISPLAY:
				var lv := meta.get_weapon_level(slot.weapon_id)
				slot.status_label.text = "Lv.%d · 可强化" % lv if slot.affordable_action else "Lv.%d · 待携行" % lv
				slot.status_label.modulate = GOLD_BRIGHT if slot.affordable_action else Color("c4ccd8")
			SlotState.LOCKED_AFFORDABLE:
				slot.status_label.text = "可解封 · %d 意志" % spec.unlock_will_cost
				slot.status_label.modulate = GOLD_BRIGHT
			_:
				slot.status_label.text = "封存 · %d 意志" % spec.unlock_will_cost
				slot.status_label.modulate = Color("7b8698")


func _clear_holder(slot: WeaponSlot) -> void:
	if not is_instance_valid(slot.model_holder):
		return
	for child in slot.model_holder.get_children():
		slot.model_holder.remove_child(child)
		child.queue_free()
	slot.shown_aspect_id = ""
	slot.shown_aspect_rank = 1
	slot.shown_locked_skin = false


func _normalize_weapon_display(model: Node3D, weapon_id: String) -> void:
	# Hide any muzzle flash helper meshes on display pedestals.
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi != null and ("Flash" in mi.name or "Dust" in mi.name):
			mi.visible = false

	var aabb := _compute_model_aabb(model)
	var max_axis := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
	var target_span := float(TARGET_SHOWCASE_SPANS.get(weapon_id, 0.78))
	var scale_factor := 1.45
	if max_axis > 0.001:
		scale_factor = clampf(target_span / max_axis, 0.72, 2.85)

	# Wrap offset inside model's own transform so WeaponAspectVisuals can operate on `model` directly.
	var center := aabb.get_center() if max_axis > 0.001 else Vector3.ZERO
	model.scale = Vector3.ONE * scale_factor
	model.rotation_degrees = Vector3(11.0, 90.0, 0.0)
	model.position = -(model.basis * center)


func _apply_locked_stasis_skin(model: Node3D) -> void:
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.visible:
			continue
		if "Flash" in mi.name or "Dust" in mi.name:
			continue
		var surf_count := mi.mesh.get_surface_count()
		for s in surf_count:
			mi.set_surface_override_material(s, _locked_weapon_mat)


func _has_affordable_slot_action(meta: MetaProgressionStore, weapon_id: String, unlocked: bool) -> bool:
	if not unlocked:
		return meta.unlock_weapon_blocker(weapon_id).is_empty()
	if meta.upgrade_weapon_blocker(weapon_id).is_empty():
		return true
	for spec in WeaponAspectCatalog.aspects_for_weapon(weapon_id):
		if meta.is_aspect_unlocked(spec.id):
			if meta.upgrade_aspect_blocker(spec.id).is_empty():
				return true
		elif meta.unlock_aspect_blocker(spec.id).is_empty():
			return true
	return false


func _compute_model_aabb(root: Node3D) -> AABB:
	var combined := AABB()
	var has_any := false
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.visible:
			continue
		if "Flash" in mi.name or "Dust" in mi.name:
			continue
		var aabb := mi.mesh.get_aabb()
		var xf := mi.transform
		var cur: Node = mi.get_parent()
		while cur != null and cur != root:
			if cur is Node3D:
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		var local_aabb := xf * aabb
		combined = local_aabb if not has_any else combined.merge(local_aabb)
		has_any = true
	return combined


func _clear_all() -> void:
	clear_vfx()
	_slots.clear()
	_slots_by_id.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()


static func _make_mat(
	albedo: Color,
	metallic: float,
	roughness: float,
	emission := Color.BLACK,
	emission_energy := 0.0
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = metallic
	mat.roughness = roughness
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


static func _add_box(
	parent: Node3D,
	node_name: String,
	size: Vector3,
	pos: Vector3,
	material: Material
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _add_prism(
	parent: Node3D,
	node_name: String,
	top_r: float,
	bot_r: float,
	height: float,
	sides: int,
	pos: Vector3,
	material: Material
) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var rise := Vector3.UP * height * 0.5
	for i in sides:
		var a0 := TAU * float(i) / float(sides) + PI / float(sides)
		var a1 := TAU * float(i + 1) / float(sides) + PI / float(sides)
		var f0 := Vector3(cos(a0), 0.0, sin(a0))
		var f1 := Vector3(cos(a1), 0.0, sin(a1))
		var a := f0 * bot_r - rise
		var b := f1 * bot_r - rise
		var c := f1 * top_r + rise
		var d := f0 * top_r + rise
		for v: Vector3 in [a, b, c, a, c, d, rise, d, c, -rise, b, a]:
			st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _build_ring_mesh(
	outer_r: float,
	inner_r: float,
	half_h: float,
	sides: int,
	material: Material
) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var up := Vector3.UP * half_h
	for i in sides:
		var a0 := TAU * float(i) / float(sides) + PI / float(sides)
		var a1 := TAU * float(i + 1) / float(sides) + PI / float(sides)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var o0t := d0 * outer_r + up
		var o1t := d1 * outer_r + up
		var o0b := d0 * outer_r - up
		var o1b := d1 * outer_r - up
		var i0t := d0 * inner_r + up
		var i1t := d1 * inner_r + up
		var i0b := d0 * inner_r - up
		var i1b := d1 * inner_r - up
		for v: Vector3 in [
			o0t, i0t, i1t, o0t, i1t, o1t,
			o0b, i1b, i0b, o0b, o1b, i1b,
			o0b, o1b, o1t, o0b, o1t, o0t,
			i0b, i1t, i1b, i0b, i0t, i1t,
		]:
			st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = material
	return mi


static func _build_shard_mesh(radius: float, half_h: float, material: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var top := Vector3(0.0, half_h, 0.0)
	var bot := Vector3(0.0, -half_h, 0.0)
	var ring: Array[Vector3] = []
	for i in 4:
		var ang := TAU * float(i) / 4.0
		ring.append(Vector3(cos(ang) * radius, 0.0, sin(ang) * radius))
	for i in 4:
		var a := ring[i]
		var b := ring[(i + 1) % 4]
		for v: Vector3 in [a, b, top, b, a, bot]:
			st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = material
	return mi
