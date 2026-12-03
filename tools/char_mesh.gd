class_name CharMesh
extends RefCounted
## Construtor de malha low-poly com skin para os personagens gerados (tools/character_maker.tscn).
## Tudo é montado no "espaço do personagem": Y para cima, +Z para a frente, +X = lado esquerdo do
## personagem, nas mesmas unidades dos FBX do pacote (altura bruta ~2,6).
## Primitivas: loft (anéis empilhados: prismas, cones, caixas chanfradas), blob (superelipsoide de
## poucos segmentos), box, sweep (tubo ao longo de um caminho: chifres, caudas) e plate (capas).
## Cada vértice guarda cor chapada e até 4 pesos de osso; os vértices são compartilhados dentro de
## cada peça (o bake da horda quer poucos vértices) e só são separados por face em to_array_mesh().

var pos := PackedVector3Array()
var col := PackedColorArray()
var bones := PackedInt32Array()      ## 4 por vértice
var weights := PackedFloat32Array()  ## 4 por vértice, somando 1
var idx := PackedInt32Array()
var bone_index := {}                 ## nome do osso -> índice
var mirror_bone := PackedInt32Array()  ## índice -> índice do osso espelhado (_L <-> _R)
var default_w: Variant = "root"
var rng := RandomNumberGenerator.new()
var jitter := 0.0                    ## irregularidade "feita à mão" nos anéis (unidades do personagem)

func setup_bones(skel: Skeleton3D) -> void:
	bone_index.clear()
	for b in range(skel.get_bone_count()):
		bone_index[skel.get_bone_name(b)] = b
	mirror_bone.resize(skel.get_bone_count())
	for b in range(skel.get_bone_count()):
		var n := skel.get_bone_name(b)
		var m := n
		if n.contains("_L"):
			m = n.replace("_L", "_R")
		elif n.contains("_R"):
			m = n.replace("_R", "_L")
		elif n.ends_with("_l"):   # esqueleto estilo Unreal (corpo "plataforma")
			m = n.trim_suffix("_l") + "_r"
		elif n.ends_with("_r"):
			m = n.trim_suffix("_r") + "_l"
		mirror_bone[b] = bone_index.get(m, b)

func tri_count() -> int:
	return idx.size() / 3

# ------------------------------------------------------------------ utilidades

static func sgnpow(v: float, e: float) -> float:
	return signf(v) * pow(absf(v), e)

## Pontos de uma Bézier quadrática (n+1 pontos).
static func bez(a: Vector3, b: Vector3, c: Vector3, n: int) -> Array:
	var out: Array = []
	for i in range(n + 1):
		var t := float(i) / n
		out.append(a.lerp(b, t).lerp(b.lerp(c, t), t))
	return out

## Base com o eixo Y local apontando para `dir`.
static func basis_along(dir: Vector3, up: Vector3 = Vector3.UP) -> Basis:
	var y := dir.normalized()
	var x := up.cross(y)
	if x.length_squared() < 0.0001:
		x = Vector3.RIGHT.cross(y)
		if x.length_squared() < 0.0001:
			x = Vector3.FORWARD.cross(y)
	x = x.normalized()
	return Basis(x, y, x.cross(y))

func _vert(p: Vector3, c: Color, w: Variant) -> int:
	if w is Callable:
		w = (w as Callable).call(p)
	var names: Array = []
	var vals: Array = []
	if w is Dictionary:
		var d: Dictionary = w
		for k in d:
			if float(d[k]) > 0.0001:
				names.append(k)
				vals.append(float(d[k]))
	else:
		names.append(w)
		vals.append(1.0)
	# fica com os 4 maiores
	while names.size() > 4:
		var worst := 0
		for k in range(names.size()):
			if vals[k] < vals[worst]:
				worst = k
		names.remove_at(worst)
		vals.remove_at(worst)
	var total := 0.0
	for v in vals:
		total += v
	var i := pos.size()
	pos.append(p)
	col.append(c)
	for k in range(4):
		if k < names.size():
			bones.append(int(bone_index[names[k]]))
			weights.append(vals[k] / total)
		else:
			bones.append(0)
			weights.append(0.0)
	return i

func _tri(a: int, b: int, c: int) -> void:
	idx.append(a)
	idx.append(b)
	idx.append(c)

func _ring_positions(r: Dictionary, sides: int, sq: float, phase: float, deform: Variant) -> PackedVector3Array:
	var out := PackedVector3Array()
	var xf: Transform3D = r.get("xf", Transform3D(Basis.IDENTITY, r.get("c", Vector3.ZERO)))
	if r.has("pts"):
		for p: Vector3 in r.pts:
			out.append(xf * p)
	elif r.get("tip", false):
		out.append(xf.origin)
	else:
		var rx: float = r.get("rx", r.get("r", 0.1))
		var rz: float = r.get("rz", r.get("r", rx))
		var e := 2.0 / (2.0 + float(r.get("sq", sq)) * 6.0)
		for i in range(sides):
			var a := TAU * (i + phase) / sides
			out.append(xf * Vector3(sgnpow(cos(a), e) * rx, 0.0, sgnpow(sin(a), e) * rz))
	for i in range(out.size()):
		if jitter > 0.0 and out.size() > 1:
			out[i] += Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * jitter
		if deform is Callable:
			out[i] = (deform as Callable).call(out[i])
	return out

