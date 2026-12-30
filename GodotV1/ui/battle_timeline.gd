extends RefCounted
# Public order comes from the engine. The rail never sorts or spends attacks.
var public_order=[]
var playing=[]
var active_id=""
var scroll=0
var hovered=""
var hovered_target=""
var hover_age=0.0
var focus_age=0.0
var forecasting={}
var hand_view=false
var current=""
var ready=false

const RAIL=Rect2(229,734,1080,150)
const COUNT=10

func reset(ui):
	hovered=""
	hovered_target=""
	hover_age=0
	focus_age=0
	ready=false
	hand_view=false
	forecasting.clear()
	if ui.stage!=ui.ATTACK or not ui.s.get("order",[]):return
	current=ui.s.order[0]
	var slots=ui.s.timeline
	scroll=0
	for i in slots.size():
		if slots[i].id==current:scroll=clampi(i-2,0,maxi(0,slots.size()-COUNT))

func frame(i):
	return Rect2(248+i*104,774,98,120)

func step(ui,dt):
	if ui.screen!="fight" or ui.stage!=ui.ATTACK or ui.s.result or ui.combat.busy():return
	if ui.modal!="" or ui.feel.debug_open:return
	focus_age+=dt*ui.combat.SPEED[ui.combat.speed]
	var v=ui.feel.v
	ready=focus_age>=(v.focus_ms+v.intent_ms+v.panel_ms)*.001
	var x=ui.cell_at(ui.mouse)
	var id=ui.occupant(x).get("id","") if x!=null else ""
	if id!=hovered_target:
		hovered_target=id
		hover_age=0
	hover_age+=dt
	if not ui.s.pending and id in ui.s.attackTargets and hover_age>=v.preview_ms*.001 and not forecasting.has(id):
		forecasting[id]=ui.bridge.request({"forecast":id,"revision":ui.s.revision})

func input(ui,e):
	if ui.screen!="fight" or ui.stage!=ui.ATTACK or ui.s.result or ui.modal!="" or ui.combat.busy():return false
	if e is InputEventKey and e.pressed and not e.echo and ui.s.pending and e.keycode in [KEY_R,KEY_F]:
		if ready:ui.answer_counter(e.keycode==KEY_R)
		return true
	if e is InputEventMouseButton and e.pressed and RAIL.has_point(e.position) and not hand_view:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			scroll=clampi(scroll+(1 if e.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1),0,maxi(0,ui.s.timeline.size()-COUNT))
			return true
	return false

func pick_hover(ui):
	hovered=""
	if hand_view or ui.modal!="" or ui.dragging:return
	for i in mini(COUNT,ui.s.timeline.size()-scroll):
		if frame(i).has_point(ui.mouse):
			hovered=ui.s.timeline[i+scroll].id
			break

func status(slot):
	if slot.get("dead"):return "阵亡"
	match slot.get("action",""):
		"counter":return "反击"
		"attack":return "已攻"
		"pass":return "跳过"
	if slot.get("skipped"):return "轮空"
	if not slot.get("legal"):return "无目标"
	return "待命"

func mark(ui,u,p):
	if u.type=="crystal":return
	var info={}
	for slot in ui.s.timeline:
		if slot.id==u.id:info=slot;break
	var sym="×"
	var col=ui.DIM
	if info:
		if info.get("action")=="counter":sym="反";col=ui.AZURE
		elif info.get("left",0)>0:
			sym="剑" if info.legal else "守"
			col=ui.GOLD
		else:sym="已"
	var at=p+Vector2(39 if u.type=="hero" else 30,-30 if u.type=="hero" else -23)
	ui.draw_circle(at,11,ui.INK)
	ui.ring(at,11,col,1.2)
	if sym=="剑" or sym=="已":ui.phase_symbol(ui.ATTACK,at,col,.68)
	else:ui.label_at(sym,at,13,col,ui.body,1,false)

