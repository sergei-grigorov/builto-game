extends RefCounted
## Круглая башня-галерея и балкон на всю корму. Буквы: s - галеон: две башни у кормы, вход, балкон, борт без дыр;
## p - ют верхней палубы и бак; b - бриг и трап на площадку; w - балкон во всю корму поверх галереи; h - судно отряда на берегу:
## руками игрока, запись, спуск; f - на плаву.

var Y: RefCounted
var P: Player


func run(t: Node, seed_v: int) -> void:
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.42
	P = G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "spbwhf"
	var c: Vector3 = await Y._flat(t)
	if only.contains("s"):
		await _stern(t, c)
	if only.contains("p"):
		await _poop(t, c)
	if only.contains("b"):
		await _brig(t, c)
	if only.contains("w"):
		await _whole(t, c)
	if only.contains("h"):
		await _home(t, c)
	if only.contains("f"):
		await _afloat(t)


# --- помощники


func _spawn(t: Node, name: String, at: Vector3) -> Vehicle:
	var L := float(Shipwright.PLANS[name].l)
	var v := Shipwright.spawn(name, Transform3D(Basis(Vector3.UP, 0.6), at + Vector3(0, L * 0.05 + 0.6, 0)), 3)
	# Стоит на подпорках, как вытащенное на берег: одного freeze мало, судно само его снимает, и на неровной земле оно валилось бы и ползло.
	v.held = true
	v.freeze = true
	await t.sec(0.3)
	return v


## Высота настила по чертежу: 1 - верхний, 2 - под ним и так далее.
static func _y(name: String, i := 1) -> float:
	return float(Shipwright.PLANS[name].decks[-i])


func _gone(t: Node, v: Vehicle) -> void:
	P.set_physics_process(false)
	P.global_position += Vector3(0, 30, 0)
	P.deck = null
	v.lost = true
	v.queue_free()
	await t.sec(0.3)


func _keel(v: Vehicle) -> Build.Piece:
	for p in v.parts:
		if p.data.get("form", "") == "keel":
			return v.piece_at(v.shape_owner_get_shape_index(p.owner_id, 0))
	return null


func _ship(v: Vehicle) -> Yard.Ship:
	Yard.touch()
	return Yard.ship_of(_keel(v))


func _all(v: Vehicle, form: String) -> Array:
	return v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == form)


## Поставить башню, как это делает отряд: снять мешающее, добавить деталь, сообщить верфи.
func _tower(v: Vehicle, o: Dictionary) -> Build.Piece:
	var s := _ship(v)
	var r := Turret.plan(s, o)
	if not r.has("data"):
		print("    нет: ", r.get("bad", ""))
		return null
	for p in Turret.blocks(s, r):
		Yard.drop(p, v)
	v.attach("plank", r.xf, r.size, r.data)
	var p: Build.Piece = v.parts[-1]
	Yard.placed("plank", r.data, _keel(v))
	return p


## Точка башни в мире: ярус, вдоль судна, над полом, наружу.
func _pt(v: Vehicle, p: Build.Piece, x: float, y: float, q: float) -> Vector3:
	return v.global_transform * p.xf * Turret._at(p.data, x, y, q)


## Проход в борту: q - насколько он наружу от середины башни.
func _gate(p: Build.Piece, i: int) -> Dictionary:
	var g: Dictionary = p.data.gates[i].duplicate()
	g.q = float(g.p[1]) * float(p.data.side)
	return g


## Идти к точке: true - дошёл.
func _walk(t: Node, to: Vector3, limit := 9.0, near := 0.45) -> bool:
	P.set_physics_process(true)
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < limit * 1000.0:
		var d := to - P.global_position
		d.y = 0.0
		if d.length() < near:
			break
		P.yaw = atan2(-d.x, -d.z)
		P.pitch = 0.0
		P.stick = Vector2(0, -1)
		P.energy = 100.0
		P.health = 100.0
		await t.get_tree().physics_frame
	P.stick = Vector2.ZERO
	await t.sec(0.3)
	var e := to - P.global_position
	return Vector2(e.x, e.z).length() < near + 0.25 and absf(e.y) < 0.6


func _stand(t: Node, at: Vector3) -> void:
	P.set_physics_process(false)
	P.global_position = at + Vector3(0, 0.15, 0)
	P.velocity = Vector3.ZERO
	P.reset_physics_interpolation()
	await t.get_tree().physics_frame
	P.set_physics_process(true)
	await t.sec(0.5)


## Сколько лучей изнутри судна уходит наружу, не встретив борта: в полосе height у башни. Борт меряем до и после.
func _leaks(v: Vehicle, s: Yard.Ship, side: float, x0: float, x1: float, y0: float, y1: float) -> Array:
	var out := []
	var b := Turret.Flank.new(s, side, x0 - 2.0, x1 + 2.0)
	var space := v.get_world_3d().direct_space_state
	for i in 40:
		for k in 24:
			var x := lerpf(x0, x1, (i + 0.5) / 40.0)
			var y := lerpf(y0, y1, (k + 0.5) / 24.0)
			var w := b.edge(x, y)
			var q := PhysicsRayQueryParameters3D.create(s.xf * Vector3(x, y + Shaped.KEEL.x * 0.5, (w - 0.33) * side), s.xf * Vector3(x, y + Shaped.KEEL.x * 0.5, (w + 0.10) * side), G.LAYER_VEHICLE)
			q.hit_from_inside = true
			if space.intersect_ray(q).is_empty():
				out.append(Vector2(x, y))
	return out


