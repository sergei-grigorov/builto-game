class_name Jail
extends RefCounted
## Острог: сруб с земляным полом на краю деревни. Вещи забирают и кладут у поста, стражник ходит вокруг, кормит и
## заглядывает внутрь. Сбежать можно через стену или подкопом, а кто досидит - того отпустят со всеми вещами.
## Узника не переносят: в камеру, на работу и на волю он идёт сам, стражник рядом. Куда велено идти, лежит в on.go: in - в камеру,
## out - на работу, free - за вещами и на волю, yard - ждать под присмотром, пока острог чинят. Упирается - окрик, потом удар, ушёл
## далеко - побег: см. Goad. За что взяться и кто это видел, решает Outcry, осмотр, миска и уборка - Ward, судит Trial у решётки.

const TERM := 1.5  # суток
const HALF := 2.05
const GAP := 0.055  # суток между обходами камеры
const MEALS: Array[float] = [6.0, 20.0]  # часы: кормят и поят только в камере, утром и вечером
const TOIL := Vector2(7.0, 19.5)  # с какого часа по какой работают

const OUT := Vector3(0, 0, -HALF - 1.1)  # перед дверью и сразу за ней, в осях сруба
const IN := Vector3(0, 0, -HALF + 0.75)
const NIGH := 3.0  # с такого расстояния сданного уже заводят в дверь
const UNSEEN := 60.0  # дальше этого от игрока человека можно не вести, а сразу посадить
const RISE: Array[float] = [25.0, 8.0]  # столько ждут, пока выйдет на работу: до окрика и до удара
const LAZE: Array[float] = [70.0, 40.0]  # столько терпят безделье

var on := {}  # v, at, yaw, left, look, last, ids, out, digs, go, why, open
var goad := Goad.new()  # ведут узника
var _lazy := Goad.new()  # подгоняют за работой
var _blow := false  # стражнику пора ударить
var _pause := 0.0  # сколько стоит на месте: ждут остальных
var gate := {}  # распахнутая решётка: {t, k, want, node}; пусто - закрыта и стоит в срубе
var guard: Person = null
var _second: Person = null  # напарник стражника в большом городе
var _t := 0.0
var ward := Ward.new(self)
var blaze := Blaze.new(self)  # пожар у острога
var _eyes := 0.0
var _near_t := 0.0
var _lash := false  # бездельнику пора дать тумака
var _ask := 0.0  # до следующего вопроса про топор


## Сруб без пола: стены уходят в землю, поэтому подкоп надо вести глубоко. В окнах и двери решётки, у дальней стены
## солома и лежанки, у двери голая земля.
static func hut(beds := 4) -> Array:
	var out := []
	var door := [-0.5, 0.5, 0.6, 2.6]
	var slit := [-0.45, 0.45, 1.5, 2.1]
	var w := HALF * 2.0
	out.append_array(Blueprint._move(Blueprint._wall("log", w + 0.44, 2.7, [door], 0.0), Transform3D(Basis.IDENTITY, Vector3(0, -0.6, -HALF))))
	out.append_array(Blueprint._move(Blueprint._wall("log", w + 0.44, 2.7, [], 0.0), Transform3D(Basis.IDENTITY, Vector3(0, -0.6, HALF))))
	for s: float in [-1.0, 1.0]:
		var t := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(s * HALF, -0.6, 0))
		out.append_array(Blueprint._move(Blueprint._wall("log", w + 0.44, 2.7, [slit], 0.15), t))
		out.append_array(Blueprint._move(bars(0.9, 1.45, 2.15, 4), t))
	out.append_array(Blueprint._move(bars(1.0, 0.55, 2.65, 5, true), Transform3D(Basis.IDENTITY, Vector3(0, -0.6, -HALF))))
	for i in 13:
		out.append(["log", Transform3D(Basis.IDENTITY, Vector3(0, 2.4, -HALF - 0.2 + (HALF * 2.0 + 0.4) * i / 12.0)), Vector3(w + 0.7, 0.3, 0.36), {}])
	for i in clampi(beds, 1, 4):
		var c := berth(i)
		out.append(["thatch", Transform3D(Basis(Vector3.UP, 0.1 * (i % 3 - 1)), c + Vector3(0, 0.05, 0)), Vector3(0.86, 0.1, 1.9), {}])
		out.append(["bedroll", Transform3D(Basis.IDENTITY, c + Vector3(0, 0.17, 0)), Items.get_def("bedroll").part.size, {}])
	return out


## Решётка: стойки и две поперечины. gate - дверь, у неё своё дело для рук.
static func bars(w: float, y0: float, y1: float, n: int, gate := false) -> Array:
	var out := []
	for i in n:
		out.append(["beam", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3((float(i) / (n - 1) - 0.5) * (w - 0.1), (y0 + y1) * 0.5, 0)), Vector3(y1 - y0, 0.07, 0.07), {"gate": true} if gate else {}])
	for k: float in ([0.25, 0.75] if gate else [0.5]):
		out.append(["beam", Transform3D(Basis.IDENTITY, Vector3(0, lerpf(y0, y1, k), -0.07)), Vector3(w, 0.07, 0.07), {"gate": true} if gate else {}])
	return out


## Лежанка номер i: четыре в ряд у дальней стены.
static func berth(i: int) -> Vector3:
	return Vector3((i % 4 - 1.5) * 0.92, 0, HALF - 1.2)


## Место под острог: ровное, сухое, не на чужом доме, но рядом с деревней.
static func place(v: Dictionary) -> Vector3:
	var best := Vector3.INF
	var low := 1e9
	var seen := {}
	for r: float in [13.0, 17.0, 21.0, 26.0, 32.0]:
		for i in 20:
			var p: Vector3 = v.fire + Vector3(cos(i * TAU / 20.0), 0, sin(i * TAU / 20.0)) * r
			var a := 1e9
			var b := -1e9
			for k in 9:
				var x := p.x + (k % 3 - 1) * 2.2
				var z := p.z + (k / 3 - 1) * 2.2
				var y := G.world.height(x, z)
				if G.world.water_level(x, z) > y - 1.0:
					y = 1e6
				a = minf(a, y)
				b = maxf(b, y)
			if b - a > 0.9 or (v.plots as Array).any(func(q: Array) -> bool: return G.flat(G.vec(q)).distance_to(G.flat(p)) < 7.5):
				continue
			p.y = a
			if not G.build.structure.near(p + Vector3(0, 1.2, 0), 3.6).is_empty():
				continue
			var cost := (b - a) * 20.0 + r * 0.5
			if cost < low:
				# На пне, у дерева и на валуне сруб не ставят, пока есть место почище.
				cost += 40.0 * G.flora.standing(p, HALF + 1.6, seen).size()
			if cost < low:
				low = cost
				best = p + Vector3(0, minf(0.12, b - a), 0)
	return best


## Расчистить под сруб: деревья, валуны и пни долой, пол ровный. Зовут, пока этого никто не видит, а на глазах корчует и ровняет
## стражник, см. Ward.
static func clear(t: Transform3D) -> void:
	for e: Dictionary in G.flora.standing(t.origin, HALF * 1.5 + 1.2):
		var p: Vector3 = t.affine_inverse() * (e.p as Vector3)
		if absf(p.x) > HALF + 1.2 or absf(p.z) > HALF + 1.2:
			continue
		if e.t == "stump":
			G.flora.uproot(e.id)
		else:
			G.flora.remove(e.it, 900)
	smooth(t)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			G.flora.floor_laid(t * Vector3(x * HALF, 0, z * HALF))


## Пол камеры: бугры срезать, ямки засыпать, по всей длине стен, но не дальше них.
static func smooth(t: Transform3D) -> void:
	var chunks := {}
	var parts := {}
	var y0 := t.origin.y
	for i in 81:
		var p := t * Vector3((i % 9 - 4) * 0.44, 0, (i / 9 - 4) * 0.44)
		var top := G.world.top(p.x, p.z)
		var done := []
		if top > y0 + 0.08:
			var y := y0 + 0.65
			while y < top + 0.6:
				done.append(G.world.dig(Vector3(p.x, y, p.z), 0.6, 1.0, 1.0))
				y += 0.55
		var n := 0
		while top < y0 - 0.14 and n < 24:
			done.append(G.world.pour(Vector3(p.x, top, p.z), 0.05, 2))
			top = G.world.top(p.x, p.z)
			n += 1
		for d: Dictionary in done:
			for k: Vector3i in d.chunks:
				chunks[k] = true
			for k: Vector3i in d.parts:
				parts[k] = true
	if not chunks.is_empty():
		G.terrain.refresh({"chunks": chunks.keys(), "parts": parts.keys()})
		G.build.ground_changed(t.origin, 2.5)


## Самый высокий бугор пола: [насколько выше, где в осях сруба].
func bump() -> Array:
	var t := _frame()
	var out := [0.0, Vector3.ZERO]
	for i in 49:
		var o := Vector3((i % 7 - 3) * 0.55, 0, (i / 7 - 3) * 0.55)
		var p := t * o
		var up := G.world.top(p.x, p.z) - t.origin.y
		if up > float(out[0]):
			out = [up, o]
	return out


## Взять под стражу: вещи отбирают на месте, сруб ставят, если его ещё нет, а дальше узник идёт сам. q - кто взял, он и поведёт.
## Возвращает false, если сажать негде.
func lock(v: Dictionary, q: Person = null) -> bool:
	Ages.hurry(v)
	if v.get("fire") == null or not on.is_empty():
		return false
	# Свой острог у деревни уже есть или его ставят сейчас.
	var at := G.vec(v.prison[0]) if v.has("prison") else place(v)
	if at == Vector3.INF:
		return false
	var p := G.player
	if p.vehicle:
		p.leave_vehicle()
	if p.rest != "":
		p.stand_up()
	var yaw := float(v.prison[1]) if v.has("prison") else atan2(at.x - v.fire.x, at.z - v.fire.z)
	var post := at + Basis(Vector3.UP, yaw) * Vector3(2.6, 0, -HALF - 1.8)
	var fresh := not v.has("prison")
	_shut_gate()
	v.erase("banned")  # сидит - значит, не выгнан
	on = {"v": v.id, "at": G.arr(at), "yaw": yaw, "post": G.arr(post), "fed": _meal_no(), "left": TERM * strict(v), "look": GAP / strict(v), "last": G.sky.time, "ids": [], "out": false, "things": [], "from": G.sky.day()}
	(on.things as Array).append_array(Trial.tools(v))  # инструмент отняли ещё по дороге на суд
	v.erase("tools")
	_seize()
	v.prison = [G.arr(at), yaw]
	on.mates = _round_up()
	_raise()
	_level()
	p.food = maxf(p.food, 40.0)
	p.thirst = maxf(p.thirst, 40.0)
	if fresh and G.flat(p.global_position - at).length() > 12.0:
		clear(_frame())  # место под новый сруб. В том, что уже стоит, корчует и ровняет стражник, на глазах
	if q:
		var b := Watch.new()
		b.jail = self
		b.ghost = q.brain != null and q.brain.ghost
		q.brain = b
		guard = q
		_seek = null
	if int(v.get("kills", 0)) >= DOOM or v.get("ran", false) and int(v.get("kills", 0)) > 0:
		on.doom = true
		on.left = WAIT
	else:
		on.work = 0.0
	Debt.hold(true)  # пока сидишь, срок уплаты стоит
	_call_in("arrest", false)
	G.say(Lang.t("Стражник: Пойдём. Вещи твои пока у меня. Острог ещё поправляют, подождёшь рядом. Сам иди, не заставляй подгонять") if on.go == "yard" else Lang.t("Стражник: Пойдём. Вещи твои пока у меня. Острог там, где метка, шагов %d. Сам иди, не заставляй подгонять") % roundi(G.flat(p.global_position - at).length() / 0.7), "bad")
	return true


## Оси сруба.
func _frame() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(on.yaw)), G.vec(on.at))


## Велеть идти: in - в камеру, out - на работу, free - на волю. why - почему: arrest, night, back.
func _send(to: String, why := "") -> void:
	if G.game.auto:
		print("    велено: ", on.get("go", "-"), " -> ", to, " (", why, "), узник ", (_frame().affine_inverse() * G.player.global_position).snappedf(0.1))
	on.go = to
	on.why = why
	on.erase("yard")
	if why == "fire":
		on.fire = true
		on.burnt = true
	else:
		on.erase("fire")
	if to == "in":
		on.scan = 4 if why == "yard" else 0  # перед тем как запереть, стражник обойдёт сруб
	if to == "yard":
		on.nigh = 99.0
	goad.reset()
	# Метка сразу там, куда зовут: прежняя показывала бы ещё на старое место.
	var here := G.player.global_position
	goad.point(Vector3.INF if to == "in" and inside(here) or G.flat(here - goal()).length() < 1.6 else goal(), 0.0)
	_blow = false
	_pause = 0.0
	G.player.acts.dirty = true


## В камеру. Что с ней, известно заранее: не готова - сразу к столбу, внутрь и обратно не гоняют. И посреди рабочего дня запирать
## незачем: от столба идут на работу.
func _call_in(why: String, say := true) -> void:
	_send("in", why)
	if ward.state(true) != "":
		_examined(say)
	elif _toil(G.folk.villages[on.v]):
		_send("yard", why)


## Час ли работать: день не первый, не в кандалах, суда не ждёт и поел.
func _toil(v: Dictionary) -> bool:
	var h := G.sky.hour()
	return on.has("work") and not on.has("hold") and not v.has("case") and h > TOIL.x and h < TOIL.y - 1.0 and G.sky.day() > int(on.get("from", -1)) and (not on.has("due") or on.has("bare"))


const YARD := Vector3(-2.3, 0, -HALF - 2.7)  # где держат, пока острог не готов


## Где узник ждёт под стражей: у острога, а после пожара - там, куда вывели.
func hold_at() -> Vector3:
	var v: Dictionary = G.folk.villages.get(on.get("v", ""), {})
	return G.vec(v.haven) if v.has("haven") else _frame() * YARD


## Всё в порядке, можно запирать.
func _back_in(v: Dictionary) -> void:
	on.erase("blamed")
	blaze.home(v)
	if _toil(v):
		return  # день на дворе: от столба сразу на работу, см. _yard
	_send("in", "yard")
	G.say(Lang.t("Стражник: Готово. Заходи"), "bad")


## Куда сейчас велено идти.
func goal() -> Vector3:
	if not on.has("go"):
		return Vector3.INF
	var t := _frame()
	var p := hold_at() if on.go == "yard" else t * (Vector3(0, 0, -0.5) if on.go == "in" else OUT + Vector3(0, 0, -0.9)) if on.go != "free" else G.vec(on.post)
	if on.go != "in":
		p.y = G.world.top(p.x, p.z)
	return p


## Порог: земля перед дверью бывает выше пола, а входить узнику самому.
func _level() -> void:
	var t := _frame()
	for i in 9:
		for x: float in [-0.3, 0.3]:
			var p := t * Vector3(x, 0, -HALF - 1.3 + i * 0.25)
			var n := 0
			while G.world.top(p.x, p.z) > t.origin.y + 0.22 and n < 8:
				G.terrain.dig(Vector3(p.x, G.world.top(p.x, p.z), p.z), 0.5, 0.15)
				n += 1


