extends Node3D
const MODELS={"vending.machine":"vendingmachine_deployed","wall.frame.shopfront":"wall_frame_shopfront","wall.frame.shopfront.metal":"wall_frame_shopfront_metal","vendor":"npcvendingmachine_resources","security":"autoturret_deployed","recycle":"recycler_static","horse":"horse","@rhib":"rhib","@rowboat":"rowboat","@saddle":"saddle_nostirrups"}
const TITLES={"vendor":"Торговля","recycle":"Переработчик","bench":"Верстак I","security":"Охрана","horse":"Лошадь","@rowboat":"Моторная лодка","@rhib":"RHIB","@saddle":"Седло","@horse":"Лошадь"}
const TRADE=["vending.machine","wall.frame.shopfront","wall.frame.shopfront.metal"]
const SHOPS={"Resources":"Ресурсы","Weapons":"Оборона","Tools":"Инструменты","Building":"Строительство","Attire":"Одежда","Components":"Компоненты","Compound_Extra1":"Вода и отопление","Compound_Extra2":"Электроника","Weapons_Bandit":"Оружейник","Bandit_ProduceExchange":"Скупщик урожая","attire_bandit":"Одежда","BuyResources":"Скупщик","Bandit_Farming":"Фермерство","building_bandit":"Оснащение","FoodVendor":"Провизия","stables":"Конюх","BoatVendor":"Лодочник","ClaimHorse":"Оседлать лошадь"}
# ItemDefinition.shortname from 236 shopkeeper loadouts.
const WEAR={"bandit":["hat.miner","shirt.collared","pants","shoes.boots","burlap.gloves","mask.bandana"],"stable":["hat.boonie","shirt.collared","pants","shoes.boots","burlap.gloves","mask.bandana"],"fish":["burlap.headwrap","shirt.tanktop","pants","shoes.boots","burlap.gloves"]}
var game
var arena
var stands:={}
var cache:={}
var marks:=[]
var town:=[]
var data:={}
var pending:=""
var chosen:=""
var amount:=1
var price:=10
var security:=[]
var displays:={}
func model(key:String)->Node3D:
	var holder:=Node3D.new()
	var tag:String=MODELS[key]
	if not cache.has(tag):
		var prefab=preload("res://scripts/districts.gd").new()
		prefab.setup(game.terrain,"z603_"+tag)
		for i in prefab.actors.size():prefab._render(i)
		for i in prefab.walls.size():prefab._solid(i)
		cache[tag]=prefab
	for mesh in cache[tag].get_children():
		var part:Node3D=mesh.duplicate()
		if key.begins_with("wall."):part.rotation.y=PI*.5
		if part is MeshInstance3D:part.visibility_range_end=105.
		holder.add_child(part)
	return holder
func merchant(group:String)->Node3D:
	arena.wardrobe.show_gear(WEAR[group].map(func(k):return [k]))
	var npc:Node3D=arena.wardrobe.body.duplicate()
	npc.rotation.y=0. if group=="stable" else PI
	return npc
func _exit_tree():
	for prefab in cache.values():prefab.free()
	cache.clear()
func setup(world):
	game=world.game
	arena=world.arena
	for id in game.terrain.info.get("towns",{}):
		var zone:Dictionary=game.terrain.info.towns[id]
		for row in zone.points:
			var slot:String=row[0]
			if slot.begins_with("security:"):continue # already part of the town
			var kind:String=slot.get_slice(":",0)
			var node:Node3D
			if kind=="shop" or slot.begins_with("recycle:"):node=Node3D.new()
			elif kind=="bench":node=game.camp.model("workbench1")
			elif kind=="npc" or (kind=="vendor" and zone.group!="city"):node=merchant(zone.group)
			else:node=model(kind)
			add_child(node)
			node.position=Vector3(row[1],row[2],row[3])
			var title:String=SHOPS[zone.sales[slot]] if zone.sales.has(slot) else TITLES[kind]
			var sign:Label3D=world.sign_at(node,Vector3.UP*(2.52 if kind in ["shop","vendor"] else 2.09),title)
			sign.modulate=Color("c9e38b")
			if kind=="security":
				security.append(node)
				continue
			if kind=="horse":
				displays[id]=node
				var saddle:=model("@saddle")
				node.add_child(saddle)
				saddle.name="Saddle"
				saddle.position=Vector3(0,1.46,.11)
				saddle.visible=false
			stands[id+"/"+slot]=[node,kind,title]
		if zone.group=="fish":
			for k in ["@rowboat","@rhib"]:
				var boat:=model(k)
				add_child(boat)
				boat.position=Vector3(zone.x+(-5 if k=="@rowboat" else 5),.16,zone.z+54)
				world.sign_at(boat,Vector3.UP*2.,TITLES[k])
				displays[id+k]=boat
