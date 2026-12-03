extends Node3D
## Prévia do ambiente (água, kit de natureza, modo natural da demo) sem rodar uma run:
##   godot --path . res://tools/env_preview.tscn -- --out=PASTA [--biome=pantano] [--natural]
## Câmera do jogo sobre a maior lagoa (ou perto do centro), um boneco dentro dela; salva 2 PNGs.
func _ready() -> void:
	var out := ""
	var bid := "pantano"
	var natural := false
	var overview := false   ## --overview: o mapa inteiro visto de cima
	var loot := false   ## --loot: baú, altar, portal, gemas e feixes ao lado do boneco
	var dist := 17.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--biome="):
			bid = a.trim_prefix("--biome=")
		elif a == "--natural":
			natural = true
		elif a == "--loot":
			loot = true
		elif a == "--overview":
			overview = true
			dist = 34.0
	var biome: Dictionary = DB.BIOMES[bid]
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = biome.fog
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.68)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_hdr_threshold = 1.2
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	add_child(sun)
	var arena := Node3D.new()
	arena.set_script(load("res://run/arena.gd"))
	add_child(arena)
	arena.build(5, bid, biome, false, natural)
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.5, 0.5, 0.5, 0.0))
	arena.set_bend_map(ImageTexture.create_from_image(img))
	var pd: Dictionary = {"x": 6.0, "z": 6.0, "r": 1.0}
	for p in arena.ponds:
		if float(p.r) > float(pd.r):
			pd = p
	var a := Visuals.make_class_actor("vanguarda", 1.9, {})
	add_child(a)
	a.position = Vector3(pd.x - 0.8, 0, pd.z + 0.6)
	a.play("idle_a")
	if loot:
		pd = {"x": a.position.x, "z": a.position.z, "r": 1.0}
		var kinds := [["relic", Color(0.8, 0.4, 1.0)], ["altar", UIKit.ACCENT], ["portal", Color(0.3, 0.9, 1.0)]]
		# de propósito dentro do mato: as células bloqueadas mais perto do boneco, abrindo espaço
		var spots: Array = []
		for z in range(48):
			for x in range(48):
				if arena.blocked[z * 48 + x] == 1:
					var w := Vector2((x + 0.5) * 2.0 - 48.0, (z + 0.5) * 2.0 - 48.0)
					if w.distance_to(Vector2(a.position.x, a.position.z)) < 14.0:
						spots.append(w)
		spots.sort_custom(func(p1, p2): return p1.distance_to(Vector2(a.position.x, a.position.z)) < p2.distance_to(Vector2(a.position.x, a.position.z)))
		var used: Array = []
		for i in kinds.size():
			var at := Vector2(a.position.x - 4.5 + i * 4.5, a.position.z - 3.5)
			for sp in spots:
				var ok := true
				for u in used:
					if (u as Vector2).distance_to(sp) < 6.0:
						ok = false
				if ok:
					at = sp
					break
			used.append(at)
			arena.clear_area(at, 3.2)
			var it := LootVisuals.interactable(kinds[i][0], kinds[i][1], bid)
			it.position = Vector3(at.x, 0, at.y)
			add_child(it)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var gm := LootVisuals.gem_mesh().duplicate() as ArrayMesh
		gm.surface_set_material(0, LootVisuals.gem_material())
		mm.mesh = gm
		mm.instance_count = 14
		var cols := [Color(0.4, 0.95, 1.0), Color(0.4, 0.95, 1.0), Color(0.4, 0.95, 1.0), Color(1.0, 0.8, 0.3), Color(0.95, 0.35, 0.3), Color(0.6, 1.0, 0.45)]
		for i in 14:
			var sz := 0.35 if i < 10 else 0.6
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * sz), a.position + Vector3(-3.0 + (i % 7) * 1.0, 0.4, 2.0 + (i / 7) * 1.2)))
			mm.set_instance_color(i, cols[i % cols.size()])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		add_child(mmi)
		var bmm := MultiMesh.new()
		bmm.transform_format = MultiMesh.TRANSFORM_3D
		bmm.use_colors = true
		var sm := LootVisuals.shaft_mesh(0.28, 7.0)
		sm.material = LootVisuals.shaft_material()
		bmm.mesh = sm
		bmm.instance_count = 2
		bmm.set_instance_transform(0, Transform3D(Basis(), a.position + Vector3(1.0, 3.5, 3.2)))
		bmm.set_instance_color(0, Color(1.0, 0.8, 0.3, 0.55))
		bmm.set_instance_transform(1, Transform3D(Basis(), a.position + Vector3(3.0, 3.5, 3.2)))
		bmm.set_instance_color(1, Color(0.95, 0.5, 0.15, 0.55))
		var bmi := MultiMeshInstance3D.new()
		bmi.multimesh = bmm
		add_child(bmi)
	var cam := Camera3D.new()
	cam.fov = 35.0
	add_child(cam)
	var pitch := deg_to_rad(57.0)
	var target := Vector3(pd.x, 0.5, pd.z)
	cam.look_at_from_position(target + Vector3(0, sin(pitch) * dist, cos(pitch) * dist), target)
	if overview:
		cam.far = 400.0
		cam.look_at_from_position(Vector3(0, 150, 52), Vector3(0, 0, 4))
	for i in 2:
		await get_tree().create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join("%s_%d.png" % [bid, i]))
	get_tree().quit()
