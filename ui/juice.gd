extends Node
## Autoload "Juice": game feel global da interface.
##  • todo botão criado em qualquer tela ganha hover (cresce), clique (afunda e volta), som e,
##    se estiver desativado, um "não" (tremida + som grave) — sem precisar mexer em cada tela;
##  • sons de UI do pacote Cozy UI SFX (assets/sounds); os sintetizados em código ficam de reserva
##    para o que o pacote não cobre ou se o arquivo faltar;
##  • aplica as Opções (volumes por barramento, tela cheia, VSync).

const SETTINGS_DEFAULTS := {
	"master": 0.8, "music": 0.7, "sfx": 0.8, "ui": 0.7,
	"fullscreen": false, "vsync": true, "screen_shake": 1.0, "ui_motion": true,
	"damage_numbers": true, "vfx_density": 1.0, "horde_scale": 1.0,
}
const BUSES := ["Music", "SFX", "UI"]
const RATE := 22050

var _sounds := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last_hover := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	for i in range(8):
		var p := AudioStreamPlayer.new()
		p.bus = "UI"
		add_child(p)
		_players.append(p)
	_build_sounds()
	get_tree().node_added.connect(_on_node_added)
	apply_settings()

# ================================================================== opções
func settings() -> Dictionary:
	var gs = get_node_or_null("/root/GameState")
	if gs == null or (gs.data as Dictionary).is_empty():
		return SETTINGS_DEFAULTS.duplicate()
	if not gs.data.has("settings"):
		gs.data["settings"] = {}
	var s: Dictionary = gs.data.settings
	for k in SETTINGS_DEFAULTS:
		if not s.has(k):
			s[k] = SETTINGS_DEFAULTS[k]
	return s

func setting(key: String):
	return settings().get(key, SETTINGS_DEFAULTS.get(key))

func set_setting(key: String, value) -> void:
	settings()[key] = value
	apply_settings()

func apply_settings() -> void:
	var s := settings()
	_set_bus("Master", float(s.master))
	_set_bus("Music", float(s.music))
	_set_bus("SFX", float(s.sfx))
	_set_bus("UI", float(s.ui))
	if DisplayServer.get_name() == "headless":
		return
	var want_fs: bool = bool(s.fullscreen)
	var mode := DisplayServer.window_get_mode()
	var is_fs: bool = mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if want_fs != is_fs:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if want_fs else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(s.vsync) else DisplayServer.VSYNC_DISABLED)

func _ensure_buses() -> void:
	for b in BUSES:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")

func _set_bus(bus: String, lin: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	AudioServer.set_bus_mute(i, lin <= 0.001)
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(lin, 0.001)))

# ================================================================== botões
func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.has_meta("no_juice"):
		_hook_button.call_deferred(n)

## Chamado adiado: o botão pode ter sido liberado nesse meio-tempo (telas que se reconstroem no mesmo
## quadro), então o argumento chega sem tipo e é validado antes do cast.
func _hook_button(obj) -> void:
	if not is_instance_valid(obj) or not (obj is BaseButton):
		return
	var b: BaseButton = obj
	if b.has_meta("_juiced") or b.is_queued_for_deletion():
		return
	b.set_meta("_juiced", true)
	b.pivot_offset = b.size * 0.5
	b.resized.connect(func(): b.pivot_offset = b.size * 0.5)
	b.mouse_entered.connect(func():
		if b.disabled:
			return
		_scale(b, 1.035, 0.14)
		var now := Time.get_ticks_msec()
		if now - _last_hover > 45:
			_last_hover = now
			play("hover"))
	b.mouse_exited.connect(func(): _scale(b, 1.0, 0.16))
	b.button_down.connect(func(): _scale(b, 0.95, 0.06))
	b.button_up.connect(func(): _scale(b, 1.035 if b.is_hovered() else 1.0, 0.22, true))
	b.pressed.connect(func(): play(str(b.get_meta("sfx", "click"))))
	b.gui_input.connect(func(e: InputEvent):
		if b.disabled and e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			play("error")
			if b.get_parent() is Container:
				UIFx.pop(b, 0.94, 0.18)
			else:
				UIFx.shake(b, 5.0, 0.25))

func _scale(c: Control, s: float, dur: float, back: bool = false) -> void:
	if not is_instance_valid(c) or not UIFx.motion_on():
		return
	var t := c.create_tween()
	t.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	var tr := t.tween_property(c, "scale", Vector2(s, s), dur)
	if back:
		tr.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		tr.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

# ================================================================== sons
## Toca um som de UI: hover, click, confirm, back, error, whoosh, deal, coin, level, stamp, tab, open.
func play(id: String, pitch: float = 1.0) -> void:
	if not _sounds.has(id) or _players.is_empty():
		return
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _sounds[id]
	p.pitch_scale = pitch * randf_range(0.97, 1.03)
	p.play()

