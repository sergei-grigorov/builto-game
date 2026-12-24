class_name Jail
extends RefCounted
## Острог: сруб с земляным полом на краю деревни. Вещи забирают и кладут у поста, стражник ходит вокруг, кормит и
## заглядывает внутрь. Сбежать можно через стену или подкопом, а кто досидит - того отпустят со всеми вещами.

const TERM := 1.5  # суток
const HALF := 2.05
const GAP := 0.055  # суток между обходами камеры

var on := {}  # v, at, yaw, left, look, last, ids, out, digs
var guard: Person = null
var _second: Person = null  # напарник стражника в большом городе
var _t := 0.0


## Сруб без пола: стены уходят в землю, поэтому подкоп надо вести глубоко. В окнах и двери решётки, у дальней стены
## солома и лежанки, у двери голая земля.
static func hut(beds := 4) -> Array:
	var out := []
	var door := [-0.5, 0.5, 0.6, 2.6]
	var slit := [-0.45, 0.45, 1.5, 2.1]
	var w := HALF * 2.0
	out.append_array(Blueprint._move(Blueprint._wall("log", w + 0.44, 2.7, [door], 0.0), Transform3D(Basis.IDENTITY, Vector3(0, -0.6, -HALF))))
	out.append_array(Blueprint._move(Blueprint._wall("log", w + 0.44, 2.7, [], 0.0), Transform3D(Basis.IDENTITY, Vector3(0, -0.6, HALF))))
	for s: float in [-1.0, 1.0]:
		var t := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(s * HALF, -0.6, 0))
		out.append_array(Blueprint._move(Blueprint._wall("log", w + 0.44, 2.7, [slit], 0.15), t))
		out.append_array(Blueprint._move(bars(0.9, 1.45, 2.15, 4), t))
	out.append_array(Blueprint._move(bars(1.0, 0.55, 2.65, 5, true), Transform3D(Basis.IDENTITY, Vector3(0, -0.6, -HALF))))
	for i in 13:
		out.append(["log", Transform3D(Basis.IDENTITY, Vector3(0, 2.4, -HALF - 0.2 + (HALF * 2.0 + 0.4) * i / 12.0)), Vector3(w + 0.7, 0.3, 0.36), {}])
	for i in clampi(beds, 1, 4):
		var c := berth(i)
		out.append(["thatch", Transform3D(Basis(Vector3.UP, 0.1 * (i % 3 - 1)), c + Vector3(0, 0.05, 0)), Vector3(0.86, 0.1, 1.9), {}])
		out.append(["bedroll", Transform3D(Basis.IDENTITY, c + Vector3(0, 0.17, 0)), Items.get_def("bedroll").part.size, {}])
	return out


## Решётка: стойки и две поперечины. gate - дверь, у неё своё дело для рук.
static func bars(w: float, y0: float, y1: float, n: int, gate := false) -> Array:
	var out := []
	for i in n:
		out.append(["beam", Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3((float(i) / (n - 1) - 0.5) * (w - 0.1), (y0 + y1) * 0.5, 0)), Vector3(y1 - y0, 0.07, 0.07), {"gate": true} if gate else {}])
	for k: float in ([0.25, 0.75] if gate else [0.5]):
		out.append(["beam", Transform3D(Basis.IDENTITY, Vector3(0, lerpf(y0, y1, k), -0.07)), Vector3(w, 0.07, 0.07), {"gate": true} if gate else {}])
	return out


## Лежанка номер i: четыре в ряд у дальней стены.
static func berth(i: int) -> Vector3:
	return Vector3((i % 4 - 1.5) * 0.92, 0, HALF - 1.2)


## Место под острог: ровное, сухое, не на чужом доме, но рядом с деревней.
static func place(v: Dictionary) -> Vector3:
	var best := Vector3.INF
	var low := 1e9
	for r: float in [13.0, 17.0, 21.0, 26.0, 32.0]:
		for i in 20:
			var p: Vector3 = v.fire + Vector3(cos(i * TAU / 20.0), 0, sin(i * TAU / 20.0)) * r
			var a := 1e9
			var b := -1e9
			for k in 9:
				var x := p.x + (k % 3 - 1) * 2.2
				var z := p.z + (k / 3 - 1) * 2.2
				var y := G.world.height(x, z)
				if G.world.water_level(x, z) > y - 1.0:
					y = 1e6
				a = minf(a, y)
				b = maxf(b, y)
			if b - a > 0.9 or (v.plots as Array).any(func(q: Array) -> bool: return G.flat(G.vec(q)).distance_to(G.flat(p)) < 7.5):
				continue
			p.y = a
			if not G.build.structure.near(p + Vector3(0, 1.2, 0), 3.6).is_empty():
				continue
			var cost := (b - a) * 20.0 + r * 0.5
			if cost < low:
				low = cost
				best = p + Vector3(0, minf(0.12, b - a), 0)
	return best


## Посадить. Возвращает false, если сажать негде.
func lock(v: Dictionary) -> bool:
	Ages.hurry(v)
	if v.get("fire") == null or not on.is_empty():
		return false
	# Свой острог у деревни уже есть или его ставят сейчас.
	var at := G.vec(v.prison[0]) if v.has("prison") else place(v)
	if at == Vector3.INF:
		return false
	var p := G.player
	if p.vehicle:
		p.leave_vehicle()
	var yaw := float(v.prison[1]) if v.has("prison") else atan2(at.x - v.fire.x, at.z - v.fire.z)
	var post := at + Basis(Vector3.UP, yaw) * Vector3(2.6, 0, -HALF - 1.8)
	on = {"v": v.id, "at": G.arr(at), "yaw": yaw, "post": G.arr(post), "left": TERM * strict(v), "look": GAP / strict(v), "last": G.sky.time, "ids": [], "out": false, "things": []}
	_seize()
	v.prison = [G.arr(at), yaw]
	on.mates = _round_up()
	_raise()
	p.velocity = Vector3.ZERO
	p.global_position = _bay()
	p.reset_physics_interpolation()
	p.food = maxf(p.food, 40.0)
	p.thirst = maxf(p.thirst, 40.0)
	if int(v.get("kills", 0)) >= DOOM or v.get("ran", false) and int(v.get("kills", 0)) > 0:
		on.doom = true
		on.left = WAIT
		G.say(Lang.t("Приговор - казнь, до неё %s сут. Вещи у стражника. Выкупись за материал или беги") % G.fmt(WAIT), "bad")
		return true
	G.say(Lang.t("Тебя заперли в остроге. Вещи у стражника. Досидишь - отпустят, а можно и сбежать"), "bad")
	return true


