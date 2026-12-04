extends CanvasLayer
## HUD da run (GDD §15.1) + modais: level-up (cartas), Altar, Relíquia, Portal, pausa e fim de run.
## Visual final "Cinza e Brasa" (design: boards HUD, Level-up, Relíquia e Fim da run), com game feel:
## barra de vida com rastro do dano, vinheta de vida baixa, contadores que pulam, cartas distribuídas,
## raios de evolução, números do resultado contando e sons de UI (autoload Juice).

const XP_COL := Color("63e0d0")
const EVO_COL := Color("c49bff")

var run
var root: Control
var debug_on := false

var xp_bar: Control
var xp_frac := 0.0
var level_lbl: Label
var level_box: Control
var last_level := 1
var timer_lbl: Label
var next_lbl: Label
var timeline: Control
var kills_lbl: Label
var alive_lbl: Label
var last_kills := 0
var globe: Control
var life_flask: FlaskGauge         ## frasco de vida (enche pelas cargas)
var util_flask: FlaskGauge         ## frasco utilitário (enche pela recarga; esvazia enquanto dura)
var life_lbl: RichTextLabel
var es_lbl: Label
var shown_life := 1.0     ## fração exibida (persegue a real)
var trail_life := 1.0     ## rastro branco do dano
var skill_bar: Control
var boss_box: VBoxContainer
var boss_lbl: Label
var boss_bar: Control
var boss_frac := 1.0
var banner_box: Control
var banner_lbl: Label
var banner_t := 0.0
var banner_dur := 1.0
var toast_box: VBoxContainer
var toasts: Array = []
var debug_lbl: Label
var input_hint: Label
var vignette: Control
var hurt_a := 0.0
var t_acc := 0.0
var modal_root: Control
var modal_kind := ""
var modal_cards: Array = []
var guide: Control
var dummy_lbl: Label
var dummy_panel: Control
var dummy_navigation := false
var font: Font
var font_cond: Font
var fps_acc := 0.0

func setup(run_ref, theme: Theme) -> void:
	run = run_ref
	layer = 5
	font = UIKit.font("body_bold")
	font_cond = UIKit.font("cond")
	root = Control.new()
	root.theme = theme
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	vignette = Control.new()
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.draw.connect(_draw_vignette)
	root.add_child(vignette)

	# --- topo: XP (faixa fina), nível, relógio, abates
	xp_bar = Control.new()
	xp_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	xp_bar.offset_bottom = 8
	xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp_bar.draw.connect(_draw_xp)
	root.add_child(xp_bar)

	level_box = UIKit.hbox(8)
	level_box.position = Vector2(22, 20)
	level_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(level_box)
	var lv_cap := UIKit.caps("Nível", XP_COL, 13)
	lv_cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	level_box.add_child(lv_cap)
	level_lbl = UIKit.num("1", 30, Color.WHITE)
	_outline(level_lbl, 5)
	level_box.add_child(level_lbl)

	var top := UIKit.vbox(0)
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top.offset_top = 14
	top.offset_left = -260
	top.offset_right = 260
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	timer_lbl = UIKit.num("0:00", 44, Color.WHITE)
	timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outline(timer_lbl, 6)
	top.add_child(timer_lbl)
	# linha do tempo da run (design): Altar 5:00, Chefe 10:00, Anoitecer 12:00
	timeline = Control.new()
	timeline.custom_minimum_size = Vector2(460, 14)
	timeline.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	timeline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timeline.draw.connect(_draw_timeline)
	top.add_child(timeline)
	next_lbl = UIKit.caps("", Color.WHITE, 13)
	next_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outline(next_lbl, 4)
	top.add_child(next_lbl)
	boss_box = UIKit.vbox(4)
	boss_box.visible = false
	top.add_child(boss_box)
	boss_lbl = UIKit.title("", 20, Color(1.0, 0.45, 0.42))
	boss_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outline(boss_lbl, 5)
	boss_box.add_child(boss_lbl)
	boss_bar = Control.new()
	boss_bar.custom_minimum_size = Vector2(520, 14)
	boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar.draw.connect(_draw_boss)
	boss_box.add_child(boss_bar)

	var stats := UIKit.hbox(26)
	stats.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	stats.offset_left = -340
	stats.offset_top = 18
	stats.offset_right = -24
	stats.alignment = BoxContainer.ALIGNMENT_END
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(stats)
	kills_lbl = _stat(stats, "Abates")
	alive_lbl = _stat(stats, "Vivos")

	# --- banner
	banner_box = Control.new()
	banner_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	banner_box.offset_top = 150
	banner_box.offset_left = -700
	banner_box.offset_right = 700
	banner_box.offset_bottom = 230
	banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_box.visible = false
	banner_box.draw.connect(_draw_banner_lines)
	root.add_child(banner_box)
	banner_lbl = UIKit.title("", 40, Color.WHITE)
	banner_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_outline(banner_lbl, 9)
	banner_box.add_child(banner_lbl)

	# --- toasts (loot)
	toast_box = UIKit.vbox(5)
	toast_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	toast_box.offset_left = -400
	toast_box.offset_right = -20
	toast_box.offset_top = -150
	toast_box.alignment = BoxContainer.ALIGNMENT_END
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast_box)

	# --- vida, escudo, frascos, esquiva (canto inferior esquerdo)
	globe = Control.new()
	globe.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	globe.offset_left = 22
	globe.offset_top = -150
	globe.offset_right = 480
	globe.offset_bottom = -18
	globe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	globe.draw.connect(_draw_globe)
	root.add_child(globe)
	life_flask = FlaskGauge.new().set_base(FlaskGauge.base_for_slot("flask1"))
	life_flask.position = Vector2(-2, 76)
	life_flask.size = Vector2(56, 56)
	globe.add_child(life_flask)
	util_flask = FlaskGauge.new().set_base(FlaskGauge.base_for_slot("flask2"))
	util_flask.position = Vector2(104, 76)
	util_flask.size = Vector2(56, 56)
	globe.add_child(util_flask)
	life_lbl = UIKit.rich("", Vector2(260, 0))
	life_lbl.position = Vector2(0, 0)
	_outline(life_lbl, 5)
	life_lbl.add_theme_font_override("normal_font", UIKit.font("cond"))
	life_lbl.add_theme_font_override("bold_font", UIKit.font("cond"))
	life_lbl.custom_minimum_size = Vector2(260, 44)
	globe.add_child(life_lbl)
	es_lbl = UIKit.num("", 18, UIKit.ES)
	es_lbl.position = Vector2(220, 14)
	es_lbl.size = Vector2(140, 24)
	es_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_outline(es_lbl, 4)
	globe.add_child(es_lbl)

	# --- barra de skills (centro inferior)
	skill_bar = Control.new()
	skill_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	skill_bar.offset_left = -420
	skill_bar.offset_right = 420
	skill_bar.offset_top = -112
	skill_bar.offset_bottom = -20
	skill_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	skill_bar.draw.connect(_draw_skills)
	root.add_child(skill_bar)

	# --- debug
	debug_lbl = UIKit.label("", 13, Color(0.7, 1.0, 0.7))
	debug_lbl.position = Vector2(22, 70)
	debug_lbl.visible = false
	root.add_child(debug_lbl)

	input_hint = UIKit.label("", 12, UIKit.TEXT_DIM)
	input_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	input_hint.offset_left = -680
	input_hint.offset_top = -26
	input_hint.offset_right = -18
	input_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	input_hint.modulate.a = 0.75
	root.add_child(input_hint)
	Gamepad.input_device_changed.connect(_update_input_hint)
	_update_input_hint()

	if run.mode == "dummy":
		_build_dummy_panel()
	for c in [level_box, top, stats, globe, skill_bar]:
		UIFx.fade_in(c, 0.5, 0.3)

