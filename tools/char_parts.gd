class_name CharParts
extends RefCounted
## Monta as peças de cada tipo de corpo a partir da receita resolvida (CharRecipe.resolve).
## As medidas dos humanoides vêm dos FBX do pacote (juntas: pélvis 1,10 · coluna 1,40 · cabeça 1,93 ·
## mãos ±0,80 × 1,75 · coxa ±0,18 × 1,20 · joelho 0,60 · pé 0,09), para as animações servirem sem ajuste.

static func build(m: CharMesh, r: Dictionary, dims: Dictionary) -> void:
	m.rng.seed = int(r.seed) * 7919 + 13
	m.jitter = 0.012 * float(r.jitter)
	match r.body:
		"quadrupede": quadruped(m, r, dims)
		"totem": totem(m, r, dims)
		"plataforma": CharPlatformer.parts(m, r)
		_: humanoid(m, r)

# ================================================================== humanoide

static func humanoid(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var tw: float = r.torso_w
	_legs(m, r)
	_torso(m, r)
	if float(r.skirt) > 0.05:
		_skirt(m, r)
	if r.belt:
		m.loft([{"c": Vector3(0, 1.36, 0), "rx": 0.25 * tw, "rz": 0.215}, {"c": Vector3(0, 1.46, 0), "rx": 0.25 * tw, "rz": 0.215}],
			8, pal.secondary, {"sq": 0.5, "w": "DEF_pelvis"})
		m.box(Vector3(0, 1.41, 0.215), Vector3(0.11, 0.12, 0.05), pal.accent, {"w": "DEF_pelvis"})
	_hands(m, r)
	var hd := _head(m, r)
	if float(r.pauldrons) > 0.05:
		var ps: float = r.pauldrons
		var pc := Vector3(0.27 * tw + 0.06, 1.84, 0.0)
		m.blob(pc, Vector3(0.21, 0.17, 0.2) * ps, 6, 3, pal.accent, {"sq": 0.3, "from": 0.42, "w": "DEF_spine", "mirror": true})
		if ps > 0.9:
			m.spike(pc + Vector3(0.05, 0.12 * ps, 0), pc + Vector3(0.22, 0.42, 0) * ps, 0.07 * ps, 4, pal.bone, {"w": "DEF_spine", "mirror": true})
	if float(r.cape) > 0.05:
		_cape(m, r)
	if float(r.horns) > 0.05:
		_horns(m, r, hd.c, hd.rad, "DEF_head")
	if float(r.ears) > 0.05:
		var es: float = r.ears
		var eb := Vector3(hd.rad.x * 0.9, hd.c.y - 0.02, hd.c.z - 0.02)
		m.sweep([eb, eb + Vector3(0.2, 0.05, -0.03) * es, eb + Vector3(0.42, 0.14, -0.08) * es], [Vector2(0.05, 0.13), Vector2(0.04, 0.09), 0.0],
			4, pal.skin, {"w": "DEF_head", "mirror": true})
	if float(r.tusks) > 0.05:
		var ts: float = r.tusks
		var tb := Vector3(hd.rad.x * 0.42, hd.c.y - hd.rad.y * 0.62, hd.c.z + hd.rad.z * 0.9)
		m.spike(tb, tb + Vector3(0.02, 0.2, 0.05) * ts, 0.045 * ts, 4, pal.bone, {"w": "DEF_head", "mirror": true})

static func _legs(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var lw: float = r.leg_w
	var x := 0.18
	var style: String = r.leg_style
	var rings: Array = []
	if style == "finas":
		var c: Color = pal.skin
		var t := 0.058 * lw
		for lv: Array in [[1.22, 1.3, "DEF_thigh_L"], [1.1, 1.0, "DEF_thigh_L"], [0.9, 1.0, "DEF_thigh_L.001"], [0.68, 1.0, "DEF_thigh_L.001"],
				[0.63, 1.7, "DEF_calf_L"], [0.56, 1.7, "DEF_calf_L"], [0.5, 0.95, "DEF_calf_L"], [0.345, 0.9, "DEF_calf_L.001"], [0.14, 0.95, "DEF_calf_L.001"],
				[0.1, 1.5, "DEF_foot_L"]]:
			rings.append({"c": Vector3(x, lv[0], 0), "r": t * float(lv[1]), "w": lv[2]})
		m.loft(rings, 6, c, {"mirror": true})
		m.box(Vector3(x, 0.05, 0.05), Vector3(0.17 * lw, 0.1, 0.3), c, {"chamfer": 0.025, "w": "DEF_foot_L", "mirror": true})
		return
	var upper: Color = pal.skin
	var boot: Color = pal.dark if style == "botas" else pal.skin
	var cuff: Color = pal.secondary
	var k := lw * (1.12 if style == "grossas" else 1.0)
	rings = [
		{"c": Vector3(x, 1.24, 0), "r": 0.125 * k, "w": "DEF_thigh_L", "col": upper},
		{"c": Vector3(x, 0.94, 0), "r": 0.15 * k, "w": "DEF_thigh_L.001", "col": cuff},
		{"c": Vector3(x, 0.92, 0), "r": 0.2 * k, "w": "DEF_thigh_L.001", "col": cuff},
		{"c": Vector3(x, 0.8, 0), "r": 0.205 * k, "w": "DEF_thigh_L.001", "col": boot},
		{"c": Vector3(x, 0.6, 0), "r": 0.2 * k, "w": "DEF_calf_L", "col": boot},
		{"c": Vector3(x, 0.345, 0.005), "r": 0.225 * k, "w": "DEF_calf_L.001", "col": boot},
		{"c": Vector3(x, 0.1, 0.015), "rx": 0.255 * k, "rz": 0.27 * k, "w": "DEF_foot_L", "col": pal.accent if style == "botas" else boot},
		{"c": Vector3(x, 0.0, 0.02), "rx": 0.265 * k, "rz": 0.285 * k, "w": "DEF_foot_L"},
	]
	if style == "grossas":
		rings[1].col = upper
		rings[2].r = 0.17 * k
		rings[2].col = upper
	m.loft(rings, 8, boot, {"sq": 0.25, "mirror": true})

static func _torso(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var tw: float = r.torso_w
	var half := {"DEF_pelvis": 0.5, "DEF_spine": 0.5}
	if r.torso_style == "costelas":
		var c: Color = pal.skin
		# bacia, coluna e três costelas
		m.box(Vector3(0, 1.14, 0), Vector3(0.44 * tw, 0.2, 0.26), c, {"chamfer": 0.05, "taper": 0.7, "w": "DEF_pelvis"})
		m.loft([{"c": Vector3(0, 1.2, -0.03), "r": 0.055, "w": "DEF_pelvis"}, {"c": Vector3(0, 1.45, -0.03), "r": 0.05, "w": half},
			{"c": Vector3(0, 1.93, -0.03), "r": 0.05, "w": "DEF_spine"}], 5, c)
		for i in range(3):
			var y := 1.56 + 0.115 * i
			var rw := (0.2 + 0.035 * i) * tw
			m.loft([{"c": Vector3(0, y - 0.035, 0.01), "rx": rw, "rz": 0.17}, {"c": Vector3(0, y + 0.035, 0.01), "rx": rw, "rz": 0.17}],
				8, c, {"sq": 0.35, "w": "DEF_spine"})
		return
	var shorts: Color = pal.dark
	var cloth: Color = pal.primary
	m.loft([
		{"c": Vector3(0, 1.0, 0), "rx": 0.19 * tw, "rz": 0.16, "w": "DEF_pelvis", "col": shorts},
		{"c": Vector3(0, 1.18, 0), "rx": 0.27 * tw, "rz": 0.21, "w": "DEF_pelvis", "col": shorts},
		{"c": Vector3(0, 1.4, 0), "rx": 0.22 * tw, "rz": 0.19, "w": half, "col": cloth},
		{"c": Vector3(0, 1.62, 0), "rx": 0.25 * tw, "rz": 0.21, "w": "DEF_spine", "col": cloth},
		{"c": Vector3(0, 1.84, 0), "rx": 0.26 * tw, "rz": 0.22, "w": "DEF_spine", "col": cloth},
		{"c": Vector3(0, 1.94, 0), "rx": 0.15 * tw, "rz": 0.13, "w": "DEF_spine"},
	], 8, cloth, {"sq": 0.5})
	if r.torso_style == "armadura":
		# peitoral e placa das costas
		m.box(Vector3(0, 1.68, 0.2), Vector3(0.36 * tw, 0.3, 0.09), pal.accent, {"chamfer": 0.035, "taper": 0.8, "w": "DEF_spine"})
		m.box(Vector3(0, 1.68, -0.2), Vector3(0.34 * tw, 0.28, 0.07), pal.accent, {"chamfer": 0.03, "w": "DEF_spine"})
		m.box(Vector3(0, 1.3, 0.2), Vector3(0.24 * tw, 0.2, 0.06), pal.accent, {"chamfer": 0.03, "taper": 0.6, "w": "DEF_pelvis"})
	else:
		# peitilho claro como o dos heróis
		m.box(Vector3(0, 1.68, 0.205), Vector3(0.2 * tw, 0.26, 0.05), pal.secondary, {"chamfer": 0.02, "taper": 0.75, "w": "DEF_spine"})

## Saia ou manto: a parte de baixo acompanha um pouco a perna do seu lado, para abrir ao andar.
static func _skirt(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var tw: float = r.torso_w
	var top := 1.44
	var hem: float = maxf(0.1, top - 0.74 * float(r.skirt))
	var n := maxi(2, int(ceil((top - hem) / 0.3)))
	var flare: float = 0.1 + 0.17 * float(r.skirt)
	var tat: float = r.tatter
	var rings: Array = []
	for i in range(n + 1):
		var t := float(i) / n
		var y := lerpf(top, hem, t)
		var follow := t * 0.6
		var w := func(p: Vector3) -> Dictionary:
			if follow < 0.01:
				return {"DEF_pelvis": 1.0}
			var bl := "DEF_thigh_L.001" if p.y > 0.6 else "DEF_calf_L"
			var br := "DEF_thigh_R.001" if p.y > 0.6 else "DEF_calf_R"
			var s := clampf(p.x / 0.2, -1.0, 1.0) * 0.5 + 0.5
			return {"DEF_pelvis": 1.0 - follow, bl: follow * s, br: follow * (1.0 - s)}
		var ring := {"c": Vector3(0, y, 0), "rx": 0.24 * tw + flare * pow(t, 0.8) + 0.02, "rz": 0.21 + flare * pow(t, 0.8) * 0.9, "w": w,
			"col": pal.primary if i < n - 1 else pal.secondary}
		rings.append(ring)
	# barra rasgada: sobe alguns pontos da última volta
	var deform := func(p: Vector3) -> Vector3:
		if p.y < hem + 0.02 and tat > 0.0:
			p.y += m.rng.randf() * tat * 0.22
		return p
	m.loft(rings, 10, pal.primary, {"sq": 0.15, "cap_start": false, "cap_end": false, "deform": deform})

static func _hands(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var s: float = r.hand_size
	var b := Vector3(0.8, 1.75, 0.0)
	var along_x := Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1))   # eixo do loft = +X
	var o := {"w": "DEF_hand_L", "mirror": true}
	match r.hand_style:
		"garra":
			m.blob(b + Vector3(0.13 * s, -0.03, 0.03), Vector3(0.11, 0.15, 0.17) * s, 6, 3, pal.skin, {"basis": along_x, "sq": 0.4, "w": "DEF_hand_L", "mirror": true})
			for i in range(3):
				var z := (i - 1) * 0.11 * s + 0.03
				var base := b + Vector3(0.22 * s, -0.03, z)
				m.sweep([base, base + Vector3(0.14, -0.01, 0.0) * s, base + Vector3(0.26, -0.1, 0.0) * s], [0.05 * s, 0.04 * s, 0.0], 4, pal.bone, o)
			m.spike(b + Vector3(0.1 * s, -0.03, 0.17 * s), b + Vector3(0.2 * s, -0.08, 0.34 * s), 0.045 * s, 4, pal.bone, o)
		"osso":
			m.box(b + Vector3(0.1 * s, -0.03, 0.03), Vector3(0.17, 0.07, 0.24) * s, pal.skin, {"chamfer": 0.02, "w": "DEF_hand_L", "mirror": true})
			for i in range(4):
				var z2 := (i - 1.5) * 0.065 * s + 0.03
				m.box(b + Vector3(0.28 * s, -0.045, z2), Vector3(0.2 * s, 0.05 * s, 0.045 * s), pal.skin,
					{"basis": Basis(Vector3(0, 0, 1), -0.25), "w": "DEF_hand_L", "mirror": true})
			m.box(b + Vector3(0.12 * s, -0.04, 0.2 * s), Vector3(0.05, 0.05, 0.14) * s, pal.skin, o)
		_:
			# luva: palma arredondada, polegar e punho
			m.blob(b + Vector3(0.19 * s, -0.035, 0.05), Vector3(0.115, 0.2, 0.2) * s, 6, 4, pal.skin, {"basis": along_x, "sq": 0.5, "sqv": 0.3, "w": "DEF_hand_L", "mirror": true})
			m.blob(b + Vector3(0.14 * s, -0.04, 0.22 * s), Vector3(0.065, 0.06, 0.1) * s, 5, 2, pal.skin, o)
			m.loft([{"xf": Transform3D(along_x, b + Vector3(-0.03 * s, -0.035, 0.04)), "rx": 0.1 * s, "rz": 0.15 * s},
				{"xf": Transform3D(along_x, b + Vector3(0.07 * s, -0.035, 0.04)), "rx": 0.115 * s, "rz": 0.175 * s}], 6, pal.dark, {"sq": 0.4, "w": "DEF_hand_L", "mirror": true})

## Devolve {c: centro da cabeça, rad: raios}.
static func _head(m: CharMesh, r: Dictionary) -> Dictionary:
	var pal: Dictionary = r.pal
	var hs: float = r.head_size
	var shape: String = r.head_shape
	var rad := Vector3(0.37, 0.36, 0.34) * hs
	var sq := 0.45
	if shape == "quadrada":
		rad = Vector3(0.36, 0.31, 0.33) * hs
		sq = 0.8
	elif shape == "caveira":
		rad = Vector3(0.34, 0.3, 0.33) * hs
	var c := Vector3(0, 1.93 + rad.y * 0.9, 0.02)
	var hw := "DEF_head"
	var o := {"w": hw}
	if shape == "caveira":
		c.y += 0.1 * hs
		m.blob(c, rad, 8, 5, pal.skin, {"sq": 0.35, "sqv": 0.25, "w": hw})
		# maxilar com uma fileira de dentes
		m.box(Vector3(0, c.y - rad.y - 0.02 * hs, c.z + 0.08 * hs), Vector3(0.36, 0.17, 0.34) * hs, pal.skin, {"chamfer": 0.04 * hs, "taper": 1.15, "w": hw})
		m.box(Vector3(0, c.y - rad.y + 0.045 * hs, c.z + 0.25 * hs), Vector3(0.3, 0.05, 0.03) * hs, pal.dark, o)
	else:
		m.blob(c, rad, 8, 5, pal.skin, {"sq": sq, "sqv": 0.35 if shape == "redonda" else 0.6, "w": hw})
	var fz := c.z + rad.z * 0.98
	var eye_y := c.y - rad.y * 0.08
	match r.face:
		"olhos":
			m.box(Vector3(0.13 * hs, eye_y, fz), Vector3(0.07, 0.2, 0.04) * hs, pal.dark, {"w": hw, "mirror": true})
		"brilho":
			m.box(Vector3(0.14 * hs, eye_y, fz), Vector3(0.13, 0.085, 0.04) * hs, pal.glow, {"w": hw, "mirror": true, "basis": Basis(Vector3(0, 0, 1), 0.3)})
		"caveira":
			m.blob(Vector3(0.14 * hs, eye_y, fz - 0.01), Vector3(0.095, 0.03, 0.105) * hs, 6, 2, pal.dark,
				{"basis": Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)), "w": hw, "mirror": true})
			m.box(Vector3(0.14 * hs, eye_y, fz + 0.025 * hs), Vector3(0.05, 0.05, 0.02) * hs, pal.glow, {"w": hw, "mirror": true})
			m.spike(Vector3(0, eye_y - 0.2 * hs, fz - 0.02), Vector3(0, eye_y - 0.1 * hs, fz + 0.035 * hs), 0.05 * hs, 3, pal.dark, o)
		"mascara":
			m.box(Vector3(0, c.y - rad.y * 0.1, fz), Vector3(0.52, 0.56, 0.07) * hs, pal.bone, {"chamfer": 0.03 * hs, "taper": 0.8, "w": hw})
			m.box(Vector3(0.12 * hs, eye_y + 0.02, fz + 0.035 * hs), Vector3(0.11, 0.05, 0.02) * hs, pal.dark, {"w": hw, "mirror": true})
			m.box(Vector3(0, eye_y - 0.16 * hs, fz + 0.035 * hs), Vector3(0.035, 0.14, 0.02) * hs, pal.dark, o)
		"visor":
			m.box(Vector3(0, eye_y, fz), Vector3(0.5, 0.13, 0.05) * hs, pal.dark, o)
			m.box(Vector3(0.12 * hs, eye_y, fz + 0.03 * hs), Vector3(0.1, 0.05, 0.02) * hs, pal.glow, {"w": hw, "mirror": true})

	# ---- cabelo e chapelaria: cascas ao longo de Z abertas na frente (emolduram o rosto)
	var shell := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))   # eixo do loft = +Z
	var gear: String = r.headgear
	var hair: String = r.hair
	if hair != "nenhum" and gear != "capuz" and gear != "elmo":
		var fringe := func(p: Vector3) -> Vector3:
			# franja: o alto da borda da frente desce sobre a testa
			if p.z > c.z + rad.z * 0.55 and p.y > c.y + rad.y * 0.2:
				p.z = c.z + rad.z * 1.06
				p.y = maxf(p.y - rad.y * 0.12, c.y + rad.y * 0.3)
			return p
		m.blob(c + Vector3(0, rad.y * 0.06, -rad.z * 0.04), Vector3(rad.x * 1.1, rad.z * 1.12, rad.y * 1.1), 8, 5, pal.hair,
			{"basis": shell, "sq": sq, "sqv": 0.3, "to": 0.76, "cap_end": false, "w": hw, "deform": fringe})
		var back := Vector3(0, c.y + rad.y * 0.2, c.z - rad.z * 1.0)
		if hair == "rabo":
			m.sweep(CharMesh.bez(back + Vector3(0, 0.15, 0.05) * hs, back + Vector3(0, 0.25, -0.4) * hs, back + Vector3(0, -0.5, -0.35) * hs, 4),
				[0.1 * hs, 0.15 * hs, 0.14 * hs, 0.1 * hs, 0.0], 6, pal.hair, {"w": hw, "up": Vector3.RIGHT})
		elif hair == "longo":
			m.sweep([back + Vector3(0, 0.05, 0.1) * hs, back + Vector3(0, -0.3, -0.03) * hs, back + Vector3(0, -0.62, -0.02) * hs, back + Vector3(0, -0.85, 0.02) * hs],
				[Vector2(0.3, 0.14) * hs, Vector2(0.33, 0.12) * hs, Vector2(0.28, 0.09) * hs, 0.0], 6, pal.hair,
				{"ws": [hw, hw, {"DEF_head": 0.5, "DEF_spine": 0.5}, "DEF_spine"], "up": Vector3.FORWARD})
	var top_y := c.y + rad.y
	match gear:
		"capuz":
			var pull := func(p: Vector3) -> Vector3:
				# bico do capuz: o fundo sobe e recua
				var k := clampf((c.z - p.z) / rad.z - 0.3, 0.0, 1.0)
				if p.y > c.y:
					p.y += k * 0.16 * hs
					p.z -= k * 0.1 * hs
				return p
			m.blob(c + Vector3(0, rad.y * 0.04, -rad.z * 0.02), Vector3(rad.x * 1.17, rad.z * 1.2, rad.y * 1.17), 8, 5, pal.primary,
				{"basis": shell, "sq": sq * 0.7, "sqv": 0.2, "to": 0.74, "cap_end": false, "w": hw, "deform": pull})
			# gola sobre os ombros
			m.loft([{"c": Vector3(0, 1.8, 0), "rx": 0.36 * float(r.torso_w), "rz": 0.3, "w": "DEF_spine"}, {"c": Vector3(0, 1.97, 0), "rx": 0.2, "rz": 0.19, "w": "DEF_spine"}],
				8, pal.primary, {"sq": 0.3, "cap_start": false})
		"elmo":
			m.blob(c + Vector3(0, rad.y * 0.05, -rad.z * 0.02), Vector3(rad.x * 1.14, rad.z * 1.16, rad.y * 1.13), 8, 5, pal.accent,
				{"basis": shell, "sq": sq, "sqv": 0.3, "to": 0.72, "cap_end": false, "w": hw})
			# crista e protetor do nariz
			m.box(Vector3(0, top_y + 0.07 * hs, c.z - 0.03), Vector3(0.07, 0.14, 0.62) * hs, pal.secondary, {"chamfer": 0.02, "w": hw})
			m.box(Vector3(0, c.y + rad.y * 0.25, fz + 0.01), Vector3(0.07, 0.34, 0.06) * hs, pal.accent, o)
		"chapeu":
			var by := top_y - 0.14 * hs
			var bc: Color = pal.primary
			m.loft([{"c": Vector3(0, by - 0.03, 0), "r": 0.8 * hs, "w": hw}, {"c": Vector3(0, by + 0.04, 0), "r": 0.72 * hs, "w": hw, "col": pal.accent},
				{"c": Vector3(0, by + 0.07, 0), "r": 0.36 * hs, "w": hw, "col": pal.accent}, {"c": Vector3(0, by + 0.2, 0), "r": 0.31 * hs, "w": hw}], 10, bc)
			m.sweep(CharMesh.bez(Vector3(0, by + 0.2, 0), Vector3(0, by + 0.75 * hs, 0.02), Vector3(0, by + 0.82 * hs, -0.3 * hs), 3),
				[0.31 * hs, 0.2 * hs, 0.1 * hs, 0.0], 8, bc, {"w": hw, "up": Vector3.FORWARD, "cap_start": false})
		"coroa":
			var cy := top_y - 0.1 * hs
			m.loft([{"c": Vector3(0, cy, 0), "r": rad.x * 0.86, "w": hw}, {"c": Vector3(0, cy + 0.12 * hs, 0), "r": rad.x * 0.92, "w": hw}], 8, pal.accent, {"sq": sq * 0.6})
			for i in range(5):
				var a := -PI * 0.5 + (i - 2) * 0.62
				var p := Vector3(cos(a) * rad.x * 0.86, cy + 0.1 * hs, -sin(a) * rad.x * 0.86)
				m.spike(p, p + Vector3(cos(a) * 0.06, 0.24 * hs, -sin(a) * 0.06), 0.07 * hs, 4, pal.accent, o)
	return {"c": c, "rad": rad}

