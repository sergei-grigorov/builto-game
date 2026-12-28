extends RefCounted
## Кадры для страницы игры: стоячий лист, без кнопок и рук, своя камера. PART - что снимать: sea, fleet, town, night, land.
var T: Node
var cam: Camera3D

func vec(a: Variant) -> Vector3:
	return a if a is Vector3 else Vector3(a[0], a[1], a[2])

func frame(at: Vector3, to: Vector3, n: String, wait := 1.5, fov := 50.0, follow := true) -> void:
	cam.fov = fov
	cam.global_position = at
	cam.look_at(to)
	cam.reset_physics_interpolation()
	cam.make_current()
	if follow:
		stand(at)
	await T.sec(wait)
	cam.make_current()
	await T.shot("p_" + n)

func stand(at: Vector3) -> void:
	var P := G.player
	P.set_physics_process(false)
	P.global_position = at + Vector3(0, 1.0, 0)
	P.reset_physics_interpolation()

func clock(h: float) -> void:
	G.sky.time = floorf(G.sky.time) + h / 24.0

func calm() -> void:
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.3

func up(p: Vector3, h: float) -> Vector3:
	return Vector3(p.x, maxf(G.world.top(p.x, p.z), 0.0) + h, p.z)

func go(t: Node, f: Vector3, Y: RefCounted) -> void:
	T = t
	if G.hud.screen != null or G.player.health <= 0.0 or not G.player.active:
		G.player.respawn()
		G.hud.close()
	G.opt.tips = false
	G.opt.quality = 2
	Options.apply()
	G.hud.visible = false
	G.player.hands.visible = false
	t.get_window().size = Vector2i(1080, 1350)
	cam = Camera3D.new()
	cam.cull_mask = G.player.camera.cull_mask
	cam.far = G.player.camera.far
	cam.near = 0.08
	G.folk.add_child(cam)
	calm()
	await t.sec(1.0)
	print("ОКНО ", t.get_window().size, " вид ", t.get_viewport().get_visible_rect().size)
	match OS.get_environment("PART"):
		"sea": await sea(Y)
		"fleet": await fleet(Y)
		"town": await town(10.2, "day")
		"night": await town(21.0, "night")
		"land": await land(f)
	print("ГОТОВО")

func sea(Y: RefCounted) -> void:
	var c: Vector3 = Y._sea()
	stand(c + Vector3(0, 9, 30))
	await T.sec(5.0)
	var n := 0
	for m: String in ["k/frigate28", "k/galleon", "k/brig"]:
		var foe := Whole.spawn(Kinds.order("boat"), Transform3D(Basis.IDENTITY, c + Vector3(150, 0.0, -200)))
		foe.freeze = true
		var k := Skipper.new()
		G.folk.add_child(k)
		k.home = G.folk.seas
		k.model = m
		clock(17.6)
		k.launch(c, foe)
		k._said = true
		await T.sec(20.0)
		var v := k.v
		var l: float = v._len
		print("СУДНО ", m, " длина ", l, " людей ", k.men.size())
		for q: Array in [[17.6, "clear"], [19.4, "clear"], [16.0, "storm"]]:
			clock(q[0])
			G.sky.set_weather(q[1], 9.0)
			if q[1] == "storm":
				G.sky.rain = 1.0
				await T.sec(12.0)
			for a: float in [0.45, 0.9, 2.3, -0.6, -2.4]:
				var fwd := -v.global_basis.z * Vector3(1, 0, 1)
				var d := fwd.normalized().rotated(Vector3.UP, a)
				var at: Vector3 = v.global_position + d * l * 1.25
				at.y = maxf(G.water.level(at), 0.0) + l * 0.09 + 1.0
				await frame(at, v.global_position + Vector3(0, l * 0.36, 0), "sea%d_%s%d_%d" % [n, q[1], int(q[0]), int(a * 10)], 1.2, 56.0)
		calm()
		G.sky.rain = 0.0
		n += 1
		k.queue_free()
		v.queue_free()
		foe.queue_free()
		await T.sec(2.0)

func fleet(Y: RefCounted) -> void:
	var c: Vector3 = Y._sea()
	stand(c + Vector3(0, 9, 40))
	clock(17.0)
	await T.sec(4.0)
	var all: Array[Vehicle] = []
	var z := 0.0
	for m: String in ["boat", "sloop", "brig", "frigate28", "liner74"]:
		var v := Whole.spawn(Kinds.order(m), Transform3D(Basis.IDENTITY, c + Vector3(0, -0.2, 0)))
		v.moored = true
		z += v._wide * 0.5 + 5.0
		v.global_position = c + Vector3(z, -0.2, 0)
		v.reset_physics_interpolation()
		z += v._wide * 0.5 + 3.0
		await T.sec(12.0)
		all.append(v)
	var mid := c + Vector3(z * 0.45, 0, 0)
	for h: float in [17.2, 19.3]:
		clock(h)
		for q: Array in [[-0.2, 60.0, 9.0], [0.35, 70.0, 7.0], [-0.55, 66.0, 6.0], [PI - 0.3, 66.0, 8.0], [PI + 0.4, 74.0, 12.0]]:
			var at: Vector3 = mid + Vector3(sin(q[0]), 0, -cos(q[0])) * q[1] + Vector3(0, q[2], 0)
			await frame(at, mid + Vector3(0, 12, 0), "fleet%d_%d" % [int(h), int(q[0] * 10)], 1.5, 58.0)
	# Внутри: пушечная палуба и трюм.
	for v: Vehicle in all.slice(3):
		clock(12.0)
		for d: Dictionary in [{"y": 0.9, "z": 0.28}, {"y": 3.6, "z": 0.22}, {"y": 6.0, "z": -0.2}]:
			var at: Vector3 = v.global_transform * Vector3(0.5, float(d.y) + 1.5, float(d.z) * v._len)
			await frame(at, at + v.global_basis * Vector3(-0.15, -0.12, -signf(d.z)) * 5.0, "deck%d_%d" % [int(v._len), int(float(d.y) * 10)], 2.5, 74.0)

