extends RefCounted
## Суда и вода в мягкой графике: g - галеон под парусами сбоку и с палубы, s - берег и прибой. Числа отрисовки - для сравнения.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	t.hold("")
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "gs"
	var P := G.player
	G.hud.pad.modulate.a = 0.0
	P.hands.visible = false
	if only.contains("s"):
		for q in G.folk.around(P.global_position, 5):
			if not G.folk._shore(q):
				continue
			var s := G.folk._shore_xf(q)
			await t.put(s.origin + Vector3(0, 2.0, 0))
			await t.sec(6.0)
			await Y._look(t, s.origin + Vector3(0, -0.2, 0), s.basis * Vector3(9, 2.6, 5), "ss_shore")
			t.stats()
			await Y._look(t, s.origin + s.basis * Vector3(0, 0, -8), s.basis * Vector3(16, 7, 14), "ss_bay")
			break
	if only.contains("g"):
		P.set_physics_process(false)
		var s: Vector3 = Y._sea()
		P.global_position = s + Vector3(0, 8, 24)
		await t.sec(6.0)
		t.stats()
		var t0 := Time.get_ticks_msec()
		var v := Shipwright.spawn("galleon", Transform3D(Basis(Vector3.UP, 0.5), s + Vector3(0, 0.2, 0)))
		print("    галеон: деталей ", v.parts.size(), " за ", Time.get_ticks_msec() - t0, " мс")
		await load("res://tests/run_ships.gd").ready(t, v)
		await t.sec(5.0)
		for p: Build.Piece in v.rig.spars + v.rig.lines:
			if p.data.has("sail"):
				p.data.up = 1.0
		await t.sec(2.0)
		for p: Build.Piece in v.rig.spars + v.rig.lines:
			if p.data.has("sail"):
				p.data.up = 1.0
				p.data.blow = 0.9
		var n := 0
		for m: Node in v.find_children("*", "MeshInstance3D", true, false):
			var o := (m as MeshInstance3D).mesh
			if o and (m as MeshInstance3D).is_visible_in_tree():
				for i in o.get_surface_count():
					var x: int = (o as ArrayMesh).surface_get_array_index_len(i) if o is ArrayMesh else 0
					var y: int = (o as ArrayMesh).surface_get_array_len(i) if o is ArrayMesh else 0
					n += (x if x > 0 else y) / 3
		print("    треугольников в сетках судна ", n)
		var L := 24.0
		v.freeze = true
		await Y._look(t, v.global_position + Vector3(0, 5.5, 0), v.global_basis * Vector3(L * 0.95, L * 0.16, -L * 0.62), "ss_side")
		P.set_physics_process(false)
		t.stats()
		await Y._look(t, v.global_position + Vector3(0, 2.0, 0), v.global_basis * Vector3(L * 0.36, L * 0.10, L * 0.34), "ss_close")
		P.set_physics_process(false)
		await load("res://tests/run_ships.gd").new()._decks(t, v, "galleon", "_soft")