func rail(ui):
	var s=ui.s
	ui.draw_rect(Rect2(0,728,1600,172),Color("091221fa"))
	ui.draw_line(Vector2(0,729),Vector2(1600,729),ui.GOLD,2)
	ui.label_at("行动顺序",Vector2(113,773),22,ui.GOLD,ui.display,1)
	ui.label_at("攻速从高到低",Vector2(113,809),16,ui.DIM,ui.body,1)
	ui.label_at("滚轮翻页" if s.timeline.size()>COUNT else "悬停查看范围",Vector2(113,843),15,ui.DIM,ui.body,1)
	for i in mini(COUNT,s.timeline.size()-scroll):
		var slot=s.timeline[scroll+i]
		var box=frame(i)
		var active=slot.id==current
		var p=box.get_center()
		var col=ui.AZURE if slot.owner==0 else ui.RED
		var trim=ui.GOLD if active else col
		var dead=slot.get("dead",false)
		var alpha=1.0 if active or hovered==slot.id or (not slot.get("action") and not dead and not slot.get("skipped")) else ui.feel.v.spent
		var slide=1-smoothstep(0,maxf(.001,ui.feel.v.slide_ms*.001),focus_age)
		if not ui.combat.reduced:box.position.x+=slide*10
		p=box.get_center()
		ui.panel(box,Color("342917") if active else Color("111f31"),Color(trim,alpha),9,8 if active else 0,Color(ui.GOLD,.35))
		var d=ui.defs.get(slot.get("defId",""),ui.catalog[58])
		var face=p-Vector2(0,26)
		ui.portrait(d,face,Vector2(28,28),Color(1,1,1,alpha))
		ui.ring(face,29,Color(col,alpha),2)
		ui.badge(face+Vector2(29,16),12,int(slot.speed),col)
		ui.label_at(slot.name.split("·")[-1].left(6),p+Vector2(0,14),14,Color(ui.PAPER,alpha),ui.body,1,false)
		var label="当前" if active else status(slot)
		ui.label_at("%s %d/%d"%[label,0 if dead else slot.get("left",0),s.limitAttacks],p+Vector2(0,40),15,Color(trim,alpha),ui.body,1,false)
		if hovered==slot.id:
			var text="%s   攻 %d   血 %d   攻速 %d   %s   可用 %d/%d"%[slot.name,slot.get("power",0),ui.units.get(slot.id,{}).get("health",0),slot.speed,status(slot),0 if dead else slot.get("left",0),s.limitAttacks]
			tooltip(ui,text)
	if not s.pending:
		ui.button(Rect2(1327,755,240,57),"跳过本次攻击","submit",false,18)
		ui.link(Rect2(1321,827,72,45),"手牌","toggle_rail")
	else:ui.label_at("等待防守方决定",Vector2(1440,785),18,ui.GOLD,ui.body,1)
	ui.link(Rect2(1399,827,80,45),"记录","log")
	ui.link(Rect2(1485,827,80,45),"菜单","pause")

func tooltip(ui,text):
	var w=ui.body.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+28
	ui.panel(Rect2(800-w/2,732,w,36),Color("081321fa"),ui.BRONZE,8)
	ui.label_at(text,Vector2(800,750),16,ui.PAPER,ui.body,1,false)

func result_line(row):
	if row.get("unknown"):return "随机结果待定"
	return "攻方 −%d 剩%d    守方 −%d 剩%d"%[row.a.loss,row.a.hp,row.b.loss,row.b.hp]

func panel(ui,a,b,data,pending):
	var v=ui.feel.v
	var elapsed=focus_age-(v.focus_ms+v.intent_ms)*.001
	var dy=0.0 if not pending or ui.combat.reduced else 15*(1-smoothstep(0,maxf(.001,v.panel_ms*.001),elapsed))
	var x=8 if ui.cell_center(b.pos).x>=800 else 1310
	var p=Vector2(x,212+dy)
	var h=400 if pending else 324
	ui.bevel_plate(Rect2(p,Vector2(282,h)),Color("081321fa"),ui.GOLD,13)
	ui.label_at("是否反击？" if pending else "战斗预览",p+Vector2(141,28),21,ui.GOLD,ui.display,1)
	for j in 2:
		var u=[a,b][j]
		var at=p+Vector2(69+j*143,84)
		if u.type=="crystal":ui.gem(at,24,ui.RED if u.owner else ui.AZURE)
		else:ui.portrait(ui.definition(u),at,Vector2(29,29))
		ui.ring(at,30,ui.RED if u.owner else ui.AZURE,2)
		ui.label_at(u.name.split("·")[-1].left(8),at+Vector2(0,48),15,ui.PAPER,ui.body,1)
		ui.label_at("%d 攻 / %d 血"%[maxi(0,u.attack+u.get("buff",0)),u.health],at+Vector2(0,70),15,ui.DIM,ui.body,1)
	ui.label_at("→",p+Vector2(141,83),24,ui.GOLD,ui.body,1)
	for i in 2:
		var r=data.fight if i else data["pass"]
		var base=p+Vector2(141,189+i*63)
		if not r:
			ui.label_at(data.reason,base,16,ui.DIM,ui.body,1)
			continue
		var title="反击" if i else "不反击"
		ui.label_at(title+"  "+" · ".join(r.notes).left(15),base,15,ui.GOLD if i else ui.AZURE,ui.body,1)
		ui.label_at(result_line(r),base+Vector2(0,23),15,ui.PAPER,ui.body,1)
	ui.label_at("反击消耗本回合 1 次攻击机会" if pending else "预计直接结算 · 亡语另计",p+Vector2(141,303),15,ui.DIM,ui.body,1)
	if pending:
		if ready:
			ui.button(Rect2(p+Vector2(12,335),Vector2(122,46)),"F  放弃反击","decline",false,16)
			ui.button(Rect2(p+Vector2(146,335),Vector2(124,46)),"R  立即反击","counter",true,16)
		else:ui.label_at("准备选择…",p+Vector2(141,354),16,ui.DIM,ui.body,1)

