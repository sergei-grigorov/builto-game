class_name Battery
extends RefCounted
## Пушечные люки и пушки судна: какие люки открыты, у какого люка стоит какая пушка, кто их открывает и накатывает.
## Люк - деталь с data.form = "port": data.open - крышка поднята, data.armed - у него стоит пушка. Окно каюты - та же деталь с data.pane, в счёт не идёт.
## Пушка у люка: data.run - выкачена, дуло за бортом (нет - значит да), data.roll - на сколько метров её откатывают, data.tilt - наклон под высоту люка.
## Крышки и катящиеся пушки рисуются отдельно от борта: приказ двигает их плавно, а сетку судна не перелепливает.

const LID := Vector2(0.85, 0.56)  # размер крышки, под который слеплена её сетка
const ANGLE := 2.15  # на сколько откинута открытая
const LIFT := 1.0  # сколько секунд поднимают крышку
const PUSH := 1.7  # и катят пушку вдвоём; в одиночку дольше
const KICK := 0.28  # отдача
const REAR := 0.62  # до задних катков от середины пушки

var v: Vehicle
var slots: Array[Dictionary]:  # спросить можно и до того, как судно нарисовано
	get:
		_know()
		return _slots
var guns: Array[Build.Piece]:  # все пушки судна, и без люка тоже
	get:
		_know()
		return _guns
var _known := -1  # при каком составе судна разобрались
var _slots: Array[Dictionary] = []  # места: {port, gun, at, out, row, side, todo, hands [[человек, когда был]], fire}
var _guns: Array[Build.Piece] = []
var hot := false  # идёт стрельба: после выстрела заряжают и накатывают снова
var facing := 0.0  # каким бортом бьют: знак x, ноль - ещё не стреляли
var place: Dictionary = {}  # пушка -> [ключ сетки судна, номер в ней]
var _moves: Dictionary = {}  # деталь -> {k - где сейчас (0 закрыто, закатана; 1 открыто, выкачена), to, rate, flat}
var _stale: Array[Build.Piece] = []  # кому пора обновить форму для столкновений
var _lids: MultiMeshInstance3D = null
var _calm := true
var _look := 0.0
var lay: Gunlaying
var _covers := ""  # "open" или "shut": команда ходит от одного палубного люка к другому и ворочает крышки

static var _mesh: ArrayMesh = null


func _init(ship: Vehicle) -> void:
	v = ship
	lay = Gunlaying.new(self)


# --- что есть на судне


## Все пушечные люки судна, без окон.
static func ports(ship: Vehicle) -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	for p in ship.sort("form:port"):
		if not p.data.has("pane"):
			out.append(p)
	return out


## Люки, через которые сейчас захлестнёт волна: крышка поднята.
static func open_ports(ship: Vehicle) -> Array[Build.Piece]:
	return ports(ship).filter(func(p: Build.Piece) -> bool: return p.data.get("open", false))


## Середина люка в осях детали.
static func centre(p: Build.Piece) -> Vector3:
	var e: Array = p.data.e
	var c := Vector3.ZERO
	for i in range(0, e.size(), 3):
		c += Vector3(e[i], e[i + 1], e[i + 2])
	return c * 3.0 / e.size()


## Выкачена ли пушка. У пушек без люка - всегда да.
static func is_out(p: Build.Piece) -> bool:
	return p.data.get("run", true)


const BAY := 2.5  # шире, чем пушка отстоит от своего порта


## Пушки и люки есть, как только судно собрано, а рисуют его, бывает, позже и по частям.
func _know() -> void:
	if _known != v.rev:
		survey()


