class_name SyntheticSignal
extends RefCounted
## Детерминированный генератор огибающей ЭМГ: сокращения, шум, перекрёстная
## наводка, усталость, обрывы. Для тестов и лаборатории сигнала. raw_block — тот же сценарий
## сырым сигналом, как с устройства до фильтров: с сетевой наводкой и дрейфом.

## Огибающая отфильтрованного белого шума — эта доля его σ (полоса SignalProcessor 20–450 Гц
## из 1000 Гц при 2 кГц): raw_block делит на неё, чтобы огибающая после конвейера совпала с sample.
const RAW_GAIN := 0.65
const DRIFT_HZ := 0.7

var baseline := 0.02
var noise := 0.0
## Доля сигнала канала, протекающая в соседний.
var crosstalk := 0.0
## Относительное падение амплитуды за секунду.
var fatigue_per_s := 0.0
## Только у сырого сигнала: амплитуда наводки 50 Гц и медленного дрейфа (кабель, движение).
var mains := 0.0
var drift := 0.0

var _segments: Array[Dictionary] = []
var _dropouts: Array[Vector2] = []
var _rng := RandomNumberGenerator.new()


func _init(seed_value: int = 1) -> void:
	_rng.seed = seed_value


## Сокращение: подъём за rise_s, плато level до start_s + duration_s, спад за rise_s.
func contraction(ch: int, start_s: float, duration_s: float, level: float, rise_s: float = 0.05) -> SyntheticSignal:
	_segments.append({"ch": ch, "start": start_s, "end": start_s + duration_s, "level": level, "rise": rise_s})
	return self


## Обрыв связи: оба канала в ноль.
func dropout(start_s: float, duration_s: float) -> SyntheticSignal:
	_dropouts.append(Vector2(start_s, start_s + duration_s))
	return self


func sample(t_s: float) -> PackedFloat32Array:
	var out := PackedFloat32Array([0.0, 0.0])
	for d in _dropouts:
		if t_s >= d.x and t_s < d.y:
			return out
	var clean := PackedFloat32Array([0.0, 0.0])
	for seg in _segments:
		var ch: int = seg.ch
		clean[ch] = maxf(clean[ch], _envelope(seg, t_s))
	var gain := maxf(0.0, 1.0 - fatigue_per_s * t_s)
	for ch in Emg.CHANNEL_COUNT:
		var value := (clean[ch] + clean[Emg.other(ch)] * crosstalk) * gain
		if noise > 0.0:
			value += _rng.randfn(0.0, noise)
		out[ch] = maxf(0.0, baseline + value)
	return out


## Сырые отсчёты с t0_s, count штук с частотой rate_hz, каналы вперемешку (A, B, A, B…):
## шум с амплитудой огибающей sample(t) — так ЭМГ выглядит до выпрямления, — плюс наводка
## и дрейф. В обрыве — нули.
func raw_block(t0_s: float, count: int, rate_hz: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(count * Emg.CHANNEL_COUNT)
	for i in count:
		var t := t0_s + i / rate_hz
		var envelope := sample(t)
		if envelope[Emg.A] == 0.0 and envelope[Emg.B] == 0.0:
			continue
		for ch in Emg.CHANNEL_COUNT:
			out[i * Emg.CHANNEL_COUNT + ch] = _rng.randfn(0.0, envelope[ch] / RAW_GAIN) \
				+ mains * sin(TAU * SignalProcessor.MAINS_HZ * t + ch) + drift * sin(TAU * DRIFT_HZ * t + ch)
	return out


## Кадры с шагом 1/rate_hz от 0 до duration_s: [[t_usec, values], ...].
func render(duration_s: float, rate_hz: float = 100.0) -> Array:
	var frames := []
	for i in int(duration_s * rate_hz) + 1:
		var t := i / rate_hz
		frames.append([roundi(t * 1e6), sample(t)])
	return frames


static func _envelope(seg: Dictionary, t: float) -> float:
	var start: float = seg.start
	var end: float = seg.end
	var rise: float = seg.rise
	var level: float = seg.level
	if t < start or t >= end + rise:
		return 0.0
	if rise <= 0.0:
		return level if t < end else 0.0
	if t < start + rise:
		return level * (t - start) / rise
	if t < end:
		return level
	return level * (1.0 - (t - end) / rise)
