extends RefCounted
## Пушки на судно и с судна: строп, рея с блоком, грузовой люк, канаты с палубы. Буквы: i - на среднюю палубу через люк и запись
## посередине, o - снять, t - на открытую палубу, n - отказы: нет реи, узкий люк, мало рук, некуда положить, g - любой груз,
## h - большой люк готовых судов и прорубленный игроком в прежнем судне пропускает пушку до трюма, b - привезли пушку на бриг без портов: команда опускает её в трюм,
## r - привезли к борту: чужие стропят на причале, на борту только свои, лишняя пушка в трюм, оттуда к новому люку.

var v: Vehicle
var quay: StaticBody3D
var plan := "galleon"
const HATCH := 1.7  # где вдоль судна прорезан люк


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.1
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "niotgr"
	if only.contains("h"):
		await _shafts(t)
	if only == "h":
		return
	if only.contains("b"):
		plan = "brig"
	await _harbor(t)
	for k in only:
		match k:
			"n": await _refuse(t)
			"i": await _install(t)
			"o": await _remove(t)
			"t": await _open(t)
			"g": await _any(t)
			"r": await _receive(t)
			"b": await _brig(t)


## Судно у причала: в палубах над пушечной прорезан люк, на рее блок, на борту шестеро своих, пушки лежат на причале.
func _harbor(t: Node) -> void:
	var P := G.player
	var s: Vector3 = (load("res://tests/run_yard.gd").new() as RefCounted)._sea()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 9, 24)
	await t.sec(4.0)
	v = Shipwright.spawn(plan, Transform3D(Basis.IDENTITY, s + Vector3(0, -1.6, 0)))
	v.moored = true
	# Блок и гак у игрока: он рядом с судном, у причала. Ближе 22 м люди ходят как живые, а дальше - без столкновений, сквозь борт.
	P.global_position = s + Vector3(13.0, 7.0, 10.0)
	await t.sec(5.0)
	quay = StaticBody3D.new()
	quay.collision_layer = G.LAYER_BUILD
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(7, 1.0, 30)
	cs.shape = b
	quay.add_child(cs)
	# Вид причала: настил из досок, а не голая плита.
	var u := Shaped.Soup.new()
	for k in int(b.size.z / 0.42):
		var z := -b.size.z * 0.5 + 0.21 + k * 0.42
		Props.bar(u, Vector3(-3.5, 0.44, z), Vector3(3.5, 0.44, z), 0.20, 0.06, Shaped.SAPWOOD, 12.0)
	for x: float in [-3.2, 0.0, 3.2]:
		Props.bar(u, Vector3(x, 0.24, -b.size.z * 0.5), Vector3(x, 0.24, b.size.z * 0.5), 0.14, 0.14, Shaped.BARK, 12.0)
	var mi := MeshInstance3D.new()
	mi.mesh = Shaped.to_mesh(u)
	mi.material_override = G.mat("solid")
	quay.add_child(mi)
	G.game.add_child(quay)
	quay.global_position = Vector3(v.global_position.x + v._wide * 0.5 + 4.1, 0.9, v.global_position.z)
	for q: Array in [["pulley", 1], ["hook", 1], ["rope", 6]]:
		t.give(q[0], q[1])
	await t.sec(0.5)


func _crew(t: Node, n: int) -> void:
	var F := G.folk
	var home: Dictionary = F.around(G.player.global_position, 4)[0]
	home.born = true
	home.pop = 20
	while F.squad.mates.size() < n:
		var i := F.squad.mates.size()
		var at := v.global_transform * Mate.on_deck(v, Vector3(0.6, 0, -2.0 + i * 0.7))
		var q := Brain.spawn(home, i, "builder", at, Brain.new())
		q.brain = null
		q.global_position = at + Vector3(0, 0.1, 0)
		F.squad.hire(q)
		F.squad.mates[-1].job = "stay"
		F.squad.mates[-1].post = G.arr(at)
	while F.squad.mates.size() > n:
		var m: Dictionary = F.squad.mates[-1]
		var q := F.squad.person(m)
		F.squad.mates.erase(m)
		if q:
			F.people.erase(q)
			q.queue_free()
	await t.sec(0.3)


## Чужие на причале у груза: грузчики, что привезли его.
func _strangers(t: Node, n: int, at: Vector3) -> Array:
	var home: Dictionary = G.folk.around(G.player.global_position, 4)[0]
	var out := []
	for i in n:
		var p := at + Vector3(1.4 * (1.0 if i % 2 else -1.0), 0.1, -1.5)
		var q := Brain.spawn(home, 40 + i, "builder", p, Brain.new())
		q.brain = null
		q.guest = false  # местный грузчик, а не заезжий гость: гостей к работе не зовут
		q.global_position = p
		out.append(q)
	await t.sec(0.3)
	return out


