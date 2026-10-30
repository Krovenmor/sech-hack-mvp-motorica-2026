class_name MittenArt
extends RefCounted
## Общий арт Варежки: обрезаем прозрачные поля в памяти, исходный PNG не меняем.

const PATH := "res://assets/visuals/common/varezka_1.png"
static var _texture: Texture2D
static var _loaded := false


static func texture() -> Texture2D:
	if not _loaded:
		_loaded = true
		if ResourceLoader.exists(PATH):
			var source := load(PATH) as Texture2D
			var atlas := AtlasTexture.new()
			atlas.atlas = source
			atlas.region = source.get_image().get_used_rect()
			_texture = atlas
	return _texture


## Опора остаётся на месте при сжатии; B слегка расправляет ладонь.
static func draw(canvas: CanvasItem, foot: Vector2, height: float, close: float, open: float) -> void:
	var art := texture()
	var squeeze := clampf(close, 0.0, 1.0)
	var spread := clampf(open, 0.0, 1.0) * (1.0 - squeeze)
	if art != null:
		var size := art.get_size() * (height / art.get_height())
		size *= Vector2(1.0 + 0.1 * squeeze + 0.07 * spread, 1.0 - 0.16 * squeeze + 0.04 * spread)
		canvas.draw_texture_rect(art, Rect2(foot - Vector2(size.x / 2.0, size.y), size), false)
	else:
		var center := foot - Vector2(0, height * 0.25)
		Sketch.hand(canvas, center, close, open, Color("e76f51"), height / 230.0)
		Sketch.face(canvas, center, height * 0.16, &"happy")
