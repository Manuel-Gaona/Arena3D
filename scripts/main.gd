extends Node
## Controlador principal:
## - Selector de 6 modos de juego (Arena Clasica, Batalla 4v4, BR Solo/Duo/Escuadra, Zombis BO2).
## - Multi-sala aislada por modo en servidor dedicado (con 75% aleatorio / 25% votacion especial).
## - Pantalla de Cola individual, Pantalla de Votacion (4 combos o 2 pasos), HUD dinamico y Fin de Partida.

const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const LASER_TRACER_SCRIPT := preload("res://scripts/laser_tracer.gd")

var local_player_name: String = "Jugador"
var selected_mode_id: String = "ffa"
var selected_lan_map_id: String = "" # vacio = aleatorio
var selected_lan_mech_id: String = "" # vacio = aleatorio
var selected_lan_fill_bots: bool = false # apagado por defecto en modo local

# Estado de servidor
var _is_dedicated_server := false
var _is_lan_host := false
var _is_online_mode := false
var _next_room_id := 1
var _rooms: Array[MatchRoom] = []
var _peer_to_room: Dictionary = {}   # peer_id -> MatchRoom
var _peer_names: Dictionary = {}     # peer_id -> String
var _peer_modes: Dictionary = {}     # peer_id -> mode_id
var _lan_room: MatchRoom = null
var _lan_room_name := ""
var _lan_hosted_port := NetworkConfig.LAN_GAME_PORT

var _cfg_queue_seconds: float = NetworkConfig.QUEUE_MAX_SECONDS
var _cfg_warmup_seconds: float = NetworkConfig.WARMUP_SECONDS

# Estado de cliente
var _in_queue := false
var _in_vote := false
var _vote_countdown := 0.0
var _vote_option_labels: Array[String] = []
var _selected_vote_idx := -1
var _queue_personal_elapsed := 0.0
var _in_game := false
var _is_paused := false
var _is_match_over := false
var _active_mode_id := "ffa"
var _active_map_id := "glitch_arena"
var _active_mechanic_id := "none"
var _damage_flash_alpha := 0.0
var _kill_toast_timer := 0.0
var _local_streak_toast := 0
var _scoreboard_timer := 0.0
var _kill_feed: Array[String] = []
var _connected_label := ""
enum MenuStep { HOME, ONLINE, LOCAL }
enum LocalWizardStep { HOME_CHOICE, STEP_1_MODE, STEP_2_MAP, STEP_3_OPTIONS, JOIN_LAN }

var _hp_fill_style: StyleBoxFlat = null
var _online_mode_cards: Dictionary = {} # mode_id -> Button
var _online_mode_arts: Dictionary = {}  # mode_id -> ModeArtWidget
var _local_mode_cards: Dictionary = {}  # mode_id -> Button
var _local_mode_arts: Dictionary = {}   # mode_id -> ModeArtWidget
var _local_map_cards: Dictionary = {}   # map_key -> Button
var _local_map_arts: Dictionary = {}    # map_key -> ModeArtWidget
var _local_mech_cards: Dictionary = {}  # mech_key -> Button

var _current_menu_step: MenuStep = MenuStep.HOME
var _is_local_create_tab: bool = true
var _local_wizard_step: LocalWizardStep = LocalWizardStep.HOME_CHOICE
var _local_step_header_lbl: Label = null
var _local_breadcrumb_row: HBoxContainer = null
var _local_crumb_btns: Array[Button] = []
var _local_choice_box: VBoxContainer = null
var _local_step1_box: VBoxContainer = null
var _local_step2_box: VBoxContainer = null
var _local_step3_box: VBoxContainer = null
var _local_join_box: VBoxContainer = null
var _local_mode_grid: GridContainer = null
var _local_map_grid: GridContainer = null
var _local_mech_grid: GridContainer = null
var _local_mech_desc_lbl: Label = null
var _local_bots_card_btn: Button = null
var _local_bots_title_lbl: Label = null
var _local_bots_sub_lbl: Label = null
var _local_summary_lbl: Label = null
var _local_choice_create_btn: Button = null
var _local_choice_join_btn: Button = null
var _local_choice_join_title: Label = null
var _local_step1_next_btn: Button = null
var _local_step2_next_btn: Button = null
var _local_step3_start_btn: Button = null

var touch_controls: TouchControls = null
var _topbar_touch_btn: Button = null
var _pause_touch_btn: Button = null
var _device_badge_label: Label = null

@onready var arena: Node3D = $Arena
@onready var lobby_camera: Camera3D = $LobbyCamera
@onready var players_container: Node3D = $Players
@onready var effects_container: Node3D = $Effects
@onready var vfx_manager: VFXManager = $VFXManager
@onready var sound_fx: SoundFX = $SoundFX
@onready var rooms_container: Node = $Rooms
@onready var lan_discovery: LanDiscovery = $LanDiscovery
@onready var ui_layer: CanvasLayer = $UI

# UI Menu Principal (Separado por pasos)
@onready var lobby_panel: Control = $UI/LobbyPanel
@onready var name_input: LineEdit = $UI/LobbyPanel/TopBar/HBox/NameInput

@onready var step_home: PanelContainer = $UI/LobbyPanel/StepWrapper/StepHome
@onready var go_online_card: Button = $UI/LobbyPanel/StepWrapper/StepHome/VBox/GoOnlineCard
@onready var go_local_card: Button = $UI/LobbyPanel/StepWrapper/StepHome/VBox/GoLocalCard
@onready var quit_game_button: Button = $UI/LobbyPanel/StepWrapper/StepHome/VBox/QuitGameButton

@onready var step_online: PanelContainer = $UI/LobbyPanel/StepWrapper/StepOnline
@onready var mode_grid: GridContainer = $UI/LobbyPanel/StepWrapper/StepOnline/VBox/ModeGrid
@onready var back_from_online_btn: Button = $UI/LobbyPanel/StepWrapper/StepOnline/VBox/ActionsRow/BackFromOnlineButton
@onready var play_online_button: Button = $UI/LobbyPanel/StepWrapper/StepOnline/VBox/ActionsRow/PlayOnlineButton

@onready var step_local: PanelContainer = $UI/LobbyPanel/StepWrapper/StepLocal
@onready var tab_create_btn: Button = $UI/LobbyPanel/StepWrapper/StepLocal/VBox/TabRow/TabCreateButton
@onready var tab_join_btn: Button = $UI/LobbyPanel/StepWrapper/StepLocal/VBox/TabRow/TabJoinButton
@onready var create_tab: VBoxContainer = $UI/LobbyPanel/StepWrapper/StepLocal/VBox/CreateTab
@onready var join_tab: VBoxContainer = $UI/LobbyPanel/StepWrapper/StepLocal/VBox/JoinTab
@onready var mode_option: OptionButton = $UI/LobbyPanel/StepWrapper/StepLocal/VBox/CreateTab/ModeOption
@onready var mode_desc_label: Label = $UI/LobbyPanel/StepWrapper/StepLocal/VBox/CreateTab/ModeDescLabel
@onready var lan_map_option: OptionButton = $UI/LobbyPanel/StepWrapper/StepLocal/VBox/CreateTab/LanPickRow/LanMapOption
@onready var lan_mech_option: OptionButton = $UI/LobbyPanel/StepWrapper/StepLocal/VBox/CreateTab/LanPickRow/LanMechOption
@onready var lan_bots_button: Button = $UI/LobbyPanel/StepWrapper/StepLocal/VBox/CreateTab/LanBotsButton
@onready var create_lan_button: Button = $UI/LobbyPanel/StepWrapper/StepLocal/VBox/CreateTab/CreateLanButton
@onready var lan_rooms_container: VBoxContainer = $UI/LobbyPanel/StepWrapper/StepLocal/VBox/JoinTab/LanScroll/LanRoomsList
@onready var lan_empty_label: Label = $UI/LobbyPanel/StepWrapper/StepLocal/VBox/JoinTab/LanEmptyLabel
@onready var back_from_local_btn: Button = $UI/LobbyPanel/StepWrapper/StepLocal/VBox/BackFromLocalButton

@onready var cancel_button: Button = $UI/LobbyPanel/StepWrapper/StatusCard/HBox/CancelButton
@onready var status_label: Label = $UI/LobbyPanel/StepWrapper/StatusCard/HBox/StatusLabel

# UI Pantalla de Cola Online
@onready var queue_panel: Control = $UI/QueuePanel
@onready var queue_room_label: Label = $UI/QueuePanel/CenterContainer/Card/VBox/QueueRoomLabel
@onready var queue_timer_label: Label = $UI/QueuePanel/CenterContainer/Card/VBox/QueueTimerLabel
@onready var queue_players_label: Label = $UI/QueuePanel/CenterContainer/Card/VBox/QueuePlayersLabel
@onready var queue_cancel_button: Button = $UI/QueuePanel/CenterContainer/Card/VBox/QueueCancelButton

# UI Pantalla de Votacion Especial
@onready var vote_panel: Control = $UI/VotePanel
@onready var vote_title_label: Label = $UI/VotePanel/CenterContainer/Card/VBox/VoteTitleLabel
@onready var vote_timer_label: Label = $UI/VotePanel/CenterContainer/Card/VBox/VoteTimerLabel
@onready var vote_buttons_box: VBoxContainer = $UI/VotePanel/CenterContainer/Card/VBox/VoteButtonsBox

# UI HUD
@onready var hud: Control = $UI/HUD
@onready var damage_flash: ColorRect = $UI/HUD/DamageFlash
@onready var crosshair: CrosshairWidget = $UI/HUD/Crosshair
@onready var kill_toast_label: Label = $UI/HUD/KillToastLabel
@onready var match_banner_panel: PanelContainer = $UI/HUD/MatchBannerPanel
@onready var match_banner_label: Label = $UI/HUD/MatchBannerPanel/MatchBannerLabel
@onready var role_label: Label = $UI/HUD/TopLeftPanel/VBox/RoleLabel
@onready var map_mech_label: Label = $UI/HUD/TopLeftPanel/VBox/MapMechLabel
@onready var mode_hud_label: Label = $UI/HUD/TopLeftPanel/VBox/ModeHudLabel
@onready var net_info_label: Label = $UI/HUD/TopLeftPanel/VBox/NetInfoLabel
@onready var score_label: Label = $UI/HUD/TopLeftPanel/VBox/ScoreLabel
@onready var scoreboard_label: Label = $UI/HUD/TopRightPanel/VBox/ScoreboardLabel
@onready var kill_feed_label: Label = $UI/HUD/TopRightPanel/VBox/KillFeedLabel
@onready var health_bar: ProgressBar = $UI/HUD/BottomLeftPanel/VBox/HealthBar
@onready var health_label: Label = $UI/HUD/BottomLeftPanel/VBox/HealthLabel
@onready var status_buff_label: Label = $UI/HUD/BottomLeftPanel/VBox/StatusBuffLabel
@onready var bottom_left_panel: PanelContainer = $UI/HUD/BottomLeftPanel
@onready var controls_hint_label: Label = $UI/HUD/ControlsHint
@onready var respawn_label: Label = $UI/HUD/RespawnLabel

# UI Pausa
@onready var pause_menu: Control = $UI/PauseMenu
@onready var resume_button: Button = $UI/PauseMenu/Card/VBox/ResumeButton
@onready var disconnect_button: Button = $UI/PauseMenu/Card/VBox/DisconnectButton

