extends RefCounted
## Cartas de level-up (GDD §10.1): 60% do loadout, 30% pela Afinidade da árvore, 10% coringa.
## Tipos: Nível de Gema, Nova Skill, Fragmento de Suporte, Boon, Consumível.

const RARITY_W := [6.0, 3.0, 1.3]
const BOON_RARITY_NAMES := ["Comum", "Raro", "Épico"]
const BOON_RARITY_COLORS := [Color(0.8, 0.8, 0.82), Color(0.45, 0.6, 1.0), Color(0.8, 0.45, 1.0)]
const ELEMENT_AFFS := ["fire", "cold", "lightning", "phys", "minion", "projectile", "crit", "area"]

var run

func _init(run_ref) -> void:
	run = run_ref

## Texto dos marcos de nível de uma gema (ex.: "+1 projétil").
static func milestone_text(gem_id: String, level: int) -> String:
	var g: Dictionary = DB.GEMS[gem_id]
	var lvd: Dictionary = g.get("lv", {})
	var d: Dictionary = {}
	for k in lvd:
		if int(k) == level:
			d = lvd[k]
	if d.is_empty():
		return ""
	var unit := "projétil"
	match g.type:
		"orbital":
			unit = "lâmina"
		"minion":
			unit = "lacaio"
		"trap":
			unit = "armadilha"
		"totem":
			unit = "totem"
		"zone":
			unit = "zona"
		"mark":
			unit = "marca"
		"cyclone":
			unit = "tornado"
		"chain":
			unit = "raio"
		"fissure":
			unit = "fissura"
		"hammers":
			unit = "martelo"
		"bouncer":
			unit = "escudo"
		"atotem", "ballista":
			unit = "totem"
		"sticky", "splitshot":
			unit = "flecha"
		"pods":
			unit = "semente"
		"spear":
			unit = "lança"
		"gas":
			unit = "granada"
		"boomerang":
			unit = "lâmina"
		"spark":
			unit = "faísca"
		"orb":
			unit = "orbe"
		"frostbomb":
			unit = "bomba"
		"contagion":
			unit = "alvo"
		"detonate":
			unit = "cadáver"
		"spirits":
			unit = "espírito"
	var parts: Array = []
	for key in d:
		var v: float = float(d[key])
		match key:
			"count":
				parts.append("+%d %s" % [int(v), unit])
			"pierce":
				parts.append("+%d perfuração" % int(v))
			"chain":
				parts.append("+%d saltos" % int(v))
			"area":
				parts.append("+%d%% área" % int(round(v * 100.0)))
			"cd":
				parts.append("ciclo %d%% mais rápido" % int(round((1.0 - v) * 100.0)))
			"duration":
				parts.append("+%d%% duração" % int(round(v * 100.0)))
			"power":
				parts.append("+%d%% dano em marcados" % int(round(v * 100.0)))
	return ", ".join(parts)

func _skill_tags() -> Dictionary:
	var tags := {}
	for s in run.skills.slots:
		var g: Dictionary = DB.GEMS[s.gem]
		for t in g.tags:
			tags[t] = true
		tags[g.dtype] = true
	return tags

func _gem_cards() -> Array:
	var out: Array = []
	for s in run.skills.slots:
		if int(s.level) >= DB.GEM_MAX_LEVEL:
			continue
		var nl := int(s.level) + 1
		var w := 10.0
		# começo da run: subir a gema é o que dá a sensação de poder (antes os bônus diluíam as cartas)
		if int(run.level) <= 12:
			w *= 2.6
		elif int(run.level) <= 24:
			w *= 1.5
		var recipe: String = run.skills.recipe_for(s)
		if recipe != "" and int(s.level) >= 4:
			w *= 2.2
		var ms := milestone_text(s.gem, nl)
		var desc := "Nível %d → %d  (+22%% dano base)" % [int(s.level), nl]
		if ms != "":
			desc += "\nMarco: " + ms
		if nl == DB.GEM_MAX_LEVEL:
			desc += "\nNível máximo: elegível para Evolução" + (" — receita montada!" if recipe != "" else " (faltam os 2 suportes da receita)")
		out.append({"id": "gem:" + s.gem, "kind": "gem", "slot": s.idx, "w": w, "title": run.skills.skill_name(s),
			"tag": "Nível de Gema", "desc": desc, "color": DB.ATTR_COLORS[DB.GEMS[s.gem].attr]})
	return out

func _new_skill_cards() -> Array:
	var out: Array = []
	if run.skills.slots.size() >= GameState.SKILL_SLOTS:
		return out
	for gid in run.gem_bag:
		if run.skills.has_gem(gid) or not DB.GEMS.has(gid):
			continue
		var g: Dictionary = DB.GEMS[gid]
		var nw := 9.0 if run.skills.slots.size() >= 2 else 16.0
		out.append({"id": "new:" + gid, "kind": "new", "gem": gid, "w": nw, "title": g.name, "tag": "Nova Skill",
			"desc": g.desc + "\nEntra num slot livre (da sua Bolsa de Gemas).", "color": DB.ATTR_COLORS[g.attr]})
	return out

