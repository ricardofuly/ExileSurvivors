extends CanvasLayer
## Tutorial "Primeiros Passos", parte da RUN (core/tutorial.gd). Painel fixo à esquerda com o passo atual,
## as teclas e o progresso; cada passo termina quando o jogo DETECTA a ação (andou, matou, subiu de nível,
## escolheu carta, esquivou, bebeu frasco…). Passos feitos fora de ordem contam. Altar, Relíquia e Portal
## ganham uma seta na borda da tela. O progresso fica salvo: morrer no meio retoma na próxima run guiada.

const PANEL_W := 318.0
const ACCENT := Color("f2a33c")
const DONE := Color("7fd18b")

var run
var steps: Array = []
var current := -1
var panel: PanelContainer
var cap: Label
var title: Label
var body: Label
var keys_box: HBoxContainer
var dots: Control
var wait_lbl: Label
var pointer: Control
var _flash_t := 0.0
var _advance_t := -1.0
# rastreio
var start_pos := Vector2.ZERO
var kills0 := 0
var prev_dodge_cd := 0.0
var prev_flask := 0
var dodged := false
var drank := false
var used_util := false
var saw_relic := false
var saw_portal := false
var finished := false
var confirm: Control = null

func setup(run_ref) -> void:
	run = run_ref
	layer = 6
	start_pos = run.player.pos
	kills0 = run.kills
	prev_flask = run.player.flask_charges
	_define_steps()
	_build_ui()
	_pick_next(true)

# ------------------------------------------------------------------ passos
func _define_steps() -> void:
	var p = run.player
	steps = [
		{"id": "move", "title": "Mover", "keys": ["W", "A", "S", "D"],
			"text": "Ande com WASD. Você não mira: andar é a sua defesa e escolhe onde a briga acontece.",
			"check": func(): return p.pos.distance_to(start_pos) >= 8.0},
		{"id": "attack", "title": "Skills automáticas", "keys": [],
			"text": "Suas skills disparam sozinhas no inimigo mais próximo. Chegue perto da horda e derrote 10 inimigos.",
			"check": func(): return run.kills - kills0 >= 10},
		{"id": "xp", "title": "Experiência", "keys": [],
			"text": "Inimigos deixam gemas de XP. Passe por cima delas para encher a barra e subir de nível.",
			"check": func(): return run.level >= 2},
		{"id": "card", "title": "Escolha uma carta", "keys": ["1", "2", "3"],
			"text": "A cada nível, escolha 1 carta (teclas 1–3 ou clique). Nível de Gema fortalece a skill; Boons valem para a run toda.",
			"check": func(): return run.picks.size() >= 1},
		{"id": "dodge", "title": "Esquiva", "keys": ["Espaço"],
			"text": "Espaço dá um salto rápido em que nada te acerta. Use para atravessar a horda quando cercado.",
			"check": func(): return dodged},
		{"id": "flask", "title": "Frasco de vida", "keys": ["Q"],
			"text": "Você perdeu vida: aperte Q para beber o frasco. As cargas voltam matando inimigos (o líquido do frasco no canto mostra quantas).",
			"ready": func(): return p.life < p.max_life * 0.9 or drank,
			"check": func(): return drank},
		{"id": "util", "title": "Frasco utilitário", "keys": ["E"],
			"text": "E ativa o frasco utilitário: um efeito curto (velocidade, dano, defesa) que recarrega sozinho.",
			"check": func(): return used_util or run.sb.has_flag("ks_oasis")},
		{"id": "loot", "title": "Loot", "keys": [],
			"text": "Caiu loot! Itens, moedas e Chaves brilham com um feixe de luz. Passe por cima para guardar na bolsa da run.",
			"ready": func(): return run.last_drop != Vector2.INF,
			"target": func(): return run.last_drop,
			"check": func(): return not run.bag_items.is_empty() or not run.bag_cur.is_empty() or not run.bag_cur_unsealed.is_empty() or not run.bag_keys.is_empty()},
		{"id": "altar", "title": "Altar", "keys": [],
			"text": "Um Altar surgiu! Pise nele e escolha 1 de 3 Boons fortes.",
			"wait": func(): return "" if run.director.altar_done else "O Altar surge em %s. Continue vivo e subindo de nível." % UIKit.fmt_time(maxf(0.0, run.director.altar_time() - run.time)),
			"target": func(): return _target_of("altar"),
			"check": func(): return not run.altar_taken.is_empty()},
		{"id": "boss", "title": "Chefe", "keys": [],
			"text": "O chefe chegou! Desvie das áreas marcadas no chão (ataques telegrafados) e mantenha distância.",
			"wait": func(): return "" if run.director.boss_spawned else "O chefe chega em %s. A linha do tempo no topo mostra o que vem." % UIKit.fmt_time(maxf(0.0, run.director.boss_time() - run.time)),
			"check": func(): return run.boss_killed},
		{"id": "relic", "title": "Relíquia", "keys": [],
			"text": "O chefe deixou uma Relíquia. Pise nela: a sua skill mais forte evolui.",
			"target": func(): return _target_of("relic"),
			"check": func(): return saw_relic and _target_of("relic") == Vector2.INF},
		{"id": "portal", "title": "Portal", "keys": [],
			"text": "Entre no portal para sair com todo o loot. Morrer antes perde o que não foi selado.",
			"target": func(): return _target_of("portal"),
			"check": func(): return run.hud.modal_kind == "portal" or (run.over and not run.player.dead)},
	]

