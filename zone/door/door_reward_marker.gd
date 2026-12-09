class_name DoorRewardMarker
extends Node3D
## Reward identity is injected by the zone. No run-state access in the marker.
## Renders as an Ultra-1 beveled octagonal matte-obsidian medallion with brushed
## antique-gold collar, crisp inlaid reward sigil, and concise editorial title.

enum Reward {
	SLOTH = 0,
	FEAR = 1,
	WRATH = 2,
	SORROW = 3,
	RESONANCE = 4,
	VITALITY = 5,
	SHOP = 6,
	MIND_DUST = 7,
	PRIDE = 8,
	RIFT = 9,
	HAMMER = 10,
}

const OBSIDIAN_SHADER: Shader = preload("res://assets/materials/obsidian_crystal.gdshader")
const EXTRA_ICONS: Array[Texture2D] = [
	preload("res://assets/ui/boons/resonance.svg"),
	preload("res://assets/ui/boons/vitality.svg"),
	preload("res://assets/ui/boons/shop.svg"),
	preload("res://assets/ui/boons/mind_dust.svg"),
	preload("res://assets/ui/boons/pride.svg"),
	preload("res://assets/ui/boons/rift.svg"),
	preload("res://assets/ui/boons/hammer.svg"),
]
const EXTRA_COLORS: Array[Color] = [
	Color("eddfb7"),
	Color("f28d99"),
	Color("dfd7ae"),
	Color("d8e6f5"),
	Color("f6e7b8"),
	Color("b07af5"),
	Color("e89b4c"),
]
const TITLES: Array[String] = [
	"怠惰赐福",
	"恐惧赐福",
	"暴怒赐福",
	"悲伤赐福",
	"心智共振 · 升级 +1",
	"意志扩容 · 生命上限 +25",
	"心象商店 · 货币购物",
	"思绪尘 · 局内货币 +100",
	"皇冠律令 · 傲慢加速",
	"潜意识裂隙 · 混沌试炼",
	"认知重铸锤 · 武器改造",
]

static var _collar_mesh_ref: WeakRef
static var _disc_mesh_ref: WeakRef

@export var reward: Reward = Reward.SLOTH:
	set(value):
		reward = value
		if is_node_ready():
			_refresh()
@export var hint := "按 F 领取门扉馈赠":
	set(value):
		hint = value
		if is_node_ready():
			_refresh()
@export var badge := "":
	set(value):
		badge = value
		if is_node_ready():
			_refresh()
@export var show_frame := false
@export var show_medallion := true
@export var compact_title := false
var dimmed := false:
	set(value):
		dimmed = value
		if is_node_ready():
			_refresh()

var _age := 0.0
var _icon: Sprite3D
var _title: Label3D
var _collar_mesh_node: MeshInstance3D
var _disc_mesh_node: MeshInstance3D
var _collar_active_mat: StandardMaterial3D
var _collar_dim_mat: StandardMaterial3D
var _disc_active_mat: ShaderMaterial
var _disc_dim_mat: StandardMaterial3D


static func icon_for(reward_value: int) -> Texture2D:
	if reward_value >= 0 and reward_value < 4:
		return BoonIdentity.ICONS[reward_value]
	var extra_index := reward_value - 4
	if extra_index >= 0 and extra_index < EXTRA_ICONS.size():
		return EXTRA_ICONS[extra_index]
	return BoonIdentity.ICONS[0]


static func title_for(reward_value: int) -> String:
	if reward_value >= 0 and reward_value < TITLES.size():
		return TITLES[reward_value]
	return TITLES[0]


static func color_for(reward_value: int) -> Color:
	if reward_value >= 0 and reward_value < 4:
		return BoonIdentity.COLORS[reward_value]
	var extra_index := reward_value - 4
	if extra_index >= 0 and extra_index < EXTRA_COLORS.size():
		return EXTRA_COLORS[extra_index]
	return Color("eddfb7")


static func _shared_medallion_meshes() -> Dictionary:
	var collar: ArrayMesh = _collar_mesh_ref.get_ref() if _collar_mesh_ref != null else null
	var disc: ArrayMesh = _disc_mesh_ref.get_ref() if _disc_mesh_ref != null else null
	if collar == null:
		collar = ObsidianAstrolabePortal.build_oct_medallion_mesh(0.56, 0.11)
		_collar_mesh_ref = weakref(collar)
	if disc == null:
		disc = ObsidianAstrolabePortal.build_oct_medallion_mesh(0.48, 0.15)
		_disc_mesh_ref = weakref(disc)
	return {"collar": collar, "disc": disc}


