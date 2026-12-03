extends Node
## GameState — estado persistente da conta (GDD §16.8): personagens, stash, moedas, gemas, chaves, codex.
## Save em JSON versionado com backups rotativos. Tudo que é permanente passa por aqui.

signal changed                 ## qualquer mudança de estado do hub (telas chamam refresh())
signal run_requested(cfg)      ## Atlas pede para iniciar uma run
signal run_finished(result)    ## a run terminou; hub mostra a tela de loot

const SAVE_PATH := "user://save.json"
const SCHEMA_VERSION := 2
const EQUIP_SLOTS := ["weapon", "offhand", "helmet", "armor", "boots", "amulet", "ring1", "ring2", "flask1", "flask2"]
const SLOT_NAMES := {"weapon": "Arma", "offhand": "Mão Secundária", "helmet": "Capacete", "armor": "Armadura", "boots": "Botas",
	"amulet": "Amuleto", "ring1": "Anel", "ring2": "Anel", "flask1": "Frasco de Vida", "flask2": "Frasco Utilitário"}
const STASH_CAP := 160
const MAX_LEVEL := 60
const SKILL_SLOTS := 4
const BAG_SIZE := 6
const BASE_SPIRIT := 100.0

var data: Dictionary = {}
var pending_run: Dictionary = {}
var last_result: Dictionary = {}
var rng := RandomNumberGenerator.new()
var no_save := false   ## testes headless não gravam em disco

## Personagem ativo (dicionário vivo dentro de data.chars).
var chr: Dictionary:
	get:
		return data.chars[data.active_class]

func _ready() -> void:
	rng.randomize()
	load_game()

# ------------------------------------------------------------------ save
func new_game() -> void:
	data = {
		"schema_version": SCHEMA_VERSION,
		"active_class": "arcanista",
		"chars": {},
		"stash": [],
		"currencies": {},
		"owned_gems": {},       # gem_id -> {"sockets": int, "quality": int}
		"owned_supports": {},   # support_id -> quantidade
		"map_keys": [],
		"codex": {"evolutions": [], "bosses": 0},
		"stats": {"runs": 0, "wins": 0, "kills": 0, "best_time": 0.0},
		"settings": {"damage_numbers": true, "vfx_density": 1.0, "horde_scale": 1.0},
	}
	for cid in DB.CLASSES:
		data.chars[cid] = _new_char(cid)
	for c in DB.CURRENCY_ORDER:
		data.currencies[c] = 0
	data.currencies.centelha = 6
	data.currencies.brasa = 3
	data.currencies.lapidar = 3
	data.currencies.gema_bruta = 2
	data.currencies.suporte_bruto = 2
	for i in range(3):
		data.map_keys.append(DB.new_key(1, "ruinas"))
	# kit inicial: cada classe ganha uma arma Normal da sua linha
	for cid in DB.CLASSES:
		var it: Dictionary = Items.make(ItemDB.CLASS_WEAPON.get(cid, ""), 1, 0)
		if it.is_empty():
			it = Items.generate(1, 0, "weapon")
		if not it.is_empty():
			data.chars[cid].equipment.weapon = it

func _new_char(cid: String) -> Dictionary:
	var cd: Dictionary = DB.CLASSES[cid]
	own_gem(cd.start_gem)
	for s in cd.start_supports:
		data.owned_supports[s] = data.owned_supports.get(s, 0) + 1
	var eq := {}
	for s in EQUIP_SLOTS:
		eq[s] = null
	var skills: Array = []
	skills.append({"gem": cd.start_gem, "supports": cd.start_supports.duplicate()})
	for i in range(SKILL_SLOTS - 1):
		skills.append(null)
	return {
		"class": cid, "level": 1, "xp": 0,
		"name": "", "look": {"robe": 0, "trim": 0, "build": 1}, "created": false, "runs_done": 0,
		"tree": [], "tree_attr": {}, "ascendancy": "", "asc_nodes": [], "asc_points": 0,
		"equipment": eq,
		"skills": skills,   # 4 slots: null ou {"gem": id, "supports": [ids]} (tamanho de supports <= sockets da gema)
		"bag": [],          # Bolsa de Gemas: ids de gemas ativas que podem aparecer como carta (máx. 6)
		"respecs": 0,
	}

