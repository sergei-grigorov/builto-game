class_name Keep
extends RefCounted
## Вместилище под руками игрока: сундук, груз (тюк, ящик, бочонок) или общий запас отряда. Экран у всех один (ChestScreen),
## а что внутри, куда это класть и что не влезет, каждое знает само.


func title() -> String:
	return ""


## Строчка под названием: вес, предел или чьё это.
func note() -> String:
	return ""


func at() -> Vector3:
	return G.player.global_position


func cells() -> int:
	return 24


## Сколько всё это весит вместе с тарой, если унести целиком.
func weight() -> float:
	var w := 0.0
	for q: Dictionary in list():
		w += Items.weight(q) if not q.is_empty() else 0.0
	return w


## Что лежит, по порядку ячеек. Пустые - {}.
func list() -> Array:
	return []


## Сколько не вошло.
func put(st: Dictionary) -> int:
	return int(st.get("n", 1))


func take(_i: int, _n: int) -> Dictionary:
	return {}


## Почему такое сюда не кладут; пусто - можно.
func refuse(_st: Dictionary) -> String:
	return ""


func close() -> void:
	pass


## Чужое общее: взять отсюда - значит украсть.
func foreign() -> bool:
	return false


## Перетащили пальцем: вместо прежнего в ячейке теперь это.
func replace(i: int, st: Dictionary) -> void:
	var was := list()
	if i < was.size() and not (was[i] as Dictionary).is_empty():
		take(i, int(was[i].get("n", 1)))
	if st.is_empty():
		return
	st = st.duplicate(true)
	st.n = put(st)
	if int(st.n) > 0:
		G.player.bag.gain(st, at())


## Сундук и бочка в доме: у каждой вещи своя ячейка.
class Chest extends Keep:
	var piece: Build.Piece
	var _had: Array = []  # что лежало, когда открыл

	func _init(p: Build.Piece) -> void:
		piece = p
		if piece.folk > 0:
			_had = list().duplicate(true)

	func title() -> String:
		return Items.title(piece.item)

	func at() -> Vector3:
		return piece.xf.origin

	func list() -> Array:
		var a: Array = piece.data.items
		while a.size() < cells():
			a.append({})
		return a

	func put(st: Dictionary) -> int:
		var to := list()
		var n := int(st.get("n", 1))
		for pass_i in 2:
			for i in to.size():
				if n <= 0:
					return 0
				var q: Dictionary = to[i]
				if pass_i == 0 and not q.is_empty() and Bag.same(q, st) and Bag.limit_of(st) > 1:
					var c := st.duplicate()
					c.n = n
					n = Bag.merge(q, c)
				elif pass_i == 1 and q.is_empty():
					to[i] = st.duplicate(true)
					to[i].n = n
					n = 0
		return n

	func take(i: int, n: int) -> Dictionary:
		var to := list()
		var out: Dictionary = (to[i] as Dictionary).duplicate(true)
		if n >= int(out.get("n", 1)):
			to[i] = {}
		else:
			out.n = n
			to[i].n = int(to[i].n) - n
		return out

	func replace(i: int, st: Dictionary) -> void:
		list()[i] = st

	func close() -> void:
		var a: Array = piece.data.items
		if piece.folk > 0:
			G.folk.trial.looted(piece, _had, a)
		while not a.is_empty() and (a[-1] as Dictionary).is_empty():
			a.pop_back()