func _update_input_hint() -> void:
	input_hint.text = ("Analógico mover · %s esquiva · %s vida · %s utilitário · Menu pausa · View/Create guia" % [Gamepad.confirm_label(), Gamepad.shoulder_label(false), Gamepad.shoulder_label(true)]
		if Gamepad.device >= 0 else "WASD mover · Espaço esquiva · Q frasco · E utilitário · Esc pausa · F1 guia · F3 debug · F4 velocidade")
	globe.queue_redraw()

func _outline(l: Control, w: int) -> void:
	l.add_theme_constant_override("outline_size", w)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))

func _stat(parent: Control, cap: String) -> Label:
	var v := UIKit.vbox(-2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c := UIKit.caps(cap, UIKit.TEXT_2, 12)
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_outline(c, 3)
	v.add_child(c)
	var n := UIKit.num("0", 26, Color.WHITE)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_outline(n, 5)
	v.add_child(n)
	parent.add_child(v)
	return n

# ================================================================== desenho
func _draw_vignette() -> void:
	var vs: Vector2 = vignette.size
	var p = run.player
	var low: float = 0.0
	if p.max_life > 1.0:
		var lf: float = p.life / p.max_life
		if lf < 0.35:
			low = (0.35 - lf) / 0.35 * (0.55 + 0.45 * sin(t_acc * 6.0))
	var a: float = maxf(hurt_a, low * 0.5)
	if a <= 0.005:
		return
	var steps := 10
	for i in range(steps):
		var k := float(i) / steps
		var w := vs.x * 0.16 * (1.0 - k)
		var col := Color(0.75, 0.04, 0.06, a * 0.11)
		vignette.draw_rect(Rect2(0, 0, w, vs.y), col)
		vignette.draw_rect(Rect2(vs.x - w, 0, w, vs.y), col)
		vignette.draw_rect(Rect2(0, 0, vs.x, w * 0.6), col)
		vignette.draw_rect(Rect2(0, vs.y - w * 0.6, vs.x, w * 0.6), col)

func _draw_xp() -> void:
	var w: float = xp_bar.size.x
	xp_bar.draw_rect(Rect2(0, 0, w, 6), Color(0.02, 0.03, 0.035, 0.85))
	var fw: float = w * xp_frac
	xp_bar.draw_rect(Rect2(0, 0, fw, 6), XP_COL)
	xp_bar.draw_rect(Rect2(0, 6, fw, 2), Color(XP_COL.r, XP_COL.g, XP_COL.b, 0.25))
	if fw > 4.0:
		xp_bar.draw_circle(Vector2(fw, 3), 5.0, Color(0.8, 1.0, 0.97, 0.6 + 0.4 * sin(t_acc * 5.0)))

func _draw_boss() -> void:
	var r := Rect2(Vector2.ZERO, boss_bar.size)
	boss_bar.draw_rect(r, Color(0.04, 0.02, 0.02, 0.9))
	boss_bar.draw_rect(Rect2(2, 2, (r.size.x - 4) * boss_frac, r.size.y - 4), Color(0.85, 0.14, 0.18))
	boss_bar.draw_rect(Rect2(2, 2, (r.size.x - 4) * boss_frac, 3), Color(1.0, 0.5, 0.45, 0.6))
	boss_bar.draw_rect(r, Color(0.6, 0.3, 0.25), false, 1.0)
	for k in range(1, 4):
		var x := r.size.x * k / 4.0
		boss_bar.draw_line(Vector2(x, 2), Vector2(x, r.size.y - 2), Color(0, 0, 0, 0.5), 1.0)

func _draw_banner_lines() -> void:
	var c: Color = banner_lbl.get_theme_color("font_color")
	var mid: float = banner_box.size.y * 0.5
	var tw: float = font.get_string_size(banner_lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x * 0.5 + 30.0
	var cx: float = banner_box.size.x * 0.5
	var len := 160.0 * clampf((banner_dur - banner_t) * 4.0, 0.0, 1.0)
	banner_box.draw_line(Vector2(cx - tw - len, mid), Vector2(cx - tw, mid), Color(c.r, c.g, c.b, 0.8), 2.0)
	banner_box.draw_line(Vector2(cx + tw, mid), Vector2(cx + tw + len, mid), Color(c.r, c.g, c.b, 0.8), 2.0)

func _draw_globe() -> void:
	# bloco de vida (design): número grande em cima, escudo à direita, barra fina de escudo e barra de vida
	var p = run.player
	var w := 360.0
	var esr := Rect2(0, 46, w, 4)
	globe.draw_rect(esr, Color(0.06, 0.1, 0.16, 0.85))
	if p.max_es > 0.0:
		globe.draw_rect(Rect2(esr.position, Vector2(w * clampf(p.es / p.max_es, 0.0, 1.0), 4)), UIKit.ES)
	var bar := Rect2(0, 56, w, 16)
	globe.draw_rect(bar, Color(0.07, 0.02, 0.03, 0.92))
	globe.draw_rect(Rect2(bar.position, Vector2(w * trail_life, 16)), Color(1.0, 0.92, 0.85, 0.85))
	globe.draw_rect(Rect2(bar.position, Vector2(w * shown_life, 16)), UIKit.LIFE)
	globe.draw_rect(bar, Color(1, 1, 1, 0.16), false, 1.0)
	# frascos (ícone do frasco equipado, líquido no nível das cargas: ui/flask_gauge.gd) + teclas Q / E
	var y := 84.0
	# placas atrás dos frascos (legíveis sobre o chão); borda acende quando há carga / está pronto
	var util_ready: bool = p.util_cd <= 0.0 and not run.sb.has_flag("ks_oasis")
	for fr in [[Vector2(26, 104), UIKit.LIFE, p.flask_charges > 0], [Vector2(132, 104), ES, util_ready or p.util_t > 0.0]]:
		var on: bool = fr[2]
		var cc: Color = fr[1]
		globe.draw_circle(fr[0], 27.0, Color(0.03, 0.035, 0.045, 0.82))
		globe.draw_arc(fr[0], 27.0, 0.0, TAU, 40, Color(cc.r, cc.g, cc.b, 0.85 if on else 0.25), 2.0 if on else 1.0, true)
	var cnt := "%d/%d" % [p.flask_charges, p.flask_max]
	globe.draw_string(font_cond, Vector2(58, y + 14), cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UIKit.LIFE.lightened(0.25) if p.flask_charges > 0 else UIKit.TEXT_DIM)
	_key(Vector2(58, y + 22), Gamepad.shoulder_label(false) if Gamepad.device >= 0 else "Q")
	var oasis: bool = run.sb.has_flag("ks_oasis")
	var ut := ""
	var ucol := UIKit.TEXT_2
	if oasis:
		ut = "—"
		ucol = UIKit.TEXT_DIM
	elif p.util_t > 0.0:
		ut = "%.1fs" % p.util_t
		ucol = Color(1.0, 0.85, 0.35)
	elif p.util_cd > 0.0:
		ut = "%ds" % int(ceil(p.util_cd))
		ucol = UIKit.TEXT_DIM
	else:
		ut = "pronto"
		ucol = ES
	globe.draw_string(font_cond, Vector2(164, y + 14), ut, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ucol)
	_key(Vector2(164, y + 22), Gamepad.shoulder_label(true) if Gamepad.device >= 0 else "E")
	var dx := 228.0
	# esquiva: barra que enche + tecla Espaço
	var df: float = 1.0 - clampf(p.dodge_cd / maxf(0.01, p.dodge_cd_max), 0.0, 1.0)
	var locked: bool = run.sb.has_flag("ks_unwavering")
	globe.draw_rect(Rect2(dx, y + 10, 100, 4), Color(1, 1, 1, 0.12))
	globe.draw_rect(Rect2(dx, y + 10, 100 * df, 4), Color(0.35, 0.35, 0.38) if locked else (Color.WHITE if df >= 1.0 else Color(0.7, 0.7, 0.74)))
	var kr := Rect2(dx + 108, y + 1, 58, 22)
	globe.draw_style_box(UIKit.style(Color(0.1, 0.11, 0.13, 0.9), Color(1, 1, 1, 0.25), 1, 3, 0), kr)
	globe.draw_string(font_cond, kr.position + Vector2(0, 16), Gamepad.confirm_label() if Gamepad.device >= 0 else "Espaço", HORIZONTAL_ALIGNMENT_CENTER, kr.size.x, 14, UIKit.TEXT_2)

const ES := Color("6cb6ff")

func _draw_timeline() -> void:
	var w: float = timeline.size.x
	var y := 7.0
	var span := 720.0
	var t: float = clampf(run.time / span, 0.0, 1.0)
	timeline.draw_line(Vector2(0, y), Vector2(w, y), Color(1, 1, 1, 0.12), 2.0)
	timeline.draw_line(Vector2(0, y), Vector2(w * t, y), Color(1, 1, 1, 0.85), 2.0)
	for ev in [[300.0, UIKit.ACCENT], [600.0, UIKit.LIFE], [720.0, Color("b57bf0")]]:
		var x: float = w * ev[0] / span
		var r := 5.0
		var c := Vector2(x, y)
		timeline.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), ev[1])

