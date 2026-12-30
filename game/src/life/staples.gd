class_name Staples
extends Node3D
## Материал у строек деревни и у судна в починке: штабели тех вещей и столько, сколько сейчас пойдёт в дело. Запас деревни
## отвлечённый, см. Crew.pile: здесь видно, из чего он состоит. Кто строит, тот раз в пару секунд называет место и нужду;
## замолчал - штабели убирают.

const KINDS := 4  # больше видов у одной стройки не раскладывают
const STALE := 20000
const REACH := 150.0

var crew: Crew
var _sets := {}  # стройка -> {t, at, piles: {что -> SitePile}, sign}


func _init(of: Crew) -> void:
	crew = of


const PILED: Array[String] = ["log", "log_birch", "log_clean", "beam", "plank", "plank_dark", "stick", "bamboo", "stone", "limestone", "basalt", "block", "ashlar", "brick", "adobe", "tiles", "shingle", "thatch"]


## Годится ли вещь в штабель: доски, брусья, камень, солома, но не двери, не утварь и не крупные части судна.
static func fits(id: String) -> bool:
	return id in PILED


## Что лежит у стройки key вокруг места by. seat - как выбрать место под штабель; без него ищут рядом с by.
func lay(key: String, by: Vector3, want: Dictionary, seat := Callable()) -> void:
	if by.distance_squared_to(G.player.global_position) > REACH * REACH:
		return
	var e: Dictionary = _sets.get_or_add(key, {"t": 0, "at": by, "piles": {}, "sign": 0})
	e.t = Time.get_ticks_msec()
	if G.flat((e.at as Vector3) - by).length() > 6.0:
		_clear(e)
		e.at = by
		e.sign = 0
	var sign_ := hash(want)
	if sign_ == int(e.sign):
		return
	e.sign = sign_
	var piles: Dictionary = e.piles
	for id: String in piles.keys():
		if int(want.get(id, 0)) < 1:
			(piles[id] as Node).queue_free()
			piles.erase(id)
	var laid := false
	for id: String in want:
		if int(want[id]) < 1:
			continue
		if not piles.has(id):
			if laid:
				e.sign = 0  # место под штабель ищут дорого: по одному за раз, остальные - в следующий
				continue
			if piles.size() >= KINDS:
				continue
			laid = true
			var xf: Transform3D = seat.call(id) if seat.is_valid() else _near(by, id)
			if xf.origin == Vector3.INF:
				continue
			var h := SitePile.new(crew)
			h.put_at(xf)
			add_child(h)
			piles[id] = h
		(piles[id] as SitePile).lay(id, int(want[id]))


func _near(by: Vector3, id: String) -> Transform3D:
	var f := SitePile.foot(id)
	var c := by
	for ring in 8:
		for k in 1 if ring == 0 else 10:
			var a := k * TAU / 10.0 + ring
			var p := c + Vector3(cos(a), 0, sin(a)) * (ring * 0.9)
			var xf := Stash._seat(p, f)
			if Stash.room(xf, f, rects()):
				return xf
	return Transform3D(Basis.IDENTITY, Vector3.INF)


## Где лежит это у стройки: [место, след]. Пусто - нет такого.
func at(key: String, id: String) -> Array:
	var h: Variant = _sets.get(key, {}).get("piles", {}).get(id)
	return [(h as SitePile).global_transform, SitePile.foot(id)] if is_instance_valid(h) else []


func rects() -> Array:
	var out := []
	for k: String in _sets:
		for id: String in _sets[k].piles:
			var h: Variant = _sets[k].piles[id]
			if is_instance_valid(h):
				out.append([(h as SitePile).global_transform, SitePile.foot(id)])
	return out


func tick() -> void:
	for k: String in _sets.keys():
		if Time.get_ticks_msec() - int(_sets[k].t) > STALE:
			_clear(_sets[k])
			_sets.erase(k)


func _clear(e: Dictionary) -> void:
	for id: String in e.piles:
		if is_instance_valid(e.piles[id]):
			(e.piles[id] as Node).queue_free()
	e.piles = {}