## Разобраться, какая пушка у какого люка. Зовётся, когда судно перерисовано или изменилось.
func survey() -> void:
	_known = v.rev
	var was := {}
	for q in _slots:
		was[q.port] = q
	_slots = []  # прежний список, может быть, как раз перебирают
	_guns = []
	for p in v.parts:
		if p.item == "cannon" and p.owner_id >= 0:
			_guns.append(p)
	# Сто портов на сто пушек - десять тысяч примерок. Пушка стоит у своего порта не дальше двух с половиной метров: ищем среди соседних.
	var near := {}  # клетка вдоль борта -> [[пушка, где стояла бы, куда смотрит]...]
	for g in _guns:
		var at_ := _rest(g)
		(near.get_or_add(floori(at_.z / BAY), []) as Array).append([g, at_, -g.xf.basis.z])
	for p in ports(v):
		var c := p.xf * centre(p)
		var n := (p.xf.basis.y * Vector3(1, 0, 1)).normalized()
		var q := {"port": p, "gun": null, "at": c, "out": n, "row": int(p.data.row), "side": int(p.data.side), "todo": "", "hands": [], "fire": false}
		var bd := 0.45
		var bay := floori(c.z / BAY)
		var along := n.cross(Vector3.UP)
		for b in range(bay - 1, bay + 2):
			for e: Array in near.get(b, []):
				var d: Vector3 = c - e[1]
				var side := absf(d.dot(along))
				if side < bd and d.dot(n) > 0.2 and d.dot(n) < 2.3 and absf(d.y - 0.17) < 0.55 and (e[2] as Vector3).dot(n) > 0.7:
					bd = side
					q.gun = e[0]
		if was.has(p):
			for k: String in ["todo", "hands", "fire", "then"]:
				if was[p].has(k):
					q[k] = was[p][k]
		_slots.append(q)
	for p: Build.Piece in _moves.keys():
		if not p in v.parts:
			_moves.erase(p)
	lay.forget()


## Где середина пушки стояла бы на палубе, будь она выкачена.
func _rest(g: Build.Piece) -> Vector3:
	return flat(g).origin


func slot_of(p: Build.Piece) -> Dictionary:
	for q in slots:
		if q.port == p or q.gun == p:
			return q
	return {}


## Пушечные палубы снизу вверх: ряды люков.
func rows() -> Array:
	var out := []
	for q in slots:
		if not out.has(q.row):
			out.append(q.row)
	out.sort()
	return out


# --- положение пушки


static func _tip(a: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0, -0.45, REAR)) * Transform3D(Basis(Vector3.RIGHT, a), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0, 0.45, -REAR))


## Место выкаченной пушки без наклона, катками на палубе.
static func flat(g: Build.Piece) -> Transform3D:
	if is_out(g):
		return g.xf * _tip(float(g.data.get("tilt", 0.0))).affine_inverse()
	return g.xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, -float(g.data.get("roll", 0.9))))


## k: 1 - выкачена, 0 - закатана.
static func at(base: Transform3D, g: Build.Piece, k: float) -> Transform3D:
	return base * Transform3D(Basis.IDENTITY, Vector3(0, 0, float(g.data.get("roll", 0.9)) * (1.0 - k))) * _tip(float(g.data.get("tilt", 0.0)) * k)


## Насколько откатывать: дуло за крышкой, но посреди палубы остаётся проход.
func _reach(q: Dictionary) -> float:
	var g: Build.Piece = q.gun
	var o := flat(g).origin
	var deep := ((q.at as Vector3) - o).dot(q.out)  # от борта до середины пушки
	var mouth := -Mate.MOUTH.z - deep  # на сколько дуло торчит за бортом
	var half := absf((q.at as Vector3).dot(q.out))
	return snappedf(clampf(half - deep - g.size.z * 0.5 - 0.40, mouth + 0.14, maxf(mouth + 0.14, 0.95)), 0.01)


# --- движение


## Поднять или опустить крышку.
func lid(p: Build.Piece, open: bool, secs := LIFT) -> void:
	if p.data.get("open", false) == open and not _moves.has(p):
		return
	var k := _now(p, 1.0 if p.data.get("open", false) else 0.0)
	if open:
		p.data.open = true  # вода заливает, едва крышка пошла вверх
	_moves[p] = {"k": k, "to": 1.0 if open else 0.0, "rate": 1.0 / maxf(secs, 0.05)}
	G.snd.any("creak", 3, v.global_transform * p.xf.origin, -6.0)


## Накатить пушку к люку или откатить внутрь.
func roll(p: Build.Piece, out: bool, secs := PUSH) -> void:
	var q := slot_of(p)
	if q.is_empty() or is_out(p) == out and not _moves.has(p):
		return
	if not p.data.has("roll"):
		p.data.roll = _reach(q)
	var k := _now(p, 1.0 if is_out(p) else 0.0)
	_moves[p] = {"k": k, "to": 1.0 if out else 0.0, "rate": 1.0 / maxf(secs, 0.05), "flat": _moves[p].flat if _moves.has(p) else flat(p)}
	G.snd.at("place_wood2", v.global_transform * p.xf.origin, -4.0 if secs > 0.5 else 0.0, 0.7)


