class_name CharRig
extends RefCounted
## Esqueletos e animações dos personagens gerados.
##
## Humanoide: copia os 16 ossos (nomes, hierarquia e poses de descanso) de um FBX do pacote e usa uma
## cópia da biblioteca de ~58 animações dele, gravada uma vez em assets/generated/anims_humanoid.res e
## compartilhada por todas as cenas geradas. Como os clipes têm chaves de POSIÇÃO absolutas para pélvis,
## coluna, cabeça e mãos, as juntas ficam onde o pacote as pôs: as proporções mudam na malha, não nos ossos.
##
## Quadrúpede e totem: esqueleto próprio (rotações de descanso = identidade, em unidades do personagem)
## e clipes escritos por código, com os mesmos nomes ("RigPawn|run_a"...) e a mesma estrutura de cena
## (raiz/RigPawn/Skeleton3D + raiz/AnimationPlayer), para Visuals.Actor e o bake não notarem diferença.
##
## Cada função devolve {skeleton, rig_xform (transform do nó RigPawn), library, dims}.

const REF_FBX := "res://assets/characters/FBX Assets/Characters/hero_m.fbx"
const ANIMS_HUMANOID := "res://assets/generated/anims_humanoid.res"
const TRACK_ROOT := "RigPawn/Skeleton3D:"
const PREFIX := "RigPawn|"

static var _human_cache: Dictionary = {}

# ------------------------------------------------------------------ humanoide (pacote)

static func humanoid() -> Dictionary:
	if _human_cache.is_empty():
		var inst: Node3D = (load(REF_FBX) as PackedScene).instantiate()
		var src_skel: Skeleton3D = CharBake.find(inst, "Skeleton3D")
		var bones: Array = []
		for b in range(src_skel.get_bone_count()):
			bones.append([src_skel.get_bone_name(b), src_skel.get_bone_parent(b), src_skel.get_bone_rest(b)])
		var rig_xform: Transform3D = (src_skel.get_parent() as Node3D).transform
		var lib: AnimationLibrary
		if ResourceLoader.exists(ANIMS_HUMANOID):
			lib = load(ANIMS_HUMANOID)
		else:
			var ap: AnimationPlayer = CharBake.find(inst, "AnimationPlayer")
			var src_lib := ap.get_animation_library("")
			var copy := AnimationLibrary.new()
			for n in src_lib.get_animation_list():
				var a: Animation = src_lib.get_animation(n).duplicate()
				if str(n).contains("idle") or str(n).contains("run") or str(n).contains("walk"):
					a.loop_mode = Animation.LOOP_LINEAR
				copy.add_animation(n, a)
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ANIMS_HUMANOID.get_base_dir()))
			ResourceSaver.save(copy, ANIMS_HUMANOID, ResourceSaver.FLAG_COMPRESS)
			copy.take_over_path(ANIMS_HUMANOID)
			lib = copy
		inst.free()
		_human_cache = {"bones": bones, "rig_xform": rig_xform, "library": lib}
	var skel := Skeleton3D.new()
	for b: Array in _human_cache.bones:
		skel.add_bone(b[0])
	for i in range((_human_cache.bones as Array).size()):
		var b2: Array = _human_cache.bones[i]
		skel.set_bone_parent(i, b2[1])
		skel.set_bone_rest(i, b2[2])
	skel.reset_bone_poses()
	return {"skeleton": skel, "rig_xform": _human_cache.rig_xform, "library": _human_cache.library, "dims": {}}

# ------------------------------------------------------------------ esqueletos próprios

## bones: Array de [nome, nome do pai ("" = raiz), posição global de descanso].
static func _make_skeleton(bones: Array) -> Skeleton3D:
	var skel := Skeleton3D.new()
	var gpos := {}
	for b: Array in bones:
		var i := skel.add_bone(b[0])
		gpos[b[0]] = b[2]
		var parent := -1
		var origin: Vector3 = b[2]
		if b[1] != "":
			parent = skel.find_bone(b[1])
			origin -= gpos[b[1]]
		skel.set_bone_parent(i, parent)
		skel.set_bone_rest(i, Transform3D(Basis.IDENTITY, origin))
	skel.reset_bone_poses()
	return skel

