class_name TitleScreen
extends Control

signal action_requested(action: Action)

enum Action { START, RESET, RESUME, HUB, ABANDON }
enum LogoVariant { V1_CHAMPAGNE, V2_OBSIDIAN }

const TAGLINE := "在停摆的那一刻，醒来。"
const RECONCILED_TAGLINE := "不再完美，但终于完整。"
const REALM_NAMES := ["怠惰", "恐惧", "愤怒", "悲伤"]
const CROWN_HOVER := 0.14
const PIP_UNLIT := Color("282e3a")
const LOGO_V1: Texture2D = preload("res://assets/ui/title/logo_mindfreak_v1.png")
const LOGO_V2: Texture2D = preload("res://assets/ui/title/logo_mindfreak_v2.png")
const PISTOL_SCENE: PackedScene = preload("res://weapons/obsidian_pistol/obsidian_pistol_view.tscn")

const DUST_COUNT := 56
const MENU_TEXT_REST := Color(0.89, 0.86, 0.80, 0.94)
const MENU_TEXT_PRIMARY := Color(0.97, 0.91, 0.76, 1.0)
const MENU_TEXT_ACTIVE := Color(1.0, 0.90, 0.62, 1.0)


class _PortraitStanceModifier extends SkeletonModifier3D:
	## Blends the live idle breathing animation with a poised armed ready stance
	## sampled from Aiming_1 so the protagonist holds the obsidian crystal pistol cleanly.
	var bone_targets: Array[Dictionary] = []

	func _process_modification() -> void:
		var skel := get_skeleton()
		if skel == null:
			return
		for entry in bone_targets:
			var idx: int = entry.idx
			var target: Quaternion = entry.rot
			var weight: float = entry.weight
			var cur := skel.get_bone_pose_rotation(idx)
			skel.set_bone_pose_rotation(idx, cur.slerp(target, weight))

## Switch between Logo V1 (bright champagne crystal) and Logo V2 (obsidian gold-veined crystal).
@export var logo_variant: LogoVariant = LogoVariant.V1_CHAMPAGNE:
	set(value):
		logo_variant = value
		_apply_logo_variant()

@onready var _gallery: Node3D = $Gallery
@onready var _portrait: Node3D = $Gallery/Portrait
@onready var _body: ProtagonistBody = $Gallery/Portrait/Body
@onready var _camera: Camera3D = $Gallery/Camera
@onready var _crown_light: OmniLight3D = $Gallery/Portrait/CrownLight
var _crown: CrownModel
var _pistol_mount: BoneAttachment3D
var _pistol: ObsidianPistolView
var _pistol_light: OmniLight3D
var _dust_mesh: MultiMeshInstance3D
var _dust_seeds: Array[Dictionary] = []
var _flow: KintsugiFlow
var _time := 0.0
var _parallax := Vector2.ZERO
var _camera_rest: Vector3
var _portrait_base_rot_y := 0.0
var _settings := GameSettings.new()
var _logo_rect: TextureRect
var _menu: VBoxContainer
var _options: VBoxContainer
var _tagline: Label
var _summary: Label
var _summary_well: PanelContainer
var _error: Label
var _primary: Button
var _buttons: Dictionary = {}
var _pips: Array[ColorRect] = []
var _pip_row: HBoxContainer
var _pip_tray: PanelContainer
var _pause_menu: PauseMenu
var _confirmation: ConfirmationDialog
var _confirm_action: Action
var _primary_action: Action
var _modal_focus: Button


func _ready() -> void:
	CrystalStyle.apply_theme(self)
	_apply_cli_logo_override()
	_build_gallery()
	_mount_protagonist_gear()
	_build_menu()
	_camera_rest = _camera.position
	_portrait_base_rot_y = _portrait.rotation.y
	_crown = CrownModel.new()
	_crown.show_when_worn = true
	_body.add_child(_crown)
	_settings.load_from(GameSettings.settings_path)
	_pause_menu.setup(_settings)
	_settings.changed.connect(_apply_motion)
	MetaProgression.changed.connect(refresh_from_store.bind(MetaProgression))
	refresh_from_store(MetaProgression)
	_apply_motion()
	resized.connect(_position_gallery)
	_position_gallery()
	_primary.grab_focus()


func set_logo_variant(variant: LogoVariant) -> void:
	logo_variant = variant


func get_logo_texture() -> Texture2D:
	return _logo_rect.texture if is_instance_valid(_logo_rect) else null


