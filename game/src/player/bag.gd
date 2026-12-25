class_name Bag
extends RefCounted
## Рюкзак: 6 петель пояса и 18 карманов, вторая рука и одежда. Считает вес.

signal changed

const BELT := 6
const SIZE := 24
const COMFORT := 45.0
const LIMIT := 90.0

var slots: Array[Dictionary] = []
var left: Dictionary = {}
var wear: Dictionary = {"head": {}, "body": {}, "feet": {}}
var sel := 0


func _init() -> void:
	for i in SIZE:
		slots.append({})


func hand() -> Dictionary:
	return slots[sel]


func touch() -> void:
	changed.emit()


func weight() -> float:
	var w := Items.weight(left)
	for s in slots:
		w += Items.weight(s)
	for k: String in wear:
		w += Items.weight(wear[k]) * 0.4
	return w


static func same(a: Dictionary, b: Dictionary) -> bool:
	return a.id == b.id and a.get("l", 0.0) == b.get("l", 0.0) and not a.has("d") and not b.has("d") and not a.has("x") and not b.has("x")


static func limit_of(st: Dictionary) -> int:
	return int(Items.get_def(st.id).get("st", 20))


## Влить в стопку: возвращает, сколько не вошло.
static func merge(to: Dictionary, st: Dictionary) -> int:
	var room := limit_of(to) - int(to.n)
	var k := mini(room, int(st.n))
	if k <= 0:
		return st.n
	if to.has("f") or st.has("f"):
		to.f = (float(to.get("f", 1.0)) * to.n + float(st.get("f", 1.0)) * k) / (to.n + k)
	to.n += k
	return int(st.n) - k


func room_for(st: Dictionary) -> int:
	var n := 0
	for s in slots:
		if s.is_empty():
			n += limit_of(st)
		elif same(s, st):
			n += limit_of(st) - int(s.n)
	return n


## Положить. Что не влезло, падает на землю рядом.
func gain(st: Dictionary, at := Vector3.INF) -> void:
	st = st.duplicate()
	if not Items.has(st.id):
		return
	Ration.claim(st)
	var was: int = st.n
	if not left.is_empty() and same(left, st) and limit_of(st) > 1:
		st.n = merge(left, st)
	for pass_i in 2:
		for i in SIZE:
			if st.n <= 0:
				break
			var s := slots[i]
			if pass_i == 0 and not s.is_empty() and same(s, st):
				st.n = merge(s, st)
			elif pass_i == 1 and s.is_empty() and i != sel:
				var q := st.duplicate()
				q.n = mini(st.n, limit_of(st))
				slots[i] = q
				st.n -= q.n
	# Пустую руку занимаем последней, чтобы не менять занятие на ходу.
	if st.n > 0 and slots[sel].is_empty():
		var q := st.duplicate()
		q.n = mini(st.n, limit_of(st))
		slots[sel] = q
		st.n -= q.n
	if st.n > 0:
		var p := at if at != Vector3.INF else G.player.eye() + G.player.look() * 0.8
		G.loose.drop(st, p + Vector3(0, 0.3, 0))
		G.say(Lang.t("Рюкзак полон"), "bad")
	if was > st.n:
		G.hud.got(st.id, was - int(st.n))
		G.game.learn_item(st.id)
	touch()


const NEAR := 7.0


## Сколько есть под рукой: в рюкзаке и в кучах рядом. Стройка и оснастка берут материал прямо с земли.
func have(id: String, camp := true) -> int:
	var n := count(id)
	for q in _around(id):
		n += int(q.st.get("n", 1))
	if camp:
		for s in _camps():
			n += s.count(id)
	return n


## Лагеря отряда и команды, у запаса которых стоит игрок: материал оттуда можно брать в дело.
func _camps() -> Array[Squad]:
	var out: Array[Squad] = []
	if G.folk == null:
		return out
	for s: Squad in [G.folk.squad] + G.folk.fleet.crews():
		if s.depot != Vector3.INF and s.depot.distance_squared_to(G.player.global_position) < 100.0:
			out.append(s)
	return out


func _around(id: String) -> Array[LooseItem]:
	var out: Array[LooseItem] = []
	var p := G.player.global_position
	for c: Node in G.loose.get_children():
		var q := c as LooseItem
		if q and q.st.id == id and not q.is_queued_for_deletion() and not q.st.has("l") and q.global_position.distance_squared_to(p) < NEAR * NEAR:
			out.append(q)
	return out


