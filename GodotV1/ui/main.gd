extends "res://ui/collection.gd"

var feel_panel=preload("res://ui/feel_panel.gd").new()
var dev_mode=OS.is_debug_build() or "--feel" in OS.get_cmdline_user_args()
var deck_notes=[
	"嘲讽与治疗保护水晶，依靠承伤进阶。",
	"高速接近远程目标，以追随强化突袭。",
	"亡语衍生物补充阵线，积累灵魂印记。",
	"集结破城兵力，直接威胁建筑与水晶。",
	"布置六轴远射线，利用标记集中火力。",
	"交换生命与伤害，高攻速收割残血。",
	"远程治疗支援阵线，维持持续作战能力。",
	"两座工事协同防守，构筑建筑火力网。"
]

func _ready():
	Engine.max_fps=60
	setup_paint()
	add_child(sanctum)
	sanctum.setup()
	combat.feel=feel
	sound.feel=feel
	add_child(sound)
	load_feedback()
	settings=JSON.parse_string(FileAccess.get_file_as_string("res://data/ui.json"))
	if not bridge.connect_engine():
		hint=bridge.error
		hint_until=INF
		return
	var meta=bridge.request({"meta":true})
	if meta.has("error"):
		hint=meta.error
		hint_until=INF
		return
	decks=meta.decks
	for entry in meta.definitions:
		defs[entry.id].mode=entry.mode
		defs[entry.id].keywords=entry.keywords
	var args=OS.get_cmdline_user_args()
	test_mode="--smoke" in args or "--capture" in args
	setup_book(meta)
	if test_mode:
		smoke("--capture" in args)

func _exit_tree():
	for player in sound.players.values():player.stop()
	sound.voices.clear()
	bridge.close()

func _process(delta):
	sync_inputs()
	delta*=feel.v.tempo
	time+=delta
	if not combat.reduced and not no_ambient:sanctum.clock+=delta
	if feel.debug_open:feel_panel.tick(self,delta)
	advance_combat(delta)
	rail.step(self,delta)
	smart.tick(self,delta)
	if not test_mode:mouse=get_local_mouse_position()
	if screen=="fight" and not combat.busy() and (stage!=ATTACK or rail.hand_view):advance_hand(delta)
	queue_redraw()

func load_feedback():
	var cfg=ConfigFile.new()
	if cfg.load("user://feedback.cfg")!=OK:return
	combat.speed=clampi(int(cfg.get_value("battle","speed",0)),0,2)
	combat.shake=cfg.get_value("battle","shake",true)
	low_quality=cfg.get_value("battle","low_quality",false)
	no_ambient=cfg.get_value("battle","no_ambient",false)
	combat.reduced=cfg.get_value("battle","reduced",false)
	sound.enabled=cfg.get_value("battle","sound",true)

func save_feedback():
	var cfg=ConfigFile.new()
	cfg.set_value("battle","speed",combat.speed)
	cfg.set_value("battle","shake",combat.shake)
	cfg.set_value("battle","low_quality",low_quality)
	cfg.set_value("battle","no_ambient",no_ambient)
	cfg.set_value("battle","reduced",combat.reduced)
	cfg.set_value("battle","sound",sound.enabled)
	cfg.save("user://feedback.cfg")

func advance_combat(delta):
	if not combat.busy():return
	combat.advance(delta,sound)
	if not combat.busy():
		rail.finish(self)
		rail.focus_age=0
		bindings.clear()
		if s.result:modal="result"
		else:prepare_cues()
		var next=buffered
		buffered={}
		if next and not s.result and modal=="" and stage==ATTACK and s.order and s.order[0]==next.actor:
			var u=occupant(next.cell)
			if u.get("id")==next.id and u.health>0 and legal(next.cell,u):
				click_cell(next.cell)

func _input(event):
	if not test_mode:handle_input(event)

func hover_index():
	return super.hover_index() if modal=="" and not feel.debug_open else -1

func clear_pick():
	pick={}
	selected={}

func inspect_at(pos):
	if modal!="":
		activate("close")
		return
	if screen not in ["fight","opening"]:return
	var b=hit(pos)
	var card={}
	inspected={}
	if b and (b[1].begins_with("hand:") or b[1] in ["reserve","champion"]):
		card=b[2]
	elif screen=="fight":
		var x=cell_at(pos)
		if x!=null:
			card=projected_at(x)
			if card:inspected=card
			if not card:card=planned_at(x)
	if card and definition(card):
		activate("info",live_card(card))
	else:clear_pick()

func cancel_drag():
	if dragging:
		if smart.active(self):smart.play(self,press.card,press.card.pos,false)
		if card_drag():start_return()
		actions=press.actions
		pick=press.pick
		selected=press.selected
	dragging=false
	press={}

