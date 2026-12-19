extends Node3D
## Continuous return corridor; the same player and camera survive the climax.
signal duel_requested(player: Player)
signal duel_defeated(crown: Node3D)
signal title_requested(stage: Node)
var player: Player
var reassembly: BodyReassembly
var pause_menu: PauseMenu
var _settings: GameSettings
var reconstituted := false
var duel_started := false
var fallen := false
var death_shatter: PlayerDeathShatter
var encounter: Node3D
var void_fall: RealmVoid
var revive_sequence: PlayerReviveSequence
var _revive_prev_mouse_mode := Input.MOUSE_MODE_CAPTURED
class CorridorTimerDriver extends Node:
	var host: Node

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _physics_process(_delta: float) -> void:
		if is_instance_valid(host):
			host.call("_step_edict_floor_timer")


var ending_sequence: Node3D
var _end_wall: StaticBody3D
## M5-1 Edicts of Perfection runtime contract (incl. h7 extreme_measures_rank for M5-3 Pride P3).
var edict_snapshot: Dictionary = {}
var extreme_measures_rank: int = 0
var floor_timer_remaining: float = -1.0
var floor_timer: EdictFloorTimer
var edict_overlay: EdictRunOverlay
var _edict_timer_driver: CorridorTimerDriver
func _ready()->void:
	CrystalBurst.prepare(self)
	var world:=WorldEnvironment.new()
	var settings:= preload("res://environments/default_env.tres").duplicate() as Environment
	settings.background_mode=Environment.BG_COLOR
	settings.background_color=Color("eff0ed")
	settings.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color=Color.WHITE
	settings.ambient_light_energy=0.48
	settings.tonemap_mode = Environment.TONE_MAPPER_AGX
	MonumentOptics.apply_glow_optics(settings, {
		"glow_intensity": 0.42,
		"glow_bloom": 0.08,
		"glow_hdr_threshold": 1.10,
	})
	world.environment=settings
	add_child(world)
	var light:=DirectionalLight3D.new()
	light.rotation_degrees=Vector3(-55,-20,0)
	light.light_energy=1.1
	light.shadow_enabled=true
	add_child(light)
	_block(Vector3(0,-0.3,-10),Vector3(8,0.6,50))
	for side in [-1.0,1.0]:
		_block(Vector3(side*4.4,3,-10),Vector3(0.8,6,50))
		for index in 7:
			_block(Vector3(side*3.9,2.5,9-index*6),Vector3(0.25,5,0.3))
	_end_wall=_block(Vector3(0,3,-35),Vector3(8,6,0.7))
	_block(Vector3(0,-0.3,-50),Vector3(32,0.6,30))
	_block(Vector3(-16.4,3,-50),Vector3(0.8,6,30))
	_block(Vector3(16.4,3,-50),Vector3(0.8,6,30))
	_block(Vector3(0,3,-65),Vector3(32,6,0.6))
	player=preload("res://actors/player/player.tscn").instantiate()
	player.position=Vector3(0,0.1,9)
	add_child(player)
	player.health.died.connect(_on_player_died)
	if not player.health.death_prevented.is_connected(_on_lethal_prevented):
		player.health.death_prevented.connect(_on_lethal_prevented)
	# 终局回廊 / 完美替身竞技场也安装同一套坠落边界：掉出平台扣 30 点真实生命并
	# 送回上次稳定平台，生命不足时触发复活拦截或深渊坠落死亡演出。
	void_fall=RealmVoid.new()
	void_fall.name="VoidFall"
	void_fall.spawn_fallback=Vector3(0.0,0.0,9.0)
	add_child(void_fall)
	void_fall.setup(player)
	reassembly=BodyReassembly.new()
	reassembly.setup(player)
	reassembly.completed.connect(_reconstituted)
	add_child(reassembly)
	var text:=Label3D.new()
	text.text="返程\n继续向前"
	text.font_size=70
	text.pixel_size=0.009
	text.position=Vector3(0,2.2,-33.8)
	text.modulate=Color("756a55")
	add_child(text)
	_setup_pause_menu()
	_setup_edict_runtime()
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func _setup_pause_menu()->void:
	_settings=GameSettings.new()
	if DisplayServer.get_name()!="headless":
		_settings.load_from(GameSettings.settings_path)
	var ui_layer:=CanvasLayer.new()
	ui_layer.layer=30
	add_child(ui_layer)
	pause_menu=PauseMenu.new()
	ui_layer.add_child(pause_menu)
	pause_menu.setup(_settings,player,null)
	pause_menu.configure_exit_button(RunDirector.active,"进度已保存至本房间起点")
	pause_menu.return_to_title_requested.connect(func()->void:title_requested.emit(self))

