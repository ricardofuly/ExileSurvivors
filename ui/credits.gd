extends Control
## Créditos (design: board "Créditos"): rolagem automática sobre o fundo animado; passar o mouse pausa,
## segurar Espaço acelera ×3. Assets de terceiros conforme as licenças incluídas nos pacotes do projeto.

## Edite a primeira linha com o seu nome ou estúdio.
const CREDITS := [
	["Criação, design e programação", [["[SEU NOME OU ESTÚDIO]", ""]]],
	["Personagens", [["Pacote de personagens low-poly (FBX)", "assets/characters"], ["Personagens procedurais", "gerados pelo criador de personagens do projeto"]]],
	["Cenário", [["Stylized Nature MegaKit (Standard)", "Quaternius"]]],
	["Efeitos visuais", [
		["Magic Circles 3D Free · Storm & Wind 3D Free", "heyheythere"],
		["EDGEFLUX Lite · GLACILUX Lite", "gennai"],
		["Battle, Dark Magic, Electric, Explosion e Status FX · Magic Projectiles", "Binbun3D · CC0"],
		["Movement VFX · Nature VFX", "Pixel Dreamer Studio"],
		["Hit & Impact VFX + SFX Sampler", "SquigglyFish · CC0"],
		["Emberset VFX", ""],
		["Energy Beams FX", "MIT"],
		["Stylized VFX Pack: 17 Effects", ""],
		["Tornado, Shield, Chest Looting e Loot VFX", ""],
	]],
	["Interface", [["Sistema visual \"Cinza e Brasa\"", "desenhado no Claude Design"],
		["Ícones de interface (game-icons.net)", "Lorc, Delapouite, Carl Olsen, Sbed, Skoll e Zeromancer · CC BY 3.0"]]],
	["Música e som", [["Música: Eternity Pack", "DavidKBD"], ["Cozy UI SFX Lite", "friedspin"], ["Free Sounds Pack", "efeitos e ambientes"],
		["Trilha adaptativa e tambores", "mixagem e síntese em código"]]],
	["Grama e props", [["BinbunGrass (shader de grama)", "Binbun3D"], ["Baú (Chest Looting VFX)", ""]]],
	["Feito com", [["Godot Engine 4.7 .NET", "Juan Linietsky, Ariel Manzur e colaboradores · MIT"]]],
]
const FONT_CREDITS := ["Tipografia", [["Cinzel", "Natanael Gama · SIL Open Font License"], ["Barlow e Barlow Condensed", "Jeremy Tribby · SIL Open Font License"]]]

var scroller: Control
var content: VBoxContainer
var speed := 46.0
var hovering := false
var speed_lbl: Label
var speed_btn: Button
var fast_toggle := false