func _key(pos: Vector2, k: String) -> void:
	globe.draw_rect(Rect2(pos, Vector2(18, 18)), Color(0.1, 0.11, 0.13, 0.9))
	globe.draw_rect(Rect2(pos, Vector2(18, 18)), Color(1, 1, 1, 0.2), false, 1.0)
	globe.draw_string(font_cond, pos + Vector2(0, 14), k, HORIZONTAL_ALIGNMENT_CENTER, 18, 13, UIKit.TEXT_2)

func _slot_frame(rect: Rect2, border: Color, bw: float) -> void:
	var sb := UIKit.style(Color(0.035, 0.038, 0.047, 0.88), border, int(bw), 8, 0)
	skill_bar.draw_style_box(sb, rect)

## Skills como quadrados com ícone (design): EVO no canto, nível em tracinhos embaixo, borda pelo estado.
func _draw_skills() -> void:
	var slots: Array = run.skills.slots
	var islots: Array = run.skills.items.slots
	var n := slots.size()
	var sz := 80.0
	var gap := 12.0
	var total := (n + islots.size()) * (sz + gap) - gap
	var x0 := (skill_bar.size.x - total) * 0.5
	for i in range(n):
		var s: Dictionary = slots[i]
		var g: Dictionary = DB.GEMS[s.gem]
		var col: Color = DB.ATTR_COLORS[g.attr]
		var rect := Rect2(x0 + i * (sz + gap), 4, sz, sz)
		var evolved: bool = s.evolved != ""
		var recipe: String = run.skills.recipe_for(s)
		var lv := int(s.level)
		var ready: bool = recipe != "" and lv >= DB.GEM_MAX_LEVEL
		var border: Color = EVO_COL if evolved else (UIKit.ACCENT if ready else Color(1, 1, 1, 0.16))
		skill_bar.draw_style_box(UIKit.style(Color(0.04, 0.045, 0.055, 0.88), border, 2 if (evolved or ready) else 1, 2, 0), rect)
		var c: Dictionary = s.c
		if not c.is_empty() and float(c.cd) > 0.6:
			var f: float = clampf(float(s.cd) / float(c.cd), 0.0, 1.0)
			skill_bar.draw_rect(Rect2(rect.position.x + 2, rect.position.y + 2, rect.size.x - 4, (rect.size.y - 4) * f), Color(0, 0, 0, 0.45))
		var tex: Texture2D = Visuals.gem_icon(str(s.gem))
		if tex != null:
			skill_bar.draw_texture_rect(tex, Rect2(rect.position + Vector2(18, 12), Vector2(44, 44)), false)
		else:
			skill_bar.draw_string(font_cond, rect.position + Vector2(0, 44), str(g.name).substr(0, 2), HORIZONTAL_ALIGNMENT_CENTER, sz, 24, col)
		if evolved:
			skill_bar.draw_string(font_cond, rect.position + Vector2(sz - 30, 18), "EVO", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, EVO_COL)
		else:
			# nível em tracinhos (8), cor do atributo
			var dw := 6.0
			var x := rect.position.x + (sz - DB.GEM_MAX_LEVEL * (dw + 2.0)) * 0.5
			for k in range(DB.GEM_MAX_LEVEL):
				skill_bar.draw_rect(Rect2(x + k * (dw + 2.0), rect.end.y - 12.0, dw, 3.0), (UIKit.ACCENT if ready else col) if k < lv else Color(1, 1, 1, 0.12))
	# Habilidades de Item (GDD §9.8): borda dourada, carga do gatilho embaixo
	for k in range(islots.size()):
		var si: Dictionary = islots[k]
		var gold: Color = DB.RARITY_COLORS[3]
		var rect_i := Rect2(x0 + (n + k) * (sz + gap), 4, sz, sz)
		skill_bar.draw_style_box(UIKit.style(Color(0.06, 0.05, 0.03, 0.9), gold, 2, 2, 0), rect_i)
		var tex_i: Texture2D = null
		for e in GameState.skill_items():
			if Items.item_skill_of(e[1]) == str(si.item_skill):
				tex_i = Visuals.item_icon_for(e[1])
		if tex_i != null:
			skill_bar.draw_texture_rect(tex_i, Rect2(rect_i.position + Vector2(18, 10), Vector2(44, 44)), false)
		skill_bar.draw_rect(Rect2(rect_i.position.x + 8, rect_i.end.y - 12.0, (sz - 16) * clampf(float(si.charge), 0.0, 1.0), 3.0), gold)
		var lv_i := int(run.skills.eff_level(si))
		if lv_i >= 8:
			skill_bar.draw_string(font_cond, rect_i.position + Vector2(sz - 30, 18), "MÁX", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, gold)
		skill_bar.draw_string(font_cond, rect_i.position + Vector2(0, rect_i.size.y + 14), run.skills.items.status_text(si), HORIZONTAL_ALIGNMENT_CENTER, sz, 11, Color(0.85, 0.75, 0.5))

