extends Control
## Tela Gemas (GDD §7.1, modelo PoE 2): 4 slots de skill com sockets de suporte, Bolsa de Gemas,
## gravação de gemas brutas, Vínculo (+socket) e Cinzel (+qualidade).
## Contrato do hub: monta a UI em _ready() e expõe refresh(). Toda mutação termina em GameState.commit().

const MAX_SOCKETS := 5
const MAX_QUALITY := 20
const QUALITY_STEP := 5
const SIDE_W := 500.0
const TAG_NAMES := {
	"projectile": "Projétil", "spell": "Magia", "attack": "Ataque", "fire": "Fogo", "cold": "Gelo", "lightning": "Raio",
	"phys": "Físico", "chaos": "Caos", "area": "Área", "chain": "Corrente", "melee": "Corpo a corpo", "orbital": "Orbital",
	"zone": "Zona", "nova": "Nova", "trap": "Armadilha", "totem": "Totem", "aura": "Aura", "mark": "Marca", "minion": "Lacaio",
	"beam": "Feixe",
}
const AIM_NAMES := {"nearest": "mais próximo", "densest": "grupo mais denso", "forward": "à frente do movimento",
	"random": "aleatório", "strongest": "inimigo mais forte", "around": "ao redor"}
const COUNT_NAMES := {"projectile": "projétil", "chain": "raio", "orbital": "lâmina", "zone": "zona", "trap": "armadilha",
	"totem": "totem", "mark": "alvo marcado", "minion": "lacaio", "melee": "golpe", "nova": "pulso"}

var slots_box: VBoxContainer   ## coluna do meio: skill selecionada + Habilidades de Item
var skill_list: VBoxContainer   ## coluna da esquerda: cartões das skills
var side_tabs: HBoxContainer
var sel_slot := 0
var side_mode := 0              ## 0 suportes, 1 gemas e bolsa
var side_box: VBoxContainer
var msg_label: Label
var picker: Control
var picker_title: Label
var picker_list: VBoxContainer

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# colunas do design: skills equipadas | skill selecionada | suportes possuídos
	var root := UIKit.hbox(0)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var left := _column(400, false, true)
	root.add_child(left)
	var lv := UIKit.vbox(12)
	left.add_child(lv)
	lv.add_child(UIKit.caps("Skills equipadas"))
	skill_list = UIKit.vbox(12)
	lv.add_child(UIKit.scroll(skill_list))

	var mid := _column(0, false, false)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(mid)
	slots_box = UIKit.vbox(16)
	mid.add_child(UIKit.scroll(slots_box))

	var side_panel := _column(360, true, false)
	root.add_child(side_panel)
	var sv := UIKit.vbox(12)
	side_panel.add_child(sv)
	side_tabs = UIKit.hbox(14)
	sv.add_child(side_tabs)
	side_box = UIKit.vbox(10)
	sv.add_child(UIKit.scroll(side_box))

	# --- seletor modal (dentro da própria tela; sem janelas)
	picker = Control.new()
	picker.add_to_group(Gamepad.OVERLAY_GROUP)
	picker.set_meta("gamepad_back", close_picker)
	picker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picker.visible = false
	add_child(picker)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			close_picker())
	picker.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picker.add_child(center)
	var pp := UIKit.panel(UIKit.PANEL, UIKit.ACCENT)
	pp.custom_minimum_size = Vector2(820, 640)
	center.add_child(pp)
	var pv := UIKit.vbox(8)
	pp.add_child(pv)
	var head := UIKit.hbox(8)
	pv.add_child(head)
	picker_title = UIKit.label("", 18, UIKit.ACCENT)
	picker_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(picker_title)
	head.add_child(UIKit.button("Cancelar", close_picker, 110))
	picker_list = UIKit.vbox(6)
	pv.add_child(UIKit.scroll(picker_list))
	refresh()

# ================================================================== refresh
func refresh() -> void:
	if slots_box == null:
		return
	UIKit.clear(slots_box)
	UIKit.clear(skill_list)
	var chr: Dictionary = GameState.chr
	sel_slot = clampi(sel_slot, 0, GameState.SKILL_SLOTS - 1)
	for i in range(GameState.SKILL_SLOTS):
		skill_list.add_child(_slot_card(i, chr))
	slots_box.add_child(_build_slot(sel_slot, chr))
	_build_item_skills()
	_build_side_tabs()
	_build_side(chr)

func _column(w: float, line_left: bool, line_right: bool) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UIKit.style_pad(Color(0, 0, 0, 0), UIKit.BORDER, 0, 0, 22, 24)
	sb.border_width_left = 1 if line_left else 0
	sb.border_width_right = 1 if line_right else 0
	p.add_theme_stylebox_override("panel", sb)
	if w > 0.0:
		p.custom_minimum_size.x = w
	return p