## Узник идёт сам. Стражник рядом: подгоняет, а сбежал - ищут.
func _walk(v: Dictionary, dt: float) -> void:
	var p := G.player
	var to := goal()
	var me := _frame().affine_inverse() * p.global_position
	if on.go == "free":
		var far := G.flat(p.global_position - to).length()
		goad.point(to if not on.has("hand") else Vector3.INF, dt)
		if far > 45.0 or far < 2.6 and ((on.things as Array).is_empty() or not is_instance_valid(guard)):
			_release(v, far < 2.6 and (on.things as Array).is_empty())
		elif far < 2.6 or on.has("hand"):
			# Стражник берёт мешок у поста, подходит и отдаёт из рук в руки. Не дошёл - мешок останется у поста.
			on.hand = float(on.get("hand", 0.0)) + dt
			_near_t = _near_t + dt if guard.global_position.distance_to(p.global_position) < 1.9 and Chase.open(guard, p.global_position) else 0.0
			if _near_t > 0.7 and float(on.hand) > 1.2:
				guard.wave()
				_release(v, true)
			elif float(on.hand) > 20.0:
				_release(v, false)
		return
	if on.go == "out" and G.sky.hour() > TOIL.y:
		# Весь день просидел: ужин вполовину, срок длиннее.
		on.half = true
		more(0.25)
		_send("in", "night")
		return
	if on.go == "out" and not on.get("open", false):
		_pause += dt
		if _pause > 25.0:
			_call_out()  # стражник застрял по дороге к двери
		return
	var there := inside(p.global_position) and me.z > -HALF + 0.55 and me.y > -0.6 if on.go == "in" else me.z < -HALF - 0.7 or not inside(p.global_position)
	goad.point(to if not there else Vector3.INF, dt)
	if on.go in ["in", "yard"] and on.get("axe", false) and (me.z > -HALF - 2.6 and absf(me.x) < 2.6 or on.go == "yard" and G.flat(p.global_position - to).length() < 3.0):
		_count(dt)
	if on.go == "in" and not there and int(on.get("scan", 0)) < 4:
		_ask -= dt
		if _ask <= 0.0:
			_ask = 2.0
			if not blaze.hot(v) and ward.state(true) != "":
				_examined()  # пока шёл, там что-то стало не так: внутрь уже не зовут
				return
	if on.go == "yard":
		if _bolt(v, dt):
			return
		_ask -= dt
		if _ask <= 0.0:
			_ask = 2.0
			var toil := _toil(v)
			if not blaze.hot(v) and ward.chore.is_empty() and (not toil or inside(p.global_position)) and ward.state(true) == "":
				if toil:
					_send("out")  # он в камере, а на дворе день: выпустят прямо на работу
				else:
					_back_in(v)  # пока шёл к столбу, хлам уже вынесли: ждать там нечего
				return
		there = G.flat(p.global_position - to).length() < 1.6
		goad.point(to if not there else Vector3.INF, dt)
	if there:
		if on.go == "out":
			_pause += dt
			if by_door(4.5) or _pause > 15.0:
				_at_work()  # топор дают из рук в руки
			return
		if on.go == "yard":
			_kept(v)
			return
		_pause += dt
		if int(on.get("scan", 0)) < 4:
			if _pause > 60.0:
				_examined()  # стражник застрял за углом: смотрит от двери
			return
		if _pause > 0.6 and (_pause > 40.0 or _all_in()) and not (is_instance_valid(guard) and inside(guard.global_position)) and (_pause > 25.0 or by_door()):
			if on.get("open", false):
				if _oust():
					return
				if ward.state(true) != "":
					_examined()
					return
				_open(false)
			elif gate.is_empty():
				_locked()  # только когда створка встала на место
			else:
				_shutting(dt)
		return
	_pause = 0.0
	if p.asleep or on.go == "in" and not on.get("open", false) and G.flat(p.global_position - _frame() * OUT).length() < 3.0:
		return  # стоит у запертой двери и ждёт, пока отопрут: подгонять не за что
	if on.go == "in" and int(on.get("scan", 0)) < 4 and G.flat(p.global_position - _frame() * OUT).length() < 5.0:
		return  # сруб ещё осматривают: постоять у двери можно
	var mild: bool = on.go == "yard" and not on.has("fire") and float(on.get("nigh", 99.0)) <= 8.0  # уже пришёл, велено только ждать
	if mild and not inside(p.global_position) and G.flat(p.global_position - to).length() < NEAR:
		return  # у двери или у столба - не всё ли равно, где стоять
	match goad.push(to, guard if is_instance_valid(guard) else null, dt, RISE if on.go == "out" else Goad.PATIENCE):
		"run":
			_flee(v)
		"call":
			G.say(Lang.t("Стражник: Выходи, кому сказано! Работа ждёт") if on.go == "out" else Lang.t("Стражник: Сюда, от огня подальше!") if on.has("fire") else Lang.t("Стражник: Сюда иди, к столбу, и стой тут") if on.go == "yard" else Lang.t("Стражник: Чего встал? Иди к острогу!"), "bad")
			_bark()
		"last":
			G.say(Lang.t("Стражник: Последний раз говорю: иди, или хуже будет"), "bad")
			_bark()
		"hit":
			if mild:
				goad.nag = 0  # стоит, а не бежит: бить не за что, окликнут снова
			else:
				_blow = true


## Стоит ли стражник у двери: сама она не открывается и не закрывается.
func by_door(far := 3.4) -> bool:
	return is_instance_valid(guard) and G.flat(guard.global_position - _frame() * OUT).length() < far


func _bark() -> void:
	if is_instance_valid(guard):
		G.snd.say(guard, "no")


## Стражник дотянулся. Кто упирается долго, тому накидывают срок.
func thrash(q: Person) -> void:
	if not goad.strike(q, Lang.t("Стражник не любит упрямых")):
		return
	_blow = false
	G.say([Lang.t("Стражник: Шевелись!"), Lang.t("Стражник: Доходит, нет?"), Lang.t("Стражник: Сам напросился")][goad.blows % 3], "bad")
	if goad.blows % 4 == 0 and not on.has("doom"):
		more(0.2)
		G.say(Lang.t("Стражник: Упрямый? Посидишь подольше"), "bad")


func _all_in() -> bool:
	for q: Variant in _cell:
		if is_instance_valid(q) and (q as Person).brain is Inmate and ((q as Person).brain as Inmate).i < 4 and not inside((q as Person).global_position):
			return false
	return not (_held.get(on.v, []) as Array).any(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Convict and ((q as Person).brain as Convict).evac and not inside((q as Person).global_position))


## Зашёл, и решётку закрыли.
func _locked() -> void:
	var why: String = on.get("why", "")
	on.erase("go")
	on.erase("why")
	goad.point(Vector3.INF, 0.0)
	on.look = GAP * (1.5 if why == "back" else 1.0) / strict(G.folk.villages[on.v])
	if on.get("tied", false):
		on.erase("tied")
		G.say(Lang.t("Стражник развязал руки через решётку"))
	if on.has("burnt"):
		on.erase("burnt")
		why = "burnt"
	match why:
		"burnt":
			G.say(Lang.t("Снова под замком. Срок прежний"), "bad")
		"arrest":
			on.from = G.sky.day()
			if on.has("doom"):
				G.say(Lang.t("Приговор - казнь, до неё %s сут. Вещи у стражника. Выкупись за материал или беги") % G.fmt(WAIT), "bad")
			else:
				G.say(Lang.t("Тебя заперли в остроге. Вещи у стражника. С утра на работу, кормят утром и вечером. Сделаешь всё или досидишь - отпустят, а можно и сбежать"), "bad")
		"yard", "return":
			G.say(Lang.t("Снова под замком"), "bad")
		"back":
			G.say(Lang.t("Снова под замком. Приговор в силе") if on.has("doom") else Lang.t("Снова под замком. Сидеть теперь дольше"), "bad")
		_:
			G.say(Lang.t("Дверь заперли. Нормы нет: ужин вполовину, срок длиннее") if on.get("half", false) else Lang.t("Дверь заперли. Норма есть, ужин в восемь"), "bad" if on.get("half", false) else "ok")


## Утро: стражник распахнул решётку и зовёт.
func _call_out() -> void:
	_open(true)
	_pause = 0.0
	goad.reset()
	G.say(Lang.t("Стражник: На работу! Выходи"), "bad")
	_bark()


## Вышел за дверь: топор в руки, и до вечера под присмотром.
func _at_work() -> void:
	on.erase("go")
	on.erase("why")
	goad.point(Vector3.INF, 0.0)
	on.day = true
	_near_t = 0.0
	_lash = false
	on.did = 0.0
	on.axe = true
	if is_instance_valid(guard):
		guard.wave()
	_lazy.reset()
	on.erase("tied")
	on.erase("yard")
	on.out = false
	# Топор помнит, чей он и на что дан: см. Outcry.
	G.player.bag.gain({"id": "axe_stone", "n": 1, "lent": on.v})
	G.say(Lang.t("Стражник: Вот топор. Норма на сегодня %d мерок, всего осталось %d. Брёвна, доски, камень. Далеко не отходи, поешь вечером") % [mini(int(norm()), ceili(need() - float(on.work))), ceili(need() - float(on.work))])


# --- решётка


## Распахнуть или закрыть дверь. Пока открыта, вместо деталей сруба висит одна створка на петлях.
func _open(yes: bool) -> void:
	if yes and gate.is_empty() and not on.get("open", false):
		ward.survey(G.folk.villages[on.v])  # выломанный прут и на петлях не появится
	on.open = yes
	if yes and gate.is_empty():
		G.build.lifting = true
		for id: int in (on.ids as Array).duplicate():
			var q: Build.Piece = G.build.parts.get(id)
			if q and q.data.has("gate"):
				(on.ids as Array).erase(id)
				G.build.remove(id)
		G.build.lifting = false
		gate = {"t": _frame(), "k": 0.0, "want": 1.0, "node": null}
	elif gate.is_empty() or float(gate.want) == (1.0 if yes else 0.0):
		return
	gate.want = 1.0 if yes else 0.0
	G.snd.at("creak2", (gate.t as Transform3D) * OUT, -4.0)


## Открыта ли дверь на деле. on.open - чего хочет стражник: створку уже толкнули, а пройти ещё можно.
func ajar() -> bool:
	return on.get("open", false) or not gate.is_empty()


func _swing(dt: float) -> void:
	if gate.is_empty():
		return
	var t: Transform3D = gate.t
	if not is_instance_valid(gate.node):
		var n := Node3D.new()
		for q: Array in bars(1.0, 0.55, 2.65, 5, true):
			var m := G.model("p_beam0" if G.has_mesh("p_beam0") else "p_beam", n)
			m.transform = Transform3D(Basis.IDENTITY, Vector3(0.5, 0, 0)) * (q[1] as Transform3D) * Transform3D(Basis.from_scale(q[2]), Vector3.ZERO)
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		G.folk.add_child(n)
		gate.node = n
	if gate.has("late"):
		gate.late = float(gate.late) - dt
		if float(gate.late) <= 0.0:
			gate.erase("late")
			gate.want = 0.0
	var was := float(gate.k)
	if float(gate.want) < was and _jam():
		return  # в проёме что-то лежит или стоит: створка дальше не идёт
	gate.k = move_toward(was, float(gate.want), dt / 0.9)
	(gate.node as Node3D).global_transform = t * Transform3D(Basis(Vector3.UP, 1.8 * smoothstep(0.0, 1.0, float(gate.k))), Vector3(-0.5, -0.6, -HALF))
	if float(gate.k) <= 0.0 and float(gate.want) <= 0.0:
		_shut_gate()


var _stay := 0.0  # сколько дверь не закрывается


## Дверь закрывают, а она не идёт. Посторонних из камеры и с порога выводят, а мешает вещь - открывают снова и убирают её.
func _shutting(dt: float) -> void:
	_oust()
	_stay = _stay + dt if gate.get("jam", false) else 0.0
	if _stay > 3.0:
		_stay = 0.0
		_open(true)


## Сосед, что помогал ловить, остался в камере или на пороге: выходит на улицу. true - кто-то ещё там.
func _oust() -> bool:
	var t := _frame()
	var back := t.affine_inverse()
	var any := false
	for q in G.folk.people:
		if not is_instance_valid(q) or q.dead or q.brain is Inmate or q.brain is Convict or q.brain is Watch or q.brain is Freed:
			any = any or is_instance_valid(q) and q.brain is Freed and inside(q.global_position)
			continue
		var p := back * q.global_position
		if absf(p.x) > HALF or p.z < -HALF - 0.6 or p.z > HALF or absf(p.y) > 1.8:
			continue
		any = true
		var b := Freed.new()
		b.home = true
		b.ghost = q.guest
		var side := t * (OUT + Vector3(-1.9, 0, -1.2))
		side.y = G.world.top(side.x, side.z)
		var way := PackedVector3Array([t * OUT, side])
		if p.z > -HALF + 0.3:
			way.insert(0, t * IN)
		b.way = Trip.walk(way)
		q._drop_steps()
		q._get_up()
		q.brain = b
	return any


## Не даёт ли что закрыть дверь: вещь, деталь или человек в проёме.
func _jam() -> bool:
	if on.is_empty():
		return false
	if Engine.get_process_frames() % 12 != 0:
		return gate.get("jam", false)
	var back := (gate.t as Transform3D).affine_inverse()
	gate.jam = ward.junk().any(func(e: Array) -> bool: return (e[1] as Vector3).z < -HALF + 0.3)
	for q: Node3D in [G.player] + G.folk.people:
		if is_instance_valid(q) and not gate.jam:
			var p := back * q.global_position
			gate.jam = absf(p.x) < 0.55 and absf(p.z + HALF) < 0.42 and absf(p.y) < 1.6
	return gate.jam


## Створка встала на место: снова детали сруба.
func _shut_gate() -> void:
	if gate.is_empty():
		return
	var t: Transform3D = gate.t
	var whose: String = on.get("v", gate.get("v", ""))
	if is_instance_valid(gate.node):
		(gate.node as Node).queue_free()
	gate = {}
	G.snd.at("creak1", t * OUT, -2.0)
	var holes: Array = Outcry.holes(G.folk.villages.get(whose, {}), true) if whose != "" else []
	for q: Array in bars(1.0, 0.55, 2.65, 5, true):
		var data := {"gate": true, "folk": 1}
		if not on.is_empty():
			data.jail = true
		var xf: Transform3D = t * Transform3D(Basis.IDENTITY, Vector3(0, -0.6, -HALF)) * (q[1] as Transform3D)
		if holes.any(func(h: Dictionary) -> bool: return h.i == q[0] and G.arr_xf(h.x).origin.distance_squared_to(xf.origin) < 0.0025):
			continue
		var id := G.build.add(q[0], xf, q[2], data, true)
		if not on.is_empty():
			(on.ids as Array).append(id)


const DOOM := 3  # столько убийств в одной деревне уже не прощают
const WAIT := 0.7  # суток от приговора до казни
const BAIL := 24.0  # мерок материала за жизнь


## Чем можно выкупиться: своё у стражника и запас лагеря. [где лежит, вещь, сколько, мерок]
func _wealth() -> Array:
	var out := []
	var left := BAIL
	for id: String in Envoy.WEIGHT:
		var w := float(Envoy.WEIGHT[id])
		var have := 0
		for st: Dictionary in on.things:
			have += int(st.n) if st.id == id else 0
		for q: Array in [["bag", have], ["camp", G.folk.squad.count(id)]]:
			var n := mini(int(q[1]), ceili(left / w - 0.001))
			if n > 0 and left > 0.01:
				out.append([q[0], id, n, n * w])
				left -= n * w
	return out


## Жизнь за материал: приговор снят, вещи вернули.
func bail() -> void:
	var v: Dictionary = G.folk.villages[on.v]
	for e: Array in _wealth():
		var n := int(e[2])
		if e[0] == "camp":
			G.folk.squad.spend({e[1]: n})
			var from: Variant = G.folk.squad.camp.get("at") if not G.folk.squad.camp.is_empty() else null
			_to_haul(v, e[1], n, from if from is Vector3 else G.vec(on.post))
			continue
		_to_haul(v, e[1], n, G.vec(on.post))
		for st: Dictionary in (on.things as Array).duplicate():
			if st.id == e[1] and n > 0:
				var k := mini(n, int(st.n))
				st.n = int(st.n) - k
				n -= k
				if int(st.n) <= 0:
					(on.things as Array).erase(st)
	v.kills = 0
	v.erase("ran")
	_free()


## Плата материалом: из рюкзака в деревенские штабеля. [вещь, сколько, мерок]
static func take_pay(v: Dictionary, pay: Array) -> void:
	for e: Array in pay:
		if G.player.bag.take(e[0], e[1]):
			_lay_down(v, e[0], e[1], G.player.look())


## Срок вышел, а выкупа нет. Самого приговора не видно: темнеет, и ты приходишь в себя дома.
func _execute() -> void:
	if on.get("over", false):
		return
	on.over = true
	var v: Dictionary = G.folk.villages[on.v]
	G.hud.fade(Lang.t("Приговор исполнен"), func() -> void:
		if on.is_empty() or G.player.dead:
			return
		v.kills = 0
		v.erase("ran")
		v.erase("wanted")
		v.rep = maxi(int(v.rep), -15)
		_end(false)
		G.player._die(Lang.t("казнён по приговору")))


## Накинуть срок. Приговорённому накидывать некуда.
func more(k: float) -> void:
	if not on.has("doom"):
		on.left = minf(3.0, float(on.left) + k)


## Отобрать всё, что при себе, и то, что лежит мешком у поста.
func _seize() -> void:
	var bag := G.player.bag
	var items: Array = on.things
	for i in Bag.SIZE:
		if not bag.slots[i].is_empty():
			items.append(bag.slots[i])
			bag.slots[i] = {}
	if not bag.left.is_empty():
		items.append(bag.left)
		bag.left = {}
	_seize_sack()
	bag.touch()