## Slot de skill pelo idx: gema (skills.slots) ou Habilidade de Item (skills.items.slots, GDD §9.8).
func _slot_by_idx(idx: int) -> Dictionary:
	for s in run.skills.slots + run.skills.items.slots:
		if int(s.idx) == idx:
			return s
	return {}

func _fragment_cards() -> Array:
	var out: Array = []
	for s in run.skills.slots + run.skills.items.slots:
		if run.skills.free_sockets(s) <= 0:
			continue
		var is_item: bool = s.has("item_skill")
		var g: Dictionary = run.skills.gem_def(s)
		var options: Array = []
		for sid in DB.SUPPORTS:
			var sup: Dictionary = DB.SUPPORTS[sid]
			if run.skills.all_supports(s).has(sid):
				continue
			if is_item and ItemDB.ITEM_FORBIDDEN_SUPPORTS.has(sid):
				continue   # suportes de gatilho não entram em Habilidades de Item
			var ok: bool = (sup.req as Array).is_empty()
			for t in sup.req:
				if (g.tags as Array).has(t) or g.type == t:
					ok = true
			if ok:
				options.append(sid)
		options.shuffle()
		# suportes da receita de evolução desta skill entram primeiro (dica de receita, GDD §7.7)
		var recipe_sups: Array = []
		var recipe_evo := ""
		# Habilidades de Item (GDD §9.8) não têm receita de evolução
		if not is_item and str(s.get("evolved", "")) == "":
			for eid in DB.EVOLUTIONS:
				var e0: Dictionary = DB.EVOLUTIONS[eid]
				if e0.gem == str(s.get("gem", "")):
					recipe_sups = e0.supports
					recipe_evo = eid
		options.sort_custom(func(a, b): return recipe_sups.has(a) and not recipe_sups.has(b))
		for i in range(mini(2, options.size())):
			var sid2: String = options[i]
			var sup2: Dictionary = DB.SUPPORTS[sid2]
			var w := 4.0
			var desc: String = sup2.desc + "\nCiclo ×%.2f. Só nesta run." % float(sup2.cycle)
			var recipe := false
			if recipe_sups.has(sid2):
				recipe = true
				var have := 0
				for rs in recipe_sups:
					if run.skills.all_supports(s).has(rs):
						have += 1
				var ename: String = DB.EVOLUTIONS[recipe_evo].name
				if have + 1 >= recipe_sups.size():
					w = 12.0
					desc = "★ COMPLETA A RECEITA de %s (nível 8 + Relíquia)\n" % ename + desc
				else:
					w = 7.0
					desc = "Receita de %s (%d/%d com este)\n" % [ename, have + 1, recipe_sups.size()] + desc
			out.append({"id": "frag:%d:%s" % [s.idx, sid2], "kind": "frag", "slot": s.idx, "support": sid2, "w": w,
				"title": sup2.name, "tag": "Fragmento de Suporte → " + run.skills.skill_name(s),
				"desc": desc, "color": DB.ATTR_COLORS[sup2.attr], "recipe": recipe})
	return out

func _boon_cards(mode: String) -> Array:
	var out: Array = []
	var tags := _skill_tags()
	var aff: Dictionary = run.affinity
	for bid in DB.BOONS:
		var b: Dictionary = DB.BOONS[bid]
		var lvl: int = run.boons.get(bid, 0)
		if lvl >= int(b.max):
			continue
		var a: String = b.aff
		var matches_loadout: bool = tags.has(a) or (a == "es" and run.player.max_es > 0.0)
		var aff_n: float = float(aff.get(a, 0))
		var w: float = RARITY_W[int(b.rarity)]
		if lvl > 0:
			w *= 1.4       # já escolhido: tende a reaparecer (build coerente)
		if ELEMENT_AFFS.has(a) and not matches_loadout:
			w *= 0.12      # boon de um tema que o build não usa
		match mode:
			"loadout":
				if not matches_loadout and a != "generic" and a != "defense" and a != "mobility":
					continue
				if matches_loadout:
					w *= 2.0
			"affinity":
				if aff_n <= 0.0:
					continue
				w *= 1.0 + 0.5 * aff_n
		var mods_txt: Array = []
		for m in b.mods:
			mods_txt.append(DB.mod_text(m))
		out.append({"id": "boon:" + bid, "kind": "boon", "boon": bid, "w": w, "title": b.name,
			"tag": "Boon %s · Nv %d → %d" % [BOON_RARITY_NAMES[int(b.rarity)], lvl, lvl + 1],
			"desc": "\n".join(mods_txt), "color": BOON_RARITY_COLORS[int(b.rarity)]})
	return out

