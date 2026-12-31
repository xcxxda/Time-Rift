extends SceneTree
var ui
var pointer=preload("res://tests/smoke.gd").new()
var shots={}
var directions=[[1,0],[0,1],[-1,1],[-1,0],[0,-1],[1,-1]]
func _initialize():call_deferred("run")

func capture(tag):
	if shots.has(tag):return
	shots[tag]=true
	ui.queue_redraw()
	await process_frame
	ui.queue_redraw()
	if DisplayServer.get_name()!="headless":await ui.snapshot("flow-"+tag)

func geometry(id):
	var state=ui.s
	var originals=ui.units
	ui.s=state.duplicate(true)
	ui.units=originals.duplicate(true)
	var u=ui.units[id]
	ui.s.board=[u]
	u.pos=[0,0]
	ui.pick={"id":id}
	var table={}
	var step_y=ui.row_step
	var lane=ui.lane_width
	ui.row_step=42
	ui.lane_width=82
	ui.s.moves={id:table}
	for side in 2:
		ui.s.player=side
		for n in [1,2]:
			table.clear()
			for d in directions:
				var path=[]
				for step in range(1,n+1):
					var x=[d[0]*step,d[1]*step]
					path.append(x)
					table[ui.key(x)]=path.duplicate()
			for d in directions:
				var p=ui.cell_center([d[0]*(4+n),d[1]*(4+n)])
				assert(ui.same(ui.smart.resolve(ui,p),[d[0]*n,d[1]*n]))
			var border=ui.cell_center([3,0]).lerp(ui.cell_center([0,3]),.5)
			var first=ui.smart.resolve(ui,border)
			for j in 40:assert(ui.same(first,ui.smart.resolve(ui,border+Vector2(j%2,0))))
		table.clear()
		assert(ui.smart.resolve(ui,ui.cell_center([2,0]))==null)
	ui.row_step=step_y
	ui.lane_width=lane
	ui.s=state
	ui.units=originals
	ui.pick={}
	ui.smart.reset()
	print("Six directions / flipped seats / 1 and 2 points / jitter / no candidate OK")

func moves():
	var chosen=[]
	for id in ui.s.moves:
		var u=ui.units[id]
		var start=ui.cell_center(u.pos)
		for path in ui.s.moves[id].values():
			if not path or ui.occupant(path.back()):continue
			var end=ui.cell_center(path.back())
			if path.size()>ui.distance(u.pos,path.back()) and not shots.has("detour"):
				pointer.press(start)
				pointer.move_to(end)
				await capture("detour")
				ui.cancel_drag()
			if chosen.size()<=1 and not chosen.any(func(c):return c.id==id or c.end==end):
				chosen.append({"id":id,"start":start,"end":end})
	if not chosen:return
	if not shots.has("projection"):
		var first=chosen[0]
		geometry(first.id)
		pointer.press(first.start)
		pointer.move_to(first.end)
		ui.time+=.2
		await capture("projection")
		assert(ui.range_landing)
		ui.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		assert(not ui.dragging and not ui.actions)
		for i in 2:
			pointer.press(first.start)
			pointer.move_to(first.end)
			if i==0:pointer.click(first.end,MOUSE_BUTTON_RIGHT)
			else:
				var esc=InputEventKey.new()
				esc.pressed=true
				esc.keycode=KEY_ESCAPE
				ui.handle_input(esc)
			assert(not ui.dragging and not ui.actions)
		var old=root.size
		root.size=Vector2i(1024,576)
		await process_frame
		pointer.press(first.start)
		pointer.press(first.end,false)
		assert(ui.actions.size()==1)
		root.size=old
		await process_frame
		await process_frame
		ui.activate("undo")
		assert(not ui.actions)
		ui.feel.debug_open=true
		ui.feel_panel.page=2
		await capture("panel")
		ui.feel_panel.page=0
		ui.feel.debug_open=false
	if chosen.size()==2 and not shots.has("plans"):
		for a in chosen:pointer.drag(a.start,a.end)
		assert(ui.actions.size()==2)
		ui.time+=.25
		await capture("plans")
		pointer.click(chosen[0].end)
		assert(ui.actions.size()==1)
		ui.activate("undo")
		assert(ui.actions.size()==2)
		ui.activate("undo")
		ui.activate("undo")
		assert(ui.actions.is_empty())
	if shots.has("edge") and shots.has("snap"):return
	for a in chosen:
		for p in [Vector2(812,76),Vector2(242,340),Vector2(1340,352),Vector2(700,220),Vector2(470,180)]:
			var tag="edge" if ui.cell_at(p)==null else "snap"
			if shots.has(tag):continue
			pointer.press(a.start)
			pointer.move_to(p)
			var x=ui.smart.resolve(ui,p)
			if not ui.smart.corrected:
				ui.cancel_drag()
				continue
			ui.time+=.2
			await capture(tag)
			print("check ",tag," ",x," ",ui.cursor_cell," p ",p," mouse ",ui.mouse," press ",ui.press.get("origin")," drag ",ui.dragging," pick ",ui.pick)
			assert(ui.same(x,ui.cursor_cell))
			var start=Time.get_ticks_usec()
			for j in 500:assert(ui.same(x,ui.smart.resolve(ui,p)))
			print(tag," ",ui.units[a.id].pos," to ",x," mean resolve us ",(Time.get_ticks_usec()-start)/500.0)
			pointer.press(p,false)
			assert(ui.actions.size()==1 and ui.same(ui.actions[0].pos,x))
			var saved=ui.actions.duplicate(true)
			if ui.cell_center(x)!=a.end:
				pointer.drag(ui.cell_center(x),a.end)
				assert(ui.actions.size()==1 and ui.same(ui.actions[0].pos,ui.cell_at(a.end)))
				ui.activate("undo")
				assert(ui.actions==saved)
			ui.activate("undo")
			assert(not ui.actions)
			ui.smart.feedback.clear()

