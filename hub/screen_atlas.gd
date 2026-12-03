extends Control
## Tela Atlas (GDD §12): Chaves de Mapa, craft de Chave, Fundir, Cartógrafo, Maldição e Iniciar Run.
## Contrato do hub: monta a UI em _ready() e expõe refresh(). Toda mutação termina em GameState.commit().

const KEY_PRICE := 5            # Fragmentos por Chave T1 no Cartógrafo
const MAX_CURSE := 5
const MAGIC_MAX_MODS := 2
const RARE_MAX_MODS := 6
const KEY_RARITY_NAMES := ["Normal", "Mágica", "Rara"]
const CRAFT_ORDER := ["centelha", "brasa", "lapidar", "ruptura", "anulacao"]
const CRAFT_HELP := {
	"centelha": "Normal → Mágica (1–2 mods)",
	"brasa": "Mágica → Rara (completa até 3–6 mods)",
	"lapidar": "Adiciona 1 mod (Mágica máx. 2, Rara máx. 6)",
	"ruptura": "Rerrola todos os mods de uma Rara",
	"anulacao": "Remove 1 mod aleatório",
}
## Maldição (GDD §10.4), por nível.
const CURSE_ENEMY_LIFE := 0.12
const CURSE_ENEMY_SPEED := 0.06
const CURSE_ENEMY_DMG := 0.08
const CURSE_LOOT_QTY := 0.15
const CURSE_LOOT_RAR := 0.15

var selected := 0
var curse := 0

var keys_box: VBoxContainer
var keys_title: Label
var tools_box: VBoxContainer
var detail_box: VBoxContainer
var scene_preview: MapScenePreview
var run_box: VBoxContainer
var msg_label: Label
var _msg := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var root := UIKit.hbox(0)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	# colunas do design: chaves | chave selecionada | maldição, loadout e iniciar
	var left := _column(340, false, true)
	root.add_child(left)
	var lv := UIKit.vbox(10)
	left.add_child(lv)
	var kh := UIKit.hbox(8)
	lv.add_child(kh)
	kh.add_child(UIKit.caps("Chaves de mapa"))
	kh.add_child(UIKit.spacer())
	keys_title = UIKit.num("0", 15, UIKit.TEXT_2)
	kh.add_child(keys_title)
	keys_box = UIKit.vbox(12)
	lv.add_child(UIKit.scroll(keys_box))
	tools_box = UIKit.vbox(8)
	lv.add_child(tools_box)

	# centro (design): o próprio mapa da Chave em 3D de fundo, sem margem, com o texto por cima
	var mid := Control.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.clip_contents = true
	root.add_child(mid)
	scene_preview = MapScenePreview.new()
	scene_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mid.add_child(scene_preview)
	for grad in [[Vector2(0.5, 0.0), Vector2(0.5, 1.0), [[0.0, 0.0], [0.35, 0.05], [0.62, 0.78], [1.0, 0.96]]],
			[Vector2(0.0, 0.5), Vector2(1.0, 0.5), [[0.0, 0.55], [0.12, 0.0], [0.88, 0.0], [1.0, 0.55]]]]:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array()
		g.colors = PackedColorArray()
		for st in grad[2]:
			g.add_point(st[0], Color(UIKit.BG, st[1]))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill_from = grad[0]
		gt.fill_to = grad[1]
		gt.width = 64
		gt.height = 64
		var shade := TextureRect.new()
		shade.texture = gt
		shade.stretch_mode = TextureRect.STRETCH_SCALE
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mid.add_child(shade)
	var mid_pad := MarginContainer.new()
	mid_pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		mid_pad.add_theme_constant_override("margin_" + side, 24)
	mid_pad.add_theme_constant_override("margin_top", 22)
	mid_pad.add_theme_constant_override("margin_bottom", 22)
	mid.add_child(mid_pad)
	detail_box = UIKit.vbox(10)
	detail_box.alignment = BoxContainer.ALIGNMENT_END
	detail_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_pad.add_child(detail_box)

	var right := _column(380, true, false)
	root.add_child(right)
	run_box = UIKit.vbox(12)
	right.add_child(run_box)
	refresh()

