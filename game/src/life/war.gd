class_name War
extends RefCounted
## Отношения деревень. Делят лес и камень, ссорятся в гостях, завидуют богатым. Дошло до вражды - идут набегом с тем оружием,
## какое уже умеют делать. Победитель берёт соседей под себя. Рядом с игроком всё это видно и ему можно вмешаться.

const RAID := 3.2  # суток между набегами одной вражды
const REST := 3.0  # столько суток после набега зализывают раны: ни сами не идут, ни на них
const FEW := 5  # меньше взрослых: не воюют, откупаются
const DOWN := 18.0  # тяжело ранен: садится и дальше не бьётся
const FATAL := 0.15  # так часто тяжёлая рана смертельна

var rel: Dictionary = {}  # "a|b" -> отношения от -100 до 100
var wars: Array = []  # {a, b, next, since}
var _tick := 3.0
var when: Dictionary = {}  # "a|b" -> до какого дня прожиты отношения этой пары
var quiet := false  # доживаем прошлое: вслух не говорим
var raid: Dictionary = {}  # идущий набег: {a, b, men, foes, t, hold}


static func key(a: Dictionary, b: Dictionary) -> String:
	return "%s|%s" % ([a.id, b.id] if str(a.id) < str(b.id) else [b.id, a.id])


func value(a: Dictionary, b: Dictionary) -> int:
	return int(rel.get(key(a, b), 10))


func shift(a: Dictionary, b: Dictionary, k: int) -> void:
	rel[key(a, b)] = clampi(value(a, b) + k, -100, 100)


## Кем пострадавшая деревня приходится деревне игрока: own - она же, foe - враг, peace - сосед, none - игрок ничей. Одно правило на
## всё, что он натворил: у врага - дело военное и дома не судят, у соседа - судят и дома, а деревни ссорятся. См. Gossip.
static func stance(home: Dictionary, victim: Dictionary) -> String:
	if home.is_empty() or victim.is_empty():
		return "none"
	if home.id == victim.id:
		return "own"
	return "foe" if G.folk.war.at_war(home, victim) else "peace"


func at_war(a: Dictionary, b: Dictionary) -> bool:
	return wars.any(func(w: Dictionary) -> bool: return w.a == a.id and w.b == b.id or w.a == b.id and w.b == a.id)


func tick(dt: float) -> void:
	if not raid.is_empty():
		_raid(dt)
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 10.0
	var near := G.folk.around(G.player.global_position, 2, true).filter(func(v: Dictionary) -> bool: return v.born)
	for i in near.size():
		for j in range(i + 1, near.size()):
			_life(near[i], near[j], 10.0 / Sky3D.DAY)
			when[key(near[i], near[j])] = G.sky.time
	for w: Dictionary in wars.duplicate():
		if G.sky.time > float(w.next) and raid.is_empty():
			w.next = G.sky.time + RAID * G.rng.randf_range(0.8, 1.25)
			var a: Dictionary = G.folk.villages[w.a]
			var b: Dictionary = G.folk.villages[w.b]
			# Нападает тот, у кого людей больше и оружие лучше.
			if might(b) * G.rng.randf_range(0.7, 1.3) > might(a):
				var t := a
				a = b
				b = t
			if G.folk.elder.heads(a):
				continue  # в поход ведёт только приказ старосты: см. Ties.march
			if int(a.pop) < FEW:
				# Идти некому, а сосед сам не нападает: худой мир лучше.
				peace(a, b, -10)
				if a.seen or b.seen:
					G.say(Lang.t("%s и %s помирились: воевать некому") % [a.name, b.name], "ok")
				continue
			if not rested(a) or not rested(b):
				w.next = G.sky.time + G.rng.randf_range(0.4, 0.9)
				continue
			strike(a, b)


## Деревня и её соседи без игрока: прошлое проживают разом, от последнего раза до сегодня. Полдня за шаг.
func apart(v: Dictionary) -> void:
	for w: Dictionary in _beside(v):
		_past(v, w)


func _beside(v: Dictionary) -> Array:
	return G.folk.around(v.p, 2).filter(func(w: Dictionary) -> bool: return w.id != v.id and G.flat(w.p).distance_to(G.flat(v.p)) < 900.0).slice(0, 3)


