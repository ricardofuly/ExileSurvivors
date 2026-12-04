extends Node3D
## A RUN (GDD §3–4): 12 minutos de survivors-like. Orquestra tudo num único tick ordenado:
## jogador → horda (C#) → eventos → skills → diretor → perigos → coleta → FX → HUD.

const F_NODROP := 16384
const CAM_PITCH := 57.0
const CAM_DIST := 31.0
const STEP := 1.0 / 30.0

var cfg: Dictionary = {}
var ui_theme: Theme

var horde: Node3D
var arena: Node3D
var fx: Node3D
var vfx: Node3D
var player: Node3D
var skills: Node3D
var director
var hazards
var cards
var hud: CanvasLayer
var camera: Camera3D
var sun: DirectionalLight3D

var sb: StatBlock = StatBlock.new()
var rng := RandomNumberGenerator.new()
var mode := "map"
var time := 0.0
var tier := 1
var curse := 0.0
var key_stats := {"qty": 0.0, "rar": 0.0, "pack": 0.0, "effects": {}}
var effects: Dictionary = {}
var biome: Dictionary = {}
var horde_scale := 1.0
var max_alive := 4000

var level := 1
var xp := 0.0
var pending_levels := 0
var boons := {}
var altar_taken: Array = []
var altar_specials := {}
var banished := {}
var rerolls := 2
var banishes := 2
var current_cards: Array = []
var temp_mods: Array = []
## Santuários (P2): bênção temporária ativa (mods, segundos restantes, id).
var shrine_mods: Array = []
## Métricas (core/metrics.gd): cartas oferecidas (id -> vezes) e escolhidas nesta run.
var offers := {}
var picks: Array = []
var shrine_t := 0.0
var shrine_id := ""
const SHRINES := {
	"furia": {"name": "Santuário da Fúria", "color": Color(1.0, 0.36, 0.3), "dur": 30.0, "desc": "+50% de dano por 30 s",
		"mods": [{"stat": "damage", "kind": "inc", "value": 0.5}]},
	"celeridade": {"name": "Santuário da Celeridade", "color": Color(0.35, 0.9, 1.0), "dur": 30.0, "desc": "+30% de movimento e de ciclo por 30 s",
		"mods": [{"stat": "move_speed", "kind": "inc", "value": 0.3}, {"stat": "cooldown", "kind": "inc", "value": 0.3}]},
	"ima": {"name": "Santuário do Ímã", "color": Color(0.45, 1.0, 0.55), "dur": 30.0, "desc": "Puxa todo o XP do mapa e dá um ímã enorme por 30 s",
		"mods": [{"stat": "magnet", "kind": "inc", "value": 2.0}]},
	"protecao": {"name": "Santuário da Proteção", "color": Color(1.0, 0.82, 0.35), "dur": 30.0, "desc": "+80 de Armadura e regeneração por 30 s",
		"mods": [{"stat": "armor", "kind": "flat", "value": 80.0}, {"stat": "life_regen_pct", "kind": "flat", "value": 2.0}]},
	"fortuna": {"name": "Santuário da Fortuna", "color": Color(0.8, 0.5, 1.0), "dur": 45.0, "desc": "+60% de quantidade e raridade de loot por 45 s",
		"mods": [{"stat": "loot_qty", "kind": "inc", "value": 0.6}, {"stat": "loot_rarity", "kind": "inc", "value": 0.6}]},
}
var affinity: Dictionary = {}
var gem_bag: Array = []

var kills := 0
var over := false
var modal := false
var paused := false
var invulnerable := false
var enemy_dmg_mult := 1.0
var prolonged := false
var prolong_t0 := 0.0
var boss_killed := false
var bag_items: Array = []        # [{item, sealed}]
var bag_cur := {}                # id -> n (selado)
var bag_cur_unsealed := {}
var bag_keys: Array = []         # [{key, sealed}]
var ground: Array = []           # itens/chaves no chão (índice = value do coletável)
var last_drop := Vector2.INF     ## onde caiu o último loot (seta do tutorial)
var evolutions_done: Array = []
var interactables: Array = []
var dark_magnet_t := 25.0
var num_acc := 0.0
var bot := false
## Demonstração (fundo do menu principal): o bot joga em tempo real, sem HUD, invulnerável, sem fim
## e sem tocar no save.
var demo := false
var preview := false        ## prévia das Opções: demo numa SubViewport; números/efeitos/horda seguem as opções ao vivo
var _prev_muted := false
var preview_wave_t := 0.0
## Run guiada (3 primeiras do personagem, GameState.is_guided): dica de objetivo, evolução de prova.
var guided := false
var coach: CanvasLayer = null   ## tutorial "Primeiros Passos" (run/tutorial_coach.gd), só quando ativo
var bot_dir := Vector2(1, 0)
var bot_t := 0.0
var time_scale_idx := 0
var dummy_handle := -1
var dummy_t0 := 0.0
var enemy_by_idx := {}
var cam_dist := CAM_DIST
var cam_zoom := 1.0           ## roda do mouse: 0,65–1,4 (GDD §5.2: distância ajustável)
var damage_taken_total := 0.0
var show_numbers := true
var shot_dir := ""
var hit_vfx_t := 0.0
var level_seed := 0
# buffs de campo das gemas novas (run/gems2.gd)
var warcry_t := 0.0
var massacre_stacks := 0     ## Ascendência Massacre: acúmulos por abate (máx. 10)
var massacre_t := 0.0
var dark_pact_t := 0.0
var trauma := 0.0             ## tremor de câmera
var shake_t := 0.0
var shake_scale := 1.0       ## Ascendência Pacto Sombrio: 30% Mais dano enquanto > 0
var warcry_more := 1.0
var banner_inside := false
var banner_more := 1.0
var flamewall_t := 0.0
var flamewall_added := 0.0
## cadáveres recentes: Vector3(x, z, hora da morte). Detonar Mortos consome.
var corpses: Array = []
const CORPSE_LIFE := 10.0
const CORPSE_MAX := 300

func take_corpse(i: int) -> Vector2:
	var v: Vector3 = corpses[i]
	corpses.remove_at(i)
	return Vector2(v.x, v.y)
var cheat_relic_t := -1.0
## Gravação de vídeo (Movie Maker do Godot, --write-movie): o bot joga em tempo real (não 8× mais
## rápido como nos testes) e mostra a tela de cartas por um instante a cada nível, como um jogador.
var cinematic := Engine.get_write_movie_path() != ""
var stress := 0               ## teste de carga: mantém N inimigos vivos e imprime ms/FPS (GDD §16.10)
var stress_t := 0.0
var stress_frames := 0
var stress_ms := 0.0
var shot_times: Array = [12.0, 150.0, 330.0, 500.0, 612.0]
var shot_modal_done := false

