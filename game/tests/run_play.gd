extends RefCounted
## Сквозной проход игрока в одном мире: теми же кнопками, что под пальцем. После каждого шага - журнал ошибок, счёт людей и вещей,
## осмотр округи (кто висит, кто под землёй), кадр, запись и загрузка. Буквы - шаги по порядку, без них - все:
## b - берег, v - деревня, h - вербовка, c - лагерь, k - заказ шлюпа и спуск, r - вёсла, g - отплытие, p - порт, s - лавка с доставкой,
## n - найм в порту, l - большое судно, o - приказы отряду, m - ночёвка, d - раскопка могилы, j - суд, f - набег, w - шторм,
## x - пробоина. Пропущенный шаг оставляет следующему заготовку: люди и судно берутся готовыми. Z - без записи и загрузки.

var T: Node
var P: Player
var Y: RefCounted = load("res://tests/run_yard.gd").new()
var W: RefCounted = load("res://tests/run_jail.gd").new()
var log_: Errs = Errs.new()
var vil: Dictionary = {}
var port: Dictionary = {}
var ship: Vehicle = null
var sum: Array = []  # строки таблицы
var bad0 := 0
var sd := 7
var dir := ""


## Журнал движка: ошибки со всех нитей, пока идёт шаг.
class Errs extends Logger:
	var list: Array[String] = []
	var lock := Mutex.new()

	func _log_error(fn: String, file: String, line: int, code: String, why: String, _ed: bool, kind: int, _bt: Array[ScriptBacktrace]) -> void:
		if kind == 1:
			return
		lock.lock()
		list.append("%s:%d %s %s" % [file.get_file(), line, fn, why if why != "" else code])
		lock.unlock()

	func take() -> Dictionary:
		lock.lock()
		var out := {}
		for s in list:
			out[s] = int(out.get(s, 0)) + 1
		list.clear()
		lock.unlock()
		return out


## Пишет в журнал всё, что игра говорит игроку.
class Ear extends Node:
	var was := {}

	func _process(_dt: float) -> void:
		if G.hud == null or not is_instance_valid(G.hud) or G.hud.pad == null:
			return
		var now := {}
		for q: Dictionary in G.hud.pad._toasts:
			now[q.text] = true
			if not was.has(q.text):
				print("      > ", q.text)
		was = now


func run(t: Node, seed_v: int) -> void:
	T = t
	t.add_child(Ear.new())
	W.T = t
	sd = seed_v
	OS.add_logger(log_)
	dir = Saver.create("Проход", seed_v)
	await t.begin(seed_v, dir)
	Slip.anywhere = false  # здесь играют по-настоящему: киль закладывают только у берега
	_fresh()
	G.opt.tips = false
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "bvhckrgpsnlomdjfwx"
	for q: Array in [["b", "берег", _shore], ["v", "деревня", _village], ["h", "вербовка", _recruit], ["c", "лагерь", _camp], ["k", "шлюп", _sloop], ["r", "вёсла", _oars], ["g", "отплытие", _sail], ["p", "порт", _harbor], ["s", "лавка", _shop], ["n", "найм", _hands], ["l", "большое судно", _big], ["o", "приказы", _orders], ["m", "ночёвка", _night], ["d", "могила", _grave], ["j", "суд", _trial], ["f", "набег", _raid], ["w", "шторм", _storm], ["x", "пробоина", _leak]]:
		if only.contains(q[0]):
			await _step(q[1], q[2], not only.contains("Z"))
	print("\nТАБЛИЦА зерно ", sd)
	for s: String in sum:
		print("  ", s)
	OS.remove_logger(log_)
	G.saver.path = ""
	Saver.erase(dir)


func _fresh() -> void:
	P = G.player
	P.health = 100.0
	P.spared = true  # стик прогона идёт на кабана напролом; бой со зверем - дело run_defend
	vil = G.folk.villages.get(vil.get("id", ""), {})
	port = G.folk.villages.get(port.get("id", ""), {})


# --- обвязка шага


func _step(name: String, fn: Callable, again: bool) -> void:
	bad0 = T._bad
	print("\n=== ШАГ ", name, "  день %.2f" % G.sky.time)
	var was := _tally()
	var t0 := Time.get_ticks_msec()
	await fn.call()
	Engine.time_scale = 1.0
	P.stick = Vector2.ZERO
	if G.hud.screen:
		G.hud.close()
	print("    было  ", was)
	print("    стало ", _tally())
	await _look_round(name)
	await T.shot("play_%d_%s" % [sd, name])
	var errs := log_.take()
	for e: String in errs:
		print("    ОШИБКА x%d %s" % [errs[e], e])
	T.ok(errs.is_empty(), "%s: журнал чист, разных ошибок %d" % [name, errs.size()])
	if again:
		await _reload(name)
	sum.append("%-14s %s  провалов %d, ошибок %d, %d с" % [name, "хорошо" if T._bad == bad0 else "ПЛОХО", T._bad - bad0, errs.size(), (Time.get_ticks_msec() - t0) / 1000])


func _crews() -> Array:
	return [G.folk.squad] + G.folk.fleet.crews()


## Люди и вещи, что игрок посчитал бы своими, и жители известных деревень.
func _tally() -> Dictionary:
	var pops := 0
	var kids := 0
	for v: Dictionary in G.folk.villages.values():
		if v.get("ready", false):
			pops += int(v.pop)
			kids += (v.get("kids", []) as Array).size()
	var men := 0
	for s: Squad in _crews():
		men += s.mates.size()
	var things := _things()
	var n := 0
	for id: String in things:
		n += int(things[id])
	return {"жителей": pops, "детей": kids, "в отряде": men, "судов": _mine().size(), "вещей": n, "монет": int(things.get("coin", 0)), "своих деталей": _own_parts().size(), "лежит": G.loose.get_child_count()}


## Детали, которые поставил игрок или его люди. Стоянка путников тоже ничья деревенская, но своей от этого не стала: её ставят и снимают они.
## Снятое, но ещё не унесённое помечено packed: загрузка его уже не застанет.
func _own_parts() -> Array:
	var camps: Array = G.folk.gang.list.filter(func(b: Gang.Band) -> bool: return not b.squad.camp.is_empty() and not b.me).map(func(b: Gang.Band) -> Vector3: return b.squad.camp.at)
	return G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.folk == 0 and p.v == null and not p.data.has("packed") and not ((p.data.has("tent") or p.item == "hammock") and camps.any(func(c: Vector3) -> bool: return G.flat(c - p.xf.origin).length() < 20.0)))


## То же по видам и местам: вид -> [сколько, где первые].
func _own_kinds() -> Dictionary:
	var out := {}
	for p: Build.Piece in _own_parts():
		var k := "%s %s" % [p.item, p.data.keys()]
		var e: Array = out.get_or_add(k, [0, []])
		e[0] = int(e[0]) + 1
		if (e[1] as Array).size() < 3:
			(e[1] as Array).append(p.xf.origin.snappedf(0.1))
	return out


## Своё добро поштучно: запасы отрядов, трюмы, рюкзак.
func _things() -> Dictionary:
	var things := {}
	for s: Squad in _crews():
		for id: String in s.store:
			things[id] = int(things.get(id, 0)) + int(s.store[id])
		# Взятое в работу и в руках - тоже запас: в записи оно лежит на складе, см. Squad.save.
		var held := s.in_hand()
		for id: String in held:
			things[id] = int(things.get(id, 0)) + int(held[id])
	for v: Vehicle in _mine():
		for st: Dictionary in Hold.boxes(v):
			for q: Dictionary in st.get("load", []):
				things[q.id] = int(things.get(q.id, 0)) + int(q.get("n", 1))
	for q: Dictionary in P.bag.slots:
		if not q.is_empty():
			things[q.id] = int(things.get(q.id, 0)) + int(q.get("n", 1))
	return things


## Есть ли отсюда ход под небо. В забое и в пещере люди и вещи на своём месте, а провалившийся заперт в толще.
func _aired(p: Vector3) -> bool:
	const STEP := 0.6
	const WAYS: Array[Vector3i] = [Vector3i.UP, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.BACK, Vector3i.DOWN]
	if G.world.density(p) > 0.0:
		return false
	var seen := {Vector3i.ZERO: true}
	var line: Array[Vector3i] = [Vector3i.ZERO]
	var i := 0
	while i < line.size() and i < 60000:
		var at := p + Vector3(line[i]) * STEP
		if at.y > G.world.top(at.x, at.z) + 0.3:
			return true
		for d in WAYS:
			var k := line[i] + d
			if not seen.has(k):
				seen[k] = true
				if G.world.density(at + Vector3(d) * STEP * 0.5) < 0.0 and G.world.density(at + Vector3(d) * STEP) < 0.0:
					line.append(k)
		i += 1
	return false


