extends Node
## 「最后一关走廊」跳过对话按钮：点一下结束剩余独白并直接进入躯体重组。
var checks:=0
var failures:=0
func check(label:String,ok:bool,detail:="")->void:
	checks+=1
	print("%s %s%s"%["PASS" if ok else "FAIL",label,(" ["+detail+"]") if detail!="" else ""])
	if not ok:failures+=1
func frames(count:int)->void:
	for i in count:await get_tree().physics_frame
func _ready()->void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	PauseMenu.allow_headless = true
	GameSettings.settings_path = "user://body_reassembly_skip_test.cfg"
	var corridor:=preload("res://levels/climax/threshold_corridor.tscn").instantiate()
	add_child(corridor)
	var player:Player=corridor.player
	player.fragments.restore([0,1,2,3])
	player.fragments.configure_deprivation([0,1,2,3])
	player.get_node("ShadowBody").set_fracture_level(4)
	await frames(3)
	var sequence:BodyReassembly=corridor.reassembly
	check("skip button exists and stays hidden before the threshold",is_instance_valid(sequence.skip_button) and not sequence.skip_button.visible and not sequence.skip_button.text.is_empty())
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	player.position.z=-4.2
	await frames(3)
	check("threshold shatter shows the skip dialogue button",sequence.phase==BodyReassembly.Phase.SHATTER and sequence.skip_button.visible and sequence.skip_button.is_visible_in_tree() and sequence.skip_button.text.contains("跳过对话"))
	check("cinematic releases the cursor so the button is clickable",sequence._mouse_released and (DisplayServer.get_name()=="headless" or Input.mouse_mode==Input.MOUSE_MODE_VISIBLE) and player.process_mode==Node.PROCESS_MODE_DISABLED)
	var timeout:=0
	while not (sequence.phase==BodyReassembly.Phase.CRIES and sequence._line_index>=0) and timeout<400:
		await frames(1)
		timeout+=1
	check("first cry line is speaking before the skip",sequence.phase==BodyReassembly.Phase.CRIES and sequence.spoken==[0] and sequence.soundscape.voice.playing and sequence._subtitle.text==BodyReassembly.LINES[0] and sequence.skip_button.visible)
	sequence.skip_button.pressed.emit()
	check("pressing skip ends remaining dialogue and starts rebuilding at once",sequence.phase==BodyReassembly.Phase.REBUILD and sequence.spoken==[0] and sequence.pieces.size()==56 and not sequence.skip_button.visible and sequence._subtitle.text.is_empty() and not sequence.soundscape.voice.playing and sequence.soundscape.flow.playing)
	check("skipping again during rebuild is rejected",not sequence.skip_dialogue())
	check("rebuild still keeps frozen shards and four colored lights",sequence.pieces.all(func(piece):return piece.freeze and piece.collision_mask==0) and sequence._lights.size()==4)
	timeout=0
	while sequence.phase!=BodyReassembly.Phase.COMPLETE and timeout<700:
		await frames(1)
		timeout+=1
	check("skipped dialogue still reaches complete and frees debris",sequence.phase==BodyReassembly.Phase.COMPLETE and sequence.pieces.is_empty() and sequence.seam_materials.is_empty() and sequence._lights.is_empty() and not sequence.skip_button.visible)
	check("skip returns control, gold seams and cursor",player.process_mode!=Node.PROCESS_MODE_DISABLED and player.get_node("ShadowBody").visible and player.get_meta("kintsugi_complete",false) and player.get_node_or_null("ShadowBody/KintsugiFlow") is KintsugiFlow and not sequence._mouse_released and (DisplayServer.get_name()=="headless" or Input.mouse_mode==Input.MOUSE_MODE_CAPTURED),
		"mode=%s visible=%s kintsugi=%s flow=%s mouse=%d" % [str(player.process_mode),str(player.get_node("ShadowBody").visible),str(player.get_meta("kintsugi_complete",false)),str(player.get_node_or_null("ShadowBody/KintsugiFlow")),Input.mouse_mode])
	check("skip closes the corridor threshold to the duel",corridor.reconstituted and not is_instance_valid(corridor._end_wall))
	check("skipped acceptance subtitle still announces the rebuilt body",sequence._subtitle.text=="不再完美，但终于完整。")
	sequence._process(3.0)
	check("acceptance subtitle clears after skipping",sequence._subtitle.text.is_empty())
	corridor.free()
	await frames(3)
	PauseMenu.allow_headless = false
	GameSettings.settings_path = GameSettings.DEFAULT_PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://body_reassembly_skip_test.cfg"))
	OS.delay_msec(250)
	print("ALL PASSED (%d checks)"%checks if failures==0 else "FAIL (%d)"%failures)
	get_tree().quit(0 if failures==0 else 1)