func own_gem(gem_id: String) -> void:
	if not data.owned_gems.has(gem_id):
		data.owned_gems[gem_id] = {"sockets": 2, "quality": 0}

func save() -> void:
	if no_save:
		return
	# backups rotativos (3 últimos)
	for i in range(2, 0, -1):
		var a := "user://save.bak%d.json" % i
		var b := "user://save.bak%d.json" % (i + 1)
		if FileAccess.file_exists(a):
			DirAccess.rename_absolute(ProjectSettings.globalize_path(a), ProjectSettings.globalize_path(b))
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.rename_absolute(ProjectSettings.globalize_path(SAVE_PATH), ProjectSettings.globalize_path("user://save.bak1.json"))
	var fa := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if fa:
		fa.store_string(JSON.stringify(data, "\t"))
		fa.close()

func load_game() -> void:
	if no_save or not FileAccess.file_exists(SAVE_PATH):
		new_game()
		return
	var txt := FileAccess.get_file_as_string(SAVE_PATH)
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("chars"):
		push_warning("Save inválido; iniciando novo jogo.")
		new_game()
		return
	data = _fix_types(parsed)
	_migrate()

## JSON devolve tudo como float; normaliza inteiros conhecidos.
func _fix_types(v):
	match typeof(v):
		TYPE_DICTIONARY:
			for k in v.keys():
				v[k] = _fix_types(v[k])
			return v
		TYPE_ARRAY:
			for i in range(v.size()):
				v[i] = _fix_types(v[i])
			return v
		TYPE_FLOAT:
			if v == floorf(v) and absf(v) < 1e9:
				return int(v)
			return v
	return v

func _migrate() -> void:
	if not data.has("settings"):
		data.settings = {}
	for k in ["damage_numbers", "vfx_density", "horde_scale"]:
		if not data.settings.has(k):
			data.settings[k] = true if k == "damage_numbers" else 1.0
	for c in DB.CURRENCY_ORDER:
		if not data.currencies.has(c):
			data.currencies[c] = 0
	var old_schema: int = int(data.get("schema_version", 1))
	for cid in data.chars:
		var c: Dictionary = data.chars[cid]
		if not c.has("tree_attr"):
			c["tree_attr"] = {}
		if not c.has("name"):
			c["name"] = ""
		if typeof(c.get("look")) != TYPE_DICTIONARY:
			c["look"] = {"robe": 0, "trim": 0, "build": 1}
		if not c.has("runs_done"):
			# personagens que já jogaram não repetem as runs guiadas
			c["runs_done"] = GUIDED_RUNS if int(c.get("level", 1)) > 1 else 0
		if not c.has("created"):
			# personagens que já jogaram contam como criados (não pedem a criação de novo)
			c["created"] = int(c.get("level", 1)) > 1 or int(c.get("xp", 0)) > 0
		# v2: Ascendência virou árvore (2 pontos por chefe, máx. 8) — dobra os pontos antigos e
		# descarta nós que perderam o nó-pai (os pontos voltam).
		if old_schema < 2:
			c["asc_points"] = mini(DB.ASC_MAX_POINTS, int(c.get("asc_points", 0)) * DB.ASC_POINTS_PER_BOSS)
		c["asc_nodes"] = asc_valid_nodes(c.get("asc_nodes", []))
	data.schema_version = SCHEMA_VERSION

func reset_save() -> void:
	new_game()
	save()
	changed.emit()

func notify() -> void:
	changed.emit()

func commit() -> void:
	save()
	changed.emit()

