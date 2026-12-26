class_name Jail
extends RefCounted
## Острог: сруб с земляным полом на краю деревни. Вещи забирают и кладут у поста, стражник ходит вокруг, кормит и
## заглядывает внутрь. Сбежать можно через стену или подкопом, а кто досидит - того отпустят со всеми вещами.
## Узника не переносят: в камеру, на работу и на волю он идёт сам, стражник рядом. Куда велено идти, лежит в on.go: in - в камеру,
## out - на работу, free - за вещами и на волю. Упирается - окрик, потом удар, ушёл далеко - побег: см. Goad.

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
				low = cost
				best = p + Vector3(0, minf(0.12, b - a), 0)
	return best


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
	_shut_gate()
	on = {"v": v.id, "at": G.arr(at), "yaw": yaw, "post": G.arr(post), "fed": _meal_no(), "left": TERM * strict(v), "look": GAP / strict(v), "last": G.sky.time, "ids": [], "out": false, "things": []}
	_seize()
	v.prison = [G.arr(at), yaw]
	on.mates = _round_up()
	_raise()
	_level()
	p.food = maxf(p.food, 40.0)
	p.thirst = maxf(p.thirst, 40.0)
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
	_send("in", "arrest")
	G.say(Lang.t("Стражник: Пойдём. Вещи твои пока у меня. Острог там, где метка, шагов %d. Сам иди, не заставляй подгонять") % roundi(G.flat(p.global_position - at).length() / 0.7), "bad")
	return true


## Оси сруба.
func _frame() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, float(on.yaw)), G.vec(on.at))


## Велеть идти: in - в камеру, out - на работу, free - на волю. why - почему: arrest, night, back.
func _send(to: String, why := "") -> void:
	on.go = to
	on.why = why
	goad.reset()
	_blow = false
	_pause = 0.0
	if to != "out":
		_open(true)


## Куда сейчас велено идти.
func goal() -> Vector3:
	if not on.has("go"):
		return Vector3.INF
	var t := _frame()
	var p := t * (Vector3(0, 0, -0.5) if on.go == "in" else OUT + Vector3(0, 0, -0.9)) if on.go != "free" else G.vec(on.post)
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
		goad.point(to, dt)
		if G.flat(p.global_position - to).length() < 2.6 or G.flat(p.global_position - to).length() > 45.0:
			_release(v)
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
	if on.go == "in" and on.get("axe", false) and me.z > -HALF - 2.6 and absf(me.x) < 2.0:
		on.erase("axe")
		if p.bag.take("axe_stone", 1):
			G.say(Lang.t("Стражник забрал топор"))
	if there:
		if on.go == "out":
			_at_work()
			return
		_pause += dt
		if _pause > 0.6 and (_pause > 40.0 or _all_in()):
			_locked()
		return
	_pause = 0.0
	if p.asleep:
		return
	match goad.push(to, guard if is_instance_valid(guard) else null, dt, RISE if on.go == "out" else Goad.PATIENCE):
		"run":
			_flee(v)
		"call":
			G.say(Lang.t("Стражник: Выходи, кому сказано! Работа ждёт") if on.go == "out" else Lang.t("Стражник: Чего встал? Иди к острогу!"), "bad")
			_bark()
		"last":
			G.say(Lang.t("Стражник: Последний раз говорю: иди, или хуже будет"), "bad")
			_bark()
		"hit":
			_blow = true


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
	return true


