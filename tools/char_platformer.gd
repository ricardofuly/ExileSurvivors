class_name CharPlatformer
extends RefCounted
## Corpo "plataforma": herói cartunesco de plataforma 3D para o plugin Classic Platformer Movement (Unreal).
##
## - Esqueleto com os NOMES e a HIERARQUIA do Manny do Unreal (root, pelvis, spine_01..05, neck_01/02, head,
##   clavicle/upperarm/lowerarm/hand, thigh/calf/foot/ball, _l/_r), em metros, T-pose, rotações de descanso
##   identidade. Retarget para o Manny no IK Retargeter é direto (mesmas cadeias).
## - Mãos flutuantes (estilo do Character Maker): os ossos do braço existem e posicionam as mãos, mas não há
##   malha de braço.
## - Biblioteca de animações ORIGINAIS escritas por código, uma por ação do plugin (corrida, pulo triplo,
##   backflip, side flip, long jump, wall kick, dive, ground pound, slides, socos, ledge grab...), com tempos
##   ajustados aos frames do plugin (30 Hz). Todas no lugar (o plugin move a cápsula).
##
## Convenções do espaço do personagem: Y para cima, +Z para a frente, +X = esquerda do personagem.

const PREFIX := "RigPawn|"
const TRACK_ROOT := "RigPawn/Skeleton3D:"
const FPS := 30.0
const FLIP_PIVOT := 0.95   ## altura do centro de massa para cambalhotas

## [nome, pai, posição global de descanso]
const JOINTS := [
	["root", "", Vector3(0, 0, 0)],
	["pelvis", "root", Vector3(0, 0.80, 0)],
	["spine_01", "pelvis", Vector3(0, 0.86, 0)],
	["spine_02", "spine_01", Vector3(0, 0.92, 0)],
	["spine_03", "spine_02", Vector3(0, 0.98, 0)],
	["spine_04", "spine_03", Vector3(0, 1.04, 0)],
	["spine_05", "spine_04", Vector3(0, 1.10, 0)],
	["neck_01", "spine_05", Vector3(0, 1.17, 0)],
	["neck_02", "neck_01", Vector3(0, 1.20, 0)],
	["head", "neck_02", Vector3(0, 1.23, 0)],
	["clavicle_l", "spine_05", Vector3(0.03, 1.12, 0)],
	["upperarm_l", "clavicle_l", Vector3(0.16, 1.12, 0)],
	["lowerarm_l", "upperarm_l", Vector3(0.35, 1.12, 0)],
	["hand_l", "lowerarm_l", Vector3(0.54, 1.12, 0)],
	["clavicle_r", "spine_05", Vector3(-0.03, 1.12, 0)],
	["upperarm_r", "clavicle_r", Vector3(-0.16, 1.12, 0)],
	["lowerarm_r", "upperarm_r", Vector3(-0.35, 1.12, 0)],
	["hand_r", "lowerarm_r", Vector3(-0.54, 1.12, 0)],
	["thigh_l", "pelvis", Vector3(0.10, 0.78, 0)],
	["calf_l", "thigh_l", Vector3(0.10, 0.44, 0)],
	["foot_l", "calf_l", Vector3(0.10, 0.10, 0)],
	["ball_l", "foot_l", Vector3(0.10, 0.03, 0.12)],
	["thigh_r", "pelvis", Vector3(-0.10, 0.78, 0)],
	["calf_r", "thigh_r", Vector3(-0.10, 0.44, 0)],
	["foot_r", "calf_r", Vector3(-0.10, 0.10, 0)],
	["ball_r", "foot_r", Vector3(-0.10, 0.03, 0.12)],
]
const LEG := 0.34          ## coxa = canela
const HIP_TO_ANKLE := 0.68
const HANG_LIFT := 0.27   ## quanto o corpo sobe na cápsula ao pendurar (mãos na borda)

static func joint_pos(name_: String) -> Vector3:
	for j: Array in JOINTS:
		if j[0] == name_:
			return j[2]
	return Vector3.ZERO

# ================================================================== rig

static func rig(r: Dictionary) -> Dictionary:
	var skel := Skeleton3D.new()
	var gpos := {}
	for j: Array in JOINTS:
		var i := skel.add_bone(j[0])
		gpos[j[0]] = j[2]
		var parent := -1
		var origin: Vector3 = j[2]
		if j[1] != "":
			parent = skel.find_bone(j[1])
			origin -= gpos[j[1]]
		skel.set_bone_parent(i, parent)
		skel.set_bone_rest(i, Transform3D(Basis.IDENTITY, origin))
	skel.reset_bone_poses()
	var lib := library(skel)
	return {"skeleton": skel, "rig_xform": Transform3D.IDENTITY, "library": lib, "dims": {}}

# ================================================================== malha

