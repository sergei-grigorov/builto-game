class_name Shore
extends RefCounted
## Рядовые на берегу: спаслись с погибшего судна или ждут, пока за ними придёт новое. Сидят у костра, работают и спят. Вид - Figures,
## рядом с игроком - настоящие, как и на палубе (Deckhands).

const SEE := 150.0


class Man extends Figures.Fig:
	var m: Dictionary
	var spot := Vector3.INF
	var to_y := 0.0
	var foot := 0.0
	var til := 0.0
	var seat := false  # место в лагере уже выбрано


class Party:
	var s: Squad
	var host: Figures.Host
	var men: Array[Man] = []
	var at := Vector3.INF  # вокруг чего лагерь
	var spots: Array[Vector3] = []
	var tried := 0
	var t := 0.0
	var turn := 0
	var clock := 0.0


var parties: Array[Party] = []
var swapped := 0
var _t := 0.0


func clear() -> void:
	for c in parties:
		c.host.free_all()
	parties.clear()


func tick(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = 1.0
		_gather()
	for c in parties:
		c.clock += dt
		_walk(c, dt)
		c.t -= dt
		if c.t <= 0.0:
			c.t = 0.25
			_beat(c)


## Кто из рядовых ждёт на суше. Кто в пути - пешком, вплавь или в шлюпке, - того рисует перевоз, см. Passage.
static func roll(s: Squad) -> Array:
	if s.host != null or is_instance_valid(s.vessel):
		return []
	return s.passage.ashore().filter(func(m: Dictionary) -> bool: return not m.get("afloat", false) and not m.has("adrift"))


func _gather() -> void:
	var me := G.player.global_position
	var near := func(s: Squad) -> bool: return s.depot != Vector3.INF and s.depot.distance_to(me) < SEE and not roll(s).is_empty()
	for i in range(parties.size() - 1, -1, -1):
		if not near.call(parties[i].s):
			parties[i].host.free_all()
			parties.remove_at(i)
	for s in G.folk.fleet.crews():
		if not near.call(s) or parties.any(func(c: Party) -> bool: return c.s == s):
			continue
		var c := Party.new()
		c.s = s
		c.host = Figures.Host.new(G.folk, AABB(Vector3(-SEE, -60, -SEE), Vector3(SEE, 60, SEE) * 2.0))
		parties.append(c)


# --- кто где


func _beat(c: Party) -> void:
	var r := roll(c.s)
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
			if h == null:
				h = _new(c, m)
				if c.clock > 3.0 and m.has("at") and G.vec(m.at).distance_to(G.player.global_position) < SEE:
					# Только что ступил на песок: оттуда и идёт.
					h.at = G.vec(m.at)
					h.at.y = maxf(h.at.y, G.world.top(h.at.x, h.at.z))
					h.seat = true
			c.men.append(h)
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


func _new(c: Party, m: Dictionary) -> Man:
	var h := Man.new()
	h.m = m
	var v: Dictionary = G.folk.villages.get(m.village, {})
	if v.is_empty():
		v = G.folk.villages.values()[0]
	h.look = Figures.look(v, int(m.index), str(m.work), "", c.s, m)
	h.phase = h.look.phase
	h.shown = false
	return h


## Лагерь: места раздают по кругу от середины, понемногу за раз; занятые домами, водой и склоном пропускают.
func _camp(c: Party) -> void:
	var home := c.s.depot
	if c.at == Vector3.INF or c.at.distance_to(home) > 4.0:
		c.at = home
		c.spots.clear()
		c.tried = 0
		for h in c.men:
			h.til = 0.0
			h.spot = Vector3.INF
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
	for h in c.men:
		if h.spot == Vector3.INF:
			continue
		var v := (h.spot - h.at) * Vector3(1, 0, 1)
		var go := (2.4 if v.length() > 14.0 else 1.3) * dt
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
	h.m.erase("ashore")
	var b := Mate.new()
	b.m = h.m
	b.s = c.s
	b.shore = c.s.ashore
	var q := Brain.spawn(G.folk.villages[h.m.village], int(h.m.index), str(h.m.work), h.at, b, true)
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
	var h := _new(c, m)
	h.at = q.global_position
	h.yaw = q._yaw
	h.pose = Deckhands._pose_of(q)
	h.shown = true
	h.seat = true
	h.til = c.clock + 5.0
	c.s._free(q)
	G.folk.people.erase(q)
	q.queue_free()
	m.ashore = true
	c.s.ranks.retire(m)
	c.men.append(h)
	swapped += 1
