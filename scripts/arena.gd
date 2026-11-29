extends Node3D
## Constructor de los 4 mapas 3D estilizados (68x68m base, hasta 112x112m en Battle Royale)
## con materiales PBR procedurales (VisualKit), arquitectura con marcos/biseles/pilares/barandillas,
## iluminacion ACES + SSAO + SSIL + niebla volumetrica y compatibilidad total --headless.

var current_map_id: String = "glitch_arena"
var current_scale: float = 1.0
var arena_half_extent: float = 34.0

var _dynamic_root: Node3D = null
var _spawn_points: Array[Vector3] = []
var _jump_pads: Array[Vector3] = []
var _floating_props: Array[Node3D] = []
var _world_env: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var _current_env_preset: Dictionary = {}
var _omni_count: int = 0

var _lava_mesh: MeshInstance3D = null
var _lava_mat: StandardMaterial3D = null
var _storm_mesh: MeshInstance3D = null
var _power_core_node: Node3D = null
var _stations_root: Node3D = null
var _loot_root: Node3D = null
var _station_defs: Array[Dictionary] = []
var _loot_positions: Array[Vector3] = []
var _active_loot_cache: Array = []
var _is_headless := false


func _ready() -> void:
	_is_headless = (DisplayServer.get_name() == "headless")
	_world_env = get_node_or_null("WorldEnvironment")
	_sun_light = get_node_or_null("DirectionalLight3D")

	if not _is_headless and _world_env != null and _world_env.environment != null:
		_world_env.environment = _world_env.environment.duplicate(true)

	for legacy_name in ["Floor", "Walls", "Obstacles", "SpawnPoints"]:
		var legacy := get_node_or_null(legacy_name)
		if legacy:
			legacy.queue_free()

	_dynamic_root = Node3D.new()
	_dynamic_root.name = "DynamicMap"
	add_child(_dynamic_root)

	if not _is_headless:
		VisualKit.prewarm()
		VisualKit.wood("desk_wood", Color(0.46, 0.32, 0.19), Color(0.32, 0.21, 0.11))
		VisualKit.turf("stad_turf", Color(0.14, 0.38, 0.26), Color(0.18, 0.44, 0.30))
		VisualKit.grid_floor("alch_fl", Color(0.27, 0.24, 0.31), Color(0.40, 0.36, 0.48), 3.6, 0.18)

	build_map("glitch_arena", 1.0, false, false)


func _process(delta: float) -> void:
	if _is_headless:
		return
	if is_instance_valid(_power_core_node) and _power_core_node.visible:
		_power_core_node.rotate_y(delta * 2.2)
	for prop in _floating_props:
		if is_instance_valid(prop):
			prop.rotate_y(delta * 0.55)
			prop.rotate_x(delta * 0.25)


func build_map(map_id: String, map_scale: float = 1.0, enable_zombies_stations: bool = false, enable_br_ring: bool = false) -> void:
	current_map_id = map_id
	current_scale = clampf(map_scale, 1.0, 1.75)
	arena_half_extent = 34.0 * current_scale

	if _dynamic_root == null:
		_dynamic_root = Node3D.new()
		_dynamic_root.name = "DynamicMap"
		add_child(_dynamic_root)

	for child in _dynamic_root.get_children():
		_dynamic_root.remove_child(child)
		child.queue_free()

	_spawn_points.clear()
	_jump_pads.clear()
	_floating_props.clear()
	_station_defs.clear()
	_loot_positions.clear()
	_active_loot_cache.clear()
	_omni_count = 0
	_lava_mesh = null
	_storm_mesh = null
	_power_core_node = null
	_stations_root = null
	_loot_root = null

	match map_id:
		"giant_desk":
			_build_giant_desk()
		"alchemy_sanctum":
			_build_alchemy_sanctum()
		"cyber_stadium":
			_build_cyber_stadium()
		_:
			_build_glitch_arena()

	_build_spawn_points()
	_build_invisible_boundaries()
	_build_lava_overlay()
	_build_power_core_visual()

	if enable_br_ring:
		_build_storm_ring()
	if enable_zombies_stations:
		_build_zombie_stations()


func get_spawn_positions() -> Array[Vector3]:
	return _spawn_points if not _spawn_points.is_empty() else [Vector3(0, 1.5, 0)]


func get_jump_pads() -> Array[Vector3]:
	return _jump_pads


func get_zombie_stations() -> Array[Dictionary]:
	return _station_defs


func get_loot_spawn_positions() -> Array[Vector3]:
	return _loot_positions


func get_active_loot() -> Array:
	return _active_loot_cache


func set_blackout(enabled: bool) -> void:
	if _is_headless:
		return
	if enabled:
		if _sun_light:
			_sun_light.light_energy = 0.05
		if _world_env and _world_env.environment:
			var env := _world_env.environment
			env.background_mode = Environment.BG_COLOR
			env.background_color = Color(0.01, 0.012, 0.02)
			env.ambient_light_energy = 0.06
			env.fog_enabled = true
			env.fog_light_color = Color(0.015, 0.018, 0.03)
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = 0.025
			env.volumetric_fog_albedo = Color(0.04, 0.05, 0.08)
			env.glow_intensity = 0.90
	else:
		if not _current_env_preset.is_empty():
			var env_ref: Environment = _world_env.environment if _world_env else null
			VisualKit.configure_environment(env_ref, _sun_light, _current_env_preset)


func set_lava_state(state: int) -> void:
	if _lava_mesh == null or _lava_mat == null:
		return
	if state == 0:
		_lava_mesh.visible = false
	elif state == 1:
		_lava_mesh.visible = true
		_lava_mat.albedo_color = Color(0.98, 0.72, 0.16, 0.36)
		_lava_mat.emission = Color(0.98, 0.68, 0.14)
		_lava_mat.emission_energy_multiplier = 1.4
	else:
		_lava_mesh.visible = true
		_lava_mat.albedo_color = Color(0.98, 0.24, 0.06, 0.76)
		_lava_mat.emission = Color(0.98, 0.28, 0.04)
		_lava_mat.emission_energy_multiplier = 2.8


func set_power_core_active(active: bool, pos: Vector3) -> void:
	if _power_core_node == null:
		return
	_power_core_node.visible = active
	_power_core_node.position = pos


func update_storm_ring(radius: float) -> void:
	if _storm_mesh == null:
		return
	var r := maxf(2.0, radius)
	_storm_mesh.visible = true
	_storm_mesh.scale = Vector3(r, 1.0, r)


