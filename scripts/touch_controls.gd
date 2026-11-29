extends Control
class_name TouchControls
## Gestor unificado de Entrada Multi-Plataforma:
## - Soporte completo para Control de Xbox (Sticks analogicos con curva, Gatillos RT/LT, Botones A/B/X/Y/LB/RB/Start y Vibracion).
## - Controles Tactiles Multi-Touch para Movil (Joystick virtual flotante, zona de mira libre, disparo con arrastre de mira, Salto, Dash con cooldown, Interactuar contextual y Pausa).
## - Deteccion automatica de dispositivo activo (Teclado/Mouse, Control Xbox, Pantalla Tactil) + modo de prueba tactil en PC.

signal device_changed(new_device: int)
signal pause_requested()
signal interact_requested()

enum InputDevice {
	KEYBOARD_MOUSE = 0,
	GAMEPAD = 1,
	TOUCH = 2,
}

const STICK_DEADZONE_MOVE := 0.18
const STICK_DEADZONE_LOOK := 0.16
const GAMEPAD_LOOK_SPEED_YAW := 2.85
const GAMEPAD_LOOK_SPEED_PITCH := 2.15
const TOUCH_LOOK_SENSITIVITY := 0.0042
const JOYSTICK_BASE_RADIUS := 66.0
const JOYSTICK_KNOB_RADIUS := 28.0
const JOYSTICK_MAX_DRAG := 56.0

var active_device: int = InputDevice.KEYBOARD_MOUSE
var force_touch_hud: bool = false:
	set(value):
		if force_touch_hud == value:
			return
		force_touch_hud = value
		if force_touch_hud:
			_set_active_device(InputDevice.TOUCH)
		else:
			_detect_initial_device()
		_update_visibility()
		queue_redraw()

# Estado expuesto al jugador local
var move_vector: Vector2 = Vector2.ZERO
var is_firing: bool = false
var is_jumping: bool = false
var just_jumped: bool = false
var just_dashed: bool = false
var just_interacted: bool = false

# Contexto del jugador local (actualizado desde Main/Player)
var dash_enabled: bool = false
var dash_cooldown_left: float = 0.0
var dash_cooldown_max: float = 2.5
var interact_available: bool = false
var interact_hint_text: String = "USAR"
var gameplay_active: bool = false:
	set(value):
		if gameplay_active == value:
			return
		gameplay_active = value
		if not gameplay_active:
			reset_touch_state()
		_update_visibility()
		queue_redraw()

# Seguimiento multi-touch por indice de dedo
var _move_touch_idx: int = -1
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_current: Vector2 = Vector2.ZERO

var _look_touch_idx: int = -1
var _fire_touch_idx: int = -1
var _left_fire_touch_idx: int = -1
var _jump_touch_idx: int = -1
var _dash_touch_idx: int = -1
var _interact_touch_idx: int = -1
var _mouse_Sim_idx: int = 99
var _mouse_pressed: bool = false

var _accum_look_delta: Vector2 = Vector2.ZERO
var _pulse_time: float = 0.0
var _font: Font = ThemeDB.fallback_font