var _told := {}  # деревня -> с кем прошлое уже сочли


## То же, но по соседу за раз. Ложь - есть ещё.
func apart_soon(v: Dictionary) -> bool:
	var done: Dictionary = _told.get_or_add(v.id, {})
	for w: Dictionary in _beside(v):
		if not done.has(w.id):
			done[w.id] = true
			_past(v, w)
			return false
	_told.erase(v.id)
	return true


func _past(a: Dictionary, b: Dictionary) -> void:
	var k := key(a, b)
	# В первые дни мир тихий, у прежних сохранений прошлое считаем от последней встречи.
	var t0 := maxf(3.0, float(when.get(k, minf(a.last, b.last) if a.born and b.born else 0.0)))
	var gone := G.sky.time - t0
	when[k] = G.sky.time
	if gone < 0.5:
		return
	for e: Dictionary in [a, b]:
		if not e.get("ready", false):
			Kin.found(e, Ages.souls(e))
	var had := at_war(a, b)
	var lords := [a.get("lord", ""), b.get("lord", "")]
	quiet = true
	for i in mini(int(gone * 2.0), 120):
		Ages.clock = t0 + gone * (i + 1.0) / int(gone * 2.0)
		if a.get("lord", "") == b.id or b.get("lord", "") == a.id:
			# Вассалы со временем уходят из-под чужой руки.
			if G.rng.randf() < 0.03:
				a.erase("lord")
				b.erase("lord")
			continue
		if not at_war(a, b):
			shift(a, b, G.rng.randi_range(-14, 10 if a.style == b.style else 14))
			if value(a, b) < -55 and int(a.pop) > 3 and int(b.pop) > 3:
				declare(a, b, Lang.t("делят лес") if a.style in ["wood", "tent"] else Lang.t("делят камень и глину"))
		elif G.rng.randf() < 0.5 / RAID:
			var up := might(a) * G.rng.randf_range(0.7, 1.3) > might(b)
			var from := a if up else b
			var to := b if up else a
			var win := might(from) * G.rng.randf_range(0.4, 1.15) > might(to)
			_end(from, to, win, G.rng.randi() % 2, G.rng.randi() % 2)
			if win or G.rng.randf() < 0.5:
				to.scar = Ages.clock
		elif G.rng.randf() < 0.08:
			peace(a, b, -10)
	quiet = false
	Ages.clock = -1.0
	for w: Dictionary in wars:
		if w.a == a.id and w.b == b.id or w.a == b.id and w.b == a.id:
			w.next = G.sky.time + RAID * G.rng.randf_range(0.2, 1.2)
			if not had and (a.seen or b.seen):
				G.say(Lang.t("%s и %s теперь враждуют: %s") % [a.name, b.name, w.why], "bad")
	if a.seen or b.seen:
		if a.get("lord", "") == b.id and lords[0] != b.id:
			G.say(Lang.t("%s захватила %s") % [b.name, a.name], "bad")
		elif b.get("lord", "") == a.id and lords[1] != a.id:
			G.say(Lang.t("%s захватила %s") % [a.name, b.name], "bad")


## Игрок вошёл в деревню, а у неё вражда с соседями: набег может быть в самом разгаре или вот-вот начнётся.
func meet(v: Dictionary) -> void:
	if not raid.is_empty() or int(v.pop) < FEW or not rested(v):
		return
	for w: Dictionary in wars:
		if w.a != v.id and w.b != v.id:
			continue
		var foe: Dictionary = G.folk.villages.get(w.b if w.a == v.id else w.a, {})
		if foe.is_empty() or int(foe.pop) < FEW or not rested(foe):
			continue
		if G.rng.randf() < 0.5:
			w.next = G.sky.time + RAID * G.rng.randf_range(0.8, 1.25)
			strike(foe, v)
		else:
			w.next = minf(float(w.next), G.sky.time + G.rng.randf_range(0.015, 0.08))
		return