## Losango (contorno) na cor do atributo, com o ícone da gema dentro.
func _gem_seal(gid: String, col: Color, size: float = 44.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(size, size)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = Visuals.gem_icon(gid) if gid != "" else null
	c.draw.connect(func():
		var m := Vector2(size, size) * 0.5
		var r := size * 0.48
		var pts := PackedVector2Array([m + Vector2(0, -r), m + Vector2(r, 0), m + Vector2(0, r), m + Vector2(-r, 0), m + Vector2(0, -r)])
		c.draw_polyline(pts, col, 1.5, true)
		if tex != null:
			c.draw_texture_rect(tex, Rect2(m - Vector2(size, size) * 0.28, Vector2(size, size) * 0.56), false))
	return c

## Cartão de skill na lista (design): losango, nome, etiquetas, sockets em losangos, chip RECEITA.
func _slot_card(i: int, chr: Dictionary) -> Control:
	var skill = chr.skills[i]
	var on: bool = i == sel_slot
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 100)
	var sb := UIKit.style(UIKit.PANEL, UIKit.ACCENT if on else UIKit.BORDER_STRONG, 1, 2, 0)
	b.add_theme_stylebox_override("normal", sb)
	var hv: StyleBoxFlat = sb.duplicate()
	hv.bg_color = UIKit.PANEL_LIGHT
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	b.set_meta("sfx", "tab")
	b.set_meta("tut_slot_free", skill == null)   # tutorial do hub: slot livre para equipar gema
	b.pressed.connect(func():
		sel_slot = i
		refresh())
	var v := UIKit.vbox(6)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 16
	v.offset_right = -16
	v.offset_top = 14
	v.offset_bottom = -12
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var h := UIKit.hbox(12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(h)
	if skill == null or not DB.GEMS.has(skill.gem):
		h.add_child(_gem_seal("", Color(1, 1, 1, 0.2), 40))
		var tv0 := UIKit.vbox(0)
		tv0.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var nl0 := UIKit.label("Slot livre", 17, UIKit.TEXT_DIM)
		nl0.add_theme_font_override("font", UIKit.font("body_bold"))
		tv0.add_child(nl0)
		tv0.add_child(UIKit.label("%d gema%s na bolsa" % [chr.bag.size(), "" if chr.bag.size() == 1 else "s"], 14, UIKit.TEXT_2))
		h.add_child(tv0)
		b.custom_minimum_size.y = 84
		return b
	var gid: String = skill.gem
	var g: Dictionary = DB.GEMS[gid]
	var col: Color = _attr_color(g.attr)
	h.add_child(_gem_seal(gid, col, 40))
	var tv := UIKit.vbox(0)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var nl := UIKit.label(g.name, 17, UIKit.TEXT)
	nl.add_theme_font_override("font", UIKit.font("body_bold"))
	tv.add_child(nl)
	var tags: PackedStringArray = []
	for t in (g.tags as Array).slice(0, 3):
		tags.append(TAG_NAMES.get(t, t))
	tv.add_child(UIKit.label(" · ".join(tags), 14, UIKit.TEXT_2))
	h.add_child(tv)
	var sups: Array = skill.supports
	var recipe := false
	for eid in DB.EVOLUTIONS:
		var e: Dictionary = DB.EVOLUTIONS[eid]
		if e.gem == gid and sups.has(e.supports[0]) and sups.has(e.supports[1]):
			recipe = true
	if recipe:
		var ch := UIKit.chip("RECEITA", UIKit.ACCENT)
		ch.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		h.add_child(ch)
	var dots := Control.new()
	dots.custom_minimum_size = Vector2(0, 18)
	dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sockets: int = GameState.gem_sockets(gid)
	var sup_cols: Array = []
	for sid in sups:
		sup_cols.append(_attr_color(DB.SUPPORTS[sid].attr) if DB.SUPPORTS.has(sid) else UIKit.TEXT_DIM)
	dots.draw.connect(func():
		for k in range(sockets):
			var c := Vector2(10 + k * 24, 9)
			var pts := PackedVector2Array([c + Vector2(0, -9), c + Vector2(9, 0), c + Vector2(0, 9), c + Vector2(-9, 0)])
			if k < sup_cols.size():
				dots.draw_colored_polygon(pts, sup_cols[k])
			else:
				pts.append(pts[0])
				dots.draw_polyline(pts, Color(1, 1, 1, 0.3), 1.0, true))
	v.add_child(dots)
	return b

func _attr_color(attr: String) -> Color:
	return DB.ATTR_COLORS.get(attr, UIKit.TEXT)

func _tags_text(tags: Array) -> String:
	var parts: PackedStringArray = []
	for t in tags:
		parts.append(TAG_NAMES.get(t, t))
	return ", ".join(parts)

## "Nv 3: +1 projétil · Nv 5: +25% Área · …"
func milestones_text(gem_id: String) -> String:
	var g: Dictionary = DB.GEMS[gem_id]
	var lv: Dictionary = g.get("lv", {})
	var levels: Array = lv.keys()
	levels.sort()
	var parts: PackedStringArray = []
	for l in levels:
		var deltas: Dictionary = lv[l]
		var bits: PackedStringArray = []
		for k in deltas:
			var v: float = float(deltas[k])
			match k:
				"count":
					bits.append("+%d %s" % [int(v), COUNT_NAMES.get(g.type, "repetição")])
				"pierce":
					bits.append("+%d perfuração" % int(v))
				"chain":
					bits.append("+%d salto(s)" % int(v))
				"area":
					bits.append("+%d%% Área" % int(round(v * 100.0)))
				"cd":
					bits.append("Ciclo %d%% mais rápido" % int(round((1.0 - v) * 100.0)))
				"duration":
					bits.append("+%d%% Duração" % int(round(v * 100.0)))
				"power":
					bits.append("+%d%% de efeito" % int(round(v * 100.0)))
				_:
					bits.append("+%s %s" % [str(v), k])
		parts.append("[b]Nv %d[/b] %s" % [int(l), ", ".join(bits)])
	parts.append("[b]Nv %d[/b] elegível para Evolução" % DB.GEM_MAX_LEVEL)
	return "  ·  ".join(parts)

## Ciclo resultante da skill: cd base × Π cycle dos suportes.
func cycle_mult(supports: Array) -> float:
	var m := 1.0
	for s in supports:
		if DB.SUPPORTS.has(s):
			m *= float(DB.SUPPORTS[s].cycle)
	return m

## Multiplicador "Mais" total dos suportes: Π (1 + more).
func more_mult(supports: Array) -> float:
	var m := 1.0
	for s in supports:
		if DB.SUPPORTS.has(s):
			m *= 1.0 + float(DB.SUPPORTS[s].more)
	return m

## Linhas BBCode das receitas de evolução da gema (descobertas: nome + suportes + estado; senão "???" + dica).
func evolution_lines(gem_id: String, supports: Array) -> PackedStringArray:
	var out: PackedStringArray = []
	var known: Array = GameState.data.codex.get("evolutions", [])
	for eid in DB.EVOLUTIONS:
		var e: Dictionary = DB.EVOLUTIONS[eid]
		if e.gem != gem_id:
			continue
		if known.has(eid):
			var names: PackedStringArray = []
			var missing := 0
			for s in e.supports:
				var has: bool = supports.has(s)
				if not has:
					missing += 1
				names.append("[color=%s]%s %s[/color]" % [UIKit.hex(UIKit.GOOD if has else UIKit.BAD), "✔" if has else "✘", DB.SUPPORTS[s].name])
			var state: String = "[color=%s]receita MONTADA — leve a gema ao nível %d e abra o Baú de Relíquia[/color]" % [UIKit.hex(UIKit.GOOD), DB.GEM_MAX_LEVEL]
			if missing > 0:
				state = "[color=%s]falta(m) %d suporte(s)[/color]" % [UIKit.hex(UIKit.BAD), missing]
			out.append("[color=%s]★ Evolução: [b]%s[/b][/color] = %s  →  %s\n    [color=%s]%s[/color]" % [UIKit.hex(UIKit.ACCENT), e.name, " + ".join(names), state, UIKit.hex(UIKit.TEXT_DIM), e.desc])
		else:
			out.append("[color=%s]★ Evolução: [b]???[/b][/color]  [color=%s]Dica: “%s”[/color]" % [UIKit.hex(UIKit.ACCENT), UIKit.hex(UIKit.TEXT_DIM), e.hint])
	return out

## Skill selecionada (centro, design): atributo e requisito, nome em Cinzel, ciclo e "Dano Mais" grandes,
## suportes em caixas, cartão da evolução e marcos por nível.
func _build_slot(i: int, chr: Dictionary) -> Control:
	var skill = chr.skills[i]
	var v := UIKit.vbox(16)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 22)
	pad.add_theme_constant_override("margin_right", 22)
	pad.add_child(v)
	if skill == null or not DB.GEMS.has(skill.gem):
		v.add_child(UIKit.caps("Slot %d" % (i + 1)))
		v.add_child(UIKit.title("Slot livre", 44, UIKit.TEXT_DIM))
		var l := UIKit.label("Slots vazios podem receber uma gema da Bolsa durante a run (carta \"Nova Skill\").", 16, UIKit.TEXT_2)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
		var eb := UIKit.button_primary("ESCOLHER GEMA", open_gem_picker.bind(i), 220)
		eb.add_theme_font_override("font", UIKit.font("caps"))
		eb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(eb)
		return pad
	var gid: String = skill.gem
	var g: Dictionary = DB.GEMS[gid]
	var col: Color = _attr_color(g.attr)
	var sups: Array = skill.supports
	var sockets: int = GameState.gem_sockets(gid)
	var have: float = GameState.attr(g.attr)
	var req_ok: bool = have >= float(g.req)
	var top := UIKit.hbox(16)
	v.add_child(top)
	var tl := UIKit.vbox(2)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(tl)
	tl.add_child(UIKit.caps("%s · requer %d%s" % [DB.ATTR_NAMES[g.attr], int(g.req), "" if req_ok else " (você tem %d)" % int(have)], col if req_ok else UIKit.BAD, 13))
	tl.add_child(UIKit.title(g.name, 50))
	var desc := UIKit.label(g.desc, 17, UIKit.TEXT_2)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tl.add_child(desc)
	var cm: float = cycle_mult(sups)
	var mm: float = more_mult(sups)
	for kv in [["Ciclo", "%.2fs" % (float(g.cd) * cm), UIKit.TEXT], ["Dano Mais", "×%.2f" % mm, UIKit.GOOD if mm > 1.0 else (UIKit.BAD if mm < 1.0 else UIKit.TEXT)]]:
		var c := UIKit.vbox(0)
		c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var cap := UIKit.caps(kv[0], UIKit.TEXT_DIM, 12)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		c.add_child(cap)
		var n := UIKit.num(kv[1], 34, kv[2])
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		c.add_child(n)
		top.add_child(c)
	var acts := UIKit.hbox(8)
	v.add_child(acts)
	var info := UIKit.label("%s · mira: %s · qualidade %d%%" % [_tags_text(g.tags), AIM_NAMES.get(g.aim, g.aim), GameState.gem_quality(gid)], 14, UIKit.TEXT_DIM)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	acts.add_child(info)
	for ad in [["TROCAR", open_gem_picker.bind(i)], ["REMOVER", unequip_gem.bind(i)]]:
		var ab := UIKit.button_quiet(ad[0], ad[1])
		ab.add_theme_font_override("font", UIKit.font("caps"))
		ab.add_theme_font_size_override("font_size", 13)
		acts.add_child(ab)
	v.add_child(UIKit.caps("Suportes · clique num suporte à direita para encaixar"))
	var grid := HFlowContainer.new()
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	v.add_child(grid)
	for j in range(sockets):
		var box := Button.new()
		box.custom_minimum_size = Vector2(172, 118)
		var filled: bool = j < sups.size() and DB.SUPPORTS.has(sups[j])
		var scol: Color = _attr_color(DB.SUPPORTS[sups[j]].attr) if filled else Color(1, 1, 1, 0.25)
		var bs := UIKit.style(UIKit.PANEL_LIGHT if filled else Color(0, 0, 0, 0), Color(scol.r, scol.g, scol.b, 0.7) if filled else UIKit.BORDER_STRONG, 1, 2, 0)
		box.add_theme_stylebox_override("normal", bs)
		var bh: StyleBoxFlat = bs.duplicate()
		bh.border_color = UIKit.ACCENT
		box.add_theme_stylebox_override("hover", bh)
		box.add_theme_stylebox_override("pressed", bh)
		var bv := UIKit.vbox(8)
		bv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bv.alignment = BoxContainer.ALIGNMENT_CENTER
		bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(bv)
		var dia := Control.new()
		dia.custom_minimum_size = Vector2(0, 32)
		dia.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var stex: Texture2D = Visuals.support_icon(sups[j]) if filled else null
		dia.draw.connect(func():
			var cc := Vector2(dia.size.x * 0.5, 16)
			var pts := PackedVector2Array([cc + Vector2(0, -15), cc + Vector2(15, 0), cc + Vector2(0, 15), cc + Vector2(-15, 0)])
			if stex != null:
				dia.draw_texture_rect(stex, Rect2(cc - Vector2(16, 16), Vector2(32, 32)), false)
			elif filled:
				dia.draw_colored_polygon(pts, scol)
			else:
				pts.append(pts[0])
				dia.draw_polyline(pts, scol, 1.0, true))
		bv.add_child(dia)
		var nm := UIKit.label(DB.SUPPORTS[sups[j]].name if filled else "Socket livre", 15, UIKit.TEXT if filled else UIKit.TEXT_DIM)
		nm.add_theme_font_override("font", UIKit.font("body_bold"))
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bv.add_child(nm)
		if filled:
			var sd: Dictionary = DB.SUPPORTS[sups[j]]
			box.tooltip_text = "%s\nCiclo ×%.2f\nClique: trocar · botão direito: tirar" % [sd.desc, float(sd.cycle)]
			box.pressed.connect(open_support_picker.bind(i, j))
			var jj := j
			box.gui_input.connect(func(e):
				if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
					remove_support(i, jj))
		else:
			box.tooltip_text = "Clique para escolher um suporte (ou clique num suporte à direita)."
			box.pressed.connect(open_support_picker.bind(i, -1))
		box.set_meta("tut_socket", filled)   # tutorial do hub: engaste ocupado (trocar) ou livre
		grid.add_child(box)
	if sockets < MAX_SOCKETS:
		var lk := UIKit.label("+%d com Vínculo" % (MAX_SOCKETS - sockets), 13, UIKit.TEXT_DIM)
		grid.add_child(lk)
	# evolução
	var known: Array = GameState.data.codex.get("evolutions", [])
	for eid in DB.EVOLUTIONS:
		var e: Dictionary = DB.EVOLUTIONS[eid]
		if e.gem != gid:
			continue
		var ok: bool = known.has(eid)
		var ready: bool = sups.has(e.supports[0]) and sups.has(e.supports[1])
		var ec := PanelContainer.new()
		ec.add_theme_stylebox_override("panel", UIKit.style_pad(Color(0.77, 0.6, 1.0, 0.04), Color("b57bf0"), 1, 2, 22, 18))
		var eh := UIKit.hbox(18)
		ec.add_child(eh)
		eh.add_child(_gem_seal("", Color("b57bf0"), 54))
		var evv := UIKit.vbox(2)
		evv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eh.add_child(evv)
		evv.add_child(UIKit.caps("Evolução", Color("b57bf0"), 12))
		var en := UIKit.label(str(e.name) if ok else "???", 20, UIKit.TEXT)
		en.add_theme_font_override("font", UIKit.font("body_bold"))
		evv.add_child(en)
		var et := UIKit.label(("Receita montada. Leve a gema ao nível %d na run e abra a Relíquia do chefe." % DB.GEM_MAX_LEVEL) if ready else (str(e.desc) if ok else "Dica: \"%s\"" % e.hint), 15, UIKit.TEXT_2)
		et.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		et.custom_minimum_size.x = 300
		evv.add_child(et)
		var ch := UIKit.hbox(6)
		ch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		eh.add_child(ch)
		for sid in e.supports:
			ch.add_child(UIKit.chip((DB.SUPPORTS[sid].name if ok or sups.has(sid) else "???").to_upper(), Color("b57bf0") if sups.has(sid) else UIKit.TEXT_DIM))
		v.add_child(ec)
	# marcos por nível
	v.add_child(UIKit.caps("Marcos por nível na run"))
	var mf := HFlowContainer.new()
	mf.add_theme_constant_override("h_separation", 8)
	mf.add_theme_constant_override("v_separation", 8)
	v.add_child(mf)
	var lvd: Dictionary = g.get("lv", {})
	var levels: Array = lvd.keys()
	levels.sort()
	var plain: String = milestones_text(gid)
	var rx := RegEx.new()
	rx.compile("\\[/?[a-z]+[^\\]]*\\]")
	plain = rx.sub(plain, "", true)
	for part in plain.split(" · "):
		var t := part.strip_edges()
		if t == "":
			continue
		var up := t.replace("Nv ", "").replace(": ", " · ").to_upper()
		mf.add_child(UIKit.chip(up, UIKit.ACCENT if up.contains("EVOLU") else UIKit.TEXT_2))
	return pad