# UI Fin de Partida
@onready var match_over_menu: Control = $UI/MatchOverMenu
@onready var match_over_winner_label: Label = $UI/MatchOverMenu/Card/VBox/WinnerLabel
@onready var match_over_board_label: Label = $UI/MatchOverMenu/Card/VBox/FinalBoardLabel
@onready var match_over_awards_label: Label = $UI/MatchOverMenu/Card/VBox/AwardsLabel
@onready var play_again_button: Button = $UI/MatchOverMenu/Card/VBox/PlayAgainButton
@onready var match_over_exit_button: Button = $UI/MatchOverMenu/Card/VBox/ExitMenuButton


func _ready() -> void:
	randomize()
	TouchControls.ensure_input_mappings()
	name_input.text = "Jugador_%d" % randi_range(100, 999)
	_setup_multiplatform_controls()
	_populate_mode_selector()
	if DisplayServer.get_name() != "headless":
		UIThemeStyler.apply_commercial_theme(ui_layer)
		lobby_camera.fov = 52.0
		var attrs := CameraAttributesPractical.new()
		attrs.dof_blur_far_enabled = true
		attrs.dof_blur_far_distance = 60.0
		attrs.dof_blur_far_transition = 30.0
		attrs.dof_blur_amount = 0.06
		lobby_camera.attributes = attrs
		lobby_camera.h_offset = -5.0
	_hp_fill_style = health_bar.get_theme_stylebox("fill").duplicate() as StyleBoxFlat
	health_bar.add_theme_stylebox_override("fill", _hp_fill_style)

	go_online_card.pressed.connect(_on_go_online_pressed)
	go_local_card.pressed.connect(_on_go_local_pressed)
	quit_game_button.pressed.connect(_on_quit_game_pressed)
	back_from_online_btn.pressed.connect(_on_back_to_home_pressed)
	back_from_local_btn.pressed.connect(_on_back_to_home_pressed)
	tab_create_btn.pressed.connect(_set_local_tab.bind(true))
	tab_join_btn.pressed.connect(_set_local_tab.bind(false))

	mode_option.item_selected.connect(_on_mode_selected)
	lan_map_option.item_selected.connect(_on_lan_map_selected)
	lan_mech_option.item_selected.connect(_on_lan_mech_selected)
	lan_bots_button.toggled.connect(_on_lan_bots_toggled)
	_on_lan_bots_toggled(false)
	play_online_button.pressed.connect(_on_play_online_pressed)
	create_lan_button.pressed.connect(_on_create_lan_pressed)
	cancel_button.pressed.connect(_on_cancel_connect_pressed)
	queue_cancel_button.pressed.connect(_on_cancel_connect_pressed)
	resume_button.pressed.connect(_on_resume_pressed)
	disconnect_button.pressed.connect(_on_disconnect_pressed)
	play_again_button.pressed.connect(_on_play_again_pressed)
	match_over_exit_button.pressed.connect(_on_disconnect_pressed)
	lan_discovery.rooms_updated.connect(_on_lan_rooms_updated)

	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	var user_args := OS.get_cmdline_user_args()
	if "--dedicated" in user_args:
		_apply_dedicated_args(user_args)
		_start_dedicated_server(_extract_int_arg(user_args, "--port=", NetworkConfig.ONLINE_SERVER_PORT))
		return

	_set_menu_step(MenuStep.HOME)
	_set_local_tab(true)
	_show_lobby("Selecciona Jugar Online o Modo Local / LAN para comenzar.")


func _populate_mode_selector() -> void:
	_build_local_wizard_ui()

	mode_option.clear()
	for ch in mode_grid.get_children():
		ch.queue_free()
	_online_mode_cards.clear()
	_online_mode_arts.clear()

	if _local_mode_grid:
		for ch in _local_mode_grid.get_children():
			ch.queue_free()
	_local_mode_cards.clear()
	_local_mode_arts.clear()

	for i in range(GameCatalog.MODE_ORDER.size()):
		var mid: String = GameCatalog.MODE_ORDER[i]
		var mdef: Dictionary = GameCatalog.MODES[mid]
		mode_option.add_item(str(mdef["name"]), i)

		var online_card := _build_illustrated_mode_card(mid, mdef, _online_mode_arts)
		mode_grid.add_child(online_card)
		_online_mode_cards[mid] = online_card

		if _local_mode_grid:
			var local_card := _build_illustrated_mode_card(mid, mdef, _local_mode_arts)
			_local_mode_grid.add_child(local_card)
			_local_mode_cards[mid] = local_card

	# Selector de Mapa para Modo Local (con vista previa 3D en vivo en el fondo del menu)
	lan_map_option.clear()
	lan_map_option.add_item("Mapa: Aleatorio", 0)
	for i in range(GameCatalog.MAP_IDS.size()):
		var mp_id: String = GameCatalog.MAP_IDS[i]
		lan_map_option.add_item("Mapa: %s" % GameCatalog.get_map_name(mp_id), i + 1)
	lan_map_option.select(0)

	# Selector de Mecanica para Modo Local
	lan_mech_option.clear()
	lan_mech_option.add_item("Mecanica: Aleatoria", 0)
	for i in range(GameCatalog.MECHANIC_IDS.size()):
		var mc_id: String = GameCatalog.MECHANIC_IDS[i]
		lan_mech_option.add_item(GameCatalog.get_mechanic_name(mc_id), i + 1)
	lan_mech_option.select(0)

	mode_option.select(0)
	_on_mode_selected(0)
	_on_lan_map_selected(0)
	_on_lan_mech_selected(0)


func _build_illustrated_mode_card(mid: String, mdef: Dictionary, art_dict: Dictionary) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(308, 86)
	btn.theme_type_variation = &"CardButton"
	btn.pressed.connect(_select_mode_by_id.bind(mid))

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10.0
	row.offset_top = 8.0
	row.offset_right = -12.0
	row.offset_bottom = -8.0
	row.add_theme_constant_override("separation", 12)
	btn.add_child(row)

	var art := ModeArtWidget.new()
	art.custom_minimum_size = Vector2(78, 68)
	art.setup("mode", mid, mid == selected_mode_id)
	row.add_child(art)
	art_dict[mid] = art

	var inner := VBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.alignment = BoxContainer.ALIGNMENT_CENTER
	inner.add_theme_constant_override("separation", 3)
	row.add_child(inner)

	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(top_row)

	var title := Label.new()
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", UIThemeStyler.TEXT_MAIN)
	title.text = str(mdef["short"])
	top_row.add_child(title)

	var badge := Label.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.theme_type_variation = &"HeaderLabel"
	var tp: int = int(mdef["target_players"])
	if bool(mdef["is_zombies"]):
		badge.text = "1-%d CO-OP" % tp
	elif mid == "team_battle":
		badge.text = "4 vs 4"
	else:
		badge.text = "%d JUG." % tp
	top_row.add_child(badge)

	var desc := Label.new()
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc.theme_type_variation = &"MutedLabel"
	desc.add_theme_font_size_override("font_size", 11)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.text = str(mdef["desc"])
	inner.add_child(desc)

	return btn