## Обычная жизнь двух соседей: торговля сближает, общий лес и камень ссорят.
func _life(a: Dictionary, b: Dictionary, dt: float) -> void:
	if a.get("lord", "") == b.id or b.get("lord", "") == a.id or G.flat(a.p).distance_to(G.flat(b.p)) > 900.0:
		return
	if G.rng.randf() > dt * 6.0:
		return
	var k := G.rng.randi_range(-7, 7)
	if a.style == b.style:
		k -= 5  # рубят один лес, ломают один камень
	else:
		k += 3  # есть чем меняться
	if absi((a.done as Array).size() - (b.done as Array).size()) > 5:
		k -= 3
	shift(a, b, k)
	if value(a, b) < -55 and not at_war(a, b) and int(a.pop) > 3 and int(b.pop) > 3 and G.sky.time > 3.0:
		declare(a, b, Lang.t("делят лес") if a.style in ["wood", "tent"] else Lang.t("делят камень и глину"))


func declare(a: Dictionary, b: Dictionary, why: String) -> void:
	if at_war(a, b) or a == b:
		return
	wars.append({"a": a.id, "b": b.id, "next": G.sky.time + RAID * 0.5, "since": G.sky.time, "why": why})
	rel[key(a, b)] = -80
	if (a.seen or b.seen) and not quiet:
		G.say(Lang.t("%s и %s теперь враждуют: %s") % [a.name, b.name, why], "bad")


func peace(a: Dictionary, b: Dictionary, k := 0) -> void:
	wars = wars.filter(func(w: Dictionary) -> bool: return not (w.a == a.id and w.b == b.id or w.a == b.id and w.b == a.id))
	rel[key(a, b)] = k


static func might(v: Dictionary) -> float:
	return float(v.pop) * (1.0 + 0.35 * Folk.tier(v)) * (1.15 if (v.done as Array).has("tower") else 1.0)


## Отошла ли деревня от прошлого набега, своего или чужого.
static func rested(v: Dictionary) -> bool:
	return G.sky.time - float(v.get("raided", -99.0)) > REST


## Горстке людей не до боя: отдают дань, и вражда кончена.
func _yield(a: Dictionary, b: Dictionary) -> void:
	var gift := mini(int(b.coins) / 3, 30)
	b.coins = int(b.coins) - gift
	a.coins = int(a.coins) + gift
	b.raided = snappedf(G.sky.time, 0.01)
	b.lord = a.id  # данник, а не враг
	peace(a, b, -5)
	G.folk.elder.ties.bought_off.call_deferred(a, b, gift)
	if a.seen or b.seen:
		G.say(Lang.t("%s отдаёт дань деревне %s, набега не будет") % [b.name, a.name], "ok")


## Сколько здоровья отнимет удар в набеге. Бьются не до последнего: тяжелораненый садится и выживает, а погибает за набег
## не больше одного на шестерых. Удары игрока сюда не попадают: это его дело.
func soften(q: Person, dmg: float) -> float:
	var w := q.brain as Warrior
	if w and w.down:
		return 0.0
	if q.hp - dmg > DOWN:
		return dmg
	var v := q.village
	var dead: Dictionary = raid.get("dead", {})
	var n := int(dead.get(v.get("id", ""), 0))
	# В большой деревне считают от тех, кто вышел драться, а не от всех жителей.
	var side := int(raid.get("n" if raid.get("a", {}).get("id", "") == v.get("id", "") else "m", 0))
	if w and not raid.is_empty() and int(v.pop) > FEW and n < mini((int(v.pop) + n) / 6, maxi(1, side / 6)) and G.rng.randf() < FATAL:
		dead[v.id] = n + 1
		return maxf(dmg, q.hp)
	if w:
		w.down = true
	return maxf(0.0, q.hp - maxf(4.0, DOWN * 0.6))


