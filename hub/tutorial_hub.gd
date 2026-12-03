extends PanelContainer
## Tutorial "Primeiros Passos", parte do HUB (core/tutorial.gd): depois da primeira run, uma faixa logo abaixo
## do cabeçalho mostra o próximo passo, com um botão que leva à aba certa e a aba piscando no menu.
##   1. Personagem: equipar um item do stash    2. Árvore: gastar os pontos
##   3. Gemas: encaixar um suporte/trocar gema   4. Atlas: escolher uma Chave e iniciar a run
## Um passo sem nada para fazer (stash vazio, nenhum ponto, nenhum suporte livre) é dado como feito.
## O último passo termina quando a run começa (Tutorial.on_run_started, chamado pelo Atlas).

const ACCENT := Color("f2a33c")
const DONE := Color("7fd18b")
const STEPS := [
	{"id": "h_equip", "tab": 1, "title": "Equipe um item", "go": "Ir para Personagem",
		"text": "O loot da run foi para o stash. Na aba Personagem, clique num item do stash e em EQUIPAR (ou botão direito)."},
	{"id": "h_tree", "tab": 3, "title": "Gaste seus pontos", "go": "Ir para a Árvore",
		"text": "Cada nível de personagem dá 1 ponto de passiva. Na Árvore, clique num nó brilhante ligado ao seu início."},
	{"id": "h_gems", "tab": 2, "title": "Monte suas gemas", "go": "Ir para Gemas",
		"text": "Suportes mudam como a skill funciona (mais projéteis, área, dano). Na aba Gemas, encaixe um suporte livre numa skill."},
	{"id": "h_atlas", "tab": 0, "title": "Próxima Chave", "go": "Ir para o Atlas",
		"text": "No Atlas, escolha uma Chave de Mapa (bioma e Tier) e clique em INICIAR RUN. Chaves Mágicas e Raras pagam mais loot."},
]

var hub: Control
var current := -1
var cap: Label
var title: Label
var body: Label
var go_btn: Button
var _snap := {}
var _pulse: Tween
var _pulsing: Control
var _t := 0.0
var spot: Control            ## camada de foco: escurece a tela e ilumina o controle a clicar
var _spot_rect := Rect2()
var _spot_label := ""
var _confirm: Control = null

func setup(hub_ref: Control) -> void:
	hub = hub_ref
	_snap = {"equip": JSON.stringify(GameState.chr.equipment), "skills": JSON.stringify(GameState.chr.skills),
		"tree": (GameState.chr.tree as Array).size()}
	_build()
	spot = Control.new()
	spot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	spot.mouse_filter = Control.MOUSE_FILTER_IGNORE      # só visual: o clique passa para o controle
	spot.draw.connect(_draw_spot)
	hub.add_child(spot)
	_auto_skip()
	_pick_next()

func _build() -> void:
	# faixa logo abaixo do cabeçalho do hub (dentro do layout: empurra o conteúdo, nunca cobre botões)
	var sb := UIKit.style_pad(Color(0.06, 0.05, 0.035, 0.96), Color(ACCENT, 0.5), 0, 0, 32, 8)
	sb.border_width_bottom = 1
	sb.border_width_left = 3
	add_theme_stylebox_override("panel", sb)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := UIKit.hbox(16)
	add_child(h)
	var left := UIKit.vbox(0)
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(left)
	cap = UIKit.caps("", ACCENT, 11)
	left.add_child(cap)
	title = UIKit.label("", 19, UIKit.TEXT)
	title.add_theme_font_override("font", UIKit.font("display"))
	left.add_child(title)
	left.custom_minimum_size.x = 250
	body = UIKit.label("", 14, UIKit.TEXT_2)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.max_lines_visible = 2
	h.add_child(body)
	go_btn = UIKit.button("", func(): hub.call("_select_tab", STEPS[current].tab))
	go_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(go_btn)
	var skip := UIKit.button_quiet("Pular tutorial", _skip)
	skip.add_theme_font_size_override("font_size", 12)
	skip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	skip.tooltip_text = "Pula o tutorial (pede confirmação; dá para refazer em Opções › Jogo)."
	h.add_child(skip)

## Primeiro [slot, suporte] em que um suporte livre do jogador entra trocando um engaste ([] se nenhum).
func gems_swap(scr: Node) -> Array:
	for i in GameState.chr.skills.size():
		if GameState.chr.skills[i] == null:
			continue
		for sid in GameState.data.owned_supports:
			if GameState.supports_free(sid) > 0 and str(scr.call("can_socket", i, sid, 0)) == "":
				return [i, sid]
	return []