# ================================================================== setup
func _ready() -> void:
	rng.randomize()
	if cfg.get("daily", false):
		rng.seed = int(cfg.get("seed", 1))   # run diária: mesma sequência de eventos para todos no dia
	mode = cfg.get("mode", "map")
	bot = cfg.get("bot", false)
	demo = cfg.get("demo", false)
	preview = cfg.get("preview", false)
	if preview:
		demo = true
	if demo:
		bot = true
	guided = mode == "map" and not demo and GameState.is_guided() and not cfg.get("daily", false) and not cfg.get("pinnacle", false)
	shot_dir = cfg.get("shots", "")
	stress = int(cfg.get("stress", 0))
	if cfg.has("zoom"):
		cam_zoom = float(cfg.zoom)
	if cfg.has("shot_times"):
		shot_times = cfg.shot_times
	var key: Dictionary = cfg.get("key", DB.new_key(1, "ruinas"))
	tier = int(key.get("tier", 1))
	key_stats = DB.key_stats(key)
	effects = key_stats.effects
	curse = float(cfg.get("curse", 0))
	biome = DB.BIOMES.get(key.get("biome", "ruinas"), DB.BIOMES.ruinas)
	horde_scale = float(GameState.data.settings.get("horde_scale", 1.0))
	show_numbers = bool(GameState.data.settings.get("damage_numbers", true))
	shake_scale = float(GameState.data.settings.get("screen_shake", 1.0))
	for id in DB.ENEMIES:
		enemy_by_idx[int(DB.ENEMIES[id].idx)] = DB.ENEMIES[id]

	_build_world()

	arena = Node3D.new()
	arena.set_script(load("res://run/arena.gd"))
	add_child(arena)
	# semente: a da run (diária/testes), senão a gravada na Chave (a mesma da prévia no Atlas)
	level_seed = int(cfg.get("seed", key.get("seed", rng.randi())))
	# visual natural (rochas e árvores do kit no lugar de caixas) em tudo; --blocky volta aos primitivos
	var natural: bool = cfg.get("demo", false) or not OS.get_cmdline_user_args().has("--blocky")
	arena.build(level_seed, key.get("biome", "ruinas"), biome, effects.has("dense_obstacles"), natural)

	horde = Node3D.new()
	horde.set_script(load("res://sim/HordeSim.cs"))
	add_child(horde)
	for id in DB.ENEMIES:
		var e: Dictionary = DB.ENEMIES[id]
		horde.DefineType(e.idx, e.behavior, e.radius, e.height, e.speed, e.hp, e.dmg, Visuals.type_color(e, key.get("biome", "ruinas")))
	Visuals.setup_horde(horde, key.get("biome", "ruinas"))
	horde.Setup(arena.HALF, arena.GW, arena.blocked, arena.CELL)
	horde.SetTint(biome.enemy_tint)
	if arena.grass_mat != null:
		arena.set_bend_map(horde.EnableGrass())   # grama e chão reagem ao jogador, à horda e aos ataques
	horde.SetMaxAlive(max_alive)
	LootVisuals.dress_horde(horde)   # gemas e feixes de loot com malha/shader no lugar das caixas

	fx = Node3D.new()
	fx.set_script(load("res://run/fx.gd"))
	add_child(fx)
	fx.density = float(GameState.data.settings.get("vfx_density", 1.0))
	vfx = Node3D.new()
	vfx.set_script(load("res://run/vfx.gd"))
	add_child(vfx)
	vfx.density = fx.density

	player = Node3D.new()
	player.set_script(load("res://run/player.gd"))
	add_child(player)
	player.setup(self, DB.CLASSES[GameState.chr["class"]].color)

	skills = Node3D.new()
	skills.set_script(load("res://run/skills.gd"))
	add_child(skills)
	skills.setup(self)
	var loadout: Array = GameState.loadout()
	if loadout.is_empty():
		var sg: String = DB.CLASSES[GameState.chr["class"]].start_gem
		loadout = [{"gem": sg, "supports": [], "sockets": 2, "quality": 0}]
	for l in loadout:
		skills.add_skill(l.gem, l.supports, l.sockets, l.quality)
	for l in GameState.item_loadout():   # Habilidades de Item (GDD §9.8)
		skills.items.add(l.skill, l.supports, l.sockets, l.quality)
	for g in GameState.chr.bag:
		gem_bag.append(g)
	affinity = GameState.affinity()

	hazards = load("res://run/hazards.gd").new(self)
	cards = load("res://run/cards.gd").new(self)
	director = load("res://run/director.gd").new(self)
	director.pinnacle = cfg.get("pinnacle", false)
	rebuild_stats()

	hud = CanvasLayer.new()
	hud.set_script(load("res://run/hud.gd"))
	add_child(hud)
	hud.setup(self, ui_theme)
	if demo or OS.get_cmdline_user_args().has("--nohud"):
		hud.visible = false      # capturas limpas do jogo (ex.: fundo para mockups de UI)

	if mode == "dummy":
		horde.SetSpawnScaling(1.0, 1.0)
		dummy_handle = horde.Spawn(DB.ENEMIES.dummy.idx, 0.0, -7.0, 1.0, 1.0, 1.0, 8192, 1.0)
		banner("BONECO DE TREINO", UIKit.ACCENT)
	else:
		director.start()
		banner("%s — Tier %d" % [biome.name, tier], UIKit.ACCENT, 3.0)
		if Tutorial.run_active(cfg):
			coach = CanvasLayer.new()
			coach.set_script(load("res://run/tutorial_coach.gd"))
			add_child(coach)
			coach.setup(self)
		elif guided:
			var tips := ["Sobreviva até o chefe às 10:00. Nos level-ups, suba a sua gema.",
				"Uma segunda skill aparece como carta a partir do nível 5. Leve a gema ao nível 8.",
				"Mate o chefe e abra a Relíquia: a skill de nível mais alto evolui."]
			var n := clampi(GameState.runs_done(), 0, tips.size() - 1)
			get_tree().create_timer(3.4).timeout.connect(func():
				if is_instance_valid(self) and not over:
					toast("Run guiada %d/%d · %s" % [n + 1, GameState.GUIDED_RUNS, tips[n]], UIKit.SOUL))
		if cfg.get("key", {}).get("biome", "") == "deserto" and not demo:
			vfx.ambient_gust(player, "ash", 13.0)   # tempestade de cinzas
	_update_camera(1.0)
	if OS.get_cmdline_user_args().has("--godmode"):
		invulnerable = true   # testes: jogador invulnerável sem mexer nas skills
	if cfg.get("cheat", false):
		# teste: skills no nível 8 e Relíquias periódicas para exercitar as evoluções
		for s in skills.slots:
			s.level = DB.GEM_MAX_LEVEL
		if not OS.get_cmdline_user_args().has("--noevo"):
			cheat_relic_t = 6.0     # --noevo: testes de DPS sem evoluir as skills
		invulnerable = true
	if preview:
		# prévia das Opções (pode estar aberta por cima de uma run pausada): não mexe na música nem no
		# ambiente; só silencia o combate enquanto existe e devolve o estado anterior ao sair
		_prev_muted = Sound.combat_muted
		Sound.combat_muted = true
		tree_exiting.connect(func(): Sound.combat_muted = _prev_muted)
	else:
		Sound.combat_muted = demo
		Sound.set_ambience(str(key.get("biome", "ruinas")))
		if not demo and mode == "map":
			Sound.start_run_music(str(key.get("biome", "ruinas")))
		tree_exiting.connect(func():
			Sound.stop_run_music()
			Sound.combat_muted = false)
	if demo:
		invulnerable = true
		show_numbers = preview and show_numbers
		# fundo do menu limpo: gemas de XP e feixes de loot ficam ocultos
		for c in horde.get_children():
			if c.has_meta("loot"):
				(c as MultiMeshInstance3D).visible = false
		for s in skills.slots:
			s.level = int(cfg.get("demo_level", 4))
		for i in 3:
			director._spawn_wave()   # já começa com horda na tela
	elif bot:
		_ui_smoke()

