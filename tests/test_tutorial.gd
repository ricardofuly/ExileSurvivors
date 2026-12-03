extends Node
## Joga o tutorial "Primeiros Passos" de ponta a ponta no JOGO REAL (main.tscn), como um jogador:
## teclas simuladas (WASD, Espaço, Q, E, 1–3, botões da tela) e movimento até os alvos (altar, relíquia,
## portal). Confere que cada passo do painel avança com a ação certa, que o painel e a seta aparecem,
## e depois faz a parte do hub (equipar, árvore, gemas, Atlas). Precisa de janela.
##   godot --path . res://tests/test_tutorial.tscn [-- --tut-shots=PASTA]
## Atalhos de teste (para caber em poucos minutos): altar aos 60 s e chefe aos 100 s (cfg altar_at/boss_at),
## jogo a 2× e, depois do passo do frasco, o jogador fica invulnerável e as skills vão ao nível 8 para o
## chefe cair rápido. A detecção dos passos não é alterada.

var errors: Array = []
var checks := 0
var shots := ""
var main: Node
var run: Node
var log_lines: PackedStringArray = []

func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		errors.append(msg)
		print("FALHA: ", msg)

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tut-shots="):
			shots = a.trim_prefix("--tut-shots=")
			DirAccess.make_dir_recursive_absolute(shots)
	GameState.no_save = true
	GameState.new_game()
	GameState.set_class("vanguarda")
	GameState.create_char("vanguarda", "Novata", {}, "seismic")
	check(GameState.is_guided() and Tutorial.run_active({"mode": "map"}), "personagem novo deveria ter o tutorial da run")
	check(not Tutorial.hub_active(), "o tutorial do hub não deveria abrir antes da primeira run")
	await get_tree().process_frame
	main = load("res://main.tscn").instantiate()
	main.name = "Main"
	get_tree().root.add_child(main)
	await _wait(2.5)
	await _play_run()
	await _play_hub()
	await _check_skip_and_restart()
	Engine.time_scale = 1.0
	print("\n".join(log_lines))
	if errors.is_empty():
		print("TEST TUTORIAL OK (%d verificações)" % checks)
	else:
		print("TEST TUTORIAL: %d falhas em %d verificações" % [errors.size(), checks])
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

func _tap(action: String) -> void:
	Input.action_press(action)
	await get_tree().process_frame
	await get_tree().process_frame
	Input.action_release(action)
	await get_tree().process_frame

func _steer(dir: Vector2) -> void:
	for a in ["move_left", "move_right", "move_up", "move_down"]:
		Input.action_release(a)
	if dir.length() < 0.1:
		return
	if dir.x < -0.3:
		Input.action_press("move_left")
	elif dir.x > 0.3:
		Input.action_press("move_right")
	if dir.y < -0.3:
		Input.action_press("move_up")
	elif dir.y > 0.3:
		Input.action_press("move_down")

func _snap(name_: String) -> void:
	if shots == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots.path_join(name_ + ".png"))

func _coach():
	return run.get("coach") if run != null and is_instance_valid(run) else null

func _step_id() -> String:
	var c = _coach()
	if c == null or c.current < 0 or c.current >= c.steps.size():
		return ""
	return c.steps[c.current].id