## Passos que não têm o que fazer contam como feitos (sem travar o jogador).
func _auto_skip() -> void:
	if GameState.stash().is_empty():
		Tutorial.mark("h_equip")
	if GameState.passive_points_free() <= 0:
		Tutorial.mark("h_tree")
	var tabs: TabContainer = hub.get("tabs")
	var gscr: Node = tabs.get_child(2) if tabs != null and tabs.get_child_count() > 2 else null
	var free_sup := 0
	if gscr != null and gscr.has_method("can_socket"):
		free_sup = 0 if gems_swap(gscr).is_empty() else 1
		for i in GameState.chr.skills.size():
			for sid in GameState.data.owned_supports:
				if GameState.chr.skills[i] != null and str(gscr.call("can_socket", i, sid)) == "":
					free_sup = 1
	var spare_gems := 0
	var equipped := {}
	for sk in GameState.chr.skills:
		if sk != null:
			equipped[sk.gem] = true
	for gid in GameState.data.owned_gems:
		if not equipped.has(gid):
			spare_gems += 1
	var free_slot := false
	for sk in GameState.chr.skills:
		if sk == null:
			free_slot = true
	if free_sup == 0 and (spare_gems == 0 or not free_slot):
		Tutorial.mark("h_gems")

func _check(id: String) -> bool:
	match id:
		"h_equip":
			return JSON.stringify(GameState.chr.equipment) != _snap.equip
		"h_tree":
			return GameState.passive_points_free() <= 0 or (GameState.chr.tree as Array).size() > int(_snap.tree)
		"h_gems":
			return JSON.stringify(GameState.chr.skills) != _snap.skills
	return false   # h_atlas: termina quando a run começa (Tutorial.on_run_started)

func _process(delta: float) -> void:
	if current < 0:
		return
	# some enquanto a tela de resultados ou o guia estão abertos
	var covered := false
	for c in hub.get_children():
		if c.get_script() != null and str(c.get_script().resource_path).ends_with("loot_screen.gd"):
			covered = true
	if hub.get("overlay") != null and is_instance_valid(hub.get("overlay")):
		covered = true
	visible = not covered
	_update_spot(covered)
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.3
	var s: Dictionary = STEPS[current]
	if _check(s.id):
		Tutorial.mark(s.id)
		Juice.play("confirm")
		title.text = "✓  " + s.title
		title.add_theme_color_override("font_color", DONE)
		_t = 0.9
		current = -2      # espera o check-mark aparecer
		var tw := create_tween()       # morre junto com o painel (sem lambda solta no SceneTree)
		tw.tween_interval(0.9)
		tw.tween_callback(func():
			title.remove_theme_color_override("font_color")
			_pick_next())
		GameState.commit()

func _pick_next() -> void:
	current = -1
	for i in STEPS.size():
		if not Tutorial.is_done(STEPS[i].id):
			current = i
			break
	_stop_pulse()
	if current < 0:
		Tutorial.finish_hub_part()
		queue_free()
		return
	var s: Dictionary = STEPS[current]
	cap.text = "PRIMEIROS PASSOS · HUB %d/%d" % [current + 1, STEPS.size()]
	title.text = s.title
	body.text = s.text
	go_btn.text = s.go
	_start_pulse(s.tab)
	UIFx.fade_in(self, 0.25)

## A aba do passo pisca no menu do topo.
func _start_pulse(tab: int) -> void:
	var btns: Array = hub.get("nav_buttons")
	if tab < 0 or tab >= btns.size():
		return
	_pulsing = btns[tab]
	_pulse = create_tween().set_loops()
	_pulse.tween_property(_pulsing, "modulate", Color(1.6, 1.25, 0.7), 0.5)
	_pulse.tween_property(_pulsing, "modulate", Color.WHITE, 0.5)

func _stop_pulse() -> void:
	if _pulse != null:
		_pulse.kill()
		_pulse = null
	if _pulsing != null and is_instance_valid(_pulsing):
		_pulsing.modulate = Color.WHITE
	_pulsing = null

func _exit_tree() -> void:
	_stop_pulse()
	if spot != null and is_instance_valid(spot):
		spot.queue_free()

func _skip() -> void:
	if _confirm != null and is_instance_valid(_confirm):
		return
	_confirm = Tutorial.confirm_skip(hub, func():
		Tutorial.skip()
		queue_free())

