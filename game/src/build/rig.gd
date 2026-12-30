class_name Rig
extends Node3D
## Такелаж одного судна или постройки: реи и гики поворачиваются на мачте, паруса надуваются, канаты тянутся.
## Мачта - обычное бревно торчком. Рея (прямой парус) держится серединой, гик (косой парус) - концом.
## Что делает канат, решают его концы: середина реи - палуба: фал, поднимает парус; нок реи - палуба: брас,
## разворачивает её; конец гика - палуба: шкот, не даёт гику уйти далеко; мачта - борт: ванта, держит мачту.

const SOFT: Array[String] = ["yard", "boom", "line", "pulley"]  # без столкновений и без счёта нагрузок
static var ROLE: Dictionary = Lang.deep({"halyard": "Фал", "brace": "Брас", "sheet": "Шкот", "shroud": "Ванта", "steer": "Привод руля", "rope": "Канат", "fall": "Подъёмный канат", "stay": "Штаг"})
const SWING := 0.96  # дальше реи мешают ванты
const FREE := 1.45

static var hosts: Array[Rig] = []
static var _meshes: Dictionary = {}

var spars: Array[Build.Piece] = []
var lines: Array[Build.Piece] = []
var dirty := true
var crane: Hoist = Hoist.new(self)
var _by: Dictionary = {}  # номер -> деталь
var _views: Dictionary = {}  # деталь -> узлы
var _flap := 0.0
var tackle := Tackle.new(self)
var _ribs: Dictionary = {}  # киль -> его шпангоуты от кормы к носу
var _masts: Array[Build.Piece] = []
var _nets: Dictionary = {}  # мачта -> её нижние ванты
var _reach: Dictionary = {}  # гик -> докуда ему ходить, чтобы не лечь на ванты
var _wood: MeshInstance3D  # стеньги, эзельгофты, салинги, утлегарь
var _wood_sig := 0


func _enter_tree() -> void:
	hosts.append(self)


func _exit_tree() -> void:
	hosts.erase(self)


static func soft(p: Build.Piece) -> bool:
	return p.fix in SOFT


static func fresh() -> int:
	return randi() & 0x3fffffff


## Номер детали, за который цепляются канаты; без нужды не заводим.
static func rid_of(p: Build.Piece) -> int:
	if not p.data.has("rid"):
		p.data.rid = fresh()
	return int(p.data.rid)


func _pieces() -> Array:
	var h := get_parent()
	return (h as Vehicle).parts if h is Vehicle else (h as Build).parts.values()


## slow - судна ещё не видно: паруса и рангоут ставят не разом, а unveil() по кадрам.
func refresh(slow := false) -> void:
	_ball = -1.0
	_spans.clear()
	dirty = false
	_tall_of = -1
	_by.clear()
	_horse.clear()
	spars.clear()
	lines.clear()
	crane.pulleys.clear()
	_floors.clear()
	_deep.clear()
	_ribs.clear()
	_masts.clear()
	_nets.clear()
	_reach.clear()
	for p: Build.Piece in _pieces():
		if p.item == "mast":
			_masts.append(p)
		match str(p.data.get("form", "")):
			"rib":
				(_ribs.get_or_add(int(p.data.get("keel", 0)), []) as Array).append(p)
			"net":
				if int(p.data.get("lvl", 0)) == 0 and p.data.has("mast"):
					(_nets.get_or_add(int(p.data.mast), []) as Array).append(p)
		if p.data.get("form", "") == "deck":
			var k := [int(p.data.keel), snappedf(float(p.data.at[0]), 0.1), snappedf(float(p.data.at[1]), 0.1), float(p.data.y)]
			_floors[k] = k
		if p.data.has("rid"):
			_by[int(p.data.rid)] = p
		if p.fix == "line":
			lines.append(p)
		elif p.fix == "pulley":
			crane.pulleys.append(p)
		elif soft(p):
			spars.append(p)
	for k: int in _ribs:
		(_ribs[k] as Array).sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return float(a.data.x) < float(b.data.x))
	# Пропала мачта - падает и рея, пропала опора - падает канат.
	for p in spars.duplicate():
		if not _by.has(int(p.data.get("mast", -1))):
			_drop(p)
	for p in spars:
		if p.data.has("lift"):
			p.data.rise = float(p.data.lift)
		elif p.fix == "yard":
			p.data.rise = snappedf(maxf(0.0, _top(p) - pivot(p).y - 0.25), 0.01)
	crane.refresh()
	for p in lines.duplicate():
		if not _by.has(int(p.data.a[0])) or not _by.has(int(p.data.b[0])):
			_drop(p)
		else:
			p.data.role = _role(p)
	for p: Build.Piece in _views.keys():
		if not p in spars and not p in lines:
			for n: Node in _views[p]:
				n.queue_free()
			_views.erase(p)
	_todo.clear()
	for p in spars:
		if p.fix == "boom":
			_reach[p] = _room(p)
		_todo.append(_view_spar.bind(p))
	for p in lines:
		_todo.append(_view_line.bind(p))
	_todo.append(_timber)
	_laid = false
	if slow:
		return
	unveil(true)
	if not _ropes.is_empty() or G.player == null or not is_inside_tree():
		_strings()  # у только что появившегося судна канаты ложатся в следующем кадре: вместе с парусами это рывок


var _todo: Array[Callable] = []


func unveiled() -> bool:
	return _todo.is_empty()


func unveil(all := false) -> void:
	var until := Time.get_ticks_usec() + G.us(5000)
	while not _todo.is_empty() and (all or Time.get_ticks_usec() < until):
		(_todo.pop_front() as Callable).call()


func _drop(p: Build.Piece) -> void:
	spars.erase(p)
	lines.erase(p)
	var xf := (get_parent() as Node3D).global_transform * p.xf
	var st := {"id": "rope", "n": maxi(1, int(p.data.get("ropes", 1)))} if p.fix == "line" else {"id": p.item, "n": 1}
	if p.data.has("sail") and p.data.sail.has("n"):
		G.loose.drop({"id": "sailcloth", "n": int(p.data.sail.n)}, xf.origin)
	G.loose.drop(st, xf.origin)
	_remove(p)


func _remove(p: Build.Piece) -> void:
	var h := get_parent()
	if h is Vehicle:
		(h as Vehicle)._free_part(p)
	else:
		(h as Build).remove(p.id)


# --- где что находится (в осях судна или мира)


## Верхние части мачт и утлегарь - одной сеткой на судно.
func _timber() -> void:
	var sig := 0
	for m in _masts:
		if not Spars.parts(m).is_empty():
			sig = hash([sig, m.xf, m.size, m.data.parts, m.data.get("paint", ""), m.data.get("rig", "")])
	if sig == _wood_sig:
		return
	_wood_sig = sig
	if sig == 0:
		if _wood:
			_wood.queue_free()
			_wood = null
		return
	if _wood == null:
		_wood = MeshInstance3D.new()
		_wood.material_override = G.mat("solid")
		Shade.cast(_wood, true)
		add_child(_wood)
	var s := Shaped.Soup.new()
	for m in _masts:
		var k: Build.Piece = _by.get(int(m.data.get("keel", -1)))
		Spars.carve(s, m, k.xf.basis.x.normalized() if k else m.xf.basis.y.normalized() * -1.0)
	_wood.mesh = Shaped.stepped(s)


## Докуда ходит гик: до задней ванты своей мачты, но не на неё.
func _room(p: Build.Piece) -> float:
	var lim := FREE
	if p.data.get("sail", {}).get("cut", "") in ["lateen", "lug"]:
		return lim
	var o := pivot(p)
	var aft := (p.xf.basis.x * Vector3(1, 0, 1)).normalized()
	for n: Build.Piece in _nets.get(int(p.data.get("mast", -1)), []):
		var a := n.xf * G.vec(n.data.q[0])
		var b := n.xf * G.vec(n.data.q[2])
		var v := (a.lerp(b, clampf((o.y - a.y) / maxf(b.y - a.y, 0.1), 0.0, 1.0)) - o) * Vector3(1, 0, 1)
		if v.length() < p.size.x and v.length() > 0.3:
			lim = minf(lim, maxf(0.35, aft.angle_to(v.normalized()) - 0.07))
	return lim


## Ось мачты у этой реи: вокруг неё она ходит.
static func pivot(p: Build.Piece) -> Vector3:
	return p.xf * Vector3(-p.size.x * 0.5 if p.fix == "boom" else 0.0, 0, 0)


## Как рея стоит сейчас: с поворотом и на той высоте, куда её поднял фал.
static func now(p: Build.Piece) -> Transform3D:
	if p.fix == "pulley":
		return p.xf
	var c := pivot(p)
	var y := float(p.data.get("rise", 0.0)) * float(p.data.get("up", 0.0))
	return Transform3D(Basis(Vector3.UP, float(p.data.get("turn", 0.0))), c + Vector3(0, y, 0)) * Transform3D(Basis.IDENTITY, -c) * p.xf


func end(p: Build.Piece, which: String) -> Vector3:
	var e: Array = p.data[which]
	var q: Build.Piece = _by.get(int(e[0]))
	if q == null:
		return p.xf.origin
	return (now(q) if soft(q) else q.xf) * Vector3(e[1], e[2], e[3])


static func upright(p: Build.Piece) -> bool:
	return p.fix == "" and absf(p.xf.basis.x.y) > 0.9 and maxf(p.size.y, p.size.z) < (1.4 if p.item == "mast" else 0.75) and p.size.x > 0.8


func _role(p: Build.Piece) -> String:
	var q: Array[Build.Piece] = [_by[int(p.data.a[0])], _by[int(p.data.b[0])]]
	if q[0].fix == "pulley" or q[1].fix == "pulley":
		return "fall"
	for i in 2:
		if q[i].item == "helm" and q[1 - i].data.get("form", "") == "rudder":
			return "steer"
	for i in 2:
		var s := q[i]
		if s.fix in ["yard", "boom"]:
			var x := float(p.data[["a", "b"][i]][1])
			if s.fix == "boom":
				return "sheet" if x > 0.0 else "halyard"
			return "brace" if absf(x) > s.size.x * 0.25 else "halyard"
	for i in 2:
		if q[i].data.get("step", "") == "bow" and upright(q[1 - i]):
			return "stay"
	if upright(q[0]) and upright(q[1]) and minf(q[0].size.x, q[1].size.x) > 3.0 and G.flat(q[0].xf.origin - q[1].xf.origin).length() > 1.0:
		return "stay"  # между мачтами: на нём ходит стаксель
	for i in 2:
		var a := end(p, ["a", "b"][i])
		var b := end(p, ["b", "a"][i])
		if upright(q[i]) and not upright(q[1 - i]) and a.y - b.y > 1.0 and G.flat(a - b).length() > 0.35:
			return "shroud"
	return "rope"


func spar_of(p: Build.Piece) -> Build.Piece:
	for k: String in ["a", "b"]:
		var q: Build.Piece = _by.get(int(p.data[k][0]))
		if q and q.fix in ["yard", "boom"]:
			return q
	return null


## Нижний конец каната - тот, за который тянут.
func foot(p: Build.Piece) -> Vector3:
	var a := end(p, "a")
	var b := end(p, "b")
	return a if a.y < b.y else b


