extends RefCounted
## Верёвка и шест: точка привязи не скачет, «Притянуть» рука за рукой, вплавь не тянут, с плота толкаются палкой от дна.
## run_pole.gd <сид> [буквы частей: r связка с песка в воду, s вплавь, p шест, w вдвоём на воде, c тюк, v построенный плот]

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "rspwcv"
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var P := G.player
	for i in Bag.SIZE:
		P.bag.slots[i] = {}
	P.bag.touch()
	if "r" in only or "s" in only or "v" in only:
		var b := _bank(P.global_position)
		t.ok(not b.is_empty(), "пологий берег найден")
		if not b.is_empty():
			if "r" in only or "s" in only:
				await _bob(b)
				await _sand(b, only)
			if "v" in only:
				await _built(b)
	if "p" in only or "w" in only:
		var one := _water(P.global_position, 0.9, 1.25, 3.0)
		var deep := _water(P.global_position, 5.0, 60.0, 6.0)
		t.ok(one != Vector3.INF and deep != Vector3.INF, "есть мелкое и глубокое место")
		if one != Vector3.INF and deep != Vector3.INF:
			if "p" in only:
				await _poling(one, deep)
			if "w" in only:
				await _both(deep)
	if "c" in only:
		await _bale()


func _deep(p: Vector3) -> float:
	var l := G.world.water_level(p.x, p.z)
	return l - G.world.height(p.x, p.z) if l > -900.0 else -1.0


## Пологий берег: {w - место по пояс, d - к суше, y - уровень воды}. На суше в пяти-девяти метрах ровно и сухо.
func _bank(c: Vector3) -> Dictionary:
	for r in range(10, 900, 5):
		for k in 36:
			var p := c + Vector3(cos(k * TAU / 36.0), 0, sin(k * TAU / 36.0)) * r
			var e := _deep(p)
			if e < 0.75 or e > 1.05:
				continue
			var l := G.world.water_level(p.x, p.z)
			for j in 16:
				var d := Vector3(cos(j * TAU / 16.0), 0, sin(j * TAU / 16.0))
				var side := d.cross(Vector3.UP)
				var ok := _deep(p - d * 5.0) > 1.9
				for x: float in [-2.2, 0.0, 2.2]:
					for z: float in [4.5, 6.0, 7.5]:
						var q := p + d * z + side * x
						var h := G.world.height(q.x, q.z) - l
						if G.world.water_level(q.x, q.z) > -900.0 or h < 0.05 or h > 1.2 or not G.flora._floors(Flora.cell(q)).is_empty():
							ok = false
				if ok:
					return {"w": Vector3(p.x, l, p.z), "d": d, "y": l}
	return {}


## Вода такой глубины и вокруг, в пределах r.
func _water(c: Vector3, lo: float, hi: float, r: float) -> Vector3:
	for i in 60000:
		var p := c + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 3.5
		var ok := _deep(p) > lo and _deep(p) < hi
		for k in 8 if ok else 0:
			var e := _deep(p + Vector3(cos(k * TAU / 8), 0, sin(k * TAU / 8)) * r)
			if e < lo * 0.8 or e > hi * 1.35:
				ok = false
				break
		if ok:
			return Vector3(p.x, G.world.water_level(p.x, p.z), p.z)
	return Vector3.INF


func _logs(n: int) -> Dictionary:
	var logs := []
	for i in n:
		logs.append({"id": "log" if i % 2 == 0 else "log_birch", "n": 1})
	var kg := 0.0
	for q: Dictionary in logs:
		kg += Items.weight(q)
	return {"id": "lograft", "n": 1, "logs": logs, "mass": kg}


func _hold(name: String, sec: float, till := Callable()) -> void:
	var P := G.player
	await T.sec(0.15)
	var i: int = T.has_act(name)
	if i < 0:
		print("    нет кнопки ", name, ": ", T.names())
		return
	P.acts.press(i)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < sec * 1000.0 and not (till.is_valid() and till.call()):
		await T.get_tree().process_frame
	P.acts.release()


func _top() -> String:
	return "" if G.player.acts.list.is_empty() else str(G.player.acts.list[0].n)


