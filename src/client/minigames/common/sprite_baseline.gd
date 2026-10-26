class_name SpriteBaseline
extends RefCounted
## Стыковка анимаций из разных листов: каждый лист приводится к масштабу опорной
## анимации и ставится «на пол» вровень с ней. Опора листа — нейтральная поза
## в его левой верхней ячейке (так договорились с художниками): по ней меряем
## рост персонажа, низ лап и центр. Листы с разной сеткой, полями и масштабом
## стыкуются без ручной подгонки.


## Анимация → {offset: Vector2, scale: float} для AnimatedSprite2D: scale умножает
## масштаб спрайта, offset (в пикселях кадра) ставит нейтральную позу листа на место
## нейтральной позы опорной анимации. Без изображений (headless) — пустой словарь.
static func fit(frames: SpriteFrames, reference: StringName) -> Dictionary:
	var neutral := {}
	var images := {}
	for animation in frames.get_animation_names():
		if frames.get_frame_count(animation) == 0:
			continue
		var pose: Variant = _neutral_pose(frames.get_frame_texture(animation, 0), images)
		if pose != null:
			neutral[animation] = pose
	var result := {}
	if not neutral.has(reference):
		return result
	var anchor: Rect2 = neutral[reference]
	for animation: StringName in neutral:
		var pose: Rect2 = neutral[animation]
		var scale := anchor.size.y / pose.size.y if pose.size.y > 0.0 else 1.0
		result[animation] = {"offset": _feet(anchor) / scale - _feet(pose), "scale": scale}
	return result


## Рамка непрозрачной части нейтральной позы листа, от центра ячейки.
static func _neutral_pose(texture: Texture2D, images: Dictionary) -> Variant:
	var sheet: Texture2D = texture
	var cell := Rect2i()
	if texture is AtlasTexture:
		sheet = (texture as AtlasTexture).atlas
		cell = Rect2i(Vector2i.ZERO, Vector2i((texture as AtlasTexture).region.size))
	if sheet == null:
		return null
	if not images.has(sheet):
		var image := sheet.get_image()
		if image != null and image.is_compressed():
			image = image.duplicate()
			image.decompress()
		images[sheet] = image
	var image: Image = images[sheet]
	if image == null:
		return null
	if cell.size == Vector2i.ZERO:
		cell = Rect2i(Vector2i.ZERO, image.get_size())
	var used := image.get_region(cell).get_used_rect()
	if used.size == Vector2i.ZERO:
		return null
	return Rect2(Vector2(used.position) - Vector2(cell.size) / 2.0, Vector2(used.size))


## Точка «лап»: центр по горизонтали, низ рамки.
static func _feet(pose: Rect2) -> Vector2:
	return Vector2(pose.get_center().x, pose.end.y)
