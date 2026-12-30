class_name Defend
extends RefCounted
## Люди против зверя. Хищник бросился на кого-то - ближние мужчины берут, что при них, встают между ним и жертвой, гонят или
## бьют; женщины, дети и старики бегут под крышу или за спины и кричат. Ночью у лагеря и привала караулят по сменам: караульный
## замечает зверя издали, будит остальных и отгоняет его факелом. Мирного зверя не трогают.

const BEAT := 0.6
const EAR := 32.0  # с такого расстояния мужчины бегут на крик
const NEAR := 22.0  # ближе этого остальные прячутся
const SPOT := 24.0  # караульный видит зверя
const MOST := 5  # больше на одного зверя не идут
const WEAK := 18.0  # тяжело ранен: отходит
const SIGHT := 45.0  # дальше от игрока звери на людей не охотятся и не убивают
const FATAL := 0.3  # так часто одинокий и тяжелораненый погибает
const WARY := 5.0  # суток после гибели деревня настороже: зверь ранит, но не убивает
const DARK := 21.9
const DAWN := 5.4

var now: Dictionary = {}  # номер зверя -> {c, foe, base, spot, calm, t}
var _on: Array[Person] = []  # кого сейчас ведёт тревога
var lost: Array = []  # кто погиб от зверя: {who, v, k, t}
var raids := 0  # сколько раз поднимали тревогу
var _t := 0.0
var _heal := 20.0
var _said := 0
var _shifts: Dictionary = {}  # отряд -> [до какой мс верно, кто караулит]


static func wild(c: Creature) -> bool:
	return is_instance_valid(c) and not c.dead and not c.tame and c.rider == false and c.d.has("dmg") and c.d.mood in ["wild", "angry"]


static func man(q: Person) -> bool:
	return not q.woman and not q.kid and not Kin.is_old(q.village, q.index) and not Kin.grey(q.village, q.index)


## Может ли сейчас сам распоряжаться ногами: не везут, не ведут связанным, не на судне и не на лесах.
static func able(q: Person) -> bool:
	if not is_instance_valid(q) or q.dead or q.tied or q.bearing or not q._way.is_empty() or q.collision_layer == 0 and q.state != "sleep":
		return false
	if not q._steps.is_empty() and q._steps[0].has("ride"):
		return false
	if q.brain == null or q.brain is Trek.Walker:
		return true
	var b := q.brain as Mate
	return b != null and not b.leave and not is_instance_valid(b.ship) and b.haul == null and b.stow == null and not is_instance_valid(b.ferry) and b.high.is_empty() and b.trip == null and not b.m.has("held") and not b.m.get("out", false)


