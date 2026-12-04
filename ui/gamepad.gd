extends CanvasLayer
## Encaminha o controle para a interface. A movimentação e o combate usam o InputMap.

signal input_device_changed

const STICK_DEADZONE := 0.24
const OVERLAY_GROUP := &"gamepad_overlay"
const DIRECTIONS := {
	JOY_BUTTON_DPAD_UP: [SIDE_TOP, KEY_UP],
	JOY_BUTTON_DPAD_DOWN: [SIDE_BOTTOM, KEY_DOWN],
	JOY_BUTTON_DPAD_LEFT: [SIDE_LEFT, KEY_LEFT],
	JOY_BUTTON_DPAD_RIGHT: [SIDE_RIGHT, KEY_RIGHT],
}

var screen_source: Callable
var device := -1
var _left := Vector2.ZERO
var _right := Vector2.ZERO
var _cursor: Polygon2D
var _scope: Control
var _left_pressed := false
var _context_pressed := false
var _last_click := -1000
var _last_click_pos := Vector2.INF
var _wheel_held := Vector2i.ZERO
var _hold_direction := -1
var _repeat_at := 0
var _cursor_armed := true
var _dispatching := false

func _ready() -> void:
	layer = 119
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cursor = Polygon2D.new()
	_cursor.polygon = PackedVector2Array([Vector2(0, 0), Vector2(4, 20), Vector2(8, 14), Vector2(15, 17), Vector2(18, 13)])
	_cursor.color = Color("ffd28a")
	_cursor.hide()
	add_child(_cursor)
	Input.joy_connection_changed.connect(_on_connection_changed)
	var mappings := "user://gamepad_mappings.txt"
	if FileAccess.file_exists(mappings):
		for line in FileAccess.get_file_as_string(mappings).split("\n"):
			var mapping := line.strip_edges()
			if not mapping.is_empty() and not mapping.begins_with("#"):
				Input.add_joy_mapping(mapping, true)

func confirm_label() -> String:
	return _family_label("A", "✕", "Sul")

func back_label() -> String:
	return _family_label("B", "○", "Voltar")

func shoulder_label(right: bool) -> String:
	return _family_label("RB" if right else "LB", "R1" if right else "L1", "Ombro D" if right else "Ombro E")

func _family_label(xbox: String, playstation: String, generic: String) -> String:
	var name_ := Input.get_joy_name(device).to_lower() if device >= 0 else ""
	if "dualsense" in name_ or "dualshock" in name_ or "playstation" in name_ or "sony" in name_ or "ps4" in name_ or "ps5" in name_:
		return playstation
	if "xbox" in name_ or "xinput" in name_:
		return xbox
	return generic

func _set_device(id: int) -> void:
	if device == id:
		return
	_release_pointer_buttons()
	_left = Vector2.ZERO
	_right = Vector2.ZERO
	_wheel_held = Vector2i.ZERO
	_hold_direction = -1
	_last_click = -1000
	_cursor.hide()
	device = id
	input_device_changed.emit()

func _on_connection_changed(id: int, connected: bool) -> void:
	if not connected and id == device:
		_set_device(-1)

func _current_scope() -> Control:
	if not screen_source.is_valid():
		return null
	var screen: Control = screen_source.call()
	if not is_instance_valid(screen):
		return null
	var top := screen
	for node in get_tree().get_nodes_in_group(OVERLAY_GROUP):
		if screen.is_ancestor_of(node) and node.is_visible_in_tree() and not node.is_queued_for_deletion():
			top = node
	return top

func _sync_scope() -> void:
	var screen := _current_scope()
	if screen != _scope:
		_release_pointer_buttons()
		_cursor.hide()
		_hold_direction = -1
		_last_click = -1000
		_cursor_armed = _scope != null
		_scope = screen
		if device >= 0 and screen != null and not screen.has_meta("gamepad_keyboard") and _focus_in_scope() == null:
			var initial := _default_focus()
			if initial != null:
				initial.grab_focus()

