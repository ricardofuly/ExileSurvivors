extends Node
## Ferramenta: passeio automático pelo hub para gravar vídeo (trailer/shorts). Monta um personagem de
## demonstração já avançado (gemas, suportes, árvore, stash, moedas) SEM gravar no save, abre o hub e
## percorre Gemas → Árvore → Atlas → Bancada em tempos fixos.
##   godot --path . --write-movie marketing/footage/hub.avi --fixed-fps 60 res://tools/showcase_hub.tscn
## Marcas de tempo (s): 0 Gemas · 1.6 lista de gemas · 5.4 Árvore · 6.2 visão geral · 10.5 Atlas · 14.5 Bancada · 19 fim

var main: Node
var t := 0.0
var steps: Array = []

func _ready() -> void:
	GameState.no_save = true
	GameState.new_game()
	GameState.set_class("arcanista")
	GameState.create_char("arcanista", "Sefa", {"robe": 1, "trim": 1}, "fireball")
	var chr: Dictionary = GameState.chr
	chr.level = 32
	chr.runs_done = 9
	GameState.data["tutorial"] = {"run_done": true, "hub_done": true, "off": false, "steps": {}}
	for g in DB.GEMS:
		GameState.own_gem(g)
	for s in DB.SUPPORTS:
		GameState.data.owned_supports[s] = 2
	chr.skills[0] = {"gem": "fireball", "supports": ["multi", "area"]}
	chr.skills[1] = {"gem": "chain_lightning", "supports": ["echo", "chain"]}
	chr.skills[2] = {"gem": "skeleton_mages", "supports": ["minion_life"]}
	# árvore: caminho guloso simples até ~28 nós a partir do início
	var cid := "arcanista"
	while (chr.tree as Array).size() < 28:
		var av: Array = PassiveTree.available(chr.tree, cid).keys()
		if av.is_empty():
			break
		av.sort()
		chr.tree.append(av[(chr.tree as Array).size() * 7 % av.size()])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for b in ["staff", "robe", "circlet", "amulet_int", "ring_cold", "flask_life", "orb", "slippers", "ring_lightning", "flask_fury"]:
		GameState.add_item(Items.make(b, 30, 2 if rng.randf() < 0.5 else 1, rng))
	for c in DB.CURRENCY_ORDER:
		GameState.data.currencies[c] = 3 + rng.randi() % 9
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.call("_show_hub")
	steps = [
		[0.4, func(): _tab(2)],
		[1.6, func(): _scr(2).call("open_gem_picker", 3)],
		[4.8, func(): _scr(2).call("close_picker")],
		[5.4, func(): _tab(3)],
		[6.2, func(): _scr(3).get("canvas").call("fit_all")],
		[8.6, func(): _scr(3).get("canvas").call("focus_on_start", true)],
		[10.5, func(): _tab(0)],
		[14.5, func(): _tab(4)],
		[15.2, func(): _craft()],
		[19.0, func(): get_tree().quit()],
	]

func _hub() -> Control:
	var l: CanvasLayer = main.get("hub_layer")
	return l.get_child(0) if l != null and l.get_child_count() > 0 else null

func _tab(i: int) -> void:
	var h := _hub()
	if h != null:
		h.call("_select_tab", i)

func _scr(i: int) -> Node:
	return (_hub().get("tabs") as TabContainer).get_child(i)

func _craft() -> void:
	var scr := _scr(4)
	var st: Array = GameState.stash()
	if st.is_empty():
		return
	scr.call("select_item", st[0])
	await get_tree().create_timer(1.2).timeout
	scr.call("use_currency", "divindade")
	await get_tree().create_timer(1.4).timeout
	scr.call("use_currency", "lapidar")

func _process(delta: float) -> void:
	t += delta
	while not steps.is_empty() and t >= float(steps[0][0]):
		var s: Array = steps.pop_front()
		(s[1] as Callable).call()
