class_name ShopPedestal
extends Node3D
## Interactive black-gold carved supply pedestal for the Crown Supply Shop (M2-2).
## Owns deterministic shelf generation (including concrete boon_realm per boon slot),
## Blender crystal 3D artifact display, Hades-style icon-only price badge, and feedback.

enum SlotCategory {
	POWER = 0,
	GROWTH = 1,
	SUSTAIN = 2,
}

enum ItemKind {
	BOON = 0,
	PRIDE_EDICT = 1,
	HAMMER = 2,
	RESONANCE = 3,
	VITALITY = 4,
	HEAL = 5,
	REROLL = 6,
}

const PROXIMITY_RADIUS := 5.2
const INTERACT_RANGE := 3.6
const HEAL_FRACTION := 0.40
const VITALITY_MAX_HP_ADD := 25.0

const MIND_DUST_ICON: Texture2D = preload("res://assets/ui/icons/mind_dust.png")

const CATEGORY_NAMES := {
	SlotCategory.POWER: "战力",
	SlotCategory.GROWTH: "成长",
	SlotCategory.SUSTAIN: "续航",
}

const PRICE_TABLE := {
	ItemKind.BOON: 150,
	ItemKind.PRIDE_EDICT: 150,
	ItemKind.HAMMER: 220,
	ItemKind.RESONANCE: 100,
	ItemKind.VITALITY: 125,
	ItemKind.HEAL: 60,
	ItemKind.REROLL: 80,
}

const REALM_BOON_META := {
	0: {
		"title": "怠惰祝福",
		"summary": "",
		"accent": Color("efb853"),
		"model": "res://assets/models/orbs/orb_sloth.glb",
	},
	1: {
		"title": "恐惧祝福",
		"summary": "",
		"accent": Color("b79aff"),
		"model": "res://assets/models/orbs/orb_fear.glb",
	},
	2: {
		"title": "愤怒祝福",
		"summary": "",
		"accent": Color("f26464"),
		"model": "res://assets/models/orbs/orb_wrath.glb",
	},
	3: {
		"title": "悲伤祝福",
		"summary": "",
		"accent": Color("69bfff"),
		"model": "res://assets/models/orbs/orb_sorrow.glb",
	},
}

const ITEM_META := {
	ItemKind.BOON: {
		"category": SlotCategory.POWER,
		"title": "怠惰祝福",
		"summary": "",
		"accent": Color("efb853"),
		"model": "res://assets/models/orbs/orb_sloth.glb",
	},
	ItemKind.PRIDE_EDICT: {
		"category": SlotCategory.POWER,
		"title": "傲慢祝福",
		"summary": "皇冠律令",
		"accent": Color("f5cc66"),
		"model": "res://assets/models/orbs/orb_pride.glb",
	},
	ItemKind.HAMMER: {
		"category": SlotCategory.POWER,
		"title": "重铸锤",
		"summary": "改造武器",
		"accent": Color("e2a64b"),
		"model": "res://assets/models/orbs/orb_hammer.glb",
	},
	ItemKind.RESONANCE: {
		"category": SlotCategory.GROWTH,
		"title": "强化果实",
		"summary": "祝福 +1 阶",
		"accent": Color("e85468"),
		"model": "res://assets/models/orbs/orb_resonance_fruit.glb",
	},
	ItemKind.VITALITY: {
		"category": SlotCategory.GROWTH,
		"title": "生命上限 +25",
		"summary": "",
		"accent": Color("f07b7b"),
		"model": "res://assets/models/orbs/orb_vitality.glb",
	},
	ItemKind.HEAL: {
		"category": SlotCategory.SUSTAIN,
		"title": "恢复 40% 生命",
		"summary": "",
		"accent": Color("5eead4"),
		"model": "res://assets/models/orbs/orb_heal.glb",
	},
	ItemKind.REROLL: {
		"category": SlotCategory.SUSTAIN,
		"title": "重抽骰子 +1",
		"summary": "",
		"accent": Color("a5b4fc"),
		"model": "res://assets/models/items/door_die.glb",
	},
}