## Coluna sem caixa, separada por uma linha fina (como no design).
func _column(w: float, line_left: bool, line_right: bool) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := UIKit.style_pad(Color(0, 0, 0, 0), UIKit.BORDER, 0, 0, 24, 22)
	sb.border_width_left = 1 if line_left else 0
	sb.border_width_right = 1 if line_right else 0
	p.add_theme_stylebox_override("panel", sb)
	if w > 0.0:
		p.custom_minimum_size.x = w
	return p

# ================================================================== helpers
func keys() -> Array:
	return GameState.data.map_keys

func selected_key() -> Dictionary:
	var ks: Array = keys()
	if selected < 0 or selected >= ks.size():
		return {}
	return ks[selected]

func _rarity(key: Dictionary) -> int:
	return clampi(int(key.get("rarity", 0)), 0, 2)

func _rarity_color(key: Dictionary) -> Color:
	return DB.RARITY_COLORS[_rarity(key)]

func _pct(v: float) -> String:
	return "%+d%%" % int(round(v * 100.0))

func _stats_line(key: Dictionary, with_curse: bool) -> String:
	var st: Dictionary = DB.key_stats(key)
	var q: float = float(st.qty)
	var r: float = float(st.rar)
	if with_curse:
		q += CURSE_LOOT_QTY * curse
		r += CURSE_LOOT_RAR * curse
	return "Quantidade [b]%s[/b]  ·  Raridade [b]%s[/b]  ·  Tamanho de pack [b]%s[/b]" % [_pct(q), _pct(r), _pct(float(st.pack))]

func curse_text(n: int) -> String:
	if n <= 0:
		return "Sem Maldição: inimigos e loot normais."
	return "Inimigos: +%d%% Vida, +%d%% Velocidade, +%d%% Dano.  Loot: +%d%% Quantidade, +%d%% Raridade." % [
		int(round(CURSE_ENEMY_LIFE * n * 100.0)), int(round(CURSE_ENEMY_SPEED * n * 100.0)), int(round(CURSE_ENEMY_DMG * n * 100.0)),
		int(round(CURSE_LOOT_QTY * n * 100.0)), int(round(CURSE_LOOT_RAR * n * 100.0))]

func flash(msg: String) -> void:
	_msg = msg
	if msg_label != null and is_instance_valid(msg_label):
		msg_label.text = msg

# ================================================================== refresh
func refresh() -> void:
	if keys_box == null:
		return
	var ks: Array = keys()
	selected = clampi(selected, 0, maxi(0, ks.size() - 1))
	_build_keys(ks)
	_build_tools(ks)
	_build_detail()
	_build_run()

func _build_keys(ks: Array) -> void:
	UIKit.clear(keys_box)
	keys_title.text = str(ks.size())
	if ks.is_empty():
		var l := UIKit.label("Nenhuma Chave. Cada run consome uma: compre no Cartógrafo abaixo.", 14, UIKit.TEXT_DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 290
		keys_box.add_child(l)
		return
	for i in range(ks.size()):
		var key: Dictionary = ks[i]
		var biome: Dictionary = DB.BIOMES.get(key.get("biome", "ruinas"), DB.BIOMES.ruinas)
		var st: Dictionary = DB.key_stats(key)
		var mods: Array = key.get("mods", [])
		var rc: Color = _rarity_color(key)
		var on: bool = i == selected
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 70)
		b.tooltip_text = "%s · %s · %d mod(s)" % [DB.key_name(key), KEY_RARITY_NAMES[_rarity(key)], mods.size()]
		var sb := UIKit.style(UIKit.PANEL, UIKit.ACCENT if on else UIKit.BORDER_STRONG, 1, 2, 0)
		b.add_theme_stylebox_override("normal", sb)
		var hv: StyleBoxFlat = sb.duplicate()
		hv.bg_color = UIKit.PANEL_LIGHT
		b.add_theme_stylebox_override("hover", hv)
		b.add_theme_stylebox_override("pressed", hv)
		var row := UIKit.hbox(14)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 14
		row.offset_right = -16
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(row)
		var badge := PanelContainer.new()
		badge.add_theme_stylebox_override("panel", UIKit.style(Color(0, 0, 0, 0), rc, 2, 2, 0))
		badge.custom_minimum_size = Vector2(44, 44)
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tl := UIKit.num("T%d" % int(key.get("tier", 1)), 20, rc)
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.add_child(tl)
		row.add_child(badge)
		var tv := UIKit.vbox(0)
		tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(tv)
		var bn := UIKit.label(str(biome.name), 16, UIKit.TEXT)
		bn.add_theme_font_override("font", UIKit.font("body_bold"))
		tv.add_child(bn)
		tv.add_child(UIKit.label("%s · %s" % [KEY_RARITY_NAMES[_rarity(key)], ("%d mod%s" % [mods.size(), "" if mods.size() == 1 else "s"]) if mods.size() > 0 else "sem mods"], 14, rc if _rarity(key) > 0 else UIKit.TEXT_2))
		var q: int = int(round(float(st.qty) * 100.0))
		if q > 0:
			var bonus := UIKit.num("+%d%%" % q, 15, UIKit.GOOD)
			bonus.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(bonus)
		for c in tv.get_children():
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.pressed.connect(select_key.bind(i))
		keys_box.add_child(b)

