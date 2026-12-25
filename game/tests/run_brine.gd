extends RefCounted
## Вода под прицелом: сквозь палубу и борт её не видно, в трюме и в шлюпке моря нет, а за бортом есть.
## Буквы: g - галеон, все палубы; b - лодка.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3
	G.sky.time = 3.42
	var P := G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "gb"
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	for k in only:
		P.deck = null
		P.global_position = sea + Vector3(0, 9, 22)
		await t.sec(3.0)
		var v: Vehicle = Shipwright.spawn("galleon", Transform3D(Basis(Vector3.UP, 0.4), sea + Vector3(0, -0.6, 0)), 3) if k == "g" else Dinghy.launch(Dinghy.fresh("boat"), Transform3D(Basis(Vector3.UP, 0.4), sea + Vector3(0, 0.1, 0)))
		v.moored = true
		await t.sec(5.0)
		var name := "галеон" if k == "g" else "лодка"
		var spots := []
		for l: Dictionary in Berth.levels(v):
			for z: float in [-0.25, -0.1, 0.05, 0.2]:
				spots.append(Vector3(0.6, float(l.y), z * v._len))
		if spots.is_empty():
			spots = [Vector3(0, 0.15, 0.0), Vector3(0, 0.15, 0.7)]
		var wet := 0
		var all := 0
		for o: Vector3 in spots:
			for deck: bool in [true, false]:  # и пока игрок ещё не отмечен стоящим на этом судне
				for i in 12:
					var dir := Vector3(sin(i * TAU / 12.0), [-0.35, -0.8, -2.5][i % 3], cos(i * TAU / 12.0)).normalized()
					P.deck = v if deck else null
					P.global_position = v.global_transform * (o + Vector3(0, 0.02, 0))
					P.yaw = atan2(-dir.x, -dir.z)
					P.pitch = asin(dir.y)
					P.reset_physics_interpolation()
					await t.get_tree().physics_frame
					await t.get_tree().process_frame
					await t.get_tree().process_frame  # глаза переходят на новое место лишь к концу кадра
					P.deck = v if deck else null
					P.acts._scan()
					all += 1
					var at := P.acts._water_hit(P.eye(), P.look())
					# С верхней палубы и из лодки взгляд через борт честно видит море: там вода снаружи корпуса.
					if at != Vector3.INF and v.keeps_dry(at) or k == "g" and at != Vector3.INF or P.acts.label.contains(Lang.t("Морская вода")) and at == Vector3.INF:
						wet += 1
						if wet < 5:
							print("      видит воду: ", o, " взгляд ", dir, " в осях судна ", v.global_transform.affine_inverse() * at, " ", P.acts.label)
		t.ok(wet == 0, "%s: изнутри воды не видно, мимо %d из %d" % [name, wet, all])
		# За бортом: глаза над водой в метре от борта, взгляд вниз.
		P.deck = null
		P.global_position = v.global_transform * Vector3(v._wide * 0.5 + 1.6, 0, 0)
		P.global_position.y = G.water.level(P.global_position) + 0.4
		var side := v.global_basis.x
		P.yaw = atan2(-side.x, -side.z)
		P.pitch = -0.9
		P.reset_physics_interpolation()
		await t.sec(0.3)  # глаза идут за телом с кадром рисования: иначе взгляд ещё с палубы
		P.global_position.y = G.water.level(P.global_position) + 0.4
		P.reset_physics_interpolation()
		await t.sec(0.1)
		P.acts._scan()
		if not P.acts.label.contains(Lang.t("Морская вода")):
			var eye := P.eye()
			var d := P.look()
			var ray := G.ray(eye, eye + d * 3.6, G.LAYER_VEHICLE | G.LAYER_BUILD | G.LAYER_TERRAIN)
			var on: Variant = ray.get("collider")
			print("      глаза ", v.global_transform.affine_inverse() * eye, " взгляд ", d, " вода ", G.world.water_level(P.global_position.x, P.global_position.z), " глаз над ней ", eye.y - G.world.water_level(eye.x, eye.z), " точка ", P.acts._water_hit(eye, d), " луч ", ray.get("position", "-"), " ", on, " ", (on as Vehicle).piece_at(int(ray.shape)).item if on is Vehicle and (on as Vehicle).piece_at(int(ray.shape)) else "-", " в воде ", P.in_water, " прицел ", P.acts.hit)
		t.ok(P.acts.label.contains(Lang.t("Морская вода")), "%s: за бортом вода есть: %s" % [name, P.acts.label.get_slice("\n", 0)])
		v.lost = true
		v.queue_free()
		await t.sec(0.5)
