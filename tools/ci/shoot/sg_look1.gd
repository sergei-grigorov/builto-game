extends RefCounted
const LIST: Array[String] = ["sloop", "cutter", "schooner", "tops_schooner"]
var v: Vehicle
func eye(t: Node, e: Vector3, to: Vector3, n: String, wait := 0.7) -> void:
	var P := G.player
	P.set_physics_process(false)
	var a := v.global_transform * e
	var b := v.global_transform * to
	P.global_position = a - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := b - a
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	await t.sec(wait)
	await t.shot(n)
func go(t: Node, f: Vector3, Y: RefCounted) -> void:
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	G.sky.wind = 0.45
	var sea: Vector3 = Y._sea()
	var P := G.player
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 12, 24)
	await t.sec(6.0)
	var R: RefCounted = load("res://tests/run_rigs.gd").new()
	# Ветер в корму с левого борта: паруса полные.
	var w := Vehicle.wind_dir()
	var yaw := atan2(-w.x, -w.z) + 0.55
	for k: String in LIST:
		if R.RIGS.has(k):
			v = R.hull(k, sea + Vector3(0, -0.6, 0))
		else:
			v = Shipwright.spawn(k, Transform3D(Basis.IDENTITY, sea + Vector3(0, -0.6, 0)))
		v.freeze = true
		v.global_transform = Transform3D(Basis(Vector3.UP, yaw), sea + Vector3(0, -0.6 if not Shipwright.PLANS.get(k, {}).has("draw") else -float(Shipwright.PLANS[k].draw), 0))
		await t.sec(5.0)
		for p: Build.Piece in v.rig.spars:
			if p.fix == "yard":
				p.data.turn = 0.35
			else:
				p.data.sheet = 0.7
		for l: Build.Piece in v.rig.lines:
			if l.data.role == "stay":
				l.data.sheet = 0.5
		await t.sec(3.0)
		P.health = 100.0
		var L := v._len
		var top := 0.0
		var main: Build.Piece = null
		for p: Build.Piece in v.parts:
			if p.item == "mast" and p.data.get("step", "") == "keel" and p.xf.origin.y + p.size.x * 0.5 > top:
				top = p.xf.origin.y + p.size.x * 0.5
				main = p
		print("СУДНО ", k, " L ", L, " верх ", top, " прорисовка ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " тр ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var far := maxf(top * 1.25, L * 1.0)
		await eye(t, Vector3(far, top * 0.42, -L * 0.05), Vector3(0, top * 0.46, 0), "sg_%s_side" % k)
		await eye(t, Vector3(far * 0.62, top * 0.35, -L * 0.85), Vector3(0, top * 0.45, 0), "sg_%s_bow" % k)
		var o := main.xf.origin
		var dk := o.y - main.size.x * 0.5 + (float(main.data.parts[0]) if main.data.has("parts") else float(Shipwright.PLANS.brig.decks[1]))
		await eye(t, Vector3(v._wide * 0.22, dk + 1.7, o.z + 3.6), Vector3(0, dk + 3.2, o.z - 1.5), "sg_%s_deck" % k)
		if main.data.has("parts"):
			var y := o.y - main.size.x * 0.5 + float(main.data.parts[1])
			await eye(t, Vector3(0.55, y + 1.7, o.z + 0.35), Vector3(3.2, y - 3.0, o.z + 5.0), "sg_%s_top" % k)
			await eye(t, Vector3(5.5, y + 0.8, o.z - 5.0), Vector3(0, y + 0.6, o.z), "sg_%s_mars" % k)
		await eye(t, Vector3(v._wide * 0.5 + 4.0, dk + 1.5, o.z + 5.0), Vector3(0, dk + 1.5, o.z), "sg_%s_net" % k)
		v.lost = true
		v.queue_free()
		await t.sec(0.6)
	print("ГОТОВО")
