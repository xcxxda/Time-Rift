extends Control

const INK = Color("0b1423")
const PAPER = Color("f4f5f7")
const GOLD = Color("efc881")
const BRONZE = Color("a87b48")
const DIM = Color("adbed1")
const AZURE = Color("65dcff")
const RED = Color("ff8171")
const TYPE = {"hero":"英雄","minion":"小兵","spell":"法术","building":"建筑","equipment":"装备","relic":"奇物","crystal":"水晶"}
const TIMING = {"pre_move":"移动前","during_move":"移动中","attack_phase":"攻击轮","after_movement":"移动结束","on_hero_death":"阵亡后","on_friendly_minion_death":"小兵阵亡时"}
const RARITY = {"common":"普通","rare":"稀有","epic":"史诗","legendary":"传说","uncommon":"精良","draft":"核心"}
var body = SystemFont.new()
var display = SystemFont.new()
var latin = SystemFont.new()
var lobby: Texture2D
var arena: Texture2D
var sheets := []
var defs := {}
var catalog := []
var bindings := []
var mouse := Vector2(-1,-1)
var time := 0.0

func picture(path):
	var im = Image.load_from_file(ProjectSettings.globalize_path("res://art/"+path+".png"))
	if im == null or im.is_empty(): return null
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

func setup_paint():
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	body.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC"])
	display.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","SimSun"])
	display.font_weight = 700
	latin.font_names = PackedStringArray(["Georgia","Times New Roman"])
	latin.font_weight = 700
	lobby = picture("lobby")
	arena = picture("citadel")
	for i in 8:
		sheets.append(picture("atlas_"+str(i)))
	var db = JSON.parse_string(FileAccess.get_file_as_string("res://CARD_CATALOG.json"))
	catalog = db.cards
	var art_map = JSON.parse_string(FileAccess.get_file_as_string("res://data/illustrations.json"))
	for d in catalog:
		d.tile = int(art_map[d.id])
		defs[d.id] = d

func label_at(text, p, size_px=18, col=PAPER, font=null, align=0, shadow=true):
	if not font: font = body
	text = str(text)
	var at = Vector2(p)
	at.x -= font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x * align * 0.5
	at.y += (font.get_ascent(size_px)-font.get_descent(size_px))*.5
	if shadow: draw_string(font,at+Vector2(1,2),text,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px,Color(0,0,0,.8))
	draw_string(font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px,col)

func para(text, p, width, px=17, col=DIM):
	draw_multiline_string(body,p+Vector2(0,px),text,HORIZONTAL_ALIGNMENT_LEFT,width,px,-1,col,TextServer.BREAK_MANDATORY|TextServer.BREAK_WORD_BOUND|TextServer.BREAK_ADAPTIVE)

func ring(pos,r,c,width=1.0):
	draw_arc(pos,r,0,TAU,72,c,width,true)

func gem(pos,r,c=GOLD):
	var a=pos+Vector2.UP*r
	var b=pos+Vector2.RIGHT*r*.78
	var d=pos+Vector2.LEFT*r*.78
	var f=pos+Vector2.DOWN*r
	draw_colored_polygon(PackedVector2Array([a,b,f,d]),c)
	draw_colored_polygon(PackedVector2Array([a,pos,d]),c.lightened(.55))
	draw_colored_polygon(PackedVector2Array([pos,b,f,d]),c.darkened(.28))
	draw_polyline(PackedVector2Array([a,b,f,d,a]),GOLD,1.0,true)

func divider(pos,w,c=BRONZE):
	draw_line(pos-Vector2(w/2,0),pos+Vector2(w/2,0),c,1,true)
	gem(pos,5,c)
	gem(pos+Vector2(w*.5,0),3,c)
	gem(pos-Vector2(w*.5,0),3,c)

var panel_styles={}

func panel(r,fill,edge=Color.TRANSPARENT,rounding=10,shadow=0,glow=Color("01071499")):
	var key=[fill,edge,rounding,shadow,glow]
	if panel_styles.has(key):
		draw_style_box(panel_styles[key],r)
		return
	var style=StyleBoxFlat.new()
	style.bg_color=fill
	style.set_corner_radius_all(rounding)
	if edge.a>0:
		style.set_border_width_all(1)
		style.border_color=edge
	if shadow>0:
		style.shadow_color=glow
		style.shadow_size=shadow
		style.shadow_offset=Vector2(0,3)
	if panel_styles.size()<192:panel_styles[key]=style
	draw_style_box(style,r)

func fade(r,start,end,horizontal=false):
	var a=r.position
	var b=r.end
	var pts=PackedVector2Array([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)])
	draw_polygon(pts,PackedColorArray([start,end,end,start] if horizontal else [start,start,end,end]))

func plate(r,fill=Color("0b1321ef"),edge=BRONZE,cut=10):
	panel(r,fill,Color(edge,.66) if edge!=BRONZE else Color("aec6e136"),cut)

