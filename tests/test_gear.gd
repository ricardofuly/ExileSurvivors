extends Node
## Valida o equipamento gerado (aba Equipamentos de tools/character_maker.tscn). Uso:
##   godot --headless --path . res://tools/character_maker.tscn -- --export-gear   (gera as saídas)
##   godot --headless --path . res://tests/test_gear.tscn
## Confere: toda base do ItemDB, gema e suporte do DB tem receita, malha, ícone e entrada no manifesto;
## as malhas estão em dia com as receitas; armas no espaço das armas do pacote; armaduras com pesos
## normalizados nos ossos certos; e a API do jogo (Visuals.icon / weapon_node / Actor.attach_weapon / attach_gear).

const PACK_SWORD := "res://assets/characters/FBX Assets/Weapons and Others/sword.fbx"
const LONG := ["lamina", "haste", "cajado"]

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
	var names := GearRecipe.list_names()
	var man := GearGen.read_manifest()
	# ---- cobertura dos dados do jogo
	for b in ItemDB.BASES:
		check(names.has("item_" + b), "base do ItemDB sem receita: " + b)
		check(Visuals.item_icon(b) != null, "base do ItemDB sem ícone: " + b)
	for g in DB.GEMS:
		check(names.has("gem_" + g), "gema sem receita: " + g)
		check(Visuals.gem_icon(g) != null, "gema sem ícone: " + g)
	for s in DB.SUPPORTS:
		check(names.has("sup_" + s), "suporte sem receita: " + s)
		check(Visuals.support_icon(s) != null, "suporte sem ícone: " + s)
	var pack_len := Visuals.weapon_mesh("sword").get_aabb().get_longest_axis_size()
	for n in names:
		_check_recipe(n, man, pack_len)
	_check_random()
	_check_game_api()
	print("TEST GEAR: %d receitas, %d verificações, %d falhas" % [names.size(), checks, fails])
	# solta os atores e o cache de ícones antes de sair (senão o Godot acusa recursos vazados)
	Visuals.reload_gear()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit(1 if fails > 0 else 0)

func _check_recipe(n: String, man: Dictionary, pack_len: float) -> void:
	var b := GearGen.build(GearRecipe.load_recipe(n))
	var r: Dictionary = b.recipe
	var m: CharMesh = b.builder
	check(m.tri_count() >= 8 and m.tri_count() <= 4100, "%s: %d triângulos" % [n, m.tri_count()])
	var bad_w := 0
	for v in range(m.pos.size()):
		var sum := 0.0
		for k in range(4):
			sum += m.weights[v * 4 + k]
		if absf(sum - 1.0) > 0.001:
			bad_w += 1
	check(bad_w == 0, "%s: %d vértices com pesos que não somam 1" % [n, bad_w])
	# determinismo
	var again := GearGen.build(GearRecipe.load_recipe(n))
	check((again.builder as CharMesh).pos == m.pos and (again.builder as CharMesh).idx == m.idx, n + ": geração não é determinística")
	GearGen.free_built(again)
	if r.skinned:
		_check_wearable(n, b)
	elif r.group == "arma" and LONG.has(r.builder):
		# espaço das armas do pacote: maior eixo em Y, lâmina/ponta para −Y, empunhadura perto da origem
		var a := GearGen.mesh_of(b).get_aabb()
		check(a.get_longest_axis_index() == Vector3.AXIS_Y, n + ": maior eixo não é Y")
		check(-a.position.y > a.end.y, n + ": a ponta não aponta para −Y")
		check(a.position.y < 0.0 and a.end.y > 0.0, n + ": empunhadura fora da origem")
		var ratio := a.get_longest_axis_size() / pack_len
		check(ratio > 0.3 and ratio < 1.6, "%s: tamanho %.2f× a espada do pacote" % [n, ratio])
	# ---- saídas
	var info: Dictionary = man.get(n, {})
	check(not info.is_empty(), n + ": fora do manifesto (rode --export-gear)")
	if not info.is_empty():
		check(info.kind == r.kind and bool(info.skinned) == bool(r.skinned), n + ": manifesto não bate com a receita")
		check(int(info.tris) == m.tri_count(), n + ": saída desatualizada em relação à receita (reexporte)")
		var mesh: Mesh = load(str(info.mesh)) if ResourceLoader.exists(str(info.mesh)) else null
		check(mesh != null, n + ": malha não carrega")
		if mesh != null:
			var arr := mesh.surface_get_arrays(0)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			check(verts.size() == m.tri_count() * 3, n + ": malha exportada com contagem de vértices errada")
			check(arr[Mesh.ARRAY_COLOR] != null and arr[Mesh.ARRAY_NORMAL] != null, n + ": malha sem cor/normal")
			check((arr[Mesh.ARRAY_BONES] != null) == bool(r.skinned), n + ": ossos na malha não batem com 'vestível'")
		var img := Image.load_from_file(ProjectSettings.globalize_path(str(info.icon)))
		check(img != null and img.get_width() == GearGen.ICON_SIZE and img.get_height() == GearGen.ICON_SIZE, n + ": ícone ausente ou fora de 128×128")
		if img != null and not img.is_empty():
			var solid := 0
			var edge := 0
			for y in range(img.get_height()):
				for x in range(img.get_width()):
					if img.get_pixel(x, y).a > 0.5:
						solid += 1
						if x == 0 or y == 0 or x == img.get_width() - 1 or y == img.get_height() - 1:
							edge += 1
			var frac := solid / float(img.get_width() * img.get_height())
			check(frac > 0.03 and frac < 0.85, "%s: ícone com %.0f%% de área preenchida" % [n, frac * 100.0])
			check(edge == 0, n + ": ícone encosta na borda (cortado)")
	GearGen.free_built(b)