## Прорезать над палубой d проём. wide - поперёк, long - вдоль судна. one - только в ближнем настиле, а не во всех.
func _cut(d: int, z: float, wide: float, long: float, one := false) -> void:
	var lv := Berth.levels(v)
	var till := float(lv[d + 1].y) + 0.4 if one else 1e9
	for p: Build.Piece in v.parts.duplicate():
		if p.data.get("form", "") == "deck" and p.xf.origin.y > float(lv[d].y) + 0.4 and p.xf.origin.y < till and absf(p.xf.origin.x) < wide * 0.5 + p.size.z * 0.5 and absf(p.xf.origin.z - z) < long * 0.5 + p.size.x * 0.5:
			v._free_part(p)


## Нижняя пушечная палуба.
func _gun_deck() -> int:
	var d := 99
	for p: Build.Piece in Lading.Guns.guns(v):
		d = mini(d, Lading.Guns.level(v, p.xf.origin.y))
	return d


func _lay_guns(t: Node, n: int) -> void:
	for i in n:
		G.loose.spawn({"id": "cannon", "n": 1}, Transform3D(Basis.IDENTITY, quay.global_position + Vector3(2.0, 1.0, -6.0 + i * 2.6)), Vector3.ZERO)
	await t.sec(1.0)


func _refuse(t: Node) -> void:
	var F := G.folk
	var d := _gun_deck()
	for p: Build.Piece in Lading.Guns.guns(v):
		if Lading.Guns.level(v, p.xf.origin.y) == d and p.xf.origin.x > 0.0:
			v._free_part(p)
	await t.sec(0.5)
	var r := F.lading.order(F.squad, v, false, d, 1)
	print("    ", r[1])
	t.ok(not r[0] and str(r[1]).contains("пушки должны лежать"), "пушек нет - так и говорят")
	await _lay_guns(t, 2)
	await _crew(t, 1)
	r = F.lading.order(F.squad, v, false, d, 1)
	t.ok(not r[0] and str(r[1]).contains("рук"), "мало рук: %s" % r[1])
	await _crew(t, 6)
	r = F.lading.order(F.squad, v, false, d, 1)
	t.ok(r[0], "люк есть, пушки есть, люди есть - берутся: %s" % r[1])
	F.lading.jobs.clear()
	var gun := Lading.size({"id": "cannon"})
	var no := Lading.can(v, d, Lading.GUN, Vector3(2.4, 1.2, 3.4))
	t.ok(no.contains("узок"), "узкий люк - отказ: %s" % no)
	t.ok(Lading.can(v, d, Lading.GUN, gun) == "", "пушка проходит: %s" % Lading.can(v, d, Lading.GUN, gun))
	t.ok(Lading.can(v, d, 30.0, Vector3.ONE * 0.4) == "" and Lading.light({"id": "bread", "n": 5}), "лёгкое носят руками")
	# Без блока и без реи.
	var had := G.player.bag.count("pulley")
	G.player.bag.take("pulley", had)
	no = Lading.can(v, d, Lading.GUN, gun)
	t.ok(no.contains("блок"), "нет блока: %s" % no)
	t.give("pulley", had)
	var spars := v.rig.spars.duplicate()
	v.rig.spars.clear()
	no = Lading.can(v, d, Lading.GUN, gun)
	t.ok(no.contains("рее"), "нет реи и крана: %s" % no)
	v.rig.spars.assign(spars)
	var was := quay.global_position
	quay.global_position += Vector3(40, 0, 0)
	await t.sec(0.3)
	r = F.lading.order(F.squad, v, false, d, 1)
	t.ok(not r[0] and str(r[1]).contains("некуда"), "нет берега: %s" % r[1])
	quay.global_position = was
	await t.sec(0.3)


