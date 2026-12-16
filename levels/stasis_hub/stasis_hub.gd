## The hall owns player interaction and presentation. RunDirector owns departure.
class_name StasisHub
extends Node3D
signal departure_requested
signal title_requested

const DEFAULT_ENV := preload("res://environments/default_env.tres")
const FORGE := preload("res://ui/meta_forge/crown_forge.tscn")
const ARMORY := preload("res://ui/weapon_armory/weapon_armory.tscn")
const KEEPSAKE_CABINET_UI := preload("res://ui/keepsakes/keepsake_cabinet_ui.tscn")
const EDICTS_HEAT_UI := preload("res://ui/edicts/edicts_heat_ui.tscn")
const TITLE_SCENE := "res://ui/game_start.tscn"
const INTERACT_RANGE := 3.0
const GATE_HALF_WIDTH := 2.8
const WHITE := Color("f4f4f3")
const GOLD := Color("9b773d")
const REALM_NAMES := ["怠惰", "恐惧", "愤怒", "悲伤"]
const UNARMED_GATE_PROMPT := "[ 需先武装 ] 请先前往左侧武器陈列台直接拾取一把武器"

enum ArmoryState {
	ON_DISPLAY,
	PICKED_UP,
}

var armory_state: ArmoryState = ArmoryState.ON_DISPLAY
var armory_gallery: ArmoryGallery
var hub_reason := ""
var standalone_departure_scene := ""
var run_count := 0
var last_death_depth := 0
var last_death_cause: StringName
var affordable_upgrade := false
var affordable_weapon_action := false

var _settings := GameSettings.new()
var _base_sensitivity := 0.0
var _forge_crown: CrownModel
var _forge_light: OmniLight3D
var _focused_weapon_id := ""
var _pending_pickup_weapon_id := ""
var _cabinet_parts: Dictionary = {}
var _cabinet_state_sig := ""
var _edict_altar_parts: Dictionary = {}
var _edict_lock_notice_left := 0.0
var _armory_gate_notice_left := 0.0
var _departure_portal: ObsidianAstrolabePortal
var _pending_pickup_vfx := false
var _weapon_hud: EditorialWeaponPanel
var hub_resource_wallet: ResourceWalletHUD
var hub_build_rail: HadesBuildRail
var _pickup_audio: AudioStreamPlayer
var _block_audio: AudioStreamPlayer
var _archive_lectern: ArchiveLectern
var _white: Material
var _stone: Material
var _elapsed := 0.0
var _departing := false
var _hub_ui: CanvasLayer
var _pause_menu: PauseMenu
var _prompt: PanelContainer
var _prompt_label: Label
var _prompt_sub_label: Label
var _archive: StasisArchiveModal
var reassembly: HubBodyReassembly

@onready var player: Player = $Player
@onready var crown: CrownVoiceSystem = $Player/CrownVoiceSystem
@onready var _architecture: Node3D = $Architecture
@onready var _altar: Node3D = $ForgeAltar
@onready var _armory: Node3D = $ArmoryAltar
@onready var _stele: Node3D = $ArchiveStele
@onready var _cabinet: Node3D = $KeepsakeCabinet
@onready var _edict_altar: Node3D = $EdictAltar
@onready var _gate: Node3D = $DepartureGate


func _ready() -> void:
	armory_state = ArmoryState.ON_DISPLAY
	_build_architecture()
	_build_forge()
	_build_armory()
	_build_archive()
	_build_keepsake_cabinet()
	_build_edict_altar()
	_build_gate()
	_build_audio()
	_build_interface()

	player.weapon_held_changed.connect(_on_player_weapon_held_changed)
	player.weapon_equipped.connect(_on_player_weapon_equipped)
	player.set_weapon_held(false)
	player.view_camera.make_current()

	MetaProgression.changed.connect(_refresh_progression)
	_refresh_progression()
	if hub_reason == "post_death":
		_start_post_death_reassembly()
	else:
		_announce_history()


func is_reassembling() -> bool:
	return is_instance_valid(reassembly) and reassembly.is_active()


func _start_post_death_reassembly() -> void:
	if is_instance_valid(reassembly):
		return
	if is_instance_valid(_pause_menu):
		if _pause_menu.is_open():
			_pause_menu.close()
		_pause_menu.process_mode = Node.PROCESS_MODE_DISABLED
	if is_instance_valid(_hub_ui):
		_hub_ui.visible = false
	if is_instance_valid(_prompt):
		_prompt.hide()
	reassembly = HubBodyReassembly.new()
	add_child(reassembly)
	reassembly.completed.connect(_on_reassembly_completed, CONNECT_ONE_SHOT)
	if not reassembly.begin(player):
		_on_reassembly_completed()


func _on_reassembly_completed() -> void:
	if is_instance_valid(_pause_menu):
		_pause_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	if is_instance_valid(_hub_ui):
		_hub_ui.visible = true
	if is_instance_valid(_weapon_hud):
		_weapon_hud.visible = has_picked_weapon()
	_sync_hub_wallet_layout()
	if is_instance_valid(player):
		player.set_cinematic_locked(false)
		if is_instance_valid(player.view_camera):
			player.view_camera.make_current()
	if is_inside_tree() and not get_tree().paused:
		var menu_open := is_instance_valid(_pause_menu) and _pause_menu.is_open()
		if not menu_open:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_announce_history()