## Зашёл, и решётку закрыли.
func _locked() -> void:
	var why: String = on.get("why", "")
	on.erase("go")
	on.erase("why")
	_open(false)
	goad.point(Vector3.INF, 0.0)
	on.look = GAP * (1.5 if why == "back" else 1.0) / strict(G.folk.villages[on.v])
	match why:
		"arrest":
			on.from = G.sky.day()
			if on.has("doom"):
				G.say(Lang.t("Приговор - казнь, до неё %s сут. Вещи у стражника. Выкупись за материал или беги") % G.fmt(WAIT), "bad")
			else:
				G.say(Lang.t("Тебя заперли в остроге. Вещи у стражника. С утра на работу, кормят утром и вечером. Сделаешь всё или досидишь - отпустят, а можно и сбежать"), "bad")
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
	on.did = 0.0
	on.axe = true
	_lazy.reset()
	G.player.bag.gain({"id": "axe_stone", "n": 1})
	G.say(Lang.t("Стражник: Вот топор. Норма на сегодня %d мерок, всего осталось %d. Брёвна, доски, камень. Далеко не отходи, поешь вечером") % [mini(int(norm()), ceili(need() - float(on.work))), ceili(need() - float(on.work))])


# --- решётка


## Распахнуть или закрыть дверь. Пока открыта, вместо деталей сруба висит одна створка на петлях.
func _open(yes: bool) -> void:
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
	gate.k = move_toward(was, float(gate.want), dt / 0.9)
	(gate.node as Node3D).global_transform = t * Transform3D(Basis(Vector3.UP, 1.8 * smoothstep(0.0, 1.0, float(gate.k))), Vector3(-0.5, -0.6, -HALF))
	if float(gate.k) <= 0.0 and float(gate.want) <= 0.0:
		_shut_gate()


## Створка встала на место: снова детали сруба.
func _shut_gate() -> void:
	if gate.is_empty():
		return
	var t: Transform3D = gate.t
	if is_instance_valid(gate.node):
		(gate.node as Node).queue_free()
	gate = {}
	G.snd.at("creak1", t * OUT, -2.0)
	for q: Array in bars(1.0, 0.55, 2.65, 5, true):
		var data := {"gate": true, "folk": 1}
		if not on.is_empty():
			data.jail = true
		var id := G.build.add(q[0], t * Transform3D(Basis.IDENTITY, Vector3(0, -0.6, -HALF)) * (q[1] as Transform3D), q[2], data, true)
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
		Gifts.send(v, e[1], n)
		if e[0] == "camp":
			G.folk.squad.spend({e[1]: n})
			continue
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
			Gifts.send(v, e[0], e[1])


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
	G.build.lifting = true
	for id in G.build.structure.near(at + Vector3(0, 1.0, 0), 4.2):
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.folk > 0 and (q.data.has("jail") or G.folk.villages[on.v].has("prison")):
			G.build.remove(id)
	G.build.lifting = false
	(on.ids as Array).clear()
	var t := Transform3D(Basis(Vector3.UP, float(on.yaw)), at)
	for q: Array in hut(1 + (on.mates as Array).size() + (G.folk.villages[on.v].get("convicts", []) as Array).size()):
		var data: Dictionary = q[3].duplicate()
		data.folk = 1
		data.jail = true
		on.ids.append(G.build.add(q[0], t * (q[1] as Transform3D), q[2], data, true))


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
		var q := Brain.spawn(v, int(m.index), "builder", G.vec(on.at), b)
		q.pname = m.name
		var walks: bool = on.get("go", "") == "in" and not inside(G.player.global_position)
		q.global_position = G.player.global_position + Vector3(1.2 + i, 0.3, 0.8) if walks else b.spot() + Vector3(0, 0.3, 0)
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
	var v: Dictionary = G.folk.villages[on.v]
	_inmates(dt, d)
	if on.get("open", false) and gate.is_empty():
		_open(true)  # загрузились посреди дороги
	if (guard == null or not is_instance_valid(guard)) and (d < 80.0 or on.has("go")):
		var b := Watch.new()
		b.jail = self
		var by: bool = on.get("go", "") == "in" and d > 12.0
		guard = Brain.spawn(v, 60, "hunter", p.global_position + p.look().cross(Vector3.UP) * 2.5 if by else G.vec(on.post), b)
	if strict(v) > 2.0 and (_second == null or not is_instance_valid(_second)) and d < 80.0:
		# В большом городе стражников двое: второй ходит навстречу первому.
		var b := Watch.new()
		b.jail = self
		b.second = true
		b._a = PI
		_second = Brain.spawn(v, 62, "hunter", G.vec(on.post) + Vector3(1.0, 0, 1.0), b)
	if on.has("go"):
		_walk(v, dt)
		return
	if on.out:
		if d > 110.0:
			_flee(v)
		return
	if on.has("work") and _shift(v, d, dt):
		return
	if int(on.get("fed", -1)) < _meal_no() and not on.has("due"):
		on.due = true
		on.look = 0.0  # несёт миску
	on.left = float(on.left) - gone
	on.look = float(on.look) - gone
	if not inside(p.global_position):
		on.out = true
		_lay_out()
		G.say(Lang.t("Ты снаружи! Вещи лежат у поста, но стражник рядом"), "ok")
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
					G.folk.people.erase(q)
					(q as Person).queue_free()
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
			if list.size() < 3 and G.rng.randf() < 0.6:
				convict(v)
		_man(v, list)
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
	c.who = Kin.leave(v, i)
	(v.get_or_add("convicts", []) as Array).append(c)
	if q and not q.guest and q.brain == null and v.has("prison"):
		q._drop_steps()
		G.folk.jail.admit(v, c, q)
	elif q:
		G.folk.people.erase(q)
		q.queue_free()
	if v.get("seen", false) and G.folk._live.has(v.id):
		G.say(Lang.t("%s: в острог посадили своего, %s") % [v.name, CRIMES[c.why]])
	return c


