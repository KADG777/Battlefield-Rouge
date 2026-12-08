class_name AbilitySlot
extends Control
## One V3 honed matte obsidian carved crystal skill slot.
## G is the shield (locked / ready / active / cooling),
## V is melee (current blade, parry rim flash, stored-round faceted pips),
## C is the dangerous magazine or boon pulse (locked / 0/1 / 1/1 / cooling),
## SIGNATURE is an optional 4+1 ultimate slot with a dark-sculpted 3D obsidian shard.

enum Mode { SHIELD, MELEE, MAGAZINE, SIGNATURE }

const KEY_AREA := 28.0
const LOCK_COLOR := Color("767d8a")
const DOT_RADIUS := 2.6

@export var mode := Mode.SHIELD
@export var key_text := "G"
## Shield or magazine silhouette; melee takes its icon from the selected MeleeData.
@export var icon: Texture2D
@export var use_obsidian_shard := false
@export var sin_kind := CrystalStyle.SinKind.SLOTH

var player: Player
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
var pulse_mode := false
var accent_color := HudStyle.ACCENT
var signature_charge := 1.0

var _pulse := 0.0
var _slab: ColorRect
var _well_groove: ColorRect
var _mini_bar: ColorRect
var _shard_handle: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_visuals()


func setup(owner: Player) -> void:
	player = owner
	advance(0.0)


func _process(delta: float) -> void:
	advance(delta)
	if not _shard_handle.is_empty():
		var gem: Node3D = _shard_handle.get("gem")
		if is_instance_valid(gem):
			gem.rotate_y(delta * 0.42)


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
			Mode.SIGNATURE:
				_sync_signature()
	_sync_visuals()
	queue_redraw()


func _sync_shield() -> void:
	var shield := player.shield
	locked = not shield.is_unlocked()
	active = not locked and shield.is_active()
	cooling = not locked and not active and shield.cooldown_remaining > 0.0
	slot_ready = not locked and not active and not cooling
	cooldown_seconds = shield.cooldown_remaining
	cooldown_fraction = 0.0
	if cooling:
		cooldown_fraction = clampf(shield.cooldown_remaining / shield.cooldown_duration(), 0.0, 1.0)
	current_icon = icon
	shield_counter_mode = not locked and shield.is_counter_mode()
	shield_charge_fraction = shield.charge_fraction() if shield_counter_mode and active else 0.0
	count_text = "%d/%d" % [floori(shield.absorbed_damage()), roundi(shield.capacity())] \
		if shield_counter_mode and not cooling else ""
	parry_flash = false
	stored_visible = false
	stored_capacity = 0
	stored_rounds = 0


func _sync_melee() -> void:
	var melee := player.melee.current()
	current_icon = melee.icon if melee != null else null
	locked = false
	slot_ready = true
	active = false
	cooling = false
	cooldown_fraction = 0.0
	cooldown_seconds = 0.0
	parry_flash = player.combat_traits.parry_remaining > 0.0
	stored_capacity = player.combat_traits.capacity()
	stored_rounds = player.combat_traits.stored_rounds
	stored_visible = stored_capacity > 0
	count_text = ""


func _sync_magazine() -> void:
	var pulse_card: BoonData = player.boons.pulse_card() if player.boons != null else null
	if pulse_card != null:
		pulse_mode = true
		accent_color = BoonIdentity.accent(pulse_card)
		current_icon = BoonIdentity.icon(pulse_card)
		locked = false
		active = false
		cooldown_seconds = player.boons.pulse_cooldown_remaining
		var max_cd := player.boons.pulse_cooldown_duration if player.boons.pulse_cooldown_duration > 0.0 else player.boons.pulse_cooldown_max()
		cooling = cooldown_seconds > 0.001
		cooldown_fraction = clampf(cooldown_seconds / maxf(max_cd, 0.1), 0.0, 1.0) if cooling else 0.0
		slot_ready = not cooling and not player.health.is_dead()
		count_text = ""
		parry_flash = false
		stored_visible = false
		stored_capacity = 0
		stored_rounds = 0
		return
	pulse_mode = false
	accent_color = HudStyle.ACCENT
	locked = player.stats.get_value(Stats.RELOAD_BLAST_DAMAGE) <= 0.0
	slot_ready = not locked and player.combat_traits.has_reload_charge() and not player.health.is_dead()
	count_text = "" if locked else ("1/1" if slot_ready else "0/1")
	current_icon = icon
	active = false
	cooling = false
	cooldown_fraction = 0.0
	cooldown_seconds = 0.0
	parry_flash = false
	stored_visible = false
	stored_capacity = 0
	stored_rounds = 0


func _sync_signature() -> void:
	var pal := CrystalStyle.sin_data(sin_kind)
	accent_color = pal["core"]
	locked = false
	cooling = cooldown_seconds > 0.001
	slot_ready = not cooling and signature_charge >= 0.999
	parry_flash = false
	stored_visible = false


