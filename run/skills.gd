extends Node3D
## Skills automáticas (GDD §7): gema ativa + suportes que mudam COMO a skill funciona + evoluções.
## Cada disparo tira um snapshot dos stats (calc) — comportamento previsível (GDD §16.5).

const ELEMENTS := [1, 2, 3]                 # fogo, gelo, raio
const TAG_STATS := ["projectile", "area", "melee", "minion", "orbital", "trap"]
const LEVEL_TAGS := ["projectile", "area", "melee", "fire", "cold", "lightning", "minion"]
const MAX_TRAPS := 36
const MAX_MINIONS := 12
const EVOLVED_MORE := 0.6
## elemento do pacote Magic Circles / estilo do Storm & Wind por tipo de dano (phys, fire, cold, lightning, chaos)
const MAGIC_ELEMENT := ["nature", "fire", "frost", "arcane", "shadow"]
const STRIKE_STYLE := ["holy", "fire", "arcane", "storm", "void"]
const TORNADO_VARIANT := ["Blue", "fire", "Blue", "Blue", "poison"]

var run
var horde
var slots: Array = []
var delayed: Array = []      # [{t, fn}]
var zones: Array = []        # zonas de dano do jogador
var traps: Array = []
var totems: Array = []
var cyclones: Array = []
var volley_t := 8.0
var storm_t := 4.0
var phantom_rain_t := 6.0     ## Ascendência: Chuva Fantasma
var sky_t := 4.0              ## Ascendência: Céu Partido
var quake_t := 3.0            ## Ascendência: Passos Sísmicos
var pact_t := 0.0             ## Ascendência: Pacto Sombrio
var blade_mesh: BoxMesh
var white_mat: StandardMaterial3D
var ext                       ## run/gems2.gd: as 22 gemas do Apêndice D do GDD
var items                     ## run/item_skills.gd: Habilidades de Item dos Únicos de Habilidade (GDD §9.8)
var crit_acc := 0
var crit_cd := 0.0

func setup(run_ref) -> void:
	run = run_ref
	horde = run.horde
	blade_mesh = BoxMesh.new()
	blade_mesh.size = Vector3(1.0, 0.12, 0.3)
	white_mat = StandardMaterial3D.new()
	white_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white_mat.albedo_color = Color(0.95, 0.95, 1.0)
	ext = load("res://run/gems2.gd").new()
	ext.setup(self)
	add_child(ext)
	items = load("res://run/item_skills.gd").new()
	items.setup(self)
	add_child(items)

## Definição de um slot: gema (DB.GEMS) ou Habilidade de Item (ItemDB.ITEM_SKILLS), mesmo formato.
func gem_def(s: Dictionary) -> Dictionary:
	if s.has("item_skill"):
		return ItemDB.ITEM_SKILLS[s.item_skill]
	return DB.GEMS[s.gem]

# ------------------------------------------------------------------ loadout
func add_skill(gem_id: String, supports: Array, sockets: int, quality: int) -> Dictionary:
	var s := {
		"idx": slots.size(), "gem": gem_id, "level": 1, "supports": supports.duplicate(), "absorbed": [],
		"sockets": sockets, "quality": quality, "evolved": "", "cd": 0.4 + 0.25 * slots.size(), "casts": 0,
		"angle": 0.0, "nodes": [], "zone": 0, "minions": [], "c": {}, "boom_t": 6.0,
	}
	slots.append(s)
	return s

func has_gem(gem_id: String) -> bool:
	for s in slots:
		if s.gem == gem_id:
			return true
	return false

func free_sockets(s: Dictionary) -> int:
	return int(s.sockets) - (s.supports as Array).size()

func all_supports(s: Dictionary) -> Array:
	return (s.supports as Array) + (s.absorbed as Array)

## Receita de evolução montada nesta skill (id) ou "".
func recipe_for(s: Dictionary) -> String:
	if s.evolved != "":
		return ""
	for eid in DB.EVOLUTIONS:
		var e: Dictionary = DB.EVOLUTIONS[eid]
		if e.gem == s.gem and (s.supports as Array).has(e.supports[0]) and (s.supports as Array).has(e.supports[1]):
			return eid
	return ""

func evolve(s: Dictionary, evo_id: String) -> void:
	var e: Dictionary = DB.EVOLUTIONS[evo_id]
	s.evolved = evo_id
	for sup in e.supports:
		(s.supports as Array).erase(sup)
		(s.absorbed as Array).append(sup)   # efeito permanente; libera 2 sockets (GDD §7.7)
	s.cd = 0.2

func skill_name(s: Dictionary) -> String:
	if s.evolved != "":
		return DB.EVOLUTIONS[s.evolved].name
	return gem_def(s).name

func eff_level(s: Dictionary) -> int:
	var g: Dictionary = gem_def(s)
	var sb: StatBlock = run.sb
	var lv := int(s.level) + int(sb.f("gem_level"))
	for t in LEVEL_TAGS:
		if (g.tags as Array).has(t):
			lv += int(sb.f("gem_level_" + t))
	return lv

