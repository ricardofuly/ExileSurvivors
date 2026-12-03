extends Node
## Teste headless da itemização e das telas Personagem / Bancada / Mercador.
## Rodar: godot --headless --path . res://tests/test_items.tscn
## Imprime "TEST ITEMS OK" ou a lista de erros. Nunca grava no save do usuário (GameState.no_save).

const ILVLS := [1, 5, 9, 10, 21, 22, 35, 36, 49, 50, 60]

var errors: Array[String] = []
var checks := 0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	GameState.no_save = true
	GameState.new_game()
	rng.seed = 20261113
	GameState.rng.seed = 987654321

	_test_data()
	_test_generation()
	_test_rarity_roll()
	_test_currencies()
	_test_selo()
	_test_fortuna()
	_test_bench()
	_test_misc()
	_test_build_stats()
	await _test_screens()

	if errors.is_empty():
		print("TEST ITEMS OK (%d verificações)" % checks)
	else:
		print("TEST ITEMS FALHOU: %d erro(s) em %d verificações" % [errors.size(), checks])
		for i in range(mini(errors.size(), 40)):
			print("  - " + errors[i])
	get_tree().quit(0 if errors.is_empty() else 1)

func _check(cond: bool, msg: String) -> bool:
	checks += 1
	if not cond:
		errors.append(msg)
	return cond

# ------------------------------------------------------------------ dados
func _valid_stat(stat: String) -> bool:
	return DB.STATS.has(stat) and str(DB.STATS[stat].fmt) != "flag" and not stat.begins_with("ks_") and not stat.begins_with("asc_")

func _test_data() -> void:
	_check(ItemDB.AFFIXES.size() >= 40, "poucos afixos: %d" % ItemDB.AFFIXES.size())
	_check(ItemDB.UNIQUES.size() >= 8, "poucos únicos: %d" % ItemDB.UNIQUES.size())
	_check(ItemDB.bases_for("weapon").size() == 5, "devem existir 5 tipos de arma")
	_check(ItemDB.bases_for("flask2").size() == 3, "devem existir 3 frascos utilitários")
	for slot in ItemDB.SLOTS:
		_check(not ItemDB.bases_for(slot).is_empty(), "slot sem base: %s" % slot)
		_check(ItemDB.SLOT_WEIGHTS.has(slot) and ItemDB.SLOT_LABELS.has(slot), "slot sem peso/rótulo: %s" % slot)
		for ilvl in [1, 60]:
			var np := 0
			var ns := 0
			for id in ItemDB.AFFIXES:
				var def: Dictionary = ItemDB.AFFIXES[id]
				if def.slots.has(slot) and not ItemDB.available_tiers(def, ilvl).is_empty():
					if def.type == "prefix":
						np += 1
					else:
						ns += 1
			_check(np >= 3 and ns >= 3, "slot %s no ilvl %d tem pool pequeno (%d prefixos, %d sufixos)" % [slot, ilvl, np, ns])
	for id in ItemDB.BASES:
		var b: Dictionary = ItemDB.BASES[id]
		_check(ItemDB.SLOTS.has(b.slot), "base %s com slot inválido" % id)
		for imp in b.implicit:
			_check(_valid_stat(imp.stat), "base %s: stat de implícito inválido %s" % [id, imp.stat])
		for m in b.get("flask_mods", []):
			_check(_valid_stat(m.stat), "base %s: stat de flask_mods inválido %s" % [id, m.stat])
		if b.slot == "flask2":
			_check(b.has("flask_mods") and float(b.get("flask_duration", 0.0)) > 0.0, "flask2 %s sem efeito/duração" % id)
		if b.slot == "flask1":
			var has_fl := false
			for imp in b.implicit:
				if imp.stat == "flask_charges" or imp.stat == "flask_heal":
					has_fl = true
			_check(has_fl, "flask1 %s sem implícito de frasco" % id)
	for id in ItemDB.AFFIXES:
		var def: Dictionary = ItemDB.AFFIXES[id]
		_check(_valid_stat(def.stat), "afixo %s: stat inválido %s" % [id, def.stat])
		_check(def.type == "prefix" or def.type == "suffix", "afixo %s: tipo inválido" % id)
		_check(["flat", "inc", "more"].has(def.kind), "afixo %s: kind inválido" % id)
		_check(def.t.size() == 5, "afixo %s: precisa de 5 entradas de tier" % id)
		_check(float(def.w) > 0.0, "afixo %s: peso inválido" % id)
		for s in def.slots:
			_check(ItemDB.SLOTS.has(s), "afixo %s: slot inválido %s" % [id, s])
		var prev_max := -1.0
		var any_tier := false
		for tier in [5, 4, 3, 2, 1]:
			var r: Array = ItemDB.tier_range(def, tier)
			if r.is_empty():
				continue
			any_tier = true
			_check(float(r[0]) <= float(r[1]), "afixo %s T%d: min > max" % [id, tier])
			_check(float(r[0]) >= prev_max, "afixo %s T%d: faixa não cresce com o tier" % [id, tier])
			prev_max = float(r[1])
		_check(any_tier, "afixo %s sem nenhum tier" % id)
	for uid in ItemDB.UNIQUES:
		var u: Dictionary = ItemDB.UNIQUES[uid]
		_check(ItemDB.BASES.has(u.base), "único %s: base inexistente" % uid)
		_check(u.mods.size() >= 2, "único %s: poucos mods" % uid)
		for m in u.mods:
			_check(_valid_stat(m.stat), "único %s: stat inválido %s" % [uid, m.stat])
	for cid in ItemDB.CLASS_WEAPON:
		_check(DB.CLASSES.has(cid) and ItemDB.BASES.has(ItemDB.CLASS_WEAPON[cid]), "CLASS_WEAPON inválido: %s" % cid)
	for cid in Items.ITEM_CURRENCIES:
		_check(DB.CURRENCIES.has(cid), "moeda de item inexistente no DB: %s" % cid)

# ------------------------------------------------------------------ invariantes de item
func _validate(item: Dictionary, ctx: String) -> void:
	for k in ["base", "slot", "name", "rarity", "ilvl", "implicit", "affixes"]:
		if not _check(item.has(k), "%s: item sem a chave %s" % [ctx, k]):
			return
	var slot := str(item.slot)
	var r := int(item.rarity)
	var ilvl := int(item.ilvl)
	_check(ItemDB.SLOTS.has(slot), "%s: slot inválido %s" % [ctx, slot])
	_check(ItemDB.BASES.has(item.base) and str(ItemDB.BASES[item.base].slot) == slot, "%s: base não bate com o slot" % ctx)
	_check(r >= 0 and r <= 3, "%s: raridade inválida" % ctx)
	_check(str(item.name) != "", "%s: nome vazio" % ctx)
	var c := Items.affix_counts(item)
	_check(int(c[0]) <= int(Items.MAX_PREFIX[r]), "%s: prefixos demais (%d) para raridade %d" % [ctx, int(c[0]), r])
	_check(int(c[1]) <= int(Items.MAX_SUFFIX[r]), "%s: sufixos demais (%d) para raridade %d" % [ctx, int(c[1]), r])
	if r == 3:
		_check(ItemDB.UNIQUES.has(item.get("unique", "")), "%s: Único sem id válido" % ctx)
	else:
		_check(not item.has("unique"), "%s: item não-Único com chave unique" % ctx)
	var seen := {}
	var seen_suffix := false
	var locks := 0
	var benches := 0
	for a in item.affixes:
		var id := str(a.get("id", ""))
		if not _check(ItemDB.AFFIXES.has(id), "%s: afixo desconhecido %s" % [ctx, id]):
			continue
		var def: Dictionary = ItemDB.AFFIXES[id]
		_check(not seen.has(id), "%s: afixo repetido %s" % [ctx, id])
		seen[id] = true
		_check(str(a.type) == str(def.type), "%s: tipo do afixo %s não bate" % [ctx, id])
		_check(def.slots.has(slot), "%s: afixo %s não é permitido em %s" % [ctx, id, slot])
		var tier := int(a.tier)
		_check(ItemDB.tier_available(def, tier, ilvl), "%s: afixo %s T%d indisponível no ilvl %d" % [ctx, id, tier, ilvl])
		var rg: Array = ItemDB.tier_range(def, tier)
		if not rg.is_empty():
			var shown := float(a.value) / ItemDB.scale_of(str(def.kind))
			_check(shown >= float(rg[0]) - 0.001 and shown <= float(rg[1]) + 0.001, "%s: afixo %s T%d fora da faixa (%s)" % [ctx, id, tier, str(shown)])
		_check(typeof(a.get("locked")) == TYPE_BOOL, "%s: afixo %s sem 'locked' bool" % [ctx, id])
		if str(a.type) == "suffix":
			seen_suffix = true
		else:
			_check(not seen_suffix, "%s: afixos fora de ordem (prefixo depois de sufixo)" % ctx)
		if bool(a.get("locked", false)):
			locks += 1
		if bool(a.get("bench", false)):
			benches += 1
	_check(locks <= 1, "%s: mais de um afixo travado" % ctx)
	_check(benches <= 1, "%s: mais de um afixo de bancada" % ctx)
	for m in Items.item_mods(item):
		_check(_valid_stat(str(m.stat)), "%s: mod com stat inválido %s" % [ctx, str(m.stat)])
		_check(["flat", "inc", "more"].has(m.kind), "%s: mod com kind inválido" % ctx)
		_check(typeof(m.value) == TYPE_FLOAT and is_finite(m.value), "%s: valor de mod não numérico" % ctx)
	if slot == "flask2":
		var fx := Items.flask_effect(item)
		_check(not fx.mods.is_empty() and float(fx.duration) > 0.0, "%s: flask2 sem efeito temporário" % ctx)
		for m in fx.mods:
			_check(_valid_stat(str(m.stat)), "%s: flask_mods com stat inválido" % ctx)
	else:
		_check(not item.has("flask_mods"), "%s: flask_mods fora de flask2" % ctx)
	_check(Items.sell_value(item) >= 1, "%s: valor de venda < 1" % ctx)
	_check(Items.tooltip_bbcode(item).length() > 20, "%s: tooltip vazio" % ctx)

func _mods_key(item: Dictionary) -> String:
	var parts := PackedStringArray()
	for m in Items.item_mods(item):
		parts.append("%s|%s|%.4f" % [m.stat, m.kind, float(m.value)])
	return ";".join(parts)

func _roundtrip(item: Dictionary, ctx: String) -> void:
	var txt := JSON.stringify(item)
	var parsed = JSON.parse_string(txt)
	if not _check(typeof(parsed) == TYPE_DICTIONARY, "%s: JSON não voltou como dicionário" % ctx):
		return
	_check(_mods_key(parsed) == _mods_key(item), "%s: mods mudaram no round-trip de JSON" % ctx)
	# mesma normalização do save (floats inteiros viram int)
	var fixed: Dictionary = GameState._fix_types(JSON.parse_string(txt))
	_check(_mods_key(fixed) == _mods_key(item), "%s: mods mudaram depois de _fix_types" % ctx)
	_check(Items.tooltip_bbcode(fixed) == Items.tooltip_bbcode(item), "%s: tooltip mudou depois do save" % ctx)
	_check(Items.sell_value(fixed) == Items.sell_value(item), "%s: valor de venda mudou depois do save" % ctx)
	_validate_loaded(fixed, ctx)

## Depois do save os números podem ser int: o código precisa continuar funcionando (inclusive crafting).
func _validate_loaded(item: Dictionary, ctx: String) -> void:
	for cid in ["divindade", "lapidar", "anulacao", "ruptura", "centelha", "brasa"]:
		var copy: Dictionary = item.duplicate(true)
		Items.apply_currency(copy, cid, rng)
		_validate(copy, ctx + " (carregado+" + cid + ")")
	Items.bench_options(item)
	Items.compare_bbcode(item, null)

