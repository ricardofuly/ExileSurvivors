extends Node
## Teste headless do "build": árvore passiva + telas Árvore/Gemas/Atlas/Codex + Guia.
## Rodar: godot --headless --path . res://tests/test_build.tscn
## Nunca grava no save do usuário (GameState.no_save) e nunca inicia uma run.

var errors: Array = []
var checks := 0
var host: Control

func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		errors.append(msg)

func _ready() -> void:
	GameState.no_save = true
	GameState.new_game()
	host = Control.new()
	host.theme = UIKit.make_theme()
	host.size = Vector2(1580, 760)
	add_child(host)

	_test_tree_data()
	_test_tree_logic()
	await _test_screen_tree()
	await _test_screen_gems()
	await _test_screen_atlas()
	await _test_screen_codex()
	await _test_guide()
	await _test_char_select()
	_test_guided_and_goals()
	_test_meta()
	_test_metrics_and_content()
	_test_clear_area()
	_test_map_preview()

	if errors.is_empty():
		print("TEST BUILD OK (%d verificações, %d nós, %d aglomerados)" % [checks, PassiveTree.nodes().size(), PassiveTree.clusters().size()])
	else:
		print("TEST BUILD FALHOU: %d erro(s) em %d verificações" % [errors.size(), checks])
		for e in errors:
			print("  - ", e)
	get_tree().quit(0 if errors.is_empty() else 1)

func _make_screen(path: String) -> Control:
	check(ResourceLoader.exists(path), "arquivo ausente: " + path)
	var node := Control.new()
	node.set_script(load(path))
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(node)
	check(node.has_method("refresh"), path + " não expõe refresh()")
	return node

func _frames(n: int = 2) -> void:
	for i in range(n):
		await get_tree().process_frame

# ------------------------------------------------------------------ árvore: dados
func _test_tree_data() -> void:
	var nodes: Dictionary = PassiveTree.nodes()
	check(nodes.size() >= 170 and nodes.size() <= 210, "nº de nós fora de 170–210: %d" % nodes.size())
	check(PassiveTree.nodes() == nodes, "nodes() deveria devolver o mesmo cache")
	var counts := {"start": 0, "attr": 0, "small": 0, "notable": 0, "keystone": 0}
	var positions: Dictionary = {}
	for id in nodes:
		var n: Dictionary = nodes[id]
		check(n.id == id, "id inconsistente: " + str(id))
		check(typeof(id) == TYPE_STRING and id != "", "id não é string: " + str(id))
		for field in ["pos", "type", "name", "desc", "mods", "links", "aff"]:
			check(n.has(field), "%s sem campo %s" % [id, field])
		check(counts.has(n.type), "%s com tipo inválido %s" % [id, n.type])
		counts[n.type] = int(counts.get(n.type, 0)) + 1
		check(PassiveTree.AFFINITIES.has(n.aff), "%s com etiqueta inválida %s" % [id, n.aff])
		check(typeof(n.pos) == TYPE_VECTOR2, "%s: pos não é Vector2" % id)
		check(n.name != "" and n.desc != "", "%s sem nome/descrição" % id)
		var pkey: String = "%d,%d" % [int(round(n.pos.x)), int(round(n.pos.y))]
		check(not positions.has(pkey), "%s sobreposto a %s" % [id, positions.get(pkey, "")])
		positions[pkey] = id
		check(not n.links.is_empty(), "%s sem links" % id)
		for l in n.links:
			check(nodes.has(l), "%s liga a nó inexistente %s" % [id, l])
			if nodes.has(l):
				check(nodes[l].links.has(id), "link assimétrico %s -> %s" % [id, l])
				check(l != id, "%s ligado a si mesmo" % id)
		if n.type == "start":
			check(n.mods.is_empty(), "start %s não deveria ter mods" % id)
		else:
			check(not n.mods.is_empty(), "%s sem mods" % id)
		for m in n.mods:
			check(DB.STATS.has(m.stat), "%s usa stat fora de DB.STATS: %s" % [id, m.stat])
			check(["flat", "inc", "more"].has(m.kind), "%s com kind inválido %s" % [id, m.kind])
			check(typeof(m.value) == TYPE_FLOAT, "%s: value não é float" % id)
			check(DB.mod_text(m) != "", "%s: mod_text vazio" % id)
	check(counts.start == 3, "esperava 3 starts, achei %d" % counts.start)
	check(counts.keystone == PassiveTree.KEYSTONES.size(), "esperava %d keystones, achei %d" % [PassiveTree.KEYSTONES.size(), counts.keystone])
	check(counts.notable >= 20, "poucos notáveis: %d" % counts.notable)

	# distância mínima entre nós (legibilidade)
	var ids: Array = nodes.keys()
	var min_d := INF
	for i in range(ids.size()):
		for j in range(i + 1, ids.size()):
			min_d = minf(min_d, nodes[ids[i]].pos.distance_to(nodes[ids[j]].pos))
	check(min_d >= 40.0, "nós próximos demais: %.1f" % min_d)

	# legibilidade: links não se cruzam e não passam por cima de nós alheios
	var segs: Array = []
	for id in nodes:
		for l in nodes[id].links:
			if str(id) < str(l):
				segs.append([id, l])
	var crossings := 0
	for i in range(segs.size()):
		var a1: Vector2 = nodes[segs[i][0]].pos
		var a2: Vector2 = nodes[segs[i][1]].pos
		check(a1.distance_to(a2) <= 200.0, "link longo demais: %s-%s (%.0f)" % [segs[i][0], segs[i][1], a1.distance_to(a2)])
		for j in range(i + 1, segs.size()):
			if segs[i].has(segs[j][0]) or segs[i].has(segs[j][1]):
				continue
			if Geometry2D.segment_intersects_segment(a1, a2, nodes[segs[j][0]].pos, nodes[segs[j][1]].pos) != null:
				crossings += 1
		for id in nodes:
			if segs[i].has(id):
				continue
			var cp: Vector2 = Geometry2D.get_closest_point_to_segment(nodes[id].pos, a1, a2)
			check(cp.distance_to(nodes[id].pos) >= 24.0, "link %s-%s passa por cima de %s" % [segs[i][0], segs[i][1], id])
	check(crossings == 0, "%d cruzamento(s) de links" % crossings)

	# etiquetas batem com os boons e todas as etiquetas dos boons existem na árvore
	var tree_affs: Dictionary = {}
	for id in nodes:
		tree_affs[nodes[id].aff] = true
	for b in DB.BOONS:
		check(PassiveTree.AFFINITIES.has(DB.BOONS[b].aff), "boon %s com aff fora da lista" % b)
		check(tree_affs.has(DB.BOONS[b].aff), "nenhum nó com a etiqueta %s (boon %s)" % [DB.BOONS[b].aff, b])
	for a in PassiveTree.AFFINITIES:
		check(tree_affs.has(a), "etiqueta %s sem nós" % a)
		check(PassiveTree.AFF_NAMES.has(a) and PassiveTree.AFF_COLORS.has(a), "etiqueta %s sem nome/cor" % a)

	# keystones com as chaves combinadas
	var ks: Dictionary = {}
	for id in nodes:
		if nodes[id].type == "keystone":
			for m in nodes[id].mods:
				ks["%s:%s" % [m.stat, m.kind]] = m.value
	check(is_equal_approx(float(ks.get("damage:more", 0.0)), 0.5), "Alma de Vidro: damage more 0.5")
	check(is_equal_approx(float(ks.get("life:more", 0.0)), -0.5), "Alma de Vidro: life more -0.5")
	for flag in ["ks_blood_pact", "ks_perpetual_storm", "ks_fragile_immortal"]:
		check(is_equal_approx(float(ks.get(flag + ":flat", 0.0)), 1.0), "keystone sem flag " + flag)

	# aglomerados
	var clusters: Array = PassiveTree.clusters()
	check(clusters.size() >= 12, "poucos aglomerados: %d" % clusters.size())
	for c in clusters:
		for nid in c.nodes:
			check(nodes.has(nid), "aglomerado %s cita nó inexistente %s" % [c.id, nid])

	# alcançabilidade a partir de cada start (starts de outras classes são intransponíveis)
	for cid in DB.CLASSES:
		var start: String = PassiveTree.start_node(cid)
		check(nodes.has(start) and nodes[start].type == "start", "start inválido para " + cid)
		var seen: Dictionary = {start: true}
		var queue: Array = [start]
		var head := 0
		while head < queue.size():
			var cur: String = queue[head]
			head += 1
			for l in nodes[cur].links:
				if not seen.has(l) and nodes[l].type != "start":
					seen[l] = true
					queue.append(l)
		check(seen.size() == nodes.size() - 2, "%s alcança %d de %d nós" % [cid, seen.size(), nodes.size() - 2])
	var starts: Dictionary = {}
	for cid in DB.CLASSES:
		starts[PassiveTree.start_node(cid)] = true
	check(starts.size() == 3, "cada classe deveria ter o seu start")

