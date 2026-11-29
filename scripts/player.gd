extends CharacterBody3D
class_name Player
## Jugador 3D en red: soporta Humanos, Bots de combate (FFA/Equipos/BR) y Zombis IA.
## Incluye equipos, niveles de arma, Dash (Shift), Interactuar (E), Bounty y estadisticas.

const MOVE_SPEED := 8.5
const BOT_MOVE_SPEED := 6.2
const JUMP_VELOCITY := 6.8
const GRAVITY := 18.0
const MOUSE_SENSITIVITY := 0.0024
const BASE_FIRE_COOLDOWN := 0.22
const BOT_FIRE_COOLDOWN := 0.60
const DASH_COOLDOWN := 2.5
const DASH_IMPULSE := 16.5
const MAX_HEALTH := 100
const NET_SEND_INTERVAL := 0.04 # 25 Hz

const PLAYER_COLORS: Array[Color] = [
	Color(0.20, 0.78, 0.96),
	Color(0.95, 0.34, 0.34),
	Color(0.28, 0.85, 0.48),
	Color(0.98, 0.76, 0.22),
	Color(0.70, 0.45, 0.98),
	Color(0.98, 0.42, 0.74),
	Color(0.62, 0.92, 0.26),
	Color(0.34, 0.56, 0.98),
]

var actor_id: String = ""
var owner_peer_id: int = 0
var team_id: int = 0
var is_bot: bool = false
var is_zombie: bool = false
var is_local_controlled: bool = false
var is_server_actor: bool = false
var room_ref: Node = null

var net_position: Vector3 = Vector3(0, 1.5, 0)
var net_yaw: float = 0.0
var head_pitch: float = 0.0

var player_name: String = "Jugador":
	set(value):
		player_name = value
		_update_nametag()

var max_health: int = MAX_HEALTH:
	set(value):
		max_health = maxi(20, value)
		_update_nametag()

var health: int = MAX_HEALTH:
	set(value):
		health = clampi(value, 0, max_health)
		_update_nametag()

var kills: int = 0
var deaths: int = 0
var points: int = 0
var weapon_tier: int = 0
var has_juggernog: bool = false
var has_staminup: bool = false

# Modificadores de mecanicas
var gravity_scale: float = 1.0
var speed_multiplier: float = 1.0
var dash_enabled: bool = false
var rapid_fire_active: bool = false
var use_weapon_tiers: bool = false
var zombie_speed: float = 4.6
var zombie_damage: int = 22

var is_bounty: bool = false:
	set(value):
		is_bounty = value
		_apply_player_color()
		_update_nametag()

var is_dead: bool = false:
	set(value):
		is_dead = value
		_apply_alive_state()

var color_index: int = 0:
	set(value):
		color_index = value
		_apply_player_color()

# Premios de fin de partida
var jumps_count: int = 0
var current_streak: int = 0
var best_streak: int = 0
var ricochet_kills: int = 0

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var fp_weapon: Node3D = $Head/Camera3D/FPWeapon
@onready var fp_muzzle: Marker3D = $Head/Camera3D/FPWeapon/Muzzle
@onready var body_visuals: Node3D = $BodyVisuals
@onready var tp_muzzle: Marker3D = $Head/TPWeapon/Muzzle
@onready var tp_weapon: Node3D = $Head/TPWeapon
@onready var nametag: Label3D = $Nametag
@onready var collider: CollisionShape3D = $CollisionShape3D

var _rig: Dictionary = {}
var _fp_rig: Dictionary = {}
var _fp_rig_tier := -1
var _swap_timer := 0.0
var _recoil_roll := 0.0
var _idle_time := 0.0
var _prev_yaw := 0.0
var _yaw_lean := 0.0
var _death_t := -1.0
var _walk_cycle := 0.0
var _prev_visual_pos := Vector3.ZERO
var _muzzle_flash_timer := 0.0
var _cam_shake := 0.0
var _jumppad_cooldown := 0.0

var _fire_timer := 0.0
var _dash_timer := 0.0
var _dash_vel := Vector3.ZERO
var _recoil_offset := 0.0
var _net_send_timer := 0.0
var _last_server_shot_msec := -1000
var _zombie_attack_timer := 0.0

