class_name Visuals
extends RefCounted
## Liga os assets de personagens ao jogo:
##  - horda: malhas assadas + VAT (tools/bake_characters.gd) entregues à simulação C#;
##  - jogador e lacaios: o FBX com esqueleto e AnimationPlayer (poucos na tela).

const BAKED := "res://assets/baked"
const CHAR_DIR := "res://assets/characters/FBX Assets/Characters"
const WEAPON_DIR := "res://assets/characters/FBX Assets/Weapons and Others"
const ANIM_PREFIX := "RigPawn|"

## Aparência por classe: [modelo, [[arma, osso, rotação em graus], ...]]
const CLASS_LOOK := {
	"vanguarda": ["hero_m", [["sword", "DEF_hand_R", Vector3.ZERO], ["shield_round", "DEF_hand_L", Vector3.ZERO]]],
	"cacadora": ["hero_f", [["crossbow_a", "DEF_hand_R", Vector3.ZERO]]],
	"arcanista": ["maga", [["staff_orb", "DEF_hand_R", Vector3.ZERO]], {"no_helmet": true}],
}

## Encaixe das armas na mão (base e deslocamento no espaço do osso DEF_hand_*), por tipo de arma.
## As malhas têm a empunhadura na origem e a lâmina para −Y; o osso da mão tem +Y para os dedos
## (para baixo em idle), então sem ajuste a arma subia por dentro do braço e atravessava cabeça/chapéu.
## Calculado na pose idle (igual nos três heróis) a partir da direção desejada no mundo:
##   espada/adaga para a frente e um pouco para baixo · cajado inclinado à frente (fora da aba do chapéu) ·
##   escudo com a face para fora do braço · arco na vertical · orbe acima da mão · besta apontada à frente.
## Ferramentas: tools/weapon_fit.tscn (folha de renders) e tools/weapon_fit_editor.tscn (ajuste no editor).
## Os valores valem são os de assets/weapon_fit.json (editável no editor); esta tabela é o padrão de fábrica.
const WEAPON_FIT_PATH := "res://assets/weapon_fit.json"
static var _fit_data: Dictionary = {}
const WEAPON_FIT := {
	"sword": [Basis(Vector3(0.348, -0.879, 0.326), Vector3(0.088, -0.316, -0.945), Vector3(0.933, 0.358, -0.032)), Vector3(0.0, 0.0, 0.0)],
	"dagger": [Basis(Vector3(0.295, -0.829, 0.475), Vector3(0.159, -0.447, -0.880), Vector3(0.942, 0.335, -0.000)), Vector3(0.0, 0.0, 0.0)],
	"staff": [Basis(Vector3(-0.588, 0.381, 0.714), Vector3(-0.466, 0.562, -0.684), Vector3(-0.661, -0.735, -0.153)), Vector3(0.0008, 0.0004, 0.0016)],
	"focus": [Basis(Vector3(0.386, -0.902, -0.193), Vector3(-0.201, 0.122, -0.972), Vector3(0.900, 0.414, -0.135)), Vector3(-0.0001, 0.0, 0.0005)],
	"crossbow": [Basis(Vector3(-0.891, -0.418, -0.176), Vector3(0.170, 0.052, -0.984), Vector3(0.421, -0.907, 0.025)), Vector3(-0.0001, 0.0, 0.0007)],
	"shield": [Basis(Vector3(-0.448, 0.189, -0.874), Vector3(-0.301, -0.952, -0.052), Vector3(-0.842, 0.240, 0.484)), Vector3(-0.0021, -0.0011, 0.0006)],
	"bow": [Basis(Vector3(-0.293, -0.954, 0.067), Vector3(0.086, 0.044, 0.995), Vector3(-0.952, 0.297, 0.069)), Vector3(-0.0005, 0.0001, 0.0009)],
	"orb": [Basis(Vector3(0.952, -0.297, -0.069), Vector3(0.301, 0.952, 0.052), Vector3(0.050, -0.070, 0.996)), Vector3(-0.0016, -0.0003, 0.0015)],
}
## Dados de encaixe (assets/weapon_fit.json), com cache. reload_weapon_fit() relê depois de salvar.
static func weapon_fit_data() -> Dictionary:
	if _fit_data.is_empty():
		var d = null
		if FileAccess.file_exists(WEAPON_FIT_PATH):
			d = JSON.parse_string(FileAccess.get_file_as_string(WEAPON_FIT_PATH))
		_fit_data = d if typeof(d) == TYPE_DICTIONARY else {}
		for k in ["kinds", "weapons", "models"]:
			if typeof(_fit_data.get(k)) != TYPE_DICTIONARY:
				_fit_data[k] = {}
	return _fit_data

