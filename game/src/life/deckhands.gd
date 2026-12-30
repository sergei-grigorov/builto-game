class_name Deckhands
extends RefCounted
## Рядовые большой команды (Squad.rest) на судне: где стоят, чем заняты и кого из них видно. Вид - одним множеством, см. Figures; кто
## оказался рядом с игроком, становится настоящим на том же месте и за тем же делом, а отошёл - снова рядовой. Кто под палубой и
## не виден ни через люк, ни через порт, того не рисуют вовсе, а дело его идёт своим чередом.

const SEE := 190.0  # дальше людей на палубе не разглядеть
const NEAR := 13.0  # ближе - настоящий, если есть место
const SWAP := 11.0  # ближе этого тело у настоящего подробное: меняют, только пока не смотрят
const REACH := 4.5  # а здесь ждать нельзя: с ним сейчас заговорят
const STEP := 0.25
const WALK := 1.25
const PORT := 26.0  # с какого расстояния видно людей в открытом порту


class Hand extends Figures.Fig:
	var m: Dictionary
	var duty := ""
	var way: Array = []
	var post := {}  # чем займётся, когда дойдёт: {at, yaw, pose}
	var til := 0.0  # до какого часа судна занят этим
	var out := true  # под открытым небом


class Crewed:
	var s: Squad  # своя команда; у чужого судна пусто, а есть рейс
	var trip: Dictionary = {}
	var roll: Array = []  # записи чужих моряков, кроме тех, кто сейчас настоящий
	var awake: Array = []  # [запись, человек]
	var v: Vehicle
	var host: Figures.Host
	var hands: Array[Hand] = []
	var rev := -1
	var lv: Array = []  # палубы снизу вверх, см. Berth.levels
	var free: Array = []  # по палубам: свободные места
	var held: Dictionary = {}  # место -> кто занял
	var slings: Array = []
	var look: Array = []  # что ещё обмерить: [палуба, z]
	var ports: Array = []  # [место, наружу, люк]
	var t := 0.0
	var turn := 0
	var busy := 0.0  # до какого времени на реях работа
	var canvas := 0.0
	var clock := 0.0


var ships: Array[Crewed] = []
var swapped := 0  # сколько раз менялись настоящий и рядовой
var _t := 0.0


func clear() -> void:
	for c in ships:
		c.host.free_all()
	ships.clear()