func _build_tools(ks: Array) -> void:
	UIKit.clear(tools_box)
	# Fundir (botão em caixa, largura toda) e Cartógrafo (texto), como no design
	var by_tier: Dictionary = {}
	for key in ks:
		var t: int = int(key.get("tier", 1))
		by_tier[t] = int(by_tier.get(t, 0)) + 1
	var tiers: Array = by_tier.keys()
	tiers.sort()
	for t in tiers:
		if int(by_tier[t]) >= 3 and int(t) < DB.MAX_TIER:
			var fb := UIKit.button("FUNDIR 3× T%d EM T%d" % [int(t), int(t) + 1], fuse_keys.bind(int(t)))
			fb.add_theme_font_override("font", UIKit.font("caps"))
			fb.add_theme_font_size_override("font_size", 16)
			fb.custom_minimum_size.y = 44
			fb.add_theme_stylebox_override("normal", UIKit.style_pad(UIKit.PANEL_LIGHT, UIKit.BORDER_STRONG, 1, 2, 12, 8))
			fb.tooltip_text = "Você tem %d chaves T%d." % [int(by_tier[t]), int(t)]
			tools_box.add_child(fb)
	var frag: int = GameState.currency("fragmentos")
	var free_key: bool = cartographer_is_free()
	var cb := UIKit.button_quiet("CARTÓGRAFO · CHAVE T1 GRÁTIS" if free_key else "CARTÓGRAFO · CHAVE T1 POR %d FRAGMENTOS" % KEY_PRICE, buy_key)
	cb.add_theme_font_override("font", UIKit.font("caps"))
	cb.add_theme_font_size_override("font_size", 16)
	cb.alignment = HORIZONTAL_ALIGNMENT_LEFT
	cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cb.disabled = not free_key and frag < KEY_PRICE
	cb.tooltip_text = "Você tem %d Fragmentos. Sem nenhuma Chave e sem Fragmentos, o Cartógrafo dá uma de graça." % frag
	tools_box.add_child(cb)
	_build_meta()

