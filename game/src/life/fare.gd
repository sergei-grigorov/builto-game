class_name Fare
extends Node3D
## Съестное, что игрок принёс деревне: бросил, положил, отдал из рук. Замечают быстро, голодные - сразу и бегом: поднимают,
## благодарят, голодный тут же ест, остальное несут на общий стол у огня, а оттуда в припасы. Тушу разделывают на месте,
## бочонок и тюк с едой уносят целиком. Тухлого не берут. То же самое делает отряд у своего лагеря.
##
## В счёт еда идёт, как только её взяли в руки: прервётся ходка - ничего не пропадёт. На столе видно последнее принесённое:
## v.feast = [[вещь, штук, когда], ...], место стола - v.board.

const REACH := 34.0  # дальше от огня чужого не подбирают
const YARD := 60.0  # а зверя, которого сами убили, уносят отовсюду в деревне
const GRAB := 1.7  # с одного места забирают всё, что лежит так близко
const WEIGHT := 28.0  # кг за одну ходку
const RUNNERS := 3  # больше сразу за едой не бегут
const SHOW := 0.4  # суток угощение видно на столе
const DISHES := 6
const BOX: Dictionary = {"keg": "keg", "bale": "sack", "crate": "crate", "trunk": "trunk", "pallet": "sack"}  # в чём несут
const RAW: Array[String] = ["grain", "rice", "flour", "dough", "egg", "potato", "pumpkin", "fat", "pie_raw", "meat_pie_raw", "fish_salted"]  # этого с земли не едят

var crew: Crew
var v: Dictionary
var board: Board = null
var _seen := {}  # когда вещь заметили лежащей
var _tick := 0.6
var _said := -100000


func _init(of: Crew) -> void:
	crew = of
	v = of.v


# --- что годится


static func edible(id: String) -> bool:
	return Larder.worth(id) > 0.04 and not id in ["water_bowl", "tea_cup"]


## Можно ли откусить прямо сейчас.
static func ready_to_eat(id: String) -> bool:
	return edible(id) and not Items.get_def(id).get("raw", false) and not id in RAW


## Есть ли еда внутри: бочонок, тюк, ящик, палета.
static func filled(st: Dictionary) -> bool:
	return Cargo.is_cargo(st.id) and (st.get("load", []) as Array).any(func(q: Dictionary) -> bool: return edible(q.id))


static func good(st: Dictionary) -> bool:
	return edible(st.id) or filled(st)


static func needy(d: Dictionary) -> bool:
	return Larder.days(d) < 1.3


## Заберут ли еду, если оставить её здесь.
static func wants(st: Dictionary, at: Vector3) -> bool:
	if not good(st) and st.id != "carcass":
		return false
	var d := G.folk.at(at, REACH + 20.0)
	return not d.is_empty() and is_instance_valid(d.get("crew")) and at.distance_to(d.fire) < REACH and not his(at)


## Своё место игрока: у его постройки, лагеря, постели и костра еду не трогают.
static func his(p: Vector3) -> bool:
	if G.player.home != Vector3.INF and G.player.home.distance_to(p) < 8.0:
		return true
	for s: Squad in [G.folk.squad] + G.folk.fleet.crews():
		if not s.camp.is_empty() and (s.camp.at as Vector3).distance_to(p) < 14.0:
			return true
	for f in G.fires.list:
		if not f.folk and f.global_position.distance_to(p) < 3.2:
			var d := G.folk.at(f.global_position, REACH + 20.0)
			if d.is_empty() or f.global_position.distance_to(d.fire) > 2.0:
				return true
	return Gifts._his(p)


# --- кто и когда идёт


