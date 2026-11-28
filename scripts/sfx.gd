class_name Sfx
extends Node
## Oyun sesleri.
## Çoğu ses res://audio/ içindeki gerçek kayıtlardır (Freesound, CC0 — bkz. audio/KAYNAKLAR.md).
## Kaydı olmayan ya da yüklenemeyen sesler açılışta kodla sentezlenir (yedek);
## sentez oyunu dondurmamak için karelere yayılır. Henüz hazır olmayan bir ses
## istenirse hazır olur olmaz (1,5 sn içinde) çalınır.
##
## Kullanım: sfx.play("kick"), sfx.play("cheer", -3.0), sfx.set_enabled(false)
## Ses adları: kick, net, post, glove, catch, thud, whistle_start, whistle_end,
##             cheer ("GOL!" bağırışı), groan, ambience (döngü)

## Gerçek kayıtlar. Birden çok dosya verilen seste her seferinde biri rastgele
## seçilir (aynısı art arda çalmaz).
const RECORDINGS := {
	"kick": ["res://audio/kick.wav"],
	"catch": ["res://audio/catch.wav"],
	"net": ["res://audio/net.wav"],
	"post": ["res://audio/post.wav"],
	"whistle_start": ["res://audio/whistle_start.wav"],
	"whistle_end": ["res://audio/whistle_end.wav"],
	"cheer": ["res://audio/goal_shout.wav", "res://audio/goal_shout_2.wav"],
	# Kaçan şut / kurtarış: gerçek maçta tribünün tehlikeli pozisyona "ooooh" tepkisi
	"groan": ["res://audio/miss_reaction.wav", "res://audio/miss_reaction_2.wav", "res://audio/miss_reaction_3.wav"],
	"ambience": ["res://audio/ambience.wav"],
}

signal enabled_changed(on: bool)

const RATE := 22050          # efektler ve düdük
const CROWD_RATE := 16000    # seyirci sesleri: insan sesi bandı yeter, üretim daha hızlı
const SINE_SIZE := 4096
const SETTINGS_PATH := "user://settings.cfg"
const PENDING_MS := 1500
const SLICE_USEC := 8000     # ses üretimine her karede ayrılan en fazla süre

## Tüm seslerin açık/kapalı olması (ekrandaki hoparlör düğmesi bunu değiştirir).
@export var enabled := true
## Oyuncunun ses tercihi cihazda saklansın mı?
@export var remember_choice := true
@export_group("Ses düzeyleri")
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var master_db := 0.0
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var effects_db := -3.0
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var crowd_db := -4.0
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var ambience_db := -12.0
## Ana çıkışta sınırlayıcı: aynı anda çalan seslerin toplamı taşıp cızırtı yapmasın.
@export var use_limiter := true
## Oyuncu nişan alırken tribün uğultusunun ne kadar yükseleceği (gerilim).
@export_range(0.0, 15.0, 0.5, "suffix:dB") var tension_boost_db := 5.0

var crowd_ready := false
## Son çalınan seslerin adları (hata ayıklama ve testler için).
var history: Array[String] = []

var _players := {}
var _groups := {}
var _pending := {}
var _rng := RandomNumberGenerator.new()
var _sine := PackedFloat32Array()
var _tension := 0.0
var _tension_target := 0.0
var _ambience_fade := 1.0
var _slice_start := 0


## Formant (ses yolu rezonansı) için iki kutuplu rezonatör; frekansı anlık değiştirilebilir.
class Reso:
	var y1 := 0.0
	var y2 := 0.0
	var a1 := 0.0
	var a2 := 0.0
	var g := 0.0

	func tune(freq: float, bandwidth: float, rate: float) -> void:
		var r := exp(-PI * bandwidth / rate)
		a1 = -2.0 * r * cos(TAU * freq / rate)
		a2 = r * r
		g = 1.0 - r

	func run(x: float) -> float:
		var y := g * x - a1 * y1 - a2 * y2
		y2 = y1
		y1 = y
		return y


func _ready() -> void:
	_rng.seed = 20261124  # sesler her açılışta aynı çıksın
	_sine.resize(SINE_SIZE)
	for i in SINE_SIZE:
		_sine[i] = sin(TAU * i / SINE_SIZE)
	_load_choice()
	_apply_mute()
	_setup_limiter()
	_add("kick", _recording("kick", _gen_kick), "fx", 3)
	_add("glove", _gen_glove(), "fx", 2)
	_add("catch", _recording("catch", _gen_catch), "fx", 2)
	_add("thud", _gen_thud(), "fx", 2)
	_add("net", _recording("net", _gen_net), "fx", 2)
	_add("post", _recording("post", _gen_post), "fx", 2)
	for sound: String in ["whistle_start", "whistle_end", "cheer", "groan", "ambience"]:
		var rec := _load_recording(sound)
		if rec != null:
			_add(sound, rec, _group_of(sound), 2 if sound == "cheer" or sound == "groan" else 1)
	if _players.has("ambience"):
		_ambience_fade = 0.0
		play("ambience", 0.0, 1.0, 0.0)
	_build_rest()


## Gerçek kaydı yükler; yoksa verilen sentez fonksiyonunun sesini döndürür.
func _recording(sound: String, fallback: Callable) -> AudioStream:
	var rec := _load_recording(sound)
	return rec if rec != null else fallback.call()


func _load_recording(sound: String) -> AudioStream:
	if not RECORDINGS.has(sound):
		return null
	var streams: Array[AudioStream] = []
	for path: String in RECORDINGS[sound]:
		if ResourceLoader.exists(path):
			var s := load(path) as AudioStream
			if s != null:
				streams.append(s)
	if streams.is_empty():
		return null
	# Ambiyans döngüsü audio/ambience.wav.import içinde açık (loop_mode=Forward);
	# dosya OGG'ye çevrilirse burada da açılır.
	if sound == "ambience" and streams[0] is AudioStreamOggVorbis:
		(streams[0] as AudioStreamOggVorbis).loop = true
	if streams.size() == 1:
		return streams[0]
	var r := AudioStreamRandomizer.new()
	r.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	r.random_pitch = 1.0
	r.random_volume_offset_db = 0.0
	for s in streams:
		r.add_stream(-1, s)
	return r


func _group_of(sound: String) -> String:
	match sound:
		"cheer", "groan": return "crowd"
		"ambience": return "ambience"
		_: return "fx"


func _setup_limiter() -> void:
	if not use_limiter:
		return
	var bus := AudioServer.get_bus_index("Master")
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) is AudioEffectHardLimiter:
			return
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.0
	AudioServer.add_bus_effect(bus, limiter)


func _process(delta: float) -> void:
	_tension = move_toward(_tension, _tension_target, delta * (1.2 if _tension_target > _tension else 0.6))
	var amb: AudioStreamPlayer = _players.get("ambience")
	if amb != null:
		_ambience_fade = minf(1.0, _ambience_fade + delta / 2.5)  # tribün yavaşça açılır
		amb.volume_db = master_db + ambience_db + _tension * tension_boost_db + linear_to_db(maxf(0.01, _ambience_fade))


# ================================================================== Çalma

func play(sound: String, volume_db := 0.0, pitch := 1.0, jitter := 0.04) -> void:
	var p: AudioStreamPlayer = _players.get(sound)
	if p == null:
		_pending[sound] = [Time.get_ticks_msec(), volume_db, pitch, jitter]
		return
	p.volume_db = master_db + _group_db(_groups[sound]) + volume_db
	p.pitch_scale = maxf(0.1, pitch * (1.0 + _rng.randf_range(-jitter, jitter)))
	p.play()
	history.append(sound)
	if history.size() > 64:
		history.remove_at(0)


## Oyuncu nişan alırken true: tribün uğultusu yavaşça yükselir, şuttan sonra iner.
func set_tension(on: bool) -> void:
	_tension_target = 1.0 if on else 0.0


func set_enabled(on: bool) -> void:
	enabled = on
	_apply_mute()
	_save_choice()
	enabled_changed.emit(on)


func _apply_mute() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), not enabled)


func _group_db(group: String) -> float:
	match group:
		"crowd": return crowd_db
		"ambience": return ambience_db
		_: return effects_db