func _physics_process(_delta:float)->void:
	if not is_instance_valid(player) or player.health.is_dead():return
	if is_instance_valid(revive_sequence):return
	if player.position.z < -4 and reassembly.phase==BodyReassembly.Phase.IDLE and player.fragments.shards.size()==4:
		reassembly.begin()
	if reconstituted and not duel_started and player.position.z < -38:
		_start_duel()

func _reconstituted()->void:
	reconstituted=true
	if is_instance_valid(_end_wall):_end_wall.queue_free()
	if RunDirector.active:RunDirector.capture_player(player)

func _start_duel()->void:
	if duel_started:return
	var path:="res://levels/climax/doppelganger_spawn.gd"
	if not ResourceLoader.exists(path):return
	duel_started=true
	var duel:Node3D=load(path).new()
	encounter=duel
	duel.position=Vector3(0,0,-50)
	duel.setup(player)
	if "extreme_measures_rank" in duel:
		duel.set("extreme_measures_rank", get_extreme_measures_rank())
	duel.defeated.connect(_duel_defeated)
	add_child(duel)
	if "boss" in duel and is_instance_valid(duel.get("boss")):
		var boss_actor: Node = duel.get("boss")
		if boss_actor.has_method("apply_extreme_measures"):
			boss_actor.call("apply_extreme_measures", get_extreme_measures_rank())
		elif "extreme_measures_rank" in boss_actor:
			boss_actor.set("extreme_measures_rank", get_extreme_measures_rank())
		var dmg_mult := float(edict_snapshot.get("enemy_damage_mult", 1.0))
		if not is_equal_approx(dmg_mult, 1.0) and "realm_damage_scale" in boss_actor:
			boss_actor.set("realm_damage_scale", float(boss_actor.get("realm_damage_scale")) * dmg_mult)
		var haste_mult := float(edict_snapshot.get("enemy_tempo_mult", 1.0))
		if not is_equal_approx(haste_mult, 1.0) and boss_actor.has_method("apply_edict_haste"):
			boss_actor.call("apply_edict_haste", haste_mult)
	duel_requested.emit(player)


func get_extreme_measures_rank() -> int:
	if extreme_measures_rank > 0:
		return clampi(extreme_measures_rank, 0, EdictCatalog.max_rank("h7"))
	return clampi(int(edict_snapshot.get("extreme_measures_rank", 0)), 0, EdictCatalog.max_rank("h7"))


func _setup_edict_runtime() -> void:
	if edict_snapshot.is_empty():
		return
	SimClock.restart()
	extreme_measures_rank = maxi(extreme_measures_rank, int(edict_snapshot.get("extreme_measures_rank", 0)))
	if is_instance_valid(player) and player.health != null:
		player.health.healing_multiplier = clampf(float(edict_snapshot.get("healing_multiplier", 1.0)), 0.0, 10.0)
	var limit_sec := float(edict_snapshot.get("floor_time_limit_sec", 0.0))
	var dps := float(edict_snapshot.get("overtime_dps", EdictCatalog.OVERTIME_DPS))
	floor_timer = EdictFloorTimer.new()
	floor_timer.configure(limit_sec, floor_timer_remaining, dps)
	floor_timer.set_paused(true, SimClock.now())
	var total_h := int(edict_snapshot.get("total_heat", 0))
	if total_h > 0 or floor_timer.enabled:
		edict_overlay = EdictRunOverlay.new()
		edict_overlay.name = "EdictRunOverlay"
		add_child(edict_overlay)
		edict_overlay.update_state(total_h, floor_timer, get_extreme_measures_rank())
	if floor_timer.enabled and not is_instance_valid(_edict_timer_driver):
		_edict_timer_driver = CorridorTimerDriver.new()
		_edict_timer_driver.name = "CorridorTimerDriver"
		_edict_timer_driver.host = self
		add_child(_edict_timer_driver)


