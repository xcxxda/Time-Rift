extends "res://ui/battle.gd"

# The book and deck shelf are separate from the active match. Only a validated
# copy of a saved list crosses the local game connection when play begins.
const PAPER_INK=Color("422918")
const PAGE_SIZE=8
const SHELF_SIZE=8
const SETUP_PAGE=10
const LIST_SIZE=11
const TYPES=["all","hero","minion","building","spell","relic","equipment"]
var screen="lobby"
var modal=""
var decks=[]
var settings={}
var detail={}
var chosen_side=0
var test_mode=false
var book:Texture2D
var saved=[]
var starred=[]
var shelf_page=0
var setup_page=0
var preset_count=0
var deck_rules={}
var copy_limits={}
var save_path="user://collection-v1.json"
var page=0
var filter_type="all"
var filter_price=-1
var favorites_only=false
var editing=false
var edit_index=-1
var draft=[]
var original=[]
var original_name=""
var history=[]
var deck_scroll=0
var search:LineEdit
var title_input:LineEdit
var carry={}
var confirm=""
var return_to="lobby"
var add_time=-10.0
var added_id=""
var unreadable=false

func text_field(box,placeholder,limit):
	var field=LineEdit.new()
	field.position=box.position
	field.size=box.size
	field.placeholder_text=placeholder
	field.max_length=limit
	field.clear_button_enabled=true
	field.add_theme_font_override("font",body)
	field.add_theme_font_size_override("font_size",18)
	field.add_theme_color_override("font_color",PAPER)
	field.add_theme_color_override("font_placeholder_color",DIM)
	field.add_theme_color_override("caret_color",GOLD)
	for state in ["normal","focus"]:
		var st=StyleBoxFlat.new()
		st.bg_color=Color("0c1526f0") if state=="normal" else Color("0c152600")
		st.set_corner_radius_all(10)
		st.set_border_width_all(1)
		st.border_color=Color("c2c2c950") if state=="normal" else GOLD
		st.content_margin_left=16
		st.content_margin_right=10
		field.add_theme_stylebox_override(state,st)
	field.hide()
	add_child(field)
	field.text_submitted.connect(func(_value):field.release_focus())
	return field

func setup_book(meta):
	book=picture("grimoire")
	search=text_field(Rect2(776,17,363,44),"搜索名称、词条或效果",48)
	search.text_changed.connect(func(_value):page=0)
	title_input=text_field(Rect2(1201,103,362,44),"输入牌组名称",10)
	copy_limits=meta.copies
	deck_rules=meta.deckRules
	preset_count=meta.decks.size()
	if test_mode:save_path="res://reports/test-collection.json"
	if not test_mode:load_shelf()

func load_shelf():
	if not FileAccess.file_exists(save_path):return
	var data=JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not data is Dictionary or not data.get("decks") is Array or not data.get("stars") is Array:
		unreadable=true
		notify("收藏存档无法读取，已保留原文件")
		return
	var accepted=[]
	for entry in data.decks:
		var response=bridge.request({"validateDeck":entry})
		if not response.has("deck"):
			unreadable=true
			notify("牌组与当前卡库不匹配，已保留原文件")
			return
		accepted.append(response.deck)
	saved=accepted
	starred=data.stars.filter(func(id):return defs.has(id))
	refresh_decks()

func refresh_decks():
	decks=decks.slice(0,preset_count)+saved
	for key_name in ["left","right"]:
		if settings[key_name]>=decks.size():settings[key_name]=0

func write_shelf(lists,favs):
	if unreadable:
		notify("请先修复原收藏文件，避免覆盖")
		return false
	var temp=save_path+".tmp"
	var file=FileAccess.open(temp,FileAccess.WRITE)
	if not file:
		notify("收藏目录无法写入")
		return false
	var content=JSON.stringify({"version":1,"stars":favs,"decks":lists},"  ")
	file.store_string(content)
	file.close()
	if FileAccess.get_file_as_string(temp)!=content or DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(save_path))!=OK:
		notify("未能保存，请检查存储空间")
		return false
	saved=lists
	starred=favs
	refresh_decks()
	return true

