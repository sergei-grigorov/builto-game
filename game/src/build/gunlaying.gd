class_name Gunlaying
extends RefCounted
## Наводка пушек судна: на цель поворачивают станок и поднимают ствол, но не дальше, чем ствол помещается в своём люке. Дальность берётся
## из расстояния до цели. Повёрнутые пушки рисуются отдельно от общей кучи: станки одним множеством, стволы другим, - сколько бы их ни было,
## это два вызова на судно. Прямые стоят в куче, как стояли.
## data.aim у пушки - [поворот, подъём] в радианах от прямого положения на палубе.

const SPEED := 92.0  # с какой скоростью вылетает ядро, м/с
const FALL := 9.8
const REACH := 1.05  # от цапф до дула
const HUB := Vector3(0, 0.16, 0)  # цапфы от середины пушки
const BORE := 0.13  # половина ствола у борта и зазор
const WALL := 0.10  # половина толщины борта
const MOST := Vector3(0.52, 0.14, 0.23)  # вбок, вниз, вверх: дальше не пускает сам станок
const BARE := Vector3(0.24, 0.09, 0.21)  # пушка без люка
const LEVEL := 0.06  # ненаведённая бьёт чуть выше прямого
const TURN := 0.26  # рад/с: правят станок ганшпугами
const LIFT := 0.13
const SEE := 460.0  # дальше цель не ищут

static var mine := {}  # какую пушку наводит сам игрок: {v, g, t}
static var _halves: Array = []  # [станок, ствол]
static var _cutting := false

var b: Battery
var goals: Dictionary = {}  # пушка -> {at - куда, foe - судно, vel, fire, wait, hand}
var _on: Array[Build.Piece] = []  # кого рисуем отдельно
var _pair: Array[MultiMeshInstance3D] = []
var _room: Dictionary = {}  # пушка -> сколько позволяет люк


func _init(of: Battery) -> void:
	b = of


# --- сколько можно


## Насколько поворачивается пушка этого места: вбок, вниз и вверх.
static func room_of(q: Dictionary) -> Vector3:
	if q.is_empty() or q.gun == null:
		return BARE
	var h := Battery.hinge(q.port.data)
	var c: Vector3 = Battery.flat(q.gun).affine_inverse() * (q.at as Vector3)
	var far := maxf(-c.z + WALL, 0.3)
	return Vector3(
		clampf(atan2(float(h.wide) * 0.5 - BORE - absf(c.x), far), 0.0, MOST.x),
		clampf(atan2(HUB.y - c.y + float(h.tall) * 0.5 - BORE, far), 0.0, MOST.y),
		clampf(atan2(c.y - HUB.y + float(h.tall) * 0.5 - BORE, far), LEVEL, MOST.z))


func room(g: Build.Piece) -> Vector3:
	if not _room.has(g):
		_room[g] = Vector3.ZERO if b.v.is_raft() else room_of(b.slot_of(g))
	return _room[g]


## Судно изменилось: люки и пушки могли стать другими.
func forget() -> void:
	_room.clear()
	for g: Build.Piece in goals.keys():
		if not g in b._guns:
			goals.erase(g)


static func aim_of(g: Build.Piece) -> Vector2:
	var a: Array = g.data.get("aim", [])
	return Vector2(a[0], a[1]) if a.size() == 2 else Vector2(0, float(g.data.get("tilt", 0.0)) + LEVEL)


## [где дуло, куда смотрит] в мире. o - пушка без наклона и поворота.
static func mouth(o: Transform3D, a: Vector2) -> Array[Vector3]:
	var d := Basis(Vector3.UP, a.x) * Basis(Vector3.RIGHT, a.y) * Vector3.FORWARD
	return [o * (HUB + d * REACH), (o.basis.orthonormalized() * d).normalized()]


func barrel(g: Build.Piece) -> Array[Vector3]:
	return mouth(b.v.global_transform * Battery.flat(g), aim_of(g))


