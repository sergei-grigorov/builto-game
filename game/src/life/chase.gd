class_name Chase
extends RefCounted
## Погоня ногами. Преследователь бежит к игроку, пока видит дорогу, а в дом, на этаж и через пролом идёт по его следу: где прошёл один,
## пройдёт и другой, двери открывает сам, заставленную выламывает. Знает он только то, что видел и слышал: след кончился - ищет по
## комнатам, потом вокруг этого места, а не нашёл - так и говорит (step вернёт пустой ответ, gone станет true).

const EYE := 26.0
const EAR := 8.0
const SEEK := 45.0  # столько ищут, потеряв из виду
const SMASH := 5.0  # сколько ломают дверь
const GAP := 0.6  # между отметками следа
const KEEP := 120

# --- след игрока: один на всех

static var marks: Array = []  # {p, under - под крышей}
static var first := 0  # номер самой старой отметки


static func reset() -> void:
	marks.clear()
	first = 0


static func last() -> int:
	return first + marks.size() - 1


static func mark(i: int) -> Vector3:
	return marks[clampi(i - first, 0, marks.size() - 1)].p


## Раз в четверть секунды: где прошёл игрок. Зовёт Outcry.
static func tread() -> void:
	var p := G.player
	if p.vehicle != null or p.deck != null or p.dead:
		marks.clear()
		return
	var at := p.global_position
	if not marks.is_empty():
		var d := (marks[-1].p as Vector3).distance_to(at)
		if d < GAP or not p.is_on_floor() and d < 2.5:
			return
		if d > 14.0:
			first += marks.size()
			marks.clear()  # перенесли: прежний след никуда не ведёт
	marks.append({"p": at, "under": roofed(at)})
	if marks.size() > KEEP:
		marks.pop_front()
		first += 1


static func roofed(p: Vector3) -> bool:
	return not G.ray(p + Vector3(0, 1.2, 0), p + Vector3(0, 11.0, 0), G.LAYER_BUILD).is_empty()


# --- один преследователь

var gone := false  # искал и не нашёл
var lost := 0.0  # сколько не видит и не слышит
var known := -1  # до какой отметки знает след
var spot := Vector3.INF  # где видел в последний раз
var trip: Trip = null
var stage := "run"  # run - видит, track - по следу, rooms - по комнатам, around - вокруг
var _t := 0.0
var _clear := true
var _in := false
var _hit := 0.0
var _beat := 0.0
var _posts: Array = []
var _look := 0.0
var _said := false
var _left := false  # вышел ли из дома, где его застал крик


func _init() -> void:
	known = last()
	spot = G.player.global_position


## Слышит ли шаги и стук: рядом и если игрок не крадётся.
static func hears(q: Person, far := EAR) -> bool:
	var p := G.player
	var d := q.global_position.distance_to(p.global_position)
	return d < far and not p.want_crouch and (p.ground_speed() > 0.6 or p.hands.busy)


static func sees(q: Person, far := EYE) -> bool:
	return G.folk.culprit.witness([q], far) != null


## Прямая дорога: ни стены, ни этажа между ними.
static func open(q: Person, to: Vector3) -> bool:
	var a := q.global_position
	return absf(a.y - to.y) < 1.3 and G.ray(a + Vector3(0, 0.9, 0), to + Vector3(0, 0.9, 0), G.LAYER_BUILD | G.LAYER_VEHICLE).is_empty()


## Рядом ли игрок, так что можно схватить. Через стену не хватают.
func reach(q: Person, far := 1.9) -> bool:
	return q.global_position.distance_to(G.player.global_position) < far and open(q, G.player.global_position)


## Кадр погони: то же, что отдаёт Brain.drive. Пусто - потерял.
func step(q: Person, dt: float, sp := 4.2) -> Array:
	var me := G.player.global_position
	_t -= dt
	if _t <= 0.0:
		_t = 0.35
		_sense(q, me)
	if not _left:
		_left = true
		if trip == null and roofed(q.global_position) and not open(q, me):
			trip = way_out(q)
	if trip:
		trip.pace = minf(sp, 3.4)
		if _breaking(q, dt):
			return [Vector3.INF, 0.0]
		if not trip.go(q, dt):
			return [Vector3.INF, 0.0]
		trip = null
		_t = 0.0
		q.velocity = Vector3.ZERO
	if gone:
		return []
	if lost <= 0.0:
		stage = "run"
		_posts.clear()
		if _clear or not _in and not roofed(me) and absf(q.global_position.y - me.y) < 2.2:
			var v := Brain.to(q, me)
			if v.length() < 1.15:  # вытянутая рука: ближе ни к чему
				q.state = "idle"
				return [Vector3.ZERO, 0.0]
			q.state = "walk"
			return [v.normalized(), sp if v.length() > 3.0 else minf(sp, 2.8)]
	if stage in ["run", "track"]:
		var go := _track(q, sp)
		if not go.is_empty():
			return go
		stage = "rooms"
		_posts = _rooms(q)
		if not _said and q.global_position.distance_to(me) < 40.0:
			_said = true
			G.snd.say(q, "ask")
			G.say(Lang.t("%s: куда он делся? Ищите!") % q.pname, "bad")
	return _search(q, dt)


