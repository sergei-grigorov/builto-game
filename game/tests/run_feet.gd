extends RefCounted
## Подошвы и повороты у всех людей порта, каждый шаг физики. Арг: v - деревенские мостки: дорога с берега на настил, лодочники вечером,
## f - мебель: на стол, лавку, кровать, бочку, сундук и полку ставят жителя, он слезает сам и обратно не лезет,
## g - города со снимков пользователя, зерно 202211650, p - порт: суда под разгрузкой, грузчики, шлюпки, команда на стоянке и на отходе. Четвёртый арг - сколько минут смотреть (3).
## Провал: подошвы выше опоры на 0.12 или ниже на 0.06, трижды за секунду повернулся туда-обратно на месте, шагает, а не движется.
## Кадры ft_*: первый провал каждого вида.

const UP := 0.12
const DOWN := 0.06
const HOLD := 8  # шагов физики подряд: кромка ступени под серединой стопы - ещё не провал
const NEAR := 45.0
const KINDS: Dictionary = {"air": "выше опоры", "sunk": "утоплен", "over": "идёт по воздуху за бортом", "spin": "крутится на месте", "vain": "шагает на месте", "upright": "стоя по глубокой воде", "perch": "стоит на мебели или в штабеле"}

var T: Node
var P: Player
var D: RefCounted
var tag := ""  # чья часть: в имени кадра


func run(t: Node, seed_v: int) -> void:
	T = t
	P = G.player
	D = load("res://tests/run_dockside.gd").new()
	D.T = t
	D.Y = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v, "", 7 if seed_v == 202211650 else Saver.NEW_WORLD)  # города с его снимков зовут по-прежнему
	P = G.player
	G.opt.tips = false
	G.sky.set_weather("clear", 60.0)
	G.sky.wind = 0.3
	G.sky.time = 3.36
	var a := OS.get_cmdline_user_args()
	var mins := float(a[4]) if a.size() > 4 else 3.0
	for c: String in a[3] if a.size() > 3 else "vp":
		print("--- ", c)
		tag = c
		await call("_" + c, mins)


