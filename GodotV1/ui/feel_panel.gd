extends RefCounted

const AREA=Rect2(38,37,603,824)
const PREVIEW=Rect2(682,185,846,531)
const ACTIONS=["轻快","均衡","厚重","默认","保存"]
const DEMOS=["拿牌","释放","命中","破盾","暴击","连携"]
var combat_page=false
var page=0
func keys(f):
	var bounds=[[7,21],[0,7],[21,34],[34,42]][page]
	return f.PARAMS.keys().slice(bounds[0],bounds[1])

var cursor=Vector2.ZERO
var test_age=0.0
var played=false

func adjust(f,k,x):
	var a=f.PARAMS[k]
	f.set_value(k,lerpf(a[1],a[2],clampf((x-251)/286,0,1)))
	f.status="实时预览"

func start(ui,i):
	ui.feel.demo=DEMOS[i]
	ui.feel.springs.erase("preview")
	test_age=0.0
	played=false
	ui.sound.play(["pickup","play","melee","shield","hit","combo"][i],1.1,3 if i==5 else 0)

func tick(ui,delta):
	test_age+=delta
	var f=ui.feel
	if not played and test_age>.17 and f.demo in ["释放","命中","暴击"]:
		played=true
		ui.sound.play("land" if f.demo=="释放" else "hit",1.5 if f.demo=="暴击" else 1)

func input(ui,e):
	var f=ui.feel
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_F8 or (e.keycode==KEY_ESCAPE and f.debug_open):
			f.debug_open=not f.debug_open
			f.slider=""
			ui.buffered={}
			if ui.press:ui.cancel_drag()
			if f.debug_open:start(ui,0)
			return true
	if not f.debug_open:return false
	if e is InputEventMouseMotion or e is InputEventMouseButton:cursor=e.position
	if e is InputEventMouseMotion and f.slider!="":adjust(f,f.slider,cursor.x)
	if not e is InputEventMouseButton or e.button_index!=MOUSE_BUTTON_LEFT:return true
	if not e.pressed:
		f.slider=""
		return true
	if Rect2(380,53,174,41).has_point(cursor):page=(page+1)%4;combat_page=page==1;return true
	if Rect2(572,49,57,48).has_point(cursor):f.debug_open=false
	for i in 5:
		if Rect2(61+111*i,116,103,40).has_point(cursor):
			if i==4:f.save()
			else:
				f.preset(i if i<3 else 1)
				start(ui,0)
	for i in keys(f).size():
		if Rect2(234,170+i*44,317,40).has_point(cursor):
			f.slider=keys(f)[i]
			if page==3 and i>=3:
				f.set_value(f.slider,1-f.v[f.slider])
				f.slider=""
				return true
			adjust(f,f.slider,cursor.x)
			start(ui,0 if i<6 else (1 if i<8 else (5 if i==12 else 2)))
	for i in DEMOS.size():
		if Rect2(712+i*132,642,120,47).has_point(cursor):start(ui,i)
	return true

func chip(ui,r,text,on):
	var hover=r.has_point(cursor)
	ui.panel(r,Color("3b3023") if on else Color("16263a"),ui.GOLD if on or hover else ui.BRONZE,7)
	ui.label_at(text,r.get_center(),17,ui.GOLD if on else ui.PAPER,ui.body,1,false)