func tick(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = 1.0
		_gather()
	for c in ships:
		if not is_instance_valid(c.v) or c.v.lost or c.v.sunk:
			continue
		c.clock += dt
		_walk(c, dt)
		c.t -= dt
		if c.t <= 0.0:
			c.t = STEP
			_beat(c)


## У каких судов сейчас есть кого показывать.
func _gather() -> void:
	var me := G.player.global_position
	for i in range(ships.size() - 1, -1, -1):
		var c := ships[i]
		if not is_instance_valid(c.v) or c.v.lost or c.v.sunk or (c.s.vessel != c.v if c.s else not _sails(c.trip, c.v)) or c.v.global_position.distance_to(me) > SEE + 25.0:
			_unveil(c)
			c.host.free_all()
			ships.remove_at(i)
	for s in G.folk.fleet.crews():
		if not s.sea or not is_instance_valid(s.vessel) or s.vessel.lost or s.vessel.sunk or s.vessel.global_position.distance_to(me) > SEE:
			continue
		if s.rest.is_empty() and s.vessel._len < 12.0 or ships.any(func(c: Crewed) -> bool: return c.s == s):
			continue
		var c := Crewed.new()
		c.s = s
		c.v = s.vessel
		var r := c.v._len * 0.5 + 4.0
		c.host = Figures.Host.new(c.v, AABB(Vector3(-r, -8, -r), Vector3(r * 2.0, 60, r * 2.0)))
		ships.append(c)
	for t: Dictionary in G.folk.harbor.trips:
		if not is_instance_valid(t.get("ship")) or not _sails(t, t.ship) or (t.ship as Vehicle).global_position.distance_to(me) > SEE or on(t.ship):
			continue
		var n := int(Complement.of(t.ship).work) - Dockside.hands_of(t.ship) - int(t.get("blood", 0))
		var v: Dictionary = G.folk.villages.get(t.from, {})
		if n < 1 or v.is_empty():
			continue
		var c := Crewed.new()
		c.trip = t
		c.v = t.ship
		var r := c.v._len * 0.5 + 4.0
		c.host = Figures.Host.new(c.v, AABB(Vector3(-r, -8, -r), Vector3(r * 2.0, 60, r * 2.0)))
		# Моряки те же, сколько раз ни подходи: номера идут от номера рейса.
		var i := 5000 + int(t.id) * 211 % 40000
		while c.roll.size() < n:
			if not Kin.woman(v, i):
				c.roll.append({"village": v.id, "index": i, "name": Person.name_of(v, i), "role": "gun" if c.roll.size() % 2 else "sail", "work": "sailor"})
			i += 1
		ships.append(c)


## Идёт ли это чужое судно со своими людьми на борту. На малых вся команда и так на виду.
static func _sails(t: Dictionary, v: Vehicle) -> bool:
	return is_same(t.get("ship"), v) and v._len >= 12.0 and not v.lost and not v.sunk and t in G.folk.harbor.trips and t.get("leg", "") != "ashore" and not t.get("wreck", false) and not t.get("prize", false)


## Есть ли на этом судне рядовые.
func on(v: Vehicle) -> bool:
	return ships.any(func(c: Crewed) -> bool: return c.v == v)


## Сколько рядовых сейчас на судне: пока они есть, команда не перебита.
func left(v: Vehicle) -> int:
	for c in ships:
		if c.v == v:
			return c.hands.size()
	return 0


## Судно сняли с учёта: его люди снова обычные.
func _unveil(c: Crewed) -> void:
	if c.s == null:
		return
	for m: Dictionary in c.s.mates:
		var q := c.s.person(m)
		if q:
			q.veil(false)


func _beat(c: Crewed) -> void:
	if c.rev != c.v.rev:
		_measure(c)
	_scan(c, 70)
	_enrol(c)
	var B := c.v.battery
	var set_ := 0.0
	for p: Build.Piece in c.v.rig.spars:
		if p.data.has("sail"):
			set_ += float(p.data.get("up", 0.0))
	if absf(set_ - c.canvas) > 0.02:
		c.canvas = set_
		c.busy = c.clock + 20.0
	var n := c.hands.size()
	# Раздают места понемногу: вахта сменяется не по свистку разом, и кадр этого не чувствует.
	for i in mini(5, n):
		c.turn = (c.turn + 1) % n
		_order(c, c.hands[c.turn], c.turn, B)
	var eye := c.v.global_transform.affine_inverse() * G.player.camera.global_position
	var where := _where(c, eye)
	for h in c.hands:
		if h.duty == "yard" and h.way.is_empty():
			_on_yard(c, h)
		h.shown = sees(c, h.at, h.out, eye, where)
	for m: Dictionary in c.s.mates if c.s else []:
		var q := c.s.person(m)
		if q and q.brain is Mate and (q.brain as Mate).riding():
			var at: Vector3 = (q.brain as Mate).post.at
			q.veil(not sees(c, at, _open(c, at), eye, where))
	if n > 0:
		# Сменили форму - переодеваются по одному.
		var h := c.hands[c.turn % c.hands.size()]
		if G.folk.villages.has(h.m.village):
			h.look = Figures.look(G.folk.villages[h.m.village], int(h.m.index), str(h.m.work), "sailor", c.s, h.m)
	_swap(c)
	c.host.fill(c.hands, eye)


# --- устройство судна


func _measure(c: Crewed) -> void:
	c.rev = c.v.rev
	c.lv = Berth.levels(c.v)
	c.free = []
	c.look = []
	c.ports = []
	c.held.clear()
	for i in c.lv.size():
		c.free.append([])
		var keys: Array = (c.lv[i].wide as Dictionary).keys()
		keys.sort()
		if keys.is_empty():
			continue
		var z := float(keys[0]) * 0.25 + 1.0
		while z < float(keys[-1]) * 0.25 - 0.8:
			c.look.append([i, z])
			z += 1.0
	# Ряды обходят вразброс: первыми готовы места по всей длине, а не одна корма.
	c.look.sort_custom(func(a: Array, b: Array) -> bool: return hash([a[0], roundi(float(a[1]) * 10.0)]) < hash([b[0], roundi(float(b[1]) * 10.0)]))
	for q in c.v.battery.slots:
		c.ports.append([q.at, q.out, q.port])
	c.slings = []
	for p in c.v.parts:
		if p.fix == "sling":
			c.slings.append(p)
	for h in c.hands:
		h.til = 0.0


## Обмер палуб по нескольку мест за раз: на большом судне их тысячи.
func _scan(c: Crewed, n: int) -> void:
	while n > 0 and not c.look.is_empty():
		var q: Array = c.look.pop_back()
		var l: Dictionary = c.lv[q[0]]
		var w := Berth.breadth(l, float(q[1]) - 0.3, float(q[1]) + 0.3)
		var x := ceilf((float(w[0]) + 0.45) / 0.8) * 0.8
		while x < float(w[1]) - 0.4:
			var at := Vector3(x, float(l.y) + 0.02, q[1])
			n -= 1
			if Magazine._free(c.v, l, at, 0.30) and not Berth.private(c.v, at):
				(c.free[q[0]] as Array).append(at)
			x += 0.8


## Есть ли над этим местом палуба.
func _open(c: Crewed, at: Vector3) -> bool:
	var k := floori(at.z / 0.25)
	for l: Dictionary in c.lv:
		if float(l.y) > at.y + 1.0:
			var w: Array = l.wide.get(k, [])
			if not w.is_empty() and at.x > float(w[0]) - 0.1 and at.x < float(w[1]) + 0.1:
				return false
	return true


func _deck(c: Crewed, y: float) -> int:
	var best := 0
	for i in c.lv.size():
		if float(c.lv[i].y) <= y + 0.35:
			best = i
	return best


# --- кого видно


## Где глаза: номер палубы, если под крышей внутри судна, иначе -1.
func _where(c: Crewed, eye: Vector3) -> int:
	if c.lv.is_empty() or _open(c, eye) or absf(eye.x) > c.v._wide * 0.5 + 0.2 or absf(eye.z) > c.v._len * 0.5 + 0.2 or eye.y < float(c.lv[0].y) - 0.5:
		return -1
	return _deck(c, eye.y - 0.6)


## Видно ли человека: под открытым небом всегда, внутри - с той же палубы, через люк или трап рядом и через открытый порт со стороны моря.
## Границы взяты с запасом: рисовать начинают чуть раньше, чем он покажется.
func sees(c: Crewed, at: Vector3, out: bool, eye: Vector3, where: int) -> bool:
	if out or c.lv.is_empty():
		return true
	var on := _deck(c, at.y)
	if where >= 0 and on == where:
		return true
	if where >= 0 or absf(eye.x) < c.v._wide * 0.5 + 1.5 and absf(eye.z) < c.v._len * 0.5 + 1.5 or eye.y > float(c.lv[-1].y) + 3.0:
		# Сверху или с соседней палубы: проём должен быть и у глаз, и у человека.
		for i in range(on + 1, c.lv.size()):
			for p: Array in c.lv[i].get("pits", []):
				var mid := Vector2((float(p[0]) + float(p[1])) * 0.5, (float(p[2]) + float(p[3])) * 0.5)
				if Vector2(at.x, at.z).distance_to(mid) < 5.5 and Vector2(eye.x, eye.z).distance_to(mid) < 9.0:
					return true
		for p: Build.Piece in Berth._fixed(c.v).ways:
			var mid := Vector2(p.xf.origin.x, p.xf.origin.z)
			if absf(p.xf.origin.y - at.y) < 3.0 and Vector2(at.x, at.z).distance_to(mid) < 5.0 and Vector2(eye.x, eye.z).distance_to(mid) < 6.0:
				return true
	if where < 0:
		for q: Array in c.ports:
			var o: Vector3 = q[0]
			if absf(o.z - at.z) < 3.5 and absf(o.y - at.y) < 1.9 and eye.distance_to(o) < PORT and (eye - o).dot(q[1]) > 0.0 and (q[2] as Build.Piece).data.get("open", false):
				return true
	return false


# --- кто чем занят


## Сверить состав: сколько записано, столько и людей.
func _enrol(c: Crewed) -> void:
	var r := c.s.passage.aboard() if c.s else c.roll
	var same := r.size() == c.hands.size()
	if same:
		for i in r.size():
			if not is_same(c.hands[i].m, r[i]):
				same = false
				break
	if same:
		return
	var old := c.hands.duplicate()
	c.hands.clear()
	for m: Dictionary in r:
		var h: Hand = null
		for i in old.size():
			if is_same(old[i].m, m):
				h = old[i]
				old.remove_at(i)
				break
		if h == null:
			h = _new(c, m)
			if c.clock > 3.0 and m.has("at"):
				_boards(c, h, c.v.global_transform.affine_inverse() * G.vec(m.at))
		c.hands.append(h)
	for h: Hand in old:
		_leave(c, h)


## Только что поднялся из шлюпки или по сходням: стоит у борта, куда ступил, и на место идёт сам.
func _boards(c: Crewed, h: Hand, at: Vector3) -> void:
	if absf(at.x) > c.v._wide * 0.5 + 9.0 or absf(at.z) > c.v._len * 0.5 + 9.0:
		return
	at.x = clampf(at.x, -c.v._wide * 0.5 + 0.7, c.v._wide * 0.5 - 0.7)
	at.z = clampf(at.z, -c.v._len * 0.40, c.v._len * 0.40)
	for i in range(c.lv.size() - 1, -1, -1):
		var w: Array = c.lv[i].wide.get(floori(at.z / 0.25), [])
		if not w.is_empty() and float(w[1]) > float(w[0]):
			h.at = Vector3(clampf(at.x, float(w[0]) + 0.4, float(w[1]) - 0.4), float(c.lv[i].y) + 0.02, at.z)
			h.out = _open(c, h.at)
			if h.out:
				h.duty = "free"
				h.pose = "idle"
				h.shown = true
				h.post = {"at": h.at, "yaw": 0.0, "pose": "idle"}
				return


func _new(c: Crewed, m: Dictionary) -> Hand:
	var h := Hand.new()
	h.m = m
	var v: Dictionary = G.folk.villages.get(m.village, {})
	if v.is_empty():
		v = G.folk.villages.values()[0]
	h.look = Figures.look(v, int(m.index), str(m.work), "sailor", c.s, m)
	h.phase = h.look.phase
	h.shown = false
	# Пока палубы не обмерены, стоять негде: на глазах никто не возникнет.
	h.at = Vector3(0, float(c.lv[0].y) if not c.lv.is_empty() else 0.0, 0)
	h.out = false
	return h


func _leave(c: Crewed, h: Hand) -> void:
	for k: Variant in c.held.keys():
		if is_same(c.held[k], h):
			c.held.erase(k)


static func night() -> bool:
	return G.sky.hour() > 22.0 or G.sky.hour() < 5.4


## Что ему сейчас делать: вахта, работа, еда или сон. Ответ зависит только от часа и номера, поэтому после загрузки все на своих местах.
func _duty(c: Crewed, h: Hand, B: Battery) -> String:
	var i := int(h.m.index)
	var role := str(h.m.role)
	var alert := c.s.alert if c.s else "guns" if c.trip.get("foe", false) else ""
	if alert == "guns" or B.hot or B.busy():
		return "gun" if role == "gun" or alert == "guns" and i % 3 else "rope"
	if c.busy > c.clock and role == "sail":
		return "yard" if i % 5 < 2 else "rope"
	if alert == "all":
		return "rope"
	if c.v.water > 0.12:
		return "pump" if i % 3 else "rope"
	if night():
		return "watch" if (i + int(G.sky.time)) % 4 == 0 else "bunk"
	var part := int(G.sky.hour() / 4.0)
	match (i + part) % 3:
		0:
			return "watch"
		1:
			return ["scrub", "sew", "mend", "talk"][(i / 3 + part) % 4]
	return "mess" if G.sky.hour() > 11.5 and G.sky.hour() < 14.0 or G.sky.hour() > 18.0 and G.sky.hour() < 20.0 else ["mess", "bunk", "idle_low", "clean"][(i / 3 + part) % 4]


func _order(c: Crewed, h: Hand, k: int, B: Battery) -> void:
	if not h.way.is_empty() or c.lv.is_empty():
		return
	var duty := _duty(c, h, B)
	if duty == h.duty and c.clock < h.til:
		return
	var to := _place(c, h, k, duty)
	if to.is_empty():
		return
	var first := h.duty == ""
	h.duty = duty
	h.til = c.clock + 25.0 + float((int(h.m.index) * 37 + roundi(c.clock)) % 40)
	_send(c, h, to, first)


## Отправить на место. Пути никто не увидит - он уже там; увидят - идёт ногами.
func _send(c: Crewed, h: Hand, to: Dictionary, first := false) -> void:
	h.post = to
	if h.at.distance_to(to.at) < 0.1:
		_stand(c, h)
		return
	var eye := c.v.global_transform.affine_inverse() * G.player.camera.global_position
	var where := _where(c, eye)
	var hid := not sees(c, h.at, h.out, eye, where) and not sees(c, to.at, _open(c, to.at), eye, where)
	if first or hid:
		h.at = to.at
		_stand(c, h)
		return
	h.way = Berth.way(c.v, h.at, to.foot if to.has("foot") else to.at)
	if to.has("foot"):
		h.way.append_array(to.up)
	h.pose = "walk"


func _stand(c: Crewed, h: Hand) -> void:
	h.at = h.post.at
	h.yaw = h.post.yaw
	h.pose = h.post.pose
	h.out = _open(c, h.at)


## Не стоит ли там уже кто-нибудь: у пушек, мачт и на свободных местах счёт у каждого свой.
func _clear(c: Crewed, h: Hand, at: Vector3, r := 0.55) -> bool:
	for o in c.hands:
		if o != h and not o.post.is_empty() and (o.post.at as Vector3).distance_squared_to(at) < r * r:
			return false
	return true


func _place(c: Crewed, h: Hand, k: int, duty: String) -> Dictionary:
	_leave(c, h)
	var i := int(h.m.index)
	var live := c.s.mates.size() if c.s else 0
	match duty:
		"gun", "clean":
			var g := _by_gun(c, h, i)
			if not g.is_empty():
				if duty == "clean":
					g.pose = "bail"
				return g
		"rope":
			var r := _by_mast(c, h, i)
			if not r.is_empty():
				return r
		"yard":
			var y := _by_yard(c, h, i)
			if not y.is_empty():
				return y
		"bunk":
			for p: Build.Piece in c.slings:
				if not c.held.has(p) and p in c.v.parts and int(str(p.data.get("berth", "b0")).trim_prefix("b")) >= live:
					c.held[p] = h
					return {"at": p.xf.origin - Vector3(0, 0.10, 0), "yaw": p.xf.basis.get_euler().y, "pose": "sleep"}
		"mess":
			for j in 4:
				var q := Berth.seat(c.v, live + k + j * 7, live)
				var key := "" if q.is_empty() else "%.1f:%.1f:%.1f" % [q.at.x, q.at.y, q.at.z]
				if key != "" and not c.held.has(key):
					c.held[key] = h
					return {"at": q.at, "yaw": q.yaw, "pose": "eat"}
	var up := duty in ["watch", "scrub", "sew", "mend", "talk", "rope", "yard", "pump"]
	var at := _spot(c, h, i + roundi(c.clock / 40.0) * 13, up, duty == "bunk")
	if at == Vector3.INF:
		at = _spot(c, h, i, not up, duty == "bunk")
	if at == Vector3.INF:
		return {}
	var pose: String = {"bunk": "sleep", "mess": "eat", "sew": "sew", "scrub": "bail", "clean": "bail", "mend": "swing", "talk": "talk", "idle_low": "sit", "rope": "haul", "pump": "bail"}.get(duty, "idle")
	# На вахте смотрят за борт, спят вдоль судна, остальные - кто куда.
	var yaw := (-PI * 0.5 if at.x > 0.0 else PI * 0.5) if duty == "watch" else 0.0 if duty == "bunk" else float((i * 53) % 63) * 0.1
	return {"at": at, "yaw": yaw, "pose": pose}


## Свободное место: up - под открытым небом. Лёжа занимают и соседние вдоль судна.
func _spot(c: Crewed, h: Hand, from: int, up: bool, flat := false) -> Vector3:
	var many := 0
	for f: Array in c.free:
		many += f.size()
	if many == 0:
		return Vector3.INF
	var j := posmod(from * 7919, many)
	for n in mini(many, 60):
		var k := (j + n * 31) % many
		var l := 0
		while k >= (c.free[l] as Array).size():
			k -= (c.free[l] as Array).size()
			l += 1
		var at: Vector3 = c.free[l][k]
		if _open(c, at) != up or not _clear(c, h, at):
			continue
		var key := Vector3i(l, roundi(at.x * 10.0), roundi(at.z * 10.0))
		if c.held.has(key):
			continue
		if flat:
			var next := key + Vector3i(0, 0, 10)
			var prev := key - Vector3i(0, 0, 10)
			if c.held.has(next) or c.held.has(prev) or not (c.free[l] as Array).any(func(q: Vector3) -> bool: return absf(q.x - at.x) < 0.05 and absf(q.z - at.z - 1.0) < 0.05):
				continue
			c.held[next] = h
			c.held[prev] = h
		c.held[key] = h
		return at
	return Vector3.INF


const AROUND: Array[Vector2] = [Vector2(0.72, 0.42), Vector2(-0.72, 0.42), Vector2(0.98, 1.05), Vector2(-0.98, 1.05), Vector2(0.95, 1.65), Vector2(-0.95, 1.65)]


## У пушки: по бокам от лафета, сзади место отката. Одни заряжают, другие на талях.
func _by_gun(c: Crewed, h: Hand, i: int) -> Dictionary:
	var guns := c.v.battery.ranked()
	if guns.is_empty():
		return {}
	if c.v.battery.facing != 0.0:
		i %= maxi(1, guns.size() / 2)  # бьёт один борт: у другого стоять незачем
	var ours := c.s != null and c.s.mates.any(func(m: Dictionary) -> bool: return m.role == "gun")
	for n in guns.size() * 4:
		var g := guns[(i + n) % guns.size()]
		var j := (i / guns.size() + n / guns.size()) % AROUND.size()
		if j < 2 and ours and n < guns.size():
			j += 2
		var key := "g%d:%d" % [g.get_instance_id(), j]
		if c.held.has(key):
			continue
		var f := Battery.flat(g)
		var at := f * Vector3(AROUND[j].x, -g.size.y * 0.5 + 0.02, AROUND[j].y)
		var w := Berth.breadth(c.lv[_deck(c, at.y)], at.z - 0.2, at.z + 0.2)
		if at.x < float(w[0]) + 0.25 or at.x > float(w[1]) - 0.25 or Battery.walled(c.lv[_deck(c, at.y)], f.origin.z, at.z):
			continue
		if not _clear(c, h, at, 0.45):
			continue
		c.held[key] = h
		return {"at": at, "yaw": f.basis.get_euler().y, "pose": "haul" if j < 2 else ["bail", "haul", "swing"][(i + j) % 3]}
	return {}


## У мачты: тянут фалы гуськом, один за другим.
func _by_mast(c: Crewed, h: Hand, i: int) -> Dictionary:
	var masts := c.v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "mast" and p.data.get("step", "") != "bow")
	if masts.is_empty():
		return {}
	for n in 24:
		var p: Build.Piece = masts[(i + n) % masts.size()]
		var row: int = n / masts.size()
		var side := 1.0 if (i + n / 2) % 2 else -1.0
		var key := "m%d:%d:%d" % [p.get_instance_id(), row, int(side)]
		if c.held.has(key):
			continue
		var at := _near(c, Vector3(p.xf.origin.x + side * 0.85, 0, p.xf.origin.z + 0.9 + row * 0.75))
		if at == Vector3.INF or not _clear(c, h, at):
			continue
		c.held[key] = h
		return {"at": at, "yaw": 0.0, "pose": "haul"}
	return {}


