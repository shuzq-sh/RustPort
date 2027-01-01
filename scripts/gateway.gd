extends Node
# This endpoint is controlled by the build owner. Server rows never supply a URL.
const INTERNET:="relay.invalid"
var host:=INTERNET
var base:="https://127.0.0.1:18444/v1/"
var remote:=false
var tunnel:=preload("res://scripts/tunnel.gd").new()
var identity:=preload("res://scripts/identity.gd").new()
var nonce:=""
var deadline:=0
var tls:TLSOptions
func route(internet:bool):
	if busy!="" or valid():return
	if internet and host=="relay.invalid":
		set_status("Set a relay address in the server browser",true)
		return
	remote=internet
	tunnel.stop()
	var port:=tunnel.start(host) if internet else 18444
	if port<0:
		set_status("Не удалось запустить сетевое подключение",true)
		return
	base="https://127.0.0.1:%d/v1/"%port
	req.timeout=16. if internet else 6.
	servers.clear()
	refresh()
func address(text:String):
	var value:=text.strip_edges().trim_prefix("https://").trim_suffix("/")
	if not RegEx.create_from_string("^[a-z0-9-]{3,63}[.]trycloudflare[.]com$").search(value):
		set_status("Скопируй адрес сервера из /server",true)
		return
	if busy!="":return
	host=value
	var f:=FileAccess.open("user://relay6.txt",FileAccess.WRITE)
	if f:f.store_string(host)
	route(true)

var servers:Array=[]
var selected:=0
var status:="Загрузка списка серверов…"
var token:=""
var busy:=""
var until:=0
var pulse_at:=0
var game
var req:=HTTPRequest.new()
var trusted:=false
var error:=false
var pending:=false
var key_pattern:=RegEx.create_from_string("(?<![A-Za-z0-9_-])S6-[A-Za-z0-9_-]{32}(?![A-Za-z0-9_-])")

func set_status(message:String,failed:=false):
	status=message
	error=failed

func extract_key(raw:String)->String:
	var clean:=raw.replace("\u200b","").replace("\ufeff","").strip_edges()
	var compact:=clean.replace(" ","").replace("\t","").replace("\n","").replace("\r","").replace("\u00a0","")
	if compact.length()==35 and key_pattern.search(compact)!=null:return compact
	var found:=key_pattern.search_all(clean)
	return found[0].get_string() if found.size()==1 else ""

func format_error(raw:String)->String:
	var s:=raw.strip_edges()
	if s.is_empty():return "Вставь ключ из @shuzarust_bot"
	if s.begins_with("P4-"):return "Старый ключ отключён. Получи новый через /key"
	if s.begins_with("S6-") and s.length()<35:return "Неполный ключ • %d из 35 символов"%s.length()
	return "Скопируй один ключ S6- целиком"

func setup(owner):
	game=owner
	add_child(req)
	add_child(tunnel)
	req.max_redirects=0
	req.timeout=7.
	req.body_size_limit=16384
	var ca:=X509Certificate.new()
	if ca.load("res://content/issuer.crt")!=OK:
		set_status("Ошибка сертификата",true)
		return
	tls=TLSOptions.client(ca)
	req.set_tls_options(tls)
	req.request_completed.connect(done)
	trusted=true
	if FileAccess.file_exists("user://relay6.txt"):
		var saved:=FileAccess.get_file_as_string("user://relay6.txt").strip_edges()
		if RegEx.create_from_string("^[a-z0-9-]{3,63}[.]trycloudflare[.]com$").search(saved):host=saved
	route(OS.get_cmdline_user_args().has("internet"))
func valid()->bool:
	return token!="" and Time.get_ticks_msec()<until
func send(op:String,body:="",bearer:=""):
	if not trusted or busy!="":return
	busy=op
	var headers:=PackedStringArray(["Content-Type: application/json"])
	if bearer!="":headers.append("Authorization: Bearer "+bearer)
	var method:=HTTPClient.METHOD_GET if op=="servers" else HTTPClient.METHOD_POST
	if req.request(base+op,headers,method,body)!=OK:
		done(-1,0,[],PackedByteArray())
func refresh():
	if not trusted or busy!="":return
	set_status("Обновление списка…")
	send("servers")

func enter(raw:String):
	if not game.lobby or game.hud.page!="launcher" or busy=="enter":return
	if not trusted:
		set_status("Не удалось открыть сертификат HTTPS",true)
		return
	var key:=extract_key(raw)
	if key=="":
		set_status(format_error(raw),true)
		return
	var nick:String=game.hud.nick_box.text.strip_edges()
	var password:String=game.hud.pass_box.text
	if nick.length()<3:
		set_status("Ник • 3–20 букв, цифр или символов _",true)
		return
	if password.length()<8:
		set_status("Введи пароль от 8 символов",true)
		return
	game.hud.access_box.text=key
	if busy!="" or servers.is_empty() or nonce.is_empty() or Time.get_ticks_msec()>deadline:
		pending=true
		if busy=="":refresh()
		if pending:set_status("Вход после обновления списка…")
		return
	set_status("Проверка ключа…")
	var signed:=identity.prove(nonce,servers[selected].id,key)
	if signed.is_empty():
		set_status("Не удалось сохранить ключ устройства",true)
		return
	signed.merge({"nick":nick,"password":password,"register":game.hud.register})
	nonce=""
	send("enter",JSON.stringify(signed))

