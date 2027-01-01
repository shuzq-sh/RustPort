extends RefCounted
const MARKS:=[
	["Сфера",157.,190.5,2.814,-.135],
	["Порт",361.,395.,-2.74,-.008],
	["Очистные",50.,150.,.24,-.02],
	["Город",-181.,252.,-3.09,-.01],
	["Снег",-287.,-440.,-1.13,-.06],
	["Берег",362.,80.,1.45,-.1]]
var expanded:=false
var spot:=0
var last_usec:=0
var active:=false
var frames:=PackedFloat32Array()
var elapsed:=0.
var live_set:=PackedFloat32Array()
var report:=""
var start_angle:=0.
var start_pitch:=0.
var snapshot:=""
var marks:=[]
var summary:="Сбор данных"
var counts:=""
var refresh:=0.
var benchmark_start:=0
func clear():
	last_usec=0
	live_set.clear()
	frames.clear()
	active=false
	elapsed=0
	report=""
	summary="Сбор данных"
	refresh=0.
func toggle(app):
	if active:
		restore(app)
		clear()
		return
	app.reset_input()
	clear()
	active=true
	start_angle=app.player.yaw
	start_pitch=app.player.pitch
	benchmark_start=Time.get_ticks_usec()
	snapshot="%s · %s · %d%% · Т%d Р%d"%[MARKS[spot][0],app.hud.levels[app.quality],roundi(app.get_viewport().scaling_3d_scale*100),int(app.terrain.sunlight.shadow_enabled),int(app.forest.grass_enabled)]
func restore(app):
	app.player.yaw=start_angle
	app.player.pitch=start_pitch
	app.player.turn(Vector2.ZERO)
	active=false

func stats(values: PackedFloat32Array) -> String:
	if values.is_empty():return "—"
	var a:=values.duplicate()
	a.sort()
	var total:=0.
	for ms in a:total+=ms
	return "%.1f FPS   ·   P95  %.1f мс"%[1000.*a.size()/maxf(total,.001),a[ceili(a.size()*.95)-1]]

func tick(app):
	var now:=Time.get_ticks_usec()
	if last_usec==0:
		last_usec=now
		return
	var ms:float=(now-last_usec)*.001
	last_usec=now
	if ms<=0:return
	live_set.append(ms)
	if live_set.size()>120:live_set.remove_at(0)
	refresh+=ms
	if refresh>=450.:
		refresh=0.
		summary=stats(live_set)
		var vp:Viewport=app.get_viewport()
		var n:=vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		var draws:=vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
		counts="%d вызовов   ·   %.0f тыс. примитивов"%[draws,n*.001]
	if not active:return
	var seconds:float=(now-benchmark_start)*.000001
	if seconds<1.0:return
	if elapsed>0:frames.append(ms)
	elapsed=seconds-1.0
	app.player.yaw=wrapf(start_angle+TAU*minf(1.,elapsed/10.),-PI,PI)
	app.player.turn(Vector2.ZERO)
	if elapsed>=10.0:
		restore(app)
		report=stats(frames)
		var slow:=0
		for f in frames:
			if f>33.4:slow+=1
		var line:String=snapshot+"    "+report+"    >33 мс  "+str(slow)
		marks.push_front(line)
		if marks.size()>5:marks.pop_back()
		print("PORT210 BENCH ",line)
		var save:=FileAccess.open("user://bench.json",FileAccess.WRITE)
		if save:
			save.store_string(JSON.stringify(marks))
			save.close()
func restore_runs():
	if FileAccess.file_exists("user://bench.json"):
		var saved=JSON.parse_string(FileAccess.get_file_as_string("user://bench.json"))
		if saved is Array:marks=saved
func action(key:String,app):
	match key:
		"probe":
			expanded=not expanded
		"test":toggle(app)
		"change":
			spot=(spot+1)%MARKS.size()
			app.travel=spot
		"shadows":
			app.terrain.sunlight.shadow_enabled=not app.terrain.sunlight.shadow_enabled
			app.terrain.sunlight.directional_shadow_max_distance=32.
			app.display.set_one(2,2 if app.terrain.sunlight.shadow_enabled else 0)
			clear()
		"grass":
			app.forest.grass_enabled=not app.forest.grass_enabled
			app.forest._grass(app.player.position,true)
			app.display.set_one(3,app.forest.density+1 if app.forest.grass_enabled else 0)
			clear()
		"pixels":
			var vp:Viewport=app.get_viewport()
			var scale:=vp.scaling_3d_scale
			vp.scaling_3d_scale=.55 if scale>.94 else .72 if scale<.65 else .9 if scale<.81 else 1.
			app.display.set_one(0,1 if scale>.94 else 3 if scale<.65 else 5 if scale<.81 else 6)
			clear()
		"history":app.hud.history=not app.hud.history
		_:return false
	return true