func _now(p: Build.Piece, rest: float) -> float:
	return float(_moves[p].k) if _moves.has(p) else rest


func moving(p: Build.Piece) -> bool:
	return _moves.has(p)


## Готова ли пушка этого места стрелять.
func ready(q: Dictionary) -> bool:
	return q.gun != null and is_out(q.gun) and not moving(q.gun) and q.port.data.get("open", false)


func tick(dt: float) -> void:
	lay.tick(dt)
	_look -= dt
	if _look < 0.0:
		_look = 1.0
		_weather()
		if _covers != "" and not Hatch.turn_one(v, _covers == "shut"):
			_covers = ""
	if _moves.is_empty():
		if not _stale.is_empty():
			_settle()
		return
	for p: Build.Piece in _moves.keys():
		var m: Dictionary = _moves[p]
		if p.item == "cannon" and float(m.to) < float(m.k) and float(m.rate) < 2.0 and _in_way(p, m):
			continue
		m.k = move_toward(float(m.k), float(m.to), dt * float(m.rate))
		if p.item == "cannon":
			_draw_gun(p, at(m.flat, p, _ease(m.k)))
		else:
			_draw_lid(p, _ease(m.k))
		if float(m.k) == float(m.to):
			_moves.erase(p)
			if p.item == "cannon":
				p.xf = at(m.flat, p, m.k)
				p.data.run = float(m.k) > 0.5
			else:
				p.data.open = float(m.k) > 0.5
			_stale.append(p)
			_done(p)


static func _ease(k: float) -> float:
	return k * k * (3.0 - 2.0 * k)


## Игрок стоит за откатом: ждут, пока отойдёт.
func _in_way(p: Build.Piece, m: Dictionary) -> bool:
	var P := G.player
	if P == null or P.deck != v:
		return false
	return _track(p, m.flat, v.global_transform.affine_inverse() * P.global_position)


## Попадёт ли откат под это место палубы: base - выкаченная пушка без наклона.
static func _track(p: Build.Piece, base: Transform3D, at_: Vector3) -> bool:
	var o := base.affine_inverse() * at_
	return absf(o.x) < p.size.x * 0.5 + 0.25 and o.z > 0.4 and o.z < p.size.z * 0.5 + float(p.data.get("roll", 0.9)) + 0.32 and absf(o.y + p.size.y * 0.5) < 0.8


## Закатят ли какую-нибудь пушку на того, кто тут стоит.
static func runs_over(ship: Vehicle, at_: Vector3) -> bool:
	return ship.parts.any(func(p: Build.Piece) -> bool: return p.item == "cannon" and _track(p, flat(p), at_))


## Формы для столкновений меняем разом, когда всё встало: на каждую физика пересобирает судно целиком.
func _settle() -> void:
	var own := {}  # искать каждую пушку по всему списку у стопушечного корабля - рывок
	for p in v.parts:
		own[p] = true
	for i in mini(_stale.size(), 6):  # каждая заставляет физику пересобрать всё судно
		var p: Build.Piece = _stale.pop_back()
		if p.owner_id < 0 or not own.has(p):
			continue
		if p.item == "cannon":
			v.shape_owner_set_transform(p.owner_id, p.xf)
		else:
			v.shape_owner_clear_shapes(p.owner_id)
			for s in G.build.solids(p):
				v.shape_owner_add_shape(p.owner_id, s)


# --- вид


