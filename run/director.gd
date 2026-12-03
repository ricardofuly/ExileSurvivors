extends RefCounted
## Diretor de Ondas (GDD §11.3): orçamento de ameaça gasto em arquétipos + Eventos a cada ~90 s,
## Raros com afixos, linha do tempo da run (GDD §4.1) e o Chefe com fases e ataques telegrafados.

const F_PROTECTED := 4096
const F_ELITE := 8192
const EVENTS := ["cerco", "estouro", "dardos", "emboscada", "pacto", "mare"]
const EVENT_NAMES := {"cerco": "CERCO", "estouro": "ESTOURO", "dardos": "CHUVA DE DARDOS", "emboscada": "EMBOSCADA", "pacto": "PACTO", "mare": "MARÉ"}

var run
var horde
var tick_acc := 0.0
var budget := 0.0
var next_event := 90.0
var last_event := ""
var next_rare := 180.0
var elites: Array = []
var boss := {}
var boss_spawned := false
## Chefe final (Meta.pinnacle_config): chega aos 3:00, vida ×2,5 e usa os ataques de todos os chefes.
var pinnacle := false
const SHRINE_TIMES := [70.0, 230.0, 400.0]
const CACHE_TIMES := [150.0, 450.0]
var map_content_done := {}
## Ataques próprios de cada chefe de bioma (somados ao golpe e à invocação genéricos).
const BOSS_KITS := {
	"ruinas": ["colunas", "onda"],
	"pantano": ["lodo", "ninhada"],
	"catacumbas": ["espiral", "selo"],
	"deserto": ["investida_tripla", "brasas"],
	"abismo": ["salto_sombrio", "fendas"],
}
var altar_done := false
var altar2_done := false
var warned := false
var siege_done := false
var dusk := false
var tide := {}
var pending: Array = []
var hp_mul := 1.0
var dmg_mul := 1.0
var spd_mul := 1.0
var patch_t := 6.0
var radius_target := 9999.0

func _init(run_ref) -> void:
	run = run_ref
	horde = run.horde

func later(t: float, fn: Callable) -> void:
	pending.append({"t": t, "fn": fn})

# ------------------------------------------------------------------ escala
func update_scaling() -> void:
	var t_min: float = run.time / 60.0
	var curse: float = run.curse
	var fx: Dictionary = run.effects
	var prolong: float = 1.0 + 0.10 * run.prolong_minutes()
	hp_mul = DB.enemy_life_scale(t_min, run.tier) * (1.0 + 0.12 * curse) * (1.0 + float(fx.get("enemy_life", 0.0))) * prolong
	dmg_mul = DB.enemy_dmg_scale(t_min, run.tier) * (1.0 + 0.08 * curse) * (1.0 + float(fx.get("enemy_dmg", 0.0))) * prolong
	spd_mul = (1.0 + 0.06 * curse) * (1.0 + float(fx.get("enemy_speed", 0.0))) * (1.0 + 0.03 * run.prolong_minutes())
	if run.altar_specials.has("frozen_time"):
		spd_mul *= 1.1
	horde.SetSpawnScaling(hp_mul, dmg_mul)
	horde.SetEnemySpeedMul(spd_mul)

## Hora do altar e do chefe nesta run (cfg altar_at / boss_at: testes e tutorial).
func altar_time() -> float:
	return float(run.cfg.get("altar_at", 300.0))

func boss_time() -> float:
	return float(run.cfg.get("boss_at", 180.0 if pinnacle else 600.0))

func next_label() -> String:
	var t: float = run.time
	var at := altar_time()
	if not altar_done and t < at:
		return "Altar em %s" % UIKit.fmt_time(at - t)
	if not boss_spawned:
		return "Chefe em %s" % UIKit.fmt_time(maxf(0.0, boss_time() - t))
	if not boss.is_empty() and not dusk:
		return "Anoitecer em %s" % UIKit.fmt_time(maxf(0.0, 720.0 - t))
	if dusk:
		return "ANOITECER"
	return "Maldição +%d%%" % int(round(run.prolong_minutes() * 10.0))

# ------------------------------------------------------------------ spawn
func spawn_pack(type_id: String, at: Vector2, n: int, flags: int = 0, spread: float = 2.6) -> void:
	var def: Dictionary = DB.ENEMIES[type_id]
	for i in range(n):
		if horde.AliveCount() >= run.max_alive:
			return
		var p := at + Vector2(run.rng.randf_range(-spread, spread), run.rng.randf_range(-spread, spread))
		if run.arena.is_blocked(p.x, p.y):
			continue
		horde.Spawn(def.idx, p.x, p.y, hp_mul, dmg_mul, run.rng.randf_range(0.92, 1.08), flags, 1.0)