const DOOM := 3  # столько убийств в одной деревне уже не прощают
const WAIT := 0.7  # суток от приговора до казни
const BAIL := 24.0  # мерок материала за жизнь


## Чем можно выкупиться: своё у стражника и запас лагеря. [где лежит, вещь, сколько, мерок]
func _wealth() -> Array:
	var out := []
	var left := BAIL
	for id: String in Envoy.WEIGHT:
		var w := float(Envoy.WEIGHT[id])
		var have := 0
		for st: Dictionary in on.things:
			have += int(st.n) if st.id == id else 0
		for q: Array in [["bag", have], ["camp", G.folk.squad.count(id)]]:
			var n := mini(int(q[1]), ceili(left / w - 0.001))
			if n > 0 and left > 0.01:
				out.append([q[0], id, n, n * w])
				left -= n * w
	return out


## Жизнь за материал: приговор снят, вещи вернули.
func bail() -> void:
	var v: Dictionary = G.folk.villages[on.v]
	for e: Array in _wealth():
		var n := int(e[2])
		if e[0] == "camp":
			G.folk.squad.spend({e[1]: n})
			continue
		for st: Dictionary in (on.things as Array).duplicate():
			if st.id == e[1] and n > 0:
				var k := mini(n, int(st.n))
				st.n = int(st.n) - k
				n -= k
				if int(st.n) <= 0:
					(on.things as Array).erase(st)
	take_pay(v, BAIL)
	v.kills = 0
	v.erase("ran")
	_free()


## Материал в деревенскую кучу.
static func take_pay(v: Dictionary, sum: float) -> void:
	if is_instance_valid(v.get("crew")):
		(v.crew as Crew).pile = minf(Crew.ROOM, (v.crew as Crew).pile + sum * Crew.STEP)
	else:
		v.pile = float(v.get("pile", 0.0)) + sum * Crew.STEP


## Срок вышел, а выкупа нет. Самого приговора не видно: темнеет, и ты приходишь в себя дома.
func _execute() -> void:
	if on.get("over", false):
		return
	on.over = true
	var v: Dictionary = G.folk.villages[on.v]
	G.hud.fade(Lang.t("Приговор исполнен"), func() -> void:
		if on.is_empty() or G.player.dead:
			return
		v.kills = 0
		v.erase("ran")
		v.erase("wanted")
		v.rep = maxi(int(v.rep), -15)
		_end(false)
		G.player._die(Lang.t("казнён по приговору")))


## Накинуть срок. Приговорённому накидывать некуда.
func more(k: float) -> void:
	if not on.has("doom"):
		on.left = minf(3.0, float(on.left) + k)


## Отобрать всё, что при себе, и то, что лежит мешком у поста.
func _seize() -> void:
	var bag := G.player.bag
	var items: Array = on.things
	for i in Bag.SIZE:
		if not bag.slots[i].is_empty():
			items.append(bag.slots[i])
			bag.slots[i] = {}
	if not bag.left.is_empty():
		items.append(bag.left)
		bag.left = {}
	_seize_sack()
	bag.touch()


func _seize_sack() -> void:
	for s: Sack in G.game.sacks.duplicate():
		if is_instance_valid(s) and s.has_meta("jail"):
			(on.things as Array).append_array(s.items)
			G.game.sacks.erase(s)
			s.queue_free()


## Сбежал: вещи лежат мешком у поста, хватай, если успеешь.
func _lay_out() -> void:
	if (on.things as Array).is_empty():
		return
	G.game.drop_sack(G.vec(on.post), on.things)
	(G.game.sacks[-1] as Node).set_meta("jail", true)
	on.things = []


## Свободное место в камере: у двери, где голая земля.
func _bay() -> Vector3:
	return Transform3D(Basis(Vector3.UP, float(on.yaw)), G.vec(on.at)) * Vector3(0, 0.5, -0.9)


## Поставить сруб заново: лежанок столько, сколько сидит.
func _raise() -> void:
	var at := G.vec(on.at)
	G.build.lifting = true
	for id in G.build.structure.near(at + Vector3(0, 1.0, 0), 4.2):
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.folk > 0 and (q.data.has("jail") or G.folk.villages[on.v].has("prison")):
			G.build.remove(id)
	G.build.lifting = false
	(on.ids as Array).clear()
	var t := Transform3D(Basis(Vector3.UP, float(on.yaw)), at)
	for q: Array in hut(1 + (on.mates as Array).size() + (G.folk.villages[on.v].get("convicts", []) as Array).size()):
		var data: Dictionary = q[3].duplicate()
		data.folk = 1
		data.jail = true
		on.ids.append(G.build.add(q[0], t * (q[1] as Transform3D), q[2], data, true))


## Свои, кто был рядом: садятся вместе с игроком.
static func near_mates() -> Array:
	var out := []
	for m: Dictionary in G.folk.squad.mates:
		var q := G.folk.squad.person(m)
		if q and not m.get("away", false) and not m.get("out", false) and q.global_position.distance_to(G.player.global_position) < 45.0:
			out.append(m)
	return out


func _round_up() -> Array:
	var out := near_mates()
	for m: Dictionary in out:
		var q := G.folk.squad.person(m)
		G.folk.squad._free(q)
		G.folk.squad.mates.erase(m)
		G.folk.people.erase(q)
		q.queue_free()
	if not out.is_empty():
		G.say(Lang.t("Твоих людей посадили вместе с тобой: %d") % out.size(), "bad")
	return out


## Сколько всего принести: на каждого товарища своя доля, но её он носит сам.
func need() -> float:
	return roundf(QUOTA * (0.4 + 0.6 * strict(G.folk.villages.get(on.get("v", ""), {})))) + 5.0 * (on.get("mates", []) as Array).size()


var _cell: Array = []


