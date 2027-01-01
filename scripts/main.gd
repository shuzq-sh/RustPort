extends Node3D
const HUD = preload("res://scripts/survival_ui.gd")
const TOOLS := ["rock","stonehatchet","stonepickaxe"]
const IDS := ["rock","stonehatchet","stone.pickaxe"]
var hud := HUD.new()
var harvest=preload("res://scripts/harvest.gd").new()
const Pack = preload("res://scripts/pack.gd")
const Stats = preload("res://scripts/vitals.gd")
var pack:=Pack.new(true)
var life:=Stats.new()
var camp
var autosave:=0.
var dead:=false
var blocked:=false
var save_name:="user://island-984379-v1.json"
var hit_timer:=0.
var save_enabled:=true
var renew:={}
var renew_counter:=0.
var terrain
var town
var forest
var player
var live := false
var quality := 0
var display=preload("res://scripts/display.gd").new()
var selected := 0
var swing := false
var jump := false
var duck := false
var touches := {}
var stick := Vector2.ZERO
var center := Vector2.ZERO
var action_audio
var sounds := {}
var bus := []
var voice := 0
var last_fps := 0
var timer := 0.
var hud_timer:=0.
var hud_dirty:=true
var hud_yaw:=0.
var notice := ""
var display_time := 0.
var probe=preload("res://scripts/probe.gd").new()
var travel := -1

var gate:=preload("res://scripts/gateway.gd").new()
var current_server:=""
var lobby:=true
var online:=not OS.get_cmdline_user_args().has("temp") or OS.get_cmdline_user_args().has("online")
var arena

var loading:=false
var has_focus:=true
func _ready():
	var layer := CanvasLayer.new()
	add_child(layer)
	hud.game=self
	layer.add_child(hud)
	hud.load_layout()
	get_tree().quit_on_go_back=false
	probe.restore_runs()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	display.load_options()
	save_enabled=not OS.get_cmdline_user_args().has("temp")
	add_child(gate)
	hud.setup_key()
	hud.open_page("launcher")
	Engine.max_fps=30
	gate.setup(self)
	print("PORT210 MENU")

func start_world():
	if loading or not lobby:return
	hud.dismiss()
	gate.enter(hud.access_box.text)

func _admitted(sid:String):
	if loading or not gate.valid() or not lobby:return
	if live and (current_server!=sid or online or arena!=null):
		if arena!=null:
			arena.queue_free()
			arena=null
		stop_audio()
		for node in [player,forest,town,camp,terrain,action_audio]+bus:
			node.queue_free()
		bus.clear()
		voice=0
		player=null
		forest=null
		town=null
		terrain=null
		camp=null
		harvest=preload("res://scripts/harvest.gd").new()
		pack=Pack.new(true)
		life=Stats.new()
		renew.clear()
		hud.map_target=false
		selected=0
		dead=false
		live=false
		probe.spot=0
		save_name="user://island-984379-v1.json"
	current_server=sid
	save_name="user://island-984379-v1.json" if sid=="island" else "user://world-"+sid+"-v1.json"
	hud.access_box.release_focus()
	hud.access_box.hide()
	lobby=false
	probe.clear()
	hud.page=""
	hud.buttons.clear()
	reset_input()
	if live:
		get_viewport().disable_3d=false
		Engine.max_fps=display.value(6)
		if dead:hud.open_page("dead")
		update_mouse()
		return
	loading=true
	_boot.call_deferred()

func to_menu():
	waiting_for_world=false
	get_viewport().disable_3d=true
	if arena:arena.stop()
	if probe.active:probe.restore(self)
	save_game()
	reset_input()
	lobby=true
	gate.leave()
	Engine.max_fps=30
	hud.open_page("launcher")

func update_mouse():
	var capture:=live and has_focus and not blocked and not lobby and hud.desktop and hud.page==""
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE


func stage(label: String):
	hud.status=label
	hud.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame

var waiting_for_world:=false
func _boot():
	# Avoid compiling and drawing distant geometry before the server sends
	# the actual spawn. Keep the 2D loading screen and networking responsive.
	waiting_for_world=online
	get_viewport().disable_3d=waiting_for_world
	await stage("Загрузка инвентаря")
	pack.load_icons()
	await stage("Загрузка острова")
	terrain=load("res://scripts/island.gd").new()
	if online:terrain.region="res://world7/"
	add_child(terrain)
	display.apply(self)
	await stage("Постройки и дороги")
	town=load("res://scripts/districts.gd").new()
	add_child(town)
	town.setup(terrain)
	await stage("Растительность и скалы")
	forest=load("res://scripts/nature.gd").new()
	add_child(forest)
	forest.setup(terrain)
	display.apply(self)
	await stage("Подготовка управления")
	for i in 10:
		var p:=AudioStreamPlayer.new()
		add_child(p)
		bus.append(p)
	player=load("res://scripts/player.gd").new()
	add_child(player)
	player.setup(terrain)
	player.equipment=pack
	player.arms.detail(terrain.quality==2)
	player.safe_return.connect(func():travel=0)
	action_audio=load("res://scripts/action_audio.gd").new()
	add_child(action_audio)
	action_audio.setup(self)
	player.sound.connect(action_audio.self_step)
	player.arms.cue.connect(func(key):play_stream(action_audio.voice(key),-7.))
	player.arms.strike.connect(hit)
	camp=load("res://scripts/camp.gd").new()
	add_child(camp)
	camp.setup(self)
	save_enabled=not online and not OS.get_cmdline_user_args().has("temp")
	if online:
		go_home()
		arena=load("res://scripts/arena.gd").new()
		add_child(arena)
		arena.begin(self)
	else:
		if not resume_game():go_home()
		camp.refresh(true)
	choose(selected,true)
	if dead:hud.open_page("dead")
	live=true
	loading=false
	update_mouse()
	hud.status=""
	hud.queue_redraw()
	print("PORT210 READY ",player.position," quality ",quality)

func apply_quality():
	display.set_level(quality)
	display.apply(self)

func go_home():
	var p: Array=probe.MARKS[probe.spot]
	probe.clear()
	player.spawn(Vector3(p[1],terrain.sample(p[1],p[2])+.14,p[2]),p[3],p[4])
	reset_input()
	duck=false
	life.peakspeed=0.
	refresh(true)
	if not online:camp.refresh(true)

func refresh(force: bool):
	terrain.update_near(player.position,force)
	town.update_near(player.position,force)
	forest.update_near(player.position,force)

func play_fx(key: String):
	if not sounds.has(key):sounds[key]=load("res://fx/"+key+".wav")
	play_stream(sounds[key],-10.)
func play_stream(stream,level:float):
	if not stream or bus.is_empty():return
	# Take a silent player first. Cut the oldest sound only when all are busy.
	for i in bus.size():
		if not bus[(voice+i)%bus.size()].playing:
			voice=(voice+i)%bus.size()
			break
	var node:AudioStreamPlayer=bus[voice]
	voice=(voice+1)%bus.size()
	node.stream=stream
	node.volume_db=level
	node.pitch_scale=1.
	node.play()

func choose(i: int,initial:=false):
	if i<0 or i>=6:return
	selected=i
	select_current(initial)

func select_current(initial:=false):
	var idx:=IDS.find(pack.get_id(selected))
	var tag:String=TOOLS[idx] if idx>=0 else ""
	var key:=pack.get_id(selected)
	if arena and idx<0:tag=arena.rig(key)
	player.arms.set_prop(key)
	if player.arms.current==tag and not initial:return
	var deploy_time:=0.
	if arena:deploy_time=arena.equip(key,initial)
	player.arms.select(tag,initial,deploy_time)
	if player.arms.CUES.has(tag):action_audio.prime(player.arms.CUES[tag].values())
	if not initial and tag in ["ak","m92","hammer","launcher","c4"]:play_fx("equip_"+tag)
	if not initial and idx>=0:play_fx(["rock","axe","pick"][idx]+"_equip")

