extends "res://ui/pieces.gd"

var bridge=preload("res://ui/bridge.gd").new()
var summons={}
var allowed={}
var reach_cache={}
var inspected={}
const SCREEN = Rect2(0,0,1600,900)
var actions := []
var pick := {}
var units := {}
var hand := []
var selected := {}
var combat=preload("res://ui/combat_queue.gd").new()
var fx_renderer=preload("res://ui/combat_fx.gd").new()
var sound=preload("res://ui/battle_audio.gd").new()
var last_events := []
var names := {}
var messages := []
var show_coords := false
var event_id := 0
var radius := 51.0
var center := Vector2(800,392)
var hovered := {}
var hint := ""
var hint_until := 0.0

var dragging=false
var press={}
var hand_lift={}
var returns={}
var landings={}
const HOVER_TIME=.12
const RETURN_TIME=.19
const LAND_TIME=.25
var cursor_cell=null

# Rotate the axial map to put the active player at the near edge. The
# perspective transform is invertible, so the invisible cells remain pickable.
var lane_width=144.0
var row_step=69.0
var tilt=.058
var tactical=false

var hex_cache={}
var edge_cache={}
var buffered={}
var smart=preload("res://ui/smart_move.gd").new()
var rail=preload("res://ui/battle_timeline.gd").new()

func configure_field():
	hex_cache.clear()
	edge_cache.clear()
	var across=1.0
	var depth=1.0
	for x in s.cells:
		across=maxf(across,abs(x[1]))
		depth=maxf(depth,abs(x[0]+.5*x[1]))
	lane_width=435.0/across
	row_step=290.0/depth
	radius=minf(47.0,row_step*.64)

func perspective(y):
	return 1.0+tilt*(y-center.y)/290.0

func cell_center(x):
	var side=1.0 if s.player==0 else -1.0
	var y=center.y-side*(x[0]+.5*x[1])*row_step
	return Vector2(center.x+side*x[1]*lane_width*perspective(y),y)

func cell_at(pos):
	if not s.has("cells"):return null
	var sign_side=1.0 if s.player==0 else -1.0
	var col=(pos.x-center.x)*sign_side/(lane_width*maxf(.3,perspective(pos.y)))
	var row=(center.y-pos.y)*sign_side/row_step
	for x in s.cells:
		var dx=abs(col-x[1])*1.5
		var dy=abs(row-x[0]-.5*x[1])
		if dy<=.50001 and dx+dy<=1.00001:return x
	return null

func ground_hex(x):
	var address=Vector2i(int(x[0]),int(x[1]))
	if hex_cache.has(address):return hex_cache[address]
	var p=cell_center(x)
	var pts=PackedVector2Array()
	for i in 6:
		var n=Vector2.from_angle(i*PI/3)
		var y=p.y+n.y*row_step/sqrt(3.0)
		var local_x=(p.x-center.x)/perspective(p.y)+lane_width*n.x/1.5
		pts.append(Vector2(center.x+local_x*perspective(y),y))
	pts.append(pts[0])
	hex_cache[address]=pts
	return pts

func is_hero(id):
	for h in s.heroes:
		if h.id==id:return true
	return false

func scheduled_heroes():
	return actions.filter(func(a):return is_hero(a.id)).size()

func planned_at(x):
	if stage!=PLAY:return {}
	for a in actions:
		if same(a.get("pos"),x) and not replacing(a.id):
			for c in s.heroes+s.hand:
				if c.id==a.id and definition(c).type in ["hero","minion","building"]:return c
	return {}

func projected_at(x):
	var actual=occupant(x)
	if actual or stage!=PLAY:return actual
	for u in summons.values():
		if same(u.pos,x) and queued(u.id):return u
	return {}

func apply_projection(data):
	reach_cache.clear()
	allowed=data.get("legal",s.legal)
	summons={}
	for u in data.get("summons",[]):summons[u.id]=u

func live_card(c):
	var d=definition(c).duplicate(true)
	if not c.has("pos"):return d
	d.name=c.name
	d.keywords=c.keywords.duplicate()
	if not c.divine:d.keywords.erase("圣盾")
	elif "圣盾" not in d.keywords:d.keywords.append("圣盾")
	if not c.marks.is_empty() and "已标记" not in d.keywords:d.keywords.append("已标记")
	d.stats=c.duplicate()
	d.stats.attack=max(0,c.attack+c.buff+c.get("nextAttack",0))
	d.stats.move=max(0,c.move+c.get("moveBonus",0)-c.get("slow",0))
	if c.evolved:d.effect_text=d.evolution.effect_text
	if c.type=="hero":
		var notes=[]
		if not c.evolved:
			var cond=d.evolution.condition
			for rule in [["damage_received_total_gte","taken","承伤"],["healing_done_total_gte","healed","治疗"],["consecutive_rounds","fortified","坚守"],["kill_count_gte","kills","击杀"],["max_range_hits_gte","hits","远射"],["soul_marks_gte","souls","灵魂"],["follow_move_count_gte","follow","追随"]]:
				if cond.has(rule[0]):notes.append("%s %d/%d"%[rule[2],c.progress[rule[1]],cond[rule[0]]])
		else:notes.append("已进阶")
		for item in s.gear.get(c.id,[]):notes.append(defs[item].name)
		d.footer=" · ".join(notes)
	return d

func notify(text):
	hint=text
	hint_until=time+1.9

func same(a,b):
	return a!=null and b!=null and int(a[0])==int(b[0]) and int(a[1])==int(b[1])

func distance(a,b):
	var x=int(a[0]-b[0])
	var y=int(a[1]-b[1])
	return maxi(abs(x),maxi(abs(y),abs(x+y)))

func key(x):
	return "%d,%d"%[x[0],x[1]]



func occupant(x):
	for u in s.board:
		if same(u.pos,x):return u
	return {}

func definition(c):
	if c.get("token",false) and c.has("pos"):
		return {"tile":catalog[58].tile,"name":c.name,"type":"minion","cost":0,"rarity":"token","stats":c,"effect_text":"由卡牌效果召唤，占用一个小兵格位。"}
	return defs.get(c.get("defId",""),{})

func price(c):
	if definition(c).get("type")=="relic":return int(s.relicCost)
	return int(definition(c).get("cost",0))

func remaining():
	var left=int(s.mana)
	for a in actions:
		for c in hand:
			if a.id==c.id and a.get("kind")!="mulligan":left-=price(c)
	return left

func queued(id):
	for a in actions:
		if a.id==id:return true
	return false

func card_drag():
	return dragging and press.get("origin") in ["hand","planned"]

func replacing(id):
	return card_drag() and press.card.id==id