# ------------------------------------------------------------------ snapshot
func calc(s: Dictionary) -> Dictionary:
	var g: Dictionary = gem_def(s)
	var sb: StatBlock = run.sb
	var tags: Array = g.tags
	var lv := eff_level(s)
	var loc := {"count": 0.0, "pierce": 0.0, "chain": 0.0, "fork": 0.0, "area": 0.0, "cd": 1.0, "duration": 0.0, "echo": 0.0,
		"leech": 0.0, "death_explode": 0.0, "convert": 0.0, "crit_inc": 0.0, "crit_mult": 0.0, "added_fire": 0.0,
		"added_cold": 0.0, "chill": 0.0, "power": 0.0, "added_lightning": 0.0, "added_chaos": 0.0,
		"ricochet": 0.0, "returns": 0.0, "nova": 0.0, "parallel": 0.0, "cascade": 0.0, "repeat": 0.0, "ancestral": 0.0,
		"aftershock": 0.0, "shockwave": 0.0, "pen": 0.0, "prolif": 0.0, "swift": 0.0, "wither": 0.0, "bleed": 0.0,
		"poison": 0.0, "momentum": 0.0, "execute": 0.0, "knock": 0.0, "on_dodge": 0.0, "on_crit": 0.0,
		"minion_power": 0.0, "instability": 0.0, "mirage": 0.0, "curse": 0.0}
	var lvd: Dictionary = g.get("lv", {})
	for k in lvd:
		if int(k) <= lv:
			var d: Dictionary = lvd[k]
			for key in d:
				if key == "cd":
					loc.cd *= float(d[key])
				else:
					loc[key] = float(loc.get(key, 0.0)) + float(d[key])
	var cycle := 1.0
	var more := 1.0
	for sid in all_supports(s):
		var sup: Dictionary = DB.SUPPORTS.get(sid, {})
		if sup.is_empty():
			continue
		cycle *= float(sup.cycle)
		more *= 1.0 + float(sup.more)
		for key in sup.p:
			loc[key] = float(loc.get(key, 0.0)) + float(sup.p[key])
	if s.evolved != "":
		more *= 1.0 + EVOLVED_MORE
		match s.evolved:
			"living_storm":
				loc.chain += 8.0
			"shard_storm":
				loc.pierce += 3.0
				loc.count += 1.0
			"orbital_reaper":
				loc.count += 2.0
			"spark_swarm":
				loc.count += 2.0
			"bone_legion_evo":
				loc.count += 2.0
				loc.minion_power += 1.0
			"blade_storm":
				loc.chain += 2.0

	# tipo de dano (conversão / Tempestade Perpétua)
	var dtype: int = DB.DMG_TYPES.find(g.dtype)
	if loc.convert > 0.0:
		dtype = [1, 2, 3, 1, 4][dtype]
	if sb.has_flag("ks_perpetual_storm") and dtype != 4:
		dtype = ELEMENTS[int(s.casts) % 3]
	if sb.has_flag("ks_avatar_fire") and dtype != 4:
		dtype = 1        # Avatar do Fogo: tudo que não é Caos vira Fogo
	var blackflame: bool = sb.has_flag("ks_blackflame")
	if blackflame and dtype == 1:
		dtype = 4        # Pacto da Chama Negra: Fogo vira Caos
	var dname: String = DB.DMG_TYPES[dtype]

	var keys: Array = ["damage", "damage_" + dname]
	if dtype >= 1 and dtype <= 3:
		keys.append("damage_elemental")
	for t in TAG_STATS:
		if tags.has(t):
			keys.append("damage_" + t)
	if tags.has("totem") and not keys.has("damage_trap"):
		keys.append("damage_trap")
	var inc := sb.inc_sum(keys)
	more *= sb.more_prod(keys)
	if sb.has_flag("ks_perpetual_storm") and dtype >= 1 and dtype <= 3:
		more *= 1.25
	if sb.has_flag("ks_avatar_fire") and dtype == 1:
		more *= 1.2
	if blackflame and dtype == 4:
		more *= 1.2
	if sb.has_flag("ks_resolute"):
		more *= 1.3
	# Ascendência: Massacre (acúmulos por abate) e Pacto Sombrio (buff periódico)
	if run.massacre_stacks > 0 and sb.has_flag("asc_massacre"):
		more *= 1.0 + 0.03 * run.massacre_stacks
	if run.dark_pact_t > 0.0:
		more *= 1.3
	if loc.pen > 0.0 and dtype >= 1 and dtype <= 3:
		more *= 1.0 + loc.pen
	if loc.momentum > 0.0:
		more *= 1.3 if run.player.moving else 0.9
	# buffs de campo: Grito de Guerra e Estandarte
	if run.warcry_t > 0.0:
		more *= run.warcry_more
	if run.banner_inside:
		more *= run.banner_more

	var base: float = float(g.dmg) * (1.0 + DB.GEM_LEVEL_DMG * (lv - 1)) * (1.0 + int(s.quality) * 0.005)
	var added: float = sb.f("added_" + dname) + (loc.added_fire + loc.added_cold + loc.added_lightning + loc.added_chaos) * (1.0 + 0.3 * (lv - 1))
	if tags.has("projectile") and run.flamewall_t > 0.0:
		added += run.flamewall_added      # Muralha de Chamas: projéteis ganham fogo
	if g.type == "orbital" or g.type == "aura" or g.type == "zone" or g.type == "cyclone":
		added *= 0.35      # skills de acerto rápido recebem menos dano adicionado (eficácia)
	var dmg: float = (base + added) * maxf(0.0, 1.0 + inc) * more
	if float(g.dmg) <= 0.0:
		dmg = 0.0

	var cdr := clampf(sb.i("cooldown"), -0.5, 1.5)
	var cdscale := cycle * float(loc.cd) / (1.0 + cdr)
	cdscale = maxf(cdscale, 0.4)     # teto de −60% (GDD §13.5)
	var area := maxf(0.3, 1.0 + sb.i("area") + float(loc.area))
	var count := int(g.p.get("count", 1)) + int(loc.count)
	if tags.has("projectile"):
		count += int(sb.f("proj_count"))
	if g.type == "minion" or g.type == "spirits":
		count += int(sb.f("minion_count"))
	if (g.type == "trap" or g.type == "totem") and sb.has_flag("asc_trap_master"):
		count += 1
	var leech := (sb.f("life_leech") + float(loc.leech) + (1.5 if sb.has_flag("ks_blood_pact") else 0.0)) * 0.01
	var knock := 0.0
	match g.type:
		"melee", "quake":
			knock = 7.0
		"nova":
			knock = 4.0
		"projectile":
			knock = 1.5
	knock += loc.knock
	return {
		"dmg": dmg, "dtype": dtype, "cd": float(g.cd) * cdscale, "cdscale": cdscale, "count": maxi(count, 1),
		"pierce": int(g.p.get("pierce", 0)) + int(loc.pierce), "chain": int(g.p.get("chain", 0)) + int(loc.chain),
		"fork": int(loc.fork), "area": pow(area, 0.7), "dur": maxf(0.2, 1.0 + sb.i("duration") + float(loc.duration)),
		"pspeed": maxf(0.3, 1.0 + sb.i("proj_speed")),
		"crit": 0.0 if sb.has_flag("ks_resolute") else minf(1.0, (5.0 + sb.f("crit_chance")) * 0.01 * maxf(0.0, 1.0 + sb.i("crit_chance") + float(loc.crit_inc))),
		"critm": (150.0 + sb.f("crit_mult") + float(loc.crit_mult)) * 0.01,
		"ail": maxf(0.0, 1.0 + sb.i("ailment_chance")), "knock": knock, "leech": leech,
		"dexp": float(loc.death_explode), "chill": loc.chill > 0.0 or loc.added_cold > 0.0, "echo": int(loc.echo),
		"power": float(g.p.get("power", 0.0)) + float(loc.power), "level": lv,
		"ricochet": int(loc.ricochet), "returns": int(loc.returns), "nova": loc.nova > 0.0, "parallel": loc.parallel > 0.0,
		"cascade": int(loc.cascade), "repeat": int(loc.repeat), "ancestral": int(loc.ancestral), "aftershock": loc.aftershock > 0.0,
		"shockwave": loc.shockwave > 0.0, "prolif": loc.prolif > 0.0, "swift": loc.swift, "wither": loc.wither, "bleed": loc.bleed,
		"poison": loc.poison, "execute": loc.execute, "on_dodge": loc.on_dodge > 0.0, "on_crit": loc.on_crit > 0.0,
		"minion_power": loc.minion_power > 0.0, "instability": loc.instability > 0.0, "mirage": loc.mirage > 0.0, "curse": loc.curse,
	}

func set_spec(c: Dictionary, s: Dictionary, mult: float = 1.0) -> void:
	horde.SetHit(c.dmg * mult, c.dtype, c.crit, c.critm, c.ail, c.knock, s.idx, c.leech, c.dexp, c.chill)
	if c.get("bleed", 0.0) > 0.0 or c.get("poison", 0.0) > 0.0 or c.get("wither", 0.0) > 0.0 or c.get("curse", 0.0) > 0.0 \
			or c.get("execute", 0.0) > 0.0 or c.get("prolif", false) or c.get("swift", 0.0) > 0.0:
		horde.SetHitExtra(c.bleed, c.poison, c.wither, c.curse, c.execute, c.prolif, 1.0 + c.swift)

## Acerto em área com Cascata (repete em pontos vizinhos) e Abalo Secundário (repete 0,5 s depois).
func area_hit(s: Dictionary, c: Dictionary, x: float, z: float, r: float, mult: float = 1.0, allow_echo: bool = true) -> int:
	set_spec(c, s, mult)
	var n: int = horde.HitCircle(x, z, r)
	if allow_echo:
		var cas: int = c.get("cascade", 0)
		for k in range(cas):
			var a: float = TAU * k / maxf(1.0, float(cas)) + run.time
			var q: Vector2 = Vector2(x, z) + Vector2.from_angle(a) * r * 1.5
			set_spec(c, s, mult)
			horde.HitCircle(q.x, q.y, r * 0.8)
			run.fx.ring(q.x, q.y, r * 0.8, color_of(c), 0.3, 0.2)
		if c.get("aftershock", false):
			later(0.5, func():
				area_hit(s, c, x, z, r, mult * 0.6, false)
				run.fx.ring(x, z, r, color_of(c), 0.3, 0.25)
				run.vfx.scene("earth_spike", Vector3(x, 0, z), {"scale": clampf(r * 0.5, 0.6, 2.0)}))
	return n

## Golpe corpo a corpo em cone com Chamado Ancestral, Onda de Choque e Abalo Secundário.
func melee_strike(s: Dictionary, c: Dictionary, p: Vector2, dir: Vector2, r: float, arc: float, mult: float = 1.0) -> void:
	set_spec(c, s, mult)
	horde.HitCone(p.x, p.y, dir.x, dir.y, r, cos(deg_to_rad(arc * 0.5)))
	run.fx.cone(p.x, p.y, dir, r, arc, color_of(c), 0.2)
	run.vfx.slash(p.x, p.y, dir, r, arc + 30.0)
	for k in range(int(c.get("ancestral", 0))):
		var h: int = horde.RandomInRange(p.x, p.y, r + 3.0)
		if h < 0:
			break
		var d2: Vector2 = ((horde.GetPos(h) as Vector2) - p).normalized()
		set_spec(c, s, mult * 0.8)
		horde.HitCone(p.x, p.y, d2.x, d2.y, r, cos(deg_to_rad(arc * 0.4)))
		run.vfx.scene("b_slash", Vector3(p.x + d2.x * r * 0.5, 1.0, p.y + d2.y * r * 0.5), {"yaw": atan2(d2.x, d2.y)})
	if c.get("shockwave", false):
		area_hit(s, c, p.x, p.y, 2.6 * c.area, mult * 0.5, false)
		run.fx.ring(p.x, p.y, 2.6 * c.area, color_of(c), 0.25, 0.25)
	if c.get("aftershock", false):
		var q: Vector2 = p + dir * r * 0.6
		later(0.5, func(): area_hit(s, c, q.x, q.y, r * 0.6, mult * 0.6, false))

## Esquiva do jogador: dispara as skills com Gatilho na Esquiva (e os ápices de Ascendência de esquiva).
func on_dodge() -> void:
	for s in slots:
		var c := calc(s)
		if c.on_dodge:
			_cast(s, DB.GEMS[s.gem], c, true)
	var p: Vector2 = run.player.pos
	if run.sb.has_flag("asc_storm_dodge"):
		asc_blast(p.x, p.y, 5.0, 2.2, 3, "holy")
	if run.sb.has_flag("asc_mine_trail"):
		for k in range(3):
			var q: Vector2 = p + Vector2.from_angle(TAU * k / 3.0 + randf()) * 1.6
			run.fx.ring(q.x, q.y, 0.5, DB.DMG_COLORS.fire, 1.0, 0.15)
			later(1.0, func(): asc_blast(q.x, q.y, 3.0, 1.6, 1, "fire"))

## Dano base dos efeitos de Ascendência: escala com o nível da run e com o Dano "Mais" global.
func asc_damage(mult: float) -> float:
	return (14.0 + 5.0 * run.level) * mult * run.sb.more_prod(["damage"]) * maxf(0.2, 1.0 + run.sb.i("damage"))

## Explosão de Ascendência num ponto (slot 15 = fonte genérica no medidor de dano).
func asc_blast(x: float, z: float, r: float, mult: float, dtype: int, look: String) -> void:
	if run.over:
		return
	horde.SetHit(asc_damage(mult), dtype, 0.05, 1.5, 1.0, 0.4, 15, 0.0, 0.0, dtype == 2)
	horde.HitCircle(x, z, r)
	run.vfx.strike(x, z, look, r)
	run.fx.ring(x, z, r, DB.DMG_COLORS[DB.DMG_TYPES[dtype]], 0.3, 0.25)

# ganchos das Habilidades de Item (run/item_skills.gd)
func on_hit_taken(raw: float) -> void:
	items.on_hit_taken(raw)

func on_xp_collected() -> void:
	items.on_xp_collected()

func on_enemy_death(x: float, z: float) -> void:
	items.on_enemy_death(x, z)

## Impacto visual de um projétil que acertou sem explodir (evento 6 da simulação). Cada gema tem o seu;
## as demais usam o do elemento. Limite por slot para não engolir o orçamento de efeitos na horda.
var _proj_fx_t := {}
const PROJ_HIT_FX := {
	"ice_lance": "ice", "blades": "steel_big", "dagger_fan": "steel", "boomerang": "steel_big", "shield_throw": "steel_big",
	"skeleton_archers": "arrow", "spark": "spark", "lightning_spear": "spark", "tornado_shot": "arrow",
	"skeleton_mages": "", "sentinel_totem": "",
}

func on_proj_hit(slot: int, x: float, z: float, dtype: int, ang: float) -> void:
	var now: float = run.time
	if now - float(_proj_fx_t.get(slot, -1.0)) < 0.045:
		return
	_proj_fx_t[slot] = now
	var gem := ""
	if slot >= 0 and slot < slots.size():
		gem = str(slots[slot].gem)
	var kind: String = PROJ_HIT_FX.get(gem, "")
	if kind == "":
		kind = ["steel", "fire", "ice", "spark", "chaos"][clampi(dtype, 0, 4)]
	var v = run.vfx
	match kind:
		"ice":
			v.scene("ice_shards", Vector3(x, 0.9, z), {"scale": 0.55, "yaw": ang})
			v.flip("smoke", x, z, 1.4, 0.8, Color(0.7, 0.9, 1.0), 1.5)
		"steel":
			v.flip("slash_sparks", x, z, 1.3, 1.0)
		"steel_big":
			v.flip("slash_hit", x, z, 1.8, 1.0)
			v.flip("slash_sparks", x, z, 1.6, 1.0)
		"arrow":
			v.flip("slash_sparks", x, z, 1.0, 0.9, Color(1.0, 0.9, 0.75))
			v.flip("smoke", x, z, 0.9, 0.5, Color(0.8, 0.75, 0.65), 2.0)
		"spark":
			v.scene("ember_zap", Vector3(x, 0.9, z), {"scale": 0.55})
			var j := PackedVector2Array([Vector2(x, z) + Vector2(randf_range(-0.9, 0.9), randf_range(-0.9, 0.9)), Vector2(x, z),
				Vector2(x, z) + Vector2(randf_range(-0.9, 0.9), randf_range(-0.9, 0.9))])
			run.fx.lightning(j, Color(0.6, 0.85, 1.0), 0.1, 0.08)
		"fire":
			v.flip("fire_impact", x, z, 1.5, 0.9)
		"chaos":
			v.flip("purple_impact", x, z, 1.5, 0.9)