func use_slot(i:int):
	var k:=pack.get_id(i)
	if arena and (k in arena.KIT or k.begins_with("keycard_") or (k in pack.PLACED and hud.page!="")) and not k in IDS:
		if hud.page=="":
			arena.act()
		else:
			if i>5:pack.move(i,selected)
			else:selected=i
			select_current()
			hud.close()
		return
	if k=="":return
	var outcome:=""
	if pack.defs[k].has("portion"):
		if arena:
			if pack.count(k)>=int(pack.defs[k].portion):
				if hud.page!="":hud.close()
				arena.consume(k)
				return
			else:outcome="Недостаточно для порции"
		else:outcome=life.eat(pack,i)
	elif k in pack.PLACED:
		outcome=camp.place(i)
		if outcome.begins_with("Установлено") or outcome=="Установка…":hud.close()
	elif pack.CLOTHES.has(k):
		pack.wear(i)
	elif IDS.has(k):
		if i>5:
			var dest:=selected
			for idx in 6:
				if pack.get_id(idx)=="":
					dest=idx
					break
			pack.move(i,dest)
			i=dest
		selected=i
		hud.close()
	else:outcome="Материал для крафта"
	select_current()
	if outcome!="":flash(outcome)

func drop_slot(i:int):
	if i<0 or pack.get_id(i)=="":return
	var row:Array=pack.slots[i]
	if arena:
		arena.work(["drop",row[0],row[1]])
		return
	var p:Vector3=player.position-player.global_basis.z*1.25
	p.y=terrain.sample(p.x,p.z)
	camp.drop([row.duplicate()],p)
	pack.slots[i]=[]
	select_current()
	flash("Вещи оставлены на земле")

func flash(message: String):
	notice=message
	display_time=1.7

func hit():
	if arena:
		arena.melee()
		return
	if IDS.has(pack.get_id(selected)) and not dead:harvest.strike(self)

func _physics_process(dt: float):
	if not live:return
	if dead or blocked or lobby or not has_focus or not gate.valid():return
	if arena and not arena.connected():return
	camp.tick(dt)
	renew_counter+=dt
	if renew_counter>3.:
		renew_counter=0.
		for id in renew.keys():
			if camp.age>=renew[id] and player.position.distance_to(forest.transforms[id].origin)>42.:
				forest.gathered.erase(id)
				harvest.progress.erase(id)
				harvest.bonus_loss.erase(id)
				renew.erase(id)
				forest.last=Vector3(4000,0,0)
	if not arena:life.step(self,dt)
	if life.hp<=0.:
		die()
		return
	var result:=pack.tick(dt)
	if result!="":
		flash(result)
		select_current()
	autosave+=dt
	if autosave>=15.:
		save_game()
		autosave=0.
	if travel>=0:
		probe.spot=travel
		travel=-1
		go_home()
	if hud.page!="":
		player.tick(dt,Vector2.ZERO,false,duck,false)
		refresh(false)
		return
	var move:=stick+Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	hit_timer=maxf(0.,hit_timer-dt)
	var tool:=IDS.find(pack.get_id(selected))
	if tool>=0 and hit_timer<=0 and hud.page=="" and (swing or Input.is_physical_key_pressed(KEY_F)) and player.arms.attack():
		hit_timer=pack.defs[IDS[tool]].repeatDelay
		play_fx(["rock","axe","pick"][tool]+"_swing")
	if arena and (arena.ads or (swing and arena.active() in [0,7])):player.sprint_lock=.2
	player.tick(dt,move,stick.y<-.9 or Input.is_physical_key_pressed(KEY_SHIFT),duck or Input.is_physical_key_pressed(KEY_CTRL),jump)
	jump=false
	refresh(false)