func _man(v: Dictionary, list: Array) -> void:
	var men: Array = _held.get_or_add(v.id, [])
	for q: Variant in men.duplicate():
		if not is_instance_valid(q) or q.brain is Convict and not (q.brain as Convict).c in list or not q.brain is Convict and (not q.brain is Keeper or list.is_empty()):
			men.erase(q)
			if is_instance_valid(q) and (q.brain is Convict or q.brain is Keeper):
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
		b.jail = self
		b.at = t * (berth(3 - k) + Vector3(0, 0.25, 0))
		var q := Brain.spawn(G.folk.villages.get(c.get("from", v.id), v), int(c.index), "builder", b.at, b)
		if c.has("name"):
			q.pname = c.name
		q.global_position = b.at
		men.append(q)
	if not mine and not men.any(func(q: Person) -> bool: return q.brain is Keeper):
		var b := Keeper.new()
		b.jail = self
		b.post = t * Vector3(1.6, 0, -HALF - 1.6)
		men.append(Brain.spawn(v, 60, "hunter", b.post, b))


## Своего сдали страже: до ворот идёт сам, там его заводят внутрь, и дальше он сидит вместе со здешними. Далеко и никто не видит - просто
## окажется в срубе, см. _man.
func admit(v: Dictionary, rec: Dictionary, q: Person) -> void:
	var men: Array = _held.get_or_add(v.id, [])
	var t := Transform3D(Basis(Vector3.UP, float(v.prison[1])), G.vec(v.prison[0]))
	var gate := t * Vector3(0, 0.1, -HALF - 0.9)
	if G.flat(q.global_position - gate).length() > NIGH and G.flat(q.global_position - G.player.global_position).length() > UNSEEN:
		G.folk.people.erase(q)
		q.queue_free()
		return
	var b := Convict.new()
	b.c = rec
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
	q.brain = null
	q._get_up()
	q.collision_layer = G.LAYER_BODY
	at.y = G.world.top(at.x, at.z) + 0.3
	q.global_position = at
	G.folk.squad.hire(q, c)
	var m: Dictionary = G.folk.squad.mates[-1]
	m.thief = true
	m.barred = v.id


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
		Larder.add(v, -2.0)
		G.player.bag.gain({"id": "bread", "n": 2}, q.global_position)
		G.say(Lang.t("%s стащил припасы в деревне %s. Спросят с тебя") % [m.name, v.name], "bad")
		G.folk.gossip.bad(v, "steal", 5)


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
		_seek = Brain.spawn(v, 60, "hunter", v.fire + Vector3(2.0, 0, 2.0), b)
		G.say(Lang.t("%s: стражник идёт тебя брать. Сдавайся или уноси ноги") % v.name, "bad")
		return


