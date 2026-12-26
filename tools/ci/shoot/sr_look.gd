extends RefCounted
var v: Vehicle
func kx(p: Vector3) -> Vector3:
	return v.global_transform * Vector3(p.z, p.y + Shaped.KEEL.x * 0.5, -p.x)
func eye(t: Node, a: Vector3, b: Vector3, n: String) -> void:
	var P := G.player
	P.set_physics_process(false)
	var e := kx(a)
	P.global_position = e - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := kx(b) - e
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	await t.sec(0.6)
	await t.shot(n)
func go(t: Node, f: Vector3, Y: RefCounted) -> void:
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.15
	G.hud.visible = false
	var sea: Vector3 = Y._sea()
	var P := G.player
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 12, 24)
	await t.sec(5.0)
	for k: String in FileAccess.get_file_as_string("/tmp/sr_kinds").strip_edges().split(","):
		G.sky.time = 3.42
		var u := Time.get_ticks_msec()
		var list := Shipwright.parts(k, 3)
		var u2 := Time.get_ticks_msec()
		var ship := Yard.Ship.new()
		v = Shipwright.spawn(k, Transform3D(Basis.IDENTITY, sea + Vector3(0, -0.4, 0)))
		print("СУДНО ", k, " деталей ", list.size(), " чертёж мс ", u2 - u, " spawn мс ", Time.get_ticks_msec() - u2)
		await t.sec(12.0)
		v.freeze = true
		v.global_transform = Transform3D(Basis.IDENTITY, v.global_position)
		for p: Build.Piece in v.parts:
			P.health = 100.0
		var c: Dictionary = Shipwright.PLANS[k]
		var o := Shipwright._order(c)
		var L := float(c.l)
		var W := v._wide
		var rs := Draft.rooms(o, L, true)
		var main := float(o.decks[-1])
		var h := float(o.h)
		print("  комнаты ", rs)
		await eye(t, Vector3(-L * 0.62, h + L * 0.18, W * 0.5 + L * 0.42), Vector3(-L * 0.12, h + L * 0.08, 0), "sr_%s_0out" % k)
		await eye(t, Vector3(L * 0.75, h + L * 0.10, W * 0.5 + L * 0.35), Vector3(0, h + L * 0.10, 0), "sr_%s_1bow" % k)
		await eye(t, Vector3(-L * 0.5 - L * 0.28 - 2.0, h + 1.5, 1.0), Vector3(-L * 0.4, h, 0), "sr_%s_2stern" % k)
		await eye(t, Vector3(-L * 0.5 - 4.5, h + 1.6, W * 0.5 + 1.5), Vector3(-L * 0.5, h + 0.6, 0.3), "sr_%s_2tquarter" % k)
		await eye(t, Vector3(-L * 0.42, h + 1.0, W * 0.5 + 5.0), Vector3(-L * 0.36, h + 0.4, 0), "sr_%s_3side" % k)
		var aft := rs.filter(func(q: Dictionary) -> bool: return q.st == "aft")
		var fore := rs.filter(func(q: Dictionary) -> bool: return q.st == "fore")
		var fx := float(aft[0].b) if not aft.is_empty() else -L * 0.2
		await eye(t, Vector3(fx + 5.0, main + 2.3, W * 0.22), Vector3(fx, main + 1.1, 0), "sr_%s_4face" % k)
		var bx := float(fore[0].a) if not fore.is_empty() else L * 0.3
		await eye(t, Vector3(bx - 5.0, main + 2.3, -W * 0.22), Vector3(bx, main + 1.1, 0), "sr_%s_5bak" % k)
		for p: Build.Piece in v.parts:
			if p.data.get("form", "") == "coam" and p.data.crew and absf(float(p.data.y) - main) < 0.1:
				await eye(t, Vector3(float(p.data.x) - 0.6, main + 1.75, 2.0), Vector3(float(p.data.x), main - 0.2, 0), "sr_%s_6hatch" % k)
			if p.data.get("form", "") == "coam" and not p.data.crew and absf(float(p.data.y) - main) < 0.1:
				await eye(t, Vector3(float(p.data.x) + 1.4, main + 1.7, 2.1), Vector3(float(p.data.x), main, 0), "sr_%s_7cargo" % k)
		for q: Dictionary in aft:
			var lo := float(q.low)
			await eye(t, Vector3(float(q.b) - 0.7, lo + 1.6, 0.35), Vector3(-L * 0.5, lo + 0.9, -0.2), "sr_%s_8room%d" % [k, int(q.k)])
			await eye(t, Vector3(-L * 0.5 + 0.75, lo + 1.6, -0.5), Vector3(float(q.b), lo + 0.9, 0.5), "sr_%s_9room%d" % [k, int(q.k)])
			await eye(t, Vector3(-L * 0.5 + 3.4, lo + 1.6, 0.4), Vector3(-L * 0.5 + 0.6, lo + 0.6, -1.4), "sr_%s_9sroom%d" % [k, int(q.k)])
			await eye(t, Vector3(-L * 0.5 + 1.2, lo + 1.6, -0.4), Vector3(-L * 0.5 + 3.4, lo + 0.7, 1.9), "sr_%s_9troom%d" % [k, int(q.k)])
		for p: Build.Piece in v.parts:
			if p.data.get("form", "") == "balcony" and not p.data.get("only", false) and not p.data.has("walls"):
				var y := float(p.data.y)
				await eye(t, Vector3(-L * 0.5 + 3.2, y + 1.65, W * 0.5 + 0.1), Vector3(-L * 0.5, y + 0.6, W * 0.4), "sr_%s_abalc" % k)
				var tip := float(p.data.dep)
				await eye(t, Vector3(-L * 0.5 - 0.9 - tip * 0.6, y + 1.65, 2.3), Vector3(-L * 0.5 - 0.9, y + 1.0, -0.6), "sr_%s_bbalc" % k)
		if not aft.is_empty():
			await eye(t, Vector3(-L * 0.5 + 0.4, float(aft[-1].roof) + 1.7, 0.6), Vector3(L * 0.1, main + 1.0, 0), "sr_%s_cpoop" % k)
		await eye(t, Vector3(-L * 0.1, float(o.floor) + 1.6, 0.6), Vector3(L * 0.2, float(o.floor) + 0.8, 0), "sr_%s_dhold" % k)
		v.lost = true
		v.queue_free()
		await t.sec(0.5)
	G.hud.visible = true
	print("ГОТОВО sr")