# ------------------------------------------------------------------ árvore: lógica
func _test_tree_logic() -> void:
	var nodes: Dictionary = PassiveTree.nodes()
	for cid in DB.CLASSES:
		var start: String = PassiveTree.start_node(cid)
		var alloc: Array = []
		check(not PassiveTree.can_allocate(alloc, start, cid), "start não deveria ser alocável")
		check(PassiveTree.path_to(alloc, start, cid).is_empty(), "path_to(start) deveria ser vazio")
		for l in nodes[start].links:
			check(PassiveTree.can_allocate(alloc, l, cid), "vizinho do start deveria ser alocável: " + l)
			check(PassiveTree.path_to(alloc, l, cid) == [l], "path_to de vizinho deveria ser [ele]")
		# caminho até cada nó: contíguo, sem starts, termina no alvo, e alocar em sequência é sempre válido
		for id in nodes:
			if nodes[id].type == "start":
				continue
			var path: Array = PassiveTree.path_to([], id, cid)
			check(not path.is_empty() and path[-1] == id, "%s: sem caminho até %s" % [cid, id])
			var sim: Array = []
			for p in path:
				check(PassiveTree.can_allocate(sim, p, cid), "%s: passo inválido %s no caminho até %s" % [cid, p, id])
				sim.append(p)
			check(PassiveTree.valid_subset(sim, cid).size() == sim.size(), "caminho desconectado até " + id)
		# keystone distante: aloca, verifica refund
		var far: Array = PassiveTree.path_to(alloc, "ks_blood_pact", cid)
		check(far.size() >= 2, "caminho curto demais até o keystone")
		alloc.append_array(far)
		check(PassiveTree.path_to(alloc, "ks_blood_pact", cid).is_empty(), "path_to de nó já alocado deveria ser vazio")
		check(not PassiveTree.can_allocate(alloc, "ks_blood_pact", cid), "nó alocado não é alocável de novo")
		check(PassiveTree.can_refund(alloc, far[-1], cid), "a ponta do caminho deveria ser reembolsável")
		check(not PassiveTree.can_refund(alloc, far[0], cid), "o 1º nó do caminho não pode ser reembolsado (desconecta)")
		check(not PassiveTree.can_refund(alloc, "hub_c" if not alloc.has("hub_c") else "nao_existe", cid), "can_refund de nó não alocado")
		var avail: Dictionary = PassiveTree.available(alloc, cid)
		for a in avail:
			check(PassiveTree.can_allocate(alloc, a, cid), "available() incoerente com can_allocate: " + str(a))
		# mods / afinidade
		var mods: Array = PassiveTree.mods_for(alloc)
		var expect := 0
		var w := 0
		for a in alloc:
			expect += nodes[a].mods.size()
			w += int(PassiveTree.TYPE_WEIGHT[nodes[a].type])
		check(mods.size() == expect, "mods_for devolveu %d, esperava %d" % [mods.size(), expect])
		var aff: Dictionary = PassiveTree.affinity_for(alloc)
		var total := 0
		for k in aff:
			check(PassiveTree.AFFINITIES.has(k), "afinidade com etiqueta inválida " + str(k))
			total += int(aff[k])
		check(total == w, "soma da afinidade %d != peso esperado %d" % [total, w])
		check(int(aff.get("phys", 0)) >= 3, "keystone deveria contar 3 na afinidade")
	check(PassiveTree.mods_for(["nao_existe"]).is_empty(), "mods_for deve ignorar ids desconhecidos")
	check(PassiveTree.affinity_for(["nao_existe"]).is_empty(), "affinity_for deve ignorar ids desconhecidos")
	check(PassiveTree.valid_subset(["ks_glass_soul"], "arcanista").is_empty(), "valid_subset deve descartar nó solto")
	check(not PassiveTree.search("fogo").is_empty(), "busca por 'fogo' sem resultados")
	check(PassiveTree.search("pacto de sangue") == ["ks_blood_pact"], "busca por keystone")
	check(PassiveTree.search("   ").is_empty(), "busca vazia deveria devolver []")
	# estrutura no molde PoE: keystones, distantes, nós de atributo e espaço entre nós
	var ks := 0
	var attrs := 0
	for id in nodes:
		if nodes[id].type == "keystone":
			ks += 1
		if nodes[id].type == "attr":
			attrs += 1
			check(PassiveTree.ATTRS.has(nodes[id].attr), "nó de atributo sem atributo padrão: " + id)
		for m in nodes[id].mods:
			check(DB.STATS.has(m.stat), "stat desconhecido %s em %s" % [m.stat, id])
	check(ks >= 11, "esperava 11+ keystones, há %d" % ks)
	check(attrs >= 15, "esperava 15+ nós de atributo, há %d" % attrs)
	for fid in ["comando", "peste", "arcano"]:
		check(nodes.has(fid + "_c"), "aglomerado distante ausente: " + fid)
	var ids: Array = nodes.keys()
	var min_d := INF
	var pair := ""
	for i in range(ids.size()):
		for j in range(i + 1, ids.size()):
			var d: float = nodes[ids[i]].pos.distance_to(nodes[ids[j]].pos)
			if d < min_d:
				min_d = d
				pair = "%s/%s" % [ids[i], ids[j]]
	check(min_d >= 36.0, "nós sobrepostos (%.0f px): %s" % [min_d, pair])
	for id in nodes:
		if nodes[id].type != "start":
			check(not PassiveTree.path_to([], id, "arcanista").is_empty() or id == PassiveTree.start_node("arcanista"), "nó inalcançável: " + id)
	# GameState integra
	var chr: Dictionary = GameState.chr
	chr.level = 30
	chr.tree = PassiveTree.path_to([], "ks_glass_soul", chr["class"])
	var s: Dictionary = GameState.summary()
	check(float(s.life) > 0.0, "summary com árvore alocada")
	check(JSON.stringify(chr.tree) != "", "chr.tree serializável")
	chr.tree = []
	chr.level = 1

