extends Node
## Ferramenta: confere o encaixe das armas nos heróis. Para cada classe, com o kit inicial (armas
## geradas) e com as armas padrão do pacote, renderiza idle e corrida de 4 ângulos e monta uma folha.
##   godot --path . res://tools/weapon_fit.tscn -- --out=PASTA [--class=vanguarda]
const SIZE := Vector2i(360, 440)
const ANGLES := [0.0, 90.0, 180.0, 270.0]

func _ready() -> void:
	var out := OS.get_user_data_dir().path_join("weapon_fit")
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--class="):
			only = a.trim_prefix("--class=")
	DirAccess.make_dir_recursive_absolute(out)
	var vp := SubViewport.new()
	vp.size = SIZE
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.17, 0.2)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.66)
	env.environment.ambient_light_energy = 0.8
	vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 30, 0)
	vp.add_child(key)
	var cam := Camera3D.new()
	cam.fov = 30.0
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.3, 5.6), Vector3(0, 1.0, 0))
	var kits := {"vanguarda": [{"weapon": "sword"}, {}], "cacadora": [{"weapon": "bow"}, {}], "arcanista": [{"weapon": "staff"}, {}],
		"extra_m": [{"weapon": "dagger", "offhand": "shield"}], "extra_f": [{"weapon": "focus", "offhand": "orb"}]}
	var who := {"extra_m": "vanguarda", "extra_f": "arcanista"}
	for kid in kits:
		if only != "" and kid != only and who.get(kid, "") != only:
			continue
		var cid: String = who.get(kid, kid)
		var ki := 0
		for kit in kits[kid]:
			var eq := {}
			for slot in kit:
				eq[slot] = Items.make(kit[slot], 1, 0)
			var shots: Array[Image] = []
			for clip in ["idle_a", "run_a"]:
				for ang in ANGLES:
					var a := Visuals.make_class_actor(cid, 2.0, eq, {})
					vp.add_child(a)
					a.play(clip)
					if a.ok and a.anim.current_animation != "":
						a.anim.seek(a.anim.current_animation_length * 0.3, true)
					a.rotation.y = deg_to_rad(ang)
					await RenderingServer.frame_post_draw
					await RenderingServer.frame_post_draw
					shots.append(vp.get_texture().get_image())
					a.free()
			var sheet := Image.create(SIZE.x * 4, SIZE.y * 2, false, shots[0].get_format())
			for i in shots.size():
				sheet.blit_rect(shots[i], Rect2i(Vector2i.ZERO, SIZE), Vector2i((i % 4) * SIZE.x, (i / 4) * SIZE.y))
			sheet.save_png(out.path_join("%s_%d.png" % [kid, ki]))
			ki += 1
	print("weapon_fit ok -> ", out)
	get_tree().quit()
