extends Node3D
const Data=preload("res://scripts/data.gd")
var deploy=Data.new("deploy601")
var lab_models=Data.new("lab603c")
var preview_yaw:=0.
const SIZES={"research.table":Vector3(1.92,1.79,1.01),"vending.machine":Vector3(1.24,2.22,.96),"wall.frame.shopfront":Vector3(2.86,2.9,.42),"wall.frame.shopfront.metal":Vector3(2.86,2.9,.42),"cupboard.tool":Vector3(1.13,1.9,.84),"planter.large":Vector3(2.86,.5,2.86),"planter.small":Vector3(2.86,.5,1.03),"furnace":Vector3(.79,1.5,.79),"box.wooden":Vector3(.64,.4,.43),"workbench1":Vector3(1.55,1.88,.82),"workbench2":Vector3(1.65,1.91,.92),"workbench3":Vector3(1.82,1.86,.86)}
const LABELS={"bag":"Забрать вещи","crate":"Открыть ящик","food":"Взять припасы","cloth":"Собрать волокно","corn":"Сорвать кукурузу","pumpkin":"Подобрать тыкву","mushroom":"Собрать грибы","wood":"Собрать дерево","stones":"Подобрать камни","campfire":"Костёр","furnace":"Печь","box.wooden":"Хранилище","sleepingbag":"Выбрать спальник"}
const PATCHES=["cloth","cloth","pumpkin","mushroom","mushroom","corn","stones","wood","wood","stones"]
const STATIONS=["cupboard.tool","campfire","furnace","box.wooden","autoturret","flameturret"]
const MELT={"metal.ore":"metal.fragments","sulfur.ore":"sulfur","hq.metal.ore":"metal.refined"}
var data=Data.new("props")
var stay:={}
var collected:={}
var structures:={}
var sequence:=0
var bed:=""
var prompt:=""
var target:=""
var age:=0.
var refresh_timer:=0.
var fire_tick:=0.
var last:=Vector2(10000,10000)
var game
var templates:={}
var active:={}
var flames:={}
var position_by_id:={}
var kind_by_id:={}
var target_score:=0.
var interact_delay:=0.

func setup(app):
	game=app
func state()->Dictionary:
	return {"collected":collected,"structures":structures,"sequence":sequence,"bed":bed,"age":age}
func restore(d:Dictionary):
	collected=d.get("collected",{})
	structures=d.get("structures",{})
	sequence=int(d.get("sequence",0))
	bed=d.get("bed","")
	age=d.get("age",0.)
func model(key:String)->Node3D:
	if game.arena and key in ["vending.machine","wall.frame.shopfront","wall.frame.shopfront.metal"]:
		return game.arena.world.trade.model(key)
	if game.arena and game.arena.extras.meta.has(key):return game.arena.model(key)
	if key.begins_with("seed."):key=key.substr(5)
	if templates.has(key):return templates[key].duplicate()
	var root_node:=Node3D.new()
	var done:={}
	var library=lab_models if lab_models.meta.has(key) else deploy if deploy.meta.has(key) else data
	for block in library.meta[key]:
		var title:String=block[0].name
		if key=="campfire" and done.has(title):continue
		done[title]=true
		var obj:=MeshInstance3D.new()
		var mesh:ArrayMesh=library.mesh(block[0])
		for i in mesh.get_surface_count():
			var mat:=StandardMaterial3D.new()
			var tex:String=block[1][mini(i,block[1].size()-1)]
			if tex!="":mat.albedo_texture=load("res://models/"+tex+".png")
			mat.roughness=.84
			mat.cull_mode=BaseMaterial3D.CULL_DISABLED
			if key in ["pumpkin","cloth","corn"]:
				mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				mat.alpha_scissor_threshold=.35
			mesh.surface_set_material(i,mat)
		obj.mesh=mesh
		root_node.add_child(obj)
	if key=="research.table":
		var hulls:Array=JSON.parse_string(FileAccess.get_file_as_string("res://models/lab603c_collision.json"))
		var body:=StaticBody3D.new()
		for hull in hulls:
			var faces:=PackedVector3Array()
			for v in hull:faces.append(Vector3(v[0],v[1],v[2]))
			var node:=CollisionShape3D.new()
			var shape:=ConcavePolygonShape3D.new()
			shape.set_faces(faces)
			shape.backface_collision=true
			node.shape=shape
			body.add_child(node)
		root_node.add_child(body)
	elif SIZES.has(key) or key.begins_with("door.hinged."):
		var body:=StaticBody3D.new()
		var node:=CollisionShape3D.new()
		var shape:=BoxShape3D.new()
		shape.size=SIZES.get(key,Vector3(.16,2.15,1.10))
		node.position.y=shape.size.y*.5
		node.shape=shape
		body.add_child(node)
		root_node.add_child(body)
	templates[key]=root_node
	return root_node.duplicate()