## Как повернуть и поднять ствол, чтобы ядро упало в точку to: [поворот, подъём], z - 1, если туда вообще долетает.
static func solve(o: Transform3D, to: Vector3) -> Vector3:
	var d := to - o * HUB
	var x := maxf(Vector2(d.x, d.z).length() - REACH, 0.5)
	var w := SPEED * SPEED
	var k := w * w - FALL * (FALL * x * x + 2.0 * d.y * w)
	var rise := (w - sqrt(k)) / (FALL * x) if k > 0.0 else 1.0
	var flat := Vector2(d.x, d.z).normalized()
	var l := o.basis.orthonormalized().inverse() * Vector3(flat.x, rise, flat.y).normalized()
	return Vector3(atan2(-l.x, -l.z), asin(clampf(l.y, -1.0, 1.0)), float(k > 0.0))


## Докуда добивает эта пушка по ровному месту.
func range_of(g: Build.Piece) -> float:
	return SPEED * SPEED * sin(minf(room(g).z, PI * 0.25) * 2.0) / FALL


# --- куда смотрит игрок


## Во что упирается взгляд: чужое судно, дом, земля или вода. {at, foe, far - до цели, sky - смотрит в небо}.
static func sight(from: Vector3, dir: Vector3, own: Vehicle) -> Dictionary:
	var end := from + dir * SEE
	var best := SEE
	var foe: Vehicle = null
	var skip: Array[RID] = []
	if own:
		skip.append(own.get_rid())
	var h := G.ray(from, end, G.SOLID, skip)
	if not h.is_empty():
		best = (h.position as Vector3).distance_to(from)
		foe = h.collider as Vehicle
	for n: Node in G.game.vehicles.get_children():
		# Тела у далёкого судна может и не быть.
		var o := n as Vehicle
		if o == null or o == own or o == foe or o.sunk or o.global_position.distance_to(from) > SEE:
			continue
		var back := o.global_transform.affine_inverse()
		var s := Vector3(maxf(o._wide, 1.0), 5.0, maxf(o._len, 2.0))
		var p: Variant = AABB(-s * Vector3(0.5, 0.3, 0.5), s).intersects_segment(back * from, back * end)
		if p != null and (p as Vector3).distance_to(back * from) < best:
			best = (p as Vector3).distance_to(back * from)
			foe = o
	var home := G.folk.cannonade.first(from, from + dir * best)
	if home < best:
		best = home
		foe = null
	# Земля и вода: шаг растёт с расстоянием, а место уточняем пополам.
	var a := 3.0
	var was := 0.0
	while a < best:
		if _under(from + dir * a):
			for i in 7:
				var m := (was + a) * 0.5
				if _under(from + dir * m):
					a = m
				else:
					was = m
			best = a
			foe = null
			break
		was = a
		a += maxf(1.5, a * 0.05)
	return {"at": from + dir * best, "foe": foe, "far": best, "sky": best >= SEE - 0.1}


static func _under(p: Vector3) -> bool:
	return p.y < G.world.height(p.x, p.z) or p.y < G.water.level(p)


# --- наводят


## Навести пушку на цель; fire - и выстрелить, как встанет, не раньше чем через wait секунд.
func point(g: Build.Piece, to: Dictionary, fire := false, wait := 0.0, off := Vector3.ZERO) -> void:
	var foe: Vehicle = to.get("foe")
	goals[g] = {"at": (foe.global_transform.affine_inverse() * ((to.at as Vector3) + off)) if foe else (to.at as Vector3) + off, "foe": foe, "fire": fire, "wait": wait, "hand": to.get("hand", false)}


## Куда ей встать сейчас: и своё судно идёт и качается, и чужое не стоит на месте.
func _want(g: Build.Piece, j: Dictionary) -> Vector3:
	return solve(b.v.global_transform * Battery.flat(g), _mark(g, j))


