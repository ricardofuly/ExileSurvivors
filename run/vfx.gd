extends Node3D
## VFX dos pacotes de assets, com orçamento fixo (GDD §14.2):
##  - flipbooks (Stylized VFX Pack): explosões, cortes, colunas de fogo — sprites em pool;
##  - MagicArea (Magic Circles 3D): círculos e ondas no chão — auras, zonas, altar;
##  - StormFX (Storm & Wind 3D): raios do céu e rajadas de vento;
##  - ExplosionFX (BinbunVFX): explosões grandes de partículas — poucas ao mesmo tempo;
##  - Edgeflux: cortes de espada, rastros de lâmina e faíscas de acerto;
##  - Tornado VFX: malhas de tornado.
## Quando o orçamento estoura, o efeito simplesmente não toca (os discos de run/fx.gd continuam).

const FB_DIR := "res://assets/effects/stylized-vfx-pack-17-effects/stylized-vfx-pack-17-effects/%s/layers/%s.png"
## nome -> [efeito, camada, quadros, colunas, ms por quadro]
const SHEETS := {
	"fire_impact": ["fireball-3d", "impact-ball", 13, 7, 54.3],
	"fire_glow": ["fireball-3d", "impact-glow", 8, 7, 47.5],
	"eruption": ["ground-fire-eruption-2d", "column-column", 14, 12, 64.3],
	"blast": ["ground-fire-eruption-2d", "blast-ball", 13, 9, 54.3],
	"smoke": ["ground-fire-eruption-2d", "smoke", 16, 10, 75.0],
	"purple_impact": ["purple-fire-rain-2d", "impact-ball", 13, 7, 54.3],
	"slash_hit": ["sword-slash-hit-2d", "impact-cut", 16, 5, 26.25],
	"slash_sparks": ["sword-slash-hit-2d", "impact-sparks", 6, 5, 26.25],
	"rocket_impact": ["rocket-barrage-3d", "impact-ball", 19, 6, 57.0],
}
const FLIP_POOL := 56
const MAX_MAGIC := 44
const MAX_STRIKES := 10
const MAX_EXPLOSIONS := 2      # cada uma são centenas de milhares de triângulos em partículas
const SLASH_POOL := 4
const HIT_POOL := 4

const EXPLOSIONS := {
	"ground": "res://assets/BinbunVFX_Vol2/ExplosionFX/effects/ground/vfx_ground_explosion_01.tscn",
	"air": "res://assets/BinbunVFX_Vol2/ExplosionFX/effects/air/vfx_air_explosion_01.tscn",
	"nuke": "res://assets/BinbunVFX_Vol2/ExplosionFX/effects/nuke/vfx_nuke_explosion_01.tscn",
}
const TORNADO_SCENE := "res://assets/vfx_tornado/node_3d.tscn"
const SLASH_PRESET := "res://addons/edgeflux_fx/presets/3d/slash_crescent_azure.tscn"
const HIT_PRESET := "res://addons/edgeflux_fx/presets/3d/hit_spark_steel.tscn"
const TRAIL_PRESET := "res://addons/edgeflux_fx/presets/3d/trail_steel.tscn"

var density := 1.0
var stats := {}               ## quantas vezes cada efeito foi pedido (auditoria de VFX: --vfxstats)
var enabled := true
var sheet_cache := {}
var flips: Array = []         # [Sprite3D, t, ms, frames, active]
var flip_cursor := 0
var magic_root: Node3D
var strike_root: Node3D
var explosion_root: Node3D
var slashes: Array = []
var slash_cursor := 0
var hits: Array = []
var hit_cursor := 0
var tornado_src := {}
var has_magic := false
var has_storm := false
var has_edgeflux := false

func _ready() -> void:
	enabled = not OS.get_cmdline_user_args().has("--novfx")
	has_magic = ResourceLoader.exists("res://addons/magic_circles/magic_area.gd")
	has_storm = ResourceLoader.exists("res://addons/storm_wind/storm_fx.gd")
	has_edgeflux = ResourceLoader.exists(SLASH_PRESET)
	magic_root = Node3D.new()
	add_child(magic_root)
	strike_root = Node3D.new()
	add_child(strike_root)
	explosion_root = Node3D.new()
	add_child(explosion_root)
	for i in range(FLIP_POOL):
		var s := Sprite3D.new()
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.shaded = false
		s.visible = false
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		add_child(s)
		flips.append([s, 0.0, 50.0, 1, false])
	if has_edgeflux and enabled:
		for i in range(SLASH_POOL):
			var sl: Node3D = (load(SLASH_PRESET) as PackedScene).instantiate()
			sl.set("autoplay", false)
			sl.set("light_enabled", false)
			add_child(sl)
			slashes.append(sl)
		for i in range(HIT_POOL):
			var h: Node3D = (load(HIT_PRESET) as PackedScene).instantiate()
			h.set("autoplay", false)
			h.set("light_enabled", false)
			add_child(h)
			hits.append(h)