static func parts(m: CharMesh, r: Dictionary) -> void:
	var pal: Dictionary = r.pal
	var hs: float = r.get("p_head", 1.0)
	var hand_s: float = r.get("p_hands", 1.0)
	var skin: Color = pal.skin
	var nose_c: Color = skin.darkened(0.12)
	var hood: Color = pal.primary
	var hood_dark: Color = hood.darkened(0.25)
	var zip: Color = pal.accent
	var shorts: Color = pal.dark
	var shoe: Color = pal.secondary
	var white: Color = pal.bone
	var hat: Color = pal.hair
	var lens: Color = pal.glow
	var pupil := Color(0.08, 0.07, 0.07)

	# ---- pés e pernas (finas, com meia e tênis grandes) ----
	var toe_w := func(p: Vector3) -> Variant: return "ball_l" if p.z > 0.07 else "foot_l"
	m.blob(Vector3(0.10, 0.075, 0.045), Vector3(0.085, 0.072, 0.15), 8, 4, shoe, {"sq": 0.25, "w": toe_w, "mirror": true})
	m.box(Vector3(0.10, 0.012, 0.045), Vector3(0.17, 0.025, 0.31), white, {"chamfer": 0.01, "w": toe_w, "mirror": true})
	m.box(Vector3(0.10, 0.11, 0.125), Vector3(0.09, 0.012, 0.05), white, {"w": "ball_l", "mirror": true})   # cadarço
	m.loft([{"c": Vector3(0.10, 0.12, 0), "r": 0.05}, {"c": Vector3(0.10, 0.21, 0), "r": 0.047}], 6, white, {"w": "calf_l", "mirror": true})
	m.loft([{"c": Vector3(0.10, 0.20, 0), "r": 0.036}, {"c": Vector3(0.10, 0.45, 0), "r": 0.04, "w": {"calf_l": 0.5, "thigh_l": 0.5}},
		{"c": Vector3(0.10, 0.62, 0), "r": 0.045, "w": "thigh_l"}], 6, skin, {"w": "calf_l", "mirror": true})
	m.loft([{"c": Vector3(0.105, 0.58, 0), "rx": 0.08, "rz": 0.085, "w": "thigh_l"},
		{"c": Vector3(0.10, 0.72, 0), "rx": 0.095, "rz": 0.1, "w": "thigh_l"},
		{"c": Vector3(0.06, 0.84, 0), "rx": 0.11, "rz": 0.11, "w": {"thigh_l": 0.3, "pelvis": 0.7}}], 7, shorts, {"mirror": true})

	# ---- tronco: moletom com capuz caído nas costas ----
	m.loft([
		{"c": Vector3(0, 0.76, 0), "rx": 0.17, "rz": 0.13, "w": "pelvis", "col": shorts},
		{"c": Vector3(0, 0.82, 0), "rx": 0.175, "rz": 0.135, "w": "pelvis", "col": hood_dark},
		{"c": Vector3(0, 0.86, 0), "rx": 0.18, "rz": 0.14, "w": {"pelvis": 0.5, "spine_01": 0.5}},
		{"c": Vector3(0, 0.96, 0), "rx": 0.175, "rz": 0.14, "w": "spine_02"},
		{"c": Vector3(0, 1.06, 0), "rx": 0.165, "rz": 0.13, "w": "spine_04"},
		{"c": Vector3(0, 1.14, 0), "rx": 0.12, "rz": 0.1, "w": "spine_05"},
		{"c": Vector3(0, 1.17, 0), "rx": 0.07, "rz": 0.065, "w": "spine_05"},
	], 8, hood, {"sq": 0.2})
	m.box(Vector3(0, 0.97, 0.135), Vector3(0.03, 0.27, 0.02), zip, {"w": "spine_03"})
	m.box(Vector3(0, 0.89, 0.13), Vector3(0.22, 0.09, 0.03), hood_dark, {"chamfer": 0.01, "taper": 0.8, "w": "spine_01"})
	m.blob(Vector3(0, 1.13, -0.085), Vector3(0.14, 0.06, 0.07), 7, 3, hood_dark, {"sq": 0.3, "w": "spine_05"})
	for s in [1.0, -1.0]:
		m.spike(Vector3(0.045 * s, 1.12, 0.12), Vector3(0.05 * s, 0.98, 0.15), 0.008, 3, white, {"w": "spine_04"})   # cordões

	# ---- pescoço e cabeça ----
	m.loft([{"c": Vector3(0, 1.14, 0), "r": 0.045, "w": "neck_01"}, {"c": Vector3(0, 1.26, 0.005), "r": 0.045, "w": "head"}], 6, skin)
	var hc := Vector3(0, 1.42, 0.0)
	m.blob(hc, Vector3(0.20, 0.205, 0.19) * hs, 10, 7, skin, {"sq": 0.08, "w": "head"})
	m.blob(hc + Vector3(0, -0.035, 0.195) * hs, Vector3(0.05, 0.045, 0.055) * hs, 7, 4, nose_c, {"w": "head"})
	m.blob(hc + Vector3(0.205, -0.01, -0.01) * hs, Vector3(0.025, 0.055, 0.045) * hs, 5, 3, nose_c, {"w": "head", "mirror": true})
	# olhos grandes e expressivos
	m.blob(hc + Vector3(0.072, 0.045, 0.158) * hs, Vector3(0.052, 0.068, 0.04) * hs, 8, 4, white, {"w": "head", "mirror": true,
		"basis": Basis(Vector3.UP, 0.32)})
	m.blob(hc + Vector3(0.066, 0.04, 0.192) * hs, Vector3(0.022, 0.03, 0.014) * hs, 6, 3, pupil, {"w": "head", "mirror": true})
	m.blob(hc + Vector3(0.072, 0.052, 0.203) * hs, Vector3(0.007, 0.009, 0.004) * hs, 4, 2, Color.WHITE, {"w": "head", "mirror": true})
	# sobrancelhas e sorriso
	m.box(hc + Vector3(0.072, 0.115, 0.16) * hs, Vector3(0.065, 0.014, 0.02) * hs, hat.darkened(0.45), {"w": "head", "mirror": true,
		"basis": Basis(Vector3.FORWARD, 0.18)})
	m.sweep([hc + Vector3(0.06, -0.10, 0.165) * hs, hc + Vector3(0, -0.125, 0.18) * hs, hc + Vector3(-0.06, -0.10, 0.165) * hs],
		[0.009 * hs], 4, pupil, {"w": "head", "up": Vector3.FORWARD})
	# gorro de lã com pompom e óculos de aviador
	m.blob(hc + Vector3(0, 0.09, -0.01) * hs, Vector3(0.215, 0.215, 0.205) * hs, 10, 6, hat, {"from": 0.55, "to": 1.0, "w": "head"})
	m.loft([{"c": hc + Vector3(0, 0.095, -0.01) * hs, "rx": 0.222 * hs, "rz": 0.212 * hs},
		{"c": hc + Vector3(0, 0.16, -0.01) * hs, "rx": 0.222 * hs, "rz": 0.212 * hs}], 10, hat.darkened(0.15), {"w": "head"})
	m.blob(hc + Vector3(0, 0.33, -0.04) * hs, Vector3(0.065, 0.065, 0.065) * hs, 7, 4, white, {"w": "head"})
	m.loft([{"c": hc + Vector3(0, 0.175, -0.012) * hs, "rx": 0.212 * hs, "rz": 0.202 * hs},
		{"c": hc + Vector3(0, 0.2, -0.012) * hs, "rx": 0.214 * hs, "rz": 0.204 * hs}], 10, shorts, {"w": "head"})
	for s in [1.0, -1.0]:
		var gc := hc + Vector3(0.075 * s, 0.215, 0.14) * hs
		m.blob(gc, Vector3(0.058, 0.05, 0.03) * hs, 8, 3, zip.darkened(0.2), {"w": "head", "basis": Basis(Vector3.RIGHT, -0.5)})
		m.blob(gc + Vector3(0, 0.004, 0.012) * hs, Vector3(0.045, 0.038, 0.025) * hs, 8, 3, lens, {"w": "head", "basis": Basis(Vector3.RIGHT, -0.5)})
	# mecha de cabelo escapando do gorro
	for i in range(3):
		var x := (float(i) - 1.0) * 0.05
		m.spike(hc + Vector3(x, 0.13, 0.17) * hs, hc + Vector3(x * 1.4 + 0.02, 0.075, 0.21) * hs, 0.022 * hs, 4, hat.darkened(0.55), {"w": "head"})

	# ---- mãos flutuantes (luva sem dedos, polegar e punho do moletom) ----
	for side in ["l"]:
		var hp: Vector3 = joint_pos("hand_" + side)
		var hw: String = "hand_" + side
		var hsz := hand_s
		var along := Basis(Vector3.FORWARD, -PI / 2)   # eixo Y do blob ao longo de +X
		m.blob(hp + Vector3(0.075, 0, 0.0) * hsz, Vector3(0.062, 0.085, 0.07) * hsz, 8, 4, skin, {"basis": along, "sq": 0.35, "w": hw, "mirror": true})
		m.blob(hp + Vector3(0.045, 0.01, 0.065) * hsz, Vector3(0.024, 0.04, 0.026) * hsz, 5, 3, skin, {"basis": Basis(Vector3.RIGHT, 0.6), "w": hw, "mirror": true})
		m.loft([{"xf": Transform3D(along, hp + Vector3(-0.005, 0, 0) * hsz), "rx": 0.052 * hsz, "rz": 0.052 * hsz},
			{"xf": Transform3D(along, hp + Vector3(0.03, 0, 0) * hsz), "rx": 0.058 * hsz, "rz": 0.058 * hsz}], 7, hood, {"w": hw, "mirror": true})

# ================================================================== poses

