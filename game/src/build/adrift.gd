class_name Adrift
extends RefCounted
## Незакреплённый припас в сильную качку. Ползёт и катится к низкому борту - от наклона палубы и рывков судна, без случайностей.
## Считаются только сами эти вещи, в осях судна: что подвинулось, у того переставляют узел и форму. Тяжёлое с разгона выламывает
## секцию перил и уходит за борт, внутри рвёт гамак, бьёт другой незакреплённый припас и выбивает дверь переборки.
## Привязанное и саму постройку не трогает.

const NEAR := 70.0
const MOST := 10  # больше вещей разом не считаем
const BOX := 0.115  # трение мокрой палубы: стронуть ящик
const BARREL := 0.095  # и бочку
const SLIDE := 0.62  # во сколько раз легче тащить, чем стронуть
const ROLL := 0.022  # лежачая бочка катится почти даром
const TIP := 1.15  # м/с, на которых бочка падает набок
const RAIL := 60.0  # Дж: столько держит секция перил
const DOOR := 95.0  # и дверь на петлях
const NET := 24.0  # гамак
const CRACK := 55.0  # раскалывает чужую тару

var v: Vehicle
var list: Array[Dictionary] = []  # {p, vel - м/с по палубе, turn, down - лежит на боку, r, h - полуразмеры, m, lv}
var tilt := 0.0  # тангенс наклона палубы под грузом с учётом рывков
var _scan := 0.0
var _was := Vector3.INF
var _pull := Vector3.ZERO
var _shun: Array = []
var _nets: Array[Build.Piece] = []
var _bulks: Array[Build.Piece] = []
var _rails: Array = []
var _rails_key := -1
var _look := 0
var _key := Vector2i(-1, -1)  # судно и груз на нём не менялись - искать заново нечего
var _said := -1e9
var log: Array[String] = []  # что наломали, для списка повреждений и проверок


func _init(of: Vehicle) -> void:
	v = of


func forget(p: Build.Piece) -> void:
	_key = Vector2i(-1, -1)
	list = list.filter(func(q: Dictionary) -> bool: return not is_same(q.p, p))


## Ползёт ли что-нибудь прямо сейчас.
func moving() -> bool:
	return list.any(func(q: Dictionary) -> bool: return (q.vel as Vector2).length() > 0.05)


func step(dt: float) -> void:
	if G.player == null or v.global_position.distance_squared_to(G.player.global_position) > NEAR * NEAR:
		_was = Vector3.INF
		return
	# Рывок судна толкает груз в обратную сторону.
	if _was != Vector3.INF and dt > 0.0:
		_pull = _pull.lerp(((v.linear_velocity - _was) / dt).limit_length(3.0), 1.0 - exp(-dt * 6.0))
	_was = v.linear_velocity
	if v.global_basis.y.y > 0.996 and not Battery.rough() and not moving():
		return  # тихо, и палуба ровная
	_scan -= dt
	if _scan <= 0.0:
		_find()
		_scan = 0.5 if not list.is_empty() else 1.5
	if list.is_empty():
		return
	var g := v.global_basis.inverse() * (Vector3(0, -9.8, 0) - _pull)
	tilt = Vector2(g.x, g.z).length() / maxf(-g.y, 1.0)
	for q: Dictionary in list.duplicate():
		if q.p in v.parts:
			_move(q, Vector2(g.x, g.z), maxf(-g.y, 1.0), dt)
		else:
			list.erase(q)


static func loose(p: Build.Piece) -> bool:
	return p.fix == "lashed" and int(p.data.get("ropes", 1)) == 0 and p.data.has("st") and not p.data.has("camp_box") and Cargo.weight(p.data.st) > 6.0


