class_name Dinghy
## Лодка деревни и игрока: на козлах, вверх днищем и на воде - одни и те же детали одного чертежа. Чертёж Shipwright считает один раз,
## дальше раздаём копии. Своё у каждой лодки - номера киля и рангоута: по ним детали и канаты находят друг друга.
## Деталь здесь - [вещь, место в осях киля, размер, данные, шаг постройки] и, если помята, прочность. x киля смотрит к носу.

const KINDS: Array[String] = ["boat", "sailboat"]
const SHIPS: Array[String] = ["dinghy", "longboat"]  # шлюпки больших судов: тоже по образцу и с общей сеткой
const SHORT := 9.6  # длиннее - уже не лодка
const TURN := Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)), Vector3.ZERO)  # из осей киля в оси судна: нос - к -z

static var _all := {}  # вид -> образец
static var _coat := {}  # вид -> сетки лодки на воде: у всех целых лодок они одни
static var _lock := Mutex.new()


## Слепить загодя в рабочем потоке: посреди игры чертёж и сетка - это рывок. По одной лодке за раз и в очереди долгих дел: все подряд
## они занимали поток на десятки секунд, а земля, дома и гамаки ждали.
static func warm(i := 0) -> void:
	var list := KINDS + SHIPS
	if i < list.size():
		coat(list[i])
		G.job(warm.bind(i + 1), true, Vector3.INF, true)
	else:
		flipped()
		(func() -> void: _busy = false).call_deferred()


static var _busy := false


## Готовы ли чертёж и сетка. Нет - их лепит рабочий поток, спроси попозже.
static func ready() -> bool:
	_lock.lock()
	var ok := G.peek(G._once, "boat/flipped") != null and KINDS.all(func(k: String) -> bool: return _coat.has(k))
	_lock.unlock()
	if not ok and not _busy:
		_busy = true
		G.job(warm, true, Vector3.INF, true)
	return ok


static func known(kind: String) -> bool:
	_lock.lock()
	var out := _all.has(kind)
	_lock.unlock()
	return out


## Образец в порядке постройки: общий, его только читают.
static func sample(kind: String) -> Array:
	_lock.lock()
	var had: Variant = _all.get(kind)
	_lock.unlock()
	if had != null:
		return had
	var out := []
	for p: Build.Piece in Shipwright.parts(kind):
		var d := p.data.duplicate(true)
		d.nail = true
		out.append([p.item, p.xf, p.size, d, _rank(p)])
	out.sort_custom(func(a: Array, b: Array) -> bool:
		return a[4] < b[4] if a[4] != b[4] else (a[1] as Transform3D).origin.x > (b[1] as Transform3D).origin.x)
	# Шаги подряд, без пропусков.
	var n := -1
	var was := -1
	for q: Array in out:
		n += int(q[4] != was)
		was = q[4]
		q[4] = n
	_lock.lock()
	_all[kind] = out
	_lock.unlock()
	return out


## За чем что идёт: киль, шпангоуты от середины, корма, пояса обшивки снизу вверх по бортам, планширь, слань, банки, руль, мачта, вёсла.
static func _rank(p: Build.Piece) -> int:
	match str(p.data.get("form", "")):
		"keel":
			return 0
		"rib":
			return 1 + roundi(absf(float(p.data.x)) / 1.3)
		"skin":
			return 9 if int(p.data.side) == 0 else 10 + int(p.data.row) * 2 + int(int(p.data.side) > 0)
		"cap":
			return 60 + int(int(p.data.side) > 0)
		"deck":
			return 70 + int(p.xf.origin.x < 0.0)
		"thwart":
			return 80 - roundi(float(p.data.x))
		"lock", "grate":
			return 90
		"rudder":
			return 91
		"oars":
			return 99
		"kit":
			return 100
	return 95 if p.item == "mast" else 96


## Детали новой лодки. key - её номер: с одним номером копии выходят одинаковыми, и постройка узнаёт свои доски после загрузки.
static func fresh(kind: String, key := 0) -> Array:
	return copy(sample(kind), key if key != 0 else Rig.fresh())


## Та же лодка со своими номерами.
static func copy(list: Array, key: int) -> Array:
	var ids := {}
	var id := func(old: Variant) -> int:
		if not ids.has(int(old)):
			ids[int(old)] = (key + ids.size()) & 0x3fffffff
		return ids[int(old)]
	var out := []
	for q: Array in list:
		var d: Dictionary = (q[3] as Dictionary).duplicate(true)
		for k: String in ["rid", "keel", "mast"]:
			if d.has(k):
				d[k] = id.call(d[k])
		for k: String in ["a", "b"]:
			if d.has(k) and str(q[0]) == "line":
				d[k][0] = id.call(d[k][0])
		var e := q.duplicate()
		e[3] = d
		out.append(e)
	return out


# --- записать и сверить


## Снять лодку с натуры: детали в осях её киля. Метки стройки (чья, на каких козлах) остаются на берегу.
static func survey(pieces: Array) -> Array:
	var inv := Transform3D.IDENTITY
	for p: Build.Piece in pieces:
		if p.data.get("form", "") == "keel":
			inv = p.xf.affine_inverse()
	var out := []
	for p: Build.Piece in pieces:
		if p.data.has("prop"):
			continue
		var d := p.data.duplicate(true)
		for k in MARKS:
			d.erase(k)
		out.append([p.item, (inv * p.xf).orthonormalized(), p.size, d, 0, p.hp])
	return out


## Опись деталей без номеров и меток стройки: {приметы: [[место, размер], ...]}. Цвет, подрубленные доски, вёсла - всё в приметах.
static func census(list: Array) -> Dictionary:
	var out := {}
	for q: Array in list:
		(out.get_or_add(_mark(q[0], q[3]), []) as Array).append([(q[1] as Transform3D).origin, q[2]])
	return out


## Одна ли это лодка: те же детали на тех же местах. Порядок не важен, волосок в размерах тоже.
static func same(a: Array, b: Array) -> bool:
	return a.size() == b.size() and _fits(a, census(b))


static func _fits(list: Array, free: Dictionary) -> bool:
	for q: Array in list:
		var spots: Array = free.get(_mark(q[0], q[3]), [])
		var hit := false
		for i in spots.size():
			if (spots[i][0] as Vector3).distance_to((q[1] as Transform3D).origin) < 0.03 and (spots[i][1] as Vector3).distance_to(q[2]) < 0.03:
				spots.remove_at(i)
				hit = true
				break
		if not hit:
			return false
	return true


## Отличается ли лодка от образца: её перекрасили, проломили, сняли вёсла.
static func altered(list: Array, kind := "boat") -> bool:
	return not same(list, sample(kind))


static func pack(list: Array) -> Array:
	return list.map(func(q: Array) -> Array: return [q[0], G.xf_arr(q[1]), G.arr(q[2]), q[3], 0, float(q[5]) if q.size() > 5 else -1.0])


static func unpack(list: Array) -> Array:
	return list.map(func(q: Array) -> Array: return [q[0], G.arr_xf(q[1]), G.vec(q[2]), (q[3] as Dictionary).duplicate(true), 0] + ([float(q[5])] if float(q[5]) >= 0.0 else []))


const MARKS: Array[String] = ["folk", "skiff", "hull", "legs"]  # метки стройки
const LOOSE: Array[String] = ["rid", "keel", "mast", "ver", "foul", "ballast", "load", "gun", "nail", "rise", "blow"]  # это у каждой лодки своё


## Приметы детали без номеров.
static func _mark(item: String, d: Dictionary) -> int:
	var o := d.duplicate(true)
	for k in LOOSE + MARKS:
		o.erase(k)
	if item == "line":
		for k: String in ["a", "b"]:
			o[k][0] = 0
		o.erase("role")
	return hash([item, o])


static var _tally := {}  # вид -> опись образца


static func keel_of(v: Vehicle) -> Build.Piece:
	for p in v.parts:
		if p.data.get("form", "") == "keel":
			return p
	return null


## Точно ли это лодка по чертежу, без единой переделки: "boat", "sailboat" или пусто.
static func stock(v: Vehicle) -> String:
	if v._len > 10.6 or not v._keeled:
		return ""
	var inv := keel_of(v).xf.affine_inverse()
	for kind in KINDS + SHIPS:
		if sample(kind).size() != v.parts.size():
			continue
		if not _tally.has(kind):
			_tally[kind] = census(sample(kind))
		if _fits(v.parts.map(func(p: Build.Piece) -> Array: return [p.item, inv * p.xf, p.size, p.data]), (_tally[kind] as Dictionary).duplicate(true)):
			return kind
	return ""


# --- на воду


## Сетки целой лодки. Лепятся один раз на все.
static func coat(kind: String) -> Dictionary:
	_lock.lock()
	var had: Dictionary = _coat.get(kind, {})
	_lock.unlock()
	if had.is_empty():
		var got: Variant = Baked.take("boat/coat_" + kind)
		if got != null:
			had = got
		else:
			var list := []
			for q: Array in sample(kind):
				if Shaped.of(q[3]) and q[3].form != "rudder":
					list.append(_piece(q, TURN))
			had = Shaped._press(list, Shaped._head(list)[0])
		_lock.lock()
		_coat[kind] = had
		_lock.unlock()
	return had


static func _piece(q: Array, turn := Transform3D.IDENTITY) -> Build.Piece:
	var p := Build.Piece.new()
	p.item = q[0]
	p.xf = turn * (q[1] as Transform3D)
	p.size = q[2]
	p.data = q[3]
	return p


## Лодка по чертежу берёт готовые сетки, а не лепит свои.
static func dress(v: Vehicle, kind: String) -> void:
	if kind == "":
		return
	var list := v.parts.filter(func(p: Build.Piece) -> bool: return Shaped.of(p.data) and p.data.form != "rudder")
	var k := int(keel_of(v).data.get("rid", 0))
	var h := Shaped._head(list)
	var pics := {}
	var by := Shaped._tiers(list, h[0])
	var ready := coat(kind)
	for g: float in ready:
		pics[g] = (ready[g] as Array).duplicate()
		pics[g][2] = hash((by[g] as Array).map(func(p: Build.Piece) -> Array: return [p.get_instance_id(), p.data.get("ver", 0)]))
	Shaped._baked[[v.get_instance_id(), k]] = [h[1], pics]

## Лодка в мире из этих деталей. at - место киля в осях судна: нос к -z.
static func launch(list: Array, at: Transform3D, folk := "") -> Vehicle:
	var v := Vehicle.new()
	v.transform = at
	v.folk = folk
	var later := v.assemble(list.map(func(q: Array) -> Build.Piece: return _piece(q)), TURN)
	for i in list.size():
		if (list[i] as Array).size() > 5:
			v.parts[i].hp = list[i][5]
	for p in later:
		v._shape(p)
	dress(v, stock(v))
	G.game.vehicles.add_child(v)
	v.reset_physics_interpolation()
	return v


## Лодка ли это: короткое судно на киле, у которого правят вёслами или румпелем, а не штурвалом.
static func of(v: Vehicle) -> bool:
	return v._len < SHORT and v._keeled and not v.rows.is_empty()


## Место в лодке для команды: [точка в осях судна, лицом к корме ли]. Первый гребёт, второй сидит на корме у румпеля; под парусом - наоборот.
static func post(v: Vehicle, i: int) -> Array:
	var bench := v.parts.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == "thwart")
	if bench.is_empty():
		return [Vector3(0, 0.05, [0.22, -0.12][i % 2] * v._len), false]
	bench.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return a.xf.origin.z < b.xf.origin.z)
	var rower: Build.Piece = bench[0]
	for p: Build.Piece in bench:
		if v.rows.any(func(r: Rowing) -> bool: return is_instance_valid(r) and absf(float(r.piece.data.at) - float(p.data.x)) < 0.1):
			rower = p
			break
	var sails := not v.rig.spars.is_empty()
	var aft: bool = (i == 0) == sails
	var seat: Build.Piece = bench[-1] if aft else rower
	return [seat.xf.origin - Vector3(0, 0.10, 0), not aft and not sails]


# --- вверх днищем