func _exit_tree() -> void:
	if is_instance_valid(_pause_menu):
		_pause_menu.process_mode = Node.PROCESS_MODE_ALWAYS
	_clear_pickup_vfx()
	if is_instance_valid(_pickup_audio):
		_pickup_audio.stop()
	if is_instance_valid(_block_audio):
		_block_audio.stop()
	if MetaProgression != null and MetaProgression.changed.is_connected(_refresh_progression):
		MetaProgression.changed.disconnect(_refresh_progression)


func has_picked_weapon() -> bool:
	return armory_state == ArmoryState.PICKED_UP


func confirm_armory_pickup(play_feedback := true, weapon_id := "") -> void:
	var prev_picked := armory_state == ArmoryState.PICKED_UP
	var target_weapon_id := weapon_id if WeaponCatalog.is_valid(weapon_id) else MetaProgression.equipped_weapon
	armory_state = ArmoryState.PICKED_UP
	if is_instance_valid(player):
		MetaProgression.apply_to_player(player)
		if not player.is_weapon_held():
			player.set_weapon_held(true)
	if is_instance_valid(_weapon_hud) and is_instance_valid(player):
		_weapon_hud.setup(player.weapon)
		_weapon_hud.visible = true
	_sync_hub_wallet_layout()
	_armory_gate_notice_left = 0.0
	_sync_departure_portal_state(false)
	_refresh_armory_display()
	var should_play := play_feedback and (not prev_picked or not weapon_id.is_empty())
	if should_play:
		if get_tree() != null and get_tree().paused:
			_pending_pickup_vfx = true
			_pending_pickup_weapon_id = target_weapon_id
		else:
			_play_armory_pickup_feedback(target_weapon_id)


func _on_player_weapon_held_changed(held: bool) -> void:
	if held:
		confirm_armory_pickup(true)


func _on_player_weapon_equipped(_weapon_id: String, _weapon_level: int, _aspect_id: String, _aspect_rank: int) -> void:
	if is_instance_valid(_weapon_hud) and is_instance_valid(player):
		_weapon_hud.setup(player.weapon)


func _build_audio() -> void:
	_pickup_audio = AudioStreamPlayer.new()
	_pickup_audio.name = "ArmoryPickupAudio"
	_pickup_audio.stream = ProceduralAudio.generate("clock_perfect")
	_pickup_audio.volume_db = -9.0
	_pickup_audio.pitch_scale = 1.15
	add_child(_pickup_audio)

	_block_audio = AudioStreamPlayer.new()
	_block_audio.name = "GateBlockAudio"
	_block_audio.stream = ProceduralAudio.generate("hit_block")
	_block_audio.volume_db = -10.0
	add_child(_block_audio)


func _announce_history() -> void:
	if hub_reason != "post_death":
		return
	await get_tree().create_timer(0.4, false).timeout
	if _departing or not is_inside_tree():
		return
	# The room-entry response is written for the upcoming attempt. Preview it
	# here without incrementing the stored count before the player departs.
	crown.configure_history(run_count + 1, last_death_depth, str(last_death_cause))


func _build_architecture() -> void:
	var preset := MonumentOptics.realm_preset("stasis_hub")
	_white = MonumentOptics.make_stone_material(preset["wall"], false)
	_stone = MonumentOptics.make_stone_material(preset["floor"], true)
	var world := WorldEnvironment.new()
	world.name = "HubEnvironment"
	var environment := DEFAULT_ENV.duplicate() as Environment
	MonumentOptics.configure_environment(environment, preset["env"])
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "HubSun"
	MonumentOptics.configure_sun(sun, preset["sun_rot"], preset["sun_color"], preset["sun_energy"], 90.0)
	add_child(sun)
	MonumentOptics.add_volumetric_shaft(
		_architecture, Vector3(-5.0, 12.0, -14.0), Vector3(0.0, 0.5, 1.0),
		Color("ffe2b5"), 9.5, 3.2, 36.0, 34.0, true
	)
	MonumentOptics.add_reflection_probe(_architecture, Vector3(26.0, 16.0, 30.0), Vector3(0.0, 4.5, -2.0), 1.0)

	_slab(_architecture, Vector3(0, -0.35, -2), Vector3(16, 0.7, 22), _stone, true)
	_slab(_architecture, Vector3(0, 3, 8.9), Vector3(16, 6, 0.2), _white)
	_collider(_architecture, Vector3(0, 12, 8.9), Vector3(16, 24, 0.2))
	for side: float in [-1.0, 1.0]:
		_slab(_architecture, Vector3(side * 7.9, 0.65, -2), Vector3(0.2, 1.3, 22), _white)
		# Keep the open colonnade visible while stopping upward dashes at its edge.
		_collider(_architecture, Vector3(side * 8, 12, -2), Vector3(0.2, 24, 22))
		_slab(_architecture, Vector3(side * 7.05, 6.1, -2), Vector3(1.8, 0.6, 22), _white)
		for index in 5:
			var z := 6.2 - 4.1 * index
			_slab(_architecture, Vector3(side * 7.05, 2.95, z), Vector3(1.05, 5.9, 1.1), _white, true)
			_slab(_architecture, Vector3(side * 7.05, 0.12, z), Vector3(1.4, 0.24, 1.45), _white)
		_slab(_architecture, Vector3(side * 2.8, 0.006, -2), Vector3(0.025, 0.01, 17), _white)