## Осмотр: кто под землёй, кто висит, что из вещей провалилось, как стоят суда.
func _look_round(name: String) -> void:
	var ill: Array[String] = []
	for q: Variant in G.folk.people.duplicate():
		if not is_instance_valid(q) or not (q as Person).is_inside_tree() or not (q as Person).visible or (q as Person).global_position.distance_to(P.global_position) > 55.0:
			continue
		var who := q as Person
		if who.brain is Mate and is_instance_valid((who.brain as Mate).ship):
			continue  # на судне свои высоты: марс, ванты, шлюпка на талях
		var p := who.global_position
		var top := G.world.top(p.x, p.z)
		var wet := G.world.water_level(p.x, p.z)
		if p.y < top - 1.2 and wet < -900.0 and not _aired(p + Vector3(0, 0.8, 0)):
			print("      под землёй: ", who.pname, " ", who.brain.get_script().resource_path.get_file() if who.brain else "житель", " «", (who.brain as Mate).task if who.brain is Mate else "", "», место ", p.snappedf(0.1), ", вокруг пусто ", G.world.density(p + Vector3(0, 0.8, 0)) < 0.0, ", земля стоит ", G.terrain.loaded(p), ", на полу ", who.is_on_floor(), ", дела ", who._steps.map(func(x: Dictionary) -> String: return str(x.get("do", ""))), ", до игрока %.0f м" % p.distance_to(P.global_position))
			ill.append("%s под землёй на %.1f м" % [who.pname, top - p.y])
		var h := G.ray(p + Vector3(0, 0.6, 0), p - Vector3(0, 3.5, 0), G.SOLID, [who.get_rid()] as Array[RID])
		var hull := Dockside.hull_at(p, 0.3)
		if h.is_empty() and hull != null and absf((hull.global_transform * Mate.on_deck(hull, hull.global_transform.affine_inverse() * p)).y - p.y) < 0.7:
			continue  # стоит на палубе судна, тело которого издали убрано
		var boat: Variant = who.brain.get("boat") if who.brain else null
		if h.is_empty() and is_instance_valid(boat) and boat is Node3D and (boat as Node3D).visible and who.state == "sit" and Boarding.holds(boat, p):
			continue  # сидит в шлюпке на талях: дно у неё нарисовано, а тела нет
		if h.is_empty() and p.y > top + 1.6 and p.y > wet + 1.0 and absf(Dockside.pave(p) - p.y) > 0.3:  # мостовая порта - опора, хоть тело её издали и убрано
			# Кто сошёл с края и падает, тот не висит: смотрят ещё раз.
			await G.folk.get_tree().create_timer(0.7).timeout
			if not is_instance_valid(who) or who.global_position.distance_to(p) > 0.4:
				continue
			print("      у висящего: дальний %s, лезет %.1f, у края %.1f, тонет %s, подъём %.2f, дорожка %d, путь %s, детали рядом %s" % [who._afar, who._scale_t, who._edge_t, who._void, who._rise, who._way.size(), Array(who._path).map(func(x: Vector3) -> Vector3: return x.snappedf(0.1)), Array(G.build.structure.near(p, 1.6)).filter(func(id: int) -> bool: return G.build.parts.has(id)).map(func(id: int) -> String: return "%s %s" % [G.build.parts[id].item, (G.build.parts[id].xf.origin - p).snappedf(0.1)])])
			var on := who.hull()
			print("      кто: ", who.brain.get_script().resource_path.get_file() if who.brain else "житель", " ", who.brain.label(who).replace("\n", " ") if who.brain else "", ", через борт ", who.boarding != null, ", судно ", "нет" if on == null else "видно %s, лепится %s, место на нём %s" % [on.visible, on.bare(), (on.global_transform.affine_inverse() * p).snappedf(0.1)], ", лодка ", "нет" if not is_instance_valid(boat) else str(((boat as Node3D).global_transform.affine_inverse() * p).snappedf(0.1)))
			ill.append("%s висит на %.1f м у %s, настил порта на %.1f, до игрока %.0f м, под ним деталей %d, судно рядом %s (%s, %s)" % [who.pname, p.y - top, p.snappedf(0.1), Dockside.pave(p), P.global_position.distance_to(p), G.build.structure.near(p, 1.6).size(), Dockside.hull_at(p, 4.0) != null, who.state, who._steps.map(func(x: Dictionary) -> String: return str(x.get("do", "")))])
	for n: Node in G.loose.get_children():
		if n is LooseItem and (n as LooseItem).global_position.distance_to(P.global_position) < 80.0:
			var p := (n as LooseItem).global_position
			if p.y < G.world.top(p.x, p.z) - 1.5 and ((n as LooseItem)._open_at != Vector3.INF and (n as LooseItem)._pierced(p) or not _aired(p + Vector3(0, 0.25, 0))):
				var b := n as LooseItem
				print("      провалилась: ", b.st, " место ", p.snappedf(0.1), ", лежит ", b.freeze, ", последний раз под небом ", b._open_at.snappedf(0.1) if b._open_at != Vector3.INF else "никогда", ", земля стоит ", G.terrain.loaded(p), ", вокруг пусто ", G.world.density(p) < 0.0, ", порода на пути ", b._open_at != Vector3.INF and b._pierced(p), ", наверху есть ", G.terrain.loaded(Vector3(p.x, G.world.top(p.x, p.z), p.z)), ", чужая ", not b.has_meta("own"), ", до игрока %.0f м" % p.distance_to(P.global_position))
				ill.append("вещь %s под землёй на %.1f м" % [b.st.id, G.world.top(p.x, p.z) - p.y])
	for v: Vehicle in _mine():
		if v._afloat and v.global_basis.y.y < 0.8:
			ill.append("судно %.0f м лежит на боку: %.2f" % [v._len, v.global_basis.y.y])
	if P.dead:
		var said := []
		for l: Label in G.hud.find_children("*", "Label", true, false):
			if l.is_visible_in_tree() and l.text != "":
				said.append(l.text)
		ill.append("игрок погиб: %s" % " | ".join(said).left(200))
	for s in ill.slice(0, 8):
		print("    ВИДНО: ", s)
	T.ok(ill.is_empty(), "%s: вокруг всё на местах, странностей %d" % [name, ill.size()])


func _shape() -> Dictionary:
	var d := _tally()
	d.erase("лежит")
	d.erase("жителей")
	d.erase("детей")
	d.erase("вещей")
	for v: Dictionary in G.folk.villages.values():
		if v.get("ready", false):
			d["деревня " + str(v.name)] = [int(v.pop), (v.get("kids", []) as Array).size()]
	d["имена"] = str(_crews().map(func(s: Squad) -> Array: return s.mates.map(func(m: Dictionary) -> String: return m.name)).filter(func(a: Array) -> bool: return not a.is_empty()))
	return d


func _reload(name: String) -> void:
	# После долгого сна дальняя деревня отстаёт: её дни считают, когда к ней подходят или загружают мир. Прогон при загрузке досчитывает
	# всех ближе 420 м, см. auto.begin, - значит, и до записи надо досчитать тех же, иначе родившиеся за ночь выглядят пропажей.
	for v: Dictionary in G.folk.around(P.global_position, 1):
		if G.flat(v.p).distance_to(G.flat(P.global_position)) < 420.0 and not G.folk._live.has(v.id):
			Ages.hurry(v)
	G.saver.path = "%s/%s" % [Saver.DIR, dir]
	G.saver.save()
	var was := _shape()
	var kinds := _own_kinds()
	var had := _things()
	var on := P.deck != null
	var at := P.global_position
	var hull := ship.global_position if is_instance_valid(ship) else Vector3.INF
	var rules := G.rules
	P = null
	T.P = null
	await T.game.dispose()
	await T.sec(0.3)
	await T.begin(sd, dir, rules)
	Slip.anywhere = false
	_fresh()
	G.opt.tips = false
	# Деревни сверяем поимённо: прогон при загрузке достраивает соседние, и они впервые попадают в счёт.
	var now := _shape()
	for k: String in was:
		T.ok(str(was[k]) == str(now.get(k, "нет")), "%s, после загрузки %s: %s -> %s" % [name, k, was[k], now.get(k, "нет")])
	if int(was["судов"]) != int(now["судов"]):
		for v: Vehicle in _mine():
			print("      судно: длиной %.1f, деталей %d, место %s, до игрока %.0f м, метки %s, закреплено %s, на приколе %s" % [v._len, v.parts.size(), v.global_position.snappedf(0.1), v.global_position.distance_to(G.player.global_position), v.get_meta_list(), v.stowed != null, v.moored])
	if int(was["своих деталей"]) != int(now["своих деталей"]):
		var got := _own_kinds()
		for k: String in kinds.merged(got):
			if int(kinds.get(k, [0])[0]) != int(got.get(k, [0])[0]):
				print("    детали разошлись: %s %s -> %s" % [k, kinds.get(k, []), got.get(k, [])])
		print("    стоянки путников: ", G.folk.gang.list.map(func(b: Gang.Band) -> String: return "%s у %s, шалашей %s" % [b.kind, (b.squad.camp.at as Vector3).snappedf(1.0), b.squad.camp.huts] if not b.squad.camp.is_empty() else "-"))
	var new := now.keys().filter(func(k: String) -> bool: return not was.has(k))
	if not new.is_empty():
		print("    впервые открыты: ", new.map(func(k: String) -> String: return "%s %s" % [k, now[k]]))
	var have := _things()
	var diff := {}
	for id: String in had.keys() + have.keys():
		if int(had.get(id, 0)) != int(have.get(id, 0)):
			diff[id] = [int(had.get(id, 0)), int(have.get(id, 0))]
	if not diff.is_empty():
		print("    вещи до и после загрузки разошлись: ", diff)
	T.ok(diff.values().all(func(q: Array) -> bool: return absi(q[0] - q[1]) <= 6), "%s, после загрузки вещи те же" % name)
	ship = null
	if hull != Vector3.INF:
		for v: Vehicle in _mine():
			if v.global_position.distance_to(hull) < 12.0 and (ship == null or v.parts.size() > ship.parts.size()):
				ship = v
		T.ok(ship != null, "%s, судно там же" % name)
	await T.sec(12.0)
	T.ok(P.global_position.distance_to(at) < 6.0 or on and P.deck != null, "%s, игрок там же: сдвиг %.1f м, на палубе %s" % [name, P.global_position.distance_to(at), P.deck != null])
	await _look_round(name + " после загрузки")
	var errs := log_.take()
	for e: String in errs:
		print("    ОШИБКА ЗАГРУЗКИ x%d %s" % [errs[e], e])
	T.ok(errs.is_empty(), "%s: загрузка без ошибок, разных %d" % [name, errs.size()])