func _swing(v: Vehicle, form: String, key: String, y: float) -> void:
	for p: Build.Piece in _all(v, form):
		if absf(float(p.data.y) - y) < 0.1 and form == "turret":
			for l: Dictionary in Turret.leaves(p.data):
				if str(l.id).begins_with(key):
					Turret.swing(_ship(v), p, l.id)
					return


# --- проверки


func _stern(t: Node, c: Vector3) -> void:
	var v := await _spawn(t, "galleon", c)
	var s := _ship(v)
	var low := _y("galleon", 3)
	var before := _leaks(v, s, 1.0, -11.9, -7.0, low - 1.0, low + 4.0).size()
	var skins := _all(v, "skin").size()
	var chests := v.parts.filter(func(q: Build.Piece) -> bool: return q.item == "chest").size()
	var gaps0: float = Yard.gaps(s)[-1]
	var p := _tower(v, {"side": 1, "x": -12.0, "y": low, "r": 1.1, "tiers": 2, "roof": "dome", "doors": 1, "walk": {"n": 1, "tier": 1}})
	var p2 := _tower(v, {"side": -1, "x": -12.0, "y": low, "r": 1.1, "tiers": 2, "roof": "cone", "doors": 0})
	t.ok(p != null and p2 != null and _all(v, "turret").size() == 2, "у кормы две башни, с обоих бортов")
	t.ok(not p.data.has("again"), "обрезки досок вернулись на место: обшивки было %d, стало %d" % [skins, _all(v, "skin").size()])
	s = _ship(v)
	t.ok(Turret.blocks(s, Turret.of(s, _all(v, "turret")[0])).is_empty(), "после установки ничего не мешает")
	await t.sec(0.6)
	var after := _leaks(v, s, 1.0, -11.9, -7.0, low - 1.0, low + 4.0)
	# Проход каждого яруса закрыт дверью, поэтому щелей не прибавилось.
	t.ok(after.size() <= before + 6, "борт вокруг прохода закрыт: лучей наружу было %d, стало %d" % [before, after.size()])
	if after.size() > before + 6:
		print("    ", after.slice(0, 30))
	t.ok(absf(float(Yard.gaps(s)[-1]) - gaps0) < 0.03, "проход в башню не считается дырой: обшито %.3f, было %.3f" % [Yard.gaps(s)[-1], gaps0])
	# Доску в проход не предлагают.
	var g := _gate(p2, 0)
	var gx := float(p2.data.x) + float(g.p[0])
	var i := Yard._segment(s, gx)
	var into := 0
	for j in s.rows() + 20:
		var r := Yard.skin_at(s, i, -1.0, j, gx)
		if not r.is_empty() and float(r.data.at[0]) < gx and float(r.data.at[1]) > gx:
			into += 1
	t.ok(into == 0, "проход не зашивают обратно")
	await Y._look(t, _pt(v, p, 0, 1.5, 0.4), s.xf.basis * Vector3(-6.0, 1.6, 6.0), "tu_stern")
	await Y._look(t, _pt(v, p, 0, 1.5, 0.4), s.xf.basis * Vector3(2.0, 1.0, 7.0), "tu_side")
	await Y._look(t, s.xf * Vector3(-12.0, low + 1.8, 0), s.xf.basis * Vector3(-9.0, 2.0, 0.6), "tu_back")
	await Y._look(t, _pt(v, p, 0, -0.4, 0.3), s.xf.basis * Vector3(-2.4, -1.4, 3.2), "tu_below")
	# Вход: открытый проход с левого борта.
	var in_ := _pt(v, p2, float(g.p[0]) + 0.3, 0.0, float(g.q) - 1.6)
	await _stand(t, in_)
	await t.aim(_pt(v, p2, float(g.p[0]), 1.2, 0.3))
	await t.shot("tu_inside")
	t.ok(await _walk(t, _pt(v, p2, float(g.p[0]) * 0.5, 0.0, 0.25)), "через открытый проход входят в башню")
	var y := (s.xf.affine_inverse() * P.global_position).y - 0.15 - low
	t.ok(absf(y) < 0.12, "пол башни вровень с палубой: %.2f" % y)
	await t.shot("tu_room")
	t.ok(await _walk(t, in_), "и выходят обратно")
	# Мебель каюты, что стояла на подходе к двери, отодвинули, но не потеряли.
	t.ok(v.parts.filter(func(q: Build.Piece) -> bool: return q.item == "chest").size() == chests and chests > 0, "сундуки каюты целы: %d" % chests)
	# Дверь с правого борта: закрытая держит, открытая пускает.
	g = _gate(p, 0)
	in_ = _pt(v, p, float(g.p[0]) + 0.2, 0.0, float(g.q) - 1.7)
	await _stand(t, in_)
	t.ok(not await _walk(t, _pt(v, p, float(g.p[0]) * 0.5, 0.0, 0.25), 3.0), "закрытая дверь не пускает")
	await _stand(t, in_)
	t.hold("")
	await t.aim(_pt(v, p, float(g.p[0]), 1.1, float(g.q)))
	print("    ", t.names())
	t.ok(await t.do("Открыть"), "дверь открывается")
	p = _all(v, "turret").filter(func(q: Build.Piece) -> bool: return int(q.data.side) == 1)[0]
	await t.sec(0.4)
	await t.shot("tu_door")
	t.ok(await _walk(t, _pt(v, p, float(g.p[0]) * 0.5, 0.0, 0.25)), "через открытую дверь входят")
	# Второй ярус: дверь, выход на балкон, перила держат.
	_swing(v, "turret", "g1", low)
	p = _all(v, "turret").filter(func(q: Build.Piece) -> bool: return int(q.data.side) == 1)[0]
	var way: Dictionary = {}
	for l: Dictionary in Turret.leaves(p.data):
		if str(l.id).begins_with("x"):
			way = l
	t.ok(not way.is_empty(), "на балкон есть выход")
	Turret.swing(_ship(v), p, way.id)
	p = _all(v, "turret").filter(func(q: Build.Piece) -> bool: return int(q.data.side) == 1)[0]
	await t.sec(0.4)
	g = _gate(p, 1)
	var T: Dictionary = p.data.st[1]
	await _stand(t, _pt(v, p, float(g.p[0]) + 0.2, float(T.v), float(g.q) - 1.6))
	t.ok(await _walk(t, _pt(v, p, lerpf(T.c[0], T.c[2], 0.42), float(T.v), lerpf(T.c[1], T.c[3], 0.42))), "вход на втором ярусе")
	var w: Vector3 = v.global_transform * p.xf * ((way.p as Vector3) + (way.to as Vector3) * 0.42)
	t.ok(await _walk(t, w, 6.0, 0.3), "с яруса выходят на балкон")
	await t.aim(w + (v.global_basis * (way.to as Vector3)) * 3.0)
	await t.shot("tu_walk")
	var out := v.global_basis * (way.to as Vector3)
	for k in 5:
		var dir := out.rotated(Vector3.UP, (k - 2) * 0.5)
		P.yaw = atan2(-dir.x, -dir.z)
		P.stick = Vector2(0, -1)
		P.want_run = true
		await t.sec(0.9)
	P.stick = Vector2.ZERO
	P.want_run = false
	y = (s.xf.affine_inverse() * P.global_position).y - 0.15 - low - float(T.v)
	t.ok(absf(y) < 0.2, "перила держат, с балкона не падают: %.2f" % y)
	P.set_physics_process(false)
	var walk := _pt(v, p, float(T.c[0]), float(T.v) + 0.9, float(T.c[1]) + 1.2)
	await Y._look(t, walk, s.xf.basis * Vector3(-3.0, 1.4, 4.0), "tu_balcony")
	# Запись и загрузка судна с башней.
	var d: Dictionary = JSON.parse_string(JSON.stringify(v.save()))
	var forms: int = v.solids().size()
	var many := {}
	for q in v.parts:
		var k := "%s %s" % [q.item, q.data.get("form", "")]
		if q.owner_id >= 0:
			many[k] = int(many.get(k, 0)) + v.shape_owner_get_shape_count(q.owner_id)
	await _gone(t, v)
	var had: int = G.game.vehicles.get_child_count()
	Vehicle.restore(d)
	var u: Vehicle = G.game.vehicles.get_child(had)
	await t.sec(0.5)
	t.ok(_all(u, "turret").size() == 2 and u.solids().size() == forms, "после загрузки башни на месте: форм %d из %d" % [u.solids().size(), forms])
	if u.solids().size() != forms:
		for q in u.parts:
			var k := "%s %s" % [q.item, q.data.get("form", "")]
			if q.owner_id >= 0:
				many[k] = int(many.get(k, 0)) - u.shape_owner_get_shape_count(q.owner_id)
		print("    разница: ", many.keys().filter(func(k: String) -> bool: return many[k] != 0).map(func(k: String) -> String: return "%s %d" % [k, many[k]]))
	p = _all(u, "turret").filter(func(q: Build.Piece) -> bool: return int(q.data.side) == 1)[0]
	g = _gate(p, 0)
	await _stand(t, _pt(u, p, float(g.p[0]) + 0.2, 0.0, float(g.q) - 1.7))
	t.ok(await _walk(t, _pt(u, p, float(g.p[0]) * 0.5, 0.0, 0.25)), "и дверь осталась открытой")
	# Переделка: другой верх и другая дверь борта не трогают.
	var planks := _all(u, "skin").size()
	Turret.remake(_ship(u), p, {"roof": "deck", "doors": 2})
	p = _all(u, "turret").filter(func(q: Build.Piece) -> bool: return int(q.data.side) == 1)[0]
	t.ok(p.data.roof == "deck" and int(p.data.doors) == 2 and _all(u, "skin").size() == planks and p.data.has("walk"), "верх и двери меняются, борт и балкон прежние")
	# Снять.
	s = _ship(u)
	p = _all(u, "turret")[0]
	u._free_part(p)
	Yard.touch()
	t.ok(_all(u, "turret").size() == 1, "башня снимается")
	await _gone(t, u)


