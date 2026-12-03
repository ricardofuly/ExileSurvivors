class_name CharBake
extends RefCounted
## Bake de horda compartilhado (GDD §16.2 — "animação via vertex shader").
## Recebe uma malha fundida com skin, amostra um clipe em loop e devolve a malha de altura 1 + a textura VAT
## (largura = vértices, altura = quadros, RGBF) que run/vat_horde.gdshader lê.
## Usado por tools/bake_characters.gd (FBX do pacote) e por tools/char_gen.gd (personagens gerados).

const OUT := "res://assets/baked"
const FRAMES := 16

static func find(inst: Node, cls: String) -> Node:
	var found := inst.find_children("*", cls, true, false)
	return found[0] if not found.is_empty() else null

## Transformação de `node` no espaço de `top` (não depende de estar na árvore).
static func rel_xform(top: Node, node: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != top:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf

static func decode_indices(bytes: PackedByteArray, vcount: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if vcount <= 65535:
		out.resize(bytes.size() / 2)
		for i in range(out.size()):
			out[i] = bytes.decode_u16(i * 2)
	else:
		out.resize(bytes.size() / 4)
		for i in range(out.size()):
			out[i] = bytes.decode_u32(i * 4)
	return out

## Funde as superfícies de uma malha com skin (cor do material → cor de vértice), escolhendo um LOD
## que caiba em `max_frac` dos triângulos, e compacta os vértices.
## Devolve {pos, bones (4/vértice, índices de bind), weights (4/vértice), colors, indices, full_tris}.
static func collect_mesh(mesh: Mesh, max_frac: float = 1.0) -> Dictionary:
	var src_pos := PackedVector3Array()
	var src_bones := PackedInt32Array()
	var src_w := PackedFloat32Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var full_tris := 0
	for s in range(mesh.get_surface_count()):
		var arr := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		full_tris += idx.size() / 3
		# escolhe o LOD mais detalhado que caiba na fração pedida
		if max_frac < 0.99:
			var lods: Array = RenderingServer.mesh_get_surface(mesh.get_rid(), s).get("lods", [])
			var best := idx
			for l in lods:
				var li := decode_indices(l.index_data, verts.size())
				if li.size() <= idx.size() * max_frac * 1.15 and li.size() >= 30:
					best = li
					break
				if li.size() < best.size():
					best = li
			idx = best
		var per := bones.size() / verts.size()
		var mat: BaseMaterial3D = mesh.surface_get_material(s)
		var col: Color = mat.albedo_color if mat != null else Color.WHITE
		var remap := {}
		for i in idx:
			if not remap.has(i):
				remap[i] = src_pos.size()
				src_pos.append(verts[i])
				colors.append(col)
				for k in range(4):
					src_bones.append(bones[i * per + k])
					src_w.append(weights[i * per + k])
			indices.append(remap[i])
	return {"pos": src_pos, "bones": src_bones, "weights": src_w, "colors": colors, "indices": indices, "full_tris": full_tris}

## Nome completo do clipe no AnimationPlayer ("RigPawn|run_a" a partir de "run_a"); "" se não existir.
static func find_clip(ap: AnimationPlayer, clip: String) -> String:
	var anim_name := ""
	for a in ap.get_animation_list():
		if a.ends_with("|" + clip) or a == clip:
			anim_name = a
	return anim_name

## Amostra `clip` em `frames` quadros e monta a malha + VAT.
##  src      — saída de collect_mesh (ou a malha soldada de um personagem gerado), no espaço do esqueleto
##  to_root  — esqueleto → raiz do personagem (em geral rel_xform(raiz, esqueleto))
##  norm     — caixa de referência para normalizar (pés em y=0, altura 1); sem ela, usa o quadro 0
## O esqueleto e o AnimationPlayer precisam estar na árvore. Devolve {} se o clipe não existir,
## senão {mesh, image, info}.
static func bake(src: Dictionary, skel: Skeleton3D, skin: Skin, ap: AnimationPlayer, to_root: Transform3D,
		clip: String, frames: int = FRAMES, norm: AABB = AABB()) -> Dictionary:
	var src_pos: PackedVector3Array = src.pos
	var src_bones: PackedInt32Array = src.bones
	var src_w: PackedFloat32Array = src.weights
	var colors: PackedColorArray = src.colors
	var indices: PackedInt32Array = src.indices
	var vcount := src_pos.size()

	# ---- binds do skin -> ossos do esqueleto
	var bind_bone: Array[int] = []
	var bind_pose: Array[Transform3D] = []
	for b in range(skin.get_bind_count()):
		var bi := skin.get_bind_bone(b)
		if bi < 0:
			bi = skel.find_bone(skin.get_bind_name(b))
		bind_bone.append(bi)
		bind_pose.append(skin.get_bind_pose(b))

	# ---- amostra a animação
	var anim_name := find_clip(ap, clip)
	if anim_name == "":
		return {}
	var length := ap.get_animation(anim_name).length
	var img := Image.create(vcount, frames, false, Image.FORMAT_RGBF)
	var frame0 := PackedVector3Array()
	frame0.resize(vcount)
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	var all: Array = []
	ap.play(anim_name)
	for f in range(frames):
		ap.seek(length * f / frames, true)
		skel.force_update_all_bone_transforms()
		var mats: Array[Transform3D] = []
		for b in range(bind_bone.size()):
			mats.append(to_root * skel.get_bone_global_pose(bind_bone[b]) * bind_pose[b])
		var frame := PackedVector3Array()
		frame.resize(vcount)
		for v in range(vcount):
			var p := Vector3.ZERO
			var sp := src_pos[v]
			for k in range(4):
				var w := src_w[v * 4 + k]
				if w > 0.0:
					p += (mats[src_bones[v * 4 + k]] * sp) * w
			frame[v] = p
			if f == 0:
				lo = lo.min(p)
				hi = hi.max(p)
		all.append(frame)
	ap.stop()
	if norm.size.y > 0.0:
		lo = norm.position
		hi = norm.end
	# normaliza: pés em y=0, centro em x/z, altura = 1
	var height := hi.y - lo.y
	var center := Vector3((lo.x + hi.x) * 0.5, lo.y, (lo.z + hi.z) * 0.5)
	var sc := 1.0 / height
	var blo := Vector3(INF, INF, INF)
	var bhi := Vector3(-INF, -INF, -INF)
	for f in range(frames):
		var frame2: PackedVector3Array = all[f]
		for v in range(vcount):
			var q := (frame2[v] - center) * sc
			img.set_pixel(v, f, Color(q.x, q.y, q.z))
			blo = blo.min(q)
			bhi = bhi.max(q)
			if f == 0:
				frame0[v] = q

	# ---- malha fundida: UV2.x = índice do vértice (coluna da VAT)
	var uv2 := PackedVector2Array()
	uv2.resize(vcount)
	for v in range(vcount):
		uv2[v] = Vector2(v, 0)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = frame0
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = indices
	var out_mesh := ArrayMesh.new()
	out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# caixa fixa do pacote, alargada se a animação sair dela (ex.: quadrúpedes compridos)
	var box := AABB(Vector3(-0.8, 0, -0.8), Vector3(1.6, 1.3, 1.6))
	if norm.size.y > 0.0:
		box = box.expand(blo).expand(bhi)
	out_mesh.custom_aabb = box
	var width := (hi.x - lo.x) * sc
	var info := {"height": height, "width": width, "verts": vcount, "frames": frames, "tris": indices.size() / 3, "clip_length": length}
	return {"mesh": out_mesh, "image": img, "info": info}

## Grava <nome>.mesh.res e <nome>.vat.res.
static func save(name_: String, baked: Dictionary, out_dir: String = OUT) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	ResourceSaver.save(baked.mesh, out_dir.path_join(name_ + ".mesh.res"), ResourceSaver.FLAG_COMPRESS)
	var tex := ImageTexture.create_from_image(baked.image)
	ResourceSaver.save(tex, out_dir.path_join(name_ + ".vat.res"), ResourceSaver.FLAG_COMPRESS)

static func read_meta(out_dir: String = OUT) -> Dictionary:
	var path := out_dir.path_join("characters.json")
	if FileAccess.file_exists(path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(parsed) == TYPE_DICTIONARY:
			return parsed
	return {}

## Junta `entries` ao characters.json (quem não está em `entries` fica como estava).
static func merge_meta(entries: Dictionary, out_dir: String = OUT) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var meta := read_meta(out_dir)
	for k in entries:
		meta[k] = entries[k]
	var fa := FileAccess.open(out_dir.path_join("characters.json"), FileAccess.WRITE)
	fa.store_string(JSON.stringify(meta, "\t"))
	fa.close()
