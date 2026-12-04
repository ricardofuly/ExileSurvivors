class_name ClassSelectScreen
extends Control
## Seleção de classe (board "Seleção de classe: carrossel"): os modelos 3D das classes num anel.
## O da frente fica grande e gira; os de trás ficam escuros e parados. ← → / setas giram o anel,
## clicar num personagem de trás traz ele para a frente, Enter escolhe e Esc volta ao menu.

signal chosen(class_id: String)
signal back

const R := 3.0                     ## raio do anel (metros)
const PIVOT := Vector3(0, 0, -2.4) ## centro do anel; o da frente fica em z = PIVOT.z + R
const HERO_H := 2.1
const SPIN := 0.9                  ## rad/s do personagem da frente

## Texto e números de apresentação de cada classe (o resto vem do DB).
const INFO := {
	"vanguarda": {"role": "corpo a corpo", "tags": ["Corpo a corpo", "Área", "Armadura"],
		"bars": [["Vida", 5], ["Defesa", 4], ["Alcance", 2], ["Mobilidade", 2]]},
	"cacadora": {"role": "à distância", "tags": ["Projéteis", "Armadilhas", "Esquiva"],
		"bars": [["Vida", 3], ["Defesa", 2], ["Alcance", 5], ["Mobilidade", 5]]},
	"arcanista": {"role": "magias", "tags": ["Elemental", "Escudo", "Lacaios"],
		"bars": [["Vida", 2], ["Defesa", 3], ["Alcance", 4], ["Mobilidade", 3]]},
}

var ids: Array = []
var start_class := ""             ## classe que começa na frente (senão a ativa)
var turn := 0                      ## giro acumulado (não pula ao dar a volta)
var ring_angle := 0.0              ## ângulo atual do anel (animado)
var spin := 0.0
var actors: Array = []
var hit_buttons: Array = []
var vp: SubViewport
var cam: Camera3D
var rim: DirectionalLight3D
var ring_layer: Control
var glow: TextureRect
var big_name: Label
var left: VBoxContainer
var right: VBoxContainer
var pick_btn: Button
var ring_tween: Tween
var busy := false
var frame: Control      ## quadro central 1600×900 (ver class_options.gd)

func _ready() -> void:
	add_to_group(Gamepad.OVERLAY_GROUP)
	set_meta("gamepad_keyboard", true)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	ids = DB.CLASSES.keys()
	var start := ids.find(start_class if start_class != "" else GameState.data.get("active_class", ids[0]))
	turn = maxi(start, 0)
	ring_angle = -turn * TAU / ids.size()

	var bg := ColorRect.new()
	bg.color = Color("0b0c0f")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	glow = TextureRect.new()
	glow.texture = _radial_tex()
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	glow.offset_left = -620
	glow.offset_right = 620
	glow.offset_top = -330
	glow.offset_bottom = 420
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(glow)
	big_name = UIKit.title("", 210, Color(1, 1, 1, 0.05))
	big_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big_name.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	big_name.offset_left = -1000
	big_name.offset_right = 1000
	big_name.offset_top = 120
	big_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	big_name.set_meta("decor", true)   # decorativo: pode passar das bordas
	add_child(big_name)

	ring_layer = Control.new()
	ring_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring_layer.draw.connect(_draw_ring)
	add_child(ring_layer)
	_build_stage()
	frame = Control.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	frame.offset_left = -800
	frame.offset_right = 800
	frame.offset_top = -450
	frame.offset_bottom = 450
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	_build_top()
	_build_side_panels()
	_build_controls()
	_update_overlays()
	_refresh_panels(false)
	if UIFx.motion_on():
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.3)

# ---------------------------------------------------------------- palco 3D
func _build_stage() -> void:
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	holder.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.52, 0.6)
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38, 24, 0)
	key.light_energy = 1.2
	vp.add_child(key)
	rim = DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-18, 200, 0)
	rim.light_energy = 1.3
	vp.add_child(rim)
	cam = Camera3D.new()
	cam.fov = 30.0
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 2.0, 9.4), Vector3(0, 1.15, -0.6))
	for i in ids.size():
		var a := Visuals.make_class_actor(ids[i], HERO_H)
		vp.add_child(a)
		a.play("idle_a")
		actors.append(a)
		var hb := Button.new()
		hb.flat = true
		hb.focus_mode = Control.FOCUS_NONE
		hb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		hb.tooltip_text = DB.CLASSES[ids[i]].name
		hb.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		hb.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
		hb.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
		hb.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		hb.set_meta("sfx", "tab")
		hb.pressed.connect(_on_actor_pressed.bind(i))
		add_child(hb)
		hit_buttons.append(hb)
	_place_actors(0.0)

