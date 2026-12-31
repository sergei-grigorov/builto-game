extends RefCounted
## Острог: взяли под стражу, вещи отобрали, стена, подкоп, работа, побег, свобода. Узника нигде не переносят: до камеры, на работу
## и обратно он в прогоне идёт ногами, через дверь.

var T: Node
var J: Jail


## Поставить игрока, где нужно проверке. Сам острог так не делает.
func _stand(p: Vector3) -> void:
	G.player.velocity = Vector3.ZERO
	G.player.global_position = p
	G.player.reset_physics_interpolation()


## Побег сквозь стену: в задней стене нет бревна, узник снаружи. Чтобы не ждать починки, жители тут же ставят бревно на место.
func _break_out(v: Dictionary) -> void:
	var back := J._frame() * Vector3(0, 0.9, Jail.HALF)
	var best: Build.Piece = null
	for id: int in J.on.ids:
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.item == "log" and (best == null or q.xf.origin.distance_to(back) < best.xf.origin.distance_to(back)):
			best = q
	G.build.remove(best.id)
	_stand(G.vec(J.on.post) + Vector3(2, 0.3, 0))
	await T.sec(0.1)
	J.ward.survey(v)
	G.folk.outcry.heal(v, 9.0)


## Для снимка игрока выносили из запертой камеры и вернули: стража зовёт к столбу, видит его внутри и запирает снова.
func _settle() -> void:
	J.on.out = false
	J.on.erase("nab")
	_stand(J._bay())
	G.player.set_physics_process(true)
	T.ok(await T.till(func() -> bool: return not J.on.has("go") and not J.on.has("yard") and J.gate.is_empty(), 70.0), "после снимка снова заперт")


## Дойти ногами: стик вперёд, лицом к точке; упёрся - обойти сбоку. Возвращает, дошёл ли.
func _walk(to: Vector3, near := 0.7, limit := 60.0) -> bool:
	var P := G.player
	P.set_physics_process(true)
	var last := P.global_position
	var bend := 0.0
	var side := 1.0
	var t := 0.0
	var tick := 0.0
	var way := []
	var tries := 0
	while t < limit:
		var d := (to - P.global_position) * Vector3(1, 0, 1)
		if d.length() < near:
			break
		# Дома на дороге обходит, как обошёл бы человек.
		if way.is_empty() or fmod(t, 2.0) < 0.1:
			var v := G.folk.at(P.global_position, 160.0)
			var all := Detour.near(P.global_position, to) + (Route.yards(v, P.global_position) if not v.is_empty() else [])
			if not v.is_empty():
				all.append_array(Detour.folk(v, all, P.global_position, to))
			var from := P.global_position
			if J and not J.on.is_empty():
				# Острог в списке домов бывает не сразу: и снаружи его обходят, а не идут в стену. Внутрь - через дверь, это не сюда.
				var cell := Route.slab(J._frame(), Jail.HALF + 0.2, Jail.HALF + 0.2)
				if Route.gap(cell, from) >= 0.0 and Route.gap(cell, to) >= 0.0:
					all.append(cell)
			way = []
			for r: Array in all:
				# Под навесом или внутри стройки: сперва выходит в проход, а не ломится сквозь стенку.
				if Route.gap(r, from) < -0.02 and Route.gap(r, to) >= -0.02 and not Route.clear(from, to):
					var e := Route.entry(r, from, to)
					if not e.is_empty() and e[1]:
						way = [e[0]]
						from = e[0]
						break
			way.append_array(Array(Route.around(from, to, all)))
		while way.size() > 1 and G.flat(P.global_position - (way[0] as Vector3)).length() < 0.6:
			way.pop_front()
		d = ((way[0] as Vector3) - P.global_position) * Vector3(1, 0, 1)
		P.energy = 100.0
		P.yaw = atan2(-d.x, -d.z) + (side * 1.2 if bend > 0.0 else 0.0)
		P.stick = Vector2(0, -1)
		await T.sec(0.1)
		t += 0.1
		bend -= 0.1
		tick += 0.1
		if tick > 1.0:
			tick = 0.0
			if G.flat(P.global_position - last).length() < 0.5 and bend <= 0.0:
				# Упёрся: в сторону, а если и там тупик - в другую и дальше.
				tries += 1
				bend = 0.8 + 0.6 * tries
				side = -side
				if tries == 3:
					var e := P.global_position + Vector3(0, 0.7, 0)
					var by := []
					for id in G.build.structure.near(e, 2.2):
						var p: Build.Piece = G.build.parts.get(id)
						if p:
							by.append("%s %s жителей %d" % [p.item, p.xf.origin.snappedf(0.1), p.folk])
					print("    упёрся: стоит %s, рядом %s, постройки %s" % [P.global_position.snappedf(0.1), by.slice(0, 6), G.folk.at(P.global_position, 160.0).get("done", [])])
			last = P.global_position
	P.stick = Vector2.ZERO
	if t >= limit and G.flat(P.global_position - to).length() >= near + 0.3:
		var own := Transform3D() if J == null or J.on.is_empty() else J._frame().affine_inverse()
		var e := P.global_position + Vector3(0, 0.7, 0)
		var hit := G.ray(e, e + ((way[0] as Vector3) - P.global_position).normalized() * 1.5, G.SOLID) if not way.is_empty() else {}
		print("    не дошёл: в осях сруба %s -> %s, стоит %s, цель %s, дорога %s, упёрся в %s, рука на месте %s, экран %s" % [(own * P.global_position).snappedf(0.1), (own * to).snappedf(0.1), P.global_position.snappedf(0.1), to.snappedf(0.1), way.slice(0, 4), T.tell(hit.get("collider")), P.is_physics_processing(), G.hud.name_open])
	return G.flat(P.global_position - to).length() < near + 0.3


