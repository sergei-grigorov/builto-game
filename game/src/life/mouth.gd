class_name Mouth
extends RefCounted
## Вход в гавань. Косу кладут по берегу, а дно и пирсы у каждого порта свои, и бывало, что порт сам загораживал путь к своему же
## причалу. К каждому причалу ищут дорогу той же мерой, какой ходят суда, для самого большого из тех, кто сюда встанет. Заперто -
## косу кладут короче, а у построенного порта разбирают столько глыб, чтобы судно прошло.

## Для каждого причала - самое большое судно, какое к нему встанет и дойдёт, когда косы нет, и двое поменьше: [[чертёж, место], ...], и куда они выходят в море.
static func spots(port: Dictionary, still: Array) -> Array:
	var D := G.folk.dockside
	var plans := Kinds.LIST.keys().map(func(id: String) -> String: return Traders.MARK + id)
	plans.sort_custom(func(a: String, b: String) -> bool: return float(Traders.of(a).l) > float(Traders.of(b).l))
	var all := func(_a: Vector3, _y: float) -> bool: return true
	var none := func(_s: String, _a: Vector3, _y: float) -> bool: return false
	var out := []
	var all_ := []
	var sea := Vector3.INF
	var most := 0.0
	var gates := {}
	for i in (port.berths as Array).size():
		var used := {}
		var fit := []
		for k in (port.berths as Array).size():
			if k != i:
				used["b%d" % k] = true
		for plan_: String in plans:
			var c := Traders.of(plan_)
			var q: Dictionary = port.berths[i]
			if float(c.l) > float(q.l) or float(c.deep) > float(q.deep) or float(c.l) < 6.5 and not fit.is_empty():
				continue
			var spot: Dictionary = D._at_pier(port, float(c.l), float(c.wide), float(c.deep), used, all, none)
			if str(spot.get("slot", "")) != "b%d" % i:
				continue
			var key := (G.vec(spot.gate) / 8.0).round()
			if not gates.has(key):
				gates[key] = Dockside._way_out(G.vec(spot.gate), still)
			var way: Array = gates[key]
			if float(way[0]) < float(c.deep):
				continue
			fit.append([plan_, spot])
			if float(way[0]) > most:
				most = float(way[0])
				sea = way[1]
		all_.append(fit)
	# Самому большому бывает не повернуться и без косы - форт или пирсы не дают. Тогда причал меряют тем, кто поменьше. А где проходит
	# большое, там малое не всегда разворачивается так же: среднее и самое малое проверяют тоже.
	for fit: Array in all_:
		var big := -1
		for i in fit.size():
			if _goes(fit[i], sea, still):
				big = i
				break
		if big < 0:
			continue
		out.append(fit[big])
		for i: int in [floori((big + fit.size()) * 0.5), fit.size() - 1]:
			if i != big and not fit[i] in out:
				out.append(fit[i])
	return [out, sea]


## Каким причалам эти камни закрывают море. Причал, к которому и без них не пройти, не в счёт.
static func shut(list: Array, sea: Vector3, still: Array, stones: Array) -> Array:
	return list.filter(func(s: Array) -> bool: return not _goes(s, sea, still + stones) and _goes(s, sea, still))


static func _goes(s: Array, sea: Vector3, walls: Array, more := []) -> bool:
	var way := Dockside._route(Warp.by_plan(s[0]), s[1], {"gate": G.arr(sea), "sea": true}, float(Traders.of(s[0]).deep), walls, [], more)
	more.append(way)
	return not way.is_empty()


const SPITS: Array[int] = [9, 7, 5, 3, 0]


