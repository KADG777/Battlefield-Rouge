class_name CrystalModalMotion
extends RefCounted
## Reusable Honed Matte Obsidian Carved Crystal modal transition controller.
## Drives backdrop fade, center-pivoted scale + lift, optional Crystal slab rim sheen,
## staggered card entrance, frame-1 exit input shield, pause-safe tweens, and subtle
## procedural obsidian-crystal chimes without touching gameplay state or global RNG.

enum Phase {
	CLOSED,
	OPENING,
	OPEN,
	CLOSING,
}

const OPEN_DURATION := 0.22
const BACKDROP_OPEN_DURATION := 0.18
const CLOSE_DURATION := 0.14
const BACKDROP_CLOSE_DURATION := 0.12
const REDUCED_OPEN_DURATION := 0.10
const REDUCED_CLOSE_DURATION := 0.08

const OPEN_SCALE := Vector2(0.93, 0.93)
const CLOSE_SCALE := Vector2(0.96, 0.96)
const OPEN_OFFSET_Y := 14.0
const CLOSE_OFFSET_Y := 10.0

const STAGGER_STEP := 0.032
const STAGGER_DURATION := 0.20
const STAGGER_SCALE := Vector2(0.95, 0.95)
const TAB_REVEAL_DURATION := 0.12
const SLAB_SHEEN_PEAK := 0.34
const WINDOW_SLIDE_PX := 12

## Headless test runs complete close synchronously by default so existing unit tests
## that assert immediate unpause/cleanup after close() remain deterministic.
## Dedicated motion tests toggle this to false, and BuildInspector opts in via
## animate_in_headless = true.
static var headless_instant_close := true
static var sfx_enabled := true

static var _open_chime: AudioStreamWAV
static var _close_chime: AudioStreamWAV
static var _cached_reduced_motion_path := ""
static var _cached_reduced_motion := false

var _host: Node
var _backdrop: Control
var _panel: Control
var _scale_target: Control
var _slide_target: Control
var _slab: ColorRect
var _input_shield: Control

var _phase: Phase = Phase.CLOSED
var _gen: int = 0
var _active_tween: Tween
var _stagger_tweens: Array[Tween] = []
var _applied_slide_y: float = 0.0
var _base_backdrop_alpha: float = 1.0
var _base_panel_alpha: float = 1.0
var _animate_in_headless: bool = false
var _play_sfx: bool = true
var _resized_connected: bool = false


static func create(
	host: Node,
	backdrop: Control = null,
	panel: Control = null,
	options: Dictionary = {}
) -> CrystalModalMotion:
	var motion := CrystalModalMotion.new()
	motion.bind(host, backdrop, panel, options)
	return motion


func bind(
	host: Node,
	backdrop: Control = null,
	panel: Control = null,
	options: Dictionary = {}
) -> void:
	cancel()
	_disconnect_resize()
	_host = host
	_backdrop = backdrop
	_panel = panel
	_animate_in_headless = bool(options.get("animate_in_headless", false))
	_play_sfx = bool(options.get("play_sfx", true))

	if is_instance_valid(_backdrop):
		_base_backdrop_alpha = _backdrop.self_modulate.a if _backdrop.self_modulate.a > 0.01 else 1.0
	else:
		_base_backdrop_alpha = 1.0

	if is_instance_valid(_panel):
		_base_panel_alpha = _panel.modulate.a if _panel.modulate.a > 0.01 else 1.0
	else:
		_base_panel_alpha = 1.0

	_slide_target = _resolve_slide_target(options.get("slide_target", null) as Control)
	_scale_target = _resolve_scale_target(options.get("scale_target", null) as Control)
	_slab = _resolve_slab(options.get("slab", null) as ColorRect)
	_connect_resize()


func current_scale() -> Vector2:
	return _scale_target.scale if is_instance_valid(_scale_target) else Vector2.ONE


func current_panel_alpha() -> float:
	return _panel.modulate.a if is_instance_valid(_panel) else 1.0


func current_backdrop_alpha() -> float:
	return _backdrop.self_modulate.a if is_instance_valid(_backdrop) else 1.0


func phase() -> Phase:
	return _phase


func is_opening() -> bool:
	return _phase == Phase.OPENING


func is_closing() -> bool:
	return _phase == Phase.CLOSING


func is_animating() -> bool:
	return _phase == Phase.OPENING or _phase == Phase.CLOSING


func has_active_tween() -> bool:
	return _active_tween != null and _active_tween.is_valid()


