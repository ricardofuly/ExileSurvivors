extends Control
## Tela Codex (GDD §15.2): receitas de evolução, bestiário, mods de mapa, boons e estatísticas da conta.
## Contrato do hub: monta a UI em _ready() e expõe refresh(). Só leitura — não muta o GameState.

const BEHAVIOR_NAMES := {
	0: "Persegue o jogador", 1: "Atira à distância (telegrafado)", 2: "Fortalece e cura aliados — prioridade de alvo",
	3: "Corre e detona", 4: "Invoca enxames", 5: "Chefe com fases", 6: "Fixo no lugar", 7: "Corre em linha reta (evento Estouro)",
}
const AFFIX_DESCS := {
	"veloz": "Move-se muito mais rápido.",
	"escudado": "Tem um escudo que absorve dano antes da Vida.",
	"explosivo": "Explode ao morrer — afaste-se do corpo.",
	"invocador": "Chama enxames periodicamente.",
	"teleporte": "Teleporta para perto do jogador.",
	"aura_lenta": "Lentifica o jogador que estiver por perto.",
	"rastro": "Deixa um rastro de fogo por onde passa.",
	"reflexo": "Devolve parte do dano recebido.",
	"regenerador": "Regenera Vida continuamente.",
	"tempestade": "Chama raios telegrafados sobre o jogador.",
}
const BOON_RARITY_NAMES := ["Comum", "Raro", "Épico"]
const BOON_RARITY_COLORS := [Color(0.82, 0.82, 0.82), Color(0.45, 0.6, 1.0), Color(0.8, 0.5, 1.0)]

var tabs: TabContainer
var evo_box: VBoxContainer
var chal_box: VBoxContainer
var stats_box: VBoxContainer

var sections_box: VBoxContainer
var detail_box: VBoxContainer

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# design: seções à esquerda | grade no centro | detalhe à direita
	var root := UIKit.hbox(0)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var left := _column(250, false, true)
	root.add_child(left)
	var lv := UIKit.vbox(10)
	left.add_child(lv)
	lv.add_child(UIKit.caps("Seções"))
	sections_box = UIKit.vbox(8)
	lv.add_child(sections_box)
	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(push)
	var note := UIKit.label("Tudo que você vê numa run entra aqui sozinho. Receitas de evolução ficam registradas na primeira vez que acontecem.", 14, UIKit.TEXT_2)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 200
	lv.add_child(note)
	var mid := _column(0, false, false)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(mid)
	tabs = TabContainer.new()
	tabs.tabs_visible = false
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_child(tabs)
	tabs.tab_changed.connect(func(_i):
		_build_sections()
		UIFx.fade_in(tabs.get_current_tab_control(), 0.2))
	var right := _column(380, true, false)
	root.add_child(right)
	detail_box = UIKit.vbox(14)
	right.add_child(detail_box)

	evo_box = UIKit.vbox(8)
	_add_tab("Evoluções", evo_box)
	chal_box = UIKit.vbox(8)
	_add_tab("Desafios", chal_box)
	_add_tab("Bestiário", _build_bestiary())
	_add_tab("Mods de Mapa", _build_map_mods())
	_add_tab("Boons", _build_boons())
	stats_box = UIKit.vbox(8)
	_add_tab("Conta", stats_box)
	refresh()

func _add_tab(title: String, content: Control) -> void:
	var s := UIKit.scroll(content)
	s.name = title
	tabs.add_child(s)

func _rich(text: String) -> RichTextLabel:
	var r := UIKit.rich(text)
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return r

func refresh() -> void:
	if evo_box == null:
		return
	_build_evolutions()
	_build_challenges()
	_build_stats()
	_build_sections()
	if detail_box.get_child_count() == 0:
		_show_detail({"title": "Codex", "col": UIKit.ACCENT, "glyph": "C", "sub": "Escolha um registro", "desc": "Clique numa entrada da grade para ver os detalhes.", "known": true})

func _column(w: float, line_left: bool, line_right: bool) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UIKit.style_pad(Color(0, 0, 0, 0), UIKit.BORDER, 0, 0, 24, 22)
	sb.border_width_left = 1 if line_left else 0
	sb.border_width_right = 1 if line_right else 0
	p.add_theme_stylebox_override("panel", sb)
	if w > 0.0:
		p.custom_minimum_size.x = w
	return p

