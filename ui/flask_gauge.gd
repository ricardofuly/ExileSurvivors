class_name FlaskGauge
extends Control
## Frasco que enche (HUD e tela Personagem): o ícone 3D do frasco equipado com um shader que mostra o
## líquido no nível das cargas (ui/flask_fill.gdshader). Usa os ícones `item_<base>_full/_empty` que a
## ferramenta de equipamento exporta para os frascos; sem eles, cai no ícone comum (sem enchimento).

const SHADER := preload("res://ui/flask_fill.gdshader")
static var _bands := {}           ## base -> Vector2(y_top, y_bottom) em UV

var base_id := ""
var fill := 1.0
var partial := 1.0
var ticks := 0
var glow := 0.0
var dim := 0.0
var _rect: TextureRect
var _mat: ShaderMaterial

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect = TextureRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER

## Frasco de um item (Dictionary do Items) ou de uma base ("flask_life"). Devolve self.
func set_base(id: String) -> FlaskGauge:
	if id == base_id:
		return self
	base_id = id
	var full := Visuals.icon("item_%s_full" % id)
	var empty := Visuals.icon("item_%s_empty" % id)
	if full == null or empty == null:
		_rect.material = null
		_rect.texture = Visuals.item_icon(id)
		return self
	_rect.texture = empty
	_rect.material = _mat
	_mat.set_shader_parameter("full_tex", full)
	var band := band_of(id, full, empty)
	_mat.set_shader_parameter("y_top", band.x)
	_mat.set_shader_parameter("y_bottom", band.y)
	var avg := _avg_liquid(full, empty)
	_mat.set_shader_parameter("surface", avg.lightened(0.55))
	_apply()
	return self

func set_level(f: float, p: float = -1.0, n_ticks: int = 0, glow_: float = 0.0, dim_: float = 0.0) -> void:
	fill = clampf(f, 0.0, 1.0)
	partial = clampf(p if p >= 0.0 else f, fill, 1.0)
	ticks = n_ticks
	glow = glow_
	dim = dim_
	_apply()

func _apply() -> void:
	if _rect.material == null:
		_rect.modulate = Color(1, 1, 1, 0.45 + 0.55 * fill) if dim < 0.5 else Color(0.5, 0.5, 0.5, 0.6)
		return
	_mat.set_shader_parameter("fill", fill)
	_mat.set_shader_parameter("partial", partial)
	_mat.set_shader_parameter("ticks", ticks)
	_mat.set_shader_parameter("glow", glow)
	_mat.set_shader_parameter("dim", dim)

## Faixa vertical do líquido no ícone: linhas onde o cheio difere do vazio.
static func band_of(id: String, full: Texture2D, empty: Texture2D) -> Vector2:
	if _bands.has(id):
		return _bands[id]
	var out := Vector2(0.3, 0.9)
	var a := full.get_image()
	var b := empty.get_image()
	if a != null and b != null and a.get_size() == b.get_size():
		if a.is_compressed():
			a.decompress()
		if b.is_compressed():
			b.decompress()
		var top := -1
		var bot := -1
		for y in a.get_height():
			for x in range(0, a.get_width(), 2):
				var ca := a.get_pixel(x, y)
				var cb := b.get_pixel(x, y)
				if ca.a > 0.5 and Vector3(ca.r - cb.r, ca.g - cb.g, ca.b - cb.b).length() > 0.06:
					if top < 0:
						top = y
					bot = y
					break
		if top >= 0:
			out = Vector2(float(top) / a.get_height(), float(bot + 1) / a.get_height())
	_bands[id] = out
	return out

static func _avg_liquid(full: Texture2D, empty: Texture2D) -> Color:
	var a := full.get_image()
	var b := empty.get_image()
	if a == null or b == null or a.get_size() != b.get_size():
		return Color(1, 0.9, 0.8)
	var acc := Vector3.ZERO
	var n := 0
	for y in range(0, a.get_height(), 3):
		for x in range(0, a.get_width(), 3):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if ca.a > 0.5 and Vector3(ca.r - cb.r, ca.g - cb.g, ca.b - cb.b).length() > 0.06:
				acc += Vector3(ca.r, ca.g, ca.b)
				n += 1
	if n == 0:
		return Color(1, 0.9, 0.8)
	acc /= n
	return Color(acc.x, acc.y, acc.z)

## Base do frasco equipado num slot (padrão: Vida / Mercúrio, que é o utilitário de fábrica).
static func base_for_slot(slot: String) -> String:
	var it = GameState.chr.get("equipment", {}).get(slot)
	if typeof(it) == TYPE_DICTIONARY and str(it.get("base", "")) != "":
		return str(it.base)
	return "flask_life" if slot == "flask1" else "flask_quick"

## Cargas máximas de vida com um item de frasco (base 3 + bônus do item).
static func life_charges(item) -> int:
	var n := 3
	if typeof(item) == TYPE_DICTIONARY:
		for m in Items.item_mods(item):
			if m.stat == "flask_charges":
				n += int(m.value)
	return n
