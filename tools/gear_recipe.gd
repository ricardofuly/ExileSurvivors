class_name GearRecipe
extends RefCounted
## Receitas de equipamento (armas, armaduras, joias, frascos, gemas) para o criador (tools/character_maker.tscn).
## Arquivos em tools/recipes/gear/<nome>.json:
##   {"name": "item_sword", "label": "Espada", "kind": "espada", "ref": {"type": "base", "id": "sword"},
##    "seed": 3, "params": {...}, "palette": {"metal": "#a3a9ac", ...}}
## Os nomes seguem o que o jogo procura: item_<base do ItemDB>, gem_<gema>, sup_<suporte>, cur_<moeda>.
## ensure_defaults() cria a receita de tudo que existe em ItemDB.BASES / DB.GEMS / DB.SUPPORTS e ainda não
## tem arquivo (nunca sobrescreve o que você ajustou).

const DIR := "res://tools/recipes/gear"

const PALETTE_KEYS := ["metal", "metal_dark", "wood", "leather", "cloth", "gold", "stone", "glow"]
const PALETTE_LABELS := {"metal": "Metal", "metal_dark": "Metal escuro", "wood": "Madeira", "leather": "Couro",
	"cloth": "Tecido", "gold": "Ouro / detalhe", "stone": "Pedra / gema / líquido", "glow": "Brilho"}
const PALETTE_DEFAULT := {"metal": "#a3a9ac", "metal_dark": "#5b5f63", "wood": "#7b5a44", "leather": "#6b4f3c",
	"cloth": "#4b4a6a", "gold": "#c2a55a", "stone": "#5a8fe0", "glow": "#e7e7e7"}

const GROUPS := ["arma", "secundaria", "armadura", "joia", "frasco", "gema"]
const GROUP_LABELS := {"arma": "Armas", "secundaria": "Mão secundária", "armadura": "Armaduras (vestíveis)",
	"joia": "Joias", "frasco": "Frascos", "gema": "Gemas"}

## Tipos: builder (função em GearParts), grupo, se é vestível (skin no esqueleto do pacote) e padrões próprios.
const KINDS := {
	"espada": {"label": "Espada", "builder": "lamina", "group": "arma", "def": {}},
	"adaga": {"label": "Adaga", "builder": "lamina", "group": "arma",
		"def": {"blade_len": 0.85, "blade_w": 0.22, "guard_w": 0.42, "grip_len": 0.3, "tip": "curva", "pommel": "diamante"}},
	"machado": {"label": "Machado", "builder": "haste", "group": "arma", "def": {"head": "meia-lua"}},
	"martelo": {"label": "Martelo / maça", "builder": "haste", "group": "arma", "def": {"head": "bloco", "haft_len": 1.6}},
	"lanca": {"label": "Lança", "builder": "haste", "group": "arma", "def": {"head": "lanca", "haft_len": 2.4}},
	"cajado": {"label": "Cajado", "builder": "cajado", "group": "arma", "def": {}},
	"varinha": {"label": "Varinha / foco", "builder": "cajado", "group": "arma",
		"def": {"haft_len": 0.95, "top": "cristal", "top_size": 0.8, "wraps": 1}},
	"arco": {"label": "Arco", "builder": "arco", "group": "arma", "def": {}},
	"escudo": {"label": "Escudo", "builder": "escudo", "group": "secundaria", "def": {}},
	"orbe": {"label": "Orbe focal", "builder": "orbe", "group": "secundaria", "def": {}},
	"aljava": {"label": "Aljava", "builder": "aljava", "group": "secundaria", "def": {}},
	"elmo": {"label": "Elmo / capuz / tiara", "builder": "elmo", "group": "armadura", "skinned": true, "def": {}},
	"peitoral": {"label": "Peitoral / manto", "builder": "peitoral", "group": "armadura", "skinned": true, "def": {}},
	"botas": {"label": "Botas", "builder": "botas", "group": "armadura", "skinned": true, "def": {}},
	"amuleto": {"label": "Amuleto", "builder": "amuleto", "group": "joia", "def": {}},
	"anel": {"label": "Anel", "builder": "anel", "group": "joia", "def": {}},
	"frasco": {"label": "Frasco", "builder": "frasco", "group": "frasco", "def": {}},
	"gema": {"label": "Gema ativa", "builder": "gema", "group": "gema", "def": {}},
	"suporte": {"label": "Gema de suporte", "builder": "suporte", "group": "gema", "def": {}},
}