func _seize_sack() -> void:
	for s: Sack in G.game.sacks.duplicate():
		if is_instance_valid(s) and s.has_meta("jail"):
			(on.things as Array).append_array(s.items)
			G.game.sacks.erase(s)
			s.queue_free()


## Сбежал: вещи лежат мешком у поста, хватай, если успеешь.
func _lay_out() -> void:
	if (on.things as Array).is_empty():
		return
	G.game.drop_sack(G.vec(on.post), on.things)
	(G.game.sacks[-1] as Node).set_meta("jail", true)
	on.things = []


## Свободное место в камере: у двери, где голая земля.
func _bay() -> Vector3:
	return Transform3D(Basis(Vector3.UP, float(on.yaw)), G.vec(on.at)) * Vector3(0, 0.5, -0.9)


## Поставить сруб заново: лежанок столько, сколько сидит.
func _raise() -> void:
	if is_instance_valid(gate.get("node")):
		(gate.node as Node).queue_free()
	gate = {}
	on.open = false
	var at := G.vec(on.at)
	var home: Dictionary = G.folk.villages[on.v]
	(on.ids as Array).clear()
	# Сперва только считают: сруб, которого ещё не ставили, узник не крал.
	if home.has("prison") and ward.survey(home, false) < 0.5:
		ward.survey(home)
		# Стоит с прошлого раза: какой есть, такой и есть. Чего не хватает, поставят жители.
		for id in G.build.structure.near(at + Vector3(0, 1.0, 0), 4.6):
			var q: Build.Piece = G.build.parts.get(id)
			if q and q.folk > 0 and by(home, q.xf.origin, 0.4):
				q.data.jail = true
				on.ids.append(id)
		return
	home.erase("holes")
	G.build.lifting = true
	for id in G.build.structure.near(at + Vector3(0, 1.0, 0), 4.2):
		var q: Build.Piece = G.build.parts.get(id)
		# Только сам сруб: near отдаёт и длинные брёвна соседнего дома, что дотягиваются сюда концом.
		if q and q.folk > 0 and (q.data.has("jail") or by(home, q.xf.origin, 0.4)):
			G.build.remove(id)
	G.build.lifting = false
	var t := Transform3D(Basis(Vector3.UP, float(on.yaw)), at)
	for q: Array in hut(1 + (on.mates as Array).size() + (G.folk.villages[on.v].get("convicts", []) as Array).size()):
		var data: Dictionary = q[3].duplicate()
		data.folk = 1
		data.jail = true
		on.ids.append(G.build.add(q[0], t * (q[1] as Transform3D), q[2], data, true))


## У острога ли этой деревни точка: в срубе, у стены не дальше m.
static func by(v: Dictionary, p: Vector3, m: float) -> bool:
	if not v.has("prison"):
		return false
	var q := Transform3D(Basis(Vector3.UP, float(v.prison[1])), G.vec(v.prison[0])).affine_inverse() * p
	return absf(q.x) < HALF + m and absf(q.z) < HALF + m and q.y > -4.0 and q.y < 3.4


## Свои, кто был рядом: садятся вместе с игроком.
static func near_mates() -> Array:
	var out := []
	for m: Dictionary in G.folk.squad.mates:
		var q := G.folk.squad.person(m)
		if q and not m.get("away", false) and not m.get("out", false) and q.global_position.distance_to(G.player.global_position) < 45.0:
			out.append(m)
	return out


func _round_up() -> Array:
	var out := near_mates()
	_cell = []
	for m: Dictionary in out:
		var q := G.folk.squad.person(m)
		G.folk.squad._free(q)
		G.folk.squad.mates.erase(m)
		q._get_up()
		q.collision_layer = G.LAYER_BODY
		var b := Inmate.new()
		b.jail = self
		b.i = _cell.size()
		b.ghost = true
		q.brain = b  # дальше он идёт в камеру сам
		q.guest = true
		_cell.append(q)
	if not out.is_empty():
		G.say(Lang.t("Твоих людей посадили вместе с тобой: %d") % out.size(), "bad")
	return out


## Сколько всего принести: на каждого товарища своя доля, но её он носит сам.
func need() -> float:
	return roundf(QUOTA * (0.4 + 0.6 * strict(G.folk.villages.get(on.get("v", ""), {})))) + 5.0 * (on.get("mates", []) as Array).size()


var _cell: Array = []


## Товарищи в камере и на работе. Кого ещё нет на месте - ставим.
func _inmates(dt: float, d: float) -> void:
	var men: Array = on.get("mates", [])
	if men.is_empty() or d > 80.0:
		return
	for i in men.size():
		if i < _cell.size() and is_instance_valid(_cell[i]):
			continue
		var m: Dictionary = men[i]
		var v: Dictionary = G.folk.villages.get(m.village, G.folk.villages[on.v])
		var b := Inmate.new()
		b.jail = self
		b.i = i
		var q := Brain.spawn(v, int(m.index), "builder", G.vec(on.at), b, true)
		q.pname = m.name
		var walks: bool = on.get("go", "") == "in" and not inside(G.player.global_position)
		q.global_position = G.player.global_position + Vector3(1.2 + i, 0.3, 0.8) if walks else (blaze.line(G.folk.villages[on.v], 3 + i) if G.folk.villages[on.v].has("haven") else b.spot()) + Vector3(0, 0.3, 0)
		_cell.resize(maxi(_cell.size(), men.size()))
		_cell[i] = q
	if on.get("day", false):
		var was := float(on.work)
		on.work = minf(need() - 0.5, was + dt * men.size() / 75.0)
		if int(on.work) / 5 != int(was) / 5:
			G.say(Lang.t("Твои люди тоже носят. Осталось мерок: %d") % ceili(need() - float(on.work)))


## На воле товарищи этого не прощают: уходят насовсем, а дома и здесь рассказывают, с кем связались.
static func grudge(men: Array, v: Dictionary, at: Vector3, cell := []) -> void:
	if men.is_empty():
		return
	var ids := {v.id: true}
	for m: Dictionary in men:
		ids[m.village] = true
		G.folk.exodus.foes["%s:%d" % [m.village, int(m.index)]] = true
		G.folk.squad.mates.erase(m)
	for id: String in ids:
		if G.folk.villages.has(id):
			Exodus.bitter(G.folk.villages[id], "jail")
	var b := G.folk.exodus.depart(men, at, "jail")
	for i in cell.size():
		if is_instance_valid(cell[i]) and i < men.size():
			G.folk.exodus.adopt(b, cell[i], i)
	G.say(Lang.t("Твои люди: из-за тебя мы сидели. Знать тебя больше не хотим"), "bad")


func tick(dt: float) -> void:
	_warden(dt)
	blaze.tick(dt)
	_swing(dt)
	if on.is_empty():
		_hunt(dt)
		return
	var gone := clampf(G.sky.time - float(on.last), 0.0, 5.0)
	on.last = G.sky.time
	var p := G.player
	var at := G.vec(on.at)
	var d := p.global_position.distance_to(at)
	if p.dead:
		_end(false)
		return
	_calm = _calm + dt if p.ground_speed() < 0.4 else 0.0  # считают и до погони: могли схватить в тот же миг, как хватились
	var v: Dictionary = G.folk.villages[on.v]
	_inmates(dt, d)
	ward.pack()
	if on.get("open", false) and gate.is_empty():
		_open(true)  # загрузились посреди дороги
	if is_instance_valid(guard) and blaze.hot(v) and (guard.dead or not guard.brain is Watch):
		guard = null  # горит, а он бьётся с набегом или убит: отпирает другой
	if is_instance_valid(guard) and not guard.brain is Watch and not guard.dead and (G.folk.war.raid.is_empty() or guard.brain == null):
		# Отрывали от поста: набег. Вернулся - первым делом смотрит дверь и сидельца.
		guard = null
		if not on.has("go") and not on.has("nab"):
			on.look = 0.0
	if is_instance_valid(guard) and guard.inbound != Vector3.INF and guard.brain is Watch:
		# Звали туда, где узник стоял тогда. Он уже у двери или рядом - старое место ни к чему.
		var door := at + Basis(Vector3.UP, float(on.yaw)) * OUT
		if guard.global_position.distance_to(p.global_position) < 14.0 or p.global_position.distance_to(door) < 9.0:
			guard.inbound = Vector3.INF
			guard.brain.bound = Vector3.INF
	if is_instance_valid(_second) and not _second.brain is Watch and (G.folk.war.raid.is_empty() or _second.brain == null):
		_second = null
	if (guard == null or not is_instance_valid(guard)) and (d < 80.0 or on.has("go") or on.has("nab")):
		var b := Watch.new()
		b.jail = self
		var by_: bool = on.get("go", "") == "in" and d > 12.0
		guard = recruit(v, 60, b, p.global_position + p.look().cross(Vector3.UP) * 2.5 if by_ else G.vec(on.post))
	if strict(v) > 2.0 and (_second == null or not is_instance_valid(_second)) and d < 80.0:
		# В большом городе стражников двое: второй ходит навстречу первому.
		var b := Watch.new()
		b.jail = self
		b.second = true
		b._a = PI
		_second = recruit(v, 62, b, G.vec(on.post) + Vector3(1.0, 0, 1.0))
	if on.has("hold"):
		on.hold = float(on.hold) - gone
		if float(on.hold) <= 0.0:
			on.erase("hold")
			on.erase("irons")
			G.say(Lang.t("Стражник: Кандалы долой. С утра снова на работу"), "ok")
	if on.has("nab"):
		_nabbing(v, d, dt)
		return
	if blaze.due(v):
		if p.rest != "":
			p.stand_up()
		_send("yard", "fire")
	if v.has("case") and d < 9.0:
		G.folk.trial.at_bars(v)
	if on.has("go"):
		_walk(v, dt)
		return
	if int(on.get("fed", -1)) < _meal_no() and not on.has("due") and not on.out and not on.get("day", false):
		on.due = true
	if not on.out:
		ward.serve(dt)
	if on.has("yard"):
		on.left = maxf(0.0, float(on.left) - gone)
		_yard(v, dt)
		return
	if on.out:
		on.look = float(on.look) - gone
		_slip(v, d, dt)
		return
	if on.has("work") and not on.has("hold") and not v.has("case") and _shift(v, d, dt):
		return
	on.left = float(on.left) - gone
	on.look = float(on.look) - gone
	if not inside(p.global_position):
		if ajar() or not ward.breach():
			# Дверь открыл стражник: зашёл зарыть, забить, вынести. Шагнуть наружу - не побег, постоит у столба. И пока створку
			# только закрывают, она открыта. А побег через стену - это когда стена или пол вскрыты.
			_send("yard", on.get("why", ""))
			on.nigh = 0.0  # только что вышел из камеры
			G.say(Lang.t("Стражник: Далеко не уходи. Стой у столба, пока не кончу"), "bad")
			return
		on.out = true
		on.wall = true
		_lay_out()
		G.say(Lang.t("Ты снаружи! Вещи лежат у поста, но стражник рядом"), "ok")
		_eyes = 0.0
		return
	_t -= dt
	if _t < 0.0:
		_t = 60.0
		G.say((Lang.t("До казни: %s сут.") if on.has("doom") else Lang.t("До свободы: %s сут.")) % G.fmt(snappedf(maxf(0.0, float(on.left)), 0.1)), "bad" if on.has("doom") else "")
	if float(on.left) <= 0.0:
		if on.has("doom"):
			_execute()
		else:
			_free()


# --- взять, вернуть, держать


## Услышал шорох: идёт посмотреть, но не сломя голову.
func alert() -> void:
	if is_instance_valid(guard) and guard.brain is Watch and not on.has("nab") and not on.has("go"):
		(guard.brain as Watch).heard()


## Брать: отнять инструмент, связать, вести назад. Зовёт Outcry, когда окрика не послушался или попался на побеге.
func nab(why: String) -> void:
	if on.is_empty() or on.has("nab") or why == "flee" and _back():
		return
	on.nab = {"why": why, "t": 0.0}
	on.day = false
	on.erase("go")
	on.erase("yard")
	goad.point(Vector3.INF, 0.0)
	ward.stop()
	for q: Variant in [guard, _second]:
		if is_instance_valid(q) and (q as Person).brain is Watch:
			(q as Person).brain._start(false)
	_bark()
	G.say({"flee": Lang.t("Стражник: Сбежал! Держи его!"), "breakout": Lang.t("Стражник: Острог ломает! Держи его!")}.get(why, Lang.t("Стражник: Ну всё, хватит. Держи его, братцы!")), "bad")


func _nabbing(v: Dictionary, d: float, dt: float) -> void:
	on.nab.t = float(on.nab.t) + dt
	if on.nab.why == "flee" and _back():
		_home()
		return
	if d > 170.0 or float(on.nab.t) > 240.0:
		_flee(v)


var _calm := 0.0  # сколько беглец стоит и не бежит


## Там ли он, где ему быть: в камере или у столба, где велели ждать.
func _back() -> bool:
	var me := G.player.global_position
	var q := _frame().affine_inverse() * me
	return absf(q.x) < HALF - 0.1 and absf(q.z) < HALF - 0.1 and q.y > -0.7 and q.y < 2.2 or not on.has("wall") and G.flat(me - hold_at()).length() < 2.6


## Вернулся сам. Не заметили - и говорить не о чем, а подняли тревогу - она снята: без побоев, без срока и без худой славы. Стену
## он всё-таки ломал - за стену и спросят, см. _examined.
func _home() -> void:
	var known := on.has("nab")
	var wall := on.has("wall")
	on.erase("nab")
	on.erase("wall")
	on.out = false
	G.folk.outcry.case = {}
	if wall and not known:
		_seize_sack()
		return
	_seize()
	on.day = false
	on.tied = true
	_call_in("back" if wall else "return", false)
	G.say(Lang.t("Стражник: Вернулся? То-то. Стой, где велено, и ни шагу") if known else Lang.t("Стражник: Где ходишь? Стой, где велено"), "bad")
	_bark()


## Отошёл от столба. Шаг в сторону - окрик, и есть время вернуться. Не послушался и ушёл далеко или скрылся с глаз - тогда побег.
func _bolt(v: Dictionary, dt: float) -> bool:
	var p := G.player
	var far := G.flat(p.global_position - hold_at()).length()
	on.nigh = minf(float(on.get("nigh", 99.0)), far)
	if float(on.nigh) > 8.0 or on.has("fire") and blaze.hot(v) or p.asleep:
		return false  # ещё не дошёл сюда в первый раз
	if far < NEAR or inside(p.global_position):
		_away = 0.0
		_lost = 0.0
		return false
	if _away <= 0.0:
		G.say(Lang.t("Стражник: Эй, куда? А ну назад, к столбу!"), "bad")
		_bark()
	_away += dt
	_eyes -= dt
	if _eyes <= 0.0:
		_eyes = 0.5
		if is_instance_valid(guard) and Chase.open(guard, p.global_position) and G.flat(guard.global_position - p.global_position).length() < 24.0:
			_lost = 0.0
		elif not (is_instance_valid(guard) and inside(guard.global_position)):
			_lost += 0.5  # пока стражник сам в срубе, узник не прячется: тот на него и не смотрел
	if _away < HEED or far < AWAY and _lost < HIDE:
		return false
	_away = 0.0
	_lost = 0.0
	on.erase("go")
	on.erase("wall")
	on.out = true
	on.look = GAP
	_eyes = 0.0
	goad.point(Vector3.INF, 0.0)
	return true


const NEAR := 7.5  # дальше этого от столба - уже окрик: дверь и порог ближе
const AWAY := 16.0  # дальше этого и не слушается - побег
const HEED := 6.0  # столько дают, чтобы повернуть назад
const HIDE := 8.0  # столько не видно - скрылся
var _away := 0.0
var _lost := 0.0


