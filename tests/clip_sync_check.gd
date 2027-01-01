extends SceneTree
# Clip marks must fire with the clip at any frame rate. Needs no local assets.
const DATA:="extends RefCounted\nvar meta:={\"rigs\":{}}\nfunc _init(_s):pass\n"
var failed:=false
func expect(ok:bool,what:String):
	if ok:return
	failed=true
	push_error(what)
func _initialize():
	# Replace the asset reader, then load the real hands.gd source against it.
	var source:=FileAccess.get_file_as_string("res://scripts/hands.gd").replace("\r\n","\n")
	var head:="const Data = preload(\"res://scripts/data.gd\")"
	expect(source.contains(head),"hands.gd header changed")
	var stub:=GDScript.new()
	stub.source_code=DATA+"static func pose(_a,_i=0)->Transform3D:return Transform3D.IDENTITY\n"
	stub.reload()
	var script:=GDScript.new()
	script.source_code=source.replace(head,"static var Data")
	script.source_code=script.source_code.replace("var books:=[Data.new(\"tools\"),Data.new(\"combat\"),Data.new(\"users7\")]","var books:=[null]")
	expect(script.reload()==OK,"hands.gd does not compile in the test")
	script.Data=stub
	for fps in [20,30,60,90]:check(script,fps)
	quit(1 if failed else 0)
func check(script:GDScript,fps:int):
	var hand=script.new()
	hand.bones=Skeleton3D.new()
	hand.add_child(hand.bones)
	hand.active=true
	hand.current="water"
	for clip in ["idle","a","b"]:
		hand.tracks[clip]={"time":1.,"frames":2,"events":[]}
		hand.poses[clip]=PackedFloat32Array()
	var log_:=[]
	sequence(hand,log_)
	var clips:=[]
	for i in fps*3:
		hand.animate(1./fps,0.,false,Vector2.ZERO)
		if clips.is_empty() or clips[-1]!=hand.motion:clips.append(hand.motion)
	expect(log_.size()==2,"%d FPS: marks fired %d times"%[fps,log_.size()])
	if log_.size()==2:expect(log_[0]>=.5 and log_[0]<=.5+2./fps+.001,"%d FPS: mark at %.3f"%[fps,log_[0]])
	expect(clips==["a","b","idle"],"%d FPS: clip order %s"%[fps,clips])
	var cut:=[]
	hand.play("a")
	interrupted(hand,cut)
	hand.play("b")
	expect(cut==[false],"interrupted mark must return false")
	hand.free()
func sequence(hand,log_:Array):
	hand.play("a",2.,0.)
	if await hand.reach("a",.5,2.):log_.append(hand.clock)
	if await hand.reach("a",1.,2.):
		log_.append(hand.clock)
		hand.play("b",2.,0.)
func interrupted(hand,out:Array):out.append(await hand.reach("a",.5))
