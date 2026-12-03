extends Node
## Valida os personagens gerados (tools/character_maker.tscn). Uso:
##   godot --headless --path . res://tools/character_maker.tscn -- --export-all   (gera as saídas)
##   godot --headless --path . res://tests/test_chargen.tscn
## Confere, para cada receita: malha em memória (pesos normalizados, determinismo), saídas da horda
## (malha + VAT + characters.json coerentes e em dia com a receita) e a cena com esqueleto tocando,
## via Visuals.Actor, os clipes que o jogo usa.

const GAME_CLIPS := ["idle_a", "run_a", "walk_a", "dash_a", "collapse_a", "melee_onehand_slice_a"]
const PLATFORMER_CLIPS := ["idle", "run", "walk", "jump", "land", "punch_1"]

var checks := 0
var fails := 0

func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("  FALHA: ", msg)

func _ready() -> void:
	GameState.no_save = true
	GameState.new_game()
	var names := CharRecipe.list_names()
	check(names.size() >= 5, "esperava pelo menos 5 receitas em " + CharRecipe.DIR)
	for needed in ["maga", "arauto", "cultista", "cultista_brasa", "totem_pacto", "fera_estouro"]:
		check(names.has(needed), "receita de exemplo ausente: " + needed)
	var meta := CharBake.read_meta()
	for fbx in ["hero_m", "ogre", "skeleton_guard_light"]:
		check(meta.has(fbx) and not meta[fbx].has("generated"), "entrada do pacote sumiu do characters.json: " + fbx)
	for n in names:
		print("== ", n)
		_check_recipe(n, meta)
	_check_variant()
	_check_random()
	_check_family_variants(meta)
	# o caminho antigo (FBX) continua valendo
	var hero := Visuals.make_actor("hero_m", 1.9)
	add_child(hero)
	check(hero.ok and hero.skeleton.find_bone("DEF_hand_R") >= 0, "Actor do FBX hero_m quebrou")
	hero.queue_free()
	print("TEST CHARGEN: %d verificações, %d falhas" % [checks, fails])
	get_tree().quit(1 if fails > 0 else 0)

