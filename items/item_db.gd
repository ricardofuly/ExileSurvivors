class_name ItemDB
extends RefCounted
## ItemDB — dados da itemização (GDD §9): bases, afixos e únicos. Lógica em items/items.gd.
##
## Unidades de exibição: as faixas de afixo ("t") e os implícitos ("v"/"g") estão em unidades de TELA:
##   kind "inc"/"more" -> pontos percentuais (16 = 16%), convertidos para fração (×0,01) ao virar mod;
##   kind "flat"       -> valor direto (resistência/esquiva/crit_mult já em pontos %).
## Só usa chaves de DB.STATS (nunca flags ks_*/asc_*).

# ---------------------------------------------------------------- SLOTS
## Categorias de slot de ITEM ("ring" serve em ring1 e ring2).
const SLOTS := ["weapon", "offhand", "helmet", "armor", "boots", "amulet", "ring", "flask1", "flask2"]
const SLOT_LABELS := {
	"weapon": "Arma", "offhand": "Mão Secundária", "helmet": "Capacete", "armor": "Armadura", "boots": "Botas",
	"amulet": "Amuleto", "ring": "Anel", "flask1": "Frasco de Vida", "flask2": "Frasco Utilitário",
}
## Peso de cada slot quando generate() recebe slot "".
const SLOT_WEIGHTS := {
	"weapon": 12.0, "offhand": 10.0, "helmet": 12.0, "armor": 12.0, "boots": 12.0,
	"amulet": 8.0, "ring": 14.0, "flask1": 4.0, "flask2": 4.0,
}
## ilvl mínimo de cada tier de afixo.
const TIER_ILVL := {5: 1, 4: 10, 3: 22, 2: 36, 1: 50}
## Arma "da linha" de cada classe (para kits iniciais): Items.make(CLASS_WEAPON[cid], 1, 0).
const CLASS_WEAPON := {"vanguarda": "sword", "cacadora": "bow", "arcanista": "staff"}

