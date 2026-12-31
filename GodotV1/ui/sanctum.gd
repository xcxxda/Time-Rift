extends SubViewport
# World units are metres. UI stays in the original 1600 x 900 design space.
const SIZE=Vector2(1600,900)
var cam=Camera3D.new()
var sun=DirectionalLight3D.new()
var cache={}
var built=false
var low=false
var clock=0.0
var bronze
var gold
var rock
var iron
var pools=[]
var cores=[]
var props=[]

var hover={}
var pulses={}
var tips=[]
var index=0

func setup():
	size=Vector2i(SIZE)
	own_world_3d=true
	transparent_bg=true
	render_target_update_mode=SubViewport.UPDATE_DISABLED
	msaa_3d=Viewport.MSAA_2X
	add_child(cam)
	cam.position=Vector3(0,22,29)
	cam.look_at(Vector3.ZERO)
	cam.fov=14.1
	cam.far=90
	cam.current=true
	var env=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("e7e1fc")
	env.ambient_light_energy=.64
	env.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	cam.environment=env
	add_child(sun)
	sun.rotation_degrees=Vector3(-42,-49,0)
	sun.light_color=Color("ffddb1")
	sun.light_energy=1.35
	sun.shadow_enabled=true
	sun.shadow_opacity=.65
	sun.directional_shadow_max_distance=55
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	bronze=mat("915b35",.53)
	gold=mat("ffc676",.47)
	rock=mat("645358",.08)
	iron=mat("354055",.45)

func at(p,h=0.0):
	var q=cam.project_ray_origin(p)
	var d=cam.project_ray_normal(p)
	return q+d*((h-q.y)/d.y)

func project(p):
	return cam.unproject_position(at(p))

func mat(code,metal=0.0,shine=0.0):
	var id=str(code,"/",metal,"/",shine)
	if cache.has(id):return cache[id]
	var m=StandardMaterial3D.new()
	m.albedo_color=Color(code)
	m.metallic=metal
	m.roughness=.68-.52*metal
	if shine:
		m.emission_enabled=true
		m.emission=Color(code)
		m.emission_energy_multiplier=shine
	cache[id]=m
	return m

func instance(parent,mesh,m,pos):
	var body=MeshInstance3D.new()
	body.mesh=mesh
	body.material_override=m
	parent.add_child(body)
	body.position=pos
	return body

func shape(parent,pos,dimensions,m,kind="box",ratio=1.0,sides=12):
	var id=str(kind,"/",ratio,"/",sides)
	if not cache.has(id):
		var mesh
		match kind:
			"box":mesh=BoxMesh.new()
			"ring":
				mesh=TorusMesh.new()
				mesh.outer_radius=1
				mesh.inner_radius=ratio
				mesh.rings=40
				mesh.ring_segments=8
			"ball":
				mesh=SphereMesh.new()
				mesh.radial_segments=sides
				mesh.rings=6
			_:
				mesh=CylinderMesh.new()
				mesh.radial_segments=sides
				mesh.height=1
				mesh.bottom_radius=1
				mesh.top_radius=ratio
		cache[id]=mesh
	var body=instance(parent,cache[id],m,pos)
	body.scale=dimensions
	return body

func tri(st,a,b,c,uv=[]):
	var normal=(c-a).cross(b-a).normalized()
	if normal.y<0:normal=-normal
	for i in 3:
		st.set_normal(normal)
		if uv:st.set_uv(uv[i]/SIZE)
		st.add_vertex([a,b,c][i])

func floor_mesh(ui):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in ui.s.cells:
		var pts=ui.ground_hex(x)
		var center=ui.cell_center(x)
		var h=.003*sin(13*x[0]+x[1]*7)
		for i in 6:
			var a=pts[i]
			var b=pts[i+1]
			var c=a.lerp(center,.005)
			var d=b.lerp(center,.005)
			tri(st,at(center,h),at(c,h),at(d,h),[center,c,d])
			for level in 2:
				var top=h if level==0 else -.008
				var bottom=-.008 if level==0 else -.14
				var u=c if level==0 else a
				var v=d if level==0 else b
				tri(st,at(u,top),at(v,top),at(a)+Vector3.UP*bottom,[u,v,a])
				tri(st,at(v,top),at(b)+Vector3.UP*bottom,at(a)+Vector3.UP*bottom,[v,b,a])
	var m=StandardMaterial3D.new()
	m.albedo_texture=ui.arena
	m.albedo_color=Color("c4bdca")
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	m.roughness=.85
	instance(self,st.commit(),m,Vector3.ZERO)
	make_sockets()
	init_tokens()
	make_core(0)
	make_core(1)
	guardians(ui.arena)
	decor(patina(ui.arena))
	built=true

