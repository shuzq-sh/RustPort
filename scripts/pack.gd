extends RefCounted
var CLOTHES:={"burlap.shirt":0,"burlap.trousers":1,"burlap.shoes":2,"burlap.headwrap":3,"wood.armor.helmet":3,"wood.armor.jacket":6,"wood.armor.pants":1,"metal.plate.torso":6,"metal.facemask":3}
const CATEGORIES:=[-1,4,0,8,1,2,5,3,6,9,10,13]
const GROUP_NAMES:=["ВСЕ","ОДЕЖДА","ОРУЖИЕ","БОЕПРИПАСЫ","СТРОИТЕЛЬСТВО","ПРЕДМЕТЫ","ИНСТРУМЕНТЫ","РЕСУРСЫ","МЕДИЦИНА","ЛОВУШКИ","ПРОЧЕЕ","КОМПОНЕНТЫ"]
const PRIORITY:=["stonehatchet","stone.pickaxe","rock","building.planner","hammer","campfire","sleepingbag","box.wooden","bandage","lowgradefuel","furnace","workbench1","workbench2","workbench3","burlap.shirt","burlap.trousers","burlap.shoes","burlap.headwrap","rifle.ak","explosive.satchel","explosive.timed"]
var GROUPS:=[]
var all_recipes:=[]
var PLACED:=["campfire","sleepingbag","box.wooden","furnace","workbench1","workbench2","workbench3"]
var defs:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://content/catalog.json"))
var icons:={}
var slots:=[]
var jobs:=[]
var gear:=[[],[],[],[],[],[],[]]
var tier:=0
var bench:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://content/bench603c.json"))
var lab:Dictionary={}
func duration(key:String)->float:
	var item:Dictionary=defs[key]
	return float(item.time)/float([1,2,4][clampi(tier-int(item.get("tier",0)),0,2)])
func start_next():
	if not jobs.is_empty():jobs[0][1]=duration(jobs[0][0])
var craft_note:=""
var heat:=0.
var protection:=0.
var armor:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://content/gear603b.json")).armor
var movement_penalty:=0.
var swim_bonus:=0.
var blocks_aim:=false
var order:=[]
var learned:=[]
var network
func _init(defer_icons:=false):
	var old:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://content/balance.json"))
	for k in old.items:defs[k].merge(old.items[k],true)
	defs["research.table"].title="Исследовательский стол"
	for n in CATEGORIES:GROUPS.append([])
	for k in PRIORITY+defs.keys():
		if defs[k].has("recipe") and not k in all_recipes:
			all_recipes.append(k)
			GROUPS[CATEGORIES.find(int(defs[k].category))].append(k)
	for key in defs:
		if int(defs[key].category)==4 and not key.begins_with("horse.") and not CLOTHES.has(key):
			var slot:=0
			if "gloves" in key:slot=4
			elif "boots" in key:slot=2
			elif "pants" in key or "skirt" in key or "shorts" in key or "kilt" in key:slot=1
			elif "mask" in key:slot=5
			elif "hat." in key or "helmet" in key:slot=3
			elif "poncho" in key or "vest" in key or "armor" in key or "jacket" in key:slot=6
			CLOTHES[key]=slot
	if not defer_icons:load_icons()
	reset()

func load_icons():
	if not icons.is_empty():return
	for key in defs:
		var path:="res://icons/"+str(key)+".png"
		if ResourceLoader.exists(path):icons[key]=load(path)

func reset():
	slots=[]
	for i in 30:slots.append([])
	gear=[[],[],[],[],[],[],[]]
	jobs=[]
	recalculate()
	give("rock",1)
	give("apple",2)
	give("water",150)
func recalculate():
	heat=0.
	protection=0.
	movement_penalty=0.
	swim_bonus=0.
	blocks_aim=false
	var minimum:=0.
	for item in gear:
		if item.is_empty():continue
		var name:String=item[0]
		heat+=3.5 if name.begins_with("burlap") else 1.75
		if not armor.has(name):continue
		var stats:Dictionary=armor[name]
		blocks_aim=blocks_aim or stats.blockAim
		movement_penalty+=stats.slow
		minimum=maxf(minimum,stats.minimum)
		swim_bonus+=stats.water
		if int(stats.area)&2:protection+=stats.protection.get("9",0.)
	movement_penalty=maxf(minimum,movement_penalty)
	protection=clampf(protection,0.,1.)
func get_id(i:int)->String:
	if i<0 or i>=slots.size() or slots[i].is_empty():return ""
	return slots[i][0]
func count(key:String)->int:
	var n:=0
	for slot in slots:
		if not slot.is_empty() and slot[0]==key:n+=int(slot[1])
	return n
