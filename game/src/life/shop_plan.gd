class_name ShopPlan
## Как выглядят лавки: прилавок под навесом, домик с окном-прилавком, большой каменный магазин с залом. Фасад смотрит в -z, как у
## всех домов деревни. Вывеска висит на кронштейне поперёк улицы: доска на цепочках, на ней лепной рисунок.

const DEPTH := 4.2  # глубина домика
const WIDTH := 5.4
const BIG := Vector2(8.6, 6.6)  # магазин


## Места в осях лавки: at - лавочник за прилавком, work - печь или верстак, way - дорога от улицы до прилавка, front - где стоит
## покупатель, door - перед входом, shelf - где лежит товар [место, поворот].
static func spots(size: int) -> Dictionary:
	match size:
		0:
			return {"at": Vector3(0, 0, 0.75), "work": Vector3(1.75, 0, 1.0), "way": [Vector3(-1.7, 0, 0.9)], "front": Vector3(0, 0, -1.55), "door": Vector3(-1.9, 0, -0.9),
				"shelf": _row(Vector3(0, 0.90, -0.42), 1.9, 5)}
		1:
			var z := -DEPTH * 0.5
			var list := _row(Vector3(0.80, 1.05, z - 0.30), 2.0, 5)
			list.append_array(_row(Vector3(0.4, 1.30, -z - 0.36), 3.2, 4))
			return {"at": Vector3(0.80, 0.06, z + 0.85), "work": Vector3(-1.45, 0.06, -z - 1.15), "way": [Vector3(-1.5, 0.0, z - 1.0), Vector3(-1.5, 0.06, z + 0.9)], "front": Vector3(0.80, 0, z - 1.35), "door": Vector3(-1.5, 0, z - 1.2), "shelf": list}
	var d := BIG.y * 0.5
	# Сперва лотки на улице, под навесами у окон: товар видно издали, и купить его можно не заходя.
	var out := _row(Vector3(-2.45, 0.74, -d - 0.47), 2.0, 3)
	out.append_array(_row(Vector3(2.55, 0.74, -d - 0.47), 2.0, 3))
	out.append_array(_row(Vector3(0.5, 1.14, 0.62), 4.4, 6))
	out.append_array(_row(Vector3(0.0, 1.45, d - 0.48), 5.6, 6))
	out.append_array(_row(Vector3(-2.7, 0.86, -1.5), 1.1, 2))
	out.append_array(_row(Vector3(2.8, 0.86, -1.5), 1.1, 2))
	return {"at": Vector3(0.5, 0.06, 1.55), "work": Vector3(-3.3, 0.06, 2.0), "way": [Vector3(-0.05, 0.0, -d - 1.0), Vector3(-0.05, 0.06, -d + 0.9), Vector3(-2.6, 0.06, 0.6), Vector3(-2.6, 0.06, 1.55)], "front": Vector3(0.5, 0.06, -0.35), "door": Vector3(-0.05, 0, -d - 1.3), "shelf": out, "more": _row(Vector3(0.0, 2.14, d - 0.48), 5.6, 7)}


static func _row(c: Vector3, l: float, n: int) -> Array:
	return range(n).map(func(i: int) -> Vector3: return c + Vector3(((i + 0.5) / n - 0.5) * l, 0, 0))


## Детали лавки. kind - food, craft, goods; size - 0 прилавок, 1 домик, 2 магазин.
static func drawing(kind: String, size: int, wall: String, roof: String) -> Array:
	match size:
		0:
			return _stall(kind)
		1:
			return _cabin(kind, wall, roof)
	return _big(kind)


static func _p(item: String, at: Vector3, size: Vector3, yaw := 0.0, data := {}) -> Array:
	return Blueprint._p(item, at, size, yaw, 0.0, data)


static func _post(at: Vector3, h: float, w := 0.12) -> Array:
	return ["beam", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), at + Vector3(0, h * 0.5 - 0.25, 0)), Vector3(h + 0.5, w, w), {}]


