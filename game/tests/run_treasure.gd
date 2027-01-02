extends RefCounted
## Клады: m - места на нескольких сидах (мир не грузится), k - карта: откуда берётся, что на ней и куда ведёт, d - копка и
## сундук, s - запись и загрузка, f - поиск мест не держит кадр, v - кадры карты, примет и находки.

const SEEDS: Array[int] = [7, 21, 404, 1717, 90210]


func run(t: Node, seed_v: int) -> void:
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "mkdsf"
	if only.contains("m"):
		_places(t)
	if only.trim_suffix("m") == "":
		return
	var dir := Saver.create("Клады", seed_v)
	await t.begin(seed_v, dir)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	if only.contains("f"):
		await _smooth(t)
	if only.contains("k"):
		await _chart(t)
	if only.contains("d") or only.contains("s"):
		var s := await _dig(t)
		if only.contains("s") and not s.is_empty():
			await _again(t, seed_v, dir, s)
	if only.contains("v"):
		await _look(t)
	G.saver.path = ""
	Saver.erase(dir)


## Места на нескольких мирах: есть, в основном на островах, сухие, в почве и при втором счёте те же.
func _places(t: Node) -> void:
	var all := 0
	var isles := 0
	var near := PackedStringArray()
	var most := 0
	var sum := 0
	var bad := PackedStringArray()
	for sd in SEEDS:
		var w := BuiltoWorld.new()
		w.setup(sd, Saver.NEW_WORLD)
		w.set_soft(true)
		var best := INF
		var n := 0
		var on := 0
		for x in range(-9, 9):
			for z in range(-9, 9):
				var u := Time.get_ticks_usec()
				var s := Treasure.find(w, sd, Vector2i(x, z))
				u = Time.get_ticks_usec() - u
				most = maxi(most, u)
				sum += u
				if s.is_empty():
					continue
				n += 1
				on += int(s.isle)
				if s.isle:
					best = minf(best, G.flat(s.p).length())
				var p: Vector3 = s.p
				if w.water_level(p.x, p.z) > -900.0 or p.y < 0.9 or BuiltoWorld.material_hardness(w.material(p - Vector3(0, 0.6, 0))) > 0.3 or Treasure.cell(p) != s.c:
					bad.append("%d %s" % [sd, p])
				if n == 3 and str(Treasure.find(w, sd, Vector2i(x, z))) != str(s):
					bad.append("%d: второй счёт другой" % sd)
		all += n
		isles += on
		near.append("%d: %d, на островах %d, ближний остров %d м" % [sd, n, on, int(best)])
	print("    ", "; ".join(near))
	print("    клетка в среднем %d мкс, дольше всего %d" % [sum / (SEEDS.size() * 324), most])
	t.ok(all >= SEEDS.size() * 10, "кладов на пяти мирах: %d" % all)
	t.ok(isles > all * 0.65, "на островах %d из %d" % [isles, all])
	t.ok(bad.is_empty(), "все сухие, в почве и на своих местах: %s" % ", ".join(bad))


## Поиск мест идёт в рабочем потоке: сам обход кадра почти не занимает.
func _smooth(t: Node) -> void:
	var T := G.treasure
	T.set_process(false)
	t.give("chart")
	var took := []
	var from := Time.get_ticks_msec()
	while not Treasure.charts()[0].has("klad") and Time.get_ticks_msec() - from < 60000:
		T._t = 0.0
		var u := Time.get_ticks_usec()
		T._process(0.1)
		took.append(Time.get_ticks_usec() - u)
		await t.get_tree().process_frame
	t.ok(Treasure.charts()[0].has("klad"), "карта нашла место за %d мс, осмотрено клеток %d" % [Time.get_ticks_msec() - from, T._cells.size()])
	took.sort()
	# Один кадр мог задержать сосед по машине: смотрим на второй с конца.
	t.ok(took[-2] < 2000, "обход занял в кадре не больше %d мкс (раз - %d), кадров %d" % [took[-2], took[-1], took.size()])
	T.set_process(true)
	G.player.bag.take("chart", 1)


