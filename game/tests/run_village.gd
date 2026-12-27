extends RefCounted
## Деревня: появляется, жители живут, торгуют, просят, учатся, строят.


func run(t: Node, seed_v: int) -> void:
	var a := OS.get_cmdline_user_args()
	await t.begin(seed_v)
	var P := G.player
	var want: String = a[3] if a.size() > 3 else ""
	var v := {}
	for q in G.folk.around(P.global_position, 14):
		if (want == "" or q.style == want) and (q.get("born", false) or Ages.size_now(q) < Ages.limit(q)):  # готовому хутору строить нечего
			v = q
			break
	t.ok(not v.is_empty(), "деревня найдена")
	if v.is_empty():
		return
	print("    ", v.name, " ", v.style, " до неё ", int(v.p.distance_to(P.global_position)))
	var c: Vector3 = v.p
	await t.put(t.ground(c.x - 90, c.z) + Vector3(0, 1, 0))
	await t.sec(9.0)
	print("    построено издали: ", v.done, " деталей ", G.build.parts.size())
	await t.put(t.ground(c.x - 16, c.z - 10) + Vector3(0, 1, 0))
	await t.sec(5.0)
	await t.aim(c + Vector3(0, 1.0, 0))
	await t.shot("f_%s" % v.style)
	t.stats()
	t.ok(G.folk.people.size() >= 3, "жителей на месте: %d" % G.folk.people.size())
	# Дорога лежит и в карте дёрна: иначе на земле её не видно, сплошная трава.
	var trod := 0
	var hid := 0
	for i in 900:
		var x := c.x - 15.0 + (i % 30)
		var z := c.z - 15.0 + (i / 30)
		if G.world.road(x, z) > 0.95:
			trod += 1
			hid += int(G.flora._lawn._pic.get_pixel(int(fposmod(x, 128.0) * 4.0), int(fposmod(z, 128.0) * 4.0)).r > 0.5)
	t.ok(trod > 20 and hid * 20 < trod, "дороги видны: под травой %d из %d" % [hid, trod])
	var ids := PackedInt32Array(G.build.parts.keys())
	var r: Dictionary = G.build.structure.solve(ids)
	var bad := {}
	for i: int in r.fall:
		bad[G.build.parts[i].item] = int(bad.get(G.build.parts[i].item, 0)) + 1
	for i: int in r.crack:
		bad["x" + G.build.parts[i].item] = [G.build.parts[i].size, G.build.parts[i].xf.origin.y - v.p.y]
	t.ok(r.fall.size() + r.crack.size() < 4, "постройки стоят: упало бы %d, треснуло %d из %d %s" % [r.fall.size(), r.crack.size(), ids.size(), bad])
	await t.sec(4.0)
	if G.folk.people.is_empty():
		return
	var p: Person = G.folk.people[0]
	await t.put(p.global_position + Vector3(0, 0.3, 2.2))
	await t.aim(p.global_position + Vector3(0, 1.3, 0))
	print("    ", t.names())
	await t.shot("f_man")
	t.give("coin", 200)
	t.give("glass", 3)
	t.hold("glass")
	await t.aim(p.global_position + Vector3(0, 1.3, 0))
	G.hud.open("talk", p)
	await t.sec(0.6)
	(G.hud.screen as TalkScreen)._trade()
	await t.sec(0.4)
	await t.shot("f_talk")
	var q := G.folk.quest_of(v)
	t.give(q.id, q.n)
	var coins := P.bag.count("coin")
	t.ok(G.folk.do_quest(v) and P.bag.count("coin") > coins, "просьба выполнена: %s ×%d за %d" % [q.id, q.n, q.pay])
	G.folk.teach(v, "glass")
	G.hud.close()
	# Рост: ждём следующую постройку.
	var n0: int = v.done.size()
	var lots0: Array = (v.get("lots", []) as Array).duplicate(true)
	var parts0 := G.build.parts.size()
	v.work = 3.0
	G.sky.time = floorf(G.sky.time) + 0.4
	for i in 14:  # до леса и обратно бывает далеко, а в дождь не работают
		await t.sec(20.0)
		G.sky.rain = 0.0
		if i > 3 and G.build.parts.size() > parts0:
			break
	t.ok(v.done.size() > n0 or v.has("lot") or (v.get("lots", []) as Array).any(func(l: Array) -> bool: return int(l[6]) == 1 and not (l as Array) in lots0), "начали строить: %s" % ("двор на улице" if v.has("lot") else str(v.done[-1])))
	t.ok(G.build.parts.size() > parts0, "кладут по детали: +%d" % (G.build.parts.size() - parts0))
	if v.has("site"):
		var s: Vector3 = v.site
		await t.put(t.ground(s.x + 9, s.z + 5) + Vector3(0, 0.5, 0))
		await t.aim(s + Vector3(0, 1, 0))
		await t.sec(6.0)
		await t.shot("f_build")
	G.sky.time = floorf(G.sky.time) + 0.86
	await t.sec(16.0)
	await t.put(t.ground(v.fire.x + 5, v.fire.z + 4) + Vector3(0, 0.5, 0))
	await t.aim(v.fire + Vector3(0, 0.8, 0))
	await t.sec(1.0)
	await t.shot("f_night")
	t.stats()
