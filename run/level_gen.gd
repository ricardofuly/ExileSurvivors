class_name LevelGen
extends RefCounted
## Geração procedural de níveis (GDD §16.4): cada bioma tem seu algoritmo de layout sobre a grade
## caminhável de 48×48 células (2 m). Tudo sai de uma semente: mesma semente = mesmo mapa.
##
##   ruinas      bosques e afloramentos orgânicos (ruído com domain warp + autômato celular), salas
##               em ruína em pontos de Poisson tomadas pelo mato, clareiras e trilhas sinuosas
##   pantano     bosques densos suavizados, lagoas de margem irregular (círculos sobrepostos) nas
##               partes baixas, clareiras e trilhas por agente
##   catacumbas  cavernas por autômato celular sobre ruído distorcido, salões com grupos de colunas
##   deserto     cristas de pedra (ruído ridged distorcido), mesas em bolha, quase tudo aberto
##   abismo      ilha de borda irregular cercada de vazio, fendas sinuosas e aglomerados de cristal
## Técnicas: ruído fBm com domain warp, autômato celular, amostragem de Poisson, caminho por agente
## (drunkard walk guiado), bolhas de contorno deformado; no fim, validação de espaço livre e de
## conectividade (flood fill + corredores) — mesma semente, mesmo mapa.
##
## Saída (Dictionary): kind (PackedByteArray por célula), blocked, props (Array de dicts para a arena
## desenhar), ponds [{x, z, r}], e os mapas do chão em MAP_RES×MAP_RES: path, grass, wet, stone, void.
## decor: enfeites que não bloqueiam (flores, samambaias, arbustos, cogumelos, pedrinhas, lajes de
## caminho…), por tipo genérico; a arena escolhe o modelo do kit de natureza de cada bioma.

const GW := 48
const CELL := 2.0
const HALF := 48.0
const MAP_RES := 192          # 0,5 m por texel

const FREE := 0
const WALL := 1
const PILLAR := 2
const ROCK := 3
const TREE := 4
const VOID := 5
const CRYSTAL := 6

var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var noise2 := FastNoiseLite.new()
var warp := FastNoiseLite.new()     # ruído com domain warp (formas orgânicas)
var kind := PackedByteArray()
var road := PackedByteArray()      # 1 = estrada (por célula)
var floor_ := PackedByteArray()    # 1 = piso de pedra (interior de ruína / catacumba)
var ponds: Array = []
var biome_id := "ruinas"

func generate(seed_value: int, biome: String, dense: bool = false) -> Dictionary:
	biome_id = biome
	rng.seed = seed_value
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.035
	noise2.seed = seed_value + 977
	noise2.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise2.frequency = 0.09
	kind.resize(GW * GW)
	kind.fill(FREE)
	road.resize(GW * GW)
	road.fill(0)
	floor_.resize(GW * GW)
	floor_.fill(0)
	ponds.clear()

	match biome:
		"pantano":
			_gen_swamp()
		"catacumbas":
			_gen_catacombs()
		"deserto":
			_gen_desert()
		"abismo":
			_gen_abyss()
		_:
			_gen_ruins(dense)
	if dense and biome != "catacumbas":
		_scatter(ROCK, 40, 0.0)

	# espaço mínimo para a horda (clareiras extras onde estiver fechado), centro livre e tudo ligado
	_ensure_free(0.36 if biome == "abismo" else (0.68 if biome == "catacumbas" else 0.6))
	_clear_center(5)
	_connect()
	var blocked := PackedByteArray()
	blocked.resize(GW * GW)
	for i in range(GW * GW):
		blocked[i] = 1 if kind[i] != FREE else 0
	var out := {"kind": kind, "blocked": blocked, "ponds": ponds, "props": _props(), "seed": seed_value}
	out.merge(_ground_maps())
	return out

# ------------------------------------------------------------------ utilitários de grade
func _i(x: int, z: int) -> int:
	return z * GW + x

func _in(x: int, z: int) -> bool:
	return x >= 0 and z >= 0 and x < GW and z < GW

func _kget(x: int, z: int) -> int:
	return kind[_i(x, z)] if _in(x, z) else WALL

func _kset(x: int, z: int, k: int) -> void:
	# borda externa fica livre: os muros da arena já fecham o mapa (exceto o vazio do Abismo)
	if _in(x, z) and (k == VOID or (x > 0 and z > 0 and x < GW - 1 and z < GW - 1)):
		kind[_i(x, z)] = k

func _n(x: int, z: int, n: FastNoiseLite = null) -> float:
	return (noise if n == null else n).get_noise_2d(x * CELL, z * CELL)

func _clear_center(r: int) -> void:
	var c := GW / 2
	for z in range(c - r - 1, c + r + 1):
		for x in range(c - r - 1, c + r + 1):
			if Vector2(x - c + 0.5, z - c + 0.5).length() <= r and _in(x, z):
				kind[_i(x, z)] = FREE

