extends RefCounted
## Острог: взяли под стражу, вещи отобрали, стена, подкоп, работа, побег, свобода.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.40
	var P := G.player
	var F := G.folk
	var J := F.jail
	var v: Dictionary = {}
	for q in F.around(P.global_position, 3):
		if q.style != "tent" and v.is_empty():
			v = q
	await t.put(v.p + Vector3(6, 1.0, 6))
	await t.sec(7.0)
	P.bag.gain({"id": "coin", "n": 33})
	P.bag.gain({"id": "log", "n": 1})
	var coins: int = P.bag.count("coin")
	v.pop = 8
	F.gossip.bad(v, "kill", 40)
	t.ok(v.has("wanted"), "в розыске, репутация %d" % int(v.rep))
	J._catch = 0.0
	for i in 40:
		await t.sec(1.0)
		if not J.on.is_empty():
			break
	t.ok(not J.on.is_empty(), "взяли под стражу")
	if J.on.is_empty():
		return
	await t.sec(4.0)
	t.ok(J.inside(P.global_position) and P.global_position.y > G.vec(J.on.at).y - 0.6, "сидит внутри: %s" % str(P.global_position - G.vec(J.on.at)))
	t.ok(P.bag.count("coin") == 0 and (J.on.things as Array).size() > 0, "вещи отобрали: %d" % (J.on.things as Array).size())
	var up := 0
	for id: int in J.on.ids:
		if G.build.parts.has(id):
			up += 1
	t.ok(up == (J.on.ids as Array).size(), "сруб стоит: %d из %d" % [up, (J.on.ids as Array).size()])
	t.ok(is_instance_valid(J.guard), "стражник на посту")
	print("    яма до копки: ", J.hole())
	await Y._look(t, G.vec(J.on.at) + Vector3(0, 1.2, 0), Vector3(-6, 4.0, -8).rotated(Vector3.UP, float(J.on.yaw)), "ja_hut")
	J.on.out = false
	J._door(G.vec(J.on.at) + Vector3(0, 0.5, 0))
	await t.sec(1.0)
	J.on.look = 0.0
	var bread: int = P.bag.count("bread")
	for i in 30:
		await t.sec(1.0)
		if P.bag.count("bread") > bread:
			break
	t.ok(P.bag.count("bread") == bread + 1, "принесли поесть")
	# Стена руками.
	var log: Build.Piece = null
	for id: int in J.on.ids:
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.item == "log" and q.xf.origin.y > G.vec(J.on.at).y + 0.5 and log == null:
			log = q
	P.acts.list.clear()
	J.wall_acts(P.acts, log, log.xf.origin)
	var hits := 0
	J.guard.global_position += Vector3(30, 0, 0)
	while hits < 60 and G.build.parts.has(log.id):
		(P.acts.list[0].fn as Callable).call()
		hits += 1
	t.ok(not G.build.parts.has(log.id) and hits > 20, "бревно вышибли руками за %d ударов" % hits)
	t.ok(J.broken() == 0, "других следов нет: %d" % J.broken())
	# Подкоп.
	var at := G.vec(J.on.at)
	for i in 5:
		G.terrain.dig(at + Vector3(0, 0.1 - i * 0.3, 0), 0.6, 0.12)
	await t.sec(1.0)
	t.ok(J.hole() > 0.6, "яму видно: %.2f" % J.hole())
	P.health = 100.0
	J.mend()
	await t.sec(1.0)
	t.ok(J.hole() < 0.45, "засыпали: %.2f" % J.hole())
	J.guard.global_position = G.vec(J.on.post) + Vector3(0, 0.5, 0)
	# Отработка.
	J.on.look = 5.0
	J.on.work = 0.0
	G.sky.time = floorf(G.sky.time) + 1.4
	J.on.last = G.sky.time
	P.health = 100.0
	await t.sec(3.0)
	t.ok(J.on.get("day", false) and not J.inside(P.global_position), "вывели на работу")
	t.ok(P.bag.count("axe_stone") == 1, "дали топор")
	await t.sec(8.0)
	t.ok(J.guard.global_position.distance_to(P.global_position) < 20.0, "стражник рядом: %.0f м" % J.guard.global_position.distance_to(P.global_position))
	G.sky.time = floorf(G.sky.time) + 0.85
	await t.sec(2.0)
	t.ok(J.inside(P.global_position) and P.bag.count("axe_stone") == 0, "ночью в камеру, топор сдал")
	G.sky.time = floorf(G.sky.time) + 1.35
	await t.sec(2.0)
	J.on.work = 11.5
	P.bag.gain({"id": "plank", "n": 4})
	t.ok(not J._haul().is_empty(), "есть что сдать")
	J.deliver()
	await t.sec(1.0)
	t.ok(J.on.is_empty() and P.bag.count("coin") == coins, "отпустили с вещами, монет %d" % P.bag.count("coin"))
	t.ok(int(v.rep) == -15 and not v.has("wanted"), "простили в меру: %d" % int(v.rep))
	# Побег с людьми: поймали и вернули, потом ушёл далеко.
	var men := F.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and q.village == v and not q.kid and not q.guest and q.brain == null).slice(0, 2)
	for q: Person in men:
		F.squad.hire(q)
		q.global_position = P.global_position + Vector3(1.5, 0.3, 0)
	await t.sec(1.0)
	var names: Array = men.map(func(q: Person) -> String: return q.pname)
	J.lock(v)
	await t.sec(4.0)
	t.ok((J.on.mates as Array).size() == 2 and F.squad.mates.is_empty(), "людей посадили тоже: %d" % (J.on.mates as Array).size())
	t.ok(J._cell.filter(func(q: Variant) -> bool: return is_instance_valid(q) and J.inside(q.global_position)).size() == 2, "сидят в той же камере")
	t.ok(J.need() == 22.0, "норма на троих: %.0f" % J.need())
	J._door(G.vec(J.on.at) + Vector3(0, 0.5, 0))
	await Y._look(t, G.vec(J.on.at) + Vector3(0, 1.2, 0), Vector3(-6, 4.0, -8).rotated(Vector3.UP, float(J.on.yaw)), "ja_men")
	J.on.out = false
	J.on.work = 0.0
	G.sky.time = floorf(G.sky.time) + 1.4
	J.on.last = G.sky.time
	J._door(G.vec(J.on.at) + Vector3(0, 0.5, 0))
	await t.sec(14.0)
	t.ok(float(J.on.work) > 0.2, "сами носят: %.2f" % float(J.on.get("work", 0.0)))
	J.on.erase("work")
	J.on.day = false
	J._door(G.vec(J.on.post) + Vector3(2, 0.3, 0))
	await t.sec(0.1)
	t.ok(J.on.out, "заметили, что снаружи")
	for i in 25:
		await t.sec(1.0)
		if not J.on.out:
			break
	t.ok(not J.on.out and J.inside(P.global_position), "поймали и вернули, сидеть %.1f сут." % float(J.on.left))
	var whole := 0
	for id: int in J.on.ids:
		whole += 1 if G.build.parts.has(id) else 0
	t.ok(whole == (J.on.ids as Array).size(), "сруб поставили заново: %d из %d" % [whole, (J.on.ids as Array).size()])
	var keep := J.save()
	t.ok(JSON.stringify(keep).length() > 50, "пишется в сохранение")
	P.set_physics_process(false)
	P.global_position = G.vec(J.on.at) + Vector3(130, 20, 0)
	await t.sec(2.0)
	P.set_physics_process(true)
	t.ok(J.on.is_empty() and v.has("wanted"), "сбежал, ищут")
	t.ok(F.exodus.foes.size() == 2 and F.exodus.bands.any(func(b: Dictionary) -> bool: return b.kind == "jail"), "люди обиделись навсегда")
	t.ok(int(v.rep) <= -45, "репутация на грани: %d" % int(v.rep))
	t.ok(G.game.sacks.size() > 0, "вещи остались мешком у поста")
	# Изгнание и дары.
	v.erase("wanted")
	v.rep = -21
	v.erase("banned")
	F.gossip._calm.clear()
	F.gossip.bad(v, "steal", 3)
	t.ok(v.has("banned"), "выгнали за воровство")
	await t.put(v.p + Vector3(8, 1.0, 8))
	await t.sec(5.0)
	for i in 20:
		if is_instance_valid(J._seek) and J._seek.brain is Jail.Usher and J._seek.brain._said:
			break
		await t.sec(1.0)
	t.ok(is_instance_valid(J._seek) and J._seek.brain is Jail.Usher and J._seek.brain._said, "встретили и не пускают")
	P.bag.gain({"id": "coin", "n": 40})
	P.acts.list.clear()
	if is_instance_valid(J._seek):
		J._seek.brain.options(P.acts, J._seek)
	t.ok(not P.acts.list.is_empty(), "можно поднести: %s" % ", ".join(P.acts.list.map(func(q: Dictionary) -> String: return q.n)))
	var r0 := int(v.rep)
	if not P.acts.list.is_empty():
		(P.acts.list[0].fn as Callable).call()
	t.ok(int(v.rep) == r0 + 4 and v.has("pass"), "приняли дар: %d -> %d" % [r0, int(v.rep)])
	# Свои сидельцы у деревни.
	await t.sec(2.0)
	v.erase("banned")
	v.rep = 0
	v.convicts = []
	Jail.convict(v)
	v.court = G.sky.time + 9.0
	await t.sec(5.0)
	var held: Array = J._held.get(v.id, [])
	t.ok(held.any(func(q: Person) -> bool: return q.brain is Jail.Convict) and held.any(func(q: Person) -> bool: return q.brain is Jail.Keeper), "сиделец в срубе, стражник снаружи: %d" % held.size())
	var pr := Transform3D(Basis(Vector3.UP, float(v.prison[1])), G.vec(v.prison[0]))
	var logs := 0
	for id in G.build.structure.near(pr.origin + Vector3(0, 2.4, 0), 3.0):
		if G.build.parts.has(id) and absf(G.build.parts[id].xf.origin.y - pr.origin.y - 2.4) < 0.05:
			logs += 1
	t.ok(logs == 13, "крыша цела: %d" % logs)
	for q: Person in held:
		print("    ", q.state, " ", pr.affine_inverse() * q.global_position)
	await Y._look(t, pr * Vector3(0, 0.7, 0), pr.basis * Vector3(0.9, 1.6, -5.2), "ja_bars")
	P.bag.gain({"id": "log", "n": 8})
	print("    выкуп: ", Jail.ransom())
	P.acts.list.clear()
	for q: Person in held:
		if q.brain is Jail.Keeper:
			q.brain.options(P.acts, q)
	t.ok(P.acts.list.size() == 1, "стражник отдаёт за материал")
	if P.acts.list.size() == 1:
		(P.acts.list[0].fn as Callable).call()
	t.ok(F.squad.mates.size() == 1 and F.squad.mates[-1].has("thief"), "сиделец в отряде")
	await t.put(v.p + Vector3(5, 1.0, 5))
	await t.sec(20.0)
	var th := F.squad.person(F.squad.mates[-1])
	t.ok(th != null and G.flat(th.global_position).distance_to(G.flat(v.p)) > 40.0, "ждёт на околице: %.0f м" % (G.flat(th.global_position).distance_to(G.flat(v.p)) if th else 0.0))
