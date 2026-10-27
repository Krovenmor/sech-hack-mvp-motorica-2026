class_name CalibrationFlow
extends RefCounted
## Калибровка как шаги по времени (ГДД 3.3): покой → сжатия → разжатия, между ними отдых.
## Быстрая — при запуске у новичков и в мастерской Варежки; первичная — когда для источника
## калибровки ещё нет или прошлой больше RECALIBRATE_DAYS (плановая перекалибровка): дольше
## покой и больше повторов. Кормится сырыми кадрами источника (до нормализации),
## на выходе — EmgCalibration с перекрёстной наводкой и сравнение с прошлой калибровкой.
## Сжатие, в котором канал не поднялся над покоем, повторяется; после MAX_RETRIES повторов
## калибровка не удалась.

signal step_started(index: int)
signal step_retried(index: int)
signal finished(calibration: EmgCalibration)
signal failed(index: int)

enum Kind { REST, HOLD, RELAX }
## Какая калибровка нужна: никакой, быстрая, первичная.
enum Need { NONE, QUICK, PRIMARY }

const REST_S := {false: 3.0, true: 5.0}
const REPS := {false: 2, true: 3}
const HOLD_S := 3.0
const RELAX_S := 2.0
## Начало шага не считаем: человек ещё только реагирует на подсказку.
const SETTLE_S := 0.5
## Сжатие засчитано, если 90-й перцентиль канала выше покоя хотя бы на столько σ шума покоя
## (σ не меньше MIN_NOISE — у эмулятора и синтетики шум бывает почти нулевым).
const MIN_RISE_SIGMA := 8.0
const MIN_NOISE := 0.005
const MAX_RETRIES := 2
## Сила сжатия изменилась сильнее этого с прошлого раза — проверить посадку датчиков (ГДД 3.3).
const CHANGE_WARN := 0.3
## Характеристики датчиков стабильны, опытные калибруют раз в несколько месяцев (ГДД 3.3).
const RECALIBRATE_DAYS := 90

## {kind, ch (-1 у покоя и отдыха), duration}
var steps: Array[Dictionary] = []
var current := 0
var retries := 0
var primary := false
## Итог: null, пока не закончили или если не удалось.
var calibration: EmgCalibration
var previous: EmgCalibration

var _step_start := NAN
var _samples: Array[PackedFloat32Array] = []
var _rest: Array = [[], []]
## Сжатия канала ch: его значения и значения соседнего канала (для наводки).
var _own: Array = [[], []]
var _other: Array = [[], []]
var _done := false


## previous — прошлая калибровка этого источника для сравнения; null — её нет, калибровка
## первичная. p_primary — первичная и с прошлой (плановая перекалибровка).
func _init(p_previous: EmgCalibration = null, p_primary: bool = false) -> void:
	previous = p_previous
	primary = p_previous == null or p_primary
	steps.append({"kind": Kind.REST, "ch": -1, "duration": REST_S[primary]})
	for ch in [Emg.A, Emg.B]:
		for rep in REPS[primary]:
			steps.append({"kind": Kind.HOLD, "ch": ch, "duration": HOLD_S})
			steps.append({"kind": Kind.RELAX, "ch": -1, "duration": RELAX_S})
	steps.pop_back()


## Какую калибровку проходить, если уж калибровать. saved — сохранённая калибровка источника
## с measured_unix (пусто — её нет); без отметки времени возраст неизвестен — не устарела.
static func need(saved: Dictionary, now_unix: int) -> Need:
	if saved.is_empty():
		return Need.PRIMARY
	var measured := int(saved.get("measured_unix", 0))
	if measured > 0 and now_unix - measured > RECALIBRATE_DAYS * 86400:
		return Need.PRIMARY
	return Need.QUICK


