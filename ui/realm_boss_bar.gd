class_name RealmBossBar
extends Control
## V3 Honed Matte Obsidian continuous crystal boss health bar.
## Zero-segment matte antique bronze fill with dark oxblood melt trail,
## subtle slanted wedge cut, 7% satin cover seal, and optional steel-blue shield groove.

const SHAKE_TIME := 0.12
const SHAKE_PIXELS := 4.0
const TRACK_COLOR := Color(0.016, 0.019, 0.026, 0.97)

var trail := HealthTrail.new()
var shake_offset := 0.0
var value: float:
	get: return trail.current
var max_value: float:
	get: return _health.max_health if is_instance_valid(_health) else 1.0

var _health: Health
var _fill_color: Color = CrystalStyle.BOSS_BRONZE_CORE
var _shake_left := 0.0

var _hp_groove: ColorRect
var _shield_groove: ColorRect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_visuals()


func setup(health: Health, accent: Color) -> void:
	_health = health
	# Subtle mineral tint blended into restrained antique bronze (never neon)
	_fill_color = CrystalStyle.BOSS_BRONZE_CORE.lerp(accent, 0.22)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = is_instance_valid(_health) and not _health.is_dead()
	set_process(visible)
	if visible:
		trail.reset(_health.health)
		if not _health.damaged.is_connected(_on_damaged):
			_health.damaged.connect(_on_damaged)
		if not _health.died.is_connected(_on_died):
			_health.died.connect(_on_died)
		_sync_visuals()


func _on_damaged(_amount: float, _part: Hitbox.BodyPart, _source: Node) -> void:
	if not get_tree().paused and not _health.is_dead():
		_advance(0.0)


func _on_died(_source: Node) -> void:
	hide()
	set_process(false)
	_shake_left = 0.0
	shake_offset = 0.0


func _process(delta: float) -> void:
	if not is_instance_valid(_health) or _health.is_dead():
		_on_died(null)
		return
	_advance(delta)


func _advance(delta: float) -> void:
	_shake_left = maxf(_shake_left - delta, 0.0)
	if _health.health < trail.current:
		_shake_left = SHAKE_TIME
	trail.advance(_health.health, delta)
	var fraction := _shake_left / SHAKE_TIME
	shake_offset = SHAKE_PIXELS * fraction * cos(TAU * 2.0 * (1.0 - fraction))
	_sync_visuals()
	queue_redraw()


func _ensure_visuals() -> void:
	if not is_inside_tree():
		return
	if not is_instance_valid(_hp_groove):
		_hp_groove = CrystalStyle.create_crystal_groove(
			self,
			Rect2(Vector2.ZERO, Vector2(maxf(size.x, 80.0), maxf(size.y, 16.0))),
			Vector4(5.0, 2.0, 5.0, 2.0),
			3.4,
			1.0,
			1.0,
			1.0,
			CrystalStyle.BOSS_BRONZE_CORE,
			CrystalStyle.BOSS_BRONZE_EDGE,
			CrystalStyle.BOSS_TRAIL_OXBLOOD,
			CrystalStyle.MUTED_SLATE_LIP,
			9.0,
			0.06,
			0.0,
			0.07,
			true
		)
	if not is_instance_valid(_shield_groove):
		_shield_groove = CrystalStyle.create_crystal_groove(
			self,
			Rect2(0.0, -7.0, maxf(size.x, 80.0), 6.0),
			Vector4(3.0, 1.5, 3.0, 1.5),
			1.8,
			1.0,
			0.0,
			0.0,
			CrystalStyle.SHIELD_STEEL_CORE,
			CrystalStyle.SHIELD_STEEL_EDGE,
			CrystalStyle.SHIELD_STEEL_CORE,
			CrystalStyle.MUTED_SLATE_LIP,
			5.0,
			0.15,
			0.0,
			0.06,
			true
		)
		_shield_groove.visible = false


func _sync_visuals() -> void:
	_ensure_visuals()
	if not is_instance_valid(_hp_groove) or not is_instance_valid(_health):
		return
	var origin := Vector2(shake_offset, 0.0)
	var max_h := maxf(max_value, 1.0)
	var cur_frac := clampf(trail.current / max_h, 0.0, 1.0)
	var del_frac := clampf(trail.delayed / max_h, 0.0, 1.0)
	var edge_col := _fill_color.darkened(0.48)
	CrystalStyle.sync_groove(
		_hp_groove,
		Rect2(origin, Vector2(maxf(size.x, 40.0), maxf(size.y, 14.0))),
		cur_frac,
		maxf(del_frac, cur_frac),
		0.08 if _shake_left > 0.0 else 0.04,
		_fill_color,
		edge_col
	)
	var has_shield := _health.shield_points > 0.0
	_shield_groove.visible = has_shield
	if has_shield:
		var max_sh := maxf(_health.max_shield, _health.shield_points)
		var sh_frac := clampf(_health.shield_points / maxf(max_sh, 1.0), 0.0, 1.0)
		CrystalStyle.sync_groove(
			_shield_groove,
			Rect2(origin + Vector2(0.0, -7.0), Vector2(maxf(size.x, 40.0), 6.0)),
			sh_frac,
			sh_frac,
			0.22
		)


func _draw() -> void:
	_sync_visuals()