func _step_edict_floor_timer() -> void:
	if floor_timer == null or not floor_timer.enabled:
		return
	var now_sec := SimClock.now()
	var active_combat := is_instance_valid(player) and not player.health.is_dead() \
		and duel_started and ending_sequence == null and not get_tree().paused
	if not active_combat:
		floor_timer.set_paused(true, now_sec)
	else:
		if floor_timer.paused:
			floor_timer.set_paused(false, now_sec)
		var dmg := floor_timer.step_sim_clock(now_sec)
		if dmg > 0.0 and is_instance_valid(player) and player.health != null and not player.health.is_dead():
			player.health.apply_true_damage(dmg, null, &"edict_overtime")
	if is_instance_valid(edict_overlay):
		edict_overlay.update_state(int(edict_snapshot.get("total_heat", 0)), floor_timer, get_extreme_measures_rank())


func notify_bounty_claimed(claim: Dictionary) -> void:
	if not bool(claim.get("claimed", false)):
		return
	if not is_instance_valid(edict_overlay):
		edict_overlay = EdictRunOverlay.new()
		edict_overlay.name = "EdictRunOverlay"
		add_child(edict_overlay)
		edict_overlay.update_state(int(edict_snapshot.get("total_heat", 0)), floor_timer, get_extreme_measures_rank())
	edict_overlay.show_bounty_claimed(claim)

func _duel_defeated(crown:Node3D)->void:
	RunDirector.final_duel_defeated(self,encounter.boss)
	duel_defeated.emit(crown)
	var path:="res://levels/climax/reconciliation_sequence.gd"
	if not ResourceLoader.exists(path):return
	var ending:Node3D=load(path).new()
	ending_sequence=ending
	if is_instance_valid(pause_menu):
		pause_menu.close()
		pause_menu.configure_exit_button(false)
		pause_menu.process_mode=Node.PROCESS_MODE_DISABLED
	ending.setup(player,crown)
	ending.finished.connect(RunDirector.finish_campaign)
	add_child(ending)

func _on_player_died(_source:Node)->void:
	if fallen:
		return
	if is_instance_valid(revive_sequence):
		_cancel_revive_sequence()
	fallen = true
	HitStop.restore()
	if is_instance_valid(pause_menu):
		pause_menu.close()
		pause_menu.configure_exit_button(false)
		pause_menu.process_mode = Node.PROCESS_MODE_DISABLED
	if is_instance_valid(edict_overlay):
		edict_overlay.visible = false
	var cause:StringName = &"doppelganger"
	var death_context:Dictionary = player.health.last_damage_context
	if death_context.get("environmental_fatal", false) or death_context.get("environmental_penalty", false):
		cause = StringName(death_context.get("tag", &"abyss"))
	get_tree().paused = false
	if RunDirector.active:
		RunDirector.record_death(cause)
	death_shatter = PlayerDeathShatter.new()
	add_child(death_shatter)
	death_shatter.completed.connect(_on_death_shatter_completed, CONNECT_ONE_SHOT)
	if not death_shatter.begin(player, cause):
		_on_death_shatter_completed()


## 终局战斗 HUD（完美替身战斗窗口内才存在）。
func _climax_hud()->ClimaxCombatHUD:
	if is_instance_valid(encounter) and "hud" in encounter:
		var value:Variant = encounter.get("hud")
		if value is ClimaxCombatHUD:
			return value as ClimaxCombatHUD
	return null