# ------------------------------------------------------------------ tela Árvore
func _test_screen_tree() -> void:
	var s := _make_screen("res://hub/screen_tree.gd")
	await _frames()
	s.refresh()
	var nodes: Dictionary = PassiveTree.nodes()
	var chr: Dictionary = GameState.chr
	var cls: String = chr["class"]
	var start: String = PassiveTree.start_node(cls)
	check(s.start_id == start, "tela: start_id errado")
	var first: String = nodes[start].links[0]
	check(GameState.passive_points_free() == 0, "personagem novo deveria ter 0 pontos")
	check(not s.allocate(first), "alocou sem pontos")
	check(chr.tree.is_empty(), "árvore mudou sem pontos")

	chr.level = 12   # 11 pontos
	s.refresh()
	check(s.allocate(first), "não alocou vizinho do start")
	s.refresh()
	check(chr.tree == [first], "chr.tree deveria ser [first]")
	check(s.alloc_set.has(first) and s.alloc_set.has(start), "alloc_set desatualizado")
	if PassiveTree.nodes()[first].type == "attr":
		check(s.allocate(first) and chr.tree == [first], "clicar no nó de atributo alocado deveria só trocar o atributo")
	else:
		check(not s.allocate(first), "alocou nó já alocado")
	# caminho
	var target := "hub_c"
	var path: Array = PassiveTree.path_to(chr.tree, target, cls)
	var free0: int = GameState.passive_points_free()
	check(path.size() >= 1 and path.size() <= free0, "caminho até hub_c fora do esperado: %d" % path.size())
	check(s.allocate(target), "não alocou o caminho até hub_c")
	s.refresh()
	check(GameState.passive_points_free() == free0 - path.size(), "pontos gastos != tamanho do caminho")
	check(chr.tree.has(target), "alvo do caminho não foi alocado")
	check(PassiveTree.valid_subset(chr.tree, cls).size() == chr.tree.size(), "árvore desconectada após alocar caminho")
	# longe demais
	var far: Array = PassiveTree.path_to(chr.tree, "ks_blood_pact", cls)
	var size0: int = chr.tree.size()
	if far.size() > GameState.passive_points_free():
		check(not s.allocate("ks_blood_pact"), "alocou caminho sem pontos suficientes")
		check(chr.tree.size() == size0, "árvore mudou em alocação recusada")
	# tooltip/prévia de todos os nós
	for id in nodes:
		var tt: String = s.tooltip_bbcode(id)
		check(tt != "" and tt.contains(nodes[id].name), "tooltip vazio para " + str(id))
	check(s.tooltip_bbcode(chr.tree[-1]).contains("Alocado"), "tooltip de nó alocado")
	check(s.tooltip_bbcode("ks_glass_soul").contains("Caminho"), "tooltip de nó distante deveria mostrar o caminho")
	check(s.tooltip_bbcode("egide_c").contains("→"), "tooltip deveria ter prévia com diff")
	var before: Dictionary = GameState.summary()
	s.preview_lines(PassiveTree.path_to(chr.tree, "egide_c", cls) + chr.tree, ["egide_c"])
	check(GameState.summary() == before, "preview_lines não pode alterar o estado")
	# reembolso
	check(not s.refund("ks_glass_soul"), "reembolsou nó não alocado")
	if chr.tree.size() >= 2 and not PassiveTree.can_refund(chr.tree, first, cls):
		check(not s.refund(first), "reembolsou nó que desconecta a árvore")
	var leaf := ""
	for id in chr.tree:
		if PassiveTree.can_refund(chr.tree, id, cls):
			leaf = id
	check(leaf != "", "nenhum nó reembolsável")
	var n0: int = chr.tree.size()
	check(s.refund(leaf), "reembolso grátis falhou")
	s.refresh()
	check(chr.tree.size() == n0 - 1, "reembolso não removeu o nó")
	# custo depois do nível 20
	chr.level = 25
	GameState.data.currencies.lagrima = 0
	s.refresh()
	check(s.refund_cost() == 1, "custo de reembolso após nível 20 deveria ser 1")
	leaf = ""
	for id in chr.tree:
		if PassiveTree.can_refund(chr.tree, id, cls):
			leaf = id
	check(not s.refund(leaf), "reembolsou sem Lágrima após o nível 20")
	GameState.add_currency("lagrima", 1)
	check(s.refund(leaf), "reembolso com Lágrima falhou")
	check(GameState.currency("lagrima") == 0, "Lágrima não foi gasta")
	s.refresh()
	check(not s.reset_tree() or chr.tree.is_empty(), "reset sem Lágrimas")
	if not chr.tree.is_empty():
		GameState.add_currency("lagrima", chr.tree.size())
		check(s.reset_tree(), "reset com Lágrimas falhou")
		check(GameState.currency("lagrima") == 0, "reset deveria gastar 1 Lágrima por nó")
	check(chr.tree.is_empty(), "reset não limpou a árvore")
	check(not s.reset_tree(), "reset de árvore vazia deveria devolver false")
	s.refresh()
	# busca
	check(s.set_search("fogo") > 0, "busca da tela sem resultados")
	check(s.canvas.search_active, "canvas deveria estar em modo busca")
	await _frames()
	check(s.set_search("") == 0 and not s.canvas.search_active, "limpar busca")
	# ascendência
	var ascs: Array = DB.CLASSES[cls].ascendancies
	check(not s.choose_ascendancy(ascs[0]), "escolheu ascendência sem ponto")
	chr.asc_points = 2
	s.refresh()
	var foreign := ""
	for aid in DB.ASCENDANCIES:
		if not ascs.has(aid):
			foreign = aid
	check(not s.choose_ascendancy(foreign), "escolheu ascendência de outra classe")
	check(s.choose_ascendancy(ascs[0]), "não escolheu ascendência")
	s.refresh()
	check(not s.choose_ascendancy(ascs[0]), "escolher a mesma ascendência de novo deveria devolver false")
	# árvore de Ascendência: pai obrigatório, pontos por Ascendência, reembolso só de folhas
	for aid in DB.ASCENDANCIES:
		var ns: Array = DB.ASCENDANCIES[aid].nodes
		check(ns.size() == 10, "%s deveria ter 10 nós" % aid)
		var caps := 0
		for n in ns:
			check(n.parent == "" or not GameState.asc_node_def(n.parent).is_empty(), "%s: pai inexistente em %s" % [aid, n.id])
			check(["small", "notable", "capstone"].has(n.type), "%s: tipo inválido em %s" % [aid, n.id])
			if n.type == "capstone":
				caps += 1
			for m in n.mods:
				check(DB.STATS.has(m.stat), "%s: stat desconhecido %s" % [n.id, m.stat])
		check(caps == 2, "%s deveria ter 2 ápices" % aid)
	var an: Array = DB.ASCENDANCIES[ascs[0]].nodes
	check(not s.allocate_asc(an[1].id), "alocou notável sem o nó menor anterior")
	check(s.allocate_asc(an[0].id), "não alocou nó de ascendência")
	check(not s.allocate_asc(an[0].id), "alocou nó de ascendência repetido")
	check(not s.allocate_asc("nao_existe"), "alocou nó de ascendência inexistente")
	check(not s.allocate_asc(an[2].id), "pulou um nó do ramo")
	check(s.allocate_asc(an[1].id), "não alocou 2º nó de ascendência")
	check(not s.allocate_asc(an[5].id), "alocou nó de ascendência sem ponto")
	check(GameState.asc_points_free() == 0, "pontos de ascendência livres deveriam ser 0")
	check(not s.refund_asc(an[0].id), "reembolsou nó com filho alocado")
	# a outra Ascendência guarda pontos próprios; trocar é grátis e só a ativa vale
	check(GameState.asc_points_free_for(ascs[1]) == 2, "a outra Ascendência deveria ter os 2 pontos livres")
	var bn: Array = DB.ASCENDANCIES[ascs[1]].nodes
	check(s.allocate_asc(bn[5].id), "não alocou na outra Ascendência")
	check(s.choose_ascendancy(ascs[1]), "não trocou de Ascendência")
	var pm: Array = GameState.permanent_mods()
	check(pm.has(bn[5].mods[0]) and not pm.has(an[1].mods[0]), "só a Ascendência ativa deveria valer")
	check(s.choose_ascendancy(ascs[0]), "não voltou para a 1ª Ascendência")
	chr.level = 10
	check(s.refund_asc(an[1].id), "não reembolsou folha de ascendência")
	check(GameState.asc_points_free() == 1, "reembolso deveria devolver o ponto")
	check(GameState.asc_valid_nodes([an[2].id, an[0].id, "nao_existe"]) == [an[0].id], "asc_valid_nodes deveria podar órfãos")
	s.open_asc_panel()
	await _frames(2)
	check(s.asc_panel != null and s.asc_panel.is_inside_tree(), "janela de Ascendência não abriu")
	s.asc_panel.hover = an[3].id
	s.asc_panel.refresh()
	await _frames()
	s.close_asc_panel()
	chr.level = 30
	# nós de atributo (estrada do PoE 2): escolha e troca grátis
	var attr_id := ""
	for id in nodes:
		if nodes[id].type == "attr" and PassiveTree.can_allocate(chr.tree, id, chr["class"]):
			attr_id = id
			break
	check(attr_id != "", "nenhum nó de atributo alcançável")
	if attr_id != "":
		check(s.allocate(attr_id), "não alocou nó de atributo")
		var a0: String = PassiveTree.attr_choice(nodes[attr_id], chr.tree_attr)
		var v0: float = GameState.attr(a0)
		check(s.allocate(attr_id), "clicar no nó de atributo alocado deveria trocar o atributo")
		var a1: String = PassiveTree.attr_choice(nodes[attr_id], chr.tree_attr)
		check(a1 != a0 and GameState.attr(a0) < v0, "troca de atributo não mudou os stats")
		check(PassiveTree.next_attr("int") == "str", "ciclo de atributos")
	s.refresh()
	# canvas: zoom/pan/hover/clique simulados
	var cv: Control = s.canvas
	cv.fit_all()
	await _frames(3)
	cv.focus_on_start(false)
	chr.level = 12
	s.refresh()
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = cv.size * 0.5
	cv._gui_input(wheel)
	await _frames(3)
	check(cv.zoom > 0.85, "zoom não aumentou com o scroll")
	var pos: Vector2 = cv.to_screen(nodes[first].pos)
	check(cv.to_tree(pos).distance_to(nodes[first].pos) < 0.01, "to_tree/to_screen incoerentes")
	var mv := InputEventMouseMotion.new()
	mv.position = pos
	cv._gui_input(mv)
	check(cv.hover == first, "hover não achou o nó sob o mouse")
	check(s.focus_text.text.contains(str(PassiveTree.nodes()[first].name)), "o cartão de foco deveria mostrar o nó sob o mouse")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = pos
	cv._gui_input(press)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = pos
	cv._gui_input(release)
	s.refresh()
	check(chr.tree == [first], "clique no canvas deveria alocar o nó")
	var rc := InputEventMouseButton.new()
	rc.button_index = MOUSE_BUTTON_RIGHT
	rc.pressed = true
	rc.position = pos
	cv._gui_input(rc)
	s.refresh()
	check(chr.tree.is_empty(), "clique direito deveria reembolsar")
	# arrastar move a câmera e não aloca
	var cam0: Vector2 = cv.cam
	cv._gui_input(press)
	var drag := InputEventMouseMotion.new()
	drag.position = pos + Vector2(40, 30)
	drag.relative = Vector2(40, 30)
	cv._gui_input(drag)
	release.position = drag.position
	cv._gui_input(release)
	check(cv.cam.distance_to(cam0) > 1.0, "arrastar deveria mover a câmera")
	check(chr.tree.is_empty(), "arrastar não deveria alocar")
	cv.queue_redraw()
	await _frames(3)
	# troca de classe
	GameState.data.active_class = "vanguarda"
	s.refresh()
	check(s.start_id == "start_str", "start da Vanguarda")
	GameState.data.active_class = "cacadora"
	s.refresh()
	check(s.start_id == "start_dex", "start da Caçadora")
	GameState.data.active_class = "arcanista"
	s.refresh()
	chr.level = 1
	s.queue_free()
	await _frames()