func _mine() -> Array:
	return G.game.vehicles.get_children().filter(func(n: Node) -> bool: return n is Vehicle and not n.lost and not n.sunk and n.folk == "")


# --- руки игрока


## Кнопки экрана с надписями, включая вложенные.
func _buttons(n: Node, out: Array) -> void:
	if n is Button and (n as Button).is_visible_in_tree() and not n.is_queued_for_deletion():
		var s := PackedStringArray([(n as Button).text])
		for l: Node in n.find_children("*", "Label", true, false):
			s.append((l as Label).text)
		out.append([" ".join(s).strip_edges(), n])
	for c in n.get_children():
		if not c.is_queued_for_deletion():
			_buttons(c, out)


## Кнопка с такой надписью на открытом экране; all - все, что на нём есть.
func _find(what: String, all: Array) -> Button:
	all.clear()
	_buttons(G.hud.screen, all)
	var hit: Button = null
	for q: Array in all:
		if q[0] == Lang.t(what) or hit == null and (q[0] as String).contains(Lang.t(what)):
			hit = q[1]
	return hit


## Нажать кнопку экрана. Погашенную или отсутствующую игрок не нажмёт - это провал. Точная надпись важнее похожей.
func _tap(what: String, must := true) -> bool:
	await T.sec(0.3)
	if G.hud.screen == null:
		if must:
			T.ok(false, "экран закрыт, а нужна «%s»" % what)
		return false
	var all := []
	var hit := _find(what, all)
	if hit == null and G.hud.screen is SquadScreen:
		# Приказы лежат по вкладкам: открываем одну за другой, как игрок.
		for kind: String in SquadScreen.TOPICS:
			for k: String in SquadScreen.TOPICS[kind]:
				if hit != null or SquadScreen._topic[kind] == k or not all.any(func(q: Array) -> bool: return q[0] == SquadScreen.TOPICS[kind][k]):
					continue
				_find(SquadScreen.TOPICS[kind][k], all).pressed.emit()
				await T.sec(0.2)
				hit = _find(what, all)
	if hit == null:
		if must:
			T.ok(false, "нет кнопки «%s», есть: %s" % [what, ", ".join(all.map(func(q: Array) -> String: return q[0])).left(500)])
		return false
	if hit.disabled:
		if must:
			T.ok(false, "кнопка «%s» погашена" % what)
		return false
	_piled(all)
	hit.pressed.emit()
	await T.sec(0.3)
	return true


## Кнопки друг на друге.
func _piled(all: Array) -> void:
	for i in all.size():
		var a := _seen_rect(all[i][1])
		for k in range(i + 1, all.size()):
			var x: Button = all[i][1]
			var z: Button = all[k][1]
			if x.is_ancestor_of(z) or z.is_ancestor_of(x):
				continue
			var c := a.intersection(_seen_rect(z))
			if c.size.x > 6.0 and c.size.y > 6.0:
				T.ok(false, "кнопки друг на друге: «%s» и «%s» на %s" % [all[i][0], all[k][0], c.size.snappedf(1.0)])
				return


func _seen_rect(b: Control) -> Rect2:
	var r := b.get_global_rect()
	var p := b.get_parent()
	while p is Control:
		if p is ScrollContainer:
			r = r.intersection((p as Control).get_global_rect())
		p = p.get_parent()
	return r


func _toast() -> String:
	return " / ".join(G.hud.pad._toasts.slice(-3).map(func(q: Dictionary) -> String: return str(q.text))).left(300)


## Приказ со страницы отряда.
func _order(what: String, more: Array = []) -> bool:
	G.hud.open("squad")
	var ok := await _tap(what)
	for m: String in more:
		if ok:
			ok = await _tap(m)
	print("    приказ «%s»: %s" % [what, _toast()])
	if G.hud.screen:
		G.hud.close()
	return ok


## Идти ногами. Путь не дался - остаток донести, но сказать об этом.
func _go(to: Vector3, near := 1.5, limit := 60.0) -> bool:
	Engine.time_scale = 2.0
	var ok: bool = await W._walk(to, near, limit)
	Engine.time_scale = 1.0
	if not ok:
		print("    ногами не дошёл: осталось %.0f м до %s, стою %s, в воде %s" % [G.flat(P.global_position - to).length(), to.snappedf(1.0), P.global_position.snappedf(0.1), P.in_water])
		await T.stand(to + Vector3(0, 0.6, 0), 30.0)
	return ok


func _folk(v: Dictionary) -> Array:
	return G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and is_same(q.village, v) and not q.kid and not q.guest and q.brain == null and q.visible)


## Подойти к человеку и нажать «Поговорить».
func _talk(q: Variant) -> bool:
	for i in 8:
		if not is_instance_valid(q):
			return false
		await W._walk(q.global_position, 1.7, 14.0)
		if q.global_position.distance_to(P.global_position) > 2.6:
			await T.put(q.global_position + (P.global_position - q.global_position).normalized() * 1.6 + Vector3(0, 0.3, 0))
		await T.aim(q.global_position + Vector3(0, 1.3, 0))
		if T.has_act("Поговорить") >= 0:
			if await T.do("Поговорить"):
				return true  # а отошёл, пока тянулись, - подходят снова
	return false


# --- заготовки для пропущенных шагов


func _land() -> Vector3:
	return load("res://tests/run_slipway.gd").new()._shore(T)


func _need_village() -> void:
	if not vil.is_empty():
		return
	for v: Dictionary in G.folk.around(P.global_position, 6):
		if vil.is_empty() and not v.get("wild", false) and not v.has("empty") and int(v.pop) >= 5:
			vil = v
	T.ok(not vil.is_empty(), "живая деревня рядом: %s, жителей %d" % [vil.get("name", "-"), int(vil.get("pop", 0))])


func _need_men(n: int) -> void:
	await _need_village()
	var s := G.folk.squad
	if s.mates.size() >= n:
		return
	print("    заготовка: людей %d, надо %d" % [s.mates.size(), n])
	var from := vil  # из увиденной деревни: только такие попадают в запись
	var had := s.mates.size()
	for i in n - had:
		s.mates.append({"village": from.id, "index": 440 + i + had, "name": "Мирон%d" % (i + had), "trade": ["build", "wood", "cook", "hunt", "mine", "guard"][i % 6], "role": "", "job": "follow", "work": "farmer", "fed": G.sky.time, "use": G.sky.time, "tired": 0.0, "since": G.sky.time, "near": G.sky.time, "at": G.arr(P.global_position + Vector3(2 + i % 4, 0.5, 2 + i / 4))})
	await T.sec(3.0)