const OBSIDIAN_COLOR := Color("12151c")
const OBSIDIAN_TOP_COLOR := Color("1a1f29")
const GOLD_COLOR := Color("d9aa4e")
const GOLD_EMISSION := Color("c9912e")
const TARNISHED_GOLD := Color("443f37")
const SOLD_TEXT_COLOR := Color("c4ccd9")
const RELIC_TARGET_EXTENT := 0.74
const DIE_TARGET_EXTENT := 0.56

var slot_index: int = 0
var category: int = SlotCategory.POWER
var item_kind: int = ItemKind.BOON
var boon_realm: int = -1
var price: int = 150
var title: String = ""
var summary: String = ""
var accent_color: Color = GOLD_COLOR
var sold_out := false

var body_rid: RID
var label_3d: Label3D
var price_badge: Node3D
var currency_icon: Sprite3D
var relic_pivot: Node3D
var light: OmniLight3D

var _gold_material: StandardMaterial3D
var _ring_material: StandardMaterial3D
var _halo_ring: MeshInstance3D
var _plinth_root: Node3D
var _relic_model_path: String = ""
var _elapsed := 0.0
var _deny_timer := 0.0
var _near_player := false
var _focused := false
var _last_affordable := true


static func price_for(kind: int, price_multiplier: float = 1.0) -> int:
	var base := float(PRICE_TABLE.get(kind, 150))
	return maxi(1, int(round(base * maxf(0.1, price_multiplier))))


static func pride_sin_value() -> int:
	var sin_dict: Dictionary = BoonData.Sin
	return int(sin_dict.get("PRIDE", -1))


static func available_pride_cards(manager: BoonManager = null) -> Array[BoonData]:
	var result: Array[BoonData] = []
	var pride_sin := pride_sin_value()
	if pride_sin < 0:
		return result
	var source: Array[BoonData] = BoonCatalog.eligible(manager, pride_sin) if manager != null else BoonCatalog.all()
	for card in source:
		if card != null and int(card.sin) == pride_sin:
			result.append(card)
	return result


static func has_pride_pool(_manager: BoonManager = null) -> bool:
	var pride_sin := pride_sin_value()
	if pride_sin < 0:
		return false
	for card in BoonCatalog.all():
		if card != null and int(card.sin) == pride_sin:
			return true
	return false


static func model_path_for(kind: int, realm_id: int = -1) -> String:
	if kind == ItemKind.BOON:
		var clamped := clampi(realm_id, 0, 3) if realm_id >= 0 else 0
		var rmeta: Dictionary = REALM_BOON_META.get(clamped, REALM_BOON_META[0])
		return str(rmeta.get("model", "res://assets/models/orbs/orb_sloth.glb"))
	var meta: Dictionary = ITEM_META.get(kind, ITEM_META[ItemKind.BOON])
	return str(meta.get("model", "res://assets/models/orbs/orb_sloth.glb"))


static func _has_boon_offer_for_realm(manager: BoonManager, realm_id: int) -> bool:
	if manager == null:
		return true
	var owned_sins := BoonOffers.owned_core_sins(manager)
	var slots_full := BoonOffers.all_core_slots_filled(manager)
	var pool_locked := BoonOffers.is_god_pool_locked(manager)
	if (slots_full or pool_locked) and not owned_sins.has(realm_id):
		return false
	for card in BoonCatalog.eligible(manager):
		if card == null:
			continue
		if card.sin >= 4 and card.rarity != BoonData.Rarity.DUAL:
			continue
		if slots_full and card.core and card.rarity != BoonData.Rarity.DUAL \
				and manager.slots[card.slot].data != null:
			continue
		if slots_full or pool_locked:
			if card.rarity == BoonData.Rarity.DUAL:
				var all_owned := not card.required_sins.is_empty()
				for req_sin in card.required_sins:
					if not owned_sins.has(req_sin):
						all_owned = false
						break
				if not all_owned:
					continue
			elif not owned_sins.has(card.sin):
				continue
		if card.sin == realm_id or (card.rarity == BoonData.Rarity.DUAL and card.required_sins.has(realm_id)):
			return true
	return false