func has_role(spar: Build.Piece, role: String) -> bool:
	for p in lines:
		if p.data.role == role and spar_of(p) == spar:
			return true
	return false


func shrouds(mast: Build.Piece) -> int:
	var n := 0
	for p in lines:
		if p.data.role == "shroud" and mast and (_by.get(int(p.data.a[0])) == mast or _by.get(int(p.data.b[0])) == mast):
			n += 1
	var host := get_parent() as Vehicle
	for p: Build.Piece in host.sort("form:net") if host else _pieces():
		if p.data.get("form", "") == "net" and float(p.data.get("done", 1.0)) >= 1.0 and mast and int(p.data.get("mast", 0)) == int(mast.data.get("rid", -1)):
			n += 2
	return n


func mast_of(spar: Build.Piece) -> Build.Piece:
	return _by.get(int(spar.data.get("mast", -1)))


static func area(p: Build.Piece) -> float:
	if not p.data.has("sail"):
		return 0.0
	return p.size.x * float(p.data.sail.h) * (0.92 * (0.5 + float(Tackle.FLARE[cloth(p)])) if p.fix == "yard" else 0.62 if p.data.sail.get("cut", "") == "lateen" else 0.8 if p.data.sail.has("gaff") else 0.5)


## Каким полотном нарисован прямой парус: нижний почти прямоугольный, верхние расходятся до ноков нижней реи.
static func cloth(p: Build.Piece) -> String:
	return "course" if p.data.has("blind") or p.data.has("room") and int(p.data.get("tier", 0)) == 0 else "topsail" if p.data.has("room") else "square"


## Верх мачты, на которой висит рея: брёвна могут стоять одно на другом.
func _top(p: Build.Piece) -> float:
	var c := pivot(p)
	var own := mast_of(p)
	if own and own.data.get("step", "") == "bow":
		return c.y
	if own and not Spars.parts(own).is_empty():
		var tier := int(p.data.get("tier", 0)) if p.fix == "yard" else 0
		return (own.xf * Vector3(Spars.head(own, tier) - (0.0 if p.fix == "yard" else float(own.data.parts[2]) - float(own.data.parts[1]) + 0.2) - own.size.x * 0.5, 0, 0)).y
	var top := c.y
	var list := _pieces()
	if _tall_of != list.size():
		_tall_of = list.size()
		_tall.assign(list.filter(func(q: Build.Piece) -> bool: return upright(q)))
	for q in _tall:
		if G.flat(q.xf.origin - c).length() < 0.45:
			top = maxf(top, q.xf.origin.y + q.size.x * 0.5)
	return top


## Сколько парусины пойдёт и какой высоты выйдет парус.
func measure(p: Build.Piece) -> Dictionary:
	var c := pivot(p)
	var h := 0.0
	var m := mast_of(p)
	if m and m.data.get("step", "") == "bow":
		# Парус под бушпритом: невысокий, до воды.
		h = minf(2.4, p.size.x * 0.40)
		return {"h": h, "n": ceili(p.size.x * h * 0.46)}
	if float(p.data.get("room", 0.0)) > 0.0:
		h = float(p.data.room)
	elif p.fix == "yard":
		var deck := -1000.0
		for q: Build.Piece in _pieces():
			if soft(q) or upright(q) or q.fix in ["helm", "lamp"]:
				continue
			var o := q.xf.origin
			if o.y < c.y - 1.0 and G.flat(o - c).length() < q.size.length() * 0.5 + 0.5:
				deck = maxf(deck, o.y)
		h = clampf(_top(p) - 0.25 - deck - 0.95, 0.0, p.size.x * 1.05)
	else:
		h = clampf(_top(p) - c.y - 0.2, 0.0, p.size.x * 1.8)
	return {"h": h, "n": ceili(p.size.x * h * (0.92 if p.fix == "yard" else 0.5) * 0.5)}


# --- вид


func _view_spar(p: Build.Piece) -> void:
	if not _views.has(p):
		var s := G.model("", self)
		s.mesh = _mesh_of("spar")
		var c := G.model("", self)
		var r := G.model("", self)
		r.mesh = _mesh_of("furl")
		for n: MeshInstance3D in [s, c, r]:
			Shade.cast(n, true)
		_views[p] = [s, c, r]
	(_views[p][1] as MeshInstance3D).mesh = _mesh_of(cloth(p) if p.fix == "yard" else {"loose": "gaff", "sprit": "gaff"}.get(p.data.sail.get("cut", "gaff"), p.data.sail.get("cut", "gaff")) if p.data.get("sail", {}).has("gaff") else "slant")
	if p.data.get("sail", {}).has("gaff") and _views[p].size() == 3:
		var g := G.model("", self)
		g.mesh = _mesh_of("spar")
		Shade.cast(g, true)
		_views[p].append(g)
	var tint := Color(str(p.data.sail.get("c", LINEN))) if p.data.has("sail") else Color.WHITE
	for n: MeshInstance3D in [_views[p][1], _views[p][2]]:
		G.dye(n, "tint", tint)
	_pose_spar(p, 0.0)


func _view_line(p: Build.Piece) -> void:
	if p.data.role != "stay":
		if _views.has(p):
			for n: Node in _views[p]:
				n.queue_free()
			_views.erase(p)
		return
	if not _views.has(p):
		var n := G.model("", self)
		n.mesh = _mesh_of("slant")
		Shade.cast(n, true)
		_views[p] = [n]
	G.dye(_views[p][0], "tint", Color(str(p.data.get("sail", {}).get("c", LINEN))))


const HEMP := Color("c9a876")
const LINEN := "fbf4e4"  # парусина без краски

var _ropes: Array[MultiMeshInstance3D] = []  # канаты, блоки, бухты
var _holds: Array[MultiMeshInstance3D] = []  # крепления: поручни, кофель-планки, утки
var _lag := 0.0  # сколько не двигали снасти
var _fat := 1.0  # во сколько раз канаты толще настоящих, см. _strings
var _away := 0.0
var _tall: Array[Build.Piece] = []  # стоячие брёвна: мачты и их куски
var _tall_of := -1  # из скольких деталей их выбирали


## Как канат идёт на самом деле: не напрямую в борт, а через блоки, до нагеля, где лежит бухтой.
## Возвращает [нитки: [точки, толщина], блоки: [место], бухты: [место]].
func path(p: Build.Piece) -> Array:
	var a := end(p, "a")
	var b := end(p, "b")
	var hi := a if a.y >= b.y else b
	var lo := b if a.y >= b.y else a
	var s := spar_of(p)
	var q: Build.Piece = _by.get(int(p.data.b[0] if lo == b else p.data.a[0]))
	var form := str(q.data.get("form", "")) if q else ""
	var m := _rail(q, lo) if form == "rib" and q.data.get("top") is Array else {}
	match str(p.data.role):
		"halyard":
			var o := pivot(s)
			var top := Vector3(o.x, _top(s) - 0.06, o.z)
			var f := tackle.frame(mast_of(s))
			if not f.is_empty() and not (f.parts as Array).is_empty() and not f.bow:
				# У составной мачты фал с топа идёт сквозь марс вплотную к мачте и крепится на кофель-планке.
				var e := 1.0 if s.fix == "boom" or int(s.data.get("tier", 0)) % 2 == 0 else -1.0
				lo = tackle.pin(f, e)
				var y := now(s) * Vector3(0, 0.05, 0) if s.fix == "yard" else throat(s)
				var hole := Tackle.on(f, float(f.parts[1]) - 0.35, 0.0, (float(f.th) * 0.5 + 0.15) * e)
				return [[[[lo, hole, top, y] if top.y > hole.y + 0.4 else [lo, top, y], 0.032]], [top, y], [lo]]
			if form == "deck" or m.is_empty() and G.flat(lo - o).length() < 2.4:
				# Фал ведут на кофель-планку у мачты: там он обёрнут вокруг нагеля и лежит бухтой.
				var mast := mast_of(s)
				lo = _fife(s, mast.xf.origin if mast and upright(mast) else o, lo)
			elif not m.is_empty():
				lo = m.pin
			var y := now(s) * Vector3(-s.size.x * 0.5 if s.fix == "boom" else 0.0, 0.05, 0)
			if s.fix == "boom" and s.data.has("sail"):
				y.y += float(s.data.sail.h) * float(s.data.get("up", 0.0))
			return [[[[lo, top, y], 0.032]], [top, y], [lo]]
		"brace", "sheet":
			var o := pivot(s)
			hi = sheet_end(s, p)
			if s.fix == "boom" and form == "deck":
				lo = _under(p, o, lo, hi)
			var led := _led(s, hi)
			if not led.is_empty():
				return led
			var inn := ((o - lo) * Vector3(1, 0, 1)).normalized()
			if not m.is_empty():
				return [[[[hi, m.block, m.over, m.pin], 0.030]], [hi, m.block], [m.pin]]
			if form == "deck":
				# Шкот на палубу: блок на рыме, конец на утке.
				var pin := lo + inn * 0.85 + Vector3(0, 0.10, 0)
				_mounts.append(["cleat", Transform3D(Basis(inn, Vector3.UP, inn.cross(Vector3.UP)), lo + inn * 0.85)])
				return [[[[hi, lo + Vector3(0, 0.14, 0), pin], 0.030]], [hi, lo + Vector3(0, 0.12, 0)], [lo + inn * 1.12 + Vector3(0, 0.02, 0)]]
			var pin := lo + inn * 0.30 - Vector3(0, 0.55, 0)
			return [[[[hi, lo, pin], 0.030]], [hi, lo], [pin]]
		"shroud":
			var mast: Build.Piece = _by.get(int(p.data.a[0]))
			if not Spars.parts(mast).is_empty() and form == "rib":
				# Фордун садится за бортом, на свой юферс позади вант.
				var e := 1.0 if (q.xf.affine_inverse() * lo).z >= 0.0 else -1.0
				var y := float(q.data.top[1 if e > 0.0 else 0]) - Yard.SHELF.y
				lo = q.xf * Vector3(0, y - q.size.y * 0.5, (Shaped.breadth(q.data, y) + 0.12) * e)
			elif not m.is_empty():
				lo = m.block - Vector3(0, 0.06, 0)
			var x := (hi - lo).normalized()
			return [[[[lo + x * 0.55, hi], 0.040], [[lo, lo + x * 0.55], 0.018]], [lo + x * 0.12, lo + x * 0.55], []]
		"stay":
			var x := (hi - lo).normalized()
			return [[[[lo, hi], 0.045]], [lo + x * 0.25, hi - x * 0.2], []]
		"steer":
			if p.data.get("iron", false):
				return [[[[a, b], 0.030]], [], []]
			var v := ((b - a) * Vector3(1, 0, 1)).normalized()
			var z := v.cross(Vector3.UP)
			var out := []
			var bl := []
			if a.y - b.y > 0.95:
				# Штурвал на крыше каюты: канаты уходят в палубу у его ног, идут в коробе и выходят у головы руля. В каюте чисто.
				for e: float in [-1.0, 1.0]:
					var q0 := a + z * 0.42 * e + Vector3(0, -0.16, 0)
					out.append([[a, q0, q0 + Vector3(0, -0.20, 0)], 0.028])
					out.append([[b, b + z * 0.30 * e - v * 0.16], 0.028])
					bl.append(q0)
				return [out, bl, []]
			for e: float in [-1.0, 1.0]:
				var q0 := a + z * 0.55 * e
				var q1 := Vector3(b.x, lerpf(a.y, b.y, 0.6), b.z) + z * 0.50 * e - v * 0.45
				out.append([[a, q0, q1, b], 0.028])
				bl.append(q0)
				bl.append(q1)
			return [out, bl, []]
	return [[[[a, b], 0.040]], [], []]


