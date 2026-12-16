class_name EditorialWeaponPanel
extends Control
## Bottom-right Hades-style frameless FPS weapon & ammo readout (zero black box):
## - Bold black-outlined ammo ratio ("06 / 08") floating cleanly over the 3D scene.
## - Compact obsidian-framed bullet pips (<=10 rounds) or slender continuous bar (>10).
## - Conditional reassembly / Gatling thermostat / Laser thermal core bar.
## - Minimal right-aligned weapon identity / thermal status tag.

const LOW_AMMO_SHARE := 0.25
const MAX_CHAMBER_SLOTS := 10
const BAR_FRAME_OUTER := Color(0.014, 0.017, 0.024, 0.94)
const AMMO_PIP_CORE := Color("e2dbc9")
const AMMO_PIP_EDGE := Color("9a8a6c")

var weapon: Weapon
var ammo := 0
var capacity := 8
var ammo_low := false
var reloading := false
var reload_fraction := 0.0
var gun_name := "黑晶手枪"

var _thermal_visible := false
var _thermal_frac := 0.0
var _thermal_warning := 0.0
var _overheated := false
var _is_thermostat_aspect := false
var _thermostat_in_zone := false
var _weapon_id: StringName = &"pistol"

var _chamber_grooves: Array[ColorRect] = []
var _continuous_ammo_groove: ColorRect
var _sub_bar_groove: ColorRect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	_ensure_visuals()


func setup(gun: Weapon) -> void:
	weapon = gun
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sync()
	queue_redraw()


func _process(_delta: float) -> void:
	_sync()
	queue_redraw()


func _ensure_visuals() -> void:
	if not is_inside_tree():
		return
	if not is_instance_valid(_continuous_ammo_groove):
		_continuous_ammo_groove = CrystalStyle.create_crystal_groove(
			self,
			Rect2(44.0, 42.0, 196.0, 7.0),
			Vector4(2.5, 1.5, 2.5, 1.5),
			1.8,
			1.0,
			1.0,
			1.0,
			CrystalStyle.AMMO_STONE_CORE,
			CrystalStyle.AMMO_STONE_EDGE,
			CrystalStyle.AMMO_STONE_CORE,
			CrystalStyle.MUTED_SLATE_LIP,
			4.5,
			0.0,
			0.0,
			0.06,
			true
		)
		_continuous_ammo_groove.visible = false
	if not is_instance_valid(_sub_bar_groove):
		_sub_bar_groove = CrystalStyle.create_crystal_groove(
			self,
			Rect2(44.0, 52.0, 196.0, 6.0),
			Vector4(2.0, 1.2, 2.0, 1.2),
			1.6,
			1.0,
			0.0,
			0.0,
			CrystalStyle.MUTED_BRONZE_LIGHT,
			CrystalStyle.MUTED_BRONZE.darkened(0.45),
			CrystalStyle.MUTED_BRONZE,
			CrystalStyle.MUTED_SLATE_LIP,
			4.0,
			0.0,
			0.0,
			0.06,
			true
		)
		_sub_bar_groove.visible = false


func _ensure_chamber_grooves(count: int) -> void:
	if not is_inside_tree():
		return
	var target := clampi(count, 0, MAX_CHAMBER_SLOTS)
	while _chamber_grooves.size() < target:
		var g := CrystalStyle.create_crystal_groove(
			self,
			Rect2(44.0, 40.0, 12.0, 9.0),
			Vector4(1.8, 1.8, 1.8, 1.8),
			1.5,
			1.0,
			1.0,
			1.0,
			CrystalStyle.AMMO_STONE_CORE,
			CrystalStyle.AMMO_STONE_EDGE,
			CrystalStyle.AMMO_STONE_CORE,
			CrystalStyle.MUTED_SLATE_LIP,
			3.0,
			0.0,
			0.0,
			0.06,
			true
		)
		_chamber_grooves.append(g)
	for i in _chamber_grooves.size():
		if is_instance_valid(_chamber_grooves[i]):
			_chamber_grooves[i].visible = i < target


