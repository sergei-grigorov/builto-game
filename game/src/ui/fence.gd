class_name Fence
extends Control
## Шкала загрузки: на двух жердях встают дощечки, каждая прибита двумя гвоздями. Последняя ещё качается.

const N := 18
const DARK := Color("2e1a0c")  # как Kit.DARK: чужих имён тут нет, шкалу показывает и самая первая сцена, см. launch.gd

var value := 0.0:
	set(v):
		value = maxf(value, v)
		queue_redraw()
var _seen := 0.0


func _process(dt: float) -> void:
	# Растёт плавно, даже если готовность скачет.
	var was := _seen
	# Долгий кадр не роняет сразу пять дощечек, а короткий рывок готовности растягивается на полсекунды.
	_seen = move_toward(_seen, value, minf(dt, 0.05) * clampf((value - _seen) * 2.5, 0.03, 0.9))
	if was != _seen:
		queue_redraw()


static func _box(c: Color, r: int) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = c
	b.set_corner_radius_all(r)
	return b


func _draw() -> void:
	var w := size.x / N
	for y: float in [0.34, 0.72]:
		draw_style_box(_box(DARK, 4), Rect2(0, size.y * y - 2.0, size.x, 14))
		draw_style_box(_box(Color("8a5a30"), 3), Rect2(2, size.y * y, size.x - 4, 9))
	var full := _seen * N
	for i in N:
		var k := clampf(full - i, 0.0, 1.0)
		if k <= 0.0:
			break
		# Дощечка падает сверху и встаёт на место с лёгким наклоном.
		var tilt := (1.0 - k) * 0.35 + sin(i * 2.3) * 0.02
		var h := size.y * (0.90 + 0.06 * sin(i * 1.7))
		var at := Vector2((i + 0.5) * w, size.y - h * 0.5 - (1.0 - k) * 26.0)
		draw_set_transform(at, tilt)
		var r := Rect2(-w * 0.5 + 2.0, -h * 0.5 + 8.0, w - 4.0, h - 8.0)
		var c := Color("d9a866").lerp(Color("c08a4c"), 0.5 + 0.5 * sin(i * 3.1))
		var pts := PackedVector2Array([r.position, r.position + Vector2(r.size.x * 0.5, -8.0), Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
		draw_colored_polygon(pts, Color(c, k))
		for j in 3:
			var x := r.position.x + r.size.x * (0.25 + 0.25 * j)
			draw_line(Vector2(x, r.position.y + 10.0 + 9.0 * ((i + j) % 3)), Vector2(x, r.end.y - 8.0 - 11.0 * ((i * 2 + j) % 3)), Color(0.45, 0.28, 0.12, 0.35 * k), 2.0)
		pts.append(pts[0])
		draw_polyline(pts, Color(DARK, k), 2.5)
		if k >= 1.0:
			for y: float in [0.34, 0.72]:
				draw_rect(Rect2(-2.5, size.y * y - at.y + 1.0, 5, 5), DARK)
		draw_set_transform(Vector2.ZERO)