func card_block(c):
	var d=definition(c)
	if stage!=PLAY:return "当前阶段不能出牌"
	var credit=0
	for a in actions:
		if a.id==c.id and a.get("kind")!="mulligan" and c in hand:credit=price(c)
	if price(c)>remaining()+credit:return "法力不足 · 需要 %d，剩余 %d"%[price(c),remaining()+credit]
	if d.type=="hero" and not queued(c.id) and scheduled_heroes()>=s.heroLimit:return "本轮英雄部署已满"
	if d.type=="equipment" or d.mode.begins_with("friendly_unit") or d.mode in ["repair","dead_hero"]:
		if allowed.get(c.id,[]).is_empty():return "没有满足条件的目标"
	return ""

func usable(c):
	return card_block(c)==""

func deployment(d):
	return d.type in ["hero","minion","building"] or d.mode=="friendly_deployment_hex"

func drop_error(x):
	if card_drag() and press.block!="":return press.block
	var d=definition(selected)
	if d.mode=="none":return "点击手牌即可使用"
	if d.mode=="dead_hero":return "请点击手牌选择阵亡英雄"
	if x==null:return "超出棋盘范围"
	if legal(x,occupant(x)):return ""
	if deployment(d):
		if occupant(x) or planned_at(x):return "位置已占用"
		return "超出召唤区域"
	if pick.has("target"):return "位置已占用" if projected_at(x) else "超出传送距离"
	if pick.has("pos"):return "请选择相邻格，方向不能越界"
	if d.type=="equipment":return "装备条件或槽位不符"
	if d.mode=="repair":return "请选择己方建筑或水晶"
	if d.mode=="friendly_unit_adjacent_to_building":return "请选择建筑旁的己方单位"
	if d.mode.begins_with("friendly_unit"):return "请选择符合条件的己方单位"
	return "超出施法范围"

# Only snap across the outer rim. An occupied or illegal hex owns its entire area.
func drop_cell(pos):
	var hit_cell=cell_at(pos)
	if hit_cell!=null or not card_drag() or press.block!="":return hit_cell
	var d=definition(selected)
	if not deployment(d):return null
	var best=10.0
	for x in (s.heroSpawn if d.type=="hero" else s.spawn):
		if not legal(x,occupant(x)):continue
		var pts=ground_hex(x)
		for i in 6:
			var dist=pos.distance_to(Geometry2D.get_closest_point_to_segment(pos,pts[i],pts[i+1]))
			if dist<best:
				best=dist
				hit_cell=x
	return hit_cell

func legal(x,u):
	if s.result or (card_drag() and press.block!=""):return false
	if stage==ATTACK:return not s.get("pending") and not u.is_empty() and u.id in s.attackTargets
	if stage==MOVE:
		if pick.is_empty():return s.moves.has(u.get("id",""))
		return (not u.is_empty() and u.owner!=s.player) or (s.moves[pick.id].has(key(x)) and not same(x,units[pick.id].pos))
	if pick.is_empty():return false
	var d=definition(selected)
	if d.type in ["spell","relic"]:u=projected_at(x)
	var mode=d.get("mode","")
	if deployment(d):
		if not u.is_empty():return false
		if planned_at(x):return false
		return x in (s.heroSpawn if d.type=="hero" else s.spawn)
	if mode=="friendly_unit_and_fixed_hex" and pick.has("target"):
		var caster=units.get(pick.target,summons.get(pick.target,{}))
		return caster and u.is_empty() and distance(x,caster.pos)<=int(d.effects[0].max_distance_from_current_position)
	if mode in ["three_fixed_hex_line","two_adjacent_fixed_hexes"] and pick.has("pos"):
		if distance(x,pick.pos)!=1:return false
		if mode=="three_fixed_hex_line":
			return [2*x[0]-pick.pos[0],2*x[1]-pick.pos[1]] in s.cells
		return true
	if mode in ["fixed_area","fixed_hex","three_fixed_hex_line","two_adjacent_fixed_hexes"]:
		var reach=d.get("cast_range")
		if reach==null:reach=s.spellRules.range
		if reach==null or d.type=="relic":return true
		for friend in s.board+summons.values():
			if friend.owner==s.player and (s.spellRules.anchor=="any" or s.spellRules.anchor==friend.type) and distance(friend.pos,x)<=reach:return true
		return false
	return u.get("id","") in allowed.get(pick.id,[])

func instructions():
	if s.result:return "战斗已结束"
	if stage==ATTACK:return units[s.order[0]].name.split("·")[-1]+"  ·  选择红色目标"
	if not pick.is_empty():
		if stage==MOVE:return "点格移动，点敌方追随"
		if pick.has("target"):return "选择传送落点"
		if pick.has("pos"):return "选择相邻格确定方向"
		if definition(selected).type in ["hero","minion","building"]:return "选择部署位置"
		return "点击高亮格或指定目标"
	if actions.size():return "已规划 %d 条指令"%actions.size()
	return ["召唤与法术一起出牌","拖动棋子移动或追随","手动选择攻击目标"][stage]

func ground_light(p,size_px,col,strength):
	for i in 7:
		var rad=size_px*(1.0-i*.111)
		draw_ellipse_fill(p,Vector2(rad,rad*.42),Color(col,strength*(i+1)/28.0))

func draw_ellipse_fill(p,r,c):
	var points=PackedVector2Array()
	for i in 36:points.append(p+Vector2.from_angle(i*TAU/36)*r)
	draw_colored_polygon(points,c)

var range_actor={}
var range_origin=null
var range_data={}
var range_landing=false

func show_reach():
	range_actor={}
	range_data={}
	range_origin=null
	range_landing=false
	if s.result:return
	var actor={}
	var pos=null
	var x=cursor_cell
	if stage==ATTACK and rail.hovered in units:
		actor=units[rail.hovered]
	elif inspected:
		actor=inspected
	elif stage==MOVE and pick:
		if not feel.v.predict:return
		actor=units[pick.id]
		if x!=null and occupant(x).is_empty() and legal(x,{}):
			pos=x
	elif stage==ATTACK and not s.order.is_empty():
		actor=units[s.order[0]]
		if not dragging and x!=null:
			var u=occupant(x)
			if u and not legal(x,u) and u.type!="crystal":actor=u
	elif not pick and x!=null:
		actor=projected_at(x)
		if stage==MOVE and not actor:
			for a in actions:
				if same(a.get("pos"),x):
					actor=units[a.id]
					pos=x
					break
	if not actor or actor.type=="crystal":return
	range_landing=pos!=null
	if pos==null:pos=actor.pos
	var address=actor.id+"@"+key(pos)
	if not reach_cache.has(address):
		var request={"reach":{"id":actor.id,"pos":pos}}
		if stage==PLAY and actions:request.actions=actions
		var reply=bridge.request(request)
		if reply.has("error"):return
		reach_cache[address]=reply
	range_actor=actor
	range_origin=pos
	range_data=reach_cache[address]
	var enemy=actor.owner!=s.player
	var c=RED if enemy else Color("ffcc81")
	var alpha=feel.v.threat if range_landing else .16+.026*sin(time*3.5)
	for dest in range_data.cells:
		var polygon=ground_hex(dest).duplicate()
		var p=cell_center(dest)
		for j in polygon.size():polygon[j]=p.lerp(polygon[j],.91)
		draw_colored_polygon(polygon.slice(0,6),Color(c,alpha))
		draw_polyline(polygon,Color(c,.72),1.4,true)
		if occupant(dest).is_empty():
			draw_circle(p,3,Color(c,.7))
	for id in range_data.targets:
		var p=cell_center(units[id].pos)
		oval_stroke(p,Vector2(69,36),Color(RED,.88),2)