func _sense(q: Person, me: Vector3) -> void:
	_in = roofed(q.global_position)
	if sees(q) or hears(q):
		lost = 0.0
		known = last()
		spot = me
	else:
		lost += 0.35
		if known < 0:
			known = last()
	_clear = open(q, me)
	if lost > SEEK:
		gone = true


## По следу: до последней отметки на улице - обычным ходом, дальше ровно там, где прошёл он.
func _track(q: Person, sp: float) -> Array:
	stage = "track"
	if marks.is_empty() or known < first:
		return []
	var at := q.global_position
	var from := -1
	# Стоит ли уже на следе. Берём самую свежую отметку рядом.
	for i in range(mini(known, last()), first - 1, -1):
		if mark(i).distance_to(at) < 1.1:
			from = i
			break
	if from >= known:
		return []
	if from >= 0:
		var way := PackedVector3Array()
		for i in range(from + 1, known + 1):
			way.append(mark(i))
		if lost <= 0.0 and way.size() > 1:
			way.remove_at(way.size() - 1)  # вплотную к нему, но не на его место
		trip = Trip.walk(way)
		return [Vector3.INF, 0.0]
	var door := _by_door(q)
	if not door.is_empty():
		return door
	var to := known
	for i in range(mini(known, last()), first - 1, -1):
		to = i
		if not marks[i - first].under or absf(mark(i).y - at.y) < 1.0 and _in and open(q, mark(i)):
			break
	var v := Brain.to(q, mark(to))
	if v.length() < 1.0:
		if to >= known or absf(mark(to).y - at.y) > 1.6:
			return []  # след этажом выше, а дороги туда не видно
		var way := PackedVector3Array()
		for i in range(to, known + 1):
			way.append(mark(i))
		trip = Trip.walk(way)
		return [Vector3.INF, 0.0]
	q.state = "walk"
	return [v.normalized(), sp]