## Большая вывеска над дверью, плашмя к стене: лицо смотрит в -z. Посередине - чем торгуют, по бокам - что ещё найдёшь.
static func fascia_mesh(kind: String) -> String:
	var name := "p_fascia_" + kind
	if G.has_mesh(name):
		return name
	var s := Shaped.Soup.new()
	Props.plate(s, Vector3.ZERO, Vector3(0.95, 0.29, 0.035), Color("8a5a34"), 12.0)
	for e: float in [-1.0, 1.0]:
		Props.bar(s, Vector3(-0.97, 0.29 * e, 0), Vector3(0.97, 0.29 * e, 0), 0.05, 0.034, Color("5a3720"), 12.0)
		Props.bar(s, Vector3(0.95 * e, -0.30, 0), Vector3(0.95 * e, 0.30, 0), 0.05, 0.034, Color("5a3720"), 12.0)
	var side: Array = {"food": ["goods", "goods"], "craft": ["arms", "arms"]}.get(kind, ["food", "craft"])
	_art(s, side[0], Vector3(-0.62, 0.0, -0.045), -1.0)
	_art(s, kind, Vector3(-0.02, 0.0, -0.045), -1.0)
	_art(s, side[1], Vector3(0.58, 0.0, -0.045), -1.0)
	G.keep_mesh(name, G.sewn(Shaped._arrays(s)))
	return name


## Вывеска на кронштейне. at - где кронштейн упирается в стену, наружу - в -z.
static func board(kind: String, at: Vector3) -> Array:
	return ["plank", Transform3D(Basis(Vector3.UP, PI * 0.5), at + Vector3(0, 0, -0.68)), Vector3(1.36, 0.56, 0.08), {"shop": kind, "nail": true}]


static func _stall(kind: String) -> Array:
	var out := []
	for x: float in [-1.15, 1.15]:
		out.append(_post(Vector3(x, 0, -0.85), 2.05))
		out.append(_post(Vector3(x, 0, 0.95), 2.45))
	for z: float in [-0.85, 0.95]:
		out.append(_p("beam", Vector3(0, 2.02 if z < 0.0 else 2.42, z), Vector3(2.6, 0.1, 0.1)))
	out.append(["sailcloth", Transform3D(Basis(Vector3.RIGHT, -0.21), Vector3(0, 2.28, -0.05)), Vector3(2.9, 0.05, 2.5), {"paint": {"food": "c94f3a", "craft": "4f8f8a"}.get(kind, "e0a93c"), "awn": {"food": 0, "craft": 1}.get(kind, 2)}])
	out.append(_p("plank", Vector3(0, 0.84, -0.42), Vector3(2.1, 0.08, 0.72), 0.0, {"nail": true}))
	for x: float in [-0.92, 0.0, 0.92]:
		out.append(_p("plank", Vector3(x, 0.36, -0.42), Vector3(0.6, 0.88, 0.08), PI * 0.5))
	out.append(["plank", Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.46, -0.76)), Vector3(2.0, 0.05, 0.66), {"nail": true}])
	if kind == "craft":
		out.append(_p("anvil", Vector3(1.85, 0.32, 0.55), Vector3(0.6, 0.76, 0.42)))
	else:
		out.append(_p("barrel", Vector3(-0.75, 0.45, 1.2), Vector3(0.66, 0.9, 0.66)))
	out.append(["plank", Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(1.15, 1.86, -1.42)), Vector3(1.1, 0.5, 0.08), {"shop": kind, "nail": true}])
	return out


