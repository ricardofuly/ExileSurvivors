extends Control
## Tela Mercador (GDD §9.7): vender itens por Fragmentos (individual e em lote por regra) e câmbio fixo
## de moedas (compra por 3× o valor, venda pelo valor). Itens vendidos ficam na recompra até sair do hub.
## Contrato do hub: monta a UI em _ready(), expõe refresh(); mutações terminam em GameState.commit().

## Botão de item com tooltip rico (BBCode) e clique direito.
class ItemButton extends Button:
	signal right_clicked
	var tip_fn: Callable

	func _make_custom_tooltip(_for_text: String) -> Object:
		if not tip_fn.is_valid():
			return null
		var bb: String = tip_fn.call()
		if bb == "":
			return null
		return UIKit.tooltip_panel(bb, 380.0)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			right_clicked.emit()

const BUY_MULT := 3          ## comprar custa 3× o valor de venda
const BUYBACK_MAX := 24

var sel_item = null           ## Dictionary do stash selecionado ou null
var buyback_list: Array = []  ## [{"item": Dictionary, "price": int}] — mais recente primeiro (só nesta sessão do hub)
var message := ""
var message_good := true

var frag_label: Label
var bulk_row: HBoxContainer
var ilvl_spin: SpinBox
var stash_grid: GridContainer
var btn_sell: Button
var msg_label: Label
var buyback_box: HBoxContainer
var exchange_box: VBoxContainer
var marked: Array = []        ## itens marcados para vender em lote
var sel_count: Label
var sel_total: Label
var quote_label: Label
var tab_bar: HBoxContainer
var counter_tab := 0          ## 0 câmbio, 1 cartógrafo, 2 recompra
const QUOTES := ["\"Fragmento é fragmento. Traga mais e conversamos.\"", "\"Mapas brancos. Sem surpresas, sem glória.\"", "\"Arrependimento tem preço. O mesmo de antes.\""]
const KEY_PRICE := 5

# ================================================================== construção
func _ready() -> void:
	# design: venda do stash à esquerda (marcar em lote + barra de venda); balcão do Mercador à direita
	var root := UIKit.hbox(0)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var left := _column(0, true)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(left)
	var lv := UIKit.vbox(14)
	left.add_child(lv)
	var head := UIKit.hbox(10)
	lv.add_child(head)
	var ht := UIKit.vbox(2)
	head.add_child(ht)
	ht.add_child(UIKit.caps("Vender do stash"))
	ht.add_child(UIKit.label("Clique para marcar. Itens equipados não aparecem aqui.", 14, UIKit.TEXT_2))
	head.add_child(UIKit.spacer())
	bulk_row = UIKit.hbox(6)
	bulk_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(bulk_row)
	ilvl_spin = SpinBox.new()
	ilvl_spin.min_value = 1
	ilvl_spin.max_value = 100
	ilvl_spin.value = 20
	ilvl_spin.visible = false
	stash_grid = GridContainer.new()
	stash_grid.columns = 8
	stash_grid.add_theme_constant_override("h_separation", 10)
	stash_grid.add_theme_constant_override("v_separation", 10)
	lv.add_child(UIKit.scroll(stash_grid))
	# barra de venda
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UIKit.style_pad(UIKit.PANEL, UIKit.BORDER, 1, 2, 20, 14))
	lv.add_child(bar)
	var bh := UIKit.hbox(26)
	bar.add_child(bh)
	var c1 := UIKit.vbox(0)
	c1.add_child(UIKit.caps("Selecionados", UIKit.TEXT_DIM, 12))
	sel_count = UIKit.num("0", 26)
	c1.add_child(sel_count)
	bh.add_child(c1)
	var c2 := UIKit.vbox(0)
	c2.add_child(UIKit.caps("Você recebe", UIKit.TEXT_DIM, 12))
	sel_total = UIKit.num("+0", 26, UIKit.ACCENT)
	c2.add_child(sel_total)
	bh.add_child(c2)
	msg_label = UIKit.label("", 14, UIKit.TEXT_2)
	msg_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	msg_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bh.add_child(msg_label)
	var clr := UIKit.button_quiet("LIMPAR", func():
		marked.clear()
		refresh())
	clr.add_theme_font_override("font", UIKit.font("caps"))
	clr.add_theme_font_size_override("font_size", 16)
	clr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bh.add_child(clr)
	btn_sell = UIKit.button_primary("VENDER", sell_marked, 200)
	btn_sell.add_theme_font_override("font", UIKit.font("caps"))
	btn_sell.add_theme_font_size_override("font_size", 17)
	btn_sell.custom_minimum_size.y = 46
	btn_sell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn_sell.set_meta("sfx", "coin")
	bh.add_child(btn_sell)

	# --- balcão
	var right := _column(600, false)
	root.add_child(right)
	var rv := UIKit.vbox(16)
	right.add_child(rv)
	var npc := UIKit.hbox(18)
	rv.add_child(npc)
	var portrait := Control.new()
	portrait.custom_minimum_size = Vector2(60, 60)
	portrait.draw.connect(func():
		var c := Vector2(30, 30)
		portrait.draw_circle(c, 30, Color(0.95, 0.64, 0.24, 0.12))
		portrait.draw_circle(c, 27, Color("3b2e1f"))
		portrait.draw_arc(c, 28, 0, TAU, 40, Color("6b5a3c"), 2.0, true)
		portrait.draw_circle(c + Vector2(0, -2), 7, Color("c9a46a")))
	npc.add_child(portrait)
	UIFx.breathe(portrait, 1.04, 3.0)
	var nv := UIKit.vbox(2)
	nv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	npc.add_child(nv)
	nv.add_child(UIKit.title("Odran, o Mercador", 24))
	quote_label = UIKit.label("", 15, UIKit.TEXT_2)
	nv.add_child(quote_label)
	tab_bar = UIKit.hbox(0)
	rv.add_child(tab_bar)
	rv.add_child(UIKit.hair())
	exchange_box = UIKit.vbox(8)
	rv.add_child(UIKit.scroll(exchange_box))
	buyback_box = HBoxContainer.new()   # (legado; a recompra agora vive na aba)
	refresh()

