class_name SignalProcessor
extends RefCounted
## Кадр источника → уровни каналов, доля от MVC (0…EmgCalibration.MAX_LEVEL).
## Сырой сигнал (EmgSource.Kind.RAW) сначала сворачивается в огибающую (ГДД 3.2, feed_raw):
## полоса 20–450 Гц убирает дрейф и артефакты движения, режекция 50 Гц — сетевую наводку,
## дальше выпрямление и RMS по окну window_s. Огибающая выходит кадрами ENVELOPE_RATE_HZ
## в единицах устройства — дальше как у источника огибающей: калибровка, нормализация, жесты.

const BAND_LOW_HZ := 20.0
const BAND_HIGH_HZ := 450.0
const MAINS_HZ := 50.0
## Вырез ±1 Гц: сеть гуляет на десятые доли герца, а полезный сигнал не трогаем.
const MAINS_Q := 25.0
## Добротности двух звеньев Баттерворта четвёртого порядка: дрейф и движение кабеля сильные,
## второго порядка на 20 Гц не хватает.
const HIGH_PASS_Q: Array[float] = [0.5411961, 1.3065630]
## Кадров огибающей в секунду: время жеста — с точностью 10 мс.
const ENVELOPE_RATE_HZ := 100.0
## Фильтрам нужно время: узкая режекция выходит на режим за ~0,3 с. До этого огибающая
## не выходит, иначе наводка успеет сойти за жест.
const SETTLE_S := 0.3

var calibration := EmgCalibration.new()
## Окно RMS: длиннее — глаже, короче — быстрее отклик (ГДД 3.2: 50–100 мс).
var window_s := 0.075

var _rate := 0.0
## Звенья фильтра каждого канала по порядку.
var _filters: Array = []
## Квадраты отфильтрованных отсчётов за окно — кольцо на канал, и их суммы.
var _squares: Array[PackedFloat32Array] = []
var _sums := PackedFloat64Array()
var _ring := 0
var _filled := 0
var _until_frame := 0.0
var _settle_left := 0


func process(kind: EmgSource.Kind, values: PackedFloat32Array) -> PackedFloat32Array:
	var levels := PackedFloat32Array()
	levels.resize(Emg.CHANNEL_COUNT)
	for ch in Emg.CHANNEL_COUNT:
		var value := values[ch] if ch < values.size() else 0.0
		if kind == EmgSource.Kind.NORMALIZED:
			levels[ch] = clampf(value, 0.0, EmgCalibration.MAX_LEVEL)
		else:
			levels[ch] = calibration.normalize(ch, value)
	return levels


## Пачка сырых отсчётов: каналы вперемешку (A, B, A, B…), t_usec — время первого отсчёта.
## Возвращает кадры огибающей [[t_usec, значения], …] — сколько их набралось в пачке.
func feed_raw(t_usec: int, block: PackedFloat32Array, rate_hz: float) -> Array:
	if rate_hz != _rate:
		_setup(rate_hz)
	var frames := []
	var count := block.size() / Emg.CHANNEL_COUNT
	var step_usec := 1e6 / rate_hz
	var frame_every := rate_hz / ENVELOPE_RATE_HZ
	var window := _squares[0].size()
	for i in count:
		for ch in Emg.CHANNEL_COUNT:
			var y := block[i * Emg.CHANNEL_COUNT + ch]
			for filter: Biquad in _filters[ch]:
				y = filter.step(y)
			var square := y * y
			_sums[ch] += square - _squares[ch][_ring]
			_squares[ch][_ring] = square
		_ring = (_ring + 1) % window
		_filled = mini(_filled + 1, window)
		_until_frame -= 1.0
		_settle_left -= 1
		if _until_frame <= 0.0:
			_until_frame += frame_every
			if _settle_left > 0:
				continue
			var envelope := PackedFloat32Array()
			envelope.resize(Emg.CHANNEL_COUNT)
			for ch in Emg.CHANNEL_COUNT:
				envelope[ch] = sqrt(maxf(0.0, _sums[ch]) / _filled)
			frames.append([t_usec + roundi(i * step_usec), envelope])
	return frames


## Забыть историю фильтров: новый источник или обрыв связи.
func reset() -> void:
	_rate = 0.0


func _setup(rate_hz: float) -> void:
	_rate = rate_hz
	var nyquist := rate_hz / 2.0
	_filters.clear()
	_squares.clear()
	_sums = PackedFloat64Array()
	_sums.resize(Emg.CHANNEL_COUNT)
	var window := maxi(1, roundi(window_s * rate_hz))
	for ch in Emg.CHANNEL_COUNT:
		var chain: Array[Biquad] = []
		# У медленного устройства часть полосы выше Найквиста: такие звенья не ставим.
		if BAND_LOW_HZ < nyquist:
			for q in HIGH_PASS_Q:
				chain.append(Biquad.high_pass(rate_hz, BAND_LOW_HZ, q))
		if BAND_HIGH_HZ < nyquist * 0.95:
			chain.append(Biquad.low_pass(rate_hz, BAND_HIGH_HZ))
		if MAINS_HZ < nyquist * 0.95:
			chain.append(Biquad.notch(rate_hz, MAINS_HZ, MAINS_Q))
		_filters.append(chain)
		var ring := PackedFloat32Array()
		ring.resize(window)
		_squares.append(ring)
	_ring = 0
	_filled = 0
	# Первый кадр — через период кадра, а не на первом отсчёте.
	_until_frame = rate_hz / ENVELOPE_RATE_HZ
	_settle_left = roundi(SETTLE_S * rate_hz)