func tick(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = BEAT
	_heal -= BEAT
	if _heal < 0.0:
		_heal = 20.0
		for q in G.folk.people:
			if is_instance_valid(q) and q.hp < 60.0 and q.alarm.is_empty() and (q.brain == null or q.brain is Mate):
				q.hp = minf(60.0, q.hp + 3.0)  # раны заживают за треть суток
	var bases: Variant = null
	for c in G.fauna.list:
		if not wild(c) or now.has(c.get_instance_id()):
			continue
		if c.state in ["hunt", "warn"]:
			if is_instance_valid(c._foe) and (c._foe is Person or c._foe is Player):
				_raise(c, false, c._foe.global_position)
			continue
		if c.state == "flee" or c._sulk > 0.0:
			continue
		if c.d.mood == "wild":
			if bases == null:
				bases = _bases()
			for b: Array in bases:
				if G.flat(c.global_position - (b[0] as Vector3)).length() < SPOT and _sees(b[1], c):
					_raise(c, true, b[0])
					break
		if not now.has(c.get_instance_id()):
			_prowl(c)
	if now.is_empty():
		return
	for id: int in now.keys():
		_step(now[id], id)
	if now.is_empty():
		_all_clear()


## Дикий зверь идёт и на людей, а не только на игрока: на того, кто под открытым небом и не у огня.
func _prowl(c: Creature) -> void:
	if c.global_position.distance_to(G.player.global_position) > SIGHT or c.blown or c._afloat or c.hp < float(c.d.hp) * 0.4:
		return
	var angry: bool = c.d.mood == "angry"
	var far := 4.0 if angry else 18.0 if G.sky.is_night() else 12.0
	if not angry and G.rng.randf() > 0.3:
		return
	var best: Person = null
	for q in G.folk.people:
		if not is_instance_valid(q) or q.global_position.distance_squared_to(c.global_position) > far * far or q.kid or not able(q):
			continue
		far = q.global_position.distance_to(c.global_position)
		best = q
	if best == null or G.fires.near_lit(best.global_position, 7.0) or c._walled(best.global_position):
		return
	if c.d.has("warn"):
		c._growl(best)
	else:
		c.chase(best)
		c.voice(0.0, true)


## Лагеря и привалы, у которых есть караул: [место, отряд].
func _bases() -> Array:
	var out := []
	for s in squads():
		var at := base(s)
		if at != Vector3.INF:
			out.append([at, s])
	return out


static func squads() -> Array[Squad]:
	var out: Array[Squad] = [G.folk.squad]
	for o: Squad in G.folk.fleet.crews():
		out.append(o)
	for b in G.folk.gang.list:
		out.append(b.squad)
	return out


static func base(s: Squad) -> Vector3:
	return s.halt.at if s.halt.on() else s.camp.at if not s.camp.is_empty() else Vector3.INF


## Есть ли в лагере кому заметить зверя: караульный или любой, кто не спит.
func _sees(s: Squad, c: Creature) -> bool:
	return s.mates.any(func(m: Dictionary) -> bool:
		var q := s.person(m)
		return q != null and able(q) and q.state != "sleep" and q.global_position.distance_to(c.global_position) < SPOT + 4.0)


## Караулит ли этот человек сейчас. Смены по трети ночи, охранники первыми; приставили караул приказом - второго не нужно.
func on_watch(s: Squad, m: Dictionary) -> bool:
	var k := s.get_instance_id()
	var ms := Time.get_ticks_msec()
	if not _shifts.has(k) or int(_shifts[k][0]) < ms:
		_shifts[k] = [ms + 2000, _stay(s, _shifts[k][1] if _shifts.has(k) else [])]
	return (_shifts[k][1] as Array).has(int(m.index) * 100 + hash(m.village) % 100)


var _turns: Dictionary = {}  # отряд -> какая сейчас смена


## Кто заступил, тот и стоит до конца смены. Сосед на миг занят, вылезает из шалаша - из-за этого весь караул заново не делят.
func _stay(s: Squad, was: Array) -> Array:
	var k := s.get_instance_id()
	var turn := floori(fposmod(G.sky.hour() - DARK, 24.0) / 2.6) + floori(G.sky.time - DARK / 24.0) * 100
	var same: bool = _turns.get(k, -1) == turn
	_turns[k] = turn
	var now_ := _shift(s)
	if not same or was.size() != now_.size():
		return now_
	for id: int in was:
		if not s.mates.any(func(m: Dictionary) -> bool:
			var q := s.person(m)
			return int(m.index) * 100 + hash(m.village) % 100 == id and q != null and not q.dead and not q.tied and q.hp >= 30.0 and not m.has("abed") and not m.get("away", false) and not m.get("wait", false)):
			return now_
	return was


func _shift(s: Squad) -> Array:
	var men := []
	var home := 0
	for m: Dictionary in s.mates:
		var q := s.person(m)
		if m.has("abed"):
			home += 1
			continue  # ночует у себя, сторожат те, кто остался
		if q == null or not able(q) or q.hp < 30.0 or not man(q) or m.get("away", false) or m.get("wait", false):
			continue
		if m.job == "guard":
			return []
		men.append(m)
	# Сторожат пришлые: у здешних свой дом, их отпускают спать к родне.
	var rest := men.filter(func(m: Dictionary) -> bool: return not Lodger.local(s.person(m).brain, s.person(m)))
	if not rest.is_empty():
		home += men.size() - rest.size()
		men = rest
	if men.is_empty() or men.size() + home < 2:
		return []
	var guards := men.filter(func(m: Dictionary) -> bool: return m.get("trade", "") == "guard")
	men = guards + men.filter(func(m: Dictionary) -> bool: return not m in guards)
	var n := 2 if s.mates.size() >= 7 and men.size() >= 4 else 1
	var turn := floori(fposmod(G.sky.hour() - DARK, 24.0) / 2.6)
	var out := []
	for i in n:
		var m: Dictionary = men[(turn * n + i) % men.size()]
		out.append(int(m.index) * 100 + hash(m.village) % 100)
	return out


## Караульный обходит огонь с факелом, иногда стоит и слушает.
func patrol(b: Mate, q: Person, at: Vector3) -> Array:
	b.tool = "torch"
	var i := (Time.get_ticks_msec() / 9000 + q.seed_v) % 12
	var a := i * TAU / 12.0 * (1.0 if q.seed_v % 3 else -1.0)
	var v := Brain.to(q, at + Vector3(cos(a), 0, sin(a)) * 5.5)
	q.state = "walk" if v.length() > 1.2 else "idle"
	return [v, (3.0 if v.length() > 14.0 else 1.1) if v.length() > 1.2 else 0.0]


func _raise(c: Creature, spot: bool, at: Vector3) -> void:
	raids += 1
	now[c.get_instance_id()] = {"c": c, "foe": c._foe, "base": at, "spot": spot, "calm": 0.0, "t": 0.0}


## Раз в полсекунды: кто ещё подбежит, не пора ли зверю отступить, не кончилось ли всё.
func _step(w: Dictionary, id: int) -> void:
	w.t += BEAT
	var ok := is_instance_valid(w.c) and not (w.c as Creature).dead
	var c: Creature = w.c if ok else null
	if ok and c.state in ["hunt", "warn"]:
		w.calm = 0.0
		w.spot = false
		if is_instance_valid(c._foe):
			w.foe = c._foe
	elif not ok or not w.spot or c.state == "flee" or G.flat(c.global_position - (w.base as Vector3)).length() > SPOT + 6.0:
		w.calm += BEAT
	if w.calm > 2.4 or w.t > 90.0:
		now.erase(id)
		if ok and _on.any(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).alarm.get("id", 0) == id and (q as Person).alarm.do == "fight"):
			c._sulk = maxf(c._sulk, 90.0)  # получил отпор или выдохся: на этих людей сегодня не пойдёт
			if c.state != "flee":
				drive_off(c, w.base)
		if is_instance_valid(w.c) and (w.c as Creature).dead:
			_spoils(w.c)
		return
	if not ok:
		return
	var foe: Node3D = w.foe if is_instance_valid(w.foe) else null
	var from: Vector3 = foe.global_position if foe else w.base
	var men: Array[Person] = []
	var near: Array[Person] = []
	for q in G.folk.people:
		if not is_instance_valid(q):
			continue
		var d := minf(q.global_position.distance_to(from), q.global_position.distance_to(c.global_position))
		if d > EAR:
			continue
		if not q.alarm.is_empty():
			if q.alarm.id == id and q.alarm.do == "fight":
				men.append(q)
			continue
		if not able(q) or not _cares(q, foe):
			continue
		if man(q) and q.hp >= WEAK:
			near.append(q)
		elif d < NEAR and not (q.brain == null and q.state == "sleep" and c._walled(q.global_position)):
			_enlist(q, w, id, "hide")
	near.sort_custom(func(a: Person, b: Person) -> bool: return a.global_position.distance_squared_to(c.global_position) < b.global_position.distance_squared_to(c.global_position))
	for q in near:
		if men.size() >= MOST:
			break
		if men.is_empty():
			_shout(q, c, w.spot)
		_enlist(q, w, id, "fight")
		men.append(q)
	if c.state == "flee":
		return
	# Толпа с огнём и криком пугает сильнее, чем больно бьёт.
	var press := 0.0
	for q in men:
		if q.global_position.distance_to(c.global_position) < 8.0:
			press += 0.10 if q.alarm.tool == "torch" else 0.035
	if float(c.d.rad) > 0.5 or c.kind == "tiger":
		press *= 0.6
	press *= 1.0 + 1.5 * (1.0 - c.hp / float(c.d.hp))
	if press > 0.0 and w.t > 3.0 and G.rng.randf() < press:
		drive_off(c, from)
	elif w.spot and w.t > 9.0 and not men.is_empty():
		c.chase(men[0])  # не ушёл от крика и огня - бой


