extends RefCounted
## Жители, звери и руки вблизи и вдали. Арг: p - люди, b - звери, h - руки, v - живая деревня,
## s - за делами, вечером и ночью, d - своё тело.


const ALL: Array[String] = ["man0", "man1", "man2", "woman0", "woman1", "smith", "sailor", "guard", "captain", "boy", "girl"]
const BEASTS: Array = [["horse", Vector3(-2.75, 0, 1.55), 0.75, -0.35], ["cow", Vector3(1.95, 0, 1.35), -0.70, 0.35], ["sheep", Vector3(-0.35, 0, 0.55), 0.35, -0.15], ["sheep", Vector3(-1.45, 0, -0.55), 1.25, 0.0], ["boar", Vector3(1.10, 0, -0.95), -0.65, 0.3], ["dog", Vector3(-0.35, 0, -1.40), 0.45, 0.0], ["chicken", Vector3(2.55, 0, -1.25), 0.9, 0.0], ["chicken", Vector3(-2.35, 0, -1.55), -0.7, 0.0], ["chicken", Vector3(2.05, 0, -1.95), 0.3, 0.0], ["deer", Vector3(12.9, 0, 0.95), 0.75, -0.45], ["bear", Vector3(16.75, 0, 1.15), -0.45, 0.2], ["wolf", Vector3(14.55, 0, -0.25), 0.35, -0.25], ["rabbit", Vector3(15.75, 0, -1.55), -0.35, 0.0], ["rabbit", Vector3(13.65, 0, -1.65), 0.8, 0.0], ["fox", Vector3(17.2, 0, -0.9), -0.5, 0.0]]


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "pbhv"
	var o: Vector3 = await Y._flat(t)
	await t.put(o + Vector3(0, 1.5, 6))
	await t.sec(3.0)
	var made: Array[Node3D] = []
	var put := func(body: String, at: Vector3, yaw: float, tint := [], man := true) -> Limbs:
		var s := Limbs.new()
		G.game.add_child(s)
		s.setup(body, G.meta.rig if man else G.meta.beast, G.meta.parent if man else G.meta.beast_parent, "person" if man else "solid:skin")
		at.y = G.world.top(at.x, at.z)
		s.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
		for i in tint.size():
			s.mi.set_instance_shader_parameter(["shirt", "pants", "hair"][i], Color(tint[i]))
		made.append(s)
		return s
	var P0 := G.player
	var clean := func() -> void:
		for n in made:
			n.queue_free()
		made.clear()
	var tris := func(name: String) -> int:
		var m := G.people(name)
		return (m.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	if only.contains("p"):
		for n: String in ALL:
			print("    ", n, ": вблизи ", tris.call(n), ", вдали ", tris.call(n + "_far"))
		t.ok(ALL.all(func(n: String) -> bool: return tris.call(n) < 15000 and tris.call(n + "_far") < 700), "треугольников в меру")
		var looks := [["man0", ["b5583f", "5c4a3c", "7a4a2a"]], ["woman0", ["4f8f8a", "5c4a3c", "c07838"]], ["man2", ["d9b45a", "35557f", "e8b858"]], ["woman1", ["8c5f8a", "6b5a44", "c9c4bc"]], ["man1", ["6b8f5a", "4a4a5a", "3a2a24"]]]
		var row := []
		for i in looks.size():
			row.append(put.call(looks[i][0], o + Vector3(-2.2 + i * 1.1, 0, 0), PI + (i - 2) * -0.12, looks[i][1]))
		await Y._look(t, o + Vector3(0, 0.95, 0), Vector3(0, 0.35, 4.0), "fo_row")
		# Позы: машет, несёт перед собой, сидит, наклонился.
		(row[0] as Limbs).pose("armR", Vector3(0.15, 0, 2.60), 1.0)
		(row[1] as Limbs).pose("armL", Vector3(1.15, 0, -0.10), 1.0)
		(row[1] as Limbs).pose("armR", Vector3(1.15, 0, 0.10), 1.0)
		(row[2] as Limbs).pose("chest", Vector3(-0.55, 0, 0), 1.0)
		(row[2] as Limbs).pose("armR", Vector3(1.4, 0, 0.0), 1.0)
		(row[2] as Limbs).pose("armL", Vector3(1.0, 0, 0.0), 1.0)
		(row[3] as Limbs).shift("hips", Vector3(0, -0.53, 0), 1.0)
		for q: String in ["L", "R"]:
			(row[3] as Limbs).pose("leg" + q, Vector3(1.50, 0.18 if q == "L" else -0.18, 0), 1.0)
			(row[4] as Limbs).pose("leg" + q, Vector3(0.55 if q == "L" else -0.55, 0, 0), 1.0)
			(row[4] as Limbs).pose("arm" + q, Vector3(-0.5 if q == "L" else 0.5, 0, 0), 1.0)
		await Y._look(t, o + Vector3(0, 0.85, 0), Vector3(1.6, 0.35, 3.7), "fo_pose")
		(row[1] as Limbs).pose("armL", Vector3.ZERO, 1.0)
		(row[1] as Limbs).pose("armR", Vector3.ZERO, 1.0)
		await Y._look(t, o + Vector3(-1.1, 1.38, 0), Vector3(0.25, 0.10, 1.75), "fo_close")
		for s: Limbs in row:
			s.near(99.0, 11.0)
		await Y._look(t, o + Vector3(0, 0.95, 0), Vector3(0, 0.5, 9.0), "fo_far")
		clean.call()
	if only.contains("r"):
		# Те же ракурсы и тот же бок солнца, что на рендерах-образцах: ряд жителей и звери.
		P0.visible = false
		var su: Vector3 = G.sky.sun_from
		print("    солнце ", snappedf(rad_to_deg(asin(su.y)), 0.1), " градусов")
		var B := Basis(Vector3.UP, atan2(-su.x, -su.z) - atan2(-0.5, 0.866))
		var gy := G.world.top(o.x, o.z)
		var cam := Camera3D.new()
		G.game.add_child(cam)
		var film := func(at: Vector3, to: Vector3, fov: float, name: String) -> void:
			cam.fov = fov
			var e := o + B * (at * 1.0)
			var c := o + B * to
			e.y = gy + at.y
			c.y = gy + to.y
			cam.look_at_from_position(e, c)
			P0.set_physics_process(false)
			P0.global_position = e + (e - c).normalized() * 4.0
			cam.make_current()
			await t.sec(0.6)
			await t.shot(name)
		var cast := [["man2", "efe4cf", "35557f", "5b3a25", "f0b98d"], ["woman0", "4f8f8a", "4f8f8a", "a35a2c", "f4c6a0"], ["smith", "b9835a", "4a4038", "2f2622", "e2a273"], ["woman1", "d9a24a", "b5583f", "8e8b88", "f0b98d"], ["sailor", "c94f3a", "35557f", "2f2622", "c98457"], ["guard", "35557f", "5c4a3c", "a35a2c", "f0b98d"], ["captain", "a63f35", "e9dcc2", "8e8b88", "e2a273"], ["man0", "c94f3a", "4a4038", "5b3a25", "f0b98d"], ["man1", "4f8f8a", "35557f", "c9a05a", "f4c6a0"], ["boy", "d9a441", "6b7f4a", "c9a05a", "f4c6a0"], ["girl", "c96a7a", "c96a7a", "5b3a25", "e2a273"]]
		var K := 1.10
		if only.contains("p"):
			for i in cast.size():
				var q: Array = cast[i]
				var l: Limbs = put.call(q[0], o + B * Vector3((-3.4 + i * 0.86) * K, 0, 0), B.get_euler().y, q.slice(1, 4))
				var tone := Color(q[4]).srgb_to_linear() / Color("f4c6a0").srgb_to_linear()
				tone.a = 1.0
				l.mi.set_instance_shader_parameter("skin", tone.linear_to_srgb())
				if i > 8:
					l.scale *= 0.67
			for q: Array in [["a", Vector3(-1.55, 1.05, -4.0), Vector3(-1.55, 0.78, 0), 40.0], ["b", Vector3(1.95, 1.05, -4.0), Vector3(1.95, 0.78, 0), 40.0], ["c", Vector3(-2.0, 1.45, -1.6), Vector3(-2.0, 1.28, 0), 42.0], ["e", Vector3(1.0, 1.45, -1.6), Vector3(1.0, 1.28, 0), 42.0], ["k", Vector3(4.2, 0.95, -2.6), Vector3(4.2, 0.60, 0), 42.0], ["d", Vector3(-3.2, 1.0, 3.6), Vector3(-0.6, 0.78, 0), 44.0]]:
				await film.call(q[1] * K, q[2] * K, q[3], "fr_" + str(q[0]))
			clean.call()
		if only.contains("b"):
			for q: Array in BEASTS:
				var l: Limbs = put.call("a_" + str(q[0]), o + B * (q[1] as Vector3), B.get_euler().y + float(q[2]), [], false)
				l.pose("neck", Vector3(0, float(q[3]), 0), 1.0)
			for q: Array in [["yard", Vector3(0.35, 1.55, -4.7), Vector3(-0.05, 0.66, 0.0), 46.0], ["faces", Vector3(-0.55, 1.05, -3.3), Vector3(-0.45, 0.72, 0.0), 44.0], ["wild", Vector3(15.2, 1.40, -4.4), Vector3(14.95, 0.80, 0.3), 46.0], ["wildf", Vector3(15.7, 1.15, -3.2), Vector3(14.6, 0.85, 0.3), 46.0]]:
				await film.call(q[1], q[2], q[3], "fr_" + str(q[0]))
			clean.call()
		P0.visible = true
		P0.camera.make_current()
		P0.set_physics_process(true)
		cam.queue_free()
		return
	if only.contains("b"):
		var kinds := ["cow", "horse", "sheep", "goat", "dog", "boar", "chicken", "rabbit", "deer", "wolf", "fox", "bear", "tiger", "monkey", "croc", "camel"]
		var sum := ""
		for k: String in kinds:
			sum += "%s %d/%d  " % [k, tris.call("a_" + k), tris.call("a_" + k + "_far")]
		print("    ", sum)
		for q: Array in [["cow", -2.9, -1.6, 0.9], ["horse", 2.6, -2.2, -0.9], ["sheep", -1.0, -0.2, 0.7], ["goat", 0.6, -1.0, -0.6], ["dog", 0.35, 0.9, 0.4], ["boar", 2.4, 0.3, -0.7], ["chicken", -0.6, 1.5, 0.5], ["rabbit", 1.35, 1.6, -0.6]]:
			put.call("a_" + str(q[0]), o + Vector3(q[1], 0, q[2]), PI + float(q[3]), [], false)
		await Y._look(t, o + Vector3(0, 0.7, -0.4), Vector3(0, 0.9, 5.2), "fo_yard")
		clean.call()
		for q: Array in [["deer", -2.6, -1.2, 0.8], ["bear", 1.9, -1.6, -0.6], ["wolf", -0.7, -0.2, 0.6], ["fox", 0.6, 0.9, -0.5], ["tiger", 3.0, 0.4, -0.9], ["monkey", -1.5, 1.4, 0.5], ["croc", -2.8, 0.9, 1.2], ["camel", 0.2, -3.6, 0.7]]:
			put.call("a_" + str(q[0]), o + Vector3(q[1], 0, q[2]), PI + float(q[3]), [], false)
		await Y._look(t, o + Vector3(0, 0.7, -0.4), Vector3(0, 0.9, 5.2), "fo_wild")
		clean.call()
	if only.contains("h"):
		var P := G.player
		for id: String in ["axe_stone", "pick_stone"]:
			P.bag.gain({"id": id, "n": 1})
		await t.sec(1.5)
		await t.shot("fo_hand0")
		for i in 6:
			P.bag.sel = i
			P.hands.refresh()
			if not P.bag.hand().is_empty():
				break
		await t.sec(1.0)
		await t.shot("fo_hand1")
	if only.contains("v"):
		var w: Dictionary = {}
		for q in G.folk.around(G.player.global_position, 6):
			if w.is_empty() and not q.get("wild", false):
				w = q
		Ages.hurry(w)
		await t.put(w.p + Vector3(6, 1.0, 6))
		await t.sec(12.0)
		var c: Vector3 = w.fire
		await Y._look(t, c + Vector3(0, 0.9, 0), Vector3(5.5, 1.2, 7.0), "fo_village")
		var info := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		print("    деревня: жителей ", G.folk.people.size(), ", вызовов ", info, ", граней ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		t.ok(G.folk.people.size() > 2, "жители на месте")
	if only.contains("d"):
		var P := G.player
		for q: Array in [["stand", -1.25], ["sit", -0.85], ["lie", -0.55]]:
			P.rest = "" if q[0] == "stand" else q[0]
			P.pitch = q[1]
			await t.sec(1.2)
			await t.shot("fo_self_" + str(q[0]))
		P.rest = ""
		P.pitch = 0.0
	if only.contains("g"):
		# Особая одежда у живых: стражник у острога и моряки на судне.
		var v: Dictionary = {}
		for q in G.folk.around(G.player.global_position, 3):
			if v.is_empty() and q.style != "tent":
				v = q
		await t.put(v.p + Vector3(6, 1.0, 6))
		await t.sec(7.0)
		v.pop = 8
		G.folk.gossip.bad(v, "kill", 40)
		var J := G.folk.jail
		J._catch = 0.0
		for i in 60:
			await t.sec(1.0)
			if is_instance_valid(J.guard) or is_instance_valid(J._seek):
				break  # часовой у острога или тот, кто пришёл брать: одеты одинаково
		var g: Person = J.guard if is_instance_valid(J.guard) else J._seek if is_instance_valid(J._seek) else null
		t.ok(g != null and g.wear == "guard" and (g._sk._name.begins_with("guard") or g._sk._name.begins_with("w:marine")), "стражник в форме: %s" % (g.pname if g else "нет"))
		if g:
			await Y._look(t, g.global_position + Vector3(0, 1.0, 0), -g.global_transform.basis.z * 2.6 + Vector3(0.8, 0.4, 0), "fo_guard")
		var ship := Vehicle.new()
		for q: Array in [[Harbor.Hand.new(), false, "sailor"], [Dockside.Sailor.new(), true, "captain"]]:
			q[0].ship = ship
			q[0].helm = q[1]
			ship._len = 16.0
			t.ok(Brain._wear(q[0]) == q[2], "на судне: %s" % q[2])
		ship.free()
	if only.contains("s"):
		var w: Dictionary = {}
		for q in G.folk.around(G.player.global_position, 6):
			if w.is_empty() and not q.get("wild", false):
				w = q
		Ages.hurry(w)
		await t.put(w.p + Vector3(4, 1.0, 4))
		await t.sec(14.0)
		var seen := {}
		var n := 0
		for turn: Array in [[3.42, "day"], [3.80, "eve"], [4.02, "night"]]:
			G.sky.time = turn[0]
			await t.sec(20.0 if turn[1] != "day" else 1.0)
			seen.clear()
			for m: Node3D in G.folk.people:
				if not m is Person or n > 9:
					continue
				var st: String = (m as Person).state
				if seen.has(st):
					continue
				seen[st] = true
				var f := -m.global_transform.basis.z
				await Y._look(t, m.global_position + Vector3(0, 0.75, 0), f * 2.3 + Vector3(0.7, 0.55, 0.2), "fo_%s_%s" % [turn[1], st])
				print("    ", turn[1], " ", st, " ", (m as Person).look if "look" in m else "")
				n += 1