func _consumable_cards() -> Array:
	var hurt: bool = run.player.life < run.player.max_life * 0.6
	return [
		{"id": "use:heal", "kind": "use", "use": "heal", "w": 7.0 if hurt else 1.5, "title": "Poção Rubra", "tag": "Consumível",
			"desc": "Cura 60% da Vida e recarrega 1 frasco.", "color": Color(0.9, 0.3, 0.3)},
		{"id": "use:vacuum", "kind": "use", "use": "vacuum", "w": 1.5, "title": "Ímã de Almas", "tag": "Consumível",
			"desc": "Todo o XP e loot do mapa voam até você.", "color": Color(0.4, 0.9, 0.8)},
		{"id": "use:bomb", "kind": "use", "use": "bomb", "w": 1.5, "title": "Bomba de Cinzas", "tag": "Consumível",
			"desc": "Causa dano massivo a todos os inimigos próximos.", "color": Color(1.0, 0.6, 0.2)},
	]

func _pick(pool: Array, taken: Dictionary) -> Dictionary:
	var total := 0.0
	var valid: Array = []
	for c in pool:
		if taken.has(c.id) or run.banished.has(c.id):
			continue
		valid.append(c)
		total += float(c.w)
	if valid.is_empty():
		return {}
	var r: float = run.rng.randf() * total
	for c in valid:
		r -= float(c.w)
		if r <= 0.0:
			return c
	return valid[valid.size() - 1]

func generate(n: int) -> Array:
	var loadout: Array = _gem_cards() + _new_skill_cards() + _fragment_cards() + _boon_cards("loadout")
	var affinity: Array = _boon_cards("affinity")
	var wild: Array = _boon_cards("any") + _consumable_cards() + _fragment_cards()
	var out: Array = []
	var taken := {}
	# segunda skill garantida: do nível 5 em diante, com 1 skill só, uma das cartas é "Nova Skill"
	if int(run.level) >= 5 and run.skills.slots.size() < 2:
		var news := _new_skill_cards()
		if not news.is_empty():
			var c0 := _pick(news, taken)
			if not c0.is_empty():
				taken[c0.id] = true
				out.append(c0)
	for i in range(n - out.size()):
		var roll: float = run.rng.randf()
		var c := {}
		if roll < 0.6:
			c = _pick(loadout, taken)
		elif roll < 0.9:
			c = _pick(affinity, taken)
		if c.is_empty():
			c = _pick(wild, taken)
		if c.is_empty():
			c = _pick(loadout, taken)
		if c.is_empty():
			break
		taken[c.id] = true
		out.append(c)
	return out

func apply(card: Dictionary) -> void:
	match card.kind:
		"gem":
			var s: Dictionary = run.skills.slots[card.slot]
			s.level = int(s.level) + 1
		"new":
			var gid: String = card.gem
			run.skills.add_skill(gid, [], GameState.gem_sockets(gid), GameState.gem_quality(gid))
		"frag":
			var s2: Dictionary = _slot_by_idx(int(card.slot))
			if not s2.is_empty() and run.skills.free_sockets(s2) > 0:
				(s2.supports as Array).append(card.support)
				if s2.has("item_skill"):
					s2.c_t = 0.0   # Habilidade de Item: refaz o snapshot com o suporte novo
		"boon":
			run.boons[card.boon] = int(run.boons.get(card.boon, 0)) + 1
			run.rebuild_stats()
		"use":
			match card.use:
				"heal":
					run.player.heal(run.player.max_life * 0.6)
					run.player.flask_charges = mini(run.player.flask_max, run.player.flask_charges + 1)
				"vacuum":
					run.horde.VacuumAll()
				"bomb":
					var p: Vector2 = run.player.pos
					run.horde.SetHit(250.0 + 60.0 * run.level, 1, 0.0, 1.0, 1.0, 6.0, 14, 0.0, 0.0, false)
					run.horde.HitCircle(p.x, p.y, 22.0)
					run.fx.ring(p.x, p.y, 22.0, Color(1.0, 0.6, 0.2), 0.6, 0.3)
					run.vfx.explosion("nuke", p.x, p.y, 1.3)

## 3 Boons grandes do Altar.
func altar_options() -> Array:
	var ids: Array = []
	for id in DB.ALTAR_BOONS:
		if not run.altar_taken.has(id):
			ids.append(id)
	ids.shuffle()
	var out: Array = []
	for i in range(mini(3, ids.size())):
		var b: Dictionary = DB.ALTAR_BOONS[ids[i]]
		out.append({"id": "altar:" + ids[i], "kind": "altar", "altar": ids[i], "title": b.name, "tag": "Boon do Altar",
			"desc": b.desc, "color": UIKit.ACCENT})
	return out
