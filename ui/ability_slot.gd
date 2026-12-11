class_name AbilitySlot
extends Control
## Compact V3 honed matte obsidian carved crystal status cell (no key labels).
## Hidden whenever the ability is locked or ready/idle; surfaces only while
## actively charging/holding stacks/active or cooling down.

enum Mode { SHIELD, MELEE, MAGAZINE, RESONANCE }
enum DisplayState {
	HIDDEN_LOCKED,
	HIDDEN_IDLE,
	ACTIVE_CHARGING,
	COOLING,
}

const COMPACT_SIZE := Vector2(46.0, 46.0)
const DOT_RADIUS := 2.0
const BASE_PULSE_ACCENT := Color("9fb0c4")
const BASE_PULSE_ICON := preload("res://assets/ui/abilities/mind_pulse.svg")

@export var mode := Mode.SHIELD
## Shield, magazine, or resonance silhouette; melee takes its icon from MeleeData.
@export var icon: Texture2D
@export var sin_kind := CrystalStyle.SinKind.SLOTH

var player: Player
var display_state := DisplayState.HIDDEN_LOCKED
var locked := false
var slot_ready := true
var active := false
var cooling := false
var cooldown_fraction := 0.0
var cooldown_seconds := 0.0
var parry_flash := false
var stored_rounds := 0
var stored_capacity := 0
var stored_visible := false
var count_text := ""
var current_icon: Texture2D
var shield_counter_mode := false
var shield_charge_fraction := 0.0
var shield_active_fraction := 0.0
var pulse_mode := false
var accent_color := HudStyle.ACCENT

var _pulse := 0.0
var _slab: ColorRect
var _well_groove: ColorRect
var _mini_bar: ColorRect


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = COMPACT_SIZE
	_ensure_visuals()
	visible = should_display()


func setup(owner: Player) -> void:
	player = owner
	advance(0.0)


func should_display() -> bool:
	return display_state == DisplayState.ACTIVE_CHARGING or display_state == DisplayState.COOLING


func has_key_label() -> bool:
	return false


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_pulse += delta
	if player != null:
		match mode:
			Mode.SHIELD:
				_sync_shield()
			Mode.MELEE:
				_sync_melee()
			Mode.MAGAZINE:
				_sync_magazine()
			Mode.RESONANCE:
				_sync_resonance()
	display_state = _compute_display_state()
	var next_visible := should_display()
	if visible != next_visible:
		visible = next_visible
	var parent_node := get_parent()
	if parent_node is AbilityStatusTray:
		(parent_node as AbilityStatusTray).sync_visibility()
	if next_visible:
		_sync_visuals()
		queue_redraw()


func _compute_display_state() -> DisplayState:
	match mode:
		Mode.SHIELD:
			if locked:
				return DisplayState.HIDDEN_LOCKED
			if active:
				return DisplayState.ACTIVE_CHARGING
			if cooling:
				return DisplayState.COOLING
			return DisplayState.HIDDEN_IDLE
		Mode.MELEE:
			if stored_capacity <= 0 and not parry_flash:
				return DisplayState.HIDDEN_LOCKED
			if parry_flash or stored_rounds > 0:
				return DisplayState.ACTIVE_CHARGING
			return DisplayState.HIDDEN_IDLE
		Mode.MAGAZINE:
			if pulse_mode:
				return DisplayState.COOLING if cooling else DisplayState.HIDDEN_IDLE
			if locked:
				return DisplayState.HIDDEN_LOCKED
			if slot_ready:
				return DisplayState.ACTIVE_CHARGING
			return DisplayState.HIDDEN_IDLE
		Mode.RESONANCE:
			if locked:
				return DisplayState.HIDDEN_LOCKED
			if cooling:
				return DisplayState.COOLING
			return DisplayState.HIDDEN_IDLE
	return DisplayState.HIDDEN_IDLE


