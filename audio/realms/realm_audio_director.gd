class_name RealmAudioDirector
extends Node
## The composition root injects a room or combat player; no campaign singleton reads.
const MAX_VOICES := 16
const CLEAR_MUFFLE_EFFECT_NAME := &"StageClearMuffleLPF"
const CLEAR_MUFFLE_OPEN_HZ := 20500.0
static var _muffle_owner_id := 0
var stage: RealmStage
var player: Player
var deprived := false
var stopped := false
var ambient: AudioStreamPlayer
var ambient_tail: AudioStreamPlayer
var _fade_left := 0.0
var voices: Array[AudioStreamPlayer3D] = []
var _ceremony_voices: Array[AudioStreamPlayer] = []
var cue_counts: Dictionary = {}
var elapsed := 0.0
var _cue_banks: Array[Script] = []
var _muffle_active := false
var _muffle_elapsed := 0.0
var _muffle_duration := 0.0
var _muffle_hold_ratio := 0.19
var _muffle_slowmo_ratio := 0.66
var _muffle_min_hz := 820.0

func setup(room: RealmStage) -> void:
	stage = room
	player = room.player
	deprived = room.deprivations.has(room.realm)

func setup_combat(owner_player: Player) -> void:
	player = owner_player

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	for path in ["res://audio/realms/fear_sound_bank.gd","res://audio/realms/wrath_sound_bank.gd"]:
		if ResourceLoader.exists(path):
			var bank := load(path) as Script
			_cue_banks.append(bank)
			var kinds: Array = bank.get_script_constant_map().get("KINDS",[])
			for cue in [&"fear_flaw_shatter",&"wrath_wall_slam",&"wrath_spike"]:
				if kinds.has(cue): bank.call("get_sound",cue,false)
	ambient = AudioStreamPlayer.new()
	ambient.name = "RealmAmbience"
	ambient.bus = &"Music" if AudioServer.get_bus_index(&"Music") >= 0 else &"Master"
	ambient.volume_db = -18
	add_child(ambient)
	ambient_tail = AudioStreamPlayer.new()
	ambient_tail.bus = ambient.bus
	add_child(ambient_tail)
	for index in MAX_VOICES:
		var voice := AudioStreamPlayer3D.new()
		voice.max_distance = 45
		voice.unit_size = 6
		voice.volume_db = -12
		add_child(voice)
		voices.append(voice)
	for index in 3:
		var ui_voice := AudioStreamPlayer.new()
		ui_voice.name = "CeremonyVoice%d" % index
		ui_voice.process_mode = Node.PROCESS_MODE_ALWAYS
		ui_voice.bus = &"Master"
		add_child(ui_voice)
		_ceremony_voices.append(ui_voice)
	# Pre-warm room-clear / orb crystallization cues so the final kill frame never stutters.
	for cue in [&"room_clear_impact", &"boss_clear_impact", &"orb_crystallize", &"gate_crystal_unlock"]:
		RealmSoundBank.get_sound(cue, false)
	player.boons.event_dispatched.connect(_on_boon_event)
	if ResourceLoader.exists("res://audio/realms/wrath_sound_bank.gd"):
		Events.projectile_registered.connect(_on_projectile)
	player.health.died.connect(_on_player_died)
	if is_instance_valid(stage):
		stage.realm_defeated.connect(_on_realm_defeated)
		stage.player_fallen.connect(_on_fallen)
		if stage.has_signal("combat_room_cleared"):
			stage.connect(&"combat_room_cleared", _on_combat_room_cleared)
		if stage.has_signal("orb_materializing"):
			stage.connect(&"orb_materializing", _on_orb_materializing)
		if stage.has_signal("exit_doors_unlocked"):
			stage.connect(&"exit_doors_unlocked", _on_exit_doors_unlocked)
	_install_boon_audio()
	set_deprived(deprived)
	if is_instance_valid(stage) and is_instance_valid(stage.hud):
		stage.hud.settings.changed.connect(_apply_audio_settings)
		_apply_audio_settings()
		if is_instance_valid(stage.hud.pause_menu):
			stage.hud.pause_menu.opened.connect(reset_clear_muffle)