func reach_label():
	if not range_actor:return
	var u=range_actor
	var c=RED if u.owner!=s.player else Color("ffcc81")
	var name_text=u.name.split("·")[-1]
	var pattern={"line":"直线","area":"范围","piercing":"贯穿","melee":"近战","none":"无攻击"}.get(u.pattern,"普通")
	var desc="预计射程" if range_landing else "攻击范围"
	var text=pattern+"   ·   %d 格"%u.range
	if not range_data.cells:text="无可攻击区域"
	elif u.used>0 and not range_data.targets:text+="   ·   已行动"
	elif range_data.targets:text+="   ·   %d 个目标"%range_data.targets.size()
	var p=Vector2(134,522)
	if inspected and cell_center(u.pos).x>=800:p=Vector2(1479,408)
	panel(Rect2(p-Vector2(112,43),Vector2(224,86)),Color("081222ea"),Color(c,.56),12,6)
	label_at(name_text+"   ·   "+desc,p-Vector2(0,14),16,c,display,1,false)
	label_at(text,p+Vector2(0,15),15,PAPER,body,1,false)

func draw_tile(x):
	var p=cell_center(x)
	var u=occupant(x)
	var over=same(cursor_cell,x) and not inspected
	if over and u:hovered=u
	var pts=ground_hex(x)
	var strong=tactical or show_coords
	draw_colored_polygon(pts.slice(0,6),Color(0,0,0,.22 if strong else .105))
	draw_polyline(pts,Color(0,0,0,.65 if strong else .29),1.8 if strong else 1.25,true)
	if strong:
		if not u:label_at(key(x),p+Vector2(0,16),15,PAPER,latin,1)
	else:
		var key_xy=Vector2i(int(x[0]),int(x[1]))
		if not edge_cache.has(key_xy):
			var lines=PackedVector2Array()
			for i in 6:
				lines.append(pts[i])
				lines.append(pts[i].lerp(pts[i+1],.12))
			edge_cache[key_xy]=lines
		draw_multiline(edge_cache[key_xy],Color("09080263"),1.5,true)
		if over:
			draw_colored_polygon(pts.slice(0,6),Color("ffefe320"))
			draw_polyline(pts,Color("110e0ced"),2,true)

	if combat.busy():return
	if stage==MOVE and pick:
		if s.moves[pick.id].has(key(x)) and not same(x,units[pick.id].pos):
			draw_colored_polygon(pts.slice(0,6),Color(AZURE,feel.v.field))
			draw_polyline(pts,Color(AZURE,.73),1.8,true)
		elif u and u.type=="building":draw_polyline(pts,Color(RED,.42),2,true)
		if not u:return
	if not legal(x,u):return
	# For a spell with unrestricted reach, show the area under the cursor
	# instead of lighting up every cell on the battlefield.
	if stage==PLAY and pick and not over and not pick.has("pos"):
		var d=definition(selected)
		if d.mode in ["fixed_area","fixed_hex","two_adjacent_fixed_hexes","three_fixed_hex_line"] and d.get("cast_range")==null and s.spellRules.range==null:return
	if stage==PLAY and pick and definition(selected).type in ["spell","relic"]:u=projected_at(x)
	var enemy=u and u.owner!=s.player
	var accent=ACCENTS[MOVE] if stage==MOVE else (RED if enemy else GOLD)
	if stage==PLAY:
		draw_colored_polygon(pts.slice(0,6),Color(accent,.38 if over else .19))
		draw_polyline(pts,Color(accent,1.0 if over else .82),3.5 if over else 1.8,true)
		if not u:return
	if not pick and stage==MOVE:
		if over:ground_light(p+Vector2(0,23),48,AZURE,.65)
		return
	if u:
		ground_light(p+Vector2(0,23),57,accent,.86 if over else .52)
		if stage==PLAY or (stage==MOVE and over):oval_stroke(p,Vector2(65,35),Color(accent,.88),2.0)
		return
	ground_light(p,55 if over else 32,accent,.83 if over else .32)
	if over:
		for j in 4:
			draw_arc(p,35,j*PI/2+.2,j*PI/2+1.38,12,GOLD,2,true)
	elif pick:
		var alpha=.65+.16*sin(time*3+p.x*.01)
		draw_circle(p,6,Color("24150670"))
		draw_circle(p,3.5,Color(accent,alpha))

func field_fx():
	for origin in [Vector2(240,346),Vector2(1386,343),Vector2(1548,531)]:
		var flame=.5+.17*sin(time*4+origin.x)+.12*sin(time*11+origin.y)
		for i in 9:draw_circle(origin,49-i*5,Color(1,.4,.08,.027*flame))
		for i in 8:
			var t=fmod(i*.727+time*(.27+i*.023),1.0)
			var p=origin+Vector2(8*sin(i*14+t*4)+18*t*t,-t*76)
			draw_circle(p,1.1,Color(1,.67,.23,.8*sin(t*PI)))
	for i in 36:
		var t=fmod(i*.347+time*.051,1.0)
		var p=Vector2(240+fmod(i*139.0+143*t,1050.0),165+fmod(i*79,510)-55*t)
		draw_circle(p,1.28,Color(1,.9,.67,.48*sin(t*PI)))

func draw_crystal(u,p):
	var color=Color("11cfff") if u.owner==0 else Color("ff3722")
	var base=p+Vector2(0,24)
	for i in 15:draw_circle(p,52-3*i,Color(color,.035))
	ellipse(base+Vector2(0,5),Vector2(37,13),Color("040710bd"))
	ellipse(base+Vector2(0,3),Vector2(35,13),Color("70401f"))
	ellipse(base,Vector2(35,13),GOLD)
	ellipse(base,Vector2(33,12),Color("16233a"))
	ellipse(base,Vector2(28,9),BRONZE)
	ellipse(base,Vector2(26,8),color.darkened(.4))
	ellipse(base,Vector2(20,5),color)
	for i in 14:
		var n=Vector2.from_angle(i*TAU/14)
		draw_line(base+Vector2(28,9)*n,base+Vector2(34,13)*n,GOLD,1.4,true)
	for i in 2:
		var side=1-i*2
		draw_shard(p+Vector2(side*27,sin(time*2+side)*3+6),color,.36,side*time*.75)
	draw_shard(p+Vector2(0,sin(time*1.9)*2-5),color,.88,time*.38)
	for i in 12:
		var t=fmod(time*.43+i*.293,1)
		var pos=base+Vector2(32*sin(15*i+time*.63),-t*82)
		draw_circle(pos,1.45,Color(PAPER,sin(t*PI)*.85))