## Где судно поставить на воду: на просторе, а не в протоке между чужими бортами у причала - оттуда под парусами не выйти.
func _open_sea() -> Vector3:
	for r in range(4, 160):
		for i in 16:
			var a := i * TAU / 16.0
			var p := P.global_position + Vector3(cos(a), 0, sin(a)) * r * 16.0
			var ok: bool = G.game.vehicles.get_children().all(func(n: Node) -> bool: return not n is Vehicle or G.flat((n as Vehicle).global_position - p).length() > 70.0)
			for k in 25:
				var q: Vector3 = p + Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * float([14.0, 30.0, 48.0, 0.0][k / 8])
				ok = ok and G.world.height(q.x, q.z) < -4.0
				if not ok:
					break
			if ok:
				return Vector3(p.x, 0, p.z)
	return Y._sea()


func _need_ship(kind: String, men: int) -> bool:
	if is_instance_valid(ship) and not ship.sunk and ship._len > float(Shipwright.PLANS[kind].l) - 2.0 and G.folk.fleet.of(ship) != null and not G.folk.fleet.of(ship).mates.is_empty():
		await _aboard()
		return true
	print("    заготовка: ", kind)
	var sea := _open_sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 9, 14)
	await T.sec(6.0)
	ship = Shipwright.spawn(kind, Transform3D(Basis(Vector3.UP, 0.5), sea + Vector3(0, 0.2, 0)))
	ship.moored = true
	await T.sec(5.0)
	for i in 3:
		Hold.more(ship)
	for q: Array in [["bread", 60], ["plank", 60], ["rope", 10], ["stone", 20], ["gunpowder", 20], ["cloth", 12], ["sandbag", 6], ["bucket", 3]]:
		Hold.put(ship, q[0], q[1])
	await _aboard()
	await _need_men(men)
	await _serve()
	await T.sec(4.0)
	var c := G.folk.fleet.of(ship)
	T.ok(c != null and c.mates.size() >= men, "команда приняла судно: %d" % (c.mates.size() if c else 0))
	return c != null


## Весь отряд на судно, кнопкой «Место службы».
func _serve() -> void:
	G.hud.open("squad")
	await _tap("Все")
	await _tap("На судно, %d м" % int(ship._len))
	print("    место службы: ", _toast())
	if G.hud.screen:
		G.hud.close()


func _aboard() -> void:
	P.set_physics_process(true)
	P.global_position = ship.global_transform * (Mate.on_deck(ship, Vector3(0, 0, ship._len * 0.12)) + Vector3(0, 0.4, 0))
	P.velocity = Vector3.ZERO
	await T.sec(2.0)
	T.ok(P.deck == ship, "игрок на палубе")


# --- шаги


func _shore() -> void:
	var bank := _land()
	T.ok(bank != Vector3.INF, "берег в %.0f м от начала" % G.flat(bank - P.global_position).length())
	if bank == Vector3.INF:
		return
	if G.flat(bank - P.global_position).length() > 60.0:
		var q := bank + ((P.global_position - bank) * Vector3(1, 0, 1)).normalized() * 40.0
		await T.stand(T.ground(q.x, q.z) + Vector3(0, 0.6, 0))
	T.ok(await _go(bank, 2.0, 60.0), "дошёл до берега ногами")
	await T.aim(T.ground(P.global_position.x + 0.9, P.global_position.z + 0.9))
	print("    под рукой: ", T.names())
	var sea := Vector3.INF
	for i in 16:
		var q := bank + Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0)) * 14.0
		if G.world.height(q.x, q.z) < -1.6 and sea == Vector3.INF:
			sea = q
	if sea != Vector3.INF:
		await W._walk(sea, 2.0, 20.0)
		T.ok(P.in_water, "поплыл")
		await T.sec(3.0)
		T.ok(await W._walk(bank, 2.0, 40.0) and not P.in_water, "вышел на берег сам")


func _village() -> void:
	await _need_village()
	var c: Vector3 = vil.fire
	# Подходим той стороной, где нет устья пещеры: игрок его видит, а стик прогона - нет.
	var d := (P.global_position - c) * Vector3(1, 0, 1)
	var best := 1e9
	for i in 16:
		var e := Vector3(cos(i * TAU / 16.0), 0, sin(i * TAU / 16.0))
		var worst := 0.0
		for r in range(4, 72, 2):
			var q := c + e * r
			worst = maxf(worst, absf(G.world.top(q.x, q.z) - c.y) if G.world.water_level(q.x, q.z) < -900.0 else 50.0)
		if worst < best:
			best = worst
			d = e * 70.0
	var from := c + d
	await T.stand(T.ground(from.x, from.z) + Vector3(0, 0.6, 0))
	await T.sec(2.0)
	# На «уходи!» человек отходит, а стик прогона идёт на медведя напролом, и тот его убивает. Здесь проверяют дорогу и разговор: хищников
	# с неё убираем и пишем об этом, а бой со зверем - дело run_defend.
	var way := {"on": true}
	_guarded(way, from, c)  # и тех, кто подошёл, пока он в пути
	T.ok(await _go(c + d.normalized() * 5.0, 3.0, 90.0), "дошёл до костра деревни %s" % vil.name)
	way.on = false
	await T.sec(8.0)
	var men := _folk(vil)
	T.ok(men.size() >= mini(3, int(vil.pop)), "жителей видно %d из %d" % [men.size(), int(vil.pop)])
	T.ok(not men.is_empty() and await _talk(men[0]), "заговорил")
	if G.hud.screen:
		await T.shot("play_%d_разговор" % sd)
		await _tap("Что слышно вокруг?")
		await _tap("Торговать", false)
		await _tap("Пока")


func _recruit() -> void:
	await _need_village()
	if G.flat(P.global_position - (vil.fire as Vector3)).length() > 30.0:
		await T.stand((vil.fire as Vector3) + Vector3(5, 0.6, 5))
		await T.sec(8.0)
	vil.rep = maxi(60, int(vil.rep))
	Kin.found(vil, maxi(12, int(vil.pop)))
	G.folk._people(vil)
	T.give("coin", 200)
	await T.sec(3.0)
	var pop := int(vil.pop)
	var s := G.folk.squad
	var had := s.mates.size()
	var no := {}  # кто не пошёл и почему: занятые и ушедшие далеко подходят ко второму кругу
	for q: Variant in _folk(vil) + _folk(vil):
		if s.mates.size() - had >= 4 or no.size() > 0 and s.mates.size() - had >= 2 and is_instance_valid(q) and no.has(q.pname):
			break
		# Пока рядом зверь, все бьются и прячутся, и не до разговоров: хищников уводим.
		for b: Creature in G.fauna.list.filter(func(c: Creature) -> bool: return Defend.wild(c)):
			G.fauna.list.erase(b)
			b.queue_free()
		if not is_instance_valid(q) or (q as Person).brain != null or G.folk.elder.is_chief(q):
			continue
		var who: String = q.pname
		no[who] = "%s %s %.0f м" % [q.state, (q as Person)._steps.map(func(x: Dictionary) -> String: return str(x.get("do", ""))), q.global_position.distance_to(P.global_position)]
		if not await _talk(q):
			continue
		if await _tap("Позвать в отряд", false):
			if G.hud.screen:
				await _tap("Позвать в отряд", false)
			no.erase(who)
		else:
			no[who] = str(no[who]) + ", кнопки нет"
		if G.hud.screen:
			G.hud.close()
	var n := s.mates.size() - had
	if n < 2:
		print("    не пошли: ", no)
	T.ok(n >= 2, "пошли в отряд: %d" % n)
	T.ok(int(vil.pop) == pop - n, "в деревне стало меньше ровно на них: %d -> %d" % [pop, int(vil.pop)])
	T.ok(s.mates.all(func(m: Dictionary) -> bool: return s.person(m) != null), "все рядом телом")


func _camp() -> void:
	await _need_men(4)
	var s := G.folk.squad
	var bank := _land()
	if bank != Vector3.INF:
		await _go(bank, 2.0, 120.0)
	await T.sec(4.0)
	print("    со мной дошли %d из %d" % [s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) and s.person(m).global_position.distance_to(P.global_position) < 40.0).size(), s.mates.size()])
	s.store = {"log": 60, "plank": 60, "rope": 30, "fiber": 60, "stone": 40, "clay": 20, "cloth": 20, "sailcloth": 60, "bone": 12, "fat": 8, "stick": 60, "bread": 120, "charcoal": 10, "lime": 10}
	await _order("Разбить здесь")
	Engine.time_scale = 4.0
	for i in 60:
		await T.sec(3.0)
		if not s.camp.is_empty() and s._camp_next().is_empty():
			break
		if i % 10 == 9:
			print("      лагерь: чего нет %s, дождь %.2f, час %.1f, люди %s" % [s._camp_next().get("what", "-"), G.sky.rain, G.sky.hour(), s.mates.map(func(m: Dictionary) -> String:
				var q: Person = s.person(m)
				return "%s %s до лагеря %.0f м, шаг %s" % [m.job, q.state, G.flat(q.global_position - (s.camp.get("at", q.global_position) as Vector3)).length(), q._steps[0].do if not q._steps.is_empty() else "-"] if q else "нет")])
	T.ok(not s.camp.is_empty() and s._camp_next().is_empty(), "лагерь стоит: шалашей %d, мест %d на %d" % [int(s.camp.get("huts", 0)), s.beds().size(), s.mates.size()])


