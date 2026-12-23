extends RefCounted
## Смотр: грядки, камыш, дно реки, скала, лава, обвал, горизонт. Буквы - что снимать.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.44
	var P := G.player
	t.hold("")
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "chrlb"
	var home := P.global_position
	if only.contains("c"):
		var o: Vector3 = t.ground(home.x, home.z)
		for k: Vector2i in G.flora._near:
			for it: Dictionary in G.flora._near[k].items:
				if it.p.distance_to(o) < 9.0:
					G.flora.gone[it.id] = 0
		G.flora.refresh_season()
		var kinds := FloraDefs.CROPS.keys()
		for part in 2:
			G.flora.crops.clear()
			for i in 6:
				for j in 2:
					var p: Vector3 = t.ground(o.x - 3.0 + i * 1.2, o.z - 2.6 - j * 1.1)
					G.flora.crops["%d,%d" % [i, j]] = {"k": kinds[part * 6 + i], "p": p, "g": 1.0 if j == 0 else 0.7, "w": 1.0}
			G.flora._crop_dirty = true
			await t.put(o + Vector3(0, 0.2, 0))
			P.yaw = 0.0
			P.pitch = -0.50
			await t.sec(1.0)
			await t.shot("s_crop%d" % part)
		G.flora.crops.clear()
		G.flora._crop_dirty = true
	if only.contains("t"):
		# Внутри кроны: ёлка, дуб и куст.
		for want: String in ["fir", "oak", "bush"]:
			var got := Vector3.INF
			var size := 0.0
			for k: Vector2i in G.flora._near:
				for it: Dictionary in G.flora._near[k].items:
					if str(FloraDefs.LIST[it.k].m) == want and it.p.distance_to(home) < 60.0 and it.s > size:
						got = it.p
						size = it.s
			if got == Vector3.INF:
				print("нет ", want)
				continue
			var up := {"fir": 1.0, "oak": 4.2, "bush": 0.0}[want] as float
			P.set_physics_process(false)
			for i in 2:
				P.global_position = got + Vector3(0.9, up, 0.3)
				P.yaw = [-PI * 0.5, PI * 0.5][i]
				P.pitch = 0.05
				await t.sec(0.8)
				await t.shot("s_in_%s%d" % [want, i])
		P.set_physics_process(true)
	if only.contains("m"):
		# Самая высокая гора в округе: вид издали и с подножия.
		var peak := Vector3.ZERO
		for i in 900:
			var q := home + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 60.0
			var h := G.world.height(q.x, q.z)
			if h > peak.y:
				peak = Vector3(q.x, h, q.z)
		print("вершина ", peak)
		for i in 3:
			var far: float = [420.0, 240.0, 120.0][i]
			var from := peak
			for k in 16:
				var q := peak + Vector3(cos(k * TAU / 16.0), 0, sin(k * TAU / 16.0)) * far
				var h := maxf(G.world.height(q.x, q.z), 0.0)
				if h < from.y:
					from = Vector3(q.x, h, q.z)
			await t.put(from + Vector3(0, 9.0, 0))
			P.set_physics_process(false)
			P.yaw = atan2(from.x - peak.x, from.z - peak.z)
			P.pitch = 0.04
			await t.sec(8.0)
			await t.shot("s_mount%d" % i)
	if only.contains("h"):
		var best := home
		for i in 40:
			var q := home + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * i * 9.0
			var h := G.world.height(q.x, q.z)
			if h > best.y and h < 70.0:
				best = Vector3(q.x, h, q.z)
		await t.put(best + Vector3(0, 6.0, 0))
		P.set_physics_process(false)
		await t.sec(8.0)
		for i in 4:
			P.yaw = i * PI * 0.5
			P.pitch = -0.02
			await t.sec(0.4)
			await t.shot("s_far%d" % i)
			t.stats()
		var row := ""
		for i in 14:
			row += "%d " % int(G.world.column(P.global_position.x, P.global_position.z - 40.0 - i * 20.0).biome)
		var cnt := 0
		for k: Vector2i in G.flora._far:
			var mm: MultiMesh = (G.flora._far[k] as MultiMeshInstance3D).multimesh
			cnt += mm.instance_count if mm != null else 0
		print("биомы вперёд ", row, " дальних деревьев ", cnt, " плиток ", G.flora._far.size())
		var v: Dictionary = {}
		for q: Dictionary in G.folk.around(P.global_position, 2):
			if G.flat(q.p).distance_to(G.flat(P.global_position)) > 130.0 and v.is_empty():
				v = q
		if not v.is_empty():
			var d: Vector3 = v.p - P.global_position
			var pp: Vector3 = v.p - Vector3(d.x, 0, d.z).normalized() * 120.0
			await t.put(Vector3(pp.x, maxf(G.world.height(pp.x, pp.z), 0.0) + 24.0, pp.z))
			P.yaw = atan2(-d.x, -d.z)
			P.pitch = -0.12
			await t.sec(8.0)
			await t.shot("s_village")
			G.sky.time = 3.95
			await t.sec(1.5)
			await t.shot("s_village_night")
			G.sky.time = 3.44
		P.set_physics_process(true)
	if only.contains("r"):
		var n := 0
		for i in 900:
			var q := home + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 14.0
			var c: Dictionary = G.world.column(q.x, q.z)
			if c.river > 0.3 and c.height < -1.6 and n < 1:
				n += 1
				await t.put(Vector3(q.x, c.height + 0.1, q.z))
				P.set_physics_process(false)
				await t.sec(4.0)
				for y in 2:
					P.yaw = y * 1.6
					P.pitch = -0.12
					await t.sec(0.3)
					await t.shot("s_river%d" % y)
				P.set_physics_process(true)
				var up := q
				for j in 40:
					up = q + Vector3(j * 0.8, 0, 0)
					if G.world.height(up.x, up.z) > 0.25:
						break
				await t.put(Vector3(up.x, G.world.height(up.x, up.z) + 0.4, up.z))
				await t.sec(3.0)
				P.yaw = PI * 0.5
				P.pitch = -0.25
				await t.sec(0.3)
				await t.shot("s_bank")
	if only.contains("b"):
		var o: Vector3 = t.ground(home.x, home.z)
		var y := o.y - 13.0
		for i in 10:
			G.terrain.dig(Vector3(o.x + sin(i * 0.8) * 0.8, y + 0.6 * sin(i * 1.3), o.z - i * 1.0), 2.0, 0.98)
		await t.put(Vector3(o.x, y - 1.2, o.z))
		G.hud.visible = false
		var g := Glow.make(G.game, Color("ffb060"), 12.0, 1.6)
		g.global_position = Vector3(o.x, y + 0.6, o.z - 3.0)
		await t.sec(4.0)
		P.yaw = 0.0
		P.pitch = 0.05
		await t.sec(0.4)
		await t.shot("s_rock")
		var at := Vector3(o.x, y + 1.9, o.z - 5.0)
		P.collapse(at, 5.0, y - 1.9, G.world.material(at + Vector3(0, 1.0, 0)))
		await t.sec(0.5)
		await t.shot("s_fall0")
		await t.sec(2.5)
		P.pitch = -0.15
		await t.sec(0.2)
		await t.shot("s_fall1")
		var rocks := 0
		for b in G.loose.get_children():
			if b is LooseItem and b.st.id == "boulder":
				rocks += 1
		t.ok(rocks >= 3, "скала рухнула глыбами: %d" % rocks)
		t.ok(P.health > 60.0, "в стороне от обвала цел: %.0f" % P.health)
		g.queue_free()
		G.hud.visible = true
	if only.contains("l"):
		G.hud.visible = false
		var c := Vector3(home.x, -43.0, home.z)
		for i in 7:
			G.terrain.dig(Vector3(c.x + (i % 3 - 1) * 3.0, c.y - 0.6, c.z - i * 1.7), 3.4, 0.98)
		G.terrain.pour(Vector3(c.x, -43.4, c.z + 2.4), 3.0, 5)
		await t.put(Vector3(c.x, -41.6, c.z + 2.6))
		P.set_physics_process(false)
		P.health = 100.0
		await t.sec(5.0)
		P.yaw = 0.0
		P.pitch = -0.28
		await t.sec(1.0)
		await t.shot("s_lava0")
		await t.sec(1.2)
		await t.shot("s_lava1")
		G.loose.drop({"id": "log", "n": 1, "l": 2.0}, Vector3(c.x, -42.0, c.z - 1.0), Vector3(0, -1, 0))
		await t.sec(1.5)
		var left := 0
		for b in G.loose.get_children():
			if b is LooseItem and b.st.id == "log" and not b.is_queued_for_deletion():
				left += 1
		t.ok(left == 0, "бревно в лаве сгорело")
		P.set_physics_process(true)
		G.hud.visible = true
