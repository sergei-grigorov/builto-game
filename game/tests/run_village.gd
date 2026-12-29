extends RefCounted
## Деревня: появляется, жители живут, торгуют, просят, учатся, строят.


func run(t: Node, seed_v: int) -> void:
	var a := OS.get_cmdline_user_args()
	await t.begin(seed_v)
	var P := G.player
	var want: String = a[3] if a.size() > 3 else ""
	var v := {}
	for q in G.folk.around(P.global_position, 14):
		if (want == "" or q.style == want) and (q.get("born", false) or Ages.size_now(q) < Ages.limit(q)):  # готовому хутору строить нечего
			v = q
			break
	t.ok(not v.is_empty(), "деревня найдена")
	if v.is_empty():
		return
	print("    ", v.name, " ", v.style, " до неё ", int(v.p.distance_to(P.global_position)))
	var c: Vector3 = v.p
	await t.put(t.ground(c.x - 90, c.z) + Vector3(0, 1, 0))
	await t.sec(9.0)
	print("    построено издали: ", v.done, " деталей ", G.build.parts.size())
	await t.put(t.ground(c.x - 16, c.z - 10) + Vector3(0, 1, 0))
	await t.sec(5.0)
	await t.aim(c + Vector3(0, 1.0, 0))
	await t.shot("f_%s" % v.style)
	t.stats()
	t.ok(G.folk.people.size() >= 3, "жителей на месте: %d" % G.folk.people.size())
	# Дорога лежит и в карте дёрна: иначе на земле её не видно, сплошная трава.
	var trod := 0
	var hid := 0
	for i in 900:
		var x := c.x - 15.0 + (i % 30)
		var z := c.z - 15.0 + (i / 30)
		if G.world.road(x, z) > 0.95:
			trod += 1
			hid += int(G.flora._lawn._pic.get_pixel(int(fposmod(x, 128.0) * 4.0), int(fposmod(z, 128.0) * 4.0)).r > 0.5)
	t.ok(trod > 20 and hid * 20 < trod, "дороги видны: под травой %d из %d" % [hid, trod])
	# Дома вокруг раскрываются на детали по частям: пока верх стоит, а низа ещё нет, считать рано.
	# И наоборот: свёрнутые в модель убирают по деталям, низ бывает раньше верха.
	var towns: Dictionary = G.folk.quarter.towns
	t.ok(await t.till(func() -> bool: return towns.values().all(func(q: Quarter.Town) -> bool: return q.drop.is_empty() and q.real.values().all(func(r: Variant) -> bool: return r.done)), 60.0), "дома вокруг раскрыты и лишнее убрано: %s" % [towns.values().map(func(q: Quarter.Town) -> String: return "%d/%d" % [q.real.size(), q.drop.size()])])
	var ids := PackedInt32Array(G.build.parts.keys())
	var r: Dictionary = G.build.structure.solve(ids)
	var bad := {}
	for i: int in r.fall:
		var o: Vector3 = G.build.parts[i].xf.origin
		var by := ["-", 1e9]
		for k in mini(v.done.size(), v.plots.size()):
			if G.flat(G.vec(v.plots[k]) - o).length() < float(by[1]):
				by = ["%s №%d" % [v.done[k], k], G.flat(G.vec(v.plots[k]) - o).length()]
		for l: Array in v.get("lots", []):
			if Vector2(l[0], l[2]).distance_to(G.flat(o)) < float(by[1]):
				by = ["участок %s ступень %s" % [l[4], l[6]], Vector2(l[0], l[2]).distance_to(G.flat(o))]
		print("      без опоры: %s %s, %s, в %.1f м от середины, над землёй %.1f, данные %s" % [G.build.parts[i].item, G.build.parts[i].size.snappedf(0.01), by[0], by[1], o.y - G.world.top(o.x, o.z), G.build.parts[i].data.keys()])
		bad[G.build.parts[i].item] = int(bad.get(G.build.parts[i].item, 0)) + 1
	for i: int in r.crack:
		bad["x" + G.build.parts[i].item] = [G.build.parts[i].size, G.build.parts[i].xf.origin.y - v.p.y]
	t.ok(r.fall.size() + r.crack.size() < 4, "постройки стоят: упало бы %d, треснуло %d из %d %s" % [r.fall.size(), r.crack.size(), ids.size(), bad])
	await t.sec(4.0)
	if G.folk.people.is_empty():
		return
	var p: Person = G.folk.people[0]
	await t.put(p.global_position + Vector3(0, 0.3, 2.2))
	await t.aim(p.global_position + Vector3(0, 1.3, 0))
	print("    ", t.names())
	await t.shot("f_man")
	t.give("coin", 200)
	t.give("glass", 3)
	t.hold("glass")
	await t.aim(p.global_position + Vector3(0, 1.3, 0))
	G.hud.open("talk", p)
	await t.sec(0.6)
	(G.hud.screen as TalkScreen)._trade()
	await t.sec(0.4)
	await t.shot("f_talk")
	var q := G.folk.quest_of(v)
	t.give(q.id, q.n)
	var coins := P.bag.count("coin")
	t.ok(G.folk.do_quest(v) and P.bag.count("coin") > coins, "просьба выполнена: %s ×%d за %d" % [q.id, q.n, q.pay])
	G.folk.teach(v, "glass")
	G.hud.close()
	# Рост: ждём следующую постройку.
	var n0: int = v.done.size()
	var lots0: Array = (v.get("lots", []) as Array).duplicate(true)
	var most := 0  # сколько деталей было в чертеже начатой стройки
	var laid := 0
	var first := -1
	var seen := 0
	var from_ms := Time.get_ticks_msec()
	v.work = 3.0
	G.sky.time = floorf(G.sky.time) + 0.312  # полвосьмого утра: в полдень артель на час уходит обедать, и темп был бы не её
	var walk: GDScript = load("res://tests/run_walk.gd")
	var book := {}
	var piles := PackedStringArray()
	var days := {}  # строитель -> что делал, пока деталей не прибавлялось: только перемены
	var spots := {}  # житель -> [где, с какой секунды]: идёт, а не сходит с места
	var stuck := {}
	var still := 0  # сколько секунд не прибавляется
	var before := -1
	for i in 140:  # до леса и обратно бывает далеко, а в дождь не работают
		for k in 8:
			await t.sec(0.25)
			walk.tally(book, v, 0.25)
		still = still + 2 if laid == before else 0
		before = laid
		for o: Variant in G.folk.people:
			if not is_instance_valid(o) or not is_same((o as Person).village, v):
				continue
			var q_ := o as Person
			# Прячутся от зверя - стоят с ношей, пока он рядом: это не топтание, и время тревоги не в счёт.
			if q_.brain != null or not q_.alarm.is_empty() or q_._on or q_._steps.is_empty() or not q_._steps[0].get("do", "") in ["lift", "drop", "build"]:
				spots.erase(q_)
			elif not spots.has(q_) or G.flat(q_.global_position - (spots[q_][0] as Vector3)).length() > 3.0:
				spots[q_] = [q_.global_position, i * 2]
			elif i * 2 - int(spots[q_][1]) >= 40:
				stuck["%s №%d" % [q_.role, q_.index]] = "%s у %s, цель %s, у двери %d, в обход %d" % [walk.busy(q_, v), q_.global_position.snappedf(0.1), q_._steps[0].go, q_._way.size(), q_._bank.size()]
		if i % 2 == 0 and still >= 4 and v.get("crew"):
			for o: Variant in G.folk.people:
				if is_instance_valid(o) and is_same((o as Person).village, v) and not (o as Person).kid and (v.crew as Crew).lays(o):
					var w: Array = days.get_or_add("%s №%d" % [o.role, o.index], [])
					var now: String = walk.busy(o, v)
					if w.is_empty() or not str(w[-1]).contains(": %s, до" % now):
						w.append("%d с: %s, до стройки %.0f, куча %.0f" % [i * 2, now, G.flat(o.global_position - (v.get("site", v.fire) as Vector3)).length(), (v.crew as Crew).pile])
		if i % 10 == 0 and v.get("crew"):
			piles.append("%.0f/%d" % [(v.crew as Crew).pile, most - (v.queue as Array).size()])
		G.sky.rain = 0.0
		var left := (v.queue as Array).size()
		most = maxi(most, left)
		if most == 0 and i % 5 == 4:
			v.work = 3.0  # начали с огорода, там класть нечего: берутся за следующее
		laid = maxi(laid, most - left)
		seen = i
		if laid > 0 and first < 0:
			first = i
		if first >= 0 and i > maxi(40, first + 30):
			break  # первая деталь - ещё не скорость: смотрим минуту после неё
	t.ok(v.done.size() > n0 or v.has("lot") or (v.get("lots", []) as Array).any(func(l: Array) -> bool: return int(l[6]) == 1 and not (l as Array) in lots0), "начали строить: %s" % ("двор на улице" if v.has("lot") else str(v.done[-1])))
	if most == 0:
		var town: Variant = G.folk.quarter.towns.get(v.id)
		print("    не начали: под снос дом %s, следующий двор %s, стадия «%s», ломают %s, семья без дома %d, можно с %.2f, сейчас %.2f, работы %.2f, место есть %s; дворов %d, целых %d из %d, раскрыто %s, размечают %s" % [v.get("cast", "-"), v.get("next_lot", "-"), v.get("stage", ""), v.has("tear"), G.folk._lost(v), float(v.get("lot_at", 0.0)), G.sky.time, float(v.work), Ages.room(v), (v.get("lots", []) as Array).size(), Ruins.alive(v), Quarter.want(v), town.real.keys().map(func(i: int) -> String: return "%d%s" % [i, "" if town.real[i].done else " раскладывают"]) if town else "-", town.busy if town else "-"])
	t.ok(laid > 0, "кладут по детали: %d из %d" % [laid, most])
	# Время здесь игровое: на машине без видеочипа кадров мало, и по часам на стене проверка идёт втрое дольше.
	var pace := (laid - 1) / maxf(0.1, (seen - first) * 2.0 / 60.0) if first >= 0 else 0.0
	t.ok(pace > 3.0, "стройка не стоит: первая деталь через %d с игры, дальше %.1f в минуту игры; по часам на стене %.0f с" % [first * 2 + 2, pace, (Time.get_ticks_msec() - from_ms) * 0.001])
	print("    кончили в %.1f ч; строители, пока было что класть, а деталей не прибавлялось:" % G.sky.hour())
	for k: String in days:
		print("      ", k, ": ", " | ".join(days[k]))
	t.ok(stuck.is_empty(), "с ношей никто не топчется на месте по сорок секунд: %s" % [stuck])
	print("    материал/уложено раз в 20 с: ", " ".join(piles))
	walk.told(book, v)
	if v.has("site"):
		var s: Vector3 = v.site
		await t.put(t.ground(s.x + 9, s.z + 5) + Vector3(0, 0.5, 0))
		await t.aim(s + Vector3(0, 1, 0))
		await t.sec(6.0)
		await t.shot("f_build")
	G.sky.time = floorf(G.sky.time) + 0.86
	await t.sec(16.0)
	await t.put(t.ground(v.fire.x + 5, v.fire.z + 4) + Vector3(0, 0.5, 0))
	await t.aim(v.fire + Vector3(0, 0.8, 0))
	await t.sec(1.0)
	await t.shot("f_night")
	t.stats()