## Teste: abre e fecha cada modal uma vez para acusar erros de script da HUD.
func _ui_smoke() -> void:
	hud.show_levelup(cards.generate(3))
	hud.show_altar(cards.altar_options())
	hud.show_relic(DB.EVOLUTIONS.keys()[0])
	hud.show_portal()
	hud.toggle_pause()
	hud.toggle_pause()
	hud.toggle_guide()
	hud.toggle_guide()
	hud.close_modal()
	hud.debug_on = true

func _build_world() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = biome.fog
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.68)
	var dark: bool = effects.has("darkness")
	env.ambient_light_energy = 0.12 if dark else 0.55
	env.fog_enabled = true
	env.fog_light_color = biome.fog
	env.fog_density = 0.035 if dark else 0.008
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.3
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.2
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 0.15 if dark else 1.1
	sun.shadow_enabled = true
	# uma cascata só: com 4, cada inimigo da horda seria desenhado 4× a mais só para a sombra
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 75.0
	add_child(sun)
	camera = Camera3D.new()
	camera.fov = 35.0
	camera.far = 200.0
	add_child(camera)
	camera.current = true

# ================================================================== stats
func run_mods() -> Array:
	var mods: Array = []
	for a in altar_taken:
		mods.append_array(DB.ALTAR_BOONS[a].mods)
	mods.append_array(temp_mods)
	mods.append_array(shrine_mods)
	if effects.has("player_res"):
		mods.append({"stat": "res_all", "kind": "flat", "value": float(effects.player_res)})
	return mods

func rebuild_stats() -> void:
	sb = StatBlock.new()
	sb.add_mods(GameState.permanent_mods())
	for b in boons:
		sb.add_mods(DB.BOONS[b].mods, float(boons[b]))
	sb.add_mods(run_mods())
	GameState.apply_attributes(sb)
	player.apply_stats(sb)
	horde.SetMagnet(3.0 * maxf(0.3, 1.0 + sb.i("magnet")))
	horde.SetCombatParams(0.15 if sb.has_flag("asc_execute") else 0.0, 2.0 if sb.has_flag("asc_overcharge") else 1.0,
		1.0, maxf(0.1, 1.0 + sb.i("damage_dot")))

func set_temp_mods(mods: Array) -> void:
	temp_mods = mods
	rebuild_stats()

func prolong_minutes() -> float:
	return (time - prolong_t0) / 60.0 if prolonged else 0.0

func loot_qty() -> float:
	return maxf(0.2, 1.0 + float(key_stats.qty) + 0.15 * curse + sb.i("loot_qty") + 0.10 * prolong_minutes())

func loot_rar() -> float:
	return float(key_stats.rar) + 0.15 * curse + sb.i("loot_rarity") + 0.10 * prolong_minutes()

# ================================================================== loop
func _process(delta: float) -> void:
	if over:
		hud.update(delta)
		return
	if modal or paused or hud.dummy_navigation or is_instance_valid(hud.guide):
		hud.update(delta)
		return
	if pending_levels > 0:
		_open_levelup()
		if modal:
			hud.update(delta)
			return
	if stress > 0:
		_stress_tick(delta)
	if bot and stress == 0 and not demo and not cinematic:
		for i in range(8):
			_sim(STEP)
			if over or modal:
				break
	else:
		var steps := clampi(int(ceil(delta / 0.034)), 1, 6)
		var dt := minf(delta, 0.2) / steps
		for i in range(steps):
			_sim(dt)
			if over or modal:
				break
	_update_camera(delta)
	if not demo:
		Sound.intensity = clampf(float(horde.AliveCount()) / 1400.0, 0.0, 1.0)
	hud.update(delta)
	if shot_dir != "" and not shot_times.is_empty() and time >= float(shot_times[0]):
		shot_times.pop_front()
		_shot("run_%04d" % int(time))

