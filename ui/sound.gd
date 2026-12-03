extends Node
## Autoload "Sound": áudio do jogo fora da interface (a interface fica no Juice).
##  • efeitos de combate e do hub a partir de assets/sounds (Free Sounds Pack), com limite de
##    repetições por segundo e variação de tom — a horda mata dezenas por segundo e não pode virar ruído;
##  • coleta de XP com tom que sobe em sequência (combo), como nos survivors;
##  • ambiente em loop por bioma (vento, chuva, riacho, pássaros);
##  • trilha adaptativa com o Eternity Pack (DavidKBD, assets/sounds/music, faixas em loop): uma faixa
##    por bioma que começa abafada (filtro passa-baixas) e abre conforme a horda cresce; no chefe,
##    crossfade para a faixa do chefe; menu e hub têm faixas próprias. Sem os arquivos, cai nos
##    tambores sintetizados;
##  • abafamento (duck) para o silêncio dramático antes do chefe.

const FSP := "res://assets/sounds/Free Sounds Pack/"
## id -> [arquivos, volume dB, máximo por segundo, variação de tom]
const SFX := {
	"kill": [["Hit Generic 2-1.wav", "Hit Generic 5-1.wav", "Punch 2-1.wav"], -15.0, 14.0, 0.18],
	"hit_heavy": [["Rock Impact 11.wav", "Rock Impact 37.wav"], -9.0, 5.0, 0.12],
	"explosion": [["Explosion Medium 2-1.wav"], -11.0, 4.0, 0.15],
	"explosion_big": [["Explosion Large 1-1.wav"], -5.0, 2.0, 0.08],
	"fire": [["Fire Whoosh 2-15.wav"], -13.0, 4.0, 0.15],
	"swing": [["Whoosh 4-1.wav"], -12.0, 5.0, 0.15],
	"throw": [["Whoosh 1-1.wav"], -16.0, 6.0, 0.2],
	"stab": [["Stab 4-1.wav"], -14.0, 6.0, 0.15],
	"quake": [["Rock Large Debris 1-3.wav"], -9.0, 2.5, 0.1],
	"player_hurt": [["Shield Metal Impact 1-3.wav", "Shield Wood Impact 2-1.wav"], -8.0, 4.0, 0.1],
	"dodge": [["Whoosh 1-1.wav"], -8.0, 4.0, 0.08],
	"xp": [["Special Collectible 9-1.wav"], -17.0, 18.0, 0.0],
	"coin": [["Coins 2-1.wav"], -11.0, 6.0, 0.1],
	"rare_drop": [["Special Collectible 26-1.wav"], -6.0, 3.0, 0.0],
	"item": [["Bag Handle 1-5.wav"], -12.0, 5.0, 0.1],
	"evolution": [["Magical Interface 8-1.wav"], -3.0, 1.0, 0.0],
	"altar": [["Magical Interface 5-1.wav"], -5.0, 1.0, 0.0],
	"boss": [["Creature 1-21.wav"], -2.0, 1.0, 0.0],
	"event": [["Zombie 1 - Short 1-01.wav"], -7.0, 1.0, 0.1],
	"splash": [["Water Splash 5-2.wav"], -12.0, 3.0, 0.15],
	"forge": [["Blacksmithing 1-1.wav"], -6.0, 3.0, 0.08],
	"sell": [["Cash Register 1-2.wav", "Coin Bag 3-1.wav"], -8.0, 3.0, 0.05],
	"equip": [["Draw Weapon Metal 1-1.wav", "Bag Handle 1-5.wav"], -8.0, 4.0, 0.08],
	"page": [["Book Page 1-2.wav"], -9.0, 4.0, 0.1],
	"portal": [["Door Open 4-1.wav"], -6.0, 1.0, 0.0],
}
## bioma -> camadas de ambiente [arquivo, volume dB, tom]
const AMBIENCE := {
	"ruinas": [["Ambient Wind Loop 1.wav", -20.0, 1.0], ["Ambient Birds Loop 04.wav", -24.0, 1.0]],
	"pantano": [["Ambient Rain Moderate Loop 1.wav", -19.0, 1.0], ["Ambient Water Stream Calm 3.wav", -23.0, 1.0]],
	"catacumbas": [["Ambient Water Stream Calm 3.wav", -26.0, 0.8], ["Ambient Wind Loop 1.wav", -24.0, 0.7]],
	"deserto": [["Ambient Wind Loop 1.wav", -15.0, 1.15]],
	"abismo": [["Ambient Wind Loop 1.wav", -18.0, 0.62], ["Fire Burning Loop 2.wav", -28.0, 0.7]],
	"menu": [["Ambient Wind Loop 1.wav", -22.0, 0.9], ["Fire Burning Loop 2.wav", -26.0, 1.0]],
}
const POOL := 24
const MUSIC_DIR := "res://assets/sounds/music/"
const MUSIC := {
	"menu": "DavidKBD - Eternity Pack - 01 - The desolation of a civilization - loop.ogg",
	"hub": "DavidKBD - Eternity Pack - 08 - While We Sleep - loop.ogg",
	"ruinas": "DavidKBD - Eternity Pack - 03 - I Can See You - loop.ogg",
	"pantano": "DavidKBD - Eternity Pack - 04 - Eating offal - loop.ogg",
	"catacumbas": "DavidKBD - Eternity Pack - 07 - Suffocation - loop.ogg",
	"deserto": "DavidKBD - Eternity Pack - 02 - Agony Space-deep - loop.ogg",
	"abismo": "DavidKBD - Eternity Pack - 05 - Evil soul inside - loop.ogg",
	"boss": "DavidKBD - Eternity Pack - 06 - God of darkness - loop.ogg",
}
const MUSIC_DB := -7.0          ## volume base das faixas (abaixo dos efeitos)

