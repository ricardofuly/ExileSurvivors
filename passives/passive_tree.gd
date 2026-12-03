class_name PassiveTree
extends RefCounted
## Árvore passiva (GDD §8.3) — gerada de forma determinística e guardada em cache estático.
## Três regiões (Força 150°, Destreza 30°, Inteligência 270°) em volta de um núcleo, com aglomerados
## temáticos, pontes entre regiões e keystones — no molde das árvores do PoE 1 e 2:
##  • "estradas de atributo" (PoE 2): nós de viagem "attr" dão +Força, +Destreza OU +Inteligência, à escolha
##    do jogador (chr.tree_attr guarda a escolha; clicar no nó alocado troca, de graça);
##  • aglomerados com vários pequenos levando a notáveis, e keystones que mudam regras (Resolute Technique,
##    Iron Reflexes, Chaos Inoculation, Avatar of Fire, Unwavering Stance, Blackflame Covenant, Oasis…);
##  • um aglomerado "distante" no fim de cada região, ligado aos dois aglomerados externos.
##
## Nó: {"id", "pos": Vector2, "type": "start"|"small"|"notable"|"keystone", "name", "desc",
##      "mods": [mod], "links": [ids], "aff": etiqueta de Afinidade, "cluster": id do aglomerado ou ""}
## Os nós "start" nunca entram em chr.tree: o da classe conta como alocado para conectividade,
## os das outras classes são intransponíveis.

const _DBS := preload("res://core/db.gd")

const AFFINITIES := ["fire", "cold", "lightning", "chaos", "phys", "crit", "projectile", "area", "minion", "defense", "es", "mobility", "generic"]
const AFF_NAMES := {
	"fire": "Fogo", "cold": "Gelo", "lightning": "Raio", "chaos": "Caos", "phys": "Físico", "crit": "Crítico",
	"projectile": "Projétil", "area": "Área", "minion": "Lacaios", "defense": "Defesa",
	"es": "Escudo de Energia", "mobility": "Mobilidade", "generic": "Genérico",
}
const AFF_COLORS := {
	"fire": Color(1.0, 0.5, 0.18), "cold": Color(0.4, 0.85, 1.0), "lightning": Color(1.0, 0.9, 0.3), "chaos": Color(0.62, 0.88, 0.42),
	"phys": Color(0.86, 0.42, 0.36), "crit": Color(0.95, 0.4, 0.75), "projectile": Color(0.45, 0.85, 0.45),
	"area": Color(0.9, 0.68, 0.4), "minion": Color(0.68, 0.5, 0.95), "defense": Color(0.62, 0.7, 0.8),
	"es": Color(0.45, 0.6, 1.0), "mobility": Color(0.4, 0.9, 0.78), "generic": Color(0.82, 0.8, 0.72),
}
const TYPE_NAMES := {"start": "Início", "attr": "Atributo", "small": "Passiva", "notable": "Notável", "keystone": "Keystone"}
## Peso de cada tipo na Afinidade (e custo é sempre 1 ponto). Nós de atributo são só estrada.
const TYPE_WEIGHT := {"start": 0, "attr": 0, "small": 1, "notable": 2, "keystone": 3}
const ATTRS := ["str", "dex", "int"]
const START_BY_ATTR := {"str": "start_str", "dex": "start_dex", "int": "start_int"}

const RING_R := 62.0          # raio do anel de um aglomerado
const HUB_R := 110.0
const START_R := 240.0
const TRUNK_R := [330.0, 440.0, 550.0]
const INNER_R := 430.0        # aglomerados internos da região (ângulo ±33°)
const INNER_A := 33.0
const OUTER_R := 670.0        # aglomerados externos da região (ângulo ±13°)
const OUTER_A := 13.0
const BRIDGE_R := 580.0       # aglomerados de ponte (entre regiões)
const SPOKE_R := [210.0, 315.0, 420.0]
const KEYSTONE_DIST := 152.0  # distância do centro do aglomerado até o keystone
const FAR_R := 900.0          # aglomerado distante de cada região (no eixo dela)