## Где цель пушки прямо сейчас.
func _mark(g: Build.Piece, j: Dictionary) -> Vector3:
	var o := b.v.global_transform * Battery.flat(g)
	var at: Vector3 = j.at
	if j.foe != null:
		if not is_instance_valid(j.foe):
			j.foe = null
			j.at = o * Vector3(0, 0, -80)
			at = j.at
		else:
			var f: Vehicle = j.foe
			at = f.global_transform * at
			at += f.linear_velocity * Vector3(1, 0, 1) * (at.distance_to(o.origin) / SPEED)
	return at


## Своё судно между пушкой и целью: сквозь него не бьют. У команды игрока свои - вся эскадра и то, на чём он сам.
func ours(g: Build.Piece, to: Vector3) -> Vehicle:
	var all: Array = []
	if G.folk.fleet.of(b.v) != null:
		all = G.folk.fleet.crews().map(func(s: Squad) -> Variant: return s.vessel)
		all.append(G.player.vehicle)
		all.append(G.player.deck)
	elif b.v.folk != "":
		all = G.game.vehicles.get_children().filter(func(n: Node) -> bool: return n is Vehicle and (n as Vehicle).folk == b.v.folk)
	var from := (b.v.global_transform * Battery.flat(g)).origin
	for n: Variant in all:
		if not is_instance_valid(n) or n == b.v or not n is Vehicle or (n as Vehicle).sunk:
			continue
		var o := n as Vehicle
		var back := o.global_transform.affine_inverse()
		# Вверх - с фальшбортом и низом мачт: верхняя палуба фрегата на восемь метров выше начала судна.
		var s := Vector3(o._wide + 1.5, clampf(o._hi.y + 2.0, 8.0, 16.0) + 4.0, o._len + 2.0)
		if AABB(Vector3(-s.x * 0.5, -4.0, -s.z * 0.5), s).intersects_segment(back * from, back * to) != null:
			return o
	return null


## Насколько цель за краем люка: 0 - достаёт, плюс - цель левее, минус - правее, в радианах.
func beyond(g: Build.Piece, to: Vector3) -> float:
	var y := solve(b.v.global_transform * Battery.flat(g), to).x
	return y - clampf(y, -room(g).x, room(g).x)


## Стоит ли ствол там, куда его навели.
func laid(g: Build.Piece) -> bool:
	if not goals.has(g):
		return true
	var to := _fit(g, _want(g, goals[g]))
	return (aim_of(g) - to).abs().x < 0.012 and (aim_of(g) - to).abs().y < 0.008


func _fit(g: Build.Piece, to: Vector3) -> Vector2:
	var r := room(g)
	return Vector2(clampf(to.x, -r.x, r.x), clampf(to.y, -r.y, r.z)) if r != Vector3.ZERO else aim_of(g)


func tick(dt: float) -> void:
	if goals.is_empty():
		return
	for g: Build.Piece in goals.keys():
		var j: Dictionary = goals[g]
		if g.owner_id < 0:
			goals.erase(g)
			continue
		if b.moving(g) or not Battery.is_out(g):
			continue  # в люке ствол стоит прямо: сперва накатят
		var to := _fit(g, _want(g, j))
		var a := aim_of(g)
		var n := Vector2(move_toward(a.x, to.x, TURN * dt), move_toward(a.y, to.y, LIFT * dt))
		if not n.is_equal_approx(a):
			g.data.aim = [snappedf(n.x, 0.0001), snappedf(n.y, 0.0001)]
			b._draw_gun(g, g.xf)
		j.wait = float(j.wait) - dt
		if (n - to).abs().x > 0.012 or (n - to).abs().y > 0.008 or float(j.wait) > 0.0:
			continue
		if j.fire:
			var q := b.slot_of(g)
			if not g.data.get("load", false):
				j.fire = false
			elif ours(g, _mark(g, j)) != null:
				j.fire = false  # пока наводили, под выстрел вошло своё судно
				if not q.is_empty():
					q.fire = false
			elif q.is_empty():
				goals.erase(g)
				g.data.load = false
				Mate._bang(b.v, g, 0.0)
			elif b._shoot(q):
				goals.erase(g)
			elif not q.fire:
				j.fire = false
		elif not j.hand:
			goals.erase(g)