func _poop(t: Node, c: Vector3) -> void:
	var v := await _spawn(t, "galleon", c)
	var put_ := v.global_transform
	var p := _tower(v, {"side": 1, "x": -12.0, "y": _y("galleon", 1), "r": 1.0, "tiers": 1, "roof": "dome", "doors": 1})
	var q := _tower(v, {"side": 1, "x": 7.0, "y": _y("galleon", 2), "r": 0.9, "tiers": 1, "roof": "cone", "doors": 0})
	var m := _tower(v, {"side": -1, "x": -4.6, "y": _y("galleon", 3), "r": 1.0, "tiers": 1, "roof": "deck", "doors": 1})
	t.ok(p != null, "башня на верхней палубе юта")
	t.ok(q != null, "башня на баке")
	t.ok(m != null, "башня у миделя")
	await t.sec(0.5)
	var s := _ship(v)
	for b: Array in [[p, "юте", "tu_poop"], [q, "баке", "tu_bow"]]:
		if b[0] == null:
			continue
		var d: Dictionary = b[0].data
		if int(d.doors) > 0:
			Turret.swing(_ship(v), b[0], Turret.leaves(d)[0].id)
			b[0] = _all(v, "turret").filter(func(o: Build.Piece) -> bool: return absf(float(o.data.x) - float(d.x)) < 0.1 and absf(float(o.data.y) - float(d.y)) < 0.1)[0]
		await Y._look(t, _pt(v, b[0], 0, 1.0, 0), s.xf.basis * Vector3(4.0 if b[1] == "баке" else -4.0, 1.4, 5.0), b[2] + "1")
		await Y._look(t, _pt(v, b[0], 0, 1.0, 0), s.xf.basis * Vector3(1.5, 1.2, -4.0), b[2] + "2")
		await _stand(t, _pt(v, b[0], 0.0, 0.0, -2.1))
		var from := P.global_position
		var in_: bool = await _walk(t, _pt(v, b[0], 0.0, 0.0, 0.1))
		if not in_:
			var inv := (v.global_transform * (b[0].xf as Transform3D)).affine_inverse()
			var way := (_pt(v, b[0], 0.0, 0.0, 0.1) - P.global_position) * Vector3(1, 0, 1)
			print("    не вошёл: ставили %s, стоит %s, середина %s, пол %.2f, проходы %s" % [(inv * from).snappedf(0.01), (inv * P.global_position).snappedf(0.01), (inv * _pt(v, b[0], 0.0, 0.0, 0.0)).snappedf(0.01), float(b[0].data.y), b[0].data.gates])
			for h: float in [0.1, 0.4, 0.8, 1.2, 1.6]:
				var o := P.global_position + Vector3(0, h, 0)
				for w: Vector3 in [way.normalized(), way.normalized().rotated(Vector3.UP, 0.6), way.normalized().rotated(Vector3.UP, -0.6)]:
					var hit := G.ray(o, o + w * 0.9, G.SOLID, [P.get_rid()])
					if not hit.is_empty():
						var at: Vector3 = v.global_transform.affine_inverse() * (hit.position as Vector3)
						var by := v.parts.filter(func(q: Build.Piece) -> bool: return q.owner_id >= 0 and hit.collider == v and v.shape_find_owner(int(hit.shape)) == q.owner_id)
						print("      на %.1f м упёрся в %s, в осях судна %s" % [h, "%s %s" % [by[0].item, by[0].data.get("form", "")] if not by.is_empty() else str(hit.collider), at.snappedf(0.01)])
		t.ok(in_, "в башню на %s входят с палубы" % b[1])
		# Пока ходит внутри, под ногами её пол. Вход открыт: вышел наружу и влез на перила - это уже не её пол.
		var y := 0.0
		var steps := 0
		var out := ""
		for k in 4:
			P.yaw = k * PI * 0.5
			P.stick = Vector2(0, -1)
			for n in 10:
				await t.sec(0.05)
				var o := (v.global_transform * (b[0].xf as Transform3D)).affine_inverse() * (P.global_position - _pt(v, b[0], 0.0, 0.0, 0.0) + v.global_transform * (b[0].xf as Transform3D).origin)
				var h := (s.xf.affine_inverse() * P.global_position).y - 0.15 - float(b[0].data.y)
				if Vector2(o.x, o.z).length() < float(b[0].data.r):
					steps += 1
					y = h if absf(h) > absf(y) else y
				elif out == "":
					out = "вышел на %s, выше пола на %.2f" % [Vector2(o.x, o.z).snappedf(0.01), h]
		P.stick = Vector2.ZERO
		t.ok(steps > 5 and absf(y) < 0.2, "стоишь на её полу: %.2f, внутри %d раз, %s" % [y, steps, out if out != "" else "наружу не выходил"])
	if m:
		await Y._look(t, _pt(v, m, 0, 1.0, 0), s.xf.basis * Vector3(-4.0, 1.8, -5.0), "tu_mid")
	t.ok(v.global_transform.origin.distance_to(put_.origin) < 0.05 and v.global_basis.y.dot(put_.basis.y) > 0.999, "судно стоит, где поставили: сдвиг %.2f м, наклон %.3f" % [v.global_transform.origin.distance_to(put_.origin), v.global_basis.y.dot(put_.basis.y)])
	if q:
		await _old(t, v, q)
	await _gone(t, v)
	await _brink(t, c)


