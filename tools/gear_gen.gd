class_name GearGen
extends RefCounted
## Gera equipamento a partir das receitas (GearRecipe) e exporta para o jogo:
##  - assets/generated/gear/<nome>.mesh.res — malha com cor de vértice e normais chapadas.
##      Armas/itens: no espaço das armas FBX do pacote (empunhadura na origem, lâmina para −Y, escala 0,01),
##      então Visuals.weapon_node / Actor.attach_weapon("<nome>") funcionam como com os FBX.
##      Armaduras: malha com skin no espaço do Skeleton3D do pacote; Actor.attach_gear("<nome>") veste.
##  - assets/generated/icons/<nome>.png — ícone 128×128 com fundo transparente (rasterizado por IconRaster).
##  - assets/generated/gear/gear.json — manifesto {nome: {kind, group, slot, ref_type, ref_id, label, mesh, icon, skinned, tris}}.

const OUT := "res://assets/generated/gear"
const ICONS := "res://assets/generated/icons"
const ICON_SIZE := 128
## Armas e itens: autoria com ponta em +Y e unidades do personagem -> espaço das armas do pacote.
const WEAPON_XF := Transform3D(Basis(Vector3(-0.01, 0, 0), Vector3(0, -0.01, 0), Vector3(0, 0, 0.01)), Vector3.ZERO)

## Ângulo de câmera dos ícones por grupo.
static func icon_view(r: Dictionary) -> Basis:
	match r.group:
		"arma":
			if r.builder == "arco":
				return Basis(Vector3.BACK, -PI * 0.25) * Basis(Vector3.RIGHT, 0.35) * Basis(Vector3.UP, 0.35)
			return Basis(Vector3.BACK, -PI * 0.25) * Basis(Vector3.RIGHT, 0.2) * Basis(Vector3.UP, 0.55)
		"secundaria":
			return Basis(Vector3.RIGHT, 0.2) * Basis(Vector3.UP, -0.42)
		"armadura":
			if r.builder == "botas":
				return Basis(Vector3.RIGHT, 0.22) * Basis(Vector3.UP, 1.05)
			return Basis(Vector3.RIGHT, 0.22) * Basis(Vector3.UP, 0.5)
		"gema":
			if r.builder == "suporte":
				return Basis(Vector3.RIGHT, 0.25) * Basis(Vector3.UP, -0.35)
			return Basis(Vector3.RIGHT, 0.32) * Basis(Vector3.UP, 0.38)
	return Basis(Vector3.RIGHT, 0.3) * Basis(Vector3.UP, 0.42)

static var _material: StandardMaterial3D

static func material() -> StandardMaterial3D:
	if _material == null:
		_material = CharGen.material().duplicate() as StandardMaterial3D
	return _material

static func _slot_of(r: Dictionary) -> String:
	var ref: Dictionary = r.ref
	if ref.get("type", "") == "base" and ItemDB.BASES.has(ref.get("id", "")):
		return str(ItemDB.BASES[ref.id].slot)
	return {"arma": "weapon", "secundaria": "offhand", "joia": "", "frasco": "flask1", "gema": "gem"}.get(r.group, "")

## Monta a peça. Devolve {builder (CharMesh), recipe (resolvida), skinned, skeleton (só armaduras), to_skel}.
static func build(recipe: Dictionary) -> Dictionary:
	var r := GearRecipe.resolve(recipe)
	if recipe.has("_fill"):
		r["fill"] = float(recipe._fill)      # variantes cheia/vazia dos frascos (fora da faixa do parâmetro)
	var m := CharMesh.new()
	var out := {"builder": m, "recipe": r, "skinned": r.skinned}
	if r.skinned:
		var rig := CharRig.humanoid()
		var skel: Skeleton3D = rig.skeleton
		m.setup_bones(skel)
		m.default_w = "DEF_spine"
		out["skeleton"] = skel
		out["to_skel"] = (rig.rig_xform as Transform3D).affine_inverse()
	else:
		m.bone_index = {"root": 0}
		m.mirror_bone = PackedInt32Array([0])
		out["to_skel"] = WEAPON_XF
	GearParts.build(m, r)
	return out