## Metas longas (core/meta.gd): troféus por bioma, run diária e o chefe final.
func _build_meta() -> void:
	tools_box.add_child(UIKit.hair())
	# troféus: maior Tier com o chefe derrotado em cada bioma
	var th := UIKit.hbox(6)
	tools_box.add_child(UIKit.caps("Troféus dos chefes"))
	tools_box.add_child(th)
	var tr: Dictionary = Meta._m().trophies
	for bid in DB.BIOME_ORDER:
		var t := int(tr.get(bid, 0))
		var bname: String = DB.BIOMES[bid].name
		var chip := UIKit.chip("T%d" % t if t > 0 else "—", UIKit.ACCENT if t > 0 else UIKit.TEXT_DIM, t > 0)
		chip.tooltip_text = "%s · %s: %s" % [bname, DB.BIOMES[bid].boss, ("derrotado no Tier %d" % t) if t > 0 else "ainda não derrotado"]
		chip.mouse_filter = Control.MOUSE_FILTER_STOP
		th.add_child(chip)
	# run diária
	var dc: Dictionary = Meta.daily_config()
	var dk: Dictionary = dc.key
	var mods: Array = []
	for m in dk.mods:
		mods.append(DB.MAP_MODS[m].name if DB.MAP_MODS.has(m) else m)
	var dp := PanelContainer.new()
	dp.add_theme_stylebox_override("panel", UIKit.style(UIKit.PANEL, UIKit.SOUL.darkened(0.3), 1, 2, 12))
	tools_box.add_child(dp)
	var dv := UIKit.vbox(4)
	dp.add_child(dv)
	var dh := UIKit.hbox(6)
	dv.add_child(dh)
	dh.add_child(UIKit.caps("Run diária", UIKit.SOUL, 13))
	dh.add_child(UIKit.spacer())
	var streak := Meta.daily_streak()
	if streak > 0:
		dh.add_child(UIKit.caps("%d dia%s seguido%s" % [streak, "s" if streak > 1 else "", "s" if streak > 1 else ""], UIKit.ACCENT, 12))
	var dl := UIKit.label("%s · Tier %d · Maldição %d · %s" % [DB.BIOMES[dk.biome].name, int(dk.tier), int(dc.curse), " · ".join(mods)], 13, UIKit.TEXT_2)
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dl.custom_minimum_size.x = 280
	dv.add_child(dl)
	var best := Meta.daily_best()
	var db := UIKit.button("JOGAR A DIÁRIA" + ("  ·  RECORDE %s" % UIKit.fmt_int(best) if best > 0 else ""), start_daily)
	db.add_theme_font_override("font", UIKit.font("caps"))
	db.tooltip_text = "Mesmo mapa, mods e semente para todos hoje. Não gasta Chave. Pontos = abates + 5×segundos + 3.000 pelo chefe."
	dv.add_child(db)
	# chefe final
	var frs: Array = Meta.fragments()
	var pin_ok := Meta.pinnacle_unlocked()
	var pb := UIKit.button("O TRONO CINZENTO" if pin_ok else "TRONO CINZENTO · FRAGMENTOS %d/%d" % [frs.size(), Meta.PINNACLE_FRAGMENTS], start_pinnacle)
	pb.add_theme_font_override("font", UIKit.font("caps"))
	pb.disabled = not pin_ok
	pb.tooltip_text = "Chefe final (Tier %d): o chefe chega aos 3:00 com os ataques de todos os chefes. Fragmentos: derrote chefes de biomas diferentes no Tier %d ou acima." % [Meta.PINNACLE_TIER, Meta.FRAGMENT_MIN_TIER]
	if pin_ok:
		pb.add_theme_color_override("font_color", Color("e5484d"))
	tools_box.add_child(pb)

func start_daily() -> void:
	GameState.start_run(Meta.daily_config())

func start_pinnacle() -> void:
	if Meta.pinnacle_unlocked():
		GameState.start_run(Meta.pinnacle_config())