# ------------------------------------------------------------------ moedas / stash
func currency(id: String) -> int:
	return int(data.currencies.get(id, 0))

func add_currency(id: String, n: int) -> void:
	data.currencies[id] = currency(id) + n

func spend_currency(id: String, n: int = 1) -> bool:
	if currency(id) < n:
		return false
	data.currencies[id] = currency(id) - n
	return true

func stash() -> Array:
	return data.stash

func add_item(item: Dictionary) -> bool:
	if data.stash.size() >= STASH_CAP:
		return false
	data.stash.append(item)
	return true

func remove_item(item: Dictionary) -> void:
	var idx: int = data.stash.find(item)
	if idx >= 0:
		data.stash.remove_at(idx)

## Equipa um item do stash no slot (troca com o que estava lá).
func equip(item: Dictionary, slot: String) -> void:
	var snd = get_node_or_null("/root/Sound")
	if snd != null:
		snd.sfx("equip")
	if equip_block_reason(item, slot) != "":
		return
	var old = chr.equipment.get(slot)
	remove_item(item)
	chr.equipment[slot] = item
	if old != null:
		strip_item_supports(old)
		data.stash.append(old)

func unequip(slot: String) -> void:
	var old = chr.equipment.get(slot)
	if old != null and data.stash.size() < STASH_CAP:
		chr.equipment[slot] = null
		strip_item_supports(old)
		data.stash.append(old)

# ------------------------------------------------------------------ Únicos de Habilidade (GDD §9.8)
## [[slot, item], ...] equipados que dão Habilidade de Item.
func skill_items() -> Array:
	var out: Array = []
	for slot in EQUIP_SLOTS:
		var it = chr.equipment.get(slot)
		if Items.item_skill_of(it) != "":
			out.append([slot, it])
	return out

## Motivo para não poder equipar `item` em `slot` ("" = pode): limite de Únicos de Habilidade.
func equip_block_reason(item: Dictionary, slot: String) -> String:
	if Items.item_skill_of(item) == "":
		return ""
	var n := 0
	for e in skill_items():
		if e[0] != slot:
			n += 1
	if n >= ItemDB.SKILL_UNIQUE_LIMIT:
		return "Limite de %d Únicos de Habilidade equipados." % ItemDB.SKILL_UNIQUE_LIMIT
	return ""

## Suportes encaixados num item voltam à coleção quando ele sai do corpo (GDD §9.8.1).
func strip_item_supports(item) -> void:
	if typeof(item) == TYPE_DICTIONARY and item.has("supports"):
		item["supports"] = []

## Motivo para não encaixar o suporte no item do slot ("" = pode). replace_index -1 = engaste livre.
func item_can_socket(slot: String, support_id: String, replace_index: int = -1) -> String:
	var it = chr.equipment.get(slot)
	var sk := Items.item_skill_of(it)
	if sk == "":
		return "Este item não tem Habilidade de Item."
	if not DB.SUPPORTS.has(support_id):
		return "Suporte desconhecido."
	if ItemDB.ITEM_FORBIDDEN_SUPPORTS.has(support_id):
		return "Suportes de gatilho não entram em Habilidades de Item."
	var sups: Array = it.get("supports", [])
	if sups.has(support_id) and (replace_index < 0 or sups[replace_index] != support_id):
		return "Este suporte já está neste item."
	if replace_index < 0 and sups.size() >= int(it.get("sockets", ItemDB.ITEM_SOCKETS)):
		return "Sem engaste livre (use Vínculo)."
	if supports_free(support_id) <= 0:
		return "Nenhuma cópia livre deste suporte."
	var req: Array = DB.SUPPORTS[support_id].req
	if not req.is_empty():
		var tags: Array = ItemDB.ITEM_SKILLS[sk].tags
		var ok := false
		for t in req:
			if tags.has(t):
				ok = true
		if not ok:
			return "Incompatível com as etiquetas da habilidade."
	return ""

