class_name CharRecipe
extends RefCounted
## Receitas dos personagens gerados: esquema dos parâmetros, valores padrão, leitura/gravação em JSON
## (tools/recipes/<nome>.json), herança ("base": outra receita + diferenças) e sorteio por semente.
##
## Formato do arquivo:
##   {"name": "maga", "label": "Maga", "body": "humanoide", "base": "", "seed": 7, "clip": "run_a",
##    "params": {"head_size": 1.05, "hair": "longo", ...}, "palette": {"primary": "#3b3558", ...}}
## Só o que difere do padrão (ou da receita-base) precisa aparecer em params/palette.

const DIR := "res://tools/recipes"
const BODIES := ["humanoide", "quadrupede", "totem", "plataforma"]
const BODY_LABELS := {"humanoide": "Humanoide (esqueleto do pacote)", "quadrupede": "Quadrúpede (animação procedural)", "totem": "Totem (estático)",
	"plataforma": "Plataforma (esqueleto Manny + animações do plugin Unreal)"}
const CLIPS := {"humanoide": ["run_a", "walk_a", "idle_a", "run_b", "walk_b"], "quadrupede": ["run_a", "walk_a", "idle_a"], "totem": ["idle_a"], "plataforma": ["run", "idle", "walk", "jump", "triple_jump"]}

const PALETTE_KEYS := ["skin", "hair", "primary", "secondary", "accent", "dark", "bone", "glow"]
const PALETTE_LABELS := {"skin": "Pele / pelagem", "hair": "Cabelo / crina", "primary": "Roupa / pedra", "secondary": "Roupa 2 / capa",
	"accent": "Metal / detalhe", "dark": "Escuro (olhos, botas)", "bone": "Osso (chifres, presas)", "glow": "Brilho (olhos, runas)"}
const PALETTE_DEFAULT := {"skin": "#a79380", "hair": "#979797", "primary": "#3c3c3d", "secondary": "#777777",
	"accent": "#99a0a1", "dark": "#313131", "bone": "#beb295", "glow": "#e7e7e7"}

const H := ["humanoide"]
const Q := ["quadrupede"]
const T := ["totem"]
const HQ := ["humanoide", "quadrupede"]
const P := ["plataforma"]

