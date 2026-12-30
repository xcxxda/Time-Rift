extends SceneTree
var ui
var pointer=preload("res://tests/smoke.gd").new()
func _initialize():call_deferred("run")
func stats(a):
	a.sort()
	return [snappedf(a[a.size()/2],.001),snappedf(a[int(.95*a.size())],.001),snappedf(a.back(),.001)]
func run():
	ui=load("res://ui/Main.tscn").instantiate()
	root.add_child(ui)
	ui.test_mode=true
	pointer.ui=ui
	ui.settings.merge({"seed":1103,"mode":"ai","left":1,"right":0},true)
	ui.begin()
	ui.choose_champion(ui.s.heroes[0])
	ui.finish_cues()
	var a=ui.hand_rect(0).get_center()
	var b=ui.cell_center(ui.s.heroSpawn[1])
	for i in 35:await process_frame
	for cap in [60,120,30]:
		Engine.max_fps=cap
		for i in 12:await process_frame
		var intervals=[]
		var presses=[]
		var drops=[]
		var start=Time.get_ticks_usec()
		var prev=start
		for j in 120:
			var i=j%30
			if i<15:pointer.move_to(ui.hand_rect(i/3).get_center())
			if i==15:
				var t=Time.get_ticks_usec()
				pointer.press(a)
				pointer.move_to(b)
				presses.append((Time.get_ticks_usec()-t)*.001)
				assert(ui.dragging)
			if i==20:
				var t=Time.get_ticks_usec()
				pointer.press(b,false)
				drops.append((Time.get_ticks_usec()-t)*.001)
				assert(ui.remaining()==0)
			if i==26:ui.activate("undo")
			await process_frame
			var now=Time.get_ticks_usec()
			intervals.append((now-prev)*.001)
			prev=now
		print("CAP ",cap," FPS ",snappedf(120000000.0/(prev-start),.01)," frames ",stats(intervals)," press+drag ",stats(presses)," release ",stats(drops)," mem ",Performance.get_monitor(Performance.MEMORY_STATIC))
	Engine.max_fps=60
	pointer.move_to(a)
	var t=Time.get_ticks_usec()
	while ui.hand_lift.get(ui.hand[0].id,0)<1:await process_frame
	print("hover ms ",(Time.get_ticks_usec()-t)*.001)
	pointer.drag(a,ui.center)
	t=Time.get_ticks_usec()
	while ui.returns:await process_frame
	print("return ms ",(Time.get_ticks_usec()-t)*.001)
	var loops=10 if "--long" in OS.get_cmdline_user_args() else 2
	for match_id in loops:
		ui.begin()
		ui.choose_champion(ui.s.heroes[0])
		for i in 140:
			if ui.s.result:break
			if ui.s.get("pending"):ui.answer_counter(true)
			elif ui.stage==ui.ATTACK:ui.click_cell(ui.units[ui.s.attackTargets[0]].pos)
			else:ui.submit()
			ui.advance_combat(1000)
		assert(ui.s.result)
		await process_frame
		print("MATCH ",match_id," round ",ui.s.round," result ",ui.s.result.reason," mem ",Performance.get_monitor(Performance.MEMORY_STATIC)," nodes ",Performance.get_monitor(Performance.OBJECT_NODE_COUNT)," orphan ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	print("BENCH DONE")
	pointer.ui=null
	ui.queue_free()
	await process_frame
	quit()

