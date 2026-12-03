extends Node
## DB — todo o conteúdo data-driven do protótipo (GDD §16.6).
## Convenção de modificador (usada por itens, árvore, boons, suportes, mods de mapa):
##   {"stat": "<chave de STATS>", "kind": "flat" | "inc" | "more", "value": float}
##   inc/more são frações: inc 0.25 = +25% Aumentado; more 0.20 = ×1,20 Mais (negativo = Menos).
##   flat de resistências/esquiva/crítico é em pontos percentuais (30 = 30%).

# ---------------------------------------------------------------- STATS
# fmt: "flat" (número), "pct" (flat já em %), "frac" (fração exibida como %)
const STATS := {
	"life": {"name": "Vida", "fmt": "flat"},
	"es": {"name": "Escudo de Energia", "fmt": "flat"},
	"armor": {"name": "Armadura", "fmt": "flat"},
	"evasion": {"name": "Esquiva", "fmt": "pct"},
	"res_fire": {"name": "Resistência a Fogo", "fmt": "pct"},
	"res_cold": {"name": "Resistência a Gelo", "fmt": "pct"},
	"res_lightning": {"name": "Resistência a Raio", "fmt": "pct"},
	"res_chaos": {"name": "Resistência a Caos", "fmt": "pct"},
	"res_all": {"name": "Todas as Resistências", "fmt": "pct"},
	"life_regen": {"name": "Regeneração de Vida/s", "fmt": "flat"},
	"life_regen_pct": {"name": "Regeneração de Vida %/s", "fmt": "pct"},
	"move_speed": {"name": "Velocidade de Movimento", "fmt": "frac"},
	"damage": {"name": "Dano", "fmt": "frac"},
	"damage_phys": {"name": "Dano Físico", "fmt": "frac"},
	"damage_fire": {"name": "Dano de Fogo", "fmt": "frac"},
	"damage_cold": {"name": "Dano de Gelo", "fmt": "frac"},
	"damage_lightning": {"name": "Dano de Raio", "fmt": "frac"},
	"damage_chaos": {"name": "Dano de Caos", "fmt": "frac"},
	"damage_elemental": {"name": "Dano Elemental", "fmt": "frac"},
	"damage_projectile": {"name": "Dano de Projétil", "fmt": "frac"},
	"damage_area": {"name": "Dano em Área", "fmt": "frac"},
	"damage_melee": {"name": "Dano Corpo a Corpo", "fmt": "frac"},
	"damage_minion": {"name": "Dano de Lacaios", "fmt": "frac"},
	"damage_orbital": {"name": "Dano Orbital", "fmt": "frac"},
	"damage_trap": {"name": "Dano de Armadilhas e Totens", "fmt": "frac"},
	"damage_dot": {"name": "Dano ao Longo do Tempo", "fmt": "frac"},
	"added_phys": {"name": "Dano Físico Adicionado", "fmt": "flat"},
	"added_fire": {"name": "Dano de Fogo Adicionado", "fmt": "flat"},
	"added_cold": {"name": "Dano de Gelo Adicionado", "fmt": "flat"},
	"added_lightning": {"name": "Dano de Raio Adicionado", "fmt": "flat"},
	"added_chaos": {"name": "Dano de Caos Adicionado", "fmt": "flat"},
	"crit_chance": {"name": "Chance de Crítico", "fmt": "frac"},      # inc sobre a base de 5%; flat = pontos %
	"crit_mult": {"name": "Multiplicador de Crítico", "fmt": "pct"},  # flat em pontos % sobre a base 150%
	"cooldown": {"name": "Recuperação de Ciclo", "fmt": "frac"},      # inc positivo = skills mais rápidas (teto 60%)
	"area": {"name": "Área de Efeito", "fmt": "frac"},
	"proj_speed": {"name": "Velocidade de Projétil", "fmt": "frac"},
	"proj_count": {"name": "Projéteis Adicionais", "fmt": "flat"},
	"duration": {"name": "Duração de Efeitos", "fmt": "frac"},
	"magnet": {"name": "Raio de Coleta", "fmt": "frac"},
	"xp_gain": {"name": "Ganho de XP", "fmt": "frac"},
	"loot_qty": {"name": "Quantidade de Loot", "fmt": "frac"},
	"loot_rarity": {"name": "Raridade de Loot", "fmt": "frac"},
	"str": {"name": "Força", "fmt": "flat"},
	"dex": {"name": "Destreza", "fmt": "flat"},
	"int": {"name": "Inteligência", "fmt": "flat"},
	"gem_level": {"name": "Nível de todas as Gemas", "fmt": "flat"},
	"gem_level_projectile": {"name": "Nível de Gemas de Projétil", "fmt": "flat"},
	"gem_level_area": {"name": "Nível de Gemas de Área", "fmt": "flat"},
	"gem_level_melee": {"name": "Nível de Gemas Corpo a Corpo", "fmt": "flat"},
	"gem_level_fire": {"name": "Nível de Gemas de Fogo", "fmt": "flat"},
	"gem_level_cold": {"name": "Nível de Gemas de Gelo", "fmt": "flat"},
	"gem_level_lightning": {"name": "Nível de Gemas de Raio", "fmt": "flat"},
	"gem_level_minion": {"name": "Nível de Gemas de Lacaio", "fmt": "flat"},
	"flask_charges": {"name": "Cargas de Frasco", "fmt": "flat"},
	"flask_heal": {"name": "Cura do Frasco", "fmt": "frac"},
	"dodge_cd": {"name": "Recuperação da Esquiva", "fmt": "frac"},    # inc positivo = cooldown menor
	"dodge_iframes": {"name": "Invulnerabilidade da Esquiva", "fmt": "frac"},
	"life_leech": {"name": "Sanguessuga de Vida", "fmt": "pct"},       # flat: % do dano
	"damage_taken": {"name": "Dano Recebido", "fmt": "frac"},          # usar kind "more"
	"ailment_chance": {"name": "Chance de Ailment", "fmt": "frac"},
	"minion_count": {"name": "Lacaios Adicionais", "fmt": "flat"},
	"spirit": {"name": "Espírito", "fmt": "flat"},
	"luck": {"name": "Sorte", "fmt": "flat"},                          # >=1: 4ª carta no level-up
	# flags (flat >= 1 liga) — keystones/ascendências
	"ks_blood_pact": {"name": "Pacto de Sangue", "fmt": "flag"},           # sem regen; +1,5% sanguessuga
	"ks_perpetual_storm": {"name": "Tempestade Perpétua", "fmt": "flag"},  # skills trocam de elemento ciclicamente, +25% Mais dano elemental
	"ks_fragile_immortal": {"name": "Imortal Frágil", "fmt": "flag"},      # 1º dano da run negado; depois +15% dano recebido
	"asc_living_wall": {"name": "Muralha Viva", "fmt": "flag"},            # 1º golpe a cada 8 s ignorado
	"asc_execute": {"name": "Execução", "fmt": "flag"},                    # inimigos comuns com <15% de vida morrem ao serem atingidos
	"asc_phantom_volley": {"name": "Salva Fantasma", "fmt": "flag"},       # a cada 4º disparo de projétil, repete a salva
	"asc_trap_master": {"name": "Engenhos Encadeados", "fmt": "flag"},     # armadilhas/totens: +1 por lançamento
	"asc_overcharge": {"name": "Sobrecarga", "fmt": "flag"},               # choque é 2× mais forte
	"asc_bone_legion": {"name": "Legião de Ossos", "fmt": "flag"},         # lacaios explodem ao morrer e renascem
	"asc_quake_steps": {"name": "Passos Sísmicos", "fmt": "flag"},         # onda de choque a cada 3 s andando
	"asc_massacre": {"name": "Massacre", "fmt": "flag"},                   # acúmulos por abate: 3% Mais dano cada (máx. 10)
	"asc_feast": {"name": "Banquete", "fmt": "flag"},                      # abates curam 1% da vida
	"asc_phantom_rain": {"name": "Chuva Fantasma", "fmt": "flag"},         # salva extra a cada 6 s
	"asc_mine_trail": {"name": "Rastro de Minas", "fmt": "flag"},          # 3 minas na esquiva
	"asc_sky_split": {"name": "Céu Partido", "fmt": "flag"},               # raio a cada 4 s
	"asc_storm_dodge": {"name": "Tempestade Encarnada", "fmt": "flag"},    # nova de raio na esquiva
	"asc_dark_pact": {"name": "Pacto Sombrio", "fmt": "flag"},             # 30% Mais dano por 4 s a cada 10 s com lacaios
	"ks_resolute": {"name": "Técnica Resoluta", "fmt": "flag"},            # nunca crítico; 30% Mais dano
	"ks_iron_reflexes": {"name": "Reflexos de Ferro", "fmt": "flag"},      # esquiva vira armadura (×20)
	"ks_chaos_inoc": {"name": "Inoculação do Caos", "fmt": "flag"},        # vida 1, imune a caos
	"ks_avatar_fire": {"name": "Avatar do Fogo", "fmt": "flag"},           # todo dano não-caos vira fogo
	"ks_unwavering": {"name": "Postura Inabalável", "fmt": "flag"},        # sem esquiva
	"ks_blackflame": {"name": "Pacto da Chama Negra", "fmt": "flag"},      # fogo vira caos
	"ks_oasis": {"name": "Oásis", "fmt": "flag"},                          # sem frasco utilitário
}

const DMG_TYPES := ["phys", "fire", "cold", "lightning", "chaos"]
const DMG_NAMES := {"phys": "Físico", "fire": "Fogo", "cold": "Gelo", "lightning": "Raio", "chaos": "Caos"}
const DMG_COLORS := {
	"phys": Color(0.95, 0.95, 0.95), "fire": Color(1.0, 0.55, 0.15), "cold": Color(0.35, 0.9, 1.0),
	"lightning": Color(1.0, 0.92, 0.3), "chaos": Color(0.72, 0.35, 0.95),
}
const RARITY_NAMES := ["Normal", "Mágico", "Raro", "Único"]
const RARITY_COLORS := [Color(0.82, 0.82, 0.82), Color(0.45, 0.6, 1.0), Color(1.0, 0.9, 0.35), Color(0.95, 0.5, 0.15)]
const ATTR_COLORS := {"str": Color(0.9, 0.3, 0.25), "dex": Color(0.35, 0.85, 0.4), "int": Color(0.4, 0.55, 1.0)}
const ATTR_NAMES := {"str": "Força", "dex": "Destreza", "int": "Inteligência"}

# ---------------------------------------------------------------- CLASSES
const CLASSES := {
	"vanguarda": {
		"name": "Vanguarda", "attr": "str", "color": Color(0.85, 0.3, 0.25),
		"desc": "Corpo a corpo, vida alta, golpes em área.",
		"base": {"str": 28, "dex": 12, "int": 10},
		"mods": [{"stat": "life", "kind": "flat", "value": 30}, {"stat": "armor", "kind": "flat", "value": 20}],
		"start_gem": "seismic", "start_supports": ["brutal", "area"],
		"ascendancies": ["colosso", "carniceiro"],
	},
	"cacadora": {
		"name": "Caçadora", "attr": "dex", "color": Color(0.35, 0.8, 0.4),
		"desc": "Projéteis, armadilhas, mobilidade.",
		"base": {"str": 12, "dex": 28, "int": 10},
		"mods": [{"stat": "move_speed", "kind": "inc", "value": 0.06}, {"stat": "evasion", "kind": "flat", "value": 5}],
		"start_gem": "dagger_fan", "start_supports": ["multi", "pierce"],
		"ascendancies": ["atiradora", "armadilheira"],
	},
	"arcanista": {
		"name": "Arcanista", "attr": "int", "color": Color(0.4, 0.55, 1.0),
		"desc": "Magias elementais, escudo de energia.",
		"base": {"str": 10, "dex": 12, "int": 28},
		"mods": [{"stat": "es", "kind": "flat", "value": 30}, {"stat": "damage_elemental", "kind": "inc", "value": 0.08}],
		"start_gem": "fireball", "start_supports": ["multi", "area"],
		"ascendancies": ["tempestuario", "invocador"],
	},
}

