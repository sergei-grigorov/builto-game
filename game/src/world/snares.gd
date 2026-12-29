class_name Snares
extends Node3D
## Силки: петля на пригнутом пруте. Рядом с игроком ловится тот, кто по-настоящему прошёл сквозь петлю; вдали и во сне - по часам,
## с теми же шансами. Чьи они: "" - игрока, @squad и @crew - отряда и команды, иначе номер деревни.

const MOST: Dictionary = {"": 10, "@squad": 5, "@crew": 5}
const VILLAGE := 4
const QUIET := 15.0  # ближе к людям и огню зверь не подходит
const LURE := 12.0  # с такого расстояния чуют приманку
const HOUR := 1.0 / 24.0
## Шанс, что петля затянется на том, кто в неё ступил: маленькая и большая.
const HOLD: Array[Dictionary] = [
	{"rabbit": 0.8, "chicken": 0.8, "fox": 0.55, "monkey": 0.5},
	{"doe": 0.5, "deer": 0.42, "goat": 0.5, "rabbit": 0.25, "fox": 0.3, "monkey": 0.3}]
## Как часто кто ходит мимо: см. _hour.
const ROAM: Dictionary = {"rabbit": 4.0, "chicken": 2.0, "fox": 1.4, "monkey": 3.0, "doe": 3.0, "deer": 2.4, "goat": 2.2, "boar": 0.7, "wolf": 0.5, "bear": 0.25, "polar": 0.3, "tiger": 0.3}
const TEAR: Array[String] = ["boar", "wolf", "bear", "polar", "tiger", "cow", "horse", "camel", "croc"]  # эти петлю рвут
const BAIT: Dictionary = {
	"carrot": ["rabbit", "doe", "deer", "goat", "monkey"], "cabbage": ["rabbit", "doe", "deer", "goat"], "apple": ["rabbit", "doe", "deer", "goat", "monkey", "fox"],
	"grain": ["chicken", "rabbit", "doe", "deer"], "rice": ["chicken", "rabbit", "monkey"], "corn": ["chicken", "rabbit", "doe", "deer", "monkey"], "berries": ["rabbit", "chicken", "fox", "monkey", "doe"],
	"banana": ["monkey"], "mushroom": ["doe", "deer"], "meat": ["fox"], "poultry": ["fox"], "fish_perch": ["fox"], "fish_cod": ["fox"]}

var list: Array[Snare] = []
var _near: Array[Snare] = []  # те, что рядом с игроком
var _t := 0.0
var _slow := 0.0
var _clock := 0.0