## Острог достроили, а старые кражи и драки ещё помнят - своей деревни или из чужих рассказов: теперь за них сажают.
## Отмыться можно делами: доброе имя снова выше CLEAN - и старое забыто. За отсиженное второй раз не берут.
func _recall(v: Dictionary) -> void:
	if v.get("petty", false) and int(v.rep) >= CLEAN:
		v.erase("petty")
		v.erase("wanted")
		G.say(Lang.t("%s: старое забыто, тебя больше не ищут") % v.name, "ok")
	if v.has("wanted") or not v.has("prison") or not (v.queue as Array).is_empty() or int(v.rep) >= (0 if v.get("city", false) else -6):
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
	if v.get("city", false) and int(v.rep) < 0 and not v.has("wanted"):
		v.wanted = G.sky.time  # в большом городе за кражу и драку не выгоняют, а сажают
		G.say(Lang.t("%s: здесь за такое сажают") % v.name, "bad")
		return
	if int(v.rep) <= BAN + (6 if v.get("town", false) else 0) and not v.has("banned"):
		v.banned = G.sky.time
		G.say(Lang.t("%s: убирайся и без даров не возвращайся!") % v.name, "bad")


## Изгнанного у околицы встречает человек: с дарами пустит, без даров вытолкает.
func _bar(v: Dictionary) -> void:
	if int(v.rep) >= 0:
		v.erase("banned")
		v.erase("pass")
		G.say(Lang.t("%s: ладно, кто старое помянет... Приходи когда хочешь") % v.name, "ok")
		return
	var d := G.flat(v.p).distance_to(G.flat(G.player.global_position))
	if d > 36.0 or G.sky.time < float(v.get("pass", 0.0)) or int(v.pop) < 3 or v.get("fire") == null:
		return
	var b := Usher.new()
	b.jail = self
	_seek = Brain.spawn(v, 61, "hunter", v.fire + Vector3(-2.0, 0, 2.0), b)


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
	if on.is_empty() or on.out or on.has("go"):
		return 999.0
	var h := G.sky.hour()
	return minf(fposmod(MEALS[0] - h, 24.0), fposmod(MEALS[1] - h, 24.0)) + 0.05


## Миска и ковш. Не сделал дневной нормы - вполовину.
func feed() -> void:
	var p := G.player
	on.fed = _meal_no()
	on.erase("due")
	var half: bool = on.get("half", false)
	p.food = minf(100.0, p.food + (14.0 if half else 28.0))
	p.thirst = minf(100.0, p.thirst + (26.0 if half else 48.0))
	G.snd.any("creak", 3, p.global_position)
	G.say(Lang.t("Стражник: Ешь. Норму не сделал - вот тебе полмиски и полковша") if half else Lang.t("Стражник просунул миску каши и ковш воды"), "" if half else "ok")


## Рабочий день узника. true - сейчас он снаружи под присмотром.
func _shift(v: Dictionary, d: float, dt: float) -> bool:
	var h := G.sky.hour()
	var day := h > TOIL.x and h < TOIL.y and G.sky.day() > int(on.get("from", -1))
	if day and not on.get("day", false):
		if d < 60.0 and guard and is_instance_valid(guard):
			if int(on.get("fed", _meal_no())) < _meal_no():
				feed()
			_send("out")
			return true
	elif not day and on.get("day", false):
		on.day = false
		on.half = float(on.get("did", 0.0)) < norm() * 0.6 and float(on.work) < need() - 0.6
		if on.half:
			more(0.25)
		on.axe = true
		_send("in", "night")
		G.say(Lang.t("Стражник: Стемнело, в камеру. Топор отдашь у двери"), "bad")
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
	return true