# Criação de personagem (board "Opções do personagem"): 3 gemas iniciais por classe, aparência e nomes.
const CLASS_START_GEMS := {
	"vanguarda": ["seismic", "blades", "quake"],
	"cacadora": ["dagger_fan", "arrow_rain", "spike_trap"],
	"arcanista": ["fireball", "ice_lance", "chain_lightning"],
}
## Cores do manto e dos detalhes ([nome, cor]); o índice 0 mantém as cores originais do modelo.
const LOOK_ROBES := [["Original", Color(0, 0, 0, 0)], ["Azul-noite", Color("#2c3a66")], ["Cinza-cinza", Color("#4a4d55")],
	["Vinho", Color("#5e2430")], ["Musgo", Color("#2f4a32")], ["Areia", Color("#7a6646")], ["Breu", Color("#1b1c22")]]
const LOOK_TRIMS := [["Original", Color(0, 0, 0, 0)], ["Ouro velho", Color("#c9a24a")], ["Prata", Color("#c9ccd4")],
	["Bronze", Color("#b0733e")], ["Osso", Color("#e6dcc4")], ["Brasa", Color("#f2a33c")]]
## Silhueta: [nome, largura do corpo].
const LOOK_BUILDS := [["Leve", 0.9], ["Média", 1.0], ["Pesada", 1.12]]
const HERO_NAMES := ["Aelin", "Corvo", "Ysra", "Brannoc", "Thessaly", "Morwen", "Kael", "Ilva", "Doran", "Sefa", "Varek", "Lune"]

# Ascendências (GDD §8.4): cada uma tem sua própria árvore pequena, no molde do PoE —
# raiz → dois ramos; em cada ramo um nó menor abre dois notáveis e um segundo nó menor abre o ápice.
# 10 nós, até 8 pontos (2 por chefe de bioma derrotado): os dois ramos nunca cabem inteiros.
# type: "small" | "notable" | "capstone"; parent: id do nó anterior ("" = ligado à raiz).
# Cada Ascendência da classe guarda seus próprios nós; só a ativa vale na run.
const ASC_MAX_POINTS := 8
const ASC_POINTS_PER_BOSS := 2
const ASCENDANCIES := {
	"colosso": {"name": "Colosso", "class": "vanguarda", "desc": "Armadura, regeneração e o chão que treme.", "nodes": [
		{"id": "col_a", "type": "small", "parent": "", "name": "Ossos de Pedra", "desc": "+40 Armadura", "mods": [{"stat": "armor", "kind": "flat", "value": 40}]},
		{"id": "col1", "type": "notable", "parent": "col_a", "name": "Pele de Pedra", "desc": "+120 Armadura, +40 Vida", "mods": [{"stat": "armor", "kind": "flat", "value": 120}, {"stat": "life", "kind": "flat", "value": 40}]},
		{"id": "col3", "type": "notable", "parent": "col1", "name": "Muralha Viva", "desc": "O primeiro golpe recebido a cada 8 s é ignorado", "mods": [{"stat": "asc_living_wall", "kind": "flat", "value": 1}]},
		{"id": "col_a2", "type": "small", "parent": "col3", "name": "Raízes Fundas", "desc": "+25 Vida", "mods": [{"stat": "life", "kind": "flat", "value": 25}]},
		{"id": "col_cap_a", "type": "capstone", "parent": "col_a2", "name": "Inabalável", "desc": "15% Menos dano recebido, +1 carga de frasco", "mods": [{"stat": "damage_taken", "kind": "more", "value": -0.15}, {"stat": "flask_charges", "kind": "flat", "value": 1}]},
		{"id": "col_b", "type": "small", "parent": "", "name": "Pulso Forte", "desc": "+1 Regeneração de Vida/s", "mods": [{"stat": "life_regen", "kind": "flat", "value": 1}]},
		{"id": "col2", "type": "notable", "parent": "col_b", "name": "Sangue Antigo", "desc": "Regenera 1,5% da Vida/s", "mods": [{"stat": "life_regen_pct", "kind": "flat", "value": 1.5}]},
		{"id": "col4", "type": "notable", "parent": "col2", "name": "Titã", "desc": "+25% Mais Vida, +20% Área", "mods": [{"stat": "life", "kind": "more", "value": 0.25}, {"stat": "area", "kind": "inc", "value": 0.2}]},
		{"id": "col_b2", "type": "small", "parent": "col4", "name": "Massa", "desc": "+8% Área", "mods": [{"stat": "area", "kind": "inc", "value": 0.08}]},
		{"id": "col_cap_b", "type": "capstone", "parent": "col_b2", "name": "Passos Sísmicos", "desc": "A cada 3 s andando, você solta uma onda de choque física em volta (raio 4 m)", "mods": [{"stat": "asc_quake_steps", "kind": "flat", "value": 1}]},
	]},
	"carniceiro": {"name": "Carniceiro", "class": "vanguarda", "desc": "Sangramento, execução e abates em sequência.", "nodes": [
		{"id": "car_a", "type": "small", "parent": "", "name": "Fio da Lâmina", "desc": "+15% Dano Físico", "mods": [{"stat": "damage_phys", "kind": "inc", "value": 0.15}]},
		{"id": "car1", "type": "notable", "parent": "car_a", "name": "Lâmina Serrilhada", "desc": "+60% Chance de Ailment, +30% Dano Físico", "mods": [{"stat": "ailment_chance", "kind": "inc", "value": 0.6}, {"stat": "damage_phys", "kind": "inc", "value": 0.3}]},
		{"id": "car3", "type": "notable", "parent": "car1", "name": "Execução", "desc": "Inimigos comuns abaixo de 15% de Vida morrem ao serem atingidos", "mods": [{"stat": "asc_execute", "kind": "flat", "value": 1}]},
		{"id": "car_a2", "type": "small", "parent": "car3", "name": "Cheiro de Sangue", "desc": "+20% Chance de Ailment", "mods": [{"stat": "ailment_chance", "kind": "inc", "value": 0.2}]},
		{"id": "car_cap_a", "type": "capstone", "parent": "car_a2", "name": "Massacre", "desc": "Cada abate dá 1 acúmulo de Massacre por 4 s (máx. 10). Cada acúmulo: 3% Mais Dano", "mods": [{"stat": "asc_massacre", "kind": "flat", "value": 1}]},
		{"id": "car_b", "type": "small", "parent": "", "name": "Glutão", "desc": "+20 Vida", "mods": [{"stat": "life", "kind": "flat", "value": 20}]},
		{"id": "car2", "type": "notable", "parent": "car_b", "name": "Festim", "desc": "1% do dano vira Vida", "mods": [{"stat": "life_leech", "kind": "flat", "value": 1.0}]},
		{"id": "car4", "type": "notable", "parent": "car2", "name": "Frenesi de Sangue", "desc": "+40% Dano ao Longo do Tempo, +15% Recuperação de Ciclo", "mods": [{"stat": "damage_dot", "kind": "inc", "value": 0.4}, {"stat": "cooldown", "kind": "inc", "value": 0.15}]},
		{"id": "car_b2", "type": "small", "parent": "car4", "name": "Fúria", "desc": "+5% Recuperação de Ciclo", "mods": [{"stat": "cooldown", "kind": "inc", "value": 0.05}]},
		{"id": "car_cap_b", "type": "capstone", "parent": "car_b2", "name": "Banquete", "desc": "Abates curam 1% da Vida máxima (até 5 vezes por segundo)", "mods": [{"stat": "asc_feast", "kind": "flat", "value": 1}]},
	]},
	"atiradora": {"name": "Atiradora Fantasma", "class": "cacadora", "desc": "Múltiplos projéteis e salvas fantasmas.", "nodes": [
		{"id": "ati_a", "type": "small", "parent": "", "name": "Mira", "desc": "+15% Dano de Projétil", "mods": [{"stat": "damage_projectile", "kind": "inc", "value": 0.15}]},
		{"id": "ati1", "type": "notable", "parent": "ati_a", "name": "Mãos Rápidas", "desc": "+1 Projétil, +20% Velocidade de Projétil", "mods": [{"stat": "proj_count", "kind": "flat", "value": 1}, {"stat": "proj_speed", "kind": "inc", "value": 0.2}]},
		{"id": "ati3", "type": "notable", "parent": "ati1", "name": "Salva Fantasma", "desc": "A cada 4º disparo de projétil, a salva se repete", "mods": [{"stat": "asc_phantom_volley", "kind": "flat", "value": 1}]},
		{"id": "ati_a2", "type": "small", "parent": "ati3", "name": "Gatilho Leve", "desc": "+15% Velocidade de Projétil", "mods": [{"stat": "proj_speed", "kind": "inc", "value": 0.15}]},
		{"id": "ati_cap_a", "type": "capstone", "parent": "ati_a2", "name": "Chuva Fantasma", "desc": "A cada 6 s, todas as skills de projétil disparam uma salva extra", "mods": [{"stat": "asc_phantom_rain", "kind": "flat", "value": 1}]},
		{"id": "ati_b", "type": "small", "parent": "", "name": "Leveza", "desc": "+4% Movimento", "mods": [{"stat": "move_speed", "kind": "inc", "value": 0.04}]},
		{"id": "ati2", "type": "notable", "parent": "ati_b", "name": "Olho Morto", "desc": "+60% Chance de Crítico, +25% Multiplicador", "mods": [{"stat": "crit_chance", "kind": "inc", "value": 0.6}, {"stat": "crit_mult", "kind": "flat", "value": 25}]},
		{"id": "ati4", "type": "notable", "parent": "ati2", "name": "Vento nas Costas", "desc": "+12% Movimento, +40% Dano de Projétil", "mods": [{"stat": "move_speed", "kind": "inc", "value": 0.12}, {"stat": "damage_projectile", "kind": "inc", "value": 0.4}]},
		{"id": "ati_b2", "type": "small", "parent": "ati4", "name": "Precisão", "desc": "+20% Chance de Crítico", "mods": [{"stat": "crit_chance", "kind": "inc", "value": 0.2}]},
		{"id": "ati_cap_b", "type": "capstone", "parent": "ati_b2", "name": "Tiro na Nuca", "desc": "+40% Multiplicador de Crítico, projéteis causam 20% Mais dano", "mods": [{"stat": "crit_mult", "kind": "flat", "value": 40}, {"stat": "damage_projectile", "kind": "more", "value": 0.2}]},
	]},
	"armadilheira": {"name": "Mestra das Armadilhas", "class": "cacadora", "desc": "Armadilhas, totens e minas na esquiva.", "nodes": [
		{"id": "arm_a", "type": "small", "parent": "", "name": "Pavio", "desc": "+15% Dano de Armadilhas e Totens", "mods": [{"stat": "damage_trap", "kind": "inc", "value": 0.15}]},
		{"id": "arm1", "type": "notable", "parent": "arm_a", "name": "Pólvora Fina", "desc": "+50% Dano de Armadilhas e Totens", "mods": [{"stat": "damage_trap", "kind": "inc", "value": 0.5}]},
		{"id": "arm2", "type": "notable", "parent": "arm1", "name": "Engenhos Encadeados", "desc": "+1 armadilha/totem por lançamento", "mods": [{"stat": "asc_trap_master", "kind": "flat", "value": 1}]},
		{"id": "arm_a2", "type": "small", "parent": "arm2", "name": "Engrenagem", "desc": "+10% Duração", "mods": [{"stat": "duration", "kind": "inc", "value": 0.1}]},
		{"id": "arm_cap_a", "type": "capstone", "parent": "arm_a2", "name": "Arsenal Completo", "desc": "Armadilhas e totens causam 25% Mais dano, +10% Recuperação de Ciclo", "mods": [{"stat": "damage_trap", "kind": "more", "value": 0.25}, {"stat": "cooldown", "kind": "inc", "value": 0.1}]},
		{"id": "arm_b", "type": "small", "parent": "", "name": "Botas Macias", "desc": "+8% Recuperação da Esquiva", "mods": [{"stat": "dodge_cd", "kind": "inc", "value": 0.08}]},
		{"id": "arm4", "type": "notable", "parent": "arm_b", "name": "Passo Leve", "desc": "+30% Recuperação da Esquiva, +10 Esquiva", "mods": [{"stat": "dodge_cd", "kind": "inc", "value": 0.3}, {"stat": "evasion", "kind": "flat", "value": 10}]},
		{"id": "arm3", "type": "notable", "parent": "arm4", "name": "Campo Minado", "desc": "+35% Área, +30% Duração", "mods": [{"stat": "area", "kind": "inc", "value": 0.35}, {"stat": "duration", "kind": "inc", "value": 0.3}]},
		{"id": "arm_b2", "type": "small", "parent": "arm3", "name": "Pólvora Negra", "desc": "+8% Área", "mods": [{"stat": "area", "kind": "inc", "value": 0.08}]},
		{"id": "arm_cap_b", "type": "capstone", "parent": "arm_b2", "name": "Rastro de Minas", "desc": "Ao usar a esquiva, você deixa 3 minas que explodem 1 s depois (raio 3 m)", "mods": [{"stat": "asc_mine_trail", "kind": "flat", "value": 1}]},
	]},
	"tempestuario": {"name": "Tempestuário", "class": "arcanista", "desc": "Raio, choque e tempestades que caem sozinhas.", "nodes": [
		{"id": "tem_a", "type": "small", "parent": "", "name": "Faísca Interior", "desc": "+15% Dano de Raio", "mods": [{"stat": "damage_lightning", "kind": "inc", "value": 0.15}]},
		{"id": "tem1", "type": "notable", "parent": "tem_a", "name": "Condutor", "desc": "+50% Dano de Raio, +8 Raio Adicionado", "mods": [{"stat": "damage_lightning", "kind": "inc", "value": 0.5}, {"stat": "added_lightning", "kind": "flat", "value": 8}]},
		{"id": "tem2", "type": "notable", "parent": "tem1", "name": "Sobrecarga", "desc": "Choque é 2× mais forte", "mods": [{"stat": "asc_overcharge", "kind": "flat", "value": 1}]},
		{"id": "tem_a2", "type": "small", "parent": "tem2", "name": "Condutividade", "desc": "+20% Chance de Ailment", "mods": [{"stat": "ailment_chance", "kind": "inc", "value": 0.2}]},
		{"id": "tem_cap_a", "type": "capstone", "parent": "tem_a2", "name": "Céu Partido", "desc": "A cada 4 s, um raio cai num inimigo próximo e explode em área", "mods": [{"stat": "asc_sky_split", "kind": "flat", "value": 1}]},
		{"id": "tem_b", "type": "small", "parent": "", "name": "Mente Elétrica", "desc": "+5% Recuperação de Ciclo, +15 Escudo de Energia", "mods": [{"stat": "cooldown", "kind": "inc", "value": 0.05}, {"stat": "es", "kind": "flat", "value": 15}]},
		{"id": "tem3", "type": "notable", "parent": "tem_b", "name": "Olho da Tempestade", "desc": "+20% Recuperação de Ciclo, +40 Escudo", "mods": [{"stat": "cooldown", "kind": "inc", "value": 0.2}, {"stat": "es", "kind": "flat", "value": 40}]},
		{"id": "tem4", "type": "notable", "parent": "tem3", "name": "Arco Voltaico", "desc": "+80% Chance de Ailment, +25% Dano Elemental", "mods": [{"stat": "ailment_chance", "kind": "inc", "value": 0.8}, {"stat": "damage_elemental", "kind": "inc", "value": 0.25}]},
		{"id": "tem_b2", "type": "small", "parent": "tem4", "name": "Estática", "desc": "+10% Dano Elemental", "mods": [{"stat": "damage_elemental", "kind": "inc", "value": 0.1}]},
		{"id": "tem_cap_b", "type": "capstone", "parent": "tem_b2", "name": "Tempestade Encarnada", "desc": "Ao usar a esquiva, você solta uma nova de raio em volta (raio 5 m)", "mods": [{"stat": "asc_storm_dodge", "kind": "flat", "value": 1}]},
	]},
	"invocador": {"name": "Invocador", "class": "arcanista", "desc": "Lacaios que lutam, explodem e voltam.", "nodes": [
		{"id": "inv_a", "type": "small", "parent": "", "name": "Ossos Reforçados", "desc": "+15% Dano de Lacaios", "mods": [{"stat": "damage_minion", "kind": "inc", "value": 0.15}]},
		{"id": "inv1", "type": "notable", "parent": "inv_a", "name": "Mestre dos Mortos", "desc": "+2 Lacaios", "mods": [{"stat": "minion_count", "kind": "flat", "value": 2}]},
		{"id": "inv2", "type": "notable", "parent": "inv1", "name": "Vínculo Sombrio", "desc": "+70% Dano de Lacaios", "mods": [{"stat": "damage_minion", "kind": "inc", "value": 0.7}]},
		{"id": "inv_a2", "type": "small", "parent": "inv2", "name": "Ritual", "desc": "+10% Duração", "mods": [{"stat": "duration", "kind": "inc", "value": 0.1}]},
		{"id": "inv_cap_a", "type": "capstone", "parent": "inv_a2", "name": "Exército sem Fim", "desc": "+1 Lacaio, lacaios causam 20% Mais dano", "mods": [{"stat": "minion_count", "kind": "flat", "value": 1}, {"stat": "damage_minion", "kind": "more", "value": 0.2}]},
		{"id": "inv_b", "type": "small", "parent": "", "name": "Alma Vinculada", "desc": "+20 Escudo de Energia", "mods": [{"stat": "es", "kind": "flat", "value": 20}]},
		{"id": "inv4", "type": "notable", "parent": "inv_b", "name": "Égide das Almas", "desc": "+60 Escudo, +20% Mais Escudo", "mods": [{"stat": "es", "kind": "flat", "value": 60}, {"stat": "es", "kind": "more", "value": 0.2}]},
		{"id": "inv3", "type": "notable", "parent": "inv4", "name": "Legião de Ossos", "desc": "Lacaios explodem ao morrer e renascem mais rápido", "mods": [{"stat": "asc_bone_legion", "kind": "flat", "value": 1}]},
		{"id": "inv_b2", "type": "small", "parent": "inv3", "name": "Sombra Fria", "desc": "+10% Dano de Lacaios, +5% Escudo de Energia", "mods": [{"stat": "damage_minion", "kind": "inc", "value": 0.1}, {"stat": "es", "kind": "inc", "value": 0.05}]},
		{"id": "inv_cap_b", "type": "capstone", "parent": "inv_b2", "name": "Pacto Sombrio", "desc": "A cada 10 s com lacaios ativos, você drena a força deles: 30% Mais Dano por 4 s", "mods": [{"stat": "asc_dark_pact", "kind": "flat", "value": 1}]},
	]},
}