func _pick_archetype(t: float) -> String:
	var fx: Dictionary = run.effects
	var w := {"swarm": 100.0}
	if t > 45.0:
		w["brute"] = 6.0 + t / 60.0
	if t > 90.0:
		w["shooter"] = 7.0 * (4.0 if fx.has("more_shooters") else 1.0)
	if t > 135.0:
		w["exploder"] = 7.0 * (4.0 if fx.has("more_exploders") else 1.0)
	if t > 210.0:
		w["shaman"] = 3.0
	if t > 300.0:
		w["summoner"] = 2.5
	var total := 0.0
	for k in w:
		total += float(w[k])
	var r: float = run.rng.randf() * total
	for k in w:
		r -= float(w[k])
		if r <= 0.0:
			return k
	return "swarm"

func _spawn_wave() -> void:
	var t: float = run.time
	var target: float = DB.alive_target(t) * run.horde_scale * (1.0 + float(run.key_stats.pack))
	target = minf(target, run.max_alive)
	# orçamento de ameaça por segundo (GDD §11.3): ~5/s no início até ~38/s aos 10:00.
	# Calibrado para ~8–10 mil inimigos por run T1 (GDD §13.1), não importa o quão rápido o jogador mate.
	var rate: float = (5.0 + 33.0 * clampf(t / 600.0, 0.0, 1.6)) * run.horde_scale * (1.0 + float(run.key_stats.pack)) * (1.0 + 0.1 * run.prolong_minutes())
	budget = minf(budget + rate * 0.25, 160.0)
	var deficit: float = target - horde.AliveCount()
	if deficit <= 0.0:
		return
	var guard := 0
	while budget >= 1.0 and guard < 30:
		guard += 1
		var arch := _pick_archetype(t)
		var n := 1
		match arch:
			"swarm":
				n = run.rng.randi_range(6, 12)
			"brute":
				n = run.rng.randi_range(1, 2 + int(t / 300.0))
			"shooter":
				n = run.rng.randi_range(2, 4)
			"exploder":
				n = run.rng.randi_range(3, 5)
		var at: Vector2 = run.arena.random_point_near(run.player.pos, 25.0, 32.0)
		if is_nan(at.x):
			continue
		spawn_pack(arch, at, n)
		budget -= float(DB.ENEMIES[arch].cost) * n

func spawn_rare(at: Vector2, escort: int = 8) -> int:
	var t_min: float = run.time / 60.0
	var n_aff := 1
	if t_min >= 8.0:
		n_aff = run.rng.randi_range(2, 3)
	elif t_min >= 5.0:
		n_aff = run.rng.randi_range(1, 2)
	n_aff = mini(4, n_aff + int(run.effects.get("rare_affix_plus", 0)))
	var pool: Array = DB.RARE_AFFIXES.keys()
	pool.shuffle()
	var affs: Array = pool.slice(0, n_aff)
	var bits := 0
	var names: Array = []
	for a in affs:
		bits |= int(DB.RARE_AFFIXES[a].bit)
		names.append(DB.RARE_AFFIXES[a].name)
	var spd := 1.4 if affs.has("veloz") else 1.0
	var h: int = horde.Spawn(DB.ENEMIES.rare.idx, at.x, at.y, hp_mul, dmg_mul, spd, bits | F_ELITE, 1.0 + 0.08 * n_aff)
	if h < 0:
		return -1
	var label := Label3D.new()
	label.text = "\n".join(names)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.011
	label.font_size = 44
	label.outline_size = 10
	label.modulate = Color(1.0, 0.85, 0.3)
	run.add_child(label)
	var aura := 0
	if affs.has("aura_lenta"):
		aura = run.fx.zone(at.x, at.y, 5.5, Color(0.4, 0.6, 1.0), 0.1)
	elites.append({"h": h, "affs": affs, "label": label, "aura": aura, "t_sum": 5.0, "t_tp": 6.0, "t_trail": 0.6, "t_storm": 3.5})
	if escort > 0:
		spawn_pack("swarm", at, escort)
	return h

# ------------------------------------------------------------------ eventos
func _start_event(id: String) -> void:
	last_event = id
	Sound.sfx("event")
	var p: Vector2 = run.player.pos
	var t_min: float = run.time / 60.0
	run.banner(EVENT_NAMES[id], Color(1.0, 0.5, 0.3))
	match id:
		"cerco":
			var n := int(36 + t_min * 9.0)
			for i in range(n):
				var a := TAU * i / n
				var at := p + Vector2(cos(a), sin(a)) * 16.0
				if not run.arena.is_blocked(at.x, at.y) and at.length() < run.arena.radius - 1.0:
					var arch := "brute" if i % 9 == 0 else ("shooter" if (t_min >= 6.0 and i % 5 == 0) else "swarm")
					spawn_pack(arch, at, 1, 0, 0.2)
		"estouro":
			var dir := Vector2.from_angle(run.rng.randf() * TAU)
			var a2 := p - dir * 26.0
			var b2 := p + dir * 26.0
			run.fx.telegraph_line(a2, b2, 6.0, 1.6)
			run.vfx.gust(p.x, p.y, dir, "sand", 6.0, 2.4)
			later(1.6, _stampede.bind(a2, dir))
		"dardos":
			var n2 := int(12 + t_min * 2.0)
			for i in range(n2):
				var a3: float = TAU * i / n2 + run.rng.randf() * 0.2
				var at2: Vector2 = p + Vector2(cos(a3), sin(a3)) * run.rng.randf_range(12.0, 15.0)
				if not run.arena.is_blocked(at2.x, at2.y):
					spawn_pack("shooter", at2, 1, 0, 0.2)
		"emboscada":
			later(1.3, _ambush)
		"pacto":
			var at3: Vector2 = run.arena.random_point_near(p, 9.0, 13.0)
			if is_nan(at3.x):
				at3 = p + Vector2(8, 0)
			horde.Spawn(DB.ENEMIES.totem.idx, at3.x, at3.y, hp_mul, 1.0, 1.0, F_ELITE, 1.0)
			spawn_pack("swarm", at3, 24, F_PROTECTED, 4.0)
			spawn_rare(at3 + Vector2(1.5, 1.5), 0)
			if elites.size() > 0:
				horde.SetFlag(elites[elites.size() - 1].h, F_PROTECTED, true)
			run.toast("Destrua o Totem para quebrar a proteção!", Color(0.3, 0.9, 0.85))
		"mare":
			tide = {"t": 12.0, "acc": 0.0, "ang": run.rng.randf() * TAU}

