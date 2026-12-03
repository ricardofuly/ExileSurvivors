class_name GearPanel
extends HBoxContainer
## Aba "Equipamentos" do criador (tools/character_maker.tscn): receitas de armas, armaduras, joias,
## frascos e gemas; parâmetros, paleta, sorteio por semente, prévia 3D (sozinho ou no manequim animado),
## prévia do ícone e exportação (GearGen).

var recipe: Dictionary = {}
var built: Dictionary = {}
var dirty := false
var _loading := false
var _names: PackedStringArray = []

var group_opt: OptionButton
var list: ItemList
var name_edit: LineEdit
var label_edit: LineEdit
var kind_opt: OptionButton
var seed_spin: SpinBox
var params_box: VBoxContainer
var status: Label
var stats: Label
var icon_rect: TextureRect
var on_body: CheckBox
var spin_check: CheckBox
var anim_opt: OptionButton
var viewport: SubViewport
var pivot: Node3D
var camera: Camera3D
var mannequin: Dictionary = {}
var shown: Node3D

func _ready() -> void:
	add_theme_constant_override("separation", 10)
	_build_ui()
	var made := GearRecipe.ensure_defaults()
	if not made.is_empty():
		status.text = "%d receitas criadas a partir do ItemDB / DB (gemas e suportes)." % made.size()
	_refresh_list("")

# ------------------------------------------------------------------ interface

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

func _build_ui() -> void:
	# ---- esquerda: receitas
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 260
	add_child(left)
	left.add_child(_title("Equipamentos"))
	group_opt = OptionButton.new()
	group_opt.add_item("Todos")
	for g in GearRecipe.GROUPS:
		group_opt.add_item(GearRecipe.GROUP_LABELS[g])
	group_opt.item_selected.connect(func(_i: int) -> void: _refresh_list(str(recipe.get("name", ""))))
	left.add_child(group_opt)
	list = ItemList.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.fixed_icon_size = Vector2i(32, 32)
	list.item_selected.connect(_on_select)
	left.add_child(list)
	var lb := HBoxContainer.new()
	left.add_child(lb)
	lb.add_child(_button("Nova", _on_new))
	lb.add_child(_button("Duplicar", _on_duplicate))
	lb.add_child(_button("Faltantes", _on_defaults))
	left.add_child(_dim("Nome (item_<base>, gem_<gema>, sup_<suporte>)"))
	name_edit = LineEdit.new()
	name_edit.text_changed.connect(func(t: String) -> void: recipe["name"] = t.strip_edges().to_snake_case())
	left.add_child(name_edit)
	left.add_child(_dim("Descrição"))
	label_edit = LineEdit.new()
	label_edit.text_changed.connect(func(t: String) -> void: recipe["label"] = t)
	left.add_child(label_edit)
	left.add_child(_button("Salvar receita", _on_save))
	left.add_child(_button("Exportar este item", _on_export))
	left.add_child(_button("Exportar todo o equipamento", _on_export_all))
	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size.y = 90
	status.add_theme_color_override("font_color", UIKit.TEXT_DIM)
	left.add_child(status)

	# ---- centro: prévia 3D + ícone
	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(center)
	var stage := Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.add_child(stage)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_child(svc)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	svc.add_child(viewport)
	_build_stage()
	var icon_bg := PanelContainer.new()
	icon_bg.position = Vector2(12, 12)
	stage.add_child(icon_bg)
	var ib := VBoxContainer.new()
	icon_bg.add_child(ib)
	ib.add_child(_dim("Ícone (128 px)"))
	icon_rect = TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(128, 128)
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	ib.add_child(icon_rect)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	center.add_child(bar)
	on_body = CheckBox.new()
	on_body.text = "No personagem"
	on_body.button_pressed = true
	on_body.toggled.connect(func(_on: bool) -> void: dirty = true)
	bar.add_child(on_body)
	bar.add_child(_dim("Animação"))
	anim_opt = OptionButton.new()
	for c in ["idle_a", "run_a", "walk_a", "melee_onehand_slice_a", "onehand_spellcast_a", "dash_a"]:
		anim_opt.add_item(c)
	anim_opt.item_selected.connect(func(_i: int) -> void: _play())
	bar.add_child(anim_opt)
	spin_check = CheckBox.new()
	spin_check.text = "Girar"
	spin_check.button_pressed = true
	bar.add_child(spin_check)
	stats = Label.new()
	stats.add_theme_color_override("font_color", UIKit.TEXT_DIM)
	stats.clip_text = true
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(stats)

	# ---- direita: parâmetros
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 430
	add_child(right)
	right.add_child(_title("Parâmetros"))
	var g := GridContainer.new()
	g.columns = 2
	right.add_child(g)
	g.add_child(_dim("Tipo"))
	kind_opt = OptionButton.new()
	kind_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in GearRecipe.KINDS:
		kind_opt.add_item(GearRecipe.KINDS[k].label)
	kind_opt.item_selected.connect(_on_kind)
	g.add_child(kind_opt)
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
	camera.fov = 30
	viewport.add_child(camera)
	pivot = Node3D.new()
	viewport.add_child(pivot)
	# manequim neutro para vestir armaduras e segurar armas
	var mq := {"name": "manequim", "body": "humanoide", "seed": 2, "clip": "idle_a",
		"params": {"face": "olhos", "hair": "curto", "leg_style": "botas", "jitter": 0.0},
		"palette": {"skin": "#b9ad9e", "hair": "#6b6460", "primary": "#55575e", "secondary": "#8a8c92", "dark": "#38393d", "accent": "#8a8c92"}}
	mannequin = CharGen.build(mq)
	pivot.add_child(mannequin.node)

