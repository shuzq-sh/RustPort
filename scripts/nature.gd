extends Node3D
const Data = preload("res://scripts/data.gd")
var pack = Data.new("natural")
var cache := {}
var materials := {}
var land
var rocks := {}
var groups := {}
var nearby := {}
var gathered := {}
var grass := {}
var damage := {}
var last := Vector3(4000.,0.,0.)
var last_grass := Vector2i(-500,-500)
var world := {}
var transforms: Array[Transform3D]
var names: Array[String]
var radii := PackedFloat32Array()
var types: Array[String]
var terrain_mask: Image
var foliage := load("res://shaders/foliage.gdshader")
var mineral := load("res://shaders/stone.gdshader")
var grass_radius := 24.
var shapes := {}
var grass_enabled := true
var density:=0

func setup(island):
	land=island
	terrain_mask=land.mask
	var data := FileAccess.get_file_as_bytes(land.region+"resources.bin").to_float32_array()
	assert(data.size() == int(land.info.resource_count)*7)
	for i in range(0,data.size(),7):
		var p := Vector3(data[i],data[i+1],data[i+2])
		var id := names.size()
		var model: String = land.info.models[int(data[i+5])]
		var tr := Transform3D(Basis(Vector3.UP,data[i+3]).scaled(Vector3.ONE*data[i+4]),p)
		var key := _cell(p)
		if not world.has(key):
			world[key]=[]
		world[key].append(id)
		transforms.append(tr)
		names.append(model)
		radii.append(data[i+6])
		types.append(pack.meta.models[model].kind)

func _cell(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x/48.),floori(pos.z/48.))

var hd:=false
var sources:={}
func detail(on:bool):
	if hd==on:return
	hd=on
	for k in sources:assign_texture(materials[k],sources[k])

func assign_texture(mat:ShaderMaterial,k:String):
	var path:="res://hd/"+k+".png"
	var tex=load(path if hd and ResourceLoader.exists(path) else "res://models/"+k+".png")
	if mat.shader==foliage:mat.set_shader_parameter("leaves",tex)
	else:
		mat.set_shader_parameter("base_map",tex)
		mat.set_shader_parameter("detail",load("res://hd/rock.png" if hd else "res://textures/rock.png"))
		mat.set_shader_parameter("hd",hd)

func _mesh(tag: String, lod: int) -> ArrayMesh:
	var key := tag+str(lod)
	if cache.has(key):
		return cache[key]
	var spec: Dictionary = pack.meta.models[tag]
	var block: Array = spec.lods[mini(lod,spec.lods.size()-1)]
	var tex: String = block[1]
	var category: String = block[2]
	var instance_key := tex+category
	if not materials.has(instance_key):
		var mat := ShaderMaterial.new()
		if category in ["tree","leaf","patch","bush"]:
			mat.shader = foliage
			mat.set_shader_parameter("category",2 if category=="leaf" else 1 if category=="patch" else 0)
			mat.set_shader_parameter("radius",grass_radius)
			var tone := Vector3(1.03,1.07,.94)
			if category=="patch":
				tone=Vector3(.83,1.03,.59)
			if category=="leaf":
				tone=Vector3(.80,.89,.75)
			mat.set_shader_parameter("tint",tone)
		else:
			mat.shader=mineral
			var tone := Vector3(.87,.834,.78)
			if category=="ore":
				tone=Vector3(1.03,1.04,1.0)
				mat.set_shader_parameter("weight",.17)
				mat.set_shader_parameter("roughness",.52 if tag!="stone-ore" else .83)
			elif category=="cliff":
				mat.set_shader_parameter("weight",.8)
				tone=Vector3(.87,.847,.805)
			mat.set_shader_parameter("tint",tone)
		assign_texture(mat,tex)
		sources[instance_key]=tex
		materials[instance_key] = mat
	var grid: ArrayMesh = pack.mesh(pack.meta.meshes[block[0]],materials[instance_key])
	cache[key]=grid
	return grid

func _multi(mesh: ArrayMesh, xf: Array, shadow := true) -> MultiMeshInstance3D:
	var rows:=PackedFloat32Array()
	for tr in xf:rows.append_array(_row(tr))
	return _multi_rows(mesh,rows,shadow)

