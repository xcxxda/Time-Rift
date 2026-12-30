extends SceneTree

# godot --path . --script tests/hand.gd [-- --shots --focus]
var pointer=preload("res://tests/smoke.gd").new()
var ui

func _initialize():
	call_deferred("run")

func shot(label):
	await pointer.frame()
	if "--shots" in OS.get_cmdline_user_args():await ui.snapshot("hand-"+label)

func run():
	ui=load("res://ui/Main.tscn").instantiate()
	root.add_child(ui)
	ui.test_mode=true
	pointer.ui=ui
	ui.settings.seed=1103
	ui.settings.left=1
	ui.settings.right=0
	ui.settings.mode="ai"
	ui.begin()
	ui.choose_champion(ui.s.heroes[0])
	ui.finish_cues()
	var initial=ui.actions.duplicate(true)
	var state=ui.s.duplicate(true)
	var c=ui.hand[0]
	var hand=ui.hand_rect(0).get_center()
	var occupied=ui.cell_center(initial[0].pos)
	var tile=ui.s.heroSpawn[1]
	var drop=ui.cell_center(tile)
	pointer.move_to(hand)
	await create_timer(.17).timeout
	await shot("hover")
	assert(ui.hand_lift[c.id]==1)
	pointer.press(hand)
	pointer.move_to(hand+Vector2(5,3))
	assert(not ui.dragging)
	pointer.press(hand,false)
	assert(ui.pick.id==c.id)
	pointer.click(drop)
	assert(ui.actions.size()==2 and ui.remaining()==0)
	ui.activate("undo")
	assert(ui.actions==initial and ui.remaining()==1)
	print("HOVER, CLICK THRESHOLD, CLICK DEPLOY AND UNDO OK")
	pointer.press(hand)
	pointer.move_to(occupied)
	assert(ui.drop_error(initial[0].pos)=="位置已占用")
	await shot("occupied")
	pointer.press(occupied,false)
	assert(ui.returns.has(c.id) and ui.actions==initial)
	await create_timer(.23).timeout
	assert(ui.returns.is_empty())
	for i in 12:
		pointer.drag(hand,ui.center)
		assert(ui.hint=="超出召唤区域" and ui.actions==initial)
		pointer.press(hand)
		pointer.move_to(drop)
		assert(ui.returns.is_empty() and ui.dragging)
		if i%2:
			pointer.click(drop,MOUSE_BUTTON_RIGHT)
		else:
			var esc=InputEventKey.new()
			esc.pressed=true
			esc.keycode=KEY_ESCAPE
			ui.handle_input(esc)
		pointer.press(drop,false)
		assert(not ui.press and not ui.dragging and not ui.pick and ui.actions==initial)
	print("OCCUPIED, RETURN, RAPID DRAG, ESC AND RIGHT CLICK OK")
	if "--focus" in OS.get_cmdline_user_args():
		root.grab_focus()
		await create_timer(.3).timeout
		assert(root.has_focus())
	pointer.press(hand)
	pointer.move_to(drop)
	if "--focus" in OS.get_cmdline_user_args():
		var other=Window.new()
		other.visible=false
		other.force_native=true
		other.size=Vector2i(220,110)
		other.title="失焦测试"
		root.add_child(other)
		other.show()
		other.grab_focus()
		await create_timer(.35).timeout
		print("Focus test secondary=",other.has_focus()," primary=",root.has_focus()," press=",not ui.press.is_empty())
		assert(other.has_focus() and not root.has_focus() and not ui.press)
		other.queue_free()
		await pointer.frame()
		print("NATIVE WINDOW FOCUS LOSS OK")
	else:
		ui.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	pointer.press(drop,false)
	assert(not ui.dragging and ui.actions==initial and not ui.press)
	pointer.press(hand)
	pointer.move_to(ui.center)
	var rim=null
	for x in ui.s.spawn:
		if not ui.legal(x,ui.occupant(x)):continue
		var pts=ui.ground_hex(x)
		for j in 6:
			var edge=pts[j].lerp(pts[j+1],.5)
			var outside=edge+ui.cell_center(x).direction_to(edge)*5
			if ui.cell_at(outside)==null and ui.same(ui.drop_cell(outside),x):
				rim=outside
				break
		if rim!=null:break
	assert(rim!=null)
	var snapped=ui.drop_cell(rim)
	pointer.press(rim,false)
	assert(ui.same(ui.actions.back().pos,snapped))
	ui.activate("undo")
	assert(ui.actions==initial)
	print("RIM SNAP AND RELEASE WITHOUT MOTION FRAME OK")
	pointer.press(hand)
	pointer.move_to(drop+Vector2(16,4))
	await shot("preview")
	assert(ui.same(ui.cursor_cell,tile))
	pointer.press(drop,false)
	assert(ui.actions.size()==2 and ui.remaining()==0 and ui.feel.flights.has(c.id))
	while not ui.landings.has(c.id):await process_frame
	if DisplayServer.get_name()!="headless":assert(ui.sound.players.land.playing)
	await shot("landing")
	var plan=ui.actions.duplicate(true)
	pointer.press(drop)
	pointer.move_to(occupied)
	assert(ui.actions==plan and ui.remaining()==0)
	pointer.press(occupied,false)
	assert(ui.actions==plan and ui.remaining()==0)
	var poor=ui.hand_rect(3).get_center()
	pointer.press(poor)
	pointer.move_to(occupied)
	await shot("mana")
	assert(ui.dragging and ui.drop_error(initial[0].pos).begins_with("法力不足"))
	pointer.press(occupied,false)
	assert(ui.actions==plan and ui.remaining()==0 and not ui.pick)
	ui.activate("undo")
	assert(ui.actions==initial and ui.remaining()==1 and ui.s==state and ui.hand==state.hand)
	print("PREVIEW, LANDING, AUDIO, PLAN ROLLBACK, MANA AND STATE OK")
	pointer.ui=null
	ui.queue_free()
	await process_frame
	quit()