## Aglomerados: 5 pequenos no anel + notável no fundo do anel (n1) + notável no centro (n2, atrás do n1).
## Notação de mods: "stat:kind:valor" separados por ";".
const CLUSTERS := {
	# ---- Força
	"baluarte": {"name": "Baluarte", "aff": "defense",
		"smalls": ["armor:flat:25", "res_all:flat:3", "life:flat:12", "armor:flat:25", "res_all:flat:3"],
		"n1": ["Pele de Ferro", "armor:flat:80;res_all:flat:6"],
		"n2": ["Bastião", "armor:inc:0.25;damage_taken:more:-0.04"]},
	"vigor": {"name": "Vigor", "aff": "defense",
		"smalls": ["life:flat:12", "life_regen:flat:0.5", "life:inc:0.04", "life:flat:12", "flask_heal:inc:0.1"],
		"n1": ["Coração de Touro", "life:flat:40;life:inc:0.06"],
		"n2": ["Sangue Fervente", "life_regen_pct:flat:0.8;flask_charges:flat:1"]},
	"brutalidade": {"name": "Brutalidade", "aff": "phys",
		"smalls": ["damage_phys:inc:0.08", "added_phys:flat:1", "damage_melee:inc:0.08", "damage_phys:inc:0.08", "str:flat:5"],
		"n1": ["Força Esmagadora", "damage_phys:inc:0.25;added_phys:flat:2"],
		"n2": ["Hemorragia", "damage_dot:inc:0.25;ailment_chance:inc:0.25"]},
	"abalo": {"name": "Abalo", "aff": "area",
		"smalls": ["area:inc:0.05", "damage_area:inc:0.08", "damage_melee:inc:0.08", "area:inc:0.05", "damage_area:inc:0.08"],
		"n1": ["Onda de Choque", "area:inc:0.15;damage_area:inc:0.15"],
		"n2": ["Mestre de Armas", "gem_level_melee:flat:1;damage_melee:inc:0.15"]},
	# ---- Destreza
	"vento": {"name": "Passo de Vento", "aff": "mobility",
		"smalls": ["move_speed:inc:0.02", "dodge_cd:inc:0.06", "magnet:inc:0.12", "move_speed:inc:0.02", "dex:flat:5"],
		"n1": ["Pés Ligeiros", "move_speed:inc:0.06;dodge_cd:inc:0.12"],
		"n2": ["Ímpeto", "move_speed:inc:0.04;cooldown:inc:0.06"]},
	"reflexos": {"name": "Reflexos", "aff": "defense",
		"smalls": ["evasion:flat:3", "res_all:flat:3", "life:flat:10", "evasion:flat:3", "res_all:flat:3"],
		"n1": ["Sombra Fugidia", "evasion:flat:8;move_speed:inc:0.03"],
		"n2": ["Instinto de Sobrevivência", "life:flat:30;res_all:flat:8"]},
	"letal": {"name": "Olho Letal", "aff": "crit",
		"smalls": ["crit_chance:flat:2;crit_chance:inc:0.15", "crit_mult:flat:20", "crit_chance:flat:2;crit_chance:inc:0.15", "crit_mult:flat:20", "crit_chance:flat:2;crit_chance:inc:0.15"],
		"n1": ["Golpe Preciso", "crit_chance:flat:4;crit_chance:inc:0.4;crit_mult:flat:15"],
		"n2": ["Assassinato", "crit_mult:flat:50;crit_chance:inc:0.25"]},
	"salva": {"name": "Salva", "aff": "projectile",
		"smalls": ["damage_projectile:inc:0.08", "proj_speed:inc:0.08", "damage_projectile:inc:0.08", "proj_speed:inc:0.08", "damage_projectile:inc:0.08"],
		"n1": ["Chuva de Aço", "damage_projectile:inc:0.25;proj_speed:inc:0.1"],
		"n2": ["Mão Extra", "proj_count:flat:1"]},
	# ---- Inteligência
	"egide": {"name": "Égide", "aff": "es",
		"smalls": ["es:flat:12", "es:inc:0.06", "int:flat:5", "es:flat:12", "es:inc:0.06"],
		"n1": ["Barreira Arcana", "es:flat:40;es:inc:0.1"],
		"n2": ["Mente sobre a Matéria", "es:inc:0.15;spirit:flat:20"]},
	"necro": {"name": "Necromancia", "aff": "minion",
		"smalls": ["damage_minion:inc:0.1", "damage_minion:inc:0.1", "duration:inc:0.06", "damage_minion:inc:0.1", "life:flat:10"],
		"n1": ["Senhor dos Mortos", "damage_minion:inc:0.3;minion_count:flat:1"],
		"n2": ["Horda Inquieta", "minion_count:flat:1;gem_level_minion:flat:1"]},
	"geada": {"name": "Geada", "aff": "cold",
		"smalls": ["damage_cold:inc:0.08", "added_cold:flat:1", "damage_cold:inc:0.08", "ailment_chance:inc:0.1", "damage_cold:inc:0.08"],
		"n1": ["Coração de Inverno", "damage_cold:inc:0.25;added_cold:flat:2"],
		"n2": ["Zero Absoluto", "gem_level_cold:flat:1;ailment_chance:inc:0.2"]},
	"tormenta": {"name": "Tormenta", "aff": "lightning",
		"smalls": ["damage_lightning:inc:0.08", "added_lightning:flat:1", "damage_lightning:inc:0.08", "ailment_chance:inc:0.1", "damage_lightning:inc:0.08"],
		"n1": ["Alta Voltagem", "damage_lightning:inc:0.25;added_lightning:flat:2"],
		"n2": ["Para-raios", "gem_level_lightning:flat:1;cooldown:inc:0.05"]},
	# ---- Pontes
	"chamas": {"name": "Chamas", "aff": "fire",
		"smalls": ["damage_fire:inc:0.08", "added_fire:flat:1", "damage_fire:inc:0.08", "ailment_chance:inc:0.1", "damage_fire:inc:0.08"],
		"n1": ["Fornalha", "damage_fire:inc:0.25;added_fire:flat:2"],
		"n2": ["Combustão", "gem_level_fire:flat:1;damage_dot:inc:0.15"]},
	"maestria": {"name": "Maestria", "aff": "generic",
		"smalls": ["damage:inc:0.05", "cooldown:inc:0.03", "damage_elemental:inc:0.06", "duration:inc:0.06", "damage:inc:0.05"],
		"n1": ["Fluxo Arcano", "cooldown:inc:0.08;damage:inc:0.1"],
		"n2": ["Reserva Espiritual", "spirit:flat:30;xp_gain:inc:0.06"]},
	"engenhos": {"name": "Engenhos", "aff": "area",
		"smalls": ["damage_trap:inc:0.1", "duration:inc:0.06", "damage_trap:inc:0.1", "area:inc:0.05", "damage_trap:inc:0.1"],
		"n1": ["Engenheiro de Cerco", "damage_trap:inc:0.3;duration:inc:0.1"],
		"n2": ["Campo de Morte", "area:inc:0.1;damage_dot:inc:0.2"]},
	# ---- Distantes (fim de cada região)
	"comando": {"name": "Comando", "aff": "area",
		"smalls": ["duration:inc:0.06", "area:inc:0.04", "damage:inc:0.05", "life:flat:10", "duration:inc:0.06"],
		"n1": ["Grito Ensurdecedor", "duration:inc:0.2;area:inc:0.1"],
		"n2": ["Presença de Comandante", "damage:inc:0.15;spirit:flat:20"]},
	"peste": {"name": "Peste", "aff": "chaos",
		"smalls": ["damage_chaos:inc:0.08", "added_chaos:flat:1", "damage_dot:inc:0.06", "res_chaos:flat:6", "damage_chaos:inc:0.08"],
		"n1": ["Toxina Virulenta", "damage_chaos:inc:0.25;added_chaos:flat:2"],
		"n2": ["Contágio Lento", "damage_dot:inc:0.2;duration:inc:0.1"]},
	"arcano": {"name": "Saber Arcano", "aff": "generic",
		"smalls": ["cooldown:inc:0.03", "damage_elemental:inc:0.06", "es:flat:10", "cooldown:inc:0.03", "int:flat:5"],
		"n1": ["Conjuração Fluida", "cooldown:inc:0.08;damage_elemental:inc:0.1"],
		"n2": ["Mestre das Gemas", "gem_level:flat:1"]},
}