func _place_actors(delta: float) -> void:
	var n := ids.size()
	spin += delta * SPIN
	for i in n:
		var a: Node3D = actors[i]
		var ang := ring_angle + i * TAU / n
		var depth := cos(ang)
		a.position = PIVOT + Vector3(sin(ang) * R, 0, cos(ang) * R)
		var front := _front_index() == i
		# o da frente gira; os de trás olham para a câmera
		a.rotation.y = spin if front else lerp_angle(a.rotation.y, 0.0, clampf(delta * 6.0, 0.0, 1.0))
		var s := 0.8 + 0.2 * (depth + 1.0) * 0.5
		a.scale = Vector3.ONE * s
		# botão invisível em cima do personagem (clique traz para a frente)
		var foot := cam.unproject_position(a.position)
		var head := cam.unproject_position(a.position + Vector3(0, HERO_H * s, 0))
		var hb: Button = hit_buttons[i]
		var h := maxf(foot.y - head.y, 10.0)
		hb.position = Vector2(foot.x - h * 0.3, head.y)
		hb.size = Vector2(h * 0.6, h)
		hb.visible = not front

func _front_index() -> int:
	var n := ids.size()
	return ((turn % n) + n) % n

func current_class() -> String:
	return ids[_front_index()]

func _process(delta: float) -> void:
	if actors.is_empty():
		return
	_place_actors(delta)
	ring_layer.queue_redraw()

## O anel no chão: elipses e marcações projetadas do 3D (alinhadas com os pés dos modelos).
func _draw_ring() -> void:
	if cam == null:
		return
	for ring in [[R + 1.0, Color(0.925, 0.91, 0.875, 0.10), 1.5], [R - 0.6, Color(0.925, 0.91, 0.875, 0.05), 1.0]]:
		var pts := PackedVector2Array()
		for k in 97:
			var a := k / 96.0 * TAU
			pts.append(cam.unproject_position(PIVOT + Vector3(sin(a), 0, cos(a)) * float(ring[0])))
		ring_layer.draw_polyline(pts, ring[1], ring[2], true)
	for k in 36:
		var a := k / 36.0 * TAU + ring_angle
		var p1 := cam.unproject_position(PIVOT + Vector3(sin(a), 0, cos(a)) * (R + 1.0))
		var p2 := cam.unproject_position(PIVOT + Vector3(sin(a), 0, cos(a)) * (R + 0.86))
		ring_layer.draw_line(p1, p2, Color(0.925, 0.91, 0.875, 0.16), 1.0, true)
	# chão iluminado sob o personagem da frente
	var col: Color = DB.CLASSES[current_class()].color
	var fpos := PIVOT + Vector3(0, 0, R)
	var c := cam.unproject_position(fpos)
	var ex := cam.unproject_position(fpos + Vector3(1.3, 0, 0)).x - c.x
	var ey := cam.unproject_position(fpos + Vector3(0, 0, 0.32)).y - c.y
	for k in 6:
		var f := 1.0 - k / 6.0
		ring_layer.draw_set_transform(c, 0.0, Vector2(1.0, absf(ey) / maxf(ex, 1.0)))
		ring_layer.draw_circle(Vector2.ZERO, ex * f, Color(col.r, col.g, col.b, 0.035))
	ring_layer.draw_set_transform(Vector2.ZERO)

## Escurece os de trás (tinta por cima) e pinta a luz de recorte na cor da classe da frente.
func _update_overlays() -> void:
	var fi := _front_index()
	for i in actors.size():
		(actors[i] as Visuals.Actor).set_overlay(Color(0, 0, 0, 0) if i == fi else Color(0.03, 0.035, 0.05, 0.55))
	rim.light_color = (DB.CLASSES[current_class()].color as Color).lightened(0.25)

# ---------------------------------------------------------------- girar
func rotate_by(step: int) -> void:
	if step == 0:
		return
	turn += step
	spin = 0.0
	Juice.play("whoosh")
	var target := -turn * TAU / ids.size()
	if ring_tween != null:
		ring_tween.kill()
	if UIFx.motion_on():
		ring_tween = create_tween()
		ring_tween.tween_property(self, "ring_angle", target, 0.7).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	else:
		ring_angle = target
	_update_overlays()
	_refresh_panels(true)

func _on_actor_pressed(i: int) -> void:
	var n := ids.size()
	var d := i - _front_index()
	d -= roundi(float(d) / n) * n
	rotate_by(d)

func _choose() -> void:
	if busy:
		return
	busy = true
	Juice.play("confirm")
	chosen.emit(current_class())

