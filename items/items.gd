class_name Items
extends RefCounted
## Items — lógica da itemização (GDD §9): geração, mods, tooltip, venda, crafting e bancada.
## Dados em items/item_db.gd (ItemDB).
##
## Item (serializável em JSON; depois do save inteiros voltam como int e o resto como float):
##   {"base": String, "slot": String (weapon|offhand|helmet|armor|boots|amulet|ring|flask1|flask2),
##    "name": String, "rarity": int 0..3, "ilvl": int,
##    "implicit": [{"stat","kind","value"}],
##    "affixes": [{"id","type":"prefix"|"suffix","tier":1..5,"value":float,"locked":bool,"bench":true (opcional)}],
##    "unique": String (só Únicos; os mods fixos vêm de ItemDB.UNIQUES[id].mods),
##    "flask_mods": [mod], "flask_duration": float (só flask2: efeito TEMPORÁRIO na run)}
## "affixes" fica sempre ordenado: prefixos primeiro, depois sufixos (os índices de lock/bench usam essa ordem).

const MAX_PREFIX := [0, 1, 3, 0]   ## por raridade
const MAX_SUFFIX := [0, 1, 3, 0]
const FORTUNA_CHANCE := 0.25
## Moedas que agem em itens (as demais são de gemas/árvore).
const ITEM_CURRENCIES := ["centelha", "brasa", "lapidar", "ruptura", "anulacao", "divindade", "selo", "fortuna"]
## Bancada do Artesão: custo para adicionar por tier, e para remover.
const BENCH_ADD_COST := {5: {"lapidar": 2}, 4: {"lapidar": 3, "brasa": 1}}
const BENCH_REMOVE_COST := {"anulacao": 2}
const BENCH_REMOVE_OWN_COST := {"centelha": 1}
## Stats em que valor menor é melhor (para colorir comparações).
const LOWER_IS_BETTER := ["damage_taken"]

# ================================================================== GERAÇÃO
static func _rng(rng: RandomNumberGenerator) -> RandomNumberGenerator:
	return rng if rng != null else GameState.rng

## "ring1"/"ring2" -> "ring"; o resto passa direto.
static func norm_slot(slot: String) -> String:
	if slot == "ring1" or slot == "ring2":
		return "ring"
	return slot

## Gera um item. slot "" = aleatório; "ring"/"ring1"/"ring2" -> item com slot "ring".
## rarity: 0 Normal, 1 Mágico, 2 Raro, 3 Único (sem Único para o slot -> Raro). rng null = GameState.rng.
static func generate(ilvl: int, rarity: int, slot: String = "", rng: RandomNumberGenerator = null) -> Dictionary:
	rng = _rng(rng)
	slot = norm_slot(slot)
	if slot != "" and not ItemDB.SLOT_WEIGHTS.has(slot):
		slot = ""
	rarity = clampi(rarity, 0, 3)
	if rarity == 3:
		var pool: Array = ItemDB.uniques_for(slot)
		if not pool.is_empty():
			var uid: String = pool[rng.randi() % pool.size()]
			return make_unique(uid, ilvl)
		rarity = 2
	if slot == "":
		slot = _pick_slot(rng)
	var bases: Array = ItemDB.bases_for(slot)
	var base_id: String = bases[rng.randi() % bases.size()]
	return make(base_id, ilvl, rarity, rng)

## Gera um item de uma base específica (ex.: ItemDB.CLASS_WEAPON[classe]).
static func make(base_id: String, ilvl: int, rarity: int, rng: RandomNumberGenerator = null) -> Dictionary:
	rng = _rng(rng)
	if not ItemDB.BASES.has(base_id):
		return {}
	ilvl = maxi(1, ilvl)
	rarity = clampi(rarity, 0, 3)
	var base: Dictionary = ItemDB.BASES[base_id]
	if rarity == 3:
		var pool: Array = ItemDB.uniques_for(str(base.slot), base_id)
		if not pool.is_empty():
			var uid: String = pool[rng.randi() % pool.size()]
			return make_unique(uid, ilvl)
		rarity = 2
	var item := _blank(base_id, ilvl)
	item["rarity"] = rarity
	if rarity == 1:
		_fill_affixes(item, 1 if rng.randf() < 0.5 else 2, rng)
	elif rarity == 2:
		_fill_affixes(item, _rare_count(rng), rng)
		item["name"] = _rare_name(rng)
	_refresh_name(item)
	return item

