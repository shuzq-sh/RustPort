extends Node3D
const Data=preload("res://scripts/data.gd")
var panels=Data.new("panel602")
var world
var arena
var game
var zone:=""
var stages:={}
var units:={}
var paths:={}
var light:=OmniLight3D.new()
var suite:Node3D
const COLORS:={"green":"Зелёная карта","blue":"Синяя карта","red":"Красная карта"}
func panel(key:String)->Node3D:
	var root:=Node3D.new()
	for row in panels.meta[key]:
		var obj:=MeshInstance3D.new()
		obj.mesh=panels.mesh(row[0])
		for j in obj.mesh.get_surface_count():
			var mat:=StandardMaterial3D.new()
			mat.cull_mode=BaseMaterial3D.CULL_DISABLED
			mat.albedo_texture=load("res://models/"+row[1][mini(j,row[1].size()-1)]+".png")
			obj.mesh.surface_set_material(j,mat)
		root.add_child(obj)
	return root
func setup(w):
	world=w
	arena=w.arena
	game=w.game
	add_child(light)
	light.light_color=Color("ffdfac")
	light.light_energy=1.52
	light.omni_range=13.
	light.hide()
	for key in game.terrain.info.depths:
		var data:Dictionary=game.terrain.info.depths[key]
		for op in (["entry","way"] if not data.card else ["entry","way","relay","reader","vault"]):
			var obj:=Node3D.new()
			add_child(obj)
			obj.position=world.point(data[op])
			var prop:Node3D
			var title:String
			match op:
				"entry":
					prop=panel("hatch")
					title="Спуск в пещеру" if not data.card else "Спуск в тоннель"
				"way":
					prop=panel("ladder")
					var back:Vector3=obj.position-world.point(data.trail[5])
					back.y=0.
					prop.position=Vector3.UP*1.6+back.normalized()*.83
					prop.rotation.y=atan2(back.x,back.z)
					title="На поверхность"
				"vault":
					prop=game.camp.model("crate")
					title="Хранилище"
				_:
					title="Подать питание" if op=="relay" else COLORS[data.card]
					prop=panel(op)
					var post:=MeshInstance3D.new()
					var box:=BoxMesh.new()
					box.size=Vector3(.14,1.56,.125)
					post.mesh=box
					post.position=Vector3(0,.75,.065)
					var mat:=StandardMaterial3D.new()
					mat.albedo_color=Color("423f39")
					mat.metallic=.74
					post.material_override=mat
					obj.add_child(post)
			obj.add_child(prop)
			var sign:Label3D=world.sign_at(obj,Vector3.UP*(1.15 if op in ["entry","vault"] else 2.03),title)
			sign.modulate=Color("ffcf80")
			stages["depth/"+key+"/"+op]=[obj,sign,key,op,title]
			obj.visible=op=="entry"
func prompt(camp)->bool:
	var best:=2.72
	var found:=false
	for id in stages:
		var slot:Array=stages[id]
		if not slot[0].visible:continue
		var dist:float=slot[0].position.distance_to(game.player.position)
		if dist<best:
			best=dist
			found=true
			camp.prompt=slot[1].text
			camp.target=id
	return found

func snapshot(doc:Dictionary):
	var next:String=doc.get("depth","")
	if next!=zone:
		zone=next
		var surface:=zone.is_empty()
		game.terrain.visible=surface
		game.forest.visible=surface
		game.player.camera.far=765. if surface else 54.
		if surface:
			game.player.camera.environment=null
		else:
			var env:Environment=game.terrain.world_env.duplicate()
			env.background_mode=Environment.BG_COLOR
			env.background_color=Color("151a1e")
			env.ambient_light_energy=.22
			env.fog_depth_begin=6.
			env.fog_depth_end=50.
			env.fog_light_color=Color("242b2e")
			game.player.camera.environment=env
	light.visible=zone!=""
	for id in stages:
		var slot:Array=stages[id]
		slot[0].visible=zone=="" if slot[3]=="entry" else slot[2]==zone
		if not slot[0].visible or zone=="":continue
		var title:String=slot[4]
		match slot[3]:
			"relay":
				if doc.circuit[0]>0:title="Питание • %d с"%doc.circuit[0]
			"reader":
				if doc.circuit[1]>0:title="Доступ • %d с"%doc.circuit[1]
			"vault":
				if doc.empty:title="Пусто"
				elif doc.circuit[1]>0:title="Забрать добычу"
		slot[1].text=title
	paths.clear()
	for row in doc.get("guards",[]):
		var key:String=row[0]
		var pos:=Vector3(row[1],row[2],row[3])
		if not units.has(key):
			var unit:=Node3D.new()
			add_child(unit)
			arena.wardrobe.show_gear([["hazmatsuit"]])
			var body:Node3D=arena.wardrobe.body.duplicate()
			body.rotation.y=PI
			unit.add_child(body)
			var weapon:Node3D=arena.model("drop/rifle.ak")
			weapon.position=Vector3(-.22,1.17,.32)
			body.add_child(weapon)
			var label:Label3D=world.sign_at(unit,Vector3.UP*2.06,"ОХРАНА" if key.begins_with("sentry/") else "УЧЁНЫЙ")
			label.modulate=Color("c9e38b") if key.begins_with("sentry/") else Color("ff8458")
			unit.position=pos
			unit.set_meta("seq",row[5])
			units[key]=unit
		var unit:Node3D=units[key]
		if row[5]!=unit.get_meta("seq") and row[7] is Array:
			unit.set_meta("seq",row[5])
			arena.trails.trace(unit.position+Vector3.UP*1.3,world.point(row[7]))
			game.action_audio.gun_at(unit.position+Vector3.UP*1.3,"rifle.ak")
		paths[key]=[pos,row[4]]
	for key in units.keys():
		if not paths.has(key):
			units[key].queue_free()
			units.erase(key)
func step(dt:float):
	if light.visible:light.position=game.player.position+Vector3.UP*1.48
	for key in paths:
		var unit:Node3D=units[key]
		var delta:float=unit.position.distance_to(paths[key][0])
		unit.position=unit.position.lerp(paths[key][0],1.-exp(-dt*14.))
		unit.rotation.y=lerp_angle(unit.rotation.y,paths[key][1],1.-exp(-dt*13.))
		unit.get_child(0).position.y=absf(sin(Time.get_ticks_msec()*.009))*minf(.036,delta*.16)
