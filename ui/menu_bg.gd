extends Control
## Fundo animado do menu e dos créditos: gradiente frio, névoa que deriva, círculo rúnico girando devagar
## e brasas subindo (desenhado à mão, sem asset). Puro 2D, barato.

var t := 0.0
var embers: Array = []
var rune_alpha := 0.0   ## o design não tem o círculo rúnico; >0 liga
## Sobre a gameplay simulada (main.gd → demo): em vez do gradiente opaco, um véu escuro que deixa a
## run aparecer à direita e protege a leitura do menu à esquerda.
var over_scene := false
var fade := 0.0         ## 0–1: preto por cima (troca de cena da demo)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in range(90):
		embers.append(_new_ember(true))

func _new_ember(anywhere: bool) -> Dictionary:
	var vs := get_viewport_rect().size if is_inside_tree() else Vector2(1600, 900)
	return {
		"p": Vector2(randf() * vs.x, (randf() * vs.y) if anywhere else vs.y + randf() * 40.0),
		"v": Vector2(randf_range(-12.0, 12.0), -randf_range(18.0, 60.0)),
		"s": randf_range(1.2, 3.4), "life": randf_range(0.6, 1.0), "ph": randf() * TAU,
		"hot": randf() < 0.25,
	}

func _process(delta: float) -> void:
	t += delta
	var vs := size
	for i in range(embers.size()):
		var e: Dictionary = embers[i]
		e.p += (e.v + Vector2(sin(t * 0.9 + e.ph) * 14.0, 0.0)) * delta
		if e.p.y < -20.0:
			embers[i] = _new_ember(false)
	queue_redraw()

func _draw() -> void:
	var vs := size
	if over_scene:
		_draw_veil(vs)
		_draw_embers(vs)
		if fade > 0.0:
			draw_rect(Rect2(Vector2.ZERO, vs), Color(0.03, 0.03, 0.04, fade))
		return
	# gradiente vertical (topo frio, base quente)
	var steps := 24
	for i in range(steps):
		var k := float(i) / steps
		var col := Color("0b0c0f").lerp(Color("100e0e"), pow(k, 1.8))
		draw_rect(Rect2(0, vs.y * k, vs.x, vs.y / steps + 1.0), col)
	# brilho de brasa no horizonte
	for i in range(10):
		var r := vs.x * (0.25 + i * 0.07)
		draw_circle(Vector2(vs.x * 0.68, vs.y * 1.05), r, Color(0.95, 0.55, 0.2, 0.004))
	# névoa: faixas largas que derivam
	for i in range(5):
		var y := vs.y * (0.45 + i * 0.11) + sin(t * 0.2 + i) * 14.0
		var x := fmod(t * (8.0 + i * 3.0), vs.x)
		for k in range(-1, 2):
			draw_rect(Rect2(x + k * vs.x - vs.x * 0.2, y, vs.x * 0.9, 60.0 + i * 12.0), Color(0.55, 0.6, 0.7, 0.012))
	# círculo rúnico (desligado por padrão)
	if rune_alpha <= 0.0:
		_draw_embers(vs)
		return
	var c := Vector2(vs.x * 0.7, vs.y * 0.48)
	var rot := t * 0.06
	for ring in [[250.0, 1.5], [215.0, 1.0], [140.0, 1.0]]:
		draw_arc(c, ring[0], 0.0, TAU, 96, Color(0.95, 0.64, 0.24, rune_alpha), ring[1], true)
	for k in range(12):
		var a := rot + k * TAU / 12.0
		var p1 := c + Vector2.from_angle(a) * 215.0
		var p2 := c + Vector2.from_angle(a) * 250.0
		draw_line(p1, p2, Color(0.95, 0.64, 0.24, rune_alpha * 0.9), 1.0, true)
		var q := c + Vector2.from_angle(a + 0.13) * 232.0
		draw_rect(Rect2(q - Vector2(3, 3), Vector2(6, 6)), Color(0.95, 0.64, 0.24, rune_alpha * 1.2))
	var tri := PackedVector2Array()
	for k in range(4):
		tri.append(c + Vector2.from_angle(-rot * 1.7 + k * TAU / 3.0) * 140.0)
	draw_polyline(tri, Color(0.39, 0.88, 0.82, rune_alpha * 0.8), 1.0, true)
	_draw_embers(vs)

## Véu sobre a demo: escuro à esquerda (onde fica o menu), mais aberto à direita, topo e base fechados,
## e um tom frio/quente por cima para casar a run com o visual "Cinza e Brasa".
func _draw_veil(vs: Vector2) -> void:
	if _veil_h == null:
		_veil_h = _grad_tex(true, [[0.0, 0.9], [0.18, 0.9], [0.75, 0.3], [1.0, 0.3]])
		_veil_v = _grad_tex(false, [[0.0, 0.55], [0.22, 0.0], [0.72, 0.0], [1.0, 0.6]])
	draw_texture_rect(_veil_h, Rect2(Vector2.ZERO, vs), false, Color(0.043, 0.047, 0.06))
	draw_texture_rect(_veil_v, Rect2(Vector2.ZERO, vs), false, Color(0.04, 0.035, 0.035))
	draw_rect(Rect2(Vector2.ZERO, vs), Color(0.10, 0.06, 0.03, 0.10))

var _veil_h: GradientTexture2D
var _veil_v: GradientTexture2D

## Degradê em textura (sem emendas): pontos [posição, alfa] de branco; a cor vem do modulate.
static func _grad_tex(horizontal: bool, stops: Array) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array()
	g.colors = PackedColorArray()
	for st in stops:
		g.add_point(st[0], Color(1, 1, 1, st[1]))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 256 if horizontal else 4
	t.height = 4 if horizontal else 256
	t.fill_from = Vector2.ZERO
	t.fill_to = Vector2(1, 0) if horizontal else Vector2(0, 1)
	return t

## Brasas subindo (mais vivas perto do chão, como no design) e vinheta.
func _draw_embers(vs: Vector2) -> void:
	for e in embers:
		var flick: float = 0.55 + 0.45 * sin(t * 6.0 + e.ph)
		var a: float = clampf(e.p.y / vs.y, 0.0, 1.0) * flick * e.life
		var col := Color(1.0, 0.72, 0.32, a) if e.hot else Color(0.95, 0.5, 0.2, a * 0.8)
		draw_circle(e.p, e.s * 2.4, Color(col.r, col.g, col.b, col.a * 0.16))
		draw_circle(e.p, e.s * 0.7, col)
	# vinheta
	for i in range(8):
		var w := 70.0 + i * 26.0
		var a2 := 0.07
		draw_rect(Rect2(0, 0, w, vs.y), Color(0, 0, 0, a2))
		draw_rect(Rect2(vs.x - w, 0, w, vs.y), Color(0, 0, 0, a2))
		draw_rect(Rect2(0, vs.y - w * 0.6, vs.x, w * 0.6), Color(0, 0, 0, a2))