func _stress_tick(delta: float) -> void:
	var missing: int = stress - int(horde.AliveCount())
	if missing > 0:
		director.update_scaling()
		for k in range(mini(missing, 400) / 8 + 1):
			var at: Vector2 = arena.random_point_near(player.pos, 6.0, 30.0)
			if not is_nan(at.x):
				director.spawn_pack("swarm", at, 8)
	stress_t += delta
	stress_frames += 1
	stress_ms += float(horde.GetLastStepMs())
	if stress_t >= 3.0:
		print("STRESS vivos=%d  sim=%.2f ms  frame=%.2f ms  fps=%d  projeteis=%d  grama=%d  tris=%dk  draws=%d" % [horde.AliveCount(), stress_ms / stress_frames,
			stress_t / stress_frames * 1000.0, Engine.get_frames_per_second(), horde.ProjCount(), arena.grass_count,
			int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
		stress_t = 0.0
		stress_frames = 0
		stress_ms = 0.0

func _shot(name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot_dir.path_join(name_ + ".png"))

func _cine_levelup() -> void:
	await get_tree().create_timer(1.5).timeout
	if is_instance_valid(self) and modal and not over:
		choose_card(_bot_pick(current_cards))

func _shot_levelup() -> void:
	await get_tree().create_timer(0.4).timeout
	await _shot("levelup")
	choose_card(_bot_pick(current_cards))

func _sim(dt: float) -> void:
	time += dt
	if shrine_t > 0.0:
		shrine_t -= dt
		if shrine_t <= 0.0:
			shrine_mods = []
			rebuild_stats()
			toast("A bênção do santuário terminou.", UIKit.TEXT_DIM)
	if bot:
		var until: float = cfg.get("until", 0.0)
		if until > 0.0 and time >= until:
			finish(false)
			return
		if cheat_relic_t > 0.0:
			cheat_relic_t -= dt
			if cheat_relic_t <= 0.0:
				cheat_relic_t = 7.0
				spawn_interactable("relic", player.pos + Vector2(2.5, 0))
	var input := Vector2.ZERO
	var dodge := false
	var flask := false
	var util := false
	if bot:
		input = _bot_input(dt)
		dodge = player.life < player.max_life * 0.5 and horde.Nearest(player.pos.x, player.pos.y, 2.5) >= 0
		flask = player.life < player.max_life * 0.45
		util = player.life < player.max_life * 0.7
	else:
		input = Input.get_vector("move_left", "move_right", "move_up", "move_down")
		dodge = Input.is_action_just_pressed("dodge")
		flask = Input.is_action_just_pressed("flask_life")
		util = Input.is_action_just_pressed("flask_util")
	player.tick(dt, input, dodge, flask, util)
	if over:
		return
	horde.Step(dt, player.pos.x, player.pos.y)
	_process_events()
	if over:
		return
	skills.tick(dt)
	var leech: float = horde.TakeLeech()
	if leech > 0.0:
		player.heal(minf(leech, player.max_life * 0.25 * dt))
	if mode == "map":
		director.tick(dt)
	else:
		_tick_dummy(dt)
	hazards.tick(dt)
	_process_collected()
	_tick_interactables()
	if altar_specials.has("dark_magnet"):
		dark_magnet_t -= dt
		if dark_magnet_t <= 0.0:
			dark_magnet_t = 25.0
			horde.VacuumAll()
	fx.tick(dt)
	vfx.tick(dt)
	warcry_t = maxf(0.0, warcry_t - dt)
	dark_pact_t = maxf(0.0, dark_pact_t - dt)
	if massacre_stacks > 0:
		massacre_t -= dt
		if massacre_t <= 0.0:
			massacre_stacks = 0
	flamewall_t = maxf(0.0, flamewall_t - dt)
	if not corpses.is_empty() and time - (corpses[0] as Vector3).z > CORPSE_LIFE:
		corpses.pop_front()
	hit_vfx_t -= dt
	if preview:
		# as opções mudam enquanto a prévia roda
		var st: Dictionary = GameState.data.settings
		show_numbers = bool(st.get("damage_numbers", true))
		fx.density = float(st.get("vfx_density", 1.0))
		vfx.density = fx.density
		horde_scale = float(st.get("horde_scale", 1.0))
		# janela pequena: mantém combate na tela (repõe ondas conforme o Tamanho da horda)
		preview_wave_t -= dt
		if preview_wave_t <= 0.0:
			preview_wave_t = 1.6
			if horde.AliveCount() < int(70.0 * horde_scale):
				director._spawn_wave()
	num_acc += dt
	if num_acc >= 0.22:
		num_acc = 0.0
		var nums: PackedFloat32Array = horde.TakeDamageNumbers(10)
		if show_numbers:
			for i in range(0, nums.size(), 4):
				var fl := int(nums[i + 3])
				var crit := (fl & 8) != 0
				var col: Color = DB.DMG_COLORS[DB.DMG_TYPES[fl & 7]]
				fx.text(nums[i], nums[i + 1], _fmt_num(nums[i + 2]) + ("!" if crit else ""), col, 1.25 if crit else 0.85)

func _fmt_num(v: float) -> String:
	if v >= 1000000.0:
		return "%.1fM" % (v / 1000000.0)
	if v >= 10000.0:
		return "%.0fk" % (v / 1000.0)
	if v >= 1000.0:
		return "%.1fk" % (v / 1000.0)
	return str(int(round(v)))

func _update_camera(delta: float) -> void:
	var want := CAM_DIST * cam_zoom + clampf(horde.AliveCount() / 350.0, 0.0, 5.0)
	cam_dist = lerpf(cam_dist, want, clampf(delta * 1.5, 0.0, 1.0))
	var pitch := deg_to_rad(CAM_PITCH)
	var target := Vector3(player.pos.x, 0.8, player.pos.y)
	if demo and not preview:
		target.x -= cam_dist * 0.2   # fundo do menu: o personagem fica à direita, longe do texto
	var goal := target + Vector3(0, sin(pitch) * cam_dist, cos(pitch) * cam_dist)
	camera.position = goal if (bot and not demo) else camera.position.lerp(goal, clampf(delta * (2.5 if demo else 10.0), 0.0, 1.0))
	camera.look_at(camera.position - Vector3(0, sin(pitch), cos(pitch)), Vector3.UP)
	# tremor (trauma²): golpes fortes, chefe e evolução; força vem das Opções
	if trauma > 0.0 and not bot:
		trauma = maxf(0.0, trauma - delta * 1.6)
		var k: float = trauma * trauma * shake_scale
		shake_t += delta * 38.0
		camera.position += Vector3(sin(shake_t * 1.13), sin(shake_t * 0.91 + 1.7) * 0.6, cos(shake_t * 1.37)) * k * 0.55
		camera.rotate_object_local(Vector3.FORWARD, sin(shake_t * 0.77) * k * 0.025)

## Soma trauma de câmera (0–1).
func add_shake(amount: float) -> void:
	trauma = minf(1.0, trauma + amount)

func _unhandled_input(event: InputEvent) -> void:
	if demo:
		return   # o menu por cima é quem recebe as teclas
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_change_zoom(-0.07)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_change_zoom(0.07)
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_ESCAPE:
			if hud.guide != null and is_instance_valid(hud.guide):
				hud.toggle_guide()   # Esc fecha o guia antes de mexer na pausa
			elif not over and (not modal or paused):
				hud.toggle_pause()
		KEY_F1:
			hud.toggle_guide()
		KEY_F2:
			if mode == "dummy" and not modal and not paused and not is_instance_valid(hud.guide):
				hud.dummy_navigation = not hud.dummy_navigation
		KEY_PAGEUP:
			_change_zoom(-0.07)
		KEY_PAGEDOWN:
			_change_zoom(0.07)
		KEY_F3:
			hud.debug_on = not hud.debug_on
		KEY_F4:
			time_scale_idx = (time_scale_idx + 1) % 3
			Engine.time_scale = [1.0, 2.0, 4.0][time_scale_idx]
			toast("Velocidade ×%d" % int(Engine.time_scale), UIKit.TEXT_DIM)

func _change_zoom(amount: float) -> void:
	cam_zoom = clampf(cam_zoom + amount, 0.65, 1.4)

# ================================================================== eventos da simulação
func _process_events() -> void:
	var ev: PackedFloat32Array = horde.TakeEvents()
	var n := ev.size()
	var i := 0
	while i < n:
		match int(ev[i]):
			1:
				_on_death(ev[i + 1], ev[i + 2], int(ev[i + 3]), int(ev[i + 4]))
			2:
				player.take_hit(ev[i + 1], int(ev[i + 2]), int(ev[i + 5]))
			3:
				fx.telegraph(ev[i + 1], ev[i + 2], ev[i + 3], ev[i + 4])
			4:
				var col: Color = Color(1.0, 0.25, 0.15) if int(ev[i + 5]) == 1 else DB.DMG_COLORS[DB.DMG_TYPES[int(ev[i + 4]) % 5]]
				if int(ev[i + 5]) == 1 or int(ev[i + 4]) == 1:
					Sound.sfx("explosion")
				if int(ev[i + 5]) == 1:
					vfx.flip("blast", ev[i + 1], ev[i + 2], ev[i + 3] * 1.5, 1.2)
					vfx.flip("smoke", ev[i + 1], ev[i + 2], ev[i + 3] * 1.3, 1.6)
				elif int(ev[i + 4]) == 1:
					vfx.flip("fire_impact", ev[i + 1], ev[i + 2], ev[i + 3] * 1.7, 0.9)
				elif int(ev[i + 4]) == 4:
					vfx.flip("purple_impact", ev[i + 1], ev[i + 2], ev[i + 3] * 1.7, 0.9)
				elif int(ev[i + 4]) == 3:
					vfx.scene("zap", Vector3(ev[i + 1], 0.6, ev[i + 2]), {"scale": clampf(ev[i + 3] * 0.45, 0.5, 1.4)})
					vfx.flip("fire_glow", ev[i + 1], ev[i + 2], ev[i + 3] * 1.4, 0.8, Color(0.6, 0.8, 1.0), 1.4)
				elif int(ev[i + 4]) == 2:
					vfx.flip("smoke", ev[i + 1], ev[i + 2], ev[i + 3] * 1.5, 0.8, Color(0.7, 0.9, 1.0))
				fx.ring(ev[i + 1], ev[i + 2], ev[i + 3], col, 0.3, 0.3)
			5:
				fx.ring(ev[i + 1], ev[i + 2], ev[i + 3], Color(0.3, 0.9, 0.4) if int(ev[i + 4]) == 0 else Color(0.6, 0.35, 0.85), 0.45, 0.3)
			6:
				skills.on_proj_hit(int(ev[i + 4]), ev[i + 1], ev[i + 2], int(ev[i + 3]), ev[i + 5])
		i += 6

func _on_death(x: float, z: float, type_idx: int, flags: int) -> void:
	kills += 1
	Sound.sfx("kill" if type_idx == 0 or type_idx == 4 else "hit_heavy")
	skills.on_enemy_death(x, z)
	if sb.has_flag("asc_massacre"):
		massacre_stacks = mini(10, massacre_stacks + 1)
		massacre_t = 4.0
	if type_idx != 9:
		corpses.append(Vector3(x, z, time))
		if corpses.size() > CORPSE_MAX:
			corpses.pop_front()
	player.on_kill()
	if (flags & F_NODROP) != 0:
		return
	var def: Dictionary = enemy_by_idx.get(type_idx, DB.ENEMIES.swarm)
	var xv: float = float(def.xp)
	if xv > 0.0:
		var col := Color(0.3, 0.95, 0.75)
		var size := 0.26
		if xv >= 10.0:
			col = Color(0.75, 0.45, 1.0)
			size = 0.5
		elif xv >= 2.5:
			col = Color(0.4, 0.65, 1.0)
			size = 0.36
		horde.SpawnPickup(0, x, z, xv, col, size, false)
	if mode != "map":
		return
	director.on_enemy_death(x, z, type_idx, flags)
	var q := loot_qty()
	match type_idx:
		6:   # raro
			if rng.randf() < 0.55 * q:
				drop_item(x, z, 1.5, 1)
			for k in range(rng.randi_range(1, 2)):
				drop_currency(x, z)
			if rng.randf() < 0.06 * q:
				drop_key(x, z, tier)
			if rng.randf() < 0.06 * q:
				drop_named_currency(x, z, "gema_bruta" if rng.randf() < 0.5 else "suporte_bruto")
			if effects.has("extra_relic") and rng.randf() < 0.12:
				spawn_interactable("relic", Vector2(x, z))
		7:   # chefe
			_on_boss_killed(Vector2(x, z))
		1, 3, 5:   # brutamontes, xamã, invocador
			var r := rng.randf()
			if r < 0.012 * q:
				drop_item(x, z, 0.3, 0)
			elif r < 0.042 * q:
				drop_currency(x, z)
			elif r < 0.045 * q:
				drop_key(x, z, tier)
			elif r < 0.09:
				horde.SpawnPickup(4, x, z, 1.0, Color(1.0, 0.3, 0.35), 0.38, false)
		_:
			var r2 := rng.randf()
			if r2 < 0.0007 * q:
				drop_item(x, z, 0.0, 0)
			elif r2 < 0.0032 * q:
				drop_currency(x, z)
			elif r2 < 0.00332 * q:
				drop_key(x, z, tier)
			elif r2 < (0.00344 + (0.00012 if effects.has("more_gems") else 0.0)) * q:
				drop_named_currency(x, z, "gema_bruta" if rng.randf() < 0.5 else "suporte_bruto")
			elif r2 < 0.0095:
				horde.SpawnPickup(4, x, z, 1.0, Color(1.0, 0.3, 0.35), 0.38, false)

func _jit(v: float) -> float:
	return v + rng.randf_range(-1.2, 1.2)

func drop_item(x: float, z: float, rar_extra: float, min_rarity: int) -> void:
	last_drop = Vector2(x, z)
	var rarity: int = maxi(min_rarity, Items.roll_rarity(loot_rar() + rar_extra, rng))
	if rarity == 0 and rng.randf() < 0.5:
		return
	var ilvl := clampi(tier * 5 + int(time / 120.0) + rng.randi_range(0, 3), 1, 60)
	var item: Dictionary = Items.generate(ilvl, rarity, "", rng)
	if item.is_empty():
		return
	rarity = int(item.get("rarity", rarity))
	ground.append(item)
	horde.SpawnPickup(2, _jit(x), _jit(z), ground.size() - 1, DB.RARITY_COLORS[rarity], 0.42 + 0.07 * rarity, rarity >= 1)
	if rarity >= 3:
		vfx.scene("loot_unique", Vector3(x, 0.05, z))
	elif rarity == 2:
		vfx.scene("loot_rare", Vector3(x, 0.05, z))

func drop_currency(x: float, z: float) -> void:
	last_drop = Vector2(x, z)
	var r := rng.randf()
	var want_tier := 0 if r < 0.88 else (1 if r < 0.985 else 2)
	var pool: Array = []
	for id in DB.CURRENCY_ORDER:
		if id != "fragmentos" and int(DB.CURRENCIES[id].tier) == want_tier:
			pool.append(id)
	var pick: String = pool[rng.randi() % pool.size()]
	if pick == "lagrima" and rng.randf() < 0.7:
		pick = "centelha"
	drop_named_currency(x, z, pick)

func drop_named_currency(x: float, z: float, id: String) -> void:
	last_drop = Vector2(x, z)
	var c: Dictionary = DB.CURRENCIES[id]
	horde.SpawnPickup(1, _jit(x), _jit(z), DB.CURRENCY_ORDER.find(id), c.color, 0.3, int(c.tier) >= 1)

func drop_key(x: float, z: float, key_tier: int, rarity: int = -1) -> void:
	last_drop = Vector2(x, z)
	var key: Dictionary = DB.roll_key(mini(key_tier, DB.MAX_TIER), rng, rarity)
	ground.append(key)
	horde.SpawnPickup(3, _jit(x), _jit(z), ground.size() - 1, Color(0.92, 0.92, 1.0), 0.46, true)

func _process_collected() -> void:
	var col: PackedFloat32Array = horde.TakeCollected()
	for i in range(0, col.size(), 2):
		var v: float = col[i + 1]
		match int(col[i]):
			0:
				Sound.pickup_xp()
				gain_xp(v * maxf(0.1, 1.0 + sb.i("xp_gain")))
				skills.on_xp_collected()
			1:
				var id: String = DB.CURRENCY_ORDER[int(v)]
				var d: Dictionary = bag_cur_unsealed if prolonged else bag_cur
				d[id] = int(d.get(id, 0)) + 1
				Sound.sfx("coin")
				if int(DB.CURRENCIES[id].tier) >= 1:
					toast("+ " + DB.CURRENCIES[id].name, DB.CURRENCIES[id].color)
			2:
				var item: Dictionary = ground[int(v)]
				bag_items.append({"item": item, "sealed": not prolonged})
				var rar := int(item.get("rarity", 0))
				Sound.sfx("rare_drop" if rar >= 2 else "item")
				if rar >= 2:
					toast("%s: %s" % [DB.RARITY_NAMES[rar], Items.item_name(item)], DB.RARITY_COLORS[rar])
			3:
				bag_keys.append({"key": ground[int(v)], "sealed": not prolonged})
				Sound.sfx("rare_drop")
				toast("+ " + DB.key_name(ground[int(v)]), Color(0.92, 0.92, 1.0))
			4:
				player.heal(player.max_life * 0.12)

func gain_xp(v: float) -> void:
	xp += v
	while xp >= DB.run_xp_needed(level):
		xp -= DB.run_xp_needed(level)
		level += 1
		pending_levels += 1

# ================================================================== level-up
func _open_levelup() -> void:
	var n := 3 + (1 if sb.f("luck") >= 1.0 else 0)
	current_cards = cards.generate(n)
	if current_cards.is_empty():
		pending_levels = 0
		return
	for c in current_cards:
		offers[c.id] = int(offers.get(c.id, 0)) + 1
	if bot:
		if cinematic and not OS.get_cmdline_user_args().has("--nocards"):
			modal = true
			hud.show_levelup(current_cards)
			_cine_levelup()
			return
		if shot_dir != "" and not shot_modal_done and level >= 7:
			shot_modal_done = true
			modal = true
			hud.show_levelup(current_cards)
			_shot_levelup()
			return
		choose_card(_bot_pick(current_cards))
		return
	modal = true
	fx.ring(player.pos.x, player.pos.y, 3.0, UIKit.ACCENT, 0.4)
	vfx.magic("holy_ripple", player.pos.x, player.pos.y, 3.2, true, 0.5)
	hud.show_levelup(current_cards)

func choose_card(card: Dictionary) -> void:
	picks.append(card.id)
	cards.apply(card)
	pending_levels = maxi(0, pending_levels - 1)
	modal = false
	hud.close_modal()

func reroll_cards() -> void:
	if rerolls <= 0:
		return
	rerolls -= 1
	current_cards = cards.generate(current_cards.size())
	hud.show_levelup(current_cards)

func banish_card(card: Dictionary) -> void:
	if banishes <= 0:
		return
	banishes -= 1
	banished[card.id] = true
	current_cards = cards.generate(current_cards.size())
	hud.show_levelup(current_cards)

func skip_cards() -> void:
	xp += DB.run_xp_needed(level) * 0.25
	bag_cur["fragmentos"] = int(bag_cur.get("fragmentos", 0)) + 5
	pending_levels = maxi(0, pending_levels - 1)
	modal = false
	hud.close_modal()

# ================================================================== interagíveis (altar, relíquia, portal)
func spawn_altar() -> void:
	var at: Vector2 = arena.random_point_near(player.pos, 6.0, 9.0)
	if is_nan(at.x):
		at = player.pos + Vector2(5, 0)
	spawn_interactable("altar", at)
	banner("UM ALTAR SURGIU", UIKit.ACCENT)

func spawn_interactable(kind: String, at: Vector2, extra: Dictionary = {}) -> void:
	if demo:
		return   # sem baús/altares/portais no fundo do menu
	# abre espaço: nada de pedra/árvore atravessando o interagível, e o caminho até ele fica livre
	var clear_r: float = {"shrine": 3.4, "cache": 3.2, "altar": 3.2, "relic": 2.8, "portal": 3.8}.get(kind, 3.0)
	if arena.clear_area(at, clear_r):
		horde.SetBlocked(arena.blocked)
	var node := Node3D.new()
	var col := UIKit.ACCENT
	var label := "ALTAR"
	match kind:
		"relic":
			col = Color(0.8, 0.4, 1.0)
			label = "RELÍQUIA"
		"portal":
			col = Color(0.3, 0.9, 1.0)
			label = "PORTAL"
		"shrine":
			var sd: Dictionary = SHRINES.get(str(extra.get("shrine", "furia")), SHRINES.furia)
			col = sd.color
			label = str(sd.name).to_upper()
		"cache":
			col = Color(1.0, 0.78, 0.3)
			label = "BAÚ GUARDADO"
	# baú (Relíquia), pedestal com cristal (Altar) ou anel de pedras (Portal): ver run/loot_visuals.gd
	node.add_child(LootVisuals.interactable(kind, col, str(cfg.get("key", {}).get("biome", "ruinas"))))
	if kind == "portal":
		var pv: Node3D = vfx.scene("ember_portal", Vector3(at.x, 0.1, at.y), {"loop": true})
		if pv != null:
			node.tree_exiting.connect(func(): vfx.free_scene(pv))
	var l := Label3D.new()
	l.text = label
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.pixel_size = 0.012
	l.font_size = 56
	l.outline_size = 12
	l.modulate = col
	l.position.y = 2.6
	node.add_child(l)
	node.position = Vector3(at.x, 0, at.y)
	add_child(node)
	var circle: Node3D = vfx.magic({"altar": "holy_circle", "relic": "arcane_circle", "portal": "frost_circle", "shrine": "holy_circle", "cache": "arcane_circle"}[kind], at.x, at.y, 2.2, false, 1.0, true)
	var it := {"kind": kind, "pos": at, "node": node, "armed": kind != "portal", "magic": circle, "hint_t": 0.0}
	it.merge(extra)
	interactables.append(it)

## Santuário (P2): passa por cima para ganhar uma bênção temporária.
func spawn_shrine(at: Vector2) -> void:
	var ids: Array = SHRINES.keys()
	var id: String = ids[rng.randi() % ids.size()]
	spawn_interactable("shrine", at, {"shrine": id})
	toast("Um %s surgiu por perto." % SHRINES[id].name, SHRINES[id].color)

func _activate_shrine(id: String) -> void:
	var sd: Dictionary = SHRINES[id]
	shrine_id = id
	shrine_mods = (sd.mods as Array).duplicate(true)
	shrine_t = float(sd.dur)
	rebuild_stats()
	if id == "ima":
		horde.VacuumAll()
	banner(str(sd.name).to_upper(), sd.color, 2.2)
	toast(str(sd.desc), sd.color)
	fx.ring(player.pos.x, player.pos.y, 6.0, sd.color, 0.6, 0.3)
	vfx.magic("holy_ripple", player.pos.x, player.pos.y, 4.0, true, 0.6)
	Sound.sfx("altar")

## Baú guardado (P2): um Raro com escolta protege; abre quando o guardião morre.
func spawn_cache(at: Vector2) -> void:
	var h: int = director.spawn_rare(at + Vector2(1.5, 0.0), 10)
	spawn_interactable("cache", at, {"guard": h})
	banner("BAÚ GUARDADO", Color(1.0, 0.78, 0.3), 2.2)

func _open_cache(at: Vector2) -> void:
	for i in range(2 + int(tier >= 3)):
		drop_item(at.x + rng.randf_range(-1.5, 1.5), at.y + rng.randf_range(-1.5, 1.5), 0.6, 1)
	for i in range(3):
		drop_currency(at.x + rng.randf_range(-1.5, 1.5), at.y + rng.randf_range(-1.5, 1.5))
	if rng.randf() < 0.35:
		drop_key(at.x, at.y, tier)
	vfx.scene("loot_rare", Vector3(at.x, 0.1, at.y))
	fx.ring(at.x, at.y, 4.0, Color(1.0, 0.8, 0.3), 0.5)
	Sound.sfx("rare_drop")
	toast("O baú se abriu!", Color(1.0, 0.8, 0.3))

func _tick_interactables() -> void:
	for i in range(interactables.size() - 1, -1, -1):
		var it: Dictionary = interactables[i]
		var d: float = player.pos.distance_to(it.pos)
		if d > 3.0:
			it.armed = true
		if d > 1.7 or not it.armed:
			continue
		match it.kind:
			"altar":
				(it.node as Node).queue_free()
				vfx.stop_magic(it.magic)
				interactables.remove_at(i)
				_open_altar()
			"relic":
				(it.node as Node).queue_free()
				vfx.stop_magic(it.magic)
				interactables.remove_at(i)
				_open_relic()
			"shrine":
				(it.node as Node).queue_free()
				vfx.stop_magic(it.magic)
				interactables.remove_at(i)
				_activate_shrine(str(it.shrine))
			"cache":
				if int(it.get("guard", -1)) >= 0 and horde.IsAlive(int(it.guard)):
					if time - float(it.hint_t) > 4.0:
						it.hint_t = time
						toast("Derrote o guardião para abrir o baú.", Color(1.0, 0.78, 0.3))
					continue
				(it.node as Node).queue_free()
				vfx.stop_magic(it.magic)
				interactables.remove_at(i)
				_open_cache(it.pos)
			"portal":
				it.armed = false
				if bot:
					finish(false)
				else:
					modal = true
					hud.show_portal()
		if modal or over:
			return

func _open_altar() -> void:
	Sound.sfx("altar")
	var opts: Array = cards.altar_options()
	if opts.is_empty():
		return
	if bot:
		choose_altar(opts[0])
		return
	modal = true
	hud.show_altar(opts)

func choose_altar(card: Dictionary) -> void:
	var id: String = card.altar
	altar_taken.append(id)
	var special: String = DB.ALTAR_BOONS[id].special
	if special != "":
		altar_specials[special] = true
	if special == "second_wind":
		player.second_wind = true
	rebuild_stats()
	modal = false
	hud.close_modal()

## Baú de Relíquia: evolui a skill pronta (nível 8 + receita). Sem skill pronta: Boon do Altar de consolo.
func _open_relic() -> void:
	var best: Dictionary = {}
	var best_evo := ""
	for s in skills.slots:
		var evo: String = skills.recipe_for(s)
		if evo != "" and int(s.level) >= DB.GEM_MAX_LEVEL:
			best = s
			best_evo = evo
			break
	var proof := false
	if best_evo == "" and guided:
		# run guiada: "prova" — a skill de nível mais alto que tem evolução evolui mesmo sem a receita
		var top_lv := -1
		for s in skills.slots:
			if s.evolved != "":
				continue
			for eid in DB.EVOLUTIONS:
				if DB.EVOLUTIONS[eid].gem == s.gem and int(s.level) > top_lv:
					top_lv = int(s.level)
					best = s
					best_evo = eid
		proof = best_evo != ""
	if best_evo == "":
		toast("Relíquia: nenhuma skill no nível 8 com a receita montada.", UIKit.TEXT_DIM)
		_open_altar()
		return
	skills.evolve(best, best_evo)
	Sound.duck(18.0)
	Sound.sfx("evolution")
	Sound.sfx("explosion_big")
	add_shake(0.6)
	evolutions_done.append(best_evo)
	fx.ring(player.pos.x, player.pos.y, 12.0, Color(0.8, 0.4, 1.0), 0.8, 0.25)
	vfx.magic("arcane_ripple", player.pos.x, player.pos.y, 9.0, true, 0.9)
	vfx.magic("arcane_circle", player.pos.x, player.pos.y, 3.0, true, 1.6, true)
	banner("EVOLUÇÃO: " + str(DB.EVOLUTIONS[best_evo].name).to_upper(), Color(0.85, 0.5, 1.0), 4.0)
	if proof:
		var ev: Dictionary = DB.EVOLUTIONS[best_evo]
		var sn: Array = []
		for sid in ev.supports:
			sn.append(DB.SUPPORTS[sid].name if DB.SUPPORTS.has(sid) else sid)
		toast("Evolução de prova (run guiada). Depois: %s no nível 8 com %s." % [DB.GEMS[ev.gem].name, " + ".join(sn)], UIKit.SOUL)
	if bot:
		return
	modal = true
	hud.show_relic(best_evo)

func close_modal() -> void:
	modal = false
	hud.close_modal()

func _on_boss_killed(at: Vector2) -> void:
	Sound.set_boss(false)
	Sound.sfx("explosion_big")
	boss_killed = true
	enemy_dmg_mult = 1.0
	add_shake(0.9)
	banner("CHEFE DERROTADO", Color(1.0, 0.85, 0.3), 4.0)
	fx.ring(at.x, at.y, 14.0, Color(1.0, 0.85, 0.3), 1.0, 0.3)
	vfx.explosion("nuke", at.x, at.y, 1.0)
	# fonte de loot (GDD §9.6)
	for k in range(5):
		drop_item(at.x, at.y, 3.0, 2 if k == 0 else 1)
	for k in range(8):
		drop_currency(at.x, at.y)
	drop_key(at.x, at.y, tier + (1 if rng.randf() < 0.6 else 0))
	if rng.randf() < 0.5:
		drop_key(at.x, at.y, tier)
	drop_named_currency(at.x, at.y, "gema_bruta")
	drop_named_currency(at.x, at.y, "suporte_bruto")
	_drop_skill_unique(at)
	spawn_interactable("relic", at)
	var pat: Vector2 = arena.random_point_near(at, 5.0, 7.0)
	if is_nan(pat.x):
		pat = at + Vector2(5, 0)
	spawn_interactable("portal", pat)

## Único de Habilidade do chefe deste bioma (GDD §9.8): garantido na primeira vitória em Tier 3+, depois 4%.
func _drop_skill_unique(at: Vector2) -> void:
	if mode != "map":
		return
	var bid := str((cfg.get("key", {}) as Dictionary).get("biome", "ruinas"))
	var uid := ""
	for u in ItemDB.UNIQUES:
		if str(ItemDB.UNIQUES[u].get("boss", "")) == bid:
			uid = u
	if uid == "":
		return
	var found: Dictionary = GameState.data.get("skill_uniques_found", {})
	var first := tier >= 3 and not found.has(bid)
	if not first and rng.randf() >= 0.04:
		return
	if first:
		found[bid] = true
		if not demo:
			GameState.data["skill_uniques_found"] = found
	var item := Items.make_unique(uid, clampi(tier * 5 + 10, 1, 60))
	ground.append(item)
	horde.SpawnPickup(2, _jit(at.x), _jit(at.y), ground.size() - 1, DB.RARITY_COLORS[3], 0.7, true)
	vfx.scene("loot_unique", Vector3(at.x, 0.05, at.y))
	banner("ÚNICO DE HABILIDADE: " + Items.item_name(item), DB.RARITY_COLORS[3], 4.0)

func start_prolong() -> void:
	prolonged = true
	prolong_t0 = time
	modal = false
	hud.close_modal()
	banner("DESCENDO MAIS FUNDO — loot não selado até sair pelo portal", Color(0.8, 0.4, 1.0), 4.0)

# ================================================================== fim
func on_player_damaged(amount: float) -> void:
	damage_taken_total += amount
	hud.damage_flash()
	add_shake(clampf(amount / maxf(1.0, player.max_life) * 1.6, 0.12, 0.45))
	if hit_vfx_t <= 0.0:
		hit_vfx_t = 0.25
		vfx.hit(player.pos.x, player.pos.y, 1.3, 1.2)

func on_player_death() -> void:
	finish(true)

func abandon() -> void:
	finish(true)

func finish(died: bool) -> void:
	if over or demo:
		return
	over = true
	Engine.time_scale = 1.0
	var items: Array = []
	var lost := 0
	for b in bag_items:
		if died and prolonged and not b.sealed:
			lost += 1
		else:
			items.append(b.item)
	var keys: Array = []
	for k in bag_keys:
		if not (died and prolonged and not k.sealed):
			keys.append(k.key)
	var cur := bag_cur.duplicate()
	if not (died and prolonged):
		for id in bag_cur_unsealed:
			cur[id] = int(cur.get(id, 0)) + int(bag_cur_unsealed[id])
	var dps: Array = []
	for s in skills.slots:
		dps.append({"name": skills.skill_name(s), "level": int(s.level), "dmg": float(horde.GetSkillDamage(s.idx))})
	for s in skills.items.slots:
		dps.append({"name": "[item] " + skills.skill_name(s), "level": int(s.level), "dmg": float(horde.GetSkillDamage(s.idx)), "item": true})
	if float(horde.GetSkillDamage(15)) > 0.0:
		# fonte genérica: ápices de Ascendência e boons do Altar
		dps.append({"name": "Ascendência/Altar", "level": 0, "dmg": float(horde.GetSkillDamage(15))})
	var result := {
		"mode": mode, "victory": boss_killed and not died, "died": died, "time": time, "kills": kills, "level": level,
		"boss_killed": boss_killed, "items": items, "currencies": cur, "keys": keys, "evolutions": evolutions_done,
		"tier": tier, "lost_items": lost, "dps": dps, "prolonged": prolonged, "biome": biome.name,
		"guided": guided, "key": cfg.get("key", {}), "biome_id": str(cfg.get("key", {}).get("biome", "ruinas")),
		"class": str(GameState.chr["class"]), "curse": int(curse), "prolong_min": prolong_minutes(),
		"pinnacle": cfg.get("pinnacle", false), "daily": cfg.get("daily", false), "daily_date": str(cfg.get("daily_date", "")),
		"picks": picks.duplicate(), "offers": offers.duplicate(),
		"skills": skills.slots.map(func(s): return {"gem": s.gem, "level": int(s.level), "evolved": s.evolved}),
	}
	if bot:
		_bot_report(result)
		return
	hud.show_end(result)

func leave(result: Dictionary) -> void:
	GameState.finish_run(result)

func banner(text: String, color: Color, dur: float = 2.2) -> void:
	if hud != null:
		hud.banner(text, color, dur)

func toast(text: String, color: Color) -> void:
	if hud != null:
		hud.toast(text, color)

# ================================================================== boneco de treino
func _tick_dummy(_dt: float) -> void:
	if dummy_handle >= 0 and horde.IsAlive(dummy_handle):
		if float(horde.GetHp(dummy_handle)) < 500000.0:
			horde.SetHp(dummy_handle, 1000000.0)

func dummy_spawn(kind: String, n: int) -> void:
	var at: Vector2 = arena.random_point_near(player.pos, 8.0, 12.0)
	if is_nan(at.x):
		return
	director.update_scaling()
	if kind == "rare":
		director.spawn_rare(at, 0)
	else:
		director.spawn_pack(kind, at, n)

func dummy_reset() -> void:
	horde.ResetSkillDamage()
	dummy_t0 = time

# ================================================================== bot (simulador headless, GDD §16.9)
func _bot_input(dt: float) -> Vector2:
	bot_t -= dt
	var p: Vector2 = player.pos
	# com Estandarte, o bot para 1,6 s a cada 6 s para cravá-lo
	if fmod(time, 6.0) < 1.6 and not skills.ext._slot_of_type("banner").is_empty():
		return Vector2.ZERO
	if bot_t <= 0.0:
		bot_t = 0.25
		var away := Vector2.ZERO
		var h: int = horde.Nearest(p.x, p.y, 7.0)
		if h >= 0:
			var ep: Vector2 = horde.GetPos(h)
			away = (p - ep).normalized()
		var to_center := -p / 48.0
		var tangent := Vector2(-p.y, p.x).normalized() if p.length() > 6.0 else Vector2(1, 0)
		var goal := Vector2.ZERO
		for it in interactables:
			if p.distance_to(it.pos) < 40.0:
				goal = ((it.pos as Vector2) - p).normalized() * 1.6
				break
		bot_dir = (away * 1.4 + tangent * 0.7 + to_center * 2.2 + goal).normalized()
	return bot_dir

func _bot_pick(options: Array) -> Dictionary:
	for kind in ["gem", "new", "frag", "boon"]:
		for c in options:
			if c.kind == kind:
				return c
	return options[0]

func _bot_report(result: Dictionary) -> void:
	if OS.get_cmdline_user_args().has("--vfxstats"):
		print("VFXSTATS ", JSON.stringify({"vfx": vfx.stats, "fx": fx.stats}))
	var parts: Array = []
	for d in result.dps:
		parts.append("%s(nv%d)=%d" % [d.name, d.level, int(d.dmg)])
	print("RUN_RESULT victory=%s died=%s time=%.0f kills=%d level=%d boss=%s items=%d keys=%d evo=%s dmg_taken=%d | %s" % [
		result.victory, result.died, result.time, result.kills, result.level, result.boss_killed,
		result.items.size(), result.keys.size(), str(result.evolutions), int(damage_taken_total), ", ".join(parts)])
	GameState.no_save = true
	if not cfg.get("to_hub", false) and OS.get_cmdline_user_args().has("--metrics"):
		Metrics.record(result)   # lotes do bot para balancear (o caminho normal grava em finish_run)
	if cfg.get("to_hub", false):
		hud.show_end(result)
		leave(result)
		return
	get_tree().quit()