# ------------------------------------------------------------------ geração
func _test_generation() -> void:
	var n := 0
	var slots: Array = [""]
	slots.append_array(ItemDB.SLOTS)
	slots.append_array(["ring1", "ring2"])
	for ilvl in ILVLS:
		for rarity in range(4):
			for slot in slots:
				for rep in range(5):
					var it := Items.generate(ilvl, rarity, slot, rng)
					n += 1
					var ctx := "generate(%d,%d,'%s')" % [ilvl, rarity, slot]
					if not _check(not it.is_empty(), ctx + ": item vazio"):
						continue
					_validate(it, ctx)
					_check(int(it.ilvl) == ilvl, ctx + ": ilvl errado")
					if slot != "":
						_check(str(it.slot) == Items.norm_slot(slot), ctx + ": slot errado (%s)" % str(it.slot))
					var has_unique := not ItemDB.uniques_for(str(it.slot)).is_empty()
					if rarity == 3 and slot != "":
						_check(int(it.rarity) == (3 if has_unique else 2), ctx + ": Único/fallback errado")
					elif rarity == 3:
						_check(int(it.rarity) == 3, ctx + ": slot aleatório deveria dar Único")
					else:
						_check(int(it.rarity) == rarity, ctx + ": raridade errada")
					match int(it.rarity):
						0, 3:
							_check(it.affixes.is_empty(), ctx + ": Normal/Único com afixos")
						1:
							_check(it.affixes.size() >= 1 and it.affixes.size() <= 2, ctx + ": Mágico com %d afixos" % it.affixes.size())
						2:
							_check(it.affixes.size() >= 4 and it.affixes.size() <= 6, ctx + ": Raro com %d afixos" % it.affixes.size())
					if rep == 0:
						_roundtrip(it, ctx)
	_check(n >= 2000, "poucos itens gerados: %d" % n)
	# rng null usa GameState.rng
	var it2 := Items.generate(12, 2)
	_validate(it2, "generate sem rng")
	# gating de tier: no ilvl 1 só T5
	for i in range(200):
		var low := Items.generate(1, 2, "", rng)
		for a in low.affixes:
			_check(int(a.tier) == 5, "ilvl 1 gerou tier %d" % int(a.tier))
	# no ilvl 50+ aparecem T1
	var t1 := 0
	for i in range(300):
		for a in Items.generate(55, 2, "", rng).affixes:
			if int(a.tier) == 1:
				t1 += 1
	_check(t1 > 0, "ilvl 55 nunca gerou T1")
	# make por base (kit de classe)
	for cid in ItemDB.CLASS_WEAPON:
		var w := Items.make(ItemDB.CLASS_WEAPON[cid], 1, 0, rng)
		_check(str(w.get("base", "")) == ItemDB.CLASS_WEAPON[cid] and int(w.rarity) == 0, "make() da arma de classe falhou: %s" % cid)
	_check(Items.make("nao_existe", 1, 0, rng).is_empty(), "make() com base inválida deveria devolver {}")
	# todo Único gera e valida
	for uid in ItemDB.UNIQUES:
		var u := Items.make_unique(uid, 30)
		_validate(u, "make_unique(%s)" % uid)
		_check(Items.item_mods(u).size() >= ItemDB.UNIQUES[uid].mods.size(), "único %s sem mods fixos" % uid)
		_roundtrip(u, "único %s" % uid)
	# implícitos escalam com ilvl
	var lo := Items.make("plate", 1, 0, rng)
	var hi := Items.make("plate", 50, 0, rng)
	_check(float(hi.implicit[0].value) > float(lo.implicit[0].value), "implícito não escala com ilvl")

func _test_rarity_roll() -> void:
	var counts := [0, 0, 0, 0]
	var total := 40000
	for i in range(total):
		counts[Items.roll_rarity(0.0, rng)] += 1
	_check(absf(counts[0] / float(total) - 0.55) < 0.02, "roll_rarity: Normal fora de ~55%% (%d)" % counts[0])
	_check(absf(counts[1] / float(total) - 0.36) < 0.02, "roll_rarity: Mágico fora de ~36%% (%d)" % counts[1])
	_check(absf(counts[2] / float(total) - 0.085) < 0.012, "roll_rarity: Raro fora de ~8,5%% (%d)" % counts[2])
	_check(absf(counts[3] / float(total) - 0.005) < 0.004, "roll_rarity: Único fora de ~0,5%% (%d)" % counts[3])
	var boosted := [0, 0, 0, 0]
	for i in range(total):
		boosted[Items.roll_rarity(1.0, rng)] += 1
	_check(boosted[0] < counts[0] and boosted[1] > counts[1] and boosted[2] > counts[2] and boosted[3] > counts[3], "roll_rarity: bônus não aumentou Mágico/Raro/Único")
	var r := Items.roll_rarity(0.3)
	_check(r >= 0 and r <= 3, "roll_rarity sem rng fora de 0..3")
	_check(Items.roll_rarity(-5.0, rng) >= 0, "roll_rarity com bônus negativo quebrou")

# ------------------------------------------------------------------ moedas
func _snapshot(item: Dictionary) -> String:
	return JSON.stringify(item)

func _apply_fail(item: Dictionary, cid: String, ctx: String) -> void:
	var before := _snapshot(item)
	var res := Items.apply_currency(item, cid, rng)
	_check(not bool(res.ok), "%s: %s deveria falhar" % [ctx, cid])
	_check(str(res.msg) != "", "%s: %s falhou sem mensagem" % [ctx, cid])
	_check(_snapshot(item) == before, "%s: %s falhou mas alterou o item" % [ctx, cid])
	_check(Items.can_apply(item, cid) != "", "%s: can_apply(%s) deveria dar motivo" % [ctx, cid])

func _apply_ok(item: Dictionary, cid: String, ctx: String) -> Dictionary:
	_check(Items.can_apply(item, cid) == "", "%s: can_apply(%s) deveria permitir: %s" % [ctx, cid, Items.can_apply(item, cid)])
	var res := Items.apply_currency(item, cid, rng)
	_check(bool(res.ok), "%s: %s deveria funcionar: %s" % [ctx, cid, str(res.get("msg", ""))])
	_check(res.has("msg") and res.has("destroyed"), "%s: resultado de %s incompleto" % [ctx, cid])
	if not bool(res.get("destroyed", false)):
		_validate(item, "%s após %s" % [ctx, cid])
	return res