## Tipos: f = número (slider), e = lista, b = sim/não, i = inteiro.
const PARAMS := [
	{"k": "torso_w", "label": "Tronco: largura", "t": "f", "min": 0.7, "max": 1.7, "def": 1.0, "body": H, "group": "Corpo"},
	{"k": "torso_style", "label": "Tronco: estilo", "t": "e", "opts": ["tunica", "armadura", "costelas"], "def": "tunica", "body": H, "group": "Corpo"},
	{"k": "skirt", "label": "Saia / manto: comprimento", "t": "f", "min": 0.0, "max": 1.8, "def": 0.0, "body": H, "group": "Corpo", "acc": true},
	{"k": "leg_style", "label": "Pernas: estilo", "t": "e", "opts": ["botas", "finas", "grossas"], "def": "botas", "body": H, "group": "Corpo"},
	{"k": "leg_w", "label": "Pernas: grossura", "t": "f", "min": 0.6, "max": 1.7, "def": 1.0, "body": H, "group": "Corpo"},
	{"k": "hand_style", "label": "Mãos: estilo", "t": "e", "opts": ["luva", "garra", "osso"], "def": "luva", "body": H, "group": "Corpo"},
	{"k": "hand_size", "label": "Mãos: tamanho", "t": "f", "min": 0.7, "max": 2.0, "def": 1.0, "body": H, "group": "Corpo"},

	{"k": "head_shape", "label": "Cabeça: formato", "t": "e", "opts": ["redonda", "caveira", "quadrada"], "def": "redonda", "body": H, "group": "Cabeça"},
	{"k": "head_size", "label": "Cabeça: tamanho", "t": "f", "min": 0.7, "max": 1.5, "def": 1.0, "body": H, "group": "Cabeça"},
	{"k": "face", "label": "Rosto", "t": "e", "opts": ["olhos", "brilho", "caveira", "mascara", "visor", "nenhum"], "def": "olhos", "body": HQ, "group": "Cabeça"},
	{"k": "hair", "label": "Cabelo", "t": "e", "opts": ["nenhum", "curto", "rabo", "longo"], "def": "nenhum", "body": H, "group": "Cabeça"},
	{"k": "headgear", "label": "Chapelaria", "t": "e", "opts": ["nenhum", "capuz", "elmo", "chapeu", "coroa"], "def": "nenhum", "body": H, "group": "Cabeça"},
	{"k": "horns", "label": "Chifres: tamanho", "t": "f", "min": 0.0, "max": 1.6, "def": 0.0, "body": HQ, "group": "Cabeça", "acc": true},
	{"k": "horn_style", "label": "Chifres: estilo", "t": "e", "opts": ["curvos", "frente", "carneiro"], "def": "curvos", "body": HQ, "group": "Cabeça"},
	{"k": "ears", "label": "Orelhas pontudas", "t": "f", "min": 0.0, "max": 1.6, "def": 0.0, "body": HQ, "group": "Cabeça", "acc": true},
	{"k": "tusks", "label": "Presas", "t": "f", "min": 0.0, "max": 1.5, "def": 0.0, "body": HQ, "group": "Cabeça", "acc": true},

	{"k": "pauldrons", "label": "Ombreiras", "t": "f", "min": 0.0, "max": 1.6, "def": 0.0, "body": H, "group": "Acessórios", "acc": true},
	{"k": "cape", "label": "Capa: comprimento", "t": "f", "min": 0.0, "max": 1.3, "def": 0.0, "body": H, "group": "Acessórios", "acc": true},
	{"k": "tatter", "label": "Capa / manto: rasgos", "t": "f", "min": 0.0, "max": 1.0, "def": 0.4, "body": H, "group": "Acessórios"},
	{"k": "belt", "label": "Cinto", "t": "b", "def": false, "body": H, "group": "Acessórios"},

	{"k": "q_len", "label": "Corpo: comprimento", "t": "f", "min": 0.75, "max": 1.4, "def": 1.0, "body": Q, "group": "Corpo"},
	{"k": "q_bulk", "label": "Corpo: volume", "t": "f", "min": 0.7, "max": 1.4, "def": 1.0, "body": Q, "group": "Corpo"},
	{"k": "q_legs", "label": "Pernas: comprimento", "t": "f", "min": 0.7, "max": 1.4, "def": 1.0, "body": Q, "group": "Corpo"},
	{"k": "q_head", "label": "Cabeça: tamanho", "t": "f", "min": 0.7, "max": 1.4, "def": 1.0, "body": Q, "group": "Cabeça"},
	{"k": "q_snout", "label": "Focinho", "t": "f", "min": 0.5, "max": 1.5, "def": 1.0, "body": Q, "group": "Cabeça"},
	{"k": "q_tail", "label": "Cauda", "t": "f", "min": 0.0, "max": 1.5, "def": 1.0, "body": Q, "group": "Acessórios"},
	{"k": "q_spikes", "label": "Espinhos no dorso", "t": "f", "min": 0.0, "max": 1.5, "def": 0.0, "body": Q, "group": "Acessórios", "acc": true},
	{"k": "q_mane", "label": "Juba", "t": "f", "min": 0.0, "max": 1.5, "def": 0.0, "body": Q, "group": "Acessórios", "acc": true},

	{"k": "t_tiers", "label": "Andares", "t": "i", "min": 2, "max": 5, "def": 3, "body": T, "group": "Corpo"},
	{"k": "t_width", "label": "Largura", "t": "f", "min": 0.7, "max": 1.4, "def": 1.0, "body": T, "group": "Corpo"},
	{"k": "t_wings", "label": "Asas / chifres laterais", "t": "f", "min": 0.0, "max": 1.5, "def": 1.0, "body": T, "group": "Acessórios"},
	{"k": "t_top", "label": "Topo flutuante", "t": "e", "opts": ["cristal", "orbe", "nenhum"], "def": "cristal", "body": T, "group": "Acessórios"},

	{"k": "p_head", "label": "Cabeça: tamanho", "t": "f", "min": 0.8, "max": 1.3, "def": 1.0, "body": P, "group": "Corpo"},
	{"k": "p_hands", "label": "Mãos: tamanho", "t": "f", "min": 0.7, "max": 1.6, "def": 1.0, "body": P, "group": "Corpo"},

	{"k": "jitter", "label": "Irregularidade (feito à mão)", "t": "f", "min": 0.0, "max": 1.0, "def": 0.3, "body": BODIES, "group": "Acessórios"},
]

static func params_for(body: String) -> Array:
	var out: Array = []
	for p: Dictionary in PARAMS:
		if (p.body as Array).has(body):
			out.append(p)
	return out

static func defaults(body: String) -> Dictionary:
	var d := {}
	for p: Dictionary in params_for(body):
		d[p.k] = p.def
	return d

static func default_clip(body: String) -> String:
	if body == "plataforma":
		return "run"
	return "idle_a" if body == "totem" else "run_a"

static func blank(name_: String, body: String) -> Dictionary:
	return {"name": name_, "label": name_.capitalize(), "body": body, "base": "", "seed": 1, "clip": default_clip(body), "params": {}, "palette": {}}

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
		push_warning("receita inválida: " + path)
		return {}
	var r: Dictionary = parsed
	r["name"] = name_
	return r

