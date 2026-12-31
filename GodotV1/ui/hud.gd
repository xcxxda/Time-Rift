extends "res://ui/frames.gd"

enum {PLAY,MOVE,ATTACK}
const STAGES=["CARD_ACTION_COMMIT","MOVE_ORDER_COMMIT","COMBAT_RESOLUTION"]
const PHASES=["出牌","移动","攻击"]
const ACCENTS=[Color("ffda8e"),Color("8ce9ed"),Color("ff9786")]
const EXPLAIN=["召唤与法术一起规划","拖动棋子规划路线","选择红色目标发动攻击"]
const NEAR_STACK=Vector2(1504,595)
const FAR_STACK=Vector2(1504,155)
var feel=preload("res://ui/feel.gd").new()
var stage:=0
var s:={}
var phase_started=-10.0
var deal_started=-10.0
var drawn=[]
var draw_cue=0
var announced={}
var seen_hands={}
var new_round=false
var waiting_deal=false

func reset_cues():
	announced={}
	seen_hands={}
	drawn=[]
	waiting_deal=false
	finish_cues()

func finish_cues():
	phase_started=-10.0
	deal_started=-10.0

func start_cues():
	waiting_deal=false
	phase_started=time
	deal_started=time
	draw_cue=0

func prepare_cues():
	var p=int(s.player)
	var last=announced.get(p,[])
	new_round=not last or last[0]!=s.round
	var now=[s.round,stage]
	var known=seen_hands.get(p,[])
	drawn=[]
	for c in s.hand:
		if c.id not in known:drawn.append(c.id)
	seen_hands[p]=s.hand.map(func(c):return c.id)
	announced[p]=now
	finish_cues()
	if s.result:return
	if s.opening:waiting_deal=true
	elif last!=now:start_cues()
	elif drawn:deal_started=time
	draw_cue=0

func phase_symbol(index,p,c,k=1.0):
	draw_set_transform(p,0,Vector2.ONE*k)
	match index:
		PLAY:
			draw_polyline(PackedVector2Array([Vector2(-7,6),Vector2(-11,-6),Vector2(-6,-8)]),c,1.8,true)
			panel(Rect2(-3,-10,13,19),Color(c,.12),c,2)
			gem(Vector2(3.5,-1),4,c)
		MOVE:
			for i in [-1,1]:
				var x=i*4
				draw_polyline(PackedVector2Array([Vector2(x-3,-8),Vector2(x+4,0),Vector2(x-3,8)]),c,2.8,true)
		ATTACK:
			for side in [-1,1]:
				var n=Vector2(side,1)
				draw_colored_polygon(PackedVector2Array([Vector2(-10,-10)*n,Vector2(-4,-8)*n,Vector2(6,5)*n,Vector2(4,7)*n]),c)
				draw_line(Vector2(1,9)*n,Vector2(9,1)*n,c,2,true)
				draw_line(Vector2(4,4)*n,Vector2(10,10)*n,c,2.6,true)
	draw_set_transform(Vector2.ZERO)

func bevel_plate(r,fill,edge,cut=12):
	var a=r.position
	var b=r.end
	var pts=PackedVector2Array([a+Vector2(cut,0),Vector2(b.x-cut,a.y),Vector2(b.x,a.y+cut),b-Vector2(0,cut),b-Vector2(cut,0),Vector2(a.x+cut,b.y),Vector2(a.x,b.y-cut),a+Vector2(0,cut)])
	draw_colored_polygon(pts,fill)
	pts.append(pts[0])
	draw_polyline(pts,edge,1.6,true)
	draw_line(pts[0],pts[1],edge.lightened(.35),1.2,true)

func phase_rail(phase,round_number):
	var col=ACCENTS[phase]
	var r=Rect2(460,-21,680,78)
	for side in [-1,1]:
		var v=Vector2(800+side*339,18)
		var end=v+Vector2(side*168,0)
		draw_line(v,end,Color("c1985a8a"),1.3,true)
		for n in 3:gem(v+Vector2(side*(16+n*11),0),6-n,GOLD)
	bevel_plate(r,Color("090c15f5"),Color("54371c"),32)
	bevel_plate(r.grow(-4),Color("142032"),Color("ca9b59"),29)
	fade(Rect2(509,0,582,50),Color("050913ed"),Color("11111e00"))
	label_at("第 %d 回合"%round_number,Vector2(576,26),23,Color("fff0ce"),display,1)
	draw_line(Vector2(665,5),Vector2(665,46),Color("bba17170"),1)
	for i in 3:
		var q=Vector2(738+i*141,26)
		var on=i==phase
		var tint=ACCENTS[i] if on else Color("9dabb7")
		if on:
			bevel_plate(Rect2(q-Vector2(64,21),Vector2(128,42)),col.darkened(.75),col.darkened(.23),15)
			fade(Rect2(q-Vector2(51,20),Vector2(102,40)),Color(col,0),Color(col,.22))
			draw_line(q+Vector2(-60,24),q+Vector2(60,24),col,2.2,true)
			gem(q+Vector2(0,24),5,col)
		phase_symbol(i,q-Vector2(38,0),tint)
		label_at(PHASES[i]+"阶段",q+Vector2(14,0),18 if on else 16,tint,display if on else body,1)
		if i<2:gem(q+Vector2(71,0),4,col if i<phase else BRONZE)

