class_name Tents
extends RefCounted
## Шалаши и лежанки ставят и снимают руками: принёс жердей - вкопал, связал, накрыл лапником; снимают так же, по детали. Пока игрок
## не видит, это делается по часам, то есть сразу. Начатое на виду и брошенное так и стоит недоделанным, пока за него не возьмутся
## снова или пока не отвернутся. Кто руками: люди отряда, путники, ватага, жители.

const PAIR := 2  # деталей за один приём
const LOAD := 6  # деталей в охапке
const HANDS := 3  # больше к одному шалашу не подступиться

var list: Array[Dictionary] = []  # {up, rest: [[вещь, место, размер, данные]] или [номера], ids, at, by, v, after, no}
var _t := 0.0
static var _no := 0


## Поставить. pieces - [[вещь, место, размер, данные]], ids - сюда лягут номера, after - когда стоит. Возвращает дело; пусто - уже стоит.
func up(pieces: Array, ids: Array, at: Vector3, men: Array, after := Callable(), v := {}) -> Dictionary:
	_no += 1
	var j := {"up": true, "rest": pieces, "ids": ids, "at": at, "v": v, "after": after, "no": _no}
	if not G.player.active or Rim.hidden(at) or men.is_empty() and v.is_empty():
		_all(j)
		return {}
	list.append(j)
	_call(j, men)
	return j


## Снять детали с этими номерами.
func down(ids: Array, at: Vector3, men: Array, v := {}) -> void:
	_no += 1
	var j := {"up": false, "rest": ids.filter(func(i: int) -> bool: return G.build.parts.has(i)), "ids": [], "at": at, "v": v, "after": Callable(), "no": _no}
	if j.rest.is_empty():
		return
	if not G.player.active or Rim.hidden(at):
		_all(j)
		return
	for i: int in j.rest:
		(G.build.parts[i] as Build.Piece).data.packed = 1  # после загрузки такие убирают: см. clean
	(j.rest as Array).sort_custom(func(a: int, b: int) -> bool: return (G.build.parts[a] as Build.Piece).xf.origin.y > (G.build.parts[b] as Build.Piece).xf.origin.y)
	list.append(j)
	_call(j, men)


## Уже снимают: в лагерь эту деталь не считают.
static func packed(p: Build.Piece) -> bool:
	return p.data.has("packed")


## Недоснятое к загрузке мира убрано.
static func clean() -> void:
	G.build.lifting = true
	for id: int in G.build.parts.keys():
		if packed(G.build.parts[id]):
			G.build.remove(id)
	G.build.lifting = false


func _call(j: Dictionary, men: Array) -> void:
	var n := 0
	for q: Variant in men:
		if n < HANDS and is_instance_valid(q) and not (q as Person).dead and (q as Person).is_inside_tree() and G.flat((q as Person).global_position).distance_to(G.flat(j.at)) < 32.0:
			(q as Person).assign(steps(q, j))
			n += 1


## Сколько рук занято этим делом.
static func hands(j: Dictionary) -> int:
	var n := 0
	for q: Variant in G.folk.people:
		if is_instance_valid(q) and not (q as Person)._steps.is_empty() and int((q as Person)._steps[-1].get("tent", 0)) == int(j.no):
			n += 1
	return n


## Шаги одного человека: сходил за охапкой, поставил; или разобрал и сложил в узел.
func steps(q: Person, j: Dictionary) -> Array:
	var at: Vector3 = j.at
	var a := float(q.seed_v % 628) * 0.01
	var side := at + Vector3(cos(a), 0, sin(a)) * 2.1
	side.y = G.world.top(side.x, side.z)
	if not j.up:
		return [{"go": side, "r": 1.0, "do": "lift", "t": 60.0, "face": at, "carry": "", "wait": 30.0, "tent": j.no, "each": func() -> bool: return not _near(q, j) or _turn(j), "fn": Callable()}]
	var out := []
	var far := at + Vector3(cos(a), 0, sin(a)) * 6.5
	far.y = G.world.top(far.x, far.z)
	for i in clampi(ceili(float((j.rest as Array).size()) / LOAD), 1, 5):
		var beats := [0]
		out.append({"go": far.lerp(side, i * 0.12), "r": 1.6, "do": "lift", "t": 1.8, "face": far, "carry": "", "wait": 15.0, "tent": j.no, "fn": Callable()})
		out.append({"go": side, "r": 1.0, "do": "tie", "t": 60.0, "face": at, "carry": "stick" if i == 0 else "bough_fir", "wait": 15.0, "tent": j.no, "each": func() -> bool:
			beats[0] += 1
			return not _near(q, j) or _turn(j) or int(beats[0]) * PAIR >= LOAD, "fn": func() -> void:
			if (j.rest as Array).is_empty() and is_instance_valid(q):
				q._steps.clear()})
	return out


## Дошёл ли до шалаша: издали не ставят и не снимают.
static func _near(q: Variant, j: Dictionary) -> bool:
	return is_instance_valid(q) and G.flat((q as Person).global_position).distance_to(G.flat(j.at)) < 4.5


## Один приём: пара деталей. true - больше нечего.
func _turn(j: Dictionary) -> bool:
	for i in PAIR:
		if not (j.rest as Array).is_empty():
			_one(j, true)
	if (j.rest as Array).is_empty():
		_over(j)
		return true
	return false


func _one(j: Dictionary, loud := false) -> void:
	var e: Variant = (j.rest as Array).pop_front()
	if j.up:
		(j.ids as Array).append(G.build.add(e[0], e[1], e[2], (e[3] as Dictionary).duplicate(), true))
		if loud:
			G.snd.at("place_wood", (e[1] as Transform3D).origin, -9.0)
	elif G.build.parts.has(e):
		if loud:
			G.snd.at("place_wood2", (G.build.parts[e] as Build.Piece).xf.origin, -9.0)
		G.build.lifting = true
		G.build.remove(e)
		G.build.lifting = false


func _over(j: Dictionary) -> void:
	if j.get("done", false):
		return
	j.done = true
	list.erase(j)
	if (j.after as Callable).is_valid():
		(j.after as Callable).call()


func _all(j: Dictionary) -> void:
	while not (j.rest as Array).is_empty():
		_one(j)
	_over(j)


## Передумали ставить: что стоит, то стоит.
func drop(j: Dictionary) -> void:
	list.erase(j)


func tick(dt: float) -> void:
	_t -= dt
	if _t > 0.0 or list.is_empty():
		return
	_t = 1.0
	for j in list.duplicate():
		if Rim.hidden(j.at) or G.flat(j.at).distance_to(G.flat(G.player.global_position)) > 140.0:
			_all(j)
		elif not (j.v as Dictionary).is_empty() and Tents.hands(j) == 0:
			_call(j, Freight.idlers(j.v))


# --- из чего


## Шалаш по чертежу Trek.frame и beds лежанок в нём. data - метки деталей.
static func hut(b: Transform3D, beds: int, data: Dictionary, gap := Pitch.BED) -> Array:
	var out := []
	var roof := []
	for q: Array in Trek.frame():
		(roof if q[0] == "bough_fir" else out).append([q[0], b * (q[1] as Transform3D), q[2], data])
	# Жерди, под ними лежанки, а лапник последним: спать можно и под недокрытым.
	for i in beds:
		var o := b * Vector3((i - (beds - 1) * 0.5) * gap, 0.09, 0)
		o.y = G.world.top(o.x, o.z) + 0.07
		var d := data.duplicate()
		d.erase("nail")
		out.append(["bedroll", Transform3D(b.basis, o), Items.get_def("bedroll").part.size, d])
	out.append_array(roof)
	return out
