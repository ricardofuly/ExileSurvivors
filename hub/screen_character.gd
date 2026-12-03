extends Control
## Tela Personagem (GDD §15.2): equipamento (boneco de 10 slots), stash com filtro/ordenação e
## estatísticas detalhadas com tooltip de cálculo, separando Aumentado (aditivo) de Mais (multiplicativo).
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

## Boneco no molde do inventário de ARPG (design: board "Hub: Personagem"): mãos altas nas laterais,
## cabeça em cima, tronco no meio, joias em volta, botas embaixo e frascos numa moldura própria.
## slot -> Rect2 dentro do boneco (352 × 404).
const DOLL_RECTS := {
	"weapon": Rect2(14, 26, 96, 206), "helmet": Rect2(168, 10, 96, 96), "offhand": Rect2(322, 26, 96, 206),
	"armor": Rect2(168, 114, 96, 152), "amulet": Rect2(274, 116, 44, 44), "ring1": Rect2(114, 220, 44, 44),
	"ring2": Rect2(274, 220, 44, 44), "boots": Rect2(168, 280, 96, 96),
	"flask1": Rect2(152, 406, 60, 76), "flask2": Rect2(220, 406, 60, 76),
}
const DOLL := [["", "helmet", "amulet"], ["weapon", "armor", "offhand"], ["ring1", "boots", "ring2"], ["flask1", "", "flask2"]]
const DOLL_LABELS := {"ring1": "Anel 1", "ring2": "Anel 2"}
const DOLL_SHORT := {"weapon": "Arma", "offhand": "Mão sec.", "helmet": "Elmo", "armor": "Armadura", "amulet": "Amul.", "ring1": "Anel", "ring2": "Anel", "boots": "Botas", "flask1": "Vida", "flask2": "Útil"}
const FILTER_SLOTS := [
	["Todos os slots", ""], ["Arma", "weapon"], ["Mão Secundária", "offhand"], ["Capacete", "helmet"],
	["Armadura", "armor"], ["Botas", "boots"], ["Amuleto", "amulet"], ["Anel", "ring"], ["Frascos", "flask"],
]
const SORTS := ["Raridade", "Nível do item", "Slot", "Nome", "Valor de venda", "Mais recentes"]
const SLOT_ORDER := ["weapon", "offhand", "helmet", "armor", "boots", "amulet", "ring", "flask1", "flask2"]
const COL_INC := Color(0.6, 0.85, 0.78)

var sel_item = null        ## Dictionary selecionado (stash ou equipado) ou null
var sel_slot := ""         ## slot de equipamento selecionado ("" = seleção no stash)
var message := ""
var message_good := true

var doll_grid: GridContainer   ## (legado) não usado: o boneco agora é doll_box
var doll_box: Control
var doll_caption: RichTextLabel
var detail: RichTextLabel
var btn_equip: Button
var btn_equip2: Button
var btn_unequip: Button
var btn_sell: Button
var msg_label: Label
var stash_grid: GridContainer
var stash_count: Label
var opt_slot: OptionButton
var opt_rarity: OptionButton
var opt_sort: OptionButton
var stats_box: VBoxContainer
var chips_box: HBoxContainer
var detail_card: PanelContainer

# ================================================================== construção
func _ready() -> void:
	# colunas do design: atributos e estatísticas | boneco | stash + cartão do item
	var root := UIKit.hbox(0)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	root.add_child(_build_right())
	root.add_child(_build_left())
	root.add_child(_build_center())
	refresh()

func _column(w: float, line_right: bool) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UIKit.style_pad(Color(0, 0, 0, 0), UIKit.BORDER, 0, 0, 22, 22)
	sb.border_width_right = 1 if line_right else 0
	p.add_theme_stylebox_override("panel", sb)
	if w > 0.0:
		p.custom_minimum_size.x = w
	return p

## Boneco (coluna do meio).
func _build_left() -> Control:
	var p := _column(476, true)
	var v := UIKit.vbox(12)
	p.add_child(v)
	v.add_child(UIKit.caps("Equipado"))
	doll_box = Control.new()
	doll_box.custom_minimum_size = Vector2(432, 500)
	doll_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	doll_box.draw.connect(_draw_doll_bg)
	v.add_child(doll_box)
	doll_caption = UIKit.rich("", Vector2(420, 0))
	v.add_child(doll_caption)
	msg_label = UIKit.label("", 14, UIKit.TEXT_DIM)
	msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_label.custom_minimum_size = Vector2(420, 36)
	v.add_child(msg_label)
	return p

## Stash com filtros em chips + cartão do item à direita.
func _build_center() -> Control:
	var p := _column(0, false)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h := UIKit.hbox(26)
	p.add_child(h)
	var v := UIKit.vbox(12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	stash_count = UIKit.caps("Stash", UIKit.TEXT_DIM, 13)
	v.add_child(stash_count)
	var head := UIKit.hbox(8)
	v.add_child(head)
	chips_box = UIKit.hbox(6)
	head.add_child(chips_box)
	# filtros e ordenação reais (OptionButtons ficam ocultos; os chips mexem neles)
	opt_slot = OptionButton.new()
	for f in FILTER_SLOTS:
		opt_slot.add_item(f[0])
	opt_rarity = OptionButton.new()
	opt_rarity.add_item("Todas as raridades")
	for n in DB.RARITY_NAMES:
		opt_rarity.add_item(n)
	opt_sort = OptionButton.new()
	for s2 in SORTS:
		opt_sort.add_item("Ordenar: " + s2)
	for o in [opt_slot, opt_rarity, opt_sort]:
		o.visible = false
		o.item_selected.connect(func(_i): refresh())
		head.add_child(o)
	stash_grid = GridContainer.new()
	stash_grid.columns = 6
	stash_grid.add_theme_constant_override("h_separation", 9)
	stash_grid.add_theme_constant_override("v_separation", 9)
	v.add_child(UIKit.scroll(stash_grid))
	var hint := UIKit.label("Clique seleciona · botão direito equipa ou desequipa · passe o mouse para comparar", 13, UIKit.TEXT_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 260
	v.add_child(hint)
	# cartão do item
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UIKit.style(UIKit.PANEL, UIKit.BORDER_STRONG, 1, 2, 22))
	card.custom_minimum_size.x = 350
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	detail_card = card
	h.add_child(card)
	var cv := UIKit.vbox(14)
	card.add_child(cv)
	detail = UIKit.rich("", Vector2(306, 0))
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(detail)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	cv.add_child(row)
	btn_equip = UIKit.button_primary("EQUIPAR", func(): equip_selected())
	btn_equip2 = UIKit.button("ANEL 2", func(): equip_selected("ring2"))
	btn_equip2.tooltip_text = "Equipa no segundo slot de anel."
	btn_unequip = UIKit.button("DESEQUIPAR", func(): unequip_selected())
	btn_sell = UIKit.button_quiet("VENDER", func(): sell_selected())
	for b in [btn_equip, btn_equip2, btn_unequip, btn_sell]:
		b.add_theme_font_override("font", UIKit.font("caps"))
		b.add_theme_font_size_override("font_size", 16)
		b.custom_minimum_size.y = 46
		row.add_child(b)
	_build_chips()
	return p

## Chips de filtro (design: TUDO, RAROS, ÚNICOS, ARMAS) ligados aos OptionButtons.
func _build_chips() -> void:
	UIKit.clear(chips_box)
	var defs := [["TUDO", 0, 0], ["RAROS", 0, 3], ["ÚNICOS", 0, 4], ["ARMAS", 1, 0]]
	for d in defs:
		var on: bool = opt_slot.selected == d[1] and opt_rarity.selected == d[2]
		var b := Button.new()
		b.text = d[0]
		b.add_theme_font_override("font", UIKit.font("caps"))
		b.add_theme_font_size_override("font_size", 13)
		var sb := UIKit.style_pad(UIKit.TEXT if on else Color(0, 0, 0, 0), UIKit.TEXT if on else UIKit.BORDER_STRONG, 1, 999, 11, 3)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", UIKit.style_pad(UIKit.TEXT if on else UIKit.PANEL_LIGHT, UIKit.TEXT, 1, 999, 11, 3))
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_color_override("font_color", UIKit.BG if on else UIKit.TEXT_2)
		b.add_theme_color_override("font_hover_color", UIKit.BG if on else UIKit.TEXT)
		b.set_meta("sfx", "tab")
		b.pressed.connect(func():
			opt_slot.select(d[1])
			opt_rarity.select(d[2])
			refresh())
		chips_box.add_child(b)

## Atributos e estatísticas (coluna da esquerda).
func _build_right() -> Control:
	var p := _column(270, true)
	stats_box = UIKit.vbox(14)
	p.add_child(stats_box)
	return p

# ================================================================== refresh
func refresh() -> void:
	if doll_box == null:
		return
	_validate_selection()
	_build_doll()
	_build_stash()
	_build_detail()
	_build_stats()
	_build_chips()
	if detail_card != null:
		var bc: Color = Items.rarity_color(sel_item) if sel_item != null else UIKit.BORDER_STRONG
		detail_card.add_theme_stylebox_override("panel", UIKit.style(UIKit.PANEL, bc, 1, 2, 22))

func _stash_index(item) -> int:
	if typeof(item) != TYPE_DICTIONARY:
		return -1
	var st: Array = GameState.stash()
	for i in range(st.size()):
		if is_same(st[i], item):
			return i
	return -1

func _equipped(slot: String):
	return GameState.chr.equipment.get(slot)

func _validate_selection() -> void:
	if sel_slot != "":
		sel_item = _equipped(sel_slot)
	elif sel_item != null and _stash_index(sel_item) < 0:
		sel_item = null

func _say(text: String, good: bool = true) -> void:
	message = text
	message_good = good

## Slot de equipamento onde o item entraria por padrão (anel: o slot livre, senão o Anel 1).
func _target_slot(item: Dictionary) -> String:
	var slots: Array = Items.equip_slots_for(item)
	if slots.is_empty():
		return ""
	for s in slots:
		if _equipped(s) == null:
			return s
	return slots[0]

func _style_item_button(b: Button, color: Color, selected: bool) -> void:
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, color)
	b.add_theme_font_size_override("font_size", 13)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if selected:
		b.add_theme_stylebox_override("normal", UIKit.style(Color(0.2, 0.19, 0.14), UIKit.ACCENT, 2, 4, 6))
		b.add_theme_stylebox_override("hover", UIKit.style(Color(0.24, 0.23, 0.17), UIKit.ACCENT, 2, 4, 6))