class Meter extends Node:
	var men := {}  # человек -> замеры
	var bad := {}  # вид -> сколько раз
	var worst := {}
	var who := {}  # вид -> с кем было худшее
	var told := 0
	var steps := 0
	var fresh: Array = []  # [вид, человек] - ещё не снят
	var seen := {}

	func _ready() -> void:
		process_physics_priority = 1000

	func _physics_process(_dt: float) -> void:
		steps += 1
		for q: Variant in G.folk.people:
			if is_instance_valid(q) and (q as Person).is_inside_tree() and not (q as Person).dead and (q as Person).visible and (q as Person).global_position.distance_to(G.player.global_position) < NEAR:
				_look(q)

	func _boat(q: Person) -> Node3D:
		var b: Variant = q.brain.get("boat") if q.brain else null
		return b if is_instance_valid(b) and b is Node3D else null

	func _ship(q: Person) -> Vehicle:
		var s: Variant = q.brain.get("ship") if q.brain else null
		return s if is_instance_valid(s) and s is Vehicle else null

	func _look(q: Person) -> void:
		seen[q.get_instance_id()] = true
		var m: Dictionary = men.get_or_add(q.get_instance_id(), {"air": 0, "sunk": 0, "over": 0, "upright": 0, "perch": 0, "log": [], "mute": {}})
		var p := q.global_position
		var kind := ""
		var how := 0.0
		if q.boarding and not q.boarding.soil:
			# Через борт: руками и ногами, но только у самого борта.
			var near := false
			if q.boarding.rising:
				near = true  # лезет из воды на настил
			for b: Variant in [q.boarding.base, q.boarding.craft, _boat(q), _ship(q), Dockside.hull_at(p, 1.5)]:
				if is_instance_valid(b) and _by(b, p):
					near = true
			for c: Dockside.Craft in G.folk.dockside.craft.values():
				# Отвезли и вышли: лодка снова из тех, что стоят у берега рядом и нарисованы все разом, узла у неё нет.
				# Мерят по её корпусу, а не кругом: с носа сходят дальше от середины, чем с борта.
				near = near or c._idle.any(func(e: Array) -> bool:
					var o := (p - (e[0] as Vector3)).rotated(Vector3.UP, -float(e[1]))
					return absf(o.x) < 2.0 and absf(o.z) < 4.2)
			for n: Node in G.folk.get_children():
				near = near or (n is Tender or n is Skiff or n is LogRaft) and _by(n as Node3D, p)
			for n: Node in G.loose.get_parent().get_children():
				near = near or n is LogRaft and _by(n as Node3D, p)  # связка брёвен, пока она под ним
			for g: Node in G.tree.get_nodes_in_group("gangway"):
				var plank := g as Wares.Gangway
				if is_instance_valid(plank.ship):  # по доске: только если она нарисована
					near = near or Geometry3D.get_closest_point_to_segment(p, plank.foot, plank.ship.global_transform * plank.rail).distance_to(p) < 0.7
			how = 1.0
			kind = "" if near or _under(q, p, 0.25) - p.y > -0.4 else "over"
		elif _sits(q, p):
			pass
		elif G.water.level(p) - p.y > 0.8 and G.water.level(p) - _under(q, p, 0.0) > 1.4 and _ship(q) == null:
			kind = "upright"  # тонуть не тонет, но и не плывёт: на глаз - идёт по воде
			how = G.water.level(p) - p.y
		else:
			var h := G.ray(p + Vector3(0, 0.45, 0), p - Vector3(0, 0.35, 0), G.LAYER_BUILD)
			if not is_nan(Person.lofty(h)) and (q._steps.is_empty() or not q._steps[0].get("high", false)):
				kind = "perch"
				how = p.y - Person.lofty(h)
			var y := p.y + (q._hop if q._placed else minf(q._hop, q._skin))
			var mid := _under(q, p, 0.0)
			# На судне щупаем шире: край люка и нижняя ступень трапа рядом, а пайолы в трюме неровные.
			var deck := q._placed and _ship(q) != null
			var top := _under(q, p, 0.5 if deck else 0.22)
			if kind == "perch":
				pass
			elif y - top > (0.16 if deck else UP):
				kind = "air"
				how = minf(y - top, 9.0)
			elif mid - y > (0.1 if deck else DOWN):  # на палубе доски и шпангоуты неровные, сантиметр над порогом не виден
				kind = "sunk"
				how = mid - y
		for k: String in ["air", "sunk", "over", "upright", "perch"]:
			m[k] = int(m[k]) + 1 if k == kind else 0
		if kind != "" and int(m[kind]) >= ({"upright": 45, "perch": 180}.get(kind, HOLD) as int):
			_fail(kind, q, m, how)
		if steps % 3 == 0:
			_turns(q, m)

	## Сидит, спит, плывёт, лезет или в прыжке: подошвы тут не мерка.
	func _sits(q: Person, p: Vector3) -> bool:
		if q.state in ["sit", "sleep"] or q._lying or q._afloat or q._swim > 0.05 or q.tied or q.hover > 0.0 and _boat(q) == null:
			return true  # ждёт мостовой; гребцу ждать нечего, у него есть лодка
		if q.brain and q.brain.task in ["climb", "nail"] or not q._way.is_empty() or absf(q.velocity.y) > 0.4:
			return true  # лезет, прыгнул или падает по-настоящему
		var step: Dictionary = q._steps[0] if not q._steps.is_empty() else {}
		if q.boarding and q.boarding.rising or step.has("rising"):
			return true
		if step.has("ride"):
			for n: Variant in [_boat(q), Dockside.hull_at(p, 1.5)]:
				if is_instance_valid(n) and _by(n, p, 2.3):
					return true  # через борт или с борта на стенку
			for o: Freight.Order in G.folk.freight.orders:
				if is_instance_valid(o.ship) and not o.road:
					# Сходни нарисованы, а тела у них может не быть.
					var c := Geometry3D.get_closest_point_to_segment(p, o.foot, o.ship.global_transform * o.rail)
					if c.distance_to(p) < 0.6:
						return true
		if q._afar:
			# Издали из воды на стенку и настил лезут по сваям, см. Creature.glide.
			var f := p + Vector3(-sin(q._yaw), 0, -cos(q._yaw)) * 0.8
			if maxf(Dockside.pave(f), Dockside.pave(p)) > p.y + 0.5 and G.water.level(p) > -900.0:
				return true
		var b := _boat(q)
		if b != null and Boarding.holds(b, p) and q.state == "sit":
			return true
		return b != null and Boarding.holds(b, p) and absf((b.global_transform.affine_inverse() * p).y - 0.3) < 0.7

	func _by(b: Node3D, p: Vector3, gap := 1.2) -> bool:
		var a := b.global_transform.affine_inverse() * p
		var s := Boarding.box(b, a.z)
		return absf(a.x) < float(s[0]) + gap and absf(a.z) < float(s[1]) + gap

	## Верх того, на чём стоит. r - насколько широко щупать: берём самое высокое.
	func _under(q: Person, p: Vector3, r: float) -> float:
		if not G.terrain.loaded(p):
			return p.y  # земли здесь ещё нет: мерить не от чего
		var out := -INF
		for d: Vector3 in [Vector3.ZERO] if r <= 0.0 else [Vector3.ZERO, Vector3(r, 0, 0), Vector3(-r, 0, 0), Vector3(0, 0, r), Vector3(0, 0, -r)]:
			var h := G.ray(p + d + Vector3(0, 0.8, 0), p + d - Vector3(0, 3.0, 0), G.LAYER_BUILD | G.LAYER_TERRAIN | G.LAYER_VEHICLE, [q.get_rid()])
			if not h.is_empty():
				out = maxf(out, (h.position as Vector3).y + Boarding.skin(h))
		# Плит набережной вдали нет телом, но они нарисованы, и стоят на них.
		var pave := Dockside.pave(p)
		if q._afar and pave > out and p.y > pave - 0.6:
			out = pave
		return G.world.top(p.x, p.z) if out == -INF else out

	## Раз в три шага: курс и место в осях судна, если стоит на нём.
	func _turns(q: Person, m: Dictionary) -> void:
		var s := _ship(q)
		if s and G.flat(s.global_position).distance_to(G.flat(q.global_position)) > s._len * 0.5 + 2.0:
			s = null
		var at := s.global_transform.affine_inverse() * q.global_position if s else q.global_position
		var yaw := q.rotation.y - (s.global_rotation.y if s else 0.0)
		var log: Array = m.log
		if not log.is_empty() and log[-1][3] != (s != null):
			log.clear()
		log.append([at, yaw, q._gait, s != null, q.state == "sit"])
		if log.size() > 80:
			log.pop_front()
		# Туда-обратно на месте за последнюю секунду: разворот больше шести градусов - уже виден.
		var last := log.slice(-20)
		if last.size() == 20:
			var from: Vector3 = last[0][0]
			# Разворот - когда повернул назад больше шести градусов от самого дальнего края. Дрожь в полградуса в конце поворота не в счёт, но и
			# не прячет поворот, что за ней.
			var flips := 0
			var cum := 0.0
			var lo := 0.0
			var hi := 0.0
			var way := 0
			for i in range(1, last.size()):
				cum += angle_difference(float(last[i - 1][1]), float(last[i][1]))
				lo = minf(lo, cum)
				hi = maxf(hi, cum)
				if way >= 0 and hi - cum > 0.1:
					flips += int(way != 0)
					way = -1
					lo = cum
				elif way <= 0 and cum - lo > 0.1:
					flips += int(way != 0)
					way = 1
					hi = cum
			if flips >= 3 and last.all(func(e: Array) -> bool: return (e[0] as Vector3).distance_to(from) < 0.4):
				_fail("spin", q, m, flips)
		# Четыре секунды шагает, а топчется на пятачке.
		if log.size() == 80 and not log.any(func(e: Array) -> bool: return e[4]):  # кто сидит в лодке, того качает волна, а ноги стоят
			var path := 0.0
			var from: Vector3 = log[0][0]
			var far := 0.0
			for i in range(1, 80):
				path += maxf(((log[i][0] as Vector3) - (log[i - 1][0] as Vector3)).length(), float(log[i][2]) * 0.05 if float(log[i][2]) > 0.4 else 0.0)
				far = maxf(far, (log[i][0] as Vector3).distance_to(from))
			if path > 2.5 and far < 0.5:
				_fail("vain", q, m, path)

	## Чей это разум: у вложенных классов имени нет, поэтому называем файл и поля.
	func T_name(b: Brain) -> String:
		var s := b.get_script() as Script
		return s.resource_path.get_file() if s.resource_path != "" else ", ".join(s.get_script_property_list().slice(1, 6).map(func(e: Dictionary) -> String: return str(e.name)))

	## Что под ногами по мнению проверки и откуда высота у самого человека.
	func _why(q: Person) -> String:
		var p := q.global_position
		var over_ := "" if q.boarding == null else "; через борт: по земле %s, ещё точек %s, частей %d, лодка %s, с %s" % [q.boarding.soil, q.boarding.pts.map(func(e: Vector3) -> Vector3: return e.snappedf(0.1)), q.boarding._legs.size(), q.boarding.craft, q.boarding.base]
		var h := G.ray(p + Vector3(0, 0.5, 0), p - Vector3(0, 3.0, 0), G.LAYER_BUILD | G.LAYER_TERRAIN | G.LAYER_VEHICLE, [q.get_rid()])
		var what := "пусто"
		if not h.is_empty():
			var b := h.collider as CollisionObject3D
			var piece := G.build.piece_at(h.collider, h.shape)
			what = "%s, слой %d, верх %.2f, уклон %.2f" % ["%s %s %s" % [piece.item, piece.data.get("form", ""), piece.size.snapped(Vector3.ONE * 0.01)] if piece else "земля" if b and b.collision_layer & G.LAYER_TERRAIN else str(h.collider), b.collision_layer if b else 0, (h.position as Vector3).y, (h.normal as Vector3).y]
		var g := G.ray(p + Vector3(0, 1.5, 0), p - Vector3(0, 3.0, 0), G.LAYER_TERRAIN)
		var up := G.ray(p + Vector3(0, 0.8, 0), p + Vector3(0, 0.1, 0), G.LAYER_BUILD | G.LAYER_VEHICLE, [q.get_rid()])
		if not up.is_empty():
			var ship := up.collider as Vehicle
			var part: Build.Piece = ship.piece_at(up.shape) if ship else G.build.piece_at(up.collider, up.shape)
			what += "; а выше, на %.2f: %s%s" % [(up.position as Vector3).y - p.y, "%s %s %s" % [part.item, part.data.get("form", ""), part.size.snappedf(0.01)] if part else str(up.collider), ", место на судне %s" % (ship.global_transform.affine_inverse() * p).snappedf(0.01) if ship else ""]
		return "под ногами %s; сетка земли %.2f, surface %.2f, top %.2f, height %.2f, настил %.2f; ход %s, подъём %.2f к %.2f, сухо %s, плывёт %s, перешаг %.2f%s" % [what, (g.position as Vector3).y if not g.is_empty() else NAN, G.world.surface(p.x, p.z, p.y + 2.0), G.world.top(p.x, p.z), G.world.height(p.x, p.z), Dockside.pave(p), "дальний" if q._afar else "ближний", q._rise, q._rise_to, q._dry, q._afloat, q._hop, over_]

	func _fail(kind: String, q: Person, m: Dictionary, how: float) -> void:
		if how > float(worst.get(kind, 0.0)):
			worst[kind] = how
			who[kind] = "%s, %s, у %s; %s" % ["%s %s [%s]" % [q.pname, q.brain.label(q).replace("\n", " "), T_name(q.brain)] if q.brain else q.pname, q.state, q.global_position.snapped(Vector3.ONE * 0.01), _why(q)]
		if steps < int(m.mute.get(kind, 0)):
			return
		m.mute[kind] = steps + 300  # тот же человек с тем же - раз в пять секунд
		bad[kind] = int(bad.get(kind, 0)) + 1
		if int(bad[kind]) <= 3:
			fresh.append(["%s%d" % [kind, bad[kind]], q])
		told += 1
		if told < 40:
			var mind: Script = q.brain.get_script() if q.brain else null
			print("      ", KINDS[kind], " %.2f: " % how, q.pname, ", ", q.role, ", дело ", q.brain.label(q).replace("\n", " ") if q.brain else str(q._steps.map(func(e: Dictionary) -> String: return str(e.do) + ("+ride" if e.has("ride") else ""))), " (", mind.resource_path.get_file() if mind else "житель", " ", q.brain.task if q.brain else "", "), ", q.state, ", через борт " if q.boarding else "", ", у ", q.global_position.snapped(Vector3.ONE * 0.01), " до игрока %.0f" % q.global_position.distance_to(G.player.global_position), " вода %.2f" % G.water.level(q.global_position))
			print("        ", _why(q))
			if kind == "spin":
				print("        куда: ", q._steps.map(func(e: Dictionary) -> String: return "%s%s r%.1f%s" % [e.do, (e.go as Vector3).snappedf(0.1) if e.get("go", Vector3.INF) != Vector3.INF else "", float(e.get("r", 0.0)), " всход" if e.has("ramp") else ""]), "; дорога ", Array(q._path).map(func(p: Vector3) -> Vector3: return p.snappedf(0.1)), "; рыскал ", (m.log as Array).slice(-20).map(func(e: Array) -> String: return "%.2f" % float(e[1])))


