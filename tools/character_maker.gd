extends Control
## Criador de personagens: gera malha + skin a partir de uma receita, mostra a prévia animada e exporta
## para a horda (assets/baked) e para cena com esqueleto (assets/generated). Ver a seção do README.
##
## Com interface:   godot --path . res://tools/character_maker.tscn
## Sem interface:   godot --headless --path . res://tools/character_maker.tscn -- --export-all
##                  ... -- --export=maga,arauto        (só algumas receitas)
## Capturas:        godot --path . res://tools/character_maker.tscn -- --shots=PASTA   (precisa de janela)
## Equipamento:     ... -- --export-gear (ou --export-gear=item_sword,gem_fireball) · --gear-shots=PASTA

var recipe: Dictionary = {}
var built: Dictionary = {}
var dirty := false
var horde_phase := 0.0

var list: ItemList
var name_edit: LineEdit
var label_edit: LineEdit
var body_opt: OptionButton
var base_opt: OptionButton
var clip_opt: OptionButton
var seed_spin: SpinBox
var params_box: VBoxContainer
var anim_opt: OptionButton
var spin_check: CheckBox
var horde_check: CheckBox
var stats: Label
var status: Label
var viewport: SubViewport
var pivot: Node3D
var camera: Camera3D
var horde_mmi: MultiMeshInstance3D
var tabs: TabContainer
var gear_panel: GearPanel
var _loading := false

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var shots := ""
	var gear_shots := ""
	for a in args:
		if a == "--export-all" or a.begins_with("--export="):
			var only := PackedStringArray()
			if a.begins_with("--export="):
				only = a.trim_prefix("--export=").split(",", false)
			var done := CharGen.export_all(self, only)
			print("CHARGEN OK: ", done.keys())
			get_tree().quit(0 if not done.is_empty() else 1)
			return
		if a == "--export-gear" or a.begins_with("--export-gear="):
			var only_g := PackedStringArray()
			if a.begins_with("--export-gear="):
				only_g = a.trim_prefix("--export-gear=").split(",", false)
			var done_g := GearGen.export_all(only_g)
			print("GEARGEN OK: %d" % done_g.size())
			get_tree().quit(0 if not done_g.is_empty() else 1)
			return
		if a.begins_with("--export-gltf="):
			# corpo "plataforma" -> .glb para o Unreal: --export-gltf=tico --gltf-out=PASTA
			var out_dir := "res://export_unreal"
			for b in args:
				if b.begins_with("--gltf-out="):
					out_dir = b.trim_prefix("--gltf-out=")
			var ok := true
			for n in a.trim_prefix("--export-gltf=").split(",", false):
				var path := CharPlatformer.export_gltf(CharRecipe.load_recipe(n), out_dir)
				print("GLTF ", n, ": ", path)
				ok = ok and path != ""
			get_tree().quit(0 if ok else 1)
			return
		if a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
		if a.begins_with("--gear-shots="):
			gear_shots = a.trim_prefix("--gear-shots=")
	_build_ui()
	_refresh_list("")
	if list.item_count > 0:
		list.select(0)
		_on_select(0)
	if shots != "":
		_shots(shots)
	elif gear_shots != "":
		_gear_shots(gear_shots)

# ------------------------------------------------------------------ interface

