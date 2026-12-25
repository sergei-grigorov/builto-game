extends RefCounted
## Носы судов сверху, спереди и сбоку - смотреть глазами. Буква d после сида - только корпуса без снастей.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.45
	G.hud.visible = false
	var P := G.player
	var s: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 8, 20)
	await t.sec(5.0)
	var a := OS.get_cmdline_user_args()
	for name: String in (a[3] as String).split(",") if a.size() > 3 else ["dinghy", "ketch", "brig", "indiaman"]:
		var v := Shipwright.spawn(name, Transform3D(Basis(Vector3.UP, 0.4), Vector3(s.x, 0, s.z) + Vector3(0, s.y + 2.5 + float(Shipwright.PLANS[name].l) * 0.32, 0)), 2)
		v.freeze = true
		var L := float(Shipwright.PLANS[name].l)
		await t.sec(1.0)
		var c: Vector3 = v.global_transform * Vector3(0, L * 0.05, -L * 0.40)
		await Y._look(t, c, v.global_basis * Vector3(0.02, L * 0.55, 0.1), "b_%s_top" % name)
		await Y._look(t, c, v.global_basis * Vector3(L * 0.28, L * 0.02 + 0.6, -L * 0.42), "b_%s_quarter" % name)
		await Y._look(t, c, v.global_basis * Vector3(L * 0.5, L * 0.02, -L * 0.02), "b_%s_side" % name)
		await Y._look(t, c, v.global_basis * Vector3(0, 0, -L * 0.6), "b_%s_front" % name)
		v.queue_free()
		await t.sec(0.3)