func _equipped_slot(gem_id: String) -> int:
	var skills: Array = GameState.chr.skills
	for i in range(skills.size()):
		if skills[i] != null and skills[i].gem == gem_id:
			return i
	return -1

func _build_side_tabs() -> void:
	UIKit.clear(side_tabs)
	for i in range(2):
		var on: bool = i == side_mode
		var b := Button.new()
		b.text = ["SUPORTES", "GEMAS"][i]
		b.add_theme_font_override("font", UIKit.font("caps"))
		b.add_theme_font_size_override("font_size", 14)
		var sb := UIKit.style_pad(Color(0, 0, 0, 0), UIKit.ACCENT, 0, 0, 0, 6)
		sb.border_width_bottom = 2 if on else 0
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, sb)
		b.add_theme_color_override("font_color", UIKit.TEXT if on else UIKit.TEXT_DIM)
		b.set_meta("sfx", "tab")
		b.pressed.connect(func():
			side_mode = i
			refresh())
		side_tabs.add_child(b)
	side_tabs.add_child(UIKit.spacer())
	var gr := UIKit.button_quiet("GRAVAR BRUTO", open_engrave_support_picker if side_mode == 0 else open_engrave_gem_picker)
	gr.add_theme_font_override("font", UIKit.font("caps"))
	gr.add_theme_font_size_override("font_size", 13)
	gr.disabled = GameState.currency("suporte_bruto" if side_mode == 0 else "gema_bruta") <= 0
	gr.tooltip_text = "Gasta 1 %s e dá o que você escolher." % ("Suporte Bruto" if side_mode == 0 else "Gema Bruta")
	side_tabs.add_child(gr)