func _sloop() -> void:
	await _need_men(4)
	var s := G.folk.squad
	for q: Array in [["log", 60], ["plank", 60], ["rope", 30], ["fiber", 60], ["sailcloth", 60], ["bread", 100], ["stone", 40], ["stick", 40], ["fat", 8], ["bone", 12]]:
		s.store[q[0]] = maxi(int(s.store.get(q[0], 0)), q[1])
	var land := _land()
	if land != Vector3.INF:
		await _go(land, 1.5, 60.0)
	var sea := Squad.bank_of(P.global_position, 60.0)
	if sea != Vector3.INF:
		P.yaw = atan2(-(sea - P.global_position).x, -(sea - P.global_position).z)
	var ships := _mine()
	var y := s.yard
	# Неровно или тесно - игрок отойдёт вдоль берега и попробует снова: у самой воды стоит его же лагерь.
	var was := P.global_position
	for i in 9:
		y.choose("boat7")
		await _order("Судно...", ["Построить целиком"])
		if not y.line.is_empty():
			break
		var side := P.global_basis.z.cross(Vector3.UP).normalized() if sea == Vector3.INF else ((sea - P.global_position) * Vector3(1, 0, 1)).normalized().cross(Vector3.UP)
		var q := was + side * (12.0 + i * 7.0) * (1.0 if i % 2 == 0 else -1.0)
		var b := Squad.bank_of(q, 40.0)
		q = b if b != Vector3.INF else q
		if not await _go(q, 2.0, 40.0):
			await T.stand(T.ground(q.x, q.z) + Vector3(0, 0.6, 0))
	T.ok(not y.line.is_empty(), "очередь работ: %d" % y.line.size())
	Engine.time_scale = 6.0
	var from := G.sky.time
	var last := -1.0
	var met := []
	# Конец стройки - когда пуста очередь: её чистит сам спуск. По новому ничейному судну рядом о своём не судят - бывают и чужие.
	while G.sky.time - from < 9.0 and not y.line.is_empty():
		for v: Vehicle in _mine():
			if not ships.has(v) and not met.has(v.get_instance_id()):
				met.append(v.get_instance_id())
				print("      ничейное судно, пока строим: длиной %.1f, место %s, до игрока %.0f м, рейс %s, метки %s, в воде %s, спущено с берега %s, вытянуто %s" % [v._len, v.global_position.round(), v.global_position.distance_to(P.global_position), Dockside._trip_of(v).get("leg", "-"), v.get_meta_list(), v._afloat, v.hauling, v.held])
		await T.sec(3.0)
		P.food = 90.0
		P.thirst = 90.0
		P.fresh = 90.0
		P.warmth = 90.0
		if G.sky.time - last > 0.25:
			last = G.sky.time
			print("      день %.2f этап %s осталось %d, запас л%d д%d, нет: %s, заняты %s" % [G.sky.time, y.line.slice(0, 2), y.left(y.line[0]) if not y.line.is_empty() else 0, s.count("log"), s.count("plank"), y.lack, s.mates.map(func(m: Dictionary) -> String: return m.job)])
	Engine.time_scale = 1.0
	print("    стройка, суток: %.2f" % (G.sky.time - from))
	await T.sec(3.0)
	var new := _mine().filter(func(v: Vehicle) -> bool: return not ships.has(v))
	T.ok(not new.is_empty(), "шлюп построен и спущен, осталось %s" % [y.line])
	if new.is_empty():
		return
	new.sort_custom(func(a: Vehicle, b: Vehicle) -> bool: return a.parts.size() > b.parts.size())
	ship = new[0]
	var put_ := ship.global_position
	Engine.time_scale = 3.0
	await T.till(func() -> bool: return not is_instance_valid(ship) or not ship.hauling, 60.0)
	await T.sec(15.0)
	Engine.time_scale = 1.0
	if is_instance_valid(ship):
		var t: Haulers = ship.hands_on if is_instance_valid(ship.hands_on) else null
		print("      после ската: на плаву %s, на мели %s, наклон %.2f, катят %s, на стапеле %s, осадка %.2f, глубина %.2f, место %s, от стройки %.0f м, до игрока %.0f, земля готова %s, вода внутри %.2f, у каната %s, говорят %s" % [ship._afloat, ship.stuck, ship.global_basis.y.y, ship.hauling, ship.held, ship.draft(), Seaway.depth(ship.global_position), ship.global_position.snappedf(0.1), G.flat(ship.global_position - put_).length(), ship.global_position.distance_to(P.global_position), G.terrain.loaded(ship.global_position), ship.water, "%s, на местах %d из %d" % [t.how, t.here(), t.who.size()] if t else "никого", G.told.slice(-3)])
	T.ok(is_instance_valid(ship) and ship._afloat and not ship.stuck and ship.global_basis.y.y > 0.93, "спущен и на плаву" if is_instance_valid(ship) else "шлюп пропал")


func _oars() -> void:
	var v: Vehicle = ship if is_instance_valid(ship) and not ship.rows.is_empty() else null
	if v == null:
		print("    своей гребной нет: шлюпка")
		var s: Vector3 = Y._sea()
		P.set_physics_process(false)
		P.global_position = s + Vector3(0, 8, 14)
		await T.sec(4.0)
		v = Shipwright.spawn("dinghy", Transform3D(Basis.IDENTITY, s + Vector3(0, 0.3, 0)))
		await T.sec(4.0)
	P.set_physics_process(true)
	v.moored = false
	var bench: Build.Piece = null
	for p in v.parts:
		if p.data.get("form", "") == "oars" or bench == null and p.data.get("form", "") == "thwart":
			bench = p
	T.ok(bench != null, "есть за что сесть")
	if bench == null:
		return
	P.global_position = v.global_transform * (Mate.on_deck(v, Vector3(0.3, 0, 0.9)) + Vector3(0, 0.3, 0))
	await T.sec(1.5)
	await T.aim(v.global_transform * bench.xf.origin)
	T.ok(await T.do("За вёсла"), "сел за вёсла")
	var at := v.global_position
	for i in 100:
		P.stick = Vector2(0, -1)
		await T.sec(0.1)
	P.stick = Vector2.ZERO
	if G.flat(v.global_position - at).length() <= 5.0:
		var k: Object = v.get_colliding_bodies()[0] if v.contact_monitor and not v.get_colliding_bodies().is_empty() else null
		print("      гребная: длиной %.1f, на приколе %s, на мели %s, осадка %.2f, глубина %.2f, на плаву %s, ход %.2f, нос %s, гребёт %.1f, упёрлась в %s, глубина впереди %.2f, говорят %s" % [v._len, v.moored, v.stuck, v.draft(), Seaway.depth(v.global_position), v._afloat, v.linear_velocity.length(), (-v.global_basis.z).snappedf(0.1), v.throttle, k, Seaway.depth(v.global_position - v.global_basis.z * (v._len * 0.5 + 2.0)), G.told.slice(-3)])
	T.ok(G.flat(v.global_position - at).length() > 5.0, "прогрёб %.1f м за 10 с" % G.flat(v.global_position - at).length())
	await T.shot("play_%d_гребля" % sd)
	P.leave_vehicle()
	v.moored = true
	await T.sec(1.0)
	T.ok(P.deck == v, "встал, остался в лодке")


func _sail() -> void:
	if not is_instance_valid(ship) or ship.sunk:
		await _need_ship("sloop", 4)
	else:
		await _aboard()
		await _serve()
	var c := G.folk.fleet.of(ship)
	T.ok(c != null, "у судна есть команда")
	if c == null:
		return
	Engine.time_scale = 3.0
	var on: bool = await T.till(func() -> bool: return c.mates.all(func(m: Dictionary) -> bool: return c._aboard(c.person(m))), 90.0)
	Engine.time_scale = 1.0
	T.ok(on and not c.mates.is_empty(), "команда на борту: %d" % c.mates.size())
	await _away(40.0)


