extends Control
## Tela Bancada (GDD §9.4 / §9.5): escolher um item (equipado ou do stash), aplicar moedas de crafting,
## travar afixo com Selo e usar o Artesão (bancada determinística). Mantém um log das últimas ações.
## Contrato do hub: monta a UI em _ready(), expõe refresh(); mutações terminam em GameState.commit().

## Botão de item com tooltip rico (BBCode).
class ItemButton extends Button:
	var tip_fn: Callable

	func _make_custom_tooltip(_for_text: String) -> Object:
		if not tip_fn.is_valid():
			return null
		var bb: String = tip_fn.call()
		if bb == "":
			return null
		return UIKit.tooltip_panel(bb, 380.0)

const FILTER_SLOTS := [
	["Todos os slots", ""], ["Arma", "weapon"], ["Mão Secundária", "offhand"], ["Capacete", "helmet"],
	["Armadura", "armor"], ["Botas", "boots"], ["Amuleto", "amulet"], ["Anel", "ring"], ["Frascos", "flask"],
]
const CRAFT_CURRENCIES := ["centelha", "brasa", "lapidar", "ruptura", "anulacao", "divindade", "fortuna"]
const LOG_MAX := 9

var sel_item = null     ## Dictionary selecionado ou null
var sel_slot := ""      ## slot de equipamento do item selecionado ("" = está no stash)
var log_lines: Array[String] = []

var opt_slot: OptionButton
var list_box: VBoxContainer
var item_view: RichTextLabel
var affix_box: VBoxContainer
var item_card: PanelContainer
var currency_grid: GridContainer
var orb_info: RichTextLabel
var bench_box: VBoxContainer
var log_view: RichTextLabel

# ================================================================== construção
func _ready() -> void:
	# colunas do design: escolha do item | cartão do item + orbes | artesão + histórico
	var root := UIKit.hbox(0)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var left := _column(270, false, true)
	root.add_child(left)
	var lv := UIKit.vbox(12)
	left.add_child(lv)
	lv.add_child(UIKit.caps("Escolha um item"))
	opt_slot = OptionButton.new()
	for f in FILTER_SLOTS:
		opt_slot.add_item(f[0])
	opt_slot.item_selected.connect(func(_i): refresh())
	opt_slot.visible = false
	lv.add_child(opt_slot)
	list_box = UIKit.vbox(10)
	lv.add_child(UIKit.scroll(list_box))
	lv.add_child(UIKit.hair())
	lv.add_child(UIKit.caps("Regras rápidas"))
	for t in ["Mágico tem 1 prefixo e 1 sufixo. Raro tem até 3 de cada. Único não aceita afixos novos, só Divindade.",
			"O Selo protege um afixo de uma Ruptura ou Anulação, e se gasta nela."]:
		var rl := UIKit.label(t, 14, UIKit.TEXT_2)
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rl.custom_minimum_size.x = 226
		lv.add_child(rl)

	var mid := _column(0, false, false)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(mid)
	var mv := UIKit.vbox(16)
	mid.add_child(mv)
	var cwrap := CenterContainer.new()
	cwrap.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	mv.add_child(cwrap)
	item_card = PanelContainer.new()
	item_card.custom_minimum_size.x = 600
	cwrap.add_child(item_card)
	var icv := UIKit.vbox(10)
	item_card.add_child(icv)
	item_view = UIKit.rich("", Vector2(552, 0))
	item_view.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	icv.add_child(item_view)
	affix_box = UIKit.vbox(8)
	icv.add_child(affix_box)
	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mv.add_child(push)
	var ocenter := CenterContainer.new()
	mv.add_child(ocenter)
	currency_grid = GridContainer.new()
	currency_grid.columns = 8
	currency_grid.add_theme_constant_override("h_separation", 10)
	ocenter.add_child(currency_grid)
	orb_info = UIKit.rich("", Vector2(700, 46))
	orb_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mv.add_child(orb_info)

	var right := _column(350, true, false)
	root.add_child(right)
	var rv := UIKit.vbox(12)
	right.add_child(rv)
	var bl := UIKit.caps("Artesão")
	bl.tooltip_text = "Bancada determinística: você escolhe o afixo e o valor é fixo (meio da faixa do tier).
