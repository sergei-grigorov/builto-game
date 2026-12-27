extends RefCounted
## Запечённое при сборке, см. Baked: есть ли оно, то же ли выходит, что считает сама игра, и насколько быстрее.
## Без tools/bake.sh перед прогоном проверять нечего.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	for k: String in ["sloop", "k/schooner", "k/galliot"]:
		await _kneaded(t, k)
	t.ok(Baked.ok(), "запечённое на месте и от этого кода")
	if not Baked.ok():
		return
	for k: String in ["boat", "sloop", "k/schooner", "k/galliot", "k/galleon"]:
		var u := Time.get_ticks_usec()
		var got := Baked.plan(k)
		var a := Time.get_ticks_usec() - u
		u = Time.get_ticks_usec()
		var own: Array = Whole.list(Kinds.order(k.trim_prefix("k/"))) if k.begins_with("k/") else Shipwright._draw(k, 3)
		var b := Time.get_ticks_usec() - u
		t.ok(_same(got, own) == "", "%s: чертёж тот же, деталей %d, %.0f мс вместо %.0f %s" % [k, got.size(), a / 1000.0, b / 1000.0, _same(got, own)])
	while not Quarter.warm(1000000):
		pass  # как на экране загрузки: от этого порядка зависят средние цвета
	for key: String in [Houses.key_of(Houses.BOOK.keys()[0], 2), Houses.key_of(Houses.BOOK.keys()[-1], 0), Publics.key_of("church", "stone"), Publics.key_of("windmill", "tent")]:
		var u := Time.get_ticks_usec()
		var got: Variant = Baked.take(Quarter._pack_of(key), key)
		var a := Time.get_ticks_usec() - u
		u = Time.get_ticks_usec()
		var list := Quarter.pieces(key)
		while not Quarter._ready_for(list):
			pass
		var own := Quarter._make(key, list)
		var b := Time.get_ticks_usec() - u
		var ok: bool = got != null and got[0].size() == own.size()
		for i in own.size() if ok else 0:
			ok = ok and _like(got[0][i], own[i])
		t.ok(ok and got[1] == Cover.of(list), "%s: модель та же, %.0f мс вместо %.0f" % [key, a / 1000.0, b / 1000.0])
	for k: String in Dinghy.KINDS:
		var got: Dictionary = Baked.take("boat/coat_" + k)
		Baked.live = true
		Dinghy._coat.erase(k)
		var own := Dinghy.coat(k)
		Baked.live = false
		t.ok(got.keys() == own.keys() and own.keys().all(func(g: Variant) -> bool: return _like(got[g][0], own[g][0]) and _like(got[g][1], own[g][1])), "%s: сетки те же" % k)


## Судно, слепленное по кускам всеми потоками, то же, что слепленное подряд.
func _kneaded(t: Node, k: String) -> void:
	var v := Vehicle.new()
	v.assemble(Traders.parts(k), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO))
	var hulls := Shaped.hulls(v)
	Shaped._moulds.clear()
	var u := Time.get_ticks_msec()
	var got := []
	Shaped.knead_all(hulls.map(func(h: Array) -> Array: return h[1]), func(pics: Array) -> void: got.append_array(pics))
	await t.till(func() -> bool: return not got.is_empty(), 60.0)
	var a := Time.get_ticks_msec() - u
	Shaped._moulds.clear()
	u = Time.get_ticks_msec()
	var own: Array = Shaped.prepare(v).values()
	var b := Time.get_ticks_msec() - u
	var ok := got.size() == own.size()
	for i in own.size() if ok else 0:
		ok = ok and got[i].keys() == own[i][1].keys()
		for g: float in own[i][1] if ok else {}:
			var x: Array = got[i][g]
			var y: Array = own[i][1][g]
			ok = ok and x[2] == y[2] and _like(x[0], y[0]) and _like(x[1], y[1]) and (x[3] == null) == (y[3] == null) and (x[3] == null or _like(x[3], y[3]))
	t.ok(ok, "%s: по кускам вышло то же, %d мс, подряд %d" % [k, a, b])
	v.free()


func _like(a: ArrayMesh, b: ArrayMesh) -> bool:
	if a.get_surface_count() != b.get_surface_count():
		return false
	for i in a.get_surface_count():
		if a.surface_get_arrays(i) != b.surface_get_arrays(i):
			return false
	return true


## Пусто - чертежи одинаковы. Номера килей и мачт у каждого расчёта свои, сравниваем, кто на кого ссылается.
func _same(a: Array, b: Array) -> String:
	if a.size() != b.size():
		return "деталей %d и %d" % [a.size(), b.size()]
	var no := [{}, {}]
	for i in a.size():
		var two := []
		for e in 2:
			var p: Build.Piece = [a, b][e][i]
			var d: Dictionary = p.data.duplicate(true)
			for k: String in ["rid", "keel", "mast", "of"]:
				if d.has(k):
					d[k] = no[e].get_or_add(int(d[k]), no[e].size())
			for k: String in ["a", "b"]:
				if p.item == "line" and d.has(k):
					d[k][0] = no[e].get_or_add(int(d[k][0]), no[e].size())
			d.sort()
			two.append([p.item, p.xf, p.size, d])
		if two[0] != two[1]:
			return "%d: %s | %s" % [i, str(two[0]).left(300), str(two[1]).left(300)]
	return ""