func _process(delta: float) -> void:
	if dirty:
		dirty = false
		_rebuild()
	if spin_check.button_pressed:
		pivot.rotation.y += delta * 0.7

# ------------------------------------------------------------------ receitas

func _group_filter() -> String:
	return "" if group_opt.selected <= 0 else GearRecipe.GROUPS[group_opt.selected - 1]

func _refresh_list(select_name: String) -> void:
	list.clear()
	_names = PackedStringArray()
	var gf := _group_filter()
	for n in GearRecipe.list_names():
		var r := GearRecipe.load_recipe(n)
		var kind: String = r.get("kind", "espada")
		if gf != "" and GearRecipe.kind_info(kind).group != gf:
			continue
		var tex := Visuals.icon(n)
		list.add_item("%s  ·  %s" % [r.get("label", n), n], tex)
		_names.append(n)
		if n == select_name:
			list.select(list.item_count - 1)
	if not list.is_anything_selected() and list.item_count > 0 and recipe.is_empty():
		list.select(0)
		_on_select(0)

func _on_select(i: int) -> void:
	_load(GearRecipe.load_recipe(_names[i]))

func _load(r: Dictionary) -> void:
	recipe = r
	for k in ["params", "palette", "ref"]:
		if not recipe.has(k):
			recipe[k] = {}
	_sync_controls()
	dirty = true

func _unique(base: String) -> String:
	var names := GearRecipe.list_names()
	var n := base
	var k := 2
	while names.has(n):
		n = "%s_%d" % [base, k]
		k += 1
	return n

func _on_new() -> void:
	var kind: String = GearRecipe.KINDS.keys()[maxi(0, kind_opt.selected)]
	_load(GearRecipe.randomized(_unique("novo_" + kind), kind, randi() % 100000))
	status.text = "Item novo (ainda não salvo). Para o jogo achar sozinho, use item_<base>, gem_<gema> ou sup_<suporte>."

func _on_duplicate() -> void:
	if recipe.is_empty():
		return
	var r := recipe.duplicate(true)
	r["name"] = _unique(str(recipe.name))
	_load(r)
	status.text = "Cópia (ainda não salva)."

func _on_defaults() -> void:
	var made := GearRecipe.ensure_defaults()
	_refresh_list(str(recipe.get("name", "")))
	status.text = "Nada faltando." if made.is_empty() else "Criadas: " + ", ".join(made)

func _on_save() -> void:
	if str(recipe.get("name", "")) == "":
		status.text = "Dê um nome ao item."
		return
	GearRecipe.save_recipe(recipe)
	_refresh_list(recipe.name)
	status.text = "Receita salva em %s/%s.json" % [GearRecipe.DIR, recipe.name]

func _on_export() -> void:
	_on_save()
	var info := GearGen.export_recipe(recipe)
	if info.is_empty():
		status.text = "Falha ao exportar (veja o console)."
		return
	Visuals.reload_gear()
	_refresh_list(recipe.name)
	status.text = "Exportado: %s\n%s\n%s" % [recipe.name, info.mesh, info.icon]