func tick(dt: float) -> void:
	var ms := dt * 1000.0
	for f in flips:
		if not f[4]:
			continue
		f[1] += ms
		var fr := int(f[1] / f[2])
		if fr >= f[3]:
			f[4] = false
			(f[0] as Sprite3D).visible = false
		else:
			(f[0] as Sprite3D).frame = fr

# ------------------------------------------------------------------ flipbooks
func _sheet(name_: String) -> Texture2D:
	if sheet_cache.has(name_):
		return sheet_cache[name_]
	var def: Array = SHEETS[name_]
	var path: String = FB_DIR % [def[0], def[1]]
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
	sheet_cache[name_] = tex
	return tex

## Toca um flipbook como sprite voltado para a câmera. size = altura em metros.
func flip(name_: String, x: float, z: float, size: float, y: float = 1.0, tint: Color = Color.WHITE, speed: float = 1.0) -> void:
	stats["flip:" + name_] = int(stats.get("flip:" + name_, 0)) + 1   # contagem para auditoria (--vfxstats)
	if not enabled or (density < 1.0 and randf() > density):
		return
	var tex := _sheet(name_)
	if tex == null:
		return
	var def: Array = SHEETS[name_]
	var f: Array = flips[flip_cursor]
	flip_cursor = (flip_cursor + 1) % FLIP_POOL
	var s: Sprite3D = f[0]
	var cols: int = def[3]
	var rows := int(ceil(float(def[2]) / cols))
	s.texture = tex
	s.hframes = cols
	s.vframes = rows
	s.frame = 0
	s.pixel_size = size / (float(tex.get_height()) / rows)
	s.modulate = tint
	s.position = Vector3(x, y, z)
	s.visible = true
	f[1] = 0.0
	f[2] = float(def[4]) / speed
	f[3] = int(def[2])
	f[4] = true

# ------------------------------------------------------------------ círculos mágicos
## Círculo/onda no chão. Persistente por padrão (pare com stop_magic); com `one_shot`, some sozinho.
func magic(preset: String, x: float, z: float, radius: float, one_shot: bool = false, duration: float = 1.0, rich: bool = false) -> Node3D:
	stats["magic:" + preset] = int(stats.get("magic:" + preset, 0)) + 1   # contagem para auditoria (--vfxstats)
	if not enabled or not has_magic or magic_root.get_child_count() >= MAX_MAGIC:
		return null
	var opts := {"position": Vector3(x, 0.15, z), "radius": radius, "particles": rich, "light": false}
	if one_shot:
		opts["one_shot"] = true
		opts["duration"] = duration
		opts["appear"] = 0.15
	return MagicArea.add(magic_root, preset, opts)

func stop_magic(node, fade: float = 0.4) -> void:
	if node != null and is_instance_valid(node):
		node.stop(fade)

func move_magic(node, x: float, z: float, radius: float = -1.0) -> void:
	if node != null and is_instance_valid(node):
		(node as Node3D).position = Vector3(x, 0.15, z)
		if radius > 0.0 and absf(float(node.radius) - radius) > 0.05:
			node.radius = radius

# ------------------------------------------------------------------ raios e vento
## Raio caindo do céu. style: storm | arcane | fire | toxic | holy | void
func strike(x: float, z: float, style: String = "storm", radius: float = 1.6) -> void:
	stats["strike:" + style] = int(stats.get("strike:" + style, 0)) + 1   # contagem para auditoria (--vfxstats)
	if not enabled or not has_storm or strike_root.get_child_count() >= MAX_STRIKES:
		return
	StormFX.add(strike_root, style + "_strike", {"position": Vector3(x, 0.0, z), "one_shot": true, "radius": radius, "height": 11.0, "light": false})