func _build_detail() -> void:
	UIKit.clear(detail_box)
	var key: Dictionary = selected_key()
	if key.is_empty():
		detail_box.add_child(UIKit.label("Selecione uma Chave de Mapa.", 16, UIKit.TEXT_DIM))
		return
	var biome: Dictionary = DB.BIOMES.get(key.get("biome", "ruinas"), DB.BIOMES.ruinas)
	var tier: int = int(key.get("tier", 1))
	var rc: Color = _rarity_color(key)
	var st: Dictionary = DB.key_stats(key)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 22)
	pad.add_theme_constant_override("margin_right", 22)
	detail_box.add_child(pad)
	var v := UIKit.vbox(14)
	pad.add_child(v)
	# prévia do mapa (fundo da coluna): a arena com a semente da Chave — o mesmo mapa da run
	var dense: bool = (st.effects as Dictionary).has("dense_obstacles")   # igual à run (bioma + mods)
	if scene_preview != null:
		scene_preview.show_map(key_seed(key), str(key.get("biome", "ruinas")), dense)
	var chips := UIKit.hbox(10)
	v.add_child(chips)
	chips.add_child(UIKit.chip("TIER %d · %s" % [tier, KEY_RARITY_NAMES[_rarity(key)].to_upper()], rc if _rarity(key) > 0 else UIKit.TEXT_2))
	chips.add_child(UIKit.chip("CHEFE: %s" % str(biome.get("boss", "?")).to_upper(), UIKit.TEXT_2))
	var bt := UIKit.title(str(biome.name), 64)
	v.add_child(bt)
	UIFx.rise_in(bt, 0.0, 0.0, 0.25)
	v.add_child(UIKit.label(str(biome.desc), 17, UIKit.TEXT_2))
	var mods: Array = key.get("mods", [])
	var CAT_COL := {"Monstros": UIKit.LIFE, "Ambiente": UIKit.ACCENT, "Jogador": Color("7fa6ff"), "Recompensa": UIKit.GOOD}
	for mid in mods:
		var md: Dictionary = DB.MAP_MODS.get(mid, {})
		if md.is_empty():
			continue
		var r := UIKit.hbox(14)
		var dot := Control.new()
		dot.custom_minimum_size = Vector2(10, 10)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var dc: Color = CAT_COL.get(md.cat, UIKit.TEXT_2)
		dot.draw.connect(func():
			dot.draw_colored_polygon(PackedVector2Array([Vector2(5, 0), Vector2(10, 5), Vector2(5, 10), Vector2(0, 5)]), dc))
		r.add_child(dot)
		var nm := UIKit.label(str(md.name), 16, UIKit.TEXT)
		nm.add_theme_font_override("font", UIKit.font("body_bold"))
		nm.custom_minimum_size.x = 196
		r.add_child(nm)
		r.add_child(UIKit.label(str(md.desc), 15, UIKit.TEXT_2))
		v.add_child(r)
	if mods.is_empty():
		v.add_child(UIKit.label("Sem mods: mapa base. Use uma Centelha para torná-la Mágica.", 15, UIKit.TEXT_DIM))
	var tiles := UIKit.hbox(14)
	v.add_child(tiles)
	for td in [["Quantidade", "+%d%%" % int(round(float(st.qty) * 100.0)), UIKit.GOOD], ["Raridade", "+%d%%" % int(round(float(st.rar) * 100.0)), UIKit.GOOD],
			["Inimigos", "+%d%% vida" % int(round((DB.enemy_life_scale(0.0, tier) - 1.0) * 100.0)), UIKit.BAD]]:
		var tp := PanelContainer.new()
		tp.add_theme_stylebox_override("panel", UIKit.style_pad(Color(0, 0, 0, 0), UIKit.BORDER_STRONG, 1, 2, 18, 12))
		var th := UIKit.hbox(8)
		tp.add_child(th)
		var cap := UIKit.caps(td[0], UIKit.TEXT_DIM, 11)
		cap.size_flags_vertical = Control.SIZE_SHRINK_END
		th.add_child(cap)
		th.add_child(UIKit.num(td[1], 32, td[2]))
		tiles.add_child(tp)
	# craft da chave (as mesmas moedas dos itens), compacto
	var craft := UIKit.hbox(8)
	v.add_child(craft)
	craft.add_child(UIKit.caps("Craft da chave", UIKit.TEXT_DIM, 12))
	for cid in CRAFT_ORDER:
		var cd: Dictionary = DB.CURRENCIES[cid]
		var why: String = craft_reason(cid)
		var b := UIKit.button("%s ×%d" % [cd.name, GameState.currency(cid)], craft_key.bind(cid))
		b.add_theme_font_override("font", UIKit.font("caps"))
		b.add_theme_font_size_override("font_size", 14)
		b.add_theme_color_override("font_color", cd.color)
		b.disabled = why != ""
		b.tooltip_text = CRAFT_HELP[cid] if why == "" else "%s\n%s" % [CRAFT_HELP[cid], why]
		var ic := UIIcons.get_icon("cur", cid)
		if ic != null:
			b.icon = ic
			b.add_theme_constant_override("icon_max_width", 18)
			b.add_theme_color_override("icon_normal_color", cd.color)
			b.add_theme_color_override("icon_hover_color", (cd.color as Color).lightened(0.3))
			b.add_theme_color_override("icon_pressed_color", cd.color)
			b.add_theme_color_override("icon_disabled_color", Color(cd.color, 0.35))
		craft.add_child(b)
	msg_label = UIKit.label(_msg, 14, UIKit.ACCENT)
	v.add_child(msg_label)