func prompt(camp)->bool:
	if game.player.underground:return false
	var nearest:=3.23
	var focus:=""
	for key in stands:
		var d:float=game.player.position.distance_to(stands[key][0].position)
		var kind:String=stands[key][1]
		if d<3.6 and kind=="bench":game.pack.tier=maxi(game.pack.tier,1)
		if d<nearest:
			focus=key
			nearest=d
	if focus=="":return false
	camp.target=focus
	camp.prompt=stands[focus][2]
	return true
func send(cmd:Array):
	arena.transmit("",-1,{"market":cmd})
func use(key:String)->bool:
	if not stands.has(key):
		if not game.camp.structures.has(key) or game.camp.structures[key].kind not in TRADE:return false
	elif stands[key][1]=="bench":
		arena.menu.show([
			arena.menu.entry("study","Эксперимент","Случайный новый|чертёж",["lab",key,1],"75 × Металлолом"),
			arena.menu.entry("tools","Создание","Посмотреть рецепты",["recipes",1],"Верстак 1")])
		return true
	chosen=""
	amount=1
	price=10
	pending=key
	send(["open",key])
	return true
func stop():
	pending=""
	data={}
	send(["close"])
func snapshot(doc:Dictionary):
	town=doc.get("town",[])
	if doc.has("purchases"):
		for id in displays:
			var obj:Node3D=displays[id]
			var tag:="@horse"
			if "@" in id:tag="@"+id.get_slice("@",1)
			if obj.has_node("Saddle"):obj.get_node("Saddle").visible="@saddle" in doc.purchases
			for child in obj.get_children():
				if child is Label3D:child.text=TITLES[tag]+("  •  куплено" if tag in doc.purchases else "")
	if doc.has("marks"):marks=doc.marks
	if town.size() and town[2]>0:
		for node in security:
			var pos:Vector3=game.player.position
			pos.y=node.position.y
			if pos.distance_to(node.position)>1.:node.look_at(pos)
	var h=game.hud
	if doc.has("market") and doc.market.key==pending:
		data=doc.market
		if h.page!="trade":h.open_page("trade")
		h.queue_redraw()
	elif h.page=="trade" and not data.is_empty():
		h.close()
func caption(k:String)->String:
	return TITLES[k] if TITLES.has(k) else game.pack.defs[k].title
func short_name(k:String,limit:=26)->String:
	var s:=caption(k)
	return s if s.length()<=limit else s.left(limit-1)+"…"
func draw_status(h):
	if town.is_empty():return
	var t:String=town[0]+"  •  БЕЗОПАСНАЯ ЗОНА"
	if town[2]>0:t="ОХРАНА АТАКУЕТ  •  %d с"%town[2]
	elif town[1]>0:t="УБЕРИ ОРУЖИЕ  •  %d с"%town[1]
	var origin:Vector2=h.size*.5+Vector2(-182,-h.size.y*.5+(84 if h.map_target else 54))
	h.draw_rect(Rect2(origin,Vector2(364,32)),Color("9d3d2de8") if town[1]+town[2]>0 else Color("48672cdd"))
	h.label(t,origin+Vector2(182,16),15)
func map_layer(h):
	for s in game.terrain.info.towns.values():
		var marker:Vector2=h.project_map(s.points[0][1],s.points[0][3])
		var c:Vector2=h.project_map(s.x,s.z)
		h.draw_circle(c,h.map_side*s.r/2000.,Color("c0e58032"))
		h.draw_circle(marker,5,Color("cce779"))
		h.label(s.title.to_upper(),marker-Vector2(0,14),15)
	for mark in marks:
		var c:Vector2=h.project_map(mark[1],mark[2])
		h.draw_circle(c,8,Color("416b8e"))
		h.label("%s ×%d / %d скр."%[short_name(mark[3],16),mark[4],mark[5]],c-Vector2(0,19),15)