## Especificação de pose (todos os números interpoláveis):
##   pel  Vector3 graus (pitch +frente, yaw, roll)  · off  Vector3 deslocamento da pélvis (m)
##   flip Vector3 graus em torno do centro de massa (cambalhotas)
##   sp   curva total da coluna · hd  pescoço+cabeça
##   al/ar  direção do braço no espaço do peito · el/er  cotovelo (graus, dobra para a frente)
##   ll/lr  Vector4(coxa p/ frente, joelho, pé, abertura) · hl/hr  Vector3 punho
static func S(o: Dictionary = {}) -> Dictionary:
	var d := {"pel": Vector3.ZERO, "off": Vector3.ZERO, "flip": Vector3.ZERO, "sp": Vector3.ZERO, "hd": Vector3.ZERO,
		"al": Vector3(0.28, -1, 0.05), "el": 12.0, "ar": Vector3(-0.28, -1, 0.05), "er": 12.0,
		"ll": Vector4(0, 0, 0, 2), "lr": Vector4(0, 0, 0, 2), "hl": Vector3.ZERO, "hr": Vector3.ZERO}
	for k in o:
		d[k] = o[k]
	return d

## Pernas dobradas para baixar a pélvis `drop` metros com os pés parados no chão.
static func bent_legs(drop: float, spread: float = 4.0) -> Vector4:
	var c := clampf((HIP_TO_ANKLE - drop) / HIP_TO_ANKLE, 0.05, 1.0)
	var th := rad_to_deg(acos(c))
	return Vector4(th, 2.0 * th, -th, spread)

static func _lerp_spec(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for k in a:
		var va: Variant = a[k]
		var vb: Variant = b.get(k, va)
		out[k] = lerpf(va, vb, t) if va is float else va.lerp(vb, t)
	return out

static func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)

## keys: [[t (0..1), spec], ...] em ordem; interpola com suavização em cada trecho.
static func seq(u: float, keys: Array) -> Dictionary:
	if u <= keys[0][0]:
		return keys[0][1]
	for i in range(keys.size() - 1):
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if u <= float(b[0]):
			var t := (u - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)
			return _lerp_spec(a[1], b[1], _ease(t))
	return keys[keys.size() - 1][1]

static func _qd(e: Vector3) -> Quaternion:
	return Quaternion.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z)))

static func _arm_q(rest_dir: Vector3, dir: Vector3) -> Quaternion:
	var d := dir.normalized()
	if rest_dir.dot(d) < -0.999:
		return Quaternion(Vector3.FORWARD, PI)
	return Quaternion(rest_dir, d)

static func _leg_q(v: Vector4, side: float) -> Array:
	var thigh := Quaternion(Vector3.FORWARD, deg_to_rad(v.w) * side) * Quaternion(Vector3.RIGHT, deg_to_rad(-v.x))
	return [thigh, Quaternion(Vector3.RIGHT, deg_to_rad(v.y)), Quaternion(Vector3.RIGHT, deg_to_rad(v.z))]

## Converte uma especificação em {osso: [Quaternion, deslocamento]} para todos os ossos.
static func to_pose(s: Dictionary) -> Dictionary:
	var p := {}
	var pel_pos := joint_pos("pelvis")
	var pel_q := _qd(s.pel)
	var off: Vector3 = s.off
	var flip: Vector3 = s.flip
	if flip != Vector3.ZERO:
		var fq := _qd(flip)
		var pivot := Vector3(0, FLIP_PIVOT, 0)
		off += fq * (pel_pos - pivot) + pivot - pel_pos
		pel_q = fq * pel_q
	p["root"] = [Quaternion.IDENTITY, Vector3.ZERO]
	p["pelvis"] = [pel_q, off]
	var sp: Vector3 = s.sp / 5.0
	for i in range(1, 6):
		p["spine_0%d" % i] = [_qd(sp)]
	var hd: Vector3 = s.hd
	p["neck_01"] = [_qd(hd * 0.3)]
	p["neck_02"] = [_qd(hd * 0.3)]
	p["head"] = [_qd(hd * 0.4)]
	p["clavicle_l"] = [Quaternion.IDENTITY]
	p["clavicle_r"] = [Quaternion.IDENTITY]
	p["upperarm_l"] = [_arm_q(Vector3.RIGHT, s.al)]
	p["upperarm_r"] = [_arm_q(Vector3.LEFT, s.ar)]
	p["lowerarm_l"] = [Quaternion(Vector3.UP, deg_to_rad(-float(s.el)))]
	p["lowerarm_r"] = [Quaternion(Vector3.UP, deg_to_rad(float(s.er)))]
	p["hand_l"] = [_qd(s.hl)]
	p["hand_r"] = [_qd(s.hr * Vector3(1, -1, -1))]
	var ll := _leg_q(s.ll, 1.0)
	var lr := _leg_q(s.lr, -1.0)
	p["thigh_l"] = [ll[0]]
	p["calf_l"] = [ll[1]]
	p["foot_l"] = [ll[2]]
	p["ball_l"] = [Quaternion.IDENTITY]
	p["thigh_r"] = [lr[0]]
	p["calf_r"] = [lr[1]]
	p["foot_r"] = [lr[2]]
	p["ball_r"] = [Quaternion.IDENTITY]
	return p

## Monta um clipe amostrando spec_fn(u) a 30 quadros por segundo.
static func clip(skel: Skeleton3D, length: float, loop: bool, spec_fn: Callable) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var keys := maxi(2, int(round(length * FPS)))
	var rot := {}
	var posk := {}
	for i in range(keys + 1):
		var u := float(i) / keys
		var pose := to_pose(spec_fn.call(0.0 if (loop and i == keys) else u))
		for bone: String in pose:
			var v: Array = pose[bone]
			if not rot.has(bone):
				rot[bone] = a.add_track(Animation.TYPE_ROTATION_3D)
				a.track_set_path(rot[bone], TRACK_ROOT + bone)
			a.rotation_track_insert_key(rot[bone], u * length, v[0])
			if not posk.has(bone):
				posk[bone] = a.add_track(Animation.TYPE_POSITION_3D)
				a.track_set_path(posk[bone], TRACK_ROOT + bone)
			var rest := skel.get_bone_rest(skel.find_bone(bone)).origin
			a.position_track_insert_key(posk[bone], u * length, rest + (v[1] if v.size() > 1 else Vector3.ZERO))
	return a

# ================================================================== biblioteca

## Nomes dos clipes (o UCpmAnimSet do plugin tem um slot para cada um).
const CLIP_NAMES := ["idle", "tiptoe", "walk", "skid_stop", "turn_pivot", "wall_stand", "double_jump_fall", "wall_hit", "long_jump_land", "run", "skid", "push", "crouch", "crouch_start", "crouch_end", "crawl", "turn_finish",
	"jump", "double_jump", "triple_jump", "backflip", "side_flip", "long_jump", "wall_kick", "fall",
	"land", "land_heavy", "punch_1", "punch_2", "kick", "sweep_kick", "jump_kick", "dive", "slide_kick",
	"butt_slide", "belly_slide", "slide_stop", "gp_spin", "gp_fall", "gp_land", "rollout", "rollout_back",
	"kb_back", "kb_forward", "air_kb", "bonk", "ledge_hang", "ledge_climb_fast", "ledge_climb_slow", "ledge_climb_down"]