## Тюк, ящик, бочонок, палета: предел по весу.
class Load extends Keep:
	var st: Dictionary
	var crew: Squad = null  # чей это груз: у тюков на судне с командой счёт общий, см. Court.drew
	var _at: Vector3
	var _after: Callable

	func _init(of: Dictionary, where: Vector3, after: Callable) -> void:
		st = of
		_at = where
		_after = after

	func title() -> String:
		return Items.title(st.id)

	func note() -> String:
		return Lang.t("%d кг из %d") % [roundi(Cargo.weight(st) - Items.weight({"id": st.id, "n": 1})), int(Cargo.KG[st.id])]

	func at() -> Vector3:
		return _at

	func cells() -> int:
		return Cargo.PLACES

	func list() -> Array:
		return st.get("load", [])

	func put(q: Dictionary) -> int:
		var left := Cargo.pack(st, q)
		if crew:
			crew.court.drew(q.id, left - int(q.get("n", 1)))
		_after.call()
		return left

	func take(i: int, n: int) -> Dictionary:
		var a: Array = st.get("load", [])
		if i >= a.size():
			return {}
		var out: Dictionary = (a[i] as Dictionary).duplicate(true)
		if n >= int(out.get("n", 1)):
			a.remove_at(i)
		else:
			out.n = n
			a[i].n = int(a[i].n) - n
		if crew:
			crew.court.drew(out.id, int(out.get("n", 1)))
		_after.call()
		return out

	func refuse(q: Dictionary) -> String:
		if q.is_empty():
			return ""
		if Cargo.is_cargo(q.id) or q.id in ["boulder", "carcass"] or Hands.on_shoulder(q) and not st.id in Cargo.OPEN:
			return Lang.t("%s сюда не положишь") % Items.title(q.id)
		if not Stock.takes(st.id, q.id):
			return Lang.t("Сюда кладут только: %s") % Lang.low(Items.title(Stock.KIND[st.id].id))
		if Stock.KIND.has(st.id) and Stock.space(st) <= 0:
			return Lang.t("Больше не влезает")
		var one := Items.weight({"id": q.id, "n": 1})
		if Cargo.weight(st) + one > float(Cargo.KG[st.id]):
			return Lang.t("Больше не влезает: предел %d кг") % int(Cargo.KG[st.id])
		if list().size() >= Cargo.PLACES and not list().any(func(o: Dictionary) -> bool: return o.id == q.id):
			return Lang.t("Больше не влезает: %d разных вещей") % Cargo.PLACES
		return ""


## Запас отряда или команды. kind - тара, у которой стоят: в бочонке еда, в тюке ткань и волокно, в ящике остальное; пусто - весь.
class Pool extends Keep:
	var squad: Squad
	var kind := ""
	var _at: Vector3

	func _init(s: Squad, k: String, where: Vector3) -> void:
		squad = s
		kind = k
		_at = where

	func title() -> String:
		return Lang.t("Запас: %s") % Lang.low(squad.word()) if kind == "" else Items.title(kind)

	func foreign() -> bool:
		return Ration.foreign(squad)

	func note() -> String:
		if foreign():
			return Lang.t("Общее, не твоё: класть можно, брать - кража")
		return Lang.t("Весь запас отряда") if kind == "" else Lang.t("Из запаса отряда")

	func at() -> Vector3:
		return _at

	func cells() -> int:
		return maxi(24, ceili(list().size() / 6.0) * 6)

	func list() -> Array:
		var all := {}
		if kind == "":
			for id: String in squad.store:
				if squad.count(id) > 0 and Items.has(id):
					all[id] = squad.count(id)
		else:
			all = squad.kept(kind)
		var out := []
		for id: String in all:
			out.append({"id": id, "n": int(all[id])})
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.n > b.n if a.n != b.n else str(a.id) < str(b.id))
		return out

	func put(st: Dictionary) -> int:
		squad.add(st.id, int(st.n))
		squad.court.drew(st.id, -int(st.n))
		G.folk.culprit.gave(squad, st.id, int(st.n))
		return 0

	func take(i: int, n: int) -> Dictionary:
		var a := list()
		if i >= a.size():
			return {}
		n = mini(n, int(a[i].n))
		squad.store[a[i].id] = squad.count(a[i].id) - n
		squad.court.drew(a[i].id, n)
		G.folk.culprit.took(squad, a[i].id, n)
		return {"id": a[i].id, "n": n}

	func refuse(q: Dictionary) -> String:
		if q.is_empty():
			return ""
		# В общем запасе только счёт: ношеное, заправленное и недоеденное в нём потеряло бы своё.
		if q.has("d") and float(q.d) < 0.999 or q.has("l") or q.has("load") or q.has("x") or q.has("klad") or Cargo.is_cargo(q.id) or q.id in ["boulder", "carcass"]:
			return Lang.t("%s в общий запас не кладут") % Items.title(q.id)
		if kind != "":
			var b := Cargo.box_for(q.id)
			if b != kind and not (kind in ["crate", "trunk"] and b in ["crate", "trunk"]):
				return Lang.t("%s держат в другой таре: %s") % [Items.title(q.id), Lang.low(Items.title(b))]
		return ""