func _stampede(start: Vector2, dir: Vector2) -> void:
	var side := Vector2(-dir.y, dir.x)
	var n := int(22 + run.time / 60.0 * 2.0)
	for i in range(n):
		var at: Vector2 = start + side * run.rng.randf_range(-2.6, 2.6) - dir * (i * 0.9)
		horde.SpawnRunner(DB.ENEMIES.runner.idx, at.x, at.y, dir.x, dir.y, hp_mul, dmg_mul, 9.0)

func _ambush() -> void:
	var p: Vector2 = run.player.pos
	var back: Vector2 = -run.player.facing
	var at := p + back * 9.0
	if run.arena.is_blocked(at.x, at.y):
		at = run.arena.random_point_near(p, 8.0, 10.0)
		if is_nan(at.x):
			return
	spawn_pack("swarm", at, int(26 + run.time / 60.0 * 3.0), 0, 3.5)
	spawn_pack("exploder", at, 3)

# ------------------------------------------------------------------ chefe
func spawn_boss() -> void:
	boss_spawned = true
	var at: Vector2 = run.arena.random_point_near(run.player.pos, 15.0, 18.0)
	if is_nan(at.x):
		at = run.player.pos + Vector2(0, -14)
	var h: int = horde.Spawn(DB.ENEMIES.boss.idx, at.x, at.y, hp_mul * (2.5 if pinnacle else 1.0), dmg_mul, 1.0, F_ELITE, 1.0)
	var bname: String = "O Trono Cinzento" if pinnacle else str(run.biome.boss)
	boss = {"h": h, "t": 2.5, "phase": 1, "name": bname, "busy": 0.0, "last": ""}
	# silêncio dramático, rugido e a trilha muda para o padrão do chefe
	Sound.duck(22.0)
	Sound.sfx("boss")
	Sound.set_boss(true)
	run.banner(bname.to_upper(), Color(1.0, 0.25, 0.3), 3.5)
	run.fx.ring(at.x, at.y, 10.0, Color(1.0, 0.2, 0.25), 0.8, 0.3)
	run.vfx.explosion("ground", at.x, at.y, 1.5)
	run.vfx.magic("blood_ripple", at.x, at.y, 9.0, true, 0.8)

func boss_alive() -> bool:
	return not boss.is_empty() and horde.IsAlive(boss.h)

func boss_hp_frac() -> float:
	if not boss_alive():
		return 0.0
	return float(horde.GetHp(boss.h)) / maxf(1.0, float(horde.GetMaxHp(boss.h)))

