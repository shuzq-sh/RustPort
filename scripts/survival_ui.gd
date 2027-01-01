extends "res://scripts/overlay.gd"
var MAP:Texture2D
var BACK:Texture2D=load("res://interface/island.jpg")
const Wardrobe:=preload("res://scripts/wardrobe.gd")
var portrait:Wardrobe
var page:=""
var wheel
var wheel_back:ColorRect
var box_id:=""
var buttons:={}
var focus:=-1
var half:=false
var tab:=0
var study_only:=false
var tier_filter:=-1
var sheet:=0
var visible_recipes:=[]
const PER_PAGE:=30
var recipe:="stonehatchet"
var sensitivity:=1.
var layout:={}
var edit_key:="attack"
var pointer:=-50
var start:=Vector2.ZERO
var point:=Vector2.ZERO
var dragged:=false
var turning:=false
var origin:Vector2
var map_pos:Vector2
var map_side:=594.
var zoom:=2.25
var pan:=Vector2.ZERO
var map_cursor:=Vector2.ZERO
var map_target:=false
var fingers:={}
var routes:=[]
var menu_labels:={"aim":"Прицел","extra":"Смена типа / перезарядка","map":"Карта","loot":"Инвентарь","stick":"Джойстик","jump":"Прыжок","duck":"Присед","attack":"Действие","context":"Подобрать","home":"Меню"}
var controls_from_settings:=false
var access_box:=LineEdit.new()
var nick_box:=LineEdit.new()
var pass_box:=LineEdit.new()
var register:=true
var BRAND:Texture2D=load("res://shuza.png")
func fields()->Array:
	return [nick_box,pass_box,access_box]
func dismiss()->bool:
	for f in fields():
		if f.has_focus():
			f.release_focus()
			return true
	return false
func open_field(f:LineEdit):
	f.grab_focus()
	f.edit()
func setup_key():
	read_browser()
	nick_box.placeholder_text="Ник • от 3 до 20 символов"
	nick_box.max_length=20
	pass_box.placeholder_text="Пароль • от 8 символов"
	pass_box.max_length=96
	access_box.placeholder_text="Ключ S6-… из @shuzarust_bot"
	access_box.max_length=4096
	for f in fields():
		f.secret=f!=nick_box
		if f.secret:f.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_PASSWORD
		f.add_theme_font_override("font",face)
		f.add_theme_font_size_override("font_size",19)
		f.add_theme_color_override("font_color",W)
		f.hide()
		add_child(f)
	nick_box.text_submitted.connect(func(_v):open_field(pass_box))
	pass_box.text_submitted.connect(func(_v):open_field(access_box))
	access_box.text_submitted.connect(func(_v):game.start_world())
	access_box.text_changed.connect(key_changed)
	if FileAccess.file_exists("user://name6.txt"):
		nick_box.text=FileAccess.get_file_as_string("user://name6.txt").strip_edges()
		register=false
func accept_login():
	remember()
	register=false
	var f:=FileAccess.open("user://name6.txt",FileAccess.WRITE)
	if f:f.store_string(nick_box.text.strip_edges())
	dismiss()
	for field in fields():field.hide()
	pass_box.text=""
	access_box.text=""
func key_changed(raw:String):
	var gate=game.gate
	if gate.busy=="enter":return
	gate.pending=false
	var key:String=gate.extract_key(raw)
	if key.is_empty():
		gate.set_status(gate.format_error(raw),not raw.is_empty())
	else:
		if key!=raw:
			access_box.text=key
			access_box.caret_column=key.length()
		gate.set_status("Ключ введён • 35 из 35 символов")

func paste_key(raw:String):
	game.gate.pending=false
	if raw.strip_edges().is_empty():
		game.gate.set_status("Буфер пуст. Скопируй ключ из бота",true)
		return
	var key:String=game.gate.extract_key(raw)
	access_box.text=key
	if key=="":game.gate.set_status(game.gate.format_error(raw),true)
	else:key_changed(key)

func load_layout():
	var f:=ConfigFile.new()
	if f.load("user://controls.cfg")==OK:
		layout=f.get_value("touch","positions",{})
		opacity=f.get_value("touch","opacity",{})
		sensitivity=clampf(f.get_value("touch","look",1.),.3,2.5)
		desktop=f.get_value("touch","desktop",false)
func save_layout():
	var f:=ConfigFile.new()
	f.set_value("touch","positions",layout)
	f.set_value("touch","opacity",opacity)
	f.set_value("touch","look",sensitivity)
	f.set_value("touch","desktop",desktop)
	f.save("user://controls.cfg")
func set_desktop(on:bool):
	desktop=on
	save_layout()
	game.reset_input()
	game.update_mouse()
func actions()->Dictionary:
	var a:=default_actions()
	for k in layout:
		if a.has(k):
			var row:Array=layout[k]
			a[k]=[Vector2(row[0]*size.x,row[1]*size.y),row[2]]
	if page!="layout":
		if not game or not game.arena or game.arena.active() not in [0,2,3,6,7]:a.erase("extra")
		if not game or not game.arena or game.pack.blocks_aim or game.arena.active() not in [0,6,7]:a.erase("aim")
		if not game or not game.camp or game.camp.prompt=="":a.erase("context")
	return a
func open_page(key:String,id:=""):
	if page=="trade" and key!="trade" and game.arena:game.arena.world.trade.stop()
	controls_from_settings=page=="settings"
	if key=="launcher" and page not in ["settings","graphics","quit"]:panel="home"
	page=key
	if key!="craft":study_only=false
	if key=="build" and not wheel:
		wheel_back=ColorRect.new()
		wheel_back.mouse_filter=Control.MOUSE_FILTER_IGNORE
		wheel_back.show_behind_parent=true
		var mat:=ShaderMaterial.new()
		mat.shader=load("res://shaders/build_back.gdshader")
		wheel_back.material=mat
		add_child(wheel_back)
		wheel_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		wheel=preload("res://scripts/build_wheel.gd").new()
		add_child(wheel)
		wheel.setup(self)
	if wheel:
		wheel.visible=key=="build"
		wheel_back.visible=wheel.visible
		if wheel.visible:wheel.reset()
	if page!="launcher":game.gate.pending=false
	for f in fields():f.visible=page=="launcher" and panel=="connection"
	pointer=-50
	dragged=false
	turning=false
	fingers.clear()
	game.reset_input()
	game.probe.expanded=false
	buttons.clear()
	if key=="bag" or key=="storage":focus=game.selected
	if key=="storage":box_id=id
	elif key!="bag" and key!="craft":box_id=""
	if key=="graphics":game.display.begin()
	if key=="layout":edit_key="attack"
	if key=="map":
		var p:Vector3=game.player.position
		pan=-Vector2(p.x,p.z)/2000.*size.y*zoom
		update_map()
	half=false
	game.update_mouse()
	queue_redraw()
func close():
	if page=="layout":save_layout()
	if page in ["layout","graphics"] and controls_from_settings:
		open_page("settings")
		return
	if game.lobby:
		open_page("launcher")
		return
	open_page("")
	game.select_current()
	game.save_game()
func text_at(msg:String,pos:Vector2,sz:=19,ink:=W):
	draw_string(face,pos+Vector2(0,sz*.34),msg,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,ink)
func btn(key:String,msg:String,r:Rect2,base:=TILE,sz:=18):
	draw_rect(r,base)
	if r.has_point(hover):draw_rect(r,Color("ffffff18"))
	buttons[key]=r
	label(msg,r.get_center(),sz)
func tile(row:Array,pos:Vector2,key:String,on:=false,width:=60.):
	var r:=Rect2(pos,Vector2.ONE*width)
	draw_rect(r,BLUE if on else Color("373834d8") if not row.is_empty() else Color("f7ebe11c"))
	if r.has_point(hover) or (dragged and r.has_point(point)):draw_rect(r,Color("ffffff33"))
	draw_item(r,row)
	buttons[key]=r