func sync_loot_visuals(active_loot: Array) -> void:
	_active_loot_cache = active_loot.duplicate(true)
	if _loot_root == null:
		_loot_root = Node3D.new()
		_loot_root.name = "LootVisuals"
		_dynamic_root.add_child(_loot_root)

	for child in _loot_root.get_children():
		child.queue_free()

	if _is_headless:
		return

	for item in active_loot:
		var pos: Vector3 = item[1]
		var kind: String = str(item[2])
		var col := VisualKit.ACCENT_TEAL if kind == "medkit" else VisualKit.ACCENT_AMBER
		var crate := Node3D.new()
		crate.position = pos
		_loot_root.add_child(crate)

		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.05, 0.72, 1.05)
		body.mesh = bm
		body.material_override = VisualKit.pbr("loot_body", VisualKit.GUNMETAL, 0.42, 0.65)
		crate.add_child(body)

		var band := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(1.10, 0.14, 1.10)
		band.mesh = sm
		band.position = Vector3(0, 0.14, 0)
		band.material_override = VisualKit.emissive("loot_band_" + kind, col, 1.8)
		crate.add_child(band)

		var lbl := Label3D.new()
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.text = "[E / X] Botiquin +HP" if kind == "medkit" else "[E / X] Caja de Arma"
		lbl.font_size = 32
		lbl.outline_size = 10
		lbl.position = Vector3(0, 0.95, 0)
		crate.add_child(lbl)


# ==============================================================================
# MAPA 1: SIMULACION ROTA (INSTALACION DE SERVIDORES ESTERIL Y ARQUITECTURA LIMPIA)
# ==============================================================================

func _build_glitch_arena() -> void:
	_current_env_preset = {
		"sky_top": Color(0.05, 0.08, 0.15),
		"sky_horizon": Color(0.14, 0.22, 0.34),
		"ground_bottom": VisualKit.INK,
		"ground_horizon": Color(0.09, 0.13, 0.20),
		"sky_energy": 0.95,
		"ambient_energy": 0.55,
		"exposure": 1.02,
		"fog_color": Color(0.12, 0.18, 0.28),
		"fog_density": 0.0045,
		"vol_fog_density": 0.018,
		"vol_fog_albedo": Color(0.32, 0.48, 0.65),
		"saturation": 0.95,
		"sun_color": Color(0.86, 0.93, 1.0),
		"sun_energy": 1.12,
		"sun_rot": Vector3(-44.0, -32.0, 0.0),
	}
	var env_ref: Environment = _world_env.environment if _world_env else null
	VisualKit.configure_environment(env_ref, _sun_light, _current_env_preset)

	var s := current_scale
	var mat_floor := VisualKit.grid_floor("glitch_fl", Color(0.14, 0.16, 0.20), Color(0.24, 0.52, 0.56), 4.0, 0.45)
	var mat_concrete := VisualKit.pbr("glitch_conc", VisualKit.CONCRETE, 0.72, 0.06, {"noise_freq": 0.022, "bump": 5.5})
	var mat_gunmetal := VisualKit.pbr("glitch_gun", VisualKit.GUNMETAL, 0.40, 0.65, {"noise_freq": 0.06, "bump": 3.0})
	var mat_graphite := VisualKit.pbr("glitch_grp", VisualKit.GRAPHITE, 0.48, 0.45, {"noise_freq": 0.04, "bump": 4.0})
	var mat_teal_trim := VisualKit.emissive("glitch_teal", VisualKit.ACCENT_TEAL, 1.0)
	var mat_magenta_gem := VisualKit.emissive("glitch_gem", Color(0.88, 0.32, 0.68), 1.9)

	_add_floor_and_perimeter(mat_floor, mat_concrete, mat_gunmetal, mat_teal_trim)

	# Ciudadela central con marco, zocalo, pilastra y gemas giratorias
	_add_structure(Vector3(0, 1.0, 0), Vector3(11.0 * s, 2.0, 11.0 * s), mat_gunmetal, mat_concrete)
	_add_stairs(Vector3(0, 0, -6.5 * s), Vector3(0, 0, -1), 4.2, 2.0, 4.0, mat_concrete)
	_add_stairs(Vector3(0, 0, 6.5 * s), Vector3(0, 0, 1), 4.2, 2.0, 4.0, mat_concrete)
	_add_pillar(Vector3(0, 5.2, 0), 1.5, 6.4, mat_graphite, mat_gunmetal, true)

	# Anillo holografico sutil alrededor de la ciudadela
	if not _is_headless:
		var ring_m := CylinderMesh.new()
		ring_m.top_radius = 8.4 * s
		ring_m.bottom_radius = 8.4 * s
		ring_m.height = 0.06
		ring_m.radial_segments = 36
		_add_visual(ring_m, Vector3(0, 0.04, 0), VisualKit.emissive("glitch_ring", VisualKit.ACCENT_TEAL, 0.7))

	# Gemas flotantes (octaedros giratorios) + iluminacion focal controlada
	_add_floating_gem(Vector3(0, 10.6, 0), 1.25, mat_teal_trim)
	_add_floating_gem(Vector3(-12.0 * s, 9.6, -12.0 * s), 0.9, mat_magenta_gem)
	_add_floating_gem(Vector3(12.0 * s, 9.6, 12.0 * s), 0.9, mat_magenta_gem)
	_add_accent_light(Vector3(0, 7.2, 0), VisualKit.ACCENT_TEAL, 2.4, 24.0)

	# 4 Torres tacticas + coberturas biseladas + trampolines + marcadores de ruta
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var tx: float = 18.0 * sx * s
			var tz: float = 18.0 * sz * s
			_add_structure(Vector3(tx, 2.2, tz), Vector3(7.0, 4.4, 7.0), mat_concrete, mat_gunmetal)
			_add_structure(Vector3(tx - 2.6 * sx, 5.2, tz), Vector3(0.6, 1.5, 5.5), mat_graphite, mat_gunmetal)
			_add_jump_pad(Vector3(tx - 6.0 * sx, 0.12, tz - 2.0 * sz), VisualKit.ACCENT_TEAL)
			_loot_positions.append(Vector3(tx, 5.0, tz))

			_add_structure(Vector3(12.5 * sx * s, 1.4, 6.0 * sz * s), Vector3(5.8, 2.8, 1.4), mat_graphite, mat_gunmetal)
			_add_hazard_band(Vector3(12.5 * sx * s, 0.16, 6.0 * sz * s), Vector3(5.9, 0.24, 1.5))
			_add_structure(Vector3(6.0 * sx * s, 1.4, 14.5 * sz * s), Vector3(1.4, 2.8, 5.8), mat_graphite, mat_gunmetal)
			_add_hazard_band(Vector3(6.0 * sx * s, 0.16, 14.5 * sz * s), Vector3(1.5, 0.24, 5.9))

			# Marcadores de ruta hacia el centro
			var dir_deg := rad_to_deg(atan2(-tx, -tz))
			_add_route_marker(Vector3(tx * 0.55, 0.04, tz * 0.55), dir_deg, VisualKit.ACCENT_TEAL)

	# 4 Puentes aereos con barandillas protectoras
	_add_structure(Vector3(0, 4.2, -18.0 * s), Vector3(30.0 * s, 0.5, 3.2), mat_gunmetal, mat_concrete)
	_add_structure(Vector3(0, 4.2, 18.0 * s), Vector3(30.0 * s, 0.5, 3.2), mat_gunmetal, mat_concrete)
	_add_structure(Vector3(-18.0 * s, 4.2, 0), Vector3(3.2, 0.5, 30.0 * s), mat_gunmetal, mat_concrete)
	_add_structure(Vector3(18.0 * s, 4.2, 0), Vector3(3.2, 0.5, 30.0 * s), mat_gunmetal, mat_concrete)
	_add_railing(Vector3(-14.0 * s, 4.45, -19.5 * s), Vector3(14.0 * s, 4.45, -19.5 * s), mat_graphite)
	_add_railing(Vector3(-14.0 * s, 4.45, 19.5 * s), Vector3(14.0 * s, 4.45, 19.5 * s), mat_graphite)
	_add_railing(Vector3(-19.5 * s, 4.45, -14.0 * s), Vector3(-19.5 * s, 4.45, 14.0 * s), mat_graphite)
	_add_railing(Vector3(19.5 * s, 4.45, -14.0 * s), Vector3(19.5 * s, 4.45, 14.0 * s), mat_graphite)

	# Props ambientales: racks de servidores pegados a los muros (colision segura fuera del anillo) + haces de cables
	var wall_in := arena_half_extent - 2.0
	for off: float in [-14.0 * s, 0.0, 14.0 * s]:
		_add_prop_crate(Vector3(off, 1.5, -wall_in), Vector3(1.8, 3.0, 1.1), mat_graphite, mat_teal_trim, true)
		_add_prop_crate(Vector3(off, 1.5, wall_in), Vector3(1.8, 3.0, 1.1), mat_graphite, mat_teal_trim, true)
	if not _is_headless:
		var cable_m := CylinderMesh.new()
		cable_m.top_radius = 0.09
		cable_m.bottom_radius = 0.09
		cable_m.height = arena_half_extent * 1.4
		_add_visual(cable_m, Vector3(-7.0 * s, 0.08, 0), mat_graphite, Vector3(90, 0, 0))
		_add_visual(cable_m, Vector3(7.0 * s, 0.08, 0), mat_graphite, Vector3(90, 0, 0))

	_add_accent_light(Vector3(-18.0 * s, 6.5, 0), VisualKit.ACCENT_CORAL, 1.8, 20.0)
	_add_accent_light(Vector3(18.0 * s, 6.5, 0), VisualKit.ACCENT_CORAL, 1.8, 20.0)


