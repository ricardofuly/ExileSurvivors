class_name MapScenePreview
extends SubViewportContainer
## Prévia 3D do mapa da Chave no Atlas (design: o centro da tela é a própria arena, com o texto por
## cima): monta a arena com a semente da Chave (a mesma da run, Atlas.key_seed), no modo natural, com
## a luz e a névoa do bioma, e renderiza UMA vez (UPDATE_ONCE) — o hub não paga um mapa 3D por quadro.
## Sem janela (testes headless) não monta nada.

var vp: SubViewport
var _key := ""
var _arena: Node3D
var _cam: Camera3D
var _env: WorldEnvironment
var _sun: DirectionalLight3D
var _fade: ColorRect

func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	_cam = Camera3D.new()
	_cam.fov = 38.0
	_cam.far = 220.0
	vp.add_child(_cam)
	_fade = ColorRect.new()
	_fade.color = UIKit.BG
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)

## Mostra o mapa de uma Chave. Remonta só se a semente/bioma/densidade mudarem.
func show_map(seed_: int, biome_id: String, dense: bool) -> void:
	var k := "%d|%s|%s" % [seed_, biome_id, dense]
	if k == _key or DisplayServer.get_name() == "headless":
		return
	_key = k
	_fade.modulate.a = 1.0
	_build.call_deferred(seed_, biome_id, dense, k)

func _build(seed_: int, biome_id: String, dense: bool, k: String) -> void:
	if k != _key or not is_inside_tree():
		return
	for n in [_arena, _env, _sun]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	var biome: Dictionary = DB.BIOMES.get(biome_id, DB.BIOMES.ruinas)
	_env = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = biome.fog
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.68)
	env.ambient_light_energy = 0.5
	env.fog_enabled = true
	env.fog_light_color = biome.fog
	env.fog_density = 0.012
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.3
	env.glow_hdr_threshold = 1.2
	_env.environment = env
	vp.add_child(_env)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-50, 35, 0)
	_sun.light_energy = 1.05
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 90.0
	vp.add_child(_sun)
	_arena = Node3D.new()
	_arena.set_script(load("res://run/arena.gd"))
	vp.add_child(_arena)
	_arena.build(seed_, biome_id, biome, dense, true)
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.5, 0.5, 0.5, 0.0))              # grama e água em repouso (sem a horda)
	_arena.set_bend_map(ImageTexture.create_from_image(img))
	# câmera baixa e inclinada sobre o mapa, mirando o lado mais "cheio" a partir do centro
	var target := _interest_point()
	var dir := Vector3(0.35, 0.0, 1.0).normalized()
	_cam.look_at_from_position(target + dir * 36.0 + Vector3(0, 34.0, 0), target + Vector3(0, -4.0, 0))
	# alguns quadros para a grama/sombras assentarem, depois congela
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i in 4:
		await RenderingServer.frame_post_draw
	if k != _key or not is_inside_tree():
		return
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if UIFx.motion_on():
		create_tween().tween_property(_fade, "modulate:a", 0.0, 0.45)
	else:
		_fade.modulate.a = 0.0

## Ponto a uns 12–16 m do centro na direção com mais obstáculos (bosque, ruína, rochas): o quadro
## mostra o caráter do mapa em vez de grama vazia.
func _interest_point() -> Vector3:
	var best := Vector3.ZERO
	var best_n := -1
	var blocked: PackedByteArray = _arena.blocked
	for i in 8:
		var a := TAU * i / 8.0
		var p := Vector2(cos(a), sin(a)) * 14.0
		var n := 0
		for dz in range(-4, 5):
			for dx in range(-4, 5):
				var cx := int((p.x + 48.0) / 2.0) + dx
				var cz := int((p.y + 48.0) / 2.0) + dz
				if cx >= 0 and cz >= 0 and cx < 48 and cz < 48 and blocked[cz * 48 + cx] == 1:
					n += 1
		# quer algum mato, mas não parede fechada
		var score := n if n < 45 else 90 - n
		if score > best_n:
			best_n = score
			best = Vector3(p.x, 0, p.y)
	return best