func _process(dt: float) -> void:
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 0.5
	_dress()
	var h := G.sky.hour()
	if h < 5.9 or h > 21.7 or Folk.storm() or v.has("empty"):
		return
	var busy := 0
	for q: Person in G.folk.people:
		if is_instance_valid(q) and q.village == v and not q._steps.is_empty() and q._steps[0].has("fare"):
			if not q._on and q._steps[0].has("item") and not is_instance_id_valid(int(q._steps[0].item)):
				q._drop_steps()  # пока шёл, всё унёс тот, кто подбежал первым
				continue
			busy += 1
	for b in _due():
		if busy >= RUNNERS:
			return
		var q := _who(b.global_position)
		if q == null:
			return
		q.assign(fetch(q, b as LooseItem) if b is LooseItem else butcher(q, b as Creature))
		busy += 1


## Что лежит и ждёт рук. Голодные срываются с места почти сразу, сытые дают игроку передумать.
func _due() -> Array[Node3D]:
	var now := Time.get_ticks_msec()
	var wait := 900 if needy(v) else 2500
	var out: Array[Node3D] = []
	if _seen.size() > 300:
		_seen.clear()
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b == null or b.is_queued_for_deletion() or b.has_meta("own") or b.global_position.distance_to(v.fire) > REACH:
			continue
		var bad: bool = b.st.id == "rot"
		if not bad and not good(b.st):
			continue
		var i := b.get_instance_id()
		if b.linear_velocity.length() > 0.4 or b._wet or b.towed or G.player.acts.target == b and G.player.hands.busy:
			_seen.erase(i)
			continue
		if not _seen.has(i):
			_seen[i] = now
		if crew.taken(i) or now - int(_seen[i]) < wait or his(b.global_position):
			continue
		if bad:
			_spurn(b)
			continue
		out.append(b)
	for c in G.fauna.list:
		# Туша, которую игрок принёс и положил, или зверь, убитый не им: своя добыча ждёт хозяина, где упала.
		if c.dead and (c.has_meta("laid") or c.has_meta("free")) and not c.has_meta("hunted") and c.meat_left > 0 and not crew.taken(c.get_instance_id()) and c.global_position.distance_to(v.fire) < (YARD if c.has_meta("free") else REACH) and not his(c.global_position):
			var i := c.get_instance_id()
			if not _seen.has(i):
				_seen[i] = now
			if now - int(_seen[i]) >= wait and not (G.player.acts.target == c and G.player.hands.busy):
				out.append(c)
	return out


## Тухлое не берут, но говорят об этом - один раз про каждую кучку.
func _spurn(b: LooseItem) -> void:
	if b.has_meta("told"):
		return
	for q: Person in G.folk.people:
		if is_instance_valid(q) and q.village == v and not q.guest and q.brain == null and q.state != "sleep" and q.global_position.distance_to(b.global_position) < 14.0:
			for o in G.loose.same_near(b, 3.0):
				o.set_meta("told", true)
			G.snd.say(q, "sigh")
			G.say(Lang.t("%s: это уже гниль, такого и свиньи не едят") % q.pname, "bad")
			return


## Свободный взрослый поближе. Ради еды бросают рубку и копку, а голодные - даже начатую.
func _who(p: Vector3) -> Person:
	var best: Person = null
	var bs := 70.0
	var eager := needy(v)
	for q: Person in G.folk.people:
		if not is_instance_valid(q) or q.village != v or q.kid or q.guest or q.brain != null or q.state == "sleep" or q._talk > 0.0 or q._angry > 0.0 or not q.is_inside_tree():
			continue
		var d := q.global_position.distance_to(p)
		if not q._steps.is_empty():
			if q._steps[0].get("prey", false):
				continue  # идёт к силку, где уже кто-то попался: это та же еда, а голодные срывали его к другой туше, и добыча так и оставалась в петле
			if q._steps[0].has("snare") and not eager:
				continue  # пошёл ставить силок: туша подождёт или достанется другому, иначе силка деревне не видать
			if q._load.visible or not q._steps[0].do in ["chop", "cut", "dig", "saw", "lift"] or q._steps[0].has("fare") or q._on and not eager:
				continue
			d += 25.0
		if d < bs:
			bs = d
			best = q
	return best


# --- поднять и отнести


