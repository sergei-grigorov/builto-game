extends RefCounted
## Те же виды, что на картинках-образцах: река, яма со скалой, рубка, закат, ночь у костра.

var t: Node


func run(tt: Node, seed_v: int) -> void:
	t = tt
	await t.begin(seed_v)
	var P := G.player
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "rthsnwv"
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.44
	G.opt.tips = false
	var home := P.global_position
	if only.contains("r"):
		var s := _shore(home, 0.3)
		await t.put(s[0])
		P.yaw = s[1]
		P.pitch = -0.16
		t.hold("")
		await t.sec(3.0)
		await t.shot("v_river")
		P.pitch = -0.55
		await t.sec(0.3)
		await t.shot("v_shore")
		t.stats()
	if only.contains("t"):
		t.hold("axe_iron")
		var tr := _tree(home, "oak")
		await t.put(t.ground(tr.p.x + 1.15, tr.p.z + 0.5) + Vector3(0, 0.3, 0))
		await t.sec(2.5)
		await t.aim(tr.p + Vector3(0, 1.1, 0))
		await t.shot("v_tree0")
		P.acts.press(maxi(0, t.has_act("Рубить")))
		P.acts.release()
		await t.sec(0.22)
		await t.shot("v_swing_a")
		await t.sec(0.16)
		await t.shot("v_swing_b")
		await t.sec(0.6)
		await t.do("Рубить", 2)
		await t.sec(0.4)
		await t.shot("v_tree1")
		print("    ", t.names(), " ", tr.p)
	if only.contains("h"):
		t.hold("shovel_iron")
		var c: Vector3 = _open(home)
		await t.put(c + Vector3(0, 0.3, 0))
		await t.sec(2.0)
		for i in 26:
			var q := c + Vector3(sin(i * 2.4) * 0.16 * sqrt(i), -0.25 - i * 0.045, -2.6 + cos(i * 2.4) * 0.16 * sqrt(i))
			G.terrain.dig(q, 0.62, 0.3)
		for i in 9:
			G.terrain.pour(c + Vector3(-2.0 + sin(i) * 0.25, 1.0, -3.4 + cos(i) * 0.25), 0.22, 2)
			G.terrain.pour(c + Vector3(2.4 + cos(i) * 0.2, 1.0, -3.9 + sin(i) * 0.3), 0.16, 2)
		await t.sec(6.0)
		await t.aim(c + Vector3(0, -0.4, -2.6))
		await t.shot("v_pit")
		P.pitch = -0.72
		await t.sec(0.3)
		await t.shot("v_pit2")
		P.acts.press(0)
		P.acts.release()
		await t.sec(0.20)
		await t.shot("v_dig_a")
		await t.sec(0.55)
		await t.shot("v_dig_b")
	if only.contains("w"):
		var r := _rock(home)
		if r != Vector3.INF:
			await t.put(t.ground(r.x + 4.0, r.z + 3.0) + Vector3(0, 0.3, 0))
			await t.sec(3.0)
			t.hold("pick_iron")
			await t.aim(r + Vector3(0, 1.2, 0))
			await t.shot("v_rock")
	if only.contains("s"):
		G.sky.time = 3.83
		var s := _shore(home, 0.3)
		await t.put(s[0])
		P.yaw = 0.0
		t.hold("shovel_iron")
		await t.sec(3.0)
		var d := G.sky.sun_from
		P.yaw = atan2(-d.x, -d.z)
		P.pitch = 0.05
		await t.sec(0.4)
		await t.shot("v_sunset")
	if only.contains("n"):
		G.sky.time = 3.98
		var c := _open(home)
		await t.put(c + Vector3(0, 0.3, 0))
		var f := G.fires.make(t.ground(c.x, c.z - 2.6), "pile")
		for i in 4:
			f.add_fuel("firewood")
		f.ignite()
		t.hold("")
		await t.sec(3.0)
		P.yaw = 0.0
		P.pitch = -0.1
		await t.sec(0.6)
		await t.shot("v_night")
		var d := G.sky.sun_from
		P.yaw = atan2(-d.x, -d.z)
		P.pitch = 0.35
		await t.sec(0.5)
		await t.shot("v_moon")
	if only.contains("b"):
		G.sky.time = 3.40
		var q := _palms(home)
		G.hud.visible = false
		await t.put(q[0])
		await t.sec(5.0)
		await t.put(t.ground(q[0].x, q[0].z) + Vector3(0, 0.3, 0))
		P.yaw = q[1]
		P.pitch = -0.05
		t.hold("")
		await t.sec(2.0)
		await t.shot("v_beach0")
		for i in 3:
			P.yaw = q[1] + [0.6, 1.2, -0.6][i]
			await t.sec(0.5)
			await t.shot("v_beach%d" % (i + 1))
		# Ракурс образца: чуть выше роста, с отходом от воды.
		P.set_physics_process(false)
		P.set_process(false)
		P.hands.visible = false
		P.camera.top_level = true
		var f := Vector3(-sin(q[1]), 0, -cos(q[1]))
		for i in 6:
			var at: Vector3 = q[0] - f * [5.0, 9.0][i % 2] + f.cross(Vector3.UP) * [-4.0, 0.0, 4.0][i / 2]
			at = t.ground(at.x, at.z) + Vector3(0, 2.1, 0)
			P.camera.global_transform = Transform3D(Basis(Vector3.UP, q[1] + [0.35, 0.0, -0.25][i / 2]) * Basis(Vector3.RIGHT, 0.06), at)
			await t.sec(0.4)
			await t.shot("v_like%d" % i)
		G.hud.visible = true
	if only.contains("d"):
		await _dive(home)
	t.ok(true, "виды сняты")


