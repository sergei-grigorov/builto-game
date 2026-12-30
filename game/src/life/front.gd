class_name Front
extends RefCounted
## Штабели у самой стройки отряда. Запас один, Squad.store, а здесь - какая его часть уже привезена к месту работы: столько нужного,
## сколько ещё уйдёт. Со склада сюда подносят охапками, строители берут отсюда, а лишнее после стройки уносят обратно.
## Работа называет себя, место и нужду каждый раз, когда раздаёт дела, см. supply.

const NEAR := 9.0  # склад ближе - подвозить незачем, он и есть штабель у стройки
const HANDS := 3  # столько носят разом, остальные строят и добывают
const ARM: Dictionary = {"log": 1, "log_clean": 1, "beam": 2, "plank": 4, "plank_dark": 4, "stick": 8, "stone": 3, "block": 3, "brick": 6}
const STALE := 30000  # мс: столько о стройке не слышно - она кончена

var s: Squad
var key := ""
var at := Vector3.INF  # середина штабелей. INF - склад и так рядом
var asks := {}  # стройка -> {need, t}: что и сколько ещё уйдёт. Леса и сам борт делят одни штабели
var have := {}  # что уже лежит здесь
var gone: Array = []  # взяли на бумаге, а унести ещё не успели: {id, n, till, front}. До тех пор вещи лежат на виду
var _way: Array = []  # охапки в пути сюда: {id, n, q}
var _view: Stash = null
var _sign := 0


func _init(of: Squad) -> void:
	s = of


## Стройка идёт: k - чья, by - где работают, need - что и сколько ей ещё нужно. Отдаёт шаги тому, кому сейчас подносить.
func supply(q: Person, k: String, by: Vector3, need: Dictionary) -> Array:
	_fresh()
	if not asks.has(k) and (not asks.is_empty() and G.flat(by - (at if at != Vector3.INF else s.depot)).length() > NEAR * 2.0 or s.depot == Vector3.INF or by == Vector3.INF):
		return []  # штабели у другой стройки: сюда носят прямо со склада
	if asks.is_empty() and k != key:
		if not _left().is_empty():
			return back(q)  # сперва уносят то, что осталось от прежней
		key = k
		have = {}
		at = Vector3.INF
		if G.flat(by - s.depot).length() > NEAR:
			at = by
			at.y = G.world.top(by.x, by.z)
	asks[k] = {"need": need, "t": Time.get_ticks_msec()}
	return _haul(q)


## Кого давно не слышно, та стройка кончена.
func _fresh() -> void:
	for k: String in asks.keys():
		if Time.get_ticks_msec() - int(asks[k].t) > STALE:
			asks.erase(k)


## Сколько этого лежит у стройки.
func has(id: String) -> int:
	return mini(int(have.get(id, 0)), s.count(id)) if at != Vector3.INF else 0


func _left() -> Array:
	return have.keys().filter(func(id: String) -> bool: return int(have[id]) > 0)


## Сколько показывать здесь и на складе.
func shown(id: String, here: bool) -> int:
	var n := has(id) if here else s.count(id) - has(id)
	for e: Dictionary in gone:
		if e.id == id and e.front == here:
			n += int(e.n)
	return maxi(0, n)


func stamp() -> int:
	return hash([have, gone, at])


## Взять это для дела: шаг к штабелю у стройки, а нет там столько - к складу. Из запаса уже списано, см. Squad.spend.
func lift(q: Person, need: Dictionary, t := 0.6, undo := Callable()) -> Dictionary:
	var id := ""
	for k: String in need:
		if id == "" or int(need[k]) > int(need[id]):
			id = k
	var here := id != "" and at != Vector3.INF and int(have.get(id, 0)) >= int(need[id])
	var took: Array = []
	for k: String in need:
		if int(need[k]) < 1:
			continue
		var from := at != Vector3.INF and int(have.get(k, 0)) >= int(need[k])
		if from:
			have[k] = int(have[k]) - int(need[k])
		var e := {"id": k, "n": int(need[k]), "till": Time.get_ticks_msec() + 45000, "front": from}
		gone.append(e)
		took.append(e)
	var face := _pile(id) if here else s.depot
	var off := func() -> void:
		for e: Dictionary in took:
			gone.erase(e)
	var drop := func() -> void:
		off.call()
		if undo.is_valid():
			undo.call()
	return {"go": _by(q, face) if here else s._by_depot(q), "r": 1.6, "do": "lift", "t": t, "face": face, "carry": "", "undo": drop, "fn": func() -> void:
		off.call()
		G.snd.at("place_wood2", face, -8.0)}


## Поднести со склада охапку того, чего у стройки не хватает.
func _haul(q: Person) -> Array:
	_way = _way.filter(func(e: Dictionary) -> bool: return is_instance_valid(e.q) and not (e.q as Person)._steps.is_empty() and (e.q as Person)._steps.any(func(st: Dictionary) -> bool: return st.has("front")))
	if at == Vector3.INF or _way.size() >= HANDS:
		return []
	var want := {}
	for k: String in asks:
		for id: String in asks[k].need:
			want[id] = int(want.get(id, 0)) + int(asks[k].need[id])
	for id: String in want:
		var lie := int(have.get(id, 0))
		var most := SitePile.most(id)
		var lack := mini(int(want[id]), most) - lie
		var spare := s.count(id) - lie
		for e: Dictionary in _way:
			if e.id == id:
				lack -= int(e.n)
				spare -= int(e.n)
		var n := mini(mini(lack, spare), int(ARM.get(id, 4)))
		if n < 1:
			continue
		var e := {"id": id, "n": n, "q": q}
		_way.append(e)
		var k := key
		var from := s.depot
		var to := _pile(id)
		var off := func() -> void: _way.erase(e)
		return [{"front": true, "go": s._by_depot(q), "r": 1.6, "do": "lift", "t": 0.6, "face": from, "carry": "", "undo": off, "fn": func() -> void: G.snd.at("place_wood2", from, -8.0)},
			{"front": true, "go": _by(q, to), "r": 1.6, "do": "drop", "t": 0.6, "face": to, "carry": id, "wait": 60.0, "undo": off, "fn": func() -> void:
				off.call()
				if key == k:
					have[id] = int(have.get(id, 0)) + n
				G.snd.at("place_wood" if id in ["log", "plank", "beam"] else "place_stone", to, -5.0)}]
	return []


## Стройка кончена, а материал остался: уносят на склад.
func back(q: Person) -> Array:
	_fresh()
	if at == Vector3.INF or not asks.is_empty():
		return []
	for id: String in _left():
		var n := mini(has(id), int(ARM.get(id, 4)))
		if n < 1:
			have.erase(id)
			continue
		have[id] = int(have[id]) - n
		var e := {"id": id, "n": n, "till": Time.get_ticks_msec() + 45000, "front": true}
		gone.append(e)
		var from := _pile(id)
		var off := func() -> void: gone.erase(e)
		return [{"go": _by(q, from), "r": 1.6, "do": "lift", "t": 0.6, "face": from, "carry": "", "undo": off, "fn": off}, s._put_step(q, id, 0, id)]
	return []


## Раз в секунду: показать, что лежит, и убрать, когда стройки больше нет.
func tick() -> void:
	var now := Time.get_ticks_msec()
	gone = gone.filter(func(e: Dictionary) -> bool: return int(e.till) > now)
	_fresh()
	if key != "" and asks.is_empty() and (_left().is_empty() or at == Vector3.INF or at.distance_to(G.player.global_position) > Stash.REACH):
		key = ""
		have = {}
		at = Vector3.INF
	if at == Vector3.INF:
		if _view:
			_view.queue_free()
			_view = null
		return
	var sign_ := hash([stamp(), s.store, at.distance_to(G.player.global_position) < Stash.REACH])
	if sign_ == _sign and _view:
		return
	_sign = sign_
	if _view == null:
		_view = Stash.new(s, self)
		G.folk.add_child(_view)
	_view.show_all()


func clear() -> void:
	if is_instance_valid(_view):
		_view.queue_free()
	_view = null
	have = {}
	key = ""
	at = Vector3.INF


## Где лежит штабель этого: пока его нет, посередине.
func _pile(id: String) -> Vector3:
	var p: Vector3 = _view.spot_of(id) if is_instance_valid(_view) else Vector3.INF
	return p if p != Vector3.INF else at


func _by(q: Person, c: Vector3) -> Vector3:
	var d := (q.global_position - c) * Vector3(1, 0, 1)
	d = d.normalized() if d.length() > 0.3 else Vector3.RIGHT
	var p := c + d.rotated(Vector3.UP, float(q.seed_v % 7 - 3) * 0.2) * 1.6
	p.y = G.world.top(p.x, p.z)
	return p


func save() -> Dictionary:
	return {"k": key, "at": G.arr(at), "have": have.duplicate()} if at != Vector3.INF and not _left().is_empty() else {}


func restore(d: Dictionary) -> void:
	if d.is_empty():
		return
	key = d.k
	at = G.vec(d.at)
	have = d.have