## Шаги: подбежать, взять, поблагодарить, отнести.
func fetch(q: Person, b: LooseItem) -> Array:
	var i := b.get_instance_id()
	var p := b.global_position
	crew.take(i)
	# Замыкание держит вещь по номеру: её могли уже унести вместе с соседней.
	return [{"go": p, "item": i, "r": 1.3, "wait": 6.0 + p.distance_to(q.global_position), "fare": true, "haste": needy(v), "late": true, "do": "lift", "t": 0.6, "face": p, "carry": "", "undo": crew.drop.bind(i), "fn": func() -> void:
		crew.drop(i)
		var it := instance_from_id(i) as LooseItem
		if it == null or it.is_queued_for_deletion():
			q._steps.clear()  # игрок передумал и забрал
			return
		if q.global_position.distance_to(p) > 4.0 and G.player.global_position.distance_to(p) < 45.0:
			_seen[i] = Time.get_ticks_msec() + 4000  # не пробился: пусть зайдёт другой
			q._steps.clear()
			return
		q._steps.assign(_serve(q, _lift(it)))}]


## За этой вещью сейчас идёт за едой кто-то из своих, а не держит её другое дело.
func _fetched(i: int) -> bool:
	for q: Person in G.folk.people:
		if is_instance_valid(q) and q.village == v and not q._steps.is_empty() and q._steps[0].has("fare") and int(q._steps[0].get("item", 0)) == i:
			return true
	return false


## Собрать в охапку всё съестное рядом. Кто подошёл первым, берёт и то, за чем ещё идут другие: иначе кучка ждала самого дальнего. {list: [[вещь, штук, свежесть]], box: в чём несут, tare: пустая тара}
func _lift(b: LooseItem) -> Dictionary:
	if Cargo.is_cargo(b.st.id):
		return _unload(b)
	var out := {"list": [], "box": ""}
	var kg := 0.0
	var all: Array[LooseItem] = [b]
	for n: Node in G.loose.get_children():
		var o := n as LooseItem
		if o and o != b and not o.is_queued_for_deletion() and not o.has_meta("own") and edible(o.st.id) and o.global_position.distance_to(b.global_position) < GRAB and (not crew.taken(o.get_instance_id()) or _fetched(o.get_instance_id())):
			all.append(o)
	for o in all:
		var w := Items.weight(o.st)
		if kg > 0.0 and kg + w > WEIGHT:
			continue
		kg += w
		crew.drop(o.get_instance_id())
		(out.list as Array).append([o.st.id, int(o.st.get("n", 1)), Food.fresh(o.st)])
		o.queue_free()
	return out


## Из тары берут съестное. Осталась пустой - бочонок уносят вместе с едой и ставят у стола; игрок может забрать его назад.
func _unload(b: LooseItem) -> Dictionary:
	var out := {"list": [], "box": str(BOX.get(b.st.id, "sack"))}
	var rest := []
	for e: Dictionary in b.st.get("load", []):
		if edible(e.id):
			(out.list as Array).append([e.id, int(e.get("n", 1)), Food.fresh(e)])
		else:
			rest.append(e)
	if rest.is_empty() and b.st.id != "pallet":
		out.tare = {"id": b.st.id, "n": 1}
		b.queue_free()
	else:
		b.st.load = rest
		b.wake()
		Cargo.dress(b)
	return out


## Взятое засчитано: имя растёт, припасы полнеют. Дальше поесть и донести.
func _serve(q: Person, got: Dictionary) -> Array:
	var top := ""
	var bite := ""
	var bk := 0.0
	var eager := needy(v)
	var sum := 0.0
	for e: Array in got.list:
		var k := Larder.worth(e[0]) * int(e[1])
		sum += k
		if k > bk:
			bk = k
			top = e[0]
		if ready_to_eat(e[0]) and (bite == "" or Larder.worth(e[0]) > Larder.worth(bite)):
			bite = e[0]
	if top == "":
		return []
	for e: Array in got.list:
		G.folk.feed(v, e[0], int(e[1]), false, float(e[2]))
	G.folk.warm(v, clampf(sum * (0.16 if eager else 0.08), 0.02, 0.8))
	_thank(q, top, eager)
	var out := []
	if eager and bite != "":
		out.append(eat(bite, 4.6))
	var at := side(q.global_position)
	out.append({"go": at, "r": 0.9, "fare": true, "late": true, "wait": 30.0, "do": "drop", "t": 0.6, "face": place(), "carry": got.box if got.box != "" else top, "fn": func() -> void:
		_put(got)
		if eager:
			_gather(q, bite)})
	return out