func _column(w: float, line_right: bool) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UIKit.style_pad(Color(0, 0, 0, 0), UIKit.BORDER, 0, 0, 30, 24)
	sb.border_width_right = 1 if line_right else 0
	p.add_theme_stylebox_override("panel", sb)
	if w > 0.0:
		p.custom_minimum_size.x = w
	return p

## Fragmentos no cabeçalho do hub (design: canto direito na aba Mercador).
func header_info() -> String:
	return "[right][font_size=22][b]◆ %d[/b][/font_size]  [color=%s]FRAGMENTOS[/color][/right]" % [GameState.currency("fragmentos"), UIKit.hex(UIKit.TEXT_DIM)]

# ================================================================== refresh
func refresh() -> void:
	if stash_grid == null:
		return
	if sel_item != null and _stash_index(sel_item) < 0:
		sel_item = null
	marked = marked.filter(func(it): return _stash_index(it) >= 0)
	_build_bulk()
	_build_stash()
	_build_counter()
	var total := 0
	for it in marked:
		total += Items.sell_value(it)
	sel_count.text = str(marked.size())
	sel_total.text = "+%d" % total
	btn_sell.disabled = marked.is_empty()
	var risky := marked.filter(func(it): return Items.rarity_of(it) >= 2).size()
	if message != "":
		msg_label.text = message
		msg_label.add_theme_color_override("font_color", UIKit.GOOD if message_good else UIKit.BAD)
	elif risky > 0:
		msg_label.text = "%d ite%s raro%s ou melhor%s marcado%s. Confira antes." % [risky, "ns" if risky > 1 else "m", "s" if risky > 1 else "", "es" if risky > 1 else "", "s" if risky > 1 else ""]
		msg_label.add_theme_color_override("font_color", UIKit.RARITY[2])
	else:
		msg_label.text = "Use os atalhos para marcar em lote." if marked.is_empty() else "Tudo certo: só itens comuns."
		msg_label.add_theme_color_override("font_color", UIKit.TEXT_2)