func _ensure_visuals() -> void:
	if not is_inside_tree():
		return
	var is_sig := mode == Mode.SIGNATURE or use_obsidian_shard
	if not is_instance_valid(_slab):
		_slab = CrystalStyle.attach_crystal_slab(self, {
			"cuts": Vector4(10.0, 4.0, 10.0, 4.0) if is_sig else Vector4(8.0, 3.0, 8.0, 3.0),
			"bevel_width": 4.8 if is_sig else 4.2,
			"shadow_pad": 12.0,
			"accent": accent_color,
			"crack_seed": 4.1 + float(mode) * 1.7,
			"inner_groove_alpha": 0.30,
		})
	if not is_instance_valid(_well_groove):
		_well_groove = CrystalStyle.create_crystal_groove(
			self,
			Rect2(7.0, 7.0, maxf(size.x - 14.0, 20.0), maxf(size.y - KEY_AREA - 14.0, 20.0)),
			Vector4(4.0, 2.0, 4.0, 2.0),
			2.6,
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
			Rect2(9.0, maxf(size.y - KEY_AREA - 13.0, 12.0), maxf(size.x - 18.0, 16.0), 6.0),
			Vector4(2.0, 1.0, 2.0, 1.0),
			1.6,
			1.0,
			0.0,
			0.0,
			CrystalStyle.MUTED_BRONZE_LIGHT,
			CrystalStyle.MUTED_BRONZE.darkened(0.45),
			CrystalStyle.MUTED_BRONZE,
			CrystalStyle.MUTED_SLATE_LIP,
			3.0,
			0.0,
			0.0,
			0.06,
			true
		)
		_mini_bar.visible = false
	if is_sig and _shard_handle.is_empty():
		var pal := CrystalStyle.sin_data(sin_kind)
		var box_h := maxf(size.y - KEY_AREA, 44.0)
		var shard_sz := minf(size.x, box_h) * 0.72
		var shard_rect := Rect2((size.x - shard_sz) * 0.5, (box_h - shard_sz) * 0.5 - 2.0, shard_sz, shard_sz)
		_shard_handle = CrystalStyle.create_3d_obsidian_shard(
			self, shard_rect, pal["core"], pal["rim"], 6, 8, 2
		)
		var cont: Control = _shard_handle.get("container")
		if is_instance_valid(cont):
			cont.show_behind_parent = true


