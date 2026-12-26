extends RefCounted
## Запись, не останавливающая кадра: в файле тот же мир, что и при записи разом, изменённое не ложится старым, опоздавшее не ложится
## поверх свежего, а нехватка места не портит того, что было.

var T: Node


## Весь мир прежним путём, одним словарём: с ним сверяем файл.
func _plain() -> Dictionary:
	var st := {"v": 1, "folk": G.folk.save(), "sky": G.sky.save(), "player": G.player.save(), "flora": G.flora.save(), "loose": G.loose.save(), "fires": G.fires.save(), "build": G.build.save(), "fauna": G.fauna.save(), "snares": G.snares.save(), "game": G.game.save(), "tips": G.hud.tips.save(), "trails": G.trails.save(), "ores": Ores.store(), "water": G.world.save_water()}
	var chunks := {}
	for k: Vector3i in G.world.edited():
		chunks[k] = G.world.save_chunk(k)
	st.chunks = chunks
	return bytes_to_var(var_to_bytes(st))


func _same(a: Dictionary, b: Dictionary) -> String:
	var bad := []
	for k: String in b:
		if not a.has(k) or var_to_bytes(a[k]) != var_to_bytes(b[k]):
			bad.append(k)
	return "" if bad.is_empty() and a.size() == b.size() else "разошлось: %s, частей %d и %d" % [bad, a.size(), b.size()]


## Довести фоновую запись до снимка, не отпуская кадра.
func _snap() -> void:
	G.saver.soon()
	while G.saver._soon:
		G.saver.step()


func _landed() -> void:
	await T.till(func() -> bool: return not Saver._busy, 20.0)


func _pieces_ok(what: String) -> void:
	T.ok(Saver.pack({"build": G.build.rows()}) == var_to_bytes({"build": G.build.save()}), "постройки в записи верны: " + what)


func _coins(st: Dictionary) -> int:
	for q: Array in st.get("build", []):
		if q[0] == "chest" and not q[3].has("folk"):
			return int(q[3].items[0].n)
	return -1