func _scatter(k: int, count: int, min_noise: float) -> void:
	var placed := 0
	var guard := 0
	while placed < count and guard < count * 30:
		guard += 1
		var x := rng.randi_range(2, GW - 3)
		var z := rng.randi_range(2, GW - 3)
		if _kget(x, z) != FREE or road[_i(x, z)] == 1 or _n(x, z, noise2) < min_noise:
			continue
		_kset(x, z, k)
		placed += 1

## Sala em ruína: contorno de parede com trechos caídos; às vezes vira colunata.
func _ruin(x0: int, z0: int, w: int, h: int, keep: float) -> void:
	var colonnade := rng.randf() < 0.3
	for z in range(z0, z0 + h):
		for x in range(x0, x0 + w):
			if not _in(x, z):
				continue
			var edge := x == x0 or z == z0 or x == x0 + w - 1 or z == z0 + h - 1
			floor_[_i(x, z)] = 1
			if not edge:
				continue
			if colonnade:
				if (x + z) % 2 == 0:
					_kset(x, z, PILLAR)
			elif rng.randf() < keep:
				_kset(x, z, WALL)
	# garante duas portas
	for d in range(2):
		var side := rng.randi() % 4
		var dx := x0 + rng.randi_range(1, maxi(1, w - 2))
		var dz := z0 + rng.randi_range(1, maxi(1, h - 2))
		match side:
			0:
				dz = z0
			1:
				dz = z0 + h - 1
			2:
				dx = x0
			3:
				dx = x0 + w - 1
		if _in(dx, dz):
			kind[_i(dx, dz)] = FREE
	if not colonnade and w >= 5 and h >= 5 and rng.randf() < 0.6:
		_kset(x0 + w / 2, z0 + h / 2, PILLAR)

## Amontoados de pedra: 3–6 rochas vizinhas.
func _rock_clusters(count: int) -> void:
	for k in range(count):
		var x := rng.randi_range(4, GW - 5)
		var z := rng.randi_range(4, GW - 5)
		for j in range(rng.randi_range(3, 6)):
			var cx := x + rng.randi_range(-1, 1)
			var cz := z + rng.randi_range(-1, 1)
			if _kget(cx, cz) == FREE and road[_i(cx, cz)] == 0:
				_kset(cx, cz, ROCK)

# ------------------------------------------------------------------ ferramentas orgânicas
## Campo de ruído fBm com domain warp: as fronteiras viram curvas irregulares (bosques, cristas,
## margens) em vez de manchas redondas ou blocos alinhados à grade.
func _setup_warp(freq: float, amp: float = 18.0) -> void:
	warp.seed = int(rng.seed) + 311
	warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	warp.frequency = freq
	warp.fractal_type = FastNoiseLite.FRACTAL_FBM
	warp.fractal_octaves = 4
	warp.domain_warp_enabled = true
	warp.domain_warp_type = FastNoiseLite.DOMAIN_WARP_SIMPLEX
	warp.domain_warp_amplitude = amp
	warp.domain_warp_frequency = 0.015
	warp.domain_warp_fractal_type = FastNoiseLite.DOMAIN_WARP_FRACTAL_INDEPENDENT
	warp.domain_warp_fractal_octaves = 2

func _wf(x: int, z: int) -> float:
	return warp.get_noise_2d(x * CELL, z * CELL)

## Embaralha com a semente do mapa (Array.shuffle usa o aleatório global e quebraria o determinismo).
func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = arr[i]
		arr[i] = arr[j]
		arr[j] = t

## Amostragem de Poisson (dart throwing): pontos com distância mínima entre si, em células.
func _poisson(min_d: float, tries: int, border: float = 3.0, avoid_center: float = 7.0) -> Array:
	var pts: Array = []
	var c := Vector2(GW / 2, GW / 2)
	for k in range(tries):
		var p := Vector2(rng.randf_range(border, GW - border), rng.randf_range(border, GW - border))
		if p.distance_to(c) < avoid_center:
			continue
		var ok := true
		for q in pts:
			if (q as Vector2).distance_to(p) < min_d:
				ok = false
				break
		if ok:
			pts.append(p)
	return pts

## Bolha de contorno irregular (raio deformado por ruído no ângulo): clareiras, mesas, ilhotas.
func _blob(c: Vector2, r: float, k: int, rough: float = 0.35) -> void:
	var off := rng.randf() * 500.0
	for z in range(int(c.y - r * 1.5) - 1, int(c.y + r * 1.5) + 2):
		for x in range(int(c.x - r * 1.5) - 1, int(c.x + r * 1.5) + 2):
			if not _in(x, z):
				continue
			var d := Vector2(x + 0.5, z + 0.5) - c
			var ang := d.angle()
			var rr := r * (1.0 + rough * noise2.get_noise_2d(cos(ang) * 40.0 + off, sin(ang) * 40.0 + off))
			if d.length() > rr:
				continue
			if k == FREE:
				if kind[_i(x, z)] != VOID:
					kind[_i(x, z)] = FREE
			elif kind[_i(x, z)] == FREE and road[_i(x, z)] == 0:
				_kset(x, z, k)