## Cria um clipe amostrando pose_fn(t de 0 a 1) -> {osso: [euler (Vector3), deslocamento (Vector3, opcional)]}.
static func _clip(skel: Skeleton3D, length: float, loop: bool, keys: int, pose_fn: Callable) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var rot_track := {}
	var pos_track := {}
	var n := keys + 1
	for i in range(n):
		var u := float(i) / keys
		var t := u * length
		var pose: Dictionary = pose_fn.call(0.0 if (loop and i == keys) else u)
		for bone: String in pose:
			var v: Array = pose[bone]
			if not rot_track.has(bone):
				var tr := a.add_track(Animation.TYPE_ROTATION_3D)
				a.track_set_path(tr, TRACK_ROOT + bone)
				rot_track[bone] = tr
			a.rotation_track_insert_key(rot_track[bone], t, Quaternion.from_euler(v[0]))
			if v.size() > 1:
				if not pos_track.has(bone):
					var tp := a.add_track(Animation.TYPE_POSITION_3D)
					a.track_set_path(tp, TRACK_ROOT + bone)
					pos_track[bone] = tp
				a.position_track_insert_key(pos_track[bone], t, skel.get_bone_rest(skel.find_bone(bone)).origin + (v[1] as Vector3))
	return a

# ------------------------------------------------------------------ quadrúpede

static func quad_dims(r: Dictionary) -> Dictionary:
	var bulk: float = r.q_bulk
	var leg: float = 0.72 * float(r.q_legs)
	var rx := 0.40 * bulk
	var ry := 0.42 * bulk
	var hl: float = 0.62 * float(r.q_len)
	var h := leg + ry * 0.7
	return {"leg": leg, "rx": rx, "ry": ry, "hl": hl, "h": h, "lx": rx * 0.6, "hs": float(r.q_head)}

static func quadruped(r: Dictionary) -> Dictionary:
	var d := quad_dims(r)
	var h: float = d.h
	var hl: float = d.hl
	var ry: float = d.ry
	var lx: float = d.lx
	var leg: float = d.leg
	var hs: float = d.hs
	var bones: Array = [
		["root", "", Vector3.ZERO],
		["DEF_body", "root", Vector3(0, h, 0)],
		["DEF_hips", "DEF_body", Vector3(0, h, -hl * 0.6)],
		["DEF_chest", "DEF_body", Vector3(0, h, hl * 0.6)],
		["DEF_neck", "DEF_chest", Vector3(0, h + ry * 0.25, hl + 0.02)],
		["DEF_head", "DEF_neck", Vector3(0, h + ry * 0.35, hl + 0.22)],
		["DEF_tail", "DEF_hips", Vector3(0, h + ry * 0.55, -hl - 0.2)],
		["DEF_tail.001", "DEF_tail", Vector3(0, h + ry * 0.75, -hl - 0.5)],
	]
	for side in ["L", "R"]:
		var sx := lx if side == "L" else -lx
		bones.append(["DEF_fore_up_" + side, "DEF_chest", Vector3(sx, h - ry * 0.25, hl * 0.62)])
		bones.append(["DEF_fore_low_" + side, "DEF_fore_up_" + side, Vector3(sx, leg * 0.5, hl * 0.62)])
		bones.append(["DEF_hind_up_" + side, "DEF_hips", Vector3(sx, h - ry * 0.25, -hl * 0.62)])
		bones.append(["DEF_hind_low_" + side, "DEF_hind_up_" + side, Vector3(sx, leg * 0.5, -hl * 0.62)])
	var skel := _make_skeleton(bones)
	d["head_c"] = Vector3(0, h + ry * 0.3, hl + 0.38 * hs)
	var lib := AnimationLibrary.new()
	lib.add_animation(PREFIX + "run_a", _clip(skel, 0.5, true, 16, _quad_run.bind(d)))
	lib.add_animation(PREFIX + "walk_a", _clip(skel, 0.9, true, 16, _quad_walk.bind(d)))
	lib.add_animation(PREFIX + "idle_a", _clip(skel, 2.4, true, 24, _quad_idle.bind(d)))
	lib.add_animation(PREFIX + "dash_a", _clip(skel, 0.3, true, 8, _quad_dash.bind(d)))
	lib.add_animation(PREFIX + "collapse_a", _clip(skel, 1.0, false, 12, _quad_collapse.bind(d)))
	lib.add_animation(PREFIX + "melee_onehand_slice_a", _clip(skel, 0.6, false, 12, _quad_attack.bind(d)))
	return {"skeleton": skel, "rig_xform": Transform3D.IDENTITY, "library": lib, "dims": d}

## Rotação em X positiva = a ponta do osso vai para trás (pernas) / focinho para baixo (corpo).
static func _leg(pose: Dictionary, name_: String, swing: float, bend: float) -> void:
	pose["DEF_%s_up_%s" % [name_.left(4), name_.right(1)]] = [Vector3(swing, 0, 0)]
	pose["DEF_%s_low_%s" % [name_.left(4), name_.right(1)]] = [Vector3(bend, 0, 0)]