## Один шаг: стоя съесть то, что в руке.
static func eat(id: String, t: float, go := Vector3.INF) -> Dictionary:
	return {"go": go, "r": 0.7, "fare": true, "late": true, "wait": 14.0, "do": "eat", "t": t, "food": id, "carry": "", "fn": Callable()}


func _thank(q: Person, id: String, eager: bool) -> void:
	q.wave()
	G.snd.say(q, "hi")
	if Time.get_ticks_msec() - _said < 9000:
		return
	_said = Time.get_ticks_msec()
	G.say(Lang.t("%s: еда! Спасибо тебе, у нас уже дети голодные") % q.pname if eager else Lang.t("%s: %s - к общему столу. Спасибо за угощение!") % [q.pname, Lang.low(Items.title(id))], "ok")


## Голодные сходятся к столу. Принесли сырое - его сперва жарят.
func _gather(q: Person, bite: String) -> void:
	if bite == "":
		q._steps.assign(Kitchen.village(q, true))
		return
	var n := 0
	for o: Person in G.folk.people:
		if n > 3:
			return
		if is_instance_valid(o) and o != q and o.village == v and not o.guest and o.brain == null and o._steps.is_empty() and o.state != "sleep" and o._talk <= 0.0 and o.global_position.distance_to(place()) < 26.0:
			var a := n * 1.35 + 0.5
			var p := place() + Vector3(cos(a), 0, sin(a)) * 1.55
			p.y = G.world.top(p.x, p.z)
			var s := eat(bite, 6.0 + n, p)
			s.face = place()
			s.haste = true
			o.assign([s])
			n += 1


# --- туша


## Разделать тушу, что положил игрок: до шести кусков за раз, потом мясо несут к столу.
func butcher(q: Person, c: Creature) -> Array:
	var i := c.get_instance_id()
	var p := c.global_position
	crew.take(i)
	if c.has_meta("free"):
		# Игрок тут ни при чём: ни спасибо, ни доброго имени, мясо просто идёт в общий запас.
		return cut(q, c, needy(v), crew.drop.bind(i), func(n: int, poultry: bool, hide: int) -> void:
			v.stock["hide"] = int(v.stock.get("hide", 0)) + hide
			if n <= 0:
				return
			Larder.add(v, n)
			var id := "poultry" if poultry else "meat"
			q._steps.assign([{"go": side(q.global_position), "r": 0.9, "fare": true, "late": true, "wait": 60.0, "do": "drop", "t": 0.6, "face": place(), "carry": "carcass" if n > 2 else id, "fn": func() -> void: _put({"list": [[id, n, 1.0]]})}]), p)
	var f := Kitchen.village_spit(v) if Kitchen.fits(c.kind) and c.meat_left > 2 and G.sky.hour() < 19.3 else null
	if f:
		# Небольшую тушу жарят целиком на общем вертеле, и каждый кусок идёт в счёт, когда его срезали.
		Kitchen._keep(f, q.get_instance_id(), 6)
		var e := Kitchen.hoist(c, crew.drop.bind(i), func(st: Dictionary, hide: int) -> void:
			v.stock["hide"] = int(v.stock.get("hide", 0)) + hide
			_thank(q, "meat_cooked", needy(v))
			var all := {}
			q._steps.assign(Kitchen.roast(q, f if is_instance_valid(f) else null, q.global_position, st, null, func(part: String) -> void:
				all[part] = int(all.get(part, 0)) + 1
				G.folk.feed(v, part, 1)
				Kitchen.share(v, part, q), func(_n: int) -> void: _put({"list": all.keys().map(func(id: String) -> Array: return [id, all[id], 1.0])}))))
		e.fare = true
		e.haste = needy(v)
		return [e]
	return cut(q, c, needy(v), crew.drop.bind(i), func(n: int, poultry: bool, hide: int) -> void:
		if hide > 0:
			v.stock["hide"] = int(v.stock.get("hide", 0)) + hide
		q._steps.assign(_serve(q, {"list": [["poultry" if poultry else "meat", n, 1.0]], "box": "carcass" if n > 2 else ""})), p)