# ---------------------------------------------------------------- BASES
# implicit: [{"stat","kind","v": valor no ilvl 1, "g": ganho por ilvl acima de 1, "dec": casas (opcional)}]
# flask2: "flask_mods" (mods TEMPORÁRIOS aplicados na run ao usar o frasco) + "flask_duration" (s).
const BASES := {
	# --- armas (o tipo puxa o build para um estilo)
	"staff": {"name": "Cajado", "slot": "weapon", "style": "Elemental", "implicit": [
		{"stat": "damage_elemental", "kind": "inc", "v": 16.0, "g": 0.30},
		{"stat": "area", "kind": "inc", "v": 6.0, "g": 0.08}]},
	"bow": {"name": "Arco", "slot": "weapon", "style": "Projétil", "implicit": [
		{"stat": "damage_projectile", "kind": "inc", "v": 16.0, "g": 0.30},
		{"stat": "proj_speed", "kind": "inc", "v": 10.0, "g": 0.15}]},
	"sword": {"name": "Espada", "slot": "weapon", "style": "Físico / Corpo a corpo", "implicit": [
		{"stat": "added_phys", "kind": "flat", "v": 2.0, "g": 0.10},
		{"stat": "damage_melee", "kind": "inc", "v": 14.0, "g": 0.30}]},
	"dagger": {"name": "Adaga", "slot": "weapon", "style": "Crítico", "implicit": [
		{"stat": "crit_chance", "kind": "inc", "v": 25.0, "g": 0.40},
		{"stat": "crit_mult", "kind": "flat", "v": 10.0, "g": 0.20}]},
	"focus": {"name": "Foco", "slot": "weapon", "style": "Escudo + Ciclo", "implicit": [
		{"stat": "es", "kind": "flat", "v": 15.0, "g": 0.80},
		{"stat": "cooldown", "kind": "inc", "v": 4.0, "g": 0.08}]},
	# --- mão secundária
	"shield": {"name": "Escudo", "slot": "offhand", "implicit": [
		{"stat": "armor", "kind": "flat", "v": 30.0, "g": 2.2},
		{"stat": "life", "kind": "flat", "v": 10.0, "g": 0.6}]},
	"orb": {"name": "Orbe Focal", "slot": "offhand", "implicit": [
		{"stat": "es", "kind": "flat", "v": 12.0, "g": 0.7},
		{"stat": "damage_elemental", "kind": "inc", "v": 6.0, "g": 0.12}]},
	"quiver": {"name": "Aljava", "slot": "offhand", "implicit": [
		{"stat": "damage_projectile", "kind": "inc", "v": 8.0, "g": 0.15},
		{"stat": "evasion", "kind": "flat", "v": 2.0, "g": 0.04}]},
	# --- capacetes
	"iron_helm": {"name": "Elmo de Ferro", "slot": "helmet", "implicit": [
		{"stat": "armor", "kind": "flat", "v": 25.0, "g": 1.8}]},
	"leather_hood": {"name": "Capuz de Couro", "slot": "helmet", "implicit": [
		{"stat": "evasion", "kind": "flat", "v": 3.0, "g": 0.06}]},
	"circlet": {"name": "Tiara", "slot": "helmet", "implicit": [
		{"stat": "es", "kind": "flat", "v": 10.0, "g": 0.6}]},
	# --- armaduras
	"plate": {"name": "Couraça", "slot": "armor", "implicit": [
		{"stat": "armor", "kind": "flat", "v": 50.0, "g": 3.5}]},
	"jerkin": {"name": "Gibão de Couro", "slot": "armor", "implicit": [
		{"stat": "evasion", "kind": "flat", "v": 5.0, "g": 0.08},
		{"stat": "life", "kind": "flat", "v": 10.0, "g": 0.5}]},
	"robe": {"name": "Manto", "slot": "armor", "implicit": [
		{"stat": "es", "kind": "flat", "v": 20.0, "g": 1.2}]},
	# --- botas
	"greaves": {"name": "Grevas", "slot": "boots", "implicit": [
		{"stat": "armor", "kind": "flat", "v": 15.0, "g": 1.2},
		{"stat": "move_speed", "kind": "inc", "v": 4.0, "g": 0.04}]},
	"leather_boots": {"name": "Botas de Couro", "slot": "boots", "implicit": [
		{"stat": "move_speed", "kind": "inc", "v": 8.0, "g": 0.06}]},
	"slippers": {"name": "Sandálias", "slot": "boots", "implicit": [
		{"stat": "es", "kind": "flat", "v": 8.0, "g": 0.5},
		{"stat": "move_speed", "kind": "inc", "v": 4.0, "g": 0.04}]},
	# --- amuletos
	"amulet_str": {"name": "Amuleto de Jaspe", "slot": "amulet", "implicit": [
		{"stat": "str", "kind": "flat", "v": 8.0, "g": 0.2}]},
	"amulet_dex": {"name": "Amuleto de Jade", "slot": "amulet", "implicit": [
		{"stat": "dex", "kind": "flat", "v": 8.0, "g": 0.2}]},
	"amulet_int": {"name": "Amuleto de Lápis-lazúli", "slot": "amulet", "implicit": [
		{"stat": "int", "kind": "flat", "v": 8.0, "g": 0.2}]},
	# --- anéis
	"ring_fire": {"name": "Anel de Rubi", "slot": "ring", "implicit": [
		{"stat": "res_fire", "kind": "flat", "v": 10.0, "g": 0.15}]},
	"ring_cold": {"name": "Anel de Safira", "slot": "ring", "implicit": [
		{"stat": "res_cold", "kind": "flat", "v": 10.0, "g": 0.15}]},
	"ring_lightning": {"name": "Anel de Topázio", "slot": "ring", "implicit": [
		{"stat": "res_lightning", "kind": "flat", "v": 10.0, "g": 0.15}]},
	"ring_gold": {"name": "Anel de Ouro", "slot": "ring", "implicit": [
		{"stat": "loot_rarity", "kind": "inc", "v": 8.0, "g": 0.10}]},
	# --- frasco de vida (flask_charges/flask_heal são BÔNUS sobre a base da run: 3 cargas, GDD §6.5)
	"flask_life": {"name": "Frasco de Vida", "slot": "flask1", "implicit": [
		{"stat": "flask_charges", "kind": "flat", "v": 1.0, "g": 0.0},
		{"stat": "flask_heal", "kind": "inc", "v": 10.0, "g": 0.4}]},
	"flask_wide": {"name": "Cantil Largo", "slot": "flask1", "implicit": [
		{"stat": "flask_charges", "kind": "flat", "v": 2.0, "g": 0.0}]},
	"flask_dense": {"name": "Frasco Concentrado", "slot": "flask1", "implicit": [
		{"stat": "flask_heal", "kind": "inc", "v": 30.0, "g": 0.5}]},
	# --- frasco utilitário (efeito temporário ao apertar E)
	"flask_quick": {"name": "Frasco de Mercúrio", "slot": "flask2", "implicit": [],
		"flask_duration": 5.0, "flask_mods": [{"stat": "move_speed", "kind": "inc", "value": 0.25}]},
	"flask_fury": {"name": "Frasco de Fúria", "slot": "flask2", "implicit": [],
		"flask_duration": 5.0, "flask_mods": [{"stat": "damage", "kind": "more", "value": 0.30}]},
	"flask_granite": {"name": "Frasco de Granito", "slot": "flask2", "implicit": [],
		"flask_duration": 6.0, "flask_mods": [
			{"stat": "res_all", "kind": "flat", "value": 30.0},
			{"stat": "armor", "kind": "flat", "value": 150.0}]},
}

