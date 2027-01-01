class_name Hold
## Трюм: припасы лежат в тюках и на палетах, привязанных к палубе или просто сложенных на судне. Отсюда берут кок, плотник
## и остальные, сюда же матросы складывают добытое на берегу.

const RAW: Dictionary = {"meat": "meat_cooked", "fish_cod": "fish_cooked", "fish_trout": "fish_cooked", "fish_carp": "fish_cooked", "potato": "potato", "carrot": "carrot", "cabbage": "cabbage", "mushroom": "mushroom", "grain": "bread", "corn": "corn"}

static var _seen: Dictionary = {}  # судно -> [когда смотрели, что нашли]


## Все места груза на судне: сами записи вещей с их содержимым.
static func boxes(v: Vehicle) -> Array:
	var now := Time.get_ticks_msec()
	var was: Array = _seen.get(v.get_instance_id(), [])
	# Поставили или сняли ящик - считаем заново сразу: иначе только что внесённого в трюме будто нет.
	if not was.is_empty() and now < int(was[0]) and int(was[2]) == v.parts.size() and int(was[3]) == G.loose.get_child_count():
		return was[1]
	var out := []
	for p in v.parts:
		if p.fix == "lashed" and p.data.has("st") and Cargo.is_cargo(p.data.st.id) and not Ration.private(p.data.st):
			out.append(p.data.st)
	var inv := v.global_transform.affine_inverse()
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b == null or b.is_queued_for_deletion() or not Cargo.is_cargo(b.st.id) or Ration.private(b.st):
			continue
		var q := inv * b.global_position
		if absf(q.x) < v._wide * 0.5 + 0.4 and absf(q.z) < v._len * 0.5 + 0.5 and q.y > -3.0 and q.y < 14.0:
			out.append(b.st)
	if _seen.size() > 12:
		_seen.clear()
	_seen[v.get_instance_id()] = [now + 1500, out, v.parts.size(), G.loose.get_child_count()]
	return out


static func count(v: Vehicle, id: String) -> int:
	var n := 0
	for st: Dictionary in boxes(v):
		for q: Dictionary in st.get("load", []):
			if q.id == id:
				n += int(q.get("n", 1))
	return n


## Сколько этого в самом трюме, не считая кранцев и бочонков у пушек.
static func below(v: Vehicle, id: String) -> int:
	var n := 0
	for st: Dictionary in boxes(v):
		for q: Dictionary in st.get("load", []) if not Stock.has(st.id) else []:
			if q.id == id:
				n += int(q.get("n", 1))
	return n


static func take(v: Vehicle, id: String, n := 1) -> bool:
	if count(v, id) < n:
		return false
	var list := boxes(v)
	if id in ["stone", "gunpowder"]:
		# Из трюма берут вперёд, чем от пушек.
		list = list.filter(func(st: Dictionary) -> bool: return not Stock.has(st.id)) + list.filter(func(st: Dictionary) -> bool: return Stock.has(st.id))
	for st: Dictionary in list:
		var load: Array = st.get("load", [])
		for q: Dictionary in load.duplicate():
			if q.id == id and n > 0:
				var k := mini(n, int(q.get("n", 1)))
				q.n = int(q.get("n", 1)) - k
				n -= k
				if int(q.n) <= 0:
					load.erase(q)
	redraw(v)
	return true


## Кучи навалом показывают то, что в них осталось.
static func redraw(v: Vehicle) -> void:
	if boxes(v).any(func(st: Dictionary) -> bool: return st.id == Burden.ID):
		Burden.settle(v)


## Уложить, где есть место: сперва в подходящую тару, потом куда влезет. Нет места - сколько не влезло, вернём.
static func put(v: Vehicle, id: String, n: int, own := false) -> int:
	var want := Cargo.box_for(id)
	var soft := ["crate", "trunk"] if want in ["crate", "trunk"] else [want]
	for pass_ in 1 if own else 2:
		for st: Dictionary in boxes(v):
			if (st.id in soft) == (pass_ == 0) and not Cargo.foul(st, id):
				n = Cargo.pack(st, {"id": id, "n": n})
				if n <= 0:
					redraw(v)
					return 0
	redraw(v)
	return n


