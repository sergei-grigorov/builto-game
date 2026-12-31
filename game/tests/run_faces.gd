extends RefCounted
## Углы граней сетки: те же, что у движка, и спрашивать о них могут несколько потоков разом. Буква o - прежним способом, get_faces: игра падает.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	var a := OS.get_cmdline_user_args()
	var old: bool = a.size() > 3 and a[3] == "o"
	var bad := PackedStringArray()
	var n := 0
	for id: String in ["p_log", "p_plank", "p_beam", "p_block", "f_table", "p_window", "f_chest", "f_barrel", "f_bed", "f_table", "f_chair"]:
		var m: Mesh = G.mesh(id)
		if m == null:
			continue
		n += 1
		var mine := G.faces(m)
		var its := (m.duplicate() as Mesh).get_faces()
		var far := 0.0
		for i in mini(mine.size(), its.size()):
			far = maxf(far, mine[i].distance_to(its[i]))

		if mine.size() != its.size() or far > 0.0003:
			bad.append("%s: %d и %d, врозь на %.4f" % [id, mine.size(), its.size(), far])
	t.ok(n >= 6 and bad.is_empty(), "грани те же, сеток %d: %s" % [n, ", ".join(bad)])
	# Одна сетка на четверых: так силуэты теней соседних участков лепятся при входе в мир.
	var base: Array = (G.mesh("f_table") as Mesh).surface_get_arrays(0)
	var size := G.faces(G.mesh("f_table")).size()
	var wrong := [0]
	for i in 150:
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, base)
		var hands: Array[Thread] = []
		for k in 4:
			var h := Thread.new()
			h.start(func() -> int: return (m.get_faces() if old else G.faces(m)).size())
			hands.append(h)
		# Ждём не стоя: без своего потока отрисовки на вопросы о сетках отвечает главный.
		while hands.any(func(h: Thread) -> bool: return h.is_alive()):
			await t.get_tree().process_frame
		for h in hands:
			if int(h.wait_to_finish()) != size:
				wrong[0] += 1
		if i % 10 == 9:
			await t.get_tree().process_frame
	t.ok(wrong[0] == 0, "четыре потока спросили об одной сетке 150 раз, ответов не тех %d" % wrong[0])
