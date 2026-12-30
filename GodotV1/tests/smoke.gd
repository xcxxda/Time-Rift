extends RefCounted

# Test the same pointer dispatch and draw-time hit areas used by the game.
var ui
var capture=false

func frame(name=""):
	await ui.get_tree().process_frame
	await ui.get_tree().process_frame
	if capture and name!="":await ui.snapshot(name)

func move_to(point):
	var event=InputEventMouseMotion.new()
	event.position=point
	ui.handle_input(event)

func press(point,down=true,button=MOUSE_BUTTON_LEFT):
	var event=InputEventMouseButton.new()
	event.position=point
	event.button_index=button
	event.pressed=down
	ui.handle_input(event)

func click(point,button=MOUSE_BUTTON_LEFT):
	move_to(point)
	press(point,true,button)
	press(point,false,button)

func location(action):
	for b in ui.bindings:
		if b[1]==action:return b[0].get_center()
	assert(false,"Missing UI action "+action)
	return Vector2.ZERO

func drag(start,finish):
	press(start)
	move_to(finish)
	press(finish,false)

func check_field():
	var p=int(ui.s.player)
	assert(ui.cell_center(ui.units["x"+str(p)].pos).y>ui.center.y)
	assert(ui.cell_center(ui.units["x"+str(1-p)].pos).y<ui.center.y)
	assert(ui.cell_at(Vector2(18,305))==null)
	for x in ui.s.cells:
		var center=ui.cell_center(x)
		assert(ui.same(ui.cell_at(center),x))
		for edge in ui.ground_hex(x):
			assert(ui.same(ui.cell_at(center.lerp(edge,.985)),x))
		assert(center.x>=250 and center.x<=1350 and center.y>74 and center.y+36<ui.hand_rect(0).position.y)
	assert(ui.line_end([0,0],[0,1]).is_equal_approx(ui.cell_center([0,2])))
	assert(not ui.tactical and not ui.show_coords)
	var alt=InputEventKey.new()
	alt.keycode=KEY_ALT
	alt.pressed=true
	ui.handle_input(alt)
	assert(ui.tactical)
	alt.pressed=false
	ui.handle_input(alt)
	assert(not ui.tactical)
	print("FIELD OK P",p," / ",ui.s.cells.size()," CELLS")