## Armaduras: cada peça só puxa os ossos da sua região do corpo.
func _check_wearable(n: String, b: Dictionary) -> void:
	var m: CharMesh = b.builder
	var r: Dictionary = b.recipe
	var skel: Skeleton3D = b.skeleton
	var allowed: Array
	match r.builder:
		"elmo": allowed = ["DEF_head", "DEF_spine"]
		"botas": allowed = ["DEF_thigh_L.001", "DEF_calf_L", "DEF_calf_L.001", "DEF_foot_L", "DEF_thigh_R.001", "DEF_calf_R", "DEF_calf_R.001", "DEF_foot_R"]
		_: allowed = ["DEF_spine", "DEF_pelvis", "DEF_thigh_L.001", "DEF_thigh_R.001", "DEF_calf_L", "DEF_calf_R"]
	var stray := {}
	for v in range(m.pos.size()):
		for k in range(4):
			if m.weights[v * 4 + k] > 0.0:
				var bn := skel.get_bone_name(m.bones[v * 4 + k])
				if not allowed.has(bn):
					stray[bn] = true
	check(stray.is_empty(), "%s: pesos em ossos fora da região: %s" % [n, stray.keys()])
	var bd := m.bounds()
	# a gola do capuz desce até os ombros (y ≈ 1,8)
	var expect := {"elmo": [1.75, 3.3], "botas": [-0.02, 1.05], "peitoral": [0.0, 2.6]}.get(r.builder, [0.0, 3.5]) as Array
	check(bd.position.y >= float(expect[0]) - 0.05 and bd.end.y <= float(expect[1]) + 0.05, "%s: fora da altura esperada (%.2f–%.2f)" % [n, bd.position.y, bd.end.y])
	if r.builder != "elmo":
		check(absf(bd.get_center().x) < 0.05, n + ": peça descentrada em X")

## Sorteio: determinístico e sempre gera algo válido em todos os tipos.
func _check_random() -> void:
	for kind: String in GearRecipe.KINDS:
		for s in [1, 7, 42]:
			var a := GearRecipe.randomized("t", kind, s)
			check(JSON.stringify(a) == JSON.stringify(GearRecipe.randomized("t", kind, s)), "sorteio não determinístico (%s, %d)" % [kind, s])
			var b := GearGen.build(a)
			var m: CharMesh = b.builder
			check(m.tri_count() >= 8 and m.tri_count() <= 4100, "sorteio %s/%d: %d triângulos" % [kind, s, m.tri_count()])
			var img := GearGen.icon_of(b)
			check(not img.is_empty() and img.get_used_rect().size.x > 10, "sorteio %s/%d: ícone vazio" % [kind, s])
			GearGen.free_built(b)