static func pick_boon_realm(rng: RandomNumberGenerator, fallback_realm: int = 0,
		manager: BoonManager = null, previous_realm: int = -1) -> int:
	var candidates: Array[int] = []
	for r in 4:
		if _has_boon_offer_for_realm(manager, r):
			candidates.append(r)
	if candidates.is_empty():
		if manager != null:
			for s in BoonOffers.owned_core_sins(manager):
				if s >= 0 and s < 4:
					candidates.append(s)
		if candidates.is_empty():
			candidates = [0, 1, 2, 3]
	if previous_realm >= 0 and candidates.size() > 1:
		var alternatives: Array[int] = []
		for r in candidates:
			if r != previous_realm:
				alternatives.append(r)
		if not alternatives.is_empty():
			candidates = alternatives
	if rng == null:
		return candidates[clampi(fallback_realm, 0, candidates.size() - 1)]
	return candidates[rng.randi_range(0, candidates.size() - 1)]


static func make_offer(index: int, kind: int, price_multiplier: float = 1.0,
		realm_id: int = -1) -> Dictionary:
	var meta: Dictionary = ITEM_META.get(kind, ITEM_META[ItemKind.BOON])
	var resolved_realm := -1
	var resolved_title := str(meta.get("title", "怠惰祝福"))
	var resolved_summary := str(meta.get("summary", ""))
	var resolved_accent: Color = meta.get("accent", GOLD_COLOR)
	if kind == ItemKind.BOON:
		resolved_realm = clampi(realm_id, 0, 3) if realm_id >= 0 else 0
		var rmeta: Dictionary = REALM_BOON_META.get(resolved_realm, REALM_BOON_META[0])
		resolved_title = str(rmeta.get("title", resolved_title))
		resolved_summary = str(rmeta.get("summary", resolved_summary))
		resolved_accent = rmeta.get("accent", resolved_accent)
	return {
		"slot_index": index,
		"category": int(meta.get("category", SlotCategory.POWER)),
		"item_kind": kind,
		"boon_realm": resolved_realm,
		"price": price_for(kind, price_multiplier),
		"title": resolved_title,
		"summary": resolved_summary,
		"accent": resolved_accent,
	}


## Deterministic 3-slot shop shelf seeded from run/stage identity so entering
## and save-reloading the same shop room always yields identical merchandise.
static func build_shop_offers(run_seed: int, depth: int, realm: int, room_index: int,
		manager: BoonManager = null, options: Dictionary = {}) -> Array[Dictionary]:
	var price_mult := maxf(0.1, float(options.get("price_multiplier", 1.0)))
	var reroll_count := maxi(0, int(options.get("reroll_count", 0)))
	var realm_rng := RandomNumberGenerator.new()
	realm_rng.seed = run_seed + 91813 + realm * 197 + depth * 1543 + room_index * 31 + reroll_count * 65537

	if options.has("override_offers") and options["override_offers"] is Array:
		var custom: Array[Dictionary] = []
		var raw: Array = options["override_offers"]
		for i in mini(3, raw.size()):
			var entry: Variant = raw[i]
			if entry is int:
				var kind := int(entry)
				var chosen_realm := pick_boon_realm(realm_rng, realm, manager) if kind == ItemKind.BOON else -1
				custom.append(make_offer(i, kind, price_mult, chosen_realm))
			elif entry is Dictionary:
				var kind := int(entry.get("item_kind", ItemKind.BOON))
				var explicit_realm := int(entry.get("boon_realm", -1))
				if kind == ItemKind.BOON and explicit_realm < 0:
					explicit_realm = pick_boon_realm(realm_rng, realm, manager)
				var built := make_offer(i, kind, price_mult, explicit_realm)
				for key in entry:
					built[key] = entry[key]
				built["slot_index"] = i
				if kind == ItemKind.BOON:
					built["boon_realm"] = clampi(int(built.get("boon_realm", explicit_realm)), 0, 3)
				custom.append(built)
		if not custom.is_empty():
			return custom

	var slot1_pool: Array[int] = [ItemKind.BOON]
	var pride_ok: bool = bool(options["pride_pool_available"]) if options.has("pride_pool_available") else has_pride_pool(manager)
	if pride_ok:
		slot1_pool.append(ItemKind.PRIDE_EDICT)
	if bool(options.get("allow_hammer", false)):
		slot1_pool.append(ItemKind.HAMMER)
	var slot2_pool: Array[int] = [ItemKind.RESONANCE, ItemKind.VITALITY]
	var slot3_pool: Array[int] = [ItemKind.HEAL, ItemKind.REROLL]

	var slot1_kind := -1
	var slot2_kind := -1
	var slot3_kind := -1
	var slot_realms: Array[int] = [-1, -1, -1]
	for step in reroll_count + 1:
		var rng := RandomNumberGenerator.new()
		var seed_val := run_seed + 42719 + realm * 131 + depth * 1009 + room_index * 17
		if step > 0:
			seed_val += step * 65537
		rng.seed = seed_val
		slot1_kind = _pick_slot_kind(rng, slot1_pool, slot1_kind)
		slot2_kind = _pick_slot_kind(rng, slot2_pool, slot2_kind)
		slot3_kind = _pick_slot_kind(rng, slot3_pool, slot3_kind)
		var step_realm_rng := RandomNumberGenerator.new()
		step_realm_rng.seed = run_seed + 91813 + realm * 197 + depth * 1543 + room_index * 31 + step * 65537
		var step_kinds: Array[int] = [slot1_kind, slot2_kind, slot3_kind]
		for i in step_kinds.size():
			if step_kinds[i] == ItemKind.BOON:
				slot_realms[i] = pick_boon_realm(step_realm_rng, realm, manager, slot_realms[i])
			else:
				slot_realms[i] = -1

	var kinds: Array[int] = [slot1_kind, slot2_kind, slot3_kind]
	var result: Array[Dictionary] = []
	for i in kinds.size():
		result.append(make_offer(i, kinds[i], price_mult, slot_realms[i]))
	return result


