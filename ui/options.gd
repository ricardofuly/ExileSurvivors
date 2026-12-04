extends Control
## Opções (design: board "Opções"). Tela cheia: categorias na coluna da esquerda, linhas no centro (a linha
## em foco ganha o traço de brasa), explicação e prévia à direita. Toda mudança vale na hora e fica no save
## (GameState.data.settings); o autoload Juice aplica áudio e vídeo.

signal closed

const TABS := [
	{"id": "jogo", "label": "Jogo", "items": [
		{"id": "damage_numbers", "label": "Números de dano", "type": "toggle", "help": "Mostra o dano causado sobre os inimigos. Desligar deixa a tela mais limpa em hordas grandes."},
		{"id": "vfx_density", "label": "Densidade de efeitos", "type": "range", "min": 25, "max": 100, "step": 5, "unit": "%", "scale": 100.0,
			"help": "Quantos efeitos visuais aparecem ao mesmo tempo. Vale a partir da próxima run."},
		{"id": "horde_scale", "label": "Tamanho da horda", "type": "range", "min": 50, "max": 100, "step": 5, "unit": "%", "scale": 100.0,
			"help": "Desenha menos inimigos de longe quando a horda é enorme. Vale a partir da próxima run."},
		{"id": "tutorial", "label": "Tutorial Primeiros Passos", "type": "action",
			"help": "Refaz o tutorial guiado: os passos voltam na próxima run e depois no hub."},
		{"id": "reset_save", "label": "Apagar todo o progresso", "type": "danger",
			"help": "Começa um save novo: personagens, stash, moedas, gemas e Codex. Não dá para desfazer. Clique duas vezes para confirmar."},
	]},
	{"id": "video", "label": "Vídeo", "items": [
		{"id": "fullscreen", "label": "Tela cheia", "type": "toggle", "help": "Alterna entre janela e tela cheia."},
		{"id": "vsync", "label": "V-Sync", "type": "toggle", "help": "Sincroniza com o monitor e evita cortes na imagem. Desligue para medir FPS."},
		{"id": "max_fps", "label": "Limite de quadros", "type": "options", "values": [0, 60, 120, 144], "names": ["Livre", "60", "120", "144"],
			"help": "Teto de quadros por segundo (vale com o V-Sync desligado)."},
		{"id": "grass_density", "label": "Densidade da grama", "type": "range", "min": 25, "max": 100, "step": 25, "unit": "%", "scale": 100.0,
			"help": "A grama reage ao jogador e aos ataques; menos grama alivia GPUs fracas. Vale a partir da próxima run."},
	]},
	{"id": "audio", "label": "Áudio", "items": [
		{"id": "master", "label": "Volume geral", "type": "range", "min": 0, "max": 100, "step": 5, "unit": "%", "scale": 100.0, "help": "Volume de tudo."},
		{"id": "music", "label": "Música", "type": "range", "min": 0, "max": 100, "step": 5, "unit": "%", "scale": 100.0, "help": "Trilha do menu, do hub e da run."},
		{"id": "sfx", "label": "Efeitos", "type": "range", "min": 0, "max": 100, "step": 5, "unit": "%", "scale": 100.0, "help": "Golpes, explosões e coleta."},
		{"id": "ui", "label": "Interface", "type": "range", "min": 0, "max": 100, "step": 5, "unit": "%", "scale": 100.0, "help": "Cliques, cartas e transições."},
	]},
	{"id": "controles", "label": "Controles", "items": [
		{"id": "k_move", "label": "Mover", "type": "key", "keys": ["W", "A", "S", "D"], "help": "Também funciona com as setas e com o analógico esquerdo."},
		{"id": "k_dodge", "label": "Esquiva", "type": "key", "keys": ["Espaço"], "help": "Rolamento com invulnerabilidade curta. Algumas Ascendências disparam efeitos nela."},
		{"id": "k_flask", "label": "Frasco de vida", "type": "key", "keys": ["Q"], "help": "Cura ao longo de cerca de 1 segundo. Cargas voltam com abates."},
		{"id": "k_util", "label": "Frasco utilitário", "type": "key", "keys": ["E"], "help": "Efeito temporário do frasco equipado."},
		{"id": "k_pause", "label": "Pausa", "type": "key", "keys": ["Esc"], "help": "Pausa a run e mostra skills, Boons e defesas."},
		{"id": "k_guide", "label": "Guia", "type": "key", "keys": ["F1"], "help": "Guia rápido de regras, em qualquer tela."},
		{"id": "k_cards", "label": "Escolher carta", "type": "key", "keys": ["1", "2", "3"], "help": "No level-up e no Altar, escolhe a carta pelo número."},
	]},
	{"id": "acess", "label": "Acessibilidade", "items": [
		{"id": "screen_shake", "label": "Tremor de tela", "type": "range", "min": 0, "max": 100, "step": 5, "unit": "%", "scale": 100.0,
			"help": "Força do tremor da câmera em golpes fortes, chefes e evoluções. Zero desliga."},
		{"id": "ui_motion", "label": "Animações da interface", "type": "toggle", "help": "Transições, cartas sendo distribuídas e números contando. Desligue para uma interface estática."},
	]},
]
const EXTRA_DEFAULTS := {"max_fps": 0, "grass_density": 1.0}

