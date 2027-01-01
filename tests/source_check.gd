extends SceneTree
func _initialize():
	var success:=true
	for file in DirAccess.get_files_at("res://scripts"):
		if file.ends_with(".gd"):
			var script=load("res://scripts/"+file)
			if not script or not script.can_instantiate():
				push_error(file)
				success=false
	var missing:=preload("res://scripts/resources.gd").missing()
	print("Missing local inputs: ",missing.size())
	quit(0 if success else 1)
