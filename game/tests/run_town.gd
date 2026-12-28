extends RefCounted
## Город: рынок, ратуша, пристройки, ограда, перестройка домов. Проверяем, что всё стоит и сколько это стоит кадру.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.45
	var P := G.player
	var F := G.folk
	F.era = {"brick": true, "iron": true, "tiles": true}
	var v: Dictionary = {}
	for q in F.around(P.global_position, 2):
		if v.is_empty():
			v = q
	P.set_physics_process(false)
	P.global_position = v.p + Vector3(100, 30, 0)
	await t.sec(4.0)
	v.pop = 16
	v.knows = {"brick": true, "tiles": true}
	var kinds := {}
	while not v.get("ready", false):
		F._found_step(v)
	for i in 70:
		if kinds.has("rebuild"):
			break
		var n0 := G.build.parts.size()
		F._start_next(v)
		F._finish(v)
		if (v.done as Array).size() > 0:
			kinds[v.done[-1]] = int(kinds.get(v.done[-1], 0)) + 1
		if G.build.parts.size() == n0 and v.done[-1] in ["annex", "rebuild", "hall", "market", "wall"]:
			print("    пусто: ", v.done[-1])
	print("    построено: ", v.done)
	t.ok(v.get("town", false), "стала городом: %s" % str(kinds))
	for k: String in ["market", "hall", "rebuild", "wall"]:
		t.ok(kinds.has(k), "есть " + k)
	# К домам каталога пристроек не делают: их смотрим там, где дома прежние, - в поселении из старой записи.
	var old := {}
	for q in F.around(P.global_position, 4):
		if old.is_empty() and q != v and not q.has("hist") and not q.get("born", false) and not q.get("ready", false) and not q.has("streets") and not q.style in ["tent", "stilt"] and not q.get("wild", false):
			old = q
	t.ok(not old.is_empty(), "деревня без домов каталога: %s" % old.get("name", "-"))
	if not old.is_empty():
		old.born = true
		old.pop = 16
		old.knows = {"brick": true, "tiles": true}
		while not old.get("ready", false):
			F._found_step(old)
		old.pop = 16
		var got := {}
		for i in 60:
			if got.has("annex"):
				break
			F._start_next(old)
			F._finish(old)
			if not (old.done as Array).is_empty():
				got[old.done[-1]] = int(got.get(old.done[-1], 0)) + 1
		t.ok(got.has("annex") and not (old.get("annex", {}) as Dictionary).is_empty(), "есть annex: %s" % got)
	print("    деталей в мире ", G.build.parts.size())
	P.global_position = v.p + Vector3(20, 14, 26)
	P.reset_physics_interpolation()
	await t.sec(10.0)
	await t.aim(v.p + Vector3(0, 1, 0))
	await t.sec(1.0)
	await t.shot("T_all")
	t.stats()
	for q: Array in [["market", "T_market"], ["hall", "T_hall"], ["annex", "T_annex"], ["rebuild", "T_rebuild"]]:
		var i: int = (v.done as Array).find(q[0])
		if i < 0 or i >= (v.plots as Array).size():
			continue
		var at := G.vec(v.plots[i])
		var out := ((at - (v.p as Vector3)) * Vector3(1, 0, 1)).normalized()
		P.global_position = at + (out.rotated(Vector3.UP, 0.7) * 9.0 if q[0] == "annex" else -out.rotated(Vector3.UP, 0.5) * 9.0) + Vector3(0, 4.5, 0)
		await t.sec(1.5)
		await t.aim(at + Vector3(0, 1.2, 0))
		await t.sec(0.3)
		await t.shot(q[1])
	# У огня, на уровне глаз: из чего складывается кадр.
	P.global_position = v.fire + Vector3(2.5, 0.2, 2.5)
	P.global_position.y = G.world.top(P.global_position.x, P.global_position.z) + 0.1
	for yaw: float in [0.0, 1.6, 3.1, 4.7]:
		P.yaw = yaw
		P.pitch = 0.0
		await t.sec(1.6)
		var all := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var line := "    взгляд %.1f: всего %d" % [yaw, all]
		for n: Node3D in [G.build, G.flora, G.terrain, G.folk]:
			n.visible = false
			await t.sec(0.6)
			line += ", %s %d" % [n.get_script().get_global_name(), all - RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]
			n.visible = true
			await t.sec(0.3)
		print(line)
	await t.shot("T_eye")
	G.build._solve()
	await t.sec(6.0)
	var bad := 0
	for id: int in G.build.parts:
		if (G.build.parts[id] as Build.Piece).folk > 0:
			bad += 1
	t.ok(bad > 1200, "деталей города стоит: %d" % bad)
	t.stats()