## Верхняя палуба в этом месте, если там свободно.
func _near(c: Crewed, want: Vector3) -> Vector3:
	for i in range(c.lv.size() - 1, -1, -1):
		var w: Array = c.lv[i].wide.get(floori(want.z / 0.25), [])
		if not w.is_empty() and want.x > float(w[0]) + 0.3 and want.x < float(w[1]) - 0.3:
			var at := Vector3(want.x, float(c.lv[i].y) + 0.02, want.z)
			return at if Magazine._free(c.v, c.lv[i], at, 0.22) else Vector3.INF
	return Vector3.INF


## На рее: на перте за парусом, до шести на рею. Наверх лезут по вантам.
func _by_yard(c: Crewed, h: Hand, i: int) -> Dictionary:
	var yards := c.v.rig.spars.filter(func(p: Build.Piece) -> bool: return p.fix == "yard" and p.size.x > 3.0)
	if yards.is_empty():
		return {}
	for n in yards.size() * 6:
		var p: Build.Piece = yards[(i + n) % yards.size()]
		var j: int = (n / yards.size() + i) % 6
		var x := ((j / 2) * 0.95 + 0.9) * (1.0 if j % 2 else -1.0)
		var key := "y%d:%d" % [p.get_instance_id(), j]
		if absf(x) > p.size.x * 0.5 - 0.3 or c.held.has(key):
			continue
		var foot := _near(c, Vector3(signf(x) * minf(1.6, c.v._wide * 0.3), 0, Rig.now(p).origin.z + 0.9))
		if foot == Vector3.INF:
			continue
		c.held[key] = h
		var at := _perch(p, x)
		return {"at": at, "yaw": _along(p), "pose": "yard", "yard": p, "x": x, "foot": foot, "up": [Vector3(signf(x) * 0.5, at.y, at.z), at]}
	return {}