func _install(t: Node) -> void:
	var F := G.folk
	var d := _gun_deck()
	await _crew(t, 6)
	# Ставить есть куда и что, даже если отказы перед этим не проверяли.
	var empty := Lading.Guns.new()
	empty.v = v
	empty.deck = d
	empty.side = 1
	if empty.spots().is_empty():
		for q in _guns_at(d, 1.0):
			v._free_part(q)
		await _lay_guns(t, 2)
	var had := Lading.Guns.guns(v).size()
	var r := F.lading.order(F.squad, v, false, d, 1)
	t.ok(r[0], "приказ поставить: %s" % r[1])
	if not r[0]:
		return
	var j := F.lading.of(v)
	j.total = 1
	await t.till(func() -> bool: return j.lift != null, 6.0)
	var l := j.lift
	print("    шаги: ", l.legs.map(func(q: Dictionary) -> String: return q.n), " люк ", l.nets.size(), " рея ", l._turn)
	t.ok(G.player.bag.count("pulley") == 0 and v.rig.crane.pulleys.size() == 1, "блок с гаком подвесили на рею сами")
	t.ok(l.hands.size() == 6, "на погрузке шестеро")
	Engine.time_scale = 3.0
	var deep := 1e9
	var peak := -1e9
	var under := 0
	var where := {}
	var seen := {}
	var roped := 0
	# Предел - по шагам физики, а не по кадрам: быстрой игре на ту же погрузку нужно больше кадров, а не больше времени.
	var from_step := Engine.get_physics_frames()
	var turns := 0
	while Engine.get_physics_frames() - from_step < 60 * 90:
		turns += 1
		await t.get_tree().process_frame
		if l.over or not is_instance_valid(l.node):
			if l.over:
				break
			continue
		var p := v.global_transform.affine_inverse() * l.node.global_position
		var n: String = l.now().n
		if not seen.has(n):
			seen[n] = true
			await _frame(t, l, n)
		if n in ["up", "over"]:
			peak = maxf(peak, p.y)
			roped = maxi(roped, l._pullers())
		if l.hangs():
			for h: Lading.Hand in l.hands:
				if is_instance_valid(h.q) and h.q.global_position.y < l.node.global_position.y - 0.6 and G.flat(h.q.global_position).distance_to(G.flat(l.node.global_position)) < 0.9:
					under += 1
					where["%s %d" % [n, h.role]] = int(where.get("%s %d" % [n, h.role], 0)) + 1
		deep = minf(deep, p.y) if n == "down" else deep
		await t.sec(0.05)
	Engine.time_scale = 1.0
	print("    погрузка: шагов физики %d, проходов проверки %d (раньше предел был 900)" % [Engine.get_physics_frames() - from_step, turns])
	var y := float(Berth.levels(v)[d].y)
	t.ok(l.over and l.end == "", "довезли: %s" % l.end)
	t.ok(["strap", "up", "over", "down", "draw", "free", "roll", "lash"].all(func(q: String) -> bool: return seen.has(q)), "все шаги были: %s" % [seen.keys()])
	t.ok(peak > float(Berth.levels(v)[d + 1].y) + 0.8 and deep < y + 1.6, "прошла над палубой и сквозь люк: %.1f -> %.1f, палуба %.1f" % [peak, deep, y])
	t.ok(roped >= 3, "на канате %d" % roped)
	t.ok(under == 0, "под грузом никто не стоял: %d %s" % [under, where])
	t.ok(Lading.Guns.guns(v).size() == had + 1 and Lading.Guns.guns(v).any(func(p: Build.Piece) -> bool: return Lading.Guns.level(v, p.xf.origin.y) == d and p.xf.origin.x > 0.0), "пушка у люка: %d" % Lading.Guns.guns(v).size())
	await t.till(func() -> bool: return F.lading.of(v) == null, 40.0)
	t.ok(F.squad.mates.all(func(m: Dictionary) -> bool: return F.squad.person(m) != null and (F.squad.person(m).brain as Mate).haul == null), "люди свободны")
	# Запись посередине: пушка на стропе не теряется и не удваивается.
	r = F.lading.order(F.squad, v, false, d, 1)
	if not r[0]:
		t.ok(false, "вторая пушка: %s" % r[1])
		return
	j = F.lading.of(v)
	j.total = 1
	var loose := _count()
	Engine.time_scale = 3.0
	await t.till(func() -> bool: return j.lift != null and j.lift.now().n == "over" and j.lift.k > 0.3, 60.0)
	Engine.time_scale = 1.0
	var d2: Array = bytes_to_var(var_to_bytes(F.lading.save()))
	t.ok(d2.size() == 1 and d2[0].has("lift") and _count() == loose - 1, "записано на середине: %s" % [d2[0].get("lift", {}).get("leg", "-")])
	for h: Lading.Hand in j.lift.hands.duplicate():
		h._free()
	j.lift.node.queue_free()
	for q in j.lift._ropes:
		q.queue_free()
	F.lading.restore(d2)
	await t.sec(1.0)
	j = F.lading.of(v)
	t.ok(j != null and j.lift != null and j.lift.now().n == "over", "после загрузки продолжают с того же места")
	Engine.time_scale = 3.0
	await t.till(func() -> bool: return F.lading.of(v) == null, 60.0)
	Engine.time_scale = 1.0
	t.ok(Lading.Guns.guns(v).size() == had + 2, "и доводят до конца: пушек %d" % Lading.Guns.guns(v).size())