## Смотреть столько секунд; at - куда глядит игрок.
func _watch(m: Meter, secs: float, at: Vector3) -> void:
	var till := Time.get_ticks_msec() + int(secs * 1000.0)
	while Time.get_ticks_msec() < till:
		await T.sec(0.5)
		while not m.fresh.is_empty():
			var e: Array = m.fresh.pop_front()
			if is_instance_valid(e[1]):
				# Издали - в трубу: подходить нельзя, вблизи ход другой.
				await T.aim((e[1] as Person).global_position + Vector3(0, 0.6, 0))
				P.set_process(false)  # иначе он вернёт взгляд к обычному до снимка
				P.camera.fov = clampf(430.0 / maxf(6.0, P.global_position.distance_to((e[1] as Person).global_position)), 8.0, 72.0) if is_instance_valid(e[1]) else 72.0
				await T.shot("ft_%s_%s" % [tag, e[0]])
				P.set_process(true)
		if at != Vector3.INF:
			await T.aim(at)


func _sum(m: Meter, what: String) -> void:
	T.ok(m.seen.size() > 0, "%s: людей под присмотром %d, шагов %d" % [what, m.seen.size(), m.steps])
	for k: String in KINDS:
		T.ok(not m.bad.has(k), "%s, %s: раз %d, худшее %.2f" % [what, KINDS[k], int(m.bad.get(k, 0)), float(m.worst.get(k, 0.0))])
		if m.bad.has(k):
			print("      худшее: ", m.who.get(k, ""))
	m.queue_free()


func _v(mins: float) -> void:
	var F := G.folk
	var w := {}
	for q in F.around(P.global_position, 12):
		if w.is_empty() and q.style != "tent" and F._shore(q) and not q.has("port") and Harbor.water(q, 8.0) > 0.8 and not Dockside.moorings({"shore": q.shore, "yard": []}, []).is_empty():
			w = q  # и лодке есть где стоять
	T.ok(not w.is_empty(), "деревня у воды: %s" % w.get("name", "-"))
	if w.is_empty():
		return
	await _seaside(w)
	var f := F._shore_xf(w)
	var root := f * Vector3(3.0, 0, 3.0)
	root.y = G.world.top(root.x, root.z) + 0.3
	await T.stand(root)
	await T.sec(3.0)
	var m := Meter.new()
	G.folk.add_child(m)
	# Дорога грузчика: с песка к середине мостков, постоять и назад.
	var land := f * Vector3(0.4, 0, 4.0)
	land.y = G.world.top(land.x, land.z) + 0.1
	var q := Brain.spawn(w, 71, "hunter", land, Brain.new(), true)
	q.global_position = land
	await T.sec(0.3)
	var out := f * Vector3(0, 0.6, -Folk.PIER + 1.5)
	q._drop_steps()
	q.brain = null
	q._steps = [Freight.ride([{"p": out, "do": "drop", "t": 1.5, "carry": "", "fn": Callable()}, {"p": land}], "crate")]
	var top := -INF
	for i in 60:
		await T.sec(0.25)
		if not is_instance_valid(q):
			break
		if G.flat(q.global_position).distance_to(G.flat(out)) < 0.2:
			top = q.global_position.y
			if absf(top - f.origin.y - 0.605) > 0.05:
				print("      не на досках: ", (f.affine_inverse() * q.global_position).snapped(Vector3.ONE * 0.01), " ", q.state, " шагов ", q._steps.size(), " на плаву ", q._afloat, " через борт ", q.boarding != null)
			if i % 8 == 0:
				await T.aim(q.global_position + Vector3(0, 0.3, 0))
				await T.shot("ft_pier")
	T.ok(absf(top - f.origin.y - 0.605) < 0.05, "на настиле стоит на досках: %.2f над водой" % (top - f.origin.y))
	# И сбоку, из воды: к настилу подплывают и лезут, а не проходят под ним.
	if is_instance_valid(q):
		q._drop_steps()
		var wet := f * Vector3(3.2, 0, -5.0)
		q.global_position = Vector3(wet.x, Boarding.sole(wet), wet.z)
		T.guard._was.erase(q.get_instance_id())  # в воду его ставит сама проверка: это не прыжок
		q._steps = [Freight.ride([{"p": out, "do": "drop", "t": 60.0, "carry": "", "fn": Callable()}], "")]
		var up: bool = await T.till(func() -> bool: return is_instance_valid(q) and G.flat(q.global_position).distance_to(G.flat(out)) < 0.2, 20.0)
		T.ok(up and absf(q.global_position.y - f.origin.y - 0.605) < 0.06, "из воды вылез на доски: %.2f над водой" % (q.global_position.y - f.origin.y))
		q._drop_steps()
	await _boats(m, w, mins, f)
	_sum(m, "мостки")


## Город у воды, как у пользователя: мостки стоят, людей хватает, лодки выходят.
func _seaside(w: Dictionary) -> void:
	var F := G.folk
	w.town = true
	w.pop = maxi(int(w.pop), 14)
	await T.put(w.p + Vector3(5, 1.0, 5))
	await T.sec(6.0)
	if not "pier" in w.done and not w.has("port"):
		(w.queue as Array).clear()
		F.force = "pier"
		F._start_next(w)
		F.force = ""
		F._finish(w)
		F.built(w)


## Лодки жителей: днём выходят, вечером люди сходят на берег.
func _boats(m: Meter, w: Dictionary, mins: float, f: Transform3D) -> void:
	var k := G.folk.dockside.craft
	await T.till(func() -> bool: return k.has(w.id) and not (k[w.id] as Dockside.Craft).boats.is_empty(), 60.0)
	if not k.has(w.id) or (k[w.id] as Dockside.Craft).boats.is_empty():
		T.ok(false, "лодок у деревни нет: положено %s, мест %d, мостки %s, людей %d, вода у берега %.1f" % [Dockside.boats_of(w), Dockside.moorings(w, []).size(), "pier" in w.done, int(w.pop), Harbor.water(w, 8.0)])
		return
	var c: Dockside.Craft = k[w.id]
	var o: Skiff = c.boats[0]
	print("    место лодки: глубина %.2f, до выхода %.1f м" % [Dockside._deep(o.place()), G.flat(Dockside.step_out(w, o.place())).distance_to(G.flat(o.place()))])
	await T.till(func() -> bool: return is_instance_valid(o) and o.crewed == 2 and o.men.size() == 2, 90.0)
	T.ok(is_instance_valid(o) and o.crewed == 2, "двое сели в лодку")
	T.ok(is_instance_valid(o) and o.men.all(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).boarding == null), "лодка собралась идти, когда оба уже на банках")
	await _watch(m, mins * 30.0, f * Vector3(0, 0.6, -5))
	if not is_instance_valid(o):
		return
	G.sky.time = floorf(G.sky.time) + 0.83
	var men: Array = o.men.duplicate()
	await T.till(func() -> bool: return not is_instance_valid(o) or o.crewed == 0, 150.0)
	T.ok(is_instance_valid(o) and o.crewed == 0, "к ночи вышли из лодки: %s" % ("шаг %s, до места %.1f м, точек %d, без толку %.0f с" % [o.step, o.global_position.distance_to(o.place()), o._way.size(), o._vain] if is_instance_valid(o) else "лодки нет"))
	var wet := 0
	for i in 40:
		await T.sec(0.4)
		for q: Variant in men:
			if is_instance_valid(q):
				wet += int((q as Person)._afloat)
				if (q as Person)._afloat and wet == 1:
					print("      поплыл через %.1f с: %s у %s, до лодки %.1f м, до игрока %.1f, лезет %s, дело %s" % [i * 0.4, (q as Person).pname, (q as Person).global_position.snappedf(0.01), (q as Person).global_position.distance_to(o.global_position) if is_instance_valid(o) else -1.0, (q as Person).global_position.distance_to(P.global_position), (q as Person).boarding != null, (q as Person).brain.label(q).replace("\n", " ") if (q as Person).brain else "-"])
				if i == 4:
					await T.aim((q as Person).global_position)
					await T.shot("ft_leave")
	T.ok(wet == 0, "сошли вброд или посуху, не вплавь: %d" % wet)


