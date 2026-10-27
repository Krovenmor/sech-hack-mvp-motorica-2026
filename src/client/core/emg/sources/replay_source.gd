class_name ReplayEmgSource
extends EmgSource
## Запись EmgRecording в реальном времени по кругу (ГДД 3.6, 15.2): проверить фильтры,
## калибровку и детектор на настоящем сигнале с шумом и усталостью, а не на клавишах.
## Сырую запись отдаёт пачками отсчётов, запись огибающей — кадрами. Калибровка по умолчанию —
## по меткам жестов в записи: «сожми» по просьбе запись не выполнит.

## Сюда кладёт записи конвертер; папка ассетов, в git до релиза не попадает.
const FOLDER := "res://assets/emg/replays"
## Больше этого за один опрос не отдаём: после подвисания пропускаем, а не догоняем.
const MAX_BLOCK_S := 0.5

var recording: EmgRecording
var path := ""

var _start_usec := -1
## Номер следующего отсчёта с начала проигрывания, круги не сбрасывают.
var _next := 0
var _calibration: EmgCalibration


func _init(p_recording: EmgRecording, p_path: String = "") -> void:
	recording = p_recording
	path = p_path
	kind = recording.kind
	sample_rate_hz = recording.rate_hz


## null — запись не читается (ошибка в журнале).
static func load_file(file_path: String) -> ReplayEmgSource:
	var loaded := EmgRecording.load_file(file_path)
	return ReplayEmgSource.new(loaded, file_path) if loaded != null else null


## Записи в FOLDER.
static func find_all() -> PackedStringArray:
	var found := PackedStringArray()
	if not DirAccess.dir_exists_absolute(FOLDER):
		return found
	for file in DirAccess.get_files_at(FOLDER):
		if file.get_extension() == "emgr":
			found.append(FOLDER.path_join(file))
	return found


func get_display_name() -> String:
	return "Запись: %s" % recording.title


func get_key() -> String:
	return "replay:%s" % path.get_file()


func default_calibration() -> EmgCalibration:
	if _calibration == null:
		_calibration = recording.calibration()
	return _calibration


func start() -> void:
	_start_usec = -1
	_next = 0


func poll(now_usec: int) -> void:
	if _start_usec < 0:
		_start_usec = now_usec
	var due := int((now_usec - _start_usec) * recording.rate_hz / 1e6)
	_next = maxi(_next, due - roundi(MAX_BLOCK_S * recording.rate_hz))
	if due <= _next:
		return
	var t_usec := _start_usec + roundi(_next * 1e6 / recording.rate_hz)
	if kind == Kind.RAW:
		samples_ready.emit(t_usec, _slice(_next, due))
	else:
		for i in range(_next, due):
			frame_ready.emit(_start_usec + roundi(i * 1e6 / recording.rate_hz), _slice(i, i + 1))
	_next = due


## Отсчёты с from по to (не включая) с начала проигрывания — с переходом через конец записи.
func _slice(from: int, to: int) -> PackedFloat32Array:
	var count := recording.frame_count()
	var out := PackedFloat32Array()
	var at := from
	while at < to:
		var begin := at % count
		var end := mini(count, begin + to - at)
		out.append_array(recording.samples.slice(begin * Emg.CHANNEL_COUNT, end * Emg.CHANNEL_COUNT))
		at += end - begin
	return out