## Nível dos frascos: vida = cargas/máximo (+ a próxima carga recarregando por abates, em fantasma),
## com marcas entre as cargas; utilitário = recarga (enche) e duração (esvazia brilhando).
func _update_flasks(p) -> void:
	var mx := maxi(1, int(p.flask_max))
	var f := float(p.flask_charges) / mx
	var part := f
	if p.flask_charges < p.flask_max and not run.effects.has("no_flask"):
		part = (float(p.flask_charges) + float(p.flask_kill_acc) / float(p.KILLS_PER_CHARGE)) / mx
	life_flask.set_level(f, part, mx, 0.6 if p.heal_pool > 0.0 else 0.0, 0.0 if p.flask_charges > 0 else 0.35)
	if run.sb.has_flag("ks_oasis"):
		util_flask.set_level(0.0, 0.0, 0, 0.0, 1.0)
	elif p.util_t > 0.0:
		util_flask.set_level(p.util_t / maxf(0.01, p.util_duration), -1.0, 0, 1.0, 0.0)
	else:
		var uf: float = 1.0 - clampf(p.util_cd / p.UTIL_CD, 0.0, 1.0)
		util_flask.set_level(uf, -1.0, 0, 0.0, 0.0 if uf >= 1.0 else 0.25)

func update(delta: float) -> void:
	t_acc += delta
	var p = run.player
	var need: float = DB.run_xp_needed(run.level)
	xp_frac = lerpf(xp_frac, clampf(run.xp / maxf(1.0, need), 0.0, 1.0), clampf(delta * 10.0, 0.0, 1.0))
	if run.level != last_level:
		if run.level > last_level:
			xp_frac = 0.0
			UIFx.pop(level_lbl, 1.5, 0.45)
			UIFx.flash(level_lbl, Color(0.6, 2.0, 1.9), 0.6)
		last_level = run.level
	level_lbl.text = str(run.level)
	timer_lbl.text = UIKit.fmt_time(run.time)
	if run.mode == "map":
		next_lbl.text = run.director.next_label().to_upper()
		var ba: bool = run.director.boss_alive()
		if ba and not boss_box.visible:
			UIFx.stamp(boss_lbl, 1.4, 0.4)
		boss_box.visible = ba
		if ba:
			boss_lbl.text = str(run.director.boss.name)
			boss_frac = lerpf(boss_frac, float(run.director.boss_hp_frac()), clampf(delta * 8.0, 0.0, 1.0))
			boss_bar.queue_redraw()
	if run.kills != last_kills:
		if run.kills / 100 != last_kills / 100:
			UIFx.pop(kills_lbl, 1.2, 0.25)
		last_kills = run.kills
	kills_lbl.text = UIKit.fmt_int(run.kills)
	alive_lbl.text = UIKit.fmt_int(run.horde.AliveCount())
	# vida: barra persegue o valor real; o rastro branco desce devagar (mostra quanto doeu)
	var lf: float = clampf(p.life / maxf(1.0, p.max_life), 0.0, 1.0)
	shown_life = lerpf(shown_life, lf, clampf(delta * 18.0, 0.0, 1.0))
	if lf > trail_life:
		trail_life = lf
	else:
		trail_life = maxf(lf, trail_life - delta * 0.35)
	life_lbl.text = "[font_size=34][b]%d[/b][/font_size][color=%s][font_size=18] / %d[/font_size][/color]" % [int(ceil(p.life)), UIKit.hex(UIKit.TEXT_2), int(p.max_life)]
	es_lbl.text = ("+%d escudo" % int(p.es)) if p.max_es > 0.0 else ""
	_update_flasks(p)
	timeline.queue_redraw()
	globe.queue_redraw()
	skill_bar.queue_redraw()
	xp_bar.queue_redraw()
	if hurt_a > 0.0:
		hurt_a = maxf(0.0, hurt_a - delta * 2.2)
	vignette.queue_redraw()

	if banner_t > 0.0:
		banner_t -= delta
		banner_box.modulate.a = clampf(banner_t / 0.45, 0.0, 1.0)
		banner_box.queue_redraw()
		if banner_t <= 0.0:
			banner_box.visible = false
	for i in range(toasts.size() - 1, -1, -1):
		toasts[i][1] -= delta
		var l: Control = toasts[i][0]
		if toasts[i][1] < 0.5:
			l.modulate.a = clampf(toasts[i][1] / 0.5, 0.0, 1.0)
		if toasts[i][1] <= 0.0:
			l.queue_free()
			toasts.remove_at(i)
	debug_lbl.visible = debug_on
	if debug_on:
		fps_acc += delta
		if fps_acc > 0.2:
			fps_acc = 0.0
			debug_lbl.text = "FPS %d\nvivos %d\nprojéteis %d\ncoletáveis %d\nsim %.2f ms\ndraw calls %d\nvelocidade ×%.0f\nvida inimigos ×%.2f\ndano inimigos ×%.2f" % [
				Engine.get_frames_per_second(), run.horde.AliveCount(), run.horde.ProjCount(), run.horde.PickupCount(),
				run.horde.GetLastStepMs(), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
				Engine.time_scale, run.director.hp_mul, run.director.dmg_mul]
	if dummy_lbl != null:
		var el: float = maxf(0.5, run.time - run.dummy_t0)
		var lines: Array = []
		var total := 0.0
		for s in run.skills.slots:
			var d: float = run.horde.GetSkillDamage(s.idx)
			total += d
			lines.append("%s: %s DPS" % [run.skills.skill_name(s), _num(d / el)])
		lines.append("TOTAL: %s DPS  (%.0f s)" % [_num(total / el), el])
		dummy_lbl.text = "\n".join(lines)