## Стоящее на палубе само по себе тоже едет: дальше это обычный непривязанный груз.
func _gather() -> void:
	var inv := v.global_transform.affine_inverse()
	for c: Node in G.loose.get_children():
		var b := c as LooseItem
		if b == null or b.is_queued_for_deletion() or b.towed or not (Cargo.is_cargo(b.st.id) or Stock.has(b.st.id)):
			continue
		var o := inv * b.global_position
		if absf(o.x) > v._wide * 0.5 or absf(o.z) > v._len * 0.5 or o.y < 0.0 or o.y > 14.0 or Cargo.weight(b.st) < 25.0:
			continue
		var up := inv.basis * b.global_basis
		var lies: bool = b.st.id in ["keg", "powderkeg", "waterbutt"] and absf(up.y.normalized().y) < 0.6
		var size := b.size()
		var half := size.x * 0.5 if lies else size.y * 0.5
		var lv := _level(o.y - half + 0.1)
		if lv.is_empty() or absf(o.y - half - float(lv.y)) > 0.3:
			continue
		var w: Array = lv.wide.get(floori(o.z / 0.25), [])
		if w.is_empty() or o.x < float(w[0]) or o.x > float(w[1]):
			continue
		var data := {"st": b.st, "ropes": 0}
		if lies:
			data.down = true
			if b.st.id == "waterbutt":
				Stock.spill(b.st)
		var turn := Basis(Vector3.UP, atan2(-up.x.z, up.x.x)) if not lies else up.orthonormalized()
		v.attach("lashed", v.global_transform * Transform3D(turn, Vector3(o.x, float(lv.y) + half + 0.005, o.z)), size, data)
		b.queue_free()


func _find() -> void:
	_look -= 1
	if _look <= 0 and Battery.rough() and G.folk.refit.of(v) == null:
		_look = 8
		_key = Vector2i(-1, -1)
		_gather()
	var key := Vector2i(v.rev, v.parts.size())
	if key == _key:
		return
	_key = key
	for p in v.parts:
		if list.size() >= MOST:
			break
		if not loose(p) or list.any(func(q: Dictionary) -> bool: return is_same(q.p, p)):
			continue
		var round_: bool = p.data.st.id in ["keg", "powderkeg", "waterbutt"]
		list.append({"p": p, "vel": Vector2.ZERO, "down": p.data.get("down", false), "round": round_, "r": p.size.x * 0.5, "h": Vector2(p.size.x, p.size.z).length() * 0.36 if not round_ else p.size.x * 0.5, "m": Cargo.weight(p.data.st), "spin": 0.0})
	if list.is_empty():
		return
	_shun.clear()
	_nets.clear()
	_bulks.clear()
	for p in v.parts:
		var o := p.xf.origin
		var form: String = p.data.get("form", "")
		if p.fix == "sling":
			_nets.append(p)
		elif form == "bulk":
			_bulks.append(p)
		if p.item == "mast" or p.fix == "lashed" and not loose(p) or p.fix in ["cannon", "helm", "pump", "chest", "barrel", "table", "bed", "bench", "chair", "workbench", "ladder"] or p.item in ["cannon", "ladder"] or form in ["galley", "mech"]:
			_shun.append([o, minf(maxf(p.size.x, p.size.z), 1.2) * 0.42 if p.item != "mast" else p.size.y * 0.6, p])


func _level(y: float) -> Dictionary:
	return Berth.level_at(v, y)


func _move(q: Dictionary, g: Vector2, n: float, dt: float) -> void:
	var p: Build.Piece = q.p
	var vel: Vector2 = q.vel
	q.m = Cargo.weight(p.data.st)
	var hold := ROLL if q.down else BARREL if q.round else BOX
	if vel.length() < 0.03:
		if g.length() < hold * n:
			if vel != Vector2.ZERO:
				q.vel = Vector2.ZERO
				v._load_dirty = true
			return
		vel = g.normalized() * 0.04
	var drag := hold * (SLIDE if not q.down else 1.0) * n
	var push := g - vel.normalized() * drag
	vel += push * dt
	if vel.dot(q.vel) < 0.0 and g.length() < hold * n:
		vel = Vector2.ZERO
	q.vel = vel.limit_length(6.0)
	if q.round and not q.down and vel.length() > TIP:
		_tip(q)
	var from := p.xf.origin
	var lv := _level(from.y - p.size.y * 0.5 + 0.1)
	if lv.is_empty():
		return
	var to := from + Vector3(vel.x, 0, vel.y) * dt
	to = _bound(q, lv, from, to)
	if to == Vector3.INF:
		return  # ушло за борт или разбилось
	to = _knock(q, lv, to)
	if to == Vector3.INF:
		return
	var b := p.xf.basis
	if q.down:
		# Катится: ось поперёк хода, оборот по пройденному.
		var d := vel.normalized() if vel.length() > 0.05 else Vector2(1, 0)
		q.spin = float(q.spin) + vel.length() * dt / float(q.r)
		var ax := Vector3(-d.y, 0, d.x)
		b = Basis(ax, float(q.spin)) * Basis(ax.cross(Vector3.UP).normalized() * -1.0, ax, Vector3.UP).orthonormalized()
		if b.determinant() < 0.0:
			b = Basis(-b.x, b.y, b.z)
	_place(p, Transform3D(b, to))