## Догнали: инструмент отобран, руки связаны, назад идёт сам.
func nabbed(q: Person) -> void:
	if not on.has("nab"):
		return
	var v: Dictionary = G.folk.villages[on.v]
	var why: String = on.nab.why
	on.erase("nab")
	if G.player.vehicle:
		G.player.leave_vehicle()
	if G.player.rest != "":
		G.player.stand_up()
	if G.hud.is_open():
		G.hud.close()
	var had := Outcry.disarm()
	_seize()
	if had.any(func(st: Dictionary) -> bool: return st.id == "axe_stone"):
		on.erase("axe")
		on.erase("short")
	for st: Dictionary in had:
		if not st.has("lent"):
			(on.things as Array).append(st)
	on.things = (on.things as Array).filter(func(st: Dictionary) -> bool: return not st.has("lent"))
	# Стоит и не бежит - бить не за что. А кто успел вернуться, тот и не беглец.
	if why != "flee" or _calm < 1.0 and not _back():
		q._work = 0.0
		beat(minf(9.0, maxf(0.0, G.player.health - Goad.LEAST)))
	if (on.out or why == "flee") and not _back():
		more(0.7)
		v.rep = int(v.rep) - 3
	on.out = false
	on.erase("wall")
	on.tied = true
	_call_in("back", false)
	G.say(Lang.t("%s: Поймал! Инструмент сюда, руки давай. Назад, и живо") % (Lang.t("Стражник") if q.brain is Watch else q.pname), "bad")
	G.player.acts.dirty = true


## Искали и не нашли.
func slipped() -> void:
	G.say(Lang.t("Стражник: Ушёл, чтоб его! Ничего, сам объявится"), "bad")
	_flee(G.folk.villages[on.v])


## Выбрался, но этого ещё не видели. Заметит, кто увидит, или стражник на ближайшем обходе.
func _slip(v: Dictionary, d: float, dt: float) -> void:
	if _back():
		_home()
		return
	_eyes -= dt
	if _eyes <= 0.0:
		_eyes = 0.5
		var men: Array = G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and is_same((q as Person).village, v) and not (q as Person).kid and not (q as Person).dead and (q as Person).state != "sleep" and not (q as Person).brain is Inmate and not (q as Person).brain is Convict)
		var q := G.folk.culprit.witness(men, 24.0)
		if q == null:
			for o: Person in men:
				if o.brain is Watch and Chase.hears(o, 4.0):
					q = o
		if q:
			G.folk.outcry.deed("flee", G.player.global_position)
			alarm(v)
			return
	if d > 110.0:
		_flee(v)


## Тревога: пустая камера или увидели беглеца. seen - где искать, знают.
func alarm(v: Dictionary, seen := true) -> void:
	nab("flee")
	if not on.has("nab"):
		return
	on.nab.blind = not seen
	for q: Variant in [guard, _second]:
		if is_instance_valid(q) and (q as Person).brain is Watch:
			(q as Person).brain._start(not seen)
	if seen:
		G.folk.outcry.call_help(v, [] as Array[Person])


## Осмотрел сруб снаружи и внутри. Вечером за расшатанное и вынутое спросят с узника: он тут жил.
func _examined(say := true) -> void:
	on.scan = 4
	var v: Dictionary = G.folk.villages[on.v]
	var st := ward.state(true)
	var his: bool = on.get("why", "") in ["night", "back"] and not on.has("blamed") and not v.has("haven") and not on.has("burnt")
	if st == "":
		return
	if G.game.auto:
		print("    осмотр: ", st, ", дыр ", Outcry.holes(v, true).map(func(h: Dictionary) -> Array: return [h.i, h.s]).slice(0, 4), ", лишнее ", ward.junk().slice(0, 3).map(func(e: Array) -> String: return "%s %s %s" % [(e[0] as LooseItem).st if e[0] is LooseItem else (e[0] as Build.Piece).item if e[0] is Build.Piece else e[0], (e[1] as Vector3).snappedf(0.1), "чужое" if e[0] is Node and (e[0] as Node).has_meta("own") else ""]), ", рыто ", v.get("dug", []), " яма ", hole(), ", расшатано ", broken(), " из ", (on.ids as Array).size())
	if his and st in ["hole", "pit", "shake"]:
		on.blamed = true
		more(0.3)
		if st == "hole":
			_accuse(v)
		G.say({"hole": Lang.t("Стражник: А бревно где? Стену мне разобрал? Ответишь"), "pit": Lang.t("Стражник: Подкоп рыл? Сейчас зароем, а ты посидишь подольше"), "shake": Lang.t("Стражник: Бревно расшатал? Думал, не замечу?")}[st], "bad")
		if on.get("why", "") == "night" and is_instance_valid(guard) and guard.global_position.distance_to(G.player.global_position) < 2.6:
			beat(8.0)  # пойманному уже досталось
	_send("yard", on.get("why", ""))
	if not say:
		return
	G.say({"hole": Lang.t("Стражник: Туда тебя сажать нельзя, дыра. Подождёшь тут, пока чинят"), "junk": Lang.t("Стражник: Там хлам навален. Подожди тут, вынесем"), "root": Lang.t("Стражник: Там пень да камни торчат. Подожди тут, выкорчуем"), "rough": Lang.t("Стражник: Пол там буграми. Подожди тут, срежем")}.get(st, Lang.t("Стражник: Постой тут, пока поправлю")), "bad")


## Взлом острога - отдельное дело: его разберёт суд, см. Trial.at_bars.
func _accuse(v: Dictionary) -> void:
	if v.has("case") and v.case.k == "breakout":
		return
	G.folk.gossip._calm.erase(str(v.id) + "breakout")
	G.folk.gossip.bad(v, "breakout", 12, false, {"hard": true, "saw": guard.index if is_instance_valid(guard) else -1, "proof": 0.9, "at": G.vec(on.at), "parts": maxi(1, Outcry.holes(v, true).size()), "cost": 6.0})


## Пришёл, где велено ждать: руки связаны, рядом стража.
func _kept(_v: Dictionary) -> void:
	on.erase("go")
	on.yard = true
	on.tied = true
	goad.reset()
	goad.point(Vector3.INF, 0.0)
	G.player.acts.dirty = true


func _yard(v: Dictionary, dt: float) -> void:
	var p := G.player
	var to := hold_at()
	var far := G.flat(p.global_position - to).length()
	if far > 4.5 and not p.asleep:
		# Отошёл - зовут назад, а не ловят. Побег начинается дальше, см. _bolt.
		_send("yard", on.get("why", ""))
		on.nigh = 0.0  # здесь он уже был
		G.say(Lang.t("Стражник: Рано ещё внутрь. Выйди к столбу") if inside(p.global_position) else Lang.t("Стражник: Далеко не уходи. К столбу, и стой тут"), "bad")
		_bark()
		return
	if float(on.left) <= 0.0:
		if on.has("doom"):
			_execute()
		else:
			_free()
		return
	if not blaze.hot(v) and not p.asleep and _toil(v):
		_at_work()
		return
	_ask -= dt
	if _ask <= 0.0:
		_ask = 2.0
		if not blaze.hot(v) and ward.chore.is_empty() and p.rest == "" and ward.state(true) == "":
			_back_in(v)


## Топор сдают у двери. Нет его при узнике - спрашивают, ищут вокруг, а не нашли - запомнят.
func _count(dt: float) -> void:
	var bag := G.player.bag
	_near_t += dt
	if not (is_instance_valid(guard) and guard.global_position.distance_to(G.player.global_position) < 4.0) and _near_t < 15.0:
		return
	if bag.count("axe_stone") > 0:
		Outcry.disarm()
		on.erase("axe")
		on.erase("short")
		G.say(Lang.t("Стражник забрал топор"))
		return
	if not on.has("short"):
		on.short = 0.0
		G.say(Lang.t("Стражник: Топор где? Давал один, один и вернёшь"), "bad")
		_bark()
	var was := float(on.short)
	on.short = was + dt
	if was < 9.0 and float(on.short) >= 9.0:
		on.erase("axe")
		more(0.2)
		G.say(Lang.t("Стражник: Нет топора? Ладно. Найду - пеняй на себя"), "bad")


## Суд у решётки решил: сидеть дольше, а за взлом - в кандалах и без работы, пока не пройдёт первая часть.
func sentence(days: float, irons: bool) -> void:
	if on.is_empty() or on.has("doom"):
		return
	on.left = minf(6.0, float(on.left) + days)
	if irons:
		on.irons = true
		on.hold = maxf(float(on.get("hold", 0.0)), days)
		on.day = false
		if on.get("go", "") == "out":
			_send("in", "back")  # уже звали на работу: теперь не пойдёт
		G.snd.at("anvil1", G.player.global_position, -8.0)
	G.player.acts.dirty = true


## Связаны ли руки.
func bound() -> bool:
	return not on.is_empty() and on.get("tied", false)


## Кандалы и верёвка: шаг короче, не бегут и не прыгают.
func curb(p: Player) -> void:
	if not on.is_empty() and (on.get("tied", false) or on.has("irons")):
		p.want_jump = false
		p.want_run = false


func drag() -> float:
	return 1.0 if on.is_empty() else 0.6 if on.has("irons") else 0.85 if on.get("tied", false) else 1.0


## Что может узник, кроме обычного. true - больше ничего: руки связаны.
func options(a: Acts) -> bool:
	if on.is_empty():
		return false
	if ward.by_bowl():
		if not on.bowl.has("ate"):
			a.list.append(Acts.act(Lang.t("Есть кашу"), "stew", "", 0.0, ward.eat))
		if not on.bowl.has("drank"):
			a.list.append(Acts.act(Lang.t("Пить воду"), "tea_cup", "", 0.0, ward.drink))
	if on.get("tied", false):
		a.label = Lang.t("Руки связаны")
		var p := G.player
		if on.has("yard"):
			a.label += ". " + Lang.t("Ждёшь, пока острог починят")
			if p.rest == "":
				a.list.append(Acts.act(Lang.t("Лечь"), "bedroll", "", 0.0, func() -> void: p.settle("lie", p.global_position)))
			else:
				a.list.append(Acts.act(Lang.t("Поспать"), "bed", "", 0.0, func() -> void: G.game.sleep(null)))
				a.list.append(Acts.act(Lang.t("Встать"), "@up", "", 0.0, p.stand_up))
		return true
	if on.has("irons") and not p_hand().is_empty() and Outcry._tool(p_hand()):
		a.label = Lang.t("В кандалах не размахнуться")
		return true
	return false


static func p_hand() -> Dictionary:
	return G.player.bag.hand()


## Кто-нибудь на службу у острога.
static func recruit(v: Dictionary, i: int, b: Brain, at: Vector3) -> Person:
	return Brain.spawn(v, i, "hunter", at, b)  # на виду сам выйдет из дома или из-за стены: см. Comings


const RANSOM := 8.0  # мерок материала за сидельца
static var CRIMES: Array = Lang.deep(["за кражу", "за драку", "за поджог сарая", "за долги", "за пьяный погром"])

var _tend := 0.0
var _held := {}  # деревня -> люди в камере, последним стражник


## Свои сидельцы у деревень: кого посадили, кого пора выпустить, и люди в срубе, пока игрок рядом.
func _warden(dt: float) -> void:
	_tend -= dt
	if _tend > 0.0:
		return
	_tend = 3.0
	for id: String in _held.keys():
		if not G.folk._live.has(id):
			for q: Variant in _held[id]:
				if is_instance_valid(q):
					(q as Person).depart()
			_held.erase(id)
	for id: String in G.folk._live:
		var v: Dictionary = G.folk.villages[id]
		if not v.has("prison"):
			continue
		var list: Array = v.get_or_add("convicts", [])
		for c: Dictionary in list.duplicate():
			if G.sky.time > float(c.t):
				list.erase(c)
				freed(v, c)
		if G.sky.time > float(v.get("court", 0.0)) and int(v.pop) >= 6:
			v.court = G.sky.time + 0.7
			if list.size() < 3 and G.rng.randf() < 0.6 and not v.has("holes"):
				convict(v)
		_man(v, list)
	for id: String in G.folk._live:
		if (G.folk.villages[id] as Dictionary).has("haul"):
			_haul_on(G.folk.villages[id])
	_thieves()


## Отсидел: снова житель. Чужой, которого сюда сдал отряд, тоже остаётся здесь.
static func freed(v: Dictionary, c: Dictionary) -> void:
	if c.has("mate"):
		Foray.let_out(Foray._key(c))  # человек из отряда игрока: ему есть куда возвращаться
		return
	var m := {"village": c.get("from", v.id), "index": int(c.index), "name": c.get("name", "")}
	if c.has("who"):
		m.who = c.who
	Kin.enter(v, m)


## Посадить кого-то из местных: он настоящий, в деревне на него меньше, пока не выйдет.
static func convict(v: Dictionary) -> Dictionary:
	var some := Kin.pick(v, 3, true)
	var i := some[G.rng.randi() % some.size()] if not some.is_empty() else 70 + G.rng.randi() % 400
	var c := {"index": i, "name": Elder.name_at(v, i), "why": G.rng.randi() % CRIMES.size(), "t": G.sky.time + G.rng.randf_range(1.0, 2.5)}
	var q := Kin.body(v, i)
	if q and (q.brain != null or q.guest) and not Rim.unseen(q.global_position):
		return {}  # занят, а на глазах люди не пропадают: в другой раз
	c.who = Kin.leave(v, i)
	(v.get_or_add("convicts", []) as Array).append(c)
	if q and not q.guest and q.brain == null and v.has("prison"):
		q._drop_steps()
		G.folk.jail.admit(v, c, q)
	elif q:
		q.depart()
	if v.get("seen", false) and G.folk._live.has(v.id):
		G.say(Lang.t("%s: в острог посадили своего, %s") % [v.name, CRIMES[c.why]])
	return c


func _man(v: Dictionary, list: Array) -> void:
	var men: Array = _held.get_or_add(v.id, [])
	for q: Variant in men.duplicate():
		if not is_instance_valid(q) or q.brain is Convict and not (q.brain as Convict).c in list or not q.brain is Convict and (not q.brain is Keeper or list.is_empty()):
			men.erase(q)
			if is_instance_valid(q) and q.brain is Convict:
				_walk_out(v, q, Callable())  # отсидел: выходит в дверь
			elif is_instance_valid(q) and q.brain is Keeper:
				q.brain.done = true
	if not (v.queue as Array).is_empty() and v.done[-1] == "jail" or list.is_empty():
		return
	var mine: bool = not on.is_empty() and on.v == v.id
	var t := Transform3D(Basis(Vector3.UP, float(v.prison[1])), G.vec(v.prison[0]))
	for k in list.size():
		var c: Dictionary = list[k]
		if men.any(func(q: Variant) -> bool: return is_instance_valid(q) and q.brain is Convict and is_same((q.brain as Convict).c, c)):
			continue
		var b := Convict.new()
		b.c = c
		b.v = v
		b.jail = self
		b.at = t * (berth(3 - k) + Vector3(0, 0.25, 0))
		var where := b.at if not v.has("haven") else blaze.line(v, k)
		if not Rim.hidden(where):
			continue  # заглядывает внутрь: сядет, когда отвернутся
		var q := Brain.spawn(G.folk.villages.get(c.get("from", v.id), v), int(c.index), "builder", where, b, true)
		if c.has("name"):
			q.pname = c.name
		q.global_position = where
		b.evac = v.has("haven")
		men.append(q)
	if not mine and not men.any(func(q: Person) -> bool: return q.brain is Keeper):
		var b := Keeper.new()
		b.jail = self
		b.post = t * Vector3(1.6, 0, -HALF - 1.6)
		men.append(recruit(v, 60, b, b.post))


## Своего сдали страже: до ворот идёт сам, там его заводят внутрь, и дальше он сидит вместе со здешними. Далеко и никто не видит - просто
## окажется в срубе, см. _man.
func admit(v: Dictionary, rec: Dictionary, q: Person) -> void:
	var men: Array = _held.get_or_add(v.id, [])
	var t := Transform3D(Basis(Vector3.UP, float(v.prison[1])), G.vec(v.prison[0]))
	var gate := t * Vector3(0, 0.1, -HALF - 0.9)
	if G.flat(q.global_position - gate).length() > NIGH and G.flat(q.global_position - G.player.global_position).length() > UNSEEN:
		q.depart()
		return
	var b := Convict.new()
	b.c = rec
	b.v = v
	b.jail = self
	b.gate = gate
	b.inside = t * Vector3(0, 0.15, -HALF + 0.8)
	b.at = t * (berth(clampi(4 - (v.convicts as Array).size(), 0, 3)) + Vector3(0, 0.25, 0))
	q.brain = b
	q.guest = true
	men.append(q)


