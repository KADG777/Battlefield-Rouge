extends Node3D
var player: Player
var realm: SorrowRealm
var hint := Label.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var arena := Node3D.new()
	arena.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(arena)
	realm = SorrowRealm.new()
	realm.chamber_style = 1
	realm.ordinary_layout = 1
	arena.add_child(realm)
	player = preload("res://actors/player/player.tscn").instantiate()
	player.position = Vector3(0,0,17)
	arena.add_child(player)
	realm.set_player(player)
	for i in 4:
		var actor := preload("res://actors/enemy/sorrow/sorrow_realm_enemy.tscn").instantiate() as SorrowRealmEnemy
		actor.variant = i
		actor.position = Vector3((i-1.5)*2.65,0,9)
		actor.rotation.y = PI
		actor.arena = realm
		arena.add_child(actor)
		actor.setup(player,[])
		player.boons.register_enemy(actor)
	var layer := CanvasLayer.new()
	add_child(layer)
	hint.position = Vector2(24, 24)
	hint.add_theme_font_size_override("font_size", 22)
	hint.add_theme_constant_override("outline_size", 6)
	layer.add_child(hint)
	var dot := Label.new()
	dot.text = "+"
	dot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dot.add_theme_constant_override("outline_size", 3)
	layer.add_child(dot)
	dot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_bench()


func _pause_bench() -> void:
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hint.text = "四敌试玩   /   点击开始或继续   ·   Enter 重试\n1  送别水庭 · 两波      2  沉没回廊 · 三波\n溶蚀者潜水绕后   ·   躲开钟击解除压制   ·   打灭泪灯阻止水刃   ·   警惕哀泣者的远程哭波"


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
		_pause_bench()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_pause_bench()
	elif get_tree().paused and event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_1, KEY_2]:
		var room := 1 if event.keycode == KEY_1 else 2
		get_tree().paused = false
		get_tree().change_scene_to_file.call_deferred("res://maps/realms/sorrow_%d.tscn" % room)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ENTER:
		get_tree().paused = false
		get_tree().reload_current_scene.call_deferred()
	elif get_tree().paused and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		hint.text = "WASD 移动   ·   Shift 冲刺   ·   Esc 暂停并释放鼠标   ·   Enter 重试"
	else:
		return
	get_viewport().set_input_as_handled()
