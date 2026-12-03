extends Node
## Únicos de Habilidade (GDD §9.8): dados, regras de engaste, limite de 2, loadout da run, tooltip,
## tela de Gemas e visual. O comportamento em jogo é coberto pelo bot:
##   godot --headless --path . -- --autorun --until=60 --uniques=warden_helm:area   (RUN_RESULT mostra "[item] ...")
## Uso: godot --headless --path . res://tests/test_item_skills.tscn

var checks := 0
var fails := 0

func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("  FALHA: ", msg)

func _ready() -> void:
	GameState.no_save = true
	GameState.new_game()
	_check_data()
	_check_rules()
	_check_ui()
	_check_fragments()
	print("TEST ITEM SKILLS: %d verificações, %d falhas" % [checks, fails])
	Visuals.reload_gear()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit(1 if fails > 0 else 0)

func _skill_uniques() -> Array:
	var out: Array = []
	for uid in ItemDB.UNIQUES:
		if ItemDB.UNIQUES[uid].has("skill"):
			out.append(uid)
	return out

func _check_data() -> void:
	var us := _skill_uniques()
	check(us.size() == 5, "esperava 5 Únicos de Habilidade, há %d" % us.size())
	var bosses := {}
	var slots := {}
	for uid in us:
		var u: Dictionary = ItemDB.UNIQUES[uid]
		check(ItemDB.ITEM_SKILLS.has(u.skill), uid + ": habilidade inexistente")
		check(ItemDB.BASES.has(u.base), uid + ": base inexistente")
		check(DB.BIOMES.has(u.get("boss", "")), uid + ": chefe/bioma inexistente")
		bosses[u.boss] = true
		slots[ItemDB.BASES[u.base].slot] = true
		var neg := false
		for m in u.mods:
			if (float(m.value) < 0.0) != Items.LOWER_IS_BETTER.has(str(m.stat)):
				neg = true
		check(neg, uid + ": sem contrapartida (mod negativo)")
		var d: Dictionary = ItemDB.ITEM_SKILLS[u.skill]
		for k in ["name", "type", "tags", "dmg", "dtype", "cd", "p", "desc", "awaken", "trigger"]:
			check(d.has(k), "%s: falta o campo %s" % [u.skill, k])
		check(DB.DMG_TYPES.has(d.dtype), u.skill + ": tipo de dano inválido")
		check(float(d.dmg) > 0.0, u.skill + ": sem dano")
	check(bosses.size() == 5, "os 5 devem vir de chefes diferentes")
	check(slots.size() == 5, "os 5 devem ocupar slots diferentes")
	# fora do sorteio e da Fortuna
	for slot in ["", "armor", "amulet", "offhand", "helmet", "boots"]:
		for uid in ItemDB.uniques_for(slot):
			check(not ItemDB.UNIQUES[uid].has("skill"), "Único de Habilidade no sorteio comum: " + uid)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in range(400):
		var it := Items.generate(30, 3, "", rng)
		check(Items.item_skill_of(it) == "", "drop aleatório gerou Único de Habilidade")
		if Items.item_skill_of(it) != "":
			break
	# item gerado
	for uid in us:
		var it2 := Items.make_unique(uid, 30)
		check(it2.get("skill", "") == ItemDB.UNIQUES[uid].skill and int(it2.get("sockets", 0)) == ItemDB.ITEM_SOCKETS and (it2.supports as Array).is_empty(),
			uid + ": item sem habilidade/engastes")
		check(Items.tooltip_bbcode(it2).contains("Habilidade de Item"), uid + ": tooltip sem a habilidade")
		check(Visuals.item_icon_for(it2) != null and Visuals.item_icon_for(it2) != Visuals.item_icon(str(it2.base)), uid + ": sem ícone próprio")

func _check_rules() -> void:
	var eq: Dictionary = GameState.chr.equipment
	var helm := Items.make_unique("warden_helm", 30)
	var plate := Items.make_unique("guardian_plate", 30)
	var steps := Items.make_unique("faceless_steps", 30)
	for it in [helm, plate, steps]:
		GameState.stash().append(it)
	GameState.equip(helm, "helmet")
	GameState.equip(plate, "armor")
	check(GameState.skill_items().size() == 2, "deveria haver 2 Únicos de Habilidade equipados")
	check(GameState.equip_block_reason(steps, "boots") != "", "o terceiro Único de Habilidade deveria ser bloqueado")
	GameState.equip(steps, "boots")
	check(eq.get("boots") == null or not is_same(eq.get("boots"), steps), "GameState.equip ignorou o limite de 2")
	check(GameState.equip_block_reason(steps, "armor") == "", "trocar um Único de Habilidade pelo outro no mesmo slot deveria poder")
	# engastes
	# exatamente N cópias livres (o personagem inicial já usa alguns suportes na gema dele)
	for e in [["area", 1], ["multi", 2], ["death_trigger", 1], ["leech", 1]]:
		GameState.data.owned_supports[e[0]] = int(GameState.data.owned_supports.get(e[0], 0)) + int(e[1]) - GameState.supports_free(e[0])
	check(GameState.item_can_socket("helmet", "multi") != "", "Projéteis Múltiplos não deveria entrar no Farol (sem etiqueta projétil)")
	check(GameState.item_can_socket("helmet", "death_trigger") != "", "suporte de gatilho deveria ser proibido")
	check(GameState.item_socket("helmet", "area"), "Área Ampliada deveria entrar no Farol: " + GameState.item_can_socket("helmet", "area"))
	check(GameState.supports_free("area") == 0, "suporte no item deveria contar como em uso")
	check(GameState.item_can_socket("armor", "area") != "", "a única cópia já está em uso no elmo")
	check(GameState.item_socket("armor", "multi") and GameState.item_socket("armor", "leech"), "Represália deveria aceitar Projéteis Múltiplos e Sanguessuga")
	check(GameState.item_can_socket("armor", "area") != "", "sem engaste livre deveria bloquear")
	GameState.data.currencies["vinculo"] = 1
	check(GameState.item_add_socket("armor") and int(plate.sockets) == 3, "Vínculo deveria dar +1 engaste")
	check(not GameState.item_add_socket("armor"), "sem Vínculo não deveria dar engaste")
	var lo := GameState.item_loadout()
	check(lo.size() == 2, "loadout de itens deveria ter 2 habilidades")
	for l in lo:
		if l.skill == "stone_reprisal":
			check(l.supports == ["multi", "leech"] and int(l.sockets) == 3, "loadout da Represália errado: %s" % str(l))
	# tirar o item devolve os suportes
	GameState.unequip("helmet")
	check((helm.supports as Array).is_empty() and GameState.supports_free("area") == 1, "desequipar deveria devolver os suportes")
	GameState.equip(steps, "boots")
	check(is_same(eq.get("boots"), steps), "com uma vaga livre, deveria equipar o terceiro")