## Нижний блок шкота ходит поперёк палубы по погону вслед за гиком: канат стоит почти отвесно под его ноком, а не тянется через всю
## палубу от середины к борту. Дальше борта не уходит.
func _under(p: Build.Piece, o: Vector3, lo: Vector3, hi: Vector3) -> Vector3:
	var fore := ((o - lo) * Vector3(1, 0, 1)).normalized()
	var side := fore.cross(Vector3.UP)
	if not _horse.has(p):
		var best := 0.4
		var near := INF
		var host := get_parent() as Vehicle
		var list: Array = host.parts if host else Array(G.build.structure.near(lo, 4.0))
		for e: Variant in list:
			var q: Build.Piece = e if e is Build.Piece else G.build.parts.get(int(e))
			if q and str(q.data.get("form", "")) == "rib":
				var at := q.xf.affine_inverse() * lo
				var d := absf((q.xf.origin - lo).dot(fore))
				if d < near and at.y + q.size.y * 0.5 > 0.0:
					near = d
					best = Shaped.breadth(q.data, at.y + q.size.y * 0.5) - 0.55
		_horse[p] = maxf(best, 0.0)
	return lo + side * clampf((hi - lo).dot(side), -float(_horse[p]), float(_horse[p]))


var _horse := {}  # канат -> на сколько его нижний блок отходит от середины палубы


## Откуда начинается шкот или брас: нок реи, гика, а у паруса без гика - шкотовый угол.
func sheet_end(s: Build.Piece, l: Build.Piece) -> Vector3:
	var cut := str(s.data.get("sail", {}).get("cut", ""))
	if s.fix == "boom" and cut != "":
		var d := now(s).basis.x
		if cut == "loose" or cut == "sprit":
			return pivot(s) + d * (0.10 + s.size.x * 0.94) + Vector3(0, s.size.y * 0.5, 0)
		return oblique(s, 0.0).sail * Vector3(1.0 if cut == "lateen" else 0.98, 0.0, 0.0)
	return end(l, "a" if _by.get(int(l.data.a[0])) == s else "b")


## Пятка гафеля: место, за которое его поднимают.
func throat(p: Build.Piece) -> Vector3:
	if p.data.get("sail", {}).get("cut", "") in ["lateen", "lug"]:
		var q := oblique(p, 0.0)
		return (q.a as Vector3).lerp(q.b, 0.36)
	if p.data.get("sail", {}).get("cut", "") == "sprit":
		return pivot(p) + now(p).basis.x * 0.10 + Vector3(0, float(p.data.sail.h) * 0.70 * float(p.data.get("up", 0.0)), 0)
	return gaff(p)[0] if p.data.has("sail") and p.data.sail.has("gaff") and p.data.sail.get("cut", "loose") == "loose" else pivot(p) + Vector3(0, float(p.data.get("sail", {}).get("h", 0.0)) * float(p.data.get("up", 0.0)), 0)


## Концы гафеля: у мачты и нок.
static func gaff(p: Build.Piece) -> Array:
	var d := now(p).basis.x
	var h := float(p.data.get("sail", {}).get("h", 0.0)) * float(p.data.get("up", 0.0))
	var o := pivot(p) + d * 0.10 + Vector3(0, p.size.y * 0.5, 0)
	return [o + Vector3(0, h * 0.70 + 0.06, 0), o + d * p.size.x * 0.70 + Vector3(0, h + 0.10, 0)]


## Брасы верхних рей ведут не к борту, а к соседней мачте и по ней вниз: так они не режут ванты и паруса.
func _led(s: Build.Piece, hi: Vector3) -> Array:
	var tier := int(s.data.get("tier", 0))
	if s.fix != "yard" or tier < 1 or not s.data.has("room"):
		return []
	var own := tackle.frame(mast_of(s))
	if own.is_empty():
		return []
	var to: Build.Piece = null
	for m in _masts:
		# Сперва мачта позади, а у последней - та, что впереди.
		if m == own.m or m.data.get("step", "") == "bow" or m.data.get("keel", -1) != own.m.data.get("keel", -2):
			continue
		var d := float(m.data.x) - float(own.x)
		var b := INF if to == null else float(to.data.x) - float(own.x)
		if to == null or (d < 0.0) != (b < 0.0) and d < 0.0 or (d < 0.0) == (b < 0.0) and absf(d) < absf(b):
			to = m
	var f := tackle.frame(to)
	if f.is_empty():
		return []
	var e := 1.0 if (hi - (f.foot as Vector3)).dot(f.side) >= 0.0 else -1.0
	var q: Array = f.parts
	var y := to.size.x - 0.6 if q.is_empty() else float(q[1]) - 0.6 if tier == 1 else float(q[3]) - 0.5 if float(q[3]) > 0.0 else to.size.x - 0.8
	var way := signf(float(own.x) - float(f.x))
	var at := Tackle.on(f, y, (float(f.th) * 0.5 + 0.06) * way, 0.14 * e)
	var low := tackle.pin(f, e)
	if not q.is_empty() and y > float(q[1]) + 0.2:
		return [[[[hi, at, Tackle.on(f, float(q[1]) - 0.35, 0.0, (float(f.th) * 0.5 + 0.15) * e), low], 0.028]], [hi, at], [low]]
	return [[[[hi, at, low], 0.028]], [hi, at], [low]]


var _floors: Dictionary = {}  # пролёты палуб: [киль, от, до, высота]
var _deep: Dictionary = {}  # [шпангоут, борт] -> насколько палуба ниже кромки борта
var _mounts: Array = []  # куда канаты приходят: [вид, место]; кладутся сами, вместе с канатами
var _slots: Dictionary = {}  # сколько канатов уже пришло на эту планку


## Крепление на борту над шпангоутом: у малых судов - низкий поручень поверх планширя, у больших - планка изнутри.
## {block - блок на поручне, over - где конец перегибается внутрь, pin - нагель с бухтой}.
func _rail(q: Build.Piece, lo: Vector3) -> Dictionary:
	var e := 1.0 if (q.xf.affine_inverse() * lo).z >= 0.0 else -1.0
	var top := float(q.data.top[1 if e > 0.0 else 0])
	var at := q.xf * Vector3(0, top - q.size.y * 0.5 + 0.10, Shaped.breadth(q.data, top) * e)
	var out := (q.xf.basis.z * e).normalized()
	var up := q.xf.basis.y.normalized()
	var x := q.xf.basis.x.normalized()
	var key := [q.data.get("rid", 0), e]
	var n := int(_slots.get(key, 0))
	_slots[key] = n + 1
	# Планку вешают изнутри на высокий фальшборт; где палуба почти вровень с бортом, нагели стоят поверху.
	var deep: float = _deep.get(key, -1.0)
	if deep < 0.0:
		deep = 9.0
		for k: Array in _floors:
			if k[0] == int(q.data.get("keel", 0)) and float(q.data.x) > k[1] - 0.1 and float(q.data.x) < k[2] + 0.1 and k[3] < top + 0.05:
				deep = minf(deep, maxf(0.0, top - k[3]))
		_deep[key] = deep
	var big := float(q.data.w) > 2.8 and deep > 0.62
	var k := 0.5 if float(q.data.w) < 1.2 else 1.0  # на лодке и снасть лодочная
	if n == 0:
		_mounts.append(["pinrail", Transform3D(Basis(x, up, x.cross(up)) * Basis.from_scale(Vector3.ONE * k), at - out * 0.23 - up * 0.58 if big else at)])
	at += x * [0.17, -0.17, 0.0][n % 3] * k  # мимо головы шпангоута
	return {"block": at + up * (0.10 if big else 0.34 * k), "over": at - out * 0.22 * k + up * 0.05, "pin": at - out * 0.27 * k - up * (0.34 if big else minf(0.22, deep) * k)}


## Нагель на кофель-планке за мачтой. o - ось мачты на высоте рея, lo - где канат привязали к палубе.
func _fife(s: Build.Piece, o: Vector3, lo: Vector3) -> Vector3:
	var side := s.xf.basis.x if s.fix == "yard" else s.xf.basis.x.cross(Vector3.UP)
	side = (side * Vector3(1, 0, 1)).normalized()
	var aft := side.cross(Vector3.UP)
	if aft.dot(lo - o) < 0.0:
		aft = -aft
	var k := 0.55 if s.size.x < 3.0 else 1.0
	var at := Vector3(o.x, lo.y - 0.03, o.z) + aft * 0.62 * k
	var key := ["fife", (at * 2.0).round()]
	var n := int(_slots.get(key, 0))
	_slots[key] = n + 1
	if n == 0:
		_mounts.append(["fife", Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)) * Basis.from_scale(Vector3.ONE * k), at)])
	return at + side * [0.12, -0.12, 0.34, -0.34][n % 4] * k + Vector3(0, 0.62 * k, 0)


const THIN := 170.0  # дальше канат тоньше точки на экране, а рисовать его стоило бы как парус
const MOUNTS: Array[String] = ["pinrail", "fife", "cleat"]

var _laid := false
var _main := 0  # сколько ниток стоячих видно издали: они лежат первыми
var _slice: Dictionary = {}  # рея, гик или штаг -> [с какой нитки главные, с какой мелкие, с какого блока, метка]
var _live := []  # [главных ходовых ниток, всего, стоячих блоков]


func _nodes() -> void:
	for id in MOUNTS:
		var n := G.many()
		n.multimesh = MultiMesh.new()
		n.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		n.multimesh.mesh = _mount(id)
		n.material_override = G.mat("solid")
		Shade.cast(n, false)
		Shaped.ranged(n, 0.0, THIN)
		add_child(n)
		_holds.append(n)
	# Стоячие нитки, блоки, бухты, ходовые нитки.
	for i in 4:
		var n := G.many()
		n.multimesh = MultiMesh.new()
		n.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		n.multimesh.use_colors = true
		n.multimesh.mesh = [_mesh_of("tube"), _mount("block"), coil(), _mesh_of("tube")][i]
		n.material_override = G.mat("multi:built")
		Shade.cast(n, i == 0)
		Shaped.ranged(n, 0.0, THIN)
		add_child(n)
		_ropes.append(n)


static func _thread(a: Vector3, b: Vector3, w: float) -> Transform3D:
	var x := b - a
	var len := maxf(x.length(), 0.01)
	x /= len
	var z := x.cross(Vector3.UP if absf(x.y) < 0.95 else Vector3.RIGHT).normalized()
	return Transform3D(Basis(x * len, z.cross(x) * w, z * w), (a + b) * 0.5)


static func _room_for(m: MultiMesh, n: int) -> void:
	if m.instance_count != n:
		m.visible_instance_count = -1
		m.instance_count = n


const KNOB := Basis(Vector3(0.62, 0, 0), Vector3(0, 0.62, 0), Vector3(0, 0, 0.62))


