extends RefCounted
## Смотр: все звери и люди рядом, в покое и на ходу. Глазами видно, цел ли каждый.

var t: Node


func run(tt: Node, seed_v: int) -> void:
	t = tt
	await t.begin(seed_v)
	G.sky.time = 3.42
	G.sky.set_weather("clear", 9.0)
	G.hud.visible = false
	for c in G.fauna.list:
		c.queue_free()
	G.fauna.list.clear()
	G.fauna.set_process(false)
	# Ровная поляна без кустов перед глазами.
	for k: Vector2i in G.flora._near:
		for it: Dictionary in G.flora._near[k].items:
			if it.p.distance_to(t.P.global_position) < 11.0:
				G.flora.gone[it.id] = 0
	G.flora.refresh_season()
	await t.sec(1.0)
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else ""
	var kinds := Species.ALL.keys()
	for from in range(0, kinds.size(), 3):
		if only == "" or only == "z":
			await _row(kinds.slice(from, from + 3), "zoo%d" % (from / 3))
	if only == "" or only == "p":
		await _people()


func _row(kinds: Array, n: String) -> void:
	var f := Vector3(-sin(t.P.yaw), 0, -cos(t.P.yaw))
	var r := Vector3(cos(t.P.yaw), 0, -sin(t.P.yaw))
	var made: Array = []
	for i in kinds.size():
		var c := G.fauna.add(kinds[i], t.P.global_position)
		c.set_physics_process(false)
		var big: float = clampf(c.height() * 2.0, 0.5, 2.6)
		var p: Vector3 = t.P.global_position + f * (2.4 + big * 0.9) + r * (i - 1.0) * (1.2 + big * 0.45)
		p.y = G.world.top(p.x, p.z)
		c.global_position = p
		c.rotation.y = t.P.yaw + PI * 0.72
		c.reset_physics_interpolation()
		made.append(c)
	t.ok(made.size() == kinds.size(), "звери на месте: " + ", ".join(kinds))
	t.P.pitch = -0.12
	for c: Creature in made:
		for i in 30:
			c._animate(0.05, 0.0)
	await t.sec(0.3)
	await t.shot(n)
	for c: Creature in made:
		c.state = "walk"
		for i in 23:
			c._animate(0.05, c.d.w)
	await t.sec(0.2)
	await t.shot(n + "_walk")
	for c: Creature in made:
		c.state = "flee"
		for i in 23:
			c._animate(0.05, c.d.r)
	await t.sec(0.2)
	await t.shot(n + "_run")
	for c: Creature in made:
		G.fauna.list.erase(c)
		c.queue_free()
	await t.sec(0.1)


func _people() -> void:
	var f := Vector3(-sin(t.P.yaw), 0, -cos(t.P.yaw))
	var r := Vector3(cos(t.P.yaw), 0, -sin(t.P.yaw))
	var v := {"id": 5, "style": "wood", "rep": 0, "fire": Vector3.ZERO, "pop": 3}
	var made: Array[Person] = []
	var states := ["idle", "walk", "run", "work", "sit", "wave"]
	for i in 6:
		var q := Person.new()
		q.role = ["trader", "farmer", "hunter", "builder", "smith", "weaver"][i]
		v.style = ["wood", "stone", "adobe", "stilt", "tent", "wood"][i]
		q.setup(v, i * 3 + 1)
		G.game.add_child(q)
		q.set_physics_process(false)
		var p: Vector3 = t.P.global_position + f * 2.7 + r * (i - 2.5) * 0.9
		p.y = G.world.top(p.x, p.z)
		q.global_position = p
		q.rotation.y = t.P.yaw + PI * (0.95 if i % 2 else 0.75)
		q.reset_physics_interpolation()
		made.append(q)
	t.ok(made.size() == 6, "люди на месте")
	for k in 3:
		for i in 6:
			made[i].state = {"walk": "walk", "run": "walk", "work": "work", "sit": "sit"}.get(states[i], "idle")
			made[i]._wave = 1.0 if states[i] == "wave" else 0.0
			for s in 14:
				made[i]._animate(0.05, {"walk": 1.45, "run": 5.0}.get(states[i], 0.0), 3.4)
		await t.sec(0.2)
		await t.shot("folk%d" % k)
	for q in made:
		q.queue_free()