## Снять шкуру и срезать мясо, взмах за взмахом. fn получает (кусков, птица ли, шкур).
## Срезанное лежит у туши: отвлекли одного - второй дорежет и унесёт всё вместе, а не только своё.
static func cut(_q: Person, c: Creature, eager: bool, undo: Callable, fn: Callable, p: Vector3) -> Array:
	var box := {"it": c, "bird": c.d.has("poultry")}
	return [{"go": p, "r": 1.35 + c.length() * 0.3, "fare": true, "haste": eager, "late": true, "do": "cut", "flesh": c.length(), "tool": "knife", "t": 14.0, "face": p, "carry": "", "undo": undo, "each": func() -> bool:
			if not is_instance_valid(box.it) or (box.it as Creature).is_queued_for_deletion():
				return true
			var o := box.it as Creature
			var got: Array = o.get_meta("cut", [0, 0])
			G.snd.at("knife", o.global_position, -3.0)
			if not o.skinned:
				o.flay()
				o.set_meta("cut", [got[0], int(o.d.get("hide", 0))])
				return false
			if o.meat_left > 0:
				got = [int(got[0]) + 1, got[1]]
				o.set_meta("cut", got)
				o.slice()
			return o.meat_left <= 0 or int(got[0]) >= 6,
		"fn": func() -> void:
			undo.call()
			if not is_instance_valid(box.it) or (box.it as Creature).is_queued_for_deletion():
				return
			var o := box.it as Creature
			var got: Array = o.get_meta("cut", [0, 0])
			o.remove_meta("cut")
			if o.meat_left <= 0:
				G.fauna.list.erase(o)
				o.queue_free()  # и кости унесли
			if int(got[0]) > 0 or int(got[1]) > 0:
				fn.call(int(got[0]), bool(box.bird), int(got[1]))}]


# --- общий стол


## Где стоит стол: у огня, на ровном и свободном. Место помнят, пока его не застроили.
func place() -> Vector3:
	if v.has("board") and _free(G.vec(v.board)):
		return G.vec(v.board)
	var best: Vector3 = v.fire + Vector3(cos(float(v.a0) + 2.4), 0, sin(float(v.a0) + 2.4)) * 3.4
	for ring in 5:
		for i in 14:
			var a := float(v.a0) + 2.4 + i * TAU / 14.0
			var p: Vector3 = v.fire + Vector3(cos(a), 0, sin(a)) * (3.3 + ring * 0.8)
			p.y = G.world.top(p.x, p.z)
			if _free(p):
				v.board = G.arr(p)
				return p
	best.y = G.world.top(best.x, best.z)
	v.board = G.arr(best)
	return best


func _free(p: Vector3) -> bool:
	if G.world.water_level(p.x, p.z) > -900.0:
		return false
	for d: Vector3 in [Vector3(0.7, 0, 0), Vector3(-0.7, 0, 0), Vector3(0, 0, 0.7), Vector3(0, 0, -0.7)]:
		if absf(G.world.top(p.x + d.x, p.z + d.z) - p.y) > 0.24:
			return false
	for f in G.fires.list:
		if f.global_position.distance_to(p) < 1.9:
			return false
	if not G.build.structure.near(p + Vector3(0, 0.6, 0), 1.1).is_empty() or not G.flora.pick_near(p + Vector3(0, 0.4, 0), 0.8).is_empty():
		return false
	for r: Array in Route.yards(v, p) + Route.stacks(v):
		if Route.gap(r, p) < 1.0:
			return false
	return true