## Seções (design): nome, contagem e barra de progresso na cor da seção; a ativa tem fundo e borda.
func _build_sections() -> void:
	UIKit.clear(sections_box)
	var bosses: int = int(GameState.data.codex.get("bosses", 0))
	var ndone: int = (Meta._m().done as Array).size()
	var defs := [["Evoluções", "%d/%d" % [discovered_count(), DB.EVOLUTIONS.size()], float(discovered_count()) / maxf(1.0, DB.EVOLUTIONS.size()), Color("c49bff")],
		["Desafios", "%d/%d" % [ndone, Meta.CHALLENGES.size()], float(ndone) / maxf(1.0, Meta.CHALLENGES.size()), Color("f3d35b")],
		["Bestiário", "%d" % DB.ENEMIES.size(), 1.0, UIKit.LIFE], ["Mods de mapa", "%d" % DB.MAP_MODS.size(), 1.0, UIKit.ACCENT],
		["Boons", "%d" % (DB.BOONS.size() + DB.ALTAR_BOONS.size()), 1.0, Color("7fa6ff")], ["Estatísticas", "", 1.0, UIKit.SOUL]]
	for i in range(defs.size()):
		var d: Array = defs[i]
		var on: bool = i == tabs.current_tab
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 62)
		var sb := UIKit.style(UIKit.PANEL_LIGHT if on else Color(0, 0, 0, 0), Color(d[3].r, d[3].g, d[3].b, 0.55) if on else Color(0, 0, 0, 0), 1, 3, 0)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", UIKit.style(UIKit.PANEL_LIGHT, Color(0, 0, 0, 0), 0, 3, 0))
		b.add_theme_stylebox_override("pressed", sb)
		b.set_meta("sfx", "tab")
		b.pressed.connect(func(): tabs.current_tab = i)
		var v := UIKit.vbox(8)
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.offset_left = 12
		v.offset_right = -12
		v.offset_top = 12
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(v)
		var h := UIKit.hbox(6)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(h)
		var nl := UIKit.label(d[0], 17, UIKit.TEXT if on else UIKit.TEXT_2)
		nl.add_theme_font_override("font", UIKit.font("body_bold"))
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nl)
		h.add_child(UIKit.num(d[1], 14, UIKit.TEXT_DIM))
		var bar := Control.new()
		bar.custom_minimum_size = Vector2(0, 4)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var f: float = d[2]
		var bc: Color = d[3]
		bar.draw.connect(func():
			bar.draw_rect(Rect2(0, 0, bar.size.x, 4), Color(1, 1, 1, 0.1))
			bar.draw_rect(Rect2(0, 0, bar.size.x * f, 4), bc))
		v.add_child(bar)
		sections_box.add_child(b)

## Detalhe à direita (design): selo grande, tipo, nome em Cinzel, descrição e o bloco extra.
func _show_detail(e: Dictionary) -> void:
	Sound.sfx("page")
	UIKit.clear(detail_box)
	var col: Color = e.col
	var known: bool = e.get("known", true)
	var head := UIKit.hbox(16)
	detail_box.add_child(head)
	var seal := Control.new()
	seal.custom_minimum_size = Vector2(76, 76)
	var glyph: String = e.glyph
	var etex: Texture2D = e.get("tex")
	seal.draw.connect(func():
		var c := Vector2(38, 38)
		seal.draw_circle(c, 36, Color(col.r, col.g, col.b, 0.14 if known else 0.05))
		seal.draw_arc(c, 36, 0, TAU, 48, col, 2.0, true)
		if etex != null:
			seal.draw_texture_rect(etex, Rect2(c - Vector2(24, 24), Vector2(48, 48)), false, _tint(etex, col, known))
		else:
			seal.draw_string(UIKit.font("cond"), Vector2(0, 50), glyph, HORIZONTAL_ALIGNMENT_CENTER, 76, 34, col))
	head.add_child(seal)
	var hv := UIKit.vbox(2)
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(hv)
	hv.add_child(UIKit.caps(e.sub, col, 12))
	var t := UIKit.title(e.title, 26, UIKit.TEXT if known else UIKit.TEXT_DIM)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size.x = 230
	hv.add_child(t)
	if str(e.get("desc", "")) != "":
		var d := UIKit.label(e.desc, 17, UIKit.TEXT if known else UIKit.TEXT_2)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size.x = 330
		detail_box.add_child(d)
	if e.has("extra"):
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", UIKit.style(UIKit.PANEL, UIKit.BORDER, 1, 2, 16))
		var bv := UIKit.vbox(10)
		box.add_child(bv)
		bv.add_child(UIKit.caps(e.get("extra_title", "Detalhes"), UIKit.TEXT_DIM, 12))
		bv.add_child((e.extra as Callable).call())
		detail_box.add_child(box)
	UIFx.fade_in(detail_box, 0.18)