func _add(sound: String, stream: AudioStream, group: String, polyphony: int) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.max_polyphony = polyphony
	add_child(p)
	_players[sound] = p
	_groups[sound] = group
	if _pending.has(sound):
		var req: Array = _pending[sound]
		_pending.erase(sound)
		if Time.get_ticks_msec() - int(req[0]) <= PENDING_MS:
			play(sound, req[1], req[2], req[3])


func _load_choice() -> void:
	if not remember_choice:
		return
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		enabled = bool(cfg.get_value("audio", "enabled", enabled))


func _save_choice() -> void:
	if not remember_choice:
		return
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)  # varsa diğer ayarları koru
	cfg.set_value("audio", "enabled", enabled)
	cfg.save(SETTINGS_PATH)


## Düdük ve seyirci sesleri: en çok gerekenden başlayarak, her karede kısa
## bir süre bütçesiyle üretilir (oyun akıcı kalır, üretim de gereksiz beklemez).
## Yalnızca kaydı bulunmayanlar sentezlenir.
func _build_rest() -> void:
	_slice_start = Time.get_ticks_usec()
	if not _players.has("whistle_start"):
		_add("whistle_start", await _gen_whistle([[0.38, 0.0]]), "fx", 1)
	if not _players.has("groan"):
		_add("groan", await _gen_groan(), "crowd", 2)
	if not _players.has("cheer"):
		_add("cheer", await _gen_goal_shout(), "crowd", 2)
	if not _players.has("whistle_end"):
		_add("whistle_end", await _gen_whistle([[0.24, 0.12], [0.24, 0.12], [0.95, 0.0]]), "fx", 1)
	if not _players.has("ambience"):
		_add("ambience", await _gen_ambience(), "ambience", 1)
		_ambience_fade = 0.0
		play("ambience", 0.0, 1.0, 0.0)
	crowd_ready = true


## Bu karedeki süre bütçesi dolduysa true (her 128 örnekte bir saate bakar).
## i, n: eski çağrılarla uyum için; artık yalnızca süre önemli.
func _yield_every(i: int, _n: int) -> bool:
	if i % 128 != 0 or not is_inside_tree():
		return false
	return Time.get_ticks_usec() - _slice_start > SLICE_USEC


func _next_slice() -> void:
	await get_tree().process_frame
	_slice_start = Time.get_ticks_usec()


# ================================================================== Sentez yardımcıları

## Faz "tur" cinsinden (1.0 = bir tam dalga). Tablodan hızlı sinüs.
func _s(phase: float) -> float:
	return _sine[int(fposmod(phase, 1.0) * SINE_SIZE) & (SINE_SIZE - 1)]


func _noise() -> float:
	return _rng.randf_range(-1.0, 1.0)


## Kenar yumuşatmalı (PolyBLEP) testere dalgası: ses tellerinin titreşimine benzer.
func _saw(ph: float, dt: float) -> float:
	var v := 2.0 * ph - 1.0
	if ph < dt:
		var x := ph / dt
		v -= x + x - x * x - 1.0
	elif ph > 1.0 - dt:
		var x := (ph - 1.0) / dt
		v -= x * x + x + x + 1.0
	return v


func _buffer(seconds: float, rate := RATE) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(rate * seconds))
	return out


## Tepe değerini 0.9'a getirip 16 bit WAV yapar.
func _wav(data: PackedFloat32Array, loop := false, rate := RATE) -> AudioStreamWAV:
	var peak := 0.0001
	for v in data:
		peak = maxf(peak, absf(v))
	var k := 0.9 / peak
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i] * k, -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.stereo = false
	s.data = bytes
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = data.size()
	return s


## _wav'ın uzun sesler için karelere yayılan hâli.
func _wav_async(data: PackedFloat32Array, loop := false, rate := RATE) -> AudioStreamWAV:
	var peak := 0.0001
	for i in data.size():
		peak = maxf(peak, absf(data[i]))
		if _yield_every(i, 10000):
			await _next_slice()
	var k := 0.9 / peak
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i] * k, -1.0, 1.0) * 32767.0))
		if _yield_every(i, 6000):
			await _next_slice()
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = rate
	s.stereo = false
	s.data = bytes
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = data.size()
	return s