## Regiões: inner[0] fica em (ângulo − 33°), inner[1] em (ângulo + 33°); outer idem com ±13°.
const REGIONS := [
	{"attr": "str", "angle": 150.0, "label": "FORÇA", "inner": ["baluarte", "vigor"], "outer": ["brutalidade", "abalo"], "far": "comando",
		"trunk": ["attr", "life:flat:12", "attr"]},
	{"attr": "dex", "angle": 30.0, "label": "DESTREZA", "inner": ["vento", "reflexos"], "outer": ["letal", "salva"], "far": "peste",
		"trunk": ["attr", "evasion:flat:3", "attr"]},
	{"attr": "int", "angle": 270.0, "label": "INTELIGÊNCIA", "inner": ["egide", "necro"], "outer": ["geada", "tormenta"], "far": "arcano",
		"trunk": ["attr", "es:flat:12", "attr"]},
]
## Pontes: aglomerado entre duas regiões, ligado ao núcleo por um raio de 3 nós e aos aglomerados internos vizinhos.
const BRIDGES := [
	{"angle": 210.0, "cluster": "chamas", "attrs": ["str", "int"], "neighbors": ["vigor", "egide"]},
	{"angle": 330.0, "cluster": "maestria", "attrs": ["int", "dex"], "neighbors": ["necro", "vento"]},
	{"angle": 90.0, "cluster": "engenhos", "attrs": ["dex", "str"], "neighbors": ["reflexos", "baluarte"]},
]
const KEYSTONES := [
	{"id": "ks_blood_pact", "name": "Pacto de Sangue", "cluster": "brutalidade", "aff": "phys",
		"mods": "ks_blood_pact:flat:1",
		"desc": "Você não regenera Vida. Em troca, 1,5% de todo dano causado vira Vida (sanguessuga)."},
	{"id": "ks_glass_soul", "name": "Alma de Vidro", "cluster": "letal", "aff": "generic",
		"mods": "damage:more:0.5;life:more:-0.5",
		"desc": "50% Mais Dano. 50% Menos Vida máxima."},
	{"id": "ks_perpetual_storm", "name": "Tempestade Perpétua", "cluster": "tormenta", "aff": "lightning",
		"mods": "ks_perpetual_storm:flat:1",
		"desc": "Suas skills trocam de elemento ciclicamente (Fogo → Gelo → Raio). 25% Mais Dano Elemental."},
	{"id": "ks_fragile_immortal", "name": "Imortal Frágil", "cluster": "engenhos", "aff": "defense",
		"mods": "ks_fragile_immortal:flat:1",
		"desc": "O primeiro dano de cada run é negado. Depois disso, você recebe 15% Mais dano."},
	# inspiradas em keystones do PoE 1/2, adaptadas para skills automáticas
	{"id": "ks_resolute", "name": "Técnica Resoluta", "cluster": "abalo", "aff": "phys",
		"mods": "ks_resolute:flat:1",
		"desc": "Você nunca causa Golpes Críticos. Suas skills causam 30% Mais Dano."},
	{"id": "ks_iron_reflexes", "name": "Reflexos de Ferro", "cluster": "salva", "aff": "defense",
		"mods": "ks_iron_reflexes:flat:1;armor:inc:0.2",
		"desc": "Toda a sua Esquiva vira Armadura (cada 1% de Esquiva vira 20 de Armadura). Você não esquiva golpes. +20% Armadura."},
	{"id": "ks_chaos_inoc", "name": "Inoculação do Caos", "cluster": "geada", "aff": "es",
		"mods": "ks_chaos_inoc:flat:1;es:more:0.3",
		"desc": "Sua Vida máxima é 1; metade dela vira Escudo de Energia. Você é imune a dano de Caos. 30% Mais Escudo de Energia. (Frascos de vida e regeneração de Vida deixam de ajudar.)"},
	{"id": "ks_avatar_fire", "name": "Avatar do Fogo", "cluster": "chamas", "aff": "fire",
		"mods": "ks_avatar_fire:flat:1",
		"desc": "Todo dano que não é de Caos vira Fogo. 20% Mais Dano de Fogo."},
	{"id": "ks_unwavering", "name": "Postura Inabalável", "cluster": "comando", "aff": "defense",
		"mods": "ks_unwavering:flat:1;damage_taken:more:-0.25",
		"desc": "Você não pode usar a esquiva. 25% Menos dano recebido."},
	{"id": "ks_blackflame", "name": "Pacto da Chama Negra", "cluster": "peste", "aff": "chaos",
		"mods": "ks_blackflame:flat:1",
		"desc": "Dano de Fogo das suas skills vira Caos. Suas skills de Caos causam 20% Mais Dano."},
	{"id": "ks_oasis", "name": "Oásis", "cluster": "maestria", "aff": "generic",
		"mods": "ks_oasis:flat:1;flask_heal:inc:0.5;flask_charges:flat:1",
		"desc": "Você não pode usar o frasco utilitário. Frascos de vida curam 50% a mais e têm +1 carga."},
]

