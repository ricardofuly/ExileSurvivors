class_name Metrics
extends RefCounted
## Métricas locais (P2, GDD §19): uma linha JSON por run de mapa em user://metrics.jsonl — nada sai da
## máquina. Serve para balancear com dados de verdade (e com lotes do bot: `--metrics`).
## Resumo: tools/metrics_report.tscn (taxa de conclusão, tempo de morte, escolha de cartas e gemas).

const PATH := "user://metrics.jsonl"
const PATH_BOT := "user://metrics_bot.jsonl"   ## lotes do bot (--metrics) ficam separados das suas runs

## Grava a run. Com GameState.no_save (bot/testes) só grava se a linha de comando tiver --metrics.
static func record(result: Dictionary) -> void:
	if result.get("mode", "map") != "map":
		return
	if GameState.no_save and not OS.get_cmdline_user_args().has("--metrics"):
		return
	var row := {
		"v": 1, "at": Time.get_datetime_string_from_system(), "class": result.get("class", ""),
		"biome": result.get("biome_id", ""), "tier": int(result.get("tier", 1)), "curse": int(result.get("curse", 0)),
		"time": snappedf(float(result.get("time", 0.0)), 0.1), "died": result.get("died", false),
		"boss": result.get("boss_killed", false), "level": int(result.get("level", 1)), "kills": int(result.get("kills", 0)),
		"guided": result.get("guided", false), "daily": result.get("daily", false), "pinnacle": result.get("pinnacle", false),
		"evolutions": result.get("evolutions", []), "picks": result.get("picks", []), "offers": result.get("offers", {}),
		"skills": result.get("skills", []), "bot": GameState.no_save,
	}
	var path := PATH_BOT if GameState.no_save else PATH
	var f := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_line(JSON.stringify(row))
	f.close()

static func load_rows(path: String = PATH) -> Array:
	var out: Array = []
	if not FileAccess.file_exists(path):
		return out
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var r = JSON.parse_string(line)
		if typeof(r) == TYPE_DICTIONARY:
			out.append(r)
	return out

## Resumo em texto: conclusão, morte, por classe e bioma, escolha de cartas por tipo e de gemas.
static func report(rows: Array) -> String:
	if rows.is_empty():
		return "Sem runs registradas em %s." % PATH
	var lines: PackedStringArray = []
	var wins := rows.filter(func(r): return r.get("boss", false))
	var deaths: Array = rows.filter(func(r): return r.get("died", false) and not r.get("boss", false)).map(func(r): return float(r.time))
	deaths.sort()
	lines.append("Runs: %d · vitórias: %d (%.0f%%) · mortes antes do chefe: %d" % [rows.size(), wins.size(), 100.0 * wins.size() / rows.size(), deaths.size()])
	if not deaths.is_empty():
		lines.append("Morte antes do chefe: mediana %s · 25%% %s · 75%% %s" % [_t(deaths[deaths.size() / 2]), _t(deaths[deaths.size() / 4]), _t(deaths[deaths.size() * 3 / 4])])
		var buckets := {}
		for d in deaths:
			var b := int(d / 120.0) * 2
			buckets[b] = int(buckets.get(b, 0)) + 1
		var bl: PackedStringArray = []
		var keys := buckets.keys()
		keys.sort()
		for k in keys:
			bl.append("%d–%d min: %d" % [k, k + 2, buckets[k]])
		lines.append("Mortes por faixa: " + " · ".join(bl))
	for group in ["class", "biome"]:
		var g := {}
		for r in rows:
			var k := str(r.get(group, "?"))
			if not g.has(k):
				g[k] = [0, 0]
			g[k][0] += 1
			if r.get("boss", false):
				g[k][1] += 1
		var gl: PackedStringArray = []
		for k in g:
			gl.append("%s %d/%d" % [k, g[k][1], g[k][0]])
		lines.append(("Por classe: " if group == "class" else "Por bioma: ") + " · ".join(gl))
	# cartas: escolhidas / oferecidas, por tipo e por gema (Nível de Gema e Nova Skill)
	var off := {}
	var pick := {}
	for r in rows:
		var o: Dictionary = r.get("offers", {})
		for id in o:
			off[id] = int(off.get(id, 0)) + int(o[id])
		for id in r.get("picks", []):
			pick[id] = int(pick.get(id, 0)) + 1
	var kinds := {}
	for id in off:
		var kind := str(id).get_slice(":", 0)
		if not kinds.has(kind):
			kinds[kind] = [0, 0]
		kinds[kind][0] += int(off[id])
		kinds[kind][1] += int(pick.get(id, 0))
	var kl: PackedStringArray = []
	for k in kinds:
		kl.append("%s %.0f%%" % [k, 100.0 * kinds[k][1] / maxf(1.0, kinds[k][0])])
	lines.append("Escolha por tipo de carta (escolhida/oferecida): " + " · ".join(kl))
	var gems: Array = []
	for id in off:
		var s := str(id)
		if s.begins_with("gem:") or s.begins_with("new:"):
			gems.append([s, float(pick.get(id, 0)) / maxf(1.0, float(off[id])), int(off[id])])
	gems.sort_custom(func(a, b): return a[1] > b[1])
	var gl2: PackedStringArray = []
	for g in gems.slice(0, 12):
		gl2.append("%s %.0f%% (%d)" % [g[0], g[1] * 100.0, g[2]])
	if not gl2.is_empty():
		lines.append("Gemas mais escolhidas: " + " · ".join(gl2))
	var evos := {}
	for r in rows:
		for e in r.get("evolutions", []):
			evos[e] = int(evos.get(e, 0)) + 1
	if not evos.is_empty():
		var el: PackedStringArray = []
		for e in evos:
			el.append("%s %d" % [e, evos[e]])
		lines.append("Evoluções: " + " · ".join(el))
	return "\n".join(lines)

static func _t(sec: float) -> String:
	return "%d:%02d" % [int(sec) / 60, int(sec) % 60]
