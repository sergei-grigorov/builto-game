class_name Haulers
extends Tug
## Руки у судна на берегу. На стапель его тянут двумя канатами люди наверху, перехватывая руками; спускают, выбив кувалдами подпорки и
## отойдя в стороны, дальше оно съезжает по полозьям само; лодку толкают плечом у бортов. Нет рук - судно стоит: скорость считается
## отсюда, см. pace(). Тянут свои с отряда или жители деревни, чьё судно, и рядом с ними игрок.

const NEAR := 100.0  # откуда зовут людей
const FAR_OFF := 150.0  # дальше от игрока рук не видно: там дело идёт числами

var how := "warp"  # warp - к стапелю по воде и вверх по полозьям, knock - выбивают подпорки, clear - отошли, push - толкают лодку
var base := Vector3.ZERO  # верх полозьев: здесь стоит первый на канате
var up := Vector3.FORWARD  # куда от него уходят канаты
var who: Array[Person] = []
var village: Dictionary = {}
var shores: Array = []  # подпорки под корпусом: номера в постройках
var gone := false
var _need := 2
var _look := 0.0
var _pulse := 0.0
var _pulse_n := 0.0
var _blow := 0.0
var _hits := 0
var _spots := {}  # куда отошли от борта
var _mute := 0.0
var _draw := 0.0
var _deck: DeckLine = null


## Позвать руки к судну. Одна артель на судно: у неё меняется только дело.
static func call_to(b: Vehicle, how_: String, base_ := Vector3.ZERO, up_ := Vector3.FORWARD) -> Haulers:
	var t: Haulers = b.hands_on if is_instance_valid(b.hands_on) and not b.hands_on.gone else null
	if t == null:
		t = Haulers.new()
		t.v = b
		b.hands_on = t
		t.village = G.folk.villages.get(b.folk, {}) if b.folk != "" else {}
		t._need = Tug.need(b)
		G.folk.add_child(t)
	t.how = how_
	t.base = base_
	t.up = (up_ * Vector3(1, 0, 1)).normalized()
	t._dir = t.up
	t._look = 0.0
	return t


## Игрок так далеко, что ни людей, ни канатов не разглядеть.
func remote() -> bool:
	return v.global_position.distance_to(G.player.global_position) > FAR_OFF


## Собрать, кого не хватает: своих с берега или жителей.
func _muster() -> void:
	who.assign(who.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead and (s == null or not s._aboard(q))))
	var most := maxi(_need, 2)
	if who.size() >= most:
		return
	var at := v.global_position if how != "warp" else base
	if v.helpers or village.is_empty() and v.folk == "":
		for c: Squad in [v.helpers] if v.helpers else [G.folk.squad] + G.folk.fleet.crews():
			if c == null or is_instance_valid(c.tug) and c.tug != self or s != null and c != s:
				continue
			for m: Dictionary in c.mates:
				var q := c.person(m)
				if who.size() >= most or q == null or q in who or q.dead or q.state == "sleep" or c._aboard(q) or m.has("sick") or q.global_position.distance_to(at) > NEAR:
					continue
				s = c
				c.tug = self
				c._free(q)
				who.append(q)
		return
	for q: Person in G.folk.people:
		if who.size() >= most:
			return
		if q in who or not is_same(q.village, village) or q.brain != null or q.kid or q.dead or q.state == "sleep" or q.global_position.distance_to(at) > NEAR:
			continue
		q._drop_steps()
		q._get_up()
		var b := Hand.new()
		b.t = self
		q.brain = b
		who.append(q)


## Стоит ли рядом игрок: его руки тоже в счёт.
func helped() -> bool:
	var p := G.player
	if p.deck == v or p.dead or p.vehicle:
		return false
	var o := v.global_transform.affine_inverse() * p.global_position
	return absf(o.x) < v._wide * 0.5 + 2.6 and absf(o.z) < v._len * 0.5 + 3.0 or how == "warp" and p.global_position.distance_to(base) < 5.0


## Рывок ворота или лебёдки: n рук на sec секунд.
func pulse(n: float, sec: float) -> void:
	_pulse = sec
	_pulse_n = n


