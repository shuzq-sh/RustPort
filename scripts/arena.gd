extends Node3D
const Data=preload("res://scripts/data.gd")
const Wardrobe=preload("res://scripts/wardrobe.gd")
const KIT:=["rifle.ak","rock","building.planner","hammer","explosive.timed","stonehatchet","rocket.launcher","pistol.m92"]
const ACTIONS:=["ОГОНЬ","УДАР","СТАВИТЬ","УЛУЧШИТЬ","ЗАРЯД","УДАР","ПУСК","ОГОНЬ"]
var catalog:Array=JSON.parse_string(FileAccess.get_file_as_string("res://content/build7.json"))
var PLAN:Array=catalog.map(func(row):return row.key)
var NAMES:Array=catalog.map(func(row):return row.title)
const RIGS:={"water":"water","largemedkit":"bandage","rifle.ak":"ak","pistol.m92":"m92","rocket.launcher":"launcher","hammer":"hammer","explosive.timed":"c4","bandage":"bandage","syringe.medical":"syringe"}
var menu=preload("res://scripts/actions601.gd").new()
var ads:=false
var motion_bank=Data.new("fauna602")
var trails=preload("res://scripts/trails602.gd").new()
var world=preload("res://scripts/sites7.gd").new()
var pending_until:=0
var parts=Data.new("parts7")
var frames=Data.new("frames7")
var shapes:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://models/frames7_shapes.json"))
var frame_cache:={}
const BUILD_TEX:="ar9030571599580107989"
var wood:=StandardMaterial3D.new()
func construction_detail(hd:bool):
	wood.cull_mode=BaseMaterial3D.CULL_DISABLED
	wood.roughness=.81
	wood.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC if hd else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	wood.albedo_texture=load(("res://hd/" if hd else "res://models/")+BUILD_TEX+".png")

var drops=Data.new("drops7")
var extras=Data.new("extras7")
var wardrobe=Wardrobe.new()
var pins:={}
func rig(key:String)->String:
	if key.begins_with("keycard_"):return "card"
	return RIGS.get(key,"food" if game.pack.defs.get(key,{}).has("portion") else "")
func consume(key:String):
	if Time.get_ticks_msec()<pending_until:return
	var hand=game.player.arms
	var item:=rig(key)
	var clip:String={"bandage":"wraparm","syringe":"inject_self","water":"idle2drink"}.get(item,"eating_2hands" if key.begins_with("chicken.") else "eating")
	hand.set_prop(key)
	hand.select(item,true)
	hand.play(clip,2.,.06)
	var dur:float=hand.tracks[clip].time/2.
	var event:float=hand.tracks[clip].events[0][0]/2. if hand.tracks[clip].events.size() else dur*.4
	if item=="water":
		game.play_fx("cap")
		pending_until=Time.get_ticks_msec()+int(500*(hand.tracks.idle2drink.time+hand.tracks.drink.time+hand.tracks.drink2idle.time))
		if not await hand.reach(clip,dur*2.,2.):return
		if not connected() or game.dead or hand.current!=item:return
		clip="drink"
		hand.play(clip,2.,.04)
		event=hand.tracks.drink.events[0][0]/2.
		dur=hand.tracks.drink.time/2.
	else:
		for marker in hand.tracks[clip].events:
			if marker[1]=="Event":
				event=marker[0]/2.
				break
		pending_until=Time.get_ticks_msec()+int(1000*dur)
	if not await hand.reach(clip,event*2.,2.):return
	if not connected() or game.dead or hand.current!=item or hand.prop!=key:return
	game.play_fx({"bandage":"wrap","syringe":"inject","water":"drink"}.get(item,"eat"))
	transmit("",-1,{"eat":key})
	if not await hand.reach(clip,dur*2.,2.):return
	if not connected() or game.dead or hand.current!=item or hand.prop!=key:return
	if item=="water":
		hand.play("drink2idle",2.,.04)
		if not await hand.reach("drink2idle",hand.tracks.drink2idle.time,2.):return
	if connected():game.select_current()

var game
var ws:=WebSocketPeer.new()
var data:=Data.new("arena")
var templates:={}
var actors:={}
var blocks:={}
var state:={}
var target:={}
var marked:={}
var ghost:Node3D
var avatar:Node3D
var mode:=0
var deadline:=0
var next:=0
var guns:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://content/guns603a.json"))
var burst:=0
var last_gun:=""
var recoil:=Vector2.ZERO
var recoil_time:=0.
var next_shot:=0
var ready_at:=0
func equip(key:String,instant:bool)->float:
	ads=false
	burst=0
	var seconds:=0. if instant else float(guns.get(key,{}).get("deployDelay",0.))
	ready_at=Time.get_ticks_msec()+ceili(seconds*1000.)
	if not instant:transmit()
	return seconds