# ------------------------------------------------------------------ boneco
func _build_doll() -> void:
	UIKit.clear(doll_box)
	for slot in DOLL_RECTS:
		var r: Rect2 = DOLL_RECTS[slot]
		var it = _equipped(slot)
		var b := ItemButton.new()
		b.position = r.position
		b.size = r.size
		b.custom_minimum_size = r.size
		b.focus_mode = Control.FOCUS_NONE
		var slot_name: String = DOLL_LABELS.get(slot, GameState.SLOT_NAMES.get(slot, slot))
		var col: Color = UIKit.TEXT_DIM if it == null else Items.rarity_color(it)
		var selected: bool = sel_slot == slot
		var border: Color = UIKit.ACCENT if selected else (Color(0.23, 0.21, 0.17) if it == null else Color(col.r, col.g, col.b, 0.75))
		var sb := UIKit.style(Color("0f1012"), border, 2 if selected else 1, 3, 2)
		sb.shadow_color = Color(UIKit.ACCENT.r, UIKit.ACCENT.g, UIKit.ACCENT.b, 0.35) if selected else Color(0, 0, 0, 0.6)
		sb.shadow_size = 10 if selected else 3
		b.add_theme_stylebox_override("normal", sb)
		var hov: StyleBoxFlat = sb.duplicate()
		hov.bg_color = Color("16181c")
		hov.border_color = UIKit.ACCENT_HI if it != null else Color(0.4, 0.36, 0.28)
		b.add_theme_stylebox_override("hover", hov)
		b.add_theme_stylebox_override("pressed", hov)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		if it == null:
			b.text = DOLL_SHORT.get(slot, slot_name)
			b.add_theme_font_override("font", UIKit.font("cond"))
			b.add_theme_font_size_override("font_size", 11 if r.size.x < 60 else 13)
			b.add_theme_color_override("font_color", Color(0.43, 0.42, 0.38))
			b.tooltip_text = "%s: vazio. Clique para ver no stash os itens deste slot." % slot_name
		else:
			b.tooltip_text = Items.item_name(it)
			if not slot.begins_with("flask"):
				Visuals.set_button_icon(b, Visuals.item_icon_for(it), int(minf(r.size.x, r.size.y) * 0.82))
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.expand_icon = false
			b.tip_fn = _equipped_tip.bind(slot)
		b.pressed.connect(_on_doll_pressed.bind(slot))
		b.right_clicked.connect(_on_doll_right.bind(slot))
		b.mouse_entered.connect(func():
			doll_caption.text = "[color=%s]%s[/color]  [b][color=%s]%s[/color][/b]" % [UIKit.hex(UIKit.TEXT_DIM), slot_name.to_upper(), UIKit.hex(col),
				"vazio" if it == null else Items.item_name(it)])
		doll_box.add_child(b)
		if slot.begins_with("flask"):
			_add_flask_gauge(b, slot, it)
	if doll_caption.text == "":
		doll_caption.text = "[color=%s]Passe o mouse num slot · clique direito desequipa[/color]" % UIKit.hex(UIKit.TEXT_DIM)