func item_tile(h,pos:Vector2,k:String,n:int):
	var r:=Rect2(pos,Vector2(48,48))
	h.draw_rect(r,h.TILE)
	if k.begins_with("@"):h.icon("map.icon" if k in ["@rowboat","@rhib"] else "tools",r.get_center(),33.)
	else:h.draw_item(r,[k,n,0])
func draw_page(h):
	if data.is_empty():return
	var o:Vector2=h.size*.5-Vector2(502,290)
	var panel:=Rect2(o,Vector2(1004,580))
	h.draw_rect(panel,Color("232625fa"))
	h.draw_rect(Rect2(o,Vector2(1004,5)),Color("adbb72"))
	var typ:String=data.type
	var title:String=data.get("title","ТОРГОВЫЙ АВТОМАТ" if typ=="machine" else "ОБМЕН МЕЖДУ ИГРОКАМИ")
	if typ=="vendor":title+="  /  "+SHOPS[data.shop]
	if typ=="recycle":title+="  /  Переработчик"
	h.text_at(title.to_upper(),o+Vector2(30,43),24)
	h.text_at("МЕТАЛЛОЛОМ   %d"%game.pack.count("scrap"),o+Vector2(634,43),17,h.PALE)
	h.btn("back","×",Rect2(o+Vector2(934,15),Vector2(54,54)),h.TILE,29)
	if typ in ["vendor","recycle"]:
		var shop:bool=typ=="vendor"
		var entries:Array=data.offers if shop else data.recipes.keys()
		for i in entries.size():
			var pos:Vector2=o+Vector2(26+i%2*482,88+floori(i/2.)*86)
			var k:String=entries[i][1] if shop else entries[i]
			var count:int=entries[i][2] if shop else 1
			h.draw_rect(Rect2(pos,Vector2(470,77)),Color("ffffff0c"))
			item_tile(h,pos+Vector2(12,14),k,count)
			h.text_at(short_name(k,23),pos+Vector2(70,25),18)
			var detail:=""
			if shop:
				detail="×%d   /   %d × %s"%[count,entries[i][0],short_name(entries[i][3],19)]
			else:
				var list:=PackedStringArray()
				for product in data.recipes[k]:list.append("%s ×%d"%[short_name(product,12),data.recipes[k][product]])
				detail=" + ".join(list)
			h.text_at(detail,pos+Vector2(70,52),14,h.PALE)
			var active:bool=game.pack.count(entries[i][3])>=entries[i][0] and data.waits[i]<=0 and k not in data.owned if shop else game.pack.count(k)>0
			h.btn("buy"+str(i) if active else "disabled","Куплено" if k in data.owned else (("%d с"%data.waits[i] if data.waits[i]>0 else "Купить") if shop else "Сдать"),Rect2(pos+Vector2(350,12),Vector2(108,53)),h.ACCENT if active else h.TILE,17)
		var note:="Компоненты перерабатываются по одному." if not shop else "Цены указаны за весь набор. Множитель добычи здесь не действует."
		if shop and data.shop=="stables":note="Купи седло и подойди к лошади, чтобы закрепить её за аккаунтом."
		if shop and data.offers[0][1].begins_with("@"):note="Владение сохраняется за аккаунтом. Управление транспортом появится на этапе 5."
		h.text_at(note,o+Vector2(30,546),16,h.PALE)
		return
	var vm:=typ=="machine"
	if not vm:
		draw_front(h,o)
		return
	if not data.order.is_empty():
		var deal:Array=data.order
		item_tile(h,o+Vector2(40,152),deal[0],deal[1])
		h.text_at("%s  ×%d"%[caption(deal[0]),deal[1]],o+Vector2(105,178),23)
		h.text_at("За весь лот   •   %d металлолома"%deal[2],o+Vector2(40,240),21,h.PALE)
		h.btn("take","Вернуть лот" if data.mine else "Купить",Rect2(o+Vector2(40,296),Vector2(340,62)),h.ACCENT)
	elif data.mine:
		h.text_at("ВЫБЕРИ ПРЕДМЕТ",o+Vector2(34,100),16,h.PALE)
		for i in mini_count():
			var k:String=game.pack.get_id(i)
			var at:Vector2=o+Vector2(34+i%6*68,127+floori(i/6.)*68)
			h.tile(game.pack.slots[i],at,"pick"+str(i),chosen!="" and k==chosen,64)
		h.text_at("КОЛИЧЕСТВО   %d"%amount,o+Vector2(490,120),17)
		line_buttons(h,o+Vector2(490,145),"qty")
		h.text_at("ЦЕНА ЗА ЛОТ   %d скрапа"%price,o+Vector2(490,235),17)
		line_buttons(h,o+Vector2(490,259),"cost")
		h.btn("offer","Выставить",Rect2(o+Vector2(490,368),Vector2(212,62)),h.ACCENT if chosen else h.TILE)
	elif vm:h.text_at("Нет предложений",o+Vector2(40,180),22)
	if data.mine and vm and data.money:h.btn("collect","Забрать выручку   %d"%data.money,Rect2(o+Vector2(34,492),Vector2(368,56)),h.BLUE)
	if data.mine:h.btn("remove","Снять устройство",Rect2(o+Vector2(716,492),Vector2(235,56)),h.TILE)
