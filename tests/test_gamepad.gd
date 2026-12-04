extends Node
## Exercita o fluxo com InputEventJoypad, sem um controle físico.

const DEVICE := 7
var failures := 0
var checks := 0
var main: Node

func _ready() -> void:
	GameState.no_save = true
	GameState.new_game()
	GameState.data.settings.ui_motion = false
	await get_tree().process_frame
	main = load("res://main.tscn").instantiate()
	main.name = "Main"
	get_tree().root.add_child(main)
	await _frames()
	await _menu_and_hub()
	if main.hub_layer != null:
		await _run_and_cards()
		await _training()
	print("TEST GAMEPAD: %d verificações, %d falhas" % [checks, failures])
	main.queue_free()
	await _frames()
	get_tree().quit(0 if failures == 0 else 1)

func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)

func _frames(count: int = 4) -> void:
	for i in count:
		await get_tree().process_frame

func _button(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = DEVICE
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		await _frames(2)
	await _frames()

func _axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = DEVICE
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)

func _menu_and_hub() -> void:
	var menu = main.menu_layer.get_child(0)
	await _button(JOY_BUTTON_DPAD_DOWN)
	await _button(JOY_BUTTON_DPAD_DOWN)
	_check(menu.focus_i == 2, "O direcional deve selecionar Opções no menu")
	await _button(JOY_BUTTON_A)
	var options := Gamepad._current_scope()
	_check(options != null and options != menu and options.has_signal("closed"), "A deve abrir as opções")
	await _button(JOY_BUTTON_B)
	_check(Gamepad._current_scope() == menu, "B deve sair das opções")
	await _button(JOY_BUTTON_DPAD_UP)
	await _button(JOY_BUTTON_DPAD_UP)
	await _button(JOY_BUTTON_A)
	_check(Gamepad._current_scope() is ClassSelectScreen, "A deve abrir a seleção de classes")
	await _button(JOY_BUTTON_DPAD_RIGHT)
	var select_screen := Gamepad._current_scope() as ClassSelectScreen
	if select_screen == null:
		return
	var selected := select_screen.current_class()
	await _button(JOY_BUTTON_A)
	_check(Gamepad._current_scope() != select_screen, "A deve avançar para a criação do personagem")
	await _button(JOY_BUTTON_A)
	await _frames(16)
	_check(main.hub_layer != null and GameState.chr["class"] == selected, "A deve confirmar a classe e abrir o hub")
	if main.hub_layer == null:
		return
	var hub = main.hub_layer.get_child(0)
	await _button(JOY_BUTTON_RIGHT_SHOULDER)
	_check(hub.tabs.current_tab == 1, "RB deve avançar a aba do hub")
	await _button(JOY_BUTTON_LEFT_SHOULDER)
	_check(hub.tabs.current_tab == 0, "LB deve voltar a aba do hub")
	await _button(JOY_BUTTON_BACK)
	var guide := Gamepad._current_scope()
	_check(guide != null and guide != hub and guide.has_meta("gamepad_guide"), "Select deve abrir o guia no hub")
	var close_button := get_viewport().gui_get_focus_owner()
	_check(close_button is Button and guide.is_ancestor_of(close_button), "Foco deve ficar dentro do guia")
	if close_button != null:
		_axis(JOY_AXIS_RIGHT_X, 0.25)
		await _frames()
		_axis(JOY_AXIS_RIGHT_X, 0.0)
		await _frames()
		_check(Gamepad._cursor.visible, "O analógico direito deve ativar o cursor")
		await _button(JOY_BUTTON_A)
		_check(Gamepad._current_scope() == hub, "A deve clicar no botão de fechar com o cursor")

func _run_and_cards() -> void:
	GameState.data.tutorial.off = true
	GameState.start_run({"mode": "map", "key": DB.new_key(1, "ruinas"), "seed": 124})
	await _frames(16)
	var run = main.run_node
	_check(is_instance_valid(run) and Gamepad._current_scope() == null, "A partida deve liberar o controle de movimento")
	if not is_instance_valid(run):
		return
	var before: Vector2 = run.player.pos
	_axis(JOY_AXIS_LEFT_X, 0.8)
	await get_tree().create_timer(0.20).timeout
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_check((run.player.pos as Vector2).distance_to(before) > 0.1, "O analógico esquerdo deve mover o jogador")
	before = run.player.pos
	var down := InputEventJoypadButton.new()
	down.device = DEVICE
	down.button_index = JOY_BUTTON_DPAD_DOWN
	down.pressed = true
	Input.parse_input_event(down)
	await get_tree().create_timer(0.20).timeout
	down = down.duplicate()
	down.pressed = false
	Input.parse_input_event(down)
	_check((run.player.pos as Vector2).distance_to(before) > 0.1, "O direcional deve mover na partida")
	var zoom: float = run.cam_zoom
	_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await _frames()
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	_check(run.cam_zoom < zoom, "O gatilho esquerdo deve aproximar a câmera")
	await _button(JOY_BUTTON_A)
	_check(run.player.dodge_cd > 0.0, "A deve esquivar durante a partida")
	run.player.life = run.player.max_life * 0.5
	var charges: int = run.player.flask_charges
	await _button(JOY_BUTTON_LEFT_SHOULDER)
	_check(run.player.flask_charges == charges - 1, "LB deve consumir o frasco de vida")
	await _button(JOY_BUTTON_RIGHT_SHOULDER)
	_check(run.player.util_t > 0.0, "RB deve usar o frasco utilitário")
	await _button(JOY_BUTTON_START)
	_check(run.paused and Gamepad._current_scope() == run.hud.modal_root, "Start deve abrir a pausa")
	await _button(JOY_BUTTON_B)
	_check(not run.paused, "B deve fechar a pausa")
	await _button(JOY_BUTTON_BACK)
	_check(is_instance_valid(run.hud.guide), "Select deve abrir o guia na partida")
	before = run.player.pos
	_axis(JOY_AXIS_LEFT_X, 0.8)
	await get_tree().create_timer(0.12).timeout
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_check(run.player.pos == before, "O analógico deve controlar só o cursor enquanto o guia está aberto")
	await _button(JOY_BUTTON_BACK)
	_check(not is_instance_valid(run.hud.guide), "Select deve fechar o guia na partida")
	run.pending_levels = 1
	await _frames()
	_check(run.hud.modal_kind == "cards", "O level-up deve exibir as cartas")
	if run.hud.modal_kind != "cards":
		return
	var first := get_viewport().gui_get_focus_owner()
	await _button(JOY_BUTTON_DPAD_RIGHT)
	var second := get_viewport().gui_get_focus_owner()
	_check(second != first and run.hud.modal_root.is_ancestor_of(second), "Direcional deve mover o foco entre cartas")
	await _button(JOY_BUTTON_A)
	_check(run.picks.size() == 1 and not run.modal, "A deve escolher uma carta e voltar à partida")

func _training() -> void:
	GameState.start_run({"mode": "dummy", "key": DB.new_key(1, "ruinas"), "seed": 124})
	await _frames(16)
	var run = main.run_node
	if not is_instance_valid(run) or run.mode != "dummy":
		_check(false, "O modo de treino deve carregar")
		return
	await _button(JOY_BUTTON_RIGHT_STICK)
	_check(run.hud.dummy_navigation and Gamepad._current_scope() == run.hud.dummy_panel, "R3 deve ativar a navegação do treino")
	await _button(JOY_BUTTON_B)
	_check(not run.hud.dummy_navigation, "B deve devolver o controle ao jogador no treino")