func item_socket(slot: String, support_id: String, replace_index: int = -1) -> bool:
	if item_can_socket(slot, support_id, replace_index) != "":
		return false
	var sups: Array = chr.equipment[slot].get("supports", [])
	if replace_index >= 0 and replace_index < sups.size():
		sups[replace_index] = support_id
	else:
		sups.append(support_id)
	chr.equipment[slot]["supports"] = sups
	commit()
	return true

func item_unsocket(slot: String, index: int) -> void:
	var it = chr.equipment.get(slot)
	if Items.item_skill_of(it) == "":
		return
	var sups: Array = it.get("supports", [])
	if index >= 0 and index < sups.size():
		sups.remove_at(index)
		commit()

## Vínculo num item: +1 engaste (máx. ItemDB.ITEM_MAX_SOCKETS).
func item_add_socket(slot: String) -> bool:
	var it = chr.equipment.get(slot)
	if Items.item_skill_of(it) == "" or int(it.get("sockets", ItemDB.ITEM_SOCKETS)) >= ItemDB.ITEM_MAX_SOCKETS:
		return false
	if not spend_currency("vinculo", 1):
		return false
	it["sockets"] = int(it.get("sockets", ItemDB.ITEM_SOCKETS)) + 1
	commit()
	return true

## Nome mostrado do personagem de uma classe (o nome da classe se ainda não tiver um).
func char_name(cid: String) -> String:
	var n := str(data.chars.get(cid, {}).get("name", ""))
	return n if n != "" else str(DB.CLASSES[cid].name)

## Runs guiadas: as 3 primeiras runs de mapa de cada personagem (dica de objetivo, evolução de
## "prova" na Relíquia mesmo sem a receita, e a Chave volta se morrer).
const GUIDED_RUNS := 3

func runs_done(cid: String = "") -> int:
	var c: Dictionary = data.chars.get(cid if cid != "" else str(data.active_class), {})
	return int(c.get("runs_done", 0))

func is_guided(cid: String = "") -> bool:
	return runs_done(cid) < GUIDED_RUNS