## Autômato celular por tipo de obstáculo: vizinhos (8) >= birth nasce; < survive morre.
## Arredonda bosques e formações e apaga os blocos soltos que parecem ruído.
func _smooth(k: int, iters: int, birth: int = 5, survive: int = 3) -> void:
	for it in range(iters):
		var nk := kind.duplicate()
		for z in range(1, GW - 1):
			for x in range(1, GW - 1):
				var cur: int = kind[_i(x, z)]
				if cur != FREE and cur != k:
					continue
				var n := 0
				for dz in range(-1, 2):
					for dx in range(-1, 2):
						if (dx != 0 or dz != 0) and _kget(x + dx, z + dz) == k:
							n += 1
				if cur == k and n < survive:
					nk[_i(x, z)] = FREE
				elif cur == FREE and road[_i(x, z)] == 0 and n >= birth:
					nk[_i(x, z)] = k
		kind = nk

## Caminho por agente (drunkard walk guiado): anda em direção ao alvo com o rumo puxado por ruído
## e um pouco de acaso; abre uma trilha sinuosa e marca a estrada (sem grama, chão de terra).
func _agent_path(from: Vector2, to: Vector2, width: float) -> void:
	var p := from
	var heading := (to - from).angle()
	var wob := rng.randf() * 1000.0
	var steps := 0
	while p.distance_to(to) > 1.2 and steps < 500:
		steps += 1
		heading = lerp_angle(heading, (to - p).angle(), 0.16) + noise2.get_noise_1d(wob + steps * 6.0) * 0.5 + rng.randf_range(-0.22, 0.22)
		p += Vector2.from_angle(heading) * 0.55
		p.x = clampf(p.x, 1.0, GW - 2.0)
		p.y = clampf(p.y, 1.0, GW - 2.0)
		var wr := width + noise2.get_noise_1d(wob * 0.5 + steps * 3.0) * 0.4
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				var x := int(p.x) + dx
				var z := int(p.y) + dz
				if _in(x, z) and Vector2(x + 0.5, z + 0.5).distance_to(p) <= wr + 0.35:
					if kind[_i(x, z)] != VOID:
						kind[_i(x, z)] = FREE
					road[_i(x, z)] = 1

## Clareiras espalhadas por Poisson: garante espaços abertos para a horda no meio do que for denso.
func _clearings(n_try: int, min_d: float, r_min: float, r_max: float) -> Array:
	var pts := _poisson(min_d, n_try)
	for p in pts:
		_blob(p, rng.randf_range(r_min, r_max), FREE, 0.4)
	return pts

## Enquanto faltar espaço livre, abre clareiras onde está mais fechado.
func _ensure_free(target: float) -> void:
	var guard := 0
	while _free_ratio() < target and guard < 30:
		guard += 1
		var best := Vector2(GW / 2, GW / 2)
		var best_n := -1
		for k in range(24):
			var c := Vector2(rng.randf_range(4, GW - 4), rng.randf_range(4, GW - 4))
			var n := 0
			for dz in range(-3, 4):
				for dx in range(-3, 4):
					var v := _kget(int(c.x) + dx, int(c.y) + dz)
					if v != FREE and v != VOID:
						n += 1
			if n > best_n:
				best_n = n
				best = c
		_blob(best, rng.randf_range(3.0, 4.5), FREE, 0.4)

# ------------------------------------------------------------------ biomas
func _gen_ruins(dense: bool) -> void:
	_setup_warp(0.032, 9.0)
	# bosques e afloramentos de pedra em manchas de contorno orgânico (ruído com domain warp)
	for z in range(2, GW - 2):
		for x in range(2, GW - 2):
			var v := _wf(x, z)
			if v > 0.18 and rng.randf() < 0.8:
				_kset(x, z, TREE)
			elif v < -0.42 and rng.randf() < 0.6:
				_kset(x, z, ROCK)
	_smooth(TREE, 3)
	_smooth(ROCK, 2, 5, 2)
	# salas em ruína em pontos espaçados por Poisson, desgastadas pelo ruído (trechos caídos)
	var rooms := _poisson(9.0, 120, 4.0, 8.0)
	_shuffle(rooms)
	var n_rooms := mini(rooms.size(), rng.randi_range(8, 11) + (4 if dense else 0))
	var pois: Array = []
	for i in range(n_rooms):
		var c: Vector2 = rooms[i]
		var w := rng.randi_range(3, 6)
		var h := rng.randi_range(3, 6)
		_ruin(int(c.x) - w / 2, int(c.y) - h / 2, w, h, 0.7)
		pois.append(c)
	for z in range(GW):
		for x in range(GW):
			if kind[_i(x, z)] == WALL and _n(x, z, noise2) > 0.3:
				kind[_i(x, z)] = FREE        # parede tomada pelo mato
			# piso de pedra desgastado: o mato come as bordas (sem retângulos perfeitos)
			if floor_[_i(x, z)] == 1 and (_wf(x, z) < -0.12 or rng.randf() < 0.18):
				floor_[_i(x, z)] = 0
	# poucos muros soltos, curtos e quebrados
	for k in range(rng.randi_range(3, 5)):
		var horiz := rng.randf() < 0.5
		var wx := rng.randi_range(3, GW - 8)
		var wz := rng.randi_range(3, GW - 8)
		for t in range(rng.randi_range(3, 5)):
			if rng.randf() < 0.7:
				_kset(wx + (t if horiz else 0), wz + (0 if horiz else t), WALL)
	_scatter(ROCK, 12, 0.2)
	_scatter(PILLAR, 6, -1.0)
	pois.append_array(_clearings(60, 12.0, 3.0, 4.5))
	# trilhas sinuosas do centro até as ruínas e clareiras
	var c0 := Vector2(GW / 2, GW / 2)
	_shuffle(pois)
	for i in range(mini(4, pois.size())):
		_agent_path(c0, pois[i], 1.0)

