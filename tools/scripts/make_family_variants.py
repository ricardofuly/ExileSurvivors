"""Gera 5 variações (receitas com "base") para cada inimigo das famílias por bioma.

Uso: python tools/scripts/make_family_variants.py
Lê tools/recipes/<bioma>_<papel>.json e grava <bioma>_<papel>_v1..v5.json com só as diferenças.
Depois exporte com: godot --headless --path . res://tools/character_maker.tscn -- --export-all
(ou --export=<lista>). O jogo sorteia uma variação por tipo a cada run (run/visuals.gd).
"""
import colorsys, io, json, os, random

BIOMES = ["ruinas", "pantano", "catacumbas", "deserto", "abismo"]
ROLES = ["enxame", "explosivo", "atirador", "xama", "invocador", "bruto", "raro", "chefe"]
DIR = os.path.join(os.path.dirname(__file__), "..", "recipes")
NAMES = ["Tingido", "Veterano", "Robusto", "Outro rosto", "Corrompido"]
DEF = {"torso_w": 1.0, "head_size": 1.0, "leg_w": 1.0, "hand_size": 1.0, "pauldrons": 0.0, "cape": 0.0, "tatter": 0.4,
       "horns": 0.0, "ears": 0.0, "tusks": 0.0, "skirt": 0.0, "face": "olhos", "headgear": "nenhum", "hair": "nenhum",
       "hand_style": "luva", "leg_style": "botas", "head_shape": "redonda", "torso_style": "tunica", "belt": False}
FACE_NEXT = {"olhos": "brilho", "brilho": "mascara", "mascara": "visor", "visor": "brilho", "nenhum": "brilho"}
GEAR_NEXT = {"nenhum": "capuz", "capuz": "elmo", "elmo": "coroa", "chapeu": "capuz", "coroa": "elmo"}

def hexc(h):
    h = h.lstrip("#")
    return [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]

def tohex(c):
    return "#" + "".join("%02x" % max(0, min(255, round(v * 255))) for v in c)

def shift(h, dh=0.0, ds=0.0, dv=0.0):
    r, g, b = hexc(h)
    hh, s, v = colorsys.rgb_to_hsv(r, g, b)
    return tohex(colorsys.hsv_to_rgb((hh + dh) % 1.0, max(0, min(1, s + ds)), max(0, min(1, v + dv))))

def p(base, k):
    return base.get("params", {}).get(k, DEF.get(k))

def variant(base, n, rng):
    pal = base.get("palette", {})
    role = base["name"].split("_", 1)[1]
    params, palette = {}, {}
    if n == 1:  # Tingido: roupa e brilho em outro tom do mesmo bioma
        dh = rng.choice([-1, 1]) * rng.uniform(0.06, 0.12)
        # paletas quase sem cor (Ruínas, Abismo) precisam de saturação para a troca de tom aparecer
        for k in ("primary", "secondary"):
            if k in pal:
                palette[k] = shift(pal[k], dh, rng.uniform(0.12, 0.22), rng.uniform(-0.1, 0.08))
        if "accent" in pal:
            palette["accent"] = shift(pal["accent"], dh * 0.5, 0.08, 0.06)
        if "skin" in pal:   # pele/osso um pouco mais velha ou mais clara: muda também quem anda sem roupa
            palette["skin"] = shift(pal["skin"], 0.02, rng.uniform(0.06, 0.12), rng.choice([-0.1, 0.07]))
        if "glow" in pal:
            palette["glow"] = shift(pal["glow"], rng.uniform(-0.15, 0.15))
        if p(base, "hair") != "nenhum":
            params["hair"] = rng.choice(["curto", "rabo", "longo"])
    elif n == 2:  # Veterano: ombreiras, cinto, capa rasgada
        params["pauldrons"] = round(max(float(p(base, "pauldrons")), rng.uniform(0.8, 1.2)), 2)
        params["belt"] = True
        params["cape"] = round(max(float(p(base, "cape")), rng.uniform(0.45, 0.8)), 2)
        params["tatter"] = round(rng.uniform(0.6, 0.9), 2)
        if "accent" in pal:
            palette["accent"] = shift(pal["accent"], 0.0, 0.05, 0.08)
    elif n == 3:  # Robusto (papéis pesados) ou Esguio (leves)
        heavy = role in ("bruto", "raro", "chefe", "xama")
        k = 1.3 if heavy else 0.78
        params["torso_w"] = round(float(p(base, "torso_w")) * k, 2)
        params["head_size"] = round(float(p(base, "head_size")) * (0.86 if heavy else 1.2), 2)
        params["hand_size"] = round(float(p(base, "hand_size")) * (1.25 if heavy else 0.85), 2)
        if p(base, "leg_style") != "grossas":
            params["leg_w"] = round(float(p(base, "leg_w")) * (1.25 if heavy else 0.8), 2)
        if heavy and float(p(base, "pauldrons")) < 0.05:
            params["pauldrons"] = 0.7
    elif n == 4:  # Outro rosto e outra chapelaria (caveiras continuam caveiras)
        face = p(base, "face")
        if face != "caveira":
            params["face"] = FACE_NEXT.get(face, "brilho")
        gear = p(base, "headgear")
        options = [g for g in ("capuz", "elmo", "coroa", "nenhum") if g != gear]
        if role in ("bruto", "chefe", "enxame", "explosivo"):
            options = [g for g in options if g != "coroa"]
        new_gear = GEAR_NEXT.get(gear, "capuz")
        params["headgear"] = new_gear if new_gear in options else options[0]
        if float(p(base, "horns")) > 0.05:
            params["horn_style"] = rng.choice(["curvos", "frente", "carneiro"])
    elif n == 5:  # Corrompido: mais escuro, brilho forte, garras e rasgos
        for k in ("skin", "primary", "secondary", "dark"):
            if k in pal:
                palette[k] = shift(pal[k], 0.0, 0.05, -0.08)
        if "glow" in pal:
            palette["glow"] = shift(pal["glow"], rng.uniform(-0.08, 0.08), 0.15, 0.1)
        params["hand_style"] = "osso" if p(base, "hand_style") == "osso" else "garra"
        params["tatter"] = round(rng.uniform(0.75, 1.0), 2)
        params["jitter"] = round(min(1.0, float(base.get("params", {}).get("jitter", 0.3)) + 0.25), 2)
        if p(base, "face") not in ("caveira", "mascara", "visor"):
            params["face"] = "brilho"
        if float(p(base, "horns")) < 0.05 and role not in ("enxame", "explosivo"):
            params["horns"] = round(rng.uniform(0.45, 0.8), 2)
    return params, palette

def main():
    made = 0
    for b in BIOMES:
        for r in ROLES:
            name = "%s_%s" % (b, r)
            path = os.path.join(DIR, name + ".json")
            base = json.load(io.open(path, encoding="utf-8"))
            for n in range(1, 6):
                rng = random.Random("%s:%d" % (name, n))
                params, palette = variant(base, n, rng)
                out = {"name": "%s_v%d" % (name, n), "label": "%s — %s" % (base.get("label", name), NAMES[n - 1]),
                       "body": "humanoide", "base": name, "seed": int(base.get("seed", 1)) * 10 + n,
                       "clip": base.get("clip", "run_a"), "params": params, "palette": palette}
                io.open(os.path.join(DIR, out["name"] + ".json"), "w", encoding="utf-8", newline="\n").write(
                    json.dumps(out, ensure_ascii=False, indent="\t"))
                made += 1
    print("variações gravadas:", made)

if __name__ == "__main__":
    main()
