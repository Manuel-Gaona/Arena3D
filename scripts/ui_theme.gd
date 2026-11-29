extends RefCounted
class_name UIThemeStyler
## Tema visual Tactico Solido / Moderno Limpio (sin transparencias, sin blur, sin neon).
## Paleta: grafito mate (#14171C / #1E232B), bordes nitidos de 2px (#2E3542) y acento ambar (#F5B700).

const BG_PRIMARY := Color("#14171C")
const BG_SECONDARY := Color("#1E232B")
const BG_INPUT := Color("#0F1216")
const BG_HOVER := Color("#272E3A")
const BG_SELECTED := Color("#262D38")
const BORDER := Color("#2E3542")
const BORDER_HOVER := Color("#525E73")
const ACCENT := Color("#F5B700")
const ACCENT_HOVER := Color("#FFC928")
const ACCENT_PRESSED := Color("#D49E00")
const DANGER := Color("#E63946")
const TEXT_MAIN := Color("#F4F6F8")
const TEXT_SUB := Color("#A0AAB8")
const TEXT_DARK := Color("#111317")


static func apply_commercial_theme(ui_root: Node) -> void:
	if VisualKit.is_headless():
		return

	var theme := Theme.new()

	var font_reg := SystemFont.new()
	font_reg.font_names = PackedStringArray(["Segoe UI Variable Text", "Segoe UI", "Inter", "Roboto", "Arial"])
	font_reg.font_weight = 400

	var font_bold := SystemFont.new()
	font_bold.font_names = PackedStringArray(["Segoe UI Variable Text", "Segoe UI", "Inter", "Roboto", "Arial"])
	font_bold.font_weight = 700

	theme.default_font = font_reg
	theme.default_font_size = 14
	theme.set_color(&"font_color", &"Label", TEXT_MAIN)

	# --- Variaciones de Etiquetas ---
	theme.set_type_variation(&"TitleLabel", &"Label")
	theme.set_font(&"font", &"TitleLabel", font_bold)
	theme.set_font_size(&"font_size", &"TitleLabel", 28)
	theme.set_color(&"font_color", &"TitleLabel", TEXT_MAIN)

	theme.set_type_variation(&"HeaderLabel", &"Label")
	theme.set_font(&"font", &"HeaderLabel", font_bold)
	theme.set_font_size(&"font_size", &"HeaderLabel", 12)
	theme.set_color(&"font_color", &"HeaderLabel", ACCENT)

	theme.set_type_variation(&"MutedLabel", &"Label")
	theme.set_font(&"font", &"MutedLabel", font_reg)
	theme.set_font_size(&"font_size", &"MutedLabel", 13)
	theme.set_color(&"font_color", &"MutedLabel", TEXT_SUB)

	theme.set_type_variation(&"BigNumberLabel", &"Label")
	theme.set_font(&"font", &"BigNumberLabel", font_bold)
	theme.set_font_size(&"font_size", &"BigNumberLabel", 48)
	theme.set_color(&"font_color", &"BigNumberLabel", TEXT_MAIN)

	theme.set_type_variation(&"ToastLabel", &"Label")
	theme.set_font(&"font", &"ToastLabel", font_bold)
	theme.set_font_size(&"font_size", &"ToastLabel", 24)
	theme.set_color(&"font_color", &"ToastLabel", ACCENT)
	theme.set_constant(&"outline_size", &"ToastLabel", 6)
	theme.set_color(&"font_outline_color", &"ToastLabel", TEXT_DARK)

	# --- Boton Base + OptionButton ---
	var btn_norm := _box(BG_SECONDARY, BORDER, 2, 3, 14.0, 10.0)
	var btn_hov := _box(BG_HOVER, BORDER_HOVER, 2, 3, 14.0, 10.0)
	var btn_foc := _box(BG_HOVER, ACCENT, 3, 3, 14.0, 10.0)
	var btn_prs := _box(BG_PRIMARY, ACCENT, 2, 3, 14.0, 10.0)
	var btn_dis := _box(BG_INPUT, BORDER, 2, 3, 14.0, 10.0)

	for cls in [&"Button", &"OptionButton"]:
		theme.set_stylebox(&"normal", cls, btn_norm)
		theme.set_stylebox(&"hover", cls, btn_hov)
		theme.set_stylebox(&"pressed", cls, btn_prs)
		theme.set_stylebox(&"focus", cls, btn_foc)
		theme.set_stylebox(&"disabled", cls, btn_dis)
		theme.set_color(&"font_color", cls, TEXT_MAIN)
		theme.set_color(&"font_hover_color", cls, TEXT_MAIN)
		theme.set_color(&"font_focus_color", cls, TEXT_MAIN)
		theme.set_color(&"font_pressed_color", cls, ACCENT)
		theme.set_color(&"font_disabled_color", cls, TEXT_SUB)

	# --- PrimaryButton (Accion principal ambar solida) ---
	theme.set_type_variation(&"PrimaryButton", &"Button")
	var pri_norm := _box(ACCENT, ACCENT, 2, 3, 16.0, 11.0)
	var pri_hov := _box(ACCENT_HOVER, TEXT_MAIN, 2, 3, 16.0, 11.0)
	var pri_foc := _box(ACCENT_HOVER, TEXT_MAIN, 3, 3, 16.0, 11.0)
	var pri_prs := _box(ACCENT_PRESSED, ACCENT_PRESSED, 2, 3, 16.0, 11.0)
	theme.set_stylebox(&"normal", &"PrimaryButton", pri_norm)
	theme.set_stylebox(&"hover", &"PrimaryButton", pri_hov)
	theme.set_stylebox(&"focus", &"PrimaryButton", pri_foc)
	theme.set_stylebox(&"pressed", &"PrimaryButton", pri_prs)
	theme.set_font(&"font", &"PrimaryButton", font_bold)
	theme.set_font_size(&"font_size", &"PrimaryButton", 16)
	theme.set_color(&"font_color", &"PrimaryButton", TEXT_DARK)
	theme.set_color(&"font_hover_color", &"PrimaryButton", TEXT_DARK)
	theme.set_color(&"font_focus_color", &"PrimaryButton", TEXT_DARK)
	theme.set_color(&"font_pressed_color", &"PrimaryButton", TEXT_DARK)

	# --- GhostButton (Secundario discreto solido) ---
	theme.set_type_variation(&"GhostButton", &"Button")
	var gh_norm := _box(BG_PRIMARY, BORDER, 2, 3, 14.0, 9.0)
	var gh_hov := _box(BG_HOVER, TEXT_SUB, 2, 3, 14.0, 9.0)
	var gh_foc := _box(BG_HOVER, ACCENT, 3, 3, 14.0, 9.0)
	theme.set_stylebox(&"normal", &"GhostButton", gh_norm)
	theme.set_stylebox(&"hover", &"GhostButton", gh_hov)
	theme.set_stylebox(&"focus", &"GhostButton", gh_foc)
	theme.set_stylebox(&"pressed", &"GhostButton", gh_norm)
	theme.set_color(&"font_color", &"GhostButton", TEXT_SUB)
	theme.set_color(&"font_hover_color", &"GhostButton", TEXT_MAIN)
	theme.set_color(&"font_focus_color", &"GhostButton", TEXT_MAIN)

	# --- CardButton y SelectedCardButton (Tarjetas de modo y pestanas) ---
	theme.set_type_variation(&"CardButton", &"Button")
	var card_b_n := _box(BG_SECONDARY, BORDER, 2, 3, 14.0, 10.0)
	var card_b_h := _box(BG_HOVER, BORDER_HOVER, 2, 3, 14.0, 10.0)
	var card_b_f := _box(BG_HOVER, ACCENT, 3, 3, 14.0, 10.0)
	theme.set_stylebox(&"normal", &"CardButton", card_b_n)
	theme.set_stylebox(&"hover", &"CardButton", card_b_h)
	theme.set_stylebox(&"focus", &"CardButton", card_b_f)
	theme.set_stylebox(&"pressed", &"CardButton", _box(BG_SELECTED, ACCENT, 2, 3, 14.0, 10.0))

	theme.set_type_variation(&"SelectedCardButton", &"Button")
	var sel_b_n := _box(BG_SELECTED, ACCENT, 2, 3, 14.0, 10.0)
	var sel_b_h := _box(BG_HOVER, ACCENT_HOVER, 2, 3, 14.0, 10.0)
	var sel_b_f := _box(BG_HOVER, TEXT_MAIN, 3, 3, 14.0, 10.0)
	theme.set_stylebox(&"normal", &"SelectedCardButton", sel_b_n)
	theme.set_stylebox(&"hover", &"SelectedCardButton", sel_b_h)
	theme.set_stylebox(&"focus", &"SelectedCardButton", sel_b_f)
	theme.set_stylebox(&"pressed", &"SelectedCardButton", sel_b_n)
	theme.set_font(&"font", &"SelectedCardButton", font_bold)

	# --- LineEdit ---
	var inp_norm := _box(BG_INPUT, BORDER, 2, 3, 12.0, 7.0)
	var inp_foc := _box(BG_INPUT, ACCENT, 2, 3, 12.0, 7.0)
	theme.set_stylebox(&"normal", &"LineEdit", inp_norm)
	theme.set_stylebox(&"focus", &"LineEdit", inp_foc)
	theme.set_color(&"font_color", &"LineEdit", TEXT_MAIN)
	theme.set_color(&"font_placeholder_color", &"LineEdit", TEXT_SUB)

	# --- PopupMenu (desplegables OptionButton) ---
	var pop_bg := _box(BG_SECONDARY, BORDER, 2, 3, 8.0, 8.0)
	var pop_hov := _box(BG_HOVER, ACCENT, 1, 2, 8.0, 6.0)
	theme.set_stylebox(&"panel", &"PopupMenu", pop_bg)
	theme.set_stylebox(&"hover", &"PopupMenu", pop_hov)
	theme.set_color(&"font_color", &"PopupMenu", TEXT_MAIN)
	theme.set_color(&"font_hover_color", &"PopupMenu", ACCENT)

	# --- ProgressBar, Separadores y ScrollBar ---
	var bar_bg := _box(BG_INPUT, BORDER, 2, 2, 0.0, 0.0)
	theme.set_stylebox(&"background", &"ProgressBar", bar_bg)

	var sep := StyleBoxLine.new()
	sep.color = BORDER
	sep.thickness = 2
	theme.set_stylebox(&"separator", &"HSeparator", sep)

	var sb_grab := _box(BORDER_HOVER, Color.TRANSPARENT, 0, 2, 2.0, 2.0)
	var sb_grab_h := _box(ACCENT, Color.TRANSPARENT, 0, 2, 2.0, 2.0)
	var sb_track := _box(BG_INPUT, Color.TRANSPARENT, 0, 2, 2.0, 2.0)
	theme.set_stylebox(&"grabber", &"VScrollBar", sb_grab)
	theme.set_stylebox(&"grabber_highlight", &"VScrollBar", sb_grab_h)
	theme.set_stylebox(&"scroll", &"VScrollBar", sb_track)

	# --- PanelContainer base y SecondaryPanel (100% opacos) ---
	var panel_pri := _box(BG_PRIMARY, BORDER, 2, 3, 20.0, 16.0)
	theme.set_stylebox(&"panel", &"PanelContainer", panel_pri)

	theme.set_type_variation(&"SecondaryPanel", &"PanelContainer")
	var panel_sec := _box(BG_SECONDARY, BORDER, 2, 3, 16.0, 12.0)
	theme.set_stylebox(&"panel", &"SecondaryPanel", panel_sec)

	for child in ui_root.get_children():
		if child is Control:
			(child as Control).theme = theme


static func _box(bg: Color, border: Color, bw: int, radius: int, pad_x: float, pad_y: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = bw
	sb.border_width_right = bw
	sb.border_width_top = bw
	sb.border_width_bottom = bw
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb
