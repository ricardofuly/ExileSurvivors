class_name Meta
extends RefCounted
## Metas de longo prazo (P1): desafios que desbloqueiam conteúdo, troféus por bioma (maior Tier com o
## chefe derrotado), fragmentos do chefe final (O Trono Cinzento) e a run diária.
## Desbloqueios trazem VARIEDADE (gemas novas para gravar, cores de manto/detalhes), nunca poder puro:
## o pilar "sem grind de moeda meta" do GDD continua valendo.
## Estado em GameState.data.meta; tudo é atualizado por record_run() no fim de cada run de mapa.

const DAILY_TIER := 2
const DAILY_CURSE := 1
const PINNACLE_TIER := 5
const PINNACLE_FRAGMENTS := 4          ## chefes de bioma distintos derrotados no Tier 2+
const FRAGMENT_MIN_TIER := 2

## Desafios. stat: o que é medido (ver progress()); target: meta; reward: {kind, id}.
## kind: "gem" (passa a poder ser gravada), "robe"/"trim" (índice de DB.LOOK_*), "currency" ({id, n}).
const CHALLENGES := [
	{"id": "c_boss1", "name": "Primeira Coroa", "desc": "Derrote um chefe.", "stat": "wins", "target": 1, "reward": {"kind": "gem", "id": "golem"}},
	{"id": "c_evo1", "name": "Metamorfose", "desc": "Descubra uma evolução.", "stat": "evos", "target": 1, "reward": {"kind": "gem", "id": "storm_orb"}},
	{"id": "c_evo3", "name": "Alquimista de Almas", "desc": "Descubra 3 evoluções.", "stat": "evos", "target": 3, "reward": {"kind": "gem", "id": "raging_spirits"}},
	{"id": "c_evo6", "name": "Mestre das Receitas", "desc": "Descubra 6 evoluções.", "stat": "evos", "target": 6, "reward": {"kind": "gem", "id": "detonate_dead"}},
	{"id": "c_kills5k", "name": "Ceifador", "desc": "Abata 5.000 inimigos (total).", "stat": "kills", "target": 5000, "reward": {"kind": "gem", "id": "cyclone"}},
	{"id": "c_kills25k", "name": "Praga", "desc": "Abata 25.000 inimigos (total).", "stat": "kills", "target": 25000, "reward": {"kind": "gem", "id": "contagion"}},
	{"id": "c_run1500", "name": "Mar de Corpos", "desc": "Abata 1.500 inimigos numa run.", "stat": "max_kills_run", "target": 1500, "reward": {"kind": "gem", "id": "flame_wall"}},
	{"id": "c_pantano", "name": "Lodo Seco", "desc": "Derrote a Mãe do Lodo (Pântano).", "stat": "boss_pantano", "target": 1, "reward": {"kind": "robe", "id": 4}},
	{"id": "c_catacumbas", "name": "Arquivo Queimado", "desc": "Derrote o Arquivista Morto (Catacumbas).", "stat": "boss_catacumbas", "target": 1, "reward": {"kind": "robe", "id": 6}},
	{"id": "c_deserto", "name": "Olho da Tempestade", "desc": "Derrote o Vigia das Cinzas (Deserto).", "stat": "boss_deserto", "target": 1, "reward": {"kind": "trim", "id": 3}},
	{"id": "c_abismo", "name": "Encarar o Vazio", "desc": "Derrote O Sem-Rosto (Abismo).", "stat": "boss_abismo", "target": 1, "reward": {"kind": "robe", "id": 5}},
	{"id": "c_tier3", "name": "Mais Fundo", "desc": "Derrote um chefe no Tier 3 ou acima.", "stat": "max_tier", "target": 3, "reward": {"kind": "gem", "id": "hammers"}},
	{"id": "c_tier6", "name": "Abismo Adentro", "desc": "Derrote um chefe no Tier 6 ou acima.", "stat": "max_tier", "target": 6, "reward": {"kind": "gem", "id": "tornado_shot"}},
	{"id": "c_classes", "name": "Três Exilados", "desc": "Vença com as 3 classes.", "stat": "class_wins", "target": 3, "reward": {"kind": "trim", "id": 5}},
	{"id": "c_prolong", "name": "Desafiar a Noite", "desc": "Prolongue uma run por 3 minutos.", "stat": "max_prolong", "target": 3, "reward": {"kind": "gem", "id": "ballista"}},
	{"id": "c_curse", "name": "Amaldiçoado", "desc": "Vença com Maldição 3 ou mais.", "stat": "max_curse_win", "target": 3, "reward": {"kind": "trim", "id": 4}},
	{"id": "c_daily3", "name": "Rotina do Exílio", "desc": "Complete 3 runs diárias.", "stat": "daily_done", "target": 3, "reward": {"kind": "gem", "id": "skeletons"}},
	{"id": "c_pinnacle", "name": "O Trono Cinzento", "desc": "Derrote o chefe final.", "stat": "pinnacle", "target": 1, "reward": {"kind": "gem", "id": "banner"}},
]

