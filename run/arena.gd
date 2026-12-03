class_name Arena
extends Node3D
## Arena 96×96 m (GDD §16.4). O layout vem do gerador procedural (run/level_gen.gd): a grade caminhável
## (célula de 2 m) alimenta a colisão do jogador e o flow field da horda. Aqui ficam o visual — chão
## por shader, props e enfeites com os modelos do Stylized Nature MegaKit (MultiMesh por bloco de 16 m,
## para o recorte por câmera), grama em cartões (técnica BinbunGrass) — e as consultas de colisão.

const HALF := 48.0
const CELL := 2.0
const GW := 48                 # células por lado
const GRASS_CHUNK := 8.0       # m; cada chunk é um MultiMesh (culling por frustum)
const PROP_CHUNK := 16.0       # m; idem para árvores, pedras e enfeites
const GRASS_ATLAS := "res://assets/shaders/grass/grass_basic_atlas.png"   ## BinbunGrass (forma dos tufos)

# ---- kit de natureza (assets/environment). Modelos por tipo e bioma; tamanho-alvo em metros.
const KIT_DIR := "res://assets/environment/Stylized Nature MegaKit[Standard]/glTF/"
const KIT_TREES := {
	"ruinas": ["CommonTree_1", "CommonTree_2", "CommonTree_3", "CommonTree_4", "CommonTree_5", "Pine_1", "Pine_3"],
	"pantano": ["CommonTree_1", "CommonTree_2", "CommonTree_5", "DeadTree_1", "DeadTree_2", "Pine_2"],
	"catacumbas": ["DeadTree_1", "DeadTree_2", "DeadTree_3"],
	"deserto": ["DeadTree_1", "DeadTree_2", "DeadTree_3", "DeadTree_4", "DeadTree_5"],
	"abismo": ["DeadTree_1", "DeadTree_3", "DeadTree_4", "Pine_4"],
}
const KIT_ROCKS := ["Rock_Medium_1", "Rock_Medium_2", "Rock_Medium_3"]
## enfeite: [modelos, medida-alvo (m), "h" = altura / "w" = largura, sombra]
const KIT_DECOR := {
	"flower": [["Flower_3_Group", "Flower_4_Group", "Flower_3_Single", "Flower_4_Single"], 0.75, "h", false],
	"clover": [["Clover_1", "Clover_2"], 0.45, "h", false],
	"fern": [["Fern_1"], 1.5, "w", false],
	"bush": [["Bush_Common", "Bush_Common_Flowers"], 1.1, "h", true],
	"pebble": [["Pebble_Round_1", "Pebble_Round_2", "Pebble_Round_3", "Pebble_Square_1", "Pebble_Square_3", "Pebble_Square_5"], 0.42, "w", false],
	"pathstone": [["RockPath_Round_Small_1", "RockPath_Round_Small_2", "RockPath_Square_Small_1", "RockPath_Square_Small_2", "RockPath_Round_Thin", "RockPath_Square_Thin"], 1.5, "w", false],
	"mushroom": [["Mushroom_Common", "Mushroom_Laetiporus"], 0.42, "h", false],
	"plant": [["Plant_1", "Plant_7", "Plant_7_Big", "Plant_1_Big"], 0.9, "w", false],
}
## tinta multiplicada nas folhas/troncos por bioma (o kit vem num verde de floresta)
const KIT_TINT := {
	"ruinas": Color(0.92, 0.95, 0.85), "pantano": Color(0.62, 0.78, 0.6), "catacumbas": Color(0.55, 0.7, 0.72),
	"deserto": Color(1.05, 0.88, 0.62), "abismo": Color(0.72, 0.5, 1.15),
}
static var _kit_cache := {}      ## nome -> {mesh, aabb} (vale entre runs)
## Cada instância desenhada (árvore, rocha, enfeite, primitivo): para abrir espaço em volta dos
## interagíveis (clear_area) sem nada atravessando o baú/altar/santuário.
var prop_recs: Array = []        ## [{mm, idx, pos: Vector2, r: float, hidden?}]
var decor_count := 0
var tree_count := 0
## Modo natural (padrão na run e na demo do menu; `--blocky` desliga): nada de primitivos sem textura —
## paredes, colunas, cristais e a muralha da borda viram rochas e árvores do kit.
var natural := false
var water_mat: ShaderMaterial
const WATER_Y := 0.16          ## lâmina d'água (pés de quem atravessa ficam submersos)
## cor da água por bioma: [raso, fundo, céu refletido]
const WATER := {
	"pantano": [Color(0.2, 0.4, 0.32), Color(0.015, 0.055, 0.05), Color(0.5, 0.64, 0.62)],
	"ruinas": [Color(0.16, 0.36, 0.38), Color(0.015, 0.07, 0.09), Color(0.58, 0.7, 0.76)],
	"catacumbas": [Color(0.12, 0.3, 0.34), Color(0.01, 0.04, 0.06), Color(0.3, 0.4, 0.45)],
	"deserto": [Color(0.25, 0.42, 0.38), Color(0.04, 0.1, 0.1), Color(0.75, 0.68, 0.55)],
	"abismo": [Color(0.3, 0.18, 0.5), Color(0.04, 0.01, 0.1), Color(0.5, 0.35, 0.8)],
}

