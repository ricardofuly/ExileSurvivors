class_name GearParts
extends RefCounted
## Construtores de equipamento (receita resolvida por GearRecipe.resolve -> CharMesh).
##
## Itens estáticos (armas, mão secundária, joias, frascos, gemas) são montados no "espaço da arma":
## empunhadura na origem, ponta/lâmina para +Y, face do escudo para +Z, em unidades do personagem
## (herói ≈ 2,7). GearGen gira 180° em Z e escala por 0,01 na exportação, que é exatamente o espaço das
## armas FBX do pacote (lâmina para −Y, 1 unidade = 0,01): por isso Actor.attach_weapon as usa sem ajuste.
##
## Armaduras (elmo, peitoral, botas) são montadas no espaço do personagem e presas aos ossos do esqueleto
## de 16 ossos do pacote, com as medidas dos humanoides gerados (cabeça em y≈2,27, tronco 1,0–1,95, pés em 0).

const BONE := Color(0.86, 0.81, 0.68)
const GLASS := Color(0.78, 0.85, 0.89)
const STRING := Color(0.9, 0.87, 0.78)
## Eixo do loft = +Z (cascas de capacete, gemas de suporte de frente para a câmera).
const ALONG_Z := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))

static func build(m: CharMesh, r: Dictionary) -> void:
	m.rng.seed = int(r.seed) * 4271 + 7
	m.jitter = 0.0
	match r.builder:
		"lamina": lamina(m, r)
		"haste": haste(m, r)
		"cajado": cajado(m, r)
		"arco": arco(m, r)
		"escudo": escudo(m, r)
		"orbe": orbe(m, r)
		"aljava": aljava(m, r)
		"elmo": elmo(m, r)
		"peitoral": peitoral(m, r)
		"botas": botas(m, r)
		"amuleto": amuleto(m, r)
		"anel": anel(m, r)
		"frasco": frasco(m, r)
		"gema": gema(m, r)
		"suporte": suporte(m, r)

# ------------------------------------------------------------------ utilidades

static func _diamond(hw: float, ht: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3(hw, 0, 0), Vector3(0, 0, ht), Vector3(-hw, 0, 0), Vector3(0, 0, -ht)])

## Triângulo com a normal virada para `facing`.
static func _tri_f(m: CharMesh, a: int, b: int, c: int, facing: Vector3) -> void:
	var n := (m.pos[c] - m.pos[a]).cross(m.pos[b] - m.pos[a])
	if n.dot(facing) < 0.0:
		m._tri(a, c, b)
	else:
		m._tri(a, b, c)

## Placa extrudada entre duas cadeias de pontos no plano XY (a: borda externa, b: borda interna), de z0 a z1.
## Serve para formas côncavas (lâminas de machado, luas) que o leque do loft não triangula.
static func slab(m: CharMesh, a: Array, b: Array, z0: float, z1: float, color: Color, w: Variant = "root") -> void:
	var n := a.size()
	var fa: Array = []
	var fb: Array = []
	var ba: Array = []
	var bb: Array = []
	for i in range(n):
		var pa: Vector2 = a[i]
		var pb: Vector2 = b[i]
		fa.append(m._vert(Vector3(pa.x, pa.y, z1), color, w))
		fb.append(m._vert(Vector3(pb.x, pb.y, z1), color, w))
		ba.append(m._vert(Vector3(pa.x, pa.y, z0), color, w))
		bb.append(m._vert(Vector3(pb.x, pb.y, z0), color, w))
	for i in range(n - 1):
		var out := Vector3((a[i] as Vector2).x - (b[i] as Vector2).x, (a[i] as Vector2).y - (b[i] as Vector2).y, 0.0)
		_tri_f(m, fa[i], fa[i + 1], fb[i + 1], Vector3.BACK)
		_tri_f(m, fa[i], fb[i + 1], fb[i], Vector3.BACK)
		_tri_f(m, ba[i], ba[i + 1], bb[i + 1], Vector3.FORWARD)
		_tri_f(m, ba[i], bb[i + 1], bb[i], Vector3.FORWARD)
		_tri_f(m, fa[i], fa[i + 1], ba[i + 1], out)
		_tri_f(m, fa[i], ba[i + 1], ba[i], out)
		_tri_f(m, fb[i], fb[i + 1], bb[i + 1], -out)
		_tri_f(m, fb[i], bb[i + 1], bb[i], -out)
	for e: Array in [[0, -1.0], [n - 1, 1.0]]:
		var i2: int = e[0]
		var j := i2 - 1 if i2 > 0 else 1
		var d := Vector3((a[i2] as Vector2).x - (a[j] as Vector2).x, (a[i2] as Vector2).y - (a[j] as Vector2).y, 0.0)
		_tri_f(m, fa[i2], fb[i2], bb[i2], d)
		_tri_f(m, fa[i2], bb[i2], ba[i2], d)

## Anel (toro facetado) no plano perpendicular a `normal`.
static func torus(m: CharMesh, center: Vector3, radius: float, tube: float, normal: Vector3, color: Color, o: Dictionary = {}) -> void:
	var b := CharMesh.basis_along(normal)
	var path: Array = []
	var segs: int = o.get("segs", 14)
	for i in range(segs + 1):
		var a := TAU * i / segs
		path.append(center + b.x * cos(a) * radius + b.z * sin(a) * radius)
	var o2 := o.duplicate()
	o2["up"] = normal
	o2["orient"] = false
	o2["cap_start"] = false
	o2["cap_end"] = false
	var rad: Variant = o.get("tube2", tube)
	m.sweep(path, [rad], 5, color, o2)

## Cristal bipiramidal ao longo de `dir`.
static func crystal(m: CharMesh, base: Vector3, dir: Vector3, length: float, radius: float, sides: int, col_low: Color, col_high: Color, o: Dictionary = {}) -> void:
	var b := CharMesh.basis_along(dir)
	var d := dir.normalized()
	m.loft([{"xf": Transform3D(b, base), "tip": true},
		{"xf": Transform3D(b, base + d * length * 0.28), "r": radius, "col": col_low},
		{"xf": Transform3D(b, base + d * length * 0.55), "r": radius * 0.92, "col": col_high},
		{"xf": Transform3D(b, base + d * length), "tip": true}], sides, col_low, o)

# ================================================================== motivos das gemas
## Desenho da gema/suporte (tools/gem_motifs.gd) em relevo no plano XY de `xf`, voltado para +Z:
## contorno escuro atrás (lê em ícone pequeno), desenho principal e detalhes por cima.
static func motif(m: CharMesh, id: String, xf: Transform3D, scale: float, col_main: Color, col_light: Color, col_dark: Color) -> void:
	var shapes: Array = GemMotifs.shapes(id)
	if shapes.is_empty():
		return
	var t := 0.07 * scale         # espessura do relevo
	for e in shapes:
		if int(e[1]) == GemMotifs.DARK:
			continue
		for op in Geometry2D.offset_polygon(e[0], 0.085):
			prism(m, op, xf, scale, -0.035 * scale, 0.0, col_dark, col_dark)
	# cada forma um pouco acima da anterior: a ordem da lista é a ordem de empilhamento
	var step := 0.012 * scale
	var i := 0
	for e in shapes:
		var layer: int = e[1]
		var lift := step * i
		match layer:
			GemMotifs.MAIN:
				prism(m, e[0], xf, scale, 0.0, t + lift, col_main, col_main.darkened(0.35))
			GemMotifs.LIGHT:
				prism(m, e[0], xf, scale, 0.0, t + lift, col_light, col_light.darkened(0.3))
			GemMotifs.DARK:
				prism(m, e[0], xf, scale, t + lift, t + lift + 0.01 * scale, col_dark, col_dark)
		i += 1

## Polígono 2D (pode ser côncavo) extrudado de z0 a z1 no espaço de `xf`.
static func prism(m: CharMesh, poly: PackedVector2Array, xf: Transform3D, scale: float, z0: float, z1: float, top: Color, side: Color) -> void:
	var p := poly
	if Geometry2D.is_polygon_clockwise(p):
		p = p.duplicate()
		p.reverse()
	var tris := Geometry2D.triangulate_polygon(p)
	if tris.is_empty():
		return
	var n := p.size()
	var ft: Array = []
	var bt: Array = []
	for v in p:
		ft.append(m._vert(xf * Vector3(v.x * scale, v.y * scale, z1), top, "root"))
		bt.append(m._vert(xf * Vector3(v.x * scale, v.y * scale, z0), side, "root"))
	var fwd: Vector3 = xf.basis * Vector3.BACK
	for i in range(0, tris.size(), 3):
		_tri_ok(m, ft[tris[i]], ft[tris[i + 1]], ft[tris[i + 2]], fwd)
		_tri_ok(m, bt[tris[i]], bt[tris[i + 1]], bt[tris[i + 2]], -fwd)
	for i in n:
		var j := (i + 1) % n
		var a: Vector2 = p[i]
		var b: Vector2 = p[j]
		var out := xf.basis * Vector3(b.y - a.y, -(b.x - a.x), 0.0)      # anti-horário: normal para fora
		var sa := m._vert(xf * Vector3(a.x * scale, a.y * scale, z1), side, "root")
		var sb := m._vert(xf * Vector3(b.x * scale, b.y * scale, z1), side, "root")
		var sc := m._vert(xf * Vector3(b.x * scale, b.y * scale, z0), side, "root")
		var sd := m._vert(xf * Vector3(a.x * scale, a.y * scale, z0), side, "root")
		_tri_ok(m, sa, sb, sc, out)
		_tri_ok(m, sa, sc, sd, out)

## _tri_f, mas descarta triângulo sem área (o exportador também descartaria e a contagem não bateria).
static func _tri_ok(m: CharMesh, a: int, b: int, c: int, facing: Vector3) -> void:
	if (m.pos[b] - m.pos[a]).cross(m.pos[c] - m.pos[a]).length_squared() < 1e-12:
		return
	_tri_f(m, a, b, c, facing)

# ================================================================== armas

static func lamina(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var metal: Color = pal.metal
	var dark: Color = pal.metal_dark
	var gold: Color = pal.gold
	var leather: Color = pal.leather
	var L: float = r.blade_len
	var W: float = r.blade_w
	var G: float = r.grip_len
	var gw: float = r.guard_w
	var hw := W * 0.5
	var ht := 0.045 + W * 0.1
	# cabo com faixas
	var rings: Array = []
	var n := 4
	for i in range(n + 1):
		rings.append({"c": Vector3(0, lerpf(-G * 0.5, G * 0.5, float(i) / n), 0), "r": 0.065 + 0.008 * (i % 2),
			"col": leather if i % 2 == 0 else leather.darkened(0.3)})
	m.loft(rings, 6, leather)
	var y0 := G * 0.5
	var yb := y0 + 0.1
	match r.guard:
		"reta":
			m.box(Vector3(0, y0 + 0.055, 0), Vector3(gw, 0.11, 0.17), gold, {"chamfer": 0.035})
		"curva":
			m.sweep(CharMesh.bez(Vector3(-gw * 0.5, y0 + 0.2, 0), Vector3(0, y0 - 0.08, 0), Vector3(gw * 0.5, y0 + 0.2, 0), 6),
				[0.045, 0.06, 0.07, 0.075, 0.07, 0.06, 0.045], 5, gold, {"up": Vector3.BACK})
			m.box(Vector3(0, y0 + 0.05, 0), Vector3(0.2, 0.12, 0.16), gold, {"chamfer": 0.03})
		"asas":
			m.box(Vector3(0, y0 + 0.05, 0), Vector3(0.22, 0.12, 0.16), gold, {"chamfer": 0.03})
			m.spike(Vector3(0.08, y0 + 0.05, 0), Vector3(gw * 0.5, y0 + 0.3, 0), 0.07, 4, gold, {"mirror": true})
		"disco":
			m.loft([{"c": Vector3(0, y0, 0), "r": gw * 0.3}, {"c": Vector3(0, y0 + 0.09, 0), "r": gw * 0.3}], 10, gold)
		_:
			m.loft([{"c": Vector3(0, y0, 0), "r": 0.085}, {"c": Vector3(0, y0 + 0.06, 0), "r": 0.085}], 6, dark)
			yb = y0 + 0.04
	# lâmina: seção em losango; "curva" desloca os anéis num arco (cimitarra)
	var bend := 0.32 * L if r.tip == "curva" else 0.0
	var prof: Array = [[0.0, 0.92], [0.15, 1.0], [0.45, 1.0], [0.72, 0.95], [0.88, 0.8]]
	var blade: Array = []
	for pr: Array in prof:
		var t: float = pr[0]
		blade.append({"c": Vector3(bend * t * t, yb + L * t, 0), "pts": _diamond(hw * float(pr[1]), ht)})
	match r.tip:
		"chanfro":
			blade.append({"c": Vector3(hw * 0.45, yb + L, 0), "pts": _diamond(hw * 0.45, ht * 0.8)})
		_:
			blade.append({"c": Vector3(bend, yb + L, 0), "tip": true})
	m.loft(blade, 4, metal)
	if r.fuller and r.tip != "curva":
		m.box(Vector3(0, yb + L * 0.33, 0), Vector3(hw * 0.28, L * 0.56, ht * 2.0 + 0.016), dark)
	var ser: float = r.serrate
	if ser > 0.05:
		for i in range(5):
			var t2 := 0.18 + 0.13 * i
			var p := Vector3(bend * t2 * t2 + hw * 0.95, yb + L * t2, 0)
			m.spike(p - Vector3(0.03, 0, 0), p + Vector3(0.05 + 0.1 * ser, 0.07, 0), 0.045, 4, metal)
	if r.gem:
		m.blob(Vector3(0, y0 + 0.055, 0.1), Vector3(0.07, 0.07, 0.05), 6, 3, pal.stone)
	var yp := -G * 0.5
	match r.pommel:
		"bola":
			m.blob(Vector3(0, yp - 0.07, 0), Vector3(0.095, 0.085, 0.095), 6, 3, gold)
		"diamante":
			m.loft([{"c": Vector3(0, yp - 0.2, 0), "tip": true}, {"c": Vector3(0, yp - 0.08, 0), "r": 0.09}, {"c": Vector3(0, yp, 0), "r": 0.05}], 4, gold)
		"anel":
			torus(m, Vector3(0, yp - 0.1, 0), 0.08, 0.028, Vector3.BACK, gold)
		_:
			m.loft([{"c": Vector3(0, yp - 0.04, 0), "r": 0.075}, {"c": Vector3(0, yp, 0), "r": 0.075}], 6, dark)

## Cadeias de uma lâmina em meia-lua no lado +X (ou −X com side = −1).
static func _crescent(cy: float, s: float, a0: float, a1: float, side: float) -> Array:
	var outer: Array = []
	var inner: Array = []
	var R := 0.46 * s
	var k := 8
	for i in range(k + 1):
		var th := lerpf(a0, a1, float(i) / k)
		outer.append(Vector2(side * (0.06 + R * cos(th) * 0.95 + 0.05), cy + R * sin(th)))
		inner.append(Vector2(side * 0.07, cy + lerpf(sin(a0), sin(a1), float(i) / k) * 0.36 * R))
	return [outer, inner]

static func haste(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var wood: Color = pal.wood
	var leather: Color = pal.leather
	var metal: Color = pal.metal
	var dark: Color = pal.metal_dark
	var H: float = r.haft_len
	var s: float = r.head_size
	var bottom := -0.22 * H - 0.1
	var top := bottom + H
	var rings: Array = [{"c": Vector3(0, bottom, 0), "r": 0.065}]
	var wraps: int = r.wraps
	for i in range(wraps):
		var y := -0.12 + 0.13 * i
		rings.append({"c": Vector3(0, y - 0.04, 0), "r": 0.06, "col": leather})
		rings.append({"c": Vector3(0, y + 0.04, 0), "r": 0.072})
	rings.append({"c": Vector3(0, top, 0), "r": 0.055})
	rings.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.c as Vector3).y < (b.c as Vector3).y)
	# a cor de cada faixa é a do anel de baixo: madeira por padrão, couro nas faixas
	for i in range(rings.size()):
		if not (rings[i] as Dictionary).has("col"):
			rings[i]["col"] = wood
	m.loft(rings, 6, wood)
	m.blob(Vector3(0, bottom - 0.03, 0), Vector3(0.08, 0.07, 0.08), 6, 2, dark)
	var head: String = r.head
	var cy := top - 0.28 * s
	match head:
		"meia-lua", "dupla", "barba":
			var a0 := -0.95
			var a1 := 0.95
			if head == "barba":
				a0 = -1.45
				a1 = 0.55
			var ch := _crescent(cy, s, a0, a1, 1.0)
			slab(m, ch[0], ch[1], -0.05 * s, 0.05 * s, metal)
			if head == "dupla":
				var ch2 := _crescent(cy, s, a0, a1, -1.0)
				slab(m, ch2[0], ch2[1], -0.05 * s, 0.05 * s, metal)
			m.box(Vector3(0, cy, 0), Vector3(0.19, 0.36 * s, 0.17), dark, {"chamfer": 0.03})
		"bloco":
			m.box(Vector3(0, cy, 0), Vector3(0.74 * s, 0.38 * s, 0.38 * s), dark, {"chamfer": 0.05 * s})
			for sx in [-1.0, 1.0]:
				m.box(Vector3(sx * 0.3 * s, cy, 0), Vector3(0.08 * s, 0.42 * s, 0.42 * s), metal, {"chamfer": 0.02})
		"maca", "estrela":
			var rad := 0.24 * s
			m.blob(Vector3(0, cy, 0), Vector3(rad, rad, rad), 8, 5, dark)
			var cnt := 8 if head == "maca" else 14
			for i in range(cnt):
				var dir: Vector3
				if head == "maca":
					var a := TAU * i / cnt
					dir = Vector3(cos(a), 0.25 * (1 if i % 2 == 0 else -1), sin(a)).normalized()
				else:
					var y2 := 1.0 - (i + 0.5) / cnt * 2.0
					var rr := sqrt(maxf(0.0, 1.0 - y2 * y2))
					var a2 := i * 2.39996
					dir = Vector3(cos(a2) * rr, y2, sin(a2) * rr)
				var p := Vector3(0, cy, 0) + dir * rad * 0.85
				m.spike(p, p + dir * 0.2 * s, 0.06 * s, 4, metal)
		"lanca":
			m.loft([{"c": Vector3(0, top - 0.12, 0), "r": 0.075}, {"c": Vector3(0, top, 0), "r": 0.085}], 6, dark)
			m.loft([{"c": Vector3(0, top, 0), "pts": _diamond(0.06, 0.04)}, {"c": Vector3(0, top + 0.26 * s, 0), "pts": _diamond(0.17 * s, 0.05)},
				{"c": Vector3(0, top + 0.5 * s, 0), "pts": _diamond(0.12 * s, 0.04)}, {"c": Vector3(0, top + 0.78 * s, 0), "tip": true}], 4, metal)
	if r.spike and head != "lanca":
		m.spike(Vector3(0, top - 0.02, 0), Vector3(0, top + 0.36 * s, 0), 0.06 * s, 4, metal)