func _sync() -> void:
	if weapon == null or weapon.data == null:
		return
	ammo = weapon.ammo
	capacity = maxi(weapon.magazine_capacity(), 1)
	ammo_low = ammo <= maxi(1, int(ceilf(float(capacity) * LOW_AMMO_SHARE))) and ammo < capacity
	reloading = weapon.is_reloading()
	reload_fraction = weapon.reload_progress()
	gun_name = weapon.data.display_name
	_weapon_id = weapon.data.weapon_id
	_overheated = weapon.is_overheated()
	var snap: Dictionary = weapon.get_aspect_state()
	_is_thermostat_aspect = str(snap.get("aspect_id", "")) == "gatling_thermostat"
	_thermostat_in_zone = bool(snap.get("thermostat_in_zone", false))
	_thermal_warning = 0.0
	var is_beam := _weapon_id == &"laser" or weapon.data.is_beam
	if is_beam:
		_thermal_visible = true
		_thermal_frac = clampf(weapon.get_beam_heat(), 0.0, 1.0)
		_thermal_warning = clampf(weapon.get_beam_overheat_pressure(), 0.0, 1.0)
	elif _weapon_id == &"gatling" or _is_thermostat_aspect:
		var heat := clampf(weapon.get_gatling_heat(), 0.0, 1.0)
		_thermal_visible = _is_thermostat_aspect or _overheated or heat > 0.02
		_thermal_frac = heat
		if _overheated:
			_thermal_warning = 1.0
	else:
		_thermal_visible = false
		_thermal_frac = 0.0


func _bar_bounds() -> Dictionary:
	var w := maxf(size.x, 220.0)
	var bar_w := minf(192.0, w - 8.0)
	var bar_x := w - bar_w
	return {
		"x": bar_x,
		"w": bar_w,
		"ticks_y": 39.0,
		"sub_y": 51.0,
	}


func _sync_visuals() -> void:
	_ensure_visuals()
	if not is_instance_valid(_continuous_ammo_groove):
		return
	var b := _bar_bounds()
	var bar_x: float = b["x"]
	var bar_w: float = b["w"]
	var ticks_y: float = b["ticks_y"]
	var sub_y: float = b["sub_y"]

	if capacity <= MAX_CHAMBER_SLOTS:
		_continuous_ammo_groove.visible = false
		_ensure_chamber_grooves(capacity)
		var gap := 4.0
		var cell_w := clampf((bar_w - gap * float(capacity - 1)) / float(capacity), 8.0, 26.0)
		var total_w := cell_w * float(capacity) + gap * float(capacity - 1)
		var start_x := (bar_x + bar_w) - total_w
		for i in capacity:
			var filled := i < ammo
			var active_chamber := filled and i == ammo - 1
			var core := CrystalStyle.HP_CRIMSON_CORE if (ammo_low and filled) else AMMO_PIP_CORE
			var edge := CrystalStyle.HP_CRIMSON_EDGE if (ammo_low and filled) else AMMO_PIP_EDGE
			var c_rect := Rect2(start_x + float(i) * (cell_w + gap), ticks_y, cell_w, 8.0)
			CrystalStyle.sync_groove(
				_chamber_grooves[i],
				c_rect,
				1.0 if filled else 0.0,
				1.0 if filled else 0.0,
				0.10 if active_chamber else 0.0,
				core,
				edge,
				CrystalStyle.MUTED_BRONZE if active_chamber else CrystalStyle.MUTED_SLATE_LIP
			)
	else:
		_ensure_chamber_grooves(0)
		_continuous_ammo_groove.visible = true
		var ammo_frac := clampf(float(ammo) / float(maxi(capacity, 1)), 0.0, 1.0)
		var core := CrystalStyle.HP_CRIMSON_CORE if ammo_low else AMMO_PIP_CORE
		var edge := CrystalStyle.HP_CRIMSON_EDGE if ammo_low else AMMO_PIP_EDGE
		CrystalStyle.sync_groove(
			_continuous_ammo_groove,
			Rect2(bar_x, ticks_y, bar_w, 8.0),
			ammo_frac,
			ammo_frac,
			0.06,
			core,
			edge
		)

	var show_sub := reloading or _thermal_visible
	_sub_bar_groove.visible = show_sub
	if show_sub:
		var bar_rect := Rect2(bar_x, sub_y, bar_w, 6.0)
		if reloading:
			CrystalStyle.sync_groove(
				_sub_bar_groove, bar_rect, reload_fraction, reload_fraction, 0.16,
				CrystalStyle.MUTED_BRONZE_LIGHT, CrystalStyle.MUTED_BRONZE.darkened(0.45)
			)
		else:
			var t_core := CrystalStyle.THERMAL_COOL_CORE
			var t_edge := CrystalStyle.THERMAL_COOL_EDGE
			var t_glow := 0.05
			if _overheated:
				t_core = CrystalStyle.THERMAL_HOT_CORE
				t_edge = CrystalStyle.THERMAL_HOT_EDGE
				t_glow = 0.26
			elif _thermal_warning > 0.01:
				var w_mix := clampf(0.35 + _thermal_warning * 0.65, 0.0, 1.0)
				t_core = CrystalStyle.THERMAL_SWEET_CORE.lerp(CrystalStyle.THERMAL_HOT_CORE, w_mix)
				t_edge = CrystalStyle.THERMAL_SWEET_EDGE.lerp(CrystalStyle.THERMAL_HOT_EDGE, w_mix)
				t_glow = lerpf(0.10, 0.24, _thermal_warning)
			elif _thermostat_in_zone:
				t_core = CrystalStyle.THERMAL_SWEET_CORE
				t_edge = CrystalStyle.THERMAL_SWEET_EDGE
				t_glow = 0.26
			CrystalStyle.sync_groove(
				_sub_bar_groove, bar_rect, _thermal_frac, _thermal_frac, t_glow, t_core, t_edge
			)