func paint(ui):
	var a=ui.units[current]
	var p=ui.cell_center(a.pos)
	var d=ui.s.pending
	var v=ui.feel.v
	ui.oval_stroke(p,Vector2(72,39)*(1+.03*sin(ui.time*5)),ui.GOLD,2.4)
	if d:
		var b=ui.units[d.target]
		if focus_age>=v.focus_ms*.001:
			ui.aim_arrow(p,ui.cell_center(b.pos),ui.RED)
			ui.oval_stroke(ui.cell_center(b.pos),Vector2(68,37),ui.RED,3)
		if focus_age>=(v.focus_ms+v.intent_ms)*.001:panel(ui,a,b,d.preview,true)
		elif not hovered:tooltip(ui,a.name+"  准备攻击  "+b.name)
	elif forecasting.has(hovered_target) and not hovered:
		var data=forecasting[hovered_target]
		if not data.has("error"):panel(ui,a,ui.units[hovered_target],data,false)
	elif not hovered and hovered_target:
		for slot in ui.s.timeline:
			if slot.id!=hovered_target:continue
			var why={"attack":"本回合已经主动攻击","counter":"已通过反击消耗机会","pass":"已跳过主动攻击"}.get(slot.get("action",""),"可攻击" if slot.legal else "当前没有合法攻击目标")
			tooltip(ui,"%s   ·   %s   ·   剩余攻击 %d/%d"%[slot.name,why,slot.left,ui.s.limitAttacks])
	elif not hovered:tooltip(ui,a.name+"   ·   选择红色目标，或拖动发起攻击")

# Replay the order from public frames, independently of the next decision.
func prepare_playback(ui,events):
	playing=[]
	active_id=""
	for e in events:
		if e.type=="order":public_order=e.ids.duplicate()
	if not ui.combat.timeline.any(func(f):return f.kind=="attack"):return
	for id in public_order:
		var u=ui.combat.board.get(id)
		for f in ui.combat.timeline:
			if f.id==id and f.event.get("before"):
				u=f.event.before
				break
		if u:playing.append({"id":id,"unit":u})

func playback(ui):
	var q=ui.combat
	var spent={}
	var exits={}
	for i in q.index:
		var f=q.timeline[i]
		if f.kind in ["attack","counter"]:
			spent[f.id]=f.kind
			active_id=f.id
		if f.kind=="death":exits[f.id]=clampf((q.clock-f.start)/f.length,0,1)
	if q.index<q.timeline.size():
		var f=q.timeline[q.index]
		if f.kind=="attack" and f.start-q.clock<=f.event.get("lead",0):active_id=f.id
	if not active_id:return
	var idx=playing.find_custom(func(slot):return slot.id==active_id)
	var start=clampi(idx-4,0,maxi(0,playing.size()-12))
	for i in mini(12,playing.size()-start):
		var slot=playing[start+i]
		var u=slot.unit
		var id=slot.id
		var fade=exits.get(id,0.0)
		var p=Vector2(800+(i-(mini(12,playing.size())-1)*.5)*76,743)
		var alpha=(1-fade)*(ui.feel.v.spent if spent.has(id) and active_id!=id else 1.0)
		if not ui.combat.reduced:p.y+=fade*15
		var col=ui.GOLD if id==active_id else (ui.RED if u.owner else ui.AZURE)
		ui.portrait(ui.definition(u),p,Vector2(25,25),Color(1,1,1,alpha))
		ui.ring(p,26,Color(col,alpha),3 if id==active_id else 1.3)
		if id in spent:ui.label_at("反" if spent[id]=="counter" else "攻",p+Vector2(21,14),16,Color(col,alpha),ui.body,1)
