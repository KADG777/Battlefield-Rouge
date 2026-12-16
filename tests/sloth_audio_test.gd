extends Node
var failures := 0
var checks := 0
func check(label: String, value: bool) -> void:
	checks += 1
	if not value: failures += 1
	print("%s %s" % ["PASS" if value else "FAIL",label])
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var stage := preload("res://maps/realms/sloth_boss.tscn").instantiate() as RealmStage
	add_child(stage)
	for i in 3: await get_tree().physics_frame
	stage.player.set_physics_process(false)
	for actor in stage.enemies: actor.set_physics_process(false)
	var director := stage.get_node("RealmAudio") as SlothAudioDirector
	check("production room owns injected ambience",director.player == stage.player and director.ambient.playing)
	check("pre-boss pendulum is 60 bpm",director.bpm == 60.0)
	director.set_process(false)
	director._process(1.0)
	check("clock and heartbeat layers both played",director.cue_counts.has(&"pendulum") and director.cue_counts.has(&"heartbeat"))
	for card in BoonCatalog.all():
		if card.id == "sloth_gun_pulse": stage.player.boons.request_equip(card)
	var effect := stage.player.boons.effect_for(preload("res://buffs/effects/sloth_effect.gd")) as SlothEffect
	if effect != null:
		var clock := effect.apply_latency(stage.boss,SlothEffect.GUN)
		clock.detonate()
	print("LATENCY AUDIO count=",director.cue_counts.get(&"delayed_burst",0)," effect_exists=",effect != null," has_card=",stage.player.boons.has("sloth_gun_pulse"))
	check("real latency detonation triggers delay bass",director.cue_counts.get(&"delayed_burst",0)==1)
	stage.boss.health.apply_damage(999999,Hitbox.BodyPart.BODY,stage.player)
	await get_tree().process_frame
	await get_tree().process_frame
	check("real boss death switches to 148 bpm",stage.boss_defeated and director.deprived and director.bpm==148)
	check("overclock replaces warm pad",director.ambient.stream == RealmSoundBank.get_sound(&"gears",true))
	stage.geometry._physics_process(1.0)
	check("real boss death cannot start either legacy Sloth audio layer",stage.geometry.audio_managed and not stage.geometry.get_node("RunawayClock").playing and not stage.geometry.get_node("IndustrialHum").playing)
	director._process(0.35)
	check("old ambience fades out without a dangling loop",not director.ambient_tail.playing and is_equal_approx(director.ambient.volume_db,-18.0))
	stage.hud.settings.music_volume = 0.0
	stage.hud.settings.changed.emit()
	director._process(1.0)
	stage.geometry.set_deprivation(true)
	stage.geometry._physics_process(1.0)
	var ticks := director.voices.filter(func(v): return v.stream == RealmSoundBank.get_sound(&"second_tick"))
	check("zero Music silences rhythm and legacy layers cannot bypass it",AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Music")) and not ticks.is_empty() and ticks.all(func(v): return v.bus == &"Music") and not stage.geometry.get_node("RunawayClock").playing and not stage.geometry.get_node("IndustrialHum").playing)
	stage.hud.settings.music_volume = 0.7
	stage.hud.settings.changed.emit()
	director.set_process(true)
	get_tree().paused = true
	var frozen_time := director.elapsed
	for i in 3: await get_tree().process_frame
	check("paused tree freezes the audio timeline",director.elapsed == frozen_time and not director.can_process())
	var count := director.cue_counts.duplicate()
	director.play_cue(&"pendulum",Vector3.ZERO)
	check("paused presentation rejects new cue",count == director.cue_counts)
	get_tree().paused = false
	director.set_process(false)
	for i in 100: director.play_cue(&"delayed_burst",Vector3.ZERO)
	check("polyphony bounded at sixteen voices",director.voices.size()==16)
	check("reused rhythm voices reset gameplay burst routing to Master",director.voices.filter(func(v):return v.stream == RealmSoundBank.get_sound(&"delayed_burst")).all(func(v):return v.bus == &"Master"))
	var stream := RealmSoundBank.get_sound(&"warm_pad",true)
	check("loop is cached stereo PCM with finite seamless window",stream==RealmSoundBank.get_sound(&"warm_pad",true) and stream.stereo and stream.data.size()==352800 and stream.data.decode_s16(0)==0)
	stage.player.health.apply_damage(999999,Hitbox.BodyPart.BODY,null,{"true_damage":true})
	check("real player death stops all room audio",director.stopped and not director.ambient.playing and director.voices.all(func(v):return not v.playing))
	director.set_deprived(false)
	check("late state refresh cannot restart dead-room ambience",not director.ambient.playing and not director.ambient_tail.playing)
	stage.queue_free()
	await get_tree().process_frame
	for i in 3: await get_tree().process_frame
	check("room exit frees the whole voice pool",not is_instance_valid(director))
	var standalone := SlothRealm.new()
	add_child(standalone)
	standalone.set_deprivation(true)
	standalone._physics_process(0.5)
	check("standalone Sloth environment retains original clock and industrial fallback",not standalone.audio_managed and standalone.get_node("RunawayClock").playing and standalone.get_node("IndustrialHum").playing)
	standalone.queue_free()
	await get_tree().process_frame
	# Let the audio mix thread retire stopped playback objects before engine exit.
	await get_tree().create_timer(0.15).timeout
	print("SLOTH AUDIO: %d checks, %d failures" % [checks,failures])
	get_tree().quit(1 if failures else 0)