# ---------------------------------------------------------------- AFIXOS
# t: faixas [min, max] na ordem T5, T4, T3, T2, T1 (null = tier inexistente para o afixo).
# w: peso de aparição. slots: categorias de slot permitidas. tag: sufixo do nome de itens Mágicos.
# dec: casas decimais do valor (padrão 0 = inteiro).
const AFFIXES := {
	# ============================== PREFIXOS (dano, vida, escudo, armadura, dano adicionado)
	"life": {"type": "prefix", "stat": "life", "kind": "flat", "w": 120.0, "tag": "do Urso",
		"t": [[15, 24], [25, 39], [40, 59], [60, 79], [80, 95]],
		"slots": ["helmet", "armor", "boots", "offhand", "amulet", "ring", "flask1", "flask2"]},
	"life_inc": {"type": "prefix", "stat": "life", "kind": "inc", "w": 40.0, "tag": "do Colosso",
		"t": [[3, 4], [5, 6], [7, 8], [9, 10], [11, 13]],
		"slots": ["armor", "amulet"]},
	"es": {"type": "prefix", "stat": "es", "kind": "flat", "w": 90.0, "tag": "do Véu",
		"t": [[10, 17], [18, 29], [30, 44], [45, 59], [60, 75]],
		"slots": ["helmet", "armor", "boots", "offhand", "amulet", "ring", "flask2"]},
	"es_inc": {"type": "prefix", "stat": "es", "kind": "inc", "w": 40.0, "tag": "da Égide",
		"t": [[6, 9], [10, 14], [15, 20], [21, 27], [28, 35]],
		"slots": ["helmet", "armor", "offhand"]},
	"armor": {"type": "prefix", "stat": "armor", "kind": "flat", "w": 90.0, "tag": "de Ferro",
		"t": [[20, 39], [40, 69], [70, 109], [110, 159], [160, 220]],
		"slots": ["helmet", "armor", "boots", "offhand", "flask2"]},
	"armor_inc": {"type": "prefix", "stat": "armor", "kind": "inc", "w": 40.0, "tag": "da Fortaleza",
		"t": [[8, 12], [13, 18], [19, 25], [26, 33], [34, 42]],
		"slots": ["armor", "offhand"]},
	"evasion": {"type": "prefix", "stat": "evasion", "kind": "flat", "w": 60.0, "tag": "da Névoa",
		"t": [[2, 3], [4, 5], [6, 7], [8, 9], [10, 12]],
		"slots": ["helmet", "armor", "boots", "offhand", "flask2"]},
	"life_regen": {"type": "prefix", "stat": "life_regen", "kind": "flat", "w": 60.0, "tag": "da Seiva", "dec": 1,
		"t": [[0.5, 0.9], [1.0, 1.6], [1.7, 2.4], [2.5, 3.4], [3.5, 5.0]],
		"slots": ["helmet", "armor", "boots", "amulet", "ring", "flask1"]},
	"damage": {"type": "prefix", "stat": "damage", "kind": "inc", "w": 80.0, "tag": "da Ruína",
		"t": [[5, 8], [9, 13], [14, 19], [20, 26], [27, 34]],
		"slots": ["weapon", "amulet", "ring", "flask2"]},
	"damage_phys": {"type": "prefix", "stat": "damage_phys", "kind": "inc", "w": 70.0, "tag": "do Carniceiro",
		"t": [[10, 16], [17, 24], [25, 33], [34, 44], [45, 60]],
		"slots": ["weapon", "amulet", "ring"]},
	"damage_fire": {"type": "prefix", "stat": "damage_fire", "kind": "inc", "w": 70.0, "tag": "das Chamas",
		"t": [[10, 16], [17, 24], [25, 33], [34, 44], [45, 60]],
		"slots": ["weapon", "amulet", "ring"]},
	"damage_cold": {"type": "prefix", "stat": "damage_cold", "kind": "inc", "w": 70.0, "tag": "do Inverno",
		"t": [[10, 16], [17, 24], [25, 33], [34, 44], [45, 60]],
		"slots": ["weapon", "amulet", "ring"]},
	"damage_lightning": {"type": "prefix", "stat": "damage_lightning", "kind": "inc", "w": 70.0, "tag": "do Trovão",
		"t": [[10, 16], [17, 24], [25, 33], [34, 44], [45, 60]],
		"slots": ["weapon", "amulet", "ring"]},
	"damage_chaos": {"type": "prefix", "stat": "damage_chaos", "kind": "inc", "w": 40.0, "tag": "do Vazio",
		"t": [[10, 16], [17, 24], [25, 33], [34, 44], [45, 60]],
		"slots": ["weapon", "amulet", "ring"]},
	"damage_elemental": {"type": "prefix", "stat": "damage_elemental", "kind": "inc", "w": 50.0, "tag": "do Prisma",
		"t": [[8, 12], [13, 18], [19, 25], [26, 33], [34, 42]],
		"slots": ["weapon", "offhand", "amulet"]},
	"damage_projectile": {"type": "prefix", "stat": "damage_projectile", "kind": "inc", "w": 55.0, "tag": "do Arqueiro",
		"t": [[8, 13], [14, 20], [21, 28], [29, 37], [38, 48]],
		"slots": ["weapon", "offhand", "ring"]},
	"damage_area": {"type": "prefix", "stat": "damage_area", "kind": "inc", "w": 55.0, "tag": "do Cataclismo",
		"t": [[8, 13], [14, 20], [21, 28], [29, 37], [38, 48]],
		"slots": ["weapon", "offhand", "amulet"]},
	"damage_melee": {"type": "prefix", "stat": "damage_melee", "kind": "inc", "w": 55.0, "tag": "do Duelista",
		"t": [[8, 13], [14, 20], [21, 28], [29, 37], [38, 48]],
		"slots": ["weapon", "amulet", "ring"]},
	"damage_minion": {"type": "prefix", "stat": "damage_minion", "kind": "inc", "w": 40.0, "tag": "do Necromante",
		"t": [[10, 16], [17, 24], [25, 33], [34, 44], [45, 60]],
		"slots": ["weapon", "offhand", "helmet", "amulet"]},
	"damage_orbital": {"type": "prefix", "stat": "damage_orbital", "kind": "inc", "w": 30.0, "tag": "da Órbita",
		"t": [[10, 16], [17, 24], [25, 33], [34, 44], [45, 60]],
		"slots": ["weapon", "ring"]},
	"damage_trap": {"type": "prefix", "stat": "damage_trap", "kind": "inc", "w": 30.0, "tag": "do Engenheiro",
		"t": [[10, 16], [17, 24], [25, 33], [34, 44], [45, 60]],
		"slots": ["weapon", "amulet", "boots"]},
	"damage_dot": {"type": "prefix", "stat": "damage_dot", "kind": "inc", "w": 40.0, "tag": "da Agonia",
		"t": [[8, 13], [14, 20], [21, 28], [29, 37], [38, 48]],
		"slots": ["weapon", "amulet", "ring"]},
	"added_phys": {"type": "prefix", "stat": "added_phys", "kind": "flat", "w": 60.0, "tag": "do Gume",
		"t": [[2, 4], [5, 8], [9, 12], [13, 17], [18, 26]],
		"slots": ["weapon", "ring"]},
	"added_fire": {"type": "prefix", "stat": "added_fire", "kind": "flat", "w": 60.0, "tag": "da Brasa",
		"t": [[2, 4], [5, 8], [9, 13], [14, 19], [20, 28]],
		"slots": ["weapon", "ring"]},
	"added_cold": {"type": "prefix", "stat": "added_cold", "kind": "flat", "w": 60.0, "tag": "da Geada",
		"t": [[2, 4], [5, 7], [8, 12], [13, 17], [18, 25]],
		"slots": ["weapon", "ring"]},
	"added_lightning": {"type": "prefix", "stat": "added_lightning", "kind": "flat", "w": 60.0, "tag": "da Faísca",
		"t": [[2, 5], [6, 9], [10, 14], [15, 20], [21, 30]],
		"slots": ["weapon", "ring"]},
	"added_chaos": {"type": "prefix", "stat": "added_chaos", "kind": "flat", "w": 30.0, "tag": "da Peste",
		"t": [[2, 3], [4, 7], [8, 11], [12, 16], [17, 24]],
		"slots": ["weapon", "ring"]},
	"spirit": {"type": "prefix", "stat": "spirit", "kind": "flat", "w": 30.0, "tag": "do Espírito",
		"t": [[5, 8], [9, 13], [14, 19], [20, 26], [27, 35]],
		"slots": ["helmet", "amulet", "offhand"]},
	"minion_count": {"type": "prefix", "stat": "minion_count", "kind": "flat", "w": 15.0, "tag": "da Legião",
		"t": [null, null, null, null, [1, 1]],
		"slots": ["helmet", "offhand"]},
	"flask_charges": {"type": "prefix", "stat": "flask_charges", "kind": "flat", "w": 100.0, "tag": "da Fartura",
		"t": [[1, 1], null, [2, 2], null, [3, 3]],
		"slots": ["flask1"]},
	"flask_heal": {"type": "prefix", "stat": "flask_heal", "kind": "inc", "w": 100.0, "tag": "da Cura",
		"t": [[8, 12], [13, 18], [19, 25], [26, 33], [34, 45]],
		"slots": ["flask1", "amulet"]},
	# ============================== SUFIXOS (resistências, atributos, velocidade, crítico, ciclo, utilidade)
	"res_fire": {"type": "suffix", "stat": "res_fire", "kind": "flat", "w": 100.0, "tag": "da Salamandra",
		"t": [[8, 14], [15, 21], [22, 28], [29, 35], [36, 42]],
		"slots": ["helmet", "armor", "boots", "offhand", "amulet", "ring", "flask1", "flask2"]},
	"res_cold": {"type": "suffix", "stat": "res_cold", "kind": "flat", "w": 100.0, "tag": "do Iéti",
		"t": [[8, 14], [15, 21], [22, 28], [29, 35], [36, 42]],
		"slots": ["helmet", "armor", "boots", "offhand", "amulet", "ring", "flask1", "flask2"]},
	"res_lightning": {"type": "suffix", "stat": "res_lightning", "kind": "flat", "w": 100.0, "tag": "da Enguia",
		"t": [[8, 14], [15, 21], [22, 28], [29, 35], [36, 42]],
		"slots": ["helmet", "armor", "boots", "offhand", "amulet", "ring", "flask1", "flask2"]},
	"res_chaos": {"type": "suffix", "stat": "res_chaos", "kind": "flat", "w": 50.0, "tag": "do Exílio",
		"t": [[5, 9], [10, 14], [15, 19], [20, 25], [26, 32]],
		"slots": ["helmet", "armor", "boots", "offhand", "amulet", "ring", "flask1", "flask2"]},
	"res_all": {"type": "suffix", "stat": "res_all", "kind": "flat", "w": 40.0, "tag": "do Arco-íris",
		"t": [[3, 4], [5, 6], [7, 9], [10, 12], [13, 16]],
		"slots": ["offhand", "amulet", "ring", "flask2"]},
	"str": {"type": "suffix", "stat": "str", "kind": "flat", "w": 80.0, "tag": "do Touro",
		"t": [[4, 7], [8, 12], [13, 18], [19, 25], [26, 33]],
		"slots": ["weapon", "offhand", "helmet", "armor", "boots", "amulet", "ring"]},
	"dex": {"type": "suffix", "stat": "dex", "kind": "flat", "w": 80.0, "tag": "da Raposa",
		"t": [[4, 7], [8, 12], [13, 18], [19, 25], [26, 33]],
		"slots": ["weapon", "offhand", "helmet", "armor", "boots", "amulet", "ring"]},
	"int": {"type": "suffix", "stat": "int", "kind": "flat", "w": 80.0, "tag": "da Coruja",
		"t": [[4, 7], [8, 12], [13, 18], [19, 25], [26, 33]],
		"slots": ["weapon", "offhand", "helmet", "armor", "boots", "amulet", "ring"]},
	"move_speed": {"type": "suffix", "stat": "move_speed", "kind": "inc", "w": 90.0, "tag": "da Lebre",
		"t": [[3, 5], [6, 8], [9, 11], [12, 14], [15, 18]],
		"slots": ["boots", "flask2"]},
	"crit_chance": {"type": "suffix", "stat": "crit_chance", "kind": "inc", "w": 70.0, "tag": "da Precisão",
		"t": [[8, 12], [13, 18], [19, 24], [25, 29], [30, 38]],
		"slots": ["weapon", "offhand", "helmet", "amulet", "ring"]},
	"crit_mult": {"type": "suffix", "stat": "crit_mult", "kind": "flat", "w": 60.0, "tag": "da Destruição",
		"t": [[6, 9], [10, 14], [15, 20], [21, 27], [28, 35]],
		"slots": ["weapon", "amulet", "ring"]},
	"cooldown": {"type": "suffix", "stat": "cooldown", "kind": "inc", "w": 60.0, "tag": "da Celeridade",
		"t": [[2, 3], [4, 5], [6, 7], [8, 9], [10, 12]],
		"slots": ["weapon", "offhand", "amulet", "flask2"]},
	"area": {"type": "suffix", "stat": "area", "kind": "inc", "w": 55.0, "tag": "da Amplidão",
		"t": [[3, 5], [6, 8], [9, 11], [12, 15], [16, 20]],
		"slots": ["weapon", "offhand", "amulet"]},
	"proj_speed": {"type": "suffix", "stat": "proj_speed", "kind": "inc", "w": 50.0, "tag": "do Falcão",
		"t": [[5, 8], [9, 13], [14, 18], [19, 24], [25, 32]],
		"slots": ["weapon", "offhand", "ring"]},
	"duration": {"type": "suffix", "stat": "duration", "kind": "inc", "w": 50.0, "tag": "da Persistência",
		"t": [[4, 6], [7, 10], [11, 14], [15, 19], [20, 25]],
		"slots": ["weapon", "helmet", "amulet", "flask2"]},
	"magnet": {"type": "suffix", "stat": "magnet", "kind": "inc", "w": 60.0, "tag": "do Ímã",
		"t": [[8, 12], [13, 19], [20, 27], [28, 36], [37, 48]],
		"slots": ["boots", "helmet", "amulet", "ring"]},
	"xp_gain": {"type": "suffix", "stat": "xp_gain", "kind": "inc", "w": 35.0, "tag": "do Aprendiz",
		"t": [[2, 3], [4, 5], [6, 7], [8, 9], [10, 12]],
		"slots": ["helmet", "amulet", "ring"]},
	"loot_qty": {"type": "suffix", "stat": "loot_qty", "kind": "inc", "w": 35.0, "tag": "da Pilhagem",
		"t": [[3, 4], [5, 6], [7, 9], [10, 12], [13, 16]],
		"slots": ["boots", "helmet", "amulet", "ring"]},
	"loot_rarity": {"type": "suffix", "stat": "loot_rarity", "kind": "inc", "w": 45.0, "tag": "da Fortuna",
		"t": [[5, 8], [9, 13], [14, 19], [20, 26], [27, 35]],
		"slots": ["helmet", "amulet", "ring"]},
	"dodge_cd": {"type": "suffix", "stat": "dodge_cd", "kind": "inc", "w": 50.0, "tag": "do Acrobata",
		"t": [[4, 6], [7, 10], [11, 14], [15, 19], [20, 25]],
		"slots": ["boots", "armor", "flask2"]},
	"life_leech": {"type": "suffix", "stat": "life_leech", "kind": "flat", "w": 30.0, "tag": "do Vampiro", "dec": 1,
		"t": [[0.1, 0.2], [0.2, 0.3], [0.3, 0.4], [0.4, 0.5], [0.5, 0.7]],
		"slots": ["weapon", "amulet", "ring"]},
	"life_regen_pct": {"type": "suffix", "stat": "life_regen_pct", "kind": "flat", "w": 30.0, "tag": "do Troll", "dec": 1,
		"t": [[0.2, 0.3], [0.3, 0.4], [0.5, 0.6], [0.7, 0.8], [0.9, 1.2]],
		"slots": ["armor", "amulet", "flask1"]},
	"ailment_chance": {"type": "suffix", "stat": "ailment_chance", "kind": "inc", "w": 45.0, "tag": "da Aflição",
		"t": [[8, 12], [13, 19], [20, 27], [28, 36], [37, 48]],
		"slots": ["weapon", "offhand", "ring"]},
	"gem_level": {"type": "suffix", "stat": "gem_level", "kind": "flat", "w": 10.0, "tag": "do Arquimago",
		"t": [null, null, null, null, [1, 1]],
		"slots": ["weapon", "amulet"]},
	"gem_level_projectile": {"type": "suffix", "stat": "gem_level_projectile", "kind": "flat", "w": 18.0, "tag": "do Atirador",
		"t": [null, null, [1, 1], null, [2, 2]],
		"slots": ["weapon", "offhand"]},
	"gem_level_area": {"type": "suffix", "stat": "gem_level_area", "kind": "flat", "w": 18.0, "tag": "do Sismo",
		"t": [null, null, [1, 1], null, [2, 2]],
		"slots": ["weapon", "offhand"]},
	"gem_level_melee": {"type": "suffix", "stat": "gem_level_melee", "kind": "flat", "w": 18.0, "tag": "do Gladiador",
		"t": [null, null, [1, 1], null, [2, 2]],
		"slots": ["weapon", "offhand"]},
	"gem_level_fire": {"type": "suffix", "stat": "gem_level_fire", "kind": "flat", "w": 18.0, "tag": "do Piromante",
		"t": [null, null, [1, 1], null, [2, 2]],
		"slots": ["weapon", "amulet"]},
	"gem_level_cold": {"type": "suffix", "stat": "gem_level_cold", "kind": "flat", "w": 18.0, "tag": "do Criomante",
		"t": [null, null, [1, 1], null, [2, 2]],
		"slots": ["weapon", "amulet"]},
	"gem_level_lightning": {"type": "suffix", "stat": "gem_level_lightning", "kind": "flat", "w": 18.0, "tag": "do Tempestuário",
		"t": [null, null, [1, 1], null, [2, 2]],
		"slots": ["weapon", "amulet"]},
	"gem_level_minion": {"type": "suffix", "stat": "gem_level_minion", "kind": "flat", "w": 18.0, "tag": "do Invocador",
		"t": [null, null, [1, 1], null, [2, 2]],
		"slots": ["weapon", "helmet"]},
}

