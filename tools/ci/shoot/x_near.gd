extends RefCounted
## Подход к деревне, где ещё не были: с 350 до 60 м ровным ходом, глаз в 32 м над землёй: ниже всё закрывает лес; кадр каждые 15 м с одной прямой. Дома не должны сдвигаться и меняться.
## В журнале - места домов на каждом шаге и самый долгий счёт главного потока между снимками.
var worst := 0.0
var sum := 0.0
var n := 0
func eye(at: Vector3, to: Vector3) -> void:
	var P := G.player
	P.global_position = at - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := to - at
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))
func point(c: Vector3, dir: Vector3, r: float) -> Vector3:
	var p := c + dir * r
	return Vector3(p.x, maxf(G.world.top(p.x, p.z), c.y) + 32.0, p.z)
func frames(t: Node, c: Vector3, dir: Vector3, from: float, to: float, secs: float) -> void:
	worst = 0.0
	sum = 0.0
	n = 0
	await t.get_tree().process_frame
	var u := Time.get_ticks_msec()
	var was := BuiltoStructure.cpu_time()
	while Time.get_ticks_msec() - u < secs * 1000.0:
		eye(point(c, dir, lerpf(from, to, (Time.get_ticks_msec() - u) / (secs * 1000.0))), c + Vector3(0, 4, 0))
		await t.get_tree().process_frame
		var now := BuiltoStructure.cpu_time()
		var ms := (now - was) / 1e3
		was = now
		worst = maxf(worst, ms)
		sum += ms
		n += 1
func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	var P := G.player
	var F := G.folk
	G.sky.set_weather("clear", 9.0)
	G.sky.time = floorf(G.sky.time) + 1.42
	var all := []
	for tier: int in [1, 2]:
		for q: Dictionary in F.around(P.global_position, 9):
			if Fate.birth(q) == tier and q.style in ["wood", "stone", "adobe"] and not q.get("wild", false) and not q.get("born", false) and not q.has("sited") and not q.get("ready", false) and Fate.doom(q) > 500.0 and Layout.fits(q) and G.flat(q.p).distance_to(G.flat(P.global_position)) > 450.0:
				all.append(q)
				break
	print("ДЕРЕВЕНЬ ДЛЯ ПОДХОДА ", all.size())
	P.set_physics_process(false)
	for k in all.size():
		var v: Dictionary = all[k]
		var c: Vector3 = v.p
		var dir := Vector3.RIGHT
		for i in 8:  # с той стороны, где суша
			var q := Vector3(cos(i * TAU / 8.0), 0, sin(i * TAU / 8.0))
			if G.world.top(c.x + q.x * 350.0, c.z + q.z * 350.0) > 1.0 and G.world.top(c.x + q.x * 180.0, c.z + q.z * 180.0) > 1.0:
				dir = q
				break
		print("ПОДХОД %d: %s, ступень %d, стиль %s, место %s, сторона %s" % [k, v.name, Fate.birth(v), v.style, c.snappedf(0.1), dir.snappedf(0.1)])
		eye(point(c, dir, 420.0), c)
		await t.sec(10.0)
		await frames(t, c, dir, 420.0, 350.0, 12.0)
		print("  с 420 до 350 м: кадров %d, счёт в среднем %.1f мс, худший %.1f мс, места %s" % [n, sum / maxf(1, n), worst, "выбраны" if v.has("sited") else "нет"])
		var was := []
		var r := 350.0
		while r >= 60.0:
			await t.shot("x_near%d_%03d" % [k, int(r)])
			var sited: Array = v.get("sited", [])
			var line := "  %3.0f м: места %s, готова %s, построек %d" % [r, "выбраны %d" % sited.size() if v.has("sited") else "нет", v.get("ready", false), (v.done as Array).size()]
			if was.is_empty() and not sited.is_empty():
				was = sited.duplicate(true)
			for i in mini(was.size(), (v.done as Array).size()):
				if (was[i] as Array).is_empty() or not v.get("ready", false):
					continue
				var far := G.flat(G.vec(v.plots[i])).distance_to(G.flat(G.vec(was[i][1])))
				if v.done[i] != was[i][0] or far > 0.3:
					line += "; №%d ждали %s, стоит %s в %.1f м" % [i, was[i][0], v.done[i], far]
			await frames(t, c, dir, r, r - 15.0, 3.0)
			print(line, "; дальше 15 м: кадров %d, счёт %.1f, худший %.1f мс" % [n, sum / maxf(1, n), worst])
			r -= 15.0
	P.set_physics_process(true)
	print("ГОТОВО x_near")