## Плавучее ходит вместе с волной, а не подпрыгивает само собой.
func _bob(b: Dictionary) -> void:
	var at: Vector3 = b.w - b.d * 4.0
	# Сперва подходят: вдали земли ещё нет, и вещь сразу ушла бы в запись о далёких.
	var by: Vector3 = b.w + b.d * 3.6
	await T.stand(Vector3(by.x, G.world.top(by.x, by.z) + 0.3, by.z))
	var r := G.loose.spawn(_logs(4), Transform3D(Basis.IDENTITY, Vector3(at.x, float(b.y) + 0.3, at.z)), Vector3.ZERO)
	r.towed = true  # за своей следят, в мелочь у берега не уберут
	await T.sec(5.0)
	var fast := 0.0
	for i in 180:
		await T.get_tree().physics_frame
		if not is_instance_valid(r):
			break
		fast = maxf(fast, absf(r.linear_velocity.y))
	T.ok(is_instance_valid(r), "связка на воде цела")
	T.ok(fast < 0.6, "связка на воде качается с волной: вверх-вниз не быстрее %.2f м/с" % fast)
	if is_instance_valid(r):
		r.queue_free()


func _sand(b: Dictionary, only: String) -> void:
	var P := G.player
	var tug := P.acts.tug
	var d: Vector3 = b.d
	var w: Vector3 = b.w
	var c := w + d * 6.0
	await T.stand(Vector3(c.x, G.world.top(c.x, c.z) + 0.3, c.z))
	var at := w + d * 6.0
	var side := d.cross(Vector3.UP)
	# Связка лежит вдоль берега, боком к воде.
	var r := G.loose.spawn(_logs(4), Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), Vector3(at.x, G.world.top(at.x, at.z) + 0.5, at.z)), Vector3.ZERO)
	await T.sec(2.0)
	var near := w + d * 3.6
	await T.stand(Vector3(near.x, G.world.top(near.x, near.z) + 0.3, near.z))
	await T.aim(r.global_transform * Vector3(0.9, 0.1, 0.0))
	T.ok(T.has_act("Тянуть за собой") >= 0, "берёмся за связку: %s" % T.names())
	await T.do("Тянуть за собой")
	T.ok(r.towed and tug.busy(), "верёвка в руках")
	var knot := tug.knot
	print("    узел ", knot, ", вес ", tug._kg(), ", верёвки ", tug.out)
	await T.sec(0.3)
	T.ok(_top() == Lang.t("Притянуть") and T.has_act("Отпустить") == 1, "главная - «Притянуть», рядом «Отпустить»: %s" % T.names())
	# Пять секунд идём вдоль берега и к воде: связку волочёт боком, а верёвка держится за одно место.
	var jumped := 0.0
	var p0 := r.global_position
	var tilt := 0.0
	var was_y := r.global_rotation.y
	for i in 50:
		P.yaw = atan2(d.x - side.x * 0.8, d.z - side.z * 0.8)
		P.stick = Vector2(0, -1)
		await T.sec(0.1)
		jumped = maxf(jumped, tug.knot.distance_to(knot))
		tilt = maxf(tilt, absf(angle_difference(was_y, r.global_rotation.y)))
		was_y = r.global_rotation.y
		if i == 20:
			await T.shot("i_drag")
	P.stick = Vector2.ZERO
	T.ok(jumped < 0.001 and tug.busy(), "точка верёвки в осях плота не сдвинулась: %.3f" % jumped)
	T.ok(tilt < 0.25, "разворачивается плавно: за десятую секунды не больше %.2f рад" % tilt)
	T.ok(G.flat(p0).distance_to(G.flat(r.global_position)) > 0.4, "пока шёл, связка проехала %.1f м, верёвки %.1f" % [G.flat(p0).distance_to(G.flat(r.global_position)), tug.out])
	# По пояс в воде.
	await T.put(Vector3(w.x, G.world.top(w.x, w.z) + 0.1, w.z))
	await T.aim(r.global_transform * tug.knot)
	await T.sec(0.6)
	print("    в воде ", P.in_water, ", дно под ногами ", tug.footing(), ", до узла ", tug.out, ": ", T.names())
	T.ok(_top() == Lang.t("Притянуть") and not P.acts.list[0].has("off"), "стоя в воде тянуть можно")
	var out0 := tug.out
	var from := r.global_position
	P.energy = 100.0  # вброд пришёл уставшим, а за передышку силы вернулись бы и выше прежнего
	var energy := P.energy
	await _hold("Притянуть", 1.6)
	await T.shot("i_pull1")
	await T.sec(0.9)
	var rest := r.global_position
	var high := r.global_position.y - G.water.level(r.global_position)
	T.ok(tug.out < out0 - 0.2, "верёвка короче: было %.2f, стало %.2f" % [out0, tug.out])
	await T.sec(1.5)
	print("    после отпускания: сдвиг ", (r.global_position - rest).snappedf(0.01), ", верёвки %.2f, до узла %.2f, на плаву %.1f, глубина под ней %.2f, скользко %s, выбирает %s, рывков %d, скорость %s, лежит %s" % [tug.out, G.flat(tug._nose() - P.global_position).length(), tug._sea, _deep(r.global_position), tug._was_slick, tug.hauling, tug._strokes, (r as LooseItem).linear_velocity.snappedf(0.01), (r as LooseItem).freeze])
	# Край связки уже на плаву: вверх-вниз её носит волна, и по высоте меряют от воды, а не от прежнего места.
	var up := r.global_position.y - G.water.level(r.global_position) - high if (r as LooseItem)._wet else r.global_position.y - rest.y
	var off := G.flat(r.global_position - rest).length()
	T.ok(off < 0.15 and absf(up) < 0.15, "отпустил - груз стоит: в плане %.2f м, по высоте %.2f" % [off, up])
	P.acts.press(0)
	for i in 6:
		await T.sec(0.45)
		await T.shot("i_haul%d" % i)
	P.acts.release()
	T.ok(P.energy < energy, "силы уходят: %.2f -> %.2f" % [energy, P.energy])
	for i in 12:
		if tug._sea > 0.9 or not tug.busy():
			break
		P.energy = 100.0
		P.health = 100.0
		await _hold("Притянуть", 6.0, func() -> bool: return tug._sea > 0.9)
	T.ok(r._wet and tug._sea > 0.6, "связка сошла с песка в воду: прошла %.1f м, верёвки осталось %.1f" % [G.flat(from).distance_to(G.flat(r.global_position)), tug.out])
	T.ok(tug.knot.distance_to(knot) < 0.001, "узел на прежнем месте")
	await T.shot("i_wet")
	# По грудь: вода уже держит, но ноги на дне.
	var deep := w
	for i in 40:
		deep = w - d * i * 0.15
		if _deep(deep) > 1.12:
			break
	await T.put(Vector3(deep.x, G.world.top(deep.x, deep.z) + 0.05, deep.z))
	tug.out = G.flat(r.global_transform * tug.knot - P.global_position).length()
	await T.sec(1.0)
	# По грудь - по спокойной воде: в подошве волны она ниже, ждём, пока волна пройдёт.
	await T.till(func() -> bool: return P.in_water and tug.footing() and (tug._near or not P.acts.list[0].has("off")), 5.0)
	T.ok(P.in_water and tug.footing() and (tug._near or not P.acts.list[0].has("off")), "по грудь (%.2f м) дно ещё под ногами: %s" % [float(b.y) - P.global_position.y, T.names()])
	if "s" in only:
		await _swim(r, b)
	# Из воды к берегу.
	await T.stand(Vector3(near.x, G.world.top(near.x, near.z) + 0.3, near.z))
	await T.aim(r.global_transform * tug.knot)
	var gap := tug.gap() if tug.busy() else 0.0
	P.energy = 100.0
	await _hold("Притянуть", 14.0, func() -> bool: return not tug.busy() or tug._near)
	T.ok(tug.busy() and tug.gap() < maxf(1.2, gap - 1.5), "с берега подтянул из воды: было %.1f м, стало %.1f" % [gap, tug.gap() if tug.busy() else -1.0])
	await T.sec(0.4)
	await T.shot("i_near")
	await T.do("Отпустить")
	T.ok(not r.towed and not tug.busy() and T.has_act("Притянуть") < 0, "отпустил")
	r.queue_free()
	await T.sec(0.2)


