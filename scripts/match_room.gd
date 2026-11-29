extends Node
class_name MatchRoom
## Sala de partida aislada con soporte completo para:
## - 6 Modos: Arena Clasica (FFA), Batalla 4v4, Battle Royale (Solo/Duo/Escuadra) y Zombis (BO2).
## - 4 Mapas tematicos 3D y 7 Mecanicas (incluyendo "Sin Mecanica").
## - Seleccion aleatoria (75%) o Votacion especial (25%: 4 combos o 2 pasos Mapa -> Mecanica).
## - Flujo: QUEUING (60s) -> [VOTING opcional] -> WARMUP (15s sin dano + reemplazo bots) -> IN_MATCH -> ROUND_OVER.

signal room_empty(room: MatchRoom)

const ARENA_SCENE: PackedScene = preload("res://scenes/arena.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")

const WEAPON_RANGE := 95.0
const RESPAWN_TIME := 3.0
const SNAPSHOT_INTERVAL := 0.05 # 20 Hz

const BOT_NAMES: Array[String] = [
	"[BOT] Nova", "[BOT] Rex", "[BOT] Vega", "[BOT] Kai",
	"[BOT] Orion", "[BOT] Lynx", "[BOT] Echo", "[BOT] Volt",
	"[BOT] Zara", "[BOT] Axel", "[BOT] Nyx", "[BOT] Blitz",
]

enum RoomState {
	QUEUING,
	VOTING,
	WARMUP,
	IN_MATCH,
	ROUND_OVER,
}

enum VotePhase {
	NONE,
	COMBO_4,
	STEP_MAP_2,
	STEP_MECH_3,
}

var room_id: int = 1
var is_lan_room: bool = false
var lan_fill_bots: bool = false
var mode_id: String = "ffa"
var mode_def: Dictionary = {}
var map_id: String = "glitch_arena"
var mechanic_id: String = "none"

var target_players: int = 6
var queue_max_seconds: float = NetworkConfig.QUEUE_MAX_SECONDS
var warmup_seconds: float = NetworkConfig.WARMUP_SECONDS
var vote_trigger_chance: float = GameCatalog.VOTE_TRIGGER_CHANCE

var state: RoomState = RoomState.QUEUING
var queue_elapsed: float = 0.0
var warmup_remaining: float = 0.0
var _start_banner_timer: float = 0.0
var _last_banner_sec: int = -1
var _snapshot_timer: float = 0.0
var _mode_hud_timer: float = 0.0
var _current_banner: String = ""

# Estado de Votacion
var vote_phase: VotePhase = VotePhase.NONE
var _vote_remaining: float = 0.0
var _vote_options: Array = []          # Para COMBO_4: [[map, mech], ...]; para pasos: [id, ...]
var _peer_votes: Dictionary = {}       # peer_id -> int option_index
var _voted_map_id: String = ""

# Estado de Modos (Equipos / BR / Zombis)
var team_scores: Dictionary = {1: 0, 2: 0}
var storm_radius: float = -1.0
var _storm_damage_timer: float = 0.0
var _active_loot: Array = []           # [[loot_id, Vector3, kind], ...]
var _next_loot_id: int = 1

var zombie_wave: int = 0
var _zombies_to_spawn: int = 0
var _zombie_spawn_timer: float = 0.0
var _wave_break_timer: float = 0.0
var _next_zombie_id: int = 1

# Estado de Mecanicas Dinamicas
var _lava_state: int = 0               # 0=off, 1=warn, 2=active
var _lava_timer: float = 16.0
var _lava_tick_timer: float = 0.0
var _power_core_active: bool = false
var _power_core_timer: float = 14.0
var _power_core_pos: Vector3 = Vector3(0, 2.5, 0)

var queued_peers: Array[int] = []
var active_peers: Array[int] = []
var peer_names: Dictionary = {}

var _main: Node = null
var _viewport: SubViewport = null
var arena_node: Node3D = null
var players_node: Node3D = null

var _next_color_index: int = 0
var _next_bot_id: int = 1
var _spawn_cursor: int = 0


func setup_online_room(
	p_main: Node,
	p_room_id: int,
	p_mode_id: String = "ffa",
	p_queue_max: float = NetworkConfig.QUEUE_MAX_SECONDS,
	p_warmup: float = NetworkConfig.WARMUP_SECONDS
) -> void:
	_main = p_main
	room_id = p_room_id
	is_lan_room = false
	mode_id = p_mode_id if GameCatalog.MODES.has(p_mode_id) else "ffa"
	mode_def = GameCatalog.get_mode(mode_id)
	target_players = int(mode_def["target_players"])
	queue_max_seconds = p_queue_max
	warmup_seconds = p_warmup
	name = "Room_%d" % room_id

	_viewport = SubViewport.new()
	_viewport.name = "IsolatedWorld"
	_viewport.own_world_3d = true
	_viewport.size = Vector2i(2, 2)
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)

	arena_node = ARENA_SCENE.instantiate()
	_viewport.add_child(arena_node)

	players_node = Node3D.new()
	players_node.name = "Players"
	_viewport.add_child(players_node)

	state = RoomState.QUEUING
	queue_elapsed = 0.0
	print("[SALA #%d | %s] Creada en COLA (max %.0fs o %d jugadores)." % [room_id, mode_def["short"], queue_max_seconds, target_players])


func setup_lan_room(
	p_main: Node,
	p_arena: Node3D,
	p_players: Node3D,
	p_mode_id: String = "ffa",
	p_map_override: String = "",
	p_mech_override: String = "",
	p_fill_bots: bool = false
) -> void:
	_main = p_main
	room_id = 0
	is_lan_room = true
	lan_fill_bots = p_fill_bots
	mode_id = p_mode_id if GameCatalog.MODES.has(p_mode_id) else "ffa"
	mode_def = GameCatalog.get_mode(mode_id)
	target_players = int(mode_def["target_players"])
	map_id = p_map_override if GameCatalog.MAPS.has(p_map_override) else GameCatalog.random_map_id()
	mechanic_id = p_mech_override if GameCatalog.MECHANICS.has(p_mech_override) else GameCatalog.random_mechanic_id()
	name = "LanRoom"
	arena_node = p_arena
	players_node = p_players

	arena_node.build_map(map_id, float(mode_def["map_scale"]), bool(mode_def["is_zombies"]), bool(mode_def["is_br"]))
	arena_node.set_blackout(mechanic_id == "neon_blackout")
	state = RoomState.IN_MATCH
	_init_mode_runtime()


func matches_mode(p_mode_id: String) -> bool:
	return mode_id == p_mode_id


func can_accept_in_warmup() -> bool:
	return (not is_lan_room) and state == RoomState.WARMUP and active_peers.size() < target_players


func can_accept_in_queue() -> bool:
	return (not is_lan_room) and state == RoomState.QUEUING and queued_peers.size() < target_players


func can_actors_shoot() -> bool:
	return state == RoomState.WARMUP or state == RoomState.IN_MATCH


func is_damage_enabled() -> bool:
	return state == RoomState.IN_MATCH