var tab := 0
var focus_id := ""
var cats: VBoxContainer
var list: VBoxContainer
var help_cap: Label
var help_text: Label
var help_def: Label

func _ready() -> void:
	add_to_group(Gamepad.OVERLAY_GROUP)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	var bg := ColorRect.new()
	bg.color = Color(0.043, 0.047, 0.059, 0.985)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	UIFx.fade_in(self, 0.2)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 56)
	margin.add_theme_constant_override("margin_right", 56)
	margin.add_theme_constant_override("margin_top", 60)
	margin.add_theme_constant_override("margin_bottom", 40)
	add_child(margin)
	var cols := UIKit.hbox(0)
	margin.add_child(cols)

	# --- coluna esquerda: voltar, título, categorias
	var left := UIKit.vbox(0)
	left.custom_minimum_size.x = 284
	cols.add_child(left)
	var back_row := UIKit.hbox(10)
	left.add_child(back_row)
	var back := UIKit.button_quiet("←  VOLTAR", close)
	back.add_theme_font_override("font", UIKit.font("caps"))
	back.add_theme_font_size_override("font_size", 16)
	back.add_theme_stylebox_override("normal", UIKit.style_pad(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0, 2))
	back.set_meta("sfx", "back")
	back_row.add_child(back)
	back_row.add_child(_key_cap("ESC"))
	var g := Control.new()
	g.custom_minimum_size.y = 34
	left.add_child(g)
	left.add_child(UIKit.title("Opções", 42))
	var g2 := Control.new()
	g2.custom_minimum_size.y = 30
	left.add_child(g2)
	cats = UIKit.vbox(4)
	cats.custom_minimum_size.x = 216
	cats.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(cats)

	# --- centro: linhas
	var center := MarginContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("margin_top", 90)
	center.add_theme_constant_override("margin_right", 56)
	cols.add_child(center)
	list = UIKit.vbox(2)
	center.add_child(list)

	# --- direita: explicação + prévia
	var right := UIKit.vbox(20)
	right.custom_minimum_size.x = 364
	var rp := MarginContainer.new()
	rp.add_theme_constant_override("margin_top", 90)
	rp.add_child(right)
	cols.add_child(rp)
	var help := PanelContainer.new()
	help.add_theme_stylebox_override("panel", UIKit.style(UIKit.PANEL, UIKit.BORDER, 1, 4, 22))
	right.add_child(help)
	var hv := UIKit.vbox(10)
	help.add_child(hv)
	help_cap = UIKit.caps("", UIKit.ACCENT, 13)
	hv.add_child(help_cap)
	help_text = UIKit.label("", 16, UIKit.TEXT)
	help_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help_text.custom_minimum_size.x = 316
	hv.add_child(help_text)
	help_def = UIKit.label("", 14, UIKit.TEXT_DIM)
	hv.add_child(help_def)
	right.add_child(_preview())

	_build_cats()
	_build_list()
	Juice.play("open")