## Rajada de vento curta na direção dada (esquiva, estouro).
func gust(x: float, z: float, dir: Vector2, style: String = "air", radius: float = 1.6, duration: float = 0.35) -> void:
	stats["gust:" + style] = int(stats.get("gust:" + style, 0)) + 1   # contagem para auditoria (--vfxstats)
	if not enabled or not has_storm or strike_root.get_child_count() >= MAX_STRIKES:
		return
	StormFX.add(strike_root, style + "_gust", {"position": Vector3(x, 0.9, z), "rotation": Vector3(0, atan2(-dir.x, -dir.y), 0),
		"one_shot": true, "radius": radius, "height": 1.6, "duration": duration, "appear": 0.05, "light": false})

## Vento ambiente em loop preso a um nó (bioma do deserto).
func ambient_gust(parent: Node3D, style: String, radius: float) -> void:
	if not enabled or not has_storm:
		return
	StormFX.add(parent, style + "_gust", {"position": Vector3(0, 1.5, 0), "radius": radius, "height": 4.0, "light": false})

# ------------------------------------------------------------------ explosões grandes
func explosion(kind: String, x: float, z: float, scale_: float = 1.0) -> bool:
	stats["explosion:" + kind] = int(stats.get("explosion:" + kind, 0)) + 1   # contagem para auditoria (--vfxstats)
	if not enabled or explosion_root.get_child_count() >= MAX_EXPLOSIONS:
		return false
	var path: String = EXPLOSIONS.get(kind, "")
	if path == "" or not ResourceLoader.exists(path):
		return false
	var node: Node3D = (load(path) as PackedScene).instantiate()
	node.set("autoplay", false)
	node.set("one_shot", true)
	node.position = Vector3(x, 0.1, z)
	node.scale = Vector3.ONE * scale_
	explosion_root.add_child(node)
	node.connect("finished", node.queue_free)
	node.call("play")
	return true

# ------------------------------------------------------------------ corte e acerto (Edgeflux)
func slash(x: float, z: float, dir: Vector2, radius: float, arc_deg: float = 150.0) -> void:
	stats["slash"] = int(stats.get("slash", 0)) + 1   # contagem para auditoria (--vfxstats)
	if slashes.is_empty():
		return
	var s: Node3D = slashes[slash_cursor]
	slash_cursor = (slash_cursor + 1) % slashes.size()
	s.position = Vector3(x, 0.9, z)
	s.rotation = Vector3(0, atan2(-dir.x, -dir.y), 0)
	s.set("radius", radius)
	s.set("arc_degrees", clampf(arc_deg, 10.0, 360.0))
	s.set("band", clampf(radius * 0.22, 0.5, 1.4))
	s.set("intensity", 0.6)
	s.call("slash", slash_cursor % 2 == 0)

func hit(x: float, z: float, size: float = 1.0, y: float = 1.0) -> void:
	stats["hit"] = int(stats.get("hit", 0)) + 1   # contagem para auditoria (--vfxstats)
	if hits.is_empty():
		return
	var h: Node3D = hits[hit_cursor]
	hit_cursor = (hit_cursor + 1) % hits.size()
	h.set("size", size)
	h.call("hit", Vector3(x, y, z), Vector3.UP)

## Rastro de lâmina preso a um nó (lâminas orbitais). O rastro vai de `base` a `tip` no espaço do nó.
func add_trail(parent: Node3D, base: Vector3, tip: Vector3) -> void:
	if not enabled or not has_edgeflux or not ResourceLoader.exists(TRAIL_PRESET):
		return
	var t: Node3D = (load(TRAIL_PRESET) as PackedScene).instantiate()
	t.set("base_offset", base)
	t.set("tip_offset", tip)
	t.set("lifetime", 0.1)
	t.set("intensity", 0.45)
	t.set("light_enabled", false)
	parent.add_child(t)