## Стоит без дела - окрикнут, а потом и ударят.
func _spur(dt: float) -> void:
	var busy: bool = G.player.hands.busy or not _haul().is_empty()
	if busy:
		_lazy.reset()
	match _lazy.nudge(busy, dt, LAZE):
		"call":
			G.say(Lang.t("Стражник: Чего встал? Работай!"), "bad")
			_bark()
		"hit":
			_lazy.nag = 1
			if is_instance_valid(guard) and guard.global_position.distance_to(G.player.global_position) < 12.0:
				G.snd.any("thud", 1, G.player.global_position)
				G.player.hurt(6.0, Lang.t("Стражник не любит бездельников"))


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
			sum += float(e[2])
			Gifts.send(v, e[0], e[1])
			Debt.toiled(v.id, e[0], e[1])
	on.work = float(on.work) + sum
	on.did = float(on.get("did", 0.0)) + sum
	_lazy.reset()
	if float(on.work) >= need() - 0.01:
		G.player.bag.take("axe_stone", 1)
		on.erase("axe")
		_free()
	else:
		G.say(Lang.t("Принято. Осталось мерок: %d") % ceili(need() - float(on.work)), "ok")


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
		var y := G.world.height(p.x, p.z)
		var o := Vector3(p.x, y + 0.3, p.z)
		var n := 0
		while n < 12 and G.world.density(o - Vector3(0, 0.4 + n * 0.15, 0)) < 0.0:
			n += 1
		most = maxf(most, n * 0.15)
	return most


## Сколько брёвен в стенах расшатано или выбито.
func broken() -> int:
	var n := 0
	for id: int in on.ids:
		var q: Build.Piece = G.build.parts.get(id)
		if q == null or float(q.data.get("shake", 0.0)) > 0.3:
			n += 1
	return n


## Засыпать подкоп, вставить брёвна.
func mend() -> void:
	var t := Transform3D(Basis(Vector3.UP, float(on.yaw)), G.vec(on.at))
	for k in 4:
		for i in 49:
			var p := t * Vector3((i % 7 - 3) * 0.6, 0, (i / 7 - 3) * 0.6)
			var y := G.world.height(p.x, p.z)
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


## Поймали беглеца: сруб чинят, отобранное - обратно, а назад он идёт сам, под присмотром.
func back() -> void:
	var v: Dictionary = G.folk.villages[on.v]
	for id: int in on.ids:
		G.build.remove(id)
	on.ids.clear()
	mend()
	_raise()
	_level()
	_seize()
	on.out = false
	more(0.7)
	v.rep = int(v.rep) - 3
	_send("in", "back")
	G.say(Lang.t("Стражник: Поймал! Назад, и живо"), "bad")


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
	G.folk.gossip.served(v)
	v.rep = maxi(int(v.rep), -15)
	on.day = false
	on.erase("doom")
	_send("free")
	G.say(Lang.t("Стражник: Ты своё отбыл, выходи. Вещи забери у поста"), "ok")
	_bark()


## У поста отдают вещи. С дурным именем провожают до околицы. Ушёл и не взял - лежат там мешком.
func _release(v: Dictionary) -> void:
	if G.flat(G.player.global_position - G.vec(on.post)).length() < 4.0:
		take_things()
	if int(v.rep) < 0:
		v.banned = G.sky.time
		G.say(Lang.t("Стражник: Вот твои вещи. Но имя у тебя дурное: уходи, пустят только с дарами"), "info")
	else:
		G.say(Lang.t("Стражник: Вот твои вещи. Ступай, но мы помним"), "ok")
	_end(true)