func deployed()->bool:
	return Time.get_ticks_msec()>=ready_at
func can_aim()->bool:
	return not game.pack.blocks_aim and gun_ready()
func gun_ready()->bool:
	return deployed() and not state.get("reload",false) and not game.dead
func magazine(key:String)->int:
	return int(state.get("magazines",{}).get(key,state.get("mag",0)))
func curve_at(keys:Array,t:float)->float:
	for i in range(1,keys.size()):
		var a:Array=keys[i-1]
		var b:Array=keys[i]
		if t>b[0]:continue
		var dt:float=b[0]-a[0]
		var x:float=clampf((t-a[0])/dt,0.,1.)
		return a[1]*(1.-3.*x*x+2.*x*x*x)+b[1]*(3.*x*x-2.*x*x*x)+dt*(a[3]*x*(1.-x)*(1.-x)+b[2]*x*x*(x-1.))
	return keys.back()[1]
func apply_kick(g:Dictionary):
	var delta:=Vector2.ZERO
	if g.useCurves:
		var t:=minf(1.,(burst+1.)/g.shotsUntilMax)
		var prev:=minf(1.,float(burst)/g.shotsUntilMax)
		delta.x=(curve_at(g.yawCurve,t)-curve_at(g.yawCurve,prev))*g.recoilYawMax
		delta.y=(curve_at(g.pitchCurve,t)-curve_at(g.pitchCurve,prev))*g.recoilPitchMax
		if prev>=1.:delta.y=g.recoilPitchMax/g.shotsUntilMax
	else:
		delta=Vector2(randf_range(g.recoilYawMin,g.recoilYawMax),randf_range(g.recoilPitchMax,g.recoilPitchMin))
	recoil+=delta*(PI/180.)*(float(g.ADSScale) if ads else 1.)
	recoil_time=randf_range(g.timeToTakeMin,g.timeToTakeMax)
	burst+=1
var sent:=false
var warmup:=2
var kick:=0.
var hit:=0.
var wild:=Data.new("animals")
var beasts:={}
var critters:={}
func active()->int:
	return KIT.find(game.pack.get_id(game.selected))
func action_name()->String:
	var n:=active()
	if n>=0:return ACTIONS[n]
	return "УДАР" if game.pack.get_id(game.selected) in game.IDS else "ПРИМ."
func update_animals(rows:Array):
	critters.clear()
	for row in rows:
		var id:String=row[0]
		var pos:=Vector3(row[2],row[3],row[4])
		if not beasts.has(id):
			var animal=preload("res://scripts/fauna602.gd").new()
			animal.setup(motion_bank,row[1])
			animal.events=game.action_audio.loops
			animal.paw.connect(game.action_audio.animal_contact)
			animal.position=pos
			add_child(animal)
			beasts[id]=animal
		critters[id]=[pos,row[5],int(row[8]) if row[6] else 0,row[7]>0,int(row[9])]
	for id in beasts.keys():
		if not critters.has(id):
			beasts[id].queue_free()
			beasts.erase(id)
var online_count:=0
var loot_rate:=1
func set_loot_rate(rate:int):
	if rate==loot_rate:return
	for key in game.pack.defs:
		var d:Dictionary=game.pack.defs[key]
		if int(d.category) in [3,7,13] and key!="water" or key in ["can.tuna.empty","skull.wolf","skull.human"]:
			d.stack=mini(2147483647,int(d.stack)/loot_rate*rate)
	loot_rate=rate
func update_pickups(rows:Array):
	var current:={}
	var camp=game.camp
	for row in rows:
		current[row[0]]=true
		camp.spawn_local(row[0],row[1],Vector3(row[2],row[3],row[4]),row[5])
	for id in camp.active.keys():
		if not camp.structures.has(id) and not current.has(id):camp.unload(id)
	camp.inspect()