func _build_ui() -> void:
	theme = UIKit.make_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = UIKit.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	tabs = TabContainer.new()
	tabs.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tabs.offset_left = 8
	tabs.offset_top = 6
	tabs.offset_right = -8
	tabs.offset_bottom = -8
	add_child(tabs)
	var row := HBoxContainer.new()
	row.name = "Personagens"
	row.add_theme_constant_override("separation", 10)
	tabs.add_child(row)
	gear_panel = GearPanel.new()
	gear_panel.name = "Equipamentos"
	tabs.add_child(gear_panel)

	# ---- esquerda: receitas
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 250
	row.add_child(left)
	left.add_child(_title("Receitas"))
	list = ItemList.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.item_selected.connect(_on_select)
	left.add_child(list)
	var lb := HBoxContainer.new()
	left.add_child(lb)
	lb.add_child(_button("Nova", _on_new))
	lb.add_child(_button("Duplicar", _on_duplicate))
	lb.add_child(_button("Variação", _on_variant))
	left.add_child(_dim("Nome do arquivo (sem espaços)"))
	name_edit = LineEdit.new()
	name_edit.text_changed.connect(func(t: String) -> void: recipe["name"] = t.strip_edges().to_snake_case())
	left.add_child(name_edit)
	left.add_child(_dim("Descrição"))
	label_edit = LineEdit.new()
	label_edit.text_changed.connect(func(t: String) -> void: recipe["label"] = t)
	left.add_child(label_edit)
	left.add_child(_button("Salvar receita", _on_save))
	left.add_child(_button("Exportar este personagem", _on_export))
	left.add_child(_button("Exportar todas as receitas", _on_export_all))
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 110
	status.add_theme_color_override("font_color", UIKit.TEXT_DIM)
	left.add_child(status)

	# ---- centro: prévia
	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(center)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.add_child(svc)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	svc.add_child(viewport)
	_build_stage()
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	center.add_child(bar)
	bar.add_child(_dim("Animação"))
	anim_opt = OptionButton.new()
	anim_opt.custom_minimum_size.x = 230
	anim_opt.item_selected.connect(func(_i: int) -> void: _play_selected())
	bar.add_child(anim_opt)
	spin_check = CheckBox.new()
	spin_check.text = "Girar"
	spin_check.button_pressed = true
	bar.add_child(spin_check)
	horde_check = CheckBox.new()
	horde_check.text = "Ver como horda (VAT)"
	horde_check.toggled.connect(func(_on: bool) -> void: _update_horde_preview())
	bar.add_child(horde_check)
	stats = Label.new()
	stats.add_theme_color_override("font_color", UIKit.TEXT_DIM)
	stats.clip_text = true
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(stats)

	# ---- direita: parâmetros
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 430
	row.add_child(right)
	right.add_child(_title("Parâmetros"))
	var g := GridContainer.new()
	g.columns = 2
	right.add_child(g)
	g.add_child(_dim("Corpo"))
	body_opt = OptionButton.new()
	for b in CharRecipe.BODIES:
		body_opt.add_item(CharRecipe.BODY_LABELS[b])
	body_opt.item_selected.connect(_on_body)
	body_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_child(body_opt)
	g.add_child(_dim("Receita-base"))
	base_opt = OptionButton.new()
	base_opt.item_selected.connect(_on_base)
	g.add_child(base_opt)
	g.add_child(_dim("Animação na horda"))
	clip_opt = OptionButton.new()
	clip_opt.item_selected.connect(func(i: int) -> void:
		recipe["clip"] = clip_opt.get_item_text(i)
		dirty = true)
	g.add_child(clip_opt)
	g.add_child(_dim("Semente"))
	var sr := HBoxContainer.new()
	g.add_child(sr)
	seed_spin = SpinBox.new()
	seed_spin.min_value = 0
	seed_spin.max_value = 999999
	seed_spin.value_changed.connect(func(v: float) -> void:
		if not _loading:
			recipe["seed"] = int(v)
			dirty = true)
	sr.add_child(seed_spin)
	sr.add_child(_button("Aleatorizar", _on_randomize))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	params_box = VBoxContainer.new()
	params_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(params_box)

func _title(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_color_override("font_color", UIKit.ACCENT)
	l.add_theme_font_size_override("font_size", 18)
	return l

func _dim(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_color_override("font_color", UIKit.TEXT_DIM)
	return l

func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.pressed.connect(cb)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return b

func _build_stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.045, 0.047, 0.055)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.7)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	viewport.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -35, 0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	viewport.add_child(sun)
	camera = Camera3D.new()
	camera.fov = 32
	viewport.add_child(camera)
	var ground := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 2.2
	disc.bottom_radius = 2.2
	disc.height = 0.04
	disc.radial_segments = 40
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.13, 0.135, 0.15)
	gm.roughness = 1.0
	disc.material = gm
	ground.mesh = disc
	ground.position.y = -0.02
	viewport.add_child(ground)
	pivot = Node3D.new()
	viewport.add_child(pivot)
	horde_mmi = MultiMeshInstance3D.new()
	horde_mmi.visible = false
	pivot.add_child(horde_mmi)