static var _nodes: Dictionary = {}
static var _clusters: Array = []

# ================================================================== API pública
## Todos os nós: id -> nó. Gerado uma única vez (determinístico).
static func nodes() -> Dictionary:
	if _nodes.is_empty():
		_build()
	return _nodes

## Aglomerados para rótulos/estatísticas: [{"id", "name", "aff", "pos": Vector2, "nodes": [ids]}]
static func clusters() -> Array:
	nodes()
	return _clusters

## Rótulos das regiões: [{"attr", "label", "pos": Vector2}]
static func regions() -> Array:
	var out: Array = []
	for r in REGIONS:
		out.append({"attr": r.attr, "label": r.label, "pos": _pol(START_R, r.angle)})
	return out

static func start_node(class_id: String) -> String:
	var cd: Dictionary = _DBS.CLASSES.get(class_id, {})
	return START_BY_ATTR.get(cd.get("attr", "int"), "start_int")

## Modificadores de todos os nós alocados (ids desconhecidos são ignorados).
## choices: {id de nó "attr": "str"|"dex"|"int"}; sem escolha vale o atributo padrão do nó.
static func mods_for(allocated: Array, choices: Dictionary = {}) -> Array:
	var all: Dictionary = nodes()
	var out: Array = []
	for id in allocated:
		if all.has(id):
			out.append_array(node_mods(all[id], choices))
	return out

