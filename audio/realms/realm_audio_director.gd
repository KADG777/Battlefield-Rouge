class_name RealmAudioDirector
extends Node
## The composition root injects a room or combat player; no campaign singleton reads.
const MAX_VOICES := 16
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

func _on_orb_materializing(_room: RealmStage, _orb: Node3D, _spawn_info: Dictionary) -> void:
	play_ceremony_cue(&"orb_crystallize", 1.0, -7.5)

func _on_exit_doors_unlocked(_room: RealmStage, _doors: Array) -> void:
	if is_instance_valid(stage) and not stage.rest_room and not stage.shop_room and not stage.rift_room:
		play_ceremony_cue(&"gate_crystal_unlock", 1.0, -9.5)

func _on_realm_defeated(_room: RealmStage) -> void:
	set_deprived(true)
	play_ceremony_cue(&"boss_clear_impact", 0.96, -2.0)

func _on_player_died(_source: Node) -> void:
	stop_all()

func _on_fallen(_room: RealmStage, _cause: StringName) -> void:
	stop_all()

func stop_all() -> void:
	stopped = true
	ambient.stop()
	ambient_tail.stop()
	for voice in voices: voice.stop()
	for ui_voice in _ceremony_voices: ui_voice.stop()

func _process(delta: float) -> void:
	if stopped: return
	elapsed += delta
	if _fade_left > 0:
		_fade_left = maxf(0,_fade_left-delta)
		var progress := 1.0-_fade_left/0.35
		ambient.volume_db = -18 + linear_to_db(maxf(progress,0.001))
		ambient_tail.volume_db = -18 + linear_to_db(maxf(1.0-progress,0.001))
		if _fade_left <= 0: ambient_tail.stop()

func _exit_tree() -> void:
	if is_instance_valid(ambient): ambient.stop()
	if is_instance_valid(ambient_tail): ambient_tail.stop()
	for voice in voices:
		if is_instance_valid(voice): voice.stop()
