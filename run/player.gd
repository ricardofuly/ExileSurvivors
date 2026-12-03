extends Node3D
## Jogador (cilindro). Na run só controla: movimento, esquiva e frascos (GDD §1.3 pilar 1, §5, §6.3).

const BASE_SPEED := 6.0
const DODGE_TIME := 0.25
const DODGE_DIST := 5.2
const BASE_DODGE_CD := 3.0
const UTIL_CD := 18.0
const KILLS_PER_CHARGE := 60

var run
var pos := Vector2.ZERO
var facing := Vector2(0, -1)
var radius := 0.5

var max_life := 100.0
var life := 100.0
var max_es := 0.0
var es := 0.0
var es_delay := 0.0
var armor := 0.0
var evasion := 0.0
var res := [0.0, 0.0, 0.0, 0.0, 0.0]   # por tipo de dano (phys não usa)
var regen := 0.0
var move_speed := BASE_SPEED
var damage_taken := 1.0

var iframes := 0.0
var dodge_cd := 0.0
var feast_cd := 0.0           ## Ascendência Banquete: no máximo 5 curas por segundo
var dodge_cd_max := BASE_DODGE_CD
var dodge_t := 0.0
var dodge_dir := Vector2.ZERO
var contact_grace := 0.0
var slow_factor := 1.0        ## reescrito a cada frame por zonas/auras

var flask_max := 3
var flask_charges := 3
var flask_heal_frac := 0.4
var flask_kill_acc := 0
var heal_pool := 0.0          ## cura do frasco aplicada ao longo de ~1 s
var util_cd := 0.0
var util_t := 0.0
var util_mods: Array = [{"stat": "move_speed", "kind": "inc", "value": 0.25}]
var util_duration := 4.0
var util_name := "Frasco de Fôlego"

var living_wall_cd := 0.0
var fragile_used := false
var second_wind := false
var dead := false
var hit_flash := 0.0
var first_apply := true

var body: MeshInstance3D
var body_mat: StandardMaterial3D
var nose: MeshInstance3D
var actor: Visuals.Actor
var moving := false
var still_t := 0.0          ## segundos parado (Estandarte)
var splash_t := 0.0
var was_flash := false
var base_color := Color.WHITE

func setup(run_ref, color: Color) -> void:
	run = run_ref
	base_color = color
	actor = Visuals.make_class_actor(GameState.chr["class"], 1.9)
	add_child(actor)
	body = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.42
	cyl.bottom_radius = 0.5
	cyl.height = 1.8
	body.mesh = cyl
	body_mat = StandardMaterial3D.new()
	body_mat.albedo_color = color
	body_mat.emission_enabled = true
	body_mat.emission = color
	body_mat.emission_energy_multiplier = 0.35
	body.material_override = body_mat
	body.position.y = 0.9
	add_child(body)
	nose = MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.22, 0.22, 0.6)
	nose.mesh = b
	var nm := StandardMaterial3D.new()
	nm.albedo_color = Color.WHITE
	nm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	nose.material_override = nm
	add_child(nose)
	if actor.ok:
		# com o modelo do herói, o cilindro vira só um disco de cor da classe no chão
		body.visible = false
		nose.visible = false
		var ring := MeshInstance3D.new()
		var tor := TorusMesh.new()
		tor.inner_radius = 0.5
		tor.outer_radius = 0.6
		ring.mesh = tor
		var rm := StandardMaterial3D.new()
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rm.albedo_color = color
		ring.material_override = rm
		ring.position.y = 0.05
		ring.scale.y = 0.2
		add_child(ring)
	var light := OmniLight3D.new()
	light.position.y = 3.0
	light.omni_range = 13.0
	light.light_energy = 1.4
	light.light_color = Color(1.0, 0.95, 0.85)
	add_child(light)
	# frasco utilitário equipado (item com "flask_mods")
	var f2 = GameState.chr.equipment.get("flask2")
	if f2 != null and f2.has("flask_mods") and (f2.flask_mods as Array).size() > 0:
		util_mods = f2.flask_mods
		util_duration = float(f2.get("flask_duration", 5.0))
		util_name = Items.item_name(f2)