static func library(skel: Skeleton3D) -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	var add := func(n: String, length: float, loop: bool, fn: Callable) -> void:
		lib.add_animation(PREFIX + n, clip(skel, length, loop, fn))
	add.call("idle", 2.4, true, _idle)
	add.call("tiptoe", 0.97, true, _tiptoe)
	add.call("walk", 0.9, true, _walk)
	add.call("run", 0.42, true, _run)
	add.call("skid", 0.3, true, _skid)
	add.call("skid_stop", 0.33, false, _skid_stop)
	add.call("turn_pivot", 0.27, false, _turn_pivot)
	add.call("push", 0.8, true, _push)
	add.call("wall_stand", 2.0, true, _wall_stand)
	add.call("crouch", 1.6, true, _crouch)
	add.call("crouch_start", 0.2, false, func(u: float) -> Dictionary: return _lerp_spec(_stand(), _crouch(0.0), _ease(u)))
	add.call("crouch_end", 0.27, false, func(u: float) -> Dictionary: return _lerp_spec(_crouch(0.0), _stand(), _ease(u)))
	add.call("crawl", 0.55, true, _crawl)
	add.call("turn_finish", 0.27, false, _turn_finish)
	add.call("jump", 0.73, false, _jump)
	add.call("double_jump", 0.8, false, _double_jump)
	add.call("double_jump_fall", 0.5, false, _double_jump_fall)
	add.call("triple_jump", 1.0, false, _triple_jump)
	add.call("backflip", 0.9, false, _backflip)
	add.call("side_flip", 0.8, false, _side_flip)
	add.call("long_jump", 0.9, false, _long_jump)
	add.call("wall_kick", 0.7, false, _wall_kick)
	add.call("wall_hit", 0.17, false, _wall_hit)
	add.call("fall", 0.6, true, _fall)
	add.call("land", 0.4, false, _land)
	add.call("land_heavy", 0.6, false, _land_heavy)
	add.call("long_jump_land", 0.47, false, _long_jump_land)
	add.call("punch_1", 0.45, false, _punch.bind(1.0))
	add.call("punch_2", 0.45, false, _punch.bind(-1.0))
	add.call("kick", 0.47, false, _kick)
	add.call("sweep_kick", 0.73, false, _sweep_kick)
	add.call("jump_kick", 0.5, false, _jump_kick)
	add.call("dive", 0.5, false, _dive)
	add.call("slide_kick", 0.5, false, _slide_kick)
	add.call("butt_slide", 0.5, true, _butt_slide)
	add.call("belly_slide", 0.5, true, _belly_slide)
	add.call("slide_stop", 0.53, false, _slide_stop)
	add.call("gp_spin", 0.47, false, _gp_spin)
	add.call("gp_fall", 0.3, true, _gp_fall)
	add.call("gp_land", 0.6, false, _gp_land)
	add.call("rollout", 0.4, false, _rollout.bind(1.0))
	add.call("rollout_back", 0.4, false, _rollout.bind(-1.0))
	add.call("kb_back", 1.0, false, _kb.bind(-1.0))
	add.call("kb_forward", 1.0, false, _kb.bind(1.0))
	add.call("air_kb", 0.5, true, _air_kb)
	add.call("bonk", 0.4, false, _bonk)
	add.call("ledge_hang", 1.6, true, _ledge_hang)
	add.call("ledge_climb_fast", 0.4, false, _ledge_climb.bind(0.4))
	add.call("ledge_climb_slow", 1.0, false, _ledge_climb.bind(1.0))
	add.call("ledge_climb_down", 0.53, false, _ledge_climb_down)
	return lib

# ---------------------------------------------------------------- poses-chave reutilizadas

static func _stand() -> Dictionary:
	return S()

static func _tuck(extra: Dictionary = {}) -> Dictionary:
	var d := {"sp": Vector3(35, 0, 0), "hd": Vector3(15, 0, 0), "al": Vector3(0.3, -0.2, 1), "el": 80.0, "ar": Vector3(-0.3, -0.2, 1), "er": 80.0,
		"ll": Vector4(110, 130, -20, 8), "lr": Vector4(110, 130, -20, 8), "off": Vector3(0, 0.1, 0)}
	d.merge(extra, true)
	return S(d)

static func _air_open() -> Dictionary:
	return S({"sp": Vector3(-8, 0, 0), "al": Vector3(1, 0.6, 0.2), "el": 20.0, "ar": Vector3(-1, 0.6, 0.2), "er": 20.0,
		"ll": Vector4(25, 40, -10, 6), "lr": Vector4(-10, 25, 0, 6)})

# ---------------------------------------------------------------- locomoção

static func _idle(u: float) -> Dictionary:
	var ph := TAU * u
	var b := sin(ph * 2.0)
	return S({"sp": Vector3(2.0 + 1.5 * b, 0, 0), "off": Vector3(0, 0.006 * b, 0), "hd": Vector3(-2 + 2 * b, 12 * sin(ph), 0),
		"al": Vector3(0.3, -1, 0.08 + 0.03 * b), "ar": Vector3(-0.3, -1, 0.08 + 0.03 * b), "el": 15.0 + 5 * b, "er": 15.0 + 5 * b,
		"ll": Vector4(0, 0, 0, 3), "lr": Vector4(0, 0, 0, 3)})

static func _cycle_legs(ph: float, swing: float, lift: float) -> Array:
	var out: Array = []
	for off in [0.0, PI]:
		var a: float = ph + off
		var sw := swing * sin(a)
		var knee := lift * maxf(0.0, -cos(a)) + 8.0
		# pé: ponta para baixo ao sair do chão, calcanhar na frente ao tocar
		var foot := -0.45 * knee + 0.25 * swing * maxf(0.0, sin(a)) - 0.15 * swing * maxf(0.0, -sin(a))
		out.append(Vector4(sw, knee, foot, 3))
	return out

static func _walk(u: float) -> Dictionary:
	var ph := TAU * u
	var legs := _cycle_legs(ph, 28.0, 45.0)
	var sw := sin(ph)
	return S({"pel": Vector3(0, 8 * sw, 0), "sp": Vector3(6, -10 * sw, 0), "off": Vector3(0, 0.02 * absf(cos(ph)) - 0.015, 0),
		"hd": Vector3(-3, 4 * sw, 0), "ll": legs[0], "lr": legs[1],
		"al": Vector3(0.3, -1, -0.45 * sw), "el": 25.0, "ar": Vector3(-0.3, -1, 0.45 * sw), "er": 25.0})

static func _run(u: float) -> Dictionary:
	var ph := TAU * u
	var legs := _cycle_legs(ph, 58.0, 105.0)
	var sw := sin(ph)
	return S({"pel": Vector3(12, 14 * sw, 0), "sp": Vector3(20, -22 * sw, 0), "off": Vector3(0, 0.05 * absf(cos(ph)) - 0.035, 0),
		"hd": Vector3(-20, 10 * sw, 0), "ll": legs[0], "lr": legs[1],
		"al": Vector3(0.25, -0.6, -1.1 * sw), "el": 85.0, "ar": Vector3(-0.25, -0.6, 1.1 * sw), "er": 85.0,
		"hl": Vector3(0, 0, -20), "hr": Vector3(0, 0, -20)})

static func _skid(u: float) -> Dictionary:
	var j := 2.0 * sin(TAU * u * 2.0)
	return S({"pel": Vector3(-12, 0, 0), "sp": Vector3(-18 + j, 0, 0), "off": Vector3(0, -0.07, 0), "hd": Vector3(10, 0, 0),
		"ll": Vector4(45, 35, -20, 6), "lr": Vector4(-5, 30, 10, 6),
		"al": Vector3(1, 0.1, 0.5), "el": 25.0 + j, "ar": Vector3(-1, 0.3, 0.6), "er": 25.0 - j})