## Cabeçalho do hub nesta aba (design): progresso do Codex.
func header_info() -> String:
	var pct: int = int(round(100.0 * discovered_count() / maxf(1.0, DB.EVOLUTIONS.size())))
	var filled: int = int(round(pct / 10.0))
	return "[right][color=%s]CODEX COMPLETO[/color]  [color=%s]%s[/color][color=#2a2e38]%s[/color]  [color=%s][b]%d%%[/b][/color][/right]" % [
		UIKit.hex(UIKit.TEXT_DIM), UIKit.hex(UIKit.SOUL), "▬".repeat(filled), "▬".repeat(10 - filled), UIKit.hex(UIKit.SOUL), pct]

# ------------------------------------------------------------------ desafios
## Desafios (core/meta.gd): cada um libera uma gema para gravar ou uma cor de manto/detalhes.
func _build_challenges() -> void:
	UIKit.clear(chal_box)
	var head := UIKit.hbox(12)
	chal_box.add_child(head)
	head.add_child(UIKit.title("Desafios", 26))
	head.add_child(UIKit.spacer())
	var ndone: int = (Meta._m().done as Array).size()
	head.add_child(UIKit.num("%d / %d" % [ndone, Meta.CHALLENGES.size()], 20, Color("f3d35b")))
	var note := UIKit.label("Desafios liberam variedade, não poder: gemas novas para gravar com a Gema Bruta e cores para o seu exilado.", 14, UIKit.TEXT_2)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chal_box.add_child(note)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chal_box.add_child(grid)
	for c in Meta.CHALLENGES:
		var done := Meta.is_done(c.id)
		var p := mini(Meta.progress(c.stat), int(c.target))
		var col: Color = Color("f3d35b") if done else UIKit.TEXT_2
		var sub := "Concluído" if done else "%s / %s" % [UIKit.fmt_int(p), UIKit.fmt_int(int(c.target))]
		var reward := Meta.reward_text(c)
		var frac := float(p) / maxf(float(c.target), 1.0)
		grid.add_child(_entry_card(c.name, col, "★" if done else "%d%%" % int(frac * 100.0), sub, c.desc,
			func() -> Control:
				return UIKit.label(("Liberado: " if done else "Libera: ") + reward, 15, Color("f3d35b") if done else UIKit.TEXT),
			done or frac > 0.0, "Recompensa", "Desafio", UIIcons.get_icon("chal", str(c.id))))

# ------------------------------------------------------------------ evoluções
## Quantas receitas já foram descobertas.
func discovered_count() -> int:
	var known: Array = GameState.data.codex.get("evolutions", [])
	var n := 0
	for eid in DB.EVOLUTIONS:
		if known.has(eid):
			n += 1
	return n