## Stadyum yankısı (Schroeder: 4 tarak + 2 tüm geçiren). decay = sönme süresi (sn).
func _reverb(data: PackedFloat32Array, rate: float, decay: float, mix: float) -> PackedFloat32Array:
	var wet := PackedFloat32Array()
	wet.resize(data.size())
	for c: float in [0.0297, 0.0371, 0.0411, 0.0437]:
		var d := int(c * rate)
		var g := pow(10.0, -3.0 * c / decay)
		var buf := PackedFloat32Array()
		buf.resize(d)
		var idx := 0
		var damp := 0.0
		for i in data.size():
			var y := buf[idx]
			damp = y * 0.6 + damp * 0.4  # yüksek frekanslar daha çabuk söner
			buf[idx] = data[i] + damp * g
			idx = (idx + 1) % d
			wet[i] += y * 0.25
			if _yield_every(i, 2500):
				await _next_slice()
	for a: float in [0.005, 0.0017]:
		var d := int(a * rate)
		var buf := PackedFloat32Array()
		buf.resize(d)
		var idx := 0
		for i in wet.size():
			var x := wet[i]
			var b := buf[idx]
			var y := -0.7 * x + b
			buf[idx] = x + 0.7 * y
			idx = (idx + 1) % d
			wet[i] = y
			if _yield_every(i, 4000):
				await _next_slice()
	var out := PackedFloat32Array()
	out.resize(data.size())
	for i in data.size():
		out[i] = data[i] * (1.0 - mix) + wet[i] * mix
		if _yield_every(i, 6000):
			await _next_slice()
	return out


## Yavaşça rastgele dolaşan değer (kalabalık dalgalanması için): [şimdiki, hedef, ilerleme, süre]
func _wander_new(period: float) -> Array:
	return [_rng.randf(), _rng.randf(), 0.0, period]


func _wander(w: Array, dt: float) -> float:
	w[2] += dt / float(w[3])
	if w[2] >= 1.0:
		w[2] -= 1.0
		w[0] = w[1]
		w[1] = _rng.randf()
	return lerpf(w[0], w[1], smoothstep(0.0, 1.0, w[2]))


# ================================================================== Kısa efektler

## Topa vuruş: tok bir gövde sesi + deri şaklaması.
func _gen_kick() -> AudioStreamWAV:
	var out := _buffer(0.2)
	var ph := 0.0
	var lp := 0.0
	for i in out.size():
		var t := float(i) / RATE
		ph += (55.0 + 120.0 * exp(-t * 35.0)) / RATE
		lp += (_noise() - lp) * 0.25
		out[i] = _s(ph) * exp(-t * 20.0) + _noise() * exp(-t * 500.0) * 0.5 + lp * exp(-t * 70.0) * 0.6
	return _wav(out)


## Fileye giren top: kısa, yumuşak ve kısık bir hışırtı (gol bağırışını örtmesin).
func _gen_net() -> AudioStreamWAV:
	var out := _buffer(0.32)
	var lp1 := 0.0
	var lp2 := 0.0
	for i in out.size():
		var t := float(i) / RATE
		lp1 += (_noise() - lp1) * 0.18
		lp2 += (lp1 - lp2) * 0.03
		var env := (1.0 - exp(-t * 90.0)) * exp(-t * 12.0)
		out[i] = (lp1 - lp2) * env * (1.0 + 0.2 * _s(18.0 * t))
	return _wav(out)