## Vende tudo o que está marcado.
func sell_marked() -> void:
	if marked.is_empty():
		return
	Sound.sfx("sell")
	var total := 0
	var n := 0
	for it in marked.duplicate():
		var idx := _stash_index(it)
		if idx < 0:
			continue
		var v := Items.sell_value(it)
		GameState.stash().remove_at(idx)
		_remember(it, v)
		total += v
		n += 1
	marked.clear()
	GameState.add_currency("fragmentos", total)
	_say("Vendido: %d ite%s por %d Fragmentos." % [n, "ns" if n > 1 else "m", total])
	GameState.commit()

func _stash_index(item) -> int:
	if typeof(item) != TYPE_DICTIONARY:
		return -1
	var st: Array = GameState.stash()
	for i in range(st.size()):
		if is_same(st[i], item):
			return i
	return -1

func _say(text: String, good: bool = true) -> void:
	message = text
	message_good = good

func _remember(item: Dictionary, price: int) -> void:
	buyback_list.push_front({"item": item, "price": price})
	if buyback_list.size() > BUYBACK_MAX:
		buyback_list.resize(BUYBACK_MAX)

# ------------------------------------------------------------------ venda em lote
## Itens do stash que a regra venderia: "normal", "magic" ou "rare_below" (Raros com ilvl < ilvl).
func bulk_candidates(rule: String, ilvl: int = 0) -> Array:
	var out: Array = []
	for it in GameState.stash():
		if typeof(it) != TYPE_DICTIONARY:
			continue
		var r := Items.rarity_of(it)
		match rule:
			"normal":
				if r == 0:
					out.append(it)
			"magic":
				if r == 1:
					out.append(it)
			"rare_below":
				if r == 2 and int(it.get("ilvl", 1)) < ilvl:
					out.append(it)
	return out

func _bulk_value(items: Array) -> int:
	var total := 0
	for it in items:
		total += Items.sell_value(it)
	return total

func _bulk_button(text: String, rule: String, ilvl: int) -> Button:
	var items := bulk_candidates(rule, ilvl)
	var b := UIKit.button("%s: %d (+%d)" % [text, items.size(), _bulk_value(items)], func(): sell_bulk(rule, ilvl))
	b.disabled = items.is_empty()
	b.tooltip_text = "Vende %d item(ns) do stash por %d Fragmentos. Dá para recomprar os últimos %d vendidos." % [items.size(), _bulk_value(items), BUYBACK_MAX]
	return b

func _build_bulk() -> void:
	UIKit.clear(bulk_row)
	for d in [["NORMAIS", func(it): return Items.rarity_of(it) == 0], ["NORMAIS + MÁGICOS", func(it): return Items.rarity_of(it) <= 1],
			["SEM MELHORIA", func(it): return Items.rarity_of(it) < 3 and not _is_upgrade(it)], ["TUDO", func(it): return Items.rarity_of(it) < 3]]:
		var b := Button.new()
		b.text = d[0]
		b.add_theme_font_override("font", UIKit.font("caps"))
		b.add_theme_font_size_override("font_size", 13)
		b.add_theme_stylebox_override("normal", UIKit.style_pad(UIKit.TEXT, UIKit.TEXT, 1, 999, 12, 3))
		b.add_theme_stylebox_override("hover", UIKit.style_pad(Color.WHITE, Color.WHITE, 1, 999, 12, 3))
		b.add_theme_stylebox_override("pressed", UIKit.style_pad(UIKit.ACCENT, UIKit.ACCENT, 1, 999, 12, 3))
		b.add_theme_color_override("font_color", UIKit.BG)
		b.add_theme_color_override("font_hover_color", UIKit.BG)
		b.set_meta("sfx", "tab")
		var pred: Callable = d[1]
		b.pressed.connect(func():
			marked = GameState.stash().filter(func(it): return typeof(it) == TYPE_DICTIONARY and pred.call(it))
			message = ""
			refresh())
		bulk_row.add_child(b)