func paint(ui):
	var f=ui.feel
	ui.draw_rect(ui.SCREEN,Color("030712ac"))
	ui.bevel_plate(AREA,Color("0c1727fc"),ui.GOLD,18)
	ui.label_at("GAME FEEL   /   手感调试",Vector2(65,76),25,ui.GOLD,ui.display)
	chip(ui,Rect2(380,53,174,41),["战斗顺序参数","移动交互","移动与开关","手感参数"][page],page>0)
	chip(ui,Rect2(572,53,48,41),"×",false)
	for i in 5:chip(ui,Rect2(61+111*i,116,103,40),ACTIONS[i],f.status==ACTIONS[i])
	for i in keys(f).size():
		var k=keys(f)[i]
		var a=f.PARAMS[k]
		var y=190+i*44
		ui.label_at(a[0],Vector2(67,y),17,ui.PAPER)
		if page==3 and i>=3:
			chip(ui,Rect2(251,y-18,282,36),"开启" if f.v[k] else "关闭",f.v[k]>0)
			continue
		var x=lerpf(251,537,inverse_lerp(a[1],a[2],f.v[k]))
		ui.draw_line(Vector2(251,y),Vector2(537,y),Color("354459"),4)
		ui.draw_line(Vector2(251,y),Vector2(x,y),ui.AZURE,4)
		ui.gem(Vector2(x,y),10 if f.slider==k else 7,ui.GOLD)
		ui.label_at(str(snappedf(f.v[k],.01)),Vector2(612,y),17,ui.GOLD,ui.latin,2)
	ui.divider(Vector2(340,795),540)
	ui.label_at("F8  关闭    ·    "+f.status,Vector2(68,826),16,ui.DIM)
	ui.label_at("%d FPS"%Engine.get_frames_per_second(),Vector2(609,826),18,ui.AZURE,ui.latin,2)
	ui.bevel_plate(PREVIEW,Color("0c1727f7"),ui.BRONZE,18)
	ui.label_at("独立预览   /   "+f.demo,Vector2(720,229),21,ui.PAPER,ui.display)
	ui.label_at("不消耗法力，不写入对局",Vector2(1490,229),16,ui.DIM,ui.body,2)
	for i in DEMOS.size():chip(ui,Rect2(712+i*132,642,120,47),DEMOS[i],DEMOS[i]==f.demo)
	var p=Vector2(1100,456)
	var v=f.v
	var d=ui.catalog[0]
	var t=test_age
	var impact=.17+v.stop*.001
	var z=clampf((t-impact)/.33,0,1)
	if f.demo in ["拿牌","释放"]:
		var u=clampf(t*v.play/.22,0,1)
		var lift=f.spring("preview",1.0 if f.demo=="拿牌" else 0.0,ui.get_process_delta_time())
		var angle=deg_to_rad(v.tilt)*sin(t*4)
		if f.demo=="释放":
			p=p.lerp(p+Vector2(196,0),u*u)-Vector2(0,64*sin(PI*u))
			lift=1-u
			if u>=1:ui.fx_renderer.burst(ui,p,z,ui.GOLD,12)
		p.y-=lift*v.height+sin(minf(1,t/.22)*PI)*v.bounce*11
		ui.draw_set_transform(p,angle,Vector2.ONE*(1+(v.zoom-1)*lift))
		var rect=Rect2(-68,-80,136,160)
		ui.panel(rect.grow(3),ui.INK,ui.GOLD,12,18)
		ui.rounded_art(d,rect,10,Color.WHITE,angle*1.45,-.08)
		ui.fade(Rect2(-68,12,136,68),Color("0a101800"),ui.INK)
		ui.label_at(d.name.split("·")[-1],Vector2(0,53),17,ui.PAPER,ui.display,1)
		ui.draw_set_transform(Vector2.ZERO)
	else:
		var strength=1.6 if f.demo=="暴击" else 1.0
		var kick=Vector2(sin(t*99)*8*v.shake*strength*(1-z),0) if t>.17 else Vector2.ZERO
		ui.inset_face(d,p+kick,Vector2(58,45),Color.WHITE)
		ui.oval_stroke(p+kick,Vector2(60,47),ui.GOLD,2)
		if t>.17:
			var color=ui.GOLD if f.demo in ["破盾","连携"] else ui.RED
			ui.fx_renderer.burst(ui,p,z,color,int(13*strength))
			var text={"破盾":"破盾","暴击":"暴击  −12","连携":"连携  × 4"}.get(f.demo,"−5")
			ui.label_at(text,p-Vector2(0,76+z*25),int(v.digits*(1+.2*sin(z*PI)*v.combo)),color,ui.display,1)