func _build_sounds() -> void:
	_sounds.hover = _tone([[2100.0, 2500.0, 0.028]], 0.10, "sine")
	_sounds.tab = _tone([[1300.0, 1500.0, 0.035]], 0.16, "triangle")
	_sounds.click = _mix(_tone([[560.0, 380.0, 0.06]], 0.30, "triangle"), _noise(0.035, 0.14, 0.0))
	_sounds.confirm = _tone([[660.0, 660.0, 0.07], [990.0, 990.0, 0.12]], 0.24, "triangle")
	_sounds.back = _tone([[720.0, 430.0, 0.10]], 0.22, "triangle")
	_sounds.error = _tone([[150.0, 120.0, 0.16]], 0.20, "square")
	_sounds.whoosh = _noise(0.32, 0.22, 0.85)
	_sounds.deal = _mix(_noise(0.05, 0.16, 0.2), _tone([[1500.0, 1100.0, 0.04]], 0.10, "sine"))
	_sounds.coin = _tone([[1320.0, 1320.0, 0.06], [1760.0, 1760.0, 0.18]], 0.20, "sine")
	_sounds.level = _tone([[523.0, 523.0, 0.08], [659.0, 659.0, 0.08], [784.0, 784.0, 0.08], [1046.0, 1046.0, 0.24]], 0.22, "triangle")
	_sounds.stamp = _mix(_tone([[110.0, 55.0, 0.32]], 0.42, "sine"), _noise(0.12, 0.25, 0.3))
	_sounds.open = _mix(_noise(0.22, 0.12, 0.7), _tone([[440.0, 880.0, 0.18]], 0.10, "sine"))
	# arquivos do pacote Cozy (e 2 do Free Sounds Pack) por cima dos sintetizados
	var cozy := "res://assets/sounds/cozy-ui-sfx-lite-12/ogg/"
	for pair in [["hover", cozy + "hover_soft_tick/sfx_hover_soft_tick_01_tick_soft.ogg"],
			["click", cozy + "clicks_pops/sfx_clicks_pops_01_soft_click.ogg"],
			["tab", cozy + "clicks_pops/sfx_clicks_pops_12_pop_medium.ogg"],
			["confirm", cozy + "confirm_cancel/sfx_confirm_cancel_01_confirm_up_two.ogg"],
			["back", cozy + "confirm_cancel/sfx_confirm_cancel_09_cancel_down_two.ogg"],
			["coin", cozy + "coin_pickup/sfx_coin_pickup_01_coin_soft.ogg"],
			["level", cozy + "levelup_jingles/sfx_levelup_jingles_01_levelup_short.ogg"],
			["open", cozy + "notification_chime/sfx_notification_chime_01_chime_two_note.ogg"],
			["deal", cozy + "bubble_pluck/sfx_bubble_pluck_13_pluck_kalimba.ogg"],
			["whoosh", "res://assets/sounds/Free Sounds Pack/Whoosh 1-1.wav"],
			["stamp", "res://assets/sounds/Free Sounds Pack/Rock Impact 37.wav"]]:
		if ResourceLoader.exists(pair[1]):
			_sounds[pair[0]] = load(pair[1])

## Sequência de notas [freq_ini, freq_fim, duração] com envelope rápido.
func _tone(notes: Array, amp: float, wave: String) -> AudioStreamWAV:
	var data := PackedFloat32Array()
	var phase := 0.0
	for nt in notes:
		var n := int(float(nt[2]) * RATE)
		for i in range(n):
			var k := float(i) / maxf(1.0, n - 1)
			var f: float = lerpf(float(nt[0]), float(nt[1]), k)
			phase += TAU * f / RATE
			var v := 0.0
			match wave:
				"sine":
					v = sin(phase)
				"triangle":
					v = 2.0 * absf(2.0 * (phase / TAU - floor(phase / TAU + 0.5))) - 1.0
				"square":
					v = 1.0 if sin(phase) >= 0.0 else -1.0
					v *= 0.5
			var env := minf(1.0, i / (RATE * 0.004)) * pow(1.0 - k, 1.6)
			data.append(v * env * amp)
	return _wav(data)

## Ruído com envelope; sweep > 0 faz um "whoosh" (filtro passa-baixa que abre e fecha).
func _noise(dur: float, amp: float, sweep: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var data := PackedFloat32Array()
	var lp := 0.0
	for i in range(n):
		var k := float(i) / maxf(1.0, n - 1)
		var cutoff := 0.9 if sweep <= 0.0 else lerpf(0.04, 0.5, sin(k * PI)) * sweep + 0.02
		lp += (randf_range(-1.0, 1.0) - lp) * cutoff
		var env := (sin(k * PI) if sweep > 0.0 else pow(1.0 - k, 3.0))
		data.append(lp * env * amp * (2.0 if sweep > 0.0 else 1.0))
	return _wav(data)

func _mix(a: AudioStreamWAV, b: AudioStreamWAV) -> AudioStreamWAV:
	var da: PackedByteArray = a.data
	var db: PackedByteArray = b.data
	var out := PackedFloat32Array()
	var n := maxi(da.size(), db.size()) / 2
	for i in range(n):
		var va := da.decode_s16(i * 2) / 32767.0 if i * 2 < da.size() else 0.0
		var vb := db.decode_s16(i * 2) / 32767.0 if i * 2 < db.size() else 0.0
		out.append(va + vb)
	return _wav(out)

func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in range(samples.size()):
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w