func _draw():
	buttons.clear()
	origin=Vector2((size.x-1168.)*.5,(size.y-650.)*.5)
	if (game.lobby and page not in ["launcher","quit"]) or game.loading or game.waiting_for_world:
		var width:=maxf(size.x,size.y*2.)
		var extent:=Vector2(width,width*.5)
		draw_texture_rect(BACK,Rect2((size-extent)*.5,extent),false)
		draw_rect(Rect2(Vector2.ZERO,size),Color("231e164d"))
		if game.loading or game.waiting_for_world:
			draw_rect(Rect2(0,size.y-96,size.x,96),INK)
			text_at("ПОДКЛЮЧЕНИЕ К МИРУ" if game.waiting_for_world and not game.loading else status.to_upper(),Vector2(65,size.y-49),26)
			return
	if not game.lobby and page in ["","layout"]:
		super._draw()
		draw_meters()
		if page=="layout":draw_layout()
		return
	if page not in ["launcher","map","quit"]:
		draw_rect(Rect2(Vector2.ZERO,size),Color("171918c9"))
		if page in ["bag","craft","storage"]:
			draw_rect(Rect2(Vector2(origin.x-38,0),Vector2(1244,size.y)),Color("1d201fc5"))
	match page:
		"launcher","quit":launcher()
		"bag","craft","storage":inventory()
		"settings","graphics":settings()
		"dead":death_page()
		"map":map_page()
		"trade":game.arena.world.trade.draw_page(self)
		"build":build_page()
		"travel":
			var corner:=size*.5-Vector2(216,176)
			var tags:=["pier","large","small","cargo","close"]
			for i in tags.size():
				btn("sail/"+tags[i],["К БЕРЕГУ","БОЛЬШАЯ НЕФТЕВЫШКА","МАЛАЯ НЕФТЕВЫШКА","КАРГО","ОТМЕНА"][i],Rect2(corner+Vector2(0,i*70),Vector2(432,62)),TILE,19)
	if game.display_time>0 and page!="dead" and not game.lobby:
		label(game.notice,Vector2(size.x*.5,size.y-15.),17,ORANGE)

func build_page():
	draw_belt()
func draw_meters():
	if game.arena:game.arena.world.trade.draw_status(self)
	var v=game.life
	if v.redness>0:draw_rect(Rect2(Vector2.ZERO,size),Color(.65,.025,.015,v.redness*.38))
	if game.arena:
		var a=game.arena
		if not a.connected():
			label("ПОДКЛЮЧЕНИЕ К PvP…",size*.5,25)
			return
		if game.last_fps>0:label("%d FPS"%game.last_fps,Vector2(62,31),15,Color("f7ebe1ae"))
		if a.hit>0:
			for arm in [Vector2(1,1),Vector2(-1,-1),Vector2(-1,1),Vector2(1,-1)]:draw_line(size*.5+arm*4.,size*.5+arm*10.,Color("ff6648"),2.)
		var obj:Dictionary=game.player.aim(4.8)
		if obj.has("collider") and obj.collider.has_meta("hp"):
			label("Прочность   "+str(int(obj.collider.get_meta("hp"))),size*.5+Vector2(0,48),18)
	var x:=size.x-208.
	var y:=size.y-100.
	var vals:=[v.hp,v.water,v.kcal]
	var units:=[100.,250.,500.]
	var cols:=[Color("a5dd439f"),Color("4fb0f4b7"),Color("fb8b3993")]
	var shades:=[Color("d2ff7e"),Color("a9deff"),Color("ffaf74")]
	draw_rect(Rect2(x,y,192,84),Color("1d201fc9"))
	for i in 3:
		var top:=y+i*28.
		var w:=164.*clampf(vals[i]/units[i],0.,1.)
		draw_rect(Rect2(x,top,192,27),Color("f7ebe108"))
		if i==0 and v.regen>0:
			draw_rect(Rect2(x+25,top+3,164.*clampf((v.hp+v.regen)/100.,0.,1.),22),Color("a5dd431e"))
		draw_rect(Rect2(x+25,top+3,w,22),cols[i])
		icon(["health","cup_water","fork_and_spoon"][i],Vector2(x+13,top+14),18.,Color("f7ebe1c0"))
		label(str(ceili(vals[i])),Vector2(x+49,top+14),18,shades[i])
	if v.effect!="" or v.wet>1. or v.warm:
		var effect:String=v.effect if v.effect!="" else "Влажность  %d%%"%int(v.wet) if v.wet>1. else "Уют"
		var color:=Color("9e3428d9") if v.effect!="" else INK
		draw_rect(Rect2(x,y-32,192,28),color)
		icon({"Холод":"cold","Жара":"hot","Кровотечение":"bleeding","Уют":"light_campfire"}.get(effect,"wet" if v.effect=="" else "warning"),Vector2(x+13,y-18),17.)
		text_at(effect.to_upper(),Vector2(x+32,y-18),16)
	if game.camp.prompt!="" and page=="":
		label(("[E]   " if desktop else "")+game.camp.prompt.to_upper(),size*.5+Vector2(0,59),18)
	if not game.arena and game.pack.tier>0:label("ВЕРСТАК  "+str(game.pack.tier),Vector2(size.x*.5,size.y-112),16)
	if map_target:
		var player:Vector3=game.player.position
		var d:=map_cursor-Vector2(player.x,player.z)
		var ang:=wrapf(atan2(-d.x,-d.y)-game.player.yaw,-PI,PI)
		label("◆  %d м"%int(d.length()),Vector2(size.x*.5-clampf(rad_to_deg(ang),-45.,45.)*PX_PER_DEGREE,65),17,ORANGE)
	if not game.pack.jobs.is_empty():
		var job:Array=game.pack.jobs[0]
		label(game.pack.defs[job[0]].title+"  ·  "+str(ceili(job[1]))+" с",Vector2(175.,size.y-35),17)


# BuildPlayer-UIMainMenu: Header / Home / Servers / Connection.
var WALL:Texture2D=load("res://interface/UI.Background.Transparent.Radial.png")
const SURFACE:=Color("1d201f")
const ACTIVE_TAB:=Color("424033")
const GREEN:=Color("a9cc65")
const TAB_TEXT:=Color("a39b94")
var panel:="home"
var recent:={}
var favorites:={}
var category:="official"
func read_browser():
	var f:=ConfigFile.new()
	if f.load("user://servers.cfg")==OK:
		recent=f.get_value("browser","recent",{})
		favorites=f.get_value("browser","stars",{})
func save_browser():
	if OS.get_cmdline_user_args().has("temp"):return
	var f:=ConfigFile.new()
	f.set_value("browser","recent",recent)
	f.set_value("browser","stars",favorites)
	f.save("user://servers.cfg")
func remember():
	var g=game.gate
	if g.servers.is_empty() or not game.online:return
	var server:Dictionary=g.servers[g.selected]
	recent={server.id:server.name}
	save_browser()
func navigate(dest:String):
	dismiss()
	game.gate.pending=false
	panel=dest
	buttons.clear()
	for f in fields():f.visible=dest=="connection" and page=="launcher"
	queue_redraw()
func launcher_back():
	if panel=="connection":navigate("servers")
	elif panel=="servers":navigate("home")
	else:open_page("quit")
func confirm_menu():
	if panel=="home":navigate("servers")
	elif panel=="servers" and buttons.has("connect"):navigate("connection")
	elif panel=="connection":game.start_world()
func menu_item(key:String,title:String,sprite:String,r:Rect2,selected:=false):
	var ink:=W if selected or r.has_point(hover) else TAB_TEXT
	buttons[key]=r
	if selected or r.has_point(hover):draw_rect(r,ACTIVE_TAB if selected else TILE)
	if sprite!="":icon(sprite,r.position+Vector2(27,r.size.y*.5),27,ink)
	text_at(title,r.position+Vector2(50 if sprite!="" else 16,r.size.y*.5),19,ink)
func island_rect(rect:Rect2):
	var extent:=BACK.get_size()
	var part:=rect.size/maxf(rect.size.x/extent.x,rect.size.y/extent.y)
	draw_texture_rect_region(BACK,rect,Rect2((extent-part)*.5,part))
func population(row:Dictionary)->String:
	return "%d / %d"%[int(row.get("pvp",row.players)),int(row.max_players)]
