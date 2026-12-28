extends RefCounted
## Судно идёт на пловца (w) и на стоящего по пояс (s): борт отодвигает его, а внутрь сквозь доски он не попадает.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.1
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "ws"
	var kinds: Array = a[4].split(",") if a.size() > 4 else ["boat", "boat7", "longboat", "sloop"]
	var P := G.player
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 6, 12)
	await t.sec(3.0)
	for k: String in kinds:
		var v := Whole.spawn(Kinds.order(k), Transform3D(Basis.IDENTITY, sea + Vector3(0, -0.1, 0)))
		await t.sec(4.0)
		if only.contains("w"):
			var bad := []
			var touched := 0
			for speed: float in [0.35, 0.8, 1.6, 3.0]:
				for ang: float in [0.0, 0.5, 1.1, PI * 0.5, 2.2, PI]:
					var r: Array = await _go(t, v, sea, speed, ang)
					touched += int(r[1])
					if r[0] != "":
						bad.append("%.1f м/с, %d°: %s" % [speed, int(rad_to_deg(ang)), r[0]])
			t.ok(touched > 8, "%s: борт коснулся пловца в %d заходах из 24" % [k, touched])
			t.ok(bad.is_empty(), "%s: сквозь борт не проплыл %s" % [k, bad])
		if only.contains("s"):
			var shore := _shoal(sea)
			if shore == Vector3.INF:
				print("    отмели рядом нет")
			else:
				var bad := []
				for speed: float in [0.35, 0.8, 1.6]:
					var why: String = await _stand(t, v, shore, speed)
					if why != "":
						bad.append("%.1f м/с: %s" % [speed, why])
				t.ok(bad.is_empty(), "%s: стоящего по пояс отодвинуло %s" % [k, bad])
		P.stick = Vector2.ZERO
		v.lost = true
		v.queue_free()
		await t.sec(1.0)


## Внутри ли человек: ниже планширя и глубоко за обводами.
func _in(v: Vehicle) -> bool:
	var o := v.global_transform.affine_inverse() * (G.player.global_position + Vector3(0, 0.9, 0))
	var feet := v.global_transform.affine_inverse() * G.player.global_position
	return G.player._hull_k(v, o) < 0.55 and o.y > -v.draft() * 0.5 and feet.y < _gunwale(v)


## Верх борта в осях лодки. Прижатая к отмели лодка кренится, и кто стоит на берегу выше её борта, тот не в ней.
func _gunwale(v: Vehicle) -> float:
	var y := 0.0
	for p in v.parts:
		if p.data.get("form", "") in ["cap", "skin"]:
			y = maxf(y, p.xf.origin.y + 0.05)
	return y


func _go(t: Node, v: Vehicle, sea: Vector3, speed: float, ang: float) -> Array:
	var P := G.player
	P.set_physics_process(true)
	v.global_transform = Transform3D(Basis.IDENTITY, Vector3(sea.x, v.global_position.y, sea.z))
	v.linear_velocity = Vector3.ZERO
	v.angular_velocity = Vector3.ZERO
	var dir := Vector3(sin(ang), 0, -cos(ang))
	var from := v.global_position + dir * (Vector2(dir.x * v._wide, dir.z * v._len).length() * 0.5 + 2.2)
	P.global_position = Vector3(from.x, G.water.level(from) - 1.45, from.z)
	P.velocity = Vector3.ZERO
	P.energy = 100.0
	P.air = 100.0
	P.health = 100.0
	var hit := false
	for i in 300:
		await t.get_tree().physics_frame
		var to := v.global_position - P.global_position
		P.yaw = atan2(-to.x, -to.z)
		P.stick = Vector2(0, -1)
		v.freeze = false
		v.sleeping = false
		v.linear_velocity = Vector3(dir.x * speed, v.linear_velocity.y, dir.z * speed)
		hit = hit or P._free_swim
		if P.climbing or P.deck != null:
			break  # ухватился за снасти и лезет на борт: так и надо
		if _in(v):
			P.stick = Vector2.ZERO
			var o := v.global_transform.affine_inverse() * P.global_position
			return ["внутри на %d-м кадре, %s, ноги на %.2f, плывёт %s, на палубе %s" % [i, Vector2(o.x, o.z).snappedf(0.01), o.y, P.in_water, P.deck != null], hit]
	P.stick = Vector2.ZERO
	return ["", hit]


## Место глубиной около метра, куда лодка ещё доходит.
func _shoal(sea: Vector3) -> Vector3:
	for i in 36:
		var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 36.0)
		for r in range(6, 160, 2):
			var p := sea + d * r
			var deep := G.world.water_level(p.x, p.z) - G.world.top(p.x, p.z)
			if G.world.water_level(p.x, p.z) > -900.0 and deep > 0.65 and deep < 0.85:
				return Vector3(p.x, G.world.top(p.x, p.z), p.z)
	return Vector3.INF


func _stand(t: Node, v: Vehicle, at: Vector3, speed: float) -> String:
	var P := G.player
	var out := Vector3.ZERO
	for i in 24:
		var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 24.0)
		var p := at + d * 7.0
		if G.world.water_level(p.x, p.z) - G.world.top(p.x, p.z) > 1.2:
			out = d
			break
	if out == Vector3.ZERO:
		return ""
	P.set_physics_process(true)
	P.stick = Vector2.ZERO
	P.global_position = at + Vector3(0, 0.1, 0)
	P.velocity = Vector3.ZERO
	var side := out.cross(Vector3.UP).normalized()
	v.global_transform = Transform3D(Basis(out, Vector3.UP, out.cross(Vector3.UP)), Vector3(at.x, v.global_position.y, at.z) + out * (v._wide * 0.5 + 2.0))
	v.linear_velocity = Vector3.ZERO
	await t.sec(1.0)
	var was := []
	for i in 240:
		await t.get_tree().physics_frame
		v.freeze = false
		v.sleeping = false
		v.linear_velocity = Vector3(-out.x * speed, v.linear_velocity.y, -out.z * speed)
		if _in(v):
			var by := []
			for k in P.get_slide_collision_count():
				var c := P.get_slide_collision(k)
				by.append([c.get_collider(), c.get_normal().snappedf(0.1)])
			print("      в осях лодки %s, вода на %.2f выше ног, на дне %s, корпус толкает %s, в лодке %s, упёрся в %s; за секунду до того: %s" % [(v.global_transform.affine_inverse() * P.global_position).snappedf(0.01), G.water.level(P.global_position) - P.global_position.y, P.is_on_floor(), P._free_swim, P.deck != null, by, was.slice(-8)])
			return "внутри на %d-м кадре" % i
		if i % 8 == 0:
			was.append([(v.global_transform.affine_inverse() * P.global_position).snappedf(0.01), P._free_swim, P.is_on_floor()])
	return ""