func _f(_mins: float) -> void:
	var Y: RefCounted = D.Y
	var o: Vector3 = await Y._flat(T)
	var v: Dictionary = G.folk.around(P.global_position, 3)[0]
	await T.stand(o + Vector3(0, 0.3, 5.0))
	var list: Array[String] = ["table", "bench", "bed", "barrel", "chest"]
	var men: Array[Person] = []
	for i in list.size():
		var size: Vector3 = Items.get_def(list[i]).part.size
		var at := o + Vector3((i - 2) * 2.6, 0, 0)
		at.y = G.world.top(at.x, at.z)
		G.build.add(list[i], Transform3D(Basis.IDENTITY, at + Vector3(0, size.y * 0.5, 0)), size, {}, true)
		await T.sec(0.3)
		var q := Brain.spawn(v, 60 + i, "farmer", at + Vector3(0, size.y + 0.05, 0), Stay.new(), true)
		q.global_position = at + Vector3(0, size.y + 0.05, 0)
		men.append(q)
	await T.aim(o + Vector3(0, 0.6, 0))
	await T.shot("ft_f_on")
	await T.sec(6.0)
	await T.shot("ft_f_off")
	for i in list.size():
		var q := men[i]
		var h := G.ray(q.global_position + Vector3(0, 0.45, 0), q.global_position - Vector3(0, 0.35, 0), G.LAYER_BUILD)
		T.ok(is_nan(Person.lofty(h)) and absf(q.global_position.y - G.world.top(q.global_position.x, q.global_position.z)) < 0.12, "%s: слез на землю, выше неё на %.2f, отошёл на %.1f м" % [list[i], q.global_position.y - G.world.top(q.global_position.x, q.global_position.z), G.flat(q.global_position).distance_to(G.flat(o + Vector3((i - 2) * 2.6, 0, 0)))])
		G.folk.people.erase(q)
		q.queue_free()
	# Идёт мимо стоящего игрока: берёт стороной заранее, а не сворачивает под ногами.
	var me := o + Vector3(0, 0, 9.0)
	await T.stand(Vector3(me.x, G.world.top(me.x, me.z) + 0.3, me.z))
	var from := me + Vector3(-9.0, 0, 0.1)
	from.y = G.world.top(from.x, from.z)
	var walk := Pass.new()
	walk.polite = true
	walk.goal = me + Vector3(9.0, 0, 0.1)
	var w := Brain.spawn(v, 71, "farmer", from, walk, true)
	w.global_position = from
	w._yaw = -PI * 0.5
	var yaws: Array[float] = []
	var least := INF
	var sharp := 0.0
	for i in 600:
		await T.get_tree().physics_frame
		if w.global_position.x > me.x + 6.0:
			break
		least = minf(least, G.flat(w.global_position).distance_to(G.flat(P.global_position)))
		yaws.append(w._yaw)
		if yaws.size() > 60:
			sharp = maxf(sharp, absf(angle_difference(yaws[-19], yaws[-1])))
	T.ok(w.global_position.x > me.x + 5.0, "прошёл мимо игрока: за %d шагов, от него %.1f м" % [yaws.size(), G.flat(w.global_position).distance_to(G.flat(P.global_position))])
	T.ok(sharp < 0.7 and least > 1.0, "обошёл по дуге: за треть секунды повернул самое большее на %.2f, ближе всего %.1f м" % [sharp, least])
	G.folk.people.erase(w)
	w.queue_free()
	await T.stand(o + Vector3(0, 0.3, 5.0))
	# Издали стоит, а опоры под ним нет: падает, а не висит.
	var far := o + Vector3(0, 0, -27.0)
	far.y = G.world.top(far.x, far.z)
	var q := Brain.spawn(v, 70, "farmer", far, Stay.new(), true)
	q.global_position = far + Vector3(0, 1.5, 0)
	await T.sec(2.0)
	T.ok(q._afar and q.global_position.y - G.world.top(q.global_position.x, q.global_position.z) < 0.3, "издали без опоры не висят: в %.0f м, над землёй %.2f" % [q.global_position.distance_to(P.global_position), q.global_position.y - G.world.top(q.global_position.x, q.global_position.z)])
	G.folk.people.erase(q)
	q.queue_free()


