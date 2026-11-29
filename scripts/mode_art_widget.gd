extends Control
class_name ModeArtWidget
## Renderizador vectorial 2D de ilustraciones tacticas para Tarjetas de Modo de Juego,
## Mapas 3D y Acciones de Modo Local (Crear / Unirse LAN).
## Dibuja mini-banners estilizados con iconografia clara para identificar cada modo de un vistazo.

var art_kind: String = "mode" # "mode", "map", "action"
var art_id: String = "ffa"
var is_selected: bool = false:
	set(value):
		if is_selected == value:
			return
		is_selected = value
		queue_redraw()


func setup(kind: String, id: String, selected: bool = false) -> void:
	art_kind = kind
	art_id = id
	is_selected = selected
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func _draw() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var r := Rect2(Vector2.ZERO, size)
	if r.size.x < 8.0 or r.size.y < 8.0:
		return

	match art_kind:
		"mode":
			_draw_mode_art(r, art_id)
		"map":
			_draw_map_art(r, art_id)
		"action":
			_draw_action_art(r, art_id)


# ==============================================================================
# ILUSTRACIONES DE LOS 6 MODOS DE JUEGO
# ==============================================================================

func _draw_mode_art(r: Rect2, mid: String) -> void:
	var c := r.get_center()
	match mid:
		"ffa":
			# Arena Clasica (Todos vs Todos): Fondo ambar/cian oscuro, mira tactica y 6 nodos enfrentados
			_draw_card_backdrop(r, Color("#121B24"), Color("#F5B700"), 0.22)
			# Anillo de radar
			draw_arc(c, 22.0, 0.0, TAU, 36, Color(0.96, 0.72, 0.0, 0.45), 2.0, true)
			draw_arc(c, 12.0, 0.0, TAU, 28, Color(0.20, 0.78, 0.96, 0.80), 2.0, true)
			# Lineas de mira cruzada
			var col_cross := Color("#F5B700")
			draw_line(c + Vector2(-28, 0), c + Vector2(-15, 0), col_cross, 2.2)
			draw_line(c + Vector2(15, 0), c + Vector2(28, 0), col_cross, 2.2)
			draw_line(c + Vector2(0, -24), c + Vector2(0, -13), col_cross, 2.2)
			draw_line(c + Vector2(0, 13), c + Vector2(0, 24), col_cross, 2.2)
			draw_circle(c, 3.5, Color("#E63946"))
			# 6 puntos de jugadores alrededor
			for i in range(6):
				var ang := i * TAU / 6.0 - PI * 0.5
				var p := c + Vector2(cos(ang), sin(ang)) * 22.0
				draw_circle(p, 3.2, Color("#F4F6F8") if i % 2 == 0 else Color("#F5B700"))

		"team_battle":
			# Batalla 4v4: Division diagonal Escuadra Azul vs Escuadra Roja con rayo central
			draw_rect(r, Color("#111927"), true)
			var left_poly := PackedVector2Array([
				Vector2(0, 0),
				Vector2(r.size.x * 0.56, 0),
				Vector2(r.size.x * 0.44, r.size.y),
				Vector2(0, r.size.y),
			])
			var right_poly := PackedVector2Array([
				Vector2(r.size.x * 0.56, 0),
				Vector2(r.size.x, 0),
				Vector2(r.size.x, r.size.y),
				Vector2(r.size.x * 0.44, r.size.y),
			])
			draw_colored_polygon(left_poly, Color(0.14, 0.42, 0.82, 0.42))
			draw_colored_polygon(right_poly, Color(0.85, 0.20, 0.24, 0.42))
			# 4 soldados azules a la izquierda y 4 rojos a la derecha
			var col_blue := Color(0.25, 0.68, 1.0)
			var col_red := Color(0.98, 0.32, 0.34)
			for i in range(4):
				var row := i / 2
				var col := i % 2
				var pb := Vector2(c.x - 24.0 - col * 11.0, c.y - 8.0 + row * 16.0)
				var pr := Vector2(c.x + 24.0 + col * 11.0, c.y - 8.0 + row * 16.0)
				_draw_mini_soldier(pb, col_blue, 0.85)
				_draw_mini_soldier(pr, col_red, 0.85)
			# Linea de choque central dorada
			draw_line(Vector2(r.size.x * 0.56, 2), Vector2(r.size.x * 0.44, r.size.y - 2), Color("#F5B700"), 2.5, true)
			draw_circle(c, 8.0, Color("#14171C"))
			draw_arc(c, 8.0, 0.0, TAU, 20, Color("#F5B700"), 2.0, true)

		"br_solo":
			# Battle Royale Solitario: Anillo de tormenta violeta cerrandose y 1 sobreviviente central con corona
			_draw_card_backdrop(r, Color("#1A1128"), Color("#9B5DE5"), 0.30)
			_draw_storm_rings(c)
			_draw_mini_soldier(c + Vector2(0, 4), Color("#F5B700"), 1.15)
			_draw_crown(c + Vector2(0, -14), Color("#F5B700"))

		"br_duo":
			# Battle Royale Duos: Anillo de tormenta y 2 operativos espalda con espalda
			_draw_card_backdrop(r, Color("#181326"), Color("#00BBF9"), 0.28)
			_draw_storm_rings(c)
			_draw_mini_soldier(c + Vector2(-10, 3), Color("#00BBF9"), 1.0)
			_draw_mini_soldier(c + Vector2(10, 3), Color("#F5B700"), 1.0)
			draw_line(c + Vector2(-10, -8), c + Vector2(10, -8), Color(1, 1, 1, 0.45), 1.5)

		"br_squad":
			# Battle Royale Escuadras: Anillo de tormenta y escuadra de 4 operativos en formacion
			_draw_card_backdrop(r, Color("#191324"), Color("#00F5D4"), 0.28)
			_draw_storm_rings(c)
			var sq_cols: Array[Color] = [Color("#209CEE"), Color("#E63946"), Color("#2ECC71"), Color("#F5B700")]
			var offsets: Array[Vector2] = [Vector2(-15, 5), Vector2(-5, -2), Vector2(5, -2), Vector2(15, 5)]
			for i in range(4):
				_draw_mini_soldier(c + offsets[i], sq_cols[i], 0.85)

		"zombies":
			# Zombis BO2 (Cooperativo): Fondo verde toxico/ambar, simbolo biohazard/horda y estrella de mejora
			_draw_card_backdrop(r, Color("#112117"), Color("#2ECC71"), 0.28)
			# Luna / aura de horda
			draw_circle(c, 22.0, Color(0.18, 0.78, 0.32, 0.18))
			draw_arc(c, 22.0, 0.0, TAU, 36, Color(0.24, 0.88, 0.38, 0.65), 2.0, true)
			# 3 Siluetas de zombis con ojos brillantes
			for offset_x: float in [-14.0, 14.0, 0.0]:
				var z_scale := 1.15 if offset_x == 0.0 else 0.88
				var z_pos := c + Vector2(offset_x, 3.0 if offset_x == 0.0 else 5.0)
				_draw_zombie_head(z_pos, z_scale)

	# Marco exterior nitido de la ilustracion
	var border_col := UIThemeStyler.ACCENT if is_selected else Color("#2E3542")
	draw_rect(r, border_col, false, 2.0)