func _draw() -> void:
	_sync_visuals()
	var w := maxf(size.x, 220.0)
	var b := _bar_bounds()
	var bar_x: float = b["x"]
	var bar_w: float = b["w"]
	var ticks_y: float = b["ticks_y"]
	var sub_y: float = b["sub_y"]

	# Crisp right-aligned black-outlined ammo readout: "06 / 08"
	var mono_heavy := EditorialStyle.font_mono(800)
	var mono_sub := EditorialStyle.font_mono(700, 1)
	var num_str := "%02d" % ammo
	var cap_str := " / %02d" % capacity
	var num_col := CrystalStyle.MUTED_BRONZE_LIGHT if reloading else (
		Color("f26b70") if ammo_low else Color("f6f4ee"))
	var cap_w := mono_sub.get_string_size(cap_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var num_w := mono_heavy.get_string_size(num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
	var baseline := 31.0
	CrystalStyle.draw_engraved_text(
		self,
		mono_sub,
		Vector2(w - cap_w, baseline),
		cap_str,
		16,
		Color("c6c2b8"),
		CrystalStyle.TEXT_DROP_SHADOW,
		CrystalStyle.TEXT_ETCH_HI,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		true
	)
	CrystalStyle.draw_engraved_text(
		self,
		mono_heavy,
		Vector2(w - cap_w - num_w, baseline),
		num_str,
		34,
		num_col,
		CrystalStyle.TEXT_DROP_SHADOW,
		CrystalStyle.TEXT_ETCH_HI,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1.0,
		true
	)

	# Subtle dark border frame behind ticks/continuous bar (no black card slab)
	if capacity > MAX_CHAMBER_SLOTS:
		draw_rect(Rect2(bar_x, ticks_y, bar_w, 8.0).grow(1.0), BAR_FRAME_OUTER, false, 1.4)

	if reloading or _thermal_visible:
		draw_rect(Rect2(bar_x, sub_y, bar_w, 6.0).grow(1.0), BAR_FRAME_OUTER, false, 1.3)
		if _thermal_visible and not reloading and _is_thermostat_aspect:
			var z0 := bar_x + bar_w * 0.45
			var z1 := bar_x + bar_w * 0.75
			var bracket_col := CrystalStyle.MUTED_BRONZE_LIGHT if _thermostat_in_zone else CrystalStyle.DIVIDER_SLATE
			draw_line(Vector2(z0, sub_y - 2.0), Vector2(z1, sub_y - 2.0), bracket_col, 1.4, true)
			draw_line(Vector2(z0, sub_y - 2.0), Vector2(z0, sub_y + 7.5), bracket_col, 1.2, true)
			draw_line(Vector2(z1, sub_y - 2.0), Vector2(z1, sub_y + 7.5), bracket_col, 1.2, true)

	# Minimal right-aligned outlined weapon identity / reload / thermal tag
	var cn_font := EditorialStyle.font_sans(700)
	var foot_y := (sub_y + 20.0) if (reloading or _thermal_visible) else (ticks_y + 23.0)
	var label_text := gun_name
	var label_col := Color("d6d1c4")
	if reloading:
		label_text = "晶体重组中…"
		label_col = CrystalStyle.MUTED_BRONZE_LIGHT
	elif _overheated:
		label_text = "过热冷却"
		label_col = Color("f26b70")
	elif _thermal_visible and _thermal_warning > 0.01:
		label_text = "%s · 高温预警" % gun_name
		label_col = Color("e89a5c").lerp(Color("f26b70"), _thermal_warning)
	elif _thermal_visible and _is_thermostat_aspect and _thermostat_in_zone:
		label_text = "%s · 恒温" % gun_name
		label_col = CrystalStyle.MUTED_BRONZE_LIGHT
	var lbl_w := cn_font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	CrystalStyle.draw_engraved_text(
		self,
		cn_font,
		Vector2(w - lbl_w, foot_y),
		label_text,
		13,
		label_col
	)