## Как он попал в комнату, не видели, но комната жилая: к ней ведут своя дверь и лестница.
func _by_door(q: Person) -> Array:
	var end := mark(known)
	for i in range(mini(known, last()), first - 1, -1):
		if not marks[i - first].under:
			return []
	var v := G.folk.at(end, 90.0)
	if v.is_empty():
		return []
	for d: Vector3 in G.folk.dwellings(v):
		if G.flat(d - end).length() > 6.5 or absf(d.y - end.y) > 2.2:
			continue
		var g := Doorway.of(v, d + Vector3(0, 0.4, 0))
		if g.is_empty() or not Doorway.inside(g, end) or Doorway.inside(g, q.global_position):
			continue
		var foot := Brain.to(q, (g.way as PackedVector3Array)[-1])
		if foot.length() > 1.1:
			q.state = "walk"
			return [foot.normalized(), 4.0]
		var way := Doorway.back(g)
		way.append(end.lerp(way[-1], 0.35))
		trip = Trip.walk(way)
		return [Vector3.INF, 0.0]
	# Не жильё: мастерская, лавка, сарай. Ближняя дверь этой постройки, и в неё с улицы.
	var door: Build.Piece = null
	for id in G.build.structure.near(end + Vector3(0, 0.9, 0), 5.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.item == "door" and p.v == null and absf(p.xf.origin.y - end.y - 0.9) < 1.2 and (door == null or G.flat(p.xf.origin - end).length() < G.flat(door.xf.origin - end).length()):
			door = p
	if door == null:
		return []
	var o := door.xf.origin - Vector3(0, door.size.y * 0.5 - 0.05, 0)
	var z := (door.xf.basis.z * Vector3(1, 0, 1)).normalized()
	z *= 1.0 if z.dot(end - o) >= 0.0 else -1.0
	var out := o - z * 1.3
	out.y = G.world.top(out.x, out.z) + 0.03
	if z.dot(q.global_position - o) > 0.0 and roofed(q.global_position):
		return []  # он уже внутри
	var to := Brain.to(q, out)
	if to.length() > 1.1:
		q.state = "walk"
		return [to.normalized(), 4.0]
	trip = Trip.walk(PackedVector3Array([out, o + z * 0.9, end.lerp(o + z * 0.9, 0.35)]))
	return [Vector3.INF, 0.0]


# --- заперто


## Что стоит на следе: дверь, приваленная изнутри, или стенка, поставленная уже после него. Стучит, потом ломает.
func _breaking(q: Person, dt: float) -> bool:
	_look -= dt
	if _hit <= 0.0 and _look > 0.0:
		return false
	_look = 0.12 if _hit <= 0.0 else 0.0
	var p := _barrier(q)
	if p == null:
		_hit = 0.0
		return false
	var at := p.xf.origin
	var f := at - q.global_position
	q._yaw = lerp_angle(q._yaw, atan2(-f.x, -f.z), 1.0 - exp(-dt * 9.0))
	q.velocity = Vector3.ZERO
	q.stroll = 0.0
	if _hit <= 0.0:
		G.snd.say(q, "no")
		G.say(Lang.t("%s: открывай! Сейчас выломаем") % q.pname, "bad")
	_hit += dt
	_beat -= dt
	q.state = "work"
	if q.brain:
		q.brain.task = "stab" if _hit < 1.6 else "hew"
	if _beat <= 0.0:
		_beat = 0.4 if _hit < 1.6 else 0.9
		q._work = 0.0
		G.snd.at("place_wood2" if _hit < 1.6 else "crack", at, 1.0)
		if _hit >= 1.6:
			Fx.burst(at, Color("b98a58"), 6, 1.6, 0.04)
	if _hit >= SMASH:
		_hit = 0.0
		if p.folk > 0:
			var home := G.folk.at(at, 90.0)
			if not home.is_empty():
				Outcry.lose(home, [p.item, p.xf, p.size, p.data.duplicate(true)], false, false)  # навесят заново
		for id in G.build.structure.near(at + f.normalized() * 0.6 - Vector3(0, 0.4, 0), 0.8):
			var o: Build.Piece = G.build.parts.get(id)
			if o and o.folk == 0 and o.v == null and o != p:
				G.build.knock(id, f.normalized() * 1.5)
		if q.brain:
			q.brain.task = ""
		G.build.knock(p.id, f.normalized() * 2.0)
		for n: Node in G.loose.get_children():
			if n is LooseItem and (n as LooseItem).global_position.distance_to(at) < 1.6:
				(n as LooseItem).wake()
				(n as LooseItem).apply_central_impulse((f.normalized() + Vector3(0, 0.4, 0)) * (n as LooseItem).mass * 1.8)
		G.say(Lang.t("Дверь выбита"), "bad")
	return true


func _barrier(q: Person) -> Build.Piece:
	if trip == null or trip._i >= trip.pts.size():
		return null
	var a := q.global_position
	var b := trip.pts[trip._i]
	var d := (b - a).limit_length(1.3)
	if d.length() < 0.05:
		return null
	d = d.normalized() * 1.2
	# Дверь впереди: привалена ли, видно раньше, чем за неё возьмутся.
	for id in trip._doors:
		var o: Build.Piece = G.build.parts.get(id) if id >= 0 else null
		if o and not o.data.get("open", false) and G.flat(o.xf.origin - a).length() < 1.7 and _blocked(o, o.xf.origin - a):
			return o
	var h := G.ray(a + Vector3(0, 0.9, 0), a + d + Vector3(0, 0.9, 0), G.LAYER_BUILD)
	if h.is_empty():
		return null
	var p: Build.Piece = G.build.piece_at(h.collider, h.get("shape", 0))
	if p == null:
		return null
	if p.item == "door":
		return p if not p.data.get("open", false) and _blocked(p, d) else null
	return p if p.folk == 0 and p.v == null else null


## Привалено ли с той стороны.
static func _blocked(door: Build.Piece, d: Vector3) -> bool:
	var at := door.xf.origin + d.normalized() * 0.6 - Vector3(0, 0.5, 0)
	for id in G.build.structure.near(at, 0.75):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p != door and p.folk == 0 and p.item != "door" and G.flat(p.xf.origin - at).length() < 0.45 + p.size.x * 0.5:
			return true
	return G.loose.get_children().any(func(n: Node) -> bool: return n is LooseItem and (n as LooseItem).mass > 7.0 and (n as LooseItem).global_position.distance_to(at) < 0.85)


# --- потерял


## Комнаты того дома, где пропал след.
func _rooms(q: Person) -> Array:
	var out := []
	var v := G.folk.at(spot, 90.0)
	if v.is_empty():
		return out
	var in_ := roofed(spot)
	for d: Vector3 in G.folk.dwellings(v):
		if G.flat(d - spot).length() < 6.5 and absf(d.y - spot.y) < 7.0:
			var g := Doorway.of(v, d + Vector3(0, 0.4, 0))
			# Пропал у самого порога - значит, скорее всего, вошёл.
			if not g.is_empty() and not Doorway.inside(g, q.global_position) and (in_ or G.flat((g.way as PackedVector3Array)[-1] - spot).length() < 3.0):
				out.append({"room": g})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return ((a.room.f as Transform3D).origin).distance_to(spot) < ((b.room.f as Transform3D).origin).distance_to(spot))
	return out.slice(0, 3)