func _build_local_wizard_ui() -> void:
	if _local_choice_box != null:
		return

	step_local.custom_minimum_size = Vector2(640, 0)
	var root_vbox := get_node_or_null("UI/LobbyPanel/StepWrapper/StepLocal/VBox") as VBoxContainer
	if root_vbox == null:
		return
	root_vbox.add_theme_constant_override("separation", 10)

	_local_step_header_lbl = root_vbox.get_node_or_null("LocalStepHeader") as Label
	var old_tab_row := root_vbox.get_node_or_null("TabRow") as Control
	if old_tab_row:
		old_tab_row.visible = false
	create_tab.visible = false
	back_from_local_btn.visible = false

	# --- Barra de Progreso de 3 Pasos (visible al configurar partida local) ---
	_local_breadcrumb_row = HBoxContainer.new()
	_local_breadcrumb_row.add_theme_constant_override("separation", 8)
	root_vbox.add_child(_local_breadcrumb_row)

	var step_titles: Array[String] = ["1. Modo de Juego", "2. Mapa 3D", "3. Mecánica y Bots"]
	var step_enums: Array[LocalWizardStep] = [
		LocalWizardStep.STEP_1_MODE,
		LocalWizardStep.STEP_2_MAP,
		LocalWizardStep.STEP_3_OPTIONS,
	]
	_local_crumb_btns.clear()
	for i in range(3):
		var cbtn := Button.new()
		cbtn.custom_minimum_size = Vector2(0, 32)
		cbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cbtn.text = step_titles[i]
		cbtn.pressed.connect(_set_local_wizard_step.bind(step_enums[i]))
		_local_breadcrumb_row.add_child(cbtn)
		_local_crumb_btns.append(cbtn)

	# --- PANTALLA 0: Crear Partida Local arriba + Lista de Partidas LAN Disponibles directamente abajo ---
	_local_choice_box = VBoxContainer.new()
	_local_choice_box.add_theme_constant_override("separation", 10)
	root_vbox.add_child(_local_choice_box)

	_local_choice_create_btn = _build_local_action_card(
		"create_lan",
		"CREAR PARTIDA LOCAL (PASO A PASO)",
		"Elige el modo, el mapa 3D, la mecánica y si deseas jugar solo, con amigos o con Bots IA."
	)
	_local_choice_create_btn.pressed.connect(_set_local_wizard_step.bind(LocalWizardStep.STEP_1_MODE))
	_local_choice_box.add_child(_local_choice_create_btn)

	var lan_sep := HSeparator.new()
	_local_choice_box.add_child(lan_sep)

	var lan_hdr_row := HBoxContainer.new()
	lan_hdr_row.add_theme_constant_override("separation", 10)
	_local_choice_box.add_child(lan_hdr_row)

	var lan_hdr_title := Label.new()
	lan_hdr_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lan_hdr_title.theme_type_variation = &"HeaderLabel"
	lan_hdr_title.text = "PARTIDAS DISPONIBLES EN TU RED WI-FI / LAN"
	lan_hdr_row.add_child(lan_hdr_title)

	_local_choice_join_title = Label.new()
	_local_choice_join_title.theme_type_variation = &"MutedLabel"
	_local_choice_join_title.text = "● Buscando partidas..."
	lan_hdr_row.add_child(_local_choice_join_title)

	if join_tab.get_parent() != _local_choice_box:
		join_tab.get_parent().remove_child(join_tab)
		_local_choice_box.add_child(join_tab)
	join_tab.visible = true

	var back_home_btn := Button.new()
	back_home_btn.custom_minimum_size = Vector2(140, 40)
	back_home_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back_home_btn.theme_type_variation = &"GhostButton"
	back_home_btn.text = "← Volver al Inicio"
	back_home_btn.pressed.connect(_on_back_to_home_pressed)
	_local_choice_box.add_child(back_home_btn)

	# --- PASO 1 DE 3: Seleccion Visual de Modo de Juego ---
	_local_step1_box = VBoxContainer.new()
	_local_step1_box.add_theme_constant_override("separation", 10)
	root_vbox.add_child(_local_step1_box)

	_local_mode_grid = GridContainer.new()
	_local_mode_grid.columns = 2
	_local_mode_grid.add_theme_constant_override("h_separation", 10)
	_local_mode_grid.add_theme_constant_override("v_separation", 10)
	_local_step1_box.add_child(_local_mode_grid)

	var s1_nav := HBoxContainer.new()
	s1_nav.add_theme_constant_override("separation", 10)
	_local_step1_box.add_child(s1_nav)

	var s1_back := Button.new()
	s1_back.custom_minimum_size = Vector2(130, 44)
	s1_back.theme_type_variation = &"GhostButton"
	s1_back.text = "← Volver"
	s1_back.pressed.connect(_set_local_wizard_step.bind(LocalWizardStep.HOME_CHOICE))
	s1_nav.add_child(s1_back)

	_local_step1_next_btn = Button.new()
	_local_step1_next_btn.custom_minimum_size = Vector2(0, 44)
	_local_step1_next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_local_step1_next_btn.theme_type_variation = &"PrimaryButton"
	_local_step1_next_btn.text = "SIGUIENTE: ELEGIR MAPA →"
	_local_step1_next_btn.pressed.connect(_set_local_wizard_step.bind(LocalWizardStep.STEP_2_MAP))
	s1_nav.add_child(_local_step1_next_btn)

	# --- PASO 2 DE 3: Seleccion Visual de Mapa 3D ---
	_local_step2_box = VBoxContainer.new()
	_local_step2_box.add_theme_constant_override("separation", 10)
	root_vbox.add_child(_local_step2_box)

	_local_map_grid = GridContainer.new()
	_local_map_grid.columns = 2
	_local_map_grid.add_theme_constant_override("h_separation", 10)
	_local_map_grid.add_theme_constant_override("v_separation", 10)
	_local_step2_box.add_child(_local_map_grid)

	_local_map_cards.clear()
	_local_map_arts.clear()
	_add_local_map_card("", 0, "random", "Mapa Aleatorio", "Elige al azar uno de los 4 escenarios 3D al iniciar.")
	for i in range(GameCatalog.MAP_IDS.size()):
		var mp_id: String = GameCatalog.MAP_IDS[i]
		var mp_def: Dictionary = GameCatalog.MAPS[mp_id]
		_add_local_map_card(mp_id, i + 1, mp_id, str(mp_def["name"]), str(mp_def["desc"]))

	var s2_nav := HBoxContainer.new()
	s2_nav.add_theme_constant_override("separation", 10)
	_local_step2_box.add_child(s2_nav)

	var s2_back := Button.new()
	s2_back.custom_minimum_size = Vector2(145, 44)
	s2_back.theme_type_variation = &"GhostButton"
	s2_back.text = "← Paso 1: Modo"
	s2_back.pressed.connect(_set_local_wizard_step.bind(LocalWizardStep.STEP_1_MODE))
	s2_nav.add_child(s2_back)

	_local_step2_next_btn = Button.new()
	_local_step2_next_btn.custom_minimum_size = Vector2(0, 44)
	_local_step2_next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_local_step2_next_btn.theme_type_variation = &"PrimaryButton"
	_local_step2_next_btn.text = "SIGUIENTE: MECÁNICA Y BOTS →"
	_local_step2_next_btn.pressed.connect(_set_local_wizard_step.bind(LocalWizardStep.STEP_3_OPTIONS))
	s2_nav.add_child(_local_step2_next_btn)

	# --- PASO 3 DE 3: Mecanica Especial + Switch de Bots IA + Resumen ---
	_local_step3_box = VBoxContainer.new()
	_local_step3_box.add_theme_constant_override("separation", 9)
	root_vbox.add_child(_local_step3_box)

	var mech_hdr := Label.new()
	mech_hdr.theme_type_variation = &"HeaderLabel"
	mech_hdr.text = "MECÁNICA ESPECIAL DE LA PARTIDA"
	_local_step3_box.add_child(mech_hdr)

	_local_mech_grid = GridContainer.new()
	_local_mech_grid.columns = 4
	_local_mech_grid.add_theme_constant_override("h_separation", 8)
	_local_mech_grid.add_theme_constant_override("v_separation", 8)
	_local_step3_box.add_child(_local_mech_grid)

	_local_mech_cards.clear()
	_add_local_mech_card("", 0, "Aleatoria")
	for i in range(GameCatalog.MECHANIC_IDS.size()):
		var mc_id: String = GameCatalog.MECHANIC_IDS[i]
		var short_name := "Clásico" if mc_id == "none" else GameCatalog.get_mechanic_name(mc_id)
		_add_local_mech_card(mc_id, i + 1, short_name)

	_local_mech_desc_lbl = Label.new()
	_local_mech_desc_lbl.theme_type_variation = &"MutedLabel"
	_local_mech_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_local_step3_box.add_child(_local_mech_desc_lbl)

	var bots_hdr := Label.new()
	bots_hdr.theme_type_variation = &"HeaderLabel"
	bots_hdr.text = "OPONENTES CONTROLADOS POR IA"
	_local_step3_box.add_child(bots_hdr)

	_local_bots_card_btn = Button.new()
	_local_bots_card_btn.custom_minimum_size = Vector2(0, 62)
	_local_bots_card_btn.theme_type_variation = &"CardButton"
	_local_bots_card_btn.pressed.connect(func() -> void:
		_on_lan_bots_toggled(not selected_lan_fill_bots)
	)
	_local_step3_box.add_child(_local_bots_card_btn)

	var bots_inner := VBoxContainer.new()
	bots_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bots_inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bots_inner.offset_left = 14.0
	bots_inner.offset_top = 8.0
	bots_inner.offset_right = -14.0
	bots_inner.offset_bottom = -8.0
	bots_inner.alignment = BoxContainer.ALIGNMENT_CENTER
	bots_inner.add_theme_constant_override("separation", 2)
	_local_bots_card_btn.add_child(bots_inner)

	_local_bots_title_lbl = Label.new()
	_local_bots_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_local_bots_title_lbl.add_theme_font_size_override("font_size", 15)
	_local_bots_title_lbl.add_theme_color_override("font_color", UIThemeStyler.TEXT_MAIN)
	bots_inner.add_child(_local_bots_title_lbl)

	_local_bots_sub_lbl = Label.new()
	_local_bots_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_local_bots_sub_lbl.theme_type_variation = &"MutedLabel"
	_local_bots_sub_lbl.add_theme_font_size_override("font_size", 11)
	bots_inner.add_child(_local_bots_sub_lbl)

	_local_summary_lbl = Label.new()
	_local_summary_lbl.theme_type_variation = &"HeaderLabel"
	_local_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_local_step3_box.add_child(_local_summary_lbl)

	var s3_nav := HBoxContainer.new()
	s3_nav.add_theme_constant_override("separation", 10)
	_local_step3_box.add_child(s3_nav)

	var s3_back := Button.new()
	s3_back.custom_minimum_size = Vector2(145, 46)
	s3_back.theme_type_variation = &"GhostButton"
	s3_back.text = "← Paso 2: Mapa"
	s3_back.pressed.connect(_set_local_wizard_step.bind(LocalWizardStep.STEP_2_MAP))
	s3_nav.add_child(s3_back)

	_local_step3_start_btn = Button.new()
	_local_step3_start_btn.custom_minimum_size = Vector2(0, 46)
	_local_step3_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_local_step3_start_btn.theme_type_variation = &"PrimaryButton"
	_local_step3_start_btn.text = "¡CREAR E INICIAR PARTIDA!"
	_local_step3_start_btn.pressed.connect(_on_create_lan_pressed)
	s3_nav.add_child(_local_step3_start_btn)

	_set_local_wizard_step(LocalWizardStep.HOME_CHOICE)


func _build_local_action_card(act_id: String, title_txt: String, sub_txt: String) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 88)
	btn.theme_type_variation = &"CardButton"

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 14.0
	row.offset_top = 10.0
	row.offset_right = -14.0
	row.offset_bottom = -10.0
	row.add_theme_constant_override("separation", 14)
	btn.add_child(row)

	var art := ModeArtWidget.new()
	art.custom_minimum_size = Vector2(76, 66)
	art.setup("action", act_id, act_id == "create_lan")
	row.add_child(art)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 4)
	row.add_child(vbox)

	var t_lbl := Label.new()
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t_lbl.theme_type_variation = &"TitleLabel"
	t_lbl.add_theme_font_size_override("font_size", 17)
	t_lbl.text = title_txt
	vbox.add_child(t_lbl)
	if act_id == "join_lan":
		_local_choice_join_title = t_lbl

	var s_lbl := Label.new()
	s_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s_lbl.theme_type_variation = &"MutedLabel"
	s_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s_lbl.text = sub_txt
	vbox.add_child(s_lbl)

	return btn


func _add_local_map_card(map_key: String, opt_idx: int, art_id: String, title_txt: String, desc_txt: String) -> void:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(308, 82)
	btn.theme_type_variation = &"CardButton"
	btn.pressed.connect(func() -> void:
		lan_map_option.select(opt_idx)
		_on_lan_map_selected(opt_idx)
	)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10.0
	row.offset_top = 8.0
	row.offset_right = -12.0
	row.offset_bottom = -8.0
	row.add_theme_constant_override("separation", 12)
	btn.add_child(row)

	var art := ModeArtWidget.new()
	art.custom_minimum_size = Vector2(74, 64)
	art.setup("map", art_id, map_key == selected_lan_map_id)
	row.add_child(art)
	_local_map_arts[map_key] = art

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 3)
	row.add_child(vbox)

	var t_lbl := Label.new()
	t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t_lbl.add_theme_font_size_override("font_size", 14)
	t_lbl.add_theme_color_override("font_color", UIThemeStyler.TEXT_MAIN)
	t_lbl.text = title_txt
	vbox.add_child(t_lbl)

	var d_lbl := Label.new()
	d_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d_lbl.theme_type_variation = &"MutedLabel"
	d_lbl.add_theme_font_size_override("font_size", 11)
	d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d_lbl.text = desc_txt
	vbox.add_child(d_lbl)

	_local_map_grid.add_child(btn)
	_local_map_cards[map_key] = btn


func _add_local_mech_card(mech_key: String, opt_idx: int, label_txt: String) -> void:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(142, 40)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.theme_type_variation = &"CardButton"
	btn.text = label_txt
	btn.pressed.connect(func() -> void:
		lan_mech_option.select(opt_idx)
		_on_lan_mech_selected(opt_idx)
	)
	_local_mech_grid.add_child(btn)
	_local_mech_cards[mech_key] = btn


