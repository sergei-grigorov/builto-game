class_name Column
extends RefCounted
## Рядовые большого отряда на суше: на марше идут колонной по следу игрока, в лагере сидят, работают и спят вокруг костра. Вид - Figures,
## рядом с игроком - настоящие, как и на палубе (Deckhands).

const SEE := 150.0
const GAP := 1.35  # между рядами
const FIRST := 8.0  # ближе к игроку идут настоящие
const CRUMB := 1.2
const RUN := 4.2
const DEEP := 1.0  # по воде глубже этого колонна не идёт: ждёт на берегу


class Man extends Figures.Fig:
	var m: Dictionary
	var s := -1.0  # сколько прошёл по следу
	var side := 0.0
	var spot := Vector3.INF
	var from := Vector3.INF
	var to_y := 0.0
	var foot := 0.0
	var til := 0.0
	var seat := false  # место в лагере уже выбрано


class Party:
	var s: Squad
	var host: Figures.Host
	var men: Array[Man] = []
	var march := false
	var at := Vector3.INF  # вокруг чего лагерь
	var spots: Array[Vector3] = []
	var tried := 0
	var t := 0.0
	var turn := 0
	var clock := 0.0


var parties: Array[Party] = []
var swapped := 0
var trail: Array = []  # след игрока: [слева, посередине, справа]
var gone := 0.0  # какой длины был след до первой точки
var _t := 0.0
var _still := 0.0  # сколько игрок стоит


func clear() -> void:
	for c in parties:
		c.host.free_all()
	parties.clear()
	trail.clear()
	gone = 0.0


