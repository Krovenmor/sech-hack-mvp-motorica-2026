class_name SignalProcessor
extends RefCounted
## Кадр источника → уровни каналов, доля от MVC (0…EmgCalibration.MAX_LEVEL).
## Фильтрация сырого сигнала появится вместе с реплеем записей (этап 5).

var calibration := EmgCalibration.new()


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