## Сколько здоровья отнимет укус. Вдали от игрока и там, где недавно уже погибли, зверь только ранит и уходит.
func bite(c: Creature, q: Person, dmg: float) -> float:
	if q.hp > dmg:
		return dmg
	var v := q.village
	# Рядом свои - отобьют. Одинокого загрызает не каждый раз: чаще сбивает с ног и уходит.
	var alone := not _on.any(func(o: Variant) -> bool: return is_instance_valid(o) and o != q and (o as Person).alarm.get("do", "") == "fight" and (o as Person).global_position.distance_to(q.global_position) < 12.0)
	if alone and G.rng.randf() < FATAL and c.global_position.distance_to(G.player.global_position) < SIGHT and G.sky.time - float(v.get("mauled", -99.0)) > WARY:
		return dmg
	for o in G.fauna.list:
		if o != c and is_instance_valid(o) and not o.dead and o._foe == q and o.state in ["hunt", "warn"]:
			drive_off(o, q.global_position)  # и вся стая с ним
	drive_off(c, q.global_position)
	return maxf(0.0, q.hp - 4.0)


## Погиб от зверя: незаметно для игрока это не проходит.
func mourn(q: Person, c: Creature) -> void:
	q.village.mauled = snappedf(G.sky.time, 0.01)
	lost.append({"who": q.pname, "v": q.village.get("id", ""), "k": c.kind, "t": G.sky.time})
	if lost.size() > 40:
		lost.pop_front()
	if q.brain == null:
		G.say(Lang.t("%s: погиб житель, %s. Напал зверь: %s") % [q.village.name, q.pname, Lang.low(c.d.n)], "bad")


