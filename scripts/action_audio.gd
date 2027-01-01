extends Node3D
const Data=preload("res://scripts/data.gd")
var bank=Data.new("movement603a")
var loops:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://content/feet603a.json"))
var cache:={}
var previous:={}
var files:={}
var channels:=[]
var cursor:=0
var game
var layers:Image
func setup(app):
	game=app
	layers=load("res://island/layers.png").get_image()
	if layers.is_compressed():layers.decompress()
	for i in 12:
		var speaker:=AudioStreamPlayer3D.new()
		speaker.max_distance=90
		speaker.unit_size=6
		speaker.max_db=0
		add_child(speaker)
		channels.append(speaker)
func voice(key:String):
	if not bank.meta.has(key):return null
	var options:Array=bank.meta[key]
	var i:=randi_range(0,options.size()-1)
	if i==previous.get(key,-1):i=(i+1)%options.size()
	previous[key]=i
	var id:=key+str(i)
	if cache.has(id):
		var ready=cache[id]
		cache.erase(id)
		cache[id]=ready
		return ready
	return _load(key,i)
func _load(key:String,i:int):
	var clip:=AudioStreamWAV.new()
	clip.format=AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate=24000
	clip.data=bank.bytes(bank.meta[key][i])
	if cache.size()>=56:cache.erase(cache.keys()[0])
	cache[key+str(i)]=clip
	return clip
# Reading and unpacking a sound in the middle of a clip delays it. Load weapon cues on equip.
func prime(keys:Array):
	for key in keys:
		if not bank.meta.has(key):continue
		for i in bank.meta[key].size():
			if not cache.has(key+str(i)):_load(key,i)
func play_at(key:String,pos:Vector3,level:float,reach:float):
	if pos.distance_squared_to(game.player.position)>reach*reach:return
	for i in channels.size():
		if not channels[(cursor+i)%channels.size()].playing:
			cursor=(cursor+i)%channels.size()
			break
	var s:AudioStreamPlayer3D=channels[cursor]
	cursor=(cursor+1)%channels.size()
	if not bank.meta.has(key) and not files.has(key):files[key]=load("res://fx/"+key+".wav")
	s.stream=voice(key) if bank.meta.has(key) else files[key]
	s.global_position=pos
	s.max_distance=reach
	s.volume_db=level
	s.play()
func ground_at(p:Vector3,body=null)->String:
	if game.player.underground:return "concrete"
	if is_instance_valid(body) and body.has_meta("kind"):
		return "stones" if body.get_meta("kind")=="strong" else "wood"
	if game.terrain.sample(p.x,p.z,true)>p.y+.045:return "water"
	if absf(game.terrain.sample(p.x,p.z)-p.y)>.42:return "metal" if p.y<3. and absf(p.x)>740 else "concrete"
	var uv:=Vector2(p.x,p.z)/2000.+Vector2(.5,.5)
	uv=uv.clamp(Vector2.ZERO,Vector2(.99999,.99999))
	var mask:Image=game.terrain.mask
	if not mask.is_compressed() and mask.get_pixelv(Vector2i(uv*Vector2(mask.get_size()))).b>.46:return "concrete"
	var a:=layers.get_pixelv(Vector2i(uv*Vector2(layers.get_size())))
	if a.a>.55:return "snow"
	if a.b>.45:return "stones"
	if a.r>.45:return "sand"
	if a.g>.3:return "grass"
	return "dirt"
func footwear(items:Array)->String:
	for k in items:
		if k=="burlap.shoes":return "burlap"
		if k=="attire.hide.boots":return "hide"
		if k in ["hazmatsuit","diving.fins"]:return "rubber-boots"
		if k in ["shoes.boots","boots.frog"]:return "boots"
	return "barefoot"
func step_key(at:Vector3,gear:Array,event:String,body=null)->String:
	var surface:=ground_at(at,body)
	if surface=="water":return "water-"+("light" if event=="walk" else "med" if event=="run" else "hard")
	return footwear(gear)+"-"+surface+"-"+event
func self_step(event:String):
	var p=game.player
	var gear:=[]
	for row in game.pack.gear:
		if row.size():gear.append(row[0])
	var body=null
	for i in p.get_slide_collision_count():
		var col:KinematicCollision3D=p.get_slide_collision(i)
		if col.get_normal().y>.55:
			body=col.get_collider()
			break
	var action:String={"jump":"jump-start","land":"jump-land","step":"run" if p.running else "walk"}[event]
	game.play_stream(voice(step_key(p.position,gear,action,body)),-20. if p.crouch else -8.)
func gun_at(where:Vector3,gun:String):
	var d:=where.distance_to(game.player.position)
	if gun=="pistol.m92":play_at("m92",where,-6.,84.)
	elif gun=="rifle.ak":
		play_at("shot" if d<20. else "ak74u-attack-distant" if d<52. else "ak74u-attack-far-distant",where,-5.,94.)
func flyby(origin:Vector3,end:Vector3,pistol:bool):
	var ear:Vector3=game.player.camera.global_position
	var near:=Geometry3D.get_closest_point_to_segment(ear,origin,end)
	var d:=near.distance_to(ear)
	if d<3.5 and near.distance_to(origin)>1. and near.distance_to(end)>.1:
		play_at("bullet-flyby-"+("pistol" if pistol else "rifle")+("-close" if d<1.2 else ""),near,-7.,6.)
func animal_contact(species:String,pos:Vector3):
	if pos.distance_squared_to(game.player.position)>26.*26.:return
	var key:=species+"-"+ground_at(pos)
	if not bank.meta.has(key):key=species+"-dirt"
	if bank.meta.has(key):play_at(key,pos,-9.,26.)