## Башня из прежней записи: пояс передней стены бака под ней цел и загораживает вход. После загрузки он вырезан, башня помнит целый, а
## вторая загрузка ничего уже не меняет.
func _old(t: Node, v: Vehicle, q: Build.Piece) -> void:
	q = _all(v, "turret").filter(func(o: Build.Piece) -> bool: return float(o.data.x) > 0.0)[0]
	var whole: Array = q.data.get("whole", [])
	t.ok(whole.size() == 1, "башня помнит целый пояс бака: %d" % whole.size())
	if whole.is_empty():
		return
	var w: Dictionary = whole[0]
	for p in _belts(v, int(w.data.row)):
		Yard.drop(p, v)
	Yard.touch()
	v.attach(w.item, _ship(v).xf * G.arr_xf(w.xf).orthonormalized(), G.vec(w.size), (w.data as Dictionary).duplicate(true))
	q.data.erase("whole")
	Yard.touch()
	var d: Dictionary = JSON.parse_string(JSON.stringify(v.save()))
	P.set_physics_process(false)
	P.global_position += Vector3(0, 30, 0)
	P.deck = null
	v.global_position.y += 60.0
	var parts := 0
	for k in 3:
		var had: int = G.game.vehicles.get_child_count()
		Vehicle.restore(d)
		var u: Vehicle = G.game.vehicles.get_child(had)
		u.held = true
		u.freeze = true
		await t.sec(0.5)
		var b: Build.Piece = _all(u, "turret").filter(func(o: Build.Piece) -> bool: return float(o.data.x) > 0.0)[0]
		var n := _belts(u, int(w.data.row)).size()
		t.ok(n > 1 and (b.data.get("whole", []) as Array).size() == 1 and (k == 0 or u.parts.size() == parts), "загрузка %d: пояс разрезан на %d, целый записан %d раз, деталей %d" % [k + 1, n, (b.data.get("whole", []) as Array).size(), u.parts.size()])
		parts = u.parts.size()
		if k == 2:
			# Сняли после всех загрузок: пояс один и целый, обрезков нет.
			Turret.gone(b)
			u._free_part(b)
			Yard.touch()
			var left := _belts(u, int(w.data.row))
			t.ok(left.size() == 1 and absf(float(left[0].data.at[0]) - float(w.data.at[0])) < 0.02 and absf(float(left[0].data.at[1]) - float(w.data.at[1])) < 0.02, "башню сняли: пояс снова один и целый, кусков %d" % left.size())
		if k == 0:
			await _stand(t, _pt(u, b, 0.0, 0.0, -2.1))
			t.ok(await _walk(t, _pt(u, b, 0.0, 0.0, 0.1)), "в башню из прежней записи входят")
		d = JSON.parse_string(JSON.stringify(u.save()))
		await _gone(t, u)
	v.global_position.y -= 60.0


