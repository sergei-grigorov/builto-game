class_name Mate
extends Brain
## Спутник: выполняет поручение, прерываясь на еду, отдых и сон. На судне стоит на своём посту.

var m: Dictionary
var s: Squad
var leave := false
var ship: Vehicle = null
var post: Dictionary = {}  # место на судне: {at, yaw}
var _wait := 0.0
var _rest := 0.0
var _think := 0.0
var _shot := 0.0
var _fix := 0.0


func label(q: Person) -> String:
	var t: String = Squad.JOBS.get(m.job, "")
	if is_instance_valid(ship):
		t = Squad.ROLES[m.role]
	if _rest > 0.0:
		t = "отдыхает"
	if q.state == "sleep":
		t = "спит"
	return "%s, %s" % [m.name, t]


func options(a: Acts, q: Person) -> bool:
	a.list.append(Acts.act("Поручить", "@talk", "", 0.0, func() -> void: G.hud.open("squad", q)))
	return true


func hurt(q: Person, who: Node3D) -> void:
	if who == G.player:
		s.mates.erase(m)
		G.say("%s бросает твой отряд" % m.name, "bad")
		q.village.pop = int(q.village.pop) + 1
		leave = true


func drive(q: Person, dt: float) -> Array:
	tool = ""
	task = ""
	if leave:
		var home: Vector3 = q.village.p
		var v := Brain.to(q, home)
		if v.length() < 12.0 or q.global_position.distance_to(G.player.global_position) > 60.0:
			ghost = true
			done = true
		return [v.normalized(), 1.8]
	if m.role != "" and is_instance_valid(ship) and not ship.lost and not ship.sunk:
		return _aboard(q, dt)
	ship = null
	if G.sky.time - float(m.fed) > Squad.MEAL:
		_eat(q)
	var h := G.sky.hour()
	if (h > 22.0 or h < 5.4) and m.job != "guard":
		return _night(q)
	if _rest > 0.0:
		_rest -= dt
		q.state = "sit"
		return [Vector3.ZERO, 0.0]
	if m.job == "follow":
		return _follow(q)
	if m.job == "stay":
		var v := Brain.to(q, G.vec(m.post))
		q.state = "walk" if v.length() > 1.5 else "idle"
		return [v.normalized(), 1.8 if v.length() > 1.5 else 0.0]
	if m.job == "guard":
		return _guard(q, dt)
	if G.sky.rain > 0.6:
		return [Vector3.ZERO, 0.0]
	if q._steps.is_empty():
		_wait -= dt
		if _wait <= 0.0:
			m.tired = float(m.tired) + 1.0
			if float(m.tired) > 9.0:
				m.tired = 0.0
				_rest = 14.0  # присел передохнуть
				return [Vector3.ZERO, 0.0]
			_wait = 2.5
			q._steps = s.work(q, m.job)
			q._on = false
			q._left = 0.0
		return [Vector3.ZERO, 0.0]
	var d := q._follow(dt)
	return [d, (1.4 if q._load.visible else 2.1) if d != Vector3.ZERO else 0.0]


func busy(q: Person) -> bool:
	return not q._steps.is_empty()


func _follow(q: Person) -> Array:
	var me := G.player
	var i := s.mates.find(m)
	var back := me.global_basis if false else Basis(Vector3.UP, me.yaw)
	var goal := me.global_position + back * Vector3((i % 3 - 1) * 1.5, 0, 2.4 + (i / 3) * 1.4)
	var v := Brain.to(q, goal)
	var d := q.global_position.distance_to(me.global_position)
	if d < 3.4 and G.flat(me.velocity).length() < 0.5 or v.length() < 0.6:
		q.state = "idle" if q.state == "walk" else q.state
		return [Vector3.ZERO, 0.0]
	return [v.normalized(), 1.7 if d < 5.0 else 3.4 if d < 12.0 else 4.8]


## Поесть: из запаса отряда, потом из рюкзака игрока.
func _eat(q: Person) -> void:
	for id in Squad.EAT:
		if s.count(id) > 0:
			s.store[id] = s.count(id) - 1
			m.fed = G.sky.time
			_rest = 9.0
			return
	for id in Squad.EAT:
		if G.player.bag.count(id) > 0 and q.global_position.distance_to(G.player.global_position) < 20.0:
			G.player.bag.take(id, 1)
			m.fed = G.sky.time
			_rest = 9.0
			G.say("%s берёт из рюкзака: %s" % [m.name, Items.title(id).to_lower()])
			return
	if G.sky.time - float(m.fed) > Squad.MEAL * 3.0:
		G.say("%s уходит: в отряде нечего есть" % m.name, "bad")
		s.dismiss(q)
	elif G.rng.randf() < 0.002:
		G.say("%s: я бы поел" % m.name)