func refresh_from_store(store: MetaProgressionStore) -> void:
	var archive := store.archive_snapshot()
	var reconciled: bool = archive.reconciled
	var defeated: Array = archive.defeated_realms
	var crowned := store.opening_completed or reconciled
	var level := clampi(defeated.size(), 0, 4) if crowned and not reconciled else 0
	if reconciled:
		if not is_instance_valid(_flow):
			_flow = KintsugiFlow.attach(_body, BodyReassembly.COLORS)
			_flow.reduced_motion = _settings.reduced_motion
	else:
		if is_instance_valid(_flow):
			_body.remove_child(_flow)
			_flow.queue_free()
			_flow = null
		_body.set_fracture_level(level)
	_crown.set_worn(crowned)
	_crown.set_emission_strength(0.55 if reconciled else 0.5 * pow(2.4, level))
	_crown_light.light_energy = clampf(_crown.emission_strength * 0.14 + 0.32, 0.38, 1.35)
	_tagline.text = RECONCILED_TAGLINE if reconciled else TAGLINE
	_pip_row.visible = crowned
	if is_instance_valid(_pip_tray):
		_pip_tray.visible = crowned
	for index in _pips.size():
		var lit := crowned and (reconciled or defeated.has(index))
		_pips[index].color = BodyReassembly.COLORS[index] if lit else PIP_UNLIT
	_update_pose()

	var has_profile := store.has_profile()
	var checkpoint := store.active_run
	_buttons.Reset.visible = has_profile
	_buttons.Abandon.visible = not checkpoint.is_empty()
	if not checkpoint.is_empty():
		_primary_action = Action.RESUME
		_primary.text = "继续当前挑战"
		var floor_index: int = checkpoint.floor_index
		_summary.text = "终局返程回廊" if floor_index == 4 else _checkpoint_summary(checkpoint, floor_index)
	elif has_profile:
		_primary_action = Action.HUB
		_primary.text = "继续游戏"
		_summary.text = "静滞之门 · 第 %d 次 · %d/4 心魔 · %d 碎屑" % [
			store.history.run_count, defeated.size(), store.will_shards]
	else:
		_primary_action = Action.START
		_primary.text = "开始游戏"
		_summary.text = ""
	var has_summary := not _summary.text.is_empty()
	_summary.visible = has_summary
	if is_instance_valid(_summary_well):
		_summary_well.visible = has_summary
	_link_focus()


## Resume caption. The sanctuary occupies slot five (index 4) while Sloth lives,
## so the same floor reads /6 with rest and collapses to /5 once Sloth is lost.
func _checkpoint_summary(checkpoint: Dictionary, floor_index: int) -> String:
	var realm_name: String = REALM_NAMES[checkpoint.order[floor_index]]
	var room_value := int(checkpoint.room_index)
	var room_type := str(checkpoint.get("room_type", "combat"))
	var has_rest := not (checkpoint.deprivations as Array).any(
		func(value: Variant) -> bool: return int(value) == 0)
	var total := 6 if has_rest else 5
	var kind := "房"
	if room_type == "shop":
		kind = "补给站"
	elif bool(checkpoint.get("is_miniboss", false)) or room_type == "miniboss":
		kind = "精英试炼"
	if has_rest:
		var number := clampi(room_value + 1, 1, 6)
		if room_value == 4:
			kind = "休息室"
		elif room_value == 5:
			kind = "首领"
		return "第 %d 层 · %s %s %d/%d" % [floor_index + 1, realm_name, kind, number, total]
	var number := clampi(room_value + 1, 1, 5)
	if room_value >= 5:
		number = 5
		kind = "首领"
	return "第 %d 层 · %s %s %d/%d" % [floor_index + 1, realm_name, kind, number, total]


func bust_state() -> Dictionary:
	return {
		"crown_hovering": not _crown.worn,
		"crown_emission": _crown.emission_strength,
		"fracture_level": _body.fracture_level,
		"kintsugi": is_instance_valid(_flow),
		"tagline": _tagline.text,
		"lit_realms": _pips.filter(func(pip: ColorRect): return pip.color != PIP_UNLIT).size(),
		"has_pistol": is_instance_valid(_pistol),
		"logo_variant": logo_variant,
	}


func reduced_motion_enabled() -> bool:
	return _settings.reduced_motion