## Перевёрнутая лодка одной сеткой: лежит бортами на песке. Вёсла кладут рядом отдельно.
static func flipped(list := []) -> ArrayMesh:
	return G.once("boat/flipped", Baked.mesh.bind("boat/flipped", _turned_up.bind([]))) if list.is_empty() else _turned_up(list)


static func _turned_up(list: Array) -> ArrayMesh:
	var all := Shaped.Soup.new()
	var low := INF
	var turn := Transform3D(Basis(Vector3.BACK, PI) * TURN.basis, Vector3.ZERO)
	for q: Array in list if not list.is_empty() else sample("boat"):
		if not Shaped.of(q[3]) or q[3].form in ["oars", "kit"]:
			continue
		var s := Shaped.soup(q[0], q[2], q[3], true)
		var t := turn * (q[1] as Transform3D)
		var v := t * s.v
		if q[3].form in ["cap", "skin"]:
			for p in v:
				low = minf(low, p.y)
		all.v.append_array(v)
		all.n.append_array(Transform3D(t.basis, Vector3.ZERO) * s.n)
		all.c.append_array(s.c)
		all.uv.append_array(s.uv)
		all.uv2.append_array(s.uv2)
	all.v = Transform3D(Basis.IDENTITY, Vector3(0, -low, 0)) * all.v
	return Shaped.stepped(all)


# --- миры прежних версий


## Лодка деревни старого вида: дощатый ящик со штурвалом. Возвращает, какой её заменить; пусто - не она.
static func legacy(d: Dictionary) -> String:
	var parts: Array = d.parts
	if str(d.get("folk", "")) == "" or parts.size() > 40:
		return ""
	var helm := false
	for q: Array in parts:
		if (q[3] as Dictionary).has("form") or (q[3] as Dictionary).has("raft"):
			return ""
		helm = helm or str(q[0]) == "helm"
	if not helm:
		return ""
	return "sailboat" if parts.any(func(q: Array) -> bool: return str(q[0]) == "yard") else "boat"


## Недостроенные лодки старого вида: на стапеле и на козлах. Снять старые доски, работу продолжат по новому чертежу.
static func renew() -> void:
	var slips := {}
	for k: String in G.folk.villages:
		var v: Dictionary = G.folk.villages[k]
		var done: Array = v.get("done", [])
		for s: Dictionary in Beach.spots(v, "skiff"):
			if int(s.get("rid", 0)) == 0 and int(s.n) > 0:
				# Деталей в той лодке было пятнадцать: продолжат с того же места по доле сделанного.
				var all := Beach.parts(v, s)
				s.n = Beach.upto(all, int(float(all[-1][4]) * minf(1.0, int(s.n) / 15.0)))
				s.on = 0
		if v.has("keel") and not done.is_empty() and done[-1] in KINDS and ((v.get("queue", []) as Array).any(func(q: Array) -> bool: return str(q[0]) == "helm")):
			slips[k] = v
	var old := []
	for id: int in G.build.parts:
		var p: Build.Piece = G.build.parts[id]
		if p.data.has("form") or p.folk == 0:
			continue
		if p.data.has("skiff") and not p.data.has("v2") or p.data.has("hull") and slips.values().any(func(v: Dictionary) -> bool: return (v.site as Vector3).distance_to(p.xf.origin) < 9.0):
			old.append(id)
	G.build.lifting = true
	for id: int in old:
		if G.build.parts.has(id):
			G.build.remove(id)
	G.build.lifting = false
	for v: Dictionary in slips.values():
		v.queue = (v.queue as Array).filter(func(q: Array) -> bool: return not (q[3] as Dictionary).has("hull"))
		v.queue.append_array(laid(v.done[-1], G.arr_xf(v.keel)))
		v.plan = (v.queue as Array).duplicate()


## Лодка на стапеле деревни: детали в мире, если днище опустить на подпорки в base.
static func laid(kind: String, base: Transform3D) -> Array:
	var out := []
	var turn := TURN
	turn.origin.y = Shaped.KEEL.x * 0.5 - 0.03
	for q: Array in fresh(kind):
		q[3].hull = 1
		out.append([q[0], base * turn * (q[1] as Transform3D), q[2], q[3]])
	return out