func _sync_visuals() -> void:
	_ensure_visuals()
	if not is_instance_valid(_slab):
		return
	var box := Rect2(0.0, 0.0, maxf(size.x, 36.0), maxf(size.y - KEY_AREA, 36.0))
	var slot_accent := accent_color if (pulse_mode or mode == Mode.SIGNATURE) else CrystalStyle.MUTED_BRONZE
	var hi := 0.0
	var dim := 0.0
	if locked:
		dim = 0.85
	elif parry_flash:
		hi = 0.45 + 0.35 * sin(_pulse * 18.0)
	elif active:
		hi = 0.42
	elif slot_ready and (mode == Mode.MAGAZINE or mode == Mode.SIGNATURE):
		hi = 0.24
	elif cooling:
		dim = 0.42

	CrystalStyle.sync_slab_rect(_slab, box)
	CrystalStyle.update_slab_state(_slab, hi, dim, slot_accent)

	var well_rect := box.grow(-7.0)
	if well_rect.size.x > 8.0 and well_rect.size.y > 8.0:
		CrystalStyle.sync_groove(
			_well_groove,
			well_rect,
			0.0,
			0.0,
			0.30 if active else (0.14 if slot_ready and not locked else 0.0),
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
	elif mode == Mode.SHIELD and shield_counter_mode and active:
		show_mini = true
		mini_frac = clampf(shield_charge_fraction, 0.0, 1.0)
		mini_core = CrystalStyle.COUNTER_BRONZE_CORE
	elif mode == Mode.SIGNATURE:
		show_mini = true
		mini_frac = clampf(signature_charge, 0.0, 1.0)
		mini_core = slot_accent

	_mini_bar.visible = show_mini
	if show_mini:
		var bar_rect := Rect2(box.position.x + 9.0, box.end.y - 12.0, maxf(box.size.x - 18.0, 14.0), 5.5)
		CrystalStyle.sync_groove(
			_mini_bar, bar_rect, mini_frac, mini_frac, 0.16 if active else 0.06,
			mini_core, mini_core.darkened(0.45)
		)

	if not _shard_handle.is_empty():
		var cont: Control = _shard_handle.get("container")
		if is_instance_valid(cont):
			var shard_sz := minf(box.size.x, box.size.y) * 0.72
			cont.position = Vector2((box.size.x - shard_sz) * 0.5, (box.size.y - shard_sz) * 0.5 - 2.0)
			cont.size = Vector2(shard_sz, shard_sz)


func _draw() -> void:
	_sync_visuals()
	var box := Rect2(0.0, 0.0, size.x, size.y - KEY_AREA)
	var slot_accent := accent_color if (pulse_mode or mode == Mode.SIGNATURE) else CrystalStyle.MUTED_BRONZE_LIGHT

	if parry_flash:
		var flash := 0.45 + 0.35 * sin(_pulse * 18.0)
		HudStyle.draw_glow(self, box, Color(0.84, 0.88, 0.94, flash), 8.0)
	elif active:
		HudStyle.draw_glow(self, box, slot_accent, 8.0)

	# Icon inside recessed obsidian well (skipped if 3D shard occupies center with no icon)
	var tint := slot_accent.lerp(CrystalStyle.TEXT_PRIMARY, 0.42) if pulse_mode else CrystalStyle.TEXT_PRIMARY
	if locked:
		tint = Color(0.48, 0.52, 0.58, 0.50)
	elif not slot_ready and not active:
		tint = Color(slot_accent.r, slot_accent.g, slot_accent.b, 0.58) if pulse_mode else Color(0.64, 0.68, 0.74, 0.68)
	var icon_rect := box.grow(-14.0)
	if not count_text.is_empty():
		icon_rect.size.y -= 12.0
	if current_icon != null:
		HudStyle.draw_icon(self, current_icon, icon_rect, tint)

	if mode == Mode.SHIELD and shield_counter_mode and active:
		var center := box.get_center() - Vector2(0.0, 5.0)
		var radius := minf(box.size.x, box.size.y) * 0.33
		draw_arc(center, radius, -PI * 0.5, PI * 1.5, 48, Color(CrystalStyle.MUTED_SLATE_LIP, 0.42), 2.5, true)
		if shield_charge_fraction > 0.0:
			draw_arc(center, radius, -PI * 0.5, -PI * 0.5 + TAU * shield_charge_fraction,
				48, CrystalStyle.MUTED_BRONZE_LIGHT, 3.0, true)

	if cooling:
		_draw_cooldown(box.get_center(), minf(box.size.x, box.size.y) * 0.35)
	if locked:
		_draw_lock(box.get_center())
	if stored_visible:
		_draw_rounds(box)
	if not count_text.is_empty():
		var mono := EditorialStyle.font_mono(700)
		HudStyle.draw_text_centered(self, mono, box.get_center().x,
			box.end.y - 6.0, count_text, 13, CrystalStyle.TEXT_PRIMARY if slot_ready or active else CrystalStyle.TEXT_MUTED)

	# Chamfered matte obsidian keycap pill below slot
	var key_w := clampf(float(key_text.length()) * 11.0 + 18.0, 30.0, size.x - 4.0)
	var key_rect := Rect2(size.x * 0.5 - key_w * 0.5, size.y - 24.0, key_w, 22.0)
	var key_pts := CrystalStyle.chamfer_polygon(key_rect, Vector4(4.0, 2.0, 4.0, 2.0))
	draw_colored_polygon(key_pts, Color(0.022, 0.026, 0.034, 0.94))
	var key_loop := key_pts.duplicate()
	key_loop.append(key_pts[0])
	var rim_col := slot_accent if (active or parry_flash) else CrystalStyle.DIVIDER_SLATE
	draw_polyline(key_loop, Color(rim_col.r, rim_col.g, rim_col.b, 0.72), 1.1, true)
	var key_font := EditorialStyle.font_mono(800)
	var key_color := CrystalStyle.TEXT_PRIMARY if (slot_ready or active) else CrystalStyle.TEXT_SECONDARY
	HudStyle.draw_text_centered(self, key_font, size.x * 0.5, size.y - 8.0, key_text, 14, key_color)


func _draw_cooldown(center: Vector2, radius: float) -> void:
	var points := PackedVector2Array([center])
	var steps := 40
	for i in steps + 1:
		var angle := -PI * 0.5 + TAU * cooldown_fraction * float(i) / float(steps)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	draw_colored_polygon(points, Color(0.012, 0.015, 0.022, 0.72))
	HudStyle.draw_text_centered(self, EditorialStyle.font_mono(800), center.x, center.y + 6.0,
		"%d" % ceili(cooldown_seconds), 16, CrystalStyle.TEXT_PRIMARY)


func _draw_lock(center: Vector2) -> void:
	draw_rect(Rect2(center.x - 6.5, center.y - 1.0, 13.0, 10.0), LOCK_COLOR)
	draw_arc(Vector2(center.x, center.y - 1.0), 4.8, PI, TAU, 12, LOCK_COLOR, 1.8, true)


func _draw_rounds(box: Rect2) -> void:
	var spacing := 7.5
	var total := float(stored_capacity) * spacing
	var start := box.get_center().x - total * 0.5 + spacing * 0.5
	var y := box.end.y - 8.0
	for i in stored_capacity:
		var point := Vector2(start + float(i) * spacing, y)
		if i < stored_rounds:
			CrystalStyle.draw_faceted_diamond(
				self, point, DOT_RADIUS, DOT_RADIUS,
				CrystalStyle.MUTED_BRONZE_LIGHT, CrystalStyle.TEXT_PRIMARY
			)
		else:
			draw_arc(point, DOT_RADIUS * 0.85, 0.0, TAU, 10, Color(CrystalStyle.DIVIDER_SLATE, 0.65), 1.1, true)