## Забрать сидельца в отряд. at - где он окажется.
func take(v: Dictionary, c: Dictionary, at: Vector3) -> void:
	if c.has("mate"):
		Foray.let_out(Foray._key(c))
		return
	(v.convicts as Array).erase(c)
	var q: Person = null
	for o: Variant in _held.get(v.id, []):
		if is_instance_valid(o) and o.brain is Convict and is_same((o.brain as Convict).c, c):
			q = o
			(_held[v.id] as Array).erase(o)
			break
	if q == null:
		q = Brain.spawn(v, int(c.index), "builder", at, Brain.new())
		_enlist(v, c, q)
		return
	_walk_out(v, q, _enlist.bind(v, c, q))


func _enlist(v: Dictionary, c: Dictionary, q: Person) -> void:
	q.brain = null
	q._get_up()
	q.collision_layer = G.LAYER_BODY
	G.folk.squad.hire(q, c)
	var m: Dictionary = G.folk.squad.mates[-1]
	m.thief = true
	m.barred = v.id


## Выпустить из камеры своими ногами: через дверь на улицу, а там - по делам.
func _walk_out(v: Dictionary, q: Person, fn: Callable) -> void:
	var b := Freed.new()
	b.fn = fn
	b.ghost = true
	q._get_up()
	if v.has("prison"):
		var t := Transform3D(Basis(Vector3.UP, float(v.prison[1])), G.vec(v.prison[0]))
		if by(v, q.global_position, 0.2):
			b.way = Trip.walk(PackedVector3Array([t * IN, t * OUT, t * (OUT + Vector3(0.6, 0, -1.4))]))
			G.snd.at("creak2", t * OUT, -6.0)
	q.brain = b


## Бывшие сидельцы в чужой деревне тащат припасы, а спрашивают с игрока.
func _thieves() -> void:
	var v := G.folk.at(G.player.global_position, 45.0)
	if v.is_empty() or not G.folk._live.has(v.id):
		return
	for m: Dictionary in G.folk.squad.mates:
		if not m.has("thief") or m.barred == v.id or G.sky.time < float(m.get("itch", 0.0)):
			continue
		if not m.has("itch"):
			m.itch = G.sky.time + G.rng.randf_range(0.08, 0.3)
			continue
		m.itch = G.sky.time + G.rng.randf_range(0.4, 1.2)
		var q := G.folk.squad.person(m)
		if q == null or q.global_position.distance_to(v.p) > 60.0 or Larder.food(v) < 3.0 or G.rng.randf() < 0.4:
			continue
		_filch(v, m, q)


## Идёт к котлу деревни, берёт хлеб и несёт игроку. Спросят, если кто-то из местных это видел.
func _filch(v: Dictionary, m: Dictionary, q: Person) -> bool:
	var s := G.folk.squad
	if str(m.job) != "follow" or not q._steps.is_empty() or q._lying or q.state == "sleep" or not q.brain is Mate or s.sea and not (q.brain as Mate).shore:
		return false
	var pot: Vector3 = v.fire
	q._steps.assign([{"gift": true, "go": pot, "r": 2.2, "do": "drop", "t": 1.4, "face": pot, "carry": "", "wait": 40.0, "fn": func() -> void:
		if q.global_position.distance_to(pot) > 4.0 or Larder.food(v) < 2.0:
			return  # не дошёл или брать уже нечего
		Larder.add(v, -2.0)
		s.gifts.append({"who": m.name, "st": {"id": "bread", "n": 2}})
		if _spotted(v, q):
			G.say(Lang.t("%s стащил припасы в деревне %s. Спросят с тебя") % [m.name, v.name], "bad")
			G.folk.gossip.bad(v, "steal", 5)
		else:
			G.say(Lang.t("%s стащил припасы в деревне %s, и никто не видел") % [m.name, v.name])}])
	q._on = false
	q._left = 0.0
	return true


## Видит ли кто-то из местных этого человека: не спит, рядом, лицом к нему и не через стену.
static func _spotted(v: Dictionary, q: Person) -> bool:
	for o in G.folk.people:
		if not is_instance_valid(o) or o == q or o.dead or not is_same(o.village, v) or o.brain is Mate or o.state == "sleep" or o._lying:
			continue
		var d := (q.global_position - o.global_position) * Vector3(1, 0, 1)
		if d.length() > (7.0 if G.sky.is_night() else 15.0):
			continue
		if d.length() > 2.2 and Vector3(-sin(o._yaw), 0, -cos(o._yaw)).dot(d.normalized()) < 0.05:
			continue
		if G.ray(o.global_position + Vector3(0, 1.5, 0), q.global_position + Vector3(0, 1.2, 0), G.LAYER_TERRAIN | G.LAYER_BUILD).is_empty():
			return true
	return false


## Чем заплатить за сидельца: брёвна, доски, камень.
static func ransom() -> Array:
	var out := []
	var left := RANSOM
	for id: String in Envoy.WEIGHT:
		var w := float(Envoy.WEIGHT[id])
		var n := mini(G.player.bag.count(id), ceili(left / w - 0.001))
		if n > 0 and left > 0.01:
			out.append([id, n, n * w])
			left -= n * w
	return out if left <= 0.01 else []


const QUOTA := 12.0  # мерок материала: одно бревно - одна

var _catch := 0.0
var _seek: Person = null


## За убийство и поджог, если о них знают, в деревне берут под стражу.
func _hunt(dt: float) -> void:
	_catch -= dt
	if _catch > 0.0:
		return
	_catch = 2.0
	var p := G.player
	if p.dead or p.vehicle or is_instance_valid(_seek):
		return
	for k: String in G.folk._live:
		var v: Dictionary = G.folk.villages[k]
		_recall(v)
		if v.has("banned") and not v.has("wanted"):
			_bar(v)
			if is_instance_valid(_seek):
				return
		if not v.has("wanted") or int(v.pop) < 4 or v.get("fire") == null or G.sky.time < float(v.get("catch", 0.0)):
			continue
		if G.flat(v.p).distance_to(G.flat(p.global_position)) > 48.0:
			continue
		v.catch = G.sky.time + 0.12
		var b := Taker.new()
		b.jail = self
		_seek = recruit(v, 60, b, v.fire + Vector3(2.0, 0, 2.0))
		_seek.inbound = Vector3.INF  # идёт брать, а не сперва шагом к костру: от дальнего дома это была лишняя минута
		G.say(Lang.t("%s: стражник идёт тебя брать. Сдавайся или уноси ноги") % v.name, "bad")
		return


## Острог достроили, а старые кражи и драки ещё помнят - своей деревни или из чужих рассказов: теперь за них сажают.
## Отмыться можно делами: доброе имя снова выше CLEAN - и старое забыто. За отсиженное второй раз не берут.
func _recall(v: Dictionary) -> void:
	if v.get("petty", false) and int(v.rep) >= CLEAN:
		v.erase("petty")
		v.erase("wanted")
		G.say(Lang.t("%s: старое забыто, тебя больше не ищут") % v.name, "ok")
	# Выгнан - уже наказан: за то же самое следом не ловят, у околицы встречает человек, см. _bar.
	if v.has("wanted") or v.has("banned") or not v.has("prison") or not (v.queue as Array).is_empty() or int(v.rep) >= (0 if v.get("city", false) else -6):
		return
	if G.folk.gossip.sins(v).is_empty():
		return
	v.wanted = G.sky.time
	v.petty = true
	v.catch = G.sky.time + 0.08
	G.say(Lang.t("%s: здесь теперь есть острог, а про твои дела помнят. Отмойся добром или держись подальше") % v.name, "bad")


## Насколько здесь строго: в деревне 1, в городке 1.6, в большом городе 2.4.
static func strict(v: Dictionary) -> float:
	return 2.4 if v.get("city", false) else 1.6 if v.get("town", false) else 1.0


const BAN := -12  # с такой славой за воровство, драку и ломку выгоняют
const CLEAN := 5  # с таким именем старое забывают


## Проступок при дурной славе: в деревню больше не пускают.
static func ban(v: Dictionary) -> void:
	if not G.folk.jail.on.is_empty() and G.folk.jail.on.v == v.id:
		return  # сидит у них же: выгонять некого
	if v.get("city", false) and int(v.rep) < 0 and not v.has("wanted"):
		v.wanted = G.sky.time  # в большом городе за кражу и драку не выгоняют, а сажают
		G.say(Lang.t("%s: здесь за такое сажают") % v.name, "bad")
		return
	if int(v.rep) <= BAN + (6 if v.get("town", false) else 0) and not v.has("banned"):
		v.banned = G.sky.time
		G.say(Lang.t("%s: убирайся и без даров не возвращайся!") % v.name, "bad")


## Изгнанного у околицы встречает человек: с дарами пустит, без даров вытолкает.
func _bar(v: Dictionary) -> void:
	# Изгнал суд, а имя ещё доброе: сутки приговор всё равно держится, иначе прощали бы, пока провожают.
	if int(v.rep) >= 0 and G.sky.time - float(v.banned) > 1.0:
		v.erase("banned")
		v.erase("pass")
		G.say(Lang.t("%s: ладно, кто старое помянет... Приходи когда хочешь") % v.name, "ok")
		return
	var d := G.flat(v.p).distance_to(G.flat(G.player.global_position))
	if d > 36.0 or G.sky.time < float(v.get("pass", 0.0)) or int(v.pop) < 3 or v.get("fire") == null or not G.folk.trial.now.is_empty():
		return
	var b := Usher.new()
	b.jail = self
	_seek = recruit(v, 61, b, v.fire + Vector3(-2.0, 0, 2.0))


## Дары: [вещь, сколько, насколько теплеет].
static func gifts() -> Array:
	var bag := G.player.bag
	var out := []
	for s in bag.slots:
		if s.is_empty() or out.any(func(q: Array) -> bool: return q[0] == s.id):
			continue
		var one := float(Folk.price(s.id))
		if s.id == "coin":
			one = 1.0
		if one <= 0.0 or bag.count(s.id) * one < 8.0 or Items.get_def(s.id).has("tool"):
			continue
		var n := mini(bag.count(s.id), ceili(12.0 / one))
		out.append([s.id, n, 4])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[1] * Folk.price(a[0]) < b[1] * Folk.price(b[0]))
	return out.slice(0, 2)


## Норма на день: столько, чтобы к концу срока вышло всё положенное.
func norm() -> float:
	return ceilf(need() / maxf(1.0, ceilf(TERM * strict(G.folk.villages.get(on.get("v", ""), {})))))


## Который по счёту приём пищи уже был бы сейчас, считая с начала времён.
static func _meal_no() -> int:
	var h := G.sky.hour()
	return G.sky.day() * 2 + (1 if h >= MEALS[1] else 0 if h >= MEALS[0] else -1)


## Сколько часов до ближайшей миски: спящего к ней разбудят. Не в остроге - без предела.
func till_meal() -> float:
	if on.is_empty() or on.out or on.has("go") or Larder.food(G.folk.villages[on.v]) < ward.dish():
		return 999.0  # нести нечего - и будить незачем
	var h := G.sky.hour()
	return minf(fposmod(MEALS[0] - h, 24.0), fposmod(MEALS[1] - h, 24.0)) + 0.05


## Рабочий день узника. true - сейчас он снаружи под присмотром.
func _shift(v: Dictionary, d: float, dt: float) -> bool:
	var h := G.sky.hour()
	var day := h > TOIL.x and h < TOIL.y and G.sky.day() > int(on.get("from", -1))
	if day and not on.get("day", false):
		if d < 60.0 and guard and is_instance_valid(guard):
			# Сперва завтрак: миску донесут, и дадут поесть.
			if on.has("due") and not on.has("bare") and h < TOIL.x + 2.0 or on.has("bowl") and not on.bowl.has("ate") and G.sky.time - float(on.bowl.t) < 0.03:
				return false
			_send("out")
			return true
	elif not day and on.get("day", false):
		on.day = false
		on.half = float(on.get("did", 0.0)) < norm() * 0.6 and float(on.work) < need() - 0.6
		if on.half:
			more(0.25)
		on.axe = true
		G.say(Lang.t("Стражник: Стемнело, в камеру. Топор отдашь у двери"), "bad")
		_call_in("night")
		_bark()
		return true
	if not on.get("day", false):
		return false
	_spur(dt)
	if d > 78.0 and not on.get("warned", false):
		on.warned = true
		G.say(Lang.t("Стражник: Куда собрался? Ещё шаг, и это побег"), "bad")
	elif d < 65.0:
		on.warned = false
	if d > 92.0:
		on.out = true
		_lay_out()
		on.erase("work")
		on.day = false
		_eyes = 0.0
	return true


## Стоит без дела - окрикнут, а потом и ударят.
func _spur(dt: float) -> void:
	var busy: bool = G.player.hands.busy or not _haul().is_empty()
	if busy:
		_lazy.reset()
		_lash = false
	match _lazy.nudge(busy, dt, LAZE):
		"call":
			G.say(Lang.t("Стражник: Чего встал? Работай!"), "bad")
			_bark()
		"hit":
			_lazy.nag = 1
			_lash = true  # подойдёт и ударит: см. Watch


## Что из рюкзака примет стражник.
func _haul() -> Array:
	var out := []
	for id: String in Envoy.WEIGHT:
		var n := mini(G.player.bag.count(id), ceili((need() - float(on.work)) / float(Envoy.WEIGHT[id])))
		if n > 0:
			out.append([id, n, n * float(Envoy.WEIGHT[id])])
	return out


func deliver() -> void:
	var v: Dictionary = G.folk.villages[on.v]
	var sum := 0.0
	for e: Array in _haul():
		if float(on.work) + sum < need() and G.player.bag.take(e[0], e[1]):
			var n := G.folk.outcry.honest(v, e[0], e[1])  # бревно из стены острога нормой не считают
			sum += float(e[2]) * n / float(e[1])
			_hand_in(v, e[0], e[1])
			if n >= 1.0:
				Debt.toiled(v.id, e[0], int(n))
	on.work = float(on.work) + sum
	on.did = float(on.get("did", 0.0)) + sum
	_lazy.reset()
	if float(on.work) >= need() - 0.01:
		if on.get("axe", false):
			Outcry.disarm()
		on.erase("axe")
		_free()
	else:
		G.say(Lang.t("Принято. Осталось мерок: %d") % ceili(need() - float(on.work)), "ok")


## Принесённое ложится у ног стражника, дальше его разносят носильщики.
func _hand_in(v: Dictionary, id: String, n: int) -> void:
	_lay_down(v, id, n, (guard.global_position - G.player.global_position) if is_instance_valid(guard) else Vector3.ZERO)


## Плата лежит там, где её оставили: у поста или в лагере. В запас деревни её приносят жители, по ноше за раз.
static func _to_haul(v: Dictionary, id: String, n: int, at: Vector3) -> void:
	(v.get_or_add("haul", []) as Array).append({"id": id, "n": n, "at": G.arr(at), "t": G.sky.time})


## Кого послать за платой. Днём, не больше троих сразу. Не управились за двое суток - значит, без игрока давно унесли.
func _haul_on(v: Dictionary) -> void:
	var list: Array = v.get("haul", [])
	if list.is_empty():
		v.erase("haul")
		return
	var men := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Hauler and is_same((q as Person).village, v))
	for r: Dictionary in list.duplicate():
		if float(r.n) < 0.5:
			list.erase(r)
		elif men.is_empty() and G.sky.time - float(r.t) > 2.0:
			Gifts.send(v, r.id, float(r.n))
			list.erase(r)
	var h := G.sky.hour()
	if men.size() > 2 or h < 5.5 or h > 20.5 or not is_instance_valid(v.get("crew")):
		return
	for r: Dictionary in list:
		var left := float(r.n)
		for q: Person in men:
			left -= (q.brain as Hauler).n if is_same((q.brain as Hauler).rec, r) else 0.0
		if left < 0.5:
			continue
		var at := G.vec(r.at)
		var best: Person = null
		for q in G.folk.people:
			if is_instance_valid(q) and is_same(q.village, v) and q.brain == null and not q.kid and not q.guest and not q.dead and q.state != "sleep" and q._steps.is_empty() and q._talk <= 0.0 and q.alarm.is_empty() and q.role != "trader" and (best == null or q.global_position.distance_to(at) < best.global_position.distance_to(at)):
				best = q
		if best == null:
			return
		var b := Hauler.new()
		b.rec = r
		b.v = v
		b.n = minf(left, maxf(1.0, floorf(Gifts.WEIGHT / maxf(0.1, Items.weight({"id": r.id, "n": 1})))))
		best._get_up()
		best.brain = b
		return