func is_position_outside_storm(pos: Vector3) -> bool:
	if storm_radius <= 0.0:
		return false
	return Vector2(pos.x, pos.z).length() > storm_radius


func get_human_count() -> int:
	if state == RoomState.QUEUING or state == RoomState.VOTING:
		return queued_peers.size()
	return active_peers.size()


func get_bot_count() -> int:
	return _get_combat_bot_actors().size()


func get_zombie_count() -> int:
	return _get_zombie_actors().size()


func _process(delta: float) -> void:
	if multiplayer.multiplayer_peer == null or not multiplayer.is_server():
		return

	if is_lan_room:
		_check_fall_safety()
		_process_active_match_systems(delta)
		_tick_snapshots(delta)
		return

	match state:
		RoomState.QUEUING:
			if queued_peers.is_empty():
				return
			queue_elapsed += delta
			if queue_elapsed >= queue_max_seconds or queued_peers.size() >= target_players:
				_on_queue_complete()

		RoomState.VOTING:
			if queued_peers.is_empty():
				return
			_vote_remaining -= delta
			if _vote_remaining <= 0.0 or _peer_votes.size() >= queued_peers.size():
				_resolve_current_vote_phase()

		RoomState.WARMUP:
			warmup_remaining -= delta
			var sec_left := ceili(maxf(0.0, warmup_remaining))
			if warmup_remaining <= 0.0:
				_start_match()
			elif sec_left != _last_banner_sec:
				_last_banner_sec = sec_left
				_broadcast_banner("SALA DE ESPERA (%ds)  |  Mapa: %s  •  Mecanica: %s  (Sin dano)" % [
					sec_left, GameCatalog.get_map_name(map_id), GameCatalog.get_mechanic_name(mechanic_id)
				])
			_check_fall_safety()
			_tick_snapshots(delta)

		RoomState.IN_MATCH:
			if _start_banner_timer > 0.0:
				_start_banner_timer -= delta
				if _start_banner_timer <= 0.0:
					_broadcast_banner("")
			_check_fall_safety()
			_process_active_match_systems(delta)
			_tick_snapshots(delta)

		RoomState.ROUND_OVER:
			pass


# ==============================================================================
# FLUJO DE COLA Y VOTACION (75% ALEATORIO / 25% VOTACION ESPECIAL)
# ==============================================================================

func _check_fall_safety() -> void:
	if players_node == null:
		return
	for child in players_node.get_children():
		if child is Player and not child.is_dead and not child.is_queued_for_deletion():
			var p := child as Player
			if p.global_position.y < -15.0:
				rescue_falling_actor(p)


func rescue_falling_actor(p: Player) -> void:
	if multiplayer.multiplayer_peer == null or not multiplayer.is_server():
		return
	if p == null or p.is_dead or p.is_queued_for_deletion():
		return
	var safe_pos: Vector3 = _next_spawn_position()
	p.teleport_to(safe_pos)
	if not p.is_bot and not p.is_zombie:
		if not (is_lan_room and p.owner_peer_id == 1) and _can_rpc_peer(p.owner_peer_id):
			_main.client_teleport.rpc_id(p.owner_peer_id, safe_pos)


func _on_queue_complete() -> void:
	if randf() < vote_trigger_chance:
		_start_voting()
	else:
		map_id = GameCatalog.random_map_id()
		mechanic_id = GameCatalog.random_mechanic_id()
		print("[SALA #%d] Seleccion ALEATORIA: Mapa=%s, Mecanica=%s." % [room_id, map_id, mechanic_id])
		_enter_warmup()


func _start_voting(force_style: int = -1) -> void:
	state = RoomState.VOTING
	_peer_votes.clear()
	_voted_map_id = ""

	# 50/50 entre: (A) 4 combinaciones aleatorias  o  (B) 2 pasos: 2 mapas -> 3 mecanicas
	var use_combos := (force_style == 0) if force_style >= 0 else (randf() < 0.5)
	if use_combos:
		vote_phase = VotePhase.COMBO_4
		_vote_remaining = GameCatalog.VOTE_COMBO_SECONDS
		_vote_options = GameCatalog.pick_four_random_combos()
		var display_opts: Array = []
		for combo in _vote_options:
			display_opts.append("%s\n+ %s" % [GameCatalog.get_map_name(combo[0]), GameCatalog.get_mechanic_name(combo[1])])
		_send_vote_ui_to_queued("¡VOTACION ESPECIAL! Elige 1 de 4 combinaciones", display_opts, _vote_remaining)
	else:
		vote_phase = VotePhase.STEP_MAP_2
		_vote_remaining = GameCatalog.VOTE_STEP_SECONDS
		_vote_options = GameCatalog.pick_two_random_maps()
		var display_opts: Array = []
		for mid in _vote_options:
			display_opts.append("%s\n%s" % [GameCatalog.get_map_name(mid), str(GameCatalog.MAPS[mid]["desc"])])
		_send_vote_ui_to_queued("VOTACION PASO 1/2: Elige el Mapa", display_opts, _vote_remaining)

	print("[SALA #%d] Iniciando VOTACION especial (fase=%d)." % [room_id, vote_phase])


func handle_peer_vote(peer_id: int, option_index: int) -> void:
	if state != RoomState.VOTING or not (peer_id in queued_peers):
		return
	if option_index < 0 or option_index >= _vote_options.size():
		return
	_peer_votes[peer_id] = option_index

	var counts := _tally_votes()
	for pid in queued_peers:
		if _can_rpc_peer(pid):
			_main.client_update_vote_counts.rpc_id(pid, counts)

	if _peer_votes.size() >= queued_peers.size():
		_resolve_current_vote_phase()


func _resolve_current_vote_phase() -> void:
	var winner_idx := _pick_winning_option_index()

	if vote_phase == VotePhase.COMBO_4:
		var chosen: Array = _vote_options[winner_idx]
		map_id = str(chosen[0])
		mechanic_id = str(chosen[1])
		vote_phase = VotePhase.NONE
		print("[SALA #%d] Votacion 4 combos ganadora: Mapa=%s, Mecanica=%s." % [room_id, map_id, mechanic_id])
		_enter_warmup()

	elif vote_phase == VotePhase.STEP_MAP_2:
		_voted_map_id = str(_vote_options[winner_idx])
		vote_phase = VotePhase.STEP_MECH_3
		_peer_votes.clear()
		_vote_remaining = GameCatalog.VOTE_STEP_SECONDS
		_vote_options = GameCatalog.pick_three_random_mechanics()
		var display_opts: Array = []
		for kid in _vote_options:
			display_opts.append("%s\n%s" % [GameCatalog.get_mechanic_name(kid), str(GameCatalog.MECHANICS[kid]["desc"])])
		_send_vote_ui_to_queued("VOTACION PASO 2/2: Elige la Mecanica (Mapa: %s)" % GameCatalog.get_map_name(_voted_map_id), display_opts, _vote_remaining)

	elif vote_phase == VotePhase.STEP_MECH_3:
		map_id = _voted_map_id
		mechanic_id = str(_vote_options[winner_idx])
		vote_phase = VotePhase.NONE
		print("[SALA #%d] Votacion 2 pasos ganadora: Mapa=%s, Mecanica=%s." % [room_id, map_id, mechanic_id])
		_enter_warmup()


