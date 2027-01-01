extends Node3D
const STEP := 2000. / 1024.
const PITCH := 62.5
const SIDE := 1025
var grid: PackedFloat32Array
var sea: PackedFloat32Array
var heights: ImageTexture
var water: ImageTexture
var mask: Image
var info: Dictionary
var land_mat := ShaderMaterial.new()
var ocean_mat := ShaderMaterial.new()
var tiles := {}
var ground_grids: Array[ArrayMesh] = []
var last_tile := Vector2i(-100,-100)
var quality := 1
var sunlight := DirectionalLight3D.new()
var world_env := Environment.new()
var sun_dir := Vector3(.51,.72,-.49).normalized()
var region:="res://island/"
var draw_distance := 470.

func _ready():
	info = JSON.parse_string(FileAccess.get_file_as_string(region+"map.json"))
	var raw := FileAccess.get_file_as_bytes(region+"elevation.bin")
	grid = raw.to_float32_array()
	heights = ImageTexture.create_from_image(Image.create_from_data(SIDE,SIDE,false,Image.FORMAT_RF,raw))
	raw = FileAccess.get_file_as_bytes("res://island/water.bin")
	sea = raw.to_float32_array()
	water = ImageTexture.create_from_image(Image.create_from_data(SIDE,SIDE,false,Image.FORMAT_RF,raw))
	mask = load(region+"cover.png").get_image()
	_light()
	_physics()
	land_mat.shader = load("res://shaders/land.gdshader")
	land_mat.set_shader_parameter("heights",heights)
	for key in ["normals","ground","weights","cover","clouds","grass","sand","rock","soil","asphalt"]:
		var path := "res://island/" if key in ["normals","ground","weights","cover","clouds"] else "res://textures/"
		if key in ["ground","cover","clouds","normals"]:path=region
		var name_in_folder: String = {"weights":"layers","soil":"dirt","asphalt":"asphalt_a_diff"}.get(key,key)
		land_mat.set_shader_parameter(key,load(path+name_in_folder+".png"))
	ocean_mat.shader = load("res://shaders/water.gdshader")
	ocean_mat.set_shader_parameter("heights",heights)
	ocean_mat.set_shader_parameter("water",water)
	ocean_mat.set_shader_parameter("noise_map",load(region+"clouds.png"))
	for count in [32,16,8,8]:
		ground_grids.append(_grid(count))
	set_detail(1)

func _light():
	var world := WorldEnvironment.new()
	var sky := Sky.new()
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/sky.gdshader")
	material.set_shader_parameter("clouds",load(region+"clouds.png"))
	material.set_shader_parameter("sun_dir",sun_dir)
	sky.sky_material = material
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	world_env.sky = sky
	world_env.background_mode = Environment.BG_SKY
	world_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world_env.ambient_light_color = Color(.756,.828,.92)
	world_env.ambient_light_energy = .61
	world_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	world_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	world_env.tonemap_exposure = .94
	world_env.tonemap_white = 4.5
	world_env.fog_enabled = true
	world_env.fog_mode = Environment.FOG_MODE_DEPTH
	world_env.fog_depth_begin = 24.0
	world_env.fog_depth_end = 490.0
	world_env.fog_depth_curve = 1.7
	world_env.fog_density = 1.0
	world_env.fog_light_color = Color(.77,.842,.902)
	world_env.fog_light_energy = .84
	world_env.fog_sky_affect = .04
	world_env.fog_sun_scatter = .06
	world.environment = world_env
	add_child(world)
	sunlight.light_color = Color(1.0,.93,.818)
	sunlight.light_energy = 1.23
	sunlight.light_angular_distance = .42
	sunlight.shadow_enabled = true
	sunlight.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sunlight.directional_shadow_split_1 = .29
	sunlight.directional_shadow_max_distance = 44.
	sunlight.directional_shadow_blend_splits = true
	sunlight.shadow_bias = .035
	sunlight.shadow_normal_bias = 1.65
	sunlight.shadow_opacity = .82
	add_child(sunlight)
	sunlight.look_at(-sun_dir,Vector3.UP)

func _physics():
	var surface := StaticBody3D.new()
	var form := CollisionShape3D.new()
	var shape := HeightMapShape3D.new()
	shape.map_width = SIDE
	shape.map_depth = SIDE
	var data := grid.duplicate()
	for i in data.size():
		data[i] *= 1. / STEP
	shape.map_data = data
	form.shape = shape
	form.scale = Vector3.ONE*STEP
	surface.add_child(form)
	add_child(surface)