func _build_evolutions() -> void:
	UIKit.clear(evo_box)
	var known: Array = GameState.data.codex.get("evolutions", [])
	var dim: String = UIKit.hex(UIKit.TEXT_DIM)
	var head := UIKit.hbox(12)
	evo_box.add_child(head)
	head.add_child(UIKit.title("Evoluções", 26))
	head.add_child(UIKit.spacer())
	var pct: float = float(discovered_count()) / maxf(1.0, DB.EVOLUTIONS.size())
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(180, 6)
	bar.show_percentage = false
	bar.max_value = 1.0
	bar.value = pct
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("fill", UIKit.style(Color("c49bff"), Color("c49bff"), 0, 3, 0))
	head.add_child(bar)
	head.add_child(UIKit.num("%d / %d" % [discovered_count(), DB.EVOLUTIONS.size()], 20, Color("c49bff")))
	evo_box.add_child(_rich("[color=%s]Gema no nível %d + os 2 suportes da receita encaixados nela + abrir o Baú de Relíquia (chefe de 10:00). A skill evoluída absorve os 2 suportes e libera os sockets. Receitas entram aqui na primeira vez que acontecem.[/color]" % [dim, DB.GEM_MAX_LEVEL]))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	evo_box.add_child(grid)
	var i := 0
	for eid in DB.EVOLUTIONS:
		var e: Dictionary = DB.EVOLUTIONS[eid]
		var g: Dictionary = DB.GEMS.get(e.gem, {"name": e.gem, "attr": "int"})
		var gc: Color = DB.ATTR_COLORS.get(g.attr, UIKit.TEXT)
		var ok: bool = known.has(eid)
		var words: PackedStringArray = []
		for w in str(e.name).split(" "):
			if w.length() > 2:
				words.append(w.substr(0, 1))
		grid.add_child(_entry_card(str(e.name) if ok else "???", gc if ok else Color(0.35, 0.37, 0.42), "".join(words).substr(0, 2) if ok else "?",
			("Evoluída" if ok else "Base: %s" % g.name), (str(e.desc) if ok else "“%s”" % e.hint), func(): return _recipe_chips(e, ok, gc), ok, "Receita", "Evolução de %s" % g.name, Visuals.gem_icon(str(e.gem))))
		UIFx.rise_in(grid.get_child(grid.get_child_count() - 1), 0.02 * i)
		i += 1

## Cartão compacto do Codex (design): selo redondo com a sigla, nome (ou ???) e subtítulo; clique abre o
## detalhe na coluna da direita.
func _entry_card(title: String, col: Color, glyph: String, sub: String, desc: String, extra_fn: Callable, known: bool, extra_title: String = "Detalhes", kind: String = "", tex: Texture2D = null) -> Control:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 70)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UIKit.style(UIKit.PANEL, UIKit.BORDER, 1, 2, 0)
	b.add_theme_stylebox_override("normal", sb)
	var hv: StyleBoxFlat = sb.duplicate()
	hv.bg_color = UIKit.PANEL_LIGHT
	hv.border_color = Color(col.r, col.g, col.b, 0.8)
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	b.set_meta("sfx", "tab")
	var h := UIKit.hbox(12)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 12
	h.offset_right = -10
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var seal := Control.new()
	seal.custom_minimum_size = Vector2(44, 44)
	seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seal.draw.connect(func():
		var c := Vector2(22, 22)
		seal.draw_circle(c, 20, Color(col.r, col.g, col.b, 0.14 if known else 0.05))
		seal.draw_arc(c, 20, 0, TAU, 40, col, 2.0, true)
		if tex != null:
			seal.draw_texture_rect(tex, Rect2(c - Vector2(13, 13), Vector2(26, 26)), false, _tint(tex, col, known))
		else:
			seal.draw_string(UIKit.font("cond"), Vector2(0, 29), glyph, HORIZONTAL_ALIGNMENT_CENTER, 44, 19, col))
	h.add_child(seal)
	var v := UIKit.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var t := UIKit.label(title, 16, UIKit.TEXT if known else UIKit.TEXT_DIM)
	t.add_theme_font_override("font", UIKit.font("body_bold"))
	t.clip_text = true
	t.custom_minimum_size.x = 120
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(t)
	var sl := UIKit.label(sub, 13, UIKit.TEXT_DIM)
	sl.clip_text = true
	sl.custom_minimum_size.x = 120
	sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sl)
	var entry := {"title": title, "col": col, "glyph": glyph, "tex": tex, "sub": kind if kind != "" else sub, "desc": desc, "known": known, "extra_title": extra_title}
	if extra_fn.is_valid():
		entry["extra"] = extra_fn
	b.pressed.connect(func(): _show_detail(entry))
	return b

## Ícones de interface (brancos) levam a cor da entrada; ícones coloridos (gemas) ficam como são.
static func _tint(tex: Texture2D, col: Color, known: bool) -> Color:
	var c := col if tex.resource_path.begins_with(UIIcons.DIR) else Color.WHITE
	return c if known else Color(c, 0.4)