func _target_of(kind: String) -> Vector2:
	for it in run.interactables:
		if it.kind == kind:
			return it.pos
	return Vector2.INF

# ------------------------------------------------------------------ UI
func _build_ui() -> void:
	panel = PanelContainer.new()
	var sb := UIKit.style_pad(Color(0.035, 0.04, 0.05, 0.9), Color(ACCENT, 0.55), 1, 3, 16, 14)
	sb.border_width_left = 3
	panel.add_theme_stylebox_override("panel", sb)
	panel.position = Vector2(22, 150)
	panel.custom_minimum_size = Vector2(PANEL_W, 0)
	panel.size = Vector2(PANEL_W, 0)
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(panel)
	var v := UIKit.vbox(8)
	panel.add_child(v)
	var top := UIKit.hbox(8)
	v.add_child(top)
	cap = UIKit.caps("", ACCENT, 12)
	top.add_child(cap)
	top.add_child(UIKit.spacer())
	var skip := UIKit.button_quiet("Pular", _skip)
	skip.add_theme_font_size_override("font_size", 12)
	skip.tooltip_text = "Pula o tutorial (pede confirmação; dá para refazer em Opções › Jogo)."
	skip.focus_mode = Control.FOCUS_NONE
	top.add_child(skip)
	title = UIKit.label("", 22, UIKit.TEXT)
	title.add_theme_font_override("font", UIKit.font("display"))
	v.add_child(title)
	body = UIKit.label("", 15, UIKit.TEXT_2)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = PANEL_W - 32.0
	v.add_child(body)
	wait_lbl = UIKit.label("", 14, ACCENT)
	wait_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wait_lbl.custom_minimum_size.x = PANEL_W - 32.0
	v.add_child(wait_lbl)
	keys_box = UIKit.hbox(6)
	v.add_child(keys_box)
	dots = Control.new()
	dots.custom_minimum_size = Vector2(PANEL_W - 32.0, 8)
	dots.draw.connect(_draw_dots)
	v.add_child(dots)
	var hint := UIKit.label("Esc pausa · F1 guia completo", 12, UIKit.TEXT_DIM)
	v.add_child(hint)
	pointer = Control.new()
	pointer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pointer.draw.connect(_draw_pointer)
	add_child(pointer)
	move_child(pointer, 0)