## Рея в плане: вправо по ней, куда бы она ни была развёрнута.
static func _run(p: Build.Piece) -> Vector3:
	var a := (Rig.now(p).basis.x * Vector3(1, 0, 1)).normalized()
	return a if a.x > 0.0 else -a


static func _along(p: Build.Piece) -> float:
	var a := _run(p)
	return atan2(-a.z, a.x)


static func _perch(p: Build.Piece, x: float) -> Vector3:
	var a := _run(p)
	return Rig.now(p).origin + a * x + Vector3(-a.z, 0, a.x) * 0.30 - Vector3(0, 1.02, 0)


## Рея поворачивается по ветру - и люди с ней.
func _on_yard(c: Crewed, h: Hand) -> void:
	var p: Build.Piece = h.post.get("yard")
	if p == null or not p in c.v.rig.spars:
		h.til = 0.0
		return
	h.at = _perch(p, h.post.x)
	h.yaw = _along(p)
	h.out = true


func _walk(c: Crewed, dt: float) -> void:
	for h in c.hands:
		if h.way.is_empty():
			continue
		var to: Vector3 = h.way[0]
		var v := to - h.at
		var steep := absf(v.y) > G.flat(v).length() * 1.2
		var go := WALK * (0.75 if steep else 1.0) * dt
		if v.length() <= go:
			h.at = to
			h.way.pop_front()
			if h.way.is_empty():
				_stand(c, h)
				c.t = 0.0
			continue
		h.at += v.normalized() * go
		if not steep:
			h.yaw = lerp_angle(h.yaw, atan2(-v.x, -v.z), 1.0 - exp(-dt * 9.0))
		var pose := "climb" if steep else "walk"
		if pose != h.pose:
			h.pose = pose
			c.t = minf(c.t, 0.05)
		if c.t < dt:
			h.out = _open(c, h.at)
		if h.shown:
			c.host.move(h)


