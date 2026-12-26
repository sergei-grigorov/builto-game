class_name Envoy
extends Brain
## Гонец: в деревне беда, а игрок ходит рядом. Приходит, просит еды или материалов и ждёт ответа. Помощь идёт в дело и
## поднимает доброе имя, отказ и молчание его роняют.

const NEAR := 230.0
const EVERY := 1.6  # суток между просьбами одной деревни
const STUFF: Dictionary = {"wood": ["log", "log_birch", "log_clean", "beam", "plank", "stick"], "stone": ["block", "stone", "brick"], "adobe": ["adobe", "brick", "clay"], "stilt": ["bamboo", "log", "plank", "stick"], "tent": ["log", "plank", "stick", "hide"]}
const WEIGHT: Dictionary = {"log": 1.0, "log_birch": 1.0, "log_clean": 1.0, "beam": 0.8, "plank": 0.25, "stick": 0.08, "block": 0.4, "stone": 0.12, "brick": 0.12, "adobe": 0.2, "clay": 0.12, "bamboo": 0.5, "hide": 0.4}

static var _wait := 20.0
static var _near := 0.0

var food := true
var need := 5.0  # порций еды или мерок материала
var gone := false
var _t := 0.0
var _met := false


func _init() -> void:
	polite = true
	walks = true


## Раз в несколько секунд: у кого из соседей беда и не пора ли просить.
static func watch(dt: float) -> void:
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = 5.0
	var me := G.player.global_position
	var h := G.sky.hour()
	if G.player.vehicle or h < 6.5 or h > 19.0 or G.folk.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and q.brain is Envoy):
		return
	for v in G.folk.around(me, 1, true):
		var d := G.flat(v.p).distance_to(G.flat(me))
		if d > NEAR or not v.get("ready", false) or not v.get("seen", false) or int(v.rep) < -20 or v.has("bitter") or G.folk.grudge.shuns(v) or G.sky.time - float(v.get("asked", -99.0)) < EVERY:
			continue
		var what := trouble(v)
		if what == "":
			continue
		_near += 5.0
		if _near < 40.0:
			return  # прошёл мимо - ещё не повод бежать следом
		_near = 0.0
		send(v, what)
		return
	_near = maxf(0.0, _near - 2.0)


## Какая у деревни беда: food, stuff или пусто.
static func trouble(v: Dictionary) -> String:
	if Larder.days(v) < 1.3:
		return "food"
	return "stuff" if G.folk._lost(v) >= 0 else ""


static func send(v: Dictionary, what: String) -> Person:
	v.asked = G.sky.time
	var b := Envoy.new()
	b.food = what == "food"
	b.need = 4.0 + 0.5 * int(v.pop) if b.food else 5.0
	var me := G.player.global_position
	for q in G.folk.people:
		if q.village == v and not q.kid and not q.guest and q.brain == null and q.state != "sleep":
			q._drop_steps()
			q.brain = b
			return q
	# Деревня ещё далеко: гонец появляется на дороге, за спиной или за деревьями.
	var way := ((v.p as Vector3) - me) * Vector3(1, 0, 1)
	for i in 18:
		var p := me + way.normalized().rotated(Vector3.UP, (i % 9 + 1) / 2 * 0.35 * (1 if i % 2 else -1)) * (46.0 if i < 9 else minf(way.length(), Rim.MAN + 2.0))
		p.y = G.world.top(p.x, p.z)
		if G.world.water_level(p.x, p.z) < -900.0 and Rim.unseen(p):
			# Гонец - из тех, кто живёт в деревне: ушедший в отряд за неё уже не просит.
			var who := Kin.pick(v, 4)
			return Brain.spawn(v, who[-1], "farmer", p, b) if not who.is_empty() else null
	return null


func label(q: Person) -> String:
	return Lang.t("%s из деревни %s") % [q.pname, q.village.name] + ("" if gone else "\n" + (Lang.t("У нас кончилась еда. Поделись, чем можешь") if food else Lang.t("У нас беда с домом, а строить не из чего. Дай материала")))


## Что из рюкзака пойдёт в дело: [[вещь, сколько, мерок], ...].
func offer(v: Dictionary) -> Array:
	var bag := G.player.bag
	var out := []
	var left := need
	var ids: Array = STUFF[v.style] if not food else []
	if food:
		for s in bag.slots:
			if not s.is_empty() and not s.id in ids and Larder.worth(s.id) > 0.066:
				ids.append(s.id)
		ids.sort_custom(func(a: String, b: String) -> bool: return Folk.price(a) < Folk.price(b))
	for id: String in ids:
		var one: float = Larder.worth(id) if food else float(WEIGHT[id])
		var n := mini(bag.count(id), ceili(left / one))
		if n > 0 and left > 0.05:
			out.append([id, n, one * n])
			left -= one * n
	return out


func options(a: Acts, q: Person) -> bool:
	if gone:
		return true
	var v := q.village
	var have := offer(v)
	if not have.is_empty():
		var names := ", ".join(have.map(func(e: Array) -> String: return "%s %d" % [Lang.low(Items.title(e[0])), e[1]]))
		a.list.append(Acts.act(Lang.t("Отдать: %s") % names, have[0][0], "put", 0.6, func() -> void: give(q, have)))
	else:
		a.label += Lang.t("\nВ рюкзаке нет ничего подходящего")
	a.list.append(Acts.act(Lang.t("Отказать"), "@hand", "", 0.0, func() -> void:
		refuse(v, not have.is_empty())
		G.say(Lang.t("%s: понятно. Так и передам своим") % q.pname, "bad")
		leave()))
	return true