## В камеру через дверь и подождать, пока запрут.
func _enter() -> bool:
	var f := J._frame()
	var ok := await _walk(f * (Jail.OUT + Vector3(0, 0, -0.8)), 0.6, 90.0)
	if not ok:
		_why("не дошёл до двери")
		ok = await _walk(f * (Jail.OUT + Vector3(0, 0, -0.8)), 0.6, 60.0)
	# Дверь отпирает стражник.
	for i in 75:
		if J.on.get("open", false) or J.on.get("go", "") != "in":
			break
		await T.sec(1.0)
	ok = await _walk(f * (Jail.OUT + Vector3(0, 0, -0.8)), 0.4, 15.0) and ok
	var inside := await _walk(f * Vector3(0, 0, -0.4), 0.5, 15.0)
	for i in 2:
		if inside or J.on.get("go", "") != "in":
			break
		_why("не вошёл")  # дверь закрыта или в проёме кто-то стоит: отходит и заходит снова, как сделал бы игрок
		await _walk(f * (Jail.OUT + Vector3(0, 0, -0.8)), 0.5, 15.0)
		inside = await _walk(f * Vector3(0, 0, -0.4), 0.5, 15.0)
	ok = inside and ok
	for i in 50:
		if not J.on.has("go"):
			break
		await T.sec(1.0)
	return ok and not J.on.has("yard")


## Нашли в камере лишнее - ждёт у столба, пока вынесут, и заходит снова. Пока шёл, могли велеть и другое: слушается, как игрок.
func _tidy() -> bool:
	for k in 5:
		if J.on.get("go", "") == "in":
			await _enter()
		elif J.on.get("go", "") == "yard" or J.on.has("yard"):
			await _walk(J._frame() * Jail.YARD, 1.2, 25.0)
			for i in 90:
				if J.on.get("go", "") == "in":
					break
				await T.sec(1.0)
		else:
			break
	return not J.on.has("go") and not J.on.has("yard")


## Дождаться, пока стражник откроет дверь.
func _called() -> bool:
	for i in 100:  # сперва дают поесть
		await T.sec(1.0)
		if J.on.get("go", "") == "out" and J.on.get("open", false):
			return true
	return false


