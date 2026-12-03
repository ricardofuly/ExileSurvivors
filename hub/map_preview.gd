class_name MapPreview
extends Control
## Prévia do mapa de uma Chave (Atlas): roda o próprio gerador (run/level_gen.gd) com a semente da
## Chave — é exatamente o mapa que você vai jogar — e desenha um minimapa de cima: chão, trilhas, água,
## piso de pedra, vazio, bosques, rochas, ruínas e cristais, mais o ponto de início no centro.
## O gerador leva ~0,3–0,4 s, então roda numa thread de trabalho (a tela não trava) e fica em cache.

const RES := 192                     ## pixels do minimapa (= LevelGen.MAP_RES, 0,5 m por pixel)
static var _cache := {}              ## "semente|bioma|denso" -> Image

var _key := ""
var _tex: ImageTexture
var _task := -1
var _fade := 0.0
var biome_color := Color.WHITE

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	custom_minimum_size = Vector2(300, 300)

## Mostra o mapa de uma semente/bioma (troca suave; reaproveita o cache).
func show_map(seed_: int, biome: String, dense: bool) -> void:
	var k := "%d|%s|%s" % [seed_, biome, dense]
	if k == _key:
		return
	_key = k
	biome_color = (DB.BIOMES.get(biome, DB.BIOMES.ruinas).obstacle as Color).lightened(0.3)
	if _cache.has(k):
		_apply(k, _cache[k])
		return
	_tex = null
	_fade = 0.0
	queue_redraw()
	_task = WorkerThreadPool.add_task(func():
		var img := build_image(seed_, biome, dense)
		_on_built.call_deferred(k, img))

func _on_built(k: String, img: Image) -> void:
	_cache[k] = img
	if k == _key and is_inside_tree():
		_apply(k, img)

func _apply(_k: String, img: Image) -> void:
	_tex = ImageTexture.create_from_image(img)
	_fade = 0.0 if UIFx.motion_on() else 1.0
	queue_redraw()

func _process(delta: float) -> void:
	if _tex != null and _fade < 1.0:
		_fade = minf(1.0, _fade + delta * 3.0)
		queue_redraw()

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)   # não deixa a thread solta ao sair do Atlas
		_task = -1

## Cor dos bosques no minimapa (e na legenda do Atlas).
static func tree_color(biome: String) -> Color:
	var g: Dictionary = Arena.GRASS.get(biome, Arena.GRASS.ruinas)
	return (g.base as Color).lerp(g.tip, 0.35).darkened(0.15)