func _key_cap(t: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.style_pad(Color(0.1, 0.11, 0.13, 0.95), Color(1, 1, 1, 0.3), 1, 3, 8, 2))
	var l := UIKit.label(t, 14, UIKit.TEXT)
	l.add_theme_font_override("font", UIKit.font("cond"))
	p.add_child(l)
	return p

func _show_step() -> void:
	var s: Dictionary = steps[current]
	cap.text = "PRIMEIROS PASSOS · %d/%d" % [current + 1, steps.size()]
	title.text = s.title
	body.text = s.text
	UIKit.clear(keys_box)
	for k in s.get("keys", []):
		keys_box.add_child(_key_cap(k))
	keys_box.visible = not (s.get("keys", []) as Array).is_empty()
	dots.queue_redraw()
	_shrink.call_deferred()
	UIFx.rise_in(panel, 0.0, 0.0, 0.25)

## O PanelContainer não encolhe sozinho quando o texto novo é mais curto.
func _shrink() -> void:
	panel.size = Vector2(PANEL_W, 0)

func _draw_dots() -> void:
	var n := steps.size()
	var w := (dots.size.x - (n - 1) * 4.0) / n
	for i in n:
		var col := Color(1, 1, 1, 0.12)
		if Tutorial.is_done(steps[i].id):
			col = DONE
		elif i == current:
			col = ACCENT
		dots.draw_rect(Rect2(i * (w + 4.0), 2, w, 4), col)

## Seta para o alvo do passo (altar, relíquia, portal): losango pulsando em cima dele na tela, ou seta
## na borda apontando para onde ele está.
func _draw_pointer() -> void:
	if current < 0 or finished:
		return
	var s: Dictionary = steps[current]
	if not s.has("target"):
		return
	var t: Vector2 = (s.target as Callable).call()
	if t == Vector2.INF or run.camera == null:
		return
	var world := Vector3(t.x, 1.2, t.y)
	var vs := pointer.size
	var bob := sin(Time.get_ticks_msec() / 180.0) * 6.0
	var dist: float = (run.player.pos as Vector2).distance_to(t)
	if not run.camera.is_position_behind(world):
		var sp: Vector2 = run.camera.unproject_position(world)
		if Rect2(Vector2(40, 40), vs - Vector2(80, 80)).has_point(sp):
			var c := sp + Vector2(0, -70 + bob)
			var r := 12.0
			pointer.draw_colored_polygon(PackedVector2Array([c + Vector2(0, r), c + Vector2(r, -r * 0.4), c + Vector2(-r, -r * 0.4)]), ACCENT)
			pointer.draw_string(UIKit.font("cond"), c + Vector2(-60, -18), "%d m" % int(dist), HORIZONTAL_ALIGNMENT_CENTER, 120, 16, ACCENT)
			return
	# fora da tela: seta na borda, na direção do alvo
	var center := vs * 0.5
	var sp2: Vector2 = run.camera.unproject_position(world)
	var dir := (sp2 - center).normalized()
	if run.camera.is_position_behind(world):
		dir = -dir
	var half := vs * 0.5 - Vector2(60, 60)
	var k := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
	var at := center + dir * k
	var a := dir.angle()
	var tip := at + Vector2.from_angle(a) * (18.0 + bob * 0.5)
	pointer.draw_colored_polygon(PackedVector2Array([tip, at + Vector2.from_angle(a + 2.5) * 16.0, at + Vector2.from_angle(a - 2.5) * 16.0]), ACCENT)
	pointer.draw_string(UIKit.font("cond"), at - Vector2(60, -30), "%s · %d m" % [steps[current].title, int(dist)], HORIZONTAL_ALIGNMENT_CENTER, 120, 15, ACCENT)