func _recipe_chips(e: Dictionary, ok: bool, gc: Color) -> Control:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 5)
	flow.add_theme_constant_override("v_separation", 5)
	flow.add_child(UIKit.chip(DB.GEMS.get(e.gem, {"name": e.gem}).name, gc))
	for sid in e.supports:
		flow.add_child(UIKit.chip(DB.SUPPORTS.get(sid, {"name": sid}).name if ok else "???", UIKit.GOOD if ok else UIKit.TEXT_DIM))
	return flow

# ------------------------------------------------------------------ bestiário
func _build_bestiary() -> Control:
	var box := UIKit.vbox(6)
	box.add_child(UIKit.label("INIMIGOS", 17, UIKit.ACCENT))
	box.add_child(_rich("[color=%s]Valores base de um mapa Tier 1 aos 0:00. A Vida cresce 15%%/min e ×1,35 por Tier; o Dano cresce 10%%/min e ×1,25 por Tier.[/color]" % UIKit.hex(UIKit.TEXT_DIM)))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	box.add_child(grid)
	for eid in DB.ENEMIES:
		var e: Dictionary = DB.ENEMIES[eid]
		var cost_txt := ""
		if int(e.cost) > 0:
			cost_txt = " · custo %d" % int(e.cost)
		var stats_fn := func() -> Control:
			var stats := UIKit.hbox(18)
			for kv in [["Vida", _num(e.hp)], ["Dano", _num(e.dmg)], ["Vel.", _num(e.speed)], ["XP", _num(e.xp)]]:
				var c := UIKit.vbox(0)
				c.add_child(UIKit.caps(kv[0], UIKit.TEXT_DIM, 11))
				c.add_child(UIKit.num(kv[1], 20))
				stats.add_child(c)
			return stats
		grid.add_child(_entry_card(str(e.name), (e.color as Color).lightened(0.25), str(e.name).substr(0, 2), str(BEHAVIOR_NAMES.get(int(e.behavior), "")) + cost_txt,
			str(BEHAVIOR_NAMES.get(int(e.behavior), "")) + ".", stats_fn, true, "Valores base (T1, 0:00)", "Inimigo", UIIcons.get_icon("enemy", str(eid))))
	box.add_child(HSeparator.new())
	box.add_child(UIKit.label("AFIXOS DE RARO (elites)", 17, UIKit.ACCENT))
	var lines: PackedStringArray = ["[color=%s]Cada Raro tem 1–3 afixos; é a principal fonte de variação entre runs.[/color]" % UIKit.hex(UIKit.TEXT_DIM)]
	for aid in DB.RARE_AFFIXES:
		lines.append("%s [color=%s][b]%s[/b][/color] — %s" % [UIIcons.bb("affix", aid, 18, DB.RARITY_COLORS[2]) if UIIcons.has("affix", aid) else "•", UIKit.hex(DB.RARITY_COLORS[2]), DB.RARE_AFFIXES[aid].name, AFFIX_DESCS.get(aid, "")])
	box.add_child(_rich("\n".join(lines)))
	box.add_child(HSeparator.new())
	box.add_child(UIKit.label("BIOMAS", 17, UIKit.ACCENT))
	var bl: PackedStringArray = []
	for bid in DB.BIOME_ORDER:
		var b: Dictionary = DB.BIOMES[bid]
		bl.append("• [b]%s[/b] — %s  [color=%s]Chefe: %s[/color]" % [b.name, b.desc, UIKit.hex(UIKit.TEXT_DIM), b.get("boss", "?")])
	box.add_child(_rich("\n".join(bl)))
	return box

func _num(v) -> String:
	var f: float = float(v)
	if f >= 100000.0:
		return "∞"
	if is_equal_approx(f, round(f)):
		return str(int(round(f)))
	return "%.1f" % f