func _process(dt: float):
	if lobby:
		hud.queue_redraw()
		return
	if not live:return
	if arena:
		arena.step(dt)
		if lobby:return
		if waiting_for_world:
			if not arena.connected():
				hud.queue_redraw()
				return
			waiting_for_world=false
			get_viewport().disable_3d=false
			print("PORT210 WORLD ONLINE ",Time.get_ticks_msec())
	town.fill()
	forest.fill()
	probe.tick(self)
	if not (dead or blocked or not has_focus) and gate.valid() and (not arena or arena.connected()):player.present(dt)
	timer+=dt
	hud.reward_time=maxf(0.,hud.reward_time-dt)
	display_time=maxf(0.,display_time-dt)
	if timer>.25:
		timer=0.
		last_fps=Engine.get_frames_per_second()
	# Redraw at once after input or a turn, otherwise 20 times a second.
	hud_timer+=dt
	if hud_dirty or hud_timer>=.05 or hud_yaw!=player.yaw or player.arms.motion in ["reload","deploy"]:
		hud_dirty=false
		hud_timer=0.
		hud_yaw=player.yaw
		hud.queue_redraw()

func reset_input():
	if arena:arena.ads=false
	touches.clear()
	swing=false
	jump=false
	stick=Vector2.ZERO

func _notification(what: int):
	if what==NOTIFICATION_WM_GO_BACK_REQUEST and not loading:
		back()
		return
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		has_focus=false
		reset_input()
		update_mouse()
	if what==NOTIFICATION_APPLICATION_FOCUS_IN:
		has_focus=true
		update_mouse()
	if what==NOTIFICATION_APPLICATION_RESUMED:
		blocked=false
		if lobby:has_focus=true
		update_mouse()
	if what==NOTIFICATION_APPLICATION_PAUSED:
		blocked=true
		reset_input()
		update_mouse()
		stop_audio()
		if live:save_game()
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
		reset_input()
		if live:
			if probe.active:probe.restore(self)
			probe.clear()

func press(id: int,p: Vector2):
	if hud.page!="":
		hud.down(id,p)
		return
	var action: String=hud.which(p)
	if probe.active and action!="test":return
	if arena and action in ["probe","change","test","pixels","shadows","grass","history"]:return
	if not arena and probe.action(action,self):return
	if action=="" and hud.desktop:return
	if action=="":
		if p.x<hud.size.x*.5 and not touches.values().has("move"):
			action="move"
			center=p
		else:action="look"
	touches[id]=action
	match action:
		"attack":
			if arena and arena.active() in [0,7]:
				swing=true
				arena.act()
			elif pack.get_id(selected) in IDS:swing=true
			elif pack.get_id(selected)=="":return
			else:use_slot(selected)
		"context":
			camp.use()
			if hud.page=="build":hud.wheel.begin(id,p,true)
		"aim":arena.ads=not arena.ads and arena.can_aim()
		"extra":
			arena.extra()
			if hud.page=="build":hud.wheel.begin(id,p,true)
		"map":hud.open_page("map")
		"jump":jump=true
		"duck":duck=not duck
		"home":hud.open_page("settings")
		"loot":hud.open_page("bag")
		_:
			if action.begins_with("slot"):choose(int(action.right(1)))

func drag(id: int,p: Vector2,d: Vector2):
	if hud.page!="":
		hud.motion(id,p)
		return
	match touches.get(id,""):
		"move":stick=((p-center)/78.).limit_length()
		"look","attack":player.turn(d*.00365*hud.sensitivity)

func release(id: int):
	if hud.page!="":hud.up(id)
	var action: String=touches.get(id,"")
	touches.erase(id)
	if action=="move":stick=Vector2.ZERO
	if action=="attack":swing=touches.values().has("attack")

func back():
	if gate.busy=="enter":return
	if hud.page=="launcher" and hud.dismiss():
		return
	if probe.active:
		probe.restore(self)
		return
	match hud.page:
		"launcher":hud.launcher_back()
		"quit":hud.open_page("launcher")
		"dead":to_menu()
		"":hud.open_page("settings")
		_:hud.close()