func _gen_swamp() -> void:
	_setup_warp(0.04, 10.0)
	for z in range(2, GW - 2):
		for x in range(2, GW - 2):
			var v := _wf(x, z)
			if v > 0.1 and rng.randf() < 0.82:
				_kset(x, z, TREE)
			elif v > -0.18 and rng.randf() < 0.05:
				_kset(x, z, TREE)
	_smooth(TREE, 3)
	_scatter(ROCK, 10, -1.0)
	_rock_clusters(3)
	_ruin(rng.randi_range(4, 12), rng.randi_range(4, 12), 5, 5, 0.45)
	if rng.randf() < 0.6:
		_ruin(rng.randi_range(30, 38), rng.randi_range(30, 38), 5, 4, 0.45)
	var pois := _clearings(50, 13.0, 3.0, 4.0)
	# lagoas por Poisson, preferindo as partes baixas (fora do bosque); algumas ganham satélites
	# sobrepostos, o que dá margens irregulares em vez de círculos perfeitos
	var tries := 0
	while ponds.size() < 14 and tries < 400:
		tries += 1
		var px := rng.randf_range(-42.0, 42.0)
		var pz := rng.randf_range(-42.0, 42.0)
		var r := rng.randf_range(2.6, 4.6)
		if Vector2(px, pz).length() < 9.0:
			continue
		var cx0 := int((px + HALF) / CELL)
		var cz0 := int((pz + HALF) / CELL)
		if _in(cx0, cz0) and _wf(cx0, cz0) > 0.25 and rng.randf() < 0.7:
			continue
		var ok := true
		for pd in ponds:
			if Vector2(pd.x, pd.z).distance_to(Vector2(px, pz)) < pd.r + r + 2.5:
				ok = false
		if not ok:
			continue
		var group: Array = [{"x": px, "z": pz, "r": r}]
		if rng.randf() < 0.55:
			for j in range(rng.randi_range(1, 2)):
				var a := rng.randf() * TAU
				var sr := r * rng.randf_range(0.5, 0.75)
				group.append({"x": px + cos(a) * r * 0.85, "z": pz + sin(a) * r * 0.85, "r": sr})
		for pd in group:
			if absf(float(pd.x)) > 45.0 or absf(float(pd.z)) > 45.0:
				continue
			ponds.append(pd)
			var cx := int((float(pd.x) + HALF) / CELL)
			var cz := int((float(pd.z) + HALF) / CELL)
			var cr := int(ceil(float(pd.r) / CELL))
			for dz in range(-cr, cr + 1):
				for dx in range(-cr, cr + 1):
					if _in(cx + dx, cz + dz) and Vector2(dx, dz).length() * CELL <= float(pd.r):
						kind[_i(cx + dx, cz + dz)] = FREE
	var c0 := Vector2(GW / 2, GW / 2)
	_shuffle(pois)
	for i in range(mini(3, pois.size())):
		_agent_path(c0, pois[i], 1.0)

func _gen_catacombs() -> void:
	# preenchimento inicial guiado por ruído com domain warp (cavernas de formas largas e orgânicas)
	# e depois o autômato celular clássico (vizinhos >= 5 vira parede)
	_setup_warp(0.05, 8.0)
	for z in range(1, GW - 1):
		for x in range(1, GW - 1):
			if _wf(x, z) * 0.55 + rng.randf() * 0.9 > 0.52:
				kind[_i(x, z)] = WALL
	for it in range(5):
		var nk := kind.duplicate()
		for z in range(1, GW - 1):
			for x in range(1, GW - 1):
				var walls := 0
				for dz in range(-1, 2):
					for dx in range(-1, 2):
						if (dx != 0 or dz != 0) and _kget(x + dx, z + dz) == WALL:
							walls += 1
				nk[_i(x, z)] = WALL if (walls >= 5 or (kind[_i(x, z)] == WALL and walls >= 4)) else FREE
		kind = nk
	# alarga: a horda precisa de espaço (meta: >= 64% livre)
	var guard := 0
	while _free_ratio() < 0.66 and guard < 8:
		guard += 1
		var nk2 := kind.duplicate()
		for z in range(1, GW - 1):
			for x in range(1, GW - 1):
				if kind[_i(x, z)] != WALL:
					continue
				var open := 0
				for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
					if _kget(x + d[0], z + d[1]) == FREE:
						open += 1
				if open >= 2 or (open >= 1 and rng.randf() < 0.3):
					nk2[_i(x, z)] = FREE
		kind = nk2
	for i in range(GW * GW):
		floor_[i] = 1
	# salões: grupos de colunas em pontos espaçados por Poisson, só onde está bem aberto
	for c in _poisson(6.0, 140, 4.0, 6.0):
		var cx := int(c.x)
		var cz := int(c.y)
		var open2 := true
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				if _kget(cx + dx, cz + dz) != FREE:
					open2 = false
		if not open2 or rng.randf() > 0.6:
			continue
		for d in [[-1, -1], [1, -1], [-1, 1], [1, 1]]:
			if rng.randf() < 0.8:
				_kset(cx + d[0] * 2, cz + d[1] * 2, PILLAR)