func set_routing(routing: bool) -> void:
	_options.process_mode = Node.PROCESS_MODE_DISABLED if routing else Node.PROCESS_MODE_INHERIT
	_pause_menu.process_mode = Node.PROCESS_MODE_DISABLED if routing else Node.PROCESS_MODE_ALWAYS
	for button: Button in _buttons.values():
		button.disabled = routing
	if not routing:
		_primary.grab_focus()


func show_error(message: String) -> void:
	_error.text = "无法进入，请重试。" if message.is_empty() else message
	_error.show()


func _position_gallery() -> void:
	var aspect := size.x / maxf(size.y, 1.0)
	# Keep the protagonist anchored squarely in the right 55% across 16:9 / 16:10 / 21:9 viewports.
	_camera.h_offset = -0.32 * aspect
	_update_pose()


func _process(delta: float) -> void:
	_time += delta
	var denom := Vector2(maxf(size.x, 1.0), maxf(size.y, 1.0))
	var pointer := get_local_mouse_position() / denom - Vector2(0.5, 0.5)
	var target := pointer.clamp(-Vector2.ONE, Vector2.ONE) * Vector2(0.055, 0.032)
	_parallax = _parallax.lerp(target, 1.0 - exp(-delta * 3.8))
	_update_pose()
	_update_dust()


func _apply_motion() -> void:
	set_process(not _settings.reduced_motion)
	_body.set_portrait_motion(not _settings.reduced_motion)
	_body.fracture.set_process(not _settings.reduced_motion)
	if is_instance_valid(_flow):
		_flow.reduced_motion = _settings.reduced_motion
		_flow.refresh()
	if _settings.reduced_motion:
		_time = 0.0
		_parallax = Vector2.ZERO
	_update_pose()
	_update_dust()


func _update_pose() -> void:
	var breathe := 0.008 * sin(_time * 1.15)
	var hover := (CROWN_HOVER + 0.016 * sin(_time * 1.35)) if not _crown.worn else 0.0
	_crown.position = _body.portrait_crown_position() + Vector3.UP * hover
	_crown.rotation.y = 0.14 * sin(_time * 0.55) if not _crown.worn else 0.0
	_crown_light.position = _crown.position + Vector3(-0.08, 0.14, -0.24)
	_portrait.rotation.y = _portrait_base_rot_y + 0.032 * sin(_time * 0.45) - _parallax.x * 0.42
	_camera.position = _camera_rest + Vector3(_parallax.x, _parallax.y + breathe, 0.0)
	if is_instance_valid(_pistol_light) and is_instance_valid(_pistol):
		_pistol_light.light_energy = 0.34 + 0.08 * sin(_time * 2.1)


func _mount_protagonist_gear() -> void:
	var skel := _body.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	var right_hand_idx := skel.find_bone("RightHand")
	if right_hand_idx < 0:
		return

	# Sample authored Aiming_1 pose for millimeter-accurate pistol wrist basis & poised armed stance.
	var anim := _body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var hand_basis_right := Basis.IDENTITY
	var stance_targets: Array[Dictionary] = []
	if anim != null and anim.has_animation(ProtagonistBody.AIM_ANIM):
		anim.play(ProtagonistBody.AIM_ANIM)
		anim.seek(0.0, true)
		anim.pause()
		skel.force_update_all_bone_transforms()
		hand_basis_right = skel.get_bone_global_pose(right_hand_idx).basis
		var blend_spec := [
			["RightShoulder", 0.82],
			["RightArm", 0.86],
			["RightForeArm", 0.92],
			["RightHand", 0.96],
			["LeftShoulder", 0.30],
			["LeftArm", 0.36],
			["LeftForeArm", 0.48],
			["LeftHand", 0.35],
		]
		for spec in blend_spec:
			var bidx := skel.find_bone(spec[0])
			if bidx >= 0:
				stance_targets.append({
					"idx": bidx,
					"rot": skel.get_bone_pose_rotation(bidx),
					"weight": float(spec[1]),
				})
		if anim.has_animation(ProtagonistBody.IDLE_ANIM):
			anim.play(ProtagonistBody.IDLE_ANIM, -1, 0.55)

	if not stance_targets.is_empty():
		var modifier := _PortraitStanceModifier.new()
		modifier.name = "PortraitArmedStance"
		modifier.bone_targets = stance_targets
		skel.add_child(modifier)

	_pistol_mount = BoneAttachment3D.new()
	_pistol_mount.name = "RightHandPistolMount"
	_pistol_mount.bone_name = "RightHand"
	skel.add_child(_pistol_mount)

	_pistol = PISTOL_SCENE.instantiate() as ObsidianPistolView
	_pistol.name = "TitleObsidianPistol"
	# Exact inverse of shadow_body.gd wrist solve (Compensating Model 0.9x scale -> 1.111x).
	var wrist_in_gun := Transform3D(
		Basis.from_euler(ProtagonistBody.RIGHT_PISTOL_EULER) * hand_basis_right,
		ProtagonistBody.RIGHT_PISTOL_WRIST / 0.9
	)
	_pistol.transform = wrist_in_gun.affine_inverse()
	_pistol.scale = Vector3.ONE * 1.18
	_pistol_mount.add_child(_pistol)
	# Warm amber-gold core glow harmonizing with the Pride crown.
	_pistol.set_boon_accent(Color(1.0, 0.72, 0.24), true)
	for mesh in _pistol.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	_pistol_light = OmniLight3D.new()
	_pistol_light.name = "PistolCoreLight"
	_pistol_light.position = Vector3(0.0, 0.08, -0.14)
	_pistol_light.light_color = Color(1.0, 0.74, 0.30)
	_pistol_light.light_energy = 0.34
	_pistol_light.omni_range = 0.48
	_pistol_light.shadow_enabled = false
	_pistol.add_child(_pistol_light)