func _tick_boss(dt: float) -> void:
	if boss.is_empty():
		return
	if not horde.IsAlive(boss.h):
		return
	var bp: Vector2 = horde.GetPos(boss.h)
	var pp: Vector2 = run.player.pos
	# o chefe derruba árvores/pedras em que encosta: não fica preso atrás do cenário (nem dá para
	# matá-lo de longe escondido atrás de um bosque)
	boss.smash_t = float(boss.get("smash_t", 0.0)) - dt
	if boss.smash_t <= 0.0:
		boss.smash_t = 0.2
		smash_props(bp, float(DB.ENEMIES.boss.radius) + 0.9)
	var frac := boss_hp_frac()
	var phase := 1 if frac > 0.6 else (2 if frac > 0.25 else 3)
	if phase != int(boss.phase):
		boss.phase = phase
		run.banner("FASE %d" % phase, Color(1.0, 0.3, 0.3))
		run.fx.ring(bp.x, bp.y, 9.0, Color(1.0, 0.2, 0.2), 0.6, 0.5)
		_boss_phase_fx(bp)
		horde.SetSpeed(boss.h, float(DB.ENEMIES.boss.speed) * (1.0 + 0.15 * (phase - 1)))
	boss.busy = maxf(0.0, float(boss.busy) - dt)
	boss.t = float(boss.t) - dt
	if boss.t > 0.0 or boss.busy > 0.0:
		return
	boss.t = [3.4, 2.7, 2.1][phase - 1]
	var d: float = float(DB.ENEMIES.boss.dmg) * dmg_mul
	# cada chefe tem o seu jogo: 2 ataques próprios (peso dobrado) + golpe e invocação genéricos;
	# o chefe final usa os ataques de todos
	var sigs: Array = []
	if pinnacle:
		for k in BOSS_KITS:
			sigs.append_array(BOSS_KITS[k])
	else:
		sigs = BOSS_KITS.get(str(run.cfg.get("key", {}).get("biome", "ruinas")), [])
	var options: Array = ["slam", "summon"]
	for sg in sigs:
		options.append(sg)
		if not pinnacle:
			options.append(sg)
	if sigs.is_empty():
		options.append_array(["charge", "burst"])
	if phase >= 2:
		options.append("triple")
	if phase >= 3:
		options.append("fire")
	options.erase(boss.last)
	var atk: String = options[run.rng.randi() % options.size()]
	boss.last = atk
	if run.bot and not run.demo:
		print("BOSS_ATK ", atk)
	_boss_cast_fx(atk, bp, pp)
	match atk:
		"slam":
			run.hazards.add_circle(pp.x, pp.y, 4.6, 1.0, d * 1.7, 0)
		"triple":
			for i in range(3):
				later(0.45 * i, _boss_slam_at_player.bind(d * 1.4))
		"charge":
			var dir := (pp - bp).normalized()
			if dir == Vector2.ZERO:
				dir = Vector2(1, 0)
			var end := bp
			for s in range(1, 21):
				var q := bp + dir * float(s)
				if q.length() > run.arena.radius - 2.0:
					break
				end = q
			horde.SetTarget(boss.h, bp.x, bp.y)
			run.hazards.add_line(bp, end, 4.0, 1.1, d * 1.9, 0)
			boss.busy = 1.5
			later(1.1, _boss_dash.bind(end))
		"burst":
			run.fx.telegraph(bp.x, bp.y, 3.2, 0.8, Color(1.0, 0.5, 0.1))
			boss.busy = 0.9
			later(0.8, _boss_burst.bind(16 + 6 * (phase - 1), d * 0.9))
		"summon":
			spawn_pack("swarm", bp, 12, 0, 4.0)
			spawn_pack("brute", bp, 2, 0, 4.0)
			run.fx.ring(bp.x, bp.y, 5.0, Color(0.6, 0.3, 0.8), 0.5)
		"fire":
			for i in range(4):
				var o := pp + Vector2(run.rng.randf_range(-6, 6), run.rng.randf_range(-6, 6))
				run.hazards.add_circle(o.x, o.y, 3.0, 0.9, d * 1.0, 1, 6.0, d * 0.35)
		_:
			_boss_signature(atk, bp, pp, d, phase)

## Quebra árvores/pedras num círculo (chefe andando, investindo ou reaparecendo): some com elas, libera
## a colisão para o jogador e a horda e solta lascas, poeira e um tremor.
func smash_props(at: Vector2, r: float) -> void:
	var gone: Array = run.arena.smash(at, r)
	if gone.is_empty():
		return
	horde.SetBlocked(run.arena.blocked)
	for gp in gone:
		run.vfx.flip("smoke", gp.x, gp.y, 2.6, 1.0, Color(0.6, 0.52, 0.42))
		run.vfx.flip("blast", gp.x, gp.y, 1.8, 1.2, Color(0.85, 0.75, 0.6))
		run.horde.GrassBlast(gp.x, gp.y, 1.6, 0)
	run.add_shake(0.22)
	Sound.sfx("explosion", 0.85)