func run(t: Node, seed_v: int) -> void:
	T = t
	var dir := Saver.create("Фон", seed_v)
	await t.begin(seed_v, dir)
	var P := G.player
	var B := G.build
	var o := P.global_position
	G.game._save_t = 1e9
	t.give("plank", 7)
	G.terrain.dig(o + Vector3(0, -0.3, 14), 1.2, 0.5)  # не под деревом: упавшее ломает сундук
	var box := B.add("chest", Transform3D(Basis.IDENTITY, t.ground(o.x - 4, o.z - 2) + Vector3(0, 0.15, 0)), Vector3(0.92, 0.66, 0.54), {"items": [{"id": "coin", "n": 5}]})
	var logs: Array[int] = []
	for i in 70:
		logs.append(B.add("log", Transform3D(Basis.IDENTITY, t.ground(o.x + 6 + (i % 7) * 3.0, o.z + 4 + (i / 7) * 0.7) + Vector3(0, 0.15, 0)), Vector3(2.5, 0.26, 0.26)))
	G.folk.spawn_boat(Transform3D(Basis.IDENTITY, o + Vector3(0, 3, -6)))
	await t.sec(2.0)
	var file: String = G.saver.path + "/world.bin"

	_snap()
	var want := _plain()
	await _landed()
	var why := _same(G.saver.read(), want)
	t.ok(why == "", "записанное в фоне - тот же мир " + why)
	t.ok(not FileAccess.file_exists(G.saver.path + "/world.part"), "временного файла не осталось")
	G.saver.save()
	want = _plain()
	why = _same(G.saver.read(), want)
	t.ok(why == "", "записанное сразу - тот же мир " + why)

	# Всё, чем деталь может смениться после подготовки. Брёвна, что скатились с откоса, уже не детали.
	logs = logs.filter(func(id: int) -> bool: return B.parts.has(id))
	t.ok(logs.size() > 10, "брёвен на земле %d" % logs.size())
	_pieces_ok("без перемен")
	var c: Dictionary = B.parts[box].data
	c.items[0].n = 6
	_pieces_ok("в сундук положили")
	B.parts[logs[3]].hp -= 1.5
	_pieces_ok("бревно повредили")
	B.parts[logs[4]].nailed = true
	_pieces_ok("прибили")
	B.parts[logs[10]].folk = 1
	_pieces_ok("сменило хозяина")
	B.parts[logs[10]].folk = 0
	B.parts[logs[5]].xf.origin.y += 0.01
	_pieces_ok("сдвинули")
	B.parts[logs[6]].data.paint = "red"
	_pieces_ok("покрасили голое")
	B.parts[logs[6]].data.erase("paint")
	_pieces_ok("краску смыли")
	B.parts[logs[7]].data = {"lot": "x"}
	_pieces_ok("стало частью дома")
	B.parts[logs[7]].data.erase("lot")
	_pieces_ok("перестало быть частью дома")
	B.remove(logs[8])
	_pieces_ok("убрали")
	for i in 64:
		B.remove(B.add("log", Transform3D(Basis.IDENTITY, o + Vector3(9, 3, 9)), Vector3(2.5, 0.26, 0.26)))
	_pieces_ok("поставили и убрали пачку")
	B.add("log", Transform3D(Basis.IDENTITY, t.ground(o.x - 6, o.z) + Vector3(0, 0.15, 0)), Vector3(2.5, 0.26, 0.26))
	_pieces_ok("поставили")
	# Подготовка прошла, а потом сменилось то, что она уже обошла.
	while not B.rows_step(100000):
		pass
	c.items[0].n = 7
	B.parts[logs[9]].hp -= 1.0
	_pieces_ok("сменилось между подготовкой и снимком")

	# Две подряд: вторая ждёт первую и ложится последней.
	c.items[0].n = 11
	_snap()
	c.items[0].n = 12
	G.saver.soon()
	G.saver.step()
	t.ok(G.saver._soon and Saver._busy, "вторая запись ждёт, пока ляжет первая")
	await t.till(func() -> bool: return not G.saver._soon, 20.0)
	await _landed()
	t.ok(_coins(G.saver.read()) == 12, "после двух записей подряд лежит вторая: %d" % _coins(G.saver.read()))

	# Свернули, пока пишет рабочий поток.
	c.items[0].n = 13
	_snap()
	c.items[0].n = 14
	G.game._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	t.ok(_coins(G.saver.read()) == 14, "свернули посреди фоновой записи: на диске сразу свежее")
	await _landed()
	t.ok(_coins(G.saver.read()) == 14, "опоздавшая запись не легла поверх")
	# То же наверняка: старый снимок приходит, когда новый уже на диске.
	c.items[0].n = 15
	var old := Saver._take()
	Saver._num += 1
	var num := Saver._num
	c.items[0].n = 16
	G.saver.save()
	t.ok(Saver._write(G.saver.path, "/world.part", num, old, Saver._info()) and _coins(G.saver.read()) == 16, "старый снимок отброшен")
	t.ok(not FileAccess.file_exists(G.saver.path + "/world.part"), "и файла за собой не оставил")

	# Нет места: запись, что была, цела, следующая удаётся.
	if OS.get_name() == "Linux":
		var real := ProjectSettings.globalize_path(G.saver.path)
		c.items[0].n = 17
		for n: String in ["/world.tmp", "/world.part"]:
			OS.execute("ln", ["-s", "/dev/full", real + n])
		var was := FileAccess.get_md5(file)
		G.saver.save()
		t.ok(FileAccess.get_md5(file) == was, "места нет: прежняя запись цела")
		_snap()
		await _landed()
		t.ok(FileAccess.get_md5(file) == was, "места нет и в фоне: прежняя запись цела")
		OS.execute("ln", ["-s", "/dev/full", real + "/info.json.tmp"])
		G.saver.save()
		t.ok(Saver.worlds().any(func(w: Dictionary) -> bool: return w.dir == dir), "места нет на подпись: мир из списка не пропал")
		t.ok(_coins(G.saver.read()) == 17, "место появилось: записалось")

	# Обрыв посреди файла: открывается прошлая запись.
	c.items[0].n = 17
	G.saver.save()
	c.items[0].n = 18
	G.saver.save()
	var b := FileAccess.get_file_as_bytes(file)
	Saver._put(file, b.slice(0, b.size() / 2))
	t.ok(_coins(G.saver.read()) == 17, "битая запись: открывается прошлая")

	# Выход в меню посреди фоновой записи, и мир открывается заново.
	c.items[0].n = 19
	_snap()
	c.items[0].n = 20
	var pieces := B.parts.values().filter(func(p: Build.Piece) -> bool: return p.folk == 0).size()
	# Считаем то, что идёт в запись: рейсовые суда и шлюпки разносчиков после загрузки рождаются сами.
	var mine := func() -> Array: return G.game.vehicles.get_children().filter(func(n: Node) -> bool: return (n as Vehicle).folk == "" and not n.has_meta("plan")).map(func(n: Node) -> String: return "%.1f м" % (n as Vehicle)._len)
	var boats: Array = mine.call()
	G.saver.save()
	t.P = null
	await t.game.dispose()
	t.ok(not Saver._busy, "мир разобран, когда рабочий поток дописал")
	await t.sec(0.3)
	await t.begin(seed_v, dir)
	G.game._save_t = 1e9
	var chest := G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.item == "chest" and p.folk == 0)
	t.ok(chest.size() == 1 and int(chest[0].data.items[0].n) == 20, "после выхода посреди записи в сундуке последнее")
	var now_ := G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.folk == 0).size()
	t.ok(now_ == pieces, "деталей столько же: %d и %d" % [now_, pieces])
	t.ok(mine.call() == boats and not boats.is_empty(), "лодка на месте: %s -> %s" % [boats, mine.call()])
	_pieces_ok("после загрузки")
	G.saver.path = ""
	Saver.erase(dir)