## Отбой: наводить и стрелять больше не надо.
func cease() -> void:
	for g: Build.Piece in goals.keys():
		if not goals[g].hand:
			goals.erase(g)


## Люк задраили: пушка снова стоит прямо.
func straight(g: Build.Piece) -> void:
	goals.erase(g)
	if g.data.erase("aim"):
		_on.erase(g)
		_lay_out()
		b._draw_gun(g, g.xf)


# --- вид


## Рисуется ли пушка отдельно от кучи.
func shows(g: Build.Piece) -> bool:
	if not g.data.has("aim"):
		return false
	if _halves.is_empty():
		_cut()
		return false
	return true


## Поставить станок и ствол. xf - место пушки в осях судна, k - насколько она выкачена.
func put(g: Build.Piece, xf: Transform3D, k: float) -> void:
	var i := _on.find(g)
	if i < 0 or _pair.is_empty() or not is_instance_valid(_pair[0]) or i >= _pair[0].multimesh.instance_count:
		if i < 0:
			_on.append(g)
		_lay_out()
		return  # разложены все заново, и эта тоже
	_stand(i, g, xf, k)


func _stand(i: int, g: Build.Piece, xf: Transform3D, k: float) -> void:
	var tip := Battery._tip(float(g.data.get("tilt", 0.0)) * k)
	var a := aim_of(g) * k
	# Повёрнутый станок упирается углом в борт: его чуть отводят назад.
	var back := maxf(0.0, 0.44 * cos(a.x) + 0.435 * absf(sin(a.x)) - 0.52)
	var o := xf * tip.affine_inverse() * Transform3D(Basis(Vector3.UP, a.x), Vector3(0, 0, back))
	var low := Transform3D(Basis.IDENTITY, Vector3(0, -g.size.y * 0.5, 0))
	_pair[0].multimesh.set_instance_transform(i, o * tip * low)
	_pair[1].multimesh.set_instance_transform(i, o * Transform3D(Basis(Vector3.RIGHT, a.y), HUB - Basis(Vector3.RIGHT, a.y) * HUB) * low)


func _lay_out() -> void:
	for g: Build.Piece in _on.duplicate():
		if g.owner_id < 0 or not g.data.has("aim"):
			_on.erase(g)
	for n in _pair:
		if is_instance_valid(n) and (_on.is_empty() or n.multimesh.instance_count != _on.size()):
			n.queue_free()
	if _on.is_empty() or _halves.is_empty():
		_pair.clear()
		return
	if _pair.is_empty() or not is_instance_valid(_pair[0]) or _pair[0].multimesh.instance_count != _on.size():
		_pair.clear()
		for m: Mesh in _halves:
			var n := G.many()
			n.material_override = G.mat("multi:ship")
			Shade.cast(n, true)
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = m
			mm.instance_count = _on.size()
			n.multimesh = mm
			b.v.add_child(n)
			_pair.append(n)
	for i in _on.size():
		var g := _on[i]
		var tint := Paint.tint(g, g.mesh)
		for n in _pair:
			n.multimesh.set_instance_color(i, tint)
		var moves: Dictionary = b._moves.get(g, {})
		var k := Battery._ease(moves.k) if not moves.is_empty() else float(Battery.is_out(g))
		_stand(i, g, Battery.at(moves.flat, g, k) if not moves.is_empty() else g.xf, k)


## Пушка в наборе слеплена целиком. Ствол - отдельный замкнутый кусок сетки, самый длинный: делим по кускам в рабочем потоке, один раз.
static func _cut() -> void:
	if _cutting:
		return
	_cutting = true
	var m := G.mesh("f_cannon")
	G.job(func() -> void:
		var got := split(m)
		(func() -> void:
			_halves = got
			for n: Node in G.game.vehicles.get_children() if G.game else []:
				if n is Vehicle and (n as Vehicle).battery:
					(n as Vehicle).battery.lay.redraw()).call_deferred(), false, Vector3.INF, false)