## Товарищи в камере и на работе. Кого ещё нет на месте - ставим.
func _inmates(dt: float, d: float) -> void:
	var men: Array = on.get("mates", [])
	if men.is_empty() or d > 80.0:
		return
	for i in men.size():
		if i < _cell.size() and is_instance_valid(_cell[i]):
			continue
		var m: Dictionary = men[i]
		var v: Dictionary = G.folk.villages.get(m.village, G.folk.villages[on.v])
		var b := Inmate.new()
		b.jail = self
		b.i = i
		var q := Brain.spawn(v, int(m.index), "builder", G.vec(on.at), b)
		q.pname = m.name
		q.global_position = b.spot() + Vector3(0, 0.3, 0)
		_cell.resize(maxi(_cell.size(), men.size()))
		_cell[i] = q
	if on.get("day", false):
		var was := float(on.work)
		on.work = minf(need() - 0.5, was + dt * men.size() / 75.0)
		if int(on.work) / 5 != int(was) / 5:
			G.say(Lang.t("Твои люди тоже носят. Осталось мерок: %d") % ceili(need() - float(on.work)))


## На воле товарищи этого не прощают: уходят насовсем, а дома и здесь рассказывают, с кем связались.
static func grudge(men: Array, v: Dictionary, at: Vector3, cell := []) -> void:
	if men.is_empty():
		return
	var ids := {v.id: true}
	for m: Dictionary in men:
		ids[m.village] = true
		G.folk.exodus.foes["%s:%d" % [m.village, int(m.index)]] = true
		G.folk.squad.mates.erase(m)
	for id: String in ids:
		if G.folk.villages.has(id):
			Exodus.bitter(G.folk.villages[id], "jail")
	var b := G.folk.exodus.depart(men, at, "jail")
	for i in cell.size():
		if is_instance_valid(cell[i]) and i < men.size():
			G.folk.exodus.adopt(b, cell[i], i)
	G.say(Lang.t("Твои люди: из-за тебя мы сидели. Знать тебя больше не хотим"), "bad")


func tick(dt: float) -> void:
	_warden(dt)
	if on.is_empty():
		_hunt(dt)
		return
	var gone := clampf(G.sky.time - float(on.last), 0.0, 5.0)
	on.last = G.sky.time
	var p := G.player
	var at := G.vec(on.at)
	var d := p.global_position.distance_to(at)
	if p.dead:
		_end(false)
		return
	var v: Dictionary = G.folk.villages[on.v]
	_inmates(dt, d)
	if (guard == null or not is_instance_valid(guard)) and d < 80.0:
		var b := Watch.new()
		b.jail = self
		guard = Brain.spawn(v, 60, "hunter", G.vec(on.post), b)
	if strict(v) > 2.0 and (_second == null or not is_instance_valid(_second)) and d < 80.0:
		# В большом городе стражников двое: второй ходит навстречу первому.
		var b := Watch.new()
		b.jail = self
		b.second = true
		b._a = PI
		_second = Brain.spawn(v, 62, "hunter", G.vec(on.post) + Vector3(1.0, 0, 1.0), b)
	if on.out:
		if d > 110.0:
			_flee(v)
		return
	if on.has("work") and _shift(v, d):
		return
	on.left = float(on.left) - gone
	on.look = float(on.look) - gone
	if not inside(p.global_position):
		on.out = true
		_lay_out()
		G.say(Lang.t("Ты снаружи! Вещи лежат у поста, но стражник рядом"), "ok")
		return
	_t -= dt
	if _t < 0.0:
		_t = 60.0
		G.say((Lang.t("До казни: %s сут.") if on.has("doom") else Lang.t("До свободы: %s сут.")) % G.fmt(snappedf(maxf(0.0, float(on.left)), 0.1)), "bad" if on.has("doom") else "")
	if float(on.left) <= 0.0:
		if on.has("doom"):
			_execute()
		else:
			_free()


const RANSOM := 8.0  # мерок материала за сидельца
static var CRIMES: Array = Lang.deep(["за кражу", "за драку", "за поджог сарая", "за долги", "за пьяный погром"])

var _tend := 0.0
var _held := {}  # деревня -> люди в камере, последним стражник


## Свои сидельцы у деревень: кого посадили, кого пора выпустить, и люди в срубе, пока игрок рядом.
func _warden(dt: float) -> void:
	_tend -= dt
	if _tend > 0.0:
		return
	_tend = 3.0
	for id: String in _held.keys():
		if not G.folk._live.has(id):
			for q: Variant in _held[id]:
				if is_instance_valid(q):
					G.folk.people.erase(q)
					(q as Person).queue_free()
			_held.erase(id)
	for id: String in G.folk._live:
		var v: Dictionary = G.folk.villages[id]
		if not v.has("prison"):
			continue
		var list: Array = v.get_or_add("convicts", [])
		for c: Dictionary in list.duplicate():
			if G.sky.time > float(c.t):
				list.erase(c)
				v.pop = int(v.pop) + 1
		if G.sky.time > float(v.get("court", 0.0)) and int(v.pop) >= 6:
			v.court = G.sky.time + 0.7
			if list.size() < 3 and G.rng.randf() < 0.6:
				convict(v)
		_man(v, list)
	_thieves()


## Посадить кого-то из местных.
static func convict(v: Dictionary) -> Dictionary:
	var c := {"index": 70 + G.rng.randi() % 400, "why": G.rng.randi() % CRIMES.size(), "t": G.sky.time + G.rng.randf_range(1.0, 2.5)}
	(v.get_or_add("convicts", []) as Array).append(c)
	v.pop = maxi(1, int(v.pop) - 1)
	if v.get("seen", false) and G.folk._live.has(v.id):
		G.say(Lang.t("%s: в острог посадили своего, %s") % [v.name, CRIMES[c.why]])
	return c