func apply_stats(sb: StatBlock) -> void:
	var old_max := max_life
	max_life = maxf(1.0, sb.val("life", 100.0))
	max_es = maxf(0.0, sb.val("es", 0.0))
	if sb.has_flag("ks_chaos_inoc"):
		max_es += max_life * 0.5                      # Inoculação do Caos: metade da Vida vira ES
		max_life = 1.0
	if first_apply:
		life = max_life
		es = max_es
		first_apply = false
	elif max_life > old_max:
		life += max_life - old_max
	life = minf(life, max_life)
	es = minf(es, max_es)
	armor = sb.val("armor", 0.0)
	evasion = minf(60.0, sb.val("evasion", 0.0))
	if sb.has_flag("ks_iron_reflexes"):
		armor += sb.val("evasion", 0.0) * 20.0      # Reflexos de Ferro: esquiva vira armadura
		evasion = 0.0
	var ra := sb.f("res_all")
	res[1] = minf(75.0, sb.f("res_fire") + ra)
	res[2] = minf(75.0, sb.f("res_cold") + ra)
	res[3] = minf(75.0, sb.f("res_lightning") + ra)
	res[4] = minf(75.0, sb.f("res_chaos") + ra)
	regen = sb.val("life_regen", 0.0) + max_life * sb.f("life_regen_pct") * 0.01 * sb.m("life_regen")
	if sb.has_flag("ks_blood_pact"):
		regen = 0.0
	move_speed = BASE_SPEED * maxf(0.3, 1.0 + sb.i("move_speed"))
	dodge_cd_max = BASE_DODGE_CD / maxf(0.4, 1.0 + sb.i("dodge_cd")) * (1.0 + float(run.effects.get("dodge_cd", 0.0)))
	flask_max = 3 + int(sb.f("flask_charges"))
	flask_charges = mini(flask_charges, flask_max)
	flask_heal_frac = 0.4 * maxf(0.2, 1.0 + sb.i("flask_heal"))
	damage_taken = sb.m("damage_taken")

func tick(dt: float, input: Vector2, want_dodge: bool, want_flask: bool, want_util: bool) -> void:
	if dead:
		return
	iframes = maxf(0.0, iframes - dt)
	dodge_cd = maxf(0.0, dodge_cd - dt)
	feast_cd = maxf(0.0, feast_cd - dt)
	contact_grace = maxf(0.0, contact_grace - dt)
	living_wall_cd = maxf(0.0, living_wall_cd - dt)
	hit_flash = maxf(0.0, hit_flash - dt)
	util_cd = maxf(0.0, util_cd - dt)

	moving = input.length() > 0.1
	still_t = 0.0 if moving else still_t + dt
	if moving and not run.arena.ponds.is_empty():
		splash_t -= dt
		if splash_t <= 0.0:
			splash_t = 0.3
			for pd in run.arena.ponds:
				if pos.distance_to(Vector2(pd.x, pd.z)) < float(pd.r):
					run.vfx.scene("splash", Vector3(pos.x, 0.05, pos.y))
					Sound.sfx("splash")
					break
	if moving:
		facing = input.normalized()

	if want_dodge and dodge_cd <= 0.0 and dodge_t <= 0.0 and not run.sb.has_flag("ks_unwavering"):
		var ifr: float = maxf(0.0, 1.0 + run.sb.i("dodge_iframes"))   # Passos do Sem-Rosto: −100%
		if run.skills.items.has_type("rift"):
			# Passos do Sem-Rosto (GDD §9.8): a esquiva vira um salto e abre a Fenda do Vazio na partida
			var from := pos
			pos = run.arena.move_circle(pos, facing * run.skills.items.rift_jump(), radius)
			dodge_cd = dodge_cd_max
			iframes = maxf(iframes, 0.1 * ifr)
			run.vfx.scene("dash", Vector3(from.x, 0.05, from.y), {"yaw": atan2(facing.x, facing.y)})
			run.skills.on_dodge()
			run.skills.items.on_rift(from, pos)
		else:
			dodge_t = DODGE_TIME
			Sound.sfx("dodge")
			dodge_dir = facing
			dodge_cd = dodge_cd_max
			iframes = maxf(iframes, (DODGE_TIME + 0.05) * ifr)
			run.vfx.gust(pos.x, pos.y, dodge_dir, "air", 1.5, 0.3)
			run.vfx.scene("dash", Vector3(pos.x, 0.05, pos.y), {"yaw": atan2(dodge_dir.x, dodge_dir.y)})
			run.skills.on_dodge()

	var vel := Vector2.ZERO
	if dodge_t > 0.0:
		dodge_t -= dt
		vel = dodge_dir * (DODGE_DIST / DODGE_TIME)
	else:
		vel = input.limit_length(1.0) * move_speed * slow_factor
	slow_factor = 1.0
	pos = run.arena.move_circle(pos, vel * dt, radius)

	# regeneração / escudo
	if regen > 0.0 and life < max_life:
		life = minf(max_life, life + regen * dt)
	if heal_pool > 0.0:
		var h := minf(heal_pool, max_life * flask_heal_frac * dt / 0.8)
		heal_pool -= h
		life = minf(max_life, life + h)
	if max_es > 0.0:
		if es_delay > 0.0:
			es_delay -= dt
		elif es < max_es:
			es = minf(max_es, es + max_es * 0.3 * dt)

	if want_flask and flask_charges > 0 and life < max_life and not dead:
		flask_charges -= 1
		heal_pool += max_life * flask_heal_frac
		run.fx.ring(pos.x, pos.y, 1.6, Color(0.9, 0.2, 0.25), 0.4, 0.2)
		run.vfx.magic("blood_ripple", pos.x, pos.y, 1.8, true, 0.5)
	if want_util and util_cd <= 0.0 and not run.sb.has_flag("ks_oasis"):
		util_cd = UTIL_CD
		util_t = util_duration
		run.set_temp_mods(util_mods)
		run.fx.ring(pos.x, pos.y, 1.8, Color(0.4, 0.8, 1.0), 0.4, 0.2)
		run.vfx.magic("frost_ripple", pos.x, pos.y, 2.0, true, 0.5)
	if util_t > 0.0:
		util_t -= dt
		if util_t <= 0.0:
			run.set_temp_mods([])

	# visual
	position = Vector3(pos.x, 0.0, pos.y)
	if actor.ok:
		actor.face(facing, dt * 16.0)
		if dodge_t > 0.0:
			actor.play("dash_a", 1.6, 0.05)
		elif moving:
			actor.play("run_a", move_speed * slow_factor / BASE_SPEED * 1.15)
		else:
			actor.play("idle_a")
		if hit_flash > 0.0 and not was_flash:
			actor.set_overlay(Color(1.0, 0.15, 0.15, 0.45))
		elif hit_flash <= 0.0 and was_flash:
			actor.set_overlay(Color(0, 0, 0, 0))
		was_flash = hit_flash > 0.0
	nose.position = Vector3(facing.x * 0.55, 1.3, facing.y * 0.55)
	nose.rotation.y = -atan2(facing.y, facing.x) + PI * 0.5
	var squash := 0.55 if dodge_t > 0.0 else 1.0
	body.scale = Vector3(1.0, squash, 1.0)
	body.position.y = 0.9 * squash
	if hit_flash > 0.0:
		body_mat.albedo_color = Color(1, 0.25, 0.25)
		body_mat.emission = Color(1, 0.2, 0.2)
	elif iframes > 0.0:
		body_mat.albedo_color = Color(1, 1, 1)
		body_mat.emission = Color(0.8, 0.9, 1.0)
	else:
		body_mat.albedo_color = base_color
		body_mat.emission = base_color

