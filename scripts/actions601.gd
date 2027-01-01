extends RefCounted

var arena
var ammo:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://content/ammo601.json"))

func entry(icon:String,title:String,description:String,command:Array,detail:="",enabled:=true)->Dictionary:
	return {"icon":icon,"title":title,"desc":description.split("|"),"command":command,"detail":detail,"enabled":enabled}

func show(rows:Array,start:=0):
	var hud=arena.game.hud
	hud.open_page("build")
	hud.wheel.configure(rows,start)

func current()->String:
	var gun:String=arena.KIT[arena.active()]
	return arena.state.get("ammo",{}).get(gun,ammo[gun][0])

func label_for(key:String)->String:
	if key.ends_with(".hv"):return "Скоростные HV"
	if key.ends_with(".explosive"):return "Разрывные"
	if key.ends_with(".incendiary") or key.ends_with(".fire"):return "Зажигательные"
	return "Обычные"

func ammunition():
	var gun:String=arena.KIT[arena.active()]
	var rows:=[]
	var selected:=0
	var group:String={"rifle.ak":"АК  •  5,56 мм","pistol.m92":"M92  •  9 мм","rocket.launcher":"РПГ  •  Ракеты"}[gun]
	for key in ammo[gun]:
		var count:int=arena.game.pack.count(key)
		var desc:="Сменить тип патронов"
		if key==current():
			selected=rows.size()
			desc="Перезарядить магазин"
		if gun=="rocket.launcher":desc="Выбрать тип ракет"
		var detail:="В запасе   ×%d"%count if count>0 else "Нет в инвентаре"
		var option:=entry("@"+key,label_for(key),group+"|"+desc,["action","ammo:"+key],detail,count>0)
		option.rounds=count
		rows.append(option)
	show(rows,selected)

func hammer():
	show([
		entry("act_upgrade","Камень","Укрепить деревянную|стену",["action","upgrade"],"Запас   ×%d"%int(arena.state.budget)),
		entry("tools","Ремонт","Восстановить прочность|деревом или камнем",["action","repair"],"1 ресурс за 5 ед."),
		entry("study","Осмотр","Узнать прочность|конструкции",["action","inspect"]),
		entry("close","Отмена","Закрыть меню",["close"]),
		entry("act_demolish","Снести","Разобрать элемент|без возврата материалов",["action","demolish"],"Возможен обвал"),
		entry("act_rotate","Повернуть","Развернуть элемент|на месте",["action","rotate"])
	])

func context(id:String)->bool:
	var camp=arena.game.camp
	var rows:=[]
	if id=="@boat":
		for route in [["pier","К берегу","home"],["large","Большая вышка","map.icon"],["small","Малая вышка","maparrow"],["cargo","Карго","act_box_wooden"]]:
			rows.append(entry(route[2],route[1],"Выбрать маршрут",["travel",route[0]]))
		show(rows)
		return true
	if not camp.structures.has(id):return false
	var obj:Dictionary=camp.structures[id]
	var kind:String=obj.kind
	var mine:bool=obj.get("mine",false)
	var pickup:=entry("pickup","Снять","Вернуть предмет|в инвентарь",["pickup",id],"Только владелец" if not mine else "",mine)
	if kind.begins_with("workbench"):
		var tier:=int(kind.right(1))
		var cost:int=arena.game.pack.bench.scrap[tier]
		rows.append(entry("study","Эксперимент","Случайный новый|чертёж",["lab",id,tier],"%d × Металлолом"%cost))
		rows.append(entry("tools","Создание","Посмотреть рецепты|этого уровня",["recipes",tier],"Верстак %d"%tier))
		rows.append(pickup)
	elif kind=="research.table":
		rows.append(entry("study","Исследовать","Получить чертёж|предмета",["lab",id,0],"Понадобится металлолом"))
		rows.append(pickup)
	elif kind.begins_with("door.hinged."):
		var locked:bool=obj.locked
		var opened:bool=obj.opened
		rows.append(entry("act_close_door" if opened else "act_open_door","Закрыть" if opened else "Открыть","Дверь",["toggle",id],"Заперто" if locked else "",mine or not locked))
		rows.append(entry("act_unlock" if locked else "act_lock","Отпереть" if locked else "Запереть","Управление доступом",["lock",id],"Только владелец" if not mine else "",mine))
		rows.append(pickup)
	elif kind.begins_with("planter.") or kind.begins_with("seed."):
		if kind.begins_with("seed.") or obj.has("crop"):
			rows.append(entry("pickup","Урожай","Собрать плоды|и семена",["harvest",id]))
			rows.append(entry("stopwatch","Созревание","Узнать время|до сбора",["status",id]))
			rows.append(entry("act_clear","Выкорчевать","Удалить растение",["uproot",id],"Без урожая",mine))
		else:
			for seed_key in ["seed.corn","seed.pumpkin"]:
				var n:int=arena.game.pack.count(seed_key)
				rows.append(entry("@"+seed_key,"Кукуруза" if seed_key=="seed.corn" else "Тыква","Посадить в грядку",["plant",id,seed_key],"Семена   ×%d"%n,n>0))
			rows.append(pickup)
	elif kind in camp.STATIONS:
		var auth:bool=obj.get("authorized",false)
		var access:bool=(kind!="cupboard.tool" or auth) and (kind not in ["autoturret","flameturret"] or mine)
		rows.append(entry("act_open","Открыть","Управление содержимым",["storage",id],"Нет доступа" if not access else "",access))
		if kind=="cupboard.tool":
			rows.append(entry("act_deauthorize" if auth else "act_authorize","Выйти" if auth else "Авторизация","Изменить свой допуск|к строительству",["deauthorize" if auth else "authorize",id]))
			rows.append(entry("act_clear_list","Очистить список","Оставить доступ|только владельцу",["clear",id],"Только владелец" if not mine else "",mine))
		elif kind!="box.wooden":
			rows.append(entry("act_extinguish" if obj.active else "light_campfire","Выключить" if obj.active else "Включить","Управление работой",["ignite",id],"Нет доступа" if not access else "",access))
		rows.append(entry("loot","Забрать всё","Перенести содержимое|в инвентарь",["all",id],"Нет доступа" if not access else "",access))
		rows.append(pickup)
	elif kind=="sleepingbag":
		rows.append(entry("sleepingbag","Возрождение","Выбрать спальник",["bed",id]))
		rows.append(pickup)
	else:return false
	show(rows)
	return true

func execute(cmd:Array):
	var game=arena.game
	match cmd[0]:
		"close":return
		"action":arena.transmit(cmd[1])
		"travel":arena.transmit("",-1,{"interact":cmd[1]})
		"bed":
			game.camp.bed=cmd[1]
			game.flash("Точка возрождения выбрана")
		"lab":game.hud.open_lab(cmd[1],cmd[2])
		"recipes":
			game.hud.tier_filter=cmd[1]
			game.hud.tab=0
			game.hud.choose_sheet(0)
			game.hud.open_page("craft")
		"storage":
			if game.camp.structures.has(cmd[1]):game.hud.open_page("storage",cmd[1])
		_:arena.work(cmd)