# ==============================================================================
# MAPA 2: ESCRITORIO GIGANTE (JUGUETES — LUZ CALIDA, MADERA, LAPICES Y TAZA)
# ==============================================================================

func _build_giant_desk() -> void:
	_current_env_preset = {
		"sky_top": Color(0.28, 0.48, 0.74),
		"sky_horizon": Color(0.76, 0.80, 0.84),
		"ground_bottom": Color(0.28, 0.22, 0.16),
		"ground_horizon": Color(0.55, 0.48, 0.40),
		"sky_energy": 1.05,
		"ambient_energy": 0.62,
		"exposure": 1.00,
		"fog_color": Color(0.74, 0.76, 0.78),
		"fog_density": 0.0022,
		"vol_fog_density": 0.010,
		"vol_fog_albedo": Color(0.82, 0.78, 0.72),
		"saturation": 0.92,
		"sun_color": Color(1.0, 0.91, 0.76),
		"sun_energy": 1.32,
		"sun_rot": Vector3(-42.0, -30.0, 0.0),
	}
	var env_ref: Environment = _world_env.environment if _world_env else null
	VisualKit.configure_environment(env_ref, _sun_light, _current_env_preset)

	var s := current_scale
	var mat_wood := VisualKit.wood("desk_wood", Color(0.46, 0.32, 0.19), Color(0.32, 0.21, 0.11))
	var mat_wall := VisualKit.pbr("desk_wall", Color(0.76, 0.74, 0.69), 0.78, 0.04, {"noise_freq": 0.02, "bump": 4.0})
	var mat_pages := VisualKit.pbr("desk_pages", Color(0.88, 0.85, 0.76), 0.84, 0.0, {"noise_freq": 0.05, "bump": 2.5})
	var mat_burgundy := VisualKit.pbr("desk_burg", Color(0.48, 0.16, 0.16), 0.56, 0.06)
	var mat_navy := VisualKit.pbr("desk_navy", Color(0.16, 0.24, 0.42), 0.56, 0.06)
	var mat_forest := VisualKit.pbr("desk_for", Color(0.20, 0.36, 0.24), 0.56, 0.06)
	var mat_mustard := VisualKit.pbr("desk_must", Color(0.78, 0.58, 0.20), 0.45, 0.15)
	var mat_plastic := VisualKit.pbr("desk_plast", Color(0.14, 0.15, 0.18), 0.42, 0.22, {"noise_freq": 0.06, "bump": 2.0})
	var mat_amber_led := VisualKit.emissive("desk_led", VisualKit.ACCENT_AMBER, 1.1)
	var mat_ceramic := VisualKit.pbr("desk_ceram", Color(0.84, 0.82, 0.78), 0.26, 0.08, {"noise_freq": 0.03, "bump": 2.0})
	var mat_screen := VisualKit.pbr("desk_scr", Color(0.12, 0.20, 0.32), 0.2, 0.1, {"emission": Color(0.16, 0.34, 0.55), "emission_energy": 0.75})

	_add_floor_and_perimeter(mat_wood, mat_wall, mat_plastic, mat_amber_led)

	# Pila de libros central con portadas desaturadas y paginas PBR
	_add_book(Vector3(0, 0.75, 0), Vector3(13.0 * s, 1.5, 9.0 * s), mat_navy, mat_pages)
	_add_book(Vector3(-1.2 * s, 2.2, 0.4 * s), Vector3(9.4 * s, 1.4, 6.8 * s), mat_burgundy, mat_pages)
	_add_book(Vector3(0.8 * s, 3.5, -0.4 * s), Vector3(5.6 * s, 1.2, 4.6 * s), mat_forest, mat_pages)
	_add_stairs(Vector3(7.6 * s, 0, 0), Vector3(1, 0, 0), 4.5, 1.5, 3.0, mat_mustard)

	# Monitor gigante al Norte con soporte estilizado
	_add_structure(Vector3(0, 7.0, -27.5 * s), Vector3(32.0 * s, 12.0, 2.0), mat_plastic, _gunmetal_fallback())
	_add_block(Vector3(0, 7.2, -26.4 * s), Vector3(29.5 * s, 10.0, 0.3), mat_screen, false)
	_add_structure(Vector3(0, 1.5, -24.5 * s), Vector3(10.0 * s, 3.0, 5.0), mat_plastic, mat_mustard)

	# Teclado mecanico al Sur con retroiluminacion ambar sutil + cable
	_add_structure(Vector3(0, 0.55, 18.0 * s), Vector3(26.0 * s, 1.1, 9.0 * s), mat_plastic, mat_amber_led)
	for kx in range(-3, 4):
		for kz: int in [-1, 1]:
			_add_block(Vector3(kx * 3.2 * s, 1.75, 18.0 * s + kz * 2.2 * s), Vector3(2.4, 1.1, 2.4), mat_plastic)
	if not _is_headless:
		var cord := CylinderMesh.new()
		cord.top_radius = 0.22
		cord.bottom_radius = 0.22
		cord.height = 14.0
		_add_visual(cord, Vector3(0, 0.22, 26.0 * s), mat_plastic, Vector3(90, 0, 0))

	# Taza de cafe gigante cilindrica (con asa y base) en el Este
	_add_pillar(Vector3(21.0 * s, 3.6, -6.0 * s), 3.9, 7.2, mat_ceramic, mat_mustard, true)
	_add_block(Vector3(25.4 * s, 3.6, -6.0 * s), Vector3(2.0, 4.2, 1.4), mat_ceramic)
	_add_jump_pad(Vector3(15.5 * s, 0.12, -6.0 * s), VisualKit.ACCENT_AMBER)

	# Regla gigante como puente elevado + barandilla
	_add_structure(Vector3(-19.0 * s, 3.2, -4.0 * s), Vector3(5.0, 0.6, 22.0 * s), mat_mustard, mat_plastic)
	_add_railing(Vector3(-21.3 * s, 3.5, -14.0 * s), Vector3(-21.3 * s, 3.5, 6.0 * s), mat_plastic)
	_add_structure(Vector3(-19.0 * s, 1.6, -13.0 * s), Vector3(5.5, 3.2, 4.5), mat_burgundy, mat_pages)
	_add_structure(Vector3(-19.0 * s, 1.6, 5.0 * s), Vector3(5.5, 3.2, 4.5), mat_navy, mat_pages)
	_add_jump_pad(Vector3(-13.5 * s, 0.12, -4.0 * s), VisualKit.ACCENT_TEAL)

	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_add_structure(Vector3(14.0 * sx * s, 1.4, 10.5 * sz * s), Vector3(5.2, 2.8, 2.2), mat_forest if sx > 0 else mat_burgundy, mat_pages)
			_loot_positions.append(Vector3(14.0 * sx * s, 3.3, 10.5 * sz * s))
			_add_jump_pad(Vector3(22.0 * sx * s, 0.12, 22.0 * sz * s), VisualKit.ACCENT_TEAL)

	# Props ambientales de escritorio: lapices hexagonales, borrador, monedas y notas adhesivas
	_add_desk_pencil(Vector3(-11.0 * s, 0.35, -15.0 * s), 25.0, mat_mustard, mat_pages, mat_plastic)
	_add_desk_pencil(Vector3(12.0 * s, 0.35, 2.0 * s), -40.0, mat_burgundy, mat_pages, mat_plastic)
	_add_prop_crate(Vector3(-8.5 * s, 0.45, 9.5 * s), Vector3(2.8, 0.9, 1.6), VisualKit.pbr("eraser", Color(0.84, 0.46, 0.48), 0.85, 0.0), mat_navy, false)
	_add_prop_barrel(Vector3(9.5 * s, 0.16, -15.0 * s), 1.3, 0.32, VisualKit.pbr("coin_g", Color(0.76, 0.62, 0.28), 0.28, 0.85), false)
	_add_prop_barrel(Vector3(11.2 * s, 0.16, -13.8 * s), 1.1, 0.28, VisualKit.pbr("coin_s", Color(0.70, 0.72, 0.75), 0.25, 0.85), false)
	if not _is_headless:
		var wall_n := -arena_half_extent + 0.8
		_add_visual(_box_mesh(Vector3(3.2, 2.8, 0.12)), Vector3(-16.0 * s, 3.5, wall_n), mat_mustard, Vector3(0, 0, 5))
		_add_visual(_box_mesh(Vector3(3.2, 2.8, 0.12)), Vector3(16.0 * s, 3.8, wall_n), VisualKit.pbr("note_teal", VisualKit.ACCENT_TEAL, 0.7, 0.0), Vector3(0, 0, -4))

	_add_accent_light(Vector3(0, 10.0, 0), Color(1.0, 0.90, 0.72), 1.8, 28.0)


