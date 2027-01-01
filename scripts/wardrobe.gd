extends SubViewport
const Data=preload("res://scripts/data.gd")
var body:=Node3D.new()
var worn:=[]
var models:={}
var apparel=Data.new("apparel")
func include_piece(key:String):
	if models.has(key) or not apparel.meta.has(key):return
	var node:=Node3D.new()
	body.add_child(node)
	models[key]=node
	for part in apparel.meta[key]:
		var obj:=MeshInstance3D.new()
		obj.mesh=apparel.mesh(part[0])
		for i in obj.mesh.get_surface_count():
			var mat:=StandardMaterial3D.new()
			mat.cull_mode=BaseMaterial3D.CULL_DISABLED
			if part[1].size()>0:mat.albedo_texture=load("res://models/"+part[1][mini(i,part[1].size()-1)]+".png")
			obj.mesh.surface_set_material(i,mat)
		node.add_child(obj)

func _ready():
	size=Vector2i(352,512)
	own_world_3d=true
	transparent_bg=true
	render_target_update_mode=UPDATE_ONCE
	add_child(body)
	body.rotation.y=-.27
	var cam:=Camera3D.new()
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=1.89
	cam.position=Vector3(0,.9,3)
	var env:=Environment.new()
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("e4dfd4")
	env.ambient_light_energy=.56
	cam.environment=env
	add_child(cam)
	for i in 2:
		var sun:=DirectionalLight3D.new()
		sun.rotation_degrees=Vector3(-35,-34 if not i else 144,0)
		sun.light_energy=.92 if not i else 1.15
		sun.light_color=Color("fff3dc") if not i else Color("a7bcd4")
		add_child(sun)
	var data=Data.new("wardrobe")
	for key in data.meta:
		var spec:Array=data.meta[key]
		var mesh:=MeshInstance3D.new()
		var mat:=StandardMaterial3D.new()
		if spec[1]!="":mat.albedo_texture=load("res://models/"+spec[1]+".png")
		else:mat.albedo_color=Color("594e45")
		if key in ["head","hands","torso","feet","legs"]:mat.albedo_color=Color("e6b69b")
		mat.roughness=.84
		mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		mesh.mesh=data.mesh(spec[0],mat)
		body.add_child(mesh)
		models[key]=mesh
func show_gear(gear:Array):
	if worn==gear:return
	worn=gear.duplicate(true)
	var keys:=[]
	for slot in worn:
		if not slot.is_empty():keys.append(slot[0])
	for key in keys:include_piece(key)
	var suit:bool="hazmatsuit" in keys
	var pants:bool=suit or keys.any(func(k):return "pants" in k or "trousers" in k)
	for k in models:
		var active:bool=k in keys or k in ["head","eyes","hands"]
		match k:
			"shorts":active=not pants and not "pants.shorts" in keys and not "attire.hide.skirt" in keys
			"legs":active=not pants
			"head","eyes":active=not suit
			"hands":active=not suit and not keys.any(func(k):return "gloves" in k)
			"torso":active=not suit and not keys.any(func(k):return k in ["burlap.shirt","hoodie","shirt.collared","tshirt.long","heavy.plate.jacket"])
			"straps":active="metal.facemask" in keys
			"feet":active=not suit and not keys.any(func(k):return "boots" in k or "shoes" in k)
		models[k].visible=active
	render_target_update_mode=UPDATE_ONCE
func spin(dx:float):
	body.rotation.y+=dx*.012
	render_target_update_mode=UPDATE_ONCE