func _gen_desert() -> void:
	# cristas de pedra pelo ruído ridged com domain warp (curvas como dunas), suavizadas
	var ridge := FastNoiseLite.new()
	ridge.seed = int(rng.seed) + 31
	ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX
	ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridge.frequency = 0.028
	ridge.domain_warp_enabled = true
	ridge.domain_warp_amplitude = 20.0
	ridge.domain_warp_frequency = 0.025
	for z in range(2, GW - 2):
		for x in range(2, GW - 2):
			if ridge.get_noise_2d(x * CELL, z * CELL) > 0.42 and rng.randf() < 0.85:
				_kset(x, z, ROCK)
	_smooth(ROCK, 2, 5, 2)
	# mesas: bolhas de rocha espaçadas por Poisson
	for c in _poisson(12.0, 60, 5.0, 9.0).slice(0, 4):
		_blob(c, rng.randf_range(1.4, 2.6), ROCK, 0.45)
	_scatter(PILLAR, 7, -1.0)
	_ruin(rng.randi_range(5, 36), rng.randi_range(5, 10), 6, 5, 0.4)
	var pois := _clearings(40, 14.0, 3.5, 5.0)
	var c0 := Vector2(GW / 2, GW / 2)
	for i in range(mini(2, pois.size())):
		_agent_path(c0, pois[i], 1.5)

func _gen_abyss() -> void:
	# ilha com borda irregular (raio deformado por ruído com domain warp) e fendas sinuosas
	_setup_warp(0.045, 8.0)
	var fiss := FastNoiseLite.new()
	fiss.seed = int(rng.seed) + 77
	fiss.noise_type = FastNoiseLite.TYPE_SIMPLEX
	fiss.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	fiss.frequency = 0.04
	fiss.domain_warp_enabled = true
	fiss.domain_warp_amplitude = 16.0
	var c := Vector2(GW / 2, GW / 2)
	for z in range(GW):
		for x in range(GW):
			var d := Vector2(x + 0.5, z + 0.5) - c
			var ang := d.angle()
			var edge := 20.0 + noise.get_noise_2d(cos(ang) * 60.0, sin(ang) * 60.0) * 3.0 + _wf(x, z) * 2.5
			if d.length() > edge:
				kind[_i(x, z)] = VOID
			elif d.length() > 6.0 and fiss.get_noise_2d(x * CELL, z * CELL) > 0.62:
				kind[_i(x, z)] = VOID      # fendas
	# cristais em aglomerados (centros por Poisson) e alguns soltos
	for p in _poisson(8.0, 80, 6.0, 7.0).slice(0, 7):
		for j in range(rng.randi_range(2, 4)):
			var q: Vector2 = p + Vector2(rng.randf_range(-1.6, 1.6), rng.randf_range(-1.6, 1.6))
			if _kget(int(q.x), int(q.y)) == FREE:
				_kset(int(q.x), int(q.y), CRYSTAL)
	_scatter(CRYSTAL, 8, -0.2)
	_scatter(PILLAR, 5, -1.0)

func _free_ratio() -> float:
	var f := 0
	for i in range(GW * GW):
		if kind[i] == FREE:
			f += 1
	return float(f) / (GW * GW)

# ------------------------------------------------------------------ conectividade
func _flood(start: int) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(GW * GW)
	seen.fill(0)
	if kind[start] != FREE:
		return seen
	var queue: Array[int] = [start]
	seen[start] = 1
	var qi := 0
	while qi < queue.size():
		var cur := queue[qi]
		qi += 1
		var x := cur % GW
		var z := cur / GW
		for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
			var nx: int = x + d[0]
			var nz: int = z + d[1]
			if not _in(nx, nz):
				continue
			var nc := nz * GW + nx
			if seen[nc] == 0 and kind[nc] == FREE:
				seen[nc] = 1
				queue.append(nc)
	return seen