## Набег. Игрок рядом с обороняющимися - бьются по-настоящему, иначе решают числа.
func strike(a: Dictionary, b: Dictionary) -> void:
	if int(b.pop) < FEW:
		_yield(a, b)
		return
	a.raided = snappedf(G.sky.time, 0.01)
	b.raided = a.raided
	if not G.folk._live.has(b.id):
		var win := might(a) * G.rng.randf_range(0.6, 1.4) > might(b)
		_end(a, b, win, G.rng.randi() % 2, G.rng.randi() % 2)
		if win or G.rng.randf() < 0.4:
			b.scar = Ages.now()
		return
	var dir := ((a.p as Vector3) - (b.p as Vector3)) * Vector3(1, 0, 1)
	dir = dir.normalized()
	var men: Array[Person] = []
	var n := clampi(int(a.pop) / 2, 2, 7)
	var who := Kin.pick(a, n)  # идут настоящие жители: кто не вернётся, того в деревне больше нет
	n = who.size()
	var from := _muster(b.p, dir)
	for i in n:
		var p := from + dir.cross(Vector3.UP) * (i - n * 0.5) * 2.4 + dir * (i % 3) * 2.0
		if G.world.water_level(p.x, p.z) > -900.0:
			p = from
		var w := Warrior.new()
		w.own = a
		w.foe = b
		w.attack = true
		w.setup(a, i)
		men.append(Brain.spawn(a, who[i], ["hunter", "builder", "smith"][i % 3], p, w))
	clash(a, b, men)
	G.say(Lang.t("%s: набег! Идут из деревни %s") % [b.name, a.name], "bad")
	G.snd.ui("ui_no")


## Сошлись: мужчины и часть женщин деревни b берутся за оружие, дети прячутся. done(победили ли) - вместо исхода войны, см. Foray.
func clash(a: Dictionary, b: Dictionary, men: Array[Person], done := Callable()) -> void:
	var dir := (((a.p as Vector3) - (b.p as Vector3)) * Vector3(1, 0, 1)).normalized()
	var foes: Array[Person] = []
	for q in G.folk.people:
		if q.village == b and not q.guest and not q in men:
			if q.kid or q.woman and G.rng.randf() < 0.6:
				q.flee(b.p + dir * 60.0)
				continue
			q._drop_steps()
			q._get_up()
			q.state = "idle"
			var w := Warrior.new()
			w.own = b
			w.foe = a
			w.setup(b, foes.size())
			q.brain = w
			foes.append(q)
	raid = {"a": a, "b": b, "men": men, "foes": foes, "t": 0.0, "hold": 0.0, "n": men.size(), "m": foes.size(), "dead": {}}
	if done.is_valid():
		raid.done = done


## Откуда выходит набег: со стороны своей деревни и так, чтобы не встать на глазах у игрока.
static func _muster(c: Vector3, dir: Vector3) -> Vector3:
	var best := c + dir * 46.0
	var far := 0.0
	for r: float in [118.0, 104.0, 90.0, 76.0, 62.0, 52.0]:
		for a: float in [0.0, 0.25, -0.25, 0.5, -0.5, 0.8, -0.8]:
			var p := c + dir.rotated(Vector3.UP, a) * r
			if G.world.water_level(p.x, p.z) > -900.0 or Ford.crosses(p, c):
				continue
			p.y = G.world.top(p.x, p.z)
			if Rim.unseen(p):
				return p
			var d := p.distance_to(G.player.global_position)
			if d > far:
				far = d
				best = p
	return best


func _alive(list: Array) -> Array:
	return list.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not q.dead and q.brain is Warrior and not (q.brain as Warrior).down)


func _raid(dt: float) -> void:
	raid.t += dt
	var men := _alive(raid.men)
	var foes := _alive(raid.foes)
	var a: Dictionary = raid.a
	var b: Dictionary = raid.b
	var over := ""
	if int(raid.n) - men.size() >= ceili(int(raid.n) / 3.0):
		over = "lose"  # выбыла треть: дальше не лезут
	elif not foes.is_empty() and int(raid.m) - foes.size() >= ceili(int(raid.m) / 3.0):
		over = "win"
	elif foes.is_empty():
		# Поле за ними: стоят у огня, пока деревня не сдастся.
		var in_place := men.filter(func(q: Person) -> bool: return G.flat(q.global_position).distance_to(G.flat(b.fire)) < 8.0).size()
		raid.hold += dt if in_place > 0 else 0.0
		if raid.hold > 9.0:
			over = "win"
	if raid.t > 190.0 or not G.folk._live.has(b.id):
		over = "win" if men.size() * might(a) / maxf(1.0, a.pop) > foes.size() * might(b) / maxf(1.0, b.pop) else "lose"
	if over == "":
		return
	for q: Variant in raid.men:
		if is_instance_valid(q) and (q as Person).brain is Warrior:
			((q as Person).brain as Warrior).retreat = true
	for q: Variant in raid.foes:
		if is_instance_valid(q) and (q as Person).brain is Warrior:
			(q as Person).brain = null
			(q as Person).state = "idle"
			(q as Person)._t = 0.0
	var done: Callable = raid.get("done", Callable())
	raid = {}
	if done.is_valid():
		done.call(over == "win")
		return
	_end(a, b, over == "win", 0, 0)  # погибших уже вычли: см. Person.hurt


