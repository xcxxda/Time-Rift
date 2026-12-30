extends RefCounted

const GOLD=Color("ffdb85")
const FIRE=Color("ff864b")
const ICE=Color("76e8ff")
const HEAL=Color("6effae")
const MAGIC=Color("c9a0ff")
const WHITE=Color.WHITE

func crystal(ui,u,p):
	if u.health>=u.maxHealth:return
	var paths=[[-9,-21,-2,-10,-6,-3,5,4,2,13],[11,-17,5,-12,8,-7,-6,-3],[-14,6,-8,2,5,4,11,10]]
	for i in ceili(3.0*(1.0-u.health/u.maxHealth)):
		var pts=PackedVector2Array()
		for j in range(0,paths[i].size(),2):
			pts.append(p+Vector2(paths[i][j],paths[i][j+1]-5))
		ui.draw_polyline(pts,Color("15122f"),3,true)
		ui.draw_polyline(pts,Color("ffebcb"),1,true)

func burst(ui,p,t,c,n):
	if t>=1:return
	var a=1-t
	ui.draw_circle(p,32*a,Color(WHITE,.57*a))
	ui.ring(p,9+48*sqrt(t),Color(c,.85*a),1+3*a)
	if ui.combat.reduced:return
	n=clampi(roundi(n*ui.feel.v.particles/12.0),0,36)
	for j in n:
		var ray=Vector2.from_angle(TAU*j/n+.33)
		var r=27+(j*7)%32
		ui.draw_line(p+ray*(6+r*t),p+ray*(r+19*t),Color(c,a),1+j%3,true)

func projectile(ui,f,p):
	var a=ui.cell_center(f.pos)
	var z=clampf((f.age-.07)/(f.hit-.07),0,1)
	var c=MAGIC if f.style=="orb" else (GOLD if f.style=="line" else ICE)
	var dir=a.direction_to(p)
	var normal=dir.orthogonal()
	var q=a.lerp(p,z)
	if f.age<.07:
		ui.ring(a,39-18*f.age/.07,Color(c,.75),2)
		return
	if z>=1:return
	var tail=q-dir*minf(86,q.distance_to(a))
	if f.style=="beam":tail=a
	for i in 5:
		ui.draw_line(tail,q,Color(c,.075+i*.04),15-i*3,true)
	ui.draw_line(tail,q,WHITE,1.7,true)
	if f.style=="line":
		ui.draw_colored_polygon(PackedVector2Array([q+dir*7,q-dir*14+normal*6,q-dir*10,q-dir*14-normal*6]),GOLD)
		for sign_y in [-1,1]:ui.draw_line(tail,tail+normal*sign_y*6-dir*11,GOLD,2,true)
	elif f.style=="beam":
		ui.gem(q,10,ICE)
		ui.draw_circle(q,4,WHITE)
	else:
		for i in 5:ui.draw_circle(q,19-3*i,Color(c,.09+i*.04))
		ui.draw_circle(q,5,WHITE)

func break_piece(ui,f,p,t):
	var u=f.event.before
	var hero=u.type=="hero"
	var tint=GOLD if hero else (ICE if u.owner==0 else FIRE)
	var d=ui.definition(u)
	var fade=1-smoothstep(.25,1,t)
	if hero:
		ui.oval_stroke(p,Vector2(67,35)*(1+t),Color(GOLD,fade),3)
		ui.draw_line(p,p-Vector2(0,135*t),Color(GOLD,.5*fade),9*fade+1,true)
	if ui.combat.reduced:
		ui.inset_face(d,p,Vector2(40,29),Color(1,1,1,fade))
		return
	# UV-mapped fragments retain the actual unit portrait until they disperse.
	var tile=int(d.tile)
	var center=(Vector2(tile%4,(tile/4)%4)+Vector2(.5,.43))/4
	for i in 12:
		var n=Vector2.from_angle(i*TAU/12)
		var m=n.rotated(TAU/12)
		var fly=(n+m)*(.5*t*(26+i%4*9))+Vector2(0,55*t*t-21*t)
		var pts=PackedVector2Array()
		var uv=PackedVector2Array()
		for v in [Vector2.ZERO,n,m]:
			pts.append(p+fly+v.rotated(t*(i%3-1))*Vector2(42,29)*(1-.5*t))
			uv.append(center+v*Vector2(.11,.077))
		ui.draw_polygon(pts,PackedColorArray([Color(1,1,1,fade)]),uv,ui.sheets[tile/16])
		ui.draw_line(pts[0],pts[1],Color(tint,fade*.63),1.4,true)