Cada item aceita só 1 afixo de bancada; remova-o para trocar."
	bl.mouse_filter = Control.MOUSE_FILTER_STOP
	rv.add_child(bl)
	rv.add_child(UIKit.label("Resultado garantido. Paga mais, não arrisca nada.", 14, UIKit.TEXT_2))
	bench_box = UIKit.vbox(12)
	rv.add_child(UIKit.scroll(bench_box))
	rv.add_child(UIKit.hair())
	rv.add_child(UIKit.caps("Histórico"))
	log_view = UIKit.rich("")
	log_view.custom_minimum_size.y = 170
	log_view.fit_content = false
	log_view.scroll_active = true
	log_view.add_theme_font_size_override("normal_font_size", 14)
	log_view.add_theme_font_size_override("bold_font_size", 14)
	rv.add_child(log_view)
	refresh()

func _column(w: float, line_left: bool, line_right: bool) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UIKit.style_pad(Color(0, 0, 0, 0), UIKit.BORDER, 0, 0, 22, 24)
	sb.border_width_left = 1 if line_left else 0
	sb.border_width_right = 1 if line_right else 0
	p.add_theme_stylebox_override("panel", sb)
	if w > 0.0:
		p.custom_minimum_size.x = w
	return p

# ================================================================== refresh
func refresh() -> void:
	if list_box == null:
		return
	_validate_selection()
	_build_list()
	_build_item()
	_build_currencies()
	_build_bench()
	log_view.text = "\n".join(log_lines) if not log_lines.is_empty() else "[color=%s]Nada ainda. Escolha um item e use uma moeda.[/color]" % UIKit.hex(UIKit.TEXT_DIM)

func _stash_index(item) -> int:
	if typeof(item) != TYPE_DICTIONARY:
		return -1
	var st: Array = GameState.stash()
	for i in range(st.size()):
		if is_same(st[i], item):
			return i
	return -1

func _validate_selection() -> void:
	if sel_item == null:
		sel_slot = ""
		return
	if sel_slot != "":
		var it = GameState.chr.equipment.get(sel_slot)
		if it == null or not is_same(it, sel_item):
			sel_item = null
			sel_slot = ""
	elif _stash_index(sel_item) < 0:
		sel_item = null

func _log(text: String, good: bool = true) -> void:
	log_lines.push_front("[color=%s]●[/color]  [color=%s]%s[/color]" % [UIKit.hex(UIKit.ACCENT if good else UIKit.BAD), UIKit.hex(UIKit.TEXT if good else UIKit.BAD), text])
	if log_lines.size() > LOG_MAX:
		log_lines.resize(LOG_MAX)

func _cur_name(cid: String) -> String:
	var c: Dictionary = DB.CURRENCIES.get(cid, {})
	return "[b][color=%s]%s[/color][/b]" % [UIKit.hex(c.get("color", UIKit.TEXT)), str(c.get("name", cid))]

# ------------------------------------------------------------------ lista de itens
func _passes_filter(item: Dictionary) -> bool:
	var want: String = FILTER_SLOTS[clampi(opt_slot.selected, 0, FILTER_SLOTS.size() - 1)][1]
	var slot := str(item.get("slot", ""))
	if want == "flask":
		return slot == "flask1" or slot == "flask2"
	return want == "" or slot == want

## Cartão de item na lista (design): ícone num quadrado, nome na cor da raridade, base e nível.
func _add_item_button(item: Dictionary, slot: String) -> void:
	var on: bool = sel_item != null and is_same(sel_item, item)
	var col: Color = Items.rarity_color(item)
	var b := ItemButton.new()
	b.custom_minimum_size = Vector2(0, 64)
	b.tooltip_text = Items.item_name(item)
	b.tip_fn = func() -> String: return Items.tooltip_bbcode(item)
	var sb := UIKit.style(UIKit.PANEL_3 if on else UIKit.PANEL, col if on else UIKit.BORDER_STRONG, 1, 2, 0)
	b.add_theme_stylebox_override("normal", sb)
	var hv: StyleBoxFlat = sb.duplicate()
	hv.bg_color = UIKit.PANEL_LIGHT
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	var row := UIKit.hbox(12)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 12
	row.offset_right = -10
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UIKit.style(Color("0b0c0f"), UIKit.BORDER_STRONG, 1, 2, 0))
	box.custom_minimum_size = Vector2(40, 40)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := Visuals.icon_rect(Visuals.item_icon_for(item), 36)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(ic)
	row.add_child(box)
	var tv := UIKit.vbox(0)
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(tv)
	var nm := UIKit.label(Items.item_name(item), 16, col)
	nm.add_theme_font_override("font", UIKit.font("body_bold"))
	nm.clip_text = true
	nm.custom_minimum_size.x = 170
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(nm)
	var where: String = ("Equipado · %s" % GameState.SLOT_NAMES.get(slot, slot)) if slot != "" else ItemDB.base_name(str(item.get("base", "")))
	var sub := UIKit.label("%s · nível %d" % [where, int(item.get("ilvl", 1))], 13, UIKit.TEXT_2)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.add_child(sub)
	b.pressed.connect(_on_item_pressed.bind(item, slot))
	list_box.add_child(b)

