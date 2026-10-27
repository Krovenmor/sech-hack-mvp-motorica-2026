class_name EmgSource
extends RefCounted
## Источник ЭМГ-кадров. EmgInput опрашивает его каждый физический тик,
## источник испускает frame_ready для каждого нового кадра, а сырой — samples_ready
## для пачки отсчётов, пришедших с прошлого опроса.

signal frame_ready(t_usec: int, values: PackedFloat32Array)
## Сырые отсчёты: каналы вперемешку (A, B, A, B…), t_usec — время первого отсчёта.
signal samples_ready(t_usec: int, block: PackedFloat32Array)

## ENVELOPE — огибающая в единицах устройства, нормализуется по калибровке.
## NORMALIZED — уже доля от MVC.
## RAW — сырой сигнал с частотой sample_rate_hz: огибающую из него строит SignalProcessor.
## Единицы — микровольты или отсчёты АЦП: пороги калибровки (CalibrationFlow.MIN_NOISE)
## рассчитаны на шум покоя от 0,005 единиц, вольты для них слишком мелкие.
enum Kind { ENVELOPE, NORMALIZED, RAW }

var kind: Kind = Kind.ENVELOPE
## Отсчётов в секунду на канал у сырого источника.
var sample_rate_hz := 0.0


func get_display_name() -> String:
	return "?"


## Под этим ключом хранится калибровка источника: значения клавиатуры и датчика друг другу
## не годятся.
func get_key() -> String:
	return "unknown"


func start() -> void:
	pass


func stop() -> void:
	pass


func poll(_now_usec: int) -> void:
	pass


## Калибровка, с которой источник работает до прохождения мастера калибровки.
func default_calibration() -> EmgCalibration:
	return EmgCalibration.new()
