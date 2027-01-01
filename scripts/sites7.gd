extends Node3D
var trade=preload("res://scripts/trade603.gd").new()
var below=preload("res://scripts/depths602.gd").new()
var arena
var game
var doors:={}
var docks:={}
var cargo:={}
var vessel:Node3D
var ship_pos:=Vector3.ZERO
var air:Node3D
var air_pos:=Vector3.ZERO
var aboard:=false
var fuel:=0
var cards:={"green":"Зелёная","blue":"Синяя","red":"Красная"}
func point(row:Array)->Vector3:return Vector3(row[0],row[1],row[2])
func setup(a):
	arena=a
	game=a.game
	vessel=game.town.vessel
	add_child(below)
	below.setup(self)
	add_child(trade)
	trade.setup(self)
	air=a.model("balloon")
	add_child(air)
	air.hide()
	for row in game.terrain.info.gates:
		var color:String=row[0]
		var base:=Node3D.new()
		base.position=Vector3(row[1],row[2],row[3])
		add_child(base)
		for side in 4:
			var body:=StaticBody3D.new()
			body.rotation.y=PI*.5*side
			body.position=body.basis.x*1.5
			var key:="door" if side==3 else "strong"
			body.add_child(a.model(key))
			a.block_collision(body,key)
			base.add_child(body)
		for i in 2:
			var floor_body:=StaticBody3D.new()
			floor_body.position.y=i*3.
			floor_body.add_child(a.model("floor"))
			a.block_collision(floor_body,"floor")
			base.add_child(floor_body)
		var slab:=AnimatableBody3D.new()
		slab.sync_to_physics=false
		slab.position=Vector3(0,1.075,1.51)
		base.add_child(slab)
		var panel:=MeshInstance3D.new()
		var shape:=BoxMesh.new()
		shape.size=Vector3(1.1,2.15,.13)
		panel.mesh=shape
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color({"green":"448859","blue":"336aa8","red":"bc4435"}[color])
		mat.metallic=.5
		panel.material_override=mat
		slab.add_child(panel)
		a.block_box(slab,Vector3.ZERO,shape.size)
		doors[color]=[slab,false]
		sign_at(base,Vector3(1,1.42,1.68),cards[color]+" карта")
func sign_at(parent:Node3D,p:Vector3,msg:String)->Label3D:
	var label:=Label3D.new()
	label.text=msg
	label.position=p
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size=.005
	label.font_size=28
	label.visibility_range_end=22
	parent.add_child(label)
	return label
func snapshot(d:Dictionary):
	below.snapshot(d)
	trade.snapshot(d)
	for k in doors:
		var open:bool=k in d.open
		if doors[k][1]==open:continue
		doors[k][1]=open
		var panel:Node3D=doors[k][0]
		panel.create_tween().tween_property(panel,"position:x",1.14 if open else 0.,.42)
	ship_pos=point(d.ship)
	var shift:=ship_pos-vessel.position
	if shift.length()>1.25:
		var local:Vector3=game.player.position-vessel.position
		if not d.has("spawn") and absf(local.x)<13 and absf(local.z)<81 and local.y>0 and local.y<46:
			game.player.position+=shift
		vessel.position=ship_pos
	var active:={}
	for row in d.get("cargo",[]):
		var k:="ship/"+str(int(row[0]))
		active[k]=true
		if not cargo.has(k):
			var obj:Node3D=game.camp.model("crate")
			vessel.add_child(obj)
			obj.position=Vector3(row[1],row[2],row[3])
			cargo[k]=obj
	for k in cargo.keys():
		if not active.has(k):
			cargo[k].queue_free()
			cargo.erase(k)
	for k in docks.keys():
		if not d.docks.has(k):
			docks[k].queue_free()
			docks.erase(k)
	for k in d.docks:
		if not docks.has(k):docks[k]=sign_at(self,Vector3.ZERO,"⚓   ТРАНСФЕР")
		docks[k].position=point(d.docks[k])+Vector3.UP*1.3
	air_pos=point(d.balloon[0])
	fuel=int(d.balloon[1])
	aboard=d.balloon[2]
	if air.position.distance_to(air_pos)>5:air.position=air_pos
var roadside:={}
var last_check:=Vector3.INF
var growth_time:=0.
func stream_roadside(pos:Vector3):
	if pos.distance_squared_to(last_check)<36.:return
	last_check=pos
	var rows:Array=game.terrain.info.roadsites
	for i in rows.size():
		var row:Array=rows[i]
		var at:=Vector3(row[1],row[2],row[3])
		var d:=pos.distance_squared_to(at)
		if roadside.has(i):
			if d>14400.:
				roadside[i].queue_free()
				roadside.erase(i)
		elif d<8100.:
			var site:Node3D=arena.model(row[0])
			site.position=at
			site.rotation.y=row[4]
			add_child(site)
			roadside[i]=site
func tick(dt:float):
	below.step(dt)
	stream_roadside(game.player.position)
	vessel.position=vessel.position.lerp(ship_pos,1.-exp(-dt*16))
	air.visible=air_pos.distance_to(game.player.position)<300
	air.position=air.position.lerp(air_pos,1.-exp(-dt*18))
	if aboard:
		game.player.position=air.position+Vector3.UP*.38
		game.player.velocity=Vector3.ZERO
	# Crops grow over minutes. Four updates a second look the same.
	growth_time+=dt
	if growth_time<.25:return
	dt=growth_time
	growth_time=0.
	for id in game.camp.structures:
		var obj:Dictionary=game.camp.structures[id]
		if obj.has("crop") and game.camp.active.has(id):
			obj.growth=minf(1.,obj.growth+dt/180.)
			game.camp.active[id].get_node("Crop").scale=Vector3.ONE*(.16+.84*obj.growth)
		if obj.kind.begins_with("seed.") and game.camp.active.has(id):
			obj.growth=minf(1.,obj.growth+dt/180.)
			game.camp.active[id].scale=Vector3.ONE*(.16+.84*obj.growth)
func prompt(camp):
	if trade.prompt(camp) or below.prompt(camp) or game.player.underground:return
	var p:Vector3=game.player.position
	if aboard or (air.visible and air.position.distance_to(p)<3.4):
		camp.target="@air"
		camp.prompt="Сойти • %d с"%fuel if aboard else "Взлететь • 5 топлива"
		return
	for key in doors:
		var slab:Node3D=doors[key][0]
		if not doors[key][1] and slab.global_position.distance_to(p)<2.95:
			camp.target="gate/"+key
			camp.prompt=cards[key]+" карта"
			return
	for k in cargo:
		if cargo[k].global_position.distance_to(p)<3.25:
			camp.target=k
			camp.prompt="Забрать груз"
			return
	for k in docks:
		if (docks[k].position-Vector3.UP*1.3).distance_to(p)<3.4:
			camp.target="@boat"
			camp.prompt="Выбрать маршрут"
			return
func use(id:String)->bool:
	if trade.use(id):return true
	if id.begins_with("depth/"):arena.transmit("",-1,{"interact":id})
	elif id=="@boat":game.hud.open_page("travel")
	elif id=="@air":arena.transmit("",-1,{"balloon":true})
	elif id.begins_with("gate/"):
		if game.player.arms.current=="card":
			game.player.arms.play("attack")
			swipe(id)
		else:game.flash("Возьми карту в руку")
	elif id.begins_with("ship/"):arena.transmit("",-1,{"interact":id})
	else:return false
	return true
func swipe(id:String):
	if not await game.player.arms.reach("attack",.218):return
	if game.player.arms.current=="card":arena.transmit("",-1,{"interact":id})