func paint(ui):
	var q=ui.combat
	if q.index<q.timeline.size():
		var next=q.timeline[q.index]
		var left=next.start-q.clock
		if left>0 and left<=next.event.get("lead",0):
			var origin=ui.cell_center(next.pos)
			var target=ui.cell_center(next.event.victim.pos)
			ui.oval_stroke(origin,Vector2(72,39),ui.GOLD,3)
			if left<=ui.feel.v.intent_ms*.001:
				ui.aim_arrow(origin,target,ui.RED)
				ui.oval_stroke(target,Vector2(68,37),ui.RED,3)
	var labels=[]
	for f in q.active:
		var p=ui.cell_center(f.pos)
		var t=f.age/f.length
		var a=1-t
		match f.kind:
			"attack","counter":
				var target=ui.cell_center(f.event.victim.pos)
				if f.style!="melee":projectile(ui,f,target)
				if f.age>=f.hit:burst(ui,target,(f.age-f.hit)/.2,FIRE if f.kind=="counter" else GOLD,int(12*f.force))
				if f.kind=="counter":ui.label_at("反击",p+Vector2(0,-45),17,Color(GOLD,1-t*t),ui.display,1,false)
			"kill":
				ui.label_at("击破",p+Vector2(0,45-18*t),19,Color(GOLD,1-t*t),ui.display,1,false)
			"death":break_piece(ui,f,p,t)
			"deathrattle","cast","teleport","gainShield","revive","summon","equip":
				var c=MAGIC if f.kind in ["deathrattle","cast"] else GOLD
				ui.oval_stroke(p,Vector2(76,37)*(.38+.76*sqrt(t)),Color(c,a),2+2*a)
				if f.kind=="deathrattle":ui.label_at("亡语",p-Vector2(0,42),20,Color(c,1-t*t),ui.display,1,false)
				if f.kind=="cast":burst(ui,p,t,MAGIC,8)
			"evolve":
				for i in 3:
					var r=fmod(t+i/3.0,1)
					ui.oval_stroke(p,Vector2(90,55)*(.45+r),Color(GOLD,(1-r)*sin(PI*t)),3)
				if not q.reduced:
					for j in 14:
						var pos=p+Vector2(sin(j*17)*58,22-fmod(j*35+t*134,126))
						ui.gem(pos,4,Color(GOLD,sin(t*PI)))
				var title="进阶 · "+f.event.name
				var w=ui.display.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x+48
				var c=p-Vector2(0,70)
				c.y=maxf(80,c.y)
				ui.bevel_plate(Rect2(c-Vector2(w/2,21),Vector2(w,42)),Color("181423ef"),GOLD)
				ui.label_at(title,c,21,GOLD,ui.display,1)
			"damage","fatigue","heal","shield":
				var shield=f.kind=="shield"
				var heal=f.kind=="heal"
				var tint=GOLD if shield else (HEAL if heal else Color("ff695e"))
				var u=f.event.after
				var flash=(1-smoothstep(.03,.108+.035*f.force,f.age))*minf(1,f.force)
				if not shield and f.event.before:
					var center=p+Vector2(0,38)
					var left=center-Vector2(39,0)
					var old=f.event.before.health/u.maxHealth
					var hp=u.health/u.maxHealth
					var lag=lerpf(old,hp,smoothstep(.18,.92,t))
					ui.draw_line(left,left+Vector2(78,0),Color("10101a"),7,true)
					ui.draw_line(left,left+Vector2(78*lag,0),GOLD,4,true)
					if hp>0:ui.draw_line(left,left+Vector2(78*hp,0),HEAL if heal else FIRE,4,true)
				if f.event.get("critical",false):burst(ui,p,t,GOLD,22)
				if flash>0:
					var center=p+q.offset(ui,f.id)
					ui.ellipse(center,Vector2(45,31),Color(HEAL if heal else WHITE,flash*(.24 if q.reduced else .72)))
				if shield:
					burst(ui,p,t,GOLD,16)
					for j in 8:
						var start=j*PI/4+t*.3
						ui.draw_arc(p,42+31*t,start,start+.56,12,Color(GOLD,a),4*a+1,true)
				elif u.type=="crystal":
					burst(ui,p,t,FIRE,21)
					# Skip subpixel fragments before float rounding collapses their triangles.
					if u.health<=0 and not q.reduced and a>.085:
						var col=ICE if u.owner==0 else FIRE
						for j in 13:
							var ray=Vector2.from_angle(TAU*j/13)
							var tip=p+ray*(10+sqrt(t)*(38+5*(j%5)))+Vector2(0,70*t*t)
							var axis=ray.rotated(j*1.3+t*4)
							var w=axis.orthogonal()*5*a
							var h=axis*13*a
							ui.draw_colored_polygon(PackedVector2Array([tip-h,tip+w,tip+h,tip-w]),Color(col,a))
							ui.draw_line(tip-h,tip+w,Color(WHITE,a),1.4,true)
				elif not heal and f.event.get("kind") in ["spell","reflect","area"]:burst(ui,p,t,MAGIC,8)
				var text=f.label
				if not shield:text+=(" " if text else "")+("+" if heal else "−")+str(int(f.event.amount))
				var drift=0 if q.reduced else 35*sqrt(t)
				var point=p+Vector2(0,-40-drift-30*(f.lane%3))
				if p.y-75-30*(f.lane%3)<76:
					point=Vector2(p.x+95+f.lane*48,76+10*(1-t))
				var pop=0 if q.reduced else .28*sin(PI*minf(1,f.age/.14))
				var size_px=roundi(ui.feel.v.digits*(.76 if f.label else .92)*(.8+.2*f.force+pop))
				var width=ui.display.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x+16
				var box=Rect2(point-Vector2(width/2,size_px*.57),Vector2(width,size_px*1.14))
				for attempt in labels.size():
					if not labels.any(func(other):return other.intersects(box)):break
					box.position.y+=box.size.y+2
				labels.append(box)
				var opacity=1-smoothstep(.61,1,t)
				ui.panel(box,Color("0e0c18",.74*opacity),Color(tint,.5*opacity),8)
				ui.label_at(text,box.get_center(),size_px,Color(tint,opacity),ui.display,1,false)