func _exit_tree():
	for n in templates.values():n.free()
	templates.clear()
func spawn_local(id:String,kind:String,p:Vector3,angle:float):
	if active.has(id):return
	var display:Array=structures.get(id,{}).get("display",[])
	var node:Node3D
	if game.arena and display.size()==2:
		node=game.arena.model("drop/"+display[0])
		p.y+=.14
	elif game.arena and game.arena.extras.meta.has(kind):node=game.arena.model(kind)
	else:node=model(kind)
	var crop:String=structures.get(id,{}).get("crop","")
	if crop!="":
		var plant:=model(crop)
		plant.name="Crop"
		plant.position.y=.4
		node.add_child(plant)
	node.position=p
	node.rotation.y=angle
	if kind=="wood":node.scale=Vector3.ONE*.57
	if kind=="stones":node.scale=Vector3.ONE*.66
	active[id]=node
	position_by_id[id]=p
	kind_by_id[id]=kind
	add_child(node)
func unload(id:String):
	if active.has(id):active[id].queue_free()
	active.erase(id)
	flames.erase(id)
	position_by_id.erase(id)
	kind_by_id.erase(id)
func add_prop(id:String,tag:String,x:float,z:float,yaw:float):
	if active.has(id) or float(collected.get(id,-1.))>age:return
	var p:=Vector3(x,game.terrain.sample(x,z),z)
	if p.y<game.terrain.sample(x,z,true)+.3:return
	if absf(game.terrain.sample(x+1.,z)-p.y)>.45 or absf(game.terrain.sample(x,z+1.)-p.y)>.45:return
	spawn_local(id,tag,p,yaw)
func refresh(force:=false):
	var pos:Vector3=game.player.position
	var spot:=Vector2(pos.x,pos.z)
	if not force and last.distance_squared_to(spot)<49. and int(age)%12!=0:return
	last=spot
	for id in active.keys():
		if (not game.arena or structures.has(id)) and pos.distance_squared_to(position_by_id[id])>83.*83.:unload(id)
	if game.arena:
		for id in structures:
			var prop:Dictionary=structures[id]
			var at:=Vector3(prop.x,prop.y,prop.z)
			if pos.distance_squared_to(at)<75.*75.:spawn_local(id,prop.kind,at,prop.yaw)
		return
	var cx:=floori(pos.x/32.)
	var cz:=floori(pos.z/32.)
	for x in range(cx-2,cx+3):
		for z in range(cz-2,cz+3):
			var rng:=RandomNumberGenerator.new()
			rng.seed=int(game.terrain.info.seed)+(x+72)*20183+z
			for i in 5:
				var xx:=32.*(x+rng.randf())
				var zz:=32.*(z+rng.randf())
				var t:String=PATCHES[rng.randi()%PATCHES.size()]
				var yaw:=rng.randf()*TAU
				if spot.distance_squared_to(Vector2(xx,zz))>65.*65.:continue
				if Vector2(xx,zz).distance_to(Vector2(157,190))<12.:continue
				var mask:Color=game.terrain.mask.get_pixel(clampi(int(512+xx*.512),0,1023),clampi(int(512+zz*.512),0,1023))
				if mask.b>.4 or mask.a>.5:continue
				if i==0:t="crate" if posmod(x+z,3)!=0 else "food"
				elif mask.r<.035 and t in ["cloth","corn","pumpkin","mushroom"]:t="wood" if i%2 else "stones"
				add_prop("%d/%d/%d"%[x,z,i],t,xx,zz,yaw)
	if spot.distance_to(Vector2(157,190))<55.:
		var initial:=[["cloth",155.,192.2],["mushroom",158.,192.6],["pumpkin",160.,188.],["food",154.,187.],["crate",157.,184.],["cloth",151.,186.],["wood",154.,183.],["stones",161.,185.],["corn",164.,190.],["cloth",159.,179.]]
		for i in initial.size():
			var row:Array=initial[i]
			add_prop("start"+str(i),row[0],row[1],row[2],float(i))
	for idx in game.town.places.size():
		var place:Array=game.town.places[idx]
		var center:=Vector2(place[1],place[3])
		if spot.distance_to(center)>136.:continue
		for n in 12:
			var pt:=center+Vector2.RIGHT.rotated(n*2.4+idx)*(24.+4.*n)
			if spot.distance_to(pt)<64.:add_prop("rt%d_%d"%[idx,n],"crate",pt.x,pt.y,n*2.4)
	for id in structures:
		var s:Dictionary=structures[id]
		var p:=Vector3(s.x,s.y,s.z)
		if pos.distance_squared_to(p)<75.*75.:spawn_local(id,s.kind,p,s.yaw)