func _belts(v: Vehicle, row: int) -> Array:
	return v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "skin" and int(p.data.get("row", 0)) == row)


## У самого края бака палуба кончается дугой: башня туда не встаёт, а подвигается к корме, и вход в неё есть. Подвинуть некуда - говорят почему.
func _brink(t: Node, c: Vector3) -> void:
	for x: float in [8.0, 9.0, 10.0]:
		var v := await _spawn(t, "galleon", c)
		var q := _tower(v, {"side": 1, "x": x, "y": _y("galleon", 2), "r": 0.9, "tiers": 1, "roof": "cone", "doors": 0})
		if q == null:
			var r := Turret.plan(_ship(v), {"side": 1, "x": x, "y": _y("galleon", 2), "r": 0.9, "tiers": 1, "roof": "cone", "doors": 0})
			t.ok(str(r.get("bad", "")) != "", "башня у края бака, %.0f м: не встала, причина «%s»" % [x, r.get("bad", "")])
		else:
			await t.sec(0.5)
			await _stand(t, _pt(v, q, 0.0, 0.0, -2.1))
			t.ok(await _walk(t, _pt(v, q, 0.0, 0.0, 0.1)), "башня у края бака, %.0f м: встала на %.2f, входят с палубы" % [x, float(q.data.x)])
		await _gone(t, v)