## Разложить все снасти: стоячие один раз, ходовым отвести место.
func _string_all() -> void:
	if _ropes.is_empty():
		_nodes()
	_mounts.clear()
	_slots.clear()
	tackle.lay()
	tackle.still.sort_custom(func(a: Array, b: Array) -> bool: return a[4] < b[4])
	_main = tackle.still.filter(func(q: Array) -> bool: return q[4] == 0).size()
	_room_for(_ropes[0].multimesh, tackle.still.size())
	for k in tackle.still.size():
		_ropes[0].multimesh.set_instance_color(k, tackle.still[k][3])
	_slice.clear()
	var a := 0
	var c := 0
	var got := {}
	for p: Build.Piece in tackle.hooks:
		var q := tackle.moves(p)
		got[p] = q
		_slice[p] = [a, 0, c, -1e6]
		a += (q[0] as Array).size()
		c += (q[2] as Array).size()
	var all := a
	for p: Build.Piece in got:
		_slice[p][1] = all
		all += (got[p][1] as Array).size()
	_live = [a, all, tackle.blocks.size()]
	_room_for(_ropes[3].multimesh, all)
	for k in all:
		_ropes[3].multimesh.set_instance_color(k, HEMP)
	var m := _ropes[1].multimesh
	_room_for(m, tackle.blocks.size() + c)
	for k in m.instance_count:
		m.set_instance_color(k, Color.WHITE)
	for k in tackle.blocks.size():
		m.set_instance_transform(k, Transform3D(KNOB, tackle.blocks[k] + Vector3(0, 0.05, 0)))
	m = _ropes[2].multimesh
	_room_for(m, tackle.coils.size())
	for k in tackle.coils.size():
		m.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * 0.8), tackle.coils[k]))
		m.set_instance_color(k, Color.WHITE)
	for i in MOUNTS.size():
		var list := _mounts.filter(func(q: Array) -> bool: return q[0] == MOUNTS[i])
		m = _holds[i].multimesh
		_room_for(m, list.size())
		for k in list.size():
			m.set_instance_transform(k, list[k][1])


static var _mount_of: Dictionary = {}


## Крепления снастей: поручень с нагелями на планшире, кофель-планка у мачты, утка на палубе.
static func _mount(id: String) -> ArrayMesh:
	if _mount_of.has(id):
		return _mount_of[id]
	var s := Shaped.Soup.new()
	var wood := Shaped.RAIL
	# Точёная палочка: точки, толщина в каждой.
	var rod := func(at: Array, r: Array, c: Color, kind := 0.0, sides := 8) -> void:
		var x := ((at[-1] as Vector3) - (at[0] as Vector3)).normalized()
		var u := x.cross(Vector3.BACK if absf(x.z) < 0.9 else Vector3.UP).normalized()
		Shaped.tube(s, PackedVector3Array(at), r.map(func(q: float) -> Vector3: return u * q), r.map(func(q: float) -> Vector3: return x.cross(u) * q), c, kind, sides, 0.9, 0.6)
	# Нагель сквозь планку: ручка сверху, хвост снизу. Узел: три оборота каната вокруг планки.
	var pin := func(x: float, y: float) -> void:
		rod.call([Vector3(x, y - 0.17, 0), Vector3(x, y + 0.05, 0)], [0.014, 0.017], Shaped.HONEY)
		rod.call([Vector3(x, y + 0.04, 0), Vector3(x, y + 0.09, 0), Vector3(x, y + 0.17, 0)], [0.020, 0.033, 0.024], Shaped.HONEY)
	var knot := func(x: float, y: float, r: float) -> void:
		for k: float in [-0.030, 0.0, 0.030]:
			rod.call([Vector3(x + k - 0.015, y, 0), Vector3(x + k + 0.015, y, 0)], [r, r], Shaped.ROPE)
	match id:
		"pinrail":
			for x: float in [-0.29, 0.29]:
				rod.call([Vector3(x, -0.08, 0), Vector3(x, 0.02, 0), Vector3(x, 0.12, 0), Vector3(x, 0.25, 0)], [0.050, 0.044, 0.030, 0.040], wood, 19.0)
			rod.call([Vector3(-0.38, 0.24, 0), Vector3(0, 0.25, 0), Vector3(0.38, 0.24, 0)], [0.036, 0.042, 0.036], wood, 12.0)
			for x: float in [-0.17, 0.0, 0.17]:
				knot.call(x, 0.246, 0.056)
		"fife":
			for x: float in [-0.44, 0.44]:
				rod.call([Vector3(x, 0, 0), Vector3(x, 0.10, 0), Vector3(x, 0.50, 0), Vector3(x, 0.62, 0), Vector3(x, 0.74, 0)], [0.070, 0.050, 0.046, 0.062, 0.040], wood, 19.0)
			rod.call([Vector3(-0.56, 0.60, 0), Vector3(0, 0.61, 0), Vector3(0.56, 0.60, 0)], [0.048, 0.054, 0.048], wood, 12.0)
			for x: float in [-0.34, -0.12, 0.12, 0.34]:
				pin.call(x, 0.62)
		"block":
			# Блок: их на корабле под две сотни, поэтому полсотни граней - щека, тёмный строп и дужка.
			Shaped.tube(s, PackedVector3Array([Vector3(0, -0.15, 0), Vector3(0, -0.02, 0), Vector3(0, 0.11, 0)]), [Vector3(0.050, 0, 0), Vector3(0.105, 0, 0), Vector3(0.050, 0, 0)], [Vector3(0, 0, 0.038), Vector3(0, 0, 0.074), Vector3(0, 0, 0.036)], Shaped.HONEY, 0.0, 6, 1.0, 0.0)
			Shaped.tube(s, PackedVector3Array([Vector3(0, -0.13, 0), Vector3(0, 0.17, 0)]), [Vector3(0.100, 0, 0), Vector3(0.058, 0, 0)], [Vector3(0, 0, 0.020), Vector3(0, 0, 0.020)], Color("6a4630"), 0.0, 4, 0.8, 0.0)
		"cleat":
			rod.call([Vector3(0, -0.01, 0), Vector3(0, 0.08, 0)], [0.052, 0.036], wood)
			rod.call([Vector3(-0.17, 0.125, 0), Vector3(-0.06, 0.090, 0), Vector3(0.06, 0.090, 0), Vector3(0.17, 0.125, 0)], [0.018, 0.032, 0.032, 0.018], wood, 12.0)
			knot.call(0.0, 0.09, 0.050)
	_mount_of[id] = Shaped.stepped(s)
	return _mount_of[id]


## Ходовые снасти переложить, только когда их рея повернулась или поднялась; стоячие - когда судно стало заметно дальше: издали канат
## толще, иначе он тоньше точки на экране и рассыпается пунктиром. Блоков, бухт и мелких снастей оттуда не видно вовсе.
func _strings(away := _away) -> void:
	_away = away
	# Порог с запасом: на самой границе канаты не мигают.
	var slack := 0.92 if _fat > 1.0 else 1.0
	var fat := 1.0 if away < 20.0 * slack else 1.5 if away < 34.0 * slack else 2.3 if away < 60.0 * slack else 3.4
	if _laid and fat == _fat:
		_shift()
		return
	if not _laid:
		_laid = true
		_string_all()
	_fat = fat
	var m := _ropes[0].multimesh
	for k in tackle.still.size():
		var q: Array = tackle.still[k]
		m.set_instance_transform(k, _thread(q[0], q[1], float(q[2]) * fat))
	# Мелочь с полусотни метров тоньше точки.
	m.visible_instance_count = _main if fat > 2.0 else -1
	_ropes[3].multimesh.visible_instance_count = int(_live[0]) if fat > 2.0 else -1
	for n: MultiMeshInstance3D in [_ropes[1], _ropes[2]] + _holds:
		n.visible = fat < 2.0
	for p: Build.Piece in _slice:
		_slice[p][3] = -1e6
	_shift()


func _shift() -> void:
	for p: Build.Piece in _slice:
		var e: Array = _slice[p]
		var g := float(p.data.get("turn", 0.0)) * 3.1 + float(p.data.get("up", 0.0)) * 5.3
		var low: Variant = tackle.hooks[p].get("low")
		if low != null:
			g += float(low.data.get("turn", 0.0)) * 2.7
		if absf(g - float(e[3])) < 0.004:
			continue
		e[3] = g
		var q := tackle.moves(p)
		var m := _ropes[3].multimesh
		for i in 2 if _fat < 2.0 else 1:
			var at: int = e[i]
			for r: Array in q[i]:
				m.set_instance_transform(at, _thread(r[0], r[1], float(r[2]) * _fat))
				at += 1
		if _fat < 2.0:
			var at: int = int(_live[2]) + int(e[2])
			for v: Vector3 in q[2]:
				_ropes[1].multimesh.set_instance_transform(at, Transform3D(KNOB, v))
				at += 1


## Косой парус на штаге: галсовый угол у бушприта, верх под мачтой, шкотовый ходит под ветер.
func jib(p: Build.Piece) -> Dictionary:
	var a := end(p, "a")
	var b := end(p, "b")
	if a.y > b.y:
		var t := a
		a = b
		b = t
	var tack := a.lerp(b, 0.06)
	var luff := (b - a) * 0.84
	var aft := (luff * Vector3(1, 0, 1))
	var foot := aft * float(p.data.get("fw", 0.92))
	foot = foot.rotated(Vector3.UP, float(p.data.get("turn", 0.0))) + Vector3(0, luff.y * 0.10, 0)
	return {"tack": tack, "luff": luff, "foot": foot, "area": luff.cross(foot).length() * 0.5}


func _pose_jib(p: Build.Piece, n: MeshInstance3D) -> void:
	var up := float(p.data.get("up", 0.0))
	n.visible = p.data.has("sail")
	if not n.visible:
		return
	var j := jib(p)
	var luff: Vector3 = j.luff * maxf(up, 0.05)
	var foot: Vector3 = j.foot * maxf(up, 0.10)
	var out := foot.cross(luff).normalized()
	var blow := float(p.data.get("blow", 0.0))
	n.transform = Transform3D(Basis(foot, luff, out * (blow if absf(blow) > 0.02 else 0.02)), j.tack)


var _back_pace := 0.0  # как быстро люди выбирают шкот
var _back_bow := true  # стаксель или гик
var _back_at := -10000
var _in := 0.0  # насколько выбран гика-шкот сверх обычного: повернули - отдадут, как было


var _ease := 0.0  # насколько растравлены шкоты: 1 - паруса полощут и не тянут
var _slack_at := -10000


## Растравить шкоты, пока это повторяют: на шестах, в дрейфе. Записанного натяжения не трогает, перестали звать - выберут, как было.
func slack() -> void:
	_slack_at = Time.get_ticks_msec()


func has_boom() -> bool:
	return spars.any(func(p: Build.Piece) -> bool: return p.fix == "boom" and p.data.has("sail"))


## Есть ли чем развернуться без хода: стаксель или гик с парусом.
func can_back() -> bool:
	return has_boom() or lines.any(func(l: Build.Piece) -> bool: return l.data.role == "stay" and l.data.has("sail"))


