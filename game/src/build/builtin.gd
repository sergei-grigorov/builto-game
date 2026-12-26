class_name Builtin
## Встроенная мебель капитанской каюты: рундук-скамья под кормовыми окнами, конторка с приборами и посудный шкаф с бортиками,
## чтобы в качку ничего не упало. Всё прибито к набору. Одна деталь - одна сетка. data: {form: "joinery", kind, keel}.
## Деталь смотрит лицом в +z, спиной к борту; низ - на полу.

const SIZE: Dictionary = {"locker": Vector3(1.0, 0.46, 0.44), "desk": Vector3(0.92, 1.12, 0.52), "cupboard": Vector3(0.86, 1.72, 0.34)}


static func soup(s: Shaped.Soup, size: Vector3, d: Dictionary) -> void:
	match str(d.kind):
		"locker":
			_locker(s, size)
		"desk":
			_desk(s, size)
		"cupboard":
			_cupboard(s, size)


static func _bar(s: Shaped.Soup, a: Vector3, b: Vector3, side: Vector3, up: Vector3, col: Color, kind := 12.0) -> void:
	Shaped._beam(s, PackedVector3Array([a, b]), [side, side], [up, up], col, kind)


## Рундук: крышка-сиденье, спереди филёнки, поверх тонкий тюфяк.
static func _locker(s: Shaped.Soup, size: Vector3) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var n := maxi(1, roundi(size.x / 0.7))
	s.mark("wall")
	_bar(s, Vector3(-hx, -0.02, hz - 0.03), Vector3(hx, -0.02, hz - 0.03), Vector3(0, hy - 0.03, 0), Vector3(0, 0, 0.025), Shaped.BOARD)
	s.mark("rail")
	for i in n + 1:
		var x := lerpf(-hx + 0.035, hx - 0.035, float(i) / n)
		_bar(s, Vector3(x, -hy, hz - 0.01), Vector3(x, hy - 0.05, hz - 0.01), Vector3(0.035, 0, 0), Vector3(0, 0, 0.025), Shaped.DARK)
	_bar(s, Vector3(-hx, -hy + 0.05, hz - 0.01), Vector3(hx, -hy + 0.05, hz - 0.01), Vector3(0, 0.05, 0), Vector3(0, 0, 0.025), Shaped.DARK)
	s.mark("lid")
	_bar(s, Vector3(-hx, hy - 0.055, 0.02), Vector3(hx, hy - 0.055, 0.02), Vector3(0, 0, hz + 0.01), Vector3(0, 0.022, 0), Shaped.SAPWOOD)
	s.mark("pad")
	for i in n:
		var a := lerpf(-hx, hx, float(i) / n) + 0.02
		var b := lerpf(-hx, hx, (i + 1.0) / n) - 0.02
		_bar(s, Vector3(a, hy - 0.005, 0.0), Vector3(b, hy - 0.005, 0.0), Vector3(0, 0, hz - 0.03), Vector3(0, 0.034, 0), Color("a8483a"), 0.0)