# ==============================================================================
# MAPA 3: SANTUARIO ALQUIMICO (ATARDECER VIOLETA, ARENISCA, BASALTO Y BRONCE)
# ==============================================================================

func _build_alchemy_sanctum() -> void:
	_current_env_preset = {
		"sky_top": Color(0.14, 0.10, 0.28),
		"sky_horizon": Color(0.48, 0.30, 0.46),
		"ground_bottom": Color(0.08, 0.06, 0.12),
		"ground_horizon": Color(0.28, 0.18, 0.30),
		"sky_energy": 1.10,
		"ambient_energy": 0.78,
		"exposure": 1.08,
		"fog_color": Color(0.28, 0.20, 0.34),
		"fog_density": 0.0032,
		"vol_fog_density": 0.014,
		"vol_fog_albedo": Color(0.50, 0.38, 0.58),
		"saturation": 0.96,
		"sun_color": Color(0.98, 0.78, 0.62),
		"sun_energy": 1.25,
		"sun_rot": Vector3(-42.0, 35.0, 0.0),
	}
	var env_ref: Environment = _world_env.environment if _world_env else null
	VisualKit.configure_environment(env_ref, _sun_light, _current_env_preset)

	var s := current_scale
	var mat_stone := VisualKit.grid_floor("alch_fl", Color(0.27, 0.24, 0.31), Color(0.40, 0.36, 0.48), 3.6, 0.18)
	var mat_sand := VisualKit.pbr("alch_sand", Color(0.55, 0.48, 0.38), 0.80, 0.04, {"noise_freq": 0.025, "bump": 7.0})
	var mat_basalt := VisualKit.pbr("alch_bas", Color(0.14, 0.13, 0.18), 0.58, 0.25, {"noise_freq": 0.03, "bump": 6.0})
	var mat_bronze := VisualKit.pbr("alch_brz", Color(0.55, 0.38, 0.20), 0.34, 0.82, {"noise_freq": 0.06, "bump": 3.0})
	var mat_rune := VisualKit.emissive("alch_rune", Color(0.22, 0.84, 0.58), 1.3)
	var mat_flame := VisualKit.emissive("alch_flame", VisualKit.ACCENT_AMBER, 2.0)

	_add_floor_and_perimeter(mat_stone, mat_basalt, mat_bronze, mat_rune)

	# Piramide escalonada central con zocalos, runas y cristal flotante
	_add_structure(Vector3(0, 0.75, 0), Vector3(14.0 * s, 1.5, 14.0 * s), mat_basalt, mat_bronze)
	_add_structure(Vector3(0, 1.9, 0), Vector3(9.0 * s, 0.9, 9.0 * s), mat_sand, mat_rune)
	_add_stairs(Vector3(0, 0, -8.5 * s), Vector3(0, 0, -1), 4.6, 1.5, 3.2, mat_sand)
	_add_stairs(Vector3(0, 0, 8.5 * s), Vector3(0, 0, 1), 4.6, 1.5, 3.2, mat_sand)
	_add_stairs(Vector3(-8.5 * s, 0, 0), Vector3(-1, 0, 0), 4.6, 1.5, 3.2, mat_sand)
	_add_stairs(Vector3(8.5 * s, 0, 0), Vector3(1, 0, 0), 4.6, 1.5, 3.2, mat_sand)

	_add_floating_gem(Vector3(0, 7.8, 0), 1.2, mat_rune)
	_add_accent_light(Vector3(0, 6.2, 0), Color(0.24, 0.88, 0.62), 2.5, 24.0)

	# 8 Columnas cilindricas esculpidas con base, capitel y anillo runico + braseros con llama
	for i in range(8):
		var angle := (TAU / 8.0) * i
		var dist := 19.5 * s
		var pos := Vector3(cos(angle) * dist, 4.2, sin(angle) * dist)
		_add_pillar(pos, 1.76, 8.4, mat_basalt, mat_bronze if i % 2 == 0 else mat_rune, true)
		if i % 2 == 0:
			var plat_pos := Vector3(cos(angle) * (dist - 5.2), 1.6, sin(angle) * (dist - 5.2))
			_add_structure(plat_pos, Vector3(5.0, 3.2, 5.0), mat_sand, mat_bronze)
			_add_jump_pad(Vector3(cos(angle) * (dist + 4.5), 0.12, sin(angle) * (dist + 4.5)), VisualKit.ACCENT_TEAL)
			_loot_positions.append(Vector3(plat_pos.x, 3.7, plat_pos.z))

			# Brasero con esfera de fuego y luz calida
			var brazier_pos := Vector3(cos(angle) * (dist - 2.6), 0.65, sin(angle) * (dist - 2.6))
			_add_prop_barrel(brazier_pos, 0.65, 1.3, mat_bronze, false)
			if not _is_headless:
				var f_sp := SphereMesh.new()
				f_sp.radius = 0.42
				f_sp.height = 0.84
				_add_visual(f_sp, brazier_pos + Vector3(0, 0.9, 0), mat_flame)
			_add_accent_light(brazier_pos + Vector3(0, 1.4, 0), VisualKit.ACCENT_AMBER, 2.0, 14.0)

	# Props ambientales: urnas, estandartes en muros y columnas caidas
	var wall_in := arena_half_extent - 2.0
	for sx: float in [-1.0, 1.0]:
		_add_prop_barrel(Vector3(12.0 * sx * s, 0.7, -wall_in), 0.55, 1.4, mat_sand, true)
		_add_prop_barrel(Vector3(12.0 * sx * s, 0.7, wall_in), 0.55, 1.4, mat_sand, true)
		if not _is_headless:
			_add_visual(_box_mesh(Vector3(1.6, 3.6, 0.14)), Vector3(8.0 * sx * s, 4.2, -wall_in + 1.2), VisualKit.pbr("banner_r", Color(0.55, 0.16, 0.22), 0.8, 0.0))
			_add_visual(_box_mesh(Vector3(1.6, 3.6, 0.14)), Vector3(8.0 * sx * s, 4.2, wall_in - 1.2), VisualKit.pbr("banner_r", Color(0.55, 0.16, 0.22), 0.8, 0.0))