## Судно перерисовано: крышки ставим заново своей сеткой, пушкам запоминаем место в общей.
func dress() -> void:
	survey()
	if slots.is_empty():
		if _lids:
			_lids.queue_free()
			_lids = null
		return
	if _lids == null:
		_lids = G.many()
		_lids.material_override = G.mat("multi")
		Shade.cast(_lids, true)
		v.add_child(_lids)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _lid()
	mm.instance_count = slots.size()
	for i in slots.size():
		var p: Build.Piece = slots[i].port
		var c := str((p.data.get("paints", {}) as Dictionary).get("lid", p.data.get("paint", "")))
		mm.set_instance_color(i, Paint.over(Color(c), mm.mesh, "port_lid") if c != "" else Color.WHITE)
		mm.set_instance_transform(i, hung(p, _ease(_now(p, 1.0 if p.data.get("open", false) else 0.0))))
	_lids.multimesh = mm
	for p: Build.Piece in _moves:
		if p.item == "cannon":
			_draw_gun(p, at(_moves[p].flat, p, _ease(_moves[p].k)))
	# Сквозь опущенную крышку ствол не торчит: такая пушка стоит закатанной.
	for q in slots:
		var g: Build.Piece = q.gun
		if g and is_out(g) and not moving(g) and not moving(q.port) and not q.port.data.get("open", false):
			g.data.roll = _reach(q)
			var o := flat(g)
			g.data.run = false
			g.xf = at(o, g, 0.0)
			_draw_gun(g, g.xf)
			_stale.append(g)
	lay.redraw()


func _draw_lid(p: Build.Piece, k: float) -> void:
	for i in slots.size():
		if slots[i].port == p and _lids and i < _lids.multimesh.instance_count:
			_lids.multimesh.set_instance_transform(i, hung(p, k))
			return


func _draw_gun(p: Build.Piece, xf: Transform3D) -> void:
	var o: Array = place.get(p, [])
	if o.is_empty() or not v._mm.has(o[0]):
		return
	if lay.shows(p):
		# Повёрнутая рисуется станком и стволом порознь, а её место в общей куче пустует.
		(v._mm[o[0]] as MultiMeshInstance3D).multimesh.set_instance_transform(o[1], Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), xf.origin))
		lay.put(p, xf, _ease(_moves[p].k) if _moves.has(p) else float(is_out(p)))
		return
	var was := p.xf
	p.xf = xf
	(v._mm[o[0]] as MultiMeshInstance3D).multimesh.set_instance_transform(o[1], G.build.visual_xf(p))
	p.xf = was


## Место крышки, поднятой на долю k, в осях судна.
static func hung(p: Build.Piece, k: float) -> Transform3D:
	var h := hinge(p.data)
	var a := ANGLE * k
	var up: Vector3 = h.up
	var out := Vector3.UP
	var turn := Basis(h.x, a)
	if (Basis(h.x, 0.5) * -up).dot(out) < 0.0:
		turn = Basis(h.x, -a)
	var o: Vector3 = h.top + out * lerpf(0.045, 0.085, k)
	var x: Vector3 = h.x
	if x.cross(out).dot(up) < 0.0:
		x = -x  # на другом борту люк зеркальный, а крышка одна на всех: без этого она вывернулась бы наизнанку
	return p.xf * Transform3D(Basis(x * (float(h.wide) - 0.01) / LID.x, turn * out, turn * up * (float(h.tall) - 0.01) / LID.y), o + (h.x as Vector3) * float(h.wide) * 0.5)


## Петли крышки в осях детали: верхний край люка, вдоль него и вверх по борту.
static func hinge(data: Dictionary) -> Dictionary:
	var e: Array = data.e
	var n := e.size() / 6
	var a := Vector3(e[0], e[1], e[2])
	var b := Vector3(e[3], e[4], e[5])
	var c := Vector3(e[n * 6 - 6], e[n * 6 - 5], e[n * 6 - 4])
	if data.get("flip", false):
		var t := a
		a = b
		b = t
		c = Vector3(e[n * 6 - 3], e[n * 6 - 2], e[n * 6 - 1])
	return {"top": b, "x": (c - a).normalized(), "up": (b - a).normalized(), "tall": a.distance_to(b), "wide": a.distance_to(c)}


