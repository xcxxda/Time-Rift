extends "res://ui/hud.gd"

# All measurements are local to the cell. A flat hex allows a wider plinth
# than a round token, with two side sockets reserved for attack and health.
func metal_shape(p,points,fill,trim,width=1.5):
	var pts=PackedVector2Array()
	for v in points:pts.append(p+v)
	draw_colored_polygon(pts,fill)
	pts.append(pts[0])
	draw_polyline(pts,trim,width,true)

func oval_stroke(p,r,c,w=1.5):
	var pts=oval_points(p,r,60,true)
	draw_polyline(pts,c,w,true)

func inset_face(d,p,rad,tint):
	var i=int(d.tile)
	var texture=sheets[i/16]
	var pts=oval_points(p,rad,64)
	var center=(Vector2(i%4,(i/4)%4)+Vector2(.5,.43))/4
	var uv=oval_points(center,Vector2(.45,.45*rad.y/rad.x)/4,64)
	draw_polygon(pts,PackedColorArray([tint]),uv,texture)

func crest_wings(p,team):
	for sign_x in [-1,1]:
		var n=Vector2(sign_x,1)
		var pts=[Vector2(27,-21)*n,Vector2(49,-18)*n,Vector2(67,-26)*n,Vector2(60,-6)*n,Vector2(44,8)*n,Vector2(22,7)*n]
		metal_shape(p,pts,Color("633710"),Color("2b160b"),4)
		metal_shape(p,pts,Color("784622"),Color("ecbd77"),1.7)
		draw_colored_polygon(PackedVector2Array([p+pts[1],p+pts[2],p+pts[3]]),Color("ffe097"))
		draw_polyline(PackedVector2Array([p+Vector2(42,-9)*n,p+Vector2(52,-10)*n,p+Vector2(62,-19)*n]),team,3.5,true)

func portrait_base(d,p,hero,team):
	var rim=Color("ffce70") if hero else Color("c8d8e0")
	var rad=Vector2(46,29) if hero else Vector2(39,26)
	if hero:crest_wings(p,team)
	oval_stroke(p,rad+Vector2(9,6),Color("281f22"),2.2)
	oval_stroke(p,rad+Vector2(7,5),rim.darkened(.44),2.3)
	oval_stroke(p,rad+Vector2(8,5),rim,1.8)
	ellipse(p,rad+Vector2(5,4),team.darkened(.25))
	oval_stroke(p,rad+Vector2(4,3),team,2.3)
	ellipse(p,rad+Vector2(2,1),Color("291809"))
	inset_face(d,p,rad,Color.WHITE)
	oval_stroke(p,rad,Color(rim,.9))
	if hero:
		var cap=p+Vector2(0,-28)
		var pts=[Vector2(-21,-9),Vector2(-9,-4),Vector2(0,-13),Vector2(9,-4),Vector2(21,-9),Vector2(15,2),Vector2(0,5),Vector2(-15,2)]
		metal_shape(cap,pts,Color("452409"),Color("261708"),3)
		metal_shape(cap,pts,Color("c18131"),Color("ffe3a0"),1.6)
		gem(cap-Vector2(0,3),7,team)
	else:
		for sign_x in [-1,1]:
			var bolt=p+Vector2(34*sign_x,-16)
			draw_circle(bolt,4,Color("1e2c35"))
			draw_circle(bolt,2.3,rim)

func fort_base(d,p,team):
	var pts=[Vector2(-50,25),Vector2(-50,-34),Vector2(-35,-34),Vector2(-35,-28),Vector2(-22,-28),Vector2(-22,-34),Vector2(-8,-34),Vector2(-8,-28),Vector2(8,-28),Vector2(8,-34),Vector2(22,-34),Vector2(22,-28),Vector2(35,-28),Vector2(35,-34),Vector2(50,-34),Vector2(50,25),Vector2(43,32),Vector2(-43,32)]
	metal_shape(p+Vector2(0,3),pts,Color("302016"),Color("180f0a"),4)
	metal_shape(p,pts,Color("775039"),Color("ffcc88"),2)
	panel(Rect2(p-Vector2(45,25),Vector2(90,55)),team,Color("261c11"),3)
	rounded_art(d,Rect2(p-Vector2(41,22),Vector2(82,49)),3)
	for side in [-1,1]:
		for i in 3:
			var q=p+Vector2(50*side,-15+12*i)
			panel(Rect2(q-Vector2(6,6),Vector2(12,12)),Color("886344"),Color("e2b786"),1)
	draw_line(p+Vector2(-37,28),p+Vector2(37,28),team,4,true)

