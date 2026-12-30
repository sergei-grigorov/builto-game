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


## Вид парусов мачты: пусто - прямые, а у последней ещё и бизань. topgaff - гафельный, над ним прямой марсель.
static var KINDS: Dictionary = Lang.deep({"": "Прямые", "gaff": "Гафельный", "topgaff": "Гафель и марсель", "cross": "Бизань и крюйсель", "mizzen": "Латинский и крюйсель", "snow": "Прямые и трисель", "leg": "Бермудский", "cog": "Один большой", "lateen": "Латинский", "lug": "Люгерный", "sprit": "Шпринтовый"})
const SQUARE: Array[String] = ["", "cross", "mizzen", "snow", "cog", "topgaff"]  # у этих мачт есть реи


## Вооружение всего судна одним словом: вид каждой мачты от носа к корме.
const SHIP: Dictionary = {"sprit": ["sprit"], "lug": ["lug"], "sloop": ["gaff"], "bermuda": ["leg"], "cutter": ["topgaff"], "ketch": ["", "gaff"], "schooner": ["gaff", "gaff"], "tops_schooner": ["topgaff", "gaff"], "brigantine": ["", "gaff"], "snow": ["", "snow"], "brig": ["", ""],
	"ship": ["", "", "cross"], "ship_old": ["", "", "mizzen"], "galleon": ["", "", "mizzen"], "carrack": ["cog", "", "lateen"], "caravel": ["lateen", "lateen", "lateen"], "xebec": ["lateen", "lateen", "lateen"], "galley": ["lateen", "lateen"], "lugger": ["lug", "lug", "lug"]}


## Вид i-й мачты: свой, если записан, иначе по вооружению судна.
static func kind_of(q: Array, rig: String, i: int) -> String:
	if q.size() > 3:
		return str(q[3])
	var list: Array = SHIP.get(rig, [])
	return str(list[mini(i, list.size() - 1)]) if not list.is_empty() else ""


## С какого яруса на мачте прямые паруса. 9 - их нет.
static func from_tier(kind: String) -> int:
	return {"": 0, "cog": 0, "cross": 0, "snow": 0, "topgaff": 1, "mizzen": 1}.get(kind, 9)


static func has_boom(kind: String, last: bool) -> bool:
	return kind != "cog" and (kind != "" or last)


## Ярусы рей этой мачты. У старинной - один большой парус во всю высоту.
static func rows(kind: String, free: float) -> Array:
	return [[free - 1.1, minf(free - 2.9, 14.0), 1.12]] if kind == "cog" else tiers(free)


## Реи мачты: [{tier, y - высота над палубой с поднятым парусом, h - полотно, l - длина, lift - насколько рею спускают вместе с парусом,
## out - вынос вперёд от оси мачты, bare - голая: на ней растянут парус, что выше}]. wide - полуширина судна.
static func yards(mast: Build.Piece, kind: String, free: float, wide: float) -> Array:
	var out := []
	var old := Spars.parts(mast).is_empty()
	var t := rows(kind, free) if old and kind != "mizzen" else Spars.tiers(mast, kind, free)
	var full := clampf(wide * 2.9, 2.4, 24.0) if old else clampf(minf(free * 0.68, wide * 3.8), 2.4, 32.0)
	for i in range(from_tier(kind), t.size()):
		var bare := kind == "cross" and i == 0 and t.size() > 1
		out.append({"tier": i, "y": float(t[i][0]), "h": snappedf(float(t[i][1]), 0.01), "l": snappedf(full * float(t[i][2]), 0.1), "lift": 0.0 if old or i == 0 else snappedf(float(t[i][1]) * 0.72, 0.01), "out": Spars.ahead(mast, i), "bare": bare})
	if kind == "topgaff" and not old:
		# Под марселем гафельной мачты - голый нижний рей: он только растягивает парус.
		out.push_front({"tier": 0, "y": float(t[0][0]), "h": 0.0, "l": snappedf(full, 0.1), "lift": 0.0, "out": Spars.ahead(mast, 0), "bare": true})
	return out