func _unhandled_input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if e.is_action_pressed("ui_left"):
		rotate_by(-1)
	elif e.is_action_pressed("ui_right"):
		rotate_by(1)
	elif e.is_action_pressed("ui_accept"):
		_choose()
	elif e.is_action_pressed("ui_cancel"):
		Juice.play("back")
		back.emit()
	else:
		return
	get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- 2D: topo, painéis, controles
func _build_top() -> void:
	var top := UIKit.hbox(10)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 56
	top.offset_right = -56
	top.offset_top = 34
	frame.add_child(top)
	var b := UIKit.button_quiet("← VOLTAR", func():
		Juice.play("back")
		back.emit())
	b.add_theme_font_override("font", UIKit.font("caps"))
	b.add_theme_font_size_override("font_size", 15)
	top.add_child(b)
	top.add_child(_key("Esc"))
	var t := UIKit.caps("Seleção de personagem", UIKit.TEXT_2, 15)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(t)
	top.add_child(UIKit.caps("Passo 1 de 2", UIKit.TEXT_DIM, 13))
	for on in [true, false]:
		var bar := ColorRect.new()
		bar.color = UIKit.ACCENT if on else UIKit.PANEL_3
		bar.custom_minimum_size = Vector2(22, 4)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(bar)

func _build_side_panels() -> void:
	left = UIKit.vbox(16)
	left.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	left.offset_left = 56
	left.offset_top = 126
	left.custom_minimum_size.x = 330
	frame.add_child(left)
	right = UIKit.vbox(14)
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	right.offset_left = -386
	right.offset_right = -56
	right.offset_top = 126
	right.custom_minimum_size.x = 330
	frame.add_child(right)