## Домик: дверь слева, справа широкое окно с прилавком под козырьком. Внутри полка с товаром и рабочий угол.
static func _cabin(kind: String, wall: String, roof: String) -> Array:
	var h := 2.52 if wall == "block" else 2.4
	var z := -DEPTH * 0.5
	var out := Blueprint._shell(wall, roof, WIDTH, DEPTH, h, 0).filter(func(q: Array) -> bool:
		var o := (q[1] as Transform3D).origin
		return not (absf(o.z - z) < 0.06 and o.y < h + 0.02))
	var log_ := float((Blueprint.S[wall] as Array)[2]) <= 0.0
	var ov := 0.22 if log_ else float((Blueprint.S[wall] as Array)[1]) * 0.5
	out.append_array(Blueprint._move(Blueprint._wall(wall, WIDTH + ov * 2.0, h, [[-2.0, -1.0, 0.0, 2.05], [-0.35, 1.95, 1.0, 2.0]], 0.0), Transform3D(Basis.IDENTITY, Vector3(0, 0, z))))
	out.append(Blueprint._out(Blueprint._fit("door", -1.5, 1.02, z, 0.98, 2.02, 0.0), -1))
	out.append(_p("plank", Vector3(0.80, 0.99, z - 0.22), Vector3(2.5, 0.07, 0.74), 0.0, {"nail": true}))
	for x: float in [-0.25, 1.85]:
		out.append(_post(Vector3(x, 0, z - 0.50), 0.95, 0.1))
		out.append(_post(Vector3(x - 0.12 + 0.24 * float(x > 0.0), 0, z - 1.35), 2.1, 0.1))
	out.append(["sailcloth", Transform3D(Basis(Vector3.RIGHT, -0.24), Vector3(0.80, 2.28, z - 0.82)), Vector3(2.7, 0.05, 1.4), {"paint": {"food": "c94f3a", "craft": "4f8f8a"}.get(kind, "e0a93c"), "awn": {"food": 0, "craft": 1}.get(kind, 2)}])
	out.append(board(kind, Vector3(-0.72, 2.62, z - ov)))
	if kind == "craft":
		out.append(board("arms", Vector3(WIDTH * 0.5 - 0.1, 2.62, z - ov)))
	# Полка у дальней стены, под ней тара; в левом углу рабочее место.
	out.append(_p("plank", Vector3(0.4, 1.24, -z - 0.36), Vector3(3.6, 0.06, 0.42), 0.0, {"nail": true}))
	for x: float in [-1.2, 0.4, 2.0]:
		out.append(_post(Vector3(x, 0, -z - 0.36), 1.2, 0.1))
	for i in 3:
		out.append(_p("barrel" if i != 1 else "chest", Vector3(0.0 + i * 0.85, 0.51 if i != 1 else 0.39, -z - 0.52), Vector3(0.66, 0.9, 0.66) if i != 1 else Vector3(0.92, 0.66, 0.54), i * 0.8 if i != 1 else 0.0))
	if kind == "craft":
		out.append(_p("anvil", Vector3(-1.5, 0.44, -z - 1.75), Vector3(0.6, 0.76, 0.42)))
		out.append(_p("workbench", Vector3(-1.75, 0.49, -z - 0.55), Vector3(1.4, 0.86, 0.7), PI))
	elif kind == "goods":
		out.append(_p("table", Vector3(-1.75, 0.44, -z - 0.6), Vector3(1.2, 0.76, 0.7)))
	out.append(Lamps.seat("lamp_tin", "hook", Vector3(-0.72, 2.1, z - ov), Vector3.FORWARD, 0.0, {"on": true}) if log_ else _p("lantern_wall", Vector3(-0.72, 1.95, z - ov - 0.12), Vector3(0.14, 0.4, 0.26), 0.0, {"on": true}))
	return out