func sync(ui):
	if not built:floor_mesh(ui)
	render_target_update_mode=SubViewport.UPDATE_ALWAYS
	low=ui.low_quality
	sun.shadow_enabled=not low
	var scale_factor=.68 if low else 1.0
	if scaling_3d_scale!=scale_factor:scaling_3d_scale=scale_factor
	index=0
	socket_count=0
	tips.clear()
	ui.draw_texture_rect(get_texture(),ui.SCREEN,false)

# Reusable static geometry, one surface per material per token.
var tokens={}
func bake(root):
	var out=ArrayMesh.new()
	var batch={}
	for part in root.get_children():
		var m=part.material_override
		if not batch.has(m):
			batch[m]=SurfaceTool.new()
		batch[m].append_from(part.mesh,0,part.transform)
	for m in batch:
		batch[m].set_material(m)
		batch[m].commit(out)
	root.free()
	return out

func token_mesh(kind):
	var r=Node3D.new()
	var hero=kind=="hero"
	var rim=gold if hero else mat("d2c9bc",.63)
	if kind=="building":
		for j in 3:
			shape(r,Vector3(0,-.1+.04*j,0),Vector3(1.24-.04*j,.055,1.03-.04*j),[iron,bronze,rock][j])
		for sign_x in [-1,1]:
			var x=sign_x*.505
			shape(r,Vector3(x,0,0),Vector3(.093,.09,.87),mat("ac9176"),"column",.88,8)
			for end in [-1,1]:
				shape(r,Vector3(x,.04,end*.43),Vector3(.205,.12,.12),gold)
				shape(r,Vector3(x,.04,end*.35),Vector3(.18,.13,.05),bronze)
	else:
		var w=.62 if hero else .535
		shape(r,Vector3(0,-.08,0),Vector3(w,.14,.595),iron,"column",.96,32)
		shape(r,Vector3.ZERO,Vector3(w,.64,.59),rim,"ring",.86)
		shape(r,Vector3(0,-.053,0),Vector3(w+.012,.61,.61),bronze,"ring",.93)
		for j in 12 if hero else 8:
			var a=j*TAU/(12 if hero else 8)
			shape(r,Vector3((w-.035)*cos(a),.038,.547*sin(a)),Vector3(.066,.054,.058),rim,"ball",1,6)
	return bake(r)

func init_tokens():
	for kind in ["hero","minion","building"]:tokens[kind]=token_mesh(kind)
	for i in 59:
		var model=MeshInstance3D.new()
		add_child(model)
		model.hide()
		pools.append(model)

func mount(p,k,kind,on):
	if index>=pools.size():return
	var model=pools[index]
	index+=1
	if model.mesh!=tokens[kind]:model.mesh=tokens[kind]
	var height=.18+(.055 if on else 0.0)
	model.position=at(p,height)
	model.scale=Vector3.ONE*k*100*model.position.distance_to(at(p+Vector2.RIGHT,height))
	model.visible=true

func finish():
	sockets.visible_instance_count=socket_count
	for j in range(index,pools.size()):pools[j].visible=false

func crystal_mesh():
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profiles=[Vector2(.001,.46),Vector2(.204,.1),Vector2(.22,.05),Vector2(.196,-.075),Vector2(.001,-.415)]
	for j in 4:
		for i in 7:
			var ring=[]
			for k in [0,1,3,2]:
				var l=j+(k>>1)
				var a=(i+(k%2))*TAU/7+.08*l
				var q=profiles[l]
				ring.append(Vector3(cos(a)*q.x,q.y,sin(a)*q.x))
			for k in [0,2]:
				var a=ring[k]
				var b=ring[(k+1)%4]
				var c=ring[(k+2)%4]
				var normal=(c-a).cross(b-a).normalized()
				if normal.dot(a)<0:normal=-normal
				for v in [a,b,c]:
					st.set_normal(normal)
					st.add_vertex(v)
	return st.commit()

func make_core(side):
	var color=Color("14afff") if side==0 else Color("ff251b")
	var metal=mat("a6cee5",.54) if side==0 else mat("b54c32",.49)
	var base=Node3D.new()
	add_child(base)
	var r=Node3D.new()
	for j in 4:
		shape(r,Vector3(0,.025+j*.038,0),Vector3(.50-j*.029,.06,.50-j*.029),[iron,bronze,metal,iron][j],"column",.97,16)
	shape(r,Vector3(0,.16,0),Vector3.ONE*.37,mat(color,0,1.8),"ring",.947)
	shape(r,Vector3(0,.16,0),Vector3.ONE*.295,gold,"ring",.95)
	for j in 16:
		var a=j*TAU/16
		var t=shape(r,Vector3(cos(a)*.416,.134,sin(a)*.416),Vector3(.109,.072,.045),gold if j%2==0 else bronze)
		t.rotation.y=-a
	instance(base,bake(r),null,Vector3.ZERO)
	var shader=Shader.new()
	shader.code="""shader_type spatial;
render_mode cull_disabled,unshaded;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform vec3 hue : source_color;
uniform float pulse;
uniform float age;
varying vec3 local;
void vertex(){local=VERTEX;}
void fragment(){
 vec3 n=normalize(NORMAL);
 float edge=pow(1.0-abs(dot(n,VIEW)),2.0);
 float gleam=pow(max(dot(reflect(-VIEW,n),normalize(vec3(-.55,.75,.32))),0.0),12.0);
 vec3 refracted=textureLod(screen_tex,SCREEN_UV+n.xy*.012,0.0).rgb;
 float flow=.5+.5*sin(local.y*23.0+local.x*16.0-age*3.5);
 float light=clamp(.38+n.y*.45+n.x*.33+flow*.14,0.,1.);
 ALBEDO=mix(refracted,hue,.76)*(.32+light*1.7)+vec3(.42,.51,.52)*(edge+.85*gleam)+hue*flow*.2+vec3(pulse*.68);
 ALPHA=.78+.2*edge;
}"""
	var shell=ShaderMaterial.new()
	shell.shader=shader
	shell.set_shader_parameter("hue",color)
	var gem=instance(base,crystal_mesh(),shell,Vector3(0,.67,0))
	var heart=instance(gem,gem.mesh,mat(color.lightened(.48),.1,2),Vector3.ZERO)
	heart.scale=Vector3(.52,.77,.52)
	var lamp=OmniLight3D.new()
	base.add_child(lamp)
	lamp.position.y=.47
	lamp.omni_range=1.45
	lamp.light_color=color
	cores.append({"base":base,"gem":gem,"mat":shell,"light":lamp,"hp":-1,"hit":-10.0})

