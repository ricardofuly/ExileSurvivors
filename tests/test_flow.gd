extends Node
## Fluxo de telas de ponta a ponta no jogo real (main.tscn), passando pelas mesmas funções dos botões
## e por Esc de verdade: menu → seleção de personagem → hub (todas as abas e ferramentas) → boneco →
## run de mapa → pausa → abandonar → resultados → hub → menu (opções, créditos, Jogar).
## Precisa de janela (há 3D):  godot --path . res://tests/test_flow.tscn [-- --flow-shots=PASTA]

var errors: Array = []
var checks := 0
var main: Node
var shots := ""

func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		errors.append(msg)
		push_error("FALHA: " + msg)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--flow-shots="):
			shots = a.trim_prefix("--flow-shots=")
			DirAccess.make_dir_recursive_absolute(shots)
	GameState.no_save = true
	GameState.new_game()
	await get_tree().process_frame
	main = load("res://main.tscn").instantiate()
	main.name = "Main"
	get_tree().root.add_child(main)
	await _wait(3.2)
	await _menu_and_creation()
	await _hub_tabs_and_tools()
	await _dummy_run()
	await _map_run_and_results()
	await _back_to_menu()
	if errors.is_empty():
		print("TEST FLOW OK (%d verificações)" % checks)
	else:
		print("TEST FLOW: %d falhas em %d verificações" % [errors.size(), checks])
		for e in errors:
			print("  - ", e)
	get_tree().quit(0 if errors.is_empty() else 1)

# ---------------------------------------------------------------- utilidades
func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout

func _key(code: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		Input.parse_input_event(e)
		await get_tree().process_frame
	await get_tree().process_frame

func _snap(name_: String) -> void:
	_check_fit(name_)
	if shots == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots.path_join(name_ + ".png"))

## Responsividade: nenhum texto/botão visível pode sair da tela (fora de áreas com rolagem/recorte).
## Roda em toda captura do fluxo; rode o teste com --resolution LxA para cada proporção.
func _check_fit(where: String) -> void:
	var vr := get_viewport().get_visible_rect().grow(2.0)
	var bad: Array = []
	for c in get_tree().root.find_children("*", "Control", true, false):
		var ctl := c as Control
		if not (ctl is Label or ctl is BaseButton or ctl is LineEdit or ctl is RichTextLabel):
			continue
		if not ctl.is_visible_in_tree() or ctl.size.x < 2.0 or ctl.size.y < 2.0:
			continue
		if ctl.has_meta("decor") or ctl.get_global_transform_with_canvas().get_scale().x < 0.95 or _clipped(ctl):
			continue
		var r := ctl.get_global_rect()
		if not vr.encloses(r):
			bad.append("%s '%s' %s" % [ctl.get_class(), _short_text(ctl), r])
	check(bad.is_empty(), "%s: %d elementos fora da tela (%s): %s" % [where, bad.size(), vr.size, ", ".join(bad.slice(0, 4))])

func _clipped(ctl: Control) -> bool:
	var p := ctl.get_parent()
	while p != null:
		if p is ScrollContainer or p is SubViewport or (p is Control and (p as Control).clip_contents):
			return true
		if p is CanvasLayer and not (p as CanvasLayer).visible:
			return true
		p = p.get_parent()
	return false