static func _push(u: float) -> Dictionary:
	var ph := TAU * u
	var legs := _cycle_legs(ph, 20.0, 35.0)
	var b := sin(ph * 2.0)
	return S({"pel": Vector3(15, 0, 0), "sp": Vector3(22, 0, 0), "off": Vector3(0, -0.04, 0), "hd": Vector3(-20, 0, 0),
		"ll": legs[0] * Vector4(0.6, 0.8, 0.8, 1) + Vector4(-8, 10, 5, 0), "lr": legs[1] * Vector4(0.6, 0.8, 0.8, 1) + Vector4(-8, 10, 5, 0),
		"al": Vector3(0.25, 0.25 + 0.05 * b, 1), "el": 10.0, "ar": Vector3(-0.25, 0.25 - 0.05 * b, 1), "er": 10.0, "hl": Vector3(0, 0, 70), "hr": Vector3(0, 0, 70)})

static func _crouch(u: float) -> Dictionary:
	var b := sin(TAU * u)
	var legs := bent_legs(0.27 + 0.008 * b, 8.0)
	return S({"off": Vector3(0, -0.27 - 0.008 * b, 0.0), "sp": Vector3(28, 0, 0), "hd": Vector3(-20, 0, 0), "ll": legs, "lr": legs,
		"al": Vector3(0.35, -0.6, 0.6), "el": 45.0, "ar": Vector3(-0.35, -0.6, 0.6), "er": 45.0})

static func _crawl(u: float) -> Dictionary:
	var ph := TAU * u
	var s := sin(ph)
	var c := cos(ph)
	return S({"off": Vector3(0, -0.57 + 0.015 * absf(c), 0.08), "pel": Vector3(38, 5 * s, 0), "sp": Vector3(45, 8 * s, 0), "hd": Vector3(-60, 0, 0),
		"ll": Vector4(88 + 16 * s, 118 + 10 * maxf(0.0, c), -20, 10), "lr": Vector4(88 - 16 * s, 118 + 10 * maxf(0.0, -c), -20, 10),
		"al": Vector3(0.22, -0.8, 0.45 - 0.3 * s), "el": 15.0 + 20 * maxf(0.0, -c), "ar": Vector3(-0.22, -0.8, 0.45 + 0.3 * s), "er": 15.0 + 20 * maxf(0.0, c)})

static func _turn_finish(u: float) -> Dictionary:
	# começa virado para a direção antiga (meia volta) e termina correndo na nova
	var d := _lerp_spec(_turn_pivot(1.0), _run(0.25), _ease(u))
	d["pel"] = Vector3(d.pel.x, -90.0 * (1.0 - _ease(u)), d.pel.z)
	return d

# ---------------------------------------------------------------- pulos

static func _jump(u: float) -> Dictionary:
	# a decolagem acontece no frame do botão: sem antecipação, já sai esticado
	var launch := S({"sp": Vector3(-14, 0, 0), "hd": Vector3(-18, 0, 0), "off": Vector3(0, 0.03, 0),
		"ar": Vector3(-0.15, 1, 0.25), "er": 5.0, "al": Vector3(0.5, -0.6, -0.6), "el": 20.0,
		"ll": Vector4(70, 95, -15, 4), "lr": Vector4(-15, 10, 35, 4), "hr": Vector3(0, 0, -80)})
	var apex := S({"sp": Vector3(5, 0, 0), "hd": Vector3(-8, 0, 0), "ar": Vector3(-0.4, 0.9, 0.3), "er": 25.0, "al": Vector3(0.7, -0.2, 0.1), "el": 35.0,
		"ll": Vector4(60, 90, -10, 5), "lr": Vector4(20, 50, 0, 5), "hr": Vector3(0, 0, -60)})
	return seq(u, [[0.0, launch], [0.2, launch], [0.5, apex], [1.0, _fall(0.0)]])

static func _double_jump(u: float) -> Dictionary:
	var star := S({"sp": Vector3(-12, 0, 0), "hd": Vector3(-15, 0, 0), "al": Vector3(1, 0.8, 0), "el": 5.0, "ar": Vector3(-1, 0.8, 0), "er": 5.0,
		"ll": Vector4(10, 15, 10, 28), "lr": Vector4(10, 15, 10, 28)})
	var spin := func(t: float) -> Dictionary:
		var d := _lerp_spec(star, _tuck(), t)
		d["pel"] = Vector3(0, 360.0 * _ease(clampf((u - 0.2) / 0.5, 0, 1)), 0)
		return d
	if u < 0.2:
		return _lerp_spec(_jump(0.12), star, _ease(u / 0.2))
	if u < 0.7:
		return spin.call(sin(PI * (u - 0.2) / 0.5) * 0.6)
	return _lerp_spec(spin.call(0.0), _fall(0.0), _ease((u - 0.7) / 0.3))

static func _triple_jump(u: float) -> Dictionary:
	var k := _ease(clampf((u - 0.07) / 0.6, 0, 1))
	var tuck_amt := sin(PI * clampf((u - 0.03) / 0.7, 0, 1))
	var d := _lerp_spec(_air_open(), _tuck(), tuck_amt)
	d["flip"] = Vector3(360.0 * k, 0, 0)
	if u > 0.75:
		d = _lerp_spec(d, S({"sp": Vector3(-10, 0, 0), "al": Vector3(1, 0.9, 0.1), "el": 10.0, "ar": Vector3(-1, 0.9, 0.1), "er": 10.0,
			"ll": Vector4(20, 30, -10, 10), "lr": Vector4(5, 20, 0, 10)}), _ease((u - 0.75) / 0.25))
	return d

static func _backflip(u: float) -> Dictionary:
	var k := _ease(clampf((u - 0.07) / 0.56, 0, 1))
	var tuck_amt := sin(PI * clampf(u / 0.7, 0, 1))
	var d := _lerp_spec(_air_open(), _tuck(), tuck_amt)
	d["flip"] = Vector3(-360.0 * k, 0, 0)
	if u > 0.7:
		d = _lerp_spec(d, _fall(0.0), _ease((u - 0.7) / 0.3))
	return d

static func _side_flip(u: float) -> Dictionary:
	var k := _ease(clampf((u - 0.05) / 0.65, 0, 1))
	var tuck_amt := 0.7 * sin(PI * clampf(u / 0.75, 0, 1))
	var d := _lerp_spec(_air_open(), _tuck(), tuck_amt)
	d["flip"] = Vector3(0, 0, 360.0 * k)
	d["pel"] = Vector3(d.pel.x, 180.0 * (1.0 - _ease(clampf(u / 0.65, 0, 1))), d.pel.z)
	if u > 0.75:
		d = _lerp_spec(d, _fall(0.0), _ease((u - 0.75) / 0.25))
	return d

static func _long_jump(u: float) -> Dictionary:
	var fly := S({"flip": Vector3(62, 0, 0), "sp": Vector3(-15, 0, 0), "hd": Vector3(-35, 0, 0),
		"al": Vector3(0.35, 0.3, 1), "el": 10.0, "ar": Vector3(-0.35, 0.3, 1), "er": 10.0,
		"ll": Vector4(-15, 20, 25, 6), "lr": Vector4(-25, 10, 25, 6)})
	var land_prep := S({"flip": Vector3(20, 0, 0), "sp": Vector3(10, 0, 0), "al": Vector3(0.5, 0.2, 1), "ar": Vector3(-0.5, 0.2, 1),
		"ll": Vector4(60, 60, -20, 6), "lr": Vector4(50, 50, -20, 6)})
	return seq(u, [[0.0, _crouch(0.0)], [0.15, fly], [0.7, fly], [1.0, land_prep]])