## Liga ao centro toda região livre isolada (corredor reto); as minúsculas viram obstáculo.
func _connect() -> void:
	var center := _i(GW / 2, GW / 2)
	for pass_ in range(40):
		var main := _flood(center)
		var orphan := -1
		for i in range(GW * GW):
			if kind[i] == FREE and main[i] == 0:
				orphan = i
				break
		if orphan < 0:
			return
		var region := _flood(orphan)
		var cells: Array[int] = []
		for i in range(GW * GW):
			if region[i] == 1:
				cells.append(i)
		if cells.size() < 8:
			var fill := VOID if biome_id == "abismo" else (TREE if biome_id == "pantano" else ROCK)
			for i in cells:
				kind[i] = fill
			continue
		# corredor da célula da região mais próxima do centro até encontrar a região principal
		var best := cells[0]
		var bd := INF
		for i in cells:
			var d := Vector2(i % GW - GW / 2, i / GW - GW / 2).length()
			if d < bd:
				bd = d
				best = i
		var p := Vector2(best % GW, best / GW)
		var goal := Vector2(GW / 2, GW / 2)
		var guard := 0
		while guard < 80:
			guard += 1
			p = p.move_toward(goal, 1.0)
			var x := int(round(p.x))
			var z := int(round(p.y))
			for dz in range(0, 2):
				for dx in range(0, 2):
					if _in(x + dx, z + dz):
						kind[_i(x + dx, z + dz)] = FREE
			if main[_i(x, z)] == 1:
				break

# ------------------------------------------------------------------ props (o que a arena desenha)
func _props() -> Array:
	var out: Array = []
	for z in range(GW):
		for x in range(GW):
			var k: int = kind[_i(x, z)]
			if k == FREE or k == VOID:
				continue
			var wx := (x + 0.5) * CELL - HALF
			var wz := (z + 0.5) * CELL - HALF
			var shade := rng.randf_range(0.78, 1.08)
			match k:
				WALL:
					# paredes vizinhas ficam com alturas parecidas (ruína desgastada)
					var h := 1.4 + (_n(x, z, noise2) * 0.5 + 0.5) * 2.2 + rng.randf_range(-0.2, 0.2)
					out.append({"mesh": "wall", "x": wx, "z": wz, "sx": CELL, "sy": h, "sz": CELL, "rot": 0.0, "shade": shade})
					if rng.randf() < 0.35:
						out.append({"mesh": "rock", "x": wx + rng.randf_range(-1.3, 1.3), "z": wz + rng.randf_range(-1.3, 1.3),
							"sx": 0.5, "sy": 0.35, "sz": 0.45, "rot": rng.randf() * TAU, "shade": shade * 0.9, "deco": true})
				PILLAR:
					var broken := rng.randf() < 0.35
					var ph := rng.randf_range(1.0, 1.8) if broken else rng.randf_range(3.2, 4.4)
					out.append({"mesh": "pillar", "x": wx, "z": wz, "sx": 1.25, "sy": ph, "sz": 1.25, "rot": rng.randf() * TAU, "shade": shade})
					out.append({"mesh": "wall", "x": wx, "z": wz, "sx": 1.7, "sy": 0.35, "sz": 1.7, "rot": 0.0, "shade": shade * 0.85})
				ROCK:
					# deslocada dentro da célula e com tamanho variado: formações sem cara de grade
					var s := rng.randf_range(1.3, 2.5)
					out.append({"mesh": "rock", "x": wx + rng.randf_range(-0.55, 0.55), "z": wz + rng.randf_range(-0.55, 0.55), "sx": s,
						"sy": s * rng.randf_range(0.55, 1.15), "sz": s * rng.randf_range(0.75, 1.15), "rot": rng.randf() * TAU, "shade": shade})
					if rng.randf() < 0.5:
						out.append({"mesh": "rock", "x": wx + rng.randf_range(-0.7, 0.7), "z": wz + rng.randf_range(-0.7, 0.7),
							"sx": 0.8, "sy": 0.6, "sz": 0.7, "rot": rng.randf() * TAU, "shade": shade * 0.9})
				TREE:
					# uma entrada só: a arena usa um modelo de árvore do kit (ou tronco + copa se faltar)
					var th := rng.randf_range(2.6, 3.8)
					var ox := rng.randf_range(-0.4, 0.4)
					var oz := rng.randf_range(-0.4, 0.4)
					out.append({"mesh": "tree", "x": wx + ox, "z": wz + oz, "sx": 1.0, "sy": th, "sz": 1.0, "rot": rng.randf() * TAU,
						"shade": shade, "variant": rng.randi()})
				CRYSTAL:
					var ch := rng.randf_range(2.0, 3.6)
					out.append({"mesh": "crystal", "x": wx, "z": wz, "sx": 1.0, "sy": ch, "sz": 1.0, "rot": rng.randf() * TAU, "shade": shade, "tilt": rng.randf_range(-0.2, 0.2)})
					out.append({"mesh": "crystal", "x": wx + rng.randf_range(-0.6, 0.6), "z": wz + rng.randf_range(-0.6, 0.6), "sx": 0.6, "sy": ch * 0.55,
						"sz": 0.6, "rot": rng.randf() * TAU, "shade": shade, "tilt": rng.randf_range(-0.45, 0.45)})
	return out