func crystal(ui,u,p):
	var own=u.owner==ui.s.player
	var data=cores[0 if own else 1]
	if data.get("owner",-1)!=u.owner:
		data.owner=u.owner
		data.hp=-1
		data.hit=-10.0
	if u.health<data.hp:data.hit=ui.time
	data.hp=u.health
	var t=ui.time-data.hit
	var hit=maxf(0,1-t/.35)
	# Leave room for the front rank in the currently displayed snapshot.
	var crowded=false
	var actors=ui.combat.board.values() if ui.combat.busy() else ui.s.board
	for actor in actors:
		if actor.type=="crystal":continue
		var diff=ui.cell_center(actor.pos)-p
		if absf(diff.x)<50 and absf(diff.y)<80:
			crowded=true
			break
	var base=p+Vector2(0,(31 if crowded else 25) if own else (33 if crowded else 38))
	zones["base"+str(int(u.owner))]=[base-Vector2(0,6),Vector2(47,24)]
	var scale=at(p).distance_to(at(p+Vector2.RIGHT))*100
	data.base.position=at(base)
	data.base.scale=Vector3.ONE*scale
	data.base.visible=u.health>0
	data.gem.rotation.y=clock*.41+u.owner
	data.gem.scale.y=(.78 if crowded else 1.0) if own else (.76 if crowded else .85)
	data.gem.position.y=((.57 if crowded else .665) if own else .59)+.035*sin(clock*1.95)
	data.gem.position.x=.048*hit*sin(t*122) if not ui.combat.reduced else 0
	data.mat.set_shader_parameter("age",clock)
	data.mat.set_shader_parameter("pulse",hit)
	var flare=energy("base"+str(int(u.owner)),ui)
	data.light.light_energy=.62+.085*sin(clock*2)+hit*2+flare
	data.light.visible=not low
	var c=Color("50dfff") if own else Color("ff493b")
	if not u.health:
		zones.erase("base"+str(int(u.owner)))
		return
	for i in 12:
		var a=i*TAU/12+clock*.14
		var q=base-Vector2(0,11)+Vector2.from_angle(a)*Vector2(32,19)
		ui.draw_line(q-Vector2.from_angle(a-.48)*3,q+Vector2.from_angle(a)*3,Color(c.lightened(.42),.73+flare*.26),1.6,true)
	ui.oval_stroke(base-Vector2(0,11),Vector2(32,19),Color(c,.45+.5*flare),1.8)
	if hit+flare>.01:ui.oval_stroke(base,Vector2(62,31)*(1.65-.65*maxf(hit,flare)),Color(c,maxf(hit,flare)),2)
	for i in (5 if low else 14):
		var z=fmod(i*.618+clock*.41,1)
		var q=base+Vector2(sin(31*i+clock*.7)*(28+12*z),-z*83-6)
		ui.draw_circle(q,1.4,Color(c,sin(z*PI)))
		ui.draw_circle(q,.72,Color.WHITE)

func energy(id,ui):
	return maxf(.52*hover.get(id,0),clampf(1-(ui.time-pulses.get(id,-10.0))/.72,0,1))


const ALTAR=Vector2(800,392)
const FIRES=[Vector2(238,357),Vector2(1357,357)]
const FLAGS=[Vector2(279,91),Vector2(1318,91)]
const SHIELD=Vector2(1484,471)
var zones={"sun":[ALTAR,Vector2(44,28)],"shield":[SHIELD,Vector2(42,48)]}
var buckler

func banner():
	var mesh=PlaneMesh.new()
	mesh.size=Vector2( .85,1.92)
	mesh.orientation=PlaneMesh.FACE_Z
	mesh.subdivide_width=22
	mesh.subdivide_depth=24
	var shader=Shader.new()
	shader.code="""shader_type spatial;
render_mode cull_disabled;
uniform float age;
uniform float gust;
void vertex(){
 float sway=sin(age*1.9+UV.y*4.0);
 VERTEX.z+=.07*sin(UV.x*16.+UV.y*3.+age)+UV.y*(.12+gust*.36)*sway;
 VERTEX.x+=UV.y*(.10+gust*.37)*sin(age*2.5+UV.y*3.);
 VERTEX.y+=pow(UV.y,10.)*(.32*abs(UV.x-.5)+.12*sin(UV.x*19.));
}
void fragment(){
 vec2 p=(UV-vec2(.5,.45))*vec2(1.,2.25);
 float line=abs(abs(p.x)+abs(p.y)*.67-.225);
 float r=length(p);
 float star=abs(sin(atan(p.y,p.x)*4.));
 float trim=min(line,min(abs(abs(p.x)-.445),abs(r-.15)));
 float gold=max(1.-smoothstep(.009,.016,trim),step(star,.25)*step(r,.28));
 ALBEDO=mix(vec3(.265,.016,.019),vec3(.94,.51,.15),gold)*(.75+.24*sin(UV.x*16.+UV.y*3.+age));
 METALLIC=gold*.43;
 ROUGHNESS=.68;
}"""
	var m=ShaderMaterial.new()
	m.shader=shader
	return instance(self,mesh,m,Vector3.ZERO)