static func make_unique(unique_id: String, ilvl: int) -> Dictionary:
	if not ItemDB.UNIQUES.has(unique_id):
		return {}
	var u: Dictionary = ItemDB.UNIQUES[unique_id]
	var item := _blank(str(u.base), maxi(1, ilvl))
	item["rarity"] = 3
	item["unique"] = unique_id
	item["name"] = str(u.name)
	if u.has("skill"):
		# Único de Habilidade (GDD §9.8): engastes de suporte vivem no próprio item
		item["skill"] = str(u.skill)
		item["sockets"] = ItemDB.ITEM_SOCKETS
		item["supports"] = []
	return item

## Id da Habilidade de Item (ItemDB.ITEM_SKILLS) que o item dá, ou "".
static func item_skill_of(item) -> String:
	if typeof(item) != TYPE_DICTIONARY:
		return ""
	var sk := str(item.get("skill", ""))
	return sk if ItemDB.ITEM_SKILLS.has(sk) else ""

## Bloco do tooltip com a Habilidade de Item (vazio se o item não tiver).
static func skill_bbcode(item: Dictionary) -> String:
	var sk := item_skill_of(item)
	if sk == "":
		return ""
	var d: Dictionary = ItemDB.ITEM_SKILLS[sk]
	var gold := UIKit.hex(DB.RARITY_COLORS[3])
	var dim := UIKit.hex(UIKit.TEXT_DIM)
	var L := PackedStringArray()
	L.append("[color=%s][b]Habilidade de Item: %s[/b][/color]" % [gold, str(d.name)])
	var tags := PackedStringArray()
	var tag_names: Dictionary = load("res://hub/screen_gems.gd").TAG_NAMES
	for t in d.tags:
		tags.append("feixe" if t == "beam" else str(tag_names.get(t, t)))
	L.append("[color=%s]Gatilho: %s · %s[/color]" % [dim, str(d.trigger), ", ".join(tags)])
	L.append(str(d.desc))
	L.append("[color=%s]Nível 8 — %s[/color]" % [dim, str(d.awaken)])
	var sups: Array = item.get("supports", [])
	var names := PackedStringArray()
	for sid in sups:
		names.append(str(DB.SUPPORTS.get(sid, {}).get("name", sid)))
	L.append("[color=%s]Engastes %d/%d:[/color] %s" % [dim, sups.size(), int(item.get("sockets", ItemDB.ITEM_SOCKETS)),
		", ".join(names) if not names.is_empty() else "vazios"])
	return "
".join(L)

static func _blank(base_id: String, ilvl: int) -> Dictionary:
	var base: Dictionary = ItemDB.BASES[base_id]
	var item := {
		"base": base_id, "slot": str(base.slot), "name": str(base.name), "rarity": 0, "ilvl": ilvl,
		"implicit": ItemDB.implicit_mods(base_id, ilvl), "affixes": [],
	}
	if base.has("flask_mods"):
		var fm: Array = []
		for m in base.flask_mods:
			fm.append({"stat": str(m.stat), "kind": str(m.kind), "value": float(m.value)})
		item["flask_mods"] = fm
		item["flask_duration"] = float(base.get("flask_duration", 5.0))
	return item