var _streams := {}             ## arquivo -> AudioStream (carregado sob demanda)
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _last := {}                ## id -> ms do último toque
var _xp_combo := 0
var _xp_last := 0
var _amb: Array = []           ## [{player, target_db}]
var _drums: AudioStreamPlayer
var _drums_boss: AudioStreamPlayer
var intensity := 0.0           ## 0–1: densidade da horda (vem da run)
var boss_on := false
var _duck := 0.0               ## dB extras para baixo (decai)
var combat_muted := false      ## demo do menu: só ambiente
var _mus: Array[AudioStreamPlayer] = []   ## dois players para crossfade
var _mus_cur := 0
var _mus_key := ""
var _mus_run_key := ""         ## faixa do bioma da run (volta depois do chefe)
var _in_run := false
var _lowpass: AudioEffectLowPassFilter

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	_drums = _music_player(_drum_loop(false))
	_drums_boss = _music_player(_drum_loop(true))
	for i in 2:
		var mp := AudioStreamPlayer.new()
		mp.bus = "Music"
		mp.volume_db = -60.0
		add_child(mp)
		_mus.append(mp)
	# filtro da trilha adaptativa (só no barramento de música; o ambiente vai no de efeitos)
	var bi := AudioServer.get_bus_index("Music")
	if bi >= 0:
		_lowpass = AudioEffectLowPassFilter.new()
		_lowpass.cutoff_hz = 20000.0
		AudioServer.add_bus_effect(bi, _lowpass)

func _stream(file: String) -> AudioStream:
	if _streams.has(file):
		return _streams[file]
	var path := FSP + file
	var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
	_streams[file] = s
	return s

# ------------------------------------------------------------------ efeitos
## Toca um efeito (ids em SFX). Respeita o limite por segundo do id; devolve se tocou.
func sfx(id: String, pitch: float = 1.0, vol_db: float = 0.0) -> bool:
	if not SFX.has(id) or DisplayServer.get_name() == "headless":
		return false
	if combat_muted and id != "page" and id != "forge" and id != "sell" and id != "equip":
		return false
	var def: Array = SFX[id]
	var now := Time.get_ticks_msec()
	var gap := 1000.0 / maxf(float(def[2]), 0.1)
	if now - int(_last.get(id, -100000)) < gap:
		return false
	_last[id] = now
	var files: Array = def[0]
	var st := _stream(files[randi() % files.size()])
	if st == null:
		return false
	var p: AudioStreamPlayer = _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = st
	p.volume_db = float(def[1]) + vol_db
	p.pitch_scale = pitch * (1.0 + randf_range(-float(def[3]), float(def[3])) * 0.5)
	p.play()
	return true