## Подойти к столу сбоку.
func side(from: Vector3) -> Vector3:
	var c := place()
	var d := (from - c) * Vector3(1, 0, 1)
	d = d.normalized() if d.length() > 0.2 else Vector3.RIGHT
	var p := c + d * 1.15
	p.y = G.world.top(p.x, p.z)
	return p


func _put(got: Dictionary) -> void:
	var all: Array = v.get_or_add("feast", [])
	for e: Array in got.list:
		var old := all.filter(func(o: Array) -> bool: return o[0] == e[0])
		if old.is_empty():
			all.append([e[0], int(e[1]), G.sky.time])
		else:
			old[0][1] = int(old[0][1]) + int(e[1])
			old[0][2] = G.sky.time
	while all.size() > DISHES:
		all.pop_front()
	var at := place()
	G.snd.at("place_wood", at, -6.0)
	if got.has("tare"):
		var off := (at - (v.fire as Vector3)) * Vector3(1, 0, 1)
		var size := Cargo.size(got.tare.id)
		var p := at + off.normalized() * 1.25
		p.y = G.world.top(p.x, p.z) + size.y * 0.5 + 0.03
		G.loose.spawn(got.tare, Transform3D(Basis.IDENTITY, p), Vector3.ZERO)
	_dress()


## Стол стоит, пока на нём есть угощение.
func _dress() -> void:
	var all: Array = v.get("feast", [])
	for i in range(all.size() - 1, -1, -1):
		if G.sky.time - float(all[i][2]) > SHOW or G.sky.time < float(all[i][2]) - 0.01:
			all.remove_at(i)
	if all.is_empty():
		if board:
			board.queue_free()
			board = null
		return
	if board == null:
		board = Board.new()
		add_child(board)
	board.fit(v, place(), all)


class Board extends StaticBody3D:
	var v: Dictionary
	var _sign := 0
	var _food: Node3D = null

	func _init() -> void:
		collision_layer = G.LAYER_BUILD
		collision_mask = 0
		add_to_group("hurdle")
		var s: Vector3 = Items.get_def("table").part.size
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = s
		cs.shape = b
		cs.position.y = s.y * 0.5
		add_child(cs)
		var m := G.model("f_table", self)
		var a := m.mesh.get_aabb()
		m.position = Vector3(0, s.y * 0.5, 0) - a.get_center()

	func hurdle() -> Array:
		return Detour.box(self, (get_child(0) as CollisionShape3D))

	func fit(of: Dictionary, at: Vector3, all: Array) -> void:
		v = of
		var now := hash([at, all.map(func(e: Array) -> Array: return [e[0], e[1]])])
		if now == _sign:
			return
		_sign = now
		global_transform = Transform3D(Basis(Vector3.UP, atan2(at.x - of.fire.x, at.z - of.fire.z)), at)
		if _food:
			_food.queue_free()
		_food = Node3D.new()
		add_child(_food)
		var top: float = (Items.get_def("table").part.size as Vector3).y
		for i in mini(all.size(), Fare.DISHES):
			var st := {"id": str(all[i][0]), "n": mini(int(all[i][1]), 4)}
			var n := Node3D.new()
			_food.add_child(n)
			var s := Lay.heap_size(st)
			var k := minf(1.0, 0.40 / maxf(s.x, s.z))
			n.scale = Vector3.ONE * k
			n.position = Vector3((i % 3 - 1) * 0.42, top + s.y * k * 0.5, (i / 3) * 0.36 - 0.18)
			Lay.show_heap(st, n)

	## Стол под взглядом игрока: что на нём и сколько в припасах.
	func hail(a: Acts) -> void:
		var names: Array[String] = []
		for e: Array in v.get("feast", []):
			names.append("%s %d" % [Lang.low(Items.title(e[0])), int(e[1])])
		a.label = Lang.t("Общий стол: %s") % v.name + "\n" + ", ".join(names) + "\n" + Lang.t("Припасов на %s дня") % G.fmt(Larder.days(v))
		var st := G.player.bag.hand()
		if st.is_empty() or not Fare.good(st) or not is_instance_valid(v.get("crew")):
			return
		a.list.append(Acts.act(Lang.t("Положить на стол"), st.id, "put", 0.5, func() -> void:
			var h := G.player.bag.hand()
			if h.is_empty() or not Fare.edible(h.id) or not is_instance_valid(v.get("crew")):
				return
			var f := (v.crew as Crew).fare
			G.folk.feed(v, h.id, 1, false, Food.fresh(h))
			f._put({"list": [[h.id, 1, 1.0]]})
			G.player.bag.use_hand()
			G.say(Lang.t("%s: хозяева рады угощению. Люди здесь охотнее пойдут с тобой") % v.name, "ok")
			G.folk.warm(v, clampf(Larder.worth(h.id), 0.05, 0.5)), true))