func _tally_votes() -> Array[int]:
	var counts: Array[int] = []
	for _i in range(_vote_options.size()):
		counts.append(0)
	for idx in _peer_votes.values():
		var i := int(idx)
		if i >= 0 and i < counts.size():
			counts[i] += 1
	return counts


func _pick_winning_option_index() -> int:
	var counts := _tally_votes()
	var best_val := -1
	var best_indices: Array[int] = []
	for i in range(counts.size()):
		if counts[i] > best_val:
			best_val = counts[i]
			best_indices = [i]
		elif counts[i] == best_val:
			best_indices.append(i)
	if best_indices.is_empty():
		return 0
	return best_indices[randi() % best_indices.size()]


func _send_vote_ui_to_queued(title: String, options: Array, duration: float) -> void:
	var counts := _tally_votes()
	for pid in queued_peers:
		if _can_rpc_peer(pid):
			_main.client_show_vote.rpc_id(pid, room_id, title, options, counts, duration)


# ==============================================================================
# GESTION DE JUGADORES (COLA, SALA DE ESPERA, PARTIDA Y SALIDA)
# ==============================================================================

func add_peer(peer_id: int, player_name: String) -> void:
	peer_names[peer_id] = player_name

	if is_lan_room:
		if peer_id in active_peers:
			return
		var inherited_team := 0
		if lan_fill_bots and peer_id != 1:
			var bots := _get_combat_bot_actors()
			if not bots.is_empty():
				inherited_team = bots[0].team_id
				_remove_actor(bots[0])
		if inherited_team == 0:
			inherited_team = _assign_team_for_new_actor()

		active_peers.append(peer_id)
		var is_local := (peer_id == 1)
		var actor := _create_actor(str(peer_id), peer_id, player_name, false, is_local, inherited_team, false)
		_apply_room_modifiers_to_actor(actor)
		if peer_id == 1 and lan_fill_bots:
			_fill_bots_up_to_target(true)
		if peer_id != 1 and _can_rpc_peer(peer_id):
			_main.client_enter_arena.rpc_id(peer_id, room_id, false, mode_id, map_id, mechanic_id, float(mode_def["map_scale"]))
			_sync_full_room_to_peer(peer_id)
		_broadcast_spawn_to_other_peers(actor, peer_id)
		return

	if state == RoomState.QUEUING:
		if peer_id in queued_peers:
			return
		queued_peers.append(peer_id)
		print("[SALA #%d | %s] %s (peer %d) entro a COLA (%d/%d)." % [room_id, mode_def["short"], player_name, peer_id, queued_peers.size(), target_players])
		if _can_rpc_peer(peer_id):
			_main.client_enter_queue.rpc_id(peer_id, room_id, mode_def["name"], queued_peers.size(), target_players)
		for p_id in queued_peers:
			if _can_rpc_peer(p_id):
				_main.client_update_queue_info.rpc_id(p_id, room_id, mode_def["name"], queued_peers.size(), target_players)
		if queued_peers.size() >= target_players:
			_on_queue_complete()

	elif state == RoomState.WARMUP:
		if peer_id in active_peers:
			return
		var inherited_team := 0
		if not bool(mode_def["is_zombies"]):
			var bots := _get_combat_bot_actors()
			if not bots.is_empty():
				inherited_team = bots[0].team_id
				_remove_actor(bots[0])
		if inherited_team == 0:
			inherited_team = _assign_team_for_new_actor()

		active_peers.append(peer_id)
		var actor := _create_actor(str(peer_id), peer_id, player_name, false, false, inherited_team, false)
		_apply_room_modifiers_to_actor(actor)
		print("[SALA #%d] %s (peer %d) entro a SALA DE ESPERA reemplazando bot (%d humanos, %d bots)." % [room_id, player_name, peer_id, active_peers.size(), _get_combat_bot_actors().size()])

		if _can_rpc_peer(peer_id):
			_main.client_enter_arena.rpc_id(peer_id, room_id, true, mode_id, map_id, mechanic_id, float(mode_def["map_scale"]))
			_sync_full_room_to_peer(peer_id)
			if not _current_banner.is_empty():
				_main.client_set_banner.rpc_id(peer_id, _current_banner)
		_broadcast_spawn_to_other_peers(actor, peer_id)


func remove_peer(peer_id: int) -> void:
	peer_names.erase(peer_id)
	_peer_votes.erase(peer_id)

	if peer_id in queued_peers:
		queued_peers.erase(peer_id)
		for p_id in queued_peers:
			if _can_rpc_peer(p_id):
				_main.client_update_queue_info.rpc_id(p_id, room_id, mode_def["name"], queued_peers.size(), target_players)

	if peer_id in active_peers:
		active_peers.erase(peer_id)
		var actor := players_node.get_node_or_null(str(peer_id)) as Player
		if actor:
			_remove_actor(actor)
		if (not is_lan_room) and state == RoomState.WARMUP and not active_peers.is_empty() and not bool(mode_def["is_zombies"]):
			_fill_bots_up_to_target(true)
		elif is_lan_room and lan_fill_bots and state == RoomState.IN_MATCH and not active_peers.is_empty():
			_fill_bots_up_to_target(true)

	if (not is_lan_room) and queued_peers.is_empty() and active_peers.is_empty():
		print("[SALA #%d] Sin jugadores humanos. Destruyendo sala." % room_id)
		room_empty.emit(self)


func _enter_warmup() -> void:
	state = RoomState.WARMUP
	warmup_remaining = warmup_seconds
	_last_banner_sec = -1

	var map_scale := float(mode_def["map_scale"])
	var is_zomb := bool(mode_def["is_zombies"])
	var is_br := bool(mode_def["is_br"])
	arena_node.build_map(map_id, map_scale, is_zomb, is_br)
	arena_node.set_blackout(mechanic_id == "neon_blackout")

	var entering := queued_peers.duplicate()
	queued_peers.clear()

	for peer_id in entering:
		active_peers.append(peer_id)
		var pname := str(peer_names.get(peer_id, "Jugador_%d" % peer_id))
		var team := _assign_team_for_new_actor()
		var actor := _create_actor(str(peer_id), peer_id, pname, false, false, team, false)
		_apply_room_modifiers_to_actor(actor)

	# En Zombis no se agregan bots aliados; en todos los demas modos si se rellena con bots
	if not is_zomb:
		_fill_bots_up_to_target(false)

	print("[SALA #%d | %s] Pasando a WARMUP (%.0fs) | Mapa=%s | Mecanica=%s | %d humanos + %d bots." % [
		room_id, mode_def["short"], warmup_seconds, map_id, mechanic_id, active_peers.size(), _get_combat_bot_actors().size()
	])

	for peer_id in active_peers:
		if _can_rpc_peer(peer_id):
			_main.client_enter_arena.rpc_id(peer_id, room_id, true, mode_id, map_id, mechanic_id, map_scale)
			_sync_full_room_to_peer(peer_id)

	_broadcast_banner("SALA DE ESPERA (%ds)  |  Mapa: %s  •  Mecanica: %s  (Sin dano)" % [
		int(warmup_seconds), GameCatalog.get_map_name(map_id), GameCatalog.get_mechanic_name(mechanic_id)
	])


