@tool
extends Node3D
## EDITOR DE ENCAIXE DAS ARMAS — abra tools/weapon_fit_editor.tscn no editor do Godot.
##
## 1. No Inspetor (com o nó raiz selecionado) escolha Personagem, Arma, Pose e o instante da pose.
## 2. A arma já fica selecionada (Preview › Mão … › "ARMA (mova e gire aqui)"); ajuste com os gizmos
##    de mover (W) e girar (E) do editor. Ao lado fica uma cópia de PERFIL que espelha a arma: confira
##    as duas vistas (de frente a arma pode parecer certa e estar apontando para a frente). Troque a
##    Pose (idle/corrida) para conferir se nada atravessa o corpo.
## 3. Volte ao nó raiz, escolha em "Salvar Para" o alcance do ajuste e clique em "Salvar Encaixe".
##      Tipo            → todas as armas do mesmo tipo (ex.: todas as espadas), em todos os modelos
##      Esta Arma       → só esta arma, em todos os modelos
##      Modelo + Tipo   → todas as armas do tipo, só neste personagem
##      Modelo + Arma   → só esta arma neste personagem
## Grava em assets/weapon_fit.json (o jogo lê ao iniciar). "Voltar ao Padrão" apaga o ajuste do
## alcance escolhido. Trocar personagem/arma/pose sem salvar descarta o ajuste em andamento.

const WEAPONS := "item_sword,item_dagger,item_staff,item_focus,item_bow,item_shield,item_orb,sword,sword_b,sword_small,blade,axe,hatchet,hammer,metal_club,shield,shield_round,shield_small,staff,staff_orb,spear,crossbow_a,scythe,pitchfork"
const MODELS := {"vanguarda": "hero_m", "cacadora": "hero_f", "arcanista": "maga"}
const LEFT_KINDS := ["bow", "shield", "orb"]

@export_enum("vanguarda", "cacadora", "arcanista") var character := "vanguarda":
	set(v):
		character = v
		_queue_rebuild()
@export_enum("item_sword", "item_dagger", "item_staff", "item_focus", "item_bow", "item_shield", "item_orb", "sword", "sword_b", "sword_small", "blade", "axe", "hatchet", "hammer", "metal_club", "shield", "shield_round", "shield_small", "staff", "staff_orb", "spear", "crossbow_a", "scythe", "pitchfork") var weapon := "item_sword":
	set(v):
		weapon = v
		_queue_rebuild()
@export_enum("idle_a", "run_a", "walk_a") var pose := "idle_a":
	set(v):
		pose = v
		_apply_pose()
@export_range(0.0, 1.0, 0.01) var pose_time := 0.3:
	set(v):
		pose_time = v
		_apply_pose()
@export_enum("Tipo", "Esta Arma", "Modelo + Tipo", "Modelo + Arma") var save_for := 0
@export_tool_button("Salvar Encaixe", "Save") var _btn_save = save_fit
@export_tool_button("Recarregar do Arquivo", "Reload") var _btn_reload = rebuild
@export_tool_button("Voltar ao Padrão", "Remove") var _btn_reset = reset_fit

var _root: Node3D
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _bone := -1
var _hand: Node3D                 ## segue o osso da mão (fora da cena instanciada, visível na árvore)
var _weapon_node: MeshInstance3D
var _info: Label3D
var _side: Array = []                 ## [esqueleto, mão, arma] da cópia de perfil (só espelha)
var _pending := false

func _ready() -> void:
	rebuild()

func _notification(what: int) -> void:
	# os nós de prévia não vão para o arquivo da cena
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		_clear()
	elif what == NOTIFICATION_EDITOR_POST_SAVE:
		rebuild.call_deferred()

func _queue_rebuild() -> void:
	if _pending or not is_inside_tree():
		return
	_pending = true
	rebuild.call_deferred()

func _clear() -> void:
	if _root != null and is_instance_valid(_root):
		remove_child(_root)
		_root.free()
	_root = null
	_weapon_node = null
	_anim = null
	_skel = null
	_hand = null
	_side = []
	_bone = -1

