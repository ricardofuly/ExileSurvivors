extends Node3D
## Efeitos visuais de protótipo em pools: anéis, discos de zona, telegrafias, raios e números de dano.
## Orçamento fixo (GDD §14.2): quando o pool acaba, o efeito mais antigo é reciclado.

const RING_POOL := 90
const SEG_POOL := 90
const TEXT_POOL := 70

class Disc:
	var node: MeshInstance3D
	var mat: StandardMaterial3D
	var t := 0.0
	var dur := 0.0
	var r0 := 0.0
	var r1 := 0.0
	var a0 := 0.0
	var mode := 0        # 0 livre, 1 anel que expande, 2 persistente (zona), 3 telegrafia (preenche)
	var id := 0

var density := 1.0
var stats := {}               ## quantas vezes cada efeito foi pedido (auditoria de VFX: --vfxstats)
var discs: Array[Disc] = []
var disc_cursor := 0
var next_id := 1
var segs: Array = []       # [node, mat, t, dur]
var seg_cursor := 0
var texts: Array = []      # [Label3D, t, dur, vel]
var text_cursor := 0
var disc_mesh: CylinderMesh
var ring_mesh: TorusMesh
var seg_mesh: BoxMesh
var cone_cache := {}

func _ready() -> void:
	disc_mesh = CylinderMesh.new()
	disc_mesh.top_radius = 1.0
	disc_mesh.bottom_radius = 1.0
	disc_mesh.height = 0.04
	disc_mesh.radial_segments = 28
	disc_mesh.rings = 1
	seg_mesh = BoxMesh.new()
	seg_mesh.size = Vector3(1, 1, 1)
	for i in range(RING_POOL):
		var d := Disc.new()
		d.node = MeshInstance3D.new()
		d.node.mesh = disc_mesh
		d.mat = _mat(Color.WHITE)
		d.node.material_override = d.mat
		d.node.visible = false
		d.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(d.node)
		discs.append(d)
	for i in range(SEG_POOL):
		var n := MeshInstance3D.new()
		n.mesh = seg_mesh
		var m := _mat(Color.WHITE)
		n.material_override = m
		n.visible = false
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
		segs.append([n, m, 0.0, 0.0])
	for i in range(TEXT_POOL):
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = false
		l.pixel_size = 0.012
		l.font_size = 64
		l.outline_size = 14
		l.visible = false
		add_child(l)
		texts.append([l, 0.0, 0.0, 0.0])

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _take_disc() -> Disc:
	for i in range(RING_POOL):
		var d: Disc = discs[(disc_cursor + i) % RING_POOL]
		if d.mode == 0:
			disc_cursor = (disc_cursor + i + 1) % RING_POOL
			return d
	# recicla o próximo não persistente
	for i in range(RING_POOL):
		var d2: Disc = discs[(disc_cursor + i) % RING_POOL]
		if d2.mode == 1:
			disc_cursor = (disc_cursor + i + 1) % RING_POOL
			return d2
	return null

## Anel/explosão que expande e some.
func ring(x: float, z: float, r: float, color: Color, dur: float = 0.3, alpha: float = 0.45) -> void:
	stats["ring"] = int(stats.get("ring", 0)) + 1   # contagem para auditoria (--vfxstats)
	if density < 1.0 and randf() > density:
		return
	var d := _take_disc()
	if d == null:
		return
	d.node.mesh = disc_mesh
	d.mode = 1
	d.t = 0.0
	d.dur = dur
	d.r0 = r * 0.35
	d.r1 = r
	d.a0 = alpha
	d.mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	d.node.position = Vector3(x, 0.16, z)
	d.node.rotation = Vector3.ZERO
	d.node.scale = Vector3(d.r0, 1, d.r0)
	d.node.visible = true

## Disco persistente (zona no chão). Devolve um id para remover com `free_zone`.
func zone(x: float, z: float, r: float, color: Color, alpha: float = 0.28) -> int:
	stats["zone"] = int(stats.get("zone", 0)) + 1   # contagem para auditoria (--vfxstats)
	var d := _take_disc()
	if d == null:
		return 0
	d.node.mesh = disc_mesh
	d.mode = 2
	d.id = next_id
	next_id += 1
	d.mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	d.node.position = Vector3(x, 0.13, z)
	d.node.rotation = Vector3.ZERO
	d.node.scale = Vector3(r, 1, r)
	d.node.visible = true
	return d.id

func move_zone(id: int, x: float, z: float, r: float = -1.0) -> void:
	for d in discs:
		if d.mode == 2 and d.id == id:
			d.node.position = Vector3(x, 0.13, z)
			if r > 0.0:
				d.node.scale = Vector3(r, 1, r)
			return

func free_zone(id: int) -> void:
	if id == 0:
		return
	for d in discs:
		if d.mode == 2 and d.id == id:
			d.mode = 0
			d.node.visible = false
			return

## Telegrafia circular: contorno fixo + preenchimento que cresce até o impacto.
func telegraph(x: float, z: float, r: float, delay: float, color: Color = Color(1.0, 0.15, 0.15)) -> void:
	stats["telegraph"] = int(stats.get("telegraph", 0)) + 1   # contagem para auditoria (--vfxstats)
	var outline := _take_disc()
	if outline != null:
		outline.node.mesh = disc_mesh
		outline.mode = 1
		outline.t = 0.0
		outline.dur = delay
		outline.r0 = r
		outline.r1 = r
		outline.a0 = 0.16
		outline.mat.albedo_color = Color(color.r, color.g, color.b, 0.16)
		outline.node.position = Vector3(x, 0.15, z)
		outline.node.rotation = Vector3.ZERO
		outline.node.scale = Vector3(r, 1, r)
		outline.node.visible = true
	var fill := _take_disc()
	if fill != null:
		fill.node.mesh = disc_mesh
		fill.mode = 3
		fill.t = 0.0
		fill.dur = delay
		fill.r0 = 0.05
		fill.r1 = r
		fill.a0 = 0.42
		fill.mat.albedo_color = Color(color.r, color.g, color.b, 0.42)
		fill.node.position = Vector3(x, 0.18, z)
		fill.node.rotation = Vector3.ZERO
		fill.node.scale = Vector3(0.05, 1, 0.05)
		fill.node.visible = true