func track(card,pos,origin):
	returns.erase(card.id)
	feel.flights.erase(card.id)
	if origin=="hand":sound.play("pickup")
	press={"start":pos,"card":card,"origin":origin,"actions":actions.duplicate(true),
		"pick":pick.duplicate(true),"selected":selected}

func drag_to(pos):
	if not press or dragging:return
	var threshold=feel.v.drag_px if press.origin=="move" else (10 if press.origin=="hand" else 7)
	if pos.distance_to(press.start)<threshold:return
	if press.origin=="attack":
		dragging=true
		return
	hint_until=0
	var c=press.card
	if press.origin=="move":
		smart.begin(self)
		drop_action(c.id)
		pick={"id":c.id}
		selected={}
	else:
		# Keep the existing plan and mana intact until the engine approves replacement.
		press.block=card_block(c)
		press.angle=0.0
		press.last=press.start
		if stage==PLAY:
			if pick.get("id")!=c.id:pick={"id":c.id}
			selected=c
	dragging=true

func release_card(pos,force):
	drag_to(pos)
	var x=drop_cell(pos)
	if press.origin=="attack":
		var strike=dragging and x!=null and legal(x,occupant(x))
		press={}
		dragging=false
		if strike:click_cell(x)
		return
	var c=press.card
	var from_board=press.origin=="move"
	if from_board and dragging:
		x=smart.resolve(self,pos,force)
	if dragging:
		if card_drag():
			var reason=drop_error(x)
			if reason!="":
				notify(reason)
				cancel_drag()
				return
		if x==null or not legal(x,occupant(x)) or (from_board and not force and occupant(x).get("owner")==s.player):
			cancel_drag()
			return
		click_cell(x,force)
		if pick and hint_until>time:
			cancel_drag()
			return
		if from_board and not pick and occupant(x).is_empty():smart.play(self,c,x,true)
	elif from_board:
		if press.get("ghost",false):
			smart.history.append(actions.duplicate(true))
			drop_action(c.id)
			clear_pick()
		else:click_cell(c.pos,force)
	elif press.origin=="planned":
		drop_action(c.id)
		refresh_plan()
		clear_pick()
		select_card(c)
	elif press.origin=="hand":
		select_card(c)
	press={}
	dragging=false

func handle_input(event):
	if dev_mode and feel_panel.input(self,event):return
	if rail.input(self,event):return
	if screen=="album" and modal=="" and book_input(event):return
	if event is InputEventKey and event.keycode==KEY_ALT:tactical=event.pressed
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_ESCAPE:
			buffered={}
			if press:cancel_drag()
			elif modal!="":activate("close")
			elif screen=="fight" and pick:clear_pick()
			elif screen in ["fight","opening"]:modal="pause"
			elif screen!="pass":screen="lobby"
		if event.keycode==KEY_F11:
			var win=get_window()
			win.mode=Window.MODE_WINDOWED if win.mode==Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	if event is InputEventMouseMotion:
		mouse=event.position
		if press:
			drag_to(mouse)
			if smart.active(self):
				smart.force=event.shift_pressed
		return
	if not event is InputEventMouseButton:return
	var pos=event.position
	mouse=pos
	if screen=="fight" and combat.busy() and modal=="":
		if event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
			var control=hit(pos)
			if control and control[1] in ["speed","pause"]:
				buffered={}
				activate(control[1])
			else:buffer_target(pos)
		elif event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:buffered={}
		return
	if screen=="fight" and event.pressed:finish_cues()
	if event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:
		if press:cancel_drag()
		else:inspect_at(pos)
		return
	if event.button_index!=MOUSE_BUTTON_LEFT:return
	if not event.pressed:
		if press:release_card(pos,event.shift_pressed)
		return
	if press:cancel_drag()
	var b=hit(pos)
	if screen=="fight" and modal=="" and (stage!=ATTACK or rail.hand_view):
		var i=hand_index(pos)
		if i>=0:b=[hand_rect(i),"hand:"+str(i),hand[i]]
		elif b and b[1].begins_with("hand:"):b=[]
	if b:
		if b[1].begins_with("hand:") or b[1]=="reserve":
			if not s.result:track(b[2],pos,"hand")
		else:activate(b[1],b[2])
		return
	if screen!="fight" or modal!="" or s.result or s.get("pending"):return
	if sanctum.interact(self,pos):return
	var x=cell_at(pos)
	if x==null:return
	var unit_here=occupant(x)
	var plan=planned_at(x)
	if stage==MOVE and unit_here.is_empty() and not event.shift_pressed and not pick:
		for a in actions:
			if same(a.get("pos"),x):
				track(units[a.id],pos,"move")
				press.ghost=true
				return
	if stage==ATTACK and not s.order.is_empty() and unit_here.get("id")==s.order[0]:
		track(unit_here,pos,"attack")
	elif stage==PLAY and plan and not pick:
		track(plan,pos,"planned")
	elif stage==MOVE and not event.shift_pressed and s.moves.has(unit_here.get("id","")):
		track(unit_here,pos,"move")
	else:click_cell(x,event.shift_pressed)

func _notification(what):
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_FOCUS_OUT]:
		tactical=false
		buffered={}
		feel.slider=""
		if press:cancel_drag()
		carry={}

func choose_champion(c):
	if waiting_deal:start_cues()
	var previous=null
	for a in actions:
		if is_hero(a.id):previous=a
	var cells=s.heroSpawn.duplicate()
	if previous:
		if previous.id==c.id:
			screen="fight"
			return
		cells.push_front(previous.pos)
		drop_action(previous.id)
		refresh_plan()
	clear_pick()
	screen="fight"
	select_card(c)
	for x in cells:
		if legal(x,occupant(x)):
			queue_action({"id":c.id,"pos":x})
			return
	notify("请空出一个英雄部署格")

func activate(action,arg=null):
	sound.play("button")
	if action.begins_with("lib_"):
		book_action(action,arg)
		return
	var key_id=action.get_slice(":",0)
	if key_id in ["ai","quick","duel","index"] and decks.is_empty():return
	var i=int(action.get_slice(":",1))
	match key_id:
		"speed","shake","reduced","sound","quality","ambient":
			match key_id:
				"speed":combat.speed=(combat.speed+1)%3
				"shake":combat.shake=not combat.shake
				"reduced":combat.reduced=not combat.reduced
				"quality":low_quality=not low_quality
				"ambient":no_ambient=not no_ambient
				"sound":sound.enabled=not sound.enabled
			save_feedback()
		"quick": settings.mode="ai";begin()
		"duel","ai":
			settings.mode="local" if key_id=="duel" else "ai"
			screen="setup"
			chosen_side=0
			setup_page=int(settings.left)/SETUP_PAGE
		"index":open_collection(screen)
		"setup_new":open_collection("setup");begin_edit(-1)
		"deckpage":setup_page+=i
		"side":
			chosen_side=i
			setup_page=int(settings.left if i==0 else settings.right)/SETUP_PAGE

		"choose":
			settings["left" if chosen_side==0 else "right"]=i
		"seed":settings.seed=1+(int(settings.seed)*1664525+1013904223)%999999
		"backfight":screen="fight"
		"champion":choose_champion(arg)
		"reselect":
			clear_pick()
			screen="opening"

		"start":begin()


		"close":modal="";inspected={}
		"lobby":
			combat.reset()
			rail.clear()
			screen="lobby";modal="";pick={};actions=[]
			if not decks.is_empty():hint_until=0
		"help","pause","grave","log","mulligan":modal=key_id
		"info":detail=arg;modal="detail"
		"coord":show_coords=not show_coords;modal=""
		"counter","decline":
			if rail.ready:answer_counter(key_id=="counter")
		"toggle_rail":
			rail.hand_view=not rail.hand_view
			bindings.clear()
		"ready":receive(bridge.request({"ready":true}))
		"hand":select_card(hand[i])
		"dead":queue_action({"id":pick.id,"target":arg})
		"swap":queue_action({"id":arg,"kind":"mulligan"})
		"undo":
			if not pick.is_empty():pick={};selected={}
			elif stage==MOVE and smart.history:
				actions=smart.history.pop_back()
				smart.feedback.clear()
			elif not actions.is_empty():
				actions.pop_back()
				refresh_plan()
		"submit":submit()
		"export":
			var record=bridge.request({"export":true})
			if record.has("error"):notify(record.error);return
			var path="res://reports/client-replay.json" if test_mode else "user://replay-%d.json"%int(Time.get_unix_time_from_system())
			var file=FileAccess.open(path,FileAccess.WRITE)
			if not file:
				notify("保存失败，请检查目录权限")
				return
			file.store_string(record.replay)
			file.close()
			notify("已保存至 "+ProjectSettings.globalize_path(path))
		"quit":get_tree().quit()

func begin():
	if decks.is_empty():return
	reset_cues()
	sanctum.pulses.clear()
	sanctum.hover.clear()
	for core in sanctum.cores:
		core.hp=-1
		core.hit=-10.0
	hand=[]
	hand_lift.clear()
	names={"x0":"蓝方水晶","x1":"红方水晶"}
	messages=[]
	combat.reset()
	rail.clear()
	event_id=0
	units={}
	var launch=settings.duplicate(true)
	launch.clientDecks=[]
	for i in [int(settings.left),int(settings.right)]:
		launch.clientDecks.append(decks[i] if i>=preset_count else null)
	receive(bridge.request({"start":launch}))