## Direk: önce topun tok çarpması, ardından alüminyum direğin alçak "klonk" çınlaması.
func _gen_post() -> AudioStreamWAV:
	var out := _buffer(0.85)
	# [frekans, genlik, sönme] — alçak kısmi ton baskın, tizler çabuk söner
	var partials := [[188.0, 1.0, 6.5], [191.5, 0.5, 6.5], [512.0, 0.65, 10.0], [1004.0, 0.4, 15.0], [1630.0, 0.22, 22.0], [2410.0, 0.12, 30.0]]
	var ph := 0.0
	var lp := 0.0
	for i in out.size():
		var t := float(i) / RATE
		# Top: deri gövdenin "tok" sesi
		ph += (70.0 + 50.0 * exp(-t * 45.0)) / RATE
		lp += (_noise() - lp) * 0.3
		var ball := _s(ph) * exp(-t * 26.0) * 1.1 + lp * exp(-t * 55.0) * 0.9
		# Direk: metal boru çınlaması, çarpmadan 3 ms sonra başlar
		var metal := 0.0
		if t > 0.003:
			var tm := t - 0.003
			for p: Array in partials:
				metal += _s(float(p[0]) * tm) * float(p[1]) * exp(-tm * float(p[2]))
			metal += _noise() * exp(-tm * 400.0) * 0.5
		out[i] = ball + metal * 0.6
	return _wav(out)


## Eldivenle çelme: sert "pat".
func _gen_glove() -> AudioStreamWAV:
	var out := _buffer(0.18)
	var ph := 0.0
	var lp := 0.0
	for i in out.size():
		var t := float(i) / RATE
		ph += (80.0 + 60.0 * exp(-t * 40.0)) / RATE
		lp += (_noise() - lp) * 0.4
		out[i] = _s(ph) * exp(-t * 28.0) * 0.8 + lp * exp(-t * 50.0) + _noise() * exp(-t * 600.0) * 0.4
	return _wav(out)


## Topu tutma: daha boğuk ve yumuşak "pof".
func _gen_catch() -> AudioStreamWAV:
	var out := _buffer(0.2)
	var ph := 0.0
	var lp := 0.0
	for i in out.size():
		var t := float(i) / RATE
		ph += (70.0 + 30.0 * exp(-t * 30.0)) / RATE
		lp += (_noise() - lp) * 0.12
		out[i] = _s(ph) * exp(-t * 25.0) + lp * exp(-t * 35.0) * 0.7
	return _wav(out)


## Kalecinin yere düşmesi: alçak, kısa gümleme.
func _gen_thud() -> AudioStreamWAV:
	var out := _buffer(0.25)
	var lp := 0.0
	for i in out.size():
		var t := float(i) / RATE
		lp += (_noise() - lp) * 0.08
		out[i] = lp * exp(-t * 18.0) * 1.4 + _s(55.0 * t) * exp(-t * 16.0) * 0.6
	return _wav(out)


# ================================================================== Hakem düdüğü

## Bilyeli hakem düdüğü. Bilye haznede dönerken tonu hızla titretir (~30 Hz),
## üflemenin başında ton yükselir, nefes hışırtısı tonun etrafında duyulur,
## sonunda stadyum yankısı kalır. blasts: [[süre, sonraki boşluk], ...]
func _gen_whistle(blasts: Array) -> AudioStreamWAV:
	var total := 0.9  # yankı kuyruğu
	for b: Array in blasts:
		total += float(b[0]) + float(b[1])
	var out := _buffer(total)
	var i := 0
	for b: Array in blasts:
		var dur: float = b[0]
		var n := int(RATE * dur)
		var ph := 0.0
		var pea := 0.0
		var pea_rate := 31.0
		var breath := Reso.new()
		var hiss := 0.0
		var base := 3120.0 * _rng.randf_range(0.99, 1.01)
		for k in n:
			var t := float(k) / RATE
			# Bilye: hızı biraz düzensiz titreşim
			pea_rate = clampf(pea_rate + _noise() * 0.8, 24.0, 38.0)
			pea += pea_rate / RATE
			var roll := _s(pea)
			var attack := smoothstep(0.0, 0.035, t)
			var release := 1.0 - smoothstep(dur - 0.06, dur, t)
			var f := base * (0.82 + 0.18 * attack) * (1.0 - 0.03 * (1.0 - release)) * (1.0 + 0.045 * roll)
			ph += f / RATE
			var tone := _s(ph) + 0.22 * _s(2.0 * ph) + 0.06 * _s(3.0 * ph)
			if k % 16 == 0:
				breath.tune(f, 420.0, RATE)
			var air := breath.run(_noise()) * 9.0
			hiss += (_noise() - hiss) * 0.5
			var amp := attack * release * (0.78 + 0.22 * roll)
			var chiff := _noise() * exp(-t * 90.0) * 0.25  # üflemenin ilk "fıs"ı
			if i < out.size():
				out[i] = (tone * 0.75 + air * 0.35 + hiss * 0.04) * amp + chiff
			i += 1
			if _yield_every(k, 2500):
				await _next_slice()
		i += int(RATE * float(b[1]))
	return await _wav_async(await _reverb(out, RATE, 0.9, 0.22))