func test_collection():
	assert(ui.TRIM.values().size()==6)
	assert(ui.tags_of(ui.defs["minion_stoneback_giant"])==["嘲讽","圣盾"])
	for d in ui.catalog:assert(ui.TRIM.has(d.type))
	print("SIX CARD FRAMES AND STACKED TRAITS OK")
	ui.activate("index")
	move_to(Vector2(580,82))
	await frame("album")
	assert(ui.album_list().size()==128 and ui.search.visible)
	var first=ui.album_list()[0]
	click(location("lib_star"))
	await frame()
	assert(first.id in ui.starred)
	click(location("lib_favorites"))
	await frame()
	assert(ui.album_list().size()==1)
	click(location("lib_card"),MOUSE_BUTTON_RIGHT)
	assert(ui.modal=="detail" and ui.detail.id==first.id)
	click(Vector2.ZERO,MOUSE_BUTTON_RIGHT)
	await frame()
	click(location("lib_clear"))
	await frame()
	click(location("lib_type:minion"))
	await frame()
	assert(ui.album_list().size()==72)
	click(location("lib_cost:1"))
	await frame()
	assert(ui.album_list().all(func(d):return d.cost==1))
	ui.search.text=ui.album_list()[0].name
	assert(ui.album_list().size()==1)
	await frame()
	click(location("lib_clear"))
	await frame()
	click(location("lib_page:1"))
	assert(ui.page==1)
	await frame()
	click(location("lib_new"))
	await frame()
	assert(ui.editing and ui.title_input.visible and ui.draft.is_empty())
	ui.title_input.text="峡谷守望"
	click(location("lib_save"))
	assert(ui.editing and ui.saved.is_empty())
	var top=location("lib_card")
	drag(top,Vector2(1400,424))
	assert(ui.draft.size()==1)
	await frame()
	click(location("lib_card"))
	assert(ui.draft.size()==1)
	var cards=ui.bindings.filter(func(b):return b[1]=="lib_card")
	click(cards[1][0].get_center())
	click(cards[2][0].get_center())
	assert(ui.hero_list().size()==3 and ui.filter_type=="minion")
	await frame()
	click(location("lib_card"))
	await frame()
	assert(ui.draft.size()==4)
	click(Vector2(1300,364))
	await frame()
	assert(ui.draft.size()==3)
	click(location("lib_undo"))
	assert(ui.draft.size()==4)
	await frame()
	click(location("lib_save"))
	assert(ui.saved.size()==1 and not ui.editing)
	ui.starred=[]
	ui.saved=[]
	ui.load_shelf()
	assert(ui.saved[0].name=="峡谷守望" and first.id in ui.starred)
	await frame()
	click(location("lib_build:8"))
	await frame()
	ui.title_input.text="晨风守望"
	click(location("lib_save"))
	assert(ui.saved.size()==1 and ui.saved[0].name=="晨风守望")
	await frame()
	click(location("lib_play:8"))
	assert(ui.screen=="setup" and ui.settings.left==8)
	await frame("custom")
	click(location("start"))
	assert(ui.screen=="opening" and ui.s.names[0]=="晨风守望")
	assert(ui.s.heroes.size()==3 and ui.hand.size()==1)
	ui.activate("lobby")
	ui.activate("index")
	await frame()
	click(location("lib_build:8"))
	await frame()
	click(location("lib_delete"))
	await frame()
	click(location("lib_ok"))
	assert(ui.saved.is_empty() and ui.decks.size()==8)
	await frame()
	click(location("lib_build:1"))
	await frame()
	assert(ui.draft==ui.decks[1].cards)
	var before=ui.decks[1].cards.duplicate()
	click(location("lib_type:minion"))
	move_to(Vector2(1100,60))
	await frame("builder")
	click(Vector2(1300,364))
	await frame()
	click(location("lib_back"))
	await frame()
	assert(ui.confirm=="discard")
	click(location("lib_ok"))
	assert(not ui.editing and ui.decks[1].cards==before)
	await frame()
	# Copy three decks and check the last selected deck survives a shift in index.
	for i in 3:
		click(location("lib_build:"+str(i)))
		await frame()
		ui.title_input.text="自建测试牌组编号第"+str(i)
		click(location("lib_save"))
		await frame()
	assert(ui.saved.size()==3)
	click(location("lib_shelf:1"))
	await frame()
	assert(ui.shelf_page==1)
	click(location("lib_shelf:-1"))
	await frame()
	click(location("lib_play:10"))
	await frame()
	assert(ui.setup_page==1 and ui.settings.left==10)
	click(location("deckpage:-1"))
	await frame()
	assert(ui.setup_page==0)
	click(location("index"))
	await frame()
	click(location("lib_build:8"))
	await frame()
	click(location("lib_delete"))
	await frame()
	click(location("lib_ok"))
	assert(ui.saved.size()==2 and ui.settings.left==9 and ui.decks[9].name.ends_with("2"))
	ui.activate("lib_back")
	assert(ui.screen=="setup")
	ui.activate("lobby")
	ui.activate("index")
	while ui.saved.size()>0:
		await frame()
		click(location("lib_build:8"))
		await frame()
		click(location("lib_delete"))
		await frame()
		click(location("lib_ok"))
	assert(ui.settings.left==0 and ui.decks.size()==8)
	ui.activate("lib_back")
	assert(ui.screen=="lobby")
	print("COLLECTION, SAVE, RELOAD, BUILD, PLAY, DELETE OK")

