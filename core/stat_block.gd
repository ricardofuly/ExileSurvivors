class_name StatBlock
extends RefCounted
## Pilha de modificadores (GDD §16.5): flat, increased (aditivo) e more (multiplicativo).
## valor = (base + Σflat) × (1 + Σinc) × Π(1 + more_i)

var flat: Dictionary = {}
var inc: Dictionary = {}
var more: Dictionary = {}

func add(stat: String, kind: String, value: float) -> void:
	match kind:
		"flat":
			flat[stat] = flat.get(stat, 0.0) + value
		"inc":
			inc[stat] = inc.get(stat, 0.0) + value
		"more":
			more[stat] = more.get(stat, 1.0) * (1.0 + value)

func add_mod(m: Dictionary, mult: float = 1.0) -> void:
	if m.kind == "more":
		# "more" empilhado por nível: aplica uma vez por nível
		var n := int(round(mult))
		for i in range(maxi(n, 1)):
			add(m.stat, "more", m.value)
	else:
		add(m.stat, m.kind, m.value * mult)

func add_mods(mods: Array, mult: float = 1.0) -> void:
	for m in mods:
		add_mod(m, mult)

func merge(other: StatBlock) -> void:
	for k in other.flat:
		flat[k] = flat.get(k, 0.0) + other.flat[k]
	for k in other.inc:
		inc[k] = inc.get(k, 0.0) + other.inc[k]
	for k in other.more:
		more[k] = more.get(k, 1.0) * other.more[k]

func clone() -> StatBlock:
	var s := StatBlock.new()
	s.flat = flat.duplicate()
	s.inc = inc.duplicate()
	s.more = more.duplicate()
	return s

func f(stat: String) -> float:
	return flat.get(stat, 0.0)

func i(stat: String) -> float:
	return inc.get(stat, 0.0)

func m(stat: String) -> float:
	return more.get(stat, 1.0)

func has_flag(stat: String) -> bool:
	return flat.get(stat, 0.0) >= 1.0

## (base + flat) × (1 + inc) × more
func val(stat: String, base: float = 0.0) -> float:
	return (base + flat.get(stat, 0.0)) * maxf(0.0, 1.0 + inc.get(stat, 0.0)) * more.get(stat, 1.0)

## Soma de "Aumentado" de várias chaves (ex.: damage + damage_fire + damage_projectile).
func inc_sum(stats: Array) -> float:
	var t := 0.0
	for s in stats:
		t += inc.get(s, 0.0)
	return t

## Produto de "Mais" de várias chaves.
func more_prod(stats: Array) -> float:
	var t := 1.0
	for s in stats:
		t *= more.get(s, 1.0)
	return t
