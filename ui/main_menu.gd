extends Control
## Menu principal (design: board "Menu principal"). Título que se revela letra a letra, botões em cascata,
## navegação por teclado (↑ ↓ Enter), cartão da última run e escolha de personagem.

signal play_requested
signal quit_requested

var buttons: Array[Button] = []
var focus_i := 0
var play_sub: RichTextLabel
var chooser: Control
var root_v: VBoxContainer
var marker: ColorRect
var bg_node: Control
var keyboard_hint: HBoxContainer
var pad_hint: Label
var demo_bg := false    ## main.gd liga quando há gameplay simulada atrás

func _ready() -> void:
	set_meta("gamepad_keyboard", true)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not demo_bg:
		Sound.set_ambience("menu")   # com a demo atrás, o ambiente é o do bioma dela
	Sound.play_music("menu")
	var bg := Control.new()
	bg.set_script(load("res://ui/menu_bg.gd"))
	bg.set("over_scene", demo_bg)
	add_child(bg)
	bg_node = bg

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 0)
	margin.add_theme_constant_override("margin_left", 120)
	margin.add_theme_constant_override("margin_top", 140)
	margin.add_theme_constant_override("margin_bottom", 34)
	add_child(margin)
	root_v = UIKit.vbox(0)
	margin.add_child(root_v)

	# título: EXILE / SURVIVORS (design: as duas linhas em Cinzel branca), letra a letra, e o traço de brasa
	# duas linhas posicionadas pela linha de base: a Cinzel tem entrelinha enorme, então um Label de duas
	# linhas abria um vão entre EXILE e SURVIVORS e empurrava o menu para fora da tela
	var title := Control.new()
	title.custom_minimum_size = Vector2(720, 196)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var asc: float = UIKit.font("display").get_ascent(92)
	for row in [["EXILE", 82.0], ["SURVIVORS", 184.0]]:
		var l := UIKit.title(row[0], 92, UIKit.TEXT)
		l.position = Vector2(0, float(row[1]) - asc)
		title.add_child(l)
	root_v.add_child(title)
	UIFx.stamp(title, 1.12, 0.6, 0.15)
	var g00 := Control.new()
	g00.custom_minimum_size.y = 18
	root_v.add_child(g00)
	var line := ColorRect.new()
	line.color = UIKit.ACCENT
	line.custom_minimum_size = Vector2(300, 2)
	line.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	root_v.add_child(line)
	if UIFx.motion_on():
		line.scale.x = 0.0
		var lt := line.create_tween()
		lt.tween_property(line, "scale:x", 1.0, 0.6).set_delay(0.8).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	var g0 := Control.new()
	g0.custom_minimum_size.y = 14
	root_v.add_child(g0)
	var tag := UIKit.label("As Terras Cinzentas esperam o próximo exilado.", 18, UIKit.TEXT_2)
	root_v.add_child(tag)
	UIFx.rise_in(tag, 0.9)
	var gap := Control.new()
	gap.custom_minimum_size.y = 64
	root_v.add_child(gap)

	var menu := UIKit.vbox(14)
	menu.custom_minimum_size.x = 560
	menu.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	root_v.add_child(menu)
	var play := _menu_button("Jogar", _on_play, true)
	menu.add_child(play)
	play_sub = UIKit.rich("", Vector2(520, 0))
	var sub_pad := MarginContainer.new()
	sub_pad.add_theme_constant_override("margin_left", 34)
	sub_pad.add_child(play_sub)
	menu.add_child(sub_pad)
	var g1 := Control.new()
	g1.custom_minimum_size.y = 6
	menu.add_child(g1)
	menu.add_child(_menu_button("Trocar personagem", _open_chooser))
	menu.add_child(_menu_button("Opções", _open_options))
	menu.add_child(_menu_button("Créditos", _open_credits))
	menu.add_child(_menu_button("Sair", func(): quit_requested.emit()))
	var i := 0
	for c in menu.get_children():
		UIFx.rise_in(c, 1.0 + i * 0.07)
		i += 1

	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_v.add_child(push)
	keyboard_hint = UIKit.hbox(8)
	root_v.add_child(keyboard_hint)
	for part in [["↑", true], ["↓", true], ["navegar", false], ["Enter", true], ["confirmar", false]]:
		keyboard_hint.add_child(_key(part[0]) if part[1] else UIKit.label(part[0], 13, UIKit.TEXT_DIM))
	pad_hint = UIKit.label("", 13, UIKit.TEXT_DIM)
	root_v.add_child(pad_hint)
	Gamepad.input_device_changed.connect(_update_input_hint)
	_update_input_hint()
	UIFx.rise_in(keyboard_hint, 1.6)

	var ver := UIKit.caps("Protótipo · v0.2", UIKit.TEXT_DIM, 14)
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.offset_left = -300
	ver.offset_top = -58
	ver.offset_right = -56
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(ver)

	_build_last_run()
	refresh()
	_set_focus(0, false)

func _update_input_hint() -> void:
	keyboard_hint.visible = Gamepad.device < 0
	pad_hint.visible = not keyboard_hint.visible
	pad_hint.text = "Direcional navegar · %s confirmar · analógico cursor" % Gamepad.confirm_label()

func _title_line(text: String, size: int, col: Color, delay: float) -> Control:
	var h := UIKit.hbox(int(size * 0.04))
	for k in range(text.length()):
		var l := UIKit.title(text[k], size, col)
		l.add_theme_constant_override("outline_size", 0)
		h.add_child(l)
		UIFx.stamp(l, 1.5, 0.45, delay + k * 0.05)
	return h

func _key(t: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.style_pad(UIKit.PANEL_LIGHT, UIKit.BORDER_STRONG, 1, 4, 7, 1))
	var l := UIKit.num(t, 13, UIKit.TEXT_2)
	p.add_child(l)
	return p

## Item do menu como no design: texto grande, condensado, em caixa-alta, sem caixa; o focado acende em brasa.
func _menu_button(text: String, cb: Callable, primary: bool = false) -> Button:
	var b := UIKit.button(text.to_upper(), cb)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 48 if primary else 42)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.add_theme_font_override("font", UIKit.font("caps"))
	b.add_theme_font_size_override("font_size", 40 if primary else 32)
	var flat := UIKit.style_pad(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 34, 0)
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(st, flat)
	b.set_meta("sfx", "confirm")
	var idx := buttons.size()
	b.mouse_entered.connect(func(): _set_focus(idx, false))
	buttons.append(b)
	return b

func _set_focus(i: int, sound: bool) -> void:
	focus_i = posmod(i, buttons.size())
	for k in range(buttons.size()):
		var b := buttons[k]
		var on := k == focus_i
		var col: Color = UIKit.ACCENT if on else Color("cfcac0")
		for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(key, col)
	if sound:
		Juice.play("hover")
		UIFx.pop(buttons[focus_i], 1.03, 0.2)

func _unhandled_input(e: InputEvent) -> void:
	if chooser != null or not visible:
		return
	for c in get_children():
		if c.has_method("close"):
			return    # Opções ou Créditos abertos por cima
	if not (e is InputEventKey) or not e.pressed or e.echo:
		return
	match e.keycode:
		KEY_UP, KEY_W:
			_set_focus(focus_i - 1, true)
		KEY_DOWN, KEY_S:
			_set_focus(focus_i + 1, true)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			buttons[focus_i].emit_signal("button_down")
			buttons[focus_i].emit_signal("button_up")
			buttons[focus_i].pressed.emit()
		_:
			return
	get_viewport().set_input_as_handled()

func refresh() -> void:
	var chr: Dictionary = GameState.chr
	var cd: Dictionary = DB.CLASSES[chr["class"]]
	var parts: PackedStringArray = []
	var free: int = GameState.passive_points_free()
	if free > 0:
		parts.append("%d ponto%s livre%s" % [free, "s" if free > 1 else "", "s" if free > 1 else ""])
	parts.append("%d chave%s" % [GameState.data.map_keys.size(), "s" if GameState.data.map_keys.size() != 1 else ""])
	play_sub.text = "[color=%s]%s nível %d[/color] [color=%s] · %s[/color]" % [UIKit.hex(cd.color), cd.name, int(chr.level),
		UIKit.hex(UIKit.TEXT_DIM), " · ".join(parts)]