func _key_cap(t: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.style_pad(Color(0, 0, 0, 0), UIKit.BORDER_STRONG, 1, 3, 7, 1))
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.add_child(UIKit.num(t, 13, UIKit.TEXT_2))
	return p

## Prévia (design): um trecho de gameplay de verdade — a demo do menu (run/run.gd com "preview") numa
## SubViewport — com os números de dano, a densidade de efeitos e o tamanho da horda seguindo as opções
## ao vivo; por cima, a vida do herói como no HUD. Sem janela (testes headless) fica só o painel.
func _preview() -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.style(Color("0b0c0f"), UIKit.BORDER_STRONG, 1, 2, 0))
	p.custom_minimum_size = Vector2(364, 228)
	p.clip_contents = true
	var c := Control.new()
	c.custom_minimum_size = Vector2(362, 226)
	c.clip_contents = true
	p.add_child(c)
	var run_node: Node = null
	if DisplayServer.get_name() != "headless":
		var svc := SubViewportContainer.new()
		svc.stretch = true
		svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		svc.process_mode = Node.PROCESS_MODE_ALWAYS     # roda mesmo com a run de verdade pausada por baixo
		c.add_child(svc)
		var vp := SubViewport.new()
		vp.own_world_3d = true
		vp.msaa_3d = Viewport.MSAA_2X
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		svc.add_child(vp)
		run_node = Node3D.new()
		run_node.name = "OptionsPreview"
		run_node.set_script(load("res://run/run.gd"))
		var biomes: Array = ["ruinas", "pantano", "catacumbas", "deserto"].filter(func(x): return DB.BIOMES.has(x))
		run_node.set("cfg", {"mode": "map", "key": DB.new_key(2, biomes[randi() % biomes.size()]), "key_index": -1, "curse": 0,
			"demo": true, "preview": true, "zoom": 0.5, "demo_level": 6})
		run_node.set("ui_theme", theme)
		vp.add_child(run_node)
		# vinheta: a imagem se funde ao painel e o texto por cima fica legível
		var vig := Control.new()
		vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vig.draw.connect(func():
			var sz := vig.size
			for i in 8:
				vig.draw_rect(Rect2(0, 0, sz.x, 30 - i * 3.5), Color(0, 0, 0, 0.07))
				vig.draw_rect(Rect2(0, sz.y - 62 + i * 7.0, sz.x, 62 - i * 7.0), Color(0, 0, 0, 0.09)))
		c.add_child(vig)
	var cap := UIKit.caps("Prévia", UIKit.TEXT_2, 12)
	cap.position = Vector2(10, 8)
	c.add_child(cap)
	var lf := UIKit.rich("", Vector2(200, 0))
	lf.position = Vector2(10, 182)
	c.add_child(lf)
	var bar := Control.new()
	bar.position = Vector2(10, 212)
	bar.size = Vector2(200, 6)
	bar.draw.connect(func():
		var fr := 0.76
		if run_node != null and is_instance_valid(run_node) and run_node.get("player") != null:
			var pl = run_node.get("player")
			fr = clampf(float(pl.life) / maxf(1.0, float(pl.max_life)), 0.0, 1.0)
		bar.draw_rect(Rect2(0, 0, 200, 6), Color(0.12, 0.03, 0.04))
		bar.draw_rect(Rect2(0, 0, 200 * fr, 6), UIKit.LIFE))
	c.add_child(bar)
	var upd := func():
		var life := 142
		var mx := 186
		if run_node != null and is_instance_valid(run_node) and run_node.get("player") != null:
			var pl = run_node.get("player")
			life = int(ceil(float(pl.life)))
			mx = int(pl.max_life)
		lf.text = "[font_size=20][b]%d[/b][/font_size][color=%s] / %d[/color]" % [life, UIKit.hex(UIKit.TEXT_2), mx]
		bar.queue_redraw()
	upd.call()
	var tm := Timer.new()
	tm.wait_time = 0.25
	tm.autostart = true
	tm.process_mode = Node.PROCESS_MODE_ALWAYS
	tm.timeout.connect(upd)
	c.add_child(tm)
	# os números/efeitos/horda são lidos das opções pela própria prévia a cada quadro
	p.set_meta("refresh", func(): pass)
	_preview_ref = p
	return p

