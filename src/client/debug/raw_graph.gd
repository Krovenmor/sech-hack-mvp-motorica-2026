class_name RawGraph
extends Control
## Сырой сигнал до фильтров — бегущая полоса над графиком уровней, пока источник сырой:
## видно, что пришло с устройства (наводка, дрейф, шум) и что из этого сделал конвейер.
## Каждый столбик — размах отсчётов за BUCKET_S, масштаб — по самому большому размаху в окне.

const BUCKET_S := 0.004

@export var window_s := 5.0

var _origin_usec := Time.get_ticks_usec()
## На канал: (t, min, max) столбиков, t — секунды от _origin_usec.
var _buckets: Array[Array] = [[], []]
var _current: Array[Vector2] = [Vector2(INF, -INF), Vector2(INF, -INF)]
var _bucket_start := NAN
var _font: Font


func _ready() -> void:
	_font = ThemeDB.fallback_font
	EmgInput.raw_samples.connect(_on_samples)
	EmgInput.source_changed.connect(_on_source_changed)


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
	var now_s := (Time.get_ticks_usec() - _origin_usec) / 1e6
	var half := size.y / Emg.CHANNEL_COUNT
	for ch in Emg.CHANNEL_COUNT:
		var peak := 1e-6
		for bucket: Vector3 in _buckets[ch]:
			peak = maxf(peak, maxf(absf(bucket.y), absf(bucket.z)))
		var middle := half * (ch + 0.5)
		var lines := PackedVector2Array()
		for bucket: Vector3 in _buckets[ch]:
			var x := size.x * (1.0 - (now_s - bucket.x) / window_s)
			lines.append(Vector2(x, middle - bucket.z / peak * half * 0.45))
			lines.append(Vector2(x, middle - bucket.y / peak * half * 0.45))
		if not lines.is_empty():
			draw_multiline(lines, SignalGraph.COLORS[ch], 1.0)
	draw_string(_font, Vector2(6, 16), "сырой сигнал %d Гц — до фильтров" % roundi(EmgInput.source.sample_rate_hz), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.8))


func _on_samples(t_usec: int, block: PackedFloat32Array) -> void:
	var step := 1.0 / EmgInput.source.sample_rate_hz
	var t := (t_usec - _origin_usec) / 1e6
	if is_nan(_bucket_start):
		_bucket_start = t
	for i in block.size() / Emg.CHANNEL_COUNT:
		if t - _bucket_start >= BUCKET_S:
			for ch in Emg.CHANNEL_COUNT:
				_buckets[ch].append(Vector3(_bucket_start, _current[ch].x, _current[ch].y))
				_current[ch] = Vector2(INF, -INF)
			_bucket_start = t
		for ch in Emg.CHANNEL_COUNT:
			var value := block[i * Emg.CHANNEL_COUNT + ch]
			_current[ch] = Vector2(minf(_current[ch].x, value), maxf(_current[ch].y, value))
		t += step
	var cutoff := t - window_s
	for ch in Emg.CHANNEL_COUNT:
		while not _buckets[ch].is_empty() and _buckets[ch][0].x < cutoff:
			_buckets[ch].pop_front()


func _on_source_changed(_source: EmgSource) -> void:
	_buckets = [[], []]
	_current = [Vector2(INF, -INF), Vector2(INF, -INF)]
	_bucket_start = NAN