## Ночь: спят у костра рядом с игроком или у места работы.
func _night(q: Person) -> Array:
	s._free(q)
	var c: Vector3 = G.player.global_position if m.job == "follow" or s.depot == Vector3.INF else s.depot
	var f := G.fires.near_lit(c, 16.0)
	if f:
		c = f.global_position
	var a := float(s.mates.find(m)) * 1.05 + 0.6
	var bed := c + Vector3(cos(a), 0, sin(a)) * 2.4
	var v := Brain.to(q, bed)
	if v.length() > 1.0 and q.state != "sleep":
		q.state = "walk"
		return [v.normalized(), 1.8]
	if q.state != "sleep" and v.length() <= 1.0:
		q.home = q.global_position
		q.state = "sit" if G.sky.hour() < 23.0 and G.sky.hour() > 12.0 else "sleep"
	return [Vector3.ZERO, 0.0]


## Стрелок: бьёт хищников и налётчиков, на своих не поднимает лук.
func _target(q: Person, far: float) -> Node3D:
	var best: Node3D = null
	var bd := far
	for c in G.fauna.list:
		if c.dead or c.tame or c.state != "hunt":
			continue
		var d := c.global_position.distance_to(q.global_position)
		if d < bd:
			bd = d
			best = c
	for o in G.folk.people:
		if o.brain is War.Warrior and (o.brain as War.Warrior).attack and not o.dead and not (o.brain as War.Warrior).retreat:
			var d := o.global_position.distance_to(q.global_position)
			if d < bd:
				bd = d
				best = o
	return best


func _shoot(q: Person, dt: float, far: float) -> bool:
	_shot -= dt
	var t := _target(q, far)
	if t == null:
		return false
	tool = "bow"
	task = "aim"
	var v := Brain.to(q, t.global_position)
	q._yaw = lerp_angle(q._yaw, atan2(-v.x, -v.z), 1.0 - exp(-dt * 8.0))
	if _shot < 0.0:
		_shot = 2.0
		var from := q.global_position + Vector3(0, 1.4, 0) + v.normalized() * 0.6
		var to := t.global_position + Vector3(0, 0.7, 0)
		var fly := from.distance_to(to) / 30.0
		Shot.fire(from, (to + Vector3(0, 4.9 * fly * fly, 0) - from).normalized() * 30.0, "arrow", 20.0, q)
		G.snd.at("bow", from)
	return true


func _guard(q: Person, dt: float) -> Array:
	if _shoot(q, dt, 26.0):
		return [Vector3.ZERO, 0.0]
	var p := G.vec(m.get("post", G.arr(q.global_position)))
	_think -= dt
	if _think < 0.0:
		_think = G.rng.randf_range(5.0, 11.0)
		var a := G.rng.randf() * TAU
		m.walk = G.arr(p + Vector3(cos(a), 0, sin(a)) * G.rng.randf_range(3.0, 8.0))
	var v := Brain.to(q, G.vec(m.get("walk", G.arr(p))))
	q.state = "walk" if v.length() > 1.0 else "idle"
	return [v.normalized(), 1.3 if v.length() > 1.0 else 0.0]


# --- на борту


func riding() -> bool:
	return m.role != "" and is_instance_valid(ship) and not post.is_empty()


func _aboard(q: Person, dt: float) -> Array:
	if post.is_empty():
		post = _station()
		q.reset_physics_interpolation()
	q.global_position = ship.global_transform * (post.at as Vector3)
	q._yaw = ship.global_rotation.y + float(post.yaw)
	q.velocity = Vector3.ZERO
	if G.sky.time - float(m.fed) > Squad.MEAL:
		_eat(q)
	match str(m.role):
		"helm":
			_steer(q, dt)
		"sail":
			_sailor(q, dt)
		"cook":
			_cook(q, dt)
		"guard":
			if not _shoot(q, dt, 34.0):
				q.state = "idle"
		"gun":
			_gunner(q, dt)
	return [Vector3.ZERO, 0.0]