## Калибровка при запуске игры: новичку (before_play) — быстрая, опытному — только если
## калибровки нет или пора плановой; иначе сразу карта.
static func need_on_launch(before_play: bool, saved: Dictionary, now_unix: int) -> Need:
	var due := need(saved, now_unix)
	return due if before_play or due == Need.PRIMARY else Need.NONE


func is_done() -> bool:
	return _done


func step() -> Dictionary:
	return steps[mini(current, steps.size() - 1)]


## Доля пройденного текущего шага, 0…1.
func progress(t: float) -> float:
	if is_nan(_step_start):
		return 0.0
	return clampf((t - _step_start) / float(step().duration), 0.0, 1.0)


## Повтор того же сжатия по счёту из повторов этого канала: 1, 2, …
func rep_of_current() -> int:
	var rep := 0
	for i in current + 1:
		if steps[i].kind == Kind.HOLD and steps[i].ch == step().ch:
			rep += 1
	return rep


func feed(t: float, values: PackedFloat32Array) -> void:
	if _done:
		return
	if is_nan(_step_start):
		_start_step(t)
	if t - _step_start >= SETTLE_S:
		_samples.append(values)
	if t - _step_start >= float(step().duration):
		_finish_step(t)


## Насколько изменилась сила канала с прошлой калибровки: +0.2 — на 20 % сильнее. NAN — сравнить
## не с чем.
func change(ch: int) -> float:
	if calibration == null or previous == null:
		return NAN
	var before := previous.mvc[ch] - previous.rest_mean[ch]
	var now := calibration.mvc[ch] - calibration.rest_mean[ch]
	return now / before - 1.0 if before > 1e-6 else NAN


## Каналы, у которых сила изменилась больше CHANGE_WARN.
func changed_channels() -> Array[int]:
	var result: Array[int] = []
	for ch in Emg.CHANNEL_COUNT:
		var delta := change(ch)
		if not is_nan(delta) and absf(delta) > CHANGE_WARN:
			result.append(ch)
	return result


func _start_step(t: float) -> void:
	_step_start = t
	_samples.clear()
	step_started.emit(current)


func _finish_step(t: float) -> void:
	var finished_step := step()
	match finished_step.kind:
		Kind.REST:
			for values in _samples:
				for ch in Emg.CHANNEL_COUNT:
					_rest[ch].append(values[ch])
		Kind.HOLD:
			var ch: int = finished_step.ch
			var own := _samples.map(func(values: PackedFloat32Array) -> float: return values[ch])
			if not _rose(ch, own):
				_retry(t)
				return
			_own[ch].append_array(own)
			_other[ch].append_array(_samples.map(func(values: PackedFloat32Array) -> float: return values[Emg.other(ch)]))
			retries = 0
	current += 1
	if current >= steps.size():
		_complete()
	else:
		_start_step(t)


func _retry(t: float) -> void:
	retries += 1
	if retries > MAX_RETRIES:
		_done = true
		failed.emit(current)
		return
	step_retried.emit(current)
	_start_step(t)


func _rose(ch: int, values: Array) -> bool:
	if values.is_empty() or _rest[ch].is_empty():
		return false
	var rest_mean := CalibrationBuilder.mean(_rest[ch])
	var noise := maxf(CalibrationBuilder.std(_rest[ch], rest_mean), MIN_NOISE)
	return CalibrationBuilder.percentile(values, CalibrationBuilder.MVC_PERCENTILE) - rest_mean >= MIN_RISE_SIGMA * noise


func _complete() -> void:
	var builder := CalibrationBuilder.new()
	for i in _rest[Emg.A].size():
		builder.add_rest(PackedFloat32Array([_rest[Emg.A][i], _rest[Emg.B][i]]))
	for ch in Emg.CHANNEL_COUNT:
		for value: float in _own[ch]:
			builder.add_contraction(ch, value)
		for value: float in _other[ch]:
			builder.add_leak(ch, value)
	calibration = builder.build()
	_done = true
	finished.emit(calibration)
