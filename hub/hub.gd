extends Control
## Hub — shell das telas pré-run (GDD §15.2), no visual final (design: boards do Hub).
## Cada aba é um script `extends Control` com `func refresh()`. As telas mutam o GameState e chamam
## GameState.commit(); o hub chama refresh() na aba visível. Navegação própria (abas sublinhadas com
## indicador que desliza), moedas que pulam quando mudam e transição de conteúdo ao trocar de aba.

const SCREENS := [
	["Atlas", "res://hub/screen_atlas.gd"],
	["Personagem", "res://hub/screen_character.gd"],
	["Gemas", "res://hub/screen_gems.gd"],
	["Árvore", "res://hub/screen_tree.gd"],
	["Bancada", "res://hub/screen_crafting.gd"],
	["Mercador", "res://hub/screen_merchant.gd"],
	["Codex", "res://hub/screen_codex.gd"],
]

var tabs: TabContainer
var nav: HBoxContainer
var nav_buttons: Array[Button] = []
var indicator: ColorRect
var top_info: RichTextLabel
var currency_box: HBoxContainer
var currency_labels := {}
var last_currency := {}
var class_buttons := {}
var xp_bar: ProgressBar
var xp_ring: Control
var ctx_label: RichTextLabel
var who_box: Control
var head_top: HBoxContainer
var head_logo: Control
var xp_frac := 0.0
var overlay: Control
var _ind_tween: Tween

func _ready() -> void:
	Sound.set_ambience("menu")
	Sound.play_music("hub")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = UIKit.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var glow := Control.new()
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.draw.connect(func():
		for i in range(8):
			glow.draw_circle(Vector2(glow.size.x * 0.5, -260.0), 500.0 + i * 90.0, Color(0.95, 0.6, 0.2, 0.008)))
	add_child(glow)

	var root := UIKit.vbox(0)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	# --- cabeçalho (design): logo, abas em caixa-alta, e à direita o personagem com o anel de XP
	var head_p := PanelContainer.new()
	var hs := UIKit.style_pad(Color(0.05, 0.055, 0.07, 0.92), Color(0, 0, 0, 0), 0, 0, 32, 0)
	hs.border_width_bottom = 1
	hs.border_color = UIKit.BORDER
	head_p.add_theme_stylebox_override("panel", hs)
	head_p.custom_minimum_size.y = 64
	root.add_child(head_p)
	var top := UIKit.hbox(22)
	head_top = top
	head_p.add_child(top)
	head_p.resized.connect(_fit_header)
	var logo := UIKit.title("EXILE SURVIVORS", 20, UIKit.ACCENT)
	head_logo = logo
	logo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(logo)
	var nav_wrap := Control.new()
	nav_wrap.custom_minimum_size = Vector2(0, 64)
	nav_wrap.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	top.add_child(nav_wrap)
	nav = UIKit.hbox(0)
	nav.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	nav_wrap.add_child(nav)
	for i in range(SCREENS.size()):
		var b := UIKit.button_quiet(str(SCREENS[i][0]).to_upper(), _select_tab.bind(i))
		b.set_meta("sfx", "tab")
		b.add_theme_font_override("font", UIKit.font("caps"))
		b.add_theme_font_size_override("font_size", 17)
		b.size_flags_vertical = Control.SIZE_FILL
		b.add_theme_stylebox_override("normal", UIKit.style_pad(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 15, 0))
		b.add_theme_stylebox_override("hover", UIKit.style_pad(Color(1, 1, 1, 0.03), Color(0, 0, 0, 0), 0, 0, 15, 0))
		b.add_theme_stylebox_override("pressed", UIKit.style_pad(Color(1, 1, 1, 0.05), Color(0, 0, 0, 0), 0, 0, 15, 0))
		nav.add_child(b)
		nav_buttons.append(b)
	indicator = ColorRect.new()
	indicator.color = UIKit.ACCENT
	indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	indicator.size = Vector2(40, 2)
	nav_wrap.add_child(indicator)
	nav.resized.connect(func(): nav_wrap.custom_minimum_size.x = nav.get_combined_minimum_size().x)
	nav_wrap.custom_minimum_size.x = nav.get_combined_minimum_size().x
	top.add_child(UIKit.spacer())
	var tools := UIKit.hbox(2)
	tools.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(tools)
	for tdef in [["BONECO", _on_dummy, "Testa o DPS do seu loadout contra um boneco de treino."], ["GUIA", _toggle_guide, "Guia rápido (F1)."],
			["OPÇÕES", _open_options, "Opções do jogo."], ["MENU", _go_menu, "Volta ao menu principal (Esc)."]]:
		var tb := UIKit.button_quiet(tdef[0], tdef[1])
		tb.add_theme_font_override("font", UIKit.font("caps"))
		tb.add_theme_font_size_override("font_size", 13)
		tb.add_theme_color_override("font_color", UIKit.TEXT_DIM)
		tb.tooltip_text = tdef[2]
		tools.add_child(tb)
	# contexto da aba (design: fragmentos no Mercador, Espírito na tela de Gemas…)
	# largura pelo conteúdo (sem quebra): não empurra o cabeçalho além da tela
	ctx_label = UIKit.rich("", Vector2(0, 0))
	ctx_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	ctx_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ctx_label.visible = false
	top.add_child(ctx_label)
	# personagem: nome na cor da classe, nível e pontos livres, anel de XP com o nível
	var who := UIKit.vbox(0)
	who_box = who
	who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(who)
	top_info = UIKit.rich("", Vector2(210, 0))
	who.add_child(top_info)
	xp_ring = Control.new()
	xp_ring.custom_minimum_size = Vector2(40, 40)
	xp_ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	xp_ring.draw.connect(_draw_ring)
	top.add_child(xp_ring)
	xp_bar = ProgressBar.new()   # (mantido para quem lê o hub: valor do XP)
	xp_bar.visible = false
	who.add_child(xp_bar)

	# --- conteúdo (TabContainer sem a barra; a navegação é a do cabeçalho)
	var body := MarginContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		body.add_theme_constant_override("margin_" + side, 14)
	root.add_child(body)
	tabs = TabContainer.new()
	tabs.tabs_visible = false
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(tabs)
	for s in SCREENS:
		var node: Control
		if ResourceLoader.exists(s[1]):
			node = Control.new()
			node.set_script(load(s[1]))
		else:
			node = _placeholder(s[0])
		node.name = s[0]
		tabs.add_child(node)
	tabs.tab_changed.connect(_on_tab_changed)
	tabs.current_tab = 0 if GameState.last_result.is_empty() else 1

	GameState.changed.connect(_refresh_all)
	_refresh_all()
	_style_nav(false)
	UIFx.stagger(top, 0.03)
	if not GameState.last_result.is_empty():
		_show_loot(GameState.last_result)
	if Tutorial.hub_active():
		var coach := PanelContainer.new()
		coach.set_script(load("res://hub/tutorial_hub.gd"))
		root.add_child(coach)
		root.move_child(coach, 1)      # logo abaixo do cabeçalho
		coach.setup(self)

## Responsividade do cabeçalho: se o conteúdo não couber na largura da tela (texto de contexto longo,
## janelas estreitas), some primeiro o logo e depois as ferramentas viram só o essencial.
func _fit_header() -> void:
	if head_top == null:
		return
	head_logo.visible = true
	var avail: float = head_top.get_parent().size.x - 64.0
	if head_top.get_combined_minimum_size().x > avail:
		head_logo.visible = false

func _placeholder(title: String) -> Control:
	var c := CenterContainer.new()
	c.add_child(UIKit.label("Tela '%s' ainda não implementada." % title, 18, UIKit.TEXT_DIM))
	return c

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_F1:
			_toggle_guide()
		KEY_ESCAPE:
			if overlay != null and is_instance_valid(overlay):
				_toggle_guide()
			else:
				_go_menu()
		KEY_TAB:
			_select_tab((tabs.current_tab + (-1 if event.shift_pressed else 1)) % SCREENS.size())
		_:
			return
	get_viewport().set_input_as_handled()

func _select_tab(i: int) -> void:
	i = posmod(i, SCREENS.size())
	if i == tabs.current_tab:
		return
	tabs.current_tab = i

func gamepad_switch_tab(step: int) -> void:
	_select_tab(tabs.current_tab + step)
	nav_buttons[tabs.current_tab].grab_focus()