# ================================================================== Seyirci

## Ünlü sesin formantları (F1, F2, F3), bağırırken biraz açılmış hâlleri.
const VOWELS := {
	"a": [760.0, 1250.0, 2550.0],
	"e": [560.0, 1800.0, 2550.0],
	"i": [320.0, 2250.0, 2950.0],
	"o": [600.0, 950.0, 2450.0],
	"u": [340.0, 820.0, 2300.0],
}


## Kalabalık konuşur/bağırır gibi sesler: farklı ses yolu boyundaki gruplar ×
## her grupta birkaç kişi; testere dalgası ses telleri, rezonatörler ağız.
## path: [[zaman, F1, F2, F3], ...] boyunca ünlü değişir ("g-ooo-l" gibi).
## pitch_curve: "shout" (coşarak yükselir) ya da "groan" (hayal kırıklığıyla iner)
func _crowd_voices(out: PackedFloat32Array, path: Array, voices_per_group: int,
		f0_low: float, f0_high: float, end_low: float, end_high: float,
		onset_spread: float, pitch_curve: String, gain: float) -> void:
	var rate := float(CROWD_RATE)
	for scale: float in [0.88, 1.0, 1.1, 1.2]:
		var res := [Reso.new(), Reso.new(), Reso.new()]
		var voices := []
		for k in voices_per_group:
			# [faz, temel frekans, başlangıç, bitiş, vibrato fazı, genlik]
			var f0 := _rng.randf_range(f0_low, f0_high) * (1.15 if scale > 1.15 else 1.0)
			voices.append([_rng.randf(), f0, _rng.randf_range(0.0, onset_spread),
				_rng.randf_range(end_low, end_high), _rng.randf(), _rng.randf_range(0.6, 1.0)])
		for i in out.size():
			var t := float(i) / rate
			if i % 32 == 0:
				var f := _vowel_at(path, t)
				res[0].tune(f[0] * scale, 130.0, rate)
				res[1].tune(f[1] * scale, 160.0, rate)
				res[2].tune(f[2] * scale, 220.0, rate)
			var x := 0.0
			for v: Array in voices:
				var rel := t - float(v[2])
				var end: float = v[3]
				if rel < 0.0 or t > end + 0.25:
					continue
				var bend: float
				if pitch_curve == "shout":
					bend = (1.0 + 0.3 * smoothstep(0.0, 0.35, rel)) * (1.0 - 0.12 * smoothstep(end - 0.4, end + 0.2, t))
				else:
					bend = 1.05 - 0.3 * smoothstep(0.0, end, t)
				var f0: float = float(v[1]) * bend * (1.0 + 0.018 * _s(5.3 * t + float(v[4])))
				var dt := f0 / rate
				v[0] = fposmod(float(v[0]) + dt, 1.0)
				var env := smoothstep(0.0, 0.07, rel) * (1.0 - smoothstep(end, end + 0.25, t))
				x += _saw(v[0], dt) * env * float(v[5])
			out[i] += (res[0].run(x) + res[1].run(x) * 0.7 + res[2].run(x) * 0.3) * gain
			if _yield_every(i, 500):
				await _next_slice()


func _vowel_at(path: Array, t: float) -> Array:
	if t <= float(path[0][0]):
		return path[0].slice(1)
	for k in range(1, path.size()):
		var b: Array = path[k]
		if t <= float(b[0]):
			var a: Array = path[k - 1]
			var u := (t - float(a[0])) / maxf(0.0001, float(b[0]) - float(a[0]))
			return [lerpf(a[1], b[1], u), lerpf(a[2], b[2], u), lerpf(a[3], b[3], u)]
	return path[-1].slice(1)