func _man(v: Dictionary, list: Array) -> void:
	var men: Array = _held.get_or_add(v.id, [])
	for q: Variant in men.duplicate():
		if not is_instance_valid(q) or q.brain is Convict and not (q.brain as Convict).c in list or not q.brain is Convict and (not q.brain is Keeper or list.is_empty()):
			men.erase(q)
			if is_instance_valid(q) and (q.brain is Convict or q.brain is Keeper):
				q.brain.done = true
	if not (v.queue as Array).is_empty() and v.done[-1] == "jail" or list.is_empty():
		return
	var mine: bool = not on.is_empty() and on.v == v.id
	var t := Transform3D(Basis(Vector3.UP, float(v.prison[1])), G.vec(v.prison[0]))
	for k in list.size():
		var c: Dictionary = list[k]
		if men.any(func(q: Person) -> bool: return q.brain is Convict and is_same((q.brain as Convict).c, c)):
			continue
		var b := Convict.new()
		b.c = c
		b.jail = self
		b.at = t * (berth(3 - k) + Vector3(0, 0.25, 0))
		var q := Brain.spawn(v, int(c.index), "builder", b.at, b)
		q.global_position = b.at
		men.append(q)
	if not mine and not men.any(func(q: Person) -> bool: return q.brain is Keeper):
		var b := Keeper.new()
		b.jail = self
		b.post = t * Vector3(1.6, 0, -HALF - 1.6)
		men.append(Brain.spawn(v, 60, "hunter", b.post, b))


## Забрать сидельца в отряд. at - где он окажется.
func take(v: Dictionary, c: Dictionary, at: Vector3) -> void:
	(v.convicts as Array).erase(c)
	var q: Person = null
	for o: Variant in _held.get(v.id, []):
		if is_instance_valid(o) and o.brain is Convict and is_same((o.brain as Convict).c, c):
			q = o
			(_held[v.id] as Array).erase(o)
			break
	if q == null:
		q = Brain.spawn(v, int(c.index), "builder", at, Brain.new())
	q.brain = null
	q._get_up()
	q.collision_layer = G.LAYER_BODY
	at.y = G.world.top(at.x, at.z) + 0.3
	q.global_position = at
	v.pop = int(v.pop) + 1  # hire убавит: из деревни он уже выбыл
	G.folk.squad.hire(q)
	var m: Dictionary = G.folk.squad.mates[-1]
	m.thief = true
	m.barred = v.id


## Бывшие сидельцы в чужой деревне тащат припасы, а спрашивают с игрока.
func _thieves() -> void:
	var v := G.folk.at(G.player.global_position, 45.0)
	if v.is_empty() or not G.folk._live.has(v.id):
		return
	for m: Dictionary in G.folk.squad.mates:
		if not m.has("thief") or m.barred == v.id or G.sky.time < float(m.get("itch", 0.0)):
			continue
		if not m.has("itch"):
			m.itch = G.sky.time + G.rng.randf_range(0.08, 0.3)
			continue
		m.itch = G.sky.time + G.rng.randf_range(0.4, 1.2)
		var q := G.folk.squad.person(m)
		if q == null or q.global_position.distance_to(v.p) > 60.0 or Larder.food(v) < 3.0 or G.rng.randf() < 0.4:
			continue
		Larder.add(v, -2.0)
		G.player.bag.gain({"id": "bread", "n": 2}, q.global_position)
		G.say(Lang.t("%s стащил припасы в деревне %s. Спросят с тебя") % [m.name, v.name], "bad")
		G.folk.gossip.bad(v, "steal", 5)


## Чем заплатить за сидельца: брёвна, доски, камень.
static func ransom() -> Array:
	var out := []
	var left := RANSOM
	for id: String in Envoy.WEIGHT:
		var w := float(Envoy.WEIGHT[id])
		var n := mini(G.player.bag.count(id), ceili(left / w - 0.001))
		if n > 0 and left > 0.01:
			out.append([id, n, n * w])
			left -= n * w
	return out if left <= 0.01 else []


const QUOTA := 12.0  # мерок материала: одно бревно - одна

var _catch := 0.0
var _seek: Person = null


## За убийство и поджог, если о них знают, в деревне берут под стражу.
func _hunt(dt: float) -> void:
	_catch -= dt
	if _catch > 0.0:
		return
	_catch = 2.0
	var p := G.player
	if p.dead or p.vehicle or is_instance_valid(_seek):
		return
	for k: String in G.folk._live:
		var v: Dictionary = G.folk.villages[k]
		if v.has("banned") and not v.has("wanted"):
			_bar(v)
			if is_instance_valid(_seek):
				return
		if not v.has("wanted") or int(v.pop) < 4 or v.get("fire") == null or G.sky.time < float(v.get("catch", 0.0)):
			continue
		if G.flat(v.p).distance_to(G.flat(p.global_position)) > 48.0:
			continue
		v.catch = G.sky.time + 0.12
		var b := Taker.new()
		b.jail = self
		_seek = Brain.spawn(v, 60, "hunter", v.fire + Vector3(2.0, 0, 2.0), b)
		G.say(Lang.t("%s: стражник идёт тебя брать. Сдавайся или уноси ноги") % v.name, "bad")
		return


## Насколько здесь строго: в деревне 1, в городке 1.6, в большом городе 2.4.
static func strict(v: Dictionary) -> float:
	return 2.4 if v.get("city", false) else 1.6 if v.get("town", false) else 1.0


const BAN := -20  # с такой славой за воровство, драку и ломку выгоняют


## Проступок при дурной славе: в деревню больше не пускают.
static func ban(v: Dictionary) -> void:
	if v.get("city", false) and int(v.rep) < 0 and not v.has("wanted"):
		v.wanted = G.sky.time  # в большом городе за кражу и драку не выгоняют, а сажают
		G.say(Lang.t("%s: здесь за такое сажают") % v.name, "bad")
		return
	if int(v.rep) <= BAN + (8 if v.get("town", false) else 0) and not v.has("banned"):
		v.banned = G.sky.time
		G.say(Lang.t("%s: убирайся и без даров не возвращайся!") % v.name, "bad")


## Изгнанного у околицы встречает человек: с дарами пустит, без даров вытолкает.
func _bar(v: Dictionary) -> void:
	if int(v.rep) >= -5:
		v.erase("banned")
		v.erase("pass")
		G.say(Lang.t("%s: ладно, кто старое помянет... Приходи когда хочешь") % v.name, "ok")
		return
	var d := G.flat(v.p).distance_to(G.flat(G.player.global_position))
	if d > 36.0 or G.sky.time < float(v.get("pass", 0.0)) or int(v.pop) < 3 or v.get("fire") == null:
		return
	var b := Usher.new()
	b.jail = self
	_seek = Brain.spawn(v, 61, "hunter", v.fire + Vector3(-2.0, 0, 2.0), b)