## Поднять якорь, полный вперёд, лечь в дрейф и снова на якорь.
func _away(need: float) -> void:
	var at := ship.global_position
	if ship.moored:
		await _order("Поднять якорь")
	await _order("Полный вперёд")
	Engine.time_scale = 3.0
	var next := [Time.get_ticks_msec() + 6000]
	var most := [0.0]  # в тесной бухте судно лавирует и к концу бывает снова у места
	await T.till(func() -> bool:
		if is_instance_valid(ship):
			most[0] = maxf(most[0], G.flat(ship.global_position - at).length())
		if is_instance_valid(ship) and Time.get_ticks_msec() > int(next[0]):
			next[0] = Time.get_ticks_msec() + 6000
			var b := G.folk.fleet.of(ship)
			var who: Array = b.mates.filter(func(m: Dictionary) -> bool: return m.role == "helm" and b.person(m) != null and b.person(m).brain is Mate) if b else []
			var hm: Mate = b.person(who[0]).brain if not who.is_empty() else null
			print("      отошло %.0f м, ход %.1f, нос %.2f, велен курс %.2f, в обход %s, прямо на ветер %.2f, на вёслах %s, парус %s, глубина %.1f, лоцман «%s», касается %s" % [G.flat(ship.global_position - at).length(), G.flat(ship.linear_velocity).length(), ship.global_rotation.y, b.course if b else 0.0, snappedf(hm._alt, 0.01) if hm else "-", atan2(Vehicle.wind_dir().x, Vehicle.wind_dir().z), ship.oars_till > Time.get_ticks_msec(), ship.rig.spars.map(func(q: Build.Piece) -> float: return snappedf(q.data.get("up", -1.0), 0.1)), Seaway.depth(ship.global_position), ship.pilot.stage if ship.pilot else "-", Pilot.touched(ship)])
		return not is_instance_valid(ship) or G.flat(ship.global_position - at).length() > need, 60.0)
	Engine.time_scale = 1.0
	if not is_instance_valid(ship):
		T.ok(false, "судно пропало на ходу")
		return
	var c := G.folk.fleet.of(ship)
	print("    держит: касаний ", ship.get_contact_count(), " с ", Pilot.touched(ship), " место ", ship.global_position, " было ", at, " дно ", Seaway.depth(ship.global_position), " осадка ", ship.draft(), " спит ", ship.sleeping, " held ", ship.held, " докнуто ", ship.docked, " weigh ", ship.weigh, " масса ", ship.mass)
	print("    ход: скорость %.2f, сила парусов %s, ветер %s, нос %s, рей %s, якорь %s, заморожено %s, тянут %s, приказ идти %s, полотна %.1f, рулевой %s, мель у носа %s" % [G.flat(ship.linear_velocity).length(), (ship.rig.force()[0] as Vector3).snappedf(1.0), Vehicle.wind_dir().snappedf(0.1), (-ship.global_basis.z).snappedf(0.1), ship.rig.spars.map(func(p: Build.Piece) -> String: return "%.1f/%.1f" % [float(p.data.get("up", -1.0)), float(p.data.get("turn", 0.0))]), ship.moored, ship.freeze, ship.hauling, c.go if c else "-", c.canvas if c else -1.0, c.mates.filter(func(m: Dictionary) -> bool: return m.role == "helm").size() if c else 0, c.lee if c else false])
	var h: Array = c.mates.filter(func(m: Dictionary) -> bool: return m.role == "helm" and c.person(m) != null) if c else []
	print("    рулевой: ", (c.person(h[0]).brain as Mate).task if not h.is_empty() else "нет", ", на плаву ", ship._afloat, ", выводит «", ship.pilot.stage if ship.pilot else "-", "», отдых %.0f, стоит %.0f" % [ship.pilot._rest if ship.pilot else 0.0, ship.pilot._still if ship.pilot else 0.0])
	T.ok(float(most[0]) > need * 0.5, "судно отошло на %.0f м, мель %s" % [most[0], ship.stuck])
	T.ok(P.deck == ship, "игрок остался на палубе")
	await _order("Лечь в дрейф")
	await _order("Отдать якорь")
	await T.till(func() -> bool: return not is_instance_valid(ship) or ship.moored, 25.0)  # люди сперва идут к канату
	T.ok(ship.moored, "на якоре")


func _trade_kit() -> RefCounted:
	var R: RefCounted = load("res://tests/run_freight.gd").new()
	R.T = T
	R.Y = Y
	R.F = G.folk.freight
	return R


func _harbor() -> void:
	port = await _trade_kit()._city()
	if port.is_empty() or not port.has("port"):
		port = {}
		return
	Kin.found(port, maxi(24, int(port.pop)))
	G.folk._people(port)
	var px := G.arr_xf(port.port.xf)
	await T.stand(Freight.gate(port) + Vector3(0, 1.0, 0))
	await T.sec(3.0)
	await T.put(px * Vector3(2.0, 1.2, 2.5))
	await T.sec(2.0)
	T.ok(await W._walk(px * Vector3(6.0, 0, 2.5), 2.0, 40.0) or await W._walk(px * Vector3(-6.0, 0, 2.5), 2.0, 40.0), "прошёл по набережной")
	print("    на набережной: в её осях ", (px.affine_inverse() * P.global_position).snappedf(0.1), " от ", (px.affine_inverse() * Freight.gate(port)).snappedf(0.1))
	T.ok(not P.in_water, "не упал с набережной")
	await T.sec(20.0)
	T.ok(_folk(port).size() >= 6, "на улицах %d" % _folk(port).size())


func _shop() -> void:
	if port.is_empty():
		await _harbor()
	if port.is_empty():
		return
	var s: Vehicle = await _trade_kit()._berth(port, "ketch")
	if s == null:
		return
	ship = s
	await _need_men(4)
	G.folk.fleet.assign(G.folk.squad.mates.slice(0, 4), s)
	var F := G.folk
	if (port.get("shops", []) as Array).is_empty():
		for k: String in ["shop_food", "shop_goods"]:
			if not (port.queue as Array).is_empty():
				F._finish(port)
				F.built(port)
			F.force = k
			F._start_next(port)
			F.force = ""
			F._finish(port)
			F.built(port)
	T.ok(not (port.get("shops", []) as Array).is_empty(), "лавки есть: %d" % (port.get("shops", []) as Array).size())
	if (port.get("shops", []) as Array).is_empty():
		return
	var i := 0
	for k in (port.shops as Array).size():
		if port.shops[k].k in ["food", "goods"]:
			i = k
	var shop: Dictionary = port.shops[i]
	shop.shelf = {"bread": 12} if shop.k == "food" else {"rope": 8, "cloth": 6}
	port.rep = maxi(20, int(port.rep))
	G.sky.time = floorf(G.sky.time) + (1.0 if G.sky.hour() > 11.0 else 0.0) + 0.40
	T.give("coin", 300)
	await T.stand(Shops.frame(shop) * Vector3(0.8, 0.8, -3.3))
	Engine.time_scale = 3.0
	var came: bool = await T.till(func() -> bool: return F.shops.keeper(port, shop) != null, 60.0)
	Engine.time_scale = 1.0
	T.ok(came, "лавочник за прилавком")
	if not came:
		return
	var man: Vector3 = (F.shops.keeper(port, shop) as Person).global_position
	var out := Shops.frame(shop) * Vector3(0.8, 0.8, -3.3) - man
	await T.stand(man + (out * Vector3(1, 0, 1)).normalized() * 2.3 + Vector3(0, 0.5, 0))
	await T.sec(1.0)
	await T.aim((F.shops.keeper(port, shop) as Person).global_position + Vector3(0, 1.3, 0))
	print("    у прилавка: до лавочника %.1f м, %s" % [P.global_position.distance_to((F.shops.keeper(port, shop) as Person).global_position), T.names()])
	T.ok(await T.do("Торговать"), "открыл лавку у прилавка")
	if not G.hud.screen is ShopScreen:
		G.hud.open("shop", [port, i])
	await T.shot("play_%d_прилавок" % sd)
	var coins := P.bag.count("coin")
	await _tap(Items.title("bread" if shop.k == "food" else "rope"))
	await _tap("Доставить...")
	await T.shot("play_%d_доставка" % sd)
	await _tap("Доставить")
	T.ok(P.bag.count("coin") < coins, "заплатил %d" % (coins - P.bag.count("coin")))
	T.ok(not F.parcel.list.is_empty(), "покупка в пути")
	Engine.time_scale = 4.0
	for k in 200:
		await T.sec(2.0)
		if F.parcel.list.is_empty():
			break
	Engine.time_scale = 1.0
	if not F.parcel.list.is_empty():
		var c := F.fleet.of(s)
		print("    команда судна: %s" % ["нет" if c == null else "%d чел., на берегу %s, шлюпок %d, %s" % [c.mates.size(), c.ashore, c.boats.size(), c.mates.map(func(m: Dictionary) -> String: return "%s %s%s%s" % [m.name, m.job, " отпущен" if m.get("out", false) else "", " ушёл" if m.get("away", false) else ""])]])
	for o: Freight.Order in F.freight.orders if not F.parcel.list.is_empty() else []:
		print("    наряд: %s, час %.1f, на рейде %s, судна нет %s, есть кому %s, нехватка %s, стоит %.0f с, плоты %d/%d, лодки %s" % ["свой" if o.mine else "чужой", G.sky.hour(), o.road, o.gone, o.land, o.short, o.stall, o.rafts, o.build, o.ferries.map(func(f: Variant) -> String: return str((f as Ferry).step) if is_instance_valid(f) and "step" in f else "-")])
		print("      груз ", o.lots.map(func(l: Dictionary) -> String: return "%s %s%s%s" % [l.get("id", ""), l.at, " в руках" if l.get("held", false) else "", " талями" if l.has("sling") else ""]), " сходни ", is_instance_valid(o.gang), " люк ", o.hatch)
	for id: int in F.freight._jobs if not F.parcel.list.is_empty() else {}:
		var j: Dictionary = F.freight._jobs[id]
		if is_instance_valid(j.q):
			print("      несёт ", j.q.pname, " ", j.kind, " ", j.q.state, " где ", j.q.global_position.snappedf(0.1), " шаги ", j.q._steps.map(func(x: Dictionary) -> Array: return [x.do, x.go.snappedf(0.1), x.r]))
	T.ok(F.parcel.list.is_empty(), "довезли: %s" % [F.parcel.list.map(func(q: Dictionary) -> String: return "%s %s" % [q.st, q.why])])
	T.ok(s.parts.any(func(p: Build.Piece) -> bool: return p.fix == "lashed" and p.data.has("st") and Ration.his(p.data.st)), "покупка на палубе")