# ---------------------------------------------------------------- GEMAS ATIVAS
# type: projectile | chain | melee | orbital | zone | nova | trap | totem | aura | mark | minion
# aim: nearest | densest | forward | random | strongest | around
# lv: marcos por nível da run -> deltas de parâmetros locais (count, pierce, chain, area, cd, duration, extra)
# Dano por nível: dmg × (1 + 0.22 × (nível − 1))
const GEMS := {
	"fireball": {"name": "Bola de Fogo", "attr": "int", "req": 14, "tags": ["projectile", "spell", "fire", "area"],
		"type": "projectile", "aim": "nearest", "dmg": 10.0, "dtype": "fire", "cd": 1.15,
		"p": {"speed": 15.0, "life": 1.8, "radius": 0.4, "explode": 1.7, "count": 1},
		"lv": {3: {"count": 1}, 5: {"area": 0.25}, 7: {"count": 1}},
		"desc": "Projétil que explode em área pequena."},
	"ice_lance": {"name": "Lança de Gelo", "attr": "int", "req": 14, "tags": ["projectile", "spell", "cold"],
		"type": "projectile", "aim": "forward", "dmg": 9.0, "dtype": "cold", "cd": 0.95,
		"p": {"speed": 24.0, "life": 1.1, "radius": 0.35, "pierce": 4, "count": 1},
		"lv": {3: {"pierce": 2}, 5: {"count": 1}, 7: {"count": 1}},
		"desc": "Perfura em linha na direção do movimento e congela."},
	"chain_lightning": {"name": "Corrente de Raios", "attr": "int", "req": 16, "tags": ["projectile", "chain", "spell", "lightning"],
		"type": "chain", "aim": "densest", "dmg": 8.0, "dtype": "lightning", "cd": 1.3,
		"p": {"chain": 3, "range": 13.0, "jump": 5.5, "count": 1},
		"lv": {3: {"chain": 1}, 5: {"count": 1}, 7: {"chain": 2}},
		"desc": "Raio instantâneo que salta entre 3 inimigos."},
	"seismic": {"name": "Golpe Sísmico", "attr": "str", "req": 14, "tags": ["melee", "attack", "phys", "area"],
		"type": "melee", "aim": "forward", "dmg": 16.0, "dtype": "phys", "cd": 1.25,
		"p": {"range": 5.0, "arc": 80.0, "count": 1},
		"lv": {3: {"area": 0.2}, 5: {"cd": 0.85}, 7: {"area": 0.25}},
		"desc": "Onda de choque em cone na direção do inimigo mais próximo à frente."},
	"blades": {"name": "Lâminas Giratórias", "attr": "str", "req": 14, "tags": ["orbital", "attack", "phys", "area"],
		"type": "orbital", "aim": "around", "dmg": 6.0, "dtype": "phys", "cd": 0.3,
		"p": {"count": 2, "orbit": 2.8, "radius": 0.75, "rps": 0.55},
		"lv": {3: {"count": 1}, 5: {"area": 0.2}, 7: {"count": 1}},
		"desc": "2 lâminas orbitam o personagem."},
	"dagger_fan": {"name": "Leque de Adagas", "attr": "dex", "req": 14, "tags": ["projectile", "attack", "phys"],
		"type": "projectile", "aim": "nearest", "dmg": 6.5, "dtype": "phys", "cd": 0.85,
		"p": {"speed": 22.0, "life": 0.9, "radius": 0.3, "pierce": 1, "count": 3, "spread": 14.0},
		"lv": {3: {"count": 1}, 5: {"pierce": 1}, 7: {"count": 2}},
		"desc": "3 adagas em leque que perfuram e fazem sangrar."},
	"arrow_rain": {"name": "Chuva de Flechas", "attr": "dex", "req": 16, "tags": ["zone", "attack", "phys", "area"],
		"type": "zone", "aim": "densest", "dmg": 4.5, "dtype": "phys", "cd": 3.2,
		"p": {"radius": 3.2, "duration": 3.0, "tick": 0.3, "range": 12.0, "count": 1},
		"lv": {3: {"area": 0.2}, 5: {"count": 1}, 7: {"duration": 0.4}},
		"desc": "Área no chão que dispara flechas continuamente."},
	"frost_nova": {"name": "Nova Gélida", "attr": "int", "req": 16, "tags": ["nova", "spell", "cold", "area"],
		"type": "nova", "aim": "around", "dmg": 11.0, "dtype": "cold", "cd": 2.8,
		"p": {"radius": 5.0, "count": 1},
		"lv": {3: {"area": 0.2}, 5: {"cd": 0.82}, 7: {"area": 0.25}},
		"desc": "Pulso periódico ao redor que lentifica e congela."},
	"spike_trap": {"name": "Armadilha de Espinhos", "attr": "dex", "req": 16, "tags": ["trap", "attack", "phys", "area"],
		"type": "trap", "aim": "random", "dmg": 20.0, "dtype": "phys", "cd": 2.4,
		"p": {"count": 2, "radius": 2.3, "duration": 14.0, "throw": 6.0},
		"lv": {3: {"count": 1}, 5: {"area": 0.25}, 7: {"count": 1}},
		"desc": "Planta armadilhas que detonam quando um inimigo pisa."},
	"sentinel_totem": {"name": "Totem Sentinela", "attr": "str", "req": 16, "tags": ["totem", "trap", "projectile", "spell", "fire"],
		"type": "totem", "aim": "nearest", "dmg": 7.0, "dtype": "fire", "cd": 9.0,
		"p": {"duration": 8.0, "rate": 0.45, "speed": 17.0, "count": 1, "range": 13.0},
		"lv": {3: {"duration": 0.25}, 5: {"count": 1}, 7: {"cd": 0.8}},
		"desc": "Totem fixo que atira no inimigo mais próximo por 8 s."},
	"burning_presence": {"name": "Presença Ardente", "attr": "str", "req": 18, "tags": ["aura", "spell", "fire", "area"],
		"type": "aura", "aim": "around", "dmg": 3.2, "dtype": "fire", "cd": 0.5, "spirit": 30,
		"p": {"radius": 3.8},
		"lv": {3: {"area": 0.15}, 5: {"area": 0.15}, 7: {"area": 0.2}},
		"desc": "Aura permanente que queima inimigos próximos. Reserva 30 de Espírito."},
	"hunters_mark": {"name": "Marca da Caça", "attr": "dex", "req": 18, "tags": ["mark", "spell", "chaos"],
		"type": "mark", "aim": "strongest", "dmg": 0.0, "dtype": "chaos", "cd": 5.0,
		"p": {"count": 1, "duration": 6.0, "power": 0.30, "range": 16.0},
		"lv": {3: {"count": 1}, 5: {"power": 0.1}, 7: {"count": 2}},
		"desc": "Marca o inimigo mais forte: marcados recebem mais dano de todas as fontes."},
	"cyclone": {"name": "Ciclone", "attr": "dex", "req": 18, "tags": ["zone", "spell", "phys", "area"],
		"type": "cyclone", "aim": "densest", "dmg": 5.0, "dtype": "phys", "cd": 4.2,
		"p": {"radius": 2.3, "duration": 4.5, "tick": 0.3, "speed": 4.5, "count": 1, "range": 15.0},
		"lv": {3: {"area": 0.2}, 5: {"count": 1}, 7: {"duration": 0.3}},
		"desc": "Tornado que persegue os inimigos, causando dano contínuo e arrastando-os."},
	"skeletons": {"name": "Guerreiros Esqueleto", "attr": "int", "req": 18, "tags": ["minion", "spell", "phys"],
		"type": "minion", "aim": "nearest", "dmg": 7.0, "dtype": "phys", "cd": 0.7,
		"p": {"count": 3, "speed": 7.0, "radius": 1.3},
		"lv": {3: {"count": 1}, 5: {"count": 1}, 7: {"count": 2}},
		"desc": "Lacaios corpo a corpo que caçam inimigos próximos (máx. 12)."},
	# ---------------- gemas do Apêndice D (GDD 0.2) ----------------
	# Força
	"quake": {"name": "Terremoto", "attr": "str", "req": 16, "tags": ["melee", "attack", "phys", "area"],
		"type": "quake", "aim": "forward", "dmg": 13.0, "dtype": "phys", "cd": 1.7,
		"p": {"range": 5.0, "arc": 70.0, "radius": 3.0, "delay": 1.2, "count": 1},
		"lv": {3: {"area": 0.2}, 5: {"cd": 0.85}, 7: {"area": 0.25}},
		"desc": "Pancada em cone que deixa uma rachadura; ela explode 1,2 s depois com 160% do dano."},
	"fissure": {"name": "Fenda Vulcânica", "attr": "str", "req": 16, "tags": ["melee", "attack", "fire", "area"],
		"type": "fissure", "aim": "densest", "dmg": 9.0, "dtype": "fire", "cd": 1.6,
		"p": {"range": 15.0, "speed": 15.0, "radius": 1.4, "count": 1},
		"lv": {3: {"area": 0.2}, 5: {"count": 1}, 7: {"area": 0.25}},
		"desc": "Uma fissura de lava corre em linha e entra em erupção sobre tudo que toca."},
	"hammers": {"name": "Martelos do Céu", "attr": "str", "req": 18, "tags": ["melee", "attack", "lightning", "area"],
		"type": "hammers", "aim": "densest", "dmg": 15.0, "dtype": "lightning", "cd": 2.0,
		"p": {"count": 3, "radius": 1.9, "spread": 3.2, "range": 14.0},
		"lv": {3: {"count": 1}, 5: {"area": 0.2}, 7: {"count": 2}},
		"desc": "Martelos caem do céu em volta do maior grupo, com raio no impacto."},
	"warcry": {"name": "Grito de Guerra", "attr": "str", "req": 16, "tags": ["warcry", "phys", "area", "nova"],
		"type": "warcry", "aim": "around", "dmg": 6.0, "dtype": "phys", "cd": 4.5,
		"p": {"radius": 6.0, "bonus": 0.3, "duration": 3.0},
		"lv": {3: {"area": 0.2}, 5: {"power": 0.1}, 7: {"cd": 0.8}},
		"desc": "Pulso que empurra a horda; por 3 s todas as skills causam 30% mais dano."},
	"banner": {"name": "Estandarte", "attr": "str", "req": 18, "tags": ["banner", "area", "phys"],
		"type": "banner", "aim": "around", "dmg": 4.0, "dtype": "phys", "cd": 1.0,
		"p": {"radius": 6.0, "bonus": 0.25, "still": 1.0},
		"lv": {3: {"area": 0.2}, 5: {"power": 0.1}, 7: {"area": 0.25}},
		"desc": "Fique 1 s parado para cravar um estandarte. Dentro dele: 25% mais dano e 15% menos dano recebido."},
	"golem": {"name": "Golem", "attr": "str", "req": 18, "tags": ["minion", "golem", "phys", "area"],
		"type": "golem", "aim": "nearest", "dmg": 16.0, "dtype": "phys", "cd": 1.1,
		"p": {"radius": 2.4, "taunt": 7.0, "speed": 6.5},
		"lv": {3: {"area": 0.2}, 5: {"cd": 0.85}, 7: {"area": 0.25}},
		"desc": "Golem que segue você e atrai a horda para si. O elemento vem dos suportes (Fogo/Gelo Adicionado, Conversão)."},
	"shield_throw": {"name": "Escudo Ricochete", "attr": "str", "req": 16, "tags": ["projectile", "attack", "phys"],
		"type": "bouncer", "aim": "nearest", "dmg": 14.0, "dtype": "phys", "cd": 1.4,
		"p": {"count": 1, "speed": 18.0, "bounces": 4, "jump": 8.0, "range": 13.0},
		"lv": {3: {"chain": 1}, 5: {"count": 1}, 7: {"chain": 2}},
		"desc": "Escudo arremessado que ricocheteia entre inimigos e volta para a sua mão."},
	"ancestral_totem": {"name": "Totem Ancestral", "attr": "str", "req": 18, "tags": ["totem", "melee", "attack", "phys", "area"],
		"type": "atotem", "aim": "densest", "dmg": 12.0, "dtype": "phys", "cd": 7.0,
		"p": {"count": 1, "duration": 8.0, "rate": 0.8, "radius": 3.0, "range": 7.0},
		"lv": {3: {"area": 0.2}, 5: {"count": 1}, 7: {"duration": 0.3}},
		"desc": "Totem que golpeia o chão em volta de si a cada 0,8 s."},
	# Destreza
	"explosive_arrow": {"name": "Flecha Explosiva", "attr": "dex", "req": 16, "tags": ["projectile", "attack", "fire", "area"],
		"type": "sticky", "aim": "densest", "dmg": 10.0, "dtype": "fire", "cd": 0.9,
		"p": {"count": 1, "speed": 30.0, "fuse": 1.0, "radius": 1.8, "range": 15.0},
		"lv": {3: {"count": 1}, 5: {"area": 0.2}, 7: {"count": 1}},
		"desc": "Flechas grudam no inimigo e explodem juntas 1 s depois; cada flecha a mais aumenta a explosão."},
	"toxic_rain": {"name": "Chuva Tóxica", "attr": "dex", "req": 16, "tags": ["zone", "attack", "chaos", "area"],
		"type": "pods", "aim": "random", "dmg": 3.5, "dtype": "chaos", "cd": 2.4,
		"p": {"count": 3, "radius": 1.8, "duration": 3.0, "tick": 0.35, "range": 12.0},
		"lv": {3: {"count": 1}, 5: {"area": 0.2}, 7: {"count": 1}},
		"desc": "Sementes caem e viram poças de caos que envenenam e lentificam."},
	"tornado_shot": {"name": "Disparo Tornado", "attr": "dex", "req": 18, "tags": ["projectile", "attack", "phys"],
		"type": "splitshot", "aim": "densest", "dmg": 8.0, "dtype": "phys", "cd": 1.0,
		"p": {"count": 1, "split": 4, "speed": 24.0, "radius": 0.35, "range": 13.0},
		"lv": {3: {"chain": 1}, 5: {"count": 1}, 7: {"chain": 1}},
		"desc": "Flecha voa até o maior grupo e se divide em 4 que se espalham."},
	"lightning_spear": {"name": "Lança Relampejante", "attr": "dex", "req": 16, "tags": ["projectile", "attack", "lightning", "chain"],
		"type": "spear", "aim": "forward", "dmg": 11.0, "dtype": "lightning", "cd": 1.1,
		"p": {"count": 1, "speed": 26.0, "range": 16.0, "pierce": 2, "chain": 3, "jump": 5.0},
		"lv": {3: {"chain": 1}, 5: {"count": 1}, 7: {"pierce": 2}},
		"desc": "Lança arremessada na direção do movimento; a cada acerto, solta raios em 3 inimigos próximos."},
	"ballista": {"name": "Balista", "attr": "dex", "req": 18, "tags": ["totem", "projectile", "attack", "fire", "area"],
		"type": "ballista", "aim": "random", "dmg": 13.0, "dtype": "fire", "cd": 8.0,
		"p": {"count": 1, "duration": 10.0, "rate": 1.0, "radius": 2.2, "range": 15.0, "flight": 0.6},
		"lv": {3: {"duration": 0.25}, 5: {"count": 1}, 7: {"area": 0.2}},
		"desc": "Balista fixa que lança morteiros de fogo em arco."},
	"gas_grenade": {"name": "Granada de Gás", "attr": "dex", "req": 18, "tags": ["projectile", "attack", "chaos", "area"],
		"type": "gas", "aim": "densest", "dmg": 3.0, "dtype": "chaos", "cd": 2.6,
		"p": {"count": 1, "radius": 3.0, "duration": 4.0, "tick": 0.4, "range": 13.0, "ignite": 4.0},
		"lv": {3: {"area": 0.2}, 5: {"count": 1}, 7: {"area": 0.2}},
		"desc": "Nuvem venenosa. Se algo em chamas estiver dentro dela, ela explode com 400% do dano em fogo."},
	"boomerang": {"name": "Lâmina Bumerangue", "attr": "dex", "req": 16, "tags": ["projectile", "attack", "phys"],
		"type": "boomerang", "aim": "forward", "dmg": 7.0, "dtype": "phys", "cd": 1.3,
		"p": {"count": 1, "speed": 22.0, "range": 11.0, "radius": 1.0, "tick": 0.12},
		"lv": {3: {"area": 0.2}, 5: {"count": 1}, 7: {"count": 1}},
		"desc": "Lâmina que vai, gira parada um instante e volta, cortando tudo no caminho."},
	# Inteligência
	"spark": {"name": "Faísca", "attr": "int", "req": 16, "tags": ["projectile", "spell", "lightning"],
		"type": "spark", "aim": "random", "dmg": 6.0, "dtype": "lightning", "cd": 0.7,
		"p": {"count": 4, "speed": 13.0, "life": 2.0, "radius": 0.45},
		"lv": {3: {"count": 1}, 5: {"count": 1}, 7: {"count": 2}},
		"desc": "Faíscas que vagam em zigue-zague pelo chão até acertar alguém."},
	"storm_orb": {"name": "Orbe de Tempestade", "attr": "int", "req": 18, "tags": ["zone", "spell", "lightning", "area"],
		"type": "orb", "aim": "densest", "dmg": 8.0, "dtype": "lightning", "cd": 4.0,
		"p": {"count": 1, "duration": 6.0, "rate": 0.5, "radius": 6.0, "range": 12.0},
		"lv": {3: {"area": 0.2}, 5: {"count": 1}, 7: {"duration": 0.3}},
		"desc": "Orbe parado que dispara raios em quem estiver por perto."},
	"frost_bomb": {"name": "Bomba de Gelo", "attr": "int", "req": 16, "tags": ["spell", "cold", "area", "nova"],
		"type": "frostbomb", "aim": "densest", "dmg": 22.0, "dtype": "cold", "cd": 2.4,
		"p": {"count": 1, "fuse": 1.5, "radius": 3.6, "range": 13.0, "power": 0.2},
		"lv": {3: {"area": 0.2}, 5: {"count": 1}, 7: {"power": 0.1}},
		"desc": "Bomba que pulsa depois de 1,5 s; os atingidos recebem 20% mais dano por 3 s."},
	"flame_wall": {"name": "Muralha de Chamas", "attr": "int", "req": 18, "tags": ["zone", "spell", "fire", "area"],
		"type": "flamewall", "aim": "forward", "dmg": 5.0, "dtype": "fire", "cd": 3.5,
		"p": {"length": 7.0, "duration": 4.0, "tick": 0.3, "width": 1.2, "range": 4.0, "added": 6.0},
		"lv": {3: {"area": 0.2}, 5: {"duration": 0.3}, 7: {"area": 0.25}},
		"desc": "Parede de fogo à frente. Enquanto ela está de pé, seus projéteis causam dano de fogo adicional."},
	"contagion": {"name": "Contágio", "attr": "int", "req": 16, "tags": ["spell", "chaos", "area"],
		"type": "contagion", "aim": "densest", "dmg": 8.0, "dtype": "chaos", "cd": 1.6,
		"p": {"count": 1, "radius": 2.6, "range": 13.0},
		"lv": {3: {"area": 0.2}, 5: {"count": 1}, 7: {"area": 0.25}},
		"desc": "Veneno em área; quando um envenenado morre, o veneno passa para os vizinhos."},
	"detonate_dead": {"name": "Detonar Mortos", "attr": "int", "req": 18, "tags": ["spell", "fire", "area"],
		"type": "detonate", "aim": "densest", "dmg": 20.0, "dtype": "fire", "cd": 0.9,
		"p": {"count": 1, "radius": 2.6, "range": 14.0},
		"lv": {3: {"area": 0.2}, 5: {"count": 1}, 7: {"count": 1}},
		"desc": "Explode o cadáver mais próximo de um grupo. Na horda, nunca faltam cadáveres."},
	"raging_spirits": {"name": "Espíritos Furiosos", "attr": "int", "req": 16, "tags": ["minion", "spell", "fire"],
		"type": "spirits", "aim": "nearest", "dmg": 6.0, "dtype": "fire", "cd": 1.2,
		"p": {"count": 2, "duration": 4.0, "speed": 12.0, "radius": 1.0, "rate": 0.3},
		"lv": {3: {"count": 1}, 5: {"count": 1}, 7: {"count": 2}},
		"desc": "Caveiras em chamas que duram 4 s e se atiram na horda."},
	# ---- lacaios gerados pelo criador de personagens (tools/character_maker.tscn, receitas lacaio_*)
	# p.model/height/weapon: visual; shoot_range: lacaio à distância (dispara projétil com pspeed/plife/pradius/explode);
	# drain: Sanguessuga própria do lacaio. Comportamento em run/skills.gd (_tick_minions).
	"skeleton_archers": {"name": "Arqueiros Esqueleto", "attr": "dex", "req": 18, "tags": ["minion", "spell", "projectile", "phys"],
		"type": "minion", "aim": "nearest", "dmg": 9.0, "dtype": "phys", "cd": 0.75,
		"p": {"count": 3, "speed": 6.5, "radius": 1.0, "model": "lacaio_esqueleto_arqueiro", "height": 1.4, "weapon": "item_bow", "weapon_bone": "DEF_hand_L",
			"shoot_range": 9.0, "pspeed": 20.0, "plife": 0.7, "pradius": 0.45, "explode": 0.0, "anim_atk": "ranged_onehand_shoot_a"},
		"lv": {3: {"count": 1}, 5: {"count": 1, "pierce": 1}, 7: {"count": 1}},
		"desc": "Esqueletos que guardam distância e atiram flechas no inimigo mais próximo (máx. 12). Aceitam suportes de projétil."},
	"skeleton_mages": {"name": "Magos Esqueleto", "attr": "int", "req": 20, "tags": ["minion", "spell", "projectile", "area", "lightning"],
		"type": "minion", "aim": "nearest", "dmg": 12.0, "dtype": "lightning", "cd": 1.2,
		"p": {"count": 3, "speed": 6.0, "radius": 1.0, "model": "lacaio_esqueleto_mago", "height": 1.5, "weapon": "item_focus", "weapon_bone": "DEF_hand_R",
			"shoot_range": 8.0, "pspeed": 13.0, "plife": 0.8, "pradius": 0.35, "explode": 1.3, "anim_atk": "onehand_spellcast_a"},
		"lv": {3: {"area": 0.2}, 5: {"count": 1}, 7: {"area": 0.2}},
		"desc": "Esqueletos que disparam raios arcanos que explodem em área pequena (máx. 12)."},
	"spectres": {"name": "Espectros", "attr": "int", "req": 22, "tags": ["minion", "spell", "chaos"],
		"type": "minion", "aim": "nearest", "dmg": 9.5, "dtype": "chaos", "cd": 0.6,
		"p": {"count": 3, "speed": 9.5, "radius": 1.2, "model": "lacaio_espectro", "height": 1.6, "drain": 2.0, "anim_atk": "melee_onehand_slice_a"},
		"lv": {3: {"count": 1}, 5: {"cd": 0.85}, 7: {"count": 2}},
		"desc": "Fantasmas rápidos que atravessam a horda e drenam vida com dano de Caos (2% do dano vira Vida; máx. 12)."},
}
const GEM_MAX_LEVEL := 8
const GEM_LEVEL_DMG := 0.22