# --- настоящий и рядовой меняются местами


## Рядом с игроком - настоящие. Меняют по одному за раз: вдали тело у обоих одно и то же, вблизи - только пока на него не смотрят.
func _swap(c: Crewed) -> void:
	var s := c.s
	if s and s.host != null or c.hands.is_empty() or c.v.global_position.distance_to(G.player.global_position) > c.v._len * 0.5 + 60.0:
		return
	var me := c.v.global_transform.affine_inverse() * G.player.global_position
	var best: Hand = null
	var bd := NEAR
	for h in c.hands:
		if h.duty == "" or h.duty == "yard" or absf(h.at.y - me.y) > 2.2:
			continue
		var d := h.at.distance_to(me)
		if d < bd and (d > SWAP or d < REACH or not h.shown or unseen(c, h.at)):
			bd = d
			best = h
	if s == null:
		_strangers(c, best, bd, me)
		return
	if best == null:
		return
	if s.mates.size() >= Complement.live(s):
		var far := {}
		var fd := bd + 3.0
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q == null or not Ranks.plain(m) or not q.brain is Mate or not (q.brain as Mate).loose():
				continue
			var at: Vector3 = (q.brain as Mate).post.at
			var d := at.distance_to(me)
			if d > fd and (d > SWAP or not q.visible or unseen(c, at)):
				fd = d
				far = m
		if far.is_empty():
			return
		retire(c, far)
	wake(c, best)