func _owner() -> Node:
	if Engine.is_editor_hint() and get_tree() != null and get_tree().edited_scene_root != null:
		return get_tree().edited_scene_root
	return null

## Monta o personagem, a pose e a arma na mão com o encaixe atual do arquivo.
func rebuild() -> void:
	_pending = false
	_clear()
	Visuals.reload_weapon_fit()
	var model: String = MODELS.get(character, "hero_m")
	var path := Visuals.CHAR_DIR.path_join(model + ".fbx")
	if not ResourceLoader.exists(path):
		path = str(Visuals.meta().get(model, {}).get("scene", ""))
	if path == "" or not ResourceLoader.exists(path):
		push_warning("Modelo não encontrado: " + model)
		return
	_root = Node3D.new()
	_root.name = "Preview"
	add_child(_root)
	var inst: Node3D = (load(path) as PackedScene).instantiate()
	var raw: float = float(Visuals.meta().get(model, {}).get("height", 2.6))
	inst.scale = Vector3.ONE * (2.0 / raw)
	_root.add_child(inst)
	var players := inst.find_children("*", "AnimationPlayer", true, false)
	var skels := inst.find_children("*", "Skeleton3D", true, false)
	if players.is_empty() or skels.is_empty():
		push_warning("Modelo sem esqueleto/animação: " + model)
		return
	_anim = players[0]
	var sk: Skeleton3D = skels[0]
	var kind := Visuals.weapon_fit_kind(weapon)
	var bone := "DEF_hand_L" if LEFT_KINDS.has(kind) else "DEF_hand_R"
	# a "mão" fica direto no Preview (a cena do modelo é instanciada e o editor esconde os filhos
	# dela): copia a pose do osso a cada quadro; a arma é filha dela, então o transform local da
	# arma é exatamente o encaixe no espaço do osso (o que vai para o arquivo)
	_skel = sk
	_bone = sk.find_bone(bone)
	_hand = Node3D.new()
	_hand.name = "Mão %s (segue o osso)" % ("esquerda" if bone.ends_with("L") else "direita")
	_root.add_child(_hand)
	_weapon_node = MeshInstance3D.new()
	_weapon_node.name = "ARMA (mova e gire aqui)"
	_weapon_node.mesh = Visuals.weapon_mesh(weapon)
	_weapon_node.transform = Visuals.weapon_fit(model, weapon)
	_hand.add_child(_weapon_node)
	_info = Label3D.new()
	_info.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_info.position = Vector3(0, 2.5, 0)
	_info.pixel_size = 0.004
	_info.font_size = 40
	_info.text = "%s · %s (tipo %s, mão %s)" % [character, weapon, kind, "esquerda" if bone.ends_with("L") else "direita"]
	_root.add_child(_info)
	# cópia de PERFIL ao lado (só espelha a arma; não aparece na árvore): de frente a arma pode
	# parecer certa e estar apontando para a frente/trás — aqui dá para ver as duas vistas juntas
	var side: Node3D = (load(path) as PackedScene).instantiate()
	side.scale = inst.scale
	side.position = Vector3(1.4, 0, 0)
	side.rotation.y = deg_to_rad(90)
	_root.add_child(side)
	for ap in side.find_children("*", "AnimationPlayer", true, false):
		(ap as AnimationPlayer).active = false
	var h2 := Node3D.new()
	_root.add_child(h2)
	var w2 := MeshInstance3D.new()
	w2.mesh = _weapon_node.mesh
	h2.add_child(w2)
	_side = [side.find_children("*", "Skeleton3D", true, false)[0], h2, w2]
	var lab := Label3D.new()
	lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lab.position = Vector3(1.4, 2.3, 0)
	lab.pixel_size = 0.004
	lab.font_size = 32
	lab.text = "vista de perfil (espelho)"
	_root.add_child(lab)
	# só a arma aparece na árvore de cena (para selecionar e usar os gizmos)
	var own := _owner()
	if own != null:
		_root.owner = own
		inst.owner = own
		_hand.owner = own
		_weapon_node.owner = own
		_info.owner = own
	_apply_pose()
	_sync_hand()
	_select_weapon.call_deferred()

func _process(_delta: float) -> void:
	_sync_hand()