# ---------------------------------------------------------------- ÚNICOS
# mods fixos (já no formato de mod do DB: inc/more em fração) + implícito da base. Sempre mods normais.
const UNIQUES := {
	"swarm_crown": {"name": "Coroa do Enxame", "base": "circlet",
		"flavor": "Quem a usa nunca caminha só. Nem inteiro.",
		"mods": [
			{"stat": "minion_count", "kind": "flat", "value": 2.0},
			{"stat": "damage_minion", "kind": "inc", "value": 0.40},
			{"stat": "life", "kind": "more", "value": -0.20}]},
	"triple_rain": {"name": "Chuva Tripla", "base": "bow",
		"flavor": "Três cordas, uma só pontaria ruim.",
		"mods": [
			{"stat": "proj_count", "kind": "flat", "value": 2.0},
			{"stat": "proj_speed", "kind": "inc", "value": 0.20},
			{"stat": "damage", "kind": "more", "value": -0.25}]},
	"ember_heart": {"name": "Coração de Brasa", "base": "amulet_str",
		"flavor": "Ainda quente. Sempre quente.",
		"mods": [
			{"stat": "damage_fire", "kind": "inc", "value": 0.80},
			{"stat": "added_fire", "kind": "flat", "value": 15.0},
			{"stat": "res_cold", "kind": "flat", "value": -40.0}]},
	"exile_clover": {"name": "Trevo do Exilado", "base": "ring_gold",
		"flavor": "A sorte cobra em outra moeda.",
		"mods": [
			{"stat": "luck", "kind": "flat", "value": 1.0},
			{"stat": "loot_rarity", "kind": "inc", "value": 0.30},
			{"stat": "res_all", "kind": "flat", "value": -10.0}]},
	"glass_skin": {"name": "Pele de Vidro", "base": "robe",
		"flavor": "Bela, afiada e a um golpe de se partir.",
		"mods": [
			{"stat": "damage", "kind": "more", "value": 0.35},
			{"stat": "es", "kind": "flat", "value": 60.0},
			{"stat": "damage_taken", "kind": "more", "value": 0.20}]},
	"wind_steps": {"name": "Passos do Vento", "base": "leather_boots",
		"flavor": "O vento não carrega peso.",
		"mods": [
			{"stat": "move_speed", "kind": "inc", "value": 0.22},
			{"stat": "dodge_cd", "kind": "inc", "value": 0.35},
			{"stat": "evasion", "kind": "flat", "value": 10.0},
			{"stat": "life", "kind": "flat", "value": -30.0}]},
	"executioner": {"name": "Lâmina do Carrasco", "base": "dagger",
		"flavor": "Um corte certo vale por dez tortos.",
		"mods": [
			{"stat": "crit_chance", "kind": "inc", "value": 1.00},
			{"stat": "crit_mult", "kind": "flat", "value": 60.0},
			{"stat": "damage", "kind": "more", "value": -0.15}]},
	"broken_clock": {"name": "Relógio Quebrado", "base": "orb",
		"flavor": "Marca a hora errada, mas marca mais vezes.",
		"mods": [
			{"stat": "cooldown", "kind": "inc", "value": 0.25},
			{"stat": "duration", "kind": "inc", "value": 0.30},
			{"stat": "move_speed", "kind": "inc", "value": -0.10}]},
	"titan_wall": {"name": "Muralha do Titã", "base": "shield",
		"flavor": "Não se desvia de uma muralha. Nem com ela.",
		"mods": [
			{"stat": "armor", "kind": "flat", "value": 300.0},
			{"stat": "life", "kind": "more", "value": 0.15},
			{"stat": "area", "kind": "inc", "value": 0.20},
			{"stat": "move_speed", "kind": "inc", "value": -0.12}]},
	"storm_eye": {"name": "Olho da Tempestade", "base": "staff",
		"flavor": "No centro há calma. Só no centro.",
		"mods": [
			{"stat": "gem_level_lightning", "kind": "flat", "value": 2.0},
			{"stat": "damage_lightning", "kind": "inc", "value": 0.60},
			{"stat": "res_lightning", "kind": "flat", "value": -30.0}]},

	# ---- Únicos de Habilidade (GDD §9.8): dão uma Habilidade de Item (ITEM_SKILLS) com engastes de suporte.
	# Não caem por sorteio nem pela Fortuna: cada chefe de bioma solta o seu (run/run.gd, _on_boss_killed).
	"guardian_plate": {"name": "Couraça do Guardião", "base": "plate", "skill": "stone_reprisal", "boss": "ruinas",
		"flavor": "Cada golpe que a pedra aguenta, ela devolve.",
		"mods": [
			{"stat": "armor", "kind": "flat", "value": 250.0},
			{"stat": "life", "kind": "inc", "value": 0.12},
			{"stat": "life_regen", "kind": "more", "value": -0.50}]},
	"mud_mother_womb": {"name": "Ventre da Mãe do Lodo", "base": "amulet_dex", "skill": "brood", "boss": "pantano",
		"flavor": "Ela nunca esteve sozinha. Agora você também não.",
		"mods": [
			{"stat": "dex", "kind": "flat", "value": 20.0},
			{"stat": "damage_chaos", "kind": "inc", "value": 0.15},
			{"stat": "magnet", "kind": "inc", "value": -0.30}]},
	"archivist_lantern": {"name": "Lanterna do Arquivista", "base": "orb", "skill": "archived_souls", "boss": "catacumbas",
		"flavor": "Nenhum nome se perde. Só muda de prateleira.",
		"mods": [
			{"stat": "es", "kind": "flat", "value": 40.0},
			{"stat": "damage_chaos", "kind": "inc", "value": 0.20},
			{"stat": "life", "kind": "more", "value": -0.15}]},
	"warden_helm": {"name": "Elmo do Vigia", "base": "iron_helm", "skill": "ash_beacon", "boss": "deserto",
		"flavor": "No deserto de cinzas, só enxerga quem carrega a luz.",
		"mods": [
			{"stat": "armor", "kind": "flat", "value": 60.0},
			{"stat": "damage_fire", "kind": "inc", "value": 0.25},
			{"stat": "res_fire", "kind": "flat", "value": -25.0}]},
	"faceless_steps": {"name": "Passos do Sem-Rosto", "base": "leather_boots", "skill": "void_rift", "boss": "abismo",
		"flavor": "Ele não anda. Ele chega.",
		"mods": [
			{"stat": "move_speed", "kind": "inc", "value": 0.15},
			{"stat": "dodge_cd", "kind": "inc", "value": 0.25},
			{"stat": "dodge_iframes", "kind": "inc", "value": -1.0}]},
}