# ------------------------------------------------------------------ foco (destaque do que clicar)
## Alvo do passo atual, em coordenadas globais, e o texto da etiqueta. Fora da aba certa, o alvo é a
## aba no menu do topo; dentro dela, o controle exato (item, EQUIPAR, nó da árvore, suporte, INICIAR RUN).
func _target() -> Array:
	if current < 0:
		return [Rect2(), ""]
	var s: Dictionary = STEPS[current]
	var tabs: TabContainer = hub.get("tabs")
	if tabs.current_tab != int(s.tab):
		var btns: Array = hub.get("nav_buttons")
		if int(s.tab) < btns.size():
			return [(btns[s.tab] as Control).get_global_rect(), "Abra esta aba"]
		return [Rect2(), ""]
	var scr: Control = tabs.get_child(int(s.tab))
	match s.id:
		"h_equip":
			if scr.get("sel_item") != null and str(scr.get("sel_slot")) == "":
				var be: Button = scr.get("btn_equip")
				if be != null and be.is_visible_in_tree() and not be.disabled:
					return [be.get_global_rect(), "Clique em EQUIPAR"]
			for b in scr.find_children("*", "Button", true, false):
				if b.has_meta("tut_item") and (b as Control).is_visible_in_tree():
					var it: Dictionary = b.get_meta("tut_item")
					var slot: String = scr.call("_target_slot", it)
					if slot != "" and GameState.equip_block_reason(it, slot) == "":
						return [(b as Control).get_global_rect(), "Clique num item do stash"]
		"h_tree":
			var cv = scr.get("canvas")
			if cv != null:
				var best := ""
				var best_d := INF
				var nodes: Dictionary = PassiveTree.nodes()
				var start_p: Vector2 = nodes[scr.get("start_id")].pos if nodes.has(scr.get("start_id")) else Vector2.ZERO
				for id in (scr.get("avail_set") as Dictionary):
					var d: float = (nodes[id].pos as Vector2).distance_to(start_p)
					var sp: Vector2 = cv.to_screen(nodes[id].pos)
					if Rect2(Vector2(20, 20), (cv as Control).size - Vector2(40, 40)).has_point(sp) and d < best_d:
						best_d = d
						best = id
				if best != "":
					var c: Vector2 = (cv as Control).get_global_rect().position + cv.to_screen(nodes[best].pos)
					return [Rect2(c - Vector2(22, 22), Vector2(44, 44)), "Clique neste nó"]
		"h_gems":
			# 1) lista de escolha aberta: o primeiro "Escolher" disponível
			var pk = scr.get("picker")
			if pk != null and (pk as Control).visible:
				for b in (pk as Control).find_children("*", "Button", true, false):
					if (b as Button).text == "Escolher" and not (b as Button).disabled and (b as Control).is_visible_in_tree():
						return [(b as Control).get_global_rect(), "Escolha este"]
			var btns: Array = scr.find_children("*", "Button", true, false)
			# 2) engaste livre: um suporte da lista que encaixa
			for b in btns:
				if b.has_meta("tut_support") and bool(b.get_meta("tut_ok", false)) and (b as Control).is_visible_in_tree():
					return [(b as Control).get_global_rect(), "Clique para encaixar este suporte"]
			# 3) engastes cheios: trocar um suporte que REALMENTE encaixa (abre a lista de escolha);
			# se a skill que dá é outra, primeiro seleciona ela na coluna da esquerda
			var swap: Array = gems_swap(scr)
			if not swap.is_empty():
				if int(scr.get("sel_slot")) != int(swap[0]):
					var cards: Array = []
					for b in btns:
						if b.has_meta("tut_slot_free"):
							cards.append(b)
					if int(swap[0]) < cards.size():
						return [(cards[swap[0]] as Control).get_global_rect(), "Selecione esta skill"]
				for b in btns:
					if b.has_meta("tut_socket") and bool(b.get_meta("tut_socket")) and (b as Control).is_visible_in_tree():
						return [(b as Control).get_global_rect(), "Clique no engaste para trocar o suporte"]
			# 4) gema sobrando: equipar num slot livre
			for b in btns:
				if (b as Button).text == "ESCOLHER GEMA" and (b as Control).is_visible_in_tree():
					return [(b as Control).get_global_rect(), "Escolha uma gema para este slot"]
			var spare := false
			var eq := {}
			for sk in GameState.chr.skills:
				if sk != null:
					eq[sk.gem] = true
			for gid in GameState.data.owned_gems:
				if not eq.has(gid):
					spare = true
			if spare:
				for b in btns:
					if bool(b.get_meta("tut_slot_free", false)) and (b as Control).is_visible_in_tree():
						return [(b as Control).get_global_rect(), "Selecione o slot livre"]
		"h_atlas":
			for b in scr.find_children("*", "Button", true, false):
				if (b as Button).text == "INICIAR RUN" and (b as Control).is_visible_in_tree():
					return [(b as Control).get_global_rect(), "Clique em INICIAR RUN"]
	return [Rect2(), ""]