func sync_inputs():
	if not search:return
	search.visible=screen=="album" and modal=="" and confirm==""
	title_input.visible=search.visible and editing

func open_collection(origin):
	return_to=origin
	screen="album"
	editing=false
	confirm=""
	shelf_page=0
	carry={}
	clear_filters()

func clear_filters():
	page=0
	filter_type="all"
	favorites_only=false
	filter_price=-1
	search.clear()

func album_list():
	var list=[]
	var term=search.text.strip_edges().to_lower()
	for d in catalog:
		if filter_type!="all" and d.type!=filter_type:continue
		if favorites_only and not d.id in starred:continue
		if filter_price>=0 and mini(7,int(d.cost))!=filter_price:continue
		if term!="" and not term in (d.name+" "+d.effect_text+" "+TYPE[d.type]+" "+" ".join(d.get("keywords",[]))).to_lower():continue
		list.append(d)
	return list

func pages_for(list):
	return maxi(1,ceili(list.size()/float(PAGE_SIZE)))

func begin_edit(index):
	clear_filters()
	editing=true
	edit_index=index-preset_count if index>=preset_count else -1
	var label="我的牌组"+str(saved.size()+1)
	draft=[]
	if index>=0:
		var deck=decks[index]
		draft=deck.cards.duplicate()
		label=deck.name if edit_index>=0 else deck.name+"改"
	else:
		filter_type="hero"
	title_input.text=label
	original_name=label
	original=draft.duplicate()
	history=[]
	deck_scroll=0
	confirm=""

func hero_list():
	return draft.filter(func(id):return defs[id].type=="hero")

func group_list():
	var ids=[]
	for id in draft:
		if defs[id].type!="hero" and id not in ids:ids.append(id)
	ids.sort_custom(func(a,b):
		return defs[a].cost<defs[b].cost if defs[a].cost!=defs[b].cost else defs[a].tile<defs[b].tile)
	return ids

func add_reason(d):
	if d.type=="hero" and hero_list().size()>=deck_rules.maxHeroes:return "已有三名候选英雄，请先移除一名"
	if deck_rules.size!=null and draft.size()>=deck_rules.size:return "已达到牌组张数上限"
	var same_name=0
	for id in draft:
		if defs[id].name==d.name:same_name+=1
	if same_name>=copy_limits[d.type]:return "同名%s最多携带 %d 张"%[TYPE[d.type],copy_limits[d.type]]
	return ""

func edit_card(d,adding):
	if adding:
		var reason=add_reason(d)
		if reason!="":notify(reason);return
	elif d.id not in draft:return
	history.append(draft.duplicate())
	if adding:
		draft.append(d.id)
		add_time=time
		added_id=d.id
		if d.type=="hero" and hero_list().size()==deck_rules.maxHeroes and filter_type=="hero":
			clear_filters()
			filter_type="minion"
		if d.type!="hero":
			var row=group_list().find(d.id)
			deck_scroll=clampi(deck_scroll,maxi(0,row-LIST_SIZE+1),row)
	else:draft.erase(d.id)
	hint_until=0

func save_list():
	var title=title_input.text.strip_edges()
	for i in decks.size():
		if edit_index>=0 and i==edit_index+preset_count:continue
		if decks[i].name==title:notify("此名称已使用，请重新命名");return
	var response=bridge.request({"validateDeck":{"name":title,"cards":draft}})
	if not response.has("deck"):
		notify(response.get("error","无法保存"))
		return
	var lists=saved.duplicate()
	var i=edit_index
	if i==-1:
		i=lists.size()
		lists.append(response.deck)
	else:lists[i]=response.deck
	if not write_shelf(lists,starred):return
	editing=false
	shelf_page=i/SHELF_SIZE
	settings["left" if return_to=="lobby" or chosen_side==0 else "right"]=preset_count+i
	notify("已保存并选用「"+title+"」")
	clear_filters()