func _multi_rows(mesh: ArrayMesh, rows: PackedFloat32Array, shadow: bool) -> MultiMeshInstance3D:
	var item := MultiMeshInstance3D.new()
	var many := MultiMesh.new()
	many.transform_format=MultiMesh.TRANSFORM_3D
	many.mesh=mesh
	_fill(many,rows)
	item.multimesh=many
	if not shadow:
		item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)
	return item

func shape_for(tag: String) -> ConcavePolygonShape3D:
	if not shapes.has(tag):
		var shape:=ConcavePolygonShape3D.new()
		shape.backface_collision=true
		shape.set_faces(_mesh(tag,0).get_faces())
		shapes[tag]=shape
	return shapes[tag]

func _rocks(pos: Vector3):
	var loc := Vector2(pos.x,pos.z)
	for index in pack.meta.cliffs.size():
		var c: Array = pack.meta.cliffs[index]
		var range_xz := loc.distance_to(Vector2(c[1],c[2]))
		var large: bool = pack.meta.models[c[0]].kind=="cliff"
		var cutoff := float(land.draw_distance)+46. if large else 207.
		if range_xz>cutoff:
			if rocks.has(index):
				rocks[index].node.queue_free()
				if rocks[index].wall:
					rocks[index].wall.queue_free()
				rocks.erase(index)
			continue
		var lod := 0 if range_xz<99. else 1 if range_xz<211. else 2
		if land.quality==0 and not large and range_xz>64.:
			lod=1 if range_xz<86. else 2
		if not rocks.has(index):
			var poses := pack.floats(c[3])
			var xf := []
			for i in range(0,poses.size(),12):
				var tr:=Data.pose(poses,i)
				var include:=true
				for site in land.info.get("sites",[]):
					if absf(tr.origin.x-site[1])<site[4]+8 and absf(tr.origin.z-site[3]-site[6])<site[5]+8:
						include=false
						break
				if include:
					var dy:float=land.sample(tr.origin.x,tr.origin.z)-tr.origin.y
					if dy< -2. and not large:tr.origin.y+=dy
					xf.append(tr)
			if not xf.size():continue
			var node := _multi(_mesh(c[0],lod),xf,lod<2)
			rocks[index]={"node":node,"lod":lod,"wall":null,"transforms":xf}
		var item: Dictionary = rocks[index]
		if item.lod!=lod:
			item.lod=lod
			item.node.multimesh.mesh=_mesh(c[0],lod)
			item.node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod<2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if range_xz<85. and item.wall==null:
			# The same cliff prototype occurs hundreds of times. Its local BVH can
			# be reused. Keep each instance transform on its individual shape.
			var solid := StaticBody3D.new()
			var shape := shape_for(c[0])
			for tr in item.transforms:
				var collider := CollisionShape3D.new()
				collider.shape=shape
				collider.transform=tr
				solid.add_child(collider)
			add_child(solid)
			item.wall=solid
		elif range_xz>108. and item.wall!=null:
			item.wall.queue_free()
			item.wall=null

func _create_close(id: int, lod: int):
	var body := StaticBody3D.new()
	var tr := transforms[id]
	var scale_factor := tr.basis.x.length()
	body.position=tr.origin
	body.set_meta("gather",id)
	body.collision_layer=2
	var shape := CollisionShape3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh=_mesh(names[id],lod)
	mesh.transform=Transform3D(tr.basis,Vector3.ZERO)
	if types[id]=="tree":
		var trunk := CylinderShape3D.new()
		trunk.radius=radii[id]
		trunk.height=minf(14.,float(pack.meta.models[names[id]].bounds[1][1])*.63*scale_factor)
		shape.position.y=trunk.height*.5-.35
		shape.shape=trunk
	else:
		# One collision mesh per model. Its instance carries the turn and the uniform scale.
		shape.shape=shape_for(names[id])
		shape.transform=Transform3D(tr.basis,Vector3.ZERO)
	body.add_child(mesh)
	body.add_child(shape)
	add_child(body)
	nearby[id]={"body":body,"mesh":mesh,"lod":lod}

# MultiMesh rows: three basis rows, each followed by its origin component.
func _row(tr:Transform3D)->PackedFloat32Array:
	var b:=tr.basis
	var o:=tr.origin
	return PackedFloat32Array([b.x.x,b.y.x,b.z.x,o.x,b.x.y,b.y.y,b.z.y,o.y,b.x.z,b.y.z,b.z.z,o.z])