## Frasco no slot: o modelo do frasco equipado cheio, com marcas por carga (vida) ou a duração
## (utilitário) embaixo; slot vazio mostra a silhueta vazia do frasco padrão, apagada.
func _add_flask_gauge(b: Control, slot: String, it) -> void:
	var g := FlaskGauge.new().set_base(FlaskGauge.base_for_slot(slot))
	g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	g.offset_left = 4
	g.offset_right = -4
	g.offset_top = 3
	g.offset_bottom = -14
	b.add_child(g)
	var cap := Label.new()
	cap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	cap.offset_top = -15
	cap.offset_bottom = -1
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.add_theme_font_override("font", UIKit.font("cond"))
	cap.add_theme_font_size_override("font_size", 11)
	b.add_child(cap)
	if it == null:
		g.set_level(0.0)
		g.modulate = Color(1, 1, 1, 0.3)
		b.text = ""
		cap.text = DOLL_SHORT.get(slot, slot)
		cap.add_theme_color_override("font_color", Color(0.43, 0.42, 0.38))
		return
	if slot == "flask1":
		var n := FlaskGauge.life_charges(it)
		g.set_level(1.0, -1.0, n)
		cap.text = "%d cargas" % n
		cap.add_theme_color_override("font_color", UIKit.LIFE.lightened(0.3))
	else:
		g.set_level(1.0)
		cap.text = "%s s" % str(snappedf(float(it.get("flask_duration", 0.0)), 0.1)).trim_suffix(".0")
		cap.add_theme_color_override("font_color", Color(0.55, 0.9, 0.85))

## Fundo de pedra do boneco: brilho atrás do tronco, textura de riscos e moldura dos frascos.
func _draw_doll_bg() -> void:
	var sz: Vector2 = doll_box.size
	doll_box.draw_rect(Rect2(Vector2.ZERO, sz), Color("101113"))
	for i in range(10):
		doll_box.draw_circle(Vector2(sz.x * 0.5, 150), 40.0 + i * 16.0, Color(0.95, 0.64, 0.24, 0.012))
	for k in range(0, int(sz.x + sz.y), 9):
		doll_box.draw_line(Vector2(k, 0), Vector2(k - sz.y * 0.47, sz.y), Color(1, 1, 1, 0.012), 1.0)
	doll_box.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.23, 0.2, 0.15), false, 1.0)
	var fr := Rect2(136, 396, 160, 96)
	doll_box.draw_rect(fr, Color("0b0c0d"))
	doll_box.draw_rect(fr, Color(0.29, 0.24, 0.16), false, 1.0)

func _equipped_tip(slot: String) -> String:
	var it = _equipped(slot)
	if it == null:
		return ""
	return "[color=%s]Equipado · botão direito desequipa[/color]\n%s" % [UIKit.hex(UIKit.TEXT_DIM), Items.tooltip_bbcode(it)]

func _on_doll_pressed(slot: String) -> void:
	select_equipped(slot)
	if _equipped(slot) == null:
		# slot vazio: mostra no stash o que serve nele
		var cat := Items.norm_slot(slot)
		if cat == "flask1" or cat == "flask2":
			cat = "flask"
		for i in range(FILTER_SLOTS.size()):
			if FILTER_SLOTS[i][1] == cat:
				opt_slot.select(i)
	refresh()

func _on_doll_right(slot: String) -> void:
	select_equipped(slot)
	unequip_selected()