# --- из рук в руки


## Житель перед игроком, у игрока в руке еда: угостить его одного или отдать всё деревне.
static func offer(a: Acts, q: Person) -> void:
	var h := G.player.bag.hand()
	if h.is_empty() or q.guest or q.brain != null or q.village.is_empty() or q.state == "sleep" or not is_instance_valid(q.village.get("crew")):
		return
	var d := q.village
	var f := (d.crew as Crew).fare
	if h.id == "rot":
		a.label += "\n" + Lang.t("Гниль здесь есть не станут")
		return
	if h.id == "carcass" and h.has("kind") and int(h.get("meat", 0)) > 0:
		a.list.append(Acts.act(Lang.t("Отдать тушу деревне"), "carcass", "put", 0.6, func() -> void: f._drop_carcass(q)))
		return
	if not good(h):
		return
	if edible(h.id):
		a.list.append(Acts.act(Lang.t("Угостить: %s") % Lang.low(Items.title(h.id)), h.id, "put", 0.4, func() -> void: f.treat(q)))
	if int(h.get("n", 1)) > 1 or not edible(h.id):
		var all := Acts.act(Lang.t("Отдать деревне: %s") % Lang.low(Items.title(h.id)) + (" %d" % int(h.n) if int(h.get("n", 1)) > 1 else ""), h.id, "put", 0.6, func() -> void: f.hand_over(q))
		if needy(d):
			a.list.push_front(all)
		else:
			a.list.append(all)


## Угостить одного: ест тут же, при тебе. Сырое не жуют, а несут к общему столу.
func treat(q: Person) -> void:
	var h := G.player.bag.hand()
	if h.is_empty() or not edible(h.id) or not is_instance_valid(q):
		return
	var id: String = h.id
	if not ready_to_eat(id):
		hand_over(q, 1)
		return
	G.folk.feed(v, id, 1, false, Food.fresh(h))
	G.folk.warm(v, clampf(Larder.worth(id) * 0.4, 0.05, 0.4))
	G.player.bag.use_hand()
	G.snd.say(q, "hi")
	G.say(Lang.t("%s: вот это угощение! Спасибо") % q.pname, "ok")
	q.assign([eat(id, 6.0)])


func hand_over(q: Person, n := 99) -> void:
	var h := G.player.bag.hand()
	if h.is_empty() or not good(h) or not is_instance_valid(q):
		return
	var got := {"list": [[h.id, mini(n, int(h.get("n", 1))), Food.fresh(h)]], "box": ""}
	if not edible(h.id):
		got.list = []
		var rest := []
		for e: Dictionary in h.load:
			if edible(e.id):
				(got.list as Array).append([e.id, int(e.get("n", 1)), Food.fresh(e)])
			else:
				rest.append(e)
		got.box = str(BOX.get(h.id, "sack"))
		h.load = rest
		if rest.is_empty():
			got.tare = {"id": h.id, "n": 1}
			G.player.bag.slots[G.player.bag.sel] = {}
		G.player.bag.touch()
	else:
		G.player.bag.use_hand(int(got.list[0][1]))
	_said = -100000
	q.assign(_serve(q, got))