func star(parent,r):
	shape(parent,Vector3.ZERO,Vector3.ONE*r,bronze,"ring",.91)
	shape(parent,Vector3.ZERO,Vector3.ONE*r*.48,gold,"ring",.93)
	for j in 8:
		var a=j*PI/4
		var n=Vector3(cos(a),0,sin(a))
		var length=r*(1.24 if j%2==0 else .88)
		var point=shape(parent,n*length*.5,Vector3(.15*r,length,.075*r),gold if j%2==0 else bronze,"column",0,4)
		point.basis=Basis(Vector3.UP,-a)*Basis(Vector3.BACK,-PI/2)*Basis.from_scale(point.scale)
	shape(parent,Vector3(0,.025,0),Vector3(.44,.09,.44)*r,bronze,"ball")

func decor(stone):
	for code in ["506034","8b813d","3a4734"]:leaves(code)
	var r=Node3D.new()
	star(r,.59)
	instance(self,bake(r),null,at(ALTAR,.013)).cast_shadow=0
	r=Node3D.new()
	shape(r,Vector3.DOWN*.066,Vector3(.41,.08,.46),iron,"column",.97,32)
	shape(r,Vector3.UP*.04,Vector3(.42,.34,.47),bronze,"ring",.88)
	star(r,.31)
	buckler=instance(self,bake(r),null,at(SHIELD,.28))
	for i in 2:
		var side=1-2*i
		var flag=banner()
		flag.position=at(FLAGS[i],1.53)
		flag.rotation.z=.24*side
		zones["flag"+str(i)]=[FLAGS[i],Vector2(44,79)]
		zones["fire"+str(i)]=[FIRES[i],Vector2(35,46)]
		r=Node3D.new()
		for j in 5:
			var w=[.32,.27,.216,.26,.32][j]
			shape(r,Vector3.UP*[.03,.16,1.0,1.84,1.94][j],Vector3(w,1.62 if j==2 else .11,w),stone if j%2==0 else bronze,"column",.86 if j==2 else 1,12)
		for j in 12:
			var a=j*TAU/12
			shape(r,Vector3(cos(a)*.19,1,sin(a)*.19),Vector3(.047,1.56,.047),stone,"column",.73,6)
		instance(self,bake(r),null,at(Vector2(800-580*side,224)))
		r=Node3D.new()
		for j in 21:
			var p=Vector3(sin(j*48)*.46,0,cos(j*13)*.42)
			shape(r,p,Vector3(.135,.12,.14),stone,"column",.6,5).rotation.z=sin(j)*.64
			shape(r,p+Vector3.UP*.16,Vector3(.064,.17,.034),foliage[j%3],"ball").rotation.z=sin(j*2)*1.23
		instance(self,bake(r),null,at(Vector2(800-585*side,615)))
		r=Node3D.new()
		shape(r,Vector3.DOWN*.31,Vector3(.21,.25,.21),rock,"column",.86,8)
		shape(r,Vector3.DOWN*.16,Vector3(.14,.23,.14),iron,"column",2,12)
		for h in [-.10,.035]:shape(r,Vector3.UP*h,Vector3.ONE*.315,bronze,"ring",.87)
		for j in 10:
			var a=j*TAU/10
			shape(r,Vector3(.28*cos(a),-.045,.28*sin(a)),Vector3(.025,.34,.025),iron,"column",.4,6)
		instance(self,bake(r),null,at(FIRES[i],.51))
		var fire=Node3D.new()
		add_child(fire)
		fire.position=at(FIRES[i],.51)
		for j in 9:
			var p=Vector3(.14*cos(j*2.4),.055,.14*sin(j*2.4))
			shape(fire,p,Vector3(.093,.34,.09),mat("ff7614" if j%2 else "ffcc57",0,2),"column",0,6)
		var light=OmniLight3D.new()
		add_child(light)
		light.position=fire.position+Vector3.UP*.21
		light.light_color=Color("ff781f")
		light.omni_range=2.1
		props.append([flag,fire,light])

func target(ui,p):
	if ui.modal or ui.pick or ui.press or ui.dragging or ui.combat.busy() or ui.s.result or ui.s.get("pending") or ui.hit(p):return ""
	for id in zones:
		var z=zones[id]
		if ((p-z[0])/z[1]).length_squared()>1:continue
		var x=ui.cell_at(p)
		if x!=null:
			var u=ui.occupant(x)
			if u and (not id.begins_with("base") or u.type!="crystal"):return ""
			if ui.planned_at(x) or ui.legal(x,u):return ""
			for a in ui.actions:
				if ui.same(a.get("pos"),x):return ""
		return id
	return ""