## Vira os triângulos de [start_i, fim) para fora do centro da peça, se estiverem para dentro.
func _orient_outward(start_v: int, start_i: int) -> void:
	if pos.size() <= start_v:
		return
	var cen := Vector3.ZERO
	for v in range(start_v, pos.size()):
		cen += pos[v]
	cen /= float(pos.size() - start_v)
	var s := 0.0
	for t in range(start_i, idx.size(), 3):
		var a := pos[idx[t]]
		var b := pos[idx[t + 1]]
		var c := pos[idx[t + 2]]
		s += (c - a).cross(b - a).dot((a + b + c) / 3.0 - cen)
	if s < 0.0:
		for t in range(start_i, idx.size(), 3):
			var tmp := idx[t + 1]
			idx[t + 1] = idx[t + 2]
			idx[t + 2] = tmp

## Duplica a peça [start_v, fim) espelhada em X, trocando ossos _L/_R e o sentido dos triângulos.
func _mirror_from(start_v: int, start_i: int) -> void:
	var nv := pos.size() - start_v
	for v in range(start_v, start_v + nv):
		var p := pos[v]
		pos.append(Vector3(-p.x, p.y, p.z))
		col.append(col[v])
		for k in range(4):
			bones.append(mirror_bone[bones[v * 4 + k]] if weights[v * 4 + k] > 0.0 else 0)
			weights.append(weights[v * 4 + k])
	var ni := idx.size() - start_i
	for t in range(start_i, start_i + ni, 3):
		idx.append(idx[t] + nv)
		idx.append(idx[t + 2] + nv)
		idx.append(idx[t + 1] + nv)

func _finish(start_v: int, start_i: int, o: Dictionary) -> void:
	if o.get("orient", true):
		_orient_outward(start_v, start_i)
	if o.get("mirror", false):
		_mirror_from(start_v, start_i)

# ------------------------------------------------------------------ primitivas

## Empilha anéis e liga um ao seguinte. Cada anel é um Dictionary:
##   c (centro, anel no plano XZ) ou xf (Transform3D: o eixo Y local é o eixo do loft)
##   rx, rz (ou r) | pts (PackedVector3Array explícito) | tip = true (um ponto só)
##   w   — pesos: nome do osso, {osso: peso} ou Callable(ponto) que devolve um dos dois
##   col — cor da faixa que vai deste anel até o próximo (padrão: `color`)
## Opções (o): sq (0 = elipse … 1 = quase quadrado), phase (em frações de lado), w (pesos padrão),
##   cap_start / cap_end (tampas, padrão true), mirror (duplica espelhado em X), deform (Callable(ponto)).
func loft(rings: Array, sides: int, color: Color, o: Dictionary = {}) -> void:
	var sv := pos.size()
	var si := idx.size()
	var sq: float = o.get("sq", 0.0)
	var phase: float = o.get("phase", 0.0)
	var dw: Variant = o.get("w", default_w)
	var deform: Variant = o.get("deform", null)
	var n := rings.size()
	var vid: Array = []   # por anel: {cor: PackedInt32Array}
	for i in range(n):
		var r: Dictionary = rings[i]
		var pts := _ring_positions(r, sides, sq, phase, deform)
		var w: Variant = r.get("w", dw)
		var cols: Array = []
		if i < n - 1:
			cols.append(r.get("col", color))
		if i > 0:
			var cprev: Color = (rings[i - 1] as Dictionary).get("col", color)
			if not cols.has(cprev):
				cols.append(cprev)
		var d := {}
		for cc: Color in cols:
			var ids := PackedInt32Array()
			for p in pts:
				ids.append(_vert(p, cc, w))
			d[cc] = ids
		vid.append(d)
	for i in range(n - 1):
		var cc: Color = (rings[i] as Dictionary).get("col", color)
		var a: PackedInt32Array = vid[i][cc]
		var b: PackedInt32Array = vid[i + 1][cc]
		var na := a.size()
		var nb := b.size()
		if na == 1 and nb == 1:
			continue
		if na == 1:
			for j in range(nb):
				_tri(a[0], b[(j + 1) % nb], b[j])
		elif nb == 1:
			for j in range(na):
				_tri(a[j], a[(j + 1) % na], b[0])
		else:
			for j in range(na):
				var j1 := (j + 1) % na
				_tri(a[j], b[j1], b[j])
				_tri(a[j], a[j1], b[j1])
	# tampas
	if n >= 2 and o.get("cap_start", true):
		var c0: Color = (rings[0] as Dictionary).get("col", color)
		var a0: PackedInt32Array = vid[0][c0]
		if a0.size() > 2:
			var cen := Vector3.ZERO
			for v in a0:
				cen += pos[v]
			var ci := _vert(cen / a0.size(), c0, (rings[0] as Dictionary).get("w", dw))
			for j in range(a0.size()):
				_tri(ci, a0[(j + 1) % a0.size()], a0[j])
	if n >= 2 and o.get("cap_end", true):
		var c1: Color = (rings[n - 2] as Dictionary).get("col", color)
		var b1: PackedInt32Array = vid[n - 1][c1]
		if b1.size() > 2:
			var cen2 := Vector3.ZERO
			for v in b1:
				cen2 += pos[v]
			var ci2 := _vert(cen2 / b1.size(), c1, (rings[n - 1] as Dictionary).get("w", dw))
			for j in range(b1.size()):
				_tri(ci2, b1[j], b1[(j + 1) % b1.size()])
	_finish(sv, si, o)