func _install_boon_audio() -> void:
	var path := "res://audio/realms/sorrow_boon_audio.gd"
	if ResourceLoader.exists(path):
		var feedback := load(path).new() as Node
		feedback.name = "SorrowBoonAudio"
		feedback.call("setup",player,stage.realm if is_instance_valid(stage) else -1)
		add_child(feedback)

func _apply_audio_settings() -> void:
	var index := AudioServer.get_bus_index(&"Music")
	if index >= 0:
		AudioServer.set_bus_mute(index,stage.hud.settings.music_volume <= 0.001)
		AudioServer.set_bus_volume_db(index,linear_to_db(maxf(stage.hud.settings.music_volume,0.001)))

func get_sound(kind: StringName, loop := false) -> AudioStreamWAV:
	for bank in _cue_banks:
		var kinds: Array = bank.get_script_constant_map().get("KINDS",[])
		if kinds.has(kind): return bank.call("get_sound",kind,loop) as AudioStreamWAV
	return RealmSoundBank.get_sound(kind,loop)

func set_ambience(kind: StringName) -> void:
	if stopped: return
	var next_stream := get_sound(kind,true)
	if ambient.playing and ambient.stream == next_stream: return
	if ambient.playing:
		ambient_tail.stream = ambient.stream
		ambient_tail.volume_db = ambient.volume_db
		ambient_tail.play(ambient.get_playback_position())
		_fade_left = 0.35
	ambient.stream = next_stream
	ambient.volume_db = -60 if _fade_left > 0 else -18
	ambient.play()

func set_deprived(value: bool) -> void:
	deprived = value

func play_cue(kind: StringName, point: Vector3, pitch := 1.0, volume := -12.0) -> void:
	if stopped or get_tree().paused: return
	cue_counts[kind] = int(cue_counts.get(kind,0))+1
	var voice := voices[0]
	for candidate in voices:
		if not candidate.playing:
			voice = candidate
			break
	voice.stop()
	voice.bus = ambient.bus if kind in [&"pendulum",&"heartbeat",&"second_tick"] else &"Master"
	voice.stream = get_sound(kind)
	voice.global_position = point
	voice.pitch_scale = pitch
	voice.volume_db = volume
	voice.play()

func _on_boon_event(event: StringName, context: Dictionary) -> void:
	if event == &"sloth_burst":
		play_cue(&"delayed_burst",context.get("position",player.global_position),1.0,-7.0)
	for bank in _cue_banks:
		for cue in bank.call("boon_cues",event,context):
			if event == &"fear_flaw_broken": context["fear_flaw_audio_managed"] = true
			if event == &"wall_slam": context["wrath_wall_audio_managed"] = true
			play_cue(cue.kind,cue.position,float(cue.get("pitch",1.0)),float(cue.get("volume",-12.0)))

func _on_projectile(projectile: Node3D) -> void:
	if projectile is WrathSpike and projectile.source == player:
		play_cue(&"wrath_spike",projectile.global_position,1.0,-12.0)

func play_ceremony_cue(kind: StringName, pitch := 1.0, volume := -6.0) -> void:
	if stopped or get_tree().paused or _ceremony_voices.is_empty():
		return
	cue_counts[kind] = int(cue_counts.get(kind, 0)) + 1
	var voice := _ceremony_voices[0]
	for candidate in _ceremony_voices:
		if not candidate.playing:
			voice = candidate
			break
	voice.stop()
	voice.stream = get_sound(kind)
	voice.pitch_scale = pitch
	voice.volume_db = volume
	voice.play()

