extends RefCounted
## Запись прежней версии (/tmp/<имя>.world и /tmp/<имя>.facts, имя - последним словом) открывается нынешней: отряд, команда, судно, груз, рюкзак и деревни
## на месте, потом живёт, пишется и открывается снова.


func run(t: Node, _seed: int) -> void:
	var a := OS.get_cmdline_user_args()
	var name: String = a[3] if a.size() > 3 else ""
	if name == "" or not FileAccess.file_exists("/tmp/%s.facts" % name):
		print("    записи /tmp/%s.world и .facts нет" % name)
		return
	var f: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("/tmp/%s.facts" % name))
	var dir := "old_open"
	DirAccess.make_dir_recursive_absolute("%s/%s" % [Saver.DIR, dir])
	DirAccess.copy_absolute("/tmp/%s.world" % name, "%s/%s/world.bin" % [Saver.DIR, dir])
	print("    запись версии ", f.v, ", правила ", f.rules)
	await t.begin(int(f.seed), dir, int(f.rules))
	for turn in 2:
		var P := G.player
		var tag := "сразу" if turn == 0 else "после новой записи"
		t.ok(absf(G.sky.time - float(f.time)) < (0.05 if turn == 0 else 9.0), "%s: время %.2f" % [tag, G.sky.time])
		var s := G.folk.squad
		var men: Array = s.mates.map(func(m: Dictionary) -> String: return m.name)
		for n: String in f.squad:
			t.ok(men.any(func(q: String) -> bool: return q.get_slice(" ", 0) == n.get_slice(" ", 0)), "%s: %s в отряде" % [tag, n])
		var crew := 0
		var ship: Vehicle = null
		for c in G.folk.fleet.crews():
			crew += c.mates.size()
		for n: Node in G.game.vehicles.get_children():
			if n is Vehicle and (n as Vehicle).folk == "" and (ship == null or (n as Vehicle).parts.size() > ship.parts.size()):
				ship = n
		t.ok(crew == (f.crew as Array).size(), "%s: команда %d из %d" % [tag, crew, (f.crew as Array).size()])
		t.ok(ship != null and not ship.sunk and ship.global_position.distance_to(G.vec(f.ship)) < 15.0, "%s: судно на месте" % tag)
		if ship:
			var most: int = f.boats.map(func(b: Array) -> int: return int(b[0])).max()
			t.ok(ship.parts.size() >= most * 0.98, "%s: деталей на судне %d из %d" % [tag, ship.parts.size(), most])
			print("    хлеба в трюме %d, было %d" % [Hold.count(ship, "bread"), int(f.bread)])
		t.ok(P.bag.count("plank") == int(f.plank) and P.bag.count("coin") == int(f.coin), "%s: рюкзак цел, досок %d, монет %d" % [tag, P.bag.count("plank"), P.bag.count("coin")])
		var mine := G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.folk == 0 and p.v == null).size()
		t.ok(mine >= int(f.mine) * 0.97, "%s: своих деталей %d из %d" % [tag, mine, int(f.mine)])
		for id: String in f.pops:
			var v: Dictionary = G.folk.villages.get(id, {})
			t.ok(not v.is_empty() and v.name == f.pops[id][0] and absi(int(v.pop) - int(f.pops[id][1])) <= (0 if turn == 0 else 3), "%s: %s, людей %s из %d" % [tag, f.pops[id][0], v.get("pop", "нет"), int(f.pops[id][1])])
		Engine.time_scale = 4.0
		await t.sec(45.0)
		Engine.time_scale = 1.0
		t.ok(not P.dead and P.global_position.y > -3.0, "%s: игрок жив, на палубе %s, место %s" % [tag, P.deck != null, P.global_position.snappedf(0.1)])
		if ship and is_instance_valid(ship):
			t.ok(not ship.sunk and ship.global_basis.y.y > 0.9 and ship.water < ship._room * 0.05, "%s: судно стоит ровно и сухо, вода %.2f" % [tag, ship.water])
			for c in G.folk.fleet.crews():
				if c.vessel == ship:
					t.ok(c.mates.all(func(m: Dictionary) -> bool: return c.person(m) != null and c._aboard(c.person(m))), "%s: вся команда на борту" % tag)
		await t.shot("old_%s_%d" % [str(f.v).replace(".", ""), turn])
		# В лагерь: люди живы и места целы.
		if not (f.camp as Array).is_empty():
			await t.stand(G.vec(f.camp) + Vector3(3, 0.8, 3))
			await t.sec(12.0)
			t.ok(s.mates.all(func(m: Dictionary) -> bool: return s.person(m) != null), "%s: отряд в лагере, мест %d" % [tag, s.beds().size()])
			await t.shot("old_%s_%d_лагерь" % [str(f.v).replace(".", ""), turn])
			if ship and is_instance_valid(ship):
				P.global_position = ship.global_transform * (Mate.on_deck(ship, Vector3.ZERO) + Vector3(0, 0.5, 0))
				await t.sec(2.0)
		if turn == 0:
			G.saver.save()
			t.P = null
			await t.game.dispose()
			await t.sec(0.3)
			await t.begin(int(f.seed), dir, int(f.rules))
	G.saver.path = ""
	Saver.erase(dir)