## Paleta e forma da grama por bioma. spacing = distância entre tufos (m).
const GRASS := {
	"ruinas": {"base": Color(0.045, 0.15, 0.05), "tip": Color(0.42, 0.68, 0.2), "dry": Color(0.66, 0.62, 0.28), "height": 0.44, "spacing": 0.34, "glow": 0.0, "wind": 0.42},
	"pantano": {"base": Color(0.03, 0.1, 0.06), "tip": Color(0.24, 0.46, 0.2), "dry": Color(0.42, 0.42, 0.18), "height": 0.62, "spacing": 0.36, "glow": 0.0, "wind": 0.3},
	"catacumbas": {"base": Color(0.03, 0.08, 0.08), "tip": Color(0.2, 0.44, 0.38), "dry": Color(0.3, 0.5, 0.5), "height": 0.24, "spacing": 0.4, "glow": 0.08, "wind": 0.15},
	"deserto": {"base": Color(0.24, 0.19, 0.08), "tip": Color(0.78, 0.66, 0.3), "dry": Color(0.85, 0.74, 0.42), "height": 0.4, "spacing": 0.46, "glow": 0.0, "wind": 0.75},
	"abismo": {"base": Color(0.07, 0.03, 0.17), "tip": Color(0.6, 0.32, 0.98), "dry": Color(0.3, 0.62, 1.0), "height": 0.38, "spacing": 0.38, "glow": 0.55, "wind": 0.28},
}

var blocked := PackedByteArray()
var rng := RandomNumberGenerator.new()
var biome: Dictionary
var biome_id := "ruinas"
var seed_value := 0
var ponds: Array = []
var radius := 9999.0          ## raio da arena circular (encolhe em alguns mapas / no aviso do chefe)
var ring_mesh: MeshInstance3D
var ground_mat: ShaderMaterial
var grass_mat: ShaderMaterial
var grass_count := 0
var prop_count := 0

func build(seed_: int, biome_key: String, biome_def: Dictionary, dense: bool, natural_mode := false) -> void:
	natural = natural_mode
	seed_value = seed_
	rng.seed = seed_
	biome = biome_def
	biome_id = biome_key
	var gen: Dictionary = LevelGen.new().generate(seed_, biome_key, dense)
	blocked = gen.blocked
	ponds = gen.ponds
	var noise_tex := _noise_texture(seed_)
	_build_ground(gen, noise_tex)
	_build_water(gen, noise_tex)
	_build_props(gen.props)
	if not OS.get_cmdline_user_args().has("--nodecor"):
		_build_decor(gen.get("decor", []))
	if not OS.get_cmdline_user_args().has("--nograss"):
		_build_grass(gen, noise_tex)
	_build_border()

## Textura de interação da simulação (HordeSim.EnableGrass) para a grama e o chão.
func set_bend_map(tex: Texture2D) -> void:
	if ground_mat != null:
		ground_mat.set_shader_parameter("bend_map", tex)
	if grass_mat != null:
		grass_mat.set_shader_parameter("bend_map", tex)
	if water_mat != null:
		water_mat.set_shader_parameter("bend_map", tex)