# ------------------------------------------------------------------ stash
func _passes_filter(item: Dictionary) -> bool:
	var want: String = FILTER_SLOTS[clampi(opt_slot.selected, 0, FILTER_SLOTS.size() - 1)][1]
	var slot := str(item.get("slot", ""))
	if want == "flask":
		if slot != "flask1" and slot != "flask2":
			return false
	elif want != "" and slot != want:
		return false
	var rar := opt_rarity.selected - 1
	if rar >= 0 and Items.rarity_of(item) != rar:
		return false
	return true

func _sort_less(a: Array, b: Array, mode: int) -> bool:
	var ia: Dictionary = a[0]
	var ib: Dictionary = b[0]
	var ka = 0
	var kb = 0
	match mode:
		0:
			ka = -Items.rarity_of(ia) * 1000 - int(ia.get("ilvl", 1))
			kb = -Items.rarity_of(ib) * 1000 - int(ib.get("ilvl", 1))
		1:
			ka = -int(ia.get("ilvl", 1)) * 10 - Items.rarity_of(ia)
			kb = -int(ib.get("ilvl", 1)) * 10 - Items.rarity_of(ib)
		2:
			ka = SLOT_ORDER.find(str(ia.get("slot", ""))) * 10 - Items.rarity_of(ia)
			kb = SLOT_ORDER.find(str(ib.get("slot", ""))) * 10 - Items.rarity_of(ib)
		3:
			ka = Items.item_name(ia).to_lower()
			kb = Items.item_name(ib).to_lower()
		4:
			ka = -Items.sell_value(ia)
			kb = -Items.sell_value(ib)
		_:
			ka = -int(a[1])
			kb = -int(b[1])
	if ka == kb:
		return int(a[1]) < int(b[1])
	return ka < kb

func _build_stash() -> void:
	UIKit.clear(stash_grid)
	var st: Array = GameState.stash()
	var entries: Array = []
	for i in range(st.size()):
		if typeof(st[i]) == TYPE_DICTIONARY and _passes_filter(st[i]):
			entries.append([st[i], i])
	var mode := opt_sort.selected
	entries.sort_custom(func(a, b): return _sort_less(a, b, mode))
	stash_count.text = "STASH · %d / %d" % [st.size(), GameState.STASH_CAP]
	stash_count.add_theme_color_override("font_color", UIKit.BAD if st.size() >= GameState.STASH_CAP else UIKit.TEXT_DIM)
	for e in entries:
		var it: Dictionary = e[0]
		# ladrilho quadrado com o ícone (stash no molde do design)
		var b := ItemButton.new()
		b.custom_minimum_size = Vector2(58, 58)
		b.tooltip_text = Items.item_name(it)
		Visuals.set_button_icon(b, Visuals.item_icon_for(it), 44)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.tip_fn = _stash_tip.bind(it)
		var rc: Color = Items.rarity_color(it)
		var picked: bool = sel_slot == "" and sel_item != null and is_same(sel_item, it)
		var tsb := UIKit.style(UIKit.PANEL_3 if picked else UIKit.PANEL, UIKit.ACCENT if picked else (Color(rc.r, rc.g, rc.b, 0.55) if int(it.get("rarity", 0)) >= 1 else UIKit.BORDER), 2 if picked else 1, 6, 4)
		if picked:
			tsb.shadow_color = Color(UIKit.ACCENT.r, UIKit.ACCENT.g, UIKit.ACCENT.b, 0.35)
			tsb.shadow_size = 8
		b.add_theme_stylebox_override("normal", tsb)
		var th: StyleBoxFlat = tsb.duplicate()
		th.bg_color = UIKit.PANEL_LIGHT
		th.border_color = rc
		b.add_theme_stylebox_override("hover", th)
		b.add_theme_stylebox_override("pressed", th)
		var lv := UIKit.num(str(int(it.get("ilvl", 1))), 11, UIKit.TEXT_DIM)
		lv.position = Vector2(4, 40)
		lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(lv)
		b.pressed.connect(_on_stash_pressed.bind(it))
		b.right_clicked.connect(_on_stash_right.bind(it))
		b.set_meta("tut_item", it)           # tutorial do hub: destaca um item que dá para equipar
		stash_grid.add_child(b)
	if entries.is_empty():
		stash_grid.add_child(UIKit.label("Nenhum item no stash." if st.is_empty() else "Nenhum item com este filtro.", 14, UIKit.TEXT_DIM))