## Крышка: пухлая подушка с двумя железными полосами. Висит на верхнем крае, лицо - вверх по y, к петлям - по z.
static func _lid() -> ArrayMesh:
	if _mesh == null:
		var s := Shaped.Soup.new()
		var w := LID.x
		var h := LID.y
		var o := Vector3(0, 0, -h * 0.5)
		Shaped.tube(s, PackedVector3Array([o - Vector3(w * 0.5, 0, 0), o - Vector3(w * 0.34, 0, 0), o + Vector3(w * 0.34, 0, 0), o + Vector3(w * 0.5, 0, 0)]), [Vector3(0, 0, h * 0.44), Vector3(0, 0, h * 0.5), Vector3(0, 0, h * 0.5), Vector3(0, 0, h * 0.44)], [Vector3(0, 0.036, 0), Vector3(0, 0.045, 0), Vector3(0, 0.045, 0), Vector3(0, 0.036, 0)], Shaped.BOARD, 12.0, 8, 0.4, 0.6)
		for e: float in [-0.3, 0.3]:
			Shaped.tube(s, PackedVector3Array([Vector3(w * e, 0.048, 0.04), Vector3(w * e, 0.052, -h * 0.72)]), [Vector3(0.022, 0, 0), Vector3(0.022, 0, 0)], [Vector3(0, 0.014, 0), Vector3(0, 0.014, 0)], Shaped.IRON, 16.0, 6, 0.8, 0.0)
		_mesh = Shaped.stepped(s)
	return _mesh


# --- приказы


## Приказ команде: open - открыть и накатить, shut - закатить и задраить. row - только эта палуба, side - только этот борт (0 - оба).
## Возвращает, у скольких люков есть работа.
func order(what: String, row := -1, side := 0) -> int:
	var n := 0
	for q in slots:
		if row >= 0 and q.row != row or side != 0 and q.side != side:
			continue
		if q.gun:
			q.gun.data.erase("hold")
		q.todo = what if _due(q, what) else ""
		q.hands = []
		if what == "shut":
			q.fire = false
		n += 1 if q.todo != "" else 0
	# Вместе с пушечными закрывают и люки в палубах. Открывают их только в тихую погоду.
	if row < 0 and side == 0 and (what == "shut" or not rough()):
		cover(what == "shut")
	return n


## Люки в палубах: закрыть крышки или откинуть. По одному в секунду. Возвращает, сколько их.
func cover(shut: bool) -> int:
	var n := Hatch.lids(v, shut).size()
	_covers = ("shut" if shut else "open") if n > 0 else ""
	return n


func _due(q: Dictionary, what: String) -> bool:
	var open: bool = q.port.data.get("open", false)
	return not open or q.gun != null and not is_out(q.gun) if what == "open" else open or q.gun != null and is_out(q.gun)


func busy_now() -> bool:
	# Спрашивает вся команда подряд: за один шаг ответ один.
	if _busy_at != Engine.get_physics_frames():
		_busy_at = Engine.get_physics_frames()
		_busy = busy()
	return _busy


var _busy_at := -1
var _busy := false


func busy() -> bool:
	return slots.any(func(q: Dictionary) -> bool: return q.todo != "")


## Ударить, как только люк откроют, а пушку выкатят. Незаряженную пока просто готовят.
func aim(q: Dictionary) -> void:
	q.fire = q.gun.data.get("load", false)
	if not q.fire and q.port.data.get("open", false):
		return  # заряжают внутри, выкатят сами
	if q.todo != "open":
		q.gun.data.erase("hold")
		q.todo = "open"
		q.hands = []


