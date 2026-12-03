extends Node3D
## As 22 gemas do Apêndice D do GDD (v0.2). O núcleo comum (cálculo, suportes, despacho) fica em run/skills.gd;
## aqui ficam só os comportamentos novos e os "projéteis especiais" que a simulação C# não cobre
## (escudo que ricocheteia, lança, flecha que gruda, bumerangue, faíscas, espíritos).

var sk                      ## run/skills.gd
var run
var horde

# estados por mecânica
var fissures: Array = []
var shields: Array = []
var spears: Array = []
var arrows: Array = []      # flechas em voo
var sticks := {}            # handle do inimigo -> {n, t, pos, c, s, node}
var booms: Array = []       # bumerangues
var sparks: Array = []
var spirits: Array = []
var orbs: Array = []
var walls: Array = []
var clouds: Array = []
var atotems: Array = []
var ballistas: Array = []
var golem := {}
## Golem gerado por elemento (tools/character_maker.tscn, receitas lacaio_golem*), na ordem de DB.DMG_TYPES.
const GOLEM_MODELS := ["lacaio_golem", "lacaio_golem_fogo", "lacaio_golem_gelo", "lacaio_golem_raio", "lacaio_golem_caos"]
var banner := {}

# pontos brilhantes (faíscas, espíritos): um MultiMesh só
var dots_mm: MultiMesh
var dots_buf := PackedFloat32Array()

const DOT_MAX := 256
const ARROW_SPEED := 30.0

func setup(skills_ref) -> void:
	sk = skills_ref
	run = sk.run
	horde = sk.horde
	var sph := SphereMesh.new()
	sph.radius = 0.5
	sph.height = 1.0
	sph.radial_segments = 8
	sph.rings = 4
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	sph.material = m
	dots_mm = MultiMesh.new()
	dots_mm.transform_format = MultiMesh.TRANSFORM_3D
	dots_mm.use_colors = true
	dots_mm.mesh = sph
	dots_mm.instance_count = DOT_MAX
	dots_mm.visible_instance_count = 0
	dots_mm.custom_aabb = AABB(Vector3(-80, -2, -80), Vector3(160, 12, 160))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = dots_mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	dots_buf.resize(DOT_MAX * 16)

# ------------------------------------------------------------------ utilidades
func _v3(p: Vector2, y: float = 0.0) -> Vector3:
	return Vector3(p.x, y, p.y)

func _target_point(p: Vector2, range_: float, aim: String) -> Vector2:
	var h: int = -1
	match aim:
		"densest":
			h = horde.Densest(p.x, p.y, range_)
		"random":
			h = horde.RandomInRange(p.x, p.y, range_)
		_:
			h = horde.Nearest(p.x, p.y, range_)
	if h < 0:
		return Vector2(NAN, NAN)
	return horde.GetPos(h)

func _dir_to(p: Vector2, range_: float) -> Vector2:
	var h: int = horde.Nearest(p.x, p.y, range_)
	if h < 0:
		return run.player.facing
	var d: Vector2 = (horde.GetPos(h) as Vector2) - p
	return d.normalized() if d.length() > 0.01 else run.player.facing

func _weapon(name_: String, length: float, fallback: Color) -> Node3D:
	var n: Node3D = Visuals.weapon_node(name_, length)
	if n == null:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(length, 0.15, 0.3)
		mi.mesh = b
		var m := StandardMaterial3D.new()
		m.albedo_color = fallback
		mi.material_override = m
		n = mi
	add_child(n)
	return n

func _free(n) -> void:
	if n != null and is_instance_valid(n):
		(n as Node).queue_free()

# ------------------------------------------------------------------ despacho
func cast(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2, is_echo: bool) -> bool:
	match g.type:
		"quake":
			return _cast_quake(s, g, c, p)
		"fissure":
			return _cast_fissure(s, g, c, p)
		"hammers":
			return _cast_hammers(s, g, c, p)
		"warcry":
			return _cast_warcry(s, g, c, p)
		"banner":
			return _pulse_banner(s, g, c)
		"golem":
			return _golem_attack(s, g, c)
		"bouncer":
			return _cast_shield(s, g, c, p)
		"atotem":
			return false if is_echo else _cast_atotem(s, g, c, p)
		"sticky":
			return _cast_arrows(s, g, c, p)
		"pods":
			return _cast_pods(s, g, c, p)
		"splitshot":
			return _cast_splitshot(s, g, c, p)
		"spear":
			return _cast_spear(s, g, c, p)
		"ballista":
			return false if is_echo else _cast_ballista(s, g, c, p)
		"gas":
			return _cast_gas(s, g, c, p)
		"boomerang":
			return _cast_boomerang(s, g, c, p)
		"spark":
			return _cast_spark(s, g, c, p)
		"orb":
			return false if is_echo else _cast_orb(s, g, c, p)
		"frostbomb":
			return _cast_frostbomb(s, g, c, p)
		"flamewall":
			return _cast_flamewall(s, g, c, p)
		"contagion":
			return _cast_contagion(s, g, c, p)
		"detonate":
			return _cast_detonate(s, g, c, p)
		"spirits":
			return _cast_spirits(s, g, c, p)
	return false

func tick(dt: float) -> void:
	_tick_fissures(dt)
	_tick_shields(dt)
	_tick_spears(dt)
	_tick_arrows(dt)
	_tick_booms(dt)
	_tick_sparks(dt)
	_tick_spirits(dt)
	_tick_orbs(dt)
	_tick_walls(dt)
	_tick_clouds(dt)
	_tick_atotems(dt)
	_tick_ballistas(dt)
	_tick_golem(dt)
	_tick_banner(dt)
	_draw_dots()