# ==============================================================================
# ILUSTRACIONES DE LOS MAPAS 3D (PARA EL PASO 2 DE MODO LOCAL)
# ==============================================================================

func _draw_map_art(r: Rect2, map_id: String) -> void:
	var c := r.get_center()
	match map_id:
		"random":
			_draw_card_backdrop(r, Color("#181D26"), Color("#F5B700"), 0.24)
			# Dado / Cubo isometrico con signo de interrogacion
			var d_rect := Rect2(c - Vector2(16, 16), Vector2(32, 32))
			draw_rect(d_rect, Color(0.96, 0.72, 0.0, 0.18), true)
			draw_rect(d_rect, Color("#F5B700"), false, 2.0)
			draw_circle(c + Vector2(-8, -8), 2.5, Color("#F5B700"))
			draw_circle(c + Vector2(8, -8), 2.5, Color("#20C997"))
			draw_circle(c, 3.0, Color("#F4F6F8"))
			draw_circle(c + Vector2(-8, 8), 2.5, Color("#E63946"))
			draw_circle(c + Vector2(8, 8), 2.5, Color("#F5B700"))

		"glitch_arena":
			# Simulacion Rota: Rejilla ciber-teal, ciudadela central y gema magenta flotante
			_draw_card_backdrop(r, Color("#0D1824"), Color("#20C997"), 0.28)
			draw_line(Vector2(4, c.y + 12), Vector2(r.size.x - 4, c.y + 12), Color(0.18, 0.78, 0.72, 0.55), 1.5)
			draw_rect(Rect2(c.x - 14, c.y - 2, 28, 14), Color("#2B3648"), true)
			draw_rect(Rect2(c.x - 5, c.y - 14, 10, 14), Color("#3E4C63"), true)
			_draw_diamond(c + Vector2(0, -20), 6.0, Color("#E052AD"))
			_draw_diamond(c + Vector2(-18, -8), 4.0, Color("#20C997"))
			_draw_diamond(c + Vector2(18, -8), 4.0, Color("#20C997"))

		"giant_desk":
			# Escritorio Gigante: Libros apilados, monitor y taza de cafe
			_draw_card_backdrop(r, Color("#261B12"), Color("#E09F3E"), 0.30)
			# Libros apilados
			draw_rect(Rect2(c.x - 22, c.y + 5, 26, 7), Color("#283D6B"), true)
			draw_rect(Rect2(c.x - 19, c.y - 2, 22, 7), Color("#7A2828"), true)
			draw_rect(Rect2(c.x - 16, c.y - 8, 17, 6), Color("#2D5A3C"), true)
			# Taza gigante a la derecha
			draw_rect(Rect2(c.x + 8, c.y - 6, 13, 18), Color("#EAE6DF"), true)
			draw_arc(c + Vector2(21, 3), 4.5, -PI * 0.5, PI * 0.5, 12, Color("#EAE6DF"), 2.0, true)

		"alchemy_sanctum":
			# Santuario Alquimico: Atardecer violeta, piramide escalonada y cristal runico esmeralda
			_draw_card_backdrop(r, Color("#1D132B"), Color("#38D399"), 0.28)
			draw_rect(Rect2(c.x - 20, c.y + 6, 40, 7), Color("#4A4036"), true)
			draw_rect(Rect2(c.x - 13, c.y - 1, 26, 7), Color("#6E5F4F"), true)
			draw_rect(Rect2(c.x - 7, c.y - 7, 14, 6), Color("#8C7A65"), true)
			_draw_diamond(c + Vector2(0, -16), 6.5, Color("#38D399"))
			# Columnas laterales
			draw_rect(Rect2(c.x - 26, c.y - 10, 4, 23), Color("#2B2638"), true)
			draw_rect(Rect2(c.x + 22, c.y - 10, 4, 23), Color("#2B2638"), true)

		"cyber_stadium":
			# Estadio Futurista: Cancha verde, bases Azul y Roja y reflectores dorados
			_draw_card_backdrop(r, Color("#11291F"), Color("#F5B700"), 0.26)
			draw_rect(Rect2(6, c.y - 10, r.size.x - 12, 22), Color(0.16, 0.46, 0.30, 0.65), true)
			draw_rect(Rect2(6, c.y - 10, r.size.x - 12, 22), Color(0.95, 0.97, 1.0, 0.45), false, 1.5)
			draw_line(Vector2(c.x, c.y - 10), Vector2(c.x, c.y + 12), Color(0.95, 0.97, 1.0, 0.45), 1.5)
			draw_circle(c + Vector2(0, 1), 6.0, Color(0.96, 0.72, 0.0, 0.35))
			draw_rect(Rect2(8, c.y - 5, 5, 12), Color("#3388FF"), true)
			draw_rect(Rect2(r.size.x - 13, c.y - 5, 5, 12), Color("#EE4444"), true)

	var border_col := UIThemeStyler.ACCENT if is_selected else Color("#2E3542")
	draw_rect(r, border_col, false, 2.0)


