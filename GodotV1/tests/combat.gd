extends SceneTree

# Run after node tests/presentation.mjs --baseline
var ui
var seen={}
var shots={}
var multi=false

func test_ai_batch():
	ui.settings.merge({"seed":1103,"mode":"ai","left":1,"right":3},true)
	ui.begin()
	ui.choose_champion(ui.s.heroes[0])
	var q=ui.combat
	for i in 125:
		if ui.s.result:break
		if ui.s.get("pending"):ui.answer_counter(true)
		elif ui.stage==ui.ATTACK:ui.click_cell(ui.units[ui.s.attackTargets[0]].pos)
		else:ui.submit()
		var strikes=q.timeline.filter(func(f):return f.kind=="attack")
		if strikes.size()>1 and strikes[0].id!=strikes[1].id:
			var count=q.timeline.size()
			var state=ui.s.duplicate(true)
			ui.submit()
			assert(ui.s==state)
			q.shake=false
			q.reduced=true
			for rate in 3:
				q.speed=rate
				var previous=q.clock
				ui.advance_combat(.01)
				assert(is_equal_approx(q.clock-previous,.01*q.SPEED[rate]))
				for id in q.board:assert(q.offset(ui,id)==Vector2.ZERO)
			q.speed=0
			q.reduced=false
			q.shake=true
			ui.set_process(true)
			while q.busy():await process_frame
			ui.set_process(false)
			assert(q.index==count and ui.s==state)
			print("REAL TIME AI BATCH ",strikes.size()," ATTACKS, INPUT GUARD, SPEED AND REDUCED MOTION OK")
			return
		ui.advance_combat(1000)
	assert(false,"No multi-attacker AI batch")

func test_mixer():
	if DisplayServer.get_name()=="headless":return
	var tap=AudioEffectCapture.new()
	tap.buffer_length=.4
	var slot=AudioServer.get_bus_effect_count(0)
	AudioServer.add_bus_effect(0,tap)
	for key in ui.sound.CUES:
		for p in ui.sound.players.values():p.stop()
		await create_timer(.06).timeout
		tap.clear_buffer()
		ui.sound.play(key)
		await create_timer(.15).timeout
		var peak=0.0
		for v in tap.get_buffer(tap.get_frames_available()):
			peak=maxf(peak,absf(v.x))
		print(key," peak ",peak)
		assert(peak>.0001 and peak<1.0,key)
	AudioServer.remove_bus_effect(0,slot)
	print("GODOT MASTER BUS OK")

func _initialize():
	call_deferred("run")

func capture(tag):
	if shots.has(tag):return
	shots[tag]=true
	ui.queue_redraw()
	await process_frame
	if "--shots" in OS.get_cmdline_user_args():await ui.snapshot("combat-"+tag)

func run():
	ui=load("res://ui/Main.tscn").instantiate()
	root.add_child(ui)
	ui.test_mode=true
	ui.set_process(false)
	var q=ui.combat
	ui.sound.enabled=true
	for key in ui.sound.CUES:
		var samples=ui.sound.players[key].stream.data
		assert(samples.size()>1000 and samples.count(0)<samples.size()*.9)
	print("PROCEDURAL CUES ",ui.sound.players.size()," OK")
	await test_mixer()
	var tests=JSON.parse_string(FileAccess.get_file_as_string("res://reports/v2-commands.json"))
	for test in tests:
		ui.settings.merge({"seed":test.seed,"mode":"local","front":null,"left":test.left,"right":test.right},true)
		ui.begin()
		q.speed=0
		for cmd in test.inputs:
			assert(cmd.p==ui.s.player)
			if cmd.has("counter"):cmd.transaction=ui.s.pending.id
			var state=ui.bridge.request(cmd)
			if state.get("passing",false):
				ui.receive(state)
				state=ui.bridge.request({"ready":true})
			assert(not state.has("error"),state.get("error",""))
			var original=state.board.duplicate(true)
			ui.receive(state)
			var n=q.timeline.size()
			if q.busy():
				q.enqueue(state.presentation,ui.units)
				assert(q.timeline.size()==n)
			var attackers={}
			var applied=q.applied
			for f in q.timeline:
				var e=f.event
				assert(e.seq<=q.watermark)
				seen[f.kind]=seen.get(f.kind,0)+1
				if f.kind in ["attack","counter"]:
					attackers[f.id]=true
					seen[f.style]=seen.get(f.style,0)+1
					assert(f.length>=.30 and f.length<=.50)
					if f.style=="melee":assert(is_equal_approx(f.hit,.17))
				if f.kind=="damage":
					assert(e.before.health-e.after.health==e.amount)
					var hits=q.timeline.filter(func(a):return a.kind in ["attack","counter"] and a.event.target==e.id and a.id==e.get("source") and a.start<=f.start)
					if hits and e.kind in ["line","melee"]:
						assert(is_equal_approx(hits.back().start+hits.back().hit,f.start))
					if e.after.type=="crystal" and e.after.health==0:seen["broken"]=1
				if f.kind=="death":assert(e.before and e.after==null)
			if attackers.size()>1:multi=true
			while q.busy():
				var elapsed=q.clock
				var next=q.timeline[q.index] if q.index<n else null
				if next and next.kind=="death":assert(q.board.has(next.id))
				ui.advance_combat(.027)
				assert(q.clock>elapsed)
				for f in q.active:
					var tag=f.kind
					if tag in ["attack","counter"]:
						if f.age<f.hit*.58:continue
						if tag=="attack":tag=f.style
					if tag=="damage" and f.event.after.type=="crystal" and f.event.after.health==0:
						tag="broken"
						assert(ui.modal!="result")
					if tag in ["melee","line","beam","orb","counter","damage","shield","heal","evolve","death","deathrattle","broken"] and f.age>(.22 if tag=="broken" else .055) and not shots.has(tag):
						await capture(tag)
			assert(q.applied-applied==n)
			assert(ui.s.board==original and q.board==ui.units)
		assert(ui.s.result==test.result and ui.modal=="result")
		print("MATCH ",test.seed," OK, playback events ",q.applied)
	for key in ["melee","line","attack","counter","shield","deathrattle","death","evolve","heal","broken"]:assert(seen.has(key),key)
	assert(multi)
	await test_ai_batch()
	print("COMBAT OK ",seen," shots ",shots.keys())
	ui.queue_free()
	await process_frame
	quit()