## Tooltip do item + diferença contra o que está equipado no slot de destino.
func _compare_block(item: Dictionary) -> String:
	var slot := _target_slot(item)
	if slot == "":
		return ""
	var dim := UIKit.hex(UIKit.TEXT_DIM)
	var old = _equipped(slot)
	var slot_name: String = DOLL_LABELS.get(slot, GameState.SLOT_NAMES.get(slot, slot))
	var head := ""
	if old == null:
		head = "[color=%s]Ao equipar (%s está vazio):[/color]" % [dim, slot_name]
	else:
		head = "[color=%s]Ao trocar por[/color] [color=%s]%s[/color] [color=%s](%s):[/color]" % [dim, UIKit.hex(Items.rarity_color(old)), Items.item_name(old), dim, slot_name]
	return "%s\n%s" % [head, Items.compare_bbcode(item, old)]

func _stash_tip(item: Dictionary) -> String:
	return "%s\n\n%s" % [Items.tooltip_bbcode(item), _compare_block(item)]

func _on_stash_pressed(item: Dictionary) -> void:
	select_stash_item(item)
	refresh()

func _on_stash_right(item: Dictionary) -> void:
	select_stash_item(item)
	equip_selected()

# ------------------------------------------------------------------ detalhe + ações
func _build_detail() -> void:
	var dim := UIKit.hex(UIKit.TEXT_DIM)
	var in_stash := sel_slot == "" and sel_item != null
	if sel_item == null:
		if sel_slot != "":
			detail.text = "[color=%s]%s vazio. Escolha um item no stash e clique em Equipar.[/color]" % [dim, str(GameState.SLOT_NAMES.get(sel_slot, sel_slot))]
		else:
			detail.text = "[color=%s]Selecione um item equipado ou do stash.[/color]" % dim
	elif in_stash:
		detail.text = _stash_tip(sel_item)
	else:
		detail.text = "[color=%s]Equipado[/color]\n%s" % [dim, Items.tooltip_bbcode(sel_item)]
	btn_equip.disabled = not in_stash
	btn_equip.tooltip_text = "Equipa o item selecionado do stash (troca com o que estiver no slot)." if in_stash else "Selecione um item do stash."
	btn_equip2.visible = in_stash and str(sel_item.get("slot", "")) == "ring"
	btn_unequip.disabled = not (sel_slot != "" and sel_item != null)
	btn_unequip.tooltip_text = "Devolve o item equipado ao stash." if not btn_unequip.disabled else "Selecione um item equipado."
	btn_sell.disabled = not in_stash
	if in_stash:
		btn_sell.text = "Vender (+%d)" % Items.sell_value(sel_item)
		btn_sell.tooltip_text = "Vende o item por %d Fragmentos. Não dá para desfazer aqui (o Mercador tem recompra)." % Items.sell_value(sel_item)
	else:
		btn_sell.text = "Vender"
		btn_sell.tooltip_text = "Desequipe o item antes de vender." if sel_item != null else "Selecione um item do stash."
	msg_label.text = message
	msg_label.add_theme_color_override("font_color", UIKit.GOOD if message_good else UIKit.BAD)

func select_stash_item(item: Dictionary) -> void:
	sel_slot = ""
	sel_item = item if _stash_index(item) >= 0 else null

func select_equipped(slot: String) -> void:
	if not GameState.EQUIP_SLOTS.has(slot):
		return
	sel_slot = slot
	sel_item = _equipped(slot)

## Equipa o item do stash selecionado. slot "" = slot padrão do item.
func equip_selected(slot: String = "") -> void:
	if sel_item == null or sel_slot != "" or _stash_index(sel_item) < 0:
		return
	var item: Dictionary = sel_item
	if slot == "":
		slot = _target_slot(item)
	if slot == "" or not Items.slot_accepts(slot, item):
		_say("%s não pode ser equipado nesse slot." % Items.item_name(item), false)
		refresh()
		return
	var block := GameState.equip_block_reason(item, slot)
	if block != "":
		_say(block, false)
		refresh()
		return
	# remove por identidade (dois itens podem ser iguais em valor) e troca com o equipado
	var old = _equipped(slot)
	GameState.stash().remove_at(_stash_index(item))
	GameState.chr.equipment[slot] = item
	Sound.sfx("equip")
	if old != null:
		GameState.strip_item_supports(old)
		GameState.stash().append(old)
	sel_slot = slot
	sel_item = item
	_say("Equipado: %s." % Items.item_name(item))
	GameState.commit()