## Один силок. r - запись, она же идёт в сохранение: что с ним, чья приманка, кто попался и когда.
class Snare:
	extends StaticBody3D

	var r: Dictionary
	var calm := true  # людей и огня рядом нет
	var fair := true  # то же, не считая самого игрока: он отойдёт
	var _rod: MeshInstance3D
	var _base: MeshInstance3D
	var _bit: MeshInstance3D = null
	var _prey: Node3D = null
	var _sk: Limbs = null
	var _jerk := 0.0
	var _next := 0.0

	func setup(q: Dictionary) -> void:
		r = q
		collision_layer = G.LAYER_BODY
		collision_mask = 0
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(0.62, 0.5, 0.42) * wide()
		cs.shape = b
		cs.position = Vector3(-0.06, 0.24, 0) * wide()
		add_child(cs)
		_base = G.model("", self)
		_rod = G.model("", self)
		for m: MeshInstance3D in [_base, _rod]:
			m.scale = Vector3.ONE * wide()
			m.visibility_range_end = 55.0
		_rod.position = Vector3(-0.46, 0, 0) * wide()

	func wide() -> float:
		return 1.45 if r.big else 1.0

	func at() -> Vector3:
		return global_position

	func mine() -> bool:
		return r.own == "" or str(r.own).begins_with("@")

	func small() -> bool:
		return r.get("k", "") in ["rabbit", "chicken", "fox", "monkey"]

	func alive() -> bool:
		return r.s == "held" and G.sky.time - float(r.ct) < (0.07 if small() else 0.7)

	func rotten() -> bool:
		return r.s == "held" and G.sky.time - float(r.ct) > 1.1

	## Вид по записи: прут пригнут или выпрямился, петля цела или порвана, приманка, добыча.
	func show_() -> void:
		_base.mesh = G.mesh("snare_peg" if mine() else "snare_peg_far")
		_rod.mesh = G.mesh({"set": "snare_rod", "held": "snare_rod_tight", "shut": "snare_rod_up", "torn": "snare_rod_torn"}[r.s])
		_rod.rotation = Vector3.ZERO
		if _bit:
			_bit.queue_free()
			_bit = null
		if r.s == "set" and r.get("bait", "") != "":
			_bit = G.item_model({"id": r.bait, "n": 1}, self, false)
			var box := _bit.mesh.get_aabb()
			var k := minf(1.0, 0.16 / maxf(0.01, box.get_longest_axis_size()))
			_bit.scale = Vector3.ONE * k
			_bit.position = Vector3(0.02, 0.015, 0) - (box.position + Vector3(box.size.x * 0.5, 0, box.size.z * 0.5)) * k
			_bit.visibility_range_end = 25.0
		if _prey:
			_prey.queue_free()
			_prey = null
			_sk = null
		if r.s == "held":
			_prey = Creature.prop(r.k, false)
			_sk = _prey.get_child(0) as Limbs
			add_child(_prey)
			_lay()

	## Живой бьётся на ногах, мёртвый лежит на боку.
	func _lay() -> void:
		var rad := float(Species.ALL[r.k].rad)
		if alive():
			_prey.transform = Transform3D(Basis(Vector3.UP, float(r.get("ky", 0.0))), Vector3.ZERO)
			for q: String in Creature.LEGS:
				_sk.pose(q + "1", Vector3.ZERO, 1.0)
				_sk.pose(q + "2", Vector3.ZERO, 1.0)
		else:
			_prey.transform = Transform3D(Basis(Vector3.UP, float(r.get("ky", 0.0))) * Basis(Vector3.BACK, PI * 0.5), Vector3(0, rad * 0.75, 0))
		_prey.set_meta("dead", not alive())

	func _process(dt: float) -> void:
		if r.s != "held" or _prey == null:
			return
		var far := global_position.distance_to(G.player.global_position)
		if far > 50.0:
			return
		if not alive():
			if not _prey.get_meta("dead", false):
				_lay()
				_rod.rotation = Vector3.ZERO
			return
		# Бьётся рывками: дёрнулся, постоял, снова.
		_next -= dt
		if _next < 0.0:
			_next = G.rng.randf_range(1.2, 3.8)
			_jerk = 1.0
			G.snd.at("step_leaves", global_position, -9.0, 0.1)
			G.snd.at("creak", global_position, -17.0, 0.5)
			if G.rng.randf() < 0.3 and Species.ALL[r.k].has("s"):
				G.snd.at(Species.ALL[r.k].s, global_position, -8.0, 0.1)
		_jerk = maxf(0.0, _jerk - dt * 1.1)
		var tm := Time.get_ticks_msec() * 0.001
		var a := sin(tm * 26.0) * _jerk * _jerk
		_rod.rotation = Vector3(a * 0.10, 0, a * 0.16 - _jerk * 0.05)
		_prey.position = Vector3(a * 0.05, absf(a) * 0.05, sin(tm * 19.0) * 0.05 * _jerk)
		_prey.rotation.y = float(r.get("ky", 0.0)) + a * 0.35
		_sk.pose("neck", Vector3(-0.25 * (1.0 - _jerk) + a * 0.3, 0, 0), 0.2)
		for i in 4:
			_sk.pose(Creature.LEGS[i] + "1", Vector3(sin(tm * 21.0 + i * 1.7) * 0.6 * _jerk, 0, 0), 0.4)

	func title() -> String:
		var n := Lang.t("Большой силок") if r.big else Lang.t("Силок")
		if str(r.own).begins_with("@"):
			n += Lang.t(" отряда") if r.own == "@squad" else Lang.t(" команды")
		elif r.own != "":
			n += ", " + str(G.folk.villages.get(r.own, {}).get("name", Lang.t("чужой")))
		return n

	func hail(a: Acts) -> void:
		var id := a.hand_id()
		a.label = title()
		match r.s:
			"set":
				a.label += Lang.t(", насторожен")
				if r.get("bait", "") != "":
					a.label += ". " + Lang.t("Приманка: ") + Lang.low(Items.title(r.bait))
				elif BAIT.has(id):
					a.list.append(Acts.act(Lang.t("Положить приманку"), id, "put", 0.6, func() -> void: G.snares.lay_bait(self)))
				if not fair:
					a.label += Lang.t(". Рядом люди или огонь: зверь не подойдёт")
				elif r.get("bait", "") == "" and float(r.get("place", 0.5)) < 0.3:
					a.label += Lang.t(". Место голое: нужна приманка")
				a.list.append(Acts.act(Lang.t("Снять"), item(), "take", 0.6, func() -> void: G.snares.lift(self)))
			"held":
				var one := Lang.low(Species.ALL[r.k].n)
				if rotten():
					a.label += Lang.t(". В петле ") + one + Lang.t(", уже протухло")
					a.list.append(Acts.act(Lang.t("Выбросить"), "bone", "take", 0.6, func() -> void: G.snares.empty(self)))
					return
				a.label += Lang.t(". В петле ") + one + (Lang.t(", бьётся") if alive() else "")
				if alive() and not small():
					a.list.append(Acts.act(Lang.t("Добить"), id if id != "" else "@hand", "stab", 0.7, func() -> void: G.snares.finish(self)))
				else:
					a.list.append(Acts.act(Lang.t("Забрать"), "carcass", "take", 0.7, func() -> void: G.snares.collect(self)))
				if alive():
					a.list.append(Acts.act(Lang.t("Отпустить"), "@hand", "take", 0.7, func() -> void: G.snares.free_(self)))
			"shut":
				a.label += Lang.t(", сработал впустую") if not r.get("done", false) else Lang.t(", пустой")
				a.list.append(Acts.act(Lang.t("Насторожить"), item(), "put", 0.9, func() -> void: G.snares.arm(self)))
				a.list.append(Acts.act(Lang.t("Снять"), item(), "take", 0.6, func() -> void: G.snares.lift(self)))
			"torn":
				a.label += Lang.t(", петля порвана")
				if G.player.bag.count("rope") > 0 or G.player.bag.count("fiber") >= 4:
					a.list.append(Acts.act(Lang.t("Починить"), "rope", "put", 1.0, func() -> void: G.snares.mend(self)))
				a.list.append(Acts.act(Lang.t("Разобрать"), "stick", "take", 0.6, func() -> void: G.snares.lift(self)))

	func item() -> String:
		return "snare_big" if r.big else "snare"