## Gema de XP coletada: o tom sobe enquanto as coletas vêm em sequência (até ~1 oitava).
func pickup_xp() -> void:
	var now := Time.get_ticks_msec()
	_xp_combo = _xp_combo + 1 if now - _xp_last < 700 else 0
	_xp_last = now
	sfx("xp", 1.0 + minf(_xp_combo, 24) * 0.035)

## Silêncio dramático: abaixa ambiente e tambores por um instante (chefe, evolução).
func duck(db: float = 14.0) -> void:
	_duck = maxf(_duck, db)

# ------------------------------------------------------------------ ambiente e trilha
func set_ambience(key: String) -> void:
	stop_ambience()
	for layer in AMBIENCE.get(key, []):
		var st := _stream(layer[0])
		if st == null:
			continue
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		p.stream = st
		p.pitch_scale = float(layer[2])
		p.volume_db = -60.0
		add_child(p)
		p.finished.connect(p.play)          # loop sem depender do import
		p.play(randf() * maxf(st.get_length() - 1.0, 0.0))
		_amb.append({"p": p, "db": float(layer[1])})

func stop_ambience() -> void:
	for a in _amb:
		var p: AudioStreamPlayer = a.p
		if is_instance_valid(p):
			var tw := create_tween()
			tw.tween_property(p, "volume_db", -60.0, 0.6)
			tw.tween_callback(p.queue_free)
	_amb.clear()

## Toca uma faixa (chave de MUSIC) com crossfade. Repetir a mesma chave não reinicia.
func play_music(key: String, fade: float = 1.6) -> bool:
	if key == _mus_key:
		return true
	var file: String = MUSIC.get(key, "")
	var path := MUSIC_DIR + file
	if file == "" or not ResourceLoader.exists(path):
		return false
	var st: AudioStream = load(path)
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	var old: AudioStreamPlayer = _mus[_mus_cur]
	_mus_cur = 1 - _mus_cur
	var nw: AudioStreamPlayer = _mus[_mus_cur]
	nw.stream = st
	nw.volume_db = -50.0
	nw.play()
	_mus_key = key
	var tw := create_tween().set_parallel()
	tw.tween_property(nw, "volume_db", MUSIC_DB, fade).set_trans(Tween.TRANS_SINE)
	tw.tween_property(old, "volume_db", -60.0, fade).set_trans(Tween.TRANS_SINE)
	tw.chain().tween_callback(func():
		if _mus[_mus_cur] != old:
			old.stop())
	return true

func stop_music(fade: float = 1.2) -> void:
	_mus_key = ""
	for mp in _mus:
		var tw := create_tween()
		tw.tween_property(mp, "volume_db", -60.0, fade)
		tw.tween_callback(mp.stop)

## Trilha da run: faixa do bioma (abafada no começo, abre com a horda); sem arquivo, tambores.
func start_run_music(biome: String = "ruinas") -> void:
	intensity = 0.0
	boss_on = false
	_in_run = true
	_mus_run_key = biome
	if play_music(biome, 2.0):
		return
	for d in [_drums, _drums_boss]:
		d.volume_db = -60.0
		if not d.playing:
			d.play()

func stop_run_music() -> void:
	intensity = 0.0
	boss_on = false
	_in_run = false
	if _lowpass != null:
		_lowpass.cutoff_hz = 20000.0
	for d in [_drums, _drums_boss]:
		if d.playing:
			var tw := create_tween()
			tw.tween_property(d, "volume_db", -60.0, 1.2)
			tw.tween_callback(d.stop)

## Chefe: crossfade para a faixa do chefe; ao morrer ele, volta a faixa do bioma.
func set_boss(on: bool) -> void:
	boss_on = on
	if not _in_run:
		return
	play_music("boss" if on else _mus_run_key, 1.2 if on else 3.0)

