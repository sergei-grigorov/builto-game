class_name Rigging
## Оснастка мачты. У мачты сваливают парусину, верёвки и брёвна, наводятся на неё и выбирают, что делать: реи ярусами и паруса
## на них, косую бизань, ванты, штаги со стакселями и кливерами, марс, фалы и брасы, вымпел. Команда делает то же сама.

const SAIL_K := 0.46  # парусины на квадратный метр


## Ярусы рей над палубой: [[высота реи, высота полотна, доля ширины]].
static func tiers(free: float) -> Array:
	var n := 1 if free < 5.6 else 2 if free < 10.5 else 3 if free < 17.0 else 4
	var part: Array = [[1.0], [0.56, 0.44], [0.43, 0.34, 0.23], [0.36, 0.28, 0.21, 0.15]][n - 1]
	var out := []
	var y := 1.35
	var use := free - 1.35 - 0.45
	for i in n:
		var h: float = use * part[i]
		y += h
		out.append([y, h - (0.12 if i == 0 else 0.22), [1.0, 0.80, 0.60, 0.44][i]])
	return out


## Мачта и всё, что к ней относится: {mast, rig, s, sx, x, deck, top, th, fore, aft, wide}. Пусто - мачта не на судне.
static func look(q: Build.Piece) -> Dictionary:
	var mast: Build.Piece = q.v._real(q) if q.v else q
	if mast == null or not mast.data.has("keel") or mast.data.get("step", "") == "bow":
		return {}
	var s := Yard.ship_of(q)
	if s == null or s.ribs.size() < 2:
		return {}
	var rig: Rig = q.v.rig if q.v else G.build.rig
	var inv := (rig.get_parent() as Node3D).global_transform.affine_inverse() if q.v else Transform3D.IDENTITY
	var sx := inv * s.xf  # оси киля в осях хозяина
	var o := sx.affine_inverse() * mast.xf.origin
	var x := float(mast.data.get("x", o.x))
	var d := _deck(s, sx, x)
	var deck := (sx.affine_inverse() * ((d.p as Build.Piece).xf * (d.e as Vector3))).y if not d.is_empty() else 1.0
	var fore: Build.Piece = null
	var last := true
	var room := x + s.len() * 0.5 + 1.4  # до кормы или до следующей мачты
	for p in s.masts:
		if p == mast or p.data.has("beam") or p.item != "mast" and p.data.get("step", "") == "":
			continue
		if float(p.data.get("x", 0.0)) > x and (fore == null or float(p.data.x) < float(fore.data.x)):
			fore = p
		if float(p.data.get("x", 0.0)) < x - 0.3:
			last = false
			room = minf(room, x - float(p.data.x) - 0.55)
	return {"mast": mast, "rig": rig, "s": s, "sx": sx, "x": x, "deck": deck, "top": o.y + mast.size.x * 0.5, "th": maxf(mast.size.y, mast.size.z), "fore": fore, "last": last, "room": room, "kind": str(mast.data.get("rig", "")), "wide": float(Yard.design(s, x, float(s.keel.data.get("w", 1.0)), float(s.keel.data.get("h", 1.0))).w)}


static func yard_long(k: Dictionary, t: Array) -> float:
	return clampf(float(k.wide) * 2.9, 2.4, 24.0) * float(t[2])


## Вид парусов мачты: пусто - прямые, а у последней ещё и бизань. topgaff - гафельный, над ним прямой марсель.
static var KINDS: Dictionary = Lang.deep({"": "Прямые", "gaff": "Гафельный", "topgaff": "Гафель и марсель", "cog": "Один большой", "lateen": "Латинский", "lug": "Люгерный"})


## С какого яруса на мачте прямые паруса. 9 - их нет.
static func from_tier(kind: String) -> int:
	return {"": 0, "cog": 0, "topgaff": 1}.get(kind, 9)


static func has_boom(kind: String, last: bool) -> bool:
	return kind != "cog" and (kind != "" or last)


## Ярусы рей этой мачты. У старинной - один большой парус во всю высоту.
static func rows(kind: String, free: float) -> Array:
	return [[free - 1.1, minf(free - 2.9, 11.0), 1.12]] if kind == "cog" else tiers(free)