func _swim(r: LooseItem, b: Dictionary) -> void:
	var P := G.player
	var tug := P.acts.tug
	var o: Vector3 = (b.w as Vector3) - (b.d as Vector3) * 5.0
	await T.put(Vector3(o.x, float(b.y) - 1.4, o.z))
	tug.out = G.flat(r.global_transform * tug.knot - P.global_position).length()
	await T.sec(1.5)
	await T.aim(r.global_transform * tug.knot)
	T.ok(P.in_water and not tug.footing(), "плывёт, дна под ногами нет")
	T.ok(tug.busy() and _top() == Lang.t("Притянуть") and P.acts.list[0].get("off", "") == Lang.t("Нет опоры под ногами"), "кнопка погашена с причиной: %s" % T.names())
	await T.shot("i_swim")
	var out0 := tug.out
	T.ok(T.has_act("Притянуть") == 0, "кнопка на месте")
	var l0 := G.flat(r.global_transform * tug.knot - P.global_position).length()
	await _hold("Притянуть", 2.0)
	print("    до связки было %.1f, стало %.1f" % [l0, G.flat(r.global_transform * tug.knot - P.global_position).length()])
	T.ok(tug.busy() and tug.out > out0 - 0.05 and not P.hands.busy, "поплыл - не тянет, а верёвка в руках: %.2f -> %.2f" % [out0, tug.out])