func launcher():
	var g=game.gate
	var x:=maxf(64.,(size.x-1520.)*.5)
	var right:=size.x-x
	var h:=size.y-96.
	var body:=Rect2(x,80,right-x,h)
	draw_rect(Rect2(Vector2.ZERO,size),Color("3c392ff9"))
	draw_texture_rect(WALL,Rect2(0,64,size.x,size.y-64),false,Color("4d483cf3"))
	draw_rect(Rect2(0,0,size.x,64),SURFACE)
	var logo:=Rect2(x,4,246,56)
	buttons["home_menu"]=logo
	if panel=="home" or logo.has_point(hover):draw_rect(logo,ACTIVE_TAB)
	draw_texture_rect(BRAND,Rect2(x+10,10,44,44),false)
	text_at("SHUZARUST",Vector2(x+64,32),32)
	menu_item("servers","ИГРАТЬ","rust",Rect2(x+250,4,153,56),panel!="home")
	menu_item("settings","НАСТРОЙКИ","gear",Rect2(x+405,4,187,56))
	menu_item("exit","ВЫЙТИ","exit",Rect2(x+595,4,140,56))
	text_at("ЗБТ   /   0.6.3b",Vector2(right-300,32),16,TAB_TEXT)
	var tg:=Rect2(right-168,4,168,56)
	buttons["channel"]=tg
	if tg.has_point(hover):draw_rect(tg,TILE)
	var a:=tg.position+Vector2(17,17)
	draw_colored_polygon(PackedVector2Array([a+Vector2(0,11),a+Vector2(28,0),a+Vector2(23,23),a+Vector2(13,16),a+Vector2(23,6),a+Vector2(9,14)]),Color("82c6f6"))
	text_at("TELEGRAM",a+Vector2(39,11),18,Color("82c6f6"))
	var server:Dictionary={} if g.servers.is_empty() else g.servers[g.selected]
	if panel=="home":
		draw_home(body,server)
	elif panel=="servers":
		draw_servers(body,server)
	else:draw_connection(body,server)
	if page=="quit":
		buttons.clear()
		draw_rect(Rect2(Vector2.ZERO,size),Color("101110cc"))
		draw_rect(Rect2(size*.5-Vector2(255,100),Vector2(510,200)),SURFACE)
		label("ВЫЙТИ ИЗ ИГРЫ?",size*.5-Vector2(0,46),25)
		btn("close","НАЗАД",Rect2(size*.5+Vector2(-225,4),Vector2(216,60)))
		btn("quitnow","ВЫЙТИ",Rect2(size*.5+Vector2(8,4),Vector2(216,60)),DANGER)
func draw_home(b:Rect2,row:Dictionary):
	var o:=b.position
	var g=game.gate
	draw_rect(Rect2(o,Vector2(360,b.size.y)),SURFACE)
	draw_rect(Rect2(o,Vector2(360,128)),Color("2b2924"))
	draw_texture_rect(BRAND,Rect2(o+Vector2(16,18),Vector2(48,48)),false)
	var nick:=nick_box.text.strip_edges()
	draw_string(face,o+Vector2(79,42),nick if nick!="" else "Гость",HORIZONTAL_ALIGNMENT_LEFT,263,24,W)
	text_at("Закрытое тестирование",o+Vector2(80,60),16,PALE)
	menu_item("graphics","ГРАФИКА","",Rect2(o+Vector2(0,79),Vector2(168,48)))
	text_at("Своя" if game.display.custom else levels[game.display.profile],o+Vector2(184,103),17,PALE)
	icon("arrow_right",o+Vector2(329,103),18.,PALE)
	buttons["graphics"]=Rect2(o+Vector2(0,79),Vector2(360,48))
	icon("history_servers",o+Vector2(28,164),24,TAB_TEXT)
	text_at("НЕДАВНИЕ СЕРВЕРЫ",o+Vector2(50,164),17,TAB_TEXT)
	draw_rect(Rect2(o+Vector2(16,186),Vector2(328,1)),TILE)
	if recent.is_empty():
		text_at("Пока нет подключений",o+Vector2(16,220),18,PALE)
	else:
		var id:String=recent.keys()[0]
		var r:=Rect2(o+Vector2(10,198),Vector2(340,73))
		draw_rect(r,TILE)
		draw_string(face,r.position+Vector2(10,28),recent[id],HORIZONTAL_ALIGNMENT_LEFT,320,18,W)
		var found:=false
		for i in g.servers.size():
			if g.servers[i].id==id:
				buttons["recent/"+str(i)]=r
				text_at(population(g.servers[i])+"   •   Подключиться",r.position+Vector2(10,50),16,GREEN)
				found=true
		if not found:text_at("Нет в списке",r.position+Vector2(10,50),16,PALE)
	btn("find","НАЙТИ ИГРУ",Rect2(o+Vector2(16,b.size.y-72),Vector2(328,56)),Color("59762f"),22)
	var news:=Rect2(o+Vector2(376,0),b.size-Vector2(376,0))
	draw_rect(news,SURFACE)
	var cover:=Rect2(news.position,Vector2(news.size.x,news.size.y-163))
	island_rect(cover)
	draw_rect(Rect2(cover.position+Vector2(22,22),Vector2(201,36)),Color("ad4028"))
	text_at("ОБНОВЛЕНИЕ   0.6.3b",cover.position+Vector2(36,40),18)
	var n:=Vector2(news.position.x+24,cover.end.y)
	text_at("ОСТРОВ",n+Vector2(0,39),37)
	text_at("Закрытый тест   /   Торговля и безопасные зоны",n+Vector2(0,76),19,PALE)
	draw_rect(Rect2(n+Vector2(0,100),Vector2(news.size.x-48,1)),TILE)
	if row.is_empty() or g.error:text_at(g.status,n+Vector2(0,131),17,ORANGE if g.error else PALE)
	else:
		text_at(row.name,n+Vector2(0,131),19)
		text_at(population(row),Vector2(news.end.x-235,n.y+131),18,GREEN)
	btn("refresh","ОБНОВИТЬ",Rect2(news.end-Vector2(148,55),Vector2(132,45)),TILE,16)
func draw_servers(b:Rect2,row:Dictionary):
	var g=game.gate
	var o:=b.position
	draw_rect(b,SURFACE)
	for i in 4:
		var key:String=["official","favorites","history","solo"][i]
		menu_item("filter/"+key,["ОФИЦИАЛЬНЫЕ","ИЗБРАННОЕ","ИСТОРИЯ","СВОЙ МИР"][i],["rust","favourite_servers","history_servers","home"][i],Rect2(o+Vector2(8,8+i*56),Vector2(249,54)),category==key)
	var base:=Vector2(o.x+8,b.end.y-201)
	text_at("ПОДКЛЮЧЕНИЕ",base+Vector2(8,16),16,TAB_TEXT)
	menu_item("local","ХОСТ","lan_servers",Rect2(base+Vector2(0,34),Vector2(249,49)),not g.remote)
	menu_item("remote","ИНТЕРНЕТ","community_servers",Rect2(base+Vector2(0,86),Vector2(249,49)),g.remote)
	btn("address","ВСТАВИТЬ АДРЕС",Rect2(base+Vector2(0,142),Vector2(249,51)),TILE,16)
	var p:=o+Vector2(265,8)
	var w:=b.size.x-273.
	draw_rect(Rect2(p,Vector2(w,b.size.y-16)),Color("111312"))
	text_at("НАЗВАНИЕ",p+Vector2(62,24),17,TAB_TEXT)
	text_at("КАРТА",p+Vector2(w-313,24),17,TAB_TEXT)
	text_at("ИГРОКИ",p+Vector2(w-108,24),17,TAB_TEXT)
	var shown:=0
	for i in g.servers.size():
		var s:Dictionary=g.servers[i]
		if (category=="history" and not recent.has(s.id)) or (category=="favorites" and not favorites.has(s.id)):continue
		var r:=Rect2(p+Vector2(0,48+shown*62),Vector2(w,60))
		shown+=1
		draw_rect(r,Color("1f6ba0") if g.selected==i else TILE)
		if category!="solo":
			buttons["star/"+str(i)]=Rect2(r.position,Vector2(55,60))
			icon("favourite_servers",r.position+Vector2(28,30),29,ORANGE if favorites.has(s.id) else Color(W,.5))
		buttons["join/"+str(i)]=Rect2(r.position+Vector2(55,0),Vector2(w-55,60))
		draw_string(face,r.position+Vector2(62,37),s.name if game.online else "Локальное сохранение",HORIZONTAL_ALIGNMENT_LEFT,w-391,20,W)
		text_at("Остров   2 × 2 км",r.position+Vector2(w-313,30),18)
		text_at(population(s) if game.online else "1",r.position+Vector2(w-108,30),19)
	if shown==0:
		label(g.status if row.is_empty() else "В списке пока нет серверов",p+Vector2(w*.5,137),19,ORANGE if g.error else PALE)
	else:
		var desc:="PvP    /    Добыча ×%d"%int(row.get("loot_multiplier",1)) if game.online else "Одиночная игра   /   Требуется вход"
		text_at(desc,Vector2(p.x+16,b.end.y-113),18,PALE)
		btn("connect","ПОДКЛЮЧИТЬСЯ",Rect2(b.end-Vector2(263,80),Vector2(247,56)),ACCENT,20)
	if g.error and not row.is_empty():text_at(g.status,Vector2(p.x+16,b.end.y-159),17,ORANGE)
	btn("refresh","ОБНОВИТЬ",Rect2(p.x+16,b.end.y-80,163,56),TILE)
	btn("home_back","НАЗАД",Rect2(p.x+187,b.end.y-80,131,56),TILE)