func redraw() -> void:
	for g in b._guns:
		if g.data.has("aim"):
			b._draw_gun(g, g.xf)


static func split(m: Mesh) -> Array:
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	var same := {}
	var up := PackedInt32Array()
	up.resize(v.size())
	for i in v.size():
		up[i] = same.get_or_add(v[i].snappedf(0.0005), i)
	for k in range(0, ix.size(), 3):
		var x := _root(up, ix[k])
		for n in [1, 2]:
			var y := _root(up, ix[k + n])
			if x != y:
				up[y] = x
	var box := {}
	for i in v.size():
		var r := _root(up, i)
		box[r] = (box[r] as AABB).expand(v[i]) if box.has(r) else AABB(v[i], Vector3.ZERO)
	var tube := -1
	for r: int in box:
		if tube < 0 or box[r].size.z > box[tube].size.z:
			tube = r
	var parts: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
	for k in range(0, ix.size(), 3):
		var w := int(_root(up, ix[k]) == tube)
		for n in 3:
			parts[w].append(ix[k + n])
	var out := []
	for p in parts:
		var c := a.duplicate()
		c[Mesh.ARRAY_INDEX] = p
		var one := ArrayMesh.new()
		one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, c)
		out.append(one)
	return out


static func _root(up: PackedInt32Array, i: int) -> int:
	while up[i] != i:
		i = up[i]
	return i


# --- руками игрока


## Игрок встал к пушке и наводит её взглядом.
static func take(v: Vehicle, g: Build.Piece) -> void:
	mine = {"v": v, "g": g, "t": 0.0}


static func leave() -> void:
	if not mine.is_empty() and is_instance_valid(mine.v):
		(mine.v as Vehicle).battery.lay.goals.erase(mine.g)
	mine = {}


## Держится ли ещё игрок за пушку.
static func held() -> bool:
	if mine.is_empty():
		return false
	var P := G.player
	var v: Vehicle = mine.v if is_instance_valid(mine.v) else null
	if v == null or P == null or P.dead or P.vehicle != null or P.rest != "" or (mine.g as Build.Piece).owner_id < 0 or P.global_position.distance_to(v.global_transform * (mine.g as Build.Piece).xf.origin) > 2.7:
		leave()
		return false
	return true


## Ствол идёт за взглядом. Цель ищем десять раз в секунду: глаз разницы не видит, а перебирать город каждый кадр незачем.
static func follow(dt: float) -> void:
	if mine.is_empty() or not held():
		return
	mine.t = float(mine.t) - dt
	if float(mine.t) > 0.0:
		return
	mine.t = 0.1
	var P := G.player
	var to := sight(P.eye(), P.look(), mine.v)
	to.hand = true
	mine.to = to
	(mine.v as Vehicle).battery.lay.point(mine.g, to)


## Что видно за пушкой: сколько до цели и достаёт ли люк.
static func note() -> String:
	var l := (mine.v as Vehicle).battery.lay
	var g: Build.Piece = mine.g
	var a := aim_of(g)
	var out := Lang.t("\nВлево %d°") % roundi(rad_to_deg(a.x)) if a.x > 0.004 else Lang.t("\nВправо %d°") % roundi(rad_to_deg(-a.x)) if a.x < -0.004 else Lang.t("\nПрямо")
	out += Lang.t(", ствол %+d°") % roundi(rad_to_deg(a.y))
	var to: Dictionary = mine.get("to", {})
	if to.is_empty():
		return out
	if absf(l.beyond(g, to.at)) > 0.03:
		return out + Lang.t("\nДальше люк не пускает: доверни судно")
	if to.sky:
		return out
	return out + (Lang.t("\nДо цели %d м") if float(to.far) < l.range_of(g) + 20.0 else Lang.t("\nДо цели %d м: не долетит")) % roundi(to.far)
