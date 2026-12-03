class_name UIIcons
extends RefCounted
## Ícones de interface do game-icons.net (CC BY 3.0 — créditos em assets/ui_icons/LICENSE-game-icons.txt,
## origem de cada um em assets/ui_icons/sources.json). SVG brancos importados a 128 px com mipmaps:
## pinte com modulate/cor. Categorias: cur (moedas), boon (boons e boons do altar), use (consumíveis
## das cartas), enemy (bestiário), affix (afixos de Raro), chal (desafios).

const DIR := "res://assets/ui_icons"
static var _cache := {}

static func get_icon(cat: String, id: String) -> Texture2D:
	var k := cat + "/" + id
	if _cache.has(k):
		return _cache[k]
	var path := DIR.path_join(k + ".svg")
	var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_cache[k] = tex
	return tex

static func has(cat: String, id: String) -> bool:
	return get_icon(cat, id) != null

## Desenha o ícone centrado num retângulo (mantém proporção). Devolve false se não houver ícone.
static func draw(ci: CanvasItem, cat: String, id: String, rect: Rect2, col: Color = Color.WHITE) -> bool:
	var tex := get_icon(cat, id)
	if tex == null:
		return false
	var s := minf(rect.size.x, rect.size.y)
	ci.draw_texture_rect(tex, Rect2(rect.get_center() - Vector2(s, s) * 0.5, Vector2(s, s)), false, col)
	return true

## TextureRect pronto (px × px), pintado na cor.
static func rect(cat: String, id: String, px: int = 20, col: Color = Color.WHITE) -> TextureRect:
	var r := TextureRect.new()
	r.texture = get_icon(cat, id)
	r.custom_minimum_size = Vector2(px, px)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.modulate = col
	return r

## BBCode do ícone para RichTextLabel ("" se não houver).
static func bb(cat: String, id: String, px: int = 18, col: Color = Color.WHITE) -> String:
	if not has(cat, id):
		return ""
	return "[img=%dx%d color=#%s]%s[/img]" % [px, px, col.to_html(false), DIR.path_join(cat + "/" + id + ".svg")]
