class_name LootVisuals
extends RefCounted
## Visual do loot e dos interagíveis sem primitivos sem textura:
##  - coletáveis do HordeSim (XP, moedas, itens): cristal facetado que gira e brilha na cor do item;
##  - feixes de loot raro: coluna de luz macia (run/light_shaft.gdshader) em vez de caixa;
##  - Relíquia: baú com textura (assets/props/chest.gltf); Altar: pedestal de rocha do kit com cristal
##    flutuando; Portal: anel de pedras do kit com o portal arcano do Emberset.
## A troca no HordeSim é só de malha/material (o C# continua escrevendo as mesmas instâncias).

const CHEST := "res://assets/props/chest.gltf"

static var _gem_mesh: ArrayMesh
static var _gem_mat: ShaderMaterial
static var _shaft_mat: ShaderMaterial

## Cristal: bipirâmide de 6 lados, alongada, centrada na origem e com 1 m de altura (o coletável do
## HordeSim era uma caixa de 1 m escalada por instância; o tamanho na tela fica igual).
static func gem_mesh() -> ArrayMesh:
	if _gem_mesh != null:
		return _gem_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 6
	var r := 0.42
	var top := Vector3(0, 0.5, 0)
	var bot := Vector3(0, -0.5, 0)
	var mid_y := 0.08
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var p0 := Vector3(cos(a0) * r, mid_y, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, mid_y, sin(a1) * r)
		for tri in [[top, p1, p0], [bot, p0, p1]]:
			for v in tri:
				st.set_uv(Vector2(0.5, 0.5))
				st.add_vertex(v)
	st.generate_normals()
	_gem_mesh = st.commit()
	return _gem_mesh

static func gem_material() -> ShaderMaterial:
	if _gem_mat == null:
		_gem_mat = ShaderMaterial.new()
		_gem_mat.shader = load("res://run/pickup_gem.gdshader")
	return _gem_mat

static func shaft_material() -> ShaderMaterial:
	if _shaft_mat == null:
		_shaft_mat = ShaderMaterial.new()
		_shaft_mat.shader = load("res://run/light_shaft.gdshader")
	return _shaft_mat

