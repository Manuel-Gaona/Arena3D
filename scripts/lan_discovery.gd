extends Node
class_name LanDiscovery
## Descubrimiento automatico de partidas en red local (LAN) estilo Minecraft.
##
## - Quien crea un "Mundo Local" envia un paquete UDP broadcast cada segundo anunciando su sala.
## - Quienes estan en el menu principal escuchan esos paquetes y ven la lista de mundos en vivo,
##   sin escribir direcciones IP ni puertos.

signal rooms_updated(rooms: Array[Dictionary])

const BROADCAST_INTERVAL := 1.0
const ROOM_TIMEOUT_MSEC := 4500
const MAGIC_GAME_ID := "PruebaOnlineLAN_v1"

var _is_broadcasting := false
var _is_listening := false
var _broadcast_timer := 0.0
var _cleanup_timer := 0.0

var _broadcaster: PacketPeerUDP = null
var _listener: PacketPeerUDP = null
var _room_id := ""
var _room_info: Dictionary = {}
var _discovered_rooms: Dictionary = {} # key: room_id -> Dictionary


func _exit_tree() -> void:
	stop_all()


func start_broadcasting(room_name: String, host_name: String, game_port: int, player_count: int, max_players: int) -> void:
	if _is_broadcasting and _broadcaster != null:
		update_broadcast_info(room_name, host_name, game_port, player_count, max_players)
		_broadcast_timer = 0.0
		return

	stop_listening()
	stop_broadcasting()

	_broadcaster = PacketPeerUDP.new()
	_broadcaster.set_broadcast_enabled(true)
	_is_broadcasting = true
	_broadcast_timer = 0.0 # Envia el primer anuncio de inmediato
	_room_id = "%d_%d" % [Time.get_ticks_msec(), randi()]
	update_broadcast_info(room_name, host_name, game_port, player_count, max_players)


func update_broadcast_info(room_name: String, host_name: String, game_port: int, player_count: int, max_players: int) -> void:
	_room_info = {
		"magic": MAGIC_GAME_ID,
		"room_id": _room_id,
		"room_name": room_name,
		"host_name": host_name,
		"port": game_port,
		"players": player_count,
		"max_players": max_players,
	}


func stop_broadcasting() -> void:
	_is_broadcasting = false
	_room_id = ""
	if _broadcaster != null:
		_broadcaster.close()
		_broadcaster = null


func start_listening() -> void:
	stop_broadcasting()
	if _is_listening:
		return

	_discovered_rooms.clear()
	_listener = PacketPeerUDP.new()

	# Intentamos varios puertos de descubrimiento para que incluso varias ventanas
	# abiertas en la misma PC puedan descubrirse entre si sin conflicto en Windows.
	var bound := false
	for port in NetworkConfig.LAN_DISCOVERY_PORTS:
		if _listener.bind(port) == OK:
			bound = true
			break

	if not bound:
		_listener.close()
		_listener = null
		return

	_is_listening = true
	rooms_updated.emit(get_rooms())


func stop_listening() -> void:
	_is_listening = false
	if _listener != null:
		_listener.close()
		_listener = null
	_discovered_rooms.clear()


func stop_all() -> void:
	stop_broadcasting()
	stop_listening()


func get_rooms() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for key in _discovered_rooms.keys():
		list.append(_discovered_rooms[key])
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["room_name"]) < str(b["room_name"]))
	return list


func _process(delta: float) -> void:
	if _is_broadcasting and _broadcaster != null:
		_broadcast_timer -= delta
		if _broadcast_timer <= 0.0:
			_broadcast_timer = BROADCAST_INTERVAL
			_send_broadcast_packet()

	if _is_listening and _listener != null:
		var changed := false
		while _listener.get_available_packet_count() > 0:
			var packet := _listener.get_packet()
			var sender_ip := _listener.get_packet_ip()
			if _handle_incoming_packet(packet, sender_ip):
				changed = true

		_cleanup_timer -= delta
		if _cleanup_timer <= 0.0:
			_cleanup_timer = 1.0
			if _prune_expired_rooms():
				changed = true

		if changed:
			rooms_updated.emit(get_rooms())


func _send_broadcast_packet() -> void:
	var payload := JSON.stringify(_room_info).to_utf8_buffer()
	for discovery_port in NetworkConfig.LAN_DISCOVERY_PORTS:
		# Broadcast a toda la red local (Wi-Fi / Ethernet)
		_broadcaster.set_dest_address("255.255.255.255", discovery_port)
		_broadcaster.put_packet(payload)
		# Loopback para pruebas con 2 ventanas en la misma PC
		_broadcaster.set_dest_address("127.0.0.1", discovery_port)
		_broadcaster.put_packet(payload)


func _handle_incoming_packet(packet: PackedByteArray, sender_ip: String) -> bool:
	var text := packet.get_string_from_utf8()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	if parsed.get("magic", "") != MAGIC_GAME_ID:
		return false

	var port := int(parsed.get("port", NetworkConfig.LAN_GAME_PORT))
	var ip := sender_ip
	if ip.is_empty():
		ip = "127.0.0.1"

	var key := str(parsed.get("room_id", "%s:%d" % [ip, port]))
	var prev: Dictionary = _discovered_rooms.get(key, {})
	if not prev.is_empty() and ip == "127.0.0.1" and str(prev.get("ip", "")) != "127.0.0.1":
		ip = str(prev["ip"])
	var next_room := {
		"ip": ip,
		"port": port,
		"room_name": str(parsed.get("room_name", "Mundo Local")),
		"host_name": str(parsed.get("host_name", "Host")),
		"players": int(parsed.get("players", 1)),
		"max_players": int(parsed.get("max_players", NetworkConfig.LAN_MAX_PLAYERS)),
		"last_seen": Time.get_ticks_msec(),
	}

	var meaningful_change: bool = (
		prev.is_empty()
		or prev.get("room_name") != next_room["room_name"]
		or prev.get("players") != next_room["players"]
		or prev.get("max_players") != next_room["max_players"]
	)
	_discovered_rooms[key] = next_room
	return meaningful_change


func _prune_expired_rooms() -> bool:
	var now := Time.get_ticks_msec()
	var removed := false
	for key in _discovered_rooms.keys():
		var last_seen := int(_discovered_rooms[key].get("last_seen", 0))
		if now - last_seen > ROOM_TIMEOUT_MSEC:
			_discovered_rooms.erase(key)
			removed = true
	return removed
