extends Node
## Raiz do jogo: alterna entre o Hub (PoE) e a Run (VS). GDD §2.5 — camadas separadas pelo momento de jogo.

var hub_layer: CanvasLayer
var menu_layer: CanvasLayer
var run_node: Node
var theme: Theme
var bot := false
## Gameplay simulada no fundo do menu (run em modo demo). Troca de bioma a cada DEMO_CYCLE s.
var demo_node: Node3D
var demo_t := 0.0
var demo_busy := false
const DEMO_CYCLE := 75.0
const DEMO_BIOMES := ["pantano", "ruinas", "deserto", "catacumbas"]   ## os que ficam bonitos só com o kit
var demo_biome_i := -1

func _ready() -> void:
	Gamepad.screen_source = _gamepad_screen
	theme = UIKit.make_theme()
	# a UI é desenhada em 1600×900 e escala com a janela (stretch canvas_items + expand); abaixo disso
	# o texto fica pequeno demais para ler
	get_window().min_size = Vector2i(960, 540)
	GameState.run_requested.connect(_start_run)
	GameState.run_finished.connect(_end_run)
	var args := OS.get_cmdline_user_args()
	var shots := ""
	for a in args:
		if a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
	if args.has("--autorun"):
		bot = true
		# teste automatizado: entra direto numa run com o bot (ver README). Não grava no save.
		# opções: --class=ID --tier=N --biome=ID --mods=a,b --curse=N --skills=g1,g2 --uniques=u1:s1+s2,u2 --until=SEG --cheat --dummy --tohub
		#         --bossat=SEG (chefe mais cedo) --pinnacle (chefe final)
		GameState.no_save = true
		GameState.new_game()
		var opt := {}
		for a in args:
			if a.begins_with("--") and a.contains("="):
				opt[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
		if opt.has("class"):
			GameState.data.active_class = opt["class"]
		# como um personagem recém-criado de verdade: gema inicial + as outras 2 da classe na Bolsa
		GameState.create_char(GameState.data.active_class, "", {}, GameState.start_gem_of(GameState.data.active_class))
		if opt.has("skills"):
			var sk: Array = []
			for g in str(opt.skills).split(","):
				GameState.own_gem(g)
				GameState.data.owned_gems[g].sockets = 4
				var sups: Array = []
				for eid in DB.EVOLUTIONS:
					if DB.EVOLUTIONS[eid].gem == g:
						sups = (DB.EVOLUTIONS[eid].supports as Array).duplicate()
				# --sup=a,b: suportes extras em toda gema que os aceite (testes)
				if opt.has("sup"):
					GameState.data.owned_gems[g].sockets = 5
					for sid in str(opt.sup).split(","):
						var sd: Dictionary = DB.SUPPORTS.get(sid, {})
						if sd.is_empty() or sups.has(sid) or sups.size() >= 5:
							continue
						var fits: bool = (sd.req as Array).is_empty()
						for t in sd.req:
							if (DB.GEMS[g].tags as Array).has(t):
								fits = true
						if fits:
							sups.append(sid)
				sk.append({"gem": g, "supports": sups})
			while sk.size() < GameState.SKILL_SLOTS:
				sk.append(null)
			GameState.chr.skills = sk
		if opt.has("uniques"):
			# Únicos de Habilidade (GDD §9.8): --uniques=guardian_plate:leech+multi,warden_helm
			for spec in str(opt.uniques).split(",", false):
				var parts := spec.split(":")
				var it := Items.make_unique(parts[0], 30)
				if it.is_empty():
					continue
				var slot: String = ItemDB.BASES[it.base].slot
				GameState.chr.equipment[slot] = it
				if parts.size() > 1:
					for sid in parts[1].split("+", false):
						GameState.data.owned_supports[sid] = int(GameState.data.owned_supports.get(sid, 0)) + 1
						GameState.data.owned_supports[sid] = maxi(1, int(GameState.data.owned_supports[sid]))
						it["sockets"] = maxi(int(it.sockets), (it.supports as Array).size() + 1)
						GameState.item_socket(slot, sid)
		if opt.has("asc"):
			# --asc=tempestuario: ativa a Ascendência com TODOS os nós (testes dos ápices)
			GameState.chr.ascendancy = str(opt.asc)
			GameState.chr.asc_points = 10
			for n in DB.ASCENDANCIES[str(opt.asc)].nodes:
				GameState.chr.asc_nodes.append(n.id)
		if opt.has("tree"):
			# --tree=ks_resolute,ks_oasis: aloca o caminho até cada nó (testes das keystones)
			GameState.chr.level = 60
			for id in str(opt.tree).split(",", false):
				GameState.chr.tree.append_array(PassiveTree.path_to(GameState.chr.tree, id, GameState.chr["class"]))
		var mods: Array = []
		if opt.has("mods"):
			mods = Array(str(opt.mods).split(","))
		var key := DB.new_key(int(opt.get("tier", "1")), opt.get("biome", "ruinas"), 2 if mods.size() > 0 else 0, mods)
		var extra := {}
		if opt.has("zoom"):
			extra["zoom"] = float(opt.zoom)
		if opt.has("seed"):
			extra["seed"] = int(opt.seed)
		if opt.has("bossat"):
			extra["boss_at"] = float(opt.bossat)   # chefe antes (testes dos chefes)
		if args.has("--pinnacle"):
			extra["pinnacle"] = true
		if opt.has("shot-times"):
			var st: Array = []
			for x in str(opt["shot-times"]).split(","):
				st.append(float(x))
			extra["shot_times"] = st
		var run_cfg := {"mode": "dummy" if args.has("--dummy") else "map", "key": key, "key_index": -1,
			"curse": int(opt.get("curse", "0")), "bot": true, "shots": shots, "until": float(opt.get("until", "0")),
			"cheat": args.has("--cheat") or opt.has("stress"), "to_hub": args.has("--tohub"), "stress": int(opt.get("stress", "0"))}
		run_cfg.merge(extra)
		GameState.start_run(run_cfg)
		if args.has("--tohub"):
			await GameState.run_finished
			await get_tree().create_timer(1.0).timeout
			if shots != "":
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(shots.path_join("loot.png"))
			print("TOHUB OK stash=%d nivel=%d" % [GameState.stash().size(), int(GameState.chr.level)])
			get_tree().quit()
	elif shots != "":
		_show_hub()
		_hub_shots(shots)
	elif Array(args).any(func(x): return str(x).begins_with("--menu-shots")):
		_menu_shots()
	elif args.has("--hub"):
		_show_hub()
	else:
		_show_menu()

## Captura cada aba do hub em PNG (validação visual automatizada).
func _hub_shots(dir: String) -> void:
	GameState.no_save = true
	var hub: Control = hub_layer.get_child(0)
	await get_tree().create_timer(0.5).timeout
	var tabs: TabContainer = hub.get("tabs")
	for i in range(tabs.get_tab_count()):
		tabs.current_tab = i
		await get_tree().create_timer(0.35).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(dir.path_join("hub_%d.png" % i))
	get_tree().quit()

## Menu principal (abertura do jogo e botão "Menu" do hub).
func _show_menu() -> void:
	_clear_hub()
	if run_node != null:
		run_node.queue_free()
		run_node = null
	var with_demo := not OS.get_cmdline_user_args().has("--nodemo")
	if with_demo:
		_start_demo()
	menu_layer = CanvasLayer.new()
	add_child(menu_layer)
	var m := Control.new()
	m.theme = theme
	m.set_script(load("res://ui/main_menu.gd"))
	m.set("demo_bg", with_demo)
	menu_layer.add_child(m)
	m.play_requested.connect(func(): Transition.go(func(): _show_hub()))
	m.quit_requested.connect(func():
		await Transition.cover()
		get_tree().quit())

func _clear_menu() -> void:
	if menu_layer != null:
		menu_layer.queue_free()
		menu_layer = null
	_stop_demo()

# ---------------------------------------------------------------- demo do menu
func _start_demo() -> void:
	_stop_demo()
	var biomes: Array = DEMO_BIOMES.filter(func(b): return DB.BIOMES.has(b))
	if biomes.is_empty():
		biomes = DB.BIOMES.keys()
	demo_biome_i = (demo_biome_i + 1) % biomes.size()   # começa no pântano (com água) e alterna
	demo_node = Node3D.new()
	demo_node.name = "MenuDemo"
	demo_node.set_script(load("res://run/run.gd"))
	demo_node.set("cfg", {"mode": "map", "key": DB.new_key(3, biomes[demo_biome_i]), "key_index": -1, "curse": 0,
		"demo": true, "zoom": 0.82, "demo_level": 5})
	demo_node.set("ui_theme", theme)
	add_child(demo_node)
	move_child(demo_node, 0)
	demo_t = 0.0

func _stop_demo() -> void:
	if demo_node != null and is_instance_valid(demo_node):
		demo_node.queue_free()
	demo_node = null

func _menu_bg() -> Control:
	if menu_layer == null or menu_layer.get_child_count() == 0:
		return null
	return menu_layer.get_child(0).get("bg_node")

func _process(delta: float) -> void:
	if demo_node == null or not is_instance_valid(demo_node) or menu_layer == null:
		return
	# a seleção de personagem cobre a tela inteira: pausa e esconde a demo enquanto ela está aberta
	var m: Node = menu_layer.get_child(0) if menu_layer.get_child_count() > 0 else null
	var covered: bool = m != null and m.get("chooser") != null
	demo_node.visible = not covered
	demo_node.process_mode = Node.PROCESS_MODE_DISABLED if covered else Node.PROCESS_MODE_INHERIT
	if covered or demo_busy:
		return
	demo_t += delta
	if demo_t >= DEMO_CYCLE:
		_cycle_demo()

## Troca de bioma com um fade pelo véu do menu (o menu continua visível por cima).
func _cycle_demo() -> void:
	demo_busy = true
	var bg := _menu_bg()
	if bg != null:
		var tw := create_tween()
		tw.tween_property(bg, "fade", 1.0, 0.6)
		await tw.finished
	if menu_layer != null:
		_start_demo()
		await get_tree().process_frame
		await get_tree().process_frame
		bg = _menu_bg()
		if bg != null:
			create_tween().tween_property(bg, "fade", 0.0, 0.9)
	demo_busy = false

func _clear_hub() -> void:
	if hub_layer != null:
		hub_layer.queue_free()
		hub_layer = null

## Volta do hub para o menu principal (com a cortina de transição).
func go_menu() -> void:
	Transition.go(func(): _show_menu())

## Captura menu, opções, créditos e escolha de personagem em PNG (validação visual).
func _menu_shots() -> void:
	GameState.no_save = true
	var dir := "user://menu_shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--menu-shots="):
			dir = a.trim_prefix("--menu-shots=")
	DirAccess.make_dir_recursive_absolute(dir)
	GameState.data["last_run"] = {"biome": "Ruínas Cinzentas", "tier": 1, "victory": true, "time": 629.0, "kills": 8934, "items": 17}
	_show_menu()
	var m: Control = menu_layer.get_child(0)
	await get_tree().create_timer(2.4).timeout
	await _snap(dir, "menu")
	m.call("_open_chooser", false)
	await get_tree().create_timer(1.4).timeout
	await _snap(dir, "chooser")
	var sel: Node = m.get("chooser").get_child(m.get("chooser").get_child_count() - 1)
	sel.call("rotate_by", 1)
	await get_tree().create_timer(1.2).timeout
	await _snap(dir, "chooser_turn")
	sel.call("_choose")
	await get_tree().create_timer(1.4).timeout
	await _snap(dir, "char_options")
	var opt: Node = m.get("chooser").get_child(m.get("chooser").get_child_count() - 1)
	opt.call("_set_look", "robe", 3)
	opt.call("_set_look", "trim", 5)
	opt.call("_set_look", "build", 2)
	await get_tree().create_timer(0.6).timeout
	await _snap(dir, "char_options_look")
	m.call("_close_chooser")
	m.call("_open_options")
	await get_tree().create_timer(0.8).timeout
	await _snap(dir, "options")
	var o: Control = m.get_child(m.get_child_count() - 1)
	o.queue_free()
	m.call("_open_credits")
	await get_tree().create_timer(3.0).timeout
	await _snap(dir, "credits")
	get_tree().quit()