## Бутылка на берегу, таверна, взятое судно; карта разворачивается и ведёт к месту.
func _chart(t: Node) -> void:
	var P := G.player
	var q := Vector3.INF
	for r in range(300, 3000, 15):
		for k in 24:
			var o := Vector3(cos(k * TAU / 24.0), 0, sin(k * TAU / 24.0)) * r
			var c := G.world.column(o.x, o.z)
			if q == Vector3.INF and c.biome == 1 and c.river < 0.1 and c.height > 0.1 and c.height < 0.35 and range(8).all(func(i: int) -> bool: return G.world.biome(o.x + cos(i) * 9.0, o.z + sin(i) * 9.0) in [0, 1]):
				q = o
	t.ok(q != Vector3.INF, "морской пляж нашёлся")
	if q == Vector3.INF:
		return
	G.treasure.next = 0.0
	P.set_physics_process(false)
	P.global_position = q + Vector3(0, 9, 0)
	await t.sec(3.0)
	P.set_physics_process(true)
	await t.stand(Vector3(q.x, G.world.top(q.x, q.z) + 0.3, q.z))
	var all := func() -> Array: return G.loose.get_children().filter(func(b: Node) -> bool: return b is LooseItem and (b as LooseItem).st.id == "bottle")
	for k in 40:
		P.yaw = k * 0.7
		await t.sec(0.55)
		if not all.call().is_empty():
			break
	t.ok(not all.call().is_empty() and G.treasure.next > G.sky.time + 1.0, "море вынесло бутылку, берег %s" % q)
	if not all.call().is_empty():
		var b: LooseItem = all.call()[0]
		t.ok(b.global_position.distance_to(P.global_position) < 27.0 and b.global_position.y < 1.2, "лежит у воды в %.0f м" % b.global_position.distance_to(P.global_position))
		await t.stand(b.global_position + Vector3(1.0, 0.6, 0.6))
		await t.sec(0.6)
		await t.aim(b.global_position)
		await t.shot("klad_bottle")
		b.queue_free()
	t.hold("bottle")
	await t.do("Достать записку")
	t.ok(P.bag.count("chart") == 1 and P.bag.count("bottle") == 0, "из бутылки вышла карта")
	var v := {"id": "0,0", "coins": 0}
	v.chart = G.sky.time - 0.1
	t.ok(Treasure.sells(v), "у трактирщика карта есть")
	Treasure.sold(v, "Мирон")
	t.ok(P.bag.count("chart") == 2 and not Treasure.sells(v), "купил, следующей пока нет")
	for k in 60:
		if G.folk.squad.count("chart") == 0:
			Treasure.spoils(G.folk.squad, P.global_position + Vector3(200, 0, 0))
	t.ok(G.folk.squad.count("chart") == 1, "карта с взятого судна легла в запас отряда")
	G.folk.squad.store.erase("chart")
	await t.till(func() -> bool: return Treasure.charts().all(func(s: Dictionary) -> bool: return s.has("klad")), 60.0)
	var two := Treasure.charts()
	t.ok(two.all(func(s: Dictionary) -> bool: return s.has("klad")) and str(two[0].klad.c) != str(two[1].klad.c), "две карты - два места")
	t.hold("chart")
	await t.do("Развернуть карту")
	var c := G.hud.screen as ChartScreen
	t.ok(c != null, "карта развернулась")
	await t.till(func() -> bool: return not c._plan.is_empty(), 20.0)
	t.ok(c._plan.get("words", []).size() == 4, "приметы: %s" % " / ".join(c._plan.get("words", [])))
	await t.sec(0.3)
	await t.shot("klad_chart")
	var at := G.vec(c.st.klad.p)
	var full := Rect2(Vector2.ZERO, c.size)
	t.ok([c._shut, c._far].all(func(b: Button) -> bool: return b.is_visible_in_tree() and full.encloses(b.get_rect()) and c._sheet.encloses(b.get_rect())) and c._words.get_rect().end.y < c._far.position.y, "кнопки на листе, текст на них не наползает: экран %s, %s, %s, текст %s" % [full.size, c._shut.get_rect(), c._far.get_rect(), c._words.get_rect()])
	await _press(t, c._shut.get_global_rect().get_center())
	t.ok(not G.hud.is_open(), "«Закрыть» закрывает")
	await t.sec(0.3)
	await t.do("Развернуть карту")
	c = G.hud.screen as ChartScreen
	await t.sec(0.6)
	await _press(t, Vector2(6, c.size.y * 0.5))
	t.ok(not G.hud.is_open(), "нажал мимо листа - свернулась")
	await t.sec(0.3)
	await t.do("Развернуть карту")
	c = G.hud.screen as ChartScreen
	await t.till(func() -> bool: return not c._plan.is_empty(), 20.0)
	await t.sec(0.3)
	await _press(t, c._far.get_global_rect().get_center())
	t.ok(G.hud.screen is BagMenu, "«На карте мира» открывает карту мира")
	var m := (G.hud.screen as BagMenu)._map
	t.ok(m != null and m._c.distance_to(G.flat(at)) < Treasure.ring(two[0])[1], "круг на карте мира накрывает место, оно в %.0f м от середины" % m._c.distance_to(G.flat(at)))
	await t.sec(2.0)
	await t.shot("klad_map")
	G.hud.close()