# ------------------------------------------------------------------ cenas de efeito dos pacotes
## chave -> [cena, máximo simultâneo, vida em s]. Cada pacote tem seu jeito de tocar; scene() normaliza:
## desliga autoplay, toca uma vez, libera depois de `vida`. Com {"loop": true} fica até free_scene().
const SCENES := {
	# Hit & Impact (squigglyfish) — já trazem som
	"slam": ["res://fx/ground_slam/ground_slam.tscn", 3, 1.6],
	"crit": ["res://fx/critical_hit/critical_hit.tscn", 3, 1.0],
	"energy_hit": ["res://fx/energy_hit/energy_hit.tscn", 4, 1.0],
	"claw": ["res://fx/claw_swipe/claw_swipe.tscn", 3, 0.8],
	"shield_block": ["res://fx/shield_block/shield_block.tscn", 1, 1.2],
	"parry": ["res://fx/parry_flash/parry_flash.tscn", 1, 1.0],
	# Binbun Vol.2
	"zap": ["res://assets/BinbunVFX_Vol2/ElectricFX/effects/zap/vfx_zap_lightning_01.tscn", 4, 1.2],
	"ball_lightning": ["res://assets/BinbunVFX_Vol2/ElectricFX/effects/ball/vfx_ball_lightning_01.tscn", 4, 8.0],
	"dark_area": ["res://assets/BinbunVFX_Vol2/DarkMagicFX/effects/area/vfx_evil_area_01.tscn", 2, 2.0],
	"dark_ball": ["res://assets/BinbunVFX_Vol2/DarkMagicFX/effects/ball/vfx_ball_evil_01.tscn", 3, 2.0],
	"shatter": ["res://assets/BinbunVFX_Vol2/StatusFX/effects/status/vfx_status_shatter.tscn", 3, 1.5],
	"b_slash": ["res://assets/BinbunVFX_Vol2/BattleFX/effects/slash/vfx_blank_slash.tscn", 3, 1.0],
	"b_swing": ["res://assets/BinbunVFX_Vol2/BattleFX/effects/swing/vfx_blank_swing.tscn", 3, 1.0],
	"b_charge": ["res://assets/BinbunVFX_Vol2/BattleFX/effects/charge/vfx_blank_charge.tscn", 2, 1.5],
	"b_shield": ["res://assets/BinbunVFX_Vol2/BattleFX/effects/shield/vfx_blank_shield_01.tscn", 1, 1.5],
	"b_claw": ["res://assets/BinbunVFX_Vol2/BattleFX/effects/claw/vfx_blank_claw.tscn", 3, 1.0],
	# Binbun projéteis mágicos e loot
	"javelin": ["res://assets/BinbunVFX/magic_projectiles/effects/mprojectile_javelin/mprojectile_javelin_vfx_02.tscn", 6, 3.0],
	"orb_proj": ["res://assets/BinbunVFX/magic_projectiles/effects/mprojectile_basic/mprojectile_basic_vfx_01.tscn", 8, 6.0],
	"loot_rare": ["res://assets/BinbunVFX/loot_effects/effects/ground/ground_loot_vfx_rare.tscn", 6, 7.0],
	"loot_unique": ["res://assets/BinbunVFX/loot_effects/effects/ground/ground_loot_vfx_legendary.tscn", 3, 9.0],
	# Emberset
	"ember_blast": ["res://addons/emberset/effects/explosion/ground_blast_fire.tscn", 3, 1.6],
	"ember_zap": ["res://addons/emberset/effects/electric/electric_zap_blue.tscn", 3, 1.0],
	"ember_strike": ["res://addons/emberset/effects/lightning/lightning_strike.tscn", 3, 1.2],
	"ember_frozen": ["res://addons/emberset/effects/status/frozen.tscn", 2, 2.0],
	"ember_dark": ["res://addons/emberset/effects/dark/dark_orb_shadow.tscn", 3, 2.0],
	"ember_swing": ["res://addons/emberset/effects/slash/swing_fire.tscn", 3, 0.9],
	"ember_heavy": ["res://addons/emberset/effects/hit/hit_heavy_steel.tscn", 3, 0.9],
	"ember_shock": ["res://addons/emberset/effects/shield/bubble_shock.tscn", 2, 1.2],
	"ember_ice_charge": ["res://addons/emberset/effects/charge/charge_gather_ice.tscn", 4, 3.0],
	"ember_flame": ["res://addons/emberset/effects/flame/flame_hearth_medium.tscn", 12, 8.0],
	"ember_portal": ["res://addons/emberset/effects/portal/arcane_portal.tscn", 2, 6.0],
	# PixelDreamer
	"dash": ["res://addons/pd_move_vfx/effects/Dash_Ground.tscn", 2, 1.2],
	"landing": ["res://addons/pd_move_vfx/effects/Landing_Heavy.tscn", 2, 1.4],
	"splash": ["res://addons/pd_move_vfx/effects/Footstep_Water_PSX.tscn", 3, 1.0],
	"earth_spike": ["res://addons/pd_nature_vfx/effects/Earth_Spike.tscn", 4, 1.6],
	"leaf_burst": ["res://addons/pd_nature_vfx/effects/Leaf_Burst.tscn", 3, 1.4],
	"druid_circle": ["res://addons/pd_nature_vfx/effects/Druid_Circle_PSX.tscn", 1, 8.0],
	# Glacilux
	"ice_shards": ["res://addons/glacilux_fx/presets/3d/impact_shards.tscn", 3, 1.6],
}
const MAX_SCENES := 34

