extends Node
## Ferramenta offline: renderiza o modelo 3D de cada classe girando (idle) em quadros PNG
## com fundo transparente, para a tela de seleção de classe / pranchas de design.
## Rodar com janela (precisa de GPU):
##   godot --path . res://tools/class_turntable.tscn -- --out=C:/pasta --frames=24 --scale=2 [--look=manto,detalhes,silhueta]

const CLASSES := ["vanguarda", "cacadora", "arcanista"]
const SIZE := Vector2i(300, 400)

func _ready() -> void:
	var out := OS.get_user_data_dir().path_join("turntable")
	var frames := 24
	var scale := 1
	var look := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		elif a.begins_with("--frames="):
			frames = int(a.trim_prefix("--frames="))
		elif a.begins_with("--look="):
			var p := a.trim_prefix("--look=").split(",")
			look = {"robe": int(p[0]), "trim": int(p[1]), "build": int(p[2])}
		elif a.begins_with("--scale="):
			scale = maxi(1, int(a.trim_prefix("--scale=")))
	DirAccess.make_dir_recursive_absolute(out)
	var vp := SubViewport.new()
	vp.size = SIZE * scale
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.55, 0.62)
	env.environment.ambient_light_energy = 0.7
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38, 30, 0)
	key.light_energy = 1.25
	vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 200, 0)
	rim.light_energy = 1.1
	vp.add_child(rim)
	var cam := Camera3D.new()
	cam.fov = 26.0
	vp.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.45, 7.6), Vector3(0, 1.05, 0))
	for cid in CLASSES:
		rim.light_color = DB.CLASSES[cid].color.lightened(0.2)
		var actor := Visuals.make_class_actor(cid, 2.1, {}, look)
		vp.add_child(actor)
		actor.play("idle_a")
		var cycle := 2.0
		if actor.ok and actor.anim.current_animation != "":
			cycle = actor.anim.current_animation_length
		for f in frames:
			actor.rotation.y = TAU * float(f) / frames
			if actor.ok and actor.anim.current_animation != "":
				actor.anim.seek(fmod(cycle * float(f) / frames, cycle), true)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			vp.get_texture().get_image().save_png(out.path_join("%s_%02d.png" % [cid, f]))
		actor.queue_free()
		await get_tree().process_frame
	print("turntable ok -> ", out)
	get_tree().quit()