func _build_forge() -> void:
	_facet(_altar, Vector3(0, 0.09, 0), 0.76, 0.8, 0.18, 6, _stone)
	_facet(_altar, Vector3(0, 0.6, 0), 0.58, 0.75, 0.84, 6, _white)
	_facet(_altar, Vector3(0, 1.08, 0), 0.48, 0.58, 0.12, 6, _white)
	_collider(_altar, Vector3(0, 0.56, 0), Vector3(1.02, 1.12, 1.02))

	_forge_crown = CrownModel.new()
	_forge_crown.name = "ForgeCrown"
	_forge_crown.position.y = 1.53
	_forge_crown.scale = Vector3.ONE * 1.65
	_altar.add_child(_forge_crown)
	_forge_light = OmniLight3D.new()
	_forge_light.name = "ForgeLight"
	_forge_light.position.y = 1.65
	_forge_light.omni_range = 2.2
	_altar.add_child(_forge_light)


func _build_armory() -> void:
	armory_gallery = ArmoryGallery.new()
	armory_gallery.name = "ArmoryGallery"
	_armory.add_child(armory_gallery)
	armory_gallery.build(_white, _stone)


func _build_archive() -> void:
	_archive_lectern = ArchiveLectern.new()
	_archive_lectern.name = "ArchiveLectern"
	_stele.add_child(_archive_lectern)
	_archive_lectern.build(_white, _stone)


func _build_gate() -> void:
	for side: float in [-1.0, 1.0]:
		_slab(_gate, Vector3(side * 5.4, 3, 0), Vector3(5.2, 6, 0.38), _white)
		_collider(_gate, Vector3(side * 5.4, 12, 0), Vector3(5.2, 24, 0.38))
		_slab(_gate, Vector3(side * 3.24, 2.8, 0.18), Vector3(0.8, 5.6, 0.9), _white, true)
		# Both leaves are already swung toward the passage beyond the lintel.
		_slab(_gate, Vector3(side * 2.98, 2.8, -1.13), Vector3(0.28, 5.6, 2.6), _white, true)
	_slab(_gate, Vector3(0, 5.6, 0.06), Vector3(7.3, 0.66, 0.82), _white, true)
	_world_label(_gate, Vector3(0, 5.6, 0.49), "THRESHOLD / 心智之门", 0.0085)
	_slab(_gate, Vector3(0, 0.008, 0.1), Vector3(5.6, 0.015, 0.21), _white)
	_slab(_gate, Vector3(0, 0.008, -0.65), Vector3(5.6, 0.015, 0.045), _white)
	# Suspended Obsidian Astrolabe Rift seated inside the ceremonial threshold arch.
	_departure_portal = ObsidianAstrolabePortal.new()
	_departure_portal.name = "DepartureAstrolabePortal"
	_departure_portal.position = Vector3(0.0, 0.0, -0.35)
	_departure_portal.configure(
		ObsidianAstrolabePortal.Preset.HUB_THRESHOLD,
		"stasis_hub",
		Color("d8be82"),
		ObsidianAstrolabePortal.PortalState.UNLOCKED if has_picked_weapon() else ObsidianAstrolabePortal.PortalState.LOCKED,
		0.0
	)
	_gate.add_child(_departure_portal)


func _sync_departure_portal_state(instant := false) -> void:
	if not is_instance_valid(_departure_portal):
		return
	var target_state := ObsidianAstrolabePortal.PortalState.UNLOCKED if has_picked_weapon() else ObsidianAstrolabePortal.PortalState.LOCKED
	_departure_portal.set_state(target_state, instant)


