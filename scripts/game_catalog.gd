extends RefCounted
class_name GameCatalog
## Catalogo central de Modos de Juego, Mapas tematicos, Mecanicas especiales y Armas.

const VOTE_TRIGGER_CHANCE := 0.25 # 25% probabilidad de votacion especial; 75% aleatorio directo
const VOTE_COMBO_SECONDS := 10.0
const VOTE_STEP_SECONDS := 8.0

# --- MODOS DE JUEGO ---
const MODES: Dictionary = {
	"ffa": {
		"id": "ffa",
		"name": "Arena Clasica (Todos vs Todos)",
		"short": "Todos vs Todos",
		"target_players": 6,
		"team_size": 1,
		"is_br": false,
		"is_teams": false,
		"is_zombies": false,
		"win_kills": 10,
		"map_scale": 1.0,
		"desc": "6 jugadores. Primero en llegar a 10 bajas gana.",
	},
	"team_battle": {
		"id": "team_battle",
		"name": "Batalla de Escuadras (4 vs 4)",
		"short": "Batalla 4v4",
		"target_players": 8,
		"team_size": 4,
		"is_br": false,
		"is_teams": true,
		"is_zombies": false,
		"win_kills": 25,
		"map_scale": 1.15,
		"desc": "Escuadra Azul contra Escuadra Roja. Primera en 25 bajas gana.",
	},
	"br_solo": {
		"id": "br_solo",
		"name": "Battle Royale — Solitario (12)",
		"short": "BR Solitario",
		"target_players": 12,
		"team_size": 1,
		"is_br": true,
		"is_teams": false,
		"is_zombies": false,
		"win_kills": 999,
		"map_scale": 1.65,
		"desc": "12 jugadores, 1 sola vida y tormenta que se cierra. Ultimo en pie gana.",
	},
	"br_duo": {
		"id": "br_duo",
		"name": "Battle Royale — Duos (12)",
		"short": "BR Duos",
		"target_players": 12,
		"team_size": 2,
		"is_br": true,
		"is_teams": true,
		"is_zombies": false,
		"win_kills": 999,
		"map_scale": 1.65,
		"desc": "6 duos (12 jugadores) sobreviviendo a la tormenta. Ultimo duo gana.",
	},
	"br_squad": {
		"id": "br_squad",
		"name": "Battle Royale — Escuadras (12)",
		"short": "BR Escuadras",
		"target_players": 12,
		"team_size": 4,
		"is_br": true,
		"is_teams": true,
		"is_zombies": false,
		"win_kills": 999,
		"map_scale": 1.65,
		"desc": "3 escuadras de 4 jugadores luchando hasta el ultimo sobreviviente.",
	},
	"zombies": {
		"id": "zombies",
		"name": "Oleadas de Zombis (Cooperativo)",
		"short": "Zombis BO2",
		"target_players": 4,
		"team_size": 4,
		"is_br": false,
		"is_teams": false,
		"is_zombies": true,
		"win_kills": 999,
		"map_scale": 1.15,
		"desc": "1-4 jugadores contra oleadas crecientes. Gana puntos y mejora arma, vida y velocidad.",
	},
}

const MODE_ORDER: Array[String] = [
	"ffa",
	"team_battle",
	"br_solo",
	"br_duo",
	"br_squad",
	"zombies",
]

# --- MAPAS TEMATICOS 3D ---
const MAPS: Dictionary = {
	"glitch_arena": {
		"id": "glitch_arena",
		"name": "Simulacion Rota (Glitch)",
		"desc": "Arena ciber-neon con torre central y plataformas flotantes.",
	},
	"giant_desk": {
		"id": "giant_desk",
		"name": "Escritorio Gigante (Juguetes)",
		"desc": "Combate a escala miniatura entre libros, tazas y teclas gigantes.",
	},
	"alchemy_sanctum": {
		"id": "alchemy_sanctum",
		"name": "Santuario Alquimico",
		"desc": "Templo arcano con pilares de runas y altar elevado.",
	},
	"cyber_stadium": {
		"id": "cyber_stadium",
		"name": "Estadio Futurista",
		"desc": "Cancha deportiva brillante con rampas simetricas y graderias.",
	},
}

const MAP_IDS: Array[String] = [
	"glitch_arena",
	"giant_desk",
	"alchemy_sanctum",
	"cyber_stadium",
]