# ------------------------------------------------------------------ mods de mapa
func _build_map_mods() -> Control:
	var box := UIKit.vbox(6)
	box.add_child(UIKit.label("MODS DE MAPA", 17, UIKit.ACCENT))
	box.add_child(_rich("[color=%s]Aparecem em Chaves Mágicas (1–2) e Raras (3–6). Cada mod aumenta o risco e paga em Quantidade/Raridade de loot ou tamanho dos packs.[/color]" % UIKit.hex(UIKit.TEXT_DIM)))
	var cats: Array = []
	for mid in DB.MAP_MODS:
		if not cats.has(DB.MAP_MODS[mid].cat):
			cats.append(DB.MAP_MODS[mid].cat)
	for cat in cats:
		box.add_child(UIKit.label(str(cat).to_upper(), 14, UIKit.TEXT_DIM))
		var lines: PackedStringArray = []
		for mid in DB.MAP_MODS:
			var m: Dictionary = DB.MAP_MODS[mid]
			if m.cat != cat:
				continue
			var bonus: PackedStringArray = []
			if float(m.qty) != 0.0:
				bonus.append("Quantidade +%d%%" % int(round(float(m.qty) * 100.0)))
			if float(m.rar) != 0.0:
				bonus.append("Raridade +%d%%" % int(round(float(m.rar) * 100.0)))
			if float(m.pack) != 0.0:
				bonus.append("Packs +%d%%" % int(round(float(m.pack) * 100.0)))
			lines.append("• [b]%s[/b] — %s  [color=%s]%s[/color]" % [m.name, m.desc, UIKit.hex(UIKit.GOOD), ", ".join(bonus)])
		box.add_child(_rich("\n".join(lines)))
	return box

# ------------------------------------------------------------------ boons
func _build_boons() -> Control:
	var box := UIKit.vbox(6)
	box.add_child(UIKit.label("BOONS (cartas de level-up)", 17, UIKit.ACCENT))
	box.add_child(_rich("[color=%s]Passivos da run com níveis. A etiqueta define quais Boons a sua Afinidade (aglomerados alocados na Árvore) puxa: 60%% das cartas vêm do loadout, 30%% da Afinidade, 10%% são coringa.[/color]" % UIKit.hex(UIKit.TEXT_DIM)))
	for rar in range(BOON_RARITY_NAMES.size()):
		var lines: PackedStringArray = []
		for bid in DB.BOONS:
			var b: Dictionary = DB.BOONS[bid]
			if int(b.rarity) != rar:
				continue
			var acol: Color = PassiveTree.AFF_COLORS.get(b.aff, UIKit.TEXT_DIM)
			lines.append("%s [color=%s][b]%s[/b][/color] — %s  [color=%s](por nível, máx. %d)[/color]  [color=%s]■ %s[/color]" % [
				UIIcons.bb("boon", bid, 18, BOON_RARITY_COLORS[rar]) if UIIcons.has("boon", bid) else "•", UIKit.hex(BOON_RARITY_COLORS[rar]), b.name, b.desc, UIKit.hex(UIKit.TEXT_DIM), int(b.max), UIKit.hex(acol), PassiveTree.AFF_NAMES.get(b.aff, b.aff)])
		if lines.is_empty():
			continue
		box.add_child(UIKit.label(BOON_RARITY_NAMES[rar].to_upper(), 14, BOON_RARITY_COLORS[rar]))
		box.add_child(_rich("\n".join(lines)))
	box.add_child(HSeparator.new())
	box.add_child(UIKit.label("BOONS DO ALTAR (5:00 — escolha 1 de 3)", 17, UIKit.ACCENT))
	var al: PackedStringArray = []
	for aid in DB.ALTAR_BOONS:
		al.append("%s [color=%s][b]%s[/b][/color] — %s" % [UIIcons.bb("boon", aid, 18, UIKit.ACCENT) if UIIcons.has("boon", aid) else "•", UIKit.hex(UIKit.ACCENT), DB.ALTAR_BOONS[aid].name, DB.ALTAR_BOONS[aid].desc])
	box.add_child(_rich("\n".join(al)))
	return box

