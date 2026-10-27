class_name EmgRecording
extends RefCounted
## Запись ЭМГ двух каналов с метками жестов — для реплея (ReplayEmgSource): сырой сигнал или
## огибающая. Файл .emgr: «EMGR», длина заголовка (uint32), заголовок JSON, дальше отсчёты
## float32, каналы вперемешку (A, B, A, B…); числа little-endian. Записи из открытых
## датасетов готовит src/tools/ninapro_to_emgr.py.

const MAGIC := "EMGR"
const VERSION := 1
const KINDS := {"raw": EmgSource.Kind.RAW, "envelope": EmgSource.Kind.ENVELOPE}
## Калибровка по меткам: начало и конец жеста не берём — человек ещё сжимает или уже отпускает,
## а покой — подальше от жестов.
const LABEL_TRIM_S := 0.5
const REST_MARGIN_S := 1.0

## Отсчётов в секунду на канал.
var rate_hz := 0.0
var kind: EmgSource.Kind = EmgSource.Kind.RAW
## Откуда запись — для подписи источника.
var title := ""
var samples := PackedFloat32Array()
## Метки жестов: [{start, end, gesture}], секунды; gesture — squeeze, open или other.
var labels: Array[Dictionary] = []


func frame_count() -> int:
	return samples.size() / Emg.CHANNEL_COUNT


func duration_s() -> float:
	return frame_count() / rate_hz if rate_hz > 0.0 else 0.0


## Жест под меткой в момент t; пусто — покой.
func gesture_at(t: float) -> String:
	return _label_at(t, 0.0).get("gesture", "")


## Калибровка по меткам: запись не сожмёт руку по просьбе, поэтому покой — вдали от жестов,
## MVC сжатия — середины меток squeeze, раскрытия — open. Сырую запись сначала пропускает
## через SignalProcessor, как это сделает игра.
func calibration() -> EmgCalibration:
	var builder := CalibrationBuilder.new()
	for frame: Array in envelope_frames():
		var t: float = frame[0] / 1e6
		var values: PackedFloat32Array = frame[1]
		var label := _label_at(t, 0.0)
		if label.is_empty():
			if _label_at(t, REST_MARGIN_S).is_empty():
				builder.add_rest(values)
		elif label.gesture in ["squeeze", "open"] and t >= label.start + LABEL_TRIM_S and t < label.end - LABEL_TRIM_S:
			var ch := Emg.A if label.gesture == "squeeze" else Emg.B
			builder.add_contraction(ch, values[ch])
			builder.add_leak(ch, values[Emg.other(ch)])
	return builder.build()


## Вся запись кадрами огибающей [[t_usec, значения], …] от начала записи.
func envelope_frames() -> Array:
	if kind == EmgSource.Kind.RAW:
		return SignalProcessor.new().feed_raw(0, samples, rate_hz)
	var frames := []
	for i in frame_count():
		frames.append([roundi(i * 1e6 / rate_hz), samples.slice(i * Emg.CHANNEL_COUNT, (i + 1) * Emg.CHANNEL_COUNT)])
	return frames


## null и ошибка в журнале, если файл не читается.
static func load_file(path: String) -> EmgRecording:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		Log.error("emg", "запись %s: не открывается (%s)" % [path, error_string(FileAccess.get_open_error())])
		return null
	if file.get_buffer(4).get_string_from_ascii() != MAGIC:
		Log.error("emg", "запись %s: не .emgr" % path)
		return null
	var header: Variant = JSON.parse_string(file.get_buffer(file.get_32()).get_string_from_utf8())
	if not (header is Dictionary) or int(header.get("version", 0)) != VERSION or not KINDS.has(header.get("kind")):
		Log.error("emg", "запись %s: непонятный заголовок" % path)
		return null
	var recording := EmgRecording.new()
	recording.rate_hz = float(header.get("rate_hz", 0.0))
	recording.kind = KINDS[header.kind]
	recording.title = str(header.get("title", path.get_file().get_basename()))
	for label: Variant in header.get("labels", []):
		if label is Array and label.size() == 3:
			recording.labels.append({"start": float(label[0]), "end": float(label[1]), "gesture": str(label[2])})
	recording.samples = file.get_buffer(file.get_length() - file.get_position()).to_float32_array()
	if recording.rate_hz <= 0.0 or recording.frame_count() == 0:
		Log.error("emg", "запись %s: пустая" % path)
		return null
	return recording


func save(path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var header := JSON.stringify({
		"version": VERSION,
		"rate_hz": rate_hz,
		"kind": KINDS.find_key(kind),
		"title": title,
		"labels": labels.map(func(label: Dictionary) -> Array: return [label.start, label.end, label.gesture]),
	}).to_utf8_buffer()
	file.store_buffer(MAGIC.to_ascii_buffer())
	file.store_32(header.size())
	file.store_buffer(header)
	file.store_buffer(samples.to_byte_array())
	return OK


## Метка, под которой момент t, с запасом margin по краям; пусто — покой.
func _label_at(t: float, margin: float) -> Dictionary:
	for label in labels:
		if t >= label.start - margin and t < label.end + margin:
			return label
	return {}
