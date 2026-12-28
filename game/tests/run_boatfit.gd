extends RefCounted
## Лодки и корпус вблизи. Чертёж: слань закрывает флоры (r), вёсла лежат на банках и не торчат в борт, сиденья на кницах (o), румпель
## над планширем и старнпост от киля (h), рыбина лёгкая (g), ничто внутреннее не выходит сквозь обшивку (i),
## полотно паруса нигде не вывернуто (m), свет доски одинаков у всех подробностей (c), обрастание сидит на досках (f).
## В игре: сходня поверх планширя (p), сняли доски - судно оседает, кренится к пробоине и тонет (w),
## издали и вблизи лодка стоит одинаково и не подскакивает (j), по сходням ходят шагом и бегом (x), снимки (s).

const BOATS := ["boat", "dinghy", "longboat", "sailboat", "gig", "barge"]
const LEGGED := ["sloop", "cutter"]
const UP := Shaped.KEEL.x * 0.5
var T: Node


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.wind = 0.1
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "rohgimcfpwjx"
	still(only)
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	if only.contains("p"):
		await _plank(Y)
	if only.contains("w"):
		await _flood(Y, "dinghy")
		await _flood(Y, Traders.MARK + "sloop")
	if only.contains("j"):
		await _near(Y)
	if only.contains("x"):
		await _walk(Y)
	if only.contains("s"):
		await _shots(Y)


## Всё, что видно по чертежу, без мира.
func still(only: String) -> void:
	for k: String in BOATS + LEGGED:
		var list := Shipwright.parts(k)
		var s := _ship(list)
		if only.contains("r") and k in BOATS:
			_ribs(k, list, s)
		if only.contains("o"):
			_oars(k, list, s)
		if only.contains("h"):
			_helm(k, list, s)
		if only.contains("g") and k in BOATS:
			_grate(k, list, s)
	if only.contains("i"):
		for k: String in BOATS + LEGGED + ["ketch", "brig", "fluyt", "galleon"]:
			_inside(k, Shipwright.parts(k))
		for k: String in ["sloop", "cutter", "ketch", "schooner", "brig", "fluyt"]:
			_inside(k + " (торговый)", Traders.parts(Traders.MARK + k))
	if only.contains("m"):
		_cloth()
	if only.contains("c"):
		_light()
	if only.contains("f"):
		for k: String in ["dinghy", Traders.MARK + "sloop", Traders.MARK + "schooner"]:
			_foul(k)


func _of(list: Array, form: String) -> Array:
	return list.filter(func(p: Build.Piece) -> bool: return p.data.get("form", "") == form)


func _ship(list: Array) -> Yard.Ship:
	var s := Yard.Ship.new()
	s.keel = _of(list, "keel")[0]
	s.rid = int(s.keel.data.get("rid", 0))
	for p: Build.Piece in _of(list, "rib"):
		s.ribs.append(p)
	Yard._stations(s)
	return s


## Вершины детали в осях киля, y - от верха киля.
func _verts(s: Yard.Ship, p: Build.Piece) -> PackedVector3Array:
	return s.keel.xf.affine_inverse() * p.xf * Shaped.soup(p.item, p.size, p.data, true).v


func _wide(s: Yard.Ship, x: float, y: float) -> float:
	var i := Yard._segment(s, x)
	var a := s.stations[i]
	var b := s.stations[i + 1]
	var t := clampf((x - float(a.x)) / maxf(float(b.x) - float(a.x), 0.01), 0.0, 1.0)
	return lerpf(Shaped.breadth(a, minf(y, a.h)), Shaped.breadth(b, minf(y, b.h)), t)


func _ribs(k: String, list: Array, s: Yard.Ship) -> void:
	var sole := -INF
	for p: Build.Piece in _of(list, "deck"):
		sole = maxf(sole, float(p.data.y) + Shaped.THICK * 0.5)
	var worst := -INF
	var at := Vector3.ZERO
	for p: Build.Piece in s.ribs:
		for v in _verts(s, p):
			if absf(v.z) < _wide(s, v.x, sole) - 0.40:
				if v.y - UP - sole > worst:
					worst = v.y - UP - sole
					at = v
	T.ok(worst < 0.005, "%s: шпангоуты под сланью, выше всего %.3f м от её верха (%.2f, %.2f)" % [k, worst, at.x, at.z])