class Pass extends Brain:
	var goal := Vector3.ZERO

	func drive(q: Person, _dt: float) -> Array:
		q.state = "walk"
		return [Brain.to(q, goal).normalized(), 1.5]


class Stay extends Brain:
	func drive(q: Person, _dt: float) -> Array:
		q.state = "idle"
		return [Vector3.ZERO, 0.0]


## Мир пользователя (зерно 202211650): города с его снимков как есть, со всеми, кто у воды живёт.
func _g(mins: float) -> void:
	var F := G.folk
	var list := F.around(P.global_position, 40).filter(func(q: Dictionary) -> bool: return q.name in ["Глинище", "Берёзовка"] and F._shore(q))
	T.ok(not list.is_empty(), "города со снимков: %s" % [list.map(func(q: Dictionary) -> String: return "%s, %d м" % [q.name, int(q.p.distance_to(P.global_position))])])
	var near := {}
	for q: Dictionary in list:
		near.get_or_add(q.name, q)  # ближняя из одноимённых
	for w: Dictionary in near.values():
		Ages.hurry(w)
		await _seaside(w)
		var f := F._shore_xf(w)
		var at := f * Vector3(3.0, 0, 4.0)
		at.y = G.world.top(at.x, at.z) + 0.3
		await T.stand(at)
		await T.sec(8.0)
		G.sky.time = floorf(G.sky.time) + 0.38
		print("    ", w.name, ": порт ", w.has("port"), ", мостки ", "pier" in w.done, ", людей ", w.pop, ", судов ", G.folk.dockside.ships_at(w.id).size())
		var m := Meter.new()
		G.folk.add_child(m)
		await _boats(m, w, mins, f)
		_sum(m, str(w.name))


## Дороги порта по чертежу: от склада и из города к концу каждого пирса и обратно - по мостовой, доскам и суше, нигде не по воде.
func _roads(w: Dictionary) -> void:
	var ends := (Dockside._piers(w.port).map(func(q: Dictionary) -> Vector3: return G.vec(q.tip).lerp(G.vec(q.root), 0.1)) + (w.port.stores as Array).map(func(q: Array) -> Vector3: return G.vec(q)))
	var wet := []
	for from: Vector3 in [G.vec(w.port.store), w.p]:
		for to: Vector3 in ends:
			for back: bool in [false, true]:
				var a := to if back else from
				var b := from if back else to
				var way := [a] + Dockside.road(w, a, b)
				var n := 0
				var first := Vector3.INF
				for i in way.size() - 1:
					var m := ceili(G.flat(way[i + 1] - way[i]).length() / 0.5)
					for k in m:
						var o: Vector3 = (way[i] as Vector3).lerp(way[i + 1], float(k) / m)
						if Dockside._deep(o) > 0.6 and Dockside.pave(Vector3(o.x, float(w.port.top), o.z)) == -INF:
							n += 1
							first = o if first == Vector3.INF else first
				if n > 0:
					wet.append("%s -> %s: %d шагов, с %s" % [a.snappedf(0.1), b.snappedf(0.1), n, first.snappedf(0.1)])
	T.ok(wet.is_empty(), "дороги порта посуху: мимо %d %s" % [wet.size(), wet.slice(0, 4)])