## Материал кладут на землю перед собой, а в штабель его уносят жители. Много - связками. Далеко от огня - придут и заберут.
static func _lay_down(v: Dictionary, id: String, n: int, d: Vector3) -> void:
	d.y = 0.0
	if d.length() < 0.05:
		d = Vector3.FORWARD
	var at := G.player.global_position + d.normalized() * 1.1
	if at.distance_to(v.fire) > Gifts.REACH - 3.0:
		_to_haul(v, id, n, at)
		return
	var most := mini(n, 6)
	for i in most:
		var k := n / most + int(i < n % most)
		G.loose.spawn({"id": id, "n": k}, Transform3D(Basis(Vector3.UP, atan2(d.x, d.z)), at + Vector3(0, 0.4 + 0.32 * i, 0)), Vector3.ZERO).set_meta("own", true)


## Внутри сруба или под ним.
func inside(p: Vector3) -> bool:
	var q := (Transform3D(Basis(Vector3.UP, float(on.yaw)), G.vec(on.at)).affine_inverse()) * p
	return absf(q.x) < HALF + 0.3 and absf(q.z) < HALF + 0.3 and q.y > -4.0 and q.y < 2.2


## Глубина самой глубокой ямы в полу и у стен снаружи.
func hole() -> float:
	var most := 0.0
	var t := Transform3D(Basis(Vector3.UP, float(on.yaw)), G.vec(on.at))
	for i in 36:
		if i < 12 and i % 6 in [2, 3]:
			continue  # у порога землю срезали сами
		var p := t * Vector3((i % 6 - 2.5) * 0.68, 0, (i / 6 - 2.5) * 0.68)
		var y := minf(G.world.height(p.x, p.z), t.origin.y)  # бугры под полом срезали сами
		var o := Vector3(p.x, y + 0.3, p.z)
		var n := 0
		while n < 12 and G.world.density(o - Vector3(0, 0.4 + n * 0.15, 0)) < 0.0:
			n += 1
		most = maxf(most, n * 0.15)
	return most


## Сколько брёвен в стенах расшатано. Вынутое числится среди дыр: см. Outcry.holes.
func broken() -> int:
	var n := 0
	for id: int in on.ids:
		var q: Build.Piece = G.build.parts.get(id)
		if q and float(q.data.get("shake", 0.0)) > 0.3:
			n += 1
	return n


## Засыпать подкоп, вставить брёвна.
func mend() -> void:
	var t := Transform3D(Basis(Vector3.UP, float(on.yaw)), G.vec(on.at))
	for k in 4:
		for i in 49:
			var p := t * Vector3((i % 7 - 3) * 0.6, 0, (i / 7 - 3) * 0.6)
			var y := minf(G.world.height(p.x, p.z), t.origin.y)
			for h: float in [1.5, 1.1, 0.7, 0.3]:
				if G.world.density(Vector3(p.x, y - h, p.z)) < 0.0:
					G.terrain.pour(Vector3(p.x, y - h, p.z), 0.12, 2)
	for id: int in on.ids:
		var q: Build.Piece = G.build.parts.get(id)
		if q:
			q.data.erase("shake")


func beat(dmg: float) -> void:
	G.snd.any("thud", 1, G.player.global_position)
	G.player.hurt(dmg, Lang.t("Стражник не простил побега"))


## Забрать своё у поста.
func take_things() -> void:
	var had: Array = on.things
	on.things = []
	_seize_sack()
	had.append_array(on.things)
	on.things = had
	for st: Dictionary in on.things:
		G.player.bag.gain(st)
	on.things = []
	G.snd.ui("take")


## Срок вышел или всё отработано: дверь открыта, вещи у поста. Дальше узник идёт сам.
func _free() -> void:
	# Простили ровно настолько, чтобы не хватать снова.
	var v: Dictionary = G.folk.villages[on.v]
	v.erase("wanted")
	v.erase("petty")
	v.clean = G.sky.time
	v.erase("case")
	Outcry.square(v)
	for key: String in ["tied", "irons", "hold", "yard", "short", "out", "hand"]:
		on.erase(key)
	on.out = false
	_seize_sack()  # лежали мешком у поста - стражник поднимет и отдаст, а не сами прыгнут в рюкзак
	G.folk.gossip.served(v)
	v.rep = maxi(int(v.rep), -15)
	on.day = false
	on.erase("doom")
	_send("free")
	G.say(Lang.t("Стражник: Ты своё отбыл, выходи. Вещи забери у поста"), "ok")
	_bark()


## Отпускают. given - вещи отданы в руки, иначе лежат мешком у поста. С дурным именем провожают до околицы.
func _release(v: Dictionary, given: bool) -> void:
	if given:
		take_things()
	else:
		G.say(Lang.t("Стражник: Вещи твои у поста, в мешке"))
	if int(v.rep) < 0:
		v.banned = G.sky.time
		G.say(Lang.t("Стражник: Вот твои вещи. Но имя у тебя дурное: уходи, пустят только с дарами") if given else Lang.t("Стражник: Имя у тебя дурное: уходи, пустят только с дарами"), "info")
	else:
		G.say(Lang.t("Стражник: Вот твои вещи. Ступай, но мы помним") if given else Lang.t("Стражник: Ступай, но мы помним"), "ok")
	_end(true)


func _flee(v: Dictionary) -> void:
	v.rep = int(v.rep) - 10
	# Поймают - сперва спросят за побег, а за выломанную стену строже.
	if not G.folk.trial.off and not v.has("case"):
		var torn := not Outcry.holes(v, true).is_empty()
		v.case = Trial._stub("breakout" if torn else "fled", [G.folk.gossip.mark(v, "breakout" if torn else "fled", 12)])
		v.case.ran = true
	G.say(Lang.t("Ты сбежал из-под стражи! В этой деревне тебе не рады") if on.has("go") else Lang.t("Ты сбежал из острога! В этой деревне тебе не рады"), "ok")
	_end(false)
	v.wanted = G.sky.time
	if int(v.get("kills", 0)) > 0:
		v.ran = true  # второй раз за убийство уже не сажают, а казнят


## Острог пустеет: сруб остаётся деревне, вещи, если их не забрали, лежат мешком у поста.
func _end(_fair: bool) -> void:
	# Свои ещё внутри - дверь подождёт, пока выйдут.
	var late := _cell.any(func(q: Variant) -> bool: return is_instance_valid(q) and inside((q as Person).global_position))
	grudge(on.get("mates", []), G.folk.villages[on.v], G.vec(on.post), _cell)
	_cell = []
	for id: int in on.ids:
		var q: Build.Piece = G.build.parts.get(id)
		if q:
			q.data.erase("jail")
	_lay_out()
	for s: Node in G.game.sacks:
		if is_instance_valid(s) and s.has_meta("jail"):
			s.remove_meta("jail")
	if guard and is_instance_valid(guard):
		guard.brain.done = true
	guard = null
	if _second and is_instance_valid(_second):
		_second.brain.done = true
	_second = null
	ward.clear()
	goad.point(Vector3.INF, 0.0)
	_open(late)
	if late:
		gate.late = 25.0
	Debt.hold(false)
	var pals: Array = on.get("pals", [])
	var home: Dictionary = G.folk.villages[on.v]
	on = {}
	for c: Dictionary in pals:
		if not Complement.crowded(G.folk.squad) and not G.player.dead:
			take(home, c, G.player.global_position + Vector3(1.2, 0, 1.2))


## Дело для рук узника. Правда - больше с этой деталью делать нечего; с топором, пилой или кайлом стену рубят как любую другую.
func wall_acts(a: Acts, q: Build.Piece, at: Vector3) -> bool:
	var s := float(q.data.get("shake", 0.0))
	a.label = Items.title(q.item) + (Lang.t(", расшатано на %d%%") % int(s * 100.0) if s > 0.0 else "")
	if q.data.has("gate"):
		a.label = Lang.t("Дверь заперта снаружи")
		if not inside(G.player.global_position):
			return true
		if on.has("doom"):
			var pay := _wealth()
			var sum := 0.0
			for e: Array in pay:
				sum += float(e[3])
			if sum >= BAIL - 0.01:
				a.list.append(Acts.act(Lang.t("Выкупиться: мерок материала %d") % int(BAIL), pay[0][1], "", 0.0, bail))
			else:
				a.label += "\n" + Lang.t("Выкуп: мерок материала %d, у тебя и в лагере %d") % [int(BAIL), int(sum)]
		else:
			a.label += "\n" + Lang.t("Кормят и поят утром и вечером, днём - работа")
	var tool: bool = not q.data.has("gate") and a.hand_kind() in ["axe", "saw", "pick"]
	if not q.data.has("gate") and not inside(G.player.global_position) and not on.out:
		return not tool
	var by_hand := Acts.act(Lang.t("Расшатывать руками"), "@hand", "shake", 0.8, func() -> void:
		a._tire(1.2)
		q.data.shake = float(q.data.get("shake", 0.0)) + (0.035 if not q.data.has("gate") else 0.022)
		G.snd.any("chop", 3, at, -9.0)
		Fx.burst(at, Color("e3b878"), 3, 1.0)
		if G.rng.randf() < 0.12:
			G.player.hurt(1.5, Lang.t("Руки сбиты в кровь"))
		G.folk.outcry.deed("loosen", at, q)
		if float(q.data.shake) >= 1.0 and G.build.parts.has(q.id):
			on.ids.erase(q.id)
			G.build.knock(q.id, (at - G.vec(on.at)).normalized() * 1.5), true)
	if tool:
		a._late.append(Rank.small(by_hand))
	else:
		a.list.append(by_hand)
	return not tool


func save() -> Dictionary:
	if on.is_empty() or not on.get("open", false):
		_shut_gate()  # створка ещё закрывается: в запись она идёт деталями сруба
	return on.duplicate(true)


func restore(d: Dictionary) -> void:
	on = d
	on.erase("over")  # записались, пока темнел экран: приговор приводят в исполнение заново
	guard = null
	gate = {}
	_cell = []
	ward.clear()


## Ночью и в тесноте к игроку не жмутся: подошёл вплотную - отсаживаются. true - ещё пятится.
static func shy(q: Person, dt: float) -> bool:
	var d := (q.global_position - G.player.global_position) * Vector3(1, 0, 1)
	if d.length() > 0.9 or absf(q.global_position.y - G.player.global_position.y) > 1.4:
		return false
	var out := d.normalized() if d.length() > 0.05 else q.global_basis.z
	for a: float in [0.0, 0.8, -0.8, 1.5, -1.5]:
		var w := out.rotated(Vector3.UP, a)
		var c := q.global_position + Vector3(0, 0.6, 0)
		if G.ray(c, c + w * 0.55, G.LAYER_BUILD | G.LAYER_TERRAIN).is_empty():
			q._get_up()
			q.state = "walk"
			q.stroll = 1.3
			q.global_position += w * 1.3 * dt
			q._yaw = lerp_angle(q._yaw, atan2(d.x, d.z), minf(1.0, dt * 6.0))
			return true
	return false


## Товарищ под стражей: ночью в камере, днём носит вместе со всеми. В камеру и обратно ходит ногами.
class Inmate extends Brain:
	var jail: Jail
	var i := 0
	var way: Trip = null  # проходит в дверь
	var _t := 0.0
	var _leg := 0
	var _tree := Vector3.INF
	var _tree_leg := -1

	func _init() -> void:
		polite = true  # к игроку вплотную не лезет: см. Person._give_way

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("сидит с тобой")]

	func options(_a: Acts, _q: Person) -> bool:
		return true

	func spot() -> Vector3:
		var t := Transform3D(Basis(Vector3.UP, float(jail.on.yaw)), G.vec(jail.on.at))
		if i < 4 and not jail.on.get("day", false):
			return t * (Jail.berth(i) + Vector3(0, 0.25, 0))
		return t * Vector3(-3.1 - (i % 3) * 0.9, 0, -1.5 + (i / 3) * 0.9)

	func drive(q: Person, dt: float) -> Array:
		if jail.on.is_empty():
			return [Vector3.ZERO, 0.0]
		_t -= dt
		if way:
			if not way.go(q, dt):
				return [Vector3.INF, 0.0]
			way = null
		var on := jail.on
		if jail.inside(q.global_position) and Jail.shy(q, dt):
			return [Vector3.INF, 0.0]
		q.stroll = 0.0
		var day: bool = on.get("day", false)
		var free: bool = on.get("go", "") == "free"
		var home: Dictionary = G.folk.villages[on.v]
		if home.has("haven") and not day and not free:
			tool = ""
			task = ""
			return jail.blaze.out(home, q, self, 3 + i)
		var to := spot()
		var t := jail._frame()
		var within := jail.inside(q.global_position)
		if within and (day or free):
			if not on.get("open", false):
				return [Vector3.ZERO, 0.0]
			q._get_up()
			way = Trip.walk(PackedVector3Array([t * IN, t * OUT, _dry(t * (OUT + Vector3(-1.4 - i * 0.6, 0, -0.8)))]))
			return [Vector3.INF, 0.0]
		if free:
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		if not day and not within and i < 4:
			tool = ""
			task = ""
			var door := t * (OUT + Vector3(-0.5, 0, -0.5 - i * 0.5))
			var v := Brain.to(q, door)
			if v.length() > 1.1:
				q.state = "walk"
				return [v.normalized(), 2.8 if v.length() > 9.0 else 1.6]
			if on.get("open", false):
				way = Trip.walk(PackedVector3Array([t * OUT, t * IN, to]))
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		if day:
			var post := G.vec(jail.on.post)
			var a := float(i) * 1.3 + floorf(float(_leg) / 2.0) * 0.8
			to = post if _leg % 2 == 0 else post + Vector3(cos(a), 0, sin(a)) * 19.0
			tool = "axe_stone"
			if _leg % 2 == 1:
				# Рубят настоящее дерево, ближнее к своему месту; нет его - просто постоят.
				if _tree_leg != _leg:
					_tree_leg = _leg
					_tree = Toil.tree(to, 14.0)
				if _tree != Vector3.INF:
					var side := (q.global_position - _tree) * Vector3(1, 0, 1)
					to = _tree + (side.normalized() if side.length() > 0.3 else Vector3.RIGHT) * 0.95
			if Brain.to(q, to).length() < (1.0 if _leg % 2 == 1 else 2.2) or _t < -14.0:
				var by := _leg % 2 == 1 and _tree != Vector3.INF and Brain.to(q, _tree).length() < 1.7
				task = "chop" if by else ""
				if by:
					var d := Brain.to(q, _tree)
					q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), q.lag(0.2))
				if _t < 0.0:
					_t = 7.0 if _leg % 2 == 1 else 1.0
					_leg += 1
				else:
					return [Vector3.ZERO, 0.0]
			task = ""
			q.state = "walk"
			return [Brain.to(q, to).normalized(), 1.5]
		tool = ""
		task = ""
		if Brain.to(q, to).length() > 1.2:
			if within:
				way = Trip.walk(PackedVector3Array([to]))
				return [Vector3.INF, 0.0]
			q.state = "walk"
			return [Brain.to(q, to).normalized(), 1.6]
		q.state = "sit"
		return [Vector3.ZERO, 0.0]

	static func _dry(p: Vector3) -> Vector3:
		p.y = G.world.top(p.x, p.z)
		return p