func sample(x: float, z: float, wet := false) -> float:
	var px := clampf(x / STEP + 512.,0.,1023.999)
	var pz := clampf(z / STEP + 512.,0.,1023.999)
	var xi := int(px)
	var zi := int(pz)
	var h := sea if wet else grid
	var i := zi*SIDE+xi
	var u := px-xi
	var v := pz-zi
	if u+v <= 1.:
		return h[i]+(h[i+1]-h[i])*u+(h[i+SIDE]-h[i])*v
	return h[i+SIDE+1]+(h[i+SIDE]-h[i+SIDE+1])*(1.-u)+(h[i+1]-h[i+SIDE+1])*(1.-v)

func _grid(n: int) -> ArrayMesh:
	var positions := PackedVector3Array()
	var indices := PackedInt32Array()
	var width := n+3
	for row in range(-1,n+2):
		for col in range(-1,n+2):
			var skirt := row<0 or col<0 or row>n or col>n
			positions.append(Vector3(float(clampi(col,0,n))*PITCH/n,-15. if skirt else 0.,float(clampi(row,0,n))*PITCH/n))
			if col<n+1 and row<n+1:
				var i := (row+1)*width+col+1
				indices.append_array(PackedInt32Array([i,i+1,i+width,i+1,i+width+1,i+width]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.custom_aabb = AABB(Vector3(0,-110,0),Vector3(PITCH,300,PITCH))
	return mesh

func set_detail(n: int):
	if n!=quality:
		var path:="res://hd/" if n==2 else "res://textures/"
		for param in ["grass","sand","rock","soil","asphalt"]:
			var f:String={"soil":"dirt","asphalt":"asphalt_a_diff"}.get(param,param)
			land_mat.set_shader_parameter(param,load(path+f+".png"))
		land_mat.set_shader_parameter("hd",n==2)
	quality = n
	draw_distance = [295.,466.,630.][n]
	sunlight.shadow_enabled = n>0
	sunlight.directional_shadow_max_distance = 40. if n < 2 else 64.
	world_env.fog_depth_end = draw_distance
	last_tile = Vector2i(-100,-100)

func update_near(pos: Vector3, force := false):
	var tile := Vector2i(floori(pos.x/16.0),floori(pos.z/16.0))
	if tile == last_tile and not force:
		return
	last_tile = tile
	var need := {}
	var a := Vector2(pos.x,pos.z)
	var reach := ceili(draw_distance/PITCH)+1
	var cen := Vector2i(floori(a.x/PITCH),floori(a.y/PITCH))
	for x in range(cen.x-reach,cen.x+reach+1):
		for z in range(cen.y-reach,cen.y+reach+1):
			var key := Vector2i(x,z)
			var dist := a.distance_to((Vector2(key)+Vector2(.5,.5))*PITCH)
			if dist > draw_distance + 52.:
				continue
			var detail := 0 if dist<84.+quality*22. else 1 if dist<148.+quality*32. else 2 if dist<295.+quality*46. else 3
			if detail>0:
				var u:=clampi((x+16)*32,0,992)
				var v:=clampi((z+16)*32,0,992)
				var spot:=Vector2i(u,v)
				if not relief.has(spot):
					var lo:=INF
					var hi:=-INF
					for dz in range(0,33,8):
						for dx in range(0,33,8):
							var height:=grid[(v+dz)*SIDE+u+dx]
							lo=minf(lo,height)
							hi=maxf(hi,height)
					relief[spot]=hi-lo
				if relief[spot]>12.:detail=0 if dist<210. else 1
			var offshore:=x< -16 or x>=16 or z< -16 or z>=16
			need[key]=true
			if not tiles.has(key):
				var land := MeshInstance3D.new()
				land.position = Vector3(x*PITCH,0,z*PITCH)
				land.material_override = land_mat
				land.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(land)
				var ocean: MeshInstance3D
				land.visible=not offshore
				if offshore or _has_water(x,z):
					ocean = MeshInstance3D.new()
					ocean.position = land.position
					ocean.material_override = ocean_mat
					ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					add_child(ocean)
				tiles[key] = [land,ocean]
			var pair: Array = tiles[key]
			pair[0].mesh = ground_grids[detail]
			if pair[1] != null:
				pair[1].mesh = ground_grids[mini(detail,2)]
	for key in tiles.keys():
		if not need.has(key):
			for o in tiles[key]:
				if o != null:
					o.queue_free()
			tiles.erase(key)

var relief:={}
var wet_tiles:={}
func _has_water(x: int,z: int) -> bool:
	var key:=Vector2i(x,z)
	if not wet_tiles.has(key):wet_tiles[key]=_find_water(x,z)
	return wet_tiles[key]
func _find_water(x: int,z: int) -> bool:
	for j in range(0,33,2):
		for i in range(0,33,2):
			var p := (512+32*z+j)*SIDE+(512+32*x+i)
			if sea[p]>grid[p]-.58:
				return true
	return false