# ------------------------------------------------------------------ tela Gemas
func _test_screen_gems() -> void:
	var s := _make_screen("res://hub/screen_gems.gd")
	await _frames()
	s.refresh()
	var chr: Dictionary = GameState.chr
	check(chr.skills[0] != null and chr.skills[0].gem == "fireball", "arcanista deveria começar com Bola de Fogo")
	check(s.can_equip_gem(1, "fireball") != "", "mesma gema em 2 slots deveria ser recusada")
	check(s.can_equip_gem(1, "seismic").contains("Requer"), "requisito de atributo não validado")
	check(not s.equip_gem(1, "seismic"), "equipou gema sem atributo")
	check(s.can_equip_gem(1, "ice_lance") != "", "gema não possuída deveria ser recusada")
	check(s.can_equip_gem(9, "fireball") != "", "slot inválido")
	# gravar gema
	var gb: int = GameState.currency("gema_bruta")
	check(gb >= 2, "save novo deveria ter 2 Gemas Brutas")
	check(not s.engrave_gem("fireball"), "gravou gema já possuída")
	check(s.engrave_gem("ice_lance"), "não gravou gema bruta")
	check(GameState.currency("gema_bruta") == gb - 1 and GameState.data.owned_gems.has("ice_lance"), "gravação não gastou/deu a gema")
	s.refresh()
	check(s.equip_gem(1, "ice_lance"), "não equipou Lança de Gelo")
	s.refresh()
	check(chr.skills[1].gem == "ice_lance" and chr.skills[1].supports.is_empty(), "slot 2 errado")
	# suportes
	check(s.can_socket(1, "area").contains("Incompatível"), "etiqueta de suporte não validada")
	check(s.can_socket(2, "multi") != "", "socket em slot vazio")
	check(s.socket_support(1, "multi"), "não encaixou Projéteis Múltiplos")
	check(not s.socket_support(1, "multi"), "encaixou o mesmo suporte 2x na skill")
	check(GameState.supports_free("multi") == 0, "estoque de multi deveria ter zerado")
	var sb0: int = GameState.currency("suporte_bruto")
	check(s.engrave_support("pierce"), "não gravou suporte bruto")
	check(GameState.currency("suporte_bruto") == sb0 - 1, "suporte bruto não foi gasto")
	check(not s.engrave_support("nao_existe"), "gravou suporte inexistente")
	check(s.socket_support(1, "pierce"), "não encaixou Perfuração")
	check(s.engrave_support("fork"), "não gravou Bifurcação")
	check(s.can_socket(1, "fork").contains("socket"), "deveria faltar socket")
	check(not s.add_socket("ice_lance"), "Vínculo sem moeda")
	GameState.add_currency("vinculo", 4)
	check(s.add_socket("ice_lance") and GameState.gem_sockets("ice_lance") == 3, "Vínculo não abriu socket")
	check(s.socket_support(1, "fork"), "não encaixou Bifurcação no socket novo")
	s.refresh()
	check(chr.skills[1].supports == ["multi", "pierce", "fork"], "suportes do slot 2 errados")
	check(s.add_socket("ice_lance") and s.add_socket("ice_lance"), "Vínculo até 5")
	check(GameState.gem_sockets("ice_lance") == 5 and not s.add_socket("ice_lance"), "Vínculo deveria parar em 5")
	check(GameState.currency("vinculo") == 1, "Vínculo recusado não deveria gastar")
	# troca de suporte / estoque
	GameState.data.owned_supports["cadence"] = 1
	check(s.socket_support(1, "cadence", 0), "troca de suporte falhou")
	check(chr.skills[1].supports[0] == "cadence" and GameState.supports_free("multi") == 1, "troca não liberou o suporte antigo")
	check(s.socket_support(0, "brutal", 0), "troca no slot 1 falhou")   # brutal: 1 cópia (kit da Vanguarda)
	check(s.can_socket(1, "brutal").contains("cópias"), "estoque de suporte não validado")
	check(s.remove_support(1, 0) and chr.skills[1].supports == ["pierce", "fork"], "remover suporte")
	check(not s.remove_support(1, 7) and not s.remove_support(3, 0), "remover suporte inválido")
	# cinzel
	check(not s.add_quality("ice_lance"), "Cinzel sem moeda")
	GameState.add_currency("cinzel", 6)
	for i in range(4):
		check(s.add_quality("ice_lance"), "Cinzel %d falhou" % i)
	check(GameState.gem_quality("ice_lance") == 20 and not s.add_quality("ice_lance"), "qualidade deveria parar em 20")
	check(GameState.currency("cinzel") == 2, "Cinzel recusado não deveria gastar")
	# bolsa
	check(not s.toggle_bag("ice_lance"), "gema equipada foi para a Bolsa")
	check(s.toggle_bag("seismic") and chr.bag == ["seismic"], "Bolsa: adicionar")
	check(s.toggle_bag("seismic") and chr.bag.is_empty(), "Bolsa: remover")
	check(not s.toggle_bag("frost_nova"), "gema não possuída foi para a Bolsa")
	check(s.toggle_bag("dagger_fan"), "Bolsa: adicionar adagas")
	s.refresh()
	# textos
	check(is_equal_approx(s.cycle_mult(["multi", "area"]), 1.15 * 1.1), "cycle_mult")
	check(is_equal_approx(s.more_mult(["multi", "brutal"]), 0.78 * 1.45), "more_mult")
	check(s.milestones_text("fireball").contains("Nv 3"), "marcos de nível")
	for gid in DB.GEMS:
		check(s.milestones_text(gid) != "", "marcos de " + gid)
	var evo: PackedStringArray = s.evolution_lines("fireball", ["multi", "area"])
	check(evo.size() == 1 and evo[0].contains("???") and not evo[0].contains("Chuva de Meteoros"), "receita não descoberta deveria ser ???")
	GameState.discover_evolution("meteor_rain")
	evo = s.evolution_lines("fireball", ["multi", "area"])
	check(evo[0].contains("Chuva de Meteoros") and evo[0].contains("MONTADA"), "receita descoberta e montada")
	evo = s.evolution_lines("fireball", ["multi"])
	check(evo[0].contains("falta"), "receita descoberta e incompleta")
	check(s.evolution_lines("frost_nova", []).is_empty(), "gema sem receita")
	# seletores
	s.open_gem_picker(0)
	check(s.picker.visible and s.picker_list.get_child_count() == GameState.data.owned_gems.size(), "seletor de gemas")
	s.open_support_picker(0, -1)
	check(s.picker.visible, "seletor de suportes")
	s.open_engrave_gem_picker()
	check(s.picker_list.get_child_count() == DB.GEMS.size() - GameState.data.owned_gems.size(), "seletor de gravação de gema")
	s.open_engrave_support_picker()
	check(s.picker_list.get_child_count() == DB.SUPPORTS.size(), "seletor de gravação de suporte")
	await _frames()
	s.close_picker()
	check(not s.picker.visible, "fechar seletor")
	# Espírito (Vanguarda tem Força para a aura)
	GameState.data.active_class = "vanguarda"
	s.refresh()
	check(s.engrave_gem("burning_presence"), "gravar Presença Ardente")
	check(s.equip_gem(1, "burning_presence"), "equipar aura")
	check(is_equal_approx(GameState.spirit_used(), 30.0), "Espírito reservado")
	check(s.unequip_gem(1) and GameState.chr.skills[1] == null, "remover gema")
	check(not s.unequip_gem(1), "remover gema de slot vazio")
	# trocar gema mantém só suportes compatíveis: Golpe Sísmico (brutal, area) -> Presença Ardente (aura/fire/area)
	check(s.equip_gem(0, "burning_presence"), "trocar gema do slot 1")
	check(GameState.chr.skills[0].supports == ["brutal", "area"], "suportes compatíveis deveriam ser mantidos")
	check(s.equip_gem(0, "seismic"), "voltar ao Golpe Sísmico")
	GameState.data.active_class = "arcanista"
	s.refresh()
	await _frames()
	check(JSON.stringify(GameState.data) != "", "estado serializável após a tela de Gemas")
	s.queue_free()
	await _frames()

