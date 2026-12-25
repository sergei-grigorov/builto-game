extends RefCounted
## Во что обходится живое и растущее: лес, луг, река, деревня, берег. Буквы: f m r v b - места, c - процессор: сколько миллисекунд за шаг
## едят звери, птицы, рыбы, вещи на земле и растения. С картинкой - ещё и вызовы с треугольниками по видам (таблица из run_drawcount.gd).
## Звери расставлены одинаково, поэтому две версии игры сравнивать можно.

const HERD: Array = [["deer", 9.0], ["doe", 13.0], ["rabbit", 7.0], ["boar", 18.0], ["fox", 22.0], ["deer", 27.0], ["cow", 31.0], ["sheep", 36.0], ["horse", 41.0], ["doe", 47.0], ["goat", 52.0], ["sheep", 58.0], ["cow", 64.0], ["deer", 70.0], ["horse", 76.0], ["doe", 82.0]]

var T: Node


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	var w: Dictionary = {}
	for q in G.folk.around(G.player.global_position, 6):
		if w.is_empty() and not q.get("wild", false):
			w = q
	var a := OS.get_cmdline_user_args()
	await go(t, w.fire, a[3] if a.size() > 3 else "fmrvbc")
	t.ok(true, "замер")


func go(t: Node, village: Vector3, only: String) -> void:
	T = t
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.42
	for q: Array in [["f", "лес"], ["m", "луг"], ["r", "река"], ["v", "деревня"], ["b", "берег"]]:
		if not only.contains(q[0]):
			continue
		var p := place(q[0], village)
		if p == Vector3.INF:
			print("== %s: места не нашлось" % q[1])
			continue
		var P := G.player
		P.set_physics_process(false)
		P.global_position = p + Vector3(0, 0.3, 0)
		P.velocity = Vector3.ZERO
		P.reset_physics_interpolation()
		P.yaw = _yaw
		P.pitch = -0.04
		P.health = 100.0
		await t.sec(14.0)
		for i in 600:
			if G.terrain._want.is_empty() and G.terrain._running == 0 and G.flora._queue.is_empty():
				break
			await t.get_tree().process_frame
		P.global_position.y = G.world.surface(p.x, p.z, p.y + 3.0) + 0.1
		_herd(P.global_position)
		await t.sec(2.0)
		G.sky.time = 3.42
		if DisplayServer.get_name() != "headless":
			await shots(q[1])
		if only.contains("c"):
			await cpu(q[1])


func shots(what: String) -> void:
	var C: RefCounted = load("res://tests/run_drawcount.gd").new()
	C.T = T
	C._letters = "vf"
	await C._still(what, true)


var _yaw := 0.0


## Место этого рода поближе к деревне, но не в ней самой; _yaw - куда смотреть.
func place(k: String, v: Vector3) -> Vector3:
	var W := G.world
	if k == "v":
		_yaw = 0.0
		var o := v + Vector3(0, 0, 34)
		o.y = W.top(o.x, o.z)
		return o
	var best := Vector3.INF
	var most := 0.0
	for r in range(160, 1500, 40):
		for i in 24:
			var a := i * TAU / 24.0
			var p := v + Vector3(cos(a), 0, sin(a)) * r
			var h := W.top(p.x, p.z)
			var b := W.biome(p.x, p.z)
			if h < 0.8 or W.water_level(p.x, p.z) > h or G.folk.inside(p, 90.0):
				continue
			p.y = h
			match k:
				"f", "m":
					if b != (3 if k == "f" else 2):
						continue
					var n := 0
					for x in range(-1, 2):
						for z in range(-1, 2):
							n += W.scatter(Flora.cell(p).x + x, Flora.cell(p).y + z, Flora.CELL).size() / 8
					if k == "m":
						n = 1000 - n
					if n > most:
						most = n
						best = p
						_yaw = a
				"r", "b":
					for j in 12:
						var u := Vector3(cos(j * TAU / 12.0), 0, sin(j * TAU / 12.0))
						var q := p + u * 9.0
						var l := W.water_level(q.x, q.z)
						if l > -900.0 and l - W.top(q.x, q.z) > 1.2 and G.water.is_sea(q) == (k == "b") and p.y - l < 2.5:
							_yaw = atan2(-u.x, -u.z)
							return p
		if best != Vector3.INF and r > 500:
			break
	return best


func _herd(c: Vector3) -> void:
	for q: Creature in G.fauna.list.duplicate():
		q.queue_free()
	G.fauna.list.clear()
	G.fauna.set_process(false)  # чтобы новых не прибавилось
	seed(5)
	for i in HERD.size():
		var a := _yaw + PI * 0.5 + (float(i * 7 % 16) / 15.0 - 0.5) * 1.3  # веером перед глазами
		var p := c + Vector3(cos(a), 0, -sin(a)) * float(HERD[i][1])
		p.y = G.world.top(p.x, p.z)
		if G.world.water_level(p.x, p.z) > p.y:
			p.y = G.world.water_level(p.x, p.z)
		var q := G.fauna.add(HERD[i][0], p + Vector3(0, 0.1, 0))
		q._yaw = a + i
		q.rotation.y = q._yaw


## Что сколько ест за шаг: зовём сами и меряем только их.
func cpu(what: String) -> void:
	G.fauna.set_process(true)
	await T.sec(6.0)
	G.fauna.set_process(false)
	var all: Array = [["звери", G.fauna.list, "_physics_process"], ["рыбы", G.fauna.fishes, "_process"], ["птицы", G.fauna.birds, "_process"], ["фауна", [G.fauna], "_process"], ["вещи", [G.loose], "_process"], ["вещь", G.loose.get_children(), "_physics_process"], ["растения", [G.flora], "_process"], ["силки", [G.snares], "_process"], ["огни", G.fires.list, "_process"]]
	var out: Array[String] = []
	for q: Array in all:
		var list: Array = (q[1] as Array).filter(func(n: Variant) -> bool: return is_instance_valid(n) and (n as Node).has_method(q[2]))
		for n: Node in list:
			n.call("set" + q[2], false)
		var u := 0
		for i in 180:
			await T.get_tree().physics_frame
			var s := Time.get_ticks_usec()
			for n: Variant in list:
				if is_instance_valid(n):
					n.call(q[2], 1.0 / 60.0)
			u += Time.get_ticks_usec() - s
		for n: Variant in list:
			if is_instance_valid(n):
				n.call("set" + q[2], true)
		out.append("%s %d шт %.3f мс" % [q[0], list.size(), u / 180000.0])
	print("-- %s, процессор за шаг: %s" % [what, "; ".join(out)])
