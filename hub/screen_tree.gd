extends Control
## Tela Árvore Passiva (GDD §8.3 / §15.2): canvas com pan/zoom, busca, prévia do que muda, respec e Ascendência.
## Contrato do hub: monta a UI em _ready() e expõe refresh(). Toda mutação termina em GameState.commit().

const SIDE_W := 300.0
const FREE_RESPEC_LEVEL := 20
const SUMMARY_ROWS := [
	["life", "Vida", "int"], ["es", "Escudo de Energia", "int"], ["armor", "Armadura", "int"],
	["evasion", "Esquiva", "pct"], ["res_fire", "Res. Fogo", "pct"], ["res_cold", "Res. Gelo", "pct"],
	["res_lightning", "Res. Raio", "pct"], ["res_chaos", "Res. Caos", "pct"],
	["move_speed", "Velocidade", "speed"], ["crit_chance", "Chance de Crítico", "pct1"],
	["crit_mult", "Multiplicador de Crítico", "pct"], ["cooldown", "Recuperação de Ciclo", "frac"],
	["str", "Força", "int"], ["dex", "Destreza", "int"], ["int", "Inteligência", "int"], ["spirit", "Espírito", "int"],
]
## Stats cujo efeito já aparece no diff do summary (não repetir na lista de totais).
const SUMMARY_STATS := ["life", "es", "armor", "evasion", "res_fire", "res_cold", "res_lightning", "res_chaos", "res_all",
	"move_speed", "crit_chance", "crit_mult", "cooldown", "str", "dex", "int", "spirit"]

var canvas: TreeCanvas
var points_label: RichTextLabel
var search_edit: LineEdit
var search_info: Label
var aff_label: RichTextLabel
var reset_btn: Button
var asc_box: VBoxContainer
var focus_card: PanelContainer
var focus_text: RichTextLabel
var totals_box: VBoxContainer
var totals_hint: Label
var points_big: RichTextLabel
var msg_label: Label

## Estado derivado, recalculado em refresh() e lido pelo canvas.
var alloc_set: Dictionary = {}    # ids alocados + start da classe
var avail_set: Dictionary = {}    # ids alocáveis agora
var class_id := ""
var start_id := ""
var _last_class := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# design: pontos/busca/afinidade/Ascendência | árvore | nó em foco + totais
	var root := UIKit.hbox(0)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var side_panel := PanelContainer.new()
	var lsb := UIKit.style_pad(Color(0, 0, 0, 0), UIKit.BORDER, 0, 0, 22, 22)
	lsb.border_width_right = 1
	side_panel.add_theme_stylebox_override("panel", lsb)
	side_panel.custom_minimum_size.x = SIDE_W
	root.add_child(side_panel)
	var side := UIKit.vbox(10)
	side_panel.add_child(UIKit.scroll(side))

	var canvas_panel := PanelContainer.new()
	canvas_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas_panel.add_theme_stylebox_override("panel", UIKit.style(Color(0.05, 0.055, 0.07), Color(0, 0, 0, 0), 0, 0, 0))
	root.add_child(canvas_panel)
	canvas = TreeCanvas.new()
	canvas.screen = self
	canvas_panel.add_child(canvas)

	var right_panel := PanelContainer.new()
	var rsb := UIKit.style_pad(Color(0, 0, 0, 0), UIKit.BORDER, 0, 0, 24, 22)
	rsb.border_width_left = 1
	right_panel.add_theme_stylebox_override("panel", rsb)
	right_panel.custom_minimum_size.x = 360
	root.add_child(right_panel)
	var rv := UIKit.vbox(16)
	right_panel.add_child(rv)
	focus_card = PanelContainer.new()
	focus_card.add_theme_stylebox_override("panel", UIKit.style(UIKit.PANEL, UIKit.BORDER_STRONG, 1, 2, 20))
	rv.add_child(focus_card)
	focus_text = UIKit.rich("", Vector2(270, 0))
	focus_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	focus_card.add_child(focus_text)
	var th := UIKit.hbox(8)
	rv.add_child(th)
	th.add_child(UIKit.caps("Totais da árvore"))
	th.add_child(UIKit.spacer())
	totals_hint = UIKit.caps("", UIKit.ACCENT, 12)
	th.add_child(totals_hint)
	totals_box = UIKit.vbox(10)
	rv.add_child(totals_box)

	side.add_child(UIKit.caps("Pontos livres"))
	points_big = UIKit.rich("", Vector2(250, 0))
	side.add_child(points_big)
	points_label = UIKit.rich("", Vector2(250, 0))
	side.add_child(points_label)

	var search_row := UIKit.hbox(6)
	side.add_child(search_row)
	search_edit = LineEdit.new()
	search_edit.placeholder_text = "Buscar nó (ex.: fogo, crítico, vida)…"
	search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search_edit.clear_button_enabled = true
	search_edit.text_changed.connect(set_search)
	search_row.add_child(search_edit)
	search_info = UIKit.label("", 13, UIKit.TEXT_DIM)
	side.add_child(search_info)

	var btn_row := UIKit.hbox(6)
	side.add_child(btn_row)
	var center_btn := UIKit.button("Centralizar", func(): canvas.focus_on_start(true))
	center_btn.tooltip_text = "Volta a câmera para o ponto de partida da classe."
	btn_row.add_child(center_btn)
	var fit_btn := UIKit.button("Ver tudo", func(): canvas.fit_all())
	btn_row.add_child(fit_btn)
	reset_btn = UIKit.button("Resetar árvore", _on_reset_pressed)
	btn_row.add_child(reset_btn)

	msg_label = UIKit.label("", 13, UIKit.BAD)
	msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_label.custom_minimum_size.x = SIDE_W - 30
	side.add_child(msg_label)

	var help := UIKit.label("Arraste para mover · scroll para zoom · clique aloca (nó distante aloca o caminho) · clique direito reembolsa.", 13, UIKit.TEXT_DIM)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size.x = SIDE_W - 30
	side.add_child(help)

	side.add_child(UIKit.caps("Afinidade"))
	aff_label = UIKit.rich("", Vector2(SIDE_W - 30, 0))
	side.add_child(aff_label)

	side.add_child(HSeparator.new())
	asc_box = UIKit.vbox(6)
	side.add_child(asc_box)
	refresh()