func _start_match() -> void:
	state = RoomState.IN_MATCH
	_spawn_cursor = 0
	_init_mode_runtime()

	for child in players_node.get_children():
		if child is Player and not child.is_queued_for_deletion():
			var p := child as Player
			var pos := _next_spawn_position()
			p.max_health = Player.MAX_HEALTH
			p.health = Player.MAX_HEALTH
			p.kills = 0
			p.deaths = 0
			p.points = 0
			p.weapon_tier = 0
			p.has_juggernog = false
			p.has_staminup = false
			p.is_bounty = false
			p.current_streak = 0
			p.best_streak = 0
			p.ricochet_kills = 0
			p.is_dead = false
			_apply_room_modifiers_to_actor(p)
			p.teleport_to(pos)
			_broadcast_actor_stats(p)
			if not p.is_bot and _can_rpc_peer(p.owner_peer_id):
				_main.client_teleport.rpc_id(p.owner_peer_id, pos)

	for peer_id in active_peers:
		if _can_rpc_peer(peer_id):
			_main.client_clear_kill_feed.rpc_id(peer_id)

	_start_banner_timer = 3.0
	_broadcast_banner("¡PARTIDA INICIADA! %s  •  %s" % [mode_def["short"], GameCatalog.get_mechanic_name(mechanic_id)])
	print("[SALA #%d | %s] PARTIDA INICIADA (cerrada a nuevos ingresos)." % [room_id, mode_def["short"]])


func _init_mode_runtime() -> void:
	team_scores = {1: 0, 2: 0}
	_lava_state = 0
	_lava_timer = 16.0
	_power_core_active = false
	_power_core_timer = 14.0
	_power_core_pos = Vector3(0, 2.5, 0)
	_active_loot.clear()

	if bool(mode_def["is_br"]):
		storm_radius = arena_node.arena_half_extent * 1.45
		_spawn_br_loot_crates()
		_broadcast_storm_radius()
	else:
		storm_radius = -1.0

	if bool(mode_def["is_zombies"]):
		zombie_wave = 0
		_zombies_to_spawn = 0
		_wave_break_timer = 2.0
	else:
		zombie_wave = 0


# ==============================================================================
# SISTEMAS DINAMICOS EN PARTIDA (MECANICAS, TORMENTA BR Y OLEADAS ZOMBIS)
# ==============================================================================

func _process_active_match_systems(delta: float) -> void:
	# 1. Mecanica: El Suelo Quema
	if mechanic_id == "floor_lava":
		_process_lava_mechanic(delta)

	# 2. Mecanica: Nucleo de Poder
	if mechanic_id == "power_core":
		_process_power_core_mechanic(delta)

	# 3. Modo Battle Royale: Tormenta que se cierra
	if bool(mode_def["is_br"]):
		_process_battle_royale(delta)

	# 4. Modo Zombis (BO2): Oleadas progresivas
	if bool(mode_def["is_zombies"]):
		_process_zombies_waves(delta)

	# 5. Actualizar HUD de modo cada 0.4s
	_mode_hud_timer -= delta
	if _mode_hud_timer <= 0.0:
		_mode_hud_timer = 0.4
		_broadcast_mode_hud()


func _process_lava_mechanic(delta: float) -> void:
	_lava_timer -= delta
	if _lava_state == 0 and _lava_timer <= 0.0:
		_lava_state = 1
		_lava_timer = 4.0
		_broadcast_lava_state(1)
		_broadcast_banner("¡ALERTA! EL SUELO VA A ARDER EN 4s — ¡SUBE A UNA PLATAFORMA!")
		_start_banner_timer = 3.8
	elif _lava_state == 1 and _lava_timer <= 0.0:
		_lava_state = 2
		_lava_timer = 10.0
		_broadcast_lava_state(2)
	elif _lava_state == 2:
		if _lava_timer <= 0.0:
			_lava_state = 0
			_lava_timer = 18.0
			_broadcast_lava_state(0)
		else:
			_lava_tick_timer -= delta
			if _lava_tick_timer <= 0.0:
				_lava_tick_timer = 0.6
				for child in players_node.get_children():
					if child is Player and not child.is_dead and not child.is_zombie and child.global_position.y < 0.35:
						_apply_environmental_damage(child, 12, "La Lava")


func _process_power_core_mechanic(delta: float) -> void:
	if not _power_core_active:
		_power_core_timer -= delta
		if _power_core_timer <= 0.0:
			_power_core_active = true
			_broadcast_power_core(true, _power_core_pos)
			_broadcast_banner("¡NUCLEO DE PODER ACTIVO EN EL CENTRO!")
			_start_banner_timer = 2.5
	else:
		for child in players_node.get_children():
			if child is Player and not child.is_dead and not child.is_zombie:
				if child.global_position.distance_to(_power_core_pos) <= 2.3:
					_grant_power_core_buff(child)
					_power_core_active = false
					_power_core_timer = 18.0
					_broadcast_power_core(false, _power_core_pos)
					break


func _grant_power_core_buff(p: Player) -> void:
	var roll := randi() % 3
	if roll == 0:
		p.max_health = maxi(p.max_health, 160)
		p.health = p.max_health
		_broadcast_actor_stats(p)
		_broadcast_kill_feed(p.player_name, "NUCLEO: ESCUDO +60 HP")
	elif roll == 1:
		p.speed_multiplier = 1.45
		_broadcast_actor_stats(p)
		_broadcast_kill_feed(p.player_name, "NUCLEO: SUPERVELOCIDAD (12s)")
		_expire_buff_later(p, "speed")
	else:
		p.rapid_fire_active = true
		_broadcast_actor_stats(p)
		_broadcast_kill_feed(p.player_name, "NUCLEO: FUEGO RAPIDO (12s)")
		_expire_buff_later(p, "rapid")


func _expire_buff_later(p: Player, kind: String) -> void:
	await get_tree().create_timer(12.0).timeout
	if not is_instance_valid(self) or not is_instance_valid(p):
		return
	if kind == "speed":
		p.speed_multiplier = 1.0
	else:
		p.rapid_fire_active = false
	_broadcast_actor_stats(p)


func _process_battle_royale(delta: float) -> void:
	if storm_radius > 4.5:
		storm_radius = maxf(4.5, storm_radius - delta * 0.45)

	_storm_damage_timer -= delta
	if _storm_damage_timer <= 0.0:
		_storm_damage_timer = 1.0
		_broadcast_storm_radius()
		for child in players_node.get_children():
			if child is Player and not child.is_dead and is_position_outside_storm(child.global_position):
				_apply_environmental_damage(child, 8, "La Tormenta")


func _spawn_br_loot_crates() -> void:
	_active_loot.clear()
	var spots: Array[Vector3] = arena_node.get_loot_spawn_positions()
	for i in range(spots.size()):
		var kind := "weapon" if i % 2 == 0 else "medkit"
		_active_loot.append([_next_loot_id, spots[i], kind])
		_next_loot_id += 1
	_broadcast_loot()