## Monta o minimapa (pode rodar fora da thread principal: só usa o gerador e Image).
static func build_image(seed_: int, biome: String, dense: bool) -> Image:
	var gen: Dictionary = LevelGen.new().generate(seed_, biome, dense)
	var bdef: Dictionary = DB.BIOMES.get(biome, DB.BIOMES.ruinas)
	var g: Dictionary = Arena.GRASS.get(biome, Arena.GRASS.ruinas)
	var wc: Array = Arena.WATER.get(biome, Arena.WATER.ruinas)
	var soil: Color = bdef.ground
	var grass: Color = (g.base as Color).lerp(g.tip, 0.45)
	var path := soil.lerp(Color(0.5, 0.4, 0.27), 0.6)
	var stone := (bdef.obstacle as Color).darkened(0.15)
	var water: Color = (wc[0] as Color).lerp(wc[1], 0.35)
	var img := Image.create(RES, RES, false, Image.FORMAT_RGBA8)
	var gi: Image = gen.ground_img
	var vi: Image = gen.ground_img2
	for y in RES:
		for x in RES:
			var m := gi.get_pixel(x, y)          # R trilha, G grama, B água, A piso de pedra
			var c := soil
			c = c.lerp(grass, smoothstep(0.15, 0.55, m.g))
			c = c.lerp(stone, smoothstep(0.3, 0.6, m.a) * 0.85)
			c = c.lerp(path, smoothstep(0.3, 0.6, m.r))
			c = c.lerp(water, smoothstep(0.3, 0.55, m.b))
			c = c.lerp(Color(0.02, 0.01, 0.04), smoothstep(0.45, 0.8, vi.get_pixel(x, y).r))
			c.a = 1.0
			img.set_pixel(x, y, c)
	# obstáculos por célula (48×48, 4 px cada): pontos com borda, como num mapa desenhado
	var kind: PackedByteArray = gen.kind
	var tree_c := tree_color(biome)
	var cols := {LevelGen.WALL: (bdef.obstacle as Color).lightened(0.25), LevelGen.PILLAR: (bdef.obstacle as Color).lightened(0.45),
		LevelGen.ROCK: (bdef.obstacle as Color).lightened(0.1), LevelGen.TREE: tree_c, LevelGen.CRYSTAL: Color(0.7, 0.45, 1.0)}
	var cell := RES / LevelGen.GW
	var h := RandomNumberGenerator.new()
	h.seed = seed_
	for cz in LevelGen.GW:
		for cx in LevelGen.GW:
			var k: int = kind[cz * LevelGen.GW + cx]
			if not cols.has(k):
				continue
			var col: Color = cols[k]
			var cxp := cx * cell + cell * 0.5 + h.randf_range(-0.8, 0.8)
			var czp := cz * cell + cell * 0.5 + h.randf_range(-0.8, 0.8)
			var r := cell * (0.75 if k == LevelGen.TREE else (0.6 if k == LevelGen.ROCK else 0.5))
			for py in range(int(czp - r) - 1, int(czp + r) + 2):
				for px in range(int(cxp - r) - 1, int(cxp + r) + 2):
					if px < 0 or py < 0 or px >= RES or py >= RES:
						continue
					var d := Vector2(px + 0.5 - cxp, py + 0.5 - czp).length()
					if d <= r:
						img.set_pixel(px, py, col.darkened(0.35) if d > r - 0.9 else col)
	return img

func _draw() -> void:
	var s := minf(size.x, size.y)
	var o := Vector2((size.x - s) * 0.5, 0.0)
	var rect := Rect2(o, Vector2(s, s))
	draw_rect(rect, Color(0.03, 0.035, 0.045))
	if _tex == null:
		# gerando: anel girando no meio
		var c := rect.get_center()
		var a := float(Time.get_ticks_msec()) / 300.0
		draw_arc(c, 16.0, a, a + 4.2, 24, UIKit.ACCENT, 2.0, true)
		draw_string(UIKit.font("caps"), c + Vector2(-60, 40), "GERANDO MAPA", HORIZONTAL_ALIGNMENT_CENTER, 120, 12, UIKit.TEXT_DIM)
		queue_redraw()
	else:
		draw_texture_rect(_tex, rect, false, Color(1, 1, 1, _fade))
		# início (centro): losango brasa com anel
		var c2 := rect.get_center()
		var r2 := s * 0.025
		draw_circle(c2, r2 * 2.2, Color(0.95, 0.64, 0.24, 0.18 * _fade))
		draw_colored_polygon(PackedVector2Array([c2 + Vector2(0, -r2), c2 + Vector2(r2, 0), c2 + Vector2(0, r2), c2 + Vector2(-r2, 0)]), Color(UIKit.ACCENT, _fade))
		# vinheta leve nas bordas
		for i in 6:
			var w := 2.0 + i * 3.0
			draw_rect(rect.grow(-w * 0.5), Color(0, 0, 0, 0.05), false, w)
	draw_rect(rect, Color(biome_color, 0.55), false, 1.5)
	# cantos (moldura de mapa)
	var L := 14.0
	for cc in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		var sx := 1.0 if cc.x <= rect.position.x + 1.0 else -1.0
		var sy := 1.0 if cc.y <= rect.position.y + 1.0 else -1.0
		draw_line(cc, cc + Vector2(L * sx, 0), UIKit.ACCENT, 2.0)
		draw_line(cc, cc + Vector2(0, L * sy), UIKit.ACCENT, 2.0)