## Mods efetivos de um nó (nós de atributo dependem da escolha do jogador).
static func node_mods(n: Dictionary, choices: Dictionary = {}) -> Array:
	if n.type != "attr":
		return n.mods
	var a: String = attr_choice(n, choices)
	return [{"stat": a, "kind": "flat", "value": float(n.attr_value)}]

static func attr_choice(n: Dictionary, choices: Dictionary) -> String:
	var a: String = str(choices.get(n.id, n.get("attr", "str")))
	return a if ATTRS.has(a) else str(n.get("attr", "str"))

## Próximo atributo no ciclo Força → Destreza → Inteligência.
static func next_attr(a: String) -> String:
	return ATTRS[(ATTRS.find(a) + 1) % ATTRS.size()]

## Afinidade (GDD §8.3): {etiqueta: peso}; pequeno conta 1, notável 2, keystone 3.
static func affinity_for(allocated: Array) -> Dictionary:
	var all: Dictionary = nodes()
	var out: Dictionary = {}
	for id in allocated:
		if not all.has(id):
			continue
		var n: Dictionary = all[id]
		var w: int = TYPE_WEIGHT.get(n.type, 1)
		if w > 0:
			out[n.aff] = int(out.get(n.aff, 0)) + w
	return out

## Pode alocar: nó existe, não é start, não está alocado e é vizinho de um alocado ou do start da classe.
static func can_allocate(allocated: Array, id: String, class_id: String) -> bool:
	var all: Dictionary = nodes()
	if not all.has(id) or allocated.has(id):
		return false
	var n: Dictionary = all[id]
	if n.type == "start":
		return false
	var start: String = start_node(class_id)
	for l in n.links:
		if l == start or allocated.has(l):
			return true
	return false

## Pode reembolsar: está alocado e a remoção não desconecta nenhum outro nó alocado do start.
static func can_refund(allocated: Array, id: String, class_id: String) -> bool:
	if not allocated.has(id):
		return false
	var rest: Array = allocated.duplicate()
	rest.erase(id)
	return valid_subset(rest, class_id).size() == rest.size()