## Палец на экран и с экрана.
func _press(t: Node, p: Vector2) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = t.get_viewport().get_final_transform() * p
		e.global_position = e.position
		t.get_viewport().push_input(e)
		await t.get_tree().process_frame
		await t.get_tree().process_frame


## К месту, примета, лопата, сундук. Возвращает место клада.
func _dig(t: Node) -> Dictionary:
	var P := G.player
	if P.bag.count("chart") == 0:
		t.give("chart")
	await t.till(func() -> bool: return Treasure.charts()[0].has("klad"), 60.0)
	var k: Dictionary = Treasure.charts()[0].klad
	var at := G.vec(k.p)
	var key := Vector2i(k.c[0], k.c[1])
	var s := await _go(t, at, key)
	t.ok(not s.is_empty() and (s.p as Vector3).is_equal_approx(at) or not s.is_empty() and (s.p as Vector3).distance_to(at) < 0.01, "на месте тот же клад, что на карте: %s" % at)
	if s.is_empty():
		return {}
	await t.aim(G.world.top(at.x, at.z) * Vector3.UP + Vector3(at.x, 0, at.z))
	t.ok(G.treasure._signs.get(key) != null and P.acts.label == Treasure.SIGNS[s.kind], "видна примета: %s" % P.acts.label)
	t.hold("shovel_iron")
	var n := 0
	while not G.treasure.taken.has(key) and n < 30:
		await t.aim(Vector3(at.x, G.world.top(at.x, at.z), at.z))
		if not await t.do("Копать"):
			break
		n += 1
	t.ok(G.treasure.taken.has(key), "лопата дошла до крышки за %d раз, глубина %.2f" % [n, s.deep])
	t.ok(G.treasure._signs.get(key) == null, "примета рассыпалась")
	await t.sec(1.0)
	var box: Build.Piece = null
	for p: Build.Piece in G.build.parts.values():
		if p.data.has("klad"):
			box = p
	t.ok(box != null and G.flat(box.xf.origin).distance_to(G.flat(at)) < 0.1, "сундук стоит в яме")
	if box == null:
		return {}
	await t.aim(box.xf.origin + Vector3(0, box.size.y * 0.45, 0))
	await t.shot("klad_lid")
	t.hold("")
	await t.aim(box.xf.origin + Vector3(0, box.size.y * 0.45, 0))
	await t.do("Открыть")
	t.ok(G.hud.name_open == "chest" and not box.data.has("klad"), "сундук открылся")
	await t.sec(0.3)
	await t.shot("klad_open")
	var got := {}
	for st: Dictionary in box.data.items:
		if not st.is_empty():
			got[st.id] = int(got.get(st.id, 0)) + int(st.n)
	var line := ", ".join(got.keys().map(func(id: String) -> String: return "%s %d" % [Items.title(id), got[id]]))
	t.ok(int(got.get("coin", 0)) >= 700 and int(got.coin) <= 2000 and int(got.get("ingot_gold", 0)) >= 16 and int(got.get("ingot_steel", 0)) >= 34 and got.size() >= 6, "внутри: %s; весит %.0f кг" % [line, Keep.Chest.new(box).weight()])
	(G.hud.screen as ChestScreen)._take_all()
	G.hud.close()
	t.ok(P.bag.count("coin") == int(got.coin), "монеты у игрока: %d" % P.bag.count("coin"))
	t.ok(Treasure.charts().any(func(c: Dictionary) -> bool: return G.treasure.spent(c)), "карта помечена: клад вырыт")
	await t.sec(0.6)
	await t.shot("klad_pit")
	return s


