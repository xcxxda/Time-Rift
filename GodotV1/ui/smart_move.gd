extends RefCounted
# Only choose endpoints in the engine's route table. No gameplay state here.
var last=null
var corrected=false
var angle=0.0
var started=0.0
var last_mouse=Vector2.ZERO
var feedback=[]
var history=[]
var force=false

func active(ui):
	return ui.dragging and ui.press.get("origin")=="move"

func reset():
	feedback.clear()
	history.clear()
	last=null
	force=false

func begin(ui):
	last=null
	started=ui.time
	last_mouse=ui.mouse
	angle=0
	feedback.clear()

func tick(ui,dt):
	if not active(ui):return
	var k=1-exp(-dt*ui.feel.v.follow_rate)
	angle=lerpf(angle,clampf((ui.mouse.x-last_mouse.x)/maxf(.01,dt)/900,-1,1)*ui.feel.v.lean,k)
	last_mouse=ui.mouse

func axial(ui,p):
	var side=1 if ui.s.player==0 else -1
	var r=(p.x-ui.center.x)*side/(ui.lane_width*maxf(.3,ui.perspective(p.y)))
	return Vector2((ui.center.y-p.y)*side/ui.row_step-r*.5,r)

func metric(v):
	return Vector2(v.x+.5*v.y,.8660254*v.y)

func hex_norm(v):
	return maxf(absf(v.x+v.y),maxf(absf(v.x),absf(v.y)))

func resolve(ui,p,shift=false):
	corrected=false
	force=shift
	var id=ui.pick.get("id","")
	if not ui.s.moves.has(id) or not ui.units.has(id):return null
	var u=ui.units[id]
	var paths=ui.s.moves[id]
	var x=ui.cell_at(p)
	if ui.same(x,u.pos):last=null;return null
	if ui.hit(p):last=null;return null
	if x!=null:
		var target=ui.occupant(x)
		if target and not shift:
			last=null
			return x if target.owner!=u.owner else null
		if paths.has(ui.key(x)):
			last=x
			return x
		if target:return null
	elif not Rect2(150,54,1300,670).has_point(p):
		last=null
		return null
	if not ui.feel.v.snap_move:return null
	var goal=axial(ui,p)
	var origin=Vector2(u.pos[0],u.pos[1])
	var delta=metric(goal-origin)
	if delta.length()<.5:return null
	var best=INF
	var cell=null
	for path in paths.values():
		if not path:continue
		var end=path.back()
		if ui.occupant(end):continue
		var q=Vector2(end[0],end[1])
		var step=metric(q-origin)
		var dot=step.normalized().dot(delta.normalized())
		if dot<.32 or hex_norm(goal-q)>hex_norm(goal-origin)+.01:continue
		var score=hex_norm(goal-q)+.85*(1-dot)+.18*ui.cell_center(end).distance_to(p)/ui.lane_width+.04*path.size()
		if ui.same(end,last):score-=ui.feel.v.sticky
		if score<best-.00001:
			best=score
			cell=end
	last=cell
	corrected=cell!=null
	return cell

func play(ui,unit,x,success):
	var dest=ui.cell_center(x)
	var start=dest+Vector2.UP*ui.feel.v.lift_px
	if not success:
		start=ui.cell_center(last) if last!=null else ui.mouse
		dest=ui.press.start
	if success:ui.sound.play("land",.65)
	if not ui.combat.reduced:
		feedback.append({"u":unit,"from":start,"dest":dest,"success":success,"time":ui.time})
	last=null

func animate(ui):
	for i in range(feedback.size()-1,-1,-1):
		var f=feedback[i]
		var t=1000*(ui.time-f.time)/(ui.feel.v.land_ms if f.success else ui.feel.v.back_ms)
		if t>=1:
			feedback.remove_at(i)
			continue
		var p=f.from.lerp(f.dest,1-pow(1-t,3))
		if f.success:ui.oval_stroke(f.dest,Vector2(48,24)*(1+.5*t),Color(ui.AZURE,1-t),2)
		ui.draw_set_transform(p,0,Vector2(1,1-.09*sin(PI*t)))
		ui.ghost(ui.live_card(f.u),Vector2.ZERO,f.success)
		ui.draw_set_transform(Vector2.ZERO)

func preview(ui,source,x):
	var a=ui.cell_center(source.pos)
	var v=ui.feel.v
	ui.oval_stroke(a,Vector2(61,32),Color(ui.AZURE,.85),2)
	if x==null:
		if not ui.same(source.pos,ui.cell_at(ui.mouse)):
			ui.panel(Rect2(22,572,224,52),Color("091629f5"),ui.RED,8)
			ui.label_at("此处无法移动 · 松开取消",Vector2(134,598),16,ui.PAPER,ui.body,1)
		return
	var b=ui.cell_center(x)
	var t=ui.occupant(x)
	if t and not force:
		ui.aim_arrow(a,b,ui.RED)
		ui.label_at("追随 · "+t.name,Vector2(134,598),16,ui.GOLD,ui.body,1)
		return
	var path=ui.s.moves[source.id].get(ui.key(x),[])
	if not path:return
	for step in path:
		var end=ui.cell_center(step)
		ui.draw_line(a,end,Color(ui.AZURE,v.trail*.52),9,true)
		ui.draw_line(a,end,ui.AZURE,3,true)
		var dir=a.direction_to(end)
		var mid=a.lerp(end,.48+.13*sin(ui.time*6) if v.path_fx and not ui.combat.reduced else .5)
		ui.draw_polyline(PackedVector2Array([mid-dir*8+dir.orthogonal()*6,mid,mid-dir*8-dir.orthogonal()*6]),ui.PAPER,3,true)
		a=end
	if corrected:ui.draw_dashed_line(b,ui.mouse,Color(ui.PAPER,v.tether),2,7)
	var pts=ui.ground_hex(x)
	ui.draw_colored_polygon(pts.slice(0,6),Color(ui.AZURE,.24))
	ui.draw_polyline(pts,ui.GOLD,3,true)
	var lift=0.0 if ui.combat.reduced else smoothstep(0,.1,ui.time-started)
	ui.ellipse(b+Vector2.DOWN*10,Vector2(47,23),Color(0,0,0,.35))
	ui.draw_set_transform(b-Vector2.DOWN*v.lift_px*lift,deg_to_rad(angle)*lift,Vector2.ONE*lerpf(1,v.piece_zoom,lift))
	ui.ghost(ui.live_card(source),Vector2.ZERO)
	ui.draw_set_transform(Vector2.ZERO)
	var limit=source.move+source.get("moveBonus",0)-source.get("slow",0)
	var text="预定 %d/%d   ·   剩余 %d"%[path.size(),limit,limit-path.size()]
	var status="预计落点 · 争格后可能调整"
	if corrected:status="已达到最大移动距离" if limit==path.size() else "已吸附最近可达格"
	ui.panel(Rect2(22,572,224,72),Color("091629f5"),ui.AZURE,10)
	ui.label_at(text,Vector2(134,594),17,ui.PAPER,ui.body,1)
	ui.label_at(status,Vector2(134,622),15,ui.AZURE,ui.body,1)
