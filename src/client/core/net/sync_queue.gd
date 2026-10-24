class_name SyncQueue
extends RefCounted
## Офлайн-очередь сессий (ГДД 14.5): сессия сначала ложится на диск, потом уходит
## на сервер — по одной, пока сервер принимает. Повторная отправка безопасна:
## сервер идемпотентен по session_id.

signal flushed(sent: int, left: int)

const KEY := "sync_queue"

var store: LocalStore
var api: ApiClient

var _items: Array = []
var _sending := false


func _init(p_store: LocalStore, p_api: ApiClient) -> void:
	store = p_store
	api = p_api
	var saved: Variant = store.read(KEY, [])
	_items = saved if saved is Array else []


func size() -> int:
	return _items.size()


func enqueue(session: Dictionary) -> void:
	_items.append(session)
	_save()


func flush() -> void:
	if _sending:
		return
	_sending = true
	_send_next(0)


func _send_next(sent: int) -> void:
	if _items.is_empty():
		_finish(sent)
		return
	var session: Dictionary = _items[0]
	api.post_session(str(session.get("patient_id", "")), session, _on_sent.bind(sent))


func _on_sent(response: ApiResponse, sent: int) -> void:
	if not response.ok:
		_finish(sent)
		return
	_items.pop_front()
	_save()
	_send_next(sent + 1)


func _finish(sent: int) -> void:
	_sending = false
	flushed.emit(sent, _items.size())


func _save() -> void:
	store.write(KEY, _items)
