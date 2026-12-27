class_name Shipmates
extends Farewell.Rite
## Погиб человек на чужом судне, и игрок это видит. Двое его товарищей зашивают тело в парусину, подносят к борту, снимают шапки и опускают
## за борт, а потом возвращаются на свои места. Вопросов и записи здесь нет: судно не наше.

const NEAR := 130.0  # дальше этого обряд не показывают

var _edge := Vector3.ZERO
var _side := 1.0
var _at0 := Transform3D()
var _fallen := 0.0
var _speed := 0.0
var _splash := false


## Чьё это судно, знает только тот, кто на нём служит.
static func serves(q: Person) -> bool:
	var v: Variant = q.brain.ship if q.brain is Harbor.Hand or q.brain is Skipper.Deckhand else null
	return is_instance_valid(v) and (v as Vehicle)._len > 6.5 and Leaver._deck(q) == v


func settled() -> bool:
	return stage in ["tip", "stow", "left"]


func hail(a: Acts) -> void:
	a.label = who


func _mates() -> Array:
	return G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and not (q as Person).dead and (q.brain is Harbor.Hand and not q.brain is Wake or q.brain is Skipper.Deckhand) and q.brain.ship == _deck)


## Не бой: никто не бежит и с игроком не дерутся.
func _calm() -> bool:
	var close := G.player.global_position.distance_to(global_position) < 45.0
	return not Folk.storm() and not (close and own.get("nation", "") == "corsair") and not _mates().any(func(q: Person) -> bool: return not q.alarm.is_empty() or close and q.brain is Harbor.Hand and (q.brain as Harbor.Hand).trip.get("foe", false))


func wait(dt: float, _busy: Dictionary, _spare: bool) -> void:
	_rest += dt
	var far := global_position.distance_to(G.player.global_position)
	if not is_instance_valid(_deck) or _deck.lost or _deck.sunk or far > NEAR and Rim.hidden(global_position):
		queue_free()
		return
	if _rest < Farewell.REST or not _calm():
		return
	var men := _mates()
	if men.size() < 2:
		if _rest > 40.0 and Rim.hidden(global_position):
			queue_free()
		return
	var here := global_position
	men.sort_custom(func(a: Person, b: Person) -> bool: return a.global_position.distance_squared_to(here) + (400.0 if a.brain.helm else 0.0) < b.global_position.distance_squared_to(here) + (400.0 if b.brain.helm else 0.0))
	for i in 2:
		var q: Person = men[i]
		var w := Wake.new()
		w.was = q.brain
		w.rite = self
		w.first = i == 0
		w.ship = _deck
		w.at = q.brain.at
		w.trip = q.brain.trip if q.brain is Harbor.Hand else {"leg": "", "stuck": 0.0}
		q.brain = w
		hands["front" if i == 0 else "rear"] = q
	_place()
	_go("wrap")


func _place() -> void:
	var o := transform.origin
	_side = 1.0 if o.x >= 0.0 else -1.0
	var z := clampf(o.z, -_deck._len * 0.3, _deck._len * 0.3)
	var p := Mate.on_deck(_deck, Vector3(_side * _deck._wide * 0.25, 0, z))
	if p == Vector3.ZERO or absf(p.y - o.y) > 1.2:
		p = Vector3(_side * _deck._wide * 0.25, o.y, z)
	var x := _deck._wide * 0.42
	var l := Berth.level_at(_deck, p.y + 0.1)
	if not l.is_empty():
		var w := Berth.breadth(l, z - 0.5, z + 0.5)
		var got := absf(float(w[1]) if _side > 0.0 else float(w[0]))
		if got > 0.4 and got < _deck._wide:
			x = got
	_edge = Vector3(_side * x, p.y, z)


func _man(part: String) -> Person:
	var q: Variant = hands.get(part)
	return q if is_instance_valid(q) and not (q as Person).dead and (q as Person).brain is Wake else null


func _free_hands() -> void:
	for part: String in hands:
		var q := _man(part)
		if q:
			Farewell.doff(q, false)
			(q.brain as Wake).rite = null  # дальше сам идёт на своё место
	hands.clear()


func halt(why := "") -> void:
	broke = "%s: %s" % [stage, why]
	if stage == "lie" or settled():
		return
	_free_hands()
	transform.origin.y = minf(transform.origin.y, _edge.y + 0.05)
	_rest = 0.0
	stage = "lie"


func _physics_process(dt: float) -> void:
	if _drop < 1.0:
		_fall(dt)
		return
	if stage == "lie":
		return
	if not is_instance_valid(_deck) or _deck.lost:
		queue_free()
		return
	_t += dt
	var f := _man("front")
	var r := _man("rear")
	if not settled() and (f == null or r == null or not _calm()):
		halt("помешали")
		return
	match stage:
		"wrap":
			if (f.brain as Wake).there and (r.brain as Wake).there or _t > 30.0:
				_go("sew")
		"sew":
			if _t > 1.5:
				_drape_over()
				_cloth.scale.y = clampf((_t - 1.5) / 7.0, 0.05, 1.0)
				_covered()
			if _t > 10.0:
				_go("grip")
		"grip":
			if (f.brain as Wake).there and (r.brain as Wake).there or _t > 15.0:
				_at0 = transform
				_go("rail")
		"rail":
			var a := (f.brain as Wake).at
			var b := (r.brain as Wake).at
			var z := (b - a) * Vector3(1, 0, 1)
			if z.length() > 0.5:
				z = z.normalized()
				var to := Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), (a + b) * 0.5 + Vector3(0, 0.85, 0))
				transform = transform.interpolate_with(to, clampf(_t * 0.05, 0.02, 0.14))
			f.poles = 1
			r.poles = -1
			if _t > 2.5 and (f.brain as Wake).there and (r.brain as Wake).there or _t > 25.0:
				_at0 = transform
				_go("word")
		"word":
			var over := Transform3D(_at0.basis, Vector3(_edge.x, _edge.y + 1.15, _at0.origin.z))
			transform = _at0.interpolate_with(over, smoothstep(0.0, 1.5, _t))
			if _t > 1.8 and _t - dt <= 1.8:
				Farewell.doff(f, true)
				Farewell.doff(r, true)
			if _t > 6.0:
				_at0 = transform
				_go("tip")
		"tip":
			_over_side(dt)
		"stow":
			if _t > 2.5:
				_free_hands()
				queue_free()


## Подают за борт, и он уходит в воду.
func _over_side(dt: float) -> void:
	var out := smoothstep(0.0, 1.2, _t) * 0.9
	if _t > 1.0:
		_speed += dt * 7.0
		_fallen += _speed * dt
	transform.origin = _at0.origin + Vector3(_side * out, -_fallen, 0)
	var p := global_position
	var l := G.water.level(p)
	if not _splash and (l > -900.0 and p.y < l + 0.1 or _t > 6.0):
		_splash = true
		Fx.splash(Vector3(p.x, maxf(l, p.y - 1.0), p.z), 1.1)
		G.snd.at("splash1", p, -4.0)
	if _splash and (p.y < l - 1.8 or _t > 8.0):
		_body.visible = false
		if _cloth:
			_cloth.visible = false
		_go("stow")


## Где стоит этот человек сейчас: место в осях судна, куда смотрит и что делает.
func post(first: bool) -> Array:
	var k := -1.0 if first else 1.0
	match stage:
		"wrap", "sew":
			var at := transform * Vector3(0.62 * k, 0, 0.45 * k)
			return [_snap(at), transform.origin, "sew"]
		"grip":
			return [_snap(transform * Vector3(0, 0, 1.15 * k)), transform.origin, "lift"]
		"rail", "word", "tip":
			return [_edge + Vector3(-_side * 0.6, 0, 1.05 * k), _edge + Vector3(_side * 3.0, 0, 1.05 * k), "lift" if stage == "tip" and _t < 1.4 else ""]
	return []


func _snap(at: Vector3) -> Vector3:
	at.x = clampf(at.x, -absf(_edge.x) + 0.35, absf(_edge.x) - 0.35)
	at.y = _edge.y if absf(_edge.y - at.y) < 0.5 else at.y
	return at


## Моряк на это время: потом идёт туда, где стоял, и живёт как прежде.
class Wake extends Harbor.Hand:
	var rite: Shipmates = null
	var was: Brain
	var first := false
	var there := false

	func label(q: Person) -> String:
		return "%s, %s" % [q.pname, Lang.t("провожает покойного")]

	func options(_a: Acts, _q: Person) -> bool:
		return true

	func hurt(q: Person, who: Node3D) -> void:
		q.poles = 0
		if is_instance_valid(rite):
			rite.halt("ударили")
		was.at = at
		q.brain = was
		was.hurt(q, who)

	func drive(q: Person, dt: float) -> Array:
		if not is_instance_valid(ship) or ship.lost:
			done = true
			return [Vector3.ZERO, 0.0]
		q.collision_layer = G.LAYER_BODY if q.global_position.distance_to(G.player.global_position) < 14.0 else 0
		var to: Array = rite.post(first) if is_instance_valid(rite) and not rite.is_queued_for_deletion() else []
		if to.is_empty():
			q.poles = 0
			if go(q, {"at": was.at, "yaw": 0.0}, dt):
				q.brain = was
			return [Vector3.ZERO, 0.0]
		var d: Vector3 = (to[1] as Vector3) - (to[0] as Vector3)
		there = go(q, {"at": to[0], "yaw": atan2(-d.x, -d.z)}, dt, 1.1 if rite.stage == "rail" else 1.6)
		if there:
			task = to[2]
			q.state = "work" if task != "" else "idle"
		return [Vector3.ZERO, 0.0]