## Под водой: кромка на стекле, дно у берега и глубже.
func _dive(home: Vector3) -> void:
	var P: Player = t.P
	G.sky.time = 3.45
	var q := _palms(home)
	var yaw: float = q[1]
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	t.hold("")
	G.hud.visible = false
	var at: Vector3 = q[0]
	for want: float in [2.2, 4.5, 8.0]:
		while G.world.height(at.x, at.z) > -want and at.distance_to(q[0]) < 160.0:
			at += f * 2.0
		await t.put(Vector3(at.x, 0.3, at.z))
		await t.sec(3.0)
		P.set_physics_process(false)
		P.yaw = yaw + 0.4
		P.pitch = -0.02
		if want < 3.0:
			for i in 5:
				await _eye(at, [0.30, 0.06, 0.0, -0.05, -0.30][i])
				await t.sec(0.5)
				await t.shot("v_dive_a%d" % i)
			await _eye(at, 0.45)
			await t.sec(0.35)
			await t.shot("v_dive_drops")
		await _eye(at, -minf(want * 0.55, 3.0))
		for i in 3:
			P.yaw = yaw + 0.4 + i * 1.3
			P.pitch = [-0.12, -0.30, 0.35][i]
			await t.sec(1.2)
			await t.shot("v_dive_%d_%d" % [int(want), i])
		P.set_physics_process(true)


func _eye(at: Vector3, y: float) -> void:
	var P: Player = t.P
	P.global_position = Vector3(at.x, y - (P.camera.global_position.y - P.global_position.y), at.z)
	P.velocity = Vector3.ZERO
	await t.sec(0.1)
	P._water(0.0)


## Тёплый пляж с пальмами и видом на море.
func _palms(p: Vector3) -> Array:
	for r in range(1, 400):
		for k in 28:
			var a := k * TAU / 28.0 + r * 0.1
			var q := p + Vector3(cos(a), 0, sin(a)) * r * 14.0
			var c: Dictionary = G.world.column(q.x, q.z)
			if c.biome != 1 or c.temp < 0.22 or c.height < 0.5 or c.height > 1.3:
				continue
			var n := 0
			for i in range(-1, 2):
				for j in range(-1, 2):
					for it: Dictionary in G.flora.items_of(Flora.cell(q) + Vector2i(i, j)):
						n += 1 if FloraDefs.LIST[it.k].m == "palm" else 0
			if n < 3:
				continue
			for m in 16:
				var b := m * TAU / 16.0
				var f := Vector3(cos(b), 0, sin(b))
				if G.world.height(q.x + f.x * 14.0, q.z + f.z * 14.0) < -0.8 and G.world.height(q.x + f.x * 60.0, q.z + f.z * 60.0) < -2.0:
					var s := ""
					for d in range(-8, 20, 2):
						s += "%.2f " % G.world.height(q.x + f.x * d, q.z + f.z * d)
					print("профиль берега: ", s)
					return [t.ground(q.x - f.x * 3.0, q.z - f.z * 3.0) + Vector3(0, 0.3, 0), atan2(-f.x, -f.z)]
	return [p, 0.0]


## Точка на берегу и поворот вдоль реки.
func _shore(p: Vector3, h: float) -> Array:
	for r in range(2, 60):
		for k in 24:
			var a := k * TAU / 24.0
			var q := p + Vector3(cos(a), 0, sin(a)) * r * 5.0
			var y := G.world.height(q.x, q.z)
			if y > h and y < h + 0.6 and G.world.water_level(q.x + cos(a) * 7.0, q.z + sin(a) * 7.0) > -900.0:
				return [t.ground(q.x, q.z) + Vector3(0, 0.3, 0), atan2(-cos(a), -sin(a)) + 0.6]
	return [p, 0.0]


func _tree(p: Vector3, m: String) -> Dictionary:
	var best := {}
	var bd := 1e9
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if FloraDefs.LIST[it.k].m == m and it.p.distance_to(p) < bd:
				bd = it.p.distance_to(p)
				best = it
	return best


func _open(p: Vector3) -> Vector3:
	var best := p
	var bs := -1e9
	for i in 60:
		var q: Vector3 = t.ground(p.x + sin(i * 2.4) * i * 0.4, p.z + cos(i * 2.4) * i * 0.4)
		var s := 0.0
		for k: Vector2i in G.flora._near:
			for it: Dictionary in G.flora._near[k].items:
				var d := G.flat(it.p - (q + Vector3(0, 0, -2.5))).length()
				if d < 4.0 and FloraDefs.LIST[it.k].t != "deco":
					s -= 4.0 - d
		s -= absf(G.world.height(q.x, q.z - 4.0) - q.y) + (5.0 if q.y < 1.6 else 0.0)
		if s > bs:
			bs = s
			best = q
	return best


func _rock(p: Vector3) -> Vector3:
	for r in range(1, 70):
		for k in 20:
			var a := k * TAU / 20.0
			var q := p + Vector3(cos(a), 0, sin(a)) * r * 8.0
			var c: Dictionary = G.world.column(q.x, q.z)
			if c.rock > 0.7 and absf(G.world.height(q.x + 1.0, q.z) - float(c.height)) > 0.9:
				return Vector3(q.x, c.height, q.z)
	return Vector3.INF