## Какой длины класть косу, чтобы ко всем причалам осталась дорога: столько рядов глыб. 0 - маяк ставят на берегу. Считает рабочий поток,
## пока порт ещё только замышляют. others - пирсы и косы соседних портов. most - сколько мс можно думать, когда порт ставят прямо сейчас:
## не хватило - косы не будет вовсе.
static func spit(v: Dictionary, q: Dictionary, others: Array, most := 0) -> int:
	var since := Time.get_ticks_msec()
	var got := []
	var least := SPITS[-1]
	var few := 1 << 20
	for n in SPITS:
		if most > 0 and n != SPITS[0] and Time.get_ticks_msec() - since > most:
			return SPITS[-1]
		var me := {"id": v.id}
		var job := q.duplicate()
		job.spit = n
		Port.plan(me, job)
		var still := Dockside._built(me) + others
		if got.is_empty():
			got = spots(me.port, still)
		var bad := 0 if (got[0] as Array).is_empty() else shut(got[0], got[1], still, Dockside._mole(me)).size()
		if OS.has_environment("BUILTO_MOUTH"):
			print("      КОСА рядов ", n, " закрыто ", bad, " из ", (got[0] as Array).size())
		if bad < few:
			few = bad
			least = n
		if bad == 0:
			break
	return least


## Пирсы и косы соседних портов: через их гавань тоже ходят.
static func others(v: Dictionary) -> Array:
	var out := []
	var c := Vector2(v.shore[0], v.shore[1])
	for id: String in G.folk.villages:
		var b: Dictionary = G.folk.villages[id]
		if id != str(v.id) and b.get("shore") != null and Vector2(b.shore[0], b.shore[1]).distance_to(c) < 460.0:
			out.append_array(Dockside._built(b) + Dockside._mole(b))
	return out


# --- порт, который уже построен


## Проверить вход построенного порта, раз за его жизнь. Понемногу, из Dockside.tick: сперва спросить рабочий поток, потом разбирать.
static func look(v: Dictionary, asked: Dictionary) -> void:
	var p: Dictionary = v.port
	if p.get("mouth", false):
		return
	if not p.has("moles"):
		Dockside._mole(v)  # запись старого мира: камни косы обмеряют, когда игрок подойдёт
		return
	if p.has("pry"):
		_strip(v)
		return
	if asked.has(v.id):
		var q: Dictionary = asked[v.id]
		if q.got == null:
			return
		asked.erase(v.id)
		var ids: Array = q.ids
		var pry := (q.got.cut as Array).map(func(k: int) -> int: return int(ids[k]))
		if q.got.tower:
			pry = pry.filter(func(id: int) -> bool: return not id in q.base)
			for id: int in G.build.structure.near(q.tip, 6.0):
				var e: Build.Piece = G.build.parts.get(id)
				if e and e.folk > 0 and G.flat(e.xf.origin - (q.tip as Vector3)).length() < 4.6 and not id in pry:
					pry.append(id)
		if pry.is_empty():
			p.mouth = true
		else:
			p.pry = pry
		return
	var at := G.arr_xf((p.wings as Array)[-1][0]).origin if not (p.get("wings", []) as Array).is_empty() else G.arr_xf(p.xf).origin
	var stones := []
	var base := []
	for id: int in G.build.structure.near(at, 90.0):
		var e: Build.Piece = G.build.parts.get(id)
		if e == null or e.folk <= 0 or e.v != null or Port.mole([[e.item, e.xf, e.size]], float(p.y)).is_empty():
			continue
		if e.item == "block" and e.size.x > 1.6 and e.size.z > 1.6 and e.size.x < 2.6 and e.size.y > 0.8:
			stones.append(e)
		elif e.item == "ashlar" and absf(e.size.x - 6.6) < 0.01 and absf(e.size.z - 6.6) < 0.01:
			base.append(e)
	if stones.is_empty() and base.is_empty():
		p.mouth = true
		return
	var tip: Vector3 = (base[0] as Build.Piece).xf.origin if not base.is_empty() else at
	for id: int in G.build.structure.near(tip, 6.0) if not base.is_empty() else []:
		var e: Build.Piece = G.build.parts.get(id)
		if e and e.item == "ashlar" and not e in base and e.folk > 0 and G.flat(e.xf.origin - tip).length() < 0.2 and not Port.mole([[e.item, e.xf, e.size]], float(p.y)).is_empty():
			base.append(e)
	# От берега к маяку: дальние от него - первые.
	stones.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return a.xf.origin.distance_to(tip) > b.xf.origin.distance_to(tip) if not base.is_empty() else a.xf.origin.distance_to(at) < b.xf.origin.distance_to(at))
	var rows := []
	for i in ceili(stones.size() / 2.0):
		rows.append(range(i * 2, mini(i * 2 + 2, stones.size())))
	var all: Array = stones + base
	var boxes := all.map(func(e: Build.Piece) -> Array: return Dockside._box(e.xf.origin, e.xf.basis.get_euler().y, e.size.z, e.size.x))
	var rest := Dockside._mole(v).filter(func(w: Array) -> bool: return not boxes.any(func(b: Array) -> bool: return (b[0] as Vector2).distance_to(w[0]) < 0.05))
	var still := Dockside._built(v) + others(v) + rest
	var port := p.duplicate(true)
	var from := stones.size()
	var q := {"got": null, "ids": all.map(func(e: Build.Piece) -> int: return e.id), "tip": tip, "base": base.map(func(e: Build.Piece) -> int: return e.id)}
	asked[v.id] = q
	G.ask(q, "got", func() -> Dictionary:
		var got := spots(port, still)
		return gap(got[0], got[1], still, boxes, rows, range(from, boxes.size())) if not (got[0] as Array).is_empty() else {"cut": [], "tower": false, "bad": 0})


