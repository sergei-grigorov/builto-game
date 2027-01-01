extends RefCounted
## Вещи, что ушли в землю торчком или ребром (запись Володи 01.01: палка у костра прыгала без конца): их поднимают один раз, кладут плашмя, и
## они лежат. Буквы: s - палка стоймя на разной глубине, a - все вещи игры ребром, серединой вровень с травой.

const TWICE := 3  # больше стольких подъёмов - прыгает

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "sa"
	await t.begin(seed_v)
	G.opt.tips = false
	G.player.spared = true
	G.sky.set_weather("clear", 9.0)
	await t.till(func() -> bool: return G.player._landing == 0.0, 20.0)
	await t.sec(3.0)
	for k: String in only:
		await call("_" + k)


## Сколько раз каждую из них за это время подняли рывком после того, как она просела: крупное, чему тесно, выталкивает вверх в несколько шагов.
func _count(all: Array[LooseItem], s: float) -> Dictionary:
	var y := {}
	var n := {}
	var sunk := {}
	for i in int(s * Engine.physics_ticks_per_second):
		await T.get_tree().physics_frame
		for b: LooseItem in all:
			if not is_instance_valid(b):
				continue
			var now := b.global_position.y
			if now - float(y.get(b, 1e9)) > 0.15 and sunk.get(b, true):
				n[b] = int(n.get(b, 0)) + 1
				sunk[b] = false
			elif float(y.get(b, now)) - now > 0.02:
				sunk[b] = true
			y[b] = now
	return n


func _at(i: int, h: float) -> Vector3:
	var a := i * TAU / 24.0
	var r := 4.0 + (i % 5) * 2.0
	var p := G.player.global_position + Vector3(cos(a) * r, 0, sin(a) * r)
	p.y = G.world.top(p.x, p.z) + h
	return p


func _s() -> void:
	for h: float in [-0.35, -0.1, 0.0, 0.1, 0.3, 0.6]:
		var all: Array[LooseItem] = []
		for i in 24:
			all.append(G.loose.spawn({"id": "stick", "n": 2}, Transform3D(Basis(Vector3.UP, i * 0.7) * Basis(Vector3.BACK, PI * 0.5), _at(i, h)), Vector3.ZERO))
		var n := await _count(all, 5.0)
		await T.till(func() -> bool: return all.all(func(b: LooseItem) -> bool: return b.freeze), 20.0)
		var up := all.filter(func(b: LooseItem) -> bool: return absf(b.along().normalized().y) > 0.6).size()
		var deep := all.filter(func(b: LooseItem) -> bool: return G.world.density(b.global_position) > 0.2).size()
		var awake := all.filter(func(b: LooseItem) -> bool: return not b.freeze).size()
		T.ok(n.values().all(func(k: int) -> bool: return k < TWICE) and deep == 0, "палка стоймя, середина на %.2f м: не прыгает, подъёмов %s, в земле %d" % [h, n.values(), deep])
		T.ok(up < 3 and awake < 3, "улеглись: торчком %d, не спят %d из 24" % [up, awake])
		for b: LooseItem in all:
			b.queue_free()
		await T.sec(0.2)


func _a() -> void:
	var ids: Array = Items.all.keys().filter(func(id: String) -> bool: return id != "lograft")
	var bad := []
	var deep := []
	for k in range(0, ids.size(), 24):
		var all: Array[LooseItem] = []
		for id: String in ids.slice(k, k + 24):
			for j in 2:
				all.append(G.loose.spawn({"id": id, "n": 1}, Transform3D(Basis(Vector3.UP, all.size()) * Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.RIGHT, j * 1.0), _at(all.size(), 0.05)), Vector3.ZERO))
		var n := await _count(all, 5.0)
		for b: LooseItem in all:
			if is_instance_valid(b):
				if int(n.get(b, 0)) >= TWICE:
					bad.append("%s %d" % [b.st.id, n[b]])
				elif G.world.density(b.global_position) > 0.3:
					deep.append("%s %.1f" % [b.st.id, G.world.density(b.global_position)])
				b.queue_free()
		await T.sec(0.2)
	T.ok(bad.is_empty(), "вещей %d, ни одна не прыгает: %s" % [ids.size(), bad])
	T.ok(deep.is_empty(), "и ни одна не в земле: %s" % [deep])