func _end(a: Dictionary, b: Dictionary, win: bool, lost_a: int, lost_b: int) -> void:
	Kin.lose(a, mini(lost_a, int(a.pop) / 6), FEW, "march")
	Kin.lose(b, mini(lost_b, int(b.pop) / 6), FEW, "raid")
	var known: bool = (a.seen or b.seen) and not quiet
	if not quiet:
		G.folk.elder.ties.fought.call_deferred(a, b, win)
	if win:
		b.lord = a.id
		for k: String in a.knows:
			b.knows[k] = true
		var loot := mini(int(b.coins) / 2, 60)
		b.coins = int(b.coins) - loot
		a.coins = int(a.coins) + loot
		# Вассалы победителя переходят вместе с ним, а бывшие соседи побеждённого свободны.
		for k: String in G.folk.villages:
			if G.folk.villages[k].get("lord", "") == b.id:
				G.folk.villages[k].erase("lord")
		b.erase("feuds")
		peace(a, b, 5)
		if known:
			G.say(Lang.t("%s захватила %s") % [a.name, b.name], "bad")
		if int(b.pop) > 8 and G.rng.randf() < 0.2:
			G.folk.exodus.raze(b, false, true)
	else:
		b.tired = G.sky.time
		if G.rng.randf() < 0.45 or int(a.pop) < FEW:
			peace(a, b, -20)
			if known:
				G.say(Lang.t("%s отбилась. %s просит мира") % [b.name, a.name], "ok")
		elif known:
			G.say(Lang.t("%s отбила набег") % b.name, "ok")
	if G.folk._live.has(b.id):
		G.folk._people(b)


## Игрок вмешался: ударил воина или вступился.
func touched(q: Person) -> void:
	if raid.is_empty() or raid.has("done"):
		return  # дрался за свой отряд: спросят потом со всех разом
	var side: Dictionary = raid.b if q.village == raid.a else raid.a
	G.folk.thanks(side, 6.0, "fight")
	G.folk.grudge.saw(q.village, side)
	q.village.rep = int(q.village.rep) - 8
	for o: Person in _alive(raid.men if q.village == raid.a else raid.foes):
		(o.brain as Warrior).mad = true


func save() -> Dictionary:
	return {"rel": rel, "wars": wars, "when": when}


func restore(d: Dictionary) -> void:
	rel = d.get("rel", {})
	wars = d.get("wars", [])
	when = d.get("when", {})