func _build_interface() -> void:
	var ui := CanvasLayer.new()
	ui.name = "HubInterface"
	ui.layer = 10
	add_child(ui)
	_hub_ui = ui
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	center.offset_top = -244
	center.offset_bottom = -152
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(center)
	_prompt = PanelContainer.new()
	_prompt.name = "InteractionPrompt"
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.add_theme_stylebox_override("panel", EditorialStyle.plaque(
		EditorialStyle.PAPER, EditorialStyle.INK, 1, Vector2(3, 3), Color(EditorialStyle.INK, 0.75), 18, 10))
	center.add_child(_prompt)
	var prompt_box := VBoxContainer.new()
	prompt_box.add_theme_constant_override("separation", 3)
	prompt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.add_child(prompt_box)
	_prompt_label = EditorialStyle.make_label("", 22, EditorialStyle.INK, 700)
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_box.add_child(_prompt_label)
	_prompt_sub_label = EditorialStyle.make_label("", 15, Color(EditorialStyle.INK, 0.72), 500)
	_prompt_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_sub_label.visible = false
	prompt_box.add_child(_prompt_sub_label)
	_prompt.hide()

	_archive = StasisArchiveModal.new()
	_archive.name = "StasisArchiveModal"
	ui.add_child(_archive)

	_weapon_hud = EditorialWeaponPanel.new()
	_weapon_hud.name = "HubWeaponPanel"
	_weapon_hud.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_weapon_hud.offset_left = -272
	_weapon_hud.offset_top = -98
	_weapon_hud.offset_right = -28
	_weapon_hud.offset_bottom = -22
	_weapon_hud.size = Vector2(244, 76)
	_weapon_hud.visible = false
	ui.add_child(_weapon_hud)
	_weapon_hud.setup(player.weapon)

	hub_resource_wallet = ResourceWalletHUD.new()
	hub_resource_wallet.name = "HubResourceWallet"
	hub_resource_wallet.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	hub_resource_wallet.size = Vector2(228, 168)
	ui.add_child(hub_resource_wallet)
	hub_resource_wallet.setup_hub()
	_sync_hub_wallet_layout()

	hub_build_rail = HadesBuildRail.new()
	hub_build_rail.name = "HubBuildRail"
	hub_build_rail.anchor_left = 0.0
	hub_build_rail.anchor_right = 0.0
	hub_build_rail.anchor_top = 0.5
	hub_build_rail.anchor_bottom = 0.5
	hub_build_rail.offset_left = 18.0
	hub_build_rail.offset_right = 110.0
	hub_build_rail.offset_top = -80.0
	hub_build_rail.offset_bottom = 80.0
	ui.add_child(hub_build_rail)
	hub_build_rail.bind_hub()

	var pause_menu := PauseMenu.new()
	pause_menu.name = "PauseMenu"
	ui.add_child(pause_menu)
	_pause_menu = pause_menu
	if DisplayServer.get_name() != "headless":
		_settings.load_from(GameSettings.settings_path)
	_base_sensitivity = player.mouse_sensitivity
	_settings.changed.connect(_apply_settings)
	_apply_settings()
	pause_menu.setup(_settings, player)
	pause_menu.configure_exit_button(true)
	pause_menu.return_to_title_requested.connect(_on_title_requested)


func _apply_settings() -> void:
	player.set_look_sensitivity(_base_sensitivity * _settings.mouse_sensitivity, _settings.ads_sensitivity)
	KeyBindings.apply(_settings.bindings)


func _refresh_progression() -> void:
	MetaProgression.apply_to_player(player)
	affordable_upgrade = MetaProgression.has_affordable_upgrade()
	affordable_weapon_action = MetaProgression.has_affordable_weapon_action()
	_forge_light.light_color = GOLD if affordable_upgrade else WHITE
	_refresh_armory_display()
	_refresh_keepsake_cabinet()
	_refresh_edict_altar_visual()
	_update_forge_visual()
	_update_armory_visual(0.0)
	_update_cabinet_visual()
	if is_instance_valid(hub_resource_wallet):
		hub_resource_wallet.refresh()
	if is_instance_valid(hub_build_rail):
		hub_build_rail.refresh()

	if is_instance_valid(_archive_lectern):
		_archive_lectern.apply_archive_state(MetaProgression.archive_snapshot())


func _sync_hub_wallet_layout() -> void:
	if not is_instance_valid(hub_resource_wallet):
		return
	var weapon_shown := is_instance_valid(_weapon_hud) and _weapon_hud.visible
	var bottom_off := -106.0 if weapon_shown else -26.0
	hub_resource_wallet.offset_left = -256.0
	hub_resource_wallet.offset_right = -28.0
	hub_resource_wallet.offset_bottom = bottom_off
	hub_resource_wallet.offset_top = bottom_off - 168.0


func _update_forge_visual() -> void:
	var pulse := 0.5 + 0.5 * sin(_elapsed * 2.2)
	_forge_crown.position.y = 1.53 + 0.055 * sin(_elapsed * 1.6)
	_forge_crown.rotation.y = _elapsed * 0.32
	_forge_crown.set_emission_strength(lerpf(0.46, 0.96, pulse) if affordable_upgrade else 0.15)
	_forge_light.light_energy = lerpf(0.45, 0.95, pulse) if affordable_upgrade else 0.18


func _refresh_armory_display() -> void:
	if is_instance_valid(armory_gallery):
		armory_gallery.refresh(MetaProgression, has_picked_weapon())


func _build_keepsake_cabinet() -> void:
	if not is_instance_valid(_cabinet):
		return
	_cabinet_parts = KeepsakeVisuals.build_stasis_cabinet(_cabinet, _white, _stone)
	_collider(_cabinet, Vector3(0.0, 1.55, -0.10), Vector3(2.86, 3.10, 1.15))