func _check_game_api() -> void:
	for w in ["item_sword", "sword"]:
		var node := Visuals.weapon_node(w, 1.0)
		check(node != null, "Visuals.weapon_node não montou " + w)
		if node != null:
			node.free()
	check(Visuals.weapon_mesh("item_plate") == null, "armadura vestível não deveria servir como arma")
	for model in ["hero_m", "maga"]:
		var a := Visuals.make_actor(model, 1.9)
		add_child(a)
		check(a.ok, model + ": Actor não montou")
		if not a.ok:
			continue
		a.attach_weapon("item_sword", "DEF_hand_R")
		a.attach_weapon("item_shield", "DEF_hand_L")
		check(a.skeleton.find_children("*", "BoneAttachment3D", true, false).size() == 2, model + ": não prendeu as armas geradas")
		for g in ["item_plate", "item_iron_helm", "item_greaves"]:
			var mi := a.attach_gear(g)
			check(mi != null and mi.skin != null and mi.skin.get_bind_count() == a.skeleton.get_bone_count(), "%s: não vestiu %s" % [model, g])
		check(a.attach_gear("item_sword") == null, model + ": vestiu uma arma como armadura")
		a.remove_gear("item_plate")
		check(not a.skeleton.has_node("gear_item_plate"), model + ": remove_gear não tirou a peça")
		a.play("run_a")
		a.queue_free()
	# jogador: make_class_actor veste o equipamento (arma gerada no lugar da padrão da classe)
	var eq := {"weapon": {"base": "sword"}, "offhand": {"base": "shield"}, "helmet": {"base": "iron_helm"},
		"armor": {"base": "plate"}, "boots": {"base": "greaves"}, "ring1": {"base": "ring_fire"}}
	for cls in ["vanguarda", "arcanista"]:
		var p := Visuals.make_class_actor(cls, 1.9, eq)
		add_child(p)
		if p.ok:
			var atts := p.skeleton.find_children("*", "BoneAttachment3D", true, false)
			check(atts.size() == 2, "%s: esperava 2 armas na mão, tem %d" % [cls, atts.size()])
			check(p.skeleton.has_node("gear_item_plate") and p.skeleton.has_node("gear_item_greaves"), cls + ": não vestiu peitoral/botas")
			check(p.skeleton.has_node("gear_item_iron_helm") == (cls != "arcanista"), cls + ": regra do elmo (a maga usa chapéu) falhou")
		p.queue_free()
	var archer := Visuals.make_class_actor("cacadora", 1.9, {"weapon": {"base": "bow"}, "offhand": {"base": "quiver"}})
	add_child(archer)
	if archer.ok:
		var atts2 := archer.skeleton.find_children("*", "BoneAttachment3D", true, false)
		check(atts2.size() == 1 and (atts2[0] as BoneAttachment3D).bone_name == "DEF_hand_L", "cacadora: o arco deveria ir sozinho na mão esquerda")
	archer.queue_free()
	# tela de loot: cada item ganha o ícone da sua base
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var loot_items: Array = []
	for i in range(6):
		loot_items.append(Items.generate(10, i % 4, "", rng))
	var loot: Control = Control.new()
	loot.set_script(load("res://hub/loot_screen.gd"))
	loot.set("result", {"items": loot_items, "biome": "Teste", "tier": 1})
	add_child(loot)
	var shown := 0
	for tr in loot.find_children("*", "TextureRect", true, false):
		if (tr as TextureRect).texture != null and (tr as TextureRect).custom_minimum_size == Vector2(48, 48):
			shown += 1
	check(shown == loot_items.size(), "tela de loot: %d de %d itens com ícone" % [shown, loot_items.size()])
	loot.queue_free()
	var plain := Visuals.make_class_actor("vanguarda", 1.9, {})
	add_child(plain)
	if plain.ok:
		check(plain.skeleton.find_children("*", "BoneAttachment3D", true, false).size() == 2, "vanguarda sem equipamento: perdeu as armas padrão")
	plain.queue_free()