func _process(delta: float) -> void:
	if pivot == null:
		return
	if dirty:
		dirty = false
		_rebuild()
	if spin_check.button_pressed:
		pivot.rotation.y += delta * 0.7
	if horde_mmi.visible and horde_mmi.multimesh != null:
		horde_phase = fposmod(horde_phase + delta * 1.3, 1.0)
		horde_mmi.multimesh.set_instance_custom_data(0, Color(horde_phase, 0, 0, 0))

# ------------------------------------------------------------------ receitas

func _refresh_list(select_name: String) -> void:
	list.clear()
	for n in CharRecipe.list_names():
		list.add_item(n)
		if n == select_name:
			list.select(list.item_count - 1)

func _on_select(i: int) -> void:
	_load(CharRecipe.load_recipe(list.get_item_text(i)))

func _load(r: Dictionary) -> void:
	recipe = r
	if not recipe.has("params"):
		recipe["params"] = {}
	if not recipe.has("palette"):
		recipe["palette"] = {}
	_sync_controls()
	dirty = true

func _unique_name(base: String) -> String:
	var names := CharRecipe.list_names()
	var n := base
	var k := 2
	while names.has(n):
		n = "%s_%d" % [base, k]
		k += 1
	return n

func _on_new() -> void:
	_load(CharRecipe.randomized(_unique_name("novo"), CharRecipe.BODIES[body_opt.selected], randi() % 100000))
	status.text = "Receita nova (ainda não salva)."

func _on_duplicate() -> void:
	if recipe.is_empty():
		return
	var r := recipe.duplicate(true)
	r["name"] = _unique_name(str(recipe.name))
	_load(r)
	status.text = "Cópia independente (ainda não salva)."

## Variação: herda tudo da receita atual e guarda só o que você mudar (recoloração, acessórios).
func _on_variant() -> void:
	if recipe.is_empty():
		return
	var res := CharRecipe.resolve(recipe)
	var r := {"name": _unique_name(str(recipe.name) + "_var"), "label": "Variação de " + str(recipe.name), "body": res.body,
		"base": recipe.name, "seed": int(res.seed) + 1, "clip": res.clip, "params": {}, "palette": {}}
	_load(r)
	status.text = "Variação de %s: só as diferenças são gravadas. Salve a receita-base antes." % recipe.base

func _on_save() -> void:
	if str(recipe.get("name", "")) == "":
		status.text = "Dê um nome à receita."
		return
	CharRecipe.save_recipe(recipe)
	_refresh_list(recipe.name)
	status.text = "Receita salva em %s/%s.json" % [CharRecipe.DIR, recipe.name]

func _on_export() -> void:
	_on_save()
	var info := CharGen.export_recipe(recipe, self)
	if info.is_empty():
		status.text = "Falha ao exportar (veja o console)."
		return
	status.text = "Exportado: %s\nhorda: assets/baked/%s.mesh.res + .vat.res (%d vértices × %d quadros)\ncena: %s" % [recipe.name, recipe.name, info.verts, info.frames, info.scene]

func _on_export_all() -> void:
	var done := CharGen.export_all(self)
	status.text = "Exportados: " + ", ".join(PackedStringArray(done.keys()))

func _on_body(i: int) -> void:
	if _loading:
		return
	recipe["body"] = CharRecipe.BODIES[i]
	recipe["base"] = ""
	recipe["params"] = {}
	recipe["clip"] = CharRecipe.default_clip(recipe.body)
	_sync_controls()
	dirty = true

func _on_base(i: int) -> void:
	if _loading:
		return
	recipe["base"] = "" if i == 0 else base_opt.get_item_text(i)
	_sync_controls()
	dirty = true

func _on_randomize() -> void:
	var res := CharRecipe.resolve(recipe)
	var s := randi() % 100000
	var r := CharRecipe.randomized(str(recipe.get("name", "novo")), res.body, s)
	r["label"] = recipe.get("label", r.label)
	_load(r)
	status.text = "Sorteado com a semente %d." % s

# ------------------------------------------------------------------ controles

func _set_param(k: String, v: Variant) -> void:
	if _loading:
		return
	(recipe.params as Dictionary)[k] = v
	dirty = true

