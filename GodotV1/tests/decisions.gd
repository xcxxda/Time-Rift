extends SceneTree
var ui
var shots={}
func _initialize():
	call_deferred("run")

func key(k):
	var e=InputEventKey.new()
	e.keycode=k
	e.pressed=true
	ui.handle_input(e)

func capture(tag):
	shots[tag]=true
	ui.queue_redraw()
	await process_frame
	ui.queue_redraw()
	await ui.snapshot("counter-"+tag)

func verify(yes):
	var id=ui.s.pending.id
	var p=ui.s.player
	ui.rail.step(ui,120)
	ui.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	ui.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	key(KEY_ESCAPE)
	assert(ui.modal=="pause")
	key(KEY_ESCAPE)
	key(KEY_F8)
	assert(ui.feel.debug_open)
	var tab=InputEventMouseButton.new()
	tab.button_index=MOUSE_BUTTON_LEFT
	tab.position=Vector2(421,70)
	tab.pressed=true
	ui.handle_input(tab)
	if not shots.has("debug"):
		assert(ui.feel_panel.combat_page and ui.feel_panel.keys(ui.feel).size()==7)
		await capture("debug")
	key(KEY_R)
	key(KEY_F8)
	for i in 3:ui.activate("speed")
	assert(ui.s.pending.id==id and ui.rail.ready)
	var k=KEY_R if yes else KEY_F
	if ui.s.settings.mode=="ai":
		var buttons=ui.bindings.filter(func(b):return b[1]=="decline")
		assert(buttons.size()==1)
		var click=InputEventMouseButton.new()
		click.position=buttons[0][0].get_center()
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=true
		ui.handle_input(click)
		ui.handle_input(click)
	else:
		key(k)
		key(k)
	assert(ui.bridge.request({"counter":yes,"transaction":id,"player":p}).has("error"))
	assert(ui.screen=="pass" or not ui.s.pending or ui.s.pending.id!=id)

func run():
	ui=load("res://ui/Main.tscn").instantiate()
	root.add_child(ui)
	ui.test_mode=true
	ui.set_process(false)
	var tests=JSON.parse_string(FileAccess.get_file_as_string("res://reports/v2-commands.json"))
	var branches={}
	for t in tests:
		ui.settings.merge({"seed":t.seed,"mode":"local","front":null,"left":t.left,"right":t.right},true)
		ui.begin()
		for cmd in t.inputs:
			ui.advance_combat(1000)
			ui.finish_cues()
			if ui.screen=="pass":
				assert(not ui.s.has("hand"))
				ui.activate("ready")
				ui.advance_combat(1000)
			if ui.s.pending:
				assert(cmd.has("counter"))
				ui.mouse=Vector2(113,755)
				ui.rail.step(ui,4)
				if not shots.has("panel"):await capture("panel")
				await verify(cmd.counter)
				branches[cmd.counter]=true
			else:
				if ui.stage==ui.ATTACK and cmd.get("target") and not shots.has("preview"):
					ui.mouse=ui.cell_center(ui.units[cmd.target].pos)
					ui.rail.step(ui,2)
					var data=ui.rail.forecasting.get(cmd.target,{})
					if data.get("fight") and ui.s.timeline.size()>=5:
						await capture("preview")
						ui.mouse=ui.rail.frame(0).get_center()
						ui.rail.step(ui,.4)
						await capture("order")
				ui.receive(ui.bridge.request(cmd))
			if branches.size()==2 and shots.size()==4:break
		if branches.size()==2 and shots.size()==4:break
	print("LOCAL decisions ",branches," shots ",shots)
	assert(branches.size()==2 and shots.size()==4)
	var test=tests[0]
	ui.settings.merge({"seed":test.seed,"mode":"ai","front":null,"left":test.left,"right":test.right},true)
	ui.begin()
	for cmd in test.inputs:
		if cmd.p!=0:continue
		ui.advance_combat(1000)
		if ui.s.pending:
			ui.rail.step(ui,4)
			await capture("ai")
			if "--focus" in OS.get_cmdline_user_args():
				var before=ui.s.pending.id
				var other=Window.new()
				other.visible=false
				other.force_native=true
				other.size=Vector2i(250,120)
				root.add_child(other)
				other.show()
				other.grab_focus()
				await create_timer(.4).timeout
				assert(other.has_focus() and not root.has_focus())
				other.queue_free()
				await process_frame
				root.grab_focus()
				await create_timer(.3).timeout
				assert(root.has_focus() and ui.s.pending.id==before)
				print("NATIVE FOCUS RETURN: decision preserved")
			await verify(false)
			print("AI waits for human OK seed ",test.seed)
			ui.queue_free()
			await process_frame
			quit()
			return
		ui.receive(ui.bridge.request(cmd))
	assert(false,"No AI counter window")