## Вокруг места, где видел в последний раз.
func _around() -> Array:
	var out := []
	var a0 := G.rng.randf() * TAU
	for i in 12:
		var p := spot + Vector3(cos(a0 + i * 2.4), 0, sin(a0 + i * 2.4)) * (6.0 + float(i % 4) * 2.5)
		p.y = G.world.top(p.x, p.z)
		if out.size() < 5 and G.world.water_level(p.x, p.z) < -900.0 and Person.fits(p + Vector3(0, 0.05, 0)):
			out.append({"at": p})
	return out


func _search(q: Person, dt: float) -> Array:
	if _posts.is_empty():
		if stage == "around":
			gone = true
			return []
		var back := _leave(q)
		if back:
			trip = back
			return [Vector3.INF, 0.0]
		stage = "around"
		_posts = _around()
		if _posts.is_empty():
			gone = true
			return []
	var o: Dictionary = _posts[0]
	if o.has("wait"):
		# Осматривается.
		o.wait = float(o.wait) - dt
		q._yaw += dt * 1.6
		q.state = "idle"
		if float(o.wait) <= 0.0:
			_posts.pop_front()
		return [Vector3.ZERO, 0.0]
	if o.has("room"):
		var g: Dictionary = o.room
		var foot: Vector3 = (g.way as PackedVector3Array)[-1]
		if Doorway.inside(g, q.global_position):
			o.wait = 1.8
			return [Vector3.ZERO, 0.0]
		if G.flat(foot - q.global_position).length() < 1.2:
			var way := Doorway.back(g)
			way.append((g.f as Transform3D) * Vector3(float(g.get("mid", 0.0)), float(g.y), float(g.deep) * 0.5))
			trip = Trip.walk(way)
			return [Vector3.INF, 0.0]
		var out := _leave(q)
		if out:
			trip = out
			return [Vector3.INF, 0.0]
		q.state = "walk"
		return [Brain.to(q, foot).normalized(), 2.8]
	var v := Brain.to(q, o.at)
	if v.length() < 1.2 or float(o.get("late", 0.0)) > 9.0:
		o.wait = 1.6
		return [Vector3.ZERO, 0.0]
	o.late = float(o.get("late", 0.0)) + dt
	q.state = "walk"
	return [v.normalized(), 2.8]


## Выйти на улицу. null - уже на улице или дороги не знает.
func _leave(q: Person) -> Trip:
	return way_out(q)


static func way_out(q: Person) -> Trip:
	var at := q.global_position
	if not roofed(at):
		return null
	var v := G.folk.at(at, 90.0)
	if not v.is_empty():
		for d: Vector3 in G.folk.dwellings(v):
			if G.flat(d - at).length() < 6.5 and absf(d.y - at.y) < 2.2:
				var g := Doorway.of(v, d + Vector3(0, 0.4, 0))
				if not g.is_empty() and Doorway.inside(g, at):
					return Trip.walk(Doorway.out(g, at))
	# Дом не из жилых: обратно по следу до первой отметки под открытым небом.
	var from := -1
	for i in range(last(), first - 1, -1):
		if mark(i).distance_to(at) < 1.3:
			from = i
			break
	if from < 0:
		return null
	var way := PackedVector3Array()
	for i in range(from, first - 1, -1):
		way.append(mark(i))
		if not marks[i - first].under:
			return Trip.walk(way)
	return null