func mini_count()->int:return mini(30,game.pack.slots.size())
func draw_front(h,o:Vector2):
	h.text_at("ВЫБЕРИ ПРЕДМЕТ",o+Vector2(34,80),16,h.PALE)
	for i in mini_count():
		var k:String=game.pack.get_id(i)
		h.tile(game.pack.slots[i],o+Vector2(34+i%6*68,100+floori(i/6.)*68),"pick"+str(i),chosen!="" and k==chosen,64)
	h.text_at(("%s   ×%d"%[short_name(chosen,26),amount]) if chosen else "Количество",o+Vector2(34,461),17)
	line_buttons(h,o+Vector2(34,486),"qty")
	# UI/Grid/lootpanel.shopfront/TraderALootGrid and TraderBLootGrid
	for side in 2:
		var rows:Array=data.other if side else data.my
		var pos:Vector2=o+Vector2(555,102+side*166)
		var title:String=(data.partner.left(20) if data.partner else "Ждём игрока") if side else "Вы"
		if (data.accepted if side else data.ready):title+="  •  Подтверждено"
		h.text_at(title,pos-Vector2(0,18),16,h.PALE)
		h.draw_rect(Rect2(pos,Vector2(380,124)),Color("1d201f8f"))
		for cell in 12:
			var row:Array=[]
			if cell<rows.size():row=[rows[cell][0],rows[cell][1],0]
			h.tile(row,pos+Vector2(6+62*(cell%6),2+62*floori(cell/6.)),("other" if side else "undo")+str(cell),false,58.)
	h.text_at("Нажми на свой товар, чтобы убрать его.",o+Vector2(529,411),15,h.PALE)
	h.btn("offer","Предложить",Rect2(o+Vector2(523,435),Vector2(209,55)),h.ACCENT if chosen else h.TILE)
	if data.my.size() and data.other.size():h.btn("agree","Ждём партнёра" if data.ready else "Подтвердить",Rect2(o+Vector2(742,435),Vector2(213,55)),h.ACCENT)
	if data.mine and not data.partner:h.btn("remove","Снять окно",Rect2(o+Vector2(751,501),Vector2(204,50)),h.TILE)
func line_buttons(h,o:Vector2,prefix:String):
	for j in 5:
		h.btn(prefix+str(j),["−10","−1","+1","+10","+100"][j],Rect2(o+Vector2(j*88,0),Vector2(80,54)),h.TILE)
func tap(k:String):
	if data.is_empty():return
	if k=="back":game.hud.close();return
	var key:String=data.key
	if k.begins_with("buy"):
		var i:=k.to_int()
		if data.type=="vendor":send(["buy",key,i])
		else:send(["recycle",key,data.recipes.keys()[i]])
	elif k.begins_with("pick"):
		chosen=game.pack.get_id(k.to_int())
		amount=1
	elif k.begins_with("qty") or k.begins_with("cost"):
		var d:int=[-10,-1,1,10,100][k.to_int()]
		if k.begins_with("qty"):amount=clampi(amount+d,1,maxi(1,game.pack.count(chosen)))
		else:price=clampi(price+d,1,100000)
	elif k=="take":send(["take",key,data.order[3]])
	elif k=="offer" and chosen!="":
		if data.type=="machine":send(["list",key,chosen,amount,price])
		else:send(["offer",key,chosen,amount])
	elif k.begins_with("undo") and k.to_int()<data.my.size():
		send(["withdraw",key,data.my[k.to_int()][0],data.rev])
	elif k=="agree":send(["agree",key,data.rev])
	elif k in ["collect","remove"]:send([k,key])
	game.hud.queue_redraw()
