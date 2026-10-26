class_name Tones
extends RefCounted
## Синтез коротких звуков-заглушек: щелчки метронома, «слоги» призывов, отклики.
## Пока нет записанных голосов, призывы звучат тонами: A — низко, B — высоко
## (сквозной язык подсказок, ГДД 11).

const RATE := 44100
## Высота «слога» призыва для канала A и B.
const CHANNEL_PITCH: Array[float] = [330.0, 660.0]
const TRAP_PITCH := 495.0


static func click(freq: float, duration_s: float = 0.04) -> AudioStreamWAV:
	return _render(duration_s, func(t: float) -> float:
		return sin(TAU * freq * t) * exp(-t * 80.0) * 0.5)


## Тон с плавным изменением высоты: glide — во сколько раз частота изменится к концу.
static func blip(freq: float, duration_s: float = 0.12, glide: float = 1.0, volume: float = 0.45) -> AudioStreamWAV:
	return _render(duration_s, func(t: float) -> float:
		var k := t / duration_s
		var phase := TAU * freq * (t + (glide - 1.0) * t * k * 0.5)
		return sin(phase) * minf(1.0, t * 200.0) * (1.0 - k) * volume)


## «Дрожащий» тон — для ловушек: на слух явно не похож на призыв к жесту.
static func wobble(freq: float, duration_s: float = 0.3, volume: float = 0.4) -> AudioStreamWAV:
	return _render(duration_s, func(t: float) -> float:
		var k := t / duration_s
		return sin(TAU * freq * t + 3.0 * sin(TAU * 9.0 * t)) * minf(1.0, t * 200.0) * (1.0 - k) * volume)


## Мягкий «вжух»: шум, у которого фильтр открывается к середине и снова закрывается.
static func whoosh(duration_s: float = 0.5, volume: float = 0.3) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var filtered := [0.0]
	return _render(duration_s, func(t: float) -> float:
		var envelope := sin(PI * t / duration_s)
		filtered[0] += (0.02 + 0.25 * envelope) * (rng.randf_range(-1.0, 1.0) - filtered[0])
		return filtered[0] * envelope * volume * 3.0)


## Слог призыва для подсказки: тон канала или «дрожь» для ловушки.
static func call_syllable(channel: int) -> AudioStreamWAV:
	if channel < 0:
		return wobble(TRAP_PITCH, 0.2)
	return blip(CHANNEL_PITCH[channel], 0.12)


static func _render(duration_s: float, sample: Callable) -> AudioStreamWAV:
	var count := int(RATE * duration_s)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var s: float = sample.call(float(i) / RATE)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav
