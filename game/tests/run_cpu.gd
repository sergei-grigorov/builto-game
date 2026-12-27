extends RefCounted
## Сколько процессорного времени съедает кадр: лес, деревня, ночь.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	await _m(t, "лес")
	var v: Dictionary = G.folk.around(G.player.global_position, 3)[0]
	await t.put(t.ground(v.p.x - 60, v.p.z) + Vector3(0, 1, 0))
	await t.sec(9.0)
	await t.put(t.ground(v.p.x - 6, v.p.z + 5) + Vector3(0, 1, 0))
	await t.sec(6.0)
	await _m(t, "деревня, людей %d, зверей %d, деталей %d" % [G.folk.people.size(), G.fauna.list.size(), G.build.parts.size()])
	G.player.stick = Vector2(0, -1)
	G.player.want_run = true
	await _m(t, "бег")
	G.player.stick = Vector2.ZERO
	for q: Array in [["Folk", G.folk], ["Fauna", G.fauna], ["Build", G.build], ["Hud", G.hud], ["Sky", G.sky], ["Flora", G.flora], ["Snd", G.snd], ["Fires", G.fires], ["Player", G.player]]:
		q[1].process_mode = Node.PROCESS_MODE_DISABLED
		await _m(t, "без " + q[0])


func _m(t: Node, n: String) -> void:
	await t.sec(0.6)
	var a := 0.0
	var b := 0.0
	var k := 0
	var worst := 0.0
	await t.get_tree().process_frame
	var was := BuiltoStructure.cpu_time()
	for i in 90:
		await t.get_tree().process_frame
		# Показатель движка - худший кадр прошлой секунды: один долгий кадр прогона висел бы в нём ещё полсотни кадров.
		var now := BuiltoStructure.cpu_time()
		var x := (now - was) / 1e6
		was = now
		a += x
		worst = maxf(worst, x)
		b += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		k += 1
	print("%-46s процесс %.2f мс (худший %.1f), физика %.2f мс" % [n, a / k * 1000.0, worst * 1000.0, b / k * 1000.0])
