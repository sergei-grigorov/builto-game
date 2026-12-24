extends RefCounted
## Из чего складывается шаг физики: скрипты узлов, потом движок.

class Mark:
	extends Node
	var a := 0
	var s := 0.0
	var e := 0.0
	var n := 0
	var open := false

	func _init() -> void:
		process_physics_priority = 1000
		process_priority = -1000

	func _ready() -> void:
		get_tree().physics_frame.connect(func() -> void: a = Time.get_ticks_usec())

	func _physics_process(_d: float) -> void:
		var t := Time.get_ticks_usec()
		s += t - a
		a = t
		n += 1
		open = true

	func _process(_d: float) -> void:
		if open:
			open = false
			e += Time.get_ticks_usec() - a


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	await t.sec(4.0)
	var m := Mark.new()
	t.add_child(m)
	await _m(t, m, "лес")
	var v: Dictionary = G.folk.around(G.player.global_position, 3)[0]
	await t.put(t.ground(v.p.x - 60, v.p.z) + Vector3(0, 1, 0))
	await t.sec(10.0)
	await t.put(t.ground(v.p.x - 6, v.p.z + 5) + Vector3(0, 1, 0))
	await t.sec(8.0)
	print("людей ", G.folk.people.size(), " зверей ", G.fauna.list.size())
	await _m(t, m, "деревня")
	for n: Node in [G.fauna, G.folk, G.player, G.build, G.flora, G.terrain, G.loose, G.fires, G.water, G.snd, G.hud, G.sky]:
		n.process_mode = Node.PROCESS_MODE_DISABLED
		await _m(t, m, "без " + n.get_script().resource_path.get_file())
	var bodies := 0
	for n: Node in t.get_tree().root.find_children("*", "CollisionObject3D", true, false):
		bodies += 1
	print("тел ", bodies)


func _m(t: Node, m: Mark, what: String) -> void:
	await t.sec(0.3)
	m.s = 0.0
	m.e = 0.0
	m.n = 0
	await t.sec(1.5)
	print("%-22s шаг: скрипты %.2f мс, движок %.2f мс, шагов %d" % [what, m.s / m.n / 1000.0, m.e / m.n / 1000.0, m.n])