func _short_text(ctl: Control) -> String:
	var t := ""
	if ctl is Label:
		t = (ctl as Label).text
	elif ctl is Button:
		t = (ctl as Button).text
	elif ctl is RichTextLabel:
		t = (ctl as RichTextLabel).get_parsed_text()
	elif ctl is LineEdit:
		t = (ctl as LineEdit).text
	return t.replace("
", " ").left(24)

func _menu() -> Control:
	var l: CanvasLayer = main.get("menu_layer")
	return l.get_child(0) if l != null and is_instance_valid(l) and l.get_child_count() > 0 else null

func _hub() -> Control:
	var l: CanvasLayer = main.get("hub_layer")
	return l.get_child(0) if l != null and is_instance_valid(l) and l.get_child_count() > 0 else null

func _run() -> Node:
	var r = main.get("run_node")
	return r if r != null and is_instance_valid(r) else null

func _find_script(node: Node, path: String) -> Node:
	for c in node.find_children("*", "Control", true, false):
		var s: Script = c.get_script()
		if s != null and s.resource_path == path:
			return c
	return null

func _find_button(node: Node, text: String) -> Button:
	for b in node.find_children("*", "Button", true, false):
		if (b as Button).text.strip_edges().to_upper() == text.to_upper() and (b as Button).is_visible_in_tree():
			return b
	return null

func _has_text(node: Node, needle: String) -> bool:
	for l in node.find_children("*", "Label", true, false):
		if (l as Label).text.contains(needle):
			return true
	return false

# ---------------------------------------------------------------- etapas
func _menu_and_creation() -> void:
	var m := _menu()
	check(m != null, "o jogo deveria abrir no menu principal")
	if m == null:
		return
	await _snap("01_menu")
	_check_music("menu", "menu principal")
	# gameplay simulada atrás do menu: existe, joga sozinha e não mexe no save
	var demo = main.get("demo_node")
	check(demo != null and is_instance_valid(demo) and bool(demo.get("demo")), "o menu deveria ter a gameplay simulada no fundo")
	var before := {"runs": int(GameState.data.stats.runs), "stash": GameState.stash().size(), "cur": GameState.data.currencies.duplicate(),
		"keys": GameState.data.map_keys.size(), "xp": int(GameState.chr.xp)}
	if demo != null:
		var t0: float = demo.get("time")
		await _wait(4.0)
		check(float(demo.get("time")) > t0 + 2.0, "a demo deveria estar rodando em tempo real")
		check(int(demo.get("kills")) > 0 or int(demo.get("level")) > 1 or float(demo.get("time")) > 5.0, "a demo deveria estar lutando")
		check(not (demo.get("hud") as CanvasLayer).visible, "a demo não deveria mostrar a HUD")
		main.call("_cycle_demo")
		await _wait(2.2)
		var demo2 = main.get("demo_node")
		check(demo2 != null and is_instance_valid(demo2) and demo2 != demo, "a demo deveria trocar de cena")
	check(int(GameState.data.stats.runs) == before.runs and GameState.stash().size() == before.stash and GameState.data.currencies == before.cur
		and GameState.data.map_keys.size() == before["keys"] and int(GameState.chr.xp) == before.xp, "a demo não deveria mexer no save")
	for t in ["Jogar", "Trocar personagem", "Opções", "Créditos", "Sair"]:
		check(_find_button(m, t) != null, "menu sem o botão '%s'" % t)
	# opções e créditos abrem e fecham com Esc, voltando ao menu
	m.call("_open_options")
	await _wait(0.6)
	check(_find_script(m, "res://ui/options.gd") != null, "Opções não abriu do menu")
	await _snap("02_menu_options")
	await _key(KEY_ESCAPE)
	await _wait(0.5)
	check(_find_script(m, "res://ui/options.gd") == null, "Esc deveria fechar as Opções")
	check(_menu() != null, "fechar as Opções não deveria sair do menu")
	m.call("_open_credits")
	await _wait(0.6)
	check(_find_script(m, "res://ui/credits.gd") != null, "Créditos não abriu do menu")
	await _key(KEY_ESCAPE)
	await _wait(0.6)
	check(_find_script(m, "res://ui/credits.gd") == null, "Esc deveria fechar os Créditos")
	# Jogar com personagem ainda não criado passa pela seleção de personagem
	check(not bool(GameState.chr.get("created", false)), "save novo deveria começar sem personagem criado")
	m.call("_on_play")
	await _wait(0.8)
	var sel := _find_script(m, "res://ui/class_select.gd")
	check(sel != null, "Jogar sem personagem deveria abrir a seleção de classe")
	var dn = main.get("demo_node")
	check(dn == null or (not dn.visible and dn.process_mode == Node.PROCESS_MODE_DISABLED), "a demo deveria pausar atrás da seleção de personagem")
	if sel == null:
		return
	await _snap("03_class_select")
	await _key(KEY_RIGHT)
	await _wait(0.8)
	var picked: String = sel.call("current_class")
	# Esc volta ao menu; reabre pela opção "Trocar personagem"
	await _key(KEY_ESCAPE)
	await _wait(0.4)
	check(m.get("chooser") == null, "Esc na seleção de classe deveria voltar ao menu")
	m.call("_open_chooser", true)
	await _wait(0.8)
	sel = _find_script(m, "res://ui/class_select.gd")
	check(sel != null, "'Trocar personagem' deveria abrir a seleção de classe")
	if sel == null:
		return
	sel.set("start_class", picked)
	await _key(KEY_ENTER)
	await _wait(0.8)
	var opt := _find_script(m, "res://ui/class_options.gd")
	check(opt != null, "Enter na seleção deveria abrir as opções do personagem")
	if opt == null:
		return
	await _snap("04_class_options")
	# Voltar e ir de novo (o carrossel volta na mesma classe)
	await _key(KEY_ESCAPE)
	await _wait(0.6)
	sel = _find_script(m, "res://ui/class_select.gd")
	check(sel != null, "Voltar nas opções deveria voltar ao carrossel")
	if sel == null:
		return
	var cls: String = sel.call("current_class")
	sel.call("_choose")
	await _wait(0.6)
	opt = _find_script(m, "res://ui/class_options.gd")
	check(opt != null and opt.get("cid") == cls, "escolher no carrossel deveria abrir as opções daquela classe")
	if opt == null:
		return
	opt.call("_confirm")
	await _wait(1.6)
	check(_menu() == null, "Começar jornada deveria fechar o menu")
	check(_hub() != null, "Começar jornada deveria abrir o hub")
	_check_music("hub", "hub")
	check(main.get("demo_node") == null, "a demo deveria sair junto com o menu")
	check(GameState.data.active_class == cls and bool(GameState.chr.created), "o personagem criado deveria ser o ativo")

func _hub_tabs_and_tools() -> void:
	var hub := _hub()
	if hub == null:
		return
	var tabs: TabContainer = hub.get("tabs")
	check(tabs != null and tabs.get_tab_count() == 7, "hub deveria ter 7 abas")
	for i in tabs.get_tab_count():
		hub.call("_select_tab", i)
		await _wait(0.35)
		check(tabs.current_tab == i, "aba %d não abriu" % i)
		var page := tabs.get_child(i)
		check(not _has_text(page, "ainda não implementada"), "aba '%s' é só um placeholder" % page.name)
		check(page.find_children("*", "Control", true, false).size() > 10, "aba '%s' está vazia" % page.name)
		await _snap("10_hub_%d_%s" % [i, str(page.name).to_lower()])
	for t in ["BONECO", "GUIA", "OPÇÕES", "MENU"]:
		check(_find_button(hub, t) != null, "hub sem a ferramenta '%s'" % t)
	# Tab percorre as abas
	hub.call("_select_tab", 0)
	await _wait(0.2)
	await _key(KEY_TAB)
	await _wait(0.3)
	check(tabs.current_tab == 1, "Tab deveria ir para a próxima aba")
	# Opções do hub: Esc fecha sem sair do hub
	hub.call("_open_options")
	await _wait(0.5)
	check(_find_script(hub, "res://ui/options.gd") != null, "Opções não abriu do hub")
	await _key(KEY_ESCAPE)
	await _wait(0.5)
	check(_find_script(hub, "res://ui/options.gd") == null and _hub() != null, "Esc nas Opções deveria fechar só as Opções")
	# Guia (F1) abre e Esc fecha
	await _key(KEY_F1)
	await _wait(0.3)
	check(hub.get("overlay") != null and is_instance_valid(hub.get("overlay")), "F1 deveria abrir o guia no hub")
	await _snap("11_hub_guide")
	await _key(KEY_ESCAPE)
	await _wait(0.3)
	check((hub.get("overlay") == null or not is_instance_valid(hub.get("overlay"))) and _hub() != null, "Esc deveria fechar o guia e ficar no hub")
	# Árvore → janela de Ascendência: Esc fecha só a janela
	hub.call("_select_tab", 3)
	await _wait(0.3)
	var tree_screen: Node = tabs.get_child(3)
	tree_screen.call("open_asc_panel")
	await _wait(0.4)
	check(tree_screen.get("asc_panel") != null, "botão da Ascendência deveria abrir a janela")
	await _snap("12_asc_panel")
	await _key(KEY_ESCAPE)
	await _wait(0.4)
	var ap = tree_screen.get("asc_panel")
	check((ap == null or not is_instance_valid(ap)) and _hub() != null, "Esc na Ascendência deveria fechar a janela e ficar no hub")

func _dummy_run() -> void:
	var hub := _hub()
	if hub == null:
		return
	hub.call("_on_dummy")
	await _wait(2.5)
	var run := _run()
	check(run != null and run.get("mode") == "dummy", "BONECO deveria abrir a run do boneco")
	if run == null:
		return
	await _key(KEY_ESCAPE)
	await _wait(0.4)
	check(bool(run.get("paused")), "Esc na run deveria pausar")
	var hud: Node = run.get("hud")
	await _snap("20_dummy_pause")
	check(_find_button(hud, "Voltar ao Hub") != null, "pausa do boneco sem 'Voltar ao Hub'")
	await _key(KEY_ESCAPE)
	await _wait(0.3)
	check(not bool(run.get("paused")), "Esc de novo deveria despausar")
	await _key(KEY_F1)
	await _wait(0.3)
	check(hud.get("guide") != null and is_instance_valid(hud.get("guide")), "F1 deveria abrir o guia na run")
	await _key(KEY_ESCAPE)
	await _wait(0.3)
	check((hud.get("guide") == null or not is_instance_valid(hud.get("guide"))) and not bool(run.get("paused")), "Esc deveria fechar o guia sem pausar")
	await _key(KEY_ESCAPE)
	await _wait(0.3)
	var back := _find_button(hud, "Voltar ao Hub")
	check(back != null, "botão 'Voltar ao Hub' sumiu")
	if back != null:
		back.pressed.emit()
	await _wait(2.0)
	check(_run() == null and _hub() != null, "'Voltar ao Hub' deveria voltar ao hub")

func _map_run_and_results() -> void:
	var hub := _hub()
	if hub == null:
		return
	var tabs: TabContainer = hub.get("tabs")
	hub.call("_select_tab", 0)
	await _wait(0.3)
	var atlas: Node = tabs.get_child(0)
	check(_find_button(atlas, "INICIAR RUN") != null, "Atlas sem o botão INICIAR RUN")
	var ok: bool = atlas.call("start_run")
	check(ok, "INICIAR RUN deveria começar a run com uma chave")
	await _wait(3.0)
	var run := _run()
	check(run != null and run.get("mode") == "map", "a run de mapa não abriu")
	if run == null:
		return
	_check_music(str(run.get("cfg").get("key", {}).get("biome", "ruinas")), "run de mapa")
	await _snap("30_run")
	await _key(KEY_ESCAPE)
	await _wait(0.4)
	var hud: Node = run.get("hud")
	var ab := _find_button(hud, "Abandonar run")
	check(ab != null, "pausa da run sem 'Abandonar run'")
	var opts := _find_button(hud, "Opções")
	check(opts != null, "pausa da run sem 'Opções'")
	if opts != null:
		opts.pressed.emit()
		await _wait(0.5)
		check(_find_script(hud.get("root"), "res://ui/options.gd") != null, "Opções não abriu na pausa")
		await _key(KEY_ESCAPE)
		await _wait(0.5)
		check(_find_script(hud.get("root"), "res://ui/options.gd") == null and bool(run.get("paused")), "Esc nas Opções da pausa deveria voltar à pausa")
	if ab == null:
		return
	ab.pressed.emit()
	await _wait(1.0)
	await _snap("31_run_end")
	await _wait(3.5)
	hub = _hub()
	check(_run() == null and hub != null, "o fim da run deveria voltar ao hub")
	if hub == null:
		return
	var loot := _find_script(hub, "res://hub/loot_screen.gd")
	check(loot != null, "o hub deveria abrir a tela de resultados depois da run")
	await _snap("32_results")
	if loot != null:
		check(_find_button(loot, "VOLTAR AO HUB") != null and _find_button(loot, "JOGAR OUTRA CHAVE") != null, "resultados sem os botões de saída")
		_find_button(loot, "JOGAR OUTRA CHAVE").pressed.emit()
		await _wait(0.6)
		check(_find_script(hub, "res://hub/loot_screen.gd") == null, "JOGAR OUTRA CHAVE deveria fechar os resultados")
		check((hub.get("tabs") as TabContainer).current_tab == 0, "JOGAR OUTRA CHAVE deveria ir ao Atlas")

func _back_to_menu() -> void:
	var hub := _hub()
	if hub == null:
		return
	await _key(KEY_ESCAPE)
	await _wait(1.4)
	check(_hub() == null and _menu() != null, "Esc no hub deveria voltar ao menu")
	var m := _menu()
	if m == null:
		return
	await _wait(1.0)
	await _snap("40_menu_again")
	m.call("_on_play")
	await _wait(1.4)
	check(_hub() != null and _menu() == null, "Jogar com personagem criado deveria ir direto ao hub")
	var hub2 := _hub()
	if hub2 != null:
		var b := _find_button(hub2, "MENU")
		if b != null:
			b.pressed.emit()
			await _wait(1.4)
			check(_menu() != null, "o botão MENU do hub deveria voltar ao menu")

## Trilha: a faixa certa tocando (Sound.play_music) — só com janela (sem áudio no headless).
func _check_music(key: String, where: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var snd: Node = get_node("/root/Sound")
	var playing := false
	for mp in snd.get("_mus"):
		playing = playing or (mp as AudioStreamPlayer).playing
	check(snd.get("_mus_key") == key and playing, "%s: deveria tocar a faixa '%s' (tocando: '%s')" % [where, key, snd.get("_mus_key")])