## Пост на судне: у штурвала, у мачты, у пушки, на носу. Выбираем палубу под открытым небом.
func _station() -> Dictionary:
	var at := Vector3.ZERO
	var yaw := 0.0
	var want := Vector3(0, 0, 0)
	var n := s.mates.find(m)
	match str(m.role):
		"helm":
			for p in ship.parts:
				if p.item == "helm":
					want = p.xf.origin + Vector3(0, 0, 0.75)
		"sail":
			for p in ship.parts:
				if p.item == "mast" and p.data.get("step", "") != "bow":
					want = p.xf.origin + Vector3(0.7 if n % 2 else -0.7, 0, 0.6)
		"gun":
			for p in ship.parts:
				if p.item == "cannon":
					want = p.xf.origin + p.xf.basis.z * 1.1
					yaw = p.xf.basis.get_euler().y
		"guard":
			want = Vector3(0.4, 0, -ship._len * 0.28)
		"cook":
			want = Vector3(-0.5, 0, ship._len * 0.16)
	want.z = clampf(want.z, -ship._len * 0.42, ship._len * 0.42)
	# Ноги на палубе: луч сверху вниз сквозь пустоту до первой доски.
	var top := ship.global_transform * Vector3(want.x, 9.0, want.z)
	var best := -INF
	for i in 4:
		var o := top + ship.global_basis * Vector3((i % 2) * 0.4 - 0.2, 0, (i / 2) * 0.4 - 0.2)
		var from := o
		for k in 5:
			var h := G.ray(from, o - Vector3(0, 14, 0), G.LAYER_VEHICLE)
			if h.is_empty():
				break
			var p := ship.piece_at(h.shape) if h.collider == ship else null
			if p and (p.data.get("form", "") == "deck" or p.item in ["plank", "plank_dark"] and p.data.get("form", "") == ""):
				var l := ship.global_transform.affine_inverse() * (h.position as Vector3)
				if l.y > best:
					best = l.y
					at = l
				break
			from = (h.position as Vector3) - Vector3(0, 0.06, 0)
	if best == -INF:
		at = Vector3(want.x, 0.4, want.z)
	return {"at": at + Vector3(0, 0.02, 0), "yaw": yaw}


## Рулевой держит курс. Идти или стоять, решает игрок.
func _steer(q: Person, dt: float) -> void:
	q.state = "work"
	task = "helm"
	if G.player.vehicle == ship:
		return
	ship.driven = s.go
	if not s.go:
		ship.throttle = move_toward(ship.throttle, 0.0, dt)
		return
	ship.moored = false
	var off := angle_difference(ship.global_rotation.y, s.course)
	# Мель впереди: отворачивает сам.
	var fw := -ship.global_basis.z
	for a: float in [0.0, 0.5, -0.5]:
		var p := ship.global_position + fw.rotated(Vector3.UP, a) * (ship._len * 0.5 + 14.0)
		var l := G.world.water_level(p.x, p.z)
		if l < -900.0 or l - G.world.top(p.x, p.z) < 1.0:
			off += -1.4 if a >= 0.0 else 1.4
			break
	ship._steer = move_toward(ship._steer, clampf(-off * 1.6, -1.0, 1.0), dt * 2.0)
	ship.throttle = move_toward(ship.throttle, 0.8, dt * 0.5)


## Матрос: паруса по ветру, вода за борт, доски в пробоины.
func _sailor(q: Person, dt: float) -> void:
	q.state = "idle"
	var r := ship.rig
	var w := r._wind()
	var fw := Vector3(0, 0, -1)
	if ship.water > 0.03:
		q.state = "work"
		task = "bail"
		var room := {}
		for o in ship.bilge.rooms:
			if room.is_empty() or float(o.water) > float(room.water):
				room = o
		if not room.is_empty():
			room.water = maxf(0.0, float(room.water) - dt * 0.05)
			ship.bilge.total(ship)
	_fix -= dt
	if _fix < 0.0:
		_fix = 7.0
		_plug()
	for p: Build.Piece in r.spars + r.lines.filter(func(l: Build.Piece) -> bool: return l.data.role == "stay"):
		if not p.data.has("sail"):
			continue
		var up := float(p.data.get("up", 0.0))
		var want := 1.0 if s.go and G.sky.wind < 0.85 else 0.35 if s.go else 0.0
		if absf(up - want) > 0.02:
			p.data.up = move_toward(up, want, dt * 0.12)
			task = "bail"
			q.state = "work"
		if p.fix == "yard":
			var best := 0.0
			var bf := -INF
			var rest: Vector3 = p.xf.basis.x
			for k in 13:
				var a := -Rig.SWING + Rig.SWING * k / 6.0
				var n := rest.rotated(Vector3.UP, a).cross(Vector3.UP).normalized()
				var f := w.dot(n) * n.dot(fw)
				if f > bf:
					bf = f
					best = a
			p.data.turn = move_toward(float(p.data.get("turn", 0.0)), best, dt * 0.25)
		elif p.fix == "boom" or p.data.get("role", "") == "stay":
			# Шкот: чем острее к ветру, тем туже.
			var k := clampf(0.5 + w.normalized().dot(fw) * 0.5, 0.0, 1.0)
			p.data.sheet = move_toward(float(p.data.get("sheet", 0.5)), lerpf(0.16, 1.15, k), dt * 0.2)