## Перенести игрока к месту и дождаться приметы.
func _go(t: Node, at: Vector3, key: Vector2i) -> Dictionary:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = at + Vector3(0, 8, 0)
	await t.sec(3.0)
	P.set_physics_process(true)
	await t.stand(at + Vector3(1.15, 0.4, 1.0))
	await t.till(func() -> bool: return G.treasure._cells.has(key) and (G.treasure._signs.get(key) != null or G.treasure.taken.has(key)), 30.0)
	await t.calm(at)
	return G.treasure.near(at, 2.0)


## Вырытый клад после загрузки не возвращается, сундук стоит, старая запись открывается.
func _again(t: Node, seed_v: int, dir: String, s: Dictionary) -> void:
	G.saver.save()
	t.P = null
	await t.game.dispose()
	await t.sec(0.3)
	await t.begin(seed_v, dir)
	G.opt.tips = false
	t.ok(G.treasure.taken.has(s.c), "в записи клад вырыт")
	var back := await _go(t, s.p, s.c)
	await t.sec(1.5)
	t.ok(back.is_empty() and G.treasure._cells.has(s.c) and not (G.treasure._cells[s.c] as Dictionary).is_empty() and G.treasure._signs.get(s.c) == null, "вернулся на место: ни клада, ни приметы")
	t.ok(G.build.parts.values().any(func(p: Build.Piece) -> bool: return p.item == "chest" and p.xf.origin.distance_to(s.p) < 2.5 and not p.data.has("klad")), "сундук стоит где стоял")
	t.ok(Treasure.charts().any(func(c: Dictionary) -> bool: return c.has("klad") and G.treasure.spent(c)), "карта пережила запись")
	G.treasure.taken.clear()
	G.treasure.restore({})
	t.ok(G.treasure.taken.is_empty() and G.treasure.next == 0.0, "запись без кладов открывается")


## Кадры: приметы трёх видов на ближних местах и карты к ним.
func _look(t: Node) -> void:
	var P := G.player
	var a := OS.get_cmdline_user_args()
	t.give("chart")
	await t.till(func() -> bool: return Treasure.charts()[0].has("klad"), 60.0)
	P.bag.take("chart", 1)
	var w := G.treasure.land()
	var done := {}
	for q: Dictionary in G.treasure._cells.values():
		if q.is_empty() or done.has(q.kind):
			continue
		done[q.kind] = true
		t.give("chart")
		var st: Dictionary = Treasure.charts()[-1]
		st.klad = {"c": [q.c.x, q.c.y], "p": G.arr(q.p), "mid": [q.mid.x, q.mid.y], "span": q.span, "isle": q.isle, "kind": q.kind, "deep": q.deep}
		G.hud.open("chart", st)
		var c := G.hud.screen as ChartScreen
		await t.till(func() -> bool: return not c._plan.is_empty(), 20.0)
		await t.sec(0.3)
		await t.shot("klad_chart%d" % q.kind)
		G.hud.close()
		await _go(t, q.p, q.c)
		await t.put((q.p as Vector3) + Vector3(1.9, 0.4, 1.7))
		await t.aim(q.p)
		await t.sec(1.0)
		await t.shot("klad_sign%d" % q.kind)
		P.bag.take("chart", 1)
		if a.size() > 4 and done.size() >= int(a[4]):
			break
	t.ok(w != null and done.size() >= 1, "снято примет: %d" % done.size())