func _count() -> int:
	return G.loose.get_children().filter(func(c: Node) -> bool: return c is LooseItem and not c.is_queued_for_deletion() and (c as LooseItem).st.id == "cannon").size()


func _remove(t: Node) -> void:
	var F := G.folk
	var d := _gun_deck()
	await _crew(t, 6)
	var had := Lading.Guns.guns(v).size()
	var lay := _count()
	var r := F.lading.order(F.squad, v, true, d, 1)
	t.ok(r[0], "приказ снять: %s" % r[1])
	if not r[0]:
		return
	var j := F.lading.of(v)
	j.total = 1
	await t.till(func() -> bool: return j.lift != null, 6.0)
	t.ok(Lading.Guns.guns(v).size() == had - 1, "пушку откатили от борта")
	var l := j.lift
	var seen := {}
	Engine.time_scale = 3.0
	await t.till(func() -> bool:
		seen[l.now().n] = true
		return F.lading.of(v) == null, 90.0)
	Engine.time_scale = 1.0
	await t.sec(1.0)
	t.ok(l.end == "" and ["cast", "roll", "strap", "draw", "up", "over", "down", "free"].all(func(q: String) -> bool: return seen.has(q)), "сняли тем же путём: %s %s" % [seen.keys(), l.end])
	t.ok(_count() == lay + 1, "лежит на причале: %d" % _count())
	t.ok(G.loose.get_children().any(func(c: Node) -> bool: return c is LooseItem and (c as LooseItem).st.id == "cannon" and absf(c.global_position.y - quay.global_position.y - 0.5) < 1.2), "не в воде")


## Открытая палуба: люк не нужен, сразу с реи.
func _open(t: Node) -> void:
	var lv := Berth.levels(v)
	var far := -1
	for i in lv.size():
		if Lading.shaft(v, i, Vector2(0, 1.0)).size.x > 2.5 and Lading.covered(Lading.boards(v)[i], Vector2(v._wide * 0.3, 3.0)):
			far = i
	var f := Lading.hole(v, far, Lading.size({"id": "cannon"}), Vector3(v._wide * 0.25, 0, 3.0))
	print("    палуба ", far, " ", f)
	t.ok(not f.has("no") and (f.h as Vector3).distance_to(f.d) < 2.6, "на открытую палубу - прямо с реи")
	await _crew(t, 4)
	var box := {"id": "crate", "n": 1, "load": [{"id": "stone", "n": 20}]}
	var got := []
	var l := G.folk.lading.lift(v, box, {"p": quay.global_position + Vector3(-2.2, 0.5, HATCH)}, {"deck": far, "p": f.d}, func(at: Transform3D) -> void: got.append(at))
	t.ok(l != null, "ящик тоже можно: %s" % Lading.can(v, far, 200.0, Lading.size(box)))
	if l == null:
		return
	for m: Dictionary in G.folk.squad.mates:
		l.join(G.folk.squad.person(m))
	Engine.time_scale = 3.0
	await t.till(func() -> bool: return l.over, 70.0)
	Engine.time_scale = 1.0
	var p: Vector3 = v.global_transform.affine_inverse() * (got[0] as Transform3D).origin if not got.is_empty() else Vector3.INF
	t.ok(not got.is_empty() and absf(p.y - float(lv[far].y)) < 0.9, "ящик лёг на палубу: %s" % p.snappedf(0.1))
	await t.till(func() -> bool: return l.hands.is_empty(), 20.0)


## Любой груз: стропы под вид, лёгкое не поднимают, шаги для чужих людей.
func _any(t: Node) -> void:
	t.ok(Lading.style({"id": "cannon"}) == "loops" and Lading.style({"id": "crate"}) == "cross" and Lading.style({"id": "stone", "n": 40}) == "net", "строп под вид груза")
	t.ok(G.folk.lading.steps(null, v, {"id": "bread", "n": 2}, {"p": Vector3.ZERO}, {"deck": 0}).is_empty(), "лёгкое - без подъёма")
	await _crew(t, 3)
	var log_ := {"id": "log", "n": 6, "kg": 300.0}
	var top := Berth.levels(v).size() - 1
	var who: Person = null
	for q in G.folk.people:
		if who == null and is_instance_valid(q) and q.brain is Mate:
			who = q
	var st := G.folk.lading.steps(null, v, log_, {"p": quay.global_position + Vector3(-2.2, 0.5, 0)}, {"deck": top}, who)
	t.ok(st.size() == 1 and st[0].has("ride") or Lading.can(v, top, 300.0, Lading.size(log_)) != "", "шаг для человека, иначе причина: %s" % Lading.can(v, top, 300.0, Lading.size(log_)))
	for l in G.folk.lading.lifts.duplicate():
		l.fail("")
		for h: Lading.Hand in l.hands.duplicate():
			h._free()