static func ensure_input_mappings() -> void:
	# Garantiza en tiempo de ejecucion que todas las acciones tengan mapeados
	# los botones y ejes del control de Xbox ademas de teclado/mouse.
	_ensure_joy_axis("move_left", JOY_AXIS_LEFT_X, -1.0, STICK_DEADZONE_MOVE)
	_ensure_joy_axis("move_right", JOY_AXIS_LEFT_X, 1.0, STICK_DEADZONE_MOVE)
	_ensure_joy_axis("move_forward", JOY_AXIS_LEFT_Y, -1.0, STICK_DEADZONE_MOVE)
	_ensure_joy_axis("move_back", JOY_AXIS_LEFT_Y, 1.0, STICK_DEADZONE_MOVE)

	_ensure_joy_button("move_forward", JOY_BUTTON_DPAD_UP)
	_ensure_joy_button("move_back", JOY_BUTTON_DPAD_DOWN)
	_ensure_joy_button("move_left", JOY_BUTTON_DPAD_LEFT)
	_ensure_joy_button("move_right", JOY_BUTTON_DPAD_RIGHT)

	_ensure_joy_axis("look_left", JOY_AXIS_RIGHT_X, -1.0, STICK_DEADZONE_LOOK)
	_ensure_joy_axis("look_right", JOY_AXIS_RIGHT_X, 1.0, STICK_DEADZONE_LOOK)
	_ensure_joy_axis("look_up", JOY_AXIS_RIGHT_Y, -1.0, STICK_DEADZONE_LOOK)
	_ensure_joy_axis("look_down", JOY_AXIS_RIGHT_Y, 1.0, STICK_DEADZONE_LOOK)

	# Xbox A (0) y LB (9) para saltar
	_ensure_joy_button("jump", JOY_BUTTON_A)
	_ensure_joy_button("jump", JOY_BUTTON_LEFT_SHOULDER)

	# Xbox RT (eje 5) y RB (10) para disparar
	_ensure_joy_axis("shoot", JOY_AXIS_TRIGGER_RIGHT, 1.0, 0.2)
	_ensure_joy_button("shoot", JOY_BUTTON_RIGHT_SHOULDER)

	# Xbox B (1), L3 (7) y LT (eje 4) para Dash
	_ensure_joy_button("dash", JOY_BUTTON_B)
	_ensure_joy_button("dash", JOY_BUTTON_LEFT_STICK)
	_ensure_joy_axis("dash", JOY_AXIS_TRIGGER_LEFT, 1.0, 0.25)

	# Xbox X (2) y Y (3) para Interactuar / Comprar / Botin
	_ensure_joy_button("interact", JOY_BUTTON_X)
	_ensure_joy_button("interact", JOY_BUTTON_Y)

	# Xbox Start (6) y Back/View (4) para Pausa
	_ensure_joy_button("pause_game", JOY_BUTTON_START)
	_ensure_joy_button("pause_game", JOY_BUTTON_BACK)
	_ensure_joy_button("ui_cancel", JOY_BUTTON_START)

	# Navegacion de menus con D-Pad y Stick Izquierdo de Xbox
	_ensure_joy_button("ui_up", JOY_BUTTON_DPAD_UP)
	_ensure_joy_button("ui_down", JOY_BUTTON_DPAD_DOWN)
	_ensure_joy_button("ui_left", JOY_BUTTON_DPAD_LEFT)
	_ensure_joy_button("ui_right", JOY_BUTTON_DPAD_RIGHT)
	_ensure_joy_axis("ui_up", JOY_AXIS_LEFT_Y, -1.0, 0.5)
	_ensure_joy_axis("ui_down", JOY_AXIS_LEFT_Y, 1.0, 0.5)
	_ensure_joy_axis("ui_left", JOY_AXIS_LEFT_X, -1.0, 0.5)
	_ensure_joy_axis("ui_right", JOY_AXIS_LEFT_X, 1.0, 0.5)
	_ensure_joy_button("ui_accept", JOY_BUTTON_A)


static func _ensure_joy_button(action: StringName, button_index: JoyButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == button_index:
			return
	var jb := InputEventJoypadButton.new()
	jb.device = -1
	jb.button_index = button_index
	jb.pressed = true
	InputMap.action_add_event(action, jb)


static func _ensure_joy_axis(action: StringName, axis: JoyAxis, axis_value: float, deadzone: float = 0.2) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, deadzone)
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadMotion:
			var jm := ev as InputEventJoypadMotion
			if jm.axis == axis and signf(jm.axis_value) == signf(axis_value):
				return
	var motion := InputEventJoypadMotion.new()
	motion.device = -1
	motion.axis = axis
	motion.axis_value = axis_value
	InputMap.action_add_event(action, motion)


func _ready() -> void:
	ensure_input_mappings()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_detect_initial_device()
	_reset_joystick_home()
	_update_visibility()


func _detect_initial_device() -> void:
	if force_touch_hud or is_mobile_or_touch_platform():
		_set_active_device(InputDevice.TOUCH)
	elif not Input.get_connected_joypads().is_empty():
		_set_active_device(InputDevice.GAMEPAD)
	else:
		_set_active_device(InputDevice.KEYBOARD_MOUSE)