## Tribün uğultusu: pembe gürültüye yakın, yavaşça dalgalanan geniş bant.
func _roar(out: PackedFloat32Array, env_fn: Callable, gain: float) -> void:
	var rate := float(CROWD_RATE)
	var lp1 := 0.0
	var lp2 := 0.0
	var lp3 := 0.0
	var hp := 0.0
	var w1 := _wander_new(0.7)
	var w2 := _wander_new(1.3)
	var w3 := _wander_new(0.45)
	for i in out.size():
		var t := float(i) / rate
		var n := _noise()
		lp1 += (n - lp1) * 0.03
		lp2 += (n - lp2) * 0.12
		lp3 += (n - lp3) * 0.4
		var low := lp1 * 3.0 * (0.6 + 0.4 * _wander(w1, 1.0 / rate))
		var mid := lp2 * 1.2 * (0.5 + 0.5 * _wander(w2, 1.0 / rate))
		var high := (lp3 - lp2) * 0.5 * (0.5 + 0.5 * _wander(w3, 1.0 / rate))
		var s := low + mid + high
		hp += (s - hp) * 0.01  # çok alçak gürlemeyi kes
		out[i] += (s - hp) * gain * float(env_fn.call(t))
		if _yield_every(i, 1500):
			await _next_slice()


## Alkış: rastgele anlarda kısa, tiz el çırpmaları.
func _applause(out: PackedFloat32Array, from: float, to: float, count: int, gain: float) -> void:
	var rate := float(CROWD_RATE)
	for c in count:
		var start := int(rate * _rng.randf_range(from, to))
		var amp := _rng.randf_range(0.4, 1.0) * gain
		var prev := 0.0
		var clap_len := int(rate * 0.018)
		for k in clap_len:
			if start + k >= out.size():
				break
			var n := _noise()
			out[start + k] += (n - prev) * amp * exp(-float(k) / (clap_len * 0.3))
			prev = n


## "GOOOOOL!" — taraftarların hep birlikte bağırması, arkasında coşkulu uğultu ve alkış.
func _gen_goal_shout() -> AudioStreamWAV:
	var seconds := 4.2
	var out := _buffer(seconds, CROWD_RATE)
	# g (kapanıştan açılış) → uzun "ooo" → sonda "l"
	var path := [[0.0, 260.0, 1650.0, 2500.0], [0.1, 620.0, 980.0, 2450.0], [1.9, 600.0, 930.0, 2450.0],
		[2.4, 380.0, 1150.0, 2700.0], [3.0, 360.0, 1150.0, 2700.0]]
	await _crowd_voices(out, path, 5, 120.0, 175.0, 2.0, 2.6, 0.14, "shout", 1.0)
	# "g" patlaması: her kişinin başlangıcında kısa, boğuk gürültü
	var rate := float(CROWD_RATE)
	for k in 20:
		var start := int(rate * _rng.randf_range(0.0, 0.14))
		var lp := 0.0
		for j in int(rate * 0.025):
			if start + j < out.size():
				lp += (_noise() - lp) * 0.3
				out[start + j] += lp * 0.5 * exp(-j / (rate * 0.008))
	await _roar(out, func(t: float) -> float: return smoothstep(0.0, 0.25, t) * (1.0 - 0.55 * smoothstep(2.6, seconds, t)), 3.0)
	_applause(out, 1.2, seconds - 0.2, 160, 2.0)
	return await _wav_async(await _reverb(out, rate, 1.6, 0.3), false, CROWD_RATE)


## "Ooohh" — kaçan şutta ya da kurtarışta hayal kırıklığı.
func _gen_groan() -> AudioStreamWAV:
	var seconds := 2.0
	var out := _buffer(seconds, CROWD_RATE)
	var path := [[0.0, 560.0, 960.0, 2450.0], [0.6, 520.0, 900.0, 2400.0], [1.6, 360.0, 820.0, 2300.0]]
	await _crowd_voices(out, path, 4, 115.0, 170.0, 0.9, 1.4, 0.2, "groan", 1.0)
	await _roar(out, func(t: float) -> float: return smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.6, seconds, t)), 2.0)
	return await _wav_async(await _reverb(out, CROWD_RATE, 1.4, 0.3), false, CROWD_RATE)