func _hands() -> void:
	if port.is_empty():
		await _harbor()
	if port.is_empty():
		return
	var was := vil
	vil = port
	await _recruit()
	vil = was if not was.is_empty() else port


func _big() -> void:
	if not await _need_ship("brig", 8):
		return
	await _away(50.0)
	await _order("К орудиям")
	await T.sec(10.0)
	if not ship.battery.slots.is_empty():
		await _order("Открыть люки")
		await T.sec(15.0)
		await T.shot("play_%d_орудия" % sd)
		await _order("Огонь!")
		await T.sec(4.0)
		await _order("Задраить люки")
	await _order("Отбой")
	await T.sec(6.0)
	var c := G.folk.fleet.of(ship)
	T.ok(c != null and c.mates.all(func(m: Dictionary) -> bool: return c.person(m) != null and c._aboard(c.person(m))), "вся команда на борту")


func _orders() -> void:
	await _need_village()
	var s := G.folk.squad
	if P.deck or s.mates.size() < 4:
		var land := _land()
		await T.stand((land if land != Vector3.INF else vil.fire as Vector3) + Vector3(0, 0.8, 0))
		await _need_men(4)
	for what: String in ["Ждать здесь", "Охранять", "Каждый своим делом", "За мной пешком"]:
		await _order(what)
		Engine.time_scale = 3.0
		await T.sec(20.0)
		Engine.time_scale = 1.0
		print("      люди: ", s.mates.map(func(m: Dictionary) -> String: return "%s %s %.0f м" % [m.job, s.person(m).state if s.person(m) else "нет", s.person(m).global_position.distance_to(P.global_position) if s.person(m) else -1.0]))
		T.ok(s.mates.all(func(m: Dictionary) -> bool: return s.person(m) != null), "«%s»: никто не пропал" % what)
	s.store.log = maxi(12, s.count("log"))
	await _order("Материалы...", ["Готовить 60"])
	T.ok(not s.goal.is_empty(), "готовят: %s" % s.goal_note())
	Engine.time_scale = 4.0
	await T.sec(120.0)
	Engine.time_scale = 1.0
	print("    запас: ", s.store)


func _night() -> void:
	await _need_men(4)
	var s := G.folk.squad
	if s.camp.is_empty():
		await _camp()
	if s.camp.is_empty():
		return
	await T.stand((G.vec(s.camp.at) if s.camp.at is Array else s.camp.at as Vector3) + Vector3(3, 0.8, 3))
	var bed: Build.Piece = null
	for p: Build.Piece in s.beds():
		if bed == null or bed.fix == "sling" and p.fix != "sling":
			bed = p
	T.ok(bed != null, "есть где лечь")
	if bed == null:
		return
	G.sky.time = floorf(G.sky.time) + 21.5 / 24.0
	P.fresh = 20.0
	Engine.time_scale = 3.0
	await T.sec(60.0)
	Engine.time_scale = 1.0
	await T.put(bed.xf.origin + bed.xf.basis.x.normalized() * 1.3 + Vector3(0, 0.5, 0))
	await T.sec(1.0)
	await T.aim(bed.xf.origin)
	var men := s.mates.size()
	var t0 := G.sky.time
	if not await T.do("Лечь спать"):
		G.game.sleep(bed)
	await T.sec(5.0)
	T.ok(G.sky.time - t0 > 0.2 and not P.dead, "проспал %.1f ч, бодрость %.0f, час %.1f" % [(G.sky.time - t0) * 24.0, P.fresh, G.sky.hour()])
	Engine.time_scale = 3.0
	await T.sec(60.0)
	Engine.time_scale = 1.0
	T.ok(s.mates.size() == men, "утром люди те же: %d" % s.mates.size())
	var lie := s.mates.filter(func(m: Dictionary) -> bool: return s.person(m) == null or s.person(m).state == "sleep").size()
	T.ok(lie == 0, "к %.1f ч никто не спит: %d" % [G.sky.hour(), lie])


## Хищников у дороги от a до b убираем и пишем об этом: бой со зверем проверяет run_defend, а тут он заслонил бы собой то, на что глядят.
func _calm(a: Vector3, b: Vector3) -> void:
	for q: Variant in G.fauna.list.duplicate():
		if is_instance_valid(q) and q is Creature and not q is Person and not (q as Creature).dead and (q as Creature).d.has("warn"):
			var o := (q as Creature).global_position
			if G.flat(Geometry3D.get_closest_point_to_segment(o, a, b) - o).length() < 45.0:
				print("    у дороги %s, до места %.0f м: убран" % [(q as Creature).d.n, G.flat(o - b).length()])
				G.fauna.list.erase(q)
				(q as Creature).queue_free()


func _guarded(way: Dictionary, a: Vector3, b: Vector3) -> void:
	while way.on:
		_calm(a, b)
		await T.get_tree().create_timer(0.5).timeout


func _grave() -> void:
	await _need_village()
	Kin.found(vil, maxi(10, int(vil.pop)))
	await T.stand(T.ground(vil.p.x + 7.0, vil.p.z + 9.0) + Vector3(0, 0.5, 0))
	if Graves.count(vil) == 0:
		Kin.die(vil, int(Kin.of(vil)[-1].i), "tree")
	var g := Graves.book(vil)
	var up: bool = await T.till(func() -> bool: return g.has("p") and G.folk.graves.yards.has(vil.id) and (g.list as Array).any(func(e: Dictionary) -> bool: return int(e.k) >= 0 and not e.has("h")), 50.0)
	T.ok(up, "кладбище на месте, могил %d" % (g.get("list", []) as Array).size())
	if not up:
		return
	var U: RefCounted = load("res://tests/run_graves.gd").new()
	U.T = T
	U.P = P
	U.v = vil
	U.g = g
	var e: Dictionary = {}
	for q: Dictionary in g.list:
		if int(q.k) >= 0 and not q.has("h"):
			e = q
	var f: Transform3D = U._spot(e)
	_calm(P.global_position, f.origin)
	await _go(f * Vector3(1.25, 0.3, -0.3), 0.5, 60.0)
	_calm(P.global_position, f.origin)
	T.hold("shovel_iron")
	var n := 0
	while not e.get("s", false) and n < 40:
		var c := f * Vector3(0, 0, -0.35 if n % 3 else 0.25)
		await T.aim(T.ground(c.x, c.z))
		if not await T.do("Копать"):
			break
		n += 1
	T.ok(e.get("s", false), "докопался до скелета за %d" % n)
	await T.shot("play_%d_скелет" % sd)
	var low := f * Vector3(0, 0, -0.3)
	await T.aim(T.ground(low.x, low.z))
	T.ok(await T.do("Взять кости"), "взял кости")
	print("    суд: ", G.folk.trial.now.get("stage", "-"), ", заметят: ", e.get("m", "-"))


