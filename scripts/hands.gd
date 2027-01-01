extends Node3D
const Data = preload("res://scripts/data.gd")
const TOOLS := ["rock", "stonehatchet", "stonepickaxe"]
var books:=[Data.new("tools"),Data.new("combat"),Data.new("users7")]
var database=books[0]
var aim_amount:=0.
var aiming:=false
var prop:=""
func set_prop(key:String):
	prop=key
	if not active:return
	for node in bones.get_children():
		if node.has_meta("prop"):node.visible=node.get_meta("prop")==prop
var frozen:=false
func texture_path(key:String)->String:
	var high:="res://hd/"+key+".png"
	return high if hd and ResourceLoader.exists(high) else "res://models/"+key+".png"

var armatures := {}
var current := ""
var bones: Skeleton3D
var poses := {}
var tracks := {}
var stride := 0
signal cue(key:String)
const CUES={"ak":{"reload_start":"ak74u-reload-start","grab_magazine":"ak74u-grab-magazine","insert_magazine":"ak74u-insert-magazine","bolt_back":"ak74u-bolt-back","bolt_forward":"ak74u-bolt-forward"},"m92":{"slideopen":"m92-slide-open","clipout":"m92-clip-out","clipin":"m92-clip-in","slideshut":"m92-slide-shut"}}
var event_cursor:=0
# Sounds reach the speaker one output buffer late, so reload cues start that much earlier.
var audio_lead:=clampf(AudioServer.get_output_latency(),0.,.08)
class Mark extends RefCounted:
	signal done(ok:bool)
	var at:=0.
var marks:Array[Mark]=[]
var play_serial:=0
# Resolves on the frame where the clip itself gets to `at` seconds (clip time, not wall time).
# False means another clip interrupted it.
func reach(clip:String,at:float,speed:=1.)->bool:
	if not active or motion!=clip:
		await get_tree().create_timer(at/maxf(speed,.001)).timeout
		return true
	var mark:=Mark.new()
	mark.at=minf(at,float(tracks[clip].time))
	marks.append(mark)
	return await mark.done
func _release(ok:bool,until:=INF):
	var ready:Array[Mark]=[]
	var later:Array[Mark]=[]
	for mark in marks:
		if mark.at<=until:ready.append(mark)
		else:later.append(mark)
	marks=later
	for mark in ready:mark.done.emit(ok)
var motion := "idle"
var clock := 0.0
var rate := 1.0
var last_poses: Array[Transform3D] = []
var transition := 0.0
var transition_length := 0.0
var active := false
var contact := -1.0
var alternate := false
var movement_phase := 0.0
var blend_bob := 0.0
var yaw_sway := Vector2.ZERO
var extra := Vector3.ZERO
var is_hitting := false
var first_equip := true
signal strike

var hd:=false
var skins:={}
func detail(on:bool):
	hd=on
	for material in skins:
		material.albedo_texture=load(texture_path(skins[material]))

func _create(tag: String) -> Skeleton3D:
	var spec: Dictionary = database.meta.rigs[tag]
	var sk := Skeleton3D.new()
	sk.name = tag
	add_child(sk)
	var total := 0
	for model in spec.models:
		var skin := Skin.new()
		for j in int(model.bones):
			sk.add_bone("joint_%d" % (j + total))
			skin.add_bind(total + j, Transform3D.IDENTITY)
		total += int(model.bones)
		var node := MeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		skins[mat]=model.material
		if model.has("prop"):
			node.set_meta("prop",model.prop)
			if model.prop.begins_with("keycard_"):mat.albedo_color=Color({"keycard_blue":"4c91e0","keycard_green":"61b564","keycard_red":"ca4535"}[model.prop])
		if model.material in ["main_albedo","barrel_albedo","maggrip_albedo"]:
			mat.emission_enabled=true
			mat.emission=Color("2e2821")
			mat.emission_energy_multiplier=.54
		mat.albedo_texture = load(texture_path(model.material))
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if model.material.begins_with("viewmodel"):
			mat.albedo_color = Color(1.0,0.824,0.698)
		mat.roughness = 0.83
		mat.metallic_specular = 0.19
		mat.disable_receive_shadows = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		node.mesh = database.mesh(database.meta.meshes[model.mesh], mat)
		if tag=="ak" and model.material=="stock_albedo":node.name="Stock"
		node.custom_aabb = AABB(Vector3(-2,-2,-2), Vector3(4,4,4))
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.extra_cull_margin = 3
		node.skin = skin
		node.skeleton = NodePath("..")
		sk.add_child(node)
	sk.transform = Data.pose(PackedFloat32Array(spec.root))
	sk.position = Vector3.ZERO  # View models mount at the camera, independent of the prefab editor placement.
	armatures[tag] = sk
	return sk