func _process(delta: float) -> void:
	_duck = maxf(0.0, _duck - delta * 6.0)
	var k := clampf(delta * 1.5, 0.0, 1.0)
	# trilha adaptativa: o filtro abre com a horda (chefe e fora da run: aberto)
	if _lowpass != null:
		var want := 20000.0
		if _in_run and not boss_on:
			want = lerpf(900.0, 20000.0, pow(clampf(intensity / 0.75, 0.0, 1.0), 1.6))
		if _duck > 0.5:
			want = minf(want, 500.0)
		_lowpass.cutoff_hz = lerpf(_lowpass.cutoff_hz, want, clampf(delta * 2.0, 0.0, 1.0))
	for a in _amb:
		var p: AudioStreamPlayer = a.p
		if is_instance_valid(p):
			p.volume_db = lerpf(p.volume_db, float(a.db) - _duck, k)
	if _drums.playing:
		# batida baixa desde o começo, cheia com a horda densa; no chefe, o padrão urgente assume
		var base := -60.0 if combat_muted else lerpf(-30.0, -11.0, clampf(intensity, 0.0, 1.0))
		_drums.volume_db = lerpf(_drums.volume_db, (base if not boss_on else -40.0) - _duck, k)
		_drums_boss.volume_db = lerpf(_drums_boss.volume_db, (-9.0 if boss_on and not combat_muted else -60.0) - _duck, k)

func _music_player(st: AudioStream) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Music"
	p.stream = st
	p.volume_db = -60.0
	add_child(p)
	return p

## Loop de tambores sintetizado: 4 compassos 4/4. Normal: 92 BPM, bumbo grave + tom e chocalho;
## chefe: 124 BPM, mais tons e um bordão grave por baixo.
func _drum_loop(boss: bool) -> AudioStreamWAV:
	var rate := 22050
	var bpm := 124.0 if boss else 92.0
	var step := 60.0 / bpm / 4.0               # semicolcheia
	var steps := 64
	var n := int(step * steps * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	# padrões (1 = toca) por semicolcheia num compasso de 16
	var kick := [1,0,0,0, 0,0,1,0, 1,0,0,0, 0,0,0,0] if not boss else [1,0,0,1, 0,0,1,0, 1,0,1,0, 0,0,1,0]
	var tom := [0,0,0,0, 1,0,0,0, 0,0,0,0, 1,0,0,1] if not boss else [0,0,1,0, 1,0,0,1, 0,0,1,0, 1,1,0,1]
	var shk := [0,0,1,0, 0,0,1,0, 0,0,1,0, 0,0,1,0] if not boss else [0,1,1,1, 0,1,1,1, 0,1,1,1, 0,1,1,1]
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 if boss else 41
	for i in steps:
		var t0 := int(i * step * rate)
		var j := i % 16
		var bar := i / 16
		if kick[j] == 1:
			_hit(buf, t0, rate, 58.0, 38.0, 0.45, 0.9, 0.0, rng)
		if tom[j] == 1:
			var f := 110.0 if (bar % 2 == 0) else 98.0
			_hit(buf, t0, rate, f, f * 0.7, 0.28, 0.55, 0.08, rng)
		if shk[j] == 1:
			_hit(buf, t0, rate, 0.0, 0.0, 0.05, 0.10, 1.0, rng)
	if boss:
		# bordão grave contínuo (quinta abaixo), entra e sai a cada compasso
		for s in n:
			var tt := float(s) / rate
			var env := 0.5 + 0.5 * sin(tt / (step * 16.0) * TAU)
			buf[s] += sin(TAU * 41.2 * tt) * 0.12 * env + sin(TAU * 61.7 * tt) * 0.05 * env
	# normaliza e grava
	var peak := 0.001
	for s in n:
		peak = maxf(peak, absf(buf[s]))
	var data := PackedByteArray()
	data.resize(n * 2)
	for s in n:
		data.encode_s16(s * 2, int(clampf(buf[s] / peak * 0.85, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w

## Batida: seno com queda de tom (corpo) + ruído (ataque). noise_mix 1 = só ruído (chocalho).
func _hit(buf: PackedFloat32Array, start: int, rate: int, f0: float, f1: float, dur: float, amp: float, noise_mix: float, rng: RandomNumberGenerator) -> void:
	var len := int(dur * rate)
	var ph := 0.0
	for i in len:
		var s := start + i
		if s >= buf.size():
			break
		var t := float(i) / len
		var env := exp(-t * 6.0) * (1.0 - exp(-float(i) / (rate * 0.002)))
		var f := lerpf(f0, f1, 1.0 - exp(-t * 5.0))
		ph += TAU * f / rate
		var body := sin(ph)
		var noise := rng.randf_range(-1.0, 1.0) * exp(-t * (14.0 if noise_mix < 0.9 else 30.0))
		buf[s] += (body * (1.0 - noise_mix) + noise * maxf(noise_mix, 0.12)) * env * amp