static func _horns(m: CharMesh, r: Dictionary, c: Vector3, rad: Vector3, bone: String) -> void:
	var pal: Dictionary = r.pal
	var s: float = r.horns
	var b := c + Vector3(rad.x * 0.72, rad.y * 0.62, 0.0)
	var path: Array
	match r.horn_style:
		"frente":
			b = c + Vector3(rad.x * 0.85, rad.y * 0.35, rad.z * 0.1)
			path = CharMesh.bez(b, b + Vector3(0.42, 0.05, 0.05) * s, b + Vector3(0.5, 0.2, 0.5) * s, 4)
		"carneiro":
			b = c + Vector3(rad.x * 0.8, rad.y * 0.5, -rad.z * 0.1)
			path = [b, b + Vector3(0.2, 0.16, -0.14) * s, b + Vector3(0.36, 0.0, -0.26) * s, b + Vector3(0.36, -0.24, -0.08) * s, b + Vector3(0.3, -0.24, 0.16) * s, b + Vector3(0.34, -0.08, 0.26) * s]
		_:
			path = CharMesh.bez(b, b + Vector3(0.3, 0.12, 0.0) * s, b + Vector3(0.3, 0.52, 0.04) * s, 4)
	var radii: Array = []
	for i in range(path.size()):
		radii.append(0.095 * s * (1.0 - float(i) / (path.size() - 1)))
	m.sweep(path, radii, 5, pal.bone, {"w": bone, "mirror": true})