func finish_refresh():
	if not pending:return
	pending=false
	if game.lobby and game.hud.page=="launcher" and not servers.is_empty():
		enter(game.hud.access_box.text)

func leave():
	pending=false
	var previous:=token
	token=""
	until=0
	if busy!="":
		req.cancel_request()
		busy=""
	if previous!="":send("leave","",previous)
	else:refresh()
func done(result:int,code:int,_headers,raw:PackedByteArray):
	var op:=busy
	busy=""
	var json:=JSON.new()
	var doc=json.data if result==HTTPRequest.RESULT_SUCCESS and json.parse(raw.get_string_from_utf8())==OK else null
	var ok:bool=result==HTTPRequest.RESULT_SUCCESS and code==200 and doc is Dictionary
	if op=="leave":
		refresh.call_deferred()
		return
	if not ok:
		set_status("Нет связи с сервером. Нажми «Обновить»",true)
		if result==HTTPRequest.RESULT_TIMEOUT:status="Сервер не ответил вовремя. Повтори вход"
		elif result==HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:status="Ошибка HTTPS. Проверь дату на телефоне"
		elif code==200:status="Ошибка в ответе сервера"
		elif code>0:status="Ошибка сервера • HTTP %d"%code
		if code==403:
			var notes:={"credentials":"Проверь ник и пароль","registered":"Аккаунт уже создан. Нажми «Вход»","taken":"Ник занят. Выбери другой","register":"Сначала нажми «Регистрация»","locked":"Администратор временно закрыл вход","banned":"Аккаунт заблокирован","nick":"Ник • 3–20 букв, цифр или символов _","password":"Пароль • 8–96 символов"}
			status=notes.get(doc.get("error",""),"Доступ отклонён. Проверь ключ.") if doc is Dictionary else "Ошибка входа"
			if doc is Dictionary and doc.get("error")=="other_device":status="Ключ уже привязан к другому устройству"
			if doc is Dictionary and doc.get("error")=="proof":status="Обнови список и повтори вход"
		if code==409:status="Ключ уже в игре. Подожди до 75 с." if doc is Dictionary and doc.get("error")=="in_use" else "Сервер заполнен"
		if code==429:status="Слишком много попыток. Подожди минуту."
		if op=="servers":
			pending=false
			servers.clear()
		if op=="pulse":
			if code in [401,403]:until=0
			else:pulse_at=Time.get_ticks_msec()+4000
		return
	if op=="servers":
		servers.clear()
		nonce=doc.get("nonce","")
		deadline=Time.get_ticks_msec()+240000
		if nonce.length()!=32:
			pending=false
			set_status("Несовместимый сервер. Обнови список",true)
			return
		selected=0
		if doc.get("servers") is Array:
			for row in doc.servers:
				if row is Dictionary and row.get("id") is String and row.get("name") is String and row.get("seed")==72026 and row.get("max_players",0)>0 and row.max_players<=50 and row.has("players") and row.id.is_valid_filename():
					servers.append(row)
		if servers.is_empty():set_status("Нет доступных серверов",true)
		elif pending:set_status("Подключение…")
		elif game.hud.access_box.text.is_empty():set_status("Ключ выдаёт @shuzarust_bot")
		else:game.hud.key_changed(game.hud.access_box.text)
		finish_refresh.call_deferred()
		return
	if op not in ["enter","pulse"] or servers.is_empty() or doc.get("server")!=servers[selected].id or doc.get("ttl")!=75:
		set_status("Неверный ответ сервера. Обнови список",true)
		if op=="pulse":pulse_at=Time.get_ticks_msec()+4000
		return
	if op=="enter":
		if not doc.get("session") is String or doc.session.length()!=43:
			set_status("Сервер не выдал сессию. Повтори вход",true)
			return
		set_status("Вход выполнен. Загрузка мира…")
		token=doc.session
	until=Time.get_ticks_msec()+68000
	pulse_at=Time.get_ticks_msec()+20000
	if op=="enter":
		if game.hud.page!="launcher":
			leave()
			return
		game.hud.accept_login()
		game._admitted(servers[selected].id)
func _process(_dt):
	if token=="":return
	if not valid():
		if not game.loading:
			game.to_menu()
			set_status("Сессия завершена. Проверь подключение.",true)
	elif busy=="" and Time.get_ticks_msec()>=pulse_at:
		send("pulse","",token)
