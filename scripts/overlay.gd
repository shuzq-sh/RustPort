extends Control
var game

var reward_time:=0.
var status: String="Загрузка"
var levels:=["Низкая","Средняя","Высокая","ПК • тест"]
const W:=Color("f7ebe1")
const ORANGE:=Color("efad6a")
const INK:=Color("1d201fe6")
const TILE:=Color("f7ebe11b")
const INSET:=Color("1d201fc9")
const ACCENT:=Color("59762f")
const BLUE:=Color("416b8e")
const PALE:=Color("bdb7ac")
const DANGER:=Color("a33d29")
var face:Font=load("res://interface/RobotoCondensed-Bold.ttf")
var COMPASS:Texture2D=load("res://interface/compass_strip_hd.png")
const PX_PER_DEGREE:=2048./360.
var desktop:=false
var hover:=Vector2(-900,-900)
var sprites:={}
func icon(k:String,c:Vector2,w:float,tint:=W):
	if not sprites.has(k):sprites[k]=load("res://interface/"+k+".png")
	draw_texture_rect(sprites[k],Rect2(c-Vector2.ONE*w*.5,Vector2.ONE*w),false,tint)
func label(t: String,c: Vector2,sz:=20,col:=W):
	var length:=face.get_string_size(t,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
	var start:=c+Vector2(-length*.5,sz*.33)
	draw_string_outline(face,start,t,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,2,Color(0,0,0,.29))
	draw_string(face,start,t,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,col)

func default_actions()->Dictionary:
	return {"aim":[Vector2(size.x-79,size.y-143),34.],"stick":[Vector2(173,size.y-167),78.],"map":[Vector2(size.x-207,48),29.],"loot":[Vector2(size.x-138,48),29.],"extra":[Vector2(size.x-248,size.y-227),37.],"attack":[Vector2(size.x-131,size.y-225),61.],"jump":[Vector2(size.x-85,size.y-361),42.],"duck":[Vector2(size.x-264,size.y-148),40.],"context":[Vector2(size.x-272,size.y-320),40.],"home":[Vector2(size.x-69,48),29.]}

func actions()->Dictionary:
	return default_actions()
func draw_item(rect:Rect2,row:Array):
	if row.is_empty():return
	var key:String=row[0]
	if game.pack.icons.has(key):draw_texture_rect(game.pack.icons[key],Rect2(rect.position+Vector2(4,2),rect.size-Vector2(8,10)),false)
	else:
		var title:String=game.pack.defs[key].title
		label(title.left(6),rect.get_center()-Vector2(0,6),11)
		label(title.substr(6,6),rect.get_center()+Vector2(0,6),11)
	if int(row[1])>1:
		var n:="x"+str(int(row[1]))
		label(n,rect.end-Vector2(6+face.get_string_size(n,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x*.5,10),16)
	if game.pack.defs[key].condition>0:
		var h:=clampf(float(row[2])/game.pack.defs[key].condition,0.,1.)*rect.size.y
		draw_rect(Rect2(rect.position.x,rect.end.y-h,4,h),Color("738d45"))

func belt(i:int)->Rect2:
	return Rect2(Vector2(size.x*.5-198.+64*i,size.y-78),Vector2(60,60))

func which(p:Vector2)->String:
	if not game.arena:
		for k in menus():
			if menus()[k].has_point(p):return k
	if desktop:return ""
	for i in 6:
		if belt(i).grow(2).has_point(p):return "slot"+str(i)
	var a:=actions()
	for key in a:
		if key!="stick" and p.distance_to(a[key][0])<a[key][1]+6:return key
	return ""

func compass(yaw:float):
	# Unity CompassStrip is a 512x32 UV window, north at u=.5. Split the seam at south.
	var x:=size.x*.5-256.
	var u:=fposmod((.5+yaw/360.)*4096.-512.,4096.)
	var first:=minf(1024.,4096.-u)
	draw_texture_rect_region(COMPASS,Rect2(x,16,first*.5,32),Rect2(u,0,first,64))
	if first<1024.:
		draw_texture_rect_region(COMPASS,Rect2(x+first*.5,16,(1024.-first)*.5,32),Rect2(0,0,1024.-first,64))
	draw_colored_polygon(PackedVector2Array([Vector2(x+250,9),Vector2(x+262,9),Vector2(x+256,17)]),Color("bcbcbc"))
func draw_belt():
	for i in 6:
		var r:=belt(i)
		var row:Array=game.pack.slots[i]
		var selected:bool=game.selected==i
		draw_rect(r,Color("1f6ba0dc") if selected else Color("2b2924bc") if row.size() else Color("1d201f63"))
		draw_rect(r,Color("f7ebe109"))
		if r.has_point(hover):draw_rect(r,Color("f7ebe120"))
		draw_item(r,row)
		if not game.arena or row.is_empty():continue
		var a=game.arena
		var d:Dictionary=a.state
		if d.is_empty():continue
		var key:String=row[0]
		var amount:int=d.get("magazines",{}).get(key,-1)
		if key in ["rifle.ak","pistol.m92"] and selected and amount<0 and a.deployed():amount=int(d.mag)
		if key=="rocket.launcher":amount=game.pack.count(d.ammo.get(key,"ammo.rocket.basic"))
		if amount>=0:
			var n:=str(amount)
			label(n,r.end-Vector2(5+face.get_string_size(n,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x*.5,12),18,W if amount>0 else Color("ff794f"))
		if selected and key in a.guns:
			var hand=game.player.arms
			if hand.motion in ["reload","deploy"] and hand.tracks.has(hand.motion):
				var t:=clampf(hand.clock/float(hand.tracks[hand.motion].time),0.,1.)
				draw_arc(r.get_center(),14.,-PI*.5,TAU*t-PI*.5,36,Color("9bce40"),3.,true)
func _draw():
	if not game or not game.live:
		draw_rect(Rect2(Vector2.ZERO,size),Color("12232c"))
		label("PORT  210",size*.5-Vector2(0,43),46)
		label(status,size*.5+Vector2(0,29),21,ORANGE)
		return
	var a:=actions()
	var ctr:=size*.5
	var yaw:=fposmod(-rad_to_deg(game.player.yaw),360.)
	compass(yaw)
	if not desktop:draw_touch(a)
	if not game.arena or game.arena.active() not in [0,6,7]:
		draw_circle(ctr,2.4,Color(0,0,0,.45))
		draw_circle(ctr,1.4,W)
	draw_belt()
	if not game.arena:draw_panel()
	if game.display_time>0:
		var message:String=game.notice
		if message.begins_with("+"):
			var w:=maxf(194.,face.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x+30.)
			var rect:=Rect2(size.x-30.-w,size.y-153.,w,32)
			draw_rect(rect,Color("202518cb"))
			label(message,rect.get_center(),18,Color("abd868"))
		else:label(message,ctr+Vector2(0,116),21,W)

var opacity:={}
func alpha_for(key:String)->float:return clampf(float(opacity.get(key,.72)),.15,1.)
func draw_touch(a:Dictionary):
	var moving:bool=game.touches.values().has("move")
	for k in a:
		var p:Vector2=a[k][0]
		var r:float=a[k][1]
		var alpha:=alpha_for(k)
		var ink:=Color(W,alpha)
		if k=="stick":
			if moving:p=game.center
			draw_circle(p,r,Color(.07,.07,.065,.25*alpha))
			draw_arc(p,r,0,TAU,56,Color(1,1,1,alpha*.62),2,true)
			draw_circle(p+game.stick*r,r*.4,Color(.94,.93,.84,.56*alpha))
			if moving or game.player.running:
				var tip:=p-Vector2(0,r+14)
				draw_polyline(PackedVector2Array([tip+Vector2(-12,8),tip,tip+Vector2(12,8)]),Color(ORANGE if game.player.running else W,alpha),3.,true)
			continue
		var on:bool=game.touches.values().has(k) or (k=="duck" and game.player.crouch)
		if k=="aim" and game.arena and game.arena.ads:on=true
		if k in ["home","loot","map"]:
			draw_rect(Rect2(p-Vector2.ONE*r,Vector2.ONE*r*2),Color(INK,alpha*.54))
			icon({"home":"gear","loot":"inventory","map":"map.icon"}[k],p,r*1.12,ink)
			continue
		var fill:=Color("1f6ba0") if on else Color("171917")
		draw_circle(p,r,Color(fill,alpha*(.74 if on else .48)))
		draw_arc(p,r,0,TAU,48,Color(W,alpha*.5),1.6,true)
		var t:=minf(r*.46,25.)
		match k:
			"attack":
				var item:String=game.pack.get_id(game.selected)
				if game.arena and game.arena.active() in [0,6,7]:
					draw_circle(p,t*.91,Color(ink,.22))
					for n in 3:
						var tip:=p+Vector2((n-1)*t*.58,0)
						draw_rect(Rect2(tip+Vector2(-.18*t,-.32*t),Vector2(.36*t,1.03*t)),ink)
						draw_colored_polygon(PackedVector2Array([tip+Vector2(-.18*t,-.39*t),tip+Vector2(0,-.8*t),tip+Vector2(.18*t,-.39*t)]),ink)
				elif item in game.IDS:
					icon("tools",p,r*.95,ink)
				else:
					var text:String=game.arena.action_name() if game.arena else "—" if item=="" else "СТАВИТЬ" if item in game.pack.PLACED else "ПИТЬ" if item=="water" else "ПРИМ."
					label(text,p,clampi(int(3.*r/maxi(5,text.length())),10,18),ink)
			"context":icon("pickup",p,r,ink)
			"aim":
				draw_arc(p,r*.54,0,TAU,32,ink,2.5,true)
				for axis in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:draw_line(p+axis*r*.3,p+axis*r*.72,ink,2.5,true)
			"extra":
				if game.arena and game.arena.active() in [0,6,7]:icon("refresh",p,r*1.09,ink)
				else:icon("tools",p,r*1.09,ink)
			_:
				var d:=1 if k=="jump" else -1
				draw_line(p-Vector2(0,t),p+Vector2(0,t),ink,4,true)
				draw_polyline(PackedVector2Array([p+Vector2(-t*.82,-t*.16*d),p+Vector2(0,-t*d),p+Vector2(t*.82,-t*.16*d)]),ink,4,true)
var history:=false
func menus()->Dictionary:
	var menu:={"probe":Rect2(28,20,96,44)}
	if not game.probe.expanded:return menu
	menu["change"]=Rect2(56,174,167,48)
	menu["test"]=Rect2(231,174,151,48)
	menu["shadows"]=Rect2(56,229,100,48)
	menu["grass"]=Rect2(162,229,101,48)
	menu["pixels"]=Rect2(269,229,113,48)
	menu["history"]=Rect2(56,284,326,43)
	return menu
func draw_panel():
	var b=game.probe
	var menu:=menus()
	var names:={"probe":(str(game.last_fps) if game.last_fps else "—")+" FPS" if not b.expanded else "СКРЫТЬ","change":b.MARKS[b.spot][0]+"  ›","test":"Стоп  %d"%ceili(maxf(0.,10.-b.elapsed)) if b.active else "Тест  10 с","shadows":"Тени","grass":"Трава","pixels":"3D  %d%%"%roundi(get_viewport().scaling_3d_scale*100),"history":"История замеров  ·  "+str(b.marks.size())}
	if b.expanded:
		draw_rect(Rect2(46,96,346,241),INK)
		label(b.summary,Vector2(219,119),19,W)
		label(b.counts,Vector2(219,151),16,Color("bed0d4"))
		if history and not b.marks.is_empty():
			var y:=110
			for entry in b.marks:
				draw_rect(Rect2(404,y-16,682,37),Color("111e29e5"))
				label(entry,Vector2(745,y+2),16)
				y+=40
	if b.report!="" and b.expanded:
		draw_rect(Rect2(46,342,346,66),INK)
		label(b.snapshot,Vector2(219,358),15)
		label(b.report,Vector2(219,385),19,ORANGE)
	for k in menu:
		var r:Rect2=menu[k]
		var on:bool=(k=="shadows" and game.terrain.sunlight.shadow_enabled) or (k=="grass" and game.forest.grass_enabled) or (k=="test" and b.active)
		var base:Color=Color("14141269") if k=="probe" else Color("45453f")
		draw_rect(r,Color("477860") if on else base)
		label(names[k],r.get_center(),17,ORANGE if k=="test" else W)