static func reload_weapon_fit() -> void:
	_fit_data = {}

static func fit_to_dict(t: Transform3D) -> Dictionary:
	var b := t.basis
	return {"basis": [b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z], "origin": [t.origin.x, t.origin.y, t.origin.z]}

static func fit_from_dict(d: Dictionary) -> Transform3D:
	var a: Array = d.get("basis", [1, 0, 0, 0, 1, 0, 0, 0, 1])
	var o: Array = d.get("origin", [0, 0, 0])
	return Transform3D(Basis(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8])), Vector3(o[0], o[1], o[2]))

## Encaixe de uma arma num modelo. Prioridade: modelo+arma > arma > modelo+tipo > tipo > padrão de fábrica.
static func weapon_fit(model: String, weapon: String) -> Transform3D:
	var d := weapon_fit_data()
	var kind := weapon_fit_kind(weapon)
	for pair in [[d.models, model + "|" + weapon], [d.weapons, weapon], [d.models, model + "|" + kind], [d.kinds, kind]]:
		if (pair[0] as Dictionary).has(pair[1]):
			return fit_from_dict(pair[0][pair[1]])
	var f: Array = WEAPON_FIT.get(kind, WEAPON_FIT.sword)
	return Transform3D(f[0], f[1])

## Tipo de encaixe de uma arma: FBX do pacote pelo nome, equipamento gerado pelo "kind" do manifesto.
static func weapon_fit_kind(weapon: String) -> String:
	var kind := str(gear().get(weapon, {}).get("kind", ""))
	match kind:
		"espada":
			return "sword"
		"adaga":
			return "dagger"
		"cajado":
			return "staff"
		"varinha":
			return "focus"
		"arco":
			return "bow"
		"escudo":
			return "shield"
		"orbe":
			return "orb"
	if weapon.begins_with("shield"):
		return "shield"
	if weapon.begins_with("crossbow"):
		return "crossbow"
	if weapon in ["staff", "staff_orb", "spear", "pitchfork", "scythe", "shovel"]:
		return "staff"
	if weapon == "arrow":
		return "dagger"
	return "sword"

static var _meta: Dictionary = {}
static var _shader: Shader

static func meta() -> Dictionary:
	if _meta.is_empty():
		var path := BAKED.path_join("characters.json")
		if FileAccess.file_exists(path):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
			if typeof(parsed) == TYPE_DICTIONARY:
				_meta = parsed
	return _meta

## Família de inimigos por bioma (tools/character_maker.tscn): tipo (idx) -> papel; o modelo é "<bioma>_<papel>".
## Sem a família exportada (ou com --nofamilies), vale o "model" do DB.ENEMIES.
const FAMILY_ROLE := {0: "enxame", 1: "bruto", 2: "atirador", 3: "xama", 4: "explosivo", 5: "invocador", 6: "raro", 7: "chefe"}

## Variações (<modelo>_v1.._v5, tools/scripts/make_family_variants.py): cada tipo sorteia uma versão por run
## (a horda tem uma malha por tipo). A escolha vale por alguns segundos, para type_color e setup_horde,
## chamados juntos na montagem da run, verem a mesma; a run seguinte sorteia de novo.
## --fvariant=N fixa a variação (0 = base) para capturas e testes.
const FAMILY_VARIANTS := 5
static var _variant_pick: Dictionary = {}
static var _variant_t := -100000

static func family_model(e: Dictionary, biome_id: String) -> String:
	if biome_id == "" or not FAMILY_ROLE.has(int(e.idx)) or OS.get_cmdline_user_args().has("--nofamilies"):
		return ""
	var model := "%s_%s" % [biome_id, FAMILY_ROLE[int(e.idx)]]
	if not meta().has(model):
		return ""
	var now := Time.get_ticks_msec()
	if now - _variant_t > 3000:
		_variant_pick.clear()
	_variant_t = now
	if not _variant_pick.has(model):
		var options: Array = [model]
		for n in range(1, FAMILY_VARIANTS + 1):
			if meta().has("%s_v%d" % [model, n]):
				options.append("%s_v%d" % [model, n])
		var forced := -1
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--fvariant="):
				forced = int(a.trim_prefix("--fvariant="))
		_variant_pick[model] = options[clampi(forced, 0, options.size() - 1)] if forced >= 0 else options[randi() % options.size()]
	return _variant_pick[model]