func unequip_selected() -> void:
	if sel_slot == "" or _equipped(sel_slot) == null:
		return
	if GameState.stash().size() >= GameState.STASH_CAP:
		_say("Stash cheio: venda ou equipe algo antes de desequipar.", false)
		refresh()
		return
	var item: Dictionary = _equipped(sel_slot)
	GameState.unequip(sel_slot)
	sel_slot = ""
	sel_item = item
	_say("Desequipado: %s." % Items.item_name(item))
	GameState.commit()

func sell_selected() -> void:
	if sel_item == null or sel_slot != "":
		return
	var idx := _stash_index(sel_item)
	if idx < 0:
		return
	var item: Dictionary = sel_item
	var value := Items.sell_value(item)
	GameState.stash().remove_at(idx)
	GameState.add_currency("fragmentos", value)
	sel_item = null
	_say("Vendido: %s por %d Fragmentos." % [Items.item_name(item), value])
	GameState.commit()

# ================================================================== estatísticas
func _fmt(v: float, dec: int = 1) -> String:
	var s := ("%." + str(dec) + "f") % v
	if s.contains("."):
		s = s.rstrip("0").rstrip(".")
	if s == "-0" or s == "":
		s = "0"
	return s.replace(".", ",")

func _signed(v: float, suffix: String = "") -> String:
	return "%s%s%s" % [("+" if v >= 0.0 else "−"), _fmt(absf(v)), suffix]

func _section(title: String) -> void:
	var l := UIKit.label(title, 14, UIKit.ACCENT)
	stats_box.add_child(l)

func _pair_cell(grid: GridContainer, name_text: String, value_text: String, tip: String, color: Color = UIKit.TEXT) -> void:
	var cell := UIKit.hbox(6)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.mouse_filter = Control.MOUSE_FILTER_STOP
	cell.tooltip_text = tip
	var n := UIKit.label(name_text, 13, UIKit.TEXT_DIM)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_child(n)
	cell.add_child(UIKit.label(value_text, 14, color))
	grid.add_child(cell)

## Tooltip de cálculo: (base + fixo) × (1 + Aumentado) × Mais.
func _calc_tip(sb: StatBlock, stat: String, base: float, extra: String = "") -> String:
	var def: Dictionary = DB.STATS.get(stat, {"name": stat})
	var t := "%s\n(base %s + fixo %s) × (1 + %s%% Aumentado) × %s Mais = %s" % [
		str(def.name), _fmt(base), _fmt(sb.f(stat)), _fmt(sb.i(stat) * 100.0), _fmt(sb.m(stat), 2), _fmt(sb.val(stat, base))]
	t += "\n\nAumentado: todas as fontes somam num único bônus.\nMais: cada fonte multiplica o resultado separadamente."
	if extra != "":
		t += "\n\n" + extra
	return t

func _res_tip(sb: StatBlock, stat: String, final_value: float) -> String:
	var own := sb.f(stat)
	var all := sb.f("res_all")
	var t := "%s\n%s%% (própria) + %s%% (todas as resistências) = %s%%" % [str(DB.STATS[stat].name), _fmt(own), _fmt(all), _fmt(own + all)]
	if own + all > 75.0:
		t += "\nTeto de 75%%: %s%% sobrando (protege contra penalidades de mapa)." % _fmt(own + all - 75.0)
	else:
		t += "\nTeto de 75%."
	t += "\nValor efetivo: %s%%" % _fmt(final_value)
	return t