static func yard_data(mast: Build.Piece, e: Dictionary, up: float) -> Dictionary:
	var d := {"mast": Rig.rid_of(mast), "rid": Rig.fresh(), "up": up, "lift": e.lift, "tier": e.tier}
	if e.bare:
		d.bare = true
	if not Spars.parts(mast).is_empty():
		d.room = e.h
	return d


static func thick(l: float) -> float:
	return 0.12 + l * 0.008


## Старинное вооружение: спереди прямые паруса, на корме латинский, кливеров и стакселей ещё нет, под бушпритом - блинд.
static func early(masts: Array) -> bool:
	var list := masts.filter(func(p: Build.Piece) -> bool: return p.item == "mast" and p.data.get("step", "") != "bow")
	list.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return float(a.data.get("x", 0.0)) > float(b.data.get("x", 0.0)))
	return list.size() > 1 and str(list[0].data.get("rig", "")) in ["", "cog"] and str(list[-1].data.get("rig", "")) in ["lateen", "mizzen"]


## Штаги от мачты вперёд: [{a, b - места на деталях, i, sail - ходит ли по нему парус, fw - какую долю пролёта занимает его низ}].
## fore - мачта впереди или бушприт, above - палуба у неё над её шпором, free - мачты над палубой.
static func stays(mast: Build.Piece, fore: Build.Piece, above: float, free: float, old_sort: bool) -> Array:
	var out := []
	var bow: bool = fore.data.get("step", "") == "bow"
	var half := mast.size.x * 0.5
	var h := Spars.heads(mast)
	var top := fore.size.y * 0.5
	var ka := str(mast.data.get("rig", ""))
	var kb := str(fore.data.get("rig", ""))
	if h.is_empty():
		var n := clampi(int(free / 4.0), 1, 3) if bow else 1 if free < 9.0 else 2
		if ka in ["lateen", "lug", "sprit"] or not bow and kb in ["lateen", "lug"]:
			return []
		for i in n:
			var b := Vector3(fore.size.x * (0.46 - 0.21 * i), top, 0) if bow else Vector3(-fore.size.x * 0.5 + above + 1.6 + i * free * 0.26, top, 0)
			out.append({"i": i, "a": Vector3(half - 0.35 - i * mast.size.x * (0.17 if bow else 0.30), 0, 0), "b": b, "sail": not old_sort, "fw": 0.92 if bow else 0.72})
		return out
	if bow:
		var q := Spars.parts(fore)
		var foot := [0.47, 0.30, float(q[0]) - 0.53] if not q.is_empty() else [0.46, 0.30, 0.16]
		for i in h.size():
			var k := i + 3 - h.size()
			out.append({"i": i, "a": Vector3(float(h[i]) - half, 0, 0), "b": Vector3(fore.size.x * float(foot[k]), top * (2.1 if k < 2 and not q.is_empty() else 1.0), 0), "sail": not old_sort and (k < 2 or h.size() < 3), "fw": 0.66})
		return out
	var f := Spars.parts(fore)
	var on: bool = kb in ["", "snow", "cog"] and ka in ["", "cross", "snow"] and not old_sort
	h.reverse()
	for i in h.size():
		var y: float = maxf(above, mast.size.x - free) + 1.6  # не ниже палубы у своей мачты: стаксель не лежит на ступени юта
		if i > 0:
			y = float(f[1]) - 0.5 if i == 1 and not f.is_empty() else float(f[3]) if not f.is_empty() and float(f[3]) > 0.0 else -1.0
			if y < 0.0:
				continue
		elif not kb in ["", "snow", "cog"]:
			continue  # над передней мачтой ходит гафель: нижний штаг мешал бы ему
		out.append({"i": i, "a": Vector3(float(h[i]) - half, 0, 0), "b": Vector3(y - fore.size.x * 0.5, top, 0), "sail": on and i < 2, "fw": 0.66})
	return out


