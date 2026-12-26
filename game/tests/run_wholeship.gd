extends RefCounted
## Большое судно показывается только целиком: с первого видимого кадра у каждого куска борта и палубы виден ровно один вид, на любом
## расстоянии, на подходе и после починки. Арг: виды судов через запятую.

var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.1
	G.player.set_physics_process(false)
	var a := OS.get_cmdline_user_args()
	var kinds: Array = Array(a[3].split(",")) if a.size() > 3 else ["indiaman3", "liner1"]
	var c := G.player.global_position
	var at := Vector3.INF
	for r: float in [300.0, 500.0, 800.0, 1200.0]:
		for i in 24:
			var p := c + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * r
			if at == Vector3.INF and Dockside._floats(p, 0.0, 60.0, 8.0) and Dockside._floats(p, PI * 0.5, 60.0, 8.0):
				at = Vector3(p.x, G.world.water_level(p.x, p.z), p.z)
	for k: String in kinds:
		await _one(k, at)


func _eye(p: Vector3) -> void:
	G.player.global_position = p - Vector3(0, G.player._eye, 0)
	G.player.reset_physics_interpolation()


## Куски, у которых видно не ровно один вид: [сколько, сколько всего].
static func holes(v: Vehicle) -> Vector2i:
	var bad := 0
	var all := 0
	for q: Dictionary in v._forms.values():
		for g: float in q.n:
			var n: Array = q.n[g]
			var seen := 0
			for i: int in [0, 1, 3]:
				var m: MeshInstance3D = n[i]
				if m and m.is_visible_in_tree() and m.layers & 1 and m.mesh and m.mesh.get_surface_count() > 0 and m.visibility_range_begin == 0.0 and m.visibility_range_end == 0.0:
					seen += 1
			all += 1
			bad += int(seen != 1)
	return Vector2i(bad, all)


func _one(k: String, at: Vector3) -> void:
	_eye(at + Vector3(54.0, 8.0, 10.0))  # у самого порога между простым и средним видом
	await T.sec(2.0)
	var from := Time.get_ticks_msec()
	var v := Whole.spawn(Kinds.order(k), Transform3D(Basis.IDENTITY, at))
	v.freeze = true
	var made := Time.get_ticks_msec() - from
	var want := 0
	var forms := {}
	for p in v.parts:
		if not Rig.soft(p) and not p.fix in ["lashed", "sling"] and Shaped.of(p.data) and p.data.form != "rudder":
			(forms.get_or_add(int(p.data.get("keel", p.data.get("rid", 0))), []) as Array).append(p)
	for list: Array in forms.values():
		want += Shaped._tiers(list, Shaped._head(list)[0]).size()
	var early := 0
	var worst := 0.0
	var u := Time.get_ticks_usec()
	while (not v.visible or v._forms.is_empty()) and Time.get_ticks_msec() - from < 240000:
		early += int(v.visible)
		await T.get_tree().process_frame
		worst = maxf(worst, (Time.get_ticks_usec() - u) / 1000.0)
		u = Time.get_ticks_usec()
	var h := holes(v)
	print("    %s: деталей %d, поставлено за %d мс, видно через %d мс, худший кадр ожидания %.0f мс" % [k, v.parts.size(), made, Time.get_ticks_msec() - from, worst])
	T.ok(v.visible and early <= 1 and h.x == 0 and h.y == want, "%s: первый видимый кадр - все куски на месте: %d из %d, пустых кадров с одними мачтами %d" % [k, h.y - h.x, want, maxi(0, early - 1)])
	var bad := 0
	for i in 120:
		# Подход и отход: оба порога, туда и обратно, и с прыжком.
		var d: float = 70.0 - i if i < 60 else 8.0 + (i - 60) if i < 110 else [54.0, 57.0, 9.0, 8.6, 200.0][i % 5]
		_eye(at + Vector3(d, 6.0, 0.0))
		await T.get_tree().process_frame
		await T.get_tree().process_frame
		bad += int(holes(v).x > 0)
	T.ok(bad == 0, "%s: на подходе и отходе дыр нет: кадров с дырой %d" % [k, bad])
	# Правка доски: пока лепится новое, стоит прежнее.
	var p: Build.Piece = v.parts.filter(func(q: Build.Piece) -> bool: return q.data.get("form", "") == "skin")[7]
	p.data.ver = int(p.data.get("ver", 0)) + 1
	p.view = null
	v._dirty = true
	bad = 0
	for i in 30:
		await T.get_tree().process_frame
		bad += int(holes(v).x > 0 or holes(v).y != want or not v.visible)
	T.ok(bad == 0, "%s: после правки борта судно целое в каждом кадре" % k)
	v.lost = true
	v.queue_free()
	await T.sec(0.5)