## Дары: [вещь, сколько, насколько теплеет].
static func gifts() -> Array:
	var bag := G.player.bag
	var out := []
	for s in bag.slots:
		if s.is_empty() or out.any(func(q: Array) -> bool: return q[0] == s.id):
			continue
		var one := float(Folk.price(s.id))
		if s.id == "coin":
			one = 1.0
		if one <= 0.0 or bag.count(s.id) * one < 8.0 or Items.get_def(s.id).has("tool"):
			continue
		var n := mini(bag.count(s.id), ceili(12.0 / one))
		out.append([s.id, n, 4])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[1] * Folk.price(a[0]) < b[1] * Folk.price(b[0]))
	return out.slice(0, 2)


## Рабочий день узника. true - сейчас он снаружи под присмотром.
func _shift(v: Dictionary, d: float) -> bool:
	var h := G.sky.hour()
	var day := h > 6.5 and h < 19.5
	if day and not on.get("day", false):
		if d < 60.0 and guard and is_instance_valid(guard):
			on.day = true
			_door(G.vec(on.post) + Vector3(0, 0.3, 0))
			G.player.bag.gain({"id": "axe_stone", "n": 1})
			G.player.bag.gain({"id": "bread", "n": 1})
			G.player.thirst = maxf(G.player.thirst, 70.0)
			G.say(Lang.t("Держи топор и хлеб. Принеси ещё брёвен, досок или камня, мерок: %d. Далеко не отходи") % ceili(need() - float(on.work)))
	elif not day and on.get("day", false):
		on.day = false
		on.look = GAP
		G.player.bag.take("axe_stone", 1)
		_door(_bay())
		G.player.bag.gain({"id": "bread", "n": 1})
		G.say(Lang.t("Стемнело: топор сдал, и обратно в камеру. Ужин там"))
	if not on.get("day", false):
		return false
	if d > 78.0 and not on.get("warned", false):
		on.warned = true
		G.say(Lang.t("Стражник: Куда собрался? Ещё шаг, и это побег"), "bad")
	elif d < 65.0:
		on.warned = false
	if d > 92.0:
		on.out = true
		_lay_out()
		on.erase("work")
		on.day = false
	return true


func _door(p: Vector3) -> void:
	p.y = maxf(p.y, G.world.top(p.x, p.z) + 0.2) if not inside(p) else p.y
	G.player.velocity = Vector3.ZERO
	G.player.global_position = p
	G.player.reset_physics_interpolation()
	G.snd.any("creak", 3, p)


## Что из рюкзака примет стражник.
func _haul() -> Array:
	var out := []
	for id: String in Envoy.WEIGHT:
		var n := mini(G.player.bag.count(id), ceili((need() - float(on.work)) / float(Envoy.WEIGHT[id])))
		if n > 0:
			out.append([id, n, n * float(Envoy.WEIGHT[id])])
	return out


func deliver() -> void:
	var v: Dictionary = G.folk.villages[on.v]
	var sum := 0.0
	for e: Array in _haul():
		if float(on.work) + sum < need() and G.player.bag.take(e[0], e[1]):
			sum += float(e[2])
	on.work = float(on.work) + sum
	if is_instance_valid(v.get("crew")):
		(v.crew as Crew).pile = minf(Crew.ROOM, (v.crew as Crew).pile + sum * Crew.STEP)
	else:
		v.pile = float(v.get("pile", 0.0)) + sum * Crew.STEP
	if float(on.work) >= need() - 0.01:
		G.player.bag.take("axe_stone", 1)
		_free()
	else:
		G.say(Lang.t("Принято. Осталось мерок: %d") % ceili(need() - float(on.work)), "ok")


## Внутри сруба или под ним.
func inside(p: Vector3) -> bool:
	var q := (Transform3D(Basis(Vector3.UP, float(on.yaw)), G.vec(on.at)).affine_inverse()) * p
	return absf(q.x) < HALF + 0.3 and absf(q.z) < HALF + 0.3 and q.y > -4.0 and q.y < 2.2


## Глубина самой глубокой ямы в полу и у стен снаружи.
func hole() -> float:
	var most := 0.0
	var t := Transform3D(Basis(Vector3.UP, float(on.yaw)), G.vec(on.at))
	for i in 36:
		var p := t * Vector3((i % 6 - 2.5) * 0.68, 0, (i / 6 - 2.5) * 0.68)
		var y := G.world.height(p.x, p.z)
		var o := Vector3(p.x, y + 0.3, p.z)
		var n := 0
		while n < 12 and G.world.density(o - Vector3(0, 0.4 + n * 0.15, 0)) < 0.0:
			n += 1
		most = maxf(most, n * 0.15)
	return most


## Сколько брёвен в стенах расшатано или выбито.
func broken() -> int:
	var n := 0
	for id: int in on.ids:
		var q: Build.Piece = G.build.parts.get(id)
		if q == null or float(q.data.get("shake", 0.0)) > 0.3:
			n += 1
	return n


## Засыпать подкоп, вставить брёвна.
func mend() -> void:
	var t := Transform3D(Basis(Vector3.UP, float(on.yaw)), G.vec(on.at))
	for k in 4:
		for i in 49:
			var p := t * Vector3((i % 7 - 3) * 0.6, 0, (i / 7 - 3) * 0.6)
			var y := G.world.height(p.x, p.z)
			for h: float in [1.5, 1.1, 0.7, 0.3]:
				if G.world.density(Vector3(p.x, y - h, p.z)) < 0.0:
					G.terrain.pour(Vector3(p.x, y - h, p.z), 0.12, 2)
	for id: int in on.ids:
		var q: Build.Piece = G.build.parts.get(id)
		if q:
			q.data.erase("shake")


func beat(dmg: float) -> void:
	G.snd.any("thud", 1, G.player.global_position)
	G.player.hurt(dmg, Lang.t("Стражник не простил побега"))


## Вернуть беглеца в сруб.
func back() -> void:
	var v: Dictionary = G.folk.villages[on.v]
	for id: int in on.ids:
		G.build.remove(id)
	on.ids.clear()
	mend()
	_raise()
	_seize()
	on.out = false
	more(0.7)
	on.look = GAP * 1.5 / strict(G.folk.villages[on.v])
	G.player.velocity = Vector3.ZERO
	G.player.global_position = _bay()
	G.player.reset_physics_interpolation()
	v.rep = int(v.rep) - 3
	G.say(Lang.t("Поймали и вернули. Приговор в силе") if on.has("doom") else Lang.t("Поймали и вернули. Сидеть теперь дольше"), "bad")