func active_stagger_count() -> int:
	var count := 0
	for tw in _stagger_tweens:
		if tw != null and tw.is_valid():
			count += 1
	return count


func play_open(stagger_nodes: Array = [], options: Dictionary = {}) -> void:
	if not is_instance_valid(_host) or not _host.is_inside_tree():
		return

	_kill_tweens()
	_restore_slide_offset()
	_set_input_shield(false)
	_gen += 1
	var gen := _gen
	_phase = Phase.OPENING

	if _host is CanvasItem:
		(_host as CanvasItem).visible = true
	if is_instance_valid(_backdrop):
		_backdrop.visible = true
	if is_instance_valid(_panel):
		_panel.visible = true

	var immediate := bool(options.get("immediate", false)) or RunState.fixture != null
	var reduced := is_reduced_motion()
	var open_dur := float(options.get("duration", REDUCED_OPEN_DURATION if reduced else OPEN_DURATION))
	var backdrop_dur := float(options.get("backdrop_duration", REDUCED_OPEN_DURATION if reduced else BACKDROP_OPEN_DURATION))
	var start_scale: Vector2 = options.get("start_scale", OPEN_SCALE)
	var offset_y := float(options.get("offset_y", OPEN_OFFSET_Y))
	var play_sound := bool(options.get("play_sfx", _play_sfx))

	if play_sound:
		_play_ui_chime(true)

	_sync_pivot()

	if immediate:
		if is_instance_valid(_backdrop):
			_backdrop.self_modulate.a = _base_backdrop_alpha
		if is_instance_valid(_panel):
			_panel.modulate.a = _base_panel_alpha
		if is_instance_valid(_scale_target):
			_scale_target.scale = Vector2.ONE
		_set_slab_sheen(0.0)
		_phase = Phase.OPEN
		if not stagger_nodes.is_empty():
			for node in stagger_nodes:
				if node is Control and is_instance_valid(node):
					var ctrl := node as Control
					ctrl.scale = Vector2.ONE
					ctrl.modulate.a = 1.0
		return

	if is_instance_valid(_backdrop):
		_backdrop.self_modulate.a = 0.0
	if is_instance_valid(_panel):
		_panel.modulate.a = 0.0
	if is_instance_valid(_scale_target):
		_scale_target.scale = Vector2.ONE if reduced else start_scale
		_sync_pivot.call_deferred()
	if not reduced and is_instance_valid(_slide_target):
		_apply_slide_offset(offset_y)
	if not reduced and is_instance_valid(_slab):
		_set_slab_sheen(SLAB_SHEEN_PEAK)

	var tw := _host.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	_active_tween = tw

	if is_instance_valid(_backdrop):
		tw.tween_property(_backdrop, "self_modulate:a", _base_backdrop_alpha, backdrop_dur) \
			.from(0.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if is_instance_valid(_panel):
		tw.tween_property(_panel, "modulate:a", _base_panel_alpha, open_dur * 0.82) \
			.from(0.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if not reduced and is_instance_valid(_scale_target):
		tw.tween_property(_scale_target, "scale", Vector2.ONE, open_dur) \
			.from(start_scale).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)

	if not reduced and is_instance_valid(_slide_target):
		tw.tween_method(_apply_slide_offset, offset_y, 0.0, open_dur) \
			.set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)

	if not reduced and is_instance_valid(_slab):
		tw.tween_method(_set_slab_sheen, SLAB_SHEEN_PEAK, 0.0, open_dur * 1.15) \
			.set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)

	tw.chain().tween_callback(_on_open_finished.bind(gen))

	if not stagger_nodes.is_empty():
		play_stagger(stagger_nodes)