func draw_connection(b:Rect2,row:Dictionary):
	var g=game.gate
	var o:=b.get_center()-Vector2(534,261)
	draw_rect(Rect2(o,Vector2(1068,522)),SURFACE)
	island_rect(Rect2(o+Vector2(8,8),Vector2(512,256)))
	text_at(row.get("name","Сервер недоступен") if game.online else "Свой мир",o+Vector2(20,301),24)
	if not row.is_empty() and game.online:
		text_at("Остров    /    Добыча ×%d    /    %s"%[int(row.get("loot_multiplier",1)),population(row)],o+Vector2(20,344),18,PALE)
	text_at("Один ключ доступа на одно устройство",o+Vector2(20,403),18,PALE)
	btn("servers_back","К СЕРВЕРАМ",Rect2(o+Vector2(16,445),Vector2(218,57)))
	btn("bot","ПОЛУЧИТЬ КЛЮЧ",Rect2(o+Vector2(242,445),Vector2(270,57)),BLUE)
	var p:=o+Vector2(557,17)
	btn("login","ВХОД",Rect2(p,Vector2(199,52)),ACTIVE_TAB if not register else TILE)
	btn("register","РЕГИСТРАЦИЯ",Rect2(p+Vector2(205,0),Vector2(275,52)),ACTIVE_TAB if register else TILE)
	text_at("УЧЁТНАЯ ЗАПИСЬ",p+Vector2(0,83),16,PALE)
	text_at("HTTPS",p+Vector2(428,83),16,GREEN)
	nick_box.position=p+Vector2(0,103)
	pass_box.position=p+Vector2(0,168)
	nick_box.size=Vector2(480,56)
	pass_box.size=nick_box.size
	text_at("ДОСТУП К ЗБТ",p+Vector2(0,251),16,PALE)
	access_box.position=p+Vector2(0,272)
	access_box.size=Vector2(339,56)
	btn("paste","ВСТАВИТЬ",Rect2(p+Vector2(346,272),Vector2(134,56)),TILE,17)
	var checking:bool=g.busy=="enter" or g.pending
	draw_rect(Rect2(p+Vector2(0,344),Vector2(480,53)),DANGER if g.error else INSET)
	label(g.status,p+Vector2(240,370),17,W if g.error else PALE)
	btn("play","ПРОВЕРКА…" if checking else ("СОЗДАТЬ АККАУНТ И ВОЙТИ" if register else "ВОЙТИ НА СЕРВЕР"),Rect2(p+Vector2(0,416),Vector2(480,69)),BLUE if checking else ACCENT,22)

func settings():
	var o:=origin
	draw_rect(Rect2(o,Vector2(1168,644)),INK)
	draw_rect(Rect2(o,Vector2(1168,60)),TILE)
	text_at("НАСТРОЙКИ",o+Vector2(25,30),25)
	btn("close","НАЗАД",Rect2(o+Vector2(1020,4),Vector2(143,52)))
	var graph:=page=="graphics"
	for i in 2:
		var p:=o+Vector2(18,87+i*63)
		btn(["settings","graphics"][i],["УПРАВЛЕНИЕ","ГРАФИКА"][i],Rect2(p,Vector2(235,57)),BLUE if (i==1)==graph else TILE,19)
		icon(["gear","study"][i],p+Vector2(25,28),23.)
	if not game.lobby:
		if not game.arena:btn("save","СОХРАНИТЬ",Rect2(o+Vector2(18,499),Vector2(235,54)))
		if game.arena and game.arena.connected():
			text_at("Игроки   %d / 50"%game.arena.online_count,o+Vector2(28,456),18,PALE)
			text_at("Устранения   %d"%int(game.arena.state.score),o+Vector2(28,489),18,PALE)
			text_at("Добыча   ×%d"%game.arena.loot_rate,o+Vector2(28,522),18,PALE)
		btn("leave","ГЛАВНОЕ МЕНЮ",Rect2(o+Vector2(18,562),Vector2(235,58)),DANGER)
	o.x+=282
	if graph:
		var cfg=game.display
		for i in levels.size():
			btn("preset"+str(i),levels[i].to_upper(),Rect2(o+Vector2(i*216,87),Vector2(210,52)),ACCENT if cfg.staged==cfg.LEVELS[i] else TILE)
		for i in cfg.OPTIONS.size():
			var row:Array=cfg.OPTIONS[i]
			var pos:=o+Vector2(0,151+i*57)
			var idx:int=cfg.staged[i]
			draw_rect(Rect2(pos,Vector2(857,51)),Color("ffffff07"))
			text_at(row[0],pos+Vector2(14,25),20)
			btn("dec"+str(i),"−",Rect2(pos+Vector2(290,0),Vector2(57,51)),TILE,25)
			btn("inc"+str(i),"+",Rect2(pos+Vector2(800,0),Vector2(57,51)),TILE,25)
			var bar:=Rect2(pos+Vector2(351,0),Vector2(301,51))
			buttons["bar"+str(i)]=bar
			for j in row[1].size():
				var w:float=bar.size.x/row[1].size()
				draw_rect(Rect2(bar.position+Vector2(w*j+3,17),Vector2(w-5,18)),Color("839f50") if j<=idx else TILE)
			label(row[2][idx],pos+Vector2(725,26),19,ORANGE if idx!=cfg.current[i] else W)
		text_at("Выше 100% растёт нагрузка на GPU и память" if cfg.OPTIONS[0][1][cfg.staged[0]]>1. else "Выбери значение на шкале или нажми − и +",o+Vector2(14,592),18,PALE)
		btn("apply","ПРИМЕНИТЬ",Rect2(o+Vector2(604,562),Vector2(253,58)),ACCENT,21)
		return
	text_at("УСТРОЙСТВО ВВОДА",o+Vector2(8,112),19,PALE)
	btn("touch","СЕНСОРНЫЙ ЭКРАН",Rect2(o+Vector2(0,139),Vector2(420,59)),BLUE if not desktop else TILE)
	btn("mouse","КЛАВИАТУРА И МЫШЬ",Rect2(o+Vector2(430,139),Vector2(427,59)),BLUE if desktop else TILE)
	text_at("Чувствительность обзора",o+Vector2(9,248),21)
	btn("less","−",Rect2(o+Vector2(490,222),Vector2(74,53)),TILE,25)
	label("%.1f ×"%sensitivity,o+Vector2(676,248),22)
	btn("more","+",Rect2(o+Vector2(783,222),Vector2(74,53)),TILE,25)
	if desktop:
		var lines:=["WASD    Движение","Shift    Бег     /     Ctrl    Присед","Пробел    Прыжок","Мышь    Обзор     /     ЛКМ    Удар","E    Взаимодействие","Tab    Инвентарь     /     Q    Крафт","G, M    Карта     /     Esc    Меню","1 – 6, колесо    Выбор слота","ПКМ    Использовать или переложить","F1    Вернуть сенсорные кнопки"]
		for i in lines.size():text_at(lines[i],o+Vector2(10+(i/5)*432,338+(i%5)*52),20)
	else:
		btn("layout","НАСТРОИТЬ КНОПКИ",Rect2(o+Vector2(0,315),Vector2(420,64)),ACCENT if not game.lobby else TILE,20)
		if game.lobby:
			buttons.erase("layout")
			text_at("Редактор доступен в игре",o+Vector2(447,346),18,PALE)
		text_at("Слева веди палец для движения, справа — для обзора.",o+Vector2(8,432),20)
		text_at("Удерживай удар, чтобы бить непрерывно. Веди палец, чтобы целиться.",o+Vector2(8,476),20)
	text_at("Настройки управления сохраняются автоматически",o+Vector2(8,605),17,PALE)