func _num(v: float) -> String:
	if v >= 10000.0:
		return "%.1fk" % (v / 1000.0)
	return str(int(round(v)))

func banner(text: String, color: Color, dur: float = 2.2) -> void:
	banner_lbl.text = text
	banner_lbl.add_theme_color_override("font_color", color)
	banner_box.modulate.a = 1.0
	banner_box.visible = true
	banner_t = dur
	banner_dur = dur
	UIFx.stamp(banner_lbl, 1.35, 0.4)
	Juice.play("stamp", 1.3)

func toast(text: String, color: Color) -> void:
	if toasts.size() >= 7:
		(toasts[0][0] as Node).queue_free()
		toasts.remove_at(0)
	var p := PanelContainer.new()
	var sb := UIKit.style_pad(Color(0.03, 0.035, 0.045, 0.82), Color(color.r, color.g, color.b, 0.0), 0, 6, 12, 5)
	sb.border_width_left = 3
	sb.border_color = color
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_END
	var l := UIKit.label(text, 15, color)
	# textos longos (dicas da run guiada) quebram linha dentro da coluna de avisos
	if l.get_minimum_size().x > 350.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 350.0
	p.add_child(l)
	toast_box.add_child(p)
	toasts.append([p, 3.6 + clampf(text.length() / 40.0, 0.0, 4.0)])
	UIFx.rise_in(p, 0.0, 0.0, 0.25)

func damage_flash() -> void:
	hurt_a = 0.85

# ================================================================== modais
func _open_modal(kind: String, title: String, title_color: Color, width: float, caps_line: String = "", title_size: int = 48) -> VBoxContainer:
	close_modal()
	modal_kind = kind
	modal_root = Control.new()
	modal_root.add_to_group(Gamepad.OVERLAY_GROUP)
	modal_root.set_meta("gamepad_guide", true)
	modal_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(modal_root)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.012, 0.016, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_root.add_child(dim)
	UIFx.fade_in(dim, 0.18)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_root.add_child(center)
	var v := UIKit.vbox(14)
	v.custom_minimum_size.x = width
	center.add_child(v)
	if caps_line != "":
		var c := UIKit.caps(caps_line, title_color, 15)
		c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(c)
		UIFx.rise_in(c, 0.0)
	var t := UIKit.title(title, title_size, title_color if caps_line == "" else Color.WHITE)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outline(t, 6)
	v.add_child(t)
	UIFx.stamp(t, 1.4, 0.38)
	return v

## Janela com fundo de painel (pausa, portal, fim de run).
func _panel_modal(kind: String, title: String, title_color: Color, width: float, caps_line: String = "") -> VBoxContainer:
	var outer := _open_modal(kind, title, title_color, width, caps_line)
	var card := UIKit.card(Color(0.05, 0.055, 0.07, 0.96), UIKit.BORDER_STRONG, 22)
	outer.add_child(card)
	var v := UIKit.vbox(12)
	card.add_child(v)
	UIFx.rise_in(card, 0.08, 18.0)
	return v