## Кадр: сбоку и сверху, чтобы видно было люк, груз и людей.
func _frame(t: Node, l: Lading.Lift, n: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var P := G.player
	var want: float = {"strap": 0.6, "up": 0.6, "over": 0.7, "down": 0.45}.get(n, 0.5)
	while l.k < want and l.now().n == n and not l.over:
		await t.get_tree().process_frame
	Engine.time_scale = 0.01
	var at := l.node.global_position
	var o := v.global_transform.affine_inverse() * at
	var from := at + {"strap": Vector3(3.4, 1.7, 2.8), "up": Vector3(4.5, 1.6, 4.5), "over": Vector3(2.9, 1.5, 3.4), "down": Vector3(0.5, 2.3, 1.5)}.get(n, Vector3(-signf(o.x if absf(o.x) > 0.4 else 1.0) * 1.7, 0.65, 2.1)) as Vector3
	P.global_position = from - Vector3(0, P._eye, 0)
	P.reset_physics_interpolation()
	var d := at - from
	P.yaw = atan2(-d.x, -d.z)
	P.pitch = asin(d.normalized().y)
	for i in 3:
		await t.get_tree().process_frame
	await t.shot("gn_" + n)
	Engine.time_scale = 3.0


## Разрывы в пути груза: конец отрезка не там, где начало следующего. Кадры на занятой машине редкие, по ним рывка не измерить.
func _gaps(l: Lading.Lift) -> float:
	var most := 0.0
	for i in l.legs.size() - 1:
		most = maxf(most, l._at(l.legs[i].b).distance_to(l._at(l.legs[i + 1].a)))
	return most


## Ход подъёма до конца: сколько раз чужой оказался на борту, стропил ли кто из чужих, что за шаги были.
func _watch(t: Node, l: Lading.Lift, aliens: Array, most := 90.0) -> Dictionary:
	var r := {"why": [], "over": 0, "aid": 0, "legs": {}, "jump": _gaps(l), "out": 0, "low": 0.0}
	Engine.time_scale = 3.0
	var end: float = Time.get_ticks_msec() + most * 1000.0
	while not l.over and Time.get_ticks_msec() < end:
		await t.get_tree().physics_frame
		r.legs[l.now().n] = true
		for q: Variant in aliens:
			if is_instance_valid(q) and ((q as Person).global_position.y > G.water.level(v.global_position) - 0.3 or v.keeps_dry((q as Person).global_position - Vector3(0, 0.6, 0))) and Lading.aboard(v, (q as Person).global_position) and G.ray((q as Person).global_position + Vector3(0, 0.3, 0), (q as Person).global_position - Vector3(0, 0.5, 0), G.LAYER_VEHICLE).get("collider") == v:  # стоит на палубе, а не плывёт у борта
				r.over += 1
				if r.over == 1:
					print("      чужой на борту: в осях судна ", v.global_transform.affine_inverse() * (q as Person).global_position, " полуширина ", v._wide * 0.5, " причал ", v.global_transform.affine_inverse() * quay.global_position, " отрезок ", l.now().n, " стропит ", l.aids.any(func(h: Lading.Hand) -> bool: return h.q == q))
		var how := "%s: чужих %d, на местах %d" % [l.now().n, l.aids.size(), l.aids.filter(func(h: Lading.Hand) -> bool: return h.there).size()]
		if (r.why as Array).size() < 24 and (r.why.is_empty() or not str(r.why[-1]).begins_with(how)):
			r.why.append(how + ", ждали %.0f с, шаги %s" % [l._wait, aliens.map(func(q: Variant) -> String: return "%s %d на %.1f" % [(q as Person).state, (q as Person)._steps.size(), (q as Person).global_position.y] if is_instance_valid(q) else "нет")])
		if l.now().n == "strap" and l.leg == l._shore_end() and l.aids.any(func(h: Lading.Hand) -> bool: return h.there):
			r.aid += 1
		if is_instance_valid(l.node) and l.leg <= l._shore_end():
			r.low = minf(r.low, l.node.global_position.y - l._size().y * 0.5 - quay.global_position.y - 0.5)
		if is_instance_valid(l.node):
			var p := v.global_transform.affine_inverse() * l.node.global_position
			r.out += int(absf(p.x) > v._wide * 0.5 + 0.2)
	Engine.time_scale = 1.0
	if not l.over:
		print("    не довезли: отрезок ", l.leg, " из ", l.legs.map(func(q: Dictionary) -> String: return q.n), ", берег до ", l._shore_end(), ", пройдено %.2f, ждут %.1f" % [l.k, l._wait])
		for h: Lading.Hand in l.aids + l.hands:
			print("      ", h.q.pname, " роль ", h.role, " чужой ", h.alien, " на месте ", h.there, " где ", h.at, " путь ", h._way, " до груза %.1f" % h.q.global_position.distance_to(l.node.global_position if is_instance_valid(l.node) else Lading.world(v, l.from)))
	return r


func _receive(t: Node) -> void:
	var F := G.folk
	var d := _gun_deck()
	await _crew(t, 6)
	for q in _guns_at(d, 1.0).slice(0, 1):
		v._free_part(q)
	await t.sec(0.3)
	var at := quay.global_position + Vector3(0.2, 0.5, HATCH)
	var men := await _strangers(t, 2, at)
	t.ok(not Lading.own(v, men[0]) and F.squad.mates.all(func(m: Dictionary) -> bool: return Lading.own(v, F.squad.person(m))), "свои и чужие различаются")
	# Пустой люк есть: пушка идёт к нему.
	var had := Lading.Guns.guns(v).size()
	var got := []
	var no := F.lading.receive(v, {"p": at}, {"id": "cannon", "n": 1}, func(how: String) -> void: got.append(how))
	t.ok(no == "", "привезли пушку, приняли: %s" % no)
	await t.till(func() -> bool: return not F.lading.lifts.is_empty(), 15.0)
	if F.lading.lifts.is_empty():
		t.ok(false, "команда не взялась: %s" % [F.lading.asks])
		return
	var l: Lading.Lift = F.lading.lifts[0]
	if l.aids.size() < 2:
		for q: Person in men:
			print("    чужой: ", q.state, " шаги ", q._steps, " до груза ", q.global_position.distance_to(Lading.world(v, l.from)), " на борту ", Lading.aboard(v, q.global_position), " свой ", Lading.own(v, q), " гость ", q.guest, " ребёнок ", q.kid, " злость ", q._angry, " страх ", q._scare, " в списке ", q in F.people, " мозг ", q.brain, " отрезок ", l.leg, " из ", l._shore_end(), " ", l.k, " в осях ", v.global_transform.affine_inverse() * q.global_position)
	t.ok(l.aids.size() == 2 and l.hands.size() == 6, "стропят чужие %d, поднимают свои %d" % [l.aids.size(), l.hands.size()])
	var r := await _watch(t, l, men)
	t.ok(r.over == 0, "чужих на борту не было: %d" % r.over)
	print("    стропальщики: ", r.why)
	t.ok(r.aid > 0, "застропили они: %d" % r.aid)
	t.ok(r.low > -0.15, "по причалу катили поверху, а не сквозь настил: ниже настила на %.2f м" % -r.low)
	t.ok(l.end == "" and r.jump < 0.2, "груз шёл без скачков: %.2f %s" % [r.jump, l.end])
	await t.till(func() -> bool: return not got.is_empty(), 60.0)  # команда ещё расходится по местам
	t.ok(got == ["port"] and Lading.Guns.guns(v).size() == had + 1, "встала к пустому люку: %s" % [got])
	t.ok(men.all(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person)._steps.is_empty()), "грузчики свободны")
	# Люков больше нет: в трюм.
	var j := Lading.Guns.new()
	j.v = v
	var free := j.spots().size()
	t.ok(free == 0, "пустых люков не осталось: %d" % free)
	got.clear()
	had = Lading.held(v).size()
	await t.till(func() -> bool: return F.lading.lifts.is_empty(), 30.0)
	no = F.lading.receive(v, {"p": at}, {"id": "cannon", "n": 1}, func(how: String) -> void: got.append(how))
	if no != "":
		var all := Lading.boards(v)
		for p in v.parts:
			if p.data.get("form", "") == "grate":
				print("      сетка ", p.xf.origin.snappedf(0.01), " ", p.size.snappedf(0.01), " просветы ", range(1, all.size()).map(func(i: int) -> String: return str(Lading.gap(all[i], Vector2(p.xf.origin.x, p.xf.origin.z)))))
		print("      палубы ", Berth.levels(v).map(func(l: Dictionary) -> float: return snappedf(float(l.y), 0.01)), " пушка ", Lading.size({"id": "cannon"}))
	t.ok(no == "", "лишнюю тоже приняли: %s" % no)
	await t.till(func() -> bool: return not F.lading.lifts.is_empty(), 15.0)
	if F.lading.lifts.is_empty():
		t.ok(false, "лишнюю не подняли: место %s" % [Lading.room(v, 0, Lading.size({"id": "cannon"}))])
		return
	l = F.lading.lifts[0]
	var d2: Array = bytes_to_var(var_to_bytes(F.lading.save()))
	t.ok(d2.size() == 1 and d2[0].has("ask") and d2[0].ask.air, "поднимают - в записи она у борта")
	r = await _watch(t, l, men)
	await t.till(func() -> bool: return not got.is_empty(), 20.0)
	t.ok(got == ["hold"] and Lading.held(v).size() == had + 1 and r.over == 0, "лишняя в трюме и закреплена: %s, чужих на борту %d" % [got, r.over])
	if got.is_empty():
		return
	var p: Build.Piece = Lading.held(v)[-1]
	t.ok(Lading.Guns.level(v, p.xf.origin.y) == 0, "лежит на нижней палубе: %.1f" % p.xf.origin.y)
	# Появился пустой люк: из трюма её поднимают люком, за борт не вынося.
	await t.till(func() -> bool: return F.lading.lifts.is_empty(), 30.0)
	F.crew.vessel = v
	var up := d
	for i in range(1, Berth.levels(v).size()):
		if not _guns_at(i, 1.0).is_empty() and Lading.can(v, i, Lading.GUN, Lading.size({"id": "cannon"})) == "":
			up = i
	print("    новый люк на палубе ", up, " из ", Berth.levels(v).size())
	t.ok(up > 0, "есть пушечная палуба выше трюма: %d" % up)
	for q in _guns_at(up, 1.0).slice(0, 1):
		v._free_part(q)
	var guns := Lading.Guns.guns(v).size()
	await t.till(func() -> bool: return not F.lading.lifts.is_empty(), 40.0)
	if F.lading.lifts.is_empty():
		var k := Lading.Guns.new()
		k.v = v
		k.only = p
		t.ok(false, "к новому люку не понесли: %s" % k.check())
		return
	l = F.lading.lifts[0]
	print("    шаги: ", l.legs.map(func(q: Dictionary) -> String: return q.n))
	r = await _watch(t, l, men)
	await t.till(func() -> bool: return F.lading.jobs.is_empty(), 30.0)
	t.ok(l.end == "" and Lading.Guns.guns(v).size() == guns + 1 and Lading.held(v).size() == had, "из трюма встала к люку: пушек %d, в трюме %d %s" % [Lading.Guns.guns(v).size(), Lading.held(v).size(), l.end])
	t.ok(r.out == 0 and r.jump < 0.2 and (up == 0 or r.legs.has("up")), "через люк, не через борт: за бортом %d, разрыв %.2f, %s" % [r.out, r.jump, r.legs.keys()])