static func _m() -> Dictionary:
	var d: Dictionary = GameState.data
	if typeof(d.get("meta")) != TYPE_DICTIONARY:
		d["meta"] = {}
	var m: Dictionary = d.meta
	for k in ["done", "trophies", "fragments", "records", "daily"]:
		if not m.has(k):
			m[k] = [] if (k == "done" or k == "fragments") else {}
	return m

# ------------------------------------------------------------------ desbloqueios
## Gemas que só podem ser gravadas depois do desafio (ou se já forem suas).
static func locked_gems() -> Array:
	var out: Array = []
	var done: Array = _m().done
	for c in CHALLENGES:
		if c.reward.kind == "gem" and not done.has(c.id):
			out.append(c.reward.id)
	return out

static func gem_unlocked(gem_id: String) -> bool:
	return GameState.data.owned_gems.has(gem_id) or not locked_gems().has(gem_id)

static func look_unlocked(kind: String, index: int) -> bool:
	var done: Array = _m().done
	for c in CHALLENGES:
		if c.reward.kind == kind and int(c.reward.id) == index:
			return done.has(c.id)
	return true

## Desafio que libera uma cor (para a dica no seletor), ou {}.
static func look_challenge(kind: String, index: int) -> Dictionary:
	for c in CHALLENGES:
		if c.reward.kind == kind and int(c.reward.id) == index:
			return c
	return {}

static func reward_text(c: Dictionary) -> String:
	var r: Dictionary = c.reward
	match str(r.kind):
		"gem":
			return "Gema: " + str(DB.GEMS[r.id].name) if DB.GEMS.has(r.id) else str(r.id)
		"robe":
			return "Manto: " + str(DB.LOOK_ROBES[int(r.id)][0])
		"trim":
			return "Detalhes: " + str(DB.LOOK_TRIMS[int(r.id)][0])
		"currency":
			return "%d× %s" % [int(r.n), DB.CURRENCIES[r.id].name]
	return ""

# ------------------------------------------------------------------ progresso
static func progress(stat: String) -> int:
	var m := _m()
	var rec: Dictionary = m.records
	match stat:
		"wins":
			return int(GameState.data.stats.get("wins", 0))
		"kills":
			return int(GameState.data.stats.get("kills", 0))
		"evos":
			return (GameState.data.codex.get("evolutions", []) as Array).size()
		"max_tier":
			var best := 0
			for b in m.trophies:
				best = maxi(best, int(m.trophies[b]))
			return best
		"class_wins":
			return (rec.get("class_wins", {}) as Dictionary).size()
		"pinnacle":
			return int(rec.get("pinnacle", 0))
		"daily_done":
			return int(rec.get("daily_done", 0))
	if stat.begins_with("boss_"):
		return 1 if m.trophies.has(stat.trim_prefix("boss_")) else 0
	return int(rec.get(stat, 0))

static func is_done(id: String) -> bool:
	return (_m().done as Array).has(id)

## Desafios ainda abertos, do mais perto de concluir ao mais longe.
static func open_challenges() -> Array:
	var out: Array = []
	for c in CHALLENGES:
		if is_done(c.id):
			continue
		out.append({"c": c, "p": progress(c.stat), "f": clampf(float(progress(c.stat)) / maxf(float(c.target), 1.0), 0.0, 1.0)})
	out.sort_custom(func(a, b): return a.f > b.f)
	return out