static func cajado(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var wood: Color = pal.wood
	var gold: Color = pal.gold
	var stone: Color = pal.stone
	var glow: Color = pal.glow
	var cloth: Color = pal.cloth
	var H: float = r.haft_len
	var ts: float = r.top_size
	var tw: float = r.twist
	var bottom := -0.29 * H
	var top := bottom + H
	var ph := float(int(r.seed) % 7)
	var rings: Array = []
	var n := maxi(4, int(H / 0.28))
	var wraps: int = r.wraps
	for i in range(n + 1):
		var y := lerpf(bottom, top, float(i) / n)
		var c := Vector3(tw * 0.055 * sin(y * 3.7 + ph), y, tw * 0.05 * cos(y * 2.9 + ph))
		var band := (i >= 1 and i <= wraps) or (i == n - 1 and wraps > 0)
		rings.append({"c": c, "r": lerpf(0.075, 0.058, float(i) / n) + (0.012 if band else 0.0), "col": cloth if band else wood})
	m.loft(rings, 6, wood)
	var tc := Vector3((rings[n] as Dictionary).c.x, top, (rings[n] as Dictionary).c.z)
	match r.top:
		"orbe":
			m.loft([{"c": tc + Vector3(0, -0.04, 0), "r": 0.075}, {"c": tc + Vector3(0, 0.05, 0), "r": 0.1}], 6, gold)
			var oc := tc + Vector3(0, 0.27 * ts, 0)
			for i in range(3):
				var a := TAU * i / 3.0 + 0.3
				var d := Vector3(cos(a), 0, sin(a))
				m.sweep([tc + d * 0.06 + Vector3(0, 0.04, 0), oc + d * 0.2 * ts - Vector3(0, 0.1 * ts, 0), oc + d * 0.13 * ts + Vector3(0, 0.14 * ts, 0)],
					[0.04, 0.035, 0.0], 4, gold)
			m.blob(oc, Vector3(0.19, 0.19, 0.19) * ts, 8, 5, stone, {"cols": [stone, stone, stone.lerp(glow, 0.35), stone.lerp(glow, 0.55), glow]})
		"cristal":
			m.loft([{"c": tc + Vector3(0, -0.04, 0), "r": 0.075}, {"c": tc + Vector3(0, 0.07, 0), "r": 0.11}], 5, gold)
			crystal(m, tc + Vector3(0, 0.03, 0), Vector3.UP, 0.72 * ts, 0.13 * ts, 5, stone, stone.lerp(glow, 0.5))
			for sx in [-1.0, 1.0]:
				crystal(m, tc + Vector3(0.05 * sx, 0.05, 0), Vector3(sx * 0.7, 1, 0.2), 0.32 * ts, 0.06 * ts, 4, stone, glow)
		"garra":
			for i in range(4):
				var a2 := TAU * i / 4.0 + 0.4
				var d2 := Vector3(cos(a2), 0, sin(a2))
				m.sweep([tc, tc + d2 * 0.2 * ts + Vector3(0, 0.18 * ts, 0), tc + d2 * 0.08 * ts + Vector3(0, 0.42 * ts, 0)], [0.055, 0.045, 0.0], 4, wood)
			m.blob(tc + Vector3(0, 0.2 * ts, 0), Vector3(0.1, 0.1, 0.1) * ts, 6, 3, glow)
		"chifres":
			for sx in [-1.0, 1.0]:
				var b := tc + Vector3(0.04 * sx, 0.0, 0)
				m.sweep([b, b + Vector3(0.22 * sx, 0.12, 0) * ts, b + Vector3(0.3 * sx, 0.36, -0.05) * ts, b + Vector3(0.16 * sx, 0.5, 0.02) * ts],
					[0.07 * ts, 0.06 * ts, 0.04 * ts, 0.0], 5, BONE, {"up": Vector3.BACK})
			m.blob(tc + Vector3(0, 0.22 * ts, 0), Vector3(0.11, 0.13, 0.11) * ts, 6, 4, stone, {"cols": [stone, stone, glow, glow]})
		"lua":
			var cy := top + 0.3 * ts
			var outer: Array = []
			var inner: Array = []
			for i in range(9):
				var th := lerpf(-2.4, 2.4, i / 8.0)
				outer.append(Vector2(tc.x - 0.05 + sin(th) * 0.3 * ts, cy - cos(th) * 0.3 * ts))
				inner.append(Vector2(tc.x - 0.05 + sin(th) * 0.18 * ts + 0.06 * ts, cy - cos(th) * 0.22 * ts + 0.04 * ts))
			slab(m, outer, inner, -0.035, 0.035, gold)
			m.blob(Vector3(tc.x, cy, 0), Vector3(0.08, 0.08, 0.08) * ts, 6, 3, glow)

static func arco(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var wood: Color = pal.wood
	var L: float = r.arc_len
	var cv: float = r.curve
	var rc: float = r.recurve
	var path: Array = []
	var radii: Array = []
	var N := 5
	for i in range(-N, N + 1):
		var s := float(i) / N
		var tip := maxf(0.0, absf(s) - 0.6) / 0.4
		path.append(Vector3(s * L * 0.5, -cv * 0.34 * (1.0 - s * s) + rc * 0.2 * tip * tip, 0))
		radii.append(0.072 * (1.0 - 0.55 * absf(s)) + 0.014)
	m.sweep(path, radii, 5, wood, {"up": Vector3.BACK})
	var gy: float = (path[N] as Vector3).y
	m.sweep([Vector3(-0.14, gy, 0), Vector3(0, gy, 0), Vector3(0.14, gy, 0)], [0.09, 0.095, 0.09], 6, pal.leather, {"up": Vector3.BACK})
	var a: Vector3 = path[0]
	var b: Vector3 = path[path.size() - 1]
	m.sweep([a, b], [0.013], 3, STRING, {"up": Vector3.BACK})
	if r.tips:
		var da: Vector3 = (a - (path[1] as Vector3)).normalized()
		var db: Vector3 = (b - (path[path.size() - 2] as Vector3)).normalized()
		m.spike(a - da * 0.02, a + da * 0.14, 0.04, 4, pal.metal)
		m.spike(b - db * 0.02, b + db * 0.14, 0.04, 4, pal.metal)

# ================================================================== mão secundária

static func _shield_outline(shape: String, s: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	match shape:
		"heater":
			for p in [Vector2(-0.55, 0.62), Vector2(0.55, 0.62), Vector2(0.57, 0.15), Vector2(0.5, -0.2), Vector2(0.36, -0.5), Vector2(0.18, -0.7),
					Vector2(0, -0.82), Vector2(-0.18, -0.7), Vector2(-0.36, -0.5), Vector2(-0.5, -0.2), Vector2(-0.57, 0.15)]:
				pts.append(p * s)
		"torre":
			for p in [Vector2(-0.4, 0.9), Vector2(0.4, 0.9), Vector2(0.5, 0.8), Vector2(0.5, -0.8), Vector2(0.4, -0.9),
					Vector2(-0.4, -0.9), Vector2(-0.5, -0.8), Vector2(-0.5, 0.8)]:
				pts.append(p * s)
		"pipa":
			for p in [Vector2(0, 0.72), Vector2(0.3, 0.62), Vector2(0.46, 0.32), Vector2(0.42, 0.0), Vector2(0.25, -0.45), Vector2(0, -0.95),
					Vector2(-0.25, -0.45), Vector2(-0.42, 0.0), Vector2(-0.46, 0.32), Vector2(-0.3, 0.62)]:
				pts.append(p * s)
		_:
			for i in range(14):
				var a := TAU * i / 14.0
				pts.append(Vector2(cos(a), sin(a)) * 0.72 * s)
	return pts

static func escudo(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var s: float = r.size
	var wood: Color = pal.wood
	var cloth: Color = pal.cloth
	var metal: Color = pal.metal
	var gold: Color = pal.gold
	var out := _shield_outline(r.shape, s)
	var cen := Vector2.ZERO
	for p in out:
		cen += p
	cen /= out.size()
	var ring := func(z: float, k: float) -> PackedVector3Array:
		var res := PackedVector3Array()
		for p in out:
			var q := cen + (p - cen) * k
			res.append(Vector3(q.x, q.y, z))
		return res
	var rim_col: Color = metal if r.rim else wood
	m.loft([{"pts": ring.call(-0.05, 1.0), "col": wood}, {"pts": ring.call(0.07, 1.0), "col": rim_col},
		{"pts": ring.call(0.1, 0.9), "col": cloth}, {"pts": ring.call(0.125, 0.86)}], out.size(), cloth)
	var fz := 0.13
	match r.emblem:
		"cruz":
			var hgt := 0.0
			var wid := 0.0
			for p in out:
				hgt = maxf(hgt, absf(p.y - cen.y))
				wid = maxf(wid, absf(p.x - cen.x))
			m.box(Vector3(cen.x, cen.y, fz), Vector3(0.13 * s, hgt * 1.45, 0.03), gold)
			m.box(Vector3(cen.x, cen.y + 0.12 * s, fz), Vector3(wid * 1.45, 0.13 * s, 0.03), gold)
		"faixa":
			m.box(Vector3(cen.x, cen.y, fz), Vector3(0.2 * s, 1.15 * s, 0.03), gold, {"basis": Basis(Vector3.BACK, 0.65)})
		"estrela":
			for i in range(6):
				m.box(Vector3(cen.x, cen.y, fz) + Basis(Vector3.BACK, TAU * i / 6.0) * Vector3(0, 0.22 * s, 0), Vector3(0.08 * s, 0.36 * s, 0.03), gold,
					{"basis": Basis(Vector3.BACK, TAU * i / 6.0), "taper": 0.2})
	if r.boss:
		m.blob(Vector3(cen.x, cen.y, 0.1), Vector3(0.17, 0.12, 0.17) * s, 8, 3, metal, {"basis": ALONG_Z, "from": 0.5})
	var studs: int = r.studs
	for i in range(studs):
		var p2: Vector2 = out[int(float(i) / studs * out.size())]
		var q2 := cen + (p2 - cen) * 0.82
		m.blob(Vector3(q2.x, q2.y, 0.13), Vector3(0.04, 0.04, 0.03) * s, 5, 2, metal)
	m.box(Vector3(0, 0, -0.1), Vector3(0.12, 0.34, 0.06), pal.leather, {"chamfer": 0.02})

static func orbe(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var s: float = r.size
	var stone: Color = pal.stone
	var glow: Color = pal.glow
	var gold: Color = pal.gold
	var c := Vector3(0, 0.42 * s, 0)
	m.loft([{"c": Vector3(0, 0.0, 0), "r": 0.05}, {"c": Vector3(0, 0.1 * s, 0), "r": 0.07},
		{"c": Vector3(0, 0.2 * s, 0), "r": 0.17 * s}, {"c": Vector3(0, 0.25 * s, 0), "r": 0.15 * s}], 6, gold, {"cap_end": false})
	m.blob(c, Vector3(0.24, 0.24, 0.24) * s, 8, 6, stone, {"cols": [stone.darkened(0.15), stone, stone, stone.lerp(glow, 0.3), stone.lerp(glow, 0.5), glow]})
	var rings: int = r.rings
	for i in range(rings):
		var nrm := Basis(Vector3.RIGHT, 0.6 + 0.7 * i) * Basis(Vector3.UP, 1.1 * i) * Vector3.UP
		torus(m, c, 0.36 * s, 0.022 * s, nrm, gold, {"segs": 16})
	var shards: int = r.shards
	for i in range(shards):
		var a := TAU * i / maxf(1, shards) + 0.4
		var p := c + Vector3(cos(a) * 0.46 * s, 0.1 * sin(a * 2.0) * s, sin(a) * 0.46 * s)
		crystal(m, p - Vector3(0, 0.08 * s, 0), Vector3.UP, 0.18 * s, 0.05 * s, 4, glow, glow)

static func aljava(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var L: float = r.length
	var leather: Color = pal.leather
	var dark: Color = pal.metal_dark
	var y0 := -0.55 * L
	var y1 := 0.45 * L
	m.loft([{"c": Vector3(0, y0, 0), "rx": 0.15, "rz": 0.13, "col": dark}, {"c": Vector3(0, y0 + 0.08, 0), "rx": 0.17, "rz": 0.15, "col": leather},
		{"c": Vector3(0, y1 - 0.1, 0), "rx": 0.18, "rz": 0.16, "col": dark}, {"c": Vector3(0, y1, 0), "rx": 0.19, "rz": 0.17}], 8, leather, {"sq": 0.2})
	var arrows: int = r.arrows
	for i in range(arrows):
		var a := TAU * i / arrows + 0.3
		var base := Vector3(cos(a) * 0.08, y1 - 0.05, sin(a) * 0.07)
		var tip := base + Vector3(cos(a) * 0.05, 0.42 + 0.06 * (i % 2), sin(a) * 0.04)
		m.sweep([base, tip], [0.02], 3, pal.wood)
		for k in range(2):
			var b := Basis(Vector3.UP, a + PI * 0.5 * k)
			var w := b * Vector3(0.07, 0, 0)
			m.plate([PackedVector3Array([tip - Vector3(0, 0.2, 0) - w, tip - Vector3(0, 0.2, 0) + w]),
				PackedVector3Array([tip - Vector3(0, 0.02, 0) - w * 0.4, tip - Vector3(0, 0.02, 0) + w * 0.4])], pal.cloth)
	if r.strap:
		m.sweep([Vector3(0.0, y0 + 0.12, -0.17), Vector3(0, 0.0, -0.3), Vector3(0, y1 - 0.12, -0.18)], [Vector2(0.025, 0.06)], 4, leather.darkened(0.3),
			{"up": Vector3.BACK})

# ================================================================== armaduras (vestíveis)

const HEAD_C := Vector3(0, 2.27, 0.02)

static func elmo(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var s: float = r.size
	var metal: Color = pal.metal
	var dark: Color = pal.metal_dark
	var gold: Color = pal.gold
	var cloth: Color = pal.cloth
	var R := Vector3(0.39, 0.37, 0.36) * s
	var c := HEAD_C
	var hw := "DEF_head"
	var o := {"w": hw}
	if r.style == "capuz" or (r.style == "elmo" and not r.visor):
		m.blob(c + Vector3(0, -R.y * 0.04, -0.06), Vector3(0.3, 0.3, 0.22) * s, 6, 4, Color(0.07, 0.065, 0.08), o)
	match r.style:
		"elmo":
			m.blob(c + Vector3(0, R.y * 0.06, -0.01), Vector3(R.x, R.z * 1.05, R.y * 1.02), 8, 5, metal,
				{"basis": ALONG_Z, "sq": 0.45, "sqv": 0.3, "to": 0.74, "cap_end": false, "w": hw})
			m.loft([{"c": c + Vector3(0, R.y * 0.18, 0), "rx": R.x * 1.04, "rz": R.z * 1.04}, {"c": c + Vector3(0, R.y * 0.34, 0), "rx": R.x * 1.0, "rz": R.z * 1.0}],
				8, dark, {"sq": 0.45, "w": hw, "cap_start": false, "cap_end": false})
			if r.visor:
				m.box(c + Vector3(0, -R.y * 0.12, R.z * 0.98), Vector3(0.64, 0.4, 0.07) * s, metal, {"chamfer": 0.03, "w": hw})
				m.box(c + Vector3(0, -R.y * 0.04, R.z * 1.03), Vector3(0.5, 0.06, 0.04) * s, Color(0.06, 0.06, 0.07), o)
			else:
				m.box(c + Vector3(0, R.y * 0.05, R.z * 1.0), Vector3(0.08, 0.38, 0.07) * s, metal, o)
		"capuz":
			var pull := func(p: Vector3) -> Vector3:
				var k := clampf((c.z - p.z) / R.z - 0.3, 0.0, 1.0)
				if p.y > c.y:
					p.y += k * 0.16 * s
					p.z -= k * 0.1 * s
				return p
			m.blob(c + Vector3(0, R.y * 0.04, -0.01), Vector3(R.x * 1.08, R.z * 1.12, R.y * 1.08), 8, 5, cloth,
				{"basis": ALONG_Z, "sq": 0.3, "sqv": 0.2, "to": 0.74, "cap_end": false, "w": hw, "deform": pull})
			m.loft([{"c": Vector3(0, 1.8, 0), "rx": 0.38, "rz": 0.31, "w": "DEF_spine"}, {"c": Vector3(0, 1.98, 0), "rx": 0.22, "rz": 0.2, "w": "DEF_spine"}],
				8, cloth.darkened(0.12), {"sq": 0.3, "cap_start": false})
		"tiara":
			m.loft([{"c": c + Vector3(0, R.y * 0.3, 0), "rx": R.x * 1.0, "rz": R.z * 1.0}, {"c": c + Vector3(0, R.y * 0.44, 0), "rx": R.x * 0.94, "rz": R.z * 0.94}],
				10, gold, {"sq": 0.35, "w": hw, "cap_start": false, "cap_end": false})
			var f := c + Vector3(0, R.y * 0.42, R.z * 0.98)
			m.loft([{"c": f - Vector3(0, 0.12, 0), "tip": true}, {"c": f, "rx": 0.07, "rz": 0.04}, {"c": f + Vector3(0, 0.16, 0), "tip": true}], 4, pal.stone, o)
			for sx in [-1.0, 1.0]:
				m.spike(f + Vector3(0.12 * sx, -0.02, -0.02), f + Vector3(0.2 * sx, 0.12, -0.04), 0.035, 4, gold, o)
		"coroa":
			var cy := c.y + R.y * 0.62
			m.loft([{"c": Vector3(0, cy, c.z), "r": R.x * 0.86}, {"c": Vector3(0, cy + 0.13 * s, c.z), "r": R.x * 0.92}], 8, gold, {"sq": 0.25, "w": hw})
			for i in range(5):
				var a := -PI * 0.5 + (i - 2) * 0.62
				var p := Vector3(cos(a) * R.x * 0.86, cy + 0.1 * s, c.z - sin(a) * R.x * 0.86)
				m.spike(p, p + Vector3(cos(a) * 0.06, 0.26 * s, -sin(a) * 0.06), 0.075 * s, 4, gold, o)
			m.blob(Vector3(0, cy + 0.07 * s, c.z + R.x * 0.9), Vector3(0.06, 0.06, 0.04) * s, 5, 2, pal.stone, o)
	var crest: float = r.crest
	if crest > 0.05:
		m.box(c + Vector3(0, R.y * 1.04 + 0.05 * crest, -0.03), Vector3(0.07, 0.1 + 0.14 * crest, R.z * 1.7) * Vector3(s, 1, 1), cloth if r.style == "elmo" else gold,
			{"chamfer": 0.02, "w": hw})
	var hs: float = r.horns
	if hs > 0.05:
		var b := c + Vector3(R.x * 0.78, R.y * 0.55, 0.0)
		var path := CharMesh.bez(b, b + Vector3(0.3, 0.12, 0.0) * hs, b + Vector3(0.3, 0.52, 0.04) * hs, 4)
		var radii: Array = []
		for i in range(path.size()):
			radii.append(0.095 * hs * (1.0 - float(i) / (path.size() - 1)))
		m.sweep(path, radii, 5, BONE, {"w": hw, "mirror": true})

static func _torso_w(y: float) -> Variant:
	if y < 1.3:
		return "DEF_pelvis"
	if y < 1.5:
		return {"DEF_pelvis": 0.5, "DEF_spine": 0.5}
	return "DEF_spine"

static func peitoral(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var b: float = r.bulk
	var metal: Color = pal.metal
	var dark: Color = pal.metal_dark
	var leather: Color = pal.leather
	var cloth: Color = pal.cloth
	var gold: Color = pal.gold
	var style: String = r.style
	var main: Color = metal if style == "placas" else (leather if style == "couro" else cloth)
	var prof: Array = [[1.14, 0.29, 0.235], [1.4, 0.25, 0.215], [1.62, 0.275, 0.235], [1.84, 0.285, 0.24], [1.97, 0.17, 0.15]]
	var rings: Array = []
	for pr: Array in prof:
		rings.append({"c": Vector3(0, pr[0], 0), "rx": float(pr[1]) * b, "rz": float(pr[2]) * b, "w": _torso_w(pr[0])})
	m.loft(rings, 8, main, {"sq": 0.6 if style == "placas" else 0.45, "cap_start": false})
	m.jitter = 0.004
	match style:
		"placas":
			m.box(Vector3(0, 1.68, 0.24 * b), Vector3(0.09, 0.34, 0.05), dark, {"chamfer": 0.02, "w": "DEF_spine"})
			m.loft([{"c": Vector3(0, 1.5, 0), "rx": 0.262 * b, "rz": 0.226 * b, "w": _torso_w(1.5)}, {"c": Vector3(0, 1.56, 0), "rx": 0.268 * b, "rz": 0.23 * b, "w": "DEF_spine"}],
				8, dark, {"sq": 0.6, "cap_start": false, "cap_end": false})
		"couro":
			for sx in [-1.0, 1.0]:
				m.box(Vector3(0, 1.64, 0.235 * b), Vector3(0.07, 0.62, 0.04), leather.darkened(0.35),
					{"basis": Basis(Vector3.BACK, 0.62 * sx), "w": "DEF_spine"})
			m.box(Vector3(0, 1.64, 0.25 * b), Vector3(0.1, 0.1, 0.05), gold, {"chamfer": 0.02, "w": "DEF_spine"})
			m.loft([{"c": Vector3(0, 1.88, 0), "rx": 0.3 * b, "rz": 0.25 * b, "w": "DEF_spine"}, {"c": Vector3(0, 1.98, 0), "rx": 0.2 * b, "rz": 0.17 * b, "w": "DEF_spine"}],
				8, cloth, {"sq": 0.4, "cap_start": false})
		"manto":
			m.loft([{"c": Vector3(0, 1.86, 0), "rx": 0.3 * b, "rz": 0.26 * b, "w": "DEF_spine"}, {"c": Vector3(0, 1.98, 0), "rx": 0.2 * b, "rz": 0.18 * b, "w": "DEF_spine"}],
				8, gold, {"sq": 0.4, "cap_start": false})
			m.box(Vector3(0, 1.62, 0.25 * b), Vector3(0.12, 0.5, 0.04), gold, {"taper": 0.6, "w": "DEF_spine"})
	var sk: float = r.skirt
	if sk > 0.05:
		var top_col: Color = dark if style == "placas" else main
		var hem_col: Color = metal if style == "placas" else (gold if style == "manto" else leather.darkened(0.25))
		CharParts._skirt(m, {"pal": {"primary": top_col, "secondary": hem_col}, "torso_w": b * 1.06, "skirt": sk, "tatter": r.tatter if style != "placas" else 0.0})
	if r.belt:
		m.loft([{"c": Vector3(0, 1.34, 0), "rx": 0.275 * b, "rz": 0.23 * b, "w": "DEF_pelvis"}, {"c": Vector3(0, 1.44, 0), "rx": 0.27 * b, "rz": 0.225 * b, "w": "DEF_pelvis"}],
			8, leather.darkened(0.2), {"sq": 0.5, "cap_start": false, "cap_end": false})
		m.box(Vector3(0, 1.39, 0.235 * b), Vector3(0.12, 0.13, 0.05), gold, {"w": "DEF_pelvis"})
	var ps: float = r.pauldrons
	if ps > 0.05:
		var pc := Vector3(0.3 * b + 0.05, 1.85, 0.0)
		var pcol: Color = metal if style != "couro" else leather
		m.blob(pc, Vector3(0.22, 0.17, 0.21) * ps, 6, 3, pcol, {"sq": 0.3, "from": 0.42, "w": "DEF_spine", "mirror": true})
		m.loft([{"c": pc - Vector3(0, 0.02, 0), "rx": 0.225 * ps, "rz": 0.215 * ps, "w": "DEF_spine"}, {"c": pc + Vector3(0, 0.02, 0), "rx": 0.225 * ps, "rz": 0.215 * ps, "w": "DEF_spine"}],
			6, gold if style != "couro" else dark, {"sq": 0.3, "mirror": true, "cap_start": false, "cap_end": false})
		if ps > 1.15:
			m.spike(pc + Vector3(0.04, 0.12 * ps, 0), pc + Vector3(0.2, 0.42, 0) * ps, 0.07 * ps, 4, BONE, {"w": "DEF_spine", "mirror": true})
	var cp: float = r.cape
	if cp > 0.05:
		CharParts._cape(m, {"pal": {"secondary": cloth if style != "manto" else cloth.darkened(0.2)}, "torso_w": b, "cape": cp, "tatter": r.tatter})
	m.jitter = 0.0

static func _boot_w(y: float) -> String:
	if y > 0.62:
		return "DEF_thigh_L.001"
	if y > 0.47:
		return "DEF_calf_L"
	if y > 0.17:
		return "DEF_calf_L.001"
	return "DEF_foot_L"

static func botas(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var x := 0.18
	var top := 0.1 + float(r.height) * 0.8
	var metal: Color = pal.metal
	var dark: Color = pal.metal_dark
	var leather: Color = pal.leather
	var o := {"sq": 0.25, "mirror": true}
	var ring := func(y: float, rx: float, rz: float, dz: float, col: Color) -> Dictionary:
		return {"c": Vector3(x, y, dz), "rx": rx, "rz": rz, "w": _boot_w(y), "col": col}
	match r.style:
		"grevas":
			var rings: Array = []
			if r.cuff:
				rings.append(ring.call(top + 0.03, 0.255, 0.26, 0.01, dark))
			rings.append(ring.call(top, 0.25, 0.255, 0.01, metal))
			rings.append(ring.call(0.36, 0.25, 0.26, 0.01, metal))
			rings.append(ring.call(0.18, 0.255, 0.27, 0.02, dark))
			rings.append(ring.call(0.11, 0.28, 0.31, 0.04, metal))
			rings.append(ring.call(0.0, 0.29, 0.32, 0.045, dark))
			m.loft(rings, 8, metal, o)
			if top > 0.5:
				var k := Vector3(x, top + 0.02, 0.17)
				m.blob(k, Vector3(0.14, 0.13, 0.09), 6, 3, metal, {"basis": ALONG_Z, "from": 0.45, "w": _boot_w(top + 0.02), "mirror": true})
				var sp: float = r.spikes
				if sp > 0.05:
					m.spike(k + Vector3(0, 0, 0.04), k + Vector3(0, 0.12 * sp, 0.26 * sp + 0.06), 0.06, 4, BONE, {"w": _boot_w(top + 0.02), "mirror": true})
			m.box(Vector3(x, 0.085, 0.36), Vector3(0.34, 0.17, 0.3), metal, {"chamfer": 0.06, "taper": 0.75, "w": "DEF_foot_L", "mirror": true})
			m.box(Vector3(x, 0.025, 0.34), Vector3(0.36, 0.05, 0.36), dark, {"chamfer": 0.015, "w": "DEF_foot_L", "mirror": true})
		"sandalia":
			m.box(Vector3(x, 0.03, 0.1), Vector3(0.48, 0.06, 0.78), leather.darkened(0.3), {"chamfer": 0.02, "w": "DEF_foot_L", "mirror": true})
			m.loft([ring.call(0.13, 0.235, 0.25, 0.02, leather), ring.call(0.04, 0.26, 0.29, 0.05, leather)], 8, leather,
				{"sq": 0.25, "mirror": true, "cap_end": false})
			m.box(Vector3(x, 0.08, 0.33), Vector3(0.32, 0.12, 0.26), leather, {"chamfer": 0.04, "taper": 0.8, "w": "DEF_foot_L", "mirror": true})
			var y := 0.22
			while y <= top + 0.001:
				m.loft([ring.call(y - 0.025, 0.225, 0.235, 0.02, leather), ring.call(y + 0.025, 0.225, 0.235, 0.02, leather)], 8, leather,
					{"sq": 0.25, "mirror": true, "cap_start": false, "cap_end": false})
				y += 0.12
			m.box(Vector3(x, 0.08, 0.27), Vector3(0.06, 0.05, 0.22), leather, {"w": "DEF_foot_L", "mirror": true})
		_:
			var rings2: Array = []
			if r.cuff:
				rings2.append(ring.call(top + 0.03, 0.275, 0.28, 0.0, leather.darkened(0.2)))
				rings2.append(ring.call(top - 0.07, 0.265, 0.27, 0.0, leather))
			else:
				rings2.append(ring.call(top, 0.24, 0.245, 0.0, leather))
			rings2.append(ring.call(0.2, 0.24, 0.25, 0.01, leather))
			rings2.append(ring.call(0.1, 0.275, 0.3, 0.04, dark))
			rings2.append(ring.call(0.0, 0.285, 0.31, 0.045, dark))
			m.loft(rings2, 8, leather, o)
			# biqueira: dá ao pé a silhueta de bota (vista de lado)
			m.box(Vector3(x, 0.085, 0.36), Vector3(0.34, 0.17, 0.3), leather, {"chamfer": 0.06, "taper": 0.75, "w": "DEF_foot_L", "mirror": true})
			m.box(Vector3(x, 0.025, 0.34), Vector3(0.36, 0.05, 0.36), dark, {"chamfer": 0.015, "w": "DEF_foot_L", "mirror": true})

# ================================================================== joias, frascos, gemas

static func _stone(m: CharMesh, shape: String, c: Vector3, s: float, col: Color, flat: float = 0.6) -> void:
	match shape:
		"gota":
			m.loft([{"c": c + Vector3(0, -0.32 * s, 0), "tip": true}, {"c": c + Vector3(0, -0.12 * s, 0), "rx": 0.13 * s, "rz": 0.13 * s * flat},
				{"c": c + Vector3(0, 0.0, 0), "rx": 0.15 * s, "rz": 0.15 * s * flat}, {"c": c + Vector3(0, 0.1 * s, 0), "rx": 0.09 * s, "rz": 0.09 * s * flat},
				{"c": c + Vector3(0, 0.14 * s, 0), "tip": true}], 6, col)
		"losango":
			m.loft([{"c": c + Vector3(0, -0.3 * s, 0), "tip": true}, {"c": c, "rx": 0.17 * s, "rz": 0.17 * s * flat}, {"c": c + Vector3(0, 0.25 * s, 0), "tip": true}], 4, col)
		_:
			m.blob(c, Vector3(0.17, 0.17, 0.17 * flat) * s, 7, 4, col)

static func amuleto(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var s: float = r.size
	var gold: Color = pal.gold
	if r.chain:
		var path: Array = []
		for i in range(11):
			var t := float(i) / 10.0 * 2.0 - 1.0
			path.append(Vector3(0.36 * t, 0.2 + 0.5 * t * t, -0.04 * (1.0 - t * t)))
		m.sweep(path, [0.022], 4, gold, {"up": Vector3.BACK})
	torus(m, Vector3(0, 0.17 * s, 0), 0.05, 0.018, Vector3.RIGHT, gold, {"segs": 8})
	var shape: String = r.stone_shape
	_stone(m, shape, Vector3(0, -0.06 * s, -0.03), s * 1.22, gold, 0.45)
	_stone(m, shape, Vector3(0, -0.06 * s, 0.02), s, pal.stone, 0.6)

static func anel(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var s: float = r.size
	var bw: float = r.band_w
	var metal: Color = pal.metal if r.stone_shape == "nenhum" else pal.gold
	torus(m, Vector3.ZERO, 0.3 * s, 0.045 * bw * s, Vector3.BACK, metal, {"segs": 16, "tube2": Vector2(0.045, 0.1) * bw * s})
	if r.stone_shape == "nenhum":
		for i in range(3):
			var a := PI * 0.5 + (i - 1) * 0.45
			m.blob(Vector3(cos(a), sin(a), 0) * 0.34 * s, Vector3(0.035, 0.035, 0.035) * s, 5, 2, pal.metal_dark)
		return
	var top := Vector3(0, 0.33 * s, 0)
	m.loft([{"c": top, "r": 0.06 * s}, {"c": top + Vector3(0, 0.07 * s, 0), "r": 0.12 * s}], 6, metal, {"cap_start": false})
	_stone(m, r.stone_shape, top + Vector3(0, 0.15 * s, 0), s * 0.8, pal.stone, 1.0)

## Perfis do corpo dos frascos: [altura, raio] de baixo para cima (unidades × tamanho); o último ponto
## é a boca, onde nasce o gargalo. "flat" achata em Z (cantil, gota), "sides"/"sq" dão o facetado.
const FLASK_SHAPES := {
	"redondo": {"pts": [[0.0, 0.1], [0.03, 0.2], [0.1, 0.27], [0.2, 0.3], [0.3, 0.3], [0.4, 0.27], [0.48, 0.2], [0.54, 0.12], [0.57, 0.075]]},
	"alto": {"pts": [[0.0, 0.17], [0.05, 0.2], [0.25, 0.21], [0.45, 0.21], [0.62, 0.19], [0.72, 0.09]], "sides": 8},
	"cantil": {"pts": [[0.0, 0.12], [0.04, 0.25], [0.12, 0.34], [0.24, 0.36], [0.36, 0.33], [0.46, 0.24], [0.53, 0.12], [0.56, 0.075]], "flat": 0.5},
	"conico": {"pts": [[0.0, 0.25], [0.03, 0.29], [0.07, 0.29], [0.2, 0.22], [0.36, 0.13], [0.46, 0.08], [0.5, 0.075]]},
	"gota": {"pts": [[0.0, 0.02], [0.06, 0.12], [0.16, 0.22], [0.27, 0.27], [0.37, 0.25], [0.45, 0.17], [0.5, 0.1], [0.53, 0.075]], "flat": 0.7},
	"ampola": {"pts": [[0.0, 0.07], [0.02, 0.13], [0.06, 0.15], [0.5, 0.15], [0.6, 0.13], [0.68, 0.075]], "sides": 8},
	"jarro": {"pts": [[0.0, 0.26], [0.04, 0.3], [0.2, 0.32], [0.3, 0.29], [0.37, 0.2], [0.42, 0.1], [0.44, 0.08]], "sides": 8, "sq": 0.15},
}

## Raio do perfil numa altura (interpolação linear entre os pontos).
static func _profile_r(pts: Array, y: float) -> float:
	for i in range(pts.size() - 1):
		var a: Array = pts[i]
		var b: Array = pts[i + 1]
		if y <= float(b[0]):
			return lerpf(float(a[1]), float(b[1]), clampf((y - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001), 0.0, 1.0))
	return float((pts[pts.size() - 1] as Array)[1])

static func frasco(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var s: float = r.size
	var fill: float = r.fill
	var liquid: Color = pal.stone
	var glass := GLASS.lerp(liquid, 0.12)
	var shp: Dictionary = FLASK_SHAPES.get(r.shape, FLASK_SHAPES.redondo)
	var pts: Array = shp.pts
	var flat: float = shp.get("flat", 1.0)
	var sides: int = shp.get("sides", 10)
	var sq: float = shp.get("sq", 0.0)
	var top: float = float((pts[pts.size() - 1] as Array)[0])
	# altura do líquido: só no "bojo" (o ombro estreito acima de ~85% fica de vidro)
	var fy := top * 0.86 * fill
	# corpo: anéis do perfil + um anel extra na linha do líquido (borda nítida) e outro logo abaixo
	# (faixa da superfície, mais clara — ou brilhante, com glow_top)
	var ys: Array = []
	for p: Array in pts:
		ys.append(float(p[0]))
	var surf := maxf(fy - 0.045, 0.0)
	for extra in [fy, surf]:
		if extra > 0.0 and extra < top and not ys.has(extra):
			ys.append(extra)
	ys.sort()
	var deep := liquid.darkened(0.3)
	var surf_col: Color = pal.glow if r.glow_top else liquid.lightened(0.18)
	var rings: Array = []
	for i in range(ys.size()):
		var y: float = ys[i]
		var y2: float = ys[mini(i + 1, ys.size() - 1)]
		var mid := (y + y2) * 0.5
		var col := glass
		if mid < fy:
			col = surf_col if y >= surf - 0.0001 else deep.lerp(liquid, clampf(mid / maxf(fy, 0.01), 0.0, 1.0))
		var rr := _profile_r(pts, y) * s
		rings.append({"c": Vector3(0, y * s, 0), "rx": rr, "rz": rr * flat, "col": col})
	m.loft(rings, sides, glass, {"sq": sq, "phase": 0.5})
	var neck_y := top * s
	var nr: float = float((pts[pts.size() - 1] as Array)[1]) * s
	var nl: float = 0.13 * float(r.neck) * s
	# reflexo: um filete claro na lateral do vidro (lê "vidro" mesmo sem transparência)
	var hy0 := top * 0.3      # fixo (não depende do líquido): as variantes cheia/vazia têm a mesma geometria
	var hy1 := top * 0.82
	if hy1 - hy0 > 0.05:
		var hl: Array = []
		for k in 4:
			var yy := lerpf(hy0, hy1, k / 3.0)
			var rr2 := _profile_r(pts, yy) * s * 1.005
			var a := deg_to_rad(-38.0)
			hl.append(Vector3(sin(a) * rr2, yy * s, cos(a) * rr2 * flat))
		m.sweep(hl, [0.012 * s, 0.018 * s, 0.018 * s, 0.01 * s], 4, Color(0.96, 0.98, 1.0), {"orient": false})
	# gargalo + lábio
	m.loft([{"c": Vector3(0, neck_y - 0.04 * s, 0), "r": nr}, {"c": Vector3(0, neck_y + nl, 0), "r": nr * 0.93},
		{"c": Vector3(0, neck_y + nl + 0.02 * s, 0), "r": nr * 1.27}, {"c": Vector3(0, neck_y + nl + 0.05 * s, 0), "r": nr * 1.2}], 6, glass, {"cap_end": false})
	var lip := neck_y + nl + 0.05 * s
	# tampa
	match r.cap:
		"cera":
			var wax := liquid.darkened(0.45).lerp(Color(0.35, 0.08, 0.08), 0.4)
			m.loft([{"c": Vector3(0, lip - 0.07 * s, 0), "r": nr * 1.38}, {"c": Vector3(0, lip + 0.02 * s, 0), "r": nr * 1.42},
				{"c": Vector3(0, lip + 0.07 * s, 0), "r": nr * 1.1}, {"c": Vector3(0, lip + 0.09 * s, 0), "tip": true}], 7, wax)
			for k in 3:
				var a2 := TAU * k / 3.0 + 0.4
				var d := Vector3(cos(a2), 0, sin(a2)) * nr * 1.32
				m.loft([{"c": d + Vector3(0, lip - 0.06 * s, 0), "r": 0.022 * s}, {"c": d * 0.98 + Vector3(0, lip - (0.11 + 0.04 * (k % 2)) * s, 0), "r": 0.018 * s},
					{"c": d * 0.96 + Vector3(0, lip - (0.13 + 0.04 * (k % 2)) * s, 0), "tip": true}], 4, wax)
		"metal":
			m.loft([{"c": Vector3(0, lip - 0.05 * s, 0), "r": nr * 1.35}, {"c": Vector3(0, lip + 0.04 * s, 0), "r": nr * 1.35},
				{"c": Vector3(0, lip + 0.07 * s, 0), "r": nr * 1.05}], 6, pal.metal, {"phase": 0.5})
			torus(m, Vector3(0, lip + 0.11 * s, 0), 0.035 * s, 0.011 * s, Vector3.FORWARD, pal.metal_dark, {"segs": 8})
		_:
			m.loft([{"c": Vector3(0, lip - 0.08 * s, 0), "r": nr * 0.92}, {"c": Vector3(0, lip + 0.1 * s, 0), "r": nr * 1.08}], 6, pal.wood)
	# colar no gargalo
	if r.collar != "nenhum":
		var cc: Color = pal.gold if r.collar == "ouro" else pal.metal
		m.loft([{"c": Vector3(0, neck_y - 0.01 * s, 0), "r": nr * 1.3}, {"c": Vector3(0, neck_y + 0.045 * s, 0), "r": nr * 1.22}], 8, cc, {"phase": 0.5})
		if r.collar == "ouro":
			_stone(m, "losango", Vector3(0, neck_y + 0.02 * s, nr * 1.3 * flat + 0.01 * s), s * 0.28, pal.glow, 0.5)
	# alça de couro: volta no gargalo e cai em laço pelo lado
	if r.strap:
		torus(m, Vector3(0, neck_y + nl * 0.45, 0), nr * 1.12, 0.016 * s, Vector3.UP, pal.leather, {"segs": 10})
		var sx := nr * 1.12
		var rb := _profile_r(pts, top * 0.45) * s
		m.sweep([Vector3(sx, neck_y + nl * 0.45, 0), Vector3(sx + 0.12 * s, neck_y - 0.02 * s, 0), Vector3(rb + 0.05 * s, top * 0.45 * s, 0),
			Vector3(rb + 0.03 * s, top * 0.2 * s, 0)], [0.02 * s, 0.02 * s, 0.02 * s, 0.018 * s], 4, pal.leather, {"up": Vector3.FORWARD})
	# gaiola: dois aros e quatro hastes que seguem o perfil
	if r.cage:
		var dark: Color = pal.metal_dark
		for hh in [0.12, 0.62]:
			var yh: float = top * hh
			var rh := _profile_r(pts, yh) * s
			m.loft([{"c": Vector3(0, yh * s - 0.022 * s, 0), "rx": rh * 1.04, "rz": rh * flat * 1.04}, {"c": Vector3(0, yh * s + 0.022 * s, 0), "rx": rh * 1.04, "rz": rh * flat * 1.04}],
				sides, dark, {"sq": sq, "phase": 0.5, "cap_start": false, "cap_end": false, "orient": false})
			m.loft([{"c": Vector3(0, yh * s + 0.022 * s, 0), "rx": rh * 1.04, "rz": rh * flat * 1.04}, {"c": Vector3(0, yh * s - 0.022 * s, 0), "rx": rh * 1.04, "rz": rh * flat * 1.04}],
				sides, dark, {"sq": sq, "phase": 0.5, "cap_start": false, "cap_end": false, "orient": false})
		for k in 4:
			var a3 := TAU * k / 4.0 + PI * 0.25
			var path: Array = []
			for j in 6:
				var yj := lerpf(0.02, 0.97, j / 5.0) * top
				var rj := _profile_r(pts, yj) * s * 1.035 + 0.008 * s
				path.append(Vector3(cos(a3) * rj, yj * s, sin(a3) * rj * flat))
			m.sweep(path, [0.017 * s], 4, dark, {"up": Vector3(cos(a3), 0, sin(a3))})
	# rótulo: faixa de pergaminho no bojo com um selo na cor do líquido
	if r.label_band:
		var ly := top * 0.3
		var lr := _profile_r(pts, ly) * s * 1.03
		var lh := 0.045 * s
		var lr0 := _profile_r(pts, ly - lh / s) * s * 1.03
		var lr1 := _profile_r(pts, ly + lh / s) * s * 1.03
		m.loft([{"c": Vector3(0, ly * s - lh, 0), "rx": lr0, "rz": lr0 * flat}, {"c": Vector3(0, ly * s, 0), "rx": lr, "rz": lr * flat},
			{"c": Vector3(0, ly * s + lh, 0), "rx": lr1, "rz": lr1 * flat}], sides, pal.cloth, {"sq": sq, "phase": 0.5, "cap_start": false, "cap_end": false})
		_stone(m, "losango", Vector3(0, ly * s, lr * flat + 0.012 * s), s * 0.36, liquid.lightened(0.1), 0.4)

static func gema(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var s: float = r.size
	var n: int = r.facets
	var stone: Color = pal.stone
	var glow: Color = pal.glow
	var low := stone.darkened(0.25)
	# topo na cor do dano: com mistura fraca, cores complementares (azul + laranja) viram cinza
	var high := stone.lerp(glow, 0.72)
	var hy: float = r.height
	var sv := m.pos.size()
	match r.cut:
		"pontuda":
			m.loft([{"c": Vector3(0, -0.5 * s, 0), "tip": true, "col": low}, {"c": Vector3(0, -0.14 * s, 0), "r": 0.25 * s, "col": stone},
				{"c": Vector3(0, 0.2 * s, 0), "r": 0.25 * s, "col": high}, {"c": Vector3(0, 0.62 * s, 0), "tip": true}], n, stone, {"phase": 0.5})
		"octaedro":
			m.loft([{"c": Vector3(0, -0.52 * s, 0), "tip": true, "col": low}, {"c": Vector3(0, 0.0, 0), "r": 0.4 * s, "col": high},
				{"c": Vector3(0, 0.52 * s, 0), "tip": true}], n, stone)
		"bruta":
			m.blob(Vector3(0, -0.22 * s, 0), Vector3(0.36, 0.17, 0.3) * s, 6, 3, stone.darkened(0.55))
			var cnt := 3 + int(r.seed) % 3
			for i in range(cnt):
				var a := TAU * i / cnt + m.rng.randf_range(-0.3, 0.3)
				var tilt := 0.25 + 0.35 * float(i % 2) if i > 0 else 0.0
				var dir := Vector3(sin(tilt) * cos(a), cos(tilt), sin(tilt) * sin(a))
				var base := Vector3(cos(a), 0, sin(a)) * (0.0 if i == 0 else 0.14 * s) + Vector3(0, -0.18 * s, 0)
				crystal(m, base, dir, (0.85 if i == 0 else 0.5) * s, (0.14 if i == 0 else 0.09) * s, 5, stone, high)
		_:
			m.loft([{"c": Vector3(0, -0.44 * s, 0), "tip": true, "col": low}, {"c": Vector3(0, 0.0, 0), "r": 0.42 * s, "col": stone},
				{"c": Vector3(0, 0.07 * s, 0), "r": 0.4 * s, "col": high}, {"c": Vector3(0, 0.2 * s, 0), "r": 0.25 * s}], n, stone, {"phase": 0.5})
			# a mesa (tampo) fica com a cor da última faixa: o brilho do tipo de dano
			m.loft([{"c": Vector3(0, 0.2 * s, 0), "r": 0.25 * s}, {"c": Vector3(0, 0.205 * s, 0), "r": 0.24 * s}], n, glow.lerp(stone, 0.1), {"phase": 0.5, "cap_start": false})
	for v in range(sv, m.pos.size()):
		m.pos[v].y *= hy
	var shards: int = r.shards
	if str(r.get("motif", "nenhum")) != "nenhum":
		motif(m, str(r.motif), Transform3D(Basis.IDENTITY, Vector3(0, 0.02 * s, 0.5 * s)), 0.4 * s, glow, Color(1.0, 0.98, 0.92), Color(0.05, 0.04, 0.06))
	for i in range(shards):
		var a2 := TAU * i / shards + 0.7
		var p := Vector3(cos(a2) * 0.42 * s, -0.25 * s, sin(a2) * 0.34 * s)
		crystal(m, p, Vector3(cos(a2) * 0.4, 1, sin(a2) * 0.4), 0.34 * s, 0.08 * s, 4, stone, glow)

static func suporte(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var s: float = r.size
	var stone: Color = pal.stone
	var glow: Color = pal.glow
	var sides := 6
	var phase := 0.5
	var rx := 0.38
	var rz := 0.38
	match r.cut:
		"disco":
			sides = 10
		"losango":
			sides = 4
			phase = 0.0
			rx = 0.3
			rz = 0.44
	var ring := func(z: float, k: float, col: Color) -> Dictionary:
		return {"xf": Transform3D(ALONG_Z, Vector3(0, 0, z * s)), "rx": rx * k * s, "rz": rz * k * s, "col": col}
	m.loft([ring.call(-0.09, 0.92, stone.darkened(0.3)), ring.call(-0.04, 1.0, stone), ring.call(0.05, 1.0, stone.lerp(glow, 0.2)),
		ring.call(0.13, 0.68, stone.lerp(glow, 0.35))], sides, stone, {"phase": phase})
	if r.frame:
		torus(m, Vector3.ZERO, maxf(rx, rz) * 1.12 * s, 0.03 * s, Vector3.BACK, pal.gold, {"segs": 16, "tube2": Vector2(0.03, 0.07) * s})
	if str(r.get("motif", "nenhum")) != "nenhum":
		# o desenho do suporte gravado na face (no lugar das runas)
		motif(m, str(r.motif), Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.135 * s)), 0.3 * s, Color(0.97, 0.94, 0.86), pal.gold, Color(0.05, 0.04, 0.06))
		return
	var pips: int = r.pips
	for i in range(pips):
		var x := (i - (pips - 1) * 0.5) * 0.11 * s
		m.box(Vector3(x, 0, 0.135 * s), Vector3(0.05, 0.05, 0.02) * s, glow)
