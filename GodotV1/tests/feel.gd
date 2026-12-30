extends SceneTree

var pointer=preload("res://tests/smoke.gd").new()
var ui
func _initialize():call_deferred("run")

func key(code):
	var e=InputEventKey.new()
	e.pressed=true
	e.keycode=code
	ui.handle_input(e)

func run():
	ui=load("res://ui/Main.tscn").instantiate()
	root.add_child(ui)
	ui.test_mode=true
	pointer.ui=ui
	var f=ui.feel
	f.preset(1)
	ui.settings.merge({"seed":1103,"mode":"ai","left":1,"right":0},true)
	ui.begin()
	ui.choose_champion(ui.s.heroes[0])
	ui.finish_cues()
	var initial=ui.actions.duplicate(true)
	var state=ui.s.duplicate(true)
	var card=ui.hand_rect(0).get_center()
	var landing=ui.cell_center(ui.s.heroSpawn[1])
	var hero=ui.cell_center(initial[0].pos)
	var node_count=Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	for k in 100:
		pointer.press(card)
		pointer.move_to(landing)
		assert(ui.dragging)
		if k%2:key(KEY_ESCAPE)
		else:pointer.click(landing,MOUSE_BUTTON_RIGHT)
		pointer.press(landing,false)
		assert(ui.actions==initial and not ui.press)
	for cap in [30,60,120]:
		Engine.max_fps=cap
		for i in 30:
			var slot=i%ui.hand.size()
			pointer.move_to(ui.hand_rect(slot).get_center())
			await process_frame
			assert(ui.hover_index()==slot)
		assert(ui.s==state)
	print("100 CANCELS AND 90 SWEEPS OK")
	Engine.max_fps=60
	pointer.press(card)
	pointer.move_to(landing)
	key(KEY_F8)
	assert(f.debug_open and not ui.press)
	for i in 14:
		pointer.click(Vector2(390,190+i*44))
		assert(f.slider=="")
	for i in 4:pointer.click(Vector2(110+111*i,130))
	assert(f.v.spring==810)
	f.preset(2)
	f.save("user://feel-test.cfg")
	var restored=preload("res://ui/feel.gd").new("user://feel-test.cfg")
	assert(restored.v.spring==570 and is_equal_approx(restored.v.zoom,1.22))
	f.preset(1)
	print("CONFIG ROUNDTRIP OK")
	for i in 6:
		pointer.click(Vector2(764+132*i,660))
		assert(f.demo==ui.feel_panel.DEMOS[i])
		await pointer.frame()
	await create_timer(.27).timeout
	if "--shots" in OS.get_cmdline_user_args():await ui.snapshot("feel-panel")
	key(KEY_F8)
	assert(not f.debug_open and ui.s==state and ui.actions==initial)
	print("F8 SLIDERS PRESETS DEMOS OK")
	for i in 20:
		pointer.drag(card,landing)
		assert(ui.remaining()==0)
		ui.activate("undo")
		assert(ui.remaining()==1 and ui.actions==initial)
	pointer.drag(ui.hand_rect(3).get_center(),hero)
	pointer.click(ui.hand_rect(1).get_center())
	pointer.click(hero)
	pointer.click(landing)
	assert(ui.actions.size()==3 and ui.remaining()==0 and f.streak.size()==2)
	await create_timer(.18).timeout
	if "--shots" in OS.get_cmdline_user_args():await ui.snapshot("feel-chain")
	ui.activate("undo")
	ui.activate("undo")
	await create_timer(.6).timeout
	assert(not f.flights and not ui.returns and not ui.landings and ui.actions==initial)
	print("FAST PLAY / COMBO / INTERRUPT OK")
	# Stress the visual draw queue independently of the hand cap. No engine mutation.
	var old=ui.hand
	ui.hand=old.duplicate(true)
	for i in 7:
		var copy=old[i%5].duplicate(true)
		copy.id="test"+str(i)
		ui.hand.append(copy)
	ui.drawn=ui.hand.map(func(c):return c.id)
	ui.start_cues()
	await create_timer(1.48).timeout
	for c in ui.hand:assert(ui.deal_progress(c.id)==1)
	ui.hand=old
	print("12 CARD VISUAL STRESS OK")
	ui.settings.right=3
	ui.begin()
	ui.choose_champion(ui.s.heroes[0])
	var buffered=false
	var stale=false
	for i in 120:
		if ui.s.result:break
		if ui.s.get("pending"):ui.answer_counter(true)
		elif ui.stage==ui.ATTACK:ui.click_cell(ui.units[ui.s.attackTargets[0]].pos)
		else:ui.submit()
		var q=ui.combat
		if q.busy() and not ui.s.get("pending") and ui.stage==ui.ATTACK and not ui.s.result:
			ui.advance_combat(maxf(0,q.end-.08)/q.SPEED[q.speed])
			var id=ui.s.attackTargets[0]
			var x=ui.units[id].pos
			var pos=ui.cell_center(x)
			var actor=ui.s.order[0]
			pointer.click(pos)
			if ui.buffered:
				if not stale:
					ui.buffered.id="no-longer-on-board"
					ui.advance_combat(10)
					assert(ui.s.order[0]==actor)
					stale=true
				else:
					ui.advance_combat(10)
					assert(ui.last_events.any(func(e):return e.type=="attack" and e.id==actor and e.target==id))
					buffered=true
		ui.advance_combat(1000)
		if stale and buffered:break
	assert(stale and buffered)
	print("BUFFER EXECUTION AND STALE TARGET REJECTION OK")
	assert(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)==node_count)
	print("FEEL OK")
	pointer.ui=null
	ui.queue_free()
	await process_frame
	quit()