func _brig(t: Node, c: Vector3) -> void:
	var v := await _spawn(t, "brig", c)
	var low := _y("brig")
	var p := _tower(v, {"side": 1, "x": -8.5, "y": low, "r": 1.0, "tiers": 1, "roof": "deck", "doors": 0})
	var q := _tower(v, {"side": -1, "x": -8.5, "y": low, "r": 1.0, "tiers": 1, "roof": "dome", "doors": 1})
	t.ok(p != null and q != null, "на бриге башни по обоим углам кормы")
	var s := _ship(v)
	await t.sec(0.4)
	await Y._look(t, _pt(v, p, 0, 1.2, 0), s.xf.basis * Vector3(-5.0, 1.8, 4.6), "tu_brig1")
	await Y._look(t, _pt(v, p, 0, 1.2, 0), s.xf.basis * Vector3(3.2, 2.4, -3.2), "tu_brig2")
	# По трапу на площадку.
	var l: Array = p.data.climb[0]
	await _stand(t, _pt(v, p, 0.0, 0.0, -1.9))
	t.ok(await _walk(t, _pt(v, p, 0.05, 0.0, -0.25)), "вход с палубы открыт")
	t.ok(_all(v, "rib").any(func(b: Build.Piece) -> bool: return b.data.has("nip")), "шпангоут посреди башни подрезан вровень с палубой")
	await _walk(t, _pt(v, p, float(l[0]) + 0.42, 0.0, float(l[1])), 3.0, 0.25)
	P.pitch = 0.3
	print("    у трапа: ", p.xf.affine_inverse() * (v.global_transform.affine_inverse() * P.global_position), " трап ", l, " опор ", v.climbs.size(), " ", Climb.find(P.global_position + Vector3(0, 0.9, 0)).keys())
	var to := _pt(v, p, float(l[0]) - 0.5, 0.0, float(l[1]))
	var from := Time.get_ticks_msec()
	var top := 0.0
	while Time.get_ticks_msec() - from < 12000 and top < float(p.data.v) - 0.1:
		var d := to - P.global_position
		P.yaw = atan2(-d.x, -d.z)
		P.stick = Vector2(0, -1)
		P.energy = 100.0
		await t.get_tree().physics_frame
		top = (s.xf.affine_inverse() * P.global_position).y - 0.15 - low
	await t.sec(0.4)
	P.stick = Vector2.ZERO
	await t.sec(0.5)
	top = (s.xf.affine_inverse() * P.global_position).y - 0.15 - low
	t.ok(absf(top - float(p.data.v)) < 0.25, "по трапу поднялись на площадку: %.2f из %.2f" % [top, p.data.v])
	await t.shot("tu_top")
	for k in 6:
		P.yaw = k * TAU / 6.0
		P.stick = Vector2(0, -1)
		await t.sec(0.5)
	P.stick = Vector2.ZERO
	top = (s.xf.affine_inverse() * P.global_position).y - 0.15 - low
	t.ok(top > -0.3, "с площадки за борт не падают: %.2f" % top)
	await _gone(t, v)


func _whole(t: Node, c: Vector3) -> void:
	var v := await _spawn(t, "galleon", c)
	var s := _ship(v)
	var low := _y("galleon", 3)
	var r := Balcony.whole(s, low, {"n": 3, "where": "even"})
	t.ok(r.has("data") and r.data.get("over", false), "балкон на всю корму поверх галереи: " + str(r.get("why", r.get("bad", ""))))
	v.attach("plank", r.xf, r.size, r.data)
	Yard.placed("plank", r.data, _keel(v))
	var gal: Build.Piece = null
	var over: Build.Piece = null
	for p: Build.Piece in _all(v, "balcony"):
		if absf(float(p.data.y) - low) < 0.1 and p.data.has("walls"):
			gal = p
		if p.data.get("over", false):
			over = p
	t.ok(gal != null and over != null, "галерея осталась, балкон снаружи неё")
	var ways: Array = range((gal.data.walls as Array).size()).filter(func(i: int) -> bool: return gal.data.walls[i][2] == "exit")
	# Просили три, но у самых углов кормы двери не ставят: их столько, сколько обещано, и все в ровных пролётах.
	var flat := Balcony._straight_bays(gal)
	t.ok(ways.size() >= 2 and ways.size() == (r.data.exits as Array).size() and ways.all(func(i: int) -> bool: return i in flat), "в стене галереи выходы, где есть место: %s из ровных %s" % [ways, flat])
	s = _ship(v)
	t.ok(not Balcony.whole(s, low, {}).has("data"), "второй такой же не вешают")
	await t.sec(0.4)
	await Y._look(t, s.xf * Vector3(-12.6, low + 1.0, 0), s.xf.basis * Vector3(-7.0, 2.0, 6.0), "tu_whole")
	await Y._look(t, s.xf * Vector3(-12.6, low + 0.6, 2.0), s.xf.basis * Vector3(-3.0, 1.2, 4.6), "tu_whole2")
	# Из каюты через галерею на балкон.
	var i: int = ways[1]
	var g := Balcony._way(gal.data, i)
	var gx: Transform3D = v.global_transform * gal.xf
	var in_ := gx * ((g.p as Vector3) - (g.to as Vector3) * 0.55)
	await _stand(t, in_)
	t.hold("")
	await t.aim(gx * ((g.p as Vector3) + Vector3(0, 1.0, 0)))
	print("    ", t.names())
	t.ok(await t.do("Открыть"), "выход открывается")
	await t.sec(0.3)
	t.ok(await _walk(t, gx * ((g.p as Vector3) + (g.to as Vector3) * 0.40), 6.0, 0.3), "и выводит на балкон")
	P.pitch = -0.1
	await t.shot("tu_whole3")
	for k in 5:
		var dir := (gx.basis * (g.to as Vector3)).rotated(Vector3.UP, (k - 2) * 0.5)
		P.yaw = atan2(-dir.x, -dir.z)
		P.stick = Vector2(0, -1)
		P.want_run = true
		await t.sec(0.9)
	P.stick = Vector2.ZERO
	P.want_run = false
	var y := (s.xf.affine_inverse() * P.global_position).y - 0.15 - low
	t.ok(absf(y) < 0.2, "перила балкона держат: %.2f" % y)
	P.set_physics_process(false)
	# Сняли балкон - выходы снова окна.
	over = _all(v, "balcony").filter(func(p: Build.Piece) -> bool: return p.data.get("over", false))[0]
	await _stand(t, in_)
	P.acts._dismantle(v.piece_at(v.shape_owner_get_shape_index(over.owner_id, 0)))
	await t.sec(0.3)
	var open := _all(v, "balcony").filter(func(p: Build.Piece) -> bool: return p.data.has("walls") and (p.data.walls as Array).any(func(w: Array) -> bool: return w[2] == "exit"))
	t.ok(open.is_empty() and not _all(v, "balcony").any(func(p: Build.Piece) -> bool: return p.data.get("over", false)), "балкон снят, выходы застеклены")
	await _gone(t, v)
	# Кеч: закрытой галереи нет, двери - сквозь борт.
	v = await _spawn(t, "ketch", c)
	s = _ship(v)
	r = Balcony.whole(s, _y("ketch"), {"n": 2, "where": "sides"})
	t.ok(r.has("data") and not r.data.has("over") and (r.data.doors as Array).size() == 2, "на судне без галереи - балкон с двумя дверями в борту")
	v.attach("plank", r.xf, r.size, r.data)
	Yard.placed("plank", r.data, _keel(v))
	await t.sec(0.3)
	s = _ship(v)
	var b: Build.Piece = _all(v, "balcony")[0]
	var door: Dictionary = b.data.doors[0]
	door.open = true
	Yard.replace(b, v, b.data.duplicate(true))
	b = _all(v, "balcony")[0]
	await t.sec(0.3)
	await Y._look(t, s.xf * Vector3(-6.4, _y("ketch") + 1.15, 0), s.xf.basis * Vector3(-4.0, 1.8, 5.0), "tu_whole4")
	var bx: Transform3D = v.global_transform * b.xf
	var n := Vector3(door.x[1], 0, -float(door.x[0]))
	await _stand(t, bx * (Vector3(door.p[0], 0, door.p[1]) + n * 0.4))
	# У кеча вся корма под вантами бизани. Проверяем дверь, а не ванты: за них хватаются, если идти прямо на них.
	v.climbs = v.climbs.filter(func(q_: Build.Piece) -> bool: return q_.data.get("form", "") != "net")
	var in_ok := await _walk(t, bx * (Vector3(door.p[0], 0, door.p[1]) - n * 0.9))
	if not in_ok:
		var me := s.xf.affine_inverse() * P.global_position
		print("    стоит ", me.snappedf(0.01), " дверь ", (s.xf.affine_inverse() * bx * Vector3(door.p[0], 0, door.p[1])).snappedf(0.01), " внутрь ", (s.xf.basis.inverse() * bx.basis * -n).snappedf(0.01), " настилы ", Draft.levels(s))
	t.ok(in_ok, "через дверь с балкона входят в каюту")
	await _gone(t, v)