# ==============================================================================
# MAPA 4: ESTADIO FUTURISTA (DIA BRILLANTE, CESPED PBR, GRADAS Y REFLECTORES)
# ==============================================================================

func _build_cyber_stadium() -> void:
	_current_env_preset = {
		"sky_top": Color(0.16, 0.44, 0.78),
		"sky_horizon": Color(0.68, 0.82, 0.94),
		"ground_bottom": Color(0.14, 0.22, 0.18),
		"ground_horizon": Color(0.42, 0.56, 0.52),
		"sky_energy": 1.10,
		"ambient_energy": 0.65,
		"exposure": 1.00,
		"fog_color": Color(0.64, 0.78, 0.90),
		"fog_density": 0.0020,
		"vol_fog_density": 0.009,
		"vol_fog_albedo": Color(0.76, 0.86, 0.95),
		"saturation": 0.96,
		"sun_color": Color(1.0, 0.96, 0.88),
		"sun_energy": 1.35,
		"sun_rot": Vector3(-48.0, -25.0, 0.0),
	}
	var env_ref: Environment = _world_env.environment if _world_env else null
	VisualKit.configure_environment(env_ref, _sun_light, _current_env_preset)

	var s := current_scale
	var mat_turf := VisualKit.turf("stad_turf", Color(0.14, 0.38, 0.26), Color(0.18, 0.44, 0.30))
	var mat_concrete := VisualKit.pbr("stad_conc", VisualKit.CONCRETE, 0.76, 0.05, {"noise_freq": 0.025, "bump": 5.0})
	var mat_steel := VisualKit.pbr("stad_stl", VisualKit.GUNMETAL, 0.38, 0.68, {"noise_freq": 0.05, "bump": 3.0})
	var mat_gold := VisualKit.pbr("stad_gold", VisualKit.ACCENT_AMBER, 0.32, 0.55, {"emission": VisualKit.ACCENT_AMBER, "emission_energy": 0.7})
	var mat_blue := VisualKit.pbr("stad_blue", Color(0.20, 0.35, 0.60), 0.44, 0.25)
	var mat_red := VisualKit.pbr("stad_red", Color(0.60, 0.20, 0.20), 0.44, 0.25)
	var mat_white_lamp := VisualKit.emissive("stad_lamp", Color(0.95, 0.97, 1.0), 2.2)

	_add_floor_and_perimeter(mat_turf, mat_concrete, mat_steel, mat_gold)

	# Plataforma central de trofeo + dos escaleras de equipo + Jumbotron giratorio
	_add_structure(Vector3(0, 1.1, 0), Vector3(10.0 * s, 2.2, 10.0 * s), mat_steel, mat_gold)
	_add_stairs(Vector3(-6.2 * s, 0, 0), Vector3(-1, 0, 0), 4.8, 2.2, 3.8, mat_blue)
	_add_stairs(Vector3(6.2 * s, 0, 0), Vector3(1, 0, 0), 4.8, 2.2, 3.8, mat_red)
	_add_floating_gem(Vector3(0, 12.2, 0), 1.6, mat_gold)

	# Bases Azul (-X) y Roja (+X) con porterias y trampolines
	for side: float in [-1.0, 1.0]:
		var team_mat := mat_blue if side < 0 else mat_red
		var pad_col := Color(0.24, 0.58, 0.92) if side < 0 else VisualKit.ACCENT_CORAL
		_add_structure(Vector3(17.5 * side * s, 1.8, 0), Vector3(2.2, 3.6, 12.0 * s), team_mat, mat_steel)
		_add_structure(Vector3(20.0 * side * s, 1.6, -15.0 * s), Vector3(6.5, 3.2, 6.5), mat_concrete, team_mat)
		_add_structure(Vector3(20.0 * side * s, 1.6, 15.0 * s), Vector3(6.5, 3.2, 6.5), mat_concrete, team_mat)
		_add_jump_pad(Vector3(13.5 * side * s, 0.12, -15.0 * s), pad_col)
		_add_jump_pad(Vector3(13.5 * side * s, 0.12, 15.0 * s), pad_col)
		_loot_positions.append(Vector3(20.0 * side * s, 3.7, -15.0 * s))
		_loot_positions.append(Vector3(20.0 * side * s, 3.7, 15.0 * s))

		# Arco de porteria decorativo atras de cada base
		if not _is_headless:
			var gx := 29.0 * side * s
			var mat_goal := VisualKit.pbr("stad_goal", VisualKit.OFFWHITE, 0.34, 0.48)
			var post_m := CylinderMesh.new()
			post_m.top_radius = 0.16
			post_m.bottom_radius = 0.16
			post_m.height = 4.2
			_add_visual(post_m, Vector3(gx, 2.1, -4.5), mat_goal)
			_add_visual(post_m, Vector3(gx, 2.1, 4.5), mat_goal)
			var bar_m := CylinderMesh.new()
			bar_m.top_radius = 0.16
			bar_m.bottom_radius = 0.16
			bar_m.height = 9.2
			_add_visual(bar_m, Vector3(gx, 4.2, 0), mat_goal, Vector3(90, 0, 0))

	# Graderias escalonadas en Norte y Sur + barandillas + vallas publicitarias
	for sz: float in [-1.0, 1.0]:
		_add_structure(Vector3(0, 1.0, 26.5 * sz * s), Vector3(44.0 * s, 2.0, 4.5), mat_concrete, mat_steel)
		_add_structure(Vector3(0, 2.6, 30.0 * sz * s), Vector3(44.0 * s, 2.4, 4.0), mat_concrete, mat_gold)
		_add_railing(Vector3(-21.0 * s, 3.85, 28.2 * sz * s), Vector3(21.0 * s, 3.85, 28.2 * sz * s), mat_steel)

	# 4 Torres de reflectores monumentales con cabezal blanco brillante y OmniLight
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_add_pillar(Vector3(29.0 * sx * s, 6.0, 29.0 * sz * s), 1.6, 12.0, mat_steel, mat_gold, true)
			_add_block(Vector3(29.0 * sx * s, 12.4, 29.0 * sz * s), Vector3(4.2, 0.9, 4.2), mat_white_lamp, false)
			_add_accent_light(Vector3(26.5 * sx * s, 11.5, 26.5 * sz * s), Color(0.96, 0.98, 1.0), 1.6, 26.0)