func _guns_at(d: int, side: float) -> Array:
	return Lading.Guns.guns(v).filter(func(p: Build.Piece) -> bool: return Lading.Guns.level(v, p.xf.origin.y) == d and p.xf.origin.x * side > 0.0)


## Коробка чуть больше пушки проходит от неба до пола трюма, ничего не задев. Сетка снята. Возвращает, на чём застряла.
func _drop(ship: Vehicle, h: Dictionary) -> String:
	var gun := Lading.size({"id": "cannon"})
	for p: Build.Piece in ship.parts.duplicate():
		if p.data.get("form", "") == "grate" and p.data.get("cargo", false):
			ship._free_part(p)
	var sh := BoxShape3D.new()
	sh.size = Vector3(gun.x + 0.16, gun.y, gun.z + 0.16)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.collision_mask = G.LAYER_VEHICLE
	var top := float(Berth.levels(ship)[-1].y) + 1.0
	var y := top
	while y > float(h.h.y) + gun.y * 0.5 + 0.1:
		q.transform = ship.global_transform * Transform3D(Basis(Vector3.UP, 0.0 if h.long else PI * 0.5), Vector3(h.h.x, y, h.h.z))
		for r: Dictionary in ship.get_world_3d().direct_space_state.intersect_shape(q, 4):
			var b := ship.piece_at(r.shape) if r.collider == ship else null
			if b == null or not Rig.soft(b):
				return "%s %s на высоте %.2f" % [b.item if b else "?", b.data.get("form", "") if b else "", y]
		y -= 0.1
	return ""