static func _cape(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var tw: float = r.torso_w
	var length: float = 1.5 * float(r.cape)
	var tat: float = r.tatter
	var cols := 7
	var nrows := maxi(3, int(ceil(length / 0.32)) + 1)
	var rows: Array = []
	var ws: Array = []
	for j in range(nrows):
		var t := float(j) / (nrows - 1)
		var line := PackedVector3Array()
		var half := lerpf(0.3 * tw + 0.03, 0.3 * tw + 0.16 + 0.12 * float(r.cape), t)
		for i in range(cols):
			var u := float(i) / (cols - 1) * 2.0 - 1.0
			var y := 1.93 - length * t
			var z := -0.23 - 0.24 * pow(t, 0.8) * float(r.cape) + 0.1 * u * u * (1.0 - 0.5 * t)
			if j == nrows - 1 and tat > 0.0:
				y += m.rng.randf() * tat * 0.34 * length * (0.4 + 0.6 * float(i % 2))
			elif j > 0:
				z += m.rng.randf_range(-0.015, 0.015)
			line.append(Vector3(u * half, y, z))
		rows.append(line)
		ws.append("DEF_spine" if t < 0.45 else {"DEF_spine": 0.6, "DEF_pelvis": 0.4})
	m.plate(rows, pal.secondary, {"ws": ws})
	# fecho no pescoço
	m.loft([{"c": Vector3(0, 1.86, -0.02), "rx": 0.3 * tw, "rz": 0.27, "w": "DEF_spine"}, {"c": Vector3(0, 1.97, -0.01), "rx": 0.21 * tw, "rz": 0.2, "w": "DEF_spine"}],
		8, pal.secondary, {"sq": 0.3, "cap_start": false})

# ================================================================== quadrúpede

static func quadruped(m: CharMesh, r: Dictionary, d: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var h: float = d.h
	var hl: float = d.hl
	var rx: float = d.rx
	var ry: float = d.ry
	var lx: float = d.lx
	var leg: float = d.leg
	var hs: float = d.hs
	var along_z := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))   # eixo do loft = +Z
	var mid := {"DEF_hips": 0.5, "DEF_chest": 0.5}
	# ---- tronco: da garupa ao peito, mais alto nos ombros
	var body: Array = []
	for lv: Array in [[-hl - 0.22, 0.35, 0.05, "DEF_hips"], [-hl * 0.75, 0.88, 0.02, "DEF_hips"], [-hl * 0.2, 0.9, 0.0, mid], [hl * 0.35, 1.0, 0.03, "DEF_chest"],
			[hl * 0.85, 1.02, 0.07, "DEF_chest"], [hl + 0.2, 0.6, 0.1, "DEF_chest"]]:
		var k: float = lv[1]
		body.append({"xf": Transform3D(along_z, Vector3(0, h + float(lv[2]) * ry * 2.0, lv[0])), "rx": rx * k, "rz": ry * k, "w": lv[3]})
	m.loft(body, 8, pal.skin, {"sq": 0.35})
	# ---- pernas: coxa grossa, canela e casco
	for fore in [true, false]:
		var z := hl * 0.62 * (1.0 if fore else -1.0)
		var n := "fore" if fore else "hind"
		var up := "DEF_%s_up_L" % n
		var low := "DEF_%s_low_L" % n
		var top := h - ry * 0.1
		var thick := 0.19 * float(r.q_bulk) * (1.0 if fore else 1.12)
		m.loft([
			{"c": Vector3(lx, top, z), "rx": thick, "rz": thick * 1.2, "w": up},
			{"c": Vector3(lx, leg * 0.5, z), "r": thick * 0.72, "w": low},
			{"c": Vector3(lx, 0.16, z), "r": thick * 0.6, "w": low, "col": pal.dark},
			{"c": Vector3(lx, 0.14, z + 0.01), "r": thick * 0.82, "w": low, "col": pal.dark},
			{"c": Vector3(lx, 0.0, z + 0.02), "r": thick * 0.9, "w": low},
		], 6, pal.skin, {"sq": 0.2, "mirror": true})
	# ---- cabeça grande, focinho, olhos
	var hc: Vector3 = d.head_c
	var hrad := Vector3(0.36, 0.33, 0.36) * hs
	var hw := "DEF_head"
	m.blob(hc, hrad, 8, 4, pal.skin, {"sq": 0.5, "sqv": 0.4, "w": hw})
	var sn: float = r.q_snout
	var sc := hc + Vector3(0, -hrad.y * 0.35, hrad.z * 0.75 + 0.1 * sn)
	m.box(sc, Vector3(0.36 * hs, 0.26 * hs, 0.34 * sn * hs), pal.secondary, {"chamfer": 0.05 * hs, "w": hw})
	m.box(sc + Vector3(0, 0.05 * hs, 0.17 * sn * hs), Vector3(0.2, 0.09, 0.04) * hs, pal.dark, {"w": hw})
	var eye_col: Color = pal.glow if r.face == "brilho" else pal.dark
	if r.face != "nenhum":
		m.box(hc + Vector3(hrad.x * 0.62, hrad.y * 0.18, hrad.z * 0.88), Vector3(0.12, 0.085, 0.05) * hs, eye_col,
			{"w": hw, "mirror": true, "basis": Basis(Vector3(0, 0, 1), 0.35)})
	if float(r.tusks) > 0.05:
		var ts: float = r.tusks
		var tb := sc + Vector3(0.15 * hs, -0.05 * hs, 0.1 * sn * hs)
		m.sweep([tb, tb + Vector3(0.07, 0.1, 0.1) * ts * hs, tb + Vector3(0.06, 0.3, 0.1) * ts * hs], [0.055 * ts * hs, 0.045 * ts * hs, 0.0], 4, pal.bone, {"w": hw, "mirror": true})
	if float(r.horns) > 0.05:
		_horns(m, r, hc, hrad, hw)
	if float(r.ears) > 0.05:
		var es: float = r.ears
		var eb := hc + Vector3(hrad.x * 0.8, hrad.y * 0.55, -hrad.z * 0.3)
		m.sweep([eb, eb + Vector3(0.16, 0.12, -0.04) * es, eb + Vector3(0.3, 0.3, -0.1) * es], [Vector2(0.05, 0.12), Vector2(0.04, 0.08), 0.0], 4, pal.skin, {"w": hw, "mirror": true})
	# ---- juba (gola de pontas em volta do pescoço)
	if float(r.q_mane) > 0.05:
		var ms: float = r.q_mane
		var nc := Vector3(0, h + ry * 0.2, hl + 0.05)
		for i in range(7):
			var a := PI * (i / 6.0)
			var dir := Vector3(cos(a), sin(a) * 0.9 + 0.2, -0.35)
			var p := nc + Vector3(cos(a) * rx * 0.85, sin(a) * ry * 0.85, 0)
			m.spike(p - dir * 0.05, p + dir * 0.36 * ms, 0.15 * ms, 4, pal.hair, {"w": "DEF_chest" if i % 2 == 0 else "DEF_neck"})
	# ---- espinhos no dorso
	if float(r.q_spikes) > 0.05:
		var ss: float = r.q_spikes
		for i in range(5):
			var t := i / 4.0
			var z2 := lerpf(hl * 0.75, -hl * 0.9, t)
			var y2 := h + ry * (0.98 - 0.12 * t)
			m.spike(Vector3(0, y2 - 0.06, z2), Vector3(0, y2 + 0.3 * ss * (1.0 - 0.35 * t), z2 - 0.14 * ss), 0.1 * ss, 4, pal.bone,
				{"w": "DEF_chest" if t < 0.4 else ("DEF_hips" if t > 0.6 else mid)})
	# ---- cauda com tufo
	if float(r.q_tail) > 0.05:
		var tl: float = r.q_tail
		var t0 := Vector3(0, h + ry * 0.5, -hl - 0.12)
		var t1 := t0 + Vector3(0, 0.22, -0.3) * tl
		var t2 := t1 + Vector3(0, 0.26, -0.26) * tl
		m.sweep([t0, t1, t2, t2 + Vector3(0, 0.2, -0.12) * tl], [0.075, 0.055, 0.1 * tl, 0.0], 5, pal.skin,
			{"ws": ["DEF_hips", "DEF_tail", "DEF_tail.001", "DEF_tail.001"], "cols": [pal.skin, pal.skin, pal.hair], "up": Vector3.RIGHT})