func select(tag: String, instant := false, deploy_time:=0.):
	if tag == current and not instant:
		return
	_release(false)
	if bones:
		bones.hide()
	current = tag
	is_hitting = false
	contact = -1
	active=false
	aim_amount=0
	aiming=false
	for book in books:
		if book.meta.rigs.has(tag):
			database=book
			active=true
			break
	visible = active
	if not active:
		return
	bones = armatures[tag] if armatures.has(tag) else _create(tag)
	bones.show()
	set_prop(prop)
	tracks = database.meta.rigs[tag].clips
	poses.clear()
	stride = bones.get_bone_count() * 12
	var clip:="deploy" if not instant and tracks.has("deploy") else ("idle" if tracks.has("idle") else "eating")
	var speed:=1.0 if instant else 1.75
	if clip=="deploy" and deploy_time>0.:speed=float(tracks.deploy.time)/deploy_time
	play(clip,speed,0.)
	frozen=not tracks.has("idle")
	if frozen and current=="food":clock=1.57
	show_frame(clock)
	_move(0.0,0.0,false,Vector2.ZERO)

func play(clip: String, speed := 1.0, blend := 0.075):
	if not tracks.has(clip):
		return
	_release(false)
	play_serial+=1
	pose_base=-1
	shown=-1.
	frozen=false
	motion = clip
	event_cursor=0
	clock = 0
	rate = speed
	if not poses.has(motion):
		poses[motion] = database.floats(tracks[motion].poses)
	transition_length = blend
	transition = blend
	last_poses.clear()
	if blend > 0:
		for i in bones.get_bone_count():
			last_poses.push_back(bones.get_bone_pose(i))

func attack() -> bool:
	if not active or motion != "idle":
		return false
	var clip := "attack"
	if current == "rock":
		alternate = not alternate
		clip = "attack_1" if alternate else "attack_2"
	is_hitting = true
	play(clip, 1.18 if current == "rock" else 1.37, 0.05 if current == "rock" else 0.074)
	contact = -1
	for event in tracks[clip].events:
		if event[1] == "Strike":
			contact = float(event[0])
	if current != "rock":
		# On this rig the head crosses the reticle 74 ms after the controller event.
		contact += 0.074
	if contact < 0:
		contact = float(tracks[clip].time) * 0.36
	return true

func hit_confirmed():
	if not is_hitting:
		return
	var clip := "pullout"
	if current == "rock":
		clip = "strike" if alternate else "attack_2_strike"
	play(clip,1.45 if current == "rock" else 1.86,0.041)

# The two key frames around the clock stay decoded until the clock leaves them.
var pose_base:=-1
var pose_a:Array[Transform3D]=[]
var pose_b:Array[Transform3D]=[]
var shown:=-1.
func _decode(data:PackedFloat32Array,base:int):
	if base==pose_base:return
	var total:=bones.get_bone_count()
	if pose_base>=0 and base==pose_base+1 and pose_b.size()==total:
		var spare:=pose_a
		pose_a=pose_b
		pose_b=spare
	else:
		pose_a.resize(total)
		for i in total:pose_a[i]=Data.pose(data,stride*base+i*12)
	pose_b.resize(total)
	for i in total:pose_b[i]=Data.pose(data,stride*(base+1)+i*12)
	pose_base=base

func show_frame(time: float):
	if time==shown and transition<=0.:return
	shown=time if transition<=0. else -1.
	var data: PackedFloat32Array = poses[motion]
	var count := int(tracks[motion].frames)-1
	var exact := clampf(time / float(tracks[motion].time),0.,1.) * count
	if count<1:
		for i in bones.get_bone_count():bones.set_bone_pose(i,Data.pose(data,i*12))
		return
	var base := mini(int(exact),count-1)
	var f := exact-base
	_decode(data,base)
	var smoothing := 1.0
	if transition > 0:
		smoothing = smoothstep(0.0,transition_length,transition_length-transition)
	for i in bones.get_bone_count():
		var pose := pose_a[i].interpolate_with(pose_b[i],f)
		if transition > 0:
			pose = last_poses[i].interpolate_with(pose,smoothing)
		bones.set_bone_pose(i,pose)