## Конторка: ящики, покатая крышка, на ней бумаги, перо, над ней полочка с приборами: песочные часы, секстан, трубка.
static func _desk(s: Shaped.Soup, size: Vector3) -> void:
	var hx := size.x * 0.5
	var y0 := -size.y * 0.5
	var hz := size.z * 0.5
	var top := y0 + 0.78
	s.mark("wall")
	for e: float in [-1.0, 1.0]:
		_bar(s, Vector3((hx - 0.02) * e, y0, 0), Vector3((hx - 0.02) * e, top, 0), Vector3(0, 0, hz - 0.01), Vector3(0.022, 0, 0), Shaped.BOARD)
	for r in 3:
		s.mark("drawer:%d" % r)
		var y := y0 + 0.16 + r * 0.19
		_bar(s, Vector3(-hx + 0.04, y, hz - 0.05), Vector3(hx - 0.04, y, hz - 0.05), Vector3(0, 0.085, 0), Vector3(0, 0, 0.026), Shaped.BOARD.lightened(0.04 * (r % 2)))
		s.mark("ball")
		for e: float in [-0.45, 0.45]:
			Shaped.ball(s, Vector3(hx * e, y, hz - 0.01), Vector3(0.022, 0, 0), Vector3(0, 0.022, 0), Vector3(0, 0, 0.022), Shaped.GOLD, 16.0, 6)
	s.mark("lid")
	var tilt := Vector3(0, 0.09, -0.24).normalized()
	_bar(s, Vector3(-hx - 0.02, top, 0.03), Vector3(hx + 0.02, top, 0.03), tilt * (hz + 0.01), tilt.cross(Vector3.RIGHT) * 0.020, Shaped.DARK)
	var on := func(x: float, k: float, up: float) -> Vector3: return Vector3(x, top, 0.03) + tilt * k + tilt.cross(Vector3.RIGHT).normalized() * -up if tilt.cross(Vector3.RIGHT).y < 0.0 else Vector3(x, top, 0.03) + tilt * k + tilt.cross(Vector3.RIGHT).normalized() * up
	s.mark("paper")
	for q: Array in [[-0.14, 0.0, 0.15], [0.17, 0.03, 0.12]]:
		_bar(s, on.call(float(q[0]) - float(q[2]), q[1], 0.026), on.call(float(q[0]) + float(q[2]), q[1], 0.026), tilt * 0.11, Vector3(0, 0.004, 0), Color("f0dfb4"), 0.0)
	# Полочка на двух боковинах, спереди бортик.
	s.mark("rail")
	var y := y0 + 0.98
	for e: float in [-1.0, 1.0]:
		_bar(s, Vector3((hx - 0.03) * e, top, -hz + 0.07), Vector3((hx - 0.03) * e, y + 0.12, -hz + 0.07), Vector3(0, 0, 0.06), Vector3(0.016, 0, 0), Shaped.DARK)
	_bar(s, Vector3(-hx + 0.02, y, -hz + 0.07), Vector3(hx - 0.02, y, -hz + 0.07), Vector3(0, 0, 0.065), Vector3(0, 0.014, 0), Shaped.SAPWOOD)
	_bar(s, Vector3(-hx + 0.02, y + 0.07, -hz + 0.13), Vector3(hx - 0.02, y + 0.07, -hz + 0.13), Vector3(0, 0.010, 0), Vector3(0, 0, 0.010), Shaped.GOLD, 16.0)
	if s.far:
		return
	s.mark("tool")
	var g := Vector3(-0.26, y + 0.015, -hz + 0.06)
	Shaped.lathe(s, g, Vector3.UP, [[0.045, 0.0], [0.045, 0.014], [0.036, 0.02], [0.010, 0.065], [0.036, 0.11], [0.045, 0.116], [0.045, 0.13]], Color("d9c08a"), 0.0, 10)
	_bar(s, Vector3(-0.02, y + 0.045, -hz + 0.06), Vector3(0.20, y + 0.045, -hz + 0.06), Vector3(0, 0.026, 0), Vector3(0, 0, 0.026), Shaped.GOLD, 16.0)
	_bar(s, Vector3(0.20, y + 0.045, -hz + 0.06), Vector3(0.29, y + 0.045, -hz + 0.06), Vector3(0, 0.019, 0), Vector3(0, 0, 0.019), Shaped.DARK)