func _input(event: InputEvent):
	hud_dirty=true
	if loading or blocked or (not lobby and not gate.valid()):return
	# A real tap can arrive before Android restores window focus after switching apps.
	if lobby and event is InputEventScreenTouch and event.pressed and not event.canceled:
		has_focus=true
	if not has_focus or gate.busy=="enter":return
	if hud.page=="launcher":
		for f in hud.fields():
			if not f.visible:continue
			if event is InputEventKey and f.has_focus():
				if event.pressed and event.keycode==KEY_ESCAPE:f.release_focus()
				return
			if (event is InputEventScreenTouch or event is InputEventMouseButton) and event.pressed:
				if f.get_rect().has_point(event.position):
					if event is InputEventScreenTouch:
						hud.open_field(f)
						get_viewport().set_input_as_handled()
					return
				elif f.has_focus():f.release_focus()
	if event is InputEventScreenTouch:
		if event.pressed:press(event.index,event.position)
		else:release(event.index)
	elif event is InputEventScreenDrag:drag(event.index,event.position,event.relative)
	elif event is InputEventMouseButton:
		var b:int=event.button_index
		if b in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			var dir:=1 if b==MOUSE_BUTTON_WHEEL_UP else -1
			if hud.page=="map":hud.zoom_by(pow(1.25,dir),event.position)
			elif hud.page=="" and not probe.active:choose(posmod(selected-dir,6))
		elif b==MOUSE_BUTTON_LEFT:
			if not event.pressed:release(-1)
			elif hud.page=="" and hud.desktop:
				if not probe.active:
					touches[-1]="attack"
					if arena and arena.active() in [0,7]:
						swing=true
						arena.act()
					elif pack.get_id(selected) in IDS:swing=true
					else:use_slot(selected)
			else:press(-1,event.position)
		elif b==MOUSE_BUTTON_RIGHT and hud.page=="build":
			if event.pressed:hud.close()
			else:hud.up(-1)
		elif b==MOUSE_BUTTON_RIGHT and hud.page=="" and arena and arena.active() in [2,3] and event.pressed:
			arena.extra()
			hud.wheel.begin(-1,hud.size*.5,true)
		elif b==MOUSE_BUTTON_RIGHT and arena and hud.page=="" and arena.active() in [0,6,7]:
			arena.ads=event.pressed and arena.can_aim()
		elif b==MOUSE_BUTTON_RIGHT and event.pressed:
			if hud.page=="map":hud.map_target=false
			elif hud.page in ["bag","storage"]:
				var key:String=hud.at(event.position)
				if key.begins_with("slot"):
					if hud.page=="storage":camp.deposit(hud.box_id,key.to_int())
					else:use_slot(key.to_int())
				if key.begins_with("take"):camp.withdraw(hud.box_id,key.to_int())
				select_current()
			elif hud.page=="" and not probe.active:
				if arena:arena.extra()
				else:camp.use()
	elif event is InputEventMouseMotion:
		hud.hover=event.position
		if hud.page=="" and hud.desktop and not probe.active:
			player.turn(event.relative*.0024*hud.sensitivity)
		elif touches.has(-1) or hud.page!="":drag(-1,event.position,event.relative)
	elif event is InputEventKey and event.pressed and not event.echo:
		var key:int=event.physical_keycode if event.physical_keycode else event.keycode
		if key==KEY_ESCAPE:
			back()
			return
		if hud.page=="launcher" and key in [KEY_ENTER,KEY_KP_ENTER]:hud.confirm_menu()
		if lobby or dead or loading or probe.active:return
		if key==KEY_F1 and hud.page!="layout":
			hud.set_desktop(not hud.desktop)
			return
		if arena and key in [KEY_R,KEY_E]:
			if hud.page=="":
				if key==KEY_E and camp.prompt!="":camp.use()
				else:arena.extra()
			return
		if key in [KEY_TAB,KEY_I,KEY_M,KEY_G,KEY_Q]:
			var target:="map" if key in [KEY_M,KEY_G] else "craft" if key==KEY_Q else "bag"
			if hud.page==target or (key==KEY_TAB and hud.page in ["craft","storage"]):hud.close()
			elif hud.page in ["","bag","craft","storage","map"]:hud.open_page(target)
			return
		if hud.page!="":return
		match key:
			KEY_E:camp.use()
			KEY_SPACE:jump=true
			KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6:choose(key-KEY_1)