func _sync_shield() -> void:
	var shield := player.shield
	locked = shield == null or not shield.is_unlocked()
	active = not locked and shield.is_active()
	cooling = not locked and not active and shield.cooldown_remaining > 0.001
	slot_ready = not locked and not active and not cooling
	cooldown_seconds = shield.cooldown_remaining if not locked else 0.0
	cooldown_fraction = 0.0
	if cooling:
		cooldown_fraction = clampf(shield.cooldown_remaining / maxf(shield.cooldown_duration(), 0.01), 0.0, 1.0)
	current_icon = icon
	shield_counter_mode = not locked and shield.is_counter_mode()
	shield_charge_fraction = shield.charge_fraction() if shield_counter_mode and active else 0.0
	if active and not shield_counter_mode:
		var dur := maxf(player.stats.get_value(Stats.SHIELD_DURATION), 0.01)
		shield_active_fraction = clampf(shield.active_remaining / dur, 0.0, 1.0)
	else:
		shield_active_fraction = 0.0
	count_text = "%d/%d" % [floori(shield.absorbed_damage()), roundi(shield.capacity())] \
		if shield_counter_mode and active else ""
	pulse_mode = false
	accent_color = CrystalStyle.COUNTER_BRONZE_CORE if shield_counter_mode else CrystalStyle.SHIELD_STEEL_CORE
	parry_flash = false
	stored_visible = false
	stored_capacity = 0
	stored_rounds = 0


func _sync_melee() -> void:
	var melee := player.melee.current() if player.melee != null else null
	current_icon = melee.icon if melee != null else icon
	locked = false
	slot_ready = true
	active = false
	cooling = false
	cooldown_fraction = 0.0
	cooldown_seconds = 0.0
	shield_counter_mode = false
	shield_charge_fraction = 0.0
	shield_active_fraction = 0.0
	pulse_mode = false
	accent_color = CrystalStyle.MUTED_BRONZE_LIGHT
	parry_flash = player.combat_traits != null and player.combat_traits.parry_remaining > 0.0
	stored_capacity = player.combat_traits.capacity() if player.combat_traits != null else 0
	stored_rounds = player.combat_traits.stored_rounds if player.combat_traits != null else 0
	stored_visible = stored_capacity > 0
	count_text = ""