## Выбирают шкот: стаксель выносят на ветер или гик подтягивают к середине. pace - сколько рук тянет, 0 - ещё идут. Отдаёт, где снасть
## приходит на палубу, в осях судна; пусто - тянуть нечего.
func back(bow: bool, pace: float) -> Array:
	_back_bow = bow
	_back_pace = pace
	_back_at = Time.get_ticks_msec()
	var dt := get_process_delta_time()
	var w := _wind()
	if bow:
		for l in lines:
			if l.data.role != "stay" or not l.data.has("sail"):
				continue
			if pace > 0.0:
				l.data.up = move_toward(float(l.data.get("up", 0.0)), 1.0, 0.25 * dt * pace)  # убран - сперва поднимут
			var h: Dictionary = tackle.hooks.get(l, {})
			for e: float in [-1.0, 1.0]:
				if h.has(["sheet", e]) and signf((h[["sheet", e]] as Vector3).x) != signf(w.x):
					return [h[["sheet", e]]]
		return []
	for p in spars:
		if p.fix == "boom" and p.data.has("sail"):
			if pace > 0.0:
				p.data.up = move_toward(float(p.data.get("up", 0.0)), 1.0, 0.25 * dt * pace)
				_in = move_toward(_in, 1.0, 0.9 * dt * pace)
			var at := now(p) * Vector3(p.size.x * 0.40, 0, 0)
			return [Vector3(at.x * 0.5, 1.0, at.z)]
	return []


func _backed() -> bool:
	return Time.get_ticks_msec() - _back_at < 600


func _swing_jib(p: Build.Piece, w: Vector3, dt: float) -> void:
	var j := jib(p)
	var rest := ((j.luff as Vector3) * Vector3(1, 0, 1)).normalized()
	var lee := (w * Vector3(1, 0, 1)).normalized()
	var a := rest.signed_angle_to(lee, Vector3.UP)
	var lim := lerpf(float(p.data.get("sheet", 0.45)), 2.4, _ease)
	if _backed() and _back_bow:
		# Угол паруса тянут за наветренный шкот, против ветра: идёт он ровно с той скоростью, с какой выбирают люди.
		p.data.turn = move_toward(float(p.data.get("turn", 0.0)), clampf(rest.signed_angle_to(-lee, Vector3.UP), -0.8, 0.8), dt * 0.35 * _back_pace)
	else:
		p.data.turn = move_toward(float(p.data.get("turn", 0.0)), clampf(a, -lim, lim), dt * 1.6)
	var n := (j.foot as Vector3).cross(j.luff).normalized()
	var push := w.dot(n)
	p.data.blow = lerpf(float(p.data.get("blow", 0.0)), clampf(absf(push) * 0.16, 0.0, 1.0) * 0.8 * signf(push) * (1.0 - _ease) + 0.22 * sin(_flap * 11.0 + j.tack.z) * _ease, 1.0 - exp(-dt * lerpf(4.0, 12.0, _ease)))


static func _stretch(n: MeshInstance3D, a: Vector3, b: Vector3, w: float) -> void:
	var x := b - a
	var len := maxf(x.length(), 0.01)
	x /= len
	var z := x.cross(Vector3.UP if absf(x.y) < 0.95 else Vector3.RIGHT).normalized()
	n.transform = Transform3D(Basis(x * len, z.cross(x) * w, z * w), (a + b) * 0.5)


func _pose_spar(p: Build.Piece, blow: float) -> void:
	var v: Array = _views[p]
	var t := now(p)
	(v[0] as MeshInstance3D).transform = Transform3D(t.basis * Basis.from_scale(p.size), t.origin)
	var on := p.data.has("sail")
	var up := float(p.data.get("up", 0.0))
	v[1].visible = on and up > 0.03
	v[2].visible = on and up < 0.97
	if not on:
		return
	var h := float(p.data.sail.h)
	var L := p.size.x
	var d := t.basis.x
	var out := d.cross(Vector3.UP).normalized()
	var r := 0.10 + 0.20 * (1.0 - up)
	if p.fix == "yard":
		var mast := mast_of(p)
		if mast and upright(mast):
			# Встречный ветер прижимает парус к мачте, но не сквозь неё.
			var gap := ((mast.xf.origin - t.origin) * Vector3(1, 0, 1)).dot(out)
			if gap * blow > 0.0:
				blow = signf(blow) * minf(absf(blow), maxf(0.02, absf(gap) - maxf(mast.size.y, mast.size.z) * 0.56 - 0.02))
		(v[1] as MeshInstance3D).transform = Transform3D(Basis(d * L * 0.92, Vector3.UP * h * up, out * blow), t.origin - Vector3(0, p.size.y * 0.5, 0))
		_stretch(v[2], t * Vector3(-L * 0.44, -0.07, 0), t * Vector3(L * 0.44, -0.07, 0), r)
	elif p.data.sail.get("cut", "loose") != "loose":
		# Латинский и люгерный: гика нет, полотно висит на косом рее, который пересекает мачту сбоку.
		var q := oblique(p, blow)
		(v[1] as MeshInstance3D).transform = q.sail
		_stretch(v[0], q.a, q.b, q.w)
		_stretch(v[2], q.a, q.b, r + 0.06)
		if v.size() > 3:
			v[3].visible = false
	else:
		(v[1] as MeshInstance3D).transform = Transform3D(Basis(d * L * 0.94, Vector3.UP * h * up, out * blow), pivot(p) + d * 0.10 + Vector3(0, p.size.y * 0.5, 0))
		_stretch(v[2], t * Vector3(-L * 0.42, 0.12, 0), t * Vector3(L * 0.44, 0.12, 0), r)
		if v.size() > 3:
			# Гафель держит верх паруса и поднимается вместе с ним.
			var o := pivot(p) + d * 0.10 + Vector3(0, p.size.y * 0.5, 0)
			_stretch(v[3], o + Vector3.UP * h * up * 0.70 + Vector3(0, 0.06, 0), o + d * L * 0.70 + Vector3.UP * h * up + Vector3(0, 0.10, 0), 0.09 + L * 0.007)
		if p.data.sail.has("cut"):
			# Трисель без гика: полотно подбирают к гафелю.
			v[0].visible = false
			var g := gaff(p)
			_stretch(v[2], g[0], g[1], r)


const SLOPE: Dictionary = {"lateen": [0.0, 0.86], "lug": [0.62, 0.92], "sprit": [0.10, 0.74]}  # косой рей: насколько поднят его передний конец и где задний

## Место косого паруса и его рея: {sail, a, b - концы рея, w - толщина}. Передняя часть полотна - впереди мачты.
static func oblique(p: Build.Piece, blow: float) -> Dictionary:
	return oblique_at(p, pivot(p), now(p).basis.x, float(p.data.get("up", 0.0)), blow)


static func oblique_at(p: Build.Piece, from: Vector3, d: Vector3, up: float, blow: float) -> Dictionary:
	var out := d.cross(Vector3.UP).normalized()
	var ahead := 0.34 if p.data.sail.cut == "lateen" else 0.27
	var L := p.size.x / (0.99 - ahead)  # гик меряют от мачты, а парус начинается ещё впереди неё
	var h := float(p.data.sail.h)
	var o := from - d * L * ahead + out * (float(p.data.get("off", 0.16)) + 0.10) + Vector3(0, p.size.y * 0.5, 0)
	var k: Array = SLOPE[p.data.sail.cut]
	if p.data.sail.cut == "sprit":
		# Шпринтов упирается в мачту внизу и распирает парус в дальний верхний угол; сам парус пришнурован к мачте.
		L = p.size.x
		o = from + d * 0.10 + Vector3(0, p.size.y * 0.5, 0)
	# Рей опускают вместе с парусом: убранный лежит над палубой вдоль судна.
	var a := o + Vector3.UP * h * float(k[0]) * up + d * L * (0.06 if p.data.sail.cut == "lug" else -0.02)
	var b := o + Vector3.UP * h * maxf(up, 0.06) * 1.02 + d * L * float(k[1])
	return {"sail": Transform3D(Basis(d * L, Vector3.UP * h * up, out * blow), o), "a": a, "b": b + (b - a).normalized() * 0.25, "w": 0.11 + L * 0.009}