## Cartão da última run (design: canto superior direito, compacto).
func _build_last_run() -> void:
	var lr: Dictionary = GameState.data.get("last_run", {})
	if lr.is_empty():
		return
	var card := UIKit.card(Color(0.07, 0.075, 0.09, 0.9), UIKit.BORDER, 20)
	card.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	card.offset_left = -386
	card.offset_right = -56
	card.offset_top = 56
	card.offset_bottom = 208
	add_child(card)
	var v := UIKit.vbox(8)
	card.add_child(v)
	v.add_child(UIKit.caps("Última run"))
	var head := UIKit.hbox(8)
	v.add_child(head)
	var bl := UIKit.label("%s · T%d" % [lr.get("biome", ""), int(lr.get("tier", 1))], 16)
	bl.add_theme_font_override("font", UIKit.font("body_bold"))
	head.add_child(bl)
	head.add_child(UIKit.spacer())
	var res: String = "VITÓRIA" if lr.get("victory", false) else ("MORTE" if lr.get("died", false) else "PORTAL")
	var rl := UIKit.num(res, 18, UIKit.ACCENT if lr.get("victory", false) else (UIKit.LIFE if lr.get("died", false) else UIKit.SOUL))
	head.add_child(rl)
	var row := UIKit.hbox(22)
	v.add_child(row)
	for st in [["Tempo", UIKit.fmt_time(float(lr.get("time", 0.0)))], ["Abates", UIKit.fmt_int(int(lr.get("kills", 0))).replace(".", " ")], ["Loot", str(int(lr.get("items", 0)))]]:
		var c := UIKit.vbox(0)
		c.add_child(UIKit.caps(st[0], UIKit.TEXT_DIM, 12))
		c.add_child(UIKit.num(st[1], 24))
		row.add_child(c)
	UIFx.rise_in(card, 1.3, 20.0, 0.5)
	UIFx.pop(rl, 1.2, 0.3)

func _on_play() -> void:
	# personagem ainda não criado: passa pela seleção de personagem antes do hub
	if not bool(GameState.chr.get("created", false)):
		_open_chooser(true)
	else:
		play_requested.emit()

func _open_options() -> void:
	var o := Control.new()
	o.set_script(load("res://ui/options.gd"))
	add_child(o)

func _open_credits() -> void:
	var c := Control.new()
	c.set_script(load("res://ui/credits.gd"))
	add_child(c)

## Seleção de personagem em dois passos (boards "Seleção de classe" e "Opções do personagem").
## `then_play`: ao terminar, segue direto para o hub.
func _open_chooser(then_play: bool = true) -> void:
	if chooser != null:
		return
	chooser = Control.new()
	chooser.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	chooser.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(chooser)
	Juice.play("open")
	_flow_select("", then_play)

func _flow_swap(screen: Control) -> void:
	for c in chooser.get_children():
		if UIFx.motion_on():
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var tw := c.create_tween()
			tw.tween_property(c, "modulate:a", 0.0, 0.18)
			tw.tween_callback(c.queue_free)
		else:
			c.queue_free()
	chooser.add_child(screen)

func _flow_select(start_cid: String, then_play: bool) -> void:
	var s := ClassSelectScreen.new()
	s.start_class = start_cid
	s.back.connect(_close_chooser)
	s.chosen.connect(func(cid): _flow_options(cid, then_play))
	_flow_swap(s)

func _flow_options(cid: String, then_play: bool) -> void:
	var o := Control.new()
	o.set_script(load("res://ui/class_options.gd"))
	o.set("cid", cid)
	o.connect("back", func(): _flow_select(cid, then_play))
	o.connect("confirmed", func(_c):
		refresh()
		if then_play:
			play_requested.emit()
		else:
			_close_chooser())
	_flow_swap(o)

func _close_chooser() -> void:
	if chooser != null:
		chooser.queue_free()
		chooser = null