func _set_local_wizard_step(wstep: LocalWizardStep) -> void:
	_local_wizard_step = wstep
	_is_local_create_tab = (wstep != LocalWizardStep.JOIN_LAN)

	if _local_choice_box:
		_local_choice_box.visible = (wstep == LocalWizardStep.HOME_CHOICE)
	if _local_step1_box:
		_local_step1_box.visible = (wstep == LocalWizardStep.STEP_1_MODE)
	if _local_step2_box:
		_local_step2_box.visible = (wstep == LocalWizardStep.STEP_2_MAP)
	if _local_step3_box:
		_local_step3_box.visible = (wstep == LocalWizardStep.STEP_3_OPTIONS)
	if _local_join_box:
		_local_join_box.visible = (wstep == LocalWizardStep.JOIN_LAN)

	var in_create_flow := wstep in [
		LocalWizardStep.STEP_1_MODE,
		LocalWizardStep.STEP_2_MAP,
		LocalWizardStep.STEP_3_OPTIONS,
	]
	if _local_breadcrumb_row:
		_local_breadcrumb_row.visible = in_create_flow
		var active_idx := 0
		if wstep == LocalWizardStep.STEP_2_MAP:
			active_idx = 1
		elif wstep == LocalWizardStep.STEP_3_OPTIONS:
			active_idx = 2
		for i in range(_local_crumb_btns.size()):
			_local_crumb_btns[i].theme_type_variation = &"SelectedCardButton" if i == active_idx else &"CardButton"

	if _local_step_header_lbl:
		match wstep:
			LocalWizardStep.HOME_CHOICE:
				_local_step_header_lbl.text = "MODO LOCAL / RED LAN"
			LocalWizardStep.STEP_1_MODE:
				_local_step_header_lbl.text = "CREAR PARTIDA LOCAL  •  PASO 1 DE 3: ELIGE EL MODO DE JUEGO"
			LocalWizardStep.STEP_2_MAP:
				_local_step_header_lbl.text = "CREAR PARTIDA LOCAL  •  PASO 2 DE 3: ELIGE EL MAPA 3D"
			LocalWizardStep.STEP_3_OPTIONS:
				_local_step_header_lbl.text = "CREAR PARTIDA LOCAL  •  PASO 3 DE 3: MECÁNICA Y BOTS IA"
			LocalWizardStep.JOIN_LAN:
				_local_step_header_lbl.text = "MODO LOCAL / RED LAN"

	_refresh_local_summary()
	if step_local.visible:
		_grab_active_menu_focus()


func _refresh_local_summary() -> void:
	if _local_summary_lbl == null:
		return
	var m_short := str(GameCatalog.get_mode(selected_mode_id)["short"])
	var mp_name := "Aleatorio" if selected_lan_map_id.is_empty() else GameCatalog.get_map_name(selected_lan_map_id)
	var mc_name := "Aleatoria" if selected_lan_mech_id.is_empty() else GameCatalog.get_mechanic_name(selected_lan_mech_id)
	var bots_txt := "Con Bots IA" if selected_lan_fill_bots else "Sin Bots (Solo Humanos)"
	_local_summary_lbl.text = "RESUMEN:  %s   •   Mapa: %s   •   Mecánica: %s   •   %s" % [
		m_short, mp_name, mc_name, bots_txt
	]


func _select_mode_by_id(mid: String) -> void:
	var idx := GameCatalog.MODE_ORDER.find(mid)
	if idx >= 0:
		mode_option.select(idx)
		_on_mode_selected(idx)


func _set_menu_step(step: MenuStep) -> void:
	_current_menu_step = step
	step_home.visible = (step == MenuStep.HOME)
	step_online.visible = (step == MenuStep.ONLINE)
	step_local.visible = (step == MenuStep.LOCAL)
	_grab_active_menu_focus()


func _set_local_tab(is_create: bool) -> void:
	_is_local_create_tab = is_create
	tab_create_btn.theme_type_variation = &"SelectedCardButton" if is_create else &"CardButton"
	tab_join_btn.theme_type_variation = &"CardButton" if is_create else &"SelectedCardButton"
	if step_local.visible:
		_set_local_wizard_step(LocalWizardStep.STEP_1_MODE if is_create else LocalWizardStep.JOIN_LAN)


func _on_go_online_pressed() -> void:
	_set_menu_step(MenuStep.ONLINE)


func _on_go_local_pressed() -> void:
	_set_local_wizard_step(LocalWizardStep.HOME_CHOICE)
	_set_menu_step(MenuStep.LOCAL)


func _on_back_to_home_pressed() -> void:
	_set_menu_step(MenuStep.HOME)


func _on_quit_game_pressed() -> void:
	get_tree().quit()


func _on_lan_map_selected(index: int) -> void:
	if index <= 0:
		selected_lan_map_id = ""
	else:
		selected_lan_map_id = GameCatalog.MAP_IDS[index - 1]
		# Vista previa inmediata del mapa seleccionado en el fondo 3D del menu
		if not _in_game and not _is_dedicated_server and arena.current_map_id != selected_lan_map_id:
			var mdef := GameCatalog.get_mode(selected_mode_id)
			arena.build_map(selected_lan_map_id, 1.0, bool(mdef["is_zombies"]), bool(mdef["is_br"]))

	for mkey: String in _local_map_cards.keys():
		var card: Button = _local_map_cards[mkey]
		var sel := (mkey == selected_lan_map_id)
		if is_instance_valid(card):
			card.theme_type_variation = &"SelectedCardButton" if sel else &"CardButton"
		if _local_map_arts.has(mkey):
			var art: ModeArtWidget = _local_map_arts[mkey]
			if is_instance_valid(art):
				art.is_selected = sel

	_refresh_local_summary()
	_update_showcase_caption()


func _on_lan_mech_selected(index: int) -> void:
	if index <= 0:
		selected_lan_mech_id = ""
	else:
		selected_lan_mech_id = GameCatalog.MECHANIC_IDS[index - 1]
		if not _in_game and not _is_dedicated_server:
			arena.set_blackout(selected_lan_mech_id == "neon_blackout")

	for kkey: String in _local_mech_cards.keys():
		var card: Button = _local_mech_cards[kkey]
		if is_instance_valid(card):
			card.theme_type_variation = &"SelectedCardButton" if kkey == selected_lan_mech_id else &"CardButton"

	if _local_mech_desc_lbl:
		if selected_lan_mech_id.is_empty():
			_local_mech_desc_lbl.text = "Aleatoria: Se elegirá una mecánica al azar al iniciar la partida."
		elif GameCatalog.MECHANICS.has(selected_lan_mech_id):
			var mc_def: Dictionary = GameCatalog.MECHANICS[selected_lan_mech_id]
			_local_mech_desc_lbl.text = "%s: %s" % [str(mc_def["name"]), str(mc_def["desc"])]

	_refresh_local_summary()


func _on_lan_bots_toggled(toggled_on: bool) -> void:
	selected_lan_fill_bots = toggled_on
	if is_instance_valid(lan_bots_button):
		lan_bots_button.set_pressed_no_signal(toggled_on)
		lan_bots_button.text = "Rellenar con Bots IA: ACTIVADO" if toggled_on else "Rellenar con Bots IA: DESACTIVADO"
		lan_bots_button.theme_type_variation = &"SelectedCardButton" if toggled_on else &"CardButton"
	if is_instance_valid(_local_bots_card_btn):
		_local_bots_card_btn.theme_type_variation = &"SelectedCardButton" if toggled_on else &"CardButton"
	if _local_bots_title_lbl:
		_local_bots_title_lbl.text = "Rellenar con Bots IA: ACTIVADO" if toggled_on else "Rellenar con Bots IA: DESACTIVADO (Por Defecto)"
	if _local_bots_sub_lbl:
		_local_bots_sub_lbl.text = (
			"La partida se completará con Bots IA (si entra un amigo por Wi-Fi, reemplazará a un bot)."
			if toggled_on else
			"Solo jugarás tú y los amigos que se conecten por Wi-Fi (sin bots)."
		)
	_refresh_local_summary()


func _on_mode_selected(index: int) -> void:
	if index < 0 or index >= GameCatalog.MODE_ORDER.size():
		return
	selected_mode_id = GameCatalog.MODE_ORDER[index]
	mode_desc_label.text = str(GameCatalog.MODES[selected_mode_id]["desc"])
	for mid: String in _online_mode_cards.keys():
		var sel := (mid == selected_mode_id)
		var card: Button = _online_mode_cards[mid]
		if is_instance_valid(card):
			card.theme_type_variation = &"SelectedCardButton" if sel else &"CardButton"
		if _online_mode_arts.has(mid):
			var art: ModeArtWidget = _online_mode_arts[mid]
			if is_instance_valid(art):
				art.is_selected = sel

	for mid: String in _local_mode_cards.keys():
		var sel := (mid == selected_mode_id)
		var card: Button = _local_mode_cards[mid]
		if is_instance_valid(card):
			card.theme_type_variation = &"SelectedCardButton" if sel else &"CardButton"
		if _local_mode_arts.has(mid):
			var art: ModeArtWidget = _local_mode_arts[mid]
			if is_instance_valid(art):
				art.is_selected = sel

	_refresh_local_summary()


func _unhandled_input(event: InputEvent) -> void:
	if _is_dedicated_server:
		return

	# Si el jugador usa el control de Xbox en menus y ningun boton tiene foco, asignar foco automatico
	if not _in_game or _is_paused or _is_match_over:
		if event is InputEventJoypadButton and event.pressed:
			var jb := event as InputEventJoypadButton
			if get_viewport().gui_get_focus_owner() == null:
				_grab_active_menu_focus()
			# Boton B del control de Xbox para retroceder paso a paso / cancelar / reanudar
			if jb.button_index == JOY_BUTTON_B:
				if _in_game and _is_paused:
					_set_paused(false)
					get_viewport().set_input_as_handled()
					return
				elif _in_queue:
					_on_cancel_connect_pressed()
					get_viewport().set_input_as_handled()
					return
				elif lobby_panel.visible:
					if cancel_button.visible:
						_on_cancel_connect_pressed()
						get_viewport().set_input_as_handled()
						return
					elif _current_menu_step == MenuStep.LOCAL:
						match _local_wizard_step:
							LocalWizardStep.STEP_3_OPTIONS:
								_set_local_wizard_step(LocalWizardStep.STEP_2_MAP)
							LocalWizardStep.STEP_2_MAP:
								_set_local_wizard_step(LocalWizardStep.STEP_1_MODE)
							LocalWizardStep.STEP_1_MODE, LocalWizardStep.JOIN_LAN:
								_set_local_wizard_step(LocalWizardStep.HOME_CHOICE)
							_:
								_on_back_to_home_pressed()
						get_viewport().set_input_as_handled()
						return
					elif _current_menu_step != MenuStep.HOME:
						_on_back_to_home_pressed()
						get_viewport().set_input_as_handled()
						return
			# LB / RB del control de Xbox para avanzar o retroceder entre los 3 pasos de Modo Local
			elif lobby_panel.visible and _current_menu_step == MenuStep.LOCAL:
				if jb.button_index == JOY_BUTTON_LEFT_SHOULDER:
					if _local_wizard_step == LocalWizardStep.STEP_3_OPTIONS:
						_set_local_wizard_step(LocalWizardStep.STEP_2_MAP)
						get_viewport().set_input_as_handled()
						return
					elif _local_wizard_step == LocalWizardStep.STEP_2_MAP:
						_set_local_wizard_step(LocalWizardStep.STEP_1_MODE)
						get_viewport().set_input_as_handled()
						return
				elif jb.button_index == JOY_BUTTON_RIGHT_SHOULDER:
					if _local_wizard_step == LocalWizardStep.STEP_1_MODE:
						_set_local_wizard_step(LocalWizardStep.STEP_2_MAP)
						get_viewport().set_input_as_handled()
						return
					elif _local_wizard_step == LocalWizardStep.STEP_2_MAP:
						_set_local_wizard_step(LocalWizardStep.STEP_3_OPTIONS)
						get_viewport().set_input_as_handled()
						return
		elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.45:
			if get_viewport().gui_get_focus_owner() == null:
				_grab_active_menu_focus()

	if not _in_game or _is_match_over:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause_game"):
		_set_paused(not _is_paused)
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _is_dedicated_server:
		return

	if (not _in_game) and lobby_camera.current:
		var t := Time.get_ticks_msec() * 0.001
		var ext: float = arena.arena_half_extent
		var ang := t * 0.05
		lobby_camera.global_position = Vector3(cos(ang) * ext * 0.95, ext * 0.30 + sin(t * 0.25) * 0.8, sin(ang) * ext * 0.95)
		lobby_camera.look_at(Vector3(0.0, 2.5, 0.0), Vector3.UP)

	if _in_vote:
		_vote_countdown = maxf(0.0, _vote_countdown - delta)
		vote_timer_label.text = "Tiempo para votar: %ds" % ceili(_vote_countdown)
		return

	if _in_queue:
		_queue_personal_elapsed += delta
		var total_sec := int(_queue_personal_elapsed)
		queue_timer_label.text = "%d:%02d" % [total_sec / 60, total_sec % 60]
		return

	if not _in_game:
		return

	if _damage_flash_alpha > 0.0:
		_damage_flash_alpha = maxf(0.0, _damage_flash_alpha - delta * 2.4)
		damage_flash.color = Color(0.95, 0.12, 0.12, _damage_flash_alpha)

	if _kill_toast_timer > 0.0:
		_kill_toast_timer = maxf(0.0, _kill_toast_timer - delta)
		if _kill_toast_timer <= 0.0:
			kill_toast_label.visible = false

	var local_player := _get_local_player()
	if local_player:
		health_bar.max_value = local_player.max_health
		health_bar.value = local_player.health
		health_label.text = "%d / %d HP" % [local_player.health, local_player.max_health]
		if _hp_fill_style:
			var hp_ratio := float(local_player.health) / maxf(1.0, float(local_player.max_health))
			if hp_ratio > 0.55:
				_hp_fill_style.bg_color = Color("#2ECC71")
			elif hp_ratio > 0.28:
				_hp_fill_style.bg_color = Color("#F5B700")
			else:
				_hp_fill_style.bg_color = Color("#E63946")
		score_label.text = "Bajas: %d   |   Muertes: %d" % [local_player.kills, local_player.deaths]

		var mode_def := GameCatalog.get_mode(_active_mode_id)
		if local_player.is_dead:
			respawn_label.visible = true
			if bool(mode_def["is_br"]):
				respawn_label.text = "ELIMINADO — Esperando resultado de la partida"
			elif bool(mode_def["is_zombies"]):
				respawn_label.text = "CAIDO — Revives si el equipo supera la oleada"
			else:
				respawn_label.text = "ELIMINADO — Reapareciendo..."
		else:
			respawn_label.visible = false

		var near_interact := _check_nearby_interactable(local_player, mode_def)
		if touch_controls:
			touch_controls.dash_enabled = local_player.dash_enabled
			touch_controls.dash_cooldown_left = local_player.get_dash_cooldown_left()
			touch_controls.dash_cooldown_max = Player.DASH_COOLDOWN
			touch_controls.interact_available = not near_interact.is_empty()
			touch_controls.interact_hint_text = str(near_interact.get("short", "USAR"))

		var buff_parts: PackedStringArray = []
		if local_player.use_weapon_tiers:
			var wname := str(GameCatalog.WEAPON_TIERS[clampi(local_player.weapon_tier, 0, GameCatalog.WEAPON_TIERS.size() - 1)]["name"])
			buff_parts.append("Arma: %s" % wname)
		if bool(mode_def["is_zombies"]):
			buff_parts.append("Puntos: %d" % local_player.points)
		if local_player.dash_enabled:
			var d_cd := local_player.get_dash_cooldown_left()
			var dash_key := "Dash"
			if touch_controls and touch_controls.is_gamepad_active():
				dash_key = "Dash [B/LT]"
			elif touch_controls == null or not touch_controls.is_touch_active():
				dash_key = "Dash [Shift]"
			buff_parts.append("%s: %s" % [dash_key, ("LISTO" if d_cd <= 0.0 else "%.1fs" % d_cd)])
		if not near_interact.is_empty():
			buff_parts.append(str(near_interact.get("prompt", "")))
		if local_player.is_bounty:
			buff_parts.append("★ BUSCADO (+2 pts)")
		if local_player.rapid_fire_active:
			buff_parts.append("FUEGO RAPIDO")
		if local_player.speed_multiplier > 1.1 or local_player.has_staminup:
			buff_parts.append("VELOCIDAD+")
		status_buff_label.text = "  |  ".join(buff_parts)

	_scoreboard_timer -= delta
	if _scoreboard_timer <= 0.0:
		_scoreboard_timer = 0.25
		_refresh_scoreboard()
		_refresh_ping_label()


# ==============================================================================
# SERVIDOR DEDICADO MULTI-SALA POR MODO
# ==============================================================================

func _start_dedicated_server(port: int) -> void:
	_is_dedicated_server = true
	_is_online_mode = true
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, NetworkConfig.MAX_SERVER_PEERS)
	if err != OK:
		push_error("No se pudo iniciar servidor dedicado en puerto %d (err=%d)" % [port, err])
		get_tree().quit(1)
		return

	multiplayer.multiplayer_peer = peer
	lobby_panel.visible = false
	queue_panel.visible = false
	vote_panel.visible = false
	hud.visible = false
	pause_menu.visible = false
	match_over_menu.visible = false
	lan_discovery.stop_all()
	print("[SERVIDOR MULTI-SALA] UDP puerto %d | 6 Modos | 4 Mapas | 7 Mecanicas | Cola %.0fs + Espera %.0fs" % [
		port, _cfg_queue_seconds, _cfg_warmup_seconds
	])


func _assign_peer_to_online_room(peer_id: int, player_name: String, mode_id: String) -> MatchRoom:
	var valid_mode := mode_id if GameCatalog.MODES.has(mode_id) else "ffa"

	# 1. Sala en WARMUP (15s) del mismo modo con cupo libre (reemplaza bot)
	for room in _rooms:
		if is_instance_valid(room) and room.matches_mode(valid_mode) and room.can_accept_in_warmup():
			_peer_to_room[peer_id] = room
			room.add_peer(peer_id, player_name)
			return room

	# 2. Sala en QUEUING (1 min) del mismo modo con espacio
	for room in _rooms:
		if is_instance_valid(room) and room.matches_mode(valid_mode) and room.can_accept_in_queue():
			_peer_to_room[peer_id] = room
			room.add_peer(peer_id, player_name)
			return room

	# 3. Crear sala nueva para ese modo
	var new_room := MatchRoom.new()
	var rid := _next_room_id
	_next_room_id += 1
	new_room.setup_online_room(self, rid, valid_mode, _cfg_queue_seconds, _cfg_warmup_seconds)
	new_room.room_empty.connect(_on_room_empty)
	rooms_container.add_child(new_room)
	_rooms.append(new_room)

	_peer_to_room[peer_id] = new_room
	new_room.add_peer(peer_id, player_name)
	return new_room


func _on_room_empty(room: MatchRoom) -> void:
	_rooms.erase(room)
	if is_instance_valid(room):
		room.queue_free()


# ==============================================================================
# ACCIONES DEL MENU PRINCIPAL (ONLINE Y LOCAL LAN)
# ==============================================================================

func _on_play_online_pressed() -> void:
	local_player_name = _sanitized_name()
	_is_online_mode = true
	_is_lan_host = false
	lan_discovery.stop_all()

	var endpoint := NetworkConfig.get_online_endpoint()
	var target_host: String = str(endpoint["host"])
	var target_port: int = int(endpoint["port"])

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(target_host, target_port)
	if err != OK:
		_show_lobby("No se pudo iniciar conexion Online (codigo %d)." % err)
		return

	multiplayer.multiplayer_peer = peer
	_connected_label = "ONLINE"
	status_label.text = "Conectando al servidor Online (%s)..." % str(GameCatalog.get_mode(selected_mode_id)["short"])
	_set_lobby_buttons_disabled(true)
	cancel_button.visible = true


func _on_create_lan_pressed() -> void:
	local_player_name = _sanitized_name()
	_is_online_mode = false
	_is_lan_host = true
	lan_discovery.stop_listening()

	var peer := ENetMultiplayerPeer.new()
	var created := false
	var chosen_port := NetworkConfig.LAN_GAME_PORT
	for offset in range(5):
		var try_port := NetworkConfig.LAN_GAME_PORT - offset
		if peer.create_server(try_port, NetworkConfig.LAN_MAX_PLAYERS) == OK:
			chosen_port = try_port
			created = true
			break

	if not created:
		_show_lobby("No se pudo crear el Mundo Local.")
		return

	multiplayer.multiplayer_peer = peer
	_lan_hosted_port = chosen_port
	var mode_short := str(GameCatalog.get_mode(selected_mode_id)["short"])
	_lan_room_name = "Mundo de %s (%s)" % [local_player_name, mode_short]
	_connected_label = "LOCAL • %s" % mode_short
	_kill_feed.clear()
	_refresh_kill_feed()

	_lan_room = MatchRoom.new()
	_lan_room.setup_lan_room(self, arena, players_container, selected_mode_id, selected_lan_map_id, selected_lan_mech_id, selected_lan_fill_bots)
	rooms_container.add_child(_lan_room)
	_peer_to_room[1] = _lan_room
	_lan_room.add_peer(1, local_player_name)

	_active_mode_id = _lan_room.mode_id
	_active_map_id = _lan_room.map_id
	_active_mechanic_id = _lan_room.mechanic_id
	_enter_game_ui(_connected_label, "Abierto en red local: \"%s\"" % _lan_room_name)
	_update_lan_broadcast()


func _join_lan_room(room: Dictionary) -> void:
	local_player_name = _sanitized_name()
	_is_online_mode = false
	_is_lan_host = false
	lan_discovery.stop_all()

	var ip := str(room["ip"])
	var port := int(room["port"])
	var room_name := str(room["room_name"])

	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		_show_lobby("No se pudo unir a \"%s\"." % room_name)
		return

	multiplayer.multiplayer_peer = peer
	_connected_label = "LOCAL: %s" % room_name
	status_label.text = "Uniendose a \"%s\"..." % room_name
	_set_lobby_buttons_disabled(true)
	cancel_button.visible = true


func _on_lan_rooms_updated(rooms: Array[Dictionary]) -> void:
	for child in lan_rooms_container.get_children():
		child.queue_free()

	lan_empty_label.visible = rooms.is_empty()
	tab_join_btn.text = "Unirse a Partida LAN (%d)" % rooms.size() if not rooms.is_empty() else "Unirse a Partida LAN"
	if _local_choice_join_title:
		if rooms.is_empty():
			_local_choice_join_title.text = "● Buscando partidas..."
			_local_choice_join_title.add_theme_color_override("font_color", UIThemeStyler.TEXT_SUB)
		else:
			_local_choice_join_title.text = "● %d Partida(s) disponible(s)" % rooms.size()
			_local_choice_join_title.add_theme_color_override("font_color", Color("#2ECC71"))

	for room in rooms:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 40)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = "  %s   (%d/%d)   —   Unirse" % [
			str(room["room_name"]),
			int(room["players"]),
			int(room["max_players"]),
		]
		btn.pressed.connect(_join_lan_room.bind(room))
		lan_rooms_container.add_child(btn)


func _update_lan_broadcast() -> void:
	if not _is_lan_host or _lan_room == null or multiplayer.multiplayer_peer == null:
		return
	lan_discovery.start_broadcasting(
		_lan_room_name,
		local_player_name,
		_lan_hosted_port,
		_lan_room.get_human_count(),
		int(_lan_room.mode_def["target_players"])
	)