static func _pick_slot_kind(rng: RandomNumberGenerator, pool: Array[int], previous_kind: int) -> int:
	if previous_kind >= 0 and pool.size() > 1:
		var alternatives: Array[int] = []
		for kind in pool:
			if kind != previous_kind:
				alternatives.append(kind)
		if not alternatives.is_empty():
			return alternatives[rng.randi_range(0, alternatives.size() - 1)]
	return pool[rng.randi_range(0, pool.size() - 1)]


func configure(offer: Dictionary) -> void:
	slot_index = int(offer.get("slot_index", 0))
	item_kind = int(offer.get("item_kind", ItemKind.BOON))
	boon_realm = clampi(int(offer.get("boon_realm", 0)), 0, 3) if item_kind == ItemKind.BOON else -1
	var fallback := make_offer(slot_index, item_kind, 1.0, boon_realm)
	category = int(offer.get("category", fallback["category"]))
	price = int(offer.get("price", fallback["price"]))
	title = str(offer.get("title", fallback["title"]))
	summary = str(offer.get("summary", fallback["summary"]))
	accent_color = offer.get("accent", fallback["accent"]) as Color
	if is_node_ready():
		_rebuild_visuals()


func relic_model_path() -> String:
	return _relic_model_path


func _ready() -> void:
	_rebuild_visuals()


