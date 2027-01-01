extends Skeleton3D
const Data=preload("res://scripts/data.gd")
var bank
var spec:Dictionary
var events:Dictionary={}
var species:=""
signal paw(kind:String,where:Vector3)
var current:=""
var stamp:=-1
var attack_time:=0.
var phase:=0.
var wait:=0.
var falling:=false
var previous:Array[Transform3D]=[]
var blend:=0.
func setup(db,tag:String):
	species=tag
	bank=db
	spec=bank.meta[tag]
	var skin:=Skin.new()
	for j in int(spec.bones):
		add_bone("bone%d"%j)
		skin.add_bind(j,Transform3D.IDENTITY)
	var node:=MeshInstance3D.new()
	if not spec.has("resource"):
		var mesh:ArrayMesh=bank.mesh(spec.mesh)
		for i in mesh.get_surface_count():
			var mat:=StandardMaterial3D.new()
			mat.cull_mode=BaseMaterial3D.CULL_DISABLED
			mat.roughness=.92
			mat.albedo_texture=load("res://models/"+spec.tex[mini(i,spec.tex.size()-1)]+".png")
			mesh.surface_set_material(i,mat)
		spec.resource=mesh
	node.mesh=spec.resource
	node.skin=skin
	node.skeleton=NodePath("..")
	node.custom_aabb=AABB(Vector3(-2,-1,-3),Vector3(4,5,6))
	add_child(node)
	animate(.001,0,0,-1,false)

func animate(dt:float,dist:float,gait:int,attack:int,dead:bool):
	if dead:
		falling=true
		return
	if stamp>=0 and stamp!=attack and spec.clips.has("attack"):attack_time=minf(1.34,spec.clips.attack.time)
	stamp=attack
	attack_time-=dt
	var key:String="attack" if attack_time>0 else ["idle","walk","run"][gait]
	var track:Dictionary=spec.clips[key]
	if key!=current:
		previous.clear()
		if not current.is_empty():
			for i in get_bone_count():previous.append(get_bone_pose(i))
		current=key
		phase=0.
		blend=0.
		wait=0.
		if not track.has("data"):track.data=bank.floats(track.poses)
	var last:=phase
	phase=fmod(phase+dt,float(track.time))
	var lookup:=species+"/"+key
	if dist<=26. and events.has(lookup):
		for tick in events[lookup].markers:
			var at:float=tick[0]
			if (last<at and at<=phase) or (phase<last and (at>last or at<=phase)):
				paw.emit(species,position)
				wait=0. # show the contact pose on the frame that plays its sound
	blend=minf(1.,blend+dt*6.8)
	wait-=dt
	if wait>0:return
	wait=.12 if dist>34 else (.052 if dist>15 else .023)
	var frames:int=int(track.frames)-1
	var pos:=phase/float(track.time)*frames
	var base:=mini(int(pos),frames-1)
	var stride:=get_bone_count()*12
	for i in get_bone_count():
		var off:=base*stride+i*12
		var t:=Data.pose(track.data,off).interpolate_with(Data.pose(track.data,off+stride),pos-base)
		if blend<1. and previous.size():t=previous[i].interpolate_with(t,blend)
		set_bone_pose(i,t)