# ------------------------------------------------------------------ conta
func _build_stats() -> void:
	UIKit.clear(stats_box)
	var st: Dictionary = GameState.data.get("stats", {})
	var runs: int = int(st.get("runs", 0))
	var wins: int = int(st.get("wins", 0))
	var dim: String = UIKit.hex(UIKit.TEXT_DIM)
	stats_box.add_child(UIKit.title("Estatísticas", 26))
	var tiles := GridContainer.new()
	tiles.columns = 4
	tiles.add_theme_constant_override("h_separation", 12)
	tiles.add_theme_constant_override("v_separation", 12)
	stats_box.add_child(tiles)
	for td in [["Runs", str(runs), UIKit.TEXT], ["Vitórias", str(wins), UIKit.ACCENT], ["Abates", UIKit.fmt_int(int(st.get("kills", 0))), UIKit.ACCENT],
			["Maior tempo", UIKit.fmt_time(float(st.get("best_time", 0.0))), UIKit.SOUL],
			["Evoluções", "%d/%d" % [discovered_count(), DB.EVOLUTIONS.size()], Color("c49bff")], ["Gemas", "%d/%d" % [GameState.data.owned_gems.size(), DB.GEMS.size()], UIKit.TEXT],
			["Suportes", "%d/%d" % [_owned_support_kinds(), DB.SUPPORTS.size()], UIKit.GOOD], ["Stash", "%d/%d" % [GameState.data.stash.size(), GameState.STASH_CAP], UIKit.TEXT_2]]:
		var c := UIKit.card(UIKit.PANEL, UIKit.BORDER, 16)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cv := UIKit.vbox(2)
		c.add_child(cv)
		cv.add_child(UIKit.caps(td[0]))
		cv.add_child(UIKit.num(td[1], 32, td[2]))
		tiles.add_child(c)
	UIFx.stagger(tiles, 0.03)
	stats_box.add_child(UIKit.caps("Detalhes"))
	var lines: PackedStringArray = []
	lines.append("Runs iniciadas: [b]%d[/b]" % runs)
	lines.append("Chefes derrotados (vitórias): [b]%d[/b]%s" % [wins, "  [color=%s](%d%% das runs)[/color]" % [dim, int(round(100.0 * wins / runs))] if runs > 0 else ""])
	lines.append("Inimigos mortos: [b]%d[/b]" % int(st.get("kills", 0)))
	lines.append("Maior tempo de run: [b]%s[/b]" % UIKit.fmt_time(float(st.get("best_time", 0.0))))
	lines.append("Evoluções descobertas: [b]%d / %d[/b]" % [discovered_count(), DB.EVOLUTIONS.size()])
	lines.append("Gemas ativas: [b]%d / %d[/b]  ·  Tipos de suporte: [b]%d / %d[/b]" % [GameState.data.owned_gems.size(), DB.GEMS.size(), _owned_support_kinds(), DB.SUPPORTS.size()])
	lines.append("Chaves de Mapa: [b]%d[/b]  ·  Itens no stash: [b]%d / %d[/b]" % [GameState.data.map_keys.size(), GameState.data.stash.size(), GameState.STASH_CAP])
	lines.append("[color=%s]Cada vitória dá +1 ponto passivo para todos os personagens (até 12).[/color]" % dim)
	stats_box.add_child(_rich("\n".join(lines)))
	stats_box.add_child(HSeparator.new())
	stats_box.add_child(UIKit.label("PERSONAGENS", 17, UIKit.ACCENT))
	var cl: PackedStringArray = []
	for cid in DB.CLASSES:
		if not GameState.data.chars.has(cid):
			continue
		var c: Dictionary = GameState.data.chars[cid]
		var cd: Dictionary = DB.CLASSES[cid]
		var asc: String = "sem Ascendência"
		if c.get("ascendancy", "") != "":
			asc = "%s (%d/%d)" % [DB.ASCENDANCIES[c.ascendancy].name, c.get("asc_nodes", []).size(), DB.ASC_MAX_POINTS]
		cl.append("[color=%s][b]%s[/b][/color]  Nível [b]%d[/b]  ·  %d nós na Árvore  ·  %s  ·  %d respec(s)" % [
			UIKit.hex(cd.color), cd.name, int(c.get("level", 1)), c.get("tree", []).size(), asc, int(c.get("respecs", 0))])
	stats_box.add_child(_rich("\n".join(cl)))

func _owned_support_kinds() -> int:
	var n := 0
	for sid in GameState.data.owned_supports:
		if int(GameState.data.owned_supports[sid]) > 0:
			n += 1
	return n
