class_name DirectLandmarkDraw
extends RefCounted
## Draws landmarks straight onto a Godot Image.
## Workaround for Godot 4.8: GDMP's MediaPipePacket.get() clashes with Object.get(),
## so the MediaPipe AnnotationOverlay output packet cannot be read back from GDScript.

static func draw(src: MediaPipeImage, multi: Array[MediaPipeNormalizedLandmarks], connections: PackedInt32Array, point_color := Color.RED, line_color := Color.GREEN) -> MediaPipeImage:
	var img: Image = src.image
	if img == null:
		return src
	img = img.duplicate()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var r := maxi(2, int(min(w, h) / 160.0))
	for lms in multi:
		var pts: Array[Vector2i] = []
		for lm in lms.landmarks:
			pts.append(Vector2i(int(lm.x * w), int(lm.y * h)))
		for i in range(0, connections.size() - 1, 2):
			var a := connections[i]
			var b := connections[i + 1]
			if a < pts.size() and b < pts.size():
				_line(img, pts[a], pts[b], line_color, maxi(1, r / 2))
		for p in pts:
			img.fill_rect(Rect2i(p.x - r, p.y - r, r * 2, r * 2).intersection(Rect2i(0, 0, w, h)), point_color)
	var out := MediaPipeImage.new()
	out.set_image(img)
	return out

static func _line(img: Image, a: Vector2i, b: Vector2i, c: Color, t: int) -> void:
	var steps := maxi(absi(b.x - a.x), absi(b.y - a.y))
	if steps == 0:
		return
	var rect := Rect2i(0, 0, img.get_width(), img.get_height())
	for s in steps + 1:
		var p := Vector2(a).lerp(Vector2(b), float(s) / steps)
		img.fill_rect(Rect2i(int(p.x) - t / 2, int(p.y) - t / 2, maxi(1, t), maxi(1, t)).intersection(rect), c)