func _build_edict_altar() -> void:
	if not is_instance_valid(_edict_altar):
		return
	_edict_altar_parts = EdictAltarVisuals.build_altar(_edict_altar, _white)


func _refresh_keepsake_cabinet() -> void:
	if _cabinet_parts.is_empty():
		return
	var eq_id := MetaProgression.equipped_keepsake
	var eq_rank := MetaProgression.keepsake_rank(eq_id)
	var sig_parts: Array[String] = [eq_id]
	for id in KeepsakeCatalog.IDS:
		sig_parts.append("%s:%d:%d" % [id, 1 if MetaProgression.is_keepsake_unlocked(id) else 0, MetaProgression.keepsake_rank(id)])
	var sig := "|".join(sig_parts)
	if sig == _cabinet_state_sig:
		return
	_cabinet_state_sig = sig

	var slot_anchors: Dictionary = _cabinet_parts.get("slot_anchors", {})
	var slot_trims: Dictionary = _cabinet_parts.get("slot_trim_mats", {})
	for id in KeepsakeCatalog.IDS:
		var anchor := slot_anchors.get(id) as Node3D
		if is_instance_valid(anchor):
			for child in anchor.get_children():
				anchor.remove_child(child)
				child.queue_free()
			var unlocked := MetaProgression.is_keepsake_unlocked(id)
			var rank := MetaProgression.keepsake_rank(id)
			var relic := KeepsakeVisuals.build_keepsake_relic(id, unlocked, rank, 0.92 if id == eq_id else 0.78)
			anchor.add_child(relic)
		var trim := slot_trims.get(id) as StandardMaterial3D
		if trim != null:
			var active_slot := id == eq_id
			var accent := KeepsakeCatalog.accent_color(id)
			trim.albedo_color = Color("e2b15a") if active_slot else (accent.lerp(Color("987941"), 0.55) if MetaProgression.is_keepsake_unlocked(id) else Color("3a3e49"))
			trim.emission_enabled = active_slot
			trim.emission = accent
			trim.emission_energy_multiplier = 0.65 if active_slot else 0.0

	var featured := _cabinet_parts.get("featured_anchor") as Node3D
	if is_instance_valid(featured):
		for child in featured.get_children():
			featured.remove_child(child)
			child.queue_free()
		featured.add_child(KeepsakeVisuals.build_keepsake_relic(eq_id, true, eq_rank, 1.12))

	var subtitle := _cabinet_parts.get("subtitle") as Label3D
	if is_instance_valid(subtitle):
		subtitle.text = "%s · %s" % [KeepsakeCatalog.display_name(eq_id), KeepsakeCatalog.stars_text(eq_rank)]
	var light := _cabinet_parts.get("light") as OmniLight3D
	if is_instance_valid(light):
		light.light_color = KeepsakeCatalog.accent_color(eq_id).lerp(Color("f4dcb0"), 0.6)


func _update_cabinet_visual() -> void:
	if _cabinet_parts.is_empty():
		return
	var featured := _cabinet_parts.get("featured_anchor") as Node3D
	if is_instance_valid(featured):
		featured.position.y = 1.28 + 0.04 * sin(_elapsed * 1.7)
		featured.rotation.y = _elapsed * 0.48
	var slot_anchors: Dictionary = _cabinet_parts.get("slot_anchors", {})
	var idx := 0
	for id in KeepsakeCatalog.IDS:
		var anchor := slot_anchors.get(id) as Node3D
		if is_instance_valid(anchor):
			anchor.rotation.y = sin(_elapsed * 0.8 + float(idx) * 0.65) * 0.24
		idx += 1
	var light := _cabinet_parts.get("light") as OmniLight3D
	if is_instance_valid(light):
		light.light_energy = 0.82 + 0.14 * sin(_elapsed * 2.0)


func _update_armory_visual(delta := 0.0) -> void:
	if is_instance_valid(armory_gallery):
		armory_gallery.step(delta, _elapsed, _armory_gate_notice_left, _focused_weapon_id)


func _clear_pickup_vfx() -> void:
	if is_instance_valid(armory_gallery):
		armory_gallery.clear_vfx()


func _play_armory_pickup_feedback(weapon_id := "") -> void:
	var target_id := weapon_id if WeaponCatalog.is_valid(weapon_id) else MetaProgression.equipped_weapon
	if is_instance_valid(armory_gallery):
		armory_gallery.play_pickup_vfx(target_id)
	if is_instance_valid(_pickup_audio) and is_inside_tree():
		_pickup_audio.play()


func _block_unarmed_departure() -> void:
	_armory_gate_notice_left = 2.8
	if is_instance_valid(player):
		player.cancel_forced_movement()
		if player.position.z < _gate.position.z + 0.45:
			player.position = Vector3(player.position.x, player.position.y, _gate.position.z + 0.45)
			player.reset_physics_interpolation()
		player.velocity.z = maxf(player.velocity.z, 0.0)
	if is_instance_valid(_prompt) and is_instance_valid(_prompt_label):
		_prompt_label.text = UNARMED_GATE_PROMPT
		if is_instance_valid(_prompt_sub_label):
			_prompt_sub_label.visible = false
		_prompt.visible = true
	if is_instance_valid(_block_audio) and is_inside_tree():
		_block_audio.play()