## Забрать своё у поста.
func take_things() -> void:
	var had: Array = on.things
	on.things = []
	_seize_sack()
	had.append_array(on.things)
	on.things = had
	for st: Dictionary in on.things:
		G.player.bag.gain(st)
	on.things = []
	G.snd.ui("take")


func _free() -> void:
	var out := G.vec(on.post) + (G.vec(on.post) - G.vec(on.at)).normalized() * 1.5
	out.y = G.world.top(out.x, out.z) + 0.3
	G.player.global_position = out
	G.player.reset_physics_interpolation()
	take_things()
	# Простили ровно настолько, чтобы не хватать снова.
	var v: Dictionary = G.folk.villages[on.v]
	v.erase("wanted")
	v.rep = maxi(int(v.rep), -15)
	G.say(Lang.t("Ты своё отбыл: отпустили и вернули вещи. Но помнят"), "ok")
	_end(true)


func _flee(v: Dictionary) -> void:
	v.rep = int(v.rep) - 10
	G.say(Lang.t("Ты сбежал из острога! В этой деревне тебе не рады"), "ok")
	_end(false)
	v.wanted = G.sky.time
	if int(v.get("kills", 0)) > 0:
		v.ran = true  # второй раз за убийство уже не сажают, а казнят


## Острог пустеет: сруб остаётся деревне, вещи, если их не забрали, лежат мешком у поста.
func _end(_fair: bool) -> void:
	grudge(on.get("mates", []), G.folk.villages[on.v], G.vec(on.post), _cell)
	_cell = []
	for id: int in on.ids:
		var q: Build.Piece = G.build.parts.get(id)
		if q:
			q.data.erase("jail")
	_lay_out()
	for s: Node in G.game.sacks:
		if is_instance_valid(s) and s.has_meta("jail"):
			s.remove_meta("jail")
	if guard and is_instance_valid(guard):
		guard.brain.done = true
	guard = null
	if _second and is_instance_valid(_second):
		_second.brain.done = true
	_second = null
	var pals: Array = on.get("pals", [])
	var home: Dictionary = G.folk.villages[on.v]
	on = {}
	for c: Dictionary in pals:
		if G.folk.squad.mates.size() < Squad.MOST and not G.player.dead:
			take(home, c, G.player.global_position + Vector3(1.2, 0, 1.2))


## Дело для рук узника.
func wall_acts(a: Acts, q: Build.Piece, at: Vector3) -> void:
	var s := float(q.data.get("shake", 0.0))
	a.label = Items.title(q.item) + (Lang.t(", расшатано на %d%%") % int(s * 100.0) if s > 0.0 else "")
	if q.data.has("gate"):
		a.label = Lang.t("Дверь заперта снаружи")
		if not inside(G.player.global_position):
			return
		if on.has("doom"):
			var pay := _wealth()
			var sum := 0.0
			for e: Array in pay:
				sum += float(e[3])
			if sum >= BAIL - 0.01:
				a.list.append(Acts.act(Lang.t("Выкупиться: мерок материала %d") % int(BAIL), pay[0][1], "", 0.0, bail))
			else:
				a.label += "\n" + Lang.t("Выкуп: мерок материала %d, у тебя и в лагере %d") % [int(BAIL), int(sum)]
		elif not on.has("work"):
			a.list.append(Acts.act(Lang.t("Вызваться отработать"), "axe_stone", "", 0.0, func() -> void:
				on.work = 0.0
				G.say(Lang.t("Стражник: Ладно. Днём носишь брёвна и камень, ночуешь здесь. Сделаешь - свободен"), "ok")))
		a.list.append(Acts.act(Lang.t("Попросить воды"), "@talk", "", 0.0, func() -> void:
			if guard and is_instance_valid(guard):
				G.player.thirst = maxf(G.player.thirst, 60.0)
				G.say(Lang.t("Стражник подал ковш воды"))))
	elif not inside(G.player.global_position) and not on.out:
		return
	a.list.append(Acts.act(Lang.t("Расшатывать руками"), "@hand", "strike", 0.8, func() -> void:
		a._tire(1.2)
		q.data.shake = float(q.data.get("shake", 0.0)) + (0.035 if not q.data.has("gate") else 0.022)
		G.snd.any("chop", 3, at, -9.0)
		Fx.burst(at, Color("e3b878"), 3, 1.0)
		if G.rng.randf() < 0.12:
			G.player.hurt(1.5, Lang.t("Руки сбиты в кровь"))
		if guard and is_instance_valid(guard) and guard.global_position.distance_to(at) < 3.6:
			(guard.brain as Watch).heard()
		if float(q.data.shake) >= 1.0:
			on.ids.erase(q.id)
			G.build.knock(q.id, (at - G.vec(on.at)).normalized() * 1.5), true))


func save() -> Dictionary:
	return on.duplicate(true)


func restore(d: Dictionary) -> void:
	on = d
	guard = null
	_cell = []


## Товарищ под стражей: ночью в камере, днём носит вместе со всеми.
class Inmate extends Brain:
	var jail: Jail
	var i := 0
	var _t := 0.0
	var _leg := 0

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("сидит с тобой")]

	func options(_a: Acts, _q: Person) -> bool:
		return true

	func spot() -> Vector3:
		var t := Transform3D(Basis(Vector3.UP, float(jail.on.yaw)), G.vec(jail.on.at))
		if i < 4 and not jail.on.get("day", false):
			return t * (Jail.berth(i) + Vector3(0, 0.25, 0))
		return t * Vector3(-3.1 - (i % 3) * 0.9, 0, -1.5 + (i / 3) * 0.9)

	func drive(q: Person, dt: float) -> Array:
		if jail.on.is_empty():
			return [Vector3.ZERO, 0.0]
		_t -= dt
		var day: bool = jail.on.get("day", false)
		var to := spot()
		if day:
			var post := G.vec(jail.on.post)
			var a := float(i) * 1.3 + floorf(float(_leg) / 2.0) * 0.8
			to = post if _leg % 2 == 0 else post + Vector3(cos(a), 0, sin(a)) * 19.0
			tool = "axe_stone"
			if Brain.to(q, to).length() < 2.2 or _t < -14.0:
				task = "chop" if _leg % 2 == 1 else ""
				if _t < 0.0:
					_t = 7.0 if _leg % 2 == 1 else 1.0
					_leg += 1
				else:
					return [Vector3.ZERO, 0.0]
			task = ""
			q.state = "walk"
			return [Brain.to(q, to).normalized(), 1.5]
		tool = ""
		task = ""
		if Brain.to(q, to).length() > 1.2:
			q.global_position = to + Vector3(0, 0.3, 0)  # завели обратно
		q.state = "sit"
		return [Vector3.ZERO, 0.0]


