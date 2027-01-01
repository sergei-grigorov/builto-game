extends RefCounted
## Вода от пробоины видна сразу: стоит лужами на настиле, прибывает без скачков, лежит внутри корпуса и уходит, когда её вычерпали.

var T: Node


## Насколько вода на вид выше нижнего настила посередине корпуса, м.
func _above(v: Vehicle) -> float:
	var b := v.bilge
	var m := b._mid(b.rooms[0])
	var at := b.base * Vector3(m.x, 0, m.y)
	at.y = float(Berth.levels(v)[0].y)
	return float(b.look(v, b.rooms[0]).y) - (v.get_global_transform_interpolated() * at).y


func _shown(v: Vehicle) -> bool:
	return v.bilge._nodes.any(func(n: Node3D) -> bool: return n.visible)


## Доска борта ниже воды, ближняя к середине судна.
func _plank(v: Vehicle) -> Vector3:
	var best := Vector3.INF
	var bd := 1e9
	for p in v.parts:
		if p.data.get("form", "") != "skin" or int(p.data.get("side", 0)) == 0:
			continue
		var at: Vector3 = v.global_transform * p.xf.origin
		var d := absf(p.xf.origin.z) + absf(G.water.level(at) - at.y - 0.22) * 4.0
		if d < bd:
			bd = d
			best = at
	return best


func run(t: Node, seed_v: int) -> void:
	T = t
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.1
	G.player.set_physics_process(false)
	var s: Vector3 = Y._sea()
	G.player.global_position = s + Vector3(0, 6, 12)
	await t.sec(2.0)
	for name: String in ["boat", "sloop"]:
		var v := await _spawn(name, s)
		t.ok(not _shown(v), "%s: сухо - воды не видно" % name)
		v.flood(0.05)
		t.ok(await t.till(func() -> bool: return _shown(v) and float(v.bilge.look(v, v.bilge.rooms[0]).cover) > 0.1), "%s: залило на 5%% - лужи на настиле" % name)
		v.flood(0.0)
		t.ok(await t.till(func() -> bool: return not _shown(v), 12.0), "%s: вычерпали - настил сухой" % name)
		t.ok(v.breach(_plank(v), 0.18), "%s: борт пробит ниже воды" % name)
		await _leak(v, name)
		v.flood(0.40)
		await t.sec(2.0)
		var top := v.bilge._brim - float(Berth.levels(v)[0].y)
		t.ok(_above(v) > Bilge.FILM.y and _above(v) < top, "%s: залило на 40%% - гладь выше луж и ниже борта: %.2f м из %.2f" % [name, _above(v), top])
		await _gone(v)
	var b := await _spawn("brig", s)
	b.flood(0.05)
	await t.sec(3.0)
	var room := float(Berth.levels(b)[1].y) - float(Berth.levels(b)[0].y)
	t.ok(_shown(b) and _above(b) > 0.0 and _above(b) < room * 0.5, "бриг: вода у пола трюма, а не на палубе: %.2f м" % _above(b))
	await _gone(b)


func _spawn(name: String, s: Vector3) -> Vehicle:
	var v := Shipwright.spawn(name, Transform3D(Basis(Vector3.UP, 0.4), s + Vector3(0, -0.2, 0)))
	v.moored = true
	await T.sec(2.0)
	return v


func _gone(v: Vehicle) -> void:
	v.lost = true
	v.queue_free()
	await T.sec(0.4)


## Двенадцать секунд течи: воды всё больше, вид растёт следом и не прыгает.
func _leak(v: Vehicle, name: String) -> void:
	var r: Dictionary = v.bilge.rooms[0]
	var was := float(v.bilge.look(v, r).cover)
	var first := was
	var jump := 0.0
	var lowest := 1e9
	var wide := 0.0
	var at := Time.get_ticks_msec()
	for i in 24:
		await T.sec(0.5)
		r = v.bilge.rooms[0]  # после пробоины отсеки обмеряют заново
		var now := float(v.bilge.look(v, r).cover)
		var ms := Time.get_ticks_msec()
		jump = maxf(jump, absf(now - was) * 500.0 / maxf(ms - at, 500.0))  # на слабой машине кадр длиннее полусекунды
		was = now
		at = ms
		if i > 5:
			lowest = minf(lowest, _above(v))
		for q in v.bilge._gush:
			wide = maxf(wide, absf(q.to.z))
	T.ok(v.water > 0.02 and _shown(v), "%s: течёт, и воду видно: %.0f л" % [name, v.water * 1000.0])
	T.ok(was > first + 0.1, "%s: луж прибавилось: было %.2f, стало %.2f настила" % [name, first, was])
	T.ok(jump <= 0.1, "%s: без скачков: за полсекунды не больше %.3f" % [name, jump])
	T.ok(lowest > 0.0, "%s: вода поверх досок, а не под ними: %.3f м" % [name, lowest])
	T.ok(not v.bilge._gush.is_empty() and wide < v._wide * 0.5, "%s: течь показана и бьёт внутрь корпуса: %.2f м от середины" % [name, wide])