func color_of(c: Dictionary) -> Color:
	return DB.DMG_COLORS[DB.DMG_TYPES[c.dtype]]

func later(t: float, fn: Callable) -> void:
	delayed.append({"t": t, "fn": fn})

# ------------------------------------------------------------------ tick
func tick(dt: float) -> void:
	var p: Vector2 = run.player.pos
	for s in slots:
		var g: Dictionary = DB.GEMS[s.gem]
		match g.type:
			"orbital":
				_tick_orbital(s, g, dt, p)
			"aura":
				_tick_aura(s, g, p)
			"minion":
				_tick_minions(s, g, dt, p)
		s.cd -= dt
		if s.cd <= 0.0:
			var c := calc(s)
			s.c = c
			if _cast(s, g, c, false):
				_cast_sound(g)
				s.casts += 1
				s.cd = c.cd
				for r in range(int(c.get("repeat", 0))):
					later(0.16 * (r + 1), _echo.bind(s))
				if c.get("mirage", false):
					var origin: Vector2 = run.player.pos
					later(0.6, _mirage.bind(s, origin))
				if c.echo > 0:
					later(0.3, _echo.bind(s))
				if g.type == "projectile" and run.sb.has_flag("asc_phantom_volley") and int(s.casts) % 4 == 0:
					later(0.15, _echo.bind(s))
			else:
				s.cd = 0.2

	for i in range(delayed.size() - 1, -1, -1):
		var d: Dictionary = delayed[i]
		d.t -= dt
		if d.t <= 0.0:
			delayed.remove_at(i)
			(d.fn as Callable).call()

	_tick_zones(dt)
	_tick_traps(dt)
	_tick_totems(dt)
	_tick_cyclones(dt)
	ext.tick(dt)
	items.tick(dt)

	# Gatilho em Crítico: a cada 8 críticos (no máximo 4 disparos por segundo)
	crit_acc += int(horde.TakeCrits())
	crit_cd -= dt
	if crit_acc >= 8 and crit_cd <= 0.0:
		crit_acc -= 8
		crit_cd = 0.25
		for s2 in slots:
			if not (s2.c as Dictionary).is_empty() and s2.c.get("on_crit", false):
				_cast(s2, DB.GEMS[s2.gem], calc(s2), true)
	crit_acc = mini(crit_acc, 40)

	# boons do Altar
	if run.altar_specials.has("extra_volley"):
		volley_t -= dt
		if volley_t <= 0.0:
			volley_t = 8.0
			for s in slots:
				if (DB.GEMS[s.gem].tags as Array).has("projectile") and DB.GEMS[s.gem].type != "totem":
					_echo(s)
	# ápices de Ascendência periódicos
	if run.sb.has_flag("asc_phantom_rain"):
		phantom_rain_t -= dt
		if phantom_rain_t <= 0.0:
			phantom_rain_t = 6.0
			for s in slots:
				if (DB.GEMS[s.gem].tags as Array).has("projectile") and DB.GEMS[s.gem].type != "totem":
					_echo(s)
	if run.sb.has_flag("asc_sky_split"):
		sky_t -= dt
		if sky_t <= 0.0:
			sky_t = 4.0
			var h2: int = horde.RandomInRange(p.x, p.y, 13.0)
			if h2 >= 0:
				var tp2: Vector2 = horde.GetPos(h2)
				asc_blast(tp2.x, tp2.y, 2.6, 4.0, 3, "holy")
	if run.sb.has_flag("asc_quake_steps"):
		if run.player.moving:
			quake_t -= dt
		if quake_t <= 0.0:
			quake_t = 3.0
			asc_blast(p.x, p.y, 4.0, 1.8, 0, "holy")
	if run.sb.has_flag("asc_dark_pact"):
		pact_t -= dt
		if pact_t <= 0.0 and _has_minions():
			pact_t = 10.0
			run.dark_pact_t = 4.0
			run.fx.text(p.x, p.y, "Pacto Sombrio", Color(0.75, 0.6, 1.0), 1.0, 1.0)
			run.fx.ring(p.x, p.y, 3.0, Color(0.6, 0.4, 0.95), 0.4, 0.3)
	if run.altar_specials.has("inner_storm"):
		storm_t -= dt
		if storm_t <= 0.0:
			storm_t = 4.0
			var sdmg: float = (20.0 + 7.0 * run.level) * run.sb.more_prod(["damage"])
			for k in range(6):
				var h: int = horde.RandomInRange(p.x, p.y, 14.0)
				if h < 0:
					break
				var tp: Vector2 = horde.GetPos(h)
				horde.SetHit(sdmg, 3, 0.1, 1.5, 1.0, 0.0, 15, 0.0, 0.0, false)
				horde.HitCircle(tp.x, tp.y, 1.8)
				run.vfx.strike(tp.x, tp.y, "holy", 1.8)
				run.fx.ring(tp.x, tp.y, 1.8, DB.DMG_COLORS.lightning, 0.25, 0.25)

func _mirage(s: Dictionary, origin: Vector2) -> void:
	if run.over:
		return
	var c := calc(s)
	c.dmg *= 0.5
	run.vfx.scene("parry", Vector3(origin.x, 1.0, origin.y))
	var g: Dictionary = DB.GEMS[s.gem]
	if g.type == "projectile":
		_cast_projectile(s, g, c, origin)
	else:
		ext.cast(s, g, c, origin, true)

func _echo(s: Dictionary) -> void:
	if run.over:
		return
	var c := calc(s)
	_cast(s, DB.GEMS[s.gem], c, true)

# ------------------------------------------------------------------ disparo
## Som do disparo por tipo/elemento (o Sound limita repetições por segundo).
func _cast_sound(g: Dictionary) -> void:
	var tags: Array = g.get("tags", [])
	if tags.has("melee"):
		Sound.sfx("quake" if g.type == "fissure" or str(g.get("name", "")).contains("Terremoto") else "swing")
	elif g.get("dtype", "") == "fire":
		Sound.sfx("fire")
	elif tags.has("projectile") or tags.has("attack"):
		Sound.sfx("throw", 1.15)