## Melhoria = o item tem mais mods que o equipado no mesmo slot (heurística do ▲ do design).
func _is_upgrade(it: Dictionary) -> bool:
	var slot := str(it.get("slot", ""))
	if slot == "ring":
		slot = "ring1"
	var eq = GameState.chr.equipment.get(slot)
	if eq == null:
		return Items.rarity_of(it) >= 1
	return Items.rarity_of(it) > Items.rarity_of(eq)

## Vende todos os itens da regra. Devolve quantos foram vendidos.
func sell_bulk(rule: String, ilvl: int = 0) -> int:
	var items := bulk_candidates(rule, ilvl)
	if items.is_empty():
		return 0
	var total := 0
	for it in items:
		var idx := _stash_index(it)
		if idx < 0:
			continue
		var v := Items.sell_value(it)
		GameState.stash().remove_at(idx)
		_remember(it, v)
		total += v
	GameState.add_currency("fragmentos", total)
	_say("Vendidos %d itens por %d Fragmentos." % [items.size(), total])
	GameState.commit()
	return items.size()

# ------------------------------------------------------------------ stash
func _item_button(item: Dictionary, selected: bool) -> ItemButton:
	var b := ItemButton.new()
	b.custom_minimum_size = Vector2(0, 46)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.add_theme_font_size_override("font_size", 13)
	b.tooltip_text = Items.item_name(item)
	b.tip_fn = func() -> String: return Items.tooltip_bbcode(item)
	Visuals.set_button_icon(b, Visuals.item_icon_for(item), 34)
	var col: Color = Items.rarity_color(item)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, col)
	if selected:
		b.add_theme_stylebox_override("normal", UIKit.style(Color(0.2, 0.19, 0.14), UIKit.ACCENT, 2, 4, 6))
		b.add_theme_stylebox_override("hover", UIKit.style(Color(0.24, 0.23, 0.17), UIKit.ACCENT, 2, 4, 6))
	return b

func _build_stash() -> void:
	UIKit.clear(stash_grid)
	var st: Array = GameState.stash()
	for i in range(st.size() - 1, -1, -1):   # mais recentes primeiro
		if typeof(st[i]) != TYPE_DICTIONARY:
			continue
		var it: Dictionary = st[i]
		# ladrilho com ícone e preço de venda no canto (design: board "Hub: Mercador")
		var picked: bool = marked.any(func(m): return is_same(m, it))
		var b := _item_button(it, picked)
		b.custom_minimum_size = Vector2(96, 96)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Visuals.set_button_icon(b, Visuals.item_icon_for(it), 52)
		var rc: Color = Items.rarity_color(it)
		var tsb := UIKit.style(UIKit.PANEL_3 if picked else UIKit.PANEL, UIKit.ACCENT if picked else (Color(rc.r, rc.g, rc.b, 0.55) if int(it.get("rarity", 0)) >= 1 else UIKit.BORDER), 2 if picked else 1, 6, 4)
		b.add_theme_stylebox_override("normal", tsb)
		var th: StyleBoxFlat = tsb.duplicate()
		th.bg_color = UIKit.PANEL_LIGHT
		th.border_color = rc
		b.add_theme_stylebox_override("hover", th)
		b.add_theme_stylebox_override("pressed", th)
		b.tooltip_text = "%s · %d Fragmentos" % [Items.item_name(it), Items.sell_value(it)]
		var price := UIKit.num(str(Items.sell_value(it)), 12, UIKit.ACCENT)
		price.position = Vector2(8, 74)
		if picked:
			var ck := UIKit.num("✓", 14, UIKit.BG)
			var ckp := PanelContainer.new()
			ckp.add_theme_stylebox_override("panel", UIKit.style_pad(UIKit.ACCENT, UIKit.ACCENT, 0, 999, 5, 0))
			ckp.add_child(ck)
			ckp.position = Vector2(70, 6)
			ckp.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(ckp)
		if _is_upgrade(it):
			var up := UIKit.num("▲", 13, UIKit.GOOD)
			up.position = Vector2(8, 4)
			up.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(up)
		price.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(price)
		b.pressed.connect(_on_item_pressed.bind(it))
		b.right_clicked.connect(sell_item.bind(it))
		stash_grid.add_child(b)
	if st.is_empty():
		stash_grid.add_child(UIKit.label("Stash vazio.", 14, UIKit.TEXT_DIM))