func _input(event: InputEvent) -> void:
	if _dispatching or not screen_source.is_valid():
		return
	if event is InputEventJoypadMotion:
		_on_motion(event)
	elif event is InputEventJoypadButton:
		if event.pressed:
			_set_device(event.device)
		if event.device == device:
			_on_button(event)
	elif event is InputEventMouseMotion or event is InputEventMouseButton or (event is InputEventKey and event.pressed):
		_set_device(-1)

func _on_motion(event: InputEventJoypadMotion) -> void:
	if event.device != device and absf(event.axis_value) < STICK_DEADZONE:
		return
	_set_device(event.device)
	_sync_scope()
	match event.axis:
		JOY_AXIS_LEFT_X: _left.x = event.axis_value
		JOY_AXIS_LEFT_Y: _left.y = event.axis_value
		JOY_AXIS_RIGHT_X: _right.x = event.axis_value
		JOY_AXIS_RIGHT_Y: _right.y = event.axis_value
		JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT:
			var i := int(event.axis == JOY_AXIS_TRIGGER_RIGHT)
			var active := int(event.axis_value > 0.55)
			if active > _wheel_held[i] and not Transition.busy:
				if _scope != null:
					_show_cursor()
					_click_wheel(MOUSE_BUTTON_WHEEL_DOWN if i == 1 else MOUSE_BUTTON_WHEEL_UP)
				else:
					_tap_key(KEY_PAGEDOWN if i == 1 else KEY_PAGEUP)
			_wheel_held[i] = active
	if _scope != null:
		get_viewport().set_input_as_handled()

func _on_button(event: InputEventJoypadButton) -> void:
	_sync_scope()
	var button := event.button_index
	if not event.pressed:
		if button == _hold_direction:
			_hold_direction = -1
		if button == JOY_BUTTON_A and _left_pressed:
			_set_pointer_button(MOUSE_BUTTON_LEFT, false)
		elif button == JOY_BUTTON_X and _context_pressed:
			_set_pointer_button(MOUSE_BUTTON_RIGHT, false)
	if _scope == null and button not in [JOY_BUTTON_START, JOY_BUTTON_BACK, JOY_BUTTON_RIGHT_STICK]:
		return
	get_viewport().set_input_as_handled()
	if Transition.busy:
		return
	if DIRECTIONS.has(button) and event.pressed:
		_hold_direction = button
		_repeat_at = Time.get_ticks_msec() + 340
		_navigate(button)
		return
	match button:
		JOY_BUTTON_A:
			if event.pressed and _cursor.visible:
				_set_pointer_button(MOUSE_BUTTON_LEFT, true)
			elif event.pressed:
				_accept()
		JOY_BUTTON_B, JOY_BUTTON_START:
			if event.pressed:
				if _scope != null and _scope.has_meta("gamepad_back"):
					_scope.get_meta("gamepad_back").call_deferred()
				else:
					_tap_key(KEY_ESCAPE)
		JOY_BUTTON_BACK:
			if event.pressed and (_scope == null or not _scope.is_in_group(OVERLAY_GROUP) or _scope.has_meta("gamepad_guide")):
				_tap_key(KEY_F1)
		JOY_BUTTON_RIGHT_STICK:
			if event.pressed and (_scope == null or _scope.has_meta("gamepad_training")):
				_tap_key(KEY_F2)
		JOY_BUTTON_X:
			if event.pressed:
				_show_cursor()
				_set_pointer_button(MOUSE_BUTTON_RIGHT, true)
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			if event.pressed and _scope.has_method("gamepad_switch_tab"):
				_scope.gamepad_switch_tab(1 if button == JOY_BUTTON_RIGHT_SHOULDER else -1)

func _process(delta: float) -> void:
	if device < 0:
		return
	_sync_scope()
	if _scope == null or Transition.busy:
		return
	if _hold_direction >= 0 and Time.get_ticks_msec() >= _repeat_at:
		_repeat_at = Time.get_ticks_msec() + 110
		_navigate(_hold_direction)
	var axis := _right if _right.length_squared() > _left.length_squared() else _left
	var strength := axis.length()
	if strength <= STICK_DEADZONE:
		_cursor_armed = true
		return
	if not _cursor_armed or _hold_direction >= 0:
		return
	_show_cursor()
	var speed := remap(minf(strength, 1.0), STICK_DEADZONE, 1.0, 0.05, 1.0)
	var previous := _cursor.position
	var bounds := get_viewport().get_visible_rect()
	_cursor.position = (_cursor.position + axis.normalized() * speed * bounds.size.y * minf(delta, 0.05)).clamp(bounds.position, bounds.end - Vector2.ONE)
	if previous != _cursor.position:
		var motion := InputEventMouseMotion.new()
		motion.relative = _cursor.position - previous
		_send_pointer(motion)