func _on_cancel_connect_pressed() -> void:
	_disconnect_network()
	_show_lobby("Busqueda cancelada.")


func _on_peer_connected(_peer_id: int) -> void:
	pass


func _on_peer_disconnected(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	var room: MatchRoom = _peer_to_room.get(peer_id, null)
	_peer_to_room.erase(peer_id)
	_peer_names.erase(peer_id)
	_peer_modes.erase(peer_id)
	if is_instance_valid(room):
		room.remove_peer(peer_id)
	if _is_lan_host:
		_update_lan_broadcast()


func _on_connected_to_server() -> void:
	server_register_player.rpc_id(1, local_player_name, selected_mode_id)


func _on_connection_failed() -> void:
	var was_online := _is_online_mode
	_disconnect_network()
	if was_online:
		_show_lobby("El servidor Online no responde. Ejecuta 'iniciar_servidor_online.bat' o enciende tu Arduino UNO Q.")
	else:
		_show_lobby("No se pudo conectar al Mundo Local.")


func _on_server_disconnected() -> void:
	_disconnect_network()
	_show_lobby("Se perdio la conexion con el servidor.")


func _on_resume_pressed() -> void:
	_set_paused(false)


func _on_play_again_pressed() -> void:
	if multiplayer.multiplayer_peer == null:
		_show_lobby("Se perdio la conexion con el servidor.")
		return
	if _is_lan_host:
		_disconnect_network()
		_on_create_lan_pressed()
		return
	play_again_button.disabled = true
	play_again_button.text = "Buscando nueva partida..."
	server_request_play_again.rpc_id(1)


func _on_disconnect_pressed() -> void:
	_disconnect_network()
	_show_lobby("Saliste de la partida.")


func _disconnect_network() -> void:
	lan_discovery.stop_broadcasting()

	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null

	for room in _rooms:
		if is_instance_valid(room):
			room.queue_free()
	_rooms.clear()
	if is_instance_valid(_lan_room):
		_lan_room.queue_free()
	_lan_room = null
	_peer_to_room.clear()
	_peer_names.clear()
	_peer_modes.clear()

	for child in players_container.get_children():
		child.queue_free()
	for child in effects_container.get_children():
		child.queue_free()

	arena.set_blackout(false)
	arena.set_lava_state(0)
	arena.set_power_core_active(false, Vector3.ZERO)

	_in_queue = false
	_in_vote = false
	_queue_personal_elapsed = 0.0
	_in_game = false
	_is_paused = false
	_is_match_over = false
	_is_lan_host = false
	_is_online_mode = false


# ==============================================================================
# RPCs CLIENTE -> SERVIDOR
# ==============================================================================

@rpc("any_peer", "call_local", "reliable")
func server_register_player(player_name: String, mode_id: String) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	var clean_name := player_name.strip_edges().substr(0, 18)
	if clean_name.is_empty():
		clean_name = "Jugador_%d" % peer_id
	var valid_mode := mode_id if GameCatalog.MODES.has(mode_id) else "ffa"
	_peer_names[peer_id] = clean_name
	_peer_modes[peer_id] = valid_mode

	if _is_dedicated_server:
		_assign_peer_to_online_room(peer_id, clean_name, valid_mode)
	elif _is_lan_host and _lan_room != null:
		_peer_to_room[peer_id] = _lan_room
		_lan_room.add_peer(peer_id, clean_name)
		_update_lan_broadcast()


@rpc("any_peer", "call_local", "reliable")
func server_submit_vote(option_index: int) -> void:
	if not multiplayer.is_server() or not _is_dedicated_server:
		return
	var peer_id := multiplayer.get_remote_sender_id()
	var room: MatchRoom = _peer_to_room.get(peer_id, null)
	if is_instance_valid(room):
		room.handle_peer_vote(peer_id, option_index)


@rpc("any_peer", "call_local", "reliable")
func server_request_play_again() -> void:
	if not multiplayer.is_server() or not _is_dedicated_server:
		return
	var peer_id := multiplayer.get_remote_sender_id()
	var old_room: MatchRoom = _peer_to_room.get(peer_id, null)
	if is_instance_valid(old_room):
		if old_room.state != MatchRoom.RoomState.ROUND_OVER:
			return
		_peer_to_room.erase(peer_id)
		old_room.remove_peer(peer_id)

	var pname := str(_peer_names.get(peer_id, "Jugador_%d" % peer_id))
	var pmode := str(_peer_modes.get(peer_id, "ffa"))
	_assign_peer_to_online_room(peer_id, pname, pmode)


@rpc("any_peer", "call_local", "unreliable_ordered")
func server_update_player_transform(pos: Vector3, yaw: float, pitch: float, jumps: int) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	var room: MatchRoom = _peer_to_room.get(peer_id, null)
	if is_instance_valid(room):
		room.handle_peer_transform(peer_id, pos, yaw, pitch, jumps)


@rpc("any_peer", "call_local", "reliable")
func request_shoot(ray_origin: Vector3, ray_dir: Vector3) -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	var room: MatchRoom = _peer_to_room.get(peer_id, null)
	if is_instance_valid(room):
		room.handle_peer_shoot_request(peer_id, ray_origin, ray_dir)


@rpc("any_peer", "call_local", "reliable")
func request_interact() -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	var room: MatchRoom = _peer_to_room.get(peer_id, null)
	if is_instance_valid(room):
		room.handle_peer_interact(peer_id)


# ==============================================================================
# RPCs SERVIDOR -> CLIENTE (COLA, VOTACION, ARENA, MECANICAS Y FIN DE PARTIDA)
# ==============================================================================

@rpc("authority", "call_local", "reliable")
func client_enter_queue(room_id: int, mode_name: String, current_count: int, target_count: int) -> void:
	if _is_dedicated_server:
		return
	for child in players_container.get_children():
		child.queue_free()
	for child in effects_container.get_children():
		child.queue_free()
	_in_queue = true
	_in_vote = false
	_in_game = false
	_is_paused = false
	_is_match_over = false
	_queue_personal_elapsed = 0.0
	lobby_panel.visible = false
	queue_panel.visible = true
	vote_panel.visible = false
	hud.visible = false
	pause_menu.visible = false
	match_over_menu.visible = false
	lobby_camera.current = true
	if touch_controls:
		touch_controls.gameplay_active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	queue_room_label.text = "Sala #%d  •  %s" % [room_id, mode_name]
	queue_timer_label.text = "0:00"
	queue_players_label.text = "Jugadores en cola: %d / %d" % [current_count, target_count]
	_grab_active_menu_focus()


@rpc("authority", "call_local", "reliable")
func client_update_queue_info(room_id: int, mode_name: String, current_count: int, target_count: int) -> void:
	if _is_dedicated_server or not _in_queue:
		return
	queue_room_label.text = "Sala #%d  •  %s" % [room_id, mode_name]
	queue_players_label.text = "Jugadores en cola: %d / %d" % [current_count, target_count]


@rpc("authority", "call_local", "reliable")
func client_show_vote(room_id: int, title: String, options: Array, counts: Array, duration: float) -> void:
	if _is_dedicated_server:
		return
	_in_queue = false
	_in_vote = true
	_vote_countdown = duration
	_selected_vote_idx = -1
	_vote_option_labels.clear()

	lobby_panel.visible = false
	queue_panel.visible = false
	hud.visible = false
	vote_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	vote_title_label.text = "Sala #%d  •  %s" % [room_id, title]
	vote_timer_label.text = "Tiempo para votar: %ds" % ceili(duration)

	for child in vote_buttons_box.get_children():
		child.queue_free()

	for i in range(options.size()):
		var lbl := str(options[i])
		_vote_option_labels.append(lbl)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 56)
		btn.text = "%s   [0 votos]" % lbl
		btn.pressed.connect(_on_vote_option_clicked.bind(i))
		vote_buttons_box.add_child(btn)

	client_update_vote_counts(counts)
	_grab_active_menu_focus()


@rpc("authority", "call_local", "reliable")
func client_update_vote_counts(counts: Array) -> void:
	if _is_dedicated_server or not _in_vote:
		return
	var btns := vote_buttons_box.get_children()
	for i in range(mini(btns.size(), counts.size())):
		var b := btns[i] as Button
		if b == null:
			continue
		var mark := "  ✓ TU VOTO" if i == _selected_vote_idx else ""
		b.text = "%s   [%d votos]%s" % [_vote_option_labels[i], int(counts[i]), mark]


func _on_vote_option_clicked(option_idx: int) -> void:
	_selected_vote_idx = option_idx
	server_submit_vote.rpc_id(1, option_idx)


@rpc("authority", "call_local", "reliable")
func client_enter_arena(room_id: int, is_online: bool, mode_id: String, map_id: String, mech_id: String, map_scale: float) -> void:
	if _is_dedicated_server:
		return
	for child in players_container.get_children():
		child.queue_free()
	for child in effects_container.get_children():
		child.queue_free()
	_kill_feed.clear()
	_refresh_kill_feed()

	_in_queue = false
	_in_vote = false
	_active_mode_id = mode_id
	_active_map_id = map_id
	_active_mechanic_id = mech_id

	var mdef := GameCatalog.get_mode(mode_id)
	arena.build_map(map_id, map_scale, bool(mdef["is_zombies"]), bool(mdef["is_br"]))
	arena.set_blackout(mech_id == "neon_blackout")

	var title := "ONLINE • Sala #%d (%s)" % [room_id, str(mdef["short"])] if is_online else _connected_label
	var subtitle := "Servidor Dedicado" if is_online else "Red Local (LAN)"
	_enter_game_ui(title, subtitle)


@rpc("authority", "call_local", "reliable")
func client_spawn_actor(
	actor_id: String,
	owner_peer_id: int,
	p_name: String,
	color_index: int,
	pos: Vector3,
	is_bot: bool,
	team_id: int,
	is_zombie: bool,
	stats: Dictionary
) -> void:
	if _is_dedicated_server:
		return
	if players_container.has_node(actor_id):
		return

	var my_peer_id := multiplayer.get_unique_id()
	var is_local := (not is_bot) and (not is_zombie) and (owner_peer_id == my_peer_id)
	var actor: Player = PLAYER_SCENE.instantiate()
	actor.configure_actor(actor_id, owner_peer_id, p_name, color_index, pos, is_bot, is_local, false, null, team_id, is_zombie)
	_apply_stats_dict(actor, stats)
	players_container.add_child(actor)


@rpc("authority", "call_local", "reliable")
func client_remove_actor(actor_id: String) -> void:
	if _is_dedicated_server:
		return
	var node := players_container.get_node_or_null(actor_id)
	if node:
		node.queue_free()


@rpc("authority", "call_local", "unreliable_ordered")
func client_receive_snapshot(snapshot: Array) -> void:
	if _is_dedicated_server:
		return
	for item in snapshot:
		var actor_id: String = item[0]
		var actor := players_container.get_node_or_null(actor_id) as Player
		if actor == null or actor.is_local_controlled:
			continue
		actor.apply_network_transform(item[1], item[2], item[3], false)


@rpc("authority", "call_local", "reliable")
func client_update_actor_stats(actor_id: String, stats: Dictionary) -> void:
	if _is_dedicated_server:
		return
	var actor := players_container.get_node_or_null(actor_id) as Player
	if actor == null:
		return
	_apply_stats_dict(actor, stats)