func _build_gallery() -> void:
	var world: WorldEnvironment = $Gallery/WorldEnvironment
	var environment := world.environment.duplicate() as Environment
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.022, 0.019, 0.026)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.20, 0.17, 0.15)
	environment.ambient_light_energy = 0.36
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.glow_enabled = true
	environment.glow_intensity = 0.42
	environment.glow_bloom = 0.14
	environment.glow_hdr_threshold = 0.92
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.042, 0.034, 0.030)
	environment.fog_density = 0.055
	world.environment = environment

	# Strong warm-gold rim backlight carving crisp crystal facet silhouettes against dark obsidian.
	var rim := DirectionalLight3D.new()
	rim.name = "WarmGoldRim"
	rim.rotation_degrees = Vector3(-14.0, -32.0, 0.0)
	rim.light_color = Color(1.0, 0.72, 0.28)
	rim.light_energy = 1.95
	rim.shadow_enabled = false
	_gallery.add_child(rim)

	# Restrained cool-slate fill from front-left so shadow facets retain sculpted mineral depth.
	var fill := DirectionalLight3D.new()
	fill.name = "SlateFill"
	fill.rotation_degrees = Vector3(-10.0, -142.0, 0.0)
	fill.light_color = Color(0.46, 0.54, 0.72)
	fill.light_energy = 0.44
	fill.shadow_enabled = false
	_gallery.add_child(fill)

	# Focused warm sanctuary spot grazing the hero's crown, shoulders, and pistol without flooding the floor.
	var hero_spot := SpotLight3D.new()
	hero_spot.name = "SanctuarySpot"
	hero_spot.position = Vector3(1.10, 2.75, -1.75)
	hero_spot.look_at_from_position(hero_spot.position, Vector3(0.05, 1.52, 0.0), Vector3.UP)
	hero_spot.light_color = Color(1.0, 0.80, 0.46)
	hero_spot.light_energy = 2.65
	hero_spot.spot_range = 5.4
	hero_spot.spot_angle = 22.0
	hero_spot.spot_attenuation = 2.4
	hero_spot.shadow_enabled = false
	_gallery.add_child(hero_spot)

	# Warm black-gold temple architecture (deep dry matte obsidian floor & receding monolithic pillars).
	var obsidian_stone := CrownModel.material(Color("0b0a0e"), 0.14, 0.80)
	var dark_basalt := CrownModel.material(Color("050507"), 0.0, 0.98)
	dark_basalt.metallic_specular = 0.04
	var brushed_gold := CrownModel.material(Color("9e7a3a"), 0.86, 0.30)
	brushed_gold.emission_enabled = true
	brushed_gold.emission = Color(0.76, 0.54, 0.18)
	brushed_gold.emission_energy_multiplier = 0.32

	# Deep dark temple floor & stepped altar plinth beneath the protagonist
	_stone(Vector3(0.0, -0.10, 2.2), Vector3(22.0, 0.2, 18.0), dark_basalt)
	_stone(Vector3(0.0, 0.03, 0.0), Vector3(1.72, 0.06, 1.72), obsidian_stone)
	_stone(Vector3(0.0, 0.064, 0.0), Vector3(1.76, 0.012, 1.76), brushed_gold)

	# Monumental temple colonnade behind the hero with subtle antique-gold inlaid trim bands
	var pillar_specs := [
		Vector3(-1.35, 1.65, 3.65),
		Vector3(-0.35, 1.75, 2.95),
		Vector3(0.75, 1.75, 2.75),
		Vector3(1.78, 1.75, 3.15),
		Vector3(2.72, 1.75, 3.85),
	]
	for p in pillar_specs:
		_stone(p, Vector3(0.28, 3.8, 0.46), obsidian_stone)
		_stone(Vector3(p.x, 2.68, p.z - 0.03), Vector3(0.36, 0.14, 0.54), obsidian_stone)
		_stone(Vector3(p.x, 2.58, p.z - 0.04), Vector3(0.32, 0.025, 0.50), brushed_gold)
		_stone(Vector3(p.x, 0.52, p.z - 0.04), Vector3(0.32, 0.022, 0.50), brushed_gold)
	# Overhead architrave beam
	_stone(Vector3(0.6, 2.96, 3.1), Vector3(9.5, 0.34, 0.95), dark_basalt)
	_stone(Vector3(0.6, 2.78, 2.72), Vector3(9.5, 0.024, 0.08), brushed_gold)

	# Subtle warm altar glow behind the hero's shoulders to separate crystal silhouette from dark stone
	var back_glow := OmniLight3D.new()
	back_glow.name = "AltarBackGlow"
	back_glow.position = Vector3(0.18, 1.78, 1.45)
	back_glow.light_color = Color(0.95, 0.64, 0.24)
	back_glow.light_energy = 1.15
	back_glow.omni_range = 3.8
	back_glow.shadow_enabled = false
	_gallery.add_child(back_glow)

	_build_dust_motes()


