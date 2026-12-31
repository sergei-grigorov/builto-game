extends RefCounted
## Имена мест: соседние деревни зовут по-разному, а в мире, начатом раньше, имена прежние.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	var F := G.folk
	var n := 0
	var same := []
	var names := {}
	for x in range(-3, 4):
		for y in range(-3, 4):
			for i in 3:
				var a := F._named(Vector2i(x, y), i, 0)
				names[a] = true
				for dx in range(-3, 4):
					for dy in range(-3, 4):
						for j in 3:
							if Vector3i(dx, dy, j) != Vector3i(0, 0, i):
								n += 1
								if F._named(Vector2i(x + dx, y + dy), j, 0) == a:
									same.append([x, y, i, dx, dy, j])
	t.ok(n > 10000 and same.is_empty(), "соседей с одним именем нет: пар %d, %s" % [n, same.slice(0, 3)])
	t.ok(names.size() == Folk.PLACES.size() and names.size() == 49, "в ходу все имена: %d" % names.size())
	var near := F.around(G.player.global_position, 12)
	print("    рядом: ", near.map(func(v: Dictionary) -> String: return "%s %d м" % [v.name, int(G.flat(v.p).distance_to(G.flat(G.player.global_position)))]))
	t.ok(near.size() > 4 and near.slice(0, 6).all(func(v: Dictionary) -> bool: return near.slice(0, 6).filter(func(q: Dictionary) -> bool: return q.name == v.name).size() == 1), "у шести ближних имена разные")
	var was := G.rules
	G.rules = 7
	t.ok(F._named(Vector2i(3, 4), 1, 33) == Folk.PLACES[13], "в прежнем мире - прежнее имя")
	G.rules = was