func _build_side(chr: Dictionary) -> void:
	UIKit.clear(side_box)
	msg_label = UIKit.label("", 13, UIKit.BAD)
	msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_label.custom_minimum_size.x = 310
	side_box.add_child(msg_label)
	if side_mode == 1:
		_build_side_gems(chr)
		return
	# suportes possuídos (design): linha com losango, nome, efeito e estado; clique encaixa na skill selecionada
	var skill = chr.skills[sel_slot]
	var gid: String = skill.gem if skill != null and DB.GEMS.has(skill.gem) else ""
	var any := false
	for sid in DB.SUPPORTS:
		var owned: int = int(GameState.data.owned_supports.get(sid, 0))
		if owned <= 0:
			continue
		any = true
		var sd: Dictionary = DB.SUPPORTS[sid]
		var free: int = GameState.supports_free(sid)
		var why: String = can_socket(sel_slot, sid) if gid != "" else "Escolha uma gema neste slot."
		var in_this: bool = gid != "" and (skill.supports as Array).has(sid)
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 64)
		var bs := UIKit.style(UIKit.PANEL, UIKit.BORDER, 1, 2, 0)
		b.add_theme_stylebox_override("normal", bs)
		var bh: StyleBoxFlat = bs.duplicate()
		bh.bg_color = UIKit.PANEL_LIGHT
		bh.border_color = UIKit.ACCENT if why == "" else UIKit.BORDER_STRONG
		b.add_theme_stylebox_override("hover", bh)
		b.add_theme_stylebox_override("pressed", bh)
		b.tooltip_text = sd.desc if why == "" else "%s\n\n%s" % [sd.desc, why]
		b.set_meta("tut_support", sid)       # tutorial do hub: destaca um suporte que encaixa
		b.set_meta("tut_ok", why == "" and not in_this)
		b.pressed.connect(func():
			if why == "":
				socket_support(sel_slot, sid)
			else:
				flash(why))
		var row := UIKit.hbox(12)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 16
		row.offset_right = -14
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(row)
		var col: Color = _attr_color(sd.attr)
		var dim_it: bool = free <= 0
		var dot := Control.new()
		dot.custom_minimum_size = Vector2(14, 14)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.draw.connect(func():
			dot.draw_colored_polygon(PackedVector2Array([Vector2(7, 0), Vector2(14, 7), Vector2(7, 14), Vector2(0, 7)]), Color(col.r, col.g, col.b, 0.45 if dim_it else 1.0)))
		row.add_child(dot)
		var tv := UIKit.vbox(0)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var nl := UIKit.label(sd.name, 16, UIKit.TEXT_DIM if dim_it else UIKit.TEXT)
		nl.add_theme_font_override("font", UIKit.font("body_bold"))
		tv.add_child(nl)
		var dl := UIKit.label(sd.desc, 13, UIKit.TEXT_DIM if dim_it else UIKit.TEXT_2)
		dl.clip_text = true
		dl.custom_minimum_size.x = 150
		tv.add_child(dl)
		row.add_child(tv)
		var st := UIKit.label("encaixado" if in_this or free <= 0 else "%d livre%s" % [free, "s" if free > 1 else ""], 13, UIKit.TEXT_DIM)
		st.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(st)
		for c in [nl, dl, st]:
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		side_box.add_child(b)
	if not any:
		side_box.add_child(UIKit.label("Nenhum suporte.", 14, UIKit.TEXT_DIM))