## Cilindro aberto (sem tampas) para a coluna de luz.
static func shaft_mesh(radius: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 16
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	return c

## Troca os cubos do HordeSim: coletáveis (caixa 1×1×1) e feixes (caixa fina de 7 m).
static func dress_horde(horde: Node) -> void:
	for c in horde.get_children():
		if not (c is MultiMeshInstance3D):
			continue
		var mm: MultiMesh = (c as MultiMeshInstance3D).multimesh
		if mm == null or not (mm.mesh is BoxMesh):
			continue
		var size: Vector3 = (mm.mesh as BoxMesh).size
		if size.is_equal_approx(Vector3.ONE):
			var gm := gem_mesh().duplicate() as ArrayMesh
			gm.surface_set_material(0, gem_material())
			mm.mesh = gm
			c.set_meta("loot", "pickup")
		elif size.y > 5.0:
			var sm := shaft_mesh(0.28, size.y)
			sm.material = shaft_material()
			mm.mesh = sm
			c.set_meta("loot", "beam")

## Visual de um interagível (posição local 0,0). `col` é a cor do tipo.
static func interactable(kind: String, col: Color, biome_id: String) -> Node3D:
	var root := Node3D.new()
	match kind:
		"relic", "cache":
			_add_chest(root, col)
		"portal":
			_add_stone_ring(root, biome_id, 1.7)
		"shrine":
			# santuário: anel de pedras com um cristal da cor da bênção flutuando no meio
			_add_stone_ring(root, biome_id, 1.3)
			_add_floating_gem(root, col, 1.4)
		_:
			_add_altar(root, col, biome_id)
	# coluna de luz (marca de longe onde está o interagível)
	var beam := MeshInstance3D.new()
	beam.mesh = shaft_mesh(0.45, 12.0)
	var bm := shaft_material().duplicate() as ShaderMaterial
	bm.set_shader_parameter("tint", col)
	bm.set_shader_parameter("intensity", 0.55)
	beam.material_override = bm
	beam.position.y = 6.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 1.4
	light.omni_range = 4.5
	light.position.y = 1.2
	root.add_child(light)
	return root

static func _add_chest(root: Node3D, col: Color) -> void:
	if ResourceLoader.exists(CHEST):
		var chest: Node3D = (load(CHEST) as PackedScene).instantiate()
		# o modelo do Blockbench vem em unidades grandes: normaliza para ~1,4 m de largura
		var aabb := _aabb_of(chest)
		var s := 1.4 / maxf(maxf(aabb.size.x, aabb.size.z), 0.01)
		chest.scale = Vector3.ONE * s
		chest.position = Vector3(-(aabb.position.x + aabb.size.x * 0.5) * s, -aabb.position.y * s, -(aabb.position.z + aabb.size.z * 0.5) * s)
		chest.rotation.y = randf() * TAU
		var pivot := Node3D.new()
		pivot.add_child(chest)
		root.add_child(pivot)
		# para de animar sozinho (o pacote abre a tampa no "Idle")
		for ap in chest.find_children("*", "AnimationPlayer", true, false):
			(ap as AnimationPlayer).stop()
		return
	_add_altar(root, col, "ruinas")

static func _add_altar(root: Node3D, col: Color, biome_id: String) -> void:
	var rock := Arena.kit_model("Rock_Medium_2", biome_id == "deserto")
	if not rock.is_empty():
		var mi := MeshInstance3D.new()
		mi.mesh = rock.mesh
		var bb: AABB = rock.aabb
		var s := 2.2 / maxf(maxf(bb.size.x, bb.size.z), 0.01)
		mi.scale = Vector3(s, s * 0.5, s)
		mi.position = Vector3(-(bb.position.x + bb.size.x * 0.5) * s, -bb.position.y * s * 0.5, -(bb.position.z + bb.size.z * 0.5) * s)
		root.add_child(mi)
	_add_floating_gem(root, col, 2.0)

static func _add_floating_gem(root: Node3D, col: Color, y: float) -> void:
	var gem := MeshInstance3D.new()
	gem.mesh = gem_mesh()
	var gm := gem_material().duplicate() as ShaderMaterial
	gm.set_shader_parameter("tint", col)
	gm.set_shader_parameter("glow", 0.9)
	gm.set_shader_parameter("spin_speed", 0.9)
	gem.material_override = gm
	gem.scale = Vector3(0.8, 1.25, 0.8)
	gem.position.y = y
	gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(gem)
	# flutua
	var tw := gem.create_tween().set_loops()
	tw.tween_property(gem, "position:y", y + 0.25, 1.1).set_trans(Tween.TRANS_SINE)
	tw.tween_property(gem, "position:y", y, 1.1).set_trans(Tween.TRANS_SINE)

static func _add_stone_ring(root: Node3D, biome_id: String, radius: float) -> void:
	var names := ["RockPath_Round_Small_1", "RockPath_Round_Small_2", "Pebble_Round_3", "RockPath_Square_Small_1"]
	var n := 12
	for i in n:
		var m := Arena.kit_model(names[i % names.size()], biome_id == "deserto")
		if m.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = m.mesh
		var a := TAU * i / n
		var bb: AABB = m.aabb
		var s := 0.9 / maxf(maxf(bb.size.x, bb.size.z), 0.01)
		mi.scale = Vector3(s, s * 2.2, s)
		mi.rotation.y = a
		mi.position = Vector3(cos(a) * radius, 0.0, sin(a) * radius)
		root.add_child(mi)

static func _aabb_of(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var xf := Transform3D.IDENTITY
		var p: Node = m
		while p != null and p != n:
			if p is Node3D:
				xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var bb := xf * m.mesh.get_aabb()
		out = bb if first else out.merge(bb)
		first = false
	return out