func remove_list():
	var lists=saved.duplicate()
	var previous=settings.duplicate()
	lists.remove_at(edit_index)
	if not write_shelf(lists,starred):return
	for side in ["left","right"]:
		if previous[side]==edit_index+preset_count:settings[side]=0
		elif previous[side]>edit_index+preset_count:settings[side]=previous[side]-1
	editing=false
	shelf_page=0

func leave_book():
	if confirm!="":
		confirm=""
	elif editing:
		if draft!=original or title_input.text!=original_name:confirm="discard"
		else:editing=false
	else:
		screen=return_to
		setup_page=int(settings["left" if chosen_side==0 else "right"])/SETUP_PAGE

func book_action(action,arg):
	var command=action.get_slice(":",0)
	var index=int(action.get_slice(":",1))
	match command:
		"lib_back":leave_book()
		"lib_type":
			filter_type=action.get_slice(":",1)
			page=0
		"lib_cost":
			filter_price=-1 if filter_price==index else index
			page=0
		"lib_star":
			var favs=starred.duplicate()
			if arg.id in favs:favs.erase(arg.id)
			else:favs.append(arg.id)
			write_shelf(saved,favs)
		"lib_favorites":favorites_only=not favorites_only;page=0
		"lib_clear":clear_filters()
		"lib_page":page=clampi(page+index,0,pages_for(album_list())-1)
		"lib_shelf":shelf_page=clampi(shelf_page+index,0,(decks.size()-1)/SHELF_SIZE)
		"lib_new":begin_edit(-1)
		"lib_build":begin_edit(index)
		"lib_save":save_list()
		"lib_delete":confirm="delete"
		"lib_keep":confirm=""
		"lib_ok":
			if confirm=="delete":remove_list()
			else:editing=false
			confirm=""
		"lib_less":edit_card(arg,false)
		"lib_scroll":deck_scroll=clampi(deck_scroll+index,0,maxi(0,group_list().size()-LIST_SIZE))
		"lib_undo":
			if history:draft=history.pop_back()
		"lib_play":
			settings["left" if chosen_side==0 or return_to=="lobby" else "right"]=index
			if return_to=="lobby":
				settings.mode="ai"
				chosen_side=0
			setup_page=index/SETUP_PAGE
			hint_until=0
			screen="setup"

func book_input(event):
	if not event is InputEventMouseButton and not event is InputEventMouseMotion and not event is InputEventKey:return false
	if event is InputEventKey:
		if event.pressed and event.keycode==KEY_ESCAPE:
			if carry:carry={}
			elif search.has_focus():search.release_focus()
			elif title_input.has_focus():title_input.release_focus()
			else:leave_book()
			return true
		if search.has_focus() or title_input.has_focus():return true
		if event.pressed and not confirm and event.keycode in [KEY_LEFT,KEY_RIGHT]:
			book_action("lib_page:1" if event.keycode==KEY_RIGHT else "lib_page:-1",null)
			return true
		return false
	mouse=event.position
	if event is InputEventMouseMotion:return not carry.is_empty()
	if event.button_index==MOUSE_BUTTON_LEFT and not event.pressed and carry:
		var dragged=carry.origin.distance_to(mouse)>8
		if not dragged or mouse.x>=1170:edit_card(carry.card,true)
		carry={}
		return true
	if not event.pressed:return false
	var b=hit(mouse)
	if event.button_index==MOUSE_BUTTON_RIGHT:
		carry={}
		if confirm!="":confirm=""
		elif b and b[1] in ["lib_card","lib_star","lib_less"]:
			detail=b[2]
			modal="detail"
		return true
	if confirm!="":return false
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		if carry:return true
		var direction=1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1
		if mouse.x<1170:book_action("lib_page:"+str(direction),null)
		elif editing:book_action("lib_scroll:"+str(3*direction),null)
		else:book_action("lib_shelf:"+str(direction),null)
		return true
	if event.button_index!=MOUSE_BUTTON_LEFT:return false
	for field in [search,title_input]:
		if field.visible and field.get_rect().has_point(mouse):return true
		field.release_focus()
	if b and b[1]=="lib_card":
		if editing:carry={"origin":mouse,"card":b[2]}
		else:detail=b[2];modal="detail"
		return true
	return false

