extends Control
## Opções do personagem (board "Opções do personagem"), passo 2 da seleção: prévia 3D do modelo num
## pedestal (gira sozinha e dá para arrastar), nome, cores do manto e dos detalhes, silhueta e a gema
## inicial. "Começar jornada" grava tudo (GameState.create_char) e segue para o hub.

signal confirmed(class_id: String)
signal back

const GEM_TAGS := {"projectile": "Projétil", "spell": "Magia", "attack": "Ataque", "melee": "Corpo a corpo",
	"area": "Área", "phys": "Físico", "fire": "Fogo", "cold": "Gelo", "lightning": "Raio", "chaos": "Caos",
	"orbital": "Orbital", "zone": "Zona", "trap": "Armadilha", "chain": "Corrente", "nova": "Nova",
	"minion": "Lacaio", "totem": "Totem"}

var cid := "vanguarda"
var name_text := ""
var look := {"robe": 0, "trim": 0, "build": 1}
var gem := ""

var vp: SubViewport
var cam: Camera3D
var rim: DirectionalLight3D
var actor: Visuals.Actor
var stage: SubViewportContainer
var pedestal: Control
var yaw := 0.0
var dragging := false
var t := 0.0
var glow: TextureRect
var head_caps: Label
var head_name: Label
var tabs: HBoxContainer
var name_edit: LineEdit
var robe_row: HBoxContainer
var trim_row: HBoxContainer
var build_row: HBoxContainer
var gem_grid: GridContainer
var gem_hint: Label
var summary: HBoxContainer
var busy := false
## Quadro do design (1600×900) centralizado: a tela lógica nunca é menor que isso (stretch "expand"),
## então o layout cabe em qualquer proporção e não se espalha em monitores ultralargos.
var frame: Control

func _ready() -> void:
	add_to_group(Gamepad.OVERLAY_GROUP)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color("0b0c0f")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	frame = Control.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	frame.offset_left = -800
	frame.offset_right = 800
	frame.offset_top = -450
	frame.offset_bottom = 450
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	glow = TextureRect.new()
	glow.texture = ClassSelectScreen._radial_tex()
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.position = Vector2(-120, 60)
	glow.size = Vector2(1060, 900)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(glow)
	_build_top()
	_build_preview()
	_build_options()
	_build_footer()
	_load_class(cid, false)
	if UIFx.motion_on():
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.3)

## Carrega o personagem da classe (nome, aparência e gema já salvos).
func _load_class(new_cid: String, animate: bool) -> void:
	cid = new_cid
	var chr: Dictionary = GameState.data.chars[cid]
	name_text = str(chr.get("name", ""))
	if name_text == "":
		name_text = _random_name("")
	var lk = chr.get("look", {})
	look = {"robe": int(lk.get("robe", 0)), "trim": int(lk.get("trim", 0)), "build": int(lk.get("build", 1))}
	gem = GameState.start_gem_of(cid)
	name_edit.text = name_text
	_rebuild_actor()
	_refresh(animate)

func _random_name(avoid: String) -> String:
	var pool: Array = DB.HERO_NAMES.filter(func(n): return n != avoid)
	return pool[randi() % pool.size()]

# ---------------------------------------------------------------- prévia 3D
func _build_preview() -> void:
	var box := Control.new()
	box.position = Vector2(56, 110)
	box.size = Vector2(700, 730)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(box)
	head_caps = UIKit.caps("", UIKit.TEXT_DIM, 14)
	head_caps.position = Vector2(0, 0)
	box.add_child(head_caps)
	head_name = UIKit.title("", 50)
	head_name.position = Vector2(0, 22)
	box.add_child(head_name)
	tabs = UIKit.hbox(6)
	tabs.position = Vector2(0, 100)
	box.add_child(tabs)
	pedestal = Control.new()
	pedestal.position = Vector2(0, 150)
	pedestal.size = Vector2(700, 560)
	pedestal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pedestal.draw.connect(_draw_pedestal)
	box.add_child(pedestal)
	stage = SubViewportContainer.new()
	stage.stretch = true
	stage.position = Vector2(0, 150)
	stage.size = Vector2(700, 560)
	stage.mouse_default_cursor_shape = Control.CURSOR_DRAG
	stage.tooltip_text = "Arraste para girar"
	stage.gui_input.connect(_on_stage_input)
	box.add_child(stage)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.size = Vector2i(700, 560)
	stage.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.56, 0.62)
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 28, 0)
	key.light_energy = 1.2
	vp.add_child(key)
	rim = DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-15, 205, 0)
	rim.light_energy = 1.3
	vp.add_child(rim)
	cam = Camera3D.new()
	cam.fov = 30.0
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.7, 6.6), Vector3(0, 1.05, 0))
	var note := UIKit.label("Arraste o personagem para girar. A prévia muda na hora.", 14, UIKit.TEXT_DIM)
	note.position = Vector2(0, 708)
	box.add_child(note)