## Parâmetros por builder. t: f = número, i = inteiro, e = lista, b = sim/não.
const PARAMS := {
	"lamina": [
		{"k": "blade_len", "label": "Lâmina: comprimento", "t": "f", "min": 0.6, "max": 2.4, "def": 1.6},
		{"k": "blade_w", "label": "Lâmina: largura", "t": "f", "min": 0.12, "max": 0.55, "def": 0.27},
		{"k": "tip", "label": "Ponta", "t": "e", "opts": ["ponta", "chanfro", "curva"], "def": "ponta"},
		{"k": "guard", "label": "Guarda", "t": "e", "opts": ["reta", "curva", "asas", "disco", "nenhuma"], "def": "reta"},
		{"k": "guard_w", "label": "Guarda: largura", "t": "f", "min": 0.25, "max": 1.3, "def": 0.72},
		{"k": "grip_len", "label": "Cabo: comprimento", "t": "f", "min": 0.22, "max": 0.9, "def": 0.42},
		{"k": "pommel", "label": "Pomo", "t": "e", "opts": ["bola", "diamante", "anel", "nenhum"], "def": "bola"},
		{"k": "fuller", "label": "Sulco na lâmina", "t": "b", "def": true},
		{"k": "serrate", "label": "Serrilhado", "t": "f", "min": 0.0, "max": 1.0, "def": 0.0},
		{"k": "gem", "label": "Gema na guarda", "t": "b", "def": false},
	],
	"haste": [
		{"k": "haft_len", "label": "Cabo: comprimento", "t": "f", "min": 0.9, "max": 2.8, "def": 1.75},
		{"k": "head", "label": "Cabeça", "t": "e", "opts": ["meia-lua", "dupla", "barba", "bloco", "maca", "estrela", "lanca"], "def": "meia-lua"},
		{"k": "head_size", "label": "Cabeça: tamanho", "t": "f", "min": 0.6, "max": 1.6, "def": 1.0},
		{"k": "spike", "label": "Espigão no topo", "t": "b", "def": false},
		{"k": "wraps", "label": "Faixas no cabo", "t": "i", "min": 0, "max": 4, "def": 2},
	],
	"cajado": [
		{"k": "haft_len", "label": "Haste: comprimento", "t": "f", "min": 0.7, "max": 2.8, "def": 2.05},
		{"k": "top", "label": "Topo", "t": "e", "opts": ["orbe", "cristal", "garra", "chifres", "lua"], "def": "orbe"},
		{"k": "top_size", "label": "Topo: tamanho", "t": "f", "min": 0.6, "max": 1.7, "def": 1.0},
		{"k": "twist", "label": "Retorcido", "t": "f", "min": 0.0, "max": 1.0, "def": 0.35},
		{"k": "wraps", "label": "Faixas", "t": "i", "min": 0, "max": 4, "def": 2},
	],
	"arco": [
		{"k": "arc_len", "label": "Comprimento", "t": "f", "min": 1.2, "max": 2.8, "def": 2.0},
		{"k": "curve", "label": "Curvatura", "t": "f", "min": 0.0, "max": 1.0, "def": 0.5},
		{"k": "recurve", "label": "Pontas recurvas", "t": "f", "min": 0.0, "max": 1.0, "def": 0.4},
		{"k": "tips", "label": "Ponteiras de metal", "t": "b", "def": true},
	],
	"escudo": [
		{"k": "shape", "label": "Formato", "t": "e", "opts": ["redondo", "heater", "torre", "pipa"], "def": "redondo"},
		{"k": "size", "label": "Tamanho", "t": "f", "min": 0.7, "max": 1.5, "def": 1.0},
		{"k": "boss", "label": "Umbo (centro)", "t": "b", "def": true},
		{"k": "rim", "label": "Aro de metal", "t": "b", "def": true},
		{"k": "emblem", "label": "Emblema", "t": "e", "opts": ["nenhum", "cruz", "faixa", "estrela"], "def": "nenhum"},
		{"k": "studs", "label": "Rebites", "t": "i", "min": 0, "max": 10, "def": 6},
	],
	"orbe": [
		{"k": "size", "label": "Tamanho", "t": "f", "min": 0.6, "max": 1.5, "def": 1.0},
		{"k": "rings", "label": "Anéis", "t": "i", "min": 0, "max": 3, "def": 1},
		{"k": "shards", "label": "Fragmentos em órbita", "t": "i", "min": 0, "max": 6, "def": 3},
	],
	"aljava": [
		{"k": "length", "label": "Comprimento", "t": "f", "min": 0.8, "max": 1.5, "def": 1.0},
		{"k": "arrows", "label": "Flechas", "t": "i", "min": 1, "max": 7, "def": 4},
		{"k": "strap", "label": "Alça", "t": "b", "def": true},
	],
	"elmo": [
		{"k": "style", "label": "Estilo", "t": "e", "opts": ["elmo", "capuz", "tiara", "coroa"], "def": "elmo"},
		{"k": "size", "label": "Tamanho", "t": "f", "min": 0.9, "max": 1.35, "def": 1.08},
		{"k": "crest", "label": "Crista", "t": "f", "min": 0.0, "max": 1.0, "def": 0.0},
		{"k": "horns", "label": "Chifres", "t": "f", "min": 0.0, "max": 1.6, "def": 0.0},
		{"k": "visor", "label": "Viseira", "t": "b", "def": false},
	],
	"peitoral": [
		{"k": "style", "label": "Estilo", "t": "e", "opts": ["placas", "couro", "manto"], "def": "placas"},
		{"k": "bulk", "label": "Volume", "t": "f", "min": 1.0, "max": 1.45, "def": 1.15},
		{"k": "pauldrons", "label": "Ombreiras", "t": "f", "min": 0.0, "max": 1.6, "def": 0.0},
		{"k": "skirt", "label": "Saia / faldas", "t": "f", "min": 0.0, "max": 1.8, "def": 0.0},
		{"k": "cape", "label": "Capa", "t": "f", "min": 0.0, "max": 1.3, "def": 0.0},
		{"k": "tatter", "label": "Rasgos", "t": "f", "min": 0.0, "max": 1.0, "def": 0.2},
		{"k": "belt", "label": "Cinto", "t": "b", "def": true},
	],
	"botas": [
		{"k": "style", "label": "Estilo", "t": "e", "opts": ["grevas", "couro", "sandalia"], "def": "couro"},
		{"k": "height", "label": "Altura do cano", "t": "f", "min": 0.25, "max": 1.0, "def": 0.6},
		{"k": "cuff", "label": "Dobra no cano", "t": "b", "def": true},
		{"k": "spikes", "label": "Espinho no joelho", "t": "f", "min": 0.0, "max": 1.0, "def": 0.0},
	],
	"amuleto": [
		{"k": "stone_shape", "label": "Pedra", "t": "e", "opts": ["gota", "losango", "redondo"], "def": "gota"},
		{"k": "size", "label": "Tamanho", "t": "f", "min": 0.7, "max": 1.4, "def": 1.0},
		{"k": "chain", "label": "Corrente", "t": "b", "def": true},
	],
	"anel": [
		{"k": "stone_shape", "label": "Pedra", "t": "e", "opts": ["redondo", "losango", "nenhum"], "def": "redondo"},
		{"k": "size", "label": "Tamanho", "t": "f", "min": 0.7, "max": 1.4, "def": 1.0},
		{"k": "band_w", "label": "Aro: grossura", "t": "f", "min": 0.5, "max": 1.6, "def": 1.0},
	],
	"frasco": [
		{"k": "shape", "label": "Formato", "t": "e", "opts": ["redondo", "alto", "cantil", "conico", "gota", "ampola", "jarro"], "def": "redondo"},
		{"k": "size", "label": "Tamanho", "t": "f", "min": 0.8, "max": 1.3, "def": 1.0},
		{"k": "fill", "label": "Nível do líquido", "t": "f", "min": 0.2, "max": 1.0, "def": 0.75},
		{"k": "neck", "label": "Gargalo: comprimento", "t": "f", "min": 0.5, "max": 1.8, "def": 1.0},
		{"k": "collar", "label": "Colar do gargalo", "t": "e", "opts": ["nenhum", "metal", "ouro"], "def": "nenhum"},
		{"k": "cap", "label": "Tampa", "t": "e", "opts": ["rolha", "cera", "metal"], "def": "rolha"},
		{"k": "cage", "label": "Gaiola de metal", "t": "b", "def": false},
		{"k": "strap", "label": "Alça de couro", "t": "b", "def": false},
		{"k": "label_band", "label": "Rótulo com selo", "t": "b", "def": false},
		{"k": "glow_top", "label": "Líquido brilhante (superfície)", "t": "b", "def": false},
	],
	"gema": [
		{"k": "cut", "label": "Lapidação", "t": "e", "opts": ["pontuda", "octaedro", "lapidada", "bruta"], "def": "lapidada"},
		{"k": "size", "label": "Tamanho", "t": "f", "min": 0.7, "max": 1.3, "def": 1.0},
		{"k": "height", "label": "Altura", "t": "f", "min": 0.7, "max": 1.4, "def": 1.0},
		{"k": "facets", "label": "Facetas", "t": "i", "min": 4, "max": 9, "def": 6},
		{"k": "shards", "label": "Fragmentos", "t": "i", "min": 0, "max": 4, "def": 0},
		{"k": "motif", "label": "Motivo (desenho da skill)", "t": "e", "opts": [], "def": "nenhum", "dyn": "motifs"},
	],
	"suporte": [
		{"k": "cut", "label": "Lapidação", "t": "e", "opts": ["hexagono", "disco", "losango"], "def": "hexagono"},
		{"k": "size", "label": "Tamanho", "t": "f", "min": 0.7, "max": 1.3, "def": 1.0},
		{"k": "frame", "label": "Moldura de metal", "t": "b", "def": true},
		{"k": "pips", "label": "Runas", "t": "i", "min": 0, "max": 4, "def": 2},
		{"k": "motif", "label": "Motivo (desenho do suporte)", "t": "e", "opts": [], "def": "nenhum", "dyn": "motifs"},
	],
}

