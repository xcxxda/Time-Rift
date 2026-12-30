extends "res://ui/painting.gd"

# Category trim always remains visible. Card state, ownership and temporary
# keywords use their own layers so that shields cannot erase a type or faction.
const TRIM={
	"hero":Color("ffd17b"),"minion":Color("adc7df"),"building":Color("e49c6a"),
	"spell":Color("bda2ff"),"relic":Color("68ded1"),"equipment":Color("f099aa")
}

func type_crest(kind,p,k=1.0):
	var c=TRIM[kind]
	draw_set_transform(p,0,Vector2.ONE*k)
	draw_circle(Vector2.ZERO,14,Color("0a101df5"))
	ring(Vector2.ZERO,13,c,1.3)
	match kind:
		"hero":
			draw_colored_polygon(PackedVector2Array([Vector2(-8,-4),Vector2(-3,0),Vector2(0,-7),Vector2(3,0),Vector2(8,-4),Vector2(6,5),Vector2(-6,5)]),c)
			draw_line(Vector2(-5,7),Vector2(5,7),c,1.3,true)
		"minion":
			draw_colored_polygon(PackedVector2Array([Vector2(0,-9),Vector2(4,2),Vector2(0,0),Vector2(-4,2)]),c)
			draw_line(Vector2(0,0),Vector2(0,8),c,2,true)
			draw_line(Vector2(-5,4),Vector2(5,4),c,1.5,true)
		"building":
			draw_rect(Rect2(-5,-3,10,9),c)
			for i in 3:draw_rect(Rect2(-7+5*i,-7,4,5),c)
			draw_rect(Rect2(-2,1,4,5),INK)
		"spell":
			for j in 4:
				var n=Vector2.from_angle(j*PI/2)
				draw_colored_polygon(PackedVector2Array([n*10,n.orthogonal()*3,-n.orthogonal()*3]),c)
		"relic":
			draw_arc(Vector2.ZERO,7,.6,5.65,24,c,1.5,true)
			gem(Vector2.ZERO,5,c)
			draw_circle(Vector2(7,0),1.5,c)
		"equipment":
			draw_polyline(PackedVector2Array([Vector2(-6,7),Vector2(5,-5),Vector2(7,-7),Vector2(6,-4),Vector2(-2,3)]),c,2.2,true)
			draw_line(Vector2(-6,-2),Vector2(2,6),c,2,true)
	draw_set_transform(Vector2.ZERO)

func card_frame(d,r,thick=false):
	var c=TRIM[d.type]
	var width=2.5 if thick else 1.9
	var mid=Vector2(r.get_center().x,r.position.y)
	var span=r.size.x*.5
	var a=r.grow(-2)
	panel(a,Color.TRANSPARENT,Color(c,.8),10)
	for side in [-1,1]:
		var edge=mid+Vector2((span-3)*side,3)
		var dx=Vector2(-side,0)
		var dy=Vector2.DOWN
		var pts=PackedVector2Array()
		match d.type:
			"hero":
				pts=[edge+dy*46,edge+dx*6+dy*13,edge+dx*25,mid+dx*5+dy*2]
				draw_line(edge+dx*17+dy*4,edge+dx*37+dy*9,c,width,true)
			"minion":
				pts=[edge+dy*28,edge+dy*12+dx*2,edge+dx*13,edge+dx*32]
			"building":
				pts=[edge+dy*38,edge+dy*14,edge+dy*14+dx*7,edge+dx*7+dy*3,edge+dx*20+dy*3,edge+dx*20+dy*8,edge+dx*28+dy*8,edge+dx*28,edge+dx*44]
			"spell":
				pts=[edge+dy*35,edge+dy*20+dx*3,edge+dy*9+dx*9,edge+dy*3+dx*20,edge+dx*40]
				draw_arc(edge+dx*25+dy*25,22,PI if side<0 else PI*1.5,PI*1.5 if side<0 else TAU,18,Color(c,.7),1.3,true)
			"equipment":
				pts=[edge+dy*41,edge+dy*22,edge+dx*21,edge+dx*44]
				draw_line(edge+dy*12,edge+dx*12,c,2,true)
			"relic":
				pts=[edge+dy*40,edge+dy*21+dx*6,edge+dy*8+dx*8,edge+dy*6+dx*21,edge+dx*40]
				gem(edge+dx*8+dy*8,5,c)
		draw_polyline(pts,Color("080c17c0"),width+1.7,true)
		draw_polyline(pts,c,width,true)
		var bottom=edge+dy*(r.size.y-6)
		draw_polyline(PackedVector2Array([bottom-dy*16,bottom-dy*4+dx*4,bottom+dx*18]),c,width,true)
	if d.type=="hero" or d.type=="spell":gem(mid+Vector2(0,5),6,c)