func _build_run() -> void:
	UIKit.clear(run_box)
	var head := UIKit.hbox(8)
	run_box.add_child(head)
	var hc := UIKit.caps("Maldição", Color("b57bf0"), 13)
	hc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(hc)
	head.add_child(UIKit.spacer())
	var hr := UIKit.label("risco voluntário", 15, UIKit.TEXT_2)
	hr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(hr)
	var row := UIKit.hbox(6)
	run_box.add_child(row)
	for n in range(MAX_CURSE + 1):
		var on: bool = n == curse
		var b := Button.new()
		b.text = str(n)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.custom_minimum_size = Vector2(50, 48)
		b.add_theme_font_override("font", UIKit.font("cond"))
		b.add_theme_font_size_override("font_size", 20)
		var sb := UIKit.style_pad(Color("b57bf0") if on else UIKit.PANEL, UIKit.BORDER_STRONG if not on else Color("b57bf0"), 1, 0, 0, 0)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", UIKit.style_pad(Color("b57bf0") if on else UIKit.PANEL_LIGHT, Color("b57bf0"), 1, 0, 0, 0))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_color_override("font_color", Color.WHITE if on else UIKit.TEXT)
		b.tooltip_text = curse_text(n)
		b.set_meta("sfx", "tab")
		b.pressed.connect(set_curse.bind(n))
		row.add_child(b)
	var ct := UIKit.label(_curse_short(curse), 15, UIKit.TEXT)
	ct.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ct.custom_minimum_size.x = 330
	run_box.add_child(ct)
	run_box.add_child(UIKit.hair())
	run_box.add_child(UIKit.caps("Loadout"))
	var chr: Dictionary = GameState.chr
	var skills: Array = chr.skills
	var free_slots := 0
	for i in range(skills.size()):
		var sk = skills[i]
		if sk == null or not DB.GEMS.has(sk.gem):
			free_slots += 1
			continue
		var g: Dictionary = DB.GEMS[sk.gem]
		var sn: PackedStringArray = []
		for sid in sk.supports:
			if DB.SUPPORTS.has(sid):
				sn.append(DB.SUPPORTS[sid].name.get_slice(" ", 0))
		var lr := UIKit.hbox(8)
		var gl := UIKit.label(g.name, 16, DB.ATTR_COLORS.get(g.attr, UIKit.TEXT))
		gl.add_theme_font_override("font", UIKit.font("body_bold"))
		lr.add_child(gl)
		lr.add_child(UIKit.spacer())
		lr.add_child(UIKit.label(" + ".join(sn) if not sn.is_empty() else "sem suportes", 15, UIKit.TEXT_2))
		run_box.add_child(lr)
	if free_slots > 0:
		var fr := UIKit.hbox(8)
		fr.add_child(UIKit.label("Slot livre" if free_slots == 1 else "%d slots livres" % free_slots, 15, UIKit.TEXT_DIM))
		fr.add_child(UIKit.spacer())
		fr.add_child(UIKit.label("%d gema%s na bolsa" % [chr.bag.size(), "" if chr.bag.size() == 1 else "s"], 15, UIKit.TEXT_DIM))
		run_box.add_child(fr)
	for w in warnings():
		var wr := UIKit.rich("[color=%s]◆[/color] [color=%s]%s[/color]" % [UIKit.hex(UIKit.ACCENT), UIKit.hex(UIKit.ACCENT), w], Vector2(330, 0))
		wr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		run_box.add_child(wr)
	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	run_box.add_child(push)
	var note := UIKit.label("A chave é consumida ao entrar. Morrer antes do chefe mantém o loot coletado.", 14, UIKit.TEXT_2)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 330
	run_box.add_child(note)
	var why: String = can_start()
	var start := UIKit.button_primary("INICIAR RUN", start_run)
	start.custom_minimum_size.y = 68
	start.add_theme_font_override("font", UIKit.font("caps"))
	start.add_theme_font_size_override("font_size", 26)
	start.add_theme_stylebox_override("normal", UIKit.style_pad(UIKit.ACCENT, UIKit.ACCENT, 1, 2, 16, 9))
	start.set_meta("sfx", "confirm")
	start.disabled = why != ""
	run_box.add_child(start)
	if why == "":
		UIFx.breathe(start, 1.015, 2.2)
	else:
		var wl2 := UIKit.label(why, 13, UIKit.BAD)
		wl2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		wl2.custom_minimum_size.x = 330
		run_box.add_child(wl2)

