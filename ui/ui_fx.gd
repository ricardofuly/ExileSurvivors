class_name UIFx
extends RefCounted
## Tweens de game feel da UI (as keyframes do design: rise-in, pop, stamp, shake, float-up, card-deal…).
## Todas respeitam a opção "Animações da interface" (Opções); com ela desligada, o estado final é aplicado na hora.

static func motion_on() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return true
	var gs = tree.root.get_node_or_null("GameState")
	if gs == null or (gs.data as Dictionary).is_empty():
		return true
	return bool(gs.data.get("settings", {}).get("ui_motion", true))

static func _center_pivot(c: Control) -> void:
	c.pivot_offset = c.size * 0.5
	if not c.resized.is_connected(_on_resized.bind(c)):
		c.resized.connect(_on_resized.bind(c))

static func _on_resized(c: Control) -> void:
	if is_instance_valid(c):
		c.pivot_offset = c.size * 0.5

static func _tw(c: Node) -> Tween:
	var t := c.create_tween()
	t.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	return t

## Entra subindo e aparecendo (filhos de Container sobem por escala; os livres, por posição também).
static func rise_in(c: Control, delay: float = 0.0, dist: float = 14.0, dur: float = 0.34) -> Tween:
	if not motion_on() or not is_instance_valid(c):
		return null
	_center_pivot(c)
	c.modulate.a = 0.0
	var in_container: bool = c.get_parent() is Container
	c.scale = Vector2(0.97, 0.97) if in_container else Vector2.ONE
	var t := _tw(c)
	t.set_parallel(true)
	t.tween_property(c, "modulate:a", 1.0, dur * 0.8).set_delay(delay)
	t.tween_property(c, "scale", Vector2.ONE, dur).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if not in_container:
		var p := c.position
		c.position = p + Vector2(0, dist)
		t.tween_property(c, "position", p, dur).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	return t

## Filhos entram um depois do outro.
static func stagger(parent: Node, step: float = 0.035, start: float = 0.0, limit: int = 40) -> void:
	var i := 0
	for ch in parent.get_children():
		if ch is Control and (ch as Control).visible:
			rise_in(ch, start + step * mini(i, limit))
			i += 1

static func fade_in(c: CanvasItem, dur: float = 0.25, delay: float = 0.0) -> Tween:
	if not motion_on() or not is_instance_valid(c):
		return null
	c.modulate.a = 0.0
	var t := _tw(c)
	t.tween_property(c, "modulate:a", 1.0, dur).set_delay(delay)
	return t

## Pulinho de destaque (contador mudou, botão confirmado).
static func pop(c: Control, amount: float = 1.12, dur: float = 0.28) -> Tween:
	if not motion_on() or not is_instance_valid(c):
		return null
	_center_pivot(c)
	var t := _tw(c)
	t.tween_property(c, "scale", Vector2(amount, amount), dur * 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "scale", Vector2.ONE, dur * 0.65).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return t

## Carimbo: chega grande e transparente e bate no lugar (títulos de vitória/derrota).
static func stamp(c: Control, from: float = 1.8, dur: float = 0.42, delay: float = 0.0) -> Tween:
	if not motion_on() or not is_instance_valid(c):
		return null
	_center_pivot(c)
	c.scale = Vector2(from, from)
	c.modulate.a = 0.0
	var t := _tw(c)
	t.set_parallel(true)
	t.tween_property(c, "scale", Vector2.ONE, dur).set_delay(delay).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "modulate:a", 1.0, dur * 0.4).set_delay(delay)
	return t

## Tremida horizontal (erro, ação negada).
static func shake(c: Control, amount: float = 8.0, dur: float = 0.32) -> Tween:
	if not motion_on() or not is_instance_valid(c):
		return null
	var base_x := c.position.x
	var t := _tw(c)
	var steps := 6
	for i in range(steps):
		var k := 1.0 - float(i) / steps
		t.tween_property(c, "position:x", base_x + (amount if i % 2 == 0 else -amount) * k, dur / (steps + 1))
	t.tween_property(c, "position:x", base_x, dur / (steps + 1))
	return t

## Brilho rápido de modulate (acerto, coleta).
static func flash(c: CanvasItem, col: Color = Color(1.6, 1.4, 1.1), dur: float = 0.3) -> Tween:
	if not motion_on() or not is_instance_valid(c):
		return null
	var base := c.modulate
	c.modulate = Color(col.r, col.g, col.b, base.a)
	var t := _tw(c)
	t.tween_property(c, "modulate", base, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	return t

## Pulso contínuo (algo esperando ação: pontos livres, receita pronta).
static func breathe(c: Control, amount: float = 1.04, period: float = 1.6) -> Tween:
	if not motion_on() or not is_instance_valid(c):
		return null
	_center_pivot(c)
	var t := _tw(c)
	t.set_loops()
	t.tween_property(c, "scale", Vector2(amount, amount), period * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(c, "scale", Vector2.ONE, period * 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return t

## Conta um número de `from` até `to` num Label (com pulinho no final).
static func count_to(l: Label, from: float, to: float, dur: float = 0.6, fmt: Callable = Callable(), delay: float = 0.0) -> Tween:
	var f: Callable = fmt if fmt.is_valid() else func(v: float) -> String: return UIKit.fmt_int(int(round(v)))
	if not motion_on() or not is_instance_valid(l):
		if is_instance_valid(l):
			l.text = f.call(to)
		return null
	l.text = f.call(from)
	var t := _tw(l)
	t.tween_method(func(v: float): l.text = f.call(v), from, to, dur).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_callback(func(): pop(l, 1.15, 0.22))
	return t

## Texto que sobe e some (ganho de moeda, "+1 ponto").
static func float_text(parent: Control, text: String, at: Vector2, col: Color, size: int = 18, rise: float = 46.0) -> void:
	if not is_instance_valid(parent):
		return
	var l := UIKit.num(text, size, col)
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.top_level = true
	parent.add_child(l)
	l.global_position = at - Vector2(0, size)
	if not motion_on():
		parent.get_tree().create_timer(0.8).timeout.connect(l.queue_free)
		return
	var t := _tw(l)
	t.set_parallel(true)
	t.tween_property(l, "global_position:y", l.global_position.y - rise, 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.4)
	t.chain().tween_callback(l.queue_free)

## Carta sendo distribuída: vem de baixo, girando, com atraso por índice.
static func deal(c: Control, index: int, total: int) -> Tween:
	if not motion_on() or not is_instance_valid(c):
		return null
	_center_pivot(c)
	c.modulate.a = 0.0
	c.scale = Vector2(0.82, 0.82)
	c.rotation = deg_to_rad((index - (total - 1) * 0.5) * 7.0)
	var t := _tw(c)
	t.set_parallel(true)
	var d := 0.08 + index * 0.09
	t.tween_property(c, "modulate:a", 1.0, 0.22).set_delay(d)
	t.tween_property(c, "scale", Vector2.ONE, 0.48).set_delay(d).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "rotation", 0.0, 0.5).set_delay(d).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return t

## Liga hover de "levantar" num cartão (escala + brilho da borda via modulate).
static func hover_lift(c: Control, amount: float = 1.04) -> void:
	_center_pivot(c)
	c.mouse_entered.connect(func():
		if motion_on() and is_instance_valid(c):
			var t := _tw(c)
			t.tween_property(c, "scale", Vector2(amount, amount), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	c.mouse_exited.connect(func():
		if is_instance_valid(c):
			var t := _tw(c)
			t.tween_property(c, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT))