func _check_ui() -> void:
	var scr: Control = Control.new()
	scr.set_script(load("res://hub/screen_gems.gd"))
	scr.size = Vector2(1500, 860)
	add_child(scr)
	var found := false
	for l in scr.find_children("*", "Label", true, false):
		if (l as Label).text.begins_with("HABILIDADES DE ITEM (2/"):
			found = true
	check(found, "tela de Gemas sem a faixa de Habilidades de Item")
	scr.call("open_item_support_picker", "armor", -1)
	var titles := 0
	for r in scr.find_children("*", "RichTextLabel", true, false):
		if (r as RichTextLabel).text.contains("Funciona em"):
			titles += 1
	check(titles > 0, "seletor de suporte do item vazio")
	scr.queue_free()
	var a := Visuals.make_class_actor("vanguarda", 1.9, GameState.chr.equipment)
	add_child(a)
	if a.ok:
		check(a.skeleton.has_node("gear_uniq_guardian_plate"), "o jogador deveria vestir o visual próprio da Couraça do Guardião")
	a.queue_free()

## Carta "Fragmento de Suporte" (run/cards.gd): engaste livre de Habilidade de Item também é destino,
## respeitando etiquetas e sem suportes de gatilho. Usa uma run falsa só com o que as cartas leem.
class FakeItems:
	var slots: Array = []

class FakeSkills:
	var slots: Array = []
	var items := FakeItems.new()
	func free_sockets(s: Dictionary) -> int:
		return int(s.sockets) - (s.supports as Array).size()
	func all_supports(s: Dictionary) -> Array:
		return (s.supports as Array) + (s.absorbed as Array)
	func gem_def(s: Dictionary) -> Dictionary:
		return ItemDB.ITEM_SKILLS[s.item_skill] if s.has("item_skill") else DB.GEMS[s.gem]
	func skill_name(s: Dictionary) -> String:
		return gem_def(s).name

class FakeRun:
	var skills := FakeSkills.new()

func _check_fragments() -> void:
	var fr := FakeRun.new()
	for k in range(ItemDB.ITEM_SKILLS.size()):
		var sk: String = ItemDB.ITEM_SKILLS.keys()[k]
		fr.skills.items.slots.append({"idx": 8 + k, "gem": "", "item_skill": sk, "supports": [], "absorbed": [], "sockets": 2, "c_t": 1.0})
	var cards = load("res://run/cards.gd").new(fr)
	var seen := {}
	for rep in range(40):
		for c in cards._fragment_cards():
			var s: Dictionary = cards._slot_by_idx(int(c.slot))
			check(not s.is_empty() and s.has("item_skill"), "carta de fragmento sem slot de item")
			if s.is_empty():
				continue
			var sid: String = c.support
			check(not ItemDB.ITEM_FORBIDDEN_SUPPORTS.has(sid), "fragmento de gatilho oferecido para item: " + sid)
			var req: Array = DB.SUPPORTS[sid].req
			var tags: Array = ItemDB.ITEM_SKILLS[s.item_skill].tags
			var ok := req.is_empty()
			for t in req:
				if tags.has(t):
					ok = true
			check(ok, "fragmento %s incompatível com %s" % [sid, s.item_skill])
			seen[s.item_skill] = true
	check(seen.size() == ItemDB.ITEM_SKILLS.size(), "nem toda Habilidade de Item recebeu oferta de fragmento: %s" % str(seen.keys()))
	# aplicar: entra no engaste livre e renova o snapshot
	var target: Dictionary = fr.skills.items.slots[0]
	var card := {"kind": "frag", "slot": target.idx, "support": "cadence"}
	cards.apply(card)
	check((target.supports as Array).has("cadence") and float(target.c_t) <= 0.0, "aplicar fragmento no item falhou")
	target.supports.append("brutal")
	cards.apply({"kind": "frag", "slot": target.idx, "support": "leech"})
	check(not (target.supports as Array).has("leech"), "fragmento entrou em item sem engaste livre")
