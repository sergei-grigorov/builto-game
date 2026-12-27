class_name Giver
extends Brain
## Несёт игроку обещанное и отдаёт из рук в руки. Вещи до этой минуты числятся за тем, кто дарит: не дошёл или игрок уехал - остаются
## у него, и придут снова.

const FAR := 55.0  # дальше за игроком не бегают

var what := ""  # что видно в руках
var hand := Callable()  # отдал
var word := ""
var _t := 0.0
var _give := 0.0


func _init() -> void:
	polite = false  # подойти надо вплотную


## Послать жителя деревни v. true - пошёл или уже идёт.
static func send(v: Dictionary, look: String, note: String, fn: Callable) -> bool:
	if G.folk.people.any(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).brain is Giver and is_same((q as Person).village, v)):
		return true
	var free := Freight.idlers(v)
	if free.is_empty():
		return false
	var me := G.player.global_position
	var boss := Elder.chief(v)
	free.sort_custom(func(a: Person, b: Person) -> bool: return (a.index == boss) if (a.index == boss) != (b.index == boss) else a.global_position.distance_squared_to(me) < b.global_position.distance_squared_to(me))
	var q: Person = free[0]
	var b := Giver.new()
	b.what = look
	b.word = note
	b.hand = fn
	q._drop_steps()
	q._get_up()
	q.state = "idle"
	q.brain = b
	return true


func label(q: Person) -> String:
	return "%s, %s" % [q.pname, word]


func hurt(q: Person, _who: Node3D) -> void:
	_quit(q)


func _quit(q: Person) -> void:
	q._carry("")
	done = true


func drive(q: Person, dt: float) -> Array:
	task = ""
	_t += dt
	var me := G.player.global_position
	var v := Brain.to(q, me)
	bound = me if v.length() > 10.0 else Vector3.INF
	if _t > 150.0 or v.length() > FAR or G.player.dead:
		_quit(q)
		return [Vector3.ZERO, 0.0]
	if v.length() > 1.7 or absf(v.y) > 2.0:
		if not q._load.visible and what != "":
			q._carry(what)
		q.state = "walk"
		return [v.normalized(), 2.6 if v.length() > 9.0 else 1.6]
	q._yaw = lerp_angle(q._yaw, atan2(-v.x, -v.z), 1.0 - exp(-dt * 8.0))
	_give += dt
	q.state = "idle"
	if _give > 0.7:
		_quit(q)
		G.snd.at("pick", q.global_position, -4.0)
		hand.call()
	return [Vector3.ZERO, 0.0]