func _sync_magazine() -> void:
	shield_counter_mode = false
	shield_charge_fraction = 0.0
	shield_active_fraction = 0.0
	parry_flash = false
	stored_visible = false
	stored_capacity = 0
	stored_rounds = 0
	if player.boons != null and player.boons.is_pulse_locked():
		pulse_mode = false
		accent_color = HudStyle.ACCENT
		current_icon = icon
		locked = true
		active = false
		cooling = false
		cooldown_seconds = 0.0
		cooldown_fraction = 0.0
		slot_ready = false
		count_text = ""
		return
	var pulse_card: BoonData = player.boons.pulse_card() if player.boons != null else null
	if pulse_card != null:
		pulse_mode = true
		accent_color = BoonIdentity.accent(pulse_card)
		current_icon = BoonIdentity.icon(pulse_card)
		locked = false
		active = false
		cooldown_seconds = maxf(player.boons.pulse_cooldown_remaining, 0.0)
		var max_cd := player.boons.pulse_cooldown_duration if player.boons.pulse_cooldown_duration > 0.0 else player.boons.pulse_cooldown_max()
		cooling = cooldown_seconds > 0.001
		cooldown_fraction = clampf(cooldown_seconds / maxf(max_cd, 0.1), 0.0, 1.0) if cooling else 0.0
		slot_ready = not cooling and not player.health.is_dead()
		count_text = ""
		return
	var aspect_beh: WeaponAspectBehaviors = player.weapon.aspect_behaviors \
		if (player.weapon != null and is_instance_valid(player.weapon.aspect_behaviors)) else null
	if aspect_beh != null and aspect_beh.aspect_id == "laser_refractor":
		pulse_mode = true
		accent_color = CrystalStyle.sin_accent(CrystalStyle.SinKind.SORROW)
		current_icon = icon
		locked = false
		active = false
		cooldown_seconds = maxf(aspect_beh.standalone_pulse_cooldown, 0.0)
		var cd_scale := clampf(player.stats.get_value(Stats.PULSE_COOLDOWN_SCALE), 0.25, 2.0) \
			if player.stats != null else 1.0
		var max_cd := maxf(0.1, WeaponAspectBehaviors.TOWER_STANDALONE_COOLDOWN * cd_scale)
		cooling = cooldown_seconds > 0.001
		cooldown_fraction = clampf(cooldown_seconds / max_cd, 0.0, 1.0) if cooling else 0.0
		slot_ready = not cooling and not player.health.is_dead()
		count_text = ""
		return
	if player.stats.get_value(Stats.RELOAD_BLAST_DAMAGE) > 0.0:
		pulse_mode = false
		accent_color = HudStyle.ACCENT
		locked = false
		slot_ready = player.combat_traits.has_reload_charge() and not player.health.is_dead()
		count_text = "1/1" if slot_ready else "0/1"
		current_icon = icon
		active = false
		cooling = false
		cooldown_fraction = 0.0
		cooldown_seconds = 0.0
		return
	if player.boons != null:
		pulse_mode = true
		accent_color = BASE_PULSE_ACCENT
		current_icon = icon if icon != null else BASE_PULSE_ICON
		locked = false
		active = false
		cooldown_seconds = maxf(player.boons.pulse_cooldown_remaining, 0.0)
		var base_max_cd := player.boons.pulse_cooldown_duration if player.boons.pulse_cooldown_duration > 0.0 else player.boons.pulse_cooldown_max()
		cooling = cooldown_seconds > 0.001
		cooldown_fraction = clampf(cooldown_seconds / maxf(base_max_cd, 0.1), 0.0, 1.0) if cooling else 0.0
		slot_ready = not cooling and not player.health.is_dead()
		count_text = ""
		return
	pulse_mode = false
	accent_color = HudStyle.ACCENT
	locked = true
	slot_ready = false
	count_text = ""
	current_icon = icon
	active = false
	cooling = false
	cooldown_fraction = 0.0
	cooldown_seconds = 0.0


func _sync_resonance() -> void:
	var pal := CrystalStyle.sin_data(sin_kind)
	accent_color = pal["core"]
	current_icon = icon
	var has_res := player.fragments != null and player.fragments.has_shard(PsycheFragments.SLOTH)
	locked = not has_res
	active = false
	cooldown_seconds = maxf(player.fragments.resonance_cooldown, 0.0) if has_res else 0.0
	cooling = has_res and cooldown_seconds > 0.001
	cooldown_fraction = clampf(cooldown_seconds / maxf(PsycheFragments.RESONANCE_COOLDOWN, 0.1), 0.0, 1.0) if cooling else 0.0
	slot_ready = has_res and not cooling and not player.health.is_dead()
	shield_counter_mode = false
	shield_charge_fraction = 0.0
	shield_active_fraction = 0.0
	pulse_mode = false
	count_text = ""
	parry_flash = false
	stored_visible = false
	stored_capacity = 0
	stored_rounds = 0