## Superelipsoide facetado (cabeças, mãos, cúpulas). `radii` no referencial de o.basis (eixo Y = eixo do loft).
## Opções extras: basis, sqv (quadratura do perfil vertical), from/to (0 = polo de baixo, 1 = de cima;
## para cascas e cúpulas), cols (Array de cores por faixa, de baixo para cima).
func blob(center: Vector3, radii: Vector3, sides: int, stacks: int, color: Color, o: Dictionary = {}) -> void:
	var basis: Basis = o.get("basis", Basis.IDENTITY)
	var ev := 2.0 / (2.0 + float(o.get("sqv", 0.0)) * 6.0)
	var t0: float = o.get("from", 0.0)
	var t1: float = o.get("to", 1.0)
	var cols: Array = o.get("cols", [])
	var rings: Array = []
	for i in range(stacks + 1):
		var t := lerpf(t0, t1, float(i) / stacks)
		var th := (t - 0.5) * PI
		var y := sgnpow(sin(th), ev)
		var rr := pow(maxf(cos(th), 0.0), ev)
		var xf := Transform3D(basis, center + basis * Vector3(0, y * radii.y, 0))
		var ring := {"xf": xf}
		if rr < 0.001:
			ring["tip"] = true
		else:
			ring["rx"] = radii.x * rr
			ring["rz"] = radii.z * rr
		if i < cols.size():
			ring["col"] = cols[i]
		rings.append(ring)
	loft(rings, sides, color, o)

## Caixa (opcionalmente chanfrada e afunilada). Opções extras: basis, chamfer, taper (escala do topo).
func box(center: Vector3, size: Vector3, color: Color, o: Dictionary = {}) -> void:
	var basis: Basis = o.get("basis", Basis.IDENTITY)
	var ch: float = minf(o.get("chamfer", 0.0), minf(size.x, minf(size.y, size.z)) * 0.45)
	var taper: float = o.get("taper", 1.0)
	var h := size * 0.5
	var levels: Array = [[-h.y, 1.0, 0.0], [h.y, taper, 0.0]]
	if ch > 0.0:
		levels = [[-h.y, 1.0, ch], [-h.y + ch, 1.0, 0.0], [h.y - ch, taper, 0.0], [h.y, taper, ch]]
	var rings: Array = []
	for lv: Array in levels:
		var ex: float = maxf(h.x * float(lv[1]) - float(lv[2]), 0.001)
		var ez: float = maxf(h.z * float(lv[1]) - float(lv[2]), 0.001)
		var y: float = lv[0]
		rings.append({"xf": Transform3D(basis, center), "pts": PackedVector3Array([
			Vector3(ex, y, ez), Vector3(-ex, y, ez), Vector3(-ex, y, -ez), Vector3(ex, y, -ez)])})
	loft(rings, 4, color, o)

## Tubo ao longo de um caminho (chifres, caudas, rabos de cavalo). radii: float ou Vector2 por ponto
## (0 = ponta). Opções extras: up (referência para orientar os anéis), ws (pesos por ponto), cols (cor por trecho).
func sweep(path: Array, radii: Array, sides: int, color: Color, o: Dictionary = {}) -> void:
	var up: Vector3 = o.get("up", Vector3.UP)
	var ws: Array = o.get("ws", [])
	var cols: Array = o.get("cols", [])
	var n := path.size()
	var rings: Array = []
	for i in range(n):
		var p: Vector3 = path[i]
		var tan: Vector3 = (path[mini(i + 1, n - 1)] as Vector3) - (path[maxi(i - 1, 0)] as Vector3)
		var ring := {"xf": Transform3D(basis_along(tan, up), p)}
		var rad: Variant = radii[mini(i, radii.size() - 1)]
		var rx: float = rad.x if rad is Vector2 else float(rad)
		var rz: float = rad.y if rad is Vector2 else float(rad)
		if rx <= 0.0005:
			ring["tip"] = true
		else:
			ring["rx"] = rx
			ring["rz"] = rz
		if i < ws.size():
			ring["w"] = ws[i]
		if i < cols.size():
			ring["col"] = cols[i]
		rings.append(ring)
	loft(rings, sides, color, o)