# Project the two spinning belts of facets, with a light source above the left shoulder.
func draw_shard(p,c,k,angle):
	var tip=p-Vector2(0,35*k)
	var foot=p+Vector2(0,30*k)
	for i in 8:
		var theta=angle+TAU*i/8
		if sin(theta+PI/8)<=0:continue
		var l=Vector2.from_angle(theta)
		var r=Vector2.from_angle(theta+PI/4)
		var a=p+Vector2(20,6)*l*k-Vector2(0,8*k)
		var b=p+Vector2(20,6)*r*k-Vector2(0,8*k)
		var d=a+Vector2(0,14*k)
		var e=b+Vector2(0,14*k)
		if abs(a.x-b.x)<.02:continue
		var shine=pow(max(0,cos(theta+PI/8-2.05)),18)
		var lit=c.lightened(shine*.81)
		var dark=c.darkened(.62)
		if abs((a-tip).cross(b-tip))>.2:
			draw_polygon(PackedVector2Array([tip,a,b]),PackedColorArray([PAPER,lit,c.darkened(.4)]))
		draw_polygon(PackedVector2Array([a,b,e,d]),PackedColorArray([lit,dark,c.lightened(.67),lit]))
		if abs((d-foot).cross(e-foot))>.2:
			draw_polygon(PackedVector2Array([d,e,foot]),PackedColorArray([dark,lit,c.lightened(.73)]))
		draw_polyline(PackedVector2Array([tip,a,d,foot]),Color(Color.WHITE,.62),1.15*k,true)
		draw_line(a,b,Color(Color.WHITE,.76),k,true)
	draw_line(tip+Vector2(-7,0)*k,tip+Vector2(7,0)*k,PAPER,k,true)
	draw_line(tip+Vector2(0,-5)*k,tip+Vector2(0,6)*k,PAPER,k,true)

func draw_unit(u):
	var p=cell_center(u.pos)
	if combat.busy():p+=combat.offset(self,u.id)
	if u.type=="crystal":
		if u.health<=0:
			oval_stroke(p+Vector2(0,24),Vector2(36,14),BRONZE,4)
			return
		draw_crystal(u,p)
		fx_renderer.crystal(self,u,p)
		if not combat.busy() and not s.get("pending") and stage==ATTACK and u.id in s.attackTargets:oval_stroke(p,Vector2(53,34),RED,2.8)
		return
	var active=u.id==pick.get("id") or (stage==ATTACK and not s.order.is_empty() and u.id==s.order[0])
	var can_strike=not s.get("pending") and stage==ATTACK and not s.result and u.id in s.attackTargets
	var k=minf(1.0,row_step/73.0)*perspective(p.y)
	if u.id==hovered.get("id") or u.id==inspected.get("id") or u.id==rail.hovered or active:k*=1.045
	piece_art(u,definition(u),p,k,active and not combat.busy(),can_strike and not combat.busy())

# The ghost is only a rendering of the draft. No unit instance is created here.
func ghost(d,p,locked=false,blocked=false):
	var accent=RED if blocked else (Color("75f3d0") if locked else GOLD)
	var alpha=.40 if blocked else (.66 if locked else .54)
	if stage==MOVE:alpha=feel.v.shade
	var r=radius*.70
	var rad=Vector2(46,r) if d.type!="minion" else Vector2(40,r-3)
	ellipse(p,rad+Vector2(6,4),Color(accent,.16))
	if d.type=="building":
		rounded_art(d,Rect2(p-rad,rad*2),4,Color(1,1,1,alpha))
	else:
		inset_face(d,p,rad,Color(1,1,1,alpha))
	for i in 20:
		var a=TAU*i/20
		draw_line(p+Vector2.from_angle(a)*rad,p+Vector2.from_angle(a+.22)*rad,accent,2,true)

	if blocked:
		for side in [-1,1]:draw_line(p+Vector2(-10,side*10),p+Vector2(10,-side*10),RED,3,true)
	elif locked:
		var q=p+Vector2(38,-21)
		draw_circle(q,10,accent)
		draw_polyline(PackedVector2Array([q+Vector2(-5,0),q+Vector2(-1,4),q+Vector2(5,-4)]),INK,2.2,true)
	if d.has("stats") and not blocked:
		var base=p+Vector2(0,r-7)
		panel(Rect2(base-Vector2(28,11),Vector2(56,22)),Color("061321ea"),Color(accent,.55),9)
		label_at(int(d.stats.attack),base-Vector2(13,0),16,GOLD,latin,1)
		label_at(int(d.stats.health),base+Vector2(13,0),16,RED,latin,1)

func aim_arrow(a,b,c):
	var n=a.direction_to(b)
	var dist=a.distance_to(b)
	if dist<radius*.42:return
	if dist<105:
		var side=n.orthogonal()*(1 if n.y>=0 else -1)
		var mid=(a+b)*.5+side*102
		var from=a+side*71
		var to=b+side*71
		var vec=mid.direction_to(to)
		var path=PackedVector2Array([from,mid,to])
		draw_polyline(path,Color("120a0b"),8,true)
		draw_polyline(path,c,4,true)
		draw_colored_polygon(PackedVector2Array([to,to-vec*17+vec.orthogonal()*10,to-vec*17-vec.orthogonal()*10]),c)
		return
	var trim=36+abs(n.x)*23
	var start=a+n*minf(trim,dist*.36)
	var tip=b-n*minf(trim,dist*.36)
	var wing=n.orthogonal()*7
	draw_line(start,tip,Color("0a1017cc"),6,true)
	draw_line(start,tip,c,3,true)
	draw_colored_polygon(PackedVector2Array([tip,tip-n*13+wing,tip-n*13-wing]),c)

func line_end(first,second):
	return cell_center([2*second[0]-first[0],2*second[1]-first[1]])