func _ensure_visuals() -> void:
	if not is_inside_tree():
		return
	var box_w := maxf(size.x, COMPACT_SIZE.x)
	var box_h := maxf(size.y, COMPACT_SIZE.y)
	if not is_instance_valid(_slab):
		_slab = CrystalStyle.attach_crystal_slab(self, {
			"cuts": Vector4(6.0, 2.0, 6.0, 2.0),
			"bevel_width": 3.0,
			"shadow_pad": 8.0,
			"accent": accent_color,
			"crack_seed": 4.1 + float(mode) * 1.7,
			"inner_groove_alpha": 0.28,
		})
	if not is_instance_valid(_well_groove):
		_well_groove = CrystalStyle.create_crystal_groove(
			self,
			Rect2(4.5, 4.5, maxf(box_w - 9.0, 16.0), maxf(box_h - 9.0, 16.0)),
			Vector4(3.0, 1.5, 3.0, 1.5),
			1.8,
			0.0,
			0.0,
			0.0,
			CrystalStyle.MUTED_BRONZE,
			CrystalStyle.MUTED_BRONZE.darkened(0.45),
			CrystalStyle.MUTED_BRONZE,
			CrystalStyle.MUTED_SLATE_LIP,
			0.0,
			0.0,
			0.0,
			0.06,
			true
		)
	if not is_instance_valid(_mini_bar):
		_mini_bar = CrystalStyle.create_crystal_groove(
			self,
			Rect2(5.5, maxf(box_h - 7.5, 10.0), maxf(box_w - 11.0, 14.0), 4.0),
			Vector4(1.5, 1.0, 1.5, 1.0),
			1.2,
			1.0,
			0.0,
			0.0,
			CrystalStyle.MUTED_BRONZE_LIGHT,
			CrystalStyle.MUTED_BRONZE.darkened(0.45),
			CrystalStyle.MUTED_BRONZE,
			CrystalStyle.MUTED_SLATE_LIP,
			2.0,
			0.0,
			0.0,
			0.05,
			true
		)
		_mini_bar.visible = false


func _sync_visuals() -> void:
	_ensure_visuals()
	if not is_instance_valid(_slab):
		return
	var box := Rect2(0.0, 0.0, maxf(size.x, COMPACT_SIZE.x), maxf(size.y, COMPACT_SIZE.y))
	var slot_accent := accent_color if (pulse_mode or mode == Mode.RESONANCE or mode == Mode.SHIELD) else CrystalStyle.MUTED_BRONZE
	var hi := 0.0
	var dim := 0.0
	if parry_flash:
		hi = 0.40 + 0.25 * sin(_pulse * 18.0)
	elif active or (mode == Mode.MAGAZINE and not pulse_mode and slot_ready):
		hi = 0.30
	elif cooling:
		dim = 0.36

	CrystalStyle.sync_slab_rect(_slab, box)
	CrystalStyle.update_slab_state(_slab, hi, dim, slot_accent)

	var well_rect := box.grow(-4.5)
	if well_rect.size.x > 6.0 and well_rect.size.y > 6.0:
		CrystalStyle.sync_groove(
			_well_groove,
			well_rect,
			0.0,
			0.0,
			0.22 if (active or parry_flash) else 0.08,
			Color(-1, -1, -1, -1),
			Color(-1, -1, -1, -1),
			slot_accent if (active or parry_flash) else CrystalStyle.MUTED_SLATE_LIP,
			0.0
		)

	var show_mini := false
	var mini_frac := 0.0
	var mini_core := slot_accent
	if cooling:
		show_mini = true
		mini_frac = clampf(1.0 - cooldown_fraction, 0.0, 1.0)
		mini_core = CrystalStyle.SHIELD_STEEL_CORE if mode == Mode.SHIELD else slot_accent
	elif mode == Mode.SHIELD and active and not shield_counter_mode:
		show_mini = true
		mini_frac = clampf(shield_active_fraction, 0.0, 1.0)
		mini_core = CrystalStyle.SHIELD_STEEL_CORE

	_mini_bar.visible = show_mini
	if show_mini:
		var bar_rect := Rect2(box.position.x + 5.5, box.end.y - 7.5, maxf(box.size.x - 11.0, 12.0), 4.0)
		CrystalStyle.sync_groove(
			_mini_bar, bar_rect, mini_frac, mini_frac, 0.14 if active else 0.05,
			mini_core, mini_core.darkened(0.45)
		)