func _on_item_pressed(item: Dictionary) -> void:
	sel_item = item
	var at := -1
	for i in range(marked.size()):
		if is_same(marked[i], item):
			at = i
	if at >= 0:
		marked.remove_at(at)
	else:
		marked.append(item)
	message = ""
	refresh()

func sell_selected() -> void:
	if sel_item != null:
		sell_item(sel_item)

## Vende um item do stash pelo valor em Fragmentos.
func sell_item(item: Dictionary) -> void:
	var idx := _stash_index(item)
	if idx < 0:
		return
	var v := Items.sell_value(item)
	GameState.stash().remove_at(idx)
	GameState.add_currency("fragmentos", v)
	_remember(item, v)
	if sel_item != null and is_same(sel_item, item):
		sel_item = null
	_say("Vendido: %s por %d Fragmentos." % [Items.item_name(item), v])
	GameState.commit()

# ------------------------------------------------------------------ recompra
func _build_buyback() -> void:
	UIKit.clear(buyback_box)
	if buyback_list.is_empty():
		buyback_box.add_child(UIKit.label("nada vendido ainda", 12, UIKit.TEXT_DIM))
		return
	for i in range(buyback_list.size()):
		var e: Dictionary = buyback_list[i]
		var it: Dictionary = e.item
		var b := _item_button(it, false)
		b.custom_minimum_size = Vector2(170, 38)
		b.text = "%s (%d)" % [Items.item_name(it), int(e.price)]
		b.disabled = GameState.currency("fragmentos") < int(e.price) or GameState.stash().size() >= GameState.STASH_CAP
		b.pressed.connect(buyback.bind(i))
		buyback_box.add_child(b)

## Recompra o item idx da lista de vendidos pelo preço pago.
func buyback(idx: int) -> void:
	if idx < 0 or idx >= buyback_list.size():
		return
	var e: Dictionary = buyback_list[idx]
	var price := int(e.price)
	if GameState.stash().size() >= GameState.STASH_CAP:
		_say("Stash cheio: não dá para recomprar.", false)
		refresh()
		return
	if not GameState.spend_currency("fragmentos", price):
		_say("Fragmentos insuficientes para recomprar.", false)
		refresh()
		return
	GameState.stash().append(e.item)
	buyback_list.remove_at(idx)
	_say("Recomprado: %s por %d Fragmentos." % [Items.item_name(e.item), price])
	GameState.commit()

# ------------------------------------------------------------------ câmbio
## Abas do balcão (design): Câmbio, Cartógrafo e Recompra.
func _build_counter() -> void:
	quote_label.text = QUOTES[counter_tab]
	UIKit.clear(tab_bar)
	var names := ["CÂMBIO", "CARTÓGRAFO", "RECOMPRA" + ((" · %d" % buyback_list.size()) if not buyback_list.is_empty() else "")]
	for i in range(3):
		var on: bool = i == counter_tab
		var b := Button.new()
		b.text = names[i]
		b.add_theme_font_override("font", UIKit.font("caps"))
		b.add_theme_font_size_override("font_size", 17)
		var sb := UIKit.style_pad(Color(0, 0, 0, 0), UIKit.ACCENT, 0, 0, 18, 10)
		sb.border_width_bottom = 2 if on else 0
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_color_override("font_color", UIKit.TEXT if on else UIKit.TEXT_DIM)
		b.set_meta("sfx", "tab")
		b.pressed.connect(func():
			counter_tab = i
			refresh())
		tab_bar.add_child(b)
	match counter_tab:
		0:
			_build_exchange()
		1:
			_build_cartographer()
		2:
			_build_buyback_tab()