func receive(state):
	if state.has("error"):
		notify(state.error)
		return
	buffered={}
	feel.clear_motion()
	if not state.get("passing",false) and s.get("player")==state.player:
		for i in hand.size():
			feel.layout[hand[i].id]=hand_rect(i).get_center()
		for e in state.get("presentation",[]):
			if e.type=="zone" and e.to=="graveyard" and e.owner==state.player and e.get("from") in ["hand","pending"]:
				var pos=feel.layout.get(e.id,Vector2(800,750))
				feel.discarded.append({"pos":pos,"card":defs[e.card],"start":time})
	returns.clear()
	landings.clear()
	hand_lift.clear()
	dragging=false
	press={}
	bindings.clear()
	var prior=s.get("pending")
	smart.reset()
	s=state
	selected={}
	pick={}
	actions=[]
	units={}
	hand=[]
	modal=""
	hint_until=0
	if s.get("passing",false):
		screen="pass"
		messages=[]
		return
	screen="opening" if s.opening else "fight"
	stage=STAGES.find(s.phase)
	hand=s.hand
	for i in hand.size():
		var id=hand[i].id
		if feel.layout.has(id):
			feel.springs["x"+id]=Vector2(feel.layout[id].x-hand_rect(i).get_center().x,0)
	inspected={}
	apply_projection(s)
	last_events=[]
	for u in s.board:
		units[u.id]=u
		names[u.id]=u.name
	var frames=s.get("presentation",[])
	if s.settings.mode=="ai":
		for e in frames:
			if e.type=="attack" and e.get("before") and e.before.owner!=s.player and (not prior or prior.actor!=e.id):
				e.forewarn=true
	combat.enqueue(frames,units)
	rail.prepare_playback(self,frames)
	var pair=[]
	var retaliation={}
	for e in (frames if frames else s.events):
		if e.seq<=event_id:continue
		event_id=e.seq
		last_events.append(e)
		if e.type=="attack":
			pair=[e.id,e.target]
			retaliation={}
		if e.type=="counter":retaliation=e
		if e.type in ["deathrattle","phase"]:
			retaliation={}
			pair=[]
		if e.type=="death" and e.id in pair:
			pair.erase(e.id)
			if not pair:messages.append("双方同时阵亡")
		if e.type=="damage" and retaliation and retaliation.id==e.get("source") and retaliation.target==e.id and e.after.health==0:messages.append("反击击杀")
		var txt=describe(e)
		if txt:messages.append(txt)
	if messages.size()>100:messages=messages.slice(-100)
	configure_field()
	rail.reset(self)

	if s.result:stage=ATTACK
	finish_cues()
	if not combat.busy():
		if s.result:modal="result"
		else:prepare_cues()

func describe(e):
	var who=names.get(e.get("id",""),"单位").split("·")[-1]
	var target=names.get(e.get("target",""),"单位").split("·")[-1]
	match e.type:
		"round":return "第 %d 回合开始"%e.number
		"summon":return ("我方" if e.owner==s.player else "对方")+"部署 "+who
		"equip","cast":return ("我方" if e.owner==s.player else "对方")+"使用 "+defs[e.card].name
		"attack":return who+" 攻击 "+target+" · 消耗 1 次攻击"
		"counter":return who+" 选择反击 "+target+" · 消耗 1 次攻击"
		"declineCounter":return who+" 放弃反击，保留攻击机会"
		"pass":return who+" 跳过，消耗 1 次攻击"
		"actorSkipped":return who+" 无合法目标，轮空"
		"kill":return who+" 击杀 "+target
		"damage":return who+" 受到 %d 伤害"%e.amount
		"shield":return who+" 的圣盾破碎"
		"death":return who+" 阵亡"
		"heal":return who+" 恢复 %d 生命"%e.amount
		"move":return who+(" 争格回退" if e.conflict else " 移动")+"至 "+key(e.pos)
		"evolve":return "进阶为 "+e.name
		"revive":return who+" 特殊复活"
		"full","failed":return "位置或容量不足"
	return ""

func drop_action(id):
	for i in actions.size():
		if actions[i].id==id:actions.remove_at(i);return

func refresh_plan():
	if stage!=PLAY:return
	var data=bridge.request({"preview":true,"actions":actions})
	if data.has("error"):
		# A spell may have depended on the unit just removed. Keep unrelated
		# orders, even when the player moved the source after casting.
		var keep=[]
		var spells=[]
		for a in actions:
			var spell=hand.any(func(c):return c.id==a.id and definition(c).type in ["spell","relic"])
			if spell:spells.append(a)
			else:keep.append(a)
		for a in spells:
			if not bridge.request({"preview":true,"actions":keep+[a]}).has("error"):keep.append(a)
		actions=actions.filter(func(a):return a in keep)
		data=bridge.request({"preview":true,"actions":actions})
		notify("已撤销失去目标的法术")
	apply_projection(data)
	# Undo may be immediately followed by another input in the same rendered frame.
	advance_flights(0)
	for id in landings.keys():
		if not queued(id):landings.erase(id)
	feel.change_at=-10.0

