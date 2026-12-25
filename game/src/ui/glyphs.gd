class_name Glyphs
## Рисованные значки действий, у каждого действия свой. Состояние переключателя видно на самом значке: «@tilt:45» - доска под таким
## углом, «@pose:3» - стоймя. Поле значка 28 на 28 точек, центр в нуле.


static func _bx(c: CanvasItem, p: Vector2, s: float, x: float, y: float, w: float, h: float, col: Color, r := 2.0) -> void:
	c.draw_style_box(Kit.box(col, r * s, 0), Rect2(p + Vector2(x, y) * s, Vector2(w, h) * s))


static func _rim(c: CanvasItem, p: Vector2, s: float, x: float, y: float, w: float, h: float, col: Color, r := 2.0, b := 2.4) -> void:
	c.draw_style_box(Kit.box(Color(0, 0, 0, 0), r * s, 0, maxf(1.0, b * s), col), Rect2(p + Vector2(x, y) * s, Vector2(w, h) * s))


static func _tip(c: CanvasItem, p: Vector2, s: float, x: float, y: float, a: float, col: Color, k := 6.0) -> void:
	var o := Vector2(x, y)
	var pts := []
	for q: Vector2 in [Vector2(k, 0), Vector2(-k * 0.7, -k * 0.95), Vector2(-k * 0.7, k * 0.95)]:
		var e := o + q.rotated(a)
		pts.append([e.x, e.y])
	Kit.shape(c, p, s, pts, col)


## Стрелка от точки к точке.
static func _arrow(c: CanvasItem, p: Vector2, s: float, from: Vector2, to: Vector2, col: Color, w := 3.6, k := 6.0) -> void:
	var d := (to - from).normalized()
	var e := to - d * k * 0.9
	Kit.line(c, p, s, [[from.x, from.y], [e.x, e.y]], w, col)
	_tip(c, p, s, to.x - d.x * k, to.y - d.y * k, d.angle(), col, k)


static func _plank(c: CanvasItem, p: Vector2, s: float, o: Vector2, a: float, w: float, h: float, col: Color) -> void:
	c.draw_set_transform(p + o * s, a)
	c.draw_style_box(Kit.box(col, 1.8 * s, 0), Rect2(Vector2(-w, -h) * 0.5 * s, Vector2(w, h) * s))
	c.draw_set_transform(Vector2.ZERO)


static func _flame(c: CanvasItem, p: Vector2, s: float, col: Color) -> void:
	Kit.shape(c, p, s, [[0, -14], [5, -7], [9, 0], [8.5, 7], [4, 12], [-4, 12], [-8.5, 7], [-9, 1], [-6, -4], [-4, 0], [-2, -6]], col)
	Kit.shape(c, p, s, [[0.5, 1], [4, 6], [3, 10], [-3, 10], [-4, 6]], Color("f6dcae"))


static func _slash(c: CanvasItem, p: Vector2, s: float, col: Color) -> void:
	Kit.line(c, p, s, [[-12, 12], [12, -12]], 6.4, Color("f0cf96"))
	Kit.line(c, p, s, [[-12, 12], [12, -12]], 3.2, col)