## Погрузить всё: не хватает тары - матросы сколачивают ещё и крепят. Возвращает, что не влезло.
static func stow(v: Vehicle, id: String, n: int) -> int:
	# В шлюпке каждый ящик отнимает место у людей: пока свободны нос и корма, груз кладут в свою тару - еду в бочонок, мягкое в тюк, -
	# а дальше набивают ту, что уже стоит, чем бы она ни была занята.
	var open := not benches(v).is_empty() or v.is_raft()
	var tight := open and v.parts.filter(func(p: Build.Piece) -> bool: return p.fix == "lashed").size() >= 3
	n = put(v, id, n, not tight)
	for i in 6:
		if n <= 0 or not more(v, Cargo.box_for(id, 0 if open else boxes(v).size())):
			break
		n = put(v, id, n, not tight)
	return put(v, id, n) if n > 0 else 0


## Открытая лодка или плот: весь груз на виду, и места в ней немного.
static func plain(v: Vehicle) -> bool:
	return v.is_raft() or not benches(v).is_empty()


## Положить в лодку саму вещь, без тары: к таким же, пока куча не высока, потом на свободное место. Длинное ложится на дно под
## банки, и больше, чем там войдёт, его не берут. Остальному совсем негде - досыпают в кучи и в ту тару, что уже стоит. Возвращает,
## что не влезло.
static func heap(v: Vehicle, id: String, n: int) -> int:
	var long := Burden.is_long(id)
	var mine := v.parts.filter(func(p: Build.Piece) -> bool: return p.fix == "lashed" and p.data.has("st") and p.data.st.id == Burden.ID and p.data.has("floor") == long).map(func(p: Build.Piece) -> Dictionary: return p.data)
	for d: Dictionary in mine:
		var k := _grows(d.st, G.vec(d.room), id, n)
		n -= k - Cargo.pack(d.st, {"id": id, "n": k}) if k > 0 else 0
	while n > 0:
		var q := bed(v, Burden.size_of(id), n) if long else {}
		var old: Build.Piece = null
		if long and q.is_empty() and mine.size() == 1:
			# Бревно длиннее досок, что уже лежат: перекладывают всё вместе, если войдёт.
			for p in v.parts:
				if p.fix == "lashed" and is_same(p.data, mine[0]):
					old = p
			if old == null or Burden.size_of(id).x <= G.vec(old.data.room).x:
				break
			v.detach(old)
			q = bed(v, Burden.size_of(id), n)
		var room: Vector3 = Burden.HEAP if not long else q.get("room", Vector3.ZERO)
		var st := {"id": Burden.ID, "n": 1, "load": (old.data.st.load as Array).duplicate(true) if old else []}
		var k := 0 if long and q.is_empty() else _grows(st, room, id, n)
		k = maxi(1, k) if old == null and not (long and q.is_empty()) else k
		k -= Cargo.pack(st, {"id": id, "n": k}) if k > 0 else 0
		if k <= 0:
			if old:
				v.attach("lashed", v.global_transform * old.xf, old.size, old.data)
			break
		if old:
			mine.clear()
		var data := {"st": st, "ropes": 1, "made": 1, "room": G.arr(room), "seen": hash(st.load)}
		var size := Burden.size(st.load, room)
		if long:
			data.floor = 1
			v.attach("lashed", v.global_transform * Transform3D(Basis(Vector3.UP, PI * 0.5), (q.at as Vector3) + Vector3(0, size.y * 0.5, 0)), size, data)
			_seen.erase(v.get_instance_id())
		elif not more(v, Burden.ID, data, size):
			break
		n -= k
		mine.append(data)
	Burden.settle(v)
	if long:
		return n  # выше банок не наваливают: гребцам сидеть
	for d: Dictionary in mine:
		if n > 0:
			n = Cargo.pack(d.st, {"id": id, "n": n})
	Burden.settle(v)
	return put(v, id, n) if n > 0 else 0


## Сколько таких ещё ляжет в кучу, чтобы она не стала выше своего места.
static func _grows(st: Dictionary, room: Vector3, id: String, n: int) -> int:
	var all := 0
	for q: Dictionary in st.load:
		all += int(q.get("n", 1))
	var s := Burden.size_of(id)
	var tall := s.y  # бревно чуть толще просвета под банками, и его кладут всё равно, а штабель досок выше банок не поднимают
	for q: Dictionary in st.load:
		tall = maxf(tall, Burden.size_of(q.id).y)
	if s.x * s.y * s.z > 0.004:
		n = mini(n, Burden.DRAWN - all)  # крупного больше не рисуем: дальше начинают новую кучу
	var lo := 0
	while lo < n:
		var k := (lo + n + 1) / 2
		var box := Burden.size((st.load as Array) + [{"id": id, "n": k}], room)
		if box.y <= room.y + 0.01 if room.x < Burden.LONG else box.y <= maxf(room.y, tall) + 0.02 and box.z <= room.z + 0.03:
			lo = k
		else:
			n = k - 1
	return lo


