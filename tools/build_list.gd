extends Node
## Ferramenta: monta e MEDE as builds de referência do jogo (lista para jogadores e para balancear).
##   godot --headless --path . res://tools/build_list.tscn -- --out=ARQUIVO.json
## Cada build: classe, Ascendência (nós escolhidos), skill principal + suportes (+ evolução), keystone,
## únicos e skills de apoio. A árvore é montada pela mesma busca gulosa de tests/test_passives.gd
## (71 pontos, com o peso ofensivo/defensivo da build) e o keystone é alocado no fim. Mede DPS e Vida
## Efetiva com o modelo do teste (calc() real de run/skills.gd, gema nível 8).

const BUILDS := [
	# ------------------------------------------------------------------ VANGUARDA
	{"id": "abalo_eterno", "name": "Abalo Eterno", "class": "vanguarda", "asc": "colosso",
		"asc_nodes": ["Ossos de Pedra", "Pele de Pedra", "Raízes Fundas", "Titã", "Massa", "Inabalável", "Pulso Forte", "Sangue Antigo"],
		"gem": "seismic", "supports": ["brutal", "echo", "area", "aftershock", "ancestral"], "evo": "eternal_quake",
		"keystone": "ks_resolute", "uniques": ["titan_wall"], "secondary": ["warcry", "banner", "golem"], "w_off": 0.5,
		"style": "Corpo a corpo de área. Ondas sísmicas em 360° com Eco e Abalo Secundário; Técnica Resoluta troca o crítico por 30% Mais dano. Muralha do Titã e o Colosso seguram a horda na cara.",
		"pros": "Muito resistente, limpa em volta sem mirar", "cons": "Lento; precisa chegar perto"},
	{"id": "falha_tectonica", "name": "Falha Tectônica Sangrenta", "class": "vanguarda", "asc": "carniceiro",
		"asc_nodes": ["Fio da Lâmina", "Lâmina Serrilhada", "Execução", "Cheiro de Sangue", "Massacre", "Glutão", "Festim", "Frenesi de Sangue"],
		"gem": "quake", "supports": ["aftershock", "area", "bleed", "brutal", "multistrike"], "evo": "tectonic_fault",
		"keystone": "ks_blood_pact", "uniques": [], "secondary": ["warcry", "seismic"], "w_off": 0.65,
		"style": "Rachaduras que se ramificam e explodem duas vezes, com sangramento e Execução. Pacto de Sangue troca a regeneração por sanguessuga: quanto mais bate, mais cura.",
		"pros": "Dano em rajadas enormes, cura batendo", "cons": "Parado não cura; sofre contra chefes que fogem"},
	{"id": "ceifador_orbital", "name": "Ceifador Orbital Crítico", "class": "vanguarda", "asc": "carniceiro",
		"asc_nodes": ["Fio da Lâmina", "Lâmina Serrilhada", "Cheiro de Sangue", "Massacre", "Glutão", "Festim", "Fúria", "Banquete"],
		"gem": "blades", "supports": ["crit_focus", "area", "brutal", "leech", "wither"], "evo": "orbital_reaper",
		"keystone": "ks_glass_soul", "uniques": ["executioner"], "secondary": ["warcry", "quake"], "w_off": 0.7,
		"style": "Lâminas em órbita que viram ceifas gigantes. Vai até o Olho Letal (crítico) e pega Alma de Vidro: 50% Mais dano, metade da Vida. Andar no meio da horda É o ataque.",
		"pros": "Dano contínuo sem mirar, ótimo com Massacre", "cons": "Vida baixa; longa viagem até o crítico"},
	{"id": "senhor_brasas", "name": "Senhor das Brasas", "class": "vanguarda", "asc": "colosso",
		"asc_nodes": ["Ossos de Pedra", "Pele de Pedra", "Raízes Fundas", "Titã", "Massa", "Inabalável", "Pulso Forte", "Sangue Antigo"],
		"gem": "fissure", "supports": ["added_fire", "brutal", "multistrike", "penetration", "area"], "evo": "",
		"keystone": "ks_avatar_fire", "uniques": ["ember_heart", "warden_helm"], "secondary": ["burning_presence", "warcry"], "w_off": 0.55,
		"style": "Fendas de lava em linha. Avatar do Fogo converte tudo em Fogo; Coração de Brasa e Presença Ardente empilham dano de Fogo e queimam quem chega perto.",
		"pros": "Alcance em linha, muito dano de Fogo", "cons": "Coração de Brasa tira 40% de resistência a Gelo"},
	{"id": "guardiao_totens", "name": "Guardião dos Totens", "class": "vanguarda", "asc": "colosso",
		"asc_nodes": ["Ossos de Pedra", "Pele de Pedra", "Muralha Viva", "Raízes Fundas", "Titã", "Massa", "Inabalável", "Pulso Forte"],
		"gem": "ancestral_totem", "supports": ["more_totems", "brutal", "area", "aftershock", "multistrike"], "evo": "",
		"keystone": "ks_unwavering", "uniques": ["titan_wall", "guardian_plate"], "secondary": ["sentinel_totem", "banner"], "w_off": 0.35,
		"style": "Planta totens que golpeiam o chão enquanto você aguenta. Postura Inabalável (sem esquiva, 25% Menos dano recebido) + Couraça do Guardião, que devolve golpes com a Represália de Pedra.",
		"pros": "A build mais resistente do jogo", "cons": "Sem esquiva; depende de ficar perto dos totens"},
	{"id": "escudo_ferro", "name": "Escudo de Ferro", "class": "vanguarda", "asc": "colosso",
		"asc_nodes": ["Ossos de Pedra", "Pele de Pedra", "Raízes Fundas", "Titã", "Massa", "Inabalável", "Muralha Viva", "Pulso Forte"],
		"gem": "shield_throw", "supports": ["chain", "fork", "pierce", "brutal", "knockback"], "evo": "",
		"keystone": "ks_iron_reflexes", "uniques": ["titan_wall"], "secondary": ["warcry", "blades"], "w_off": 0.45,
		"style": "Escudo arremessado que ricocheteia e volta. Reflexos de Ferro transforma a Esquiva da árvore em Armadura; a Muralha do Titã dá +300 Armadura e área.",
		"pros": "Alcance de projétil com defesa de tanque", "cons": "Dano em linha; precisa de alvos alinhados"},
	# ------------------------------------------------------------------ CAÇADORA
	{"id": "tormenta_laminas", "name": "Tormenta de Lâminas", "class": "cacadora", "asc": "atiradora",
		"asc_nodes": ["Mira", "Mãos Rápidas", "Salva Fantasma", "Chuva Fantasma", "Olho Morto", "Precisão", "Tiro na Nuca", "Gatilho Leve"],
		"gem": "dagger_fan", "supports": ["multi", "chain", "crit_focus", "pierce", "cadence"], "evo": "blade_storm",
		"keystone": "", "uniques": ["executioner"], "secondary": ["hunters_mark", "arrow_rain"], "w_off": 0.65,
		"style": "Adagas em todas as direções que ricocheteiam. Crítico pesado (Olho Letal + Olho Morto + Tiro na Nuca + Lâmina do Carrasco) e salvas fantasmas da Atiradora.",
		"pros": "Cobre a tela inteira, críticos enormes", "cons": "Pouca vida; depende do crítico"},
	{"id": "tornado_salva", "name": "Tornado em Salva", "class": "cacadora", "asc": "atiradora",
		"asc_nodes": ["Mira", "Mãos Rápidas", "Salva Fantasma", "Chuva Fantasma", "Leveza", "Vento nas Costas", "Gatilho Leve", "Olho Morto"],
		"gem": "tornado_shot", "supports": ["volley", "fork", "mirage", "pierce", "crit_focus"], "evo": "",
		"keystone": "", "uniques": ["triple_rain", "wind_steps"], "secondary": ["hunters_mark", "explosive_arrow"], "w_off": 0.6,
		"style": "A flecha voa até o maior grupo e se divide; Chuva Tripla e a Atiradora multiplicam projéteis, Pós-imagem repete tudo. Muito movimento com Passos do Vento.",
		"pros": "Mira sozinha no maior grupo, muito rápida", "cons": "Chuva Tripla tira 25% de dano por projétil"},
	{"id": "peste_toxica", "name": "Peste Tóxica", "class": "cacadora", "asc": "armadilheira",
		"asc_nodes": ["Pavio", "Engrenagem", "Campo Minado", "Pólvora Negra", "Botas Macias", "Passo Leve", "Rastro de Minas", "Pólvora Fina"],
		"gem": "toxic_rain", "supports": ["poison", "swift_affliction", "duration_long", "wither", "added_chaos"], "evo": "",
		"keystone": "ks_blackflame", "uniques": ["mud_mother_womb"], "secondary": ["gas_grenade", "contagion"], "w_off": 0.55,
		"style": "Poças de caos que envenenam e lentificam; Definhar e Aflição Rápida empilham. Pacto da Chama Negra transforma o Fogo da Granada de Gás em Caos, e o Ventre da Mãe do Lodo traz a Ninhada.",
		"pros": "Controle de área e dano que acumula", "cons": "Dano demora a subir; fraco em rajada"},
	{"id": "nuvem_incendiaria", "name": "Nuvem Incendiária", "class": "cacadora", "asc": "armadilheira",
		"asc_nodes": ["Pavio", "Engrenagem", "Campo Minado", "Pólvora Negra", "Botas Macias", "Passo Leve", "Rastro de Minas", "Pólvora Fina"],
		"gem": "gas_grenade", "supports": ["added_fire", "proliferation", "area", "swift_affliction", "cascade"], "evo": "incendiary_cloud",
		"keystone": "", "uniques": ["warden_helm"], "secondary": ["explosive_arrow", "ballista"], "w_off": 0.55,
		"style": "Nuvens de gás que se acendem sozinhas e deixam o chão em chamas; Proliferação espalha queimadura e veneno a cada morte. Rastro de Minas na esquiva.",
		"pros": "Área enorme, a horda se mata sozinha", "cons": "Pouco dano direto em chefe"},
	{"id": "mestra_armadilhas", "name": "Mestra das Armadilhas", "class": "cacadora", "asc": "armadilheira",
		"asc_nodes": ["Pavio", "Pólvora Fina", "Engenhos Encadeados", "Arsenal Completo", "Engrenagem", "Campo Minado", "Pólvora Negra", "Botas Macias"],
		"gem": "spike_trap", "supports": ["more_traps", "brutal", "cooldown", "area", "echo"], "evo": "",
		"keystone": "ks_fragile_immortal", "uniques": [], "secondary": ["ballista", "sentinel_totem"], "w_off": 0.6,
		"style": "Campo de armadilhas que detonam quando a horda pisa, com Balista e Totem Sentinela. Engenhos (área) e Imortal Frágil para negar o primeiro golpe.",
		"pros": "Dano altíssimo por acerto, ótimo em corredores", "cons": "Precisa atrair a horda até as armadilhas"},
	{"id": "lanca_tempestade", "name": "Lança da Tempestade Perpétua", "class": "cacadora", "asc": "atiradora",
		"asc_nodes": ["Mira", "Mãos Rápidas", "Salva Fantasma", "Chuva Fantasma", "Leveza", "Vento nas Costas", "Gatilho Leve", "Precisão"],
		"gem": "lightning_spear", "supports": ["chain", "pierce", "penetration", "momentum", "added_cold"], "evo": "",
		"keystone": "ks_perpetual_storm", "uniques": ["storm_eye"], "secondary": ["hunters_mark", "boomerang"], "w_off": 0.6,
		"style": "Lança arremessada na direção do movimento que solta raios a cada acerto. Tempestade Perpétua gira o elemento (Fogo→Gelo→Raio) e dá 25% Mais dano elemental; Ímpeto premia andar sem parar.",
		"pros": "Dano elemental alto e variado", "cons": "Elemento muda sozinho; Olho da Tempestade tira 30% de res. a Raio"},
	# ------------------------------------------------------------------ ARCANISTA
	{"id": "chuva_meteoros", "name": "Chuva de Meteoros", "class": "arcanista", "asc": "tempestuario",
		"asc_nodes": ["Faísca Interior", "Condutividade", "Arco Voltaico", "Estática", "Mente Elétrica", "Olho da Tempestade", "Céu Partido", "Tempestade Encarnada"],
		"gem": "fireball", "supports": ["multi", "area", "penetration", "added_fire", "concentrate"], "evo": "meteor_rain",
		"keystone": "ks_avatar_fire", "uniques": ["ember_heart"], "secondary": ["flame_wall", "frost_nova"], "w_off": 0.6,
		"style": "Bolas de Fogo que evoluem para meteoros pelo mapa inteiro. Muralha de Chamas dá fogo adicionado aos projéteis; Avatar do Fogo e Coração de Brasa elevam tudo a Fogo.",
		"pros": "Limpa a tela de longe", "cons": "Fraca contra Gelo (Coração de Brasa)"},
	{"id": "tempestade_viva", "name": "Tempestade Viva", "class": "arcanista", "asc": "tempestuario",
		"asc_nodes": ["Faísca Interior", "Condutor", "Sobrecarga", "Condutividade", "Céu Partido", "Mente Elétrica", "Olho da Tempestade", "Estática"],
		"gem": "chain_lightning", "supports": ["echo", "chain", "added_lightning", "penetration", "crit_focus"], "evo": "living_storm",
		"keystone": "ks_glass_soul", "uniques": ["storm_eye", "glass_skin"], "secondary": ["storm_orb", "spark"], "w_off": 0.75,
		"style": "Corrente de raios que persiste e salta pela tela toda. Canhão de vidro: Alma de Vidro + Pele de Vidro + Olho da Tempestade (+2 níveis de Raio). O Tempestuário chocando tudo.",
		"pros": "O maior DPS de Raio", "cons": "Muito frágil; erra pouco perdoa menos"},
	{"id": "estilhacos_ci", "name": "Estilhaços Imortais (CI)", "class": "arcanista", "asc": "tempestuario",
		"asc_nodes": ["Mente Elétrica", "Olho da Tempestade", "Arco Voltaico", "Estática", "Faísca Interior", "Condutividade", "Tempestade Encarnada", "Condutor"],
		"gem": "ice_lance", "supports": ["pierce", "fork", "added_cold", "penetration", "multi"], "evo": "shard_storm",
		"keystone": "ks_chaos_inoc", "uniques": ["glass_skin"], "secondary": ["frost_bomb", "frost_nova"], "w_off": 0.45,
		"style": "Lanças de gelo que se dividem e estilhaçam. Tudo em Escudo de Energia (Égide, Olho da Tempestade, Pele de Vidro) com Inoculação do Caos: Vida 1, imune a Caos, metade da Vida vira ES.",
		"pros": "Imune a Caos; ES recarrega sozinho", "cons": "Frascos e regeneração de Vida não ajudam"},
	{"id": "legiao_ossuaria", "name": "Legião Ossuária", "class": "arcanista", "asc": "invocador",
		"asc_nodes": ["Ossos Reforçados", "Mestre dos Mortos", "Vínculo Sombrio", "Exército sem Fim", "Alma Vinculada", "Égide das Almas", "Legião de Ossos", "Pacto Sombrio"],
		"gem": "skeletons", "supports": ["minion_life", "instability", "brutal", "cooldown", "duration_long"], "evo": "bone_legion_evo",
		"keystone": "", "uniques": ["swarm_crown"], "secondary": ["raging_spirits", "golem"], "w_off": 0.5,
		"style": "Exército de esqueletos gigantes que explodem e voltam em dobro; Coroa do Enxame (+2 lacaios), Necromancia e o Invocador. Você só anda e escolhe onde a briga acontece.",
		"pros": "Lacaios seguram a horda por você", "cons": "Coroa do Enxame tira 20% da Vida"},
	{"id": "pira_cadeia", "name": "Pira em Cadeia", "class": "arcanista", "asc": "invocador",
		"asc_nodes": ["Alma Vinculada", "Égide das Almas", "Sombra Fria", "Pacto Sombrio", "Ossos Reforçados", "Mestre dos Mortos", "Legião de Ossos", "Ritual"],
		"gem": "detonate_dead", "supports": ["proliferation", "area", "concentrate", "added_fire", "brutal"], "evo": "chain_pyre",
		"keystone": "ks_avatar_fire", "uniques": [], "secondary": ["skeletons", "flame_wall"], "w_off": 0.6,
		"style": "Cada cadáver explodido detona os vizinhos: na horda, a tela vira uma reação em cadeia. Esqueletos mantêm o Pacto Sombrio (30% Mais dano a cada 10 s).",
		"pros": "Explosões em cadeia; quanto mais horda, melhor", "cons": "Precisa de cadáveres para começar"},
	{"id": "olho_furacao", "name": "Olho do Furacão", "class": "arcanista", "asc": "tempestuario",
		"asc_nodes": ["Faísca Interior", "Condutor", "Sobrecarga", "Céu Partido", "Mente Elétrica", "Olho da Tempestade", "Estática", "Condutividade"],
		"gem": "storm_orb", "supports": ["echo", "duration_long", "added_lightning", "area", "cooldown"], "evo": "eye_of_storm",
		"keystone": "ks_oasis", "uniques": ["broken_clock", "storm_eye"], "secondary": ["chain_lightning", "frost_nova"], "w_off": 0.55,
		"style": "Um orbe que te segue, cresce e dispara o dobro de raios. Relógio Quebrado (recarga e duração) e Oásis (frasco de vida mais forte) para quem prefere não usar o utilitário.",
		"pros": "Zero mira, dano constante em volta", "cons": "Ruim contra inimigos à distância"},
	# ------------------------------------------------------------------ LACAIOS GERADOS (gemas novas)
	{"id": "chuva_ossos", "name": "Chuva de Ossos", "class": "cacadora", "asc": "atiradora",
		"asc_nodes": ["Mira", "Mãos Rápidas", "Salva Fantasma", "Chuva Fantasma", "Leveza", "Vento nas Costas", "Gatilho Leve", "Olho Morto"],
		"gem": "skeleton_archers", "supports": ["multi", "pierce", "minion_life", "cooldown", "brutal"], "evo": "",
		"keystone": "", "uniques": ["swarm_crown"], "secondary": ["arrow_rain", "hunters_mark"], "w_off": 0.55,
		"style": "Um pelotão de arqueiros esqueleto que guarda distância e atira no inimigo mais próximo. Como a gema é de projétil, Projéteis Múltiplos dá +2 arqueiros e a árvore de projéteis (Salva) e a Atiradora valem para eles; a Coroa do Enxame põe mais 2 em campo.",
		"pros": "Dano de longe, os lacaios seguram a horda", "cons": "Alvo único médio; a Coroa tira 20% da Vida",
		"test": "Bot T1, 2 runs: morreu aos 4:38 e aos 10:30 (o Leque de Adagas, na mesma condição, morreu aos 1:38 e 4:56)."},
	{"id": "tempestade_ossos", "name": "Tempestade de Ossos", "class": "arcanista", "asc": "tempestuario",
		"asc_nodes": ["Faísca Interior", "Condutor", "Sobrecarga", "Condutividade", "Céu Partido", "Mente Elétrica", "Olho da Tempestade", "Estática"],
		"gem": "skeleton_mages", "supports": ["minion_life", "added_lightning", "area", "penetration", "cooldown"], "evo": "",
		"keystone": "", "uniques": ["storm_eye"], "secondary": ["frost_nova", "storm_orb"], "w_off": 0.55,
		"style": "Magos esqueleto disparam raios arcanos que explodem em área: o especialista em limpar a horda. São de Raio, então o Olho da Tempestade (+2 níveis de gemas de Raio) e o Tempestuário valem para eles.",
		"pros": "A maior limpeza de horda entre os lacaios", "cons": "Fraco contra alvo único (chefe)",
		"test": "Bot T1, 2 runs: morreu aos 5:53 e aos 8:58 (a Bola de Fogo, na mesma condição, morreu aos 2:00 e 5:51)."},
	{"id": "legiao_espectral", "name": "Legião Espectral", "class": "arcanista", "asc": "invocador",
		"asc_nodes": ["Ossos Reforçados", "Mestre dos Mortos", "Vínculo Sombrio", "Exército sem Fim", "Alma Vinculada", "Égide das Almas", "Legião de Ossos", "Pacto Sombrio"],
		"gem": "spectres", "supports": ["minion_life", "added_chaos", "wither", "cooldown", "swift_affliction"], "evo": "",
		"keystone": "", "uniques": ["swarm_crown", "archivist_lantern"], "secondary": ["skeletons", "contagion"], "w_off": 0.5,
		"style": "Espectros rápidos atravessam a horda com dano de Caos e drenam vida para você (2% do dano). Com Guerreiros Esqueleto na frente e o Invocador, é a build de lacaios mais resistente.",
		"pros": "Cura pelo dreno, Caos ignora resistências comuns", "cons": "Precisa de lacaios vivos para o Pacto Sombrio",
		"test": "Bot T1, 2 runs: venceu o chefe numa (10:33) e morreu aos 10:20 na outra (Guerreiros + Espectros venceram as duas)."},
	{"id": "arquivista_vazio", "name": "Arquivista do Vazio", "class": "arcanista", "asc": "invocador",
		"asc_nodes": ["Alma Vinculada", "Égide das Almas", "Sombra Fria", "Pacto Sombrio", "Ossos Reforçados", "Mestre dos Mortos", "Vínculo Sombrio", "Exército sem Fim"],
		"gem": "contagion", "supports": ["added_chaos", "proliferation", "wither", "swift_affliction", "area"], "evo": "",
		"keystone": "ks_blackflame", "uniques": ["archivist_lantern", "faceless_steps"], "secondary": ["skeletons", "detonate_dead"], "w_off": 0.55,
		"style": "Contágio espalha veneno a cada morte; a Lanterna do Arquivista faz as almas orbitarem e a Fenda do Vazio (Passos do Sem-Rosto) abre na esquiva. Tudo em Caos com o Pacto da Chama Negra.",
		"pros": "Caos ignora resistências comuns; contágio em cadeia", "cons": "Lento para matar alvos isolados"},
]