## Суда деревень и прежнее судно без большого люка: игрок прорубает его сам.
func _shafts(t: Node) -> void:
	var s: Vector3 = (load("res://tests/run_yard.gd").new() as RefCounted)._sea()
	G.player.set_physics_process(false)
	G.player.global_position = s + Vector3(0, 9, 24)
	await t.sec(4.0)
	var gun := Lading.size({"id": "cannon"})
	Shipwright.drafts["was_brig"] = (Shipwright.PLANS.brig as Dictionary).duplicate(true)
	Shipwright.drafts.was_brig.erase("floor")
	for what: String in ["brig", "galleon", "was_brig"]:
		var ship := Shipwright.spawn(what, Transform3D(Basis.IDENTITY, s + Vector3(0, -1.6, 0)))
		ship.moored = true
		ship.freeze = true
		await t.sec(1.0)
		var y0 := Vector3(0, float(Berth.levels(ship)[0].y), 0)
		if what == "was_brig":
			var old := Lading.hole(ship, 0, gun, y0)
			t.ok(old.has("no") or old.up, "прежнее судно открылось со своим узким люком: %s" % old.get("no", "только стоймя"))
			var k: Build.Piece = ship.bilge.keel_piece
			Yard.touch()
			var y := Yard.ship_of(ship.piece_at(ship.shape_owner_get_shape_index(k.owner_id, 0)))
			Yard.snap = false  # между мачтами уже есть людской люк: грузовой рубят рядом с ним
			var cut := Hatch.hand(y, Vector3(1.6, 2.80 + Shaped.KEEL.x * 0.5, 0.0), true)
			Yard.snap = true
			t.ok(cut.get("bad", "") == "" and cut.has("data"), "игрок прорубает грузовой люк: %s" % cut.get("bad", cut.get("why", "")))
			if not cut.has("data"):
				return
			ship.attach("plank", cut.xf, cut.size, (cut.data as Dictionary).duplicate(true))
			Yard.placed("plank", cut.data, y.keel)
			await t.sec(0.6)
		for d in Berth.levels(ship).size():
			var f := Lading.hole(ship, d, gun, Vector3(0, float(Berth.levels(ship)[d].y), 0))
			t.ok(not f.has("no"), "%s: пушке есть дорога на палубу %d %s" % [what, d, f.get("no", "")])
		var h := Lading.hole(ship, 0, gun, y0)
		if h.has("h"):
			t.ok(not h.up and int(h.hi) == -1, "%s: до пола трюма лёжа и прямо с реи: %s" % [what, h])
			var bad := _drop(ship, h)
			t.ok(bad == "", "%s: ничего не задевает: %s" % [what, bad])
		var lad := ship.parts.filter(func(p: Build.Piece) -> bool: return p.item == "ladder")
		t.ok(what == "was_brig" or lad.size() >= 1 and Berth.stairs(ship, Berth.level_at(ship, Berth.levels(ship)[1].y), Berth.level_at(ship, y0.y), Vector3.ZERO).size() > 0, "%s: людям в трюм по лестнице, лестниц %d" % [what, lad.size()])
		ship.lost = true
		ship.queue_free()
		await t.sec(1.0)


