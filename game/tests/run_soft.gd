extends RefCounted
## Мягкий стиль построек: сруб вблизи, крыша, мебель и детали рядком. Арг: h - сруб, f - мебель, p - детали.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "hfp"
	var w: Dictionary = {}
	for q in G.folk.around(G.player.global_position, 6):
		if w.is_empty() and q.style == "wood":
			w = q
	Ages.hurry(w)
	await t.put(w.p + Vector3(6, 1.0, 6))
	await t.sec(9.0)
	if only.contains("h"):
		var n := 0
		for i in (w.done as Array).size():
			if w.done[i] in ["house", "hall", "barn", "rich"] and n < 2:
				var at := G.vec(w.plots[i])
				var d: Vector3 = (w.fire - at).normalized()
				var s := d.cross(Vector3.UP)
				for id: int in G.build.parts:
					var q = G.build.parts[id]
					if q.size.x > 3.0 and q.size.z > 3.0 and q.xf.origin.distance_to(at) < 6.0:
						print("цоколь ", n, " ", w.done[i], " ", q.item, " ", q.mesh, " ", q.size, " верх ", q.xf.origin.y + q.size.y * 0.5, " земля ", G.world.height(at.x, at.z), " камней ", (Build.coat(q)[1] as Array).size(), " участок ", G.build._region_dist(q.rk))
				await Y._look(t, at + Vector3(0, 1.3, 0) + d * 1.5, d * 5.0 + s * 3.6 + Vector3(0, 0.5, 0), "sf_house%d" % n)
				await Y._look(t, at + Vector3(0, 1.0, 0) + d * 2.0 + s * 2.4, d * 2.0 + s * 1.7 + Vector3(0, 0.25, 0), "sf_corner%d" % n)
				n += 1
	G.hud.visible = false
	G.player.hands.visible = false
	if only.contains("f"):
		await _row(t, Y, w, ["f_workbench", "f_table", "f_chair", "f_bench", "f_bed", "f_chest", "f_barrel", "f_shelf", "f_loom", "f_rug", "f_oven_big", "f_stove", "f_well", "f_anvil", "f_cart"], 2.3, "sf_furn")
	if only.contains("p"):
		await _row(t, Y, w, ["p_log", "p_peeled", "p_birch", "p_beam", "p_plank", "p_block", "p_ashlar", "p_brick", "p_plaster", "p_tiles", "p_thatch", "p_shingle", "p_stone0", "p_adobe", "p_glass"], 1.7, "sf_parts")


const SIZE: Dictionary = {"p_log": Vector3(2.0, 0.3, 0.3), "p_peeled": Vector3(2.0, 0.3, 0.3), "p_birch": Vector3(2.0, 0.24, 0.24), "p_beam": Vector3(2.0, 0.2, 0.2), "p_plank": Vector3(2.0, 0.05, 0.25), "p_block": Vector3(0.6, 0.4, 0.4), "p_ashlar": Vector3(1.4, 1.2, 0.5), "p_brick": Vector3(0.4, 0.2, 0.2), "p_plaster": Vector3(1.4, 1.2, 0.3), "p_tiles": Vector3(1.4, 0.12, 1.4), "p_thatch": Vector3(1.4, 0.25, 1.2), "p_shingle": Vector3(1.4, 0.12, 1.4), "p_stone0": Vector3(0.6, 0.5, 0.5), "p_adobe": Vector3(0.4, 0.2, 0.2), "p_glass": Vector3(1.0, 1.0, 0.05)}


func _row(t: Node, Y: RefCounted, w: Dictionary, names: Array, step: float, shot: String) -> void:
	var root := Node3D.new()
	G.game.add_child(root)
	var c: Vector3 = w.fire + Vector3(0, 14.0, 0)
	var floor_ := MeshInstance3D.new()
	floor_.mesh = G.mesh("p_plaster")
	floor_.material_override = G.mat("multi:built")
	root.add_child(floor_)
	floor_.global_transform = Transform3D(Basis.from_scale(Vector3(step * 5.6, 0.1, step * 3.6)), c - Vector3(0, 0.05, 0))
	for i in names.size():
		var m := MeshInstance3D.new()
		m.mesh = G.mesh(names[i])
		m.material_override = G.mat("multi:built")
		root.add_child(m)
		var s: Vector3 = SIZE.get(names[i], Vector3.ONE)
		var tilt := Basis(Vector3.RIGHT, 0.75) if names[i] in ["p_tiles", "p_thatch", "p_shingle"] else Basis.IDENTITY
		m.global_transform = Transform3D(Basis(Vector3.UP, PI + 0.5) * tilt * Basis.from_scale(s), c + Vector3((i % 5 - 2) * step, (s.y * 0.5 if s != Vector3.ONE else 0.0) + (0.5 if tilt != Basis.IDENTITY else 0.0), (i / 5 - 1) * step))
	await Y._look(t, c + Vector3(0, 0.4, 0), Vector3(0, step * 1.35, step * 1.9).rotated(Vector3.UP, PI if false else 0.0), shot)
	root.queue_free()
