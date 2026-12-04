class_name UIKit
extends RefCounted
## Sistema visual "Cinza e Brasa" (design final, canvas do Claude Design): tokens de cor, fontes, tema e
## construtores de UI. Tudo é construído em código; os mesmos nomes de constantes do protótipo continuam
## valendo, então toda tela antiga herda o visual novo. Animações e sons ficam em UIFx e no autoload Juice.

# ---- tokens (ver ui.css do design)
const BG := Color("0c0d10")
const PANEL := Color("14161b")
const PANEL_LIGHT := Color("1b1e25")
const PANEL_3 := Color("242832")
const BORDER := Color(0.925, 0.91, 0.875, 0.13)
const BORDER_STRONG := Color(0.925, 0.91, 0.875, 0.22)
const ACCENT := Color("f2a33c")       ## brasa
const ACCENT_HI := Color("ffb650")
const SOUL := Color("63e0d0")         ## alma
const LIFE := Color("e5484d")
const ES := Color("6cb6ff")
const TEXT := Color("ece8df")
const TEXT_2 := Color("b4b0a6")
const TEXT_DIM := Color("8f8c84")
const GOOD := Color("6fd08a")
const BAD := Color("ff7a7a")
const RARITY := [Color("c9c6be"), Color("7fa6ff"), Color("f3d35b"), Color("f0803c")]

## Fontes do design: Barlow (texto), Barlow Condensed (números e rótulos), Cinzel (títulos).
## Se os .ttf estiverem em res://assets/fonts/ eles são usados; senão, a fonte do sistema mais parecida.
const FONT_FILES := {
	"body": ["res://assets/fonts/Barlow-Medium.ttf", "res://assets/fonts/Barlow-Regular.ttf"],
	"body_bold": ["res://assets/fonts/Barlow-SemiBold.ttf", "res://assets/fonts/Barlow-Bold.ttf"],
	"cond": ["res://assets/fonts/BarlowCondensed-SemiBold.ttf", "res://assets/fonts/BarlowCondensed-Medium.ttf"],
	"caps": ["res://assets/fonts/BarlowCondensed-SemiBold.ttf", "res://assets/fonts/BarlowCondensed-Medium.ttf"],
	"display": ["res://assets/fonts/Cinzel-Bold.ttf", "res://assets/fonts/Cinzel-SemiBold.ttf", "res://assets/fonts/Cinzel-VariableFont_wght.ttf"],
}
const FONT_SYSTEM := {
	"body": [["Barlow", "Segoe UI", "Helvetica Neue", "Arial"], 500],
	"body_bold": [["Barlow", "Segoe UI Semibold", "Segoe UI", "Arial"], 650],
	"cond": [["Barlow Condensed", "Bahnschrift SemiCondensed", "Bahnschrift", "Roboto Condensed", "Arial Narrow"], 600],
	"caps": [["Barlow Condensed", "Bahnschrift SemiCondensed", "Bahnschrift", "Roboto Condensed", "Arial Narrow"], 600],
	"display": [["Cinzel", "Trajan Pro", "Constantia", "Palatino Linotype", "Georgia", "Times New Roman"], 700],
}
static var _fonts := {}

static func font(kind: String = "body") -> Font:
	if _fonts.has(kind):
		return _fonts[kind]
	var f: Font = null
	for path in FONT_FILES.get(kind, []):
		if ResourceLoader.exists(path):
			f = load(path)
			break
	if f == null:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(FONT_SYSTEM[kind][0])
		sf.font_weight = FONT_SYSTEM[kind][1]
		sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		sf.hinting = TextServer.HINTING_LIGHT
		sf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		f = sf
	if kind == "cond" or kind == "display" or kind == "caps":
		# rótulos e títulos respiram (letter-spacing do design: .label 0.14em, .display 0.06em)
		var fv := FontVariation.new()
		fv.base_font = f
		fv.spacing_glyph = {"cond": 1, "display": 2, "caps": 2}[kind]
		if kind == "display" and f is FontFile:
			fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
		f = fv
	_fonts[kind] = f
	return f