## Tribün ambiyansı (döngü): uğultu, binlerce kişinin konuşma mırıltısı,
## ara sıra yükselen bağırış ve ıslık, uzaktan davul, stadyum yankısı.
func _gen_ambience() -> AudioStreamWAV:
	var loop_s := 8.0
	var fade_s := 0.6
	var rate := float(CROWD_RATE)
	var raw := _buffer(loop_s + fade_s, CROWD_RATE)
	await _roar(raw, func(_t: float) -> float: return 1.0, 1.6)
	# Konuşma mırıltısı: rastgele ünlülerle kısa heceler
	var keys := VOWELS.keys()
	var syllables := int((loop_s + fade_s) * 16.0)
	for s in syllables:
		var start := _rng.randf_range(0.0, loop_s + fade_s - 0.4)
		var shout := _rng.randf() < 0.05
		var dur := _rng.randf_range(0.35, 0.6) if shout else _rng.randf_range(0.1, 0.3)
		var f0 := _rng.randf_range(160.0, 260.0) if shout else _rng.randf_range(95.0, 210.0)
		var amp := _rng.randf_range(0.5, 0.8) if shout else _rng.randf_range(0.08, 0.3)
		var vowel: Array = VOWELS[keys[_rng.randi() % keys.size()]]
		var scale := _rng.randf_range(0.9, 1.15)
		var r1 := Reso.new()
		var r2 := Reso.new()
		r1.tune(vowel[0] * scale, 120.0, rate)
		r2.tune(vowel[1] * scale, 150.0, rate)
		var ph := _rng.randf()
		var i0 := int(start * rate)
		var n := int(dur * rate)
		var dist := Reso.new()
		dist.tune(600.0, 1400.0, rate)  # uzaktan geldiği için tizler yumuşar
		for k in n:
			var t := float(k) / rate
			var f := f0 * (1.0 + (0.12 if shout else 0.05) * sin(PI * t / dur))
			ph = fposmod(ph + f / rate, 1.0)
			var x := _saw(ph, f / rate) * sin(PI * t / dur)
			var y := r1.run(x) + r2.run(x) * 0.6
			if i0 + k < raw.size():
				raw[i0 + k] += dist.run(y) * amp * 3.0
		if _yield_every(0, 1):
			await _next_slice()
	# Uzaktan ıslıklar
	for w in 3:
		var i0 := int(rate * _rng.randf_range(0.5, loop_s - 1.0))
		var f := _rng.randf_range(1700.0, 2600.0)
		var n := int(rate * _rng.randf_range(0.3, 0.7))
		var ph := 0.0
		for k in n:
			var t := float(k) / n
			ph += f * (1.0 + 0.08 * sin(PI * t)) / rate
			raw[i0 + k] += _s(ph) * sin(PI * t) * 0.06
	# Davul: "güm güm — güm-güm" kalıbı, uzak ve yankılı
	for bar in int(loop_s / 2.0):
		for beat: Array in [[0.0, 1.0], [0.5, 0.8], [1.0, 1.0], [1.25, 0.8]]:
			var i0 := int(rate * (bar * 2.0 + float(beat[0])))
			var lp := 0.0
			for k in int(rate * 0.35):
				var t := float(k) / rate
				lp += (_noise() - lp) * 0.15
				if i0 + k < raw.size():
					raw[i0 + k] += (_s(62.0 * t) * exp(-t * 10.0) + lp * exp(-t * 35.0) * 0.5) * 0.16 * float(beat[1])
			if _yield_every(0, 1):
				await _next_slice()
	raw = await _reverb(raw, rate, 2.2, 0.38)
	# Döngü dikişi duyulmasın: sondaki kısım başa harmanlanır.
	var loop_len := int(loop_s * rate)
	var fade := int(fade_s * rate)
	var out := PackedFloat32Array()
	out.resize(loop_len)
	for i in loop_len:
		if i < fade:
			var a := float(i) / fade
			out[i] = raw[i] * a + raw[loop_len + i] * (1.0 - a)
		else:
			out[i] = raw[i]
		if _yield_every(i, 20000):
			await _next_slice()
	return await _wav_async(out, true, CROWD_RATE)