func _draw_action_art(r: Rect2, act_id: String) -> void:
	var c := r.get_center()
	if act_id == "create_lan":
		_draw_card_backdrop(r, Color("#142029"), Color("#F5B700"), 0.25)
		draw_circle(c, 16.0, Color(0.96, 0.72, 0.0, 0.20))
		draw_arc(c, 16.0, 0.0, TAU, 32, Color("#F5B700"), 2.2, true)
		draw_line(c + Vector2(-8, 0), c + Vector2(8, 0), Color("#F5B700"), 2.8)
		draw_line(c + Vector2(0, -8), c + Vector2(0, 8), Color("#F5B700"), 2.8)
	else:
		_draw_card_backdrop(r, Color("#132026"), Color("#20C997"), 0.25)
		draw_circle(c + Vector2(0, 8), 4.0, Color("#20C997"))
		draw_arc(c + Vector2(0, 8), 11.0, -PI * 0.78, -PI * 0.22, 20, Color("#20C997"), 2.2, true)
		draw_arc(c + Vector2(0, 8), 18.0, -PI * 0.78, -PI * 0.22, 24, Color("#20C997"), 2.2, true)
	draw_rect(r, UIThemeStyler.ACCENT if is_selected else Color("#2E3542"), false, 2.0)


# ==============================================================================
# PRIMITIVAS VECTORIALES AUXILIARES
# ==============================================================================