## Косой парус мачты: {l - гик, y - его высота, sail - что записать парусу}.
static func aftsail(s: Yard.Ship, kind: String, x: float, room: float, deck: float, top: float) -> Dictionary:
	var by := boom_y(s, x, deck, room)
	var l := snappedf(clampf(room * (0.94 if kind in ["lateen", "lug"] else 1.0), 1.6, 9.0 if kind == "" else 14.0), 0.1)
	var h := maxf(1.2, (top - by - 0.4) * ((0.60 if tiers(top - deck).size() > 1 else 0.8) if kind == "" else float({"gaff": 0.88, "topgaff": 0.62, "lateen": 1.14, "lug": 0.96}[kind])))
	var sail := {"h": snappedf(h, 0.01), "n": maxi(2, ceili(l * h * 0.8 * SAIL_K)), "gaff": true}
	if kind in ["lateen", "lug"]:
		sail.cut = kind
	return {"l": l, "y": by, "sail": sail}


## Всё, что можно сделать с этой мачтой, по порядку: {k - вид, name, sort, need: {вещь: сколько}, done, fn}.
static func all(q: Build.Piece) -> Array:
	var k := look(q)
	if k.is_empty():
		return []
	var out := []
	var mast: Build.Piece = k.mast
	var rig: Rig = k.rig
	var s: Yard.Ship = k.s
	var sx: Transform3D = k.sx
	var rid := Rig.rid_of(mast)
	var x := float(k.x)
	# Ванты: без них мачта трещит в шторм, и по ним лезут наверх.
	for side: float in [1.0, -1.0]:
		var w := Yard.weave(q, side)
		var name := Lang.t("Ванты, %s борт") % (Lang.t("правый") if side > 0.0 else Lang.t("левый"))
		if w.has("more"):
			var net: Build.Piece = w.more
			var need := int(net.data.cost) - int(net.data.get("n", 0))
			out.append({"k": "net", "name": name, "sort": Lang.t("Стоячий такелаж"), "need": {"rope": need}, "done": false, "fn": func() -> void:
				var d: Dictionary = net.data.duplicate(true)
				d.done = 1.0
				d.n = int(net.data.cost)
				Yard.replace(net, q.v, d)})
		elif w.has("cost"):
			out.append({"k": "net", "name": name, "sort": Lang.t("Стоячий такелаж"), "need": {"rope": int(w.cost)}, "done": false, "fn": func() -> void:
				w.data.merge({"mast": rid, "n": int(w.cost), "cost": int(w.cost), "done": 1.0}, true)
				if q.v:
					q.v.attach("rope", w.xf, w.size, w.data)
				else:
					G.build.add("rope", w.xf, w.size, w.data, true)})
		else:
			out.append({"k": "net", "name": name, "sort": Lang.t("Стоячий такелаж"), "need": {}, "done": Lang.like(str(w.get("bad", "")), "уже", true), "no": w.get("bad", "")})
	# Штаги вперёд: к следующей мачте или к бушприту, на них паруса.
	if k.fore:
		var fore: Build.Piece = k.fore
		var bow: bool = fore.data.get("step", "") == "bow"
		var n := clampi(int((float(k.top) - float(k.deck)) / 4.0), 1, 3) if bow else 1 if float(k.top) - float(k.deck) < 9.0 else 2
		for i in n:
			var a := {"p": mast, "e": Vector3(mast.size.x * 0.5 - 0.35 - i * mast.size.x * (0.17 if bow else 0.30), 0, 0)}
			var b := {"p": fore, "e": Vector3(fore.size.x * (0.46 - 0.21 * i) if bow else -fore.size.x * 0.5 + _above(k, fore) + 1.6 + i * (float(k.top) - float(k.deck)) * 0.26, fore.size.y * 0.5, 0)}
			var have := _stay(rig, rid, Rig.rid_of(fore), i)
			var cost := ceili(_len(a, b) / 5.0)
			var nm := [Lang.t("Штаг"), Lang.t("Второй штаг"), Lang.t("Третий штаг")][i] as String
			out.append({"k": "stay", "name": nm + (Lang.t(" к бушприту") if bow else Lang.t(" к передней мачте")), "sort": Lang.t("Стоячий такелаж"), "need": {"rope": cost}, "done": have != null, "fn": func() -> void: _line(rig, a, b, cost, {"stay": i})})
			var area := _len(a, b) * _len(a, b) * 0.17
			out.append({"k": "jib", "name": [Lang.t("Кливер"), Lang.t("Второй кливер"), Lang.t("Летучий кливер")][i] if bow else [Lang.t("Стаксель"), Lang.t("Второй стаксель")][i], "sort": Lang.t("Паруса"), "need": {"sailcloth": maxi(2, ceili(area * SAIL_K)), "rope": 1}, "done": have != null and have.data.has("sail"), "no": "" if have else Lang.t("сначала %s") % nm.to_lower(), "fn": func() -> void:
				have.data.sail = {"n": maxi(2, ceili(area * SAIL_K))}
				have.data.up = 0.0
				rig.dirty = true})
	# Реи и прямые паруса ярусами.
	var t := rows(k.kind, float(k.top) - float(k.deck))
	for i in range(from_tier(k.kind), t.size()):
		var e: Array = t[i]
		var y := float(k.deck) + float(e[0])
		var p := _spar(rig, sx, rid, y, float(k.top) - float(k.deck), i)
		var L := snappedf(yard_long(k, e), 0.1)
		var row := [Lang.t("нижняя"), Lang.t("вторая"), Lang.t("третья"), Lang.t("четвёртая")][i] as String
		var at := sx * Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), Vector3(x + float(k.th) * 0.5 + 0.09, y, 0))
		var thick := Vector3(L, 0.12 + L * 0.008, 0.12 + L * 0.008)
		out.append({"k": "yard", "xf": at, "size": thick, "name": Lang.t("Рея, %s") % row, "sort": Lang.t("Реи и паруса"), "need": {"log": maxi(1, ceili(L / 4.2)), "rope": 1}, "done": p != null, "fn": func() -> void:
			rig.put("yard", at, thick, {"mast": rid, "rid": Rig.fresh(), "up": 0.0, "lift": 0.0, "tier": i})})
		var h := float(e[1])
		out.append({"k": "sail", "name": Lang.t("Парус, %s рея") % row, "sort": Lang.t("Реи и паруса"), "need": {"sailcloth": maxi(1, ceili(L * h * SAIL_K)), "rope": 1}, "done": p != null and p.data.has("sail"), "no": "" if p else Lang.t("сначала рея"), "fn": func() -> void:
			p.data.sail = {"h": snappedf(h, 0.01), "n": maxi(1, ceili(L * h * SAIL_K))}
			rig.dirty = true})
	# Бизань: гик и гафель позади последней мачты.
	if has_boom(k.kind, k.last):
		var cut := aftsail(s, k.kind, x, float(k.room), float(k.deck), float(k.top))
		var L := float(cut.l)
		var bare: bool = k.kind in ["lateen", "lug"]
		var p: Build.Piece = null
		for o in rig.spars:
			if o.fix == "boom" and int(o.data.get("mast", -1)) == rid:
				p = o
		var at := sx * Transform3D(Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD), Vector3(x - float(k.th) * 0.5 - 0.05 - L * 0.5, float(cut.y), 0))
		out.append({"k": "boom", "xf": at, "size": Vector3(L, 0.13, 0.13), "name": Lang.t("Косой рей") if bare else Lang.t("Гик бизани") if k.last else Lang.t("Гик"), "sort": Lang.t("Реи и паруса"), "need": {"log": maxi(1, ceili(L / 4.2)), "rope": 1}, "done": p != null, "fn": func() -> void:
			rig.put("boom", at, Vector3(L, 0.13, 0.13), {"mast": rid, "rid": Rig.fresh(), "up": 0.0, "off": snappedf(float(k.th) * 0.5, 0.01)})})
		var name := Lang.t("Латинский парус") if k.kind == "lateen" else Lang.t("Люгерный парус") if k.kind == "lug" else Lang.t("Бизань с гафелем") if k.last else Lang.t("Гафельный парус")
		out.append({"k": "gaff", "name": name, "sort": Lang.t("Паруса"), "need": {"sailcloth": int(cut.sail.n), "log": 1, "rope": 1}, "done": p != null and p.data.has("sail"), "no": "" if p else Lang.t("сначала косой рей") if bare else Lang.t("сначала гик"), "fn": func() -> void:
			p.data.sail = (cut.sail as Dictionary).duplicate()
			rig.dirty = true})
	# Бегучий такелаж к тому, что уже висит.
	for r: Dictionary in running(q):
		out.append({"k": "run", "name": r.name, "sort": Lang.t("Бегучий такелаж"), "need": {"rope": int(r.cost)}, "done": false, "fn": func() -> void: _line(rig, r.a, r.b, int(r.cost), {})})
	# Марс и вымпел.
	var nest := false
	var flag := false
	for o in s.other:
		if o.data.form in ["nest", "flag"] and absf((s.xf.affine_inverse() * (o.xf if s.host == null else s.host.global_transform * o.xf).origin).x - x) < 0.9:
			nest = nest or o.data.form == "nest"
			flag = flag or o.data.form == "flag"
	if float(k.top) - float(k.deck) > 5.0:
		var y := float(k.deck) + float(t[0][0]) + 0.62 if t.size() > 1 else float(k.top) - 1.2
		out.append({"k": "nest", "name": Lang.t("Марс - площадка на мачте"), "sort": Lang.t("Прочее"), "need": {"plank": 6, "rope": 2}, "done": nest, "fn": func() -> void: _fix(q, "nest", s.xf * Transform3D(Basis.IDENTITY, Vector3(x, y, 0)), Vector3(2.1, 1.0, 2.1), {"form": "nest", "keel": s.rid, "r": float(k.th) * 0.5})})
	out.append({"k": "flag", "name": Lang.t("Вымпел на верх мачты"), "sort": Lang.t("Прочее"), "need": {"cloth": 1, "stick": 1}, "done": flag, "fn": func() -> void: _fix(q, "plank", s.xf * Transform3D(Basis.IDENTITY, Vector3(x, float(k.top) + 0.35, 0)), Vector3(1.6, 0.7, 0.05), {"form": "flag", "keel": s.rid, "long": true, "n": 1, "paint": "b9502f"})})
	if k.last:
		var st := s.stations[0]
		var y := minf(float(st.top[0]), float(st.top[1])) + Shaped.KEEL.x * 0.5
		var had := s.other.any(func(o: Build.Piece) -> bool: return o.data.form == "flag" and not o.data.get("long", false))
		out.append({"k": "flag", "name": Lang.t("Флаг на корме"), "sort": Lang.t("Прочее"), "need": {"cloth": 3, "stick": 2}, "done": had, "fn": func() -> void: _fix(q, "plank", s.xf * Transform3D(Basis.IDENTITY, Vector3(float(st.x) + Shaped.fore(st, y) - 0.05, y + 1.2, 0)), Vector3(2.2, 2.4, 0.05), {"form": "flag", "keel": s.rid, "n": 1, "paint": "7a8045"})})
	return out


