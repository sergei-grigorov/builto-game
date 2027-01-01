class_name Stash
extends Node3D
## Запас отряда на земле: штабели из настоящих вещей вокруг склада лагеря. Брёвна и доски можно взять прямо из штабеля и
## положить обратно, о штабель спотыкаются. Сколько чего есть, знает Squad.store, здесь только вид и место.
## Такие же штабели лежат у самой стройки, см. Front.

## Что держат штабелями, а не в ящиках. По порядку важности: места рядом со складом немного.
const PILED: Array[String] = ["log", "log_birch", "log_clean", "plank", "beam", "stone", "block", "firewood", "brick", "clay", "bamboo", "stick"]
const MOST := 7  # штабелей у склада
const REACH := 170.0  # дальше штабель не виден

var squad: Squad
var front: Front = null  # штабели у стройки, а не склад
var _piles := {}  # что -> Heap
var _at := Vector3.INF


## Один штабель: такой же, как у деревни, только хозяин - отряд.
class Pile extends SitePile:
	func _init(of: Stash) -> void:
		super(of)

	func takes(what: String) -> bool:
		return what == id

	func plan(st: Dictionary) -> Dictionary:
		var was := _n
		_n = mini(_n, SitePile.most(id) - 1)
		var q := super(st)
		_n = was
		return q

	func label() -> String:
		var s := (crew as Stash).squad
		return Lang.t("Запас: %s") % Lang.low(s.word()) + "\n%s ×%d" % [Items.title(id), (crew as Stash).shown(id)]

	func options(a: Acts) -> void:
		var s := (crew as Stash).squad
		var what := id
		var bag := G.player.bag
		var hand := bag.hand()
		a.label = label()
		if hand.get("id", "") == what and hand.size() == 2:
			a.list.append(Acts.act(Lang.t("Положить в запас"), what, "put", 0.4, func() -> void:
				var n := int(bag.hand().get("n", 1))
				if bag.hand().get("id", "") == what:
					(crew as Stash).change(what, n)
					G.folk.culprit.gave(s, what, n)
					bag.slots[bag.sel] = {}
					bag.touch()
					G.snd.at("place_wood", global_position, -4.0), true))
		if Hands.on_shoulder({"id": what, "n": 1}):
			a.list.append(Acts.act(Lang.t("Взвалить") if not Ration.foreign(s) else Lang.t("Стащить"), "@hand", "take", 0.6, func() -> void:
				if mini(s.count(what), (crew as Stash).shown(what)) > 0 and a.shoulder({"id": what, "n": 1}):
					(crew as Stash).change(what, -1)
					G.folk.culprit.took(s, what, 1), true))
		else:
			a.list.append(Acts.act(Lang.t("Взять") if not Ration.foreign(s) else Lang.t("Стащить"), "@hand", "take", 0.4, func() -> void:
				var one := Items.weight({"id": what, "n": 1})
				var n := mini(mini(mini(s.count(what), (crew as Stash).shown(what)), 6), mini(bag.room_for({"id": what, "n": 1}), int(maxf(0.0, Bag.LIMIT - bag.weight()) / maxf(one, 0.01))))
				if n <= 0:
					G.say(Lang.t("Рюкзак полон"), "bad")
					return
				(crew as Stash).change(what, -n)
				bag.gain({"id": what, "n": n}, global_position)
				G.folk.culprit.took(s, what, n), true))
		if Ration.foreign(s):
			Rank.low(a.list[-1])
		a.list.append(Acts.act(Lang.t("Весь запас"), "chest", "", 0.0, func() -> void: G.hud.open("chest", Keep.Pool.new(s, "", global_position))))


func _init(s: Squad, near: Front = null) -> void:
	squad = s
	front = near


## Сколько этого лежит именно здесь.
func shown(what: String) -> int:
	if front == null and squad.post.on() and what in Outpost.WOOD:
		return 0  # лес и доски лежат у стройки
	return squad.front.shown(what, front != null)


## Игрок положил или взял отсюда.
func change(what: String, n: int) -> void:
	squad.add(what, n)
	if front:
		front.have[what] = maxi(0, int(front.have.get(what, 0)) + n)


## Где лежит штабель этого. INF - нет такого.
func spot_of(what: String) -> Vector3:
	var h: Variant = _piles.get(what)
	return (h as Node3D).global_position if is_instance_valid(h) else Vector3.INF


## Игрок положил бревно прямо в штабель.
func gift(st: Dictionary) -> void:
	change(st.id, int(st.get("n", 1)))


func store() -> Vector3:
	return front.at if front else squad.depot