## Разбирают по камню. Видит игрок - снимает житель, см. Crew._unspit; не видит - камень уходит за тот же срок без него.
static func _strip(v: Dictionary) -> void:
	var p: Dictionary = v.port
	var left: Array = (p.pry as Array).filter(func(id: int) -> bool: return G.build.parts.has(id))
	if left.size() != (p.pry as Array).size():
		p.pry = left
	for id: int in left:
		if Dockside.hidden((G.build.parts[id] as Build.Piece).xf.origin):
			take(v, id)
			break
	if (p.pry as Array).is_empty():
		p.erase("pry")
		p.mouth = true
		# Промеры и дороги были с прежней косой.
		G.folk.dockside._exits.erase(v.id)
		G.folk.dockside._pools.erase(v.id)


## Камня больше нет - и судам его не обходить.
static func take(v: Dictionary, id: int) -> void:
	var e: Build.Piece = G.build.parts.get(id)
	(v.port.pry as Array).erase(id)
	if e == null:
		return
	var o := e.xf.origin
	var yaw := e.xf.basis.get_euler().y
	v.port.moles = (v.port.get("moles", []) as Array).filter(func(q: Array) -> bool: return Vector2(q[0], q[1]).distance_to(G.flat(o)) > 0.05 or absf(float(q[3]) - e.size.z) > 0.05 or absf(angle_difference(float(q[2]), yaw)) > 0.01)
	G.build.lifting = true
	G.build.remove(id)
	G.build.lifting = false


const CELL := 4.0
const HALF := 40  # клеток от середины гавани до края карты


## Порт уже стоит, а вход заперт: какие глыбы разобрать. rows - глыбы косы по рядам, от берега к маяку: [номер в stones, ...]. Проход ищут
## самый узкий, какой годится: сперва по карте гавани, потом той же мерой, какой ходят суда. tower - номера камней маяка: его трогают
## последним. {cut - номера камней, tower - мешает и сам маяк, bad - сколько причалов было заперто}.
static func gap(list: Array, sea: Vector3, still: Array, stones: Array, rows: Array, tower: Array) -> Dictionary:
	var bad := shut(list, sea, still, stones)
	if bad.is_empty():
		return {"cut": [], "tower": false, "bad": 0}
	var maps := bad.map(func(s: Array) -> Dictionary: return _map(s, sea, still, stones))
	for down: bool in ([false, true] if not tower.is_empty() else [false]):
		for wide in range(0 if down else 1, rows.size() + 1):
			for from in range(rows.size() - wide, -1, -1):  # сперва с дальнего конца: ближнее держит дорогу к маяку
				var cut := {}
				for r in range(from, from + wide):
					for k: int in rows[r]:
						cut[k] = true
				if down:
					for k: int in tower:
						cut[k] = true
				if maps.all(func(m: Dictionary) -> bool: return _leaks(m, cut)):
					var left := range(stones.size()).filter(func(k: int) -> bool: return not cut.has(k)).map(func(k: int) -> Array: return stones[k])
					if bad.all(func(s: Array) -> bool: return _goes(s, sea, still + left)):
						return {"cut": cut.keys(), "tower": down, "bad": bad.size()}
				if wide == 0:
					break
	return {"cut": [], "tower": false, "bad": bad.size()}