# Estado de IA para Bots
var _bot_waypoint: Vector3 = Vector3.ZERO
var _bot_repath_timer := 0.0
var _bot_strafe_dir := 1.0
var _bot_strafe_timer := 0.0
var _bot_target_scan_timer := 0.0
var _bot_target: Player = null


func configure_actor(
	p_actor_id: String,
	p_owner_peer: int,
	p_name: String,
	p_color_index: int,
	p_pos: Vector3,
	p_is_bot: bool,
	p_is_local: bool,
	p_is_server_actor: bool,
	p_room: Node = null,
	p_team_id: int = 0,
	p_is_zombie: bool = false
) -> void:
	actor_id = p_actor_id
	name = p_actor_id
	owner_peer_id = p_owner_peer
	team_id = p_team_id
	is_bot = p_is_bot
	is_zombie = p_is_zombie
	is_local_controlled = p_is_local
	is_server_actor = p_is_server_actor
	room_ref = p_room
	player_name = p_name
	color_index = p_color_index
	max_health = MAX_HEALTH
	health = MAX_HEALTH
	kills = 0
	deaths = 0
	points = 0
	weapon_tier = 0
	is_bounty = false
	is_dead = false
	net_position = p_pos
	position = p_pos


func _ready() -> void:
	global_position = net_position
	_prev_visual_pos = global_position
	_prev_yaw = rotation.y

	if DisplayServer.get_name() != "headless":
		_rebuild_visuals()
		if is_local_controlled:
			_fp_rig_tier = _visual_tier()
			_fp_rig = PlayerVisuals.build_fp_weapon_rig(fp_weapon, get_weapon_laser_color(), _fp_rig_tier)

	_apply_alive_state()

	if is_local_controlled:
		camera.current = true
		fp_weapon.visible = true
		body_visuals.visible = false
		tp_weapon.visible = false
		nametag.visible = false
	else:
		camera.current = false
		fp_weapon.visible = false
		body_visuals.visible = true
		tp_weapon.visible = not is_zombie
		nametag.visible = true

	if is_bot and is_server_actor and not is_zombie:
		_pick_new_bot_waypoint()

	_update_nametag()


func _visual_tier() -> int:
	return clampi(weapon_tier, 0, 3) if use_weapon_tiers else 1


func _rebuild_visuals() -> void:
	if DisplayServer.get_name() == "headless" or not is_node_ready():
		return
	_rig = PlayerVisuals.build_character_rig(body_visuals, get_player_color(), is_zombie, is_bounty)


func refresh_weapon_accent() -> void:
	if _fp_rig.has("glow_mat"):
		var mat: StandardMaterial3D = _fp_rig["glow_mat"]
		var col := get_weapon_laser_color()
		mat.albedo_color = col
		mat.emission = col
	if _fp_rig.has("flash_light"):
		(_fp_rig["flash_light"] as OmniLight3D).light_color = get_weapon_laser_color()


func add_camera_shake(amount: float) -> void:
	_cam_shake = minf(0.18, _cam_shake + amount)


func is_enemy_of(other: Player) -> bool:
	if other == null or other == self:
		return false
	if is_zombie:
		return not other.is_zombie
	if other.is_zombie:
		return true
	if room_ref != null and bool(room_ref.mode_def.get("is_zombies", false)):
		return false
	if team_id > 0 and other.team_id > 0:
		return team_id != other.team_id
	return true


func get_active_fire_cooldown() -> float:
	var cd := BASE_FIRE_COOLDOWN
	if use_weapon_tiers:
		var tier: Dictionary = GameCatalog.WEAPON_TIERS[clampi(weapon_tier, 0, GameCatalog.WEAPON_TIERS.size() - 1)]
		cd = float(tier["cooldown"])
	if rapid_fire_active:
		cd *= 0.55
	return cd


func get_active_weapon_damage() -> int:
	if use_weapon_tiers:
		var tier: Dictionary = GameCatalog.WEAPON_TIERS[clampi(weapon_tier, 0, GameCatalog.WEAPON_TIERS.size() - 1)]
		return int(tier["damage"])
	return 25


func get_weapon_laser_color() -> Color:
	if use_weapon_tiers:
		var tier: Dictionary = GameCatalog.WEAPON_TIERS[clampi(weapon_tier, 0, GameCatalog.WEAPON_TIERS.size() - 1)]
		return tier["color"]
	if is_bounty:
		return Color(1.0, 0.82, 0.15)
	return get_player_color()