# ================================================================== refresh
func refresh() -> void:
	if canvas == null:
		return
	var chr: Dictionary = GameState.chr
	class_id = chr["class"]
	start_id = PassiveTree.start_node(class_id)
	var tree: Array = chr.tree
	# saneia saves antigos (ids removidos/desconectados não podem prender pontos)
	var valid: Array = PassiveTree.valid_subset(tree, class_id)
	if valid.size() != tree.size():
		tree.clear()
		tree.append_array(valid)
	alloc_set = {start_id: true}
	for id in tree:
		alloc_set[id] = true
	avail_set = PassiveTree.available(tree, class_id)

	var free: int = GameState.passive_points_free()
	var cost_txt := "grátis até o nível %d" % FREE_RESPEC_LEVEL
	if refund_cost() > 0:
		cost_txt = "custa 1 %s por nó (você tem %d)" % [DB.CURRENCIES.lagrima.name, GameState.currency("lagrima")]
	points_big.text = "[font_size=52][color=%s][b]%d[/b][/color][/font_size]  [color=%s]de %d[/color]" % [
		UIKit.hex(UIKit.ACCENT if free > 0 else UIKit.TEXT_DIM), free, UIKit.hex(UIKit.TEXT_2), GameState.passive_points_total()]
	points_big.add_theme_font_override("bold_font", UIKit.font("cond"))
	var tot: int = maxi(1, GameState.passive_points_total())
	var filled: int = int(round(20.0 * free / tot))
	points_label.text = "[color=%s]%s[/color][color=#2a2e38]%s[/color]\n[color=%s]%d alocados · reembolso %s.[/color]" % [UIKit.hex(UIKit.ACCENT), "▬".repeat(filled), "▬".repeat(20 - filled),
		UIKit.hex(UIKit.TEXT_DIM), tree.size(), cost_txt]
	show_focus(canvas.hover if canvas != null else "")
	reset_btn.disabled = tree.is_empty()
	reset_btn.tooltip_text = "Reembolsa todos os %d nós. %s" % [tree.size(), _reset_cost_text()]

	_refresh_affinity(tree)
	_refresh_ascendancy(chr)
	if _last_class != class_id:
		_last_class = class_id
		canvas.focus_on_start(false)
	canvas.on_state_changed()

## Cartão do nó em foco + totais da árvore (coluna da direita, design). Sem nó: mostra o resumo.
func show_focus(id: String) -> void:
	if focus_text == null:
		return
	var nodes: Dictionary = PassiveTree.nodes()
	if id == "" or not nodes.has(id):
		focus_text.text = "[color=%s]Passe o mouse num nó para ver o que ele dá, quanto custa e o que muda nos seus números.[/color]" % UIKit.hex(UIKit.TEXT_2)
		focus_card.add_theme_stylebox_override("panel", UIKit.style(UIKit.PANEL, UIKit.BORDER_STRONG, 1, 2, 20))
		totals_hint.text = ""
		_fill_totals([], false)
		return
	var n: Dictionary = nodes[id]
	var col: Color = PassiveTree.AFF_COLORS.get(n.aff, UIKit.TEXT)
	focus_card.add_theme_stylebox_override("panel", UIKit.style(UIKit.PANEL, col, 1, 2, 20))
	focus_text.text = tooltip_bbcode(id)
	var tree: Array = GameState.chr.tree
	var new_tree: Array = tree.duplicate()
	if tree.has(id):
		new_tree.erase(id)
		totals_hint.text = "SE REEMBOLSAR"
	else:
		new_tree.append_array(PassiveTree.path_to(tree, id, class_id))
		totals_hint.text = "SE ALOCAR"
	_fill_totals(new_tree, true)

func _fill_totals(new_tree: Array, compare: bool) -> void:
	UIKit.clear(totals_box)
	var chr: Dictionary = GameState.chr
	var s0: Dictionary = GameState.summary(GameState.build_stats())
	var s1: Dictionary = s0
	if compare:
		var old: Array = chr.tree
		chr.tree = new_tree
		s1 = GameState.summary(GameState.build_stats())
		chr.tree = old
	for row in [["life", "Vida", "int", UIKit.LIFE], ["es", "Escudo de energia", "int", Color("6cb6ff")], ["armor", "Armadura", "int", UIKit.TEXT],
			["evasion", "Esquiva", "pct", UIKit.TEXT], ["crit_chance", "Chance de crítico", "pct1", UIKit.TEXT], ["cooldown", "Recuperação de ciclo", "frac", UIKit.TEXT],
			["res_fire", "Res. fogo", "pct", UIKit.TEXT], ["move_speed", "Movimento", "speed", UIKit.TEXT]]:
		var a: float = float(s0.get(row[0], 0.0))
		var b: float = float(s1.get(row[0], 0.0))
		var h := UIKit.hbox(8)
		var nl := UIKit.label(row[1], 16, UIKit.TEXT_2)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nl)
		if absf(a - b) > 0.005:
			var d := b - a
			h.add_child(UIKit.num(("+" if d > 0 else "") + _fmt_summary(row[2], d), 15, UIKit.GOOD if d > 0 else UIKit.BAD))
		h.add_child(UIKit.num(_fmt_summary(row[2], a), 19, row[3]))
		totals_box.add_child(h)
	var attrs := UIKit.hbox(8)
	var al := UIKit.label("For · Des · Int", 16, UIKit.TEXT_2)
	al.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	attrs.add_child(al)
	attrs.add_child(UIKit.num("%d · %d · %d" % [int(s0["str"]), int(s0["dex"]), int(s0["int"])], 19))
	totals_box.add_child(attrs)

func _refresh_affinity(tree: Array) -> void:
	var aff: Dictionary = PassiveTree.affinity_for(tree)
	if aff.is_empty():
		aff_label.text = "[color=%s]Nenhum aglomerado alocado. Cada nó puxa as cartas e Boons da run para o tema dele (pequeno 1, notável 2, keystone 3).[/color]" % UIKit.hex(UIKit.TEXT_DIM)
		return
	var keys: Array = aff.keys()
	keys.sort_custom(func(a, b): return int(aff[a]) > int(aff[b]) or (int(aff[a]) == int(aff[b]) and str(a) < str(b)))
	var total := 0
	for k in keys:
		total += int(aff[k])
	var parts: PackedStringArray = []
	for k in keys:
		var col: Color = PassiveTree.AFF_COLORS.get(k, UIKit.TEXT)
		parts.append("[color=%s]■ %s[/color] [b]%d[/b] [color=%s](%d%%)[/color]" % [UIKit.hex(col), PassiveTree.AFF_NAMES.get(k, k), int(aff[k]), UIKit.hex(UIKit.TEXT_DIM), int(round(100.0 * int(aff[k]) / maxf(1.0, total)))])
	aff_label.text = "   ".join(parts) + "\n[color=%s]30%% das cartas de level-up seguem esta Afinidade.[/color]" % UIKit.hex(UIKit.TEXT_DIM)