func tick(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = 1.0
		_gather()
	if parties.is_empty():
		trail.clear()
		return
	_track(dt)
	for c in parties:
		c.clock += dt
		_walk(c, dt)
		c.t -= dt
		if c.t <= 0.0:
			c.t = 0.25
			_beat(c)


static func on_land(s: Squad) -> bool:
	return not s.rest.is_empty() and s.host == null and (not s.sea or s.ashore or not is_instance_valid(s.vessel))


static func marching(s: Squad) -> bool:
	var n := 0
	for m: Dictionary in s.mates:
		n += int(m.job == "follow")
	return n * 2 > s.mates.size() and not s.sea


func _gather() -> void:
	var all: Array = [G.folk.squad]
	all.append_array(G.folk.fleet.crews())
	var me := G.player.global_position
	var near := func(s: Squad) -> bool: return on_land(s) and (marching(s) or _home(s) != Vector3.INF and _home(s).distance_to(me) < SEE)
	for i in range(parties.size() - 1, -1, -1):
		if not near.call(parties[i].s):
			parties[i].host.free_all()
			parties.remove_at(i)
	for s: Squad in all:
		if not near.call(s) or parties.any(func(c: Party) -> bool: return c.s == s):
			continue
		var c := Party.new()
		c.s = s
		c.host = Figures.Host.new(G.folk, AABB(Vector3(-SEE, -60, -SEE), Vector3(SEE, 60, SEE) * 2.0))
		parties.append(c)


static func _home(s: Squad) -> Vector3:
	return s.camp.at if s.camp.has("at") else s.depot


# --- след игрока


func _track(dt: float) -> void:
	var p := G.player
	var at := p.global_position
	if p.velocity.length() > 0.4:
		_still = 0.0
	else:
		_still += dt
	if p.deck != null or p.vehicle != null:
		return
	if not trail.is_empty() and G.flat(at - (trail[-1][1] as Vector3)).length() < CRUMB:
		return
	var l := G.world.water_level(at.x, at.z)
	if l > -900.0 and l - G.world.top(at.x, at.z) > DEEP:
		return
	if not trail.is_empty() and G.flat(at - (trail[-1][1] as Vector3)).length() > 25.0:
		trail.clear()  # перенесло: прежний след сюда не ведёт
		for c in parties:
			for h in c.men:
				h.s = -1.0
	var d := ((at - (trail[-1][1] as Vector3)) * Vector3(1, 0, 1)).normalized() if not trail.is_empty() else -p.look() * Vector3(1, 0, 1)
	var side := Vector3(-d.z, 0, d.x) * 0.62
	var row := []
	for k: float in [-1.0, 0.0, 1.0]:
		var q := at + side * k
		q.y = maxf(G.world.top(q.x, q.z), at.y if k == 0.0 else -1e9)
		# Сбоку обрыв или стена: в этом месте идут след в след.
		if k != 0.0 and absf(q.y - at.y) > 0.9:
			q = at
		row.append(q)
	trail.append(row)
	if trail.size() > 220:
		trail.pop_front()
		gone += CRUMB


func _end() -> float:
	return gone + (trail.size() - 1) * CRUMB


## Место на следу: s - сколько пройдено, side - от -1 до 1.
func _on(s: float, side: float) -> Vector3:
	var x := clampf((s - gone) / CRUMB, 0.0, trail.size() - 1.001)
	var i := int(x)
	var k := x - i
	var j := mini(i + 1, trail.size() - 1)
	var e := 2 if side > 0.0 else 0
	var a := (trail[i][1] as Vector3).lerp(trail[i][e], absf(side))
	var b := (trail[j][1] as Vector3).lerp(trail[j][e], absf(side))
	return a.lerp(b, k)


# --- кто где


func _beat(c: Party) -> void:
	var r := c.s.rest
	var same := r.size() == c.men.size()
	if same:
		for i in r.size():
			if not is_same(c.men[i].m, r[i]):
				same = false
				break
	if not same:
		var old := c.men.duplicate()
		c.men.clear()
		for m: Dictionary in r:
			var h: Man = null
			for i in old.size():
				if is_same(old[i].m, m):
					h = old[i]
					old.remove_at(i)
					break
			c.men.append(h if h else _new(m))
	var march := marching(c.s)
	if march != c.march:
		c.march = march
		for h in c.men:
			h.s = -1.0
			h.seat = false
	if not march:
		_camp(c)
	_swap(c)
	var me := G.player.global_position
	for h in c.men:
		h.shown = h.at != Vector3.ZERO and h.at.distance_squared_to(me) < SEE * SEE
	# Узел у игрока: люди в мерках от него, и числа остаются точными далеко от начала мира.
	var o := Vector3(snappedf(me.x, 64.0), 0, snappedf(me.z, 64.0))
	c.host.node.global_position = o
	for h in c.men:
		h.at -= o
	c.host.fill(c.men, G.player.camera.global_position - o)
	for h in c.men:
		h.at += o


func _new(m: Dictionary) -> Man:
	var h := Man.new()
	h.m = m
	var v: Dictionary = G.folk.villages.get(m.village, {})
	if v.is_empty():
		v = G.folk.villages.values()[0]
	h.look = Figures.look(v, int(m.index), str(m.work))
	h.phase = h.look.phase
	h.side = 0.55 + 0.45 * float(int(m.index) % 7) / 6.0
	h.shown = false
	return h


## Лагерь: места раздают по кругу от середины, понемногу за раз; занятые домами, водой и склоном пропускают.
func _camp(c: Party) -> void:
	var home := _home(c.s)
	if home == Vector3.INF:
		return
	if c.at == Vector3.INF or c.at.distance_to(home) > 4.0:
		c.at = home
		c.spots.clear()
		c.tried = 0
	for n in 12:
		if c.spots.size() >= c.men.size() * 1.4 + 6 or c.tried > 900:
			break
		var a := c.tried * 2.39996
		var d := 4.2 + 1.05 * sqrt(float(c.tried))
		c.tried += 1
		var p := home + Vector3(cos(a), 0, sin(a)) * d
		p.y = G.world.top(p.x, p.z)
		if G.world.water_level(p.x, p.z) > p.y - 0.05 or absf(G.world.top(p.x + 0.6, p.z) - p.y) > 0.35 or absf(G.world.top(p.x, p.z + 0.6) - p.y) > 0.35:
			continue
		if G.terrain.loaded(p) and not G.ray(p + Vector3(0, 2.4, 0), p + Vector3(0, 0.25, 0), G.SOLID).is_empty():
			continue
		c.spots.append(p)
	if c.spots.is_empty():
		return
	var me := G.player.global_position
	for n in mini(4, c.men.size()):
		c.turn = (c.turn + 1) % c.men.size()
		var h := c.men[c.turn]
		if h.spot != Vector3.INF or h.seat and c.clock < h.til:
			continue
		var i := int(h.m.index)
		var taken := func(p: Vector3) -> bool: return c.men.any(func(o: Man) -> bool: return o != h and (o.at.distance_squared_to(p) < 0.5 and o.seat or o.spot != Vector3.INF and o.spot.distance_squared_to(p) < 0.5))
		var to := Vector3.INF
		for k in 24:
			var p := c.spots[(i * 7919 + roundi(c.clock / 30.0) * 31 + k * 17) % c.spots.size()]
			if not taken.call(p):
				to = p
				break
		if to == Vector3.INF:
			continue
		h.til = c.clock + 40.0 + float((i * 37) % 60)
		if not h.seat and (h.at == Vector3.ZERO or h.at.distance_to(me) > SEE or not Brain.seen(to + Vector3(0, 1, 0), SEE) and not Brain.seen(h.at + Vector3(0, 1, 0), SEE)):
			h.at = to
			_settle(c, h)
		elif h.seat and Deckhands.night():
			_settle(c, h)  # ночью с места не встают
		else:
			h.spot = to
			h.foot = 0.0
			h.pose = "walk"
		h.seat = true


func _settle(c: Party, h: Man) -> void:
	h.spot = Vector3.INF
	var i := int(h.m.index)
	var d := c.at - h.at
	h.yaw = atan2(-d.x, -d.z)
	if Deckhands.night():
		h.pose = "sleep" if (i + int(G.sky.time)) % 8 else "idle"
		return
	var inner := G.flat(d).length() < 6.5
	h.pose = "sit" if inner else ["swing", "sit", "talk", "bail", "sew", "swing", "idle"][(i + int(c.clock / 90.0)) % 7]
	if h.pose in ["swing", "bail"]:
		h.yaw += PI


func _walk(c: Party, dt: float) -> void:
	var o := c.host.node.global_position
	if c.march and trail.size() > 1:
		var end := _end()
		for k in c.men.size():
			var h := c.men[k]
			var want := end - FIRST - float(k / 2) * GAP - 0.4 * h.side
			var side := h.side * (1.0 if k % 2 else -1.0)
			if h.s < 0.0:
				# Встаёт в строй: где стоял, оттуда ближайшая точка следа, а с начала пути - сразу своё место.
				h.s = maxf(gone, want)
				if h.at != Vector3.ZERO and h.at.distance_to(G.player.global_position) < SEE:
					h.from = h.at
				else:
					h.at = _on(h.s, side)
			if h.from != Vector3.INF:
				var v := _on(h.s, side) - h.from
				if v.length() < 0.4 or v.length() > SEE:
					h.from = Vector3.INF
				else:
					h.from += v.normalized() * minf(v.length(), 2.6 * dt)
					h.at = h.from
					h.yaw = lerp_angle(h.yaw, atan2(-v.x, -v.z), 1.0 - exp(-dt * 7.0))
					_say(c, h, "walk", o)
					continue
			var gap := want - h.s
			if gap < 0.25 or want < gone:
				_say(c, h, "sit" if _still > 45.0 and k % 3 else "idle", o)
				if want < gone and h.s < gone:
					h.s = gone
				continue
			h.s += minf(gap, clampf(gap * 0.9, 1.0, RUN) * dt)
			var p := _on(h.s, side)
			var v := p - h.at
			h.at = p
			if G.flat(v).length() > 0.001:
				h.yaw = lerp_angle(h.yaw, atan2(-v.x, -v.z), 1.0 - exp(-dt * 7.0))
			_say(c, h, "walk", o)
		return
	for h in c.men:
		if h.spot == Vector3.INF:
			continue
		var v := (h.spot - h.at) * Vector3(1, 0, 1)
		var go := 1.3 * dt
		if v.length() < maxf(0.2, go):
			h.at = h.spot
			_settle(c, h)
			c.t = 0.0
			continue
		h.at += v.normalized() * go
		h.yaw = lerp_angle(h.yaw, atan2(-v.x, -v.z), 1.0 - exp(-dt * 7.0))
		h.foot -= go
		if h.foot <= 0.0:
			h.foot = 1.0
			h.to_y = G.world.top(h.at.x, h.at.z)
		h.at.y = lerpf(h.at.y, h.to_y, 1.0 - exp(-dt * 5.0))
		_say(c, h, "walk", o)


func _say(c: Party, h: Man, pose: String, o: Vector3) -> void:
	if pose != h.pose:
		h.pose = pose
		c.t = minf(c.t, 0.05)
	if h.shown and pose == "walk":
		h.at -= o
		c.host.move(h)
		h.at += o


# --- настоящий и рядовой


func _swap(c: Party) -> void:
	var me := G.player.global_position
	var best: Man = null
	var bd := Deckhands.NEAR
	for h in c.men:
		if h.at == Vector3.ZERO:
			continue
		var d := h.at.distance_to(me)
		if d < bd and (d > Deckhands.SWAP or d < Deckhands.REACH or _unseen(h.at)):
			bd = d
			best = h
	if best == null:
		return
	if c.s.mates.size() >= Complement.LIVE:
		var far: Person = null
		var who := {}
		var fd := bd + 3.0
		for m: Dictionary in c.s.mates:
			var q := c.s.person(m)
			if q == null or not Ranks.plain(m) or not q._steps.is_empty() or not q.brain is Mate or not (q.brain as Mate).free_ashore():
				continue
			var d := q.global_position.distance_to(me)
			if d > fd and (d > Deckhands.SWAP or _unseen(q.global_position)):
				fd = d
				far = q
				who = m
		if far == null:
			return
		_retire(c, far, who)
	_wake(c, best)


func _unseen(p: Vector3) -> bool:
	var cam := G.player.camera.global_transform
	var v := p + Vector3(0, 0.9, 0) - cam.origin
	return v.length() > 1.5 and v.normalized().dot(-cam.basis.z) < 0.25


func _wake(c: Party, h: Man) -> void:
	if not G.folk.villages.has(h.m.village):
		return
	c.s.ranks.wake(h.m)
	c.men.erase(h)
	h.m.at = G.arr(h.at)
	h.m.job = "follow" if c.march else "own"
	var b := Mate.new()
	b.m = h.m
	b.s = c.s
	b.shore = c.s.ashore
	var q := Brain.spawn(G.folk.villages[h.m.village], int(h.m.index), str(h.m.work), h.at, b)
	b.ghost = false
	q.pname = h.m.name
	q.global_position = h.at + Vector3(0, 0.05, 0)
	q._yaw = h.yaw
	q.rotation.y = h.yaw
	q.state = "sit" if h.pose in ["sit", "sew"] else "idle"
	q.snap = true
	q.reset_physics_interpolation()
	swapped += 1


func _retire(c: Party, q: Person, m: Dictionary) -> void:
	var h := _new(m)
	h.at = q.global_position
	h.from = h.at if c.march else Vector3.INF
	h.yaw = q._yaw
	h.pose = Deckhands._pose_of(q)
	h.shown = true
	h.seat = not c.march
	h.til = c.clock + 5.0
	if c.march and trail.size() > 1:
		h.s = maxf(gone, _end() - FIRST - float(c.men.size() / 2) * GAP)
	c.s._free(q)
	G.folk.people.erase(q)
	q.queue_free()
	c.s.ranks.retire(m)
	c.men.append(h)
	swapped += 1