func tags_of(d):
	var tags=[]
	for keyword in d.get("keywords",[]):
		if keyword not in tags:tags.append(keyword)
	return tags

func tag_row(d,p,w,small=false):
	var tags=tags_of(d)
	if not tags:return
	var px=13 if small else 15
	var x=0.0
	var i=0
	for tag in tags:
		var label=tag
		var tw=body.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x+16
		if x+tw+(32 if i<tags.size()-1 else 0)>w:
			label="+%d"%(tags.size()-i)
			tw=32
		var accent=Color("ffbf80") if tag=="嘲讽" else (Color("ffe785") if tag=="圣盾" else TRIM[d.type])
		panel(Rect2(p+Vector2(x,0),Vector2(tw,23)),Color("09101eee"),Color(accent,.68),6)
		label_at(label,p+Vector2(x+tw*.5,11),px,accent,body,1,false)
		x+=tw+4
		if label!=tag:break
		i+=1

func shield_outline(p,scale_factor,col):
	var pts=PackedVector2Array()
	for v in [Vector2(-9,-7),Vector2(0,-10),Vector2(9,-7),Vector2(8,2),Vector2(5,7),Vector2(0,11),Vector2(-5,7),Vector2(-8,2)]:
		pts.append(p+v*scale_factor)
	draw_colored_polygon(pts,col.darkened(.45))
	pts.append(pts[0])
	draw_polyline(pts,col,1.6,true)
	draw_line(p+Vector2.UP*6*scale_factor,p+Vector2.DOWN*6*scale_factor,col,1.5,true)



func big_card(d,r):
	panel(r,Color("0d1725"),Color("dfce9f76"),15,18)
	var p=r.position
	var w=r.size.x
	var h=w*.80
	rounded_art(d,Rect2(p+Vector2(10,10),Vector2(w-20,h)),9)
	card_frame(d,r,true)
	type_crest(d.type,p+Vector2(w-34,35),1.48)
	badge(p+Vector2(34,35),21,d.cost,Color("226dbc"))
	tag_row(d,p+Vector2(21,h-24),w-42)
	var center=p+Vector2(w/2,h+32)
	divider(center-Vector2(0,22),w-16)
	label_at(d.name,center,21 if d.name.length()<=9 else 18,PAPER,display,1)
	label_at(TYPE[d.type]+"   ·   "+RARITY.get(d.rarity,"核心")+"   "+TIMING.get(d.get("timing",""),""),center+Vector2(0,31),15,GOLD,body,1)
	var y=h+82
	if d.has("stats"):
		var v=d.stats
		var arr=[v.attack,v.health,v.move,v.range,v.attack_speed]
		for i in 5:
			var pos=p+Vector2(w*(i+1)/6,y+11)
			label_at(int(arr[i]),pos,21,[GOLD,RED,PAPER,PAPER,PAPER][i],latin,1)
			label_at(["攻击","生命","移动","射程","攻速"][i],pos+Vector2(0,25),14,DIM,body,1)
		y+=60
	elif d.type=="relic":
		label_at("每局可用 %d 次"%int(d.uses_per_game),center+Vector2(0,66),16,AZURE,body,1)
		y+=36
	elif d.type=="spell" and d.get("cast_range")!=null:
		label_at("施法距离 %d 格"%int(d.cast_range),center+Vector2(0,66),16,AZURE,body,1)
		y+=36
	divider(p+Vector2(w*.5,y),w-46)
	para(d.effect_text,p+Vector2(21,y+13),w-42,16 if d.effect_text.length()<85 else 15,PAPER)
	if d.get("footer","")!="":
		divider(Vector2(r.get_center().x,r.end.y-50),w-44)
		label_at(d.footer,Vector2(r.get_center().x,r.end.y-28),13,AZURE,body,1)