static func is_mobile_or_touch_platform() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	return DisplayServer.is_touchscreen_available()


func is_touch_active() -> bool:
	return force_touch_hud or active_device == InputDevice.TOUCH


func is_gamepad_active() -> bool:
	return active_device == InputDevice.GAMEPAD


func get_device_short_name() -> String:
	if is_touch_active():
		return "MÓVIL / TÁCTIL"
	elif is_gamepad_active():
		return "CONTROL XBOX"
	return "TECLADO / MOUSE"


func _set_active_device(new_dev: int) -> void:
	if active_device == new_dev:
		return
	active_device = new_dev
	_update_visibility()
	device_changed.emit(active_device)
	queue_redraw()


func _on_joy_connection_changed(_device_id: int, connected: bool) -> void:
	if connected and not force_touch_hud:
		_set_active_device(InputDevice.GAMEPAD)
	elif not connected and active_device == InputDevice.GAMEPAD:
		_detect_initial_device()


func _update_visibility() -> void:
	visible = gameplay_active and is_touch_active()


func reset_touch_state() -> void:
	move_vector = Vector2.ZERO
	is_firing = false
	is_jumping = false
	just_jumped = false
	just_dashed = false
	just_interacted = false
	_move_touch_idx = -1
	_look_touch_idx = -1
	_fire_touch_idx = -1
	_left_fire_touch_idx = -1
	_jump_touch_idx = -1
	_dash_touch_idx = -1
	_interact_touch_idx = -1
	_mouse_pressed = false
	_accum_look_delta = Vector2.ZERO
	_reset_joystick_home()
	queue_redraw()


func consume_touch_look_delta() -> Vector2:
	var d := _accum_look_delta
	_accum_look_delta = Vector2.ZERO
	return d


func consume_just_jumped() -> bool:
	var v := just_jumped
	just_jumped = false
	return v


func consume_just_dashed() -> bool:
	var v := just_dashed
	just_dashed = false
	return v


func consume_just_interacted() -> bool:
	var v := just_interacted
	just_interacted = false
	return v


# ==============================================================================
# LECTURA ANALOGICA DE CONTROL DE XBOX (STICKS, GATILLOS Y VIBRACION)
# ==============================================================================

func get_gamepad_move_vector() -> Vector2:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return Vector2.ZERO
	var dev: int = pads[0]
	var raw := Vector2(
		Input.get_joy_axis(dev, JOY_AXIS_LEFT_X),
		Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y)
	)
	var len := raw.length()
	if len > STICK_DEADZONE_MOVE:
		var scaled := (len - STICK_DEADZONE_MOVE) / (1.0 - STICK_DEADZONE_MOVE)
		return raw.normalized() * clampf(scaled, 0.0, 1.0)

	# Respaldo con D-Pad del control Xbox
	var dpad := Vector2.ZERO
	if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_LEFT):
		dpad.x -= 1.0
	if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_RIGHT):
		dpad.x += 1.0
	if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_UP):
		dpad.y -= 1.0
	if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_DOWN):
		dpad.y += 1.0
	return dpad.normalized() if dpad != Vector2.ZERO else Vector2.ZERO


func get_gamepad_look_vector() -> Vector2:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return Vector2.ZERO
	var dev: int = pads[0]
	var raw := Vector2(
		Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X),
		Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y)
	)
	var len := raw.length()
	if len <= STICK_DEADZONE_LOOK:
		return Vector2.ZERO
	var norm := clampf((len - STICK_DEADZONE_LOOK) / (1.0 - STICK_DEADZONE_LOOK), 0.0, 1.0)
	# Curva cuadratica suave: precision fina en el centro y giro rapido en los extremos
	var curved := pow(norm, 1.55)
	return raw.normalized() * curved


func is_gamepad_trigger_shoot() -> bool:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return false
	var dev: int = pads[0]
	return (
		Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT) > 0.22
		or Input.is_joy_button_pressed(dev, JOY_BUTTON_RIGHT_SHOULDER)
	)