# Ready instance data and height limits of one 48 m cell, kept between updates.
var cell_cache:={}
func _cell_data(cell:Vector2i)->Dictionary:
	if cell_cache.has(cell):return cell_cache[cell]
	var tags:={}
	var low:=INF
	var high:=-INF
	for id in world[cell]:
		var tr:=transforms[id]
		low=minf(low,tr.origin.y)
		high=maxf(high,tr.origin.y)
		var tag:=names[id]
		if not tags.has(tag):tags[tag]=[types[id],PackedFloat32Array()]
		tags[tag][1].append_array(_row(tr))
	var entry:={"tags":tags,"low":low,"high":high}
	cell_cache[cell]=entry
	return entry

func _plants(pos: Vector3):
	var key := _cell(pos)
	var keep := {}
	var batches := {}
	var distance: float = minf(land.draw_distance,[235.,374.,450.][land.quality])
	var near_lod:=52. if hd else 26.
	var mid_lod:=53. if land.quality==0 else 130. if hd else 80.
	var extent := ceili(distance/48.)+1
	var changed:={}
	for id in gathered:changed[_cell(transforms[id].origin)]=true
	for x in range(key.x-extent,key.x+extent+1):
		for z in range(key.y-extent,key.y+extent+1):
			var cell := Vector2i(x,z)
			if not world.has(cell):
				continue
			var info:=_cell_data(cell)
			# Nearest and farthest possible distance from the player to anything in the cell.
			var ax:=maxf(maxf(x*48.-pos.x,pos.x-(x+1)*48.),0.)
			var az:=maxf(maxf(z*48.-pos.z,pos.z-(z+1)*48.),0.)
			var ay:=maxf(maxf(info.low-pos.y,pos.y-info.high),0.)
			var nearest:=sqrt(ax*ax+ay*ay+az*az)
			if nearest>distance:continue
			var bx:=maxf(absf(x*48.-pos.x),absf((x+1)*48.-pos.x))
			var bz:=maxf(absf(z*48.-pos.z),absf((z+1)*48.-pos.z))
			var by:=maxf(absf(info.low-pos.y),absf(info.high-pos.y))
			var farthest:=sqrt(bx*bx+by*by+bz*bz)
			# A distant untouched cell has one level of detail, so it is copied whole.
			if nearest>maxf(142.,mid_lod) and farthest<=distance and not changed.has(cell):
				for tag in info.tags:
					var pair:Array=info.tags[tag]
					if pair[0]=="ore" or pair[0]=="bush":continue
					var whole:String=tag+"#2"
					if not batches.has(whole):batches[whole]=[tag,2,PackedFloat32Array()]
					batches[whole][2].append_array(pair[1])
				continue
			for id in world[cell]:
				if gathered.has(id):
					continue
				var tr := transforms[id]
				var dist := tr.origin.distance_to(pos)
				if dist>distance:
					continue
				var kind := types[id]
				if kind=="ore" and dist>142.:
					continue
				if kind=="bush" and dist>85.:
					continue
				var lod := 0 if dist<near_lod else 1 if dist<mid_lod else 2
				# Bodies appear at 39 m and go at 46 m, so standing on the border does not rebuild them.
				if kind!="bush" and (dist<39. or (dist<46. and nearby.has(id))):
					keep[id]=true
					if not nearby.has(id):
						_create_close(id,lod)
					elif nearby[id].lod!=lod:
						nearby[id].lod=lod
						nearby[id].mesh.mesh=_mesh(names[id],lod)
				else:
					var tag := names[id]
					var group := tag+"#"+str(lod)
					if not batches.has(group):
						batches[group]=[tag,lod,PackedFloat32Array()]
					batches[group][2].append_array(_row(tr))
	for id in nearby.keys():
		if not keep.has(id):
			nearby[id].body.queue_free()
			nearby.erase(id)
	for name_key in groups.keys():
		if not batches.has(name_key):
			groups[name_key].queue_free()
			groups.erase(name_key)
	for group in batches:
		var b: Array = batches[group]
		var rows:PackedFloat32Array=b[2]
		if groups.has(group):
			_fill(groups[group].multimesh,rows)
		else:
			groups[group]=_multi_rows(_mesh(b[0],b[1]),rows,b[1]<2)