func _flee(v: Dictionary) -> void:
	v.rep = int(v.rep) - 10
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
		if guard and is_instance_valid(guard) and guard.global_position.distance_to(at) < 3.6:
			(guard.brain as Watch).heard()
		if float(q.data.shake) >= 1.0:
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


## Товарищ под стражей: ночью в камере, днём носит вместе со всеми. В камеру и обратно ходит ногами.
class Inmate extends Brain:
	var jail: Jail
	var i := 0
	var way: Trip = null  # проходит в дверь
	var _t := 0.0
	var _leg := 0
	var _tree := Vector3.INF
	var _tree_leg := -1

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
		var day: bool = on.get("day", false)
		var free: bool = on.get("go", "") == "free"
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
					q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), 0.2)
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


## Стражник: обходит сруб, стоит у костра, заглядывает внутрь, гонится за беглецом.
class Watch extends Brain:
	var jail: Jail
	var _a := 0.0
	var _stand := 4.0
	var _beat := 0.0
	var second := false
	var _mad := false  # увидел подкоп и решил не церемониться
	var _come := false
	var _lost := 0.0
	var _way: Trip = null  # зашёл в камеру и выходит обратно
	var _near := 0.0  # сколько топчется у двери: встал кто-то на его место

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("стражник")]

	func hurt(_q: Person, who: Node3D) -> void:
		if who == G.player:
			_mad = true

	func heard() -> void:
		if not _come:
			G.say(Lang.t("Стражник: Эй, что там за стук?"), "bad")
			jail.on.look = 0.0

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
			done = true
			return [Vector3.ZERO, 0.0]
		tool = "spear_stone"
		task = ""
		var on: Dictionary = jail.on
		var at := G.vec(on.at)
		var me := G.player.global_position
		var d := q.global_position.distance_to(me)
		_beat -= dt
		if on.has("go") and not _mad:
			_come = false
			return _lead(q, dt)
		if _way:
			if not _way.go(q, dt):
				return [Vector3.INF, 0.0]
			_way = null
		if on.get("day", false) and not _mad:
			# Присматривает: держится поодаль, вплотную не лезет.
			_come = false
			var v := Brain.to(q, me)
			if v.length() > 7.0:
				q.state = "walk"
				return [v.normalized(), 3.4 if v.length() > 16.0 else 1.9]
			if d > 2.5:
				q._yaw = atan2(-v.x, -v.z)
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		if _mad or on.out:
			var see := d < 5.0 or d < 22.0 and Brain.to(q, me).normalized().dot(-q.global_basis.z) > 0.2 and G.ray(q.global_position + Vector3(0, 1.5, 0), G.player.eye(), G.LAYER_TERRAIN | G.LAYER_BUILD).is_empty()
			_lost = 0.0 if see else _lost + dt
			if see and not _come:
				_come = true
				G.say(Lang.t("Стражник: Держи его!"), "bad")
			if _come:
				if _lost > 9.0:
					_come = false
					_mad = false
				if d < 1.9 and _beat < 0.0:
					_beat = 1.2
					task = "stab"
					jail.beat(26.0 if _mad else 9.0)
					if not _mad and not G.player.dead:
						_come = false
						jail.back()
					return [Vector3.ZERO, 0.0]
				if _mad and jail.inside(me) and d < 4.5 and _beat < 0.0:
					_beat = 1.4
					jail.beat(24.0)  # копьём в щель и в яму
					if G.player.dead:
						_mad = false
				q.state = "walk"
				return [Brain.to(q, me).normalized(), 3.7]
		var door := at + Basis(Vector3.UP, float(on.yaw)) * Vector3(0.3, 0, -HALF - 0.9)
		if float(on.look) <= 0.0 and not on.out and not second:
			if Brain.to(q, door).length() > 0.7:
				q.state = "walk"
				if not _come:
					_come = true
					G.say(Lang.t("Стражник идёт к двери"))
				return [Brain.to(q, door).normalized(), 1.3]
			_come = false
			on.look = GAP * G.rng.randf_range(0.7, 1.5) / Jail.strict(G.folk.villages[on.v])
			_check()
			return [Vector3.ZERO, 0.0]
		# Обход: круг, остановка у поста, снова круг.
		_stand -= dt
		if _stand > 0.0:
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		var to := at + Vector3(cos(_a), 0, sin(_a)) * 4.0
		if Brain.to(q, to).length() < 0.8:
			_a += 0.7
			if fmod(_a, TAU) < 0.7:
				_stand = G.rng.randf_range(12.0, 30.0)
		q.state = "walk"
		return [Brain.to(q, to).normalized(), 1.2]

	## Ведёт узника: утром открывает дверь и ждёт сбоку, в дороге держится рядом, а упрямого догоняет и бьёт.
	func _lead(q: Person, dt: float) -> Array:
		var on: Dictionary = jail.on
		var t := jail._frame()
		var me := G.player.global_position
		if _way:
			if jail._blow and jail.inside(me) and jail.inside(q.global_position) and q.global_position.distance_to(me) < 2.2:
				task = "stab"
				jail.thrash(q)
				var back: Array[Vector3] = [t * IN, t * OUT, t * (OUT + Vector3(1.5, 0, -0.3))]
				_way = Trip.walk(PackedVector3Array(back))
			if not _way.go(q, dt):
				return [Vector3.INF, 0.0]
			_way = null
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
				_way = Trip.walk(PackedVector3Array([t * OUT, t * IN, me.lerp(t * IN, 0.3)]))  # не вышел - зашли за ним
				return [Vector3.INF, 0.0]
			q._yaw = atan2(-to.x, -to.z)
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		if second:
			q.state = "idle"
			if Brain.to(q, side).length() > 2.0:
				q.state = "walk"
				return [Brain.to(q, side + Vector3(0.8, 0, 0.8)).normalized(), 1.8]
			return [Vector3.ZERO, 0.0]
		if on.go == "free":
			var post := G.vec(on.post)
			if Brain.to(q, post).length() > 0.9:
				q.state = "walk"
				return [Brain.to(q, post).normalized(), 1.8]
			q._yaw = atan2(-to.x, -to.z)
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		if jail.inside(me):
			# Узник уже внутри, ждут остальных: стоит у двери.
			if Brain.to(q, side).length() > 0.8:
				q.state = "walk"
				return [Brain.to(q, side).normalized(), 1.8]
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		if jail._blow and to.length() < 1.9 and _beat < 0.0:
			_beat = 1.4
			task = "stab"
			jail.thrash(q)
			return [Vector3.ZERO, 0.0]
		# Рядом, но сбоку: дорогу к двери не загораживает.
		var way := (jail.goal() - me) * Vector3(1, 0, 1)
		var by := me + way.normalized().cross(Vector3.UP) * 1.9 - way.normalized() * 0.7
		var go := Brain.to(q, me if jail._blow else by)
		if go.length() > 0.7:
			q.state = "walk"
			return [go.normalized(), 4.3 if jail._blow or go.length() > 8.0 else 2.9 if go.length() > 2.5 else 1.5]
		q._yaw = atan2(-to.x, -to.z)
		q.state = "idle"
		return [Vector3.ZERO, 0.0]

	## Заглянул в камеру: накормил, а заметил яму или выбитые брёвна - наказал.
	func _check() -> void:
		var deep := jail.hole()
		if deep > 0.4:
			if G.rng.randf() < 0.35:
				_mad = true
				_come = true
				G.say(Lang.t("Стражник: Подкоп?! Ну всё, живым не уйдёшь"), "bad")
				return
			jail.mend()
			jail.beat(22.0)
			jail.more(0.6)
			if not G.player.dead:
				if G.player.global_position.y < G.vec(jail.on.at).y - 0.4:
					G.player.global_position = jail._bay()  # вытащили из ямы, пока не засыпали
				G.say(Lang.t("Стражник нашёл подкоп: избил, засыпал яму и накинул срок"), "bad")
			return
		if jail.broken() > 0:
			jail.beat(12.0)
			jail.more(0.3)
			for id: int in jail.on.ids:
				var p: Build.Piece = G.build.parts.get(id)
				if p:
					p.data.erase("shake")
			G.say(Lang.t("Стражник заметил расшатанное бревно, ударил и закрепил его"), "bad")
			return
		if jail.on.has("due"):
			jail.feed()
		else:
			G.say(Lang.t("Стражник заглянул в камеру и ушёл"))


