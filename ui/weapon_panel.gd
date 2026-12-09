class_name WeaponPanel
extends Control
## Legacy zone weapon readout upgraded to V3 honed matte obsidian crystal slab:
## Engraved ammo counter, weapon title, continuous recessed reassembly groove,
## and Gatling thermostat / overheat or Laser thermal core sync.

const AMMO_POS := Vector2(18.0, 44.0)
const AMMO_FONT := 36
const AMMO_WIDTH := 178.0
const RELOAD_BAR := Rect2(18.0, 78.0, 178.0, 10.0)
const LOW_AMMO_SHARE := 0.25

var weapon: Weapon
var ammo_text := ""
var ammo_low := false
var ammo_color := HudStyle.TEXT
var gun_name := ""
var reload_visible := false
var reload_fraction := 0.0

var _name_label: Label
var _slab: ColorRect
var _progress_groove: ColorRect
var _thermal_frac := 0.0
var _thermal_visible := false
var _thermal_warning := 0.0
var _thermostat_in_zone := false
var _overheated := false
var _is_thermostat_aspect := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_visuals()
	_name_label = Label.new()
	_name_label.position = Vector2(18.0, 52.0)
	_name_label.size = Vector2(AMMO_WIDTH, 22.0)
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label.clip_text = true
	_name_label.add_theme_font_override("font", EditorialStyle.font_sans(600))
	_name_label.add_theme_font_size_override("font_size", 13)
	_name_label.add_theme_color_override("font_color", CrystalStyle.TEXT_SECONDARY)
	_name_label.add_theme_color_override("font_shadow_color", CrystalStyle.TEXT_SHADOW)
	_name_label.add_theme_constant_override("shadow_offset_x", 1)
	_name_label.add_theme_constant_override("shadow_offset_y", 2)
	add_child(_name_label)


func setup(gun: Weapon) -> void:
	weapon = gun
	advance(0.0)


func _process(_delta: float) -> void:
	_sync()
	queue_redraw()


func advance(_delta: float) -> void:
	_sync()
	queue_redraw()


func _ensure_visuals() -> void:
	if not is_inside_tree():
		return
	if not is_instance_valid(_slab):
		_slab = CrystalStyle.attach_crystal_slab(self, {
			"cuts": Vector4(4.0, 12.0, 4.0, 12.0),
			"bevel_width": 4.8,
			"shadow_pad": 14.0,
			"accent": CrystalStyle.MUTED_BRONZE,
			"crack_seed": 6.4,
			"inner_groove_alpha": 0.34,
		})
	if not is_instance_valid(_progress_groove):
		_progress_groove = CrystalStyle.create_crystal_groove(
			self,
			RELOAD_BAR,
			Vector4(3.0, 1.5, 3.0, 1.5),
			2.2,
			1.0,
			0.0,
			0.0,
			CrystalStyle.MUTED_BRONZE_LIGHT,
			CrystalStyle.MUTED_BRONZE.darkened(0.45),
			CrystalStyle.MUTED_BRONZE,
			CrystalStyle.MUTED_SLATE_LIP,
			4.5,
			0.0,
			0.0,
			0.06,
			true
		)
		_progress_groove.visible = false


func _sync() -> void:
	if weapon == null or weapon.data == null:
		return
	ammo_text = "%d / %d" % [weapon.ammo, weapon.magazine_capacity()]
	ammo_low = weapon.ammo <= int(weapon.magazine_capacity() * LOW_AMMO_SHARE)
	ammo_color = HudStyle.WARNING if ammo_low else HudStyle.TEXT
	gun_name = weapon.data.display_name
	reload_visible = weapon.is_reloading()
	reload_fraction = weapon.reload_progress()
	if is_instance_valid(_name_label):
		_name_label.text = gun_name

	_overheated = weapon.is_overheated()
	var wid: StringName = weapon.data.weapon_id
	var snap: Dictionary = weapon.get_aspect_state()
	_is_thermostat_aspect = str(snap.get("aspect_id", "")) == "gatling_thermostat"
	_thermostat_in_zone = bool(snap.get("thermostat_in_zone", false))
	_thermal_warning = 0.0
	var is_beam := wid == &"laser" or weapon.data.is_beam
	if is_beam:
		_thermal_visible = true
		_thermal_frac = clampf(weapon.get_beam_heat(), 0.0, 1.0)
		_thermal_warning = clampf(weapon.get_beam_overheat_pressure(), 0.0, 1.0)
	elif wid == &"gatling" or weapon.overheat_heat > 0.001 or _overheated:
		_thermal_visible = true
		_thermal_frac = clampf(weapon.overheat_heat, 0.0, 1.0)
	else:
		_thermal_visible = false
		_thermal_frac = 0.0
	if is_instance_valid(_name_label):
		if _overheated:
			_name_label.text = "过热冷却"
			_name_label.add_theme_color_override("font_color", Color("d96b6f"))
		elif _thermal_visible and _thermal_warning > 0.01:
			_name_label.text = "%s · 高温预警" % gun_name
			_name_label.add_theme_color_override("font_color", Color("e09158").lerp(Color("d96b6f"), _thermal_warning))
		else:
			_name_label.text = gun_name
			_name_label.add_theme_color_override("font_color", CrystalStyle.TEXT_SECONDARY)
	_sync_visuals()