## Высота гика: над палубой с запасом на рост и выше борта и перил юта, над которыми он ходит.
static func boom_y(s: Yard.Ship, x: float, deck: float, room := INF) -> float:
	var y := deck + 1.75
	for st in s.stations:
		if st.has("p") and float(st.x) < x and float(st.x) > x - room - 0.3:
			y = maxf(y, minf(float(st.top[0]), float(st.top[1])) + Shaped.KEEL.x * 0.5 + 1.2)
	return y


static func _fix(q: Build.Piece, item: String, xf: Transform3D, size: Vector3, data: Dictionary) -> void:
	if q.v:
		q.v.attach(item, xf, size, data)
	else:
		G.build.add(item, xf, size, data, true)


## Насколько палуба у этой мачты выше её нижнего конца.
static func _above(k: Dictionary, p: Build.Piece) -> float:
	var o := (k.sx as Transform3D).affine_inverse() * p.xf.origin
	return maxf(0.0, float(k.deck) - (o.y - p.size.x * 0.5))


## Рея этого яруса. Свою узнают по номеру: палубу под мачтой подняли уже после неё, и высота ярусов стала другой.
static func _spar(rig: Rig, sx: Transform3D, rid: int, y: float, free: float, tier := -1) -> Build.Piece:
	for p in rig.spars:
		if tier >= 0 and p.fix == "yard" and int(p.data.get("mast", -1)) == rid and int(p.data.get("tier", -1)) == tier:
			return p
	for p in rig.spars:
		if p.fix == "yard" and int(p.data.get("mast", -1)) == rid and absf((sx.affine_inverse() * p.xf.origin).y + float(p.data.get("rise", 0.0)) - y) < maxf(0.5, free * 0.09):
			return p
	return null


