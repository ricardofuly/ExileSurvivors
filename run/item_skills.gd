extends Node3D
## Habilidades de Item (GDD §9.8): skills dadas por Únicos de Habilidade e disparadas por uma ação do
## jogador — levar dano, coletar XP, matar perto, o tempo passar ou esquivar.
## Cada slot usa o formato de slot de run/skills.gd (mais "item_skill"), então calc() resolve suportes,
## dano, área e ciclo igual às gemas; ItemDB.ITEM_SKILLS tem o mesmo formato de DB.GEMS.
## Ganchos: skills.gd (tick, on_dodge e os on_* abaixo), run.gd (_on_death, coleta de XP), player.gd
## (take_hit e a esquiva-teleporte da Fenda do Vazio).

const SLOT_BASE := 8          ## índice de dano por skill na simulação (gemas usam 0..5)
const ORBIT_R := 1.7
const SOUL_COLOR := Color(0.72, 0.45, 1.0)
const LEECH_COLOR := Color(0.45, 0.75, 0.25)
const BEAM_COLOR := Color(1.0, 0.62, 0.22)

var sk                         ## run/skills.gd
var run
var horde
var slots: Array = []
var _decoy_on := false
var _orb_mesh: SphereMesh
var _beam_mesh: BoxMesh

func setup(skills_ref) -> void:
	sk = skills_ref
	run = sk.run
	horde = sk.horde
	_orb_mesh = SphereMesh.new()
	_orb_mesh.radial_segments = 8
	_orb_mesh.rings = 4
	_beam_mesh = BoxMesh.new()

func add(skill_id: String, supports: Array, sockets: int, quality: int) -> Dictionary:
	var s := {
		"idx": SLOT_BASE + slots.size(), "gem": "", "item_skill": skill_id, "level": 1, "supports": supports.duplicate(),
		"absorbed": [], "sockets": sockets, "quality": quality, "evolved": "", "cd": 0.0, "casts": 0, "c": {},
		"c_t": 0.0, "charge": 0.0, "st": {},
	}
	slots.append(s)
	return s

func def(s: Dictionary) -> Dictionary:
	return ItemDB.ITEM_SKILLS[s.item_skill]

func has_type(t: String) -> bool:
	for s in slots:
		if def(s).type == t:
			return true
	return false

func awakened(s: Dictionary) -> bool:
	return sk.eff_level(s) >= 8

## Snapshot de calc() renovado a cada 0,5 s (suportes, dano, área, ciclo).
func _c(s: Dictionary) -> Dictionary:
	if s.c.is_empty() or float(s.c_t) <= 0.0:
		s.c = sk.calc(s)
		s.c_t = 0.5
	return s.c