## Идёт брать под стражу. Дошёл - отобрал вещи и повёл; отбился или убежал - придут в другой раз.
class Taker extends Brain:
	var jail: Jail
	var _t := 40.0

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
		if _t < 0.0 or to.length() > 75.0 or G.player.dead or not q.village.has("wanted"):
			done = true
			return [Vector3.ZERO, 0.0]
		if to.length() < 1.7:
			_take(q)
			return [Vector3.ZERO, 0.0]
		q.state = "walk"
		return [to.normalized(), 4.1]


## Встречает изгнанного: берёт дары или выталкивает за околицу.
class Usher extends Brain:
	var jail: Jail
	var _t := 60.0
	var _wait := 14.0
	var _said := false
	var _beat := 0.0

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
		if _t < 0.0 or far > 42.0 or G.player.dead or not v.has("banned") or G.sky.time < float(v.get("pass", 0.0)):
			done = true
			return [Vector3.ZERO, 0.0]
		var to := Brain.to(q, me)
		if to.length() < 2.4:
			if not _said:
				_said = true
				G.say(Lang.t("%s: тебе здесь не рады. С дарами пущу, а нет - ступай прочь") % q.pname, "bad")
			q._yaw = atan2(-to.x, -to.z)
			_wait -= dt
			if _wait < 0.0 and _beat < 0.0:
				# Гонят тычками к околице.
				_beat = 1.6
				G.player.hurt(4.0, Lang.t("Вытолкали из деревни"))
				G.snd.any("thud", 1, me)
				G.player.velocity += ((me - v.p) * Vector3(1, 0, 1)).normalized() * 7.0 + Vector3(0, 2.0, 0)
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		q.state = "walk"
		return [to.normalized(), 3.0 if _wait > 0.0 else 4.2]


