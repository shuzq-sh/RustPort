extends CharacterBody3D
const Arms = preload("res://scripts/hands.gd")
const TALL := 1.80
const LOW := 1.14
const STEP := .35
# BasePlayer.GetSpeed and PlayerWalkMovement.HandleRunning, supplied 210 assemblies.
const SPEED := 2.8
const RUN := 5.5
const DUCK_SPEED := 1.7
const GRAVITY := 19.64
const IMPULSE := 6.46
const RADIUS := .33
var camera := Camera3D.new()
var capsule := CapsuleShape3D.new()
var shell := CollisionShape3D.new()
var arms := Arms.new()
var field
var underground:=false
var yaw := 0.0
var pitch := -.145
var crouch := false
var feet_lift := 0.
var eye := 1.61
var running := false
var sprint_lock := 0.
var equipment
var floating := false
var high_water := false
var jumped := false
var last_floor := false
var jump_buffer := 0.
var ground_memory := 0.
var takeoff := Vector2.ZERO
var step_blend := .0
var view_kick := 0.
var distance_moved := .0
var stride := .0
var gaits:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://content/feet603a.json"))
var last_turn := Vector2.ZERO
# Physics runs at 60 Hz, the screen does not. The view is blended between the last two ticks.
var tick_offset := Vector3.ZERO
var view_height := 1.61
var last_view_height := 1.61
var move_amount := 0.
var _standing := CapsuleShape3D.new()
var _clock := 0.
signal sound(event: String)
signal safe_return

func setup(island):
	field=island
	collision_layer=4
	collision_mask=3
	wall_min_slide_angle=0.
	floor_max_angle=deg_to_rad(48.)
	floor_constant_speed=true
	floor_stop_on_slope=true
	floor_snap_length=.32
	safe_margin=.003
	_standing.radius=RADIUS-.007
	_standing.height=TALL-.012
	capsule.radius=RADIUS
	capsule.height=TALL
	shell.shape=capsule
	shell.position.y=TALL*.5
	add_child(shell)
	camera.fov=68.
	camera.near=.012
	camera.far=765.
	camera.position.y=eye
	camera.current=true
	add_child(camera)
	camera.add_child(arms)

func spawn(p: Vector3, angle: float, tilt: float):
	position=p
	velocity=Vector3.ZERO
	yaw=angle
	pitch=tilt
	feet_lift=0.
	crouch=false
	capsule.height=TALL
	shell.position.y=TALL*.5
	eye=1.61
	ground_memory=0
	takeoff=Vector2.ZERO
	jump_buffer=0
	jumped=false
	last_floor=false
	sprint_lock=0.
	step_blend=0.
	stride=0.
	distance_moved=0.
	view_kick=0.
	last_turn=Vector2.ZERO
	tick_offset=Vector3.ZERO
	view_height=eye
	last_view_height=eye
	move_amount=0.
	rotation.y=yaw
	camera.position=Vector3(0,eye,0)
	camera.rotation=Vector3(pitch,0,0)

func turn(delta: Vector2):
	yaw=wrapf(yaw-delta.x,-PI,PI)
	pitch=clampf(pitch-delta.y,-1.45,1.45)
	last_turn+=delta
	rotation.y=yaw
	camera.rotation.x=pitch

func can_stand() -> bool:
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=_standing
	query.transform=Transform3D(Basis.IDENTITY,global_position+Vector3.UP*(TALL*.5+.01))
	query.collision_mask=collision_mask
	query.exclude=[get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query,1).is_empty()

func _posture(want: bool, air: bool):
	if want==crouch:
		return
	if not want and not can_stand():
		return
	crouch=want
	capsule.height=LOW if crouch else TALL
	var lift := .33 if air and want and jumped else 0.
	if lift>0:
		position.y+=lift
		feet_lift=lift
	elif not want and feet_lift>0 and air:
		if not test_move(global_transform,Vector3.DOWN*feet_lift):
			position.y-=feet_lift
		feet_lift=0.
	shell.position.y=capsule.height*.5

func _step_over(forward: Vector3) -> bool:
	if forward.length_squared()<.000001:
		return false
	var wall:=KinematicCollision3D.new()
	if not test_move(global_transform,forward,wall,.002):
		return false
	if wall.get_normal().y>.51:
		return false
	var height:=STEP+.008
	var lift:=Vector3.UP*height
	if test_move(global_transform,lift):
		return false
	var raised:=global_transform.translated(lift)
	var ahead:=forward.normalized()*maxf(.19,forward.length())
	if test_move(raised,ahead):
		return false
	var down:=KinematicCollision3D.new()
	if not test_move(raised.translated(ahead),-lift-Vector3.UP*.015,down,.001):
		return false
	if down.get_normal().y<cos(floor_max_angle):
		return false
	var ledge:=height+down.get_travel().y
	if ledge<.018 or ledge>STEP+.003:
		return false
	position.y+=ledge+.003
	step_blend=clampf(step_blend-ledge,-.4,.0)
	return true