static func _wall_kick(u: float) -> Dictionary:
	var push := S({"sp": Vector3(25, 0, 0), "ll": Vector4(-40, 30, 20, 6), "lr": Vector4(70, 100, -10, 6),
		"al": Vector3(0.8, -0.3, -0.6), "ar": Vector3(-0.8, -0.3, -0.6)})
	var d := seq(u, [[0.0, push], [0.25, _air_open()], [0.6, _air_open()], [1.0, _fall(0.0)]])
	d["pel"] = Vector3(0, 360.0 * _ease(clampf((u - 0.1) / 0.5, 0, 1)), 0)
	return d

static func _fall(u: float) -> Dictionary:
	var ph := TAU * u
	var s := sin(ph)
	var c := cos(ph)
	return S({"sp": Vector3(-8, 0, 0), "hd": Vector3(10, 0, 0), "al": Vector3(0.7, 0.8 + 0.15 * s, 0.45 + 0.2 * c), "el": 35.0 + 10 * s,
		"ar": Vector3(-0.7, 0.8 - 0.15 * s, 0.45 - 0.2 * c), "er": 35.0 - 10 * s,
		"ll": Vector4(30 + 15 * s, 45 + 20 * maxf(0.0, c), -5, 6), "lr": Vector4(30 - 15 * s, 45 + 20 * maxf(0.0, -c), -5, 6)})

static func _land(u: float) -> Dictionary:
	var sq := S({"off": Vector3(0, -0.16, 0), "ll": bent_legs(0.16, 6), "lr": bent_legs(0.16, 6), "sp": Vector3(22, 0, 0), "hd": Vector3(-10, 0, 0),
		"al": Vector3(0.7, -0.5, 0.3), "el": 30.0, "ar": Vector3(-0.7, -0.5, 0.3), "er": 30.0})
	return seq(u, [[0.0, _fall(0.0)], [0.15, sq], [1.0, _stand()]])

static func _land_heavy(u: float) -> Dictionary:
	var sq := S({"off": Vector3(0, -0.26, 0), "ll": bent_legs(0.26, 10), "lr": bent_legs(0.26, 10), "sp": Vector3(30, 0, 0), "hd": Vector3(-15, 0, 0),
		"al": Vector3(1, -0.2, 0.2), "el": 10.0, "ar": Vector3(-1, -0.2, 0.2), "er": 10.0})
	var pose := S({"sp": Vector3(-6, 0, 0), "al": Vector3(0.7, 0.9, 0.1), "el": 10.0, "ar": Vector3(-0.7, 0.9, 0.1), "er": 10.0})
	return seq(u, [[0.0, _air_open()], [0.1, sq], [0.45, pose], [1.0, _stand()]])

# ---------------------------------------------------------------- ataques

static func _punch(u: float, side: float) -> Dictionary:
	var guard := S({"sp": Vector3(8, -10 * side, 0), "ll": Vector4(12, 15, -5, 6), "lr": Vector4(-10, 10, 5, 6),
		"al": Vector3(0.3, -0.3, 0.8), "el": 100.0, "ar": Vector3(-0.3, -0.3, 0.8), "er": 100.0})
	var hit := guard.duplicate()
	hit["sp"] = Vector3(12, 38 * side, 0)
	hit["pel"] = Vector3(0, 12 * side, 0)
	hit["off"] = Vector3(0, -0.03, 0.05)
	if side > 0.0:
		hit["al"] = Vector3(-0.05, 0.05, 1)
		hit["el"] = 0.0
	else:
		hit["ar"] = Vector3(0.05, 0.05, 1)
		hit["er"] = 0.0
	return seq(u, [[0.0, guard], [0.15, hit], [0.45, hit], [1.0, _stand()]])

static func _kick(u: float) -> Dictionary:
	var load := S({"sp": Vector3(-5, 0, 0), "lr": Vector4(60, 110, -10, 4), "ll": bent_legs(0.05),
		"al": Vector3(1, 0, 0.2), "ar": Vector3(-1, 0, 0.2)})
	var hit := S({"sp": Vector3(-22, 0, 0), "hd": Vector3(15, 0, 0), "lr": Vector4(95, 0, 20, 2), "ll": bent_legs(0.06),
		"al": Vector3(1, 0.3, -0.2), "el": 10.0, "ar": Vector3(-1, 0.3, -0.2), "er": 10.0})
	return seq(u, [[0.0, load], [0.12, hit], [0.55, hit], [1.0, _stand()]])

static func _sweep_kick(u: float) -> Dictionary:
	var low := S({"off": Vector3(0, -0.4, 0), "sp": Vector3(40, 0, 0), "hd": Vector3(-30, 0, 0),
		"ll": bent_legs(0.4, 10), "lr": Vector4(20, 0, 10, 80),
		"al": Vector3(0.3, -1, 0.3), "el": 0.0, "ar": Vector3(-0.3, -1, 0.3), "er": 0.0})
	var d := seq(u, [[0.0, _crouch(0.0)], [0.15, low], [0.75, low], [1.0, _crouch(0.0)]])
	d["pel"] = Vector3(0, 360.0 * _ease(clampf((u - 0.15) / 0.6, 0, 1)), 0)
	return d

static func _jump_kick(u: float) -> Dictionary:
	var hit := S({"sp": Vector3(-20, 0, 0), "ll": Vector4(90, 0, 10, 4), "lr": Vector4(10, 70, 0, 4),
		"al": Vector3(1, 0.2, -0.5), "el": 10.0, "ar": Vector3(-1, 0.2, -0.5), "er": 10.0})
	return seq(u, [[0.0, _fall(0.0)], [0.2, hit], [0.55, hit], [1.0, _fall(0.0)]])

static func _dive(u: float) -> Dictionary:
	var fly := S({"flip": Vector3(80, 0, 0), "sp": Vector3(-10, 0, 0), "hd": Vector3(-50, 0, 0),
		"al": Vector3(0.2, 0.1, 1), "el": 0.0, "ar": Vector3(-0.2, 0.1, 1), "er": 0.0,
		"ll": Vector4(-10, 10, 30, 5), "lr": Vector4(-10, 25, 30, 5)})
	return seq(u, [[0.0, _air_open()], [0.35, fly], [1.0, fly]])

static func _slide_kick(u: float) -> Dictionary:
	var slide := S({"off": Vector3(0, -0.55, 0), "flip": Vector3(-35, 0, 0), "sp": Vector3(-10, 0, 0), "hd": Vector3(20, 0, 0),
		"lr": Vector4(80, 0, 20, 4), "ll": Vector4(40, 90, -10, 8),
		"al": Vector3(0.9, -0.5, -0.4), "el": 10.0, "ar": Vector3(-0.9, -0.5, -0.4), "er": 10.0})
	return seq(u, [[0.0, _run(0.0)], [0.3, slide], [1.0, slide]])

static func _butt_slide(u: float) -> Dictionary:
	var b := sin(TAU * u)
	return S({"off": Vector3(0, -0.62, -0.05), "sp": Vector3(-20 + 3 * b, 0, 0), "hd": Vector3(15, 0, 0),
		"ll": Vector4(80, 10, 0, 10), "lr": Vector4(80, 10, 0, 10),
		"al": Vector3(0.9, -0.5, -0.4), "el": 10.0 + 5 * b, "ar": Vector3(-0.9, -0.5, -0.4), "er": 10.0 - 5 * b})

static func _belly_slide(u: float) -> Dictionary:
	var b := sin(TAU * u)
	return S({"flip": Vector3(88, 0, 0), "off": Vector3(0, -0.72, 0), "sp": Vector3(-25, 0, 0), "hd": Vector3(-40, 0, 0),
		"al": Vector3(0.3, 0.2, 1), "el": 5.0, "ar": Vector3(-0.3, 0.2, 1), "er": 5.0,
		"ll": Vector4(-15, 30 + 10 * b, 30, 8), "lr": Vector4(-15, 30 - 10 * b, 30, 8)})