## Caminho mais curto de nós AINDA NÃO alocados até `id` (inclusive), na ordem em que devem ser alocados.
## Vazio se `id` já está alocado, é start, não existe ou é inalcançável.
static func path_to(allocated: Array, id: String, class_id: String) -> Array:
	var all: Dictionary = nodes()
	if not all.has(id) or allocated.has(id) or all[id].type == "start":
		return []
	var start: String = start_node(class_id)
	var prev: Dictionary = {}       # id -> id anterior ("" para as fontes)
	var queue: Array = [start]
	prev[start] = ""
	for a in allocated:
		if all.has(a) and not prev.has(a):
			prev[a] = ""
			queue.append(a)
	var head := 0
	var found := false
	while head < queue.size() and not found:
		var cur: String = queue[head]
		head += 1
		for l in all[cur].links:
			if prev.has(l) or all[l].type == "start":
				continue
			prev[l] = cur
			if l == id:
				found = true
				break
			queue.append(l)
	if not found:
		return []
	var path: Array = []
	var at: String = id
	while at != "" and prev[at] != "":
		path.push_front(at)
		at = prev[at]
	return path

## Subconjunto de `allocated` que é válido e conectado ao start da classe (preserva a ordem).
static func valid_subset(allocated: Array, class_id: String) -> Array:
	var all: Dictionary = nodes()
	var aset: Dictionary = {}
	for a in allocated:
		if all.has(a) and all[a].type != "start":
			aset[a] = true
	var start: String = start_node(class_id)
	var seen: Dictionary = {start: true}
	var queue: Array = [start]
	var head := 0
	while head < queue.size():
		var cur: String = queue[head]
		head += 1
		for l in all[cur].links:
			if aset.has(l) and not seen.has(l):
				seen[l] = true
				queue.append(l)
	var out: Array = []
	for a in allocated:
		if seen.has(a) and not out.has(a):
			out.append(a)
	return out

## Nós alocáveis agora: {id: true}.
static func available(allocated: Array, class_id: String) -> Dictionary:
	var all: Dictionary = nodes()
	var out: Dictionary = {}
	var sources: Array = allocated.duplicate()
	sources.append(start_node(class_id))
	for s in sources:
		if not all.has(s):
			continue
		for l in all[s].links:
			if not allocated.has(l) and all[l].type != "start":
				out[l] = true
	return out

## Busca por texto (nome, descrição, etiqueta de Afinidade, tipo). Devolve ids.
static func search(text: String) -> Array:
	var q: String = text.strip_edges().to_lower()
	var out: Array = []
	if q == "":
		return out
	var all: Dictionary = nodes()
	for id in all:
		var n: Dictionary = all[id]
		if n.type == "start":
			continue
		var hay: String = "%s %s %s %s" % [n.name, n.desc, AFF_NAMES.get(n.aff, ""), TYPE_NAMES.get(n.type, "")]
		if hay.to_lower().contains(q):
			out.append(id)
	return out

# ================================================================== geração
static func _pol(r: float, deg: float) -> Vector2:
	var a: float = deg_to_rad(deg)
	return Vector2(snappedf(cos(a) * r, 0.1), snappedf(sin(a) * r, 0.1))

static func _parse_mods(spec: String) -> Array:
	var out: Array = []
	for part in spec.split(";", false):
		var bits: PackedStringArray = part.split(":")
		out.append({"stat": bits[0], "kind": bits[1], "value": float(bits[2])})
	return out

static func _mods_desc(mods: Array) -> String:
	var parts: PackedStringArray = []
	for m in mods:
		parts.append(_DBS.mod_text(m))
	return ", ".join(parts)

static func _add(id: String, pos: Vector2, type: String, node_name: String, mods: Array, aff: String, desc: String = "", cluster: String = "") -> void:
	assert(not _nodes.has(id), "PassiveTree: id duplicado " + id)
	var nm: String = node_name
	if nm == "" and not mods.is_empty():
		nm = _DBS.STATS.get(mods[0].stat, {"name": mods[0].stat}).name
	_nodes[id] = {
		"id": id, "pos": Vector2(snappedf(pos.x, 0.1), snappedf(pos.y, 0.1)), "type": type, "name": nm,
		"desc": desc if desc != "" else _mods_desc(mods), "mods": mods, "links": [], "aff": aff, "cluster": cluster,
	}