func get_dash_cooldown_left() -> float:
	return maxf(0.0, _dash_timer)


func _unhandled_input(event: InputEvent) -> void:
	if not is_local_controlled or is_dead:
		return
	var main := _get_main()
	if not _is_gameplay_input_allowed(main):
		return

	if event is InputEventMouseMotion:
		var tc: TouchControls = main.get("touch_controls") if main else null
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and (tc == null or not tc.is_touch_active()):
			rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
			head_pitch = clampf(head_pitch - event.relative.y * MOUSE_SENSITIVITY, -1.35, 1.35)
			head.rotation.x = head_pitch
	elif event.is_action_pressed("interact"):
		if main:
			main.request_interact.rpc_id(1)


func _is_gameplay_input_allowed(main: Node) -> bool:
	if main and main.has_method("is_gameplay_input_active"):
		return bool(main.is_gameplay_input_active())
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func _get_aim_assist_factor() -> float:
	if not is_node_ready() or camera == null:
		return 1.0
	var space_state := get_world_3d().direct_space_state
	var ray_origin := camera.global_position
	var ray_end := ray_origin - camera.global_transform.basis.z.normalized() * 55.0
	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end)
	query.exclude = [get_rid()]
	var hit := space_state.intersect_ray(query)
	if not hit.is_empty() and hit.collider is Player:
		var candidate := hit.collider as Player
		if not candidate.is_dead and is_enemy_of(candidate):
			return 0.58
	return 1.0


func _physics_process(delta: float) -> void:
	if _fire_timer > 0.0:
		_fire_timer = maxf(0.0, _fire_timer - delta)
	if _dash_timer > 0.0:
		_dash_timer = maxf(0.0, _dash_timer - delta)
	if _zombie_attack_timer > 0.0:
		_zombie_attack_timer = maxf(0.0, _zombie_attack_timer - delta)
	if _jumppad_cooldown > 0.0:
		_jumppad_cooldown = maxf(0.0, _jumppad_cooldown - delta)

	if _recoil_offset > 0.0:
		_recoil_offset = lerpf(_recoil_offset, 0.0, clampf(16.0 * delta, 0.0, 1.0))

	if _muzzle_flash_timer > 0.0:
		_muzzle_flash_timer = maxf(0.0, _muzzle_flash_timer - delta)
		var show_flash := _muzzle_flash_timer > 0.0
		if _fp_rig.has("flash_mesh"):
			(_fp_rig["flash_mesh"] as MeshInstance3D).visible = show_flash
		if _fp_rig.has("flash_light"):
			(_fp_rig["flash_light"] as OmniLight3D).light_energy = 3.5 if show_flash else 0.0

	if _cam_shake > 0.0:
		_cam_shake = maxf(0.0, _cam_shake - delta * 0.7)
		camera.h_offset = randf_range(-_cam_shake, _cam_shake)
		camera.v_offset = randf_range(-_cam_shake, _cam_shake)
	elif is_local_controlled:
		camera.h_offset = 0.0
		camera.v_offset = 0.0

	if is_zombie and is_server_actor:
		_process_zombie_ai(delta)
	elif is_bot and is_server_actor:
		_process_bot_ai(delta)
	elif is_local_controlled:
		_process_local_player(delta)
	else:
		_process_remote_player(delta)

	if is_server_actor and not is_dead and global_position.y < -15.0 and room_ref != null:
		room_ref.rescue_falling_actor(self)
	elif is_local_controlled and not is_server_actor and not is_dead and global_position.y < -20.0:
		velocity = Vector3.ZERO

	_animate_character_and_weapon(delta)