func select_card(c):
	if s.result:return
	hint_until=0
	var d=definition(c)
	if queued(c.id):
		drop_action(c.id)
		refresh_plan()
		pick={};selected={}
		return
	if not usable(c):
		if stage!=PLAY:notify("当前阶段不能使用这张牌")
		elif price(c)>remaining():notify("本轮法力不足")
		elif d.type=="hero":notify("本轮已选择英雄")
		else:notify("没有满足条件的目标")
		return
	if c.id==pick.get("id"):
		pick={};selected={}
		return
	selected=c
	pick={"id":c.id}
	if d.mode=="none":queue_action(pick)
	elif d.mode=="dead_hero":modal="dead"

func queue_action(a):
	var mana_before=remaining()
	var repeat=queued(a.id)
	var plan=actions.duplicate(true)
	# Multi-step targeting may finish with a click after the drag ended.
	if stage==PLAY and selected and selected.id==a.id and queued(a.id):
		plan=plan.filter(func(old):return old.id!=a.id)
	plan.append(a)
	var answer=bridge.request({"preview":true,"actions":plan})
	if answer.has("error"):
		notify(answer.error)
		return
	if stage==MOVE:smart.history.append((press.actions if smart.active(self) else actions).duplicate(true))
	actions=plan
	if stage==PLAY:
		apply_projection(answer)
		if selected:
			start_flight(selected,a,remaining()-mana_before,repeat)
	hint_until=0
	pick={}
	selected={}
	modal=""

func click_cell(x,force=false):
	if s.result:return
	var u=occupant(x)
	var valid=legal(x,u)
	if stage==ATTACK:
		if s.get("pending") or combat.busy():return
		if valid:receive(bridge.request({"target":u.id,"revision":s.revision}))
		elif u:notify("只能攻击红色标记的目标")
		return

	if stage==MOVE:
		if pick and not u.is_empty() and u.owner!=s.player and not force:
			queue_action({"id":pick.id,"follow":u.id})
			return
		if pick and valid and (u.is_empty() or force):
			queue_action({"id":pick.id,"pos":x})
			return
		if s.moves.has(u.get("id","")):
			if queued(u.id):smart.history.append(actions.duplicate(true))
			drop_action(u.id)
			pick={} if pick.get("id")==u.id else {"id":u.id}
			return
	if stage==PLAY and pick and valid:
		var d=definition(selected)
		if d.type in ["spell","relic"]:u=projected_at(x)
		match d.mode:
			"friendly_unit_and_fixed_hex":
				if not pick.has("target"):pick.target=u.id
				else:queue_action({"id":pick.id,"target":pick.target,"pos":x})
			"two_adjacent_fixed_hexes","three_fixed_hex_line":
				if not pick.has("pos"):pick.pos=x
				else:queue_action({"id":pick.id,"pos":pick.pos,"second":x})
			"friendly_unit","repair","friendly_unit_adjacent_to_building":queue_action({"id":pick.id,"target":u.id})
			_:
				if d.type=="equipment":queue_action({"id":pick.id,"target":u.id})
				else:queue_action({"id":pick.id,"pos":x})
		return
	if pick:notify(drop_error(x) if stage==PLAY else "请选择高亮目标，按 Esc 取消")

func answer_counter(accept):
	if combat.busy() or not s.get("pending") or modal!="" or feel.debug_open:return
	receive(bridge.request({"counter":accept,"transaction":s.pending.id,"player":s.player}))

func submit():
	if combat.busy() or s.get("pending"):return
	if s.result:modal="result";return
	if pick:notify("请先选择目标，或按 Esc 取消");return
	if s.opening and scheduled_heroes()==0:
		screen="opening"
		return
	receive(bridge.request({"target":null,"revision":s.revision} if stage==ATTACK else {"actions":actions}))