# ------------------------------------------------------------------ andamento
func _process(delta: float) -> void:
	if run == null or finished:
		return
	_track()
	# passos feitos fora de ordem contam na hora
	for s in steps:
		if not Tutorial.is_done(s.id) and (s.check as Callable).call():
			Tutorial.mark(s.id)
			if steps.find(s) == current:
				_flash_t = 0.9
				_advance_t = 0.9
				title.text = "✓  " + s.title
				title.add_theme_color_override("font_color", DONE)
				Juice.play("confirm")
			dots.queue_redraw()
	# um modal de carta/altar aberto passa na frente na hora (mesmo durante o ✓ do passo anterior);
	# fora isso, troca quando um passo "pronto" aparece antes do atual
	var want: int = _next_index()
	var modal_open: bool = str(run.hud.modal_kind) in ["cards", "altar"]
	if want >= 0 and want != current and (_advance_t <= 0.0 or modal_open):
		_advance_t = -1.0
		title.remove_theme_color_override("font_color")
		current = want
		_show_step()
	if _advance_t > 0.0:
		_advance_t -= delta
		if _advance_t <= 0.0:
			title.remove_theme_color_override("font_color")
			_pick_next(false)
	if current >= 0 and current < steps.size() and _advance_t <= 0.0:
		var s2: Dictionary = steps[current]
		var w: String = (s2.wait as Callable).call() if s2.has("wait") else ""
		if wait_lbl.visible != (w != ""):
			_shrink.call_deferred()
		wait_lbl.text = w
		wait_lbl.visible = w != ""
		body.modulate.a = 0.55 if w != "" else 1.0
	panel.visible = not run.paused
	pointer.visible = not run.paused and not run.modal
	pointer.queue_redraw()

func _track() -> void:
	var p = run.player
	if p.dodge_cd > prev_dodge_cd + 0.05:
		dodged = true
	prev_dodge_cd = p.dodge_cd
	if p.flask_charges < prev_flask or p.heal_pool > 0.0:
		drank = true
	prev_flask = p.flask_charges
	if p.util_t > 0.0:
		used_util = true
	if _target_of("relic") != Vector2.INF:
		saw_relic = true

func _pick_next(first: bool) -> void:
	current = _next_index()
	if current < 0:
		_finish()
		return
	_show_step()
	if not first:
		GameState.commit()

## Próximo passo: o primeiro não feito que está "pronto" (o Loot só depois que algo cai); se nenhum
## estiver pronto, o primeiro não feito. Com um modal aberto (carta, altar), o passo dele vem na frente.
func _next_index() -> int:
	var modal_step: String = {"cards": "card", "altar": "altar"}.get(str(run.hud.modal_kind), "")
	if modal_step != "" and not Tutorial.is_done(modal_step):
		for i in steps.size():
			if steps[i].id == modal_step:
				return i
	var first := -1
	for i in steps.size():
		if Tutorial.is_done(steps[i].id):
			continue
		if first < 0:
			first = i
		if not steps[i].has("ready") or (steps[i].ready as Callable).call():
			return i
	return first

func _finish() -> void:
	finished = true
	Tutorial.finish_run_part()
	run.banner("TUTORIAL CONCLUÍDO", DONE, 3.0)
	run.toast("Primeiros Passos completos! No hub, o tutorial continua com os seus itens, a árvore e o Atlas.", DONE)
	var tw := create_tween()
	tw.tween_property(panel, "modulate:a", 0.0, 0.6)
	tw.tween_callback(func(): visible = false)

func _skip() -> void:
	if confirm != null and is_instance_valid(confirm):
		return
	var was_modal: bool = run.modal
	run.modal = true            # congela a run enquanto o aviso está aberto
	confirm = Tutorial.confirm_skip(self, func():
		Tutorial.skip()
		finished = true
		panel.visible = false
		pointer.visible = false
		run.toast("Tutorial marcado como concluído. Dá para refazer em Opções › Jogo.", UIKit.TEXT_DIM),
		func(): run.modal = was_modal)
