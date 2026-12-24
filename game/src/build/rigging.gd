class_name Rigging
## Оснастка мачты по порядку: штаг вперёд, потом у каждой реи фал и брасы, у гика фал и шкот. Верёвки берутся из кучи у мачты,
## за раз ставится одна снасть, поэтому можно остановиться на любом месте и продолжить потом.


## Что ставить следующим: {name, cost, a, b}. Пусто - всё на месте или мачта не на киле.
static func next(q: Build.Piece) -> Dictionary:
	var mast: Build.Piece = q.v._real(q) if q.v else q
	if mast == null or not mast.data.has("keel"):
		return {}
	var rig: Rig = q.v.rig if q.v else G.build.rig
	var s := Yard.ship_of(q)
	if s == null or s.ribs.size() < 2:
		return {}
	var inv := (rig.get_parent() as Node3D).global_transform.affine_inverse() if q.v else Transform3D.IDENTITY
	var sx := inv * s.xf  # оси киля в осях хозяина
	var rid := Rig.rid_of(mast)
	var top := mast.size.x * 0.5
	if mast.data.get("step", "") == "bow":
		return {}
	# Штаг: к бушприту, к следующей мачте или к носу.
	var fore: Build.Piece = null
	var x := float(mast.data.get("x", 0.0))
	for p in s.masts:
		if p == mast or p.data.has("beam"):
			continue
		if float(p.data.get("x", 0.0)) > x and (fore == null or float(p.data.x) < float(fore.data.x)):
			fore = p
	if fore and not _linked(rig, rid, int(fore.data.get("rid", -1))):
		var e := Vector3(fore.size.x * (0.44 if fore.data.get("step", "") == "bow" else 0.05), 0.0, 0)
		var a := {"p": mast, "e": Vector3(top - 0.4, 0, 0)}
		var b := {"p": fore, "e": e}
		if _len(a, b) < 14.0:
			return _make("штаг", a, b)
	for p in rig.spars:
		if int(p.data.get("mast", -1)) != rid:
			continue
		var rail := _rail(s, x, 0.6)
		var far := _rail(s, x, 2.2)
		if not rig.has_role(p, "halyard"):
			var deck := _deck(s, sx, x - 0.5)
			if deck.is_empty():
				continue
			return _make("фал реи" if p.fix == "yard" else "фал гика", {"p": p, "e": Vector3(0 if p.fix == "yard" else -p.size.x * 0.5 + 0.1, 0, 0)}, deck)
		if p.fix == "boom":
			if not rig.has_role(p, "sheet"):
				var deck := _deck(s, sx, x - p.size.x * 0.8)
				if not deck.is_empty():
					return _make("шкот гика", {"p": p, "e": Vector3(p.size.x * 0.44, 0, 0)}, deck)
			continue
		for e: float in [-1.0, 1.0]:
			var have := false
			for l in rig.lines:
				if l.data.role == "brace" and rig.spar_of(l) == p:
					var k: Array = l.data.a if int(l.data.a[0]) == int(p.data.rid) else l.data.b
					have = have or signf(float(k[1])) == e
			if have:
				continue
			var tip := {"p": p, "e": Vector3(p.size.x * 0.47 * e, 0, 0)}
			# К тому борту, который ближе к этому концу реи.
			var z := signf((sx.affine_inverse() * (p.xf * (tip.e as Vector3))).z)
			var r: Build.Piece = far if far else rail
			if r == null:
				continue
			var k := 1 if z > 0.0 else 0
			return _make("брас " + ("правый" if z > 0.0 else "левый"), tip, {"p": r, "e": Vector3(0, float(r.data.top[k]) - r.size.y * 0.5 - 0.03, Shaped.breadth(r.data, float(r.data.top[k])) * z)})
	return {}


static func _xf(p: Build.Piece) -> Transform3D:
	return Rig.now(p) if Rig.soft(p) else p.xf


static func _len(a: Dictionary, b: Dictionary) -> float:
	return (_xf(a.p) * (a.e as Vector3)).distance_to(_xf(b.p) * (b.e as Vector3))


static func _make(name: String, a: Dictionary, b: Dictionary) -> Dictionary:
	return {"name": name, "cost": ceili(_len(a, b) / 5.0), "a": a, "b": b}


static func _linked(rig: Rig, a: int, b: int) -> bool:
	for l in rig.lines:
		var k := [int(l.data.a[0]), int(l.data.b[0])]
		if a in k and b in k:
			return true
	return false


## Шпангоут позади мачты на расстоянии около back.
static func _rail(s: Yard.Ship, x: float, back: float) -> Build.Piece:
	var best: Build.Piece = null
	for p in s.ribs:
		if best == null or absf(float(p.data.x) - (x - back)) < absf(float(best.data.x) - (x - back)):
			best = p
	return best


## Место на верхней палубе у оси судна.
static func _deck(s: Yard.Ship, sx: Transform3D, x: float) -> Dictionary:
	var best: Build.Piece = null
	var bs := -1e9
	for p in s.decks:
		var o := sx.affine_inverse() * p.xf.origin
		var k := o.y * 3.0 - absf(o.x - x) - absf(o.z - 0.3)
		if absf(o.x - x) < 2.4 and absf(o.z) < 1.4 and k > bs:
			bs = k
			best = p
	if best == null:
		return {}
	var o := sx.affine_inverse() * best.xf.origin
	return {"p": best, "e": best.xf.affine_inverse() * (sx * Vector3(clampf(x, o.x - best.size.x * 0.4, o.x + best.size.x * 0.4), o.y + 0.04, o.z))}


static func fit(q: Build.Piece) -> void:
	var n := next(q)
	if n.is_empty():
		return
	var b := G.player.bag
	if b.have("rope") < int(n.cost):
		G.say("На %s нужно верёвок: %d. Навали их у мачты" % [n.name, int(n.cost)], "bad")
		return
	b.spend("rope", int(n.cost))
	var rig: Rig = q.v.rig if q.v else G.build.rig
	var a: Dictionary = n.a
	var c: Dictionary = n.b
	var pa := _xf(a.p) * (a.e as Vector3)
	var pb := _xf(c.p) * (c.e as Vector3)
	rig.put("line", Transform3D(Basis.IDENTITY, (pa + pb) * 0.5), Vector3(pa.distance_to(pb), 0.04, 0.04), {"a": [Rig.rid_of(a.p), a.e.x, a.e.y, a.e.z], "b": [Rig.rid_of(c.p), c.e.x, c.e.y, c.e.z], "ropes": int(n.cost)})
	Yard.touch()
	G.snd.any("creak", 3, G.player.global_position, -4.0)
	G.hud.tips.did("rig")