func _refresh_ascendancy(chr: Dictionary) -> void:
	UIKit.clear(asc_box)
	var cd: Dictionary = DB.CLASSES[class_id]
	var asc_points: int = int(chr.asc_points)
	var asc_id: String = chr.ascendancy
	asc_box.add_child(UIKit.label("ASCENDÊNCIA", 15, UIKit.ACCENT))
	var info := UIKit.rich("", Vector2(SIDE_W - 30, 0))
	if asc_id == "":
		if asc_points >= 1:
			info.text = "[color=%s]Liberada![/color] Abra a árvore e escolha uma das duas Ascendências da classe %s." % [UIKit.hex(UIKit.GOOD), cd.name]
		else:
			info.text = "[color=%s]Bloqueada.[/color] Cada chefe de bioma derrotado dá %d pontos de Ascendência (máx. %d)." % [UIKit.hex(UIKit.BAD), DB.ASC_POINTS_PER_BOSS, DB.ASC_MAX_POINTS]
	else:
		var ad: Dictionary = DB.ASCENDANCIES[asc_id]
		var free: int = GameState.asc_points_free()
		var names: PackedStringArray = []
		for n in ad.nodes:
			if chr.asc_nodes.has(n.id) and n.type != "small":
				names.append(n.name)
		info.text = "[b][color=%s]%s[/color][/b]  ·  [color=%s]%d ponto(s) livre(s)[/color] · %d/%d\n%s" % [
			UIKit.hex(cd.color), ad.name, UIKit.hex(UIKit.GOOD if free > 0 else UIKit.TEXT_DIM), free, asc_points, DB.ASC_MAX_POINTS,
			", ".join(names) if not names.is_empty() else "[color=%s]Nenhum notável ainda.[/color]" % UIKit.hex(UIKit.TEXT_DIM)]
	asc_box.add_child(info)
	var b := UIKit.button("Abrir árvore de Ascendência", open_asc_panel)
	b.custom_minimum_size.y = 38
	asc_box.add_child(b)

## Janela da árvore de Ascendência (cada Ascendência da classe tem a sua).
var asc_panel: AscPanel

func open_asc_panel() -> void:
	if asc_panel != null and is_instance_valid(asc_panel):
		asc_panel.queue_free()
	asc_panel = AscPanel.new()
	asc_panel.screen = self
	var ascs: Array = DB.CLASSES[class_id].ascendancies
	asc_panel.view = GameState.chr.ascendancy if GameState.chr.ascendancy != "" else ascs[0]
	add_child(asc_panel)

func close_asc_panel() -> void:
	if asc_panel != null and is_instance_valid(asc_panel):
		asc_panel.queue_free()
	asc_panel = null

# ================================================================== ações (públicas; usadas pela UI e pelos testes)
## Custo em Lágrimas para reembolsar 1 nó (0 até o nível 20).
func refund_cost() -> int:
	return 0 if int(GameState.chr.level) <= FREE_RESPEC_LEVEL else 1

func _reset_cost_text() -> String:
	var n: int = GameState.chr.tree.size()
	if refund_cost() == 0:
		return "Grátis até o nível %d." % FREE_RESPEC_LEVEL
	return "Custa %d × %s (você tem %d)." % [n * refund_cost(), DB.CURRENCIES.lagrima.name, GameState.currency("lagrima")]

## Aloca o nó; se estiver distante, aloca o caminho mais curto inteiro (se houver pontos).
func allocate(id: String) -> bool:
	var chr: Dictionary = GameState.chr
	var tree: Array = chr.tree
	if tree.has(id):
		return cycle_attr(id)
	var path: Array = PassiveTree.path_to(tree, id, chr["class"])
	if path.is_empty():
		return false
	var free: int = GameState.passive_points_free()
	if path.size() > free:
		flash("Pontos insuficientes: o caminho custa %d e você tem %d." % [path.size(), free])
		return false
	for p in path:
		tree.append(p)
	flash("")
	GameState.commit()
	return true

## Reembolsa um nó (grátis até o nível 20; depois 1 Lágrima de Arrependimento).
func refund(id: String) -> bool:
	var chr: Dictionary = GameState.chr
	var tree: Array = chr.tree
	if not tree.has(id):
		return false
	if not PassiveTree.can_refund(tree, id, chr["class"]):
		flash("Não dá para reembolsar: outros nós alocados dependem deste.")
		return false
	var cost: int = refund_cost()
	if cost > 0 and not GameState.spend_currency("lagrima", cost):
		flash("Sem %s (reembolso é grátis só até o nível %d)." % [DB.CURRENCIES.lagrima.name, FREE_RESPEC_LEVEL])
		return false
	tree.erase(id)
	chr.respecs = int(chr.get("respecs", 0)) + 1
	flash("")
	GameState.commit()
	return true

## Reembolsa a árvore inteira com as mesmas regras de custo (por nó).
func reset_tree() -> bool:
	var chr: Dictionary = GameState.chr
	var tree: Array = chr.tree
	if tree.is_empty():
		return false
	var cost: int = refund_cost() * tree.size()
	if cost > 0 and not GameState.spend_currency("lagrima", cost):
		flash("Resetar custa %d × %s e você tem %d." % [cost, DB.CURRENCIES.lagrima.name, GameState.currency("lagrima")])
		return false
	tree.clear()
	chr.respecs = int(chr.get("respecs", 0)) + 1
	flash("")
	GameState.commit()
	return true

## Escolhe (ou troca) a Ascendência ativa. Trocar é grátis: cada Ascendência guarda os próprios nós.
func choose_ascendancy(asc_id: String) -> bool:
	var chr: Dictionary = GameState.chr
	if chr.ascendancy == asc_id or int(chr.asc_points) < 1:
		return false
	if not DB.CLASSES[chr["class"]].ascendancies.has(asc_id):
		return false
	chr.ascendancy = asc_id
	GameState.commit()
	return true

## Ascendência (da classe atual) dona do nó, ou "".
func asc_of_node(node_id: String) -> String:
	for aid in DB.CLASSES[GameState.chr["class"]].ascendancies:
		for n in DB.ASCENDANCIES[aid].nodes:
			if n.id == node_id:
				return aid
	return ""

## Motivo para não alocar o nó ("" = pode).
func asc_alloc_reason(node_id: String) -> String:
	var chr: Dictionary = GameState.chr
	var aid: String = asc_of_node(node_id)
	if aid == "":
		return "Nó de outra classe."
	if chr.asc_nodes.has(node_id):
		return "Já alocado."
	var n: Dictionary = GameState.asc_node_def(node_id)
	if n.parent != "" and not chr.asc_nodes.has(n.parent):
		return "Aloque %s antes." % GameState.asc_node_def(n.parent).name
	if GameState.asc_points_free_for(aid) <= 0:
		return "Sem pontos de Ascendência: derrote outro chefe de bioma."
	return ""

## Aloca um nó de Ascendência (o pai precisa estar alocado). Sem Ascendência ativa, a do nó vira a ativa.
func allocate_asc(node_id: String) -> bool:
	var chr: Dictionary = GameState.chr
	if asc_alloc_reason(node_id) != "":
		return false
	if chr.ascendancy == "":
		chr.ascendancy = asc_of_node(node_id)
	chr.asc_nodes.append(node_id)
	GameState.commit()
	return true

## Reembolsa um nó de Ascendência sem filhos alocados (mesma regra de custo da árvore).
func refund_asc(node_id: String) -> bool:
	var chr: Dictionary = GameState.chr
	if not chr.asc_nodes.has(node_id) or asc_of_node(node_id) == "":
		return false
	for n in DB.ASCENDANCIES[asc_of_node(node_id)].nodes:
		if n.parent == node_id and chr.asc_nodes.has(n.id):
			flash("Reembolse primeiro os nós acima deste.")
			return false
	var cost: int = refund_cost()
	if cost > 0 and not GameState.spend_currency("lagrima", cost):
		flash("Sem %s para reembolsar." % DB.CURRENCIES.lagrima.name)
		return false
	chr.asc_nodes.erase(node_id)
	GameState.commit()
	return true

## Troca o atributo de um nó de atributo alocado (Força → Destreza → Inteligência). Grátis.
func cycle_attr(id: String) -> bool:
	var chr: Dictionary = GameState.chr
	var nodes: Dictionary = PassiveTree.nodes()
	if not chr.tree.has(id) or not nodes.has(id) or nodes[id].type != "attr":
		return false
	if not chr.has("tree_attr"):
		chr["tree_attr"] = {}
	chr.tree_attr[id] = PassiveTree.next_attr(PassiveTree.attr_choice(nodes[id], chr.tree_attr))
	GameState.commit()
	return true

## Destaca no canvas os nós que batem com o texto. Devolve quantos bateram.
func set_search(text: String) -> int:
	var found: Array = PassiveTree.search(text)
	var active: bool = text.strip_edges() != ""
	if search_edit.text != text:
		search_edit.text = text
	search_info.text = ("%d nó(s) encontrado(s)" % found.size()) if active else ""
	canvas.set_matches(found, active)
	return found.size()

func flash(msg: String) -> void:
	if msg_label != null:
		msg_label.text = msg

func _on_reset_pressed() -> void:
	var d := ConfirmationDialog.new()
	d.title = "Resetar árvore"
	d.dialog_text = "Reembolsar todos os %d nós alocados?\n%s" % [GameState.chr.tree.size(), _reset_cost_text()]
	d.confirmed.connect(func(): reset_tree())
	d.visibility_changed.connect(func():
		if not d.visible:
			d.queue_free())
	add_child(d)
	d.popup_centered()

# ================================================================== tooltip / prévia
func _fmt_summary(kind: String, v: float) -> String:
	match kind:
		"pct":
			return "%d%%" % int(round(v))
		"pct1":
			return "%.1f%%" % v
		"frac":
			return "%d%%" % int(round(v * 100.0))
		"speed":
			return "%.2f m/s" % v
	return "%d" % int(round(v))

func _stat_total(sb: StatBlock, stat: String, kind: String) -> float:
	match kind:
		"inc":
			return sb.i(stat)
		"more":
			return sb.m(stat)
	return sb.f(stat)

func _fmt_total(stat: String, kind: String, v: float) -> String:
	var def: Dictionary = DB.STATS.get(stat, {"fmt": "flat"})
	if def.fmt == "flag":
		return "ativo" if v >= 1.0 else "inativo"
	match kind:
		"inc":
			return "%+d%%" % int(round(v * 100.0))
		"more":
			return "×%.2f" % v
	var num: String = str(int(round(v))) if is_equal_approx(v, round(v)) else "%.1f" % v
	return num + ("%" if def.fmt == "pct" else "")

## Linhas BBCode com o que muda ao trocar a árvore atual por `new_tree` (changed = ids adicionados/removidos).
func preview_lines(new_tree: Array, changed: Array) -> PackedStringArray:
	var chr: Dictionary = GameState.chr
	var old_tree: Array = chr.tree
	var sb0: StatBlock = GameState.build_stats()
	var s0: Dictionary = GameState.summary(sb0)
	chr.tree = new_tree
	var sb1: StatBlock = GameState.build_stats()
	var s1: Dictionary = GameState.summary(sb1)
	chr.tree = old_tree

	var out: PackedStringArray = []
	for row in SUMMARY_ROWS:
		var a: float = float(s0.get(row[0], 0.0))
		var b: float = float(s1.get(row[0], 0.0))
		if absf(a - b) < 0.005:
			continue
		out.append("%s: %s → [color=%s][b]%s[/b][/color]" % [row[1], _fmt_summary(row[2], a), UIKit.hex(UIKit.GOOD if b > a else UIKit.BAD), _fmt_summary(row[2], b)])
	var done: Dictionary = {}
	var nodes: Dictionary = PassiveTree.nodes()
	for id in changed:
		if not nodes.has(id):
			continue
		for m in nodes[id].mods:
			var key: String = "%s|%s" % [m.stat, m.kind]
			if done.has(key) or (SUMMARY_STATS.has(m.stat) and m.kind != "more"):
				continue
			done[key] = true
			var a: float = _stat_total(sb0, m.stat, m.kind)
			var b: float = _stat_total(sb1, m.stat, m.kind)
			if is_equal_approx(a, b):
				continue
			var def: Dictionary = DB.STATS.get(m.stat, {"name": m.stat, "fmt": "flat"})
			var suffix := ""
			if m.kind == "inc":
				suffix = " (Aumentado)"
			elif m.kind == "more":
				suffix = " (Mais)"
			var good: bool = b > a
			if m.stat == "damage_taken":
				good = b < a
			out.append("%s%s: %s → [color=%s][b]%s[/b][/color]" % [def.name, suffix, _fmt_total(m.stat, m.kind, a), UIKit.hex(UIKit.GOOD if good else UIKit.BAD), _fmt_total(m.stat, m.kind, b)])
	return out

## Tooltip completo de um nó (BBCode): mods, estado, custo do caminho e prévia do que muda.
func tooltip_bbcode(id: String) -> String:
	var nodes: Dictionary = PassiveTree.nodes()
	if not nodes.has(id):
		return ""
	var n: Dictionary = nodes[id]
	var chr: Dictionary = GameState.chr
	var tree: Array = chr.tree
	var dim: String = UIKit.hex(UIKit.TEXT_DIM)
	var col: Color = PassiveTree.AFF_COLORS.get(n.aff, UIKit.TEXT)
	var title_col: Color = UIKit.TEXT
	if n.type == "notable":
		title_col = UIKit.ACCENT
	elif n.type == "keystone":
		title_col = Color(1.0, 0.45, 0.35)
	var lines: PackedStringArray = []
	lines.append("[b][color=%s]%s[/color][/b]" % [UIKit.hex(title_col), n.name])
	if n.type == "start":
		lines.append("[color=%s]%s[/color]" % [dim, n.desc])
		if id == start_id:
			lines.append("[color=%s]Seu ponto de partida — sempre conectado.[/color]" % UIKit.hex(UIKit.GOOD))
		else:
			lines.append("[color=%s]Partida de outra classe: não pode ser alocado nem atravessado.[/color]" % dim)
		return "\n".join(lines)
	lines.append("[color=%s]%s[/color]  ·  Afinidade: [color=%s]%s[/color] +%d" % [dim, PassiveTree.TYPE_NAMES.get(n.type, ""), UIKit.hex(col), PassiveTree.AFF_NAMES.get(n.aff, n.aff), int(PassiveTree.TYPE_WEIGHT.get(n.type, 1))])
	if n.type == "keystone":
		lines.append(n.desc)
	if n.type == "attr":
		var ch: String = PassiveTree.attr_choice(n, chr.get("tree_attr", {}))
		lines.append("+%d [color=%s]%s[/color]" % [int(n.attr_value), UIKit.hex(DB.ATTR_COLORS[ch]), DB.ATTR_NAMES[ch]])
		lines.append("[color=%s]Estrada de atributo: escolha Força, Destreza ou Inteligência.%s[/color]" % [dim, " Clique para trocar (grátis)." if tree.has(id) else ""])
	for m in (n.mods if n.type != "attr" else []):
		var mt: String = DB.mod_text(m)
		if m.kind == "more":
			mt = "[color=%s]%s[/color]" % [UIKit.hex(UIKit.ACCENT), mt]
		if not (n.type == "keystone" and DB.STATS.get(m.stat, {}).get("fmt", "") == "flag"):
			lines.append("• " + mt)
	lines.append("")

	var changed: Array = []
	var new_tree: Array = tree.duplicate()
	var header := ""
	if tree.has(id):
		lines.append("[color=%s]✔ Alocado[/color]" % UIKit.hex(UIKit.GOOD))
		if PassiveTree.can_refund(tree, id, class_id):
			var cost: int = refund_cost()
			lines.append("[color=%s]Clique direito: reembolsar (%s).[/color]" % [dim, "grátis" if cost == 0 else "1 %s" % DB.CURRENCIES.lagrima.name])
			new_tree.erase(id)
			changed = [id]
			header = "Se reembolsar:"
		else:
			lines.append("[color=%s]Não pode ser reembolsado agora: outros nós dependem dele.[/color]" % dim)
	else:
		var path: Array = PassiveTree.path_to(tree, id, class_id)
		var free: int = GameState.passive_points_free()
		if path.is_empty():
			lines.append("[color=%s]Inalcançável.[/color]" % UIKit.hex(UIKit.BAD))
		else:
			var ok: bool = path.size() <= free
			if path.size() == 1:
				lines.append("[color=%s]Clique para alocar — 1 ponto (você tem %d).[/color]" % [UIKit.hex(UIKit.GOOD if ok else UIKit.BAD), free])
				header = "Se alocar:"
			else:
				lines.append("[color=%s]Caminho: %d pontos (você tem %d). %s[/color]" % [UIKit.hex(UIKit.GOOD if ok else UIKit.BAD), path.size(), free, "Clique para alocar o caminho inteiro." if ok else "Pontos insuficientes."])
				header = "Se alocar o caminho (%d nós):" % path.size()
			new_tree.append_array(path)
			changed = path
	if not changed.is_empty():
		var prev: PackedStringArray = preview_lines(new_tree, changed)
		lines.append("[color=%s]%s[/color]" % [UIKit.hex(UIKit.ACCENT), header])
		if prev.is_empty():
			lines.append("[color=%s]Sem mudança nos números do hub (efeito só dentro da run).[/color]" % dim)
		else:
			for p in prev:
				lines.append("  " + p)
	return "\n".join(lines)

# ================================================================== canvas
class TreeCanvas extends Control:
	const ZOOM_MIN := 0.3
	const ZOOM_MAX := 2.2
	const RADIUS := {"start": 19.0, "attr": 8.0, "small": 10.0, "notable": 15.0, "keystone": 22.0}
	const BG := Color(0.05, 0.055, 0.07)

	var screen: Control
	var cam := Vector2.ZERO          # ponto da árvore no centro do canvas
	var cam_target := Vector2.ZERO
	var cam_anim := false
	var zoom := 0.85
	var zoom_target := 0.85
	var zoom_anchor := Vector2.ZERO  # posição de tela que fica fixa durante o zoom
	var hover := ""
	var path: Array = []
	var path_edges: Dictionary = {}
	var matches: Dictionary = {}
	var search_active := false
	var tip: PanelContainer
	var tip_text: RichTextLabel
	var _dragging := false
	var _moved := false
	var _press_pos := Vector2.ZERO
	var _mouse := Vector2(-9999, -9999)
	var _t := 0.0

	func _ready() -> void:
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(300, 300)
		mouse_default_cursor_shape = Control.CURSOR_DRAG
		tip = PanelContainer.new()
		tip.add_theme_stylebox_override("panel", UIKit.style(Color(0.03, 0.03, 0.04, 0.97), UIKit.ACCENT, 1, 4, 10))
		tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tip.visible = false
		tip_text = UIKit.rich("", Vector2(340, 0))
		tip_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tip.add_child(tip_text)
		add_child(tip)
		resized.connect(queue_redraw)
		mouse_exited.connect(_on_mouse_exit)

	func to_screen(p: Vector2) -> Vector2:
		return size * 0.5 + (p - cam) * zoom

	func to_tree(s: Vector2) -> Vector2:
		return (s - size * 0.5) / zoom + cam

	func focus_on_start(animate: bool) -> void:
		var nodes: Dictionary = PassiveTree.nodes()
		var target: Vector2 = nodes[screen.start_id].pos * 1.35 if nodes.has(screen.start_id) else Vector2.ZERO
		zoom_target = 0.85
		zoom_anchor = size * 0.5
		if animate:
			cam_target = target
			cam_anim = true
		else:
			cam = target
			cam_anim = false
			zoom = zoom_target
		queue_redraw()

	func fit_all() -> void:
		cam_target = Vector2.ZERO
		cam_anim = true
		zoom_anchor = size * 0.5
		zoom_target = clampf(minf(size.x, size.y) / 1760.0, ZOOM_MIN, ZOOM_MAX)

	func set_matches(ids: Array, active: bool) -> void:
		matches = {}
		for id in ids:
			matches[id] = true
		search_active = active
		queue_redraw()

	## Chamado pela tela depois de refresh(): recalcula hover/caminho/tooltip.
	func on_state_changed() -> void:
		_set_hover(hover, true)
		queue_redraw()

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		var redraw := false
		if absf(zoom - zoom_target) > 0.0005:
			var before: Vector2 = to_tree(zoom_anchor)
			zoom = lerpf(zoom, zoom_target, 1.0 - exp(-delta * 16.0))
			if absf(zoom - zoom_target) < 0.002:
				zoom = zoom_target
			if not cam_anim:
				cam += before - to_tree(zoom_anchor)
			redraw = true
		if cam_anim:
			cam = cam.lerp(cam_target, 1.0 - exp(-delta * 12.0))
			if cam.distance_to(cam_target) < 0.5:
				cam = cam_target
				cam_anim = false
			redraw = true
		if search_active:
			_t += delta
			redraw = true
		if redraw:
			if not _dragging:
				_set_hover(_node_at(_mouse), false)
			queue_redraw()
		if tip.visible:
			_place_tip()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event
			_mouse = mb.position
			if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
				var f: float = 1.15 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15
				zoom_target = clampf(zoom_target * f, ZOOM_MIN, ZOOM_MAX)
				zoom_anchor = mb.position
				cam_anim = false
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_MIDDLE:
				if mb.pressed:
					_dragging = true
					_moved = false
					_press_pos = mb.position
					cam_anim = false
				else:
					var was_click: bool = _dragging and not _moved and mb.button_index == MOUSE_BUTTON_LEFT
					_dragging = false
					if was_click:
						var id: String = _node_at(mb.position)
						if id != "":
							screen.allocate(id)
					_set_hover(_node_at(mb.position), true)
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
				var id: String = _node_at(mb.position)
				if id != "":
					screen.refund(id)
				accept_event()
		elif event is InputEventMouseMotion:
			var mm: InputEventMouseMotion = event
			_mouse = mm.position
			if _dragging:
				if not _moved and mm.position.distance_to(_press_pos) > 5.0:
					_moved = true
					_set_hover("", false)
				if _moved:
					cam -= mm.relative / zoom
					queue_redraw()
			else:
				_set_hover(_node_at(mm.position), false)

	func _on_mouse_exit() -> void:
		_mouse = Vector2(-9999, -9999)
		if not _dragging:
			_set_hover("", false)

	func _node_at(p: Vector2) -> String:
		var nodes: Dictionary = PassiveTree.nodes()
		var best := ""
		var best_d := INF
		for id in nodes:
			var n: Dictionary = nodes[id]
			var d: float = to_screen(n.pos).distance_to(p)
			var r: float = maxf(float(RADIUS[n.type]) * zoom + 4.0, 9.0)
			if d <= r and d < best_d:
				best_d = d
				best = id
		return best

	func _set_hover(id: String, force: bool) -> void:
		if id == hover and not force:
			return
		hover = id
		path = []
		path_edges = {}
		var nodes: Dictionary = PassiveTree.nodes()
		if id != "" and nodes.has(id) and not screen.alloc_set.has(id):
			var tree: Array = GameState.chr.tree
			path = PassiveTree.path_to(tree, id, screen.class_id)
			var prev := ""
			for p in path:
				if prev == "":
					for l in nodes[p].links:
						if screen.alloc_set.has(l):
							path_edges[_edge_key(p, l)] = true
							break
				else:
					path_edges[_edge_key(prev, p)] = true
				prev = p
		# design: o nó em foco aparece no cartão da coluna da direita (sem dica flutuante)
		tip.visible = false
		screen.show_focus(id)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if id != "" else Control.CURSOR_DRAG
		queue_redraw()

	func _place_tip() -> void:
		var ts: Vector2 = tip.get_combined_minimum_size()
		tip.size = ts
		var p: Vector2 = _mouse + Vector2(22, 18)
		if p.x + ts.x > size.x - 6.0:
			p.x = _mouse.x - ts.x - 18.0
		if p.y + ts.y > size.y - 6.0:
			p.y = size.y - ts.y - 6.0
		tip.position = Vector2(maxf(6.0, p.x), maxf(6.0, p.y))

	static func _edge_key(a: String, b: String) -> String:
		return a + "|" + b if a < b else b + "|" + a

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), BG)
		if screen == null:
			return
		var nodes: Dictionary = PassiveTree.nodes()
		var alloc: Dictionary = screen.alloc_set
		var avail: Dictionary = screen.avail_set
		var font: Font = get_theme_default_font()
		var view := Rect2(Vector2(-80, -80), size + Vector2(160, 160))

		# rótulos de região e de aglomerado (atrás de tudo)
		if font != null:
			for r in PassiveTree.regions():
				var rp: Vector2 = to_screen(r.pos * 0.62)
				var rc: Color = DB.ATTR_COLORS.get(r.attr, UIKit.TEXT)
				var fs: int = clampi(int(30.0 * zoom), 12, 46)
				draw_string(font, rp + Vector2(-200, fs * 0.35), r.label, HORIZONTAL_ALIGNMENT_CENTER, 400, fs, Color(rc.r, rc.g, rc.b, 0.16))
			if zoom >= 0.42:
				for c in PassiveTree.clusters():
					if c.id == "hub":
						continue
					var cp: Vector2 = to_screen(c.pos + Vector2(0, -PassiveTree.RING_R - 24.0))
					if not view.has_point(cp):
						continue
					var cc: Color = PassiveTree.AFF_COLORS.get(c.aff, UIKit.TEXT)
					var fs2: int = clampi(int(17.0 * zoom), 10, 26)
					draw_string(font, cp + Vector2(-150, 0), c.name.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 300, fs2, Color(cc.r, cc.g, cc.b, 0.6))

		# links
		for id in nodes:
			var n: Dictionary = nodes[id]
			var a: Vector2 = to_screen(n.pos)
			for l in n.links:
				if str(l) < str(id):
					continue
				var b: Vector2 = to_screen(nodes[l].pos)
				if not view.has_point(a) and not view.has_point(b):
					continue
				var col := Color(0.24, 0.25, 0.3)
				var w := 2.0
				if path_edges.has(_edge_key(id, l)):
					col = Color(0.55, 1.0, 0.6) if path.size() <= GameState.passive_points_free() else Color(1.0, 0.45, 0.4)
					w = 3.5
				elif alloc.has(id) and alloc.has(l):
					col = Color(0.95, 0.78, 0.38)
					w = 3.5
				elif alloc.has(id) or alloc.has(l):
					col = Color(0.42, 0.42, 0.46)
				if search_active:
					col.a = 0.45
				draw_line(a, b, col, maxf(1.0, w * zoom), true)

		# nós
		var pulse: float = 0.5 + 0.5 * sin(_t * 5.0)
		for id in nodes:
			var n: Dictionary = nodes[id]
			var p: Vector2 = to_screen(n.pos)
			if not view.has_point(p):
				continue
			var r: float = float(RADIUS[n.type]) * zoom
			var base: Color = PassiveTree.AFF_COLORS.get(n.aff, UIKit.TEXT)
			if n.type == "attr":
				base = DB.ATTR_COLORS[PassiveTree.attr_choice(n, GameState.chr.get("tree_attr", {}))]
			var fill: Color
			var border: Color
			var bw: float = maxf(1.0, 2.0 * zoom)
			if n.type == "start":
				var own: bool = id == screen.start_id
				var sc: Color = UIKit.TEXT
				for r2 in PassiveTree.regions():
					if PassiveTree.START_BY_ATTR[r2.attr] == id:
						sc = DB.ATTR_COLORS.get(r2.attr, UIKit.TEXT)
				fill = sc if own else sc.darkened(0.7)
				border = Color.WHITE if own else sc.darkened(0.4)
				bw = maxf(1.5, 3.0 * zoom)
			elif alloc.has(id):
				fill = base
				border = Color(1.0, 0.95, 0.8)
				bw = maxf(1.5, 2.5 * zoom)
			elif avail.has(id):
				fill = base.darkened(0.62)
				border = base.lightened(0.25)
			else:
				fill = Color(0.09, 0.095, 0.115).lerp(base, 0.1)
				border = base.darkened(0.5)
			var dimmed: bool = search_active and not matches.has(id)
			if dimmed:
				fill.a = 0.35
				border.a = 0.35
			if n.type == "attr":
				var sq := Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0)
				draw_rect(sq, fill)
				draw_rect(sq, border, false, bw)
			elif n.type == "keystone":
				var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
				draw_colored_polygon(pts, fill)
				pts.append(pts[0])
				draw_polyline(pts, border, bw * 1.3, true)
				var r3: float = r * 0.5
				var inner := PackedVector2Array([p + Vector2(0, -r3), p + Vector2(r3, 0), p + Vector2(0, r3), p + Vector2(-r3, 0), p + Vector2(0, -r3)])
				draw_polyline(inner, border, maxf(1.0, zoom), true)
			else:
				draw_circle(p, r, fill)
				draw_arc(p, r, 0.0, TAU, 28, border, bw, true)
				if n.type == "notable":
					draw_arc(p, r * 0.55, 0.0, TAU, 20, border, maxf(1.0, 1.5 * zoom), true)
			if avail.has(id) and not dimmed and GameState.passive_points_free() > 0:
				draw_arc(p, r + 3.0 * zoom + 1.0, 0.0, TAU, 28, Color(1, 1, 1, 0.22), 1.0, true)
			if search_active and matches.has(id):
				draw_arc(p, r + 4.0 + 3.0 * pulse, 0.0, TAU, 28, Color(1.0, 0.95, 0.3, 0.55 + 0.45 * pulse), 2.5, true)
			if id == hover:
				draw_arc(p, r + 3.0, 0.0, TAU, 28, Color.WHITE, 2.0, true)
			elif path.has(id):
				draw_arc(p, r + 3.0, 0.0, TAU, 28, Color(0.55, 1.0, 0.6, 0.9), 1.5, true)
			if font != null and zoom >= 0.7 and n.type != "small" and n.type != "attr":
				var fs3: int = clampi(int(12.0 * zoom), 9, 20)
				var tc: Color = UIKit.TEXT if alloc.has(id) or n.type == "keystone" else UIKit.TEXT_DIM
				if dimmed:
					tc.a = 0.4
				draw_string(font, p + Vector2(-110, r + fs3 + 3.0), n.name, HORIZONTAL_ALIGNMENT_CENTER, 220, fs3, tc)