const GUESTS := 8  # столько чужих моряков сверх стоящих на постах бывают настоящими


## Чужое судно: подошёл к моряку - с ним можно говорить, отошёл - он снова рядовой.
func _strangers(c: Crewed, h: Hand, d: float, me: Vector3) -> void:
	var men: Array = G.folk.harbor._men.get(c.trip.id, [])
	c.awake = c.awake.filter(func(e: Array) -> bool: return is_instance_valid(e[1]) and not (e[1] as Person).dead)
	for e: Array in c.awake:
		var q := e[1] as Person
		var b := q.brain as Harbor.Hand
		if b == null:
			c.awake.erase(e)  # ушёл с судна: нанялся к игроку
			return
		var off := b.at.distance_to(me)
		if (off > NEAR + 4.0 or c.awake.size() >= GUESTS and h and off > d + 3.0) and (off > SWAP or unseen(c, b.at)):
			c.awake.erase(e)
			men.erase(q)
			var f := _new(c, e[0])
			f.at = b.at
			f.yaw = b.turn
			f.pose = _pose_of(q)
			f.out = _open(c, f.at)
			f.shown = true
			f.duty = "free"
			f.post = {"at": f.at, "yaw": f.yaw, "pose": f.pose}
			f.til = c.clock + 6.0
			c.roll.append(e[0])
			c.hands.append(f)
			G.folk.people.erase(q)
			q.queue_free()
			swapped += 1
			return
	if h == null or c.awake.size() >= GUESTS or men.is_empty() or not h.way.is_empty():
		return
	var b := Harbor.Hand.new()
	b.ship = c.v
	b.trip = c.trip
	b.at = h.at
	b.turn = h.yaw
	b.doing = {"haul": "haul", "bail": "bail", "swing": "mend", "sew": "sew"}.get(h.pose, "")
	b.rest = "sleep" if h.pose == "sleep" else "sit" if h.pose in ["sit", "eat", "sew"] else ""
	var q := Brain.spawn(G.folk.villages[h.m.village], int(h.m.index), "sailor", c.v.global_transform * h.at, b, true)
	q.pname = h.m.name
	q.hover = 0.0
	q.global_position = c.v.global_transform * h.at
	q._yaw = c.v.global_rotation.y + h.yaw
	q.rotation.y = q._yaw
	q.snap = true
	q.reset_physics_interpolation()
	men.append(q)
	for i in c.roll.size():
		if is_same(c.roll[i], h.m):
			c.roll.remove_at(i)
			break
	c.awake.append([h.m, q])
	_leave(c, h)
	c.hands.erase(h)
	swapped += 1