func phase_notice():
	var length=1.60 if new_round else 1.04
	var elapsed=time-phase_started
	if elapsed<0 or elapsed>length or s.result:return
	var f=smoothstep(0,.15,elapsed)*(1.0-smoothstep(length-.32,length,elapsed))
	var p=Vector2(800,309+12*(1-f))
	var tint=ACCENTS[stage]
	var c=Color(tint,f)
	var bg=Color("061120")
	var width=350+90*f
	fade(Rect2(p-Vector2(width,62),Vector2(width-192,124)),Color(bg,0),Color(bg,.94*f),true)
	fade(Rect2(p-Vector2(192,62),Vector2(384,124)),Color(bg,.94*f),Color(bg,.94*f))
	fade(Rect2(p+Vector2(192,-62),Vector2(width-192,124)),Color(bg,.94*f),Color(bg,0),true)
	for sign_y in [-1,1]:
		var base=p+Vector2(0,sign_y*58)
		fade(Rect2(base-Vector2(width,0),Vector2(width,1.5)),Color(tint,0),c,true)
		fade(Rect2(base,Vector2(width,1.5)),c,Color(tint,0),true)
		for side in [-1,1]:
			var q=base+Vector2(side*190*f,0)
			draw_colored_polygon(PackedVector2Array([q+Vector2.UP*4,q+Vector2.RIGHT*9,q+Vector2.DOWN*4,q+Vector2.LEFT*9]),c)
	var title="第 %d 回合"%s.round
	label_at(title,p-Vector2(68,13),32,Color(PAPER,f),display,1,false)
	draw_line(p+Vector2(23,-30),p+Vector2(23,4),Color(c,.6*f),1.3,true)
	phase_symbol(stage,p+Vector2(62,-12),c,1.31)
	label_at(PHASES[stage],p+Vector2(128,-14),34,c,display,1,false)
	var sub=EXPLAIN[stage]
	if new_round and drawn:sub+="    ·    抽牌 ×%d"%drawn.size()
	label_at(sub,p+Vector2(0,28),17,Color(PAPER,.94*f),body,1,false)

func back_design(r,c):
	panel(r,Color("091729"),Color("966944"),7,5)
	panel(r.grow(-3),Color("172b45"),GOLD,5)
	panel(r.grow(-6),Color("0e223d"),Color("ac8b52"),4)
	var p=r.get_center()
	var k=r.size.x/75
	for i in [-1,1]:
		for j in [-1,1]:
			var q=p+(r.size*.5-Vector2(11,11))*Vector2(i,j)
			gem(q,3.6*k,GOLD)
	for i in 8:
		var ray=Vector2.from_angle(PI*i*.25)
		var tip=ray*Vector2(25,36)*k
		if i%2:tip*=.64
		draw_colored_polygon(PackedVector2Array([p+tip,p+ray.orthogonal()*k*4,p-ray.orthogonal()*k*4]),Color("ad814e"))
		draw_line(p,p+tip,Color("fff2b9"),.95,true)
	ring(p,19*k,GOLD,1.15)
	ring(p,15*k,Color("e9c27d94"))
	draw_circle(p,11*k,Color("051223"))
	gem(p,10*k,c)

func draw_stack(own):
	var side=s.player if own else 1-s.player
	var p=NEAR_STACK if own else FAR_STACK
	var tint=AZURE if own else RED
	var n=int(s.stacks[side])
	var box=Rect2(p-Vector2(38,51),Vector2(76,102))
	var layers=mini(6,ceili(n/4.0))
	for i in range(layers,0,-1):
		var r=Rect2(box.position+Vector2(i*.74,i*2.4),box.size)
		panel(r,Color("43342b"),Color("ccaf7f"),6,3 if i==layers else 0)
	if n:back_design(box,tint)
	else:panel(box,Color("07121e99"),Color("efdaa888"),8)
	bevel_plate(Rect2(p+Vector2(-57,50),Vector2(114,30)),Color("111b29fa"),Color("a88750"),10)
	label_at(("我方牌库" if own else "敌方牌库")+"  %d"%n,p+Vector2(0,65),16,PAPER,body,1,false)

func deal_progress(id):
	var index=drawn.find(id)
	if index<0:return 1.0
	return clampf((time-deal_started-index*.075)/.42,0,1)

func draw_flight(d,r,t):
	if t<=0 or t>=1:return
	var a=NEAR_STACK
	var b=r.get_center()
	var f=1.0-pow(1.0-t,2.1)
	var p=a.lerp(b,f)+Vector2(0,-163*sin(t*PI))
	var flip=smoothstep(.19,.57,t)
	var k=.55+.45*f+.22*sin(PI*t)
	var sx=maxf(.035,abs(cos(PI*flip)))
	var rect=Rect2(-68,-80,136,160)
	for j in 7:
		var q=maxf(t-j*.017,0.0)
		var trail=a.lerp(b,1-pow(1-q,2.1))+Vector2(0,-163*sin(q*PI))
		draw_circle(trail,10-j,Color(GOLD,.12))
	draw_set_transform(p,(t-1)*.28,Vector2(k*sx,k))
	if flip<.5:back_design(rect,AZURE)
	else:
		panel(rect.grow(3),Color("172134"),GOLD,12,14,Color("ffd58d61"))
		rounded_art(d,rect,10)
		fade(Rect2(-68,5,136,82),Color("08132700"),Color("081327ff"))
		badge(Vector2(-46,-64),16,d.cost,Color("226dbc"))
		label_at(d.name.split("·")[-1],Vector2(0,41),16,PAPER,display,1)
	draw_set_transform(Vector2.ZERO)