## Fim de run: atualiza recordes, troféus, fragmentos e diária; conclui desafios. Devolve os desafios
## concluídos agora (para a tela de fim de run).
static func record_run(result: Dictionary) -> Array:
	var m := _m()
	var rec: Dictionary = m.records
	rec["max_kills_run"] = maxi(int(rec.get("max_kills_run", 0)), int(result.get("kills", 0)))
	rec["max_prolong"] = maxi(int(rec.get("max_prolong", 0)), int(floor(float(result.get("prolong_min", 0.0)))))
	var won: bool = result.get("boss_killed", false)
	var biome := str(result.get("biome_id", ""))
	var tier := int(result.get("tier", 1))
	if won:
		rec["max_curse_win"] = maxi(int(rec.get("max_curse_win", 0)), int(result.get("curse", 0)))
		var cw: Dictionary = rec.get("class_wins", {})
		cw[str(result.get("class", ""))] = true
		rec["class_wins"] = cw
		if biome != "" and not result.get("pinnacle", false):
			m.trophies[biome] = maxi(int(m.trophies.get(biome, 0)), tier)
			if tier >= FRAGMENT_MIN_TIER and not (m.fragments as Array).has(biome):
				(m.fragments as Array).append(biome)
				result["fragment"] = biome
		if result.get("pinnacle", false):
			rec["pinnacle"] = int(rec.get("pinnacle", 0)) + 1
	if result.get("daily", false):
		var day := str(result.get("daily_date", today()))
		var score := daily_score(result)
		var best: Dictionary = m.daily.get("best", {})
		var first_today := not best.has(day)
		best[day] = maxi(int(best.get(day, 0)), score)
		m.daily["best"] = best
		result["daily_score"] = score
		result["daily_best"] = int(best[day])
		if first_today:
			rec["daily_done"] = int(rec.get("daily_done", 0)) + 1
	var newly: Array = []
	for c in CHALLENGES:
		if is_done(c.id):
			continue
		if progress(c.stat) >= int(c.target):
			(m.done as Array).append(c.id)
			newly.append(c)
			if str(c.reward.kind) == "currency":
				GameState.add_currency(c.reward.id, int(c.reward.n))
	return newly

# ------------------------------------------------------------------ chefe final
static func fragments() -> Array:
	return _m().fragments

static func pinnacle_unlocked() -> bool:
	return fragments().size() >= PINNACLE_FRAGMENTS

static func pinnacle_config() -> Dictionary:
	return {"mode": "map", "key": DB.new_key(PINNACLE_TIER, "abismo"), "key_index": -1, "curse": 0, "pinnacle": true}

# ------------------------------------------------------------------ run diária
static func today() -> String:
	var d := Time.get_date_dict_from_system()
	return "%04d-%02d-%02d" % [int(d.year), int(d.month), int(d.day)]

static func daily_seed(day: String = "") -> int:
	return absi(hash("exile-daily-" + (day if day != "" else today())))

## Mesma run para todo mundo no dia: bioma, 2 mods de mapa (sem os de recompensa), Tier e semente.
static func daily_config(day: String = "") -> Dictionary:
	var dd := day if day != "" else today()
	var rng := RandomNumberGenerator.new()
	rng.seed = daily_seed(dd)
	var biome: String = DB.BIOME_ORDER[rng.randi() % DB.BIOME_ORDER.size()]
	var pool: Array = DB.MAP_MODS.keys().filter(func(k): return not str(k).begins_with("r_"))
	var mods: Array = []
	while mods.size() < 2 and not pool.is_empty():
		var k: String = pool[rng.randi() % pool.size()]
		pool.erase(k)
		mods.append(k)
	return {"mode": "map", "key": DB.new_key(DAILY_TIER, biome, 1, mods), "key_index": -1, "curse": DAILY_CURSE,
		"daily": true, "daily_date": dd, "seed": daily_seed(dd)}

static func daily_score(result: Dictionary) -> int:
	return int(result.get("kills", 0)) + int(float(result.get("time", 0.0)) * 5.0) + (3000 if result.get("boss_killed", false) else 0)

static func daily_best(day: String = "") -> int:
	return int((_m().daily.get("best", {}) as Dictionary).get(day if day != "" else today(), 0))

## Dias seguidos com a diária jogada (até hoje ou ontem).
static func daily_streak() -> int:
	var best: Dictionary = _m().daily.get("best", {})
	var n := 0
	# horário local (o "hoje" da diária é o do relógio do jogador, não UTC)
	var t := Time.get_unix_time_from_system() + float(Time.get_time_zone_from_system().get("bias", 0)) * 60.0
	if not best.has(today()):
		t -= 86400.0
	while true:
		var d := Time.get_date_dict_from_unix_time(int(t))
		var key := "%04d-%02d-%02d" % [int(d.year), int(d.month), int(d.day)]
		if not best.has(key):
			break
		n += 1
		t -= 86400.0
	return n