## Modelo da horda para um tipo neste bioma ("" = cilindro).
static func horde_model(e: Dictionary, biome_id: String = "") -> String:
	var model := family_model(e, biome_id)
	if model == "":
		model = e.get("model", "")
	return model if meta().has(model) else ""

## Entrega os modelos assados à simulação. Tipos sem "model" (ou sem bake) continuam cilindros.
static func setup_horde(horde: Node, biome_id: String = "") -> void:
	if OS.get_cmdline_user_args().has("--nomodels"):
		return
	if _shader == null:
		_shader = load("res://run/vat_horde.gdshader")
	for id in DB.ENEMIES:
		var e: Dictionary = DB.ENEMIES[id]
		var model := horde_model(e, biome_id)
		if model == "":
			continue
		var mesh_path := BAKED.path_join(model + ".mesh.res")
		var vat_path := BAKED.path_join(model + ".vat.res")
		if not ResourceLoader.exists(mesh_path) or not ResourceLoader.exists(vat_path):
			continue
		var mat := ShaderMaterial.new()
		mat.shader = _shader
		mat.set_shader_parameter("vat", load(vat_path))
		mat.set_shader_parameter("frames", float(meta()[model].get("frames", 16)))
		horde.SetTypeModel(e.idx, load(mesh_path), mat, float(e.get("mscale", 1.0)), float(e.get("anim", 1.2)))

## Cor/tinta que a simulação usa por tipo: com modelo, é uma tinta sobre as cores do personagem.
## Os modelos de família já vêm na paleta do bioma: a tinta desfaz o escurecimento que a simulação
## aplica com o enemy_tint (tipos 0–5), e o Raro fica só levemente dourado.
static func type_color(e: Dictionary, biome_id: String = "") -> Color:
	if family_model(e, biome_id) != "":
		if int(e.idx) == 6:
			return Color(1.3, 1.15, 0.8)
		if int(e.idx) < 6:
			var t: Color = DB.BIOMES[biome_id].enemy_tint
			return Color(1.0 / (0.45 + 0.55 * t.r), 1.0 / (0.45 + 0.55 * t.g), 1.0 / (0.45 + 0.55 * t.b))
		return Color.WHITE
	if e.get("model", "") != "" and meta().has(e.model):
		return e.get("tint", Color.WHITE)
	return e.color

## Personagem do jogador. `equipment` (slot -> item) veste o que está equipado com o equipamento gerado
## (item_<base>); sem ele, usa o equipamento do personagem ativo. Slots sem item ou sem malha gerada
## ficam com o visual padrão da classe (CLASS_LOOK).
static func make_class_actor(class_id: String, height: float, equipment = null, appearance = null) -> Actor:
	var look: Array = CLASS_LOOK.get(class_id, CLASS_LOOK.vanguarda)
	var a := make_actor(look[0], height)
	if equipment == null and GameState.chr.get("class", "") == class_id:
		equipment = GameState.chr.get("equipment", {})
	var eq: Dictionary = equipment if typeof(equipment) == TYPE_DICTIONARY else {}
	var weapon := _gear_name(eq.get("weapon"))
	var offhand := _gear_name(eq.get("offhand"))
	var bow := weapon != "" and str(gear().get(weapon, {}).get("kind", "")) == "arco"
	if weapon != "":
		a.attach_weapon(weapon, "DEF_hand_L" if bow else "DEF_hand_R")
	if offhand != "" and not bow and str(gear().get(offhand, {}).get("kind", "")) != "aljava":
		a.attach_weapon(offhand, "DEF_hand_L")
	for w in look[1]:
		var hand: String = w[1]
		var taken := (hand == "DEF_hand_R" and weapon != "") or (hand == "DEF_hand_L" and (offhand != "" or bow))
		if not taken:
			a.attach_weapon(w[0], w[1], w[2])
	var flags: Dictionary = look[2] if look.size() > 2 else {}
	for slot in ["armor", "boots", "helmet"]:
		if slot == "helmet" and flags.get("no_helmet", false):
			continue
		var g := _gear_name(eq.get(slot))
		if g != "":
			a.attach_gear(g)
	if appearance == null:
		appearance = GameState.data.get("chars", {}).get(class_id, {}).get("look", {})
	apply_look(a, look[0], appearance)
	return a