## Местный сиделец: сидит на лежанке, рад любой компании и всегда готов уйти с игроком.
class Convict extends Brain:
	var jail: Jail
	var c: Dictionary
	var at := Vector3.ZERO
	var way: Trip = null  # его ещё только заводят
	var gate := Vector3.INF  # а до того он идёт к воротам своим ходом
	var inside := Vector3.INF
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
		if gate != Vector3.INF:
			var to := Brain.to(q, gate)
			if to.length() > Jail.NIGH and (_late < 90.0 or to.length() > 40.0):
				_late += dt
				if _late > 40.0 and G.flat(q.global_position - G.player.global_position).length() > Jail.UNSEEN:
					# Не дошёл, и никто не смотрит: дальше он уже в срубе.
					G.folk.people.erase(q)
					q.queue_free()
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
			G.snd.at("door_close", q.global_position, -4.0)
		q.collision_layer = G.LAYER_BODY
		if q.global_position.distance_to(at) > 0.8:
			q.global_position = at
		q.velocity = Vector3.ZERO
		q.state = "sit"
		return [Vector3.ZERO, 0.0]


## Стражник у острога, когда игрок на воле: за материал отдаст сидельца.
class Keeper extends Brain:
	var jail: Jail
	var post := Vector3.ZERO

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
		var to := Brain.to(q, post)
		q.state = "walk" if to.length() > 0.8 else "idle"
		return [to.normalized(), 1.4 if to.length() > 0.8 else 0.0]