func _navigate(button: int) -> void:
	_cursor.hide()
	if _scope.has_meta("gamepad_keyboard"):
		get_viewport().gui_release_focus()
		_tap_key(DIRECTIONS[button][1])
		return
	var owner := _focus_in_scope()
	if owner == null:
		var first := _default_focus()
		if first != null:
			first.grab_focus()
		return
	if owner is BaseButton or (owner is LineEdit and button in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]):
		var neighbor := owner.find_valid_focus_neighbor(DIRECTIONS[button][0])
		if neighbor != null and _scope.is_ancestor_of(neighbor):
			neighbor.grab_focus()
	else:
		_tap_key(DIRECTIONS[button][1])

func _accept() -> void:
	if _scope.has_meta("gamepad_keyboard"):
		get_viewport().gui_release_focus()
	elif _focus_in_scope() == null:
		get_viewport().gui_release_focus()
		var first := _default_focus()
		if first != null:
			first.grab_focus()
	_tap_key(KEY_ENTER)

func _focus_in_scope() -> Control:
	var owner := get_viewport().gui_get_focus_owner()
	return owner if owner != null and _scope.is_ancestor_of(owner) else null

func _default_focus() -> Control:
	if _scope.has_meta("gamepad_default"):
		var preferred: Control = _scope.get_meta("gamepad_default")
		if is_instance_valid(preferred) and preferred.is_visible_in_tree():
			return preferred
	return _first_focusable(_scope)

func _first_focusable(parent: Node) -> Control:
	for child in parent.get_children():
		if child is Control:
			if not child.is_visible_in_tree() or child.is_queued_for_deletion():
				continue
			if child.focus_mode == Control.FOCUS_ALL and (not child is BaseButton or not child.disabled):
				return child
		var found := _first_focusable(child)
		if found != null:
			return found
	return null

func _tap_key(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		_dispatch.call_deferred(event)

func _show_cursor() -> void:
	if _cursor.visible:
		return
	var focused := _focus_in_scope()
	var bounds := get_viewport().get_visible_rect()
	_cursor.position = focused.get_global_rect().get_center() if focused != null else bounds.get_center()
	_cursor.position = _cursor.position.clamp(bounds.position, bounds.end - Vector2.ONE)
	_cursor.show()
	_send_pointer(InputEventMouseMotion.new())

func _release_pointer_buttons() -> void:
	if _left_pressed:
		_set_pointer_button(MOUSE_BUTTON_LEFT, false)
	if _context_pressed:
		_set_pointer_button(MOUSE_BUTTON_RIGHT, false)

func _set_pointer_button(button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	if button == MOUSE_BUTTON_LEFT:
		_left_pressed = pressed
		if pressed:
			var now := Time.get_ticks_msec()
			event.double_click = now - _last_click < 400 and _last_click_pos.distance_to(_cursor.position) < 8.0
			_last_click = -1000 if event.double_click else now
			_last_click_pos = _cursor.position
	else:
		_context_pressed = pressed
	_send_pointer(event)

func _click_wheel(button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	_send_pointer(event)

func _send_pointer(event: InputEventMouse) -> void:
	event.position = _cursor.position
	event.global_position = _cursor.position
	event.button_mask = (MOUSE_BUTTON_MASK_LEFT if _left_pressed else 0) | (MOUSE_BUTTON_MASK_RIGHT if _context_pressed else 0)
	_dispatch.call_deferred(event)

func _dispatch(event: InputEvent) -> void:
	_dispatching = true
	get_viewport().push_input(event, true)
	_dispatching = false