func _refresh_panels(animate: bool) -> void:
	var cid := current_class()
	var cd: Dictionary = DB.CLASSES[cid]
	var info: Dictionary = INFO.get(cid, INFO.vanguarda)
	var col: Color = cd.color
	big_name.text = str(cd.name).to_upper()
	big_name.add_theme_color_override("font_color", Color(col.r, col.g, col.b, 0.05))
	glow.modulate = Color(col.r, col.g, col.b, 0.9)
	if pick_btn != null:
		pick_btn.text = "ESCOLHER " + str(cd.name).to_upper()

	UIKit.clear(left)
	left.add_child(UIKit.caps("%s · %s" % [DB.ATTR_NAMES[cd.attr], info.role], col, 14))
	left.add_child(UIKit.title(cd.name, 54))
	var chr: Dictionary = GameState.data.chars[cid]
	if bool(chr.get("created", false)):
		left.add_child(UIKit.label("%s · Nível %d%s" % [GameState.char_name(cid), int(chr.level),
			(" · " + DB.ASCENDANCIES[chr.ascendancy].name) if str(chr.get("ascendancy", "")) != "" else ""], 15, UIKit.TEXT_2))
	var d := UIKit.label(cd.desc, 17, UIKit.TEXT_2)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size.x = 330
	left.add_child(d)
	var tags := UIKit.hbox(8)
	for t in info.tags:
		tags.add_child(UIKit.chip(str(t).to_upper(), col))
	left.add_child(tags)
	left.add_child(UIKit.hair())
	left.add_child(UIKit.caps("Atributos iniciais", UIKit.TEXT_DIM, 13))
	var attrs := UIKit.hbox(10)
	for a in [["FOR", "str"], ["DES", "dex"], ["INT", "int"]]:
		var ac: Color = DB.ATTR_COLORS[a[1]]
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UIKit.style_pad(UIKit.PANEL, Color(ac.r, ac.g, ac.b, 0.6) if a[1] == cd.attr else UIKit.BORDER, 1, 6, 12, 8))
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var h := UIKit.hbox(6)
		h.add_child(UIKit.label(a[0], 12, ac))
		h.add_child(UIKit.num(str(int(cd.base[a[1]])), 26))
		p.add_child(h)
		attrs.add_child(p)
	left.add_child(attrs)
	left.add_child(UIKit.caps("Gema inicial", UIKit.TEXT_DIM, 13))
	var gp := UIKit.panel()
	var gv := UIKit.vbox(6)
	var gh := UIKit.hbox(10)
	gh.add_child(_diamond(col, true, 12))
	var gid := GameState.start_gem_of(cid)
	gh.add_child(UIKit.label(DB.GEMS[gid].name if DB.GEMS.has(gid) else gid, 17, UIKit.TEXT))
	gv.add_child(gh)
	var sups: Array = []
	for s in cd.start_supports:
		sups.append(DB.SUPPORTS[s].name if DB.SUPPORTS.has(s) else s)
	gv.add_child(UIKit.label("com " + " + ".join(sups), 14, UIKit.TEXT_2))
	gp.add_child(gv)
	left.add_child(gp)

	UIKit.clear(right)
	right.add_child(UIKit.caps("Ascendências", UIKit.TEXT_DIM, 13))
	for aid in cd.ascendancies:
		var asc: Dictionary = DB.ASCENDANCIES[aid]
		var ap := UIKit.panel()
		var av := UIKit.vbox(6)
		var ah := UIKit.hbox(10)
		ah.add_child(_diamond(col, false, 10))
		ah.add_child(UIKit.label(asc.name, 17, UIKit.TEXT))
		av.add_child(ah)
		var ad := UIKit.label(asc.desc, 14, UIKit.TEXT_2)
		ad.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ad.custom_minimum_size.x = 300
		av.add_child(ad)
		ap.add_child(av)
		right.add_child(ap)
	var note := UIKit.label("Liberadas ao derrotar o primeiro chefe de bioma. Dá para trocar depois.", 13, UIKit.TEXT_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 330
	right.add_child(note)
	right.add_child(UIKit.hair())
	right.add_child(UIKit.caps("Perfil de jogo", UIKit.TEXT_DIM, 13))
	for b in info.bars:
		var row := UIKit.hbox(12)
		var k := UIKit.label(b[0], 15, UIKit.TEXT_2)
		k.custom_minimum_size.x = 96
		row.add_child(k)
		var pips := UIKit.hbox(4)
		pips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for i in 5:
			var pip := ColorRect.new()
			pip.color = col if i < int(b[1]) else Color(0.925, 0.91, 0.875, 0.08)
			pip.custom_minimum_size = Vector2(0, 6)
			pip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pips.add_child(pip)
		row.add_child(pips)
		right.add_child(row)
	if animate:
		UIFx.rise_in(left, 0.0, 10.0, 0.3)
		UIFx.rise_in(right, 0.04, 10.0, 0.3)

func _build_controls() -> void:
	var row := UIKit.hbox(22)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	row.offset_left = -400
	row.offset_right = 400
	row.offset_top = -126
	row.offset_bottom = -70
	frame.add_child(row)
	row.add_child(_round_button("‹", func(): rotate_by(-1), "Classe anterior"))
	pick_btn = UIKit.button_primary("ESCOLHER", _choose, 300)
	pick_btn.custom_minimum_size.y = 56
	pick_btn.add_theme_font_override("font", UIKit.font("caps"))
	pick_btn.add_theme_font_size_override("font_size", 22)
	pick_btn.set_meta("sfx", "none")
	row.add_child(pick_btn)
	row.add_child(_round_button("›", func(): rotate_by(1), "Próxima classe"))
	pick_btn.text = "ESCOLHER " + str(DB.CLASSES[current_class()].name).to_upper()
	var hint := UIKit.hbox(8)
	hint.alignment = BoxContainer.ALIGNMENT_CENTER
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hint.offset_left = -400
	hint.offset_right = 400
	hint.offset_top = -50
	hint.offset_bottom = -28
	frame.add_child(hint)
	for part in [["←", true], ["→", true], ["girar", false], ["Enter", true], ["escolher", false], ["· clique num personagem ao lado para trazê-lo", false]]:
		hint.add_child(_key(part[0]) if part[1] else UIKit.label(part[0], 13, UIKit.TEXT_DIM))
	UIFx.rise_in(row, 0.15)
	UIFx.rise_in(hint, 0.25)

func _round_button(t: String, cb: Callable, tip: String) -> Button:
	var b := UIKit.button(t, cb)
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(52, 52)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 24)
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, UIKit.style(UIKit.PANEL_LIGHT if st == "hover" else UIKit.PANEL, UIKit.BORDER_STRONG, 1, 26, 0))
	b.set_meta("sfx", "none")
	return b

func _key(t: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UIKit.style_pad(UIKit.PANEL, UIKit.BORDER_STRONG, 1, 4, 7, 2))
	var l := UIKit.label(t, 12, UIKit.TEXT_2)
	l.add_theme_font_override("font", UIKit.font("caps"))
	p.add_child(l)
	return p

static func _diamond(col: Color, filled: bool, px: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(px + 4, px + 4)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var m := c.size * 0.5
		var r := px * 0.62
		var pts := PackedVector2Array([m + Vector2(0, -r), m + Vector2(r, 0), m + Vector2(0, r), m + Vector2(-r, 0)])
		if filled:
			c.draw_colored_polygon(pts, col)
		else:
			pts.append(pts[0])
			c.draw_polyline(pts, col, 1.2, true))
	return c

static func _radial_tex() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.16))
	g.set_color(1, Color(1, 1, 1, 0.0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 256
	t.height = 256
	return t