func vibrate_gamepad(weak_mag: float, strong_mag: float, duration_sec: float = 0.08) -> void:
	if DisplayServer.get_name() == "headless" or not is_gamepad_active():
		return
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return
	Input.start_joy_vibration(pads[0], clampf(weak_mag, 0.0, 1.0), clampf(strong_mag, 0.0, 1.0), duration_sec)


# ==============================================================================
# ENTRADA MULTI-TOUCH Y DETECCION DE DISPOSITIVO
# ==============================================================================

func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if visible:
		if interact_available or dash_cooldown_left > 0.0:
			_pulse_time += delta * 4.5
			queue_redraw()


func _input(event: InputEvent) -> void:
	if DisplayServer.get_name() == "headless":
		return

	# 1. Detectar automaticamente el dispositivo que el usuario esta usando
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		if active_device != InputDevice.TOUCH:
			_set_active_device(InputDevice.TOUCH)
	elif event is InputEventJoypadButton:
		if event.pressed and not force_touch_hud and active_device != InputDevice.GAMEPAD:
			_set_active_device(InputDevice.GAMEPAD)
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) > 0.28 and not force_touch_hud and active_device != InputDevice.GAMEPAD:
			_set_active_device(InputDevice.GAMEPAD)
	elif event is InputEventKey:
		if event.pressed and not force_touch_hud and active_device != InputDevice.KEYBOARD_MOUSE:
			_set_active_device(InputDevice.KEYBOARD_MOUSE)
	elif event is InputEventMouseButton:
		if event.pressed and not force_touch_hud and not is_mobile_or_touch_platform() and active_device == InputDevice.GAMEPAD:
			_set_active_device(InputDevice.KEYBOARD_MOUSE)

	if not gameplay_active or not is_touch_active():
		return

	# 2. Procesar eventos Multi-Touch reales (Movil / Pantalla tactil)
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_handle_touch_down(st.index, st.position)
		else:
			_handle_touch_up(st.index)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_handle_touch_drag(sd.index, sd.position, sd.relative)

	# 3. Permitir probar el HUD tactil con el Mouse en PC cuando force_touch_hud esta activo
	elif force_touch_hud and not is_mobile_or_touch_platform():
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb := event as InputEventMouseButton
			if mb.pressed:
				_mouse_pressed = true
				_handle_touch_down(_mouse_Sim_idx, mb.position)
			else:
				_mouse_pressed = false
				_handle_touch_up(_mouse_Sim_idx)
		elif event is InputEventMouseMotion and _mouse_pressed:
			var mm := event as InputEventMouseMotion
			_handle_touch_drag(_mouse_Sim_idx, mm.position, mm.relative)