## Прогнали: уходит далеко и сегодня уже не вернётся.
static func drive_off(c: Creature, from: Vector3) -> void:
	c.scare(from)
	c._t = 8.0
	c._sulk = 90.0


## Чужой шайке до игрока дела нет, и деревне, которая его не терпит, тоже.
static func _cares(q: Person, foe: Node3D) -> bool:
	if not foe is Player:
		return true
	if q.brain is Mate:
		return (q.brain as Mate).s.host == null
	return int(q.village.get("rep", 0)) > -20


func _shout(q: Person, c: Creature, spot: bool) -> void:
	G.snd.say(q, "hi", 5.0)
	var ms := Time.get_ticks_msec()
	if ms > _said and q.global_position.distance_to(G.player.global_position) < 60.0:
		_said = ms + 20000
		G.say(Lang.t("%s: зверь рядом! %s!") % [q.pname, c.d.n] if spot else Lang.t("%s: %s! Все сюда!") % [q.pname, c.d.n], "bad")


func _enlist(q: Person, w: Dictionary, id: int, what: String) -> void:
	if q.state in ["sleep", "sit"] or q._lying:
		q._get_up()
	q.state = "idle"
	q._on = false
	q._left = 0.0
	q._load.visible = false
	q._goal = q.global_position
	q.alarm = {"id": id, "do": what, "w": w, "tool": "", "task": "", "t": 0.0, "cry": G.rng.randf_range(0.0, 1.5), "from": q.global_position}
	if what == "fight":
		q.alarm.tool = weapon(q)
	_on.append(q)