## Фордуны: тросы от стеньги и брам-стеньги к бортам позади вант. [{h - место на мачте, rib}].
static func backs(mast: Build.Piece, ribs: Array, x: float, spread_: float) -> Array:
	var aft := ribs.filter(func(p: Build.Piece) -> bool: return float(p.data.x) < x - spread_ - 0.25)
	aft.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return float(a.data.x) > float(b.data.x))
	if lone(mast) and not ribs.is_empty():
		# Съёмную мачту шлюпки держит пара простых тросов к бортам, лезть по ним незачем.
		var near := ribs.duplicate()
		near.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return absf(float(a.data.x) - x + 0.45) < absf(float(b.data.x) - x + 0.45))
		return [{"h": mast.size.x - 0.30, "rib": near[0]}]
	if aft.is_empty() or mast.size.x <= 9.0:
		return []
	var h := Spars.heads(mast)
	if h.is_empty():
		return [{"h": mast.size.x - 0.5, "rib": aft[0]}, {"h": mast.size.x - 0.5, "rib": aft[mini(1, aft.size() - 1)]}]
	var out := []
	for i in h.size() - 1:
		out.append({"h": float(h[h.size() - 2 - i]), "rib": aft[mini(i, aft.size() - 1)]})
	return out


## Мачта шлюпки: без вант с выбленками.
static func lone(mast: Build.Piece) -> bool:
	return str(mast.data.get("rig", "")) in ["sprit", "lug"] and mast.size.x < 7.5


## Насколько назад от мачты расходятся ванты.
static func spread(mast: Build.Piece, free: float) -> float:
	return clampf((free if Spars.parts(mast).is_empty() else float(Spars.parts(mast)[1]) - float(Spars.parts(mast)[0])) * 0.24, 0.9, 5.0)


## Высота площадки на мачте над палубой: марс лежит у топа нижней мачты.
static func nest_at(mast: Build.Piece, kind: String, free: float) -> float:
	var q := Spars.parts(mast)
	if not q.is_empty():
		return float(q[1]) - float(q[0]) + 0.46
	if kind == "cog":
		return free - 0.5
	var t := tiers(free)
	return float(t[0][0]) + 0.62 if t.size() > 1 else free - 1.2


