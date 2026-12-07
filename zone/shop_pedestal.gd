class_name ShopPedestal
extends Node3D
## Interactive black-gold carved supply pedestal for the Crown Supply Shop (M2-2).
## Owns deterministic shelf generation, item pricing/metadata, 3D plinth visuals,
## proximity billboard labeling, and sold-out / denied feedback animations.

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

const ITEM_META := {
	ItemKind.BOON: {
		"category": SlotCategory.POWER,
		"title": "随机心魔祝福",
		"summary": "开启三选一心魔赐福",
		"accent": Color("e0a53f"),
	},
	ItemKind.PRIDE_EDICT: {
		"category": SlotCategory.POWER,
		"title": "皇冠律令",
		"summary": "领取高阶傲慢律令",
		"accent": Color("f5cc66"),
	},
	ItemKind.HAMMER: {
		"category": SlotCategory.POWER,
		"title": "认知重铸锤",
		"summary": "重塑核心武器形态",
		"accent": Color("d8a862"),
	},
	ItemKind.RESONANCE: {
		"category": SlotCategory.GROWTH,
		"title": "心智共振 +1",
		"summary": "强化已有赐福 +1 阶",
		"accent": Color("6ee7b7"),
	},
	ItemKind.VITALITY: {
		"category": SlotCategory.GROWTH,
		"title": "意志扩容",
		"summary": "生命上限 +25 并立即回血",
		"accent": Color("f07b7b"),
	},
	ItemKind.HEAL: {
		"category": SlotCategory.SUSTAIN,
		"title": "静息补给",
		"summary": "立即恢复 40% 最大生命",
		"accent": Color("5eead4"),
	},
	ItemKind.REROLL: {
		"category": SlotCategory.SUSTAIN,
		"title": "重抽骰子 +1",
		"summary": "本局赐福重抽次数 +1",
		"accent": Color("a5b4fc"),
	},
}

const OBSIDIAN_COLOR := Color("12151c")
const OBSIDIAN_TOP_COLOR := Color("1a1f29")
const GOLD_COLOR := Color("d9aa4e")
const GOLD_EMISSION := Color("c9912e")
const TARNISHED_GOLD := Color("443f37")
const SOLD_TEXT_COLOR := Color("c4ccd9")

var slot_index: int = 0
var category: int = SlotCategory.POWER
var item_kind: int = ItemKind.BOON
var price: int = 150
var title: String = ""
var summary: String = ""
var accent_color: Color = GOLD_COLOR
var sold_out := false

var body_rid: RID
var label_3d: Label3D
var relic_pivot: Node3D
var light: OmniLight3D

var _gold_material: StandardMaterial3D
var _ring_material: StandardMaterial3D
var _relic_material: StandardMaterial3D
var _halo_ring: MeshInstance3D
var _plinth_root: Node3D
var _elapsed := 0.0
var _deny_timer := 0.0
var _near_player := false
var _focused := false
var _last_affordable := true


static func price_for(kind: int, price_multiplier: float = 1.0) -> int:
	var base := float(PRICE_TABLE.get(kind, 150))
	return maxi(1, int(round(base * maxf(0.1, price_multiplier))))


static func pride_sin_value() -> int:
	# Detect M2-3 Pride enum dynamically without modifying buffs/boon_data.gd.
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


static func make_offer(index: int, kind: int, price_multiplier: float = 1.0) -> Dictionary:
	var meta: Dictionary = ITEM_META.get(kind, ITEM_META[ItemKind.BOON])
	return {
		"slot_index": index,
		"category": int(meta.get("category", SlotCategory.POWER)),
		"item_kind": kind,
		"price": price_for(kind, price_multiplier),
		"title": str(meta.get("title", "随机心魔祝福")),
		"summary": str(meta.get("summary", "")),
		"accent": meta.get("accent", GOLD_COLOR),
	}