func _on_combat_room_cleared(_room: RealmStage, payload: Dictionary) -> void:
	var miniboss := bool(payload.get("is_miniboss", false))
	play_ceremony_cue(&"room_clear_impact", 0.90 if miniboss else 1.0, -3.0 if miniboss else -4.5)
	if bool(payload.get("hitstop_active", false)):
		_begin_clear_muffle(
			float(payload.get("pulse_duration", RealmStage.CLEAR_HITSTOP_DURATION)),
			float(payload.get("pulse_hold_ratio", 0.19)),
			float(payload.get("pulse_slowmo_ratio", 0.66)),
			float(payload.get("muffle_cutoff_hz", 720.0 if miniboss else 820.0))
		)

func _on_orb_materializing(_room: RealmStage, _orb: Node3D, _spawn_info: Dictionary) -> void:
	play_ceremony_cue(&"orb_crystallize", 1.0, -7.5)

func _on_exit_doors_unlocked(_room: RealmStage, _doors: Array) -> void:
	if is_instance_valid(stage) and not stage.rest_room and not stage.shop_room and not stage.rift_room:
		play_ceremony_cue(&"gate_crystal_unlock", 1.0, -9.5)

func _on_realm_defeated(_room: RealmStage) -> void:
	set_deprived(true)
	play_ceremony_cue(&"boss_clear_impact", 0.96, -2.0)
	if HitStop.is_active():
		var profile := RealmStage.clear_profile(RealmStage.ClearTier.BOSS)
		_begin_clear_muffle(
			float(profile["pulse_duration"]),
			float(profile["pulse_hold_ratio"]),
			float(profile["pulse_slowmo_ratio"]),
			float(profile["muffle_cutoff_hz"])
		)

func _on_player_died(_source: Node) -> void:
	stop_all()

func _on_fallen(_room: RealmStage, _cause: StringName) -> void:
	stop_all()

func stop_all() -> void:
	stopped = true
	reset_clear_muffle()
	ambient.stop()
	ambient_tail.stop()
	for voice in voices: voice.stop()
	for ui_voice in _ceremony_voices: ui_voice.stop()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		reset_clear_muffle()

func _process(delta: float) -> void:
	if stopped: return
	elapsed += delta
	if _muffle_active:
		var unscaled_dt := clampf(delta / maxf(Engine.time_scale, 0.001), 0.001, 0.05)
		_step_clear_muffle(unscaled_dt)
	if _fade_left > 0:
		_fade_left = maxf(0,_fade_left-delta)
		var progress := 1.0-_fade_left/0.35
		ambient.volume_db = -18 + linear_to_db(maxf(progress,0.001))
		ambient_tail.volume_db = -18 + linear_to_db(maxf(1.0-progress,0.001))
		if _fade_left <= 0: ambient_tail.stop()

func _exit_tree() -> void:
	reset_clear_muffle()
	if is_instance_valid(ambient): ambient.stop()
	if is_instance_valid(ambient_tail): ambient_tail.stop()
	for voice in voices:
		if is_instance_valid(voice): voice.stop()


func _begin_clear_muffle(total_duration: float, hold_ratio: float, slowmo_ratio: float, cutoff_hz: float) -> void:
	if stopped or not is_inside_tree() or get_tree().paused:
		return
	_muffle_active = true
	_muffle_elapsed = 0.0
	_muffle_duration = maxf(total_duration, 0.05)
	_muffle_hold_ratio = clampf(hold_ratio, 0.10, 0.75)
	_muffle_slowmo_ratio = clampf(slowmo_ratio, _muffle_hold_ratio + 0.05, 0.92)
	_muffle_min_hz = clampf(cutoff_hz, 250.0, 4000.0)
	_muffle_owner_id = get_instance_id()
	_apply_muffle_cutoff(_muffle_min_hz, true)


