extends Node3D
const Data = preload("res://scripts/data.gd")
var pack
var sites:=[]
var texture_group:=0
var high_detail:=false
func detail(enable:bool):
	for node in sites:node.detail(enable)
	if high_detail==enable:return
	high_detail=enable
	if enable:
		var entries=JSON.parse_string(FileAccess.get_file_as_string("res://models/architecture7.json"))[texture_group]
		var rects:=PackedVector3Array()
		rects.resize(256)
		for slot in entries:
			var tile:Array=entries[slot]
			rects[int(slot)]=Vector3(tile[0],tile[1],tile[2])
		material.set_shader_parameter("rectangles",rects)
	material.set_shader_parameter("architecture",load("res://hd/architecture7.png") if enable else null)
	material.set_shader_parameter("enhanced",enable)

var vessel:Node3D
var material := ShaderMaterial.new()
var land
var last := Vector3(10000.,0.,0.)
var rendered := {}
var physical := {}
var pending := []
var actors := []
var walls := []
var places := []
var used_usec := 0
var solid_queue := []
var cached_shapes := {}

func setup(island,tag:="districts"):
	land = island
	pack=Data.new(tag)
	if tag=="cargoshiptest":pack.meta.ship=true
	if tag=="districts" and island.info.has("sites"):
		for row in island.info.sites+[["cargoshiptest",-915,0,0]]:
			var node=get_script().new()
			add_child(node)
			node.position=Vector3(row[1],row[2],row[3])
			node.setup(island,row[0])
			sites.append(node)
			if row[0]=="cargoshiptest":vessel=node

	material.shader = load("res://shaders/structures.gdshader")
	material.set_shader_parameter("atlas",load("res://models/buildings.png" if tag=="districts" else "res://models/buildings236.png"))
	material.set_shader_parameter("trade_tiles",tag.begins_with("z603_"))
	if tag!="districts":material.set_shader_parameter("supplement",load("res://models/surfaces603.png" if tag.begins_with("z603_") else "res://models/surfaces602.png"))
	texture_group=0 if tag=="districts" else 1
	detail(island.quality==2)
	places = pack.meta.places.duplicate()
	if tag=="districts":places.append_array(island.info.get("sites",[]))
	for s in pack.meta.sectors:
		actors.append(Vector3(s[1],s[2],s[3]))
	for s in pack.meta.solids:
		walls.append(Vector3(s[0],s[1],s[2]))

func _render(i: int):
	var s: Array = pack.meta.sectors[i]
	var obj := MeshInstance3D.new()
	obj.name = "Sector%d" % i
	obj.mesh = pack.mesh({"v":s[5],"n":s[6],"uv":s[7],"uv2":s[8],"colors":s[10],"idx":[s[9]]},material)
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(obj)
	rendered[i]=obj

func _solid(i: int):
	var s: Array = pack.meta.solids[i]
	var solid:StaticBody3D
	if pack.meta.has("ship"):
		var moving:=AnimatableBody3D.new()
		moving.sync_to_physics=false
		solid=moving
	else:solid=StaticBody3D.new()
	var node := CollisionShape3D.new()
	if not cached_shapes.has(i):
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(pack.vec3(s[4]))
		if cached_shapes.size()>=22:
			cached_shapes.erase(cached_shapes.keys()[0])
		cached_shapes[i]=shape
	node.shape=cached_shapes[i]
	solid.add_child(node)
	add_child(solid)
	physical[i]=solid

func update_near(pos: Vector3, force := false):
	for node in sites:node.update_near(pos-node.position,force)
	if not force and pos.distance_squared_to(last) < 36.:
		return
	last=pos
	var reach: Array = [land.draw_distance*.84,94.+land.quality*32.,38.+land.quality*11.]
	pending.clear()
	solid_queue.clear()
	for i in actors.size():
		var s: Array = pack.meta.sectors[i]
		var dist := pos.distance_to(actors[i])-float(s[4])
		if dist > float(reach[int(s[0])]):
			if rendered.has(i) and dist > float(reach[int(s[0])])+28.:
				rendered[i].queue_free()
				rendered.erase(i)
			continue
		if not rendered.has(i):
			pending.append([dist+int(s[0])*14.,i])
	for i in walls.size():
		var s: Array = pack.meta.solids[i]
		var dist := pos.distance_to(walls[i])-float(s[3])
		if dist < 24. and not physical.has(i):
			if force or dist<9.:
				_solid(i)
			else:
				solid_queue.append([dist,i])
		elif dist > 40. and physical.has(i):
			physical[i].queue_free()
			physical.erase(i)
	solid_queue.sort_custom(func(a,b):return a[0]>b[0])
	pending.sort_custom(func(a,b):return a[0]>b[0])
	if force:
		fill(10000000)

func fill(budget := 1400):
	for node in sites:
		if not node.solid_queue.is_empty() or not node.pending.is_empty():node.fill(budget)
	var t := Time.get_ticks_usec()
	if not solid_queue.is_empty():
		_solid(solid_queue.pop_back()[1])
	while not pending.is_empty() and Time.get_ticks_usec()-t<budget:
		var next: Array = pending.pop_back()
		_render(next[1])
		if Time.get_ticks_usec()-t>=budget:
			break
	used_usec=Time.get_ticks_usec()-t