## Deterministic 3-slot shop shelf seeded from run/stage identity so entering
## and save-reloading the same shop room always yields identical merchandise.
static func build_shop_offers(run_seed: int, depth: int, realm: int, room_index: int,
		manager: BoonManager = null, options: Dictionary = {}) -> Array[Dictionary]:
	var price_mult := maxf(0.1, float(options.get("price_multiplier", 1.0)))
	if options.has("override_offers") and options["override_offers"] is Array:
		var custom: Array[Dictionary] = []
		var raw: Array = options["override_offers"]
		for i in mini(3, raw.size()):
			var entry: Variant = raw[i]
			if entry is int:
				custom.append(make_offer(i, int(entry), price_mult))
			elif entry is Dictionary:
				var kind := int(entry.get("item_kind", ItemKind.BOON))
				var built := make_offer(i, kind, price_mult)
				for key in entry:
					built[key] = entry[key]
				built["slot_index"] = i
				custom.append(built)
		if not custom.is_empty():
			return custom

	var reroll_count := maxi(0, int(options.get("reroll_count", 0)))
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
	for step in reroll_count + 1:
		var rng := RandomNumberGenerator.new()
		var seed_val := run_seed + 42719 + realm * 131 + depth * 1009 + room_index * 17
		if step > 0:
			seed_val += step * 65537
		rng.seed = seed_val
		slot1_kind = _pick_slot_kind(rng, slot1_pool, slot1_kind)
		slot2_kind = _pick_slot_kind(rng, slot2_pool, slot2_kind)
		slot3_kind = _pick_slot_kind(rng, slot3_pool, slot3_kind)

	return [
		make_offer(0, slot1_kind, price_mult),
		make_offer(1, slot2_kind, price_mult),
		make_offer(2, slot3_kind, price_mult),
	]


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
	var fallback := make_offer(slot_index, item_kind)
	category = int(offer.get("category", fallback["category"]))
	price = int(offer.get("price", fallback["price"]))
	title = str(offer.get("title", fallback["title"]))
	summary = str(offer.get("summary", fallback["summary"]))
	accent_color = offer.get("accent", fallback["accent"]) as Color
	if is_node_ready():
		_rebuild_visuals()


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
	_ring_material.emission = accent_color.lerp(GOLD_COLOR, 0.45)
	_ring_material.emission_energy_multiplier = 1.25
	_halo_ring.material_override = _ring_material
	_halo_ring.position.y = 0.025
	_halo_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plinth_root.add_child(_halo_ring)

	# Floating display relic above the capital
	relic_pivot = Node3D.new()
	relic_pivot.name = "RelicDisplay"
	relic_pivot.position = Vector3(0.0, 1.78, 0.0)
	_plinth_root.add_child(relic_pivot)

	_relic_material = StandardMaterial3D.new()
	_relic_material.albedo_color = accent_color
	_relic_material.roughness = 0.14
	_relic_material.metallic = 0.28
	_relic_material.emission_enabled = true
	_relic_material.emission = accent_color
	_relic_material.emission_energy_multiplier = 1.35
	_build_relic_mesh(relic_pivot)

	light = OmniLight3D.new()
	light.name = "PedestalLight"
	light.position = Vector3(0.0, 1.95, 0.0)
	light.light_color = accent_color.lerp(GOLD_COLOR, 0.5)
	light.light_energy = 1.15
	light.omni_range = 4.6
	_plinth_root.add_child(light)

	# World-space 3D label above the display relic
	label_3d = Label3D.new()
	label_3d.name = "ShopLabel"
	label_3d.position = Vector3(0.0, 2.58, 0.0)
	label_3d.pixel_size = 0.0036
	label_3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label_3d.no_depth_test = true
	label_3d.font_size = 36
	label_3d.outline_size = 10
	label_3d.outline_modulate = Color(0.04, 0.05, 0.07, 0.96)
	label_3d.line_spacing = 4.0
	_plinth_root.add_child(label_3d)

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
	match item_kind:
		ItemKind.BOON, ItemKind.PRIDE_EDICT:
			var upper := MeshInstance3D.new()
			var top_cone := CylinderMesh.new()
			top_cone.top_radius = 0.015
			top_cone.bottom_radius = 0.24
			top_cone.height = 0.42
			top_cone.radial_segments = 6
			upper.mesh = top_cone
			upper.position.y = 0.16
			upper.material_override = _relic_material
			upper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(upper)

			var lower := MeshInstance3D.new()
			var bot_cone := CylinderMesh.new()
			bot_cone.top_radius = 0.24
			bot_cone.bottom_radius = 0.015
			bot_cone.height = 0.28
			bot_cone.radial_segments = 6
			lower.mesh = bot_cone
			lower.position.y = -0.19
			lower.material_override = _relic_material
			lower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(lower)

			var crown_band := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.27
			torus.outer_radius = 0.31
			crown_band.mesh = torus
			crown_band.material_override = _gold_material
			crown_band.rotation.x = deg_to_rad(22.0)
			crown_band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(crown_band)
		ItemKind.RESONANCE:
			var core := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.18
			sphere.height = 0.36
			sphere.radial_segments = 12
			sphere.rings = 8
			core.mesh = sphere
			core.material_override = _relic_material
			core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(core)
			for idx in 2:
				var ring := MeshInstance3D.new()
				var tm := TorusMesh.new()
				tm.inner_radius = 0.24 + float(idx) * 0.07
				tm.outer_radius = 0.275 + float(idx) * 0.07
				ring.mesh = tm
				ring.material_override = _gold_material if idx == 0 else _relic_material
				ring.rotation_degrees = Vector3(55.0 if idx == 0 else -48.0, float(idx) * 45.0, 20.0)
				ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				parent.add_child(ring)
		ItemKind.VITALITY, ItemKind.HEAL:
			var prism := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.28, 0.44, 0.28)
			prism.mesh = box
			prism.rotation_degrees = Vector3(12.0, 45.0, 12.0)
			prism.material_override = _relic_material
			prism.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(prism)
			var cross := MeshInstance3D.new()
			var bar := BoxMesh.new()
			bar.size = Vector3(0.46, 0.12, 0.12)
			cross.mesh = bar
			cross.material_override = _gold_material
			cross.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(cross)
		ItemKind.REROLL:
			var die := MeshInstance3D.new()
			var cube := BoxMesh.new()
			cube.size = Vector3(0.34, 0.34, 0.34)
			die.mesh = cube
			die.rotation_degrees = Vector3(32.0, 45.0, 18.0)
			die.material_override = _relic_material
			die.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(die)
			var frame := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.29
			torus.outer_radius = 0.33
			frame.mesh = torus
			frame.rotation_degrees = Vector3(70.0, 0.0, 0.0)
			frame.material_override = _gold_material
			frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(frame)
		ItemKind.HAMMER:
			# Ultra-1 Crystal Forge Hammer + floating amber anvil prisms + geometric gold ring.
			var obsidian_head_mat := StandardMaterial3D.new()
			obsidian_head_mat.albedo_color = Color("161a23")
			obsidian_head_mat.roughness = 0.22
			obsidian_head_mat.metallic = 0.55
			var forge_tilt := Node3D.new()
			forge_tilt.name = "HammerForgeSculpt"
			forge_tilt.rotation_degrees = Vector3(12.0, 0.0, -24.0)
			parent.add_child(forge_tilt)

			var core_head := MeshInstance3D.new()
			var core_box := BoxMesh.new()
			core_box.size = Vector3(0.46, 0.22, 0.22)
			core_head.mesh = core_box
			core_head.position.y = 0.16
			core_head.material_override = obsidian_head_mat
			core_head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			forge_tilt.add_child(core_head)

			# Dual amber-crystal strike wedges flanking the obsidian head.
			for side in [-1.0, 1.0]:
				var wedge := MeshInstance3D.new()
				var wedge_prism := CylinderMesh.new()
				wedge_prism.top_radius = 0.04
				wedge_prism.bottom_radius = 0.145
				wedge_prism.height = 0.12
				wedge_prism.radial_segments = 4
				wedge.mesh = wedge_prism
				wedge.position = Vector3(side * 0.28, 0.16, 0.0)
				wedge.rotation_degrees = Vector3(0.0, 45.0, -side * 90.0)
				wedge.material_override = _relic_material
				wedge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				forge_tilt.add_child(wedge)

			# Amber crystal inlay stripe running across the obsidian head.
			var inlay := MeshInstance3D.new()
			var inlay_box := BoxMesh.new()
			inlay_box.size = Vector3(0.48, 0.055, 0.245)
			inlay.mesh = inlay_box
			inlay.position.y = 0.16
			inlay.material_override = _relic_material
			inlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			forge_tilt.add_child(inlay)

			# Faceted hexagonal brushed-gold forge shaft + pommel crystal.
			var handle := MeshInstance3D.new()
			var shaft := CylinderMesh.new()
			shaft.top_radius = 0.038
			shaft.bottom_radius = 0.046
			shaft.height = 0.52
			shaft.radial_segments = 6
			handle.mesh = shaft
			handle.position.y = -0.14
			handle.material_override = _gold_material
			handle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			forge_tilt.add_child(handle)

			var pommel := MeshInstance3D.new()
			var pommel_prism := CylinderMesh.new()
			pommel_prism.top_radius = 0.072
			pommel_prism.bottom_radius = 0.015
			pommel_prism.height = 0.12
			pommel_prism.radial_segments = 4
			pommel.mesh = pommel_prism
			pommel.position.y = -0.44
			pommel.rotation_degrees = Vector3(0.0, 45.0, 0.0)
			pommel.material_override = _relic_material
			pommel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			forge_tilt.add_child(pommel)

			# Orbiting faceted crystal forge frame (octagonal flat bevel ring + twin shards).
			var forge_ring := MeshInstance3D.new()
			var ring_torus := TorusMesh.new()
			ring_torus.inner_radius = 0.34
			ring_torus.outer_radius = 0.372
			ring_torus.rings = 8
			ring_torus.ring_segments = 4
			forge_ring.mesh = ring_torus
			forge_ring.rotation_degrees = Vector3(68.0, 22.0, -14.0)
			forge_ring.material_override = _gold_material
			forge_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(forge_ring)

			for shard_idx in 2:
				var shard := MeshInstance3D.new()
				var shard_mesh := CylinderMesh.new()
				shard_mesh.top_radius = 0.01
				shard_mesh.bottom_radius = 0.055
				shard_mesh.height = 0.18
				shard_mesh.radial_segments = 4
				shard.mesh = shard_mesh
				var s_sign := -1.0 if shard_idx == 0 else 1.0
				shard.position = Vector3(s_sign * 0.34, -0.04 + float(shard_idx) * 0.14, s_sign * 0.12)
				shard.rotation_degrees = Vector3(18.0 * s_sign, 45.0, -20.0 * s_sign)
				shard.material_override = _relic_material
				shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				parent.add_child(shard)
		_:
			var head := MeshInstance3D.new()
			var head_box := BoxMesh.new()
			head_box.size = Vector3(0.44, 0.20, 0.20)
			head.mesh = head_box
			head.position.y = 0.14
			head.material_override = _relic_material
			head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(head)
			var handle := MeshInstance3D.new()
			var shaft := CylinderMesh.new()
			shaft.top_radius = 0.04
			shaft.bottom_radius = 0.045
			shaft.height = 0.48
			handle.mesh = shaft
			handle.position.y = -0.14
			handle.material_override = _gold_material
			handle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(handle)