# ---------------------------------------------------------------- HABILIDADES DE ITEM (GDD §9.8)
# Mesmo formato de DB.GEMS (run/skills.gd calc() resolve suportes, dano e área igual), mais:
#   trigger: o que alimenta a habilidade · awaken: Despertar do nível 8 · p: parâmetros próprios (run/item_skills.gd)
const ITEM_SOCKETS := 2
const ITEM_MAX_SOCKETS := 4
const SKILL_UNIQUE_LIMIT := 2
## Suportes de gatilho não entram: a habilidade já tem gatilho próprio (GDD §9.8.1).
const ITEM_FORBIDDEN_SUPPORTS := ["death_trigger", "dodge_trigger", "crit_trigger"]
const ITEM_SKILLS := {
	"stone_reprisal": {"name": "Represália de Pedra", "type": "reprisal", "tags": ["nova", "projectile", "area", "attack", "phys"],
		"dmg": 8.0, "dtype": "phys", "cd": 1.5, "aim": "around", "trigger": "Levar dano",
		"p": {"count": 10, "speed": 14.0, "life": 0.75, "radius": 0.35, "threshold": 0.15, "armor_per": 25.0},
		"desc": "Dano recebido enche o Rancor; com 15% da Vida máxima, solta um anel de lascas de pedra que empurram (+1 de dano por 25 de Armadura).",
		"awaken": "Represália Dupla: um segundo anel, 0,4 s depois, com o dobro do alcance."},
	"brood": {"name": "Ninhada", "type": "brood", "tags": ["minion", "chaos", "area", "spell"],
		"dmg": 4.0, "dtype": "chaos", "cd": 0.5, "aim": "nearest", "trigger": "Coletar XP",
		"p": {"count": 3, "per": 12, "life": 8.0, "max": 12, "pop": 10.0, "pop_r": 1.5, "range": 9.0},
		"desc": "A cada 12 orbes de XP coletados, nascem 3 sanguessugas que grudam no inimigo mais próximo (Caos por segundo, lentidão) e estouram ao fim.",
		"awaken": "Ninhada Real: a cada 3ª ninhada nasce uma Sanguessuga-Mãe que provoca a horda por 4 s e solta 3 filhotes."},
	"archived_souls": {"name": "Almas Arquivadas", "type": "souls", "tags": ["orbital", "projectile", "chaos", "spell"],
		"dmg": 6.0, "dtype": "chaos", "cd": 5.0, "aim": "strongest", "trigger": "Matar perto",
		"p": {"count": 1, "speed": 17.0, "life": 1.8, "radius": 0.3, "max": 10, "range": 7.0},
		"desc": "Inimigos que morrem a até 7 m deixam uma alma em órbita (máx. 10). A cada 5 s, as almas disparam contra o inimigo mais forte; com 10, perfuram tudo e causam 50% mais dano.",
		"awaken": "Índice dos Mortos: almas em órbita causam dano por contato e o limite sobe para 16."},
	"ash_beacon": {"name": "Farol das Cinzas", "type": "beacon", "tags": ["beam", "area", "fire", "spell"],
		"dmg": 6.0, "dtype": "fire", "cd": 4.0, "aim": "around", "trigger": "Tempo",
		"p": {"length": 8.0, "width": 1.0, "exposed": 0.10},
		"desc": "Um feixe de 8 m gira em volta de você (uma volta a cada 4 s), queima e deixa Exposto (+10% de dano recebido) e ilumina a escuridão.",
		"awaken": "Dois Faróis: um segundo feixe, oposto ao primeiro."},
	"void_rift": {"name": "Fenda do Vazio", "type": "rift", "tags": ["nova", "area", "chaos", "spell"],
		"dmg": 20.0, "dtype": "chaos", "cd": 0.0, "aim": "around", "trigger": "Esquivar",
		"p": {"jump": 4.0, "radius": 4.0, "pull": 1.5},
		"desc": "A esquiva vira um salto de 4 m e abre uma fenda no ponto de partida que atrai a horda por 1,5 s e colapsa.",
		"awaken": "Duas Portas: uma fenda menor também se abre no ponto de chegada."},
}

