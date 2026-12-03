extends Node
## Gera níveis de todos os biomas com várias sementes e valida: centro livre, tudo conectado,
## espaço livre suficiente para a horda, determinismo. Imprime um mapa de exemplo por bioma.
const GLYPH := {0: ".", 1: "#", 2: "o", 3: "@", 4: "T", 5: " ", 6: "^"}

func _ready() -> void:
	var errors := 0
	var checks := 0
	for biome in DB.BIOME_ORDER:
		var ratios: Array = []
		for s in range(12):
			var gen: Dictionary = LevelGen.new().generate(1000 + s * 77, biome, s % 4 == 3)
			var blocked: PackedByteArray = gen.blocked
			var free := 0
			for i in range(blocked.size()):
				if blocked[i] == 0:
					free += 1
			ratios.append(float(free) / blocked.size())
			# centro livre
			checks += 1
			if blocked[24 * 48 + 24] != 0:
				errors += 1
				print("ERRO centro bloqueado: ", biome, " seed ", s)
			# conectividade: flood a partir do centro alcança toda célula livre
			var seen := PackedByteArray()
			seen.resize(blocked.size())
			var q: Array[int] = [24 * 48 + 24]
			seen[q[0]] = 1
			var qi := 0
			var reached := 1
			while qi < q.size():
				var c := q[qi]
				qi += 1
				for d in [1, -1, 48, -48]:
					var n: int = c + d
					if n < 0 or n >= blocked.size() or (absi(d) == 1 and n / 48 != c / 48):
						continue
					if seen[n] == 0 and blocked[n] == 0:
						seen[n] = 1
						reached += 1
						q.append(n)
			checks += 1
			if reached != free:
				errors += 1
				print("ERRO desconectado: ", biome, " seed ", s, " ", reached, "/", free)
			checks += 1
			var min_free := 0.3 if biome == "abismo" else 0.55
			if float(free) / blocked.size() < min_free:
				errors += 1
				print("ERRO pouco espaço: ", biome, " seed ", s, " ", float(free) / blocked.size())
			# determinismo
			checks += 1
			var again: Dictionary = LevelGen.new().generate(1000 + s * 77, biome, s % 4 == 3)
			if again.blocked != blocked or (again.props as Array).size() != (gen.props as Array).size() 					or (again.decor as Array).size() != (gen.decor as Array).size():
				errors += 1
				print("ERRO não determinístico: ", biome, " seed ", s)
			# decoração (kit de natureza): existe, fica em célula livre, fora do centro e longe de lagoa/vazio
			var decor: Array = gen.decor
			checks += 1
			if decor.size() < 20:
				errors += 1
				print("ERRO pouca decoração: ", biome, " seed ", s, " ", decor.size())
			for d in decor:
				var cx := clampi(int((float(d.x) + 48.0) / 2.0), 0, 47)
				var cz := clampi(int((float(d.z) + 48.0) / 2.0), 0, 47)
				var ok_cell: bool = blocked[cz * 48 + cx] == 0 or d.kind == "bush" or d.kind == "fern"
				var in_pond := false
				for pd in gen.ponds:
					if Vector2(d.x, d.z).distance_to(Vector2(pd.x, pd.z)) < float(pd.r) - 1.2:
						in_pond = true
				checks += 1
				if not ok_cell or in_pond or Vector2(d.x, d.z).length() < 5.5:
					errors += 1
					print("ERRO enfeite mal posto: ", biome, " seed ", s, " ", d)
					break
			# árvores viram uma entrada só (o modelo do kit é escolhido na arena)
			for pr in gen.props:
				checks += 1
				if pr.mesh == "trunk" or pr.mesh == "canopy":
					errors += 1
					print("ERRO árvore no formato antigo: ", biome)
					break
			if s == 0:
				print("=== ", biome, "  props=", (gen.props as Array).size(), " enfeites=", (gen.decor as Array).size(), " lagoas=", (gen.ponds as Array).size())
				var kind: PackedByteArray = gen.kind
				for z in range(0, 48):
					var line := ""
					for x in range(48):
						line += GLYPH[int(kind[z * 48 + x])]
					print(line)
		var lo: float = ratios.min()
		var hi: float = ratios.max()
		print(biome, ": livre %.0f%%–%.0f%%" % [lo * 100.0, hi * 100.0])
	print("TEST LEVELGEN %s (%d verificações, %d erros)" % ["OK" if errors == 0 else "FALHOU", checks, errors])
	get_tree().quit()
