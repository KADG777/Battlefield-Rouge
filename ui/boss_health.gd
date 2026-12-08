class_name BossHealth
extends Control
## Legacy zone boss health bar upgraded to V3 honed matte obsidian carved crystal.
## Continuous zero-segment matte bronze crystal bar with dark oxblood melt trail.
## Preserves all fields & layout contracts tested by hud_test.gd and boss_test.gd.

var boss: Enemy
var displayed_health := 0.0
var delayed_health := 0.0
var max_health := 1.0
var health_text := ""
var fallen := false
var fill_color := HudStyle.WARNING
var _trail := HealthTrail.new()

var _slab: ColorRect
var _bar_groove: ColorRect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_visuals()


func setup(target: Enemy) -> void:
	boss = target
	visible = is_instance_valid(boss)
	if not visible:
		return
	_trail.reset(boss.health.health)
	boss.health.damaged.connect(_on_damaged)
	advance(0.0)


func _on_damaged(_amount: float, _part: Hitbox.BodyPart, _source: Node) -> void:
	advance(0.0)


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	if not is_instance_valid(boss):
		return
	var health := boss.health
	_trail.advance(health.health, delta)
	displayed_health = _trail.current
	delayed_health = _trail.delayed
	max_health = maxf(health.max_health, 1.0)
	fallen = health.is_dead()
	fill_color = CapturePoint.COLOR_LOCKED if fallen else HudStyle.WARNING
	health_text = "已倒下" if fallen else "%d / %d" % [ceili(displayed_health), ceili(max_health)]
	_sync_visuals()
	queue_redraw()


func _ensure_visuals() -> void:
	if not is_inside_tree():
		return
	if not is_instance_valid(_slab):
		_slab = CrystalStyle.attach_crystal_slab(self, {
			"cuts": Vector4(12.0, 12.0, 6.0, 6.0),
			"bevel_width": 5.0,
			"shadow_pad": 16.0,
			"accent": CrystalStyle.BOSS_BRONZE_CORE,
			"crack_seed": 7.3,
			"inner_groove_alpha": 0.34,
		})
	if not is_instance_valid(_bar_groove):
		_bar_groove = CrystalStyle.create_crystal_groove(
			self,
			Rect2(14.0, 38.0, maxf(size.x - 28.0, 60.0), 18.0),
			Vector4(5.0, 2.0, 5.0, 2.0),
			3.4,
			1.0,
			1.0,
			1.0,
			CrystalStyle.BOSS_BRONZE_CORE,
			CrystalStyle.BOSS_BRONZE_EDGE,
			CrystalStyle.BOSS_TRAIL_OXBLOOD,
			CrystalStyle.MUTED_SLATE_LIP,
			8.5,
			0.0,
			0.0,
			0.07,
			true
		)


func _sync_visuals() -> void:
	_ensure_visuals()
	if not is_instance_valid(_slab):
		return
	CrystalStyle.sync_slab_rect(_slab, Rect2(Vector2.ZERO, size))
	CrystalStyle.update_slab_state(_slab, 0.0, 0.65 if fallen else 0.0)

	var header_h := minf(34.0, size.y * 0.50)
	var bar_rect := Rect2(14.0, header_h + 6.0, maxf(size.x - 28.0, 40.0), maxf(size.y - header_h - 14.0, 12.0))
	var hp_frac := clampf(displayed_health / maxf(max_health, 1.0), 0.0, 1.0)
	var trail_frac := clampf(delayed_health / maxf(max_health, 1.0), 0.0, 1.0)
	var core := Color("565c66") if fallen else CrystalStyle.BOSS_BRONZE_CORE
	var edge := Color("31363d") if fallen else CrystalStyle.BOSS_BRONZE_EDGE
	CrystalStyle.sync_groove(
		_bar_groove,
		bar_rect,
		hp_frac,
		maxf(trail_frac, hp_frac),
		0.0 if fallen else 0.08,
		core,
		edge
	)


func _draw() -> void:
	_sync_visuals()
	var header_h := minf(34.0, size.y * 0.50)

	# Restrained matte mineral diamond marker on left of Boss header
	var marker_col := Color("626873") if fallen else CrystalStyle.BOSS_BRONZE_CORE
	CrystalStyle.draw_faceted_diamond(
		self, Vector2(20.0, header_h * 0.55), 5.0, 5.0,
		marker_col, marker_col.lerp(CrystalStyle.TEXT_PRIMARY, 0.35)
	)

	var title_font := EditorialStyle.font_sans(800, 2)
	var mono_font := EditorialStyle.font_mono(700, 1)
	CrystalStyle.draw_engraved_text(
		self, title_font, Vector2(32.0, header_h - 8.0),
		"BOSS", 16, CrystalStyle.TEXT_PRIMARY if not fallen else CrystalStyle.TEXT_MUTED,
		CrystalStyle.TEXT_SHADOW, CrystalStyle.TEXT_ETCH_HI, HORIZONTAL_ALIGNMENT_LEFT, -1.0, true
	)
	CrystalStyle.draw_engraved_text(
		self, mono_font, Vector2(size.x - 216.0, header_h - 8.0),
		health_text, 15, CrystalStyle.TEXT_PRIMARY if not fallen else CrystalStyle.TEXT_MUTED,
		CrystalStyle.TEXT_SHADOW, CrystalStyle.TEXT_ETCH_HI, HORIZONTAL_ALIGNMENT_RIGHT, 200.0
	)