static func _stay(rig: Rig, a: int, b: int, i: int) -> Build.Piece:
	var n := 0
	for l in rig.lines:
		var k := [int(l.data.a[0]), int(l.data.b[0])]
		if a in k and b in k:
			if int(l.data.get("stay", n)) == i:
				return l
			n += 1
	return null


static func _line(rig: Rig, a: Dictionary, c: Dictionary, cost: int, more: Dictionary) -> void:
	var pa := _xf(a.p) * (a.e as Vector3)
	var pb := _xf(c.p) * (c.e as Vector3)
	var d := {"a": [Rig.rid_of(a.p), a.e.x, a.e.y, a.e.z], "b": [Rig.rid_of(c.p), c.e.x, c.e.y, c.e.z], "ropes": cost}
	d.merge(more)
	rig.put("line", Transform3D(Basis.IDENTITY, (pa + pb) * 0.5), Vector3(pa.distance_to(pb), 0.04, 0.04), d)


## Сделать пункт: материал берётся по mat (по умолчанию из кучи у мачты и рюкзака). Пустая строка - готово.
static func make(e: Dictionary, have := Callable(), spend := Callable()) -> String:
	if e.done:
		return Lang.t("Уже есть")
	if str(e.get("no", "")) != "":
		return str(e.no)
	var b := G.player.bag
	for id: String in e.need:
		var n := int(have.call(id)) if have.is_valid() else b.have(id)
		if n < int(e.need[id]):
			return Lang.t("не хватает: %s, нужно %d") % [Lang.low(Items.title(id)), int(e.need[id])]
	for id: String in e.need:
		if spend.is_valid():
			spend.call(id, int(e.need[id]))
		else:
			b.spend(id, int(e.need[id]))
	(e.fn as Callable).call()
	Yard.touch()
	return ""