static func save_recipe(recipe: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var out := {"name": recipe.name, "label": recipe.get("label", recipe.name), "body": recipe.get("body", "humanoide"),
		"base": recipe.get("base", ""), "seed": int(recipe.get("seed", 1)), "clip": recipe.get("clip", "run_a"),
		"params": recipe.get("params", {}), "palette": {}}
	var pal: Dictionary = recipe.get("palette", {})
	for k in pal:
		out.palette[k] = pal[k] if pal[k] is String else "#" + (pal[k] as Color).to_html(false)
	var fa := FileAccess.open(DIR.path_join(str(recipe.name) + ".json"), FileAccess.WRITE)
	fa.store_string(JSON.stringify(out, "\t"))
	fa.close()

# ------------------------------------------------------------------ resolução

static func _to_color(v: Variant) -> Color:
	return v if v is Color else Color.html(str(v))

## Receita completa e pronta para o gerador: padrões ← receita-base ← receita.
## Devolve {name, label, body, seed, clip, pal: {chave: Color}, <todos os parâmetros do corpo>}.
static func resolve(recipe: Dictionary, depth: int = 0) -> Dictionary:
	var base_name: String = recipe.get("base", "")
	var out: Dictionary
	if base_name != "" and depth < 6:
		var base := load_recipe(base_name)
		if base.is_empty():
			push_warning("receita-base não encontrada: " + base_name)
			out = {}
		else:
			out = resolve(base, depth + 1)
	var body: String = recipe.get("body", out.get("body", "humanoide"))
	if out.is_empty():
		out = defaults(body)
		out["pal"] = {}
		for k in PALETTE_KEYS:
			out.pal[k] = Color.html(PALETTE_DEFAULT[k])
		out["clip"] = default_clip(body)
		out["seed"] = 1
	out["body"] = body
	out["name"] = recipe.get("name", "sem_nome")
	out["label"] = recipe.get("label", out.name)
	if recipe.has("seed"):
		out["seed"] = int(recipe.seed)
	if recipe.has("clip") and (CLIPS[body] as Array).has(recipe.clip):
		out["clip"] = recipe.clip
	var params: Dictionary = recipe.get("params", {})
	for p: Dictionary in params_for(body):
		if not params.has(p.k):
			continue
		var v: Variant = params[p.k]
		match p.t:
			"f": out[p.k] = clampf(float(v), p.min, p.max)
			"i": out[p.k] = clampi(int(v), p.min, p.max)
			"b": out[p.k] = bool(v)
			"e": out[p.k] = v if (p.opts as Array).has(v) else p.def
	var pal: Dictionary = recipe.get("palette", {})
	for k in PALETTE_KEYS:
		if pal.has(k):
			out.pal[k] = _to_color(pal[k])
	return out

# ------------------------------------------------------------------ sorteio

const SKINS := ["#a79380", "#c9ab8c", "#7d6552", "#5b6a4d", "#6f7f86", "#bdb5a6", "#8a7a94", "#93614f"]
const METALS := ["#99a0a1", "#8e7a4e", "#6b5a48", "#b9b3a3", "#55595e"]

## Sorteia parâmetros e paleta a partir da semente (mesma semente = mesma receita).
static func randomized(name_: String, body: String, seed_: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var r := blank(name_, body)
	r.seed = seed_
	for p: Dictionary in params_for(body):
		match p.t:
			"f":
				if p.get("acc", false):
					r.params[p.k] = 0.0 if rng.randf() < 0.5 else snappedf(rng.randf_range(lerpf(p.min, p.max, 0.35), p.max * 0.9), 0.01)
				else:
					r.params[p.k] = snappedf(rng.randf_range(lerpf(p.min, p.max, 0.15), lerpf(p.min, p.max, 0.8)), 0.01)
			"i": r.params[p.k] = rng.randi_range(p.min, p.max)
			"b": r.params[p.k] = rng.randf() < 0.5
			"e": r.params[p.k] = (p.opts as Array)[rng.randi() % (p.opts as Array).size()]
	# paleta: tons apagados como os do pacote, com um brilho saturado para olhos e runas
	var hue := rng.randf()
	var pal := {}
	pal["primary"] = Color.from_hsv(hue, rng.randf_range(0.12, 0.42), rng.randf_range(0.22, 0.45))
	pal["secondary"] = Color.from_hsv(fposmod(hue + rng.randf_range(-0.08, 0.08), 1.0), rng.randf_range(0.08, 0.3), rng.randf_range(0.4, 0.62))
	pal["hair"] = Color.from_hsv(fposmod(hue + rng.randf_range(0.2, 0.6), 1.0), rng.randf_range(0.0, 0.3), rng.randf_range(0.3, 0.7))
	pal["skin"] = Color.html(SKINS[rng.randi() % SKINS.size()])
	pal["accent"] = Color.html(METALS[rng.randi() % METALS.size()])
	pal["dark"] = Color.from_hsv(hue, 0.1, rng.randf_range(0.14, 0.22))
	pal["bone"] = Color.from_hsv(0.11, rng.randf_range(0.1, 0.25), rng.randf_range(0.68, 0.8))
	pal["glow"] = Color.from_hsv(fposmod(hue + 0.5 + rng.randf_range(-0.12, 0.12), 1.0), rng.randf_range(0.45, 0.8), 1.0)
	if body == "totem":
		pal["primary"] = Color.from_hsv(hue, rng.randf_range(0.05, 0.2), rng.randf_range(0.3, 0.45))
	for k in pal:
		r.palette[k] = "#" + (pal[k] as Color).to_html(false)
	return r