## Взять n штук: сперва из кучи, потом из рюкзака.
func spend(id: String, n: int, camp := true) -> bool:
	if have(id, camp) < n:
		return false
	for q in _around(id):
		if n <= 0:
			break
		var k := mini(n, int(q.st.get("n", 1)))
		q.st.n = int(q.st.get("n", 1)) - k
		n -= k
		if int(q.st.n) <= 0:
			q.queue_free()
	if camp:
		for s in _camps():
			var k := mini(n, s.count(id))
			if k > 0:
				s.store[id] = s.count(id) - k
				n -= k
	return n <= 0 or take(id, n)


func count(id: String) -> int:
	var n := 0
	for s in slots:
		if not s.is_empty() and s.id == id:
			n += s.n
	if not left.is_empty() and left.id == id:
		n += left.n
	return n


## Полная ли это длинномерная деталь: обрезок на доски не годится.
func take(id: String, n: int) -> bool:
	if count(id) < n:
		return false
	for i in range(SIZE - 1, -1, -1):
		var s := slots[i]
		if n > 0 and not s.is_empty() and s.id == id:
			var k := mini(n, s.n)
			s.n -= k
			n -= k
			if s.n <= 0:
				slots[i] = {}
	if n > 0 and not left.is_empty() and left.id == id:
		left.n -= n
		if left.n <= 0:
			left = {}
	touch()
	return true


func use_hand(n := 1) -> void:
	var s := slots[sel]
	if s.is_empty():
		return
	s.n -= n
	if s.n <= 0:
		slots[sel] = {}
		# Такая же стопка из рюкзака сама ложится в руку.
		for i in range(SIZE - 1, BELT - 1, -1):
			if not slots[i].is_empty() and slots[i].id == s.id:
				slots[sel] = slots[i]
				slots[i] = {}
				break
	touch()


## Вещь из ячейки i - в руку. С пояса её просто берут; из кармана она переходит на свободную петлю или меняется местом с тем, что
## в руке.
func draw_out(i: int) -> void:
	if i != sel and hand().get("lit", false) and left.is_empty():
		left = hand()  # горящий факел не прячут, а берут в другую руку
		slots[sel] = {}
	if i >= BELT:
		var to := sel
		if not slots[sel].is_empty():
			for k in BELT:
				if slots[k].is_empty():
					to = k
					break
		var was := slots[to]
		slots[to] = slots[i]
		slots[i] = was
		i = to
	sel = i
	touch()


## Износ инструмента.
func wear_hand(k := 1.0) -> void:
	var s := slots[sel]
	if s.is_empty():
		return
	var d := Items.get_def(s.id)
	if not d.has("dur"):
		return
	s.d = float(s.get("d", d.dur)) - k
	if s.d <= 0.0:
		G.say(Items.title(s.id) + Lang.t(": сломалось"), "bad")
		G.snd.ui("crack")
		slots[sel] = {}
	touch()


## Есть ли под рукой инструмент такого рода; возвращает лучший.
func tool_of(kind: String) -> Dictionary:
	var best := {}
	var bp := -1.0
	for s in slots + [left]:
		if s.is_empty():
			continue
		var t: Dictionary = Items.get_def(s.id).get("tool", {})
		if t.get("kind", "") == kind and float(t.power) > bp:
			bp = t.power
			best = s
	return best


func warm() -> Vector2:
	var v := Vector2.ZERO
	for k: String in wear:
		if not wear[k].is_empty():
			var w: Dictionary = Items.get_def(wear[k].id).wear
			v += Vector2(w.warm, w.cool)
	return v


func armor() -> float:
	var v := 0.0
	for k: String in wear:
		if not wear[k].is_empty():
			v += Items.get_def(wear[k].id).wear.armor
	return v


func age(sec: float, p: Vector3) -> void:
	for s in slots:
		Food.age(s, sec, p)
	Food.age(left, sec, p)


func save() -> Dictionary:
	return {"slots": slots, "left": left, "wear": wear, "sel": sel}


func restore(d: Dictionary) -> void:
	slots.assign(d.slots)
	left = d.left
	wear = d.wear
	sel = d.sel
	for s: Dictionary in slots + [left] + wear.values():
		if s.has("n"):
			s.n = int(s.n)
		if s.has("id") and not Items.has(s.id):
			s.clear()  # вещь прежней версии
	touch()
