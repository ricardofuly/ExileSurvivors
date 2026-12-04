extends Control
## Fim da run / loot (GDD §9.6, design: board "Fim da run: loot"). A triagem acontece aqui, nunca dentro da run.
## Cabeçalho com o resultado e os números da run, XP do personagem, dano por skill, loot (os 3 melhores em
## linhas, o resto em ladrilhos), moedas e chaves em chips. Tudo entra animado.

var result: Dictionary = {}

const DT_COLORS := {"phys": Color("e8e6e1"), "fire": Color("ff8a3d"), "cold": Color("6fd9f2"), "lightning": Color("f5dc55"), "chaos": Color("b57bf0")}

func _ready() -> void:
	add_to_group(Gamepad.OVERLAY_GROUP)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.043, 0.047, 0.059, 0.985)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	UIFx.fade_in(dim, 0.25)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 72)
	margin.add_theme_constant_override("margin_top", 58)
	margin.add_theme_constant_override("margin_bottom", 44)
	add_child(margin)
	var v := UIKit.vbox(18)
	margin.add_child(v)

	var victory: bool = result.get("victory", false)
	var died: bool = result.get("died", false)
	var col: Color = UIKit.ACCENT if victory else (UIKit.LIFE if died else UIKit.SOUL)

	# --- cabeçalho: resultado à esquerda, números à direita
	var head := UIKit.hbox(20)
	v.add_child(head)
	var hl := UIKit.vbox(0)
	head.add_child(hl)
	hl.add_child(UIKit.caps("%s · Tier %d · %s" % [result.get("biome", ""), int(result.get("tier", 1)), "Chefe derrotado" if result.get("boss_killed", false) else "Chefe não derrotado"], col, 15))
	var title := UIKit.title("VITÓRIA" if victory else ("VOCÊ MORREU" if died else "RUN ENCERRADA"), 78, col)
	title.add_theme_constant_override("line_spacing", -12)
	hl.add_child(title)
	UIFx.stamp(title, 1.5, 0.4, 0.05)
	Juice.play("stamp", 1.0 if victory else 0.8)
	head.add_child(UIKit.spacer())
	var nums := UIKit.hbox(46)
	nums.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(nums)
	var td := [["Tempo", float(result.get("time", 0.0)), func(x: float) -> String: return UIKit.fmt_time(x)],
		["Abates", float(result.get("kills", 0)), func(x: float) -> String: return UIKit.fmt_int(int(round(x))).replace(".", " ")],
		["Nível da run", float(result.get("level", 1)), func(x: float) -> String: return str(int(round(x)))]]
	for i in range(td.size()):
		var tv := UIKit.vbox(0)
		var cap := UIKit.caps(td[i][0])
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tv.add_child(cap)
		var n := UIKit.num("0", 44)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		n.custom_minimum_size.x = 100
		tv.add_child(n)
		nums.add_child(tv)
		UIFx.count_to(n, 0.0, td[i][1], 0.9, td[i][2], 0.3 + i * 0.12)
	v.add_child(UIKit.hair())

	var body := UIKit.hbox(48)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(body)

	# --- esquerda: XP do personagem + dano por skill
	var left := UIKit.vbox(18)
	left.custom_minimum_size.x = 704
	body.add_child(left)
	var chr: Dictionary = GameState.chr
	var cd: Dictionary = DB.CLASSES[chr["class"]]
	var xp_card := PanelContainer.new()
	xp_card.add_theme_stylebox_override("panel", UIKit.style(UIKit.PANEL, UIKit.BORDER_STRONG, 1, 2, 24))
	left.add_child(xp_card)
	var xv := UIKit.vbox(12)
	xp_card.add_child(xv)
	var xh := UIKit.hbox(10)
	xv.add_child(xh)
	xh.add_child(UIKit.caps("%s · experiência" % cd.name, UIKit.SOUL, 13))
	xh.add_child(UIKit.spacer())
	var xn := UIKit.num("+0 XP", 24, UIKit.SOUL)
	xh.add_child(xn)
	UIFx.count_to(xn, 0.0, float(result.get("char_xp", 0)), 0.9, func(x: float) -> String: return "+%s XP" % UIKit.fmt_int(int(round(x))).replace(".", " "), 0.5)
	var lvl_row := UIKit.hbox(16)
	xv.add_child(lvl_row)
	lvl_row.add_child(UIKit.num(str(int(chr.level)), 40))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 8)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("background", UIKit.style(Color("0b0c0f"), Color(0, 0, 0, 0), 0, 4, 0))
	bar.add_theme_stylebox_override("fill", UIKit.style(UIKit.SOUL, UIKit.SOUL, 0, 4, 0))
	bar.max_value = DB.char_xp_needed(int(chr.level))
	lvl_row.add_child(bar)
	if UIFx.motion_on():
		bar.create_tween().tween_property(bar, "value", float(chr.xp), 1.0).set_delay(0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		bar.value = float(chr.xp)
	var lv_gain: int = int(result.get("levels_gained", 0))
	var notes: PackedStringArray = []
	if lv_gain > 0:
		notes.append("Subiu %d nível%s: %d ponto%s de árvore%s para gastar" % [lv_gain, "s" if lv_gain > 1 else "", lv_gain, "s" if lv_gain > 1 else "",
			(" e %d de Ascendência" % DB.ASC_POINTS_PER_BOSS) if result.get("boss_killed", false) else ""])
	elif result.get("boss_killed", false):
		notes.append("Chefe derrotado: +1 ponto de desafio e +%d de Ascendência para gastar" % DB.ASC_POINTS_PER_BOSS)
	for nt in notes:
		var nl := UIKit.rich("[color=%s]◆[/color]  [color=%s][b]%s[/b][/color]" % [UIKit.hex(UIKit.GOOD), UIKit.hex(UIKit.GOOD), nt], Vector2(640, 0))
		xv.add_child(nl)
		get_tree().create_timer(1.2).timeout.connect(func(): Juice.play("level"))
	var warn: PackedStringArray = []
	if int(result.get("lost_items", 0)) > 0:
		warn.append("[color=%s]%d itens não selados foram perdidos na morte.[/color]" % [UIKit.hex(UIKit.BAD), int(result.lost_items)])
	if int(result.get("overflow", 0)) > 0:
		warn.append("[color=%s]Stash cheio: %d itens não couberam.[/color]" % [UIKit.hex(UIKit.BAD), int(result.overflow)])
	for e in result.get("evolutions", []):
		warn.append("[color=#c49bff]Receita registrada no Codex: %s[/color]" % DB.EVOLUTIONS[e].name)
	# metas longas (core/meta.gd): desafio concluído, fragmento do chefe final, recorde da diária
	for c in result.get("challenges", []):
		warn.append("[color=#f3d35b]★ Desafio concluído: %s — %s[/color]" % [c.name, Meta.reward_text(c)])
	if str(result.get("fragment", "")) != "":
		warn.append("[color=#e5484d]Fragmento do Trono Cinzento: %s (%d/%d)[/color]" % [DB.BIOMES[result.fragment].name, Meta.fragments().size(), Meta.PINNACLE_FRAGMENTS])
	if result.get("daily", false):
		warn.append("[color=#63e0d0]Run diária: %s pontos · recorde de hoje %s[/color]" % [UIKit.fmt_int(int(result.get("daily_score", 0))), UIKit.fmt_int(int(result.get("daily_best", 0)))])
	if not warn.is_empty():
		xv.add_child(UIKit.rich("\n".join(warn), Vector2(640, 0)))
	UIFx.rise_in(xp_card, 0.3)

	# --- "falta pouco": até 3 próximos objetivos, cada um levando direto à aba que resolve
	var goals: Array = GameState.next_goals(result)
	if not goals.is_empty():
		var gcard := PanelContainer.new()
		gcard.add_theme_stylebox_override("panel", UIKit.style(UIKit.PANEL, UIKit.ACCENT.darkened(0.35), 1, 2, 18))
		left.add_child(gcard)
		var gv := UIKit.vbox(8)
		gcard.add_child(gv)
		gv.add_child(UIKit.caps("Próximos objetivos", UIKit.ACCENT, 13))
		for i in goals.size():
			var gd: Dictionary = goals[i]
			var gr := UIKit.hbox(10)
			gv.add_child(gr)
			gr.add_child(ClassSelectScreen._diamond(gd.color, i == 0, 10))
			var gl := UIKit.label(str(gd.text), 15, UIKit.TEXT if i == 0 else UIKit.TEXT_2)
			gl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			gl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			gr.add_child(gl)
			var tab: int = int(gd.tab)
			var go := UIKit.button_quiet("IR →", func(): _close(tab))
			go.add_theme_font_override("font", UIKit.font("caps"))
			go.add_theme_color_override("font_color", gd.color)
			gr.add_child(go)
		UIFx.rise_in(gcard, 0.55)

	left.add_child(UIKit.caps("Dano por skill"))
	var dps: Array = result.get("dps", [])
	var total := 0.0
	for d in dps:
		total += float(d.dmg)
	var k := 0
	for d in dps:
		var frac: float = float(d.dmg) / maxf(1.0, total)
		var row := UIKit.vbox(6)
		var rh := UIKit.hbox(8)
		row.add_child(rh)
		var nm := str(d.name)
		var dcol: Color = UIKit.TEXT
		for gid in DB.GEMS:
			if DB.GEMS[gid].name == nm:
				dcol = DT_COLORS.get(DB.GEMS[gid].dtype, UIKit.TEXT)
		if nm.contains("Ascendência"):
			dcol = UIKit.ACCENT
		var evo := false
		for eid in DB.EVOLUTIONS:
			if DB.EVOLUTIONS[eid].name == nm:
				evo = true
		var label := UIKit.label("%s%s" % [nm, (" · EVO" if evo else ((" · %d" % int(d.level)) if int(d.level) > 0 else ""))], 16, Color("c49bff") if evo else UIKit.TEXT)
		label.add_theme_font_override("font", UIKit.font("body_bold"))
		rh.add_child(label)
		rh.add_child(UIKit.spacer())
		rh.add_child(UIKit.num("%s · %d%%" % [UIKit.fmt_int(int(d.dmg)).replace(".", " "), int(round(frac * 100.0))], 17))
		var b := Control.new()
		b.custom_minimum_size = Vector2(0, 6)
		b.set_meta("f", 0.0)
		var bc: Color = Color("ff8a3d") if evo else dcol
		b.draw.connect(func(): b.draw_style_box(UIKit.style(bc, bc, 0, 3, 0), Rect2(0, 0, maxf(6.0, b.size.x * float(b.get_meta("f"))), 6)))
		row.add_child(b)
		var tw := b.create_tween()
		tw.tween_method(func(x: float):
			b.set_meta("f", x)
			b.queue_redraw(), 0.0, frac, 0.8).set_delay(0.6 + k * 0.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		left.add_child(row)
		k += 1

	# --- direita: loot
	var right := UIKit.vbox(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	var items: Array = result.get("items", [])
	items.sort_custom(func(a, b2): return int(a.get("rarity", 0)) > int(b2.get("rarity", 0)))
	var counts := [0, 0, 0, 0]
	for it in items:
		counts[clampi(int(it.get("rarity", 0)), 0, 3)] += 1
	var lh := UIKit.hbox(10)
	right.add_child(lh)
	lh.add_child(UIKit.caps("Loot · %d itens já no seu stash" % items.size()))
	lh.add_child(UIKit.spacer())
	var parts: PackedStringArray = []
	for pr in [[3, "Único", "Únicos"], [2, "Raro", "Raros"], [1, "Mágico", "Mágicos"]]:
		if counts[pr[0]] > 0:
			parts.append("%d %s" % [counts[pr[0]], pr[1] if counts[pr[0]] == 1 else pr[2]])
	lh.add_child(UIKit.label(" · ".join(parts), 15, UIKit.TEXT_2))
	var scroll_v := UIKit.vbox(10)
	right.add_child(UIKit.scroll(scroll_v))
	var tiles := HFlowContainer.new()
	tiles.add_theme_constant_override("h_separation", 10)
	tiles.add_theme_constant_override("v_separation", 10)
	for i in range(items.size()):
		var it: Dictionary = items[i]
		var rc: Color = DB.RARITY_COLORS[int(it.get("rarity", 0))]
		if i < 3:
			scroll_v.add_child(_item_row(it, rc))
			UIFx.rise_in(scroll_v.get_child(scroll_v.get_child_count() - 1), 0.5 + i * 0.08)
		else:
			var t := PanelContainer.new()
			t.add_theme_stylebox_override("panel", UIKit.style(UIKit.PANEL, Color(rc.r, rc.g, rc.b, 0.6) if int(it.get("rarity", 0)) > 0 else UIKit.BORDER_STRONG, 1, 2, 0))
			t.custom_minimum_size = Vector2(50, 50)
			t.tooltip_text = Items.item_name(it)
			t.add_child(Visuals.icon_rect(Visuals.item_icon_for(it), 48))
			tiles.add_child(t)
			UIFx.rise_in(t, 0.7 + 0.02 * mini(i, 30))
		if int(it.get("rarity", 0)) >= 2 and i < 12:
			var rar: int = int(it.get("rarity", 0))
			get_tree().create_timer(0.5 + 0.06 * i).timeout.connect(func(): Juice.play("coin", 0.8 + rar * 0.15))
	if tiles.get_child_count() > 0:
		scroll_v.add_child(tiles)
	if items.is_empty():
		scroll_v.add_child(UIKit.label("Nenhum item desta vez.", 16, UIKit.TEXT_DIM))
	scroll_v.add_child(UIKit.hair())
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 8)
	chips.add_theme_constant_override("v_separation", 8)
	scroll_v.add_child(chips)
	var cur: Dictionary = result.get("currencies", {})
	for id in DB.CURRENCY_ORDER:
		if int(cur.get(id, 0)) > 0:
			var chip := UIKit.chip(("%s ×%d" % [DB.CURRENCIES[id].name, int(cur[id])]).to_upper(), DB.CURRENCIES[id].color)
			if UIIcons.has("cur", id):
				# ícone da moeda dentro do chip, antes do texto
				var lbl: Control = chip.get_child(0)
				chip.remove_child(lbl)
				var row := UIKit.hbox(5)
				row.add_child(UIIcons.rect("cur", id, 16, DB.CURRENCIES[id].color))
				row.add_child(lbl)
				chip.add_child(row)
			chips.add_child(chip)
	for kk in result.get("keys", []):
		chips.add_child(UIKit.chip(("Chave T%d · %s" % [int(kk.get("tier", 1)), DB.BIOMES.get(kk.get("biome", "ruinas"), DB.BIOMES.ruinas).name]).to_upper(), UIKit.TEXT_2))
	UIFx.stagger(chips, 0.04, 0.8)

	# --- rodapé
	var foot := UIKit.hbox(12)
	v.add_child(foot)
	foot.add_child(UIKit.spacer())
	var again := _foot("JOGAR OUTRA CHAVE", func(): _close(0))
	again.add_theme_stylebox_override("normal", UIKit.style_pad(UIKit.PANEL_LIGHT, UIKit.BORDER_STRONG, 1, 2, 22, 10))
	foot.add_child(again)
	var hub := UIKit.button_primary("VOLTAR AO HUB", func(): _close(-1), 240)
	hub.add_theme_font_override("font", UIKit.font("caps"))
	hub.add_theme_font_size_override("font_size", 17)
	hub.custom_minimum_size.y = 44
	hub.set_meta("sfx", "confirm")
	foot.add_child(hub)
	UIFx.rise_in(foot, 0.9)

func _foot(text: String, cb: Callable) -> Button:
	var b := UIKit.button(text, cb)
	b.add_theme_font_override("font", UIKit.font("caps"))
	b.add_theme_font_size_override("font_size", 17)
	b.custom_minimum_size.y = 44
	return b

## Linha de item (os 3 melhores): ícone, nome na cor da raridade, base, e os mods à direita.
func _item_row(it: Dictionary, rc: Color) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.style_pad(UIKit.PANEL, rc, 1, 2, 16, 10))
	var h := UIKit.hbox(14)
	p.add_child(h)
	var ic := Visuals.icon_rect(Visuals.item_icon_for(it), 48)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var nv := UIKit.vbox(0)
	nv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(nv)
	var nm := UIKit.label(Items.item_name(it), 18, rc)
	nm.add_theme_font_override("font", UIKit.font("body_bold"))
	nv.add_child(nm)
	nv.add_child(UIKit.label("%s · %s · nível %d" % [DB.RARITY_NAMES[int(it.get("rarity", 0))], ItemDB.slot_label(str(it.get("slot", ""))), int(it.get("ilvl", 1))], 14, UIKit.TEXT_2))
	h.add_child(UIKit.spacer())
	var mods: PackedStringArray = []
	for a in (it.get("affixes", []) as Array).slice(0, 3):
		mods.append(Items.affix_bbcode(a))
	var mr := UIKit.rich("[right]%s[/right]" % "\n".join(mods), Vector2(300, 0))
	mr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(mr)
	p.tooltip_text = Items.item_name(it)
	return p

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and (e.keycode == KEY_ESCAPE or e.keycode == KEY_ENTER):
		get_viewport().set_input_as_handled()
		_close(-1)

## Fecha a tela; tab >= 0 leva o hub para essa aba (0 = Atlas, para jogar outra chave).
func _close(tab: int) -> void:
	GameState.last_result = {}
	var hub := get_parent()
	if tab >= 0 and hub != null and hub.get("tabs") != null:
		hub.tabs.current_tab = tab
	var t := create_tween()
	t.tween_property(self, "modulate:a", 0.0, 0.2)
	t.tween_callback(queue_free)