func _build_stats() -> void:
	UIKit.clear(stats_box)
	var sb: StatBlock = GameState.build_stats()
	var sm: Dictionary = GameState.summary(sb)
	# atributos em três blocos (design)
	var at := UIKit.hbox(8)
	stats_box.add_child(at)
	for a in [["FOR", "str", "+2 de Vida e +0,2% de Dano Físico por ponto."], ["DES", "dex", "+0,5% de Velocidade de Projétil e +0,15% de Esquiva por ponto."],
			["INT", "int", "+1 de Escudo e +0,2% de Dano Elemental por ponto."]]:
		var tp := PanelContainer.new()
		tp.add_theme_stylebox_override("panel", UIKit.style_pad(UIKit.PANEL, UIKit.BORDER, 1, 2, 10, 6))
		tp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tp.tooltip_text = _calc_tip(sb, a[1], 0.0, a[2])
		var th := UIKit.hbox(4)
		tp.add_child(th)
		var cap := UIKit.caps(a[0], DB.ATTR_COLORS[a[1]], 12)
		cap.size_flags_vertical = Control.SIZE_SHRINK_END
		th.add_child(cap)
		th.add_child(UIKit.num(_fmt(float(sm[a[1]]), 0), 26))
		at.add_child(tp)
	var rows := UIKit.vbox(10)
	stats_box.add_child(rows)
	var res3 := "%s · %s · %s" % [_fmt(float(sm.res_fire), 0), _fmt(float(sm.res_cold), 0), _fmt(float(sm.res_lightning), 0)]
	for r in [["Vida", _fmt(float(sm.life), 0), _calc_tip(sb, "life", 100.0, "Cada ponto de Força dá +2 de Vida."), UIKit.TEXT],
			["Escudo de energia", _fmt(float(sm.es), 0), _calc_tip(sb, "es", 0.0, "Absorve dano antes da Vida e recarrega fora de combate."), Color("6cb6ff")],
			["Armadura", _fmt(float(sm.armor), 0), _calc_tip(sb, "armor", 0.0, "Reduz dano físico com retornos decrescentes."), UIKit.TEXT],
			["Esquiva", _fmt(float(sm.evasion), 0) + "%", _calc_tip(sb, "evasion", 0.0, "Chance de evitar um acerto. Teto de 60%."), UIKit.TEXT],
			["Res. fogo · gelo · raio", res3, _res_tip(sb, "res_fire", float(sm.res_fire)), UIKit.TEXT],
			["Res. caos", _fmt(float(sm.res_chaos), 0) + "%", _res_tip(sb, "res_chaos", float(sm.res_chaos)), UIKit.TEXT],
			["Chance de crítico", _fmt(float(sm.crit_chance), 0) + "%", "Chance de Crítico\n(5%% base + %s%% fixo) × (1 + %s%% Aumentado)" % [_fmt(sb.f("crit_chance")), _fmt(sb.i("crit_chance") * 100.0)], UIKit.TEXT],
			["Recuperação de ciclo", "+" + _fmt(float(sm.cooldown) * 100.0, 0) + "%", "Soma de Aumentado, teto de 60%.", UIKit.TEXT],
			["Movimento", _fmt(float(sm.move_speed)) + " m/s", "6 m/s × (1 + %s%% Aumentado)" % _fmt(sb.i("move_speed") * 100.0), UIKit.TEXT],
			["Espírito", "%s / %s" % [_fmt(GameState.spirit_used(), 0), _fmt(float(sm.spirit), 0)], "Auras reservam Espírito.", UIKit.TEXT]]:
		var rh := UIKit.hbox(8)
		rh.mouse_filter = Control.MOUSE_FILTER_STOP
		rh.tooltip_text = r[2]
		var nl := UIKit.label(r[0], 16, UIKit.TEXT_2)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rh.add_child(nl)
		rh.add_child(UIKit.num(r[1], 21, r[3]))
		rows.add_child(rh)
	stats_box.add_child(UIKit.hair())
	stats_box.add_child(UIKit.caps("Como o dano é calculado", UIKit.TEXT_DIM, 12))
	var how := UIKit.label("Aumentado soma num pool só. Mais multiplica, um por um. Por isso um suporte \"Mais\" vale mais com builds já fortes.", 15, UIKit.TEXT_2)
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.custom_minimum_size.x = 226
	stats_box.add_child(how)


func _mod_row(name_text: String, flat_text: String, inc_text: String, more_text: String, tip: String, c_flat: Color, c_inc: Color, c_more: Color, size: int) -> void:
	var row := UIKit.hbox(6)
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.tooltip_text = tip
	var n := UIKit.label(name_text, size, UIKit.TEXT if tip != "" else UIKit.TEXT_DIM)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.clip_text = true
	row.add_child(n)
	var widths := [58.0, 78.0, 92.0]
	var texts := [flat_text, inc_text, more_text]
	var colors := [c_flat, c_inc, c_more]
	for k in range(3):
		var txt: String = texts[k]
		var col: Color = colors[k]
		var l := UIKit.label(txt, size, UIKit.TEXT_DIM if txt == "—" else col)
		l.custom_minimum_size.x = widths[k]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(l)
	stats_box.add_child(row)