# ---------------------------------------------------------------- SUPORTES
# req: tags aceitas (qualquer uma; vazio = todas). cycle: multiplicador de Ciclo (cooldown).
# p: deltas de parâmetros locais; more: "Mais" dano da skill.
const SUPPORTS := {
	"multi": {"name": "Projéteis Múltiplos", "attr": "dex", "req": ["projectile"], "cycle": 1.15, "more": -0.22, "p": {"count": 2},
		"desc": "+2 projéteis, 22% Menos dano por projétil."},
	"chain": {"name": "Corrente", "attr": "dex", "req": ["projectile", "chain"], "cycle": 1.1, "more": 0.0, "p": {"chain": 2},
		"desc": "Projéteis saltam para +2 inimigos."},
	"pierce": {"name": "Perfuração", "attr": "dex", "req": ["projectile"], "cycle": 1.05, "more": 0.0, "p": {"pierce": 3},
		"desc": "Projéteis atravessam +3 inimigos."},
	"fork": {"name": "Bifurcação", "attr": "dex", "req": ["projectile"], "cycle": 1.1, "more": 0.0, "p": {"fork": 1},
		"desc": "No primeiro acerto, o projétil se divide em 2."},
	"area": {"name": "Área Ampliada", "attr": "int", "req": ["area"], "cycle": 1.1, "more": 0.0, "p": {"area": 0.4},
		"desc": "+40% de Área de Efeito."},
	"concentrate": {"name": "Concentração", "attr": "int", "req": ["area"], "cycle": 1.0, "more": 0.35, "p": {"area": -0.25},
		"desc": "25% menos Área, 35% Mais dano em área."},
	"added_fire": {"name": "Fogo Adicionado", "attr": "str", "req": [], "cycle": 1.1, "more": 0.0, "p": {"added_fire": 5.0},
		"desc": "Adiciona dano de Fogo (cresce com o nível da gema)."},
	"added_cold": {"name": "Gelo Adicionado", "attr": "int", "req": [], "cycle": 1.1, "more": 0.0, "p": {"added_cold": 4.0},
		"desc": "Adiciona dano de Gelo (cresce com o nível da gema). Lentifica."},
	"crit_focus": {"name": "Foco Crítico", "attr": "dex", "req": [], "cycle": 1.1, "more": 0.0, "p": {"crit_inc": 1.2, "crit_mult": 30.0},
		"desc": "+120% Chance de Crítico, +30% Multiplicador de Crítico."},
	"echo": {"name": "Eco", "attr": "int", "req": ["projectile", "chain", "melee", "nova", "zone", "trap"], "cycle": 1.35, "more": -0.1, "p": {"echo": 1},
		"desc": "A skill se repete uma vez. 10% Menos dano."},
	"cadence": {"name": "Cadência", "attr": "dex", "req": [], "cycle": 0.72, "more": -0.2, "p": {},
		"desc": "Ciclo 28% mais rápido, 20% Menos dano."},
	"brutal": {"name": "Potência Brutal", "attr": "str", "req": [], "cycle": 1.3, "more": 0.45, "p": {},
		"desc": "45% Mais dano, Ciclo 30% mais lento."},
	"leech": {"name": "Sanguessuga", "attr": "str", "req": [], "cycle": 1.05, "more": 0.0, "p": {"leech": 1.0},
		"desc": "1% do dano causado vira Vida."},
	"death_trigger": {"name": "Gatilho em Morte", "attr": "int", "req": [], "cycle": 1.1, "more": 0.0, "p": {"death_explode": 0.25},
		"desc": "Mortes por esta skill têm 25% de chance de explodir em área."},
	"conversion": {"name": "Conversão Elemental", "attr": "int", "req": [], "cycle": 1.05, "more": 0.15, "p": {"convert": 1},
		"desc": "Converte o dano: Físico→Fogo→Gelo→Raio→Fogo. 15% Mais dano."},
	"slow_on_hit": {"name": "Lentidão em Acerto", "attr": "dex", "req": [], "cycle": 1.05, "more": 0.0, "p": {"chill": 1},
		"desc": "Acertos sempre lentificam o alvo."},
	# ---------------- suportes do Apêndice D (GDD 0.2) ----------------
	"ricochet": {"name": "Ricochete", "attr": "dex", "req": ["projectile"], "cycle": 1.1, "more": 0.0, "p": {"ricochet": 2},
		"desc": "Ao fim do alcance, o projétil ricocheteia para o inimigo mais próximo (2 vezes)."},
	"returning": {"name": "Retorno", "attr": "dex", "req": ["projectile"], "cycle": 1.1, "more": 0.0, "p": {"returns": 1},
		"desc": "Projéteis voltam até você no fim do caminho, atravessando tudo."},
	"proj_nova": {"name": "Nova de Projéteis", "attr": "dex", "req": ["projectile"], "cycle": 1.15, "more": -0.15, "p": {"nova": 1, "count": 2},
		"desc": "Dispara em círculo à sua volta, com +2 projéteis. 15% menos dano."},
	"volley": {"name": "Salva Paralela", "attr": "dex", "req": ["projectile"], "cycle": 1.1, "more": -0.1, "p": {"parallel": 1, "count": 1},
		"desc": "+1 projétil; todos saem em linhas paralelas, não em leque."},
	"cascade": {"name": "Cascata", "attr": "int", "req": ["area", "nova"], "cycle": 1.15, "more": -0.3, "p": {"cascade": 2},
		"desc": "A área se repete em 2 pontos vizinhos. 30% menos dano."},
	"multistrike": {"name": "Golpe Múltiplo", "attr": "str", "req": ["melee"], "cycle": 1.2, "more": -0.15, "p": {"repeat": 2},
		"desc": "Golpes corpo a corpo se repetem 2 vezes, rápido. 15% menos dano."},
	"ancestral": {"name": "Chamado Ancestral", "attr": "str", "req": ["melee"], "cycle": 1.1, "more": -0.1, "p": {"ancestral": 2},
		"desc": "Golpes corpo a corpo também acertam os 2 grupos mais próximos em outras direções."},
	"aftershock": {"name": "Abalo Secundário", "attr": "str", "req": ["area", "melee"], "cycle": 1.1, "more": 0.0, "p": {"aftershock": 1},
		"desc": "Cada área volta a explodir 0,5 s depois com 60% do dano."},
	"shockwave": {"name": "Onda de Choque", "attr": "str", "req": ["melee"], "cycle": 1.05, "more": 0.0, "p": {"shockwave": 1},
		"desc": "Golpes corpo a corpo soltam uma onda em volta de você (50% do dano)."},
	"added_lightning": {"name": "Raio Adicionado", "attr": "int", "req": [], "cycle": 1.1, "more": 0.0, "p": {"added_lightning": 5.0},
		"desc": "Adiciona dano de Raio (cresce com o nível da gema)."},
	"added_chaos": {"name": "Caos Adicionado", "attr": "int", "req": [], "cycle": 1.1, "more": 0.0, "p": {"added_chaos": 4.0},
		"desc": "Adiciona dano de Caos (cresce com o nível da gema)."},
	"penetration": {"name": "Penetração Elemental", "attr": "int", "req": [], "cycle": 1.05, "more": 0.0, "p": {"pen": 0.25},
		"desc": "25% mais dano se a skill causar fogo, gelo ou raio."},
	"proliferation": {"name": "Proliferação", "attr": "int", "req": [], "cycle": 1.1, "more": 0.0, "p": {"prolif": 1},
		"desc": "Quando um inimigo afetado morre, queimadura, gelo, choque, veneno e sangramento passam para os vizinhos."},
	"swift_affliction": {"name": "Aflição Rápida", "attr": "dex", "req": [], "cycle": 1.05, "more": 0.0, "p": {"swift": 0.45},
		"desc": "Dano ao longo do tempo 45% maior."},
	"wither": {"name": "Definhar", "attr": "int", "req": [], "cycle": 1.1, "more": -0.1, "p": {"wither": 0.04},
		"desc": "Cada acerto faz o alvo receber 4% mais dano (acumula até 45%). 10% menos dano."},
	"bleed": {"name": "Sangramento", "attr": "str", "req": [], "cycle": 1.05, "more": 0.0, "p": {"bleed": 0.4},
		"desc": "40% de chance de sangrar. Sangramento dói o dobro em quem anda."},
	"poison": {"name": "Veneno", "attr": "dex", "req": [], "cycle": 1.05, "more": 0.0, "p": {"poison": 0.5},
		"desc": "50% de chance de envenenar. O veneno acumula."},
	"duration_long": {"name": "Duração Prolongada", "attr": "int", "req": [], "cycle": 1.05, "more": 0.0, "p": {"duration": 0.4},
		"desc": "+40% de duração de zonas, totens, orbes e lacaios temporários."},
	"cooldown": {"name": "Recarga", "attr": "dex", "req": [], "cycle": 0.82, "more": 0.0, "p": {},
		"desc": "Ciclo 18% mais rápido."},
	"momentum": {"name": "Ímpeto", "attr": "dex", "req": [], "cycle": 1.0, "more": 0.0, "p": {"momentum": 1},
		"desc": "30% mais dano enquanto você se move; 10% menos parado."},
	"execute": {"name": "Execução", "attr": "str", "req": [], "cycle": 1.05, "more": 0.0, "p": {"execute": 0.12},
		"desc": "Inimigos comuns com menos de 12% de vida morrem ao serem acertados."},
	"knockback": {"name": "Repulsão", "attr": "str", "req": [], "cycle": 1.0, "more": 0.0, "p": {"knock": 6.0},
		"desc": "Acertos empurram os inimigos para longe."},
	"dodge_trigger": {"name": "Gatilho na Esquiva", "attr": "dex", "req": [], "cycle": 1.0, "more": 0.0, "p": {"on_dodge": 1},
		"desc": "A skill também dispara toda vez que você esquiva."},
	"crit_trigger": {"name": "Gatilho em Crítico", "attr": "int", "req": [], "cycle": 1.0, "more": -0.1, "p": {"on_crit": 1},
		"desc": "A skill também dispara a cada 8 acertos críticos de qualquer skill sua."},
	"minion_life": {"name": "Lacaios Robustos", "attr": "str", "req": ["minion"], "cycle": 1.05, "more": 0.4, "p": {"minion_power": 1},
		"desc": "Lacaios 40% mais fortes e maiores; temporários duram 50% mais."},
	"instability": {"name": "Instabilidade", "attr": "int", "req": ["minion"], "cycle": 1.0, "more": 0.0, "p": {"instability": 1},
		"desc": "Lacaios explodem em fogo a cada 5 s (e ao sumir)."},
	"more_traps": {"name": "Mais Armadilhas", "attr": "dex", "req": ["trap"], "cycle": 1.1, "more": -0.05, "p": {"count": 2},
		"desc": "+2 armadilhas por lançamento."},
	"more_totems": {"name": "Mais Totens", "attr": "str", "req": ["totem"], "cycle": 1.15, "more": -0.1, "p": {"count": 1},
		"desc": "+1 totem ativo."},
	"mirage": {"name": "Pós-imagem", "attr": "dex", "req": ["projectile"], "cycle": 1.05, "more": 0.0, "p": {"mirage": 1},
		"desc": "Cada disparo deixa uma imagem que repete o disparo 0,6 s depois, do mesmo lugar, com 50% do dano."},
	"curse_on_hit": {"name": "Maldição em Acerto", "attr": "int", "req": [], "cycle": 1.05, "more": 0.0, "p": {"curse": 0.15},
		"desc": "Acertos amaldiçoam: o alvo recebe 15% mais dano de tudo por 3 s."},
}