## Отказ, когда было чем помочь, помнит и деревня, и свои люди: земляки просителя - особенно.
static func refuse(v: Dictionary, could: bool) -> void:
	v.rep = int(v.rep) - (6 if could else 1)
	if could:
		cheer(v, 0.12)


## Настроение всего отряда: больше нуля - хуже, меньше - лучше.
static func cheer(v: Dictionary, k: float) -> void:
	var n := 0
	for s: Squad in [G.folk.squad] + G.folk.fleet.crews():
		for m: Dictionary in s.mates:
			m.stale = clampf(float(m.get("stale", 0.0)) + k * (2.5 if m.village == v.id else 1.0), 0.0, 1.3)
			n += 1
	if n > 0:
		G.say(Lang.t("Отряду не по душе, что ты отказал людям в беде") if k > 0.0 else Lang.t("Отряд доволен: своих и чужих в беде не бросаем"), "bad" if k > 0.0 else "ok")


func give(q: Person, have: Array) -> void:
	var v := q.village
	var sum := 0.0
	var fair := 0.0
	for e: Array in have:
		if G.player.bag.take(e[0], e[1]):
			sum += float(e[2])
			fair += float(e[2]) * G.folk.outcry.honest(v, e[0], e[1]) / float(e[1])
			if not food:
				Gifts.send(v, e[0], e[1])
	if food:
		Larder.add(v, sum)
	if fair < sum * 0.2:
		G.say(Lang.t("%s: наше же нам и принёс? Давай сюда и ступай") % q.pname, "bad")
		leave()
		return
	var k := clampf(fair / need, 0.15, 1.0)
	G.folk.thanks(v, maxf(2.0, 14.0 * k), "food" if food else "stuff")
	G.folk.warm(v, 0.5 * k)
	G.say(Lang.t("%s: спасибо! В деревне %s тебя не забудут") % [q.pname, v.name] if k > 0.9 else Lang.t("%s: и на том спасибо, сколько есть") % q.pname, "ok")
	G.snd.ui("coin")
	cheer(v, -0.15 * k)
	leave()


## Еду принесли в деревню сами, мимо гонца: просьба выполнена. Бумага на то же самое из лавки гасится тоже.
static func eased(v: Dictionary, id: String, n: int, k: float) -> void:
	for q in G.folk.people:
		if not is_instance_valid(q) or q.village != v or not q.brain is Envoy or not (q.brain as Envoy).food or (q.brain as Envoy).gone:
			continue
		var b := q.brain as Envoy
		b.need -= k
		if b.need < 0.35:
			G.folk.thanks(v, 8.0, "food")
			G.folk.warm(v, 0.4)
			G.say(Lang.t("%s: спасибо! В деревне %s тебя не забудут") % [q.pname, v.name], "ok")
			cheer(v, -0.15)
			b.leave()
	var ask: Dictionary = v.get("quest", {})
	if str(ask.get("id", "")) != id:
		return
	ask.n = int(ask.n) - n
	if int(ask.n) <= 0:
		G.player.bag.gain({"id": "coin", "n": int(ask.pay)})
		G.folk.thanks(v, 6.0, "food")
		v.quest = {}
		G.snd.ui("coin")
		G.say(Lang.t("%s: как просили, так и принёс. Вот плата, монет: %d") % [v.name, int(ask.pay)], "ok")


func leave() -> void:
	gone = true
	_t = 0.0


func hurt(q: Person, who: Node3D) -> void:
	if who == G.player:
		q.village.rep = int(q.village.rep) - 25
		G.say(Lang.t("Жители это запомнят"), "bad")
		leave()


func drive(q: Person, dt: float) -> Array:
	_t += dt
	var me := G.player.global_position
	if gone:
		var home := Brain.to(q, q.village.p)
		if home.length() < 14.0 or Rim.unseen(q.global_position) or _t > 90.0:
			done = true
		bound = q.village.p
		return [home.normalized(), 2.0]
	var d := Brain.to(q, me)
	bound = me if d.length() > 8.0 else Vector3.INF
	if d.length() > (3.6 if _met else 2.6):  # поздоровались - навстречу подходящему игроку уже не шагает
		if _met and _t > 45.0 or _t > 150.0:
			# Игрок ушёл, не дослушав. Не догнал вовсе - не его вина.
			if not _met:
				leave()
				return [Vector3.ZERO, 0.0]
			refuse(q.village, not offer(q.village).is_empty())
			G.say(Lang.t("%s не дождался ответа и вернулся ни с чем") % q.pname, "bad")
			leave()
		q.state = "walk"
		return [d.normalized(), 3.6 if d.length() > 12.0 else 2.2]
	if not _met:
		_met = true
		_t = 0.0
		q._wave = 1.6
		G.snd.say(q, "hi")
		G.say(label(q).replace("\n", ": "), "ok")
	elif _t > 70.0:
		refuse(q.village, not offer(q.village).is_empty())
		leave()
	q.state = "idle"
	q._yaw = lerp_angle(q._yaw, atan2(-d.x, -d.z), minf(1.0, dt * 6.0))
	return [Vector3.ZERO, 0.0]