func _build_dust_motes() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = DUST_COUNT
	var shard := PrismMesh.new()
	shard.size = Vector3(0.011, 0.018, 0.011)
	mm.mesh = shard

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.84, 0.48)
	mat.metallic = 0.7
	mat.roughness = 0.25
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.76, 0.30)
	mat.emission_energy_multiplier = 2.6
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_dust_mesh = MultiMeshInstance3D.new()
	_dust_mesh.name = "KintsugiDustMotes"
	_dust_mesh.multimesh = mm
	_dust_mesh.material_override = mat
	_dust_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gallery.add_child(_dust_mesh)

	_dust_seeds.clear()
	# Deterministic golden-ratio spiral distribution so title never touches gameplay RNG.
	for i in DUST_COUNT:
		var fi := float(i)
		var u := fmod(fi * 0.61803398875, 1.0)
		var v := fmod(fi * 0.38196601125 + 0.17, 1.0)
		var w := fmod(fi * 0.75487766625 + 0.31, 1.0)
		_dust_seeds.append({
			"x": lerpf(-1.15, 1.65, u),
			"y": lerpf(0.25, 2.45, v),
			"z": lerpf(-1.05, 2.25, w),
			"speed": lerpf(0.045, 0.11, fmod(fi * 0.293, 1.0)),
			"sway": lerpf(0.03, 0.09, fmod(fi * 0.417, 1.0)),
			"phase": fi * 1.13,
			"scale": lerpf(0.45, 1.25, fmod(fi * 0.531, 1.0)),
		})
	_update_dust()


func _update_dust() -> void:
	if not is_instance_valid(_dust_mesh) or _dust_mesh.multimesh == null:
		return
	var mm := _dust_mesh.multimesh
	for i in _dust_seeds.size():
		var s: Dictionary = _dust_seeds[i]
		var y := 0.22 + fposmod(float(s.y) + _time * float(s.speed), 2.35)
		var phase := float(s.phase)
		var x := float(s.x) + sin(_time * 0.65 + phase) * float(s.sway)
		var z := float(s.z) + cos(_time * 0.52 + phase) * float(s.sway) * 0.7
		var spin := Basis.from_euler(Vector3(_time * 0.4 + phase, _time * 0.65 + phase, phase * 0.5))
		var sc := float(s.scale) * (0.82 + 0.18 * sin(_time * 1.7 + phase))
		mm.set_instance_transform(i, Transform3D(spin.scaled(Vector3.ONE * sc), Vector3(x, y, z)))