# ---------------------------------------------------------------- EVOLUÇÕES (GDD §7.7 / Apêndice A)
const EVOLUTIONS := {
	"meteor_rain": {"gem": "fireball", "supports": ["multi", "area"], "name": "Chuva de Meteoros",
		"desc": "Meteoros caem sobre inimigos por todo o mapa e deixam chão em chamas.", "hint": "Algo que multiplica e algo que amplia…"},
	"shard_storm": {"gem": "ice_lance", "supports": ["pierce", "fork"], "name": "Tempestade de Estilhaços",
		"desc": "A lança se divide e estilhaça a cada inimigo atravessado.", "hint": "Atravessar e dividir…"},
	"orbital_reaper": {"gem": "blades", "supports": ["crit_focus", "area"], "name": "Ceifador Orbital",
		"desc": "Lâminas grandes que ceifam em órbita pulsante.", "hint": "Precisão letal e alcance maior…"},
	"living_storm": {"gem": "chain_lightning", "supports": ["echo", "chain"], "name": "Tempestade Viva",
		"desc": "A corrente persiste e salta por toda a tela.", "hint": "Repetir e encadear…"},
	"eternal_quake": {"gem": "seismic", "supports": ["brutal", "echo"], "name": "Abalo Eterno",
		"desc": "Ondas consecutivas em 360° que quebram o chão.", "hint": "Força bruta que ecoa…"},
	"blade_storm": {"gem": "dagger_fan", "supports": ["multi", "chain"], "name": "Tormenta de Lâminas",
		"desc": "Adagas disparam em todas as direções e ricocheteiam entre inimigos.", "hint": "Muitas lâminas que saltam…"},
	"tectonic_fault": {"gem": "quake", "supports": ["aftershock", "area"], "name": "Falha Tectônica",
		"desc": "A rachadura se ramifica em três, e cada ramo explode duas vezes.", "hint": "O chão treme de novo, mais longe…"},
	"spark_swarm": {"gem": "spark", "supports": ["multi", "ricochet"], "name": "Enxame de Centelhas",
		"desc": "Faíscas saltam de inimigo em inimigo e só morrem quando erram.", "hint": "Muitas faíscas que não param…"},
	"chain_pyre": {"gem": "detonate_dead", "supports": ["proliferation", "area"], "name": "Pira em Cadeia",
		"desc": "Cada cadáver explodido detona os cadáveres em volta.", "hint": "Uma morte acende a outra…"},
	"eye_of_storm": {"gem": "storm_orb", "supports": ["echo", "duration_long"], "name": "Olho do Furacão",
		"desc": "O orbe segue você, cresce com o tempo e dispara o dobro.", "hint": "Uma tempestade que não acaba…"},
	"incendiary_cloud": {"gem": "gas_grenade", "supports": ["added_fire", "proliferation"], "name": "Nuvem Incendiária",
		"desc": "As nuvens se acendem sozinhas e deixam o chão em chamas.", "hint": "Gás, fogo e contágio…"},
	"bone_legion_evo": {"gem": "skeletons", "supports": ["minion_life", "instability"], "name": "Legião Ossuária",
		"desc": "Esqueletos gigantes que explodem e voltam em dobro.", "hint": "Mais fortes e mais instáveis…"},
}