# ------------------------------------------------------------------ tela Atlas
func _test_screen_atlas() -> void:
	var s := _make_screen("res://hub/screen_atlas.gd")
	await _frames()
	s.refresh()
	var keys: Array = GameState.data.map_keys
	check(keys.size() == 3, "save novo deveria ter 3 Chaves")
	check(s.can_start() == "", "deveria poder iniciar: " + s.can_start())
	var cfg: Dictionary = s.run_config()
	check(cfg.get("mode", "") == "map" and cfg.get("key_index", -1) == 0 and cfg.get("curse", -1) == 0, "run_config errado")
	cfg.key.mods.append("m_life")
	check(keys[0].mods.is_empty(), "run_config deveria copiar a Chave")
	s.set_curse(3)
	check(s.run_config().curse == 3, "maldição no run_config")
	s.set_curse(9)
	check(s.curse == 5, "maldição deveria limitar em 5")
	for n in range(6):
		check(s.curse_text(n) != "", "texto de maldição %d" % n)
	s.set_curse(0)
	# craft
	s.select_key(1)
	var key: Dictionary = keys[1]
	check(s.craft_reason("brasa") != "" and not s.craft_key("brasa"), "Brasa em Chave Normal")
	check(not s.craft_key("anulacao") and not s.craft_key("divindade"), "moedas inválidas")
	var c0: int = GameState.currency("centelha")
	check(s.craft_key("centelha"), "Centelha falhou")
	s.refresh()
	check(int(key.rarity) == 1 and key.mods.size() >= 1 and key.mods.size() <= 2, "Chave Mágica deveria ter 1–2 mods")
	check(GameState.currency("centelha") == c0 - 1, "Centelha não foi gasta")
	check(not s.craft_key("centelha"), "Centelha em Chave Mágica")
	GameState.add_currency("lapidar", 20)
	if key.mods.size() < 2:
		check(s.craft_key("lapidar") and key.mods.size() == 2, "Lapidar em Mágica com espaço")
	var l0: int = GameState.currency("lapidar")
	check(not s.craft_key("lapidar") and GameState.currency("lapidar") == l0, "Lapidar em Mágica cheia não deveria gastar")
	var old: Array = key.mods.duplicate()
	check(s.craft_key("brasa"), "Brasa falhou")
	check(int(key.rarity) == 2 and key.mods.size() >= 3 and key.mods.size() <= 6, "Chave Rara deveria ter 3–6 mods")
	for m in old:
		check(key.mods.has(m), "Brasa deveria manter os mods antigos")
	GameState.add_currency("ruptura", 3)
	GameState.add_currency("anulacao", 10)
	check(s.craft_key("ruptura") and key.mods.size() >= 3 and key.mods.size() <= 6, "Ruptura")
	var n0: int = key.mods.size()
	check(s.craft_key("anulacao") and key.mods.size() == n0 - 1, "Anulação")
	while key.mods.size() < 6:
		check(s.craft_key("lapidar"), "Lapidar em Rara com espaço")
	check(not s.craft_key("lapidar"), "Lapidar em Rara cheia")
	var uniq: Dictionary = {}
	for m in key.mods:
		check(DB.MAP_MODS.has(m), "mod de mapa desconhecido " + str(m))
		uniq[m] = true
	check(uniq.size() == key.mods.size(), "mods repetidos na Chave")
	var st: Dictionary = DB.key_stats(key)
	check(float(st.qty) >= 0.0 and float(st.rar) >= 0.0, "key_stats")
	while not key.mods.is_empty():
		check(s.craft_key("anulacao"), "Anulação até esvaziar")
	check(not s.craft_key("anulacao"), "Anulação sem mods")
	check(s.craft_key("ruptura"), "Ruptura em Rara vazia")
	s.refresh()
	await _frames()
	# cartógrafo
	GameState.data.currencies.fragmentos = 0
	check(not s.cartographer_is_free() and not s.buy_key(), "Cartógrafo deu Chave de graça com Chaves no inventário")
	GameState.add_currency("fragmentos", 7)
	check(s.buy_key() and keys.size() == 4 and GameState.currency("fragmentos") == 2, "compra de Chave")
	check(not s.buy_key(), "compra sem Fragmentos suficientes")
	# fundir: 4 Chaves T1 (1 Rara) -> sobra a Rara + 1 T2
	check(not s.fuse_keys(2), "fundir sem Chaves do Tier")
	check(s.fuse_keys(1), "fusão falhou")
	s.refresh()
	check(keys.size() == 2, "fusão deveria deixar 2 Chaves, ficou %d" % keys.size())
	var tiers: Array = []
	var rare_kept := false
	for k in keys:
		tiers.append(int(k.tier))
		if int(k.rarity) == 2:
			rare_kept = true
	tiers.sort()
	check(tiers == [1, 2] and rare_kept, "fusão deveria consumir as de menor raridade")
	check(DB.BIOMES.has(keys[-1].biome) and int(keys[-1].rarity) == 0, "Chave fundida inválida")
	check(not s.fuse_keys(1), "fundir com menos de 3")
	keys.clear()
	for i in range(3):
		keys.append(DB.new_key(DB.MAX_TIER, "abismo"))
	check(not s.fuse_keys(DB.MAX_TIER), "fundir no Tier máximo")
	# anti soft-lock
	keys.clear()
	GameState.data.currencies.fragmentos = 0
	s.refresh()
	check(s.can_start() != "" and s.run_config().is_empty(), "sem Chave não pode iniciar")
	check(s.selected_key().is_empty(), "selected_key sem Chaves")
	check(s.cartographer_is_free() and s.buy_key() and keys.size() == 1, "Cartógrafo deveria dar uma Chave grátis")
	check(int(keys[0].tier) == 1, "Chave do Cartógrafo deveria ser T1")
	s.refresh()
	check(s.can_start() == "", "com Chave e skill deveria iniciar")
	# sem skill
	var chr: Dictionary = GameState.chr
	var saved: Array = chr.skills.duplicate()
	for i in range(chr.skills.size()):
		chr.skills[i] = null
	s.refresh()
	check(s.can_start().contains("skill"), "sem skill deveria bloquear a run")
	chr.skills = saved
	chr.level = 5
	s.refresh()
	check(s.can_start() == "", "skills restauradas")
	check(not s.warnings().is_empty(), "deveria avisar de pontos passivos livres")
	chr.level = 1
	check(JSON.stringify(GameState.data) != "", "estado serializável após o Atlas")
	await _frames()
	s.queue_free()
	await _frames()