func _animate_character_and_weapon(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var horiz_move := Vector2(global_position.x - _prev_visual_pos.x, global_position.z - _prev_visual_pos.z).length()
	var speed := horiz_move / maxf(delta, 0.001)
	_prev_visual_pos = global_position
	_idle_time += delta

	if is_local_controlled:
		# Detectar cambio de tier de arma y reproducir animacion de intercambio
		var target_tier := _visual_tier()
		if target_tier != _fp_rig_tier and _swap_timer <= 0.0:
			_swap_timer = 0.45

		var swap_dip := 0.0
		if _swap_timer > 0.0:
			var prev_t := _swap_timer
			_swap_timer = maxf(0.0, _swap_timer - delta)
			if prev_t > 0.225 and _swap_timer <= 0.225:
				_fp_rig_tier = target_tier
				_fp_rig = PlayerVisuals.build_fp_weapon_rig(fp_weapon, get_weapon_laser_color(), _fp_rig_tier)
			swap_dip = sin((_swap_timer / 0.45) * PI) * 0.25

		_recoil_roll = lerpf(_recoil_roll, 0.0, clampf(14.0 * delta, 0.0, 1.0))

		if speed > 0.5 and is_on_floor():
			_walk_cycle += delta * minf(12.0, speed * 1.2)
		var bob_x := cos(_walk_cycle) * 0.014 if speed > 0.5 else 0.0
		var bob_y := absf(sin(_walk_cycle)) * 0.018 if speed > 0.5 else 0.0
		fp_weapon.position = Vector3(0.30 + bob_x, -0.25 - bob_y - swap_dip, -0.50 + _recoil_offset)
		fp_weapon.rotation = Vector3(_recoil_offset * 1.4 - swap_dip * 1.6, 0.0, _recoil_roll)
		return

	if not _rig.has("left_leg"):
		return

	var rig_root: Node3D = _rig["root"]
	if _death_t >= 0.0:
		_death_t += delta
		var p := clampf(_death_t / 0.5, 0.0, 1.0)
		var ease_p := 1.0 - pow(1.0 - p, 3.0)
		rig_root.rotation.x = lerpf(0.0, -PI * 0.5, ease_p)
		rig_root.position.y = lerpf(0.0, -0.6, ease_p)
		if p >= 1.0:
			body_visuals.visible = false
		return

	var yaw_diff := angle_difference(_prev_yaw, rotation.y)
	_prev_yaw = rotation.y
	var target_lean := clampf(yaw_diff / maxf(delta, 0.001) * 0.04, -0.12, 0.12)
	_yaw_lean = lerpf(_yaw_lean, target_lean, clampf(10.0 * delta, 0.0, 1.0))
	rig_root.rotation.z = _yaw_lean

	var torso: Node3D = _rig["torso"]
	var l_leg: Node3D = _rig["left_leg"]
	var r_leg: Node3D = _rig["right_leg"]
	var l_knee: Node3D = _rig.get("left_knee")
	var r_knee: Node3D = _rig.get("right_knee")
	var l_arm: Node3D = _rig["left_arm"]
	var r_arm: Node3D = _rig["right_arm"]
	var head_rig: Node3D = _rig.get("head")

	if head_rig:
		head_rig.rotation.x = -head_pitch * 0.6

	if speed > 0.4:
		_walk_cycle += delta * minf(14.0, speed * 1.45)
		var swing := sin(_walk_cycle) * 0.70
		l_leg.rotation.x = swing
		r_leg.rotation.x = -swing
		if l_knee:
			l_knee.rotation.x = maxf(0.0, -swing) * 0.9
		if r_knee:
			r_knee.rotation.x = maxf(0.0, swing) * 0.9
		rig_root.position.y = absf(sin(_walk_cycle)) * 0.04

		if is_zombie:
			l_arm.rotation.x = 1.25 + sin(_walk_cycle) * 0.28
			r_arm.rotation.x = 1.38 - sin(_walk_cycle) * 0.28
			torso.rotation.x = -0.25
			torso.rotation.z = sin(_walk_cycle) * 0.12
		else:
			l_arm.rotation.x = -swing * 0.65
			torso.rotation.x = -0.12 * clampf(speed / 8.0, 0.0, 1.0)
			torso.rotation.z = 0.0
	else:
		l_leg.rotation.x = lerpf(l_leg.rotation.x, 0.0, 10.0 * delta)
		r_leg.rotation.x = lerpf(r_leg.rotation.x, 0.0, 10.0 * delta)
		if l_knee:
			l_knee.rotation.x = lerpf(l_knee.rotation.x, 0.0, 10.0 * delta)
		if r_knee:
			r_knee.rotation.x = lerpf(r_knee.rotation.x, 0.0, 10.0 * delta)
		rig_root.position.y = lerpf(rig_root.position.y, 0.0, 10.0 * delta)
		if not is_zombie:
			l_arm.rotation.x = lerpf(l_arm.rotation.x, 0.0, 10.0 * delta)
			torso.rotation.x = lerpf(torso.rotation.x, 0.0, 10.0 * delta)
			torso.rotation.z = lerpf(torso.rotation.z, 0.0, 10.0 * delta)
		else:
			torso.rotation.x = -0.25
			torso.rotation.z = sin(_idle_time * 1.8) * 0.05

	var base_torso_y := 0.94 if is_zombie else 0.98
	torso.position.y = base_torso_y + sin(_idle_time * 2.2) * 0.008


func _process_local_player(delta: float) -> void:
	if is_dead:
		return

	var eff_gravity := GRAVITY * gravity_scale
	var eff_jump := JUMP_VELOCITY * (1.28 if gravity_scale < 0.7 else 1.0)
	var eff_speed := MOVE_SPEED * speed_multiplier * (1.25 if has_staminup else 1.0) * (1.22 if is_bounty else 1.0)

	var main := _get_main()
	var can_input := _is_gameplay_input_allowed(main)
	var tc: TouchControls = main.get("touch_controls") if main else null

	# 1. Rotacion de camara con Stick Derecho de Xbox y Mira Tactil Movil (con Aim Assist suave)
	if can_input:
		var pad_look := tc.get_gamepad_look_vector() if tc != null else Input.get_vector("look_left", "look_right", "look_up", "look_down")
		if pad_look.length_squared() > 0.0001:
			var assist := _get_aim_assist_factor()
			rotate_y(-pad_look.x * TouchControls.GAMEPAD_LOOK_SPEED_YAW * assist * delta)
			head_pitch = clampf(head_pitch - pad_look.y * TouchControls.GAMEPAD_LOOK_SPEED_PITCH * assist * delta, -1.35, 1.35)
			head.rotation.x = head_pitch

		if tc != null:
			var touch_look := tc.consume_touch_look_delta()
			if touch_look != Vector2.ZERO:
				var assist := _get_aim_assist_factor()
				rotate_y(-touch_look.x * TouchControls.TOUCH_LOOK_SENSITIVITY * assist)
				head_pitch = clampf(head_pitch - touch_look.y * TouchControls.TOUCH_LOOK_SENSITIVITY * assist, -1.35, 1.35)
				head.rotation.x = head_pitch

			if tc.consume_just_interacted() and main:
				main.request_interact.rpc_id(1)

	var want_jump := can_input and (
		Input.is_action_just_pressed("jump")
		or (tc != null and (tc.consume_just_jumped() or tc.is_jumping))
	)

	if not is_on_floor():
		velocity.y -= eff_gravity * delta
	elif want_jump:
		velocity.y = eff_jump
		jumps_count += 1
		if main and main.sound_fx:
			main.sound_fx.play("jump")

	# Detectar trampolines (Jump Pads) del mapa
	if _jumppad_cooldown <= 0.0 and main and main.arena:
		for jp in main.arena.get_jump_pads():
			if global_position.distance_to(jp) < 1.9:
				velocity.y = 14.5 * (1.15 if gravity_scale < 0.7 else 1.0)
				_jumppad_cooldown = 0.65
				jumps_count += 1
				if main.sound_fx:
					main.sound_fx.play("jumppad")
				if tc != null:
					tc.vibrate_gamepad(0.25, 0.45, 0.10)
				break

	var input_vec := Vector2.ZERO
	if can_input:
		input_vec = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		if tc != null:
			var pad_move := tc.get_gamepad_move_vector()
			if pad_move.length_squared() > input_vec.length_squared():
				input_vec = pad_move
			if tc.move_vector.length_squared() > input_vec.length_squared():
				input_vec = tc.move_vector

	var input_mag := clampf(input_vec.length(), 0.0, 1.0)
	var dir_norm := (transform.basis * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()
	var direction := dir_norm * input_mag

	# Dash tactico (Shift / Xbox B, L3, LT / Boton Tactil) cuando esta activo en Caza & Dash
	var want_dash := can_input and (
		Input.is_action_just_pressed("dash")
		or (tc != null and tc.consume_just_dashed())
	)
	if dash_enabled and want_dash and _dash_timer <= 0.0:
		_dash_timer = DASH_COOLDOWN
		var dash_dir := dir_norm if dir_norm != Vector3.ZERO else -transform.basis.z.normalized()
		_dash_vel = dash_dir * DASH_IMPULSE
		if main and main.sound_fx:
			main.sound_fx.play("dash")
		if tc != null:
			tc.vibrate_gamepad(0.35, 0.55, 0.12)

	if _dash_vel.length() > 0.5:
		_dash_vel = _dash_vel.lerp(Vector3.ZERO, clampf(9.0 * delta, 0.0, 1.0))
	else:
		_dash_vel = Vector3.ZERO

	if direction != Vector3.ZERO:
		velocity.x = direction.x * eff_speed + _dash_vel.x
		velocity.z = direction.z * eff_speed + _dash_vel.z
	else:
		velocity.x = move_toward(velocity.x, _dash_vel.x, eff_speed * 10.0 * delta)
		velocity.z = move_toward(velocity.z, _dash_vel.z, eff_speed * 10.0 * delta)

	move_and_slide()

	net_position = global_position
	net_yaw = rotation.y

	if main and multiplayer.multiplayer_peer != null and not multiplayer.is_server():
		_net_send_timer -= delta
		if _net_send_timer <= 0.0:
			_net_send_timer = NET_SEND_INTERVAL
			main.server_update_player_transform.rpc_id(1, net_position, net_yaw, head_pitch, jumps_count)

	var want_shoot := false
	if can_input:
		if tc != null and tc.is_touch_active():
			want_shoot = tc.is_firing or tc.is_gamepad_trigger_shoot()
		else:
			want_shoot = Input.is_action_pressed("shoot") or (tc != null and tc.is_gamepad_trigger_shoot())

	if want_shoot and _fire_timer <= 0.0:
		_fire_timer = get_active_fire_cooldown()
		_recoil_offset = 0.11
		_recoil_roll = randf_range(-0.03, 0.03)
		_muzzle_flash_timer = 0.055
		add_camera_shake(0.028)
		if tc != null:
			tc.vibrate_gamepad(0.28, 0.42, 0.06)
		if main:
			main.on_local_weapon_fired(weapon_tier)
			var ray_origin := camera.global_position
			var ray_dir := -camera.global_transform.basis.z.normalized()
			main.request_shoot.rpc_id(1, ray_origin, ray_dir)


func _process_remote_player(delta: float) -> void:
	if global_position.distance_to(net_position) > 6.0:
		global_position = net_position
	else:
		global_position = global_position.lerp(net_position, clampf(18.0 * delta, 0.0, 1.0))

	rotation.y = lerp_angle(rotation.y, net_yaw, clampf(18.0 * delta, 0.0, 1.0))
	head.rotation.x = lerpf(head.rotation.x, head_pitch, clampf(18.0 * delta, 0.0, 1.0))


func apply_network_transform(pos: Vector3, yaw: float, pitch: float, snap := false) -> void:
	net_position = pos
	net_yaw = yaw
	head_pitch = pitch
	if snap and is_node_ready():
		global_position = pos
		rotation.y = yaw
		head.rotation.x = pitch


func teleport_to(new_pos: Vector3) -> void:
	net_position = new_pos
	velocity = Vector3.ZERO
	if is_node_ready():
		global_position = new_pos


# ==============================================================================
# IA DE ZOMBIS (PERSECUCION Y ATAQUE CUERPO A CUERPO EN SERVIDOR)
# ==============================================================================

func _process_zombie_ai(delta: float) -> void:
	if is_dead:
		return
	if room_ref != null and not room_ref.is_damage_enabled():
		velocity.x = 0.0
		velocity.z = 0.0
		return

	if not is_on_floor():
		velocity.y -= (GRAVITY * gravity_scale) * delta

	var target := _find_nearest_human_for_zombie()
	if target != null:
		var to_t := target.global_position - global_position
		var horiz := Vector3(to_t.x, 0.0, to_t.z)
		var dist := horiz.length()
		if dist > 0.2:
			var move_dir := horiz.normalized()
			rotation.y = lerp_angle(rotation.y, atan2(-move_dir.x, -move_dir.z), clampf(8.0 * delta, 0.0, 1.0))
			velocity.x = move_dir.x * zombie_speed
			velocity.z = move_dir.z * zombie_speed
		if is_on_wall() and is_on_floor():
			velocity.y = JUMP_VELOCITY * 1.05
		if dist <= 2.05 and _zombie_attack_timer <= 0.0 and room_ref != null:
			_zombie_attack_timer = 0.95
			room_ref.handle_zombie_melee(self, target)
	else:
		velocity.x = 0.0
		velocity.z = 0.0

	move_and_slide()
	net_position = global_position
	net_yaw = rotation.y


func _find_nearest_human_for_zombie() -> Player:
	var parent_node := get_parent()
	if parent_node == null:
		return null
	var best: Player = null
	var best_dist := 999.0
	for child in parent_node.get_children():
		if child is Player and not child.is_zombie and not child.is_dead and not child.is_queued_for_deletion():
			var d := global_position.distance_to(child.global_position)
			if d < best_dist:
				best_dist = d
				best = child
	return best


# ==============================================================================
# IA DE BOTS DE COMBATE (FFA / EQUIPOS / BATTLE ROYALE)
# ==============================================================================

func _process_bot_ai(delta: float) -> void:
	if is_dead:
		return

	var can_shoot_now := false
	var combat_enabled := false
	if room_ref != null:
		can_shoot_now = room_ref.can_actors_shoot()
		combat_enabled = room_ref.is_damage_enabled()
		if not can_shoot_now:
			velocity.x = 0.0
			velocity.z = 0.0
			return

	if not is_on_floor():
		velocity.y -= (GRAVITY * gravity_scale) * delta

	_bot_target_scan_timer -= delta
	if _bot_target_scan_timer <= 0.0:
		_bot_target_scan_timer = 0.35
		_bot_target = _find_bot_target() if combat_enabled else null

	_bot_strafe_timer -= delta
	if _bot_strafe_timer <= 0.0:
		_bot_strafe_timer = randf_range(1.0, 2.4)
		_bot_strafe_dir = -1.0 if randf() < 0.5 else 1.0

	var move_dir := Vector3.ZERO
	var has_target := combat_enabled and is_instance_valid(_bot_target) and not _bot_target.is_dead

	# En Battle Royale, si la tormenta empuja, los bots caminan hacia el centro seguro
	var outside_storm := false
	if room_ref != null and room_ref.is_position_outside_storm(global_position):
		outside_storm = true
		var to_center := Vector3(-global_position.x, 0.0, -global_position.z)
		if to_center.length() > 0.5:
			move_dir = to_center.normalized()

	if has_target and not outside_storm:
		var to_target := _bot_target.head.global_position - head.global_position
		var horiz := Vector3(to_target.x, 0.0, to_target.z)
		var dist := horiz.length()

		if dist > 0.1:
			var desired_yaw := atan2(-horiz.x, -horiz.z)
			rotation.y = lerp_angle(rotation.y, desired_yaw, clampf(7.5 * delta, 0.0, 1.0))

			var desired_pitch := clampf(atan2(to_target.y, dist), -0.9, 0.9)
			head_pitch = lerpf(head_pitch, desired_pitch, clampf(7.5 * delta, 0.0, 1.0))
			head.rotation.x = head_pitch

			var forward_dir := horiz.normalized()
			var right_dir := Vector3(-forward_dir.z, 0.0, forward_dir.x)
			if dist > 15.0:
				move_dir = (forward_dir + right_dir * _bot_strafe_dir * 0.45).normalized()
			elif dist < 5.5:
				move_dir = (-forward_dir + right_dir * _bot_strafe_dir * 0.7).normalized()
			else:
				move_dir = (right_dir * _bot_strafe_dir).normalized()

		if _fire_timer <= 0.0 and can_shoot_now and room_ref != null:
			var aim_dir := -head.global_transform.basis.z.normalized()
			var ideal_dir := to_target.normalized()
			if aim_dir.dot(ideal_dir) > 0.92 and _has_line_of_sight(_bot_target):
				_fire_timer = BOT_FIRE_COOLDOWN + randf_range(-0.08, 0.18)
				var spread := Vector3(randf_range(-0.048, 0.048), randf_range(-0.038, 0.038), randf_range(-0.048, 0.048))
				var shot_dir := (ideal_dir + spread).normalized()
				room_ref.handle_shot(self, head.global_position, shot_dir)
	elif not outside_storm:
		_bot_repath_timer -= delta
		var to_wp := _bot_waypoint - global_position
		to_wp.y = 0.0
		if to_wp.length() < 2.2 or _bot_repath_timer <= 0.0:
			_pick_new_bot_waypoint()
			to_wp = _bot_waypoint - global_position
			to_wp.y = 0.0

		if to_wp.length() > 0.2:
			move_dir = to_wp.normalized()
			var desired_yaw := atan2(-move_dir.x, -move_dir.z)
			rotation.y = lerp_angle(rotation.y, desired_yaw, clampf(5.5 * delta, 0.0, 1.0))
			head_pitch = lerpf(head_pitch, 0.0, clampf(5.0 * delta, 0.0, 1.0))
			head.rotation.x = head_pitch

	var eff_bot_speed := BOT_MOVE_SPEED * speed_multiplier
	velocity.x = move_dir.x * eff_bot_speed
	velocity.z = move_dir.z * eff_bot_speed

	if is_on_wall() and is_on_floor():
		velocity.y = JUMP_VELOCITY * (1.25 if gravity_scale < 0.7 else 1.0)
		if not has_target:
			_pick_new_bot_waypoint()

	move_and_slide()
	net_position = global_position
	net_yaw = rotation.y


func _pick_new_bot_waypoint() -> void:
	_bot_repath_timer = randf_range(3.0, 6.0)
	var limit := 17.5
	if room_ref != null and room_ref.arena_node != null:
		limit = maxf(8.0, room_ref.arena_node.arena_half_extent - 5.0)
		if room_ref.storm_radius > 0.0:
			limit = minf(limit, maxf(4.0, room_ref.storm_radius - 3.0))
	_bot_waypoint = Vector3(randf_range(-limit, limit), 0.0, randf_range(-limit, limit))


func _find_bot_target() -> Player:
	var parent_node := get_parent()
	if parent_node == null:
		return null
	var best: Player = null
	var best_dist := 46.0
	for child in parent_node.get_children():
		if child is Player and is_enemy_of(child) and not child.is_dead and not child.is_queued_for_deletion():
			var d := global_position.distance_to(child.global_position)
			if d < best_dist and _has_line_of_sight(child):
				best_dist = d
				best = child
	return best


func _has_line_of_sight(target: Player) -> bool:
	var space_state := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(head.global_position, target.head.global_position)
	query.exclude = [get_rid()]
	var hit := space_state.intersect_ray(query)
	return (not hit.is_empty()) and hit.collider == target


# ==============================================================================
# UTILIDADES Y VISUALES
# ==============================================================================

func get_player_color() -> Color:
	if is_zombie:
		return Color(0.28, 0.78, 0.22)
	if team_id > 0:
		return GameCatalog.get_team_color(team_id)
	return PLAYER_COLORS[absi(color_index) % PLAYER_COLORS.size()]


func get_visual_muzzle_position() -> Vector3:
	if is_local_controlled:
		return fp_muzzle.global_position
	return tp_muzzle.global_position


func can_server_shoot() -> bool:
	var now := Time.get_ticks_msec()
	if now - _last_server_shot_msec < int(get_active_fire_cooldown() * 800.0):
		return false
	_last_server_shot_msec = now
	return true


func _apply_player_color() -> void:
	if not is_node_ready():
		return
	_rebuild_visuals()
	refresh_weapon_accent()


func _apply_alive_state() -> void:
	if not is_node_ready():
		return
	collider.disabled = is_dead
	if is_local_controlled:
		fp_weapon.visible = not is_dead
	else:
		tp_weapon.visible = (not is_dead) and (not is_zombie)
		nametag.visible = not is_dead
		if VisualKit.is_headless() or not _rig.has("root"):
			body_visuals.visible = not is_dead
		else:
			var rig_root: Node3D = _rig["root"]
			if is_dead:
				_death_t = 0.0
				body_visuals.visible = true
			else:
				_death_t = -1.0
				rig_root.rotation.x = 0.0
				rig_root.position.y = 0.0
				body_visuals.visible = true


func _update_nametag() -> void:
	if not is_node_ready():
		return
	var prefix := ""
	if is_bounty:
		prefix = "★ BUSCADO "
	elif team_id == 1:
		prefix = "[AZUL] "
	elif team_id == 2:
		prefix = "[ROJO] "
	elif team_id > 2:
		prefix = "[EQ %d] " % team_id
	nametag.text = "%s%s\n[%d/%d HP]" % [prefix, player_name, health, max_health]


func _get_main() -> Node:
	var root := get_tree().root
	if root.has_node("Main"):
		return root.get_node("Main")
	return get_tree().current_scene