func _snap(dir: String, name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join(name_ + ".png"))

func _gamepad_screen() -> Control:
	if is_instance_valid(run_node):
		var hud = run_node.hud
		var coach = run_node.coach
		if is_instance_valid(coach) and is_instance_valid(coach.confirm) and not coach.confirm.is_queued_for_deletion():
			return coach.confirm
		if is_instance_valid(hud) and (is_instance_valid(hud.modal_root) or is_instance_valid(hud.guide)):
			return hud.root
		if is_instance_valid(hud) and hud.dummy_navigation:
			return hud.dummy_panel
		return null
	var layer := hub_layer if is_instance_valid(hub_layer) else menu_layer
	return layer.get_child(0) as Control if is_instance_valid(layer) and layer.get_child_count() > 0 else null

func _show_hub() -> void:
	_clear_menu()
	if run_node != null:
		run_node.queue_free()
		run_node = null
	Engine.time_scale = 1.0
	get_tree().paused = false
	hub_layer = CanvasLayer.new()
	add_child(hub_layer)
	var hub := Control.new()
	hub.theme = theme
	hub.set_script(load("res://hub/hub.gd"))
	hub_layer.add_child(hub)

func _start_run(cfg: Dictionary) -> void:
	if not bot and not Transition.busy:
		await Transition.cover()
		_do_start_run(cfg)
		await get_tree().process_frame
		await get_tree().process_frame
		Transition.uncover(0.6)
		return
	_do_start_run(cfg)

func _do_start_run(cfg: Dictionary) -> void:
	_clear_menu()
	if hub_layer != null:
		hub_layer.queue_free()
		hub_layer = null
	if run_node != null:
		run_node.queue_free()
	run_node = Node3D.new()
	run_node.set_script(load("res://run/run.gd"))
	run_node.set("cfg", cfg)
	run_node.set("ui_theme", theme)
	add_child(run_node)

func _end_run(result: Dictionary) -> void:
	if result.get("mode", "map") == "map" and result.has("time"):
		GameState.data["last_run"] = {"biome": result.get("biome", ""), "tier": int(result.get("tier", 1)), "victory": result.get("victory", false),
			"died": result.get("died", false), "time": float(result.get("time", 0.0)), "kills": int(result.get("kills", 0)),
			"items": (result.get("items", []) as Array).size()}
		GameState.save()
	if bot:
		call_deferred("_show_hub")
	else:
		Transition.go(func(): _show_hub())