func put(kind:String,p:Vector3,yaw:float,items:Array)->String:
	sequence+=1
	var id:="b"+str(sequence)
	structures[id]={"kind":kind,"x":p.x,"y":p.y,"z":p.z,"yaw":yaw,"items":items,"fuel":0,"burn":0.,"active":false,"work":0.}
	spawn_local(id,kind,p,yaw)
	if kind=="sleepingbag":bed=id
	return id
func drop(items:Array,pos:Vector3):
	if items.is_empty():return
	put("bag",pos,0.,items)
var preview_position:=Vector3.ZERO
func place(index:int,preview_only:=false)->String:
	var pc=game.player
	var key:String=game.pack.get_id(index)
	if not key in game.pack.PLACED:return ""
	var heading:Vector3=-pc.global_basis.z
	var pos:Vector3=pc.position+heading*2.55
	preview_position=pos
	preview_yaw=pc.yaw
	if game.arena and key.begins_with("door.hinged."):
		var best:=2.3
		var frame:Node3D=null
		for block in game.arena.blocks.values():
			if block.get_meta("kind")!="door" or block.position.distance_to(pc.position)>3.2:continue
			var dist:=pos.distance_to(block.position)
			if dist<best:
				frame=block
				best=dist
		if not frame:return "Нужен дверной проём"
		preview_yaw=frame.rotation.y
		preview_position=frame.position
		for obj in structures.values():
			if obj.has("frame") and game.arena.blocks.get(obj.frame)==frame:return "Проём занят"
		if preview_only:return ""
		game.arena.work(["place",key,[frame.position.x,frame.position.y,frame.position.z]])
		return "Установка…"
	var ray:=PhysicsRayQueryParameters3D.create(pos+Vector3.UP*1.45,pos-Vector3.UP*2.,3)
	var result:=get_world_3d().direct_space_state.intersect_ray(ray)
	if result.is_empty() or result.normal.y<.92:return "Нужна ровная поверхность впереди"
	pos=result.position
	preview_position=pos
	var block:Dictionary=pc.aim(2.34)
	if not block.is_empty() and block.position.y>pc.position.y+.25:return "Место занято"
	if not pc.underground and pos.y<game.terrain.sample(pos.x,pos.z,true)+.1:return "Здесь вода"
	if pos.y<pc.position.y-1.1 or pos.y>pc.position.y+.86:return "Слишком крутой склон"
	for id in active:
		if pos.distance_to(position_by_id[id])<1.44 and structures.has(id):return "Слишком близко к другому объекту"
	var q:=PhysicsShapeQueryParameters3D.new()
	var shape:=BoxShape3D.new()
	shape.size=SIZES.get(key,Vector3(.65,.32,.65))*.88
	q.shape=shape
	q.transform=Transform3D(Basis(Vector3.UP,pc.yaw),pos+Vector3.UP*(shape.size.y*.5+.18))
	q.collision_mask=3
	if not get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():return "Здесь препятствие"
	if preview_only:return ""
	if game.arena:
		game.arena.work(["place",key,[pos.x,pos.y,pos.z]])
		return "Установка…"
	if not game.pack.take_at(index,1):return ""
	put(key,pos,pc.yaw,[])
	return "Установлено  ·  "+game.pack.defs[key].title
