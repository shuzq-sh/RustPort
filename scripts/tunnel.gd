extends Node
# Outer WebSocket transports opaque TLS records. The inner client still verifies issuer.crt.
var listener:=TCPServer.new()
var pipes:=[]
var address:=""
func start(host:String)->int:
	stop()
	address=host
	if listener.listen(0,"127.0.0.1")!=OK:return -1
	return listener.get_local_port()
func stop():
	listener.stop()
	for p in pipes:
		p.tcp.disconnect_from_host()
		p.ws.close()
	pipes.clear()
func pump(p:Dictionary)->bool:
	var tcp:StreamPeerTCP=p.tcp
	var ws:WebSocketPeer=p.ws
	tcp.poll()
	ws.poll()
	if tcp.get_status()!=StreamPeerTCP.STATUS_CONNECTED:return false
	if ws.get_ready_state()==WebSocketPeer.STATE_CONNECTING:return Time.get_ticks_msec()<p.deadline
	if ws.get_ready_state()!=WebSocketPeer.STATE_OPEN:return false
	while ws.get_available_packet_count():
		if tcp.put_data(ws.get_packet())!=OK:return false
	var n:=mini(tcp.get_available_bytes(),32768)
	if n>0:
		var r:=tcp.get_data(n)
		if r[0]!=OK or ws.put_packet(r[1])!=OK:return false
	return true
func _process(_dt):
	if not listener.is_listening():return
	if listener.is_connection_available() and pipes.size()<5:
		var tcp:=listener.take_connection()
		tcp.set_no_delay(true)
		var ws:=WebSocketPeer.new()
		ws.inbound_buffer_size=262144
		ws.outbound_buffer_size=262144
		if ws.connect_to_url("wss://"+address+"/game6")==OK:
			pipes.append({"ws":ws,"tcp":tcp,"deadline":Time.get_ticks_msec()+11000})
	for i in range(pipes.size()-1,-1,-1):
		if not pump(pipes[i]):
			pipes[i].ws.close()
			pipes[i].tcp.disconnect_from_host()
			pipes.remove_at(i)
func _exit_tree():stop()