## Что при нём: у охранника и охотника лук, у лесоруба и плотника топор, у караульного факел, у прочих копьё или палка.
func weapon(q: Person) -> String:
	var b := q.brain as Mate
	if b and G.sky.is_night() and on_watch(b.s, b.m):
		return "torch"
	var trade := str(b.m.get("trade", "")) if b else q.role
	if trade in ["guard", "hunter"]:
		return "bow"
	if trade in ["wood", "build", "builder"]:
		return Folk.arm(q.village, "axe")
	if trade in ["hunt", "smith", "mine"]:
		return Folk.arm(q.village, "spear")
	return "stick" if not G.sky.is_night() or q.seed_v % 3 == 0 else "torch"


static func _sting(tool: String) -> float:
	return 9.0 if tool == "torch" or tool == "stick" else 15.0


## Куда идёт человек по тревоге: [направление, скорость].
func drive(q: Person, dt: float) -> Array:
	var a := q.alarm
	var b := q.brain as Mate
	if b and b.trip:
		if not b.trip.go(q, dt):
			return [Vector3.INF, 0.0]
		b.trip = null
	if b and q.hearth != Vector3.INF:
		return Lodger.out(b, q)  # спал дома: сперва в дверь
	if a.do == "shell":
		return G.folk.cannonade.flee(q, dt)
	a.t -= dt
	a.cry -= dt
	a.task = ""
	var w: Dictionary = a.w
	if not is_instance_valid(w.c) or not now.has(a.id):
		let_go(q)
		return [Vector3.ZERO, 0.0]
	var c: Creature = w.c
	if a.do == "fight" and q.hp < WEAK:
		a.do = "hide"  # тяжело ранен: за спины
		a.tool = ""
	var o := _fight(q, a, c, dt) if a.do == "fight" else _hide(q, a, c)
	if b and o[1] > 0.0 and not b.s.cabins.houses.is_empty():
		var to := q.global_position + (o[0] as Vector3)
		var p := b.s.cabins.lead(q, b, to)
		if b.trip:
			return [Vector3.INF, 0.0]
		if p != to:
			o[0] = Brain.to(q, p)
	return o


func _face(q: Person, v: Vector3, dt: float) -> void:
	q._yaw = lerp_angle(q._yaw, atan2(-v.x, -v.z), 1.0 - exp(-dt * 9.0))


func _fight(q: Person, a: Dictionary, c: Creature, dt: float) -> Array:
	var v := (c.global_position - q.global_position) * Vector3(1, 0, 1)
	var d := v.length()
	if a.cry < 0.0:
		a.cry = G.rng.randf_range(3.0, 6.0)
		G.snd.say(q, "hi", 2.0)
	if c.dead or c.state == "flee" or d > EAR + 8.0:
		# Бежит - вдогонку только на десяток шагов, и то криком.
		if not c.dead and d < 14.0 and G.flat(q.global_position - (a.from as Vector3)).length() < 12.0:
			q.state = "walk"
			return [v, 3.4]
		_face(q, v, dt)
		q.state = "idle"
		return [Vector3.ZERO, 0.0]
	var foe: Node3D = a.w.foe if is_instance_valid(a.w.foe) else null
	if a.tool == "bow":
		if d > 4.0 and d < 28.0 and _clean(q, c):
			_face(q, v, dt)
			q.state = "work"
			a.task = "aim"
			if a.t < 0.0:
				a.t = 1.9
				_loose_arrow(q, c, v)
			return [Vector3.ZERO, 0.0]
		if d <= 4.0:
			a.tool = Folk.arm(q.village, "axe")
		else:
			q.state = "walk"  # свой на линии выстрела или далеко: переходит
			return [v.rotated(Vector3.UP, 0.7 if q.seed_v % 2 else -0.7) if d < 20.0 else v, 3.4]
	# Караульный сперва гонит издали, вплотную к зверю, который не бросился, не лезет.
	var reach: float = 4.5 if a.w.spot else c.length() * 0.5 + float(c.d.rad) + 1.0
	if d < 5.0 and c.state == "hunt" and foe != q and not (foe is Person and (foe as Person).alarm.get("do", "") == "fight" and foe.global_position.distance_to(c.global_position) < 4.0):
		c.chase(q)  # встал между: зверь берётся за него
	if d > reach:
		var to := c.global_position
		if foe and foe != q and d > 7.0 and not a.get("past", false):
			to = foe.global_position + ((c.global_position - foe.global_position) * Vector3(1, 0, 1)).limit_length(2.0)
		var go := (to - q.global_position) * Vector3(1, 0, 1)
		if go.length() < 0.6:
			go = v
			a.past = true  # заслонил собой - и дальше на зверя. А то шаг к зверю, шаг назад к своему: бежали на месте, да ещё вдвоём в одной точке
		q.state = "walk"
		return [go, 4.9 if d > 4.0 else 3.2]
	_face(q, v, dt)
	if a.w.spot and d > c.length() * 0.5 + float(c.d.rad) + 1.4:
		q.state = "idle"
		q._wave = 0.3  # гонит издали: трясёт поднятым над головой, а не рубит воздух
		return [Vector3.ZERO, 0.0]
	q.state = "work"
	a.task = "stab" if str(a.tool).begins_with("spear") or a.tool == "torch" else "hew"
	if a.t < 0.0:
		a.t = G.rng.randf_range(1.1, 1.5)
		q._work = 0.0
		if not a.w.spot and absf(c.global_position.y - q.global_position.y) < 2.0:
			c.hurt(_sting(a.tool) * G.rng.randf_range(0.8, 1.2), q.global_position, q)
	return [Vector3.ZERO, 0.0]