static func _slide_stop(u: float) -> Dictionary:
	return seq(u, [[0.0, _crouch(0.0)], [0.6, _crouch(0.0)], [1.0, _stand()]])

static func _gp_spin(u: float) -> Dictionary:
	var d := _lerp_spec(_air_open(), _gp_fall(0.0), _ease(clampf(u / 0.3, 0, 1)))
	d["flip"] = Vector3(360.0 * _ease(clampf(u / 0.85, 0, 1)), 0, 0)
	return d

static func _gp_fall(u: float) -> Dictionary:
	var j := 2.0 * sin(TAU * u)
	return S({"sp": Vector3(10, 0, 0), "hd": Vector3(5, 0, 0), "off": Vector3(0, 0.05, 0),
		"ll": Vector4(95 + j, 120, -10, 14), "lr": Vector4(95 - j, 120, -10, 14),
		"al": Vector3(1, 0.7, 0), "el": 50.0, "ar": Vector3(-1, 0.7, 0), "er": 50.0})

static func _gp_land(u: float) -> Dictionary:
	var impact := S({"off": Vector3(0, -0.5, 0), "sp": Vector3(10, 0, 0), "ll": Vector4(90, 140, -40, 20), "lr": Vector4(90, 140, -40, 20),
		"al": Vector3(1, -0.2, 0), "el": 10.0, "ar": Vector3(-1, -0.2, 0), "er": 10.0})
	return seq(u, [[0.0, _gp_fall(0.0)], [0.08, impact], [0.5, impact], [1.0, _crouch(0.0)]])

static func _rollout(u: float, dir: float) -> Dictionary:
	var d := _lerp_spec(_tuck(), _fall(0.0), _ease(clampf((u - 0.6) / 0.4, 0, 1)))
	d["flip"] = Vector3(360.0 * dir * _ease(clampf(u / 0.8, 0, 1)), 0, 0)
	return d

# ---------------------------------------------------------------- dano

static func _kb(u: float, dir: float) -> Dictionary:
	# dir -1: cai de costas · +1: cai de barriga. Pivô nos pés.
	var lie := S({"flip": Vector3(85 * dir, 0, 0), "off": Vector3(0, -0.85, -0.25 * dir), "sp": Vector3(-10 * dir, 0, 0),
		"al": Vector3(1, 0.4 * dir, 0), "el": 20.0, "ar": Vector3(-1, 0.4 * dir, 0), "er": 20.0,
		"ll": Vector4(10, 20, 0, 12), "lr": Vector4(25, 40, 0, 12)})
	var hit := S({"sp": Vector3(25 * dir, 0, 0), "hd": Vector3(-20 * dir, 0, 0), "al": Vector3(0.8, 0.6, 0.4), "ar": Vector3(-0.8, 0.6, 0.4)})
	return seq(u, [[0.0, hit], [0.3, lie], [0.65, lie], [0.8, _crouch(0.0)], [1.0, _stand()]])

static func _air_kb(u: float) -> Dictionary:
	var s := sin(TAU * u)
	return S({"sp": Vector3(-30, 0, 0), "hd": Vector3(25, 0, 0), "al": Vector3(0.6, 0.3 + 0.2 * s, 0.8), "el": 30.0, "ar": Vector3(-0.6, 0.3 - 0.2 * s, 0.8), "er": 30.0,
		"ll": Vector4(45 + 10 * s, 40, 0, 8), "lr": Vector4(30 - 10 * s, 30, 0, 8)})

static func _bonk(u: float) -> Dictionary:
	var hit := S({"sp": Vector3(-25, 0, 0), "hd": Vector3(-30, 0, 0), "al": Vector3(1, 0.4, 0.5), "el": 30.0, "ar": Vector3(-1, 0.4, 0.5), "er": 30.0,
		"ll": Vector4(30, 30, 0, 8), "lr": Vector4(10, 20, 0, 8)})
	return seq(u, [[0.0, _air_open()], [0.2, hit], [1.0, _air_kb(0.0)]])

# ---------------------------------------------------------------- bordas

static func _ledge_hang(u: float) -> Dictionary:
	var s := sin(TAU * u)
	# a cápsula fica com o topo na borda: o corpo sobe para as mãos alcançarem ~1,9 m
	return S({"off": Vector3(0, HANG_LIFT, 0), "sp": Vector3(4 + 2 * s, 0, 0), "hd": Vector3(-20, 0, 0),
		"al": Vector3(0.2, 1, 0.3), "el": 8.0, "ar": Vector3(-0.2, 1, 0.3), "er": 8.0, "hl": Vector3(-60, 0, 0), "hr": Vector3(-60, 0, 0),
		"ll": Vector4(8 + 6 * s, 15, 20, 4), "lr": Vector4(2 - 6 * s, 10, 20, 4)})

## A cápsula sobe e depois avança (o plugin a move); a pose acompanha: puxa, sobe o joelho, fica em pé.
static func _ledge_climb(u: float, length: float) -> Dictionary:
	var pull := S({"sp": Vector3(25, 0, 0), "hd": Vector3(-25, 0, 0), "off": Vector3(0, HANG_LIFT * 0.5, 0.05),
		"al": Vector3(0.3, -0.2, 1), "el": 100.0, "ar": Vector3(-0.3, -0.2, 1), "er": 100.0,
		"ll": Vector4(30, 40, 0, 4), "lr": Vector4(5, 20, 20, 4)})
	var knee := S({"sp": Vector3(35, 0, 0), "off": Vector3(0, -0.2, 0), "al": Vector3(0.3, -1, 0.5), "el": 30.0, "ar": Vector3(-0.3, -1, 0.5), "er": 30.0,
		"ll": Vector4(100, 120, -20, 6), "lr": Vector4(10, 60, 30, 6)})
	return seq(u, [[0.0, _ledge_hang(0.0)], [0.35, pull], [0.65, knee], [1.0, _stand()]])

static func _ledge_climb_down(u: float) -> Dictionary:
	return seq(u, [[0.0, _stand()], [0.4, _crouch(0.0)], [1.0, _ledge_hang(0.0)]])

# ================================================================== exportação para o Unreal

## Grava <out_dir>/<nome>.glb com esqueleto, malha (cores por vértice) e todos os clipes
## (nomes sem o prefixo "RigPawn|"). Devolve o caminho gravado ou "" em caso de erro.
static func export_gltf(recipe: Dictionary, out_dir: String) -> String:
	var built := CharGen.build(recipe)
	var src_root: Node3D = built.node
	var skel: Skeleton3D = built.skeleton
	var mi: MeshInstance3D = built.mesh_instance
	var ap: AnimationPlayer = built.player
	var name_: String = built.recipe.name

	var root := Node3D.new()
	root.name = name_
	skel.get_parent().remove_child(skel)
	skel.owner = null
	mi.owner = null
	skel.name = "Skeleton3D"
	root.add_child(skel)
	skel.owner = root
	mi.owner = root
	var ap2 := AnimationPlayer.new()
	ap2.name = "AnimationPlayer"
	root.add_child(ap2)
	ap2.owner = root
	var lib := AnimationLibrary.new()
	var src_lib := ap.get_animation_library("")
	for n in src_lib.get_animation_list():
		var a: Animation = src_lib.get_animation(n).duplicate()
		for t in range(a.get_track_count()):
			a.track_set_path(t, NodePath(str(a.track_get_path(t)).replace(TRACK_ROOT, "Skeleton3D:")))
		lib.add_animation(str(n).trim_prefix(PREFIX), a)
	ap2.add_animation_library("", lib)
	src_root.free()
	_bake_palette(mi, name_)

	DirAccess.make_dir_recursive_absolute(out_dir)
	var path := out_dir.path_join(name_ + ".glb")
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	if err == OK:
		err = doc.write_to_filesystem(state, path)
	root.free()
	if err != OK:
		push_error("glTF %s: erro %d" % [path, err])
		return ""
	return path

