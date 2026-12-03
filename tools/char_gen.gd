class_name CharGen
extends RefCounted
## Gera um personagem a partir de uma receita e exporta para os dois caminhos do jogo:
##  - cena com esqueleto (jogador / lacaios): assets/generated/<nome>.scn, com a mesma estrutura dos FBX
##    (raiz/RigPawn/Skeleton3D/malha + raiz/AnimationPlayer), que Visuals.Actor instancia;
##  - horda: assets/baked/<nome>.mesh.res + <nome>.vat.res + entrada no characters.json (via CharBake),
##    que Visuals.setup_horde e run/vat_horde.gdshader já sabem usar.
## A entrada no characters.json leva "generated": true e "scene": caminho da cena.

const OUT_SCENES := "res://assets/generated"

static var _material: StandardMaterial3D

## Material único dos personagens gerados: cor de vértice chapada (sRGB, como o albedo dos FBX), sem brilho.
static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = 1.0
		_material.metallic_specular = 0.5
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _material

## Monta o personagem (sem gravar nada). `recipe` é a receita crua (como no JSON).
## Devolve {node, skeleton, mesh_instance, player, builder (CharMesh), to_skel, recipe (resolvida), tris, bounds}.
static func build(recipe: Dictionary) -> Dictionary:
	var r := CharRecipe.resolve(recipe)
	var rig := CharRig.build(r)
	var skel: Skeleton3D = rig.skeleton
	var m := CharMesh.new()
	m.setup_bones(skel)
	CharParts.build(m, r, rig.dims)
	var rig_xform: Transform3D = rig.rig_xform
	var to_skel := rig_xform.affine_inverse()

	var root := Node3D.new()
	root.name = str(r.name)
	var pawn := Node3D.new()
	pawn.name = "RigPawn"
	pawn.transform = rig_xform
	root.add_child(pawn)
	skel.name = "Skeleton3D"
	pawn.add_child(skel)
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = m.to_array_mesh(to_skel, material())
	mi.skin = skel.create_skin_from_rest_transforms()
	skel.add_child(mi)
	mi.skeleton = NodePath("..")
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	root.add_child(ap)
	ap.add_animation_library("", rig.library)
	for n: Node in [pawn, skel, mi, ap]:
		n.owner = root
	return {"node": root, "skeleton": skel, "mesh_instance": mi, "player": ap, "builder": m, "to_skel": to_skel,
		"recipe": r, "tris": m.tri_count(), "bounds": m.bounds()}

## Bake de horda em memória (o nó precisa estar na árvore). Devolve {mesh, image, info} ou {}.
static func bake_horde(built: Dictionary) -> Dictionary:
	var m: CharMesh = built.builder
	var skel: Skeleton3D = built.skeleton
	var mi: MeshInstance3D = built.mesh_instance
	var r: Dictionary = built.recipe
	return CharBake.bake(m.to_src(built.to_skel), skel, mi.skin, built.player, CharBake.rel_xform(built.node, skel), r.clip, CharBake.FRAMES, built.bounds)

## Gera e grava tudo. `host` é qualquer nó na árvore (o bake amostra a animação nele).
## Devolve a entrada gravada no characters.json ({} em caso de erro).
static func export_recipe(recipe: Dictionary, host: Node, baked_dir: String = CharBake.OUT, scene_dir: String = OUT_SCENES) -> Dictionary:
	var built := build(recipe)
	var root: Node3D = built.node
	var name_: String = built.recipe.name
	host.add_child(root)
	var baked := bake_horde(built)
	if baked.is_empty():
		push_error("personagem %s: clipe %s não existe" % [name_, built.recipe.clip])
		root.free()
		return {}
	CharBake.save(name_, baked, baked_dir)
	# cena com esqueleto, na pose de descanso
	(built.skeleton as Skeleton3D).reset_bone_poses()
	host.remove_child(root)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(scene_dir))
	var scene_path := scene_dir.path_join(name_ + ".scn")
	var packed := PackedScene.new()
	packed.pack(root)
	var err := ResourceSaver.save(packed, scene_path, ResourceSaver.FLAG_COMPRESS)
	root.free()
	if err != OK:
		push_error("personagem %s: não consegui gravar %s" % [name_, scene_path])
		return {}
	var info: Dictionary = baked.info
	info["generated"] = true
	info["scene"] = scene_path
	info["body"] = built.recipe.body
	info["clip"] = built.recipe.clip
	CharBake.merge_meta({name_: info}, baked_dir)
	return info

## Regenera todas as receitas salvas (ou só as de `only`). Devolve {nome: info}.
static func export_all(host: Node, only: PackedStringArray = PackedStringArray()) -> Dictionary:
	var out := {}
	for name_ in CharRecipe.list_names():
		if not only.is_empty() and not only.has(name_):
			continue
		var info := export_recipe(CharRecipe.load_recipe(name_), host)
		if not info.is_empty():
			out[name_] = info
			print("%s: corpo=%s clipe=%s tris=%d verts=%d altura bruta=%.3f" % [name_, info.body, info.clip, info.tris, info.verts, info.height])
	return out