func _place(p: Build.Piece, xf: Transform3D) -> void:
	p.xf = xf
	if is_instance_valid(p.node):
		p.node.transform = xf
	if p.owner_id >= 0:
		v.shape_owner_set_transform(p.owner_id, xf)


## Бочка падает набок и дальше катится. Открытая при этом проливается.
func _tip(q: Dictionary) -> void:
	var p: Build.Piece = q.p
	q.down = true
	p.data.down = true
	_place(p, Transform3D(p.xf.basis, p.xf.origin - Vector3(0, p.size.y * 0.5 - float(q.r), 0)))
	G.snd.at("thud", v.global_transform * p.xf.origin, 0.0)
	if p.data.st.id == "waterbutt" and float(p.data.st.get("water", 0.0)) > 0.0:
		Fx.burst(v.global_transform * p.xf.origin, Color("9fc4d4"), 30, 2.2, 0.06)
		Stock.spill(p.data.st)
		Stock.redraw(v, p)
		_say(Lang.t("Бочку с водой опрокинуло: вся вода на палубе"))


static func energy(q: Dictionary) -> float:
	return 0.5 * float(q.m) * (q.vel as Vector2).length_squared()


## Борт, перила и переборки.
func _bound(q: Dictionary, lv: Dictionary, from: Vector3, to: Vector3) -> Vector3:
	var p: Build.Piece = q.p
	var w: Array = lv.wide.get(floori(to.z / 0.25), [])
	var h := float(q.h)
	# Переборка поперёк дороги.
	for z: float in lv.walls:
		if (from.z - z) * (to.z + signf(to.z - from.z) * h - z) < 0.0 and absf(from.z - z) < h + 0.5:
			if _wall(q, lv, z, to.x):
				continue
			q.vel = Vector2((q.vel as Vector2).x, -(q.vel as Vector2).y * 0.2)
			_thump(q, to)
			return from
	if w.is_empty() or to.x - h < float(w[0]) or to.x + h > float(w[1]):
		var side := -1.0 if w.is_empty() and to.x < 0.0 or not w.is_empty() and to.x - h < float(w[0]) else 1.0
		var top := _open(lv, from)
		if top:
			var r := _rail_at(lv, from, side if not w.is_empty() else 0.0)
			if not r.is_empty():
				if float(q.m) > 35.0 and energy(q) > RAIL:
					_break_rail(r)
					return _overboard(q, to, true)
			elif Freight.brim(v, from.z) - float(lv.y) < 0.22:
				return _overboard(q, to, false)  # ни перил, ни фальшборта
		var vel: Vector2 = q.vel
		_thump(q, to)
		if w.is_empty():
			q.vel = Vector2(vel.x, -vel.y * 0.15)
			return Vector3(to.x, to.y, from.z)
		q.vel = Vector2(-vel.x * 0.15, vel.y * 0.8)
		return Vector3(clampf(to.x, float(w[0]) + h, maxf(float(w[0]) + h, float(w[1]) - h)), to.y, to.z)
	return to


## Открытое ли небо: над этим местом нет другой палубы.
func _open(lv: Dictionary, at: Vector3) -> bool:
	var c := floori(at.z / 0.25)
	return not Berth.levels(v).any(func(l: Dictionary) -> bool: return float(l.y) > float(lv.y) + 1.0 and l.wide.has(c) and float(l.wide[c][0]) < at.x and float(l.wide[c][1]) > at.x)


func _thump(q: Dictionary, at: Vector3) -> void:
	var s := (q.vel as Vector2).length()
	if s > 0.5:
		G.snd.at("thud", v.global_transform * at, clampf(-14.0 + s * 5.0 + float(q.m) * 0.03, -12.0, 4.0))


# --- перила


## Секция перил у этого места: {p, i, at}. Уже выломанная и проход - не в счёт.
func _rail_at(lv: Dictionary, at: Vector3, side: float) -> Dictionary:
	var best := {}
	var bd := 1.3
	if _rails_key != v.rev:
		_rails_key = v.rev
		_rails = rails(v)
	for e: Dictionary in _rails:
		if e.torn or absf((e.at as Vector3).y - float(lv.y)) > 1.4 or side != 0.0 and (e.at as Vector3).x * side < 0.0 and absf(e.at.x) > 0.5:
			continue
		var c := Geometry3D.get_closest_point_to_segment(Vector3(at.x, e.at.y, at.z), e.a, e.b)
		var d := Vector2(c.x - at.x, c.z - at.z).length()
		if d < bd:
			bd = d
			best = e
	return best