func _oars(k: String, list: Array, s: Yard.Ship) -> void:
	var inv := s.keel.xf.affine_inverse()
	var seat := []
	for p: Build.Piece in _of(list, "thwart"):
		seat.append((inv * p.xf.origin))
		if p.data.has("leg"):
			var low := INF
			var gap := INF
			for v in _verts(s, p):
				low = minf(low, v.y - (inv * p.xf.origin).y)
				gap = minf(gap, _wide(s, v.x, v.y - UP) - absf(v.z))
			T.ok(low > -float(p.data.leg) + 0.05 and gap < 0.12, "%s: сиденье %.2f держится за борт кницами (до борта %.2f), столбиков в пол нет" % [k, float(p.data.x), gap])
	var out := -INF
	var hang := 0.0
	var grate := -INF
	for p: Build.Piece in _of(list, "grate"):
		grate = maxf(grate, (inv * p.xf.origin).y + 0.05)
	var hit := 0
	var n := 0
	for p: Build.Piece in _of(list, "oars"):
		var o := Rowing.make(p)
		o._pose(0.0)
		for m: MeshInstance3D in [o._l, o._r]:
			n += 1
			var low := INF
			for v: Vector3 in inv * p.xf * m.transform * ((m.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				out = maxf(out, absf(v.z) - _wide(s, v.x, v.y - UP))
				low = minf(low, v.y)
				hit += int(v.y < grate)
			var top := -INF
			for q: Vector3 in seat:
				if absf(q.x - (inv * p.xf * m.transform.origin).x) < 2.4:
					top = maxf(top, q.y)
			hang = maxf(hang, absf(low - top))
		o.free()
	if n > 0:
		T.ok(out < 0.0 and hang < 0.22 and hit == 0, "%s: вёсел %d, до обшивки не ближе %.2f м, над банкой не выше %.2f, в решётке %d" % [k, n, -out, hang, hit])


func _helm(k: String, list: Array, s: Yard.Ship) -> void:
	var inv := s.keel.xf.affine_inverse()
	var cap := -INF
	for p: Build.Piece in _of(list, "cap"):
		for v in _verts(s, p):
			if v.x < -s.len() * 0.5 + 0.35 and absf(v.z) < 0.25:
				cap = maxf(cap, v.y)
	for p: Build.Piece in _of(list, "rudder"):
		if not p.data.get("tiller", false):
			continue
		var low := INF
		for v in _verts(s, p):
			if v.x > (inv * p.xf.origin).x + 0.12 and absf(v.z) < 0.06 and v.y > cap - 0.3:
				low = minf(low, v.y)
		# За румпель берутся, глядя на него: тело там же, где рисунок.
		var hold := INF
		var grip := Vector3(0.6, Shaped.tiller_at(p.size, p.data), 0)
		for q in Shaped.shapes(p):
			if q is ConvexPolygonShape3D:
				var box := AABB((q as ConvexPolygonShape3D).points[0], Vector3.ZERO)
				for v in (q as ConvexPolygonShape3D).points:
					box = box.expand(v)
				hold = minf(hold, grip.distance_to(grip.clamp(box.position, box.end)))
		var seen := INF
		for v in Shaped.soup(p.item, p.size, p.data, true).v:
			seen = minf(seen, absf(v.y - grip.y) if absf(v.x - 0.6) < 0.45 and v.y > grip.y - 0.2 else INF)
		T.ok(hold < 0.01 and seen < 0.06, "%s: тело румпеля там же, где рисунок (%.2f, %.2f)" % [k, hold, seen])
		T.ok(low > cap and low < cap + 0.35, "%s: румпель проходит над планширем на %.2f м" % [k, low - cap])
	if float(s.keel.data.h) > Shaped.LOW:
		return
	var a := Vector2(INF, -INF)
	for v in _verts(s, s.keel):
		var face := float(s.stations[0].x) + Shaped.fore(s.stations[0], v.y - UP) + Shaped.THICK * 0.5
		if absf(v.z) < 0.13 and v.x > face + 0.02 and v.x < face + 0.75:  # только то, что видно изнутри
			a = Vector2(minf(a.x, v.y), maxf(a.y, v.y))
	T.ok(a.x < UP + 0.08 and a.y > cap - 0.25, "%s: старнпост от киля (%.2f) до планширя (%.2f из %.2f)" % [k, a.x, a.y, cap])


## Ничто внутреннее не выходит за наружную грань обшивки.
func _inside(k: String, list: Array) -> void:
	var s := _ship(list)
	var inv := s.keel.xf.affine_inverse()
	var worst := {}
	var far := {}  # что по обводу снаружи: форма -> [[насколько, точка, чья]]
	for p: Build.Piece in list:
		var f := str(p.data.get("form", ""))
		if not f in ["rib", "deck", "thwart", "grate", "bulk", "inner", "ballast", "joinery", "galley", "coam", "steps", "kit"]:
			continue
		for v in inv * p.xf * Shaped.soup(p.item, p.size, p.data, true).v:
			var i := Yard._segment(s, v.x)
			var y := v.y - UP
			if y < 0.05 or v.x < float(s.stations[0].x) + 0.05 or v.x > float(s.stations[-1].x) - 0.6 or y > minf(minf(float(s.stations[i].top[0]), float(s.stations[i].top[1])), minf(float(s.stations[i + 1].top[0]), float(s.stations[i + 1].top[1]))) - 0.05:
				continue
			var side := (_wide(s, v.x, y + 0.04) - _wide(s, v.x, y - 0.04)) / 0.08
			var out := (absf(v.z) - _wide(s, v.x, y)) / sqrt(1.0 + side * side)
			if out > 0.02:
				(far.get_or_add(f, []) as Array).append([out, v, p.item])
	# По шпангоутам обвод известен грубо, поэтому дальние точки меряем до самих досок обшивки.
	var tri := PackedVector3Array()
	for p: Build.Piece in _of(list, "skin") if not far.is_empty() else []:
		var u := inv * p.xf * Shaped.soup(p.item, p.size, p.data, true, true).v
		for i in range(0, u.size(), 3):
			# Только наружные грани: точка в толще доски ещё не торчит.
			var n := (u[i + 2] - u[i]).cross(u[i + 1] - u[i])
			if n.z * signf(u[i].z) - n.y * 0.3 > 0.0:
				tri.append_array([u[i], u[i + 1], u[i + 2]])
	for f: String in far:
		var all: Array = far[f]
		all.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		for q: Array in all.slice(0, 60):
			var v: Vector3 = q[1]
			var near := INF
			var out := 0.0
			for i in range(0, tri.size(), 3):
				if absf(tri[i].x - v.x) > 3.0 or tri[i].z * v.z < -0.1:
					continue
				var d := _gap(v, tri[i], tri[i + 1], tri[i + 2])
				if d < near:
					near = d
					out = (tri[i + 2] - tri[i]).cross(tri[i + 1] - tri[i]).normalized().dot(v - tri[i])
			if near < 0.6 and out > float(worst.get(f, [-INF])[0]):
				worst[f] = [snappedf(out, 0.001), (v - Vector3(0, UP, 0)).snapped(Vector3.ONE * 0.01), q[2]]
	var bad := worst.keys().filter(func(f: String) -> bool: return float(worst[f][0]) > 0.008)
	T.ok(bad.is_empty(), "%s: внутреннее не торчит сквозь обшивку%s" % [k, "" if bad.is_empty() else ": " + str(bad.map(func(f: String) -> Array: return [f] + (worst[f] as Array)))])


## Каждая грань паруса на любой ступени смотрит туда же, куда её нормали.
func _cloth() -> void:
	for k: String in ["square", "course", "topsail", "slant", "gaff", "lateen", "lug"]:
		var m := Rig._mesh_of(k) as ArrayMesh
		var a := m.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var sets: Array = [a[Mesh.ARRAY_INDEX]]
		for l: Dictionary in RenderingServer.mesh_get_surface(m.get_rid(), 0).get("lods", []):
			var ix := PackedInt32Array()
			for i in range(0, (l.index_data as PackedByteArray).size(), 2):
				ix.append((l.index_data as PackedByteArray).decode_u16(i))
			sets.append(ix)
		var big := 0.0
		for ix: PackedInt32Array in sets:
			for i in range(0, ix.size(), 3):
				var f := (v[ix[i + 2]] - v[ix[i]]).cross(v[ix[i + 1]] - v[ix[i]]) * Vector3(1.0 / 6.0, 1.0 / 4.0, 1.0 / 1.1)
				if f.dot(n[ix[i]] + n[ix[i + 1]] + n[ix[i + 2]]) < 0.0:
					big = maxf(big, f.length())
		T.ok(sets.size() > 1 and big < 0.002, "парус %s: ступеней %d, вывернутых граней нет (%.4f)" % [k, sets.size(), big])
	# Блоки, поручни с нагелями, утки: грубые ступени не вывернуты, сквозь вещь не видно.
	for k: String in Rig.MOUNTS + ["block"]:
		var m := Rig._mount(k)
		var a := m.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var most := 0.0
		var lods: Array = RenderingServer.mesh_get_surface(m.get_rid(), 0).get("lods", [])
		for l: Dictionary in lods:
			var raw: PackedByteArray = l.index_data
			var bad := 0.0
			var all := 0.0
			for i in range(0, raw.size(), 6):
				var q := [raw.decode_u16(i), raw.decode_u16(i + 2), raw.decode_u16(i + 4)]
				var f := (v[q[2]] - v[q[0]]).cross(v[q[1]] - v[q[0]])
				all += f.length()
				bad += f.length() if f.dot(n[q[0]] + n[q[1]] + n[q[2]]) < 0.0 else 0.0
			most = maxf(most, bad / maxf(all, 1e-9))
		T.ok(not lods.is_empty() and most < 0.03, "%s: ступеней %d, вывернуто не больше %.3f поверхности" % [k, lods.size(), most])


func _grate(k: String, list: Array, s: Yard.Ship) -> void:
	var inv := s.keel.xf.affine_inverse()
	for p: Build.Piece in _of(list, "grate"):
		var y := (inv * p.xf.origin).y - UP - float(p.data.y)
		var kg := Items.weight(G.build.stack_of(p))
		T.ok(Hatch.light(p.data, p.size) and kg < 12.0 and y < 0.08 and y > 0.0, "%s: рыбина на слани (%.2f м над ней), %.1f кг, снимается руками" % [k, y, kg])
		var out := -INF
		for v in _verts(s, p):
			out = maxf(out, absf(v.z) - _wide(s, v.x, v.y - UP))
		T.ok(out <= 0.0, "%s: рыбина в борт не лезет, до него %.2f м" % [k, -out])


## Свет наружной стороны одной и той же доски вблизи, посередине и издали - по тому же счёту, что в шейдере toon.
func _light() -> void:
	var list := Shipwright.parts("dinghy")
	var suns := []
	for el: float in [0.3, 0.9, 1.4]:
		for az: float in [0.0, 1.0, 2.2]:
			for k: float in [0.0, 1.6]:
				suns.append([Vector3(cos(el) * sin(az), sin(el), cos(el) * cos(az)), k])
	var r := [0.0, 0.0, 0.0]
	var worst := 0.0
	var n := 0
	for p: Build.Piece in _of(list, "skin"):
		if int(p.data.side) <= 0 or p.size.x < 0.6:
			continue
		n += 1
		var lit := []
		for q: Array in [[false, false], [false, true], [true, false]]:
			lit.append(_seen(p, Shaped.soup(p.item, p.size, p.data, true, q[0], q[1]), suns))
		for i in 3:
			r[i] += float(lit[i])
		worst = maxf(worst, maxf(absf(lit[1] / lit[0] - 1.0), absf(lit[2] / lit[0] - 1.0)))
	T.ok(n > 5 and absf(r[1] / r[0] - 1.0) < 0.05 and absf(r[2] / r[0] - 1.0) < 0.05 and worst < 0.15, "куски обшивки разной подробности светлы одинаково: средняя %.3f, дальняя %.3f от ближней, худшая доска %.2f" % [r[1] / r[0], r[2] / r[0], worst])


func _seen(p: Build.Piece, u: Shaped.Soup, suns: Array) -> float:
	var sum := 0.0
	var area := 0.0
	var out := p.xf.basis.y.normalized()  # лицо доски - наружу
	for i in range(0, u.v.size(), 3):
		var g := p.xf.basis * (u.v[i + 2] - u.v[i]).cross(u.v[i + 1] - u.v[i])
		if g.normalized().dot(out) < 0.3:
			continue
		area += g.dot(out)
		for j in 3:
			var m := (p.xf.basis * u.n[i + j]).normalized()
			var a: float = u.c[i + j].a
			var up := smoothstep(0.0, 1.0, m.y * 0.5 + 0.5)
			var fill := lerpf(0.243, 0.725, up) * lerpf(0.051, 1.0, smoothstep(0.0, 1.0, a)) * (0.42 + 0.58 * a)
			for q: Array in suns:
				sum += g.dot(out) / 3.0 * (fill + float(q[1]) * 0.93 * smoothstep(0.0, 1.0, clampf(m.dot(q[0]) * 0.76923 + 0.23077, 0.0, 1.0)))
	return sum / maxf(area * suns.size(), 1e-6)


func _foul(k: String) -> void:
	var v := Vehicle.new()
	v.assemble(Traders.parts(k) if k.begins_with(Traders.MARK) else Shipwright.parts(k), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO))
	var skins: Array = v.sort("form:skin")
	var all := Fouling.spots(v.bilge.ship, 160, skins)
	var pts := PackedVector3Array()
	var inv := v.bilge.keel_piece.xf.affine_inverse()
	for p: Build.Piece in skins:
		pts.append_array(inv * p.xf * Shaped.soup(p.item, p.size, p.data, true).v)
	var worst := 0.0
	for q in all:
		var best := INF
		for i in range(0, pts.size(), 3):
			if absf(pts[i].x - q.origin.x) < 2.5:
				best = minf(best, _gap(q.origin, pts[i], pts[i + 1], pts[i + 2]))
		worst = maxf(worst, best)
	T.ok(all.size() > 20 and worst < 0.07, "%s: гроздей %d, от обшивки не дальше %.2f м" % [k, all.size(), worst])
	# Доски снизу сняли - над дырой обрастанию держаться не на чем.
	var less := skins.filter(func(p: Build.Piece) -> bool: return int(p.data.side) <= 0)
	var on := Fouling.spots(v.bilge.ship, 160, less).filter(func(q: Transform3D) -> bool: return q.origin.z > 0.05).size()
	T.ok(on == 0, "%s: где досок нет, нет и обрастания (%d)" % [k, on])
	v.free()


func _gap(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-14:
		return INF
	n = n.normalized()
	var q := p - n * n.dot(p - a)
	if (b - a).cross(q - a).dot(n) >= 0.0 and (c - b).cross(q - b).dot(n) >= 0.0 and (a - c).cross(q - c).dot(n) >= 0.0:
		return absf(n.dot(p - a))
	var out := INF
	for e: Array in [[a, b], [b, c], [c, a]]:
		out = minf(out, p.distance_to(Geometry3D.get_closest_point_to_segment(p, e[0], e[1])))
	return out


# --- в игре

func _plank(Y: RefCounted) -> void:
	var c: Vector3 = await Y._flat(T)
	for k: String in ["dinghy", "sloop"]:
		var v := Shipwright.spawn(k, Transform3D(Basis.IDENTITY, c + Vector3(0, 1.2, 0)))
		v.freeze = true
		await T.sec(0.6)
		var side := v._wide * 0.5
		var rail := Vector3(side - 0.1, Freight.brim(v, 0.0) + 0.06, 0.0)
		for down: float in [0.1, 0.9]:
			var foot := v.global_transform * (rail + Vector3(2.6, -down, 0))
			var g := Wares.Gangway.new(v, foot, rail)
			G.game.add_child(g)
			await T.sec(0.2)
			var inv := g.global_transform.affine_inverse() * v.global_transform
			var bite := -INF
			var near := INF
			for p in v.parts:
				if p.data.get("form", "") != "cap":
					continue
				for q: Vector3 in inv * p.xf * Shaped.soup(p.item, p.size, p.data, true).v:
					if absf(q.z) < 0.34 and absf(q.x) < g.mesh.get_aabb().size.x * 0.5:
						bite = maxf(bite, q.y + 0.03)
						near = minf(near, absf(q.y + 0.03))
			T.ok(bite < 0.015 and near < 0.12, "%s: сходня лежит на планшире: в брус %.3f м, просвет %.3f" % [k, bite, near])
			if down > 0.5:
				await Y._look(T, v.global_transform * rail, Vector3(1.6, 0.8, 2.2), "bf_plank_" + k)
			g.queue_free()
		v.lost = true
		v.queue_free()
		await T.sec(0.2)


## Сняли пять досок ниже воды с одного борта.
func _flood(Y: RefCounted, k: String) -> void:
	var P := G.player
	var s: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = s + Vector3(0, 6, 16)
	await T.sec(3.0)
	var v := Vehicle.new()
	v.transform = Transform3D(Basis.IDENTITY, s + Vector3(0, 0.3, 0))
	var late := v.assemble(Traders.parts(k) if k.begins_with(Traders.MARK) else Shipwright.parts(k), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO))
	G.game.vehicles.add_child(v)
	for p: Build.Piece in late if late is Array else []:
		v._shape(p)
	v.moored = true
	await T.sec(6.0)
	var y0 := v.global_position.y
	var list := v.parts.filter(func(p: Build.Piece) -> bool:
		if p.data.get("form", "") != "skin" or int(p.data.side) <= 0:
			return false
		var at := v.global_transform * p.xf.origin
		var d := G.water.level(at) - at.y
		return d > 0.12 and d < 1.4)
	list.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return absf(a.xf.origin.z) < absf(b.xf.origin.z))
	var off := 0.0
	var gone := list.slice(0, 5)
	for p: Build.Piece in gone:
		off += p.xf.origin.x / gone.size()
	for p: Build.Piece in gone:
		v.detach(p)
	var lean := 0.0
	var got := false
	var sank := -1.0
	var spent := 0.0
	var seen := false
	for i in 480:
		await T.sec(0.5)
		spent += 0.5
		if not is_instance_valid(v):
			break
		var tilt := rad_to_deg(asin(clampf(-v.global_basis.x.y * signf(off), -1.0, 1.0)))
		if not v.sunk:
			lean = maxf(lean, tilt)
		if i % 20 == 0:
			print("  %s %.0f с: воды %.1f м3, осадка +%.2f, крен к пробоине %.1f" % [k, spent, v.water, y0 - v.global_position.y, tilt])
		if not got and v.water > v._room * 0.2:
			got = true
			T.ok(y0 - v.global_position.y > 0.12, "%s: воды %.1f м3 - судно осело на %.2f м" % [k, v.water, y0 - v.global_position.y])
			var r: Dictionary = v.bilge.rooms.reduce(func(m: Dictionary, q: Dictionary) -> Dictionary: return q if float(q.water) > float(m.water) else m, v.bilge.rooms[0])
			var c := v.global_transform * v.center_of_mass
			c.y = float(r.level) - 0.15
			T.ok(v.inside(c) and absf(v.pool(c) - float(r.level)) < 0.2, "%s: внутри своя вода: %.2f, в отсеке %.2f, море %.2f" % [k, v.pool(c), float(r.level), G.water.level(c)])
			T.ok(not v.inside(c + v.global_basis.x * (v._wide * 0.5 + 0.5)), "%s: за бортом - уже не внутри" % k)
		if got and not seen and v.water > v._room * 0.35:
			seen = true
			await Y._look(T, v.global_position + Vector3(0, 0.6, 0), Vector3(signf(off) * (v._wide + 6.0), 3.4, v._len * 0.6), "bf_flood_" + k.replace(Traders.MARK, ""))
			P.set_physics_process(false)
		if v.sunk:
			sank = spent
			break
	T.ok(gone.size() == 5 and got, "%s: снято досок %d, вода набралась" % [k, gone.size()])
	T.ok(lean > 1.5, "%s: кренится к пробоине, больше всего %.1f град" % [k, lean])
	T.ok(sank > 5.0, "%s: ушло под воду за %.0f с" % [k, sank])
	if is_instance_valid(v):
		v.lost = true
		v.queue_free()
	P.set_physics_process(true)