func _test_currencies() -> void:
	for i in range(400):
		var ilvl: int = ILVLS[i % ILVLS.size()]
		var ctx := "craft#%d ilvl %d" % [i, ilvl]
		var it := Items.generate(ilvl, 0, "", rng)
		# Normal: só centelha (e fortuna) se aplicam
		for cid in ["brasa", "lapidar", "ruptura", "anulacao", "divindade", "selo", "vinculo", "cinzel", "fragmentos", "xyz"]:
			_apply_fail(it, cid, ctx + " Normal")
		_check(not bool(Items.lock_affix(it, 0).ok), ctx + ": selo em Normal deveria falhar")
		# centelha
		_apply_ok(it, "centelha", ctx)
		_check(int(it.rarity) == 1 and it.affixes.size() >= 1 and it.affixes.size() <= 2, ctx + ": centelha não gerou Mágico válido")
		for cid in ["centelha", "ruptura", "fortuna"]:
			_apply_fail(it, cid, ctx + " Mágico")
		# lapidar em Mágico
		if it.affixes.size() == 2:
			_apply_fail(it, "lapidar", ctx + " Mágico cheio")
		else:
			_apply_ok(it, "lapidar", ctx)
			_check(it.affixes.size() == 2, ctx + ": lapidar não adicionou afixo no Mágico")
			_apply_fail(it, "lapidar", ctx + " Mágico cheio")
		# divindade mantém ids/tiers
		var ids_before := _ids_tiers(it)
		if Items.can_apply(it, "divindade") == "":
			_apply_ok(it, "divindade", ctx)
			_check(_ids_tiers(it) == ids_before, ctx + ": divindade mudou ids/tiers")
		# brasa
		var n_before: int = it.affixes.size()
		_apply_ok(it, "brasa", ctx)
		_check(int(it.rarity) == 2, ctx + ": brasa não gerou Raro")
		_check(it.affixes.size() == n_before + 1, ctx + ": brasa deveria adicionar 1 afixo")
		for cid in ["centelha", "brasa", "fortuna"]:
			_apply_fail(it, cid, ctx + " Raro")
		# lapidar até encher
		var guard := 0
		while Items.can_apply(it, "lapidar") == "" and guard < 10:
			guard += 1
			var sz: int = it.affixes.size()
			_apply_ok(it, "lapidar", ctx)
			_check(it.affixes.size() == sz + 1, ctx + ": lapidar não adicionou afixo no Raro")
		_check(it.affixes.size() == 6, ctx + ": Raro deveria encher com 6 afixos (tem %d)" % it.affixes.size())
		_apply_fail(it, "lapidar", ctx + " Raro cheio")
		# ruptura
		for k in range(3):
			_apply_ok(it, "ruptura", ctx)
			_check(int(it.rarity) == 2 and it.affixes.size() >= 4 and it.affixes.size() <= 6, ctx + ": ruptura gerou %d afixos" % it.affixes.size())
		# divindade no Raro
		ids_before = _ids_tiers(it)
		_apply_ok(it, "divindade", ctx)
		_check(_ids_tiers(it) == ids_before, ctx + ": divindade mudou ids/tiers do Raro")
		# anulação até esvaziar
		while not it.affixes.is_empty():
			var sz2: int = it.affixes.size()
			_apply_ok(it, "anulacao", ctx)
			_check(it.affixes.size() == sz2 - 1, ctx + ": anulação não removeu exatamente 1 afixo")
		_apply_fail(it, "anulacao", ctx + " sem afixos")
		_apply_fail(it, "divindade", ctx + " sem afixos")
		_check(int(it.rarity) == 2, ctx + ": anulação não deveria mudar a raridade")
		# Raro vazio ainda aceita lapidar e ruptura
		_apply_ok(it, "lapidar", ctx)
		_apply_ok(it, "ruptura", ctx)
	# Únicos não são modificáveis
	var u := Items.generate(40, 3, "weapon", rng)
	for cid in Items.ITEM_CURRENCIES:
		_apply_fail(u, cid, "Único")
	_check(not bool(Items.lock_affix(u, 0).ok), "selo em Único deveria falhar")
	_check(Items.can_apply({}, "centelha") != "", "can_apply com item vazio deveria dar motivo")

func _ids_tiers(item: Dictionary) -> String:
	var parts := PackedStringArray()
	for a in item.affixes:
		parts.append("%s:%d" % [str(a.id), int(a.tier)])
	return ",".join(parts)

func _find_affix(item: Dictionary, id: String) -> Dictionary:
	for a in item.affixes:
		if str(a.id) == id:
			return a
	return {}

func _test_selo() -> void:
	for i in range(300):
		var ilvl: int = ILVLS[i % ILVLS.size()]
		var ctx := "selo#%d" % i
		var it := Items.generate(ilvl, 2, "", rng)
		var idx: int = rng.randi() % it.affixes.size()
		var id := str(it.affixes[idx].id)
		var tier := int(it.affixes[idx].tier)
		var value := float(it.affixes[idx].value)
		_check(not bool(Items.lock_affix(it, 99).ok), ctx + ": índice inválido deveria falhar")
		_check(not bool(Items.lock_affix(it, -1).ok), ctx + ": índice negativo deveria falhar")
		var res := Items.lock_affix(it, idx)
		_check(bool(res.ok), ctx + ": lock_affix falhou: " + str(res.msg))
		_check(bool(it.affixes[idx].locked), ctx + ": afixo não ficou travado")
		_check(Items.locked_index(it) == idx, ctx + ": locked_index errado")
		_check(Items.tooltip_bbcode(it).contains("TRAVADO"), ctx + ": tooltip não marca o travado")
		_check(not bool(Items.lock_affix(it, (idx + 1) % it.affixes.size()).ok), ctx + ": segunda trava deveria falhar")
		_apply_fail(it, "selo", ctx)
		if i % 2 == 0:
			# Ruptura: o travado sobrevive intacto e a trava é consumida
			_apply_ok(it, "ruptura", ctx)
			var kept := _find_affix(it, id)
			if _check(not kept.is_empty(), ctx + ": ruptura removeu o afixo travado"):
				_check(int(kept.tier) == tier and is_equal_approx(float(kept.value), value), ctx + ": ruptura alterou o afixo travado")
				_check(not bool(kept.locked), ctx + ": trava não foi consumida pela ruptura")
			_check(Items.locked_index(it) == -1, ctx + ": sobrou trava depois da ruptura")
			# sem trava, alguma ruptura acaba trocando o afixo
		else:
			# Anulação: nunca remove o travado; a trava é consumida
			var sz: int = it.affixes.size()
			_apply_ok(it, "anulacao", ctx)
			_check(it.affixes.size() == sz - 1, ctx + ": anulação com trava não removeu 1 afixo")
			var kept2 := _find_affix(it, id)
			if _check(not kept2.is_empty(), ctx + ": anulação removeu o afixo travado"):
				_check(is_equal_approx(float(kept2.value), value), ctx + ": anulação alterou o afixo travado")
			_check(Items.locked_index(it) == -1, ctx + ": trava não foi consumida pela anulação")
		# divindade não mexe na trava
		var it2 := Items.generate(ilvl, 2, "", rng)
		Items.lock_affix(it2, 0)
		Items.apply_currency(it2, "divindade", rng)
		_check(Items.locked_index(it2) == 0, ctx + ": divindade não deveria consumir a trava")
	# Mágico com 1 afixo travado: anulação não tem o que remover
	var m := Items.generate(20, 1, "armor", rng)
	while m.affixes.size() > 1:
		Items.apply_currency(m, "anulacao", rng)
	_check(bool(Items.lock_affix(m, 0).ok), "selo em Mágico de 1 afixo falhou")
	_apply_fail(m, "anulacao", "Mágico só com afixo travado")
	_check(Items.locked_index(m) == 0, "anulação falha não deveria consumir a trava")