# ------------------------------------------------------------------ mapas do chão
func _cell_f(arr: PackedByteArray, fx: float, fz: float, value: int = 1) -> float:
	# amostra bilinear de uma máscara por célula (coordenadas em células)
	var x0 := int(floor(fx - 0.5))
	var z0 := int(floor(fz - 0.5))
	var tx := fx - 0.5 - x0
	var tz := fz - 0.5 - z0
	var acc := 0.0
	for dz in range(2):
		for dx in range(2):
			var x := clampi(x0 + dx, 0, GW - 1)
			var z := clampi(z0 + dz, 0, GW - 1)
			var v := 1.0 if arr[_i(x, z)] == value else 0.0
			acc += v * (tx if dx == 1 else 1.0 - tx) * (tz if dz == 1 else 1.0 - tz)
	return acc

func _ground_maps() -> Dictionary:
	var n := MAP_RES * MAP_RES
	var path := PackedFloat32Array()
	var grass := PackedFloat32Array()
	var wet := PackedFloat32Array()
	var stone := PackedFloat32Array()
	var void_ := PackedFloat32Array()
	for arr in [path, grass, wet, stone, void_]:
		arr.resize(n)
	# perfil de grama por bioma: [base, contraste do ruído, quanto o piso de pedra corta]
	var prof: Array = {"ruinas": [0.72, 0.9, 0.85], "pantano": [0.8, 0.6, 0.6], "catacumbas": [0.1, 0.9, 0.55],
		"deserto": [0.26, 0.8, 0.9], "abismo": [0.5, 0.9, 0.5]}.get(biome_id, [0.6, 0.8, 0.8])
	var tex := (HALF * 2.0) / MAP_RES
	var blocked_mask := PackedByteArray()
	blocked_mask.resize(GW * GW)
	for i in range(GW * GW):
		blocked_mask[i] = 1 if (kind[i] == WALL or kind[i] == PILLAR or kind[i] == ROCK or kind[i] == CRYSTAL) else 0
	for tz in range(MAP_RES):
		for tx in range(MAP_RES):
			var wx := (tx + 0.5) * tex - HALF
			var wz := (tz + 0.5) * tex - HALF
			# distorce a amostragem para as bordas ficarem orgânicas
			var warp := Vector2(noise2.get_noise_2d(wx * 2.0, wz * 2.0), noise2.get_noise_2d(wx * 2.0 + 300.0, wz * 2.0 - 120.0)) * 0.9
			var fx := (wx + warp.x + HALF) / CELL
			var fz := (wz + warp.y + HALF) / CELL
			var i := tz * MAP_RES + tx
			var p := _cell_f(road, fx, fz)
			var st := _cell_f(floor_, fx, fz)
			var vd := _cell_f(kind, fx, fz, VOID)
			var bl := _cell_f(blocked_mask, fx, fz)
			var w := 0.0
			for pd in ponds:
				var d := Vector2(wx + warp.x * 0.4, wz + warp.y * 0.4).distance_to(Vector2(pd.x, pd.z))
				w = maxf(w, smoothstep(pd.r, pd.r - 0.9, d))
			var gn := noise.get_noise_2d(wx * 1.6, wz * 1.6) * 0.5 + 0.5
			var g: float = clampf(float(prof[0]) + (gn - 0.5) * 2.0 * float(prof[1]), 0.0, 1.0)
			g *= 1.0 - st * float(prof[2])
			g *= 1.0 - smoothstep(0.25, 0.7, p)       # sem grama na estrada
			g *= 1.0 - smoothstep(0.35, 0.8, bl)      # nem debaixo de pedra/parede
			g *= 1.0 - vd
			if biome_id == "pantano":
				g = maxf(g * (1.0 - w), smoothstep(0.0, 0.6, w) * (1.0 - smoothstep(0.75, 1.0, w)) * 0.9)   # juncos na margem
			else:
				g *= 1.0 - w
			path[i] = p
			grass[i] = g
			wet[i] = w
			stone[i] = st
			void_[i] = vd
	var img := Image.create(MAP_RES, MAP_RES, false, Image.FORMAT_RGBA8)
	var img2 := Image.create(MAP_RES, MAP_RES, false, Image.FORMAT_RGBA8)
	for tz in range(MAP_RES):
		for tx in range(MAP_RES):
			var i := tz * MAP_RES + tx
			img.set_pixel(tx, tz, Color(path[i], grass[i], wet[i], stone[i]))
			img2.set_pixel(tx, tz, Color(void_[i], 0.0, 0.0, 1.0))
	return {"grass": grass, "ground_img": img, "ground_img2": img2, "decor": _decor(path, grass, wet, stone, void_)}

