class_name Raid
extends RefCounted
## Абордаж. Пират подходит борт к борту, стягивает суда кошками, трое перелезают на палубу, спускаются к ящикам и носят груз к себе
## на руках. Кто дал отпор, с тем дерутся; потеряли двоих - уходят. Канаты лопнули или груз не вынесли - он остаётся, где лежал.

const GAP := 1.9  # с такого просвета между бортами перелезают
const BIT := 8  # столько штук уносят за раз
const LONG := 150.0  # дольше не возятся

var k: Skipper
var foe: Vehicle
var step := "hook"  # hook - стягивают борта, loot - грабят, back - уходят к себе
var fight := false  # получили отпор
var loot: Array = []  # уже на палубе пирата: [что, сколько]
var side := 1.0
var _t := 0.0
var _held := 0.0
var _loose := 0.0
var _of: Variant = null  # какой ящик выносят: на весь трюм их троих не хватит
var _rope: MeshInstance3D = null


func _init(k_: Skipper, foe_: Vehicle) -> void:
	k = k_
	foe = foe_
	side = 1.0 if (foe.global_transform.affine_inverse() * k.v.global_position).x >= 0.0 else -1.0
	G.say(Lang.t("Пираты бросили кошки и подтягиваются к борту!"), "bad")
	for q in k.men:
		if is_instance_valid(q) and q.brain is Skipper.Deckhand and not (q.brain as Skipper.Deckhand).helm:
			(q.brain as Skipper.Deckhand).raid = self


## Просвет между бортами.
func gap() -> float:
	var o := foe.global_transform.affine_inverse() * k.v.global_position
	return maxf(0.0, absf(o.x) - (foe._wide + k.v._wide) * 0.5) + maxf(0.0, absf(o.z) - (foe._len + k.v._len) * 0.35)


func raiders() -> Array:
	return k.men.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead and (q as Person).brain is Skipper.Deckhand and ((q as Person).brain as Skipper.Deckhand).raid == self)


## true - дело кончено, судно снова свободно.
func tick(dt: float) -> bool:
	if not is_instance_valid(foe) or foe.lost or foe.sunk:
		return _over()
	_t += dt
	_pull(dt)
	var g := gap()
	_loose = _loose + dt if g > (18.0 if step == "hook" else 7.0) else 0.0
	if _loose > 2.5:
		G.say(Lang.t("Канаты лопнули: пираты отстали"), "ok")
		for q: Person in raiders():
			var b := q.brain as Skipper.Deckhand
			if b.ship == foe:
				_spill(b, q)
				Raid.overboard(q, foe)
		return _over()
	var men := raiders()
	match step:
		"hook":
			_held = _held + dt if g < GAP else 0.0
			if _held > 1.5:
				step = "loot"
				_t = 0.0
				G.say(Lang.t("Пираты лезут через борт!"), "bad")
				for i in men.size():
					var b := men[i].brain as Skipper.Deckhand
					b.cross(men[i], foe, Vector3(side * foe._wide * 0.28, 0, (i - 1) * 1.6))
			elif _t > 40.0:
				return _over()
		"loot":
			if _t > LONG or men.size() < 2 or men.all(func(q: Person) -> bool: return (q.brain as Skipper.Deckhand).idle > 0.0 and (q.brain as Skipper.Deckhand).ship == k.v and q.boarding == null):
				step = "back"
				_t = 0.0
		"back":
			if men.all(func(q: Person) -> bool: return (q.brain as Skipper.Deckhand).ship == k.v and q.boarding == null) or _t > 60.0:
				var names := loot.map(func(e: Array) -> String: return "%s %d" % [Lang.low(Items.title(e[0])), int(e[1])])
				G.say(Lang.t("Пираты отцепились и унесли груз: %s") % ", ".join(names) if not loot.is_empty() else Lang.t("Пираты обшарили трюм, ничего не нашли и отошли") if not fight else Lang.t("Абордаж отбит, пираты уходят ни с чем"), "bad" if not loot.is_empty() or not fight else "ok")
				for q: Person in men:
					if (q.brain as Skipper.Deckhand).ship != k.v:
						Raid.overboard(q, foe)
				return _over()
	return false