## Сколько людей стоит по местам.
func here() -> int:
	var n := _deck.count() if _deck else 0
	for i in who.size():
		var q: Variant = who[i]
		if is_instance_valid(q) and not (q as Person).dead and G.flat((q as Person).global_position - (_place(i).at as Vector3)).length() < (1.9 if _t < 20.0 else 4.5):
			n += 1
	return n


## С какой долей полного хода идёт дело: никого у канатов - ноль.
func pace() -> float:
	if remote():
		return 1.0
	var n := float(here()) + (_pulse_n if _pulse > 0.0 else 0.0) + (1.0 if v.folk == "" and helped() else 0.0)
	if n <= 0.0:
		if _t > 25.0 and _mute <= 0.0 and v.folk == "":
			_mute = 60.0
			G.say(Lang.t("Судно стоит: тянуть его некому. Подойди сам или позови людей на берег"), "bad")
		return 0.0
	return sqrt(clampf(n / _need, 0.0, 1.0))


## Подпорки выбиты, и все отошли от борта. alone - судно спускает сам игрок, он их уже выбил.
func cleared(alone: bool) -> bool:
	if remote() or alone and _t > (0.5 if who.is_empty() else 40.0):
		_drop_shores()
		return true
	if how == "knock":
		return false
	return _t > 8.0 or here() >= who.size()


func _drop_shores() -> void:
	for id: int in shores:
		G.build.knock(id)
	shores.clear()


func seat(m: Dictionary) -> Dictionary:
	var i := who.find(s.person(m)) if s else -1
	return _place(i) if i >= 0 and is_instance_valid(v) else {}


## Место человека: {at, yaw, task, tool, go - с какой скоростью идёт вместе с лодкой}.
func _place(i: int) -> Dictionary:
	var e := 1.0 if i % 2 else -1.0
	var row := i / 2
	if how == "warp":
		var side := up.cross(Vector3.UP)
		var p := base + up * (1.0 + row * 1.1) + side * e * 0.55
		p.y = G.world.top(p.x, p.z)
		return {"at": p, "yaw": atan2(up.x, up.z), "task": "haul"}
	var z := v.global_basis.z
	var x := (v.global_basis.x * Vector3(1, 0, 1)).normalized()
	z = (z * Vector3(1, 0, 1)).normalized()
	var rows := maxi(1, (who.size() + 1) / 2)
	var k := (row + 0.5) / rows - 0.5
	if how == "clear" and _spots.has(i):
		return {"at": _spots[i], "yaw": atan2(x.x * e, x.z * e), "task": ""}
	var at := v.global_position + x * e * (v._wide * 0.5 + 0.55) + z * k * v._len * 0.6
	if how == "push":
		at -= _dir * 0.2 * v._len
		at.y = G.world.top(at.x, at.z)
		return {"at": at, "yaw": atan2(-_dir.x, -_dir.z), "task": "shove", "go": _dir * v.hauled}
	at.y = G.world.top(at.x, at.z)
	var out := {"at": at, "yaw": atan2(x.x * e, x.z * e), "task": "build", "tool": "hammer"}
	if how == "clear":
		out.at = at + x * e * 3.4
		(out.at as Vector3).y = G.world.top(out.at.x, out.at.z)
		_spots[i] = out.at
		out.task = ""
		out.tool = ""
	return out


func _physics_process(dt: float) -> void:
	if gone or not is_instance_valid(v) or v.lost or v.sunk:
		finish()
		return
	_t += dt
	_pulse -= dt
	_mute -= dt
	_look -= dt
	if _look <= 0.0 and not remote() and how != "clear":
		_look = 2.5
		_muster()
	if how == "knock":
		var n := here()
		_blow -= dt * minf(2.0, n * 0.5)
		if n > 0 and _blow <= 0.0:
			# Бьют вразнобой: удар - подпорка, а нет подпорок - клинья под килем.
			_blow = 0.8
			_hits += 1
			G.snd.any("thud", 3, v.global_position, 0.0)
			if not shores.is_empty():
				G.build.knock(shores.pop_back())
			elif _hits >= mini(6, 1 + _need / 2):
				how = "clear"
				_t = 0.0
				G.snd.any("creak", 3, v.global_position, 3.0)
	_deck = null
	if how == "warp" and who.is_empty() and v.folk == "" and DeckLine.able(v) > 0:
		_deck = DeckLine.hold(v, "line", base)  # на берегу никого, все на борту: конец закреплён у стапеля, выбирают с палубы
	if how == "warp":
		_draw -= dt
		if _draw <= 0.0:
			_draw = 0.05
			_lines()
	elif _rope:
		_rope.visible = false


