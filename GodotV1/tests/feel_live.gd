extends SceneTree
# Measure rendered combat separately from synthetic hand interactions.
func _initialize():call_deferred("run")

func run():
	var ui=load("res://ui/Main.tscn").instantiate()
	root.add_child(ui)
	ui.test_mode=true
	ui.settings.merge({"seed":1103,"mode":"ai","left":1,"right":3},true)
	ui.begin()
	ui.choose_champion(ui.s.heroes[0])
	var frames=[]
	var request=[]
	var attacks=0
	for i in 120:
		if ui.s.result or frames.size()>=430:break
		var start=Time.get_ticks_usec()
		if ui.s.get("pending"):ui.answer_counter(true)
		elif ui.stage==ui.ATTACK:ui.click_cell(ui.units[ui.s.attackTargets[0]].pos)
		else:ui.submit()
		request.append((Time.get_ticks_usec()-start)*.001)
		for f in ui.combat.timeline:
			if f.kind in ["attack","counter"]:attacks+=1
		await process_frame
		while ui.combat.busy():
			var before=Time.get_ticks_usec()
			await process_frame
			frames.append((Time.get_ticks_usec()-before)*.001)
	assert(attacks>0 and frames.size()>120)
	frames.sort()
	request.sort()
	print("LIVE frames ",frames.size()," strikes ",attacks," fps ",snappedf(1000.0*frames.size()/frames.reduce(func(a,b):return a+b),.01)," ms median ",frames[frames.size()/2]," p95 ",frames[int(.95*frames.size())]," max ",frames.back()," >20 ms ",frames.filter(func(v):return v>20).size())
	print("BRIDGE calls ",request.size()," median ms ",request[request.size()/2]," worst ",request.back())
	ui.queue_free()
	await process_frame
	quit()
