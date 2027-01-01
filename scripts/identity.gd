extends RefCounted
# Android's app-private storage survives package updates. Backups are disabled.
const PATH:="user://device6.pem"
var private_key:=CryptoKey.new()
var crypto:=Crypto.new()
var loaded:=false
func load_key()->bool:
	if loaded:return true
	if FileAccess.file_exists(PATH):
		loaded=private_key.load(PATH)==OK
	else:
		private_key=crypto.generate_rsa(2048)
		if private_key and private_key.save(PATH+".tmp")==OK:
			loaded=DirAccess.rename_absolute(PATH+".tmp",PATH)==OK
	return loaded
func prove(nonce:String,world:String,key:String)->Dictionary:
	if not load_key():return {}
	var message:="port210/6\n"+nonce+"\n"+world+"\n"+key
	var signature:=crypto.sign(HashingContext.HASH_SHA256,message.sha256_buffer(),private_key)
	if signature.is_empty():return {}
	return {"nonce":nonce,"server":world,"key":key,"public":private_key.save_to_string(true),"proof":Marshalls.raw_to_base64(signature)}