## Два каната от носа к людям наверху.
func _lines() -> void:
	if _rope == null:
		_rope = MeshInstance3D.new()
		_rope.material_override = G.mat("solid")
		_rope.top_level = true
		add_child(_rope)
	var on := here()
	_rope.visible = on > 0 and base.distance_to(G.player.global_position) < 170.0
	if not _rope.visible:
		return
	var u := Shaped.Soup.new()
	var side := up.cross(Vector3.UP)
	var fw := (-v.global_basis.z * Vector3(1, 0, 1)).normalized()
	var end := 1.0 if fw.dot(base - v.global_position) > 0.0 else -1.0  # каким концом судно к берегу
	for e: float in [-1.0, 1.0]:
		if _deck:
			# Коренной кол у верха стапеля, на нём конец.
			var k := base + side * e * 0.55
			k.y = G.world.top(k.x, k.z)
			Props.bar(u, k - base, k + Vector3(0, 0.9, 0) - base, 0.09, 0.07, Color("8a6a45"))
			Props.bar(u, v.global_position + fw * end * v._len * 0.44 + side * e * v._wide * 0.12 + Vector3(0, 0.6, 0) - base, k + Vector3(0, 0.6, 0) - base, 0.024, 0.024, Shaped.ROPE)
			continue
		var last := v.global_position + fw * end * v._len * 0.44 + side * e * v._wide * 0.12 + Vector3(0, 0.6, 0)
		for i in who.size():
			if (i % 2 == 1) != (e > 0.0):
				continue
			var p := (_place(i).at as Vector3) + Vector3(0, 0.95, 0)
			Props.bar(u, last - base, p - base, 0.024, 0.024, Shaped.ROPE)
			last = p
	_rope.mesh = Shaped.to_mesh(u)
	_rope.global_transform = Transform3D(Basis.IDENTITY, base)


## Дело кончено: свои - к своим делам, жители - к своим.
func finish() -> void:
	if gone:
		return
	gone = true
	for q: Variant in who:
		if is_instance_valid(q) and (q as Person).brain is Hand and ((q as Person).brain as Hand).t == self:
			(q as Person).brain.done = true
	if s and s.tug == self:
		s.tug = null
	if is_instance_valid(v) and v.hands_on == self:
		v.hands_on = null
	queue_free()


## Житель у каната: пока дело не кончено, стоит, где поставили.
class Hand:
	extends Brain
	var t: Haulers

	func label(q: Person) -> String:
		return Lang.t("%s, на спуске судна") % q.pname if is_instance_valid(t) and t.how != "warp" else Lang.t("%s, тянет судно") % q.pname

	func drive(q: Person, _dt: float) -> Array:
		tool = ""
		task = ""
		var i := t.who.find(q) if is_instance_valid(t) and not t.gone else -1
		if i < 0:
			done = true
			return [Vector3.ZERO, 0.0]
		return Haulers.stand(self, q, t._place(i))


## Дойти до места и взяться за дело; у идущей лодки - шагать вместе с ней.
static func stand(b: Brain, q: Person, a: Dictionary) -> Array:
	var to := Brain.to(q, a.at)
	var go: Vector3 = a.get("go", Vector3.ZERO)
	if to.length() > (1.2 if a.has("go") else 0.5):
		q.state = "walk"
		return [to.normalized(), 3.2 if to.length() > 4.0 else 1.6 + go.length()]
	b.task = str(a.get("task", "haul"))
	b.tool = Folk.arm(q.village, a.tool) if str(a.get("tool", "")) != "" else ""
	if a.has("go"):
		var w := go + to * 1.2
		if w.length() > 0.12:
			return [w.normalized(), w.length()]
	q._yaw = float(a.yaw)
	q.state = "work" if b.task != "" else "idle"
	return [Vector3.ZERO, 0.0]