## Каменный магазин: зал, длинный прилавок поперёк, за ним полки в два яруса, столы с товаром у окон.
static func _big(kind: String) -> Array:
	var h := 2.88
	var d := BIG.y * 0.5
	var wall := 0.17
	var out := Blueprint._shell("block", "tiles", BIG.x, BIG.y, h, 1).filter(func(q: Array) -> bool:
		var o := (q[1] as Transform3D).origin
		return not (absf(o.z + d) < 0.06 and o.y < h + 0.02) and not (q[0] == "lantern_wall" and o.z < -d))
	# Фасад свой: дверь посередине, по сторонам широкие витрины под навесом, над дверью вывеска.
	var glass := [[-3.55, -1.35], [1.45, 3.65]]
	out.append_array(Blueprint._move(Blueprint._wall("block", BIG.x + wall * 2.0, h, [[-0.55, 0.45, 0.0, 2.05], [glass[0][0], glass[0][1], 0.8, 2.05], [glass[1][0], glass[1][1], 0.8, 2.05]], 0.0), Transform3D(Basis.IDENTITY, Vector3(0, 0, -d))))
	out.append(Blueprint._out(Blueprint._fit("door", -0.05, 1.02, -d, 0.98, 2.02, 0.0), -1))
	var hue: String = {"food": "c94f3a", "craft": "4f8f8a"}.get(kind, "e0a93c")
	for g: Array in glass:
		var c := (float(g[0]) + float(g[1])) * 0.5
		for e: float in [-0.55, 0.55]:
			out.append(Blueprint._fit("window", c + e, 1.44, -d, 1.09, 1.42, 0.0))
		out.append(_p("plank", Vector3(c, 0.70, -d - wall - 0.29), Vector3(2.2, 0.06, 0.54), 0.0, {"nail": true}))
		for e: float in [-1.0, 1.0]:
			out.append(_post(Vector3(c + e, 0, -d - wall - 0.48), 0.67, 0.08))
		out.append(["sailcloth", Transform3D(Basis(Vector3.RIGHT, -0.32), Vector3(c, 2.20, -d - wall - 0.50)), Vector3(2.5, 0.05, 1.1), {"paint": hue, "awn": {"food": 0, "craft": 1}.get(kind, 2), "nail": true}])
	out.append(["plank", Transform3D(Basis.IDENTITY, Vector3(-0.05, 2.54, -d - wall - 0.05)), Vector3(1.9, 0.6, 0.08), {"shop": kind, "flat": true, "nail": true}])
	out.append(board(kind, Vector3(-1.15, 2.72, -d - 0.17)))
	out.append(board("arms" if kind == "craft" else "goods" if kind == "food" else "food" if kind == "goods" else kind, Vector3(2.9, 2.72, -d - 0.17)))
	for i in 5:
		out.append(["beam", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(-1.9 + i * 1.2, 0.56, 0.62)), Vector3(1.0, 0.12, 0.12), {}])
	for i in 2:
		out.append(["plank", Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.5, 0.31 + i * 0.49, 0.53)), Vector3(5.0, 0.05, 0.5), {}])
	out.append(_p("plank", Vector3(0.5, 1.09, 0.62), Vector3(5.2, 0.08, 0.66), 0.0, {"nail": true}))
	for y: float in [0.62, 1.40, 2.10]:
		out.append(_p("plank", Vector3(0.0, y, d - 0.48), Vector3(6.2, 0.06, 0.44), 0.0, {"nail": true}))
	for x: float in [-3.0, -1.0, 1.0, 3.0]:
		out.append(_post(Vector3(x, 0.06, d - 0.48), 2.3, 0.1))
	for x: float in [-2.7, 2.8]:
		out.append(_p("table", Vector3(x, 0.44, -1.5), Vector3(1.4, 0.76, 0.8)))
	for i in 3:
		out.append(_p(["barrel", "chest", "barrel"][i], Vector3(3.6, 0.51 if i != 1 else 0.39, -0.4 + i * 0.85), Vector3(0.66, 0.9, 0.66) if i != 1 else Vector3(0.92, 0.66, 0.54), i * 0.8))
	if kind == "craft":
		out.append(_p("anvil", Vector3(-3.3, 0.44, 1.1), Vector3(0.6, 0.76, 0.42)))
	out.append(_p("workbench", Vector3(-3.55, 0.49, d - 0.75), Vector3(1.4, 0.86, 0.7), PI))
	out.append(_p("beam", Vector3(0.0, h - 0.12, 0), Vector3(BIG.y - 0.2, 0.2, 0.2), PI * 0.5))
	out.append(Lamps.seat("chandelier_wheel", "hang", Vector3(0.0, h - 0.22, -0.6), Vector3.FORWARD, 0.06, {"on": true}))
	out.append(_p("lantern_wall", Vector3(1.0, 1.95, -d - 0.29), Vector3(0.14, 0.4, 0.26), 0.0, {"on": true}))
	return out


# --- вывески


## Сетка вывески: x - наружу от стены (стена на -0,68), рисунок с обеих сторон доски.
static func sign_mesh(kind: String) -> String:
	var name := "p_sign_" + kind
	if G.has_mesh(name):
		return name
	var s := Shaped.Soup.new()
	var iron := Color("3e3a44")
	# Кронштейн с завитком и две цепочки.
	Props.bar(s, Vector3(-0.68, 0.46, 0), Vector3(0.66, 0.46, 0), 0.028, 0.028, iron, 0.0)
	Props.bar(s, Vector3(-0.68, 0.62, 0), Vector3(-0.68, 0.22, 0), 0.05, 0.022, iron, 0.0)
	Props.cord(s, PackedVector3Array([Vector3(-0.67, 0.26, 0), Vector3(-0.44, 0.27, 0), Vector3(-0.26, 0.34, 0), Vector3(-0.20, 0.45, 0)]), 0.022, iron)
	Shaped.ball(s, Vector3(0.68, 0.46, 0), Vector3(0.045, 0, 0), Vector3(0, 0.045, 0), Vector3(0, 0, 0.045), iron)
	for x: float in [-0.22, 0.44]:
		for i in 3:
			var y := 0.43 - i * 0.055
			Props.hoop(s, Vector3(x, y - 0.02, 0), Vector3(1, 0, 0) if i % 2 else Vector3(0, 0, 1), 0.026, 0.009, iron, 0.0, 8)
	# Доска: пухлая, с тёмной каймой.
	var c := Vector3(0.11, -0.02, 0)
	Props.plate(s, c, Vector3(0.46, 0.28, 0.035), Color("8a5a34"), 12.0)
	for e: float in [-1.0, 1.0]:
		Props.bar(s, c + Vector3(-0.47, 0.28 * e, 0), c + Vector3(0.47, 0.28 * e, 0), 0.05, 0.032, Color("5a3720"), 12.0)
		Props.bar(s, c + Vector3(0.46 * e, -0.29, 0), c + Vector3(0.46 * e, 0.29, 0), 0.05, 0.032, Color("5a3720"), 12.0)
	for e: float in [-1.0, 1.0]:
		_art(s, kind, c + Vector3(0, 0, 0.045 * e), e)
	G.keep_mesh(name, G.sewn(Shaped._arrays(s)))
	return name