func test_pieces():
	# Use an ordinary local game so the silhouettes and defensive layers
	# are exercised by the real deployment, turn and inspection paths.
	var ids=ui.decks[1].cards.slice(0,3)+["minion_stoneback_giant","minion_ashfield_runner","building_border_arrow_tower","minion_shieldwall_recruit","spell_vanguard_blessing","relic_spacetime_compass","building_gate_bastion","spell_stride_command"]
	ui.decks.append({"name":"峡谷守望","cards":ids})
	ui.decks.append({"name":"霜火要塞","cards":ids})
	ui.settings.left=8
	ui.settings.right=9
	ui.settings.mode="local"
	ui.settings.seed=1103
	ui.begin()
	var lineup=[["minion_ashfield_runner","minion_shieldwall_recruit","building_border_arrow_tower","minion_stoneback_giant"],["","building_gate_bastion","building_border_arrow_tower","minion_stoneback_giant"]]
	for i in 4:
		for side in 2:
			assert(ui.s.player==side and ui.stage==ui.PLAY and ui.s.round==i+1)
			if i==0:ui.choose_champion(ui.s.heroes[side])
			var name_id=lineup[side][i]
			if name_id!="":
				var side_sign=1 if side==0 else -1
				var coord=[[-3,-1],[-2,-2],[-3,1],[-2,-3]][i]
				var target=[side_sign*coord[0],side_sign*coord[1]]
				var choice=ui.hand.filter(func(c):return c.defId==name_id)
				assert(choice.size()==1)
				ui.select_card(choice[0])
				ui.click_cell(ui.cell_at(ui.cell_center(target)))
				assert(ui.actions.back().id==choice[0].id)
			ui.submit()
			ui.advance_combat(1000)
			if ui.screen=="pass":ui.activate("ready");ui.advance_combat(1000)
		if i<3:
			for side in 2:
				assert(ui.stage==ui.MOVE)
				ui.submit()
				ui.advance_combat(1000)
				if ui.screen=="pass":ui.activate("ready");ui.advance_combat(1000)
	var giant=ui.occupant([-2,-3])
	assert(giant.divine and "嘲讽" in giant.keywords)
	assert(ui.occupant([-3,1]).type=="building" and ui.occupant([-2,-1]).type=="hero")
	assert(ui.live_card(giant).keywords.count("圣盾")==1)
	var spent=giant.duplicate(true)
	spent.divine=false
	assert("圣盾" not in ui.live_card(spent).keywords and "嘲讽" in ui.live_card(spent).keywords)
	ui.finish_cues()
	ui.advance_combat(1000)
	move_to(Vector2(1440,410))
	await frame("pieces")
	click(ui.cell_center(giant.pos),MOUSE_BUTTON_RIGHT)
	await frame("traits")
	assert(ui.inspected.id==giant.id)
	click(Vector2.ZERO,MOUSE_BUTTON_RIGHT)
	print("HERO, MINION, BUILDING, ADJACENT CELLS AND SHIELD LAYERS OK")