func _fill(many:MultiMesh,rows:PackedFloat32Array):
	var total:=rows.size()/12
	if many.instance_count!=total:many.instance_count=total
	many.buffer=rows

func _plant_cell(key: Vector2i) -> Array:
	var seed_rng := RandomNumberGenerator.new()
	seed_rng.seed = int(land.info.seed) + (key.x+200)*40991+key.y
	var batches := {}
	var tries := int([28,53,102][density])
	for i in tries:
		var x := (key.x+seed_rng.randf())*10.
		var z := (key.y+seed_rng.randf())*10.
		var color := terrain_mask.get_pixel(clampi(int((x+1000.)*.512),0,1023),clampi(int((z+1000.)*.512),0,1023))
		if color.r < .12 or seed_rng.randf() > color.r*.94:
			continue
		var t:=seed_rng.randf()
		var tag: String = "grass_short" if t<.33 else "grass_mid" if t<.7 else "grass_tall" if t<.945 else "flowers" if t<.973 else "smallflowers"
		var y := float(land.sample(x,z))
		var scale_y := seed_rng.randf_range(.125,.283) * (.72+color.g*.45)
		var scale_x := scale_y*1.62
		var right := float(land.sample(x+.65,z))
		var ahead := float(land.sample(x,z+.65))
		var up := Vector3((y-right)/.65,1.,(y-ahead)/.65).normalized()
		var rotation := Basis(Quaternion(Vector3.UP,up))*Basis(Vector3.UP,seed_rng.randf_range(0.,TAU))
		var tr := Transform3D(rotation*Basis.from_scale(Vector3(scale_x,scale_y,scale_x)),Vector3(x,y-.026,z))
		if not batches.has(tag):
			batches[tag]=[]
		batches[tag].append(tr)
	var nodes := []
	for tag in batches:
		nodes.append(_multi(_mesh(tag,0),batches[tag],false))
	return nodes

func _grass(pos: Vector3,force: bool):
	var cell := Vector2i(floori(pos.x/10.),floori(pos.z/10.))
	if cell==last_grass and not force:
		return
	last_grass=cell
	var radius := int([1,2,3][density])
	grass_radius = float([14.,22.,29.][density])
	for mat in materials.values():
		if mat.shader==foliage:
			mat.set_shader_parameter("radius",grass_radius)
	for k in grass.keys():
		if absi(k.x-cell.x)>radius or absi(k.y-cell.y)>radius or force or not grass_enabled:
			for node in grass[k]:
				node.queue_free()
			grass.erase(k)
	sowing.clear()
	if not grass_enabled:return
	for x in range(cell.x-radius,cell.x+radius+1):
		for z in range(cell.y-radius,cell.y+radius+1):
			var k := Vector2i(x,z)
			if not grass.has(k):
				if force:grass[k]=_plant_cell(k)
				else:sowing.append(k)

# New grass starts beyond its fade radius, so one cell per frame is enough and avoids a hitch.
var sowing:Array[Vector2i]=[]
func fill():
	while not sowing.is_empty():
		var k:Vector2i=sowing.pop_back()
		if grass.has(k):continue
		grass[k]=_plant_cell(k)
		return

func update_near(pos: Vector3, force := false):
	if not force and pos.distance_squared_to(last)<7.*7.:
		return
	last=pos
	_rocks(pos)
	_plants(pos)
	_grass(pos,force)

func shake(id: int, dir: Vector3, destroy: bool):
	if not nearby.has(id):
		return
	var item: Dictionary = nearby[id]
	var mesh: MeshInstance3D = item.mesh
	var strength := .052 if types[id]=="ore" else .029
	# Two tweens moving one mesh make it jump between blows.
	if item.has("tween") and item.tween.is_valid():
		item.tween.kill()
	if destroy:
		gathered[id]=true
		nearby.erase(id)
		item.body.collision_layer=0
		var tween := create_tween()
		if types[id]=="tree":
			tween.tween_property(mesh,"rotation",Vector3(dir.z*1.45,mesh.rotation.y,-dir.x*1.45),1.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(mesh,"scale",Vector3.ONE*.015,.31)
		tween.tween_callback(item.body.queue_free)
	else:
		var tween := create_tween()
		item.tween=tween
		tween.tween_property(mesh,"position",dir*strength,.052)
		tween.tween_property(mesh,"position",Vector3.ZERO,.15).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