# ==============================================================================
# CONSTRUCTORES ARQUITECTONICOS, PROPS Y ELEMENTOS COMPARTIDOS
# ==============================================================================

func _gunmetal_fallback() -> Material:
	return VisualKit.pbr("gm_fb", VisualKit.GUNMETAL, 0.42, 0.6)


func _add_floor_and_perimeter(mat_floor: Material, mat_wall: Material, mat_rib: Material, mat_trim: Material) -> void:
	var full := arena_half_extent * 2.0
	_add_block(Vector3(0, -0.5, 0), Vector3(full + 4.0, 1.0, full + 4.0), mat_floor)
	_add_block(Vector3(0, 3.5, -arena_half_extent), Vector3(full + 1.0, 7.0, 1.4), mat_wall)
	_add_block(Vector3(0, 3.5, arena_half_extent), Vector3(full + 1.0, 7.0, 1.4), mat_wall)
	_add_block(Vector3(-arena_half_extent, 3.5, 0), Vector3(1.4, 7.0, full), mat_wall)
	_add_block(Vector3(arena_half_extent, 3.5, 0), Vector3(1.4, 7.0, full), mat_wall)

	if _is_headless:
		return

	# Cornisa superior + contrafuertes cada ~10m para romper el muro plano
	_add_block(Vector3(0, 7.12, -arena_half_extent), Vector3(full + 1.2, 0.24, 1.6), mat_trim, false)
	_add_block(Vector3(0, 7.12, arena_half_extent), Vector3(full + 1.2, 0.24, 1.6), mat_trim, false)
	_add_block(Vector3(-arena_half_extent, 7.12, 0), Vector3(1.6, 0.24, full + 1.2), mat_trim, false)
	_add_block(Vector3(arena_half_extent, 7.12, 0), Vector3(1.6, 0.24, full + 1.2), mat_trim, false)

	var step := 10.0 * current_scale
	for i in range(-2, 3):
		var pos_off := i * step
		_add_visual(_box_mesh(Vector3(0.9, 7.2, 1.9)), Vector3(pos_off, 3.6, -arena_half_extent), mat_rib)
		_add_visual(_box_mesh(Vector3(0.9, 7.2, 1.9)), Vector3(pos_off, 3.6, arena_half_extent), mat_rib)
		_add_visual(_box_mesh(Vector3(1.9, 7.2, 0.9)), Vector3(-arena_half_extent, 3.6, pos_off), mat_rib)
		_add_visual(_box_mesh(Vector3(1.9, 7.2, 0.9)), Vector3(arena_half_extent, 3.6, pos_off), mat_rib)


func _add_structure(pos: Vector3, size: Vector3, body_mat: Material, trim_mat: Material, with_collision := true) -> void:
	_add_block(pos, size, body_mat, with_collision)
	if _is_headless:
		return

	# Tapa superior con bisel
	_add_visual(_box_mesh(Vector3(size.x + 0.24, 0.16, size.z + 0.24)), pos + Vector3(0, size.y * 0.5 + 0.04, 0), trim_mat)
	# Zocalo inferior si apoya en el suelo
	if pos.y - size.y * 0.5 <= 0.08:
		_add_visual(_box_mesh(Vector3(size.x + 0.20, 0.22, size.z + 0.20)), Vector3(pos.x, 0.11, pos.z), trim_mat)
	# 4 aristas verticales en las esquinas
	if size.x >= 1.2 and size.z >= 1.2 and size.y >= 1.0:
		var ox := size.x * 0.5 - 0.02
		var oz := size.z * 0.5 - 0.02
		var rib_mesh := _box_mesh(Vector3(0.16, size.y + 0.02, 0.16))
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				_add_visual(rib_mesh, pos + Vector3(ox * sx, 0, oz * sz), trim_mat)


func _add_pillar(center: Vector3, radius: float, height: float, shaft_mat: Material, trim_mat: Material, with_collision := true) -> void:
	if with_collision:
		var body := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(radius * 1.7, height, radius * 1.7)
		col.shape = shape
		body.add_child(col)
		body.position = center
		_dynamic_root.add_child(body)

	if _is_headless:
		return

	var shaft := CylinderMesh.new()
	shaft.top_radius = radius
	shaft.bottom_radius = radius
	shaft.height = height
	shaft.radial_segments = 20
	_add_visual(shaft, center, shaft_mat)

	var base := CylinderMesh.new()
	base.top_radius = radius * 1.28
	base.bottom_radius = radius * 1.38
	base.height = 0.42
	base.radial_segments = 20
	_add_visual(base, center + Vector3(0, -height * 0.5 + 0.21, 0), trim_mat)

	var cap := CylinderMesh.new()
	cap.top_radius = radius * 1.42
	cap.bottom_radius = radius * 1.22
	cap.height = 0.42
	cap.radial_segments = 20
	_add_visual(cap, center + Vector3(0, height * 0.5 - 0.21, 0), trim_mat)

	var ring := CylinderMesh.new()
	ring.top_radius = radius * 1.12
	ring.bottom_radius = radius * 1.12
	ring.height = 0.24
	ring.radial_segments = 20
	_add_visual(ring, center + Vector3(0, height * 0.15, 0), trim_mat)