## Косой парус мачты: {l - гик, y - его высота, sail - что записать парусу}.
static func aftsail(s: Yard.Ship, kind: String, x: float, room: float, deck: float, top: float, mast: Build.Piece = null) -> Dictionary:
	var by := boom_y(s, x, deck, room)
	var bare: bool = kind in ["lateen", "lug", "mizzen", "sprit"]
	if bare and s.len() < 9.5:
		# На шлюпке сидят, а не стоят: парус спущен ниже, чуть выше борта.
		by = deck + 0.9
		for st in s.stations:
			if st.has("p") and float(st.x) < x and float(st.x) > x - room - 0.3:
				by = maxf(by, minf(float(st.top[0]), float(st.top[1])) + Shaped.KEEL.x * 0.5 + 0.35)
	var l := snappedf(clampf(room * (0.94 if bare else 1.0), 1.6, 9.0 if kind == "" else 16.0), 0.1)
	var h := top - by - 0.4
	var q := Spars.parts(mast)
	if kind == "mizzen":
		h = (float(Spars.mizzen(top - deck)[0]) + deck - by) * 1.22
		l = minf(l, h * 0.95)
	elif not q.is_empty():
		# Пятка гафеля ходит по нижней мачте и останавливается под марсом.
		h = minf((float(q[1]) - float(q[0]) + deck - by - 0.55) / 0.72, h * 0.94)
	elif kind == "":
		h *= 0.60 if tiers(top - deck).size() > 1 else 0.8
	else:
		h *= float({"gaff": 0.90, "topgaff": 0.62, "lateen": 1.14, "lug": 0.96, "leg": 0.95, "sprit": 0.98}.get(kind, 0.62))
	h = maxf(1.2, h)
	if kind in ["", "cross", "snow", "gaff", "topgaff"] and mast != null:
		l = minf(l, h * 1.35)
	elif kind in ["lug", "sprit"]:
		l = minf(l, h * 1.25)
	l = snappedf(l, 0.1)
	var sail := {"h": snappedf(h, 0.01), "n": maxi(2, ceili(l * h * (0.55 if kind == "leg" else 0.8) * SAIL_K))}
	if kind != "leg":
		sail.gaff = true
	if bare or kind == "snow":
		sail.cut = {"mizzen": "lateen", "snow": "loose"}.get(kind, kind)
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
	var free := float(k.top) - float(k.deck)
	for lvl in 0 if lone(mast) else 2 if not Spars.parts(mast).is_empty() and k.kind in SQUARE else 1:
		for side: float in [1.0, -1.0]:
			var w := Yard.weave(q, side, null, lvl)
			var name := (Lang.t("Стень-ванты, %s борт") if lvl == 1 else Lang.t("Ванты, %s борт")) % (Lang.t("правый") if side > 0.0 else Lang.t("левый"))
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
	if not Spars.parts(mast).is_empty() or lone(mast):
		for e: Dictionary in backs(mast, s.ribs, x, spread(mast, free)):
			for side: float in [1.0, -1.0]:
				var r: Build.Piece = e.rib
				var a := {"p": mast, "e": Vector3(float(e.h) - mast.size.x * 0.5, 0, 0)}
				var b := {"p": r, "e": Vector3(0, r.size.y * 0.5 - 0.02, float(r.data.w) * side)}
				var had := rig.lines.any(func(l: Build.Piece) -> bool: return l.data.get("role", "") == "shroud" and _ties(l, rid, int(r.data.get("rid", -1)), side))
				var cost := ceili(_len(a, b) / 5.0)
				out.append({"k": "back", "name": Lang.t("Фордун, %s борт") % (Lang.t("правый") if side > 0.0 else Lang.t("левый")), "sort": Lang.t("Стоячий такелаж"), "need": {"rope": cost}, "done": had, "fn": func() -> void:
					b.p.data.rid = Rig.rid_of(b.p)
					_line(rig, a, b, cost, {})})
	# Штаги вперёд: к следующей мачте или к бушприту, на них паруса.
	var old := early(s.masts)
	if k.fore:
		var fore: Build.Piece = k.fore
		var bow: bool = fore.data.get("step", "") == "bow"
		for e: Dictionary in stays(mast, fore, _above(k, fore), free, old):
			var i: int = e.i
			var a := {"p": mast, "e": e.a}
			var b := {"p": fore, "e": e.b}
			var have := _stay(rig, rid, Rig.rid_of(fore), i)
			var cost := ceili(_len(a, b) / 5.0)
			var nm := [Lang.t("Штаг"), Lang.t("Второй штаг"), Lang.t("Третий штаг")][i] as String
			out.append({"k": "stay", "name": nm + (Lang.t(" к бушприту") if bow else Lang.t(" к передней мачте")), "sort": Lang.t("Стоячий такелаж"), "need": {"rope": cost}, "done": have != null, "fn": func() -> void: _line(rig, a, b, cost, {"stay": i, "fw": e.fw})})
			if not e.sail:
				continue
			var area := _len(a, b) * _len(a, b) * 0.17
			out.append({"k": "jib", "name": [Lang.t("Кливер"), Lang.t("Второй кливер"), Lang.t("Летучий кливер")][i] if bow else [Lang.t("Стаксель"), Lang.t("Второй стаксель"), Lang.t("Третий стаксель")][i], "sort": Lang.t("Паруса"), "need": {"sailcloth": maxi(2, ceili(area * SAIL_K)), "rope": 1}, "done": have != null and have.data.has("sail"), "no": "" if have else Lang.t("сначала %s") % nm.to_lower(), "fn": func() -> void:
				have.data.sail = {"n": maxi(2, ceili(area * SAIL_K))}
				have.data.up = 0.0
				rig.dirty = true})
		if bow and old:
			# Блинд: прямой парус на рее под бушпритом.
			var e := blind(fore)
			var p: Build.Piece = null
			for o in rig.spars:
				if o.fix == "yard" and int(o.data.get("mast", -1)) == Rig.rid_of(fore):
					p = o
			out.append({"k": "yard", "xf": e.xf, "size": e.size, "name": Lang.t("Рея под бушпритом"), "sort": Lang.t("Реи и паруса"), "need": {"log": maxi(1, ceili(e.size.x / 4.2)), "rope": 1}, "done": p != null, "fn": func() -> void:
				rig.put("yard", e.xf, e.size, {"mast": Rig.rid_of(fore), "rid": Rig.fresh(), "up": 0.0, "lift": 0.0, "tier": 0, "blind": true})})
			out.append({"k": "sail", "name": Lang.t("Блинд под бушпритом"), "sort": Lang.t("Реи и паруса"), "need": {"sailcloth": maxi(1, ceili(e.size.x * float(e.h) * SAIL_K)), "rope": 1}, "done": p != null and p.data.has("sail"), "no": "" if p else Lang.t("сначала рея"), "fn": func() -> void:
				p.data.sail = {"h": e.h, "n": maxi(1, ceili(e.size.x * float(e.h) * SAIL_K))}
				rig.dirty = true})
	# Реи и прямые паруса ярусами.
	for e: Dictionary in yards(mast, k.kind, free, float(k.wide)):
		var i: int = e.tier
		var y := float(k.deck) + float(e.y)
		var p := _spar(rig, sx, rid, y, free, i)
		var L := float(e.l)
		var row := [Lang.t("нижняя"), Lang.t("вторая"), Lang.t("третья"), Lang.t("четвёртая")][i] as String
		var at := sx * Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), Vector3(x + float(e.out), y - float(e.lift), 0))
		var fat := Vector3(L, thick(L), thick(L))
		out.append({"k": "yard", "xf": at, "size": fat, "name": Lang.t("Рея, %s") % row, "sort": Lang.t("Реи и паруса"), "need": {"log": maxi(1, ceili(L / 4.2)), "rope": 1}, "done": p != null, "fn": func() -> void:
			rig.put("yard", at, fat, yard_data(mast, e, 0.0))})
		if e.bare:
			continue
		var h := float(e.h)
		out.append({"k": "sail", "name": Lang.t("Парус, %s рея") % row, "sort": Lang.t("Реи и паруса"), "need": {"sailcloth": maxi(1, ceili(L * h * SAIL_K)), "rope": 1}, "done": p != null and p.data.has("sail"), "no": "" if p else Lang.t("сначала рея"), "fn": func() -> void:
			p.data.sail = {"h": snappedf(h, 0.01), "n": maxi(1, ceili(L * h * SAIL_K))}
			rig.dirty = true})
	# Бизань: гик и гафель позади последней мачты.
	if has_boom(k.kind, k.last):
		var cut := aftsail(s, k.kind, x, float(k.room), float(k.deck), float(k.top), mast)
		var L := float(cut.l)
		var bare: bool = k.kind in ["lateen", "lug", "mizzen", "sprit"]
		var p: Build.Piece = null
		for o in rig.spars:
			if o.fix == "boom" and int(o.data.get("mast", -1)) == rid:
				p = o
		var at := sx * Transform3D(Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD), Vector3(x - float(k.th) * 0.5 - (0.05 if k.kind != "snow" else Spars.SNOW + 0.05) - L * 0.5, float(cut.y), 0))
		out.append({"k": "boom", "xf": at, "size": Vector3(L, 0.13, 0.13), "name": Lang.t("Косой рей") if bare else Lang.t("Гик бизани") if k.last else Lang.t("Гик"), "sort": Lang.t("Реи и паруса"), "need": {"log": maxi(1, ceili(L / 4.2)), "rope": 1}, "done": p != null, "fn": func() -> void:
			rig.put("boom", at, Vector3(L, 0.13, 0.13), {"mast": rid, "rid": Rig.fresh(), "up": 0.0, "off": snappedf(float(k.th) * 0.5, 0.01)})})
		var name := Lang.t("Латинский парус") if k.kind in ["lateen", "mizzen"] else Lang.t("Шпринтовый парус") if k.kind == "sprit" else Lang.t("Бермудский парус") if k.kind == "leg" else Lang.t("Люгерный парус") if k.kind == "lug" else Lang.t("Бизань с гафелем") if k.last else Lang.t("Гафельный парус")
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
		if o.data.form in ["nest", "flag"] and absf((s.xf.affine_inverse() * (o.xf if s.host == null else s.host.global_transform * o.xf).origin).x - x - (Spars.truck(mast) if o.data.form == "flag" else 0.0)) < 0.9:
			nest = nest or o.data.form == "nest"
			flag = flag or o.data.form == "flag"
	if float(k.top) - float(k.deck) > 5.0 and Spars.nest(mast):
		var y := float(k.deck) + nest_at(mast, k.kind, free)
		out.append({"k": "nest", "name": Lang.t("Марс - площадка на мачте"), "sort": Lang.t("Прочее"), "need": {"plank": 6, "rope": 2}, "done": nest, "fn": func() -> void: _fix(q, "nest", s.xf * Transform3D(Basis.IDENTITY, Vector3(x, y, 0)), Vector3(2.1, 1.0, 2.1), {"form": "nest", "keel": s.rid, "r": float(k.th) * 0.5})})
	out.append({"k": "flag", "name": Lang.t("Вымпел на верх мачты"), "sort": Lang.t("Прочее"), "need": {"cloth": 1, "stick": 1}, "done": flag, "fn": func() -> void: _fix(q, "plank", s.xf * Transform3D(Basis.IDENTITY, Vector3(x + Spars.truck(mast), float(k.top) + 0.35, 0)), Vector3(1.6, 0.7, 0.05), {"form": "flag", "keel": s.rid, "long": true, "n": 1, "paint": "b9502f"})})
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
	# На юте и у штурвала под гиком стоят в рост: по одной кромке борта он ходил там на уровне шеи.
	for p in s.decks:
		if float(p.data.at[0]) < x and float(p.data.at[1]) > x - room - 0.3:
			y = maxf(y, float(p.data.y) + Shaped.KEEL.x * 0.5 + 1.95)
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