func model(key:String)->Node3D:
	if not templates.has(key):
		var root_node:=Node3D.new()
		var library=data if data.meta.has(key) else (parts if parts.meta.has(key) else (extras if extras.meta.has(key) else wild))
		if frames.meta.has(key):library=frames
		var tag:=key
		if key.begins_with("drop/"):
			library=drops
			tag=key.substr(5)
		for spec in library.meta.get(tag,[]):
			if not spec[1].size():continue
			var title:String=spec[0].name.to_lower()
			if library==drops and ("lod1" in title or "lod2" in title or "lod3" in title):continue
			var obj:=MeshInstance3D.new()
			var mat:=StandardMaterial3D.new()
			mat.cull_mode=BaseMaterial3D.CULL_DISABLED
			mat.roughness=.72
			if key.begins_with("road_") and title.begins_with("shrub"):
				mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				mat.alpha_scissor_threshold=.42
			if spec[1][0]==BUILD_TEX:mat=wood
			else:mat.albedo_texture=load("res://models/"+spec[1][0]+".png")
			obj.mesh=library.mesh(spec[0],mat)
			for n in range(1,mini(obj.mesh.get_surface_count(),spec[1].size())):
				if spec[1][n]==BUILD_TEX:continue
				var m=mat.duplicate()
				m.albedo_texture=load("res://models/"+spec[1][n]+".png")
				obj.mesh.surface_set_material(n,m)
			root_node.add_child(obj)
		if library==drops and root_node.get_child_count()==0 and game.pack.icons.has(tag):
			var icon:=Sprite3D.new()
			icon.texture=game.pack.icons[tag]
			icon.position.y=.2
			icon.pixel_size=.4/icon.texture.get_width()
			icon.billboard=BaseMaterial3D.BILLBOARD_ENABLED
			root_node.add_child(icon)
		if library==drops and root_node.get_child_count()==0 and game.pack.defs.has(tag):
			var label:=Label3D.new()
			label.text=game.pack.defs[tag].title
			label.font_size=23
			label.position.y=.2
			label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
			root_node.add_child(label)
		templates[key]=root_node
	return templates[key].duplicate()

func give_kit():
	game.pack.reset()
	for i in 30:game.pack.slots[i]=[]
	for i in 6:
		var key:String=KIT[i]
		game.pack.slots[i]=[key,4 if i==4 else 1,game.pack.defs[key].condition]
	for supply in [["rocket.launcher",1],["ammo.rocket.basic",4],["apple",2],["water",180],["stone.pickaxe",1],["bandage",3],["wood",350],["stones",150]]:
		game.pack.give(supply[0],supply[1])
	game.selected=0
func begin(app):
	menu.arena=self
	game=app
	construction_detail(game.terrain.quality==2)
	add_child(trails)
	add_child(world)
	add_child(wardrobe)
	world.setup(self)
	game.pack.PLACED=game.pack.PLACED.duplicate()
	game.pack.PLACED.append_array(["research.table","vending.machine","wall.frame.shopfront","wall.frame.shopfront.metal","seed.corn","seed.pumpkin","autoturret","flameturret","cupboard.tool","planter.small","planter.large","door.hinged.wood","door.hinged.metal","door.hinged.toptier"])
	give_kit()
	game.pack.network=self
	wardrobe.show_gear([["burlap.shirt"],["burlap.trousers"],["burlap.shoes"],["burlap.headwrap"]])
	avatar=wardrobe.body.duplicate()
	avatar.rotation.y=PI
	templates["avatar"]=avatar
	ghost=Node3D.new()
	add_child(ghost)
	ghost.hide()
	ws.inbound_buffer_size=524288
	ws.outbound_buffer_size=65536
func connect_room():
	deadline=Time.get_ticks_msec()+30000
	var endpoint:String=game.gate.base.replace("https://","wss://")+"play"
	if ws.connect_to_url(endpoint,game.gate.tls)!=OK:deadline=0

func stop():
	ws.close()
	ads=false
func _exit_tree():
	ws.close()
	if is_instance_valid(game):
		for item in ["research.table","vending.machine","wall.frame.shopfront","wall.frame.shopfront.metal","seed.corn","seed.pumpkin","autoturret","flameturret","cupboard.tool","planter.small","planter.large","door.hinged.wood","door.hinged.metal","door.hinged.toptier"]:game.pack.PLACED.erase(item)
	if is_instance_valid(game) and game.pack.network==self:game.pack.network=null
	for obj in templates.values():obj.free()
	templates.clear()