func _rebuild_visuals() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()

	_plinth_root = Node3D.new()
	_plinth_root.name = "PlinthRoot"
	add_child(_plinth_root)

	var obsidian := StandardMaterial3D.new()
	obsidian.albedo_color = OBSIDIAN_COLOR
	obsidian.roughness = 0.46
	obsidian.metallic = 0.32

	var obsidian_top := StandardMaterial3D.new()
	obsidian_top.albedo_color = OBSIDIAN_TOP_COLOR
	obsidian_top.roughness = 0.34
	obsidian_top.metallic = 0.42

	_gold_material = StandardMaterial3D.new()
	_gold_material.albedo_color = GOLD_COLOR
	_gold_material.metallic = 0.88
	_gold_material.roughness = 0.22
	_gold_material.emission_enabled = true
	_gold_material.emission = GOLD_EMISSION
	_gold_material.emission_energy_multiplier = 0.42

	# Solid collider for physical presence; exposed RID lets LOS checks ignore self.
	var body := StaticBody3D.new()
	body.name = "PedestalBody"
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = 0.58
	cyl_shape.height = 1.24
	shape.shape = cyl_shape
	shape.position.y = 0.62
	body.add_child(shape)
	_plinth_root.add_child(body)
	body_rid = body.get_rid()

	# Tier 1: Wide octagonal black obsidian base slab
	_add_cylinder("BaseSlab", 0.72, 0.78, 0.16, 8, 0.08, obsidian)
	# Gold base fillet ring
	_add_cylinder("BaseGoldTrim", 0.65, 0.68, 0.05, 8, 0.185, _gold_material)
	# Tier 2: Tapered black obsidian shaft
	_add_cylinder("Shaft", 0.42, 0.54, 0.76, 8, 0.59, obsidian)
	# Mid-shaft carved gold collar
	_add_cylinder("MidGoldBand", 0.49, 0.51, 0.06, 8, 0.58, _gold_material)
	# Vertical gold filigree ribs along 4 cardinal faces
	for i in 4:
		var angle := float(i) * PI * 0.5 + PI * 0.25
		var rib := MeshInstance3D.new()
		rib.name = "GoldRib%d" % i
		var box := BoxMesh.new()
		box.size = Vector3(0.055, 0.72, 0.055)
		rib.mesh = box
		rib.position = Vector3(cos(angle) * 0.45, 0.59, sin(angle) * 0.45)
		rib.rotation.y = -angle
		rib.material_override = _gold_material
		_plinth_root.add_child(rib)
	# Tier 3: Crown capital + gold rim bevel
	_add_cylinder("Capital", 0.60, 0.46, 0.20, 8, 1.07, obsidian_top)
	_add_cylinder("CapitalGoldTrim", 0.63, 0.61, 0.055, 8, 1.195, _gold_material)
	_add_cylinder("CrownPlate", 0.48, 0.54, 0.05, 8, 1.245, obsidian_top)

	# Ground gold-accent halo ring
	_halo_ring = MeshInstance3D.new()
	_halo_ring.name = "FloorHalo"
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.88
	ring_mesh.outer_radius = 0.96
	ring_mesh.ring_segments = 24
	_halo_ring.mesh = ring_mesh
	_ring_material = StandardMaterial3D.new()
	_ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_material.albedo_color = Color(GOLD_COLOR, 0.85)
	_ring_material.emission_enabled = true
	_ring_material.emission = accent_color.lerp(GOLD_COLOR, 0.35)
	_ring_material.emission_energy_multiplier = 1.25
	_halo_ring.material_override = _ring_material
	_halo_ring.position.y = 0.025
	_halo_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plinth_root.add_child(_halo_ring)

	# Floating Blender crystal 3D artifact above the capital
	relic_pivot = Node3D.new()
	relic_pivot.name = "RelicDisplay"
	relic_pivot.position = Vector3(0.0, 1.80, 0.0)
	_plinth_root.add_child(relic_pivot)
	_build_relic_mesh(relic_pivot)

	light = OmniLight3D.new()
	light.name = "PedestalLight"
	light.position = Vector3(0.0, 1.92, 0.0)
	light.light_color = accent_color.lerp(GOLD_COLOR, 0.35)
	light.light_energy = 1.35
	light.omni_range = 4.8
	_plinth_root.add_child(light)

	# Hades-style minimal icon + numeric price badge (zero long copy, zero currency words)
	price_badge = Node3D.new()
	price_badge.name = "PriceBadge"
	price_badge.position = Vector3(0.0, 2.50, 0.0)
	_plinth_root.add_child(price_badge)

	currency_icon = Sprite3D.new()
	currency_icon.name = "CurrencyIcon"
	currency_icon.texture = MIND_DUST_ICON
	currency_icon.pixel_size = 0.00105
	currency_icon.no_depth_test = true
	currency_icon.transparent = true
	currency_icon.shaded = false
	currency_icon.render_priority = 4
	currency_icon.position = Vector3(-0.15, 0.0, 0.0)
	price_badge.add_child(currency_icon)

	label_3d = Label3D.new()
	label_3d.name = "ShopLabel"
	label_3d.position = Vector3(0.0, 0.0, 0.0)
	label_3d.pixel_size = 0.0038
	label_3d.no_depth_test = true
	label_3d.shaded = false
	label_3d.render_priority = 5
	label_3d.font_size = 44
	label_3d.outline_size = 11
	label_3d.outline_modulate = Color(0.03, 0.04, 0.06, 0.96)
	label_3d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label_3d.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	price_badge.add_child(label_3d)

	if sold_out:
		_apply_sold_out_visuals()
	else:
		_refresh_label_text()


