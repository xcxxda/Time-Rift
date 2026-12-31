extends SceneTree
func _initialize():call_deferred("run")

func run():
	var ui=load("res://ui/Main.tscn").instantiate()
	root.add_child(ui)
	ui.test_mode=true
	var pointer=preload("res://tests/smoke.gd").new()
	pointer.ui=ui
	ui.settings.merge({"seed":1103,"mode":"ai","left":1,"right":3},true)
	ui.begin()
	ui.choose_champion(ui.s.heroes[0])
	ui.submit()
	ui.advance_combat(1000)
	ui.finish_cues()
	await pointer.frame()
	var world=ui.sanctum
	var state=ui.s.duplicate(true)
	var actions=ui.actions.duplicate(true)
	assert(ui.screen=="fight" and world.built)
	for x in ui.s.cells:
		var p=ui.cell_center(x)
		assert(world.project(p).distance_to(p)<.05 and ui.same(ui.cell_at(p),x))
	for id in ["fire0","flag0","sun","shield","fire1","flag1","base1","base0"]:
		var p=world.zones[id][0]
		pointer.move_to(p)
		for i in 6:await process_frame
		pointer.click(p)
		print(id," ",p," ",world.pulses.has(id))
		assert(world.pulses.has(id) and ui.s==state and ui.actions==actions and not ui.pick)
		for i in 19:await process_frame
	ui.pick={"id":"test"}
	assert(not world.interact(ui,world.ALTAR))
	ui.pick={}
	ui.modal="pause"
	assert(not world.interact(ui,world.FIRES[0]))
	ui.modal=""
	ui.low_quality=true
	ui.no_ambient=true
	var frozen=world.clock
	await pointer.frame()
	assert(world.clock==frozen and not world.sun.shadow_enabled)
	print("8 PROP ZONES, STATE, INPUT PRIORITY, RAY, QUALITY OK")
	ui.queue_free()
	await process_frame
	quit()