func town(h: float, tag: String) -> void:
	var best := {}
	for v: Dictionary in G.folk.around(G.player.global_position, 12):
		var s := int(v.pop) + (60 if v.get("port") else 0)
		if best.is_empty() or s > int(best.pop) + (60 if best.get("port") else 0):
			best = v
	var c: Vector3 = best.p
	print("ГОРОД ", best.get("name"), " людей ", best.get("pop"), " порт ", best.has("port"))
	clock(h)
	stand(up(c, 12.0))
	await T.sec(35.0)
	clock(h)
	for i in 6:
		var a := i * TAU / 6.0
		var p := up(c + Vector3(cos(a), 0, sin(a)) * 26.0, 2.1)
		await frame(p, up(c, 2.6), tag + "_mid%d" % i, 3.0, 58.0)
	# Там, где люди: стать в пяти метрах от каждого, у кого рядом ещё двое.
	var men: Array = T.get_tree().get_nodes_in_group("folk") if T.get_tree().has_group("folk") else []
	if men.is_empty():
		for q: Node in T.get_tree().root.find_children("*", "CharacterBody3D", true, false):
			if q is Person:
				men.append(q)
	print("ЛЮДЕЙ ", men.size())
	var seen := 0
	var used: Array[Vector3] = []
	for q: Person in men:
		if seen >= 9 or not is_instance_valid(q) or q.global_position.distance_to(c) > 120.0:
			continue
		var by: Array = men.filter(func(o: Person) -> bool: return is_instance_valid(o) and o.global_position.distance_to(q.global_position) < 5.0)
		if by.size() < 3 or used.any(func(u: Vector3) -> bool: return u.distance_to(q.global_position) < 14.0):
			continue
		used.append(q.global_position)
		stand(q.global_position + Vector3(0, 6, 0))
		await T.sec(5.0)
		if not is_instance_valid(q):
			continue
		var o := q.global_position + Vector3(0, 1.0, 0)
		var at: Vector3 = o + Vector3(4, 1.4, 4)
		var top := -1.0
		for i in 16:
			var d := Vector3(cos(i * TAU / 16.0), 0.18, sin(i * TAU / 16.0)) * 5.6
			var hit: Dictionary = G.ray(o, o + d, G.SOLID | G.LAYER_VEHICLE | G.LAYER_BUILD)
			var free: float = 5.6 if hit.is_empty() else o.distance_to(hit.position)
			if free > top:
				top = free
				at = o + d.normalized() * (free - 0.3)
		await frame(at, o + Vector3(0, 0.35, 0), tag + "_folk%d" % seen, 1.0, 54.0)
		seen += 1
	if best.get("port"):
		var root := vec(best.port.root)
		var tip := vec(best.port.tip)
		var out := ((tip - root) * Vector3(1, 0, 1)).normalized()
		var side := out.cross(Vector3.UP)
		stand(tip + Vector3(0, 4, 0))
		await T.sec(25.0)
		clock(h)
		for q: Array in [[60.0, 0.0, 12.0], [46.0, 40.0, 9.0], [46.0, -40.0, 9.0], [10.0, 34.0, 5.0], [10.0, -34.0, 5.0], [-34.0, 12.0, 14.0], [-34.0, -12.0, 14.0]]:
			var at: Vector3 = tip + out * q[0] + side * q[1]
			at.y = q[2]
			await frame(at, root.lerp(tip, 0.5) + Vector3(0, 5, 0), tag + "_port%d_%d" % [int(q[0]), int(q[1])], 3.0, 58.0)

func land(f: Vector3) -> void:
	clock(7.2)
	# Деревня: стройка и костёр.
	stand(up(f, 6.0))
	await T.sec(12.0)
	for h: float in [7.4, 18.9, 22.0]:
		clock(h)
		await T.sec(3.0)
		for i in 5:
			var a := i * TAU / 5.0 + h
			await frame(up(f + Vector3(cos(a), 0, sin(a)) * 13.0, 2.2), up(f, 1.8), "vil%d_%d" % [int(h), i], 1.5, 56.0)
	# Берег и холмы: где видно далеко.
	var got: Array = []
	for i in 500:
		var a := i * 2.399
		var p := f + Vector3(cos(a), 0, sin(a)) * sqrt(float(i)) * 22.0
		var y: float = G.world.height(p.x, p.z)
		if y < 4.0:
			continue
		for k in 8:
			var d := Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0))
			var low := 0
			for r: float in [40.0, 70.0, 100.0, 140.0]:
				low += int(G.world.height(p.x + d.x * r, p.z + d.z * r) < y - 2.0)
			var wet: int = int(G.world.height(p.x + d.x * 80.0, p.z + d.z * 80.0) < -1.0) + int(G.world.height(p.x + d.x * 150.0, p.z + d.z * 150.0) < -1.0)
			got.append([low + wet * 1.5 + y * 0.12, p, d])
	got.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var used: Array[Vector3] = []
	for g: Array in got:
		if used.size() >= 5:
			break
		if used.any(func(u: Vector3) -> bool: return u.distance_to(g[1]) < 90.0):
			continue
		used.append(g[1])
		var at: Vector3 = up(g[1], 3.0)
		stand(at)
		await T.sec(14.0)
		for h: float in [6.4, 11.0, 19.3]:
			clock(h)
			await frame(at, at + (g[2] as Vector3) * 40.0 + Vector3(0, -5, 0), "land%d_%d" % [used.size(), int(h)], 3.0, 62.0)