## Не стоит ли кто свой на линии выстрела.
func _clean(q: Person, c: Creature) -> bool:
	var from := q.global_position + Vector3(0, 1.4, 0)
	var h := G.ray(from, c.global_position + Vector3(0, c.height() * 0.6, 0), G.SOLID | G.LAYER_BODY, [q.get_rid()])
	return h.is_empty() or h.collider == c


func _loose_arrow(q: Person, c: Creature, v: Vector3) -> void:
	var from := q.global_position + Vector3(0, 1.4, 0) + v.normalized() * 0.6
	var fly := from.distance_to(c.global_position) / 30.0
	var to := c.global_position + c.velocity * fly * 0.8 + Vector3(0, c.height() * 0.7 + 4.9 * fly * fly, 0)
	Shot.fire(from, (to - from).normalized() * 30.0, "arrow", 16.0, q)
	G.snd.at("bow", from)


## Прячется: в дом или шалаш, а нет его - за спины мужчин, и кричит, пока зверя не прогонят.
func _hide(q: Person, a: Dictionary, c: Creature) -> Array:
	var gone := c.dead or c.state == "flee"
	if a.cry < 0.0 and not gone:
		a.cry = G.rng.randf_range(2.2, 4.5)
		G.snd.say(q, "hurt", 5.0)
	if not a.has("roof"):
		a.roof = _roof(q, c)
	var to: Vector3 = a.roof
	if to == Vector3.INF:
		var men := _on.filter(func(o: Variant) -> bool: return is_instance_valid(o) and o.alarm.get("do", "") == "fight" and o.alarm.get("id", 0) == a.id)
		var off := ((q.global_position - c.global_position) * Vector3(1, 0, 1)).normalized()
		var far := q.global_position.distance_to(c.global_position)
		var behind := men.any(func(o: Person) -> bool: return o.global_position.distance_to(c.global_position) < far - 3.0)
		if far > (10.0 if behind else 18.0):
			q.state = "idle"
			var f := (c.global_position - q.global_position) * Vector3(1, 0, 1)
			q._yaw = atan2(-f.x, -f.z)
			return [Vector3.ZERO, 0.0]
		# От зверя прочь; если свои сбоку - к ним за спину, но не мимо зверя.
		to = q.global_position + off * 9.0
		if not men.is_empty():
			var m: Person = men[0]
			var side := ((m.global_position - c.global_position) * Vector3(1, 0, 1)).normalized()
			if side.dot(off) > 0.2:
				to = c.global_position + (side + off).normalized() * 13.0
	q._goal = to
	var v := (to - q.global_position) * Vector3(1, 0, 1)
	if a.roof != Vector3.INF and v.length() < 2.2:
		a.near = float(a.get("near", 0.0)) + q.lived  # место под крышей занято - замрёт рядом
	if v.length() < (0.6 if a.roof != Vector3.INF and float(a.get("near", 0.0)) < 4.0 else 1.3) or gone:
		q.state = "idle"
		return [Vector3.ZERO, 0.0]
	q.state = "walk"
	return [v, 4.6]