static func kind_info(kind: String) -> Dictionary:
	return KINDS.get(kind, KINDS.espada)

static func params_for(kind: String) -> Array:
	var info := kind_info(kind)
	var out: Array = []
	for p: Dictionary in PARAMS[info.builder]:
		var q := p.duplicate()
		if q.get("dyn", "") == "motifs":
			q["opts"] = Array(GemMotifs.ids())      # desenhos da biblioteca tools/gem_motifs.gd
		if (info.def as Dictionary).has(p.k):
			q["def"] = info.def[p.k]
		out.append(q)
	return out

static func is_skinned(kind: String) -> bool:
	return bool(kind_info(kind).get("skinned", false))

# ------------------------------------------------------------------ arquivos

static func list_names() -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(DIR)
	if d != null:
		for f in d.get_files():
			if f.ends_with(".json"):
				out.append(f.get_basename())
	out.sort()
	return out

static func load_recipe(name_: String) -> Dictionary:
	var path := DIR.path_join(name_ + ".json")
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("receita de equipamento inválida: " + path)
		return {}
	var r: Dictionary = parsed
	r["name"] = name_
	return r

static func save_recipe(recipe: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var out := {"name": recipe.name, "label": recipe.get("label", recipe.name), "kind": recipe.get("kind", "espada"),
		"ref": recipe.get("ref", {}), "seed": int(recipe.get("seed", 1)), "params": recipe.get("params", {}), "palette": {}}
	var pal: Dictionary = recipe.get("palette", {})
	for k in pal:
		out.palette[k] = pal[k] if pal[k] is String else "#" + (pal[k] as Color).to_html(false)
	var fa := FileAccess.open(DIR.path_join(str(recipe.name) + ".json"), FileAccess.WRITE)
	fa.store_string(JSON.stringify(out, "\t"))
	fa.close()

## Receita pronta para o gerador: {name, label, kind, builder, group, skinned, seed, ref, pal{Color}, <parâmetros>}.
static func resolve(recipe: Dictionary) -> Dictionary:
	var kind: String = recipe.get("kind", "espada")
	if not KINDS.has(kind):
		kind = "espada"
	var info := kind_info(kind)
	var out := {"name": recipe.get("name", "sem_nome"), "label": recipe.get("label", recipe.get("name", "")), "kind": kind,
		"builder": info.builder, "group": info.group, "skinned": is_skinned(kind), "seed": int(recipe.get("seed", 1)),
		"ref": recipe.get("ref", {})}
	var params: Dictionary = recipe.get("params", {})
	for p: Dictionary in params_for(kind):
		var v: Variant = params.get(p.k, p.def)
		match p.t:
			"f": out[p.k] = clampf(float(v), p.min, p.max)
			"i": out[p.k] = clampi(int(v), p.min, p.max)
			"b": out[p.k] = bool(v)
			"e": out[p.k] = v if (p.opts as Array).has(v) else p.def
	var pal := {}
	var src: Dictionary = recipe.get("palette", {})
	for k in PALETTE_KEYS:
		var c: Variant = src.get(k, PALETTE_DEFAULT[k])
		pal[k] = c if c is Color else Color.html(str(c))
	out["pal"] = pal
	return out

# ------------------------------------------------------------------ receitas padrão a partir dos dados do jogo

const ATTR_STONE := {"str": "#c8423a", "dex": "#3faa58", "int": "#4a74dc"}
const DTYPE_GLOW := {"fire": "#ffb04a", "cold": "#a8f2ff", "lightning": "#fff07a", "phys": "#f2ede0", "chaos": "#d07bff"}

## base do ItemDB -> [tipo, parâmetros, paleta]
const ITEM_BASES := {
	"staff": ["cajado", {"top": "orbe"}, {"stone": "#e0702f", "glow": "#ffb04a"}],
	"bow": ["arco", {}, {}],
	"sword": ["espada", {}, {}],
	"dagger": ["adaga", {}, {"metal": "#b8bec2"}],
	"focus": ["varinha", {}, {"stone": "#6fb6ff", "glow": "#cfeaff", "wood": "#5b4636"}],
	"shield": ["escudo", {"shape": "heater", "emblem": "cruz", "studs": 0}, {"cloth": "#7a2f2f", "gold": "#d8c27a"}],
	"orb": ["orbe", {}, {"stone": "#8a6bd6", "glow": "#e2d4ff"}],
	"quiver": ["aljava", {}, {"cloth": "#a33b2f"}],
	"iron_helm": ["elmo", {"style": "elmo", "crest": 0.6}, {}],
	"leather_hood": ["elmo", {"style": "capuz"}, {"cloth": "#5b4a3a"}],
	"circlet": ["elmo", {"style": "tiara"}, {"stone": "#6fb6ff"}],
	"plate": ["peitoral", {"style": "placas", "pauldrons": 1.1, "skirt": 0.35}, {}],
	"jerkin": ["peitoral", {"style": "couro", "pauldrons": 0.6}, {}],
	"robe": ["peitoral", {"style": "manto", "skirt": 1.4, "tatter": 0.3, "belt": true}, {"cloth": "#3d3a6a", "gold": "#b39a5c"}],
	"greaves": ["botas", {"style": "grevas", "height": 0.7, "spikes": 0.4}, {}],
	"leather_boots": ["botas", {"style": "couro"}, {}],
	"slippers": ["botas", {"style": "sandalia", "height": 0.35}, {}],
	"amulet_str": ["amuleto", {"stone_shape": "gota"}, {"stone": "#c8423a"}],
	"amulet_dex": ["amuleto", {"stone_shape": "losango"}, {"stone": "#3faa58"}],
	"amulet_int": ["amuleto", {"stone_shape": "redondo"}, {"stone": "#4a74dc"}],
	"ring_fire": ["anel", {"stone_shape": "redondo"}, {"stone": "#e0552f"}],
	"ring_cold": ["anel", {"stone_shape": "losango"}, {"stone": "#5ab8e6"}],
	"ring_lightning": ["anel", {"stone_shape": "redondo"}, {"stone": "#e8c53a"}],
	"ring_gold": ["anel", {"stone_shape": "nenhum", "band_w": 1.4}, {"metal": "#d4b45e", "metal_dark": "#8e7436"}],
	"flask_life": ["frasco", {"shape": "redondo", "fill": 0.72, "collar": "ouro", "label_band": true, "glow_top": true}, {"stone": "#c8323a", "glow": "#ff8a7a", "cloth": "#e2d2a4", "gold": "#d4b45e"}],
	"flask_wide": ["frasco", {"shape": "cantil", "fill": 0.85, "neck": 0.8, "strap": true, "collar": "metal"}, {"stone": "#c8323a", "glow": "#ff8a7a", "leather": "#7a5236"}],
	"flask_dense": ["frasco", {"shape": "gota", "fill": 0.8, "neck": 1.2, "cap": "cera", "cage": true, "glow_top": true}, {"stone": "#8e1630", "glow": "#ff5a6e", "metal_dark": "#4a4e52"}],
	"flask_quick": ["frasco", {"shape": "ampola", "fill": 0.85, "neck": 0.7, "cap": "metal", "collar": "metal", "glow_top": true}, {"stone": "#7f8fa0", "glow": "#f2fbff", "metal": "#c9cfd3"}],
	"flask_fury": ["frasco", {"shape": "conico", "fill": 0.75, "neck": 1.3, "cap": "cera", "collar": "ouro", "glow_top": true}, {"stone": "#e0642a", "glow": "#ffc06a", "gold": "#c99a4a"}],
	"flask_granite": ["frasco", {"shape": "jarro", "fill": 0.75, "neck": 0.7, "cap": "metal", "cage": true, "glow_top": true}, {"stone": "#9a8466", "glow": "#e8dcc0", "metal": "#8f8a80", "metal_dark": "#55524c"}],
}

## Tipo de gema ativa -> lapidação (silhueta lê o tipo de skill).
const GEM_CUT := {"projectile": "pontuda", "melee": "octaedro", "orbital": "octaedro", "zone": "lapidada", "nova": "lapidada",
	"aura": "lapidada", "mark": "octaedro", "trap": "bruta", "totem": "bruta", "minion": "bruta"}

static func _hash_seed(s: String) -> int:
	return absi(hash(s)) % 9973 + 1

static func default_for_base(base_id: String, base: Dictionary) -> Dictionary:
	var spec: Array = ITEM_BASES.get(base_id, [])
	if spec.is_empty():
		var slot: String = base.get("slot", "")
		spec = {"weapon": ["espada", {}, {}], "offhand": ["escudo", {}, {}], "helmet": ["elmo", {}, {}], "armor": ["peitoral", {}, {}],
			"boots": ["botas", {}, {}], "amulet": ["amuleto", {}, {}], "ring": ["anel", {}, {}]}.get(slot, ["frasco", {}, {}])
	return {"name": "item_" + base_id, "label": str(base.get("name", base_id)), "kind": spec[0], "ref": {"type": "base", "id": base_id},
		"seed": _hash_seed(base_id), "params": spec[1], "palette": spec[2]}

static func _dtype_of(g: Dictionary) -> String:
	if g.has("dtype"):
		return str(g.dtype)
	for t in ["fire", "cold", "lightning", "chaos", "phys"]:
		if (g.get("tags", []) as Array).has(t):
			return t
	return "phys"

static func gem_cut(g: Dictionary) -> String:
	var tags: Array = g.get("tags", [])
	if GEM_CUT.has(str(g.get("type", ""))):
		return GEM_CUT[str(g.type)]
	for t in ["minion", "totem", "trap"]:
		if tags.has(t):
			return "bruta"
	if tags.has("projectile"):
		return "pontuda"
	if tags.has("melee") or tags.has("orbital"):
		return "octaedro"
	return "lapidada"

static func default_for_gem(gem_id: String, g: Dictionary) -> Dictionary:
	var s := _hash_seed(gem_id)
	return {"name": "gem_" + gem_id, "label": str(g.get("name", gem_id)), "kind": "gema", "ref": {"type": "gem", "id": gem_id},
		"seed": s, "params": {"cut": gem_cut(g), "facets": 5 + s % 4, "height": snappedf(0.82 + float(s % 6) * 0.07, 0.01), "motif": gem_id},
		"palette": {"stone": ATTR_STONE.get(str(g.get("attr", "int")), "#4a74dc"), "glow": DTYPE_GLOW.get(_dtype_of(g), "#f2ede0")}}

static func default_for_support(sup_id: String, g: Dictionary) -> Dictionary:
	var s := _hash_seed(sup_id)
	var cut: String = {"str": "losango", "dex": "hexagono", "int": "disco"}.get(str(g.get("attr", "dex")), "hexagono")
	return {"name": "sup_" + sup_id, "label": str(g.get("name", sup_id)), "kind": "suporte", "ref": {"type": "support", "id": sup_id},
		"seed": s, "params": {"cut": cut, "pips": 1 + s % 4, "motif": sup_id},
		"palette": {"stone": ATTR_STONE.get(str(g.get("attr", "dex")), "#3faa58"), "glow": "#f2ede0"}}

## Cria as receitas que faltam. Devolve os nomes criados.
static func ensure_defaults() -> PackedStringArray:
	var have := list_names()
	var made := PackedStringArray()
	var all: Array = []
	for b in ItemDB.BASES:
		all.append(default_for_base(b, ItemDB.BASES[b]))
	for g in DB.GEMS:
		all.append(default_for_gem(g, DB.GEMS[g]))
	for s in DB.SUPPORTS:
		all.append(default_for_support(s, DB.SUPPORTS[s]))
	all.append({"name": "cur_gema_bruta", "label": "Gema Bruta", "kind": "gema", "ref": {"type": "currency", "id": "gema_bruta"},
		"seed": 41, "params": {"cut": "bruta"}, "palette": {"stone": "#c9558a", "glow": "#ffd0e6"}})
	all.append({"name": "cur_suporte_bruto", "label": "Suporte Bruto", "kind": "suporte", "ref": {"type": "currency", "id": "suporte_bruto"},
		"seed": 43, "params": {"cut": "hexagono", "frame": false, "pips": 0}, "palette": {"stone": "#5fc79a", "glow": "#d8fff0"}})
	for r: Dictionary in all:
		if not have.has(r.name):
			save_recipe(r)
			made.append(r.name)
	return made

static func blank(name_: String, kind: String) -> Dictionary:
	return {"name": name_, "label": name_.capitalize(), "kind": kind, "ref": {}, "seed": 1, "params": {}, "palette": {}}

## Sorteia parâmetros e paleta (mesma semente = mesmo resultado).
static func randomized(name_: String, kind: String, seed_: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var r := blank(name_, kind)
	r.seed = seed_
	for p: Dictionary in params_for(kind):
		match p.t:
			"f": r.params[p.k] = snappedf(rng.randf_range(lerpf(p.min, p.max, 0.1), lerpf(p.min, p.max, 0.9)), 0.01)
			"i": r.params[p.k] = rng.randi_range(p.min, p.max)
			"b": r.params[p.k] = rng.randf() < 0.5
			"e": r.params[p.k] = (p.opts as Array)[rng.randi() % (p.opts as Array).size()]
	var hue := rng.randf()
	var metals := ["#a3a9ac", "#8e7a4e", "#b9b3a3", "#6f7378", "#c7cbd0"]
	r.palette = {
		"metal": metals[rng.randi() % metals.size()],
		"metal_dark": "#" + Color.from_hsv(hue, 0.08, rng.randf_range(0.28, 0.4)).to_html(false),
		"wood": "#" + Color.from_hsv(rng.randf_range(0.05, 0.1), rng.randf_range(0.3, 0.5), rng.randf_range(0.35, 0.55)).to_html(false),
		"leather": "#" + Color.from_hsv(rng.randf_range(0.04, 0.09), rng.randf_range(0.3, 0.5), rng.randf_range(0.3, 0.45)).to_html(false),
		"cloth": "#" + Color.from_hsv(hue, rng.randf_range(0.25, 0.55), rng.randf_range(0.3, 0.55)).to_html(false),
		"gold": "#" + Color.from_hsv(0.12, rng.randf_range(0.4, 0.6), rng.randf_range(0.7, 0.85)).to_html(false),
		"stone": "#" + Color.from_hsv(fposmod(hue + 0.5, 1.0), rng.randf_range(0.5, 0.8), rng.randf_range(0.7, 0.95)).to_html(false),
		"glow": "#" + Color.from_hsv(fposmod(hue + 0.5, 1.0), rng.randf_range(0.2, 0.45), 1.0).to_html(false),
	}
	return r