func draw_preview():
	if s.result or (card_drag() and press.block!=""):return
	if stage==ATTACK:
		if cursor_cell!=null and legal(cursor_cell,occupant(cursor_cell)):
			aim_arrow(cell_center(units[s.order[0]].pos),cell_center(cursor_cell),RED)
		elif dragging and press.get("origin")=="attack":
			aim_arrow(cell_center(units[s.order[0]].pos),mouse,Color("eec68d"))
		return
	if not pick:return
	var x=cursor_cell
	var source=units[pick.id] if stage==MOVE else selected
	if smart.active(self):
		smart.preview(self,source,x)
		return
	var d=live_card(source) if stage==MOVE else definition(source)
	var valid=x!=null and legal(x,occupant(x))
	if not valid:
		if dragging and d and not card_drag():
			ghost(d,mouse+Vector2(0,-10),false,x!=null)
		return
	var p=cell_center(x)
	if stage==MOVE:
		var t=occupant(x)
		var start=cell_center(source.pos)
		if not t.is_empty():
			if t.owner!=s.player:aim_arrow(start,p,RED)
			return
		for step in s.moves[pick.id][key(x)]:
			var end=cell_center(step)
			draw_dashed_line(start,end,GOLD,2,6)
			start=end
		ghost(d,p)
	elif d.type in ["hero","minion","building"]:
		ghost(d,p)
	elif pick.has("target"):
		ghost(live_card(units.get(pick.target,summons.get(pick.target))),p)
	elif pick.has("pos"):
		var start=cell_center(pick.pos)
		if d.mode=="three_fixed_hex_line":p=line_end(pick.pos,x)
		draw_line(start,p,Color(GOLD,.72),5,true)
	elif d.mode=="fixed_area":
		for t in s.cells:
			if distance(x,t)<=d.effects[0].get("radius",s.radius):
				ground_light(cell_center(t),64,GOLD,.9)
	else:
		ring(p,radius*.85,GOLD,2.7)
		if dragging:portrait(d,p+Vector2(27,-31),Vector2(20,20),Color(1,1,1,.85))

func draw_orders():
	var markers={}

	for i in actions.size():
		var a=actions[i]
		if replacing(a.id):continue
		var target=a.get("pos")
		if a.has("follow"):target=units[a.follow].pos
		elif a.has("target") and not target:
			var receiver=units.get(a.target,summons.get(a.target,{}))
			if receiver:target=receiver.pos
		if not target:continue
		var dest=cell_center(target)
		if stage==PLAY and a.has("pos"):
			var card=planned_at(target)
			if card and card.id==a.id:
				if feel.flights.has(a.id) and not feel.flights[a.id].hit and not combat.reduced:continue
				var t=landing_progress(a)
				ghost(definition(card),dest+Vector2.UP*26*pow(1-t,3),true)
				continue
		if stage==MOVE:
			var points=[target] if a.has("follow") else s.moves[a.id][key(target)]
			var prev=cell_center(units[a.id].pos)
			for q in points:
				var next=cell_center(q)
				draw_dashed_line(prev,next,RED if a.has("follow") else GOLD,3,8)
				prev=next
			if not a.has("follow") and occupant(target).is_empty():
				if not smart.feedback.any(func(f):return f.u.id==a.id):ghost(live_card(units[a.id]),dest,true)
				continue
		if stage==PLAY and a.get("pos"):
			for card in s.hand:
				if card.id!=a.id:continue
				var spell=definition(card)
				if spell.mode=="fixed_area":
					for x in s.cells:
						if distance(x,target)<=spell.effects[0].get("radius",s.radius):
							ground_light(cell_center(x),54,GOLD,.8)
				if a.has("second"):
					var end=cell_center(a.second)
					if spell.mode=="three_fixed_hex_line":end=line_end(target,a.second)
					draw_line(dest,end,GOLD,3,true)
		var ordinal=markers.get(key(target),0)
		markers[key(target)]=ordinal+1
		badge(dest+Vector2(-54-ordinal%2*25,-20+int(ordinal/2)*25),11,i+1,Color("2c90ac"))

func team(side):
	var own=side==s.player
	var color=AZURE if side==0 else RED
	var u=(combat.board if combat.busy() else units)["x"+str(side)]
	var p=Vector2(24,676 if own else 31)
	var role="我方" if own else ("AI" if s.settings.mode=="ai" else "对手")
	var box=Rect2(p-Vector2(60,35),Vector2(279,71))
	bevel_plate(box,Color("0a101df5"),Color("936638"),21)
	draw_line(p+Vector2(-26,32),p+Vector2(193,32),Color(color,.65),2,true)
	draw_circle(p+Vector2(8,1),23,Color("392c22"))
	ring(p+Vector2(8,1),22,Color("ddb776"),1.6)
	draw_circle(p+Vector2(8,1),20,INK)
	gem(p+Vector2(8,1),18,color)

	var title=s.names[side]
	if display.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x>100:
		while title.length()>1 and display.get_string_size(title+"…",HORIZONTAL_ALIGNMENT_LEFT,-1,18).x>100:
			title=title.left(-1)
		title+="…"
	label_at(title,p+Vector2(34,-6),18,PAPER,display,0,false)
	label_at(role,p+Vector2(34,16),13,color,body,0,false)
	label_at("%d / %d"%[u.health,u.maxHealth],p+Vector2(205,-5),17,PAPER,latin,2,false)
	var a=p+Vector2(77,16)
	draw_line(a,a+Vector2(128,0),Color("28354a"),5,true)
	if u.health>0:draw_line(a,a+Vector2(128*u.health/u.maxHealth,0),color,5,true)

func draw_turn():
	fade(Rect2(0,0,1600,94),Color("07101ed9"),Color("050b1500"))
	team(0)
	team(1)
	if combat.busy():
		var e=combat.timeline[maxi(0,combat.index-1)].event
		var phase=PLAY
		if e.phase in ["DURING_MOVE_SPELL_EVENTS","MOVEMENT_RESOLVE"]:phase=MOVE
		elif e.phase in ["ATTACK_PHASE_SPELLS","COMBAT_RESOLUTION","ROUND_END"]:phase=ATTACK
		phase_rail(phase,e.round)
	else:phase_rail(stage,s.round)
	draw_stack(true)
	draw_stack(false)

	label_at("坐标已开启" if show_coords else ("松开 Alt 淡化格线" if tactical else "按住 Alt 查看坐标"),Vector2(1487,32),16,Color("efe4cc"),body,1)

func draw_resources():
	var p=Vector2(38,761)
	var current=remaining()
	var shell=Color("936d3e")
	for side in [-1,1]:
		var q=Vector2(800+side*503 if side>0 else 237,759)
		draw_line(q,q+Vector2(0,130),Color("b58a535a"),1,true)
		gem(q+Vector2(0,63),6,BRONZE)
	gem(p+Vector2(6,0),19,AZURE)
	label_at("%d / %d"%[current,s.maxMana],p+Vector2(33,-1),26,PAPER,latin,0,false)
	label_at("法力",p+Vector2(129,0),16,Color("eadabd"),body,0,false)
	var bars=mini(12,maxi(1,int(s.maxMana)))
	for i in bars:
		var x=34+i*181.0/bars
		var w=181.0/bars-3
		bevel_plate(Rect2(x,789,w,8),Color("287998") if i<current else Color("101623"),shell,3)
		if i<current:draw_line(Vector2(x+3,791),Vector2(x+w-3,791),Color("9df5ff"),2,true)

	if stage==PLAY and s.opening:
		link(Rect2(35,818,181,47),"重选英雄","reselect",GOLD)
	elif stage==PLAY and not s.heroes.is_empty():
		label_at("候补",Vector2(37,835),16,DIM)
		for i in s.heroes.size():
			var h=s.heroes[i]
			var q=Vector2(106+48*i,835)
			var over=bind(Rect2(q-Vector2(23,26),Vector2(46,52)),"reserve",h)
			draw_circle(q,22,GOLD if over or queued(h.id) or pick.get("id")==h.id else Color("425469"))
			portrait(definition(h),q,Vector2(20,20),Color.WHITE if over or usable(h) else Color("848b96"))
	else:
		label_at("手牌   %d / %d"%[s.hand.size(),s.limit],Vector2(36,836),16,DIM,body,0,false)
	if stage==PLAY and s.round==1 and s.mulligan>0:
		var left=int(s.mulligan)-actions.filter(func(a):return a.get("kind")=="mulligan").size()
		if left>0:button(Rect2(35,638,181,43),"换牌 · %d"%left,"mulligan",false,16)