var _preview_ref: Control

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()

func close() -> void:
	GameState.save()
	closed.emit()
	if UIFx.motion_on():
		var t := create_tween()
		t.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		t.tween_property(self, "modulate:a", 0.0, 0.16)
		t.tween_callback(queue_free)
	else:
		queue_free()

func _val(id: String):
	var s: Dictionary = Juice.settings()
	if not s.has(id):
		s[id] = EXTRA_DEFAULTS.get(id, 0)
	return s[id]

func _apply(id: String, value) -> void:
	Juice.set_setting(id, value)
	if id == "max_fps":
		Engine.max_fps = int(value)
	if _preview_ref != null and _preview_ref.has_meta("refresh"):
		(_preview_ref.get_meta("refresh") as Callable).call()

## Categorias: a ativa tem fundo e o losango de brasa (design).
func _build_cats() -> void:
	UIKit.clear(cats)
	for i in range(TABS.size()):
		var on: bool = i == tab
		var b := Button.new()
		b.text = ("◆  " if on else "     ") + str(TABS[i].label).to_upper()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(216, 50)
		b.add_theme_font_override("font", UIKit.font("caps"))
		b.add_theme_font_size_override("font_size", 20)
		var sb := UIKit.style_pad(UIKit.PANEL_LIGHT if on else Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 3, 14, 6)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", UIKit.style_pad(UIKit.PANEL_LIGHT, Color(0, 0, 0, 0), 0, 3, 14, 6))
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.add_theme_color_override("font_color", UIKit.TEXT if on else UIKit.TEXT_DIM)
		b.add_theme_color_override("font_hover_color", UIKit.TEXT)
		b.set_meta("sfx", "tab")
		b.pressed.connect(func():
			tab = i
			focus_id = ""
			_build_cats()
			_build_list())
		cats.add_child(b)
	# o losango da categoria ativa em brasa
	var active: Button = cats.get_child(tab)
	active.add_theme_color_override("font_color", UIKit.TEXT)

func _build_list() -> void:
	UIKit.clear(list)
	var items: Array = TABS[tab].items
	if focus_id == "":
		focus_id = items[0].id
	for it in items:
		list.add_child(_row(it))
	UIFx.stagger(list, 0.03)
	for it in items:
		if it.id == focus_id:
			_show_help(it)