func connected()->bool:return not state.is_empty() and ws.get_ready_state()==WebSocketPeer.STATE_OPEN
func transmit(action:="",node:=-1,fields:Dictionary={}):
	if not connected():return
	if (action=="reload" or action.begins_with("ammo:")) and not gun_ready():return
	var pc=game.player
	var pos:Vector3=pc.position
	var doc:={"move":[pos.x,pos.y,pos.z,pc.yaw,pc.pitch],"crouch":pc.crouch}
	doc.held=game.pack.get_id(game.selected)
	doc.gear=[]
	for row in game.pack.gear:
		if row.size():doc.gear.append(row[0])
	if active()==2:doc.plan=PLAN[mode]
	doc.merge(fields)
	if action!="":doc.action=action
	if node>=0:
		doc.node=node
		doc.tool=game.pack.get_id(game.selected)
	if ws.get_current_outbound_buffered_amount()<12000:ws.send_text(JSON.stringify(doc))
	next=Time.get_ticks_msec()+65
func act():
	if not connected() or game.dead:return
	var hand=game.player.arms
	var now:=Time.get_ticks_msec()
	if now<pending_until:return
	if game.camp.kind_by_id.get(game.camp.target,"")=="barrel" and active()==3:
		hand.play("attack1",1.3)
		pending_until=now+530
		if not await hand.reach("attack1",.22*1.3,1.3):return
		if active()==3:melee()
		return
	match active():
		0,7:
			if now<next_shot or not gun_ready():return
			var pistol:=active()==7
			var gun:String=KIT[active()]
			var g:Dictionary=guns[gun]
			if gun!=last_gun or now-next_shot>360:burst=0
			last_gun=gun
			next_shot=now+ceili(g.repeatDelay*1000.)
			if magazine(gun)<=0:
				next_shot=now+500
				hand.play("dryfire",1.,.04)
				game.play_stream(game.action_audio.voice("m92-dryfire" if pistol else "ak74u-dryfire"),-9.)
				transmit("reload")
				return
			kick=.075
			game.player.view_kick=.017
			hand.play(("attack_ADS" if ads else "attack") if pistol else ("fire_ADS" if ads else "fire-"+str(1+burst%3)),1.4,.025)
			game.play_fx("m92" if pistol else "shot")
			trails.flash(game.player.camera.global_position-game.player.camera.global_basis.z*.8,1.6,.06)
			transmit("fire")
			apply_kick(g)
		2:transmit(PLAN[mode])
		3:
			pending_until=now+540
			hand.play("attack1",1.3)
			if not await hand.reach("attack1",.21*1.3,1.3):return
			if active()==3:transmit("upgrade")
		4:
			if state.charges<=0:return
			pending_until=now+900
			hand.play("throw",2.5)
			if not await hand.reach("throw",hand.tracks.throw.events[1][0],2.5):return
			if active()==4:transmit("raid")
		6:
			if game.pack.count(menu.current())<=0:
				game.flash("Нужна ракета")
				return
			pending_until=now+3600
			hand.play("attack",1.)
			if not await hand.reach("attack",hand.tracks.attack.events[0][0]):return
			if active()!=6 or game.dead or not connected():return
			transmit("rocket")
			await get_tree().create_timer(.34).timeout
			if active()==6:
				hand.play("reload",hand.tracks.reload.time/2.75)
				game.play_fx("insert")
		_:game.camp.use()
func melee():
	if game.camp.kind_by_id.get(game.camp.target,"")=="barrel":
		transmit("",-1,{"pickup":game.camp.target,"smash":true})
		game.player.arms.hit_confirmed()
		return
	var aim:Dictionary=game.player.aim(3.2)
	if not aim.is_empty() and aim.collider.has_meta("gather"):
		var index:int=aim.collider.get_meta("gather")
		transmit("",index)
		game.forest.shake(index,-game.player.camera.global_basis.z,false)
		game.player.arms.hit_confirmed()
	else:transmit("strike")
func extra():
	if active()==2:game.hud.open_page("build")
	elif active()==3:menu.hammer()
	elif active() in [0,6,7]:menu.ammunition()
func block_box(body:Node3D,p:Vector3,sz:Vector3):
	var col:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=sz
	col.shape=shape
	col.position=p
	body.add_child(col)