func inventory():
	var o:=origin
	var inv=game.pack
	var craft:=page=="craft"
	btn("bag" if craft else "craft","ИНВЕНТАРЬ    ›" if craft else "КРАФТ    ›",Rect2(o+Vector2(456,0),Vector2(256,50)),TILE,20)
	btn("close","ЗАКРЫТЬ   ×",Rect2(o+Vector2(1020,0),Vector2(148,50)))
	if craft:
		if study_only:text_at("ИССЛЕДОВАНИЯ    •    %d скрапа"%inv.count("scrap"),o+Vector2(10,26),19,ORANGE)
		recipes(o)
		return
	if not portrait:
		portrait=Wardrobe.new()
		add_child(portrait)
	portrait.show_gear(inv.gear)
	var pos:=o+Vector2(0,57)
	draw_rect(Rect2(pos,Vector2(380,585)),Color("1d201f75"))
	text_at(nick_box.text if nick_box.text!="" else "ВЫЖИВШИЙ",pos+Vector2(18,22),23)
	label(game.life.time_string(),pos+Vector2(336,22),17,PALE)
	draw_texture_rect(portrait.get_texture(),Rect2(pos+Vector2(35,32),Vector2(310,451)),false)
	buttons["turn"]=Rect2(pos+Vector2(3,42),Vector2(374,433))
	for i in 3:
		var line:=pos+Vector2(17,365+33*i)
		draw_rect(Rect2(line-Vector2(0,13),Vector2(97,27)),Color("1b1c1ecc"))
		icon(["clothing","cold","hot"][i],line+Vector2(16,0),18.,PALE)
		text_at(["%d%%"%roundi(inv.protection*100),"+%d°C"%int(inv.heat),"%d°C"%int(game.life.temp)][i],line+Vector2(34,0),16)
	text_at("СНАРЯЖЕНИЕ",pos+Vector2(4,481),17,PALE)
	for i in inv.gear.size():
		var p:=pos+Vector2(3+i*54,502)
		tile(inv.gear[i],p,"wear"+str(i),false,51.)
		if inv.gear[i].is_empty():
			var key:String=["burlap.shirt","pants","burlap.shoes","hat.cap","burlap.gloves","mask.bandana","wood.armor.jacket"][i]
			draw_texture_rect(inv.icons[key],Rect2(p+Vector2(7,7),Vector2(37,37)),false,Color("ffffff29"))
	item_page(o+Vector2(394,58))
	text_at("ИНВЕНТАРЬ",o+Vector2(394,298),20)
	if inv.tier>0:text_at("ВЕРСТАК   "+str(inv.tier),o+Vector2(667,298),17,PALE)
	for i in 30:
		var p:=o+Vector2(394+(i%6)*64,318+(4 if i<6 else i/6-1)*64+(10 if i<6 else 0))
		tile(inv.slots[i],p,"slot"+str(i),i==focus)
		if i<6:label(str(i+1),p+Vector2(9,10),13,Color("f7ebe193"))
	var right:=o+Vector2(788,58)
	if page=="storage":
		draw_rect(Rect2(right,Vector2(380,585)),INSET)
		storage(right)
	else:quickcraft(right)
	if dragged and not turning and focus>=0:draw_item(Rect2(point-Vector2(39,39),Vector2(78,78)),inv.slots[focus])

func item_page(o:Vector2):
	var inv=game.pack
	var k:String=inv.get_id(focus)
	draw_rect(Rect2(o,Vector2(380,215)),INSET)
	if k=="":
		label("ВЫБЕРИ ПРЕДМЕТ",o+Vector2(190,107),18,PALE)
		return
	var d:Dictionary=inv.defs[k]
	draw_rect(Rect2(o,Vector2(380,43)),TILE)
	text_at(d.title.to_upper(),o+Vector2(14,22),19)
	draw_item(Rect2(o+Vector2(8,49),Vector2(95,95)),inv.slots[focus])
	text_at("Количество    "+str(int(inv.slots[focus][1])),o+Vector2(112,72),18,PALE)
	if d.has("effects"):
		var line:=0
		for j in d.effects:
			if j in ["0","1","6","7"]:
				text_at(str(int(d.effects[j]))+{"0":" ккал","1":" воды","6":" здоровья","7":" здоровья постепенно"}[j],o+Vector2(112,99+line*22),16,Color("afcb7c"))
				line+=1
	elif k in game.IDS:text_at("Прочность    %d%%"%ceili(100.*inv.slots[focus][2]/d.condition),o+Vector2(112,111),18,PALE)
	elif d.stack>1:text_at("В стопке до "+str(int(d.stack)),o+Vector2(112,111),17,PALE)
	var action:="В руки" if k in game.IDS or (game.arena and k in game.arena.KIT) else "Надеть" if inv.CLOTHES.has(k) else "Установить" if k in inv.PLACED else "Использовать" if d.has("portion") else ""
	if action!="":btn("use",action,Rect2(o+Vector2(6,155),Vector2(136,53)),ACCENT,17)
	if inv.slots[focus][1]>1:btn("half","Пополам",Rect2(o+Vector2(147,155),Vector2(106,53)),BLUE if half else TILE,17)
	btn("drop","Выложить",Rect2(o+Vector2(258,155),Vector2(116,53)),TILE,17)

func queue(o:Vector2):
	var inv=game.pack
	text_at("ОЧЕРЕДЬ",o+Vector2(0,0),18,PALE)
	if inv.jobs.is_empty():
		text_at("Пусто",o+Vector2(0,48),18,PALE)
	for i in inv.jobs.size():
		var job:Array=inv.jobs[i]
		var p:=o+Vector2(i*70,24)
		tile([job[0],1,100],p,"job"+str(i))
		label(str(ceili(job[1]))+" с",p+Vector2(30,52),16)
	if inv.craft_note!="" and not inv.jobs.is_empty():text_at(inv.craft_note,o+Vector2(107,0),16,ORANGE)
func locked(k:String)->bool:
	var d:Dictionary=game.pack.defs[k]
	return game.arena!=null and d.get("tier",0)>0 and not d.get("known",true) and k not in game.pack.learned
func can_make(k:String)->bool:
	if locked(k):return false
	var inv=game.pack
	var d:Dictionary=inv.defs[k]
	if inv.tier<d.get("tier",0):return false
	for item in d.recipe:
		if inv.count(item)<d.recipe[item]:return false
	return true
func quickcraft(o:Vector2):
	draw_rect(Rect2(o+Vector2(0,175),Vector2(380,47)),TILE)
	text_at("БЫСТРЫЙ КРАФТ",o+Vector2(14,198),20)
	icon("tools",o+Vector2(351,198),26.,PALE)
	var n:=0
	for k in game.pack.all_recipes:
		if n==20:break
		if not can_make(k):continue
		var p:=o+Vector2(2+(n%6)*63,233+n/6*63)
		tile([k,int(game.pack.defs[k].get("count",1)),game.pack.defs[k].condition],p,"quick/"+k,false,60.)
		n+=1
	if not n:
		text_at("Здесь появятся предметы, которые",o+Vector2(10,270),19,PALE)
		text_at("можно создать из твоих ресурсов.",o+Vector2(10,300),19,PALE)
		btn("craftList","ОТКРЫТЬ РЕЦЕПТЫ",Rect2(o+Vector2(10,344),Vector2(344,56)),TILE)
	if not game.pack.jobs.is_empty():queue(o+Vector2(8,498))
	if box_id!="" and game.camp.structures.has(box_id):btn("container","ОБЪЕКТ",Rect2(o+Vector2(18,415),Vector2(344,46)))

