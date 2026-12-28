extends RefCounted
## Посты команды на судне: каждый стоит на палубе у своего места.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.4
	G.sky.time = 3.45
	var P := G.player
	var v: Dictionary = G.folk.around(P.global_position, 2)[0]
	v.born = true
	var s := G.folk.squad
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 8, 20)
	await t.sec(5.0)
	s.sea = true  # команда судна, а не отряд на берегу
	for name: String in ["ketch", "galleon"]:
		var ship := Shipwright.spawn(name, Transform3D(Basis(Vector3.UP, 0.4), sea + Vector3(0, -0.6 if name == "ketch" else -1.6, 0)))
		await t.sec(3.0)
		s.mates = []
		var roles := ["helm", "sail", "sail", "cook", "guard"]
		for i in 5:
			var m := {"village": v.id, "index": i, "name": "Матрос %d" % i, "role": "", "job": "stay", "work": "hunter", "fed": G.sky.time, "tired": 0.0, "at": G.arr(ship.global_transform * Mate.on_deck(ship, Vector3((i % 3 - 1) * 0.8, 0, i * 0.6))), "post": G.arr(P.global_position)}
			s.mates.append(m)
			s._bring(m)
			s.set_role(m, roles[i], ship)
		s.go = true
		s.course = ship.global_rotation.y
		# Корпус галеона лепится дольше двух секунд, а до штурвала с середины палубы идут ногами.
		var wheel := Vector3.INF
		for p in ship.parts:
			if p.item == "helm":
				wheel = p.xf.origin
		await t.till(func() -> bool: return not ship.bare() and s.person(s.mates[0]) != null and (ship.global_transform.affine_inverse() * s.person(s.mates[0]).global_position).distance_to(wheel) < 1.5, 60.0)
		await t.sec(2.0)
		for m: Dictionary in s.mates:
			var b := s.person(m).brain as Mate
			print("    ", name, " ", m.role, " ", b.post)
		var helm: Vector3
		for p in ship.parts:
			if p.item == "helm":
				helm = p.xf.origin
		var h := s.person(s.mates[0])
		t.ok((ship.global_transform.affine_inverse() * h.global_position).distance_to(helm) < 1.5, "рулевой у штурвала: %.1f м" % (ship.global_transform.affine_inverse() * h.global_position).distance_to(helm))
		print("    рулевой ", h.global_position - ship.global_position, " виден ", h.visible, " ", h._sk.global_position - h.global_position, " ", h.state, " сон ", h._lying)
		await Y._look(t, ship.global_transform * (helm + Vector3(0, 0.3, 0.3)), ship.global_basis * Vector3(2.0, 1.4, -2.6), "x_%s_helm" % name)
		await Y._look(t, ship.global_position + Vector3(0, ship._len * 0.12, 0), ship.global_basis * Vector3(ship._len * 0.5, ship._len * 0.3, -ship._len * 0.4), "x_%s" % name)
		for m: Dictionary in s.mates.duplicate():
			s.person(m).queue_free()
			G.folk.people.erase(s.person(m))
		s.mates = []
		ship.queue_free()
		await t.sec(0.5)