func block_collision(body:Node3D,k:String):
	if shapes.has(k):
		if not frame_cache.has(k):
			var coords:=PackedVector3Array()
			for tri in shapes[k]:
				for v in tri:coords.append(Vector3(v[0],v[1],v[2]))
			var surface:=ConcavePolygonShape3D.new()
			surface.backface_collision=true
			surface.set_faces(coords)
			frame_cache[k]=surface
		var collision:=CollisionShape3D.new()
		collision.shape=frame_cache[k]
		body.add_child(collision)
	elif k in ["door","window"]:
		var w:=.55 if k=="door" else .85
		var top:=2.15 if k=="door" else 2.1
		for side in [-1,1]:block_box(body,Vector3(0,1.5,side*(1.5+w)*.5),Vector3(.22,3,1.5-w))
		block_box(body,Vector3(0,(3+top)*.5,0),Vector3(.22,3-top,w*2))
		if k=="window":block_box(body,Vector3(0,.48,0),Vector3(.22,.96,w*2))
	elif k in ["wall","strong","low","half"]:
		var h:float={"low":1.,"half":1.5}.get(k,3.)
		block_box(body,Vector3(0,h*.5,0),Vector3(.22,h,3))
	elif k in ["triangle","tri_floor"]:
		var col:=CollisionShape3D.new()
		var shape:=ConvexPolygonShape3D.new()
		var points:=PackedVector3Array()
		for y in [.07,-2.93 if k=="triangle" else -.11]:
			points.append_array([Vector3(-1.5,y,0),Vector3(1.5,y,0),Vector3(0,y,-2.598)])
		shape.points=points
		col.shape=shape
		body.add_child(col)
	else:
		var h:=3. if k=="base" else .18
		block_box(body,Vector3(0,.07-h*.5,0),Vector3(3,h,3))