## Построенный плот на песке: верёвкой в воду.
func _built(b: Dictionary) -> void:
	var P := G.player
	var tug := P.acts.tug
	var d: Vector3 = b.d
	var at: Vector3 = (b.w as Vector3) + d * 5.5
	await T.stand(Vector3(at.x, G.world.top(at.x, at.z) + 0.3, at.z))
	var v := Rafting.launch(_logs(5).logs, Transform3D(Basis(Vector3.UP, atan2(d.x, d.z) + 0.5), Vector3(at.x, G.world.top(at.x, at.z) + 0.5, at.z)))
	var near: Vector3 = (b.w as Vector3) + d * 2.6
	await T.stand(Vector3(near.x, G.world.top(near.x, near.z) + 0.3, near.z))
	await T.sec(2.0)
	await T.aim(v.global_transform * Vector3(clampf((v.global_transform.affine_inverse() * P.global_position).x, -0.6, 0.6), 0.1, clampf((v.global_transform.affine_inverse() * P.global_position).z, -1.7, 1.7)))
	T.ok(T.has_act("Тянуть за собой") >= 0, "за построенный плот тоже: %s" % T.names())
	await T.do("Тянуть за собой")
	var knot := tug.knot
	var w: Vector3 = b.w
	await T.put(Vector3(w.x, G.world.top(w.x, w.z) + 0.1, w.z))
	await T.aim(v.global_position)
	var from := v.global_position
	for i in 8:
		if tug._sea > 0.6 or not tug.busy():
			break
		P.energy = 100.0
		await _hold("Притянуть", 6.0, func() -> bool: return tug._sea > 0.6)
	T.ok(v._afloat and G.flat(from).distance_to(G.flat(v.global_position)) > 1.0, "плот стащили на воду: %.1f м" % G.flat(from).distance_to(G.flat(v.global_position)))
	T.ok(tug.busy() and tug.knot == knot, "узел на месте")
	await T.shot("i_built")
	tug.drop()
	v.lost = true
	v.queue_free()
	await T.sec(0.2)


## С плота шестом: на метре ход есть, на пяти метрах дна не достать.
func _poling(one: Vector3, deep: Vector3) -> void:
	var P := G.player
	for shallow: bool in [true, false]:
		var o := one if shallow else deep
		P.set_physics_process(false)
		P.global_position = o + Vector3(0, 4, 0)
		await T.sec(4.0)
		var v := Rafting.launch(_logs(5).logs, Transform3D(Basis.IDENTITY, o + Vector3(0, 0.3, 0)))
		await T.sec(1.0)
		P.set_physics_process(true)
		await T.put(v.global_transform * Vector3(0.2, 0.4, 0.3))
		await T.sec(1.0)
		P.bag.slots[0] = {"id": "stick", "n": 3}
		P.bag.sel = 0
		P.bag.touch()
		P.yaw = 0.0
		P.pitch = -0.55
		await T.sec(0.4)
		var p0 := v.global_position
		var n0 := P.acts.pole.pushes
		if shallow:
			T.ok(P.deck == v and _top() == Lang.t("Оттолкнуться") and not P.acts.list[0].has("off"), "на метре главная - «Оттолкнуться»: %s" % T.names())
			T.ok(T.has_act("Попить") != 0, "«Попить» не на главной")
			var i := 0
			P.acts.press(0)
			var top := 0.0
			for k in 18:
				await T.sec(0.25)
				top = maxf(top, G.flat(v.linear_velocity).length())
				if k < 10:
					await T.shot("i_pole%d" % i)
					i += 1
			P.acts.release()
			var gone := G.flat(v.global_position - p0)
			T.ok(P.acts.pole.pushes >= n0 + 3, "толкается раз за разом: %d" % (P.acts.pole.pushes - n0))
			T.ok(gone.length() > 0.8 and gone.normalized().dot(Vector2(0, -1)) > 0.6, "плот пошёл, куда смотрит: %.1f м, до %.1f м/с" % [gone.length(), top])
			T.ok(P.deck == v, "сам на плоту")
			await T.sec(3.0)
			# Джойстик вправо ведёт плот, а не ноги.
			var me := v.global_transform.affine_inverse() * P.global_position
			var q0 := v.global_position
			P.acts.press(0)
			P.stick = Vector2(1, 0)
			await T.sec(3.0)
			P.acts.release()
			P.stick = Vector2.ZERO
			await T.sec(0.2)
			gone = G.flat(v.global_position - q0)
			T.ok(gone.x > 0.3 and (v.global_transform.affine_inverse() * P.global_position).distance_to(me) < 0.9, "джойстик ведёт плот: %.1f м вбок" % gone.x)
			for id: String in ["plank", "bamboo", "paddle"]:
				P.bag.slots[0] = {"id": id, "n": 1}
				P.bag.touch()
				await T.sec(0.4)
				T.ok(_top() == Lang.t("Оттолкнуться"), "%s тоже годится: %s" % [id, T.names()])
				if id != "paddle":
					P.acts.press(0)
					await T.sec(0.75)
					await T.shot("i_pole_" + id)
					P.acts.release()
					await T.sec(0.8)
			await T.aim(v.global_transform * Vector3(0, 0.16, -1.0))
			T.ok(T.has_act("Грести") >= 0, "веслом по-прежнему гребут: %s" % T.names())
		else:
			print("    глубоко ", _deep(v.global_position), ": ", T.names())
			T.ok(not P.acts.list.is_empty() and P.acts.list[0].get("off", "") == Lang.t("Дна не достать"), "на глубине кнопка погашена: %s" % T.names())
			await T.shot("i_deep")
			await _hold("Оттолкнуться", 3.0)
			T.ok(P.acts.pole.pushes == n0, "на пяти метрах не толкается")
		P.bag.slots[0] = {}
		P.bag.touch()
		v.lost = true
		v.queue_free()
		await T.sec(0.2)