func _hearth(id:String,on:bool):
	if not on:
		if flames.has(id):
			flames[id].queue_free()
			flames.erase(id)
		return
	if not flames.has(id):
		var lamp:=OmniLight3D.new()
		lamp.omni_range=5.6
		lamp.light_color=Color("ff9c3b")
		lamp.position.y=.94 if structures[id].kind=="furnace" else .42
		active[id].add_child(lamp)
		var mat:=StandardMaterial3D.new()
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color=Color(1.8,.53,.11)
		for i in 4:
			var flame:=MeshInstance3D.new()
			var mesh:=SphereMesh.new()
			mesh.radius=.1
			mesh.height=.33+.08*i
			mesh.radial_segments=7
			mesh.rings=3
			mesh.material=mat
			flame.mesh=mesh
			flame.position=Vector3(cos(i*1.6)*.1,-.1,sin(i*1.6)*.1)
			lamp.add_child(flame)
		flames[id]=lamp
	var lamp:OmniLight3D=flames[id]
	lamp.light_energy=1.9+.45*sin(age*16.)+.31*cos(age*21.)
	for i in lamp.get_child_count():lamp.get_child(i).scale.y=.96+.32*sin(age*13.+i*2.)
func inspect():
	var pc=game.player
	var pos:Vector3=pc.position
	var best:=1000.
	target=""
	prompt=""
	game.life.warm=false
	game.life.burns=false
	game.pack.tier=0
	for id in active:
		var dist:=pos.distance_to(position_by_id[id])
		if dist>6.:continue
		var kind:String=kind_by_id[id]
		if kind.begins_with("workbench"):
			if dist<3.6:game.pack.tier=maxi(game.pack.tier,int(kind.right(1)))
			if not game.arena:continue
		if structures.has(id) and kind in ["campfire","furnace"] and structures[id].active:
			game.life.warm=true
			if dist<.59:game.life.burns=true
		if dist>3.18:continue
		var toward:Vector3=position_by_id[id]+Vector3.UP*.55-pc.camera.global_position
		var dot:float=toward.normalized().dot(-pc.camera.global_basis.z)
		if dot<.55 and dist>1.25:continue
		var score:float=dist-dot*2.2
		if score<best:
			best=score
			target=id
	if not target.is_empty():
		var kind:String=kind_by_id[target]
		prompt=LABELS.get(kind,"Взять")
		if deploy.meta.has(kind) or kind in ["vending.machine","wall.frame.shopfront","wall.frame.shopfront.metal"]:prompt=game.pack.defs[kind].title
		if kind=="barrel":prompt="Разбить бочку"
		if kind.begins_with("seed."):prompt="Собрать урожай"
		if kind in ["autoturret","flameturret"]:prompt="Открыть турель"
		if kind.begins_with("workbench"):prompt="Верстак • ур. "+kind.right(1)
		if kind=="research.table":prompt="Исследовательский стол"
		var row:Array=structures.get(target,{}).get("display",[])
		if row.size()==2:prompt="%s  ×%d"%[game.pack.defs[row[0]].title,row[1]]
	elif game.life.water_source:prompt="Набрать воду"
	if game.arena:
		game.arena.world.prompt(self)
		game.pack.tier=int(game.arena.state.get("benchTier",game.pack.tier))
func pickup_rows(id:String,key:String)->Array:
	var rewards:=[]
	match key:
		"crate":
			rewards=[["scrap",55,0.],["rope",2,0.],["metal.fragments",35,0.],["fat.animal",15,0.],["leather",10,0.],["sewingkit",2,0.]]
			var extra:=["targeting.computer","smgbody","semibody","riflebody","cctv.camera","sheetmetal","techparts","tarp","bone.fragments","skull.wolf","skull.human","can.tuna.empty"]
			var j:=posmod(id.hash(),extra.size())
			for off in [0,4,8]:
				var item:String=extra[(j+off)%extra.size()]
				rewards.append([item,40 if item=="bone.fragments" else 1,0.])
		"food":rewards=[["water",250,0.],["can.tuna",1,0.],["chicken.raw",2,0.],["apple",2,0.]]
		"bag":return structures[id].items
		_:rewards=[[key,{"cloth":10,"wood":50,"stones":50,"corn":2,"mushroom":2}.get(key,1),0.]]
	return rewards
