extends Node
## Teste da ÁRVORE PASSIVA: funcionamento, balanceamento e "satisfação" (quanto cada ponto melhora a build).
## Rodar:  godot --headless --path . res://tests/test_passives.tscn  [-- --strict] [-- --verbose]
##
## Três camadas:
##  1. FUNCIONAMENTO (erros — reprovam o teste): estrutura do grafo, alocar/reembolsar/caminhos (com fuzz),
##     escolha de atributo, todo nó mexe nos stats, todo stat e keystone da árvore é lido pelo jogo.
##  2. BALANCEAMENTO (avisos; --strict reprova): valor de cada nó medido com o cálculo REAL de dano do jogo
##     (run/skills.gd → calc, com uma run falsa mínima) e a mesma mitigação do jogador (run/player.gd),
##     outliers por tipo, notável vs. pequeno, keystones (alguém quer? custa algo?), imposto de viagem,
##     equilíbrio entre as classes.
##  3. SATISFAÇÃO (métricas com metas de design → nota 0–100): curva de poder por ponto da build gulosa
##     de cada classe — primeiro notável cedo, sem "trechos mortos", ganho sentido a cada 10 níveis,
##     árvore que importa sem trivializar, escolhas reais a cada ponto e builds diferentes por objetivo.
##
## Poder = média geométrica de DPS relativo e Vida Efetiva relativa (as duas metades do jogo), medido
## contra o personagem sem árvore. Nunca grava no save (GameState.no_save).

const REF_HIT := 30.0            ## golpe de referência para a Armadura (dano de um inimigo no meio da run)
const GEM_LEVEL := 6             ## nível da gema de referência (meio da run)
const POINTS_MAX := 71           ## (60 − 1) níveis + 12 vitórias (GameState.passive_points_total)
const LOOKAHEAD := 4             ## caminho máximo considerado por passo da build gulosa

# metas de design (satisfação)
const T_FIRST_NOTABLE := 6       ## pontos até o primeiro notável
const T_DEAD_STREAK := 3         ## pontos seguidos com ganho < 0,5%
const T_PER10 := 0.08            ## ganho mínimo de poder a cada 10 pontos
const T_TOTAL_MIN := 1.8         ## poder com todos os pontos ÷ sem árvore
const T_TOTAL_MAX := 8.0
const T_CHOICES := 2.0           ## opções boas por ponto (média)
const T_DIVERSITY := 0.7         ## Jaccard máx. entre builds de objetivos diferentes (ofensiva × defensiva)
const T_TRAVEL := 0.45           ## fração máxima de pontos em nós de viagem (atributo) na build gulosa
const T_CLASS_SPREAD := 0.35     ## diferença máxima de ganho final entre classes

var errors: Array = []
var warnings: Array = []
var checks := 0
var verbose := false
var strict := false
var skills_node: Node3D
var fake: FakeRun
var nodes: Dictionary
var report: PackedStringArray = []
var scores: Dictionary = {}
## Ajustes usados por tools/build_list.gd (o teste em si não mexe): suportes, evolução, nível da gema e
## mods extras (únicos, Ascendência) somados à build.
var sup_override: Array = []
var evo_override := ""
var gem_level := GEM_LEVEL
var extra_mods: Array = []

class FakePlayer extends RefCounted:
	var moving := true

## O mínimo que run/skills.gd → calc() lê da run.
class FakeRun extends RefCounted:
	var sb: StatBlock
	var massacre_stacks := 0
	var dark_pact_t := 0.0
	var player := FakePlayer.new()
	var warcry_t := 0.0
	var warcry_more := 1.0
	var banner_inside := false
	var banner_more := 1.0
	var flamewall_t := 0.0
	var flamewall_added := 0.0

func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		errors.append(msg)