## Пока его отпускают: как близко стражник и что у него в руках.
func _watch_hand(give: Dictionary) -> void:
	while give.run and is_instance_valid(G.player):
		if not J.on.is_empty() and is_instance_valid(J.guard):
			give.n = int(give.get("n", 0)) + 1
			give.near = J.guard.global_position.distance_to(G.player.global_position)
			give.h = int(give.get("h", 0)) + int(J.on.has("hand"))
			give.load = give.load or J.on.has("hand") and J.guard._load.visible
			if J.on.has("hand") and not J.guard._load.visible:
				give.bare = "дело %s, вещей %d, снаружи %s" % [J.ward.chore.get("kind", "-"), (J.on.things as Array).size(), J.on.out]
			give.early = give.early or G.player.bag.count("coin") > 0
		await T.get_tree().physics_frame


## Чем занят острог: печатают, когда шаг не удался.
func _why(what: String) -> void:
	var g := J.guard
	var f := J._frame().affine_inverse()
	var near := []
	for q: Person in G.folk.people:
		if is_instance_valid(q) and (f * q.global_position).length() < 6.0:
			near.append("%s %s %s %s" % [q.pname, q.brain.get_script().get_global_name() if q.brain and q.brain.get_script().get_global_name() != "" else str(q.brain), q.state, (f * q.global_position).snapped(Vector3.ONE * 0.1)])
	var on := {}
	for k: String in ["go", "why", "open", "day", "out", "nab", "yard", "hold", "due", "bare", "fed", "from", "scan", "axe", "tied", "work", "look"]:
		if J.on.has(k):
			on[k] = J.on[k]
	print("    %s: час %.1f, %s, дело старосты %s, пауза %.1f, створка %s, изба «%s», игрок %s, стражник %s, рядом %s" % [what, G.sky.hour(), on, G.folk.villages[J.on.v].has("case") if J.on.has("v") else "-", J._pause, [J.gate.get("k"), J.gate.get("want"), J.gate.get("jam")], J.ward.state(true) if J.on.has("v") else "-", (f * G.player.global_position).snapped(Vector3.ONE * 0.1), [g.state, (f * g.global_position).snapped(Vector3.ONE * 0.1), g._way.size()] if is_instance_valid(g) else null, near])


func _leave() -> bool:
	var f := J._frame()
	await _walk(f * Jail.IN, 0.35, 12.0)
	return await _walk(f * (Jail.OUT + Vector3(0, 0, -1.2)), 0.6, 20.0)