func _make(k: String, at: Transform3D, folk := "") -> Vehicle:
	var v := Vehicle.new()
	v.transform = at
	v.folk = folk
	for p: Build.Piece in v.assemble(Traders.parts(k) if k.begins_with(Traders.MARK) else Shipwright.parts(k), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)):
		v._shape(p)
	G.game.vehicles.add_child(v)
	v.moored = true
	v.reset_physics_interpolation()
	return v


## Высота судна над водой у самого корпуса: это и видит глаз, качание вместе с волной - не прыжок.
func _over(v: Vehicle) -> float:
	var l := 0.0
	for q: Vector3 in [Vector3.ZERO, Vector3(0, 0, v._len * 0.3), Vector3(0, 0, -v._len * 0.3), Vector3(v._wide * 0.3, 0, 0), Vector3(-v._wide * 0.3, 0, 0)]:
		l += G.water.level(v.global_transform * q) * 0.2
	return v.global_position.y - l


## Смотрим на судно столько секунд: {mean - [над тихой водой, дифферент, крен, поворот] в среднем, hop - самый большой скачок высоты за
## полсекунды: над водой, а у севшего на дно - просто вверх-вниз, turn - самый большой поворот корпуса за полсекунды, градусы}.
func _watch(v: Vehicle, secs: float, dry := false) -> Dictionary:
	var ticks := Engine.physics_ticks_per_second
	var n := int(secs * ticks)
	var half := ticks / 2
	var sum := [0.0, 0.0, 0.0, 0.0]
	var ys := []
	var turns := []
	var out := {"hop": 0.0, "turn": 0.0}
	for i in n:
		await T.get_tree().physics_frame
		var e := v.global_basis.get_euler()
		var now := [v.global_position.y - G.world.water_level(v.global_position.x, v.global_position.z), rad_to_deg(e.x), rad_to_deg(e.z), rad_to_deg(e.y)]
		for j in 4:
			sum[j] += float(now[j]) / n
		ys.append(v.global_position.y if dry else _over(v))
		turns.append(v.global_basis.get_rotation_quaternion())
		if i >= half:
			out.hop = maxf(out.hop, absf(float(ys[i]) - float(ys[i - half])))
			out.turn = maxf(out.turn, rad_to_deg((turns[i] as Quaternion).angle_to(turns[i - half])))
	out.mean = sum
	return out