func _rebuild_actor() -> void:
	if actor != null:
		actor.queue_free()
	actor = Visuals.make_class_actor(cid, 2.1, null, look)
	vp.add_child(actor)
	actor.play("idle_a")
	actor.rotation.y = yaw
	rim.light_color = (DB.CLASSES[cid].color as Color).lightened(0.25)

func _process(delta: float) -> void:
	t += delta
	if actor == null:
		return
	if not dragging:
		yaw += delta * 0.45
	actor.rotation.y = yaw
	actor.position.y = 0.05 + sin(t * 2.0) * 0.05 if UIFx.motion_on() else 0.05

func _on_stage_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		dragging = e.pressed
	elif e is InputEventMouseMotion and dragging:
		yaw += e.relative.x * 0.012

func _draw_pedestal() -> void:
	if cam == null:
		return
	var col: Color = DB.CLASSES[cid].color
	for ring in [[1.6, Color(0.925, 0.91, 0.875, 0.12), 1.5], [2.0, Color(0.925, 0.91, 0.875, 0.05), 1.0]]:
		var pts := PackedVector2Array()
		for k in 73:
			var a := k / 72.0 * TAU
			pts.append(cam.unproject_position(Vector3(sin(a), 0, cos(a)) * float(ring[0])))
		pedestal.draw_polyline(pts, ring[1], ring[2], true)
	var c := cam.unproject_position(Vector3.ZERO)
	var ex := cam.unproject_position(Vector3(1.2, 0, 0)).x - c.x
	var ey := cam.unproject_position(Vector3(0, 0, 1.2)).y - c.y
	pedestal.draw_set_transform(c, 0.0, Vector2(1.0, absf(ey) / maxf(ex, 1.0)))
	for k in 6:
		pedestal.draw_circle(Vector2.ZERO, ex * (1.0 - k / 6.0), Color(col.r, col.g, col.b, 0.04))
	pedestal.draw_set_transform(Vector2.ZERO)

# ---------------------------------------------------------------- opções
func _build_options() -> void:
	var v := UIKit.vbox(22)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 800
	v.offset_right = -56
	v.offset_top = 110
	v.offset_bottom = -120
	frame.add_child(v)
	# nome
	var nv := UIKit.vbox(10)
	nv.add_child(UIKit.caps("Nome", UIKit.TEXT_DIM, 13))
	var nh := UIKit.hbox(10)
	name_edit = LineEdit.new()
	name_edit.max_length = 20
	name_edit.custom_minimum_size = Vector2(0, 48)
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.add_theme_font_override("font", UIKit.font("body_bold"))
	name_edit.add_theme_font_size_override("font_size", 19)
	name_edit.add_theme_stylebox_override("normal", UIKit.style_pad(UIKit.PANEL, UIKit.BORDER_STRONG, 1, 6, 16, 8))
	name_edit.add_theme_stylebox_override("focus", UIKit.style_pad(UIKit.PANEL, UIKit.ACCENT, 1, 6, 16, 8))
	name_edit.text_changed.connect(func(s):
		name_text = s
		_refresh_head())
	nh.add_child(name_edit)
	var roll := UIKit.button("ALEATÓRIO", func():
		name_text = _random_name(name_text)
		name_edit.text = name_text
		UIFx.pop(head_name, 1.06)
		_refresh_head())
	roll.custom_minimum_size.y = 48
	roll.add_theme_font_override("font", UIKit.font("caps"))
	nh.add_child(roll)
	nv.add_child(nh)
	v.add_child(nv)
	# aparência
	var av := UIKit.vbox(12)
	av.add_child(UIKit.caps("Aparência", UIKit.TEXT_DIM, 13))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 12)
	av.add_child(grid)
	robe_row = UIKit.hbox(10)
	trim_row = UIKit.hbox(10)
	build_row = UIKit.hbox(8)
	for row in [["Manto", robe_row], ["Detalhes", trim_row], ["Silhueta", build_row]]:
		var k := UIKit.label(row[0], 15, UIKit.TEXT_2)
		k.custom_minimum_size.x = 110
		grid.add_child(k)
		grid.add_child(row[1])
	v.add_child(av)
	# gema inicial
	var gv := UIKit.vbox(12)
	var gh := UIKit.hbox(10)
	gh.add_child(UIKit.caps("Gema inicial", UIKit.TEXT_DIM, 13))
	var sp := UIKit.spacer()
	gh.add_child(sp)
	gem_hint = UIKit.label("", 14, UIKit.TEXT_DIM)
	gh.add_child(gem_hint)
	gv.add_child(gh)
	gem_grid = GridContainer.new()
	gem_grid.columns = 3
	gem_grid.add_theme_constant_override("h_separation", 12)
	gv.add_child(gem_grid)
	v.add_child(gv)
	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(push)
	var sp2 := PanelContainer.new()
	sp2.add_theme_stylebox_override("panel", UIKit.style_pad(UIKit.PANEL, UIKit.BORDER, 1, 8, 18, 14))
	summary = UIKit.hbox(26)
	sp2.add_child(summary)
	v.add_child(sp2)
	UIFx.stagger(v, 0.05, 0.05)

