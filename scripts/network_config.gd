extends RefCounted
class_name NetworkConfig
## Configuracion central de red y reglas de emparejamiento multi-sala.
##
## Para publicar el servidor en tu Arduino UNO Q o un VPS:
## Cambia ONLINE_SERVER_HOST y ONLINE_SERVER_PORT aqui una sola vez.

# Direccion publica del servidor dedicado en Arduino UNO Q (Tunel UDP Playit.gg)
const ONLINE_SERVER_HOST := "woody-thoughts.tun.ply.gg"
const ONLINE_SERVER_FALLBACK_IP := "147.185.221.217"
const ONLINE_SERVER_PORT := 22461


static func get_online_endpoint() -> Dictionary:
	var raw_host := ONLINE_SERVER_HOST.strip_edges()
	var port := ONLINE_SERVER_PORT

	var env_srv := OS.get_environment("ARENA_ONLINE_SERVER").strip_edges()
	if not env_srv.is_empty():
		raw_host = env_srv

	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--server="):
			raw_host = arg.substr("--server=".length()).strip_edges()

	if ":" in raw_host:
		var parts := raw_host.split(":", false, 1)
		if parts.size() == 2 and parts[1].is_valid_int():
			raw_host = parts[0]
			port = parts[1].to_int()

	if raw_host == ONLINE_SERVER_HOST and not raw_host.is_valid_ip_address():
		var resolved := IP.resolve_hostname(raw_host, IP.TYPE_IPV4)
		if resolved.is_valid_ip_address():
			raw_host = resolved
		else:
			raw_host = ONLINE_SERVER_FALLBACK_IP

	return {"host": raw_host, "port": port}

# Puertos para modo Local (LAN estilo Minecraft)
const LAN_GAME_PORT := 7776
const LAN_DISCOVERY_PORTS: Array[int] = [7778, 7779, 7780]

# Capacidad de red
const MAX_SERVER_PEERS := 64       # Clientes simultaneos en el servidor dedicado (varias salas a la vez)
const LAN_MAX_PLAYERS := 8         # Jugadores maximos en un Mundo Local (LAN)

# Reglas de emparejamiento Online por sala
const ONLINE_TARGET_PLAYERS := 6   # Cupo por sala (humanos + bots)
const QUEUE_MAX_SECONDS := 60.0    # 1 minuto max en cola desde el primer jugador (o antes si se llena)
const WARMUP_SECONDS := 15.0       # 15s en sala de espera en el mapa (sin dano, aun reemplaza bots)
const ONLINE_WIN_KILLS := 10       # Bajas para ganar la partida