func stop_audio():
	if is_instance_valid(action_audio):
		for speaker in action_audio.channels:speaker.stop()
	for speaker in bus:
		if is_instance_valid(speaker):
			speaker.stop()
			speaker.stream=null
	sounds.clear()

func die():
	dead=true
	if probe.active:probe.restore(self)
	reset_input()
	player.arms.select("")
	camp.drop(pack.drain(),player.position)
	hud.open_page("dead")
	save_game()

func rebirth(bed:bool):
	if arena:
		arena.transmit("respawn")
		return
	var clock:float=life.elapsed
	var days:int=life.days
	life=Stats.new()
	life.elapsed=clock
	life.days=days
	life.light=-1.
	pack.give("rock",1)
	dead=false
	selected=0
	hud.close()
	if bed and camp.structures.has(camp.bed):
		var s:Dictionary=camp.structures[camp.bed]
		player.spawn(Vector3(s.x,s.y+.15,s.z),s.yaw,0.)
		refresh(true)
		camp.refresh(true)
	else:
		probe.spot=0
		go_home()
	choose(0,true)
	save_game()

func save_game():
	if not live or not save_enabled:return
	var p:Vector3=player.position
	var state:={"seed":984379,"pin":[hud.map_cursor.x,hud.map_cursor.y] if hud.map_target else [],"location":[p.x,p.y,p.z,player.yaw,player.pitch],"spot":probe.spot,"dead":dead,"slot":selected,"body":life.save(),"bag":pack.save(),"scene":camp.state(),"resources":forest.gathered.keys(),"renew":renew,"progress":harvest.progress,"loss":harvest.bonus_loss}
	var f:=FileAccess.open(save_name+".tmp",FileAccess.WRITE)
	if not f:
		flash("Не удалось открыть сохранение")
		return
	f.store_string(JSON.stringify(state))
	f.flush()
	var ok:=f.get_error()==OK
	f.close()
	if ok:
		if FileAccess.file_exists(save_name):
			if DirAccess.rename_absolute(save_name,save_name+".bak")!=OK:
				flash("Ошибка резервной копии")
				return
		ok=DirAccess.rename_absolute(save_name+".tmp",save_name)==OK
	if not ok:flash("Ошибка записи сохранения")

func resume_game()->bool:
	if not save_enabled:return false
	for path in [save_name,save_name+".bak"]:
		if not FileAccess.file_exists(path):continue
		var doc:=JSON.new()
		if doc.parse(FileAccess.get_file_as_string(path))!=OK or not doc.data is Dictionary:continue
		var d:Dictionary=doc.data
		if d.get("seed",0)!=984379 or d.get("location",[]).size()!=5 or not d.has("bag"):continue
		var p:Array=d.location
		hud.map_target=d.get("pin",[]).size()==2
		if hud.map_target:hud.map_cursor=Vector2(d.pin[0],d.pin[1])
		pack.restore(d.bag)
		life.restore(d.body)
		life.light=-1.
		camp.restore(d.scene)
		dead=d.dead
		selected=clampi(int(d.slot),0,5)
		probe.spot=clampi(int(d.spot),0,5)
		for key in d.resources:forest.gathered[int(key)]=true
		for key in d.get("renew",{}):renew[int(key)]=d.renew[key]
		for key in d.progress:harvest.progress[int(key)]=d.progress[key]
		for key in d.loss:harvest.bonus_loss[int(key)]=d.loss[key]
		player.spawn(Vector3(p[0],p[1]+.025,p[2]),p[3],p[4])
		refresh(true)
		return true
	return false
