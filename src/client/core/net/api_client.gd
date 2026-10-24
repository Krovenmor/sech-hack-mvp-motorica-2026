@abstract
class_name ApiClient
extends RefCounted
## Клиент API игры (ГДД 14.4). Ответ приходит в done(ApiResponse): у MockApi — сразу,
## у HttpApi (этап 5) — когда ответит сервер. Игра не ждёт сеть: результаты сначала
## ложатся в SyncQueue, а уже она отправляет их сюда.


## PUT /v1/patients/{id}
@abstract func put_patient(patient_id: String, profile: Dictionary, done: Callable) -> void

## POST /v1/patients/{id}/calibrations
@abstract func post_calibration(patient_id: String, calibration: Dictionary, done: Callable) -> void

## GET /v1/patients/{id}/plan-config
@abstract func get_plan_config(patient_id: String, done: Callable) -> void

## POST /v1/patients/{id}/sessions — идемпотентно по session_id.
@abstract func post_session(patient_id: String, session: Dictionary, done: Callable) -> void

## GET /v1/patients/{id}/progress
@abstract func get_progress(patient_id: String, done: Callable) -> void

## GET /v1/content/manifest
@abstract func get_manifest(done: Callable) -> void