func _physics_process(delta: float) -> void:
	if _departing:
		return
	if _pending_pickup_vfx and not get_tree().paused:
		_pending_pickup_vfx = false
		var pending_id := _pending_pickup_weapon_id
		_pending_pickup_weapon_id = ""
		_play_armory_pickup_feedback(pending_id)
	_elapsed += delta
	if _armory_gate_notice_left > 0.0:
		_armory_gate_notice_left = maxf(0.0, _armory_gate_notice_left - delta)
	if is_reassembling():
		_focused_weapon_id = ""
		_update_forge_visual()
		_update_armory_visual(delta)
		_update_cabinet_visual()
		if is_instance_valid(_archive_lectern):
			_archive_lectern.update_motion(_elapsed)
		EdictAltarVisuals.update_motion(_edict_altar_parts, _elapsed)
		if is_instance_valid(_prompt):
			_prompt.hide()
		return

	var point := player.position
	if point.z < _gate.position.z - 0.7 and absf(point.x) < GATE_HALF_WIDTH:
		if not has_picked_weapon():
			_block_unarmed_departure()
		else:
			_request_departure()
			return

	var target := _interaction_target()
	_update_forge_visual()
	_update_armory_visual(delta)
	_update_cabinet_visual()
	if is_instance_valid(_archive_lectern):
		_archive_lectern.update_motion(_elapsed)
	EdictAltarVisuals.update_motion(_edict_altar_parts, _elapsed)
	if _edict_lock_notice_left > 0.0:
		_edict_lock_notice_left = maxf(0.0, _edict_lock_notice_left - delta)

	_prompt.visible = target != null or _armory_gate_notice_left > 0.0
	if is_instance_valid(_prompt_sub_label):
		_prompt_sub_label.visible = false
	if target == _altar:
		_prompt_label.text = "[ %s ] 皇冠锻造台" % KeyHint.of("interact")
	elif not _focused_weapon_id.is_empty() and is_instance_valid(armory_gallery) and target == armory_gallery.slot_node(_focused_weapon_id):
		var lines := armory_gallery.prompt_lines_for(_focused_weapon_id, MetaProgression, has_picked_weapon())
		_prompt_label.text = str(lines.get("primary", ""))
		var sub := str(lines.get("secondary", ""))
		if is_instance_valid(_prompt_sub_label) and not sub.is_empty():
			_prompt_sub_label.text = sub
			_prompt_sub_label.visible = true
	elif target == _stele:
		_prompt_label.text = "[ %s ] 心象档案与赐福图鉴" % KeyHint.of("interact")
	elif target == _cabinet:
		var eq_id := MetaProgression.equipped_keepsake
		_prompt_label.text = "[ %s ] 心锚陈列柜（当前：%s %s）" % [
			KeyHint.of("interact"),
			KeepsakeCatalog.display_name(eq_id),
			KeepsakeCatalog.stars_text(MetaProgression.keepsake_rank(eq_id)),
		]
	elif target == _edict_altar:
		if MetaProgression.is_edicts_unlocked():
			var h := MetaProgression.selected_total_heat()
			var next_t := MetaProgression.active_bounty_tier()
			var tier_text := "16 档全清" if next_t <= 0 else ("下档赏金 Heat %d" % next_t)
			_prompt_label.text = "[ %s ] 完美主义戒律祭坛（当前 Heat %d · %s）" % [KeyHint.of("interact"), h, tier_text]
		else:
			_prompt_label.text = "[ 锁定 ] 完美主义戒律祭坛 · 首次与傲慢和解通关后解锁"
	elif target == _gate:
		_prompt_label.text = UNARMED_GATE_PROMPT if not has_picked_weapon() else ("[ %s ] 穿过心智之门 · 开启挑战" % KeyHint.of("interact"))
	elif _armory_gate_notice_left > 0.0:
		_prompt_label.text = UNARMED_GATE_PROMPT


func _refresh_edict_altar_visual() -> void:
	if _edict_altar_parts.is_empty():
		return
	var unlocked := MetaProgression.is_edicts_unlocked()
	var total_h := MetaProgression.selected_total_heat()
	var active_count := 0
	for eid in EdictCatalog.ORDER:
		if MetaProgression.edict_rank(eid) > 0:
			active_count += 1
	EdictAltarVisuals.apply_state(_edict_altar_parts, unlocked, total_h, active_count, MetaProgression.active_bounty_tier())