func _over() -> bool:
	for q: Person in raiders():
		(q.brain as Skipper.Deckhand).raid = null
	if is_instance_valid(_rope):
		_rope.queue_free()
	return true


## Кошки держат: судно подтягивают к борту и ставят вровень.
func _pull(dt: float) -> void:
	var v := k.v
	var t := foe.global_transform
	var z := clampf((t.affine_inverse() * v.global_position).z, -foe._len * 0.12, foe._len * 0.12)
	var to := (t * Vector3(side * ((foe._wide + v._wide) * 0.5 + 0.7), 0, z) - v.global_position) * Vector3(1, 0, 1)
	var fw := (-foe.global_basis.z * Vector3(1, 0, 1)).normalized()
	var me := (-v.global_basis.z * Vector3(1, 0, 1)).normalized()
	if me.dot(fw) < 0.0:
		fw = -fw
	if v.freeze or not G.terrain.loaded(v.global_position):
		return
	v.moored = false
	v.angular_velocity.y = lerpf(v.angular_velocity.y, clampf(me.signed_angle_to(fw, Vector3.UP), -1.0, 1.0) * 0.5, minf(1.0, dt * 2.0))
	var want := (foe.linear_velocity + (to * 0.7).limit_length(2.2)) * Vector3(1, 0, 1)
	v.apply_central_force(((want - v.linear_velocity * Vector3(1, 0, 1)) * 1.6).limit_length(2.5) * v.mass)
	_rope = cords(_rope, v, foe, side)


## Канаты от борта foe к судну v, что стоит с этой стороны. rope - прежние, пусто - протянуть.
static func cords(rope: MeshInstance3D, v: Vehicle, foe: Vehicle, e: float) -> MeshInstance3D:
	var t := foe.global_transform
	if rope == null:
		rope = MeshInstance3D.new()
		rope.material_override = G.mat("solid")
		rope.top_level = true
		v.add_child(rope)
	var u := Shaped.Soup.new()
	var o := foe.global_position
	for q: float in [-0.22, 0.0, 0.22]:
		var a := t * Vector3(e * foe._wide * 0.48, Freight.brim(foe, q * foe._len) + 0.05, q * foe._len)
		var inv := v.global_transform.affine_inverse() * a
		var zz := clampf(inv.z, -v._len * 0.4, v._len * 0.4)
		var b := v.global_transform * Vector3(signf(inv.x) * v._wide * 0.46, Freight.brim(v, zz) + 0.05, zz)
		Props.bar(u, a - o, b - o, 0.02, 0.02, Shaped.ROPE)
	rope.mesh = Shaped.to_mesh(u)
	rope.global_transform = Transform3D(Basis.IDENTITY, o)
	return rope


## Ящик, из которого ещё есть что взять: [что лежит первым, где он в осях судна].
func box() -> Array:
	var all := Hold.boxes(foe)
	# Сперва товар из трюма, а порох и ядра у пушек им ни к чему, пока есть что взять.
	for st: Dictionary in all.filter(func(o: Dictionary) -> bool: return not Stock.has(o.id)) + all.filter(func(o: Dictionary) -> bool: return Stock.has(o.id)):
		var load: Array = st.get("load", [])
		if load.is_empty() or _of != null and not is_same(_of, st):
			continue
		_of = st
		for p in foe.parts:
			if p.data.has("st") and is_same(p.data.st, st):
				return [load[0], p.xf.origin]
		for n: Node in G.loose.get_children():
			if n is LooseItem and is_same((n as LooseItem).st, st):
				return [load[0], foe.global_transform.affine_inverse() * (n as LooseItem).global_position]
	return []