func show_all() -> void:
	var c := store()
	if c == Vector3.INF or c.distance_to(G.player.global_position) > REACH:
		hide_all()
		return
	if _at == Vector3.INF or _at.distance_to(c) > 1.0:
		hide_all()
		_at = c
	var kinds: Array = PILED
	if front:
		kinds = front.have.keys() + front.gone.filter(func(e: Dictionary) -> bool: return e.front and not front.have.has(e.id)).map(func(e: Dictionary) -> String: return e.id)
	for what: String in kinds + _piles.keys().filter(func(k: String) -> bool: return not k in kinds):
		var n := shown(what)
		var h: Pile = _piles.get(what)
		if n <= 0:
			if h:
				h.queue_free()
				_piles.erase(what)
			continue
		if h == null:
			if _piles.size() >= MOST:
				continue
			var xf := _place(what)
			if xf.origin == Vector3.INF:
				continue
			h = Pile.new(self)
			h.put_at(xf)
			add_child(h)
			_piles[what] = h
		h.lay(what, n)


func hide_all() -> void:
	for what: String in _piles:
		(_piles[what] as Node).queue_free()
	_piles.clear()
	_at = Vector3.INF


## Следы штабелей: их обходят, как стену. [где, след]
func rects() -> Array:
	var out := []
	for what: String in _piles:
		var h: Pile = _piles[what]
		if is_instance_valid(h):
			out.append([h.global_transform, SitePile.foot(what)])
	return out


## Свободное место у склада: брёвна у самой середины, остальное рядком дальше.
func _place(what: String) -> Transform3D:
	var f := SitePile.foot(what)
	for ring in 7:
		for k in 1 if ring == 0 else 10:
			var a := k * TAU / 10.0 + PI * 0.5
			var p := _at + Vector3(cos(a), 0, sin(a)) * (ring * 0.9)
			var xf := _seat(p, f)
			if _free(xf, f):
				return xf
	return Transform3D(Basis.IDENTITY, Vector3.INF)


## Вдоль x и по уклону.
static func _seat(p: Vector3, f: Vector2) -> Transform3D:
	var a := p - Vector3(f.x * 0.46, 0, 0)
	var b := p + Vector3(f.x * 0.46, 0, 0)
	a.y = G.world.top(a.x, a.z)
	b.y = G.world.top(b.x, b.z)
	var x := (b - a).normalized()
	var z := x.cross(Vector3.UP).normalized()
	return Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5)


func _free(xf: Transform3D, f: Vector2) -> bool:
	return Stash.room(xf, f, rects())


## Свободно ли здесь под штабель. taken - что уже занято: [где, след]
static func room(xf: Transform3D, f: Vector2, taken: Array) -> bool:
	if absf(xf.basis.x.y) > 0.3:
		return false
	var dots: Array[Vector3] = []
	for i: float in [-0.5, 0.0, 0.5]:
		for j: float in [-0.5, 0.5]:
			var q := xf * Vector3(f.x * i, 0, f.y * j)
			if G.world.water_level(q.x, q.z) > -900.0 or absf(G.world.top(q.x, q.z) - q.y) > 0.45:
				return false
			dots.append(q)
	for r: Array in taken:
		var d: Vector3 = (r[0] as Transform3D).affine_inverse() * xf.origin
		if absf(d.x) < ((r[1] as Vector2).x + f.x) * 0.5 + 0.35 and absf(d.z) < ((r[1] as Vector2).y + f.y) * 0.5 + 0.45:
			return false
	for q: Fire in G.fires.list:
		if q.global_position.distance_to(xf.origin) < maxf(f.x, f.y) * 0.5 + 0.9:
			return false
	for id in G.build.structure.near(xf.origin + Vector3(0, 0.5, 0), f.length() * 0.5 + 0.5):
		var p: Build.Piece = G.build.parts.get(id)
		if p == null:
			continue
		var back := xf.affine_inverse() * p.xf
		var e := back.basis.orthonormalized()
		var h := (e.x.abs() * p.size.x + e.y.abs() * p.size.y + e.z.abs() * p.size.z) * 0.5
		if absf(back.origin.x) < f.x * 0.5 + h.x + 0.15 and absf(back.origin.z) < f.y * 0.5 + h.z + 0.15 and absf(back.origin.y) < h.y + 1.4:
			return false
	var cell := Flora.cell(xf.origin)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for it: Dictionary in G.flora._near.get(cell + Vector2i(dx, dz), {}).get("items", []):
				if FloraDefs.LIST[it.k].t in ["tree", "rock"] and not G.flora.gone.has(it.id):
					var d: Vector3 = xf.affine_inverse() * (it.p as Vector3)
					if absf(d.x) < f.x * 0.5 + 0.4 and absf(d.z) < f.y * 0.5 + 0.4:
						return false
	return true