# --- MECANICAS ESPECIALES (INCLUYENDO "SIN MECANICA") ---
const MECHANICS: Dictionary = {
	"none": {
		"id": "none",
		"name": "Sin Mecanica (Clasico)",
		"desc": "Reglas puras sin modificadores especiales.",
	},
	"ricochet": {
		"id": "ricochet",
		"name": "Rebote Letal",
		"desc": "Los rayos rebotan hasta 2 veces en paredes. Baja de rebote = +2 pts.",
	},
	"lunar_gravity": {
		"id": "lunar_gravity",
		"name": "Gravedad Lunar",
		"desc": "Gravedad reducida y saltos gigantes para duelos aereos.",
	},
	"neon_blackout": {
		"id": "neon_blackout",
		"name": "Apagon Neon",
		"desc": "Oscuridad total: solo brillan visores, bordes y disparos.",
	},
	"floor_lava": {
		"id": "floor_lava",
		"name": "El Suelo Quema",
		"desc": "Cada 20s el suelo arde durante 10s: sube a plataformas para sobrevivir.",
	},
	"bounty_dash": {
		"id": "bounty_dash",
		"name": "Caza & Dash",
		"desc": "Activa Dash con Shift. Racha de 3 = Buscado (velocidad extra, vale +2 pts).",
	},
	"power_core": {
		"id": "power_core",
		"name": "Nucleo de Poder",
		"desc": "Cada 18s aparece un nucleo central con escudo, supervelocidad o fuego rapido.",
	},
}

const MECHANIC_IDS: Array[String] = [
	"none",
	"ricochet",
	"lunar_gravity",
	"neon_blackout",
	"floor_lava",
	"bounty_dash",
	"power_core",
]

# --- TIERS DE ARMA (USADOS EN ZOMBIS Y BOTIN BATTLE ROYALE) ---
const WEAPON_TIERS: Array[Dictionary] = [
	{"name": "Pistola Inicial", "damage": 22, "cooldown": 0.34, "cost": 0, "color": Color(0.75, 0.88, 1.0)},
	{"name": "Subfusil Plasma", "damage": 24, "cooldown": 0.14, "cost": 400, "color": Color(0.25, 0.92, 1.0)},
	{"name": "Rifle Pesado", "damage": 42, "cooldown": 0.18, "cost": 900, "color": Color(1.0, 0.72, 0.2)},
	{"name": "Rayo Cuantico (PaP)", "damage": 72, "cooldown": 0.15, "cost": 1600, "color": Color(1.0, 0.25, 0.9)},
]


static func get_mode(mode_id: String) -> Dictionary:
	return MODES.get(mode_id, MODES["ffa"])


static func get_map_name(map_id: String) -> String:
	return str(MAPS.get(map_id, MAPS["glitch_arena"])["name"])


static func get_mechanic_name(mech_id: String) -> String:
	return str(MECHANICS.get(mech_id, MECHANICS["none"])["name"])


static func random_map_id() -> String:
	return MAP_IDS[randi() % MAP_IDS.size()]


static func random_mechanic_id() -> String:
	return MECHANIC_IDS[randi() % MECHANIC_IDS.size()]


static func pick_four_random_combos() -> Array:
	# Genera 4 combinaciones distintas de [map_id, mech_id], asegurando variedad y posibilidad de "none"
	var combos: Array = []
	var seen: Dictionary = {}
	var maps_pool := MAP_IDS.duplicate()
	maps_pool.shuffle()
	var mechs_pool := MECHANIC_IDS.duplicate()
	mechs_pool.shuffle()

	for i in range(4):
		var m_id: String = maps_pool[i % maps_pool.size()]
		var k_id: String = mechs_pool[i % mechs_pool.size()]
		var key := "%s|%s" % [m_id, k_id]
		if not seen.has(key):
			seen[key] = true
			combos.append([m_id, k_id])
	return combos


static func pick_two_random_maps() -> Array[String]:
	var pool := MAP_IDS.duplicate()
	pool.shuffle()
	return [pool[0], pool[1]]


static func pick_three_random_mechanics() -> Array[String]:
	# Incluye siempre posibilidad clara de "Sin Mecanica" junto a 2 mecanicas aleatorias
	var others: Array[String] = []
	for id in MECHANIC_IDS:
		if id != "none":
			others.append(id)
	others.shuffle()
	var result: Array[String] = [others[0], others[1], "none"]
	result.shuffle()
	return result


static func get_team_color(team_id: int) -> Color:
	match team_id:
		1:
			return Color(0.20, 0.62, 1.0) # Azul
		2:
			return Color(0.96, 0.26, 0.28) # Rojo
		3:
			return Color(0.24, 0.88, 0.44) # Verde
		4:
			return Color(0.98, 0.78, 0.18) # Amarillo
		5:
			return Color(0.75, 0.40, 0.98) # Violeta
		6:
			return Color(0.98, 0.45, 0.75) # Rosa
		_:
			return Color(0.25, 0.85, 0.95)