func _refresh(animate: bool) -> void:
	_refresh_head()
	var col: Color = DB.CLASSES[cid].color
	# abas de classe
	UIKit.clear(tabs)
	for k in DB.CLASSES:
		var kc: Color = DB.CLASSES[k].color
		var on: bool = k == cid
		var b := UIKit.button(str(DB.CLASSES[k].name).to_upper(), func():
			if k != cid:
				Juice.play("tab")
				_load_class(k, true))
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", UIKit.font("caps"))
		b.add_theme_font_size_override("font_size", 13)
		b.set_meta("sfx", "none")
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, UIKit.style_pad(Color(kc.r, kc.g, kc.b, 0.16) if on else (Color(1, 1, 1, 0.04) if st == "hover" else Color(0, 0, 0, 0)),
				kc if on else UIKit.BORDER_STRONG, 1, 999, 12, 4))
		for fc in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(fc, kc if on else UIKit.TEXT_DIM)
		tabs.add_child(b)
	# amostras
	UIKit.clear(robe_row)
	for i in DB.LOOK_ROBES.size():
		robe_row.add_child(_swatch(DB.LOOK_ROBES[i], i == int(look.robe), true, func(): _set_look("robe", i), not Meta.look_unlocked("robe", i), Meta.look_challenge("robe", i)))
	UIKit.clear(trim_row)
	for i in DB.LOOK_TRIMS.size():
		trim_row.add_child(_swatch(DB.LOOK_TRIMS[i], i == int(look.trim), false, func(): _set_look("trim", i), not Meta.look_unlocked("trim", i), Meta.look_challenge("trim", i)))
	UIKit.clear(build_row)
	for i in DB.LOOK_BUILDS.size():
		var on: bool = i == int(look.build)
		var b := UIKit.button(DB.LOOK_BUILDS[i][0], func(): _set_look("build", i))
		b.custom_minimum_size.y = 38
		b.set_meta("sfx", "tab")
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, UIKit.style_pad(UIKit.PANEL_3 if on else (Color(1, 1, 1, 0.04) if st == "hover" else Color(0, 0, 0, 0)),
				UIKit.ACCENT if on else UIKit.BORDER_STRONG, 1, 6, 18, 6))
		for fc in ["font_color", "font_hover_color"]:
			b.add_theme_color_override(fc, UIKit.TEXT if on else UIKit.TEXT_DIM)
		build_row.add_child(b)
	# gemas
	var locked := GameState.start_gem_locked(cid)
	gem_hint.text = "Já escolhida: muda no hub, na aba Gemas" if locked else "As outras ficam na Bolsa e aparecem como carta \"Nova Skill\""
	UIKit.clear(gem_grid)
	var choices: Array = DB.CLASS_START_GEMS.get(cid, [DB.CLASSES[cid].start_gem])
	if locked and not choices.has(gem):
		choices = [gem]
	for g in choices:
		gem_grid.add_child(_gem_card(g, g == gem, locked))
	# resumo
	UIKit.clear(summary)
	for s in [["Classe", DB.CLASSES[cid].name, col], ["Gema inicial", DB.GEMS[gem].name if DB.GEMS.has(gem) else gem, UIKit.TEXT],
			["Manto", "%s e %s" % [DB.LOOK_ROBES[int(look.robe)][0], str(DB.LOOK_TRIMS[int(look.trim)][0]).to_lower()], UIKit.TEXT],
			["Silhueta", DB.LOOK_BUILDS[int(look.build)][0], UIKit.TEXT]]:
		var sv := UIKit.vbox(2)
		sv.add_child(UIKit.caps(s[0], UIKit.TEXT_DIM, 11))
		var l := UIKit.label(str(s[1]), 16, s[2])
		l.add_theme_font_override("font", UIKit.font("body_bold"))
		sv.add_child(l)
		summary.add_child(sv)
	glow.modulate = Color(col.r, col.g, col.b, 0.85)
	pedestal.queue_redraw()
	if animate:
		UIFx.rise_in(gem_grid, 0.0, 8.0, 0.25)