func _build_side_gems(chr: Dictionary) -> void:
	msg_label = UIKit.label("", 13, UIKit.BAD)
	msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_label.custom_minimum_size.x = SIDE_W - 40
	side_box.add_child(msg_label)

	# --- Bolsa
	var bag: Array = chr.bag
	side_box.add_child(UIKit.label("BOLSA DE GEMAS (%d/%d)" % [bag.size(), GameState.BAG_SIZE], 15, UIKit.ACCENT))
	var bag_help := UIKit.label("Gemas possuídas e não equipadas que podem aparecer como carta “Nova Skill” na run.", 12, UIKit.TEXT_DIM)
	bag_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bag_help.custom_minimum_size.x = SIDE_W - 40
	side_box.add_child(bag_help)
	if bag.is_empty():
		side_box.add_child(UIKit.label("(vazia — adicione gemas na lista abaixo)", 13, UIKit.TEXT_DIM))
	else:
		var flow := HFlowContainer.new()
		side_box.add_child(flow)
		for gid in bag:
			if not DB.GEMS.has(gid):
				continue
			var b := UIKit.button("%s  ×" % DB.GEMS[gid].name, toggle_bag.bind(gid))
			b.add_theme_color_override("font_color", _attr_color(DB.GEMS[gid].attr))
			Visuals.set_button_icon(b, Visuals.gem_icon(gid), 22)
			b.tooltip_text = "Tirar da Bolsa"
			flow.add_child(b)

	# --- Gemas possuídas
	side_box.add_child(HSeparator.new())
	side_box.add_child(UIKit.label("GEMAS POSSUÍDAS", 15, UIKit.ACCENT))
	var vinc: int = GameState.currency("vinculo")
	var cinz: int = GameState.currency("cinzel")
	side_box.add_child(UIKit.label("Vínculo: %d (+1 socket, máx. %d)  ·  Cinzel: %d (+%d%% qualidade, máx. %d%%)" % [vinc, MAX_SOCKETS, cinz, QUALITY_STEP, MAX_QUALITY], 12, UIKit.TEXT_DIM))
	for gid in DB.GEMS:
		if not GameState.data.owned_gems.has(gid):
			continue
		var g: Dictionary = DB.GEMS[gid]
		var slot: int = _equipped_slot(gid)
		var in_bag: bool = bag.has(gid)
		var pnl := UIKit.panel(UIKit.PANEL_LIGHT)
		side_box.add_child(pnl)
		var pv := UIKit.vbox(3)
		pnl.add_child(pv)
		var top := UIKit.hbox(6)
		pv.add_child(top)
		top.add_child(Visuals.icon_rect(Visuals.gem_icon(gid), 28))
		var nl := UIKit.label(g.name, 15, _attr_color(g.attr))
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nl.tooltip_text = "%s\n%s\nRequer %d %s" % [g.desc, _tags_text(g.tags), int(g.req), DB.ATTR_NAMES[g.attr]]
		nl.mouse_filter = Control.MOUSE_FILTER_STOP
		top.add_child(nl)
		var status := "livre"
		var scol: Color = UIKit.TEXT_DIM
		if slot >= 0:
			status = "no slot %d" % (slot + 1)
			scol = UIKit.GOOD
		elif in_bag:
			status = "na Bolsa"
			scol = UIKit.ACCENT
		top.add_child(UIKit.label(status, 12, scol))
		var row := UIKit.hbox(6)
		pv.add_child(row)
		row.add_child(UIKit.label("Sockets %d/%d · Qualidade %d%%" % [GameState.gem_sockets(gid), MAX_SOCKETS, GameState.gem_quality(gid)], 12, UIKit.TEXT_DIM))
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(sp)
		var bb := UIKit.button("− Bolsa" if in_bag else "＋ Bolsa", toggle_bag.bind(gid))
		bb.disabled = slot >= 0 or (not in_bag and bag.size() >= GameState.BAG_SIZE)
		row.add_child(bb)
		var vb := UIKit.button("Vínculo", add_socket.bind(gid))
		vb.disabled = vinc <= 0 or GameState.gem_sockets(gid) >= MAX_SOCKETS
		vb.tooltip_text = "+1 socket de suporte (gasta 1 Vínculo)."
		row.add_child(vb)
		var cb := UIKit.button("Cinzel", add_quality.bind(gid))
		cb.disabled = cinz <= 0 or GameState.gem_quality(gid) >= MAX_QUALITY
		cb.tooltip_text = "+%d%% de qualidade (gasta 1 Cinzel)." % QUALITY_STEP
		row.add_child(cb)

	# --- Gravação
	side_box.add_child(HSeparator.new())
	side_box.add_child(UIKit.label("GRAVAR GEMAS BRUTAS", 15, UIKit.ACCENT))
	var gb: int = GameState.currency("gema_bruta")
	var sbr: int = GameState.currency("suporte_bruto")
	var unowned := 0
	for gid in DB.GEMS:
		if not GameState.data.owned_gems.has(gid) and Meta.gem_unlocked(gid):
			unowned += 1
	var grow := UIKit.hbox(6)
	side_box.add_child(grow)
	var g1 := UIKit.button("Gravar gema ativa… (Gema Bruta: %d)" % gb, open_engrave_gem_picker)
	g1.disabled = gb <= 0 or unowned == 0
	g1.tooltip_text = "Todas as gemas já são suas." if unowned == 0 else "Gasta 1 Gema Bruta e dá a gema ativa que você escolher."
	grow.add_child(g1)
	var g2 := UIKit.button("Gravar suporte… (Suporte Bruto: %d)" % sbr, open_engrave_support_picker)
	g2.disabled = sbr <= 0
	g2.tooltip_text = "Gasta 1 Suporte Bruto e dá +1 cópia do suporte que você escolher."
	grow.add_child(g2)