func unseen(c: Crewed, at: Vector3) -> bool:
	var cam := G.player.camera.global_transform
	var v := c.v.global_transform * (at + Vector3(0, 0.9, 0)) - cam.origin
	return v.length() > 1.5 and v.normalized().dot(-cam.basis.z) < 0.25


## Рядовой становится настоящим там же, где стоял, лицом туда же и за тем же делом.
func wake(c: Crewed, h: Hand) -> Person:
	var s := c.s
	if not G.folk.villages.has(h.m.village):
		return null
	s.ranks.wake(h.m)
	_leave(c, h)
	c.hands.erase(h)
	var b := Mate.new()
	b.m = h.m
	b.s = s
	b.ship = c.v
	var q := Brain.spawn(G.folk.villages[h.m.village], int(h.m.index), str(h.m.work), c.v.global_transform * h.at, b, true)
	b.ghost = false
	q.pname = h.m.name
	b.post = {"at": h.at, "yaw": h.yaw}
	b.keep = {"at": h.post.at, "yaw": h.post.yaw, "pose": h.post.pose, "duty": h.duty, "til": G.sky.time + 0.03}
	q.hover = 0.0
	q.global_position = c.v.global_transform * h.at
	q._yaw = c.v.global_rotation.y + h.yaw
	q.rotation.y = q._yaw
	q.snap = true
	q.reset_physics_interpolation()
	swapped += 1
	return q