## Полотнища: ткань с изгибом, который растягивается по z - насколько надул ветер.
static func _mesh_of(kind: String) -> ArrayMesh:
	var had: Variant = G.peek(_meshes, kind)
	if had != null:
		return had
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var thin := PackedInt32Array()  # полотно пореже, для взгляда поодаль
	if kind == "tube":
		for e in 2:
			for i in 7:
				var a := i * TAU / 6.0
				v.append(Vector3(e - 0.5, cos(a) * 0.5, sin(a) * 0.5))
				n.append(Vector3(0, cos(a), sin(a)))
				c.append(Color(1.0, 1.0, 1.0, 0.6))
				uv.append(Vector2.ZERO)
		for i in 6:
			idx.append_array([i, i + 7, i + 1, i + 1, i + 7, i + 8])
	elif kind in ["mast", "spar"]:
		# Рангоут - пластилиновая колбаска единичной длины: к концам тоньше, у мачты ещё и тёмные бугели.
		var form := [[-0.5, 0.0], [-0.5, 0.36], [-0.494, 0.46], [-0.2, 0.52], [0.0, 0.54], [0.2, 0.52], [0.494, 0.46], [0.5, 0.36], [0.5, 0.0]]
		if kind == "spar":
			form = [[-0.5, 0.0], [-0.5, 0.18], [-0.488, 0.27], [-0.3, 0.44], [-0.1, 0.55], [0.1, 0.55], [0.3, 0.44], [0.488, 0.27], [0.5, 0.18], [0.5, 0.0]]
		var ring := func(rows: Array, col: Color, k: float) -> void:
			var from := v.size()
			for i in rows.size():
				for g in 13:
					var w := g * TAU / 12.0
					v.append(Vector3(rows[i][0], cos(w) * rows[i][1], sin(w) * rows[i][1]))
					var e: float = -1.5 if i < 2 else 1.5 if i >= rows.size() - 2 else 0.0
					n.append(Vector3(e, cos(w), sin(w)).normalized())
					c.append(Color(col.r, col.g, col.b, 0.62))
					uv.append(Vector2(k, 0.0))
			for i in rows.size() - 1:
				for g in 12:
					var a := from + i * 13 + g
					idx.append_array([a, a + 13, a + 1, a + 1, a + 13, a + 14])
		ring.call(form, Shaped.HONEY if kind == "mast" else Shaped.OAK, 12.0)
		if kind == "mast":
			for x: float in [-0.30, -0.14, 0.02, 0.18]:
				ring.call([[x - 0.0075, 0.42], [x - 0.0070, 0.56], [x - 0.0045, 0.62], [x + 0.0045, 0.62], [x + 0.0070, 0.56], [x + 0.0075, 0.42]], Color("6a4630"), 0.0)
	elif kind == "furl":
		# Убранный парус - пухлый валик, перехваченный верёвками.
		for e in 9:
			for i in 7:
				var a := i * TAU / 6.0
				var fat := 0.30 if e in [0, 8] else 0.56 if e % 2 else 0.40
				v.append(Vector3(e / 8.0 - 0.5, cos(a) * fat, sin(a) * fat))
				n.append(Vector3(-0.35 if e in [0, 8] else 0.0, cos(a), sin(a)).normalized())
				c.append(Color(0.93, 0.905, 0.855, 0.60 if e % 2 else 0.34))
				uv.append(Vector2.ZERO)
		for e in 8:
			for i in 6:
				var o := e * 7 + i
				idx.append_array([o, o + 7, o + 1, o + 1, o + 7, o + 8])
	else:
		# Полотнище из пяти сшитых полос: полоса пухлая, на швах мягкая тень. Нормали считаются из самого изгиба.
		const N := 8
		const P := 7  # полос
		const K := 3  # граней на полосу
		const M := P * K
		var at := func(s: float, t: float) -> Vector3:
			var belly := sin(PI * s) * sin(PI * minf(0.12 + t * 0.88, 1.0))
			var q := Vector3(s - 0.5, -t, belly)
			if kind == "slant":
				return Vector3(s * (1.0 - t), t, sin(PI * s) * (1.0 - t) * (0.35 + 0.65 * minf(1.0, t * 3.0 + 0.3)))
			if kind == "gaff":
				# Четырёхугольник: у мачты ниже, к концу гафеля выше, задняя шкаторина чуть внутрь.
				return Vector3(s * lerpf(1.0, 0.74, t), t * (0.70 + 0.30 * s), belly * 0.8)
			if kind == "lateen":
				# Треугольник под длинным косым реем: от галса у носа вверх к ноку за мачтой.
				return Vector3(s * (1.0 - 0.14 * t), t * s, sin(PI * s) * sin(PI * minf(0.15 + t * 0.85, 1.0)) * 0.8)
			if kind == "lug":
				return Vector3(lerpf(s, 0.06 + s * 0.86, t), t * (0.62 + 0.38 * s), belly * 0.8)
			if kind == "course":
				q.x *= (0.98 + 0.08 * t) * (1.0 - 0.05 * sin(PI * t))
				q.y += 0.10 * sin(PI * s) * smoothstep(0.55, 1.0, t)
				return q
			if kind == "topsail":
				# Марсель: шкоты тянут низ до ноков нижней реи, а нижняя кромка дугой обходит марс.
				q.x *= (1.0 + 0.36 * t) * (1.0 - 0.06 * sin(PI * t))
				q.y += 0.20 * sin(PI * s) * smoothstep(0.45, 1.0, t)
				return q
			if kind == "square":
				# Низ шире верха, боковые шкаторины чуть внутрь, пузо ближе к низу.
				q.x *= (0.90 + 0.20 * t) * (1.0 - 0.07 * sin(PI * t))
			# Нижняя кромка дугой.
			q.y += (0.09 if kind == "square" else 0.07) * sin(PI * s) * smoothstep(0.7, 1.0, t)
			return q
		# Сетка растягивается под рей: по ширине метров на шесть, по высоте на четыре, пузо - метра полтора.
		var real := Vector3(6.0, 4.0, 1.1)
		for side: float in [1.0, -1.0]:
			var base := v.size()
			for j in N + 1:
				for i in M + 1:
					var s := float(i) / M
					var t := float(j) / N
					var q: Vector3 = at.call(s, t)
					var dx: Vector3 = (at.call(minf(s + 0.02, 1.0), t) - at.call(maxf(s - 0.02, 0.0), t)) * real
					var dy: Vector3 = (at.call(s, minf(t + 0.02, 1.0)) - at.call(s, maxf(t - 0.02, 0.0))) * real
					if dx.length_squared() < 1e-6:
						dx = Vector3.RIGHT
					var nn := dx.cross(dy).normalized()
					if nn.z < 0.0:
						nn = -nn
					# Каждая полоса полотна чуть надута сама по себе, на шве складка.
					var u := fmod(s * P, 1.0)
					var seam: bool = i % K == 0
					nn = ((nn + Vector3(0, 0, 0.12) + dx.normalized() * (0.0 if seam else (u - 0.5) * 0.9)) * side + Vector3(0, 0.12, 0)).normalized()
					q.z += 0.0 if seam else 0.022
					v.append(q)
					# Растяжение под рей снимает шейдер (kind 15, дробь 0.2 - парус, а не пальма): нормаль верна и у тугого, и у обвисшего паруса.
					n.append((nn * real).normalized())
					var edge: bool = i == 0 or i == M or j == 0 or j == N
					var strip := 0.955 + 0.045 * fmod(floorf(minf(s * P, P - 0.01)) * 0.618, 1.0)
					c.append(Color(0.96 * strip, 0.945 * strip, 0.92 * strip, (0.66 if edge else 0.70 if seam else 0.92) * (0.82 + 0.18 * smoothstep(0.0, 0.25, t))))
					uv.append(Vector2(15.2, clampf(q.z, 0.0, 1.0) * 0.8))
			for j in N:
				for i in M:
					var a := base + j * (M + 1) + i
					var quad := [a, a + 1, a + M + 2, a, a + M + 2, a + M + 1]
					if (side < 0.0) != (kind in ["slant", "gaff", "lateen", "lug"]):
						quad.reverse()
					idx.append_array(quad)
					if j % 2 == 0:
						# Поодаль строк вдвое меньше. Лицо и изнанка лежат в одних точках, и общий упрощатель их путал: грань вставала
						# наизнанку, и на светлом парусе темнел лоскут с резким краем.
						var b := a + (M + 1) * 2
						var two := [a, a + 1, b + 1, a, b + 1, b]
						if (side < 0.0) != (kind in ["slant", "gaff", "lateen", "lug"]):
							two.reverse()
						thin.append_array(two)
		var cloth_ := idx.size()
		# Ликтрос: по кромкам толстый канат.
		var hem := []
		for j in N + 1:
			hem.append(at.call(0.0, float(j) / N))
		for i in range(1, 11):
			if kind in ["square", "course", "topsail", ""]:
				hem.append(at.call(i / 10.0, 1.0))
		if kind in ["slant", "gaff", "lateen", "lug"]:
			hem.reverse()
			for i in range(1, 11):
				hem.append(at.call(i / 10.0, 0.0))
			for j in range(1, N + 1):
				hem.append(at.call(1.0, float(j) / N))
		else:
			for j in range(N - 1, -1, -1):
				hem.append(at.call(1.0, float(j) / N))
		var from := v.size()
		for i in hem.size():
			var x: Vector3 = (((hem[mini(i + 1, hem.size() - 1)] as Vector3) - hem[maxi(i - 1, 0)]) * real).normalized()
			var o: Vector3 = x.cross(Vector3.BACK).normalized()
			for g in 6:
				var w := g * TAU / 5.0
				var r: Vector3 = (o * cos(w) + Vector3.BACK * sin(w)) * 0.055
				v.append((hem[i] as Vector3) + r / real)
				n.append((r * real).normalized())
				c.append(Color(0.80, 0.745, 0.63, 0.5))
				uv.append(Vector2(15.2, clampf((hem[i] as Vector3).z, 0.0, 1.0) * 0.8))
		# Риф-банты с риф-сезнями: по ним видно, на сколько можно убавить парус.
		for t0: float in {"course": [0.15, 0.29], "topsail": [0.13, 0.25, 0.37], "square": [0.17], "gaff": [0.13, 0.25], "lug": [0.15, 0.28]}.get(kind, []):
			var skew: float = 0.0 if kind in ["course", "topsail", "square"] else 1.0
			for side: float in [1.0, -1.0]:
				var strip := func(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col: Color) -> void:
					var n0 := v.size()
					for q: Vector3 in [p0, p1, p2, p3]:
						v.append(q + Vector3(0, 0, 0.034 * side))
						n.append((Vector3(0, 0.12, 1.0 * side) * real).normalized())
						c.append(col)
						uv.append(Vector2(15.2, clampf(q.z, 0.0, 1.0) * 0.8))
					# Обе стороны видны: полоска тонкая, отсечение ей не нужно.
					idx.append_array([n0, n0 + 1, n0 + 2, n0, n0 + 2, n0 + 3] if (side > 0.0) == (skew == 0.0) else [n0, n0 + 2, n0 + 1, n0, n0 + 3, n0 + 2])
				for i in 7:
					var s0 := i / 7.0
					var s1 := (i + 1) / 7.0
					strip.call(at.call(s0, t0), at.call(s1, t0), at.call(s1, t0 + 0.018), at.call(s0, t0 + 0.018), Color(0.83, 0.79, 0.70, 0.6))
				# Сезень висит по полотну: прямая полоска тонула в выгнутом парусе, и наружу торчал один бурый обрывок.
				for i in 9:
					var s2 := (i + 0.75) / 9.5
					var from_ := t0 + (0.018 if skew == 0.0 else 0.0)
					for e in 2:
						var p0: Vector3 = at.call(s2, from_ + (0.0375 * e if skew == 0.0 else -0.030 * e))
						var p1: Vector3 = at.call(s2, from_ + (0.0375 * (e + 1) if skew == 0.0 else -0.030 * (e + 1)))
						strip.call(p0 - Vector3(0.0032, 0, 0), p0 + Vector3(0.0032, 0, 0), p1 + Vector3(0.0030, 0, 0), p1 - Vector3(0.0030, 0, 0), Color(0.70, 0.62, 0.48, 0.55))
		for i in hem.size() - 1:
			for g in 5:
				var a := from + i * 6 + g
				idx.append_array([a, a + 1, a + 6, a + 1, a + 7, a + 6])
		thin.append_array(idx.slice(cloth_))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {0.7: thin} if not thin.is_empty() else {})
	return G.keep(_meshes, kind, m)


# --- ход


## Ветер в осях судна.
func _wind() -> Vector3:
	var h := get_parent() as Node3D
	var w := Vehicle.wind_dir() * (2.0 + G.sky.wind * 5.5)
	if h is Vehicle:
		w -= (h as Vehicle).linear_velocity * 0.4  # полный учёт хода не дал бы большому судну разогнаться по ветру
	return h.global_basis.inverse() * w


## Бухта верёвки попроще, одна на все суда. Первый раз за ней ходят к видеосерверу, поэтому заводят её за дощечкой загрузки.
static func coil() -> ArrayMesh:
	return G.once("rope_lean", func() -> Mesh: return Shaped.lean(G.mesh("rope"), 1))


func _process(dt: float) -> void:
	if not unveiled():
		return
	if dirty:
		var fresh := _ropes.is_empty()
		refresh()
		if fresh:
			return
	elif _ropes.is_empty() and not lines.is_empty():
		_strings()
	if spars.is_empty() and crane.pulleys.is_empty() and not lines.any(func(l: Build.Piece) -> bool: return l.data.role == "stay") or G.player == null:
		return
	var here := (get_parent() as Node3D).global_transform * (pivot(spars[0]) if not spars.is_empty() else crane.pulleys[0].xf.origin if not crane.pulleys.is_empty() else lines[0].xf.origin)
	var far := here.distance_squared_to(G.player.global_position)
	if far > 40000.0:
		return
	# Паруса чужих судов поодаль колышутся реже: на глаз то же, а пять судов в порту стоили бы по мачте на кадр.
	_lag += dt
	if _lag < (0.0 if far < 900.0 else 0.045 if far < 8100.0 else 0.12):
		return
	dt = _lag
	_lag = 0.0
	var w := _wind()
	_flap += dt
	_ease = move_toward(_ease, 1.0 if Time.get_ticks_msec() - _slack_at < 700 else 0.0, dt * 0.35)
	if not _backed() or _back_bow:
		_in = move_toward(_in, 0.0, dt * 0.4)
	for p in spars:
		if p.fix == "boom" and p.data.has("sail") and float(p.data.get("up", 0.0)) > 0.05:
			_swing_boom(p, w, dt)
		var d := now(p).basis.x
		var push := w.dot(d.cross(Vector3.UP).normalized())
		var full := clampf(absf(push) * 0.16, 0.0, 1.0) * minf(p.size.x, 9.0) * 0.20
		var loose := 0.05 * sin(_flap * 9.0 + p.size.x) * clampf(2.5 - absf(push), 0.0, 1.0) * clampf(w.length() * 0.3, 0.0, 1.0)
		full = maxf(full * (1.0 - _ease), minf(p.size.x, 9.0) * 0.05 * clampf(w.length(), 0.0, 1.0))  # полотно никогда не висит доской
		loose += minf(p.size.x, 9.0) * 0.05 * sin(_flap * 10.0 + p.size.x) * _ease
		p.data.blow = lerpf(float(p.data.get("blow", 0.0)), full * signf(push + 0.001) + loose, 1.0 - exp(-dt * 4.0))
		_pose_spar(p, float(p.data.blow) if absf(float(p.data.blow)) > 0.02 else 0.02)
	crane.pose(dt)
	for p in lines:
		if p.data.role == "stay":
			if p.data.has("sail"):
				_swing_jib(p, w, dt)
			_pose_jib(p, _views[p][0])
	_strings(sqrt(far))


