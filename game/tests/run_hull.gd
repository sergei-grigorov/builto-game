extends RefCounted
## Обводы: остов и обшитый корпус с носа, с кормы, сбоку и сверху.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.44
	t.hold("")
	var a := OS.get_cmdline_user_args()
	var only: PackedStringArray = (a[3] if a.size() > 3 else "sloop,ketch,galleon").split(",")
	var P := G.player
	G.hud.pad.modulate.a = 0.0
	P.hands.visible = false
	var home: Vector3 = await Y._flat(t)
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if it.p.distance_to(home) < 60.0:
				G.flora.gone[it.id] = 0
	G.flora.refresh_season()
	await t.sec(1.5)
	for name in only:
		var L := float(Shipwright.PLANS[name].l)
		for stage: int in [0, 2]:
			var v := Shipwright.spawn(name, Transform3D(Basis.IDENTITY, home + Vector3(0, 0.9, 0)), stage)
			v.freeze = true
			v.set_physics_process(false)
			v.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			var h := L * 0.10 + 0.6
			for q: Array in [["bow", Vector3(0.42, 0.10, -0.95)], ["stern", Vector3(0.42, 0.16, 0.92)], ["head", Vector3(0.0, 0.06, -1.15)], ["side", Vector3(1.0, 0.10, 0.0)], ["top", Vector3(0.35, 0.95, 0.35)]]:
				if stage == 0 and q[0] == "top":
					continue
				await Y._look(t, home + Vector3(0, h + 0.6, 0), (q[1] as Vector3) * (L * 0.55 + 3.5), "H_%s%d_%s" % [name, stage, q[0]])
				P.set_physics_process(false)
			v.lost = true
			v.queue_free()
			await t.sec(0.3)