func bind(r,action,detail=null):
	bindings.append([r,action,detail])
	return r.has_point(mouse)

func button(r,text,action,primary=false,px=19):
	var hover=bind(r,action)
	var base=Color("f5cf89") if primary else Color("121d30ed")
	if hover:base=Color("ffe2a8") if primary else Color("233852")
	panel(r,base,Color("ffe0a2") if primary else (Color("e4c990") if hover else Color("c5d6f237")),10,10 if primary else 2,Color("f1b86433") if primary else Color("080c1433"))
	if primary:draw_line(r.position+Vector2(12,1),Vector2(r.end.x-12,r.position.y+1),Color("fffbe3bd"),1,true)
	label_at(text,r.get_center(),px,Color("241c15") if primary else PAPER,body,1,false)

func link(r,text,action,col=DIM):
	var hover=bind(r,action)
	if hover:panel(r,Color("becfec17"),Color.TRANSPARENT,8)
	label_at(text,r.get_center(),17,PAPER if hover else col,body,1,false)

func rounded_art(d,r,rad=8,tint=Color.WHITE,yaw=0.0,pitch=0.0):
	var i=int(d.tile)
	var tex=sheets[i/16]
	var cell=tex.get_size()/4
	var center=Vector2(i%4+.5,(i/4)%4+.5)*cell
	var factor=minf((cell.x-10)/r.size.x,(cell.y-10)/r.size.y)
	var pts=PackedVector2Array()
	var uv=PackedVector2Array()
	for corner in 4:
		var angle=corner*PI*.5
		var offset=Vector2.from_angle(angle+PI*.25).sign()*(r.size*.5-Vector2(rad,rad))
		for j in 7:
			var v=offset+Vector2.from_angle(angle+PI*j/12)*rad
			var surface=Vector3(v.x,v.y,0)
			if yaw or pitch:
				surface=surface.rotated(Vector3.UP,yaw).rotated(Vector3.RIGHT,pitch)
				surface*=460.0/(460.0-surface.z)
			pts.append(r.get_center()+Vector2(surface.x,surface.y))
			uv.append((center+v*factor)/tex.get_size())
	draw_polygon(pts,PackedColorArray([tint]),uv,tex)

func art(d,r,tint=Color.WHITE,offset=.5):
	if not d.has("tile"):return
	var i=int(d.tile)
	var texture=sheets[i/16]
	if not texture:return
	var cell=texture.get_size()/4
	var origin=Vector2(i%4,(i/4)%4)*cell
	var scale_factor=minf((cell.x-9)/r.size.x,(cell.y-9)/r.size.y)
	var sz=r.size*scale_factor
	draw_texture_rect_region(texture,r,Rect2(origin+(cell-sz)*Vector2(.5,offset),sz),tint)

# Reuse unit-circle geometry and apply one native packed transform per shape.
var ring_points={}

func oval_points(p,r,n,closed=false):
	var id=-n if closed else n
	if not ring_points.has(id):
		var points=PackedVector2Array()
		for i in n:points.append(Vector2.from_angle(i*TAU/n))
		if closed:points.append(points[0])
		ring_points[id]=points
	return Transform2D(Vector2(r.x,0),Vector2(0,r.y),p)*ring_points[id]

func ellipse(center,rad,c):
	var pts=oval_points(center,rad,48)
	draw_colored_polygon(pts,c)
	pts.append(pts[0])
	draw_polyline(pts,c,1.0,true)

func portrait(d,p,r,tint=Color.WHITE):
	if not d.has("tile"):return
	var i=int(d.tile)
	var texture=sheets[i/16]
	if not texture:return
	var pts=PackedVector2Array()
	var uv=PackedVector2Array()
	for k in 56:
		var n=Vector2.from_angle(k*TAU/56)
		pts.append(p+r*n)
		uv.append((Vector2(i%4,(i/4)%4)+Vector2(.5,.465)+Vector2(.4,.46)*n)/4)
	draw_polygon(pts,PackedColorArray([tint]),uv,texture)

func badge(p,r,n,c):
	draw_circle(p+Vector2(1,2),r+2,Color("06070c"))
	draw_circle(p,r+1,GOLD)
	draw_circle(p,r,c.darkened(.5))
	draw_circle(p-Vector2(0,r*.13),r*.85,c)
	draw_arc(p,r*.77,3.6,5.2,16,c.lightened(.55),1.8,true)
	label_at(int(n),p-Vector2(0,1),int(r*1.3),Color.WHITE,latin,1)

func dust():
	for i in 62:
		var p=Vector2(fmod(i*177.5+sin(time*.3+i)*18+1600,1600),900-fmod(i*91+time*(7+i%16),900))
		var color=Color(1,.78,.36,.36+.26*sin(time*1.7+i))
		draw_circle(p,1.0+i%3*.44,color)
		if i%6==0:draw_circle(p,4,Color(color,.06))
