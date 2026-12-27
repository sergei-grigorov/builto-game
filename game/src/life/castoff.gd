class_name Castoff
extends Node
## Человека высаживают в шлюпку посреди воды: её травят на талях у борта, он спускается в неё по борту, и только тогда её отпускают.

const DOWN := 4.0  # сколько травят тали, с

var ship: Vehicle
var boat: Vehicle
var at := Transform3D.IDENTITY  # место шлюпки на воде в осях судна
var high := 1.5
var after := Callable()
var _t := 0.0
var _going := false


static func start(s: Vehicle, xf: Transform3D, after_: Callable) -> void:
	var c := Castoff.new()
	c.ship = s
	c.high = clampf(s._len * 0.14, 0.4, 4.5)
	c.after = after_
	c.at = s.global_transform.affine_inverse() * xf
	c.boat = Shipwright.spawn("dinghy", xf.translated(Vector3(0, c.high, 0)), 3)
	G.folk.add_child(c)
	G.snd.any("creak", 3, xf.origin, -4.0)


func _physics_process(dt: float) -> void:
	if not is_instance_valid(boat):
		queue_free()
		return
	if _going:
		return
	_t += dt
	boat.freeze = true
	var k := 1.0 - smoothstep(0.0, DOWN, _t)
	if is_instance_valid(ship) and not ship.lost:
		var p := (ship.global_transform * at).origin
		var l := G.water.level(p)
		p.y = (l if l > -900.0 else p.y) + 0.15 + k * high
		boat.global_transform = Transform3D(Basis(Vector3.UP, ship.global_rotation.y), p)
	if _t < DOWN:
		return
	_going = true
	boat.freeze = false
	boat.moored = true
	G.snd.any("splash", 3, boat.global_position, -4.0)
	var me := G.player
	if not is_instance_valid(ship) or me.deck != ship or me.dead or me.vehicle:
		_done()  # сам прыгнул за борт: шлюпка его ждёт рядом
		return
	var seat := Climb.berth(boat)
	Boarding.me(seat if seat != Vector3.INF else boat.global_position + Vector3(0, 0.8, 0), boat, ship, func() -> void:
		if is_instance_valid(boat):
			G.player.deck = null
			G.player.come_aboard(boat)
		_done())


func _done() -> void:
	if is_instance_valid(boat):
		boat.moored = false
	if after.is_valid():
		after.call()
	queue_free()