## Воин: ищет ближнего врага, бьётся копьём, топором или стреляет.
class Warrior extends Brain:
	var own: Dictionary
	var foe: Dictionary
	var attack := false
	var retreat := false
	var down := false  # тяжело ранен
	var mad := false  # игрок ударил - теперь и он враг
	var bow := false
	var gun := false
	var dmg := 12.0
	var _hit := 0.0
	var _aim := 0.0
	var _near: Person = null
	var _look := 0.0
	var _vain := 0  # стрелы подряд, от которых цели ничего не сделалось
	var _was := 0.0  # здоровье цели при прошлом выстреле

	func setup(v: Dictionary, i: int) -> void:
		var t := Folk.tier(v)
		bow = i % 3 == 1
		gun = bow and v.knows.has("gun")
		dmg = [9.0, 12.0, 15.0, 18.0, 22.0][clampi(t, 0, 4)]
		tool = "musket" if gun else "bow" if bow else Folk.arm(v, "spear" if i % 2 == 0 else "axe")

	func label(q: Person) -> String:
		return Lang.t("%s, %s деревни %s") % [q.pname, Lang.t("воин") if not q.woman else Lang.t("воительница"), own.name]

	func hurt(q: Person, who: Node3D) -> void:
		if who == G.player:
			mad = true
			G.folk.war.touched(q)

	func _seek(q: Person) -> void:
		_look = 0.6
		var old := _near.get_instance_id() if is_instance_valid(_near) else 0
		_near = null
		var bd := 70.0
		for o in G.folk.people:
			if o.dead or not o.brain is Warrior or (o.brain as Warrior).own.id != foe.id or (o.brain as Warrior).retreat or (o.brain as Warrior).down:
				continue
			var d := o.global_position.distance_to(q.global_position)
			if d < bd:
				bd = d
				_near = o
		if old != (_near.get_instance_id() if _near else 0):
			_vain = 0
			_was = 0.0

	func drive(q: Person, dt: float) -> Array:
		_hit -= dt
		_look -= dt
		task = ""
		if retreat:
			var away := ((own.p as Vector3) - q.global_position) * Vector3(1, 0, 1)
			if G.flat(q.global_position).distance_to(G.flat(foe.p)) > 70.0:
				done = true
			return [away.normalized(), 2.2 if down else 3.6]  # раненый ковыляет
		if down:
			q.state = "sit"
			tool = ""
			return [Vector3.ZERO, 0.0]
		if _look < 0.0 or not is_instance_valid(_near) or _near.dead or _near.brain is Warrior and (_near.brain as Warrior).down:
			_seek(q)
		var goal: Node3D = _near
		if mad and G.player.global_position.distance_to(q.global_position) < 16.0:
			goal = G.player
		if goal == null:
			var c: Vector3 = foe.fire if attack else own.fire
			var v := Brain.to(q, c + Vector3(sin(q.seed_v), 0, cos(q.seed_v)) * 3.0)
			return [v.normalized(), 2.6 if v.length() > 1.2 else 0.0]
		var v := Brain.to(q, goal.global_position)
		var d := v.length()
		q._yaw = lerp_angle(q._yaw, atan2(-v.x, -v.z), 1.0 - exp(-dt * 8.0)) if d < 24.0 else q._yaw
		if bow:
			# Дерево или угол дома на пути: три стрелы мимо - подходит ближе.
			if d < (22.0 if _vain < 3 else 7.0):
				task = "aim"
				_aim += dt
				if _aim > (3.4 if gun else 1.9):
					_aim = 0.0
					var hp: float = (goal as Person).hp if goal is Person else 0.0
					_vain = _vain + 1 if goal is Person and hp >= _was and _was > 0.0 else 0
					_was = hp
					var from := q.global_position + Vector3(0, 1.35, 0) + v.normalized() * 0.6
					var to := goal.global_position + Vector3(0, 1.0, 0)
					var sp := 120.0 if gun else 27.0
					var fly := from.distance_to(to) / sp
					var lead: Vector3 = to + (goal as CharacterBody3D).velocity * fly * 0.7 + Vector3(0, 4.9 * fly * fly * (0.2 if gun else 1.0), 0)
					var miss := Vector3(G.rng.randf_range(-1, 1), G.rng.randf_range(-0.6, 0.6), G.rng.randf_range(-1, 1)) * 0.045 * d * 0.5
					Shot.fire(from, (lead + miss - from).normalized() * sp, "bullet" if gun else "arrow", dmg * (2.4 if gun else 1.2), q)
					G.snd.at("shot" if gun else "bow", from, 0.0)
					if gun:
						Fx.dust(from, 0.8, Color("dcd8d0"))
				return [Vector3.ZERO, 0.0] if d > 5.0 else [-v.normalized(), 2.8]
			return [v.normalized(), 3.2]
		if d > 1.7:
			return [v.normalized(), 3.4 if d < 26.0 else 2.6]
		task = "stab" if tool.begins_with("spear") else "hew"
		if _hit < 0.0:
			_hit = G.rng.randf_range(0.9, 1.4)
			q._work = 0.0
			G.snd.any("chop", 3, q.global_position + Vector3(0, 1, 0), -2.0)
			if goal == G.player:
				G.player.hurt(dmg * 0.8, Lang.t("убили в бою"))
			else:
				(goal as Person).hurt(dmg * G.rng.randf_range(0.7, 1.3), q.global_position, q)
		return [Vector3.ZERO, 0.0]