func _process_zombies_waves(delta: float) -> void:
	var alive_humans := _get_alive_humans()
	if alive_humans.is_empty() and not active_peers.is_empty():
		_finish_round("Zombis (Sobrevivieron hasta Oleada %d)" % maxi(1, zombie_wave))
		return

	if _zombies_to_spawn > 0:
		_zombie_spawn_timer -= delta
		if _zombie_spawn_timer <= 0.0:
			_zombie_spawn_timer = maxf(0.45, 1.35 - zombie_wave * 0.08)
			_spawn_one_zombie()
			_zombies_to_spawn -= 1
	elif get_zombie_count() == 0:
		if _wave_break_timer > 0.0:
			_wave_break_timer -= delta
		else:
			_start_next_zombie_wave()


func _start_next_zombie_wave() -> void:
	zombie_wave += 1
	_zombies_to_spawn = 4 + zombie_wave * 3
	_zombie_spawn_timer = 0.5
	_wave_break_timer = 5.0

	# Recompensa por sobrevivir la oleada anterior y revivir companeros caidos
	if zombie_wave > 1:
		for child in players_node.get_children():
			if child is Player and not child.is_zombie and not child.is_queued_for_deletion():
				child.points += 150
				if child.is_dead:
					child.is_dead = false
					child.health = child.max_health
					var pos := _next_spawn_position()
					child.teleport_to(pos)
					if _can_rpc_peer(child.owner_peer_id):
						_main.client_teleport.rpc_id(child.owner_peer_id, pos)
				_broadcast_actor_stats(child)

	_broadcast_banner("¡OLEADA %d! (%d Zombis) — Usa [E] en estaciones para mejorar" % [zombie_wave, _zombies_to_spawn])
	_start_banner_timer = 3.5


func _spawn_one_zombie() -> void:
	var zid := _next_zombie_id
	_next_zombie_id += 1
	var is_brute := (zombie_wave >= 3 and zid % 5 == 0)
	var z_name := "ZOMBI BRUTO" if is_brute else "Zombi"
	var z := _create_actor("zmb_%d" % zid, 1, z_name, true, false, 99, true)
	var base_hp := 50 + zombie_wave * 22
	z.max_health = int(base_hp * 2.1) if is_brute else base_hp
	z.health = z.max_health
	z.zombie_speed = minf(7.4, 3.9 + zombie_wave * 0.28) * (0.82 if is_brute else 1.0)
	z.zombie_damage = (28 if is_brute else 18) + zombie_wave * 2
	z.gravity_scale = 0.42 if mechanic_id == "lunar_gravity" else 1.0
	if is_brute:
		z.scale = Vector3(1.25, 1.25, 1.25)
	_broadcast_spawn_to_other_peers(z, -1)


# ==============================================================================
# INTERACCION (TECLA E: ESTACIONES ZOMBIS Y BOTIN BATTLE ROYALE)
# ==============================================================================

func handle_peer_interact(peer_id: int) -> void:
	if state != RoomState.IN_MATCH or not (peer_id in active_peers):
		return
	var p := players_node.get_node_or_null(str(peer_id)) as Player
	if p == null or p.is_dead:
		return

	# 1. Estaciones de mejora en Modo Zombis (estilo BO2)
	if bool(mode_def["is_zombies"]):
		for st in arena_node.get_zombie_stations():
			var st_pos: Vector3 = st["pos"]
			if p.global_position.distance_to(st_pos) <= 3.6:
				_try_buy_zombie_station(p, str(st["id"]))
				return

	# 2. Cajas de botin en Battle Royale
	if bool(mode_def["is_br"]):
		for i in range(_active_loot.size()):
			var item: Array = _active_loot[i]
			var l_pos: Vector3 = item[1]
			var kind: String = str(item[2])
			if p.global_position.distance_to(l_pos) <= 3.2:
				if kind == "medkit":
					p.health = p.max_health
					_broadcast_kill_feed(p.player_name, "Botin: Botiquin (+HP)")
				else:
					p.weapon_tier = mini(GameCatalog.WEAPON_TIERS.size() - 1, p.weapon_tier + 1)
					var wname: String = str(GameCatalog.WEAPON_TIERS[p.weapon_tier]["name"])
					_broadcast_kill_feed(p.player_name, "Botin: %s" % wname)
				_active_loot.remove_at(i)
				_broadcast_actor_stats(p)
				_broadcast_loot()
				return


func _try_buy_zombie_station(p: Player, station_id: String) -> void:
	match station_id:
		"weapon":
			var next_tier := p.weapon_tier + 1
			if next_tier >= GameCatalog.WEAPON_TIERS.size():
				return
			var cost := int(GameCatalog.WEAPON_TIERS[next_tier]["cost"])
			if p.points >= cost:
				p.points -= cost
				p.weapon_tier = next_tier
				_broadcast_actor_stats(p)
				_broadcast_kill_feed(p.player_name, "Compro %s" % str(GameCatalog.WEAPON_TIERS[next_tier]["name"]))
		"jugg":
			if not p.has_juggernog and p.points >= 600:
				p.points -= 600
				p.has_juggernog = true
				p.max_health = 180
				p.health = 180
				_broadcast_actor_stats(p)
				_broadcast_kill_feed(p.player_name, "Compro Juggernog (180 HP)")
		"heal":
			if p.health < p.max_health and p.points >= 250:
				p.points -= 250
				p.health = p.max_health
				_broadcast_actor_stats(p)
				_broadcast_kill_feed(p.player_name, "Se curo al 100%")
		"speed":
			if not p.has_staminup and p.points >= 500:
				p.points -= 500
				p.has_staminup = true
				_broadcast_actor_stats(p)
				_broadcast_kill_feed(p.player_name, "Compro Velocidad +25%")


# ==============================================================================
# MOVIMIENTO Y COMBATE AUTORITATIVO (CON REBOTE, EQUIPOS, BR Y ZOMBIS)
# ==============================================================================

func handle_peer_transform(peer_id: int, pos: Vector3, yaw: float, pitch: float, jumps: int) -> void:
	if not (peer_id in active_peers):
		return
	var actor := players_node.get_node_or_null(str(peer_id)) as Player
	if actor == null or actor.is_dead:
		return
	actor.apply_network_transform(pos, yaw, pitch, true)
	actor.jumps_count = maxi(actor.jumps_count, jumps)


func handle_peer_shoot_request(peer_id: int, ray_origin: Vector3, ray_dir: Vector3) -> void:
	if not (peer_id in active_peers):
		return
	var shooter := players_node.get_node_or_null(str(peer_id)) as Player
	if shooter == null or shooter.is_dead:
		return
	if not shooter.can_server_shoot():
		return
	handle_shot(shooter, ray_origin, ray_dir)