func close_modal() -> void:
	if modal_root != null and is_instance_valid(modal_root):
		var m := modal_root
		m.remove_from_group(Gamepad.OVERLAY_GROUP)
		if UIFx.motion_on() and m.is_inside_tree():
			m.mouse_filter = Control.MOUSE_FILTER_IGNORE
			for c in m.get_children():
				if c is Control:
					(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
			var tw := m.create_tween()
			tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			tw.tween_property(m, "modulate:a", 0.0, 0.14)
			tw.tween_callback(m.queue_free)
		else:
			m.queue_free()
	modal_root = null
	modal_kind = ""
	modal_cards = []

const KIND_NAMES := {"gem": "Gema", "new": "Nova skill", "frag": "Suporte", "boon": "Boon", "use": "Consumível", "altar": "Altar", "item": "Item"}

## Carta (design: board "Level-up"): rótulo do tipo na cor da carta, tecla no canto, losango com o ícone,
## título em Cinzel, subtítulo, linha, efeito em destaque.
func _card_panel(card: Dictionary, index: int, total: int, on_pick: Callable, with_banish: bool) -> Control:
	var col: Color = card.color
	var tag: String = str(card.tag)
	var kind := tag
	var sub := ""
	if tag.contains(" · "):
		kind = tag.get_slice(" · ", 0)
		sub = tag.get_slice(" · ", 1).replace("Nv ", "Nível ")
	elif tag.contains(" → "):
		kind = tag.get_slice(" → ", 0)
		sub = "Em " + tag.get_slice(" → ", 1)
	var b := Button.new()
	b.set_meta("no_juice", true)
	b.custom_minimum_size = Vector2(320, 452)
	b.focus_mode = Control.FOCUS_ALL
	# carta que mexe na receita de evolução: moldura dourada (dica de receita)
	var recipe_card: bool = card.get("recipe", false) or str(card.get("desc", "")).contains("receita montada")
	var base := UIKit.style_card(UIKit.PANEL, Color(0.95, 0.8, 0.35, 0.85) if recipe_card else UIKit.BORDER, 4, 0, 14)
	if recipe_card:
		base.border_width_left = 2
		base.border_width_right = 2
		base.border_width_top = 2
		base.border_width_bottom = 2
		base.shadow_color = Color(0.95, 0.75, 0.3, 0.25)
		base.shadow_size = 18
	b.add_theme_stylebox_override("normal", base)
	var hov := UIKit.style_card(UIKit.PANEL_LIGHT, col, 4, 0, 26)
	hov.shadow_color = Color(col.r, col.g, col.b, 0.22)
	b.add_theme_stylebox_override("hover", hov)
	b.add_theme_stylebox_override("pressed", hov)
	var v := UIKit.vbox(12)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 24
	v.offset_right = -24
	v.offset_top = 22
	v.offset_bottom = -22
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var head := UIKit.hbox(8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	var kl := UIKit.caps(kind, col, 13)
	kl.custom_minimum_size.x = 200
	kl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(kl)
	head.add_child(UIKit.spacer())
	var kp := PanelContainer.new()
	kp.add_theme_stylebox_override("panel", UIKit.style_pad(Color(0, 0, 0, 0), UIKit.BORDER_STRONG, 1, 2, 7, 1))
	kp.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	kp.add_child(UIKit.num(str(index + 1), 14, UIKit.TEXT))
	head.add_child(kp)
	# losango duplo com o ícone (gema do criador de personagens ou um glifo)
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(0, 128)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex: Texture2D = null
	if card.has("gem"):
		tex = Visuals.gem_icon(str(card.gem))
	elif card.get("kind", "") == "gem" and card.has("slot"):
		for s2 in run.skills.slots:
			if s2.idx == card.slot:
				tex = Visuals.gem_icon(str(s2.gem))
	elif card.has("support"):
		tex = Visuals.support_icon(str(card.support))
	# boons, boons do altar e consumíveis: ícones de interface (brancos, pintados na cor da carta)
	var ui_tex: Texture2D = null
	if card.has("boon"):
		ui_tex = UIIcons.get_icon("boon", str(card.boon))
	elif card.has("altar"):
		ui_tex = UIIcons.get_icon("boon", str(card.altar))
	elif card.has("use"):
		ui_tex = UIIcons.get_icon("use", str(card.use))
	var t0 := t_acc
	icon.draw.connect(func():
		var c := Vector2(icon.size.x * 0.5, 64)
		var rot := (t_acc - t0) * 0.35
		var R := 58.0
		var outer := PackedVector2Array()
		for k in range(5):
			outer.append(c + Vector2.from_angle(rot + PI * 0.25 + k * PI * 0.5) * R)
		icon.draw_polyline(outer, Color(1, 1, 1, 0.14), 1.0, true)
		var r := 44.0
		var dia := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)])
		icon.draw_colored_polygon(dia, Color(0.03, 0.035, 0.045, 0.75))
		dia.append(dia[0])
		icon.draw_polyline(dia, col, 2.0, true)
		if tex != null:
			icon.draw_texture_rect(tex, Rect2(c - Vector2(24, 24), Vector2(48, 48)), false)
		elif ui_tex != null:
			icon.draw_texture_rect(ui_tex, Rect2(c - Vector2(25, 25), Vector2(50, 50)), false, col.lightened(0.35))
		else:
			icon.draw_circle(c, 7.0, col))
	v.add_child(icon)
	var spin := icon.create_tween()
	spin.set_loops()
	spin.tween_callback(icon.queue_redraw).set_delay(0.03)
	var title := UIKit.title(str(card.title), 25, UIKit.TEXT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(title)
	if sub != "":
		v.add_child(UIKit.label(sub, 15, UIKit.TEXT_2))
	v.add_child(UIKit.hair())
	var desc := UIKit.label(str(card.desc), 16, UIKit.TEXT)
	desc.add_theme_font_override("font", UIKit.font("body_bold"))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(desc)
	for c2 in [kl, title, desc]:
		c2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.pressed.connect(func():
		if banish_mode and with_banish:
			banish_mode = false
			Juice.play("back")
			run.banish_card(card)
			return
		Juice.play("confirm")
		UIFx.pop(b, 1.08, 0.2)
		on_pick.call(card))
	b.mouse_entered.connect(func(): Juice.play("hover", 1.2))
	UIFx.hover_lift(b, 1.04)
	UIFx.deal(b, index, total)
	get_tree().create_timer(0.08 + index * 0.09, true, false, true).timeout.connect(func(): Juice.play("deal", 0.9 + index * 0.08))
	return b

var banish_mode := false

func show_levelup(cards: Array) -> void:
	banish_mode = false
	var v := _open_modal("cards", "NÍVEL %d" % run.level, XP_COL, 1100, "Subiu de nível", 72)
	var line := ColorRect.new()
	line.color = XP_COL
	line.custom_minimum_size = Vector2(220, 2)
	line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(line)
	var gap := Control.new()
	gap.custom_minimum_size.y = 50
	v.add_child(gap)
	Juice.play("level")
	modal_cards = cards
	var h := UIKit.hbox(28)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	for i in range(cards.size()):
		h.add_child(_card_panel(cards[i], i, cards.size(), run.choose_card, true))
	var gap2 := Control.new()
	gap2.custom_minimum_size.y = 60
	v.add_child(gap2)
	var foot := UIKit.hbox(12)
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(foot)
	var rr := _foot_button("REROLL", run.rerolls, run.reroll_cards)
	rr.disabled = run.rerolls <= 0
	rr.set_meta("sfx", "whoosh")
	foot.add_child(rr)
	var bn := _foot_button("BANIR", run.banishes, Callable())
	bn.disabled = run.banishes <= 0
	bn.tooltip_text = "Clique em Banir e depois numa carta: ela não aparece mais nesta run."
	bn.toggle_mode = true
	bn.toggled.connect(func(on: bool): banish_mode = on)
	foot.add_child(bn)
	var sk := UIKit.button_quiet("PULAR · +25% XP", run.skip_cards)
	sk.add_theme_font_override("font", UIKit.font("caps"))
	sk.add_theme_font_size_override("font_size", 17)
	sk.tooltip_text = "Pula a escolha: +25% XP e 5 Fragmentos."
	foot.add_child(sk)
	UIFx.rise_in(foot, 0.45)
	# seu build (canto inferior esquerdo)
	var build := UIKit.vbox(6)
	build.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	build.offset_left = 28
	build.offset_top = -78
	build.offset_right = 700
	modal_root.add_child(build)
	build.add_child(UIKit.caps("Seu build", UIKit.TEXT_DIM, 12))
	var chips := UIKit.hbox(8)
	build.add_child(chips)
	for s in run.skills.slots:
		var evo: bool = s.evolved != ""
		chips.add_child(UIKit.chip(("%s · EVO" % run.skills.skill_name(s)) if evo else ("%s %d" % [run.skills.skill_name(s), int(s.level)]),
			EVO_COL if evo else (UIKit.ACCENT if run.skills.recipe_for(s) != "" else UIKit.TEXT_2)))
	UIFx.rise_in(build, 0.55)

## Botão do rodapé do level-up: rótulo em caixa-alta + contador em brasa (design).
func _foot_button(label: String, n: int, cb: Callable) -> Button:
	var b := UIKit.button("%s   %d" % [label, n], cb)
	b.add_theme_font_override("font", UIKit.font("caps"))
	b.add_theme_font_size_override("font_size", 17)
	b.custom_minimum_size = Vector2(120, 44)
	b.add_theme_stylebox_override("normal", UIKit.style_pad(UIKit.PANEL_LIGHT, UIKit.BORDER_STRONG, 1, 2, 20, 8))
	b.add_theme_stylebox_override("pressed", UIKit.style_pad(UIKit.PANEL_3, UIKit.ACCENT, 1, 2, 20, 8))
	return b

func show_altar(cards: Array) -> void:
	var v := _open_modal("altar", "ALTAR", UIKit.ACCENT, 1000, "Escolha um Boon grande")
	Juice.play("open")
	modal_cards = cards
	var h := UIKit.hbox(18)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	for i in range(cards.size()):
		h.add_child(_card_panel(cards[i], i, cards.size(), run.choose_altar, false))

## Relíquia (design: board "Relíquia: evolução"): fundo roxo com raios, nome enorme com brilho, linha,
## descrição e três blocos (gema, suportes absorvidos, sockets liberados).
func show_relic(evo_id: String) -> void:
	var e: Dictionary = DB.EVOLUTIONS[evo_id]
	close_modal()
	modal_kind = "relic"
	modal_root = Control.new()
	modal_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(modal_root)
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.03, 0.07, 0.94)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_root.add_child(dim)
	UIFx.fade_in(dim, 0.25)
	var rays := Control.new()
	rays.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t0 := t_acc
	rays.draw.connect(func():
		var c := rays.size * Vector2(0.5, 0.46)
		var rot := (t_acc - t0) * 0.12
		var grow := clampf((t_acc - t0) * 2.0, 0.0, 1.0)
		for k in range(16):
			var a := rot + k * TAU / 16.0
			var p1 := c + Vector2.from_angle(a - 0.07) * 1100.0 * grow
			var p2 := c + Vector2.from_angle(a + 0.07) * 1100.0 * grow
			rays.draw_colored_polygon(PackedVector2Array([c, p1, p2]), Color(0.6, 0.45, 0.95, 0.035))
		for i in range(6):
			rays.draw_circle(c, (60.0 + i * 50.0) * grow, Color(0.6, 0.4, 1.0, 0.025)))
	modal_root.add_child(rays)
	var tw := rays.create_tween()
	tw.set_loops()
	tw.tween_callback(rays.queue_redraw).set_delay(0.016)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_root.add_child(center)
	var v := UIKit.vbox(14)
	v.custom_minimum_size.x = 1100
	center.add_child(v)
	var cap := UIKit.caps("Evolução", EVO_COL, 16)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(cap)
	UIFx.rise_in(cap, 0.2)
	var name_l := UIKit.title(str(e.name).to_upper(), 84, Color.WHITE)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.add_theme_constant_override("outline_size", 22)
	name_l.add_theme_color_override("font_outline_color", Color(0.6, 0.42, 1.0, 0.16))
	v.add_child(name_l)
	UIFx.stamp(name_l, 1.8, 0.5, 0.35)
	get_tree().create_timer(0.35, true, false, true).timeout.connect(func():
		Juice.play("stamp")
		Juice.play("level", 1.2))
	var line := ColorRect.new()
	line.color = EVO_COL
	line.custom_minimum_size = Vector2(360, 2)
	line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(line)
	var desc := UIKit.label(str(e.desc), 20, UIKit.TEXT)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(desc)
	UIFx.rise_in(desc, 0.7)
	var tiles := UIKit.hbox(14)
	tiles.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(tiles)
	var sup_names: Array = []
	for sid in e.supports:
		sup_names.append(DB.SUPPORTS[sid].name)
	for i in range(3):
		var td: Array = [["Gema", DB.GEMS[e.gem].name, UIKit.GOOD], ["Suportes absorvidos", " + ".join(sup_names), UIKit.GOOD], ["Sockets liberados", "2", UIKit.ACCENT]][i]
		var tp := PanelContainer.new()
		tp.add_theme_stylebox_override("panel", UIKit.style(Color(0.05, 0.05, 0.07, 0.9), UIKit.BORDER_STRONG, 1, 2, 18))
		tp.custom_minimum_size = Vector2(210 if i != 1 else 360, 82)
		var tv := UIKit.vbox(4)
		tp.add_child(tv)
		tv.add_child(UIKit.caps(td[0], UIKit.TEXT_DIM, 12))
		tv.add_child(UIKit.num(td[1], 24, td[2]))
		tiles.add_child(tp)
		UIFx.rise_in(tp, 0.85 + i * 0.08)
	var note := UIKit.label("Os dois suportes foram absorvidos. Receita registrada no Codex.", 15, UIKit.TEXT_2)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(note)
	var gap := Control.new()
	gap.custom_minimum_size.y = 70
	v.add_child(gap)
	var btn := UIKit.button_primary("CONTINUAR", run.close_modal, 240)
	btn.add_theme_font_override("font", UIKit.font("caps"))
	btn.add_theme_font_size_override("font_size", 17)
	btn.custom_minimum_size.y = 44
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.set_meta("sfx", "confirm")
	v.add_child(btn)
	UIFx.rise_in(btn, 1.1)