func _stone(center: Vector3, dimensions: Vector3, material: Material) -> void:
	var block := CrownModel.slab(dimensions, material)
	block.position = center
	_gallery.add_child(block)


func _build_menu() -> void:
	# Left 45% deep warm-obsidian atmospheric scrim: keeps Logo & menu razor-legible without boxing them in.
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.36, 0.54, 0.74, 1.0])
	gradient.colors = PackedColorArray([
		Color(0.022, 0.019, 0.026, 0.94),
		Color(0.022, 0.019, 0.026, 0.78),
		Color(0.022, 0.019, 0.026, 0.32),
		Color(0.022, 0.019, 0.026, 0.0),
		Color(0.022, 0.019, 0.026, 0.0),
	])
	var wash := GradientTexture2D.new()
	wash.gradient = gradient
	wash.width = 1024
	wash.height = 1
	var scrim := TextureRect.new()
	scrim.name = "LeftAtmosphereScrim"
	scrim.texture = wash
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Subtle bottom vignette for grounded menu readability
	var v_grad := Gradient.new()
	v_grad.offsets = PackedFloat32Array([0.0, 0.68, 1.0])
	v_grad.colors = PackedColorArray([
		Color(0.018, 0.016, 0.022, 0.0),
		Color(0.018, 0.016, 0.022, 0.0),
		Color(0.018, 0.016, 0.022, 0.68),
	])
	var v_wash := GradientTexture2D.new()
	v_wash.gradient = v_grad
	v_wash.fill_from = Vector2(0.5, 0.0)
	v_wash.fill_to = Vector2(0.5, 1.0)
	v_wash.width = 1
	v_wash.height = 512
	var bottom_vignette := TextureRect.new()
	bottom_vignette.name = "BottomVignette"
	bottom_vignette.texture = v_wash
	bottom_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bottom_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_vignette)
	bottom_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	CrystalStyle.ensure_back_buffer_copy(self, get_child_count())

	# --- Top-Left Hero Wordmark Block (open over dark negative space, Hades-style) ---
	var brand_box := VBoxContainer.new()
	brand_box.name = "BrandHeader"
	brand_box.anchor_left = 0.036
	brand_box.anchor_right = 0.505
	brand_box.anchor_top = 0.045
	brand_box.anchor_bottom = 0.045
	brand_box.grow_vertical = Control.GROW_DIRECTION_END
	brand_box.add_theme_constant_override("separation", 8)
	brand_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(brand_box)

	var eyebrow := CrystalStyle.make_eyebrow("THRESHOLD  //  静滞之门", CrystalStyle.MUTED_BRONZE, 13)
	eyebrow.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	eyebrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brand_box.add_child(eyebrow)

	_logo_rect = TextureRect.new()
	_logo_rect.name = "TitleLogo"
	_logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	_logo_rect.custom_minimum_size = Vector2(0.0, 272.0)
	_logo_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_logo_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brand_box.add_child(_logo_rect)
	_apply_logo_variant()

	var rule_wrap := HBoxContainer.new()
	rule_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule_wrap.add_theme_constant_override("separation", 12)
	var accent_bar := ColorRect.new()
	accent_bar.color = Color(0.84, 0.66, 0.34, 0.82)
	accent_bar.custom_minimum_size = Vector2(64.0, 2.0)
	accent_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	accent_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule_wrap.add_child(accent_bar)
	_tagline = CrystalStyle.make_etched_label("", 22, Color(0.94, 0.85, 0.66, 0.96), 700, false, 1)
	_tagline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule_wrap.add_child(_tagline)
	brand_box.add_child(rule_wrap)

	# --- Bottom-Left Minimal Vertical Menu (Hades composition) ---
	_menu = VBoxContainer.new()
	_menu.name = "BottomLeftMenu"
	_menu.anchor_left = 0.048
	_menu.anchor_right = 0.285
	_menu.anchor_top = 0.912
	_menu.anchor_bottom = 0.912
	_menu.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_menu.add_theme_constant_override("separation", 12)
	add_child(_menu)

	_options = VBoxContainer.new()
	_options.name = "MenuOptions"
	_options.add_theme_constant_override("separation", 6)
	_menu.add_child(_options)

	_primary = _button("Primary", "", _request_primary, true)

	_summary_well = PanelContainer.new()
	var sum_style := CrystalStyle.make_recessed_stylebox(Color(0.76, 0.59, 0.30, 0.52), 14, 7, 2)
	sum_style.bg_color = Color(0.025, 0.023, 0.032, 0.78)
	_summary_well.add_theme_stylebox_override("panel", sum_style)
	_summary = CrystalStyle.make_etched_label("", 15, Color(0.86, 0.79, 0.66, 0.95), 600, true, 0)
	_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary_well.add_child(_summary)
	_options.add_child(_summary_well)

	_button("Abandon", "返回静滞之门", _confirm.bind(Action.ABANDON))
	_button("Reset", "新游戏", _confirm.bind(Action.RESET))
	_button("Settings", "设置与按键", func(): _pause_menu.try_open())
	_button("Quit", "退出游戏", func(): get_tree().quit())

	_error = CrystalStyle.make_etched_label("", 16, CrystalStyle.WARNING_CRIMSON, 600)
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error.add_theme_stylebox_override("normal",
		CrystalStyle.make_recessed_stylebox(CrystalStyle.WARNING_CRIMSON, 12, 8, 2))
	_error.hide()
	_menu.add_child(_error)

	var hint_div := CrystalStyle.make_divider(Color(0.74, 0.58, 0.30, 0.36), 1)
	_menu.add_child(hint_div)
	var hints := HBoxContainer.new()
	hints.add_theme_constant_override("separation", 10)
	hints.add_child(CrystalStyle.make_keycap("↑↓", CrystalStyle.COLD_SLATE_RIM, 12))
	hints.add_child(CrystalStyle.make_etched_label("选择", 13, CrystalStyle.TEXT_MUTED, 600))
	hints.add_child(CrystalStyle.make_keycap("ENTER", CrystalStyle.MUTED_BRONZE, 12))
	hints.add_child(CrystalStyle.make_etched_label("确认", 13, CrystalStyle.TEXT_MUTED, 600))
	hints.add_child(CrystalStyle.make_keycap("ESC", CrystalStyle.COLD_SLATE_RIM, 12))
	hints.add_child(CrystalStyle.make_etched_label("设置", 13, CrystalStyle.TEXT_MUTED, 600))
	_menu.add_child(hints)

	# --- Top-Right Realm Completion Pips (unchanged behavior, warm-gold trim) ---
	_pip_tray = PanelContainer.new()
	_pip_tray.add_theme_stylebox_override("panel",
		CrystalStyle.make_recessed_stylebox(Color(0.74, 0.58, 0.30, 0.55), 18, 10, 2))
	add_child(_pip_tray)
	_pip_tray.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_pip_tray.offset_left = -246
	_pip_tray.offset_right = -44
	_pip_tray.offset_top = 42
	_pip_tray.offset_bottom = 84

	_pip_row = HBoxContainer.new()
	_pip_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_pip_row.add_theme_constant_override("separation", 23)
	_pip_tray.add_child(_pip_row)
	for realm in REALM_NAMES:
		var cell := Control.new()
		cell.custom_minimum_size = Vector2(20, 20)
		var socket := ColorRect.new()
		socket.size = Vector2(15, 15)
		socket.position = Vector2(2.5, 2.5)
		socket.pivot_offset = socket.size * 0.5
		socket.rotation = PI / 4
		socket.color = CrystalStyle.BED_DARK
		socket.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(socket)
		var pip := ColorRect.new()
		pip.size = Vector2(11, 11)
		pip.position = Vector2(4.5, 4.5)
		pip.pivot_offset = pip.size * 0.5
		pip.rotation = PI / 4
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.tooltip_text = realm
		_pip_row.add_child(cell)
		cell.add_child(pip)
		_pips.append(pip)

	_pause_menu = PauseMenu.new()
	_pause_menu.name = "PauseMenu"
	add_child(_pause_menu)
	_pause_menu.opened.connect(func(): _options.hide())
	_pause_menu.closed.connect(func():
		_options.show()
		_buttons.Settings.grab_focus())

	_confirmation = ConfirmationDialog.new()
	_confirmation.name = "Confirmation"
	_confirmation.exclusive = true
	_confirmation.cancel_button_text = "取消"
	_confirmation.confirmed.connect(func(): action_requested.emit(_confirm_action))
	_confirmation.canceled.connect(func():
		if is_instance_valid(_modal_focus):
			_modal_focus.grab_focus.call_deferred())
	add_child(_confirmation)
	_confirmation.theme = theme
	var dialog_panel := CrystalStyle.make_flat_stylebox(CrystalStyle.OBSIDIAN_CARD, CrystalStyle.MUTED_BRONZE, 2, 24, 20, 2)
	dialog_panel.border_width_top = 3
	_confirmation.add_theme_stylebox_override("panel", dialog_panel)
	_confirmation.get_label().autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	CrystalStyle.style_label(_confirmation.get_label(), 20, CrystalStyle.TEXT_PRIMARY, 500)
	CrystalStyle.style_button(_confirmation.get_cancel_button(), false, CrystalStyle.COLD_SLATE_RIM, 18)
	CrystalStyle.style_button(_confirmation.get_ok_button(), true, CrystalStyle.WARNING_CRIMSON, 18)