## Galope: as traseiras empurram quase juntas, o corpo estica no ar, as dianteiras recebem.
static func _quad_run(u: float, d: Dictionary) -> Dictionary:
	var ph := TAU * u
	var pose := {}
	pose["DEF_body"] = [Vector3(-0.10 * sin(ph + 0.4), 0, 0), Vector3(0, 0.09 * float(d.leg) / 0.72 * sin(ph - 0.9), 0)]
	pose["DEF_hips"] = [Vector3(0.20 * sin(ph + 1.3), 0, 0)]
	pose["DEF_chest"] = [Vector3(-0.14 * sin(ph + 1.3), 0, 0)]
	pose["DEF_neck"] = [Vector3(0.10 + 0.08 * sin(ph + 0.4), 0, 0)]
	pose["DEF_head"] = [Vector3(0.12 + 0.10 * sin(ph + 1.0), 0, 0)]
	pose["DEF_tail"] = [Vector3(0.35 + 0.25 * sin(ph + 2.2), 0, 0)]
	pose["DEF_tail.001"] = [Vector3(0.2 + 0.3 * sin(ph + 1.4), 0, 0)]
	for l: Array in [["hind_L", 0.0, 0.85], ["hind_R", 0.08, 0.85], ["fore_L", 0.45, 0.75], ["fore_R", 0.53, 0.75]]:
		var a := TAU * (u - float(l[1]))
		_leg(pose, l[0], float(l[2]) * sin(a), 1.15 * maxf(0.0, -cos(a - 0.5)))
	return pose

## Passo em quatro tempos (lateral): TE, DE, TD, DD.
static func _quad_walk(u: float, d: Dictionary) -> Dictionary:
	var ph := TAU * u
	var pose := {}
	pose["DEF_body"] = [Vector3(0.02 * sin(2.0 * ph), 0, 0.035 * sin(ph)), Vector3(0, 0.025 * sin(2.0 * ph), 0)]
	pose["DEF_hips"] = [Vector3(0, 0.06 * sin(ph), 0)]
	pose["DEF_chest"] = [Vector3(0, -0.06 * sin(ph), 0)]
	pose["DEF_neck"] = [Vector3(0.06 + 0.04 * sin(2.0 * ph), 0, 0)]
	pose["DEF_head"] = [Vector3(0.05 * sin(2.0 * ph + 0.6), 0, 0)]
	pose["DEF_tail"] = [Vector3(0.75, 0, 0.25 * sin(ph))]
	pose["DEF_tail.001"] = [Vector3(0.3, 0, 0.3 * sin(ph - 0.9))]
	for l: Array in [["hind_L", 0.0], ["fore_L", 0.25], ["hind_R", 0.5], ["fore_R", 0.75]]:
		var a := TAU * (u - float(l[1]))
		_leg(pose, l[0], 0.42 * sin(a), 0.7 * maxf(0.0, -cos(a - 0.5)))
	return pose

## Parado: respira, olha para os lados, abana a cauda e bate uma pata no chão.
static func _quad_idle(u: float, d: Dictionary) -> Dictionary:
	var ph := TAU * u
	var pose := {}
	pose["DEF_body"] = [Vector3(0.015 * sin(ph), 0, 0), Vector3(0, 0.02 * sin(2.0 * ph), 0)]
	pose["DEF_hips"] = [Vector3.ZERO]
	pose["DEF_chest"] = [Vector3(-0.03 * sin(2.0 * ph), 0, 0)]
	pose["DEF_neck"] = [Vector3(0.05 * sin(2.0 * ph + 0.5), 0.10 * sin(ph), 0)]
	pose["DEF_head"] = [Vector3(0.06 * sin(2.0 * ph), 0.14 * sin(ph - 0.3), 0)]
	pose["DEF_tail"] = [Vector3(0.9, 0, 0.35 * sin(2.0 * ph))]
	pose["DEF_tail.001"] = [Vector3(0.3, 0, 0.4 * sin(2.0 * ph - 0.9))]
	var paw := pow(maxf(0.0, sin(2.0 * ph)), 3.0) if u < 0.5 else 0.0
	_leg(pose, "fore_R", -0.35 * paw, 0.9 * paw)
	_leg(pose, "fore_L", 0.0, 0.0)
	_leg(pose, "hind_L", 0.0, 0.0)
	_leg(pose, "hind_R", 0.0, 0.0)
	return pose