func show_portal() -> void:
	var v := _panel_modal("portal", "PORTAL DE SAÍDA", UIKit.SOUL, 640)
	Juice.play("open")
	var info := UIKit.label("Sair agora sela todo o loot coletado." if not run.prolonged else
		"Você está no Prolongamento (Maldição +%d%%). Sair sela todo o loot." % int(round(run.prolong_minutes() * 10.0)), 17, UIKit.TEXT)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(info)
	var leave := UIKit.button_primary("Sair pelo portal", func(): run.finish(false))
	leave.set_meta("sfx", "confirm")
	v.add_child(leave)
	if not run.prolonged:
		var b := UIKit.button("Descer mais fundo (Prolongamento)", run.start_prolong)
		b.tooltip_text = "A Maldição sobe ~10%/min: inimigos mais fortes e rápidos, mais loot e raridade.\nO loot coletado no Prolongamento é NÃO SELADO: se morrer, perde só ele."
		v.add_child(b)
	var back := UIKit.button_quiet("Voltar à arena", run.close_modal)
	back.set_meta("sfx", "back")
	v.add_child(back)
	UIFx.stagger(v, 0.05, 0.1)

func toggle_pause() -> void:
	if run.paused:
		run.paused = false
		close_modal()
		Juice.play("back")
		return
	if run.modal:
		return
	run.paused = true
	Juice.play("open")
	var v := _panel_modal("pause", "PAUSA", Color.WHITE, 820)
	v.add_child(UIKit.caps("Skills"))
	for s in run.skills.slots:
		var row := UIKit.hbox(10)
		var g: Dictionary = DB.GEMS[s.gem]
		var name_l := UIKit.label(run.skills.skill_name(s), 16, DB.ATTR_COLORS[g.attr])
		name_l.custom_minimum_size.x = 200
		row.add_child(name_l)
		var d := UIKit.label(run.skills.describe(s), 13, UIKit.TEXT_2)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(d)
		row.add_child(UIKit.num(_num(run.horde.GetSkillDamage(s.idx)), 18, UIKit.ACCENT))
		v.add_child(row)
	v.add_child(UIKit.hair())
	v.add_child(UIKit.caps("Boons"))
	var boons := HFlowContainer.new()
	boons.add_theme_constant_override("h_separation", 6)
	boons.add_theme_constant_override("v_separation", 6)
	v.add_child(boons)
	for b in run.boons:
		boons.add_child(UIKit.chip("%s %d" % [DB.BOONS[b].name, int(run.boons[b])], UIKit.TEXT_2))
	for a in run.altar_taken:
		boons.add_child(UIKit.chip("★ " + str(DB.ALTAR_BOONS[a].name), UIKit.ACCENT, true))
	if boons.get_child_count() == 0:
		boons.add_child(UIKit.label("—", 14, UIKit.TEXT_DIM))
	v.add_child(UIKit.hair())
	var p = run.player
	var st := UIKit.hbox(26)
	v.add_child(st)
	for kv in [["Vida", "%d/%d" % [int(p.life), int(p.max_life)]], ["Escudo", str(int(p.max_es))], ["Armadura", str(int(p.armor))], ["Esquiva", "%d%%" % int(p.evasion)],
			["Res F/G/R/C", "%d/%d/%d/%d" % [int(p.res[1]), int(p.res[2]), int(p.res[3]), int(p.res[4])]], ["Bolsa", "%d itens" % run.bag_items.size()]]:
		var c := UIKit.vbox(0)
		c.add_child(UIKit.caps(kv[0], UIKit.TEXT_DIM, 12))
		c.add_child(UIKit.num(kv[1], 20))
		st.add_child(c)
	var btns := UIKit.hbox(8)
	v.add_child(btns)
	var cont := UIKit.button_primary("Continuar  (Esc)", toggle_pause)
	btns.add_child(cont)
	btns.add_child(UIKit.button("Opções", _open_options))
	btns.add_child(UIKit.button("Guia (F1)", toggle_guide))
	btns.add_child(UIKit.spacer())
	if run.mode == "dummy":
		btns.add_child(UIKit.button_quiet("Voltar ao Hub", func(): run.leave({"mode": "dummy"})))
	else:
		var ab := UIKit.button_quiet("Abandonar run", func():
			run.paused = false
			close_modal()
			run.abandon())
		ab.tooltip_text = "Conta como morte: o loot não selado é perdido."
		ab.add_theme_color_override("font_color", UIKit.BAD)
		btns.add_child(ab)