func _test_fortuna() -> void:
	var uniques := 0
	var destroyed := 0
	var total := 600
	for i in range(total):
		var it := Items.generate(ILVLS[i % ILVLS.size()], 0, "", rng)
		var slot := str(it.slot)
		var ilvl := int(it.ilvl)
		if ItemDB.uniques_for(slot).is_empty():
			_apply_fail(it, "fortuna", "fortuna em " + slot)
			continue
		var res := _apply_ok(it, "fortuna", "fortuna#%d" % i)
		if bool(res.destroyed):
			destroyed += 1
		else:
			uniques += 1
			_check(int(it.rarity) == 3 and ItemDB.UNIQUES.has(it.get("unique", "")), "fortuna: resultado não é Único")
			_check(str(it.slot) == slot and int(it.ilvl) == ilvl, "fortuna: mudou slot/ilvl")
			_validate(it, "fortuna#%d único" % i)
	_check(uniques > 0 and destroyed > 0, "fortuna: precisa dar os dois resultados (únicos %d, destruídos %d)" % [uniques, destroyed])
	var frac := uniques / float(maxi(1, uniques + destroyed))
	_check(absf(frac - Items.FORTUNA_CHANCE) < 0.08, "fortuna: taxa de sucesso %.2f longe de %.2f" % [frac, Items.FORTUNA_CHANCE])
	# mesma base tem prioridade
	var hits := 0
	for i in range(200):
		var d := Items.make("dagger", 20, 0, rng)
		var res2 := Items.apply_currency(d, "fortuna", rng)
		if bool(res2.ok) and not bool(res2.destroyed):
			hits += 1
			_check(str(d.base) == "dagger", "fortuna: Adaga deveria virar o Único de Adaga")
	_check(hits > 0, "fortuna: nenhuma Adaga virou Único em 200 tentativas")

# ------------------------------------------------------------------ bancada
func _test_bench() -> void:
	for i in range(300):
		var ilvl: int = ILVLS[i % ILVLS.size()]
		var rarity := i % 3
		var ctx := "bancada#%d r%d ilvl %d" % [i, rarity, ilvl]
		var it := Items.generate(ilvl, rarity, "", rng)
		var opts := Items.bench_options(it)
		var open := Items._open_types(it, maxi(rarity, 1))
		if open.is_empty():
			_check(opts.is_empty(), ctx + ": item cheio não deveria ter opções")
			_check(Items.bench_block_reason(it) != "", ctx + ": item cheio deveria dar motivo")
			_check(not bool(Items.bench_add(it, "life").ok), ctx + ": bench_add em item cheio deveria falhar")
			# remover libera espaço
			var cost_r := Items.bench_remove_cost(it, 0)
			var rr := Items.bench_remove(it, 0)
			_check(bool(rr.ok) and rr.cost == cost_r and not cost_r.is_empty(), ctx + ": bench_remove falhou")
			_validate(it, ctx + " após remover")
			opts = Items.bench_options(it)
		if not _check(not opts.is_empty(), ctx + ": sem opções de bancada"):
			continue
		for o in opts:
			_check(int(o.tier) >= 4, ctx + ": opção de bancada com tier alto (T%d)" % int(o.tier))
			_check(int(o.tier) == (4 if ilvl >= 10 and not ItemDB.tier_range(ItemDB.AFFIXES[o.id], 4).is_empty() else 5), ctx + ": tier de bancada errado para o ilvl")
			_check(not Items.has_affix(it, str(o.id)), ctx + ": opção repete afixo existente")
			_check(typeof(o.cost) == TYPE_DICTIONARY and not o.cost.is_empty(), ctx + ": opção sem custo")
			for cid in o.cost:
				_check(DB.CURRENCIES.has(cid) and int(o.cost[cid]) > 0, ctx + ": custo com moeda inválida")
			_check(str(o.text) != "", ctx + ": opção sem texto")
		_check(not bool(Items.bench_add(it, "afixo_que_nao_existe").ok), ctx + ": afixo inexistente deveria falhar")
		var pick: Dictionary = opts[rng.randi() % opts.size()]
		var n_before: int = it.affixes.size()
		var res := Items.bench_add(it, str(pick.id))
		_check(bool(res.ok) and res.has("cost"), ctx + ": bench_add falhou: " + str(res.msg))
		_check(it.affixes.size() == n_before + 1, ctx + ": bench_add não adicionou")
		_check(int(it.rarity) == maxi(rarity, 1), ctx + ": raridade errada depois da bancada")
		var bi := Items.bench_index(it)
		if _check(bi >= 0, ctx + ": afixo de bancada não marcado"):
			_check(str(it.affixes[bi].id) == str(pick.id) and int(it.affixes[bi].tier) == int(pick.tier), ctx + ": afixo de bancada errado")
			_check(is_equal_approx(float(it.affixes[bi].value), float(pick.value)), ctx + ": valor de bancada não é determinístico")
		_validate(it, ctx + " após adicionar")
		_check(Items.tooltip_bbcode(it).contains("bancada"), ctx + ": tooltip não marca o afixo de bancada")
		# só 1 afixo de bancada
		_check(Items.bench_options(it).is_empty(), ctx + ": deveria bloquear segundo afixo de bancada")
		_check(not bool(Items.bench_add(it, "life").ok) and not bool(Items.bench_add(it, "res_fire").ok), ctx + ": segundo afixo de bancada deveria falhar")
		# remover o de bancada custa menos e libera a bancada
		bi = Items.bench_index(it)
		_check(Items.bench_remove_cost(it, bi) == Items.BENCH_REMOVE_OWN_COST, ctx + ": custo de remover afixo de bancada errado")
		var rr2 := Items.bench_remove(it, bi)
		_check(bool(rr2.ok), ctx + ": bench_remove do afixo de bancada falhou")
		_check(Items.bench_index(it) == -1 and it.affixes.size() == n_before, ctx + ": afixo de bancada não saiu")
		_validate(it, ctx + " após remover bancada")
		_check(not bool(Items.bench_remove(it, 99).ok), ctx + ": bench_remove com índice inválido deveria falhar")
		_roundtrip(it, ctx)
	var u := Items.generate(30, 3, "ring", rng)
	_check(Items.bench_options(u).is_empty() and not bool(Items.bench_add(u, "life").ok) and not bool(Items.bench_remove(u, 0).ok), "bancada não deveria funcionar em Único")
	# custos
	_check(Items.cost_text({"lapidar": 2, "brasa": 1}) == "2 Lapidar + 1 Brasa", "cost_text errado: " + Items.cost_text({"lapidar": 2, "brasa": 1}))
	GameState.data.currencies.lapidar = 2
	GameState.data.currencies.brasa = 0
	_check(Items.can_afford({"lapidar": 2}) and not Items.can_afford({"lapidar": 2, "brasa": 1}), "can_afford errado")
	_check(not Items.pay({"lapidar": 2, "brasa": 1}) and GameState.currency("lapidar") == 2, "pay não deveria gastar parcialmente")
	_check(Items.pay({"lapidar": 2}) and GameState.currency("lapidar") == 0, "pay não gastou")