func _build_list() -> void:
	UIKit.clear(list_box)
	list_box.add_child(UIKit.caps("Equipados", UIKit.TEXT_DIM, 12))
	var any := false
	for slot in GameState.EQUIP_SLOTS:
		var it = GameState.chr.equipment.get(slot)
		if it != null and _passes_filter(it):
			_add_item_button(it, slot)
			any = true
	if not any:
		list_box.add_child(UIKit.label("  nenhum", 13, UIKit.TEXT_DIM))
	list_box.add_child(UIKit.caps("Stash", UIKit.TEXT_DIM, 12))
	any = false
	var st: Array = GameState.stash()
	for i in range(st.size() - 1, -1, -1):   # mais recentes primeiro
		if typeof(st[i]) == TYPE_DICTIONARY and _passes_filter(st[i]):
			_add_item_button(st[i], "")
			any = true
	if not any:
		list_box.add_child(UIKit.label("  nenhum", 13, UIKit.TEXT_DIM))

func _on_item_pressed(item: Dictionary, slot: String) -> void:
	select_item(item, slot)
	refresh()

## Seleciona um item do stash (slot "") ou o equipado em `slot`.
func select_item(item: Dictionary, slot: String = "") -> void:
	sel_item = item
	sel_slot = slot
	_validate_selection()

# ------------------------------------------------------------------ item + afixos
## Cartão do item (design: board "Hub: Bancada"): nome em Cinzel na cor da raridade, chip de raridade, base,
## implícito, e prefixos/sufixos em linhas com tier; vagas livres tracejadas. Selo e Remover ficam na linha.
func _build_item() -> void:
	UIKit.clear(affix_box)
	var dim := UIKit.hex(UIKit.TEXT_DIM)
	if sel_item == null:
		item_card.add_theme_stylebox_override("panel", UIKit.style(UIKit.PANEL, UIKit.BORDER_STRONG, 1, 2, 26))
		item_view.text = "[color=%s]Escolha um item na lista à esquerda (equipado ou do stash).[/color]" % dim
		return
	var item: Dictionary = sel_item
	var r: int = Items.rarity_of(item)
	var col: Color = Items.rarity_color(item)
	var sb := UIKit.style(UIKit.PANEL, col, 1, 2, 26)
	sb.shadow_color = Color(col.r, col.g, col.b, 0.12)
	sb.shadow_size = 40
	item_card.add_theme_stylebox_override("panel", sb)
	var where := ("Equipado em %s" % str(GameState.SLOT_NAMES.get(sel_slot, sel_slot))) if sel_slot != "" else "No stash"
	var impl: PackedStringArray = []
	for m in item.get("implicit", []):
		impl.append("%s (implícito)" % DB.mod_text({"stat": str(m.stat), "kind": str(m.kind), "value": float(m.value)}))
	item_view.text = "[font_size=32][b]%s[/b][/font_size]