# ---------------------------------------------------------------- BOONS (GDD §10.2)
# rarity: 0 Comum, 1 Raro, 2 Épico. aff: etiqueta de Afinidade. mods por nível (valor × nível).
const BOONS := {
	"might": {"name": "Poder", "rarity": 0, "aff": "generic", "max": 5, "desc": "+12% Dano", "mods": [{"stat": "damage", "kind": "inc", "value": 0.12}]},
	"haste": {"name": "Pressa", "rarity": 0, "aff": "generic", "max": 5, "desc": "+7% Recuperação de Ciclo", "mods": [{"stat": "cooldown", "kind": "inc", "value": 0.07}]},
	"vitality": {"name": "Vitalidade", "rarity": 0, "aff": "defense", "max": 5, "desc": "+22 Vida, +0,6 Regen/s", "mods": [{"stat": "life", "kind": "flat", "value": 22}, {"stat": "life_regen", "kind": "flat", "value": 0.6}]},
	"swift": {"name": "Passos Ligeiros", "rarity": 0, "aff": "mobility", "max": 5, "desc": "+6% Movimento", "mods": [{"stat": "move_speed", "kind": "inc", "value": 0.06}]},
	"reach": {"name": "Alcance", "rarity": 0, "aff": "area", "max": 5, "desc": "+10% Área", "mods": [{"stat": "area", "kind": "inc", "value": 0.10}]},
	"magnet": {"name": "Atração", "rarity": 0, "aff": "generic", "max": 5, "desc": "+30% Raio de Coleta", "mods": [{"stat": "magnet", "kind": "inc", "value": 0.30}]},
	"precision": {"name": "Precisão", "rarity": 0, "aff": "crit", "max": 5, "desc": "+25% Chance de Crítico, +8% Multiplicador", "mods": [{"stat": "crit_chance", "kind": "inc", "value": 0.25}, {"stat": "crit_mult", "kind": "flat", "value": 8}]},
	"pyre": {"name": "Pira", "rarity": 0, "aff": "fire", "max": 5, "desc": "+18% Dano de Fogo", "mods": [{"stat": "damage_fire", "kind": "inc", "value": 0.18}]},
	"frost": {"name": "Geada", "rarity": 0, "aff": "cold", "max": 5, "desc": "+18% Dano de Gelo", "mods": [{"stat": "damage_cold", "kind": "inc", "value": 0.18}]},
	"storm": {"name": "Tormenta", "rarity": 0, "aff": "lightning", "max": 5, "desc": "+18% Dano de Raio", "mods": [{"stat": "damage_lightning", "kind": "inc", "value": 0.18}]},
	"brutality": {"name": "Brutalidade", "rarity": 0, "aff": "phys", "max": 5, "desc": "+18% Dano Físico", "mods": [{"stat": "damage_phys", "kind": "inc", "value": 0.18}]},
	"bulwark": {"name": "Baluarte", "rarity": 0, "aff": "defense", "max": 5, "desc": "+45 Armadura, +6% todas as Resistências", "mods": [{"stat": "armor", "kind": "flat", "value": 45}, {"stat": "res_all", "kind": "flat", "value": 6}]},
	"aegis": {"name": "Égide", "rarity": 0, "aff": "es", "max": 5, "desc": "+25 Escudo de Energia", "mods": [{"stat": "es", "kind": "flat", "value": 25}]},
	"greed": {"name": "Cobiça", "rarity": 1, "aff": "generic", "max": 5, "desc": "+8% XP, +10% Quantidade de Loot", "mods": [{"stat": "xp_gain", "kind": "inc", "value": 0.08}, {"stat": "loot_qty", "kind": "inc", "value": 0.10}]},
	"volley": {"name": "Salva", "rarity": 1, "aff": "projectile", "max": 3, "desc": "+1 Projétil, 8% Menos dano", "mods": [{"stat": "proj_count", "kind": "flat", "value": 1}, {"stat": "damage", "kind": "more", "value": -0.08}]},
	"legion": {"name": "Legião", "rarity": 1, "aff": "minion", "max": 3, "desc": "+1 Lacaio, +20% Dano de Lacaios", "mods": [{"stat": "minion_count", "kind": "flat", "value": 1}, {"stat": "damage_minion", "kind": "inc", "value": 0.2}]},
	"lingering": {"name": "Persistência", "rarity": 1, "aff": "area", "max": 3, "desc": "+20% Duração, +10% Dano ao Longo do Tempo", "mods": [{"stat": "duration", "kind": "inc", "value": 0.2}, {"stat": "damage_dot", "kind": "inc", "value": 0.1}]},
	"vampirism": {"name": "Vampirismo", "rarity": 1, "aff": "phys", "max": 3, "desc": "0,4% do dano vira Vida", "mods": [{"stat": "life_leech", "kind": "flat", "value": 0.4}]},
	"glass_cannon": {"name": "Canhão de Vidro", "rarity": 2, "aff": "generic", "max": 1, "desc": "40% Mais Dano, −20% Movimento", "mods": [{"stat": "damage", "kind": "more", "value": 0.40}, {"stat": "move_speed", "kind": "inc", "value": -0.20}]},
	"berserk": {"name": "Fúria", "rarity": 2, "aff": "generic", "max": 1, "desc": "+30% Recuperação de Ciclo, 15% Mais dano recebido", "mods": [{"stat": "cooldown", "kind": "inc", "value": 0.30}, {"stat": "damage_taken", "kind": "more", "value": 0.15}]},
	"titan": {"name": "Titã", "rarity": 2, "aff": "defense", "max": 1, "desc": "30% Mais Vida, +35% Área, −10% Recuperação de Ciclo", "mods": [{"stat": "life", "kind": "more", "value": 0.30}, {"stat": "area", "kind": "inc", "value": 0.35}, {"stat": "cooldown", "kind": "inc", "value": -0.10}]},
}