## Ближайшее к морю место такой глубины.
func _shoal(from: Vector3, deep: float) -> Vector3:
	for r in range(1, 400):
		for i in 24:
			var p := from + Vector3(cos(i * TAU / 24.0), 0, sin(i * TAU / 24.0)) * r
			var l := G.world.water_level(p.x, p.z)
			if l > -900.0 and absf(l - G.world.surface(p.x, p.z, l + 0.5) - deep) < 0.05:
				return Vector3(p.x, l, p.z)
	return Vector3.INF


## Лодка дремлет вдали, к ней подошли - и она ожила. Дальше судно на стоянке, которое разбудили.
func _near(Y: RefCounted) -> void:
	var P := G.player
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 6, 60)
	await T.sec(3.0)
	var list := []
	for k: String in BOATS:
		list.append([k, sea, true])
		list.append([k, _shoal(sea, 0.30), true])
	for k: String in LEGGED + ["ketch", "brig"] + ["sloop", "cutter", "ketch", "schooner", "fluyt"].map(func(q: String) -> String: return Traders.MARK + q):
		list.append([k, sea, false])
	for q: Array in list:
		if q[1] == Vector3.INF:
			T.ok(false, "%s: мелкое место не нашлось" % q[0])
			continue
		var at: Vector3 = q[1]
		var boat: bool = q[2]
		P.global_position = at + Vector3(0, 6, 60)
		await T.sec(0.6)
		var v := _make(q[0], Transform3D(Basis(Vector3.UP, 0.7), at + Vector3(0, 0.3 if boat else Traders.line(q[0]), 0)), str(G.folk.villages.keys()[0]) if boat else "")
		if not boat:
			Dockside.still(v)
			G.folk.dockside._seat({"id": 1, "line": float(v.get_meta("stance")[0])}, v, at, 0.7, 0.0)
		var name := "%s %s" % [q[0], "на глубине" if at == sea else "на мели"]
		var dry: bool = at != sea
		# Торговое судно на стоянке ведёт порт, см. Dockside.drift; здесь его ведём мы.
		var trip := {"id": 1, "line": 0.0, "tramp": true, "leg": "stay", "ship": v}
		if not boat:
			trip.line = float(v.get_meta("stance")[0])
		var hold := func() -> void:
			if is_instance_valid(v) and v.has_meta("tramp"):
				G.folk.dockside._seat(trip, v, v.global_position, v.global_rotation.y, 0.0)
		T.get_tree().physics_frame.connect(hold)
		await T.sec(1.5)
		if boat:
			T.ok(v._nap, "%s: вдали дремлет" % name)
		var a: Dictionary = await _watch(v, 10.0, dry)
		# Подходим. Земля вокруг грузится, судно оживает - тут оно и прыгало.
		P.global_position = at + Vector3(0, 6, 16.0 + v._len * 0.5)
		if not boat:
			await T.till(func() -> bool: return G.terrain.loaded(v.global_position), 20.0)
			G.folk.dockside.wake(v)
		var b: Dictionary = await _watch(v, 6.0, dry)
		T.ok(G.terrain.loaded(v.global_position), "%s: земля вокруг загружена" % name)
		var c: Dictionary = await _watch(v, 10.0, dry)
		T.ok(v._nap if dry else not v._nap and not v.freeze, "%s: %s" % [name, "лежит на дне, пока не ступили" if dry else "ожила"])
		T.ok(float(b.hop) < maxf(0.08, float(c.hop) * 1.3) and float(b.turn) < maxf(3.0, float(c.turn) * 1.3), "%s: на подходе за полсекунды не больше %.3f м и %.1f град (вдали %.3f и %.1f, вблизи %.3f и %.1f)" % [name, b.hop, b.turn, a.hop, a.turn, c.hop, c.turn])
		var off := range(4).map(func(k: int) -> float: return absf(float(c.mean[k]) - float(a.mean[k])))
		T.ok(off[0] < 0.09 and off[1] < 1.5 and off[2] < 1.5 and off[3] < 3.0, "%s: в среднем стоит так же: высота %.3f м, дифферент %.2f, крен %.2f, поворот %.2f" % [name, off[0], off[1], off[2], off[3]])
		if dry:
			P.deck = v
			P._was_deck = v.global_transform
			var d: Dictionary = await _watch(v, 5.0, true)
			T.ok(not v.freeze and float(d.hop) < 0.08, "%s: ступили - ожила, за полсекунды не больше %.3f м" % [name, d.hop])
			P.deck = null
		T.get_tree().physics_frame.disconnect(hold)
		v.lost = true
		v.queue_free()
		await T.sec(0.2)
	P.set_physics_process(true)