## Partes recoloríveis de cada modelo de herói: superfícies (FBX com material por peça) ou
## cores-chave de vértice (personagens do criador, paleta do recipe).
const LOOK_PARTS := {
	"hero_m": {"robe": [4], "trim": [6]},
	"hero_f": {"robe": [2], "trim": [3]},
	"maga": {"robe_key": Color("#3d3a55"), "trim_key": Color("#b39a5c")},
}
static var _recolor: Shader

## Aparência escolhida na criação ({robe, trim, build}: índices de DB.LOOK_*); 0 = cores originais.
static func apply_look(a: Actor, model: String, look) -> void:
	if a == null or not a.ok or typeof(look) != TYPE_DICTIONARY:
		return
	var robe: Color = DB.LOOK_ROBES[clampi(int(look.get("robe", 0)), 0, DB.LOOK_ROBES.size() - 1)][1]
	var trim: Color = DB.LOOK_TRIMS[clampi(int(look.get("trim", 0)), 0, DB.LOOK_TRIMS.size() - 1)][1]
	var w: float = DB.LOOK_BUILDS[clampi(int(look.get("build", 1)), 0, DB.LOOK_BUILDS.size() - 1)][1]
	var body: Node3D = a.get_child(0) if a.get_child_count() > 0 else null
	if body != null:
		if not body.has_meta("base_scale"):
			body.set_meta("base_scale", body.scale.y)
		var s: float = body.get_meta("base_scale")
		body.scale = Vector3(s * w, s, s * w)
	var parts: Dictionary = LOOK_PARTS.get(model, {})
	if parts.is_empty() or a.skeleton == null:
		return
	for mi in a.skeleton.get_children():
		if not (mi is MeshInstance3D) or str(mi.name).begins_with("gear_"):
			continue
		var m: MeshInstance3D = mi
		if parts.has("robe_key"):
			if robe.a <= 0.0 and trim.a <= 0.0:
				m.material_override = null
				continue
			if _recolor == null:
				_recolor = load("res://assets/shaders/recolor_vc.gdshader")
			var sm := ShaderMaterial.new()
			sm.shader = _recolor
			sm.set_shader_parameter("robe_key", _vc(parts.robe_key))
			sm.set_shader_parameter("trim_key", _vc(parts.trim_key))
			sm.set_shader_parameter("robe_on", robe.a > 0.0)
			sm.set_shader_parameter("trim_on", trim.a > 0.0)
			sm.set_shader_parameter("robe_col", _vc(robe))
			sm.set_shader_parameter("trim_col", _vc(trim))
			m.material_override = sm
		else:
			for i in m.mesh.get_surface_count():
				m.set_surface_override_material(i, null)
			for key in [["robe", robe], ["trim", trim]]:
				var col: Color = key[1]
				if col.a <= 0.0:
					continue
				for i in parts[key[0]]:
					if i >= m.mesh.get_surface_count():
						continue
					var src = m.mesh.surface_get_material(i)
					var mat: StandardMaterial3D = src.duplicate() if src is StandardMaterial3D else StandardMaterial3D.new()
					mat.albedo_color = col
					mat.vertex_color_use_as_albedo = false
					m.set_surface_override_material(i, mat)

## Cor do jeito que o shader compara com a cor de vértice (sRGB, como o criador grava).
static func _vc(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)

## Nome do equipamento gerado de um item ("" se não houver malha para a base dele).
static func _gear_name(item) -> String:
	if typeof(item) != TYPE_DICTIONARY:
		return ""
	var un := "uniq_" + str(item.get("unique", ""))
	if str(item.get("unique", "")) != "" and gear().has(un):
		return un
	var n := "item_" + str(item.get("base", ""))
	return n if gear().has(n) else ""

# ---------------------------------------------------------------- equipamento gerado
# tools/character_maker.tscn (aba Equipamentos) grava malhas em assets/generated/gear e ícones em
# assets/generated/icons. Nomes: item_<base do ItemDB>, gem_<gema>, sup_<suporte>, cur_<moeda>.
const GEAR_DIR := "res://assets/generated/gear"
const ICON_DIR := "res://assets/generated/icons"