func handle_shot(shooter: Player, ray_origin: Vector3, ray_dir: Vector3) -> void:
	if not can_actors_shoot() or shooter == null or shooter.is_dead:
		return

	var head_pos := shooter.head.global_position
	var cur_origin := ray_origin if ray_origin.distance_to(head_pos) <= 2.5 else head_pos
	var cur_dir := ray_dir.normalized()
	if cur_dir.length_squared() < 0.5:
		return

	var max_bounces := 2 if mechanic_id == "ricochet" else 0
	var space_state := arena_node.get_world_3d().direct_space_state
	var laser_color := shooter.get_weapon_laser_color()
	var target_player: Player = null
	var hit_bounces := 0

	for bounce_i in range(max_bounces + 1):
		var ray_end := cur_origin + cur_dir * WEAPON_RANGE
		var query := PhysicsRayQueryParameters3D.create(cur_origin, ray_end)
		query.exclude = [shooter.get_rid()] if bounce_i == 0 else []
		var hit := space_state.intersect_ray(query)

		var hit_pos := ray_end
		var did_hit := false
		var hit_actor := false

		if not hit.is_empty():
			hit_pos = hit.position
			did_hit = true
			if hit.collider is Player:
				hit_actor = true
				var candidate := hit.collider as Player
				if not candidate.is_dead and shooter.is_enemy_of(candidate):
					target_player = candidate
					hit_bounces = bounce_i

		# Primer segmento sale del arma; rebotes salen del punto de rebote
		if bounce_i == 0:
			_broadcast_tracer(shooter.actor_id, Vector3.ZERO, hit_pos, laser_color, did_hit, false)
		else:
			_broadcast_tracer("", cur_origin, hit_pos, laser_color, did_hit, true)

		if (not did_hit) or hit_actor or bounce_i >= max_bounces:
			break

		var normal: Vector3 = hit.normal
		cur_origin = hit_pos + normal * 0.08
		cur_dir = cur_dir.bounce(normal).normalized()

	# En WARMUP los disparos solo son visuales (sin dano)
	if not is_damage_enabled() or target_player == null:
		return

	var dmg := shooter.get_active_weapon_damage()
	target_player.health -= dmg
	var killed := target_player.health <= 0

	# En Zombis, acertar da +10 puntos inmediatamente
	if bool(mode_def["is_zombies"]) and target_player.is_zombie and not shooter.is_zombie:
		shooter.points += 10

	if not shooter.is_bot:
		if is_lan_room and shooter.owner_peer_id == 1:
			_main.apply_local_hit_confirm(killed, target_player.head.global_position, dmg)
		elif _can_rpc_peer(shooter.owner_peer_id):
			_main.client_notify_hit_confirm.rpc_id(shooter.owner_peer_id, killed, target_player.head.global_position, dmg)

	if not target_player.is_bot:
		if is_lan_room and target_player.owner_peer_id == 1:
			_main.apply_local_damaged()
		elif _can_rpc_peer(target_player.owner_peer_id):
			_main.client_notify_damaged.rpc_id(target_player.owner_peer_id)

	if killed:
		_broadcast_elimination_vfx(target_player.global_position + Vector3(0, 1.0, 0), target_player.get_player_color())
		_handle_elimination(shooter, target_player, hit_bounces > 0)
	else:
		_broadcast_actor_stats(target_player)
		if bool(mode_def["is_zombies"]):
			_broadcast_actor_stats(shooter)


func handle_zombie_melee(zombie: Player, target: Player) -> void:
	if not is_damage_enabled() or zombie.is_dead or target.is_dead:
		return
	target.health -= zombie.zombie_damage
	if not target.is_bot:
		if is_lan_room and target.owner_peer_id == 1:
			_main.apply_local_damaged()
		elif _can_rpc_peer(target.owner_peer_id):
			_main.client_notify_damaged.rpc_id(target.owner_peer_id)

	if target.health <= 0:
		target.is_dead = true
		target.deaths += 1
		_broadcast_actor_stats(target)
		_broadcast_kill_feed(zombie.player_name, target.player_name)
	else:
		_broadcast_actor_stats(target)


func _apply_environmental_damage(target: Player, dmg: int, source_name: String) -> void:
	target.health -= dmg
	if not target.is_bot:
		if is_lan_room and target.owner_peer_id == 1:
			_main.apply_local_damaged()
		elif _can_rpc_peer(target.owner_peer_id):
			_main.client_notify_damaged.rpc_id(target.owner_peer_id)

	if target.health <= 0:
		target.is_dead = true
		target.deaths += 1
		target.current_streak = 0
		target.is_bounty = false
		_broadcast_actor_stats(target)
		_broadcast_kill_feed(source_name, target.player_name)
		if bool(mode_def["is_br"]):
			_check_battle_royale_victory()
		elif not bool(mode_def["is_zombies"]):
			_schedule_respawn(target)
	else:
		_broadcast_actor_stats(target)


func _handle_elimination(killer: Player, victim: Player, was_ricochet: bool) -> void:
	victim.is_dead = true
	victim.deaths += 1
	victim.current_streak = 0
	var victim_was_bounty := victim.is_bounty
	victim.is_bounty = false

	# Zombi eliminado
	if victim.is_zombie:
		killer.kills += 1
		killer.points += 100
		_broadcast_actor_stats(killer)
		_remove_actor(victim)
		return

	var bonus_points := 1
	var suffix := ""
	if was_ricochet:
		bonus_points += 1
		killer.ricochet_kills += 1
		suffix += " [REBOTE +2]"
	if victim_was_bounty:
		bonus_points += 1
		suffix += " [BUSCADO +2]"

	killer.kills += bonus_points
	killer.current_streak += 1
	killer.best_streak = maxi(killer.best_streak, killer.current_streak)
	if mechanic_id == "bounty_dash" and killer.current_streak >= 3:
		killer.is_bounty = true

	_broadcast_actor_stats(killer)
	_broadcast_actor_stats(victim)
	_broadcast_kill_feed(killer.player_name, victim.player_name + suffix)

	# Verificar condiciones de victoria segun modo
	if bool(mode_def["is_br"]):
		_check_battle_royale_victory()
		return

	if mode_id == "team_battle" and killer.team_id in [1, 2]:
		team_scores[killer.team_id] = int(team_scores[killer.team_id]) + bonus_points
		if int(team_scores[killer.team_id]) >= int(mode_def["win_kills"]):
			var team_name := "Escuadra Azul" if killer.team_id == 1 else "Escuadra Roja"
			_finish_round(team_name)
			return
	elif mode_id == "ffa" and (not is_lan_room or lan_fill_bots) and killer.kills >= int(mode_def["win_kills"]):
		_finish_round(killer.player_name)
		return

	_schedule_respawn(victim)


func _check_battle_royale_victory() -> void:
	var alive: Array[Player] = []
	var alive_teams: Dictionary = {}
	for child in players_node.get_children():
		if child is Player and not child.is_dead and not child.is_zombie and not child.is_queued_for_deletion():
			alive.append(child)
			if child.team_id > 0:
				alive_teams[child.team_id] = true

	if bool(mode_def["is_teams"]):
		if alive_teams.size() <= 1:
			var win_txt := "Empate"
			if alive_teams.size() == 1:
				var tid: int = alive_teams.keys()[0]
				var label := "Duo" if int(mode_def["team_size"]) == 2 else "Escuadra"
				win_txt = "%s #%d" % [label, tid]
			_finish_round(win_txt)
	else:
		if alive.size() <= 1:
			var win_name := alive[0].player_name if alive.size() == 1 else "Nadie"
			_finish_round(win_name)


func _finish_round(winner_name: String) -> void:
	if state != RoomState.IN_MATCH:
		return
	state = RoomState.ROUND_OVER
	_broadcast_banner("")

	var board := _build_final_scoreboard()
	var awards := _build_awards()
	for peer_id in active_peers:
		if is_lan_room and peer_id == 1:
			_main.client_show_match_over(winner_name, room_id, board, awards)
		elif _can_rpc_peer(peer_id):
			_main.client_show_match_over.rpc_id(peer_id, winner_name, room_id, board, awards)

	print("[SALA #%d | %s] Partida terminada. Ganador: %s." % [room_id, mode_def["short"], winner_name])


func _build_final_scoreboard() -> Array:
	var actors: Array[Player] = []
	for child in players_node.get_children():
		if child is Player and not child.is_zombie and not child.is_queued_for_deletion():
			actors.append(child)
	actors.sort_custom(func(a: Player, b: Player) -> bool:
		if a.kills != b.kills:
			return a.kills > b.kills
		return a.deaths < b.deaths
	)
	var rows: Array = []
	for p in actors:
		rows.append([p.player_name, p.kills, p.deaths])
	return rows


func _build_awards() -> Array[String]:
	var actors: Array[Player] = []
	for child in players_node.get_children():
		if child is Player and not child.is_zombie and not child.is_queued_for_deletion():
			actors.append(child)
	if actors.is_empty():
		return []

	var awards: Array[String] = []
	var best_streak_p: Player = actors[0]
	var most_jumps_p: Player = actors[0]
	var best_ricochet_p: Player = null
	for p in actors:
		if p.best_streak > best_streak_p.best_streak:
			best_streak_p = p
		if p.jumps_count > most_jumps_p.jumps_count:
			most_jumps_p = p
		if p.ricochet_kills > 0 and (best_ricochet_p == null or p.ricochet_kills > best_ricochet_p.ricochet_kills):
			best_ricochet_p = p

	if best_streak_p.best_streak >= 2:
		awards.append("Imparable: %s (racha de %d)" % [best_streak_p.player_name, best_streak_p.best_streak])
	if most_jumps_p.jumps_count >= 3:
		awards.append("Rey del Aire: %s (%d saltos)" % [most_jumps_p.player_name, most_jumps_p.jumps_count])
	if best_ricochet_p != null:
		awards.append("Maestro del Rebote: %s (%d bajas)" % [best_ricochet_p.player_name, best_ricochet_p.ricochet_kills])
	if bool(mode_def["is_zombies"]):
		awards.append("Oleada alcanzada: %d" % maxi(1, zombie_wave))
	return awards


func _schedule_respawn(target: Player) -> void:
	await get_tree().create_timer(RESPAWN_TIME).timeout
	if not is_instance_valid(self) or not is_instance_valid(target):
		return
	if state != RoomState.IN_MATCH:
		return

	var new_pos := _next_spawn_position()
	target.health = target.max_health
	target.is_dead = false
	target.teleport_to(new_pos)
	_broadcast_actor_stats(target)
	if not target.is_bot:
		if is_lan_room and target.owner_peer_id == 1:
			pass
		elif _can_rpc_peer(target.owner_peer_id):
			_main.client_teleport.rpc_id(target.owner_peer_id, new_pos)


# ==============================================================================
# UTILIDADES INTERNAS DE ACTORES Y SINCRONIZACION DE SALA
# ==============================================================================

func _apply_room_modifiers_to_actor(p: Player) -> void:
	p.gravity_scale = 0.42 if mechanic_id == "lunar_gravity" else 1.0
	p.dash_enabled = (mechanic_id == "bounty_dash")
	p.use_weapon_tiers = bool(mode_def["is_zombies"]) or bool(mode_def["is_br"])
	p.speed_multiplier = 1.0
	p.rapid_fire_active = false


func _assign_team_for_new_actor() -> int:
	if not bool(mode_def["is_teams"]):
		return 0
	var team_size := int(mode_def["team_size"])
	var num_teams := maxi(2, target_players / maxi(1, team_size))
	var counts: Dictionary = {}
	for t in range(1, num_teams + 1):
		counts[t] = 0
	for child in players_node.get_children():
		if child is Player and not child.is_zombie and not child.is_queued_for_deletion():
			if counts.has(child.team_id):
				counts[child.team_id] += 1
	var best_t := 1
	var min_c := 999
	for t in range(1, num_teams + 1):
		if int(counts[t]) < min_c:
			min_c = int(counts[t])
			best_t = t
	return best_t


func _create_actor(p_actor_id: String, p_owner_peer: int, p_name: String, p_is_bot: bool, p_is_local: bool, p_team: int, p_is_zombie: bool) -> Player:
	var actor: Player = PLAYER_SCENE.instantiate()
	var pos := _next_spawn_position()
	var c_idx := _next_color_index
	_next_color_index += 1
	actor.configure_actor(p_actor_id, p_owner_peer, p_name, c_idx, pos, p_is_bot, p_is_local, true, self, p_team, p_is_zombie)
	players_node.add_child(actor)
	return actor


func _fill_bots_up_to_target(broadcast_new := true) -> void:
	var bots := _get_combat_bot_actors()
	var needed := maxi(0, target_players - active_peers.size() - bots.size())
	for _i in range(needed):
		var bot_idx := _next_bot_id
		_next_bot_id += 1
		var b_name := BOT_NAMES[(bot_idx - 1) % BOT_NAMES.size()]
		var team := _assign_team_for_new_actor()
		var bot := _create_actor("bot_%d" % bot_idx, 1, b_name, true, false, team, false)
		_apply_room_modifiers_to_actor(bot)
		if broadcast_new:
			_broadcast_spawn_to_other_peers(bot, -1)


func _tick_snapshots(delta: float) -> void:
	if active_peers.is_empty():
		return
	_snapshot_timer -= delta
	if _snapshot_timer > 0.0:
		return
	_snapshot_timer = SNAPSHOT_INTERVAL

	var snapshot: Array = []
	for child in players_node.get_children():
		if child is Player and not child.is_queued_for_deletion():
			var p := child as Player
			snapshot.append([p.actor_id, p.global_position, p.rotation.y, p.head_pitch])
	if snapshot.is_empty():
		return

	for peer_id in active_peers:
		if is_lan_room and peer_id == 1:
			continue
		if _can_rpc_peer(peer_id):
			_main.client_receive_snapshot.rpc_id(peer_id, snapshot)


func _pack_actor_stats(p: Player) -> Dictionary:
	return {
		"hp": p.health,
		"max_hp": p.max_health,
		"kills": p.kills,
		"deaths": p.deaths,
		"dead": p.is_dead,
		"pts": p.points,
		"tier": p.weapon_tier,
		"bounty": p.is_bounty,
		"grav": p.gravity_scale,
		"spd": p.speed_multiplier,
		"dash": p.dash_enabled,
		"rapid": p.rapid_fire_active,
		"stamin": p.has_staminup,
		"tiers_on": p.use_weapon_tiers,
	}