func flash(msg: String) -> void:
	if msg_label != null and is_instance_valid(msg_label):
		msg_label.text = msg

# ================================================================== regras (públicas)
## "" se a gema pode ir para o slot; senão, o motivo.
func can_equip_gem(slot: int, gem_id: String) -> String:
	var chr: Dictionary = GameState.chr
	if slot < 0 or slot >= chr.skills.size():
		return "Slot inválido."
	if not DB.GEMS.has(gem_id) or not GameState.data.owned_gems.has(gem_id):
		return "Você não possui esta gema."
	var other: int = _equipped_slot(gem_id)
	if other == slot:
		return "Já está neste slot."
	if other >= 0:
		return "Já equipada no slot %d (a mesma gema não pode estar em 2 slots)." % (other + 1)
	var g: Dictionary = DB.GEMS[gem_id]
	var have: float = GameState.attr(g.attr)
	if have < float(g.req):
		return "Requer %d de %s (você tem %d)." % [int(g.req), DB.ATTR_NAMES[g.attr], int(have)]
	var cur_spirit := 0.0
	var cur = chr.skills[slot]
	if cur != null and DB.GEMS.has(cur.gem):
		cur_spirit = float(DB.GEMS[cur.gem].get("spirit", 0))
	var need: float = GameState.spirit_used() - cur_spirit + float(g.get("spirit", 0))
	var cap: float = float(GameState.summary().spirit)
	if float(g.get("spirit", 0)) > 0.0 and need > cap:
		return "Espírito insuficiente: precisa de %d, você tem %d." % [int(need), int(cap)]
	return ""

func support_fits(gem_id: String, support_id: String) -> bool:
	if not DB.GEMS.has(gem_id) or not DB.SUPPORTS.has(support_id):
		return false
	var req: Array = DB.SUPPORTS[support_id].req
	if req.is_empty():
		return true
	for t in req:
		if DB.GEMS[gem_id].tags.has(t):
			return true
	return false

## "" se o suporte pode entrar na skill do slot (replace_index >= 0 troca o suporte daquele socket); senão, o motivo.
func can_socket(slot: int, support_id: String, replace_index: int = -1) -> String:
	var chr: Dictionary = GameState.chr
	if slot < 0 or slot >= chr.skills.size() or chr.skills[slot] == null:
		return "Slot sem gema."
	if not DB.SUPPORTS.has(support_id):
		return "Suporte desconhecido."
	var skill: Dictionary = chr.skills[slot]
	var sups: Array = skill.supports
	if int(GameState.data.owned_supports.get(support_id, 0)) <= 0:
		return "Você não possui este suporte."
	if not support_fits(skill.gem, support_id):
		return "Incompatível: requer etiqueta %s." % _tags_text(DB.SUPPORTS[support_id].req).replace(", ", " ou ")
	if sups.has(support_id):
		return "Já está nesta skill (1 cópia por skill)."
	if replace_index >= sups.size():
		replace_index = -1
	if replace_index < 0 and sups.size() >= GameState.gem_sockets(skill.gem):
		return "Sem socket livre (use um Vínculo para abrir outro)."
	if GameState.supports_free(support_id) <= 0:
		return "Todas as cópias estão em uso em outras skills."
	return ""

# ================================================================== ações (públicas)
func equip_gem(slot: int, gem_id: String) -> bool:
	var why: String = can_equip_gem(slot, gem_id)
	if why != "":
		flash(why)
		return false
	var chr: Dictionary = GameState.chr
	# mantém os suportes compatíveis que couberem
	var keep: Array = []
	var cur = chr.skills[slot]
	if cur != null:
		for s in cur.supports:
			if support_fits(gem_id, s) and keep.size() < GameState.gem_sockets(gem_id):
				keep.append(s)
	chr.skills[slot] = {"gem": gem_id, "supports": keep}
	chr.bag.erase(gem_id)
	GameState.commit()
	return true

func unequip_gem(slot: int) -> bool:
	var chr: Dictionary = GameState.chr
	if slot < 0 or slot >= chr.skills.size() or chr.skills[slot] == null:
		return false
	chr.skills[slot] = null
	GameState.commit()
	return true

func socket_support(slot: int, support_id: String, replace_index: int = -1) -> bool:
	var why: String = can_socket(slot, support_id, replace_index)
	if why != "":
		flash(why)
		return false
	var sups: Array = GameState.chr.skills[slot].supports
	if replace_index >= 0 and replace_index < sups.size():
		sups[replace_index] = support_id
	else:
		sups.append(support_id)
	GameState.commit()
	return true

func remove_support(slot: int, index: int) -> bool:
	var chr: Dictionary = GameState.chr
	if slot < 0 or slot >= chr.skills.size() or chr.skills[slot] == null:
		return false
	var sups: Array = chr.skills[slot].supports
	if index < 0 or index >= sups.size():
		return false
	sups.remove_at(index)
	GameState.commit()
	return true

## Põe/tira uma gema da Bolsa (possuída, não equipada, máx. BAG_SIZE).
func toggle_bag(gem_id: String) -> bool:
	var chr: Dictionary = GameState.chr
	var bag: Array = chr.bag
	if bag.has(gem_id):
		bag.erase(gem_id)
		GameState.commit()
		return true
	if not GameState.data.owned_gems.has(gem_id) or not DB.GEMS.has(gem_id):
		return false
	if _equipped_slot(gem_id) >= 0:
		flash("Gema equipada não vai para a Bolsa.")
		return false
	if bag.size() >= GameState.BAG_SIZE:
		flash("Bolsa cheia (%d)." % GameState.BAG_SIZE)
		return false
	bag.append(gem_id)
	GameState.commit()
	return true

## Gasta 1 Gema Bruta e dá a gema ativa escolhida (ainda não possuída).
func engrave_gem(gem_id: String) -> bool:
	if not DB.GEMS.has(gem_id) or GameState.data.owned_gems.has(gem_id) or not Meta.gem_unlocked(gem_id):
		return false
	if not GameState.spend_currency("gema_bruta", 1):
		flash("Sem Gema Bruta.")
		return false
	GameState.own_gem(gem_id)
	GameState.commit()
	return true

## Gasta 1 Suporte Bruto e dá +1 cópia do suporte escolhido.
func engrave_support(support_id: String) -> bool:
	if not DB.SUPPORTS.has(support_id):
		return false
	if not GameState.spend_currency("suporte_bruto", 1):
		flash("Sem Suporte Bruto.")
		return false
	GameState.data.owned_supports[support_id] = int(GameState.data.owned_supports.get(support_id, 0)) + 1
	GameState.commit()
	return true

