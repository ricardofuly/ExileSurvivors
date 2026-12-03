extends RefCounted
## Perigos contra o jogador: telegrafias que explodem (círculo/faixa) e zonas persistentes (fogo, lodo).
## Regra do GDD §6.6: todo dano grande é telegrafado no chão por ≥ 0,8 s.

var run
var list: Array = []

func _init(run_ref) -> void:
	run = run_ref

## Círculo telegrafado. Se linger > 0, deixa uma zona que causa linger_dmg a cada 0,5 s.
const ELEM_COL := [Color(1.0, 0.45, 0.25), Color(1.0, 0.5, 0.15), Color(0.55, 0.85, 1.0), Color(1.0, 0.92, 0.4), Color(0.75, 0.35, 1.0)]

## Cor da telegrafia no chão pelo elemento: o jogador lê o que vem (vermelho físico, laranja fogo,
## azul gelo, amarelo raio, roxo caos).
const TEL_COL := [Color(1.0, 0.15, 0.15), Color(1.0, 0.42, 0.05), Color(0.3, 0.7, 1.0), Color(1.0, 0.85, 0.15), Color(0.7, 0.2, 1.0)]

## Efeito de impacto de um ataque de área pelo elemento (0 Físico, 1 Fogo, 2 Gelo, 3 Raio, 4 Caos).
func impact(x: float, z: float, r: float, dtype: int) -> void:
	var v = run.vfx
	match dtype:
		1:
			v.flip("eruption", x, z, r * 1.4, 1.6)
			v.flip("fire_impact", x, z, r * 1.2, 0.9)
		2:
			v.magic("frost_circle", x, z, r, true, 0.7)
			v.flip("smoke", x, z, r * 1.3, 0.8, Color(0.7, 0.9, 1.0))
		3:
			v.strike(x, z, "storm", r)
		4:
			v.strike(x, z, "void", r)
			v.flip("purple_impact", x, z, r * 1.3, 0.9)
		_:
			if r >= 3.4:
				if not v.explosion("ground", x, z, r / 4.5):
					v.flip("blast", x, z, r * 1.5, 1.2)
			else:
				v.flip("blast", x, z, r * 1.5, 1.0)
			v.flip("smoke", x, z, r * 1.2, 0.6, Color(0.75, 0.68, 0.6))
	if r >= 3.0:
		run.add_shake(0.18)

## Impacto ao longo de uma faixa (investidas, colunas, fendas): efeitos a cada ~2,6 m + tremor.
func line_impact(a: Vector2, b: Vector2, w: float, dtype: int) -> void:
	var n := clampi(int(a.distance_to(b) / 2.6) + 1, 2, 9)
	var v = run.vfx
	for k in range(n):
		var q := a.lerp(b, (k + 0.5) / n)
		match dtype:
			1:
				v.flip("eruption", q.x, q.y, w * 1.1, 1.4)
			3:
				if k % 2 == 0:
					v.strike(q.x, q.y, "storm", w * 0.6)
			4:
				v.flip("purple_impact", q.x, q.y, w * 1.2, 0.8)
			2:
				v.flip("smoke", q.x, q.y, w * 1.1, 0.7, Color(0.7, 0.9, 1.0))
			_:
				v.flip("blast", q.x, q.y, w * 0.9, 0.7)
				v.flip("smoke", q.x, q.y, w * 1.0, 0.5, Color(0.75, 0.68, 0.6))
		run.horde.GrassBlast(q.x, q.y, w * 0.6, dtype)
	run.add_shake(0.25)

func add_circle(x: float, z: float, r: float, delay: float, dmg: float, dtype: int, linger: float = 0.0, linger_dmg: float = 0.0) -> void:
	if list.size() > 120:
		return
	run.fx.telegraph(x, z, r, delay, TEL_COL[clampi(dtype, 0, 4)])
	list.append({"kind": 0, "x": x, "z": z, "r": r, "delay": delay, "dmg": dmg, "dtype": dtype,
		"linger": linger, "ldmg": linger_dmg, "tick": 0.0, "zone": 0, "slow": 1.0})