func _ready() -> void:
	add_to_group(Gamepad.OVERLAY_GROUP)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := Control.new()
	bg.set_script(load("res://ui/menu_bg.gd"))
	add_child(bg)
	UIFx.fade_in(self, 0.3)
	scroller = Control.new()
	scroller.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroller.clip_contents = true
	scroller.mouse_filter = Control.MOUSE_FILTER_PASS
	scroller.mouse_entered.connect(func(): hovering = true)
	scroller.mouse_exited.connect(func(): hovering = false)
	add_child(scroller)
	content = UIKit.vbox(10)
	content.custom_minimum_size.x = 900
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	scroller.add_child(content)
	var tt := UIKit.title("EXILE
SURVIVORS", 64, UIKit.TEXT)
	tt.add_theme_constant_override("line_spacing", -18)
	_line(tt)
	var ln := CenterContainer.new()
	var bar := ColorRect.new()
	bar.color = UIKit.ACCENT
	bar.custom_minimum_size = Vector2(220, 2)
	ln.add_child(bar)
	content.add_child(ln)
	_gap(70)
	var sections: Array = CREDITS.duplicate()
	if ResourceLoader.exists("res://assets/fonts/Cinzel-Bold.ttf") or ResourceLoader.exists("res://assets/fonts/Barlow-Medium.ttf"):
		sections.insert(sections.size() - 1, FONT_CREDITS)
	for sec in sections:
		var cap := UIKit.caps(sec[0], UIKit.ACCENT, 15)
		var fv := FontVariation.new()
		fv.base_font = UIKit.font("caps")
		fv.spacing_glyph = 6
		cap.add_theme_font_override("font", fv)
		_line(cap)
		_gap(14)
		for item in sec[1]:
			var nm := UIKit.label(item[0], 26, UIKit.TEXT)
			nm.add_theme_font_override("font", UIKit.font("body_bold"))
			if str(item[0]).begins_with("["):
				nm.add_theme_color_override("font_color", UIKit.ACCENT)
			_line(nm)
			if item[1] != "":
				_line(UIKit.label(item[1], 16, UIKit.TEXT_DIM))
			_gap(10)
		_gap(64)
	_gap(40)
	_line(UIKit.title("Obrigado por jogar", 34, UIKit.TEXT))
	_gap(500)

	# coluna fixa à esquerda (design): voltar + título; controles embaixo
	var left := UIKit.vbox(26)
	left.position = Vector2(56, 52)
	add_child(left)
	var top := UIKit.hbox(10)
	left.add_child(top)
	var back := UIKit.button_quiet("←  VOLTAR", close)
	back.add_theme_font_override("font", UIKit.font("caps"))
	back.add_theme_font_size_override("font_size", 16)
	back.add_theme_stylebox_override("normal", UIKit.style_pad(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0, 2))
	back.set_meta("sfx", "back")
	top.add_child(back)
	top.add_child(_cap_key("ESC"))
	left.add_child(UIKit.title("Créditos", 42))
	var foot := UIKit.vbox(14)
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	foot.offset_left = 56
	foot.offset_top = -130
	foot.offset_right = 520
	add_child(foot)
	var row := UIKit.hbox(14)
	foot.add_child(row)
	speed_btn = UIKit.button("VELOCIDADE ×1", func(): fast_toggle = not fast_toggle)
	speed_btn.add_theme_font_override("font", UIKit.font("caps"))
	speed_btn.add_theme_font_size_override("font_size", 16)
	speed_btn.custom_minimum_size = Vector2(156, 44)
	row.add_child(speed_btn)
	var rs := UIKit.button_quiet("DO INÍCIO", _restart)
	rs.add_theme_font_override("font", UIKit.font("caps"))
	rs.add_theme_font_size_override("font_size", 16)
	row.add_child(rs)
	var hint := UIKit.hbox(6)
	foot.add_child(hint)
	hint.add_child(UIKit.label("Passe o mouse para pausar · segure", 14, UIKit.TEXT_2))
	hint.add_child(_cap_key("Espaço"))
	hint.add_child(UIKit.label("para acelerar", 14, UIKit.TEXT_2))
	speed_lbl = Label.new()
	_restart()
	Juice.play("open")

func _cap_key(t: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.style_pad(UIKit.PANEL_LIGHT, UIKit.BORDER_STRONG, 1, 3, 7, 1))
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_child(UIKit.num(t, 13, UIKit.TEXT_2))
	return p

func _line(l: Label) -> void:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_horizontal = Control.SIZE_FILL
	content.add_child(l)

func _gap(h: float) -> void:
	var g := Control.new()
	g.custom_minimum_size.y = h
	content.add_child(g)

func _restart() -> void:
	content.position = Vector2((size.x - 900.0) * 0.5, size.y * 0.9)

func _process(delta: float) -> void:
	var fast := Input.is_key_pressed(KEY_SPACE) or fast_toggle
	speed_btn.text = "VELOCIDADE ×3" if fast else ("PAUSADO" if hovering else "VELOCIDADE ×1")
	if not hovering or fast:
		content.position.y -= speed * delta * (3.0 if fast else 1.0)
	content.position.x = (size.x - 900.0) * 0.5
	if content.position.y < -content.size.y + size.y * 0.3:
		_restart()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()

func close() -> void:
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.2)
	t.tween_callback(queue_free)
