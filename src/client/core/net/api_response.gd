class_name ApiResponse
extends RefCounted
## Ответ сервера (или его заглушки).

var ok := false
## HTTP-статус; 0 — сервер недоступен.
var status := 0
var data: Variant = null
var error := ""


static func success(p_data: Variant = null, p_status: int = 200) -> ApiResponse:
	var response := ApiResponse.new()
	response.ok = true
	response.status = p_status
	response.data = p_data
	return response


static func failure(p_error: String, p_status: int = 0) -> ApiResponse:
	var response := ApiResponse.new()
	response.status = p_status
	response.error = p_error
	return response