func add_line(a: Vector2, b: Vector2, width: float, delay: float, dmg: float, dtype: int) -> void:
	run.fx.telegraph_line(a, b, width, delay, TEL_COL[clampi(dtype, 0, 4)])
	list.append({"kind": 1, "a": a, "b": b, "w": width, "delay": delay, "dmg": dmg, "dtype": dtype})

## Zona imediata (sem telegrafia de impacto): fogo no chão, poça de lodo.
func add_zone(x: float, z: float, r: float, duration: float, dmg: float, dtype: int, slow: float = 1.0) -> void:
	if list.size() > 120:
		return
	var col := Color(1.0, 0.4, 0.1) if dmg > 0.0 else Color(0.3, 0.5, 0.2)
	var id: int = run.fx.zone(x, z, r, col, 0.3)
	list.append({"kind": 0, "x": x, "z": z, "r": r, "delay": -1.0, "dmg": 0.0, "dtype": dtype,
		"linger": duration, "ldmg": dmg, "tick": 0.6, "zone": id, "slow": slow})

## Área que só lentifica, sem disco (o visual é do cenário: lagoas do pântano).
func add_slow_area(x: float, z: float, r: float, slow: float) -> void:
	list.append({"kind": 0, "x": x, "z": z, "r": r, "delay": -1.0, "dmg": 0.0, "dtype": 0,
		"linger": 999999.0, "ldmg": 0.0, "tick": 0.6, "zone": 0, "slow": slow})

func clear() -> void:
	for h in list:
		if h.get("zone", 0) != 0:
			run.fx.free_zone(h.zone)
	list.clear()

func tick(dt: float) -> void:
	var p: Vector2 = run.player.pos
	var pr: float = run.player.radius
	for i in range(list.size() - 1, -1, -1):
		var h: Dictionary = list[i]
		if h.kind == 1:
			h.delay -= dt
			# amassa a grama ao longo da faixa para a telegrafia aparecer
			var la: Vector2 = h.a
			var lb: Vector2 = h.b
			var seg := int(la.distance_to(lb) / maxf(float(h.w) * 0.5, 0.5)) + 1
			for k in range(seg + 1):
				var q := la.lerp(lb, float(k) / seg)
				run.horde.GrassFlatten(q.x, q.y, float(h.w) * 0.6, 1.0)
			if h.delay <= 0.0:
				var a: Vector2 = h.a
				var b: Vector2 = h.b
				var ab := b - a
				var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
				if p.distance_to(a + ab * t) <= h.w * 0.5 + pr:
					run.player.take_hit(h.dmg, h.dtype, 2)
				line_impact(a, b, float(h.w), int(h.dtype))
				list.remove_at(i)
			continue
		if h.delay >= 0.0:
			h.delay -= dt
			run.horde.GrassFlatten(h.x, h.z, h.r, 1.0)
			if h.delay <= 0.0:
				h.delay = -1.0
				if h.dmg > 0.0:
					run.horde.GrassBlast(h.x, h.z, h.r, h.dtype)
					run.fx.ring(h.x, h.z, h.r, ELEM_COL[clampi(int(h.dtype), 0, 4)], 0.3, 0.6)
					impact(h.x, h.z, h.r, int(h.dtype))
					if p.distance_to(Vector2(h.x, h.z)) <= h.r + pr * 0.5:
						run.player.take_hit(h.dmg, h.dtype, 2)
				if h.linger > 0.0:
					h.zone = run.fx.zone(h.x, h.z, h.r, Color(1.0, 0.4, 0.1), 0.3)
					h.tick = 0.4
				else:
					list.remove_at(i)
			continue
		# zona persistente
		h.linger -= dt
		var inside: bool = p.distance_to(Vector2(h.x, h.z)) <= h.r
		if inside and h.slow < 1.0:
			run.player.slow_factor = minf(run.player.slow_factor, h.slow)
		h.tick -= dt
		if h.tick <= 0.0:
			h.tick = 0.5
			if h.ldmg > 0.0:
				run.horde.GrassBlast(h.x, h.z, h.r * 0.85, h.dtype)
			if inside and h.ldmg > 0.0:
				run.player.take_hit(h.ldmg, h.dtype, 2)
		if h.linger <= 0.0:
			run.fx.free_zone(h.zone)
			list.remove_at(i)