func _add_cylinder(node_name: String, top_r: float, bottom_r: float, height: float,
		segments: int, y_pos: float, mat: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.name = node_name
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	mesh.radial_segments = segments
	inst.mesh = mesh
	inst.position.y = y_pos
	inst.material_override = mat
	_plinth_root.add_child(inst)
	return inst


func _build_relic_mesh(parent: Node3D) -> void:
	_relic_model_path = model_path_for(item_kind, boon_realm)
	var packed := load(_relic_model_path) as PackedScene
	if packed == null:
		return
	var instance := packed.instantiate() as Node3D
	if instance == null:
		return
	instance.name = "CrystalRelicModel"
	parent.add_child(instance)
	_prepare_relic_instance(instance)


func _prepare_relic_instance(root: Node3D) -> void:
	var bounds := _collect_mesh_bounds(root, Transform3D.IDENTITY)
	var max_dim := maxf(maxf(bounds.size.x, bounds.size.y), bounds.size.z)
	var target_extent := DIE_TARGET_EXTENT if item_kind == ItemKind.REROLL else RELIC_TARGET_EXTENT
	if max_dim > 0.001:
		var scale_factor := target_extent / max_dim
		root.scale = Vector3.ONE * scale_factor
		root.position = -bounds.get_center() * scale_factor
	_configure_relic_meshes(root)


static func _collect_mesh_bounds(node: Node, parent_xform: Transform3D) -> AABB:
	var xform := parent_xform
	if node is Node3D:
		xform = parent_xform * (node as Node3D).transform
	var merged := AABB()
	var has_any := false
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var local_aabb := mi.mesh.get_aabb()
			var transformed := _transform_aabb(local_aabb, xform)
			merged = transformed
			has_any = true
	for child in node.get_children():
		var child_aabb := _collect_mesh_bounds(child, xform)
		if child_aabb.size.length_squared() > 0.0:
			if has_any:
				merged = merged.merge(child_aabb)
			else:
				merged = child_aabb
				has_any = true
	return merged


static func _transform_aabb(aabb: AABB, xform: Transform3D) -> AABB:
	var corners := [
		Vector3(aabb.position.x, aabb.position.y, aabb.position.z),
		Vector3(aabb.end.x, aabb.position.y, aabb.position.z),
		Vector3(aabb.position.x, aabb.end.y, aabb.position.z),
		Vector3(aabb.position.x, aabb.position.y, aabb.end.z),
		Vector3(aabb.end.x, aabb.end.y, aabb.position.z),
		Vector3(aabb.end.x, aabb.position.y, aabb.end.z),
		Vector3(aabb.position.x, aabb.end.y, aabb.end.z),
		Vector3(aabb.end.x, aabb.end.y, aabb.end.z),
	]
	var first: Vector3 = xform * corners[0]
	var out := AABB(first, Vector3.ZERO)
	for i in range(1, corners.size()):
		out = out.expand(xform * corners[i])
	return out


func _configure_relic_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_configure_relic_meshes(child)


func _process(_delta: float) -> void:
	_orient_price_badge()


func _physics_process(delta: float) -> void:
	_elapsed += delta
	if is_instance_valid(relic_pivot) and not sold_out:
		relic_pivot.position.y = 1.80 + sin(_elapsed * 2.1 + float(slot_index) * 1.4) * 0.065
		relic_pivot.rotation.y += delta * 0.55
		var target_scale := Vector3.ONE * (1.08 if _focused else 1.0)
		relic_pivot.scale = relic_pivot.scale.lerp(target_scale, clampf(delta * 8.0, 0.0, 1.0))
	if _deny_timer > 0.0:
		_deny_timer = maxf(0.0, _deny_timer - delta)
		if is_instance_valid(_plinth_root):
			var shake := sin(_deny_timer * 48.0) * 0.06 * (_deny_timer / 0.35)
			_plinth_root.position.x = shake
		if _deny_timer <= 0.0:
			if is_instance_valid(_plinth_root):
				_plinth_root.position.x = 0.0
			_refresh_label_text()
	_orient_price_badge()


func _orient_price_badge() -> void:
	if not is_instance_valid(price_badge) or not is_inside_tree():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam != null:
		price_badge.global_basis = cam.global_basis


func update_proximity(player_pos: Vector3, player_dust: int, is_focused: bool) -> void:
	var dist := global_position.distance_to(player_pos)
	var near := dist <= PROXIMITY_RADIUS
	var affordable := player_dust >= price
	if near == _near_player and is_focused == _focused and affordable == _last_affordable:
		return
	_near_player = near
	_focused = is_focused
	_last_affordable = affordable
	if not sold_out:
		_refresh_label_text()


func mark_sold_out() -> void:
	if sold_out:
		return
	sold_out = true
	_apply_sold_out_visuals()


func play_purchase_pulse() -> void:
	if not is_inside_tree():
		return
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.82
	torus.outer_radius = 0.96
	ring.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(GOLD_COLOR, 0.92)
	mat.emission_enabled = true
	mat.emission = GOLD_COLOR
	mat.emission_energy_multiplier = 2.0
	ring.material_override = mat
	ring.position.y = 0.12
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(ring, "scale", Vector3(2.4, 1.0, 2.4), 0.45).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.45)
	tween.chain().tween_callback(ring.queue_free)


