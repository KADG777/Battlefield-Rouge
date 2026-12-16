class_name ObjectivePanel
extends Control
## Legacy zone top-left objective strip in Hades frameless style (zero black box).
## Preserves COLLAPSED_HEIGHT / EXPANDED_HEIGHT and child label contracts.

const COLLAPSED_HEIGHT := 128.0
const EXPANDED_HEIGHT := 176.0

var director: ZoneDirector
var enemies_alive := 0
var phase := ZoneDirector.Phase.CLEAR_GUARDS

@onready var _zone: Label = $Zone
@onready var _objective: Label = $Objective
@onready var _detail: Label = $Detail


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for lbl: Label in [_zone, _objective, _detail]:
		if is_instance_valid(lbl):
			CrystalStyle.apply_text_relief(lbl, 18)


func setup(zone: ZoneDirector) -> void:
	director = zone
	enemies_alive = director.enemies_total
	director.phase_changed.connect(_on_phase_changed)
	director.enemies_changed.connect(_on_enemies_changed)
	_zone.text = "战区 %d/%d" % [director.zone_index + 1, RunState.ZONE_SCENES.size()]
	_on_phase_changed(director.phase)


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
	queue_redraw()


func _on_enemies_changed(alive: int, _total: int) -> void:
	enemies_alive = alive
	queue_redraw()


func _draw() -> void:
	var color := CrystalStyle.MUTED_BRONZE_LIGHT
	var center := Vector2(28.0, 62.0)
	match phase:
		ZoneDirector.Phase.CLOCK_POINT:
			draw_line(center + Vector2(-7.0, 12.0), center + Vector2(6.0, -6.0), color, 3.6, true)
			draw_line(center + Vector2(-2.0, -11.0), center + Vector2(13.0, -1.0), color, 6.5, true)
		ZoneDirector.Phase.FLAG_PLANTED, ZoneDirector.Phase.BUFF_SELECT:
			draw_line(center + Vector2(-8.0, 14.0), center + Vector2(-8.0, -14.0), color, 2.4, true)
			draw_colored_polygon(PackedVector2Array([center + Vector2(-7.0, -13.0),
				center + Vector2(13.0, -7.0), center + Vector2(-7.0, 0.0)]), color)
		_:
			if phase == ZoneDirector.Phase.BOSS_STANDING:
				color = HudStyle.WARNING
			draw_arc(center, 10.0, 0.0, TAU, 28, color, 1.8, true)
			for axis in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
				draw_line(center + axis * 6.5, center + axis * 14.0, color, 1.5, true)
	if phase == ZoneDirector.Phase.CLEAR_GUARDS or phase == ZoneDirector.Phase.BOSS_STANDING:
		var count_col := Color("ff6b72") if enemies_alive <= 3 and enemies_alive > 0 else Color("f4f2ec")
		CrystalStyle.draw_engraved_text(
			self, EditorialStyle.font_sans(800), Vector2(20.0, 114.0),
			"剩余 %d" % enemies_alive, 18, count_col,
			CrystalStyle.TEXT_DROP_SHADOW, CrystalStyle.TEXT_ETCH_HI,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, true
		)