func _sync_full_room_to_peer(peer_id: int) -> void:
	if not _can_rpc_peer(peer_id):
		return
	for child in players_node.get_children():
		if child is Player and not child.is_queued_for_deletion():
			var p := child as Player
			_main.client_spawn_actor.rpc_id(
				peer_id, p.actor_id, p.owner_peer_id, p.player_name, p.color_index,
				p.global_position, p.is_bot, p.team_id, p.is_zombie, _pack_actor_stats(p)
			)
	if not _active_loot.is_empty():
		_main.client_sync_loot.rpc_id(peer_id, _active_loot)
	if storm_radius > 0.0:
		_main.client_update_storm.rpc_id(peer_id, storm_radius)


func _broadcast_spawn_to_other_peers(actor: Player, exclude_peer_id: int) -> void:
	var stats := _pack_actor_stats(actor)
	for peer_id in active_peers:
		if peer_id == exclude_peer_id or (is_lan_room and peer_id == 1):
			continue
		if _can_rpc_peer(peer_id):
			_main.client_spawn_actor.rpc_id(
				peer_id, actor.actor_id, actor.owner_peer_id, actor.player_name, actor.color_index,
				actor.global_position, actor.is_bot, actor.team_id, actor.is_zombie, stats
			)


func _remove_actor(actor: Player) -> void:
	var aid := actor.actor_id
	actor.queue_free()
	for peer_id in active_peers:
		if is_lan_room and peer_id == 1:
			continue
		if _can_rpc_peer(peer_id):
			_main.client_remove_actor.rpc_id(peer_id, aid)


func _broadcast_actor_stats(actor: Player) -> void:
	var stats := _pack_actor_stats(actor)
	for peer_id in active_peers:
		if is_lan_room and peer_id == 1:
			continue
		if _can_rpc_peer(peer_id):
			_main.client_update_actor_stats.rpc_id(peer_id, actor.actor_id, stats)


func _broadcast_tracer(shooter_id: String, from_override: Vector3, hit_pos: Vector3, color: Color, did_hit: bool, use_override: bool) -> void:
	for peer_id in active_peers:
		if is_lan_room and peer_id == 1:
			_main.spawn_local_tracer(shooter_id, from_override, hit_pos, color, did_hit, use_override)
		elif _can_rpc_peer(peer_id):
			_main.client_spawn_tracer.rpc_id(peer_id, shooter_id, from_override, hit_pos, color, did_hit, use_override)


func _broadcast_elimination_vfx(pos: Vector3, color: Color) -> void:
	for peer_id in active_peers:
		if is_lan_room and peer_id == 1:
			_main.spawn_local_elim_vfx(pos, color)
		elif _can_rpc_peer(peer_id):
			_main.client_spawn_elim_vfx.rpc_id(peer_id, pos, color)


func _broadcast_kill_feed(killer_name: String, victim_name: String) -> void:
	for peer_id in active_peers:
		if is_lan_room and peer_id == 1:
			_main.append_local_kill_feed(killer_name, victim_name)
		elif _can_rpc_peer(peer_id):
			_main.client_add_kill_feed.rpc_id(peer_id, killer_name, victim_name)


func _broadcast_banner(text: String) -> void:
	_current_banner = text
	for peer_id in active_peers:
		if is_lan_room and peer_id == 1:
			_main.apply_local_banner(text)
		elif _can_rpc_peer(peer_id):
			_main.client_set_banner.rpc_id(peer_id, text)


func _broadcast_lava_state(lava_s: int) -> void:
	arena_node.set_lava_state(lava_s)
	for peer_id in active_peers:
		if is_lan_room and peer_id == 1:
			continue
		if _can_rpc_peer(peer_id):
			_main.client_set_lava_state.rpc_id(peer_id, lava_s)


func _broadcast_power_core(active: bool, pos: Vector3) -> void:
	arena_node.set_power_core_active(active, pos)
	for peer_id in active_peers:
		if is_lan_room and peer_id == 1:
			continue
		if _can_rpc_peer(peer_id):
			_main.client_set_power_core.rpc_id(peer_id, active, pos)


func _broadcast_storm_radius() -> void:
	arena_node.update_storm_ring(storm_radius)
	for peer_id in active_peers:
		if is_lan_room and peer_id == 1:
			continue
		if _can_rpc_peer(peer_id):
			_main.client_update_storm.rpc_id(peer_id, storm_radius)


func _broadcast_loot() -> void:
	arena_node.sync_loot_visuals(_active_loot)
	for peer_id in active_peers:
		if is_lan_room and peer_id == 1:
			continue
		if _can_rpc_peer(peer_id):
			_main.client_sync_loot.rpc_id(peer_id, _active_loot)


func _broadcast_mode_hud() -> void:
	var txt := ""
	if mode_id == "team_battle":
		txt = "AZUL %d  —  %d ROJO  (Meta: %d)" % [int(team_scores[1]), int(team_scores[2]), int(mode_def["win_kills"])]
	elif bool(mode_def["is_br"]):
		var alive_c := 0
		for child in players_node.get_children():
			if child is Player and not child.is_dead and not child.is_zombie and not child.is_queued_for_deletion():
				alive_c += 1
		txt = "Vivos: %d/%d  |  Tormenta: %dm  |  [E] Botin" % [alive_c, target_players, int(storm_radius)]
	elif bool(mode_def["is_zombies"]):
		txt = "Oleada %d  |  Zombis restantes: %d  |  [E] Estaciones" % [maxi(1, zombie_wave), get_zombie_count() + _zombies_to_spawn]
	else:
		txt = "Meta: %d bajas" % int(mode_def["win_kills"])

	for peer_id in active_peers:
		if is_lan_room and peer_id == 1:
			_main.apply_local_mode_hud(txt)
		elif _can_rpc_peer(peer_id):
			_main.client_set_mode_hud.rpc_id(peer_id, txt)


func _can_rpc_peer(peer_id: int) -> bool:
	return multiplayer.multiplayer_peer != null and (peer_id in multiplayer.get_peers())


func _get_combat_bot_actors() -> Array[Player]:
	var list: Array[Player] = []
	for child in players_node.get_children():
		if child is Player and child.is_bot and not child.is_zombie and not child.is_queued_for_deletion():
			list.append(child)
	return list


func _get_zombie_actors() -> Array[Player]:
	var list: Array[Player] = []
	for child in players_node.get_children():
		if child is Player and child.is_zombie and not child.is_dead and not child.is_queued_for_deletion():
			list.append(child)
	return list


func _get_alive_humans() -> Array[Player]:
	var list: Array[Player] = []
	for child in players_node.get_children():
		if child is Player and not child.is_bot and not child.is_zombie and not child.is_dead and not child.is_queued_for_deletion():
			list.append(child)
	return list


func _next_spawn_position() -> Vector3:
	var points: Array[Vector3] = arena_node.get_spawn_positions()
	var pos := points[_spawn_cursor % points.size()]
	_spawn_cursor += 1
	return pos