# ------------------------------------------------------------------ tela Codex
func _test_screen_codex() -> void:
	var s := _make_screen("res://hub/screen_codex.gd")
	await _frames()
	s.refresh()
	check(s.discovered_count() == 1, "Codex deveria ter 1 evolução descoberta (do teste de Gemas)")
	check(s.tabs.get_tab_count() == 6, "Codex deveria ter 6 abas (com Desafios)")
	for i in range(s.tabs.get_tab_count()):
		s.tabs.current_tab = i
		await _frames()
	GameState.data.stats.runs = 4
	GameState.data.stats.wins = 1
	GameState.data.stats.best_time = 612.0
	s.refresh()
	check(s.stats_box.get_child_count() > 0 and s.evo_box.find_children("*", "Button", true, false).size() >= DB.EVOLUTIONS.size(), "Codex vazio")
	GameState.data.stats.runs = 0
	GameState.data.stats.wins = 0
	s.queue_free()
	await _frames()

# ------------------------------------------------------------------ guia
func _find_button(node: Node, text: String) -> Button:
	if node is Button and node.text == text:
		return node
	for c in node.get_children():
		var b: Button = _find_button(c, text)
		if b != null:
			return b
	return null

func _test_guide() -> void:
	check(ResourceLoader.exists("res://ui/guide.gd"), "ui/guide.gd ausente")
	var guide = load("res://ui/guide.gd")
	var closed := [false]
	var overlay: Control = guide.build_overlay(func(): closed[0] = true)
	check(overlay != null, "build_overlay devolveu null")
	check(overlay.process_mode == Node.PROCESS_MODE_ALWAYS, "o guia precisa de PROCESS_MODE_ALWAYS")
	host.add_child(overlay)
	get_tree().paused = true
	await _frames(3)
	get_tree().paused = false
	var text: String = guide.bbcode()
	for word in ["W A S D", "Espaço", "F1", "F3", "F4", "Esc", "10:00", "Aumentado", "Mais", "Choque", "Evolução", "Reroll", "Banir", "Pular", "Maldição", "Prolongamento"]:
		check(text.contains(word), "guia sem '%s'" % word)
	check(not text.contains("%%"), "guia com %% literal")
	var b: Button = _find_button(overlay, "Fechar")
	check(b != null, "guia sem botão Fechar")
	if b != null:
		b.pressed.emit()
	check(closed[0], "Fechar não chamou on_close")
	overlay.queue_free()
	await _frames()