func _on_tab_changed(_i: int) -> void:
	_refresh_screen()
	_style_nav(true)
	var cur := tabs.get_current_tab_control()
	if cur != null and UIFx.motion_on():
		cur.modulate.a = 0.0
		var t := cur.create_tween()
		t.set_parallel(true)
		t.tween_property(cur, "modulate:a", 1.0, 0.22)
		var x0 := cur.position.x
		cur.position.x = x0 + 26.0
		t.tween_property(cur, "position:x", x0, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## Destaca a aba atual e desliza o sublinhado até ela.
func _style_nav(animate: bool) -> void:
	for k in range(nav_buttons.size()):
		var on: bool = k == tabs.current_tab
		nav_buttons[k].add_theme_color_override("font_color", UIKit.TEXT if on else UIKit.TEXT_DIM)
	await get_tree().process_frame
	var b: Button = nav_buttons[tabs.current_tab]
	var target_pos := Vector2(b.position.x + 10.0, 62.0)
	var target_w: float = b.size.x - 20.0
	if _ind_tween != null and _ind_tween.is_valid():
		_ind_tween.kill()
	if animate and UIFx.motion_on():
		_ind_tween = indicator.create_tween()
		_ind_tween.set_parallel(true)
		_ind_tween.tween_property(indicator, "position", target_pos, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_ind_tween.tween_property(indicator, "size:x", target_w, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		indicator.position = target_pos
		indicator.size = Vector2(target_w, 2)

func _build_currencies() -> void:
	UIKit.clear(currency_box)
	currency_labels.clear()
	for cid in DB.CURRENCY_ORDER:
		var c: Dictionary = DB.CURRENCIES[cid]
		var h := UIKit.hbox(6)
		h.mouse_filter = Control.MOUSE_FILTER_STOP
		h.tooltip_text = "%s\n%s" % [c.name, c.desc]
		var col: Color = c.color
		if UIIcons.has("cur", cid):
			h.add_child(UIIcons.rect("cur", cid, 16, col))
		else:
			var dot := Control.new()
			dot.custom_minimum_size = Vector2(12, 12)
			dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			dot.draw.connect(func():
				dot.draw_circle(Vector2(6, 6), 6, Color(col.r, col.g, col.b, 0.25))
				dot.draw_circle(Vector2(6, 6), 4, col))
			h.add_child(dot)
		var l := UIKit.num("0", 16, UIKit.TEXT)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(l)
		currency_box.add_child(h)
		currency_labels[cid] = [l, h]

func _refresh_all() -> void:
	var chr: Dictionary = GameState.chr
	var cd: Dictionary = DB.CLASSES[chr["class"]]
	var free: int = GameState.passive_points_free()
	top_info.text = "[right][color=%s][b]%s[/b][/color]
[font_size=12][color=%s]%sNÍVEL %d%s[/color][/font_size][/right]" % [UIKit.hex(cd.color), GameState.char_name(chr["class"]),
		UIKit.hex(UIKit.TEXT_DIM), (str(cd.name).to_upper() + " · ") if str(chr.get("name", "")) != "" else "", int(chr.level), (" · %d PONTOS LIVRES" % free) if free > 0 else ""]
	xp_bar.max_value = DB.char_xp_needed(int(chr.level))
	xp_bar.value = float(int(chr.xp))
	var target: float = clampf(float(int(chr.xp)) / maxf(1.0, xp_bar.max_value), 0.0, 1.0)
	if UIFx.motion_on() and is_inside_tree():
		create_tween().tween_method(func(x: float):
			xp_frac = x
			xp_ring.queue_redraw(), xp_frac, target, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		xp_frac = target
		xp_ring.queue_redraw()
	xp_ring.tooltip_text = "XP de personagem: %d / %d" % [int(chr.xp), DB.char_xp_needed(int(chr.level))]
	for cid in DB.CURRENCY_ORDER:
		var n: int = GameState.currency(cid)
		var old: int = int(last_currency.get(cid, n))
		if old != n and n > old and is_inside_tree():
			Juice.play("coin")
		last_currency[cid] = n
	_refresh_screen()

## Anel de XP com o nível no meio (design: canto direito do cabeçalho).
func _draw_ring() -> void:
	var c := xp_ring.size * 0.5
	xp_ring.draw_arc(c, 17.0, 0.0, TAU, 48, Color(1, 1, 1, 0.12), 3.0, true)
	xp_ring.draw_arc(c, 17.0, -PI * 0.5, -PI * 0.5 + TAU * xp_frac, 48, UIKit.SOUL, 3.0, true)
	xp_ring.draw_string(UIKit.font("cond"), Vector2(0, c.y + 7), str(int(GameState.chr.level)), HORIZONTAL_ALIGNMENT_CENTER, xp_ring.size.x, 19, UIKit.TEXT)

func _refresh_screen() -> void:
	var cur := tabs.get_current_tab_control()
	if cur != null and cur.has_method("refresh"):
		cur.refresh()
	var has_ctx: bool = cur != null and cur.has_method("header_info")
	ctx_label.visible = has_ctx
	who_box.visible = not has_ctx
	_fit_header.call_deferred()
	xp_ring.visible = not has_ctx
	if has_ctx:
		ctx_label.text = cur.header_info()

func _on_class(cid: String) -> void:
	if cid == GameState.data.active_class:
		return
	GameState.set_class(cid)
	UIFx.flash(tabs, Color(1.25, 1.2, 1.1), 0.35)

func _on_dummy() -> void:
	GameState.start_run({"mode": "dummy", "key": DB.new_key(1, "ruinas"), "curse": 0})

func _open_options() -> void:
	var o := Control.new()
	o.set_script(load("res://ui/options.gd"))
	add_child(o)

func _go_menu() -> void:
	var main := get_tree().root.get_node_or_null("Main")
	if main != null and main.has_method("go_menu"):
		main.go_menu()

func _toggle_guide() -> void:
	if overlay != null and is_instance_valid(overlay):
		overlay.queue_free()
		overlay = null
		return
	overlay = load("res://ui/guide.gd").build_overlay(func(): _toggle_guide())
	add_child(overlay)
	UIFx.fade_in(overlay, 0.2)

func _show_loot(result: Dictionary) -> void:
	var ls := Control.new()
	ls.set_script(load("res://hub/loot_screen.gd"))
	ls.result = result
	add_child(ls)