func _sync_visuals() -> void:
	_ensure_visuals()
	if not is_instance_valid(_slab):
		return
	CrystalStyle.sync_slab_rect(_slab, Rect2(Vector2.ZERO, size))
	var show_bar := reload_visible or _thermal_visible
	_progress_groove.visible = show_bar
	if show_bar:
		var bar_w := maxf(size.x - 36.0, 48.0)
		var bar_rect := Rect2(18.0, size.y - 20.0, bar_w, 10.0)
		if reload_visible:
			var frac := clampf(reload_fraction, 0.0, 1.0)
			CrystalStyle.sync_groove(
				_progress_groove, bar_rect, frac, frac, 0.14,
				CrystalStyle.MUTED_BRONZE_LIGHT, CrystalStyle.MUTED_BRONZE.darkened(0.45)
			)
		else:
			var core := CrystalStyle.THERMAL_COOL_CORE
			var edge := CrystalStyle.THERMAL_COOL_EDGE
			var glow := 0.04
			if _overheated:
				core = CrystalStyle.THERMAL_HOT_CORE
				edge = CrystalStyle.THERMAL_HOT_EDGE
				glow = 0.26
			elif _thermal_warning > 0.01:
				var w_mix := clampf(0.35 + _thermal_warning * 0.65, 0.0, 1.0)
				core = CrystalStyle.THERMAL_SWEET_CORE.lerp(CrystalStyle.THERMAL_HOT_CORE, w_mix)
				edge = CrystalStyle.THERMAL_SWEET_EDGE.lerp(CrystalStyle.THERMAL_HOT_EDGE, w_mix)
				glow = lerpf(0.10, 0.24, _thermal_warning)
			elif _thermostat_in_zone:
				core = CrystalStyle.THERMAL_SWEET_CORE
				edge = CrystalStyle.THERMAL_SWEET_EDGE
				glow = 0.26
			CrystalStyle.sync_groove(
				_progress_groove, bar_rect, _thermal_frac, _thermal_frac, glow, core, edge
			)


func _draw() -> void:
	_sync_visuals()
	var font := EditorialStyle.font_mono(800)
	CrystalStyle.draw_engraved_text(
		self, font, AMMO_POS, ammo_text, AMMO_FONT, ammo_color,
		CrystalStyle.TEXT_SHADOW, CrystalStyle.TEXT_ETCH_HI, HORIZONTAL_ALIGNMENT_LEFT, -1.0, true
	)
	# Subtle thermostat zone bracket when Gatling thermostat aspect is active
	if _thermal_visible and not reload_visible and _is_thermostat_aspect:
		var bar_w := maxf(size.x - 36.0, 48.0)
		var bar_y := size.y - 20.0
		var z0 := 18.0 + bar_w * 0.45
		var z1 := 18.0 + bar_w * 0.75
		var bracket_col := CrystalStyle.MUTED_BRONZE_LIGHT if _thermostat_in_zone else CrystalStyle.DIVIDER_SLATE
		draw_line(Vector2(z0, bar_y - 2.0), Vector2(z1, bar_y - 2.0), bracket_col, 1.5, true)
		draw_line(Vector2(z0, bar_y - 2.0), Vector2(z0, bar_y + 11.0), bracket_col, 1.2, true)
		draw_line(Vector2(z1, bar_y - 2.0), Vector2(z1, bar_y + 11.0), bracket_col, 1.2, true)