func _sync_controls() -> void:
	_loading = true
	var res := CharRecipe.resolve(recipe)
	name_edit.text = str(recipe.get("name", ""))
	label_edit.text = str(recipe.get("label", ""))
	body_opt.select(CharRecipe.BODIES.find(res.body))
	base_opt.clear()
	base_opt.add_item("(nenhuma)")
	for n in CharRecipe.list_names():
		if n != recipe.get("name", ""):
			base_opt.add_item(n)
			if n == recipe.get("base", ""):
				base_opt.select(base_opt.item_count - 1)
	clip_opt.clear()
	for c: String in CharRecipe.CLIPS[res.body]:
		clip_opt.add_item(c)
		if c == res.clip:
			clip_opt.select(clip_opt.item_count - 1)
	seed_spin.value = int(res.seed)
	for c in params_box.get_children():
		params_box.remove_child(c)
		c.queue_free()
	var grids := {}
	for p: Dictionary in CharRecipe.params_for(res.body):
		if not grids.has(p.group):
			params_box.add_child(_title(p.group))
			var ng := GridContainer.new()
			ng.columns = 2
			ng.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			params_box.add_child(ng)
			grids[p.group] = ng
		var grid: GridContainer = grids[p.group]
		grid.add_child(_dim(p.label))
		var k: String = p.k
		match p.t:
			"f", "i":
				var hb := HBoxContainer.new()
				hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var s := HSlider.new()
				s.min_value = p.min
				s.max_value = p.max
				s.step = 1.0 if p.t == "i" else 0.01
				s.value = float(res[k])
				s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				s.custom_minimum_size.x = 120
				var vl := Label.new()
				vl.custom_minimum_size.x = 40
				vl.text = ("%d" if p.t == "i" else "%.2f") % res[k]
				var is_int: bool = p.t == "i"
				s.value_changed.connect(func(v: float) -> void:
					vl.text = ("%d" % int(v)) if is_int else ("%.2f" % v)
					_set_param(k, int(v) if is_int else v))
				hb.add_child(s)
				hb.add_child(vl)
				grid.add_child(hb)
			"e":
				var ob := OptionButton.new()
				var opts: Array = p.opts
				for o: String in opts:
					ob.add_item(o)
				ob.select(opts.find(res[k]))
				ob.item_selected.connect(func(i: int) -> void: _set_param(k, opts[i]))
				grid.add_child(ob)
			"b":
				var cb := CheckBox.new()
				cb.button_pressed = bool(res[k])
				cb.toggled.connect(func(on: bool) -> void: _set_param(k, on))
				grid.add_child(cb)
	params_box.add_child(_title("Paleta"))
	var pg := GridContainer.new()
	pg.columns = 2
	params_box.add_child(pg)
	for key: String in CharRecipe.PALETTE_KEYS:
		pg.add_child(_dim(CharRecipe.PALETTE_LABELS[key]))
		var cp := ColorPickerButton.new()
		cp.custom_minimum_size = Vector2(120, 26)
		cp.edit_alpha = false
		cp.color = res.pal[key]
		cp.color_changed.connect(func(c: Color) -> void:
			(recipe.palette as Dictionary)[key] = "#" + c.to_html(false)
			dirty = true)
		pg.add_child(cp)
	_loading = false

# ------------------------------------------------------------------ prévia

func _rebuild() -> void:
	var keep := ""
	if anim_opt.selected >= 0:
		keep = anim_opt.get_item_text(anim_opt.selected)
	if built.has("node") and is_instance_valid(built.node):
		(built.node as Node).queue_free()
	built = CharGen.build(recipe)
	pivot.add_child(built.node)
	var res: Dictionary = built.recipe
	anim_opt.clear()
	var ap: AnimationPlayer = built.player
	var want := keep if keep != "" else "idle_a"
	for a in ap.get_animation_list():
		anim_opt.add_item(str(a).trim_prefix(CharRig.PREFIX))
		if anim_opt.get_item_text(anim_opt.item_count - 1) == want:
			anim_opt.select(anim_opt.item_count - 1)
	if anim_opt.selected < 0 and anim_opt.item_count > 0:
		anim_opt.select(0)
	_play_selected()
	var b: AABB = built.bounds
	var h := maxf(b.size.y, 1.0)
	var span := maxf(h, maxf(b.size.x, b.size.z) * 0.9)
	camera.position = Vector3(0, h * 0.5 + span * 0.28, span * 2.35)
	camera.look_at(Vector3(0, h * 0.47, 0))
	var src: Dictionary = (built.builder as CharMesh).to_src(built.to_skel)
	stats.text = "%s · %d triângulos · %d vértices na VAT · altura bruta %.2f" % [res.body, built.tris, (src.pos as PackedVector3Array).size(), b.size.y]
	_update_horde_preview()