var scene_live := {}          # chave -> Array[Node3D]
var scene_total := 0

## Toca a cena de efeito `key` em `pos`. opts: yaw (rad), scale, size, loop, tint.
## Devolve o nó (ou null se o orçamento estourou ou o asset falta).
func scene(key: String, pos: Vector3, opts: Dictionary = {}) -> Node3D:
	stats["scene:" + key] = int(stats.get("scene:" + key, 0)) + 1   # contagem para auditoria (--vfxstats)
	if not enabled or not SCENES.has(key):
		return null
	if density < 1.0 and not opts.get("loop", false) and randf() > density:
		return null
	var def: Array = SCENES[key]
	var live: Array = scene_live.get(key, [])
	live = live.filter(func(n): return is_instance_valid(n))
	scene_live[key] = live
	if live.size() >= int(def[1]) or scene_total >= MAX_SCENES:
		return null
	if not ResourceLoader.exists(def[0]):
		return null
	var n: Node3D = (load(def[0]) as PackedScene).instantiate()
	var loop: bool = opts.get("loop", false)
	for prop in ["autoplay", "play_on_ready", "preview_in_editor", "preview"]:
		if prop in n:
			n.set(prop, false)
	if "one_shot" in n:
		n.set("one_shot", not loop)
	if "auto_free" in n:
		n.set("auto_free", false)
	for prop in ["light_enabled", "light_enable"]:
		if prop in n:
			n.set(prop, false)
	if opts.has("size") and "size" in n:
		n.set("size", float(opts.size))
	if opts.has("tint") and "tint" in n:
		n.set("tint", opts.tint)
	n.position = pos
	n.rotation.y = float(opts.get("yaw", 0.0))
	if opts.has("scale"):
		n.scale = Vector3.ONE * float(opts.scale)
	add_child(n)
	if n.has_method("play"):
		n.call_deferred("play")
	live.append(n)
	scene_total += 1
	n.tree_exited.connect(func(): scene_total -= 1)
	if not loop:
		var wr: WeakRef = weakref(n)  # o efeito pode sumir antes (fim da run): sem capturar o nó
		get_tree().create_timer(float(def[2])).timeout.connect(func():
			var o = wr.get_ref()
			if o != null:
				o.queue_free())
	return n

func free_scene(n) -> void:
	if n != null and is_instance_valid(n):
		if n.has_method("stop"):
			n.call("stop")
		var wr: WeakRef = weakref(n)
		get_tree().create_timer(0.6).timeout.connect(func():
			var o = wr.get_ref()
			if o != null:
				o.queue_free())

# ------------------------------------------------------------------ tornado
## Instancia um tornado do pacote. variant: "Blue" | "fire" | "poison". Devolve null se o asset faltar.
func make_tornado(variant: String = "Blue") -> Node3D:
	stats["tornado"] = int(stats.get("tornado", 0)) + 1   # contagem para auditoria (--vfxstats)
	if not enabled or not ResourceLoader.exists(TORNADO_SCENE):
		return null
	# a cena do pacote traz câmera e WorldEnvironment próprios: pega só o tornado e descarta o resto
	var root: Node = (load(TORNADO_SCENE) as PackedScene).instantiate()
	var t: Node3D = root.get_node_or_null("tornado " + variant)
	if t == null:
		root.free()
		return null
	root.remove_child(t)
	t.owner = null
	root.free()
	t.position = Vector3.ZERO
	# normaliza: raio da base ~1 m (quem chama escala pelo raio da skill)
	var box := AABB()
	var first := true
	for mi in t.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		var bb: AABB = m.transform * m.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	var holder := Node3D.new()
	if not first:
		var half_w := maxf(box.size.x, box.size.z) * 0.5
		var sc := 1.0 / maxf(half_w, 0.001)
		# a boca do funil é larga; limita a altura a ~3 m por metro de raio
		if box.size.y * sc > 2.7:
			sc = 2.7 / box.size.y
		t.scale = Vector3.ONE * sc
		t.position = Vector3(-box.get_center().x * sc, -box.position.y * sc, -box.get_center().z * sc)
	holder.add_child(t)
	return holder