func animate(dt: float, movement: float, running: bool, turn: Vector2):
	if not active:
		return
	aim_amount=move_toward(aim_amount,1. if aiming and motion!="reload" else 0.,dt*6.)
	if motion in ["idle","idle_ADS"] and tracks.has("idle_ADS") and aiming!=(motion=="idle_ADS"):
		play("idle_ADS" if aiming else "idle",1.,.14)
	if not frozen:clock += dt*rate
	if motion=="reload" and CUES.has(current):
		var events:Array=tracks[motion].events
		while event_cursor<events.size() and events[event_cursor][0]<=clock+audio_lead*rate:
			var event:Array=events[event_cursor]
			event_cursor+=1
			if event[1]=="DoEffect" and CUES[current].has(event[2]):cue.emit(CUES[current][event[2]])
	transition = maxf(0,transition-dt)
	if contact >= 0 and clock >= contact:
		contact = -1
		strike.emit()
	if not marks.is_empty():_release(true,clock)
	var serial:=play_serial
	if clock >= float(tracks[motion].time) and not marks.is_empty():_release(true)
	# A listener may already have started the next clip or changed the item.
	if not active:return
	if play_serial==serial and clock >= float(tracks[motion].time):
		if not tracks.has("idle"):
			frozen=true
			if current=="food":
				play("eating",1.,.08)
				frozen=true
				clock=1.57
			else:clock=0.
		elif motion in ["idle","idle_ADS"]:
			clock = fmod(clock,float(tracks[motion].time))
		else:
			is_hitting = false
			play("idle",1.0,0.085)
	show_frame(clock)
	_move(dt,movement,running,turn)

var sprint_mix:=0.
func _move(dt: float, movement: float, running: bool, turn: Vector2):
	blend_bob = lerpf(blend_bob,movement,1.0-exp(-dt*9.0))
	yaw_sway = yaw_sway.lerp(turn.limit_length(0.055),1.0-exp(-dt*9.0))
	var amount := (0.017 if running else 0.009) * blend_bob
	var offset := Vector3(sin(movement_phase)*amount,cos(2.*movement_phase)*amount*0.6,0)
	offset += Vector3(-yaw_sway.x,yaw_sway.y,0.)*0.45
	offset += Vector3(0.145,-0.047,-0.143) if current == "rock" else Vector3(0.012,-0.006,-0.082)
	if current=="food":
		offset+=Vector3(.035,.104,-.05)
	if is_hitting:
		var align := smoothstep(0.,0.14,clock) * (1.0 - smoothstep(0.58,0.89,clock))
		if motion in ["strike", "pullout", "attack_2_strike"]:
			align = 1.0 - smoothstep(0.0,0.46,clock)
		offset.x *= 1.0-align*0.9
	if current=="ak":bones.get_node("Stock").visible=aim_amount<.77
	if aim_amount>0.:
		var align:Vector3={"ak":Vector3(-.1165,.0638,-.10),"m92":Vector3(-.1072,.0495,-.135),"launcher":Vector3(-.062,.081,-.21)}.get(current,offset)
		offset=offset.lerp(align,aim_amount)
		amount*=1.-aim_amount
	var sprinting:=running and not aiming and motion=="idle" and not is_hitting
	sprint_mix=lerpf(sprint_mix,blend_bob if sprinting else 0.,1.-exp(-dt*13.))
	var swing:=sin(movement_phase)
	var rise:=cos(movement_phase*2.)
	var long_gun:=current in ["ak","launcher"]
	offset+=Vector3(-.034+swing*.047,-.067+rise*.023,.034+swing*.036)*sprint_mix
	position = (offset+extra)*0.36
	rotation.x=(-.13+rise*.057)*sprint_mix
	rotation.y=((.32 if long_gun else .19)+swing*.091)*sprint_mix
	rotation.z=-swing*amount*1.2+(.17-swing*.13)*sprint_mix
	scale = Vector3.ONE*0.36
