extends RefCounted
## Берег реки глазами: пологий песок, кромка воды без сплошной белой полосы; дома с контурами издали.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	G.hud.visible = false
	var P := G.player
	var at := Vector3.INF
	for i in 4000:
		var p := P.global_position + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * sqrt(i) * 9.0
		var h := G.world.height(p.x, p.z)
		if h > 0.05 and h < 0.25 and G.world.water_level(p.x, p.z) < -900.0 and (absf(G.world.height(p.x + 12, p.z) - G.world.height(p.x - 12, p.z)) > 2.0 or absf(G.world.height(p.x, p.z + 12) - G.world.height(p.x, p.z - 12)) > 2.0):
			at = Vector3(p.x, h, p.z)
			break
	print("    берег ", at)
	var g := Vector3(G.world.height(at.x + 3, at.z) - G.world.height(at.x - 3, at.z), 0, G.world.height(at.x, at.z + 3) - G.world.height(at.x, at.z - 3)).normalized()
	P.set_physics_process(false)
	P.global_position = at + g * 5.0 + Vector3(0, 2, 0)
	await t.sec(8.0)
	var s := g.cross(Vector3.UP)
	await Y._look(t, at, g * 1.5 + s * 2.5 + Vector3(0, 1.6, 0), "k_edge")
	P.set_physics_process(false)
	await Y._look(t, at + s * 14.0, g * 6.0 - s * 14.0 + Vector3(0, 3.0, 0), "k_along")
	P.set_physics_process(false)
	await Y._look(t, at - g * 3.0, g * 24.0 + Vector3(0, 11.0, 0), "k_over")
	var steep := 0.0
	for i in 8:
		var p := at + g * i
		steep = maxf(steep, absf(G.world.height(p.x + g.x * 0.5, p.z + g.z * 0.5) - G.world.height(p.x - g.x * 0.5, p.z - g.z * 0.5)))
	t.ok(steep < 0.5, "берег пологий: круче всего %.2f м на метр" % steep)
	G.opt.ink = true
	G.ink(true)
	var v: Dictionary = G.folk.around(P.global_position, 1)[0]
	P.set_physics_process(false)
	P.global_position = v.fire + Vector3(0, 3, 12)
	await t.sec(8.0)
	await Y._look(t, G.vec(v.plots[v.done.find("house")]) + Vector3(0, 1.6, 0), Vector3(-19, 1.0, 5), "k_ink")
	G.opt.ink = false
	G.ink(false)