## Libera o que build() criou fora da árvore.
static func free_built(b: Dictionary) -> void:
	if b.has("skeleton") and is_instance_valid(b.skeleton):
		(b.skeleton as Node).free()

static func mesh_of(b: Dictionary) -> ArrayMesh:
	return (b.builder as CharMesh).to_array_mesh(b.to_skel, material(), b.skinned)

static func icon_of(b: Dictionary) -> Image:
	var m: CharMesh = b.builder
	var r: Dictionary = b.recipe
	var unlit: Array = [r.pal.glow]
	var idx := m.idx
	if r.builder == "botas":
		# um pé só (o esquerdo, x > 0): o par lado a lado vira um bloco no ícone
		idx = PackedInt32Array()
		for t in range(0, m.idx.size(), 3):
			if m.pos[m.idx[t]].x + m.pos[m.idx[t + 1]].x + m.pos[m.idx[t + 2]].x > 0.0:
				idx.append_array([m.idx[t], m.idx[t + 1], m.idx[t + 2]])
	var img := IconRaster.render(m.pos, idx, m.col, icon_view(r), ICON_SIZE, 2, unlit)
	return img

## Gera e grava malha + ícone + entrada no manifesto. Devolve a entrada ({} se falhar).
static func export_recipe(recipe: Dictionary, out_dir: String = OUT, icon_dir: String = ICONS) -> Dictionary:
	var b := build(recipe)
	var r: Dictionary = b.recipe
	var name_: String = r.name
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(icon_dir))
	var mesh := mesh_of(b)
	var mesh_path := out_dir.path_join(name_ + ".mesh.res")
	var err := ResourceSaver.save(mesh, mesh_path, ResourceSaver.FLAG_COMPRESS)
	var icon_path := icon_dir.path_join(name_ + ".png")
	var err2 := icon_of(b).save_png(ProjectSettings.globalize_path(icon_path))
	var tris := (b.builder as CharMesh).tri_count()
	free_built(b)
	if r.builder == "frasco":
		# ícones cheio e vazio, mesma geometria e enquadramento: o HUD e o Personagem misturam os dois
		# pelo nível de cargas (ui/flask_gauge.gd)
		for v in [["_full", 1.0], ["_empty", 0.0]]:
			var rv := recipe.duplicate(true)
			rv["_fill"] = v[1]
			var bv := build(rv)
			if icon_of(bv).save_png(ProjectSettings.globalize_path(icon_dir.path_join(name_ + str(v[0]) + ".png"))) != OK:
				err2 = FAILED
			free_built(bv)
	if err != OK or err2 != OK:
		push_error("equipamento %s: falha ao gravar (%d, %d)" % [name_, err, err2])
		return {}
	var ref: Dictionary = r.ref
	var info := {"kind": r.kind, "group": r.group, "slot": _slot_of(r), "ref_type": ref.get("type", ""), "ref_id": ref.get("id", ""),
		"label": r.label, "mesh": mesh_path, "icon": icon_path, "skinned": r.skinned, "tris": tris}
	merge_manifest({name_: info}, out_dir)
	return info

static func read_manifest(out_dir: String = OUT) -> Dictionary:
	var path := out_dir.path_join("gear.json")
	if FileAccess.file_exists(path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(parsed) == TYPE_DICTIONARY:
			return parsed
	return {}

static func merge_manifest(entries: Dictionary, out_dir: String = OUT) -> void:
	var man := read_manifest(out_dir)
	for k in entries:
		man[k] = entries[k]
	var fa := FileAccess.open(out_dir.path_join("gear.json"), FileAccess.WRITE)
	fa.store_string(JSON.stringify(man, "\t"))
	fa.close()

## Cria as receitas que faltam (a partir do ItemDB/DB) e regenera todas (ou só as de `only`). Devolve {nome: info}.
static func export_all(only: PackedStringArray = PackedStringArray()) -> Dictionary:
	var made := GearRecipe.ensure_defaults()
	if not made.is_empty():
		print("receitas de equipamento criadas: ", made.size())
	var out := {}
	for name_ in GearRecipe.list_names():
		if not only.is_empty() and not only.has(name_):
			continue
		var info := export_recipe(GearRecipe.load_recipe(name_))
		if not info.is_empty():
			out[name_] = info
	print("equipamento: %d itens exportados" % out.size())
	return out
