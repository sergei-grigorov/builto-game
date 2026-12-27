class_name Whole
## Судно целиком по заказу Draft, как если бы его уже построили: корпус расчётом верфи, снасти - правилами готовых судов.
## Из этого списка деталей и картинка каталога, и готовое судно в проверках.


## {d - расчёт, hull - детали корпуса, gear - мачтовое хозяйство, masts}. Детали в осях киля.
static func parts(q: Dictionary) -> Dictionary:
	var full := q.duplicate(true)
	full.on = {}
	for st in Draft.STAGES:
		if not st in full.get("none", []) and not st in ["scaf", "slip", "inner"] and not (q.get("skip", {}) as Dictionary).has(st):
			full.on[st] = true
	for e: String in ["off", "redo", "sew", "holes", "some"]:
		full.erase(e)
	var y := Yard.Ship.new()
	y.rid = Rig.fresh()
	var data := Yard.default_data({"id": "keel", "l": float(q.l)})
	data.hull = int(q.hull)
	data.rid = y.rid
	if q.has("draw"):
		data.draw = q.draw
	if q.has("souls"):
		data.souls = q.souls
	y.keel = Shipwright._piece("keel", Transform3D.IDENTITY, Vector3(float(q.l), Shaped.KEEL.x, Shaped.KEEL.y), data)
	var d := Draft.new(y, full, [])
	d.run()
	d.cut_doors()
	var s := d.s
	var hull: Array = [s.keel]
	for l: Array in [s.ribs, s.skins, s.decks, s.trims, s.bulks, s.other, s.masts, d.more]:
		# Расчёт прикидывает и то, чего у вида нет: мачту гички, фигуру хоя. На судно идёт только заказанное.
		hull.append_array(l.filter(func(p: Build.Piece) -> bool:
			var st := d.stage_of(p)
			return st == "" or full.on.has(st)))
	var gear := []
	var deck := func(x: float) -> float: return d.deck(x)
	var masts: Array = s.masts.filter(func(p: Build.Piece) -> bool: return p.item == "mast" and p.data.get("step", "") != "bow")
	if not full.on.has("masts") or s.decks.is_empty():
		masts = []
	if not full.on.has("sprit"):
		s.masts = s.masts.filter(func(p: Build.Piece) -> bool: return p.data.get("step", "") != "bow")
	for p: Build.Piece in masts:
		Shipwright._dress(gear, s, p, deck)
		var top := p.xf.origin.y + p.size.x * 0.5
		var dk: float = d.deck(p.xf.origin.x)
		gear.append(Shipwright._piece("plank", Transform3D(Basis.IDENTITY, Vector3(p.xf.origin.x + Spars.truck(p), top + 0.45, 0)), Vector3(2.2, 0.8, 0.05), {"form": "flag", "keel": s.rid, "long": true, "n": 1, "paint": "b9502f"}))
		if full.on.has("shrouds"):
			Shipwright._nets(gear, s, p)
		if full.on.has("nest") and Spars.nest(p) and top - dk > 5.6 and float(q.l) > 16.0:
			gear.append(Shipwright._piece("nest", Transform3D(Basis.IDENTITY, Vector3(p.xf.origin.x, dk + Rigging.nest_at(p, str(p.data.get("rig", "")), top - dk), 0)), Vector3(2.1, 1.0, 2.1), {"form": "nest", "keel": s.rid, "r": p.size.y * 0.5}))
	if not masts.is_empty():
		if q.boom:
			Shipwright._booms(gear, s, deck, masts.size() > 1 and float(q.l) > 12.0)
		masts.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return a.xf.origin.x > b.xf.origin.x)
		var bow: Build.Piece = null
		for p in s.masts:
			if p.data.get("step", "") == "bow":
				bow = p
		Shipwright._stays(gear, masts, bow, deck, q.jibs)
		if float(q.l) > 12.0 and not s.stations.is_empty():
			var st := s.stations[0]
			var edge := minf(float(st.top[0]), float(st.top[1])) + Shaped.KEEL.x * 0.5
			gear.append(Shipwright._piece("plank", Transform3D(Basis.IDENTITY, Vector3(float(st.x) + Shaped.fore(st, edge) - 0.05, edge + 1.2, 0)), Vector3(2.2, 2.4, 0.05), {"form": "flag", "keel": s.rid, "n": 1, "paint": "7a8045"}))
	if not q.square:
		gear = gear.filter(func(p: Build.Piece) -> bool: return p.item != "yard")
	return {"d": d, "hull": hull, "gear": gear, "masts": masts, "on": full.on}


## Все детали готового судна в осях киля, уже крашеные. Можно в рабочем потоке.
static func list(q: Dictionary) -> Array:
	var w := parts(q)
	var d: Draft = w.d
	d.o.on.paint = true
	var c := d.belts()
	for p: Build.Piece in w.hull:
		p.data.merge(d.coat(p, c[0], c[1]), true)
	var out: Array = (w.hull as Array) + (w.gear as Array)
	var line := steering(out)
	return out if line == null else out + [line]


## Привод руля готового судна: канаты от штурвала к баллеру. null - румпель, нет штурвала или уже проведён.
static func steering(list_: Array) -> Build.Piece:
	var helm: Build.Piece = null
	var fin: Build.Piece = null
	for p: Build.Piece in list_:
		if p.item == "helm":
			helm = p
		elif p.data.get("form", "") == "rudder":
			fin = p
	if helm == null or fin == null or fin.data.get("tiller", false):
		return null
	for p: Build.Piece in [helm, fin]:
		if not p.data.has("rid"):
			p.data.rid = Rig.fresh()
	for p: Build.Piece in list_:
		if p.item == "line" and int(helm.data.rid) in [int(p.data.a[0]), int(p.data.b[0])] and int(fin.data.rid) in [int(p.data.a[0]), int(p.data.b[0])]:
			return null
	var a := helm.xf * Vector3(0, -0.42, 0)
	var b := fin.xf * Vector3(-0.05, fin.size.y * 0.55, 0)
	helm.data.wired = 1
	return Shipwright._piece("line", Transform3D(Basis.IDENTITY, (a + b) * 0.5), Vector3(a.distance_to(b), 0.04, 0.04), {"a": [helm.data.rid, 0, -0.42, 0], "b": [fin.data.rid, -0.05, fin.size.y * 0.55, 0], "ropes": 4})


## Готовое судно на воде: at - место киля, как у Shipwright.spawn. Вид каталога: Whole.spawn(Kinds.order(вид), место).
static func spawn(q: Dictionary, at: Transform3D) -> Vehicle:
	var v := Vehicle.new()
	v.transform = at
	for p in v.assemble(list(q), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)):
		v._shape(p)
	G.game.vehicles.add_child(v)
	v.reset_physics_interpolation()
	return v
