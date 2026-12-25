class_name Moot
extends RefCounted
## Сход у огня: деревня собирается в круг, старший говорит, зачем позвал, и люди поднимают руки. Голос каждого виден над головой, у
## огня - счёт. Кого сейчас не видно, те тоже голосуют: их мнение известно из того же расчёта, см. Elder.backs.

const CALL := 80.0  # дольше опоздавших не ждут
const HEAR := 26.0  # игрок должен быть рядом
const PACE := 0.55  # с между поднятыми руками

var v: Dictionary
var kind := ""  # elect - выбирают игрока, recall - решают, оставить ли его
var stage := "call"
var men: Array[Person] = []
var yes := 0
var no := 0
var _t := 0.0
var _away := 0.0
var _next := 0
var _done: Callable
var _board: Label3D = null


func start(village: Dictionary, what: String, done: Callable) -> void:
	v = village
	kind = what
	_done = done
	var c: Vector3 = v.fire
	for q in G.folk.people:
		if is_instance_valid(q) and is_same(q.village, v) and not q.kid and not q.guest and not q.dead and (q.brain == null or q.brain is Elder.Herald) and q.global_position.distance_to(c) < 110.0:
			men.append(q)
	men.sort_custom(func(a: Person, b: Person) -> bool: return a.index < b.index)
	var me := G.player.global_position - c
	var a0 := atan2(me.z, me.x)
	for i in men.size():
		# Круг разомкнут там, где стоит игрок.
		var a := a0 + 0.5 + (TAU - 1.0) * (i + 0.5) / men.size()
		var p := c + Vector3(cos(a), 0, sin(a)) * (3.3 + (0.9 * (i % 2) if men.size() > 9 else 0.0))
		p.y = G.world.top(p.x, p.z)
		var b := Voter.new()
		b.moot = self
		b.at = p
		men[i]._drop_steps()
		men[i]._get_up()
		men[i].brain = b
	G.say(Lang.t("%s: всех зовут на сход к огню") % v.name)


## Разошлись, ничего не решив.
func cancel() -> void:
	_part()
	G.folk.elder.moot = null


func _part() -> void:
	stage = "over"
	for q: Variant in men:
		if is_instance_valid(q) and (q as Person).brain is Voter:
			((q as Person).brain as Voter).leave()
	if is_instance_valid(_board):
		_board.queue_free()
	_board = null


func tick(dt: float) -> void:
	_t += dt
	men.assign(men.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead and (q as Person).brain is Voter))
	if not G.folk._live.has(v.id):
		cancel()
		return
	var far := G.flat(G.player.global_position).distance_to(G.flat(v.fire)) > HEAR
	_away = _away + dt if far else 0.0
	if _away > 45.0 and stage == "call" and kind == "elect":
		G.say(Lang.t("%s: сход разошёлся, тебя не дождались") % v.name, "bad")
		cancel()
		return
	match stage:
		"call":
			var ready := men.filter(func(q: Person) -> bool: return (q.brain as Voter).there).size()
			if ready == men.size() and not (far and kind == "elect") or _t > CALL:
				stage = "talk"
				_t = 0.0
				_speak()
		"talk":
			if _t > 5.0:
				stage = "vote"
				_t = 0.0
				_board = _made(38, Color(1.0, 0.86, 0.52))
				G.folk.add_child(_board)
				_board.global_position = (v.fire as Vector3) + Vector3(0, 2.7, 0)
		"vote":
			if _next < men.size():
				if _t > PACE:
					_t = 0.0
					var q := men[_next]
					_next += 1
					_count(q.index)
					(q.brain as Voter).show(q, G.folk.elder.backs(v, q.index))
					G.snd.at("nail", q.global_position, -16.0)
			elif _t > 1.6:
				_rest()
				stage = "end"
				_t = 0.0
			_board.text = tally()
		"end":
			_board.text = tally()
			if _t > 4.5:
				_part()
				_done.call(yes > no)


var _seen := {}


func _count(i: int) -> void:
	_seen[i] = true
	if G.folk.elder.backs(v, i):
		yes += 1
	else:
		no += 1


## Кто голосовал не на глазах: остальные взрослые деревни.
func _rest() -> void:
	for i in Kin.voters(v):
		if not _seen.has(i):
			_count(i)


func tally() -> String:
	return Lang.t("За %d, против %d") % [yes, no]


func _speak() -> void:
	var E := G.folk.elder
	var who := Elder.person(v, Elder.chief(v) if kind == "elect" else int(E.me.get("deputy", -1)))
	if who == null and not men.is_empty():
		who = men[0]
	var text := Lang.t("Соседи! Среди нас есть человек, что хочет вести деревню. Кто за него - поднимите руку")
	if kind == "theft":
		text = Lang.t("Соседи! Старший вынес общий запас и не вернул. Кто за то, чтобы он остался, - поднимите руку")
	if kind == "recall":
		text = Lang.t("Соседи! Дела наши плохи. Кто за то, чтобы старший остался, - поднимите руку")
	if who:
		G.snd.say(who, "talk")
		text = "%s: %s" % [who.pname, text]
	G.say(text)


static func _made(size: int, col: Color) -> Label3D:
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0011
	l.font = Kit.font()
	l.font_size = size
	l.outline_size = 12
	l.modulate = col
	l.outline_modulate = Color(0.24, 0.15, 0.08, 0.9)
	return l


## На сходе: занял место в кругу, слушает, поднял руку или нет.
class Voter extends Brain:
	var moot: Moot
	var at := Vector3.ZERO
	var there := false
	var vote := 0
	var _mark: Label3D = null

	func label(q: Person) -> String:
		return q.title() + ("" if vote == 0 else "\n" + (Lang.t("За тебя") if vote > 0 else Lang.t("Против тебя")))

	func options(_a: Acts, _q: Person) -> bool:
		return true

	func hurt(_q: Person, _who: Node3D) -> void:
		leave()

	func leave() -> void:
		done = true
		if is_instance_valid(_mark):
			_mark.queue_free()

	func show(q: Person, yes: bool) -> void:
		vote = 1 if yes else -1
		_mark = Moot._made(34, Color("9ecb6a") if yes else Color("e08a6a"))
		_mark.text = Lang.t("За") if yes else Lang.t("Против")
		_mark.position = Vector3(0, 2.15, 0)
		q.add_child(_mark)

	func drive(q: Person, dt: float) -> Array:
		var d := Brain.to(q, at)
		bound = at if d.length() > 14.0 else Vector3.INF
		if d.length() > (0.45 if not there else 1.2):
			there = false
			return [d.normalized(), 2.6 if d.length() > 9.0 else 1.5]
		there = true
		var f := (moot.v.fire as Vector3) - q.global_position
		q._yaw = lerp_angle(q._yaw, atan2(-f.x, -f.z), minf(1.0, dt * 5.0))
		if vote > 0 and moot.stage in ["vote", "end"]:
			q._wave = 0.6  # рука поднята, пока считают
		return [Vector3.ZERO, 0.0]