## Залп по цели to, см. Gunlaying.sight. Бьют пушки того борта, что к ней обращён, и только те, кому хватает поворота в люке: прочие пороха
## зря не жгут. most - на сколько пушек хватает людей. Возвращает {n - сколько ударит, held - сколько без людей, off - скольким не хватило поворота,
## turn - на сколько довернуть судно, short - не долетит}.
func salvo(to: Dictionary, look: Vector3, most: int) -> Dictionary:
	hot = true
	facing = signf((v.global_transform.affine_inverse() * (to.at as Vector3)).x)
	var out := {"n": 0, "held": 0, "off": 0, "turn": 0.0, "short": false, "wait": 0, "ours": 0}
	var at: Vector3 = to.at
	var all: Array[Build.Piece] = []
	var mid := Vector3.ZERO
	for g in guns:
		var o := v.global_transform * g.xf
		var side := (at - o.origin).normalized() if at.distance_to(o.origin) > 14.0 else look
		if (-o.basis.z).dot(side) < 0.2:
			continue  # этот борт смотрит в другую сторону
		all.append(g)
		mid += o.origin
	if all.is_empty():
		return out
	mid /= all.size()
	var foe: Vehicle = to.get("foe")
	var least := INF
	for g in all:
		var past := lay.beyond(g, at)
		if absf(past) < absf(least):
			least = past
		if not to.sky and absf(past) > 0.10:
			out.off += 1
			continue
		var q := slot_of(g)
		var set_ := q.is_empty() or ready(q)
		if set_ and not g.data.get("load", false):
			continue
		if lay.ours(g, at) != null:
			out.ours += 1
			continue
		if set_ and int(out.n) >= most:
			out.held += 1
			continue
		# Ядра ложатся веером, по длине борта, и чем дальше, тем шире.
		var o := v.global_transform * g.xf.origin
		var along := (o - mid) * Vector3(1, 0, 1)
		var far := at.distance_to(o)
		var off := along.limit_length(foe._len * 0.4 if foe else 40.0) * 0.8 + Vector3(G.rng.randf_range(-1, 1), G.rng.randf_range(-0.5, 0.5), G.rng.randf_range(-1, 1)) * far * 0.009
		out.short = out.short or far > lay.range_of(g) + 15.0 and not to.sky
		if set_:
			out.n += 1
			if not q.is_empty():
				q.fire = true
			lay.point(g, to, true, int(out.n) * 0.09, off)
		else:
			aim(q)
			lay.point(g, to, true, 0.0, off)
			out.wait += int(q.fire)
	out.turn = least if int(out.n) + int(out.wait) == 0 and out.off > 0 else 0.0
	return out


## Стоит ли между пушкой и человеком переборка: из-за неё торчали бы только шляпа и рука. l - палуба, см. Berth.levels.
static func walled(l: Dictionary, gun: float, man: float) -> bool:
	for z: float in l.get("walls", []):
		if absf(z - man) < 0.36 or (z - man) * (z - gun) < 0.0:
			return true
	return false


## Пушки в том порядке, в каком к ним встают люди: сперва борт, который бьёт.
func ranked() -> Array[Build.Piece]:
	if facing == 0.0:
		return guns
	var out: Array[Build.Piece] = []
	out.append_array(guns.filter(func(g: Build.Piece) -> bool: return g.xf.origin.x * facing > 0.0))
	out.append_array(guns.filter(func(g: Build.Piece) -> bool: return g.xf.origin.x * facing <= 0.0))
	return out


## Сколько пушек ждут, когда их выкатят, чтобы выстрелить.
func waiting() -> int:
	return slots.filter(func(q: Dictionary) -> bool: return q.fire and not ready(q)).size()


## Место для этого человека: сперва где никого нет, потом вторым к пушке. Кто не показался две секунды, того не ждут.
func take(m: Dictionary, from: Vector3) -> Dictionary:
	var now := Time.get_ticks_msec()
	var best := {}
	var bd := 1e9
	for q in slots:
		if q.todo == "":
			continue
		for h: Array in q.hands:
			if is_same(h[0], m):
				h[1] = now
				return q
		q.hands = (q.hands as Array).filter(func(h: Array) -> bool: return now - int(h[1]) < 2000)
		var d := from.distance_to(q.at) + 1000.0 * (q.hands as Array).size() - (500.0 if q.fire else 0.0)  # сперва те, что ещё не стреляли
		if (q.hands as Array).size() < (2 if q.gun else 1) and d < bd:
			bd = d
			best = q
	if not best.is_empty():
		best.hands.append([m, now])
	return best


## Куда ему встать: по бокам от пушки, у люка без пушки - напротив. В осях судна, ступнями на палубе.
func stand(q: Dictionary, m: Dictionary) -> Dictionary:
	var i := 0
	for k in (q.hands as Array).size():
		if is_same(q.hands[k][0], m):
			i = k
	var out: Vector3 = q.out
	var yaw := atan2(-out.x, -out.z)
	if q.gun == null:
		return {"at": (q.at as Vector3) - out * 0.75 - Vector3(0, 0.62, 0), "yaw": yaw}
	var g: Build.Piece = q.gun
	var x: Transform3D = at(_moves[g].flat, g, _ease(_moves[g].k)) if _moves.has(g) else g.xf
	var o := x * Vector3(0.66 * (1.0 if i == 0 else -1.0), 0, 0.42)
	o.y = flat(g).origin.y - g.size.y * 0.5 + 0.02 if not _moves.has(g) else (_moves[g].flat as Transform3D).origin.y - g.size.y * 0.5 + 0.02
	return {"at": o, "yaw": yaw}