func _curse_short(n: int) -> String:
	if n <= 0:
		return "Sem Maldição: inimigos e loot normais."
	return "Inimigos +%d%% vida, +%d%% velocidade, +%d%% dano. Loot +%d%%." % [int(round(CURSE_ENEMY_LIFE * n * 100.0)),
		int(round(CURSE_ENEMY_SPEED * n * 100.0)), int(round(CURSE_ENEMY_DMG * n * 100.0)), int(round(CURSE_LOOT_QTY * n * 100.0))]

func warnings() -> PackedStringArray:
	var out: PackedStringArray = []
	var chr: Dictionary = GameState.chr
	for s in chr.skills:
		if s == null or not DB.GEMS.has(s.gem):
			continue
		var g: Dictionary = DB.GEMS[s.gem]
		var have: float = GameState.attr(g.attr)
		if have < float(g.req):
			out.append("%s requer %d de %s (você tem %d)." % [g.name, int(g.req), DB.ATTR_NAMES[g.attr], int(have)])
	if GameState.spirit_used() > float(GameState.summary().spirit):
		out.append("Espírito reservado acima do limite.")
	if GameState.passive_points_free() > 0:
		out.append("%d ponto(s) passivo(s) sem gastar (aba Árvore Passiva)." % GameState.passive_points_free())
	if chr.ascendancy == "" and int(chr.asc_points) >= 1:
		out.append("Ascendência liberada e ainda não escolhida.")
	elif chr.ascendancy != "" and GameState.asc_points_free() > 0:
		out.append("%d ponto(s) de Ascendência sem gastar." % GameState.asc_points_free())
	if chr.bag.is_empty() and GameState.data.owned_gems.size() > GameState.loadout().size():
		out.append("Bolsa de Gemas vazia: nenhuma carta “Nova Skill” vai aparecer.")
	return out

## "" se dá para iniciar a run; senão, o motivo.
func can_start() -> String:
	if selected_key().is_empty():
		return "Sem Chave de Mapa selecionada. Compre uma no Cartógrafo."
	if GameState.loadout().is_empty():
		return "Nenhuma skill equipada — equipe uma gema na aba Gemas."
	return ""

func cartographer_is_free() -> bool:
	return keys().is_empty() and GameState.currency("fragmentos") < KEY_PRICE

## "" se a moeda pode ser usada na Chave selecionada; senão, o motivo.
func craft_reason(currency_id: String) -> String:
	var key: Dictionary = selected_key()
	if key.is_empty():
		return "nenhuma Chave selecionada"
	if not CRAFT_ORDER.has(currency_id):
		return "moeda inválida"
	var rar: int = _rarity(key)
	var n: int = key.get("mods", []).size()
	match currency_id:
		"centelha":
			if rar != 0:
				return "só em Chave Normal"
		"brasa":
			if rar != 1:
				return "só em Chave Mágica"
		"lapidar":
			if rar == 0:
				return "só em Mágica/Rara"
			if n >= (MAGIC_MAX_MODS if rar == 1 else RARE_MAX_MODS):
				return "sem espaço para mods"
		"ruptura":
			if rar != 2:
				return "só em Chave Rara"
		"anulacao":
			if n == 0:
				return "sem mods para remover"
	if GameState.currency(currency_id) <= 0:
		return "você não tem"
	return ""

# ================================================================== ações (públicas)
func select_key(i: int) -> void:
	selected = clampi(i, 0, maxi(0, keys().size() - 1))
	flash("")
	refresh()

func set_curse(n: int) -> void:
	curse = clampi(n, 0, MAX_CURSE)
	refresh()