## Где в лодке лечь длинному: {at - середина низа, room}. В шлюпке - на дне под банками, на плоту - у борта. Пусто - занято или коротко.
static func bed(v: Vehicle, size: Vector3, n := 1) -> Dictionary:
	var long := size.x
	if v.is_raft():
		var r := Rafting._whole(v)
		for side: float in [1.0, -1.0]:
			var at := Vector3(r.get_center().x + side * (r.size.x * 0.5 - 0.19), RaftOrder.top(v), r.get_center().y)
			if long < r.size.y + 0.8 and r.size.x > 1.5 and int(_under(v, at, Vector2(0.15, long * 0.5))[1]) == 0 and float(_under(v, at, Vector2(0.15, long * 0.5))[0]) < at.y + 0.02:
				return {"at": at, "room": Vector3(long + 0.05, 0.5, 0.34)}
		return {}
	var all := Berth.levels(v)
	var seats := benches(v)
	if all.is_empty() or seats.is_empty():
		return {}
	var y := float(all[0].y)
	var wide: Dictionary = all[0].wide
	var low := INF
	for p in v.parts:
		if p.data.get("form", "") == "thwart":
			low = minf(low, p.xf.origin.y - p.size.y * 0.5)
	if low - y < 0.12:
		return {}
	# Одним штабелем, а много - двумя встык, если хватает длины.
	var one := long + 0.03
	var two := long * 2.0 + 0.03
	var lots := n > maxi(1, int((low - y + 0.01) / size.y)) * int(0.92 / size.z)
	for l: float in [two, one] if lots else [one]:
		var best := {}
		var bs := 0.17
		for i in 25:
			var z := (float(seats[0]) + float(seats[-1])) * 0.5 + (i - 12) * 0.1
			var half := 0.48
			for c in range(floori((z - l * 0.5) / 0.25), ceili((z + l * 0.5) / 0.25)):
				var w: Array = wide.get(c, [0.0, 0.0])
				half = minf(half, (float(w[1]) - float(w[0])) * 0.5 - 0.02)
			var cost := half - absf(i - 12) * 0.004
			if half < 0.17 or cost <= bs:
				continue
			var got := _under(v, Vector3(0, y, z), Vector2(half, l * 0.5))
			if int(got[1]) == 0 and float(got[0]) < y + 0.02:
				bs = cost
				best = {"at": Vector3(0, y, z), "room": Vector3(l, low - y, half * 2.0)}
		if not best.is_empty():
			return best
	return {}


## Что уже лежит на этом месте лодки: [верх, сколько ярусов, что сверху]. Доски на дне ярусом не считаются: на них ставят.
static func _under(v: Vehicle, at: Vector3, foot: Vector2) -> Array:
	var out := [at.y, 0, ""]
	for p in v.parts:
		if p.fix != "lashed":
			continue
		var b := p.xf.basis
		var h := Vector2(absf(b.x.x) * p.size.x + absf(b.z.x) * p.size.z, absf(b.x.z) * p.size.x + absf(b.z.z) * p.size.z) * 0.5
		if absf(p.xf.origin.x - at.x) > h.x + foot.x - 0.08 or absf(p.xf.origin.z - at.z) > h.y + foot.y - 0.08:
			continue
		var up := p.xf.origin.y + p.size.y * 0.5
		if not p.data.has("floor"):
			out[1] = int(out[1]) + 1
			if up >= float(out[0]):
				out[2] = str(p.data.get("st", {}).get("id", ""))
		out[0] = maxf(out[0], up)
	return out


## Банки открытой лодки по длине, от носа к корме. Пусто - это судно с палубой.
static func benches(v: Vehicle) -> Array:
	if v._len > 10.6:
		return []
	var out := []
	for p in v.parts:
		if p.data.get("form", "") == "thwart":
			out.append(p.xf.origin.z)
	out.sort()
	return out


