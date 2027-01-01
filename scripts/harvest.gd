extends RefCounted
# Local test economy. Item rows come from both archives. Nodes use a normalized 100-point pool.
var rules: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://content/balance.json"))
var totals:={}
var progress:={}
var inventory:=["wood","stones","metal.ore","sulfur.ore","hq.metal.ore"]
var icons:={}
var last_id:=-1
var bonus_loss:={}
func _init():
	for key in inventory:
		icons[key]=load("res://icons/"+key+".png")
		totals[key]=0

func gather(id:int,node_name:String,tool:String)->Dictionary:
	var node:Dictionary=rules.nodes[node_name]
	var kind:="Tree" if node["yield"].has("wood") else "Ore"
	var options:Dictionary=rules.items[tool].gathering[kind]
	var amount:float=options.gatherDamage
	if amount<=0:
		return {"message":"Нужен топор или камень" if kind=="Tree" else "Нужна кирка или камень","finish":false,"valid":false}
	var from:=float(progress.get(id,0.))
	var to:=minf(100.,from+amount)
	if from>=100.:return {"message":"","finish":false,"valid":false}
	var loss:=float(options.destroyFraction)
	progress[id]=to
	bonus_loss[id]=float(bonus_loss.get(id,0.))+loss*(to-from)*.01
	last_id=id
	var result:={}
	for key in node["yield"]:
		var base:=float(node["yield"][key])*(1.-loss)*.01
		result[key]=roundi(base*to)-roundi(base*from)
	if to>=100. and bonus_loss[id]<=float(node.max_loss)+.0001:
		for key in node.bonus:
			result[key]=result.get(key,0)+int(node.bonus[key])
	var rewards:=PackedStringArray()
	for key in result:
		totals[key]+=result[key]
		rewards.append("+%d %s"%[result[key],rules.items[key].title])
	return {"message":"   ".join(rewards),"finish":to>=100.,"valid":true,"loot":result}

func strike(app):
	var pc=app.player
	var tool:String=app.pack.get_id(app.selected)
	var options:Dictionary=rules.items[tool]
	var reach:=float(options.maxDistance)+.56
	var result:Dictionary=pc.aim(reach)
	if result.is_empty():
		var radius:=float(options.attackRadius)*.75
		for delta in [Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT,Vector2.UP]:
			var side:Dictionary=pc.aim(reach,false,delta*radius)
			if not side.is_empty() and side.collider.has_meta("gather"):
				result=side
				break
	if result.is_empty():return
	pc.arms.hit_confirmed()
	pc.view_kick=.029
	app.play_fx(["rock","axe","pick"][app.IDS.find(tool)]+"_hit")
	if not result.collider.has_meta("gather"):return
	var id:=int(result.collider.get_meta("gather"))
	var name:String=app.forest.names[id]
	var info:=gather(id,name,tool)
	app.flash(info.message)
	if not info.valid:return
	var tree:bool=app.forest.types[id]=="tree"
	if info.finish:
		app.renew[id]=app.camp.age+(1440. if tree else 900.)
		app.play_fx("finish_tree" if tree else "finish_ore")
	elif tree:app.play_fx("wood")
	app.forest.shake(id,-pc.camera.global_basis.z,info.finish)
	app.hud.reward_time=1.25
	var excess:=[]
	for key in info.loot:
		var left:int=app.pack.give(key,info.loot[key])
		if left>0:excess.append([key,left,0.])
	if not excess.is_empty():
		app.camp.drop(excess,pc.position)
		app.flash("Нет места · излишки на земле")
	var slot:Array=app.pack.slots[app.selected]
	slot[2]-=float(options.gathering["Tree" if tree else "Ore"].conditionLost)
	if slot[2]<=0:
		app.pack.take_at(app.selected,1)
		app.select_current()
		app.flash("Инструмент сломан")