func run(app,with_capture):
	ui=app
	capture=with_capture
	await frame("lobby")
	click(location("ai"))
	await frame("setup")
	ui.activate("lobby")
	await test_collection()
	if capture:
		ui.screen="proof"
		await frame("all-cards")
	ui.settings.seed=1103
	ui.settings.mode="ai"
	ui.settings.left=1
	ui.settings.right=0
	ui.begin()
	assert(ui.s.opening and ui.screen=="opening")
	check_field()
	assert(ui.s.board.size()==2 and ui.s.heroes.size()==3 and ui.hand.size()==5)
	move_to(Vector2(800,460))
	await frame("opening")
	click(Vector2(800,460),MOUSE_BUTTON_RIGHT)
	assert(ui.modal=="detail" and ui.actions.is_empty())
	click(Vector2(800,460),MOUSE_BUTTON_RIGHT)
	await frame()
	click(Vector2(800,460))
	assert(ui.actions.size()==1 and ui.actions[0].id==ui.s.heroes[1].id)
	assert(ui.drawn.size()==5 and ui.s.stacks[0]==18 and ui.s.stacks[1]==18 and ui.new_round)
	ui.phase_started=ui.time-.37
	ui.deal_started=ui.time-.37
	await frame("draw")
	assert(ui.deal_progress(ui.hand[0].id)>0)
	print("DECK COUNT AND OPENING DRAW OK")
	click(location("reselect"))
	await frame()
	click(location("champion"))
	assert(ui.actions.size()==1 and ui.actions[0].id==ui.s.heroes[0].id)
	print("OPENING PICK AND RESELECT OK")

	await frame()
	var first=ui.cell_center(ui.actions[0].pos)
	var moved=ui.cell_center(ui.s.heroSpawn[1])
	drag(first,moved)
	assert(ui.actions.size()==1 and ui.same(ui.actions[0].pos,ui.s.heroSpawn[1]))
	drag(moved,ui.center)
	assert(ui.actions.size()==1 and ui.same(ui.actions[0].pos,ui.s.heroSpawn[1]))
	var card=ui.hand_rect(0).end-Vector2(65,2)
	move_to(card)
	await frame()
	assert(ui.hit(card)[1]=="hand:0")
	card=location("hand:0")
	click(card,MOUSE_BUTTON_RIGHT)
	assert(ui.modal=="detail")
	click(card,MOUSE_BUTTON_RIGHT)
	await frame()
	drag(card,ui.center)
	assert(not ui.dragging and ui.actions.size()==1 and not ui.pick)
	var drop=ui.cell_center(ui.s.heroSpawn[0])
	press(card)
	move_to(drop)
	assert(ui.dragging and ui.pick.id==ui.hand[0].id)
	await frame("preview")
	assert(ui.same(ui.cursor_cell,ui.s.heroSpawn[0]) and ui.s.board.size()==2)
	press(drop,false)
	assert(ui.actions.size()==2 and not ui.dragging and ui.remaining()==0)
	assert(ui.planned_at(ui.s.heroSpawn[0]).id==ui.hand[0].id)
	click(drop,MOUSE_BUTTON_RIGHT)
	assert(ui.modal=="detail" and ui.actions.size()==2)
	click(drop,MOUSE_BUTTON_RIGHT)
	ui.activate("undo")
	assert(ui.actions.size()==1 and ui.remaining()==1)
	await frame()
	click(location("hand:0"))
	assert(ui.pick.id==ui.hand[0].id)
	click(drop)
	assert(ui.actions.size()==2 and not ui.pick)
	move_to(Vector2(690,620))
	await frame("placement")
	# The same planning window includes a spell and a relic on a draft hero.
	click(location("hand:0"))
	assert(ui.actions.size()==1 and ui.remaining()==1)
	await frame()
	click(location("hand:3"))
	assert(ui.pick and ui.definition(ui.selected).type=="spell")
	click(moved)
	assert(ui.actions.size()==2 and ui.actions.back().target==ui.s.heroes[0].id and ui.remaining()==0)
	click(location("hand:1"))
	assert(ui.pick and ui.definition(ui.selected).type=="relic")
	click(moved)
	assert(ui.pick.has("target"))
	click(drop)
	assert(ui.actions.size()==3)
	ui.activate("undo")
	assert(ui.actions.size()==2)
	await frame("combined")
	ui.activate("undo")
	assert(ui.actions.size()==1 and ui.remaining()==1)
	await frame()
	click(location("hand:0"))
	click(drop)
	assert(ui.actions.size()==2)
	await frame()
	click(location("submit"))
	ui.advance_combat(1000)
	assert(ui.stage==ui.MOVE and ui.s.heroes.size()==2)
	assert(not ui.new_round and ui.drawn.is_empty())
	assert(ui.s.board.filter(func(u):return u.type=="hero").size()==2)
	print("SHARED CARD PLAN, SPELL AND RELIC TARGETING, DRAG AND UNDO OK")
	ui.phase_started=ui.time-.28
	await frame("move-phase")
	ui.finish_cues()
	await frame("battle")
	ui.submit()
	ui.advance_combat(1000)

	assert(ui.s.round==2)
	assert(ui.new_round and ui.drawn.size()==1 and ui.s.stacks[0]==17)
	ui.phase_started=ui.time-.39
	ui.deal_started=ui.time-.39
	await frame("round")
	click(location("reserve"))
	assert(ui.selected.id==ui.s.heroes[0].id)
	for x in ui.s.heroSpawn:
		if ui.legal(x,ui.occupant(x)):click(ui.cell_center(x));break
	assert(ui.scheduled_heroes()==1)
	ui.submit()
	ui.advance_combat(1000)
	assert(ui.stage==ui.MOVE)
	for uid in ui.s.moves:
		var u=ui.units[uid]
		for x in ui.s.cells:
			if ui.s.moves[uid].has(ui.key(x)) and ui.occupant(x).is_empty():
				var landing=ui.cell_center(x)
				press(ui.cell_center(u.pos))
				move_to(landing)
				await frame("range")
				assert(ui.range_actor.id==uid and ui.same(ui.range_origin,x) and ui.range_landing)
				assert(ui.range_data.cells.size()>0)
				press(landing,false)
				break
		if ui.actions:break
	assert(ui.actions.size()==1)
	ui.advance_combat(1000)
	ui.finish_cues()
	await frame("movement")
	var alt=InputEventKey.new()
	alt.keycode=KEY_ALT
	alt.pressed=true
	ui.handle_input(alt)
	await frame("grid")
	alt.pressed=false
	ui.handle_input(alt)
	ui.submit()
	ui.advance_combat(1000)
	print("RELIC, RESERVE AND MOVEMENT OK")

	ui.settings.right=3
	ui.begin()
	ui.choose_champion(ui.s.heroes[0])
	var attacked=false
	for i in 120:
		if ui.s.result:break
		if ui.s.get("pending"):
			ui.answer_counter(true)
			ui.advance_combat(1000)
			continue
		if ui.stage==ui.ATTACK and not attacked:
			assert(ui.s.attackTargets.size()>0)
			ui.advance_combat(1000)
			var actor=ui.s.order[0]
			var enemy=ui.units[ui.s.attackTargets[0]]
			var p=ui.cell_center(enemy.pos)
			move_to(p)
			ui.phase_started=ui.time-.38
			await frame("attack-phase")
			ui.finish_cues()
			await frame("attack")
			assert(ui.modal=="")
			click(ui.cell_center(ui.units[actor].pos))
			assert(ui.modal=="" and ui.s.order[0]==actor)
			click(p,MOUSE_BUTTON_RIGHT)
			assert(ui.modal=="detail" and ui.detail.name==enemy.name)
			assert(ui.s.order[0]==actor)
			await frame("inspect")
			assert(ui.range_actor.id==enemy.id and ui.same(ui.range_origin,enemy.pos))
			click(p,MOUSE_BUTTON_RIGHT)
			assert(ui.modal=="")
			await frame()
			drag(ui.cell_center(ui.units[actor].pos),Vector2(24,350))
			assert(not ui.dragging and ui.s.order[0]==actor and ui.modal=="")
			click(p)
			ui.advance_combat(1000)
			assert(ui.modal!="detail" and ui.last_events.any(func(e):return e.type=="attack" and e.id==actor and e.target==enemy.id))
			attacked=true
			continue
		ui.submit()
		ui.advance_combat(1000)
	assert(ui.s.result and attacked)
	ui.activate("export")
	assert(FileAccess.file_exists("res://reports/client-replay.json"))
	ui.hint_until=0
	await frame("result")
	print("PROJECTED AND INSPECTED REACH, RIGHT CLICK DETAILS AND LEFT CLICK ATTACK OK")
	ui.begin()
	ui.choose_champion(ui.s.heroes[0])
	var dragged_attack=false
	for i in 25:
		if ui.s.get("pending"):
			ui.answer_counter(true)
			ui.advance_combat(1000)
			continue
		if ui.stage==ui.ATTACK:
			var actor=ui.s.order[0]
			var enemy=ui.units[ui.s.attackTargets[0]]
			await frame()
			drag(ui.cell_center(ui.units[actor].pos),ui.cell_center(enemy.pos))
			ui.advance_combat(1000)
			assert(not ui.dragging and ui.last_events.any(func(e):return e.type=="attack" and e.id==actor and e.target==enemy.id))
			dragged_attack=true
			break
		ui.submit()
		ui.advance_combat(1000)
	assert(dragged_attack)
	print("DRAG ATTACK AND INVALID TARGET CANCEL OK")
	ui.settings.mode="local"
	ui.begin()
	ui.choose_champion(ui.s.heroes[2])
	ui.submit()
	ui.advance_combat(1000)
	assert(ui.screen=="pass" and ui.actions.is_empty())
	ui.activate("ready")
	assert(ui.s.player==1 and ui.screen=="opening" and ui.s.board.size()==2)
	check_field()
	ui.choose_champion(ui.s.heroes[1])
	ui.submit()
	ui.advance_combat(1000)
	ui.activate("ready")
	assert(ui.s.board.size()==4 and ui.s.heroes.size()==2)
	print("HOTSEAT OK")
	await test_pieces()
	if "--sweep" in OS.get_cmdline_user_args():
		for tick in 240:
			ui.time=tick*.1
			await ui.get_tree().process_frame
		print("CRYSTAL SWEEP OK")
	print("GODOT UI SMOKE OK")
	ui.get_tree().quit()