static func _small(id: String, pos: Vector2, spec: String, aff: String, cluster: String = "") -> void:
	_add(id, pos, "small", "", _parse_mods(spec), aff, "", cluster)

## Nó de atributo (estrada): +valor no atributo escolhido; `attr` é o padrão antes de o jogador escolher.
static func _attr(id: String, pos: Vector2, attr: String, value: int) -> void:
	_add(id, pos, "attr", "Atributo", [{"stat": attr, "kind": "flat", "value": float(value)}], "generic",
		"+%d em Força, Destreza ou Inteligência, à sua escolha." % value)
	_nodes[id]["attr"] = attr
	_nodes[id]["attr_value"] = value

static func _link(a: String, b: String) -> void:
	if a == b:
		return
	if not _nodes[a].links.has(b):
		_nodes[a].links.append(b)
	if not _nodes[b].links.has(a):
		_nodes[b].links.append(a)

## Cria um aglomerado com a entrada (nó _0) voltada para `toward`.
static func _cluster(cid: String, center: Vector2, toward: Vector2) -> void:
	var def: Dictionary = CLUSTERS[cid]
	var base: float = (toward - center).angle()
	var small_slot := [0, 1, 2, -1, 3, 4]   # posição no anel -> índice em smalls (-1 = notável n1)
	var ids: Array = []
	for k in range(6):
		var p: Vector2 = center + Vector2.from_angle(base + k * TAU / 6.0) * RING_R
		var id: String = "%s_%d" % [cid, k]
		if small_slot[k] < 0:
			_add(id, p, "notable", def.n1[0], _parse_mods(def.n1[1]), def.aff, "", cid)
		else:
			_small(id, p, def.smalls[small_slot[k]], def.aff, cid)
		ids.append(id)
	for k in range(6):
		_link(ids[k], ids[(k + 1) % 6])
	var cid_c: String = cid + "_c"
	_add(cid_c, center, "notable", def.n2[0], _parse_mods(def.n2[1]), def.aff, "", cid)
	_link(cid_c, ids[3])
	ids.append(cid_c)
	_clusters.append({"id": cid, "name": def.name, "aff": def.aff, "pos": center, "nodes": ids})

## Liga dois aglomerados pelo par de nós pequenos do anel mais próximo, com um nó conector no meio.
static func _connect_clusters(conn_id: String, ca: String, cb: String, spec: String) -> void:
	var best_a := ""
	var best_b := ""
	var best_d := INF
	for i in [1, 2, 4, 5]:
		for j in [1, 2, 4, 5]:
			var a: String = "%s_%d" % [ca, i]
			var b: String = "%s_%d" % [cb, j]
			var d: float = _nodes[a].pos.distance_squared_to(_nodes[b].pos)
			if d < best_d - 0.01:
				best_d = d
				best_a = a
				best_b = b
	var mid: Vector2 = (_nodes[best_a].pos + _nodes[best_b].pos) * 0.5
	if spec.begins_with("attr:"):
		var bits: PackedStringArray = spec.split(":")
		_attr(conn_id, mid, bits[1], int(bits[2]))
	else:
		_small(conn_id, mid, spec, "generic")
	_link(best_a, conn_id)
	_link(conn_id, best_b)