func _apply_logo_variant() -> void:
	if not is_instance_valid(_logo_rect):
		return
	_logo_rect.texture = LOGO_V2 if logo_variant == LogoVariant.V2_OBSIDIAN else LOGO_V1


func _apply_cli_logo_override() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--title-logo=v2":
			logo_variant = LogoVariant.V2_OBSIDIAN
		elif arg == "--title-logo=v1":
			logo_variant = LogoVariant.V1_CHAMPAGNE


func _button(id: String, label: String, callback: Callable, primary := false) -> Button:
	var button := Button.new()
	button.name = id
	button.text = label
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(360.0, 66.0 if primary else 52.0)
	button.clip_contents = false

	# Transparent minimal Hades-style button surface; cracked gold highlight bar appears on hover/focus.
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 56.0
	empty.content_margin_right = 34.0
	empty.content_margin_top = 12.0 if primary else 8.0
	empty.content_margin_bottom = 12.0 if primary else 8.0
	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		button.add_theme_stylebox_override(state, empty)

	var font_sz := 26 if primary else 22
	button.add_theme_font_override("font", CrystalStyle.font_sans(800 if primary else 700, 1))
	button.add_theme_font_size_override("font_size", font_sz)
	CrystalStyle.apply_text_relief(button, font_sz, false)
	button.add_theme_color_override("font_color", MENU_TEXT_PRIMARY if primary else MENU_TEXT_REST)
	button.add_theme_color_override("font_hover_color", MENU_TEXT_ACTIVE)
	button.add_theme_color_override("font_focus_color", MENU_TEXT_ACTIVE)
	button.add_theme_color_override("font_pressed_color", MENU_TEXT_ACTIVE)
	button.add_theme_color_override("font_disabled_color", CrystalStyle.TEXT_MUTED)
	button.add_theme_color_override("font_outline_color", Color(0.02, 0.018, 0.025, 0.96))
	button.add_theme_constant_override("outline_size", 5 if primary else 4)

	CrystalModalOrnaments.attach_focus_cursor(button, {
		"use_hover_bar": true,
		"cursor_width": 22.0 if primary else 19.0,
		"cursor_height": 31.0 if primary else 27.0,
		"offset_x": -28.0,
	})

	button.pressed.connect(callback)
	_options.add_child(button)
	_buttons[id] = button
	return button


