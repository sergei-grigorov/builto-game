class_name Hold
## Трюм: припасы лежат в тюках и на палетах, привязанных к палубе или просто сложенных на судне. Отсюда берут кок, плотник
## и остальные, сюда же матросы складывают добытое на берегу.

const RAW: Dictionary = {"meat": "meat_cooked", "fish_cod": "fish_cooked", "fish_trout": "fish_cooked", "fish_carp": "fish_cooked", "potato": "potato", "carrot": "carrot", "cabbage": "cabbage", "mushroom": "mushroom", "grain": "bread", "corn": "corn"}

static var _seen: Dictionary = {}  # судно -> [когда смотрели, что нашли]


## Все места груза на судне: сами записи вещей с их содержимым.
static func boxes(v: Vehicle) -> Array:
	var now := Time.get_ticks_msec()
	var was: Array = _seen.get(v.get_instance_id(), [])
	if not was.is_empty() and now < int(was[0]):
		return was[1]
	var out := []
	for p in v.parts:
		if p.fix == "lashed" and p.data.has("st") and Cargo.is_cargo(p.data.st.id):
			out.append(p.data.st)
	var inv := v.global_transform.affine_inverse()
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b == null or b.is_queued_for_deletion() or not Cargo.is_cargo(b.st.id):
			continue
		var q := inv * b.global_position
		if absf(q.x) < v._wide * 0.5 + 0.4 and absf(q.z) < v._len * 0.5 + 0.5 and q.y > -3.0 and q.y < 14.0:
			out.append(b.st)
	if _seen.size() > 12:
		_seen.clear()
	_seen[v.get_instance_id()] = [now + 1500, out]
	return out


static func count(v: Vehicle, id: String) -> int:
	var n := 0
	for st: Dictionary in boxes(v):
		for q: Dictionary in st.get("load", []):
			if q.id == id:
				n += int(q.get("n", 1))
	return n


static func take(v: Vehicle, id: String, n := 1) -> bool:
	if count(v, id) < n:
		return false
	for st: Dictionary in boxes(v):
		var load: Array = st.get("load", [])
		for q: Dictionary in load.duplicate():
			if q.id == id and n > 0:
				var k := mini(n, int(q.get("n", 1)))
				q.n = int(q.get("n", 1)) - k
				n -= k
				if int(q.n) <= 0:
					load.erase(q)
	return true


## Уложить в тюк, где есть место. Нет места - сколько не влезло, вернём.
static func put(v: Vehicle, id: String, n: int) -> int:
	for st: Dictionary in boxes(v):
		n = Cargo.pack(st, {"id": id, "n": n})
		if n <= 0:
			return 0
	return n


## Поставить в трюм ещё один тюк: на самую нижнюю палубу, где есть место.
static func more(v: Vehicle) -> bool:
	var low := 1e9
	var decks: Array[Build.Piece] = []
	for p in v.parts:
		if p.data.get("form", "") == "deck" or p.data.get("form", "") == "" and p.item in ["plank", "plank_dark"] and p.xf.basis.y.y > 0.95:
			low = minf(low, p.xf.origin.y)
			decks.append(p)
	var size := Props.size("bale")
	for p in decks:
		if p.xf.origin.y > low + 0.5 or absf(p.xf.origin.z) > v._len * 0.34:
			continue
		var at := p.xf.origin + Vector3(0, size.y * 0.5 + 0.05, 0)
		var free := true
		for q in v.parts:
			if q.fix != "" or q.item in ["mast", "beam"] or q.data.get("form", "") in ["galley", "balcony"]:
				if (q.xf.origin - at).length() < 1.0:
					free = false
					break
		if free:
			v.attach("lashed", v.global_transform * Transform3D(Basis.IDENTITY, at), size, {"st": {"id": "bale", "n": 1, "load": []}, "ropes": 1})
			_seen.erase(v.get_instance_id())
			return true
	return false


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
		a.append("%s %d" % [Items.title(id).to_lower(), all[id]])
	if boxes(v).is_empty():
		return "Тюков на борту нет: собери их и погрузи в трюм"
	return "В трюме: " + (", ".join(a) if not a.is_empty() else "тюки пусты")


## Взять до n штук; возвращает, сколько не хватило.
static func take_many(v: Vehicle, id: String, n: int) -> int:
	var k := mini(n, count(v, id))
	if k > 0:
		take(v, id, k)
	return n - k
