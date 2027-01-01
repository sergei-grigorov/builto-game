class_name Manifest
## Расклад погрузки. Прежде чем нести, отряд считает, на чём всё увезёт: сначала места людям и игроку, а грузу - то, что
## осталось. Мало шлюпки - нужен плот, мало и его - вторая шлюпка, две шлюпки с двумя плотами и так далее. Чего нет, делают до
## погрузки, а не когда лодка уже забита, см. Stowage.

const BOAT: Dictionary = {"seats": 6, "ground": 4, "stack": 4, "mids": 2, "rows": 2, "kg": 500.0}  # шлюпка, какую строит BoatOrder
const RAFT: Dictionary = {"ground": 3, "kg": 330.0}  # и плот из шести брёвен
const LONG: Dictionary = {"plank": 36, "log": 3, "log_birch": 3, "log_clean": 3, "beam": 8}  # столько ляжет на дно шлюпки под банки, на плот - вдвое меньше
const MAN := 80.0
const RIDE := 4  # столько человек ещё сядет на плот
const FLEET := 4  # больше шлюпок разом один отряд не ведёт
const COST := Vector2(3.0, 1.0)  # шлюпку строить втрое дольше, чем вязать плот


## Что везти: тара, в которую войдёт запас, кучи россыпью и вес. more - сырьё навалом (камень, брёвна, доски): его берут, сколько
## войдёт, и второй шлюпки ради него не строят. long - длинное, в долях дна одной шлюпки.
static func load_of(s: Squad) -> Dictionary:
	var out := {"crates": 0, "others": 0, "kg": 0.0, "more": 0.0, "more_kg": 0.0, "long": 0.0, "long_kg": 0.0}
	var was := s.store
	s.store = was.duplicate()
	var free := Tare.standing(s)
	for p: Build.Piece in free.duplicate():
		var what := Tare.fill(s, p, free, 1000.0)
		free.erase(p)
		if what.is_empty():
			continue
		out["crates" if p.data.st.id in ["crate", "trunk"] else "others"] += 1
		out.kg += Tare.weight(p.data.st.id, what)
		for id: String in what:
			s.store[id] = s.count(id) - int(what[id])
	var heaps := 0.0
	for id: String in s.store:
		var n := s._spare(id, true)
		if n <= 0 or id in ["boat", "raft"]:
			continue
		var kg := Items.weight({"id": id, "n": 1}) * n
		var raw := id in Stash.PILED or Burden.is_long(id)
		out["more_kg" if raw else "kg"] += kg
		if Cargo.is_cargo(id):
			out["crates" if id in ["crate", "trunk"] else "others"] += n
		elif Burden.is_long(id):
			var z := Burden.size_of(id)
			out.long += n / float(LONG.get(id, maxf(1.0, 1.0 / (z.x * z.y * z.z))))
			out.long_kg += kg
		else:
			var part := n / float(maxi(1, Hold._grows({"load": []}, Burden.HEAP, id, 400)))
			if raw:
				out.more += part
			else:
				heaps += part
	out.others += ceili(heaps)
	s.store = was
	return out


## Что возьмёт эта лодка, если keep человек в ней сидят.
static func holds(v: Vehicle, keep: int) -> Dictionary:
	var was := v.kept
	v.kept = keep
	var out := {"ground": 0, "stack": 0, "kg": Hold.room(v)}
	for q: Dictionary in Hold.racks(v):
		out["stack" if int(q.row) > 0 else "ground"] += 1
	v.kept = was
	for p in v.parts:
		if p.fix == "lashed" and not p.data.has("floor"):
			out.ground = maxi(0, int(out.ground) - 1)
	return out


static func seats(v: Vehicle) -> int:
	return Rowing.seats(v.parts, Transform3D.IDENTITY).size()


## Кому где сидеть: в каждой шлюпке, кроме первой, по паре гребцов, остальные в первой, а кому тесно - снова к гребцам.
static func share(people: int, rooms: Array) -> Array:
	var out := rooms.map(func(_n: int) -> int: return 0)
	var left := people
	for i in range(rooms.size() - 1, 0, -1):
		out[i] = clampi(left - 1, 0, mini(2, rooms[i]))  # один - игрок или рулевой первой
		left -= out[i]
	for i in rooms.size():
		var k := mini(left, int(rooms[i]) - int(out[i]))
		out[i] += k
		left -= k
	return out + [left]