func choose_sheet(index:int):
	sheet=index
	visible_recipes.clear()
	recipe=""
	queue_redraw()
func recipes(o:Vector2):
	var inv=game.pack
	o.y+=66
	var rows:Array=inv.all_recipes if tab==0 else inv.GROUPS[tab]
	var filtered:Array=[]
	for key in rows:
		if study_only and not locked(key) and key!=recipe:continue
		if tier_filter<0 or int(inv.defs[key].tier)==tier_filter:filtered.append(key)
	var pages:=maxi(1,ceili(filtered.size()/float(PER_PAGE)))
	sheet=clampi(sheet,0,pages-1)
	visible_recipes=filtered.slice(sheet*PER_PAGE,(sheet+1)*PER_PAGE)
	for i in inv.CATEGORIES.size():
		var number:int=inv.all_recipes.size() if i==0 else inv.GROUPS[i].size()
		if study_only:
			number=0
			for key in (inv.all_recipes if i==0 else inv.GROUPS[i]):
				if locked(key) and (tier_filter<0 or int(inv.defs[key].tier)==tier_filter):number+=1
		var r:=Rect2(o+Vector2(0,i*48),Vector2(194,44))
		btn("tab"+str(i),"",r,BLUE if tab==i else TILE)
		text_at(inv.GROUP_NAMES[i],r.position+Vector2(10,22),16)
		label(str(number),r.position+Vector2(172,22),15,PALE)
	var x:=o+Vector2(204,0)
	for i in 5:
		var w:=92.
		if study_only and i==1:btn("allRecipes","КРАФТ",Rect2(x+Vector2(w,0),Vector2(w-3,44)),TILE,15);continue
		btn("level"+str(i),["ВСЕ","ВРУЧНУЮ","ВЕРСТАК I","ВЕРСТАК II","ВЕРСТАК III"][i],Rect2(x+Vector2(i*w,0),Vector2(w-3,44)),BLUE if tier_filter==i-1 else TILE,15)
	for i in visible_recipes.size():
		var key:String=visible_recipes[i]
		var item:Dictionary=inv.defs[key]
		if not recipe in visible_recipes:recipe=visible_recipes[0]
		var p:=x+Vector2(i%6*77,52+i/6*77)
		tile([key,int(item.count),item.condition],p,"bp"+str(i),key==recipe,73.)
		if locked(key):
			draw_rect(Rect2(p,Vector2(73,73)),Color("11111171"))
			icon("study",p+Vector2(58,14),20.,ORANGE)
		elif not can_make(key):draw_rect(Rect2(p,Vector2(73,73)),Color("11111150"))
		else:icon("check",p+Vector2(58,14),20.,Color("bcde84"))
		if item.tier>0:
			draw_rect(Rect2(p,Vector2(21,21)),INK)
			label(["","I","II","III"][int(item.tier)],p+Vector2(10,10),15,Color("d1deac") if item.tier<=inv.tier else ORANGE)
	btn("sheetback","‹",Rect2(x+Vector2(0,440),Vector2(84,42)),TILE,26)
	btn("sheetnext","›",Rect2(x+Vector2(377,440),Vector2(80,42)),TILE,26)
	label("%d / %d     •     %d рецептов"%[sheet+1,pages,filtered.size()],x+Vector2(230,461),17,PALE)
	queue(x+Vector2(0,498))
	if filtered.is_empty():
		label("В этой категории нет таких рецептов",x+Vector2(230,213),18,PALE)
		return
	var d:Dictionary=inv.defs[recipe]
	var side:=o+Vector2(674,0)
	draw_rect(Rect2(side,Vector2(494,573)),INK)
	draw_rect(Rect2(side,Vector2(494,55)),TILE)
	text_at(d.title.to_upper(),side+Vector2(18,28),18 if d.title.length()>30 else 22)
	draw_item(Rect2(side+Vector2(14,67),Vector2(130,130)),[recipe,int(d.get("count",1)),d.condition])
	text_at("Время   %d с"%int(d.time),side+Vector2(170,108),21)
	text_at("Вручную" if not d.get("tier",0) else "Верстак "+str(int(d.tier)),side+Vector2(170,148),20,PALE if inv.tier>=d.get("tier",0) else ORANGE)
	text_at("РЕСУРС",side+Vector2(18,232),17,PALE)
	text_at("ЕСТЬ   /   НУЖНО",side+Vector2(343,232),17,PALE)
	var y:=255
	for k in d.recipe:
		draw_rect(Rect2(side+Vector2(12,y),Vector2(470,46)),TILE)
		draw_texture_rect(inv.icons[k],Rect2(side+Vector2(17,y+3),Vector2(40,40)),false)
		text_at(inv.defs[k].title,side+Vector2(64,y+23),17)
		label("%d   /   %d"%[inv.count(k),d.recipe[k]],side+Vector2(403,y+23),18,Color("bfda88") if inv.count(k)>=d.recipe[k] else ORANGE)
		y+=50
	if locked(recipe):
		var price:int=[0,75,300,1000][int(d.tier)]
		btn("study","ИЗУЧИТЬ   •   %d МЕТАЛЛОЛОМА"%price,Rect2(side+Vector2(13,495),Vector2(468,62)),ACCENT if game.pack.tier>=d.tier and game.pack.count("scrap")>=price else TILE,20)
	elif study_only:btn("known","ИЗУЧЕНО   •   К РЕЦЕПТУ",Rect2(side+Vector2(13,495),Vector2(468,62)),BLUE,20)
	else:btn("start","СОЗДАТЬ    ×"+str(int(d.get("count",1))),Rect2(side+Vector2(13,495),Vector2(468,62)),ACCENT if can_make(recipe) else TILE,22)
	text_at("За один раз   ×%d"%int(d.count),side+Vector2(170,180),17,PALE)

func storage(o:Vector2):
	if not game.camp.structures.has(box_id):return
	var s:Dictionary=game.camp.structures[box_id]
	text_at(game.pack.defs[s.kind].title.to_upper(),o+Vector2(18,30),21)
	for i in 16:
		tile(s.items[i] if i<s.items.size() else [],o+Vector2(18+i%4*87,65+i/4*87),"take"+str(i),false,81.)
	if s.kind in ["autoturret","flameturret"]:
		btn("ignite","Выключить" if s.active else "Включить",Rect2(o+Vector2(18,429),Vector2(154,62)),ACCENT)
		text_at("Патроны 5.56" if s.kind=="autoturret" else "Топливо НК",o+Vector2(186,462),18,ORANGE)
	elif s.kind not in ["box.wooden","cupboard.tool"]:
		btn("ignite","Погасить" if s.active else "Зажечь",Rect2(o+Vector2(18,429),Vector2(154,62)),ACCENT)
		text_at("Топливо   %d с"%ceili(s.burn),o+Vector2(186,448),16,PALE)
		text_at("Дерево + руда" if s.kind=="furnace" else "Дерево + мясо",o+Vector2(186,473),17,ORANGE)
	btn("put","Положить",Rect2(o+Vector2(18,509),Vector2(168,57)),BLUE)
	btn("all","Забрать всё",Rect2(o+Vector2(193,509),Vector2(168,57)))