## Стражник: обходит сруб, стоит у костра, заглядывает внутрь, гонится за беглецом.
class Watch extends Brain:
	var jail: Jail
	var _a := 0.0
	var _stand := 4.0
	var _beat := 0.0
	var second := false
	var _mad := false  # увидел подкоп и решил не церемониться
	var _come := false
	var _lost := 0.0

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("стражник")]

	func hurt(_q: Person, who: Node3D) -> void:
		if who == G.player:
			_mad = true

	func heard() -> void:
		if not _come:
			G.say(Lang.t("Стражник: Эй, что там за стук?"), "bad")
			jail.on.look = 0.0

	func options(a: Acts, _q: Person) -> bool:
		if not jail.on.get("day", false):
			return true
		var have := jail._haul()
		if have.is_empty():
			a.label += "\n" + Lang.t("Осталось принести мерок: %d") % ceili(jail.need() - float(jail.on.work))
		else:
			a.list.append(Acts.act(Lang.t("Сдать: %s") % ", ".join(have.map(func(e: Array) -> String: return "%s %d" % [Lang.low(Items.title(e[0])), e[1]])), have[0][0], "put", 0.6, jail.deliver))
		return true

	func drive(q: Person, dt: float) -> Array:
		if jail.on.is_empty():
			done = true
			return [Vector3.ZERO, 0.0]
		tool = "spear_stone"
		task = ""
		var on: Dictionary = jail.on
		var at := G.vec(on.at)
		var me := G.player.global_position
		var d := q.global_position.distance_to(me)
		_beat -= dt
		if on.get("day", false) and not _mad:
			# Присматривает: держится поодаль, вплотную не лезет.
			_come = false
			var v := Brain.to(q, me)
			if v.length() > 7.0:
				q.state = "walk"
				return [v.normalized(), 3.4 if v.length() > 16.0 else 1.9]
			if d > 2.5:
				q._yaw = atan2(-v.x, -v.z)
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		if _mad or on.out:
			var see := d < 5.0 or d < 22.0 and Brain.to(q, me).normalized().dot(-q.global_basis.z) > 0.2 and G.ray(q.global_position + Vector3(0, 1.5, 0), G.player.eye(), G.LAYER_TERRAIN | G.LAYER_BUILD).is_empty()
			_lost = 0.0 if see else _lost + dt
			if see and not _come:
				_come = true
				G.say(Lang.t("Стражник: Держи его!"), "bad")
			if _come:
				if _lost > 9.0:
					_come = false
					_mad = false
				if d < 1.9 and _beat < 0.0:
					_beat = 1.2
					task = "stab"
					jail.beat(26.0 if _mad else 9.0)
					if not _mad and not G.player.dead:
						_come = false
						jail.back()
					return [Vector3.ZERO, 0.0]
				if _mad and jail.inside(me) and d < 4.5 and _beat < 0.0:
					_beat = 1.4
					jail.beat(24.0)  # копьём в щель и в яму
					if G.player.dead:
						_mad = false
				q.state = "walk"
				return [Brain.to(q, me).normalized(), 3.7]
		var door := at + Basis(Vector3.UP, float(on.yaw)) * Vector3(0.3, 0, -HALF - 0.9)
		if float(on.look) <= 0.0 and not on.out and not second:
			if Brain.to(q, door).length() > 0.7:
				q.state = "walk"
				if not _come:
					_come = true
					G.say(Lang.t("Стражник идёт к двери"))
				return [Brain.to(q, door).normalized(), 1.3]
			_come = false
			on.look = GAP * G.rng.randf_range(0.7, 1.5) / Jail.strict(G.folk.villages[on.v])
			_check()
			return [Vector3.ZERO, 0.0]
		# Обход: круг, остановка у поста, снова круг.
		_stand -= dt
		if _stand > 0.0:
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		var to := at + Vector3(cos(_a), 0, sin(_a)) * 4.0
		if Brain.to(q, to).length() < 0.8:
			_a += 0.7
			if fmod(_a, TAU) < 0.7:
				_stand = G.rng.randf_range(12.0, 30.0)
		q.state = "walk"
		return [Brain.to(q, to).normalized(), 1.2]

	## Заглянул в камеру: накормил, а заметил яму или выбитые брёвна - наказал.
	func _check() -> void:
		var deep := jail.hole()
		if deep > 0.4:
			if G.rng.randf() < 0.35:
				_mad = true
				_come = true
				G.say(Lang.t("Стражник: Подкоп?! Ну всё, живым не уйдёшь"), "bad")
				return
			jail.mend()
			jail.beat(22.0)
			jail.more(0.6)
			if not G.player.dead:
				G.player.global_position = jail._bay()
				G.say(Lang.t("Стражник нашёл подкоп: избил, засыпал яму и накинул срок"), "bad")
			return
		if jail.broken() > 0:
			jail.beat(12.0)
			jail.more(0.3)
			for id: int in jail.on.ids:
				var p: Build.Piece = G.build.parts.get(id)
				if p:
					p.data.erase("shake")
			G.say(Lang.t("Стражник заметил расшатанное бревно, ударил и закрепил его"), "bad")
			return
		G.player.bag.gain({"id": "bread", "n": 1})
		G.player.thirst = maxf(G.player.thirst, 55.0)
		G.say(Lang.t("Стражник просунул хлеб и воду"))


