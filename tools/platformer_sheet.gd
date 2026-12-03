extends Node3D
## Folhas de contato das animações do corpo "plataforma" (precisa de janela).
##   godot --path . res://tools/platformer_sheet.tscn -- --recipe=tico --out=PASTA [--clips=run,jump] [--side]
## Grava PASTA/<receita>_<clipe>.png com 6 quadros do clipe lado a lado (vista 3/4 ou de lado com --side).

var CELL := 220
const FRAMES := 6

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var recipe_name := "tico"
	var out := "user://sheets"
	var only := PackedStringArray()
	var side := false
	var front := false
	for a in args:
		if a.begins_with("--recipe="): recipe_name = a.trim_prefix("--recipe=")
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--clips="): only = a.trim_prefix("--clips=").split(",", false)
		if a == "--side": side = true
		if a == "--front": front = true
		if a.begins_with("--cell="): CELL = int(a.trim_prefix("--cell="))
	DirAccess.make_dir_recursive_absolute(out)
	get_window().size = Vector2i(CELL, CELL)

	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.82, 0.86, 0.9)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	add_child(sun)
	var floor_ := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(6, 6)
	floor_.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.55, 0.6, 0.55)
	floor_.material_override = fm
	add_child(floor_)
	var cam := Camera3D.new()
	add_child(cam)
	if front:
		cam.look_at_from_position(Vector3(0.5, 1.35, 1.9), Vector3(0, 1.15, 0))
	elif side:
		cam.look_at_from_position(Vector3(3.6, 1.0, 0.0), Vector3(0, 0.85, 0))
	else:
		cam.look_at_from_position(Vector3(2.6, 1.6, 2.6), Vector3(0, 0.85, 0))
	cam.fov = 45

	var built := CharGen.build(CharRecipe.load_recipe(recipe_name))
	var root: Node3D = built.node
	add_child(root)
	var ap: AnimationPlayer = built.player
	for n in ap.get_animation_list():
		var clip := str(n).trim_prefix(CharPlatformer.PREFIX)
		if not only.is_empty() and not only.has(clip):
			continue
		var anim := ap.get_animation(n)
		var sheet := Image.create(CELL * FRAMES, CELL, false, Image.FORMAT_RGBA8)
		for f in range(FRAMES):
			ap.play(n)
			ap.seek(anim.length * float(f) / float(FRAMES - 1 if anim.loop_mode == Animation.LOOP_NONE else FRAMES), true)
			ap.pause()
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			img.resize(CELL, CELL)
			sheet.blit_rect(img, Rect2i(0, 0, CELL, CELL), Vector2i(f * CELL, 0))
		sheet.save_png(out.path_join("%s_%s.png" % [recipe_name, clip]))
	print("SHEETS OK")
	get_tree().quit()