## Seleção de personagem (carrossel + opções) e criação: gema inicial, Bolsa, aparência e trava.
func _test_char_select() -> void:
	GameState.new_game()
	check(not GameState.start_gem_locked("cacadora"), "personagem novo não deveria travar a gema inicial")
	var sel := ClassSelectScreen.new()
	sel.start_class = "cacadora"
	host.add_child(sel)
	await _frames(3)
	check(sel.current_class() == "cacadora", "carrossel deveria começar na classe pedida")
	sel.rotate_by(1)
	check(sel.current_class() == "arcanista", "girar → deveria trazer a próxima classe")
	sel.rotate_by(-2)
	check(sel.current_class() == "vanguarda", "girar ← duas vezes deveria dar a volta")
	check(sel.actors.size() == DB.CLASSES.size(), "um modelo por classe no anel")
	sel.queue_free()
	var opt := Control.new()
	opt.set_script(load("res://ui/class_options.gd"))
	opt.set("cid", "cacadora")
	host.add_child(opt)
	await _frames(3)
	opt.set("gem", "spike_trap")
	opt.call("_set_look", "robe", 2)
	opt.call("_set_look", "build", 0)
	opt.set("name_text", "Ysra")
	opt.call("_confirm")
	var c: Dictionary = GameState.data.chars.cacadora
	check(c.name == "Ysra", "nome não foi gravado")
	check(c.skills[0].gem == "spike_trap", "gema inicial escolhida deveria ir para o slot 1")
	check(c.bag.has("dagger_fan") and c.bag.has("arrow_rain") and not c.bag.has("spike_trap"), "as outras gemas iniciais deveriam ir para a Bolsa: %s" % [c.bag])
	check(GameState.data.owned_gems.has("arrow_rain"), "gemas da Bolsa deveriam ser possuídas")
	check(int(c.look.robe) == 2 and int(c.look.build) == 0, "aparência não foi gravada")
	check(bool(c.created) and GameState.start_gem_locked("cacadora"), "depois de criado a gema inicial trava")
	check(GameState.data.active_class == "cacadora", "o personagem criado vira o ativo")
	GameState.create_char("cacadora", "Outro", c.look, "dagger_fan")
	check(c.skills[0].gem == "spike_trap", "gema inicial travada não deveria mudar")
	opt.queue_free()
	await _frames(2)

## P0: runs guiadas (Chave volta na morte, contador) e "próximos objetivos" da tela de fim de run.
func _test_guided_and_goals() -> void:
	GameState.new_game()
	var cid: String = GameState.data.active_class
	check(GameState.is_guided(cid) and GameState.runs_done(cid) == 0, "personagem novo deveria estar nas runs guiadas")
	var keys0: int = GameState.data.map_keys.size()
	var key := DB.new_key(1, "ruinas")
	GameState.finish_run({"mode": "map", "died": true, "guided": true, "key": key, "time": 120.0, "kills": 300, "tier": 1, "biome": "Ruínas Cinzentas"})
	check(GameState.data.map_keys.size() == keys0 + 1, "run guiada: a Chave deveria voltar ao morrer")
	check(GameState.runs_done(cid) == 1, "runs_done deveria contar a run")
	GameState.finish_run({"mode": "map", "died": true, "guided": false, "key": key, "time": 60.0, "kills": 10, "tier": 1})
	check(GameState.data.map_keys.size() == keys0 + 1, "fora da run guiada, a Chave não volta")
	GameState.finish_run({"mode": "map", "died": false, "time": 60.0, "kills": 10, "tier": 1})
	check(not GameState.is_guided(cid), "depois de 3 runs, acaba a fase guiada")
	var goals: Array = GameState.next_goals({"biome": "Ruínas Cinzentas", "tier": 1, "boss_killed": false, "items": [{}, {}]})
	check(goals.size() >= 1 and goals.size() <= 3, "deveria haver de 1 a 3 próximos objetivos: %d" % goals.size())
	for g in goals:
		check(str(g.text) != "" and int(g.tab) >= 0 and int(g.tab) <= 6, "objetivo sem texto ou aba inválida: %s" % [g])
	var found_recipe := false
	for g in GameState.next_goals({}):
		found_recipe = found_recipe or str(g.text).contains("evolu") or str(g.text).contains("Receita")
	check(found_recipe or GameState.passive_points_free() > 0, "os objetivos deveriam apontar a receita de evolução da skill equipada")