func _apply_stats_dict(actor: Player, stats: Dictionary) -> void:
	actor.max_health = int(stats.get("max_hp", Player.MAX_HEALTH))
	actor.health = int(stats.get("hp", actor.max_health))
	actor.kills = int(stats.get("kills", 0))
	actor.deaths = int(stats.get("deaths", 0))
	actor.points = int(stats.get("pts", 0))
	var prev_tier := actor.weapon_tier
	actor.weapon_tier = int(stats.get("tier", 0))
	if actor.weapon_tier != prev_tier:
		actor.refresh_weapon_accent()
		if actor.is_local_controlled and sound_fx:
			sound_fx.play("buy")
	actor.is_bounty = bool(stats.get("bounty", false))
	actor.gravity_scale = float(stats.get("grav", 1.0))
	actor.speed_multiplier = float(stats.get("spd", 1.0))
	actor.dash_enabled = bool(stats.get("dash", false))
	actor.rapid_fire_active = bool(stats.get("rapid", false))
	actor.has_staminup = bool(stats.get("stamin", false))
	actor.use_weapon_tiers = bool(stats.get("tiers_on", false))
	actor.is_dead = bool(stats.get("dead", false))


@rpc("authority", "call_local", "reliable")
func client_teleport(new_pos: Vector3) -> void:
	var local_player := _get_local_player()
	if local_player:
		local_player.teleport_to(new_pos)


@rpc("authority", "call_local", "unreliable")
func client_spawn_tracer(shooter_actor_id: String, from_override: Vector3, hit_pos: Vector3, color: Color, did_hit: bool, use_override: bool) -> void:
	if _is_dedicated_server:
		return
	spawn_local_tracer(shooter_actor_id, from_override, hit_pos, color, did_hit, use_override)


@rpc("authority", "call_local", "unreliable")
func client_spawn_elim_vfx(pos: Vector3, color: Color) -> void:
	if _is_dedicated_server:
		return
	spawn_local_elim_vfx(pos, color)


@rpc("authority", "call_local", "unreliable")
func client_notify_hit_confirm(was_kill: bool, hit_pos: Vector3 = Vector3.ZERO, dmg: int = 25) -> void:
	if _is_dedicated_server:
		return
	apply_local_hit_confirm(was_kill, hit_pos, dmg)


@rpc("authority", "call_local", "unreliable")
func client_notify_damaged() -> void:
	if _is_dedicated_server:
		return
	apply_local_damaged()


@rpc("authority", "call_local", "reliable")
func client_add_kill_feed(killer_name: String, victim_name: String) -> void:
	if _is_dedicated_server:
		return
	append_local_kill_feed(killer_name, victim_name)


@rpc("authority", "call_local", "reliable")
func client_clear_kill_feed() -> void:
	if _is_dedicated_server:
		return
	_kill_feed.clear()
	_refresh_kill_feed()


@rpc("authority", "call_local", "reliable")
func client_set_banner(text: String) -> void:
	if _is_dedicated_server:
		return
	apply_local_banner(text)


@rpc("authority", "call_local", "reliable")
func client_set_mode_hud(text: String) -> void:
	if _is_dedicated_server:
		return
	apply_local_mode_hud(text)


@rpc("authority", "call_local", "reliable")
func client_set_lava_state(lava_s: int) -> void:
	if _is_dedicated_server:
		return
	arena.set_lava_state(lava_s)


@rpc("authority", "call_local", "reliable")
func client_set_power_core(active: bool, pos: Vector3) -> void:
	if _is_dedicated_server:
		return
	arena.set_power_core_active(active, pos)


@rpc("authority", "call_local", "unreliable_ordered")
func client_update_storm(radius: float) -> void:
	if _is_dedicated_server:
		return
	arena.update_storm_ring(radius)


@rpc("authority", "call_local", "reliable")
func client_sync_loot(active_loot: Array) -> void:
	if _is_dedicated_server:
		return
	arena.sync_loot_visuals(active_loot)


@rpc("authority", "call_local", "reliable")
func client_show_match_over(winner_name: String, room_id: int, final_board: Array, awards: Array = []) -> void:
	if _is_dedicated_server:
		return
	_is_match_over = true
	_is_paused = false
	pause_menu.visible = false
	match_banner_panel.visible = false
	respawn_label.visible = false
	crosshair.visible = false

	match_over_winner_label.text = "Ganador (Sala #%d): %s" % [room_id, winner_name]
	var lines: PackedStringArray = ["CLASIFICACION FINAL"]
	var rank := 1
	for row in final_board:
		lines.append("%d. %s   —   %d Bajas  /  %d Muertes" % [rank, str(row[0]), int(row[1]), int(row[2])])
		rank += 1
		if rank > 8:
			break
	match_over_board_label.text = "\n".join(lines)

	if awards.is_empty():
		match_over_awards_label.visible = false
	else:
		match_over_awards_label.visible = true
		var a_lines: PackedStringArray = ["PREMIOS DE LA PARTIDA"]
		for a in awards:
			a_lines.append("★ " + str(a))
		match_over_awards_label.text = "\n".join(a_lines)

	play_again_button.disabled = false
	play_again_button.text = "Jugar de nuevo"
	match_over_menu.visible = true
	if touch_controls:
		touch_controls.gameplay_active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_grab_active_menu_focus()
	if sound_fx:
		sound_fx.play("victory", 0.0)


# ==============================================================================
# HELPERS LOCALES DE EFECTOS, AUDIO Y UI
# ==============================================================================

func on_local_weapon_fired(tier: int) -> void:
	crosshair.kick_spread(6.5)
	if sound_fx:
		var key := "shoot_%d" % clampi(tier, 0, 3)
		sound_fx.play(key, 0.08)


func spawn_local_elim_vfx(pos: Vector3, color: Color) -> void:
	if vfx_manager:
		vfx_manager.spawn_elimination_burst(pos, color)


func spawn_local_tracer(shooter_actor_id: String, from_override: Vector3, hit_pos: Vector3, color: Color, did_hit: bool, use_override: bool) -> void:
	var start_pos := from_override
	if not use_override:
		var shooter := players_container.get_node_or_null(shooter_actor_id) as Player
		if shooter == null:
			return
		start_pos = shooter.get_visual_muzzle_position()

	var tracer := Node3D.new()
	tracer.set_script(LASER_TRACER_SCRIPT)
	effects_container.add_child(tracer)
	tracer.setup(start_pos, hit_pos, color, did_hit)


func apply_local_hit_confirm(was_kill: bool, hit_pos: Vector3 = Vector3.ZERO, dmg: int = 25) -> void:
	crosshair.flash_hit(was_kill)
	if vfx_manager and hit_pos != Vector3.ZERO:
		vfx_manager.spawn_damage_popup(hit_pos, dmg, was_kill)
	if sound_fx:
		sound_fx.play("kill" if was_kill else "hit", 0.05)
	if touch_controls:
		if was_kill:
			touch_controls.vibrate_gamepad(0.45, 0.78, 0.14)
		else:
			touch_controls.vibrate_gamepad(0.20, 0.32, 0.06)
	if was_kill:
		_local_streak_toast += 1
		var msg := "¡BAJA CONFIRMADA!"
		if _local_streak_toast == 2:
			msg = "¡DOBLE BAJA!"
		elif _local_streak_toast == 3:
			msg = "¡TRIPLE BAJA!"
		elif _local_streak_toast >= 4:
			msg = "¡RACHA IMPARABLE x%d!" % _local_streak_toast
		kill_toast_label.text = msg
		kill_toast_label.visible = true
		_kill_toast_timer = 1.6


func apply_local_damaged() -> void:
	_damage_flash_alpha = 0.44
	var lp := _get_local_player()
	if lp:
		lp.add_camera_shake(0.065)
		if lp.is_dead:
			_local_streak_toast = 0
	if sound_fx:
		sound_fx.play("hurt", 0.06)
	if touch_controls:
		touch_controls.vibrate_gamepad(0.55, 0.85, 0.16)


func append_local_kill_feed(killer_name: String, victim_name: String) -> void:
	_kill_feed.append("%s → %s" % [killer_name, victim_name])
	if _kill_feed.size() > 5:
		_kill_feed.pop_front()
	_refresh_kill_feed()


func apply_local_banner(text: String) -> void:
	match_banner_label.text = text
	match_banner_panel.visible = not text.is_empty()


func apply_local_mode_hud(text: String) -> void:
	mode_hud_label.text = text


func _show_lobby(message: String) -> void:
	_in_queue = false
	_in_vote = false
	_in_game = false
	_is_paused = false
	_is_match_over = false
	if touch_controls:
		touch_controls.gameplay_active = false
	lobby_camera.current = true
	lobby_panel.visible = true
	queue_panel.visible = false
	vote_panel.visible = false
	hud.visible = false
	pause_menu.visible = false
	match_over_menu.visible = false
	match_banner_panel.visible = false
	cancel_button.visible = false
	_set_lobby_buttons_disabled(false)
	status_label.text = message
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	lan_discovery.start_listening()
	_update_showcase_caption()
	_apply_input_device_ui()
	_grab_active_menu_focus()


func _update_showcase_caption() -> void:
	var m_lbl := get_node_or_null("UI/LobbyPanel/ShowcasePanel/VBox/ShowcaseMapLabel") as Label
	var d_lbl := get_node_or_null("UI/LobbyPanel/ShowcasePanel/VBox/ShowcaseDescLabel") as Label
	if m_lbl:
		m_lbl.text = GameCatalog.get_map_name(arena.current_map_id)
	if d_lbl and GameCatalog.MAPS.has(arena.current_map_id):
		d_lbl.text = str(GameCatalog.MAPS[arena.current_map_id]["desc"])


func _set_lobby_buttons_disabled(disabled: bool) -> void:
	go_online_card.disabled = disabled
	go_local_card.disabled = disabled
	play_online_button.disabled = disabled
	create_lan_button.disabled = disabled
	if is_instance_valid(lan_bots_button):
		lan_bots_button.disabled = disabled
	back_from_online_btn.disabled = disabled
	back_from_local_btn.disabled = disabled
	mode_option.disabled = disabled
	for mid: String in _online_mode_cards.keys():
		var card: Button = _online_mode_cards[mid]
		if is_instance_valid(card):
			card.disabled = disabled
	for child in lan_rooms_container.get_children():
		if child is Button:
			child.disabled = disabled


func _enter_game_ui(role_text: String, info_text: String) -> void:
	_in_game = true
	_is_paused = false
	_is_match_over = false
	role_label.text = role_text
	map_mech_label.text = "%s  •  %s" % [GameCatalog.get_map_name(_active_map_id), GameCatalog.get_mechanic_name(_active_mechanic_id)]
	mode_hud_label.text = ""
	net_info_label.text = info_text
	lobby_panel.visible = false
	queue_panel.visible = false
	vote_panel.visible = false
	hud.visible = true
	crosshair.visible = true
	pause_menu.visible = false
	match_over_menu.visible = false
	cancel_button.visible = false
	respawn_label.visible = false
	damage_flash.color = Color(0.95, 0.12, 0.12, 0.0)
	if touch_controls:
		touch_controls.gameplay_active = true
	_apply_input_device_ui()