static func _quad_dash(u: float, d: Dictionary) -> Dictionary:
	var ph := TAU * u
	var pose := {}
	pose["DEF_body"] = [Vector3(0.08, 0, 0), Vector3(0, 0.05 + 0.02 * sin(ph), 0)]
	pose["DEF_hips"] = [Vector3(-0.12, 0, 0)]
	pose["DEF_chest"] = [Vector3(0.10, 0, 0)]
	pose["DEF_neck"] = [Vector3(0.2, 0, 0)]
	pose["DEF_head"] = [Vector3(0.25, 0, 0)]
	pose["DEF_tail"] = [Vector3(0.2 + 0.05 * sin(ph), 0, 0)]
	pose["DEF_tail.001"] = [Vector3(0.05, 0, 0)]
	for s in ["L", "R"]:
		_leg(pose, "hind_" + s, 0.95 + 0.05 * sin(ph), 0.1)
		_leg(pose, "fore_" + s, -0.95 - 0.05 * sin(ph), 0.15)
	return pose

static func _quad_collapse(u: float, d: Dictionary) -> Dictionary:
	var k := smoothstep(0.1, 0.75, u)
	var stagger := sin(u * 9.0) * 0.08 * (1.0 - k)
	var pose := {}
	var drop: float = float(d.h) - float(d.rx) * 0.85
	pose["DEF_body"] = [Vector3(0, 0, 1.45 * k + stagger), Vector3(0.15 * k, -drop * k * k, 0)]
	pose["DEF_hips"] = [Vector3.ZERO]
	pose["DEF_chest"] = [Vector3.ZERO]
	pose["DEF_neck"] = [Vector3(0.25 * k, 0, -0.2 * k)]
	pose["DEF_head"] = [Vector3(0.3 * k, 0, -0.3 * k)]
	pose["DEF_tail"] = [Vector3(1.0 * k, 0, 0)]
	pose["DEF_tail.001"] = [Vector3(0.4 * k, 0, 0)]
	for s in ["L", "R"]:
		_leg(pose, "hind_" + s, 0.35 * k, -0.6 * k)
		_leg(pose, "fore_" + s, -0.35 * k, 0.7 * k)
	return pose

## Cabeçada: recua, investe com a cabeça baixa e volta.
static func _quad_attack(u: float, d: Dictionary) -> Dictionary:
	var back := smoothstep(0.0, 0.3, u) * (1.0 - smoothstep(0.3, 0.45, u))
	var hit := smoothstep(0.3, 0.5, u) * (1.0 - smoothstep(0.6, 1.0, u))
	var pose := {}
	pose["DEF_body"] = [Vector3(-0.12 * back + 0.10 * hit, 0, 0), Vector3(0, 0.03 * back, -0.14 * back + 0.30 * hit)]
	pose["DEF_hips"] = [Vector3(0.1 * hit, 0, 0)]
	pose["DEF_chest"] = [Vector3(-0.1 * back, 0, 0)]
	pose["DEF_neck"] = [Vector3(-0.3 * back + 0.35 * hit, 0, 0)]
	pose["DEF_head"] = [Vector3(-0.3 * back + 0.5 * hit, 0, 0)]
	pose["DEF_tail"] = [Vector3(0.6 - 0.4 * hit, 0, 0)]
	pose["DEF_tail.001"] = [Vector3(0.2, 0, 0)]
	for s in ["L", "R"]:
		_leg(pose, "hind_" + s, 0.2 * back - 0.45 * hit, 0.0)
		_leg(pose, "fore_" + s, 0.25 * back - 0.4 * hit, 0.3 * back)
	return pose

# ------------------------------------------------------------------ totem

static func totem_dims(r: Dictionary) -> Dictionary:
	var tiers: int = r.t_tiers
	var w: float = 0.62 * float(r.t_width)
	var tier_h := 0.62
	var top := 0.28 + tiers * tier_h
	return {"tiers": tiers, "w": w, "tier_h": tier_h, "top": top, "orb": Vector3(0, top + 0.55, 0)}

static func totem(r: Dictionary) -> Dictionary:
	var d := totem_dims(r)
	var skel := _make_skeleton([["root", "", Vector3.ZERO], ["DEF_orb", "root", d.orb]])
	var lib := AnimationLibrary.new()
	# o corpo é estático; só o topo flutua e dá uma volta por ciclo (volta inteira para a VAT fechar o loop)
	lib.add_animation(PREFIX + "idle_a", _clip(skel, 3.0, true, 16, func(u: float) -> Dictionary:
		return {"DEF_orb": [Vector3(0, TAU * u, 0), Vector3(0, 0.07 * sin(TAU * u * 2.0), 0)]}))
	return {"skeleton": skel, "rig_xform": Transform3D.IDENTITY, "library": lib, "dims": d}

static func build(r: Dictionary) -> Dictionary:
	match r.body:
		"quadrupede": return quadruped(r)
		"totem": return totem(r)
		"plataforma": return CharPlatformer.rig(r)
	return humanoid()
