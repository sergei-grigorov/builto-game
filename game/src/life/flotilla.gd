class_name Flotilla
extends RefCounted
## Эскадра: у каждого судна своя команда и капитан. Суда идут за флагманом колонной, держат дистанцию, расходятся со всеми, кто
## рядом, и по приказу встают, чтобы переправить груз шлюпкой.

const GAP := 22.0  # чистая вода между судами, м
static var NAMES: Array[String] = Lang.list(["Заря", "Чайка", "Надежда", "Буревестник", "Ласточка", "Альбатрос", "Беркут", "Северянка", "Удача", "Комета"])

var others: Array[Squad] = []  # команды остальных судов
var line := false  # идём строем
var wedge := false  # клином, а не колонной
var halted := 0.0  # эскадра стоит, пока ходит шлюпка: сколько ещё ждать самое большее
var _was: Array = []  # кто шёл до остановки


## Все судовые команды: первая - основная.
func crews() -> Array[Squad]:
	var out: Array[Squad] = [G.folk.crew]
	out.append_array(others)
	return out


func of(v: Vehicle) -> Squad:
	for s in crews():
		if v != null and is_instance_valid(s.vessel) and s.vessel == v:
			return s
	return null


## Кто ведёт: судно, на котором игрок, иначе судно основной команды.
func lead() -> Squad:
	for v: Variant in [G.player.vehicle, G.player.deck]:
		if is_instance_valid(v):
			var me := of(v as Vehicle)
			if me:
				return me
	return G.folk.crew


func title(s: Squad) -> String:
	if s.name == "":
		var used := crews().map(func(c: Squad) -> String: return c.name)
		for n in NAMES:
			if not n in used:
				s.name = n
				break
	return s.name


## Свои суда на воде без команды - на них можно назначить капитана.
func free_ships(near := 260.0) -> Array[Vehicle]:
	var out: Array[Vehicle] = []
	for n in G.game.vehicles.get_children():
		var v := n as Vehicle
		if v and v.folk == "" and not v.lost and not v.sunk and v.stowed == null and v._len > 6.0 and v._wheels.is_empty() and not v.held and (v._afloat or _wet(v)) and of(v) == null and v.global_position.distance_to(G.player.global_position) < near:
			out.append(v)
	return out


## Вдали судно спит и о воде не знает: смотрим по карте глубин.
static func _wet(v: Vehicle) -> bool:
	var p := v.global_position
	var l := G.world.water_level(p.x, p.z)
	return l > -900.0 and l - G.world.height(p.x, p.z) > 1.0 and absf(l - p.y) < 3.0


## Капитан принимает судно: у него теперь своя команда.
func appoint(m: Dictionary, from: Squad, v: Vehicle) -> String:
	if of(v):
		return Lang.t("У этого судна уже есть капитан")
	if from.vessel and from.mates.size() < 2:
		return Lang.t("Тогда на прежнем судне никого не останется")
	var s := Squad.new(true)
	s.vessel = v
	s._vessel_at = v.global_position
	s.depot = v.global_position
	others.append(s)
	from.move(m, s, "helm")
	m.cap = true
	s.set_role(m, "helm", v)
	return Lang.t("%s - капитан судна «%s». Переведи к нему людей: для полного хода нужно %d") % [m.name, title(s), int(v.hands())]


## Поставить людей на судно: первый без капитана становится рулевым, остальные получают то дело, где рук не хватает.
func assign(list: Array, v: Vehicle) -> String:
	var s := of(v)
	if s == null:
		s = G.folk.crew if G.folk.crew.mates.is_empty() or G.folk.crew.mates.all(func(m: Dictionary) -> bool: return m in list) else Squad.new(true)
		if s != G.folk.crew:
			others.append(s)
		s.vessel = v
		s._vessel_at = v.global_position
		s.depot = v.global_position
		s.ashore = false
	var bad := ""
	for m: Dictionary in list:
		var from := holder(m)
		if from == null:
			continue
		if from == s:
			s.set_role(m, m.role if str(m.role) != "" else s.wanted(), v)
			continue
		bad = from.move(m, s)
		if bad != "":
			break
	return bad if bad != "" else Lang.t("На «%s» теперь %d чел., для полного хода нужно %d") % [title(s), s.heads(), int(v.hands())]