## Следующее по порядку, что ещё не сделано и чему ничто не мешает.
static func next(q: Build.Piece) -> Dictionary:
	for e: Dictionary in all(q):
		if not e.done and str(e.get("no", "")) == "":
			return e
	return {}


## Фалы, брасы и шкоты, которых не хватает реям и гику этой мачты: {name, cost, a, b}.
static func running(q: Build.Piece) -> Array:
	var out := []
	var k := look(q)
	if k.is_empty():
		return out
	var rig: Rig = k.rig
	var s: Yard.Ship = k.s
	var sx: Transform3D = k.sx
	var x := float(k.x)
	var rid := Rig.rid_of(k.mast)
	var rail := _rail(s, x, 0.6)
	var far := _rail(s, x, 2.2)
	for p in rig.spars:
		if int(p.data.get("mast", -1)) != rid:
			continue
		var tier := [Lang.t("нижней реи"), Lang.t("второй реи"), Lang.t("третьей реи"), Lang.t("четвёртой реи")][clampi(int(p.data.get("tier", 0)), 0, 3)] as String if p.fix == "yard" else Lang.t("гика")
		if not rig.has_role(p, "halyard"):
			var deck := _deck(s, sx, x - 0.5)
			if not deck.is_empty():
				out.append(_make(Lang.t("Фал ") + tier, {"p": p, "e": Vector3(0 if p.fix == "yard" else -p.size.x * 0.5 + 0.1, 0, 0)}, deck))
		if p.fix == "boom":
			if not rig.has_role(p, "sheet"):
				var deck := _deck(s, sx, x - p.size.x * 0.8)
				if not deck.is_empty():
					out.append(_make(Lang.t("Шкот гика"), {"p": p, "e": Vector3(p.size.x * 0.44, 0, 0)}, deck))
			continue
		for e: float in [-1.0, 1.0]:
			var have := false
			for l in rig.lines:
				if l.data.role == "brace" and rig.spar_of(l) == p:
					var g: Array = l.data.a if int(l.data.a[0]) == int(p.data.rid) else l.data.b
					have = have or signf(float(g[1])) == e
			if have:
				continue
			var tip := {"p": p, "e": Vector3(p.size.x * 0.47 * e, 0, 0)}
			var z := signf((sx.affine_inverse() * (p.xf * (tip.e as Vector3))).z)
			var r: Build.Piece = far if far else rail
			if r == null:
				continue
			var g := 1 if z > 0.0 else 0
			out.append(_make(Lang.t("Брас %s, %s") % [tier, Lang.t("правый") if z > 0.0 else Lang.t("левый")], tip, {"p": r, "e": Vector3(0, float(r.data.top[g]) - r.size.y * 0.5 - 0.03, Shaped.breadth(r.data, float(r.data.top[g])) * z)}))
	return out


static func _xf(p: Build.Piece) -> Transform3D:
	return Rig.now(p) if Rig.soft(p) else p.xf


static func _len(a: Dictionary, b: Dictionary) -> float:
	return (_xf(a.p) * (a.e as Vector3)).distance_to(_xf(b.p) * (b.e as Vector3))


static func _make(name: String, a: Dictionary, b: Dictionary) -> Dictionary:
	return {"name": name, "cost": ceili(_len(a, b) / 5.0), "a": a, "b": b}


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