## A lethal hit was converted into HP by a revival talent/keepsake (Defiance etc.).
## A revived void fall keeps the abyss plunge shatter from the falling spot and is
## handed back to solid ground for the reassembly; combat deaths use the normal cut.
func _on_lethal_prevented(restored:float, context:Dictionary)->void:
	if fallen or restored <= 0.0 or is_instance_valid(revive_sequence) or not is_instance_valid(player):
		return
	if context.get("environmental_penalty", false) and is_instance_valid(void_fall):
		_start_revive_cinematic(&"abyss", void_fall)
		return
	_start_revive_cinematic()


func _start_revive_cinematic(cause:StringName = &"combat", boundary:RealmVoid = null)->void:
	if is_instance_valid(revive_sequence) or not is_instance_valid(player) or not player.is_inside_tree():
		return
	if boundary != null:
		boundary.begin_revive_hold()
	HitStop.restore()
	_revive_prev_mouse_mode = Input.mouse_mode
	revive_sequence = PlayerReviveSequence.new()
	add_child(revive_sequence)
	revive_sequence.completed.connect(_on_revive_sequence_completed)
	if not revive_sequence.begin(player, cause, boundary):
		if boundary != null:
			boundary.cancel_revive_hold()
		revive_sequence.queue_free()
		revive_sequence = null
		return
	player.health.grant_revival_invulnerability(
		PlayerReviveSequence.total_duration(cause) + PlayerReviveSequence.POST_REVIVE_GRACE)
	_set_revive_playback_visible(false)


func _on_revive_sequence_completed()->void:
	if is_instance_valid(revive_sequence):
		revive_sequence.queue_free()
		revive_sequence = null
	_set_revive_playback_visible(true)
	Input.mouse_mode = _revive_prev_mouse_mode


func _cancel_revive_sequence()->void:
	if not is_instance_valid(revive_sequence):
		return
	var sequence := revive_sequence
	revive_sequence = null
	sequence.cancel()
	Input.mouse_mode = _revive_prev_mouse_mode
	_set_revive_playback_visible(false)


## 复活过场内收起战斗 HUD 与暂停输入，完成后按当前战斗状态恢复。
func _set_revive_playback_visible(show_combat:bool)->void:
	var hud := _climax_hud()
	if is_instance_valid(hud):
		var resume_combat := false
		if show_combat and is_instance_valid(encounter) and is_instance_valid(hud.boss):
			resume_combat = int(encounter.get("phase")) == DoppelgangerSpawn.Phase.COMBAT and not hud.boss.health.is_dead()
		hud.set_combat_visible(resume_combat)
		if is_instance_valid(hud.pause_menu):
			hud.pause_menu.set_input_blocked(not show_combat)
	if is_instance_valid(pause_menu):
		pause_menu.set_input_blocked(not show_combat)


func _on_death_shatter_completed() -> void:
	HitStop.restore()
	Engine.time_scale = 1.0
	if not is_inside_tree():
		return
	var fade: SceneFade = null
	if DisplayServer.get_name() != "headless":
		fade = SceneFade.new()
		fade.set_alpha(1.0)
		get_tree().root.add_child(fade)
	if RunDirector.active or RunDirector._dead:
		RunDirector.enter_hub("post_death")
	else:
		var hub_scene := load("res://levels/stasis_hub/stasis_hub.tscn") as PackedScene
		if hub_scene != null:
			var hub := hub_scene.instantiate() as StasisHub
			hub.hub_reason = "post_death"
			var tree := get_tree()
			tree.paused = false
			tree.root.add_child(hub)
			tree.current_scene = hub
			queue_free()
	if is_instance_valid(fade):
		fade.reveal(2, 0.34)

func _block(pos:Vector3,size:Vector3)->StaticBody3D:
	var body:=StaticBody3D.new()
	body.position=pos
	body.collision_layer=CollisionLayers.WORLD
	var shape:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=size
	shape.shape=box
	body.add_child(shape)
	var visual:=MeshInstance3D.new()
	var mesh:=BoxMesh.new()
	mesh.size=size
	visual.mesh=mesh
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("e3e4df")
	mat.roughness=0.75
	visual.material_override=mat
	body.add_child(visual)
	add_child(body)
	return body