## Вода гавани для этого судна: где пройдёт, если камней нет, какие клетки закрывает каждый камень, откуда оно идёт и куда.
static func _map(s: Array, sea: Vector3, still: Array, stones: Array) -> Dictionary:
	var more := []
	_goes(s, sea, still, more)
	var way: Array = more.pop_back()
	var c := G.vec(s[1].at)
	var o := Warp.by_plan(s[0])
	var aside := float(o[0][2]) + 1.4  # прикидка: последнее слово за дорогой судна
	var need := float(Traders.of(s[0]).deep)
	var free := {}
	for x in range(-HALF, HALF + 1):
		for z in range(-HALF, HALF + 1):
			var p := c + Vector3(x, 0, z) * CELL
			if Dockside._deep(p) >= need and not still.any(func(w: Array) -> bool: return Warp.gap(G.flat(p), w) < aside):
				free[Vector2i(x, z)] = true
	var over := []
	for w: Array in stones:
		var got := []
		var at := Vector2i(roundi(((w[0] as Vector2).x - c.x) / CELL), roundi(((w[0] as Vector2).y - c.z) / CELL))
		var r := ceili((maxf(float(w[3]), float(w[4])) * 1.5 + aside) / CELL)
		for x in range(-r, r + 1):
			for z in range(-r, r + 1):
				var k := at + Vector2i(x, z)
				if free.has(k) and Warp.gap(Vector2(c.x, c.z) + Vector2(k) * CELL, w) < aside:
					got.append(k)
		over.append(got)
	# Дверь - там, где дорога без камней выходит за край карты.
	var door: Vector3 = way[-1]
	for i in way.size() - 1:
		var a: Vector3 = way[i]
		var b: Vector3 = way[i + 1]
		for t in ceili(G.flat(a).distance_to(G.flat(b)) / CELL):
			var p := a.move_toward(b, t * CELL)
			if maxf(absf(p.x - c.x), absf(p.z - c.z)) > (HALF - 2) * CELL and door == way[-1]:
				door = p
	return {"free": free, "over": over, "from": _cell(way[0], c), "to": _cell(door, c)}


static func _cell(p: Vector3, c: Vector3) -> Vector2i:
	return Vector2i(clampi(roundi((p.x - c.x) / CELL), -HALF, HALF), clampi(roundi((p.z - c.z) / CELL), -HALF, HALF))


static func _leaks(m: Dictionary, cut: Dictionary) -> bool:
	var shut_ := {}
	for k in (m.over as Array).size():
		if not cut.has(k):
			for q: Vector2i in m.over[k]:
				shut_[q] = true
	var free: Dictionary = m.free
	var seen := {m.from: true}
	var line: Array[Vector2i] = [m.from]
	var i := 0
	while i < line.size():
		var q := line[i]
		i += 1
		if maxi(absi(q.x - (m.to as Vector2i).x), absi(q.y - (m.to as Vector2i).y)) <= 2:
			return true
		for d: Vector2i in Pilot.MOVES:
			if free.has(q + d) and not seen.has(q + d) and not shut_.has(q + d):
				seen[q + d] = true
				line.append(q + d)
	return false