func _draw() -> void:
	if not should_display():
		return
	_sync_visuals()
	var box := Rect2(0.0, 0.0, maxf(size.x, COMPACT_SIZE.x), maxf(size.y, COMPACT_SIZE.y))
	var slot_accent := accent_color if (pulse_mode or mode == Mode.RESONANCE or mode == Mode.SHIELD) else CrystalStyle.MUTED_BRONZE_LIGHT

	if parry_flash:
		var flash := 0.42 + 0.30 * sin(_pulse * 18.0)
		HudStyle.draw_glow(self, box, Color(0.84, 0.88, 0.94, flash), 6.0)
	elif active:
		HudStyle.draw_glow(self, box, slot_accent, 6.0)

	var tint := slot_accent.lerp(CrystalStyle.TEXT_PRIMARY, 0.45) if (pulse_mode or mode == Mode.RESONANCE) else CrystalStyle.TEXT_PRIMARY
	if cooling:
		tint = Color(tint.r, tint.g, tint.b, 0.56)
	var icon_rect := box.grow(-9.5)
	if not count_text.is_empty() or stored_visible:
		icon_rect.position.y -= 2.5
		icon_rect.size.y = maxf(icon_rect.size.y - 5.0, 14.0)
	elif _mini_bar != null and _mini_bar.visible:
		icon_rect.position.y -= 1.5
		icon_rect.size.y = maxf(icon_rect.size.y - 3.0, 16.0)
	if current_icon != null:
		HudStyle.draw_icon(self, current_icon, icon_rect, tint)

	if mode == Mode.SHIELD and shield_counter_mode and active:
		var center := box.get_center() - Vector2(0.0, 3.0)
		var radius := minf(box.size.x, box.size.y) * 0.34
		draw_arc(center, radius, -PI * 0.5, PI * 1.5, 36, Color(CrystalStyle.MUTED_SLATE_LIP, 0.38), 2.0, true)
		if shield_charge_fraction > 0.0:
			draw_arc(center, radius, -PI * 0.5, -PI * 0.5 + TAU * shield_charge_fraction,
				36, CrystalStyle.MUTED_BRONZE_LIGHT, 2.4, true)

	if cooling:
		_draw_cooldown(box.get_center() - Vector2(0.0, 1.5), minf(box.size.x, box.size.y) * 0.36)
	if stored_visible:
		_draw_rounds(box)
	if not count_text.is_empty():
		var mono := EditorialStyle.font_mono(700)
		HudStyle.draw_text_centered(self, mono, box.get_center().x,
			box.end.y - 5.0, count_text, 10, CrystalStyle.TEXT_PRIMARY)


func _draw_cooldown(center: Vector2, radius: float) -> void:
	var points := PackedVector2Array([center])
	var steps := 32
	for i in steps + 1:
		var angle := -PI * 0.5 + TAU * cooldown_fraction * float(i) / float(steps)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	draw_colored_polygon(points, Color(0.012, 0.015, 0.022, 0.72))
	HudStyle.draw_text_centered(self, EditorialStyle.font_mono(800), center.x, center.y + 5.0,
		"%d" % ceili(cooldown_seconds), 14, CrystalStyle.TEXT_PRIMARY)


func _draw_rounds(box: Rect2) -> void:
	var spacing := 6.5
	var total := float(stored_capacity) * spacing
	var start := box.get_center().x - total * 0.5 + spacing * 0.5
	var y := box.end.y - 7.0
	for i in stored_capacity:
		var point := Vector2(start + float(i) * spacing, y)
		if i < stored_rounds:
			CrystalStyle.draw_faceted_diamond(
				self, point, DOT_RADIUS, DOT_RADIUS,
				CrystalStyle.MUTED_BRONZE_LIGHT, CrystalStyle.TEXT_PRIMARY
			)
		else:
			draw_arc(point, DOT_RADIUS * 0.85, 0.0, TAU, 10, Color(CrystalStyle.DIVIDER_SLATE, 0.65), 1.0, true)