func _handle_touch_down(idx: int, pos: Vector2) -> void:
	# Boton de Pausa (esquina superior central-derecha)
	if _get_pause_rect().grow(8.0).has_point(pos):
		pause_requested.emit()
		get_viewport().set_input_as_handled()
		return

	# Boton Disparar Principal (soporta disparo + arrastre de mira simultaneo)
	if pos.distance_to(_get_fire_center()) <= _get_fire_radius() + 10.0:
		_fire_touch_idx = idx
		is_firing = true
		queue_redraw()
		get_viewport().set_input_as_handled()
		return

	# Boton Disparar Secundario Izquierdo (Claw / indice izquierdo)
	if pos.distance_to(_get_left_fire_center()) <= _get_left_fire_radius() + 8.0:
		_left_fire_touch_idx = idx
		is_firing = true
		queue_redraw()
		get_viewport().set_input_as_handled()
		return

	# Boton Saltar
	if pos.distance_to(_get_jump_center()) <= _get_jump_radius() + 10.0:
		_jump_touch_idx = idx
		is_jumping = true
		just_jumped = true
		queue_redraw()
		get_viewport().set_input_as_handled()
		return

	# Boton Dash (visible/activo cuando la mecanica Caza & Dash esta activa)
	if dash_enabled and pos.distance_to(_get_dash_center()) <= _get_dash_radius() + 10.0:
		_dash_touch_idx = idx
		just_dashed = true
		queue_redraw()
		get_viewport().set_input_as_handled()
		return

	# Boton Interactuar / Comprar / Botin
	if pos.distance_to(_get_interact_center()) <= _get_interact_radius() + 10.0:
		_interact_touch_idx = idx
		just_interacted = true
		interact_requested.emit()
		queue_redraw()
		get_viewport().set_input_as_handled()
		return

	# Zona Izquierda: Joystick Virtual de Movimiento
	if _move_touch_idx == -1 and pos.x < size.x * 0.44 and pos.y > size.y * 0.28:
		_move_touch_idx = idx
		var home := _get_joystick_home()
		if pos.distance_to(home) <= JOYSTICK_BASE_RADIUS * 1.6:
			_joy_origin = home
		else:
			_joy_origin = Vector2(
				clampf(pos.x, JOYSTICK_BASE_RADIUS + 24.0, size.x * 0.38),
				clampf(pos.y, size.y * 0.45, size.y - JOYSTICK_BASE_RADIUS - 24.0)
			)
		_update_joystick_drag(pos)
		queue_redraw()
		get_viewport().set_input_as_handled()
		return

	# Zona Derecha / Libre: Rotacion de Camara (Mira Tactil)
	if _look_touch_idx == -1:
		_look_touch_idx = idx
		get_viewport().set_input_as_handled()


func _handle_touch_drag(idx: int, pos: Vector2, relative: Vector2) -> void:
	if idx == _move_touch_idx:
		_update_joystick_drag(pos)
		queue_redraw()
		get_viewport().set_input_as_handled()
	elif idx == _look_touch_idx or idx == _fire_touch_idx:
		# Permite apuntar tanto arrastrando en la zona derecha como arrastrando sobre el boton de disparo
		_accum_look_delta += relative
		get_viewport().set_input_as_handled()


func _handle_touch_up(idx: int) -> void:
	if idx == _move_touch_idx:
		_move_touch_idx = -1
		move_vector = Vector2.ZERO
		_reset_joystick_home()
		queue_redraw()
	if idx == _look_touch_idx:
		_look_touch_idx = -1
	if idx == _fire_touch_idx:
		_fire_touch_idx = -1
		is_firing = (_left_fire_touch_idx != -1)
		queue_redraw()
	if idx == _left_fire_touch_idx:
		_left_fire_touch_idx = -1
		is_firing = (_fire_touch_idx != -1)
		queue_redraw()
	if idx == _jump_touch_idx:
		_jump_touch_idx = -1
		is_jumping = false
		queue_redraw()
	if idx == _dash_touch_idx:
		_dash_touch_idx = -1
		queue_redraw()
	if idx == _interact_touch_idx:
		_interact_touch_idx = -1
		queue_redraw()


func _update_joystick_drag(pos: Vector2) -> void:
	var delta := pos - _joy_origin
	var dist := delta.length()
	if dist > JOYSTICK_MAX_DRAG:
		delta = delta.normalized() * JOYSTICK_MAX_DRAG
		dist = JOYSTICK_MAX_DRAG
	_joy_current = _joy_origin + delta
	if dist < 6.0:
		move_vector = Vector2.ZERO
	else:
		move_vector = delta / JOYSTICK_MAX_DRAG


func _reset_joystick_home() -> void:
	_joy_origin = _get_joystick_home()
	_joy_current = _joy_origin


# ==============================================================================
# GEOMETRIA RESPONSIVA Y RENDERIZADO TACTICO 2D (_draw)
# ==============================================================================

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		if _move_touch_idx == -1:
			_reset_joystick_home()
		queue_redraw()


func _get_joystick_home() -> Vector2:
	var h := maxf(size.y, 720.0)
	return Vector2(148.0, h - 148.0)


func _get_left_fire_center() -> Vector2:
	var h := maxf(size.y, 720.0)
	return Vector2(104.0, h - 296.0)


func _get_left_fire_radius() -> float:
	return 36.0