func _orb(color: Color, size: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _orb_mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 1.4
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.scale = Vector3.ONE * size
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

# ================================================================== ganchos
func tick(dt: float) -> void:
	var lv := clampi(1 + int(run.level) / 5, 1, 8)
	for s in slots:
		s.level = lv
		s.cd = maxf(0.0, float(s.cd) - dt)
		s.c_t = float(s.c_t) - dt
		match def(s).type:
			"reprisal": pass
			"brood": _tick_brood(s, dt)
			"souls": _tick_souls(s, dt)
			"beacon": _tick_beacon(s, dt)
			"rift": _tick_rift(s, dt)
	_update_decoy()

## Dano bruto recebido pelo jogador (depois da esquiva por Evasão, antes da Armadura).
func on_hit_taken(raw: float) -> void:
	for s in slots:
		if def(s).type == "reprisal":
			_add_rancor(s, raw)

func on_xp_collected() -> void:
	for s in slots:
		if def(s).type == "brood":
			_feed_brood(s)

func on_enemy_death(x: float, z: float) -> void:
	for s in slots:
		if def(s).type == "souls":
			_archive_soul(s, Vector2(x, z))

## Esquiva-teleporte (player.gd): abre a fenda em `from` (e em `to`, desperta).
func on_rift(from: Vector2, to: Vector2) -> void:
	for s in slots:
		if def(s).type == "rift":
			_open_rift(s, from, 1.0)
			if awakened(s):
				_open_rift(s, to, 0.5)

func rift_jump() -> float:
	return float(ItemDB.ITEM_SKILLS.void_rift.p.jump)

# ================================================================== 1. Represália de Pedra
func _add_rancor(s: Dictionary, raw: float) -> void:
	var g := def(s)
	var need: float = float(g.p.threshold) * float(run.player.max_life)
	s.st["rancor"] = float(s.st.get("rancor", 0.0)) + raw
	s.charge = clampf(float(s.st.rancor) / need, 0.0, 1.0)
	if float(s.st.rancor) >= need and float(s.cd) <= 0.0:
		s.st.rancor = minf(float(s.st.rancor) - need, need * 0.5)
		var c := _c(s)
		s.cd = float(g.cd) * float(c.cdscale)
		s.casts = int(s.casts) + 1
		_reprisal_ring(s, 1.0, 1.0)
		if awakened(s):
			sk.later(0.4, _reprisal_ring.bind(s, 2.0, 1.0))
		for k in range(int(c.echo)):
			sk.later(0.3 * (k + 1), _reprisal_ring.bind(s, 1.0, 0.9))
		s.charge = clampf(float(s.st.rancor) / need, 0.0, 1.0)

func _reprisal_ring(s: Dictionary, reach: float, mult: float) -> void:
	if run.player.dead:
		return
	var g := def(s)
	var gp: Dictionary = g.p
	var c: Dictionary = _c(s).duplicate()
	var lv: int = sk.eff_level(s)
	# +1 de dano por cada 25 de Armadura, crescendo com o nível como o dano base
	c.dmg = float(c.dmg) + float(run.player.armor) / float(gp.armor_per) * (1.0 + DB.GEM_LEVEL_DMG * (lv - 1))
	c.knock = maxf(float(c.knock), 5.0)
	var p: Vector2 = run.player.pos
	sk.set_spec(c, s, mult)
	horde.SetProjExtra(c.returns, c.ricochet)
	var n: int = c.count
	var off := randf() * TAU
	for k in range(n):
		var d := Vector2.from_angle(off + TAU * k / n)
		horde.FireProjectile(p.x + d.x * 0.6, p.y + d.y * 0.6, d.x, d.y, float(gp.speed) * float(c.pspeed), float(gp.life) * reach,
			float(gp.radius), int(c.pierce), int(c.chain), int(c.fork), 0.0, 0)
	run.fx.ring(p.x, p.y, 2.2 * reach, Color(0.78, 0.72, 0.6), 0.35, 0.4)
	run.vfx.scene("earth_spike", Vector3(p.x, 0, p.y), {"scale": 0.9 * reach})

# ================================================================== 2. Ninhada
func _feed_brood(s: Dictionary) -> void:
	var g := def(s)
	s.st["orbs"] = int(s.st.get("orbs", 0)) + 1
	s.charge = float(s.st.orbs) / float(g.p.per)
	if int(s.st.orbs) < int(g.p.per):
		return
	s.st.orbs = 0
	s.charge = 0.0
	s.casts = int(s.casts) + 1
	s.st["broods"] = int(s.st.get("broods", 0)) + 1
	var c := _c(s)
	var p: Vector2 = run.player.pos
	for k in range(int(c.count)):
		_spawn_leech(s, p + Vector2.from_angle(randf() * TAU) * 0.8)
	if awakened(s) and int(s.st.broods) % 3 == 0:
		var mp: Vector2 = p + run.player.facing * 2.0
		var node := _orb(LEECH_COLOR.darkened(0.2), 0.9)
		node.position = Vector3(mp.x, 0.45, mp.y)
		var mothers: Array = s.st.get("mothers", [])
		mothers.append({"pos": mp, "t": 4.0 * float(c.dur), "node": node})
		s.st["mothers"] = mothers
		run.fx.text(mp.x, mp.y, "Sanguessuga-Mãe", LEECH_COLOR, 0.9, 0.9)
	run.fx.ring(p.x, p.y, 1.4, LEECH_COLOR, 0.3, 0.35)

func _spawn_leech(s: Dictionary, at: Vector2) -> void:
	var g := def(s)
	var leeches: Array = s.st.get("leeches", [])
	if leeches.size() >= int(g.p.max):
		return
	var c := _c(s)
	var life := float(g.p.life) * float(c.dur) * (1.5 if c.minion_power else 1.0)
	var node := _orb(LEECH_COLOR, 0.42)
	node.position = Vector3(at.x, 0.3, at.y)
	leeches.append({"target": horde.Nearest(at.x, at.y, float(g.p.range)), "t": life, "pos": at, "node": node, "tick": 0.0})
	s.st["leeches"] = leeches

func _tick_brood(s: Dictionary, dt: float) -> void:
	var g := def(s)
	var leeches: Array = s.st.get("leeches", [])
	if leeches.is_empty() and (s.st.get("mothers", []) as Array).is_empty():
		return
	var c: Dictionary = _c(s).duplicate()
	c.chill = true
	for i in range(leeches.size() - 1, -1, -1):
		var l: Dictionary = leeches[i]
		l.t = float(l.t) - dt
		if not horde.IsAlive(int(l.target)):
			l.target = horde.Nearest((l.pos as Vector2).x, (l.pos as Vector2).y, 6.0)
		if int(l.target) < 0 or float(l.t) <= 0.0:
			_pop_leech(s, c, l)
			leeches.remove_at(i)
			continue
		var tp: Vector2 = horde.GetPos(int(l.target))
		l.pos = (l.pos as Vector2).lerp(tp, minf(1.0, dt * 10.0))
		(l.node as Node3D).position = Vector3((l.pos as Vector2).x, 0.55, (l.pos as Vector2).y)
		l.tick = float(l.tick) - dt
		if float(l.tick) <= 0.0 and (l.pos as Vector2).distance_to(tp) < 1.2:
			l.tick = float(g.cd)
			sk.set_spec(c, s, float(g.cd))          # dmg é por segundo
			horde.HitHandle(int(l.target))
	var mothers: Array = s.st.get("mothers", [])
	for i in range(mothers.size() - 1, -1, -1):
		var m: Dictionary = mothers[i]
		m.t = float(m.t) - dt
		if float(m.t) <= 0.0:
			for k in range(3):
				_spawn_leech(s, (m.pos as Vector2) + Vector2.from_angle(TAU * k / 3.0) * 0.6)
			_pop_leech(s, c, m)
			mothers.remove_at(i)

func _pop_leech(s: Dictionary, c: Dictionary, l: Dictionary) -> void:
	var g := def(s)
	var at: Vector2 = l.pos
	var boom := 1.6 if c.instability else 1.0
	var r := float(g.p.pop_r) * float(c.area) * boom
	sk.area_hit(s, c, at.x, at.y, r, float(g.p.pop) / maxf(0.01, float(g.dmg)) * boom)
	run.fx.ring(at.x, at.y, r, LEECH_COLOR, 0.25, 0.4)
	if is_instance_valid(l.node):
		(l.node as Node).queue_free()

# ================================================================== 3. Almas Arquivadas
func _soul_max(s: Dictionary) -> int:
	return 16 if awakened(s) else int(def(s).p.max)

func _archive_soul(s: Dictionary, at: Vector2) -> void:
	var souls: Array = s.st.get("souls", [])
	if souls.size() >= _soul_max(s) or at.distance_to(run.player.pos) > float(def(s).p.range) * float(_c(s).area):
		return
	var node := _orb(SOUL_COLOR, 0.32)
	node.position = Vector3(at.x, 1.0, at.y)
	souls.append({"node": node})
	s.st["souls"] = souls
	s.charge = float(souls.size()) / float(_soul_max(s))

func _tick_souls(s: Dictionary, dt: float) -> void:
	var g := def(s)
	var souls: Array = s.st.get("souls", [])
	var c := _c(s)
	var p: Vector2 = run.player.pos
	s.st["spin"] = float(s.st.get("spin", 0.0)) + dt * 2.2
	for k in range(souls.size()):
		var a := float(s.st.spin) + TAU * k / maxf(1.0, souls.size())
		var target := Vector3(p.x + cos(a) * ORBIT_R, 1.1 + 0.15 * sin(a * 2.0), p.y + sin(a) * ORBIT_R)
		var n3: Node3D = souls[k].node
		n3.position = n3.position.lerp(target, minf(1.0, dt * 8.0))
	if awakened(s) and not souls.is_empty():
		s.st["touch"] = float(s.st.get("touch", 0.0)) - dt
		if float(s.st.touch) <= 0.0:
			s.st.touch = 0.4
			for sl in souls:
				var q: Vector3 = (sl.node as Node3D).position
				sk.area_hit(s, c, q.x, q.z, 0.7, 0.3, false)
	if float(s.cd) > 0.0 or souls.is_empty():
		return
	var h: int = horde.Strongest(p.x, p.y, 22.0, false)
	if h < 0:
		h = horde.Nearest(p.x, p.y, 18.0)
	if h < 0:
		s.cd = 0.5
		return
	var full := souls.size() >= int(g.p.max)
	var cc: Dictionary = c.duplicate()
	var mult := 1.5 if full else 1.0
	sk.set_spec(cc, s, mult)
	horde.SetProjExtra(cc.returns, cc.ricochet)
	var tp: Vector2 = horde.GetPos(h)
	var extra := int(cc.count) - 1
	for sl in souls:
		var q3: Vector3 = (sl.node as Node3D).position
		var from := Vector2(q3.x, q3.z)
		var d := (tp - from).normalized()
		if d == Vector2.ZERO:
			d = Vector2(0, -1)
		for e in range(1 + maxi(0, extra)):
			var de := d.rotated((e - extra * 0.5) * 0.18)
			horde.FireProjectile(from.x, from.y, de.x, de.y, float(g.p.speed) * float(cc.pspeed), float(g.p.life), float(g.p.radius),
				99 if full else int(cc.pierce), int(cc.chain), int(cc.fork), 0.0, 0)
		(sl.node as Node).queue_free()
	if full:
		run.fx.text(p.x, p.y, "Página Final", SOUL_COLOR, 1.0, 0.9)
	run.vfx.flip("purple_impact", p.x, p.y, 1.6, 1.2)
	s.st.souls = []
	s.charge = 0.0
	s.casts = int(s.casts) + 1
	s.cd = float(g.cd) * float(c.cdscale)

# ================================================================== 4. Farol das Cinzas
func _beam_node(s: Dictionary, key: String) -> Node3D:
	if s.st.has(key) and is_instance_valid(s.st[key]):
		return s.st[key]
	var pivot := Node3D.new()
	add_child(pivot)
	var mi := MeshInstance3D.new()
	mi.mesh = _beam_mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(BEAM_COLOR.r, BEAM_COLOR.g, BEAM_COLOR.b, 0.55)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.name = "beam"
	pivot.add_child(mi)
	var light := SpotLight3D.new()
	light.light_color = BEAM_COLOR
	light.light_energy = 1.4
	light.spot_angle = 9.0
	light.position = Vector3(0, 1.6, 0)
	light.name = "light"
	pivot.add_child(light)
	s.st[key] = pivot
	return pivot

func _tick_beacon(s: Dictionary, dt: float) -> void:
	var g := def(s)
	var c := _c(s)
	var L: float = float(g.p.length) * float(c.area)
	var W: float = float(g.p.width) * sqrt(float(c.area))
	var period: float = maxf(0.8, float(g.cd) * float(c.cdscale))
	var a0: float = float(s.st.get("angle", 0.0))
	var a1 := a0 + TAU / period * dt
	s.st["angle"] = a1
	s.charge = fposmod(a1, TAU) / TAU
	var p: Vector2 = run.player.pos
	var beams := [0.0, PI] if awakened(s) else [0.0]
	for bi in range(2):
		var key := "beam%d" % bi
		if bi >= beams.size():
			if s.st.has(key) and is_instance_valid(s.st[key]):
				(s.st[key] as Node3D).visible = false
			continue
		var pv := _beam_node(s, key)
		pv.visible = true
		var ang: float = a1 + float(beams[bi])
		var dir := Vector2.from_angle(ang)
		pv.position = Vector3(p.x, 0.0, p.y)
		pv.rotation.y = -ang + PI * 0.5
		var mi: MeshInstance3D = pv.get_node("beam")
		_beam_mesh.size = Vector3(W * 0.6, 0.06, L)
		mi.position = Vector3(0, 0.9, L * 0.5)
		var light: SpotLight3D = pv.get_node("light")
		light.spot_range = L + 2.0
		light.rotation = Vector3(0, PI, 0)
	# acerto: a fatia varrida desde o último acerto (cada inimigo é queimado uma vez por volta)
	s.st["swept"] = float(s.st.get("swept", 0.0)) + (a1 - a0)
	s.st["hit_t"] = float(s.st.get("hit_t", 0.0)) - dt
	if float(s.st.hit_t) > 0.0:
		return
	s.st.hit_t = 0.1
	var swept: float = s.st.swept
	s.st.swept = 0.0
	var cc: Dictionary = c.duplicate()
	cc.curse = maxf(float(cc.curse), float(g.p.exposed))
	var half := swept * 0.5 + atan2(W * 0.5, L)
	for b in beams:
		var mid := a1 - swept * 0.5 + float(b)
		var d := Vector2.from_angle(mid)
		sk.set_spec(cc, s)
		horde.HitCone(p.x, p.y, d.x, d.y, L, cos(minf(half, PI * 0.5)))
	s.casts = int(s.casts) + 1

# ================================================================== 5. Fenda do Vazio
func _open_rift(s: Dictionary, at: Vector2, scale_: float) -> void:
	var g := def(s)
	var c := _c(s)
	var r := float(g.p.radius) * float(c.area) * scale_
	var rifts: Array = s.st.get("rifts", [])
	rifts.append({"pos": at, "r": r, "t": float(g.p.pull) * float(c.dur), "mult": scale_, "zone": run.fx.zone(at.x, at.y, r, SOUL_COLOR.darkened(0.3), 0.3)})
	s.st["rifts"] = rifts
	run.vfx.scene("dark_area", Vector3(at.x, 0.05, at.y), {"scale": r * 0.5})
	s.casts = int(s.casts) + 1

func _tick_rift(s: Dictionary, dt: float) -> void:
	var rifts: Array = s.st.get("rifts", [])
	s.charge = 1.0 - clampf(float(run.player.dodge_cd) / maxf(0.1, float(run.player.dodge_cd_max)), 0.0, 1.0)
	for i in range(rifts.size() - 1, -1, -1):
		var rf: Dictionary = rifts[i]
		rf.t = float(rf.t) - dt
		if float(rf.t) > 0.0:
			continue
		var c := _c(s)
		var at: Vector2 = rf.pos
		_collapse(s, at, float(rf.r), float(rf.mult))
		for k in range(int(c.echo)):
			sk.later(0.35 * (k + 1), _collapse.bind(s, at, float(rf.r), float(rf.mult) * 0.9))
		run.fx.free_zone(int(rf.zone))
		rifts.remove_at(i)

func _collapse(s: Dictionary, at: Vector2, r: float, mult: float) -> void:
	sk.area_hit(s, _c(s), at.x, at.y, r, mult)
	run.fx.ring(at.x, at.y, r, SOUL_COLOR, 0.35, 0.45)
	run.vfx.flip("purple_impact", at.x, at.y, r * 1.2, 0.8)

# ================================================================== chamariz (Fenda e Sanguessuga-Mãe)
## A simulação tem um chamariz só (o Golem também usa): a fenda mais nova tem prioridade, depois a Mãe.
func _update_decoy() -> void:
	var want := false
	var at := Vector2.ZERO
	var r := 0.0
	for s in slots:
		var rifts: Array = s.st.get("rifts", [])
		if not rifts.is_empty():
			var rf: Dictionary = rifts[rifts.size() - 1]
			want = true
			at = rf.pos
			r = float(rf.r) * 2.2
		elif not want:
			var mothers: Array = s.st.get("mothers", [])
			if not mothers.is_empty():
				var m: Dictionary = mothers[mothers.size() - 1]
				want = true
				at = m.pos
				r = 7.0
	if want:
		horde.SetDecoy(at.x, at.y, r, true)
		_decoy_on = true
	elif _decoy_on:
		horde.SetDecoy(0, 0, 0, false)
		_decoy_on = false

## Texto curto do estado para o HUD (abaixo do nome).
func status_text(s: Dictionary) -> String:
	match def(s).type:
		"reprisal": return "Rancor %d%%" % int(float(s.charge) * 100.0)
		"brood": return "Ventre %d/%d" % [int(s.st.get("orbs", 0)), int(def(s).p.per)]
		"souls": return "Almas %d/%d" % [(s.st.get("souls", []) as Array).size(), _soul_max(s)]
		"beacon": return "Farol girando"
		"rift": return "Fenda pronta" if float(s.charge) >= 1.0 else "Fenda recarregando"
	return ""