## Aplica uma moeda de crafting na Chave selecionada.
func craft_key(currency_id: String) -> bool:
	var why: String = craft_reason(currency_id)
	if why != "":
		flash("%s: %s." % [DB.CURRENCIES.get(currency_id, {"name": currency_id}).name, why])
		return false
	var key: Dictionary = selected_key()
	var rng: RandomNumberGenerator = GameState.rng
	var mods: Array = key.get("mods", [])
	if not GameState.spend_currency(currency_id, 1):
		return false
	var msg := ""
	match currency_id:
		"centelha":
			key.rarity = 1
			key.mods = DB.roll_map_mods(rng.randi_range(1, MAGIC_MAX_MODS), rng, [])
			msg = "A Chave virou Mágica."
		"brasa":
			key.rarity = 2
			key.mods = DB.roll_map_mods(maxi(rng.randi_range(3, RARE_MAX_MODS), mods.size()), rng, mods)
			msg = "A Chave virou Rara."
		"lapidar":
			key.mods = DB.roll_map_mods(mods.size() + 1, rng, mods)
			msg = "Mod adicionado: %s." % DB.MAP_MODS[key.mods[-1]].name
		"ruptura":
			key.mods = DB.roll_map_mods(rng.randi_range(3, RARE_MAX_MODS), rng, [])
			msg = "Mods rerrolados."
		"anulacao":
			var out: Array = mods.duplicate()
			var gone: String = out[rng.randi() % out.size()]
			out.erase(gone)
			key.mods = out
			msg = "Mod removido: %s." % DB.MAP_MODS.get(gone, {"name": gone}).name
	_msg = msg
	GameState.commit()
	return true

## Funde as 3 Chaves de menor raridade do Tier em 1 Chave Normal de Tier+1 (bioma aleatório).
func fuse_keys(tier: int) -> bool:
	if tier >= DB.MAX_TIER:
		flash("Tier máximo: não dá para fundir.")
		return false
	var ks: Array = keys()
	var idx: Array = []
	for i in range(ks.size()):
		if int(ks[i].get("tier", 1)) == tier:
			idx.append(i)
	if idx.size() < 3:
		flash("Precisa de 3 Chaves T%d." % tier)
		return false
	# menor raridade primeiro, depois menos mods, depois a mais antiga
	idx.sort_custom(func(a, b):
		var ka: Dictionary = ks[a]
		var kb: Dictionary = ks[b]
		var ra: int = int(ka.get("rarity", 0)) * 100 + ka.get("mods", []).size()
		var rb: int = int(kb.get("rarity", 0)) * 100 + kb.get("mods", []).size()
		return ra < rb or (ra == rb and a < b))
	var use: Array = idx.slice(0, 3)
	use.sort()
	use.reverse()
	for i in use:
		ks.remove_at(i)
	var rng: RandomNumberGenerator = GameState.rng
	var biome: String = DB.BIOME_ORDER[rng.randi() % DB.BIOME_ORDER.size()]
	ks.append(DB.new_key(tier + 1, biome))
	selected = ks.size() - 1
	_msg = "Fusão concluída: nova Chave T%d." % (tier + 1)
	GameState.commit()
	return true

## Cartógrafo: Chave T1 por 5 Fragmentos; grátis se não houver Chaves nem Fragmentos (anti soft-lock).
func buy_key() -> bool:
	if not cartographer_is_free():
		if not GameState.spend_currency("fragmentos", KEY_PRICE):
			flash("O Cartógrafo cobra %d Fragmentos." % KEY_PRICE)
			return false
	var rng: RandomNumberGenerator = GameState.rng
	var biome: String = DB.BIOME_ORDER[rng.randi() % DB.BIOME_ORDER.size()]
	var ks: Array = keys()
	ks.append(DB.new_key(1, biome))
	selected = ks.size() - 1
	_msg = "O Cartógrafo entregou uma Chave T1."
	GameState.commit()
	return true

## Configuração que seria enviada para GameState.start_run (vazia se não der para iniciar).
## Semente do mapa da Chave: criada na primeira vez que a Chave é vista e gravada nela, para a
## prévia e a run usarem o mesmo mapa.
func key_seed(key: Dictionary) -> int:
	if not key.has("seed"):
		key["seed"] = randi() & 0x7fffffff
		GameState.save()
	return int(key.seed)

func run_config() -> Dictionary:
	if can_start() != "":
		return {}
	var key: Dictionary = selected_key()
	return {"mode": "map", "key": key.duplicate(true), "key_index": selected, "curse": curse, "seed": key_seed(key)}

func start_run() -> bool:
	var cfg: Dictionary = run_config()
	if cfg.is_empty():
		flash(can_start())
		return false
	Tutorial.on_run_started()
	GameState.start_run(cfg)
	return true
