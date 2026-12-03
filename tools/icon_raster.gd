class_name IconRaster
extends RefCounted
## Rasterizador de ícones em software: desenha uma malha low-poly (triângulos com cor chapada) numa Image
## com fundo transparente, sombreamento por face, supersampling e contorno escuro. Não usa a GPU, então
## funciona com --headless (o ícone sai igual na ferramenta, no teste e na linha de comando).

const OUTLINE := Color(0.05, 0.045, 0.06, 0.95)
const LIGHT := Vector3(-0.45, 0.75, 0.55)

## pos/idx/col: vértices, índices e cores (a cor do primeiro vértice pinta a face).
## view: rotação aplicada ao modelo (câmera ortográfica olhando para −Z).
## unlit: cores que não recebem sombra (brilho de gemas, olhos).
static func render(pos: PackedVector3Array, idx: PackedInt32Array, col: PackedColorArray, view: Basis,
		size: int = 128, ss: int = 2, unlit: Array = [], margin: float = 0.1) -> Image:
	var W := size * ss
	var vp := PackedVector3Array()
	vp.resize(pos.size())
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in range(pos.size()):
		var p := view * pos[i]
		vp[i] = p
		lo = lo.min(Vector2(p.x, p.y))
		hi = hi.max(Vector2(p.x, p.y))
	var span := maxf(hi.x - lo.x, hi.y - lo.y)
	if span <= 0.0:
		return Image.create(size, size, false, Image.FORMAT_RGBA8)
	var sc := W * (1.0 - 2.0 * margin) / span
	var mid := (lo + hi) * 0.5
	var off := Vector2(W, W) * 0.5
	var sx := PackedFloat32Array()
	var sy := PackedFloat32Array()
	sx.resize(vp.size())
	sy.resize(vp.size())
	for i in range(vp.size()):
		sx[i] = (vp[i].x - mid.x) * sc + off.x
		sy[i] = off.y - (vp[i].y - mid.y) * sc
	var depth := PackedFloat32Array()
	depth.resize(W * W)
	depth.fill(-INF)
	var cr := PackedFloat32Array()
	var cg := PackedFloat32Array()
	var cb := PackedFloat32Array()
	cr.resize(W * W)
	cg.resize(W * W)
	cb.resize(W * W)
	var L := LIGHT.normalized()
	for t in range(0, idx.size(), 3):
		var i0 := idx[t]
		var i1 := idx[t + 1]
		var i2 := idx[t + 2]
		var n := (vp[i1] - vp[i0]).cross(vp[i2] - vp[i0])
		if n.length_squared() < 1e-14:
			continue
		n = n.normalized()
		if n.z < 0.0:
			n = -n
		var base := col[i0]
		var c: Color
		if unlit.has(base):
			c = base.lightened(0.08)
		else:
			var k := 0.5 + 0.62 * maxf(0.0, n.dot(L)) + 0.1 * n.z
			c = Color(base.r * k, base.g * k, base.b * k)
		var x0 := sx[i0]
		var y0 := sy[i0]
		var x1 := sx[i1]
		var y1 := sy[i1]
		var x2 := sx[i2]
		var y2 := sy[i2]
		var area := (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
		if absf(area) < 1e-6:
			continue
		var minx := maxi(0, int(floor(minf(x0, minf(x1, x2)))))
		var maxx := mini(W - 1, int(ceil(maxf(x0, maxf(x1, x2)))))
		var miny := maxi(0, int(floor(minf(y0, minf(y1, y2)))))
		var maxy := mini(W - 1, int(ceil(maxf(y0, maxf(y1, y2)))))
		var z0 := vp[i0].z
		var z1 := vp[i1].z
		var z2 := vp[i2].z
		var inv := 1.0 / area
		for py in range(miny, maxy + 1):
			var fy := py + 0.5
			for px in range(minx, maxx + 1):
				var fx := px + 0.5
				var w0 := ((x1 - fx) * (y2 - fy) - (x2 - fx) * (y1 - fy)) * inv
				var w1 := ((x2 - fx) * (y0 - fy) - (x0 - fx) * (y2 - fy)) * inv
				var w2 := 1.0 - w0 - w1
				if w0 < 0.0 or w1 < 0.0 or w2 < 0.0:
					continue
				var z := w0 * z0 + w1 * z1 + w2 * z2
				var o := py * W + px
				if z > depth[o]:
					depth[o] = z
					cr[o] = c.r
					cg[o] = c.g
					cb[o] = c.b
	# reduz o supersampling
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var inv_n := 1.0 / float(ss * ss)
	for y in range(size):
		for x in range(size):
			var r := 0.0
			var g := 0.0
			var b := 0.0
			var a := 0.0
			for dy in range(ss):
				for dx in range(ss):
					var o2 := (y * ss + dy) * W + x * ss + dx
					if depth[o2] > -INF:
						r += cr[o2]
						g += cg[o2]
						b += cb[o2]
						a += 1.0
			if a > 0.0:
				img.set_pixel(x, y, Color(r / a, g / a, b / a, a * inv_n))
	# contorno: pixels vazios encostados no desenho
	var out := img.duplicate() as Image
	for y in range(size):
		for x in range(size):
			if img.get_pixel(x, y).a >= 0.5:
				continue
			var near := false
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var qx := x + dx
					var qy := y + dy
					if qx >= 0 and qy >= 0 and qx < size and qy < size and img.get_pixel(qx, qy).a >= 0.5:
						near = true
			if near:
				var cur := img.get_pixel(x, y)
				out.set_pixel(x, y, cur.blend(OUTLINE) if cur.a > 0.0 else OUTLINE)
	return out