var tester: Node

func _ready() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	GameState.no_save = true
	GameState.new_game()
	tester = load("res://tests/test_passives.gd").new()
	tester.nodes = PassiveTree.nodes()
	tester.fake = tester.FakeRun.new()
	tester.skills_node = load("res://run/skills.gd").new()
	tester.skills_node.run = tester.fake
	tester.gem_level = DB.GEM_MAX_LEVEL
	var rows: Array = []
	for b: Dictionary in BUILDS:
		rows.append(_eval(b))
		print("BUILD %-28s DPS %8.0f · Vida Efetiva %6.0f · árvore ×%.2f" % [b.name, rows[-1].dps, rows[-1].ehp, rows[-1].tree_x])
	tester.skills_node.free()
	tester.free()
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify(rows, " "))
		f.close()
	get_tree().quit()

func _asc_mods(asc: String, names: Array) -> Array:
	var mods: Array = []
	for n in DB.ASCENDANCIES[asc].nodes:
		if names.has(n.name):
			mods.append_array(n.mods)
	return mods

func _eval(b: Dictionary) -> Dictionary:
	var cid: String = b.class
	tester.sup_override = b.supports
	tester.evo_override = b.evo
	var extra: Array = _asc_mods(b.asc, b.asc_nodes)
	for u in b.uniques:
		extra.append_array(ItemDB.UNIQUES[u].mods)
	# sem árvore (só classe + gema + Ascendência + únicos) e com a árvore completa
	tester.extra_mods = extra
	var m0: Dictionary = tester.measure(cid, [], {}, b.gem)
	var reserve := 0
	if b.keystone != "":
		reserve = PassiveTree.path_to([], b.keystone, cid).size()
	var g: Dictionary = tester._greedy(cid, tester.POINTS_MAX - reserve, b.w_off, b.gem, true)
	var alloc: Array = g.alloc
	if b.keystone != "":
		var path := PassiveTree.path_to(alloc, b.keystone, cid)
		# o caminho a partir da build pode ser menor que a reserva: completa com a busca gulosa
		alloc = alloc + path
	var m1: Dictionary = tester.measure(cid, alloc, {}, b.gem)
	# aglomerados visitados (ordem de alocação)
	var clusters: Array = []
	var names := {}
	for c in PassiveTree.clusters():
		names[c.id] = c.name
	for id in alloc:
		var cl: String = tester.nodes[id].get("cluster", "")
		if cl != "" and names.has(cl) and not clusters.has(names[cl]):
			clusters.append(names[cl])
	var notables: Array = []
	for id in alloc:
		if tester.nodes[id].type == "notable":
			notables.append(tester.nodes[id].name)
	var sup_names: Array = []
	for s in b.supports:
		sup_names.append(DB.SUPPORTS[s].name)
	var sec: Array = []
	for s in b.secondary:
		sec.append(DB.GEMS[s].name)
	var uq: Array = []
	for u in b.uniques:
		uq.append(ItemDB.UNIQUES[u].name)
	var row := b.duplicate(true)
	row.merge({
		"class_name": DB.CLASSES[cid].name, "asc_name": DB.ASCENDANCIES[b.asc].name, "gem_name": DB.GEMS[b.gem].name,
		"gem_tags": DB.GEMS[b.gem].tags, "dtype": DB.GEMS[b.gem].dtype, "support_names": sup_names,
		"evo_name": DB.EVOLUTIONS[b.evo].name if b.evo != "" else "", "evo_desc": DB.EVOLUTIONS[b.evo].desc if b.evo != "" else "",
		"keystone_name": tester.nodes[b.keystone].name if b.keystone != "" else "",
		"keystone_desc": tester.nodes[b.keystone].get("desc", "") if b.keystone != "" else "",
		"unique_names": uq, "secondary_names": sec, "clusters": clusters, "notables": notables, "points": alloc.size(),
		"dps": m1.dps, "ehp": m1.ehp, "dps0": m0.dps, "ehp0": m0.ehp, "tree_x": sqrt((m1.dps / m0.dps) * (m1.ehp / m0.ehp)),
	}, true)
	return row