func hit(at):
	for i in range(bindings.size()-1,-1,-1):
		if bindings[i][0].has_point(at):return bindings[i]
	return []

func book_tab(r,caption,action,on=false):
	var hover=bind(r,action)
	if on:panel(r,Color("422921"),Color("9d7754"),8,2)
	elif hover:panel(r,Color("64391123"),Color.TRANSPARENT,8)
	label_at(caption,r.get_center(),17,Color("fff0c4") if on else PAPER_INK,body,1,false)

func star_icon(p,active):
	var pts=PackedVector2Array()
	for i in 10:pts.append(p+Vector2.from_angle(i*PI/5-PI/2)*(10 if i%2==0 else 4.7))
	if active:draw_colored_polygon(pts,GOLD)
	pts.append(pts[0])
	draw_polyline(pts,GOLD if active else Color("efe3ce"),1.35,true)

func collection_tile(d,r):
	var over=bind(r,"lib_card",d)
	var count=draft.count(d.id) if editing else 0
	var edge=Color("5a3828") if not over else Color("ffecb0")
	var can=not editing or add_reason(d)==""
	var color=Color.WHITE if can or over else Color("a2a0aa")
	if over:r.position.y-=4
	panel(r.grow(3),Color("37271f"),edge,15,8,Color("3d200a78"))
	panel(r,Color("131923"),Color("e4be7c"),12)
	var image_box=Rect2(r.position+Vector2(4,4),r.size-Vector2(8,8))
	rounded_art(d,image_box,9,color)
	var p=r.position
	fade(Rect2(p+Vector2(4,108),Vector2(r.size.x-8,104)),Color("0b0e1500"),Color("0b0e15"))
	panel(Rect2(p+Vector2(4,202),Vector2(r.size.x-8,r.size.y-206)),Color("0b0e15"),Color.TRANSPARENT,7)
	var center_x=r.get_center().x
	label_at(d.name,Vector2(center_x,p.y+184),18 if d.name.length()<=9 else 16,PAPER,display,1)
	label_at(TYPE[d.type],Vector2(center_x,p.y+215),14,Color("e2c395"),body,1)
	card_frame(d,r,true)
	tag_row(d,p+Vector2(10,133),r.size.x-19,true)
	badge(p+Vector2(27,27),18,d.cost,Color("176ab5"))
	type_crest(d.type,p+Vector2(r.size.x*.5,19),.96)
	if d.has("stats"):
		label_at(int(d.stats.attack),p+Vector2(26,213),21,GOLD,latin,1)
		label_at(int(d.stats.health),p+Vector2(r.size.x-26,213),21,RED,latin,1)
	var star=Vector2(r.end.x-25,p.y+26)
	var star_over=bind(Rect2(star-Vector2(19,19),Vector2(38,38)),"lib_star",d)
	draw_circle(star,15,Color("382912") if star_over else Color("08101ed6"))
	star_icon(star,d.id in starred)
	if count:
		panel(Rect2(p+Vector2(10,102),Vector2(75,24)),Color("11221eee"),Color("78c5a6"),8)
		label_at("已带 ×%d"%count,p+Vector2(47,114),14,Color("99f4d9"),body,1,false)

