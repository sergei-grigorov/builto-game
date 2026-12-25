extends RefCounted
## Грузоподъём: блоки, канат, гак, поворот реи, палета с грузом, сетка люка, крепление, шлюпка.

var Y: RefCounted


func run(t: Node, seed_v: int) -> void:
	Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.2
	G.sky.time = 3.45
	var P := G.player
	var B := G.build
	var c: Vector3 = await Y._flat(t)
	# Кран на берегу: столб, на нём гик, на конце блок с гаком, у столба второй блок.
	var post := B.add("log", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), c + Vector3(0, 2.2, 0)), Vector3(5.0, 0.32, 0.32))
	await t.sec(0.5)
	var rig: Rig = B.rig
	var pp: Build.Piece = B.parts[post]
	rig.put("boom", Transform3D(Basis.IDENTITY, c + Vector3(1.8, 4.2, 0)), Vector3(3.2, 0.12, 0.12), {"mast": Rig.rid_of(pp), "rid": Rig.fresh()})
	await t.sec(0.3)
	var boom := rig.spars[0]
	P.bag.slots[0] = {"id": "pulley", "n": 4}
	P.bag.slots[1] = {"id": "hook", "n": 2}
	P.bag.slots[2] = {"id": "rope", "n": 20}
	P.bag.slots[3] = {"id": "stone", "n": 20}
	P.bag.slots[4] = {}
	P.bag.sel = 0
	P.bag.touch()
	P.set_physics_process(false)
	P.global_position = c + Vector3(3.0, 1.9, 1.6)
	P.reset_physics_interpolation()
	await t.sec(0.2)
	await t.aim(c + Vector3(3.2, 4.2, 0))
	print("    ", t.names())
	t.ok(await t.do("Повесить блок"), "блок на гике")
	await t.sec(0.4)
	P.bag.sel = 1
	P.bag.touch()
	var a: Build.Piece = rig.crane.pulleys[0]
	await t.aim(a.xf.origin)
	print("    ", t.names())
	t.ok(await t.do("Подвесить гак"), "гак подвешен")
	# Второй блок у столба и канат: гик - столб - колышек.
	rig.put("pulley", Transform3D.IDENTITY, Props.size("pulley"), {"on": [Rig.rid_of(pp), 1.6, 0.2, 0.0], "rid": Rig.fresh()})
	await t.sec(0.3)
	var b: Build.Piece = rig.crane.pulleys[1]
	P.bag.sel = 2
	P.bag.touch()
	await t.aim(a.xf.origin)
	print("    ", t.names())
	await t.do("Привязать канат")
	P.global_position = c + Vector3(1.6, 1.9, 1.8)
	await t.sec(0.2)
	await t.aim(b.xf.origin)
	print("    ", t.names())
	await t.do("Натянуть сюда")
	await t.aim(b.xf.origin)
	await t.do("Привязать канат")
	P.global_position = c + Vector3(1.2, 0.3, 1.8)
	await t.sec(0.2)
	await t.aim(c + Vector3(0, 0.8, 0))
	print("    ", t.names())
	await t.do("Натянуть сюда")
	await t.sec(0.3)
	var ch := rig.crane.chain(a)
	t.ok((ch.all as Array).size() == 2 and ch.tail, "цепь из двух блоков, тянуть есть за что: %d кг" % int(ch.force))
	# Палета под гаком.
	var pal := G.loose.spawn({"id": "pallet", "n": 1}, Transform3D(Basis.IDENTITY, Vector3(a.xf.origin.x, c.y + 0.4, a.xf.origin.z)), Vector3.ZERO)
	P.set_physics_process(true)
	await t.sec(1.2)
	await t.put(pal.global_position + Vector3(0, 0.3, 1.9))
	P.bag.sel = 3
	P.bag.touch()
	await t.aim(pal.global_position)
	print("    ", t.names())
	await t.do("Положить: ")
	P.bag.slots[3] = {"id": "ore_iron", "n": 12}
	await t.do("Положить: ")
	P.bag.slots[3] = {"id": "log", "n": 2}
	await t.do("Положить: ")
	t.ok(int(Cargo.weight(pal.st)) > 100, "на палете " + Cargo.note(pal.st))
	P.bag.sel = 4
	P.bag.touch()
	a.data.len = 2.6
	await t.sec(1.2)
	await t.aim(rig.crane.state[a].at)
	print("    ", t.names())
	await t.shot("c_hook")
	t.ok(await t.do("Зацепить"), "палета на гаке")
	await t.sec(0.6)
	var y0 := pal.global_position.y
	for i in 7:
		rig.crane.haul(a, 0.42)
		await t.sec(0.2)
	await t.sec(1.0)
	t.ok(pal.global_position.y > y0 + 1.0, "поднято на %.1f м" % (pal.global_position.y - y0))
	await t.shot("c_up")
	var was := pal.global_position
	P.global_position = c + Vector3(-1.5, 0.3, 3.4)
	await t.sec(0.2)
	await t.aim(rig.end(rig.lines[1], "b"))
	print("    ", t.names())
	for i in 9:
		rig.crane.swing(a, 0.13)
		await t.sec(0.15)
	await t.sec(1.0)
	t.ok(G.flat(pal.global_position - was).length() > 1.5, "рея повернулась с грузом на %.1f м" % G.flat(pal.global_position - was).length())
	await t.aim(pal.global_position)
	await t.shot("c_swing")
	for i in 9:
		rig.crane.haul(a, -0.42)
		await t.sec(0.2)
	await t.sec(1.0)
	rig.crane.release(a)
	await t.sec(1.0)
	t.ok(pal.global_position.y < y0 + 0.35 and is_instance_valid(pal), "опущена: %.2f" % (pal.global_position.y - y0))
	# Судно: сетка люка и груз на палубе.
	var s: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 8, 20)
	await t.sec(5.0)
	var v := Shipwright.spawn("galleon", Transform3D(Basis(Vector3.UP, 0.4), s + Vector3(0, -1.6, 0)))
	v.moored = true
	await t.sec(5.0)
	var hole: Build.Piece = null
	var ship: Yard.Ship = load("res://tests/run_fit.gd").new()._ship(v)
	var ys := {}
	for q in ship.decks:
		ys[q.data.y] = true
	var top := float(Shipwright.PLANS.galleon.decks[-3])  # главная палуба: выше только юты
	for q in ship.decks:
		if q.data.y == top and absf(float(q.data.at[0]) - 1.0) < 1.3 and int(q.data.strip) == Yard.strips(ship) / 2:
			hole = q
	print("    палубы ", ys.keys(), " снимаем ", hole.data.at if hole else "нет")
	var at := hole.xf.origin
	for q in ship.decks.duplicate():
		if q.data.y == top and q.xf.origin.distance_to(at) < 0.85:
			v._free_part(q)
	await t.sec(0.6)
	ship = load("res://tests/run_fit.gd").new()._ship(v)
	var g := Yard.plan_grate(ship, ship.xf.affine_inverse() * (v.global_transform * at))
	t.ok(g.has("data"), "сетка ложится на люк: %s" % str(g.get("size", g.get("bad"))))
	if g.has("data"):
		v.attach("hatchnet", g.xf, g.size, g.data)
	await t.sec(0.4)
	await Y._look(t, v.global_transform * at, v.global_basis * Vector3(3, 2.6, 2), "c_net")
	# Бочка и палета на палубе привязаны.
	var bar := G.loose.spawn({"id": "pallet", "n": 1, "load": [{"id": "barrel", "n": 1}, {"id": "cloth", "n": 5}, {"id": "stone", "n": 6}]}, Transform3D(v.global_basis, v.global_transform * (at + Vector3(0, 0.6, 2.6))), Vector3.ZERO)
	await t.sec(1.5)
	P.bag.slots[2] = {"id": "rope", "n": 20}
	Cargo.lash(bar)
	await t.sec(0.6)
	var tied := v.parts.filter(func(q: Build.Piece) -> bool: return q.fix == "lashed")
	t.ok(tied.size() == 1, "груз привязан к палубе")
	if tied.size() == 1:
		await Y._look(t, v.global_transform * (tied[0] as Build.Piece).xf.origin, v.global_basis * Vector3(2, 1.8, 1.6), "c_lash")
	# Гак над люком снимает сетку.
	var nets := v.parts.filter(func(q: Build.Piece) -> bool: return q.data.get("form", "") == "grate" and not q.data.has("sump"))
	var net: Build.Piece = nets[0] if not nets.is_empty() else null
	if net:
		v.rig.put("pulley", Transform3D.IDENTITY, Props.size("pulley"), {"on": [int(v.rig.spars[0].data.rid), 0, 0, 0], "rid": Rig.fresh(), "len": 1.0})
		await t.sec(0.5)
		var pl: Build.Piece = v.rig.crane.pulleys[0]
		v.rig.crane.state[pl].at = v.global_transform * net.xf.origin + Vector3(0, 0.3, 0)
		var near := v.rig.crane.near(pl)
		print("    у гака: ", near.get("name"))
		t.ok(near.get("name", "") == "сетку люка", "гак видит сетку")
		v.rig.crane.hook(pl)
		await t.sec(0.3)
		t.ok(not net in v.parts, "сетка снята краном")
