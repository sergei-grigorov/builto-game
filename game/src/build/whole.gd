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
		hull.append_array(l)
	var gear := []
	var deck := func(x: float) -> float: return d.deck(x)
	var masts: Array = s.masts.filter(func(p: Build.Piece) -> bool: return p.item == "mast" and p.data.get("step", "") != "bow")
	if not full.on.has("masts") or s.decks.is_empty():
		masts = []
	for p: Build.Piece in masts:
		Shipwright._dress(gear, s, p, deck)
		var top := p.xf.origin.y + p.size.x * 0.5
		var dk: float = d.deck(p.xf.origin.x)
		gear.append(Shipwright._piece("plank", Transform3D(Basis.IDENTITY, Vector3(p.xf.origin.x, top + 0.45, 0)), Vector3(2.2, 0.8, 0.05), {"form": "flag", "keel": s.rid, "long": true, "n": 1, "paint": "b9502f"}))
		if full.on.has("shrouds"):
			for e: float in [-1.0, 1.0]:
				var net := Yard.weave(p, e, s)
				if not net.has("bad"):
					net.data.mast = p.data.rid
					net.data.n = net.cost
					gear.append(Shipwright._piece("rope", net.xf, net.size, net.data))
		var tier := Rigging.tiers(top - dk)
		if full.on.has("nest") and tier.size() > 1 and float(q.l) > 16.0:
			gear.append(Shipwright._piece("nest", Transform3D(Basis.IDENTITY, Vector3(p.xf.origin.x, dk + float(tier[0][0]) + 0.62, 0)), Vector3(2.1, 1.0, 2.1), {"form": "nest", "keel": s.rid, "r": p.size.y * 0.5}))
	if not masts.is_empty():
		if q.boom:
			Shipwright._booms(gear, s, deck, masts.size() > 1 and float(q.l) > 12.0)
		_jibs(gear, s, masts, d, q)
		if float(q.l) > 12.0 and not s.stations.is_empty():
			var st := s.stations[0]
			var edge := minf(float(st.top[0]), float(st.top[1])) + Shaped.KEEL.x * 0.5
			gear.append(Shipwright._piece("plank", Transform3D(Basis.IDENTITY, Vector3(float(st.x) + Shaped.fore(st, edge) - 0.05, edge + 1.2, 0)), Vector3(2.2, 2.4, 0.05), {"form": "flag", "keel": s.rid, "n": 1, "paint": "7a8045"}))
	if not q.square:
		gear = gear.filter(func(p: Build.Piece) -> bool: return p.item != "yard")
	return {"d": d, "hull": hull, "gear": gear, "masts": masts, "on": full.on}


## Штаги с кливерами и стакселями.
static func _jibs(gear: Array, s: Yard.Ship, masts: Array, d: Draft, q: Dictionary) -> void:
	var list := masts.duplicate()
	list.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return a.xf.origin.x > b.xf.origin.x)
	for i in list.size() - 1:
		var a: Build.Piece = list[i + 1]
		var b: Build.Piece = list[i]
		var dk := d.deck(b.xf.origin.x) - (b.xf.origin.y - b.size.x * 0.5)
		if str(b.data.get("rig", "")) == "" and str(a.data.get("rig", "")) == "":
			Shipwright._stay(gear, a, Vector3(a.size.x * 0.5 - 0.35, 0, 0), b, Vector3(-b.size.x * 0.5 + dk + 1.6, b.size.y * 0.5, 0), 0, q.jibs)
	for p in s.masts:
		if p.data.get("step", "") == "bow":
			var m0: Build.Piece = list[0]
			for i in clampi(int((m0.xf.origin.y + m0.size.x * 0.5 - d.deck(m0.xf.origin.x)) / 4.0), 1, 3):
				Shipwright._stay(gear, m0, Vector3(m0.size.x * (0.5 - 0.17 * i) - 0.35, 0, 0), p, Vector3(p.size.x * (0.46 - 0.21 * i), p.size.y * 0.5, 0), i, q.jibs)


## Все детали готового судна в осях киля, уже крашеные. Можно в рабочем потоке.
static func list(q: Dictionary) -> Array:
	var w := parts(q)
	var d: Draft = w.d
	d.o.on.paint = true
	var c := d.crowns()
	for p: Build.Piece in w.hull:
		p.data.merge(d.coat(p, c[0], c[1]), true)
	return (w.hull as Array) + (w.gear as Array)


## Готовое судно на воде: at - место киля, как у Shipwright.spawn. Вид каталога: Whole.spawn(Kinds.order(вид), место).
static func spawn(q: Dictionary, at: Transform3D) -> Vehicle:
	var v := Vehicle.new()
	v.transform = at
	for p in v.assemble(list(q), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)):
		v._shape(p)
	G.game.vehicles.add_child(v)
	v.reset_physics_interpolation()
	return v