# ------------------------------------------------------------------ ataques próprios dos chefes
func _boss_signature(atk: String, bp: Vector2, pp: Vector2, d: float, phase: int) -> void:
	match atk:
		"colunas":
			# Guardião: colunas caem em faixas paralelas sobre o jogador; uma faixa fica livre
			var ang: float = run.rng.randf() * PI
			var dir := Vector2(cos(ang), sin(ang))
			var side := Vector2(-dir.y, dir.x)
			var gap: int = run.rng.randi_range(-1, 1)
			for k in range(-2, 3):
				if k == gap:
					continue
				var c := pp + side * (k * 3.2)
				run.hazards.add_line(c - dir * 16.0, c + dir * 16.0, 2.6, 1.15, d * 1.5, 0)
			boss.busy = 1.0
		"onda":
			# Guardião: onda de choque em anéis que crescem (passar entre eles com a esquiva)
			for ring in range(4):
				later(0.4 * ring, _boss_ring.bind(4.0 + ring * 3.4, d * 1.1, 0))
			boss.busy = 1.6
		"lodo":
			# Mãe do Lodo: trilha de poças tóxicas até o jogador (ficam ardendo)
			for i in range(6):
				var q := bp.lerp(pp, float(i + 1) / 6.0) + Vector2(run.rng.randf_range(-1.5, 1.5), run.rng.randf_range(-1.5, 1.5))
				run.hazards.add_circle(q.x, q.y, 2.4, 0.7 + i * 0.12, d * 0.8, 4, 7.0, d * 0.3)
		"ninhada":
			# Mãe do Lodo: ninhadas de explosivos em volta do jogador
			for i in range(3):
				var a: float = run.rng.randf() * TAU
				spawn_pack("exploder", pp + Vector2(cos(a), sin(a)) * 11.0, 4 + phase, 0, 2.2)
			spawn_pack("swarm", bp, 10, 0, 3.0)
		"espiral":
			# Arquivista: espiral de páginas (projéteis) que gira por ~2 s
			boss.busy = 2.0
			var off: float = run.rng.randf() * TAU
			for i in range(18 + 6 * phase):
				later(0.08 * i, _boss_spiral_shot.bind(off + i * 0.55, d * 0.75))
		"selo":
			# Arquivista: selo de runas fecha em volta do jogador, com uma saída
			var exit_i: int = run.rng.randi() % 10
			for i in range(10):
				if i == exit_i:
					continue
				var a2 := TAU * i / 10.0
				var q2 := pp + Vector2(cos(a2), sin(a2)) * 5.0
				run.hazards.add_circle(q2.x, q2.y, 1.9, 1.0, d * 0.9, 4)
			run.hazards.add_circle(pp.x, pp.y, 3.6, 1.7, d * 1.6, 4)
		"investida_tripla":
			# Vigia das Cinzas: três investidas seguidas, cada uma mirando onde o jogador está
			boss.busy = 3.6
			for i in range(3):
				later(1.15 * i, _boss_charge_now.bind(d * 1.6))
		"brasas":
			# Vigia: chuva de brasas que deixa fogo no chão
			for i in range(8 + 2 * phase):
				var o2 := pp + Vector2(run.rng.randf_range(-9, 9), run.rng.randf_range(-9, 9))
				run.hazards.add_circle(o2.x, o2.y, 2.2, 1.0 + run.rng.randf() * 0.6, d * 0.9, 1, 5.0, d * 0.3)
		"salto_sombrio":
			# Sem-Rosto: some e reaparece atrás do jogador, com uma explosão de caos
			var back: Vector2 = -run.player.facing if run.player.facing != Vector2.ZERO else Vector2(0, 1)
			var dest := pp + back * 4.5
			if run.arena.is_blocked(dest.x, dest.y):
				dest = pp + Vector2(0, -4.5)
			run.fx.telegraph(dest.x, dest.y, 3.4, 0.9, Color(0.6, 0.3, 1.0))
			boss.busy = 1.2
			later(0.9, _boss_blink.bind(dest, d * 1.5))
		"fendas":
			# Sem-Rosto: fendas do vazio em estrela a partir dele
			var off2: float = run.rng.randf() * TAU
			for i in range(5 + phase):
				var a3 := off2 + TAU * i / float(5 + phase)
				run.hazards.add_line(bp, bp + Vector2(cos(a3), sin(a3)) * 20.0, 1.8, 1.0, d * 1.3, 4)

## Preparação do ataque no próprio chefe: círculo do elemento sob ele, carga e um efeito por ataque,
## para o jogador ler QUEM vai bater e com O QUÊ antes da telegrafia no chão terminar.
const BOSS_CAST := {
	"slam": ["blood_circle", "b_charge"], "triple": ["blood_circle", "b_charge"], "charge": ["blood_circle", "dash"],
	"burst": ["fire_circle", "b_charge"], "summon": ["shadow_circle", "dark_area"], "fire": ["fire_circle", ""],
	"colunas": ["holy_circle", "b_charge"], "onda": ["blood_circle", ""], "lodo": ["poison_circle", ""],
	"ninhada": ["poison_circle", ""], "espiral": ["arcane_circle", ""], "selo": ["arcane_circle", ""],
	"investida_tripla": ["fire_circle", "b_charge"], "brasas": ["fire_circle", ""], "salto_sombrio": ["shadow_circle", ""],
	"fendas": ["shadow_circle", "dark_area"],
}