static func draw(c: CanvasItem, name: String, p: Vector2, s: float, col: Color) -> void:
	var n := name.get_slice(":", 0)
	var k := int(name.get_slice(":", 1)) if name.contains(":") else 0
	match n:
		"tilt":  # доска под нынешним углом, дуга от земли
			Kit.line(c, p, s, [[-13, 11], [13, 11]], 2.4, col)
			_plank(c, p, s, Vector2(0, 4 if k == 0 else -1), deg_to_rad(-k), 26, 6, col)
			if k != 0:
				c.draw_arc(p + Vector2(-11, 10) * s, 13.0 * s, -deg_to_rad(absf(k)), 0.0, 10, Color(col, 0.7), 1.8 * s, true)
			else:
				c.draw_arc(p + Vector2(0, 4) * s, 12.0 * s, -PI * 0.45, -PI * 0.12, 10, Color(col, 0.7), 2.0 * s, true)
				_tip(c, p, s, 11.5, 0.5, 1.9, Color(col, 0.7), 4.0)
		"pose":  # само, плашмя, на ребре, стоймя, стоймя боком, по склону
			Kit.line(c, p, s, [[-13, 12], [13, 12]], 2.4, col)
			match k:
				1: _bx(c, p, s, -13, 4.5, 26, 5, col)
				2:
					_bx(c, p, s, -13, -4, 26, 13.5, col)
				3: _bx(c, p, s, -5, -14, 10, 23.5, col)
				4: _bx(c, p, s, -2.4, -14, 4.8, 23.5, col)
				5:
					Kit.line(c, p, s, [[-13, 11], [13, -3]], 2.4, col)
					_plank(c, p, s, Vector2(-1, -1.5), -0.5, 24, 5.5, col)
				_:
					_rim(c, p, s, -13, -1, 26, 10, col)
					for x: float in [-6.0, 0.0, 6.0]:
						c.draw_circle(p + Vector2(x, -8) * s, 1.9 * s, col, true, -1.0, true)
		"snap":  # помощник, по соседям, свободно
			if k == 0:
				c.draw_arc(p + Vector2(0, -2) * s, 9.0 * s, 0.0, PI, 16, col, 5.4 * s, true)
				for x: float in [-9.0, 9.0]:
					Kit.line(c, p, s, [[x, -2], [x, -5]], 5.4, col)
					_bx(c, p, s, x - 2.9, -13, 5.8, 4.4, col, 1.0)
			elif k == 1:
				_bx(c, p, s, -13, -7, 12, 14, col)
				_rim(c, p, s, 1, -7, 12, 14, col)
			else:
				_bx(c, p, s, -4, -4, 8, 8, col)
				for a in 4:
					var d := Vector2.from_angle(a * PI * 0.5)
					_tip(c, p, s, d.x * 10.0, d.y * 10.0, d.angle(), col, 4.4)
		"mode":
			for y in 3:
				_plank(c, p, s, Vector2(-2, -8 + y * 8), 0.0, 20, 5, Color(col, 1.0 if y == 1 else 0.5))
			_tip(c, p, s, 12, 0, 0.0, col, 4.6)
		"open", "shut":  # створка настежь или в проёме
			_rim(c, p, s, -11, -14, 22, 28, col, 1.5, 2.6)
			if n == "open":
				Kit.shape(c, p, s, [[-9, -12], [3, -8], [3, 14], [-9, 12]], col)
				c.draw_circle(p + Vector2(0, 3) * s, 1.7 * s, Color("f0cf96"), true, -1.0, true)
			else:
				_bx(c, p, s, -8, -11, 16, 25, col, 1.0)
				c.draw_circle(p + Vector2(4.5, 2) * s, 1.9 * s, Color("f0cf96"), true, -1.0, true)
		"lock", "unlock":
			_bx(c, p, s, -10, -1, 20, 14, col, 3.0)
			c.draw_arc(p + Vector2(0 if n == "lock" else 5, -2) * s, 6.4 * s, PI, TAU, 14, col, 3.2 * s, true)
			c.draw_circle(p + Vector2(0, 5.5) * s, 2.3 * s, Color("f0cf96"), true, -1.0, true)
		"take":  # снять, забрать к себе
			_arrow(c, p, s, Vector2(0, 7), Vector2(0, -13), col)
			Kit.line(c, p, s, [[-11, 4], [-11, 12], [11, 12], [11, 4]], 3.2, col)
		"give":
			_arrow(c, p, s, Vector2(0, -13), Vector2(0, 7), col)
			Kit.line(c, p, s, [[-11, 4], [-11, 12], [11, 12], [11, 4]], 3.2, col)
		"lift":  # на плечо
			_plank(c, p, s, Vector2(0, -7), -0.12, 28, 7, col)
			_arrow(c, p, s, Vector2(0, 13), Vector2(0, -1), col, 3.4, 5.2)
		"break":  # трещина
			Kit.shape(c, p, s, [[-12, -11], [1, -11], [-3, -3], [2, 2], [-3, 11], [-12, 11]], col)
			Kit.shape(c, p, s, [[5, -11], [12, -11], [12, 11], [1, 11], [6, 2], [1, -3]], col)
		"apart":  # две половины врозь
			_bx(c, p, s, -5.5, -11, 4, 22, col, 1.0)
			_bx(c, p, s, 1.5, -11, 4, 22, col, 1.0)
			_tip(c, p, s, -11, 0, PI, col, 5.0)
			_tip(c, p, s, 11, 0, 0.0, col, 5.0)
		"fire":
			_flame(c, p, s, col)
		"snuff":
			_flame(c, p, s, col)
			_slash(c, p, s, col)
		"burn":  # вещь в огонь
			_flame(c, p + Vector2(0, 3) * s, s * 0.78, col)
			_arrow(c, p, s, Vector2(10, -14), Vector2(10, -2), col, 3.0, 5.0)
		"pot":  # в котёл
			Kit.shape(c, p, s, [[-12, 1], [12, 1], [10, 10], [5, 14], [-5, 14], [-10, 10]], col)
			Kit.line(c, p, s, [[-14, 0], [14, 0]], 3.0, col)
			_arrow(c, p, s, Vector2(0, -14), Vector2(0, -2), col, 3.4, 5.2)
		"douse":  # факел вниз головой
			_bx(c, p, s, -2.4, -14, 4.8, 15, col)
			Kit.shape(c, p, s, [[-6, 1], [6, 1], [4, 8], [-4, 8]], col)
			for x: float in [-8.0, 0.0, 8.0]:
				c.draw_circle(p + Vector2(x, 12) * s, 1.8 * s, col, true, -1.0, true)
		"rub":  # палочка стоймя в дощечке, вертится
			_bx(c, p, s, -13, 7, 26, 5.5, col)
			_bx(c, p, s, -2, -14, 4, 20, col)
			c.draw_arc(p + Vector2(0, -5) * s, 8.0 * s, -0.4, PI * 0.8, 14, col, 2.4 * s, true)
			_tip(c, p, s, 8, -9, -PI * 0.45, col, 4.4)
		"eat":  # надкушенное яблоко
			Kit.shape(c, p, s, [[-3, -6], [-9, -7], [-12.5, -1], [-10, 8], [-4, 13], [4, 13], [9, 9], [6, 6], [6, 2], [3, 0], [5, -6], [2, -7]], col)
			Kit.line(c, p, s, [[-1, -7], [2, -14]], 2.6, col)
		"feed":  # миска, корм сыплется
			Kit.shape(c, p, s, [[-13, 3], [13, 3], [8, 12], [-8, 12]], col)
			for q: Vector2 in [Vector2(-5, -2), Vector2(4, -4), Vector2(-1, -9), Vector2(6, -12)]:
				c.draw_circle(p + q * s, 2.2 * s, col, true, -1.0, true)
		"oar":  # весло и вода
			Kit.line(c, p, s, [[11, -14], [-3, 3]], 3.0, col)
			Kit.shape(c, p, s, [[-1, -2], [3, 2], [-6, 12], [-11, 7]], col)
			c.draw_polyline(_wave(p, s, 12.0), Color(col, 0.6), 2.2 * s, true)
		"pole":  # шест упёрся в дно, плот отходит
			Kit.line(c, p, s, [[9, -15], [-6, 11]], 3.6, col)
			c.draw_polyline(_wave(p + Vector2(0, 2) * s, s, 12.0), Color(col, 0.6), 2.2 * s, true)
			_arrow(c, p, s, Vector2(0, -1), Vector2(14, -1), col, 3.0, 5.0)
		"twig":  # переломленная ветка
			Kit.line(c, p, s, [[-14, 5], [-1, -4]], 4.0, col)
			Kit.line(c, p, s, [[3, -3], [14, 7]], 4.0, col)
			Kit.line(c, p, s, [[-8, 0], [-10, -8]], 2.6, col)
			Kit.line(c, p, s, [[1, -8], [1, -13]], 2.0, Color(col, 0.7))
			Kit.line(c, p, s, [[6, -8], [9, -12]], 2.0, Color(col, 0.7))
		"enter":  # внутрь, под навес
			Kit.line(c, p, s, [[-1, -12], [12, -12], [12, 12], [-1, 12]], 3.2, col)
			_arrow(c, p, s, Vector2(-14, 0), Vector2(6, 0), col)
		"climb":  # вверх по брёвнам
			for q: Vector2 in [Vector2(-9, 8), Vector2(0, 8), Vector2(9, 8)]:
				c.draw_circle(p + q * s, 4.2 * s, col, true, -1.0, true)
			_arrow(c, p, s, Vector2(0, 1), Vector2(0, -14), col)
		"cut":  # проём пунктиром в стене
			_rim(c, p, s, -13, -13, 26, 26, col, 1.0, 2.4)
			for y in 3:
				for x: float in [-5.5, 5.5]:
					Kit.line(c, p, s, [[x, -5 + y * 6.5], [x, -2 + y * 6.5]], 2.6, col)
			Kit.line(c, p, s, [[-5.5, -7], [5.5, -7]], 2.6, col)
		"chip":  # камень выскочил из кладки
			for q: Vector2 in [Vector2(-13, -11), Vector2(-13, 3), Vector2(-3, 3), Vector2(-3, -11)]:
				if q != Vector2(-3, -11):
					_bx(c, p, s, q.x, q.y, 8.5, 9, col, 1.5)
			_plank(c, p, s, Vector2(8, -6), 0.5, 9, 9, col)
		"reap":  # колос
			Kit.line(c, p, s, [[0, 14], [0, -8]], 2.4, col)
			for y in 3:
				for d: float in [-1.0, 1.0]:
					Kit.shape(c, p, s, [[0, -1 + y * -5], [d * 7, -6 + y * -5], [d * 5, -1 + y * -5]] if d > 0 else [[0, -1 + y * -5], [d * 5, -1 + y * -5], [d * 7, -6 + y * -5]], col)
		"yield":  # белый флаг
			Kit.line(c, p, s, [[-9, 14], [-9, -14]], 3.0, col)
			_rim(c, p, s, -8, -13, 20, 13, col, 1.0, 2.4)
		"knot":
			c.draw_arc(p + Vector2(-5, 0) * s, 6.0 * s, 0, TAU, 20, col, 3.2 * s, true)
			c.draw_arc(p + Vector2(5, 0) * s, 6.0 * s, 0, TAU, 20, col, 3.2 * s, true)
			Kit.line(c, p, s, [[-9, 5], [-14, 12]], 3.2, col)
			Kit.line(c, p, s, [[9, 5], [14, 12]], 3.2, col)
		"untie":
			c.draw_arc(p + Vector2(-6, -3) * s, 6.0 * s, PI * 0.3, PI * 1.9, 18, col, 3.2 * s, true)
			Kit.line(c, p, s, [[4, 8], [9, -1], [14, -9]], 3.2, col)
			Kit.line(c, p, s, [[-3, 2], [-12, 13]], 3.2, col)
		"tow":
			c.draw_arc(p + Vector2(-9, 5) * s, 5.0 * s, 0, TAU, 16, col, 3.0 * s, true)
			_arrow(c, p, s, Vector2(-4, 2), Vector2(14, -10), col, 3.0)
		"trim":  # торчит и отпилено
			_bx(c, p, s, -13, -4, 17, 9, col, 1.0)
			_rim(c, p, s, 7, -4, 7, 9, Color(col, 0.65), 1.0, 1.8)
			Kit.line(c, p, s, [[5.5, -13], [5.5, 13]], 2.0, col)
		"tip":
			Kit.shape(c, p, s, [[-13, -6], [4, -6], [13, 0], [4, 6], [-13, 6]], col)
			Kit.line(c, p, s, [[3, -13], [3, 13]], 2.0, Color("f0cf96"))
		"swap":
			_arrow(c, p, s, Vector2(-11, -5), Vector2(13, -5), col, 3.2, 5.4)
			_arrow(c, p, s, Vector2(11, 6), Vector2(-13, 6), col, 3.2, 5.4)
		"launch":  # вниз по скату в воду
			_arrow(c, p, s, Vector2(-9, -13), Vector2(4, 3), col)
			c.draw_polyline(_wave(p, s, 10.0), col, 3.0 * s, true)
		"bolt_shut":
			_bx(c, p, s, -13, -3.5, 26, 7, col)
		"fist":
			_bx(c, p, s, -9, -8, 19, 17, col, 5.0)
			for x in 3:
				Kit.line(c, p, s, [[-3.5 + x * 5, -7], [-3.5 + x * 5, 0]], 1.5, Color("f0cf96"))
			Kit.line(c, p, s, [[-12, 3], [-6, 5]], 5.0, col)
		"swing":
			c.draw_arc(p + Vector2(0, -12) * s, 21.0 * s, PI * 0.28, PI * 0.72, 16, Color(col, 0.6), 2.0 * s, true)
			Kit.line(c, p, s, [[0, -12], [8, 5]], 2.2, col)
			c.draw_circle(p + Vector2(8, 6) * s, 5.0 * s, col, true, -1.0, true)
		"left", "right", "forth", "back":
			var d := -1.0 if n in ["left", "back"] else 1.0
			_arrow(c, p, s, Vector2(-12 * d, 0), Vector2(14 * d, 0), col, 4.0, 7.0)
			if n in ["forth", "back"]:
				Kit.line(c, p, s, [[-12, 12], [12, 12]], 2.6, col)
		"away":
			_arrow(c, p, s, Vector2(-8, 8), Vector2(12, -12), col, 4.0, 7.0)
		"slack":  # канат провис
			c.draw_arc(p + Vector2(0, -8) * s, 12.0 * s, 0.1, PI - 0.1, 18, col, 3.2 * s, true)
			_tip(c, p, s, 0, 11, PI * 0.5, col, 5.0)
		"hoist":  # парус вверх
			Kit.shape(c, p, s, [[-11, 12], [-11, -12], [4, 12]], col)
			_arrow(c, p, s, Vector2(10, 12), Vector2(10, -12), col, 3.0, 5.4)
		"furl":
			Kit.shape(c, p, s, [[-11, 12], [-11, -4], [2, 12]], col)
			_arrow(c, p, s, Vector2(10, -12), Vector2(10, 12), col, 3.0, 5.4)
		"no":
			Kit.line(c, p, s, [[-9, -9], [9, 9]], 4.4, col)
			Kit.line(c, p, s, [[9, -9], [-9, 9]], 4.4, col)
		"stop":
			_bx(c, p, s, -10, -10, 20, 20, col, 3.0)
		"wait":
			c.draw_arc(p, 11.0 * s, 0, TAU, 28, col, 3.0 * s, true)
			Kit.line(c, p, s, [[0, -6], [0, 0], [5, 3]], 2.6, col)
		"forward":
			_tip(c, p, s, -5, 0, 0.0, col, 8.0)
			_tip(c, p, s, 6, 0, 0.0, col, 8.0)
		"row":  # целый ряд досок
			for x in 4:
				_bx(c, p, s, -14 + x * 7.4, -8, 5.8, 16, col, 1.0)
		"list":
			for y in 3:
				c.draw_circle(p + Vector2(-11, -8 + y * 8) * s, 2.2 * s, col, true, -1.0, true)
				Kit.line(c, p, s, [[-5, -8 + y * 8], [12, -8 + y * 8]], 3.0, col)
		"doors":
			for x: float in [-13.0, 1.5]:
				_rim(c, p, s, x, -10, 11.5, 21, col, 1.5, 2.4)
				c.draw_circle(p + Vector2(x + 8, 1) * s, 1.5 * s, col, true, -1.0, true)
		"side":
			_rim(c, p, s, -12, -8, 24, 16, Color(col, 0.6), 1.0, 2.0)
			_bx(c, p, s, 6, -6, 8, 12, col, 1.0)
		"rail":
			Kit.line(c, p, s, [[-13, -8], [13, -8]], 3.4, col)
			for x in 4:
				Kit.line(c, p, s, [[-10.5 + x * 7, -7], [-10.5 + x * 7, 10]], 2.4, col)
		"wide":
			Kit.line(c, p, s, [[-13, -9], [-13, 9]], 2.6, col)
			Kit.line(c, p, s, [[13, -9], [13, 9]], 2.6, col)
			_arrow(c, p, s, Vector2(0, 0), Vector2(11, 0), col, 2.8, 5.0)
			_arrow(c, p, s, Vector2(0, 0), Vector2(-11, 0), col, 2.8, 5.0)
		"shape":
			c.draw_arc(p + Vector2(0, 8) * s, 12.0 * s, PI, TAU, 20, col, 3.0 * s, true)
			Kit.line(c, p, s, [[-12, 8], [12, 8]], 3.0, col)
		"tiers":
			for y in 3:
				_bx(c, p, s, -5 - y * 3.4, -12 + y * 8.6, 10 + y * 6.8, 6.6, col, 1.0)
		"roof":
			Kit.shape(c, p, s, [[-14, 1], [0, -12], [14, 1]], col)
			_rim(c, p, s, -9, 2, 18, 10, col, 0.0, 2.4)
		"bend":
			c.draw_arc(p + Vector2(0, 12) * s, 17.0 * s, PI * 1.18, PI * 1.82, 18, col, 5.0 * s, true)
		"hull":
			c.draw_arc(p + Vector2(0, -8) * s, 12.5 * s, 0.0, PI, 22, col, 3.4 * s, true)
			Kit.line(c, p, s, [[-13, -8], [13, -8]], 2.4, col)
			Kit.line(c, p, s, [[0, 5], [0, 12]], 3.4, col)
		"stand":
			_rim(c, p, s, -8, -12, 16, 22, col, 3.0, 2.8)
			Kit.line(c, p, s, [[-8, -5], [8, -5]], 2.0, col)
			Kit.line(c, p, s, [[-8, 3], [8, 3]], 2.0, col)
			Kit.line(c, p, s, [[-13, 13], [13, 13]], 2.6, col)
		"house":
			Kit.shape(c, p, s, [[-13, 0], [0, -12], [13, 0]], col)
			_bx(c, p, s, -9, 0, 18, 12, col, 0.0)
			_bx(c, p, s, -2.6, 4, 5.2, 8, Color("f0cf96"), 0.0)
		"mast":
			Kit.line(c, p, s, [[0, 13], [0, -13]], 3.4, col)
			Kit.line(c, p, s, [[-11, -7], [11, -7]], 3.0, col)
			Kit.line(c, p, s, [[-11, -7], [0, 10], [11, -7]], 1.6, col)


static func _wave(p: Vector2, s: float, y: float) -> PackedVector2Array:
	var a := PackedVector2Array()
	for i in 17:
		a.append(p + Vector2(-14 + i * 1.75, y + sin(i * PI / 4.0) * 2.2) * s)
	return a