## "Falta pouco" (tela de fim de run): até 3 próximos objetivos concretos, cada um com a aba do hub
## que resolve. Ordem: o que dá para fazer agora > o que está perto > a próxima meta de Atlas.
## Item: {text, tab, color}. Abas: 0 Atlas, 1 Personagem, 2 Gemas, 3 Árvore, 4 Bancada, 5 Mercador, 6 Codex.
func next_goals(result: Dictionary = {}) -> Array:
	var out: Array = []
	var cid := str(data.active_class)
	if result.get("key_returned", false):
		out.append({"text": "Run guiada: a Chave voltou para o Atlas. Tente de novo!", "tab": 0, "color": Color("63e0d0")})
	var free := passive_points_free()
	if free > 0:
		out.append({"text": "%d ponto%s de árvore para gastar" % [free, "s" if free > 1 else ""], "tab": 3, "color": Color("6fd08a")})
	if str(chr.get("ascendancy", "")) != "" and asc_points_free() > 0:
		out.append({"text": "%d ponto%s de Ascendência para gastar" % [asc_points_free(), "s" if asc_points_free() > 1 else ""], "tab": 3, "color": Color("f2a33c")})
	# receitas de evolução das skills equipadas
	var recipe_goals: Array = []
	for sk in chr.get("skills", []):
		if typeof(sk) != TYPE_DICTIONARY:
			continue
		for eid in DB.EVOLUTIONS:
			var e: Dictionary = DB.EVOLUTIONS[eid]
			if e.gem != sk.gem:
				continue
			var have: Array = []
			var miss: Array = []
			for sid in e.supports:
				if (sk.supports as Array).has(sid):
					have.append(sid)
				else:
					miss.append(DB.SUPPORTS[sid].name if DB.SUPPORTS.has(sid) else sid)
			var gname: String = DB.GEMS[sk.gem].name
			if miss.is_empty():
				recipe_goals.append([0, {"text": "Receita de %s montada: leve %s ao nível 8 e abra a Relíquia" % [e.name, gname], "tab": 2, "color": Color("c49bff")}])
			elif miss.size() == 1:
				recipe_goals.append([1, {"text": "%s: falta encaixar %s para evoluir em %s" % [gname, miss[0], e.name], "tab": 2, "color": Color("c49bff")}])
			else:
				recipe_goals.append([2, {"text": "%s evolui com %s" % [gname, " + ".join(miss)], "tab": 2, "color": Color("c49bff")}])
	recipe_goals.sort_custom(func(a, b): return a[0] < b[0])
	for rg in recipe_goals.slice(0, 1):
		out.append(rg[1])
	if currency("gema_bruta") > 0:
		out.append({"text": "Grave sua Gema Bruta numa nova skill", "tab": 2, "color": Color("e85a8c")})
	# o desafio aberto mais perto de concluir (Codex → Desafios)
	var oc: Array = Meta.open_challenges()
	if not oc.is_empty():
		var c: Dictionary = oc[0].c
		out.append({"text": "Desafio %s: %s (%d/%d) → %s" % [c.name, c.desc, mini(int(oc[0].p), int(c.target)), int(c.target), Meta.reward_text(c)],
			"tab": 6, "color": Color("f3d35b")})
	var n_items: int = (result.get("items", []) as Array).size()
	if n_items > 0:
		out.append({"text": "%d ite%s novo%s no stash para avaliar" % [n_items, "ns" if n_items > 1 else "m", "s" if n_items > 1 else ""], "tab": 1, "color": Color("f3d35b")})
	if result.has("biome") and not result.get("boss_killed", false):
		out.append({"text": "Vença o chefe de %s (Tier %d)" % [result.biome, int(result.get("tier", 1))], "tab": 0, "color": Color("e5484d")})
	elif result.get("boss_killed", false):
		out.append({"text": "Suba para o Tier %d: chaves mais fortes, loot melhor" % (int(result.get("tier", 1)) + 1), "tab": 0, "color": Color("f2a33c")})
	return out.slice(0, 3)

## A gema inicial só pode ser trocada antes da primeira run do personagem.
func start_gem_locked(cid: String) -> bool:
	var c: Dictionary = data.chars[cid]
	return bool(c.get("created", false)) or int(c.level) > 1 or int(c.xp) > 0

## Gema no primeiro slot do personagem (a gema inicial, se ainda não mexeram).
func start_gem_of(cid: String) -> String:
	var sk = data.chars[cid].skills[0] if not data.chars[cid].skills.is_empty() else null
	return str(sk.gem) if typeof(sk) == TYPE_DICTIONARY else str(DB.CLASSES[cid].start_gem)

## Fecha a criação (tela "Opções do personagem"): nome, aparência e, na primeira vez, a gema inicial.
## As outras gemas iniciais da classe entram na Bolsa e aparecem como carta "Nova Skill".
func create_char(cid: String, name_: String, look: Dictionary, gem: String) -> void:
	var c: Dictionary = data.chars[cid]
	c["name"] = name_.strip_edges().left(20)
	var robe := clampi(int(look.get("robe", 0)), 0, DB.LOOK_ROBES.size() - 1)
	var trim := clampi(int(look.get("trim", 0)), 0, DB.LOOK_TRIMS.size() - 1)
	c["look"] = {"robe": robe if Meta.look_unlocked("robe", robe) else 0,
		"trim": trim if Meta.look_unlocked("trim", trim) else 0,
		"build": clampi(int(look.get("build", 1)), 0, DB.LOOK_BUILDS.size() - 1)}
	if not start_gem_locked(cid) and gem in DB.CLASS_START_GEMS.get(cid, []):
		own_gem(gem)
		if typeof(c.skills[0]) == TYPE_DICTIONARY:
			c.skills[0].gem = gem
		else:
			c.skills[0] = {"gem": gem, "supports": DB.CLASSES[cid].start_supports.duplicate()}
		for g in DB.CLASS_START_GEMS[cid]:
			if g == gem:
				c.bag.erase(g)
				continue
			own_gem(g)
			if not c.bag.has(g) and c.bag.size() < BAG_SIZE:
				c.bag.append(g)
	c["created"] = true
	data.active_class = cid
	commit()

func set_class(cid: String) -> void:
	if DB.CLASSES.has(cid):
		data.active_class = cid
		commit()

# ------------------------------------------------------------------ progressão
func passive_points_total() -> int:
	return (int(chr.level) - 1) + mini(int(data.stats.get("wins", 0)), 12)

func passive_points_spent() -> int:
	return chr.tree.size()

func passive_points_free() -> int:
	return passive_points_total() - passive_points_spent()

## Pontos de Ascendência livres na Ascendência ATIVA (cada Ascendência da classe guarda seus nós).
func asc_points_free() -> int:
	return asc_points_free_for(chr.ascendancy)

func asc_points_free_for(asc_id: String) -> int:
	return int(chr.asc_points) - asc_nodes_of(asc_id).size()

## Nós alocados de uma Ascendência (chr.asc_nodes guarda os de todas, ids são únicos).
func asc_nodes_of(asc_id: String) -> Array:
	var out: Array = []
	if not DB.ASCENDANCIES.has(asc_id):
		return out
	for n in DB.ASCENDANCIES[asc_id].nodes:
		if chr.asc_nodes.has(n.id):
			out.append(n.id)
	return out

static func asc_node_def(node_id: String) -> Dictionary:
	for aid in DB.ASCENDANCIES:
		for n in DB.ASCENDANCIES[aid].nodes:
			if n.id == node_id:
				return n
	return {}

## Remove ids desconhecidos e nós cujo pai não está alocado (repete até estabilizar).
static func asc_valid_nodes(ids: Array) -> Array:
	var out: Array = []
	for id in ids:
		if not asc_node_def(id).is_empty() and not out.has(id):
			out.append(id)
	var changed := true
	while changed:
		changed = false
		for id in out.duplicate():
			var par: String = asc_node_def(id).get("parent", "")
			if par != "" and not out.has(par):
				out.erase(id)
				changed = true
	return out

## Dá XP ao personagem ativo; devolve quantos níveis subiu.
func add_char_xp(amount: int) -> int:
	var gained := 0
	chr.xp = int(chr.xp) + amount
	while int(chr.level) < MAX_LEVEL and int(chr.xp) >= DB.char_xp_needed(int(chr.level)):
		chr.xp = int(chr.xp) - DB.char_xp_needed(int(chr.level))
		chr.level = int(chr.level) + 1
		gained += 1
	return gained

# ------------------------------------------------------------------ stats do build
## Todos os modificadores permanentes do personagem ativo (classe, itens, árvore, ascendência).
func permanent_mods() -> Array:
	var mods: Array = []
	var cd: Dictionary = DB.CLASSES[chr["class"]]
	for a in cd.base:
		mods.append({"stat": a, "kind": "flat", "value": float(cd.base[a])})
	mods.append_array(cd.mods)
	for slot in EQUIP_SLOTS:
		var it = chr.equipment.get(slot)
		if it != null:
			mods.append_array(Items.item_mods(it))
	mods.append_array(PassiveTree.mods_for(chr.tree, chr.get("tree_attr", {})))
	if chr.ascendancy != "":
		for n in DB.ASCENDANCIES[chr.ascendancy].nodes:
			if chr.asc_nodes.has(n.id):
				mods.append_array(n.mods)
	return mods

## StatBlock final do hub (sem camada da run). extra_mods: boons, mods de mapa etc.
func build_stats(extra_mods: Array = []) -> StatBlock:
	var sb := StatBlock.new()
	sb.add_mods(permanent_mods())
	sb.add_mods(extra_mods)
	apply_attributes(sb)
	return sb