func _boss_cast_fx(atk: String, bp: Vector2, pp: Vector2) -> void:
	var v = run.vfx
	var def: Array = BOSS_CAST.get(atk, ["blood_circle", ""])
	v.magic(def[0], bp.x, bp.y, 4.2, true, 1.2)
	if str(def[1]) != "":
		v.scene(def[1], Vector3(bp.x, 0.2, bp.y), {"scale": 1.8})
	match atk:
		"slam", "triple":
			v.scene("claw", Vector3(bp.x, 1.5, bp.y), {"scale": 2.0, "yaw": atan2(pp.x - bp.x, pp.y - bp.y)})
		"summon":
			for i in range(3):
				var a := TAU * i / 3.0
				v.scene("ember_portal", Vector3(bp.x + cos(a) * 3.5, 0.1, bp.y + sin(a) * 3.5), {"scale": 0.8})
			v.flip("purple_impact", bp.x, bp.y, 5.0, 1.0)
		"fire", "brasas":
			v.flip("fire_glow", bp.x, bp.y, 5.0, 2.6)
			v.strike(bp.x, bp.y, "fire", 2.4)
		"colunas":
			v.scene("earth_spike", Vector3(bp.x, 0.1, bp.y), {"scale": 1.8})
		"lodo", "ninhada":
			v.magic("poison_ripple", bp.x, bp.y, 6.0, true, 0.9)
			v.scene("splash", Vector3(bp.x, 0.1, bp.y), {"scale": 2.5})
			if atk == "ninhada":
				v.strike(bp.x, bp.y, "toxic", 2.0)
		"espiral":
			v.magic("arcane_ripple", bp.x, bp.y, 5.0, true, 2.0)
			v.scene("ember_portal", Vector3(bp.x, 0.1, bp.y), {"scale": 1.2})
		"selo":
			# o selo se desenha em volta do jogador
			v.magic("arcane_circle", pp.x, pp.y, 6.0, true, 1.7)
			v.strike(bp.x, bp.y, "arcane", 2.2)
		"salto_sombrio":
			v.scene("dark_ball", Vector3(bp.x, 1.2, bp.y), {"scale": 1.4})
		"fendas":
			v.strike(bp.x, bp.y, "void", 2.6)
	run.add_shake(0.08)

func _boss_phase_fx(bp: Vector2) -> void:
	var v = run.vfx
	if not v.explosion("nuke", bp.x, bp.y, 0.55):
		v.flip("blast", bp.x, bp.y, 8.0, 1.6)
	v.magic("blood_ripple", bp.x, bp.y, 10.0, true, 0.9)
	v.scene("dark_area", Vector3(bp.x, 0.1, bp.y), {"scale": 2.0})
	run.add_shake(0.45)

func _boss_ring(r: float, d: float, dtype: int) -> void:
	if not boss_alive():
		return
	var bp: Vector2 = horde.GetPos(boss.h)
	var n := int(r * 2.2)
	run.vfx.magic("blood_ripple" if dtype == 0 else "arcane_ripple", bp.x, bp.y, r + 1.0, true, 0.5)
	run.vfx.scene("slam", Vector3(bp.x, 0.1, bp.y), {"scale": 1.3})
	for i in n:
		var a := TAU * i / n
		run.hazards.add_circle(bp.x + cos(a) * r, bp.y + sin(a) * r, 1.3, 0.55, d, dtype)

func _boss_spiral_shot(a: float, d: float) -> void:
	if not boss_alive():
		return
	var bp: Vector2 = horde.GetPos(boss.h)
	horde.FireEnemyProjectile(bp.x, bp.y, cos(a), sin(a), 7.5, 4.0, 0.45, d, 4)
	run.vfx.flip("purple_impact", bp.x + cos(a) * 1.6, bp.y + sin(a) * 1.6, 1.4, 1.4, Color(0.8, 0.7, 1.0), 1.6)

func _boss_charge_now(d: float) -> void:
	if not boss_alive():
		return
	var bp: Vector2 = horde.GetPos(boss.h)
	var dir: Vector2 = (run.player.pos - bp).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2(1, 0)
	var end := bp
	for s in range(1, 17):
		var q := bp + dir * float(s)
		if q.length() > run.arena.radius - 2.0:
			break
		end = q
	run.hazards.add_line(bp, end, 3.6, 0.75, d, 1)
	later(0.75, _boss_dash.bind(end))

func _boss_blink(dest: Vector2, d: float) -> void:
	if not boss_alive():
		return
	smash_props(dest, float(DB.ENEMIES.boss.radius) + 0.9)
	var from: Vector2 = horde.GetPos(boss.h)
	run.vfx.scene("dark_area", Vector3(from.x, 0.1, from.y), {"scale": 1.4})
	run.vfx.flip("purple_impact", from.x, from.y, 4.0, 1.2)
	horde.SetPos(boss.h, dest.x, dest.y)
	run.vfx.magic("arcane_ripple", dest.x, dest.y, 4.0, true, 0.6)
	run.vfx.magic("shadow_ripple", dest.x, dest.y, 5.0, true, 0.8)
	run.vfx.scene("dark_ball", Vector3(dest.x, 1.2, dest.y), {"scale": 1.6})
	run.hazards.add_circle(dest.x, dest.y, 3.4, 0.05, d, 4)

func _boss_slam_at_player(d: float) -> void:
	var pp: Vector2 = run.player.pos
	run.hazards.add_circle(pp.x, pp.y, 3.7, 0.9, d, 0)

