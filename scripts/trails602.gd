extends Node3D
var active:=0
func sparks(pos:Vector3,kind:String):
	if active>=26:return
	var burst:=kind in ["blast","explosion"]
	var smoke:=kind=="smoke"
	var blood:=kind=="blood"
	var fire:=kind=="fire"
	var node:=GPUParticles3D.new()
	var m:=ParticleProcessMaterial.new()
	var mesh:=SphereMesh.new()
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo=true
	mesh.material=mat
	mesh.radial_segments=6
	mesh.rings=3
	mesh.radius=.5
	mesh.height=1.
	node.draw_pass_1=mesh
	node.amount=32 if burst else 6
	node.one_shot=true
	node.explosiveness=.98
	node.lifetime=1.1 if smoke else (.65 if burst else .21)
	node.visibility_aabb=AABB(Vector3(-6,-6,-6),Vector3.ONE*12)
	m.direction=Vector3.UP
	m.spread=164. if burst else 74.
	m.initial_velocity_min=2. if burst else .1
	m.initial_velocity_max=8. if burst else (.7 if smoke else 2.)
	m.gravity=Vector3.UP*.65 if smoke else Vector3.DOWN*6.
	m.scale_min=.23 if smoke or burst else .015
	m.scale_max=.74 if smoke or burst else (.16 if fire else .058)
	var ramp:=GradientTexture1D.new()
	ramp.gradient=Gradient.new()
	var start:=Color("ffeaab") if burst or fire else (Color("971912") if blood else Color("a4a09788"))
	ramp.gradient.colors=PackedColorArray([start,Color("ff6515") if burst else start,Color("46414000")])
	ramp.gradient.offsets=PackedFloat32Array([0.,.27,1.])
	m.color_ramp=ramp
	node.process_material=m
	node.position=pos
	add_child(node)
	active+=1
	node.finished.connect(func():active-=1;node.queue_free())
	node.emitting=true
	if burst:
		flash(pos,5.,.32)
		sparks(pos+Vector3.UP*.45,"smoke")

func flash(pos:Vector3,r:float,duration:float):
	var lamp:=OmniLight3D.new()
	lamp.light_color=Color("ffac63")
	lamp.light_energy=3.
	lamp.omni_range=r
	add_child(lamp)
	lamp.position=pos
	var tw:=lamp.create_tween()
	tw.tween_property(lamp,"light_energy",0.,duration)
	tw.tween_callback(lamp.queue_free)

func trail(obj:Node3D):
	var emitter:=GPUParticles3D.new()
	var m:=ParticleProcessMaterial.new()
	m.gravity=Vector3.UP*.63
	m.initial_velocity_max=.43
	m.spread=160.
	m.scale_min=.16
	m.scale_max=.38
	var ramp:=GradientTexture1D.new()
	ramp.gradient=Gradient.new()
	ramp.gradient.colors=PackedColorArray([Color("fff3ac"),Color("b4afa4aa"),Color("82827e00")])
	ramp.gradient.offsets=PackedFloat32Array([0.,.12,1.])
	m.color_ramp=ramp
	emitter.amount=66
	emitter.local_coords=false
	emitter.lifetime=.55
	emitter.process_material=m
	emitter.visibility_aabb=AABB(Vector3(-40,-40,-40),Vector3.ONE*80)
	var mesh:=SphereMesh.new()
	mesh.radial_segments=6
	mesh.rings=3
	mesh.radius=.5
	mesh.height=1.
	var mat:=StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo=true
	mesh.material=mat
	emitter.draw_pass_1=mesh
	obj.add_child(emitter)
	emitter.emitting=true

func trace(a:Vector3,b:Vector3,flight:=.09):
	if a.distance_to(b)<.1:return
	var tracer:=MeshInstance3D.new()
	var beam:=BoxMesh.new()
	beam.size=Vector3(.016,.016,minf(1.5,a.distance_to(b)))
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color("ffcf75")
	beam.material=mat
	tracer.mesh=beam
	add_child(tracer)
	tracer.position=a
	tracer.look_at(b,Vector3.RIGHT if absf((b-a).normalized().y)>.995 else Vector3.UP)
	flash(a,2.,.065)
	var tw:=tracer.create_tween()
	tw.tween_property(tracer,"position",b,maxf(flight,.016))
	tw.tween_callback(tracer.queue_free)