## Efeitos derivados dos atributos (GDD §6.1). Chamar uma única vez por StatBlock.
static func apply_attributes(sb: StatBlock) -> void:
	var s := sb.val("str")
	var d := sb.val("dex")
	var n := sb.val("int")
	sb.add("life", "flat", s * 2.0)
	sb.add("damage_phys", "inc", s * 0.002)
	sb.add("proj_speed", "inc", d * 0.005)
	sb.add("evasion", "flat", d * 0.15)
	sb.add("es", "flat", n * 1.0)
	sb.add("damage_elemental", "inc", n * 0.002)

func attr(a: String) -> float:
	var sb := StatBlock.new()
	sb.add_mods(permanent_mods())
	return sb.val(a)

## Afinidade (GDD §8.3): etiqueta -> peso, vinda dos aglomerados alocados na árvore.
func affinity() -> Dictionary:
	return PassiveTree.affinity_for(chr.tree)

## Resumo defensivo/ofensivo para a tela de personagem.
func summary(sb: StatBlock = null) -> Dictionary:
	if sb == null:
		sb = build_stats()
	var res_all := sb.f("res_all")
	var life := maxf(1.0, sb.val("life", 100.0))
	var es := sb.val("es", 0.0)
	if sb.has_flag("ks_chaos_inoc"):
		es += life * 0.5          # Inoculação do Caos (igual a player.apply_stats)
		life = 1.0
	var armor := sb.val("armor", 0.0)
	var eva := minf(60.0, sb.val("evasion", 0.0))
	if sb.has_flag("ks_iron_reflexes"):
		armor += sb.val("evasion", 0.0) * 20.0
		eva = 0.0
	return {
		"life": life,
		"es": es,
		"armor": armor,
		"evasion": eva,
		"res_fire": minf(75.0, sb.f("res_fire") + res_all),
		"res_cold": minf(75.0, sb.f("res_cold") + res_all),
		"res_lightning": minf(75.0, sb.f("res_lightning") + res_all),
		"res_chaos": minf(75.0, sb.f("res_chaos") + res_all),
		"move_speed": 6.0 * maxf(0.3, 1.0 + sb.i("move_speed")),
		"crit_chance": minf(100.0, (5.0 + sb.f("crit_chance")) * (1.0 + sb.i("crit_chance"))),
		"crit_mult": 150.0 + sb.f("crit_mult"),
		"cooldown": minf(0.6, sb.i("cooldown")),
		"str": sb.val("str"), "dex": sb.val("dex"), "int": sb.val("int"),
		"spirit": BASE_SPIRIT + sb.f("spirit"),
	}

# ------------------------------------------------------------------ gemas
func gem_sockets(gem_id: String) -> int:
	return int(data.owned_gems.get(gem_id, {"sockets": 2}).sockets)

func gem_quality(gem_id: String) -> int:
	return int(data.owned_gems.get(gem_id, {"quality": 0}).quality)

## Suportes livres = possuídos − encaixados em qualquer skill do personagem ativo.
func supports_free(support_id: String) -> int:
	var used := 0
	for s in chr.skills:
		if s != null and s.supports.has(support_id):
			used += 1
	for e in skill_items():
		if ((e[1] as Dictionary).get("supports", []) as Array).has(support_id):
			used += 1
	return int(data.owned_supports.get(support_id, 0)) - used

func spirit_used() -> float:
	var t := 0.0
	for s in chr.skills:
		if s != null:
			t += float(DB.GEMS[s.gem].get("spirit", 0))
	return t

## Loadout válido para a run: [{gem, supports, sockets, quality}]
func loadout() -> Array:
	var out: Array = []
	for s in chr.skills:
		if s != null and DB.GEMS.has(s.gem):
			out.append({"gem": s.gem, "supports": s.supports.duplicate(), "sockets": gem_sockets(s.gem), "quality": gem_quality(s.gem)})
	return out

## Habilidades de Item para a run: [{skill, supports, sockets, quality, slot}] (no máximo SKILL_UNIQUE_LIMIT).
func item_loadout() -> Array:
	var out: Array = []
	for e in skill_items():
		if out.size() >= ItemDB.SKILL_UNIQUE_LIMIT:
			break
		var it: Dictionary = e[1]
		var sups: Array = []
		for sid in it.get("supports", []):
			if DB.SUPPORTS.has(sid) and not ItemDB.ITEM_FORBIDDEN_SUPPORTS.has(sid) and not sups.has(sid):
				sups.append(sid)
		out.append({"skill": Items.item_skill_of(it), "supports": sups, "sockets": int(it.get("sockets", ItemDB.ITEM_SOCKETS)),
			"quality": int(it.get("quality", 0)), "slot": e[0]})
	return out

func discover_evolution(evo_id: String) -> void:
	if not data.codex.evolutions.has(evo_id):
		data.codex.evolutions.append(evo_id)

# ------------------------------------------------------------------ run
## cfg: {"mode": "map"|"dummy", "key": Dictionary, "key_index": int, "curse": 0..5}
func start_run(cfg: Dictionary) -> void:
	pending_run = cfg
	if cfg.get("mode", "map") == "map":
		var idx: int = cfg.get("key_index", -1)
		if idx >= 0 and idx < data.map_keys.size():
			data.map_keys.remove_at(idx)   # a Chave é consumida ao entrar
		data.stats.runs = int(data.stats.runs) + 1
		save()
	run_requested.emit(cfg)

## result: {"victory": bool, "died": bool, "time": float, "kills": int, "level": int, "boss_killed": bool,
##          "items": [item], "currencies": {id: n}, "keys": [key], "evolutions": [evo_id], "mode": String,
##          "lost_items": int, "tier": int}
func finish_run(result: Dictionary) -> void:
	last_result = result if result.get("mode", "map") == "map" else {}
	if result.get("mode", "map") == "map":
		var tier: int = result.get("tier", 1)
		var xp := int((result.get("time", 0.0) * 1.2 + result.get("kills", 0) * 0.12 + (400.0 if result.get("boss_killed", false) else 0.0)) * (1.0 + 0.35 * (tier - 1)))
		result["char_xp"] = xp
		result["levels_gained"] = add_char_xp(xp)
		var overflow := 0
		for it in result.get("items", []):
			if not add_item(it):
				overflow += 1
		result["overflow"] = overflow
		for c in result.get("currencies", {}):
			add_currency(c, int(result.currencies[c]))
		for k in result.get("keys", []):
			data.map_keys.append(k)
		for e in result.get("evolutions", []):
			discover_evolution(e)
		# run guiada: morrer não custa a Chave (ela volta para o Atlas)
		if result.get("guided", false) and result.get("died", false) and typeof(result.get("key")) == TYPE_DICTIONARY:
			data.map_keys.append(result.key)
			result["key_returned"] = true
		chr["runs_done"] = int(chr.get("runs_done", 0)) + 1
		data.stats.kills = int(data.stats.kills) + int(result.get("kills", 0))
		if result.get("boss_killed", false):
			data.stats.wins = int(data.stats.wins) + 1
			data.codex.bosses = int(data.codex.get("bosses", 0)) + 1
			chr.asc_points = mini(DB.ASC_MAX_POINTS, int(chr.asc_points) + DB.ASC_POINTS_PER_BOSS)
		data.stats.best_time = maxf(float(data.stats.best_time), float(result.get("time", 0.0)))
		# desafios, troféus, fragmentos do chefe final e run diária (core/meta.gd) — depois das estatísticas
		result["challenges"] = Meta.record_run(result)
		Metrics.record(result)
		save()
	run_finished.emit(result)
	changed.emit()