func _plug() -> void:
	if ship.bilge.holes.is_empty() or ship.bilge.ship == null:
		return
	var have := s.count("plank") > 0 or G.player.bag.count("plank") > 0
	if not have:
		return
	var y := Yard.ship_of(ship.piece_at(ship.shape_owner_get_shape_index(ship.bilge.keel_piece.owner_id, 0))) if ship.bilge.keel_piece else null
	if y == null:
		return
	var p := s.next_part(y, "skin")
	if p.is_empty():
		return
	if s.count("plank") > 0:
		s.store.plank = s.count("plank") - 1
	else:
		G.player.bag.take("plank", 1)
	ship.attach("plank", p.xf, p.size, p.data)
	Yard.touch()
	G.snd.at("nail", (p.xf as Transform3D).origin)
	G.say("%s заделывает пробоину" % m.name, "ok")


## Кок: сырое превращает в обед для всей команды.
func _cook(q: Person, dt: float) -> void:
	q.state = "work"
	task = "cook"
	_fix -= dt
	if _fix > 0.0:
		return
	_fix = 60.0
	for raw: String in ["meat", "fish_cod", "fish_trout", "fish_carp", "potato", "carrot", "cabbage", "mushroom", "grain", "corn"]:
		var from_bag := s.count(raw) == 0 and G.player.bag.count(raw) > 0
		if s.count(raw) > 0 or from_bag:
			if from_bag:
				G.player.bag.take(raw, 1)
			else:
				s.store[raw] = s.count(raw) - 1
			s.add("bread" if raw == "grain" else "meat_cooked" if raw == "meat" else "fish_cooked" if raw.begins_with("fish") else raw, 1)
			if G.player.food < 70.0 and G.player.deck == ship:
				G.player.food = minf(100.0, G.player.food + 24.0)
				G.say("%s: обед готов, ешь горячим" % m.name, "ok")
			return


## Артиллерист заряжает и бьёт по приказу или по налётчикам на берегу.
func _gunner(q: Person, dt: float) -> void:
	q.state = "work"
	task = "bail"
	_fix -= dt
	for p in ship.parts:
		if p.item != "cannon":
			continue
		if not p.data.get("load", false):
			if _fix < 0.0:
				_fix = 5.0
				var b := G.player.bag
				if s.count("gunpowder") >= 2 and s.count("stone") >= 1:
					s.spend({"gunpowder": 2, "stone": 1})
					p.data.load = true
				elif b.count("gunpowder") >= 2 and b.count("stone") >= 1:
					b.take("gunpowder", 2)
					b.take("stone", 1)
					p.data.load = true
			return


func fire_all() -> int:
	var n := 0
	for p in ship.parts:
		if p.item != "cannon" or not p.data.get("load", false):
			continue
		var t := ship.global_transform * p.xf
		var f := -t.basis.z
		if f.dot(G.player.look()) < 0.2:
			continue  # этот борт смотрит в другую сторону
		p.data.load = false
		n += 1
		G.snd.at("boom", t.origin, 6.0)
		Fx.dust(t.origin + f * 0.9, 2.2, Color("d8d4cc"))
		Shot.fire(t.origin + f * 0.9 + Vector3(0, 0.25, 0), (f + Vector3(0, 0.06, 0)).normalized() * 70.0, "ball", 260.0, null)
		ship.apply_central_impulse(-f * 900.0)
	return n