## Nomes de itens Raros: <RARE_A> <RARE_B>.
const RARE_A := ["Ruína", "Garra", "Véu", "Eco", "Sina", "Pacto", "Brado", "Sombra", "Farol", "Juramento", "Presa", "Lamento", "Fôlego", "Marca", "Vigília", "Espinho"]
const RARE_B := ["do Corvo", "da Aurora", "do Abismo", "das Cinzas", "do Exílio", "da Tormenta", "do Eclipse", "da Víbora", "do Carrasco", "da Maré", "do Lobo", "da Ruína", "do Crepúsculo", "da Praga", "do Ermo", "da Vigia"]

# ---------------------------------------------------------------- HELPERS
## Multiplicador de unidade de tela -> valor de mod (inc/more: % -> fração).
static func scale_of(kind: String) -> float:
	return 0.01 if (kind == "inc" or kind == "more") else 1.0

static func slot_label(slot: String) -> String:
	return str(SLOT_LABELS.get(slot, slot))

static func bases_for(slot: String) -> Array:
	var out: Array = []
	for id in BASES:
		var b: Dictionary = BASES[id]
		if b.slot == slot:
			out.append(id)
	return out

static func base_name(base_id: String) -> String:
	var b: Dictionary = BASES.get(base_id, {})
	return str(b.get("name", "Item"))