func _draw_card_backdrop(r: Rect2, bg: Color, accent: Color, glow_alpha: float) -> void:
	draw_rect(r, bg, true)
	var glow_rect := Rect2(0, r.size.y * 0.55, r.size.x, r.size.y * 0.45)
	draw_rect(glow_rect, Color(accent.r, accent.g, accent.b, glow_alpha * 0.35), true)
	draw_line(Vector2(0, r.size.y - 2), Vector2(r.size.x, r.size.y - 2), Color(accent.r, accent.g, accent.b, 0.7), 2.0)


func _draw_storm_rings(c: Vector2) -> void:
	draw_arc(c, 24.0, 0.0, TAU, 36, Color(0.62, 0.32, 0.92, 0.75), 2.5, true)
	draw_arc(c, 17.0, 0.0, TAU, 32, Color(0.96, 0.72, 0.0, 0.45), 1.5, true)


func _draw_mini_soldier(pos: Vector2, col: Color, sc: float = 1.0) -> void:
	# Cabeza + visor + hombros estilizados
	var head_c := pos + Vector2(0, -6.5 * sc)
	draw_circle(head_c, 4.2 * sc, col)
	draw_rect(Rect2(head_c.x - 3.0 * sc, head_c.y - 1.2 * sc, 6.0 * sc, 2.2 * sc), Color("#111317"), true)
	var body_poly := PackedVector2Array([
		pos + Vector2(-6.0 * sc, -1.0 * sc),
		pos + Vector2(6.0 * sc, -1.0 * sc),
		pos + Vector2(7.5 * sc, 7.0 * sc),
		pos + Vector2(-7.5 * sc, 7.0 * sc),
	])
	draw_colored_polygon(body_poly, col.darkened(0.18))


func _draw_crown(pos: Vector2, col: Color) -> void:
	var pts := PackedVector2Array([
		pos + Vector2(-7, 3),
		pos + Vector2(-7, -3),
		pos + Vector2(-3, 0),
		pos + Vector2(0, -5),
		pos + Vector2(3, 0),
		pos + Vector2(7, -3),
		pos + Vector2(7, 3),
	])
	draw_colored_polygon(pts, col)


func _draw_zombie_head(pos: Vector2, sc: float) -> void:
	var z_col := Color(0.24, 0.72, 0.30)
	draw_circle(pos + Vector2(0, -4.0 * sc), 5.5 * sc, z_col)
	draw_rect(Rect2(pos.x - 4.5 * sc, pos.y - 1.0 * sc, 9.0 * sc, 6.0 * sc), z_col.darkened(0.22), true)
	# Ojos brillantes amarillos/rojos
	draw_circle(pos + Vector2(-2.2 * sc, -4.2 * sc), 1.4 * sc, Color("#F5B700"))
	draw_circle(pos + Vector2(2.2 * sc, -4.2 * sc), 1.4 * sc, Color("#F5B700"))


func _draw_diamond(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array([
		c + Vector2(0, -r),
		c + Vector2(r * 0.75, 0),
		c + Vector2(0, r),
		c + Vector2(-r * 0.75, 0),
	])
	draw_colored_polygon(pts, col)