# --- учёт


func of(own: String) -> Array[Snare]:
	return list.filter(func(q: Snare) -> bool: return q.r.own == own)


func most(own: String) -> int:
	return int(MOST.get(own, VILLAGE))


## Поставить. bait - сразу с приманкой.
func add(p: Vector3, yaw: float, big: bool, own := "", bait := "") -> Snare:
	return _make({"p": G.arr(p), "yaw": snappedf(yaw, 0.01), "big": big, "own": own, "s": "set", "bait": bait, "bt": G.sky.time, "seen": G.sky.time, "tick": G.sky.time, "place": snappedf(place(p), 0.01)})


func _make(r: Dictionary) -> Snare:
	var q := Snare.new()
	q.setup(r)
	add_child(q)
	q.global_position = G.vec(r.p)
	q.rotation.y = float(r.yaw)
	q.show_()
	list.append(q)
	_slow = 0.0
	return q


func drop(q: Snare) -> void:
	list.erase(q)
	_near.erase(q)
	q.queue_free()


## Годится ли место: пусто - да, иначе почему нет.
func refuse(p: Vector3, n: Vector3, own := "") -> String:
	if of(own).size() >= most(own):
		return Lang.t("Больше %d силков не обойти: сними старый") % most(own)
	if G.world.water_level(p.x, p.z) > p.y - 0.05:
		return Lang.t("Здесь мокро")
	if n.y < 0.8:
		return Lang.t("Слишком круто")
	if absf(G.world.surface(p.x, p.z, p.y + 0.6) - p.y) > 0.3 or Fauna.built(p, 1.0) or G.world.top(p.x, p.z) > p.y + 0.6:
		return Lang.t("Силок ставят под открытым небом, на земле")
	for q in list:
		if q.global_position.distance_to(p) < 2.0:
			return Lang.t("Рядом уже стоит силок")
	return ""


## Насколько место хорошее: у кустов, в подлеске и по дороге к воде зверь ходит чаще. 0 - голое поле, 1 - самая тропа.
static func place(p: Vector3) -> float:
	var n := 0.0
	for k: Vector2i in Sight._cells(p, 7.5):
		for it: Dictionary in G.flora._near.get(k, {}).get("items", []):
			var t: String = FloraDefs.LIST[it.k].t
			if t in ["bush", "berry", "tree"] and G.flat(it.p - p).length() < 7.5:
				n += 0.5 if t == "tree" else 1.0
	var wet := false
	for i in 8:
		for r: float in [9.0, 20.0]:
			wet = wet or G.world.water_level(p.x + cos(i * PI / 4) * r, p.z + sin(i * PI / 4) * r) > -900.0
	return clampf(n / 4.0 + (0.25 if wet else 0.0), 0.0, 1.0)


## Нет ли рядом людей, огня и лагеря. me - считать ли самого игрока.
static func quiet(p: Vector3, me := true) -> bool:
	if G.fires.near_lit(p, QUIET) or G.folk.inside(p, QUIET) or me and not G.player.asleep and G.player.global_position.distance_to(p) < QUIET:
		return false
	for s: Squad in [G.folk.squad, G.folk.crew]:
		if not s.camp.is_empty() and G.flat(s.camp.at - p).length() < QUIET:
			return false
	return not G.folk.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and q.global_position.distance_to(p) < QUIET)


