extends SceneTree
# --write-movie <absolute-output-path>.avi --fixed-fps 30 --audio-driver Dummy --script tests/flow_video.gd
var ui
var pointer=preload("res://tests/smoke.gd").new()
func _initialize():call_deferred("run")
func run():
	ui=load("res://ui/Main.tscn").instantiate()
	root.add_child(ui)
	ui.test_mode=true
	pointer.ui=ui
	ui.set_process(false)
	var t=JSON.parse_string(FileAccess.get_file_as_string("res://reports/v2-commands.json"))[0]
	ui.settings.merge({"seed":t.seed,"mode":"ai","front":null,"left":t.left,"right":t.right},true)
	ui.begin()
	ui.combat.speed=0
	var moved=false
	var fights=0
	for cmd in t.inputs:
		if cmd.p!=0:continue
		ui.advance_combat(1000)
		ui.finish_cues()
		if not moved and ui.stage==ui.MOVE and ui.s.moves.has("c3"):
			var a=ui.cell_center(ui.units.c3.pos)
			var b=Vector2(700,220)
			pointer.press(a)
			for i in 72:
				pointer.move_to(a.lerp(b,smoothstep(0,45,i)))
				ui._process(1.0/30)
				await process_frame
			pointer.press(b,false)
			for i in 25:
				ui._process(1.0/30)
				await process_frame
			ui.activate("undo")
			moved=true
		if ui.s.pending:
			for i in 64:
				ui._process(1.0/30)
				await process_frame
			cmd.transaction=ui.s.pending.id
		ui.receive(ui.bridge.request(cmd))
		if ui.combat.timeline.any(func(f):return f.kind=="attack"):
			while ui.combat.busy():
				ui._process(1.0/30)
				await process_frame
			fights+=1
			if fights>=5:break
	print("DEMO ",moved," batches ",fights)
	pointer.ui=null
	ui.queue_free()
	await process_frame
	quit()
