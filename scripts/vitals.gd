extends RefCounted
const FIELDS:=["hp","kcal","water","wet","temp","bleeding","toxin","regen","air","elapsed","cause","days"]
var hp:=100.
var kcal:=285.
var water:=175.
var wet:=0.
var temp:=21.
var bleeding:=0.
var toxin:=0.
var regen:=0.
var air:=12.
var elapsed:=0.
var days:=0
var cause:=""
var effect:=""
var warm:=false
var redness:=0.
var danger:=false
var peakspeed:=0.
var tick_time:=0.
var climate:Image
var light:=1.
var water_source:=false
var burns:=false
func _init():
	climate=load("res://island/biome.png").get_image()
func save()->Dictionary:
	var obj:={}
	for key in FIELDS:obj[key]=get(key)
	return obj
func restore(data:Dictionary):
	for key in FIELDS:
		if data.has(key):set(key,data[key])
func hurt(amount:float,why:String):
	if hp<=0 or amount<=0:return
	hp=maxf(0.,hp-amount)
	redness=.34
	if hp<=0:cause=why
func eat(pack,index:int)->String:
	var key:String=pack.get_id(index)
	if not pack.defs.has(key):return ""
	var def:Dictionary=pack.defs[key]
	if not def.has("effects"):return "Нельзя использовать"
	if hp>=99.99 and bleeding<=0 and toxin<=0 and key in ["bandage","largemedkit","syringe.medical"]:return "Лечение не требуется"
	if not pack.take_at(index,int(def.portion)):return "Недостаточно для порции"
	var e:Dictionary=def.effects
	kcal=minf(500.,kcal+float(e.get("0",0)))
	water=minf(250.,water+float(e.get("1",0)))
	bleeding=maxf(0.,bleeding+float(e.get("5",0)))
	toxin=maxf(0.,toxin+float(e.get("3",0)))
	hp=minf(100.,hp+float(e.get("6",0)))
	regen=minf(100.-hp,regen+float(e.get("7",0)))
	return def.title
func step(game,dt:float):
	var pc=game.player
	var pos:Vector3=pc.position
	redness=maxf(0.,redness-dt)
	if not pc.is_on_floor() and not pc.floating:peakspeed=maxf(peakspeed,-pc.velocity.y)
	else:
		if peakspeed>12.6 and not pc.high_water:
			var fall:float=pow(peakspeed-11.5,1.55)*1.66
			hurt(fall,"Падение")
			if fall>12:bleeding+=fall*.12
		peakspeed=0.
	elapsed+=dt
	if elapsed>=1440.:
		days+=1
		elapsed-=1440.
	tick_time+=dt
	if tick_time<.2:return
	dt=tick_time
	tick_time=0.
	var hour:=fmod(10.+elapsed/60.,24.)
	var daylight:=smoothstep(-.12,.45,sin((hour-6.)*PI/12.))
	if absf(daylight-light)>.005:
		light=daylight
		game.terrain.sunlight.light_energy=lerpf(.06,1.23,light)
		game.terrain.world_env.ambient_light_energy=lerpf(.125,.61,light)
		game.terrain.world_env.background_energy_multiplier=lerpf(.045,1.,light)
		game.terrain.world_env.fog_light_energy=lerpf(.07,.84,light)
	var level:float=game.terrain.sample(pos.x,pos.z,true)
	var submerged:bool=level>pc.camera.global_position.y
	var bi:=climate.get_pixel(clampi(int(512.+pos.x*.512),0,1023),clampi(int(512.+pos.z*.512),0,1023))
	var snow:=bi.a
	water_source=pc.high_water and level>.12
	wet=clampf(wet+dt*(17. if pc.high_water else -6. if warm else -.75),0.,100.)
	var target:float=21.+bi.r*15.-bi.b*9.-snow*34.-wet*.155+game.pack.heat+(24. if warm else 0.)-10.*(1.-light)
	temp=lerpf(temp,target,1.-exp(-dt*.14))
	var motion:=minf(1.,Vector2(pc.velocity.x,pc.velocity.z).length()*.18)
	kcal=maxf(0.,kcal-dt*(.13+.17*motion+(.2 if pc.running else 0.)+(.31 if temp<5. else 0.)))
	water=maxf(0.,water-dt*(.073+.121*motion+(.15 if pc.running else 0.)+(.26 if temp>35. else 0.)))
	air=clampf(air+dt*(-1. if submerged else 3.),0.,12.)
	effect=""
	if temp<5.:
		effect="Холод"
		if temp<0:hurt(-temp*.061*dt,"Переохлаждение")
	if temp>36.:
		effect="Жара"
		if temp>41.:hurt(.35*dt,"Перегрев")
	if burns:
		effect="Огонь"
		hurt(8.*dt,"Огонь")
	if kcal<=0:
		effect="Голод"
		hurt(.55*dt,effect)
	if water<=0:
		effect="Обезвоживание"
		hurt(1.1*dt,effect)
	if toxin>.01:
		effect="Отравление"
		hurt(.8*dt,effect)
		toxin=maxf(0.,toxin-dt*.82)
	if bleeding>.01:
		effect="Кровотечение"
		hurt(minf(1.3,bleeding*.2)*dt,effect)
		bleeding=maxf(0.,bleeding-dt*.14)
	if submerged:
		effect="Воздух  %d с"%ceili(air)
		if air<=0:hurt(9.*dt,"Утопление")
	if hp>0 and bleeding<=0 and toxin<=0:
		var gain:=minf(regen,dt*2.)
		regen-=gain
		if kcal>170. and water>80. and effect=="":gain+=dt*(.42 if warm else .082)
		hp=minf(100.,hp+gain)
	danger=not effect.is_empty()
func time_string()->String:
	var m:=int(600.+elapsed)%1440
	return "%02d:%02d"%[m/60,m%60]