func _play_selected() -> void:
	if not built.has("player") or anim_opt.selected < 0:
		return
	var ap: AnimationPlayer = built.player
	var full := CharRig.PREFIX + anim_opt.get_item_text(anim_opt.selected)
	if ap.has_animation(full):
		ap.play(full, 0.1)

## Mostra a malha assada com o shader da horda (o que o jogo desenha aos milhares).
func _update_horde_preview() -> void:
	if not built.has("node"):
		return
	var on := horde_check.button_pressed
	horde_mmi.visible = on
	(built.node as Node3D).visible = not on
	if not on:
		return
	var baked := CharGen.bake_horde(built)
	_play_selected()
	if baked.is_empty():
		horde_mmi.visible = false
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = baked.mesh
	mm.instance_count = 1
	var h: float = baked.info.height
	mm.set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * h), Vector3.ZERO))
	mm.set_instance_color(0, Color.WHITE)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://run/vat_horde.gdshader")
	mat.set_shader_parameter("vat", ImageTexture.create_from_image(baked.image))
	mat.set_shader_parameter("frames", float(baked.info.frames))
	horde_mmi.multimesh = mm
	horde_mmi.material_override = mat

# ------------------------------------------------------------------ capturas (validação visual)

func _snap(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)

func _pick_anim(clip: String) -> void:
	for i in range(anim_opt.item_count):
		if anim_opt.get_item_text(i) == clip:
			anim_opt.select(i)
	_play_selected()

## Para cada receita: parado (frente e 3/4), correndo e a versão da horda. Salva <pasta>/<nome>_*.png.
func _shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	spin_check.button_pressed = false
	await get_tree().create_timer(0.4).timeout
	for i in range(list.item_count):
		list.select(i)
		_on_select(i)
		var n := list.get_item_text(i)
		pivot.rotation.y = 0.0
		horde_check.button_pressed = false
		await get_tree().create_timer(0.25).timeout
		_pick_anim("idle_a")
		await get_tree().create_timer(0.3).timeout
		await _snap(dir.path_join(n + "_idle_frente.png"))
		pivot.rotation.y = 0.75
		await get_tree().create_timer(0.1).timeout
		await _snap(dir.path_join(n + "_idle.png"))
		pivot.rotation.y = 2.6
		await get_tree().create_timer(0.1).timeout
		await _snap(dir.path_join(n + "_idle_costas.png"))
		pivot.rotation.y = 0.9
		_pick_anim(str(built.recipe.clip))
		await get_tree().create_timer(0.33).timeout
		await _snap(dir.path_join(n + "_run.png"))
		await get_tree().create_timer(0.17).timeout
		await _snap(dir.path_join(n + "_run2.png"))
		horde_check.button_pressed = true
		await get_tree().create_timer(0.3).timeout
		await _snap(dir.path_join(n + "_horda.png"))
	get_tree().quit()

## Aba Equipamentos: alguns itens no manequim (idle e corrida) e sozinhos. Salva <pasta>/gear_<nome>_*.png.
func _gear_shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	tabs.current_tab = 1
	gear_panel.spin_check.button_pressed = false
	await get_tree().create_timer(0.5).timeout
	for n in ["item_sword", "item_staff", "item_bow", "item_shield", "item_plate", "item_robe", "item_iron_helm", "item_greaves", "gem_fireball", "sup_multi"]:
		if not gear_panel.select_name(n):
			continue
		gear_panel.pivot.rotation.y = 0.6
		for pose: Array in [[0, "idle"], [1, "run"]]:
			gear_panel.anim_opt.select(pose[0])
			gear_panel.on_body.button_pressed = true
			gear_panel.dirty = true
			await get_tree().create_timer(0.45).timeout
			await _snap(dir.path_join("gear_%s_%s.png" % [n, pose[1]]))
		gear_panel.on_body.button_pressed = false
		gear_panel.dirty = true
		await get_tree().create_timer(0.3).timeout
		await _snap(dir.path_join("gear_%s_solo.png" % n))
	get_tree().quit()