# --- кто попался


func _process(dt: float) -> void:
	if list.is_empty() or G.player == null or not G.player.active:
		return
	_slow -= dt
	if _slow < 0.0:
		_slow = 1.0
		_near.clear()
		for q in list:
			if q.global_position.distance_to(G.player.global_position) < 60.0:
				_near.append(q)
				q.fair = quiet(q.global_position, false)
				q.calm = q.fair and quiet(q.global_position)
				_strangers(q)
	_clock -= dt
	if _clock < 0.0:
		_clock = 2.0
		for q: Snare in list.duplicate():
			_by_clock(q)
	_t -= dt
	if _t > 0.0 or _near.is_empty():
		return
	_t = 0.1
	for q in _near:
		if q.r.s == "set":
			_watch(q)
			if q.r.s == "set":
				_trip(q)


## Ступил ли кто-нибудь в петлю.
func _watch(q: Snare) -> void:
	var p := q.global_position
	for c in G.fauna.list:
		if c.dead or c.tame or c.rider or c.yoke or absf(c.global_position.y - p.y) > 0.8:
			continue
		if G.flat(c.global_position - p).length() > 0.30 * q.wide() + float(c.d.rad) * 0.6 or not c.state in ["walk", "flee", "hunt"]:
			continue
		if int(c.get_meta("noose", 0)) > Time.get_ticks_msec():
			continue
		c.set_meta("noose", Time.get_ticks_msec() + 4000)  # один проход - одна попытка
		var hold: Dictionary = HOLD[1 if q.r.big else 0]
		if TEAR.has(c.kind) or hold.is_empty() or not hold.has(c.kind):
			if float(c.d.rad) > 0.25 and (TEAR.has(c.kind) or G.rng.randf() < 0.4):
				_snap(q, "torn")
				if c.d.mood == "flee":
					c.scare(p)
			continue
		if G.rng.randf() < float(hold[c.kind]):
			var yaw := c._yaw - q.rotation.y
			G.fauna.list.erase(c)
			c.queue_free()
			grip(q, c.kind, yaw)
			return
		if q.r.get("bait", "") != "" and G.rng.randf() < 0.5:
			q.r.bait = ""  # стащил и ушёл
			q.show_()


## Попался.
func grip(q: Snare, kind: String, yaw := 0.0, when := -1.0) -> void:
	q.r.s = "held"
	q.r.k = kind
	q.r.ky = snappedf(yaw, 0.01)
	q.r.ct = when if when >= 0.0 else G.sky.time
	q.r.bait = ""
	q.r.erase("fate")
	q.show_()
	if when < 0.0:
		G.snd.at("bow", q.global_position, 0.0, -0.35)
		G.snd.at("step_leaves", q.global_position, 0.0)
		if q.r.own == "" and q.global_position.distance_to(G.player.global_position) < 40.0:
			G.say(Lang.t("Силок сработал: %s!") % Lang.low(Species.ALL[kind].n), "ok")


func _snap(q: Snare, how: String) -> void:
	q.r.s = how
	q.r.bait = ""
	q.r.erase("done")
	q.show_()
	G.snd.at("bow", q.global_position, -2.0, -0.3)


## Споткнуться можно и самому: бегом или в темноте. Своя метка видна, шагом её обходят.
func _trip(q: Snare) -> void:
	var P := G.player
	if P.vehicle or P.mount or P.climbing or P.global_position.distance_to(q.global_position) > 0.32 * q.wide() + 0.12 or P.ground_speed() < (4.5 if q.mine() else 2.4):
		return
	_snap(q, "shut")
	P.velocity *= 0.15
	P.hurt(3.0, Lang.t("споткнулся"))
	G.say(Lang.t("Запнулся о силок"), "bad")


## Прохожий, который о силке не знает, может его сбить. Хозяева метку видят.
func _strangers(q: Snare) -> void:
	if q.r.s != "set":
		return
	for o in G.folk.people:
		if is_instance_valid(o) and o.global_position.distance_to(q.global_position) < 0.5 and G.rng.randf() < 0.3 and not _his(o, q):
			_snap(q, "shut")
			G.snd.say(o, "hurt", -4.0)
			return


func _his(o: Person, q: Snare) -> bool:
	if q.r.own == "" or str(q.r.own).begins_with("@"):
		return o.brain is Mate
	return o.village.get("id", "") == q.r.own