## Человек на месте и работает: крышка, потом пушка; задраивают в обратном порядке.
func work(q: Dictionary) -> void:
	var p: Build.Piece = q.port
	var g: Build.Piece = q.gun
	if moving(p) or g != null and moving(g):
		return
	var secs := PUSH if (q.hands as Array).size() > 1 else PUSH * 1.7
	if q.todo == "open":
		if not p.data.get("open", false):
			lid(p, true)
		elif g != null and not is_out(g):
			roll(g, true, secs)
		elif not _shoot(q):
			_free(q)
	elif q.todo == "shut":
		if g != null and is_out(g):
			roll(g, false, secs)
		elif p.data.get("open", false):
			lid(p, false)
		else:
			_free(q)


func _free(q: Dictionary) -> void:
	q.todo = ""
	q.hands = []


## Игрок взялся за пушку сам: команда её больше не готовит и не стреляет из неё.
func leave(q: Dictionary) -> void:
	_free(q)
	q.fire = false


## Деталь встала: пушка, которую ждали, бьёт.
func _done(p: Build.Piece) -> void:
	var q := slot_of(p)
	if q.is_empty():
		return
	if p == q.port and q.gun != null and not p.data.get("open", false):
		lay.straight(q.gun)
	if p == q.gun and _shoot(q):
		return
	if q.get("then", "") == "shut" and p == q.gun:
		q.erase("then")
		lid(q.port, false)


## Выстрелить, если этого ждали и пушка выкачена.
func _shoot(q: Dictionary) -> bool:
	if not q.fire or not ready(q) or not q.gun.data.get("load", false) or not lay.laid(q.gun):
		return false
	q.fire = false
	q.gun.data.load = false
	_free(q)
	Mate._bang(v, q.gun, 0.0)
	return true


## Руками: крышку поднять или опустить. Выкаченную пушку перед этим откатывают.
func by_hand(p: Build.Piece, open: bool) -> void:
	var q := slot_of(p)
	if q.is_empty():
		lid(p, open, 0.7)
		return
	_free(q)
	if not open and q.gun != null and is_out(q.gun):
		q.then = "shut"
		roll(q.gun, false, PUSH * 1.2)
		return
	lid(p, open, 0.7)


## Отдача: пушка сама откатывается внутрь. Заряжают её там и накатывают снова.
func recoil(p: Build.Piece) -> void:
	if not slot_of(p).is_empty():
		roll(p, false, KICK)


## Зарядили: у открытого люка пушку снова выкатывают. Откаченную игроком не трогают.
func loaded(p: Build.Piece) -> void:
	var q := slot_of(p)
	if not q.is_empty() and q.todo == "" and q.port.data.get("open", false) and not is_out(p) and not p.data.has("hold"):
		q.todo = "open"


## Прекратить огонь. В шторм пушки закатывают и люки задраивают сами, в тихую погоду оставляют открытыми. true - задраивают.
func cease() -> bool:
	hot = false
	facing = 0.0
	lay.cease()
	for q in slots:
		q.fire = false
	if rough():
		return order("shut") > 0
	return false


static func rough() -> bool:
	return Folk.storm() or G.sky.wind > 0.9


## В начале шторма команда напоминает про открытые люки.
func _weather() -> void:
	var now := not rough()
	if _calm and not now and not busy():
		var s := G.folk.fleet.of(v)
		var ours: bool = s != null and not s.mates.is_empty()
		if ours and not slots.any(func(q: Dictionary) -> bool: return q.port.data.get("open", false)):
			cover(true)  # пушечные уже задраены: остались люки в палубах
		elif ours and (G.player.deck == v or G.player.vehicle == v) and not G.folk.report.covers("storm"):
			G.say(Lang.t("%s: шторм идёт, а люки открыты. Прикажешь задраить? «Отряд» - «Пушечные люки»") % s.mates[0].name, "bad")
	_calm = now