func hand_rect(i):
	var step=minf(152,893.0/maxi(1,hand.size()-1))
	var offset=i-(hand.size()-1)*.5
	return Rect2(765+offset*step-68,730+abs(offset)*1.4,136,160)

func card_center(i):
	var c=hand[i]
	return hand_rect(i).get_center()+Vector2(feel.value("x"+c.id),0)

func hand_index(pos):
	var active=-1
	var dx=INF
	for i in hand.size():
		var r=hand_rect(i)
		var lift=hand_lift.get(hand[i].id,0.0)
		var dist=abs(pos.x-card_center(i).x)
		var margin=68*(feel.v.zoom-1)*lift+absf(feel.value("x"+hand[i].id))
		if r.grow_individual(margin,(feel.v.height+80*(feel.v.zoom-1))*lift,margin,0).has_point(pos) and dist<dx:
			active=i
			dx=dist
	return active

func hover_index():
	if dragging or s.result:return -1
	if press:return hand.find(press.card)
	return hand_index(mouse)

func advance_hand(delta):
	advance_flights(delta)
	var active=hover_index()
	var focus_id=hand[active].id if active>=0 else ""
	if focus_id!=feel.focus:
		feel.focus=focus_id
		if focus_id and not press and deal_progress(focus_id)>=1:sound.play("hover")
	for i in hand.size():
		var id=hand[i].id
		var goal=1.0 if active==i else 0.0
		hand_lift[id]=move_toward(hand_lift.get(id,0.0),goal,delta/HOVER_TIME)
		feel.spring("lift"+id,goal,delta)
		var dx=0.0
		if active>=0 and active!=i and not combat.reduced:
			dx=signf(i-active)*minf(23,feel.v.zoom*16)/absf(i-active)
		feel.spring("x"+id,dx,delta)
	if card_drag():
		var speed=(mouse.x-press.last.x)/maxf(delta,.001)
		var limit=deg_to_rad(feel.v.tilt)
		press.angle=feel.spring("angle",clampf(speed/1450,-1,1)*limit,delta) if not combat.reduced else 0.0
		press.last=mouse
	else:feel.spring("angle",0.0,delta)
	for id in returns.keys():
		if time-returns[id].start>=RETURN_TIME:returns.erase(id)
	for id in landings.keys():
		if time-landings[id].start>=LAND_TIME or not queued(id):landings.erase(id)

func small_card(i,over):
	var c=hand[i]
	var r=hand_rect(i)
	var t=smoothstep(0,1,hand_lift.get(c.id,0.0))
	var lift=t if combat.reduced else clampf(feel.value("lift"+c.id),0,1.18)
	var rise=feel.v.height*lift
	var k=(1+(feel.v.zoom-1)*lift)*(.954 if over and press else 1.0)
	bind(r.grow_individual(0,(feel.v.height+80*(feel.v.zoom-1))*t,0,0),"hand:"+str(i),c)
	if deal_progress(c.id)<1 or replacing(c.id) or returns.has(c.id):return
	var lean=clampf((mouse.x-card_center(i).x)/68,-1,1)*lift if over and not combat.reduced else 0.0
	paint_hand_card(c,card_center(i)-Vector2(0,rise),k,.045*lean,over,false)

func paint_hand_card(c,at,k,angle,over,floating):
	var d=definition(c)
	var r=Rect2(-68,-80,136,160)
	var chosen=pick.get("id")==c.id
	var planned=queued(c.id) and not floating
	var can=usable(c)
	var yaw=0.0
	var pitch=0.0
	if (over or floating) and not combat.reduced:
		yaw=clampf(angle*(1.75 if floating else 4),-.27,.27)
		pitch=-.105 if floating else clampf((mouse.y-at.y)/600,-.1,.14)
	var scale_xy=Vector2(cos(yaw*.7),cos(pitch))*k
	draw_set_transform(at,angle,scale_xy)
	if floating or over:
		var offset=Vector2(6-angle*66,10+abs(angle)*50)
		panel(Rect2(r.position+offset,r.size),Color("02071380"),Color.TRANSPARENT,12,18)
	var accent=Color("76ecc6") if planned else (GOLD if chosen or over else (AZURE if can else Color("5d6b7f")))
	if can or over or chosen:
		panel(r.grow(2),Color(accent,.28),Color.TRANSPARENT,13,12,Color(accent,.17))
	panel(r,Color("0d1828"),accent,12,7)
	var full=Rect2(r.position+Vector2(2,2),r.size-Vector2(4,4))
	var tint=Color.WHITE if over or chosen or can else Color("a3aabd")
	if planned:tint=Color("878f9f")
	rounded_art(d,full,10,tint,yaw,pitch)
	if (over or floating) and not combat.reduced:
		var x=clampf(140*yaw+sin(time*2)*7,-39,39)
		var glint=PackedVector2Array([Vector2(x-20,-74),Vector2(x+3,-74),Vector2(x+22,38),Vector2(x-8,38)])
		draw_polygon(glint,PackedColorArray([Color(GOLD,.04),Color(PAPER,.23),Color(PAPER,.01),Color(GOLD,.02)]))
	fade(Rect2(full.position+Vector2(0,57),Vector2(full.size.x,85)),Color("070e1a00"),Color("070e1afd"))
	panel(Rect2(full.position+Vector2(0,134),Vector2(full.size.x,22)),Color("070e1a"),Color.TRANSPARENT,9)
	var p=r.get_center()
	card_frame(d,r)
	if "嘲讽" in d.keywords or "圣盾" in d.keywords:
		var traits={"type":d.type,"keywords":d.keywords.filter(func(t):return t in ["嘲讽","圣盾"])}
		tag_row(traits,r.position+Vector2(9,74),118,true)
	var cost_at=p+Vector2(-45,-64)
	draw_circle(cost_at,16,Color("0b233e"))
	ring(cost_at,16,Color("61bfe9"),1.3)
	label_at(price(c),cost_at,20,PAPER,latin,1)
	label_at(d.name.split("·")[-1],p+Vector2(0,34),17,PAPER,display,1)
	var line=p+Vector2(0,63)
	if d.has("stats"):
		label_at(int(d.stats.attack),line-Vector2(44,0),19,GOLD,latin,1)
		label_at(int(d.stats.health),line+Vector2(44,0),19,RED,latin,1)
	var kind=TYPE[d.type]
	if c.get("uses")!=null:kind+=" ×%d"%c.uses
	label_at("已选" if planned else kind,line,14,accent if planned else DIM,body,1,false)
	if planned:
		var v=p+Vector2(0,-64)
		draw_circle(v,12,accent)
		draw_polyline(PackedVector2Array([v+Vector2(-6,0),v+Vector2(-2,4),v+Vector2(6,-4)]),INK,2.5,true)
	# type_crest sets its own canvas transform and restores identity.
	type_crest(d.type,at+Vector2(44,-64).rotated(angle)*k,.94*k)