## В каком месте числится человек.
func holder(m: Dictionary) -> Squad:
	for s: Squad in [G.folk.squad] + crews():
		for o: Dictionary in s.mates:
			if is_same(o, m):
				return s
	return null


func tick(dt: float) -> void:
	for s: Squad in others.duplicate():
		s.tick(dt)
		if s.mates.is_empty() and s.rest.is_empty():
			others.erase(s)
	if halted > 0.0:
		halted -= dt
		var busy := crews().any(func(s: Squad) -> bool: return s.boats.any(func(b: Lighter) -> bool: return not b.errand.is_empty()))
		if halted <= 0.0 or not busy:
			_resume()
	var me := lead()
	for s in crews():
		if s != me and line and s.vessel and me.vessel and s.court.mutiny.riot.is_empty():
			# Паруса и якорь - как у флагмана.
			s.go = not me.vessel.moored and halted <= 0.0
			s.canvas = me.canvas


## Встать всем, пока шлюпка в пути.
func halt() -> void:
	if halted > 0.0:
		halted = 240.0
		return
	halted = 240.0
	_was.clear()
	for s in crews():
		if s.vessel and s.go:
			_was.append(s)
		s.go = false
		if s.vessel:
			s.vessel.driven = false
			s.vessel.throttle = 0.0


func _resume() -> void:
	halted = 0.0
	for s: Squad in _was:
		if s.vessel:
			s.go = true
	_was.clear()
	G.say(Lang.t("Шлюпка поднята, груз на месте. Идём дальше"), "ok")


## Физика строя: шаг каждого ведомого.
func sail(dt: float) -> void:
	var me := lead()
	if me.vessel == null or not is_instance_valid(me.vessel):
		return
	var prev := me.vessel
	var i := 0
	for s in crews():
		if s == me or s.vessel == null or not is_instance_valid(s.vessel) or s.vessel.lost or s.vessel.sunk:
			continue
		s.vessel.led = false
		if not line or s.ashore or not s.vessel.tow.is_empty() or s.vessel.stuck or s.vessel.docked:
			continue
		if not s.mates.any(func(m: Dictionary) -> bool: return m.role == "helm"):
			continue
		_keep(s, me.vessel if wedge else prev, me.vessel, dt, i)
		prev = s.vessel
		i += 1


## Держать место за впереди идущим.
func _keep(s: Squad, a: Vehicle, flag: Vehicle, dt: float, i := 0) -> void:
	var v := s.vessel
	v.led = true
	var fw := (-v.global_basis.z * Vector3(1, 0, 1)).normalized()
	var lead_fw := (-a.global_basis.z * Vector3(1, 0, 1)).normalized()
	var spot := a.global_position - lead_fw * ((a._len + v._len) * 0.5 + GAP)
	if wedge:
		# Клин: уступами назад и в стороны от флагмана, по очереди на каждый борт.
		var rank := i / 2 + 1
		spot = flag.global_position - lead_fw * rank * (flag._len * 0.5 + v._len * 0.5 + 8.0) + lead_fw.cross(Vector3.UP) * (1.0 if i % 2 == 0 else -1.0) * rank * ((flag._wide + v._wide) * 0.5 + GAP + 4.0)
	var to := (spot - v.global_position) * Vector3(1, 0, 1)
	var va := a.linear_velocity * Vector3(1, 0, 1)
	var far := to.length()
	var most := 8.0 * clampf(s.pace(v), 0.4, 1.0) * (1.0 - 0.38 * v.foul)
	var vd := va + to.normalized() * minf(far * 0.14, 3.2)
	if va.length() < 0.5 and far < 7.0 or halted > 0.0:
		vd = Vector3.ZERO
	var free := clear(v, vd, dt)
	vd = (free[0] as Vector3).limit_length(most)
	vd = _deep(v, vd)
	v.moored = vd.length() < 0.15 and (flag.moored or halted > 0.0)
	v.driven = false
	if v.freeze:
		# За краем подгруженного мира судно просто скользит по воде, но от чужого борта отходит и там.
		v.global_position += (vd + (free[1] as Vector3)) * dt
		if vd.length() > 0.3:
			v.global_rotation = Vector3(0, lerp_angle(v.global_rotation.y, atan2(-vd.x, -vd.z), 1.0 - exp(-dt * 0.5)), 0)
		return
	var face := vd if vd.length() > 0.5 else lead_fw
	var turn := clampf(fw.signed_angle_to(face.normalized(), Vector3.UP), -1.0, 1.0)
	v.angular_velocity.y = lerpf(v.angular_velocity.y, turn * 0.36 * clampf(0.35 + v.linear_velocity.length() * 0.3, 0.35, 1.0), 1.0 - exp(-dt * 1.6))
	var want := fw * maxf(0.0, vd.dot(fw)) * (1.0 - 0.35 * absf(turn)) + (free[1] as Vector3)
	v.apply_central_force((want - v.linear_velocity * Vector3(1, 0, 1)) * v.mass * 0.6)