## Cone/espinho reto de `base` até `tip`.
func spike(base: Vector3, tip: Vector3, r: float, sides: int, color: Color, o: Dictionary = {}) -> void:
	sweep([base, tip], [r, 0.0], sides, color, o)

## Placa fina (capas, asas): `rows` é um Array de PackedVector3Array do mesmo tamanho. Dupla face
## (o material e o shader da horda não descartam o verso). Opções: ws (pesos por linha), mirror.
func plate(rows: Array, color: Color, o: Dictionary = {}) -> void:
	var sv := pos.size()
	var si := idx.size()
	var ws: Array = o.get("ws", [])
	var dw: Variant = o.get("w", default_w)
	var ids: Array = []
	for r in range(rows.size()):
		var line := PackedInt32Array()
		var w: Variant = ws[r] if r < ws.size() else dw
		for p: Vector3 in rows[r]:
			line.append(_vert(p, color, w))
		ids.append(line)
	for r in range(rows.size() - 1):
		var a: PackedInt32Array = ids[r]
		var b: PackedInt32Array = ids[r + 1]
		for j in range(a.size() - 1):
			_tri(a[j], b[j + 1], b[j])
			_tri(a[j], a[j + 1], b[j + 1])
	var o2 := o.duplicate()
	o2["orient"] = false
	_finish(sv, si, o2)

# ------------------------------------------------------------------ saídas

## Caixa da malha na pose de descanso (espaço do personagem).
func bounds() -> AABB:
	if pos.is_empty():
		return AABB()
	var a := AABB(pos[0], Vector3.ZERO)
	for p in pos:
		a = a.expand(p)
	return a

func _degenerate(a: Vector3, b: Vector3, c: Vector3) -> bool:
	return (c - a).cross(b - a).length_squared() < 1e-12

## Malha soldada para o bake da horda (formato de CharBake.collect_mesh), no espaço do esqueleto.
func to_src(to_skel: Transform3D) -> Dictionary:
	var remap := PackedInt32Array()
	remap.resize(pos.size())
	remap.fill(-1)
	var p2 := PackedVector3Array()
	var c2 := PackedColorArray()
	var b2 := PackedInt32Array()
	var w2 := PackedFloat32Array()
	var i2 := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if _degenerate(pos[idx[t]], pos[idx[t + 1]], pos[idx[t + 2]]):
			continue
		for k in range(3):
			var v := idx[t + k]
			if remap[v] < 0:
				remap[v] = p2.size()
				p2.append(to_skel * pos[v])
				c2.append(col[v])
				for q in range(4):
					b2.append(bones[v * 4 + q])
					w2.append(weights[v * 4 + q])
			i2.append(remap[v])
	return {"pos": p2, "bones": b2, "weights": w2, "colors": c2, "indices": i2, "full_tris": i2.size() / 3}

## Malha com skin para a cena com esqueleto: um vértice por canto de face (normais chapadas).
## skinned = false omite ossos/pesos (itens estáticos: armas, gemas, joias).
func to_array_mesh(to_skel: Transform3D, material: Material = null, skinned: bool = true) -> ArrayMesh:
	var vp := PackedVector3Array()
	var vn := PackedVector3Array()
	var vc := PackedColorArray()
	var vb := PackedInt32Array()
	var vw := PackedFloat32Array()
	for t in range(0, idx.size(), 3):
		var a := to_skel * pos[idx[t]]
		var b := to_skel * pos[idx[t + 1]]
		var c := to_skel * pos[idx[t + 2]]
		if _degenerate(pos[idx[t]], pos[idx[t + 1]], pos[idx[t + 2]]):
			continue
		var nrm := (c - a).cross(b - a).normalized()
		for k in range(3):
			var v := idx[t + k]
			vp.append([a, b, c][k])
			vn.append(nrm)
			vc.append(col[v])
			for q in range(4):
				vb.append(bones[v * 4 + q])
				vw.append(weights[v * 4 + q])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vp
	arrays[Mesh.ARRAY_NORMAL] = vn
	arrays[Mesh.ARRAY_COLOR] = vc
	if skinned:
		arrays[Mesh.ARRAY_BONES] = vb
		arrays[Mesh.ARRAY_WEIGHTS] = vw
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if material != null:
		mesh.surface_set_material(0, material)
	return mesh