## Troca as cores por vértice por uma textura de paleta (blocos de 8×8 px, uma cor por bloco) e UVs
## no centro de cada bloco. Motores que ignoram COLOR_0 (o importador glTF do Unreal) recebem o material
## pronto, e as cores ficam editáveis numa imagem.
static func _bake_palette(mi: MeshInstance3D, name_: String) -> void:
	const BLOCK := 8
	const GRID := 8
	var src: ArrayMesh = mi.mesh
	var arrays := src.surface_get_arrays(0)
	var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var index := {}
	var palette: Array[Color] = []
	var uvs := PackedVector2Array()
	uvs.resize(cols.size())
	for i in range(cols.size()):
		var c := Color(cols[i].r, cols[i].g, cols[i].b, 1.0)
		var key := c.to_html(false)
		if not index.has(key):
			index[key] = palette.size()
			palette.append(c)
		var k: int = index[key]
		uvs[i] = Vector2((float(k % GRID) + 0.5) / GRID, (float(k / GRID) + 0.5) / GRID)
	var rows := maxi(1, int(ceil(float(palette.size()) / GRID)))
	var img := Image.create(GRID * BLOCK, maxi(rows, GRID) * BLOCK, false, Image.FORMAT_RGBA8)
	img.fill(Color.MAGENTA)
	for k in range(palette.size()):
		img.fill_rect(Rect2i((k % GRID) * BLOCK, (k / GRID) * BLOCK, BLOCK, BLOCK), palette[k])
	if palette.size() > GRID * GRID:
		push_warning("%s: %d cores, a paleta 8x8 só guarda 64" % [name_, palette.size()])
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.resource_name = name_ + "_palette"
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 0.9
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	mi.mesh = mesh


# ---------------------------------------------------------------- clipes adicionados na comparação com o original
# (tempos e uso tirados do código da decompilação: frames de passo, janelas de acerto e trocas de animação)

## Passo na ponta dos pés: abaixo de velocidade 5, ao sair do repouso.
static func _tiptoe(u: float) -> Dictionary:
	var ph := TAU * u
	var legs := _cycle_legs(ph, 18.0, 55.0)
	var sw := sin(ph)
	for i in range(2):
		legs[i] = legs[i] + Vector4(5, 10, 18, 0)   # na ponta dos pés
	return S({"pel": Vector3(6, 6 * sw, 0), "sp": Vector3(16, -6 * sw, 0), "off": Vector3(0, -0.05 + 0.015 * absf(cos(ph)), 0),
		"hd": Vector3(-12, 8 * sw, 0), "ll": legs[0], "lr": legs[1],
		"al": Vector3(0.3, -0.3, 0.6), "el": 90.0 + 10 * sw, "ar": Vector3(-0.3, -0.3, 0.6), "er": 90.0 - 10 * sw,
		"hl": Vector3(0, 0, 30), "hr": Vector3(0, 0, 30)})

## Fim da derrapagem: o corpo volta para a frente com um pequeno balanço.
static func _skid_stop(u: float) -> Dictionary:
	var over := S({"sp": Vector3(14, 0, 0), "off": Vector3(0, -0.04, 0), "hd": Vector3(-6, 0, 0),
		"al": Vector3(0.6, -0.6, 0.4), "el": 30.0, "ar": Vector3(-0.6, -0.6, 0.4), "er": 30.0, "ll": bent_legs(0.04), "lr": bent_legs(0.04)})
	return seq(u, [[0.0, _skid(0.0)], [0.4, over], [1.0, _stand()]])

## Segunda parte da meia-volta (velocidade abaixo de 18): gira sobre o pé de apoio.
static func _turn_pivot(u: float) -> Dictionary:
	var d := _lerp_spec(_skid(0.0), S({"sp": Vector3(12, 0, 0), "off": Vector3(0, -0.06, 0), "ll": Vector4(10, 30, -10, 6), "lr": Vector4(-25, 45, 20, 6),
		"al": Vector3(0.9, 0.0, 0.4), "el": 40.0, "ar": Vector3(-0.9, 0.0, -0.4), "er": 40.0}), _ease(u))
	d["pel"] = Vector3(d.pel.x, -90.0 * _ease(u), d.pel.z)
	return d

## De frente para a parede, mãos espalmadas nela.
static func _wall_stand(u: float) -> Dictionary:
	var b := sin(TAU * u)
	return S({"sp": Vector3(6 + 1.5 * b, 0, 0), "hd": Vector3(-6, 10 * sin(PI * u), 0), "off": Vector3(0, 0.004 * b, 0.02),
		"al": Vector3(0.45, 0.3, 1), "el": 55.0, "ar": Vector3(-0.45, 0.3, 1), "er": 55.0, "hl": Vector3(0, 0, 70), "hr": Vector3(0, 0, 70),
		"ll": Vector4(-5, 5, 5, 4), "lr": Vector4(8, 10, -5, 4)})

## Segunda metade do pulo duplo (desce): braços e pernas abertos, comemorando.
static func _double_jump_fall(u: float) -> Dictionary:
	var open := S({"sp": Vector3(-14, 0, 0), "hd": Vector3(-12, 0, 0), "al": Vector3(1, 0.9, 0.2), "el": 10.0, "ar": Vector3(-1, 0.9, 0.2), "er": 10.0,
		"ll": Vector4(30, 45, -10, 16), "lr": Vector4(10, 30, 0, 16)})
	return seq(u, [[0.0, _tuck()], [0.4, open], [1.0, _lerp_spec(open, _fall(0.0), 0.5)]])

## Contato com a parede no ar (janela do wall kick): achatado contra ela, pronto para impulsionar.
static func _wall_hit(u: float) -> Dictionary:
	var flat := S({"sp": Vector3(-10, 0, 0), "hd": Vector3(-25, 0, 0), "off": Vector3(0, 0.02, 0.03),
		"al": Vector3(0.8, 0.7, 0.6), "el": 30.0, "ar": Vector3(-0.8, 0.7, 0.6), "er": 30.0, "hl": Vector3(0, 0, 70), "hr": Vector3(0, 0, 70),
		"ll": Vector4(45, 90, -10, 8), "lr": Vector4(-5, 30, 20, 8)})
	return seq(u, [[0.0, _fall(0.0)], [0.4, flat], [1.0, flat]])

## O long jump aterrissa direto agachado (a ação seguinte é Crouching).
static func _long_jump_land(u: float) -> Dictionary:
	var deep := S({"off": Vector3(0, -0.36, 0.02), "ll": bent_legs(0.36, 10), "lr": bent_legs(0.36, 10), "sp": Vector3(40, 0, 0), "hd": Vector3(-30, 0, 0),
		"al": Vector3(0.5, -0.3, 0.9), "el": 20.0, "ar": Vector3(-0.5, -0.3, 0.9), "er": 20.0})
	return seq(u, [[0.0, _long_jump(1.0)], [0.25, deep], [1.0, _crouch(0.0)]])
