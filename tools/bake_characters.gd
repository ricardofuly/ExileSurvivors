extends Node
## Ferramenta offline: assa os personagens FBX para a horda (GDD §16.2 — "animação via vertex shader").
## Para cada personagem: funde as superfícies numa só (cor do material → cor de vértice), escolhe um LOD,
## e grava a animação em loop numa textura (VAT: largura = vértices, altura = quadros).
## Saída em res://assets/baked/: <nome>.mesh.res, <nome>.vat.res e characters.json.
## O bake em si mora em tools/char_bake.gd (CharBake), que os personagens gerados
## (tools/character_maker.tscn) também usam; as entradas deles no characters.json são preservadas.
##
## Rodar (só quando os FBX mudarem):
##   godot --headless --path . res://tools/bake_characters.tscn
## `-- --out=res://pasta` grava em outro lugar (para comparar sem tocar no assets/baked).

const SRC := "res://assets/characters/FBX Assets/Characters"
## nome -> [clipe, fração máxima de triângulos desejada (LOD)]
const JOBS := {
	"skeleton_guard_light": ["run_a", 0.45],
	"skeleton_guard_heavy": ["run_a", 0.5],
	"skeleton_mage": ["walk_a", 0.5],
	"skeleton_reaper": ["walk_a", 0.6],
	"ogre": ["walk_a", 1.0],
	"ogre_mage": ["walk_a", 1.0],
	"ogre_guard_light": ["walk_a", 1.0],
	"ogre_guard_heavy": ["walk_a", 1.0],
	"villager_m": ["run_a", 0.7],
	"villager_f": ["idle_a", 1.0],
}

func _ready() -> void:
	var out := CharBake.OUT
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	var meta := {}
	for name_ in JOBS:
		var info := _bake(name_, JOBS[name_][0], JOBS[name_][1], out)
		if not info.is_empty():
			meta[name_] = info
	# altura bruta dos heróis (para escalar os modelos com esqueleto)
	for hero in ["hero_m", "hero_f"]:
		var inst: Node3D = (load(SRC.path_join(hero + ".fbx")) as PackedScene).instantiate()
		add_child(inst)
		var h := _raw_height(inst)
		meta[hero] = {"height": h}
		inst.queue_free()
	CharBake.merge_meta(meta, out)
	print("BAKE OK: ", meta.keys())
	get_tree().quit()

func _raw_height(inst: Node3D) -> float:
	var skel: Skeleton3D = CharBake.find(inst, "Skeleton3D")
	var mi: MeshInstance3D = CharBake.find(inst, "MeshInstance3D")
	var aabb: AABB = CharBake.rel_xform(inst, skel) * mi.get_aabb()
	return aabb.size.y

func _bake(name_: String, clip: String, max_frac: float, out: String) -> Dictionary:
	var path := SRC.path_join(name_ + ".fbx")
	if not ResourceLoader.exists(path):
		push_warning("sem FBX: " + path)
		return {}
	var inst: Node3D = (load(path) as PackedScene).instantiate()
	add_child(inst)
	var skel: Skeleton3D = CharBake.find(inst, "Skeleton3D")
	var mi: MeshInstance3D = CharBake.find(inst, "MeshInstance3D")
	var ap: AnimationPlayer = CharBake.find(inst, "AnimationPlayer")
	var src := CharBake.collect_mesh(mi.mesh, max_frac)
	var baked := CharBake.bake(src, skel, mi.skin, ap, CharBake.rel_xform(inst, skel), clip)
	inst.queue_free()
	if baked.is_empty():
		push_warning("sem clipe %s em %s" % [clip, name_])
		return {}
	CharBake.save(name_, baked, out)
	var info: Dictionary = baked.info
	print("%s: clip=%s tris %d -> %d, verts=%d, altura bruta=%.3f, largura=%.2f" % [name_, clip, src.full_tris, info.tris, info.verts, info.height, info.width])
	return info
