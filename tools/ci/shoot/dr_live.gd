extends RefCounted
func go(t: Node, f: Vector3, Y: RefCounted) -> void:
	var D: RefCounted = load("res://tests/run_dress.gd").new()
	var P := G.player
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	await D._squad(t, Y)
	var s := G.folk.squad
	# Отряд в форме строем, спереди и сзади; облачко.
	var o: Vector3 = await Y._flat(t)
	await t.put(o + Vector3(0, 1.0, 5))
	await t.sec(2.0)
	for i in s.mates.size():
		s.mates[i].trade = ["cook", "guard", "build", "hunt", "guard"][i % 5]
		s.mates[i].job = "stay"
		s.mates[i].post = G.arr(o + Vector3((i - 2) * 1.1, 0, 0))
		var q := s.person(s.mates[i])
		if q:
			q.global_position = o + Vector3((i - 2) * 1.1, 0.3, 0)
	s.form = {"f": "french"}
	await t.sec(3.0)
	await Y._look(t, o + Vector3(0, 0.95, 0), Vector3(0, 0.4, 4.4), "dr_squad_fr")
	s.form = {"f": "corsair"}
	Dress._t = 0.0
	await t.sec(0.12)
	await t.shot("dr_puff")
	await t.sec(2.0)
	await Y._look(t, o + Vector3(0, 0.95, 0), Vector3(0.6, 0.4, 4.4), "dr_squad_co")
	# Свои ноги и рукава.
	P.set_physics_process(true)
	for k: String in ["british", "corsair"]:
		s.form = {"f": k}
		await t.sec(1.6)
		P.pitch = -1.15
		await t.sec(1.0)
		await t.shot("dr_me_" + k)
	P.pitch = 0.0
	G.hud.open("dress", {"s": s})
	await t.sec(0.6)
	(G.hud.screen as DressScreen)._duty = "chief"
	(G.hud.screen as DressScreen)._show()
	await t.sec(0.6)
	await t.shot("dr_screen2")
	G.hud.close()
	await D._folk(t)
	var v: Dictionary = G.folk.around(P.global_position, 1)[0]
	var n := 0
	for q: Variant in G.folk.people:
		if n < 6 and is_instance_valid(q) and is_same(q.village, v) and not q.guest:
			await Y._look(t, q.global_position + Vector3(0, 0.95, 0), -q.global_transform.basis.z * 0.0 + Vector3(-sin(q._yaw), 0.18, -cos(q._yaw)) * 2.6, "dr_folk%d" % n)
			n += 1