func _boss_dash(end: Vector2) -> void:
	if not boss_alive():
		return
	# a investida atravessa o bosque: quebra tudo no caminho antes de chegar
	var start: Vector2 = horde.GetPos(boss.h)
	var ddir := (end - start).normalized()
	run.vfx.scene("dash", Vector3(start.x, 0.1, start.y), {"yaw": atan2(ddir.x, ddir.y), "scale": 2.0})
	for k2 in range(1, 4):
		var q2 := start.lerp(end, k2 / 4.0)
		run.vfx.flip("smoke", q2.x, q2.y, 3.0, 0.7, Color(0.7, 0.6, 0.5))
	var steps := int(start.distance_to(end) / 1.5) + 1
	for k in range(steps + 1):
		smash_props(start.lerp(end, float(k) / steps), float(DB.ENEMIES.boss.radius) + 0.6)
	horde.SetPos(boss.h, end.x, end.y)
	horde.ClearTarget(boss.h)
	run.fx.ring(end.x, end.y, 4.0, Color(1.0, 0.3, 0.2), 0.3)
	run.vfx.scene("landing", Vector3(end.x, 0.1, end.y), {"scale": 2.2})
	run.vfx.scene("slam", Vector3(end.x, 0.1, end.y), {"scale": 1.6})
	run.add_shake(0.3)

func _boss_burst(n: int, d: float) -> void:
	if not boss_alive():
		return
	var bp: Vector2 = horde.GetPos(boss.h)
	run.vfx.flip("fire_impact", bp.x, bp.y, 5.0, 1.4)
	run.vfx.magic("fire_ripple", bp.x, bp.y, 6.0, true, 0.7)
	run.add_shake(0.2)
	var off: float = run.rng.randf() * TAU
	for i in range(n):
		var a := off + TAU * i / n
		horde.FireEnemyProjectile(bp.x, bp.y, cos(a), sin(a), 8.5, 4.5, 0.42, d, 1)

# ------------------------------------------------------------------ elites
func _tick_elites(dt: float) -> void:
	var pp: Vector2 = run.player.pos
	for i in range(elites.size() - 1, -1, -1):
		var e: Dictionary = elites[i]
		if not horde.IsAlive(e.h):
			(e.label as Node).queue_free()
			run.fx.free_zone(e.aura)
			elites.remove_at(i)
			continue
		var ep: Vector2 = horde.GetPos(e.h)
		(e.label as Label3D).position = Vector3(ep.x, 3.6, ep.y)
		var affs: Array = e.affs
		var d: float = float(DB.ENEMIES.rare.dmg) * dmg_mul
		if affs.has("invocador"):
			e.t_sum -= dt
			if e.t_sum <= 0.0:
				e.t_sum = 5.0
				spawn_pack("swarm", ep, 3, 0, 1.8)
		if affs.has("teleporte"):
			e.t_tp -= dt
			if e.t_tp <= 0.0 and ep.distance_to(pp) > 6.0:
				e.t_tp = 6.0
				var dest: Vector2 = run.arena.random_point_near(pp, 2.5, 4.0, 6)
				if not is_nan(dest.x):
					run.fx.telegraph(dest.x, dest.y, 1.4, 0.7, Color(0.7, 0.4, 1.0))
					later(0.7, _elite_teleport.bind(e.h, dest))
		if affs.has("aura_lenta"):
			run.fx.move_zone(e.aura, ep.x, ep.y)
			if ep.distance_to(pp) < 5.5:
				run.player.slow_factor = minf(run.player.slow_factor, 0.7)
		if affs.has("rastro"):
			e.t_trail -= dt
			if e.t_trail <= 0.0:
				e.t_trail = 0.7
				run.hazards.add_zone(ep.x, ep.y, 1.6, 4.0, d * 0.4, 1)
		if affs.has("tempestade"):
			e.t_storm -= dt
			if e.t_storm <= 0.0 and ep.distance_to(pp) < 22.0:
				e.t_storm = 3.5
				for k in range(3):
					var o := pp + Vector2(run.rng.randf_range(-4.5, 4.5), run.rng.randf_range(-4.5, 4.5))
					run.hazards.add_circle(o.x, o.y, 2.2, 0.9, d * 1.2, 3)

func _elite_teleport(h: int, dest: Vector2) -> void:
	if horde.IsAlive(h):
		horde.SetPos(h, dest.x, dest.y)

## Chamado pela run em cada morte com flags relevantes.
func on_enemy_death(x: float, z: float, type_idx: int, flags: int) -> void:
	if (flags & int(DB.RARE_AFFIXES.explosivo.bit)) != 0 and type_idx == int(DB.ENEMIES.rare.idx):
		run.hazards.add_circle(x, z, 4.2, 0.9, float(DB.ENEMIES.rare.dmg) * dmg_mul * 1.6, 1)
	if type_idx == int(DB.ENEMIES.rare.idx):
		run.vfx.explosion("air", x, z, 0.6)
	if type_idx == int(DB.ENEMIES.totem.idx):
		horde.ClearFlagAll(F_PROTECTED)
		run.banner("PACTO QUEBRADO", Color(0.3, 0.9, 0.85))

# ------------------------------------------------------------------ tick
func start() -> void:
	update_scaling()
	for i in range(5):
		var at: Vector2 = run.arena.random_point_near(run.player.pos, 12.0, 18.0)
		if not is_nan(at.x):
			spawn_pack("swarm", at, 8)
	if run.effects.has("slow_patches"):
		# as lagoas vêm do gerador de nível (run/level_gen.gd); a água em si é desenhada pelo shader do chão
		for pd in run.arena.ponds:
			run.hazards.add_slow_area(pd.x, pd.z, pd.r, 0.6)

