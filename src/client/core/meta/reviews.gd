class_name Reviews
extends RefCounted
## Отзывы клиентов на экране итогов (ГДД 5.4). Если прохождение не задалось и одна
## ошибка повторялась, отзыв — про неё; иначе — по оценке.

## Ошибка попадает в отзыв, если повторилась хотя бы столько раз.
const ERROR_MIN_COUNT := 2

## ключ оценки (RunResult.RATING_KEYS) → [текст]
var by_rating := {}
## ошибка → [текст]
var by_error := {}
var errors: Array[String] = []


func is_valid() -> bool:
	return errors.is_empty()


static func from_dict(data: Dictionary) -> Reviews:
	var reviews := Reviews.new()
	var rating: Variant = data.get("rating", {})
	var error: Variant = data.get("error", {})
	reviews.by_rating = rating if rating is Dictionary else {}
	reviews.by_error = error if error is Dictionary else {}
	for key: String in RunResult.RATING_KEYS:
		var texts: Variant = reviews.by_rating.get(key)
		if not (texts is Array) or texts.is_empty():
			reviews.errors.append("нет отзывов для оценки «%s»" % key)
	for key: String in reviews.by_error:
		if not CueResult.ERROR_LABELS.has(StringName(key)):
			reviews.errors.append("неизвестная ошибка «%s»" % key)
	return reviews


static func load_file(path: String) -> Reviews:
	var data: Variant = null
	if FileAccess.file_exists(path):
		data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (data is Dictionary):
		var broken := Reviews.new()
		broken.errors.append("%s: не удалось прочитать JSON" % path)
		return broken
	return from_dict(data)


func pick(run: RunResult, rng: RandomNumberGenerator) -> String:
	var rating := run.rating()
	if rating <= RunResult.Rating.OK:
		var error := top_error(run)
		if error != "" and by_error.has(error):
			return _choice(by_error[error], rng)
	return _choice(by_rating.get(RunResult.RATING_KEYS[rating], []), rng)


## Самая частая ошибка прохождения, если она повторилась ERROR_MIN_COUNT раз.
static func top_error(run: RunResult) -> String:
	var best := ""
	var best_count := ERROR_MIN_COUNT - 1
	var counts := run.error_counts()
	for error: StringName in counts:
		if counts[error] > best_count:
			best = str(error)
			best_count = counts[error]
	return best


static func _choice(texts: Variant, rng: RandomNumberGenerator) -> String:
	if not (texts is Array) or texts.is_empty():
		return ""
	return str(texts[rng.randi_range(0, texts.size() - 1)])