func _test_misc() -> void:
	var ring := Items.generate(10, 1, "ring", rng)
	var helm := Items.generate(10, 1, "helmet", rng)
	_check(Items.slot_accepts("ring1", ring) and Items.slot_accepts("ring2", ring), "anel deveria caber em ring1/ring2")
	_check(not Items.slot_accepts("helmet", ring) and not Items.slot_accepts("ring1", helm), "slot_accepts aceitou slot errado")
	_check(Items.slot_accepts("helmet", helm), "capacete deveria caber em helmet")
	_check(not Items.slot_accepts("helmet", {}), "slot_accepts com item vazio")
	_check(Items.equip_slots_for(ring) == ["ring1", "ring2"] and Items.equip_slots_for(helm) == ["helmet"], "equip_slots_for errado")
	for slot in GameState.EQUIP_SLOTS:
		var it := Items.generate(15, 2, slot, rng)
		_check(Items.slot_accepts(slot, it), "item gerado para %s não cabe nele" % slot)
	_check(Items.compare_bbcode(helm, null) != "", "compare_bbcode vazio contra slot vazio")
	_check(Items.compare_bbcode(helm, helm).contains("sem diferença"), "compare_bbcode do item com ele mesmo deveria ser neutro")
	_check(Items.tooltip_bbcode({}) == "" and Items.sell_value({}) == 0, "tooltip/venda de item vazio")
	# "Mais" destacado no tooltip
	var glass := Items.make_unique("glass_skin", 30)
	_check(Items.tooltip_bbcode(glass).contains("Mais") and Items.tooltip_bbcode(glass).contains("multiplicativo"), "tooltip não destaca Mais")
	var fury := Items.make("flask_fury", 10, 0, rng)
	_check(Items.tooltip_bbcode(fury).contains("Ao usar"), "tooltip do frasco utilitário sem o efeito")
	_check(Items.item_mods(fury).is_empty(), "item_mods não deveria incluir flask_mods")
	# valor de venda cresce com a raridade
	_check(Items.sell_value(Items.generate(30, 2, "armor", rng)) > Items.sell_value(Items.generate(30, 0, "armor", rng)), "Raro deveria valer mais que Normal")
	_check(Items.sell_value(Items.generate(30, 3, "armor", rng)) > Items.sell_value(Items.generate(30, 2, "armor", rng)), "Único deveria valer mais que Raro")
	# afixo desconhecido (dados removidos) não quebra
	var broken := Items.generate(20, 2, "armor", rng)
	broken.affixes.append({"id": "afixo_removido", "type": "prefix", "tier": 3, "value": 5, "locked": false})
	Items.item_mods(broken)
	Items.tooltip_bbcode(broken)
	Items.apply_currency(broken, "divindade", rng)
	Items.sell_value(broken)

func _test_build_stats() -> void:
	var chr: Dictionary = GameState.chr
	for slot in GameState.EQUIP_SLOTS:
		chr.equipment[slot] = Items.generate(40, 2, slot, rng)
	var sb := GameState.build_stats()
	var sm := GameState.summary(sb)
	_check(float(sm.life) > 1.0, "summary sem vida")
	chr.equipment["armor"] = Items.make_unique("glass_skin", 40)
	sb = GameState.build_stats()
	_check(sb.m("damage") > 1.3, "mod Mais do Único não entrou no StatBlock")
	_check(sb.m("damage_taken") > 1.1, "contrapartida do Único não entrou no StatBlock")
	# depois do save
	var fixed: Dictionary = GameState._fix_types(JSON.parse_string(JSON.stringify(chr.equipment)))
	for slot in GameState.EQUIP_SLOTS:
		chr.equipment[slot] = fixed[slot]
	var sb2 := GameState.build_stats()
	_check(is_equal_approx(sb2.val("life", 100.0), sb.val("life", 100.0)), "vida mudou depois do round-trip do equipamento")
	for slot in GameState.EQUIP_SLOTS:
		chr.equipment[slot] = null

# ------------------------------------------------------------------ telas
func _make_screen(host: Control, path: String) -> Control:
	if not _check(ResourceLoader.exists(path), "tela não existe: " + path):
		return null
	var scr = load(path)
	if not _check(scr != null and scr.can_instantiate(), "tela não carrega: " + path):
		return null
	var node := Control.new()
	node.set_script(scr)
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(node)
	_check(node.has_method("refresh"), "tela sem refresh(): " + path)
	return node

func _stash_has(item: Dictionary) -> bool:
	for it in GameState.stash():
		if is_same(it, item):
			return true
	return false

func _exercise_tooltips(node: Node) -> int:
	var n := 0
	for c in node.get_children():
		if c is Control and c.has_method("_make_custom_tooltip") and c.get_script() != null and c.tooltip_text != "":
			var tip = c._make_custom_tooltip(c.tooltip_text)
			if tip != null:
				n += 1
				tip.free()
		n += _exercise_tooltips(c)
	return n

func _test_screens() -> void:
	GameState.new_game()
	var host := Control.new()
	host.theme = UIKit.make_theme()
	host.size = Vector2(1560, 740)
	add_child(host)
	for i in range(60):
		GameState.add_item(Items.generate(ILVLS[i % ILVLS.size()], i % 4, "", rng))
	for slot in ["weapon", "helmet", "ring1", "flask1", "flask2"]:
		GameState.chr.equipment[slot] = Items.generate(20, 2, slot, rng)
	for cid in DB.CURRENCY_ORDER:
		GameState.data.currencies[cid] = 50

	# o tooltip rico precisa ter tamanho
	var tip := UIKit.tooltip_panel(Items.tooltip_bbcode(GameState.stash()[0]))
	host.add_child(tip)
	await get_tree().process_frame
	_check(tip.get_combined_minimum_size().y > 20.0, "tooltip_panel sem altura (%s)" % str(tip.get_combined_minimum_size()))
	tip.queue_free()

	await _test_screen_character(host)
	await _test_screen_crafting(host)
	await _test_screen_merchant(host)
	host.queue_free()
	await get_tree().process_frame

