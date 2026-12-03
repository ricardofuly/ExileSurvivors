class_name GemMotifs
extends RefCounted
## Motivos das gemas (ferramenta de equipamento): cada gema ativa e cada suporte tem um DESENHO próprio,
## modelado como relevo 3D na frente do cristal (GearParts.motif). Um motivo é uma lista de polígonos 2D no
## quadrado [-1, 1] (y para cima), cada um com uma camada:
##   0 = desenho principal (cor do brilho: tipo de dano)   1 = detalhe escuro por cima (olhos, furos, cortes)
##   2 = segunda cor (clara)
## Os polígonos podem ser côncavos (são triangulados). As formas-base abaixo montam todos os motivos.

const MAIN := 0
const DARK := 1
const LIGHT := 2

# ------------------------------------------------------------------ formas-base
static func circle(c: Vector2, r: float, n: int = 20) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		p.append(c + Vector2(cos(a), sin(a)) * r)
	return p

static func ellipse(c: Vector2, rx: float, ry: float, n: int = 20) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		p.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return p

## Faixa reta de a até b com largura w.
static func seg(a: Vector2, b: Vector2, w: float) -> PackedVector2Array:
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x) * w * 0.5
	return PackedVector2Array([a + n, b + n, b - n, a - n])

static func rect(c: Vector2, sz: Vector2, ang: float = 0.0) -> PackedVector2Array:
	var h := sz * 0.5
	var p := PackedVector2Array()
	for v in [Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)]:
		p.append(c + (v as Vector2).rotated(ang))
	return p

static func star(c: Vector2, ro: float, ri: float, n: int, ang: float = 0.0) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in n * 2:
		var a := ang + PI * 0.5 + PI * i / n
		p.append(c + Vector2(cos(a), sin(a)) * (ro if i % 2 == 0 else ri))
	return p

static func tri(a: Vector2, b: Vector2, c: Vector2) -> PackedVector2Array:
	return PackedVector2Array([a, b, c])

## Faixa curva (arco grosso) de a0 a a1 (radianos, 0 = direita, anti-horário).
static func arc(c: Vector2, r: float, w: float, a0: float, a1: float, n: int = 16) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / n)
		p.append(c + Vector2(cos(a), sin(a)) * (r + w * 0.5))
	for i in range(n, -1, -1):
		var a := lerpf(a0, a1, float(i) / n)
		p.append(c + Vector2(cos(a), sin(a)) * (r - w * 0.5))
	return p

## Anel completo: dois meios-arcos (polígono simples cada um).
static func ring(c: Vector2, r: float, w: float) -> Array:
	return [arc(c, r, w, 0.0, PI, 12), arc(c, r, w, PI, TAU, 12)]

static func drop(c: Vector2, s: float) -> PackedVector2Array:
	# ponta em cima, fundo redondo: arco de ~270° em volta de um círculo abaixo da ponta
	var p := PackedVector2Array([c + Vector2(0, s)])
	var cc := c + Vector2(0, -0.28 * s)
	var r := 0.6 * s
	for i in range(1, 20):
		var a := lerpf(PI * 0.5 + 0.72, PI * 0.5 - 0.72 + TAU, float(i) / 20.0)
		p.append(cc + Vector2(cos(a), sin(a)) * r)
	return _reverse_if_needed(p)

static func flame(c: Vector2, s: float) -> PackedVector2Array:
	var pts := [Vector2(0, 1.0), Vector2(0.22, 0.45), Vector2(0.42, 0.62), Vector2(0.5, 0.1), Vector2(0.42, -0.35),
		Vector2(0.18, -0.58), Vector2(-0.18, -0.58), Vector2(-0.42, -0.35), Vector2(-0.52, 0.05), Vector2(-0.38, 0.4),
		Vector2(-0.2, 0.22), Vector2(-0.12, 0.6)]
	var p := PackedVector2Array()
	for v in pts:
		p.append(c + (v as Vector2) * s)
	return p

static func bolt(c: Vector2, s: float) -> PackedVector2Array:
	var pts := [Vector2(0.15, 1.0), Vector2(-0.45, 0.0), Vector2(-0.02, 0.0), Vector2(-0.25, -1.0), Vector2(0.5, 0.2), Vector2(0.06, 0.2), Vector2(0.4, 1.0)]
	var p := PackedVector2Array()
	for v in pts:
		p.append(c + (v as Vector2) * s)
	return p

## Seta de a até b: haste + ponta. Devolve 2 polígonos.
static func arrow(a: Vector2, b: Vector2, w: float, head: float) -> Array:
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x)
	var base := b - d * head
	return [seg(a, base + d * 0.02, w), tri(b, base + n * head * 0.62, base - n * head * 0.62)]

## Lâmina longa (losango alongado) de a até b.
static func blade(a: Vector2, b: Vector2, w: float) -> PackedVector2Array:
	var d := (b - a)
	var n := Vector2(-d.y, d.x).normalized() * w * 0.5
	var m := a + d * 0.22
	return PackedVector2Array([a, m + n, b, m - n])

static func plus(c: Vector2, s: float, w: float) -> Array:
	return [rect(c, Vector2(s, w)), rect(c + Vector2(0, (s + w) * 0.25), Vector2(w, (s - w) * 0.5)), rect(c - Vector2(0, (s + w) * 0.25), Vector2(w, (s - w) * 0.5))]

static func heart(c: Vector2, s: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 28:
		var t := TAU * i / 28.0
		var x := 16.0 * pow(sin(t), 3)
		var y := 13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t)
		p.append(c + Vector2(x, y) / 17.0 * s)
	return _reverse_if_needed(p)

static func shield(c: Vector2, s: float) -> PackedVector2Array:
	var pts := [Vector2(-0.7, 0.75), Vector2(0, 0.95), Vector2(0.7, 0.75), Vector2(0.62, -0.1), Vector2(0.3, -0.62), Vector2(0, -0.9), Vector2(-0.3, -0.62), Vector2(-0.62, -0.1)]
	var p := PackedVector2Array()
	for v in pts:
		p.append(c + (v as Vector2) * s)
	return _reverse_if_needed(p)

static func leaf(c: Vector2, s: float, ang: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 12:
		var t := float(i) / 11.0
		p.append(c + Vector2(lerpf(-1, 1, t), sin(t * PI) * 0.42).rotated(ang) * s)
	for i in range(10, 0, -1):
		var t := float(i) / 11.0
		p.append(c + Vector2(lerpf(-1, 1, t), -sin(t * PI) * 0.2).rotated(ang) * s)
	return _reverse_if_needed(p)

static func _reverse_if_needed(p: PackedVector2Array) -> PackedVector2Array:
	if Geometry2D.is_polygon_clockwise(p):
		p.reverse()
	return p

# ------------------------------------------------------------------ peças compostas
static func skull(c: Vector2, s: float) -> Array:
	var out: Array = [[circle(c + Vector2(0, 0.12) * s, 0.62 * s, 22), MAIN], [rect(c + Vector2(0, -0.48) * s, Vector2(0.62, 0.42) * s), MAIN]]
	out.append([circle(c + Vector2(-0.24, 0.08) * s, 0.17 * s, 12), DARK])
	out.append([circle(c + Vector2(0.24, 0.08) * s, 0.17 * s, 12), DARK])
	out.append([tri(c + Vector2(0, -0.08) * s, c + Vector2(-0.08, -0.24) * s, c + Vector2(0.08, -0.24) * s), DARK])
	for k in [-0.18, 0.0, 0.18]:
		out.append([rect(c + Vector2(k, -0.56) * s, Vector2(0.05, 0.24) * s), DARK])
	return out

static func bone(a: Vector2, b: Vector2, w: float) -> Array:
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x) * w * 0.42
	return [[seg(a, b, w * 0.7), MAIN], [circle(a + n, w * 0.42, 10), MAIN], [circle(a - n, w * 0.42, 10), MAIN],
		[circle(b + n, w * 0.42, 10), MAIN], [circle(b - n, w * 0.42, 10), MAIN]]

static func snowflake(c: Vector2, s: float, w: float = 0.14) -> Array:
	var out: Array = []
	for k in 3:
		var a := PI * k / 3.0 + PI * 0.5
		var d := Vector2(cos(a), sin(a))
		out.append([seg(c - d * s, c + d * s, w * s), MAIN])
		for sgn in [-1.0, 1.0]:
			var q: Vector2 = c + d * s * 0.6 * float(sgn)
			var dd: Vector2 = d * float(sgn)
			out.append([seg(q, q + (dd.rotated(0.8)) * s * 0.3, w * 0.8 * s), MAIN])
			out.append([seg(q, q + (dd.rotated(-0.8)) * s * 0.3, w * 0.8 * s), MAIN])
	return out

static func _lst(polys: Array, layer: int = MAIN) -> Array:
	var out: Array = []
	for p in polys:
		out.append([p, layer])
	return out