## Mão = pose atual do osso no mundo (inclui a escala do esqueleto, igual ao BoneAttachment3D).
func _sync_hand() -> void:
	if _hand == null or not is_instance_valid(_hand) or _skel == null or not is_instance_valid(_skel) or _bone < 0:
		return
	_hand.global_transform = _skel.global_transform * _skel.get_bone_global_pose(_bone)
	if _side.size() == 3 and is_instance_valid(_side[0]):
		var sk2: Skeleton3D = _side[0]
		(_side[1] as Node3D).global_transform = sk2.global_transform * sk2.get_bone_global_pose(_bone)
		(_side[2] as Node3D).transform = _weapon_node.transform

## No editor, já deixa a arma selecionada (gizmos prontos para mover/girar).
func _select_weapon() -> void:
	if not Engine.is_editor_hint() or _weapon_node == null or not is_instance_valid(_weapon_node):
		return
	var ei = Engine.get_singleton("EditorInterface")
	if ei == null:
		return
	var sel = ei.get_selection()
	sel.clear()
	sel.add_node(_weapon_node)

func _apply_pose() -> void:
	if _anim == null or not is_instance_valid(_anim) or _skel == null or not is_instance_valid(_skel):
		return
	var full := Visuals.ANIM_PREFIX + pose
	if not _anim.has_animation(full):
		return
	# no editor o AnimationPlayer ignora play()/seek(): amostra as trilhas da animação e aplica a pose
	# direto no esqueleto (a mesma pose que o jogo mostra em idle/corrida)
	_anim.active = false
	var a := _anim.get_animation(full)
	var t := a.length * pose_time
	var skels: Array = [_skel]
	if _side.size() == 3 and is_instance_valid(_side[0]):
		skels.append(_side[0])
	for sk: Skeleton3D in skels:
		sk.reset_bone_poses()
		for i in a.get_track_count():
			var bi := sk.find_bone(String(a.track_get_path(i).get_concatenated_subnames()))
			if bi < 0:
				continue
			match a.track_get_type(i):
				Animation.TYPE_POSITION_3D:
					sk.set_bone_pose_position(bi, a.position_track_interpolate(i, t))
				Animation.TYPE_ROTATION_3D:
					sk.set_bone_pose_rotation(bi, a.rotation_track_interpolate(i, t))
				Animation.TYPE_SCALE_3D:
					sk.set_bone_pose_scale(bi, a.scale_track_interpolate(i, t))
	_sync_hand()

## Chave e seção do arquivo para o alcance escolhido em "Salvar Para".
func _target() -> Array:
	var model: String = MODELS.get(character, "hero_m")
	var kind := Visuals.weapon_fit_kind(weapon)
	match save_for:
		1:
			return ["weapons", weapon]
		2:
			return ["models", model + "|" + kind]
		3:
			return ["models", model + "|" + weapon]
	return ["kinds", kind]

func save_fit() -> void:
	if _weapon_node == null or not is_instance_valid(_weapon_node):
		push_warning("Nada para salvar: monte a prévia primeiro (Recarregar do Arquivo).")
		return
	var data := Visuals.weapon_fit_data().duplicate(true)
	var t := _target()
	data[t[0]][t[1]] = Visuals.fit_to_dict(_weapon_node.transform)
	_write(data)
	print("Encaixe salvo em weapon_fit.json → %s['%s']" % [t[0], t[1]])

func reset_fit() -> void:
	var data := Visuals.weapon_fit_data().duplicate(true)
	var t := _target()
	if (data[t[0]] as Dictionary).erase(t[1]):
		_write(data)
		print("Ajuste removido: %s['%s'] (vale o próximo nível da prioridade)" % [t[0], t[1]])
	else:
		print("Não havia ajuste em %s['%s']." % [t[0], t[1]])
	rebuild()

func _write(data: Dictionary) -> void:
	var f := FileAccess.open(Visuals.WEAPON_FIT_PATH, FileAccess.WRITE)
	if f == null:
		push_error("Não deu para gravar " + Visuals.WEAPON_FIT_PATH)
		return
	f.store_string(JSON.stringify(data, " "))
	f.close()
	Visuals.reload_weapon_fit()