static func _egg(s: Shaped.Soup, at: Vector3, r: Vector3, col: Color, turn := 0.0) -> void:
	var b := Basis(Vector3(0, 0, 1), turn)
	Shaped.ball(s, at, b.x * r.x, b.y * r.y, b.z * r.z, col)


## Лепной рисунок: окорок и каравай, молот на наковальне, лук со стрелой, мешок.
static func _art(s: Shaped.Soup, kind: String, o: Vector3, e: float) -> void:
	var at := func(x: float, y: float) -> Vector3: return o + Vector3(x, y, 0)
	match kind:
		"food":
			_egg(s, at.call(-0.16, 0.05), Vector3(0.17, 0.125, 0.05), Color("b5583f"), 0.5)
			_egg(s, at.call(-0.20, 0.03) + Vector3(0, 0, 0.018 * e), Vector3(0.10, 0.07, 0.045), Color("d98a6a"), 0.5)
			Props.bar(s, at.call(-0.04, 0.12), at.call(0.07, 0.18), 0.022, 0.022, Color("f2e8d4"))
			for q: Vector2 in [Vector2(0.08, 0.205), Vector2(0.10, 0.170)]:
				_egg(s, at.call(q.x, q.y), Vector3(0.030, 0.026, 0.026), Color("f2e8d4"))
			_egg(s, at.call(0.17, -0.09), Vector3(0.21, 0.115, 0.055), Color("d39a4e"))
			for x: float in [0.07, 0.17, 0.27]:
				Props.bar(s, at.call(x - 0.03, -0.045) + Vector3(0, 0, 0.050 * e), at.call(x + 0.03, -0.12) + Vector3(0, 0, 0.050 * e), 0.012, 0.012, Color("f0d29a"))
		"craft":
			var iron := Color("4a4a55")
			Props.bar(s, at.call(-0.20, -0.05), at.call(0.22, -0.05), 0.045, 0.05, iron)
			Props.bar(s, at.call(0.20, -0.04), at.call(0.33, -0.01), 0.030, 0.026, iron)
			Props.bar(s, at.call(0.0, -0.08), at.call(0.0, -0.17), 0.04, 0.075, iron)
			Props.bar(s, at.call(-0.14, -0.19), at.call(0.14, -0.19), 0.045, 0.03, iron)
			Props.bar(s, at.call(-0.30, 0.02), at.call(0.04, 0.17), 0.022, 0.022, Color("c9945a"))
			Props.bar(s, at.call(0.00, 0.07), at.call(-0.045, 0.21) + Vector3(0.10, 0.02, 0), 0.05, 0.05, Color("8d8f9b"))
		"arms":
			var arc := PackedVector3Array()
			for i in 11:
				var a := lerpf(-1.05, 1.05, i / 10.0)
				arc.append(at.call(-0.20 + cos(a) * 0.24, sin(a) * 0.235))
			Props.cord(s, arc, 0.022, Color("a8703a"))
			Props.bar(s, arc[0], arc[-1], 0.007, 0.007, Color("f4ead2"))
			Props.bar(s, at.call(-0.30, 0.0), at.call(0.30, 0.0), 0.013, 0.013, Color("e3c48e"))
			Props.bar(s, at.call(0.27, 0.0), at.call(0.36, 0.0), 0.035, 0.02, Color("8d8f9b"))
			for y: float in [-0.028, 0.028]:
				Props.bar(s, at.call(-0.33, y * 1.7), at.call(-0.24, y * 0.4), 0.016, 0.012, Color("c94f3a"))
		_:
			_egg(s, at.call(0.0, -0.06), Vector3(0.20, 0.155, 0.055), Color("d8b98a"))
			_egg(s, at.call(0.0, 0.075), Vector3(0.095, 0.05, 0.045), Color("d8b98a"))
			Props.bar(s, at.call(-0.075, 0.095), at.call(0.075, 0.095), 0.016, 0.045, Color("a8432f"))
			for x: float in [-0.07, 0.0, 0.07]:
				_egg(s, at.call(x, 0.155), Vector3(0.045, 0.055, 0.035), Color("e6cda2"), -x * 4.0)
