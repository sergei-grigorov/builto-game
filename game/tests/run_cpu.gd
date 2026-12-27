extends RefCounted
## Сколько процессорного времени съедает кадр: лес, деревня, стройка, порт с судами, бег.
## Зверей на каждом участке ставим одних и тех же: сами они приходят когда как, и головы было бы не сравнить.

const HERD: Array = [["deer", 16.0], ["rabbit", 20.0], ["cow", 24.0], ["sheep", 28.0], ["fox", 32.0], ["doe", 36.0], ["goat", 40.0], ["horse", 44.0], ["sheep", 48.0], ["deer", 52.0], ["cow", 56.0], ["doe", 60.0]]


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.fauna.set_process(false)  # новых не приводит
	_herd()
	await _m(t, "лес, зверей %d" % G.fauna.list.size())
	var v: Dictionary = G.folk.around(G.player.global_position, 3)[0]
	await t.put(t.ground(v.p.x - 60, v.p.z) + Vector3(0, 1, 0))
	await t.sec(9.0)
	await t.put(t.ground(v.p.x - 6, v.p.z + 5) + Vector3(0, 1, 0))
	await t.sec(6.0)
	_herd()
	await _m(t, "деревня, людей %d, зверей %d, деталей %d" % [G.folk.people.size(), G.fauna.list.size(), G.build.parts.size()])
	# Дом заложен, и материал лежит: люди спрашивают, кому класть и кому носить. В ближней деревне места может не быть - идём туда, где есть.
	var w: Dictionary = load("res://tests/run_towns.gd").roomy(2, false, 14, ["wood"])
	if not w.is_empty():
		await t.put(t.ground(w.p.x - 6, w.p.z + 5) + Vector3(0, 1, 0))
		await t.sec(12.0)
		(w.queue as Array).clear()
		G.folk.force = "house"
		for i in 4:
			if (w.queue as Array).is_empty():
				G.folk._start_next(w)
		G.folk.force = ""
	if not w.is_empty() and not (w.queue as Array).is_empty() and w.get("crew"):
		(w.crew as Crew).begin(w.done[-1], true)
		(w.crew as Crew).pile = 26.0
		await t.sec(3.0)
		_herd()
		await _m(t, "стройка, людей %d, осталось деталей %d" % [G.folk.people.size(), (w.queue as Array).size()])
	else:
		print("стройку начать не вышло: место %s, артель %s" % [w.get("name", "нет"), is_instance_valid(w.get("crew"))])
	await _port(t)
	await t.put(t.ground(v.p.x - 6, v.p.z + 5) + Vector3(0, 1, 0))
	await t.sec(6.0)
	_herd()
	G.player.stick = Vector2(0, -1)
	G.player.want_run = true
	await _m(t, "бег, людей %d" % G.folk.people.size())
	G.player.stick = Vector2.ZERO
	for q: Array in [["Folk", G.folk], ["Fauna", G.fauna], ["Build", G.build], ["Hud", G.hud], ["Sky", G.sky], ["Flora", G.flora], ["Snd", G.snd], ["Fires", G.fires], ["Player", G.player]]:
		q[1].process_mode = Node.PROCESS_MODE_DISABLED
		await _m(t, "без " + q[0])


## Прежних зверей убрать, поставить свой набор кругом игрока.
func _herd() -> void:
	for c: Variant in G.fauna.list:
		if is_instance_valid(c):
			(c as Node).queue_free()
	G.fauna.list.clear()
	var o := G.player.global_position
	for i in HERD.size():
		var a := i * 2.4
		var p := o + Vector3(cos(a), 0, sin(a)) * float(HERD[i][1])
		p.y = maxf(G.world.top(p.x, p.z), G.world.water_level(p.x, p.z)) + 0.1
		var c: Creature = G.fauna.add(HERD[i][0], p)
		c._yaw = a
		c.rotation.y = a


## Город с портом: стоим на причале, суда на рейде и у стенки, грузчики за работой.
func _port(t: Node) -> void:
	var d: RefCounted = load("res://tests/run_dockside.gd").new()
	d.T = t
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = floorf(G.sky.time) + 0.36
	var w: Dictionary = await d._city()
	if w.is_empty() or not w.has("port"):
		print("порта рядом нет")
		return
	var p: Vector3 = G.arr_xf(w.port.xf) * Vector3(0, 0, 4)
	p.y = maxf(G.world.top(p.x, p.z), G.world.water_level(p.x, p.z)) + 1.2
	await t.put(p)
	await t.sec(45.0)
	_herd()
	var near: Array = G.game.vehicles.get_children().filter(func(q: Node) -> bool: return q is Vehicle and (q as Vehicle).global_position.distance_to(p) < 330.0)
	await _m(t, "порт, людей %d, рейсов %d, судов рядом %d" % [G.folk.people.size(), G.folk.harbor.trips.size(), near.size()])


## Время самого потока, без ожидания видеосервера. Окно рисует процессор, кадры там долгие, и на каждый приходится по нескольку шагов
## физики. На телефоне при 60 кадрах шаг один, поэтому считаем их отдельно: «кадр» - это работа кадра и один шаг.
func _m(t: Node, n: String) -> void:
	await t.sec(0.6)
	var tree: SceneTree = t.get_tree()
	var c := {"steps": 0, "at": 0}
	var beat := func() -> void:
		if c.at == 0:
			c.at = BuiltoStructure.cpu_time()
		c.steps += 1
	var all := 0.0
	var phys := 0.0
	var steps := 0
	var own: Array[float] = []  # работа кадра без шагов физики
	var step: Array[float] = []  # средний шаг физики в этом кадре
	await tree.process_frame
	tree.physics_frame.connect(beat)
	var was := BuiltoStructure.cpu_time()
	for i in 90:
		c.steps = 0
		c.at = 0
		await tree.process_frame
		var now := BuiltoStructure.cpu_time()
		var ph: float = (now - int(c.at)) / 1000.0 if c.steps > 0 else 0.0
		all += (now - was) / 1000.0
		own.append((now - was) / 1000.0 - ph)
		if c.steps > 0:
			step.append(ph / int(c.steps))
		phys += ph
		steps += int(c.steps)
		was = now
	tree.physics_frame.disconnect(beat)
	own.sort()
	step.sort()
	var mean: float = own.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / own.size()
	var one := phys / maxi(1, steps)
	print("%-46s всего %.2f мс, шагов %.1f; кадр %.2f = работа %.2f + шаг %.2f; девять из десяти: работа до %.1f, шаг до %.2f; худшие %.1f и %.2f" % [n, all / 90.0, steps / 90.0, mean + one, mean, one, own[81], step[step.size() * 9 / 10] if not step.is_empty() else 0.0, own[-1], step[-1] if not step.is_empty() else 0.0])