const AISLE := 0.55  # половина прохода посередине
const DOOR := 1.05  # сколько чисто у переборки с дверью
const OPEN_KG := 1165.0  # больше в открытую лодку не берут, сколько бы в ней ни было места

static var _racks: Dictionary = {}  # судно -> [сколько деталей и людей, места]


## Места под груз на нижней палубе: рядами вдоль бортов, с проходом посередине, без мачт, камбуза и подходов к дверям.
static func racks(v: Vehicle) -> Array:
	var own := G.folk.fleet.of(v)
	var men := maxi(4, own.mates.size() if own else 0)
	var key := (v.rev * 1000 + men) * 100 + v.kept + 1  # набрали людей - гамакам и столам нужно больше места
	var was: Array = _racks.get(v.get_instance_id(), [])
	if not was.is_empty() and int(was[0]) == key:
		return was[1]
	var out := []
	if v.is_raft():
		# На плоту ящики стоят в ряд у кормы: спереди сидят люди.
		var r := Rafting._whole(v)
		for i in 1 if v.kept > 2 else 3:
			var z_ := r.end.y - 0.55 - i * 0.70
			if r.size.x > 1.0 and z_ > r.position.y + r.size.y * 0.40:
				out.append({"at": Vector3(r.get_center().x, RaftOrder.top(v), z_), "row": 0, "side": 1.0, "col": 9.0 - i, "across": true})
		_racks[v.get_instance_id()] = [key, out]
		return out
	var all := Berth.levels(v)
	if all.is_empty():
		return out
	var deck: Dictionary = all[0]
	var y := float(deck.y)
	var wide: Dictionary = deck.wide
	# Что обходим.
	var shun := []
	var beds := []  # спят вдоль судна: два метра от головы до ног, поперёк узко
	for p in v.parts:
		var o := p.xf.origin
		if (o.y > float(deck.above) + 0.05 or o.y < y - 2.6) and p.item != "mast":
			continue
		if p.item == "mast":
			shun.append([Vector2(o.x, o.z), 0.42])
		elif p.data.get("form", "") == "ballast" and o.y < y - 0.05 or p.data.has("sump"):
			pass  # камни под полом грузу не мешают
		elif p.data.get("form", "") in ["galley", "ballast"] or p.fix in ["helm", "table", "bed", "cannon", "ladder", "pump", "chest", "barrel", "bench", "chair", "sit"] or p.data.get("form", "") == "hang":
			var lean := p.xf.basis.y * p.size.y if p.item == "ladder" else Vector3.ZERO  # трап стоит почти отвесно: пол под ним узкий
			shun.append([Vector2(o.x, o.z), maxf(maxf(p.size.x, p.size.z), Vector2(lean.x, lean.z).length()) * 0.5 + (0.28 if p.item == "ladder" else 0.45)])
	# Судно с верфи: в носу кладовая, в корме крюйт-камера, а под грузовым люком чисто.
	var ends := [-1e9, 1e9]
	var mouths := []
	for p in v.parts:
		if p.data.has("home"):
			ends = (p.data.home.get("ends", ends) as Array).duplicate()
			ends[0] = maxf(float(ends[0]), float(p.data.home.get("live", -1e9)) + 0.15)
			mouths = all[1].pits if all.size() > 1 else []
	var tall := float(deck.above) - y
	var rows := 1 if tall < 1.75 else 2 if tall < 2.6 else 3
	if is_same(Berth.quarters(v), deck):
		# Отдельной палубы для команды нет: груз держат в середине, нос и корма под гамаки.
		beds = (Berth.plan(v, men).beds as Array).map(func(b: Dictionary) -> Vector2: return Vector2(b.xf.origin.x, b.xf.origin.z))
		shun.append_array((Berth.plan(v, men).tables as Array).map(func(b: Dictionary) -> Array: return [Vector2(b.at.x, b.at.z), 0.9]))
	var keys := wide.keys()
	keys.sort()
	if keys.is_empty():
		return out
	const L := 0.98  # шаг вдоль
	const W := 0.70  # шаг поперёк
	var z := float(keys[0]) * 0.25 + 0.75
	var last := float(keys[-1]) * 0.25 - 0.55
	while z < last:
		var x0 := -1e9
		var x1 := 1e9
		for c in range(floori((z - L * 0.5) / 0.25), ceili((z + L * 0.5) / 0.25)):
			var w: Array = wide.get(c, [0.0, 0.0])
			x0 = maxf(x0, w[0])
			x1 = minf(x1, w[1])
		var ok := z - L * 0.5 > float(ends[0]) and z + L * 0.5 < float(ends[1])
		for g: float in deck.walls:
			ok = ok and absf(z - g) > L * 0.5 + DOOR
		ok = ok and not Berth.private(v, Vector3(0, y, z))
		if ok:
			for side: float in [-1.0, 1.0]:
				var x := (x1 if side > 0.0 else -x0) - 0.18 - W * 0.5
				while x - W * 0.5 > AISLE:
					var at := Vector2(x * side, z)
					if shun.all(func(s: Array) -> bool: return (s[0] as Vector2).distance_to(at) > float(s[1]) + 0.36) and beds.all(func(b: Vector2) -> bool: return absf(b.x - at.x) > 0.38 + W * 0.5 or absf(b.y - at.y) > 1.0 + L * 0.5) and not mouths.any(func(q: Array) -> bool: return at.x + W * 0.5 > float(q[0]) and at.x - W * 0.5 < float(q[1]) and at.y + L * 0.5 > float(q[2]) and at.y - L * 0.5 < float(q[3])):
						for r in rows:
							out.append({"at": Vector3(at.x, y, at.y), "row": r, "side": side, "col": x})
					x -= W
		z += L
	if out.size() < 4 and not beds.is_empty():
		# Команда заняла все борта: груз ставят вплотную к лежанкам со стороны прохода, проход чуть уже.
		z = float(keys[0]) * 0.25 + 0.75
		while z < last:
			for side: float in [-1.0, 1.0]:
				var x := INF
				for b: Vector2 in beds:
					if b.x * side > 0.0 and absf(b.y - z) < 1.0 + L * 0.5:
						x = minf(x, absf(b.x) - 0.36 - W * 0.5)
				if x == INF or x - W * 0.5 < 0.42 or (deck.walls as Array).any(func(g: float) -> bool: return absf(z - g) < L * 0.5 + DOOR) or Berth.private(v, Vector3(0, y, z)):
					continue
				var at := Vector2(x * side, z)
				if shun.all(func(s: Array) -> bool: return (s[0] as Vector2).distance_to(at) > float(s[1]) + 0.36) and out.all(func(q: Dictionary) -> bool: return absf(q.at.x - at.x) > W or absf(q.at.z - z) > L - 0.05):
					for r in rows:
						out.append({"at": Vector3(at.x, y, z), "row": r, "side": side, "col": x})
			z += L
	if out.is_empty() and all.size() > 1:
		# Острый корпус: пол трюма узкий. Груз стоит в один ряд и один ярус вдоль борта, под гамаками, проход остаётся у другого.
		z = float(keys[0]) * 0.25 + 0.75
		while z < last:
			var w: Array = wide.get(floori(z / 0.25), [0.0, 0.0])
			var x := float(w[1]) - 0.12 - W * 0.5
			var at := Vector2(x, z)
			if float(w[1]) - float(w[0]) > W + 0.65 and shun.all(func(s: Array) -> bool: return (s[0] as Vector2).distance_to(at) > float(s[1]) * 0.7 + 0.36) and not (deck.walls as Array).any(func(g: float) -> bool: return absf(z - g) < L * 0.5 + 0.1) and not Berth.private(v, Vector3(0, y, z)) and not mouths.any(func(q: Array) -> bool: return x + W * 0.5 > float(q[0]) and x - W * 0.5 < float(q[1]) and z + L * 0.5 > float(q[2]) and z - L * 0.5 < float(q[3])):
				out.append({"at": Vector3(x, y, z), "row": 0, "side": 1.0, "col": x})
			z += L
	var seats := benches(v)
	if not seats.is_empty():
		# Открытая лодка: в корме два ряда у бортов, в носу посередине, где никто не сидит, а потом уже в ногах между банками. Ящик на
		# ящик ставят, когда больше негде.
		out.clear()
		var spots := []  # [x, z, поперёк ли, в ногах ли]
		for z_: float in [float(seats[-1]) + 1.02, float(seats[-1]) + 1.68]:
			for x: float in [-0.31, 0.31, 0.0]:
				spots.append([x, z_, x == 0.0, false])
		spots.append_array([[0.0, float(seats[0]) - 0.66, true, false], [0.0, float(seats[0]) - 1.32, true, false]])
		# Ящик в ногах занимает целую банку. Держат места под людей - ставят только перед теми банками, что останутся пустыми, и хоть
		# одна пара вёсел свободна всегда.
		var feet := seats.size()
		if v.kept >= 0:
			feet = clampi((Rowing.seats(v.parts, Transform3D.IDENTITY).size() - v.kept) / 2, 0, maxi(0, v.rows.size() - 1))
		for i in range(seats.size() - 1, 0, -1):
			if feet > 0 and float(seats[i]) - float(seats[i - 1]) > 0.88:
				spots.append([0.0, (float(seats[i]) + float(seats[i - 1])) * 0.5, true, true])
				feet -= 1
		for i in spots.size():
			var x: float = spots[i][0]
			z = spots[i][1]
			var deep := 0.31 if spots[i][2] else 0.41
			var narrow := false
			for c in range(floori((z - deep) / 0.25), ceili((z + deep) / 0.25)):
				var w: Array = wide.get(c, [0.0, 0.0])
				narrow = narrow or float(w[1]) - float(w[0]) < (0.86 if x == 0.0 else 1.18)
			if narrow or not shun.all(func(s: Array) -> bool: return (s[0] as Vector2).distance_to(Vector2(x, z)) > float(s[1]) + 0.30):
				continue
			if x == 0.0 and out.any(func(q: Dictionary) -> bool: return absf(q.at.z - z) < 0.1):
				continue  # тут уже стоят двумя рядами
			for r in 1 if spots[i][3] else 2:
				out.append({"at": Vector3(x, y, z), "row": r, "side": 1.0, "col": 9.0 - i * 0.5, "across": spots[i][2], "mid": spots[i][3]})
	elif out.is_empty() and all.size() == 1:
		# Малое судно без трюма: коробки ставят посередине палубы, в один ярус.
		z = float(keys[0]) * 0.25 + 1.0
		while z < last - 0.3:
			var w: Array = wide.get(floori(z / 0.25), [0.0, 0.0])
			if float(w[1]) - float(w[0]) > 1.2 and shun.all(func(s: Array) -> bool: return (s[0] as Vector2).distance_to(Vector2(0, z)) > float(s[1]) + 0.36):
				out.append({"at": Vector3(0, y, z), "row": 0, "side": 1.0, "col": 0.0})
			z += L
	# Сначала нижний ярус у бортов, от кормы и носа к середине.
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.row) * 100.0 - float(a.col) * 4.0 - absf(a.at.z) < float(b.row) * 100.0 - float(b.col) * 4.0 - absf(b.at.z))
	if _racks.size() > 12:
		_racks.clear()
	_racks[v.get_instance_id()] = [key, out]
	return out