## Все секции перил судна: {p, i - номер, a, b - от столба до столба, at - середина, torn}. В осях судна.
static func rails(ship: Vehicle) -> Array:
	var out := []
	for p in ship.parts:
		if p.data.get("form", "") != "balcony" or not p.data.has("posts") or not p.data.get("only", false):
			continue
		var m := Balcony._mid(Balcony._pts(p.data.i), Balcony._pts(p.data.o))
		var torn: Array = p.data.get("torn", [])
		for i in (p.data.posts as Array).size() - 1:
			if i == int(p.data.get("gap", -1)) or _in(p.data.get("also", []), i) and not _in(torn, i):
				continue
			var a := p.xf * m[int(p.data.posts[i])]
			var b := p.xf * m[int(p.data.posts[i + 1])]
			out.append({"p": p, "i": i, "a": a, "b": b, "at": (a + b) * 0.5, "torn": _in(torn, i)})
	return out


static func _in(list_: Array, i: int) -> bool:
	return list_.any(func(k: Variant) -> bool: return int(k) == i)


func _break_rail(r: Dictionary) -> void:
	var p: Build.Piece = r.p
	var d: Dictionary = p.data.duplicate(true)
	d.also = (d.get("also", []) as Array) + [int(r.i)]
	d.torn = (d.get("torn", []) as Array) + [int(r.i)]
	var at := v.global_transform * (r.at as Vector3)
	Yard.replace(p, v, d)
	Yard.touch()
	G.snd.at("crack", at, 4.0)
	Fx.burst(at + Vector3(0, 0.4, 0), Color("d7a868"), 18, 3.0, 0.06)
	var out := ((r.at as Vector3) * Vector3(1, 0, 0)).normalized()
	for i in 3:
		G.loose.drop({"id": "stick", "n": 1}, at + v.global_basis * (out * (0.5 + 0.3 * i) + Vector3(0, 0.5, 0)))
	log.append("rail")


## Поставить выломанную секцию на место.
static func mend_rail(ship: Vehicle, p: Build.Piece, i: int) -> void:
	var d: Dictionary = p.data.duplicate(true)
	d.also = (d.get("also", []) as Array).filter(func(k: Variant) -> bool: return int(k) != i)
	d.torn = (d.get("torn", []) as Array).filter(func(k: Variant) -> bool: return int(k) != i)
	for k: String in ["also", "torn"]:
		if (d[k] as Array).is_empty():
			d.erase(k)
	Yard.replace(p, ship, d)
	Yard.touch()


## В воду: дальше это обычная вещь, что плывёт или тонет.
func _overboard(q: Dictionary, to: Vector3, broke: bool) -> Vector3:
	var p: Build.Piece = q.p
	var st: Dictionary = p.data.st
	var side := signf(to.x) if absf(to.x) > 0.3 else 0.0
	var out := Vector3(side, 0, 0) if side != 0.0 else Vector3(0, 0, signf(to.z))
	var at := v.global_transform * (to + out * (float(q.h) + 0.55) + Vector3(0, 0.25, 0))
	var speed := v.linear_velocity + v.global_basis * (out * maxf(1.4, (q.vel as Vector2).length()))
	list.erase(q)
	v._free_part(p)
	G.loose.spawn(st, Transform3D(v.global_basis * p.xf.basis, at), speed).wake()
	log.append("over")
	_say((Lang.t("Сорвало %s, выломало перила") if broke else Lang.t("%s - за борт") ) % name_of(st))
	return Vector3.INF


static func name_of(st: Dictionary) -> String:
	return {"shotbox": Lang.t("ящик с ядрами"), "powderkeg": Lang.t("бочонок пороха"), "waterbutt": Lang.t("бочку с водой"), "keg": Lang.t("бочонок"), "bale": Lang.t("тюк"), "crate": Lang.t("ящик"), "trunk": Lang.t("сундук")}.get(st.id, Lang.low(Items.title(st.id)))


func _say(text: String) -> void:
	if G.player.deck != v and G.player.vehicle != v or G.sky.time * 1440.0 < _said + 0.4:
		return
	_said = G.sky.time * 1440.0
	G.say(text, "bad")