# ------------------------------------------------------------------ catálogo
## Desenho de cada gema ativa e suporte (id do DB). Devolve [[polígono, camada], …] ou [] se não houver.
static func shapes(id: String) -> Array:
	var o := Vector2.ZERO
	match id:
		# ======================== GEMAS ATIVAS
		"ancestral_totem":
			return _lst([rect(Vector2(0, 0.55), Vector2(0.5, 0.36)), rect(Vector2(0, 0.08), Vector2(0.44, 0.48)), rect(Vector2(0, -0.5), Vector2(0.5, 0.52)),
				tri(Vector2(-0.25, 0.62), Vector2(-0.78, 0.86), Vector2(-0.25, 0.4)), tri(Vector2(0.25, 0.62), Vector2(0.78, 0.86), Vector2(0.25, 0.4))]) \
				+ _lst([rect(Vector2(-0.1, 0.12), Vector2(0.09, 0.09)), rect(Vector2(0.1, 0.12), Vector2(0.09, 0.09)), rect(Vector2(0, -0.08), Vector2(0.24, 0.06)),
				rect(Vector2(-0.12, -0.4), Vector2(0.1, 0.1)), rect(Vector2(0.12, -0.4), Vector2(0.1, 0.1))], DARK)
		"arrow_rain":
			var out: Array = []
			for x in [-0.5, 0.0, 0.5]:
				var y0 := 0.95 if x == 0.0 else 0.75
				out.append_array(_lst(arrow(Vector2(x, y0), Vector2(x, y0 - 1.55), 0.1, 0.32)))
			return out
		"ballista":
			return _lst([arc(Vector2(0, -0.5), 0.85, 0.16, PI * 0.12, PI * 0.88), seg(Vector2(0, -0.75), Vector2(0, 0.3), 0.14),
				rect(Vector2(0, -0.78), Vector2(0.4, 0.14))] + arrow(Vector2(0, -0.2), Vector2(0, 0.98), 0.1, 0.34))
		"banner":
			return _lst([seg(Vector2(-0.55, -0.95), Vector2(-0.55, 0.95), 0.12)]) + [[PackedVector2Array([Vector2(-0.5, 0.9), Vector2(0.75, 0.62), Vector2(0.42, 0.3), Vector2(0.75, -0.02), Vector2(-0.5, 0.1)]), MAIN],
				[circle(Vector2(-0.55, 0.97), 0.1, 10), LIGHT]]
		"blades":
			return _lst([circle(o, 0.22, 14), arc(o, 0.62, 0.18, PI * 0.05, PI * 0.75), arc(o, 0.62, 0.18, PI * 1.05, PI * 1.75),
				tri(Vector2(0.62, 0.0).rotated(PI * 0.05) + Vector2(0.18, -0.12), Vector2(0.71, 0.0).rotated(PI * 0.05), Vector2(0.53, 0.0).rotated(PI * 0.05)),
				tri(Vector2(-0.62, 0.0).rotated(PI * 0.05) + Vector2(-0.18, 0.12), Vector2(-0.71, 0.0).rotated(PI * 0.05), Vector2(-0.53, 0.0).rotated(PI * 0.05))]) \
				+ [[circle(o, 0.09, 10), DARK]]
		"boomerang":
			return [[PackedVector2Array([Vector2(-0.85, 0.55), Vector2(-0.55, 0.75), Vector2(0.05, -0.1), Vector2(0.75, 0.6), Vector2(0.92, 0.3),
				Vector2(0.1, -0.7), Vector2(-0.12, -0.7)]), MAIN]]
		"burning_presence":
			var out2: Array = _lst(ring(o, 0.5, 0.14))
			for k in 4:
				var a := PI * 0.5 * k + PI * 0.25
				out2.append([flame(Vector2(cos(a), sin(a)) * 0.72, 0.3), MAIN])
			out2.append([circle(o, 0.2, 14), LIGHT])
			return out2
		"chain_lightning":
			return _lst([PackedVector2Array([Vector2(-0.8, 0.7), Vector2(-0.1, 0.25), Vector2(-0.3, 0.05), Vector2(0.55, -0.6), Vector2(0.1, -0.08), Vector2(0.3, 0.12), Vector2(-0.62, 0.86)])]) \
				+ _lst([circle(Vector2(-0.8, 0.72), 0.16, 12), circle(Vector2(0.58, -0.62), 0.16, 12), circle(Vector2(0.78, 0.55), 0.13, 12)], LIGHT)
		"contagion":
			var out3: Array = [[circle(o, 0.38, 18), MAIN]]
			for k in 6:
				var a2 := TAU * k / 6.0
				var d2 := Vector2(cos(a2), sin(a2))
				out3.append([seg(d2 * 0.3, d2 * 0.72, 0.08), MAIN])
				out3.append([circle(d2 * 0.78, 0.13, 10), MAIN])
			out3.append([circle(Vector2(-0.1, 0.08), 0.1, 10), DARK])
			out3.append([circle(Vector2(0.14, -0.1), 0.07, 10), DARK])
			return out3
		"cyclone":
			return _lst([ellipse(Vector2(0, 0.72), 0.8, 0.13), ellipse(Vector2(0.06, 0.38), 0.6, 0.12), ellipse(Vector2(0.12, 0.06), 0.42, 0.11),
				ellipse(Vector2(0.06, -0.25), 0.28, 0.1), ellipse(Vector2(-0.04, -0.55), 0.16, 0.09), ellipse(Vector2(-0.08, -0.82), 0.07, 0.07)])
		"dagger_fan":
			var out4: Array = []
			for a3 in [-0.5, 0.0, 0.5]:
				var d3 := Vector2(sin(a3), cos(a3))
				out4.append([blade(d3 * -0.2, d3 * 0.98, 0.22), MAIN])
				out4.append([seg(d3 * -0.2 + Vector2(-d3.y, d3.x) * 0.15, d3 * -0.2 - Vector2(-d3.y, d3.x) * 0.15, 0.07), LIGHT])
			return out4
		"detonate_dead":
			return [[star(o + Vector2(0, 0.05), 1.0, 0.62, 10), LIGHT]] + skull(Vector2(0, 0.0), 0.62)
		"explosive_arrow":
			return [[star(Vector2(0.42, 0.42), 0.55, 0.26, 8), LIGHT]] + _lst(arrow(Vector2(-0.85, -0.85), Vector2(0.35, 0.35), 0.13, 0.36))
		"fireball":
			return [[flame(Vector2(0, 0.1), 0.95), MAIN], [flame(Vector2(0, -0.12), 0.48), LIGHT]]
		"fissure":
			return _lst([PackedVector2Array([Vector2(-0.12, 1.0), Vector2(0.18, 0.5), Vector2(-0.1, 0.25), Vector2(0.28, -0.2), Vector2(0.0, -0.45),
				Vector2(0.2, -1.0), Vector2(-0.24, -0.4), Vector2(0.04, -0.2), Vector2(-0.36, 0.25), Vector2(-0.06, 0.48)]),
				rect(Vector2(0, -0.92), Vector2(1.6, 0.14))])
		"flame_wall":
			return _lst([rect(Vector2(0, -0.72), Vector2(1.7, 0.18)), flame(Vector2(-0.52, -0.1), 0.48), flame(Vector2(0, 0.08), 0.62), flame(Vector2(0.52, -0.1), 0.48)])
		"frost_bomb":
			return [[circle(Vector2(-0.08, -0.12), 0.68, 22), MAIN], [rect(Vector2(0.38, 0.55), Vector2(0.22, 0.22), 0.6), MAIN],
				[star(Vector2(0.62, 0.82), 0.22, 0.08, 4), LIGHT]] + _recolor(snowflake(Vector2(-0.08, -0.12), 0.42, 0.12), DARK)
		"frost_nova":
			return _lst(ring(o, 0.85, 0.08)) + snowflake(o, 0.7)
		"gas_grenade":
			return [[ellipse(Vector2(-0.15, -0.2), 0.48, 0.62), MAIN], [rect(Vector2(-0.15, 0.5), Vector2(0.36, 0.2)), MAIN],
				[circle(Vector2(0.5, 0.65), 0.2, 12), LIGHT], [circle(Vector2(0.75, 0.35), 0.16, 12), LIGHT], [circle(Vector2(0.62, 0.95), 0.12, 12), LIGHT]] \
				+ _lst([rect(Vector2(-0.15, -0.05), Vector2(0.9, 0.08)), rect(Vector2(-0.15, -0.38), Vector2(0.9, 0.08))], DARK)
		"golem":
			return _lst([rect(Vector2(0, 0.62), Vector2(0.5, 0.4)), rect(Vector2(0, -0.05), Vector2(1.15, 0.8)), rect(Vector2(-0.33, -0.75), Vector2(0.3, 0.5)),
				rect(Vector2(0.33, -0.75), Vector2(0.3, 0.5))]) + _lst([rect(Vector2(-0.1, 0.64), Vector2(0.09, 0.09)), rect(Vector2(0.1, 0.64), Vector2(0.09, 0.09)),
				PackedVector2Array([Vector2(-0.2, 0.15), Vector2(0.05, -0.2), Vector2(0.25, 0.1)])], DARK)
		"hammers":
			return _lst([seg(Vector2(-0.62, -0.9), Vector2(0.25, 0.3), 0.14), rect(Vector2(0.36, 0.45), Vector2(0.9, 0.42), -0.8)]) + [[bolt(Vector2(-0.5, 0.55), 0.32), LIGHT]]
		"hunters_mark":
			return _lst(ring(o, 0.62, 0.12) + [seg(Vector2(0, 0.45), Vector2(0, 0.98), 0.1), seg(Vector2(0, -0.45), Vector2(0, -0.98), 0.1),
				seg(Vector2(0.45, 0), Vector2(0.98, 0), 0.1), seg(Vector2(-0.45, 0), Vector2(-0.98, 0), 0.1)]) + [[star(o, 0.26, 0.1, 4), LIGHT]]
		"ice_lance":
			return [[blade(Vector2(-0.95, -0.95), Vector2(0.95, 0.95), 0.32), MAIN], [blade(Vector2(-0.5, -0.5), Vector2(0.6, 0.6), 0.12), LIGHT]]
		"lightning_spear":
			return _lst([seg(Vector2(-0.9, -0.9), Vector2(0.35, 0.35), 0.11), PackedVector2Array([Vector2(0.95, 0.95), Vector2(0.28, 0.52), Vector2(0.5, 0.5), Vector2(0.52, 0.28)])]) \
				+ [[bolt(Vector2(-0.45, 0.45), 0.36), LIGHT]]
		"quake":
			return _lst([rect(Vector2(0, -0.7), Vector2(1.8, 0.34)), tri(Vector2(-0.35, -0.55), Vector2(-0.1, 0.55), Vector2(0.0, -0.55)),
				tri(Vector2(0.1, -0.55), Vector2(0.5, 0.25), Vector2(0.3, -0.55)), tri(Vector2(-0.6, -0.55), Vector2(-0.72, 0.15), Vector2(-0.45, -0.55))]) \
				+ [[star(Vector2(0, 0.62), 0.32, 0.14, 6), LIGHT]]
		"raging_spirits":
			return [[flame(Vector2(0, 0.38), 0.7), LIGHT]] + skull(Vector2(0, -0.22), 0.55)
		"seismic":
			return _lst([arc(Vector2(0, -0.95), 0.45, 0.14, PI * 0.2, PI * 0.8), arc(Vector2(0, -0.95), 0.9, 0.14, PI * 0.25, PI * 0.75),
				arc(Vector2(0, -0.95), 1.35, 0.14, PI * 0.3, PI * 0.7), circle(Vector2(0, -0.95), 0.2, 12)])
		"sentinel_totem":
			return _lst([PackedVector2Array([Vector2(-0.42, -0.95), Vector2(0.42, -0.95), Vector2(0.28, 0.35), Vector2(-0.28, 0.35)]),
				rect(Vector2(0, 0.5), Vector2(0.78, 0.18)), circle(Vector2(0, 0.82), 0.22, 14)]) + [[ellipse(Vector2(0, -0.2), 0.2, 0.12, 14), DARK], [circle(Vector2(0, -0.2), 0.07, 8), LIGHT]]
		"shield_throw":
			return [[shield(Vector2(0.15, 0.0), 0.75), MAIN], [shield(Vector2(0.15, 0.0), 0.42), LIGHT]] + _lst([arc(Vector2(0.1, 0.0), 0.92, 0.1, PI * 0.7, PI * 1.25)], LIGHT)
		"skeletons":
			return bone(Vector2(-0.7, -0.7), Vector2(0.7, 0.7), 0.3) + bone(Vector2(-0.7, 0.7), Vector2(0.7, -0.7), 0.3)
		"skeleton_archers":
			# caveira com arco e flecha
			return _lst([arc(Vector2(0.35, 0.0), 0.75, 0.13, -PI * 0.42, PI * 0.42)]) + [[seg(Vector2(0.62, -0.68), Vector2(0.62, 0.68), 0.04), LIGHT]] 				+ _lst(arrow(Vector2(-0.2, -0.55), Vector2(0.95, 0.55), 0.08, 0.26), LIGHT) + skull(Vector2(-0.45, 0.1), 0.5)
		"skeleton_mages":
			# caveira com chapéu pontudo e raio
			return [[tri(Vector2(-0.62, 0.15), Vector2(0.05, 0.98), Vector2(0.62, 0.15)), LIGHT], [rect(Vector2(0, 0.15), Vector2(1.5, 0.14)), LIGHT]] 				+ skull(Vector2(0, -0.4), 0.55) + [[bolt(Vector2(0.72, -0.5), 0.3), MAIN]]
		"spectres":
			# fantasma: cabeça redonda, corpo com barra ondulada, olhos escuros
			var ghost := PackedVector2Array()
			for i in 13:
				var a2 := PI * i / 12.0
				ghost.append(Vector2(cos(a2) * 0.62, 0.15 + sin(a2) * 0.72))
			ghost.append(Vector2(-0.62, -0.75))
			for k in 6:
				var x3 := -0.62 + (k + 0.5) * (1.24 / 6.0)
				ghost.append(Vector2(x3, -0.45 if k % 2 == 0 else -0.95))
			ghost.append(Vector2(0.62, -0.75))
			ghost.reverse()
			return [[ghost, MAIN], [ellipse(Vector2(-0.22, 0.32), 0.12, 0.2, 12), DARK], [ellipse(Vector2(0.22, 0.32), 0.12, 0.2, 12), DARK],
				[ellipse(Vector2(0, -0.08), 0.14, 0.1, 10), DARK]]
		"spark":
			return _lst([star(Vector2(-0.25, 0.2), 0.7, 0.16, 4), star(Vector2(0.55, -0.45), 0.36, 0.09, 4), star(Vector2(0.6, 0.6), 0.24, 0.06, 4)])
		"spike_trap":
			var out5: Array = [[rect(Vector2(0, -0.7), Vector2(1.8, 0.3)), MAIN]]
			for k in 5:
				var x2 := -0.72 + k * 0.36
				out5.append([tri(Vector2(x2 - 0.15, -0.55), Vector2(x2, 0.6 if k % 2 == 0 else 0.25), Vector2(x2 + 0.15, -0.55)), MAIN])
			return out5
		"storm_orb":
			var out6: Array = [[circle(o, 0.5, 22), MAIN], [circle(Vector2(-0.14, 0.14), 0.16, 12), LIGHT]]
			for k in 3:
				var a4 := TAU * k / 3.0 + PI * 0.5
				out6.append([bolt(Vector2(cos(a4), sin(a4)) * 0.78, 0.22), MAIN])
			return out6
		"tornado_shot":
			var out7: Array = _lst([seg(Vector2(0, -0.95), Vector2(0, -0.05), 0.12)])
			for a5 in [-0.6, 0.0, 0.6]:
				var d5 := Vector2(sin(a5), cos(a5))
				out7.append_array(_lst(arrow(d5 * 0.0, d5 * 0.95, 0.09, 0.28)))
			return out7
		"toxic_rain":
			return _lst([drop(Vector2(-0.48, 0.35), 0.42), drop(Vector2(0.1, 0.0), 0.55), drop(Vector2(0.55, 0.5), 0.36)]) + [[ellipse(Vector2(0, -0.82), 0.85, 0.12), LIGHT]]
		"warcry":
			return _lst([PackedVector2Array([Vector2(-0.95, 0.12), Vector2(-0.55, 0.12), Vector2(0.05, 0.5), Vector2(0.05, -0.5), Vector2(-0.55, -0.12), Vector2(-0.95, -0.12)]),
				arc(Vector2(0.0, 0.0), 0.35, 0.1, -PI * 0.3, PI * 0.3), arc(Vector2(0.0, 0.0), 0.62, 0.1, -PI * 0.3, PI * 0.3), arc(Vector2(0.0, 0.0), 0.9, 0.1, -PI * 0.3, PI * 0.3)])
		# ======================== SUPORTES
		"added_fire":
			return [[flame(Vector2(-0.18, 0.0), 0.8), MAIN]] + _lst(plus(Vector2(0.58, -0.5), 0.5, 0.14), LIGHT)
		"added_cold":
			return snowflake(Vector2(-0.15, 0.1), 0.62) + _lst(plus(Vector2(0.58, -0.55), 0.5, 0.14), LIGHT)
		"added_lightning":
			return [[bolt(Vector2(-0.18, 0.05), 0.8), MAIN]] + _lst(plus(Vector2(0.58, -0.55), 0.5, 0.14), LIGHT)
		"added_chaos":
			return [[arc(Vector2(-0.15, 0.05), 0.55, 0.32, PI * 0.35, PI * 1.65, 18), MAIN], [circle(Vector2(0.12, 0.38), 0.12, 10), MAIN]] + _lst(plus(Vector2(0.58, -0.55), 0.5, 0.14), LIGHT)
		"aftershock":
			return [[star(Vector2(-0.22, -0.15), 0.7, 0.35, 8), MAIN], [star(Vector2(0.48, 0.45), 0.42, 0.2, 8), LIGHT]]
		"ancestral":
			return _lst([blade(Vector2(-0.05, -0.85), Vector2(-0.05, 0.95), 0.28), rect(Vector2(-0.05, -0.55), Vector2(0.5, 0.1))]) \
				+ _lst([blade(Vector2(-0.6, -0.65), Vector2(-0.6, 0.6), 0.16), blade(Vector2(0.5, -0.65), Vector2(0.5, 0.6), 0.16)], LIGHT)
		"area":
			return _lst(ring(o, 0.82, 0.1) + ring(o, 0.5, 0.1)) + [[circle(o, 0.2, 14), MAIN]]
		"bleed":
			return [[drop(Vector2(0, -0.1), 0.85), MAIN], [seg(Vector2(-0.6, 0.7), Vector2(0.65, -0.35), 0.1), LIGHT]]
		"brutal":
			return _lst([rect(Vector2(0, -0.15), Vector2(1.1, 0.85)), circle(Vector2(-0.42, 0.32), 0.17, 10), circle(Vector2(-0.14, 0.38), 0.17, 10),
				circle(Vector2(0.14, 0.38), 0.17, 10), circle(Vector2(0.42, 0.32), 0.17, 10), rect(Vector2(0.62, -0.25), Vector2(0.3, 0.5), -0.3)]) \
				+ _lst([seg(Vector2(-0.28, 0.25), Vector2(-0.28, -0.05), 0.05), seg(Vector2(0.0, 0.28), Vector2(0.0, -0.05), 0.05), seg(Vector2(0.28, 0.25), Vector2(0.28, -0.05), 0.05)], DARK)
		"cadence":
			return _lst([PackedVector2Array([Vector2(-0.85, 0.65), Vector2(-0.55, 0.65), Vector2(-0.05, 0.0), Vector2(-0.55, -0.65), Vector2(-0.85, -0.65), Vector2(-0.35, 0.0)]),
				PackedVector2Array([Vector2(-0.15, 0.65), Vector2(0.15, 0.65), Vector2(0.65, 0.0), Vector2(0.15, -0.65), Vector2(-0.15, -0.65), Vector2(0.35, 0.0)])])
		"cascade":
			return _lst([circle(Vector2(-0.5, 0.5), 0.32, 16), circle(Vector2(0.05, 0.0), 0.32, 16), circle(Vector2(0.58, -0.52), 0.32, 16)]) \
				+ _lst([circle(Vector2(-0.5, 0.5), 0.14, 10), circle(Vector2(0.05, 0.0), 0.14, 10), circle(Vector2(0.58, -0.52), 0.14, 10)], DARK)
		"chain":
			var l1: Array = []
			for p2 in [ellipse(Vector2(-0.3, 0.2), 0.5, 0.3, 18), ellipse(Vector2(0.3, -0.2), 0.5, 0.3, 18)]:
				l1.append([p2, MAIN])
			return l1 + _lst([ellipse(Vector2(-0.3, 0.2), 0.3, 0.12, 14), ellipse(Vector2(0.3, -0.2), 0.3, 0.12, 14)], DARK)
		"concentrate":
			var out8: Array = [[circle(o, 0.2, 14), LIGHT]]
			for k in 4:
				var a6 := PI * 0.5 * k + PI * 0.25
				var d6 := Vector2(cos(a6), sin(a6))
				out8.append_array(_lst(arrow(d6 * 0.98, d6 * 0.35, 0.12, 0.3)))
			return out8
		"conversion":
			return _lst([arc(o, 0.62, 0.16, PI * 0.15, PI * 0.95), arc(o, 0.62, 0.16, PI * 1.15, PI * 1.95),
				tri(Vector2(-0.82, 0.05), Vector2(-0.42, 0.05), Vector2(-0.62, -0.3)), tri(Vector2(0.82, -0.05), Vector2(0.42, -0.05), Vector2(0.62, 0.3))])
		"cooldown":
			return _lst([tri(Vector2(-0.55, 0.85), Vector2(0.55, 0.85), Vector2(0, 0.0)), tri(Vector2(-0.55, -0.85), Vector2(0.55, -0.85), Vector2(0, 0.0)),
				rect(Vector2(0, 0.92), Vector2(1.3, 0.12)), rect(Vector2(0, -0.92), Vector2(1.3, 0.12))]) + [[tri(Vector2(-0.3, -0.75), Vector2(0.3, -0.75), Vector2(0, -0.3)), LIGHT]]
		"crit_focus":
			return _lst(ring(o, 0.6, 0.12) + [seg(Vector2(0, 0.25), Vector2(0, 0.95), 0.1), seg(Vector2(0, -0.25), Vector2(0, -0.95), 0.1),
				seg(Vector2(0.25, 0), Vector2(0.95, 0), 0.1), seg(Vector2(-0.25, 0), Vector2(-0.95, 0), 0.1)]) + [[circle(o, 0.12, 10), LIGHT]]
		"crit_trigger":
			return [[star(Vector2(-0.15, 0.1), 0.8, 0.22, 4, PI * 0.25), MAIN], [bolt(Vector2(0.55, -0.45), 0.4), LIGHT]]
		"curse_on_hit":
			return [[star(o, 0.95, 0.38, 5), MAIN], [star(o, 0.35, 0.15, 5), DARK]]
		"death_trigger":
			return skull(Vector2(0, 0.08), 0.85)
		"dodge_trigger":
			return _lst([PackedVector2Array([Vector2(0.1, 0.7), Vector2(0.95, 0.0), Vector2(0.1, -0.7), Vector2(0.1, -0.3), Vector2(0.35, 0.0), Vector2(0.1, 0.3)])]) \
				+ _lst([seg(Vector2(-0.95, 0.45), Vector2(-0.1, 0.45), 0.1), seg(Vector2(-0.8, 0.0), Vector2(0.0, 0.0), 0.1), seg(Vector2(-0.95, -0.45), Vector2(-0.1, -0.45), 0.1)], LIGHT)
		"duration_long":
			return _lst(ring(o, 0.72, 0.14)) + _lst([seg(o, Vector2(0, 0.5), 0.1), seg(o, Vector2(0.38, -0.12), 0.1)], LIGHT) + [[circle(o, 0.09, 8), MAIN]]
		"echo":
			return _lst([circle(Vector2(-0.45, 0), 0.22, 14), arc(Vector2(-0.45, 0), 0.5, 0.11, -PI * 0.38, PI * 0.38), arc(Vector2(-0.45, 0), 0.82, 0.11, -PI * 0.36, PI * 0.36),
				arc(Vector2(-0.45, 0), 1.14, 0.11, -PI * 0.33, PI * 0.33)])
		"execute":
			return _lst([seg(Vector2(-0.65, -0.95), Vector2(0.3, 0.55), 0.12), PackedVector2Array([Vector2(0.05, 0.25), Vector2(0.55, 0.92), Vector2(0.95, 0.45), Vector2(0.6, 0.0), Vector2(0.35, 0.55)])])
		"fork":
			return _lst([seg(Vector2(0, -0.95), Vector2(0, 0.0), 0.13)] + arrow(Vector2(0, 0.0), Vector2(-0.62, 0.9), 0.12, 0.3) + arrow(Vector2(0, 0.0), Vector2(0.62, 0.9), 0.12, 0.3))
		"instability":
			return [[star(o, 0.95, 0.5, 11), MAIN], [circle(o, 0.36, 16), DARK], [star(o, 0.28, 0.12, 5), LIGHT]]
		"knockback":
			return _lst([rect(Vector2(-0.75, 0), Vector2(0.18, 1.5))] + arrow(Vector2(-0.5, 0.0), Vector2(0.95, 0.0), 0.3, 0.55))
		"leech":
			return [[heart(Vector2(0, 0.0), 0.95), MAIN], [tri(Vector2(-0.32, 0.25), Vector2(-0.16, 0.25), Vector2(-0.24, -0.18)), DARK],
				[tri(Vector2(0.16, 0.25), Vector2(0.32, 0.25), Vector2(0.24, -0.18)), DARK]]
		"minion_life":
			return [[heart(Vector2(-0.12, 0.1), 0.85), MAIN]] + _lst(plus(Vector2(0.55, -0.55), 0.5, 0.15), LIGHT)
		"mirage":
			return [[star(Vector2(0.25, -0.1), 0.72, 0.72 * 0.62, 2, PI * 0.25), LIGHT], [star(Vector2(-0.22, 0.12), 0.72, 0.72 * 0.62, 2, PI * 0.25), MAIN]]
		"momentum":
			var out9: Array = []
			for k in 3:
				var x3 := -0.7 + k * 0.6
				out9.append([PackedVector2Array([Vector2(x3, 0.6), Vector2(x3 + 0.22, 0.6), Vector2(x3 + 0.6, 0.0), Vector2(x3 + 0.22, -0.6), Vector2(x3, -0.6), Vector2(x3 + 0.38, 0.0)]), MAIN if k == 2 else LIGHT])
			return out9
		"more_totems":
			return _lst([rect(Vector2(-0.42, 0.1), Vector2(0.4, 1.4)), rect(Vector2(0.42, -0.1), Vector2(0.4, 1.4)), rect(Vector2(-0.42, 0.62), Vector2(0.68, 0.14)), rect(Vector2(0.42, 0.42), Vector2(0.68, 0.14))]) \
				+ _lst([rect(Vector2(-0.42, 0.25), Vector2(0.2, 0.08)), rect(Vector2(0.42, 0.05), Vector2(0.2, 0.08))], DARK)
		"more_traps":
			var outa: Array = []
			for cx in [-0.45, 0.45]:
				outa.append([arc(Vector2(cx, 0.05), 0.36, 0.1, PI * 0.0, PI * 1.0), MAIN])
				outa.append([arc(Vector2(cx, -0.05), 0.36, 0.1, PI * 1.0, PI * 2.0), MAIN])
				for k in 3:
					outa.append([tri(Vector2(cx - 0.22 + k * 0.22, 0.05), Vector2(cx - 0.15 + k * 0.22, -0.18), Vector2(cx - 0.08 + k * 0.22, 0.05)), LIGHT])
			return outa
		"multi":
			var outb: Array = []
			for a7 in [-0.55, 0.0, 0.55]:
				var d7 := Vector2(sin(a7), cos(a7))
				outb.append_array(_lst(arrow(d7 * -0.85 + Vector2(0, -0.1), d7 * 0.95, 0.1, 0.28)))
			return outb
		"multistrike":
			return _lst([seg(Vector2(-0.85, 0.35), Vector2(0.15, 0.95), 0.13), seg(Vector2(-0.55, -0.25), Vector2(0.55, 0.45), 0.13), seg(Vector2(-0.15, -0.9), Vector2(0.85, -0.3), 0.13)])
		"penetration":
			return [[shield(Vector2(0.1, 0.05), 0.62), LIGHT]] + _lst(arrow(Vector2(-0.95, -0.55), Vector2(0.95, 0.6), 0.11, 0.3))
		"pierce":
			return _lst([rect(Vector2(-0.3, 0), Vector2(0.14, 1.4)), rect(Vector2(0.3, 0), Vector2(0.14, 1.4))], LIGHT) + _lst(arrow(Vector2(-0.95, 0), Vector2(0.95, 0), 0.13, 0.32))
		"poison":
			return [[drop(Vector2(-0.1, 0.0), 0.85), MAIN]] + _lst([circle(Vector2(-0.18, -0.2), 0.12, 10), circle(Vector2(0.05, 0.15), 0.08, 10)], LIGHT) \
				+ _lst([circle(Vector2(0.62, 0.55), 0.13, 10), circle(Vector2(0.75, 0.2), 0.09, 10)], MAIN)
		"proj_nova":
			var outc: Array = [[circle(o, 0.22, 14), LIGHT]]
			for k in 8:
				var a8 := TAU * k / 8.0
				var d8 := Vector2(cos(a8), sin(a8))
				outc.append([tri(d8 * 0.98, d8 * 0.5 + Vector2(-d8.y, d8.x) * 0.14, d8 * 0.5 - Vector2(-d8.y, d8.x) * 0.14), MAIN])
			return outc
		"proliferation":
			var outd: Array = [[circle(o, 0.24, 14), MAIN]]
			for k in 6:
				var a9 := TAU * k / 6.0
				var d9 := Vector2(cos(a9), sin(a9))
				outd.append([seg(d9 * 0.2, d9 * 0.62, 0.07), LIGHT])
				outd.append([circle(d9 * 0.74, 0.15, 10), MAIN])
			return outd
		"returning":
			return _lst([arc(Vector2(0.1, 0), 0.55, 0.14, -PI * 0.5, PI * 0.5), seg(Vector2(-0.8, 0.55), Vector2(0.12, 0.55), 0.14),
				tri(Vector2(-0.95, -0.55), Vector2(-0.45, -0.25), Vector2(-0.45, -0.85)), seg(Vector2(-0.5, -0.55), Vector2(0.12, -0.55), 0.14)])
		"ricochet":
			return _lst([seg(Vector2(-0.95, 0.6), Vector2(-0.35, -0.55), 0.12), seg(Vector2(-0.35, -0.55), Vector2(0.22, 0.45), 0.12)] + arrow(Vector2(0.22, 0.45), Vector2(0.95, -0.4), 0.12, 0.3)) \
				+ _lst([circle(Vector2(-0.35, -0.6), 0.1, 8), circle(Vector2(0.22, 0.5), 0.1, 8)], LIGHT)
		"shockwave":
			return [[circle(o, 0.3, 16), MAIN]] + _lst([arc(o, 0.58, 0.12, -PI * 0.3, PI * 0.3), arc(o, 0.58, 0.12, PI * 0.7, PI * 1.3),
				arc(o, 0.88, 0.12, -PI * 0.25, PI * 0.25), arc(o, 0.88, 0.12, PI * 0.75, PI * 1.25)], LIGHT)
		"slow_on_hit":
			return _lst([arc(Vector2(0.1, 0.12), 0.62, 0.14, 0.0, PI * 1.5), arc(Vector2(0.1, 0.12), 0.32, 0.12, PI * 0.5, PI * 1.9),
				rect(Vector2(-0.1, -0.68), Vector2(1.5, 0.14))]) + [[circle(Vector2(-0.82, -0.5), 0.14, 10), LIGHT]]
		"swift_affliction":
			return [[drop(Vector2(0.2, 0.0), 0.8), MAIN]] + _lst([seg(Vector2(-0.95, 0.4), Vector2(-0.35, 0.4), 0.1), seg(Vector2(-0.85, 0.0), Vector2(-0.3, 0.0), 0.1),
				seg(Vector2(-0.95, -0.4), Vector2(-0.35, -0.4), 0.1)], LIGHT)
		"volley":
			var oute: Array = []
			for y in [0.55, 0.0, -0.55]:
				oute.append_array(_lst(arrow(Vector2(-0.9, y), Vector2(0.95, y), 0.1, 0.3)))
			return oute
		"wither":
			return [[leaf(Vector2(0.05, 0.1), 0.85, -0.7), MAIN], [seg(Vector2(-0.55, 0.62), Vector2(0.6, -0.45), 0.06), DARK], [seg(Vector2(-0.75, 0.85), Vector2(-0.5, 0.58), 0.08), LIGHT]]
	return []

static func _recolor(lst: Array, layer: int) -> Array:
	var out: Array = []
	for e in lst:
		out.append([e[0], layer])
	return out

## Todos os ids com desenho (para a lista do parâmetro "Motivo" da ferramenta).
static func ids() -> PackedStringArray:
	var out := PackedStringArray(["nenhum"])
	for g in DB.GEMS:
		out.append(g)
	for s in DB.SUPPORTS:
		out.append(s)
	return out