## Бриг без пушечных портов: пушка уходит в трюм через большой люк.
func _brig(t: Node) -> void:
	var F := G.folk
	await _crew(t, 6)
	var at := quay.global_position + Vector3(0.2, 0.5, HATCH)
	var men := await _strangers(t, 2, at)
	var had := Lading.held(v).size()
	var got := []
	var no := F.lading.receive(v, {"p": at}, {"id": "cannon", "n": 1}, func(how: String) -> void: got.append(how))
	t.ok(no == "", "привезли пушку на бриг: %s" % no)
	await t.till(func() -> bool: return not F.lading.lifts.is_empty(), 15.0)
	if F.lading.lifts.is_empty():
		t.ok(false, "команда не взялась: %s" % [F.lading.asks])
		return
	var r := await _watch(t, F.lading.lifts[0], men)
	await t.till(func() -> bool: return not got.is_empty(), 30.0)
	t.ok(got == ["hold"] and Lading.held(v).size() == had + 1, "опустили в трюм: %s" % [got])
	t.ok(r.over == 0 and r.jump < 0.2, "чужих на борту %d, рывок %.2f" % [r.over, r.jump])
	t.ok(got != ["hold"] or Lading.Guns.level(v, (Lading.held(v)[-1] as Build.Piece).xf.origin.y) == 0, "лежит на полу трюма")