func interact(ui,p):
	var id=target(ui,p)
	if id=="":return false
	pulses[id]=ui.time
	ui.sound.play("gear" if id=="shield" else "spell" if id=="sun" else "relic" if id.begins_with("base") else "draw" if id.begins_with("flag") else "fort")
	return true

func ambient(ui):
	sun.light_energy=1.34+.045*sin(clock*.48)
	for m in foliage:m.set_shader_parameter("age",clock)
	for j in 5:
		var phase=fmod(clock*.116+j*.378,1.)
		var q=Vector2(800+(1 if j%2 else -1)*(609+33*sin(phase*9+j)),174+434*phase)
		ui.draw_line(q,q+Vector2.from_angle(phase*21)*7,Color(.88,.58,.23,.76*sin(phase*PI)),2.8,true)
		ui.ellipse(Vector2(51+j*14+23*sin(clock*.27+j),97+j*11),Vector2(77,21),Color(.83,.9,1,.044+.018*sin(clock*.37+j)))
	var focused=target(ui,ui.mouse)
	for id in zones:
		hover[id]=move_toward(hover.get(id,0.0),1.0 if id==focused else 0.0,ui.get_process_delta_time()*6)
	for i in 2:
		var obj=props[i]
		var gust=energy("flag"+str(i),ui)
		obj[0].material_override.set_shader_parameter("age",clock+i*4+gust*3+.38*sin(clock*.76+i))
		obj[0].material_override.set_shader_parameter("gust",gust)
		var pos=FIRES[i]
		var power=energy("fire"+str(i),ui)
		var height=1+.13*sin(clock*8+i)+.07*sin(clock*13.7+i*4)+power*1.5
		obj[1].scale.y=height
		for j in 9:
			var flame=obj[1].get_child(j)
			flame.scale.y=.38+sin(clock*9+j*3.4)*.21
			flame.rotation.z=.26*cos(clock*6+j)
		obj[2].visible=not low
		obj[2].light_energy=height*1.48
		for j in 8:ui.draw_circle(pos,59-6*j,Color(1,.36,.042,.047*height))
		for j in (8 if low else 20):
			var t=fmod(j*.713+clock*(.29+j*.014)+power*.72,1.)
			var q=pos+Vector2(sin(j*17+t*5)*(12+power*43)+17*t*t,-t*(85+power*66))
			ui.draw_circle(q,1.55,Color(1,.72,.26,.94*sin(t*PI)))
	var glow=energy("sun",ui)
	var flash=energy("shield",ui)
	buckler.rotation=Vector3(1.02,-.21,flash*.11*sin(ui.time*64))
	if flash>0:ui.draw_arc(SHIELD,39,-2.6+flash,-1.3+flash,32,Color(1,.9,.64,flash),3,true)
	if glow>0:
		for i in 6:ui.oval_stroke(ALTAR,Vector2(63,39)*(.9+.04*i),Color(1,.74,.3,glow*.22),4)
		ui.oval_stroke(ALTAR,Vector2(135,88)*(1.4-glow),Color(1,.87,.58,glow),2)
	for j in (9 if low else 36):
		var t=fmod(j*.347+clock*.051,1.)
		var q=Vector2(240+fmod(j*139.+143*t,1050.),165+fmod(j*79,510)-55*t)
		ui.draw_circle(q,1.28,Color(1,.9,.67,.48*sin(t*PI)))
	for j in 16:
		var t=fmod(j*.43+clock*.64,1.)
		var q=Vector2(43+j*5+9*sin(t*6),100+103*t)
		ui.draw_line(q,q+Vector2(-5,9),Color(.78,.94,1,.22*sin(t*PI)),2,true)