func floating_center(pos):
	return Vector2(clampf(pos.x+76,55,1545),clampf(pos.y-119,67,833))

func start_return():
	var c=press.card
	var i=hand.find(c)
	var dest=press.start
	if i>=0:dest=hand_rect(i).get_center()
	elif press.origin=="planned":
		for a in actions:
			if a.id==c.id:dest=cell_center(a.pos)
	returns[c.id]={"start":time,"card":c,"from":floating_center(mouse),"to":dest,"angle":press.angle,"in_hand":i>=0}

func start_flight(c,a,delta_mana,repeat):
	var d=definition(c)
	var target=a.get("pos")
	if not target and a.has("target"):
		target=units.get(a.target,summons.get(a.target,{})).get("pos")
	var dest=cell_center(target) if target else Vector2(800,388)
	var i=hand.find(c)
	if i<0 and not card_drag():
		if target:land(a)
		return
	var start=floating_center(mouse) if card_drag() else card_center(i)
	var length={"building":.215,"hero":.19,"spell":.13,"equipment":.145,"relic":.155}.get(d.type,.165)
	if not repeat:
		if time-feel.last_play>1.65:feel.streak.clear()
		feel.streak.erase(c.id)
		feel.streak.append(c.id)
		feel.last_play=time
	if delta_mana:
		feel.change_at=time
		feel.change=delta_mana
		sound.play("mana")
	feel.flights[c.id]={"card":c,"type":d.type,"start":start,"dest":dest,"elapsed":0.0,"length":length,
		"pos":target,"hit":false,"angle":press.get("angle",0.0),"combo":feel.streak.size()}
	var cue={"building":"fort","spell":"spell","relic":"relic","equipment":"gear","hero":"fort"}.get(d.type,"play")
	sound.play(cue,1.0,feel.streak.size()-1)

func advance_flights(delta):
	if feel.streak:feel.streak=feel.streak.filter(func(id):return queued(id))
	for id in feel.flights.keys():
		var f=feel.flights[id]
		if not queued(id):
			feel.flights.erase(id)
			continue
		f.elapsed+=delta*feel.v.play
		if f.elapsed>=f.length and not f.hit:
			f.hit=true
			if f.pos:land({"id":id,"pos":f.pos})
			if f.combo>=2 and feel.v.combo>0:sound.play("combo",1.0,f.combo-1)
		if f.elapsed>f.length+.33:feel.flights.erase(id)

func draw_flights():
	for f in feel.flights.values():
		var k=clampf(f.elapsed/f.length,0,1)
		var c=TRIM.get(f.type,GOLD)
		if k<1 and not combat.reduced:
			var spell=f.type in ["spell","relic"]
			var step=1-pow(1-k,2) if spell else k*k
			var p=f.start.lerp(f.dest,step)
			p.y-=sin(PI*k)*(78 if spell else 26)
			var size_factor=lerpf(.7 if f.start.y<730 else 1.0,.23,k)
			if spell:draw_line(p.lerp(f.start,.1),p,Color(c,.72),4,true)
			paint_hand_card(f.card,p,size_factor,f.angle*(1-k)+sin(PI*k)*(.23 if spell else -.08),true,true)
		elif f.hit:
			var t=clampf((f.elapsed-f.length)/.33,0,1)
			var n=mini(18,int(feel.v.particles*.55+f.combo*feel.v.combo))
			if not combat.reduced and feel.v.particles>0:
				for j in n:
					var v=Vector2.from_angle(TAU*j/n+.22)
					var p=f.dest+v*Vector2(1,.61)*(35+sqrt(t)*(32+6*(j%3)))
					gem(p,3*(1-t)+.5,Color(c,1-t))
			if not f.pos:ring(f.dest,22+38*t,Color(c,1-t),2)
	if feel.streak.size()>1 and time-feel.last_play<1.15 and feel.v.combo>0:
		var t=(time-feel.last_play)/1.15
		var scale_fx=0 if combat.reduced else sin(minf(1,t*4)*PI)*feel.v.combo
		var p=Vector2(1450,698)
		bevel_plate(Rect2(p-Vector2(88,21),Vector2(176,42)),Color("101929ed"),GOLD)
		label_at("连携  × %d"%feel.streak.size(),p,20+int(5*scale_fx),GOLD,display,1)
	if time-feel.change_at<.52:
		var t=(time-feel.change_at)/.52
		label_at("%+d"%feel.change,Vector2(119,720-23*t),21,Color(AZURE,1-t*t),latin,1,false)

func draw_discard():
	if feel.discarded and time-feel.discarded[0].start>.3:feel.discarded.clear()
	for f in feel.discarded:
		var t=clampf((time-f.start)/.29,0,1)
		if t>=1 or combat.reduced:continue
		var p=f.pos.lerp(Vector2(1450,863),smoothstep(0,1,t))
		p.y-=sin(t*PI)*62
		draw_set_transform(p,.34*t,Vector2.ONE*(.76-.56*t))
		rounded_art(f.card,Rect2(-68,-80,136,160),9,Color(1,1,1,1-t*t))
		draw_set_transform(Vector2.ZERO)

func land(a):
	landings[a.id]={"start":time,"pos":a.pos}
	sound.play("land")

func landing_progress(a):
	if not landings.has(a.id):return 1.0
	return clampf((time-landings[a.id].start)/LAND_TIME,0,1)

