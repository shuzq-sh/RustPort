extends RefCounted
const OPTIONS:=[
	["Масштаб 3D",[.45,.55,.65,.72,.8,.9,1.,1.1,1.2,1.25,1.3,1.4,1.5,1.6,1.7,1.75,1.8,1.9,2.],["45%","55%","65%","72%","80%","90%","100%","110%","120%","125%","130%","140%","150%","160%","170%","175%","180%","190%","200%"]],
	["Дальность",[180.,240.,295.,360.,466.,550.,630.],["180 м","240 м","295 м","360 м","466 м","550 м","630 м"]],
	["Тени",[0.,18.,32.,44.,64.],["Выкл.","18 м","32 м","44 м","64 м"]],
	["Трава",[-1,0,1,2],["Выкл.","Редкая","Средняя","Густая"]],
	["Детали мира",[0,1,2],["Низкие","Средние","Высокие + HD"]],
	["Сглаживание",[0,1,2],["Выкл.","MSAA 2×","MSAA 4×"]],
	["Лимит кадров",[30,40,45,60,90,0],["30 FPS","40 FPS","45 FPS","60 FPS","90 FPS","Без лимита"]]]
const LEVELS:=[[1,2,0,1,0,0,3],[3,4,2,2,1,0,3],[6,6,4,3,2,1,5],[6,6,4,3,2,2,5]]
var current:Array=LEVELS[0].duplicate()
var staged:Array=[]
var profile:=0
var custom:=false
func load_options():
	var file:=ConfigFile.new()
	if file.load("user://graphics.cfg")!=OK:
		if file.load("user://display.cfg")==OK:set_level(clampi(int(file.get_value("graphics","quality",0)),0,2))
		else:set_level(2)
		return
	set_level(clampi(int(file.get_value("view","profile",0)),0,3))
	var previous:Array=file.get_value("view","indices",[])
	if not file.has_section_key("view","revision") and previous==[5,6,4,3,2,1,3]:return
	if previous.size()==current.size():
		for i in current.size():current[i]=clampi(int(previous[i]),0,OPTIONS[i][1].size()-1)
		custom=current!=LEVELS[profile]
func store():
	var file:=ConfigFile.new()
	file.set_value("view","revision",4)
	file.set_value("view","profile",profile)
	file.set_value("view","indices",current)
	file.save("user://graphics.cfg")
func set_level(index:int):
	profile=index
	current=LEVELS[index].duplicate()
	custom=false
func begin():
	staged=current.duplicate()
func alter(index:int,step:int):
	staged[index]=clampi(staged[index]+step,0,OPTIONS[index][1].size()-1)
func commit():
	current=staged.duplicate()
	custom=true
	for i in LEVELS.size():
		if current==LEVELS[i]:
			profile=i
			custom=false
func set_one(index:int,value:int):
	current[index]=value
	custom=true
	store()
func value(i:int):
	return OPTIONS[i][1][current[i]]
func apply(game):
	var vp:Viewport=game.get_viewport()
	game.quality=mini(2,profile)
	game.probe.clear()
	game.terrain.set_detail(value(4))
	game.terrain.draw_distance=value(1)
	game.terrain.world_env.fog_depth_end=value(1)
	game.terrain.sunlight.shadow_enabled=current[2]>0
	game.terrain.sunlight.directional_shadow_max_distance=maxf(1.,value(2))
	vp.scaling_3d_scale=value(0)
	vp.msaa_3d=value(5)
	Engine.max_fps=value(6)
	if game.town:game.town.detail(value(4)==2)
	if game.arena:game.arena.construction_detail(value(4)==2)
	if game.player:game.player.arms.detail(value(4)==2)
	if game.forest:
		game.forest.detail(value(4)==2)
		game.forest.grass_enabled=current[3]!=0
		game.forest.density=maxi(0,value(3))
	if game.live:
		game.refresh(true)
		store()