func stick_radius()->float:return float(actions().stick[1])
func draw_layout():
	var a:=actions()
	var p:Vector2=a[edit_key][0]
	var r:float=a[edit_key][1]
	draw_arc(p,r+6,0,TAU,64,ORANGE,4,true)
	var x:=size.x*.5-455.
	var y:=92. if p.y>240. else size.y-250.
	draw_rect(Rect2(x,y,910,113),Color("191c1bf6"))
	text_at("ПЕРЕТАЩИ КНОПКУ     /     "+menu_labels[edit_key].to_upper(),Vector2(x+16,y+23),17)
	btn("smaller","−",Rect2(x+16,y+47,57,50))
	label("Размер  %d"%int(r*2),Vector2(x+147,y+72),17)
	btn("bigger","+",Rect2(x+220,y+47,57,50))
	btn("dimmer","−",Rect2(x+295,y+47,57,50))
	label("Видимость  %d%%"%roundi(alpha_for(edit_key)*100.),Vector2(x+430,y+72),17)
	btn("brighter","+",Rect2(x+510,y+47,57,50))
	btn("reset","Сбросить",Rect2(x+588,y+47,135,50))
	btn("done","Готово",Rect2(x+733,y+47,161,50),ACCENT)
func death_page():
	label("Вы погибли",size*.5-Vector2(0,155),44)
	label(game.life.cause+("   ·   Новый комплект через 2 с" if game.arena else "   ·   Вещи остались в сумке на месте гибели"),size*.5-Vector2(0,86),21,PALE)
	btn("revive","Возродиться на острове",Rect2(size*.5-Vector2(215,5),Vector2(430,74)),BLUE,22)
	if game.camp.structures.has(game.camp.bed):btn("bed","У спального мешка",Rect2(size*.5+Vector2(-215,86),Vector2(430,74)),ACCENT,21)

func update_map():
	map_side=size.y*zoom
	var lim:=(Vector2.ONE*map_side-size).max(Vector2.ZERO)*.5
	pan=pan.clamp(-lim,lim)
	map_pos=(size-Vector2.ONE*map_side)*.5+pan
func zoom_by(amount:float,pivot:Vector2):
	var new:=clampf(zoom*amount,1.,6.)
	var offset:=pivot-size*.5
	pan=offset-(offset-pan)*new/zoom
	zoom=new
	update_map()
func project_map(x:float,z:float)->Vector2:
	return map_pos+(Vector2(x,z)/2000.+Vector2(.5,.5))*map_side
func map_page():
	update_map()
	draw_rect(Rect2(Vector2.ZERO,size),Color("1a4055"))
	if not MAP:MAP=load("res://world7/map.png" if game.online else "res://island/map.png")
	draw_texture_rect(MAP,Rect2(map_pos,Vector2.ONE*map_side),false)
	if routes.is_empty():
		for route in game.terrain.info.paths:
			if not route.name.begins_with("Road"):continue
			var points:=PackedVector2Array()
			for p in route.nodes:points.append(Vector2(p[0],p[2])/2000.+Vector2(.5,.5))
			if points.size()>1:routes.append(points)
	draw_set_transform(map_pos,0.,Vector2.ONE*map_side)
	for route in routes:draw_polyline(route,Color("e9d5a5b5"),1.6/map_side,true)
	draw_set_transform(Vector2.ZERO)
	var step:=map_side/14.
	for i in 15:
		var pos:=map_pos+Vector2.ONE*i*step
		draw_line(Vector2(pos.x,map_pos.y),Vector2(pos.x,map_pos.y+map_side),Color("15181149"),1.)
		draw_line(Vector2(map_pos.x,pos.y),Vector2(map_pos.x+map_side,pos.y),Color("15181149"),1.)
		if i==14:continue
		for j in 14:
			var mid:=map_pos+Vector2(i+.5,j+.5)*step
			if Rect2(Vector2.ZERO,size).has_point(mid):label(String.chr(65+i)+str(j),mid,14,Color("f0edcc9e"))
	var names:={"cave_small_easy":"Пещера","cave_medium_easy":"Пещера","powerplant_1":"Электростанция","radtown_small_3":"Канализация","military_tunnel_1":"Военные тоннели","oilrig_1":"Б. нефтевышка","oilrig_2":"М. нефтевышка","airfield_1":"Аэродром","launch_site_1":"Космодром","gas_station_1":"АЗС","supermarket_1":"Супермаркет","harbor_2":"Порт","harbor_1":"Гавань","lighthouse":"Маяк","compound":"Город","bandit_town":"Лагерь","sphere_tank":"Сфера","warehouse":"Склад","water_treatment_plant_1":"Очистные","mining_quarry_c":"Карьер","mining_quarry_b":"Карьер"}
	if game.arena and game.town.vessel:
		var vessel:Vector3=game.town.vessel.position
		label("КАРГО",project_map(vessel.x,vessel.z),16,ORANGE)
		label("ТРАНСФЕР",project_map(165,190),14,PALE)
	for p in game.town.places:
		if names.has(p[0]):
			var spot:=project_map(p[1],p[3])
			draw_circle(spot,3,INK)
			label(names[p[0]].to_upper(),spot-Vector2(0,13),16)
	if game.arena:
		game.arena.world.trade.map_layer(self)
		for zone in game.terrain.info.depths.values():
			var spot:=project_map(zone.entry[0],zone.entry[2])
			draw_circle(spot,7,INK)
			label("↓",spot,18,ORANGE)
	for id in game.camp.structures:
		var s:Dictionary=game.camp.structures[id]
		var p:=project_map(s.x,s.z)
		if s.kind=="bag":icon("skull_human",p,27.,Color("e76446"))
		elif s.kind=="sleepingbag":icon("sleepingbag",p,30.)
		else:draw_circle(p,5,Color("dbd5bf"))
	var player=game.player
	var center:=project_map(player.position.x,player.position.z)
	var arrow:=Vector2.UP.rotated(-player.yaw)
	draw_circle(center,10,INK)
	draw_circle(center,7,Color("ffee36"))
	draw_colored_polygon(PackedVector2Array([center+arrow*22.,center+arrow*9.+arrow.orthogonal()*6.,center+arrow*9.-arrow.orthogonal()*6.]),Color("ffee36"))
	if map_target:
		var mark:=project_map(map_cursor.x,map_cursor.y)
		label("◆",mark,27,ORANGE)
		btn("remove","УБРАТЬ МЕТКУ",Rect2(36,size.y-84,168,53),INK)
	btn("close","ЗАКРЫТЬ   ×",Rect2(size.x-182,24,148,54),INK)
	for i in 3:
		btn(["plus","minus","center"][i],["+","−","Я"][i],Rect2(size.x-99,size.y-229+66*i,60,60),INK,25)
	draw_rect(Rect2(36,24,184,54),INK)
	label("КАРТА     ×%.1f"%zoom,Vector2(128,51),21)
func at(p:Vector2)->String:
	for k in buttons:
		if buttons[k].has_point(p):return k
	return ""
var slide:=-1
func adjust_slide(p:Vector2):
	var bar:Rect2=buttons["bar"+str(slide)]
	var count:int=game.display.OPTIONS[slide][1].size()
	game.display.staged[slide]=clampi(floori(count*(p.x-bar.position.x)/bar.size.x),0,count-1)