func _draw():
	if screen!="fight":sanctum.render_target_update_mode=SubViewport.UPDATE_DISABLED
	bindings.clear()
	match screen:
		"proof":
			draw_rect(SCREEN,INK)
			for i in catalog.size():
				var p=Vector2(i%16*100,i/16*112)
				art(catalog[i],Rect2(p+Vector2(4,0),Vector2(92,92)))
				label_at(catalog[i].name.split("·")[-1],p+Vector2(50,101),13,PAPER,body,1)
		"lobby":draw_lobby()
		"setup":draw_setup()
		"album":draw_album()
		"fight":battlefield()
		"opening":draw_opening()
		"pass":
			draw_rect(SCREEN,INK)
			label_at("请交给玩家 %d"%(s.player+1),Vector2(800,360),46,GOLD,display,1)
			label_at("双方指令已隔离，接手后可查看自己的手牌。",Vector2(800,443),21,DIM,body,1)
			button(Rect2(648,505,304,69),"进入战场","ready",true,23)
	if screen=="fight" and not combat.busy() and not dragging and not modal and not pick:
		for tip in sanctum.tips:
			if mouse.distance_to(tip[0])<12:
				var t=tip[2]+"   ·   "+tip[1]
				if tip.size()>3 and tip[3]:t+="  ·  "+tip[3].left(54)+("…" if tip[3].length()>54 else "")
				var width=body.get_string_size(t,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+36
				var at=Vector2(clampf(mouse.x,width/2,1600-width/2),maxf(36,mouse.y-48))
				bevel_plate(Rect2(at-Vector2(width/2,20),Vector2(width,40)),INK,GOLD,9)
				label_at(t,at,16,PAPER,body,1)
				break
	if modal!="":draw_modal()
	if time<hint_until:
		var w=clampf(body.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+75,250,1450)
		var pos=Vector2(592,862) if screen=="album" else Vector2(800,128)
		plate(Rect2(pos-Vector2(w*.5,25),Vector2(w,50)),Color("131626f5"),GOLD)
		label_at(hint,pos,18,PAPER,body,1)

	if feel.debug_open:feel_panel.paint(self)

func backdrop():
	draw_texture_rect(lobby,SCREEN,false)
	draw_rect(SCREEN,Color("050d1bdc"))

func draw_opening():
	draw_texture_rect(arena,SCREEN,false,Color("465268"))
	draw_rect(SCREEN,Color("050f1dad"))
	dust()
	var accent=AZURE if s.player==0 else RED
	var team_name=s.names[s.player]
	var side="蓝方" if s.player==0 else "红方"
	label_at(side+"   /   "+team_name,Vector2(800,96),18,accent,body,1,false)
	label_at("选择首发英雄",Vector2(800,159),44,PAPER,display,1)
	label_at("选择一名英雄出战，其余英雄留在候补区",Vector2(800,216),18,DIM,body,1,false)
	var cards=s.heroes
	for i in cards.size():
		var c=cards[i]
		var d=definition(c)
		var x=800+(i-(cards.size()-1)*.5)*354
		var r=Rect2(x-158,281,316,438)
		var over=bind(r,"champion",c)
		if over:r.position.y-=10
		var chosen=queued(c.id)
		var edge=GOLD if over or chosen else Color("9caec35c")
		panel(r.grow(2),INK,edge,18,18,Color("efc8814d") if over else Color("01040ac9"))
		rounded_art(d,r,16)
		fade(Rect2(r.position+Vector2(0,165),Vector2(316,245)),Color("03091300"),Color("060e1b"))
		panel(Rect2(r.position+Vector2(0,392),Vector2(316,46)),Color("060e1b"),Color.TRANSPARENT,15)
		card_frame(d,r,true)
		var base=r.position+Vector2(158,271)
		label_at(d.name.split("·")[0],base,16,GOLD,body,1)
		label_at(d.name.split("·")[-1],base+Vector2(0,40),33,PAPER,display,1)
		for j in 4:
			var p=base+Vector2((j-1.5)*70,101)
			var v=d.stats
			label_at(int([v.attack,v.health,v.move,v.range][j]),p,24,[GOLD,RED,PAPER,PAPER][j],latin,1)
			label_at(["攻击","生命","移动","射程"][j],p+Vector2(0,27),14,DIM,body,1,false)
		if chosen:
			panel(Rect2(r.position+Vector2(16,16),Vector2(83,31)),Color("0a1426de"),Color.TRANSPARENT,15)
			label_at("已选择",r.position+Vector2(57,31),15,GOLD,body,1,false)
	label_at("左键选择     ·     右键查看详情",Vector2(800,791),17,DIM,body,1,false)
	link(Rect2(42,32,105,46),"返回战场" if scheduled_heroes()>0 else "返回主页","backfight" if scheduled_heroes()>0 else "lobby")

func draw_lobby():
	draw_texture_rect(lobby,SCREEN,false)
	fade(Rect2(0,0,795,900),Color("040c1ac9"),Color("060c1600"),true)
	dust()
	var c=Vector2(345,211)
	for i in 2:ring(c,31+i*5,Color("e0b570bb"),1.1)
	for k in 12:
		var ray=Vector2.from_angle(k*PI/6+time*.075)
		draw_line(c+ray*30,c+ray*(42 if k%3==0 else 35),GOLD,1.2,true)
	gem(c,23,GOLD)
	gem(c,14,Color("195893"))
	label_at("时 序 裂 隙",Vector2(345,327),74,Color("fff1d1"),display,1)
	label_at("T  I  M  E      R  I  F  T",Vector2(345,392),18,GOLD,latin,1)
	button(Rect2(155,467,380,68),"快速对战","quick",true,23)
	button(Rect2(155,551,182,56),"人机布阵","ai",false,19)
	button(Rect2(353,551,182,56),"同屏双人","duel",false,19)
	link(Rect2(166,629,168,46),"收藏与组牌","index",PAPER)
	link(Rect2(356,629,168,46),"对战规则","help",PAPER)
	draw_line(Vector2(345,644),Vector2(345,662),Color("ffffff66"),1)
	label_at("V 1.0    /    核心系列",Vector2(44,858),15,Color("ceced3"))
	link(Rect2(1450,824,108,44),"退出","quit",PAPER)

func draw_setup():
	draw_texture_rect(arena,SCREEN,false,Color("596072"))
	draw_rect(SCREEN,Color("040c18b9"))
	label_at("选择出战牌组",Vector2(88,70),36,PAPER,display)
	label_at("同屏双人" if settings.mode=="local" else "人机对战",Vector2(1510,71),19,GOLD,body,2)
	for i in 2:
		var x=90+i*722
		var d=decks[int(settings.left if i==0 else settings.right)]
		var color=AZURE if i==0 else RED
		var r=Rect2(x,136,695,127)
		var over=bind(r,"side:"+str(i))
		var on=i==chosen_side
		panel(r,Color("1c3147") if on else Color("091523ed"),color if on or over else Color("94a9b53b"),15,12)
		label_at(("蓝方" if i==0 else "红方")+("   /   选择中" if on else ""),Vector2(x+31,174),16,color)
		label_at(d.name,Vector2(x+31,217),28,PAPER,display)
		for j in 3:
			var pos=Vector2(x+416+100*j,199)
			draw_circle(pos,44,Color("d9b477"))
			portrait(defs[d.cards[j]],pos,Vector2(42,42))
	label_at("可选牌组",Vector2(91,316),20,GOLD,display)
	label_at("点击顶部阵营切换选择",Vector2(202,317),16,DIM)
	var pages=ceili(decks.size()/float(SETUP_PAGE))
	setup_page=clampi(setup_page,0,pages-1)
	if pages>1:
		if setup_page>0:link(Rect2(1240,293,95,44),"上一页","deckpage:-1")
		label_at("%d / %d"%[setup_page+1,pages],Vector2(1377,315),16,PAPER,body,1)
		if setup_page+1<pages:link(Rect2(1421,293,95,44),"下一页","deckpage:1")
	var cols=5 if decks.size()>8 else 4
	var step=1440.0/cols
	for j in cols*2:
		var i=setup_page*SETUP_PAGE+j
		var p=Vector2(90+(j%cols)*step,357+(j/cols)*159)
		var r=Rect2(p,Vector2(step-20,138))
		if i>=decks.size():
			button(r,"＋  新建牌组","setup_new",false,18)
			break
		var over=bind(r,"choose:"+str(i))
		var on=i==int(settings.left if chosen_side==0 else settings.right)
		var accent=AZURE if chosen_side==0 else RED
		panel(r,Color("243b50") if on or over else Color("0b1626ea"),accent if on else (GOLD if over else Color("a2afbf36")),12,7)
		var offset=133 if cols==4 else 110
		rounded_art(defs[decks[i].cards[0]],Rect2(p+Vector2(9,9),Vector2(offset-25,120)),9)
		label_at(decks[i].name,p+Vector2(offset,30),mini(21,int((r.size.x-offset-10)/decks[i].name.length())),PAPER,display)
		var note=deck_notes[i] if i<preset_count else "自组牌组  ·  %d 张"%decks[i].cards.size()
		para(note,p+Vector2(offset,53),r.size.x-offset-10,15 if cols==5 else 16,DIM)
	button(Rect2(90,747,123,56),"返回","lobby")
	button(Rect2(230,747,212,56),"种子   %d   ↻"%settings.seed,"seed",false,17)
	button(Rect2(459,747,205,56),"收藏与组牌","index")
	button(Rect2(1185,735,321,76),"选择首发英雄","start",true,23)

func draw_modal():
	bindings.clear()
	if modal=="detail" and screen=="fight" and inspected:
		var x=1270 if cell_center(inspected.pos).x<800 else 14
		big_card(detail,Rect2(x,80,316,621))
		button(Rect2(x+108,94,100,34),"关闭详情","close",false,15)
		return
	draw_rect(SCREEN,Color("040914c9"))
	if modal=="detail":
		big_card(detail,Rect2(604,65,392,698))
		button(Rect2(701,795,198,54),"关闭","close")
		return
	plate(Rect2(390,119,820,662),Color("0a1423fb"),GOLD,18)
	button(Rect2(1126,151,52,45),"×","close")
	var title={"help":"战场规则","log":"战斗记录","grave":"我方墓地","dead":"选择复活目标","mulligan":"选择要换掉的手牌","result":"对局结束","pause":"对局菜单"}.get(modal,"")
	label_at(title,Vector2(800,181),32,GOLD,display,1)
	divider(Vector2(800,228),677)
	if modal=="help":
		var lines=["摧毁敌方水晶，或让对方英雄、小兵和建筑卡全部入墓，即可获胜。","出牌   开局三选一。召唤、装备、法术和奇物共用法力，一次确认。友方增益可选本轮召唤虚影，敌方落点固定。","棋子   金冠为英雄，银色圆座为小兵，方形城垛为建筑。左侧盾徽代表嘲讽，右侧光盾代表圣盾。金色为攻击，红色为生命。","移动   拖远自动吸附，实线为路径，虚线为方向。点虚影撤销，拖虚影改落点。点敌方追随，Shift 点占格换位。","攻击   行动栏只列可进攻者，按攻速排序，同速随机。点击或拖向红框目标。主动与反击共用一次机会。R 反击，F 放弃，致命攻击仍可反击。","右键查看棋子和攻击范围。Esc 取消选择或打开菜单，F11 切换全屏。"]
		for i in lines.size():
			var pos=Vector2(456,259+i*77)
			gem(pos+Vector2(0,12),6,GOLD)
			para(lines[i],pos+Vector2(23,0),664,18,PAPER)
	elif modal=="pause":
		button(Rect2(620,267,360,58),"继续对战","close",true)
		button(Rect2(620,345,360,58),"战斗记录","log")
		button(Rect2(620,423,360,58),"对战规则","help")
		button(Rect2(620,501,360,58),"淡化格线" if show_coords else "加深格线与坐标","coord")
		button(Rect2(620,579,360,58),"返回主界面","lobby")
		var labels=["速度 · "+combat.LABEL[combat.speed],"震动 · "+("开" if combat.shake else "关"),"减少动态 · "+("开" if combat.reduced else "关"),"音效 · "+("开" if sound.enabled else "关")]
		for i in 4:
			button(Rect2(462+i*171,661,162,46),labels[i],["speed","shake","reduced","sound"][i],false,16)
		button(Rect2(568,718,221,40),"场景画质 · "+("节能" if low_quality else "高"),"quality",false,16)
		button(Rect2(811,718,221,40),"环境动态 · "+("关" if no_ambient else "开"),"ambient",false,16)

	elif modal=="result":
		var winner=s.result.winner
		var word="平局" if winner==null else ("玩家 %d 获胜"%(winner+1) if settings.mode=="local" else ("胜利" if winner==0 else "战败"))
		label_at(word,Vector2(800,327),61,GOLD,display,1)
		label_at("第 %d 回合   ·   "%s.round+{"draw":"双方同时失败","exhaustion":"可召唤卡耗尽","crystal":"水晶被摧毁"}[s.result.reason],Vector2(800,440),22,PAPER,body,1)
		button(Rect2(555,564,220,65),"导出回放","export")
		button(Rect2(825,564,220,65),"返回主界面","lobby",true)
	elif modal=="log":
		for i in mini(14,messages.size()):label_at(messages[-1-i],Vector2(467,264+i*34),18,PAPER)
	elif modal in ["grave","dead","mulligan"]:
		var list=s.hand.filter(func(c):return not queued(c.id)) if modal=="mulligan" else s.grave.filter(func(c):return modal=="grave" or c.id in allowed[pick.id])
		if not list:label_at("暂无卡牌",Vector2(800,419),22,DIM,body,1)
		for i in mini(list.size(),30):
			var card=list[i]
			var d=definition(card)
			var p=Vector2(441+(i%3)*242,261+(i/3)*48)
			var r=Rect2(p,Vector2(230,41))
			plate(r,INK,BRONZE)
			label_at(d.get("name","衍生灵体"),r.get_center(),16,PAPER,body,1)
			if modal=="dead":bind(r,"dead",card.id)
			elif modal=="mulligan":bind(r,"swap",card.id)
			elif d:bind(r,"info",d)

func snapshot(name):
	await RenderingServer.frame_post_draw
	var image=get_viewport().get_texture().get_image()
	image.save_png(ProjectSettings.globalize_path("res://reports/"+name+".png"))

func smoke(capture):
	await preload("res://tests/smoke.gd").new().run(self,capture)