## Зверь выбирает, куда идти: к приманке за дюжину метров, на тропу с петлёй - если она под боком.
func lure(c: Creature) -> Vector3:
	if _near.is_empty() or c.tame or c.dead:
		return Vector3.INF
	for q in _near:
		if q.r.s != "set" or not q.calm:
			continue
		var to := G.flat(q.global_position - c.global_position)
		var l := to.length()
		var likes: bool = (BAIT.get(q.r.get("bait", ""), []) as Array).has(c.kind)
		if l > (LURE if likes else 6.0) or absf(q.global_position.y - c.global_position.y) > 4.0:
			continue
		if G.rng.randf() < (0.75 if likes else 0.10 + 0.25 * float(q.r.get("place", 0.5))):
			return q.global_position + Vector3(to.x, 0, to.y).normalized() * 1.1 if l > 0.1 else q.global_position
	return Vector3.INF


# --- по часам


## Силок, на который никто не смотрит, живёт по часам: зверь проходит, попадается, уходит, портится.
func _by_clock(q: Snare) -> void:
	var now := G.sky.time
	var r := q.r
	if now < float(r.tick):
		r.tick = now  # часы перевели назад
	var gap := now - float(r.tick)
	if gap < HOUR:
		return
	if gap > 4.0:
		r.tick = now - 4.0
	var far := q.global_position.distance_to(G.player.global_position)
	var alone := gap > HOUR * 1.8 or far > 60.0 or far > 25.0 and Creature.unseen(q)
	var was: String = r.s + str(r.get("k", "")) + str(r.get("bait", ""))
	var calm := quiet(q.global_position)
	while now - float(r.tick) >= HOUR:
		r.tick = float(r.tick) + HOUR
		if r.get("bait", "") != "" and float(r.tick) - float(r.bt) > (1.2 if G.sky.rain > 0.3 else 2.5):
			r.bait = ""  # склевали, размокла
		if r.s == "set" and alone and calm:
			_hour(q, float(r.tick))
		elif r.s == "held":
			_fate(q, float(r.tick))
	if was != r.s + str(r.get("k", "")) + str(r.get("bait", "")):
		q.show_()
	if alone:
		Trapper.by_clock(q)


## Как часто сквозь петлю кто-нибудь проходит, раз в сутки.
static func traffic(r: Dictionary) -> float:
	return (0.35 + 0.55 * float(r.get("place", 0.5))) * (2.2 if r.get("bait", "") != "" else 0.7) * (0.6 if r.big else 1.0)


func _hour(q: Snare, t: float) -> void:
	var h := fposmod(t, 1.0) * 24.0
	var stir := 2.2 if h > 5.0 and h < 8.0 or h > 17.0 and h < 21.0 else 0.4 if h >= 8.0 and h <= 17.0 else 1.0
	if G.rng.randf() > 1.0 - exp(-traffic(q.r) * stir * HOUR):
		return
	var kind := _who(q)
	if kind == "":
		return
	var hold: Dictionary = HOLD[1 if q.r.big else 0]
	if TEAR.has(kind) or not hold.has(kind):
		q.r.s = "torn"
		q.r.bait = ""
	elif G.rng.randf() < maxf(0.6, float(hold[kind])):
		grip(q, kind, G.rng.randf() * TAU, t)


## Кто здесь водится и ходит мимо; приманка зовёт своих.
func _who(q: Snare) -> String:
	var biome := G.world.biome(q.global_position.x, q.global_position.z)
	var hold: Dictionary = HOLD[1 if q.r.big else 0]
	var pool := {}
	var sum := 0.0
	for k: String in ROAM:
		if not (Species.ALL[k].b as Array).has(biome) or not hold.has(k) and not TEAR.has(k):
			continue  # крупный обходит маленькую петлю стороной
		var w := float(ROAM[k])
		if q.r.get("bait", "") != "" and not TEAR.has(k):
			w *= 1.6 if (BAIT[q.r.bait] as Array).has(k) else 0.25
		if hold.has(k):
			w *= 0.5 + float(hold[k])
		pool[k] = w
		sum += w
	var at := G.rng.randf() * sum
	for k: String in pool:
		at -= float(pool[k])
		if at <= 0.0:
			return k
	return ""


## Долго не проверял: зверь ушёл с петлёй, добычу утащила лиса, а что осталось - протухло.
func _fate(q: Snare, t: float) -> void:
	var held := t - float(q.r.ct)
	if held > 1.0 and not q.r.has("fate"):
		q.r.fate = 1
		var x := G.rng.randf()
		if x < 0.35 and not q.small():
			q.r.s = "torn"
		elif x < (0.45 if q.small() else 0.55):
			q.r.s = "shut"  # лиса
			q.r.done = true
	elif held > 2.4:
		q.r.s = "shut"
		q.r.done = true
	if q.r.s != "held":
		q.r.erase("k")


# --- руками