func _row(it: Dictionary) -> Control:
	var on: bool = it.id == focus_id
	var p := PanelContainer.new()
	var sb := UIKit.style_pad(Color(0, 0, 0, 0), UIKit.ACCENT, 0, 0, 18, 0)
	sb.border_width_left = 2 if on else 0
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size.y = 64
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	var h := UIKit.hbox(16)
	p.add_child(h)
	var name_l := UIKit.label(it.label, 17, UIKit.TEXT)
	name_l.add_theme_font_override("font", UIKit.font("body_bold"))
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(name_l)
	p.mouse_entered.connect(func():
		if focus_id == it.id:
			return
		focus_id = it.id
		for r in list.get_children():
			var rs: StyleBoxFlat = (r as PanelContainer).get_theme_stylebox("panel").duplicate()
			rs.border_width_left = 0
			r.add_theme_stylebox_override("panel", rs)
		var my: StyleBoxFlat = sb.duplicate()
		my.border_width_left = 2
		p.add_theme_stylebox_override("panel", my)
		_show_help(it))
	match str(it.type):
		"action":
			var ab := UIKit.button("REFAZER", Callable(), 150)
			ab.add_theme_font_override("font", UIKit.font("caps"))
			ab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ab.pressed.connect(func():
				Tutorial.restart()
				Juice.play("confirm")
				ab.text = "NA PRÓXIMA RUN"
				ab.disabled = true)
			h.add_child(ab)
		"danger":
			var db := UIKit.button("APAGAR", Callable(), 150)
			db.add_theme_font_override("font", UIKit.font("caps"))
			db.add_theme_color_override("font_color", UIKit.BAD)
			db.set_meta("sfx", "error")
			db.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			db.pressed.connect(func():
				if not db.has_meta("armed"):
					db.set_meta("armed", true)
					db.text = "CONFIRMAR?"
					UIFx.shake(db, 6.0)
					return
				GameState.reset_save()
				Juice.play("stamp")
				db.text = "APAGADO"
				db.disabled = true)
			h.add_child(db)
		"toggle":
			var state := UIKit.label("Ligado" if bool(_val(it.id)) else "Desligado", 14, UIKit.TEXT_2)
			state.add_theme_font_override("font", UIKit.font("caps"))
			state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(state)
			var cb := CheckButton.new()
			cb.button_pressed = bool(_val(it.id))
			cb.set_meta("sfx", "tab")
			cb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cb.toggled.connect(func(v: bool):
				state.text = "Ligado" if v else "Desligado"
				_apply(it.id, v))
			h.add_child(cb)
		"range":
			var val_l := UIKit.num("", 20, UIKit.TEXT)
			val_l.custom_minimum_size.x = 60
			val_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			val_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var sl := HSlider.new()
			sl.min_value = it.min
			sl.max_value = it.max
			sl.step = it.step
			sl.custom_minimum_size = Vector2(300, 24)
			sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sl.value = float(_val(it.id)) * float(it.scale)
			val_l.text = "%d%s" % [int(sl.value), it.unit]
			sl.value_changed.connect(func(v: float):
				val_l.text = "%d%s" % [int(v), it.unit]
				_apply(it.id, v / float(it.scale))
				Juice.play("hover", 0.8 + v / float(it.max) * 0.5))
			h.add_child(sl)
			h.add_child(val_l)
		"options":
			var seg := UIKit.hbox(0)
			seg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var cur = _val(it.id)
			for k in range(it.values.size()):
				var sel: bool = int(cur) == int(it.values[k])
				var b := Button.new()
				b.text = it.names[k]
				b.custom_minimum_size = Vector2(72, 40)
				var ss := UIKit.style_pad(UIKit.TEXT if sel else Color(0, 0, 0, 0), UIKit.BORDER_STRONG, 1, 0, 14, 6)
				b.add_theme_stylebox_override("normal", ss)
				b.add_theme_stylebox_override("hover", UIKit.style_pad(UIKit.TEXT if sel else UIKit.PANEL_LIGHT, UIKit.BORDER_STRONG, 1, 0, 14, 6))
				b.add_theme_stylebox_override("pressed", ss)
				b.add_theme_color_override("font_color", UIKit.BG if sel else UIKit.TEXT_2)
				b.add_theme_color_override("font_hover_color", UIKit.BG if sel else UIKit.TEXT)
				b.set_meta("sfx", "tab")
				b.pressed.connect(func():
					_apply(it.id, it.values[k])
					_build_list())
				seg.add_child(b)
			h.add_child(seg)
		"key":
			var keys := UIKit.hbox(6)
			keys.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			for k in it.keys:
				var kp := PanelContainer.new()
				kp.add_theme_stylebox_override("panel", UIKit.style_pad(UIKit.PANEL_LIGHT, UIKit.BORDER_STRONG, 1, 4, 10, 4))
				kp.add_child(UIKit.num(k, 16, UIKit.TEXT))
				keys.add_child(kp)
			h.add_child(keys)
	return p

func _show_help(it: Dictionary) -> void:
	help_cap.text = str(it.label).to_upper()
	help_text.text = it.help
	if it.type == "danger" or it.type == "key":
		help_def.text = ""
		return
	var d = Juice.SETTINGS_DEFAULTS.get(it.id, EXTRA_DEFAULTS.get(it.id))
	var dt := ""
	match str(it.type):
		"toggle":
			dt = "Ligado" if bool(d) else "Desligado"
		"range":
			dt = "%d%s" % [int(float(d) * float(it.scale)), it.unit]
		"options":
			dt = it.names[it.values.find(d)] if it.values.has(d) else str(d)
	help_def.text = "Padrão: " + dt