## Telegrafia em faixa (carga do chefe, estouro).
func telegraph_line(a: Vector2, b: Vector2, width: float, delay: float, color: Color = Color(1.0, 0.15, 0.15)) -> void:
	stats["telegraph_line"] = int(stats.get("telegraph_line", 0)) + 1   # contagem para auditoria (--vfxstats)
	_segment(a, b, width, 0.05, Color(color.r, color.g, color.b, 0.3), delay, 0.16)

func _segment(a: Vector2, b: Vector2, width: float, height: float, color: Color, dur: float, y: float) -> void:
	var s: Array = segs[seg_cursor]
	seg_cursor = (seg_cursor + 1) % SEG_POOL
	var n: MeshInstance3D = s[0]
	var m: StandardMaterial3D = s[1]
	var mid := (a + b) * 0.5
	var d := b - a
	var len := maxf(d.length(), 0.01)
	n.position = Vector3(mid.x, y, mid.y)
	n.rotation = Vector3(0, -atan2(d.y, d.x), 0)
	n.scale = Vector3(len, height, width)
	m.albedo_color = color
	n.visible = true
	s[2] = 0.0
	s[3] = dur

## Raio: polilinha de segmentos finos com leve zigue-zague.
func lightning(points: PackedVector2Array, color: Color, dur: float = 0.16, width: float = 0.16) -> void:
	stats["lightning"] = int(stats.get("lightning", 0)) + 1   # contagem para auditoria (--vfxstats)
	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var mid := (a + b) * 0.5 + Vector2(randf_range(-0.5, 0.5), randf_range(-0.5, 0.5))
		_segment(a, mid, width, 0.1, color, dur, 1.1)
		_segment(mid, b, width, 0.1, color, dur, 1.1)

## Cone (golpe em arco): setor de disco.
func cone(x: float, z: float, dir: Vector2, r: float, arc_deg: float, color: Color, dur: float = 0.25) -> void:
	stats["cone"] = int(stats.get("cone", 0)) + 1   # contagem para auditoria (--vfxstats)
	var d := _take_disc()
	if d == null:
		return
	var key := int(arc_deg)
	if not cone_cache.has(key):
		cone_cache[key] = _sector_mesh(arc_deg)
	d.node.mesh = cone_cache[key]
	d.mode = 1
	d.t = 0.0
	d.dur = dur
	d.r0 = r * 0.5
	d.r1 = r
	d.a0 = 0.5
	d.mat.albedo_color = Color(color.r, color.g, color.b, 0.5)
	d.node.position = Vector3(x, 0.2, z)
	d.node.rotation = Vector3(0, -atan2(dir.y, dir.x), 0)
	d.node.scale = Vector3(d.r0, 1, d.r0)
	d.node.visible = true

func _sector_mesh(arc_deg: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 14
	var half := deg_to_rad(arc_deg) * 0.5
	for i in range(steps):
		var a0 := -half + (2.0 * half) * i / steps
		var a1 := -half + (2.0 * half) * (i + 1) / steps
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(cos(a1), 0, sin(a1)))
		st.add_vertex(Vector3(cos(a0), 0, sin(a0)))
	return st.commit()

## Texto flutuante (números de dano agregados, avisos).
func text(x: float, z: float, s: String, color: Color, size: float = 1.0, dur: float = 0.7) -> void:
	var t: Array = texts[text_cursor]
	text_cursor = (text_cursor + 1) % TEXT_POOL
	var l: Label3D = t[0]
	l.text = s
	l.modulate = color
	l.outline_modulate = Color(0, 0, 0, 0.9)
	l.scale = Vector3.ONE * size
	l.position = Vector3(x + randf_range(-0.3, 0.3), 2.2, z + randf_range(-0.3, 0.3))
	l.visible = true
	t[1] = 0.0
	t[2] = dur

func tick(dt: float) -> void:
	for d in discs:
		if d.mode == 0 or d.mode == 2:
			continue
		d.t += dt
		var k := clampf(d.t / maxf(d.dur, 0.001), 0.0, 1.0)
		var r := lerpf(d.r0, d.r1, k)
		d.node.scale = Vector3(r, 1, r)
		if d.mode == 1:
			var c := d.mat.albedo_color
			c.a = d.a0 * (1.0 - k * k)
			d.mat.albedo_color = c
		if d.t >= d.dur:
			d.mode = 0
			d.node.visible = false
	for s in segs:
		var n: MeshInstance3D = s[0]
		if not n.visible:
			continue
		s[2] += dt
		if s[2] >= s[3]:
			n.visible = false
	for t in texts:
		var l: Label3D = t[0]
		if not l.visible:
			continue
		t[1] += dt
		l.position.y += dt * 1.8
		var k2: float = t[1] / t[2]
		l.modulate.a = 1.0 - k2 * k2
		l.outline_modulate.a = 0.9 * (1.0 - k2 * k2)
		if t[1] >= t[2]:
			l.visible = false