func shelf():
	label_at("我的牌组",Vector2(1206,121),25,PAPER,display)
	label_at("%d 套自组"%saved.size(),Vector2(1557,123),15,DIM,body,2)
	button(Rect2(1203,157,355,48),"＋  新建牌组","lib_new",true,18)
	for j in SHELF_SIZE:
		var slot=shelf_page*SHELF_SIZE+j
		if slot>=decks.size():break
		var own=slot<saved.size()
		var index=preset_count+slot if own else slot-saved.size()
		var d=decks[index]
		var r=Rect2(1203,222+j*63,355,55)
		var over=bind(r,"lib_build:"+str(index))
		panel(r,Color("21334c") if over else Color("111d30e8"),GOLD if over else Color("ffffff24"),9)
		portrait(defs[d.cards[0]],r.position+Vector2(31,27),Vector2(21,22))
		label_at(d.name,r.position+Vector2(64,18),17,PAPER,body,0,false)
		label_at(("自组" if own else "预设")+"  ·  %d 张"%d.cards.size(),r.position+Vector2(64,39),13,DIM,body,0,false)
		if own:button(Rect2(r.end.x-75,r.position.y+10,66,35),"出战","lib_play:"+str(index),false,15)
		else:label_at("复制",r.position+Vector2(314,27),15,GOLD,body,1,false)
	if decks.size()>SHELF_SIZE:
		if shelf_page>0:link(Rect2(1205,733,89,38),"上一页","lib_shelf:-1")
		if (shelf_page+1)*SHELF_SIZE<decks.size():link(Rect2(1464,733,89,38),"下一页","lib_shelf:1")
		label_at("%d / %d"%[shelf_page+1,ceili(decks.size()/float(SHELF_SIZE))],Vector2(1381,752),16,DIM,body,1)
	label_at("选择预设可创建可编辑的副本",Vector2(1381,789),15,DIM,body,1)

func build_side():
	var heroes=hero_list()
	var rows=group_list()
	var counts=[0,0,0,0,0,0,0,0]
	for id in draft:
		if defs[id].type!="hero":counts[mini(7,int(defs[id].cost))]+=1
	label_at("英雄   %d / %d"%[heroes.size(),deck_rules.maxHeroes],Vector2(1205,187),17,PAPER)
	for i in 3:
		var p=Vector2(1407+62*i,188)
		draw_circle(p,25,Color("111a29"))
		ring(p,25,BRONZE,1.2)
		if i<heroes.size():
			var d=defs[heroes[i]]
			portrait(d,p,Vector2(23,23))
			if bind(Rect2(p-Vector2(25,25),Vector2(50,50)),"lib_less",d):
				draw_circle(p,19,Color("060817b8"))
				label_at("−",p,24,PAPER,body,1)
		else:label_at("+",p,22,DIM,body,1)
	var peak=maxi(1,counts.max())
	for i in 8:
		var p=Vector2(1223+45*i,285)
		var h=counts[i]*40.0/peak
		panel(Rect2(p-Vector2(14,h+2),Vector2(28,h+2)),Color("6ab9e4") if counts[i]>0 else Color("495369"),Color.TRANSPARENT,2)
		if counts[i]:label_at(counts[i],p-Vector2(0,h+15),14,PAPER,body,1,false)
		label_at(str(i) if i<7 else "7+",p+Vector2(0,15),14,DIM,body,1,false)
	label_at("牌组  ·  %d 张"%draft.size(),Vector2(1206,331),17,GOLD)
	if history:link(Rect2(1390,314,66,34),"撤销","lib_undo")
	if edit_index>=0:link(Rect2(1484,314,75,34),"删除","lib_delete",RED)
	deck_scroll=clampi(deck_scroll,0,maxi(0,rows.size()-LIST_SIZE))
	if not rows:
		label_at("点选卡牌或拖到这里",Vector2(1380,499),17,DIM,body,1)
	for j in LIST_SIZE:
		var i=deck_scroll+j
		if i>=rows.size():break
		var d=defs[rows[i]]
		var r=Rect2(1204,354+31*j,349,28)
		var over=bind(r,"lib_less",d)
		var flash=d.id==added_id and time-add_time<.45
		panel(r,Color("613739") if over else (Color("2b5957") if flash else Color("162438eb")),Color.TRANSPARENT,5)
		label_at(int(d.cost),r.position+Vector2(18,14),16,AZURE,latin,1)
		art(d,Rect2(r.position+Vector2(36,1),Vector2(62,26)))
		label_at(d.name,r.position+Vector2(111,14),15,PAPER,body,0,false)
		label_at("−" if over else "×%d"%draft.count(d.id),r.position+Vector2(320,14),17,RED if over else GOLD,body,1,false)
	if rows.size()>LIST_SIZE:
		link(Rect2(1203,697,87,31),"上移","lib_scroll:-5")
		link(Rect2(1466,697,87,31),"下移","lib_scroll:5")
		label_at("%d – %d / %d"%[deck_scroll+1,deck_scroll+LIST_SIZE,rows.size()],Vector2(1380,713),14,DIM,body,1,false)
	button(Rect2(1204,741,103,49),"取消","lib_back",false,17)
	button(Rect2(1320,741,234,49),"保存牌组","lib_save",true,18)
	if carry and carry.origin.distance_to(mouse)>8:
		panel(Rect2(1186,87,393,722),Color("69d7bd22"),Color("78ffda"),13)
		var r=Rect2(mouse-Vector2(57,76),Vector2(114,152))
		panel(r.grow(2),INK,GOLD,9,12)
		rounded_art(carry.card,r,8,Color(1,1,1,.9))