func play_stagger(
	controls: Array,
	step: float = STAGGER_STEP,
	duration: float = STAGGER_DURATION,
	initial_delay: float = 0.03
) -> void:
	_kill_stagger_tweens()
	if not is_instance_valid(_host) or not _host.is_inside_tree():
		return
	var reduced := is_reduced_motion()
	var instant := RunState.fixture != null
	var idx := 0
	for item in controls:
		if not (item is Control) or not is_instance_valid(item):
			continue
		var ctrl := item as Control
		if not ctrl.visible:
			continue
		if instant:
			ctrl.scale = Vector2.ONE
			ctrl.modulate.a = 1.0
			idx += 1
			continue
		ctrl.pivot_offset = ctrl.size * 0.5
		if ctrl.size == Vector2.ZERO and ctrl.custom_minimum_size != Vector2.ZERO:
			ctrl.pivot_offset = ctrl.custom_minimum_size * 0.5
		_center_control_pivot.call_deferred(ctrl)
		var can_scale := not reduced and not (ctrl.get_parent() is Container)
		ctrl.modulate.a = 0.0
		ctrl.scale = STAGGER_SCALE if can_scale else Vector2.ONE
		var tw := _host.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_stagger_tweens.append(tw)
		var delay := 0.0 if reduced else initial_delay + float(idx) * step
		if delay > 0.0:
			tw.tween_interval(delay)
		tw.set_parallel(true)
		var card_dur := REDUCED_OPEN_DURATION if reduced else duration
		tw.tween_property(ctrl, "modulate:a", 1.0, card_dur * 0.85) \
			.from(0.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if can_scale:
			tw.tween_property(ctrl, "scale", Vector2.ONE, card_dur) \
				.from(STAGGER_SCALE).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		idx += 1


func play_close(on_complete: Callable, immediate := false, options: Dictionary = {}) -> bool:
	if _phase == Phase.CLOSING and not immediate:
		return false

	_kill_tweens()
	_gen += 1
	var gen := _gen
	_phase = Phase.CLOSING

	_set_input_shield(true)
	_release_host_focus()

	var force_animate := bool(options.get("force_animate", false))
	var should_instant := immediate \
		or not is_instance_valid(_host) \
		or not _host.is_inside_tree() \
		or RunState.fixture != null \
		or (DisplayServer.get_name() == "headless" and headless_instant_close and not _animate_in_headless and not force_animate)

	if should_instant:
		_finalize_close(gen, on_complete)
		return true

	var play_sound := bool(options.get("play_sfx", _play_sfx))
	if play_sound:
		_play_ui_chime(false)

	var reduced := is_reduced_motion()
	var close_dur := float(options.get("duration", REDUCED_CLOSE_DURATION if reduced else CLOSE_DURATION))
	var backdrop_dur := float(options.get("backdrop_duration", REDUCED_CLOSE_DURATION if reduced else BACKDROP_CLOSE_DURATION))
	var end_scale: Vector2 = options.get("end_scale", CLOSE_SCALE)
	var offset_y := float(options.get("offset_y", CLOSE_OFFSET_Y))

	_sync_pivot()
	var start_y := _applied_slide_y

	var tw := _host.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	_active_tween = tw

	if is_instance_valid(_backdrop):
		tw.tween_property(_backdrop, "self_modulate:a", 0.0, backdrop_dur) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	if is_instance_valid(_panel):
		tw.tween_property(_panel, "modulate:a", 0.0, close_dur) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if not reduced and is_instance_valid(_scale_target):
		tw.tween_property(_scale_target, "scale", end_scale, close_dur) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

	if not reduced and is_instance_valid(_slide_target):
		tw.tween_method(_apply_slide_offset, start_y, offset_y, close_dur) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

	tw.chain().tween_callback(_finalize_close.bind(gen, on_complete))
	return true


func cancel() -> void:
	_gen += 1
	_kill_tweens()
	_restore_visual_defaults()
	_set_input_shield(false)
	_phase = Phase.CLOSED


static func play_tab_reveal(page: Control) -> void:
	if not is_instance_valid(page) or not page.is_inside_tree() or not page.visible:
		return
	if page.has_meta(&"_crystal_tab_tween"):
		var prev = page.get_meta(&"_crystal_tab_tween")
		if prev is Tween and (prev as Tween).is_valid():
			(prev as Tween).kill()
	if RunState.fixture != null:
		page.modulate.a = 1.0
		return
	var dur := REDUCED_OPEN_DURATION * 0.7 if is_reduced_motion() else TAB_REVEAL_DURATION
	page.modulate.a = 0.0
	var tw := page.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(page, "modulate:a", 1.0, dur) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	page.set_meta(&"_crystal_tab_tween", tw)


static func animate_window_open(dialog: Window) -> void:
	if not is_instance_valid(dialog) or not dialog.is_inside_tree():
		return
	if dialog.has_meta(&"_crystal_win_tween"):
		var prev = dialog.get_meta(&"_crystal_win_tween")
		if prev is Tween and (prev as Tween).is_valid():
			(prev as Tween).kill()
	var items: Array[CanvasItem] = []
	for child in dialog.get_children(true):
		if child is CanvasItem and is_instance_valid(child):
			items.append(child as CanvasItem)
	if RunState.fixture != null or DisplayServer.get_name() == "headless":
		for item in items:
			item.modulate.a = 1.0
		return
	var reduced := is_reduced_motion()
	var needs_slide := not reduced
	if not needs_slide and items.is_empty():
		return
	var dur := REDUCED_OPEN_DURATION if reduced else OPEN_DURATION
	var tw := dialog.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	dialog.set_meta(&"_crystal_win_tween", tw)

	if needs_slide:
		var target_pos := dialog.position
		dialog.position = Vector2i(target_pos.x, target_pos.y + WINDOW_SLIDE_PX)
		tw.tween_property(dialog, "position", target_pos, dur) \
			.set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)

	for item in items:
		item.modulate.a = 0.0
		tw.tween_property(item, "modulate:a", 1.0, dur * 0.85) \
			.from(0.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


static func set_reduced_motion_cached(value: bool) -> void:
	_cached_reduced_motion_path = GameSettings.settings_path
	_cached_reduced_motion = value


static func is_reduced_motion() -> bool:
	if Engine.has_meta(&"crystal_reduced_motion_override"):
		return bool(Engine.get_meta(&"crystal_reduced_motion_override"))
	if DisplayServer.get_name() == "headless":
		return false
	if _cached_reduced_motion_path != GameSettings.settings_path:
		var settings := GameSettings.new()
		settings.load_from(GameSettings.settings_path)
		_cached_reduced_motion_path = GameSettings.settings_path
		_cached_reduced_motion = settings.reduced_motion
	return _cached_reduced_motion


func _on_open_finished(gen: int) -> void:
	if gen != _gen or _phase != Phase.OPENING:
		return
	_active_tween = null
	_restore_slide_offset()
	if is_instance_valid(_backdrop):
		_backdrop.self_modulate.a = _base_backdrop_alpha
	if is_instance_valid(_panel):
		_panel.modulate.a = _base_panel_alpha
	if is_instance_valid(_scale_target):
		_scale_target.scale = Vector2.ONE
	_set_slab_sheen(0.0)
	_phase = Phase.OPEN


func _finalize_close(gen: int, on_complete: Callable) -> void:
	if gen != _gen:
		return
	_phase = Phase.CLOSED
	_kill_tweens()
	_restore_visual_defaults()
	_set_input_shield(false)
	if on_complete.is_valid():
		on_complete.call()


func _kill_tweens() -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null
	_kill_stagger_tweens()


func _kill_stagger_tweens() -> void:
	for tw in _stagger_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_stagger_tweens.clear()


func _restore_visual_defaults() -> void:
	_restore_slide_offset()
	if is_instance_valid(_backdrop):
		_backdrop.self_modulate.a = _base_backdrop_alpha
	if is_instance_valid(_panel):
		_panel.modulate.a = _base_panel_alpha
	if is_instance_valid(_scale_target):
		_scale_target.scale = Vector2.ONE
	_set_slab_sheen(0.0)


func _apply_slide_offset(new_offset: float) -> void:
	if not is_instance_valid(_slide_target):
		_applied_slide_y = 0.0
		return
	var delta := new_offset - _applied_slide_y
	if absf(delta) > 0.0001:
		_slide_target.offset_top += delta
		_slide_target.offset_bottom += delta
	_applied_slide_y = new_offset


func _restore_slide_offset() -> void:
	if absf(_applied_slide_y) > 0.0001 and is_instance_valid(_slide_target):
		_slide_target.offset_top -= _applied_slide_y
		_slide_target.offset_bottom -= _applied_slide_y
	_applied_slide_y = 0.0


func _sync_pivot() -> void:
	if not is_instance_valid(_scale_target):
		return
	var sz := _scale_target.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		sz = _scale_target.custom_minimum_size
	if (sz.x <= 1.0 or sz.y <= 1.0) and _scale_target.get_viewport() != null:
		sz = _scale_target.get_viewport().get_visible_rect().size
	_scale_target.pivot_offset = sz * 0.5


func _center_control_pivot(ctrl: Control) -> void:
	if is_instance_valid(ctrl) and ctrl.size.x > 1.0 and ctrl.size.y > 1.0:
		ctrl.pivot_offset = ctrl.size * 0.5


func _on_panel_resized() -> void:
	if is_instance_valid(_scale_target):
		_sync_pivot()


func _connect_resize() -> void:
	if is_instance_valid(_scale_target) and not _resized_connected:
		if not _scale_target.resized.is_connected(_on_panel_resized):
			_scale_target.resized.connect(_on_panel_resized)
		_resized_connected = true


func _disconnect_resize() -> void:
	if _resized_connected and is_instance_valid(_scale_target):
		if _scale_target.resized.is_connected(_on_panel_resized):
			_scale_target.resized.disconnect(_on_panel_resized)
	_resized_connected = false


func _resolve_scale_target(explicit: Control) -> Control:
	if is_instance_valid(explicit):
		return explicit
	if not is_instance_valid(_panel):
		return null
	if _panel.get_parent() is Container:
		if is_instance_valid(_slide_target) and not (_slide_target.get_parent() is Container):
			return _slide_target
		var parent := _panel.get_parent()
		if parent is Control and not (parent.get_parent() is Container):
			return parent as Control
	return _panel


func _resolve_slide_target(explicit: Control) -> Control:
	if is_instance_valid(explicit):
		return explicit
	if not is_instance_valid(_panel):
		return null
	var parent := _panel.get_parent()
	if not (parent is Container):
		return _panel
	if (parent is CenterContainer or parent is MarginContainer) and not (parent.get_parent() is Container):
		return parent as Control
	return null


func _resolve_slab(explicit: ColorRect) -> ColorRect:
	if is_instance_valid(explicit):
		return explicit
	if not is_instance_valid(_panel):
		return null
	var hosted := _panel.get_node_or_null("_CrystalSlabHost/_CrystalSlabRect")
	if hosted is ColorRect and is_instance_valid(hosted):
		return hosted as ColorRect
	var direct := _panel.get_node_or_null("_CrystalSlabRect")
	if direct is ColorRect and is_instance_valid(direct):
		return direct as ColorRect
	return null


func _set_slab_sheen(value: float) -> void:
	if not is_instance_valid(_slab):
		return
	var mat := _slab.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("highlight_boost", clampf(value, 0.0, 1.0))


func _set_input_shield(active: bool) -> void:
	if not is_instance_valid(_host):
		return
	if active:
		if not is_instance_valid(_input_shield):
			_input_shield = Control.new()
			_input_shield.name = "_CrystalModalInputShield"
			if _host is Container:
				_input_shield.top_level = true
			_input_shield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			_input_shield.mouse_filter = Control.MOUSE_FILTER_STOP
			_input_shield.z_index = 200
			_host.add_child(_input_shield)
		elif _input_shield.get_parent() == _host:
			_host.move_child(_input_shield, _host.get_child_count() - 1)
		_input_shield.visible = true
		_input_shield.mouse_filter = Control.MOUSE_FILTER_STOP
	else:
		if is_instance_valid(_input_shield):
			_input_shield.visible = false
			_input_shield.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _release_host_focus() -> void:
	if not is_instance_valid(_host) or not _host.is_inside_tree():
		return
	var vp := _host.get_viewport()
	if vp == null:
		return
	var owner := vp.gui_get_focus_owner()
	if is_instance_valid(owner) and (_host == owner or _host.is_ancestor_of(owner)):
		owner.release_focus()


func _play_ui_chime(opening: bool) -> void:
	if not sfx_enabled or DisplayServer.get_name() == "headless":
		return
	if not is_instance_valid(_host) or not _host.is_inside_tree():
		return
	var tree := _host.get_tree()
	if tree == null or tree.root == null:
		return
	var stream := _get_chime_stream(opening)
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	player.stream = stream
	player.volume_db = -17.0 if opening else -20.0
	tree.root.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


static func _get_chime_stream(opening: bool) -> AudioStreamWAV:
	if opening:
		if _open_chime == null:
			_open_chime = _synth_obsidian_chime(true)
		return _open_chime
	if _close_chime == null:
		_close_chime = _synth_obsidian_chime(false)
	return _close_chime


static func _synth_obsidian_chime(opening: bool) -> AudioStreamWAV:
	const RATE := 22050
	var duration := 0.085 if opening else 0.068
	var frames := int(RATE * duration)
	var pcm := PackedByteArray()
	pcm.resize(frames * 2)
	var f1 := 680.0 if opening else 520.0
	var f2 := 1020.0 if opening else 390.0
	var f3 := 2140.0 if opening else 1480.0
	var attack := 0.004
	var decay := 34.0 if opening else 44.0
	for i in frames:
		var t := float(i) / float(RATE)
		var env := minf(1.0, t / attack) * exp(-t * decay)
		var sweep := lerpf(f1, f2, minf(1.0, t / (duration * 0.65)))
		var sample := (
			sin(TAU * sweep * t) * 0.55
			+ sin(TAU * f2 * t) * 0.25 * exp(-t * 28.0)
			+ sin(TAU * f3 * t) * 0.14 * exp(-t * 68.0)
		) * env * 0.42
		var q := clampi(int(round(sample * 32767.0)), -32768, 32767)
		pcm.encode_s16(i * 2, q)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = pcm
	return wav