func use():
	if interact_delay>0:return
	interact_delay=.18
	inspect()
	if game.arena and game.arena.menu.context(target):return
	if game.arena and game.arena.world.use(target):return
	if target=="":
		if game.life.water_source:
			if game.pack.count("water")>=1000:game.flash("Запас воды полон")
			elif game.pack.give("water",250)==0:game.flash("+250 мл воды")
			else:game.flash("Нет места")
		return
	var id:=target
	var key:String=kind_by_id[id]
	if key.begins_with("seed."):
		game.arena.work(["harvest",id])
		return
	if key.begins_with("workbench"):
		game.hud.tier_filter=int(key.right(1))
		game.hud.sheet=0
		game.hud.tab=0
		game.hud.open_page("craft")
		return
	if key in STATIONS:
		game.hud.open_page("storage",id)
		return
	if key=="sleepingbag":
		bed=id
		game.flash("Точка возрождения выбрана")
		return
	if game.arena and key=="bag" and id.begins_with("s"):
		game.arena.work(["bag",id])
		return
	if game.arena and not structures.has(id):
		game.arena.transmit("",-1,{"pickup":id})
		return
	var rows:=pickup_rows(id,key)
	var remaining:=[]
	var taken:=[]
	for row in rows:
		var n:int=game.pack.give(row[0],int(row[1]),float(row[2]))
		if n<row[1]:taken.append("+%d %s"%[int(row[1])-n,game.pack.defs[row[0]].title])
		if n>0:remaining.append([row[0],n,row[2]])
	if taken.is_empty():game.flash("Нет места в рюкзаке");return
	var pos:Vector3=position_by_id[id]
	if key=="bag":structures.erase(id)
	else:collected[id]=age+720.
	unload(id)
	if not remaining.is_empty():drop(remaining,pos)
	game.flash(taken[0] if taken.size()==1 else "Получено видов предметов  ·  "+str(taken.size()))
	game.select_current()
	inspect()

func store_item(s:Dictionary,key:String,n:int,hp:=0.):
	for row in s.items:
		if row[0]==key and row[2]==hp and int(game.pack.defs[key].stack)>1:
			var inc:=mini(int(game.pack.defs[key].stack)-int(row[1]),n)
			row[1]+=inc
			n-=inc
			if n==0:return
	s.items.append([key,n,hp])
func deposit(id:String,i:int):
	if not structures.has(id):return
	var s:Dictionary=structures[id]
	var key:String=game.pack.get_id(i)
	if key=="":return
	var hp:float=game.pack.slots[i][2]
	var n:=int(game.pack.slots[i][1])
	if s.kind not in ["box.wooden","cupboard.tool"]:
		if key=="wood":
			n=mini(20,n)
		elif s.kind=="campfire" and key!="chicken.raw":
			game.flash("Для костра нужны дерево и сырая курица")
			return
		elif s.kind=="furnace" and not MELT.has(key):
			game.flash("Для печи нужны дерево и руда")
			return
	if s.items.size()>=12:game.flash("Контейнер полон");return
	if game.arena:
		game.arena.work(["put",id,key,n])
		return
	if game.pack.take_at(i,n):store_item(s,key,n,hp)
func withdraw(id:String,i:int):
	if not structures.has(id):return
	var rows:Array=structures[id].items
	if i<0 or i>=rows.size():return
	var row:Array=rows[i]
	if game.arena:
		game.arena.work(["take",id,i,row[0]])
		return
	var left:int=game.pack.give(row[0],row[1],row[2])
	if left==0:rows.remove_at(i)
	else:
		row[1]=left
		game.flash("Освободи место")
func _use_one(s:Dictionary,key:String)->bool:
	for row in s.items:
		if row[0]==key and row[1]>0:
			row[1]-=1
			if row[1]<=0:s.items.erase(row)
			return true
	return false
func process_station(s:Dictionary,dt:float):
	if not s.active:return
	if s.burn<=0:
		if not _use_one(s,"wood"):
			s.active=false
			return
		s.burn=9.
		store_item(s,"charcoal",1)
	s.burn-=dt
	s.work+=dt
	if s.work<5.:return
	s.work-=5.
	if s.items.size()>=16:return
	if s.kind=="campfire":
		if _use_one(s,"chicken.raw"):store_item(s,"chicken.cooked",1)
	else:
		for ore in MELT:
			if _use_one(s,ore):store_item(s,MELT[ore],1)
func tick(dt:float):
	age+=dt
	interact_delay=maxf(0.,interact_delay-dt)
	refresh_timer-=dt
	if refresh_timer<=0:
		refresh_timer=.18
		refresh()
		inspect()
	fire_tick+=dt
	if fire_tick>.10:
		for id in structures:
			var s:Dictionary=structures[id]
			if s.kind in ["campfire","furnace"]:
				if not game.arena:process_station(s,fire_tick)
				if active.has(id):_hearth(id,s.active)
		fire_tick=0.