## Vínculo: +1 socket (máx. 5).
func add_socket(gem_id: String) -> bool:
	if not GameState.data.owned_gems.has(gem_id) or GameState.gem_sockets(gem_id) >= MAX_SOCKETS:
		return false
	if not GameState.spend_currency("vinculo", 1):
		flash("Sem Vínculo.")
		return false
	var og: Dictionary = GameState.data.owned_gems[gem_id]
	og.sockets = GameState.gem_sockets(gem_id) + 1
	GameState.commit()
	return true

## Cinzel: +5% de qualidade (máx. 20%).
func add_quality(gem_id: String) -> bool:
	if not GameState.data.owned_gems.has(gem_id) or GameState.gem_quality(gem_id) >= MAX_QUALITY:
		return false
	if not GameState.spend_currency("cinzel", 1):
		flash("Sem Cinzel.")
		return false
	var og: Dictionary = GameState.data.owned_gems[gem_id]
	og.quality = mini(MAX_QUALITY, GameState.gem_quality(gem_id) + QUALITY_STEP)
	GameState.commit()
	return true

# ================================================================== seletores
func close_picker() -> void:
	picker.visible = false
	UIKit.clear(picker_list)

## entries: [{"title", "color": Color, "body": bbcode, "reason": "" se habilitado, "action": Callable, "tag": texto à direita}]
func _open_picker(title: String, entries: Array) -> void:
	UIKit.clear(picker_list)
	picker_title.text = title
	if entries.is_empty():
		picker_list.add_child(UIKit.label("Nada disponível.", 14, UIKit.TEXT_DIM))
	for e in entries:
		var p := UIKit.panel(UIKit.PANEL_LIGHT)
		picker_list.add_child(p)
		var row := UIKit.hbox(10)
		p.add_child(row)
		if e.get("icon") != null:
			row.add_child(Visuals.icon_rect(e.icon, 44))
		var reason: String = e.get("reason", "")
		var body: String = "[b][color=%s]%s[/color][/b]  [color=%s]%s[/color]\n%s" % [UIKit.hex(e.get("color", UIKit.TEXT)), e.title, UIKit.hex(UIKit.TEXT_DIM), e.get("tag", ""), e.get("body", "")]
		if reason != "":
			body += "\n[color=%s]%s[/color]" % [UIKit.hex(UIKit.BAD), reason]
		var r := UIKit.rich(body, Vector2(620, 0))
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(r)
		var action: Callable = e.action
		var on_pick := func():
			close_picker()
			action.call()
		var b := UIKit.button("Escolher", on_pick, 110)
		b.disabled = reason != ""
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
	picker.visible = true

func _gem_body(gid: String) -> String:
	var g: Dictionary = DB.GEMS[gid]
	return "%s\n[color=%s]%s  ·  Requer %d %s  ·  Ciclo %.2f s%s[/color]" % [g.desc, UIKit.hex(UIKit.TEXT_DIM), _tags_text(g.tags), int(g.req), DB.ATTR_NAMES[g.attr], float(g.cd),
		"  ·  %d de Espírito" % int(g.spirit) if float(g.get("spirit", 0)) > 0.0 else ""]

func open_gem_picker(slot: int) -> void:
	var entries: Array = []
	for gid in DB.GEMS:
		if not GameState.data.owned_gems.has(gid):
			continue
		var g: Dictionary = DB.GEMS[gid]
		entries.append({"title": g.name, "color": _attr_color(g.attr), "body": _gem_body(gid), "icon": Visuals.gem_icon(gid),
			"tag": "%d sockets · qualidade %d%%" % [GameState.gem_sockets(gid), GameState.gem_quality(gid)],
			"reason": can_equip_gem(slot, gid), "action": equip_gem.bind(slot, gid)})
	_open_picker("Escolher gema para o slot %d" % (slot + 1), entries)

func open_support_picker(slot: int, replace_index: int) -> void:
	var skill = GameState.chr.skills[slot]
	if skill == null:
		return
	var entries: Array = []
	for sid in DB.SUPPORTS:
		var owned: int = int(GameState.data.owned_supports.get(sid, 0))
		if owned <= 0:
			continue
		var sd: Dictionary = DB.SUPPORTS[sid]
		var req_txt: String = "qualquer skill" if sd.req.is_empty() else _tags_text(sd.req)
		entries.append({"title": sd.name, "color": _attr_color(sd.attr), "icon": Visuals.support_icon(sid),
			"body": "%s\n[color=%s]Funciona em: %s  ·  Ciclo ×%.2f[/color]" % [sd.desc, UIKit.hex(UIKit.TEXT_DIM), req_txt, float(sd.cycle)],
			"tag": "%d livre(s) de %d" % [GameState.supports_free(sid), owned],
			"reason": can_socket(slot, sid, replace_index), "action": socket_support.bind(slot, sid, replace_index)})
	_open_picker("Suporte para %s" % DB.GEMS[skill.gem].name, entries)

func open_engrave_gem_picker() -> void:
	var entries: Array = []
	for gid in DB.GEMS:
		if GameState.data.owned_gems.has(gid):
			continue
		var g: Dictionary = DB.GEMS[gid]
		var why := "" if GameState.currency("gema_bruta") > 0 else "Sem Gema Bruta."
		var tag := "nova gema ativa"
		if not Meta.gem_unlocked(gid):
			# trancada: mostra qual desafio libera (descoberta, não poder)
			for c in Meta.CHALLENGES:
				if c.reward.kind == "gem" and c.reward.id == gid:
					why = "Trancada: desafio \"%s\" — %s" % [c.name, c.desc]
			tag = "trancada"
		entries.append({"title": g.name, "color": _attr_color(g.attr), "body": _gem_body(gid), "tag": tag, "icon": Visuals.gem_icon(gid),
			"reason": why, "action": engrave_gem.bind(gid)})
	_open_picker("Gravar Gema Bruta — escolha a gema ativa", entries)

func open_engrave_support_picker() -> void:
	var entries: Array = []
	for sid in DB.SUPPORTS:
		var sd: Dictionary = DB.SUPPORTS[sid]
		var req_txt: String = "qualquer skill" if sd.req.is_empty() else _tags_text(sd.req)
		entries.append({"title": sd.name, "color": _attr_color(sd.attr), "icon": Visuals.support_icon(sid),
			"body": "%s\n[color=%s]Funciona em: %s  ·  Ciclo ×%.2f[/color]" % [sd.desc, UIKit.hex(UIKit.TEXT_DIM), req_txt, float(sd.cycle)],
			"tag": "você tem %d" % int(GameState.data.owned_supports.get(sid, 0)),
			"reason": "" if GameState.currency("suporte_bruto") > 0 else "Sem Suporte Bruto.", "action": engrave_support.bind(sid)})
	_open_picker("Gravar Suporte Bruto — escolha o suporte", entries)