## Туша с плеча ложится между игроком и хозяином, и тот берётся за нож.
func _drop_carcass(q: Person) -> void:
	var b := G.player.bag
	var h := b.hand()
	if h.get("id", "") != "carcass" or not is_instance_valid(q):
		return
	var p := G.player.global_position.lerp(q.global_position, 0.55)
	p.y = G.world.surface(p.x, p.z, p.y + 1.0) + 0.05
	G.fauna.lay(h, p, G.player.yaw + PI * 0.5)
	b.slots[b.sel] = {}
	b.touch()
	G.snd.at("thud", p, -8.0)
	G.snd.say(q, "hi")
	var c: Creature = G.fauna.list[-1]
	_seen[c.get_instance_id()] = 0
	q.assign(butcher(q, c))


# --- отряд игрока


static var _camp_seen := {}


## Съестное, брошенное у лагеря отряда, свои уносят в запас. Пусто - нечего.
static func camp(s: Squad, q: Person) -> Array:
	if s.host or s.camp.is_empty() or s.depot == Vector3.INF:
		return []
	var now := Time.get_ticks_msec()
	if _camp_seen.size() > 200:
		_camp_seen.clear()
	var c: Vector3 = s.camp.at
	for n: Node in G.loose.get_children():
		var b := n as LooseItem
		if b == null or b.is_queued_for_deletion() or not edible(b.st.id) or b._wet or b.linear_velocity.length() > 0.4 or minf(b.global_position.distance_to(c), b.global_position.distance_to(s.depot)) > 11.0:
			continue
		var i := b.get_instance_id()
		if now < int(_camp_seen.get_or_add(i, now + 2500)):
			continue
		_camp_seen[i] = now + 30000  # один уже идёт
		var p := b.global_position
		return [{"go": p, "r": 1.3, "wait": 8.0 + p.distance_to(q.global_position), "fare": true, "do": "lift", "t": 0.6, "face": p, "carry": "", "undo": func() -> void: _camp_seen.erase(i), "fn": func() -> void:
			_camp_seen.erase(i)
			var it := instance_from_id(i) as LooseItem
			if it == null or it.is_queued_for_deletion():
				q._steps.clear()
				return
			var id: String = it.st.id
			var k := 0
			for o in G.loose.same_near(it, GRAB):
				k += int(o.st.get("n", 1))
				o.queue_free()
			s.gain(q, id, k)
			q._steps.assign([s._put_step(q, id, 0, id)])
			G.say(Lang.t("%s: %s, %d - в общий запас") % [q.pname, Lang.low(Items.title(id)), k], "ok")}]
	for o in G.fauna.list:
		if o.has_meta("spoken") or Kitchen.fits(o.kind) and Kitchen.chef(s) and Time.get_ticks_msec() - int(o.get_meta("laid", 0)) < 150000:
			continue  # такую повар зажарит целиком
		if o.dead and o.has_meta("laid") and o.meat_left > 0 and o.global_position.distance_to(c) < 14.0 and now >= int(_camp_seen.get_or_add(o.get_instance_id(), now + 2500)):
			var i := o.get_instance_id()
			_camp_seen[i] = now + 60000
			return cut(q, o, false, func() -> void: _camp_seen.erase(i), func(k: int, bird: bool, hide: int) -> void:
				var id := "poultry" if bird else "meat"
				s.gain(q, id, k)
				if hide > 0:
					s.gain(q, "hide", hide)
				q._steps.assign([s._put_step(q, id, 0, "carcass")])
				G.say(Lang.t("%s: %s, %d - в общий запас") % [q.pname, Lang.low(Items.title(id)), k], "ok"), o.global_position)
	return []