func _get_fire_center() -> Vector2:
	var w := maxf(size.x, 1280.0)
	var h := maxf(size.y, 720.0)
	return Vector2(w - 138.0, h - 142.0)


func _get_fire_radius() -> float:
	return 54.0


func _get_jump_center() -> Vector2:
	var w := maxf(size.x, 1280.0)
	var h := maxf(size.y, 720.0)
	return Vector2(w - 252.0, h - 102.0)


func _get_jump_radius() -> float:
	return 38.0


func _get_dash_center() -> Vector2:
	var w := maxf(size.x, 1280.0)
	var h := maxf(size.y, 720.0)
	return Vector2(w - 234.0, h - 208.0)


func _get_dash_radius() -> float:
	return 36.0


func _get_interact_center() -> Vector2:
	var w := maxf(size.x, 1280.0)
	var h := maxf(size.y, 720.0)
	return Vector2(w - 122.0, h - 262.0)


func _get_interact_radius() -> float:
	return 38.0


func _get_pause_rect() -> Rect2:
	var w := maxf(size.x, 1280.0)
	return Rect2(w - 418.0, 20.0, 96.0, 40.0)


func _draw() -> void:
	if not visible or DisplayServer.get_name() == "headless":
		return

	var joy_base := _joy_origin if _move_touch_idx != -1 else _get_joystick_home()
	var joy_knob := _joy_current if _move_touch_idx != -1 else joy_base
	var joy_active := (_move_touch_idx != -1)

	# 1. Dibujar Joystick Virtual Izquierdo
	var base_bg := Color(0.08, 0.09, 0.11, 0.62 if joy_active else 0.45)
	var base_border := UIThemeStyler.ACCENT if joy_active else Color(0.32, 0.37, 0.45, 0.78)
	draw_circle(joy_base, JOYSTICK_BASE_RADIUS, base_bg)
	draw_arc(joy_base, JOYSTICK_BASE_RADIUS, 0.0, TAU, 48, base_border, 2.5, true)
	draw_arc(joy_base, JOYSTICK_BASE_RADIUS * 0.45, 0.0, TAU, 32, Color(0.25, 0.29, 0.36, 0.35), 1.5, true)

	# Flechas direccionales en el anillo del joystick
	var arrow_col := Color(0.75, 0.80, 0.88, 0.45)
	_draw_centered_text(joy_base + Vector2(0, -JOYSTICK_BASE_RADIUS + 14), "▲", 11, arrow_col)
	_draw_centered_text(joy_base + Vector2(0, JOYSTICK_BASE_RADIUS - 14), "▼", 11, arrow_col)
	_draw_centered_text(joy_base + Vector2(-JOYSTICK_BASE_RADIUS + 14, 0), "◄", 11, arrow_col)
	_draw_centered_text(joy_base + Vector2(JOYSTICK_BASE_RADIUS - 14, 0), "►", 11, arrow_col)

	if joy_active:
		draw_line(joy_base, joy_knob, Color(0.96, 0.72, 0.0, 0.55), 3.0, true)

	var knob_col := UIThemeStyler.ACCENT if joy_active else Color(0.86, 0.89, 0.94, 0.78)
	draw_circle(joy_knob, JOYSTICK_KNOB_RADIUS, knob_col)
	draw_arc(joy_knob, JOYSTICK_KNOB_RADIUS, 0.0, TAU, 32, Color(0.08, 0.09, 0.11, 0.9), 2.0, true)

	# 2. Boton Disparar Principal (Derecha)
	_draw_tactical_circle_button(
		_get_fire_center(),
		_get_fire_radius(),
		"FUEGO",
		_fire_touch_idx != -1,
		Color(0.90, 0.22, 0.27),
		true
	)

	# 3. Boton Disparar Secundario (Izquierda arriba del joystick)
	_draw_tactical_circle_button(
		_get_left_fire_center(),
		_get_left_fire_radius(),
		"FUEGO",
		_left_fire_touch_idx != -1,
		Color(0.90, 0.22, 0.27),
		false
	)

	# 4. Boton Saltar
	_draw_tactical_circle_button(
		_get_jump_center(),
		_get_jump_radius(),
		"SALTO",
		_jump_touch_idx != -1,
		UIThemeStyler.ACCENT,
		false
	)

	# 5. Boton Dash (cuando la mecanica Caza & Dash esta activa)
	if dash_enabled:
		var dash_c := _get_dash_center()
		var dash_r := _get_dash_radius()
		var ready := dash_cooldown_left <= 0.0
		var lbl := "DASH" if ready else "%.1fs" % dash_cooldown_left
		var col := Color(0.20, 0.78, 0.96) if ready else Color(0.35, 0.40, 0.48)
		_draw_tactical_circle_button(dash_c, dash_r, lbl, _dash_touch_idx != -1, col, false)
		if not ready and dash_cooldown_max > 0.0:
			var ratio := clampf(1.0 - (dash_cooldown_left / dash_cooldown_max), 0.0, 1.0)
			draw_arc(dash_c, dash_r - 3.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, 32, Color(0.20, 0.78, 0.96, 0.9), 3.0, true)

	# 6. Boton Interactuar / Comprar / Botin
	var int_c := _get_interact_center()
	var int_r := _get_interact_radius()
	var int_col := Color(0.18, 0.80, 0.44) if interact_available else Color(0.45, 0.52, 0.62)
	_draw_tactical_circle_button(
		int_c,
		int_r,
		interact_hint_text if interact_available else "USAR",
		_interact_touch_idx != -1,
		int_col,
		false
	)
	if interact_available:
		var pulse_r := int_r + 3.0 + sin(_pulse_time) * 3.0
		draw_arc(int_c, pulse_r, 0.0, TAU, 36, Color(0.18, 0.80, 0.44, 0.85), 2.5, true)

	# 7. Boton de Pausa superior
	var p_rect := _get_pause_rect()
	draw_rect(p_rect, Color(0.08, 0.09, 0.11, 0.82), true)
	draw_rect(p_rect, Color(0.32, 0.37, 0.45, 0.9), false, 2.0)
	_draw_centered_text(p_rect.get_center(), "II  PAUSA", 13, UIThemeStyler.TEXT_MAIN)