# ================================================================== Habilidades de Item (GDD §9.8)
## Faixa abaixo dos 4 slots: um painel por Único de Habilidade equipado, com engastes de suporte.
func _build_item_skills() -> void:
	var items: Array = GameState.skill_items()
	var title := UIKit.label("HABILIDADES DE ITEM (%d/%d)" % [items.size(), ItemDB.SKILL_UNIQUE_LIMIT], 15, DB.RARITY_COLORS[3])
	slots_box.add_child(title)
	if items.is_empty():
		slots_box.add_child(UIKit.label("Equipe um Único de Habilidade (cai dos chefes de bioma) para ganhar uma skill com engastes de suporte.", 12, UIKit.TEXT_DIM))
		return
	for e in items:
		var slot: String = e[0]
		var it: Dictionary = e[1]
		var sk := Items.item_skill_of(it)
		var d: Dictionary = ItemDB.ITEM_SKILLS[sk]
		var p := UIKit.panel(UIKit.PANEL, DB.RARITY_COLORS[3])
		slots_box.add_child(p)
		var v := UIKit.vbox(5)
		p.add_child(v)
		var head := UIKit.hbox(8)
		v.add_child(head)
		head.add_child(Visuals.icon_rect(Visuals.item_icon_for(it), 44))
		var nl2 := UIKit.label("%s  ·  %s" % [d.name, Items.item_name(it)], 18, DB.RARITY_COLORS[3])
		nl2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(nl2)
		var dim: String = UIKit.hex(UIKit.TEXT_DIM)
		var sups: Array = it.get("supports", [])
		var info := PackedStringArray()
		info.append("[color=%s]Gatilho: %s  ·  %s  ·  nível sobe com a run (+1 a cada 5 níveis)[/color]" % [dim, d.trigger, _tags_text(d.tags)])
		info.append(str(d.desc))
		info.append("Ciclo base %.1f s × %.2f  ·  Suportes: %s" % [float(d.cd), cycle_mult(sups), "sem multiplicador" if is_equal_approx(more_mult(sups), 1.0) else "×%.2f dano" % more_mult(sups)])
		info.append("[color=%s]Nível 8 — %s[/color]" % [UIKit.hex(DB.RARITY_COLORS[3]), d.awaken])
		var r := UIKit.rich("
".join(info))
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(r)
		var row := UIKit.hbox(6)
		v.add_child(row)
		var sockets := int(it.get("sockets", ItemDB.ITEM_SOCKETS))
		row.add_child(UIKit.label("Engastes (%d/%d):" % [sups.size(), sockets], 13, UIKit.TEXT_DIM))
		for j in range(sockets):
			if j < sups.size() and DB.SUPPORTS.has(sups[j]):
				var sd: Dictionary = DB.SUPPORTS[sups[j]]
				var b := UIKit.button(sd.name, open_item_support_picker.bind(slot, j))
				b.add_theme_color_override("font_color", _attr_color(sd.attr))
				Visuals.set_button_icon(b, Visuals.support_icon(sups[j]), 22)
				b.tooltip_text = "%s
Ciclo ×%.2f
Clique para trocar." % [sd.desc, float(sd.cycle)]
				row.add_child(b)
				var x := UIKit.button("×", _item_unsocket.bind(slot, j))
				x.tooltip_text = "Tirar suporte (volta para a coleção)"
				row.add_child(x)
			else:
				var b2 := UIKit.button("＋ vazio", open_item_support_picker.bind(slot, -1))
				b2.add_theme_color_override("font_color", UIKit.TEXT_DIM)
				row.add_child(b2)
		if sockets < ItemDB.ITEM_MAX_SOCKETS:
			var vb := UIKit.button("Vínculo (+1)", _item_add_socket.bind(slot))
			vb.disabled = GameState.currency("vinculo") <= 0
			vb.tooltip_text = "+1 engaste neste item (máx. %d). Gasta 1 Vínculo." % ItemDB.ITEM_MAX_SOCKETS
			row.add_child(vb)

func open_item_support_picker(slot: String, replace_index: int) -> void:
	var it = GameState.chr.equipment.get(slot)
	var sk := Items.item_skill_of(it)
	if sk == "":
		return
	var entries: Array = []
	for sid in DB.SUPPORTS:
		var owned: int = int(GameState.data.owned_supports.get(sid, 0))
		if owned <= 0:
			continue
		var sd: Dictionary = DB.SUPPORTS[sid]
		var req_txt: String = "qualquer skill" if sd.req.is_empty() else _tags_text(sd.req)
		entries.append({"title": sd.name, "color": _attr_color(sd.attr), "icon": Visuals.support_icon(sid),
			"body": "%s
[color=%s]Funciona em: %s  ·  Ciclo ×%.2f[/color]" % [sd.desc, UIKit.hex(UIKit.TEXT_DIM), req_txt, float(sd.cycle)],
			"tag": "%d livre(s) de %d" % [GameState.supports_free(sid), owned],
			"reason": GameState.item_can_socket(slot, sid, replace_index), "action": _item_socket.bind(slot, sid, replace_index)})
	_open_picker("Suporte para %s" % ItemDB.ITEM_SKILLS[sk].name, entries)

func _item_socket(slot: String, sid: String, replace_index: int) -> void:
	if not GameState.item_socket(slot, sid, replace_index):
		flash(GameState.item_can_socket(slot, sid, replace_index))
	refresh()

func _item_unsocket(slot: String, index: int) -> void:
	GameState.item_unsocket(slot, index)
	refresh()

func _item_add_socket(slot: String) -> void:
	if not GameState.item_add_socket(slot):
		flash("Sem Vínculo ou o item já tem %d engastes." % ItemDB.ITEM_MAX_SOCKETS)
	refresh()

## Cabeçalho do hub nesta aba (design): Espírito em uso e Gemas Brutas.
func header_info() -> String:
	var sb: StatBlock = GameState.build_stats()
	var sm: Dictionary = GameState.summary(sb)
	return "[right][color=%s]ESPÍRITO[/color] [b]%d / %d[/b]    [color=%s]GEMA BRUTA[/color] [color=%s][b]%d[/b][/color][/right]" % [
		UIKit.hex(UIKit.TEXT_DIM), int(GameState.spirit_used()), int(sm.spirit), UIKit.hex(UIKit.TEXT_DIM), UIKit.hex(Color("e85a8c")), GameState.currency("gema_bruta")]