func draw_hand_feedback():
	draw_flights()
	for a in actions:
		var t=landing_progress(a)
		if t>=1 or replacing(a.id):continue
		var p=cell_center(landings[a.id].pos)
		ground_light(p,78,GOLD,.9*(1-t))
		oval_stroke(p,Vector2(76,38)*(.42+.58*sqrt(t)),Color(GOLD,1-t),3*(1-t)+1)
	for fx in returns.values():
		var t=clampf((time-fx.start)/RETURN_TIME,0,1)
		var f=1-pow(1-t,3)+feel.v.bounce*1.1*pow(1-t,2)*t if not combat.reduced else smoothstep(0,1,t)
		paint_hand_card(fx.card,fx.from.lerp(fx.to,f),lerpf(.68,1.0 if fx.in_hand else .32,f),fx.angle*(1-f),true,true)
	var held=card_drag()
	var aiming=stage==PLAY and pick and cursor_cell!=null and not dragging and hover_index()<0
	if held or aiming:
		var reason=drop_error(cursor_cell)
		var at=floating_center(mouse)
		if held:paint_hand_card(press.card,at,.68,press.angle,true,true)
		if reason!="":
			if cursor_cell!=null:
				var pts=ground_hex(cursor_cell)
				draw_colored_polygon(pts.slice(0,6),Color(RED,.22))
				draw_polyline(pts,RED,3.5,true)
			else:
				draw_set_transform(at,press.angle)
				panel(Rect2(-48,-56,96,112),Color.TRANSPARENT,RED,9)
				draw_set_transform(Vector2.ZERO)
			var w=body.get_string_size(reason,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+32
			var q=Vector2(clampf(mouse.x,w/2+5,1595-w/2),mouse.y+57 if mouse.y<820 else mouse.y-160)
			panel(Rect2(q-Vector2(w/2,19),Vector2(w,38)),Color("29151bf7"),RED,9,6)
			label_at(reason,q,17,RED,body,1)
		return
	var i=hover_index()
	if i<0 or returns.has(hand[i].id) or deal_progress(hand[i].id)<1:return
	var c=hand[i]
	var t=smoothstep(0,1,hand_lift.get(c.id,0.0))
	if t<.25:return
	var detail_card=definition(c).duplicate()
	detail_card.cost=price(c)
	var x=card_center(i).x
	big_card(detail_card,Rect2(x-158,34+22*(1-t),316,621))

func draw_hand():
	if draw_cue<drawn.size() and deal_started>=0 and time-deal_started>=draw_cue*.075:
		sound.play("draw")
		draw_cue+=1
	fade(Rect2(0,676,1600,67),Color("04070b00"),Color("090e16eb"))
	draw_rect(Rect2(0,740,1600,160),Color("0b1420f4"))
	fade(Rect2(0,741,1600,150),Color("49312357"),Color("080d1500"))
	for k in [0,1]:
		draw_line(Vector2(0,739+k*4),Vector2(1600,739+k*4),Color("d7ab67") if k==0 else Color("503521"),1.6,true)
	for x in [22,237,1303,1578]:
		gem(Vector2(x,740),7,BRONZE)

	draw_resources()
	var active=hover_index()
	for i in hand.size():
		if i!=active:small_card(i,false)
	if active!=-1:small_card(active,true)
	for i in hand.size():
		var progress=deal_progress(hand[i].id)
		if progress<1:draw_flight(definition(hand[i]),hand_rect(i),progress)
	if hand.is_empty():label_at("暂无手牌",Vector2(760,800),18,DIM,body,1)
	var txt="查看结果" if s.result else (("跳过" if actions.is_empty() else "确认")+PHASES[stage])
	if stage==PLAY and s.opening and scheduled_heroes()==0:txt="选择英雄"
	label_at(instructions(),Vector2(1448,766),16,PAPER,body,1)
	var button_rect=Rect2(1325,788,245,57)
	var focus=bind(button_rect,"submit")
	var color=ACCENTS[stage].lightened(.18 if focus else 0)
	bevel_plate(button_rect.grow(5),Color("372515"),Color("dab16f"),18)
	bevel_plate(button_rect,color.darkened(.34),Color("fff6db"),16)
	bevel_plate(button_rect.grow(-3),color,Color("825b35"),14)
	fade(Rect2(1341,792,213,27),Color("ffffff36"),Color("ffffff00"))
	phase_symbol(stage,button_rect.get_center()-Vector2(62,0),INK)
	label_at(txt,button_rect.get_center()+Vector2(15,0),21,INK,display,1,false)

	if pick or not actions.is_empty() or (stage==MOVE and smart.history):
		link(Rect2(1322,851,90,44),"撤销","undo")
	else:
		link(Rect2(1322,851,90,44),"记录","log")
	link(Rect2(1414,851,72,44),"墓地","grave")
	link(Rect2(1488,851,90,44),"菜单","pause")

func buffer_open():
	return not s.get("pending") and combat.busy() and combat.end-combat.clock<=.14*combat.SPEED[combat.speed] and stage==ATTACK and not s.result and not s.order.is_empty()

func buffer_target(pos):
	buffered={}
	if not buffer_open():return
	var cell=cell_at(pos)
	if cell==null:return
	var id=occupant(cell).get("id","")
	var visible=combat.board.get(id,{})
	if id in s.attackTargets and visible.get("health",0)>0 and same(visible.pos,cell):
		buffered={"actor":s.order[0],"id":id,"cell":cell}

func battlefield():
	draw_texture_rect(arena,SCREEN,false,Color("eeeef4"))
	field_fx()
	draw_turn()

	cursor_cell=null if combat.busy() else drop_cell(mouse)
	if smart.active(self):cursor_cell=smart.resolve(self,mouse,smart.force)
	hovered={}
	var sequence=stage==ATTACK and not s.result and s.order and not combat.busy()
	if sequence:rail.pick_hover(self)
	for x in s.cells:draw_tile(x)
	if not combat.busy():show_reach()
	var pieces=combat.board.values() if combat.busy() else s.board.duplicate()
	pieces.sort_custom(func(a,b):return cell_center(a.pos).y<cell_center(b.pos).y)
	for u in pieces:draw_unit(u)
	if sequence and not rail.hand_view:
		for u in pieces:rail.mark(self,u,cell_center(u.pos))
		rail.rail(self)
		if not inspected:
			draw_preview()
			rail.paint(self)
		return
	if combat.busy():
		if buffer_open():
			for id in s.attackTargets:
				if combat.board.get(id,{}).get("health",0)>0:
					oval_stroke(cell_center(units[id].pos),Vector2(62,34),GOLD if buffered.get("id")==id else RED,2)
		fx_renderer.paint(self)
		draw_discard()
		fade(Rect2(0,713,1600,187),Color("09101c00"),Color("09101cfb"))
		if rail.playback(self):return
		bevel_plate(Rect2(577,777,446,66),Color("0b1524f5"),BRONZE)
		label_at("战斗结算",Vector2(664,805),19,GOLD,display,1)
		draw_line(Vector2(604,830),Vector2(604+392*clampf(combat.clock/maxf(.001,combat.end),0,1),830),GOLD,2,true)
		button(Rect2(775,787,116,35),combat.LABEL[combat.speed],"speed",false,16)
		link(Rect2(902,787,92,35),"设置","pause")
		return
	draw_orders()
	if stage==MOVE:smart.animate(self)
	draw_hand()
	if sequence:button(Rect2(26,619,177,49),"返回行动顺序","toggle_rail")
	if not inspected:draw_preview()
	reach_label()
	phase_notice()
	draw_hand_feedback()
	draw_discard()