func _on_export_all() -> void:
	var done := GearGen.export_all()
	Visuals.reload_gear()
	_refresh_list(str(recipe.get("name", "")))
	status.text = "%d itens exportados." % done.size()

func _on_kind(i: int) -> void:
	if _loading:
		return
	recipe["kind"] = GearRecipe.KINDS.keys()[i]
	recipe["params"] = {}
	_sync_controls()
	dirty = true

func _on_randomize() -> void:
	var kind: String = recipe.get("kind", "espada")
	var s := randi() % 100000
	var r := GearRecipe.randomized(str(recipe.get("name", "novo")), kind, s)
	r["label"] = recipe.get("label", r.label)
	r["ref"] = recipe.get("ref", {})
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
	var res := GearRecipe.resolve(recipe)
	name_edit.text = str(recipe.get("name", ""))
	label_edit.text = str(recipe.get("label", ""))
	kind_opt.select(GearRecipe.KINDS.keys().find(res.kind))
	seed_spin.value = int(res.seed)
	for c in params_box.get_children():
		params_box.remove_child(c)
		c.queue_free()
	params_box.add_child(_title(GearRecipe.kind_info(res.kind).label))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	params_box.add_child(grid)
	for p: Dictionary in GearRecipe.params_for(res.kind):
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
				var is_int: bool = p.t == "i"
				vl.text = ("%d" % int(res[k])) if is_int else ("%.2f" % float(res[k]))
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
	for key: String in GearRecipe.PALETTE_KEYS:
		pg.add_child(_dim(GearRecipe.PALETTE_LABELS[key]))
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

func _clear_shown() -> void:
	if shown != null and is_instance_valid(shown):
		shown.get_parent().remove_child(shown)
		shown.queue_free()
	shown = null
	if built.has("builder"):
		GearGen.free_built(built)
	built = {}

func _rebuild() -> void:
	_clear_shown()
	if recipe.is_empty():
		return
	built = GearGen.build(recipe)
	var r: Dictionary = built.recipe
	var m: CharMesh = built.builder
	icon_rect.texture = ImageTexture.create_from_image(GearGen.icon_of(built))
	var mnode: Node3D = mannequin.node
	var skel: Skeleton3D = mannequin.skeleton
	var wearable: bool = r.skinned or r.group == "arma" or r.group == "secundaria"
	var on: bool = on_body.button_pressed and wearable
	mnode.visible = on
	if on:
		var mi := MeshInstance3D.new()
		mi.mesh = GearGen.mesh_of(built)
		if r.skinned:
			skel.add_child(mi)
			mi.skeleton = NodePath("..")
			mi.skin = skel.create_skin_from_rest_transforms()
			shown = mi
		else:
			var att := BoneAttachment3D.new()
			att.bone_name = "DEF_hand_L" if r.group == "secundaria" or r.builder == "arco" else "DEF_hand_R"
			skel.add_child(att)
			att.add_child(mi)
			shown = att
		_frame(Vector3(0, 1.4, 0), 4.1)
	else:
		var mi2 := MeshInstance3D.new()
		mi2.mesh = m.to_array_mesh(Transform3D.IDENTITY, GearGen.material(), false)
		var b := m.bounds()
		mi2.position = -b.get_center()
		var holder := Node3D.new()
		holder.add_child(mi2)
		pivot.add_child(holder)
		shown = holder
		_frame(Vector3.ZERO, maxf(b.size.x, maxf(b.size.y, b.size.z)) * 1.25)
	_play()
	var hint := ""
	if r.skinned:
		hint = " · vestível (Actor.attach_gear)"
	elif wearable:
		hint = " · na mão (Actor.attach_weapon)"
	stats.text = "%s · %d triângulos%s" % [GearRecipe.kind_info(r.kind).label, m.tri_count(), hint]

func _frame(center: Vector3, span: float) -> void:
	camera.position = center + Vector3(0, span * 0.22, span * 1.9)
	camera.look_at(center)

func _play() -> void:
	var ap: AnimationPlayer = mannequin.player
	var full := CharRig.PREFIX + anim_opt.get_item_text(maxi(0, anim_opt.selected))
	if ap.has_animation(full):
		ap.play(full, 0.1)

## Seleciona um item pelo nome (usado nas capturas automáticas).
func select_name(n: String) -> bool:
	group_opt.select(0)
	_refresh_list(n)
	var i := _names.find(n)
	if i < 0:
		return false
	list.select(i)
	_on_select(i)
	return true