# ================================================================== FORÇA
# ---- Terremoto: cone + rachadura que explode depois
func _cast_quake(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var gp: Dictionary = g.p
	var r: float = float(gp.range) * c.area
	var h: int = horde.Nearest(p.x, p.y, r + 2.5)
	if h < 0:
		return false
	var dir: Vector2 = ((horde.GetPos(h) as Vector2) - p).normalized()
	sk.melee_strike(s, c, p, dir, r, float(gp.arc))
	run.vfx.scene("slam", _v3(p + dir * r * 0.45, 0.05), {"scale": clampf(r * 0.3, 0.8, 2.0)})
	var crack: Vector2 = p + dir * r * 0.8
	var cr: float = float(gp.radius) * c.area
	horde.GrassFlatten(crack.x, crack.y, cr, 0.9)
	run.fx.ring(crack.x, crack.y, cr, Color(0.9, 0.6, 0.3), float(gp.delay), 0.12)
	var delay: float = float(gp.delay)
	if s.evolved == "tectonic_fault":
		for k in range(3):
			var a: float = deg_to_rad(-35.0 + 35.0 * k)
			var q: Vector2 = p + dir.rotated(a) * r * 1.25
			for rep in range(2):
				sk.later(delay + 0.35 * rep + 0.08 * k, _quake_burst.bind(s, c, q, cr * 0.85, 1.4))
	else:
		sk.later(delay, _quake_burst.bind(s, c, crack, cr, 1.6))
	return true

func _quake_burst(s: Dictionary, c: Dictionary, q: Vector2, r: float, mult: float) -> void:
	sk.area_hit(s, c, q.x, q.y, r, mult)
	run.fx.ring(q.x, q.y, r, sk.color_of(c), 0.3, 0.3)
	run.vfx.scene("earth_spike", _v3(q), {"scale": clampf(r * 0.45, 0.7, 2.2)})
	run.vfx.scene("slam", _v3(q, 0.05), {"scale": clampf(r * 0.35, 0.8, 2.2)})

# ---- Fenda Vulcânica: fissura que corre em linha
func _cast_fissure(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var gp: Dictionary = g.p
	var t: Vector2 = _target_point(p, float(gp.range), "densest")
	if is_nan(t.x):
		return false
	var dir: Vector2 = (t - p).normalized()
	for k in range(c.count):
		var a: float = (k - (c.count - 1) * 0.5) * 0.35
		fissures.append({"pos": p + dir.rotated(a) * 0.8, "dir": dir.rotated(a), "left": float(gp.range) * (0.9 + 0.1 * c.area),
			"acc": 0.0, "flip": 0.0, "c": c, "s": s, "r": float(gp.radius) * c.area, "speed": float(gp.speed)})
	return true

func _tick_fissures(dt: float) -> void:
	for i in range(fissures.size() - 1, -1, -1):
		var f: Dictionary = fissures[i]
		var step: float = float(f.speed) * dt
		var pos: Vector2 = (f.pos as Vector2) + (f.dir as Vector2) * step
		f.left = float(f.left) - step
		f.acc = float(f.acc) + dt
		f.flip = float(f.flip) + step
		if run.arena.is_blocked(pos.x, pos.y):
			f.left = 0.0
		f.pos = pos
		if float(f.acc) >= 0.09:
			f.acc = 0.0
			sk.set_spec(f.c, f.s, 0.5)
			horde.HitCircle(pos.x, pos.y, f.r)
		if float(f.flip) >= 1.6:
			f.flip = 0.0
			run.vfx.flip("eruption", pos.x, pos.y, float(f.r) * 2.2, float(f.r) * 0.9)
		if float(f.left) <= 0.0:
			sk.area_hit(f.s, f.c, pos.x, pos.y, float(f.r) * 1.8, 1.2)
			run.vfx.scene("ember_blast", _v3(pos), {"size": clampf(float(f.r) * 0.8, 0.8, 2.0)})
			fissures.remove_at(i)

# ---- Martelos do Céu
func _cast_hammers(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var gp: Dictionary = g.p
	var center: Vector2 = _target_point(p, float(gp.range), "densest")
	if is_nan(center.x):
		return false
	var r: float = float(gp.radius) * c.area
	for k in range(c.count):
		var q: Vector2 = center + Vector2.from_angle(randf() * TAU) * randf_range(0.0, float(gp.spread))
		var delay := 0.35 + 0.08 * k
		run.fx.telegraph(q.x, q.y, r, delay, Color(1.0, 0.9, 0.4))
		sk.later(delay, _hammer_land.bind(s, c, q, r))
	return true

func _hammer_land(s: Dictionary, c: Dictionary, q: Vector2, r: float) -> void:
	sk.area_hit(s, c, q.x, q.y, r)
	run.vfx.strike(q.x, q.y, "holy", r)
	run.vfx.scene("ember_strike", _v3(q))
	run.vfx.scene("slam", _v3(q, 0.05), {"scale": clampf(r * 0.4, 0.8, 1.8)})

# ---- Grito de Guerra
func _cast_warcry(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var gp: Dictionary = g.p
	var r: float = float(gp.radius) * c.area
	var c2: Dictionary = c.duplicate()
	c2.knock = float(c.knock) + 10.0
	sk.area_hit(s, c2, p.x, p.y, r)
	run.warcry_t = float(gp.duration) * c.dur
	run.warcry_more = 1.0 + float(gp.bonus) + float(c.power)
	run.fx.ring(p.x, p.y, r, Color(1.0, 0.75, 0.35), 0.4, 0.35)
	run.vfx.magic("holy_ripple", p.x, p.y, r, true, 0.4)
	run.vfx.scene("ember_shock", _v3(p, 0.6), {"size": 0.7})
	run.vfx.scene("b_charge", _v3(p, 0.1))
	run.toast("Grito de Guerra: +%d%% dano" % int(round((run.warcry_more - 1.0) * 100.0)), Color(1.0, 0.75, 0.35))
	return true

# ---- Estandarte (fica parado para cravar)
func _pulse_banner(s: Dictionary, g: Dictionary, c: Dictionary) -> bool:
	if banner.is_empty():
		return false
	if not run.banner_inside:
		return true
	var bp: Vector2 = banner.pos
	sk.area_hit(s, c, bp.x, bp.y, float(banner.r), 1.0, false)
	return true

func _tick_banner(dt: float) -> void:
	var slot: Dictionary = _slot_of_type("banner")
	if slot.is_empty():
		run.banner_inside = false
		return
	var c: Dictionary = slot.c
	if c.is_empty():
		return
	var gp: Dictionary = DB.GEMS[slot.gem].p
	var r: float = float(gp.radius) * c.area
	var p: Vector2 = run.player.pos
	var far: bool = banner.is_empty() or p.distance_to(banner.pos) > float(banner.r) * 1.15
	if far and run.player.still_t >= float(gp.still):
		if not banner.is_empty():
			_free(banner.node)
			run.vfx.stop_magic(banner.magic)
		var pole: Node3D = _weapon("spear", 3.2, Color(0.8, 0.7, 0.4))
		pole.rotation.z = PI * 0.5
		pole.position = _v3(p + Vector2(0.9, 0.0), 1.6)
		banner = {"pos": p, "r": r, "node": pole, "magic": run.vfx.magic("holy_circle", p.x, p.y, r, false, 1.0, true)}
		run.vfx.scene("b_charge", _v3(p, 0.1))
		run.toast("Estandarte cravado", Color(1.0, 0.85, 0.4))
	if banner.is_empty():
		run.banner_inside = false
		return
	banner.r = r
	run.vfx.move_magic(banner.magic, (banner.pos as Vector2).x, (banner.pos as Vector2).y, r)
	run.banner_inside = p.distance_to(banner.pos) <= r
	run.banner_more = 1.0 + float(gp.bonus) + float(c.power)

func _slot_of_type(t: String) -> Dictionary:
	for s in sk.slots:
		if DB.GEMS[s.gem].type == t:
			return s
	return {}

# ---- Golem: segue o jogador, atrai a horda, golpeia em área
func _golem_attack(s: Dictionary, g: Dictionary, c: Dictionary) -> bool:
	if golem.is_empty():
		return true
	var gp: Dictionary = g.p
	var gpos: Vector2 = golem.pos
	if horde.Nearest(gpos.x, gpos.y, float(gp.radius) * c.area + 1.0) < 0:
		return true
	var r: float = float(gp.radius) * c.area * (1.25 if c.minion_power else 1.0)
	sk.area_hit(s, c, gpos.x, gpos.y, r)
	run.fx.ring(gpos.x, gpos.y, r, sk.color_of(c), 0.3, 0.3)
	run.vfx.scene("slam", _v3(gpos, 0.05), {"scale": clampf(r * 0.4, 0.8, 1.8)})
	var act: Visuals.Actor = golem.act
	act.play("melee_twohand_chop_a", 1.6)
	golem.atk_anim = 0.5
	return true

func _tick_golem(dt: float) -> void:
	var slot: Dictionary = _slot_of_type("golem")
	if slot.is_empty():
		horde.SetDecoy(0, 0, 0, false)
		return
	var c: Dictionary = slot.c
	if c.is_empty():
		return
	var gp: Dictionary = DB.GEMS[slot.gem].p
	var p: Vector2 = run.player.pos
	var want_model: String = GOLEM_MODELS[clampi(int(c.dtype), 0, GOLEM_MODELS.size() - 1)]
	var spawn_at: Vector2 = p + Vector2(-2, 1.5)
	if not golem.is_empty() and str(golem.get("model", "")) != want_model:
		# o elemento mudou (suporte novo na run): troca pelo golem do elemento novo, no mesmo lugar
		spawn_at = golem.pos
		(golem.act as Node).queue_free()
		golem = {}
	if golem.is_empty():
		var act := Visuals.make_actor(want_model, 2.6)
		if act.ok:
			add_child(act)
		else:
			act = Visuals.make_actor("ogre_guard_heavy", 2.6)
			if not act.ok:
				act = Visuals.make_actor("ogre", 2.6)
			add_child(act)
			var tint: Color = sk.color_of(c)
			act.set_overlay(Color(tint.r, tint.g, tint.b, 0.3))
		golem = {"pos": spawn_at, "act": act, "rt": 0.0, "h": -1, "atk_anim": 0.0, "boom": 5.0, "model": want_model}
		run.vfx.scene("ember_portal", _v3(golem.pos))
	var act2: Visuals.Actor = golem.act
	var gpos: Vector2 = golem.pos
	golem.rt = float(golem.rt) - dt
	if float(golem.rt) <= 0.0:
		golem.rt = 0.4
		golem.h = horde.Nearest(gpos.x, gpos.y, 7.0)
	var goal: Vector2 = p + Vector2(-2.0, 1.5)
	if int(golem.h) >= 0 and horde.IsAlive(golem.h) and p.distance_to(gpos) < 12.0:
		goal = horde.GetPos(golem.h)
	if gpos.distance_to(p) > 18.0:
		gpos = p + Vector2(-2, 1.5)
	var to: Vector2 = goal - gpos
	var stop: float = 1.6
	golem.atk_anim = float(golem.atk_anim) - dt
	if to.length() > stop:
		gpos += to.normalized() * float(gp.speed) * dt
		if float(golem.atk_anim) <= 0.0:
			act2.play("run_a", 1.1)
	elif float(golem.atk_anim) <= 0.0:
		act2.play("idle_a")
	if to.length() > 0.05:
		act2.face(to, dt * 8.0)
	golem.pos = gpos
	act2.position = _v3(gpos)
	act2.scale = Vector3.ONE * (1.3 if c.minion_power else 1.0)
	horde.SetDecoy(gpos.x, gpos.y, float(gp.taunt) * c.area, true)
	if c.instability:
		golem.boom = float(golem.boom) - dt
		if float(golem.boom) <= 0.0:
			golem.boom = 5.0
			var c3: Dictionary = c.duplicate()
			c3.dtype = 1
			sk.area_hit(slot, c3, gpos.x, gpos.y, 3.5, 2.0, false)
			run.vfx.scene("ember_blast", _v3(gpos), {"size": 1.4})

# ---- Escudo Ricochete
func _cast_shield(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var gp: Dictionary = g.p
	var h: int = horde.Nearest(p.x, p.y, float(gp.range))
	if h < 0:
		return false
	for k in range(c.count):
		var node: Node3D = _weapon("shield_round", 1.0, Color(0.7, 0.6, 0.45))
		node.position = _v3(p, 1.0)
		run.vfx.add_trail(node, Vector3(-0.3, 0, 0), Vector3(0.3, 0, 0))
		var t: int = h if k == 0 else horde.RandomInRange(p.x, p.y, float(gp.range))
		shields.append({"pos": p, "h": t, "left": int(gp.bounces) + int(c.chain), "hit": [], "back": false, "node": node,
			"c": c, "s": s, "speed": float(gp.speed) * c.pspeed, "jump": float(gp.jump), "life": 6.0})
	return true

func _tick_shields(dt: float) -> void:
	for i in range(shields.size() - 1, -1, -1):
		var sh: Dictionary = shields[i]
		sh.life = float(sh.life) - dt
		var pos: Vector2 = sh.pos
		var goal: Vector2 = run.player.pos
		if not sh.back:
			if not horde.IsAlive(sh.h):
				sh.h = _next_target(pos, sh.jump, sh.hit)
				if int(sh.h) < 0:
					sh.back = true
			if not sh.back:
				goal = horde.GetPos(sh.h)
		var to: Vector2 = goal - pos
		var step: float = float(sh.speed) * dt
		if to.length() <= maxf(step, 0.7):
			if sh.back:
				_free(sh.node)
				shields.remove_at(i)
				continue
			sk.set_spec(sh.c, sh.s)
			horde.HitHandle(sh.h)
			run.vfx.hit(goal.x, goal.y, 0.9)
			(sh.hit as Array).append(sh.h)
			sh.left = int(sh.left) - 1
			sh.h = _next_target(goal, sh.jump, sh.hit) if int(sh.left) > 0 else -1
			if int(sh.h) < 0:
				sh.back = true
			pos = goal
		else:
			pos += to.normalized() * step
		sh.pos = pos
		var n: Node3D = sh.node
		n.position = _v3(pos, 1.0)
		n.rotation.y += dt * 18.0
		if float(sh.life) <= 0.0:
			_free(sh.node)
			shields.remove_at(i)

func _next_target(from: Vector2, range_: float, exclude: Array) -> int:
	for tries in range(6):
		var h: int = horde.RandomInRange(from.x, from.y, range_)
		if h >= 0 and not exclude.has(h):
			return h
	var n: int = horde.Nearest(from.x, from.y, range_)
	return n if not exclude.has(n) else -1

# ---- Totem Ancestral
func _cast_atotem(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var gp: Dictionary = g.p
	var t: Vector2 = _target_point(p, 14.0, "densest")
	if is_nan(t.x):
		return false
	var at: Vector2 = p + (t - p).limit_length(float(gp.range))
	if run.arena.is_blocked(at.x, at.y):
		at = p
	var mine: Array = atotems.filter(func(x): return x.s == s)
	while mine.size() >= c.count:
		var old: Dictionary = mine.pop_front()
		_free(old.node)
		run.vfx.stop_magic(old.magic)
		atotems.erase(old)
	var node: Node3D = _weapon("hammer", 2.4, Color(0.6, 0.5, 0.4))
	node.rotation.z = PI * 0.5
	node.position = _v3(at, 1.2)
	atotems.append({"pos": at, "t": float(gp.duration) * c.dur, "rate": 0.3, "c": c, "s": s, "node": node,
		"magic": run.vfx.magic("blood_circle", at.x, at.y, 1.2)})
	run.vfx.scene("landing", _v3(at))
	return true

func _tick_atotems(dt: float) -> void:
	for i in range(atotems.size() - 1, -1, -1):
		var t: Dictionary = atotems[i]
		t.t = float(t.t) - dt
		t.rate = float(t.rate) - dt
		var gp: Dictionary = DB.GEMS[t.s.gem].p
		var c: Dictionary = t.c
		var pos: Vector2 = t.pos
		var r: float = float(gp.radius) * c.area
		if float(t.rate) <= 0.0:
			t.rate = float(gp.rate) * c.cdscale
			if horde.Nearest(pos.x, pos.y, r + 0.5) >= 0:
				sk.area_hit(t.s, c, pos.x, pos.y, r)
				run.fx.ring(pos.x, pos.y, r, sk.color_of(c), 0.25, 0.3)
				run.vfx.scene("slam", _v3(pos, 0.05), {"scale": clampf(r * 0.35, 0.8, 1.8)})
				(t.node as Node3D).rotation.x = 0.4
		var n: Node3D = t.node
		n.rotation.x = lerpf(n.rotation.x, 0.0, dt * 8.0)
		if float(t.t) <= 0.0:
			_free(t.node)
			run.vfx.stop_magic(t.magic)
			atotems.remove_at(i)

# ================================================================== DESTREZA
# ---- Flecha Explosiva: gruda e explode junto
func _cast_arrows(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var gp: Dictionary = g.p
	var any := false
	for k in range(c.count):
		var h: int = horde.Densest(p.x, p.y, float(gp.range)) if k == 0 else horde.RandomInRange(p.x, p.y, float(gp.range))
		if h < 0:
			break
		any = true
		var node: Node3D = _weapon("arrow", 1.0, Color(0.8, 0.7, 0.5))
		node.position = _v3(p, 1.2)
		arrows.append({"pos": p, "h": h, "node": node, "c": c, "s": s, "life": 1.5})
	return any

func _tick_arrows(dt: float) -> void:
	for i in range(arrows.size() - 1, -1, -1):
		var a: Dictionary = arrows[i]
		a.life = float(a.life) - dt
		if not horde.IsAlive(a.h) or float(a.life) <= 0.0:
			_free(a.node)
			arrows.remove_at(i)
			continue
		var goal: Vector2 = horde.GetPos(a.h)
		var pos: Vector2 = a.pos
		var to: Vector2 = goal - pos
		var step: float = ARROW_SPEED * dt
		var n: Node3D = a.node
		if to.length() <= step + 0.4:
			_stick(a.h, a.c, a.s, n)
			arrows.remove_at(i)
			continue
		pos += to.normalized() * step
		a.pos = pos
		n.position = _v3(pos, 1.2)
		n.rotation.y = atan2(-to.y, to.x)
	# flechas grudadas
	for h in sticks.keys():
		var st: Dictionary = sticks[h]
		st.t = float(st.t) - dt
		if horde.IsAlive(h):
			st.pos = horde.GetPos(h)
		for nd in st.nodes:
			if is_instance_valid(nd):
				(nd as Node3D).position = _v3(st.pos, 1.0)
		if float(st.t) <= 0.0:
			_stick_explode(st)
			sticks.erase(h)

func _stick(h: int, c: Dictionary, s: Dictionary, node: Node3D) -> void:
	if sticks.has(h):
		var st: Dictionary = sticks[h]
		st.n = int(st.n) + 1
		(st.nodes as Array).append(node)
	else:
		var gp: Dictionary = DB.GEMS[s.gem].p
		sticks[h] = {"n": 1, "t": float(gp.fuse), "pos": horde.GetPos(h), "c": c, "s": s, "nodes": [node]}
	node.rotation.z = randf_range(-0.6, 0.6)
	run.fx.ring((horde.GetPos(h) as Vector2).x, (horde.GetPos(h) as Vector2).y, 0.8, Color(1.0, 0.5, 0.15), 0.25, 0.4)

func _stick_explode(st: Dictionary) -> void:
	var gp: Dictionary = DB.GEMS[st.s.gem].p
	var c: Dictionary = st.c
	var n: int = st.n
	var r: float = (float(gp.radius) + 0.35 * (n - 1)) * c.area
	var pos: Vector2 = st.pos
	sk.area_hit(st.s, c, pos.x, pos.y, r, 1.0 + 0.5 * (n - 1))
	run.vfx.flip("blast", pos.x, pos.y, r * 1.6, 1.0)
	if n >= 3:
		run.vfx.scene("ember_blast", _v3(pos), {"size": clampf(r * 0.5, 0.8, 2.2)})
	for nd in st.nodes:
		_free(nd)

# ---- Chuva Tóxica
func _cast_pods(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var gp: Dictionary = g.p
	var center: Vector2 = _target_point(p, float(gp.range), "densest")
	if is_nan(center.x):
		return false
	var c2: Dictionary = c.duplicate()
	c2.poison = maxf(float(c.poison), 0.6)
	c2.chill = true
	for k in range(c.count):
		var q: Vector2 = center + Vector2.from_angle(randf() * TAU) * randf_range(0.5, 3.5)
		run.fx.ring(q.x, q.y, 0.6, Color(0.5, 0.9, 0.3), 0.4, 0.4)
		sk.later(0.4 + 0.07 * k, func():
			sk._add_zone(s, c2, q, float(gp.radius) * c.area, float(gp.duration) * c.dur, float(gp.tick), 1.0, "poison_circle")
			run.vfx.scene("leaf_burst", _v3(q)))
	return true

# ---- Disparo Tornado: flecha que se divide no alvo
func _cast_splitshot(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var gp: Dictionary = g.p
	var t: Vector2 = _target_point(p, float(gp.range), "densest")
	if is_nan(t.x):
		return false
	var speed: float = float(gp.speed) * c.pspeed
	for k in range(c.count):
		var dir: Vector2 = (t - p).normalized().rotated((k - (c.count - 1) * 0.5) * 0.14)
		var dist: float = p.distance_to(t)
		var hit_at: Vector2 = p + dir * dist
		sk.set_spec(c, s)
		horde.SetProjExtra(c.returns, c.ricochet)
		horde.FireProjectile(p.x, p.y, dir.x, dir.y, speed, dist / speed, gp.radius, 0, 0, 0, 0.0, 0)
		sk.later(dist / speed, _split.bind(s, c, hit_at, dir, speed))
	return true

func _split(s: Dictionary, c: Dictionary, at: Vector2, dir: Vector2, speed: float) -> void:
	var gp: Dictionary = DB.GEMS[s.gem].p
	var n: int = int(gp.split) + int(c.chain) * 2
	sk.set_spec(c, s, 0.8)
	horde.SetProjExtra(0, c.ricochet)
	for k in range(n):
		var d: Vector2 = dir.rotated(TAU * k / n + 0.3)
		horde.FireProjectile(at.x, at.y, d.x, d.y, speed * 0.9, 0.55, gp.radius, c.pierce, 0, 0, 0.0, 0)
	run.vfx.gust(at.x, at.y, dir, "air", 1.2, 0.25)

# ---- Lança Relampejante: perfura e solta raios a cada acerto
func _cast_spear(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	if horde.AliveCount() == 0:
		return false
	var gp: Dictionary = g.p
	var dir: Vector2 = run.player.facing if run.player.moving else _dir_to(p, float(gp.range))
	for k in range(c.count):
		var d: Vector2 = dir.rotated((k - (c.count - 1) * 0.5) * 0.18)
		var node: Node3D = run.vfx.scene("javelin", _v3(p, 1.1), {"yaw": atan2(d.x, d.y), "loop": true})
		if node == null:
			node = _weapon("spear", 1.6, Color(1.0, 0.95, 0.5))
		spears.append({"pos": p, "dir": d, "left": float(gp.range), "pierce": int(c.pierce), "hit": [], "node": node,
			"c": c, "s": s, "speed": float(gp.speed) * c.pspeed})
	return true

func _tick_spears(dt: float) -> void:
	for i in range(spears.size() - 1, -1, -1):
		var sp: Dictionary = spears[i]
		var step: float = float(sp.speed) * dt
		var pos: Vector2 = (sp.pos as Vector2) + (sp.dir as Vector2) * step
		sp.pos = pos
		sp.left = float(sp.left) - step
		var n: Node3D = sp.node
		if is_instance_valid(n):
			n.position = _v3(pos, 1.1)
			n.rotation.y = atan2((sp.dir as Vector2).x, (sp.dir as Vector2).y)
		var h: int = horde.FirstInCircle(pos.x, pos.y, 0.7)
		if h >= 0 and not (sp.hit as Array).has(h):
			(sp.hit as Array).append(h)
			var gp: Dictionary = DB.GEMS[sp.s.gem].p
			sk.set_spec(sp.c, sp.s)
			var pts: PackedFloat32Array = horde.ChainHit(h, float(gp.jump), int(sp.c.chain))
			var line := PackedVector2Array()
			for k in range(0, pts.size(), 2):
				line.append(Vector2(pts[k], pts[k + 1]))
			if line.size() >= 2:
				run.fx.lightning(line, DB.DMG_COLORS.lightning)
			run.vfx.scene("ember_zap", _v3(pos, 1.0))
			sp.pierce = int(sp.pierce) - 1
		if float(sp.left) <= 0.0 or int(sp.pierce) < 0 or run.arena.is_blocked(pos.x, pos.y):
			if is_instance_valid(n):
				if n.get_parent() == run.vfx:
					run.vfx.free_scene(n)
				else:
					_free(n)
			spears.remove_at(i)

# ---- Balista: morteiros de fogo
func _cast_ballista(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	if horde.AliveCount() == 0:
		return false
	var gp: Dictionary = g.p
	var mine: Array = ballistas.filter(func(x): return x.s == s)
	while mine.size() >= c.count:
		var old: Dictionary = mine.pop_front()
		_free(old.node)
		ballistas.erase(old)
	var at: Vector2 = p - run.player.facing * 1.5
	if run.arena.is_blocked(at.x, at.y):
		at = p
	var node: Node3D = _weapon("crossbow_a", 2.2, Color(0.5, 0.4, 0.3))
	node.position = _v3(at, 1.0)
	ballistas.append({"pos": at, "t": float(gp.duration) * c.dur, "rate": 0.4, "c": c, "s": s, "node": node})
	run.vfx.scene("landing", _v3(at))
	return true

func _tick_ballistas(dt: float) -> void:
	for i in range(ballistas.size() - 1, -1, -1):
		var b: Dictionary = ballistas[i]
		b.t = float(b.t) - dt
		b.rate = float(b.rate) - dt
		var gp: Dictionary = DB.GEMS[b.s.gem].p
		var c: Dictionary = b.c
		var pos: Vector2 = b.pos
		if float(b.rate) <= 0.0:
			b.rate = float(gp.rate) * c.cdscale
			var h: int = horde.RandomInRange(pos.x, pos.y, float(gp.range))
			if h >= 0:
				var tp: Vector2 = horde.GetPos(h)
				var r: float = float(gp.radius) * c.area
				var flight: float = float(gp.flight)
				run.fx.telegraph(tp.x, tp.y, r, flight, Color(1.0, 0.55, 0.2))
				(b.node as Node3D).rotation.y = atan2(-(tp - pos).y, (tp - pos).x)
				sk.later(flight, func():
					sk.area_hit(b.s, c, tp.x, tp.y, r)
					run.vfx.flip("rocket_impact", tp.x, tp.y, r * 1.8, 1.0))
		if float(b.t) <= 0.0:
			_free(b.node)
			ballistas.remove_at(i)

# ---- Granada de Gás: nuvem que explode com fogo
func _cast_gas(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var gp: Dictionary = g.p
	var any := false
	for k in range(c.count):
		var t: Vector2 = _target_point(p, float(gp.range), "densest" if k == 0 else "random")
		if is_nan(t.x):
			break
		any = true
		var r: float = float(gp.radius) * c.area
		var c2: Dictionary = c.duplicate()
		c2.poison = 1.0
		sk.later(0.35, func():
			if clouds.size() >= 10:
				_cloud_free(0)
			clouds.append({"pos": t, "r": r, "t": float(gp.duration) * c.dur, "acc": 0.0, "chk": 0.25, "age": 0.0, "c": c2, "s": s,
				"magic": run.vfx.magic("poison_circle", t.x, t.y, r, false, 1.0, true)})
			run.vfx.scene("dark_area", _v3(t)))
	return any

func _cloud_free(i: int) -> void:
	run.vfx.stop_magic(clouds[i].magic, 0.2)
	clouds.remove_at(i)

func _tick_clouds(dt: float) -> void:
	for i in range(clouds.size() - 1, -1, -1):
		var cl: Dictionary = clouds[i]
		cl.t = float(cl.t) - dt
		cl.acc = float(cl.acc) + dt
		cl.chk = float(cl.chk) - dt
		cl.age = float(cl.age) + dt
		var gp: Dictionary = DB.GEMS[cl.s.gem].p
		var pos: Vector2 = cl.pos
		if float(cl.acc) >= float(gp.tick):
			cl.acc = 0.0
			sk.set_spec(cl.c, cl.s)
			horde.HitCircle(pos.x, pos.y, cl.r)
		var ignite := false
		if cl.s.evolved == "incendiary_cloud" and float(cl.age) >= 1.0:
			ignite = true
		elif float(cl.chk) <= 0.0:
			cl.chk = 0.25
			ignite = int(horde.CountBurningInCircle(pos.x, pos.y, cl.r)) > 0
		if ignite:
			var c3: Dictionary = (cl.c as Dictionary).duplicate()
			c3.dtype = 1
			c3.poison = 0.0
			sk.area_hit(cl.s, c3, pos.x, pos.y, float(cl.r) * 1.15, float(gp.ignite))
			run.vfx.explosion("air", pos.x, pos.y, clampf(float(cl.r) / 4.0, 0.5, 1.2))
			run.vfx.flip("blast", pos.x, pos.y, float(cl.r) * 2.2, 1.0)
			run.toast("Gás em chamas!", Color(1.0, 0.55, 0.2))
			if cl.s.evolved == "incendiary_cloud":
				sk._add_zone(cl.s, c3, pos, float(cl.r), 3.0, 0.4, 0.3)
			_cloud_free(i)
			continue
		if float(cl.t) <= 0.0:
			_cloud_free(i)

# ---- Lâmina Bumerangue
func _cast_boomerang(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	if horde.AliveCount() == 0:
		return false
	var gp: Dictionary = g.p
	var dir: Vector2 = run.player.facing if run.player.moving else _dir_to(p, 14.0)
	for k in range(c.count):
		var d: Vector2 = dir.rotated((k - (c.count - 1) * 0.5) * 0.3)
		var node: Node3D = _weapon("blade", 1.3, Color(0.85, 0.85, 0.9))
		node.position = _v3(p, 1.0)
		run.vfx.add_trail(node, Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0))
		booms.append({"pos": p, "dir": d, "dist": 0.0, "phase": 0, "hold": 0.25, "acc": 0.0, "node": node, "c": c, "s": s,
			"range": float(gp.range) * (0.85 + 0.15 * c.area), "speed": float(gp.speed) * c.pspeed})
	return true

func _tick_booms(dt: float) -> void:
	for i in range(booms.size() - 1, -1, -1):
		var b: Dictionary = booms[i]
		var gp: Dictionary = DB.GEMS[b.s.gem].p
		var c: Dictionary = b.c
		var pos: Vector2 = b.pos
		var spd: float = float(b.speed)
		match int(b.phase):
			0:
				var k: float = 1.0 - float(b.dist) / float(b.range)
				var step: float = maxf(spd * maxf(k, 0.15), 2.0) * dt
				pos += (b.dir as Vector2) * step
				b.dist = float(b.dist) + step
				if float(b.dist) >= float(b.range) or run.arena.is_blocked(pos.x, pos.y):
					b.phase = 1
			1:
				b.hold = float(b.hold) - dt
				if float(b.hold) <= 0.0:
					b.phase = 2
			2:
				var to: Vector2 = run.player.pos - pos
				var step2: float = spd * 1.1 * dt
				if to.length() <= step2 + 0.5:
					_free(b.node)
					booms.remove_at(i)
					continue
				pos += to.normalized() * step2
		b.pos = pos
		b.acc = float(b.acc) + dt
		if float(b.acc) >= float(gp.tick):
			b.acc = 0.0
			sk.set_spec(c, b.s, 0.6)
			if horde.HitCircle(pos.x, pos.y, float(gp.radius) * c.area) > 0:
				sk.on_proj_hit(int(b.s.idx), pos.x, pos.y, 0, 0.0)
		var n: Node3D = b.node
		n.position = _v3(pos, 1.0)
		n.rotation.y += dt * 22.0

# ================================================================== INTELIGÊNCIA
# ---- Faísca
func _cast_spark(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	if horde.AliveCount() == 0:
		return false
	var gp: Dictionary = g.p
	var base: Vector2 = _dir_to(p, 16.0)
	for k in range(c.count):
		if sparks.size() >= 140:
			sparks.pop_front()
		var d: Vector2 = base.rotated(randf_range(-1.1, 1.1))
		sparks.append({"pos": p + d * 0.5, "dir": d, "life": float(gp.life) * c.dur, "wt": 0.0, "c": c, "s": s,
			"speed": float(gp.speed) * c.pspeed, "bounce": int(c.ricochet) + int(c.pierce), "last": -1})
	return true

func _tick_sparks(dt: float) -> void:
	for i in range(sparks.size() - 1, -1, -1):
		var sp: Dictionary = sparks[i]
		sp.life = float(sp.life) - dt
		sp.wt = float(sp.wt) - dt
		var pos: Vector2 = sp.pos
		if float(sp.wt) <= 0.0:
			sp.wt = 0.15
			var d: Vector2 = (sp.dir as Vector2).rotated(randf_range(-0.9, 0.9))
			var h: int = horde.Nearest(pos.x, pos.y, 5.0)
			if h >= 0 and h != int(sp.last):
				d = d.lerp(((horde.GetPos(h) as Vector2) - pos).normalized(), 0.45).normalized()
			sp.dir = d
		pos += (sp.dir as Vector2) * float(sp.speed) * dt
		if run.arena.is_blocked(pos.x, pos.y):
			sp.dir = -(sp.dir as Vector2)
			pos = sp.pos
		sp.pos = pos
		var hit: int = horde.FirstInCircle(pos.x, pos.y, 0.45)
		if hit >= 0 and hit != int(sp.last):
			sk.set_spec(sp.c, sp.s)
			horde.HitHandle(hit)
			sk.on_proj_hit(int(sp.s.idx), pos.x, pos.y, 3, 0.0)
			sp.last = hit
			if sp.s.evolved == "spark_swarm":
				sp.life = 1.6
				var nx: int = _next_target(pos, 7.0, [hit])
				if nx >= 0:
					sp.dir = ((horde.GetPos(nx) as Vector2) - pos).normalized()
			elif int(sp.bounce) > 0:
				sp.bounce = int(sp.bounce) - 1
			else:
				sp.life = 0.0
		if float(sp.life) <= 0.0:
			sparks.remove_at(i)

# ---- Orbe de Tempestade
func _cast_orb(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var gp: Dictionary = g.p
	var evo: bool = s.evolved == "eye_of_storm"
	var mine: Array = orbs.filter(func(x): return x.s == s)
	var cap: int = 1 if evo else c.count
	if evo and mine.size() >= 1:
		return false
	while mine.size() >= cap:
		var old: Dictionary = mine.pop_front()
		run.vfx.free_scene(old.node)
		orbs.erase(old)
	var at: Vector2 = p if evo else _target_point(p, float(gp.range), "densest")
	if is_nan(at.x):
		return false
	var node: Node3D = run.vfx.scene("ball_lightning", _v3(at, 1.6), {"loop": true})
	orbs.append({"pos": at, "t": 9999.0 if evo else float(gp.duration) * c.dur, "rate": 0.2, "age": 0.0, "node": node, "c": c, "s": s})
	return true

func _tick_orbs(dt: float) -> void:
	for i in range(orbs.size() - 1, -1, -1):
		var o: Dictionary = orbs[i]
		var gp: Dictionary = DB.GEMS[o.s.gem].p
		var c: Dictionary = o.c
		var evo: bool = o.s.evolved == "eye_of_storm"
		if evo and not (o.s.c as Dictionary).is_empty():
			c = o.s.c
		o.t = float(o.t) - dt
		o.age = float(o.age) + dt
		o.rate = float(o.rate) - dt
		var pos: Vector2 = o.pos
		if evo:
			pos = pos.lerp(run.player.pos + Vector2(0, -1.5), clampf(dt * 3.0, 0.0, 1.0))
			o.pos = pos
		var grow: float = (1.0 + minf(1.0, float(o.age) / 30.0)) if evo else 1.0
		var r: float = float(gp.radius) * c.area * grow
		if is_instance_valid(o.node):
			(o.node as Node3D).position = _v3(pos, 1.6)
		if float(o.rate) <= 0.0:
			o.rate = float(gp.rate) * c.cdscale * (0.5 if evo else 1.0)
			var h: int = horde.RandomInRange(pos.x, pos.y, r)
			if h >= 0:
				var tp: Vector2 = horde.GetPos(h)
				sk.set_spec(c, o.s)
				horde.HitHandle(h)
				run.fx.lightning(PackedVector2Array([pos, tp]), DB.DMG_COLORS.lightning, 0.12, 0.14)
				if randf() < 0.25:
					run.vfx.scene("zap", _v3(tp, 1.0))
		if float(o.t) <= 0.0:
			run.vfx.free_scene(o.node)
			orbs.remove_at(i)

# ---- Bomba de Gelo
func _cast_frostbomb(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var gp: Dictionary = g.p
	var any := false
	for k in range(c.count):
		var t: Vector2 = _target_point(p, float(gp.range), "densest" if k == 0 else "random")
		if is_nan(t.x):
			break
		any = true
		var r: float = float(gp.radius) * c.area
		var fuse: float = float(gp.fuse)
		var charge: Node3D = run.vfx.scene("ember_ice_charge", _v3(t, 0.6), {"loop": true})
		run.fx.ring(t.x, t.y, r, Color(0.5, 0.85, 1.0), fuse, 0.12)
		horde.GrassFlatten(t.x, t.y, r * 0.6, 0.5)
		sk.later(fuse, func():
			var c2: Dictionary = c.duplicate()
			c2.curse = maxf(float(c.curse), float(c.power))
			sk.area_hit(s, c2, t.x, t.y, r)
			run.vfx.free_scene(charge)
			run.vfx.scene("ice_shards", _v3(t, 0.4), {"scale": clampf(r * 0.35, 0.8, 2.4)})
			run.vfx.scene("shatter", _v3(t, 0.5))
			run.vfx.magic("frost_ripple", t.x, t.y, r, true, 0.4))
	return any

# ---- Muralha de Chamas
func _cast_flamewall(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	if horde.AliveCount() == 0:
		return false
	var gp: Dictionary = g.p
	var dir: Vector2 = _dir_to(p, 14.0)
	var center: Vector2 = p + dir * float(gp.range)
	var half: float = float(gp.length) * c.area * 0.5
	var side: Vector2 = dir.orthogonal()
	var a: Vector2 = center - side * half
	var b: Vector2 = center + side * half
	if walls.size() >= 3:
		_wall_free(0)
	var flames: Array = []
	for k in range(5):
		var q: Vector2 = a.lerp(b, (k + 0.5) / 5.0)
		var f: Node3D = run.vfx.scene("ember_flame", _v3(q), {"loop": true, "size": 1.1})
		if f != null:
			flames.append(f)
	var dur: float = float(gp.duration) * c.dur
	walls.append({"a": a, "b": b, "t": dur, "acc": 0.0, "c": c, "s": s, "flames": flames, "flip": 0.0})
	run.flamewall_t = maxf(run.flamewall_t, dur)
	run.flamewall_added = float(gp.added) * (1.0 + 0.3 * (int(c.level) - 1))
	return true

func _wall_free(i: int) -> void:
	for f in walls[i].flames:
		run.vfx.free_scene(f)
	walls.remove_at(i)

func _tick_walls(dt: float) -> void:
	for i in range(walls.size() - 1, -1, -1):
		var w: Dictionary = walls[i]
		var gp: Dictionary = DB.GEMS[w.s.gem].p
		w.t = float(w.t) - dt
		w.acc = float(w.acc) + dt
		w.flip = float(w.flip) - dt
		var a: Vector2 = w.a
		var b: Vector2 = w.b
		if float(w.acc) >= float(gp.tick):
			w.acc = 0.0
			sk.set_spec(w.c, w.s)
			horde.HitLine(a.x, a.y, b.x, b.y, float(gp.width))
			var mid: Vector2 = (a + b) * 0.5
			horde.GrassBlast(mid.x, mid.y, a.distance_to(b) * 0.5, 1)
		if (w.flames as Array).is_empty() and float(w.flip) <= 0.0:
			w.flip = 0.5
			for k in range(4):
				var q: Vector2 = a.lerp(b, randf())
				run.vfx.flip("eruption", q.x, q.y, 2.2, 0.9)
		if float(w.t) <= 0.0:
			_wall_free(i)

# ---- Contágio
func _cast_contagion(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var gp: Dictionary = g.p
	var any := false
	for k in range(c.count):
		var t: Vector2 = _target_point(p, float(gp.range), "densest" if k == 0 else "random")
		if is_nan(t.x):
			break
		any = true
		var c2: Dictionary = c.duplicate()
		c2.poison = 1.0
		c2.prolif = true
		var r: float = float(gp.radius) * c.area
		sk.area_hit(s, c2, t.x, t.y, r)
		run.vfx.magic("poison_ripple", t.x, t.y, r, true, 0.5)
		run.vfx.scene("dark_ball", _v3(t, 1.0))
	return any

# ---- Detonar Mortos
func _cast_detonate(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	var gp: Dictionary = g.p
	var any := false
	for k in range(c.count):
		var t: Vector2 = _target_point(p, float(gp.range), "densest")
		if is_nan(t.x):
			t = p
		var idx: int = _nearest_corpse(t, float(gp.range))
		if idx < 0:
			break
		any = true
		var cp: Vector2 = run.take_corpse(idx)
		_detonate_at(s, c, cp, 0)
	return any

func _nearest_corpse(at: Vector2, max_d: float) -> int:
	var best := -1
	var bd := max_d * max_d
	var corpses: Array = run.corpses
	for i in range(corpses.size()):
		var v: Vector3 = corpses[i]
		var d2: float = Vector2(v.x, v.y).distance_squared_to(at)
		if d2 < bd and run.player.pos.distance_squared_to(Vector2(v.x, v.y)) < 16.0 * 16.0:
			bd = d2
			best = i
	return best

func _detonate_at(s: Dictionary, c: Dictionary, at: Vector2, depth: int) -> void:
	var gp: Dictionary = DB.GEMS[s.gem].p
	var r: float = float(gp.radius) * c.area
	sk.area_hit(s, c, at.x, at.y, r)
	run.vfx.flip("blast", at.x, at.y, r * 1.7, 1.0)
	if depth == 0:
		run.vfx.scene("ember_blast", _v3(at), {"size": clampf(r * 0.5, 0.8, 1.8)})
	if s.evolved == "chain_pyre" and depth < 10:
		var nxt: int = _nearest_corpse(at, 4.0)
		if nxt >= 0:
			var cp: Vector2 = run.take_corpse(nxt)
			sk.later(0.15, _detonate_at.bind(s, c, cp, depth + 1))

# ---- Espíritos Furiosos
func _cast_spirits(s: Dictionary, g: Dictionary, c: Dictionary, p: Vector2) -> bool:
	if horde.AliveCount() == 0:
		return false
	var gp: Dictionary = g.p
	var life: float = float(gp.duration) * c.dur * (1.5 if c.minion_power else 1.0)
	for k in range(c.count):
		if spirits.size() >= 24:
			spirits.pop_front()
		spirits.append({"pos": p + Vector2.from_angle(randf() * TAU) * 0.8, "life": life, "h": -1, "rt": 0.0, "atk": 0.0, "c": c, "s": s})
	run.vfx.scene("ember_dark", _v3(p, 1.0))
	return true

func _tick_spirits(dt: float) -> void:
	for i in range(spirits.size() - 1, -1, -1):
		var sp: Dictionary = spirits[i]
		var gp: Dictionary = DB.GEMS[sp.s.gem].p
		var c: Dictionary = sp.c
		sp.life = float(sp.life) - dt
		sp.rt = float(sp.rt) - dt
		sp.atk = float(sp.atk) - dt
		var pos: Vector2 = sp.pos
		if float(sp.rt) <= 0.0 or not horde.IsAlive(sp.h):
			sp.rt = 0.3
			sp.h = horde.Nearest(pos.x, pos.y, 12.0)
		if int(sp.h) >= 0:
			var to: Vector2 = (horde.GetPos(sp.h) as Vector2) - pos
			if to.length() > 0.6:
				pos += to.normalized() * float(gp.speed) * dt
			elif float(sp.atk) <= 0.0:
				sp.atk = float(gp.rate)
				sk.set_spec(c, sp.s)
				horde.HitCircle(pos.x, pos.y, float(gp.radius))
		else:
			pos = pos.lerp(run.player.pos, dt * 2.0)
		sp.pos = pos
		if float(sp.life) <= 0.0:
			if c.instability:
				sk.area_hit(sp.s, c, pos.x, pos.y, 2.5, 1.5, false)
				run.vfx.flip("fire_impact", pos.x, pos.y, 3.0, 1.0)
			spirits.remove_at(i)

# ------------------------------------------------------------------ pontos brilhantes
func _draw_dots() -> void:
	var n := 0
	var t: float = run.time
	for sp in sparks:
		if n >= DOT_MAX:
			break
		var p: Vector2 = sp.pos
		var s: float = 0.32 + 0.1 * sin(t * 30.0 + n)
		_put_dot(n, p, 0.6, s, Color(1.0, 0.95, 0.45))
		n += 1
	for sp in spirits:
		if n >= DOT_MAX:
			break
		var p2: Vector2 = sp.pos
		_put_dot(n, p2, 1.2 + 0.15 * sin(t * 9.0 + n), 0.55, Color(1.0, 0.45, 0.12))
		n += 1
	dots_mm.visible_instance_count = n
	if n > 0:
		dots_mm.buffer = dots_buf

func _put_dot(i: int, p: Vector2, y: float, s: float, col: Color) -> void:
	var o := i * 16
	dots_buf[o] = s; dots_buf[o + 1] = 0; dots_buf[o + 2] = 0; dots_buf[o + 3] = p.x
	dots_buf[o + 4] = 0; dots_buf[o + 5] = s; dots_buf[o + 6] = 0; dots_buf[o + 7] = y
	dots_buf[o + 8] = 0; dots_buf[o + 9] = 0; dots_buf[o + 10] = s; dots_buf[o + 11] = p.y
	dots_buf[o + 12] = col.r * 1.6; dots_buf[o + 13] = col.g * 1.6; dots_buf[o + 14] = col.b * 1.6; dots_buf[o + 15] = 1.0
