extends SceneTree
func _initialize():
	var bridge=preload("res://ui/bridge.gd").new()
	if not bridge.connect_engine():
		printerr(bridge.error)
		quit(1)
		return
	var meta=bridge.request({"meta":true})
	if not meta.has("definitions"):
		printerr(meta)
		quit(1)
		return
	assert(meta.definitions.size()==128 and meta.decks.size()==8)
	var s=bridge.request({"start":{"mode":"ai","left":1,"right":0,"seed":3}})
	assert(s.opening and s.board.size()==2 and s.heroes.size()==3)
	for i in 2:
		s=bridge.request({"actions":[{"id":s.heroes[1].id,"pos":s.heroSpawn[0]}] if i==0 else []})
		if i==0:assert(s.phase=="MOVE_ORDER_COMMIT" and s.heroes.size()==2 and s.board.filter(func(u):return u.type=="hero").size()==2)
		if s.has("error"):
			printerr(s)
			quit(1)
			return
	assert(s.round==2 and s.phase=="CARD_ACTION_COMMIT")
	print("BRIDGE OK 128 / 8   ",s.phase,"   ",s.round)
	bridge.close()
	quit()