## Разойтись со всеми судами вокруг: [скорость с поправкой, боковой отжим].
static func clear(v: Vehicle, vd: Vector3, _dt: float) -> Array:
	var push := Vector3.ZERO
	for n in G.game.vehicles.get_children():
		var o := n as Vehicle
		if o == null or o == v or o.lost or o.stowed != null or not o._wheels.is_empty() or o._len < 3.0 or o.has_meta("grab") or o.has_meta("prey"):
			continue
		var rel := (v.global_position - o.global_position) * Vector3(1, 0, 1)
		if rel.length() > (o._len + v._len) * 0.5 + 60.0:
			continue
		# Ближайшие точки двух корпусов, как двух отрезков.
		var ax := (o.global_basis.z * Vector3(1, 0, 1)).normalized() * o._len * 0.5
		var bx := (v.global_basis.z * Vector3(1, 0, 1)).normalized() * v._len * 0.5
		var c := Geometry3D.get_closest_points_between_segments(o.global_position * Vector3(1, 0, 1) - ax, o.global_position * Vector3(1, 0, 1) + ax, v.global_position * Vector3(1, 0, 1) - bx, v.global_position * Vector3(1, 0, 1) + bx)
		var d := c[1] - c[0]
		var gap := d.length() - (o._wide + v._wide) * 0.5
		var out := d.normalized() if d.length() > 0.3 else rel.normalized()
		if gap < 9.0:
			push += out * (9.0 - gap) * 0.28
		# Идём прямо на него: гасим ход в его сторону и берём в обход.
		var vo := o.linear_velocity * Vector3(1, 0, 1)
		var toward := (vd - vo).dot(-out)
		if toward > 0.0 and gap < 9.0 + toward * 7.0:
			var k := clampf(1.0 - gap / (9.0 + toward * 7.0), 0.0, 1.0)
			vd += out * toward * k
			var side := out.cross(Vector3.UP)
			vd += side * (1.0 if side.dot(vd) >= 0.0 else -1.0) * toward * k * 0.6
	return [vd, push.limit_length(2.6)]


## Мель впереди - в обход по глубокой воде.
static func _deep(v: Vehicle, vd: Vector3) -> Vector3:
	if vd.length() < 0.3:
		return vd
	var need := maxf(1.2, v.draft() + 0.35)
	for a: float in [0.0, 0.5, -0.5, 1.1, -1.1, 1.8, -1.8]:
		var w := vd.rotated(Vector3.UP, a)
		var ok := true
		for r: float in [0.5, 1.0]:
			var p := v.global_position + w.normalized() * (v._len * 0.5 + 24.0 * r)
			if Seaway.depth(p) < need:
				ok = false
				break
		if ok:
			return w * (1.0 if a == 0.0 else 0.7)
	return Vector3.ZERO