## Joga até o passo `id` ficar feito (ou estourar o tempo). `act` é chamado a cada quadro.
func _until_done(id: String, act: Callable, timeout: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while not Tutorial.is_done(id):
		if run == null or not is_instance_valid(run) or bool(run.get("over")):
			break
		await act.call()
		await get_tree().process_frame
		if (Time.get_ticks_msec() - t0) / 1000.0 > timeout:
			break
	var ok := Tutorial.is_done(id)
	log_lines.append("  passo %-7s %s  (jogo %s)" % [id, "OK" if ok else "NÃO CONCLUÍDO", UIKit.fmt_time(float(run.get("time"))) if run != null and is_instance_valid(run) else "-"])
	check(ok, "passo %s do tutorial não foi concluído" % id)
	return ok

## Andar como o bot do jogo (rumo à horda e ao XP), mas pelas teclas.
func _wander() -> void:
	var d: Vector2 = run.call("_bot_input", 0.016)
	_steer(d)

func _go_to(kind: String) -> void:
	var c = _coach()
	var t: Vector2 = c._target_of(kind)
	if t == Vector2.INF:
		_wander()
		return
	_steer_to(t)

## Anda até um ponto; se travar numa pedra/árvore, contorna de lado por um instante (como um jogador).
var _last_pos := Vector2.ZERO
var _stuck_t := 0.0
var _side_t := 0.0
func _steer_to(t: Vector2) -> void:
	var p: Vector2 = run.player.pos
	var d := (t - p).normalized()
	if p.distance_to(_last_pos) < 0.02:
		_stuck_t += get_process_delta_time()
	else:
		_stuck_t = 0.0
	_last_pos = p
	if _stuck_t > 0.4:
		_side_t = 0.8
		_stuck_t = 0.0
	if _side_t > 0.0:
		_side_t -= get_process_delta_time()
		d = (d + Vector2(-d.y, d.x) * 1.6).normalized()
	_steer(d)

# ---------------------------------------------------------------- run
func _play_run() -> void:
	main.call("_start_run", {"mode": "map", "key": DB.new_key(1, "ruinas"), "key_index": -1, "curse": 0,
		"altar_at": 60.0, "boss_at": 100.0})
	await _wait(3.0)
	run = main.get("run_node")
	check(run != null, "a run não começou")
	if run == null:
		return
	var c = _coach()
	check(c != null, "a run guiada não abriu o painel do tutorial")
	if c == null:
		return
	check(c.panel.visible and c.title.text == "Mover", "o primeiro passo deveria ser Mover (painel visível)")
	await _snap("t01_mover")
	Engine.time_scale = 2.0
	log_lines.append("RUN:")
	# 1 mover
	await _until_done("move", _play, 15.0)
	# 2 skills automáticas, 3 XP: andar como jogador atrás da horda e das gemas
	await _until_done("attack", _play, 60.0)
	await _snap("t02_horda")
	await _until_done("xp", _play, 60.0)
	# 4 carta: o modal de level-up aparece; escolhe com a tecla 1
	var t0 := Time.get_ticks_msec()
	while str(run.hud.modal_kind) != "cards" and not Tutorial.is_done("card") and (Time.get_ticks_msec() - t0) < 20000:
		_wander()
		await get_tree().process_frame
	if str(run.hud.modal_kind) == "cards":
		check(_step_id() == "card", "com o level-up aberto o painel deveria pedir para escolher carta (está em %s)" % _step_id())
		await _snap("t04_carta")
		_steer(Vector2.ZERO)
		await _key(KEY_1)
	await _until_done("card", func():
		if str(run.hud.modal_kind) == "cards":
			await _key(KEY_1)
		else:
			_wander(), 20.0)
	# 5 esquiva
	await _snap("t05_esquiva")
	await _until_done("dodge", func():
		_choose_cards_if_open()
		await _tap("dodge"), 8.0)
	# 7 utilitário (E)
	await _until_done("util", func():
		_choose_cards_if_open()
		await _tap("flask_util"), 8.0)
	# 6 frasco: o passo só aparece quando você perde vida; fica parado perto da horda até apanhar
	if run.player.life >= run.player.max_life * 0.9:
		check(_step_id() != "flask", "com a vida cheia o passo do frasco não deveria travar o painel")
	var shot_flask := [false]
	await _until_done("flask", func():
		_choose_cards_if_open()
		if run.player.life < run.player.max_life * 0.9:
			if _step_id() == "flask" and not shot_flask[0]:
				shot_flask[0] = true
				await _snap("t06_frasco")
			await _tap("flask_life")
		else:
			_steer(Vector2.ZERO), 150.0)
	# daqui em diante: atalhos de teste (o chefe precisa cair rápido; não mexe na detecção)
	run.set("invulnerable", true)
	for s in run.skills.slots:
		s.level = DB.GEM_MAX_LEVEL
	run.call("rebuild_stats")
	# 8 loot: o passo só aparece quando algo cai; até lá o painel segue para o próximo
	if not Tutorial.is_done("loot") and run.get("last_drop") == Vector2.INF:
		check(_step_id() != "loot", "sem loot no chão o passo Loot não deveria travar o painel")
	# 9 altar (aos 60 s): espera com a contagem, depois anda até ele (seta na tela) e escolhe com 1
	var shot_wait := [false]     # lambdas capturam por valor: estado em Array
	if float(run.get("time")) < 55.0 and _step_id() == "altar":
		check(c.wait_lbl.visible and c.wait_lbl.text.begins_with("O Altar surge em"), "antes do altar o painel deveria mostrar a contagem")
		await _snap("t09_altar_espera")
	await _until_done("altar", func():
		_choose_cards_if_open()
		if str(run.hud.modal_kind) == "altar":
			await _snap("t09b_altar_escolha")
			await _key(KEY_1)
			return
		if not shot_wait[0] and c._target_of("altar") != Vector2.INF:
			shot_wait[0] = true
			await _snap("t09_altar_seta")
		_go_to("altar"), 120.0)
	# 10 chefe (aos 100 s)
	await _until_done("boss", func():
		_choose_cards_if_open()
		_wander(), 150.0)
	await _snap("t10_chefe")
	# 8 (cont.) loot: o chefe deixa muito loot; a seta aponta o último que caiu
	await _until_done("loot", func():
		_choose_cards_if_open()
		_close_relic()
		if _step_id() == "loot":
			_go_to_drop()
		else:
			_wander(), 60.0)
	await _snap("t08_loot")
	# 11 relíquia: seta + andar até ela
	var shot_rel := [false]
	await _until_done("relic", func():
		_choose_cards_if_open()
		if str(run.hud.modal_kind) == "relic":
			await _snap("t11b_evolucao")
			_close_relic()
			return
		if not shot_rel[0] and c._target_of("relic") != Vector2.INF:
			shot_rel[0] = true
			await _snap("t11_reliquia_seta")
		_go_to("relic"), 60.0)
	await _wait(0.5)
	_close_relic()
	# 12 portal: andar até ele; o modal "Portal de saída" abre
	await _until_done("portal", func():
		_choose_cards_if_open()
		_close_relic()
		_go_to("portal"), 60.0)
	_steer(Vector2.ZERO)
	await _snap("t12_portal")
	await _wait(1.5)     # o ✓ do último passo fica 0,9 s antes do painel encerrar
	await _snap("t13_concluido")
	check(Tutorial.state().run_done, "o tutorial da run deveria terminar depois do Portal")
	check(not c.visible or c.finished, "o painel deveria sumir no fim do tutorial")
	# sair pelo portal (botão do modal)
	var leave := _find_button(run.hud.get("root"), "Sair pelo portal")
	check(leave != null, "modal do portal sem 'Sair pelo portal'")
	Engine.time_scale = 1.0
	if leave != null:
		leave.pressed.emit()
	await _wait(6.0)

func _go_to_drop() -> void:
	var t: Vector2 = run.get("last_drop")
	if t == Vector2.INF:
		_wander()
		return
	_steer((t - (run.player.pos as Vector2)).normalized())

## Como um jogador: com o level-up aberto, escolhe a 1ª carta pela tecla 1; senão anda.
func _play() -> void:
	if str(run.hud.modal_kind) == "cards":
		await _key(KEY_1)
	else:
		_wander()

func _choose_cards_if_open() -> void:
	if run != null and is_instance_valid(run) and str(run.hud.modal_kind) == "cards":
		var cards: Array = run.get("current_cards")
		if not cards.is_empty():
			run.call("choose_card", cards[0])

func _close_relic() -> void:
	if run != null and is_instance_valid(run) and str(run.hud.modal_kind) == "relic":
		run.call("close_modal")

func _find_button(node: Node, text: String) -> Button:
	if node == null:
		return null
	for b in node.find_children("*", "Button", true, false):
		if (b as Button).text.to_lower().contains(text.to_lower()) and (b as Button).is_visible_in_tree():
			return b
	return null

# ---------------------------------------------------------------- hub
func _hub() -> Control:
	var l: CanvasLayer = main.get("hub_layer")
	return l.get_child(0) if l != null and is_instance_valid(l) and l.get_child_count() > 0 else null

func _hub_coach(hub: Control):
	for ch in hub.find_children("*", "PanelContainer", true, false):
		if ch.get_script() != null and str(ch.get_script().resource_path).ends_with("tutorial_hub.gd"):
			return ch
	return null

func _play_hub() -> void:
	log_lines.append("HUB (clicando onde o foco ilumina):")
	var hub := _hub()
	check(hub != null, "a run deveria voltar ao hub")
	if hub == null:
		return
	check(Tutorial.hub_active(), "o tutorial do hub deveria estar ativo depois da primeira run")
	var hc = _hub_coach(hub)
	check(hc != null, "o hub não abriu o painel do tutorial")
	if hc == null:
		return
	await _wait(0.6)
	check(not hc.visible, "o painel do hub deveria esperar a tela de resultados fechar")
	check(not hc.spot.visible, "o foco não deveria aparecer por cima da tela de resultados")
	var back := _find_button(hub, "VOLTAR AO HUB")
	if back != null:
		back.pressed.emit()
	await _wait(0.8)
	check(hc.visible, "o painel do hub deveria aparecer depois dos resultados")
	# segue o foco: lê o retângulo iluminado e clica no centro dele, até o tutorial do hub acabar
	var clicks := 0
	var shot_for := {}
	while Tutorial.hub_active() and clicks < 30:
		if not is_instance_valid(hc):
			break
		var t: Array = hc._target()
		var r: Rect2 = t[0]
		var step: String = hc.STEPS[hc.current].id if hc.current >= 0 else "?"
		if r.size == Vector2.ZERO:
			await _wait(0.4)
			t = hc._target()
			r = t[0]
		check(r.size != Vector2.ZERO, "passo %s sem foco (nada destacado para clicar)" % step)
		if r.size == Vector2.ZERO:
			break
		check(hc.spot.visible, "passo %s: a camada de foco deveria estar visível" % step)
		var key := "%s|%s" % [step, t[1]]
		if not shot_for.has(key):
			shot_for[key] = true
			log_lines.append("  %-8s foco: %s" % [step, t[1]])
			await _snap("h%02d_%s" % [shot_for.size(), step])
		await _click(r.get_center())
		clicks += 1
		await _wait(1.3)
	for id in ["h_equip", "h_tree", "h_gems", "h_atlas"]:
		log_lines.append("  passo %-8s %s" % [id, "OK" if Tutorial.is_done(id) else "NÃO CONCLUÍDO"])
		check(Tutorial.is_done(id), "passo %s do hub não foi concluído seguindo o foco" % id)
	check(Tutorial.state().hub_done, "iniciar a run deveria fechar o tutorial do hub")
	log_lines.append("  cliques: %d" % clicks)
	await _wait(3.0)
	run = main.get("run_node")
	check(run != null, "clicar em INICIAR RUN (pelo foco) deveria começar a run")
	if run != null:
		check(run.get("coach") == null, "a 2ª run não deveria abrir de novo o painel (tutorial concluído)")
		run.call("abandon")
		await _wait(5.0)

func _click(canvas_pos: Vector2) -> void:
	# o retângulo do foco está em coordenadas do jogo (1600×900); o evento vai em coordenadas da janela,
	# que pode ter outro tamanho (headless 960×540 → escala 0,6)
	var pos: Vector2 = get_viewport().get_final_transform() * canvas_pos
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	Input.parse_input_event(mm)
	await get_tree().process_frame
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = pos
		e.global_position = pos
		e.pressed = pressed
		Input.parse_input_event(e)
		await get_tree().process_frame
	await get_tree().process_frame

# ---------------------------------------------------------------- pular / refazer
func _check_skip_and_restart() -> void:
	log_lines.append("PULAR / REFAZER:")
	Tutorial.restart()
	check(Tutorial.run_active({"mode": "map"}), "Refazer tutorial deveria religar a parte da run")
	check(not Tutorial.hub_active(), "Refazer: o hub deveria esperar a run")
	check(not Tutorial.run_active({"mode": "map", "demo": true}), "a demo do menu nunca tem tutorial")
	# na run: "Pular" mostra o aviso; "Continuar o tutorial" volta; "Pular mesmo assim" dá por concluído
	var hub := _hub()
	if hub != null:
		var atlas: Node = (hub.get("tabs") as TabContainer).get_child(0)
		atlas.call("start_run")
	await _wait(3.5)
	run = main.get("run_node")
	var c = _coach()
	check(c != null, "depois de Refazer, a run deveria abrir o painel do tutorial")
	if c == null:
		return
	var pular := _find_button(c, "Pular")
	check(pular != null, "painel sem o botão Pular")
	if pular == null:
		return
	pular.pressed.emit()
	await _wait(0.4)
	check(c.confirm != null and is_instance_valid(c.confirm), "Pular deveria abrir o aviso antes")
	check(bool(run.get("modal")), "a run deveria congelar com o aviso aberto")
	await _snap("p01_aviso_pular")
	var keep := c.confirm.find_child("Continuar", true, false) as Button
	keep.pressed.emit()
	await _wait(0.4)
	check(Tutorial.run_active({"mode": "map"}) and not c.finished and not bool(run.get("modal")), "'Continuar o tutorial' deveria fechar o aviso e seguir")
	pular.pressed.emit()
	await _wait(0.4)
	var go := c.confirm.find_child("PularMesmo", true, false) as Button
	go.pressed.emit()
	await _wait(0.4)
	check(c.finished and not c.panel.visible, "'Pular mesmo assim' deveria esconder o painel")
	check(Tutorial.state().run_done and Tutorial.state().hub_done, "pular deveria marcar o tutorial como concluído")
	check(not Tutorial.run_active({"mode": "map"}) and not Tutorial.hub_active(), "depois de pular, nada do tutorial abre de novo")
	log_lines.append("  aviso, continuar e pular mesmo assim: %s" % ("OK" if Tutorial.state().hub_done else "FALHOU"))
	run.call("abandon")
	await _wait(5.0)
	hub = _hub()
	check(hub != null and _hub_coach(hub) == null, "depois de pular, o hub não deveria abrir a faixa do tutorial")