[color=%s]%s · nível %d · %s[/color]%s" % [
		Items.item_name(item), UIKit.hex(UIKit.TEXT_2), ItemDB.base_name(str(item.get("base", ""))), int(item.get("ilvl", 1)), where,
		("

[color=%s]%s[/color]" % [UIKit.hex(UIKit.TEXT_2), "
".join(impl)]) if not impl.is_empty() else ""]
	item_view.add_theme_font_override("bold_font", UIKit.font("display"))
	item_view.add_theme_color_override("default_color", col)
	var chip := UIKit.chip(DB.RARITY_NAMES[r].to_upper(), col)
	affix_box.add_child(UIKit.hair())
	var selo_why := Items.can_apply(item, "selo")
	if selo_why == "" and GameState.currency("selo") <= 0:
		selo_why = "Você não tem Selos."
	var unique := r == 3
	var affixes: Array = item.get("affixes", [])
	for side in ["prefix", "suffix"]:
		var idxs: Array = []
		for i in range(affixes.size()):
			if str(affixes[i].get("type", "prefix")) == side:
				idxs.append(i)
		var cap_n: int = int((Items.MAX_PREFIX if side == "prefix" else Items.MAX_SUFFIX)[r])
		var head := UIKit.hbox(8)
		head.add_child(UIKit.caps("Prefixos" if side == "prefix" else "Sufixos", UIKit.TEXT_DIM, 12))
		head.add_child(UIKit.spacer())
		if not unique:
			head.add_child(UIKit.num("%d / %d" % [idxs.size(), cap_n], 13, UIKit.TEXT_DIM))
		affix_box.add_child(head)
		for i in idxs:
			affix_box.add_child(_affix_row(item, int(i), affixes[i], selo_why, unique))
		if not unique:
			for k in range(maxi(0, cap_n - idxs.size())):
				var free := PanelContainer.new()
				var fs := UIKit.style_pad(Color(0, 0, 0, 0), UIKit.BORDER_STRONG, 1, 2, 14, 8)
				free.add_theme_stylebox_override("panel", fs)
				free.add_child(UIKit.label("espaço livre", 15, UIKit.TEXT_DIM))
				affix_box.add_child(free)
	# chip de raridade no canto do cartão
	var top := UIKit.hbox(0)
	top.add_child(UIKit.spacer())
	top.add_child(chip)
	affix_box.add_child(top)
	affix_box.move_child(top, 0)

func _affix_row(item: Dictionary, i: int, a: Dictionary, selo_why: String, unique: bool) -> Control:
	var p := PanelContainer.new()
	var locked: bool = a.get("locked", false)
	p.add_theme_stylebox_override("panel", UIKit.style_pad(UIKit.PANEL_LIGHT, UIKit.SOUL if locked else UIKit.BORDER, 1, 2, 14, 6))
	var row := UIKit.hbox(8)
	p.add_child(row)
	var txt := UIKit.rich(Items.affix_bbcode(a))
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(txt)
	if locked:
		row.add_child(UIKit.caps("◆ selado", UIKit.SOUL, 12))
	if a.has("tier"):
		var t := UIKit.num("T%d" % int(a.tier), 13, UIKit.TEXT_DIM)
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(t)
	var lock := UIKit.button_quiet("SELO", use_selo.bind(i))
	lock.add_theme_font_override("font", UIKit.font("caps"))
	lock.add_theme_font_size_override("font_size", 12)
	lock.disabled = selo_why != ""
	lock.tooltip_text = "Gasta 1 Selo e trava este afixo contra a próxima Ruptura/Anulação." if selo_why == "" else selo_why
	row.add_child(lock)
	var cost := Items.bench_remove_cost(item, i)
	var rem := UIKit.button_quiet("REMOVER", use_bench_remove.bind(i))
	rem.add_theme_font_override("font", UIKit.font("caps"))
	rem.add_theme_font_size_override("font_size", 12)
	rem.disabled = unique or not Items.can_afford(cost)
	rem.tooltip_text = "Artesão: remove este afixo. Custo: %s.%s" % [Items.cost_text(cost), ("" if Items.can_afford(cost) else "
Você não tem as moedas.")]
	row.add_child(rem)
	return p

# ------------------------------------------------------------------ moedas
func _build_currencies() -> void:
	UIKit.clear(currency_grid)
	for cid in CRAFT_CURRENCIES + ["selo"]:
		var c: Dictionary = DB.CURRENCIES[cid]
		var have := GameState.currency(cid)
		var why := ""
		if cid == "selo":
			why = "Use o botão Selo ao lado do afixo."
		elif sel_item == null:
			why = "Escolha um item primeiro."
		else:
			why = Items.can_apply(sel_item, cid)
		if why == "" and have <= 0:
			why = "Você não tem esta moeda."
		var tip := "%s — %s" % [str(c.name), str(c.desc)]
		if cid == "fortuna":
			tip += "
%d%% de chance de virar um Único do mesmo tipo; senão o item é DESTRUÍDO." % int(round(Items.FORTUNA_CHANCE * 100.0))
		elif cid == "ruptura" or cid == "anulacao":
			tip += "
Um afixo travado com Selo é poupado (e a trava é consumida)."
		if why != "":
			tip += "

Indisponível: " + why
		currency_grid.add_child(_orb(cid, c, have, why, tip))
	orb_info.text = "[color=%s]Passe o mouse numa moeda para ver o que ela faz.[/color]" % UIKit.hex(UIKit.TEXT_DIM)

## Moeda como orbe (design: board "Hub: Bancada"): brilho na cor dela, contador e motivo quando não dá.
func _orb(cid: String, c: Dictionary, have: int, why: String, tip: String) -> Control:
	var col: Color = c.color
	var ok: bool = why == ""
	var b := Button.new()
	b.custom_minimum_size = Vector2(84, 84)
	b.tooltip_text = tip
	b.disabled = not ok
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.set_meta("sfx", "confirm")
	b.pressed.connect(use_currency.bind(cid))
	var art := Control.new()
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.draw.connect(func():
		var ce := Vector2(art.size.x * 0.5, 38)
		var hov: bool = b.is_hovered() and ok
		var a: float = 1.0 if ok else 0.35
		if ok:
			art.draw_circle(ce, 36 if hov else 32, Color(col.r, col.g, col.b, 0.18 if hov else 0.1))
		art.draw_circle(ce, 28, Color(0.05, 0.05, 0.06))
		for k in range(10):
			var r := 26.0 * (1.0 - k / 10.0)
			art.draw_circle(ce + Vector2(-5, -6) * (k / 10.0), r, Color(col.r, col.g, col.b, a * (0.12 + 0.07 * k)))
		if not UIIcons.draw(art, "cur", cid, Rect2(ce - Vector2(16, 16), Vector2(32, 32)), Color(col.lightened(0.55), a)):
			art.draw_circle(ce + Vector2(-8, -9), 6, Color(1, 1, 1, 0.35 * a))
		art.draw_arc(ce, 28, 0, TAU, 40, Color(col.r, col.g, col.b, a), 2.0, true)
		var badge := Rect2(ce + Vector2(10, 14), Vector2(28, 18))
		art.draw_style_box(UIKit.style(Color("0c0d10"), Color(col.r, col.g, col.b, a), 1, 9, 0), badge)
		art.draw_string(UIKit.font("cond"), badge.position + Vector2(0, 14), str(have), HORIZONTAL_ALIGNMENT_CENTER, 28, 13, Color(1, 1, 1, a))
		art.draw_string(UIKit.font("cond"), Vector2(0, 82), str(c.name), HORIZONTAL_ALIGNMENT_CENTER, art.size.x, 13, Color(col.r, col.g, col.b, a)))
	b.add_child(art)
	b.mouse_entered.connect(func():
		art.queue_redraw()
		orb_info.text = "[b][color=%s]%s ×%d[/color][/b]
%s" % [UIKit.hex(col), c.name, have,
			("[color=%s]%s[/color]" % [UIKit.hex(UIKit.BAD), why]) if not ok else c.desc]
		if ok:
			UIFx.pop(b, 1.08, 0.2))
	b.mouse_exited.connect(art.queue_redraw)
	return b

func _remove_selected_item() -> void:
	if sel_slot != "":
		GameState.chr.equipment[sel_slot] = null
	else:
		var idx := _stash_index(sel_item)
		if idx >= 0:
			GameState.stash().remove_at(idx)
	sel_item = null
	sel_slot = ""

## Aplica uma moeda de crafting no item selecionado; só gasta se der certo.
func use_currency(cid: String) -> void:
	if sel_item == null:
		return
	if GameState.currency(cid) <= 0:
		_log("%s: você não tem esta moeda." % _cur_name(cid), false)
		refresh()
		return
	var item: Dictionary = sel_item
	var res: Dictionary = Items.apply_currency(item, cid)
	if not bool(res.get("ok", false)):
		_log("%s: %s" % [_cur_name(cid), str(res.get("msg", "não se aplica."))], false)
		refresh()
		return
	GameState.spend_currency(cid, 1)
	Sound.sfx("forge")
	if bool(res.get("destroyed", false)):
		_remove_selected_item()
		_log("%s: %s" % [_cur_name(cid), str(res.msg)], false)
	else:
		_log("%s: %s" % [_cur_name(cid), str(res.msg)])
	GameState.commit()

## Selo: trava o afixo idx do item selecionado.
func use_selo(idx: int) -> void:
	if sel_item == null:
		return
	if GameState.currency("selo") <= 0:
		_log("%s: você não tem esta moeda." % _cur_name("selo"), false)
		refresh()
		return
	var res: Dictionary = Items.lock_affix(sel_item, idx)
	if not bool(res.get("ok", false)):
		_log("%s: %s" % [_cur_name("selo"), str(res.get("msg", ""))], false)
		refresh()
		return
	GameState.spend_currency("selo", 1)
	_log("%s: %s" % [_cur_name("selo"), str(res.msg)])
	GameState.commit()

# ------------------------------------------------------------------ artesão
func _build_bench() -> void:
	UIKit.clear(bench_box)
	if sel_item == null:
		bench_box.add_child(UIKit.label("Escolha um item.", 13, UIKit.TEXT_DIM))
		return
	var why := Items.bench_block_reason(sel_item)
	if why != "":
		var l := UIKit.label(why, 13, UIKit.TEXT_DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bench_box.add_child(l)
		return
	var opts: Array = Items.bench_options(sel_item)
	if opts.is_empty():
		bench_box.add_child(UIKit.label("Nenhum afixo disponível para este item.", 13, UIKit.TEXT_DIM))
		return
	if Items.rarity_of(sel_item) == 0:
		bench_box.add_child(UIKit.label("O item é Normal: ao receber o afixo ele vira Mágico.", 12, UIKit.TEXT_DIM))
	for o in opts:
		var cost: Dictionary = o.cost
		var ok := Items.can_afford(cost)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UIKit.style(UIKit.PANEL, UIKit.BORDER, 1, 2, 14))
		var cv := UIKit.vbox(10)
		card.add_child(cv)
		var nl := UIKit.label("%s: %s (T%d)" % [("Prefixo" if str(o.type) == "prefix" else "Sufixo"), str(o.text), int(o.tier)], 16, UIKit.TEXT if ok else UIKit.TEXT_DIM)
		nl.add_theme_font_override("font", UIKit.font("body_bold"))
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nl.custom_minimum_size.x = 280
		cv.add_child(nl)
		var row := UIKit.hbox(8)
		cv.add_child(row)
		for cid in cost:
			row.add_child(UIKit.chip(("%d %s" % [int(cost[cid]), DB.CURRENCIES[cid].name]).to_upper(), DB.CURRENCIES[cid].color))
		row.add_child(UIKit.spacer())
		var b := UIKit.button("CRIAR", use_bench_add.bind(str(o.id)))
		b.add_theme_font_override("font", UIKit.font("caps"))
		b.add_theme_font_size_override("font_size", 15)
		b.disabled = not ok
		b.tooltip_text = "Adiciona %s (T%d, valor fixo; faixa do tier %s).
Custo: %s." % [str(o.text), int(o.tier), str(o.range), Items.cost_text(cost)]
		row.add_child(b)
		if not ok:
			cv.add_child(UIKit.label("Faltam moedas", 13, UIKit.BAD))
		bench_box.add_child(card)

func use_bench_add(affix_id: String) -> void:
	if sel_item == null:
		return
	var cost := {}
	for o in Items.bench_options(sel_item):
		if str(o.id) == affix_id:
			cost = o.cost
	if not Items.can_afford(cost):
		_log("Artesão: faltam moedas (%s)." % Items.cost_text(cost), false)
		refresh()
		return
	var res: Dictionary = Items.bench_add(sel_item, affix_id)
	if not bool(res.get("ok", false)):
		_log("Artesão: %s" % str(res.get("msg", "")), false)
		refresh()
		return
	Items.pay(res.get("cost", {}))
	_log("%s  [color=%s](−%s)[/color]" % [str(res.msg), UIKit.hex(UIKit.TEXT_DIM), Items.cost_text(res.get("cost", {}))])
	GameState.commit()

func use_bench_remove(idx: int) -> void:
	if sel_item == null:
		return
	var cost := Items.bench_remove_cost(sel_item, idx)
	if not Items.can_afford(cost):
		_log("Artesão: faltam moedas (%s)." % Items.cost_text(cost), false)
		refresh()
		return
	var res: Dictionary = Items.bench_remove(sel_item, idx)
	if not bool(res.get("ok", false)):
		_log("Artesão: %s" % str(res.get("msg", "")), false)
		refresh()
		return
	Items.pay(res.get("cost", {}))
	_log("%s  [color=%s](−%s)[/color]" % [str(res.msg), UIKit.hex(UIKit.TEXT_DIM), Items.cost_text(res.get("cost", {}))])
	GameState.commit()