func _spill(b: Skipper.Deckhand, q: Person) -> void:
	if not b.bag.is_empty():
		G.game.drop_sack(q.global_position + Vector3(0, 0.4, 0), [{"id": b.bag[0], "n": int(b.bag[1])}])
		b.bag = []
	q._carry("")


## С кем драться: игрок или матрос рядом.
func _against(q: Person) -> Node3D:
	if not fight:
		return null
	var best: Node3D = null
	var bd := 8.0
	var p := G.player
	if not p.dead and p.deck in [foe, k.v]:
		best = p
		bd = p.global_position.distance_to(q.global_position)
	for o in defenders():
		var d := o.global_position.distance_to(q.global_position)
		if d < bd:
			bd = d
			best = o
	return best if bd < 8.0 else null


## Команда игрока, что стоит на ногах.
func defenders() -> Array[Person]:
	var out: Array[Person] = []
	for s: Squad in [G.folk.squad] + G.folk.fleet.crews():
		if s == null or s.vessel != foe:
			continue
		for m: Dictionary in s.mates:
			var q := s.person(m)
			if q and not q.dead and q.brain is Mate and (q.brain as Mate).riding() and (q.brain as Mate).down <= 0.0:
				out.append(q)
	return out


## Что делает на абордаже один человек. Зовёт Skipper.Deckhand каждый кадр.
func hand(b: Skipper.Deckhand, q: Person, dt: float) -> void:
	b.task = ""
	b.tool = ""
	b.beat -= dt
	if step == "hook":
		b.stay(q)
		# К борту, и туда, где против него борт чужого судна: через него и полезут.
		var e := signf((k.v.global_transform.affine_inverse() * foe.global_position).x)
		var z := Skipper.Deckhand.abreast(k.v, foe, b.at.z if b.rail == Vector3.INF else b.rail.z)
		if b.rail == Vector3.INF or absf(z - b.rail.z) > 0.8:
			b.rail = Mate.beside(k.v, Mate.on_deck(k.v, Vector3(e * k.v._wide * 0.30, 0, z)))
		if not b.go(q, b.rail, dt, 1.8):
			return
		b.task = "haul"
		q.state = "work"
		return
	var who := _against(q)
	if who and b.ship == foe:
		b.tool = "knife_iron"
		var to := foe.global_transform.affine_inverse() * who.global_position
		if q.global_position.distance_to(who.global_position) > 1.5:
			b.go(q, to, dt, 2.2)
		else:
			b.stay(q)
			var d := who.global_position - q.global_position
			q._yaw = atan2(-d.x, -d.z)
			b.task = "stab"
			q.state = "work"
			if b.beat <= 0.0:
				b.beat = 1.3
				q._work = 0.0
				G.snd.any("thud", 1, q.global_position)
				if who is Player:
					(who as Player).hurt(7.0, Lang.t("Убит при абордаже"))
				else:
					((who as Person).brain as Mate).floored(who, 9.0, 14.0)
		return
	if step == "back" or b.idle > 0.0 or not b.bag.is_empty():
		if b.ship == foe:
			# К своему борту и через него домой.
			var rail := Vector3(side * foe._wide * 0.28, Mate.on_deck(foe, Vector3(side * foe._wide * 0.28, 0, 0)).y, 0)
			if not b.go(q, rail, dt, 1.6 if b.bag.is_empty() else 1.2):
				return
			if gap() < GAP + 0.8:
				b.cross(q, k.v, Vector3(0.0, 0, 0.0))
			return
		if not b.bag.is_empty():
			var e: Variant = null
			for o: Array in loot:
				if o[0] == b.bag[0]:
					e = o
			if e == null:
				loot.append(b.bag.duplicate())
			else:
				e[1] = int(e[1]) + int(b.bag[1])
			b.bag = []
			q._carry("")
			G.snd.at("place_wood2", q.global_position, -6.0)
		b.stay(q)
		if step == "loot" and b.idle <= 0.0 and gap() < GAP:
			b.cross(q, foe, Vector3(side * foe._wide * 0.28, 0, 0))
		return
	if b.ship != foe:
		b.stay(q)
		if gap() < GAP:
			b.cross(q, foe, Vector3(side * foe._wide * 0.28, 0, 0))
		return
	var at := box()
	if at.is_empty():
		b.look += dt
		b.stay(q)
		q._yaw += dt * 0.8
		if b.look > 4.0:
			b.idle += dt  # пусто: пора к себе
		return
	if not b.go(q, (at[1] as Vector3) + Vector3(0.7, 0, 0), dt, 1.6) and b.at.distance_to(at[1]) > 1.6:
		b.dig = 0.0
		return
	b.stay(q)
	b.dig += dt
	b.task = "bail"
	q.state = "work"
	if b.dig > 2.2:
		b.dig = 0.0
		var id := str(at[0].id)
		var n := mini(BIT, int(at[0].get("n", 1)))
		n = mini(n, Hold.count(foe, id))
		Hold.take(foe, id, n)
		b.bag = [id, n]
		q._carry(id)