func _cast(s: Dictionary, g: Dictionary, c: Dictionary, is_echo: bool) -> bool:
	var p: Vector2 = run.player.pos
	match g.type:
		"projectile":
			return _cast_projectile(s, g, c, p)
		"chain":
			return _cast_chain(s, g, c, p)
		"melee":
			return _cast_melee(s, g, c, p)
		"zone":
			return _cast_zone(s, g, c, p)
		"nova":
			return _cast_nova(s, g, c, p)
		"trap":
			return _cast_trap(s, g, c, p)
		"totem":
			return _cast_totem(s, g, c, p, is_echo)
		"mark":
			return _cast_mark(s, g, c, p)
		"cyclone":
			return _cast_cyclone(s, g, c, p)
		"orbital":
			return _hit_orbital(s, g, c)
		"aura":
			set_spec(c, s)
			horde.HitCircle(p.x, p.y, float(g.p.radius) * c.area)
			return true
		"minion":
			return true
	return ext.cast(s, g, c, p, is_echo)

func _cast_projectile(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	if s.evolved == "meteor_rain":
		return _cast_meteors(s, c, p)
	var dir := Vector2.ZERO
	if g.aim == "forward":
		if horde.AliveCount() == 0:
			return false
		dir = run.player.facing
	else:
		var h: int = horde.Nearest(p.x, p.y, 17.0)
		if h < 0:
			return false
		dir = ((horde.GetPos(h) as Vector2) - p).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2(0, -1)
	var n: int = c.count
	var gp: Dictionary = g.p
	set_spec(c, s)
	horde.SetProjExtra(c.returns, c.ricochet)
	if c.nova:
		for k in range(n):
			var dn := dir.rotated(TAU * k / n)
			horde.FireProjectile(p.x + dn.x * 0.6, p.y + dn.y * 0.6, dn.x, dn.y, float(gp.speed) * c.pspeed, gp.life, gp.radius, c.pierce, c.chain, c.fork, float(gp.get("explode", 0.0)) * c.area, 0)
		return true
	if c.parallel:
		var side := dir.orthogonal()
		for k in range(n):
			var o: Vector2 = p + side * (k - (n - 1) * 0.5) * 0.7
			horde.FireProjectile(o.x + dir.x * 0.6, o.y + dir.y * 0.6, dir.x, dir.y, float(gp.speed) * c.pspeed, gp.life, gp.radius, c.pierce, c.chain, c.fork, float(gp.get("explode", 0.0)) * c.area, 0)
		return true
	var shards := 2 if s.evolved == "shard_storm" else 0
	var fork: int = c.fork + (1 if s.evolved == "shard_storm" else 0)
	var explode: float = float(gp.get("explode", 0.0)) * c.area
	if s.evolved == "blade_storm":
		n *= 2
		for k in range(n):
			var d := dir.rotated(TAU * k / n)
			horde.FireProjectile(p.x + d.x * 0.6, p.y + d.y * 0.6, d.x, d.y, float(gp.speed) * c.pspeed, float(gp.life) * 1.3, gp.radius, c.pierce, c.chain, fork, explode, 0)
		return true
	var spread := deg_to_rad(float(gp.get("spread", 9.0)))
	if n > 1:
		spread = minf(spread, deg_to_rad(100.0) / (n - 1))
	for k in range(n):
		var d2 := dir.rotated((k - (n - 1) * 0.5) * spread)
		horde.FireProjectile(p.x + d2.x * 0.6, p.y + d2.y * 0.6, d2.x, d2.y, float(gp.speed) * c.pspeed, gp.life, gp.radius, c.pierce, c.chain, fork, explode, shards)
	return true

func _cast_meteors(s: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var n: int = c.count + 2
	var r: float = 2.9 * c.area
	var any := false
	for k in range(n):
		var h: int = horde.RandomInRange(p.x, p.y, 17.0)
		if h < 0:
			break
		any = true
		var tp: Vector2 = horde.GetPos(h)
		run.fx.ring(tp.x, tp.y, r, Color(1.0, 0.6, 0.15), 0.5, 0.16)
		horde.GrassFlatten(tp.x, tp.y, r, 0.8)
		later(0.5, _meteor_land.bind(s, c, tp, r))
	return any

func _meteor_land(s: Dictionary, c: Dictionary, tp: Vector2, r: float) -> void:
	area_hit(s, c, tp.x, tp.y, r, 1.6)
	run.fx.ring(tp.x, tp.y, r, color_of(c), 0.35, 0.3)
	run.vfx.flip("eruption", tp.x, tp.y, r * 2.4, r * 1.1)
	run.vfx.flip("blast", tp.x, tp.y, r * 1.6, 0.9)
	run.vfx.explosion("ground", tp.x, tp.y, r / 4.0)
	_add_zone(s, c, tp, r * 0.9, 3.0 * c.dur, 0.5, 0.3)

func _cast_chain(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var gp: Dictionary = g.p
	var jump: float = float(gp.jump) * (1.6 if s.evolved == "living_storm" else 1.0)
	var any := false
	for k in range(c.count):
		var h: int = horde.Densest(p.x, p.y, gp.range) if k == 0 else horde.RandomInRange(p.x, p.y, gp.range)
		if h < 0:
			break
		any = true
		_chain_from(s, c, h, jump, p)
	if any and s.evolved == "living_storm":
		for r in range(3):
			later(0.35 * (r + 1), _storm_repeat.bind(s, c, jump))
	return any

func _chain_from(s: Dictionary, c: Dictionary, h: int, jump: float, origin: Vector2) -> void:
	set_spec(c, s)
	var pts: PackedFloat32Array = horde.ChainHit(h, jump, c.chain)
	var line := PackedVector2Array([origin])
	for i in range(0, pts.size(), 2):
		line.append(Vector2(pts[i], pts[i + 1]))
	run.fx.lightning(line, color_of(c))
	if pts.size() >= 2:
		run.vfx.strike(pts[0], pts[1], STRIKE_STYLE[c.dtype], 1.4)
		run.vfx.scene("zap", Vector3(pts[0], 1.0, pts[1]))

func _storm_repeat(s: Dictionary, c: Dictionary, jump: float) -> void:
	var p: Vector2 = run.player.pos
	var h: int = horde.RandomInRange(p.x, p.y, 16.0)
	if h >= 0:
		var tp: Vector2 = horde.GetPos(h)
		_chain_from(s, c, h, jump, tp + Vector2(0.2, -5.0))

func _cast_melee(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var gp: Dictionary = g.p
	var r: float = float(gp.range) * c.area
	var h: int = horde.Nearest(p.x, p.y, r + 2.5)
	if h < 0:
		return false
	var dir: Vector2 = ((horde.GetPos(h) as Vector2) - p).normalized()
	if s.evolved == "eternal_quake":
		for w in range(3):
			later(0.28 * w, _quake_wave.bind(s, c, r * (1.0 + 0.3 * w), w == 2))
		return true
	melee_strike(s, c, p, dir, r, float(gp.arc))
	run.vfx.flip("slash_hit", p.x + dir.x * r * 0.6, p.y + dir.y * r * 0.6, r * 0.9, 1.1)
	run.vfx.scene("slam", Vector3(p.x + dir.x * r * 0.5, 0.05, p.y + dir.y * r * 0.5), {"scale": clampf(r * 0.3, 0.8, 2.2)})
	return true

func _quake_wave(s: Dictionary, c: Dictionary, r: float, last: bool) -> void:
	var p: Vector2 = run.player.pos
	set_spec(c, s)
	horde.HitCircle(p.x, p.y, r)
	run.fx.ring(p.x, p.y, r, color_of(c), 0.3, 0.3)
	run.vfx.magic(MAGIC_ELEMENT[c.dtype] + "_ripple", p.x, p.y, r, true, 0.3)
	if last:
		run.vfx.explosion("ground", p.x, p.y, r / 6.0)
		_add_zone(s, c, p, r * 0.8, 4.0 * c.dur, 0.5, 0.25)

func _cast_zone(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var gp: Dictionary = g.p
	var any := false
	for k in range(c.count):
		var h: int = horde.Densest(p.x, p.y, gp.range) if k == 0 else horde.RandomInRange(p.x, p.y, gp.range)
		if h < 0:
			break
		any = true
		_add_zone(s, c, horde.GetPos(h), float(gp.radius) * c.area, float(gp.duration) * c.dur, gp.tick, 1.0)
	return any

func _cast_nova(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var r: float = float(g.p.radius) * c.area
	if horde.Nearest(p.x, p.y, r + 1.5) < 0:
		return false
	area_hit(s, c, p.x, p.y, r)
	run.fx.ring(p.x, p.y, r, color_of(c), 0.35, 0.25)
	run.vfx.magic(MAGIC_ELEMENT[c.dtype] + "_ripple", p.x, p.y, r, true, 0.35)
	if c.dtype == 2:
		run.vfx.scene("ice_shards", Vector3(p.x, 0.4, p.y), {"scale": clampf(r * 0.35, 0.8, 2.5)})
	return true

func _cast_trap(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	if horde.AliveCount() == 0:
		return false
	var gp: Dictionary = g.p
	for k in range(c.count):
		var pt: Vector2 = run.arena.random_point_near(p, 1.5, gp.throw, 6)
		if is_nan(pt.x):
			continue
		if traps.size() >= MAX_TRAPS:
			run.fx.free_zone(traps[0].zone)
			run.vfx.stop_magic(traps[0].magic)
			traps.remove_at(0)
		var tm: Node3D = run.vfx.magic("blood_circle", pt.x, pt.y, 0.75) if traps.size() < 14 else null
		traps.append({"x": pt.x, "z": pt.y, "arm": 0.4, "t": float(gp.duration) * c.dur, "r": float(gp.radius) * c.area,
			"c": c, "s": s, "magic": tm, "zone": 0 if tm != null else run.fx.zone(pt.x, pt.y, 0.55, Color(0.85, 0.85, 0.9), 0.55)})
	return true

func _cast_totem(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2, is_echo: bool) -> bool:
	if is_echo:
		return false
	var mine := 0
	for t in totems:
		if t.s == s:
			mine += 1
	while mine >= c.count:
		for i in range(totems.size()):
			if totems[i].s == s:
				(totems[i].node as Node).queue_free()
				run.vfx.stop_magic(totems[i].magic)
				totems.remove_at(i)
				break
		mine -= 1
	var at: Vector2 = p + run.player.facing * 1.6
	if run.arena.is_blocked(at.x, at.y):
		at = p
	var node: Node3D = Visuals.weapon_node("staff_orb", 2.6)
	if node != null:
		node.rotation.z = PI * 0.5      # cajado fincado no chão, orbe para cima
		node.position = Vector3(at.x, 1.3, at.y)
	else:
		var mi_t := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.2
		cyl.bottom_radius = 0.38
		cyl.height = 2.2
		mi_t.mesh = cyl
		var m := StandardMaterial3D.new()
		m.albedo_color = color_of(c)
		mi_t.material_override = m
		node = mi_t
		node.position = Vector3(at.x, 1.1, at.y)
	add_child(node)
	totems.append({"x": at.x, "z": at.y, "t": float(g.p.duration) * c.dur, "rate": 0.2, "c": c, "s": s, "node": node,
		"magic": run.vfx.magic(MAGIC_ELEMENT[c.dtype] + "_circle", at.x, at.y, 1.3)})
	return true

## Ciclone: tornado que persegue o aglomerado mais próximo, com dano contínuo e arrasto.
func _cast_cyclone(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	if horde.Nearest(p.x, p.y, float(g.p.range)) < 0:
		return false
	var gp: Dictionary = g.p
	for k in range(c.count):
		if cyclones.size() >= 8:
			_free_cyclone(0)
		var r: float = float(gp.radius) * c.area
		var start := p + Vector2.from_angle(randf() * TAU) * 1.2
		var node: Node3D = run.vfx.make_tornado(TORNADO_VARIANT[c.dtype])
		var zone := 0
		if node != null:
			node.position = Vector3(start.x, 0.0, start.y)
			node.scale = Vector3.ONE * r
			add_child(node)
		else:
			zone = run.fx.zone(start.x, start.y, r, color_of(c), 0.25)
		cyclones.append({"pos": start, "t": float(gp.duration) * c.dur, "acc": 0.0, "rt": 0.0, "goal": start, "r": r, "c": c, "s": s,
			"node": node, "zone": zone})
	return true

func _free_cyclone(i: int) -> void:
	var cy: Dictionary = cyclones[i]
	if cy.node != null:
		(cy.node as Node).queue_free()
	run.fx.free_zone(cy.zone)
	cyclones.remove_at(i)

func _tick_cyclones(dt: float) -> void:
	for i in range(cyclones.size() - 1, -1, -1):
		var cy: Dictionary = cyclones[i]
		var gp: Dictionary = DB.GEMS[cy.s.gem].p
		cy.t -= dt
		cy.rt -= dt
		var pos: Vector2 = cy.pos
		if cy.rt <= 0.0:
			cy.rt = 0.5
			var h: int = horde.Densest(pos.x, pos.y, 12.0)
			if h < 0:
				h = horde.Nearest(pos.x, pos.y, 20.0)
			cy.goal = horde.GetPos(h) if h >= 0 else pos
		var to: Vector2 = (cy.goal as Vector2) - pos
		if to.length() > 0.3:
			pos += to.normalized() * float(gp.speed) * dt
		cy.pos = pos
		if cy.node != null:
			(cy.node as Node3D).position = Vector3(pos.x, 0.0, pos.y)
		else:
			run.fx.move_zone(cy.zone, pos.x, pos.y)
		cy.acc += dt
		horde.GrassSwirl(pos.x, pos.y, float(cy.r) * 1.5, 1.0)
		if cy.acc >= float(gp.tick):
			cy.acc = 0.0
			set_spec(cy.c, cy.s)
			horde.HitCircle(pos.x, pos.y, cy.r)
		if cy.t <= 0.0:
			_free_cyclone(i)

func _cast_mark(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var gp: Dictionary = g.p
	var any := false
	for k in range(c.count):
		var h: int = horde.Strongest(p.x, p.y, gp.range, true)
		if h < 0:
			break
		any = true
		horde.Mark(h, c.power, float(gp.duration) * c.dur)
		var tp: Vector2 = horde.GetPos(h)
		run.fx.ring(tp.x, tp.y, 1.6, DB.DMG_COLORS.chaos, 0.4, 0.3)
		run.vfx.magic("shadow_circle", tp.x, tp.y, 1.6, true, 1.0)
	return any

# ------------------------------------------------------------------ contínuos
func _tick_orbital(s: Dictionary, g: Dictionary, dt: float, p: Vector2) -> void:
	var c: Dictionary = s.c
	if c.is_empty():
		return
	var gp: Dictionary = g.p
	var n: int = c.count
	var nodes: Array = s.nodes
	while nodes.size() < n:
		var blade: Node3D = Visuals.weapon_node("sword", 1.0)
		if blade == null:
			var mi := MeshInstance3D.new()
			mi.mesh = blade_mesh
			mi.material_override = white_mat
			blade = mi
		add_child(blade)
		run.vfx.add_trail(blade, Vector3(0.15, 0, 0), Vector3(0.5, 0, 0))
		nodes.append(blade)
	while nodes.size() > n:
		(nodes.pop_back() as Node).queue_free()
	s.angle = float(s.angle) + float(gp.rps) * TAU * dt / maxf(0.5, c.cdscale)
	var orbit := _orbit_radius(s, gp, c)
	var br: float = float(gp.radius) * c.area * (1.7 if s.evolved == "orbital_reaper" else 1.0)
	for k in range(n):
		var a: float = float(s.angle) + TAU * k / n
		var mi2: Node3D = nodes[k]
		mi2.position = Vector3(p.x + cos(a) * orbit, 1.0, p.y + sin(a) * orbit)
		mi2.rotation.y = -a      # lâmina radial: a ponta varre o círculo
		mi2.scale = Vector3.ONE * br * 2.0

func _orbit_radius(s: Dictionary, gp: Dictionary, c: Dictionary) -> float:
	if s.evolved == "orbital_reaper":
		return lerpf(2.4, 6.4, 0.5 + 0.5 * sin(run.time * 1.7))
	return float(gp.orbit) * (1.0 + (c.area - 1.0) * 0.6)

func _hit_orbital(s: Dictionary, g: Dictionary, c: Dictionary) -> bool:
	var p: Vector2 = run.player.pos
	var gp: Dictionary = g.p
	var orbit := _orbit_radius(s, gp, c)
	var br: float = float(gp.radius) * c.area * (1.7 if s.evolved == "orbital_reaper" else 1.0)
	set_spec(c, s)
	for k in range(c.count):
		var a: float = float(s.angle) + TAU * k / c.count
		if horde.HitCircle(p.x + cos(a) * orbit, p.y + sin(a) * orbit, br) > 0:
			# faíscas onde a lâmina corta (só quando acerta alguém)
			on_proj_hit(s.idx, p.x + cos(a) * orbit, p.y + sin(a) * orbit, 0, a)
	return true

func _tick_aura(s: Dictionary, g: Dictionary, p: Vector2) -> void:
	var c: Dictionary = s.c
	var r: float = float(g.p.radius) * (c.area if not c.is_empty() else 1.0)
	if s.get("magic") == null and int(s.zone) == 0:
		var el: String = MAGIC_ELEMENT[c.dtype] if not c.is_empty() else "fire"
		s["magic"] = run.vfx.magic(el + "_circle", p.x, p.y, r, false, 1.0, true)
		if s.magic == null:
			s.zone = run.fx.zone(p.x, p.y, r, DB.DMG_COLORS[g.dtype], 0.12)
	if s.get("magic") != null:
		run.vfx.move_magic(s.magic, p.x, p.y, r)
	else:
		run.fx.move_zone(s.zone, p.x, p.y, r)

func _has_minions() -> bool:
	for s in slots:
		if not (s.minions as Array).is_empty():
			return true
	return false

func _tick_minions(s: Dictionary, g: Dictionary, dt: float, p: Vector2) -> void:
	var c: Dictionary = s.c
	if c.is_empty():
		return
	var gp: Dictionary = g.p
	var want: int = mini(MAX_MINIONS, c.count)
	var ms: Array = s.minions
	# visual por gema (Arqueiros/Magos Esqueleto e Espectros usam modelos gerados, já com as cores do jogador)
	var model: String = gp.get("model", "skeleton_guard_light")
	while ms.size() < want:
		var act := Visuals.make_actor(model, float(gp.get("height", 1.35)))
		var node: Node3D = act
		if act.ok:
			if not gp.has("model"):
				act.set_overlay(Color(0.3, 0.75, 1.0, 0.35))   # lacaios do jogador: azulados
			if str(gp.get("weapon", "sword_small")) != "":
				act.attach_weapon(str(gp.get("weapon", "sword_small")), str(gp.get("weapon_bone", "DEF_hand_R")))
		else:
			var mi_f := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.22
			cyl.bottom_radius = 0.3
			cyl.height = 1.3
			mi_f.mesh = cyl
			mi_f.position.y = 0.65
			node.add_child(mi_f)
		add_child(node)
		var off := Vector2(randf_range(-2, 2), randf_range(-2, 2))
		ms.append({"pos": p + off, "h": -1, "rt": randf() * 0.4, "atk": 0.0, "node": node, "off": off, "act": act})
	while ms.size() > want:
		(ms.pop_back().node as Node).queue_free()
	var bone: bool = run.sb.has_flag("asc_bone_legion") or c.get("instability", false)
	var big: float = 1.6 if s.evolved == "bone_legion_evo" else (1.25 if c.get("minion_power", false) else 1.0)
	if bone:
		s.boom_t = float(s.boom_t) - dt
	for m2 in ms:
		m2.rt -= dt
		m2.atk -= dt
		var mp: Vector2 = m2.pos
		if m2.rt <= 0.0:
			m2.rt = 0.4
			m2.h = horde.Nearest(mp.x, mp.y, 10.0)
		var goal: Vector2 = p + m2.off
		var engaged := false
		if int(m2.h) >= 0 and horde.IsAlive(m2.h):
			goal = horde.GetPos(m2.h)
			engaged = true
		if mp.distance_to(p) > 17.0:
			mp = p + m2.off
		var to := goal - mp
		var dist := to.length()
		var ranged: bool = gp.has("shoot_range")
		var reach: float = float(gp.get("shoot_range", float(gp.radius) * 0.8))
		var act2: Visuals.Actor = m2.act
		if dist > 0.05:
			act2.face(to, dt * 12.0)
		if dist > (reach if engaged else 0.5):
			mp += to / dist * float(gp.speed) * dt
			act2.play("run_a", 1.4)
		elif engaged:
			if m2.atk <= 0.0:
				m2.atk = c.cd
				if ranged:
					# lacaio à distância: dispara no alvo (suportes de projétil valem: perfurar, corrente, bifurcar…)
					var d := to / maxf(dist, 0.001)
					set_spec(c, s)
					horde.SetProjExtra(c.returns, c.ricochet)
					horde.FireProjectile(mp.x + d.x * 0.5, mp.y + d.y * 0.5, d.x, d.y, float(gp.pspeed) * float(c.pspeed), float(gp.plife),
						float(gp.pradius), int(c.pierce), int(c.chain), int(c.fork), float(gp.get("explode", 0.0)) * float(c.area), 0)
					# disparo do lacaio: clarão na mão (magos: faísca azul; arqueiros: estalo do arco)
					if int(c.dtype) == 3:
						run.vfx.flip("fire_glow", mp.x + d.x * 0.6, mp.y + d.y * 0.6, 1.1, 1.3, Color(0.55, 0.8, 1.0), 1.6)
					else:
						run.vfx.flip("slash_sparks", mp.x + d.x * 0.6, mp.y + d.y * 0.6, 0.8, 1.2, Color(1.0, 0.92, 0.8), 1.6)
				else:
					var cm: Dictionary = c
					if gp.has("drain"):
						cm = c.duplicate()
						cm.leech = float(c.leech) + float(gp.drain) * 0.01   # Espectros: drenam vida
					set_spec(cm, s)
					horde.HitCircle(mp.x, mp.y, gp.radius)
					# golpe do lacaio: Espectros drenam (impacto roxo), guerreiros cortam
					var hp2: Vector2 = mp + to.normalized() * minf(dist, float(gp.radius) * 0.7)
					if gp.has("drain"):
						run.vfx.flip("purple_impact", hp2.x, hp2.y, 1.6, 1.0, Color(0.85, 0.7, 1.0), 1.3)
					else:
						run.vfx.flip("slash_hit", hp2.x, hp2.y, 1.5, 1.0)
			act2.play(str(gp.get("anim_atk", "melee_onehand_slice_a")), 1.2 / maxf(0.3, c.cd))
		else:
			act2.play("idle_a")
		if bone and float(s.boom_t) <= 0.0:
			set_spec(c, s, 3.0)
			horde.HitCircle(mp.x, mp.y, 3.0)
			run.fx.ring(mp.x, mp.y, 3.0, Color(0.9, 0.88, 0.78), 0.3, 0.25)
			run.vfx.flip("purple_impact", mp.x, mp.y, 4.5, 1.0)
		m2.pos = mp
		(m2.node as Node3D).position = Vector3(mp.x, 0.0, mp.y)
		(m2.node as Node3D).scale = Vector3.ONE * big
	if bone and float(s.boom_t) <= 0.0:
		s.boom_t = 4.0 if s.evolved == "bone_legion_evo" else 5.0

func _add_zone(s: Dictionary, c: Dictionary, at: Vector2, r: float, dur: float, tick_t: float, mult: float, preset: String = "") -> void:
	if zones.size() >= 24:
		run.fx.free_zone(zones[0].zone)
		run.vfx.stop_magic(zones[0].magic)
		zones.remove_at(0)
	var zm: Node3D = run.vfx.magic(preset if preset != "" else MAGIC_ELEMENT[c.dtype] + "_circle", at.x, at.y, r, false, 1.0, zones.size() < 6)
	zones.append({"x": at.x, "z": at.y, "r": r, "t": dur, "tick": tick_t, "acc": 0.0, "c": c, "s": s, "mult": mult, "magic": zm,
		"zone": run.fx.zone(at.x, at.y, r, color_of(c), 0.08 if zm != null else 0.2)})

func _tick_zones(dt: float) -> void:
	for i in range(zones.size() - 1, -1, -1):
		var z: Dictionary = zones[i]
		z.t -= dt
		z.acc += dt
		if z.acc >= z.tick:
			z.acc = 0.0
			set_spec(z.c, z.s, z.mult)
			horde.HitCircle(z.x, z.z, z.r)
		if z.t <= 0.0:
			run.fx.free_zone(z.zone)
			run.vfx.stop_magic(z.magic)
			zones.remove_at(i)

func _tick_traps(dt: float) -> void:
	for i in range(traps.size() - 1, -1, -1):
		var t: Dictionary = traps[i]
		t.t -= dt
		t.arm -= dt
		var fire: bool = t.arm <= 0.0 and int(horde.FirstInCircle(t.x, t.z, 0.9)) >= 0
		if fire:
			set_spec(t.c, t.s)
			horde.HitCircle(t.x, t.z, t.r)
			run.fx.ring(t.x, t.z, t.r, color_of(t.c), 0.3, 0.3)
			run.vfx.flip("slash_hit", t.x, t.z, t.r * 1.5, 0.9)
			run.vfx.flip("slash_sparks", t.x, t.z, t.r * 1.8, 0.9)
		if fire or t.t <= 0.0:
			run.fx.free_zone(t.zone)
			run.vfx.stop_magic(t.magic, 0.15)
			traps.remove_at(i)

func _tick_totems(dt: float) -> void:
	for i in range(totems.size() - 1, -1, -1):
		var t: Dictionary = totems[i]
		t.t -= dt
		t.rate -= dt
		if t.rate <= 0.0:
			var gp: Dictionary = DB.GEMS[t.s.gem].p
			var c: Dictionary = t.c
			t.rate = float(gp.rate) * c.cdscale
			var h: int = horde.Nearest(t.x, t.z, gp.range)
			if h >= 0:
				var d: Vector2 = ((horde.GetPos(h) as Vector2) - Vector2(t.x, t.z)).normalized()
				set_spec(c, t.s)
				var n: int = 1 + int(run.sb.f("proj_count"))
				for sup in all_supports(t.s):
					if sup == "multi":
						n += 2
				for k in range(n):
					var dd := d.rotated((k - (n - 1) * 0.5) * 0.16)
					horde.FireProjectile(t.x, t.z, dd.x, dd.y, float(gp.speed) * c.pspeed, 1.1, 0.3, c.pierce, c.chain, c.fork, 0.0, 0)
				# boca de fogo do totem
				run.vfx.flip("fire_glow", t.x + d.x * 0.5, t.z + d.y * 0.5, 1.3, 1.6, Color.WHITE, 1.5)
		if t.t <= 0.0:
			(t.node as Node).queue_free()
			run.vfx.stop_magic(t.magic)
			totems.remove_at(i)

# ------------------------------------------------------------------ descrição (HUD/pausa)
func describe(s: Dictionary) -> String:
	var c := calc(s)
	var sup_names: Array = []
	for sid in s.supports:
		sup_names.append(DB.SUPPORTS[sid].name)
	for sid in s.absorbed:
		sup_names.append("★" + DB.SUPPORTS[sid].name)
	return "%s  Nv %d  ·  %s %d  ·  ciclo %.2fs  ·  crít %d%%\n   suportes: %s  (sockets livres: %d)" % [
		skill_name(s), int(s.level), DB.DMG_NAMES[DB.DMG_TYPES[c.dtype]], int(round(c.dmg)), c.cd, int(round(c.crit * 100.0)),
		(", ".join(sup_names) if sup_names.size() > 0 else "—"), free_sockets(s)]