func draw_album():
	draw_texture_rect(book,SCREEN,false)
	fade(Rect2(0,0,675,78),Color("120e0dda"),Color("120e0d00"),true)
	label_at("卡牌收藏",Vector2(54,41),30,GOLD,display)
	label_at("核心系列  /  %d"%catalog.size(),Vector2(216,44),16,PAPER)
	button(Rect2(1435,16,127,46),"返回","lib_back",false,17)
	for i in TYPES.size():
		var kind=TYPES[i]
		var x=87+i*118 if i<4 else 636+(i-4)*116
		book_tab(Rect2(x,111,105,40),TYPE.get(kind,"全部"),"lib_type:"+kind,kind==filter_type)
	book_tab(Rect2(984,111,114,40),"★  星标","lib_favorites",favorites_only)
	var list=album_list()
	page=clampi(page,0,pages_for(list)-1)
	for i in PAGE_SIZE:
		var index=page*PAGE_SIZE+i
		if index>=list.size():break
		var x=[92,338,636,882][i%4]
		collection_tile(list[index],Rect2(x,176+(i/4)*269,211,236))
	if not list:
		label_at("没有符合条件的卡牌",Vector2(590,402),24,PAPER_INK,display,1,false)
		button(Rect2(498,452,184,45),"清除筛选","lib_clear",false,16)
	label_at("法力",Vector2(90,743),17,PAPER_INK,display,0,false)
	for i in 8:
		var p=Vector2(169+52*i,743)
		var over=bind(Rect2(p-Vector2(22,22),Vector2(44,44)),"lib_cost:"+str(i))
		draw_circle(p,19,Color("154f82") if filter_price==i else (Color("b0783a") if over else Color("51361c22")))
		ring(p,19,Color("8e633c"),1.0)
		label_at(str(i) if i<7 else "7+",p,17,PAPER if filter_price==i or over else PAPER_INK,latin,1,false)
	book_tab(Rect2(625,720,112,45),"清除筛选","lib_clear")
	if page>0:book_tab(Rect2(766,720,94,45),"上一页","lib_page:-1")
	label_at("%d / %d"%[page+1,pages_for(list)],Vector2(919,743),19,PAPER_INK,body,1,false)
	if page<pages_for(list)-1:book_tab(Rect2(973,720,111,45),"下一页","lib_page:1")
	panel(Rect2(1180,85,403,731),Color("050d18cd"),Color("bea46d50"),15)
	if editing:build_side()
	else:shelf()
	var note="点击或拖动加入   ·   点击右侧移除   ·   右键查看详情" if editing else "点击星标收藏   ·   右键查看详情   ·   滚轮翻页"
	if time>=hint_until:
		panel(Rect2(327,841,534,40),Color("170f0bc9"),Color.TRANSPARENT,18)
		label_at(note,Vector2(594,861),16,PAPER,body,1,false)
	if confirm!="":
		bindings.clear()
		draw_rect(SCREEN,Color("050c17c9"))
		panel(Rect2(534,325,532,250),INK,BRONZE,15,20)
		var prompt="删除「"+original_name+"」？" if confirm=="delete" else "放弃未保存的修改？"
		label_at(prompt,Vector2(800,399),24,PAPER,display,1)
		button(Rect2(595,474,187,55),"继续编辑","lib_keep")
		button(Rect2(818,474,187,55),"确认删除" if confirm=="delete" else "放弃修改","lib_ok",true)