func _update_spot(covered: bool) -> void:
	if spot == null:
		return
	var t := _target() if not covered and (_confirm == null or not is_instance_valid(_confirm)) else [Rect2(), ""]
	var r: Rect2 = t[0]
	if r.size != Vector2.ZERO:
		r = r.grow(6.0)
		var o := spot.get_global_rect().position
		r.position -= o
	_spot_rect = r
	_spot_label = t[1]
	spot.visible = r.size != Vector2.ZERO
	spot.queue_redraw()
	# a camada de foco fica por cima de tudo (menos de modais/guia abertos depois)
	if spot.get_index() != hub.get_child_count() - 1 and (_confirm == null or not is_instance_valid(_confirm)):
		hub.move_child(spot, hub.get_child_count() - 1)

## Pinta `area` menos os retângulos `holes` (faixas horizontais recortadas nos furos).
func _dim_except(area: Rect2, holes: Array, col: Color) -> void:
	var ys: Array = [area.position.y, area.end.y]
	for h: Rect2 in holes:
		ys.append(clampf(h.position.y, area.position.y, area.end.y))
		ys.append(clampf(h.end.y, area.position.y, area.end.y))
	ys.sort()
	for i in range(ys.size() - 1):
		var y0: float = ys[i]
		var y1: float = ys[i + 1]
		if y1 - y0 <= 0.0:
			continue
		var cuts: Array = []
		for h: Rect2 in holes:
			if h.position.y <= y0 and h.end.y >= y1:
				cuts.append(Vector2(h.position.x, h.end.x))
		cuts.sort_custom(func(a, b): return a.x < b.x)
		var x := area.position.x
		for c: Vector2 in cuts:
			if c.x > x:
				spot.draw_rect(Rect2(x, y0, c.x - x, y1 - y0), col)
			x = maxf(x, c.y)
		if x < area.end.x:
			spot.draw_rect(Rect2(x, y0, area.end.x - x, y1 - y0), col)

func _draw_spot() -> void:
	var r := _spot_rect
	if r.size == Vector2.ZERO:
		return
	var sz := spot.size
	var dim := Color(0.0, 0.0, 0.0, 0.5)
	# escurece tudo menos o alvo e a faixa do tutorial (que precisa continuar legível)
	var strip := get_global_rect()
	strip.position -= spot.get_global_rect().position
	_dim_except(Rect2(Vector2.ZERO, sz), [r, strip] if visible else [r], Color(0.0, 0.0, 0.0, 0.5))
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 220.0)
	spot.draw_rect(r, Color(ACCENT, 0.55 + 0.45 * pulse), false, 3.0)
	spot.draw_rect(r.grow(4.0 + 4.0 * pulse), Color(ACCENT, 0.25 * (1.0 - pulse)), false, 2.0)
	# etiqueta abaixo (ou acima, se não couber) com uma seta para o alvo
	var font := UIKit.font("cond")
	var fs := 17
	var tw := font.get_string_size(_spot_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 24.0
	var below := r.end.y + 46.0 < sz.y
	var lx := clampf(r.get_center().x - tw * 0.5, 8.0, sz.x - tw - 8.0)
	var ly := r.end.y + 14.0 if below else r.position.y - 46.0
	var box := Rect2(lx, ly, tw, 30)
	spot.draw_rect(box, Color(0.06, 0.05, 0.03, 0.95))
	spot.draw_rect(box, ACCENT, false, 1.5)
	spot.draw_string(font, Vector2(lx + 12, ly + 21), _spot_label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ACCENT)
	var ax := r.get_center().x
	var tip := Vector2(ax, r.end.y + 3.0) if below else Vector2(ax, r.position.y - 3.0)
	var base_y := ly if below else ly + 30.0
	spot.draw_colored_polygon(PackedVector2Array([tip, Vector2(ax - 8, base_y), Vector2(ax + 8, base_y)]), ACCENT)
