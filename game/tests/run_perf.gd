extends RefCounted
## Сколько треугольников у каждой части мира.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	t.P.yaw += 2.2
	await t.sec(0.6)
	t.stats()
	for q: Array in [["трава", _grass()], ["ближние растения", _near(0)], ["средние растения", _near(1)], ["дальний лес", G.flora._far.values()], ["ближняя земля", _chunks()], ["дальняя земля", G.terrain._tiles.values()], ["вода", [G.water]], ["руки", [G.player.hands]], ["тени", []]]:
		var a := _count()
		var c := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		if q[0] == "тени":
			G.sky._sun.shadow_enabled = false
		for n: Variant in q[1]:
			if n != null:
				n.visible = false
		if q[0] == "руки":
			G.player.hands.process_mode = Node.PROCESS_MODE_DISABLED
		await t.sec(0.35)
		print("%-20s %7d треуг %4d вызовов" % [q[0], a - _count(), c - RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])


func _count() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)


func _grass() -> Array:
	return G.flora._grass.values()


func _near(lod: int) -> Array:
	var out := []
	for k: Vector2i in G.flora._near:
		if G.flora._near[k].lod == lod:
			out.append_array(G.flora._near[k].nodes)
	return out


func _chunks() -> Array:
	var out := []
	for k: Vector3i in G.terrain._chunks:
		if G.terrain._chunks[k].mi:
			out.append(G.terrain._chunks[k].mi)
	return out