## Матрос игрока отбивается: идёт на ближнего и бьёт. true - занят этим. Зовёт Mate._aboard.
static func defend(b: Mate, q: Person, dt: float) -> bool:
	for k in G.folk.seas.ships:
		if not is_instance_valid(k) or k.raid == null or k.raid.foe != b.ship or k.raid.step == "hook":
			continue
		var best: Person = null
		var bd := 14.0
		for o: Person in k.raid.raiders():
			var d := o.global_position.distance_to(q.global_position)
			if (o.brain as Skipper.Deckhand).ship == b.ship and o.boarding == null and d < bd:
				bd = d
				best = o
		if best == null:
			return false
		k.raid.fight = true
		b.tool = "knife_iron"
		var inv := b.ship.global_transform.affine_inverse()
		var to := inv * best.global_position
		if bd > 1.5:
			var go: Vector3 = to if b._goal.is_empty() or (b._goal.at as Vector3).distance_to(to) > 1.2 else b._goal.at
			b._walk(q, {"at": go, "yaw": b.post.yaw}, dt)
			b.task = ""
		else:
			q.state = "work"
			b.task = "stab"
			b._shot -= dt
			if b._shot < 0.0:
				b._shot = 1.1
				q._work = 0.0
				best.hurt(12.0, q.global_position, q)
		var w := best.global_position - q.global_position
		if bd <= 1.5:
			q._yaw = atan2(-w.x, -w.z)
		return true
	return false


# --- за борт


## Судна под ногами больше нет: прыгает в воду и плывёт к берегу.
static func overboard(q: Person, s: Vehicle) -> void:
	if q.dead or not is_instance_valid(q):
		return
	var b := Swimmer.new()
	b.ghost = true
	q.brain = b
	q._carry("")
	if not is_instance_valid(s):
		return
	Boarding.dive(q, s, 1.0 if (s.global_transform.affine_inverse() * q.global_position).x >= 0.0 else -1.0)


class Swimmer extends Brain:
	var goal := Vector3.INF
	var _t := 0.0

	func drive(q: Person, dt: float) -> Array:
		_t += dt
		if goal == Vector3.INF:
			goal = Exodus.shore_near(q.global_position, 400.0)
			if goal == Vector3.INF:
				goal = q.global_position + ((q.global_position - G.player.global_position) * Vector3(1, 0, 1)).normalized() * 400.0
		if Rim.unseen(q.global_position):
			done = true
		elif Seaway.depth(q.global_position) < 0.3 and _t > 3.0:
			Leaver.send(q)
			return [Vector3.ZERO, 0.0]
		return [Brain.to(q, goal).normalized(), 1.6]