func tick(dt: float) -> void:
	var t: float = run.time
	for i in range(pending.size() - 1, -1, -1):
		var d: Dictionary = pending[i]
		d.t -= dt
		if d.t <= 0.0:
			pending.remove_at(i)
			(d.fn as Callable).call()

	tick_acc += dt
	if tick_acc >= 0.25:
		tick_acc = 0.0
		update_scaling()
		_spawn_wave()

	# linha do tempo (GDD §4.1)
	var fx: Dictionary = run.effects
	if fx.has("extra_altar") and not altar2_done and t >= 150.0:
		altar2_done = true
		run.spawn_altar()
	if not altar_done and t >= altar_time():
		altar_done = true
		run.spawn_altar()
	# conteúdo do mapa (P2): santuários e baús guardados, longe do jogador para valer o desvio
	if not pinnacle:
		for st in SHRINE_TIMES:
			if t >= float(st) and not map_content_done.has("s%d" % int(st)):
				map_content_done["s%d" % int(st)] = true
				var at: Vector2 = run.arena.random_point_near(run.player.pos, 13.0, 22.0)
				if not is_nan(at.x):
					run.spawn_shrine(at)
		for ct in CACHE_TIMES:
			if t >= float(ct) and not map_content_done.has("c%d" % int(ct)):
				map_content_done["c%d" % int(ct)] = true
				var at2: Vector2 = run.arena.random_point_near(run.player.pos, 16.0, 24.0)
				if not is_nan(at2.x):
					run.spawn_cache(at2)
	var boss_t: float = float(run.cfg.get("boss_at", 180.0 if pinnacle else 600.0))   # boss_at: testes (--bossat=SEG)
	if not warned and t >= boss_t - 60.0:
		warned = true
		run.banner(("O TRONO DESPERTA" if pinnacle else "%s DESPERTA" % str(run.biome.boss).to_upper()), Color(1.0, 0.3, 0.3), 3.0)
		radius_target = minf(radius_target, 44.0)
	if not boss_spawned and t >= boss_t:
		spawn_boss()
	if not dusk and boss_alive() and t >= boss_t + 120.0:
		dusk = true
		run.banner("ANOITECER", Color(0.7, 0.4, 1.0), 3.0)
	if dusk:
		run.enemy_dmg_mult = (1.0 + (t - boss_t - 120.0) * 0.04) if boss_alive() else 1.0

	# arena circular (aviso do chefe / mod "arena que encolhe")
	if fx.has("shrinking_arena"):
		radius_target = minf(radius_target, lerpf(66.0, 26.0, clampf(t / 600.0, 0.0, 1.0)))
	if radius_target < 9000.0:
		var cur: float = run.arena.radius
		if cur > 9000.0:
			cur = 68.0
		cur = move_toward(cur, radius_target, 1.2 * dt)
		run.arena.set_radius(cur)
		horde.SetArenaRadius(cur)

	# eventos
	if not siege_done and t >= 420.0:
		siege_done = true
		next_event = t + 90.0
		_start_event("cerco")
	elif t >= next_event and (not boss_alive() or run.prolonged):
		next_event = t + 90.0
		var opts: Array = EVENTS.duplicate()
		opts.erase(last_event)
		_start_event(opts[run.rng.randi() % opts.size()])

	# maré contínua
	if not tide.is_empty():
		tide.t -= dt
		tide.acc += dt
		if tide.acc >= 0.5:
			tide.acc = 0.0
			var a: float = float(tide.ang) + run.rng.randf_range(-0.35, 0.35)
			var at: Vector2 = run.player.pos + Vector2(cos(a), sin(a)) * 22.0
			var lim: float = minf(46.0, run.arena.radius - 2.0)
			at.x = clampf(at.x, -lim, lim)
			at.y = clampf(at.y, -lim, lim)
			spawn_pack("swarm", at, 9)
		if tide.t <= 0.0:
			tide = {}

	# raros
	if t >= next_rare:
		var every := 50.0 / (1.0 + float(fx.get("more_rares", 0.0)))
		next_rare = t + every
		var n := 1 + int(t / 300.0)
		for i in range(n):
			var at2: Vector2 = run.arena.random_point_near(run.player.pos, 22.0, 28.0)
			if not is_nan(at2.x):
				spawn_rare(at2)

	# chão em chamas (mod de mapa)
	if fx.has("burning_ground"):
		patch_t -= dt
		if patch_t <= 0.0:
			patch_t = 5.0
			for i in range(3):
				var q: Vector2 = run.arena.random_point_near(run.player.pos, 3.0, 14.0)
				if not is_nan(q.x):
					run.hazards.add_circle(q.x, q.y, 2.8, 1.0, 0.0, 1, 7.0, 6.0 * dmg_mul)

	_tick_elites(dt)
	_tick_boss(dt)