## Посудный шкаф: внизу дверцы, выше открытые полки с бортиками, на них тарелки, кружки и бутылки.
static func _cupboard(s: Shaped.Soup, size: Vector3) -> void:
	var hx := size.x * 0.5
	var y0 := -size.y * 0.5
	var y1 := size.y * 0.5
	var hz := size.z * 0.5
	s.mark("wall")
	for e: float in [-1.0, 1.0]:
		_bar(s, Vector3((hx - 0.02) * e, y0, 0), Vector3((hx - 0.02) * e, y1, 0), Vector3(0, 0, hz - 0.01), Vector3(0.022, 0, 0), Shaped.BOARD)
	_bar(s, Vector3(-hx + 0.02, 0, -hz + 0.02), Vector3(hx - 0.02, 0, -hz + 0.02), Vector3(0, y1 - 0.02, 0), Vector3(0, 0, 0.014), Shaped.BOARD.darkened(0.08))
	var mid := y0 + 0.72
	for e: float in [-1.0, 1.0]:
		s.mark("door:%d" % int(e))
		_bar(s, Vector3(hx * 0.48 * e, y0 + 0.05, hz - 0.03), Vector3(hx * 0.48 * e, mid - 0.03, hz - 0.03), Vector3(hx * 0.45, 0, 0), Vector3(0, 0, 0.022), Shaped.BOARD.lightened(0.05))
		s.mark("ball")
		Shaped.ball(s, Vector3(0.06 * e, y0 + 0.42, hz), Vector3(0.020, 0, 0), Vector3(0, 0.020, 0), Vector3(0, 0, 0.020), Shaped.GOLD, 16.0, 6)
	s.mark("rail")
	for y: float in [mid, mid + 0.32, mid + 0.62]:
		_bar(s, Vector3(-hx + 0.02, y, 0), Vector3(hx - 0.02, y, 0), Vector3(0, 0, hz - 0.02), Vector3(0, 0.016, 0), Shaped.SAPWOOD)
		_bar(s, Vector3(-hx + 0.02, y + 0.08, hz - 0.02), Vector3(hx - 0.02, y + 0.08, hz - 0.02), Vector3(0, 0.011, 0), Vector3(0, 0, 0.011), Shaped.DARK)
	_bar(s, Vector3(-hx - 0.03, y1, 0.01), Vector3(hx + 0.03, y1, 0.01), Vector3(0, 0, hz + 0.02), Vector3(0, 0.028, 0), Shaped.DARK)
	if s.far:
		return
	s.mark("ware")
	for i in 3:
		# Тарелки стоят ребром, прислонены к задней стенке.
		Shaped.ball(s, Vector3(lerpf(-0.24, 0.24, i / 2.0), mid + 0.33 + 0.10, -hz + 0.09), Vector3(0.095, 0, 0), Vector3(0, 0.092, 0.03), Vector3(0, -0.004, 0.014), Color("e8e4d6"), 0.0, 10)
	for i in 4:
		Shaped.lathe(s, Vector3(lerpf(-0.27, 0.27, i / 3.0), mid + 0.016, 0.02), Vector3.UP, [[0.036, 0.0], [0.040, 0.02], [0.034, 0.09], [0.040, 0.10]], Color("b9a27c"), 0.0, 8)
	for i in 3:
		Shaped.lathe(s, Vector3(lerpf(-0.2, 0.25, i / 2.0), mid + 0.636, 0.0), Vector3.UP, [[0.040, 0.0], [0.042, 0.10], [0.016, 0.15], [0.016, 0.20]], Color("3f6b4a") if i != 1 else Color("6b4a2c"), 0.0, 8)


static func shapes(size: Vector3, d: Dictionary) -> Array[Shape3D]:
	var out: Array[Shape3D] = []
	if str(d.kind) == "desk":
		out.append(Shaped._hull_of(Vector3(-size.x * 0.5, -0.17, 0), Vector3(size.x * 0.5, -0.17, 0), Vector3(0, size.y * 0.5 - 0.17, 0), Vector3(0, 0, size.z * 0.5)))
	else:
		out.append(Shaped._hull_of(Vector3(-size.x * 0.5, 0, 0), Vector3(size.x * 0.5, 0, 0), Vector3(0, size.y * 0.5, 0), Vector3(0, 0, size.z * 0.5)))
	return out


## Название для подсказки.
static func title(kind: String) -> String:
	return {"locker": Lang.t("Рундук-скамья"), "desk": Lang.t("Конторка"), "cupboard": Lang.t("Посудный шкаф")}.get(kind, "")