func _link_focus() -> void:
	var visible_buttons := _buttons.values().filter(func(button: Button): return button.visible)
	for index in visible_buttons.size():
		var button: Button = visible_buttons[index]
		button.focus_neighbor_top = button.get_path_to(visible_buttons[posmod(index - 1, visible_buttons.size())])
		button.focus_neighbor_bottom = button.get_path_to(visible_buttons[(index + 1) % visible_buttons.size()])


func _request_primary() -> void:
	action_requested.emit(_primary_action)


func _confirm(action: Action) -> void:
	_confirm_action = action
	var reset := action == Action.RESET
	_modal_focus = _buttons.Reset if reset else _buttons.Abandon
	_confirmation.title = "开启新游戏？" if reset else "放弃当前挑战？"
	_confirmation.dialog_text = (
		"当前进度、解锁与未完挑战将被重置。原存档会保留为 .bak 备份。"
		if reset else "将结算已保存至房间起点的碎屑与锚点。当前挑战将结束，未保存的本房收益将丢失。")
	_confirmation.ok_button_text = "重置并开始" if reset else "结算并返回"
	_confirmation.popup_centered(Vector2i(660, 230))
	CrystalModalMotion.animate_window_open(_confirmation)
	_confirmation.get_cancel_button().grab_focus.call_deferred()