# Sculpt the existing painted griffins as reliefs. Rings converge toward the
# breast, beak, paws and feather ridges, retaining atlas alignment at every height.
func relief(st,center,outline,height):
	var c=Vector2(center.x,center.y)*1.25
	for j in range(0,outline.size(),2):
		var a=Vector2(outline[j],outline[j+1])*1.25
		var b=Vector2(outline[(j+2)%outline.size()],outline[(j+3)%outline.size()])*1.25
		for k in 5:
			var t=k*.2
			var h=.06+height*sqrt(1-pow(1-t,2))
			var g=.06+height*sqrt(1-pow(.8-t,2))
			var u=a.lerp(c,t)
			var v=b.lerp(c,t)
			var w=b.lerp(c,t+.2)
			var z=a.lerp(c,t+.2)
			tri(st,at(u,h),at(v,h),at(w,g),[u,v,w])
			if k<4:tri(st,at(w,g),at(z,g),at(u,h),[w,z,u])

func guardians(paint):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 2:
		var mirrored=i==1
		var shift=Vector2(1267,-46) if mirrored else Vector2.ZERO
		var sign_x=-1 if mirrored else 1
		var parts=[
			[Vector2(49,264),[0,223,77,183,94,195,76,253,97,278,34,313,0,339],.38],
			[Vector2(90,302),[32,325,68,278,110,249,133,254,152,297,134,335,78,351,40,354],.48],
			[Vector2(118,233),[93,252,97,206,125,208,151,218,155,232,139,230,146,258,126,271],.58],
			[Vector2(135,328),[108,298,135,290,145,336,158,348,146,355,123,347],.47]]
		for part in parts:
			var outline=part[1].duplicate()
			for j in range(0,outline.size(),2):
				outline[j]=outline[j]*sign_x+shift.x
				outline[j+1]+=shift.y
			relief(st,part[0]*Vector2(sign_x,1)+shift,outline,part[2])
	var m=StandardMaterial3D.new()
	m.albedo_texture=paint
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	m.emission_enabled=true
	m.emission_texture=paint
	m.emission_operator=BaseMaterial3D.EMISSION_OP_MULTIPLY
	m.emission=Color.WHITE
	m.emission_energy_multiplier=.29
	m.albedo_color=Color("b5afae")
	instance(self,st.commit(),m,Vector3.ZERO)

func patina(paint):
	var m=ShaderMaterial.new()
	m.shader=Shader.new()
	m.shader.code="""shader_type spatial;
uniform sampler2D mural: source_color;
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 vec2 uv=vec2(.32,.6)+fract(world.xy*.52+world.z*.24)*vec2(.15,.11);
 vec3 stone=texture(mural,uv).rgb;
 ALBEDO=mix(stone,texture(mural,SCREEN_UV).rgb,.68)*.65;
 ROUGHNESS=.82;
}"""
	m.set_shader_parameter("mural",paint)
	return m

# Batched metal sockets underneath the screen-space glyphs.
var sockets=MultiMesh.new()
var socket_count=0
func make_sockets():
	var mesh=CylinderMesh.new()
	mesh.radial_segments=8
	mesh.height=.38
	mesh.bottom_radius=1
	mesh.top_radius=.86
	var alloy=mat("fff3d9",.46)
	alloy.vertex_color_use_as_albedo=true
	mesh.material=alloy
	sockets.transform_format=MultiMesh.TRANSFORM_3D
	sockets.use_colors=true
	sockets.mesh=mesh
	sockets.instance_count=59*6
	sockets.visible_instance_count=0
	var node=MultiMeshInstance3D.new()
	node.multimesh=sockets
	add_child(node)

func socket(p,r,c):
	if socket_count>=sockets.instance_count:return
	var center=at(p+Vector2.DOWN*1.7,.264)
	var scale=center.distance_to(at(p+Vector2(r,1.7),.264))
	sockets.set_instance_transform(socket_count,Transform3D(Basis(Vector3.RIGHT,.79).scaled(Vector3.ONE*scale),center))
	sockets.set_instance_color(socket_count,c)
	socket_count+=1

var foliage=[]
func leaves(code):
	var m=ShaderMaterial.new()
	m.shader=Shader.new()
	m.shader.code="""shader_type spatial;
uniform float age;
uniform vec3 dye : source_color;
void vertex(){
 VERTEX.x+=max(0.,VERTEX.y)*.21*sin(age*1.7+VERTEX.x*7.+VERTEX.z*5.);
}
void fragment(){ALBEDO=dye;ROUGHNESS=.9;}"""
	m.set_shader_parameter("dye",Color(code))
	foliage.append(m)
	return m