## Поставить в трюм ещё одну тару и привязать. Бочонки держатся своего угла, ящики и сундуки внизу, тюки поверх них.
## data - что записать за этой тарой, когда её принесли готовой, size - её размер, если он не обычный.
static func more(v: Vehicle, id := "bale", data := {}, size := Vector3.ZERO) -> bool:
	size = Cargo.size(id) if size == Vector3.ZERO else size
	var best := place(v, id)
	if best.is_empty():
		return false
	var turn := Basis.IDENTITY if id == "keg" or best.across else Basis(Vector3.UP, PI * 0.5)
	if data.is_empty():
		data = {"st": {"id": id, "n": 1, "load": []}, "ropes": 1}.merged({"made": 1} if plain(v) else {})
	v.attach("lashed", v.global_transform * Transform3D(turn, (best.at as Vector3) + Vector3(0, size.y * 0.5 + 0.01, 0)), size, data)
	_seen.erase(v.get_instance_id())
	return true


## Лучшее свободное место под такую тару: {at - середина низа, across, mid - в ногах у гребцов}. skip - сколько лучших уже обещано другим.
static func place(v: Vehicle, id: String, skip := 0) -> Dictionary:
	var open := plain(v)
	var held := {}  # место -> высота того, что уже стоит
	var kinds := {}
	var list := racks(v)
	for p in v.parts if not open else []:
		if p.fix != "lashed":
			continue
		var k := Vector2i(roundi(p.xf.origin.x / 0.35), roundi(p.xf.origin.z / 0.49))
		held[k] = maxf(float(held.get(k, -1e9)), p.xf.origin.y + p.size.y * 0.5)
		kinds[k] = str(p.data.get("st", {}).get("id", ""))
	var out := []
	for q: Dictionary in list:
		if int(q.row) > 0:
			continue
		var at: Vector3 = q.at
		var k := Vector2i(roundi(at.x / 0.35), roundi(at.z / 0.49))
		var base := at.y
		var level := 0
		if open:
			var foot := Vector2(0.41, 0.31) if q.get("across", false) else Vector2(0.31, 0.41)
			var got := _under(v, at, Vector2(0.31, 0.31) if id == "keg" else foot)
			base = got[0]
			level = got[1]
			kinds[k] = got[2]
			if level > 0 and (id in ["keg", Burden.ID] or kinds[k] in ["keg", Burden.ID, "bale"]):
				continue  # в лодке друг на друга ставят только ящики
		elif held.has(k):
			base = held[k]
			level = roundi((base - at.y) / 0.64)
		var rows := 1
		for e: Dictionary in list:
			if e.at == q.at:
				rows = maxi(rows, int(e.row) + 1)
		if level >= rows or level > 0 and (id == "keg" or kinds[k] == "keg") and kinds[k] != id:
			continue
		if level > 0 and id in ["crate", "trunk"] and kinds[k] == "bale":
			continue
		# Тюки охотнее ложатся поверх, бочонки - к корме, остальное - по порядку.
		var cost := level * (0.5 if id == "bale" and level > 0 else 3.0) - float(q.col) * 0.4 - absf(at.z) * 0.05
		if id == "keg":
			cost -= at.z * 0.5
		elif id != "bale":
			cost += at.z * 0.12
		if q.get("mid", false):
			cost += 8.0  # в ноги гребцам - когда больше негде
		out.append([cost, {"at": Vector3(at.x, base, at.z), "across": q.get("across", false), "mid": q.get("mid", false)}])
	if skip >= out.size():
		return {}
	if skip > 0:
		out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		return out[skip][1]
	var best: Array = out[0]
	for q: Array in out:
		if q[0] < best[0]:
			best = q
	return best[1]