## Стоя на плоту тянут другой: сходятся оба, лёгкий быстрее.
func _both(o: Vector3) -> void:
	var P := G.player
	var tug := P.acts.tug
	P.set_physics_process(false)
	P.global_position = o + Vector3(0, 4, 0)
	await T.sec(3.0)
	var v := Rafting.launch(_logs(9).logs, Transform3D(Basis.IDENTITY, o + Vector3(0, 0.3, 0)))
	var r := G.loose.spawn(_logs(3), Transform3D(Basis.IDENTITY, o + Vector3(0, 0.3, -7.5)), Vector3.ZERO)
	r.wake()
	await T.sec(1.5)
	P.set_physics_process(true)
	await T.put(v.global_transform * Vector3(0, 0.4, -1.2))
	await T.sec(1.0)
	T.ok(P.deck == v, "стоим на большом плоту")
	tug.take(r)
	r.towed = true
	r.towed = true  # за своей следят, в мелочь у берега не уберут
	await T.aim(r.global_position)
	var a0 := v.global_position
	var b0 := r.global_position
	var l0 := G.flat(a0).distance_to(G.flat(b0))
	await _hold("Притянуть", 5.0)
	var a1 := G.flat(v.global_position).distance_to(G.flat(a0))
	var b1 := G.flat(r.global_position).distance_to(G.flat(b0))
	T.ok(l0 - G.flat(v.global_position).distance_to(G.flat(r.global_position)) > 1.5, "сошлись: было %.1f, стало %.1f" % [l0, G.flat(v.global_position).distance_to(G.flat(r.global_position))])
	T.ok(a1 > 0.1 and b1 > a1 * 1.5, "сдвинулись оба, лёгкая сильнее: плот %.1f, связка %.1f" % [a1, b1])
	await T.shot("i_both")
	tug.drop()
	r.queue_free()
	v.lost = true
	v.queue_free()
	await T.sec(0.2)


func _bale() -> void:
	var P := G.player
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var c: Vector3 = await Y._flat(T)
	await T.put(c + Vector3(0, 0.4, 0))
	for i in Bag.SIZE:
		P.bag.slots[i] = {}
	P.bag.gain({"id": "rope", "n": 1})
	var o := G.loose.spawn({"id": "bale", "n": 1, "load": [{"id": "stone", "n": 30}]}, Transform3D(Basis.IDENTITY, c + Vector3(0, 0.6, -2.4)), Vector3.ZERO)
	await T.sec(1.0)
	await T.aim(o.global_position + Vector3(0, 0.15, 0))
	await T.do("Тащить волоком")
	T.ok(o.towed and P.acts.tug.busy(), "тюк на верёвке: %s" % T.names())
	var knot := P.acts.tug.knot
	var g0 := P.acts.tug.gap()
	await _hold("Притянуть", 4.0)
	await T.shot("i_bale")
	T.ok(P.acts.tug.busy() and P.acts.tug.gap() < g0 - 0.3 and P.acts.tug.knot == knot, "подтянул тюк: %.1f -> %.1f м" % [g0, P.acts.tug.gap()])
	await T.do("Отпустить")
	T.ok(not o.towed, "отпустил")
	o.queue_free()