## Стражник: обходит сруб, стоит у костра, заглядывает внутрь, вечером осматривает стены, гонится за беглецом.
class Watch extends Brain:
	var jail: Jail
	var _a := 0.0
	var _stand := 4.0
	var _beat := 0.0
	var second := false
	var _mad := false  # на него подняли руку: не церемонится
	var _come := false
	var _way: Trip = null  # зашёл в камеру и выходит обратно
	var _near := 0.0  # сколько топчется у двери: встал кто-то на его место
	var _run: Chase = null
	var _late := 0.0
	var _found: LooseItem = null  # топор, который увидел
	var _owe := 0.0  # тумак за подкоп или расшатанное: сперва войти
	var _deep := false  # идёт внутрь, к узнику

	const ARM := 1.3  # ближе в камере не подходит: достать можно и отсюда

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("стражник")]

	func hurt(_q: Person, who: Node3D) -> void:
		if who == G.player:
			_mad = true
			_start(false)

	func heard() -> void:
		if not _come:
			G.say(Lang.t("Стражник: Эй, что там за стук?"), "bad")
			jail.on.look = 0.0

	## Погоня. blind - камера пуста, а куда ушёл, не видел: идёт по свежему следу от стены и ищет.
	func _start(blind: bool) -> void:
		_run = Chase.new()
		if blind and not Chase.marks.is_empty():
			var at := G.vec(jail.on.at)
			for i in range(Chase.last(), Chase.first - 1, -1):
				if G.flat(Chase.mark(i) - at).length() < 11.0:
					_run.known = i
					break
			_run.spot = Chase.mark(_run.known)
			_run.lost = 0.4

	func options(a: Acts, _q: Person) -> bool:
		if not jail.on.get("day", false):
			return true
		var have := jail._haul()
		if have.is_empty():
			a.label += "\n" + Lang.t("Осталось принести мерок: %d") % ceili(jail.need() - float(jail.on.work))
		else:
			a.list.append(Acts.act(Lang.t("Сдать: %s") % ", ".join(have.map(func(e: Array) -> String: return "%s %d" % [Lang.low(Items.title(e[0])), e[1]])), have[0][0], "put", 0.6, jail.deliver))
		return true

	func drive(q: Person, dt: float) -> Array:
		if jail.on.is_empty():
			if _way and not _way.go(q, dt) or _run and _run.trip and not _run.trip.go(q, dt):
				return [Vector3.INF, 0.0]
			done = true
			return [Vector3.ZERO, 0.0]
		tool = "spear_stone"
		task = ""
		var on: Dictionary = jail.on
		var at := G.vec(on.at)
		var me := G.player.global_position
		_beat -= dt
		polite = not on.has("nab") and not _mad and not jail._blow
		if on.has("nab") or _mad:
			if not jail.ward.chore.is_empty() and jail.guard == q:
				jail.ward.drop(q)
			_come = false
			return _hunt(q, dt)
		if not on.has("go"):
			_run = null
		if _way:
			if on.has("go") and jail._blow and jail.inside(me) and jail.inside(q.global_position) and q.global_position.distance_to(me) < 2.2:
				task = "stab"
				jail.thrash(q)
				_way = _back()
			if _owe > 0.0 and jail.inside(q.global_position) and jail.inside(me) and q.global_position.distance_to(me) < 1.7:
				jail.beat(minf(_owe, maxf(0.0, G.player.health - Goad.LEAST)))
				_owe = 0.0
				q._work = 0.0
				task = "stab"
				_way = _back()
			if _close(q):
				_way = _back()
			if not _way.go(q, dt):
				return [Vector3.INF, 0.0]
			_way = null
			_owe = 0.0
		if not second:
			var home := jail.ward.village()
			if home.has("haven"):
				_owe = 0.0
			if jail.blaze.hot(home):
				if not jail.ward.chore.is_empty():
					jail.ward.drop(q)
				if jail.inside(q.global_position):
					_way = _back()
					return [Vector3.INF, 0.0]
			var r := jail.blaze.rescue(home, q, dt)
			if not r.is_empty():
				_come = false
				if on.out and on.get("open", false):
					_check(q)  # выпускал других, а этого нет
				return r
		if _owe > 0.0 and not on.has("go") and not on.out and on.get("open", false):
			var t0 := jail._frame()
			var side0 := t0 * (OUT + Vector3(0, 0, -0.3))
			if Brain.to(q, side0).length() > 1.4 and _late < 12.0:
				_late += dt
				q.state = "walk"
				return [Brain.to(q, side0).normalized(), 2.4]
			if float(jail.gate.get("k", 0.0)) > 0.6:
				_late = 0.0
				_way = _into(me)
				return [Vector3.INF, 0.0]
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		if not second:
			var o := _pick(q, dt)
			if not o.is_empty():
				return o
		if on.has("go"):
			_come = false
			_owe = 0.0
			if on.go == "yard" and not second:
				# Узник стоит у двери или у столба - делает своё, а вошёл внутрь или уходит - сперва он.
				if not jail.inside(me) and G.flat(me - jail.hold_at()).length() < NEAR:
					var c := _upkeep(q, dt)
					if not c.is_empty():
						return c
				if not jail.ward.chore.is_empty():
					jail.ward.drop(q)
			elif on.go == "free" and not second and not jail.ward.chore.is_empty():
				jail.ward.drop(q)  # отпускает: чинил или копал - бросил, руки нужны под мешок с вещами
			return _lead(q, dt)
		if not second and jail.ward.meal.get("q") == q:
			return jail.ward.carry(q, dt)
		if not second and jail.ward._news and on.has("due"):
			return jail.ward.tell(q, dt)
		if on.has("yard"):
			return _tend(q, dt)
		if on.get("day", false):
			# Присматривает: держится поодаль, вплотную не лезет.
			_come = false
			if not second and not jail.ward.chore.is_empty():
				var c := jail.ward.step(q, dt)  # узника позвали на работу, а он ещё в срубе с лопатой: сперва доделает
				if not c.is_empty():
					return c
			var v := Brain.to(q, me)
			if jail._lash and not second:
				polite = false
				if v.length() < 1.8 and _beat < 0.0:
					_beat = 1.4
					jail._lash = false
					task = "stab"
					jail.goad.strike(q, Lang.t("Стражник не любит бездельников"), 6.0)
					return [Vector3.ZERO, 0.0]
				q.state = "walk"
				return [v.normalized(), 2.6]
			if v.length() > 7.0:
				q.state = "walk"
				return [v.normalized(), 3.4 if v.length() > 16.0 else 1.9]
			if v.length() > 2.5:
				q._yaw = atan2(-v.x, -v.z)
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		if not second and (not jail.ward.chore.is_empty() or on.get("open", false) and not on.out):
			var c := jail.ward.step(q, dt)
			if not c.is_empty():
				return c
		if not second and jail.ward.chore.is_empty() and on.get("open", false) and not on.out:
			jail._open(false)
		var t := jail._frame()
		var door := t * Vector3(0.3, 0, -HALF - 0.9)
		if float(on.look) <= 0.0 and not second:
			if Brain.to(q, door).length() > 0.7 and _late < 25.0:
				_late += dt
				q.state = "walk"
				if not _come:
					_come = true
					if not on.out:
						G.say(Lang.t("Стражник идёт к двери"))
				return [Brain.to(q, door).normalized(), 1.3]
			_late = 0.0
			_come = false
			# Ночью заглядывает вдвое реже: в этот просвет и бегут.
			on.look = GAP * G.rng.randf_range(0.7, 1.5) * (2.0 if G.sky.is_night() else 1.0) / Jail.strict(G.folk.villages[on.v])
			_check(q)
			return [Vector3.ZERO, 0.0]
		# Обход: круг, остановка у поста, снова круг.
		_stand -= dt
		if _stand > 0.0:
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		# Круг считают от поста: там и останавливаются, а не под задней стеной.
		var turn := t * (Vector3(cos(_a - 0.98), 0, sin(_a - 0.98)) * 4.0)
		var to := Vector3(turn.x, at.y, turn.z)
		_late += dt
		if Brain.to(q, to).length() < 0.8 or _late > 8.0:
			_late = 0.0
			_a += 0.7
			if fmod(_a, TAU) < 0.7:
				_stand = G.rng.randf_range(12.0, 30.0)
		q.state = "walk"
		return [Brain.to(q, to).normalized(), 1.2]

	## Дорога в камеру к узнику: внутрь, но не ближе вытянутой руки. Стоит он у самой двери - хватит и порога.
	func _into(me: Vector3) -> Trip:
		var t := jail._frame()
		_deep = true
		var a := t * IN
		var o := t * OUT
		var d := (me - a) * Vector3(1, 0, 1)
		if d.length() > ARM:
			return Trip.walk(PackedVector3Array([o, a, a + d * (1.0 - ARM / d.length())]))
		var e := (me - o) * Vector3(1, 0, 1)
		return Trip.walk(PackedVector3Array([o, o + e * maxf(0.0, 1.0 - ARM / maxf(e.length(), 0.01))]))

	## Узник шагнул навстречу: в тесноте не напирает, а отходит к двери.
	func _close(q: Person) -> bool:
		return _deep and jail.inside(q.global_position) and G.flat(q.global_position - G.player.global_position).length() < ARM - 0.2

	func _back() -> Trip:
		var t := jail._frame()
		_deep = false
		return Trip.walk(PackedVector3Array([t * IN, t * OUT, t * (OUT + Vector3(1.5, 0, -0.3))]))

	## Догнать, отнять, связать. Узник за целой решёткой - отпирает и входит.
	func _hunt(q: Person, dt: float) -> Array:
		var on: Dictionary = jail.on
		var me := G.player.global_position
		var t := jail._frame()
		if _run == null:
			_run = Chase.new()
		if _run.trip == null and _run.reach(q, 1.9) and _beat < 0.0:
			_beat = 1.2
			task = "stab"
			_way = _back() if jail.inside(q.global_position) else null
			if _mad:
				jail.beat(minf(14.0, maxf(0.0, G.player.health - Goad.LEAST)))
				_mad = false
				if not on.has("nab") and not on.has("doom"):
					on.nab = {"why": "hit", "t": 0.0}
			if on.has("nab"):
				jail.nabbed(q)
			return [Vector3.ZERO, 0.0]
		if _way:
			if _close(q):
				_way = _back()
			if not _way.go(q, dt):
				return [Vector3.INF, 0.0]
			_way = null
		if jail.inside(me) and not Chase.open(q, me):
			if jail.inside(q.global_position):
				_way = _back()  # внутри, а не достать: выходит и заходит снова
				return [Vector3.INF, 0.0]
			var side := t * (OUT + Vector3(0, 0, -0.3))
			if Brain.to(q, side).length() > 0.8:
				q.state = "walk"
				return [Brain.to(q, side).normalized(), 3.8]
			if not on.get("open", false):
				jail._open(true)
				return [Vector3.ZERO, 0.0]
			if not jail.gate.is_empty() and float(jail.gate.k) < 0.7:
				q.state = "idle"
				return [Vector3.ZERO, 0.0]
			_way = _into(me)
			return [Vector3.INF, 0.0]
		if jail.inside(me) and jail.inside(q.global_position) and Brain.to(q, me).length() < ARM + 0.3:
			var to := Brain.to(q, me)
			q._yaw = atan2(-to.x, -to.z)
			q.state = "idle"
			return [Vector3.ZERO, 0.0]  # в тесноте дотянется и отсюда, вплотную не лезет
		var go := _run.step(q, dt, 4.3)
		if not go.is_empty():
			return go
		if _mad:
			_mad = false
		elif not second:
			jail.slipped()
		q.state = "idle"
		return [Vector3.ZERO, 0.0]

	## Увидел брошенный топор: подбирает. Днём узник работает им, тогда не трогает.
	func _pick(q: Person, dt: float) -> Array:
		var on: Dictionary = jail.on
		if not on.has("short") or on.get("day", false):
			_found = null
			return []
		if not is_instance_valid(_found) or _found.is_queued_for_deletion():
			_found = null
			if Engine.get_physics_frames() / 3 % 10 == q.get_instance_id() % 10:  # живёт он не каждый шаг физики
				_found = Ward.axe(q)
			if _found == null:
				return []
			_late = 0.0
		var v := Brain.to(q, _found.global_position)
		_late += dt
		if _late > 15.0 or jail.inside(_found.global_position):
			return []  # внутри найдёт, когда будет осматривать
		if v.length() > 1.2:
			q.state = "walk"
			return [v.normalized(), 2.2]
		_found.queue_free()
		_found = null
		on.erase("short")
		on.erase("axe")
		jail.more(0.2)
		G.say(Lang.t("Стражник: Вот он, топор. Прятал? Посидишь подольше"), "bad")
		return [Vector3.ZERO, 0.0]

	## Вынести, выкорчевать, заровнять. Дело внутри, а дверь заперта - сперва отпереть. Пусто - делать нечего.
	func _upkeep(q: Person, dt: float) -> Array:
		var c := jail.ward.step(q, dt)
		if not c.is_empty():
			return c
		if not jail.ward.inner() or jail.on.get("open", false) or jail.blaze.hot(jail.ward.village()):
			return []
		var side := jail._frame() * (OUT + Vector3(1.6, 0, -0.2))
		_near += dt
		if Brain.to(q, side).length() < 1.4 or _near > 10.0:
			_near = 0.0
			jail._open(true)
			return [Vector3.ZERO, 0.0]
		q.state = "walk"
		return [Brain.to(q, side).normalized(), 2.2]

	## Узник ждёт на дворе, а он тем временем убирает и поправляет. Чинить стену придут жители.
	func _tend(q: Person, dt: float) -> Array:
		if not second:
			var c := _upkeep(q, dt)
			if not c.is_empty():
				return c
		var t := jail._frame()
		var by := jail.hold_at() + t.basis * Vector3(2.1 if not second else -2.1, 0, 0.4)
		var v := Brain.to(q, by)
		if v.length() > 0.9:
			q.state = "walk"
			return [v.normalized(), 1.8]
		var to := Brain.to(q, G.player.global_position)
		q._yaw = lerp_angle(q._yaw, atan2(-to.x, -to.z), minf(1.0, dt * 5.0))
		q.state = "idle"
		return [Vector3.ZERO, 0.0]

	## Ведёт узника: утром открывает дверь и ждёт сбоку, в дороге держится рядом, а упрямого догоняет и бьёт.
	func _lead(q: Person, dt: float) -> Array:
		var on: Dictionary = jail.on
		var t := jail._frame()
		var me := G.player.global_position
		var side := t * (OUT + Vector3(1.6, 0, -0.2))
		var to := Brain.to(q, me)
		if jail.inside(q.global_position):
			_way = Trip.walk(PackedVector3Array([t * IN, t * OUT, side]))
			return [Vector3.INF, 0.0]
		if on.go == "out" and not second:
			_near = _near + dt if Brain.to(q, side).length() < 3.0 else 0.0
			if Brain.to(q, side).length() > 0.8 and _near < 6.0:
				q.state = "walk"
				return [Brain.to(q, side).normalized(), 1.8]
			if not on.get("open", false):
				jail._call_out()
			elif jail._blow and jail.inside(me):
				_way = _into(me)  # не вышел - зашли за ним
				return [Vector3.INF, 0.0]
			q._yaw = atan2(-to.x, -to.z)
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		if on.go == "yard" and not second and jail._blow and jail.inside(me) and on.get("open", false):
			_way = _into(me)  # не идёт из огня - выгоняют
			return [Vector3.INF, 0.0]
		if second:
			q.state = "idle"
			if Brain.to(q, side).length() > 2.0:
				q.state = "walk"
				return [Brain.to(q, side + Vector3(0.8, 0, 0.8)).normalized(), 1.8]
			return [Vector3.ZERO, 0.0]
		if on.go in ["free", "yard"] and not on.get("open", false) and jail.inside(me):  # велено выйти, а дверь закрыта
			if Brain.to(q, side).length() < 1.2 or _near > 10.0:
				_near = 0.0
				jail._open(true)
				return [Vector3.ZERO, 0.0]
			_near += dt
			q.state = "walk"
			return [Brain.to(q, side).normalized(), 2.4]
		if on.has("hand"):
			polite = false
			if to.length() > 1.5:
				q.state = "walk"
				return [to.normalized(), 1.8]
			q._yaw = atan2(-to.x, -to.z)
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		if on.go == "free":
			var post := G.vec(on.post)
			if Brain.to(q, post).length() > 0.9:
				q.state = "walk"
				return [Brain.to(q, post).normalized(), 1.8]
			q._yaw = atan2(-to.x, -to.z)
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		if jail._blow and to.length() < 1.9 and _beat < 0.0:
			_beat = 1.4
			task = "stab"
			jail.thrash(q)
			return [Vector3.ZERO, 0.0]
		var door := G.flat(me - t * OUT).length()
		if on.go == "in" and not on.get("open", false) and (door < 9.0 or jail.inside(me)) and not (int(on.get("scan", 0)) >= 4 and jail.inside(me)):
			# Отпирает сам, своим ключом.
			if Brain.to(q, side).length() < 1.6 or _near > 8.0:
				_near = 0.0
				jail._open(true)
				q.state = "idle"
				return [Vector3.ZERO, 0.0]
			_near += dt
			q.state = "walk"
			return [Brain.to(q, side).normalized(), 3.2]
		if on.go == "in" and int(on.get("scan", 0)) < 4 and (door < 5.0 or jail.inside(me)) and not jail._blow:
			# Обходит сруб кругом: все ли брёвна на месте, не рыто ли.
			var n := int(on.get("scan", 0))
			var a: Vector2 = [Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)][n]
			var v := Brain.to(q, t * Vector3(a.x * 3.3, 0, a.y * 3.3))
			_late += dt
			if v.length() < 0.9 or _late > 7.0:
				_late = 0.0
				on.scan = n + 1
				if n == 3:
					on.scan = 3
					if Brain.to(q, side).length() < 1.4 or _near > 6.0:
						_near = 0.0
						jail._examined()
						return [Vector3.ZERO, 0.0]
					_near += dt
					q.state = "walk"
					_late = 7.1
					return [Brain.to(q, side).normalized(), 2.2]
			q.state = "walk"
			return [v.normalized(), 2.2]
		if jail.inside(me):
			# Узник уже внутри, ждут остальных: стоит у двери.
			if Brain.to(q, side).length() > 0.8:
				q.state = "walk"
				return [Brain.to(q, side).normalized(), 1.8]
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		# Рядом, но сбоку: дорогу к двери не загораживает.
		var way := (jail.goal() - me) * Vector3(1, 0, 1)
		if to.length() > 4.0 and not Chase.open(q, me) and (Chase.roofed(me) or _run and _run.trip):
			# Узник ещё в доме, где его взяли, а конвоир отстал: заходит за ним.
			if _run == null:
				_run = Chase.new()
			var go_ := _run.step(q, dt, 2.6)
			if not go_.is_empty():
				return go_
		var by := me + way.normalized().cross(Vector3.UP) * 1.9 - way.normalized() * 0.7
		var go := Brain.to(q, me if jail._blow else by)
		if Chase.roofed(q.global_position) and not Chase.roofed(me):
			var out := Chase.way_out(q)
			if out:
				_way = out
				return [Vector3.INF, 0.0]
		if go.length() > 0.7:
			q.state = "walk"
			return [go.normalized(), 4.3 if jail._blow or go.length() > 8.0 else 2.9 if go.length() > 2.5 else 1.5]
		q._yaw = atan2(-to.x, -to.z)
		q.state = "idle"
		return [Vector3.ZERO, 0.0]

	## Заглянул в камеру: пусто - тревога, рыли или вынули бревно - наказал и поправил.
	func _check(_q: Person) -> void:
		var on: Dictionary = jail.on
		var v: Dictionary = G.folk.villages[on.v]
		if not on.out and not jail.inside(G.player.global_position):
			return  # только что шагнул за порог: побег ли это, решают в tick
		if on.out:
			G.say(Lang.t("Стражник: Пусто! Утёк!"), "bad")
			G.folk.outcry.deed("flee", G.vec(on.at))
			jail.alarm(v, false)
			return
		jail.ward.collect()
		match jail.ward.state(true):
			"hole":
				jail._accuse(v)
				jail.nab("breakout")
			"pit":
				_owe = 10.0
				jail.more(0.6)
				G.say(Lang.t("Стражник: Роешь? Вылезай, сейчас зароем. Срок тебе длиннее"), "bad")
				jail._open(true)
				on.look = 0.004  # не дал зарыть - зайдёт снова
			"junk", "root", "rough":
				pass  # уберут, пока узник на дворе
			"shake":
				_owe = 10.0
				jail.more(0.3)
				G.say(Lang.t("Стражник: Бревно расшатал? Ну, получай"), "bad")
				jail._open(true)
			_:
				G.say(Lang.t("Стражник заглянул в камеру и ушёл"))