func _check_recipe(n: String, meta: Dictionary) -> void:
	var recipe := CharRecipe.load_recipe(n)
	var built := CharGen.build(recipe)
	var m: CharMesh = built.builder
	var skel: Skeleton3D = built.skeleton
	var body: String = built.recipe.body
	add_child(built.node)

	# ---- malha em memória
	check(m.tri_count() >= 100 and m.tri_count() <= 4100, "%s: %d triângulos (fora de 100–4100)" % [n, m.tri_count()])
	check(m.bones.size() == m.pos.size() * 4 and m.weights.size() == m.pos.size() * 4, n + ": 4 ossos/pesos por vértice")
	var bad_w := 0
	var bad_b := 0
	for v in range(m.pos.size()):
		var sum := 0.0
		for k in range(4):
			sum += m.weights[v * 4 + k]
			if m.bones[v * 4 + k] < 0 or m.bones[v * 4 + k] >= skel.get_bone_count():
				bad_b += 1
		if absf(sum - 1.0) > 0.001:
			bad_w += 1
	check(bad_w == 0, "%s: %d vértices com pesos que não somam 1" % [n, bad_w])
	check(bad_b == 0, "%s: %d índices de osso inválidos" % [n, bad_b])
	var b: AABB = built.bounds
	check(absf(b.position.y) < 0.03, "%s: pés fora do chão (y mínimo = %.3f)" % [n, b.position.y])
	check(absf(b.get_center().x) < 0.05, n + ": malha descentrada em X")
	if body == "humanoide":
		check(skel.get_bone_count() == 16 and skel.find_bone("DEF_hand_R") >= 0 and skel.find_bone("DEF_calf_L.001") >= 0, n + ": esqueleto de 16 ossos do pacote")
		check(b.size.y > 2.2 and b.size.y < 3.8, "%s: altura bruta %.2f fora do padrão do pacote" % [n, b.size.y])
	# malha da cena: skin + normais chapadas
	var mi: MeshInstance3D = built.mesh_instance
	var arr := mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	check(verts.size() % 3 == 0 and (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array).size() == verts.size(), n + ": malha da cena sem normais por face")
	check((arr[Mesh.ARRAY_WEIGHTS] as PackedFloat32Array).size() == verts.size() * 4, n + ": malha da cena sem pesos")
	check(mi.skin != null and mi.skin.get_bind_count() == skel.get_bone_count(), n + ": skin sem um bind por osso")
	# determinismo: mesma receita = mesma malha
	var again := CharGen.build(recipe)
	check((again.builder as CharMesh).pos == m.pos and (again.builder as CharMesh).idx == m.idx, n + ": geração não é determinística")
	(again.node as Node).free()

	# ---- saídas da horda
	var mesh_path := CharBake.OUT.path_join(n + ".mesh.res")
	var vat_path := CharBake.OUT.path_join(n + ".vat.res")
	var ok_files := ResourceLoader.exists(mesh_path) and ResourceLoader.exists(vat_path) and meta.has(n)
	check(ok_files, n + ": faltam saídas em assets/baked (rode a ferramenta com --export-all)")
	if ok_files:
		var info: Dictionary = meta[n]
		var mesh: Mesh = load(mesh_path)
		var vat: Texture2D = load(vat_path)
		var img := vat.get_image()
		var a2 := mesh.surface_get_arrays(0)
		var hv: PackedVector3Array = a2[Mesh.ARRAY_VERTEX]
		var uv2: PackedVector2Array = a2[Mesh.ARRAY_TEX_UV2]
		check(mesh.get_surface_count() == 1 and a2[Mesh.ARRAY_COLOR] != null and uv2.size() == hv.size(), n + ": malha da horda sem cor/UV2")
		check(img.get_width() == hv.size() and img.get_height() == int(info.frames), "%s: VAT %dx%d não bate com %d vértices × %d quadros" % [n, img.get_width(), img.get_height(), hv.size(), int(info.frames)])
		check(img.get_format() == Image.FORMAT_RGBF, n + ": VAT não é RGBF")
		check(int(info.verts) == hv.size() and int(info.tris) == (a2[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, n + ": characters.json não bate com a malha")
		check(info.get("generated", false) and ResourceLoader.exists(str(info.get("scene", ""))), n + ": entrada sem 'generated'/'scene'")
		var src: Dictionary = m.to_src(built.to_skel)
		check((src.pos as PackedVector3Array).size() == hv.size(), n + ": saída desatualizada em relação à receita (reexporte)")
		check(absf(float(info.height) - b.size.y) < 0.01, n + ": height do characters.json difere da malha")
		var ok_uv := true
		for v in range(uv2.size()):
			if int(uv2[v].x) != v:
				ok_uv = false
		check(ok_uv, n + ": UV2.x não é o índice do vértice")
		# quadro 0 normalizado: altura ~1, pés em 0; e a animação mexe os vértices
		var lo := INF
		var hi := -INF
		var moved := 0.0
		var finite := true
		for v in range(img.get_width()):
			var c0 := img.get_pixel(v, 0)
			var c8 := img.get_pixel(v, img.get_height() / 2)
			lo = minf(lo, c0.g)
			hi = maxf(hi, c0.g)
			moved = maxf(moved, Vector3(c0.r - c8.r, c0.g - c8.g, c0.b - c8.b).length())
			if not (is_finite(c0.r) and is_finite(c0.g) and is_finite(c0.b)):
				finite = false
		check(finite, n + ": VAT com valores inválidos")
		check(lo > -0.25 and hi > 0.6 and hi < 1.4, "%s: quadro 0 fora da normalização (y de %.2f a %.2f)" % [n, lo, hi])
		check(moved > 0.02, "%s: a VAT não anima (deslocamento máximo %.4f)" % [n, moved])
	built.node.queue_free()

	# ---- cena com esqueleto pelo caminho do jogo
	var actor := Visuals.make_actor(n, 1.8)
	add_child(actor)
	check(actor.ok, n + ": Visuals.make_actor não aceitou o personagem gerado")
	if actor.ok:
		var clips: Array = GAME_CLIPS
		match body:
			"totem":
				clips = ["idle_a"]
			"plataforma":
				clips = PLATFORMER_CLIPS
		for clip: String in clips:
			var full := Visuals.ANIM_PREFIX + clip
			check(actor.anim.has_animation(full), "%s: sem o clipe %s" % [n, clip])
			if not actor.anim.has_animation(full):
				continue
			actor.current = ""
			actor.play(clip, 1.0, 0.0)
			check(actor.anim.current_animation == full, "%s: não tocou %s" % [n, clip])
			var len := actor.anim.get_animation(full).length
			var p0 := _pose(actor, len * 0.1)
			var p1 := _pose(actor, len * 0.55)
			check(p0 != p1, "%s: %s não move o esqueleto" % [n, clip])
		if body == "humanoide":
			actor.attach_weapon("staff_orb", "DEF_hand_R")
			check(not actor.skeleton.find_children("*", "BoneAttachment3D", true, false).is_empty(), n + ": não prendeu arma na mão")
		# escala pedida: a malha fica com ~1,8 m
		var inst := actor.get_child(0) as Node3D
		check(absf(inst.scale.x * float(meta.get(n, {}).get("height", 0.0)) - 1.8) < 0.01, n + ": Actor não escalou pela height")
	actor.queue_free()

func _pose(actor: Visuals.Actor, t: float) -> Array:
	actor.anim.seek(t, true)
	var out: Array = []
	for bidx in range(actor.skeleton.get_bone_count()):
		out.append(actor.skeleton.get_bone_pose(bidx))
	return out

## A variação herda da receita-base e só troca o que declara.
func _check_variant() -> void:
	var base := CharRecipe.resolve(CharRecipe.load_recipe("cultista"))
	var v := CharRecipe.resolve(CharRecipe.load_recipe("cultista_brasa"))
	check(v.body == base.body and v.headgear == base.headgear and v.skirt == base.skirt, "variação não herdou a receita-base")
	check(v.pal.primary != base.pal.primary and float(v.horns) > 0.0 and float(base.horns) == 0.0, "variação não aplicou recoloração/acessórios")
	check(v.pal.skin == base.pal.skin, "variação mudou cor que não declarou")

## Sorteio por semente: determinístico e sempre gera algo válido nos três corpos.
func _check_random() -> void:
	for body: String in CharRecipe.BODIES:
		for s in [1, 2, 3, 99]:
			var a := CharRecipe.randomized("t", body, s)
			var b := CharRecipe.randomized("t", body, s)
			check(JSON.stringify(a) == JSON.stringify(b), "sorteio não determinístico (%s, %d)" % [body, s])
			var built := CharGen.build(a)
			var m: CharMesh = built.builder
			check(m.tri_count() > 50 and m.tri_count() <= 4100, "sorteio %s/%d: %d triângulos" % [body, s, m.tri_count()])
			(built.node as Node).free()

## Famílias por bioma: 5 variações de cada inimigo, exportadas, e o sorteio por run as usa.
func _check_family_variants(meta: Dictionary) -> void:
	var picked := {}
	for biome in DB.BIOMES:
		for idx in Visuals.FAMILY_ROLE:
			var base := "%s_%s" % [biome, Visuals.FAMILY_ROLE[idx]]
			for n in range(1, Visuals.FAMILY_VARIANTS + 1):
				var v := "%s_v%d" % [base, n]
				check(meta.has(v), "variação não exportada: " + v)
				var r := CharRecipe.load_recipe(v)
				check(str(r.get("base", "")) == base and not (r.get("params", {}).is_empty() and r.get("palette", {}).is_empty()),
					v + ": deveria herdar de %s e mudar alguma coisa" % base)
	# o sorteio usa a base e as variações (20 runs simuladas do mesmo tipo)
	var e: Dictionary = DB.ENEMIES.swarm
	for i in range(40):
		Visuals._variant_t = -100000
		picked[Visuals.family_model(e, "ruinas")] = true
	check(picked.size() >= 4, "o sorteio por run quase não varia: %s" % str(picked.keys()))
	for m in picked:
		check(str(m).begins_with("ruinas_enxame"), "sorteio devolveu modelo de outro tipo: " + str(m))