func _step_clear_muffle(unscaled_dt: float) -> void:
	if not is_inside_tree() or get_tree().paused:
		reset_clear_muffle()
		return
	_muffle_elapsed += unscaled_dt
	var p := clampf(_muffle_elapsed / maxf(_muffle_duration, 0.001), 0.0, 1.0)
	if p >= 1.0:
		reset_clear_muffle()
		return
	var drag_end_hz := _muffle_min_hz * 1.18
	var cutoff := _muffle_min_hz
	if p < _muffle_slowmo_ratio:
		var drag_t := clampf((p - _muffle_hold_ratio) / maxf(_muffle_slowmo_ratio - _muffle_hold_ratio, 0.001), 0.0, 1.0) if p >= _muffle_hold_ratio else 0.0
		cutoff = lerpf(_muffle_min_hz, drag_end_hz, drag_t)
	else:
		var rel_t := clampf((p - _muffle_slowmo_ratio) / maxf(1.0 - _muffle_slowmo_ratio, 0.001), 0.0, 1.0)
		cutoff = exp(lerpf(log(drag_end_hz), log(CLEAR_MUFFLE_OPEN_HZ), pow(rel_t, 1.25)))
	_apply_muffle_cutoff(cutoff, true)


func reset_clear_muffle() -> void:
	var owned := _muffle_owner_id == 0 or _muffle_owner_id == get_instance_id()
	_muffle_active = false
	_muffle_elapsed = 0.0
	_muffle_duration = 0.0
	if owned:
		force_reset_clear_muffle()


func is_clear_muffle_active() -> bool:
	return _muffle_active and is_master_muffle_enabled()


static func force_reset_clear_muffle() -> void:
	_muffle_owner_id = 0
	var idx := _find_muffle_effect_index()
	if idx < 0:
		return
	var lpf := AudioServer.get_bus_effect(0, idx) as AudioEffectLowPassFilter
	if lpf != null:
		lpf.cutoff_hz = CLEAR_MUFFLE_OPEN_HZ
	AudioServer.set_bus_effect_enabled(0, idx, false)


static func is_master_muffle_enabled() -> bool:
	var idx := _find_muffle_effect_index()
	return idx >= 0 and AudioServer.is_bus_effect_enabled(0, idx)


static func master_muffle_cutoff_hz() -> float:
	var idx := _find_muffle_effect_index()
	if idx < 0 or not AudioServer.is_bus_effect_enabled(0, idx):
		return CLEAR_MUFFLE_OPEN_HZ
	var lpf := AudioServer.get_bus_effect(0, idx) as AudioEffectLowPassFilter
	return lpf.cutoff_hz if lpf != null else CLEAR_MUFFLE_OPEN_HZ


static func _find_muffle_effect_index() -> int:
	var count := AudioServer.get_bus_effect_count(0)
	for i in count:
		var fx := AudioServer.get_bus_effect(0, i)
		if fx is AudioEffectLowPassFilter and fx.resource_name == CLEAR_MUFFLE_EFFECT_NAME:
			return i
	return -1


static func _ensure_muffle_effect_index() -> int:
	var idx := _find_muffle_effect_index()
	if idx >= 0:
		return idx
	var lpf := AudioEffectLowPassFilter.new()
	lpf.resource_name = CLEAR_MUFFLE_EFFECT_NAME
	lpf.cutoff_hz = CLEAR_MUFFLE_OPEN_HZ
	lpf.resonance = 0.55
	lpf.db = AudioEffectFilter.FILTER_12DB
	AudioServer.add_bus_effect(0, lpf)
	idx = AudioServer.get_bus_effect_count(0) - 1
	AudioServer.set_bus_effect_enabled(0, idx, false)
	return idx


static func _apply_muffle_cutoff(cutoff_hz: float, enabled: bool) -> void:
	var idx := _ensure_muffle_effect_index()
	if idx < 0:
		return
	var lpf := AudioServer.get_bus_effect(0, idx) as AudioEffectLowPassFilter
	if lpf != null:
		lpf.cutoff_hz = clampf(cutoff_hz, 200.0, CLEAR_MUFFLE_OPEN_HZ)
	AudioServer.set_bus_effect_enabled(0, idx, enabled)