# Boons grandes do Altar (5:00). "special" é tratado em run/run.gd.
const ALTAR_BOONS := {
	"extra_volley": {"name": "Salva do Altar", "desc": "A cada 8 s, todas as skills de projétil disparam uma salva extra.", "special": "extra_volley", "mods": []},
	"colossus_heart": {"name": "Coração do Colosso", "desc": "+80 Vida, regenera 2% da Vida/s, −10% Movimento.", "special": "", "mods": [{"stat": "life", "kind": "flat", "value": 80}, {"stat": "life_regen_pct", "kind": "flat", "value": 2.0}, {"stat": "move_speed", "kind": "inc", "value": -0.10}]},
	"overload": {"name": "Sobrecarga", "desc": "35% Mais Dano, −10% Recuperação de Ciclo.", "special": "", "mods": [{"stat": "damage", "kind": "more", "value": 0.35}, {"stat": "cooldown", "kind": "inc", "value": -0.10}]},
	"inner_storm": {"name": "Tempestade Interior", "desc": "A cada 4 s, raios atingem 6 inimigos aleatórios próximos.", "special": "inner_storm", "mods": []},
	"second_wind": {"name": "Segundo Fôlego", "desc": "Uma vez por run, ao morrer você revive com 50% da Vida.", "special": "second_wind", "mods": []},
	"dark_magnet": {"name": "Ímã Sombrio", "desc": "A cada 25 s todo o XP do mapa voa até você. +50% Raio de Coleta.", "special": "dark_magnet", "mods": [{"stat": "magnet", "kind": "inc", "value": 0.5}]},
	"frozen_time": {"name": "Tempo Congelado", "desc": "+25% Recuperação de Ciclo e +25% Duração; inimigos 10% mais rápidos.", "special": "frozen_time", "mods": [{"stat": "cooldown", "kind": "inc", "value": 0.25}, {"stat": "duration", "kind": "inc", "value": 0.25}]},
}

# ---------------------------------------------------------------- MOEDAS (GDD §9.4)
const CURRENCIES := {
	"centelha": {"name": "Centelha", "desc": "Normal → Mágico", "color": Color(0.5, 0.65, 1.0), "tier": 0, "value": 1},
	"brasa": {"name": "Brasa", "desc": "Mágico → Raro (adiciona afixo)", "color": Color(1.0, 0.75, 0.3), "tier": 0, "value": 2},
	"lapidar": {"name": "Lapidar", "desc": "Adiciona afixo aleatório a Mágico/Raro com espaço", "color": Color(0.75, 0.9, 0.5), "tier": 0, "value": 2},
	"ruptura": {"name": "Ruptura", "desc": "Rerrola todos os afixos de um Raro", "color": Color(0.9, 0.5, 0.4), "tier": 1, "value": 5},
	"anulacao": {"name": "Anulação", "desc": "Remove um afixo aleatório", "color": Color(0.85, 0.85, 0.9), "tier": 1, "value": 6},
	"divindade": {"name": "Divindade", "desc": "Rerrola os valores numéricos dos afixos", "color": Color(1.0, 0.95, 0.6), "tier": 1, "value": 8},
	"selo": {"name": "Selo", "desc": "Trava um afixo contra a próxima Ruptura/Anulação", "color": Color(0.6, 0.85, 0.85), "tier": 1, "value": 8},
	"vinculo": {"name": "Vínculo", "desc": "+1 socket de suporte em uma gema ativa (máx. 5)", "color": Color(0.7, 0.5, 0.95), "tier": 1, "value": 10},
	"cinzel": {"name": "Cinzel", "desc": "+5% de Qualidade em uma gema (máx. 20%)", "color": Color(0.8, 0.8, 0.6), "tier": 0, "value": 3},
	"fortuna": {"name": "Fortuna", "desc": "Aposta: Normal → Único ou destruído", "color": Color(0.95, 0.5, 0.15), "tier": 2, "value": 20},
	"lagrima": {"name": "Lágrima de Arrependimento", "desc": "Reembolsa 1 ponto da árvore", "color": Color(0.6, 0.75, 1.0), "tier": 0, "value": 3},
	"gema_bruta": {"name": "Gema Bruta", "desc": "Grave no hub para virar a gema ativa que você escolher", "color": Color(0.9, 0.4, 0.6), "tier": 2, "value": 15},
	"suporte_bruto": {"name": "Suporte Bruto", "desc": "Grave no hub para virar o suporte que você escolher", "color": Color(0.5, 0.9, 0.7), "tier": 2, "value": 10},
	"fragmentos": {"name": "Fragmentos", "desc": "Moeda de venda do Mercador", "color": Color(0.7, 0.7, 0.7), "tier": 0, "value": 0},
}
const CURRENCY_ORDER := ["centelha", "brasa", "lapidar", "ruptura", "anulacao", "divindade", "selo", "vinculo", "cinzel", "fortuna", "lagrima", "gema_bruta", "suporte_bruto", "fragmentos"]

# ---------------------------------------------------------------- BIOMAS / ATLAS
const BIOMES := {
	"ruinas": {"name": "Ruínas Cinzentas", "ground": Color(0.23, 0.24, 0.26), "obstacle": Color(0.36, 0.37, 0.4), "fog": Color(0.12, 0.13, 0.15),
		"enemy_tint": Color(0.55, 0.6, 0.66), "effects": {}, "desc": "Ruínas e névoa. Sem mecânica própria.", "boss": "Guardião das Ruínas"},
	"pantano": {"name": "Pântano Podre", "ground": Color(0.16, 0.22, 0.15), "obstacle": Color(0.24, 0.3, 0.2), "fog": Color(0.08, 0.13, 0.08),
		"enemy_tint": Color(0.45, 0.62, 0.42), "effects": {"slow_patches": 1}, "desc": "Poças que lentificam.", "boss": "Mãe do Lodo"},
	"catacumbas": {"name": "Catacumbas", "ground": Color(0.2, 0.18, 0.2), "obstacle": Color(0.34, 0.3, 0.33), "fog": Color(0.07, 0.06, 0.08),
		"enemy_tint": Color(0.66, 0.6, 0.66), "effects": {"dense_obstacles": 1}, "desc": "Corredores: muito mais obstáculos.", "boss": "Arquivista Morto"},
	"deserto": {"name": "Deserto de Cinzas", "ground": Color(0.3, 0.26, 0.22), "obstacle": Color(0.42, 0.36, 0.3), "fog": Color(0.22, 0.19, 0.16),
		"enemy_tint": Color(0.7, 0.6, 0.48), "effects": {"darkness": 1}, "desc": "Tempestade de cinzas: visão reduzida.", "boss": "Vigia das Cinzas"},
	"abismo": {"name": "O Abismo", "ground": Color(0.13, 0.11, 0.2), "obstacle": Color(0.22, 0.18, 0.34), "fog": Color(0.03, 0.02, 0.06),
		"enemy_tint": Color(0.55, 0.45, 0.75), "effects": {"shrinking_arena": 1}, "desc": "A arena encolhe durante a run.", "boss": "O Sem-Rosto"},
}
const BIOME_ORDER := ["ruinas", "pantano", "catacumbas", "deserto", "abismo"]
const MAX_TIER := 10

# Mods de mapa (GDD §12.4). effects: chaves lidas por run/run.gd. qty/rar/pack = bônus da Chave.
const MAP_MODS := {
	"m_life": {"name": "Carne Endurecida", "cat": "Monstros", "desc": "Inimigos têm 35% Mais Vida", "qty": 0.12, "rar": 0.06, "pack": 0.0, "effects": {"enemy_life": 0.35}},
	"m_speed": {"name": "Fúria Cega", "cat": "Monstros", "desc": "Inimigos 15% mais rápidos", "qty": 0.12, "rar": 0.08, "pack": 0.0, "effects": {"enemy_speed": 0.15}},
	"m_dmg": {"name": "Garras Afiadas", "cat": "Monstros", "desc": "Inimigos causam 25% Mais dano", "qty": 0.14, "rar": 0.08, "pack": 0.0, "effects": {"enemy_dmg": 0.25}},
	"m_affix": {"name": "Nobres do Exílio", "cat": "Monstros", "desc": "Raros têm +1 afixo e aparecem mais", "qty": 0.10, "rar": 0.16, "pack": 0.0, "effects": {"rare_affix_plus": 1, "more_rares": 0.5}},
	"m_shooters": {"name": "Linha de Tiro", "cat": "Monstros", "desc": "Muito mais Atiradores", "qty": 0.12, "rar": 0.06, "pack": 0.0, "effects": {"more_shooters": 1}},
	"m_exploders": {"name": "Pavio Curto", "cat": "Monstros", "desc": "Muito mais Explosivos", "qty": 0.12, "rar": 0.06, "pack": 0.0, "effects": {"more_exploders": 1}},
	"m_pack": {"name": "Maré Viva", "cat": "Monstros", "desc": "+30% tamanho dos packs", "qty": 0.08, "rar": 0.04, "pack": 0.30, "effects": {}},
	"e_fire": {"name": "Chão em Chamas", "cat": "Ambiente", "desc": "Manchas de fogo surgem pelo mapa", "qty": 0.12, "rar": 0.08, "pack": 0.0, "effects": {"burning_ground": 1}},
	"e_dark": {"name": "Escuridão", "cat": "Ambiente", "desc": "Visão reduzida", "qty": 0.10, "rar": 0.12, "pack": 0.0, "effects": {"darkness": 1}},
	"e_shrink": {"name": "Paredes Vivas", "cat": "Ambiente", "desc": "A arena encolhe ao longo da run", "qty": 0.14, "rar": 0.08, "pack": 0.0, "effects": {"shrinking_arena": 1}},
	"p_res": {"name": "Maldição dos Elementos", "cat": "Jogador", "desc": "−20% em todas as Resistências", "qty": 0.12, "rar": 0.08, "pack": 0.0, "effects": {"player_res": -20}},
	"p_flask": {"name": "Sede", "cat": "Jogador", "desc": "Frascos não recarregam", "qty": 0.16, "rar": 0.10, "pack": 0.0, "effects": {"no_flask": 1}},
	"p_dodge": {"name": "Pernas Pesadas", "cat": "Jogador", "desc": "Esquiva com cooldown 60% maior", "qty": 0.10, "rar": 0.06, "pack": 0.0, "effects": {"dodge_cd": 0.6}},
	"r_altar": {"name": "Solo Sagrado", "cat": "Recompensa", "desc": "Um Altar extra aos 2:30", "qty": 0.0, "rar": 0.0, "pack": 0.0, "effects": {"extra_altar": 1}},
	"r_relic": {"name": "Tesouro Enterrado", "cat": "Recompensa", "desc": "Raros podem soltar uma Relíquia extra; +25% raridade", "qty": 0.0, "rar": 0.25, "pack": 0.0, "effects": {"extra_relic": 1}},
	"r_gems": {"name": "Veio de Cristal", "cat": "Recompensa", "desc": "Chance dobrada de Gemas Brutas", "qty": 0.05, "rar": 0.0, "pack": 0.0, "effects": {"more_gems": 1}},
}