# ================================================================== árvore de Ascendência
## Janela sobre a tela: abas das duas Ascendências da classe, canvas com a árvore pequena e painel do nó.
class AscPanel extends Control:
	## Posição de cada nó por índice na lista do DB (0–4 ramo A, 5–9 ramo B), em torno do centro do canvas.
	const LAYOUT := [Vector2(-80, 105), Vector2(-150, 30), Vector2(-160, -60), Vector2(-120, -140), Vector2(-60, -205),
		Vector2(80, 105), Vector2(150, 30), Vector2(160, -60), Vector2(120, -140), Vector2(60, -205)]
	const ROOT := Vector2(0, 185)
	const RADIUS := {"small": 13.0, "notable": 20.0, "capstone": 25.0}

	var screen: Control
	var view := ""
	var hover := ""
	var canvas: Control
	var tabs_box: HBoxContainer
	var info: RichTextLabel
	var pts_label: RichTextLabel
	var act_btn: Button
	var reset_btn: Button

	## Esc fecha a janela (sem deixar o hub voltar ao menu).
	func _unhandled_input(e: InputEvent) -> void:
		if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			Juice.play("back")
			screen.close_asc_panel()

	func _ready() -> void:
		add_to_group(Gamepad.OVERLAY_GROUP)
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_STOP
		var dim := ColorRect.new()
		dim.color = Color(0, 0, 0, 0.72)
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dim.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				screen.close_asc_panel())
		add_child(dim)
		var panel := UIKit.panel(UIKit.BG, UIKit.ACCENT)
		panel.custom_minimum_size = Vector2(980, 660)
		panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		panel.position = -panel.custom_minimum_size * 0.5
		add_child(panel)
		var v := UIKit.vbox(10)
		panel.add_child(v)
		var head := UIKit.hbox(12)
		v.add_child(head)
		head.add_child(UIKit.label("ASCENDÊNCIA · %s" % DB.CLASSES[GameState.chr["class"]].name.to_upper(), 18, UIKit.ACCENT))
		tabs_box = UIKit.hbox(6)
		head.add_child(tabs_box)
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(sp)
		pts_label = UIKit.rich("", Vector2(260, 0))
		head.add_child(pts_label)
		head.add_child(UIKit.button("Fechar", func(): screen.close_asc_panel(), 90))
		var body := UIKit.hbox(14)
		body.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(body)
		canvas = Control.new()
		canvas.custom_minimum_size = Vector2(560, 560)
		canvas.clip_contents = true
		canvas.mouse_filter = Control.MOUSE_FILTER_STOP
		canvas.draw.connect(_draw_tree)
		canvas.gui_input.connect(_canvas_input)
		canvas.mouse_exited.connect(func():
			hover = ""
			refresh())
		body.add_child(canvas)
		var side := UIKit.vbox(10)
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(side)
		info = UIKit.rich("", Vector2(360, 0))
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.size_flags_vertical = Control.SIZE_EXPAND_FILL
		side.add_child(info)
		act_btn = UIKit.button("", _on_activate)
		act_btn.custom_minimum_size.y = 40
		side.add_child(act_btn)
		reset_btn = UIKit.button("", _on_reset)
		side.add_child(reset_btn)
		var help := UIKit.label("Clique aloca · clique direito reembolsa · %d pontos por chefe de bioma (máx. %d)." % [DB.ASC_POINTS_PER_BOSS, DB.ASC_MAX_POINTS], 12, UIKit.TEXT_DIM)
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		side.add_child(help)
		GameState.changed.connect(refresh)
		refresh()

	func _nodes() -> Array:
		return DB.ASCENDANCIES[view].nodes

	func _center() -> Vector2:
		return canvas.size * 0.5 + Vector2(0, 10)

	func _pos(i: int) -> Vector2:
		return _center() + LAYOUT[i]

	func refresh() -> void:
		if not is_inside_tree():
			return
		var chr: Dictionary = GameState.chr
		UIKit.clear(tabs_box)
		for aid in DB.CLASSES[chr["class"]].ascendancies:
			var label: String = DB.ASCENDANCIES[aid].name + (" ✓" if chr.ascendancy == aid else "")
			var b := UIKit.button(label, func():
				view = aid
				hover = ""
				refresh(), 0)
			b.disabled = aid == view
			tabs_box.add_child(b)
		var free: int = GameState.asc_points_free_for(view)
		pts_label.text = "[right][color=%s][b]%d[/b] livre(s)[/color] · %d de %d pontos[/right]" % [UIKit.hex(UIKit.GOOD if free > 0 else UIKit.TEXT_DIM), free, int(chr.asc_points), DB.ASC_MAX_POINTS]
		var ad: Dictionary = DB.ASCENDANCIES[view]
		var lines: PackedStringArray = []
		var hn: Dictionary = GameState.asc_node_def(hover) if hover != "" else {}
		if hn.is_empty():
			lines.append("[b][font_size=22]%s[/font_size][/b]" % ad.name)
			lines.append("[color=%s]%s[/color]" % [UIKit.hex(UIKit.TEXT_DIM), ad.desc])
			lines.append("")
			for n in ad.nodes:
				if n.type != "small":
					var got: bool = chr.asc_nodes.has(n.id)
					lines.append("[color=%s]%s %s[/color]: %s" % [UIKit.hex(UIKit.ACCENT if got else UIKit.TEXT), "◆" if got else "◇", n.name, n.desc])
		else:
			var kind: String = {"small": "Passiva", "notable": "Notável de Ascendência", "capstone": "Ápice do ramo"}[hn.type]
			lines.append("[color=%s]%s[/color]" % [UIKit.hex(UIKit.TEXT_DIM), kind])
			lines.append("[b][font_size=22]%s[/font_size][/b]" % hn.name)
			lines.append(hn.desc)
			lines.append("")
			if chr.asc_nodes.has(hover):
				var cost: int = screen.refund_cost()
				lines.append("[color=%s]✔ Alocado. Clique direito: reembolsar (%s).[/color]" % [UIKit.hex(UIKit.GOOD), "grátis" if cost == 0 else "1 " + DB.CURRENCIES.lagrima.name])
			else:
				var why: String = screen.asc_alloc_reason(hover)
				lines.append("[color=%s]%s[/color]" % [UIKit.hex(UIKit.BAD if why != "" else UIKit.ACCENT), why if why != "" else "Custa 1 ponto · clique para alocar."])
		lines.append("")
		lines.append("[color=%s]São 10 nós e no máximo %d pontos: os dois ramos não cabem inteiros. Cada Ascendência guarda seus nós; só a ativa vale na run.[/color]" % [UIKit.hex(UIKit.TEXT_DIM), DB.ASC_MAX_POINTS])
		info.text = "\n".join(lines)
		var active: bool = chr.ascendancy == view
		act_btn.text = "✓ Ascendência ativa" if active else ("Tornar %s a Ascendência ativa" % ad.name)
		act_btn.disabled = active or int(chr.asc_points) < 1
		if int(chr.asc_points) < 1:
			act_btn.tooltip_text = "Derrote um chefe de bioma para liberar."
		var spent: int = GameState.asc_nodes_of(view).size()
		var rc: int = screen.refund_cost() * spent
		reset_btn.text = "Reembolsar esta árvore · %s" % ("grátis" if rc == 0 else "%d %s" % [rc, DB.CURRENCIES.lagrima.name])
		reset_btn.disabled = spent == 0
		canvas.queue_redraw()

	func _on_activate() -> void:
		screen.choose_ascendancy(view)

	func _on_reset() -> void:
		var ids: Array = GameState.asc_nodes_of(view)
		var cost: int = screen.refund_cost() * ids.size()
		if ids.is_empty():
			return
		if cost > 0 and not GameState.spend_currency("lagrima", cost):
			screen.flash("Reembolsar a árvore custa %d %s." % [cost, DB.CURRENCIES.lagrima.name])
			return
		for id in ids:
			GameState.chr.asc_nodes.erase(id)
		GameState.commit()

	func _node_at(p: Vector2) -> String:
		var ns: Array = _nodes()
		for i in range(ns.size()):
			if p.distance_to(_pos(i)) <= float(RADIUS[ns[i].type]) + 6.0:
				return ns[i].id
		return ""

	func _canvas_input(e: InputEvent) -> void:
		if e is InputEventMouseMotion:
			var id: String = _node_at(e.position)
			if id != hover:
				hover = id
				refresh()
		elif e is InputEventMouseButton and e.pressed:
			var id: String = _node_at(e.position)
			if id == "":
				return
			if e.button_index == MOUSE_BUTTON_LEFT:
				screen.allocate_asc(id)
			elif e.button_index == MOUSE_BUTTON_RIGHT:
				screen.refund_asc(id)

	func _draw_tree() -> void:
		var chr: Dictionary = GameState.chr
		var ns: Array = _nodes()
		var col: Color = DB.CLASSES[chr["class"]].color.lightened(0.25)
		canvas.draw_rect(Rect2(Vector2.ZERO, canvas.size), Color(0.05, 0.055, 0.07))
		canvas.draw_circle(_center() + ROOT, 120.0, Color(col.r, col.g, col.b, 0.05))
		var free: int = GameState.asc_points_free_for(view)
		var idx := {}
		for i in range(ns.size()):
			idx[ns[i].id] = i
		# ligações
		for i in range(ns.size()):
			var n: Dictionary = ns[i]
			var a: Vector2 = _center() + ROOT if n.parent == "" else _pos(idx[n.parent])
			var on: bool = chr.asc_nodes.has(n.id)
			canvas.draw_line(a, _pos(i), col if on else Color(0.24, 0.25, 0.3), 4.0 if on else 2.5, true)
		# raiz
		var rp: Vector2 = _center() + ROOT
		canvas.draw_circle(rp, 28.0, col.darkened(0.3))
		canvas.draw_arc(rp, 28.0, 0.0, TAU, 32, Color.WHITE, 3.0, true)
		var font: Font = canvas.get_theme_default_font()
		if font != null:
			canvas.draw_string(font, rp + Vector2(-120, 50), DB.ASCENDANCIES[view].name, HORIZONTAL_ALIGNMENT_CENTER, 240, 16, UIKit.TEXT)
		for i in range(ns.size()):
			var n: Dictionary = ns[i]
			var p: Vector2 = _pos(i)
			var r: float = RADIUS[n.type]
			var on: bool = chr.asc_nodes.has(n.id)
			var reach: bool = not on and (n.parent == "" or chr.asc_nodes.has(n.parent))
			var fill: Color = col if on else (col.darkened(0.65) if reach else Color(0.09, 0.095, 0.115))
			var border: Color = Color(1.0, 0.95, 0.8) if on else (col if reach else Color(0.3, 0.32, 0.38))
			if n.type == "capstone":
				var pts := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
				canvas.draw_colored_polygon(pts, fill)
				pts.append(pts[0])
				canvas.draw_polyline(pts, border, 3.0, true)
			else:
				canvas.draw_circle(p, r, fill)
				canvas.draw_arc(p, r, 0.0, TAU, 32, border, 3.0 if n.type == "notable" else 2.0, true)
			if reach and free > 0:
				canvas.draw_arc(p, r + 5.0, 0.0, TAU, 32, Color(1, 1, 1, 0.25), 1.5, true)
			if n.id == hover:
				canvas.draw_arc(p, r + 4.0, 0.0, TAU, 32, Color.WHITE, 2.0, true)
			if font != null and n.type != "small":
				var tc: Color = UIKit.TEXT if on else UIKit.TEXT_DIM
				canvas.draw_string(font, p + Vector2(-90, (-r - 8.0) if n.type == "capstone" else (r + 17.0)), n.name, HORIZONTAL_ALIGNMENT_CENTER, 180, 14, tc)