# --- приказы


## Приказ всей эскадре.
func command(what: String) -> String:
	var me := lead()
	var out := ""
	match what:
		"line", "wedge":
			if others.is_empty():
				return Lang.t("Судно одно: назначь капитана на второе")
			var same := line and wedge == (what == "wedge")
			line = not same
			wedge = what == "wedge"
			for s in others:
				s.go = false
				if s.vessel:
					s.vessel.led = false
			return Lang.t("Строй распущен, каждое судно само по себе") if not line else Lang.t("Строимся клином, ты на острие") if wedge else Lang.t("Строимся в колонну за тобой")
		"go", "slow", "stop", "moor", "ladder", "boat_down", "boat_up", "hold", "course", "long", "full", "half", "furl", "left", "right":
			if line or what == "long":
				out = me.command(what)
			else:
				for s in crews():
					out = s.command(what)
		_:
			for s in crews():
				if s.vessel:
					var r := s.command(what)
					out = r if out == "" else out
	return out


## Залп эскадры: все бьют по одному месту - туда, куда смотрит игрок.
func fire() -> int:
	var n := 0
	var ours := 0
	last = {}
	var to := Gunlaying.sight(G.player.eye(), G.player.look(), G.player.deck if is_instance_valid(G.player.deck) else null)
	for s in crews():
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and is_instance_valid((q.brain as Mate).ship):
				n += (q.brain as Mate).fire_all(to)
				var got := (q.brain as Mate).last
				ours += int(got.get("ours", 0))
				if last.is_empty() or int(got.n) + int(got.wait) > 0:
					last = got
				break
	if not last.is_empty():
		last.ours = ours
	return n


var last := {}


## Переправить груз между судами шлюпкой. fetch - привезти к себе.
func deliver(s: Squad, to: Squad, id: String, n: int, fetch: bool) -> String:
	if s.vessel == null or to.vessel == null:
		return Lang.t("Нет судна")
	if s.vessel.global_position.distance_to(to.vessel.global_position) > 220.0:
		return Lang.t("Суда далеко друг от друга: сойдитесь ближе двухсот метров")
	if s.ashore or not s.boats.is_empty():
		return Lang.t("Шлюпка занята")
	var from := to if fetch else s
	n = mini(n, Hold.count(from.vessel, id))
	if n <= 0:
		return Lang.t("В трюме «%s» этого нет") % title(from)
	var men := s.mates.filter(func(m: Dictionary) -> bool: return m.role != "helm" and s._aboard(s.person(m)))
	if men.is_empty():
		return Lang.t("Послать некого: на судне только рулевой")
	var own := s.boat_for(1)
	if own.is_empty():
		return Lang.t("Шлюпок на борту нет, и плот связать не из чего: нужны 5 брёвен или 12 досок и верёвка в трюме")
	halt()
	if not fetch:
		n -= Hold.take_many(s.vessel, id, n)
	var who: Array = men.slice(0, 4)
	for m: Dictionary in who:
		var q := s.person(m)
		s._free(q)
		var b := q.brain as Mate
		b.shore = true
		b.ship = null
		b.post = {}
	var l := Lighter.launch(s, who, to.vessel.global_position, 0, own[0])
	l.errand = {"to": to, "id": id, "n": n, "fetch": fetch}
	l._step = "wait"
	s.boats.append(l)
	return Lang.t("Эскадра, в дрейф! Шлюпка идёт на «%s»: %s, %d") % [title(to), Lang.low(Items.title(id)), n]


func save() -> Dictionary:
	return {"line": line, "wedge": wedge, "crews": others.map(func(s: Squad) -> Dictionary: return s.save())}


func restore(d: Dictionary) -> void:
	line = d.get("line", false)
	wedge = d.get("wedge", false)
	others.clear()
	for q: Dictionary in d.get("crews", []):
		var s := Squad.new(true)
		s.restore(q)
		others.append(s)
