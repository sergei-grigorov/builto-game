extends RefCounted
## Дома каталога издали: в каждом окне стекло, проём в стене есть и рама стоит в нём (w); под свесом кровли снизу доски, а не небо (r);
## дверь в модели дома - та же, что настоящая: филёнки, доски, петли и ручка на своих местах (d); кадры с улицы на средней дали (s). Груз и люди в лодках друг друга не задевают (b).

var T: Node
var keys: Array[String] = []


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 60.0)
	G.sky.time = 3.42
	for id: String in Houses.BOOK:
		keys.append(Houses.key_of(id, 0))
	var a := OS.get_cmdline_user_args()
	for c: String in a[3] if a.size() > 3 else "wrdsb":
		print("--- ", c)
		await call("_" + c)


## Грани модели: точки, нормали, цвета подряд по три.
static func _faces(m: Mesh) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] else PackedInt32Array(range((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()))
		for i in idx:
			v.append(a[Mesh.ARRAY_VERTEX][i])
			n.append(a[Mesh.ARRAY_NORMAL][i])
			c.append(a[Mesh.ARRAY_COLOR][i])
	return [v, n, c]


## Первая грань, повёрнутая к лучу лицом: [расстояние, цвет]. Изнанку не рисуют, сквозь неё видно дальше.
static func _hit(f: Array, from: Vector3, dir: Vector3, far: float) -> Array:
	var v: PackedVector3Array = f[0]
	var best := [far, Color.TRANSPARENT]
	for i in range(0, v.size(), 3):
		if dir.dot((f[1][i] as Vector3) + f[1][i + 1] + f[1][i + 2]) > -0.05:
			continue
		var p: Variant = Geometry3D.ray_intersects_triangle(from, dir, v[i], v[i + 1], v[i + 2])
		if p != null and from.distance_to(p) < float(best[0]):
			best = [from.distance_to(p), f[2][i]]
	return best


static func _like(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.05


func _w() -> void:
	for key in keys:
		var list := Quarter.pieces(key)
		var wins := list.filter(func(q: Array) -> bool: return q[0] == "window" and float((q[3] as Dictionary).get("out", 0)) != 0.0 and str((q[3] as Dictionary).get("lat", "")) != "slats")
		var deaf := 0  # проёма нет: в середине или у угла окна глухая стена
		for q: Array in wins:
			var s: Vector3 = q[2]
			for e: Vector2 in [Vector2.ZERO, Vector2(-0.42, -0.42), Vector2(0.42, 0.42), Vector2(-0.42, 0.42), Vector2(0.42, -0.42)]:
				var p: Vector3 = (q[1] as Transform3D) * Vector3(e.x * s.x, e.y * s.y, 0)
				if list.any(func(o: Array) -> bool:
					if not o[0] in ["plaster", "ashlar", "block", "adobe", "log", "plank", "brick"] or (o[3] as Dictionary).has("room"):
						return false
					var at: Vector3 = (o[1] as Transform3D).affine_inverse() * p
					var h: Vector3 = (o[2] as Vector3) * 0.5
					return absf(at.x) < h.x - 0.02 and absf(at.y) < h.y - 0.02 and absf(at.z) < h.z - 0.02):
					deaf += 1
					break
		var blind := [0, 0, 0]
		var model := Quarter.model(key)
		for k in 3:
			var f := _faces(model[[0, 1, 3][k]])
			for q: Array in wins:
				var out := (q[1] as Transform3D).basis.z.normalized() * signf(float(q[3].out))
				# Мимо переплёта: четверть стекла от середины.
				var seen := false
				for e: Vector2 in [Vector2(0.17, 0.21), Vector2(-0.19, -0.23), Vector2(0.23, -0.13), Vector2(-0.13, 0.27)]:
					var p: Vector3 = (q[1] as Transform3D) * Vector3(e.x * (q[2] as Vector3).x, e.y * (q[2] as Vector3).y, 0)
					var got := _hit(f, p + out * 0.75, -out, 1.4)
					seen = seen or _like(got[1], Sashes.GLASS) or _like(got[1], Sashes.GLASS.lightened(0.14)) or _like(got[1], Sashes.haze(q[3]))
				blind[k] += int(not seen)
		T.ok(deaf == 0 and blind == [0, 0, 0], "%s: окон %d, без проёма %d, стекла не видно на подробной, простой и дальней: %s" % [key, wins.size(), deaf, blind])


func _r() -> void:
	for key in keys:
		var list := Quarter.pieces(key)
		var size := Quarter.size_of(key) * 0.5
		var spots := []
		for q: Array in list:
			var t: Transform3D = q[1]
			if not Build.PATCH.has(q[0]) or (q[2] as Vector3).x * (q[2] as Vector3).z < 0.8 or absf(t.basis.y.y) > 0.97:
				continue
			# Точки у концов куска вдоль конька, за стеной дома.
			for e: float in [-1.0, 1.0]:
				for x: float in [-0.3, 0.3]:
					var p: Vector3 = t * Vector3(x * (q[2] as Vector3).x, 0, e * ((q[2] as Vector3).z * 0.5 - 0.12))
					if absf(p.x) > size.x + 0.12 or absf(p.z) > size.y + 0.12:
						spots.append(p)
		var open := [0, 0, 0]
		for k in 3:
			var f := _faces(Quarter.model(key)[[0, 1, 3][k]])
			for p: Vector3 in spots:
				open[k] += int(float(_hit(f, p - Vector3(0, 0.9, 0), Vector3.UP, 1.6)[0]) > 1.5)
		T.ok(open == [0, 0, 0], "%s: под свесом точек %d, сквозь видно небо: %s" % [key, spots.size(), open])


## Мимо дома пробегают раньше, чем он станет подробным, поэтому дверь модели обязана выглядеть настоящей: точка за точкой того же цвета.
func _d() -> void:
	for key in keys:
		var f := _faces(Quarter.model(key)[0])
		var off := 0
		var all := 0
		var most := 0
		for q: Array in Quarter.pieces(key).filter(func(o: Array) -> bool: return o[0] == "door" and float((o[3] as Dictionary).get("out", 0)) != 0.0):
			var x: Transform3D = q[1]
			var s: Vector3 = q[2]
			var side := signf(float(q[3].out))
			# Только грани у этой двери: весь дом перебирать на каждый луч долго.
			var back := x.affine_inverse()
			var near := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
			for i in range(0, (f[0] as PackedVector3Array).size(), 3):
				var o: Vector3 = back * ((f[0][i] as Vector3 + f[0][i + 1] + f[0][i + 2]) / 3.0)
				if absf(o.x) < s.x * 0.5 + 0.2 and absf(o.y) < s.y * 0.5 + 0.7 and o.z * side > 0.0 and o.z * side < 0.6:
					for k in 3:
						near[0].append(f[0][i + k])
						near[1].append(f[1][i + k])
						near[2].append(f[2][i + k])
			var own := PackedVector3Array()
			Quarter._pane(own, PackedVector3Array(), PackedColorArray(), PackedVector2Array(), q)
			most = maxi(most, own.size() / 3)
			var poly := PackedVector2Array()
			for e: Array in q[3].poly:
				poly.append(Vector2(e[0], e[1]))
			var real := _faces(Fitted._mold("door", q[3], poly, true, Vector3.ZERO)[1])
			for i in 9:
				for k in 17:
					var p := Vector3((i - 4) * 0.11 * s.x, (k - 8) * 0.058 * s.y, 0)
					var a := _hit(near, x * (p + Vector3(0, 0, side * 1.2)), x.basis * Vector3(0, 0, -side), 1.4)
					var b := _hit(real, p + Vector3(0, 0, side * 1.2), Vector3(0, 0, -side), 1.4)
					all += 1
					# Тень под свесом затемняет только прозрачность, цвет один и тот же.
					off += int(not _like(a[1], b[1]))
		T.ok(all == 0 or off < all * 0.04, "%s: дверь модели как настоящая, точек %d, не того цвета %d" % [key, all, off])
		T.ok(most <= 350, "%s: граней у двери с наличником %d, не больше 350" % [key, most])


func _s() -> void:
	var P := G.player
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var o: Vector3 = await Y._flat(T)
	P.set_physics_process(false)
	for i in keys.size():
		var nodes := []
		for k in 3:
			var m := MeshInstance3D.new()
			m.mesh = Quarter.model(keys[i])[[0, 1, 3][k]]
			m.material_override = Quarter._coat(m.mesh)
			G.folk.add_child(m)
			m.global_transform = Transform3D(Basis(Vector3.UP, 0.7), o + Vector3((k - 1) * 13.0, 0.4, -14.0))
			nodes.append(m)
		P.global_position = o + Vector3(0, 0.2, 10.0)
		P.reset_physics_interpolation()
		await T.aim(o + Vector3(0, 4.0, -14.0))
		await T.shot("pn_%s" % keys[i])
		for n: Node in nodes:
			n.queue_free()
	P.set_physics_process(true)


func _b() -> void:
	var seats := Rowing.seats(Rowing.base(), Dockside.trim_boat())
	var helm := Rowing.helm(seats)
	var bench: Array[Vector3] = Skiff._benches()
	T.ok(seats.any(func(a: Array) -> bool: return absf((a[0] as Vector3).z - bench[1].z) < 0.02 and absf((a[0] as Vector3).y - 0.10 - bench[1].y) < 0.02), "второй рыбак сидит на банке: %s" % bench[1])
	# Двое на вёслах, старший и пассажир напротив него: отрезок от спины до ступней.
	var men := [[seats[0][0], PI], [seats[1][0], PI], [helm[0], helm[1]], [Vector3(0.36, 0, (helm[0] as Vector3).z), PI * 0.5]]
	for id: String in ["log", "stone", "bread", "cloth"]:
		for i in 4:
			var root := Node3D.new()
			G.folk.add_child(root)
			Cargo.tied(root, [[id, 1]], i + 1, Cargo.MANNED)
			var bad := []
			for m: Node in root.get_children():
				if not m is MeshInstance3D or m == root.get_child(root.get_child_count() - 1):
					continue
				var box := (m as MeshInstance3D).transform * (m as MeshInstance3D).mesh.get_aabb()
				for k in men.size():
					var p := G.flat(men[k][0])
					var q := p + Vector2(-sin(float(men[k][1])), -cos(float(men[k][1]))) * (0.35 if k < 2 else 0.45)
					for u in 6:
						var x := p.lerp(q, u / 5.0)
						if Rect2(box.position.x, box.position.z, box.size.x, box.size.z).has_point(x):
							bad.append([k, snappedf(box.get_center().z, 0.01)])
							break
			T.ok(bad.is_empty(), "%s, мест груза %d: людей не задевает %s" % [id, i + 1, bad])
			root.queue_free()