func _open_options() -> void:
	var o := Control.new()
	o.set_script(load("res://ui/options.gd"))
	root.add_child(o)
	o.closed.connect(func():
		run.shake_scale = float(Juice.setting("screen_shake")))

## Fim da run (design: um só "Fim da run"): aqui só o carimbo do resultado; os números, o dano e o loot
## ficam na tela de resultados do hub (hub/loot_screen.gd). Segue sozinho depois de 2,4 s.
func show_end(result: Dictionary) -> void:
	var victory: bool = result.victory
	var title := "VITÓRIA" if victory else ("VOCÊ MORREU" if result.died else "RUN ENCERRADA")
	var col: Color = UIKit.ACCENT if victory else (UIKit.LIFE if result.died else UIKit.SOUL)
	var sub := "%s · Tier %d · %s" % [result.biome, int(result.tier), "Chefe derrotado" if result.boss_killed else "Chefe não derrotado"]
	var v := _open_modal("end", title, col, 900, sub, 96)
	var t: Label = v.get_child(1)
	t.add_theme_color_override("font_color", col)
	Juice.play("stamp", 0.8 if not victory else 1.0)
	if victory:
		get_tree().create_timer(0.3, true, false, true).timeout.connect(func(): Juice.play("level"))
	var go := UIKit.button_quiet("CONTINUAR", func(): run.leave(result))
	go.add_theme_font_override("font", UIKit.font("caps"))
	go.add_theme_font_size_override("font_size", 17)
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(go)
	UIFx.rise_in(go, 0.8)
	var left := [false]
	get_tree().create_timer(2.4, true, false, true).timeout.connect(func():
		if not left[0] and modal_kind == "end" and is_instance_valid(go):
			left[0] = true
			run.leave(result))
	go.pressed.connect(func(): left[0] = true)

func toggle_guide() -> void:
	if guide != null and is_instance_valid(guide):
		guide.queue_free()
		guide = null
		return
	if not ResourceLoader.exists("res://ui/guide.gd"):
		return
	guide = load("res://ui/guide.gd").build_overlay(toggle_guide)
	root.add_child(guide)
	UIFx.fade_in(guide, 0.2)

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if guide != null and is_instance_valid(guide):
		return
	if modal_kind == "cards" or modal_kind == "altar":
		var idx: int = event.keycode - KEY_1
		if idx >= 0 and idx < modal_cards.size():
			var card: Dictionary = modal_cards[idx]
			get_viewport().set_input_as_handled()
			Juice.play("confirm")
			if modal_kind == "cards":
				run.choose_card(card)
			else:
				run.choose_altar(card)

# ================================================================== boneco de treino
func _build_dummy_panel() -> void:
	var p := UIKit.card(Color(0.05, 0.055, 0.07, 0.92), UIKit.BORDER_STRONG, 16)
	dummy_panel = p
	p.set_meta("gamepad_training", true)
	p.set_meta("gamepad_back", func(): dummy_navigation = false)
	p.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	p.offset_left = -350
	p.offset_top = 90
	p.offset_right = -22
	root.add_child(p)
	var v := UIKit.vbox(6)
	p.add_child(v)
	v.add_child(UIKit.caps("Boneco de treino", UIKit.ACCENT, 15))
	v.add_child(UIKit.label("R3 / F2 · Controles do boneco", 12, UIKit.TEXT_DIM))
	dummy_lbl = UIKit.label("", 14, UIKit.TEXT)
	v.add_child(dummy_lbl)
	v.add_child(UIKit.button("Zerar medidor", run.dummy_reset))
	v.add_child(UIKit.button("+40 Enxame", run.dummy_spawn.bind("swarm", 40)))
	v.add_child(UIKit.button("+4 Brutamontes", run.dummy_spawn.bind("brute", 4)))
	v.add_child(UIKit.button("+1 Raro", run.dummy_spawn.bind("rare", 1)))
	v.add_child(UIKit.button_primary("Voltar ao Hub", func(): run.leave({"mode": "dummy"})))
