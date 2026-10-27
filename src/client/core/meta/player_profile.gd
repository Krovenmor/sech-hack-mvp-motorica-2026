class_name PlayerProfile
extends RefCounted
## Профиль игрока. В MVP без авторизации: игрок — UUID, созданный на устройстве (ГДД 13.1).

## Стадия реабилитации (ГДД 1.1): от неё — нужна ли быстрая калибровка перед игрой (ГДД 3.3).
const STAGES := {
	"pre_prosthetic": "Допротезный этап",
	"learning": "Освоение протеза",
	"experienced": "Опытный",
}

var id := ""
var nickname := "Мастер"
## right / left — сторона, на которой стоят датчики.
var side := "right"
## hand / forearm / shoulder; пусто — не указано.
var amputation_level := ""
## Ключ STAGES. Пока стадию не указали — новичок: калибровка перед игрой не помешает.
var stage := "learning"
## Настройки доступности (ГДД 9.3).
var settings := {}
var created_unix := 0


## Новичок — допротезный этап или освоение протеза: сигнал ещё плывёт изо дня в день.
func is_novice() -> bool:
	return stage != "experienced"


## Быстрая калибровка при запуске: по стадии, если игрок или специалист не решили иначе
## (настройка calibrate_before_play, ГДД 9.3).
func calibrates_before_play() -> bool:
	return bool(settings.get("calibrate_before_play", is_novice()))


static func create(now_unix: int) -> PlayerProfile:
	var profile := PlayerProfile.new()
	profile.id = new_uuid()
	profile.created_unix = now_unix
	return profile


## Случайный UUID версии 4.
static func new_uuid() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	bytes[6] = (bytes[6] & 0x0f) | 0x40
	bytes[8] = (bytes[8] & 0x3f) | 0x80
	var hex := bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4), hex.substr(12, 4), hex.substr(16, 4), hex.substr(20, 12)]


func to_dict() -> Dictionary:
	return {
		"id": id,
		"nickname": nickname,
		"side": side,
		"amputation_level": amputation_level,
		"stage": stage,
		"settings": settings,
		"created_unix": created_unix,
	}


static func from_dict(data: Dictionary) -> PlayerProfile:
	var profile := PlayerProfile.new()
	profile.id = str(data.get("id", ""))
	profile.nickname = str(data.get("nickname", profile.nickname))
	profile.side = str(data.get("side", profile.side))
	profile.amputation_level = str(data.get("amputation_level", ""))
	var stage_data := str(data.get("stage", profile.stage))
	profile.stage = stage_data if STAGES.has(stage_data) else profile.stage
	var settings_data: Variant = data.get("settings", {})
	profile.settings = settings_data.duplicate(true) if settings_data is Dictionary else {}
	profile.created_unix = int(data.get("created_unix", 0))
	return profile