func _add_railing(a: Vector3, b: Vector3, mat: Material) -> void:
	var length := a.distance_to(b)
	if length < 0.5:
		return
	var mid := (a + b) * 0.5
	var angle := atan2(b.x - a.x, b.z - a.z)

	# Una caja de colision fina para evitar caidas accidentales en puentes
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.12, 1.0, length)
	col.shape = shape
	body.add_child(col)
	body.position = mid + Vector3(0, 0.5, 0)
	body.rotation.y = angle
	_dynamic_root.add_child(body)

	if _is_headless:
		return

	var post_count := maxi(2, int(round(length / 2.2)) + 1)
	var post_m := CylinderMesh.new()
	post_m.top_radius = 0.05
	post_m.bottom_radius = 0.05
	post_m.height = 1.0
	post_m.radial_segments = 8
	for i in range(post_count):
		var t := float(i) / float(post_count - 1)
		_add_visual(post_m, a.lerp(b, t) + Vector3(0, 0.5, 0), mat)

	var rail_m := CylinderMesh.new()
	rail_m.top_radius = 0.045
	rail_m.bottom_radius = 0.045
	rail_m.height = length
	rail_m.radial_segments = 8
	var rail := _add_visual(rail_m, mid + Vector3(0, 0.98, 0), mat)
	if rail:
		rail.rotation = Vector3(PI * 0.5, angle, 0.0)


func _add_prop_crate(pos: Vector3, size: Vector3, mat_body: Material, mat_frame: Material, with_collision := false) -> void:
	if with_collision:
		_add_structure(pos, size, mat_body, mat_frame, true)
	elif not _is_headless:
		_add_visual(_box_mesh(size), pos, mat_body)
		_add_visual(_box_mesh(Vector3(size.x + 0.08, 0.14, size.z + 0.08)), pos + Vector3(0, size.y * 0.25, 0), mat_frame)


func _add_prop_barrel(pos: Vector3, r: float, h: float, mat: Material, with_collision := false) -> void:
	if with_collision:
		var body := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = r
		shape.height = h
		col.shape = shape
		body.add_child(col)
		body.position = pos
		_dynamic_root.add_child(body)
	if _is_headless:
		return
	var cyl := CylinderMesh.new()
	cyl.top_radius = r
	cyl.bottom_radius = r
	cyl.height = h
	cyl.radial_segments = 16
	_add_visual(cyl, pos, mat)


func _add_route_marker(pos: Vector3, dir_deg: float, color: Color) -> void:
	if _is_headless:
		return
	var mat := VisualKit.emissive("route_mk_" + color.to_html(false), color, 0.8)
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees.y = dir_deg
	_dynamic_root.add_child(holder)

	for sx: float in [-1.0, 1.0]:
		var m := MeshInstance3D.new()
		m.mesh = _box_mesh(Vector3(0.20, 0.04, 1.15))
		m.material_override = mat
		m.position = Vector3(0.32 * sx, 0, 0)
		m.rotation_degrees.y = 32.0 * sx
		holder.add_child(m)


func _add_hazard_band(pos: Vector3, size: Vector3) -> void:
	if _is_headless:
		return
	var mat := VisualKit.hazard_stripes(VisualKit.ACCENT_AMBER, VisualKit.GRAPHITE)
	_add_visual(_box_mesh(size), pos, mat)


func _add_desk_pencil(pos: Vector3, rot_y_deg: float, mat_body: Material, mat_wood: Material, mat_tip: Material) -> void:
	if _is_headless:
		return
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation_degrees = Vector3(0, rot_y_deg, 0)
	_dynamic_root.add_child(holder)

	var body := CylinderMesh.new()
	body.top_radius = 0.34
	body.bottom_radius = 0.34
	body.height = 7.5
	body.radial_segments = 6
	var bm := MeshInstance3D.new()
	bm.mesh = body
	bm.material_override = mat_body
	bm.rotation_degrees.x = 90.0
	holder.add_child(bm)

	var cone := CylinderMesh.new()
	cone.top_radius = 0.03
	cone.bottom_radius = 0.34
	cone.height = 1.2
	cone.radial_segments = 6
	var cm := MeshInstance3D.new()
	cm.mesh = cone
	cm.material_override = mat_wood
	cm.position = Vector3(0, 0, -4.35)
	cm.rotation_degrees.x = -90.0
	holder.add_child(cm)

	var tip := CylinderMesh.new()
	tip.top_radius = 0.01
	tip.bottom_radius = 0.12
	tip.height = 0.36
	tip.radial_segments = 6
	var tm := MeshInstance3D.new()
	tm.mesh = tip
	tm.material_override = mat_tip
	tm.position = Vector3(0, 0, -4.77)
	tm.rotation_degrees.x = -90.0
	holder.add_child(tm)


func _add_stairs(origin: Vector3, dir: Vector3, width: float, total_height: float, total_depth: float, mat: Material) -> void:
	var steps := 4
	var step_h := total_height / float(steps)
	var step_d := total_depth / float(steps)
	var is_x := absf(dir.x) > 0.5
	for i in range(steps):
		var h := step_h * (steps - i)
		var offset := dir * (step_d * (i + 0.5))
		var sz := Vector3(step_d, h, width) if is_x else Vector3(width, h, step_d)
		_add_block(origin + offset + Vector3(0, h * 0.5, 0), sz, mat)


func _add_book(pos: Vector3, size: Vector3, cover_mat: Material, pages_mat: Material) -> void:
	_add_block(pos, size, pages_mat)
	if _is_headless:
		return
	_add_block(pos + Vector3(0, size.y * 0.45, 0), Vector3(size.x + 0.3, size.y * 0.14, size.z + 0.3), cover_mat, false)
	_add_block(pos + Vector3(0, -size.y * 0.45, 0), Vector3(size.x + 0.3, size.y * 0.14, size.z + 0.3), cover_mat, false)
	_add_block(pos + Vector3(-size.x * 0.5, 0, 0), Vector3(0.35, size.y, size.z + 0.3), cover_mat, false)


func _add_jump_pad(pos: Vector3, color: Color) -> void:
	_jump_pads.append(pos)
	if _is_headless:
		return
	var base_mat := VisualKit.pbr("jpad_base", VisualKit.GUNMETAL, 0.35, 0.65)
	var ring_mat := VisualKit.emissive("jpad_" + color.to_html(false), color, 2.2)

	var base_c := CylinderMesh.new()
	base_c.top_radius = 1.25
	base_c.bottom_radius = 1.45
	base_c.height = 0.22
	base_c.radial_segments = 20
	_add_visual(base_c, pos, base_mat)

	var ring_c := CylinderMesh.new()
	ring_c.top_radius = 0.95
	ring_c.bottom_radius = 0.95
	ring_c.height = 0.10
	ring_c.radial_segments = 20
	_add_visual(ring_c, pos + Vector3(0, 0.12, 0), ring_mat)

	var lbl := Label3D.new()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.text = "▲ IMPULSO ▲"
	lbl.font_size = 28
	lbl.modulate = color
	lbl.outline_size = 8
	lbl.position = pos + Vector3(0, 1.1, 0)
	_dynamic_root.add_child(lbl)


func _add_floating_gem(pos: Vector3, radius: float, mat: Material) -> void:
	if _is_headless:
		return
	var m := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = radius
	sp.height = radius * 2.2
	sp.radial_segments = 4
	sp.rings = 2
	m.mesh = sp
	m.material_override = mat
	m.position = pos
	_dynamic_root.add_child(m)
	_floating_props.append(m)