func play_denied_feedback() -> void:
	_deny_timer = 0.35
	if is_instance_valid(label_3d) and not sold_out:
		label_3d.modulate = Color("f87171")
	if is_instance_valid(currency_icon) and not sold_out:
		currency_icon.modulate = Color("f87171")


func _apply_sold_out_visuals() -> void:
	if is_instance_valid(relic_pivot):
		relic_pivot.visible = false
	if is_instance_valid(light):
		light.light_energy = 0.0
	if _gold_material != null:
		_gold_material.albedo_color = TARNISHED_GOLD
		_gold_material.emission_energy_multiplier = 0.04
	if _ring_material != null:
		_ring_material.albedo_color = Color(TARNISHED_GOLD, 0.35)
		_ring_material.emission_energy_multiplier = 0.05
	if is_instance_valid(currency_icon):
		currency_icon.visible = false
	if is_instance_valid(label_3d):
		label_3d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label_3d.position.x = 0.0
		label_3d.text = "已售罄"
		label_3d.font_size = 34
		label_3d.modulate = SOLD_TEXT_COLOR
	if is_instance_valid(price_badge):
		price_badge.scale = Vector3.ONE


func _refresh_label_text() -> void:
	if not is_instance_valid(label_3d):
		return
	if sold_out:
		_apply_sold_out_visuals()
		return
	var price_str := "%d" % price
	var text_half_w := 0.052 * float(price_str.length())
	var icon_w := 0.24
	var gap := 0.045
	var total_w := icon_w + gap + text_half_w * 2.0
	if is_instance_valid(currency_icon):
		currency_icon.visible = true
		currency_icon.position.x = -total_w * 0.5 + icon_w * 0.5
		currency_icon.modulate = Color.WHITE if _last_affordable else Color("f28b8b")
	label_3d.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label_3d.position.x = -total_w * 0.5 + icon_w + gap
	label_3d.text = price_str
	label_3d.font_size = 48 if _focused else 42
	if _last_affordable:
		label_3d.modulate = Color("fff5d1") if _focused else Color("f3deaa")
	else:
		label_3d.modulate = Color("f87171")
	if is_instance_valid(price_badge):
		price_badge.scale = Vector3.ONE * (1.08 if _focused else 1.0)
	if is_instance_valid(light):
		light.light_energy = 1.65 if _focused else 1.30
	if _ring_material != null:
		_ring_material.emission_energy_multiplier = 1.85 if _focused else 1.25