# --- внутри


## Стена поперёк трюма: в открытую дверь проходит, закрытую с разгона выбивает. true - дорога свободна.
func _wall(q: Dictionary, lv: Dictionary, z: float, x: float) -> bool:
	for p in _bulks:
		if absf(p.xf.origin.z - z) > 0.2 or absf(p.xf.origin.y - p.size.y * 0.5 - float(lv.y)) > 0.8 or not p in v.parts:
			continue
		var doors := Shaped.doors_of(p.data)
		for i in doors.size():
			var c := p.xf * Vector3(0, 0, float(doors[i]))
			if absf(c.x - x) > Shaped.DOOR.x * 0.5 + 0.12:
				continue
			if Shaped.ajar(p.data, i):
				return absf(c.x - x) < Shaped.DOOR.x * 0.5 - float(q.h) * 0.5
			if energy(q) > DOOR:
				_break_door(p, i)
				q.vel = (q.vel as Vector2) * 0.45
				return true
	return false


func _break_door(p: Build.Piece, i: int) -> void:
	var d: Dictionary = p.data.duplicate(true)
	var doors := Shaped.doors_of(d)
	var at := v.global_transform * (p.xf * Vector3(0, -p.size.y * 0.5 + 0.9, float(doors[i])))
	d.burst = (d.get("burst", []) as Array) + [i]
	if doors.size() > 1:
		var each := {}
		for k in doors.size():
			each[str(k)] = true if k == i else Shaped.ajar(p.data, k)
		d.ajar = each
	d.open = true
	Yard.replace(p, v, d)
	Yard.touch()
	G.snd.at("crack", at, 3.0)
	Fx.burst(at, Color("d7a868"), 16, 2.6, 0.06)
	G.loose.drop({"id": "plank", "n": 1}, at)
	log.append("door")
	_scan = 0.0
	_key = Vector2i(-1, -1)
	_say(Lang.t("Сорвавшийся груз выбил дверь переборки"))


static func mend_door(ship: Vehicle, p: Build.Piece, i: int) -> void:
	var d: Dictionary = p.data.duplicate(true)
	d.burst = (d.get("burst", []) as Array).filter(func(k: Variant) -> bool: return int(k) != i)
	if (d.burst as Array).is_empty():
		d.erase("burst")
	if d.has("ajar"):
		d.ajar[str(i)] = false
		d.open = (d.ajar as Dictionary).values().has(true)
	else:
		d.open = false
	Yard.replace(p, ship, d)
	Yard.touch()


## Что на дороге: мачты и привязанное держат, гамак рвётся, другой незакреплённый припас получает своё, человека сбивает с ног.
func _knock(q: Dictionary, lv: Dictionary, to: Vector3) -> Vector3:
	var p: Build.Piece = q.p
	var h := float(q.h)
	var at := Vector2(to.x, to.z)
	var vel: Vector2 = q.vel
	for e: Array in _shun:
		var o: Vector3 = e[0]
		if absf(o.y - to.y) > 1.6 and (e[2] as Build.Piece).item != "mast" or is_same(e[2], p):
			continue
		var d := at - Vector2(o.x, o.z)
		var gap := h + float(e[1])
		if d.length() < gap and d.length() > 0.001:
			var out := d.normalized()
			if vel.dot(out) < 0.0:
				_thump(q, to)
				vel -= out * vel.dot(out) * 1.15
			at = Vector2(o.x, o.z) + out * gap
	q.vel = vel
	if vel.length() > 0.7:
		for o in _nets.duplicate():
			if o in v.parts and absf(o.xf.origin.y - Berth.HANG - float(lv.y)) < 0.9 and energy(q) > NET and _under(o, at, h):
				_tear(o)
				q.vel = (q.vel as Vector2) * 0.85
	for o: Dictionary in list:
		if is_same(o, q) or absf((o.p as Build.Piece).xf.origin.y - to.y) > 0.9:
			continue
		var c := Vector2((o.p as Build.Piece).xf.origin.x, (o.p as Build.Piece).xf.origin.z)
		var d := at - c
		if d.length() < h + float(o.h) and d.length() > 0.001:
			var out := d.normalized()
			var hit := (o.vel as Vector2) - (q.vel as Vector2)
			var k := hit.dot(out)
			if k > 0.0:
				var e := 0.5 * float(q.m) * float(o.m) / (float(q.m) + float(o.m)) * k * k
				var im := 1.2 * k * float(q.m) * float(o.m) / (float(q.m) + float(o.m))
				q.vel = (q.vel as Vector2) + out * im / float(q.m)
				o.vel = (o.vel as Vector2) - out * im / float(o.m)
				_thump(o, to)
				if e > CRACK:
					# Достаётся тому, кто легче.
					var weak := o if float(o.m) <= float(q.m) else q
					_smash(weak)
					if is_same(weak, q):
						return Vector3.INF
					break
			at = c + out * (h + float(o.h))
	_people(q, Vector3(at.x, to.y, at.y))
	return Vector3(at.x, to.y, at.y)


