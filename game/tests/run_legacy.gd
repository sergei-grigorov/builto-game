extends RefCounted
## Мир, сохранённый версией 1.3.1 (папка в BUILTO_OLD), открывается нынешней: всё на месте, сохраняется и открывается снова.


func run(t: Node, seed_v: int) -> void:
	var from := OS.get_environment("BUILTO_OLD")
	if from == "":
		print("    BUILTO_OLD не задан")
		return
	var dir := "legacy"
	var to := "%s/%s" % [Saver.DIR, dir]
	DirAccess.make_dir_recursive_absolute(to)
	for f in DirAccess.get_files_at(from):
		DirAccess.copy_absolute(from + "/" + f, to + "/" + f)
	await t.begin(seed_v, dir, 4)
	for turn in 2:
		var P := G.player
		var mine := G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.folk == 0 and p.v == null)
		print("    построек ", G.build.parts.size(), " своих ", mine.size(), " место ", P.global_position, " время ", G.sky.time)
		t.ok(P.active and P.global_position.distance_to(Vector3(278.1, 12.3, 108.4)) < 3.0, "игрок там, где сохранился")
		t.ok(P.bag.count("plank") == 20 and P.bag.count("axe_iron") == 1 and P.bag.count("rope") == 5, "рюкзак цел")
		t.ok(mine.any(func(p: Build.Piece) -> bool: return p.item == "chest"), "сундук на месте")
		var v: Dictionary = G.folk.around(P.global_position, 2)[0]
		t.ok(v.name == "Рассвет" and absi(int(v.rep) - 33) <= 6, "деревня помнит игрока: %s %d" % [v.name, v.rep])
		await t.sec(20.0)
		t.ok(G.build.parts.size() > 800, "деревня стоит: %d" % G.build.parts.size())
		t.ok(G.folk.people.size() > 3 if "people" in G.folk else true, "жители живы")
		if turn == 0:
			P.global_position = Vector3(278.1, G.world.top(278.1, 108.4) + 0.2, 108.4)
			await t.sec(0.5)
			G.saver.save()
			var g: Game = t.game
			t.P = null
			await g.dispose()
			await t.sec(0.3)
			await t.begin(seed_v, dir, 4)
	Saver.erase(dir)
	G.saver.path = ""