## Ведёт ли канат от этой мачты к этому шпангоуту с этого борта.
static func _ties(l: Build.Piece, mast: int, rib: int, side: float) -> bool:
	var a: Array = l.data.a
	var b: Array = l.data.b
	return int(a[0]) == mast and int(b[0]) == rib and signf(float(b[3])) == side or int(b[0]) == mast and int(a[0]) == rib and signf(float(a[3])) == side


## Блинда-рей: под бушпритом, поперёк судна. {xf, size, h}.
static func blind(bow: Build.Piece) -> Dictionary:
	var l := clampf(bow.size.x * 0.75, 2.2, 11.0)
	var z := bow.xf.basis.z.normalized()
	return {"xf": Transform3D(Basis(z, Vector3.UP, z.cross(Vector3.UP)), bow.xf * Vector3(bow.size.x * 0.26, 0, 0) - Vector3(0, bow.size.y * 0.5 + 0.16, 0)), "size": Vector3(l, thick(l), thick(l)), "h": snappedf(minf(2.4, l * 0.40), 0.01)}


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
				var deck := _deck(s, sx, sheet_x(s, x, p.size.x, _wheel(q, s, sx)))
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


## Где на палубе крепят шкот гика длиной l у мачты x: под его ноком, но не там, где стоят за штурвалом wheel. Нок позади штурвала - крепят
## за спиной рулевого, у самой кормы, а впереди - перед штурвалом: иначе канат шёл сквозь него.
static func sheet_x(s: Yard.Ship, x: float, l: float, wheel: float) -> float:
	var end := -s.len() * 0.5 + 0.35
	var tx := maxf(x - l * 0.94, end)
	if wheel != INF and tx > wheel - 1.0 and tx < wheel + 0.9:
		tx = maxf(wheel - 1.05, end) if x - l * 0.94 < wheel + 0.1 else wheel + 1.0
	return tx


## Где штурвал судна по оси киля. INF - его нет.
static func _wheel(q: Build.Piece, s: Yard.Ship, sx: Transform3D) -> float:
	var all: Array = q.v.parts if q.v else Array(G.build.structure.near(s.xf * Vector3(-s.len() * 0.4, 2.5, 0), maxf(6.0, s.len() * 0.3)))
	for e: Variant in all:
		var p: Build.Piece = e if e is Build.Piece else G.build.parts.get(int(e))
		if p and p.item == "helm":
			return (sx.affine_inverse() * p.xf.origin).x
	return INF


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