func tick(dt: float, stick: Vector2, sprint: bool, duck: bool, leap: bool):
	var tick_start:=position
	var grounded:=is_on_floor() and velocity.y<=0.
	var water:=-100. if underground else float(field.sample(position.x,position.z,true))
	floating=water>position.y+1.14
	high_water=water>position.y+.39
	if leap:
		jump_buffer=.12
	else:
		jump_buffer=maxf(0.,jump_buffer-dt)
	if grounded:
		ground_memory=.071
		feet_lift=0
		jumped=false
	else:
		ground_memory=maxf(0.,ground_memory-dt)
	_posture(duck and not floating,not grounded)
	sprint_lock=maxf(0.,sprint_lock-dt)
	running=sprint and sprint_lock<=0. and stick.y<-.48 and absf(stick.x)<-stick.y*.94 and not crouch and not floating
	var input:=stick.limit_length()
	var slope:=clampf(get_floor_angle()/floor_max_angle,0.,1.) if grounded else 0.
	var speed:=DUCK_SPEED if crouch else lerpf(SPEED,RUN,lerpf(1.,.6,slope)) if running else SPEED
	if high_water:
		speed*=.67
	if equipment:
		speed*=maxf(0.,1.-equipment.movement_penalty+(equipment.swim_bonus if floating else 0.))
	var dir:=transform.basis*Vector3(input.x,0,input.y)
	var target:=Vector2(dir.x,dir.z)*speed
	var horizontal:=Vector2(velocity.x,velocity.z)
	if floating:
		horizontal=horizontal.move_toward(target,11.*dt)
		velocity.y=clampf((water-1.27-position.y)*4.,-2.5,2.4)
		if leap:
			velocity.y=3.2
		takeoff=horizontal
	elif grounded:
		horizontal=horizontal.move_toward(target,dt*(31. if input.length_squared()>.01 else 34.))
		takeoff=horizontal
		velocity.y=-.06
		_step_over(Vector3(horizontal.x,0,horizontal.y)*dt)
	else:
		# Air steering preserves the take-off speed and cannot accelerate a stationary jump.
		var cap:=takeoff.length()
		if cap>.08 and horizontal.length()>.05 and target.length()>.01:
			var desired:=(horizontal+target.normalized()*minf(cap*.48,1.56)*dt).normalized()
			if absf(desired.angle_to(takeoff))<.235:
				horizontal=desired*minf(cap,horizontal.length())
		velocity.y-=dt*GRAVITY
	if ground_memory>0 and jump_buffer>0 and not floating:
		velocity.y=IMPULSE
		jumped=true
		ground_memory=0.
		jump_buffer=0.
		takeoff=horizontal
		sound.emit("jump")
	velocity.x=horizontal.x
	velocity.z=horizontal.y
	var before:=position
	var incoming_y:=velocity.y
	move_and_slide()
	if absf(position.x)>935 or absf(position.z)>935:
		position.x=clampf(position.x,-935.,935.)
		position.z=clampf(position.z,-935.,935.)
	if position.y < -55.:
		safe_return.emit()
	var moved:=Vector2(position.x-before.x,position.z-before.z).length()
	distance_moved+=moved
	if is_on_floor():
		var gait:Dictionary=gaits.duck if crouch else gaits.run if running else gaits.walk
		var cycle:float=gait.duration*(DUCK_SPEED if crouch else RUN if running else SPEED)
		var previous:=stride
		stride=fmod(stride+moved/cycle,1.)
		if moved>.0001 and moved<.8 and not floating:
			for mark in gait.markers:
				var at:float=mark[0]/gait.duration
				if (previous<at and at<=stride) or (stride<previous and (at>previous or at<=stride)):
					sound.emit("step")
		arms.movement_phase=stride*TAU
		if not last_floor and incoming_y < -3.15:
			sprint_lock=.2
			sound.emit("land")
			view_kick=minf(.037,-incoming_y*.003)
	last_floor=is_on_floor()
	var amount:=clampf(moved/maxf(dt,.001)/SPEED,0.,1.)
	if not is_on_floor():
		amount=0.
	eye=lerpf(eye,(.98 if crouch else 1.61),1.-exp(-dt*12.5))
	step_blend=lerpf(step_blend,0.,1.-exp(-dt*12.))
	last_view_height=view_height
	view_height=eye+step_blend+cos(stride*TAU*2.)*.008*amount
	move_amount=amount
	tick_offset=tick_start-position
	if tick_offset.length_squared()>1.:
		tick_offset=Vector3.ZERO
		last_view_height=view_height

# Once per drawn frame: camera, view model and the sounds tied to its clips.
func present(dt: float):
	_clock+=dt
	var back:=1.-clampf(Engine.get_physics_interpolation_fraction(),0.,1.)
	camera.position=basis.inverse()*(tick_offset*back)+Vector3.UP*lerpf(view_height,last_view_height,back)
	camera.rotation.x=pitch+sin(_clock*68.)*view_kick
	camera.rotation.z=sin(_clock*47.)*view_kick*.51
	view_kick=move_toward(view_kick,0.,dt*.185)
	# Sway was tuned for the turn accumulated over one 60 Hz tick.
	arms.animate(dt,move_amount,running,last_turn/maxf(dt*60.,.001))
	last_turn=Vector2.ZERO

func aim(length_m: float, gather_only := false, offset := Vector2.ZERO) -> Dictionary:
	var basis_view := camera.global_basis
	var start := camera.global_position+basis_view.x*offset.x+basis_view.y*offset.y
	var query := PhysicsRayQueryParameters3D.create(start,start-basis_view.z*length_m,2 if gather_only else 3,[get_rid()])
	query.hit_back_faces=true
	return get_world_3d().direct_space_state.intersect_ray(query)