func run(t: Node, seed_v: int) -> void:
	T = t
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.40
	var P := G.player
	var F := G.folk
	J = F.jail
	F.trial.off = true  # здесь только острог: суд у старосты проверяет run_trial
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
	var trail := PackedStringArray()
	for i in 40:
		await t.sec(1.0)
		if not J.on.is_empty():
			break
		if i % 4 == 3:
			var s: Variant = J._seek
			if is_instance_valid(s):
				var w := s as Person
				var c: Variant = w.brain.get("chase") if w.brain else null
				trail.append("%d с: %s, до игрока %.1f, скорость %.1f, %s, %s, в двери %d, поворотов %d, сперва к %s, погоня %s" % [i + 1, w.global_position.snappedf(0.1), w.global_position.distance_to(P.global_position), w._gait, w.state, w.brain.get_script().get_global_name() if w.brain and w.brain.get_script().get_global_name() != "" else str(w.brain), w._way.size(), w._path.size(), "-" if w.inbound == Vector3.INF else str(w.inbound.snappedf(0.1)), [c.stage, snappedf(c.lost, 0.1), c.gone, c.trip != null] if c else "-"])
			else:
				trail.append("%d с: стражника нет, снова пойдут через %.3f сут., деревня живёт %s, до неё %.0f м, людей %d" % [i + 1, float(v.get("catch", 0.0)) - G.sky.time, F._live.has(v.id), G.flat(v.p).distance_to(G.flat(P.global_position)), int(v.pop)])
	t.ok(not J.on.is_empty(), "взяли под стражу")
	if J.on.is_empty():
		print("    стражник: игрок ", P.global_position.snappedf(0.1), ", ", v.name, " ", v.p, "\n      ", "\n      ".join(trail))
		return
	var here := P.global_position
	await t.sec(1.5)
	t.ok(J.on.get("go", "") == "in" and not J.inside(P.global_position) and P.global_position.distance_to(here) < 3.0, "никуда не перенесли, идти самому: %.0f м" % G.flat(P.global_position - J.goal()).length())
	t.ok(P.bag.count("coin") == 0 and (J.on.things as Array).size() > 0, "вещи отобрали на месте: %d" % (J.on.things as Array).size())
	t.ok(is_instance_valid(J.goad._mark) and (J.goad._mark.get_node("far") as Label3D).text != "", "метка места: %s" % (J.goad._mark.get_node("far") as Label3D).text)
	# Упёрся: окрик, ещё окрик, удар.
	P.health = 100.0
	for i in 70:
		await t.sec(1.0)
		if J.goad.blows > 0:
			break
	t.ok(J.goad.blows > 0 and P.health < 99.0 and P.health > 50.0, "не пошёл - получил: здоровье %d" % int(P.health))
	t.ok(J.on.get("go", "") in ["in", "yard"] and not J.inside(P.global_position), "и всё ещё идти самому")
	# Записали посреди дороги.
	var mid: Dictionary = bytes_to_var(var_to_bytes(J.save()))
	F.people.erase(J.guard)
	J.guard.queue_free()
	Rim.reset()  # мир только что открыли: стража уже на месте, а не идёт из дома
	J.restore(mid)
	await t.sec(2.0)
	t.ok(J.on.get("go", "") in ["in", "yard"] and is_instance_valid(J.guard) and J.guard.global_position.distance_to(P.global_position) < 70.0, "после загрузки конвой идёт дальше")
	await Y._look(t, P.global_position + Vector3(0, 1.0, 0), Vector3(3.5, 2.6, 4.5), "ja_walk")
	var blows := J.goad.blows
	t.ok(await _enter() and await _tidy(), "дошёл сам")
	t.ok(J.goad.blows == blows, "идущего не бьют")
	t.ok(J.inside(P.global_position) and P.global_position.y > G.vec(J.on.at).y - 0.6 and not J.on.has("go"), "сидит внутри: %s" % str(P.global_position - G.vec(J.on.at)))
	await t.sec(2.0)
	t.ok(J.gate.is_empty() and (J.on.ids as Array).any(func(id: int) -> bool: return G.build.parts.has(id) and G.build.parts[id].data.has("gate")), "дверь заперли")
	var up := 0
	for id: int in J.on.ids:
		if G.build.parts.has(id):
			up += 1
	t.ok(up == (J.on.ids as Array).size(), "сруб стоит: %d из %d" % [up, (J.on.ids as Array).size()])
	t.ok(is_instance_valid(J.guard), "стражник на посту")
	print("    яма до копки: ", J.hole())
	await Y._look(t, G.vec(J.on.at) + Vector3(0, 1.2, 0), Vector3(-6, 4.0, -8).rotated(Vector3.UP, float(J.on.yaw)), "ja_hut")
	await _settle()
	await t.sec(1.0)
	t.ok(not J.on.get("day", false) and not J.on.has("go"), "в первый день ещё не работают")
	# Лёг сразу, как стемнело: к ужину разбудили.
	G.sky.time = floorf(G.sky.time) + 0.80
	J.on.last = G.sky.time
	P.fresh = 40.0
	P.food = 45.0
	P.thirst = 40.0
	G.game.sleep(null)
	await t.sec(3.0)
	t.ok(G.sky.hour() > 20.0 and G.sky.hour() < 20.6, "разбудили к ужину: %.1f ч" % G.sky.hour())
	for i in 240:
		await t.sec(1.0)
		if J.on.has("bowl"):
			break
	if not J.on.has("bowl"):
		var w: Person = J.ward.meal.get("q") if is_instance_valid(J.ward.meal.get("q")) else null
		var on := J.on.duplicate()
		on.erase("ids")
		print("    без миски: игрок ", (J._frame().affine_inverse() * P.global_position).snappedf(0.1), " острог ", on, " неудач ", J.ward._fails, " несёт ", [w.pname, J.ward.meal.stage, J.ward.meal.t, (J._frame().affine_inverse() * w.global_position).snappedf(0.1), w.state, w.alarm, w.inbound] if w else [], " говорили ", Array(G.told).slice(-8))
	t.ok(J.on.has("bowl") and P.food < 50.0, "миску принесли и поставили, а сытость прежняя: %.0f" % P.food)
	await _walk(G.vec(J.on.get("bowl", {"at": J.on.at}).at), 0.9, 8.0)
	J.ward.eat()
	J.ward.drink()
	t.ok(P.thirst > 60.0 and P.food > 60.0, "поел сам: еда %.0f, вода %.0f" % [P.food, P.thirst])
	var full := P.thirst
	J.on.look = 0.0
	for i in 60:
		await t.sec(1.0)
		if not J.on.has("bowl"):
			break
	t.ok(P.thirst <= full and not J.on.has("bowl"), "второй раз не кормят, пустую посуду забрали")
	P.fresh = 40.0
	G.game.sleep(null)
	await t.sec(3.0)
	t.ok(G.sky.hour() > 6.0 and G.sky.hour() < 6.6, "разбудили к завтраку: %.1f ч" % G.sky.hour())
	G.sky.time = floorf(G.sky.time) + 0.80
	J.on.last = G.sky.time
	J.on.fed = Jail._meal_no()
	J.on.left = 1.5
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
	J.on.fed = Jail._meal_no()
	P.health = 100.0
	var dry := P.thirst
	_stand(J._bay())
	t.ok(await _called() and J.inside(P.global_position), "утром стражник распахнул решётку, из камеры не вынесли")
	if DisplayServer.get_name() != "headless":
		# Камера - это сам игрок: снаружи он «вышел на работу», поэтому после кадра его возвращают и зовут заново.
		await Y._look(t, G.vec(J.on.at) + Vector3(0, 1.0, 0), Vector3(-3.5, 2.4, -7.5).rotated(Vector3.UP, float(J.on.yaw)), "ja_open")
		P.bag.take("axe_stone", 1)
		J.on.day = false
		J._send("out")
		J._open(true)
	_stand(J._bay())
	P.set_physics_process(true)
	var hurt := J.goad.blows
	for i in 80:
		await t.sec(1.0)
		if J.goad.blows > hurt or not J.on.has("go"):
			break
	t.ok(J.goad.blows > hurt and J.inside(P.global_position) and not J.on.get("day", false), "не вышел - стражник зашёл и ударил: ударов %d, в камере %s, велено %s, дверь %s" % [J.goad.blows - hurt, J.inside(P.global_position), J.on.get("go", "-"), J.on.get("open", false)])
	P.health = 100.0
	t.ok(await _leave(), "вышел на работу сам")
	await t.sec(1.0)
	t.ok(J.on.get("day", false) and not J.inside(P.global_position), "работает снаружи")
	t.ok(P.bag.count("axe_stone") == 1 and P.bag.count("bread") == 0 and P.thirst <= dry, "дали топор, а есть и пить нет")
	await t.sec(8.0)
	t.ok(J.guard.global_position.distance_to(P.global_position) < 20.0 and not J.inside(J.guard.global_position), "стражник рядом: %.0f м" % J.guard.global_position.distance_to(P.global_position))
	await _walk(J._frame() * (Jail.OUT + Vector3(2.0, 0, -9.0)), 1.0, 15.0)
	G.sky.time = floorf(G.sky.time) + 0.85
	await t.sec(2.0)
	t.ok(J.on.get("go", "") in ["in", "yard"] and not J.inside(P.global_position) and P.bag.count("axe_stone") == 1, "вечером зовут в камеру, но не переносят")
	t.ok(await _enter() and J.inside(P.global_position) and P.bag.count("axe_stone") == 0, "вернулся сам, топор сдал у двери")
	t.ok(J.on.get("half", false), "нормы нет: ужин вполовину")
	G.sky.time = floorf(G.sky.time) + 1.35
	J.on.last = G.sky.time
	await _called()
	await _leave()
	await t.sec(1.0)
	var one := J.need()  # в городке строже: норма там больше
	J.on.work = one - 0.5
	v.erase("robbed")  # то бревно, что он выбил раньше, в норму бы не пошло
	P.bag.gain({"id": "plank", "n": 4})
	t.ok(not J._haul().is_empty(), "есть что сдать")
	J.deliver()
	await t.sec(1.0)
	t.ok(J.on.get("go", "") == "free" and P.bag.count("coin") == 0 and P.bag.count("axe_stone") == 0, "отработал: топор сдан, вещи ждут у поста")
	# Стражник может встретить ещё по дороге к посту, поэтому смотрят с первого шага.
	var give := {"near": 99.0, "load": false, "early": false, "run": true}
	_watch_hand(give)
	await _walk(G.vec(J.on.post), 1.8, 30.0)
	for i in 220:
		if J.on.is_empty():
			break
		await t.sec(0.1)
	give.run = false
	t.ok(give.load and not give.early, "мешок поднял стражник, сами вещи в рюкзак не прыгнули%s" % ("" if give.load else ": " + str(give.get("bare", "-"))))
	t.ok(float(give.near) < 2.2, "отдал из рук в руки: %.1f м, кадров под присмотром %d, из них с мешком %d, говорили %s" % [float(give.near), int(give.get("n", 0)), int(give.get("h", 0)), Array(G.told).slice(-3)])
	t.ok(J.on.is_empty() and P.bag.count("coin") == coins, "отпустили с вещами, монет %d" % P.bag.count("coin"))
	t.ok(int(v.rep) == -15 and not v.has("wanted"), "простили в меру: %d" % int(v.rep))
	# Побег с людьми: поймали и вернули, потом ушёл далеко.
	var men := F.people.filter(func(q: Person) -> bool: return is_instance_valid(q) and q.village == v and not q.kid and not q.guest and q.brain == null).slice(0, 2)
	for q: Person in men:
		F.squad.hire(q)
		q.global_position = P.global_position + Vector3(1.5, 0.3, 0)
	await t.sec(1.0)
	var names: Array = men.map(func(q: Person) -> String: return q.pname)
	var at0: Array = men.map(func(q: Person) -> Vector3: return q.global_position)
	F.outcry.heal(v, 9.0)  # выбитое раньше бревно жители давно вставили
	# И обрубок из камеры вынесли: иначе узника держали бы на дворе, пока не вынесут, это проверяет run_rogue a.
	for n: Node in G.loose.get_children():
		if n is LooseItem and Jail.by(v, (n as LooseItem).global_position, 1.5):
			n.queue_free()
	J.lock(v)
	await t.sec(1.0)
	t.ok(J._cell.size() == 2 and is_same(J._cell[0], men[0]) and (men[0] as Person).global_position.distance_to(at0[0]) < 4.0, "люди те же и на том же месте")
	t.ok(await _enter() and await _tidy(), "пришёл с ними")
	t.ok((J.on.mates as Array).size() == 2 and F.squad.mates.is_empty(), "людей посадили тоже: %d" % (J.on.mates as Array).size())
	t.ok(J._cell.filter(func(q: Variant) -> bool: return is_instance_valid(q) and J.inside(q.global_position)).size() == 2, "сидят в той же камере")
	t.ok(J.need() == one + 10.0, "норма на троих: %.0f против %.0f на одного" % [J.need(), one])
	await Y._look(t, G.vec(J.on.at) + Vector3(0, 1.2, 0), Vector3(-6, 4.0, -8).rotated(Vector3.UP, float(J.on.yaw)), "ja_men")
	await _settle()
	J.on.work = 0.0
	G.sky.time = floorf(G.sky.time) + 1.4
	J.on.last = G.sky.time
	if not await _called():
		_why("не позвали")
	if not await _leave():
		_why("не вышел")
	await t.sec(14.0)
	if float(J.on.get("work", 0.0)) <= 0.2:
		_why("не носят")
	t.ok(float(J.on.work) > 0.2, "сами носят: %.2f" % float(J.on.get("work", 0.0)))
	t.ok(J._cell.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not J.inside(q.global_position)).size() == 2, "и сами вышли")
	J.on.erase("work")
	J.on.day = false
	P.bag.take("axe_stone", 1)
	# Бежит из запертой камеры: вышедшего на работу в открытую дверь ведут к столбу, и это не побег.
	_stand(J._bay())
	J._open(false)
	t.ok(await t.till(func() -> bool: return J.gate.is_empty() and not J.on.has("go") and not J.on.has("yard"), 40.0) and J.inside(P.global_position), "перед побегом заперт: велено %s, створка %s" % [J.on.get("go", "-"), J.gate.get("k", "на месте")])
	await _break_out(v)
	t.ok(J.on.out or J.on.has("nab") or J.on.get("tied", false), "заметили, что снаружи")
	for i in 25:
		await t.sec(1.0)
		if not J.on.out:
			break
	t.ok(not J.on.out and J.on.get("go", "") in ["in", "yard"] and not J.inside(P.global_position), "поймали, назад идёт сам, сидеть %.1f сут." % float(J.on.left))
	var whole := 0
	for id: int in J.on.ids:
		whole += 1 if G.build.parts.has(id) else 0
	t.ok(whole == (J.on.ids as Array).size(), "сруб поставили заново: %d из %d" % [whole, (J.on.ids as Array).size()])
	P.health = 100.0
	# Камеру ещё прибирают - велят стоять у столба: туда и идёт, а не в запертую дверь.
	t.ok(await _tidy() and J.inside(P.global_position), "вернулся в камеру ногами: велено %s" % J.on.get("go", "-"))
	await t.till(func() -> bool: return J.gate.is_empty(), 30.0)
	await _break_out(v)
	for i in 25:
		await t.sec(1.0)
		if J.on.has("go"):
			break
	t.ok(J.on.get("go", "") in ["in", "yard"], "снова поймали")
	var keep := J.save()
	t.ok(JSON.stringify(keep).length() > 50, "пишется в сохранение")
	P.set_physics_process(false)
	P.global_position = G.vec(J.on.at) + Vector3(130, 20, 0)
	await t.sec(2.0)
	P.set_physics_process(true)
	t.ok(J.on.is_empty() and v.has("wanted"), "убежал из-под конвоя, ищут")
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
	v.queue = []  # стройки нет: раньше выгнанного тут же объявляли в розыск, и встречал его не человек с окриком, а стражник
	await t.put(t.open(v.p + Vector3(16, 1.0, 14)))  # на улице, а не внутри чужой постройки, куда он не входил
	await t.sec(5.0)
	for i in 60:
		if is_instance_valid(J._seek) and J._seek.brain is Jail.Usher and J._seek.brain._said:
			break
		await t.sec(1.0)
	t.ok(not v.has("wanted"), "выгнанного следом не ловят")
	if not (is_instance_valid(J._seek) and J._seek.brain is Jail.Usher and J._seek.brain._said):
		var u: Person = J._seek if is_instance_valid(J._seek) else null
		print("    не встретили: час %.1f, в розыске %s, старое %s, выгнан %s, слава %d, стройка %d, жителей %d, пропуск %s, игрок %s, в %.1f м от огня, шёл %s" % [G.sky.hour(), v.get("wanted"), v.get("petty"), v.get("banned"), int(v.rep), (v.queue as Array).size(), int(v.pop), v.get("pass"), P.global_position, G.flat(P.global_position - v.p).length(), [u.pname, str(u.brain), u.state, u.global_position, u.global_position.distance_to(P.global_position), u.brain.get("_t")] if u else "никто"])
		if u:
			var block := []
			for y: float in [0.6, 1.2, 1.5]:
				var h := G.ray(u.global_position + Vector3(0, y, 0), P.global_position + Vector3(0, minf(y, 1.4), 0), G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_VEHICLE)
				var e: Build.Piece = G.build.piece_at(h.collider, h.get("shape", 0)) if not h.is_empty() else null
				block.append("%.1f м: %s" % [y, "%s %s %s ж%d" % [e.item, e.xf.origin.snappedf(0.1), e.size.snappedf(0.1), e.folk] if e else "свободно" if h.is_empty() else "%s %s" % [h.collider, (h.position as Vector3).snappedf(0.1)]])
			print("      место встречи %s, сейчас нашлось бы %s, видит %s, под крышей он %s, игрок %s, дорога %s, между ними %s" % [u.brain.get("_spot"), Route.meet(P.global_position, v, u.global_position), Route.sees(u.global_position, P.global_position), Chase.roofed(u.global_position), Chase.roofed(P.global_position), u._path, block])
	t.ok(is_instance_valid(J._seek) and J._seek.brain is Jail.Usher and J._seek.brain._said, "встретили и не пускают")
	P.bag.gain({"id": "coin", "n": 40})
	P.acts.list.clear()
	if is_instance_valid(J._seek):
		J._seek.brain.options(P.acts, J._seek)
	t.ok(not P.acts.list.is_empty(), "можно поднести: %s" % ", ".join(P.acts.list.map(func(q: Dictionary) -> String: return q.n)))
	var r0 := int(v.rep)
	if not P.acts.list.is_empty():
		(P.acts.list[0].fn as Callable).call()
	t.ok(int(v.rep) > r0 and int(v.rep) < r0 + 4 and v.has("pass"), "приняли дар: %d -> %d" % [r0, int(v.rep)])
	# Свои сидельцы у деревни.
	await t.sec(2.0)
	v.erase("banned")
	v.rep = 0
	v.convicts = []
	for i in 30:
		if not Jail.convict(v).is_empty():  # занятого на глазах не уводят
			break
		await t.sec(1.0)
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
	await t.till(func() -> bool: return F.squad.mates.size() == 1, 25.0)
	t.ok(F.squad.mates.size() == 1 and F.squad.mates[-1].has("thief"), "сиделец вышел в дверь и пошёл в отряд")
	await t.put(v.p + Vector3(5, 1.0, 5))
	# Идёт он оттуда, где его выкупили: из сруба или с дороги к нему, а то и через всю деревню.
	await t.till(func() -> bool:
		var o := F.squad.person(F.squad.mates[-1])
		return o != null and G.flat(o.global_position).distance_to(G.flat(v.p)) > 41.0, 75.0)
	var th := F.squad.person(F.squad.mates[-1])
	t.ok(th != null and G.flat(th.global_position).distance_to(G.flat(v.p)) > 40.0, "ждёт на околице: %.0f м" % (G.flat(th.global_position).distance_to(G.flat(v.p)) if th else 0.0))
	# Острог у деревни есть, старая кража не забыта: ищут, пока имя не отмыто; отсиженное не вспоминают.
	F.squad.mates.clear()
	v.erase("wanted")
	v.erase("banned")
	v.queue = []
	G.sky.time = floorf(G.sky.time) + 1.4
	F.gossip.acts.clear()
	F.gossip._note(v, "steal", 6, true)
	v.rep = 3
	J._recall(v)
	t.ok(not v.has("wanted"), "с добрым именем за старое не ищут")
	v.rep = -9
	J._recall(v)
	t.ok(v.has("wanted") and v.get("petty", false), "имя упало - вспомнили и ищут")
	v.rep = 2
	J._recall(v)
	t.ok(v.has("wanted"), "едва выше нуля - ещё ищут")
	v.rep = Jail.CLEAN
	J._recall(v)
	t.ok(not v.has("wanted"), "отмылся - забыли")
	v.rep = -9
	v.clean = G.sky.time
	J._recall(v)
	t.ok(not v.has("wanted"), "за отсиженное второй раз не берут")
	v.erase("clean")
	F.gossip.acts[0].t = G.sky.time - 40.0
	J._recall(v)
	t.ok(v.has("wanted"), "за что не ответил, помнят и через сорок суток")
	v.erase("wanted")
	v.erase("petty")
	F.gossip.acts[0].open = false
	J._recall(v)
	t.ok(not v.has("wanted"), "через сорок суток не помнят")
	# Подорвать доверие легко, вернуть трудно.
	F.gossip.acts[0].t = G.sky.time - 0.1
	v.rep = -10
	v.thank = 0.0
	v.erase("wash")
	for i in 3:
		F.thanks(v, 30.0)
	t.ok(int(v.rep) > -10 and int(v.rep) <= -3, "за сутки отмылся немного: %d" % int(v.rep))
	F.gossip.acts.clear()
	v.rep = 60
	F.gossip._calm.clear()
	F.gossip.bad(v, "steal", 6)
	t.ok(int(v.rep) <= 45, "одна кража стоит доброго имени: %d" % int(v.rep))
	F.gossip._calm.clear()
	var was: int = v.rep
	F.gossip.bad(v, "hit", 10)
	t.ok(was - int(v.rep) >= 13, "за повтор спросили строже: %d -> %d" % [was, int(v.rep)])