func _test_screen_character(host: Control) -> void:
	var s = _make_screen(host, "res://hub/screen_character.gd")
	if s == null:
		return
	await get_tree().process_frame
	s.refresh()
	await get_tree().process_frame
	_check(_exercise_tooltips(s) > 0, "Personagem: nenhum tooltip rico de item")
	# equipar cada tipo de item do stash
	for slot in GameState.EQUIP_SLOTS:
		var it := Items.generate(30, 2, slot, rng)
		GameState.add_item(it)
		s.refresh()
		s.select_stash_item(it)
		s.refresh()
		s.equip_selected(slot)
		s.refresh()
		_check(is_same(GameState.chr.equipment[slot], it), "Personagem: não equipou em " + slot)
		_check(not _stash_has(it), "Personagem: item equipado continuou no stash (%s)" % slot)
	# equipar sem dizer o slot (anel vai para o slot livre ou ring1)
	var ring := Items.generate(30, 1, "ring", rng)
	GameState.add_item(ring)
	s.select_stash_item(ring)
	s.equip_selected()
	s.refresh()
	_check(is_same(GameState.chr.equipment["ring1"], ring) or is_same(GameState.chr.equipment["ring2"], ring), "Personagem: anel não equipou")
	# slot errado é recusado
	var helm := Items.generate(30, 1, "helmet", rng)
	GameState.add_item(helm)
	s.select_stash_item(helm)
	s.equip_selected("boots")
	_check(_stash_has(helm), "Personagem: equipou capacete nas botas")
	# desequipar
	var worn = GameState.chr.equipment["armor"]
	s.select_equipped("armor")
	s.refresh()
	s.unequip_selected()
	s.refresh()
	_check(GameState.chr.equipment["armor"] == null and _stash_has(worn), "Personagem: não desequipou a armadura")
	# vender
	var frag := GameState.currency("fragmentos")
	var value := Items.sell_value(helm)
	s.select_stash_item(helm)
	s.sell_selected()
	s.refresh()
	_check(not _stash_has(helm) and GameState.currency("fragmentos") == frag + value, "Personagem: venda não removeu o item ou não pagou")
	# filtros e ordenações não quebram
	for f in range(s.opt_slot.item_count):
		s.opt_slot.select(f)
		for o in range(s.opt_sort.item_count):
			s.opt_sort.select(o)
			s.refresh()
	for r in range(s.opt_rarity.item_count):
		s.opt_rarity.select(r)
		s.refresh()
	s.opt_slot.select(0)
	s.opt_rarity.select(0)
	# stash cheio: desequipar não perde o item
	while GameState.stash().size() < GameState.STASH_CAP:
		GameState.add_item(Items.generate(5, 0, "", rng))
	var weapon = GameState.chr.equipment["weapon"]
	s.select_equipped("weapon")
	s.unequip_selected()
	s.refresh()
	_check(is_same(GameState.chr.equipment["weapon"], weapon), "Personagem: desequipar com stash cheio perdeu o item")
	GameState.data.stash.resize(60)
	# trocar de classe com a tela aberta
	GameState.set_class("vanguarda")
	s.refresh()
	GameState.set_class("arcanista")
	s.refresh()
	await get_tree().process_frame
	_exercise_tooltips(s)
	s.queue_free()
	await get_tree().process_frame

func _test_screen_crafting(host: Control) -> void:
	var s = _make_screen(host, "res://hub/screen_crafting.gd")
	if s == null:
		return
	await get_tree().process_frame
	s.refresh()
	await get_tree().process_frame
	_check(_exercise_tooltips(s) > 0, "Bancada: nenhum tooltip rico de item")
	# item do stash: Normal -> Mágico -> Raro, gastando moedas
	var it := Items.generate(30, 0, "armor", rng)
	GameState.add_item(it)
	s.select_item(it, "")
	s.refresh()
	var before := GameState.currency("centelha")
	s.use_currency("centelha")
	s.refresh()
	_check(int(it.rarity) == 1 and GameState.currency("centelha") == before - 1, "Bancada: centelha não aplicou/gastou")
	before = GameState.currency("centelha")
	s.use_currency("centelha")
	s.refresh()
	_check(GameState.currency("centelha") == before, "Bancada: gastou centelha em uso inválido")
	before = GameState.currency("brasa")
	s.use_currency("brasa")
	s.refresh()
	_check(int(it.rarity) == 2 and GameState.currency("brasa") == before - 1, "Bancada: brasa não aplicou/gastou")
	for cid in ["lapidar", "divindade", "ruptura", "anulacao"]:
		before = GameState.currency(cid)
		s.use_currency(cid)
		s.refresh()
		_check(GameState.currency(cid) == before - 1, "Bancada: %s não gastou" % cid)
		_validate(it, "Bancada após " + cid)
	# selo
	before = GameState.currency("selo")
	s.use_selo(0)
	s.refresh()
	_check(Items.locked_index(it) == 0 and GameState.currency("selo") == before - 1, "Bancada: selo não travou/gastou")
	s.use_selo(1)
	_check(GameState.currency("selo") == before - 1, "Bancada: segundo selo gastou moeda")
	var locked_id := str(it.affixes[0].id)
	s.use_currency("ruptura")
	s.refresh()
	_check(Items.has_affix(it, locked_id) and Items.locked_index(it) == -1, "Bancada: ruptura não respeitou o selo")
	# artesão: adicionar e remover
	while it.affixes.size() > 3:
		Items.bench_remove(it, it.affixes.size() - 1)
	s.refresh()
	var opts := Items.bench_options(it)
	if _check(not opts.is_empty(), "Bancada: sem opções de artesão"):
		var o: Dictionary = opts[0]
		var wallet := {}
		for cid in o.cost:
			wallet[cid] = GameState.currency(cid)
		s.use_bench_add(str(o.id))
		s.refresh()
		_check(Items.bench_index(it) >= 0, "Bancada: artesão não adicionou")
		for cid in o.cost:
			_check(GameState.currency(cid) == int(wallet[cid]) - int(o.cost[cid]), "Bancada: artesão não cobrou " + cid)
		var bi := Items.bench_index(it)
		var rc := Items.bench_remove_cost(it, bi)
		for cid in rc:
			wallet[cid] = GameState.currency(cid)
		s.use_bench_remove(bi)
		s.refresh()
		_check(Items.bench_index(it) == -1, "Bancada: artesão não removeu")
		for cid in rc:
			_check(GameState.currency(cid) == int(wallet[cid]) - int(rc[cid]), "Bancada: remoção não cobrou " + cid)
		# sem moedas não faz nada
		for cid in o.cost:
			GameState.data.currencies[cid] = 0
		var n: int = it.affixes.size()
		s.use_bench_add(str(o.id))
		s.refresh()
		_check(it.affixes.size() == n, "Bancada: artesão funcionou sem moedas")
		for cid in o.cost:
			GameState.data.currencies[cid] = 50
	# sem moeda: não aplica
	var plain := Items.generate(10, 0, "boots", rng)
	GameState.add_item(plain)
	s.select_item(plain, "")
	GameState.data.currencies["centelha"] = 0
	s.use_currency("centelha")
	s.refresh()
	_check(int(plain.rarity) == 0, "Bancada: aplicou centelha sem ter a moeda")
	GameState.data.currencies["centelha"] = 50
	# fortuna: o item some se for destruído (stash)
	var destroyed_seen := false
	var unique_seen := false
	for i in range(60):
		var n0 := Items.make("dagger", 20, 0, rng)
		GameState.add_item(n0)
		s.select_item(n0, "")
		GameState.data.currencies["fortuna"] = 5
		s.use_currency("fortuna")
		s.refresh()
		_check(GameState.currency("fortuna") == 4, "Bancada: fortuna não gastou")
		if _stash_has(n0):
			unique_seen = true
			_check(int(n0.rarity) == 3, "Bancada: fortuna deixou item não-Único no stash")
			GameState.remove_item(n0)
		else:
			destroyed_seen = true
	_check(destroyed_seen and unique_seen, "Bancada: fortuna deveria dar os dois resultados em 60 tentativas")
	# fortuna em item equipado destruído esvazia o slot
	for i in range(40):
		var eq := Items.make("dagger", 20, 0, rng)
		GameState.chr.equipment["weapon"] = eq
		s.select_item(eq, "weapon")
		s.refresh()
		GameState.data.currencies["fortuna"] = 5
		s.use_currency("fortuna")
		s.refresh()
		var now = GameState.chr.equipment["weapon"]
		_check(now == null or int(now.rarity) == 3, "Bancada: fortuna em equipado deixou estado inválido")
	# craftar item equipado muda os stats
	var eq2 := Items.make("plate", 30, 0, rng)
	GameState.chr.equipment["armor"] = eq2
	s.select_item(eq2, "armor")
	s.refresh()
	s.use_currency("centelha")
	s.refresh()
	_check(int(eq2.rarity) == 1 and is_same(GameState.chr.equipment["armor"], eq2), "Bancada: craft em item equipado falhou")
	await get_tree().process_frame
	_exercise_tooltips(s)
	s.queue_free()
	await get_tree().process_frame