static func _build() -> void:
	_nodes = {}
	_clusters = []

	# --- núcleo: notável central + anel de 6 atributos
	_add("hub_c", Vector2.ZERO, "notable", "Equilíbrio", _parse_mods("str:flat:6;dex:flat:6;int:flat:6"), "generic", "", "hub")
	var hub_specs := {270: "int:flat:5", 330: "int:flat:3;dex:flat:3", 30: "dex:flat:5", 90: "dex:flat:3;str:flat:3", 150: "str:flat:5", 210: "str:flat:3;int:flat:3"}
	var hub_angles := [270, 330, 30, 90, 150, 210]
	var hub_ids: Array = ["hub_c"]
	var hub_attr := {270: "int", 30: "dex", 150: "str"}
	for i in range(6):
		var ang: int = hub_angles[i]
		var hid: String = "hub_%d" % ang
		if hub_attr.has(ang):
			_attr(hid, _pol(HUB_R, ang), hub_attr[ang], 5)
			_nodes[hid]["cluster"] = "hub"
		else:
			_small(hid, _pol(HUB_R, ang), hub_specs[ang], "generic", "hub")
		hub_ids.append(hid)
	for i in range(6):
		_link("hub_%d" % hub_angles[i], "hub_%d" % hub_angles[(i + 1) % 6])
	for ang in [330, 90, 210]:
		_link("hub_c", "hub_%d" % ang)
	_clusters.append({"id": "hub", "name": "Núcleo", "aff": "generic", "pos": Vector2.ZERO, "nodes": hub_ids})

	# --- regiões
	for r in REGIONS:
		var attr: String = r.attr
		var ang: float = r.angle
		var sid: String = START_BY_ATTR[attr]
		_add(sid, _pol(START_R, ang), "start", "Início: " + _DBS.ATTR_NAMES[attr], [], "generic",
			"Ponto de partida das classes de %s." % _DBS.ATTR_NAMES[attr])
		_link(sid, "hub_%d" % int(ang))
		# tronco
		var prev: String = sid
		for i in range(3):
			var tid: String = "%s_t%d" % [attr, i + 1]
			if r.trunk[i] == "attr":
				_attr(tid, _pol(TRUNK_R[i], ang), attr, 5)
			else:
				_small(tid, _pol(TRUNK_R[i], ang), r.trunk[i], "generic")
			_link(prev, tid)
			prev = tid
		var t1: String = attr + "_t1"
		var t3: String = attr + "_t3"
		# aglomerados internos (ligados ao 1º nó do tronco por um conector)
		for i in range(2):
			var cid: String = r.inner[i]
			var center: Vector2 = _pol(INNER_R, ang + (-INNER_A if i == 0 else INNER_A))
			_cluster(cid, center, _nodes[t1].pos)
			var conn: String = "%s_in" % cid
			_small(conn, (_nodes[t1].pos + _nodes[cid + "_0"].pos) * 0.5, CLUSTERS[cid].smalls[0], CLUSTERS[cid].aff)
			_link(t1, conn)
			_link(conn, cid + "_0")
		# aglomerados externos (ligados direto ao fim do tronco)
		for i in range(2):
			var cid: String = r.outer[i]
			var center: Vector2 = _pol(OUTER_R, ang + (-OUTER_A if i == 0 else OUTER_A))
			_cluster(cid, center, _nodes[t3].pos)
			_link(t3, cid + "_0")
		# aglomerado distante: no eixo da região, ligado aos dois externos por estradas de atributo
		var fid: String = r.far
		_cluster(fid, _pol(FAR_R, ang), Vector2.ZERO)
		for i in range(2):
			_connect_clusters("%s_x_%s" % [fid, r.outer[i]], fid, r.outer[i], "attr:%s:4" % attr)

	# --- pontes
	for b in BRIDGES:
		var ang: float = b.angle
		var cid: String = b.cluster
		var prev: String = "hub_%d" % int(ang)
		for i in range(3):
			var bid: String = "%s_s%d" % [cid, i + 1]
			if i < 2:
				_attr(bid, _pol(SPOKE_R[i], ang), b.attrs[i], 4)
			else:
				_small(bid, _pol(SPOKE_R[i], ang), CLUSTERS[cid].smalls[0], CLUSTERS[cid].aff)
			_link(prev, bid)
			prev = bid
		_cluster(cid, _pol(BRIDGE_R, ang), Vector2.ZERO)
		_link(prev, cid + "_0")
		for i in range(2):
			var other: String = b.neighbors[i]
			_connect_clusters("%s_x_%s" % [cid, other], cid, other, "attr:%s:4" % b.attrs[i])

	# --- keystones (atrás do notável do fundo do aglomerado)
	for k in KEYSTONES:
		var cid: String = k.cluster
		var center: Vector2 = Vector2.ZERO
		for c in _clusters:
			if c.id == cid:
				center = c.pos
		var far: Vector2 = _nodes[cid + "_3"].pos
		var pos: Vector2 = center + (far - center).normalized() * KEYSTONE_DIST
		_add(k.id, pos, "keystone", k.name, _parse_mods(k.mods), k.aff, k.desc)
		_link(cid + "_3", k.id)