# ================================================================== totem

static func totem(m: CharMesh, r: Dictionary, d: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var w: float = d.w
	var th: float = d.tier_h
	var tiers: int = d.tiers
	var stone: Color = pal.primary
	var stone2: Color = pal.secondary
	var o := {"w": "root"}
	# base em dois degraus
	m.box(Vector3(0, 0.07, 0), Vector3(w * 2.5, 0.14, w * 2.5), stone2, {"chamfer": 0.04, "w": "root"})
	m.box(Vector3(0, 0.21, 0), Vector3(w * 2.0, 0.14, w * 2.0), stone, {"chamfer": 0.04, "w": "root"})
	for i in range(tiers):
		var y := 0.28 + th * (i + 0.5)
		var k := 1.0 - 0.07 * i + m.rng.randf_range(-0.04, 0.04)
		var turn := Basis(Vector3.UP, m.rng.randf_range(-0.09, 0.09))
		var bw := w * 1.5 * k
		var col: Color = stone if i % 2 == 0 else stone2
		m.box(Vector3(m.rng.randf_range(-0.02, 0.02), y, 0), Vector3(bw, th * 0.96, bw * 0.92), col, {"chamfer": 0.06, "taper": 0.9, "basis": turn, "w": "root"})
		# rosto entalhado: olhos que brilham e boca
		var fz := bw * 0.46
		var eb := turn * Vector3(bw * 0.2, th * 0.14, fz)
		m.box(Vector3(eb.x, y + eb.y, eb.z), Vector3(bw * 0.2, th * 0.17, 0.06), pal.glow, {"basis": turn * Basis(Vector3(0, 0, 1), 0.25), "w": "root"})
		eb = turn * Vector3(-bw * 0.2, th * 0.14, fz)
		m.box(Vector3(eb.x, y + eb.y, eb.z), Vector3(bw * 0.2, th * 0.17, 0.06), pal.glow, {"basis": turn * Basis(Vector3(0, 0, 1), -0.25), "w": "root"})
		var mb := turn * Vector3(0, -th * 0.2, fz)
		m.box(Vector3(mb.x, y + mb.y, mb.z), Vector3(bw * 0.46, th * 0.13, 0.06), pal.dark, {"basis": turn, "w": "root"})
		if i % 2 == 1 or tiers == 2:
			for t in range(3):
				var tp := turn * Vector3((t - 1) * bw * 0.14, -th * 0.2, fz + 0.02)
				m.spike(Vector3(tp.x, y + tp.y + th * 0.06, tp.z), Vector3(tp.x, y + tp.y - th * 0.07, tp.z + 0.02), 0.035, 3, pal.bone, o)
	# asas / chifres no andar de cima
	if float(r.t_wings) > 0.05:
		var ws: float = r.t_wings
		var wy := 0.28 + th * (tiers - 0.5)
		var b := Vector3(w * 0.66, wy, 0)
		m.sweep([b, b + Vector3(0.38, 0.06, 0) * ws, b + Vector3(0.62, 0.4, 0) * ws, b + Vector3(0.56, 0.78, 0) * ws],
			[Vector2(0.14, 0.19), Vector2(0.12, 0.16), Vector2(0.08, 0.1), 0.0], 5, pal.bone, {"w": "root", "mirror": true, "up": Vector3.FORWARD})
	# tampo e topo flutuante
	var top: float = d.top
	m.box(Vector3(0, top + 0.05, 0), Vector3(w * 1.25, 0.1, w * 1.25), stone2, {"chamfer": 0.03, "w": "root"})
	var oc: Vector3 = d.orb
	match r.t_top:
		"cristal":
			m.loft([{"c": oc - Vector3(0, 0.34, 0), "tip": true}, {"c": oc, "r": 0.21}, {"c": oc + Vector3(0, 0.42, 0), "tip": true}], 4, pal.glow, {"w": "DEF_orb"})
			for i in range(4):
				var a := TAU * i / 4.0 + 0.4
				var p := oc + Vector3(cos(a) * 0.42, -0.05, sin(a) * 0.42)
				m.loft([{"c": p - Vector3(0, 0.11, 0), "tip": true}, {"c": p, "r": 0.06}, {"c": p + Vector3(0, 0.14, 0), "tip": true}], 4, pal.accent, {"w": "DEF_orb"})
		"orbe":
			m.blob(oc, Vector3(0.25, 0.25, 0.25), 6, 4, pal.glow, {"w": "DEF_orb"})
			m.loft([{"c": oc - Vector3(0, 0.03, 0), "r": 0.4}, {"c": oc + Vector3(0, 0.03, 0), "r": 0.4}], 8, pal.accent, {"w": "DEF_orb"})