## Ближний кров, до которого зверь не ближе её самой.
func _roof(q: Person, c: Creature) -> Vector3:
	var all: Array[Vector3] = []
	var b := q.brain as Mate
	if b:
		var bed := b.s.bed_of(b.m) if not b.s.camp.is_empty() or b.s.cabins.lives() else null
		if bed:
			all.append(bed.xf.origin)
		if b.s.halt.on() and b.s.halt.hut != Vector3.INF:
			all.append(b.s.halt.hut)
	elif q.brain is Trek.Walker:
		var k: Dictionary = G.folk.trek._camps.get((q.brain as Trek.Walker).trek.id, {})
		if k.has("hut"):
			all.append(k.hut)
	elif q._roofed(q.home):
		all.append(q.home)
	var best := Vector3.INF
	var bd := 40.0
	for p in all:
		var d := p.distance_to(q.global_position)
		if d < bd and (d < 3.0 or p.distance_to(c.global_position) > d * 0.8):
			bd = d
			best = p
	return best


## Опасность позади: каждый возвращается к тому, чем был занят.
func let_go(q: Person) -> void:
	q.alarm = {}
	q.hp = maxf(q.hp, 40.0)  # перевязались
	q.state = "idle"
	q._t = 0.0
	q._on = false
	q._left = 0.0
	_on.erase(q)


func _all_clear() -> void:
	for q: Variant in _on.duplicate():
		if is_instance_valid(q) and not (q as Person).alarm.is_empty():
			let_go(q)
	_on.clear()


## Туша достаётся тем, кто дрался: один разделывает и несёт в общий запас.
func _spoils(c: Creature) -> void:
	if c.meat_left <= 0 or c.has_meta("hunted"):
		return
	var who: Person = null
	for q in _on:
		if is_instance_valid(q) and not q.dead and q.alarm.get("do", "") == "fight" and q.global_position.distance_to(c.global_position) < 26.0 and q._steps.is_empty() and not q.brain is Trek.Walker and (who == null or q.global_position.distance_to(c.global_position) < who.global_position.distance_to(c.global_position)):
			who = q
	if who == null:
		return
	var b := who.brain as Mate
	var home: Vector3 = who.village.fire if b == null else base(b.s) if base(b.s) != Vector3.INF else b.s.depot if b.s.depot != Vector3.INF else who.global_position
	if G.flat(home - c.global_position).length() > 60.0:
		home = who.global_position
	let_go(who)
	var q := who
	var i := c.get_instance_id()
	c.set_meta("hunted", true)
	var n := maxi(1, c.meat_left)
	var hide := int(c.d.get("hide", 0))
	var free_ := func() -> void:
		var o := instance_from_id(i)
		if o:
			o.remove_meta("hunted")
	var store := func() -> void:
		if instance_from_id(i) and not (instance_from_id(i) as Node).is_queued_for_deletion():
			return  # ещё не разделана
		if b:
			b.s.add("meat", n)
			b.s.add("hide", hide)
		else:
			Larder.add(q.village, n)
	who.assign([{"go": c.global_position, "r": 1.9, "do": "cut", "flesh": c.length(), "tool": "knife", "t": 5.0, "face": c.global_position, "carry": "", "late": true, "undo": free_, "fn": func() -> void:
			var o := instance_from_id(i) as Creature
			if o == null or o.meat_left <= 0:
				q._drop_steps()
				return
			G.fauna.list.erase(o)
			o.queue_free()},
		{"go": home, "r": 2.6, "do": "drop", "t": 0.8, "face": home, "carry": "carcass", "late": true, "wait": 90.0, "undo": store, "fn": store}])
