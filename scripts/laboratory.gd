extends RefCounted
# Separate workflows for lootpanel.workbench and lootpanel.researchtable.
var station:=""
var tier:=0
var selected:=""
var focus:=-1
var waiting:=0
func setup(id:String,level:int):
	station=id
	tier=level
	selected=""
	focus=-1
	waiting=0
func title(level:int)->String:
	return "ИССЛЕДОВАТЕЛЬСКИЙ СТОЛ" if level==0 else "ВЕРСТАК "+["","I","II","III"][level]
func remaining(inv)->int:
	var count:=0
	for k in inv.bench.tiers[tier]:
		if k not in inv.learned:count+=1
	return count
func tap(h,k:String):
	var inv=h.game.pack
	if k=="close":h.close();return
	if k=="recipes":
		h.tier_filter=tier
		h.tab=0
		h.choose_sheet(0)
		h.open_page("craft")
		return
	if k.begins_with("input/"):
		focus=k.get_slice("/",1).to_int()
		selected=inv.get_id(focus)
		return
	if k!="begin" or Time.get_ticks_msec()<waiting:return
	var job:Dictionary=inv.lab
	if not job.is_empty():
		if job.tier!=tier or job.remaining>0:return
		h.game.arena.work(["learn",station])
	elif tier>0:
		if remaining(inv)==0 or inv.count("scrap")<inv.bench.scrap[tier]:return
		h.game.arena.work(["experiment",station])
	else:
		if selected=="" or inv.get_id(focus)!=selected or selected in inv.learned:return
		if not inv.bench.cost.has(selected) or inv.count("scrap")<inv.bench.cost[selected]:return
		h.game.arena.work(["research",station,selected])
	waiting=Time.get_ticks_msec()+500
