class_name Net
extends Node
## The connection with a server. Messages are described in docs/protocol.md.

signal received(message: Dictionary)
signal closed(reason: String)

const PROTOCOL := 1

var _peer := WebSocketPeer.new()
var _hello := {}
var _greeted := false
var _waited := 0.0
var _leaving := false


func connect_to(address: String, key := "") -> void:
	_hello = {"t": "hello", "v": PROTOCOL, "name": Config.saved.name, "save": _identity(), "lang": Config.saved.lang, "key": key}
	_peer.inbound_buffer_size = 1 << 20
	if _peer.connect_to_url(address if address.contains("://") else "ws://" + address) != OK:
		_end("address")


func send(message: Dictionary) -> void:
	if _peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_peer.send_text(JSON.stringify(message))


func leave() -> void:
	_leaving = true
	_peer.close()


## A random number kept on this computer, so that a server can find our character again. It says nothing about the player.
func _identity() -> String:
	if not Config.saved.has("id"):
		Config.saved.id = Crypto.new().generate_random_bytes(16).hex_encode()
		Config.store()
	return Config.saved.id


func _process(delta: float) -> void:
	_peer.poll()
	match _peer.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			_waited += delta
			if _waited > 8.0:
				_end("timeout")
		WebSocketPeer.STATE_OPEN:
			if not _greeted:
				_greeted = true
				send(_hello)
			while _peer.get_available_packet_count() > 0:
				var message: Variant = JSON.parse_string(_peer.get_packet().get_string_from_utf8())
				if message is Dictionary:
					received.emit(message)
		WebSocketPeer.STATE_CLOSED:
			_end(_peer.get_close_reason())


func _end(reason: String) -> void:
	set_process(false)
	if not _leaving:
		closed.emit(reason)