func _build_exchange() -> void:
	UIKit.clear(exchange_box)
	var frag := GameState.currency("fragmentos")
	var hdr := UIKit.hbox(10)
	exchange_box.add_child(hdr)
	for h in [["MOEDA", 250, HORIZONTAL_ALIGNMENT_LEFT], ["TEM", 40, HORIZONTAL_ALIGNMENT_RIGHT], ["COMPRAR", 120, HORIZONTAL_ALIGNMENT_CENTER], ["VENDER", 110, HORIZONTAL_ALIGNMENT_CENTER]]:
		var l := UIKit.caps(h[0], UIKit.TEXT_DIM, 12)
		l.custom_minimum_size.x = h[1]
		l.horizontal_alignment = h[2]
		hdr.add_child(l)
	for cid in DB.CURRENCY_ORDER:
		if cid == "fragmentos":
			continue
		var c: Dictionary = DB.CURRENCIES[cid]
		var value := int(c.value)
		if value <= 0:
			continue
		var have := GameState.currency(cid)
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UIKit.style_pad(UIKit.PANEL, UIKit.BORDER, 1, 2, 12, 8))
		p.tooltip_text = "%s — %s" % [str(c.name), str(c.desc)]
		var row := UIKit.hbox(10)
		p.add_child(row)
		var col: Color = c.color
		var dot := Control.new()
		dot.custom_minimum_size = Vector2(22, 22)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.draw.connect(func():
			for k in range(6):
				dot.draw_circle(Vector2(11, 11) + Vector2(-2, -2) * (k / 6.0), 10.0 * (1.0 - k / 7.0), Color(col.r, col.g, col.b, 0.35 + k * 0.1))
			dot.draw_circle(Vector2(8, 8), 3, Color(1, 1, 1, 0.5)))
		row.add_child(dot)
		var nv := UIKit.vbox(0)
		nv.custom_minimum_size.x = 216
		nv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var nm := UIKit.label(str(c.name), 15, UIKit.TEXT)
		nm.add_theme_font_override("font", UIKit.font("body_bold"))
		nv.add_child(nm)
		var dl := UIKit.label(str(c.desc), 12, UIKit.TEXT_2)
		dl.clip_text = true
		dl.custom_minimum_size.x = 216
		nv.add_child(dl)
		row.add_child(nv)
		var h := UIKit.num(str(have), 18, UIKit.TEXT if have > 0 else UIKit.TEXT_DIM)
		h.custom_minimum_size.x = 40
		h.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(h)
		var cost: int = value * BUY_MULT
		var bb := UIKit.button("−%d ◆" % cost, buy_currency.bind(cid, 1), 120)
		bb.add_theme_font_override("font", UIKit.font("cond"))
		bb.add_theme_font_size_override("font_size", 16)
		bb.custom_minimum_size.y = 40
		bb.disabled = frag < cost
		bb.tooltip_text = "Compra 1 %s por %d Fragmentos. Clique direito: 5." % [str(c.name), cost]
		bb.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
				buy_currency(cid, 5))
		row.add_child(bb)
		var sbtn := UIKit.button_quiet("+%d ◆" % value, sell_currency.bind(cid, 1), 110)
		sbtn.add_theme_font_override("font", UIKit.font("cond"))
		sbtn.add_theme_font_size_override("font_size", 16)
		sbtn.disabled = have < 1
		sbtn.tooltip_text = "Vende 1 %s por %d Fragmentos. Clique direito: 5." % [str(c.name), value]
		sbtn.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
				sell_currency(cid, 5))
		row.add_child(sbtn)
		exchange_box.add_child(p)
	var foot := UIKit.label("O Mercador compra pelo valor e vende pelo triplo. Câmbio serve para tapar buracos, não para enriquecer.", 13, UIKit.TEXT_2)
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.custom_minimum_size.x = 520
	exchange_box.add_child(foot)