func heal(amount: float) -> void:
	if not dead:
		life = minf(max_life, life + amount)

func on_kill() -> void:
	if run.sb.has_flag("asc_feast") and feast_cd <= 0.0 and not dead:
		feast_cd = 0.2
		life = minf(max_life, life + max_life * 0.01)
	if run.effects.has("no_flask"):
		return
	flask_kill_acc += 1
	if flask_kill_acc >= KILLS_PER_CHARGE:
		flask_kill_acc = 0
		if flask_charges < flask_max:
			flask_charges += 1

## kind: 0 contato, 1 projétil, 2 explosão/telegrafia, 3 reflexo
func take_hit(dmg: float, dtype: int, kind: int) -> void:
	if dead or iframes > 0.0 or run.invulnerable:
		return
	if dtype == 4 and run.sb.has_flag("ks_chaos_inoc"):
		return                                        # Inoculação do Caos: imune a Caos
	if kind == 0:
		if contact_grace > 0.0:
			return
		contact_grace = 0.22
	if run.sb.has_flag("ks_fragile_immortal") and not fragile_used:
		fragile_used = true
		run.fx.text(pos.x, pos.y, "Imortal Frágil!", Color(0.9, 0.9, 1.0), 1.1, 1.0)
		run.vfx.scene("parry", Vector3(pos.x, 1.2, pos.y))
		return
	if run.sb.has_flag("asc_living_wall") and living_wall_cd <= 0.0:
		living_wall_cd = 8.0
		run.fx.text(pos.x, pos.y, "Muralha Viva", Color(0.8, 0.8, 0.9), 1.0, 0.8)
		run.vfx.scene("shield_block", Vector3(pos.x, 1.0, pos.y))
		return
	if kind != 2 and randf() * 100.0 < evasion:
		run.fx.text(pos.x, pos.y, "esquivou", Color(0.7, 1.0, 0.7), 0.8, 0.5)
		return
	run.skills.on_hit_taken(dmg * float(run.enemy_dmg_mult))   # Represália de Pedra: dano antes da Armadura
	var d: float = dmg * float(run.enemy_dmg_mult)
	if run.banner_inside:
		d *= 0.85
	if dtype == 0:
		d *= 1.0 - armor / (armor + 10.0 * d + 0.001)
	else:
		d *= 1.0 - res[dtype] * 0.01
	d *= damage_taken
	if fragile_used:
		d *= 1.15
	if d <= 0.0:
		return
	Sound.sfx("player_hurt", 1.0, clampf(d / maxf(max_life, 1.0) * 30.0 - 6.0, -6.0, 4.0))
	es_delay = 4.0
	if es > 0.0:
		var absorbed := minf(es, d)
		es -= absorbed
		d -= absorbed
	if d > 0.0:
		life -= d
		hit_flash = 0.15
		run.on_player_damaged(d)
	if life <= 0.0:
		if second_wind:
			second_wind = false
			life = max_life * 0.5
			iframes = 2.0
			run.fx.ring(pos.x, pos.y, 8.0, Color(1, 1, 0.6), 0.6)
			run.banner("Segundo Fôlego!", Color(1, 1, 0.6))
			return
		life = 0.0
		dead = true
		if actor.ok:
			actor.set_overlay(Color(0, 0, 0, 0))
			actor.play("collapse_a", 1.0, 0.05)
		run.on_player_death()