func _test_screen_merchant(host: Control) -> void:
	var s = _make_screen(host, "res://hub/screen_merchant.gd")
	if s == null:
		return
	await get_tree().process_frame
	s.refresh()
	await get_tree().process_frame
	_check(_exercise_tooltips(s) > 0, "Mercador: nenhum tooltip rico de item")
	GameState.data.stash.clear()
	for i in range(80):
		GameState.add_item(Items.generate(ILVLS[i % ILVLS.size()], i % 4, "", rng))
	s.refresh()
	# venda individual
	var it: Dictionary = GameState.stash()[0]
	var frag := GameState.currency("fragmentos")
	var v := Items.sell_value(it)
	s.sell_item(it)
	s.refresh()
	_check(not _stash_has(it) and GameState.currency("fragmentos") == frag + v, "Mercador: venda individual errada")
	# recompra
	frag = GameState.currency("fragmentos")
	s.buyback(0)
	s.refresh()
	_check(_stash_has(it) and GameState.currency("fragmentos") == frag - v, "Mercador: recompra errada")
	# lote: Normais
	var expected := 0
	var count := 0
	for x in GameState.stash():
		if int(x.rarity) == 0:
			expected += Items.sell_value(x)
			count += 1
	frag = GameState.currency("fragmentos")
	var sold: int = s.sell_bulk("normal", 0)
	s.refresh()
	_check(sold == count and count > 0 and GameState.currency("fragmentos") == frag + expected, "Mercador: lote de Normais errado")
	for x in GameState.stash():
		_check(int(x.rarity) != 0, "Mercador: sobrou Normal depois do lote")
	# lote: Mágicos
	count = 0
	for x in GameState.stash():
		if int(x.rarity) == 1:
			count += 1
	sold = s.sell_bulk("magic", 0)
	s.refresh()
	_check(sold == count and count > 0, "Mercador: lote de Mágicos errado")
	# lote: Raros abaixo de ilvl 22
	count = 0
	for x in GameState.stash():
		if int(x.rarity) == 2 and int(x.ilvl) < 22:
			count += 1
	sold = s.sell_bulk("rare_below", 22)
	s.refresh()
	_check(sold == count and count > 0, "Mercador: lote de Raros errado")
	for x in GameState.stash():
		_check(int(x.rarity) == 3 or (int(x.rarity) == 2 and int(x.ilvl) >= 22), "Mercador: lote vendeu/deixou item errado (r%d ilvl %d)" % [int(x.rarity), int(x.ilvl)])
	_check(s.sell_bulk("xyz", 0) == 0, "Mercador: regra inválida vendeu itens")
	# câmbio
	for cid in DB.CURRENCY_ORDER:
		if cid == "fragmentos":
			_check(not s.buy_currency(cid, 1) and not s.sell_currency(cid, 1), "Mercador: negociou fragmentos por fragmentos")
			continue
		var value: int = int(DB.CURRENCIES[cid].value)
		GameState.data.currencies["fragmentos"] = 1000
		GameState.data.currencies[cid] = 3
		_check(s.buy_currency(cid, 2), "Mercador: compra de %s falhou" % cid)
		_check(GameState.currency(cid) == 5 and GameState.currency("fragmentos") == 1000 - value * 3 * 2, "Mercador: preço de compra de %s errado" % cid)
		_check(s.sell_currency(cid, 4), "Mercador: venda de %s falhou" % cid)
		_check(GameState.currency(cid) == 1 and GameState.currency("fragmentos") == 1000 - value * 6 + value * 4, "Mercador: preço de venda de %s errado" % cid)
		_check(not s.sell_currency(cid, 2), "Mercador: vendeu mais %s do que tinha" % cid)
		GameState.data.currencies["fragmentos"] = value * 3 - 1
		_check(not s.buy_currency(cid, 1) and GameState.currency(cid) == 1, "Mercador: comprou %s sem fragmentos" % cid)
		s.refresh()
	await get_tree().process_frame
	_exercise_tooltips(s)
	s.queue_free()
	await get_tree().process_frame
