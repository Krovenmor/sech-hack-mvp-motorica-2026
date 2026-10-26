class_name EmgSource
extends RefCounted
## Источник ЭМГ-кадров. EmgInput опрашивает его каждый физический тик,
## источник испускает frame_ready для каждого нового кадра.

signal frame_ready(t_usec: int, values: PackedFloat32Array)

## ENVELOPE — огибающая в единицах устройства, нормализуется по калибровке.
## NORMALIZED — уже доля от MVC.
enum Kind { ENVELOPE, NORMALIZED }

var kind: Kind = Kind.ENVELOPE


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