func _interaction_target() -> Node3D:
	_focused_weapon_id = ""
	var forward := player.view_forward()
	var flat_fwd := Vector2(forward.x, forward.z)
	if flat_fwd.length_squared() > 0.0001:
		flat_fwd = flat_fwd.normalized()

	var best_station: Node3D = null
	var best_station_score := -INF
	for target: Node3D in [_altar, _stele, _cabinet, _edict_altar, _gate]:
		if not is_instance_valid(target):
			continue
		var offset := target.global_position - player.global_position
		var range_limit := INTERACT_RANGE + (0.6 if (target == _cabinet or target == _edict_altar) else 0.0)
		if offset.length_squared() > range_limit * range_limit:
			continue
		if target == _gate:
			if absf(offset.x) >= GATE_HALF_WIDTH:
				continue
			var gate_pt := Vector3(
				clampf(player.global_position.x, -GATE_HALF_WIDTH, GATE_HALF_WIDTH),
				target.global_position.y,
				target.global_position.z
			)
			var gate_off := Vector2(gate_pt.x - player.global_position.x, gate_pt.z - player.global_position.z)
			var gate_dist := gate_off.length()
			if gate_dist < 0.001:
				continue
			var gate_dot := flat_fwd.dot(gate_off / gate_dist)
			if gate_dot > 0.45:
				var gate_score := gate_dot - gate_dist * 0.14
				if gate_score > best_station_score:
					best_station_score = gate_score
					best_station = target
			continue
		var flat_off := Vector2(offset.x, offset.z)
		var dist := flat_off.length()
		if dist < 0.001:
			continue
		var dot := flat_fwd.dot(flat_off / dist)
		if dot > 0.45:
			var score := dot - dist * 0.14
			if score > best_station_score:
				best_station_score = score
				best_station = target

	if is_instance_valid(armory_gallery):
		var slot_id := armory_gallery.pick_target_slot(player.global_position, forward, INTERACT_RANGE)
		if not slot_id.is_empty():
			var slot_node := armory_gallery.slot_node(slot_id)
			if is_instance_valid(slot_node):
				var off := slot_node.global_position - player.global_position
				var flat_off := Vector2(off.x, off.z)
				var dist := flat_off.length()
				var slot_score := (flat_fwd.dot(flat_off / maxf(dist, 0.001))) - dist * 0.14
				if best_station == null or slot_score >= best_station_score:
					_focused_weapon_id = slot_id
					return slot_node

	return best_station


func _unhandled_input(event: InputEvent) -> void:
	if _departing or is_reassembling() or get_tree().paused or event.is_echo():
		return
	var is_primary := event.is_action_pressed("interact")
	var is_inspect := event.is_action_pressed("reconcile")
	if not is_primary and not is_inspect:
		return
	var target := _interaction_target()
	if target == null:
		return
	if not _focused_weapon_id.is_empty() and is_instance_valid(armory_gallery) and target == armory_gallery.slot_node(_focused_weapon_id):
		get_viewport().set_input_as_handled()
		_prompt.hide()
		_interact_armory_slot(_focused_weapon_id, is_inspect)
		return
	if not is_primary:
		return
	get_viewport().set_input_as_handled()
	_prompt.hide()
	if target == _altar:
		var forge := FORGE.instantiate() as CrownForge
		forge.name = "CrownForge"
		add_child(forge)
		forge.setup(MetaProgression, player)
		forge.closed.connect(_refresh_progression, CONNECT_ONE_SHOT)
	elif target == _stele:
		_archive.setup(MetaProgression.archive_snapshot(), MetaProgression.discovered_boons)
		_archive.try_open()
	elif target == _cabinet:
		open_keepsake_cabinet()
	elif target == _edict_altar:
		if MetaProgression.is_edicts_unlocked():
			open_edicts_panel()
		else:
			_edict_lock_notice_left = 2.0
			_prompt.visible = true
			_prompt_label.text = "[ 锁定 ] 首次与傲慢和解通关后解锁完美主义戒律"
	else:
		_request_departure()


func _interact_armory_slot(weapon_id: String, inspect_only: bool) -> void:
	if not is_instance_valid(armory_gallery):
		open_armory(weapon_id)
		return
	if inspect_only:
		open_armory(weapon_id)
		return
	match armory_gallery.slot_state(weapon_id):
		ArmoryGallery.SlotState.EQUIPPED_HELD:
			open_armory(weapon_id)
		ArmoryGallery.SlotState.AVAILABLE_ON_DISPLAY:
			if not has_picked_weapon() and MetaProgression.equipped_weapon == weapon_id:
				confirm_armory_pickup(true, weapon_id)
			elif MetaProgression.equip_weapon(weapon_id):
				confirm_armory_pickup(true, weapon_id)
			else:
				open_armory(weapon_id)
		ArmoryGallery.SlotState.LOCKED_AFFORDABLE:
			if MetaProgression.unlock_weapon(weapon_id):
				if MetaProgression.equip_weapon(weapon_id):
					confirm_armory_pickup(true, weapon_id)
				else:
					_refresh_progression()
			else:
				open_armory(weapon_id)
		_:
			open_armory(weapon_id)


func open_armory(initial_weapon_id := "") -> WeaponArmory:
	if is_instance_valid(_prompt):
		_prompt.hide()
	var armory := ARMORY.instantiate() as WeaponArmory
	armory.name = "WeaponArmory"
	add_child(armory)
	armory.setup(MetaProgression, player)
	if not initial_weapon_id.is_empty() and WeaponCatalog.is_valid(initial_weapon_id):
		armory.select_weapon(initial_weapon_id)
	armory.weapon_selected.connect(_on_armory_weapon_selected)
	armory.closed.connect(_on_armory_closed, CONNECT_ONE_SHOT)
	return armory


func _on_armory_weapon_selected(weapon_id: String, _aspect_id: String) -> void:
	confirm_armory_pickup(true, weapon_id)


func _on_armory_closed() -> void:
	_refresh_progression()
	if _pending_pickup_vfx and not get_tree().paused:
		_pending_pickup_vfx = false
		var pending_id := _pending_pickup_weapon_id
		_pending_pickup_weapon_id = ""
		_play_armory_pickup_feedback(pending_id)


func open_edicts_panel() -> EdictsHeatUI:
	if not MetaProgression.is_edicts_unlocked():
		return null
	if is_instance_valid(_prompt):
		_prompt.hide()
	var ui := EDICTS_HEAT_UI.instantiate() as EdictsHeatUI
	ui.name = "EdictsHeatUI"
	add_child(ui)
	ui.setup(MetaProgression, player)
	ui.closed.connect(_refresh_progression, CONNECT_ONE_SHOT)
	return ui


func open_keepsake_cabinet() -> KeepsakeCabinetUI:
	if is_instance_valid(_prompt):
		_prompt.hide()
	var cabinet_ui := KEEPSAKE_CABINET_UI.instantiate() as KeepsakeCabinetUI
	cabinet_ui.name = "KeepsakeCabinetUI"
	add_child(cabinet_ui)
	cabinet_ui.setup(MetaProgression, player, KeepsakeCabinetUI.Mode.HUB, true)
	cabinet_ui.closed.connect(_refresh_progression, CONNECT_ONE_SHOT)
	return cabinet_ui


func _request_departure() -> void:
	if _departing:
		return
	if not has_picked_weapon():
		_block_unarmed_departure()
		return
	_departing = true
	_prompt.hide()
	departure_requested.emit()
	if departure_requested.get_connections().is_empty():
		_standalone_depart.call_deferred()


func _standalone_depart() -> void:
	if not is_inside_tree() or get_tree().current_scene != self:
		return
	if not standalone_departure_scene.is_empty():
		RunState.start_new_run()
		get_tree().paused = false
		get_tree().change_scene_to_file(standalone_departure_scene)
		return
	RunDirector._depart_from_hub(self)


func _on_title_requested() -> void:
	title_requested.emit()
	if title_requested.get_connections().is_empty() and is_inside_tree() and get_tree().current_scene == self:
		_standalone_return_to_title.call_deferred()


func _standalone_return_to_title() -> void:
	if not is_inside_tree() or get_tree().current_scene != self:
		return
	RunState.clear_fixture()
	RunState.start_new_run()
	var title := (load(TITLE_SCENE) as PackedScene).instantiate()
	title.set("allow_cli_bypass", false)
	var tree := get_tree()
	tree.paused = false
	tree.root.add_child(title)
	tree.current_scene = title
	queue_free()


func allow_departure_retry() -> void:
	# Move clear of the automatic trigger if beginning the new run failed.
	if player.position.z < _gate.position.z:
		player.recover_from_fall(_gate.position + Vector3(0, 0.02, 1.4))
	_departing = false


func _slab(parent: Node3D, point: Vector3, size: Vector3, material: Material,
		solid := false) -> MeshInstance3D:
	var slab := CrownModel.slab(size, material)
	slab.position = point
	parent.add_child(slab)
	if solid:
		_collider(parent, point, size)
	return slab


func _collider(parent: Node3D, point: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = point
	body.collision_layer = CollisionLayers.WORLD
	body.collision_mask = 0
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)


func _facet(parent: Node3D, point: Vector3, top: float, bottom: float, height: float,
		sides: int, material: Material) -> MeshInstance3D:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_smooth_group(-1)
	var rise := Vector3.UP * height * 0.5
	for index in sides:
		var angle := TAU * index / sides
		var next := TAU * (index + 1) / sides
		var from := Vector3(cos(angle), 0, sin(angle))
		var to := Vector3(cos(next), 0, sin(next))
		var a := from * bottom - rise
		var b := to * bottom - rise
		var c := to * top + rise
		var d := from * top + rise
		for vertex: Vector3 in [a, b, c, a, c, d, rise, d, c, -rise, b, a]:
			mesh.add_vertex(vertex)
	mesh.generate_normals()
	var instance := MeshInstance3D.new()
	instance.mesh = mesh.commit()
	instance.material_override = material
	instance.position = point
	parent.add_child(instance)
	return instance


func _world_label(parent: Node3D, point: Vector3, content: String, pixel_size: float) -> void:
	var label := Label3D.new()
	label.text = content
	label.font = EditorialStyle.font_sans(700)
	label.font_size = 40
	label.pixel_size = pixel_size
	label.outline_size = 0
	label.modulate = EditorialStyle.INK
	label.position = point
	parent.add_child(label)