func _refresh_head() -> void:
	var cd: Dictionary = DB.CLASSES[cid]
	head_caps.text = ("%s · %s" % [DB.ATTR_NAMES[cd.attr], cd.name]).to_upper()
	head_caps.add_theme_color_override("font_color", cd.color)
	head_name.text = name_text.strip_edges() if name_text.strip_edges() != "" else str(cd.name)

func _set_look(key: String, i: int) -> void:
	if int(look[key]) == i:
		return
	look[key] = i
	Visuals.apply_look(actor, Visuals.CLASS_LOOK.get(cid, Visuals.CLASS_LOOK.vanguarda)[0], look)
	if actor != null and UIFx.motion_on():
		var body: Node3D = actor.get_child(0) if actor.get_child_count() > 0 else null
		if body != null:
			var s := body.scale
			body.scale = s * 1.04
			create_tween().tween_property(body, "scale", s, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_refresh(false)

## Amostra de cor: círculo (manto) ou quadrado (detalhes); a "Original" mostra um traço.
func _swatch(entry: Array, on: bool, round_: bool, cb: Callable, locked: bool = false, ch: Dictionary = {}) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(36, 36)
	b.tooltip_text = entry[0]
	if locked:
		b.disabled = true
		b.tooltip_text = "%s · trancada: desafio \"%s\" (%s)" % [entry[0], ch.get("name", ""), ch.get("desc", "")]
	b.focus_mode = Control.FOCUS_NONE
	b.set_meta("sfx", "tab")
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.pressed.connect(cb)
	var col: Color = entry[1]
	b.draw.connect(func():
		var c := b.size * 0.5
		var r := 16.0 if on else 15.0
		var ring := UIKit.TEXT if on else Color(0.925, 0.91, 0.875, 0.15)
		var fill := col if col.a > 0.0 else UIKit.PANEL_3
		if round_:
			if on:
				b.draw_circle(c, r + 4, Color(col.r, col.g, col.b, 0.9) if col.a > 0.0 else UIKit.TEXT_2, false, 1.0, true)
			b.draw_circle(c, r, fill)
			b.draw_circle(c, r, ring, false, 2.0, true)
		else:
			var rect := Rect2(c - Vector2(r, r), Vector2(r, r) * 2)
			if on:
				b.draw_rect(rect.grow(4), Color(col.r, col.g, col.b, 0.9) if col.a > 0.0 else UIKit.TEXT_2, false, 1.0)
			b.draw_rect(rect, fill)
			b.draw_rect(rect, ring, false, 2.0)
		if col.a <= 0.0:
			b.draw_line(c + Vector2(-8, 8), c + Vector2(8, -8), UIKit.TEXT_DIM, 2.0, true)
		if locked:
			# véu escuro + cadeado simples
			if round_:
				b.draw_circle(c, r, Color(0.03, 0.03, 0.04, 0.72))
			else:
				b.draw_rect(Rect2(c - Vector2(r, r), Vector2(r, r) * 2), Color(0.03, 0.03, 0.04, 0.72))
			b.draw_rect(Rect2(c + Vector2(-5, -1), Vector2(10, 8)), UIKit.TEXT_2)
			b.draw_arc(c + Vector2(0, -1), 3.5, PI, TAU, 10, UIKit.TEXT_2, 1.6, true))
	if on:
		b.scale = Vector2(1.1, 1.1)
		b.pivot_offset = Vector2(18, 18)
	return b

func _gem_card(g: String, on: bool, locked: bool) -> Button:
	var gd: Dictionary = DB.GEMS.get(g, {})
	var col: Color = DB.CLASSES[cid].color
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 132)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = locked and not on
	b.set_meta("sfx", "tab")
	var bg := UIKit.PANEL_LIGHT if on else UIKit.PANEL
	b.add_theme_stylebox_override("normal", UIKit.style_card(bg, col if on else UIKit.BORDER, 8, 16, 30.0 if on else 0.0))
	b.add_theme_stylebox_override("hover", UIKit.style_card(UIKit.PANEL_LIGHT, col if on else UIKit.BORDER_STRONG, 8, 16, 30.0 if on else 0.0))
	b.add_theme_stylebox_override("pressed", UIKit.style_card(UIKit.PANEL_LIGHT, col, 8, 16))
	b.add_theme_stylebox_override("disabled", UIKit.style_card(UIKit.PANEL, UIKit.BORDER, 8, 16, 0.0))
	if on and not locked:
		(b.get_theme_stylebox("normal") as StyleBoxFlat).shadow_color = Color(col.r, col.g, col.b, 0.18)
	b.pressed.connect(func():
		if locked or gem == g:
			return
		gem = g
		_refresh(false))
	var v := UIKit.vbox(8)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 16
	v.offset_right = -16
	v.offset_top = 14
	v.offset_bottom = -12
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var h := UIKit.hbox(10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dia: Control = ClassSelectScreen._diamond(col, on, 12)
	h.add_child(dia)
	var nm := UIKit.label(str(gd.get("name", g)), 17, UIKit.TEXT if (on or not locked) else UIKit.TEXT_DIM)
	nm.add_theme_font_override("font", UIKit.font("body_bold"))
	h.add_child(nm)
	v.add_child(h)
	var tags: Array = []
	for tg in gd.get("tags", []):
		if GEM_TAGS.has(tg) and tags.size() < 3:
			tags.append(GEM_TAGS[tg])
	v.add_child(UIKit.caps(" · ".join(tags), UIKit.TEXT_DIM, 11))
	var d := UIKit.label(str(gd.get("desc", "")), 14, UIKit.TEXT_2)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(d)
	for c in v.get_children():
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b

# ---------------------------------------------------------------- topo e rodapé
func _build_top() -> void:
	var top := UIKit.hbox(10)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 56
	top.offset_right = -56
	top.offset_top = 34
	frame.add_child(top)
	var b := UIKit.button_quiet("← CLASSES", _on_back)
	b.add_theme_font_override("font", UIKit.font("caps"))
	b.add_theme_font_size_override("font_size", 15)
	top.add_child(b)
	var t := UIKit.caps("Seleção de personagem", UIKit.TEXT_2, 15)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(t)
	top.add_child(UIKit.caps("Passo 2 de 2", UIKit.TEXT_DIM, 13))
	for i in 2:
		var bar := ColorRect.new()
		bar.color = UIKit.ACCENT
		bar.custom_minimum_size = Vector2(22, 4)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(bar)

func _build_footer() -> void:
	var row := UIKit.hbox(14)
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	row.offset_left = -700
	row.offset_right = -56
	row.offset_top = -100
	row.offset_bottom = -44
	row.alignment = BoxContainer.ALIGNMENT_END
	frame.add_child(row)
	var back_b := UIKit.button_quiet("VOLTAR", _on_back)
	back_b.add_theme_font_override("font", UIKit.font("caps"))
	back_b.add_theme_font_size_override("font_size", 18)
	row.add_child(back_b)
	var go := UIKit.button_primary("COMEÇAR JORNADA", _confirm, 300)
	set_meta("gamepad_default", go)
	go.add_theme_font_override("font", UIKit.font("caps"))
	go.add_theme_font_size_override("font_size", 22)
	go.set_meta("sfx", "none")
	row.add_child(go)
	UIFx.rise_in(row, 0.3)

func _on_back() -> void:
	Juice.play("back")
	back.emit()

func _confirm() -> void:
	if busy:
		return
	busy = true
	Juice.play("level")
	GameState.create_char(cid, name_text, look, gem)
	confirmed.emit(cid)

func _unhandled_input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if e.is_action_pressed("ui_cancel"):
		if name_edit.has_focus():
			name_edit.release_focus()
		else:
			_on_back()
		get_viewport().set_input_as_handled()
	elif e.is_action_pressed("ui_accept") and not name_edit.has_focus():
		_confirm()
		get_viewport().set_input_as_handled()
