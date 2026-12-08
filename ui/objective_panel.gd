class_name ObjectivePanel
extends Control
## Legacy zone top-left objective plaque upgraded to V3 honed matte obsidian crystal slab.
## Preserves exact COLLAPSED_HEIGHT / EXPANDED_HEIGHT and child label contracts.

const COLLAPSED_HEIGHT := 128.0
const EXPANDED_HEIGHT := 176.0

var director: ZoneDirector
var enemies_alive := 0
var phase := ZoneDirector.Phase.CLEAR_GUARDS

@onready var _zone: Label = $Zone
@onready var _objective: Label = $Objective
@onready var _detail: Label = $Detail

var _slab: ColorRect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_visuals()


func setup(zone: ZoneDirector) -> void:
	director = zone
	enemies_alive = director.enemies_total
	director.phase_changed.connect(_on_phase_changed)
	director.enemies_changed.connect(_on_enemies_changed)
	_zone.text = "战区 %d/%d" % [director.zone_index + 1, RunState.ZONE_SCENES.size()]
	_on_phase_changed(director.phase)


func _ensure_visuals() -> void:
	if not is_inside_tree():
		return
	if not is_instance_valid(_slab):
		_slab = CrystalStyle.attach_crystal_slab(self, {
			"cuts": Vector4(12.0, 4.0, 12.0, 4.0),
			"bevel_width": 4.8,
			"shadow_pad": 14.0,
			"accent": CrystalStyle.MUTED_BRONZE,
			"accent_inlay_width": 2.5,
			"crack_seed": 1.9,
			"inner_groove_alpha": 0.32,
		})


func _on_phase_changed(value: ZoneDirector.Phase) -> void:
	phase = value
	_detail.visible = false
	_detail.text = ""
	match phase:
		ZoneDirector.Phase.CLEAR_GUARDS:
			_objective.text = "清除守卫"
		ZoneDirector.Phase.CLOCK_POINT:
			_objective.text = "挥刃敲钟"
			_detail.visible = true
			_detail.text = "按 %s 砸核心" % KeyHint.of("melee") if director.is_boss_zone \
				else "按 %s 挥刃" % KeyHint.of("melee")
		ZoneDirector.Phase.FLAG_PLANTED:
			_objective.text = "城市核心已夺取" if director.is_boss_zone \
				else "到增益台按 %s" % KeyHint.of("interact")
		ZoneDirector.Phase.BUFF_SELECT:
			_objective.text = "选择增益"
		ZoneDirector.Phase.BOSS_STANDING:
			_objective.text = "击倒 Boss"
	offset_bottom = offset_top + (EXPANDED_HEIGHT if _detail.visible else COLLAPSED_HEIGHT)
	if is_instance_valid(_slab):
		CrystalStyle.sync_slab_rect(_slab, Rect2(Vector2.ZERO, Vector2(size.x, offset_bottom - offset_top)))
		var acc := CrystalStyle.HP_CRIMSON_CORE if phase == ZoneDirector.Phase.BOSS_STANDING else CrystalStyle.MUTED_BRONZE
		CrystalStyle.update_slab_state(_slab, 0.0, 0.0, acc)
	queue_redraw()


func _on_enemies_changed(alive: int, _total: int) -> void:
	enemies_alive = alive
	queue_redraw()


func _draw() -> void:
	_ensure_visuals()
	if is_instance_valid(_slab):
		CrystalStyle.sync_slab_rect(_slab, Rect2(Vector2.ZERO, size))
	var color := CrystalStyle.MUTED_BRONZE_LIGHT
	var center := Vector2(35.0, 65.0)
	match phase:
		ZoneDirector.Phase.CLOCK_POINT:
			draw_line(center + Vector2(-8.0, 14.0), center + Vector2(7.0, -7.0), color, 4.5, true)
			draw_line(center + Vector2(-2.0, -13.0), center + Vector2(15.0, -1.0), color, 8.0, true)
		ZoneDirector.Phase.FLAG_PLANTED, ZoneDirector.Phase.BUFF_SELECT:
			draw_line(center + Vector2(-9.0, 16.0), center + Vector2(-9.0, -16.0), color, 2.8, true)
			draw_colored_polygon(PackedVector2Array([center + Vector2(-8.0, -15.0),
				center + Vector2(15.0, -8.0), center + Vector2(-8.0, 0.0)]), color)
		_:
			if phase == ZoneDirector.Phase.BOSS_STANDING:
				color = HudStyle.WARNING
			draw_arc(center, 12.0, 0.0, TAU, 32, color, 2.0, true)
			for axis in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
				draw_line(center + axis * 8.0, center + axis * 17.0, color, 1.8, true)
	if phase == ZoneDirector.Phase.CLEAR_GUARDS or phase == ZoneDirector.Phase.BOSS_STANDING:
		CrystalStyle.draw_faceted_diamond(self, Vector2(26.0, 111.0), 4.5, 4.5, CrystalStyle.TEXT_SECONDARY, CrystalStyle.TEXT_PRIMARY)
		CrystalStyle.draw_engraved_text(
			self, EditorialStyle.font_mono(700), Vector2(40.0, 117.0),
			"× %d" % enemies_alive, 19, CrystalStyle.TEXT_PRIMARY
		)