func _noise_texture(seed_: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.seed = seed_
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.012
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = n
	return t

# ------------------------------------------------------------------ chão
func _build_ground(gen: Dictionary, noise_tex: Texture2D) -> void:
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(HALF * 2.0 + 70.0, HALF * 2.0 + 70.0)
	ground.mesh = pm
	ground_mat = ShaderMaterial.new()
	ground_mat.shader = load("res://run/ground.gdshader")
	var g: Dictionary = GRASS.get(biome_id, GRASS.ruinas)
	var soil: Color = biome.ground
	ground_mat.set_shader_parameter("ground_map", ImageTexture.create_from_image(gen.ground_img))
	ground_mat.set_shader_parameter("ground_map2", ImageTexture.create_from_image(gen.ground_img2))
	ground_mat.set_shader_parameter("detail", noise_tex)
	ground_mat.set_shader_parameter("soil", soil)
	ground_mat.set_shader_parameter("grass_ground", (g.base as Color).lerp(soil, 0.35).lightened(0.05))
	ground_mat.set_shader_parameter("path_col", soil.lerp(Color(0.42, 0.33, 0.22), 0.55))
	ground_mat.set_shader_parameter("stone", (biome.obstacle as Color).darkened(0.25))
	ground_mat.set_shader_parameter("void_col", (biome.fog as Color).darkened(0.6))
	ground.material_override = ground_mat
	add_child(ground)

# ------------------------------------------------------------------ água
## Um quad por lagoa (só a área dela gasta pixel); a forma exata sai do mapa de água no shader.
func _build_water(gen: Dictionary, noise_tex: Texture2D) -> void:
	if ponds.is_empty():
		return
	var wc: Array = WATER.get(biome_id, WATER.ruinas)
	water_mat = ShaderMaterial.new()
	water_mat.shader = load("res://run/water.gdshader")
	water_mat.set_shader_parameter("ground_map", ground_mat.get_shader_parameter("ground_map"))
	water_mat.set_shader_parameter("noise_tex", noise_tex)
	water_mat.set_shader_parameter("shallow_color", wc[0])
	water_mat.set_shader_parameter("deep_color", wc[1])
	water_mat.set_shader_parameter("sky_color", wc[2])
	for pd in ponds:
		var r: float = float(pd.r) + 2.0
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(r * 2.0, r * 2.0)
		mi.mesh = pm
		mi.material_override = water_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(pd.x, WATER_Y, pd.z)
		add_child(mi)

# ------------------------------------------------------------------ props
func _prop_mesh(name_: String) -> Mesh:
	match name_:
		"pillar":
			var c := CylinderMesh.new()
			c.top_radius = 0.42
			c.bottom_radius = 0.5
			c.height = 1.0
			c.radial_segments = 8
			c.rings = 1
			return c
		"rock":
			var s := SphereMesh.new()
			s.radius = 0.5
			s.height = 1.0
			s.radial_segments = 7
			s.rings = 4
			return s
		"trunk":
			var t := CylinderMesh.new()
			t.top_radius = 0.28
			t.bottom_radius = 0.5
			t.height = 1.0
			t.radial_segments = 6
			t.rings = 1
			return t
		"canopy":
			var k := SphereMesh.new()
			k.radius = 0.5
			k.height = 1.0
			k.radial_segments = 6
			k.rings = 3
			return k
		"crystal":
			var y := CylinderMesh.new()
			y.top_radius = 0.0
			y.bottom_radius = 0.5
			y.height = 1.0
			y.radial_segments = 5
			y.rings = 1
			return y
	var b := BoxMesh.new()
	b.size = Vector3.ONE
	return b

func _prop_color(name_: String) -> Color:
	var g: Dictionary = GRASS.get(biome_id, GRASS.ruinas)
	match name_:
		"trunk":
			return Color(0.2, 0.15, 0.1)
		"canopy":
			return (g.tip as Color).darkened(0.45)
		"crystal":
			return Color(0.55, 0.3, 1.0)
		"rock":
			return (biome.obstacle as Color).darkened(0.3)
	return (biome.obstacle as Color).darkened(0.22)

## Malha do kit pronta para MultiMesh: materiais copiados com a cor da instância multiplicando o
## albedo (tinta de bioma e sombra por instância). null se o modelo não existir.
static func kit_model(name_: String, desert_rock := false) -> Dictionary:
	var key := name_ + ("#d" if desert_rock else "")
	if _kit_cache.has(key):
		return _kit_cache[key]
	var path := KIT_DIR + name_ + ".gltf"
	var out := {}
	if ResourceLoader.exists(path):
		var scene: Node = (load(path) as PackedScene).instantiate()
		var mis := scene.find_children("*", "MeshInstance3D", true, false)
		if not mis.is_empty():
			var mi: MeshInstance3D = mis[0]
			var mesh: Mesh = mi.mesh.duplicate()
			for si in mesh.get_surface_count():
				var src = mi.get_active_material(si)
				var mat: StandardMaterial3D = (src as StandardMaterial3D).duplicate() if src is StandardMaterial3D else StandardMaterial3D.new()
				mat.vertex_color_use_as_albedo = true
				if desert_rock and mat.albedo_texture != null:
					var dt := KIT_DIR.path_join("../Textures/Rocks_Desert_Diffuse.png").simplify_path()
					if ResourceLoader.exists(dt):
						mat.albedo_texture = load(dt)
				mesh.surface_set_material(si, mat)
			out = {"mesh": mesh, "aabb": mi.transform * mi.mesh.get_aabb()}
		scene.free()
	_kit_cache[key] = out
	return out

## Instância de modelo do kit: escala uniforme até a medida-alvo e recentraliza a base no ponto.
func _kit_xf(m: Dictionary, x: float, z: float, rot: float, target: float, by: String) -> Transform3D:
	var bb: AABB = m.aabb
	var ref := bb.size.y if by == "h" else maxf(bb.size.x, bb.size.z)
	var s := target / maxf(ref, 0.01)
	var b := Basis(Vector3.UP, rot).scaled(Vector3.ONE * s)
	var center := Vector3(bb.position.x + bb.size.x * 0.5, bb.position.y, bb.position.z + bb.size.z * 0.5)
	return Transform3D(b, Vector3(x, 0.0, z) - b * center)

## Junta instâncias por (modelo, bloco de 16 m) e cria um MultiMeshInstance por grupo.
func _kit_batch(groups: Dictionary, model: Dictionary, name_: String, xf: Transform3D, col: Color) -> void:
	var cx := int(floor((xf.origin.x + HALF) / PROP_CHUNK))
	var cz := int(floor((xf.origin.z + HALF) / PROP_CHUNK))
	var key := "%s|%d|%d" % [name_, cx, cz]
	if not groups.has(key):
		groups[key] = {"mesh": model.mesh, "xf": [], "col": [], "r": []}
	groups[key].xf.append(xf)
	groups[key].col.append(col)
	var bb: AABB = model.aabb
	groups[key].r.append(maxf(bb.size.x, bb.size.z) * xf.basis.get_scale().x * 0.5)

func _kit_flush(groups: Dictionary, shadows: bool) -> void:
	for key in groups:
		var g: Dictionary = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = g.mesh
		mm.instance_count = g.xf.size()
		for i in g.xf.size():
			mm.set_instance_transform(i, g.xf[i])
			mm.set_instance_color(i, g.col[i])
			var o: Vector3 = (g.xf[i] as Transform3D).origin
			prop_recs.append({"mm": mm, "idx": i, "pos": Vector2(o.x, o.z), "r": float(g.r[i])})
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

func _build_props(props: Array) -> void:
	var tint: Color = KIT_TINT.get(biome_id, Color.WHITE)
	var obstacle: Color = biome.obstacle
	var rock_tint := Color.WHITE.lerp(obstacle * 2.4, 0.45)
	rock_tint.a = 1.0
	var trees: Array = KIT_TREES.get(biome_id, KIT_TREES.ruinas)
	var kit_groups := {}
	var shadowless := {}
	var rest: Array = []
	for p in props:
		if p.mesh == "tree":
			var tname: String = trees[int(p.get("variant", 0)) % trees.size()]
			var tm := kit_model(tname)
			if tm.is_empty():
				# sem o kit: tronco + copa primitivos (o visual antigo)
				rest.append({"mesh": "trunk", "x": p.x, "z": p.z, "sx": 0.5, "sy": p.sy, "sz": 0.5, "rot": p.rot, "shade": p.shade})
				var cs := 2.2
				rest.append({"mesh": "canopy", "x": p.x, "z": p.z, "y": float(p.sy) * 0.72, "sx": cs, "sy": cs * 0.8, "sz": cs, "rot": p.rot, "shade": p.shade})
				continue
			var th := float(p.sy) * (1.55 if tname.begins_with("DeadTree") else 1.4)
			var c := tint * float(p.shade)
			c.a = 1.0
			_kit_batch(kit_groups, tm, tname, _kit_xf(tm, p.x, p.z, p.rot, th, "h"), c)
			tree_count += 1
		elif p.mesh == "rock":
			var rname: String = KIT_ROCKS[absi(hash(Vector2(p.x, p.z))) % KIT_ROCKS.size()]
			var rm := kit_model(rname, biome_id == "deserto")
			if rm.is_empty():
				rest.append(p)
				continue
			var size := maxf(float(p.sx), float(p.sz)) * 1.15
			var xf := _kit_xf(rm, p.x, p.z, p.rot, size, "w")
			xf.basis = xf.basis.scaled(Vector3(1.0, clampf(float(p.sy) / maxf(float(p.sx), 0.01), 0.6, 1.3), 1.0))
			var c2 := rock_tint * float(p.shade)
			c2.a = 1.0
			if p.get("deco", false):
				_kit_batch(shadowless, rm, rname, xf, c2)
			else:
				_kit_batch(kit_groups, rm, rname, xf, c2)
		elif natural and (p.mesh == "wall" or p.mesh == "pillar" or p.mesh == "crystal"):
			# sem primitivos: parede vira rocha, coluna vira rocha alta, cristal vira rocha tingida
			if p.mesh == "wall" and float(p.sy) < 0.6:
				continue   # base da coluna (já coberta pela rocha da coluna)
			var rname2: String = KIT_ROCKS[absi(hash(Vector2(p.z, p.x))) % KIT_ROCKS.size()]
			var rm2 := kit_model(rname2, biome_id == "deserto")
			if rm2.is_empty():
				rest.append(p)
				continue
			var wsize := 2.6 if p.mesh == "wall" else 1.9
			var xf2 := _kit_xf(rm2, p.x, p.z, rng.randf() * TAU, wsize * rng.randf_range(0.9, 1.15), "w")
			var hmul := clampf(float(p.sy) / 2.2, 0.7, 1.6)
			xf2.basis = xf2.basis.scaled(Vector3(1.0, hmul, 1.0))
			var c3 := rock_tint * float(p.shade)
			if p.mesh == "crystal":
				c3 = Color(0.62, 0.45, 0.95) * float(p.shade)
			c3.a = 1.0
			_kit_batch(kit_groups, rm2, rname2, xf2, c3)
		else:
			rest.append(p)
	_kit_flush(kit_groups, true)
	_kit_flush(shadowless, false)
	prop_count = props.size()
	_build_primitive_props(rest)

## Enfeites do gerador (flores, samambaias, arbustos, cogumelos, pedrinhas, lajes) com o kit.
func _build_decor(decor: Array) -> void:
	var tint: Color = KIT_TINT.get(biome_id, Color.WHITE)
	var stone_tint := Color.WHITE.lerp((biome.obstacle as Color) * 2.2, 0.35)
	var groups := {}
	var shadowed := {}
	decor_count = 0
	for d in decor:
		var spec: Array = KIT_DECOR.get(d.kind, [])
		if spec.is_empty():
			continue
		var names: Array = spec[0]
		if d.kind == "bush" and (biome_id == "ruinas" or biome_id == "pantano"):
			names = ["Bush_Common_Flowers"]   # o outro arbusto é avermelhado (folhas de outono)
		var name_: String = names[int(d.variant) % names.size()]
		var m := kit_model(name_)
		if m.is_empty():
			continue
		var stony: bool = d.kind == "pebble" or d.kind == "pathstone"
		var c: Color = (stone_tint if stony else tint) * rng.randf_range(0.85, 1.05)
		c.a = 1.0
		var xf := _kit_xf(m, d.x, d.z, d.rot, float(spec[1]) * float(d.s), spec[2])
		_kit_batch(shadowed if spec[3] else groups, m, name_, xf, c)
		decor_count += 1
	_kit_flush(groups, false)
	_kit_flush(shadowed, true)

func _build_primitive_props(props: Array) -> void:
	var groups := {}
	for p in props:
		if not groups.has(p.mesh):
			groups[p.mesh] = []
		(groups[p.mesh] as Array).append(p)
	for name_ in groups:
		var list: Array = groups[name_]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var mesh := _prop_mesh(name_)
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.9
		if name_ == "crystal":
			mat.emission_enabled = true
			mat.emission = Color(0.45, 0.2, 0.95)
			mat.emission_energy_multiplier = 1.4
			mat.roughness = 0.25
		mesh.surface_set_material(0, mat)
		mm.mesh = mesh
		mm.instance_count = list.size()
		var base := _prop_color(name_)
		for i in range(list.size()):
			var p: Dictionary = list[i]
			var sy: float = p.sy
			var y: float = float(p.get("y", 0.0)) + sy * (0.36 if name_ == "rock" else 0.5)
			var b := Basis(Vector3.UP, float(p.rot))
			if p.has("tilt"):
				b = Basis(Vector3(1, 0, 0), float(p.tilt)) * b
			b = b * Basis.from_scale(Vector3(p.sx, sy, p.sz))
			mm.set_instance_transform(i, Transform3D(b, Vector3(p.x, y, p.z)))
			prop_recs.append({"mm": mm, "idx": i, "pos": Vector2(p.x, p.z), "r": maxf(float(p.sx), float(p.sz)) * 0.5})
			var c := base * float(p.shade)
			c.a = 1.0
			mm.set_instance_color(i, c)
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		add_child(mmi)

# ------------------------------------------------------------------ grama
## Tufo: 5 lâminas afiladas e curvadas para fora. Altura 1 (a instância escala), UV.y = altura.
func _grass_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var normals := PackedVector3Array()
	var idx := PackedInt32Array()
	var levels := [0.0, 0.34, 0.66, 0.88]
	var blades := 5
	var brng := RandomNumberGenerator.new()
	brng.seed = 7
	for b in range(blades):
		var ang := TAU * b / blades + brng.randf_range(-0.5, 0.5)
		var out := Vector3(cos(ang), 0, sin(ang))
		var side := Vector3(-out.z, 0, out.x)
		var root := out * brng.randf_range(0.03, 0.13)
		var w0 := brng.randf_range(0.04, 0.06)
		var lean := brng.randf_range(0.12, 0.3)
		var hmul := brng.randf_range(0.75, 1.0)
		var first := verts.size()
		for t in levels:
			var center: Vector3 = root + out * lean * t * t + Vector3(0, t * hmul, 0)
			var w: float = w0 * (1.0 - t * 0.7)
			verts.append(center - side * w)
			verts.append(center + side * w)
			uvs.append(Vector2(0.0, t))
			uvs.append(Vector2(1.0, t))
			normals.append(Vector3.UP)
			normals.append(Vector3.UP)
		verts.append(root + out * lean + Vector3(0, hmul, 0))
		uvs.append(Vector2(0.5, 1.0))
		normals.append(Vector3.UP)
		for l in range(levels.size() - 1):
			var a := first + l * 2
			idx.append_array(PackedInt32Array([a, a + 1, a + 2, a + 1, a + 3, a + 2]))
		var top := first + (levels.size() - 1) * 2
		idx.append_array(PackedInt32Array([top, top + 1, top + 2]))
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

## Paleta da grama em cartões (BinbunGrass usa um degradê amostrado por ruído no mundo): do tom
## escuro do bioma ao seco, passando pelo verde da ponta.
func _grass_palette(g: Dictionary) -> GradientTexture1D:
	var gr := Gradient.new()
	var base: Color = g.base
	var tip: Color = g.tip
	var dry: Color = g.dry
	gr.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
	gr.colors = PackedColorArray([base.lerp(tip, 0.45), tip.darkened(0.12), tip.lightened(0.08), tip.lerp(dry, 0.75)])
	var t := GradientTexture1D.new()
	t.gradient = gr
	t.width = 128
	return t

func _build_grass(gen: Dictionary, noise_tex: Texture2D) -> void:
	var g: Dictionary = GRASS.get(biome_id, GRASS.ruinas)
	var cards := ResourceLoader.exists(GRASS_ATLAS) and not OS.get_cmdline_user_args().has("--oldgrass")
	grass_mat = ShaderMaterial.new()
	var mesh: Mesh
	if cards:
		grass_mat.shader = load("res://run/grass_card.gdshader")
		grass_mat.set_shader_parameter("shape_atlas", load(GRASS_ATLAS))
		grass_mat.set_shader_parameter("color_gradient", _grass_palette(g))
		grass_mat.set_shader_parameter("glow_color", g.tip)
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		q.center_offset = Vector3(0, 0.5, 0)
		mesh = q
	else:
		grass_mat.shader = load("res://run/grass.gdshader")
		grass_mat.set_shader_parameter("base_color", g.base)
		grass_mat.set_shader_parameter("tip_color", g.tip)
		grass_mat.set_shader_parameter("dry_color", g.dry)
		mesh = _grass_mesh()
	grass_mat.set_shader_parameter("glow", g.glow)
	grass_mat.set_shader_parameter("wind_strength", g.wind)
	grass_mat.set_shader_parameter("wind_noise", noise_tex)
	mesh.surface_set_material(0, grass_mat)
	var density: PackedFloat32Array = gen.grass
	var res: int = LevelGen.MAP_RES
	var scale_d: float = float(GameState.data.settings.get("grass_density", 1.0))
	# cartões cobrem mais área que os tufos de lâminas: ficam mais espaçados
	var spacing: float = float(g.spacing) * (1.3 if cards else 1.0) / sqrt(maxf(scale_d, 0.1))
	var height: float = g.height
	var chunks := int(HALF * 2.0 / GRASS_CHUNK)
	var per := int(GRASS_CHUNK / spacing)
	grass_count = 0
	for cz in range(chunks):
		for cx in range(chunks):
			var buf := PackedFloat32Array()
			var x0 := cx * GRASS_CHUNK - HALF
			var z0 := cz * GRASS_CHUNK - HALF
			for iz in range(per):
				for ix in range(per):
					var x := x0 + (ix + rng.randf()) * spacing
					var z := z0 + (iz + rng.randf()) * spacing
					var tx := clampi(int((x + HALF) / (HALF * 2.0) * res), 0, res - 1)
					var tz := clampi(int((z + HALF) / (HALF * 2.0) * res), 0, res - 1)
					var d := density[tz * res + tx]
					if d < 0.06 or rng.randf() > d * 1.15:
						continue
					var yaw := rng.randf() * TAU
					var sy := height * (0.55 + 0.6 * d) * rng.randf_range(0.75, 1.3)
					var sxz := rng.randf_range(0.9, 1.35)
					if cards:
						# cartão: X = largura, Y = altura (o shader vira para a câmera; sem rotação)
						sy *= 1.35
						buf.append_array(PackedFloat32Array([sy * 1.25 * sxz, 0.0, 0.0, x, 0.0, sy, 0.0, 0.0, 0.0, 0.0, 1.0, z]))
						continue
					var c := cos(yaw) * sxz
					var s := sin(yaw) * sxz
					buf.append_array(PackedFloat32Array([c, 0.0, s, x, 0.0, sy, 0.0, 0.0, -s, 0.0, c, z]))
			var n := buf.size() / 12
			if n == 0:
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = n
			mm.buffer = buf
			mm.custom_aabb = AABB(Vector3(x0 - 1.0, -0.2, z0 - 1.0), Vector3(GRASS_CHUNK + 2.0, 1.6, GRASS_CHUNK + 2.0))
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
			grass_count += n

# ------------------------------------------------------------------ borda
func _build_border() -> void:
	if natural:
		if biome_id != "abismo":   # o Abismo é uma ilha sobre o vazio: sem borda
			_build_tree_line()
	elif biome_id != "abismo":
		for side in range(4):
			var w := MeshInstance3D.new()
			var b := BoxMesh.new()
			var horiz := side < 2
			b.size = Vector3(HALF * 2.0 + 4.0, 3.5, 2.0) if horiz else Vector3(2.0, 3.5, HALF * 2.0 + 4.0)
			w.mesh = b
			var wm := StandardMaterial3D.new()
			wm.albedo_color = (biome.obstacle as Color).darkened(0.35)
			wm.roughness = 0.95
			w.material_override = wm
			var off := HALF + 1.0
			w.position = [Vector3(0, 1.75, -off), Vector3(0, 1.75, off), Vector3(-off, 1.75, 0), Vector3(off, 1.75, 0)][side]
			add_child(w)
	# anel da arena circular (aparece quando a arena fecha)
	ring_mesh = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.97
	tor.outer_radius = 1.0
	tor.rings = 96
	tor.ring_segments = 6
	ring_mesh.mesh = tor
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = Color(0.9, 0.2, 0.25)
	ring_mesh.material_override = rm
	ring_mesh.visible = false
	add_child(ring_mesh)

## Borda natural: duas fileiras de árvores e rochas do kit em volta da arena, no lugar da muralha.
func _build_tree_line() -> void:
	var trees: Array = KIT_TREES.get(biome_id, KIT_TREES.ruinas)
	var tint: Color = KIT_TINT.get(biome_id, Color.WHITE)
	var groups := {}
	var step := 3.2
	var n := int(HALF * 2.0 / step) + 2
	for side in range(4):
		for i in range(n):
			for row in range(2):
				var along := -HALF - 2.0 + i * step + rng.randf_range(-0.8, 0.8)
				var out := HALF + 1.6 + row * 3.0 + rng.randf_range(-0.6, 0.6)
				var pos: Vector2 = [Vector2(along, -out), Vector2(along, out), Vector2(-out, along), Vector2(out, along)][side]
				var rock := rng.randf() < 0.3
				var name_: String = KIT_ROCKS[rng.randi() % KIT_ROCKS.size()] if rock else trees[rng.randi() % trees.size()]
				var m := kit_model(name_, rock and biome_id == "deserto")
				if m.is_empty():
					continue
				var size := rng.randf_range(2.4, 3.4) if rock else rng.randf_range(4.6, 6.4)
				var c := tint * rng.randf_range(0.75, 1.0)
				c.a = 1.0
				_kit_batch(groups, m, name_, _kit_xf(m, pos.x, pos.y, rng.randf() * TAU, size, "w" if rock else "h"), c)
	_kit_flush(groups, true)

## Abre espaço em volta de um ponto (baú, altar, santuário, portal): some com árvores, rochas,
## paredes e enfeites que ocupem o círculo e libera as células bloqueadas. Devolve se a grade mudou
## (aí quem chamou atualiza o flow field da horda com HordeSim.SetBlocked).
func clear_area(center: Vector2, radius: float) -> bool:
	var gone := smash(center, radius)
	var disc := _unblock_disc(center, radius)
	return disc or not gone.is_empty()

## Remove árvores/pedras que encostam no círculo e libera a colisão DELAS (não só a do círculo): a célula
## de cada objeto escondido volta a ser livre, a não ser que outro objeto ainda visível a ocupe.
## Devolve as posições dos objetos removidos (para efeitos: interagíveis, chefe quebrando o cenário).
func smash(center: Vector2, radius: float) -> Array:
	var hidden := Basis.from_scale(Vector3.ZERO)
	var gone: Array = []
	for rec in prop_recs:
		if rec.get("hidden", false):
			continue
		if (rec.pos as Vector2).distance_to(center) < radius + float(rec.r) * 0.8:
			var mm: MultiMesh = rec.mm
			mm.set_instance_transform(int(rec.idx), Transform3D(hidden, Vector3(rec.pos.x, -50.0, rec.pos.y)))
			rec["hidden"] = true
			gone.append(rec)
	if gone.is_empty():
		return []
	for rec in gone:
		var reach: float = float(rec.r) + CELL * 0.5
		var cr := int(ceil(reach / CELL)) + 1
		var cx := int(floor((rec.pos.x + HALF) / CELL))
		var cz := int(floor((rec.pos.y + HALF) / CELL))
		for dz in range(-cr, cr + 1):
			for dx in range(-cr, cr + 1):
				var x := cx + dx
				var z := cz + dz
				if x < 0 or z < 0 or x >= GW or z >= GW or blocked[z * GW + x] != 1:
					continue
				var cc := Vector2((x + 0.5) * CELL - HALF, (z + 0.5) * CELL - HALF)
				if cc.distance_to(rec.pos) <= reach and not _cell_has_visible_prop(cc):
					blocked[z * GW + x] = 0
	var out: Array = []
	for rec in gone:
		out.append(rec.pos)
	return out

func _cell_has_visible_prop(cc: Vector2) -> bool:
	for rec in prop_recs:
		if not rec.get("hidden", false) and (rec.pos as Vector2).distance_to(cc) <= float(rec.r) + CELL * 0.35:
			return true
	return false

## Libera as células de um disco (o caminho até o interagível).
func _unblock_disc(center: Vector2, radius: float) -> bool:
	var changed := false
	var cr := int(ceil(radius / CELL)) + 1
	var cx := int(floor((center.x + HALF) / CELL))
	var cz := int(floor((center.y + HALF) / CELL))
	for dz in range(-cr, cr + 1):
		for dx in range(-cr, cr + 1):
			var x := cx + dx
			var z := cz + dz
			if x < 0 or z < 0 or x >= GW or z >= GW:
				continue
			var cc := Vector2((x + 0.5) * CELL - HALF, (z + 0.5) * CELL - HALF)
			if cc.distance_to(center) <= radius + CELL * 0.5 and blocked[z * GW + x] == 1:
				blocked[z * GW + x] = 0
				changed = true
	return changed

func set_radius(r: float) -> void:
	radius = r
	ring_mesh.visible = r < 80.0
	ring_mesh.scale = Vector3(r, 6.0, r)
	ring_mesh.position.y = 0.3

# ------------------------------------------------------------------ colisão
func is_blocked(x: float, z: float) -> bool:
	var cx := int(floor((x + HALF) / CELL))
	var cz := int(floor((z + HALF) / CELL))
	if cx < 0 or cz < 0 or cx >= GW or cz >= GW:
		return true
	return blocked[cz * GW + cx] == 1

## Livre para um círculo de raio r (testa 4 pontos cardeais + centro).
func is_free(x: float, z: float, r: float) -> bool:
	if x * x + z * z > (radius - r) * (radius - r):
		return false
	return not (is_blocked(x, z) or is_blocked(x + r, z) or is_blocked(x - r, z) or is_blocked(x, z + r) or is_blocked(x, z - r))

## Move um círculo com deslizamento nos eixos.
func move_circle(pos: Vector2, delta: Vector2, r: float) -> Vector2:
	var nx := pos.x + delta.x
	if not is_free(nx, pos.y, r):
		nx = pos.x
	var nz := pos.y + delta.y
	if not is_free(nx, nz, r):
		nz = pos.y
	var out := Vector2(nx, nz)
	if radius < 80.0 and out.length() > radius - r:
		out = out.normalized() * (radius - r)
	return out

## Ponto caminhável aleatório a uma distância [min_d, max_d] de `from`. Devolve Vector2(NAN, NAN) se falhar.
func random_point_near(from: Vector2, min_d: float, max_d: float, tries: int = 12) -> Vector2:
	for i in range(tries):
		var ang := rng.randf() * TAU
		var d := rng.randf_range(min_d, max_d)
		var p := from + Vector2(cos(ang), sin(ang)) * d
		var lim := minf(HALF - 1.5, radius - 1.5)
		p.x = clampf(p.x, -lim, lim)
		p.y = clampf(p.y, -lim, lim)
		if radius < 80.0 and p.length() > lim:
			p = p.normalized() * lim
		if p.distance_to(from) >= min_d * 0.6 and not is_blocked(p.x, p.y):
			return p
	return Vector2(NAN, NAN)