func _trial() -> void:
	await _need_village()
	var K := G.folk.trial
	if K.now.is_empty():
		# Никто не видел или шаг пропущен: берём чужое на глазах у людей.
		var E: RefCounted = load("res://tests/run_trial.gd").new()
		E.T = T
		E.K = K
		E.W = W
		E.v = vil
		await T.stand((vil.fire as Vector3) + Vector3(9, 0.8, 7))
		await T.sec(4.0)
		await E._steal({"log": 5, "ingot_iron": 2})
		await T.sec(3.0)
	T.ok(not K.now.is_empty(), "задержали: %s" % K.now.get("stage", "-"))
	if K.now.is_empty():
		return
	for i in 90:
		if K.now.get("stage", "") != "fetch":
			break
		await T.sec(1.0)
	T.ok(K.now.get("stage", "") == "lead", "позвали к старосте: %s" % K.now.get("stage", "-"))
	if K.now.has("spot"):
		await _go(G.vec(K.now.spot), 1.0, 90.0)
	await T.till(func() -> bool: return K.now.get("stage", "") in ["ask", ""], 60.0)
	T.ok(G.hud.name_open == "trial" and G.hud.screen != null, "спрашивают: %s" % K.now.get("said", "-"))
	await T.shot("play_%d_суд" % sd)
	if G.hud.screen:
		var all := []
		_buttons(G.hud.screen, all)
		print("    ответы: ", all.map(func(q: Array) -> String: return q[0]))
		if not all.is_empty():
			(all[mini(1, all.size() - 1)][1] as Button).pressed.emit()
	await T.sec(15.0)
	print("    приговор: ", K.last.get("sent", {}).get("text", "-"), ", острог ", not G.folk.jail.on.is_empty(), ", долги ", Debt.lines())
	T.ok(K.now.get("stage", "") != "ask", "суд кончился: %s" % K.now.get("stage", "-"))


func _raid() -> void:
	await _need_village()
	# Прежние дела закрыты: набег смотрим сам по себе.
	if not G.folk.jail.on.is_empty():
		G.folk.jail._end(true)
	G.folk.trial._over()
	G.folk.gossip.acts.clear()
	for k: String in ["banned", "wanted", "case"]:
		vil.erase(k)
	await T.stand((vil.fire as Vector3) + Vector3(6, 0.8, 6))
	await _need_men(6)
	vil.rep = 60
	G.folk.elder.join(vil)
	T.ok(G.folk.elder.lives(vil), "житель деревни %s" % vil.name)
	var foe: Dictionary = {}
	# Идут посуху: за проливом соседа не достать, и отказ там верный. Берём ближнего, до кого есть земля.
	var near: Array = G.folk.around(vil.p, 6)
	var land := near.filter(func(v: Dictionary) -> bool: return Exodus._dry(P.global_position, v.fire))
	print("    соседей %d, посуху %d" % [near.size(), land.size()])
	for v: Dictionary in land + near:
		if foe.is_empty() and v.id != vil.id and not v.has("empty") and not v.get("wild", false):
			Ages.hurry(v)
			foe = v
	T.ok(not foe.is_empty(), "соседи есть")
	if foe.is_empty():
		return
	Kin.found(foe, maxi(9, int(foe.pop)))
	foe.seen = true
	foe.stock = {"rope": 30, "bread": 20, "cloth": 6}
	G.folk.war.declare(vil, foe, "проба")
	var s := G.folk.squad
	var men := s.mates.size()
	var pop := int(foe.pop)
	G.hud.open("squad")
	await _tap("Чужая деревня...")
	await _tap("%s, " % foe.name)
	await T.shot("play_%d_набег" % sd)
	await _tap("Набег")
	print("    ", _toast(), " | ", s.foray.note())
	if G.hud.screen:
		G.hud.close()
	if not s.foray.on() and s.foray._seek.has("kind"):
		# Напрямик от людей вода: дорогу в обход ищут, и выходят, когда нашли.
		await T.till(func() -> bool: return s.foray.on() or not s.foray._seek.has("kind"), 40.0)
		print("    дорогу искали: ", _toast(), " | ", s.foray.note())
	if not Exodus._dry(P.global_position, foe.fire):
		T.ok(not s.foray.on(), "до %s только морем: пешком не пошли" % foe.name)
		return
	T.ok(s.foray.on(), "пошли на %s, до неё %.0f м" % [foe.name, G.flat(foe.p - vil.p).length()])
	Engine.time_scale = 6.0
	var from := G.sky.time
	while s.foray.on() and G.sky.time - from < 3.0:
		await T.sec(2.0)
		P.food = 90.0
		P.thirst = 90.0
		P.fresh = 90.0
		P.warmth = 90.0
	Engine.time_scale = 1.0
	T.ok(not s.foray.on(), "вернулись за %.2f суток: %s" % [G.sky.time - from, s.foray.now.get("stage", "-")])
	var lie := {}
	for q: Node in G.loose.get_children():
		if q is LooseItem:
			lie[(q as LooseItem).st.id] = int(lie.get((q as LooseItem).st.id, 0)) + 1
	print("    лежит: ", lie)
	print("    людей %d -> %d, врагов %d -> %d, запас %s" % [men, s.mates.size(), pop, int(foe.pop), s.store])
	T.ok(int(foe.pop) >= 3, "деревня врага не вымерла: %d" % int(foe.pop))


func _storm() -> void:
	if not await _need_ship("brig", 8):
		return
	var c := G.folk.fleet.of(ship)
	var men := c.mates.size()
	var parts := ship.parts.size()
	# Как поступит игрок в шторм: остаётся на якоре, где стоял.
	G.sky.set_weather("storm", 1.0)
	Engine.time_scale = 3.0
	print("      люди: ", c.mates.map(func(m: Dictionary) -> String: return "%s тело %s ум %s судно %s" % [m.role, c.person(m) != null, c.person(m).brain is Mate if c.person(m) else false, is_instance_valid((c.person(m).brain as Mate).ship) if c.person(m) and c.person(m).brain is Mate else false]), " своё судно ", c.vessel == ship, " до игрока %.0f" % ship.global_position.distance_to(P.global_position))
	for i in 60:
		await T.sec(3.0)
		if i % 6 == 0 and is_instance_valid(ship):
			c.mend.refresh(true)
			print("      %3d с: вода %.0f из %.0f, деталей %d, мель %s, глубина %.1f, до берега %.0f м, крен %.2f, пробоин %s, на борту %d, уходят %s | %s" % [i * 9, ship.water, ship._room, ship.parts.size(), ship.stuck, Seaway.depth(ship.global_position), G.flat(Exodus.shore_near(ship.global_position, 400.0) - ship.global_position).length(), ship.global_basis.y.y, c.mend.note(), c.mates.filter(func(m: Dictionary) -> bool: return c._aboard(c.person(m))).size(), c.breaker.on(), _toast()])
		if not is_instance_valid(ship) or P.deck != ship:
			print("      за бортом на %d с, в воде %s" % [i * 3, P.in_water])
			break
	Engine.time_scale = 1.0
	await T.shot("play_%d_волна" % sd)
	G.sky.set_weather("clear", 3.0)
	T.ok(c.mates.size() == men, "команда цела: %d из %d" % [c.mates.size(), men])
	T.ok(is_instance_valid(ship) and not ship.sunk, "судно не потонуло")
	if not is_instance_valid(ship) or ship.sunk:
		return
	T.ok(ship.parts.size() > parts * 0.9, "судно цело: деталей %d из %d, вода %.2f из %.1f" % [ship.parts.size(), parts, ship.water, ship._room])
	T.ok(P.deck == ship, "игрок удержался")
	var lost := c.mates.filter(func(m: Dictionary) -> bool: return c.person(m) == null or not c._aboard(c.person(m))).size()
	T.ok(lost == 0, "за бортом %d" % lost)
	await _order("Лечь в дрейф")


func _leak() -> void:
	if not await _need_ship("brig", 8):
		return
	G.sky.set_weather("clear", 3.0)
	var at: Vector3 = load("res://tests/run_hole.gd").new()._plank(ship, true)
	T.ok(at != Vector3.INF, "доска под водой нашлась")
	if at == Vector3.INF:
		return
	Breaker.hole(ship, ship.global_transform.affine_inverse() * at, 0.3)
	await T.sec(12.0)
	var c := G.folk.fleet.of(ship)
	c.mend.refresh(true)
	print("    течь: ", c.mend.note(), ", вода %.2f из %.1f" % [ship.water, ship._room])
	T.ok(not c.mend.leaks.is_empty() or c.mend.on or ship.water > 0.05, "течь заметили")
	if not c.mend.on:
		await _order("Починить пробоины")
	Engine.time_scale = 3.0
	await T.till(func() -> bool: return not is_instance_valid(ship) or ship.sunk or c.mend.leaks.is_empty() and ship.water < ship._room * 0.02, 180.0)
	Engine.time_scale = 1.0
	T.ok(is_instance_valid(ship) and not ship.sunk, "судно не потонуло")
	if not is_instance_valid(ship) or ship.sunk:
		return
	c.mend.refresh(true)
	T.ok(ship.water < ship._room * 0.1 and c.mend.leaks.all(func(l: Dictionary) -> bool: return not Repair._gushes(l)), "заткнули и откачали: %s, вода %.2f" % [c.mend.note(), ship.water])
