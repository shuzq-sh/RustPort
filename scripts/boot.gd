extends CanvasLayer
# No imports from the game or the network before the first 2D frame.
func checkpoint(message:String):
	$Checkpoint.text="0.6.3b    /    "+message
	print("STARTUP ",message)
	await get_tree().process_frame
	await get_tree().process_frame
func _ready():
	get_viewport().disable_3d=true
	var missing:=preload("res://scripts/resources.gd").missing()
	if missing.size()>0:
		$Title.text="RustPort"
		$Checkpoint.text="Local content required. See README.md.\nMissing %d files, starting with %s" % [missing.size(),missing[0]]
		print("CONTENT_REQUIRED ",missing.size())
		return
	await checkpoint("02   Проверка файлов")
	for path in ["res://main.tscn","res://scripts/main.gd","res://scripts/survival_ui.gd"]:
		if not ResourceLoader.exists(path):
			await checkpoint("E02   Файл недоступен   "+path.get_file())
			return
	await checkpoint("03   Загрузка интерфейса")
	var scene:=load("res://main.tscn") as PackedScene
	if scene==null:
		await checkpoint("E03   Ошибка загрузки интерфейса")
		return
	await checkpoint("04   Подготовка меню")
	var app:=scene.instantiate()
	if app==null or not app.has_method("start_world"):
		await checkpoint("E04   Ошибка запуска интерфейса")
		return
	await checkpoint("05   Открытие лаунчера")
	get_tree().root.add_child(app)
	get_tree().current_scene=app
	for frame in 12:
		await get_tree().process_frame
		if app.get("hud")!=null and app.hud.page=="launcher" and app.hud.buttons.has("refresh"):
			print("STARTUP MENU DRAWN")
			queue_free()
			return
	await checkpoint("E05   Лаунчер не отрисован")