## Настоящий становится рядовым, не сходя с места.
func retire(c: Crewed, m: Dictionary) -> void:
	var q := c.s.person(m)
	var h := _new(c, m)
	if q:
		var b := q.brain as Mate
		h.at = b.post.at
		h.yaw = float(b.post.yaw)
		h.pose = _pose_of(q)
		h.out = _open(c, h.at)
		h.shown = q.visible
		h.duty = "free"
		h.post = {"at": h.at, "yaw": h.yaw, "pose": h.pose}
		if h.pose == "walk":
			h.post.pose = "idle"
			if not b._path.is_empty():
				h.way = b._path.duplicate()
				h.post = {"at": b._goal.at, "yaw": b._goal.yaw, "pose": "idle"}
		h.til = c.clock + 6.0
		b._clear_dish()
		c.s._free(q)
		G.folk.people.erase(q)
		q.queue_free()
	m.erase("ashore")
	c.s.ranks.retire(m)
	c.hands.append(h)
	swapped += 1


static func _pose_of(q: Person) -> String:
	match q.state:
		"sleep":
			return "sleep"
		"sit":
			return "eat" if q._dine > 0.0 else "sit"
		"walk":
			return "walk"
		"work":
			return {"haul": "haul", "bail": "bail", "helm": "helm", "cook": "cook", "row": "row", "sew": "sew"}.get(q.toil(), "swing")
	return "idle"


## Настоящий, что ещё недавно был рядовым, доделывает начатое. false - пора жить своей жизнью.
static func hold(b: Mate, q: Person, dt: float) -> bool:
	var k := b.keep
	var over: bool = G.sky.time > float(k.til) and k.duty != "gun" and not (k.duty == "bunk" and night())
	if b.s.alert != "" or over:
		b.keep = {}
		b._goal = {"at": b.post.at, "yaw": b.post.yaw}
		return false
	if not b._walk(q, k, dt, WALK):
		return true
	var pose := str(k.pose)
	b.stride = 0.0
	b.task = {"haul": "haul", "bail": "bail", "swing": "mend", "sew": "sew"}.get(pose, "")
	q.state = "sleep" if pose == "sleep" else "sit" if pose in ["sit", "eat", "sew"] else "work" if b.task != "" else "idle"
	if pose == "eat":
		q.dine(1.0)
	return true
