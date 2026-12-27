extends RefCounted
## Вода из ведра крупно: один человек, ведро, горящая стена, камера сбоку в трёх метрах. Четыре кадра одного броска: до него и через 0.06,
## 0.16 и 0.28 с, время замедлено в десять раз. Льёт тот же код, что и на пожаре: Brigade.Hand._throw.
class Pourer extends Brain:
	var at := Vector3.ZERO
	var full := true
	func drive(q: Person, dt: float) -> Array:
		tool = "bucket_water" if full else "bucket"
		task = "quench"
		q.state = "work"
		q.tip = lerpf(q.tip, 0.55 if full else 1.0, 1.0 - exp(-dt * 12.0))
		var d := at - q.global_position
		q._yaw = atan2(-d.x, -d.z)
		return [Vector3.ZERO, 0.0]
func go(t: Node, _f: Vector3, _Y: RefCounted) -> void:
	var R: RefCounted = load("res://tests/run_brigade.gd").new()
	if not await R.pick(t):
		print("НЕТ ДЕРЕВНИ")
		return
	var P := G.player
	G.hud.visible = false
	G.sky.time = floorf(G.sky.time) + 0.42
	R.v.pails = 0  # больше никто не тушит
	var i: int = R._homes()[0]
	var c := G.vec(R.v.plots[i])
	P.set_physics_process(false)
	P.global_position = c + Vector3(9, 4, 9)
	await t.sec(4.0)
	R._burn(i, 5)
	var o: Brigade.Op = null
	for k in 60:
		await t.sec(0.5)
		o = G.folk.brigade.ops.get(R.v.id)
		if o and o.fires.size() >= 8:
			break
	if o == null or o.fires.is_empty():
		print("НЕ ЗАГОРЕЛОСЬ")
		return
	# Место льющего ищет тот же код, что и на пожаре.
	var spot := Vector3.INF
	var fire := Vector3.ZERO
	for p: Build.Piece in o.fires:
		if p.xf.origin.y < c.y + 1.8:
			spot = Brigade._brink(o, p.xf.origin, c + (p.xf.origin - c) * Vector3(4, 0, 4))
			fire = p.xf.origin
			if spot != Vector3.INF:
				break
	if spot == Vector3.INF:
		print("НЕТ МЕСТА")
		return
	var b := Pourer.new()
	b.at = fire
	var q := Brain.spawn(R.v, 941, "builder", spot, b, true)
	q.global_position = spot
	q.reset_physics_interpolation()
	var mid := (spot + fire) * 0.5 * Vector3(1, 0, 1) + Vector3(0, spot.y + 1.0, 0)
	var side := ((fire - spot) * Vector3(1, 0, 1)).normalized().cross(Vector3.UP)
	for s: float in [1.0, -1.0]:
		var e := mid + side * s * 3.0 + Vector3(0, 0.5, 0)
		if G.ray(mid, e, G.LAYER_BUILD | G.LAYER_TREE | G.LAYER_TERRAIN).is_empty() or s < 0.0:
			P.global_position = e - Vector3(0, P._eye, 0)
			P.reset_physics_interpolation()
			var d := mid - e
			P.yaw = atan2(-d.x, -d.z)
			P.pitch = asin(clampf(d.normalized().y, -1.0, 1.0))
			break
	await t.sec(1.5)
	await t.shot("x_toss_1_before")
	var h := Brigade.Hand.new()
	h.o = o
	Engine.time_scale = 0.1
	print("ДО: горит %d, человек в %.1f м от огня" % [o.fires.size(), G.flat(fire - q.global_position).length()])
	h._throw(q)
	b.full = false
	var was := 0.0
	for k: Array in [[0.06, "2_006"], [0.16, "3_016"], [0.28, "4_028"]]:
		await t.get_tree().create_timer(float(k[0]) - was).timeout
		was = k[0]
		var n := 0
		for w: Node in G.game.get_children():
			n += int(w is CPUParticles3D and (w as CPUParticles3D).emitting)
		print("КАДР %s: струй и всплесков в воздухе %d" % [k[1], n])
		await t.shot("x_toss_" + str(k[1]))
	Engine.time_scale = 1.0
	await t.sec(1.0)
	print("ПОСЛЕ: погасло %d" % o.hits)
	await t.shot("x_toss_5_after")
	P.set_physics_process(true)
	print("ГОТОВО x_toss")
