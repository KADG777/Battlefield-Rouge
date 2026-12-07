class_name DoorRewardMarker
extends Node3D
## Reward identity is injected by the zone. No run-state access in the marker.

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
var dimmed := false:
	set(value):
		dimmed = value
		if is_node_ready():
			_refresh()
var _age := 0.0
var _icon: Sprite3D
var _title: Label3D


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


func _ready() -> void:
	_icon = Sprite3D.new()
	_icon.name = "Sigil"
	_icon.pixel_size = 0.008
	_icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_icon.no_depth_test = false
	add_child(_icon)
	_title = Label3D.new()
	_title.name = "RewardLabel"
	_title.font_size = 40
	_title.pixel_size = 0.006
	_title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_title.outline_size = 14
	_title.outline_modulate = Color(0.04, 0.05, 0.08, 0.96)
	_title.position = Vector3(0.0, -0.8, 0.16)
	add_child(_title)
	_refresh()
	if show_frame:
		_build_frame()


func _refresh() -> void:
	_icon.texture = icon_for(int(reward))
	var base_title := title_for(int(reward))
	if not badge.is_empty():
		base_title = "%s\n%s" % [badge, base_title]
	_title.text = base_title + ("\n" + hint if not hint.is_empty() else "")
	var accent := color_for(int(reward))
	if dimmed:
		_title.modulate = Color(0.42, 0.44, 0.48, 0.65)
		_icon.modulate = Color(0.32, 0.34, 0.38, 0.48)
	else:
		_title.modulate = accent
		_icon.modulate = Color(1.0, 1.0, 1.0, 0.94)


func set_dimmed(value: bool) -> void:
	dimmed = value


func _process(delta: float) -> void:
	if dimmed:
		_icon.position.y = 0.0
		return
	_age += delta
	_icon.position.y = sin(_age * 1.7) * 0.09
	_icon.modulate.a = 0.88 + sin(_age * 2.0) * 0.12


func _build_frame() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("151821")
	material.roughness = 0.25
	material.metallic = 0.35
	var accent := StandardMaterial3D.new()
	accent.albedo_color = color_for(int(reward))
	accent.emission_enabled = true
	accent.emission = accent.albedo_color
	accent.emission_energy_multiplier = 0.7
	for side in [-1.0, 1.0]:
		_frame_piece(Vector3(side * 1.55, -0.9, -0.05), Vector3(0.16, 2.8, 0.24), material)
		_frame_piece(Vector3(side * 1.44, -0.9, -0.02), Vector3(0.028, 2.65, 0.035), accent)
	_frame_piece(Vector3(0, 0.52, -0.05), Vector3(3.26, 0.16, 0.24), material)


func _frame_piece(origin: Vector3, dimensions: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = origin
	add_child(instance)