static var _gear: Dictionary = {}
static var _icons: Dictionary = {}

## Manifesto do equipamento gerado ({nome: {kind, slot, skinned, mesh, icon, ...}}).
static func gear() -> Dictionary:
	if _gear.is_empty():
		var path := GEAR_DIR.path_join("gear.json")
		if FileAccess.file_exists(path):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
			if typeof(parsed) == TYPE_DICTIONARY:
				_gear = parsed
	return _gear

## Malha de uma arma: FBX do pacote (sword, staff_orb...) ou equipamento gerado (item_sword...).
## As duas estão no mesmo espaço (empunhadura na origem, lâmina para −Y), então servem na mão sem ajuste.
static func weapon_mesh(weapon: String) -> Mesh:
	var path := WEAPON_DIR.path_join(weapon + ".fbx")
	if ResourceLoader.exists(path):
		var src: Node3D = (load(path) as PackedScene).instantiate()
		var meshes := src.find_children("*", "MeshInstance3D", true, false)
		var mesh: Mesh = null if meshes.is_empty() else (meshes[0] as MeshInstance3D).mesh
		src.free()
		return mesh
	var gpath := GEAR_DIR.path_join(weapon + ".mesh.res")
	if ResourceLoader.exists(gpath) and not bool(gear().get(weapon, {}).get("skinned", false)):
		return load(gpath)
	return null

## Ícone 128×128 (fundo transparente) de um equipamento gerado; null se não houver.
static func icon(name_: String) -> Texture2D:
	if _icons.has(name_):
		return _icons[name_]
	var path := ICON_DIR.path_join(name_ + ".png")
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path)
	elif FileAccess.file_exists(path):
		# ícone recém-gerado e ainda não importado pelo editor
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null and not img.is_empty():
			tex = ImageTexture.create_from_image(img)
	_icons[name_] = tex
	return tex

## Esquece o cache (depois de reexportar equipamento com o jogo/ferramenta aberto).
static func reload_gear() -> void:
	_gear = {}
	_icons.clear()

static func item_icon(base_id: String) -> Texture2D:
	return icon("item_" + base_id)

## Ícone de um item do jogo (Dictionary do Items); null se não for item ou não houver ícone.
static func item_icon_for(item) -> Texture2D:
	if typeof(item) != TYPE_DICTIONARY:
		return null
	if str(item.get("unique", "")) != "":
		var u := icon("uniq_" + str(item.unique))   # Único com visual próprio (receita uniq_<id>)
		if u != null:
			return u
	return item_icon(str(item.get("base", "")))

## Põe um ícone (até `max_w` px) num botão da UI; não faz nada sem textura.
static func set_button_icon(b: Button, tex: Texture2D, max_w: int = 36) -> void:
	if tex == null:
		return
	b.icon = tex
	b.add_theme_constant_override("icon_max_width", max_w)

## TextureRect quadrado para um ícone (vazio se `tex` for null).
static func icon_rect(tex: Texture2D, px: int = 40) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.custom_minimum_size = Vector2(px, px)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return r

static func gem_icon(gem_id: String) -> Texture2D:
	return icon("gem_" + gem_id)

static func support_icon(support_id: String) -> Texture2D:
	return icon("sup_" + support_id)

## Malha de arma normalizada: maior eixo alinhado a +X, centrada, com `length` metros.
static func weapon_node(weapon: String, length: float) -> Node3D:
	var mesh := weapon_mesh(weapon)
	if mesh == null:
		return null
	var aabb := mesh.get_aabb()
	var axis := aabb.get_longest_axis_index()
	var holder := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var sc := length / maxf(aabb.get_longest_axis_size(), 0.00001)
	var rot := Basis()
	if axis == Vector3.AXIS_Y:
		rot = Basis(Vector3(0, 0, 1), -PI * 0.5)
	elif axis == Vector3.AXIS_Z:
		rot = Basis(Vector3(0, 1, 0), PI * 0.5)
	var b := rot.scaled(Vector3.ONE * sc)
	mi.transform = Transform3D(b, -(b * aabb.get_center()))
	holder.add_child(mi)
	return holder

## Personagem com esqueleto (jogador, lacaios). Devolve um Actor já escalado para `height` metros.
static func make_actor(model: String, height: float) -> Actor:
	var a := Actor.new()
	a.build(model, height)
	return a