func give(key:String,amount:int,hp:float=-1.)->int:
	if amount<=0:return 0
	if not defs.has(key):return amount
	var cap:=maxi(1,int(defs[key].stack))
	if hp<0:hp=defs[key].condition
	if cap>1:
		for row in slots:
			if not row.is_empty() and row[0]==key:
				var add:=mini(cap-int(row[1]),amount)
				row[1]+=add
				amount-=add
				if amount==0:return 0
	for off in 30:
		var i:=(off+6)%30 if cap>1 and not defs[key].has("portion") else off
		if slots[i].is_empty():
			var add:=mini(cap,amount)
			slots[i]=[key,add,hp]
			amount-=add
			if amount==0:return 0
	return amount

func take_at(i:int,n:int)->bool:
	if i<0 or i>=30 or slots[i].is_empty() or n<1 or slots[i][1]<n:return false
	slots[i][1]-=n
	if slots[i][1]<=0:slots[i]=[]
	return true

func take(key:String,n:int)->bool:
	if count(key)<n:return false
	for i in 30:
		if get_id(i)!=key:continue
		var x:=mini(int(slots[i][1]),n)
		take_at(i,x)
		n-=x
		if not n:break
	return true
func move(a:int,b:int,half:=false)->bool:
	if a<0 or a>=30 or b<0 or b>=30 or a==b or slots[a].is_empty():return false
	var key:=get_id(a)
	var n:=int(slots[a][1])
	if half:n=maxi(1,n/2)
	if get_id(b)==key and int(defs[key].stack)>1:
		n=mini(n,int(defs[key].stack)-int(slots[b][1]))
		if n<=0:return false
		slots[b][1]+=n
		return take_at(a,n)
	if half:
		if not slots[b].is_empty():return false
		slots[b]=[key,n,slots[a][2]]
		return take_at(a,n)
	var other=slots[b]
	slots[b]=slots[a]
	slots[a]=other
	return true

func wear(i:int):
	var key:=get_id(i)
	if not CLOTHES.has(key):return
	var n:int=CLOTHES[key]
	var prev=gear[n]
	gear[n]=slots[i]
	slots[i]=prev
	recalculate()
func remove_gear(i:int):
	if not gear[i].is_empty() and give(gear[i][0],1,gear[i][2])==0:
		gear[i]=[]
		recalculate()
func room_for(items:Dictionary)->bool:
	var old:=slots.duplicate(true)
	var ok:=true
	for k in items:
		if give(k,items[k])>0:ok=false
	slots=old
	return ok
func queue_recipe(key:String)->String:
	if not defs.has(key) or not defs[key].has("recipe"):return "Нет рецепта"
	var d:Dictionary=defs[key]
	if jobs.size()>=5:return "В очереди уже пять предметов"
	if d.get("tier",0)>tier:return "Нужен верстак уровня "+str(int(d.tier))
	for k in d.recipe:
		if count(k)<d.recipe[k]:return "Не хватает "+defs[k].title.to_lower()+"  ×"+str(int(d.recipe[k])-count(k))
	if network:
		network.work(["make",key])
		return "Запрос на крафт"
	for k in d.recipe:take(k,d.recipe[k])
	jobs.append([key,float(d.time)])
	if jobs.size()==1:start_next()
	return "В очереди  ·  "+d.title
func cancel(i:int)->String:
	if i<0 or i>=jobs.size():return ""
	var materials:Dictionary=defs[jobs[i][0]].recipe
	if not room_for(materials):return "Освободи место для возврата"
	if network:
		network.work(["cancel",i,jobs[i][0]])
		return "Отмена крафта"
	for k in materials:give(k,materials[k])
	jobs.remove_at(i)
	if i==0:start_next()
	return "Материалы возвращены"
func tick(dt:float)->String:
	craft_note=""
	if jobs.is_empty():return ""
	var d:Dictionary=defs[jobs[0][0]]
	if network:return ""
	jobs[0][1]=maxf(0.,jobs[0][1]-dt)
	if jobs[0][1]>0:return ""
	var key:String=jobs[0][0]
	var n:=int(d.get("count",1))
	if not room_for({key:n}):
		craft_note="Нужно место"
		return ""
	give(key,n)
	jobs.pop_front()
	start_next()
	return "Готово  ·  "+d.title
func drain()->Array:
	var lost:=[]
	for row in slots+gear:
		if not row.is_empty():lost.append(row.duplicate())
	for j in jobs:
		var cost:Dictionary=defs[j[0]].recipe
		for k in cost:lost.append([k,int(cost[k]),0.])
	slots=[]
	gear=[[],[],[],[],[],[],[]]
	jobs=[]
	for i in 30:slots.append([])
	recalculate()
	return lost
func save()->Dictionary:
	return {"slots":slots,"gear":gear,"jobs":jobs}
func restore(state:Dictionary):
	if state.get("slots",[]).size()!=30 or state.get("gear",[]).size() not in [4,7]:return
	slots=state.slots
	gear=state.gear.duplicate(true)
	while gear.size()<7:gear.append([])
	jobs=state.jobs
	recalculate()