## Судно отряда на стапеле: детали лежат в постройках, а не на судне.
func _home(t: Node, c: Vector3) -> void:
	var at := Transform3D(Basis(Vector3.UP, 0.4), c + Vector3(0, 1.0, 0))
	var kp: Build.Piece = null
	for p: Build.Piece in Shipwright.parts("ketch", 2):
		var id := G.build.add(p.item, at * p.xf, p.size, p.data.merged({"legs": 0.9}) if p.item == "keel" else p.data, true)
		if p.item == "keel":
			kp = G.build.parts[id]
	await t.sec(2.0)
	var count := func(form: String) -> int: return G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == form).size()
	Yard.touch()
	var s := Yard.ship_of(kp)
	t.ok(s != null and s.ribs.size() > 6, "судно отряда на берегу: шпангоутов %d" % s.ribs.size())
	t.hold("plank", 90)
	t.give("wedge", 200)
	t.give("glass", 20)
	Yard.place = "out"
	Yard.mode["out"] = (Yard.MODES.out as Array).find("turret")
	Turret.rad = 0
	Turret.roof = 0
	Turret.tiers = 1
	Turret.doors_ = 0
	# Снаружи, глядя на борт у кормы.
	var look := s.xf * Vector3(-5.9, _y("ketch") + 0.45, 1.7)
	P.set_physics_process(false)
	P.global_position = s.xf * Vector3(-6.6, _y("ketch") + 0.35, 4.4) - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	await t.aim(look)
	print("    ", t.names())
	await t.shot("tu_plan")
	t.ok(t.has_act("Пристроить") >= 0 and t.has_act("Радиус") >= 0 and t.has_act("Верх") >= 0 and t.has_act("Вход") >= 0 and t.has_act("Ярусов") >= 0, "в режиме верфи башню ставят из досок, вид листается")
	var n0: int = count.call("skin")
	var g0: int = P.bag.have("glass")
	t.ok(await t.do("Пристроить"), "башня поставлена руками")
	await t.sec(0.5)
	t.ok(count.call("turret") == 1, "и стоит: досок обшивки было %d, стало %d, стекла ушло %d" % [n0, count.call("skin"), g0 - P.bag.have("glass")])
	t.ok(P.bag.have("glass") < g0, "на окна ушло стекло")
	Yard.touch()
	s = Yard.ship_of(kp)
	var p: Build.Piece = s.other.filter(func(o: Build.Piece) -> bool: return o.data.form == "turret")[0]
	await Y._look(t, p.xf * Turret._at(p.data, 0, 1.0, 0), s.xf.basis * Vector3(-4.6, 1.6, 4.2), "tu_home1")
	await Y._look(t, p.xf * Turret._at(p.data, 0, 1.0, 0), s.xf.basis * Vector3(2.6, 2.4, -3.4), "tu_home2")
	await _stand(t, p.xf * Turret._at(p.data, 0.2, 0.0, -1.9))
	t.ok(await _walk(t, p.xf * Turret._at(p.data, 0.1, 0.0, 0.1)), "вход с берегового судна проходим")
	await t.sec(2.5)
	t.ok(count.call("turret") == 1, "сама не падает")
	# Кнопки у готовой башни: балкон, покраска по частям.
	t.hold("hammer_iron")
	P.set_physics_process(false)
	P.global_position = p.xf * Turret._at(p.data, -1.0, 0.9, 3.4) - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	await t.aim(p.xf * Turret._at(p.data, 0, 0.35, float(p.data.r)))
	print("    ", t.names())
	t.give("plank", 60)
	t.ok(await t.do("Балкон вокруг башни"), "балкон пристраивают к готовой башне")
	await t.sec(0.4)
	Yard.touch()
	s = Yard.ship_of(kp)
	p = s.other.filter(func(o: Build.Piece) -> bool: return o.data.form == "turret")[0]
	t.ok(p.data.has("walk") and Turret.leaves(p.data).any(func(l: Dictionary) -> bool: return str(l.id).begins_with("x")), "и на него есть выход")
	t.hold("brush")
	var h := P.bag.hand()
	h.c = "b9462f"
	h.x = 40
	P.acts._plan = {}
	P.global_position = p.xf * Turret._at(p.data, -0.4, 3.0, 4.0) - Vector3(0, P._eye, 0)
	await t.aim(p.xf * Turret._at(p.data, 0, float(p.data.v) + 0.4, 0.2))
	print("    ", t.names())
	t.ok((t.names() as String).contains("Красить: "), "башню красят по частям")
	t.ok(await t.do("Все такие"), "купол покрашен")
	Yard.touch()
	s = Yard.ship_of(kp)
	p = s.other.filter(func(o: Build.Piece) -> bool: return o.data.form == "turret")[0]
	t.ok((p.data.get("paints", {}) as Dictionary).values().has("b9462f"), "краска легла на детали башни")
	await Y._look(t, p.xf * Turret._at(p.data, 0, 1.0, 0), s.xf.basis * Vector3(-3.6, 1.6, 4.6), "tu_home3")
	# Спуск на воду: башня едет с судном.
	var v: Vehicle = Y.lift(kp)
	await t.sec(0.6)
	t.ok(v != null and _all(v, "turret").size() == 1, "после спуска башня на судне")
	if v:
		v.freeze = true
		await _gone(t, v)