func _physics_process(dt: float) -> void:
	if not crane.pulleys.is_empty():
		crane.pull(dt)


## Гик сам уходит под ветер, насколько пускает шкот.
func _swing_boom(p: Build.Piece, w: Vector3, dt: float) -> void:
	var rest := (p.xf.basis.x * Vector3(1, 0, 1)).normalized()
	var lee := (w * Vector3(1, 0, 1)).normalized()
	if lee.length() < 0.5:
		return
	var a := rest.signed_angle_to(lee, Vector3.UP)
	var lim := minf(lerpf(lerpf(float(p.data.get("sheet", FREE)), 0.08, _in), FREE, _ease) if has_role(p, "sheet") else FREE, float(_reach.get(p, FREE)))
	var was := float(p.data.get("turn", 0.0))
	# Против ветра гик стоит на той же стороне, пока его не перекинет.
	var goal := clampf(a, -lim, lim) if absf(a) < 2.9 else lim * signf(was + 0.001)
	p.data.turn = move_toward(was, goal, dt * 1.7)
	if signf(was) != signf(float(p.data.turn)) and absf(goal) > 0.5:
		G.snd.any("creak", 3, (get_parent() as Node3D).global_transform * pivot(p), -2.0)


var _trim_at := -1
var _trim := {}  # рея -> лучший поворот
var _trim_wind := Vector3.ZERO
var _trim_all: Array = []


## Что ставят матросы: [ветер, рангоут и штаги, лучший поворот каждого рея]. За один шаг у всей команды он один и тот же.
func trim() -> Array:
	if _trim_at != Engine.get_physics_frames():
		_trim_at = Engine.get_physics_frames()
		_trim_wind = _wind()
		_trim_all = spars + lines.filter(func(l: Build.Piece) -> bool: return l.data.role == "stay")
		_trim.clear()
		for p: Build.Piece in _trim_all:
			if p.fix != "yard" or not p.data.has("sail"):
				continue
			var best := 0.0
			var bf := -INF
			var rest: Vector3 = p.xf.basis.x
			for k in 13:
				var a := -SWING + SWING * k / 6.0
				var n := rest.rotated(Vector3.UP, a).cross(Vector3.UP).normalized()
				var f := _trim_wind.dot(n) * n.dot(Vector3.FORWARD) * bite(true, absf(_trim_wind.dot(n)) / maxf(_trim_wind.length(), 0.01))
				if f > bf:
					bf = f
					best = a
			_trim[p] = best
	return [_trim_wind, _trim_all, _trim]


## Как полотно берёт ветер, что идёт к нему под углом с таким синусом. Прямому нужен угол пошире: на острых он полощет и ложится на
## мачту, зато по ветру тянет сильнее. Косой стоит туго и берёт ветер почти вдоль себя.
static func bite(square: bool, s: float) -> float:
	return 5.6 * smoothstep(0.20, 0.52, s) if square else 4.5 * smoothstep(0.06, 0.24, s)


## Сила ветра на парусах: полотно работает как доска, толкает поперёк себя. Отсюда сами выходят и ход
## боком к ветру, и лавировка косым парусом, и бесполезность прямого против ветра.
func force() -> Array:
	var h := get_parent() as Node3D
	var w := _wind()
	var f := Vector3.ZERO
	var heel := 0.0
	var v := maxf(w.length(), 0.01)
	for p in spars:
		var a := area(p) * float(p.data.get("up", 0.0))
		if a < 0.05:
			continue
		var n := now(p).basis.x.cross(Vector3.UP).normalized()
		var c := w.dot(n)
		var q := n * c * v * a * bite(p.fix == "yard", absf(c) / v)
		if p.fix == "boom" and not has_role(p, "sheet"):
			q *= 0.2  # без шкота полощется
		f += q
		heel += q.x
		p.data.load = absf(c) * v * a * 5.0
	for p in lines:
		if p.data.role != "stay" or not p.data.has("sail"):
			continue
		var j := jib(p)
		var a: float = float(j.area) * float(p.data.get("up", 0.0))
		if a < 0.05:
			continue
		var n := (j.foot as Vector3).cross(Vector3.UP).normalized()
		var c := w.dot(n)
		var q := n * c * v * a * bite(false, absf(c) / v)
		f += q
		heel += q.x
	return [h.global_basis * f * (1.0 - 0.9 * _ease), heel * (1.0 - 0.9 * _ease)]


## Лучшая тяга вперёд, когда ветер дует под таким углом к носу (180 - в корму), а паруса поставлены как надо.
func drive(deg: float, wind := 8.0) -> float:
	var a := deg_to_rad(deg)
	var fw := Vector3(0, 0, -1)
	var w := Vector3(sin(a), 0, cos(a)) * wind  # дует с левого борта, навстречу или вслед
	var sum := 0.0
	var pull_ := func(square: bool, rest: Vector3, lim: float, big: float) -> float:
		var best := 0.0
		for k in 25:
			var d := rest.rotated(Vector3.UP, lerpf(-lim, lim, k / 24.0))
			if not square and d.x < -0.02:
				continue  # гик ходит под ветром
			var n := d.cross(Vector3.UP).normalized()
			var c := w.dot(n)
			best = maxf(best, n.dot(fw) * c * wind * big * bite(square, absf(c) / wind))
		return best
	for p in spars:
		if p.data.has("sail"):
			sum += pull_.call(p.fix == "yard", (p.xf.basis.x * Vector3(1, 0, 1)).normalized(), SWING if p.fix == "yard" else float(_reach.get(p, FREE)), area(p))
	for p in lines:
		if p.data.role == "stay" and p.data.has("sail"):
			var j := jib(p)
			sum += pull_.call(false, -fw, 0.9, float(j.area))
	return sum


# --- руками


var _ball := -1.0


## Дальше стольких метров от середины судна снастей точно нет, с запасом на поднятые реи.
func _girth() -> float:
	if _ball < 0.0:
		var most := 0.0
		for p: Build.Piece in lines + spars + crane.pulleys:
			most = maxf(most, p.xf.origin.length() + p.size.length() * 0.5)
		_ball = most * 1.5 + 8.0
	return _ball


var _spans := {}  # канат -> [конец, конец, середина, полдлины, реи и гики на концах, как те стояли]


## Где идёт канат. Концы двигает только рея или гик: пока они стоят, считать заново нечего, а канатов на судне сотни.
func _span(p: Build.Piece) -> Array:
	var had: Array = _spans.get(p, [])
	if not had.is_empty():
		var i := 0
		for q: Build.Piece in had[4]:
			if had[5][i] != float(q.data.get("turn", 0.0)) or had[5][i + 1] != float(q.data.get("up", 0.0)) or had[5][i + 2] != float(q.data.get("rise", 0.0)):
				i = -1
				break
			i += 3
		if i >= 0:
			return had
	var a := end(p, "a")
	var b := end(p, "b")
	var on: Array[Build.Piece] = []
	var how := PackedFloat64Array()
	for k: String in ["a", "b"]:
		var q: Build.Piece = _by.get(int(p.data[k][0]))
		if q and soft(q):
			on.append(q)
			how.append_array([float(q.data.get("turn", 0.0)), float(q.data.get("up", 0.0)), float(q.data.get("rise", 0.0))])
	if p.data.role == "halyard":
		# Браться за фал удобно у мачты, внизу.
		a = a if a.y < b.y else b
		var o := pivot(spar_of(p))
		b = Vector3(o.x, _top(spar_of(p)), o.z)
	var out := [a, b, (a + b) * 0.5, a.distance_to(b) * 0.5, on, how]
	_spans[p] = out
	return out