func run():
	ui=load("res://ui/Main.tscn").instantiate()
	root.add_child(ui)
	ui.test_mode=true
	ui.set_process(false)
	pointer.ui=ui
	var tests=JSON.parse_string(FileAccess.get_file_as_string("res://reports/v2-commands.json"))
	for t in tests:
		ui.settings.merge({"seed":t.seed,"mode":"ai","left":t.left,"right":t.right,"front":null},true)
		ui.begin()
		for cmd in t.inputs:
			if cmd.p!=0:continue
			ui.advance_combat(1000)
			ui.finish_cues()
			ui.rail.step(ui,2)
			ui.time+=2
			if ui.stage==ui.MOVE:await moves()
			if ui.stage==ui.ATTACK:
				var slots=ui.rail.slots
				assert(slots and slots[0].id==ui.s.order[0])
				assert(slots.all(func(b):return b.legal and b.left>0))
				if slots.any(func(b):return b.owner==0) and slots.any(func(b):return b.owner==1):
					await capture("both")
			var action=cmd.duplicate(true)
			if action.has("counter"):action.transaction=ui.s.pending.id
			var reply=ui.bridge.request(action)
			assert(not reply.has("error"),reply.get("error",""))
			ui.receive(reply)
			var q=ui.combat
			for f in q.timeline:
				if f.kind not in ["attack","counter"]:continue
				if f.kind=="attack" and f.event.get("lead",0)>0 and f.event.lineup.all(func(u):return u.owner==1):
					ui.time+=maxf(0,f.start-q.clock-.16)
					ui.advance_combat(maxf(0,f.start-q.clock-.16))
					ui.rail.step(ui,.3)
					assert(ui.rail.slots[0].id==f.id)
					await capture("enemy")
				ui.advance_combat(maxf(0,f.start+f.hit+.04-q.clock))
				ui.time+=.05
				ui.rail.step(ui,.06)
				assert(not ui.rail.slots.any(func(u):return u.id==f.id))
				if ui.rail.slots.size()>0:await capture(f.kind)
		ui.advance_combat(1000)
		assert(ui.s.result==t.result)
		print("Match ",t.seed," ",shots.keys()," nodes ",get_node_count()," orphans ",Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)," memory ",OS.get_static_memory_usage())
	await detour()
	assert(shots.size()==10)
	print("FLOW COMPLETE ",shots.keys())
	pointer.ui=null
	ui.queue_free()
	await process_frame
	quit()


func detour():
	var list=ui.decks[1].cards.duplicate()
	list[3]="building_gate_bastion"
	ui.settings.merge({"left":1,"right":0,"seed":4,"mode":"ai","front":null},true)
	ui.begin()
	var opts=ui.settings.duplicate(true)
	opts.clientDecks=[{"cards":list,"name":"绕行"},null]
	ui.receive(ui.bridge.request({"start":opts}))
	var id=ui.s.heroes[0].id
	ui.receive(ui.bridge.request({"actions":[{"id":id,"pos":[-3,-1]}]}))
	ui.advance_combat(1000)
	ui.receive(ui.bridge.request({"actions":[]}))
	ui.advance_combat(1000)
	var wall=ui.s.hand.filter(func(c):return c.defId=="building_gate_bastion")[0]
	ui.receive(ui.bridge.request({"actions":[{"id":wall.id,"pos":[-2,-1]}]}))
	ui.advance_combat(1000)
	ui.finish_cues()
	ui.time+=2
	var path=ui.s.moves[id]["-1,-1"]
	assert(path.size()==3 and path.all(func(x):return not ui.same(x,[-2,-1])))
	var pos=ui.cell_center([-1,-1])
	pointer.press(ui.cell_center([-3,-1]))
	pointer.move_to(pos)
	ui.time+=.25
	await capture("detour")
	assert(ui.same(ui.cursor_cell,[-1,-1]))
	var count=ui.bridge.requests
	for i in 30:
		pointer.move_to(pos+Vector2(i%3,i%5))
		ui.queue_redraw()
		await process_frame
	assert(count==ui.bridge.requests)
	print("Detour ",path," 30 rendered hover frames: 0 additional requests")
	pointer.press(pos,false)
	assert(ui.actions.size()==1 and ui.same(ui.actions[0].pos,[-1,-1]))