func _afloat(t: Node) -> void:
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(-10, 8, 14)
	await t.sec(5.0)
	var v := Shipwright.spawn("galleon", Transform3D(Basis(Vector3.UP, 0.5), sea + Vector3(0, 0.4, 0)), 3)
	v.freeze = true
	await t.sec(0.5)
	for e: int in [1, -1]:
		_tower(v, {"side": e, "x": -12.0, "y": _y("galleon", 3), "r": 1.1, "tiers": 2, "roof": "dome", "doors": 0})
	var r := Balcony.whole(_ship(v), _y("galleon", 3), {"n": 2, "where": "mid"})
	t.ok(r.has("data"), "между башнями балкон на всю корму")
	if r.has("data"):
		v.attach("plank", r.xf, r.size, r.data)
		Yard.placed("plank", r.data, _keel(v))
	v.freeze = false
	await t.sec(14.0)
	# Пока судно садилось на воду с высоты, в открытые люки плеснуло. Важно, что дальше вода не прибывает.
	var splash: float = v.water
	await t.sec(10.0)
	var s := _ship(v)
	var p: Build.Piece = _all(v, "turret")[0]
	var low := _pt(v, p, 0, 0, 0).y - G.water.level(v.global_position)
	print("    на плаву: пол башни над водой ", snappedf(low, 0.01), " наклон ", snappedf(v.global_basis.y.y, 0.001), " вода ", snappedf(splash, 0.01), " -> ", snappedf(v.water, 0.01), " из ", snappedf(v._room, 0.1))
	t.ok(v.global_basis.y.y > 0.97 and v.water < v._room * 0.004 and v.water < splash + 0.05, "судно с башнями стоит ровно и сухое: воды %.2f, было %.2f" % [v.water, splash])
	t.ok(low > 0.3, "пол башни над водой")
	v.freeze = true
	await Y._look(t, v.global_position + s.xf.basis * Vector3(-12.0, 0, 0) + Vector3(0, 3.6, 0), s.xf.basis * Vector3(-9.0, 1.4, 8.0), "tu_sea1")
	await Y._look(t, v.global_position + Vector3(0, 3.0, 0), s.xf.basis * Vector3(-16.0, 3.4, 16.0), "tu_sea2")
	await _gone(t, v)
