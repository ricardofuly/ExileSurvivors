class_name Tutorial
extends RefCounted
## Tutorial guiado "Primeiros Passos" (estado da conta, salvo em GameState.data.tutorial).
##  • Parte 1 — na primeira run guiada: run/tutorial_coach.gd (12 passos com objetivo detectado no jogo).
##  • Parte 2 — no hub, depois da primeira run: hub/tutorial_hub.gd (equipar, árvore, gemas, Atlas).
## Pular (depois de um aviso) dá as duas partes por concluídas; "Refazer tutorial" (Opções › Jogo) zera tudo.

static func state() -> Dictionary:
	if typeof(GameState.data.get("tutorial")) != TYPE_DICTIONARY:
		GameState.data["tutorial"] = {"run_done": false, "hub_done": false, "off": false, "steps": {}}
	var t: Dictionary = GameState.data.tutorial
	for k in ["run_done", "hub_done", "off"]:
		if not t.has(k):
			t[k] = false
	if typeof(t.get("steps")) != TYPE_DICTIONARY:
		t["steps"] = {}
	return t

## A parte da run vale para a 1ª run guiada do personagem (ou quando o cfg pede: testes).
static func run_active(cfg: Dictionary = {}) -> bool:
	if cfg.get("demo", false) or (cfg.get("bot", false) and not cfg.get("tutorial", false)):
		return false
	if cfg.get("tutorial", false):
		return true
	var t := state()
	if t.off or t.run_done or cfg.get("mode", "map") != "map" or cfg.get("daily", false) or cfg.get("pinnacle", false):
		return false
	# vale nas runs guiadas (morrer no meio retoma de onde parou) ou quando "Refazer tutorial" pediu
	return bool(t.get("force_run", false)) or GameState.is_guided()

static func hub_active() -> bool:
	var t := state()
	return not t.off and not t.hub_done and (t.run_done or (GameState.runs_done() >= 1 and not t.get("force_run", false)))

static func is_done(id: String) -> bool:
	return bool(state().steps.get(id, false))

static func mark(id: String) -> void:
	state().steps[id] = true

static func finish_run_part() -> void:
	state().run_done = true
	state().erase("force_run")
	GameState.commit()

static func finish_hub_part() -> void:
	state().hub_done = true
	GameState.commit()

## Pular = dar o tutorial por concluído (as duas partes). Antes, o jogo mostra confirm_skip().
static func skip() -> void:
	var t := state()
	t.run_done = true
	t.hub_done = true
	t.erase("force_run")
	GameState.commit()

const SKIP_TEXT := "O tutorial leva poucos minutos e mostra o que mais derruba quem está começando: esquiva e frascos na hora certa, escolher cartas, o Altar, a Relíquia que evolui a sua skill e, no hub, equipar itens, gastar a árvore e montar as gemas. Sem ele, é fácil perder runs sem entender por quê.

Se pular, ele fica marcado como concluído. Dá para refazer em Opções › Jogo."

## Aviso antes de pular (modal sobre `parent`). on_skip roda se o jogador confirmar; on_close sempre.
static func confirm_skip(parent: Node, on_skip: Callable, on_close: Callable = Callable()) -> Control:
	var root := Control.new()
	root.add_to_group(Gamepad.OVERLAY_GROUP)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.03, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var p := PanelContainer.new()
	var sb := UIKit.style_pad(Color(0.06, 0.065, 0.08, 0.98), Color("f2a33c"), 1, 4, 30, 24)
	sb.border_width_top = 3
	p.add_theme_stylebox_override("panel", sb)
	center.add_child(p)
	var v := UIKit.vbox(14)
	v.custom_minimum_size.x = 520
	p.add_child(v)
	v.add_child(UIKit.caps("Primeiros Passos", Color("f2a33c"), 13))
	var t := UIKit.label("Pular o tutorial?", 30, UIKit.TEXT)
	t.add_theme_font_override("font", UIKit.font("display"))
	v.add_child(t)
	var body := UIKit.label(SKIP_TEXT, 16, UIKit.TEXT_2)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size.x = 520
	v.add_child(body)
	var row := UIKit.hbox(12)
	v.add_child(row)
	var close := func():
		root.queue_free()
		if on_close.is_valid():
			on_close.call()
	var keep := UIKit.button_primary("Continuar o tutorial", close)
	root.set_meta("gamepad_back", close)
	keep.name = "Continuar"
	row.add_child(keep)
	row.add_child(UIKit.spacer())
	var go := UIKit.button_quiet("Pular mesmo assim", func():
		on_skip.call()
		close.call())
	go.name = "PularMesmo"
	row.add_child(go)
	parent.add_child(root)
	UIFx.fade_in(root, 0.15)
	keep.grab_focus.call_deferred()
	return root

static func restart() -> void:
	GameState.data["tutorial"] = {"run_done": false, "hub_done": false, "off": false, "steps": {}}
	# a parte da run volta na próxima run do personagem (mesmo que ele já tenha feito as guiadas)
	GameState.data.tutorial["force_run"] = true
	GameState.commit()

## Chamado pelo Atlas ao iniciar uma run: fecha o passo "Próxima Chave" do hub.
static func on_run_started() -> void:
	if not hub_active():
		return
	mark("h_atlas")
	var all := true
	for id in ["h_equip", "h_tree", "h_gems", "h_atlas"]:
		if not is_done(id):
			all = false
	if all:
		finish_hub_part()
	else:
		GameState.commit()