func _set_paused(paused: bool) -> void:
	_is_paused = paused
	pause_menu.visible = paused
	if touch_controls:
		touch_controls.gameplay_active = (_in_game and not _is_paused and not _is_match_over)
	_apply_input_device_ui()
	if paused:
		_grab_active_menu_focus()


func is_gameplay_input_active() -> bool:
	return _in_game and (not _is_paused) and (not _is_match_over) and (not _is_dedicated_server)


func _setup_multiplatform_controls() -> void:
	touch_controls = TouchControls.new()
	touch_controls.name = "TouchControls"
	hud.add_child(touch_controls)
	touch_controls.device_changed.connect(_on_input_device_changed)
	touch_controls.pause_requested.connect(func() -> void:
		if _in_game and not _is_match_over:
			_set_paused(true)
	)

	var topbar_hbox := get_node_or_null("UI/LobbyPanel/TopBar/HBox") as HBoxContainer
	if topbar_hbox:
		_device_badge_label = Label.new()
		_device_badge_label.theme_type_variation = &"HeaderLabel"
		_device_badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		topbar_hbox.add_child(_device_badge_label)
		topbar_hbox.move_child(_device_badge_label, 3)

		_topbar_touch_btn = Button.new()
		_topbar_touch_btn.custom_minimum_size = Vector2(146, 36)
		_topbar_touch_btn.theme_type_variation = &"GhostButton"
		_topbar_touch_btn.focus_mode = Control.FOCUS_NONE
		_topbar_touch_btn.pressed.connect(_on_toggle_touch_hud_pressed)
		topbar_hbox.add_child(_topbar_touch_btn)
		topbar_hbox.move_child(_topbar_touch_btn, 4)

	var pause_vbox := get_node_or_null("UI/PauseMenu/Card/VBox") as VBoxContainer
	if pause_vbox:
		_pause_touch_btn = Button.new()
		_pause_touch_btn.custom_minimum_size = Vector2(0, 42)
		_pause_touch_btn.theme_type_variation = &"CardButton"
		_pause_touch_btn.pressed.connect(_on_toggle_touch_hud_pressed)
		pause_vbox.add_child(_pause_touch_btn)
		pause_vbox.move_child(_pause_touch_btn, 2)

	_apply_input_device_ui()


func _on_toggle_touch_hud_pressed() -> void:
	if touch_controls == null:
		return
	touch_controls.force_touch_hud = not touch_controls.force_touch_hud
	_apply_input_device_ui()


func _on_input_device_changed(_new_device: int) -> void:
	_apply_input_device_ui()
	if not _in_game or _is_paused or _is_match_over:
		if touch_controls and touch_controls.is_gamepad_active() and get_viewport().gui_get_focus_owner() == null:
			_grab_active_menu_focus()


func _apply_input_device_ui() -> void:
	if _is_dedicated_server:
		return
	var is_touch := touch_controls != null and touch_controls.is_touch_active()
	var is_pad := touch_controls != null and touch_controls.is_gamepad_active()

	if _device_badge_label and touch_controls:
		_device_badge_label.text = "•  %s" % touch_controls.get_device_short_name()

	var toggle_txt := "HUD Táctil: ON" if (touch_controls and touch_controls.force_touch_hud) else ("HUD Táctil: AUTO" if is_touch else "Probar Modo Móvil")
	if _topbar_touch_btn:
		_topbar_touch_btn.text = toggle_txt
	if _pause_touch_btn:
		_pause_touch_btn.text = toggle_txt

	# Captura de mouse solo cuando estamos en partida activa y NO estamos en modo tactil movil
	if _in_game and (not _is_paused) and (not _is_match_over):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if is_touch else Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Reubicar panel de salud al centro inferior en Movil para despejar el Joystick virtual izquierdo
	if bottom_left_panel:
		if is_touch:
			bottom_left_panel.anchor_left = 0.5
			bottom_left_panel.anchor_right = 0.5
			bottom_left_panel.anchor_top = 1.0
			bottom_left_panel.anchor_bottom = 1.0
			bottom_left_panel.offset_left = -182.0
			bottom_left_panel.offset_right = 182.0
			bottom_left_panel.offset_top = -108.0
			bottom_left_panel.offset_bottom = -14.0
		else:
			bottom_left_panel.anchor_left = 0.0
			bottom_left_panel.anchor_right = 0.0
			bottom_left_panel.anchor_top = 1.0
			bottom_left_panel.anchor_bottom = 1.0
			bottom_left_panel.offset_left = 20.0
			bottom_left_panel.offset_right = 384.0
			bottom_left_panel.offset_top = -114.0
			bottom_left_panel.offset_bottom = -20.0

	if controls_hint_label:
		controls_hint_label.visible = not is_touch
		if is_pad:
			controls_hint_label.text = "Stick Izq Mover | Stick Der Mirar | [A/LB] Saltar | [B/LT] Dash | [X/Y] Comprar/Botin | [RT/RB] Disparar | [Start] Pausa"
		else:
			controls_hint_label.text = "WASD Mover | Espacio Saltar | Shift Dash | E Comprar/Botin | Click Disparar | ESC Menu"


func _grab_active_menu_focus() -> void:
	if _is_dedicated_server or DisplayServer.get_name() == "headless":
		return
	if match_over_menu.visible:
		if is_instance_valid(play_again_button) and not play_again_button.disabled:
			play_again_button.grab_focus()
		elif is_instance_valid(match_over_exit_button):
			match_over_exit_button.grab_focus()
		return
	if pause_menu.visible:
		if is_instance_valid(resume_button):
			resume_button.grab_focus()
		return
	if vote_panel.visible:
		for ch in vote_buttons_box.get_children():
			if ch is Button:
				(ch as Button).grab_focus()
				return
		return
	if queue_panel.visible:
		if is_instance_valid(queue_cancel_button):
			queue_cancel_button.grab_focus()
		return
	if lobby_panel.visible:
		if cancel_button.visible and is_instance_valid(cancel_button):
			cancel_button.grab_focus()
			return
		match _current_menu_step:
			MenuStep.HOME:
				if is_instance_valid(go_online_card) and not go_online_card.disabled:
					go_online_card.grab_focus()
			MenuStep.ONLINE:
				if is_instance_valid(play_online_button) and not play_online_button.disabled:
					play_online_button.grab_focus()
			MenuStep.LOCAL:
				match _local_wizard_step:
					LocalWizardStep.HOME_CHOICE:
						if is_instance_valid(_local_choice_create_btn):
							_local_choice_create_btn.grab_focus()
					LocalWizardStep.STEP_1_MODE:
						if is_instance_valid(_local_step1_next_btn):
							_local_step1_next_btn.grab_focus()
					LocalWizardStep.STEP_2_MAP:
						if is_instance_valid(_local_step2_next_btn):
							_local_step2_next_btn.grab_focus()
					LocalWizardStep.STEP_3_OPTIONS:
						if is_instance_valid(_local_step3_start_btn):
							_local_step3_start_btn.grab_focus()
					LocalWizardStep.JOIN_LAN:
						for ch in lan_rooms_container.get_children():
							if ch is Button and not (ch as Button).disabled:
								(ch as Button).grab_focus()
								return


func _check_nearby_interactable(local_player: Player, mode_def: Dictionary) -> Dictionary:
	if local_player == null or local_player.is_dead or arena == null:
		return {}
	var key_tag := "[E]"
	if touch_controls:
		if touch_controls.is_touch_active():
			key_tag = "[TOCAR]"
		elif touch_controls.is_gamepad_active():
			key_tag = "[X]"

	if bool(mode_def["is_zombies"]):
		for st in arena.get_zombie_stations():
			var st_pos: Vector3 = st["pos"]
			if local_player.global_position.distance_to(st_pos) <= 3.6:
				var sid := str(st["id"])
				match sid:
					"weapon":
						return {"short": "MEJORAR", "prompt": "%s Mejorar Arma" % key_tag}
					"jugg":
						return {"short": "JUGGER", "prompt": "%s Comprar Juggernog" % key_tag}
					"heal":
						return {"short": "CURAR", "prompt": "%s Curación Total" % key_tag}
					"speed":
						return {"short": "VELOC+", "prompt": "%s Velocidad +25%%" % key_tag}
	elif bool(mode_def["is_br"]):
		for item in arena.get_active_loot():
			var l_pos: Vector3 = item[1]
			var kind: String = str(item[2])
			if local_player.global_position.distance_to(l_pos) <= 3.2:
				if kind == "medkit":
					return {"short": "BOTIQUÍN", "prompt": "%s Recoger Botiquín" % key_tag}
				return {"short": "ARMA", "prompt": "%s Recoger Caja de Arma" % key_tag}
	return {}


func _refresh_ping_label() -> void:
	if multiplayer.multiplayer_peer == null or multiplayer.is_server():
		return
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet == null:
		return
	var server_peer := enet.get_peer(1)
	if server_peer != null:
		var rtt := int(server_peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
		var prefix := "Servidor Dedicado" if _is_online_mode else "Red Local (LAN)"
		net_info_label.text = "%s  |  Ping: %d ms" % [prefix, rtt]


func _get_local_player() -> Player:
	if multiplayer.multiplayer_peer == null:
		return null
	return players_container.get_node_or_null(str(multiplayer.get_unique_id())) as Player


func _refresh_scoreboard() -> void:
	var list: Array[Player] = []
	for child in players_container.get_children():
		if child is Player and not child.is_zombie and not child.is_queued_for_deletion():
			list.append(child)

	list.sort_custom(func(a: Player, b: Player) -> bool: return a.kills > b.kills)

	var lines: PackedStringArray = ["JUGADORES (%d)" % list.size()]
	var shown := 0
	for p in list:
		var state_txt := "KO" if p.is_dead else "%d HP" % p.health
		var t_tag := ""
		if p.team_id == 1:
			t_tag = "[A] "
		elif p.team_id == 2:
			t_tag = "[R] "
		elif p.team_id > 2:
			t_tag = "[E%d] " % p.team_id
		lines.append("• %s%s (%d/%d) [%s]" % [t_tag, p.player_name, p.kills, p.deaths, state_txt])
		shown += 1
		if shown >= 8:
			break
	scoreboard_label.text = "\n".join(lines)
	var top_right := get_node_or_null("UI/HUD/TopRightPanel") as Control
	if top_right:
		top_right.reset_size()


func _refresh_kill_feed() -> void:
	kill_feed_label.visible = not _kill_feed.is_empty()
	kill_feed_label.text = "\n".join(_kill_feed) if not _kill_feed.is_empty() else ""
	var top_right := get_node_or_null("UI/HUD/TopRightPanel") as Control
	if top_right:
		top_right.reset_size()


func _sanitized_name() -> String:
	var raw := name_input.text.strip_edges()
	if raw.is_empty():
		return "Jugador_%d" % randi_range(100, 999)
	return raw.substr(0, 18)


func _apply_dedicated_args(args: PackedStringArray) -> void:
	_cfg_queue_seconds = float(_extract_int_arg(args, "--queue=", int(NetworkConfig.QUEUE_MAX_SECONDS)))
	_cfg_warmup_seconds = float(_extract_int_arg(args, "--warmup=", int(NetworkConfig.WARMUP_SECONDS)))


func _extract_int_arg(args: PackedStringArray, prefix: String, fallback: int) -> int:
	for arg in args:
		if arg.begins_with(prefix):
			var v := arg.substr(prefix.length()).to_int()
			if v > 0:
				return v
	return fallback