func _p(mins: float) -> void:
	var B := G.folk.dockside
	var w: Dictionary = await D._city()
	if w.is_empty() or (w.get("port", {}) as Dictionary).is_empty():
		T.ok(false, "порта нет: проверять нечего")
		return
	var f := G.arr_xf(w.port.xf)
	await T.put(f * Vector3(0, 1.5, 445.0))
	D._coming = w
	for i in 240:
		await T.sec(0.5)
		D._rush()
		if B.ships_at(w.id).any(func(t: Dictionary) -> bool: return t.leg == "stay") and B._laying.is_empty():
			break
	await T.put(f * Vector3(0, 1.5, 4.0))
	await T.sec(6.0)
	var stay: Array = B.ships_at(w.id).filter(func(t: Dictionary) -> bool: return t.leg == "stay")
	_roads(w)
	T.ok(not stay.is_empty(), "стоят у причала и на рейде: %d" % stay.size())
	# С берега у торца набережной и с отмели перед ней есть дорога наверх: в стенку не упираются.
	var lost: Array[String] = []
	var asked := 0
	for q: Array in Dockside._quays(w.port):
		for e: float in [-1.0, 1.0]:
			for z: float in [-0.4, 2.0, 4.5]:
				var o: Vector3 = (q[0] as Transform3D) * Vector3(e * (float(q[1]) * 0.5 + 0.8), 0, z)
				if Dockside.pave(o + Vector3(0, 0.5, 0)) > -INF or Seaway.depth(o) > 0.5:
					continue
				o.y = G.world.top(o.x, o.z)
				asked += 1
				var up := Dockside.ascents(w, o, G.vec(w.port.store))
				if o.y < float((q[0] as Transform3D).origin.y) - 0.7 and (up.is_empty() or Dockside.pave(up[-1] + Vector3(0, 0.5, 0)) == -INF):
					lost.append(str(o.snappedf(0.1)))
	T.ok(lost.is_empty(), "с берега у торцов набережной есть всход: мест %d, без дороги %s" % [asked, lost])
	# Где ставят ногу сходней, там доска, а не щель между досками.
	var gaps: Array[String] = []
	for c: Array in Freight._stands(w, stay[0].ship, 0.0) if not stay.is_empty() and is_instance_valid(stay[0].ship) else []:
		var o: Vector3 = c[0]
		if not (c[1] as Array).is_empty() and o.distance_to(P.global_position) < 30.0 and Boarding.sole(o, o.y) < o.y - 0.3:
			gaps.append(str(o.snappedf(0.1)))
	T.ok(gaps.is_empty(), "под ногой сходней везде доска, мимо: %s" % [gaps.slice(0, 5)])
	# Камень со дна не берут: над валуном под водой кружили вплавь.
	var rock := func(d: Dictionary) -> bool: return d.t == "rock"
	var low := []
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if rock.call(FloraDefs.LIST[it.k]) and not G.flora.gone.has(it.id) and Seaway.depth(it.p) > 1.0:
				low.append(it)
	print("    валунов под водой рядом: ", low.size())
	if not low.is_empty():
		var c: Vector3 = low[0].p
		var got := Toil._nearest(c + Vector3(12.0, 0, 0), c, 60.0, {}, rock)
		T.ok(got.is_empty() or Seaway.depth(got.p) < 0.7, "камень берут не со дна: глубина %.1f" % (Seaway.depth(got.p) if not got.is_empty() else 0.0))
	if stay.is_empty():
		return
	for t: Dictionary in stay:
		if G.folk.freight.of_trip(t) == null:
			B._goods(t, t.ship)
		t.t = 0.5
	await T.sec(8.0)
	var m := Meter.new()
	G.folk.add_child(m)
	# По очереди у каждого судна, потом у лодок.
	for t: Dictionary in stay:
		var s := t.ship as Vehicle
		if not is_instance_valid(s):
			continue
		var by := Dockside.bank(w, s.global_position)
		await T.put(by + Vector3(0, 1.0, 0))
		await T.sec(1.2)
		T.ok(Dockside.pave(G.vec(w.port.store) + Vector3(0, 0.5, 0)) > 0.0, "мостовая известна и отсюда: %.0f м до города, живёт %s" % [G.flat(w.p).distance_to(G.flat(P.global_position)), G.folk._live.has(w.id)])
		await _watch(m, mins * 60.0 / stay.size(), s.global_position + Vector3(0, 1.2, 0))
		await T.shot("ft_ship%d" % int(t.id))
	await _boats(m, w, mins * 0.5, f)
	_sum(m, "порт")
	# Отход: те же люди на ходу.
	G.sky.time = floorf(G.sky.time) + 1.4
	m = Meter.new()
	G.folk.add_child(m)
	tag = "p2"
	for t: Dictionary in stay:
		t.t = 0.0
	await _watch(m, mins * 30.0, Vector3.INF)
	_sum(m, "отход")