## Идёт брать под стражу. Дошёл - запер; отбился или убежал - придут в другой раз.
class Taker extends Brain:
	var jail: Jail
	var _t := 40.0

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("стражник")]

	func options(a: Acts, q: Person) -> bool:
		a.list.append(Acts.act(Lang.t("Сдаться"), "@hand", "", 0.0, func() -> void: _take(q)))
		return true

	func _take(q: Person) -> void:
		done = true
		var v := q.village
		G.hud.fade(Lang.t("Под стражей"), func() -> void:
			if not jail.lock(v):
				v.rep = int(v.rep) - 5
				Jail.grudge(Jail.near_mates(), v, G.player.global_position)
				G.say(Lang.t("Запереть негде: выгнали за околицу"), "bad"))

	func drive(q: Person, dt: float) -> Array:
		tool = "spear_stone"
		_t -= dt
		var to := Brain.to(q, G.player.global_position)
		if _t < 0.0 or to.length() > 75.0 or G.player.dead or not q.village.has("wanted"):
			done = true
			return [Vector3.ZERO, 0.0]
		if to.length() < 1.7:
			_take(q)
			return [Vector3.ZERO, 0.0]
		q.state = "walk"
		return [to.normalized(), 4.1]


## Встречает изгнанного: берёт дары или выталкивает за околицу.
class Usher extends Brain:
	var jail: Jail
	var _t := 60.0
	var _wait := 14.0
	var _said := false
	var _beat := 0.0

	func label(q: Person) -> String:
		return "%s\n%s" % [q.pname, Lang.t("Тебя сюда пускать не велено. Разве что с дарами")]

	func options(a: Acts, q: Person) -> bool:
		for g: Array in Jail.gifts():
			a.list.append(Acts.act(Lang.t("Поднести в дар: %s %d") % [Lang.low(Items.title(g[0])), g[1]], g[0], "put", 0.6, func() -> void:
				if not G.player.bag.take(g[0], g[1]):
					return
				var v := q.village
				v.rep = int(v.rep) + int(g[2])
				v["pass"] = G.sky.time + 0.5
				v.get_or_add("stock", {})[g[0]] = int((v.stock as Dictionary).get(g[0], 0)) + int(g[1])
				G.snd.ui("coin")
				G.say(Lang.t("%s: ладно, до вечера можешь побыть. Репутация %d") % [q.pname, int(v.rep)], "ok")
				done = true))
		return true

	func drive(q: Person, dt: float) -> Array:
		var v := q.village
		_t -= dt
		_beat -= dt
		var me := G.player.global_position
		var far := G.flat(v.p).distance_to(G.flat(me))
		if _t < 0.0 or far > 42.0 or G.player.dead or not v.has("banned") or G.sky.time < float(v.get("pass", 0.0)):
			done = true
			return [Vector3.ZERO, 0.0]
		var to := Brain.to(q, me)
		if to.length() < 2.4:
			if not _said:
				_said = true
				G.say(Lang.t("%s: тебе здесь не рады. С дарами пущу, а нет - ступай прочь") % q.pname, "bad")
			q._yaw = atan2(-to.x, -to.z)
			_wait -= dt
			if _wait < 0.0 and _beat < 0.0:
				# Гонят тычками к околице.
				_beat = 1.6
				G.player.hurt(4.0, Lang.t("Вытолкали из деревни"))
				G.snd.any("thud", 1, me)
				G.player.velocity += ((me - v.p) * Vector3(1, 0, 1)).normalized() * 7.0 + Vector3(0, 2.0, 0)
			q.state = "idle"
			return [Vector3.ZERO, 0.0]
		q.state = "walk"
		return [to.normalized(), 3.0 if _wait > 0.0 else 4.2]


## Местный сиделец: сидит на лежанке, рад любой компании и всегда готов уйти с игроком.
class Convict extends Brain:
	var jail: Jail
	var c: Dictionary
	var at := Vector3.ZERO

	func label(q: Person) -> String:
		return "%s\n%s" % [q.pname, Lang.t("Сидит %s") % Jail.CRIMES[c.why]]

	func options(a: Acts, q: Person) -> bool:
		if jail.on.is_empty() or c in jail.on.get("pals", []):
			return true
		a.list.append(Acts.act(Lang.t("Позвать в отряд"), "@talk", "", 0.0, func() -> void:
			(jail.on.get_or_add("pals", []) as Array).append(c)
			c.t = float(c.t) + 9.0
			G.say(Lang.t("%s: да хоть сейчас! Выйдем - я с тобой") % q.pname, "ok")))
		return true

	func drive(q: Person, _dt: float) -> Array:
		q.collision_layer = G.LAYER_BODY
		if q.global_position.distance_to(at) > 0.8:
			q.global_position = at
		q.velocity = Vector3.ZERO
		q.state = "sit"
		return [Vector3.ZERO, 0.0]


## Стражник у острога, когда игрок на воле: за материал отдаст сидельца.
class Keeper extends Brain:
	var jail: Jail
	var post := Vector3.ZERO

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("стражник")]

	func options(a: Acts, q: Person) -> bool:
		var v := q.village
		var pay := Jail.ransom()
		var list: Array = v.get("convicts", [])
		if list.is_empty():
			return true
		if pay.is_empty():
			a.label += "\n" + Lang.t("Сидельцев: %d. Любого отдам за материал деревне, мерок: %d") % [list.size(), int(Jail.RANSOM)]
			return true
		a.list.append(Acts.act(Lang.t("Выкупить сидельца: %s") % ", ".join(pay.map(func(e: Array) -> String: return "%s %d" % [Lang.low(Items.title(e[0])), e[1]])), pay[0][0], "put", 0.6, func() -> void:
			if G.folk.squad.mates.size() >= Squad.MOST or list.is_empty():
				G.say(Lang.t("Больше людей не прокормить"), "bad")
				return
			var sum := 0.0
			for e: Array in pay:
				if G.player.bag.take(e[0], e[1]):
					sum += float(e[2])
			Jail.take_pay(v, sum)
			jail.take(v, list[0], post + Vector3(1.0, 0, -1.0))
			G.say(Lang.t("%s: забирай. Но сюда его больше не води, пусть ждёт на околице") % q.pname, "ok")))
		return true

	func drive(q: Person, _dt: float) -> Array:
		tool = "spear_stone"
		if not jail.on.is_empty() and jail.on.v == q.village.id:
			done = true
			return [Vector3.ZERO, 0.0]
		var to := Brain.to(q, post)
		q.state = "walk" if to.length() > 0.8 else "idle"
		return [to.normalized(), 1.4 if to.length() > 0.8 else 0.0]