static func style(bg: Color, border: Color = BORDER, bw: int = 1, radius: int = 6, pad: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.anti_aliasing = true
	return sb

static func style_pad(bg: Color, border: Color, bw: int, radius: int, px: int, py: int) -> StyleBoxFlat:
	var sb := style(bg, border, bw, radius, 0)
	sb.content_margin_left = px
	sb.content_margin_right = px
	sb.content_margin_top = py
	sb.content_margin_bottom = py
	return sb

## Painel com sombra suave (cartas, modais, tooltips).
static func style_card(bg: Color, border: Color, radius: int = 10, pad: int = 16, shadow: float = 18.0) -> StyleBoxFlat:
	var sb := style(bg, border, 1, radius, pad)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = int(shadow)
	sb.shadow_offset = Vector2(0, 6)
	return sb

static func _circle_tex(r: int, col: Color, ring: Color = Color(0, 0, 0, 0)) -> ImageTexture:
	var img := Image.create(r * 2 + 2, r * 2 + 2, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(r + 1, r + 1)
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			var a := clampf(r - d + 0.5, 0.0, 1.0)
			if a <= 0.0:
				continue
			var cc := col
			if ring.a > 0.0 and d > r - 2.5:
				cc = ring
			img.set_pixel(x, y, Color(cc.r, cc.g, cc.b, cc.a * a))
	return ImageTexture.create_from_image(img)

static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font("body")
	t.default_font_size = 15
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("panel", "PanelContainer", style(PANEL, BORDER, 1, 8, 10))
	t.set_stylebox("panel", "Panel", style(PANEL, BORDER, 1, 8, 10))
	# botões: escuros, borda fina; hover acende a brasa
	t.set_stylebox("normal", "Button", style_pad(PANEL_LIGHT, BORDER_STRONG, 1, 6, 12, 7))
	t.set_stylebox("hover", "Button", style_pad(PANEL_3, ACCENT, 1, 6, 12, 7))
	t.set_stylebox("pressed", "Button", style_pad(Color("101216"), ACCENT_HI, 1, 6, 12, 7))
	t.set_stylebox("hover_pressed", "Button", style_pad(Color("101216"), ACCENT_HI, 1, 6, 12, 7))
	t.set_stylebox("disabled", "Button", style_pad(Color(0.08, 0.085, 0.1, 0.6), Color(1, 1, 1, 0.05), 1, 6, 12, 7))
	var focus := style_pad(Color(0, 0, 0, 0), Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.7), 2, 7, 12, 7)
	focus.draw_center = false
	t.set_stylebox("focus", "Button", focus)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", ACCENT_HI)
	t.set_color("font_focus_color", "Button", TEXT)
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.54, 0.5, 0.55))
	t.set_font("font", "Button", font("body_bold"))
	# tooltip de vidro
	t.set_stylebox("panel", "TooltipPanel", style_card(Color(0.035, 0.038, 0.047, 0.97), Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.55), 8, 12, 12))
	t.set_color("font_color", "TooltipLabel", TEXT)
	# TabContainer: abas sublinhadas (como a navegação do hub no design)
	t.set_stylebox("panel", "TabContainer", style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 10))
	var tab_on := style_pad(Color(0, 0, 0, 0), ACCENT, 0, 0, 14, 8)
	tab_on.border_width_bottom = 2
	t.set_stylebox("tab_selected", "TabContainer", tab_on)
	t.set_stylebox("tab_unselected", "TabContainer", style_pad(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 14, 8))
	var tab_hover := style_pad(Color(1, 1, 1, 0.03), BORDER_STRONG, 0, 4, 14, 8)
	tab_hover.border_width_bottom = 2
	t.set_stylebox("tab_hovered", "TabContainer", tab_hover)
	t.set_color("font_selected_color", "TabContainer", TEXT)
	t.set_color("font_unselected_color", "TabContainer", TEXT_DIM)
	t.set_color("font_hovered_color", "TabContainer", TEXT_2)
	t.set_font("font", "TabContainer", font("cond"))
	t.set_font_size("font_size", "TabContainer", 17)
	# campos
	t.set_stylebox("normal", "LineEdit", style_pad(PANEL, BORDER_STRONG, 1, 6, 10, 7))
	t.set_stylebox("focus", "LineEdit", style_pad(PANEL, ACCENT, 1, 6, 10, 7))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", TEXT_DIM)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("selection_color", "LineEdit", Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.35))
	t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font("bold_font", "RichTextLabel", font("body_bold"))
	t.set_font("normal_font", "RichTextLabel", font("body"))
	# barras
	t.set_stylebox("background", "ProgressBar", style(Color("0f1013"), BORDER, 1, 4, 0))
	t.set_stylebox("fill", "ProgressBar", style(ACCENT, ACCENT, 0, 4, 0))
	# scrollbars finas
	for sb_name in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb_name, style(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 3, 3))
		t.set_stylebox("grabber", sb_name, style(PANEL_3, Color(0, 0, 0, 0), 0, 3, 3))
		t.set_stylebox("grabber_highlight", sb_name, style(Color("343947"), Color(0, 0, 0, 0), 0, 3, 3))
		t.set_stylebox("grabber_pressed", sb_name, style(ACCENT.darkened(0.3), Color(0, 0, 0, 0), 0, 3, 3))
	# sliders e checkboxes (tela de Opções)
	var track := style(Color("0f1013"), BORDER_STRONG, 1, 3, 0)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	var area := style(ACCENT, ACCENT, 0, 3, 0)
	area.content_margin_top = 3
	area.content_margin_bottom = 3
	t.set_stylebox("grabber_area", "HSlider", area)
	t.set_stylebox("grabber_area_highlight", "HSlider", area)
	t.set_icon("grabber", "HSlider", _diamond_tex(11, TEXT, Color("0c0d10")))
	t.set_icon("grabber_highlight", "HSlider", _diamond_tex(12, Color.WHITE, ACCENT))
	t.set_icon("checked", "CheckButton", _toggle_tex(true))
	t.set_icon("unchecked", "CheckButton", _toggle_tex(false))
	t.set_stylebox("normal", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("hover", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("pressed", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("hover_pressed", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("focus", "CheckButton", focus)
	t.set_stylebox("normal", "OptionButton", style_pad(PANEL_LIGHT, BORDER_STRONG, 1, 6, 12, 7))
	t.set_stylebox("hover", "OptionButton", style_pad(PANEL_3, ACCENT, 1, 6, 12, 7))
	t.set_stylebox("panel", "PopupMenu", style_card(PANEL, BORDER_STRONG, 8, 6, 10))
	t.set_stylebox("hover", "PopupMenu", style(PANEL_3, Color(0, 0, 0, 0), 0, 4, 4))
	t.set_stylebox("panel", "AcceptDialog", style_card(PANEL, ACCENT, 10, 18, 20))
	t.set_stylebox("separator", "HSeparator", _hair_style())
	t.set_constant("separation", "HSeparator", 12)
	return t

## Losango (puxador dos sliders no design).
static func _diamond_tex(r: int, col: Color, ring: Color) -> ImageTexture:
	var n := r * 2 + 2
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(r + 1, r + 1)
	for y in range(n):
		for x in range(n):
			var d := absf(x + 0.5 - c.x) + absf(y + 0.5 - c.y)
			var a := clampf(r - d + 0.5, 0.0, 1.0)
			if a <= 0.0:
				continue
			var cc := ring if d > r - 2.5 else col
			img.set_pixel(x, y, Color(cc.r, cc.g, cc.b, a))
	return ImageTexture.create_from_image(img)

static func _hair_style() -> StyleBoxLine:
	var l := StyleBoxLine.new()
	l.color = BORDER
	l.thickness = 1
	return l

static func _toggle_tex(on: bool) -> ImageTexture:
	var w := 38
	var h := 20
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var track_col: Color = ACCENT if on else PANEL_3
	var knob_x: float = (w - h * 0.5) if on else h * 0.5
	for y in range(h):
		for x in range(w):
			var p := Vector2(x + 0.5, y + 0.5)
			var dx := clampf(p.x, h * 0.5, w - h * 0.5)
			var d := p.distance_to(Vector2(dx, h * 0.5))
			var a := clampf(h * 0.5 - d + 0.5, 0.0, 1.0)
			if a <= 0.0:
				continue
			var col := track_col
			if p.distance_to(Vector2(knob_x, h * 0.5)) < h * 0.5 - 3.0:
				col = Color.WHITE if on else TEXT_DIM
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
	return ImageTexture.create_from_image(img)

# ================================================================== construtores
## Label. Texto todo em MAIÚSCULAS vira rótulo condensado (o estilo .label do design) automaticamente.
static func label(text: String, size: int = 15, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if text.length() >= 3 and text == text.to_upper() and text != text.to_lower():
		l.add_theme_font_override("font", font("caps"))
	return l

## Título com a fonte de exibição (Cinzel).
static func title(text: String, size: int = 28, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font("display"))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

## Número grande condensado (contadores, stats).
static func num(text: String, size: int = 24, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font("cond"))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

## Rótulo pequeno em caixa-alta, cinza (o .label do design).
static func caps(text: String, color: Color = TEXT_DIM, size: int = 13) -> Label:
	return label(text.to_upper(), size, color)

static func button(text: String, on_press: Callable = Callable(), min_w: float = 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	if min_w > 0.0:
		b.custom_minimum_size.x = min_w
	if on_press.is_valid():
		b.pressed.connect(on_press)
	return b

## Botão principal: brasa cheia, texto escuro.
static func button_primary(text: String, on_press: Callable = Callable(), min_w: float = 0.0) -> Button:
	var b := button(text, on_press, min_w)
	b.add_theme_stylebox_override("normal", style_pad(ACCENT, ACCENT, 1, 6, 16, 9))
	b.add_theme_stylebox_override("hover", style_pad(ACCENT_HI, Color.WHITE, 1, 6, 16, 9))
	b.add_theme_stylebox_override("pressed", style_pad(ACCENT.darkened(0.15), ACCENT_HI, 1, 6, 16, 9))
	b.add_theme_stylebox_override("hover_pressed", style_pad(ACCENT.darkened(0.15), ACCENT_HI, 1, 6, 16, 9))
	b.add_theme_stylebox_override("disabled", style_pad(ACCENT.darkened(0.6), Color(0, 0, 0, 0), 1, 6, 16, 9))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, Color("0c0d10"))
	b.add_theme_color_override("font_disabled_color", Color(0, 0, 0, 0.45))
	return b

## Botão discreto (sem fundo).
static func button_quiet(text: String, on_press: Callable = Callable(), min_w: float = 0.0) -> Button:
	var b := button(text, on_press, min_w)
	b.add_theme_stylebox_override("normal", style_pad(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 6, 10, 7))
	b.add_theme_stylebox_override("hover", style_pad(Color(1, 1, 1, 0.05), Color(0, 0, 0, 0), 0, 6, 10, 7))
	b.add_theme_color_override("font_color", TEXT_2)
	return b

## Chip (etiqueta arredondada).
static func chip(text: String, color: Color = TEXT_2, filled: bool = false) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := style_pad(Color(color.r, color.g, color.b, 0.16) if filled else Color(0, 0, 0, 0), Color(color.r, color.g, color.b, 0.6), 1, 999, 10, 3)
	p.add_theme_stylebox_override("panel", sb)
	var l := label(text, 13, color)
	l.add_theme_font_override("font", font("cond"))
	p.add_child(l)
	return p

static func rich(bbcode: String = "", min_size: Vector2 = Vector2.ZERO) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.custom_minimum_size = min_size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.text = bbcode
	return r

static func panel(bg: Color = PANEL, border: Color = BORDER) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(bg, border, 1, 8, 10))
	return p

## Painel elevado com sombra (cartas, janelas).
static func card(bg: Color = PANEL, border: Color = BORDER_STRONG, pad: int = 16) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style_card(bg, border, 10, pad))
	return p

## Linha fina (o .hair do design).
static func hair() -> HSeparator:
	return HSeparator.new()

static func vbox(sep: int = 6) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v

static func hbox(sep: int = 6) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h

static func scroll(content: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.follow_focus = true
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(content)
	return s

static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()

static func hex(c: Color) -> String:
	return "#" + c.to_html(false)

## Painel de tooltip em BBCode (para usar em _make_custom_tooltip).
static func tooltip_panel(bbcode: String, width: float = 340.0) -> Control:
	var r := rich(bbcode, Vector2(width, 0))
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return r

static func fmt_time(sec: float) -> String:
	var s := int(sec)
	return "%d:%02d" % [s / 60, s % 60]

## Número com separador de milhar ("12.345").
static func fmt_int(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out