## Силок в руке, взгляд на землю: «Поставить».
func offer(a: Acts, at: Vector3, n: Vector3) -> void:
	var id := a.hand_id()
	var no := refuse(at, n)
	var yaw := G.player.yaw
	a._show_ghost("snare_all", Transform3D(Basis(Vector3.UP, yaw), at), Vector3.ONE * (1.45 if id == "snare_big" else 1.0), no == "")
	if no != "":
		a.label = no
		return
	a.label = Lang.t("Хорошее место: зверь тут ходит") if place(at) > 0.55 else a.label
	if not quiet(at, false):
		a.label = Lang.t("Рядом люди или огонь: зверь не подойдёт")
	a.list.push_front(Acts.act(Lang.t("Поставить"), id, "put", 1.2, func() -> void:
		if refuse(at, n) == "" and G.player.bag.take(id, 1):
			add(at, yaw, id == "snare_big")
			G.snd.at("creak", at, -8.0, 0.3)
			G.snd.at("step_leaves", at, -6.0)
			G.hud.tips.did("snare")))


func lay_bait(q: Snare) -> void:
	var id := G.player.acts.hand_id()
	if not is_instance_valid(q) or not BAIT.has(id) or q.r.s != "set":
		return
	G.player.bag.use_hand()
	q.r.bait = id
	q.r.bt = G.sky.time
	q.show_()
	G.snd.at("step_leaves", q.global_position, -10.0)


func arm(q: Snare) -> void:
	if not is_instance_valid(q):
		return
	q.r.s = "set"
	q.r.seen = G.sky.time
	q.r.tick = G.sky.time
	q.r.bait = ""
	q.r.erase("done")
	q.r.erase("k")
	q.show_()
	G.snd.at("creak", q.global_position, -9.0, 0.3)


func mend(q: Snare) -> void:
	if is_instance_valid(q) and (G.player.bag.take("rope", 1) or G.player.bag.take("fiber", 4)):
		arm(q)


## Снять: целый вернётся в рюкзак, от порванного остаются палки.
func lift(q: Snare) -> void:
	if not is_instance_valid(q):
		return
	_theft(q)
	var p := q.global_position
	if q.r.s == "torn":
		G.player.bag.gain({"id": "stick", "n": 3 if q.r.big else 1}, p)
	else:
		G.player.bag.gain({"id": q.item(), "n": 1}, p)
		if q.r.get("bait", "") != "":
			G.player.bag.gain({"id": q.r.bait, "n": 1}, p)
	G.snd.ui("take", -5.0)
	drop(q)


func finish(q: Snare) -> void:
	if is_instance_valid(q) and q.r.s == "held":
		q.r.ct = minf(float(q.r.ct), G.sky.time - 0.71)
		Fx.burst(q.global_position + Vector3(0, 0.4, 0), Creature.RED, 7, 1.6, 0.03)
		G.snd.at("thud", q.global_position, -5.0, 0.2)


## Туша из петли: та же, что после охоты, свежесть - с тех пор как зверь затих.
static func load_of(r: Dictionary) -> Dictionary:
	var d: Dictionary = Species.ALL[r.k]
	var meat := int(d.get("meat", 0)) + int(d.get("poultry", 0))
	var kg := snappedf(clampf(meat * 3.2 + float(d.get("hide", 0)) * 2.0 + float(d.get("bone", 0)) * 1.2, 1.5, 62.0), 0.1)
	return {"id": "carcass", "n": 1, "kind": r.k, "bare": false, "meat": meat, "kg": kg, "grown": 1.0, "age": snappedf(clampf((G.sky.time - float(r.ct)) * Sky3D.DAY * 0.6, 2.0, Sky3D.DAY), 1.0)}


func collect(q: Snare) -> void:
	if not is_instance_valid(q) or q.r.s != "held":
		return
	var st := load_of(q.r)
	if not G.player.acts.shoulder(st):
		return
	_theft(q)
	G.hud.tips.did("snare_take")
	empty(q)


func empty(q: Snare) -> void:
	if not is_instance_valid(q):
		return
	q.r.s = "shut"
	q.r.done = true
	q.r.seen = G.sky.time
	q.r.erase("k")
	q.show_()


func free_(q: Snare) -> void:
	if not is_instance_valid(q) or not q.alive():
		return
	_theft(q)
	var c := G.fauna.add(q.r.k, q.global_position + Vector3(0, 0.1, 0))
	c._yaw = q.rotation.y + float(q.r.get("ky", 0.0))
	c.scare(G.player.global_position)
	empty(q)


## Обчистить чужой силок - кража, как и прочее чужое.
func _theft(q: Snare) -> void:
	if q.mine():
		return
	var v: Dictionary = G.folk.villages.get(q.r.own, {})
	if v.is_empty() or G.folk.elder.heads(v):
		return
	var cost := float(Folk.price("rope")) + (float(Folk.price("meat")) * int(Species.ALL[q.r.k].get("meat", 1)) if q.r.s == "held" else 0.0)
	G.folk.gossip.spoil(q.global_position, "steal", 5, {"cost": cost}, v)