func _ready() -> void:
	if show_medallion:
		_build_medallion()

	_icon = Sprite3D.new()
	_icon.name = "Sigil"
	_icon.pixel_size = 0.0046 if show_medallion else 0.0072
	_icon.billboard = BaseMaterial3D.BILLBOARD_DISABLED if show_medallion else BaseMaterial3D.BILLBOARD_ENABLED
	_icon.double_sided = true
	_icon.no_depth_test = false
	_icon.position = Vector3(0.0, 0.0, 0.115) if show_medallion else Vector3.ZERO
	add_child(_icon)

	_title = Label3D.new()
	_title.name = "RewardLabel"
	_title.font_size = 34 if show_medallion else 40
	_title.pixel_size = 0.0046 if show_medallion else 0.0056
	_title.billboard = BaseMaterial3D.BILLBOARD_DISABLED if show_medallion else BaseMaterial3D.BILLBOARD_ENABLED
	_title.double_sided = true
	_title.outline_size = 11
	_title.outline_modulate = Color(0.03, 0.04, 0.06, 0.98)
	_title.position = Vector3(0.0, -0.70, 0.14) if show_medallion else Vector3(0.0, -0.80, 0.16)
	add_child(_title)

	_refresh()
	if show_frame:
		_build_frame()


func _build_medallion() -> void:
	var meshes := _shared_medallion_meshes()

	_collar_active_mat = MonumentOptics.make_trim_material(Color("b38e52"), 0.34, 0.88)
	_collar_dim_mat = MonumentOptics.make_trim_material(Color("2c313b"), 0.48, 0.65)

	_disc_active_mat = ShaderMaterial.new()
	_disc_active_mat.shader = OBSIDIAN_SHADER
	_disc_active_mat.set_shader_parameter("obsidian_tint", Color(0.007, 0.009, 0.015, 1.0))

	_disc_dim_mat = StandardMaterial3D.new()
	_disc_dim_mat.albedo_color = Color("161920")
	_disc_dim_mat.roughness = 0.72
	_disc_dim_mat.metallic = 0.14

	_collar_mesh_node = MeshInstance3D.new()
	_collar_mesh_node.name = "MedallionCollar"
	_collar_mesh_node.mesh = meshes["collar"]
	_collar_mesh_node.position = Vector3(0.0, 0.0, -0.02)
	_collar_mesh_node.material_override = _collar_active_mat
	add_child(_collar_mesh_node)

	_disc_mesh_node = MeshInstance3D.new()
	_disc_mesh_node.name = "MedallionObsidianDisc"
	_disc_mesh_node.mesh = meshes["disc"]
	_disc_mesh_node.position = Vector3(0.0, 0.0, 0.015)
	_disc_mesh_node.material_override = _disc_active_mat
	add_child(_disc_mesh_node)


func _refresh() -> void:
	_icon.texture = icon_for(int(reward))
	var base_title := title_for(int(reward))
	if compact_title:
		base_title = base_title.split(" · ")[0]
	if not badge.is_empty():
		base_title = "%s\n%s" % [badge, base_title]
	_title.text = base_title + ("\n" + hint if not hint.is_empty() else "")
	var accent := color_for(int(reward))
	if _disc_active_mat != null:
		_disc_active_mat.set_shader_parameter("glint_color", accent.lerp(Color(0.88, 0.92, 0.98), 0.56))
		_disc_active_mat.set_shader_parameter("ember_tint", accent.lerp(Color(0.88, 0.72, 0.40), 0.35))
	if dimmed:
		_title.modulate = Color(0.42, 0.44, 0.48, 0.68)
		_icon.modulate = Color(0.32, 0.34, 0.38, 0.48)
		if is_instance_valid(_collar_mesh_node):
			_collar_mesh_node.material_override = _collar_dim_mat
		if is_instance_valid(_disc_mesh_node):
			_disc_mesh_node.material_override = _disc_dim_mat
	else:
		_title.modulate = accent.lerp(Color(0.96, 0.94, 0.88), 0.46)
		_icon.modulate = accent.lerp(Color.WHITE, 0.52)
		if is_instance_valid(_collar_mesh_node):
			_collar_mesh_node.material_override = _collar_active_mat
		if is_instance_valid(_disc_mesh_node):
			_disc_mesh_node.material_override = _disc_active_mat


func set_dimmed(value: bool) -> void:
	dimmed = value


func _process(delta: float) -> void:
	if dimmed:
		_icon.position.y = 0.0
		return
	_age += delta
	if show_medallion:
		_icon.position.y = sin(_age * 1.4) * 0.015
		_icon.modulate.a = 0.92 + sin(_age * 1.8) * 0.08
	else:
		_icon.position.y = sin(_age * 1.7) * 0.09
		_icon.modulate.a = 0.88 + sin(_age * 2.0) * 0.12


func _build_frame() -> void:
	# Minimal grounded obsidian stone backing pedestal when used standalone in previews.
	var plinth := MeshInstance3D.new()
	plinth.name = "StandaloneStonePlinth"
	var box := BoxMesh.new()
	box.size = Vector3(1.18, 0.24, 0.32)
	plinth.mesh = box
	plinth.position = Vector3(0.0, -1.18, 0.0)
	plinth.material_override = MonumentOptics.make_obsidian_material(Color("12161f"))
	add_child(plinth)
