extends CanvasLayer
## Autoload "Transition": troca de tela com cortina escura e um risco de brasa que atravessa o meio.
## Uso: await Transition.go(func(): troca_a_cena())   ou   await Transition.cover() ... Transition.uncover()

var _dim: ColorRect
var _line: ColorRect
var _glow: ColorRect
var busy := false

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dim = ColorRect.new()
	_dim.color = Color("08090b")
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.modulate.a = 0.0
	add_child(_dim)
	_glow = ColorRect.new()
	_glow.color = Color(UIKit.ACCENT.r, UIKit.ACCENT.g, UIKit.ACCENT.b, 0.18)
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_glow)
	_line = ColorRect.new()
	_line.color = UIKit.ACCENT
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_line)
	_layout_line(0.0, 0.0)

func _layout_line(w_frac: float, a: float) -> void:
	var vs: Vector2 = get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1600, 900)
	var w := vs.x * w_frac
	_line.position = Vector2((vs.x - w) * 0.5, vs.y * 0.5 - 1.0)
	_line.size = Vector2(w, 2.0)
	_line.modulate.a = a
	_glow.position = Vector2((vs.x - w) * 0.5, vs.y * 0.5 - 18.0)
	_glow.size = Vector2(w, 36.0)
	_glow.modulate.a = a

func cover(dur: float = 0.32) -> void:
	busy = true
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	var j = get_node_or_null("/root/Juice")
	if j != null:
		j.play("whoosh")
	if not UIFx.motion_on():
		_dim.modulate.a = 1.0
		return
	var t := create_tween()
	t.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	t.set_parallel(true)
	t.tween_property(_dim, "modulate:a", 1.0, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	t.tween_method(func(v: float): _layout_line(v, 1.0), 0.0, 1.0, dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	await t.finished

func uncover(dur: float = 0.42) -> void:
	if not UIFx.motion_on():
		_dim.modulate.a = 0.0
		_layout_line(0.0, 0.0)
	else:
		var t := create_tween()
		t.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		t.set_parallel(true)
		t.tween_property(_dim, "modulate:a", 0.0, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.tween_method(func(v: float): _layout_line(1.0, v), 1.0, 0.0, dur * 0.6)
		await t.finished
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	busy = false

## Cobre, executa `fn` (troca de cena), espera dois quadros e descobre.
func go(fn: Callable) -> void:
	if busy:
		fn.call()
		return
	await cover()
	fn.call()
	await get_tree().process_frame
	await get_tree().process_frame
	await uncover()