## Ближайшая снасть под взглядом: {rig, p, at, d}.
static func look_at_rig(from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var best := {}
	var bd := reach
	for r in hosts:
		if r.dirty or r.spars.is_empty() and r.lines.is_empty() and r.crane.pulleys.is_empty():
			continue
		var inv := (r.get_parent() as Node3D).global_transform.affine_inverse()
		var o := inv * from
		if o.length() > r._girth() + reach:
			continue  # чужое судно на рейде: рукой не достать ни до одной снасти
		var v := inv.basis * dir
		var mid := o + v * reach * 0.5
		var near := reach * 0.5 + 0.5  # половина взгляда и промах, который ещё считается
		for p: Build.Piece in r.lines + r.spars + r.crane.pulleys:
			var a: Vector3
			var b: Vector3
			if p.fix == "line":
				var s := r._span(p)
				if mid.distance_to(s[2]) > near + float(s[3]):
					continue
				a = s[0]
				b = s[1]
			elif p.fix == "pulley":
				a = p.xf.origin
				b = inv * (r.crane.state[p].at as Vector3) if p.data.has("len") else a - Vector3(0, 0.1, 0)
			else:
				var t := now(p)
				a = t * Vector3(-p.size.x * 0.5, 0, 0)
				b = t * Vector3(p.size.x * 0.5, 0, 0)
			var q := Geometry3D.get_closest_points_between_segments(o, o + v * reach, a, b)
			var d := q[0].distance_to(o)
			var gap := q[0].distance_to(q[1])
			if p.fix == "pulley":
				d -= 0.35  # блок важнее каната, который к нему привязан
			if gap < (0.09 + d * 0.025 if p.fix == "line" else 0.17 + d * 0.03 if p.fix == "pulley" else 0.14 + d * 0.02) and d < bd:
				bd = d
				best = {"rig": r, "p": p, "at": q[1], "d": d}
	return best


func hoist(p: Build.Piece, k: float) -> void:
	p.data.up = clampf(float(p.data.get("up", 0.0)) + k, 0.0, 1.0)
	G.snd.any("creak", 3, (get_parent() as Node3D).global_transform * pivot(p), -8.0)


## Потянуть за канат: рея идёт туда, где он становится короче.
func pull(line: Build.Piece, k: float) -> void:
	var p := spar_of(line)
	if p == null:
		return
	G.snd.any("creak", 3, (get_parent() as Node3D).global_transform * pivot(p), -8.0)
	if p.fix == "boom":
		p.data.sheet = clampf(float(p.data.get("sheet", 0.6)) - k, 0.08, FREE)
		return
	var was := float(p.data.get("turn", 0.0))
	p.data.turn = was + 0.03
	var a := end(line, "a").distance_to(end(line, "b"))
	p.data.turn = was - 0.03
	var b := end(line, "a").distance_to(end(line, "b"))
	p.data.turn = clampf(was + k * (1.0 if a < b else -1.0), -SWING, SWING)


func title(p: Build.Piece) -> String:
	if p.fix == "line":
		var s := spar_of(p)
		var name: String = ROLE[p.data.role]
		match str(p.data.role):
			"halyard":
				return name + (Lang.t(": паруса ещё нет") if not s.data.has("sail") else Lang.t(": парус поднят на %d%%") % int(float(s.data.get("up", 0.0)) * 100.0))
			"brace":
				return name + Lang.t(": рея повёрнута на %d°") % int(absf(rad_to_deg(float(s.data.get("turn", 0.0)))))
			"sheet":
				return name + Lang.t(": гик пускает на %d°") % int(rad_to_deg(float(s.data.get("sheet", 0.6))))
			"shroud":
				return name + Lang.t(": держит мачту")
			"fall":
				var m: Build.Piece = crane.master(p)
				return crane.title(m) if m else name
			"stay":
				return name + (Lang.t(": натянут к мачте. Пришнуруй кливер, парусины %d") % ceili(float(jib(p).area) * 0.5) if not p.data.has("sail") else Lang.t(". Кливер %s м², поднят на %d%%") % [G.fmt(jib(p).area), int(float(p.data.get("up", 0.0)) * 100.0)])
			"steer":
				return name + (Lang.t(" из железных тяг") if p.data.get("iron", false) else "")
		return name
	var t := Items.title(p.item)
	if not p.data.has("sail"):
		return t + Lang.t(": пришнуруй парусину, %d шт.") % int(measure(p).n)
	if not has_role(p, "halyard"):
		return t + Lang.t(". Нужен фал: канат от %s до палубы") % (Lang.t("середины реи") if p.fix == "yard" else Lang.t("основания гика"))
	if not has_role(p, "brace" if p.fix == "yard" else "sheet"):
		return t + Lang.t(". Нужен %s: канат от конца до палубы") % (Lang.t("брас") if p.fix == "yard" else Lang.t("шкот"))
	return t + Lang.t(", парус %s м²") % G.fmt(area(p))


## Кнопки для каната, за который можно взяться. from_helm - коротко, с подписью, что именно делаем.
func line_acts(a: Acts, p: Build.Piece) -> void:
	var s := spar_of(p)
	match str(p.data.role):
		"fall":
			var m: Build.Piece = crane.master(p)
			if m and m.data.has("len"):
				crane.options(a, m)
		"stay":
			_stay_acts(a, p)
		"halyard":
			if s.data.has("sail"):
				var up := float(s.data.get("up", 0.0))
				if up < 0.99:
					a.list.append(Acts.act(Lang.t("Поднять парус"), "rope", "take", 0.45, func() -> void:
						hoist(s, 0.17)
						a._tire(1.0), true))
				if up > 0.01:
					a.list.append(Acts.act(Lang.t("Убрать парус"), "sailcloth", "take", 0.4, func() -> void: hoist(s, -0.25), true))
		"brace":
			a.list.append(Acts.act(Lang.t("Тянуть"), "rope", "take", 0.4, func() -> void:
				pull(p, 0.14)
				a._tire(0.7), true))
			a.list.append(Acts.act(Lang.t("Потравить"), "@turn", "take", 0.3, func() -> void: pull(p, -0.14), true))
		"sheet":
			a.list.append(Acts.act(Lang.t("Выбрать шкот"), "rope", "take", 0.4, func() -> void:
				pull(p, 0.12)
				a._tire(0.7), true))
			a.list.append(Acts.act(Lang.t("Потравить"), "@turn", "take", 0.3, func() -> void: pull(p, -0.14), true))


## Кливер: пришнуровать, поднять, подобрать.
func _stay_acts(a: Acts, p: Build.Piece) -> void:
	var b := G.player.bag
	if not p.data.has("sail"):
		if a.hand_id() == "sailcloth":
			var n := ceili(float(jib(p).area) * 0.5)
			a.list.append(Acts.act(Lang.t("Пришнуровать"), "sailcloth", "put", 1.0, func() -> void:
				if b.have("sailcloth") < n:
					G.say(Lang.t("Нужно парусины: %d") % n, "bad")
					return
				b.spend("sailcloth", n)
				p.data.sail = {"n": n}
				p.data.up = 0.0
				dirty = true))
		return
	var up := float(p.data.get("up", 0.0))
	if up < 0.99:
		a.list.append(Acts.act(Lang.t("Поднять кливер"), "rope", "take", 0.45, func() -> void: hoist(p, 0.2), true))
	if up > 0.01:
		a.list.append(Acts.act(Lang.t("Убрать кливер"), "sailcloth", "take", 0.4, func() -> void: hoist(p, -0.25), true))
		a.list.append(Acts.act(Lang.t("Подобрать"), "rope", "take", 0.35, func() -> void: p.data.sheet = clampf(float(p.data.get("sheet", 0.45)) - 0.1, 0.12, 1.2), true))
		a.list.append(Acts.act(Lang.t("Потравить"), "@turn", "take", 0.3, func() -> void: p.data.sheet = clampf(float(p.data.get("sheet", 0.45)) + 0.1, 0.12, 1.2), true))


## За штурвалом под рукой только те канаты, что закреплены рядом.
func helm_acts(a: Acts, at: Vector3) -> void:
	var seen := {}
	for p in lines:
		var s := spar_of(p)
		if s == null or not s.data.has("sail") or foot(p).distance_to(at) > 2.4:
			continue
		var key := "%s%d" % [p.data.role, int(s.data.rid)]
		match str(p.data.role):
			"halyard", "sheet":
				if not seen.has(key):
					line_acts(a, p)
			"brace":
				var side := Lang.t("влево") if foot(p).x < at.x else Lang.t("вправо")
				a.list.append(Acts.act(Lang.t("Брас ") + side, "rope", "", 0.0, func() -> void: pull(p, 0.10), true))
		seen[key] = true


func options(a: Acts, r: Dictionary) -> void:
	var p: Build.Piece = r.p
	var b := G.player.bag
	var id := a.hand_id()
	a.label = title(p)
	if p.fix == "pulley":
		crane.options(a, p)
		return
	if p.fix == "line":
		if id == "brush" and p.data.has("sail") and b.hand().has("c"):
			_paint_sail(a, p)
			return
		line_acts(a, p)
		if id == "" or a.hand_kind() in ["knife", "axe"]:
			a.list.append(Acts.act(Lang.t("Отвязать"), "rope", "take", 0.5, func() -> void:
				b.gain({"id": "rope", "n": int(p.data.get("ropes", 1))}, G.player.eye())
				_remove(p)
				dirty = true))
		return
	if id == "brush" and p.data.has("sail") and b.hand().has("c"):
		_paint_sail(a, p)
		return
	if id == "sailcloth" and not p.data.has("sail"):
		var m := measure(p)
		if float(m.h) < 0.8:
			a.label = Lang.t("Парусу тесно: нужна мачта повыше")
			return
		a.list.append(Acts.act(Lang.t("Пришнуровать"), "sailcloth", "put", 1.0, func() -> void:
			if b.have("sailcloth") < int(m.n):
				G.say(Lang.t("Нужно парусины: %d") % int(m.n), "bad")
				return
			b.spend("sailcloth", int(m.n))
			p.data.sail = {"h": snappedf(float(m.h), 0.01), "n": int(m.n)}
			p.data.up = 0.0
			G.snd.at("place_wood2", G.player.global_position)
			G.game.taught("sail", p.item, G.player.global_position)
			dirty = true))
	elif id == "":
		if p.data.has("sail") and float(p.data.get("up", 0.0)) < 0.05:
			a.list.append(Acts.act(Lang.t("Снять парус"), "sailcloth", "take", 0.8, func() -> void:
				b.gain({"id": "sailcloth", "n": int(p.data.sail.n)}, G.player.eye())
				p.data.erase("sail")
				dirty = true))
		elif not p.data.has("sail"):
			a.list.append(Acts.act(Lang.t("Снять"), "@hand", "take", 0.6, func() -> void:
				b.gain({"id": p.item, "n": 1}, G.player.eye())
				_remove(p)
				dirty = true))
	elif a.hand_kind() == "axe":
		a.list.append(Acts.act(Lang.t("Сломать"), id, "chop", 0.78, func() -> void:
			b.wear_hand()
			G.snd.any("chop", 3, G.player.global_position)
			p.hp -= 30.0
			if p.hp <= 0.0:
				_drop(p), true))


## Парус красят целиком: дороже одной доски.
func _paint_sail(a: Acts, p: Build.Piece) -> void:
	var h := G.player.bag.hand()
	a.list.append(Acts.act(Lang.t("Покрасить парус"), "brush", "put", 0.9, func() -> void:
		if int(h.get("x", 0)) < 4:
			G.say(Lang.t("Краски мало: на парус нужно хотя бы на 4 детали"), "bad")
			return
		p.data.sail.c = str(h.c)
		h.x = int(h.x) - 4
		if h.x <= 0:
			h.erase("c")
			h.erase("x")
		G.player.bag.touch()
		for n: Node in _views.get(p, []):
			n.queue_free()
		_views.erase(p)
		dirty = true))


# --- натянуть канат: первый конец, потом второй


## Деталь и место на ней в её осях.
static func grab(p: Build.Piece, rig: Rig, at_local: Vector3) -> Dictionary:
	var t := now(p) if soft(p) else p.xf
	return {"p": p, "rig": rig, "e": Vector3.ZERO if p.fix == "pulley" else t.affine_inverse() * at_local}


static func tie(a: Dictionary, b: Dictionary) -> String:
	var rig: Rig = a.rig
	if rig != b.rig:
		return Lang.t("Оба конца должны быть на одной постройке")
	if a.p == b.p:
		return Lang.t("Второй конец нужен на другой детали")
	var pa: Vector3 = (now(a.p) if soft(a.p) else (a.p as Build.Piece).xf) * (a.e as Vector3)
	var pb: Vector3 = (now(b.p) if soft(b.p) else (b.p as Build.Piece).xf) * (b.e as Vector3)
	var len := pa.distance_to(pb)
	var need := ceili(len / 5.0)
	if len > 80.0:
		return Lang.t("Слишком далеко для каната")
	if G.player.bag.have("rope") < need:
		return Lang.t("Нужно верёвок: %d") % need
	G.player.bag.spend("rope", need)
	var data := {"a": [rid_of(a.p), a.e.x, a.e.y, a.e.z], "b": [rid_of(b.p), b.e.x, b.e.y, b.e.z], "ropes": need}
	var xf := Transform3D(Basis.IDENTITY, (pa + pb) * 0.5)
	rig.put("line", xf, Vector3(len, 0.04, 0.04), data)
	return ""


## Поставить деталь такелажа туда же, где всё остальное. xf - в осях хозяина.
func put(item: String, xf: Transform3D, size: Vector3, data: Dictionary) -> void:
	var h := get_parent()
	if h is Vehicle:
		(h as Vehicle).attach(item, h.global_transform * xf, size, data)
	else:
		(h as Build).add(item, xf, size, data, true)
	dirty = true