func warn(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		warnings.append(msg)

func line(s: String) -> void:
	report.append(s)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	verbose = args.has("--verbose")
	strict = args.has("--strict")
	GameState.no_save = true
	GameState.new_game()
	nodes = PassiveTree.nodes()
	fake = FakeRun.new()
	skills_node = load("res://run/skills.gd").new()
	skills_node.run = fake
	var t0 := Time.get_ticks_msec()

	_test_structure()
	_test_alloc_fuzz()
	_test_attr_choice()
	_test_stats_consumed()
	_test_nodes_change_stats()
	_test_node_values()
	_test_keystones()
	_test_progression()

	skills_node.free()
	print("\n".join(report))
	var sc := _satisfaction_score()
	print("NOTA DE SATISFAÇÃO DA ÁRVORE: %d/100" % sc)
	if not warnings.is_empty():
		print("AVISOS (%d):" % warnings.size())
		for w in warnings:
			print("  ~ ", w)
	var failed := not errors.is_empty() or (strict and not warnings.is_empty())
	if not failed:
		print("TEST PASSIVES OK (%d verificações, %d nós, %d avisos, %.1f s)" % [checks, nodes.size(), warnings.size(), (Time.get_ticks_msec() - t0) / 1000.0])
	else:
		print("TEST PASSIVES FALHOU: %d erro(s), %d aviso(s) em %d verificações" % [errors.size(), warnings.size(), checks])
		for e in errors:
			print("  - ", e)
	get_tree().quit(1 if failed else 0)

# ================================================================== modelo de poder
## StatBlock do personagem (classe + itens) com a árvore `alloc`, SEM atributos aplicados ainda.
func _base_sb(cid: String, alloc: Array, choices: Dictionary = {}) -> StatBlock:
	var sb := StatBlock.new()
	var cd: Dictionary = DB.CLASSES[cid]
	for a in cd.base:
		sb.add(a, "flat", float(cd.base[a]))
	sb.add_mods(cd.mods)
	sb.add_mods(PassiveTree.mods_for(alloc, choices))
	sb.add_mods(extra_mods)
	return sb

## Skill de referência: a gema `gem` (padrão: a inicial da classe, com os suportes iniciais).
func _skill_for(cid: String, gem: String = "") -> Dictionary:
	var cd: Dictionary = DB.CLASSES[cid]
	skills_node.slots.clear()
	var g := gem if gem != "" else str(cd.start_gem)
	var sups: Array = cd.start_supports if g == cd.start_gem else []
	if not sup_override.is_empty():
		sups = sup_override
	var s: Dictionary = skills_node.add_skill(g, sups, 5, 0)
	s.level = gem_level
	s.evolved = evo_override
	return s

## Skills que medem o valor dos nós: as 3 gemas iniciais de cada classe + uma de Caos e uma de Lacaios
## (na classe do atributo da gema) — assim aglomerados de Gelo, Raio, Caos e Lacaios também têm dono.
func ref_skills() -> Array:
	var out: Array = []
	for cid in DB.CLASSES:
		for gid in DB.CLASS_START_GEMS.get(cid, [DB.CLASSES[cid].start_gem]):
			out.append([cid, gid])
	var by_attr := {}
	for cid in DB.CLASSES:
		by_attr[DB.CLASSES[cid].attr] = cid
	for want in ["chaos", "minion"]:
		for gid in DB.GEMS:
			var g: Dictionary = DB.GEMS[gid]
			if float(g.get("dmg", 0.0)) <= 0.0:
				continue
			if (want == "chaos" and g.get("dtype", "") == "chaos") or (want == "minion" and (g.tags as Array).has("minion")):
				out.append([by_attr.get(g.attr, "arcanista"), gid])
				break
	return out

## DPS de referência: dano × acertos × crítico × cobertura ÷ recarga (calc() real do jogo).
func dps(sb: StatBlock, cid: String, gem: String = "") -> float:
	fake.sb = sb
	var s := _skill_for(cid, gem)
	var c: Dictionary = skills_node.calc(s)
	var crit_f := 1.0 + float(c.crit) * (float(c.critm) - 1.0)
	var cover := float(c.area) * (1.0 + 0.25 * (int(c.pierce) + int(c.chain) + int(c.fork)))
	return float(c.dmg) * int(c.count) * crit_f * cover / maxf(0.05, float(c.cd))

## Vida Efetiva contra uma mistura de golpes (metade físico, metade elemental), como em player.take_hit.
func ehp(sb: StatBlock) -> float:
	var life := maxf(1.0, sb.val("life", 100.0))
	var es := maxf(0.0, sb.val("es", 0.0))
	if sb.has_flag("ks_chaos_inoc"):
		es += life * 0.5          # como em player.apply_stats
		life = 1.0
	var armor := sb.val("armor", 0.0)
	var eva := minf(60.0, sb.val("evasion", 0.0))
	if sb.has_flag("ks_iron_reflexes"):
		armor += sb.val("evasion", 0.0) * 20.0
		eva = 0.0
	var ra := sb.f("res_all")
	var res := (minf(75.0, sb.f("res_fire") + ra) + minf(75.0, sb.f("res_cold") + ra) + minf(75.0, sb.f("res_lightning") + ra)) / 3.0
	var phys := 1.0 - armor / (armor + 10.0 * REF_HIT)
	var ele := 1.0 - res * 0.01
	var taken := (0.5 * phys + 0.5 * ele) * sb.m("damage_taken")
	if sb.has_flag("ks_fragile_immortal"):
		taken *= 1.15
	var sustain := 1.0 + clampf(sb.f("life_regen") * 0.02 + sb.f("life_regen_pct") * 0.05 + sb.f("life_leech") * 0.04, 0.0, 0.5)
	return (life + es) * sustain / maxf(0.02, taken * (1.0 - eva * 0.01))

## {dps, ehp} já com os atributos aplicados.
func measure(cid: String, alloc: Array, choices: Dictionary = {}, gem: String = "") -> Dictionary:
	var sb := _base_sb(cid, alloc, choices)
	GameState.apply_attributes(sb)
	return {"dps": dps(sb, cid, gem), "ehp": ehp(sb)}

## Poder relativo ao personagem sem árvore. w_off: peso da ofensa (0,5 = equilibrado).
func power(cid: String, alloc: Array, base: Dictionary, w_off: float = 0.5, choices: Dictionary = {}, gem: String = "") -> float:
	var m := measure(cid, alloc, choices, gem)
	var o := maxf(0.0001, m.dps / maxf(0.0001, base.dps))
	var d := maxf(0.0001, m.ehp / maxf(0.0001, base.ehp))
	return pow(o, w_off) * pow(d, 1.0 - w_off)

# ================================================================== 1. funcionamento
func _test_structure() -> void:
	var by_type := {}
	for id in nodes:
		var n: Dictionary = nodes[id]
		by_type[n.type] = int(by_type.get(n.type, 0)) + 1
		check(n.id == id, "%s: id interno diferente" % id)
		for l in n.links:
			check(nodes.has(l), "%s liga em nó inexistente %s" % [id, l])
			check(nodes.has(l) and (nodes[l].links as Array).has(id), "%s→%s sem a volta" % [id, l])
			check(l != id, "%s ligado a si mesmo" % id)
		if n.type != "start":
			check(not node_mods_of(id).is_empty(), "%s (%s) sem modificadores" % [id, n.type])
	line("ÁRVORE: %d nós — %s" % [nodes.size(), str(by_type)])
	# todo nó (exceto starts) alcançável de cada classe
	for cid in DB.CLASSES:
		var unreachable := 0
		for id in nodes:
			if nodes[id].type == "start":
				continue
			if PassiveTree.path_to([], id, cid).is_empty():
				unreachable += 1
		check(unreachable == 0, "%s: %d nós inalcançáveis" % [cid, unreachable])

func node_mods_of(id: String) -> Array:
	return PassiveTree.node_mods(nodes[id], {})

## Fuzz: sequências aleatórias de alocar/reembolsar mantendo as regras; o conjunto fica sempre conexo.
func _test_alloc_fuzz() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var bad := 0
	var ops := 0
	for cid in DB.CLASSES:
		var alloc: Array = []
		for step in 600:
			ops += 1
			if alloc.is_empty() or rng.randf() < 0.7:
				var av := PassiveTree.available(alloc, cid).keys()
				if av.is_empty():
					continue
				var id: String = av[rng.randi() % av.size()]
				if not PassiveTree.can_allocate(alloc, id, cid):
					bad += 1
					continue
				alloc.append(id)
			else:
				var id2: String = alloc[rng.randi() % alloc.size()]
				var ok := PassiveTree.can_refund(alloc, id2, cid)
				var rest := alloc.duplicate()
				rest.erase(id2)
				var still := PassiveTree.valid_subset(rest, cid).size() == rest.size()
				if ok != still:
					bad += 1
				if ok:
					alloc = rest
			if PassiveTree.valid_subset(alloc, cid).size() != alloc.size():
				bad += 1
				break
		# path_to: seguir o caminho sempre é válido e o tamanho é mínimo (BFS)
		for k in 40:
			var ids := nodes.keys()
			var target: String = ids[rng.randi() % ids.size()]
			var path := PassiveTree.path_to(alloc, target, cid)
			if path.is_empty():
				continue
			var sim := alloc.duplicate()
			for p in path:
				if not PassiveTree.can_allocate(sim, p, cid):
					bad += 1
					break
				sim.append(p)
			if path.size() > 1:
				# nenhum nó do caminho (menos o último) já dá acesso direto ao alvo por atalho
				var shorter := PassiveTree.path_to(alloc + [path[0]], target, cid)
				if shorter.size() != path.size() - 1:
					bad += 1
	check(bad == 0, "fuzz de alocar/reembolsar: %d inconsistência(s) em %d operações" % [bad, ops])
	line("FUNCIONAMENTO: %d operações aleatórias de alocar/reembolsar/caminho sem inconsistência" % ops if bad == 0 else "FUNCIONAMENTO: %d inconsistências" % bad)

## Escolha de atributo dos nós de viagem: muda o atributo certo e os efeitos derivados (Força → Vida…).
func _test_attr_choice() -> void:
	var attr_id := ""
	for id in nodes:
		if nodes[id].type == "attr":
			attr_id = id
			break
	check(attr_id != "", "nenhum nó de atributo")
	if attr_id == "":
		return
	var v: float = float(nodes[attr_id].attr_value)
	for a in PassiveTree.ATTRS:
		var sb0 := _base_sb("vanguarda", [])
		var sb1 := _base_sb("vanguarda", [attr_id], {attr_id: a})
		check(is_equal_approx(sb1.val(a) - sb0.val(a), v), "nó de atributo escolhido %s não deu +%d %s" % [a, int(v), a])
		for other in PassiveTree.ATTRS:
			if other != a:
				check(is_equal_approx(sb1.val(other), sb0.val(other)), "escolha %s mexeu em %s" % [a, other])
	var sbs := _base_sb("vanguarda", [attr_id], {attr_id: "str"})
	var sb0b := _base_sb("vanguarda", [])
	GameState.apply_attributes(sbs)
	GameState.apply_attributes(sb0b)
	check(sbs.val("life", 100.0) > sb0b.val("life", 100.0), "Força do nó de atributo não virou Vida")
	check(PassiveTree.next_attr("int") == "str", "ciclo de atributos quebrado")

## Todo stat e flag usado pela árvore precisa ser lido em algum lugar do jogo (senão o nó não faz nada).
func _test_stats_consumed() -> void:
	var src := ""
	for dir in ["res://run", "res://core", "res://items", "res://sim", "res://hub"]:
		src += _read_dir(dir)
	var stats := {}
	for id in nodes:
		for m in node_mods_of(id):
			stats[str(m.stat)] = true
	var dead: Array = []
	for st in stats:
		if not _consumed(st, src):
			dead.append(st)
	check(dead.is_empty(), "stats da árvore que o jogo nunca lê: %s" % ", ".join(dead))
	for ks in PassiveTree.KEYSTONES:
		for m in PassiveTree._parse_mods(ks.mods):
			if str(m.stat).begins_with("ks_"):
				check(src.count("\"%s\"" % m.stat) >= 1, "keystone %s: flag %s nunca é lida" % [ks.id, m.stat])
	line("FUNCIONAMENTO: %d stats diferentes na árvore, todos lidos pelo jogo" % stats.size() if dead.is_empty() else "FUNCIONAMENTO: stats mortos: %s" % str(dead))

func _consumed(st: String, src: String) -> bool:
	if src.find("\"%s\"" % st) >= 0:
		return true
	# nomes montados em tempo de execução: "damage_" + tipo/tag, "added_" + tipo, "gem_level_" + tag
	for pre in ["damage_", "added_", "gem_level_", "res_"]:
		if st.begins_with(pre) and src.find("\"%s\" +" % pre) >= 0:
			return true
	return false

func _read_dir(path: String) -> String:
	var out := ""
	var d := DirAccess.open(path)
	if d == null:
		return out
	for f in d.get_files():
		if f.ends_with(".gd") or f.ends_with(".cs"):
			out += FileAccess.get_file_as_string(path.path_join(f))
	for sub in d.get_directories():
		out += _read_dir(path.path_join(sub))
	return out

## Alocar qualquer nó muda o StatBlock (nenhum nó "decorativo").
func _test_nodes_change_stats() -> void:
	var noop: Array = []
	var base := _base_sb("arcanista", [])
	for id in nodes:
		if nodes[id].type == "start":
			continue
		var sb := _base_sb("arcanista", [id])
		var changed := false
		for m in node_mods_of(id):
			var st: String = m.stat
			if not is_equal_approx(sb.f(st), base.f(st)) or not is_equal_approx(sb.i(st), base.i(st)) or not is_equal_approx(sb.m(st), base.m(st)) or sb.has_flag(st) != base.has_flag(st):
				changed = true
		if not changed:
			noop.append(id)
	check(noop.is_empty(), "nós que não mudam nenhum stat: %s" % ", ".join(noop))

# ================================================================== 2. balanceamento
## Valor de cada nó = ganho de poder ao adicioná-lo a uma build de meio de jogo da classe que mais o
## aproveita (a melhor das 3). Compara por tipo e acha outliers.
var node_value := {}       ## id -> melhor ganho (fração)
var node_best_class := {}

func _test_node_values() -> void:
	var refs := ref_skills()
	var mids := {}
	for r in refs:
		# build de meio de jogo montada PARA esta skill e sem keystones (um keystone de conversão ou
		# "sem crítico" zeraria aglomerados inteiros e esconderia o valor deles)
		mids[r[0] + "|" + r[1]] = _greedy(r[0], 30, 0.5, r[1], true).alloc
	var rb: PackedStringArray = []
	for r in refs:
		rb.append("%s/%s" % [r[0].substr(0, 3), DB.GEMS[r[1]].name])
	line("BALANCEAMENTO — valor de cada nó = melhor ganho entre %d skills de referência: %s" % [refs.size(), ", ".join(rb)])
	var bases := {}
	for r in refs:
		bases[r[0] + "|" + r[1]] = measure(r[0], [], {}, r[1])
	for id in nodes:
		var n: Dictionary = nodes[id]
		if n.type == "start" or n.type == "attr":
			continue
		var best := -INF
		var bc := ""
		for r in refs:
			var cid: String = r[0]
			var alloc: Array = (mids[cid + "|" + r[1]] as Array).duplicate()
			alloc.erase(id)
			var b: Dictionary = bases[cid + "|" + r[1]]
			var p0 := power(cid, alloc, b, 0.5, {}, r[1])
			var p1 := power(cid, alloc + [id], b, 0.5, {}, r[1])
			var g := p1 / p0 - 1.0
			if g > best:
				best = g
				bc = "%s/%s" % [cid, DB.GEMS[r[1]].name]
		node_value[id] = best
		node_best_class[id] = bc
	var by_type := {"small": [], "notable": [], "keystone": []}
	for id in node_value:
		var t: String = nodes[id].type
		if by_type.has(t):
			by_type[t].append(node_value[id])
	var med := {}
	for t in by_type:
		var arr: Array = by_type[t]
		arr.sort()
		med[t] = arr[arr.size() / 2] if not arr.is_empty() else 0.0
	line("  ganho mediano de poder por nó: pequeno %+.1f%% · notável %+.1f%% · keystone %+.1f%%" % [
		med.small * 100.0, med.notable * 100.0, med.keystone * 100.0])
	var ratio: float = med.notable / maxf(0.0001, med.small)
	line("  notável ÷ pequeno = %.1f× (meta 2–5×: o notável é a recompensa do aglomerado)" % ratio)
	warn(ratio >= 2.0 and ratio <= 5.0, "notável vale %.1f× um pequeno (meta 2–5×)" % ratio)
	# outliers dentro do tipo (pequenos utilitários — frasco, movimento, coleta — não entram no poder)
	var strong: Array = []
	var weak: Array = []
	for id in node_value:
		var t: String = nodes[id].type
		if t == "keystone":
			continue
		var v: float = node_value[id]
		var m: float = med[t]
		if v > m * 3.0 and v > 0.02:
			strong.append("%s (%s, %+.1f%% p/ %s)" % [nodes[id].name, t, v * 100.0, node_best_class[id]])
		elif v < m * 0.15 and not _utility(id):
			weak.append("%s (%s, %+.1f%%)" % [nodes[id].name, t, v * 100.0])
	line("  fortes demais (>3× a mediana do tipo): %d · fracos demais (<15%%, sem ser utilitário): %d" % [strong.size(), weak.size()])
	if verbose or strong.size() <= 8:
		for s in strong:
			line("    ↑ " + s)
	if verbose or weak.size() <= 8:
		for s in weak:
			line("    ↓ " + s)
	warn(strong.size() <= maxi(2, int(node_value.size() * 0.04)), "%d nós fortes demais para o tipo" % strong.size())
	warn(weak.size() <= maxi(3, int(node_value.size() * 0.10)), "%d nós fracos demais sem ser utilitários" % weak.size())
	# aglomerados: ganho do aglomerado inteiro por ponto, para a classe que mais aproveita
	var cl_lines: PackedStringArray = []
	for c in PassiveTree.clusters():
		var ids: Array = c.get("nodes", [])
		if ids.is_empty():
			continue
		var tot := 0.0
		var cnt := 0
		for id in ids:
			if node_value.has(id):
				tot += maxf(0.0, node_value[id])
				cnt += 1
		if cnt > 0:
			cl_lines.append("%s %.1f%%/pt" % [c.get("name", c.get("id", "?")), tot / cnt * 100.0])
	if not cl_lines.is_empty():
		line("  aglomerados (ganho médio por ponto, melhor classe): " + " · ".join(cl_lines))

## Nós cujo valor não aparece no modelo de poder (qualidade de vida): não contam como "fracos".
func _utility(id: String) -> bool:
	for m in node_mods_of(id):
		var st: String = m.stat
		if st in ["move_speed", "pickup_radius", "flask_heal", "flask_charges", "xp_gain", "loot_quantity", "loot_rarity", "spirit",
				"minion_damage", "damage_minion", "minion_count", "proj_speed", "duration", "ailment_chance", "damage_dot", "damage_trap",
				"res_chaos", "dodge_cd", "cooldown", "str", "dex", "int"] or st.begins_with("gem_level_minion") or st.begins_with("damage_minion"):
			return true
	return false

## Keystones: alguém precisa querer (ganho > 0 para alguma classe) e a desvantagem precisa existir
## (para alguma classe o keystone PIORA, ou o ganho é bem menor que o melhor caso).
func _test_keystones() -> void:
	var refs := ref_skills()
	var builds := {}
	for r in refs:
		builds[r[0] + "|" + r[1]] = [_greedy(r[0], 30, 0.5, r[1], true).alloc, _greedy(r[0], POINTS_MAX, 0.5, r[1], true).alloc]
	line("KEYSTONES (melhor e pior ganho de poder entre as skills de referência, meio e fim de jogo):")
	for ks in PassiveTree.KEYSTONES:
		var id: String = ks.id
		if not nodes.has(id):
			check(false, "keystone %s não está na árvore" % id)
			continue
		var best := -INF
		var worst := INF
		var best_who := ""
		for r in refs:
			var cid: String = r[0]
			var b := measure(cid, [], {}, r[1])
			for bi in 2:
				var alloc: Array = (builds[cid + "|" + r[1]][bi] as Array).duplicate()
				alloc.erase(id)
				var g := power(cid, alloc + [id], b, 0.5, {}, r[1]) / power(cid, alloc, b, 0.5, {}, r[1]) - 1.0
				if g > best:
					best = g
					best_who = "%s/%s %s" % [cid.substr(0, 3), DB.GEMS[r[1]].name, "fim" if bi == 1 else "meio"]
				worst = minf(worst, g)
		var situational := _situational(id)
		line("  %-22s melhor %+.0f%% (%s) · pior %+.0f%%%s" % [ks.name, best * 100.0, best_who, worst * 100.0, "  (efeito situacional: fora do modelo)" if situational else ""])
		if situational:
			continue
		warn(best > 0.0, "keystone %s não melhora nenhuma build de referência (%+.0f%%)" % [ks.name, best * 100.0])
		warn(worst < best * 0.6 or worst < 0.0, "keystone %s sem custo real (todas as builds ganham ~igual, %+.0f%%..%+.0f%%)" % [ks.name, worst * 100.0, best * 100.0])
		warn(best < 0.6, "keystone %s forte demais (%+.0f%%)" % [ks.name, best * 100.0])

## Keystones cujo efeito depende de situação (primeiro golpe, frasco, esquiva, elemento cíclico…)
## e não aparece num número de DPS/Vida Efetiva parado.
func _situational(id: String) -> bool:
	return id in ["ks_fragile_immortal", "ks_oasis", "ks_unwavering", "ks_perpetual_storm", "ks_blood_pact", "ks_blackflame"]

# ================================================================== 3. satisfação
## Build gulosa: a cada passo, entre todos os alvos a até LOOKAHEAD nós, aloca o caminho com melhor
## ganho de poder POR PONTO (custo = tamanho do caminho). Devolve a curva ponto a ponto.
func _greedy(cid: String, points: int, w_off: float, gem: String = "", no_ks: bool = false) -> Dictionary:
	var base := measure(cid, [], {}, gem)
	var alloc: Array = []
	var curve: Array = [1.0]
	var choices_n: Array = []
	var first_notable := -1
	var travel := 0
	var cur := 1.0
	while alloc.size() < points:
		var best_eff := -INF
		var best_path: Array = []
		var effs: Array = []
		var seen := {}
		for id in nodes:
			if alloc.has(id) or nodes[id].type == "start" or (no_ks and nodes[id].type == "keystone"):
				continue
			var path := PassiveTree.path_to(alloc, id, cid)
			if no_ks and path.any(func(x): return nodes[x].type == "keystone"):
				continue
			if path.is_empty() or path.size() > LOOKAHEAD or path.size() > points - alloc.size():
				continue
			var p := power(cid, alloc + path, base, w_off, {}, gem)
			var eff := (p / cur - 1.0) / path.size()
			effs.append(eff)
			if eff > best_eff:
				best_eff = eff
				best_path = path
		if best_path.is_empty():
			break
		# escolhas reais: alvos com pelo menos 80% da eficiência do melhor
		var good := 0
		for e in effs:
			if best_eff > 0.0 and e >= best_eff * 0.8:
				good += 1
		choices_n.append(good)
		for p in best_path:
			alloc.append(p)
			if nodes[p].type == "attr":
				travel += 1
			var v := power(cid, alloc, base, w_off, {}, gem)
			curve.append(v)
			if first_notable < 0 and (nodes[p].type == "notable" or nodes[p].type == "keystone"):
				first_notable = alloc.size()
		cur = curve[curve.size() - 1]
	return {"alloc": alloc, "curve": curve, "choices": choices_n, "first_notable": first_notable, "travel": travel}

func _test_progression() -> void:
	line("SATISFAÇÃO — build gulosa de cada classe (%d pontos = nível 60 + 12 vitórias):" % POINTS_MAX)
	var finals := {}
	for cid in DB.CLASSES:
		var g := _greedy(cid, POINTS_MAX, 0.5)
		var curve: Array = g.curve
		var n := curve.size() - 1
		var final: float = curve[n]
		finals[cid] = final
		# trechos mortos: pontos seguidos com ganho < 0,5%
		var dead := 0
		var run := 0
		for i in range(1, curve.size()):
			if float(curve[i]) / float(curve[i - 1]) - 1.0 < 0.005:
				run += 1
				dead = maxi(dead, run)
			else:
				run = 0
		# ganho a cada 10 pontos
		var worst10 := INF
		var per10: PackedStringArray = []
		for i in range(10, n + 1, 10):
			var gi: float = float(curve[i]) / float(curve[i - 10]) - 1.0
			worst10 = minf(worst10, gi)
			per10.append("%+.0f%%" % (gi * 100.0))
		var ch: Array = g.choices
		var avg_ch := 0.0
		for c in ch:
			avg_ch += float(c)
		avg_ch /= maxf(1.0, ch.size())
		var travel_f: float = float(g.travel) / maxf(1.0, n)
		# diversidade: build ofensiva × defensiva com os mesmos pontos
		var off: Array = _greedy(cid, 40, 0.8).alloc
		var dfn: Array = _greedy(cid, 40, 0.2).alloc
		var jac := _jaccard(off, dfn)
		var m_end := measure(cid, g.alloc)
		var m0 := measure(cid, [])
		line("  %s: poder ×%.2f (DPS ×%.2f · Vida Efetiva ×%.2f) · 1º notável no ponto %d · maior trecho morto %d · a cada 10 pts %s" % [
			DB.CLASSES[cid].name, final, m_end.dps / m0.dps, m_end.ehp / m0.ehp, g.first_notable, dead, " ".join(per10)])
		line("    escolhas boas por ponto %.1f · viagem %.0f%% dos pontos · ofensiva×defensiva compartilham %.0f%% dos nós" % [
			avg_ch, travel_f * 100.0, jac * 100.0])
		_score(cid + "_first", g.first_notable > 0 and g.first_notable <= T_FIRST_NOTABLE)
		_score(cid + "_dead", dead <= T_DEAD_STREAK)
		_score(cid + "_per10", worst10 >= T_PER10)
		_score(cid + "_total", final >= T_TOTAL_MIN and final <= T_TOTAL_MAX)
		_score(cid + "_choices", avg_ch >= T_CHOICES)
		_score(cid + "_diversity", jac <= T_DIVERSITY)
		_score(cid + "_travel", travel_f <= T_TRAVEL)
		warn(g.first_notable > 0 and g.first_notable <= T_FIRST_NOTABLE, "%s: primeiro notável só no ponto %d (meta ≤ %d)" % [cid, g.first_notable, T_FIRST_NOTABLE])
		warn(dead <= T_DEAD_STREAK, "%s: %d pontos seguidos quase sem ganho (meta ≤ %d)" % [cid, dead, T_DEAD_STREAK])
		warn(worst10 >= T_PER10, "%s: um trecho de 10 pontos rende só %+.0f%% (meta ≥ %+.0f%%)" % [cid, worst10 * 100.0, T_PER10 * 100.0])
		warn(final >= T_TOTAL_MIN, "%s: árvore completa só dá ×%.2f de poder (meta ≥ ×%.1f)" % [cid, final, T_TOTAL_MIN])
		warn(final <= T_TOTAL_MAX, "%s: árvore completa dá ×%.2f (meta ≤ ×%.1f: trivializa)" % [cid, final, T_TOTAL_MAX])
		warn(avg_ch >= T_CHOICES, "%s: só %.1f escolha(s) boa(s) por ponto (meta ≥ %.1f)" % [cid, avg_ch, T_CHOICES])
		warn(jac <= T_DIVERSITY, "%s: builds ofensiva e defensiva quase iguais (%.0f%% em comum)" % [cid, jac * 100.0])
		warn(travel_f <= T_TRAVEL, "%s: %.0f%% dos pontos em viagem (meta ≤ %.0f%%)" % [cid, travel_f * 100.0, T_TRAVEL * 100.0])
		check(final > 1.0, "%s: a build gulosa não melhorou o personagem" % cid)
	# equilíbrio entre classes
	var lo := INF
	var hi := -INF
	for cid in finals:
		lo = minf(lo, finals[cid])
		hi = maxf(hi, finals[cid])
	var spread := hi / lo - 1.0
	line("  diferença de ganho final entre classes: %.0f%% (meta ≤ %.0f%%)" % [spread * 100.0, T_CLASS_SPREAD * 100.0])
	_score("class_spread", spread <= T_CLASS_SPREAD)
	warn(spread <= T_CLASS_SPREAD, "classes ganham de forma desigual com a árvore (%.0f%%)" % (spread * 100.0))

func _jaccard(a: Array, b: Array) -> float:
	var sa := {}
	for x in a:
		sa[x] = true
	var inter := 0
	var uni := sa.size()
	for x in b:
		if sa.has(x):
			inter += 1
		else:
			uni += 1
	return float(inter) / maxf(1.0, uni)

func _score(key: String, ok: bool) -> void:
	scores[key] = ok

func _satisfaction_score() -> int:
	if scores.is_empty():
		return 0
	var ok := 0
	for k in scores:
		if scores[k]:
			ok += 1
	return int(round(100.0 * ok / scores.size()))