func _physics_process(delta: float) -> void:
	_elapsed += delta
	if is_instance_valid(relic_pivot) and not sold_out:
		relic_pivot.position.y = 1.78 + sin(_elapsed * 2.1 + float(slot_index) * 1.4) * 0.075
		relic_pivot.rotation.y += delta * 0.95
	if _deny_timer > 0.0:
		_deny_timer = maxf(0.0, _deny_timer - delta)
		if is_instance_valid(_plinth_root):
			var shake := sin(_deny_timer * 48.0) * 0.06 * (_deny_timer / 0.35)
			_plinth_root.position.x = shake
		if _deny_timer <= 0.0:
			if is_instance_valid(_plinth_root):
				_plinth_root.position.x = 0.0
			_refresh_label_text()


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
	if is_instance_valid(label_3d):
		label_3d.text = "已售罄\n%s" % title
		label_3d.font_size = 34
		label_3d.modulate = SOLD_TEXT_COLOR


func _refresh_label_text() -> void:
	if not is_instance_valid(label_3d):
		return
	if sold_out:
		_apply_sold_out_visuals()
		return
	var cat_name := str(CATEGORY_NAMES.get(category, "补给"))
	if _focused:
		var action_line := "按 %s 购买" % KeyHint.of("interact") if _last_affordable else "思绪尘不足"
		label_3d.text = "【%s】%s\n%s\n◆ %d 思绪尘  ·  %s" % [cat_name, title, summary, price, action_line]
		label_3d.font_size = 42
		label_3d.modulate = Color("fff2cc") if _last_affordable else Color("fca5a5")
	elif _near_player:
		label_3d.text = "【%s】%s\n%s\n◆ %d 思绪尘" % [cat_name, title, summary, price]
		label_3d.font_size = 40
		label_3d.modulate = Color("f7e4b4") if _last_affordable else Color("f2b3a8")
	else:
		label_3d.text = "【%s】%s\n◆ %d 思绪尘" % [cat_name, title, price]
		label_3d.font_size = 36
		label_3d.modulate = Color("e8d29c")