func _add_accent_light(pos: Vector3, color: Color, energy: float, light_range: float) -> void:
	if _is_headless or _omni_count >= 10:
		return
	_omni_count += 1
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.shadow_enabled = false
	l.position = pos
	_dynamic_root.add_child(l)


func _build_spawn_points() -> void:
	var r := arena_half_extent - 5.5
	for i in range(16):
		var angle := (TAU / 16.0) * i
		_spawn_points.append(Vector3(cos(angle) * r, 1.35, sin(angle) * r))


func _build_invisible_boundaries() -> void:
	var h_ext: float = arena_half_extent
	var full: float = h_ext * 2.0
	var boundaries := Node3D.new()
	boundaries.name = "Boundaries"
	_dynamic_root.add_child(boundaries)

	var defs: Array[Dictionary] = [
		{"name": "WallNorth", "pos": Vector3(0.0, 26.5, -h_ext), "size": Vector3(full + 6.0, 55.0, 2.0)},
		{"name": "WallSouth", "pos": Vector3(0.0, 26.5, h_ext), "size": Vector3(full + 6.0, 55.0, 2.0)},
		{"name": "WallWest", "pos": Vector3(-h_ext, 26.5, 0.0), "size": Vector3(2.0, 55.0, full + 6.0)},
		{"name": "WallEast", "pos": Vector3(h_ext, 26.5, 0.0), "size": Vector3(2.0, 55.0, full + 6.0)},
		{"name": "Ceiling", "pos": Vector3(0.0, 53.5, 0.0), "size": Vector3(full + 6.0, 2.0, full + 6.0)},
	]
	for d in defs:
		var body := StaticBody3D.new()
		body.name = str(d["name"])
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = d["size"] as Vector3
		col.shape = shape
		body.add_child(col)
		body.position = d["pos"] as Vector3
		boundaries.add_child(body)


func _build_lava_overlay() -> void:
	_lava_mesh = MeshInstance3D.new()
	var plane := BoxMesh.new()
	plane.size = Vector3(arena_half_extent * 1.96, 0.16, arena_half_extent * 1.96)
	_lava_mesh.mesh = plane
	_lava_mat = StandardMaterial3D.new()
	_lava_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_lava_mat.emission_enabled = true
	_lava_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lava_mesh.material_override = _lava_mat
	_lava_mesh.position = Vector3(0, 0.08, 0)
	_lava_mesh.visible = false
	_dynamic_root.add_child(_lava_mesh)


func _build_power_core_visual() -> void:
	_power_core_node = Node3D.new()
	_power_core_node.name = "PowerCore"
	if not _is_headless:
		var mesh_inst := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.65
		sphere.height = 1.3
		sphere.radial_segments = 16
		sphere.rings = 8
		mesh_inst.mesh = sphere
		mesh_inst.material_override = VisualKit.emissive("power_core", VisualKit.ACCENT_AMBER, 3.0)
		_power_core_node.add_child(mesh_inst)

		var lbl := Label3D.new()
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.text = "★ NUCLEO DE PODER ★"
		lbl.font_size = 38
		lbl.outline_size = 10
		lbl.position = Vector3(0, 1.25, 0)
		_power_core_node.add_child(lbl)

	_power_core_node.visible = false
	_dynamic_root.add_child(_power_core_node)


func _build_storm_ring() -> void:
	_storm_mesh = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 32.0
	cyl.radial_segments = 40
	cyl.cap_top = false
	cyl.cap_bottom = false
	_storm_mesh.mesh = cyl

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.50, 0.22, 0.85, 0.26)
	mat.emission_enabled = true
	mat.emission = Color(0.55, 0.24, 0.90)
	mat.emission_energy_multiplier = 1.6
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_storm_mesh.material_override = mat
	_storm_mesh.position = Vector3(0, 16.0, 0)
	_storm_mesh.scale = Vector3(arena_half_extent * 1.45, 1.0, arena_half_extent * 1.45)
	_dynamic_root.add_child(_storm_mesh)


func _build_zombie_stations() -> void:
	_stations_root = Node3D.new()
	_stations_root.name = "ZombieStations"
	_dynamic_root.add_child(_stations_root)

	var d := arena_half_extent - 7.5
	var defs: Array[Dictionary] = [
		{"id": "weapon", "pos": Vector3(0, 1.4, -d), "label": "[E / X] MEJORAR ARMA\n(400 / 900 / 1600 pts)", "color": VisualKit.ACCENT_AMBER},
		{"id": "jugg", "pos": Vector3(0, 1.4, d), "label": "[E / X] JUGGERNOG +80 HP\n(600 pts)", "color": VisualKit.ACCENT_CORAL},
		{"id": "heal", "pos": Vector3(-d, 1.4, 0), "label": "[E / X] CURACION TOTAL\n(250 pts)", "color": Color(0.24, 0.84, 0.48)},
		{"id": "speed", "pos": Vector3(d, 1.4, 0), "label": "[E / X] VELOCIDAD +25%\n(500 pts)", "color": VisualKit.ACCENT_TEAL},
	]
	_station_defs = defs

	if _is_headless:
		return

	var body_mat := VisualKit.pbr("zst_body", VisualKit.GRAPHITE, 0.40, 0.6)
	for st in defs:
		var pos: Vector3 = st["pos"]
		var col: Color = st["color"]
		var machine := Node3D.new()
		machine.position = pos
		_stations_root.add_child(machine)

		var body := MeshInstance3D.new()
		body.mesh = _box_mesh(Vector3(1.6, 2.8, 1.3))
		body.material_override = body_mat
		machine.add_child(body)

		var screen := MeshInstance3D.new()
		screen.mesh = _box_mesh(Vector3(1.2, 1.0, 1.38))
		screen.position = Vector3(0, 0.45, 0)
		screen.material_override = VisualKit.emissive("zst_scr_" + str(st["id"]), col, 1.8)
		machine.add_child(screen)

		var lbl := Label3D.new()
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.text = str(st["label"])
		lbl.font_size = 36
		lbl.outline_size = 12
		lbl.position = Vector3(0, 2.2, 0)
		machine.add_child(lbl)
		_add_accent_light(pos + Vector3(0, 2.0, 0), col, 1.8, 10.0)


func _add_visual(mesh: Mesh, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, sc: Vector3 = Vector3.ONE) -> MeshInstance3D:
	if _is_headless:
		return null
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation_degrees = rot_deg
	m.scale = sc
	_dynamic_root.add_child(m)
	return m


func _box_mesh(sz: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = sz
	return b


func _add_block(pos: Vector3, size: Vector3, mat: Material, with_collision := true) -> void:
	var root_node: Node3D
	if with_collision:
		var body := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
		root_node = body
	else:
		root_node = Node3D.new()

	if not _is_headless:
		var mesh_inst := MeshInstance3D.new()
		mesh_inst.mesh = _box_mesh(size)
		mesh_inst.material_override = mat
		root_node.add_child(mesh_inst)

	root_node.position = pos
	_dynamic_root.add_child(root_node)