var sanctum=preload("res://ui/sanctum.gd").new()
const SIGILS=["追随移动","亡灵","特殊复活","攻城","远程","标记","受伤强化","亡语","追随强化","反击强化","追伤","追踪移动目标","死亡成长","反伤","范围伤害","免疫强制位移","远程减伤","远程反伤","强化反击","破嘲讽","小范围溅射","阵型辅助","治疗","阻挡移动","远程建筑","范围攻击","治疗建筑","召唤建筑","阻挡弹道","长射程","进阶","建筑协同","机动","区域控制","溅射","亡语协同"]
const GLYPHS="随魂复城箭印怒亡猎反追踪长刺域锚御返击破溅阵愈阻塔爆泉召壁弓阶协迅控焰灵"
func piece_states(p,u,origin,k):
	var j=0
	for word in u.keywords:
		if word in ["嘲讽","圣盾"]:continue
		var n=SIGILS.find(word)
		if n<0:continue
		var at=p+Vector2((-31 if j%2==0 else 31) if j<2 else 0,-23 if j<2 else -15+21*(j-2))
		var c=Color.from_hsv(fmod(.53+n*.618,1),.47,.89)
		sanctum.socket(origin+at*k,12*k,c)
		var verts=[]
		var sides=4+n%6
		for i in sides:verts.append(Vector2.from_angle(TAU*i/sides-PI/2+n/6*.09)*11)
		metal_shape(at+Vector2.DOWN*1.5,verts,INK,Color("22151a"),2.5)
		metal_shape(at,verts,c.darkened(.69),c,1.35)
		label_at(GLYPHS[n],at,12,PAPER,body,1)
		sanctum.tips.append([origin+at*k,word,u.name,defs.get(u.get("defId",""),{}).get("effect_text","")])
		j+=1
	if "嘲讽" in u.keywords:
		var q=p+Vector2(-50,-15)
		sanctum.socket(origin+q*k,16*k,BRONZE)
		draw_circle(q,14,Color("150e0af5"))
		shield_outline(q+Vector2.DOWN*2,1.16,Color("714020"))
		shield_outline(q,1.14,Color("ffce79"))
		label_at("!",q,17,GOLD,latin,1)
		sanctum.tips.append([origin+q*k,"嘲讽 · 普通攻击优先选择",u.name])
	if u.divine:
		oval_stroke(p,Vector2(62,35),Color("ffcc4744"),6)
		oval_stroke(p,Vector2(61,35),Color("fff69f"),2)
		var q=p+Vector2(50,-15)
		sanctum.socket(origin+q*k,16*k,GOLD)
		draw_circle(q,14,Color("241905"))
		ring(q,12,Color("fff3a0"),2)
		gem(q,9,Color("ffe786"))
		sanctum.tips.append([origin+q*k,"圣盾 · 抵挡一次伤害",u.name])
		for i in 5:
			draw_circle(Vector2.from_angle(sanctum.clock*.7+i*1.257)*Vector2(61,35),1.7,Color("fff4bd"))
	if not u.marks.is_empty():gem(p+Vector2(66,3),8,RED)
	if u.get("equipment",[]).size():
		var q=p+Vector2(-65,4)
		draw_circle(q,9,INK)
		draw_line(q+Vector2(-4,5),q+Vector2(5,-5),TRIM.equipment,3,true)
		draw_line(q+Vector2(-5,0),q+Vector2(0,5),TRIM.equipment,2,true)

func piece_art(u,d,p,k,active,targetable):
	draw_set_transform(p,0,Vector2.ONE*k)
	var zero=Vector2.ZERO
	var team=Color("55b9cf") if u.owner==s.player else Color("c65f62")
	for i in 4:ellipse(Vector2(2,27),Vector2(57-i*4,15-i*2),Color("0603051a"))
	if active or targetable:
		var color=Color("fff299") if active else RED
		oval_stroke(zero,Vector2(67,36),Color(color,.30),8)
		oval_stroke(zero,Vector2(68,36),color,2.2)
	
	match u.type:
		"hero":portrait_base(d,zero,true,team)
		"building":fort_base(d,zero,team)
		_:portrait_base(d,zero,false,team)
	piece_states(zero,u,p,k)
	var x=46 if u.type!="minion" else 40
	badge(Vector2(-x,17),16,maxi(0,int(u.attack+u.buff)),Color("b47416"))
	badge(Vector2(x,17),16,u.health,Color("be2035"))
	if active or targetable:
		var c=Color("fff7a3") if active else RED
		for side in [-1,1]:
			var q=Vector2(side*(72+sin(time*5)*2),0)
			draw_colored_polygon(PackedVector2Array([q+Vector2(side*10,-9),q+Vector2(side*10,9),q]),c)
	if u.get("evolved",false):gem(Vector2(0,27),8,GOLD)
	draw_set_transform(Vector2.ZERO)