## Увезут ли люди и груз на стольких шлюпках и плотах. Отдаёт {ok, keep - сколько мест держать в каждой, ride - сколько едет на
## плотах, ground, stack, kg - сколько места под груз}.
static func fit(people: int, what: Dictionary, boats: Array, rafts: Array, nb: int, nr: int) -> Dictionary:
	var rooms := range(nb).map(func(i: int) -> int: return seats(boats[i]) if i < boats.size() else int(BOAT.seats))
	var keep := share(people, rooms)
	var ride := int(keep.pop_back())
	var out := {"keep": keep, "ride": ride, "ground": 0, "stack": 0, "kg": 0.0, "ok": false}
	for i in nb:
		if i < boats.size():
			var h := holds(boats[i], keep[i])
			out.ground += h.ground
			out.stack += h.stack
			out.kg += h.kg
		else:
			out.ground += int(BOAT.ground) + clampi((int(BOAT.seats) - int(keep[i])) / 2, 0, mini(int(BOAT.mids), int(BOAT.rows) - 1))
			out.stack += int(BOAT.stack)
			out.kg += float(BOAT.kg)
	for i in nr:
		var on := clampi(ride - i * RIDE, 0, RIDE)
		var h: Dictionary = holds(rafts[i], on) if i < rafts.size() else {"ground": int(RAFT.ground) if on <= 2 else 1, "kg": RAFT.kg}
		out.ground += h.ground
		out.kg += maxf(0.0, float(h.kg) - on * MAN)
	out.spare = int(out.ground) - int(what.others) - maxi(ceili(int(what.crates) / 2.0), int(what.crates) - int(out.stack))
	out.ok = ride <= nr * RIDE and int(out.spare) >= 0 and float(out.kg) >= float(what.kg)
	return out


## Расклад: сколько шлюпок и плотов нужно, что из этого построить и кому где сидеть. Берут самое дешёвое, что увезёт всё.
static func make(s: Squad, v: Vehicle) -> Dictionary:
	var people := 1 + s.mates.filter(func(m: Dictionary) -> bool: return not m.has("held")).size()
	var what := load_of(s)
	var boats := Stowage.boats_by(s, v)
	var rafts := Stowage.rafts_by(s, v)
	var best := {}
	var bc := INF
	var most := {}  # не увезти за раз ничем - тогда то, что возьмёт больше всего
	for nb in range(1, mini(FLEET, people) + 1):
		for nr in nb + 1:
			var add := Vector2i(maxi(0, nb - boats.size()), maxi(0, nr - rafts.size()))
			var f := fit(people, what, boats, rafts, nb, nr)
			f.merge({"boats": nb, "rafts": nr, "new": add})
			var cost := add.x * COST.x + add.y * COST.y + nb * 0.1 + nr * 0.05
			if f.ok and cost < bc:
				bc = cost
				best = f
			if add.x <= 1 and add.y <= 2 and (most.is_empty() or float(f.kg) * 0.01 + int(f.ground) * 2.0 - int(f.ride) * 3.0 > float(most.rate)):
				f.rate = float(f.kg) * 0.01 + int(f.ground) * 2.0 - int(f.ride) * 3.0
				most = f
	var out := best if not best.is_empty() else most
	# Сырья навалом больше, чем осталось места, а плота в раскладе нет: один плот ради него свяжут.
	var tight := float(what.more) > int(out.spare) + 0.25 or float(what.more_kg) > float(out.kg) - float(what.kg) or float(what.long) > int(out.boats) + int(out.rafts) * 0.5 + 0.05
	if not best.is_empty() and int(out.rafts) < int(out.boats) and tight:
		var nr := int(out.rafts) + 1
		var nb := int(out.boats)
		out = fit(people, what, boats, rafts, nb, nr).merged({"boats": nb, "rafts": nr, "new": Vector2i(maxi(0, nb - boats.size()), maxi(0, nr - rafts.size()))})
	out.people = people
	out.load = roundi(float(what.kg) + float(what.more_kg))
	var floor_ := int(out.boats) + int(out.rafts) * 0.5
	var over := float(what.long_kg) * (1.0 - floor_ / float(what.long)) if float(what.long) > floor_ else 0.0
	out.left = roundi(maxf(over, out.load - float(out.kg)))
	return out


## Расклад словами: сколько нас, сколько груза, на чём повезём и что для этого построим.
static func say(p: Dictionary) -> String:
	var text := Lang.t("Нас %d, груза %d кг.") % [p.people, p.load]
	var add: Vector2i = p.new
	if int(p.boats) == 1 and int(p.rafts) == 0:
		text += " " + Lang.t("Хватит одной шлюпки: сначала места людям, груз на остальное")
	elif int(p.ride) > 0:
		text += " " + Lang.t("В шлюпках все не сядут: на плоту с грузом поедет %d") % p.ride
	elif int(p.boats) == 1:
		text += " " + Lang.t("В шлюпку сядем сами, а что не влезет к нам, повезём на плоту")
	elif int(p.rafts) == 0:
		text += " " + Lang.t("Нужно шлюпок: %d") % p.boats
	else:
		text += " " + Lang.t("Нужно шлюпок %d, плотов %d") % [p.boats, p.rafts]
	if add.x > 0 and add.y > 0:
		text += ". " + Lang.t("Сначала построим шлюпок %d и свяжем плотов %d") % [add.x, add.y]
	elif add.x > 0:
		text += ". " + Lang.t("Сначала построим шлюпок: %d") % add.x
	elif add.y > 0:
		text += ". " + Lang.t("Сначала свяжем плотов: %d") % add.y
	if int(p.left) > 0:
		text += ". " + Lang.t("За раз не увезти, останется %d кг") % p.left
	return text
