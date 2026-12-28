class_name Deed
extends RefCounted
## Дом игрока в чужой деревне: его можно продать, а брошенный надолго деревня считает ничьим и заселяет сама.

const NEAR := 48.0
const LEFT := 10.0  # через столько суток без хозяина дом ничей
const CELL := 2.0
const LEAST := 20  # меньше деталей - ещё не дом

var mine: Dictionary = {}  # деревня -> {t: когда хозяина видели в последний раз}
var _t := 5.0


func tick(dt: float) -> void:
	if not _ids.is_empty():
		# В городе вокруг середины тысячи деталей, и почти все деревенские: перебираем их понемногу.
		if _sort(_ids, _from, _from + 250, _cells):
			_ids = PackedInt32Array()
			if _pick(_cells).is_empty():
				mine.erase(_of.id)
			else:
				mine[_of.id] = {"t": G.sky.time}
			_cells = {}
		_from += 250
		return
	_t -= dt
	if _t > 0.0:
		return
	_t = 12.0
	var v := G.folk.at(G.player.global_position, NEAR + 12.0)
	if v.is_empty():
		return
	_of = v
	_from = 0
	_ids = G.build.structure.near(v.p, NEAR)
	if _ids.is_empty():
		mine.erase(v.id)


var _ids := PackedInt32Array()
var _from := 0
var _cells: Dictionary = {}
var _of: Dictionary = {}


## Самая большая постройка игрока у деревни, если под её крышей можно жить: {at, ids, price}.
func find(v: Dictionary) -> Dictionary:
	var cells := {}
	_sort(G.build.structure.near(v.p, NEAR), 0, 1 << 30, cells)
	return _pick(cells)


## Разложить постройки игрока по клеткам. Правда - дошли до конца.
static func _sort(ids: PackedInt32Array, from: int, to: int, cells: Dictionary) -> bool:
	for i in range(from, mini(to, ids.size())):
		var id := ids[i]
		var p: Build.Piece = G.build.parts.get(id)
		if p == null or p.folk > 0 or p.v or p.data.has("trek") or p.data.has("tent") or p.data.has("hull") or p.data.has("keel") or p.item in ["stick", "hammock", "bough_fir", "bough"]:
			continue
		var half := p.xf.basis.x.normalized() * p.size.x * 0.5
		for k: float in [-0.9, 0.0, 0.9]:
			var o := p.xf.origin + half * k
			(cells.get_or_add(Vector2i(floori(o.x / CELL), floori(o.z / CELL)), {}) as Dictionary)[id] = true
	return to >= ids.size()


func _pick(cells: Dictionary) -> Dictionary:
	var best := {}
	while not cells.is_empty():
		var open: Array = [cells.keys()[0]]
		var ids := {}
		while not open.is_empty():
			var c: Vector2i = open.pop_back()
			if not cells.has(c):
				continue
			ids.merge(cells[c])
			cells.erase(c)
			for i in 9:
				open.append(c + Vector2i(i % 3 - 1, i / 3 - 1))
		if ids.size() > best.size():
			best = ids
	if best.size() < LEAST:
		return {}
	var mid := Vector3.ZERO
	var over := 0
	var cost := 0.0
	for id: int in best:
		var p: Build.Piece = G.build.parts[id]
		mid += p.xf.origin / best.size()
		over += 1 if p.xf.origin.y - G.world.top(p.xf.origin.x, p.xf.origin.z) > 1.8 else 0
		cost += maxf(1.0, Folk.price(p.item)) * (0.8 if p.fix == "" else 0.6)
	if over < 3:
		return {}
	mid.y = G.world.top(mid.x, mid.z)
	for id: int in best:
		var p: Build.Piece = G.build.parts[id]
		if p.item == "plank" and absf(p.xf.basis.y.normalized().y) > 0.9 and G.flat(p.xf.origin).distance_to(G.flat(mid)) < 1.6 and p.xf.origin.y - mid.y < 1.3:
			mid.y = maxf(mid.y, p.xf.origin.y)
	return {"at": mid, "ids": best.keys(), "price": int(20.0 + cost)}


## Продать деревне: платят из казны, дальше дом живёт как все остальные.
func sell(v: Dictionary, h: Dictionary) -> int:
	var pay := mini(int(h.price), int(v.coins))
	v.coins = int(v.coins) - pay
	G.player.bag.gain({"id": "coin", "n": pay})
	G.folk.thanks(v, 4.0, "trade")
	_hand_over(v, h)
	G.snd.ui("coin")
	return pay


func _hand_over(v: Dictionary, h: Dictionary) -> void:
	for id: int in h.ids:
		if G.build.parts.has(id):
			var p: Build.Piece = G.build.parts[id]
			p.folk = 1
			p.data.folk = 1
	if G.player.home != Vector3.INF and G.flat(G.player.home).distance_to(G.flat(h.at)) < 7.0:
		G.player.home = Vector3.INF
	mine.erase(v.id)
	(v.get_or_add("bought", []) as Array).append(G.arr(h.at))
	enlist(v)


## Записать купленные дома деревне. Пока идёт своя стройка, ждём: последний в списке - тот, что строят.
func enlist(v: Dictionary) -> void:
	if not v.has("bought") or not (v.queue as Array).is_empty() or v.has("fix"):
		return
	for at: Array in v.bought:
		v.done.append("house")
		v.plots.append(at)
		(v.get_or_add("fit", {}) as Dictionary)[str(v.done.size() - 1)] = 1
		v.bonus = int(v.get("bonus", 0)) + 1
		v.moved = 1.0  # дом свободен: пусть переезжают соседи
	v.erase("bought")
	if G.folk._live.has(v.id):
		G.folk._people(v)


## Игрок вернулся в деревню: не слишком ли долго его дом стоял пустой.
func claim(v: Dictionary) -> void:
	if not mine.has(v.id) or G.sky.time - float(mine[v.id].t) < LEFT:
		return
	var h := find(v)
	mine.erase(v.id)
	if h.is_empty():
		return
	_hand_over(v, h)
	G.say(Lang.t("%s: тебя так долго не было, что дом сочли ничьим. Там теперь живёт семья") % v.name, "bad")


func save() -> Dictionary:
	return mine


func restore(d: Dictionary) -> void:
	mine = d
