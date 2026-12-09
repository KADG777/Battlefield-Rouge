class_name EditorialWeaponPanel
extends Control
## Bottom-right V3 honed matte obsidian weapon & ammo crystal slab:
## Precision beveled obsidian slab, recessed mineral ammo chambers (<=10 rounds)
## or continuous frosted magazine groove (>10 rounds / gatling), Gatling thermostat
## sweet-spot / overheat & Laser heat core groove, reassembly progress groove,
## and etched BLADE [V] keycap.

const LOW_AMMO_SHARE := 0.25
const MAX_CHAMBER_SLOTS := 10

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

var _slab: ColorRect
var _chamber_grooves: Array[ColorRect] = []
var _continuous_ammo_groove: ColorRect
var _sub_bar_groove: ColorRect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	if not is_instance_valid(_slab):
		_slab = CrystalStyle.attach_crystal_slab(self, {
			"cuts": Vector4(4.0, 12.0, 4.0, 12.0),
			"bevel_width": 5.0,
			"shadow_pad": 16.0,
			"accent": CrystalStyle.MUTED_BRONZE,
			"crack_seed": 6.4,
			"inner_groove_alpha": 0.34,
		})
	if not is_instance_valid(_continuous_ammo_groove):
		_continuous_ammo_groove = CrystalStyle.create_crystal_groove(
			self,
			Rect2(16.0, 20.0, 110.0, 14.0),
			Vector4(4.0, 2.0, 4.0, 2.0),
			2.6,
			1.0,
			1.0,
			1.0,
			CrystalStyle.AMMO_STONE_CORE,
			CrystalStyle.AMMO_STONE_EDGE,
			CrystalStyle.AMMO_STONE_CORE,
			CrystalStyle.MUTED_SLATE_LIP,
			5.5,
			0.0,
			0.0,
			0.06,
			true
		)
		_continuous_ammo_groove.visible = false
	if not is_instance_valid(_sub_bar_groove):
		_sub_bar_groove = CrystalStyle.create_crystal_groove(
			self,
			Rect2(16.0, 50.0, 248.0, 9.0),
			Vector4(3.0, 1.5, 3.0, 1.5),
			2.0,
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
		_sub_bar_groove.visible = false


func _ensure_chamber_grooves(count: int) -> void:
	if not is_inside_tree():
		return
	var target := clampi(count, 0, MAX_CHAMBER_SLOTS)
	while _chamber_grooves.size() < target:
		var g := CrystalStyle.create_crystal_groove(
			self,
			Rect2(16.0, 16.0, 12.0, 24.0),
			Vector4(2.5, 2.5, 2.5, 2.5),
			1.8,
			1.0,
			1.0,
			1.0,
			CrystalStyle.AMMO_STONE_CORE,
			CrystalStyle.AMMO_STONE_EDGE,
			CrystalStyle.AMMO_STONE_CORE,
			CrystalStyle.MUTED_SLATE_LIP,
			2.0,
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
	if not is_instance_valid(weapon):
		return
	ammo = weapon.ammo
	capacity = maxi(weapon.magazine_capacity(), 1)
	ammo_low = ammo <= int(capacity * LOW_AMMO_SHARE)
	reloading = weapon.is_reloading()
	reload_fraction = clampf(weapon.reload_progress(), 0.0, 1.0)
	if weapon.data != null:
		_weapon_id = weapon.data.weapon_id
		if not weapon.data.display_name.is_empty():
			gun_name = weapon.data.display_name

	_overheated = weapon.is_overheated()
	var snap: Dictionary = weapon.get_aspect_state()
	_is_thermostat_aspect = str(snap.get("aspect_id", "")) == "gatling_thermostat"
	_thermostat_in_zone = bool(snap.get("thermostat_in_zone", false))
	_thermal_warning = 0.0
	var is_beam := _weapon_id == &"laser" or (weapon.data != null and weapon.data.is_beam)
	if is_beam:
		_thermal_visible = true
		_thermal_frac = clampf(weapon.get_beam_heat(), 0.0, 1.0)
		_thermal_warning = clampf(weapon.get_beam_overheat_pressure(), 0.0, 1.0)
	elif _weapon_id == &"gatling" or weapon.overheat_heat > 0.001 or _overheated:
		_thermal_visible = true
		_thermal_frac = clampf(weapon.overheat_heat, 0.0, 1.0)
	else:
		_thermal_visible = false
		_thermal_frac = 0.0
	_sync_visuals()


func _sync_visuals() -> void:
	_ensure_visuals()
	if not is_instance_valid(_slab):
		return
	CrystalStyle.sync_slab_rect(_slab, Rect2(Vector2.ZERO, size))
	var slab_accent := CrystalStyle.HP_CRIMSON_CORE if (_overheated or ammo_low) else (
		CrystalStyle.MUTED_BRONZE.lerp(CrystalStyle.THERMAL_HOT_CORE, _thermal_warning)
		if _thermal_warning > 0.01 else CrystalStyle.MUTED_BRONZE)
	CrystalStyle.update_slab_state(_slab, 0.14 if _thermostat_in_zone else 0.0, 0.0, slab_accent)

	var mono_heavy := EditorialStyle.font_mono(800)
	var mono_sub := EditorialStyle.font_mono(600, 1)
	var num_w := mono_heavy.get_string_size("%02d" % ammo, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
	var cap_w := mono_sub.get_string_size("/%02d" % capacity, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var ticks_left := 16.0
	var ticks_max_w := maxf(size.x - 16.0 - cap_w - num_w - 28.0, 52.0)

	var use_chambers := capacity <= MAX_CHAMBER_SLOTS and _weapon_id != &"gatling" and _weapon_id != &"laser"
	if use_chambers:
		_continuous_ammo_groove.visible = false
		_ensure_chamber_grooves(capacity)
		var gap := 4.5 if capacity <= 8 else 3.0
		var cell_w := clampf((ticks_max_w - gap * float(capacity - 1)) / float(capacity), 7.0, 16.0)
		var cell_h := 24.0
		var top_y := 16.0
		for i in capacity:
			var threshold := float(i + 1) / float(capacity)
			var lit := i < ammo
			var reassem := reloading and reload_fraction >= threshold - 0.0001
			var active_chamber := lit or reassem
			var core := CrystalStyle.MUTED_BRONZE_LIGHT if reassem else (
				CrystalStyle.HP_CRIMSON_CORE if (ammo_low and lit) else CrystalStyle.AMMO_STONE_CORE)
			var edge := CrystalStyle.MUTED_BRONZE.darkened(0.45) if reassem else (
				CrystalStyle.HP_CRIMSON_EDGE if (ammo_low and lit) else CrystalStyle.AMMO_STONE_EDGE)
			var rect := Rect2(ticks_left + float(i) * (cell_w + gap), top_y, cell_w, cell_h)
			CrystalStyle.sync_groove(
				_chamber_grooves[i],
				rect,
				1.0 if active_chamber else 0.0,
				1.0 if active_chamber else 0.0,
				0.10 if active_chamber else 0.0,
				core,
				edge,
				CrystalStyle.MUTED_SLATE_LIP,
				1.0 if active_chamber else 0.0
			)
	else:
		_ensure_chamber_grooves(0)
		_continuous_ammo_groove.visible = true
		var ammo_frac := clampf(float(ammo) / float(maxi(capacity, 1)), 0.0, 1.0)
		var core := CrystalStyle.HP_CRIMSON_CORE if ammo_low else CrystalStyle.AMMO_STONE_CORE
		var edge := CrystalStyle.HP_CRIMSON_EDGE if ammo_low else CrystalStyle.AMMO_STONE_EDGE
		CrystalStyle.sync_groove(
			_continuous_ammo_groove,
			Rect2(ticks_left, 22.0, ticks_max_w, 14.0),
			ammo_frac,
			ammo_frac,
			0.06,
			core,
			edge
		)

	# Sub-bar: crystal reassembly progress OR Gatling thermostat / Laser heat bar
	var show_sub := reloading or _thermal_visible
	_sub_bar_groove.visible = show_sub
	if show_sub:
		var bar_rect := Rect2(16.0, size.y - 36.0, maxf(size.x - 32.0, 48.0), 8.0)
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

	# Right-aligned engraved monospace ammo readout: "06" + "/08"
	var mono_heavy := EditorialStyle.font_mono(800)
	var mono_sub := EditorialStyle.font_mono(600, 1)
	var num_str := "%02d" % ammo
	var cap_str := "/%02d" % capacity
	var num_col := CrystalStyle.MUTED_BRONZE_LIGHT if reloading else (
		Color("d96b6f") if ammo_low else CrystalStyle.TEXT_PRIMARY)
	var cap_w := mono_sub.get_string_size(cap_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var num_w := mono_heavy.get_string_size(num_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
	var right_pad := 16.0
	var baseline := 40.0
	CrystalStyle.draw_engraved_text(
		self, mono_sub, Vector2(size.x - right_pad - cap_w, baseline),
		cap_str, 14, CrystalStyle.TEXT_SECONDARY
	)
	CrystalStyle.draw_engraved_text(
		self, mono_heavy, Vector2(size.x - right_pad - cap_w - num_w - 3.0, baseline),
		num_str, 32, num_col, CrystalStyle.TEXT_SHADOW, CrystalStyle.TEXT_ETCH_HI,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, true
	)

	# Carved V-divider or thermostat sweet-spot bracket above footer
	var sep_y := size.y - 31.0
	if not reloading and not _thermal_visible:
		CrystalStyle.draw_carved_v_divider(self, 16.0, size.x - 16.0, sep_y, CrystalStyle.MUTED_BRONZE, 0.0)
	elif _thermal_visible and not reloading and _is_thermostat_aspect:
		var bar_w := maxf(size.x - 32.0, 48.0)
		var bar_y := size.y - 36.0
		var z0 := 16.0 + bar_w * 0.45
		var z1 := 16.0 + bar_w * 0.75
		var bracket_col := CrystalStyle.MUTED_BRONZE_LIGHT if _thermostat_in_zone else CrystalStyle.DIVIDER_SLATE
		draw_line(Vector2(z0, bar_y - 2.0), Vector2(z1, bar_y - 2.0), bracket_col, 1.4, true)
		draw_line(Vector2(z0, bar_y - 2.0), Vector2(z0, bar_y + 9.0), bracket_col, 1.2, true)
		draw_line(Vector2(z1, bar_y - 2.0), Vector2(z1, bar_y + 9.0), bracket_col, 1.2, true)

	# Footer metadata: weapon identity / thermal state + chamfered BLADE [V] tag
	var cn_font := EditorialStyle.font_sans(600)
	var foot_y := size.y - 11.0
	var left_text := gun_name
	var left_col := CrystalStyle.TEXT_SECONDARY
	if reloading:
		left_text = "晶体重组中…"
		left_col = CrystalStyle.MUTED_BRONZE_LIGHT
	elif _overheated:
		left_text = "过热冷却"
		left_col = Color("d96b6f")
	elif _thermal_visible and _thermal_warning > 0.01:
		left_text = "%s · 高温预警" % gun_name
		left_col = Color("e09158").lerp(Color("d96b6f"), _thermal_warning)
	elif _thermal_visible and _is_thermostat_aspect and _thermostat_in_zone:
		left_text = "%s · 恒温" % gun_name
		left_col = CrystalStyle.MUTED_BRONZE_LIGHT
	CrystalStyle.draw_engraved_text(self, cn_font, Vector2(16.0, foot_y), left_text, 12, left_col)

	var blade_key := KeyHint.of("melee") if InputMap.has_action("melee") else "V"
	var right_text := "BLADE [%s]" % blade_key
	var right_font := EditorialStyle.font_mono(700)
	var right_w := right_font.get_string_size(right_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	var pill_rect := Rect2(size.x - 16.0 - right_w - 10.0, size.y - 23.0, right_w + 10.0, 16.0)
	var pill_pts := CrystalStyle.chamfer_polygon(pill_rect, Vector4(3.0, 1.5, 3.0, 1.5))
	draw_colored_polygon(pill_pts, Color(0.018, 0.021, 0.028, 0.90))
	var pill_loop := pill_pts.duplicate()
	pill_loop.append(pill_pts[0])
	draw_polyline(pill_loop, Color(CrystalStyle.MUTED_BRONZE.r, CrystalStyle.MUTED_BRONZE.g, CrystalStyle.MUTED_BRONZE.b, 0.55), 1.0, true)
	CrystalStyle.draw_engraved_text(
		self, right_font, Vector2(pill_rect.position.x + 5.0, foot_y),
		right_text, 11, CrystalStyle.MUTED_BRONZE_LIGHT
	)
