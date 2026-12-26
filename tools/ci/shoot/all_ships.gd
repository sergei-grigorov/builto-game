extends RefCounted
## Общая съёмка судов: PART из OF - какая доля списка на этой машине. Кадры all_<вид>_1общий..4внутри.
var v: Vehicle
var PRE := "all" if OS.get_environment("PRE") == "" else OS.get_environment("PRE")
func _drawn(q: Node) -> int:
	var k := 0
	for m in q.find_children("*", "GeometryInstance3D", true, false):
		k += 1 if m is MeshInstance3D and m.mesh or m is MultiMeshInstance3D and m.multimesh else 0
	return k
func eye(t: Node, a: Vector3, b: Vector3, n: String, wait := 0.7) -> void:
	var P := G.player
	P.health = 100.0
	var e := v.global_transform * a
	P.global_position = e - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := v.global_transform * b - e
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))
	if wait > 0.0:
		await t.sec(wait)
	await t.shot(n)
func go(t: Node, _f: Vector3, Y: RefCounted) -> void:
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.15
	G.hud.visible = false
	var sea: Vector3 = Y._sea()
	G.player.set_physics_process(false)
	G.player.global_position = sea + Vector3(0, 14, 30)
	await t.sec(5.0)
	var part := int(OS.get_environment("PART"))
	var of := maxi(1, int(OS.get_environment("OF")))
	var all: Array = Kinds.LIST.keys()
	if OS.get_environment("ONLY") != "":
		all = Array(OS.get_environment("ONLY").split(","))
	var wait := maxf(8.0, float(OS.get_environment("WAIT")))
	for i in all.size():
		if i % of != part:
			continue
		var k: String = all[i]
		G.sky.time = 3.42
		var u := Time.get_ticks_msec()
		var o := Kinds.order(k)
		v = Whole.spawn(o, Transform3D(Basis.IDENTITY, sea + Vector3(0, -0.4, 0)))
		if v == null or v.parts.is_empty():
			print("ПУСТО ", k)
			continue
		print("ВИД ", k, " «", Kinds.NAME.get(k, "?"), "» деталей ", v.parts.size(), " мс ", Time.get_ticks_msec() - u)
		# Самый первый видимый кадр: по нему видно, появляется ли обшивка кусками.
		var b0 := maxf(float(o.l), 7.0)
		await eye(t, Vector3(float(o.get("w", 1.0)) + b0 * 0.75, b0 * 0.3, -b0 * 0.45), Vector3(0, b0 * 0.12, 0), PRE + "_%s_0первый" % k, 0.0)
		var still := 0
		var n0 := -1
		var u1 := Time.get_ticks_msec()
		while still < 4 and Time.get_ticks_msec() - u1 < 90000:
			await t.sec(1.0)
			var n1 := _drawn(v)
			still = still + 1 if n1 == n0 and not v._dirty else 0
			n0 = n1
		print("   дорисовано за %d мс, сеток %d, ждёт перерисовки %s" % [Time.get_ticks_msec() - u1, n0, v._dirty])
		await t.sec(wait)
		v.freeze = true
		v.global_transform = Transform3D(Basis.IDENTITY, v.global_position)
		var L := float(o.l)
		var W: float = v._wide
		var decks: Array = o.get("decks", [])
		var top := float(decks[-1]) if not decks.is_empty() else 0.3
		var h := maxf(float(o.get("h", top + 0.8)), top + 0.5)
		var big := maxf(L, 7.0)
		await eye(t, Vector3(W * 0.5 + big * 0.75, h + big * 0.22, -big * 0.45), Vector3(0, h + big * 0.12, 0), PRE + "_%s_1общий" % k)
		await eye(t, Vector3(W * 0.5 + big * 0.22, h + big * 0.08, L * 0.5 + big * 0.42), Vector3(0, h * 0.8, L * 0.35), PRE + "_%s_2корма" % k)
		await eye(t, Vector3(W * 0.12, top + 2.3, L * 0.18), Vector3(0, top + 0.9, -L * 0.45), PRE + "_%s_3палуба" % k)
		var aft: Array = []
		if L > 14.0:
			aft = Draft.rooms(o, L).filter(func(q: Dictionary) -> bool: return q.st == "aft")
		if not aft.is_empty():
			var q: Dictionary = aft[0]
			var lo := float(q.low)
			await eye(t, Vector3(0.35, lo + 1.75, -float(q.b) + 0.7), Vector3(-0.2, lo + 1.0, -float(q.a)), PRE + "_%s_4каюта" % k)
		elif L >= 12.0 and decks.size() > 1:
			var lo := float(decks[0])
			await eye(t, Vector3(0.5, lo + 1.75, L * 0.12), Vector3(0, lo + 0.8, -L * 0.3), PRE + "_%s_4трюм" % k)
		await eye(t, Vector3(W * 0.5 + big * 0.16, h + big * 0.06, -L * 0.5 - big * 0.26), Vector3(0, h * 0.85, -L * 0.36), PRE + "_%s_5нос" % k)
		var helm: Build.Piece = null
		for p: Build.Piece in v.parts:
			if p.fix == "helm" or str(p.data.get("form", "")) in ["helm", "tiller"] or p.item in ["helm", "tiller"]:
				helm = p
		if helm:
			var hp := helm.xf.origin
			await eye(t, hp + Vector3(0.35, 1.35, 0.9), hp + Vector3(0, 1.1, -L * 0.6), PRE + "_%s_6рулевой" % k)
		else:
			print("   штурвала нет")
		var fore: Array = Draft.rooms(o, L).filter(func(q: Dictionary) -> bool: return q.st == "fore") if L > 14.0 else []
		if fore.is_empty():
			print("   бака нет")
		else:
			var q: Dictionary = fore[0]
			var lo := float(q.low)
			var out := false
			for p: Build.Piece in v.parts.duplicate():
				var d: Dictionary = p.data
				if (d.get("form", "") == "bulk" and d.get("door", false) or d.get("form", "") == "leaf") and p.xf.origin.z < -L * 0.1:
					if d.get("form", "") == "bulk" and float(d.get("x", 0.0)) > (float(q.a) + float(q.b)) * 0.5:
						out = true
					d = d.duplicate(true)
					d.open = true
					d.erase("ajar")
					Yard.replace(p, v, d)
			Yard.touch()
			await t.sec(1.5)
			print("   бак %.1f..%.1f, дверь к носу: %s" % [float(q.a), float(q.b), out])
			await eye(t, Vector3(0.0, lo + 1.75, -float(q.a) - 0.8), Vector3(0, lo + 1.2, -float(q.b) - 3.0), PRE + "_%s_7бак" % k)
		v.lost = true
		v.queue_free()
		await t.sec(0.5)
	print("ГОТОВО all_ships ", part)