## Cartógrafo: Chave T1 por 5 Fragmentos (mesma regra do Atlas).
func _build_cartographer() -> void:
	UIKit.clear(exchange_box)
	var l := UIKit.label("O Cartógrafo vende chaves brancas, sem mods. Bom para nunca ficar sem mapa.", 15, UIKit.TEXT_2)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 520
	exchange_box.add_child(l)
	var frag := GameState.currency("fragmentos")
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.style_pad(UIKit.PANEL, UIKit.BORDER, 1, 2, 16, 14))
	var row := UIKit.hbox(16)
	p.add_child(row)
	var nv := UIKit.vbox(2)
	nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var nm := UIKit.label("Chave T1 · bioma aleatório", 17, UIKit.TEXT)
	nm.add_theme_font_override("font", UIKit.font("body_bold"))
	nv.add_child(nm)
	nv.add_child(UIKit.label("Faltam %d fragmentos" % (KEY_PRICE - frag) if frag < KEY_PRICE else "Disponível", 14, UIKit.BAD if frag < KEY_PRICE else UIKit.GOOD))
	row.add_child(nv)
	row.add_child(UIKit.num("tem %d" % GameState.data.map_keys.size(), 15, UIKit.TEXT_DIM))
	var b := UIKit.button("−%d ◆" % KEY_PRICE, func():
		if GameState.spend_currency("fragmentos", KEY_PRICE):
			var biome: String = DB.BIOME_ORDER[GameState.rng.randi() % DB.BIOME_ORDER.size()]
			GameState.data.map_keys.append(DB.new_key(1, biome))
			_say("O Cartógrafo entregou uma Chave T1 (%s)." % DB.BIOMES[biome].name)
			GameState.commit(), 110)
	b.disabled = frag < KEY_PRICE
	b.set_meta("sfx", "coin")
	row.add_child(b)
	exchange_box.add_child(p)

## Recompra: os últimos vendidos, pelo mesmo preço.
func _build_buyback_tab() -> void:
	UIKit.clear(exchange_box)
	var l := UIKit.label("Vendeu sem querer? Recompre pelo mesmo preço. Guardamos os últimos %d." % BUYBACK_MAX, 15, UIKit.TEXT_2)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 520
	exchange_box.add_child(l)
	if buyback_list.is_empty():
		exchange_box.add_child(UIKit.label("Nada vendido ainda nesta visita.", 15, UIKit.TEXT_DIM))
		return
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	exchange_box.add_child(grid)
	for i in range(buyback_list.size()):
		var e: Dictionary = buyback_list[i]
		var it: Dictionary = e.item
		var b := _item_button(it, false)
		b.custom_minimum_size = Vector2(80, 80)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		Visuals.set_button_icon(b, Visuals.item_icon_for(it), 46)
		b.tooltip_text = "Recomprar %s · %d Fragmentos" % [Items.item_name(it), int(e.price)]
		b.disabled = GameState.currency("fragmentos") < int(e.price) or GameState.stash().size() >= GameState.STASH_CAP
		var pr := UIKit.num(str(int(e.price)), 12, UIKit.ACCENT)
		pr.position = Vector2(6, 60)
		pr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(pr)
		b.pressed.connect(buyback.bind(i))
		grid.add_child(b)

## Compra n moedas por valor × 3 Fragmentos cada. Fragmentos não são negociáveis.
func buy_currency(cid: String, n: int = 1) -> bool:
	if cid == "fragmentos" or n <= 0 or not DB.CURRENCIES.has(cid):
		return false
	var value := int(DB.CURRENCIES[cid].value)
	if value <= 0:
		return false
	var cost := value * BUY_MULT * n
	if not GameState.spend_currency("fragmentos", cost):
		_say("Fragmentos insuficientes.", false)
		refresh()
		return false
	GameState.add_currency(cid, n)
	_say("Comprado: %d %s por %d Fragmentos." % [n, str(DB.CURRENCIES[cid].name), cost])
	GameState.commit()
	return true

## Vende n moedas pelo valor em Fragmentos.
func sell_currency(cid: String, n: int = 1) -> bool:
	if cid == "fragmentos" or n <= 0 or not DB.CURRENCIES.has(cid):
		return false
	var value := int(DB.CURRENCIES[cid].value)
	if value <= 0:
		return false
	if not GameState.spend_currency(cid, n):
		_say("Você não tem %d %s." % [n, str(DB.CURRENCIES[cid].name)], false)
		refresh()
		return false
	GameState.add_currency("fragmentos", value * n)
	_say("Vendido: %d %s por %d Fragmentos." % [n, str(DB.CURRENCIES[cid].name), value * n])
	GameState.commit()
	return true