# ---------------------------------------------------------------- INIMIGOS (GDD §11)
# model: personagem assado em assets/baked (tools/bake_characters.gd); mscale × height = altura visual; anim = ciclos/s; tint = tinta.
# idx = id do tipo na simulação C# (sim/HordeSim.cs). behavior: 0 chase, 1 shooter, 2 shaman, 3 exploder,
# 4 summoner, 5 scripted (chefe), 6 static, 7 line (estouro)
const ENEMIES := {
	"swarm": {"idx": 0, "name": "Enxame", "behavior": 0, "radius": 0.42, "height": 1.0, "speed": 3.5, "hp": 8.0, "dmg": 5.0, "xp": 1.5, "cost": 1, "color": Color(0.5, 0.56, 0.6), "model": "skeleton_guard_light", "mscale": 1.55, "anim": 1.55, "tint": Color(1.0, 1.0, 1.0)},
	"brute": {"idx": 1, "name": "Brutamontes", "behavior": 0, "radius": 0.95, "height": 2.1, "speed": 2.3, "hp": 95.0, "dmg": 15.0, "xp": 6.0, "cost": 8, "color": Color(0.4, 0.36, 0.45), "model": "ogre", "mscale": 1.25, "anim": 0.95, "tint": Color(1.0, 1.0, 1.0)},
	"shooter": {"idx": 2, "name": "Atirador", "behavior": 1, "radius": 0.45, "height": 1.35, "speed": 3.0, "hp": 18.0, "dmg": 7.0, "xp": 3.0, "cost": 6, "color": Color(0.4, 0.6, 0.5), "model": "skeleton_mage", "mscale": 1.3, "anim": 1.0, "tint": Color(0.8, 1.1, 0.85)},
	"shaman": {"idx": 3, "name": "Xamã", "behavior": 2, "radius": 0.5, "height": 1.6, "speed": 2.8, "hp": 45.0, "dmg": 4.0, "xp": 6.0, "cost": 12, "color": Color(0.35, 0.75, 0.45), "model": "ogre_mage", "mscale": 1.2, "anim": 0.95, "tint": Color(0.8, 1.15, 0.85)},
	"exploder": {"idx": 4, "name": "Explosivo", "behavior": 3, "radius": 0.4, "height": 0.85, "speed": 5.4, "hp": 10.0, "dmg": 16.0, "xp": 2.0, "cost": 4, "color": Color(0.8, 0.4, 0.3), "model": "villager_m", "mscale": 1.6, "anim": 2.0, "tint": Color(1.5, 0.6, 0.45)},
	"summoner": {"idx": 5, "name": "Invocador", "behavior": 4, "radius": 0.6, "height": 1.8, "speed": 2.4, "hp": 75.0, "dmg": 6.0, "xp": 8.0, "cost": 15, "color": Color(0.55, 0.4, 0.7), "model": "skeleton_reaper", "mscale": 1.2, "anim": 0.9, "tint": Color(0.95, 0.8, 1.25)},
	"rare": {"idx": 6, "name": "Raro", "behavior": 0, "radius": 0.85, "height": 2.3, "speed": 3.2, "hp": 380.0, "dmg": 16.0, "xp": 30.0, "cost": 40, "color": Color(0.95, 0.8, 0.25), "model": "ogre_guard_light", "mscale": 1.15, "anim": 1.0, "tint": Color(1.6, 1.3, 0.55)},
	"boss": {"idx": 7, "name": "Chefe", "behavior": 5, "radius": 1.9, "height": 4.2, "speed": 3.4, "hp": 7500.0, "dmg": 20.0, "xp": 400.0, "cost": 0, "color": Color(0.75, 0.15, 0.2), "model": "ogre_guard_heavy", "mscale": 1.1, "anim": 0.9, "tint": Color(1.35, 0.7, 0.7)},
	"totem": {"idx": 8, "name": "Totem do Pacto", "behavior": 6, "radius": 0.6, "height": 2.6, "speed": 0.0, "hp": 220.0, "dmg": 0.0, "xp": 10.0, "cost": 0, "color": Color(0.3, 0.85, 0.8), "model": "totem_pacto", "mscale": 1.0, "anim": 0.0, "tint": Color(1.0, 1.0, 1.0)},
	"runner": {"idx": 9, "name": "Besta do Estouro", "behavior": 7, "radius": 0.55, "height": 1.1, "speed": 11.0, "hp": 30.0, "dmg": 14.0, "xp": 2.0, "cost": 0, "color": Color(0.6, 0.5, 0.4), "model": "fera_estouro", "mscale": 1.05, "anim": 2.4, "tint": Color(1.0, 1.0, 1.0)},
	"dummy": {"idx": 10, "name": "Boneco de Treino", "behavior": 6, "radius": 0.9, "height": 2.4, "speed": 0.0, "hp": 1000000.0, "dmg": 0.0, "xp": 0.0, "cost": 0, "color": Color(0.7, 0.6, 0.4), "model": "villager_f", "mscale": 0.85, "anim": 0.0, "tint": Color(1.0, 1.0, 1.0)},
}

# Afixos de Raro (GDD §11.2). bit = flag na simulação.
const RARE_AFFIXES := {
	"veloz": {"name": "Veloz", "bit": 1},
	"escudado": {"name": "Escudado", "bit": 2},
	"explosivo": {"name": "Explosivo ao morrer", "bit": 4},
	"invocador": {"name": "Invocador", "bit": 8},
	"teleporte": {"name": "Teleporte", "bit": 16},
	"aura_lenta": {"name": "Aura de Lentidão", "bit": 32},
	"rastro": {"name": "Rastro Ardente", "bit": 64},
	"reflexo": {"name": "Reflexo", "bit": 128},
	"regenerador": {"name": "Regenerador", "bit": 256},
	"tempestade": {"name": "Chamador de Tempestades", "bit": 512},
}

# ---------------------------------------------------------------- CURVAS (GDD §13)
static func run_xp_needed(n: int) -> float:
	return 6.0 + 5.0 * n + 0.4 * n * n

static func char_xp_needed(level: int) -> int:
	return int(60 + 45 * level + 6 * level * level)

static func enemy_life_scale(t_min: float, tier: int) -> float:
	return (1.0 + 0.15 * t_min) * pow(1.35, tier - 1)

static func enemy_dmg_scale(t_min: float, tier: int) -> float:
	# rampa mais suave nos primeiros 5 min (o novato ainda está montando a run), mesma força aos 10:00
	var early := 0.07 * minf(t_min, 5.0) + 0.13 * maxf(t_min - 5.0, 0.0)
	return (1.0 + early) * pow(1.25, tier - 1)

## Alvo de inimigos vivos (GDD §11.5), interpolado.
static func alive_target(t_sec: float) -> float:
	var pts := [[0.0, 40.0], [120.0, 250.0], [240.0, 600.0], [360.0, 1100.0], [480.0, 1800.0], [600.0, 2200.0], [900.0, 3000.0]]
	for i in range(pts.size() - 1):
		if t_sec <= pts[i + 1][0]:
			var f: float = (t_sec - pts[i][0]) / (pts[i + 1][0] - pts[i][0])
			return lerpf(pts[i][1], pts[i + 1][1], f)
	return 3000.0

# ---------------------------------------------------------------- HELPERS
static func mod(stat: String, kind: String, value: float) -> Dictionary:
	return {"stat": stat, "kind": kind, "value": value}

## Texto legível de um modificador, ex.: "+25% Dano de Fogo (Aumentado)" / "20% Mais Dano".
static func mod_text(m: Dictionary) -> String:
	var def: Dictionary = STATS.get(m.stat, {"name": m.stat, "fmt": "flat"})
	var v: float = m.value
	if def.fmt == "flag":
		return def.name
	match m.kind:
		"more":
			return "%d%% %s %s" % [int(round(absf(v) * 100.0)), ("Mais" if v >= 0.0 else "Menos"), def.name]
		"inc":
			return "%s%d%% %s" % [("+" if v >= 0.0 else "−"), int(round(absf(v) * 100.0)), def.name]
		_:
			var sign := "+" if v >= 0.0 else "−"
			var num := str(snappedf(absf(v), 0.1)) if absf(v) < 10.0 and absf(v) != floorf(absf(v)) else str(int(round(absf(v))))
			if def.fmt == "pct":
				return "%s%s%% %s" % [sign, num, def.name]
			if m.stat == "crit_chance":
				return "%s%s%% %s base" % [sign, num, def.name]     # pontos somados aos 5% de base
			return "%s%s %s" % [sign, num, def.name]

## Estatísticas agregadas de uma Chave de Mapa: {qty, rar, pack, effects}
static func key_stats(key: Dictionary) -> Dictionary:
	var out := {"qty": 0.0, "rar": 0.0, "pack": 0.0, "effects": {}}
	var tier: int = key.get("tier", 1)
	out.qty += 0.08 * (tier - 1)
	out.rar += 0.10 * (tier - 1)
	for id in key.get("mods", []):
		var md: Dictionary = MAP_MODS.get(id, {})
		if md.is_empty():
			continue
		out.qty += md.qty
		out.rar += md.rar
		out.pack += md.pack
		for e in md.effects:
			out.effects[e] = out.effects.get(e, 0.0) + md.effects[e]
	var biome: Dictionary = BIOMES.get(key.get("biome", "ruinas"), {})
	for e in biome.get("effects", {}):
		out.effects[e] = out.effects.get(e, 0.0) + biome.effects[e]
	return out

static func key_name(key: Dictionary) -> String:
	var b: Dictionary = BIOMES.get(key.get("biome", "ruinas"), BIOMES.ruinas)
	return "Chave: %s (T%d)" % [b.name, key.get("tier", 1)]

static func new_key(tier: int, biome: String, rarity: int = 0, mods: Array = []) -> Dictionary:
	return {"tier": clampi(tier, 1, MAX_TIER), "biome": biome, "rarity": rarity, "mods": mods.duplicate()}

## Rola uma Chave aleatória (drop): raridade 0 Normal, 1 Mágica (1–2 mods), 2 Rara (3–6 mods).
static func roll_key(tier: int, rng: RandomNumberGenerator, rarity: int = -1) -> Dictionary:
	if rarity < 0:
		var r := rng.randf()
		rarity = 2 if r < 0.08 else (1 if r < 0.4 else 0)
	var biome: String = BIOME_ORDER[rng.randi() % BIOME_ORDER.size()]
	var key := new_key(tier, biome, rarity)
	var n := 0
	if rarity == 1:
		n = rng.randi_range(1, 2)
	elif rarity == 2:
		n = rng.randi_range(3, 6)
	key.mods = roll_map_mods(n, rng, [])
	return key

static func roll_map_mods(n: int, rng: RandomNumberGenerator, keep: Array) -> Array:
	var out: Array = keep.duplicate()
	var pool: Array = MAP_MODS.keys()
	var guard := 0
	while out.size() < n and guard < 200:
		guard += 1
		var id: String = pool[rng.randi() % pool.size()]
		if not out.has(id):
			out.append(id)
	return out