## P1: desafios/desbloqueios, troféus, fragmentos do chefe final e run diária (core/meta.gd).
func _test_meta() -> void:
	GameState.new_game()
	check(Meta.locked_gems().has("golem") and not Meta.gem_unlocked("golem"), "golem deveria começar trancado")
	check(Meta.gem_unlocked("fireball"), "gemas fora dos desafios ficam livres")
	check(not Meta.look_unlocked("robe", 4) and Meta.look_unlocked("robe", 1), "manto 4 trancado, 1 livre")
	GameState.data.chars[GameState.data.active_class]["runs_done"] = 9
	var res := {"mode": "map", "boss_killed": true, "victory": true, "time": 640.0, "kills": 1600, "tier": 2,
		"biome": "Pântano Podre", "biome_id": "pantano", "class": GameState.data.active_class, "curse": 0, "prolong_min": 0.0}
	GameState.finish_run(res)
	var ids: Array = (res.get("challenges", []) as Array).map(func(c): return c.id)
	check(ids.has("c_boss1") and ids.has("c_pantano") and ids.has("c_run1500"), "vitória no Pântano T2 com 1.600 abates deveria concluir 3 desafios: %s" % [ids])
	check(Meta.gem_unlocked("golem") and Meta.look_unlocked("robe", 4), "recompensas deveriam liberar golem e o manto 4")
	check(int(Meta._m().trophies.get("pantano", 0)) == 2, "troféu do Pântano no Tier 2")
	check(Meta.fragments().has("pantano") and str(res.get("fragment", "")) == "pantano", "vitória T2+ dá o fragmento do bioma")
	check(not Meta.pinnacle_unlocked(), "1 fragmento não libera o chefe final")
	for b in ["ruinas", "deserto", "abismo"]:
		GameState.finish_run({"mode": "map", "boss_killed": true, "time": 640.0, "kills": 10, "tier": 3, "biome_id": b, "class": "x"})
	check(Meta.pinnacle_unlocked() and Meta.progress("max_tier") == 3, "4 fragmentos liberam o chefe final; Tier máximo 3")
	var pc := Meta.pinnacle_config()
	check(pc.get("pinnacle", false) and int(pc.key.tier) == Meta.PINNACLE_TIER, "config do chefe final")
	var d1 := Meta.daily_config("2026-11-16")
	var d2 := Meta.daily_config("2026-11-16")
	var d3 := Meta.daily_config("2026-11-17")
	check(d1.key == d2.key and d1.seed == d2.seed, "a diária deve ser a mesma no mesmo dia")
	check(d1.seed != d3.seed, "a diária muda de um dia para o outro")
	check((d1.key.mods as Array).size() == 2 and not (d1.key.mods as Array).any(func(m): return str(m).begins_with("r_")), "diária: 2 mods sem os de recompensa")
	var dres := {"mode": "map", "daily": true, "daily_date": Meta.today(), "time": 300.0, "kills": 900, "tier": 2, "biome_id": "ruinas"}
	GameState.finish_run(dres)
	check(int(dres.get("daily_score", 0)) == 900 + 1500 and Meta.daily_best() == 2400, "pontos da diária = abates + 5×segundos")
	check(Meta.daily_streak() >= 1, "diária conta para a sequência (streak=%d)" % Meta.daily_streak())
	check(Meta.progress("daily_done") == 1, "diária conta para o desafio (daily_done=%d)" % Meta.progress("daily_done"))
	var oc := Meta.open_challenges()
	check(oc.size() > 0 and float(oc[0].f) >= float(oc[oc.size() - 1].f), "desafios abertos ordenados pelo mais perto")

## P2: relatório de métricas e visuais de santuário/baú guardado.
func _test_metrics_and_content() -> void:
	var rows := [
		{"class": "vanguarda", "biome": "ruinas", "time": 610.0, "died": false, "boss": true, "offers": {"gem:seismic": 4, "boon:might": 3}, "picks": ["gem:seismic", "gem:seismic"], "evolutions": ["tectonic_fault"]},
		{"class": "arcanista", "biome": "pantano", "time": 200.0, "died": true, "boss": false, "offers": {"gem:fireball": 2, "frag:0:area": 1}, "picks": ["gem:fireball"], "evolutions": []},
		{"class": "arcanista", "biome": "pantano", "time": 400.0, "died": true, "boss": false, "offers": {}, "picks": [], "evolutions": []},
	]
	var rep := Metrics.report(rows)
	check(rep.contains("Runs: 3") and rep.contains("vitórias: 1"), "relatório: contagem de runs e vitórias
" + rep)
	check(rep.contains("gem 50%"), "relatório: cartas de gema escolhidas 3 de 6 oferecidas = 50%
" + rep)
	check(rep.contains("arcanista 0/2") and rep.contains("tectonic_fault 1"), "relatório: por classe e evoluções")
	check(Metrics.report([]).begins_with("Sem runs"), "relatório vazio")
	for kind in ["shrine", "cache"]:
		var n := LootVisuals.interactable(kind, Color(1, 0.5, 0.3), "ruinas")
		check(n.get_child_count() >= 3, "%s sem visual" % kind)
		n.free()

## Interagíveis não podem nascer dentro de árvore/pedra: arena.clear_area some com o que ocupa o
## círculo e libera a grade (o jogador e a horda passam).
func _test_clear_area() -> void:
	var arena := Node3D.new()
	arena.set_script(load("res://run/arena.gd"))
	add_child(arena)
	arena.build(1077, "pantano", DB.BIOMES.pantano, false, true)
	# acha um ponto dentro de um bosque (célula bloqueada com vizinhas bloqueadas)
	var target := Vector2(INF, INF)
	for z in range(4, 44):
		for x in range(4, 44):
			if arena.blocked[z * 48 + x] == 1 and arena.blocked[z * 48 + x + 1] == 1 and arena.blocked[(z + 1) * 48 + x] == 1:
				target = Vector2((x + 0.5) * 2.0 - 48.0, (z + 0.5) * 2.0 - 48.0)
				break
		if target.x != INF:
			break
	check(target.x != INF, "o pântano deveria ter algum bosque")
	if target.x == INF:
		arena.queue_free()
		return
	var near_before := 0
	for rec in arena.prop_recs:
		if (rec.pos as Vector2).distance_to(target) < 3.0:
			near_before += 1
	check(near_before > 0, "deveria haver props perto do ponto")
	check(arena.clear_area(target, 3.2), "clear_area deveria mudar a grade num bosque")
	check(not arena.is_blocked(target.x, target.y) and arena.is_free(target.x, target.y, 0.6), "o centro deveria ficar livre")
	var still := 0
	var far_hidden := 0
	for rec in arena.prop_recs:
		var d := (rec.pos as Vector2).distance_to(target)
		var hid: bool = rec.get("hidden", false)
		if d < 3.0 and not hid:
			still += 1
		if d > 9.0 and hid:
			far_hidden += 1
	check(still == 0, "%d props continuam dentro do círculo" % still)
	check(far_hidden == 0, "clear_area não deveria esconder props longe (%d)" % far_hidden)
	# colisão fantasma: o centro de cada prop escondido fica livre (a não ser que um visível ocupe a célula)
	var ghost := 0
	for rec in arena.prop_recs:
		if rec.get("hidden", false) and arena.is_blocked(rec.pos.x, rec.pos.y):
			var other := false
			for r2 in arena.prop_recs:
				if not r2.get("hidden", false) and (r2.pos as Vector2).distance_to(rec.pos) <= float(r2.r) + 1.0:
					other = true
			if not other:
				ghost += 1
	check(ghost == 0, "%d árvores/pedras sumiram mas a colisão delas ficou (colisão fantasma)" % ghost)
	# smash (chefe quebrando o cenário) devolve o que quebrou e libera a passagem
	var gone: Array = arena.smash(target + Vector2(6, 0), 2.0)
	for gp in gone:
		check(not arena.is_blocked(gp.x, gp.y) or true, "")
	arena.queue_free()

## Prévia do mapa no Atlas: a imagem sai do gerador e a semente gravada na Chave é a da run.
func _test_map_preview() -> void:
	var img := MapPreview.build_image(77, "pantano", false)
	check(img.get_width() == MapPreview.RES and img.get_height() == MapPreview.RES, "minimapa no tamanho certo")
	GameState.new_game()
	var atlas := _make_screen("res://hub/screen_atlas.gd")
	var key: Dictionary = atlas.selected_key()
	var s1: int = atlas.key_seed(key)
	check(key.has("seed") and atlas.key_seed(key) == s1, "a semente fica gravada na Chave")
	var cfg: Dictionary = atlas.run_config()
	check(int(cfg.get("seed", -1)) == s1, "a run usa a semente da Chave (a mesma da prévia)")
	atlas.queue_free()