## С палубы по сходням на причал и обратно, шагом и бегом. Судно на плаву и качается.
func _walk(Y: RefCounted) -> void:
	var P := G.player
	var sea: Vector3 = Y._sea()
	P.set_physics_process(false)
	P.global_position = sea + Vector3(0, 6, 20)
	await T.sec(3.0)
	for k: String in LEGGED + ["ketch", "brig", "fluyt"] + ["sloop", "cutter", "ketch", "schooner", "brig", "fluyt"].map(func(q: String) -> String: return Traders.MARK + q):
		var v := _make(k, Transform3D(Basis.IDENTITY, sea + Vector3(0, Traders.line(k), 0)))
		await T.sec(4.0)
		var z := Freight.open_z(v, 1.0, v._len * 0.12)
		var top := Freight.brim(v, z)
		var rail := Vector3(Freight.side_x(v, z), top + 0.06, z)
		var high := (v.global_transform * rail).y - sea.y
		var foot := (v.global_transform * rail) + Vector3(maxf(2.0, (high - 0.8) * 1.4), 0, 0)
		foot.y = sea.y + 0.8
		var pier := StaticBody3D.new()
		pier.collision_layer = G.LAYER_BUILD
		var box := BoxShape3D.new()
		box.size = Vector3(5, 0.4, 5)
		pier.shape_owner_add_shape(pier.create_shape_owner(pier), box)
		pier.position = foot + Vector3(2.2, -0.2, 0)
		G.game.add_child(pier)
		var g := Wares.Gangway.new(v, foot + Vector3(0, 0.05, 0), rail)
		G.game.add_child(g)
		await T.sec(0.4)
		var inner := g.landing()
		var deck := Mate.on_deck(v, Vector3(inner.x, 0, z))
		await Y._look(T, v.global_transform * rail, Vector3(2.0, 1.6, 3.4), "bf_walk_" + k.replace("/", "_"))
		P.set_physics_process(true)
		for run: bool in [false, true]:
			for back: bool in [false, true]:
				await T.put(foot + Vector3(1.5, 0.3, 0) if back else v.global_transform * (deck + Vector3(0, 0.2, 0)))
				if not back:
					# Поставили чуть выше палубы. У шлюпа она у самой воды, и пока он не встал на неё, выходило бы, что он в воде.
					T.ok(await T.till(func() -> bool: return P.deck == v, 3.0), "%s: встал на палубу" % k)
				P.energy = 100.0
				var wet := false
				var done := false
				for i in 200:
					var to := v.global_transform * deck if back else foot + Vector3(1.5, 0, 0)
					var d := (to - P.global_position) * Vector3(1, 0, 1)
					wet = wet or P.in_water or P.global_position.y < sea.y + 0.2 and not back and P.deck == null
					var on := v.global_transform.affine_inverse() * P.global_position
					if d.length() < 0.5 and absf(P.global_position.y - to.y) < 0.8 or back and P.deck == v and P.is_on_floor() and on.x < inner.x and absf(on.y - deck.y) < 0.3:
						done = true
						break
					# Идут по доске: сперва к её концу, потом вдоль, потом куда надо.
					var o := v.global_transform.affine_inverse() * P.global_position
					var via := to
					if back and P.global_position.x > foot.x + 0.4:
						via = foot
					elif back and o.x > inner.x + 0.35:
						via = v.global_transform * Vector3(inner.x, 0, rail.z)
					elif not back and o.x < rail.x - 0.3:
						via = v.global_transform * Vector3(rail.x - 0.2, 0, rail.z)
					P.yaw = atan2(P.global_position.x - via.x, P.global_position.z - via.z)
					P.want_run = run
					P.stick = Vector2(0, -1)
					await T.sec(0.05)
				P.stick = Vector2.ZERO
				P.want_run = false
				T.ok(done and not wet, "%s: %s %s, борт над палубой %.2f м%s" % [k, "бегом" if run else "шагом", "на борт" if back else "на причал", top - deck.y, "" if done else ", застрял в %s" % (v.global_transform.affine_inverse() * P.global_position).snappedf(0.01)])
		P.set_physics_process(false)
		g.queue_free()
		pier.queue_free()
		v.lost = true
		v.queue_free()
		P.global_position = sea + Vector3(0, 6, 20)
		await T.sec(0.3)
	P.set_physics_process(true)


func _shots(Y: RefCounted) -> void:
	var c: Vector3 = await Y._flat(T)
	for k: String in BOATS + LEGGED:
		var v := Shipwright.spawn(k, Transform3D(Basis.IDENTITY, c + Vector3(0, 1.0, 0)))
		v.freeze = true
		await T.sec(1.0)
		var o := v.global_position + Vector3(0, 0.4, 0)
		var l := v._len * 0.5
		await Y._look(T, o + Vector3(0, 0, l * 0.75), Vector3(0.5, 1.7, -1.9), "bf_%s_stern" % k)
		await Y._look(T, o + Vector3(0, 0, -l * 0.5), Vector3(0.6, 1.9, 2.0), "bf_%s_bow" % k)
		await Y._look(T, o, Vector3(1.4, l * 1.1 + 1.0, 0.4), "bf_%s_top" % k)
		await Y._look(T, o, Vector3(v._wide + 3.0, 1.0, l * 0.8), "bf_%s_side" % k)
		v.lost = true
		v.queue_free()
		await T.sec(0.3)