class Actor extends Node3D:
	var anim: AnimationPlayer
	var skeleton: Skeleton3D
	var current := ""
	var ok := false

	var model_name := ""

	func build(model: String, height: float) -> void:
		model_name = model
		if OS.get_cmdline_user_args().has("--noactor"):
			return
		var path := Visuals.CHAR_DIR.path_join(model + ".fbx")
		if not ResourceLoader.exists(path):
			# personagem gerado (tools/character_maker.tscn): a cena com esqueleto vem do characters.json
			path = str(Visuals.meta().get(model, {}).get("scene", ""))
			if path == "" or not ResourceLoader.exists(path):
				return
		var inst: Node3D = (load(path) as PackedScene).instantiate()
		var raw: float = float(Visuals.meta().get(model, {}).get("height", 2.6))
		inst.scale = Vector3.ONE * (height / raw)
		add_child(inst)
		var players := inst.find_children("*", "AnimationPlayer", true, false)
		var skels := inst.find_children("*", "Skeleton3D", true, false)
		if players.is_empty() or skels.is_empty():
			return
		anim = players[0]
		skeleton = skels[0]
		ok = true
		for n in anim.get_animation_list():
			var a: Animation = anim.get_animation(n)
			if n.contains("idle") or n.contains("run") or n.contains("walk"):
				a.loop_mode = Animation.LOOP_LINEAR

	func play(clip: String, speed: float = 1.0, blend: float = 0.12) -> void:
		if not ok or current == clip:
			if ok:
				anim.speed_scale = speed
			return
		var full := Visuals.ANIM_PREFIX + clip
		if not anim.has_animation(full):
			return
		current = clip
		anim.play(full, blend, speed)

	## Aponta a frente do modelo (+Z) para a direção (x, z) no chão.
	func face(dir: Vector2, weight: float = 1.0) -> void:
		if dir.length_squared() < 0.0001:
			return
		var target := atan2(dir.x, dir.y)
		rotation.y = lerp_angle(rotation.y, target, clampf(weight, 0.0, 1.0))

	## Prende uma arma (FBX do pacote ou equipamento gerado "item_...") num osso da mão.
	func attach_weapon(weapon: String, bone: String = "DEF_hand_R", rot_deg: Vector3 = Vector3.ZERO, offset: Vector3 = Vector3.ZERO) -> void:
		if not ok or skeleton.find_bone(bone) < 0:
			return
		var mesh := Visuals.weapon_mesh(weapon)
		if mesh == null:
			return
		var att := BoneAttachment3D.new()
		att.bone_name = bone
		skeleton.add_child(att)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		if rot_deg == Vector3.ZERO and offset == Vector3.ZERO:
			# encaixe da arma neste modelo (assets/weapon_fit.json; ver Visuals.weapon_fit)
			mi.transform = Visuals.weapon_fit(model_name, weapon)
		else:
			mi.rotation_degrees = rot_deg
			mi.position = offset
		att.add_child(mi)

	## Veste uma armadura gerada (elmo, peitoral, botas: malha com skin no esqueleto do pacote).
	## Devolve o nó (null se não existir); remove_gear(nome) tira.
	func attach_gear(name_: String) -> MeshInstance3D:
		if not ok:
			return null
		var info: Dictionary = Visuals.gear().get(name_, {})
		var path := Visuals.GEAR_DIR.path_join(name_ + ".mesh.res")
		if not bool(info.get("skinned", false)) or not ResourceLoader.exists(path):
			return null
		remove_gear(name_)
		var mi := MeshInstance3D.new()
		mi.name = "gear_" + name_
		mi.mesh = load(path)
		skeleton.add_child(mi)
		mi.skeleton = NodePath("..")
		mi.skin = skeleton.create_skin_from_rest_transforms()
		return mi

	func remove_gear(name_: String) -> void:
		if ok and skeleton.has_node("gear_" + name_):
			var n := skeleton.get_node("gear_" + name_)
			skeleton.remove_child(n)
			n.queue_free()

	## Tinta por cima do modelo (ex.: lacaios azulados, flash de dano).
	func set_overlay(color: Color) -> void:
		if not ok:
			return
		for mi in find_children("*", "MeshInstance3D", true, false):
			if color.a <= 0.0:
				(mi as MeshInstance3D).material_overlay = null
			else:
				var m := StandardMaterial3D.new()
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.albedo_color = color
				(mi as MeshInstance3D).material_overlay = m