## Faixa [min, max] (unidades de tela) do tier; [] se o afixo não tem esse tier.
static func tier_range(def: Dictionary, tier: int) -> Array:
	var t: Array = def.get("t", [])
	var idx := 5 - tier
	if idx < 0 or idx >= t.size():
		return []
	var r = t[idx]
	if typeof(r) != TYPE_ARRAY:
		return []
	return r

static func tier_available(def: Dictionary, tier: int, ilvl: int) -> bool:
	if not TIER_ILVL.has(tier) or ilvl < int(TIER_ILVL[tier]):
		return false
	return not tier_range(def, tier).is_empty()

## Tiers liberados para o ilvl, do melhor (menor número) para o pior.
static func available_tiers(def: Dictionary, ilvl: int) -> Array:
	var out: Array = []
	for tier in range(1, 6):
		if tier_available(def, tier, ilvl):
			out.append(tier)
	return out

## Implícitos da base já como mods ({"stat","kind","value"}), escalados pelo ilvl.
static func implicit_mods(base_id: String, ilvl: int) -> Array:
	var out: Array = []
	var b: Dictionary = BASES.get(base_id, {})
	for imp in b.get("implicit", []):
		var raw: float = float(imp.v) + float(imp.get("g", 0.0)) * float(maxi(ilvl, 1) - 1)
		var dec: int = int(imp.get("dec", 0))
		if dec > 0:
			raw = snappedf(raw, pow(10.0, -dec))
		else:
			raw = roundf(raw)
		var value: float = snappedf(raw * scale_of(str(imp.kind)), 0.0001)
		out.append({"stat": str(imp.stat), "kind": str(imp.kind), "value": value})
	return out

## Únicos possíveis para um slot ("" = qualquer). Se base_id for dado e existir único dessa base, só esses.
static func uniques_for(slot: String, base_id: String = "") -> Array:
	var same_base: Array = []
	var same_slot: Array = []
	for uid in UNIQUES:
		var u: Dictionary = UNIQUES[uid]
		var b: Dictionary = BASES.get(u.base, {})
		if b.is_empty() or u.has("skill"):   # Únicos de Habilidade só caem do chefe (GDD §9.8)
			continue
		if slot != "" and b.slot != slot:
			continue
		same_slot.append(uid)
		if base_id != "" and u.base == base_id:
			same_base.append(uid)
	return same_base if not same_base.is_empty() else same_slot