# ------------------------------------------------------------------ decoração (não bloqueia)
## Chance por célula de 2 m de cada tipo de enfeite, por bioma.
const DECOR := {
	"ruinas": {"flower": 0.10, "clover": 0.10, "fern": 0.22, "bush": 0.30, "pebble": 0.18, "pathstone": 0.2, "mushroom": 0.05, "plant": 0.06},
	"pantano": {"flower": 0.03, "clover": 0.08, "fern": 0.40, "bush": 0.25, "pebble": 0.08, "pathstone": 0.10, "mushroom": 0.35, "plant": 0.20},
	"catacumbas": {"flower": 0.0, "clover": 0.02, "fern": 0.10, "bush": 0.0, "pebble": 0.28, "pathstone": 0.12, "mushroom": 0.30, "plant": 0.04},
	"deserto": {"flower": 0.02, "clover": 0.0, "fern": 0.0, "bush": 0.10, "pebble": 0.45, "pathstone": 0.15, "mushroom": 0.0, "plant": 0.10},
	"abismo": {"flower": 0.06, "clover": 0.04, "fern": 0.12, "bush": 0.12, "pebble": 0.30, "pathstone": 0.05, "mushroom": 0.20, "plant": 0.08},
}

## Espalha os enfeites pela grade: flores e trevos no gramado, samambaias e arbustos encostados em
## árvores/paredes, cogumelos perto de árvores e água, pedrinhas e lajes no caminho e no piso de pedra.
## Fica fora do centro (onde o jogador nasce) e nunca em célula bloqueada.
func _decor(path: PackedFloat32Array, grass: PackedFloat32Array, wet: PackedFloat32Array, stone: PackedFloat32Array, void_: PackedFloat32Array) -> Array:
	var out: Array = []
	var w: Dictionary = DECOR.get(biome_id, DECOR.ruinas)
	var drng := RandomNumberGenerator.new()
	drng.seed = rng.seed ^ 0x5eed
	var tex := (HALF * 2.0) / MAP_RES
	for z in range(GW):
		for x in range(GW):
			var k: int = kind[_i(x, z)]
			if k != FREE:
				continue
			var near_block := 0
			var near_tree := false
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var nz: int = z + d.y
				if _in(nx, nz) and kind[_i(nx, nz)] != FREE and kind[_i(nx, nz)] != VOID:
					near_block += 1
					near_tree = near_tree or kind[_i(nx, nz)] == TREE
			var cx := (x + 0.5) * CELL - HALF
			var cz := (z + 0.5) * CELL - HALF
			if Vector2(cx, cz).length() < 7.0:
				continue
			var tx := clampi(int((cx + HALF) / tex), 0, MAP_RES - 1)
			var tz := clampi(int((cz + HALF) / tex), 0, MAP_RES - 1)
			var mi := tz * MAP_RES + tx
			if void_[mi] > 0.3 or wet[mi] > 0.45:
				continue   # nada boiando no vazio nem dentro da lagoa
			var g := grass[mi]
			var pth := path[mi]
			var st := stone[mi]
			var wt := wet[mi]
			var picks: Array = []
			if pth > 0.6 and drng.randf() < float(w.pathstone):
				picks.append("pathstone")
			if (pth > 0.25 or st > 0.4 or g < 0.15) and drng.randf() < float(w.pebble):
				picks.append("pebble")
			if g > 0.5 and drng.randf() < float(w.flower) * g:
				picks.append("flower")
			if g > 0.35 and drng.randf() < float(w.clover) * g:
				picks.append("clover")
			if g > 0.3 and drng.randf() < float(w.plant) * g:
				picks.append("plant")
			if near_block > 0 and drng.randf() < float(w.fern) * (0.6 + 0.2 * near_block):
				picks.append("fern")
			if near_block > 0 and pth < 0.3 and drng.randf() < float(w.bush) * 0.5 * near_block:
				picks.append("bush")
			if (near_tree or wt > 0.12 or st > 0.5) and drng.randf() < float(w.mushroom):
				picks.append("mushroom")
			for kind_ in picks:
				var j := 0.75 if kind_ != "bush" else 0.4
				var px := cx + drng.randf_range(-j, j)
				var pz := cz + drng.randf_range(-j, j)
				# arbustos e samambaias puxados para o obstáculo vizinho (abraçam a parede/árvore)
				if (kind_ == "bush" or kind_ == "fern") and near_block > 0:
					for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var nx: int = x + d.x
						var nz: int = z + d.y
						if _in(nx, nz) and kind[_i(nx, nz)] != FREE and kind[_i(nx, nz)] != VOID:
							px += d.x * 0.45
							pz += d.y * 0.45
							break
				var rot := drng.randf() * TAU
				var sc := drng.randf_range(0.8, 1.2)
				var var_ := drng.randi()
				# confere a água na posição final (o deslocamento pode levar para dentro da lagoa)
				var fi := clampi(int((pz + HALF) / tex), 0, MAP_RES - 1) * MAP_RES + clampi(int((px + HALF) / tex), 0, MAP_RES - 1)
				if wet[fi] > 0.3 or void_[fi] > 0.3:
					continue
				out.append({"kind": kind_, "x": px, "z": pz, "rot": rot, "s": sc, "variant": var_})
	return out