## Сколько ещё войдёт, кг: в тару, что уже стоит, и в ту, для которой есть место, но не больше, чем судно унесёт.
static func room(v: Vehicle) -> float:
	var free := 0.0
	for st: Dictionary in boxes(v):
		free += maxf(0.0, float(Cargo.KG[st.id]) - Cargo.weight(st)) if not Stock.has(st.id) else 0.0  # кранцы и порох берут только своё
	var held := v.parts.filter(func(p: Build.Piece) -> bool: return p.fix == "lashed").size()
	if plain(v):
		held = racks(v).filter(func(q: Dictionary) -> bool: return int(q.row) > 0 or int(_under(v, q.at, Vector2(0.31, 0.31))[1]) > 0).size()
	free += maxi(0, racks(v).size() - held) * 125.0
	if not benches(v).is_empty():
		free = minf(free, OPEN_KG - float(boxes(v).reduce(func(w: float, st: Dictionary) -> float: return w + Cargo.weight(st), 0.0)))
	if v.is_raft():
		var b := Rafting.burden(v)
		return clampf(minf(free, (b.y - b.x) * 0.75), 0.0, 1000.0)
	return clampf(minf(free, v._room * 540.0 - maxf(0.0, v.mass - v._room * 200.0)), 0.0, 60000.0)


static func food(v: Vehicle) -> int:
	var n := 0
	for id in Squad.EAT:
		n += count(v, id)
	for id: String in RAW:
		if not id in Squad.EAT:
			n += count(v, id)
	return n


static func note(v: Vehicle) -> String:
	var all := {}
	for st: Dictionary in boxes(v):
		for q: Dictionary in st.get("load", []):
			all[q.id] = int(all.get(q.id, 0)) + int(q.get("n", 1))
	var a: Array[String] = []
	for id: String in all:
		a.append("%s %d" % [Lang.low(Items.title(id)), all[id]])
	if boxes(v).is_empty():
		return Lang.t("Тары на борту нет: погрузи тюки, ящики и бочонки в трюм")
	return Lang.t("В трюме: ") + (", ".join(a) if not a.is_empty() else Lang.t("пусто"))


## Взять до n штук; возвращает, сколько не хватило.
static func take_many(v: Vehicle, id: String, n: int) -> int:
	var k := mini(n, count(v, id))
	if k > 0:
		take(v, id, k)
	return n - k
