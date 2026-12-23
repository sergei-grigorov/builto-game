extends RefCounted
## Прогулка по миру: каждый биом, под водой, пещера, лава, вулкан.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.hud.pad.visible = false
	var P := G.player
	P.health = 1e9
	var names := ["океан", "beach", "meadow", "forest", "taiga", "tundra", "desert", "savanna", "jungle", "mountain", "swamp"]
	var seen := {}
	var under := Vector3.ZERO
	for i in 24000 if not OS.get_cmdline_user_args().has("deep") else 3000:
		var r := sqrt(float(i)) * 34.0
		var a := i * 2.39996
		var x := cos(a) * r
		var z := sin(a) * r
		var c: Dictionary = G.world.column(x, z)
		var b: int = c.biome
		if b == 0:
			if under == Vector3.ZERO and c.height < -7.0 and c.height > -14.0 and c.temp > 0.15:
				under = Vector3(x, c.height, z)
			continue
		if c.lava > -900.0 and not seen.has("lava"):
			seen.lava = Vector3(x, c.height, z)
		if b == 9 and c.height < 30.0:
			continue
		if not seen.has(b):
			# Середина биома, а не край.
			var ok := true
			for q in 8:
				if G.world.biome(x + cos(q * 0.785) * 45.0, z + sin(q * 0.785) * 45.0) != b:
					ok = false
			if ok or b == 1:
				seen[b] = Vector3(x, c.height, z)
	if OS.get_cmdline_user_args().has("deep"):
		seen.clear()
		under = Vector3(368, G.world.height(368, 352), 352)
	for b: Variant in seen:
		var p: Vector3 = seen[b]
		G.sky.time = 8.42
		G.sky.weather = "clear"
		G.sky._next_weather = 99.0
		G.sky.rain = 0.0
		await t.put(p + Vector3(0, 1.0, 0))
		await t.sec(5.0)
		# Не внутри дерева: сдвигаемся на свободное место.
		for i in 40:
			var q: Vector3 = t.ground(p.x + sin(i * 2.4) * i * 0.4, p.z + cos(i * 2.4) * i * 0.4)
			var near := 1e9
			for k: Vector2i in G.flora._near:
				for it: Dictionary in G.flora._near[k].items:
					if FloraDefs.LIST[it.k].t in ["tree", "rock", "bush", "berry"]:
						near = minf(near, G.flat(it.p - q).length())
			if near > 3.6 or i == 39:
				P.global_position = q + Vector3(0, 0.3, 0)
				break
		P.yaw = G.game._nice_yaw(p)
		P.pitch = -0.06
		await t.sec(1.0)
		print(b, " ", p, " t=", snappedf(G.sky.temperature(p), 0.1))
		t.stats()
		await t.shot("t_%s" % (names[b] if b is int else b))
	if under != Vector3.ZERO:
		await t.put(under + Vector3(0, 2.0, 0))
		await t.sec(6.0)
		P.pitch = -0.2
		P.want_crouch = true
		await t.sec(3.0)
		P.air = 100.0
		P.pitch = 0.0
		await t.sec(0.3)
		P.want_crouch = false
		print("рыб ", G.fauna.fishes.size())
		await t.shot("t_under", 0.6)
	# Пещера.
	var cave := Vector3.ZERO
	for i in 40000:
		var x := G.rng.randf_range(-500, 500)
		var z := G.rng.randf_range(-500, 500)
		var h := G.world.height(x, z)
		if h < 3.0:
			continue
		var y := h - G.rng.randf_range(12.0, 40.0)
		if G.world.density(Vector3(x, y, z)) < -0.9 and G.world.density(Vector3(x + 2, y, z)) < -0.5 and G.world.density(Vector3(x, y, z + 2)) < -0.5:
			cave = Vector3(x, y, z)
			break
	if cave != Vector3.ZERO:
		await t.put(cave)
		P.bag.left = {"id": "torch", "n": 1, "lit": true}
		P.bag.touch()
		await t.sec(5.0)
		P.pitch = 0.0
		await t.shot("t_cave", 0.6)
	for i in 60000:
		var x := G.rng.randf_range(-700, 700)
		var z := G.rng.randf_range(-700, 700)
		if G.world.density(Vector3(x, -42.0, z)) < -0.6 and G.world.density(Vector3(x, -45.0, z)) < 0.0 and G.world.density(Vector3(x + 3, -42.0, z)) < 0.0:
			await t.put(Vector3(x, -41.5, z))
			P.active = false
			await t.sec(5.0)
			P.active = true
			P.pitch = -0.35
			await t.sec(0.2)
			await t.shot("t_lavacave", 0.6)
			break