# --- запись


func save() -> Array:
	return list.map(func(q: Snare) -> Dictionary: return q.r.duplicate())


func restore(a: Array) -> void:
	for r: Dictionary in a:
		if r.has("p") and (r.get("k", "") == "" or Species.ALL.has(r.k)):
			_make(r)


# --- вид


## Все сетки силка лепятся один раз и лежат среди прочих под своими именами.
static func keep() -> void:
	var s := Shaped.Soup.new()
	_peg(s, Color("c94f3a"))
	G.keep_mesh("snare_peg", Shaped.to_mesh(s))
	s = Shaped.Soup.new()
	_peg(s, Color("e8dcc0"))
	G.keep_mesh("snare_peg_far", Shaped.to_mesh(s))
	for q: Array in [["snare_rod", 1.0], ["snare_rod_tight", 0.72], ["snare_rod_up", 0.16], ["snare_rod_torn", 0.10]]:
		s = Shaped.Soup.new()
		_sapling(s, q[1], Vector3.ZERO, str(q[0]))
		G.keep_mesh(q[0], Shaped.to_mesh(s))
	s = Shaped.Soup.new()
	_peg(s, Color("c94f3a"))
	_sapling(s, 1.0, Vector3(-0.46, 0, 0), "snare_rod")
	G.keep_mesh("snare_all", Shaped.to_mesh(s))
	for big: bool in [false, true]:
		s = Shaped.Soup.new()
		_bundle(s, big)
		G.keep_mesh("snare_big" if big else "snare", Shaped.to_mesh(s))


## Колышек с лоскутом и две рогульки, на которых держится петля.
static func _peg(s: Shaped.Soup, rag: Color) -> void:
	Props.cord(s, PackedVector3Array([Vector3(0.20, -0.08, 0.05), Vector3(0.195, 0.10, 0.045), Vector3(0.20, 0.30, 0.05)]), 0.017, Shaped.BARK * 1.1, 25.0, 0.8)
	Shaped.ball(s, Vector3(0.20, 0.305, 0.05), Vector3(0.018, 0, 0), Vector3(0, 0.012, 0), Vector3(0, 0, 0.018), Shaped.SAPWOOD, 0.0, 8)
	# Лоскут: узел и два хвостика.
	Props.hoop(s, Vector3(0.199, 0.255, 0.049), Vector3.UP, 0.020, 0.010, rag, 22.0, 10)
	for e: float in [-1.0, 1.0]:
		Props.cord(s, PackedVector3Array([Vector3(0.215, 0.255, 0.052), Vector3(0.250, 0.235 + 0.01 * e, 0.052 + 0.016 * e), Vector3(0.275, 0.185, 0.052 + 0.030 * e)]), 0.012, rag, 22.0, 0.7)
	for e: float in [-1.0, 1.0]:
		var z := 0.135 * e
		Props.cord(s, PackedVector3Array([Vector3(0.0, -0.05, z), Vector3(0.005, 0.08, z * 1.02), Vector3(-0.004, 0.20, z * 1.05)]), 0.011, Shaped.BARK, 25.0, 0.8)
		Props.cord(s, PackedVector3Array([Vector3(0.003, 0.14, z * 1.03), Vector3(0.010, 0.18, z * 0.86), Vector3(0.012, 0.215, z * 0.80)]), 0.008, Shaped.BARK, 25.0, 0.7)
	# Перекладинка между рогульками и пара травинок у входа.
	Props.cord(s, PackedVector3Array([Vector3(0.006, 0.182, -0.16), Vector3(0.0, 0.180, 0.0), Vector3(0.006, 0.184, 0.16)]), 0.008, Shaped.BARK * 1.15, 25.0)


## Прут от комля o: bend - насколько пригнут, 1 - верхушка смотрит в землю у петли.
static func _sapling(s: Shaped.Soup, bend: float, o: Vector3, kind: String) -> void:
	var p := PackedVector3Array()
	var a := 0.10
	var at := o + Vector3(0, -0.06, 0)
	const N := 11
	for i in N:
		p.append(at)
		# Комель прямой, гнётся верх.
		a += bend * 2.75 / N * (0.35 + 1.3 * float(i) / N)
		at += Vector3(sin(a), cos(a), 0) * 0.088
	Props.cord(s, p, 0.019, Shaped.BARK * 1.05, 25.0, 0.42)
	for i: int in [4, 7]:
		# Сучки со срезанными концами.
		var side := Vector3(-0.25, 0.75, 0.6 if i == 4 else -0.6).normalized()
		Props.cord(s, PackedVector3Array([p[i], p[i] + side * 0.03, p[i] + side * 0.055]), 0.008, Shaped.BARK, 25.0, 0.8)
	var tip := p[N - 1]
	Props.hoop(s, tip - (tip - p[N - 2]) * 0.25, tip - p[N - 2], 0.013, 0.007, Shaped.ROPE, 0.0, 8)
	match kind:
		"snare_rod":
			var top := o + Vector3(0.46, 0.215, 0)
			Props.cord(s, PackedVector3Array([tip, tip.lerp(top, 0.5) + Vector3(0.01, 0, 0), top]), 0.007, Shaped.ROPE)
			_noose(s, o + Vector3(0.46, 0.115, 0), 0.098)
		"snare_rod_tight":
			var low := o + Vector3(0.46, 0.12, 0)
			Props.cord(s, PackedVector3Array([tip, tip.lerp(low, 0.5), low]), 0.007, Shaped.ROPE)
			Props.hoop(s, low, Vector3(0.2, 1, 0.1).normalized(), 0.030, 0.008, Shaped.ROPE, 0.0, 10)
		"snare_rod_up":
			Props.cord(s, PackedVector3Array([tip, tip + Vector3(0.025, -0.09, 0.01), tip + Vector3(0.03, -0.20, 0.0)]), 0.007, Shaped.ROPE)
			_noose(s, tip + Vector3(0.03, -0.25, 0.0), 0.052)
		"snare_rod_torn":
			Props.cord(s, PackedVector3Array([tip, tip + Vector3(0.03, -0.07, 0.01), tip + Vector3(0.035, -0.13, -0.015)]), 0.007, Shaped.ROPE)
			for e: float in [-1.0, 0.0, 1.0]:
				Props.cord(s, PackedVector3Array([tip + Vector3(0.035, -0.125, -0.015), tip + Vector3(0.035 + 0.012 * e, -0.150, -0.012), tip + Vector3(0.035 + 0.024 * e, -0.172, -0.02 + 0.01 * e)]), 0.004, Shaped.ROPE, 0.0, 0.5)


## Петля стоит поперёк тропы.
static func _noose(s: Shaped.Soup, c: Vector3, r: float) -> void:
	var p := PackedVector3Array()
	for i in 17:
		var a := PI * 0.5 + TAU * i / 16.0
		p.append(c + Vector3(0.004 * sin(a * 2.0), sin(a) * r, cos(a) * r * 1.12))
	Props.cord(s, p, 0.007, Shaped.ROPE)
	Shaped.ball(s, c + Vector3(0, r, 0), Vector3(0.012, 0, 0), Vector3(0, 0.014, 0), Vector3(0, 0, 0.012), Shaped.ROPE * 0.9, 0.0, 7)


## Свёрнутый силок: палки крест-накрест, на них моток с петлёй.
static func _bundle(s: Shaped.Soup, big: bool) -> void:
	var l := 0.25 if big else 0.19
	var sticks := [[0.42, 0.0], [-0.42, 0.024]] if not big else [[0.40, 0.0], [-0.40, 0.026], [0.62, 0.052], [-0.62, 0.030]]
	for q: Array in sticks:
		var x := Vector3(cos(q[0]), 0, sin(q[0])) * l
		var up := Vector3(0, 0.02 + q[1], 0)
		Props.cord(s, PackedVector3Array([up - x, up - x * 0.3 + Vector3(0, 0.006, 0), up + x * 0.4, up + x]), 0.015, Shaped.BARK * 1.08, 25.0, 0.75)
		for e: float in [-1.0, 1.0]:
			Shaped.ball(s, up + x * e, Vector3(0.012, 0, 0), Vector3(0, 0.012, 0), Vector3(0, 0, 0.012), Shaped.SAPWOOD, 0.0, 7)
	var top := 0.062 if not big else 0.098
	for i in 3 if not big else 4:
		Props.hoop(s, Vector3(0.006 * (i % 2), top + 0.017 * i, 0.004 * i), Vector3(0.05 * (i % 2), 1, 0.04).normalized(), (0.080 if not big else 0.105) - 0.005 * i, 0.011, Shaped.ROPE * (0.94 + 0.05 * (i % 3)), 0.0, 18)
	Props.cord(s, PackedVector3Array([Vector3(0.07, top + 0.02, 0.03), Vector3(0.13, top - 0.01, 0.06), Vector3(0.17, 0.022, 0.09), Vector3(0.23, 0.012, 0.08), Vector3(0.25, 0.012, 0.03), Vector3(0.21, 0.012, -0.01), Vector3(0.165, 0.016, 0.02), Vector3(0.17, 0.022, 0.09)]), 0.009, Shaped.ROPE)
