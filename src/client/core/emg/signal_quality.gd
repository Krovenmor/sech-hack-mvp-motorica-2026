class_name SignalQuality
extends RefCounted
## Качество сигнала по каналам (ГДД 3.5): обрыв связи, насыщение, шум в покое, перекрёстная
## наводка. EmgInput кормит её каждым кадром и тиком. Экраны показывают статус
## (SignalIndicator), игра ставит паузу при обрыве и пишет события в итог прохождения.
## Предупреждение держится HOLD_S после того, как условие пропало, — чтобы не мигало.

## ch = -1 — касается обоих каналов (обрыв связи).
signal changed(ch: int, status: Status, problem: StringName)
signal connection_changed(connected: bool)

enum Status { OK, WARN, BAD }

## Кадров нет или сигнал замер (одинаковые значения подряд) дольше этого — связи нет.
const DROPOUT_S := 0.3
## Сигнал снова идёт столько — связь вернулась.
const RECOVER_S := 0.5
## Почти потолок шкалы (EmgCalibration.MAX_LEVEL) дольше SATURATION_S — зашкаливает.
const SATURATION_LEVEL := 1.15
const SATURATION_S := 0.3
## Шум в покое: средний уровень канала, пока он не в жесте, за REST_WINDOW_S — доля MVC.
const REST_WINDOW_S := 2.0
const REST_NOISE := 0.08
## Наводка: соседний канал поднимается на CROSSTALK…CROSSTALK_MAX от жмущего дольше
## CROSSTALK_S (ГДД: «больше 50 %»). Выше CROSSTALK_MAX — похоже на сознательную коконтракцию.
const CROSSTALK := 0.5
const CROSSTALK_MAX := 0.8
const CROSSTALK_S := 0.3
## Ниже этого уровня жест слишком слабый, чтобы судить о наводке.
const CROSSTALK_MIN_LEVEL := 0.15
const HOLD_S := 1.0

const ADVICE := {
	&"dropout": "Нет связи с датчиками — проверь подключение",
	&"saturation": "Сигнал зашкаливает — перекалибруй в мастерской Варежки",
	&"noise": "Шум в покое — протри кожу и проверь контакт датчика",
	&"crosstalk": "Каналы мешают друг другу — сдвинь датчики подальше",
}
const PROBLEM_LABELS := {
	&"dropout": "нет связи",
	&"saturation": "зашкаливает",
	&"noise": "шум в покое",
	&"crosstalk": "наводка",
}

var _connected := true
var _last_frame_t := NAN
var _flat_since := NAN
var _flowing_since := NAN
var _last_raw := PackedFloat32Array()
## По каналу: проблема → когда условие последний раз выполнялось.
var _seen: Array[Dictionary] = [{}, {}]
## По каналу: с какого момента условие держится (насыщение, наводка).
var _since: Array[Dictionary] = [{}, {}]
## По каналу: [[t, уровень], …] вне жеста за REST_WINDOW_S.
var _rest: Array = [[], []]
var _status: Array[Status] = [Status.OK, Status.OK]
var _problem: Array[StringName] = [&"", &""]


func reset() -> void:
	_connected = true
	_last_frame_t = NAN
	_flat_since = NAN
	_flowing_since = NAN
	_last_raw = PackedFloat32Array()
	for ch in Emg.CHANNEL_COUNT:
		_seen[ch].clear()
		_since[ch].clear()
		_rest[ch].clear()
		_status[ch] = Status.OK
		_problem[ch] = &""


func is_connected_now() -> bool:
	return _connected


func status(ch: int) -> Status:
	return _status[ch]


func problem(ch: int) -> StringName:
	return _problem[ch]


## Совет по самой серьёзной проблеме из обоих каналов; пусто — всё хорошо.
func advice() -> String:
	var worst := -1
	for ch in Emg.CHANNEL_COUNT:
		if _problem[ch] != &"" and (worst < 0 or _status[ch] > _status[worst]):
			worst = ch
	return ADVICE.get(_problem[worst], "") if worst >= 0 else ""


## Кадр: сырые значения источника, уровни (доля MVC), какие каналы сейчас в жесте (не в покое:
## жест или его проверка у распознавателя).
## flat_means_dropout — для огибающей в единицах устройства: настоящий сигнал никогда не стоит
## на месте, а нормализованный в покое может быть ровным нулём.
func feed(t: float, raw: PackedFloat32Array, levels: PackedFloat32Array, active: Array[bool], flat_means_dropout: bool) -> void:
	_last_frame_t = t
	var flat := flat_means_dropout and raw == _last_raw
	_last_raw = raw.duplicate()
	if flat:
		if is_nan(_flat_since):
			_flat_since = t
	else:
		_flat_since = NAN
	var dead := not is_nan(_flat_since) and t - _flat_since >= DROPOUT_S
	if dead:
		_flowing_since = NAN
		_set_connected(false, t)
	elif not _connected:
		if is_nan(_flowing_since):
			_flowing_since = t
		if t - _flowing_since >= RECOVER_S:
			_set_connected(true, t)
	if not _connected:
		return
	for ch in Emg.CHANNEL_COUNT:
		_check_saturation(ch, t, levels[ch])
		_check_noise(ch, t, levels[ch], active[ch])
		_check_crosstalk(ch, t, levels, active)
		_update_channel(ch, t)


## Тик без кадра: кадров нет дольше DROPOUT_S — связи нет.
func tick(t: float) -> void:
	if not is_nan(_last_frame_t) and t - _last_frame_t >= DROPOUT_S:
		_flowing_since = NAN
		_set_connected(false, t)


func _check_saturation(ch: int, t: float, level: float) -> void:
	_sustained(ch, &"saturation", t, level >= SATURATION_LEVEL, SATURATION_S)


func _check_noise(ch: int, t: float, level: float, active: bool) -> void:
	var samples: Array = _rest[ch]
	while not samples.is_empty() and t - float(samples[0][0]) > REST_WINDOW_S:
		samples.pop_front()
	# О шуме покоя судим только в покое и когда покоя набралось на большую часть окна.
	if active:
		return
	samples.append([t, level])
	if t - float(samples[0][0]) < REST_WINDOW_S * 0.75:
		return
	var total := 0.0
	for sample: Array in samples:
		total += float(sample[1])
	if total / samples.size() > REST_NOISE:
		_seen[ch][&"noise"] = t


## Наводка в канал ch: жмут соседний, а ch поднимается на CROSSTALK…CROSSTALK_MAX от него.
## Сильная наводка сама «включает» канал, поэтому его состояние не важно.
func _check_crosstalk(ch: int, t: float, levels: PackedFloat32Array, active: Array[bool]) -> void:
	var other := Emg.other(ch)
	var leaking := active[other] and levels[other] >= CROSSTALK_MIN_LEVEL \
		and levels[ch] > CROSSTALK * levels[other] and levels[ch] < CROSSTALK_MAX * levels[other]
	_sustained(ch, &"crosstalk", t, leaking, CROSSTALK_S)


func _sustained(ch: int, name: StringName, t: float, condition: bool, duration: float) -> void:
	if not condition:
		_since[ch].erase(name)
		return
	var start: float = _since[ch].get(name, t)
	_since[ch][name] = start
	if t - start >= duration:
		_seen[ch][name] = t


func _update_channel(ch: int, t: float) -> void:
	var current: StringName = &""
	for name: StringName in [&"saturation", &"crosstalk", &"noise"]:
		if _seen[ch].has(name) and t - float(_seen[ch][name]) <= HOLD_S:
			current = name
			break
	_apply(ch, Status.WARN if current != &"" else Status.OK, current)


func _set_connected(connected: bool, _t: float) -> void:
	if connected == _connected:
		return
	_connected = connected
	for ch in Emg.CHANNEL_COUNT:
		_seen[ch].clear()
		_since[ch].clear()
		_rest[ch].clear()
		_status[ch] = Status.OK if connected else Status.BAD
		_problem[ch] = &"" if connected else &"dropout"
	connection_changed.emit(connected)
	changed.emit(-1, Status.OK if connected else Status.BAD, &"" if connected else &"dropout")


func _apply(ch: int, status_value: Status, name: StringName) -> void:
	if _status[ch] == status_value and _problem[ch] == name:
		return
	_status[ch] = status_value
	_problem[ch] = name
	changed.emit(ch, status_value, name)
