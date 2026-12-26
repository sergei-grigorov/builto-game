extends RefCounted
## Сколько треугольников и вызовов даёт каждая часть картинки.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.quality = 2
	G.opt.grass = 3
	G.opt.ink = OS.has_environment("INK")
	Options.apply()
	await t.sec(9.0)
	for a in 3:
		G.player.yaw += TAU / 3.0
		await _m(t, "поворот %d" % a)


func _num() -> Array:
	return [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]


func _m(t: Node, what: String) -> void:
	await t.sec(0.4)
	var all := {}
	for n: GeometryInstance3D in t.get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		if not n.is_visible_in_tree():
			continue
		var m: Material = n.material_override
		var k := "?"
		for q: String in G._mats:
			if G._mats[q] == m:
				k = q
		if n.layers == Shade.LAYER:
			k = "тень " + k
		if not all.has(k):
			all[k] = []
		all[k].append(n)
	var was := _num()
	print("%s: %d тыс. треугольников, %d вызовов" % [what, was[0] / 1000, was[1]])
	for k: String in all:
		all[k] = all[k].filter(func(n: Variant) -> bool: return is_instance_valid(n))
		for n: Node3D in all[k]:
			n.visible = false
		await t.get_tree().process_frame
		await t.get_tree().process_frame
		await t.get_tree().process_frame
		var a := _num()
		await t.get_tree().process_frame
		var b := _num()
		for n: Variant in all[k]:
			if is_instance_valid(n):
				n.visible = true
		await t.get_tree().process_frame
		await t.get_tree().process_frame
		await t.get_tree().process_frame
		print("   %-18s %6.1f / %6.1f тыс.  %4d / %4d  узлов %d" % [k, (was[0] - a[0]) / 1000.0, (was[0] - b[0]) / 1000.0, was[1] - a[1], was[1] - b[1], all[k].size()])