func down(id:int,p:Vector2):
	if page=="build":wheel.begin(id,p);return
	var k:=at(p)
	if page=="trade":game.arena.world.trade.tap(k);return
	if page=="map" and k=="":
		if fingers.size()>=2:return
		fingers[id]=p
		if fingers.size()==1:
			start=p
			dragged=false
		else:dragged=true
		return
	if pointer!=-50:return
	slide=-1
	turning=false
	if k.begins_with("bar"):
		slide=k.to_int()
		pointer=id
		adjust_slide(p)
		return
	if k=="turn":
		turning=true
		pointer=id
		point=p
		start=p
		return
	if k=="":
		if page=="layout":
			var a:=actions()
			for tag in a:
				if p.distance_to(a[tag][0])<a[tag][1]+6:
					edit_key=tag
					start=p
					pointer=id
					return
		return
	if k.begins_with("filter/"):
		category=k.get_slice("/",1)
		game.online=category!="solo"
		for i in game.gate.servers.size():
			var sid:String=game.gate.servers[i].id
			if (category=="history" and recent.has(sid)) or (category=="favorites" and favorites.has(sid)):
				game.gate.selected=i
				break
		queue_redraw()
		return
	if k.begins_with("star/") or k.begins_with("join/") or k.begins_with("recent/"):
		var i:=k.get_slice("/",1).to_int()
		if i>=game.gate.servers.size():return
		var sid:String=game.gate.servers[i].id
		if k.begins_with("star/"):
			if favorites.has(sid):favorites.erase(sid)
			else:favorites[sid]=true
			save_browser()
			return
		if k.begins_with("recent/"):
			category="official"
			game.online=true
		game.gate.selected=i
		navigate("connection")
		return
	if k.begins_with("sail/"):
		close()
		if k!="sail/close":game.arena.transmit("",-1,{"interact":k.get_slice("/",1)})
		return
	match k:
		"allRecipes":study_only=false;choose_sheet(0);return
		"study":
			if game.arena and not recipe.is_empty() and locked(recipe):game.arena.work(["study",recipe])
			return
		"known":
			study_only=false
			var choices:Array=game.pack.all_recipes if tab==0 else game.pack.GROUPS[tab]
			var index:=0
			for other in choices:
				if other==recipe:break
				if tier_filter<0 or int(game.pack.defs[other].tier)==tier_filter:index+=1
			sheet=floori(index/float(PER_PAGE))
			queue_redraw()
			return
		"home_menu","home_back":navigate("home");return
		"servers","find":
			category="official" if game.online else "solo"
			navigate("servers")
			if game.gate.servers.is_empty():game.gate.refresh()
			return
		"servers_back":navigate("servers");return
		"connect":navigate("connection");return
		"bot":OS.shell_open("https://t.me/shuzarust_bot");return
		"channel":OS.shell_open("https://t.me/shuzarust");return
		"login","register":
			register=k=="register"
			game.gate.pending=false
			game.gate.set_status("Придумай ник и пароль" if register else "Введи ник, пароль и ключ S6-")
			return
		"paste":
			paste_key(DisplayServer.clipboard_get())
			return
		"refresh":game.gate.refresh();return
		"solo","pvp":game.online=k=="pvp";return
		"local","remote":game.gate.route(k=="remote");return
		"address":game.gate.address(DisplayServer.clipboard_get());return
		"prev","next":
			var gate=game.gate
			if gate.busy=="" and not gate.servers.is_empty():gate.selected=posmod(gate.selected+(1 if k=="next" else -1),gate.servers.size())
			return
		"play":game.start_world();return
		"settings":open_page("settings");return
		"leave":game.to_menu();return
		"exit":open_page("quit");return
		"quitnow":game.save_game();get_tree().quit();return
		"touch","mouse":set_desktop(k=="mouse");return
		"plus","minus":zoom_by(1.4 if k=="plus" else 1./1.4,size*.5);return
		"center":
			var pc:Vector3=game.player.position
			zoom=maxf(zoom,2.5)
			pan=-Vector2(pc.x,pc.z)/2000.*size.y*zoom
			update_map()
			return
		"craftList":open_page("craft");return
		"layout":
			if game.lobby:return
	if k.begins_with("quick/"):
		game.flash(game.pack.queue_recipe(k.get_slice("/",1)))
		return

	var inv=game.pack
	var number:=k.to_int()
	if k.begins_with("slot"):
		if half and focus!=-1 and focus!=number:
			inv.move(focus,number,true)
			half=false
			game.select_current()
			return
		focus=number
		start=p
		point=p
		pointer=id
		dragged=false
		return
	if k.begins_with("wear"):inv.remove_gear(number)
	elif k.begins_with("tab"):
		tab=number
		choose_sheet(0)
	elif k.begins_with("level"):
		tier_filter=number-1
		choose_sheet(0)
	elif k in ["sheetback","sheetnext"]:choose_sheet(sheet+(1 if k=="sheetnext" else -1))
	elif k.begins_with("bp") and number<visible_recipes.size():recipe=visible_recipes[number]
	elif k.begins_with("job"):game.flash(inv.cancel(number))
	elif k.begins_with("take"):game.camp.withdraw(box_id,number)
	elif k.begins_with("inc"):game.display.alter(number,1)
	elif k.begins_with("dec"):game.display.alter(number,-1)
	elif k.begins_with("preset"):game.display.staged=game.display.LEVELS[number].duplicate()
	else:
		match k:
			"close","done":close()
			"bag","craft","layout","graphics":open_page(k)
			"container":open_page("storage",box_id)
			"use":game.use_slot(focus)
			"drop":game.drop_slot(focus)
			"half":half=not half
			"start":game.flash(inv.queue_recipe(recipe))
			"put":game.camp.deposit(box_id,focus)
			"all":
				if game.arena:game.arena.work(["all",box_id])
				else:
					for i in range(game.camp.structures[box_id].items.size()-1,-1,-1):game.camp.withdraw(box_id,i)
			"ignite":
				var s:Dictionary=game.camp.structures[box_id]
				if s.kind in ["autoturret","flameturret"]:game.arena.work(["ignite",box_id])
				elif s.burn<=0 and not s.items.any(func(a):return a[0]=="wood"):
					game.flash("Положи в топку дерево")
				elif game.arena:game.arena.work(["ignite",box_id])
				else:s.active=not s.active
			"remove":map_target=false
			"apply":
				game.display.commit()
				if game.live:
					game.display.apply(game)
					if game.lobby:Engine.max_fps=30
				else:game.display.store()
				close()
				if game.live:game.flash("Настройки сохранены")
			"reset":layout.clear();opacity.clear()
			"dimmer","brighter":opacity[edit_key]=clampf(alpha_for(edit_key)+(.1 if k=="brighter" else -.1),.15,1.)
			"smaller","bigger":
				var a:Array=actions()[edit_key]
				var r:=clampf(a[1]+(5. if k=="bigger" else -5.),32.,95.)
				store_button(a[0],r)
			"less","more":
				sensitivity=clampf(sensitivity+(.1 if k=="more" else -.1),.3,2.5)
				save_layout()
			"save":
				game.save_game()
				game.flash("Сохранено")
			"revive","bed":game.rebirth(k=="bed")
	if game.live:game.select_current()
func store_button(p:Vector2,r:float):
	var c:=p.clamp(Vector2(r+12.,r+12.),size-Vector2(r+12.,r+12.))
	if c.y<93. and c.x<290.:c.y=99.+r
	if c.y+r>size.y-83. and absf(c.x-size.x*.5)<193.+r:c.y=size.y-86.-r
	if c.y+r>size.y-140. and c.x+r>size.x-225.:c.y=size.y-145.-r
	layout[edit_key]=[c.x/size.x,c.y/size.y,r]

func motion(id:int,p:Vector2):
	if page=="build":wheel.motion(id,p);return
	if page=="map" and fingers.has(id):
		var old:Vector2=fingers[id]
		fingers[id]=p
		if fingers.size()==2:
			var other:Vector2=fingers.values()[1] if fingers.keys()[0]==id else fingers.values()[0]
			zoom_by(p.distance_to(other)/maxf(4.,old.distance_to(other)),other)
		else:
			if p.distance_to(start)>8:dragged=true
			if dragged:
				pan+=p-old
				update_map()
		return
	if pointer!=id:return
	if slide>=0:
		adjust_slide(p)
		return
	if turning:portrait.spin(p.x-point.x)
	point=p
	if point.distance_to(start)>10:dragged=true
	if page=="layout":store_button(point,actions()[edit_key][1])
func up(id:int):
	if page=="build":wheel.finish(id);return
	if page=="map" and fingers.has(id):
		var p:Vector2=fingers[id]
		fingers.erase(id)
		if not dragged and Rect2(map_pos,Vector2.ONE*map_side).has_point(p):
			map_target=true
			map_cursor=((p-map_pos)/map_side-Vector2(.5,.5))*2000.
		return
	if id!=pointer:return
	if dragged and not turning and page in ["bag","storage"]:
		var dest:=at(point)
		if dest.begins_with("slot"):
			var i:=dest.to_int()
			if game.pack.move(focus,i,half):focus=i
			half=false
		elif dest.begins_with("wear") or dest=="turn":
			game.pack.wear(focus)
		elif dest.begins_with("take") and page=="storage":
			game.camp.deposit(box_id,focus)
		game.select_current()
	pointer=-50
	turning=false
	slide=-1
	dragged=false