static func _under(o: Build.Piece, at: Vector2, h: float) -> bool:
	var ax := o.xf.basis.z.normalized() * o.size.z * 0.5
	var c := Geometry2D.get_closest_point_to_segment(at, Vector2(o.xf.origin.x - ax.x, o.xf.origin.z - ax.z), Vector2(o.xf.origin.x + ax.x, o.xf.origin.z + ax.z))
	return c.distance_to(at) < h + 0.12


## Гамак сорван: кто в нём спал, тот на полу и с ушибом.
func _tear(o: Build.Piece) -> void:
	var at := v.global_transform * o.xf.origin
	for q in G.folk.people:
		if is_instance_valid(q) and q.brain is Mate and (q.brain as Mate).ship == v and q.state == "sleep" and q.global_position.distance_to(at) < 1.3:
			(q.brain as Mate).floored(q, 4.0, 6.0)
	if G.player.deck == v and G.player.global_position.distance_to(at) < 1.2:
		G.player.hurt(6.0, Lang.t("упал с гамака"))
	v._free_part(o)
	_nets.erase(o)
	Fx.burst(at, Color("d8cdb4"), 14, 1.6, 0.05)
	G.snd.any("cloth", 2, at, -2.0)
	G.loose.drop({"id": "cloth", "n": 1}, at)
	log.append("net")
	_say(Lang.t("Сорвавшийся груз порвал гамак"))


## Тара раскололась: ядра раскатились, порох и вода на палубе.
func _smash(o: Dictionary) -> void:
	var p: Build.Piece = o.p
	var st: Dictionary = p.data.st
	var at := v.global_transform * p.xf.origin
	list.erase(o)
	v._free_part(p)
	G.snd.at("crack", at, 4.0)
	Fx.burst(at, Color("d7a868"), 16, 2.6, 0.06)
	match str(st.id):
		"powderkeg":
			Fx.burst(at, Color("3a3734"), 40, 1.8, 0.04)
			_say(Lang.t("Разбило бочонок: порох рассыпался по палубе"))
		"waterbutt":
			Fx.burst(at, Color("9fc4d4"), 40, 2.4, 0.06)
			_say(Lang.t("Разбило бочку: вода разлилась по палубе"))
		_:
			var n := 0
			for q: Dictionary in st.get("load", []):
				if n < 4:
					G.loose.drop(q.duplicate(true), at + Vector3(0.2 * (n % 2), 0.2, 0.2 * (n / 2)))
				n += 1
			_say(Lang.t("Раскололо %s: содержимое раскатилось") % name_of(st))
	G.loose.drop({"id": "plank", "n": 1}, at)
	log.append("smash:" + str(st.id))


func _people(q: Dictionary, at: Vector3) -> void:
	var s := (q.vel as Vector2).length()
	if s < 0.8 or float(q.m) < 14.0:
		return
	var p := v.global_transform * at
	var dmg := clampf(sqrt(float(q.m)) * s * 0.42, 1.5, 22.0)
	if G.player.deck == v and G.flat(G.player.global_position - p).length() < float(q.h) + 0.38 and absf(G.player.global_position.y - p.y) < 1.3:
		G.player.crushed(dmg)
		G.player.velocity += v.global_basis * Vector3((q.vel as Vector2).x, 0.8, (q.vel as Vector2).y)
		q.vel = (q.vel as Vector2) * 0.5
	for o in G.folk.people:
		if is_instance_valid(o) and o.brain is Mate and (o.brain as Mate).ship == v and G.flat(o.global_position - p).length() < float(q.h) + 0.30 and absf(o.global_position.y - p.y) < 1.3:
			if (o.brain as Mate).floored(o, 2.6, dmg * 0.6):
				q.vel = (q.vel as Vector2) * 0.6
				log.append("man")