func draw_page(h):
	var inv=h.game.pack
	var job:Dictionary=inv.lab
	var o:Vector2=h.origin
	var left:=o+Vector2(8,79)
	var right:=o+Vector2(650,79)
	var busy:=not job.is_empty()
	var stock:int=inv.count("scrap")
	var key:=selected
	if busy:key=job.key
	elif tier==0 and inv.get_id(focus)!=selected:key=""
	h.draw_rect(Rect2(o,Vector2(1168,644)),Color("1d201fee"))
	h.draw_rect(Rect2(o,Vector2(1168,60)),h.TILE)
	h.icon("study",o+Vector2(35,30),30,h.PALE)
	h.text_at(title(tier),o+Vector2(66,30),24)
	if tier>0:h.btn("recipes","РЕЦЕПТЫ",Rect2(o+Vector2(835,5),Vector2(155,50)),h.TILE)
	h.btn("close","ЗАКРЫТЬ   ×",Rect2(o+Vector2(1000,5),Vector2(158,50)))
	h.text_at("ИНВЕНТАРЬ",left+Vector2(13,22),19,h.PALE)
	h.text_at("МЕТАЛЛОЛОМ   "+str(stock),left+Vector2(394,22),18,h.GREEN)
	for i in 30:
		var pos:=left+Vector2(14+(i%6)*99,48+((i-6)/6)*94 if i>=6 else 450)
		var row:Array=inv.slots[i]
		var can_select:=tier==0 and not busy and not row.is_empty()
		var valid:bool=can_select and inv.bench.cost.has(row[0]) and row[0] not in inv.learned
		var r:=Rect2(pos,Vector2.ONE*89)
		h.draw_rect(r,h.BLUE if can_select and i==focus else h.TILE)
		h.draw_item(r,row)
		if can_select:
			h.buttons["input/"+str(i)]=r
			if valid:h.icon("study",pos+Vector2(74,16),20,h.GREEN)
	h.text_at("ПОЯС",left+Vector2(14,436),15,h.PALE)
	h.draw_rect(Rect2(right,Vector2(501,550)),Color("131514cf"))
	var headline:="ЭКСПЕРИМЕНТ" if tier else "ИССЛЕДОВАНИЕ"
	var hint:="Выбери предмет. После исследования он исчезнет."
	var cost:=0
	var seconds:float=inv.bench.duration
	var enabled:=false
	var action:="ВЫБЕРИ ПРЕДМЕТ"
	if busy:
		var ready:bool=job.remaining<=0
		headline="ЧЕРТЁЖ ГОТОВ" if ready else "ИДЁТ ИССЛЕДОВАНИЕ"
		seconds=inv.bench.duration if int(job.tier)==0 else inv.bench.experiment
		hint="Для получения нужен "+title(int(job.tier)).to_lower()
		if tier==job.tier:hint="Изучи чертёж, чтобы открыть рецепт." if ready else "Можно закрыть окно и вернуться позже."
		enabled=ready and tier==job.tier
		action=("ИЗУЧИТЬ ЧЕРТЁЖ" if enabled else title(int(job.tier))) if ready else "ОСТАЛОСЬ   %d с"%ceili(job.remaining)
	elif tier:
		var n:=remaining(inv)
		cost=int(inv.bench.scrap[tier])
		seconds=inv.bench.experiment
		hint="Случайный чертёж этого уровня. Осталось %d."%n
		action="НАЧАТЬ ЭКСПЕРИМЕНТ" if n else "ВСЕ ЧЕРТЕЖИ ИЗУЧЕНЫ"
		enabled=n>0
	elif key!="":
		if key in inv.learned or inv.defs[key].get("known",false):
			action="УЖЕ ИЗУЧЕНО"
		elif inv.bench.cost.has(key):
			cost=int(inv.bench.cost[key])
			enabled=true
			action="ИССЛЕДОВАТЬ ПРЕДМЕТ"
			hint="Будет потрачен один предмет и %d скрапа."%cost
		else:action="НЕЛЬЗЯ ИССЛЕДОВАТЬ"
	h.text_at(headline,right+Vector2(20,30),21)
	h.draw_rect(Rect2(right+Vector2(16,57),Vector2(469,52)),h.TILE)
	h.label(hint,right+Vector2(250,83),17,h.PALE)
	var c:=right+Vector2(250,209)
	if tier or busy:h.icon("lab-4002669075992319963",c,158,Color.WHITE)
	else:h.draw_rect(Rect2(c-Vector2(77,77),Vector2(154,154)),h.TILE)
	if key!="":
		h.draw_item(Rect2(c-Vector2(61,61),Vector2(122,122)),[key,1,inv.defs[key].condition])
	elif tier or busy:h.icon("lab5280973520418930360",c,104,Color.WHITE)
	else:h.icon("study",c,62,h.PALE)
	var caption:String=inv.defs[key].title if key!="" else "Неизвестный чертёж" if tier or busy else "Предмет для исследования"
	h.label(caption,right+Vector2(250,309),18 if caption.length()>29 else 21)
	if busy:
		h.draw_rect(Rect2(right+Vector2(20,365),Vector2(461,14)),h.TILE)
		h.draw_rect(Rect2(right+Vector2(20,365),Vector2(461*clampf(1.-float(job.remaining)/seconds,0.,1.),14)),h.GREEN)
	else:
		h.draw_item(Rect2(right+Vector2(20,347),Vector2(58,58)),["scrap",1,0])
		h.text_at("%d / %d"%[stock,cost] if cost else "Металлолом",right+Vector2(87,375),19,h.GREEN if stock>=cost else h.ORANGE)
		h.draw_circle(right+Vector2(383,375),15,h.PALE)
		h.icon("stopwatch",right+Vector2(383,375),23,h.PALE)
		h.text_at("%d с"%int(seconds),right+Vector2(407,375),18,h.PALE)
		if enabled and stock<cost:
			enabled=false
			action="НЕ ХВАТАЕТ СКРАПА   ×%d"%(cost-stock)
	var button:=Rect2(right+Vector2(16,458),Vector2(469,73))
	if enabled:h.btn("begin",action,button,h.ACCENT,21)
	else:
		h.draw_rect(button,h.TILE)
		h.label(action,button.get_center(),19,h.PALE)