func _draw_tactical_circle_button(center: Vector2, radius: float, label: String, pressed: bool, accent: Color, draw_reticle: bool) -> void:
	var bg := accent.darkened(0.35) if pressed else Color(0.08, 0.09, 0.11, 0.65)
	if pressed:
		bg.a = 0.88
	var border_col := UIThemeStyler.TEXT_MAIN if pressed else accent
	border_col.a = 0.95 if pressed else 0.85

	draw_circle(center, radius, bg)
	draw_arc(center, radius, 0.0, TAU, 40, border_col, 3.0 if pressed else 2.2, true)
	draw_arc(center, radius - 5.0, 0.0, TAU, 32, Color(accent.r, accent.g, accent.b, 0.28), 1.5, true)

	if draw_reticle:
		var r_in := radius * 0.42
		var rc := Color(1, 1, 1, 0.22)
		draw_arc(center, r_in, 0.0, TAU, 24, rc, 1.5, true)
		draw_line(center + Vector2(-r_in - 5, 0), center + Vector2(-r_in + 4, 0), rc, 1.5)
		draw_line(center + Vector2(r_in - 4, 0), center + Vector2(r_in + 5, 0), rc, 1.5)
		draw_line(center + Vector2(0, -r_in - 5), center + Vector2(0, -r_in + 4), rc, 1.5)
		draw_line(center + Vector2(0, r_in - 4), center + Vector2(0, r_in + 5), rc, 1.5)

	var f_size := 14 if radius >= 48.0 else 11
	_draw_centered_text(center, label, f_size, UIThemeStyler.TEXT_MAIN)


func _draw_centered_text(center: Vector2, text: String, font_size: int, color: Color) -> void:
	if _font == null:
		return
	var str_size := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, font_size)
	var pos := Vector2(center.x - str_size.x * 0.5, center.y + str_size.y * 0.28)
	draw_string_outline(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0.05, 0.06, 0.08, 0.9))
	draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