static func _pick_slot(rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for s in ItemDB.SLOT_WEIGHTS:
		total += float(ItemDB.SLOT_WEIGHTS[s])
	var r := rng.randf() * total
	for s in ItemDB.SLOT_WEIGHTS:
		r -= float(ItemDB.SLOT_WEIGHTS[s])
		if r <= 0.0:
			return s
	return "weapon"

static func _rare_count(rng: RandomNumberGenerator) -> int:
	var r := rng.randf()
	return 4 if r < 0.5 else (5 if r < 0.85 else 6)

static func _rare_name(rng: RandomNumberGenerator) -> String:
	var a: String = ItemDB.RARE_A[rng.randi() % ItemDB.RARE_A.size()]
	var b: String = ItemDB.RARE_B[rng.randi() % ItemDB.RARE_B.size()]
	return a + " " + b

## Rola a raridade de um drop. Base ≈ 55% Normal / 36% Mágico / 8,5% Raro / 0,5% Único;
## rarity_bonus (fração, ex.: 0.5 = +50% Raridade de Loot) multiplica os pesos de Mágico/Raro/Único.
static func roll_rarity(rarity_bonus: float, rng: RandomNumberGenerator = null) -> int:
	rng = _rng(rng)
	var b := maxf(-0.9, rarity_bonus)
	var w: Array[float] = [55.0, 36.0 * (1.0 + b), 8.5 * (1.0 + b), 0.5 * (1.0 + b)]
	var total := w[0] + w[1] + w[2] + w[3]
	var r := rng.randf() * total
	for i in range(4):
		r -= w[i]
		if r <= 0.0:
			return i
	return 0

# ================================================================== AFIXOS (interno)
static func rarity_of(item: Dictionary) -> int:
	return clampi(int(item.get("rarity", 0)), 0, 3)

static func has_affix(item: Dictionary, affix_id: String) -> bool:
	for a in item.get("affixes", []):
		if str(a.get("id", "")) == affix_id:
			return true
	return false

## [prefixos, sufixos]
static func affix_counts(item: Dictionary) -> Array:
	var p := 0
	var s := 0
	for a in item.get("affixes", []):
		if str(a.get("type", "prefix")) == "suffix":
			s += 1
		else:
			p += 1
	return [p, s]

## Tipos ("prefix"/"suffix") que ainda cabem no item, considerando a raridade dada (-1 = a do item).
static func _open_types(item: Dictionary, as_rarity: int = -1) -> Array:
	var r := rarity_of(item) if as_rarity < 0 else as_rarity
	var c := affix_counts(item)
	var out: Array = []
	if int(c[0]) < int(MAX_PREFIX[r]):
		out.append("prefix")
	if int(c[1]) < int(MAX_SUFFIX[r]):
		out.append("suffix")
	return out

static func _pick_affix(item: Dictionary, types: Array, rng: RandomNumberGenerator) -> String:
	var slot := str(item.get("slot", ""))
	var ilvl := int(item.get("ilvl", 1))
	var ids: Array = []
	var total := 0.0
	for id in ItemDB.AFFIXES:
		var def: Dictionary = ItemDB.AFFIXES[id]
		if not types.has(def.type) or not def.slots.has(slot):
			continue
		if has_affix(item, id) or ItemDB.available_tiers(def, ilvl).is_empty():
			continue
		ids.append(id)
		total += float(def.w)
	if ids.is_empty():
		return ""
	var r := rng.randf() * total
	for id in ids:
		r -= float(ItemDB.AFFIXES[id].w)
		if r <= 0.0:
			return id
	return ids[ids.size() - 1]

## Entre os 3 melhores tiers liberados pelo ilvl: o melhor pesa 1, o seguinte 2, o terceiro 3.
static func _roll_tier(def: Dictionary, ilvl: int, rng: RandomNumberGenerator) -> int:
	var tiers: Array = ItemDB.available_tiers(def, ilvl)
	if tiers.is_empty():
		return 5
	var n := mini(3, tiers.size())
	var total := n * (n + 1) / 2
	var r := rng.randi() % total
	for i in range(n):
		r -= (i + 1)
		if r < 0:
			return int(tiers[i])
	return int(tiers[n - 1])

## Valor (já em unidade de mod) de um afixo num tier. frac: -1 = rola; 0..1 = posição fixa na faixa.
static func _tier_value(def: Dictionary, tier: int, rng: RandomNumberGenerator, frac: float = -1.0) -> float:
	var range_: Array = ItemDB.tier_range(def, tier)
	if range_.is_empty():
		return 0.0
	var mult := 10 if int(def.get("dec", 0)) > 0 else 1
	var lo := int(round(float(range_[0]) * mult))
	var hi := int(round(float(range_[1]) * mult))
	var steps := lo
	if frac >= 0.0:
		steps = int(round(lerpf(float(lo), float(hi), clampf(frac, 0.0, 1.0))))
	elif hi > lo:
		steps = rng.randi_range(lo, hi)
	return snappedf(float(steps) / float(mult) * ItemDB.scale_of(str(def.kind)), 0.0001)

static func _new_affix(affix_id: String, tier: int, value: float) -> Dictionary:
	var def: Dictionary = ItemDB.AFFIXES[affix_id]
	return {"id": affix_id, "type": str(def.type), "tier": tier, "value": value, "locked": false}

static func _add_random_affix(item: Dictionary, rng: RandomNumberGenerator) -> bool:
	var types := _open_types(item)
	if types.is_empty():
		return false
	var id := _pick_affix(item, types, rng)
	if id == "":
		return false
	var def: Dictionary = ItemDB.AFFIXES[id]
	var tier := _roll_tier(def, int(item.get("ilvl", 1)), rng)
	item.affixes.append(_new_affix(id, tier, _tier_value(def, tier, rng)))
	_sort_affixes(item)
	return true

static func _fill_affixes(item: Dictionary, target: int, rng: RandomNumberGenerator) -> void:
	var guard := 0
	while item.affixes.size() < target and guard < 12:
		guard += 1
		if not _add_random_affix(item, rng):
			break

static func _sort_affixes(item: Dictionary) -> void:
	var pre: Array = []
	var suf: Array = []
	for a in item.get("affixes", []):
		if str(a.get("type", "prefix")) == "suffix":
			suf.append(a)
		else:
			pre.append(a)
	pre.append_array(suf)
	item["affixes"] = pre

## Atualiza o nome de Normais/Mágicos (Raros e Únicos guardam o nome próprio).
static func _refresh_name(item: Dictionary) -> void:
	var r := rarity_of(item)
	var base := ItemDB.base_name(str(item.get("base", "")))
	if r == 0:
		item["name"] = base
	elif r == 1:
		var tag := ""
		for a in item.get("affixes", []):
			var def: Dictionary = ItemDB.AFFIXES.get(str(a.get("id", "")), {})
			if not def.is_empty():
				tag = str(def.get("tag", ""))
				break
		item["name"] = base if tag == "" else base + " " + tag

# ================================================================== MODS
## Mod ({"stat","kind","value"}) de um afixo do item; {} se o id não existe mais nos dados.
static func affix_mod(affix: Dictionary) -> Dictionary:
	var def: Dictionary = ItemDB.AFFIXES.get(str(affix.get("id", "")), {})
	if def.is_empty():
		return {}
	return {"stat": str(def.stat), "kind": str(def.kind), "value": float(affix.get("value", 0.0))}

## Mods fixos de um Único ([] para os demais).
static func unique_mods(item: Dictionary) -> Array:
	var out: Array = []
	var u: Dictionary = ItemDB.UNIQUES.get(str(item.get("unique", "")), {})
	for m in u.get("mods", []):
		out.append({"stat": str(m.stat), "kind": str(m.kind), "value": float(m.value)})
	return out

## Mods PERMANENTES do item: implícitos + afixos (+ mods fixos de Único). NÃO inclui flask_mods.
static func item_mods(item: Dictionary) -> Array:
	var mods: Array = []
	for m in item.get("implicit", []):
		mods.append({"stat": str(m.stat), "kind": str(m.kind), "value": float(m.value)})
	for a in item.get("affixes", []):
		var md := affix_mod(a)
		if not md.is_empty():
			mods.append(md)
	mods.append_array(unique_mods(item))
	return mods

## Efeito temporário do frasco utilitário: {"mods": [mod], "duration": float}; mods vazio se não for flask2.
static func flask_effect(item: Dictionary) -> Dictionary:
	var mods: Array = []
	for m in item.get("flask_mods", []):
		mods.append({"stat": str(m.stat), "kind": str(m.kind), "value": float(m.value)})
	return {"mods": mods, "duration": float(item.get("flask_duration", 0.0))}

# ================================================================== NOME / TOOLTIP / VENDA
static func item_name(item: Dictionary) -> String:
	var n := str(item.get("name", ""))
	return n if n != "" else ItemDB.base_name(str(item.get("base", "")))

static func rarity_color(item: Dictionary) -> Color:
	return DB.RARITY_COLORS[rarity_of(item)]

## Slots de EQUIPAMENTO em que o item cabe (ring -> ring1, ring2).
static func equip_slots_for(item: Dictionary) -> Array:
	var s := str(item.get("slot", ""))
	if s == "ring":
		return ["ring1", "ring2"]
	return [s] if GameState.EQUIP_SLOTS.has(s) else []

static func slot_accepts(slot_equip: String, item: Dictionary) -> bool:
	if item.is_empty():
		return false
	return norm_slot(slot_equip) == norm_slot(str(item.get("slot", "")))

static func _num(v: float, dec: int) -> String:
	if dec > 0:
		return ("%.1f" % v).replace(".", ",")
	return str(int(round(v)))

static func _range_text(def: Dictionary, tier: int) -> String:
	var r: Array = ItemDB.tier_range(def, tier)
	if r.is_empty():
		return ""
	var dec := int(def.get("dec", 0))
	var pct := "%" if ItemDB.scale_of(str(def.kind)) < 1.0 else ""
	if float(r[0]) == float(r[1]):
		return "(%s%s)" % [_num(float(r[0]), dec), pct]
	return "(%s–%s%s)" % [_num(float(r[0]), dec), _num(float(r[1]), dec), pct]

## Linha de um mod em BBCode. "Mais"/"Menos" (multiplicativo) sai destacado.
static func mod_bbcode(m: Dictionary, color: Color = UIKit.TEXT) -> String:
	var txt := DB.mod_text({"stat": str(m.stat), "kind": str(m.kind), "value": float(m.value)})
	var v := float(m.value)
	var bad := v < 0.0
	if LOWER_IS_BETTER.has(str(m.stat)):
		bad = not bad
	if str(m.kind) == "more":
		return "[b][color=%s]%s[/color][/b] [color=%s](multiplicativo)[/color]" % [
			UIKit.hex(UIKit.BAD if bad else UIKit.ACCENT), txt, UIKit.hex(UIKit.TEXT_DIM)]
	return "[color=%s]%s[/color]" % [UIKit.hex(UIKit.BAD if bad else color), txt]

## Linha de um afixo: "T3 +45 Vida (40–59) (TRAVADO)".
static func affix_bbcode(affix: Dictionary) -> String:
	var dim := UIKit.hex(UIKit.TEXT_DIM)
	var def: Dictionary = ItemDB.AFFIXES.get(str(affix.get("id", "")), {})
	if def.is_empty():
		return "[color=%s]afixo desconhecido (%s)[/color]" % [dim, str(affix.get("id", "?"))]
	var tier := int(affix.get("tier", 5))
	var line := "[color=%s]T%d[/color] %s [color=%s]%s[/color]" % [dim, tier, mod_bbcode(affix_mod(affix)), dim, _range_text(def, tier)]
	if bool(affix.get("bench", false)):
		line += " [color=%s](bancada)[/color]" % UIKit.hex(Color(0.6, 0.85, 0.6))
	if bool(affix.get("locked", false)):
		line += " [color=%s][b](TRAVADO)[/b][/color]" % UIKit.hex(DB.CURRENCIES.selo.color)
	return line

## Tooltip completo do item em BBCode.
static func tooltip_bbcode(item: Dictionary) -> String:
	if item.is_empty():
		return ""
	var r := rarity_of(item)
	var dim := UIKit.hex(UIKit.TEXT_DIM)
	var base_id := str(item.get("base", ""))
	var base: Dictionary = ItemDB.BASES.get(base_id, {})
	var L := PackedStringArray()
	L.append("[font_size=18][b][color=%s]%s[/color][/b][/font_size]" % [UIKit.hex(DB.RARITY_COLORS[r]), item_name(item)])
	var sub := "%s · %s · %s · Nível de item %d" % [ItemDB.base_name(base_id), ItemDB.slot_label(str(item.get("slot", ""))), DB.RARITY_NAMES[r], int(item.get("ilvl", 1))]
	L.append("[color=%s]%s[/color]" % [dim, sub])
	if base.has("style"):
		L.append("[color=%s]Estilo: %s[/color]" % [dim, str(base.style)])
	# efeito do frasco utilitário
	var fm: Array = item.get("flask_mods", [])
	if not fm.is_empty():
		L.append("")
		L.append("[color=%s]Ao usar (E), por %s s:[/color]" % [UIKit.hex(Color(0.55, 0.9, 0.85)), _num(float(item.get("flask_duration", 0.0)), 1)])
		for m in fm:
			L.append("  " + mod_bbcode(m, Color(0.55, 0.9, 0.85)))
	# implícitos
	var imp: Array = item.get("implicit", [])
	if not imp.is_empty():
		L.append("")
		L.append("[color=%s]Implícito[/color]" % dim)
		for m in imp:
			L.append("  " + mod_bbcode(m, Color(0.66, 0.74, 0.9)))
	# único
	if r == 3:
		var u: Dictionary = ItemDB.UNIQUES.get(str(item.get("unique", "")), {})
		L.append("")
		L.append("[color=%s]Único[/color]" % dim)
		for m in unique_mods(item):
			L.append("  " + mod_bbcode(m, DB.RARITY_COLORS[3]))
		var skb := skill_bbcode(item)
		if skb != "":
			L.append("")
			L.append(skb)
		if u.has("flavor"):
			L.append("[i][color=%s]%s[/color][/i]" % [dim, str(u.flavor)])
	elif r > 0:
		var c := affix_counts(item)
		var pre := PackedStringArray()
		var suf := PackedStringArray()
		for a in item.get("affixes", []):
			if str(a.get("type", "prefix")) == "suffix":
				suf.append("  " + affix_bbcode(a))
			else:
				pre.append("  " + affix_bbcode(a))
		L.append("")
		L.append("[color=%s]Prefixos %d/%d[/color]" % [dim, int(c[0]), int(MAX_PREFIX[r])])
		L.append_array(pre)
		L.append("[color=%s]Sufixos %d/%d[/color]" % [dim, int(c[1]), int(MAX_SUFFIX[r])])
		L.append_array(suf)
	L.append("")
	L.append("[color=%s]Venda: %d Fragmentos[/color]" % [dim, sell_value(item)])
	return "\n".join(L)

## Preço de venda no Mercador, em Fragmentos.
static func sell_value(item: Dictionary) -> int:
	if item.is_empty():
		return 0
	var ilvl := float(item.get("ilvl", 1))
	var v := 1.0
	match rarity_of(item):
		0:
			v = 1.0 + ilvl / 25.0
		1:
			v = 2.0 + ilvl / 15.0
		2:
			v = 6.0 + ilvl / 8.0
		3:
			v = 30.0 + ilvl / 2.0
	for a in item.get("affixes", []):
		v += 0.5 * float(6 - clampi(int(a.get("tier", 5)), 1, 5))
	return maxi(1, int(floor(v)))

## Totais por "stat|kind" dos mods permanentes (flat/inc somam; more multiplica).
static func _totals(item) -> Dictionary:
	var out := {}
	if typeof(item) != TYPE_DICTIONARY:
		return out
	for m in item_mods(item):
		var key := "%s|%s" % [m.stat, m.kind]
		if m.kind == "more":
			out[key] = (1.0 + float(out.get(key, 0.0))) * (1.0 + float(m.value)) - 1.0
		else:
			out[key] = float(out.get(key, 0.0)) + float(m.value)
	return out

## Diferença de mods ao trocar old_item (Dictionary ou null) por new_item, em BBCode (verde ganha, vermelho perde).
static func compare_bbcode(new_item: Dictionary, old_item) -> String:
	var a := _totals(new_item)
	var b := _totals(old_item)
	var L := PackedStringArray()
	for stat in DB.STATS:
		for kind in ["flat", "inc", "more"]:
			var key := "%s|%s" % [stat, kind]
			var va := float(a.get(key, 0.0))
			var vb := float(b.get(key, 0.0))
			var d := (1.0 + va) / maxf(0.0001, 1.0 + vb) - 1.0 if kind == "more" else va - vb
			if absf(d) < 0.0005:
				continue
			var good := d > 0.0
			if LOWER_IS_BETTER.has(stat):
				good = not good
			L.append("  [color=%s]%s[/color]" % [UIKit.hex(UIKit.GOOD if good else UIKit.BAD), DB.mod_text({"stat": stat, "kind": kind, "value": d})])
	if L.is_empty():
		return "[color=%s]  sem diferença de modificadores[/color]" % UIKit.hex(UIKit.TEXT_DIM)
	return "\n".join(L)

# ================================================================== CRAFTING (GDD §9.4)
static func _res(ok: bool, msg: String, destroyed: bool = false) -> Dictionary:
	return {"ok": ok, "msg": msg, "destroyed": destroyed}

static func locked_index(item: Dictionary) -> int:
	var affixes: Array = item.get("affixes", [])
	for i in range(affixes.size()):
		if bool(affixes[i].get("locked", false)):
			return i
	return -1

## "" se a moeda pode ser usada no item agora; senão, o motivo (para tooltip de botão desabilitado).
static func can_apply(item: Dictionary, currency_id: String) -> String:
	if item.is_empty():
		return "Nenhum item selecionado."
	if not ITEM_CURRENCIES.has(currency_id):
		return "Esta moeda não é usada em itens."
	var r := rarity_of(item)
	if r == 3:
		return "Itens Únicos não podem ser modificados."
	var affixes: Array = item.get("affixes", [])
	match currency_id:
		"centelha":
			if r != 0:
				return "Só funciona em itens Normais."
		"brasa":
			if r != 1:
				return "Só funciona em itens Mágicos."
		"lapidar":
			if r == 0:
				return "Só funciona em itens Mágicos ou Raros."
			if _open_types(item).is_empty():
				return "Não há espaço para novos afixos."
		"ruptura":
			if r != 2:
				return "Só funciona em itens Raros."
		"anulacao":
			if r == 0 or affixes.is_empty():
				return "O item não tem afixos para remover."
			if affixes.size() == 1 and locked_index(item) == 0:
				return "O único afixo está travado por um Selo."
		"divindade":
			if r == 0 or affixes.is_empty():
				return "O item não tem afixos para rerrolar."
			var any := false
			for a in affixes:
				var def: Dictionary = ItemDB.AFFIXES.get(str(a.get("id", "")), {})
				var rg: Array = ItemDB.tier_range(def, int(a.get("tier", 5)))
				if not rg.is_empty() and float(rg[0]) != float(rg[1]):
					any = true
					break
			if not any:
				return "Os afixos deste item têm valor fixo."
		"selo":
			if r == 0 or affixes.is_empty():
				return "O item não tem afixos para travar."
			if locked_index(item) >= 0:
				return "Já existe um afixo travado neste item."
		"fortuna":
			if r != 0:
				return "Só funciona em itens Normais."
			if ItemDB.uniques_for(str(item.get("slot", "")), str(item.get("base", ""))).is_empty():
				return "Não existem Únicos para este tipo de item."
	return ""

## Aplica uma moeda de crafting MUTANDO o item. NÃO gasta a moeda (a tela gasta, só se ok).
## Devolve {"ok": bool, "msg": String, "destroyed": bool}. "selo" usa lock_affix().
static func apply_currency(item: Dictionary, currency_id: String, rng: RandomNumberGenerator = null) -> Dictionary:
	rng = _rng(rng)
	var why := can_apply(item, currency_id)
	if why != "":
		return _res(false, why)
	match currency_id:
		"centelha":
			item["rarity"] = 1
			_fill_affixes(item, 1 if rng.randf() < 0.5 else 2, rng)
			_refresh_name(item)
			return _res(true, "O item agora é Mágico com %d afixo(s)." % item.affixes.size())
		"brasa":
			item["rarity"] = 2
			item["name"] = _rare_name(rng)
			var added := _add_random_affix(item, rng)
			return _res(true, "O item agora é Raro%s." % (" e ganhou um afixo" if added else ""))
		"lapidar":
			var before: Array = item.affixes.duplicate()
			if not _add_random_affix(item, rng):
				return _res(false, "Nenhum afixo disponível para este item.")
			_refresh_name(item)
			for a in item.affixes:
				if not before.has(a):
					return _res(true, "Novo afixo: %s." % DB.mod_text(affix_mod(a)))
			return _res(true, "Um afixo foi adicionado.")
		"ruptura":
			var kept: Array = []
			for a in item.affixes:
				if bool(a.get("locked", false)):
					a["locked"] = false   # a trava é consumida ao proteger
					kept.append(a)
			item["affixes"] = kept
			_fill_affixes(item, maxi(_rare_count(rng), kept.size() + 1), rng)
			_sort_affixes(item)
			if kept.is_empty():
				return _res(true, "Todos os afixos foram rerrolados (%d novos)." % item.affixes.size())
			return _res(true, "Afixos rerrolados; o Selo protegeu %s e foi consumido." % DB.mod_text(affix_mod(kept[0])))
		"anulacao":
			var free: Array = []
			var had_lock := false
			for i in range(item.affixes.size()):
				if bool(item.affixes[i].get("locked", false)):
					had_lock = true
				else:
					free.append(i)
			if free.is_empty():
				return _res(false, "Todos os afixos estão travados.")
			var idx: int = free[rng.randi() % free.size()]
			var removed: Dictionary = item.affixes[idx]
			item.affixes.remove_at(idx)
			for a in item.affixes:
				a["locked"] = false   # a trava é consumida ao proteger
			_refresh_name(item)
			var msg := "Afixo removido: %s." % DB.mod_text(affix_mod(removed))
			if had_lock:
				msg += " O Selo protegeu o afixo travado e foi consumido."
			return _res(true, msg)
		"divindade":
			for a in item.affixes:
				var def: Dictionary = ItemDB.AFFIXES.get(str(a.get("id", "")), {})
				if def.is_empty():
					continue
				a["value"] = _tier_value(def, int(a.get("tier", 5)), rng)
			return _res(true, "Os valores dos afixos foram rerrolados dentro dos seus tiers.")
		"selo":
			return _res(false, "Escolha qual afixo travar.")
		"fortuna":
			var pool: Array = ItemDB.uniques_for(str(item.get("slot", "")), str(item.get("base", "")))
			if rng.randf() < FORTUNA_CHANCE:
				var uid: String = pool[rng.randi() % pool.size()]
				var u := make_unique(uid, int(item.get("ilvl", 1)))
				item.clear()
				item.merge(u)
				return _res(true, "A Fortuna sorriu: o item virou %s!" % item_name(item))
			return _res(true, "A Fortuna virou o rosto: o item foi destruído.", true)
	return _res(false, "Esta moeda não é usada em itens.")

## Selo: trava o afixo idx contra a próxima Ruptura/Anulação (1 trava por item; consumida ao proteger).
## Não gasta a moeda. Devolve {"ok","msg","destroyed"}.
static func lock_affix(item: Dictionary, idx: int) -> Dictionary:
	var why := can_apply(item, "selo")
	if why != "":
		return _res(false, why)
	var affixes: Array = item.get("affixes", [])
	if idx < 0 or idx >= affixes.size():
		return _res(false, "Afixo inválido.")
	affixes[idx]["locked"] = true
	return _res(true, "Afixo travado: %s." % DB.mod_text(affix_mod(affixes[idx])))

# ================================================================== BANCADA DO ARTESÃO (GDD §9.5)
static func bench_index(item: Dictionary) -> int:
	var affixes: Array = item.get("affixes", [])
	for i in range(affixes.size()):
		if bool(affixes[i].get("bench", false)):
			return i
	return -1

## "" se a bancada pode adicionar um afixo; senão, o motivo.
static func bench_block_reason(item: Dictionary) -> String:
	if item.is_empty():
		return "Nenhum item selecionado."
	if rarity_of(item) == 3:
		return "Itens Únicos não podem ser modificados."
	if bench_index(item) >= 0:
		return "Este item já tem um afixo de bancada (remova-o para trocar)."
	if _open_types(item, maxi(rarity_of(item), 1)).is_empty():
		return "Não há espaço para novos afixos."
	return ""

## Afixos que a bancada pode adicionar agora (valor fixo no meio da faixa, melhor tier entre T5/T4):
## [{"id","type","tier","value","text","range","cost": {moeda: n}}]. Item Normal vira Mágico.
static func bench_options(item: Dictionary) -> Array:
	var out: Array = []
	if bench_block_reason(item) != "":
		return out
	var types := _open_types(item, maxi(rarity_of(item), 1))
	var slot := str(item.get("slot", ""))
	var ilvl := int(item.get("ilvl", 1))
	for id in ItemDB.AFFIXES:
		var def: Dictionary = ItemDB.AFFIXES[id]
		if not types.has(def.type) or not def.slots.has(slot) or has_affix(item, id):
			continue
		var tier := 0
		if ItemDB.tier_available(def, 4, ilvl):
			tier = 4
		elif ItemDB.tier_available(def, 5, ilvl):
			tier = 5
		if tier == 0:
			continue
		var value := _tier_value(def, tier, null, 0.5)
		out.append({
			"id": id, "type": str(def.type), "tier": tier, "value": value,
			"text": DB.mod_text({"stat": str(def.stat), "kind": str(def.kind), "value": value}),
			"range": _range_text(def, tier),
			"cost": BENCH_ADD_COST[tier].duplicate(),
		})
	return out

## Adiciona o afixo escolhido (máx. 1 de bancada por item). NÃO cobra: a tela paga res.cost se ok.
## Devolve {"ok","msg","destroyed","cost"}.
static func bench_add(item: Dictionary, affix_id: String) -> Dictionary:
	var why := bench_block_reason(item)
	if why != "":
		return _res(false, why)
	for o in bench_options(item):
		if str(o.id) == affix_id:
			if rarity_of(item) == 0:
				item["rarity"] = 1
			var a := _new_affix(affix_id, int(o.tier), float(o.value))
			a["bench"] = true
			item.affixes.append(a)
			_sort_affixes(item)
			_refresh_name(item)
			var res := _res(true, "Bancada: adicionado %s (T%d)." % [str(o.text), int(o.tier)])
			res["cost"] = o.cost
			return res
	return _res(false, "Este afixo não pode ser adicionado a este item.")

static func bench_remove_cost(item: Dictionary, idx: int) -> Dictionary:
	var affixes: Array = item.get("affixes", [])
	if idx >= 0 and idx < affixes.size() and bool(affixes[idx].get("bench", false)):
		return BENCH_REMOVE_OWN_COST.duplicate()
	return BENCH_REMOVE_COST.duplicate()

## Remove o afixo idx (qualquer um, inclusive travado). NÃO cobra: a tela paga res.cost se ok.
static func bench_remove(item: Dictionary, idx: int) -> Dictionary:
	if item.is_empty():
		return _res(false, "Nenhum item selecionado.")
	if rarity_of(item) == 3:
		return _res(false, "Itens Únicos não podem ser modificados.")
	var affixes: Array = item.get("affixes", [])
	if idx < 0 or idx >= affixes.size():
		return _res(false, "Afixo inválido.")
	var cost := bench_remove_cost(item, idx)
	var removed: Dictionary = affixes[idx]
	affixes.remove_at(idx)
	_refresh_name(item)
	var res := _res(true, "Bancada: removido %s." % DB.mod_text(affix_mod(removed)))
	res["cost"] = cost
	return res

# ------------------------------------------------------------------ custos (moedas do GameState)
static func cost_text(cost: Dictionary) -> String:
	var parts := PackedStringArray()
	for cid in cost:
		var c: Dictionary = DB.CURRENCIES.get(cid, {})
		parts.append("%d %s" % [int(cost[cid]), str(c.get("name", cid))])
	return " + ".join(parts) if not parts.is_empty() else "grátis"

static func can_afford(cost: Dictionary) -> bool:
	for cid in cost:
		if GameState.currency(cid) < int(cost[cid]):
			return false
	return true

## Gasta o custo inteiro (ou nada). Devolve false se faltar moeda.
static func pay(cost: Dictionary) -> bool:
	if not can_afford(cost):
		return false
	for cid in cost:
		GameState.spend_currency(cid, int(cost[cid]))
	return true