func debris(pos:Vector3):
	if game.player.position.distance_to(pos)>55:return
	game.play_fx("break")
	for i in 12:
		var part:=MeshInstance3D.new()
		var box:=BoxMesh.new()
		box.size=Vector3(randf_range(.14,.7),.11,.16)
		part.mesh=box
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color("876749")
		part.material_override=mat
		add_child(part)
		part.position=pos+Vector3(randf_range(-1.,1.),.25,randf_range(-1.,1.))
		var tw:=part.create_tween()
		tw.tween_property(part,"position",part.position+Vector3(randf_range(-1.,1.),randf_range(.35,1.4),randf_range(-1.,1.)),.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(part,"rotation",Vector3(randf(),randf(),randf())*6.,.67)
		tw.parallel().tween_property(part,"position:y",pos.y-.3,.45).set_delay(.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(part,"scale",Vector3.ONE*.01,.4)
		tw.tween_callback(part.queue_free)
func projectile(e:Array):
	var pos:=Vector3(e[1][0],e[1][1],e[1][2])
	var dist:=pos.distance_to(game.player.position)
	if e[0] in ["body_hit","head_hit"]:
		game.play_fx(e[0] if e[0]=="head_hit" else ["body_hit","body_hit2","body_hit3"].pick_random())
		trails.sparks(pos,"blood")
		return
	if e[0]=="tracer":
		var end:=Vector3(e[2][0],e[2][1],e[2][2])
		trails.trace(pos,end,float(e[3]))
		game.action_audio.flyby(pos,end,e.size()>4 and e[4]=="pistol.m92")
		return
	if e[0]=="impact603":
		var material:String=e[2]
		if material=="ground":material=game.action_audio.ground_at(pos)
		var key:String={"stones":"concrete_impact_bullet","concrete":"concrete_impact_bullet","metal":"metal_bullet_impact","wood":"wood_bullet_impact","snow":"bullet-impact-snow","sand":"bullet-impact-sand","water":"water_bullet_impact"}.get(material,"generic-bullet-impact")
		game.action_audio.play_at(key,pos,-8.,34.)
		return
	if dist<55:game.play_fx(e[0])
	if e[0] in ["blast","explosion"] and dist<96.:
		trails.sparks(pos,e[0])
		game.player.view_kick=maxf(game.player.view_kick,.06*clampf(1.-dist/22.,0.,1.))
	if e[0]=="furnace" and dist<40:trails.sparks(pos,"fire")
	if e[0] not in ["rocket","throw"]:return
	var obj:=model("rocket" if e[0]=="rocket" else "charge")
	var end:=Vector3(e[2][0],e[2][1],e[2][2])
	add_child(obj)
	obj.position=pos
	if pos.distance_to(end)>.001:obj.look_at(end,Vector3.RIGHT if absf((end-pos).normalized().y)>.999 else Vector3.UP)
	if e[0]=="rocket":trails.trail(obj)
	var tw:=obj.create_tween()
	tw.tween_method(func(f:float):
		obj.position=pos.lerp(end,f)
		if e[0]=="throw":
			obj.position.y+=.26*sin(PI*f)
			obj.rotation.x=TAU*f
	,0.,1.,e[3])
	tw.tween_callback(obj.queue_free)
func update_pins(rows:Dictionary):
	for k in pins.keys():
		if not rows.has(k):
			pins[k].queue_free()
			pins.erase(k)
	for k in rows:
		if pins.has(k):continue
		var info:Array=rows[k]
		var normal:=Vector3(info[1][0],info[1][1],info[1][2])
		var charge:=model("charge")
		add_child(charge)
		charge.position=Vector3(info[0][0],info[0][1],info[0][2])+normal*.075
		if normal.length_squared()>.1:charge.look_at(charge.position+normal,Vector3.RIGHT if absf(normal.y)>.9 else Vector3.UP)
		pins[k]=charge
		var light:=MeshInstance3D.new()
		light.mesh=SphereMesh.new()
		light.scale=Vector3.ONE*.07
		light.position.z=-.12
		var m:=StandardMaterial3D.new()
		m.albedo_color=Color.RED
		m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		light.material_override=m
		charge.add_child(light)
		charge.hide()
		charge.set_meta("start",Time.get_ticks_msec()+clampi(int((info[2]-2.67)*1000),0,330))
		var tw:=charge.create_tween()
		tw.tween_interval(clampf(info[2]-2.67,0.,.33))
		tw.tween_callback(charge.show)
		if charge.position.distance_to(game.player.position)<18:tw.tween_callback(func():game.play_fx("plant"))
func update_blocks(pieces:Dictionary,bombs:Array):
	for id in blocks.keys():
		var old=blocks[id]
		if pieces.has(id) and old.get_meta("kind")==pieces[id][0]:
			old.rotation.y=pieces[id][4]*PI*.5
			old.set_meta("hp",pieces[id][5])
			old.set_meta("bomb",bombs.has(id))
			continue
		if not pieces.has(id):debris(old.position)
		old.queue_free()
		blocks.erase(id)
	for id in pieces:
		if blocks.has(id):continue
		var b:Array=pieces[id]
		var wall:bool=b[0] in ["wall","strong"]
		var body:=StaticBody3D.new()
		body.position=Vector3(b[1],b[2],b[3])
		body.rotation.y=b[4]*PI*.5
		body.set_meta("kind",b[0])
		body.set_meta("hp",b[5])
		body.set_meta("bomb",bombs.has(id))
		body.add_child(model(b[0]))
		block_collision(body,b[0])
		if not state.is_empty() and body.position.distance_to(game.player.position)<10:game.play_fx("upgrade" if b[0]=="strong" else "build")
		add_child(body)
		blocks[id]=body
func work(op:Array):
	transmit("",-1,{"work":op})
func update_camp(d:Dictionary):
	var camp=game.camp
	if d.has("deploy"):
		var initial:=not state.has("spawn")
		for old in camp.structures.keys():
			if old.begins_with("s") and not d.deploy.has(old):
				camp.unload(old)
				camp.structures.erase(old)
		for id in d.deploy:
			var s:Dictionary=d.deploy[id]
			if initial and not camp.structures.has(id) and s.kind!="bag" and game.player.position.distance_to(Vector3(s.x,s.y,s.z))<9:
				game.play_fx("furnace" if s.kind=="furnace" else "place")
			if camp.structures.has(id):
				var old:Dictionary=camp.structures[id]
				if old.get("crop","")!=s.get("crop","") or old.get("opened",false)!=s.get("opened",false):camp.unload(id)
				s.items=old.items
			camp.structures[id]=s
			camp.spawn_local(id,s.kind,Vector3(s.x,s.y,s.z),s.yaw)
			if camp.active.has(id):camp.active[id].rotation.y=s.yaw
	if d.has("containers"):
		for id in d.containers:
			if camp.structures.has(id):camp.structures[id].items=d.containers[id]
		if game.hud.box_id.begins_with("s") and not d.containers.has(game.hud.box_id):
			game.hud.box_id=""
			if game.hud.page=="storage":game.hud.close()
	camp.inspect()
func snapshot(d:Dictionary):
	if d.has("spawn"):
		var a:Array=d.spawn
		game.player.underground=d.get("depth","")!=""
		game.player.spawn(Vector3(a[0],a[1],a[2]),d.yaw,0.)
		game.refresh(true)
		if game.dead and d.hp>0:
			game.dead=false
			give_kit()
			game.hud.close()
			game.choose(0,true)
	if not state.is_empty():
		if d.hits>state.hits:hit=.26
		if d.hp<state.hp:game.life.redness=.34
		if not state.reload and d.reload and active() in [0,7] and d.get("held",KIT[active()])==KIT[active()]:
			var hand=game.player.arms
			hand.play("reload",hand.tracks.reload.time/guns[KIT[active()]].reloadTime)
	world.snapshot(d)
	if d.has("learned"):
		if game.pack.learned.size()<d.learned.size():game.play_fx("learn")
		game.pack.learned=d.learned
	for e in d.get("events",[]):projectile(e)
	update_pins(d.get("pins",{}))
	if d.has("pieces"):update_blocks(d.pieces,d.bombs)
	state=d
	online_count=int(d.count)
	game.life.hp=d.hp
	game.life.water=d.water
	game.life.kcal=d.kcal
	set_loot_rate(int(d.rate))
	if d.has("pickups"):update_pickups(d.pickups)
	if d.has("consumed"):
		var used:Dictionary=game.pack.defs[d.consumed]
		game.pack.take(d.consumed,int(used.portion))
		game.flash(used.title)
	if d.has("deploy") or d.has("containers"):update_camp(d)
	if d.has("jobs"):game.pack.jobs=d.jobs
	game.pack.lab=d.get("lab",{})
	if d.has("delta"):
		var rest:=[]
		for key in d.delta:
			if int(d.delta[key])<0:game.pack.take(key,-int(d.delta[key]))
		for key in d.delta:
			var n:=int(d.delta[key])
			if n>0:
				var left:int=game.pack.give(key,n)
				if left:rest.append([key,left,game.pack.defs[key].condition])
		if rest.size():
			game.camp.drop(rest,game.player.position)
			game.flash("Остаток в сумке у ног")
		game.select_current()
	update_animals(d.get("animals",[]))
	if d.has("loot"):
		game.play_fx("pickup")
		var rewards:=PackedStringArray()
		var surplus:=[]
		for key in d.loot:
			var count:=int(d.loot[key])
			var left:int=game.pack.give(key,count)
			if left>0:surplus.append([key,left,game.pack.defs[key].condition])
			if count>left:rewards.append("+%d %s"%[count-left,game.pack.defs[key].title])
		if not surplus.is_empty():
			game.camp.drop(surplus,game.player.position)
			game.flash("Остаток в сумке у ног")
		elif rewards.size()>2:game.flash("×%d   •   %s   и ещё %d"%[loot_rate,rewards[0],rewards.size()-1])
		elif rewards.size():game.flash("  ".join(rewards))
	for n in d.get("removed",[]):
		game.forest.shake(int(n),Vector3.FORWARD,true)
		game.forest.gathered[int(n)]=true
	for n in d.get("renewed",[]):game.forest.gathered.erase(int(n))
	if d.has("removed") or d.has("renewed"):game.forest.last=Vector3(4000,0,0)
	if d.has("note"):
		game.flash(d.note)
		if d.note=="Взрыв":
			game.player.view_kick=.06
	if d.hp<=0 and not game.dead:
		game.dead=true
		game.life.cause="Поражение в PvP"
		game.reset_input()
		game.hud.open_page("dead")
	target.clear()
	for row in d.peers:
		var id:String=row[0]
		if row[6]<=0:continue
		var pos:=Vector3(row[1],row[2],row[3])
		if not actors.has(id):
			var obj:=Node3D.new()
			obj.add_child(avatar.duplicate())
			var label:=Label3D.new()
			label.text=row[8]
			label.position.y=2.05
			label.font_size=32
			label.pixel_size=.003
			label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
			obj.add_child(label)
			obj.position=pos
			actors[id]=obj
			add_child(obj)
			marked[id]=row[7]
		elif marked[id]!=row[7]:
			marked[id]=row[7]
			if row.size()>10:game.action_audio.gun_at(pos+Vector3.UP*1.25,row[10])
		if row.size()>10:
			var peer:Node3D=actors[id]
			var outfit:=str(row[9])+str(row[10])
			if peer.get_meta("gear","")!=outfit:
				peer.set_meta("gear",outfit)
				wardrobe.show_gear(row[9].map(func(k):return [k]))
				peer.get_child(0).free()
				var copy:Node3D=wardrobe.body.duplicate()
				copy.rotation.y=PI
				if row[10]!="" and drops.meta.has(row[10]):
					var held:=model("drop/"+row[10])
					held.position=Vector3(-.29,1.,.17)
					copy.add_child(held)
				peer.add_child(copy)
				peer.move_child(copy,0)
		target[id]=[pos,row[4],row[5]]
	for id in actors.keys():
		if not target.has(id):
			actors[id].queue_free()
			actors.erase(id)
			marked.erase(id)
var ghost_tag:=""
func preview():
	ghost.hide()
	if game.dead or game.hud.page!="":return
	var tag:String=game.pack.get_id(game.selected)
	var ok:=false
	if active()==2 and state.has("preview"):
		var part=state.preview[0]
		if not part or part[0]!=PLAN[mode]:return
		tag=part[0]
		ghost.position=Vector3(part[1],part[2],part[3])
		ghost.rotation.y=part[4]*PI*.5
		ok=state.preview[1]==""
	elif tag in game.pack.PLACED:
		ok=game.camp.place(game.selected,true)==""
		ghost.position=game.camp.preview_position
		ghost.rotation.y=game.camp.preview_yaw
	else:return
	ghost.show()
	var token:=tag+str(ok)
	if token==ghost_tag:return
	ghost_tag=token
	for child in ghost.get_children():child.free()
	var obj:Node3D=game.camp.model(tag) if tag in game.pack.PLACED else model(tag)
	for n in obj.find_children("*","CollisionObject3D",true,false):n.free()
	var mat:=StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color("61c1f889" if ok else "ee442299")
	for n in obj.find_children("*","MeshInstance3D",true,false):
		n.material_override=mat
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.add_child(obj)
func step(dt:float):
	# Let the driver finish the first world frames before starting the join timeout.
	if warmup>0:
		warmup-=1
		if warmup==0:connect_room()
		return
	var now:=Time.get_ticks_msec()
	ws.poll()
	if ws.get_ready_state()==WebSocketPeer.STATE_CLOSED or now>deadline:
		game.to_menu()
		game.gate.set_status("Потеряно соединение PvP. Войди заново",true)
		return
	if ws.get_ready_state()!=WebSocketPeer.STATE_OPEN:return
	if not sent:
		ws.send_text(game.gate.token)
		sent=true
	while ws.get_available_packet_count():
		var doc=JSON.parse_string(ws.get_packet().get_string_from_utf8())
		if doc is Dictionary:
			snapshot(doc)
			deadline=now+12000
	if not connected():return
	world.tick(dt)
	if now>=next:transmit()
	if recoil_time>0.:
		var change:=recoil*minf(1.,dt/recoil_time)
		recoil-=change
		recoil_time-=dt
		if not game.dead:game.player.turn(change)
	if game.swing and active() in [0,7] and guns[KIT[active()]].automatic and game.hud.page=="":act()
	game.life.redness=maxf(0.,game.life.redness-dt)
	hit=maxf(0.,hit-dt)
	kick=move_toward(kick,0.,dt*.62)
	if active() not in [0,6,7] or not can_aim():ads=false
	game.player.arms.aiming=ads
	game.player.camera.fov=lerpf(game.player.camera.fov,48. if ads else 68.,1.-exp(-dt*14.))
	for k in pins:
		var lamp:Node3D=pins[k].get_child(-1)
		var on:bool=pins[k].visible and (now-int(pins[k].get_meta("start")))%460<185
		if on and not lamp.visible and pins[k].position.distance_to(game.player.position)<10:game.play_fx("fuse")
		lamp.visible=on
	for id in actors:
		var obj:Node3D=actors[id]
		var t:Array=target[id]
		var speed:=obj.position.distance_to(t[0])
		var a:=1.-exp(-dt*16.)
		obj.position=obj.position.lerp(t[0],a)
		obj.rotation.y=lerp_angle(obj.rotation.y,t[1],a)
		obj.scale.y=lerpf(obj.scale.y,.65 if t[2] else 1.,a)
		obj.get_child(0).position.y=absf(sin(now*.012))*minf(.052,speed*.11)
	for id in beasts:
		var animal:Node3D=beasts[id]
		var t:Array=critters[id]
		var rate:=1.-exp(-dt*13.)
		animal.position=animal.position.lerp(t[0],rate)
		animal.rotation.y=lerp_angle(animal.rotation.y,t[1],rate)
		animal.rotation.z=lerp_angle(animal.rotation.z,PI*.5 if t[3] else 0.,rate)
		animal.animate(dt,animal.position.distance_to(game.player.position),t[2],t[4],t[3])
		if t[3]:animal.position.y=t[0].y+.24

	preview()