## Идёт брать под стражу. Дошёл - отобрал вещи и повёл; отбился или убежал - придут в другой раз.
class Taker extends Brain:
	var jail: Jail
	var chase := Chase.new()
	var _t := 120.0
	var _near := false  # уже был недалеко: ушёл отсюда далеко - значит, сбежал

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("стражник")]

	func options(a: Acts, q: Person) -> bool:
		a.list.append(Acts.act(Lang.t("Сдаться"), "@hand", "", 0.0, func() -> void: _take(q)))
		return true

	func _take(q: Person) -> void:
		var v := q.village
		if G.folk.trial.bring(v, q):
			return  # сперва к старосте
		if jail.lock(v, q):
			return  # теперь он стражник острога и ведёт сам
		done = true
		v.rep = int(v.rep) - 5
		Jail.grudge(Jail.near_mates(), v, G.player.global_position)
		G.say(Lang.t("%s: запереть тебя негде. Проваливай из деревни, и чтоб духу твоего не было") % q.pname, "bad")

	func drive(q: Person, dt: float) -> Array:
		tool = "spear_stone"
		_t -= dt
		var to := Brain.to(q, G.player.global_position)
		_near = _near or to.length() < 80.0
		if _t < 0.0 or to.length() > (95.0 if _near else 170.0) or G.player.dead or not q.village.has("wanted"):
			done = chase.trip == null
			return [Vector3.ZERO, 0.0]
		if chase.reach(q, 1.8):
			_take(q)
			return [Vector3.ZERO, 0.0]
		var go := chase.step(q, dt, 4.1)
		if go.is_empty():
			done = true
			G.say(Lang.t("%s: ушёл. Ничего, ещё покажется") % q.pname, "bad")
			return [Vector3.ZERO, 0.0]
		return go


## Встречает изгнанного: берёт дары или выталкивает за околицу.
class Usher extends Brain:
	var jail: Jail
	var _t := 60.0
	var _wait := 14.0
	var _said := false
	var _sure := 0.0  # с: сколько подряд видит игрока вблизи
	var _beat := 0.0
	var _spot := Vector3.INF  # где встать: на дороге перед игроком, между ним и деревней
	var _pick := 0.0
	var chase := Chase.new()

	func label(q: Person) -> String:
		return "%s\n%s" % [q.pname, Lang.t("Тебя сюда пускать не велено. Разве что с дарами")]

	func options(a: Acts, q: Person) -> bool:
		for g: Array in Jail.gifts():
			a.list.append(Acts.act(Lang.t("Поднести в дар: %s %d") % [Lang.low(Items.title(g[0])), g[1]], g[0], "put", 0.6, func() -> void:
				if not G.player.bag.take(g[0], g[1]):
					return
				var v := q.village
				G.folk.thanks(v, float(g[2]), "trade")
				v["pass"] = G.sky.time + 0.5
				v.get_or_add("stock", {})[g[0]] = int((v.stock as Dictionary).get(g[0], 0)) + int(g[1])
				G.snd.ui("coin")
				G.say(Lang.t("%s: ладно, до вечера можешь побыть. Репутация %d") % [q.pname, int(v.rep)], "ok")
				done = true))
		return true

	func drive(q: Person, dt: float) -> Array:
		var v := q.village
		_t -= dt
		_beat -= dt
		var me := G.player.global_position
		var far := G.flat(v.p).distance_to(G.flat(me))
		if _t < 0.0 and Chase.open(q, me) or _t < -60.0 or far > 42.0 or G.player.dead or not v.has("banned") or G.sky.time < float(v.get("pass", 0.0)) or not G.folk.trial.now.is_empty() or not jail.on.is_empty():
			done = chase.trip == null
			if not done:
				chase.step(q, dt, 2.0)
				return [Vector3.INF, 0.0]
			return [Vector3.ZERO, 0.0]
		var to := Brain.to(q, me)
		var room := G.folk.trespass.where(me) if to.length() < 6.0 else {}
		_pick -= dt
		if _pick <= 0.0:
			_pick = 0.5
			_spot = Vector3.INF if Chase.roofed(me) or Chase.roofed(q.global_position) else Route.meet(me, v, q.global_position)
		# Говорит, когда дошёл и видит, с кем говорит.
		# Окликнул с самого края - шага хватало, чтобы снова потерять его за углом сруба: подходит, пока не видит уверенно, а потом стоит.
		var sees := to.length() < (3.3 if _said else 2.6) and Route.sees(q.global_position, me)
		_sure = _sure + dt if sees else 0.0
		if sees and not _said and _sure < 0.25 and (_spot == Vector3.INF or chase.trip != null or Brain.to(q, _spot).length() <= 0.5):
			q._yaw = atan2(-to.x, -to.z)
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		if sees and (_said or _sure >= 0.25):
			if not _said:
				_said = true
				G.say(Lang.t("%s: тебе здесь не рады. С дарами пущу, а нет - ступай прочь") % q.pname, "bad")
			q._yaw = atan2(-to.x, -to.z)
			_wait -= dt
			if _wait < 0.0 and _beat < 0.0:
				# Гонят тычками к околице.
				_beat = 1.6
				if not Chase.open(q, me):
					return [Vector3.ZERO, 0.0]  # между ними изгородь: рукой не достать
				G.player.hurt(4.0, Lang.t("Вытолкали из деревни"))
				G.snd.any("thud", 1, me)
				# Из дома - к двери, а на улице - прочь от деревни.
				var way: Vector3 = (me - v.p) if room.is_empty() else (room.gate.f as Transform3D).origin - me
				G.player.velocity += (way * Vector3(1, 0, 1)).normalized() * (7.0 if room.is_empty() else 4.0) + Vector3(0, 2.0 if room.is_empty() else 0.6, 0)
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		if _spot != Vector3.INF and chase.trip == null:
			var on := Brain.to(q, _spot)
			if on.length() > 0.5:
				q.state = "walk"
				return [on.normalized() if on.length() > 1.05 else on, 3.0 if _wait > 0.0 else 4.2]
		var go := chase.step(q, dt, 3.0 if _wait > 0.0 else 4.2)
		if go.is_empty():
			done = true
			return [Vector3.ZERO, 0.0]
		return go


## Местный сиделец: сидит на лежанке, рад любой компании и всегда готов уйти с игроком.
class Convict extends Brain:
	var jail: Jail
	var c: Dictionary
	var at := Vector3.ZERO
	var way: Trip = null  # его ещё только заводят
	var gate := Vector3.INF  # а до того он идёт к воротам своим ходом
	var inside := Vector3.INF
	var v := {}  # чей острог
	var evac := false  # вывели из-за пожара
	var _late := 0.0

	func label(q: Person) -> String:
		return "%s\n%s" % [q.pname, Lang.t("Сидит %s") % Jail.CRIMES[c.why]]

	func options(a: Acts, q: Person) -> bool:
		if jail.on.is_empty() or c in jail.on.get("pals", []):
			return true
		a.list.append(Acts.act(Lang.t("Позвать в отряд"), "@talk", "", 0.0, func() -> void:
			(jail.on.get_or_add("pals", []) as Array).append(c)
			c.t = float(c.t) + 9.0
			G.say(Lang.t("%s: да хоть сейчас! Выйдем - я с тобой") % q.pname, "ok")))
		return true

	func drive(q: Person, dt: float) -> Array:
		if v.has("haven") and way == null:
			evac = true
			gate = Vector3.INF
			inside = Vector3.INF
			q.collision_layer = G.LAYER_BODY
			return jail.blaze.out(v, q, self, maxi(0, (v.get("convicts", []) as Array).find(c)))
		if evac and way == null and gate == Vector3.INF:
			evac = Blaze.within(v, q.global_position) == false
			if evac:
				# Погасло: обратно в ту же дверь.
				var t := Blaze.frame(v)
				gate = t * Vector3(0, 0.1, -HALF - 0.9)
				inside = t * Vector3(0, 0.15, -HALF + 0.8)
				_late = 0.0
		if gate != Vector3.INF:
			var to := Brain.to(q, gate)
			if to.length() > Jail.NIGH and (_late < 90.0 or to.length() > 40.0):
				_late += dt
				if _late > 40.0 and G.flat(q.global_position - G.player.global_position).length() > Jail.UNSEEN:
					# Не дошёл, и никто не смотрит: дальше он уже в срубе.
					q.depart()
					return [Vector3.ZERO, 0.0]
				q.state = "walk"
				return [to.normalized(), 1.8]
			way = Trip.walk(PackedVector3Array([q.global_position, gate, inside, at]))
			gate = Vector3.INF
			G.snd.at("door_open", inside, -4.0)
		if way:
			if not way.go(q, dt):
				return [Vector3.INF, 0.0]
			way = null
			if inside != Vector3.INF:
				inside = Vector3.INF
				G.snd.at("door_close", q.global_position, -4.0)
		q.collision_layer = G.LAYER_BODY
		if Jail.shy(q, dt):
			return [Vector3.INF, 0.0]
		q.stroll = 0.0
		if q.global_position.distance_to(at) > 0.8 and at.distance_to(G.player.global_position) > 1.4:
			way = Trip.walk(PackedVector3Array([at]))
			return [Vector3.INF, 0.0]
		q.velocity = Vector3.ZERO
		q.state = "sit"
		return [Vector3.ZERO, 0.0]


## Идёт за платой туда, где её оставили, берёт ношу и несёт в деревню, а там кладёт в штабель, как любую другую.
class Hauler extends Brain:
	var v: Dictionary
	var rec: Dictionary
	var n := 1.0
	var _t := 0.0
	var _w := 0.0
	var _got := false
	var _way: Trip = null
	var _left := false

	func label(q: Person) -> String:
		return q.title() + "\n" + (Lang.t("Несёт плату: %s") if _got else Lang.t("Идёт за платой: %s")) % Lang.low(Items.title(rec.id))

	func drive(q: Person, dt: float) -> Array:
		_t += dt
		if not _left:
			_left = true
			_way = Chase.way_out(q)
		if _way:
			if not _way.go(q, dt):
				return [Vector3.INF, 0.0]
			_way = null
			q.velocity = Vector3.ZERO
		if _t > 600.0 or float(rec.n) < 0.5 or not is_instance_valid(v.get("crew")):
			q._carry("")  # не пробился: плата осталась лежать, где лежала
			done = true
			return [Vector3.ZERO, 0.0]
		var at: Vector3 = v.fire if _got else G.vec(rec.at)
		var to := Brain.to(q, at)
		bound = at if to.length() > 12.0 else Vector3.INF
		if _got:
			q._carry(rec.id)
		if to.length() > (9.0 if _got else 2.0):
			q.state = "walk"
			return [to.normalized(), 1.6 if _got else 2.2]
		if not _got:
			q.state = "work"
			task = "dig"
			_w += dt
			if _w > 0.8:
				task = ""
				_got = true
				n = minf(n, float(rec.n))
			return [Vector3.ZERO, 0.0]
		rec.n = float(rec.n) - n
		done = true
		q._steps.assign((v.crew as Crew).gifts._bring(q, rec.id, n))
		q._on = false
		q._left = 0.0
		return [Vector3.ZERO, 0.0]


## Отпущенный: выходит за дверь и дальше живёт сам.
class Freed extends Brain:
	var home := false  # не сиделец, а сосед: его только вывели
	var way: Trip = null
	var fn := Callable()

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("отпущен")] if not home else q.title()

	func drive(q: Person, dt: float) -> Array:
		if way:
			if not way.go(q, dt):
				return [Vector3.INF, 0.0]
			way = null
			q.velocity = Vector3.ZERO
		q.collision_layer = G.LAYER_BODY
		if fn.is_valid():
			ghost = false
			var f := fn
			fn = Callable()
			f.call()
			return [Vector3.ZERO, 0.0]
		done = true
		return [Vector3.ZERO, 0.0]


## Стражник у острога, когда игрок на воле: за материал отдаст сидельца.
class Keeper extends Brain:
	var jail: Jail
	var post := Vector3.ZERO

	func _init() -> void:
		polite = true

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("стражник")]

	func options(a: Acts, q: Person) -> bool:
		var v := q.village
		var pay := Jail.ransom()
		var list: Array = v.get("convicts", [])
		if list.is_empty():
			return true
		if pay.is_empty():
			a.label += "\n" + Lang.t("Сидельцев: %d. Любого отдам за материал деревне, мерок: %d") % [list.size(), int(Jail.RANSOM)]
			return true
		a.list.append(Acts.act(Lang.t("Выкупить сидельца: %s") % ", ".join(pay.map(func(e: Array) -> String: return "%s %d" % [Lang.low(Items.title(e[0])), e[1]])), pay[0][0], "put", 0.6, func() -> void:
			if Complement.crowded(G.folk.squad) or list.is_empty():
				G.say(Lang.t("Больше людей не прокормить"), "bad")
				return
			Jail.take_pay(v, pay)
			jail.take(v, list[0], post + Vector3(1.0, 0, -1.0))
			G.say(Lang.t("%s: забирай. Но сюда его больше не води, пусть ждёт на околице") % q.pname, "ok")))
		return true

	func drive(q: Person, _dt: float) -> Array:
		tool = "spear_stone"
		if not jail.on.is_empty() and jail.on.v == q.village.id:
			done = true
			return [Vector3.ZERO, 0.0]
		if q.village.has("haven"):
			var r := jail.blaze.rescue(q.village, q, _dt)
			return r if not r.is_empty() else jail.blaze.watch(q.village, q)
		var to := Brain.to(q, post)
		q.state = "walk" if to.length() > 0.8 else "idle"
		return [to.normalized(), 1.4 if to.length() > 0.8 else 0.0]
