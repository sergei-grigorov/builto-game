extends RefCounted
## Все предметы на одном листе: видно, у кого голая заливка, металл вместо дерева или чужой стиль.
const W := 13
const H := 6


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	G.hud.visible = false
	var P := G.player
	P.hands.visible = false
	P.set_physics_process(false)
	P.global_position += Vector3(0, 60, 0)
	P.yaw = 0.0
	P.pitch = 0.0
	await t.sec(0.6)
	var ids: Array = []
	for id: String in Items.all:
		if not id in ["lashed", "lograft"]:
			ids.append(id)
	var page := 0
	while page * W * H < ids.size():
		var root := Node3D.new()
		G.game.add_child(root)
		root.global_transform = P.camera.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0, -7.0))
		for i in W * H:
			var k := page * W * H + i
			if k >= ids.size():
				break
			var n := Node3D.new()
			root.add_child(n)
			n.position = Vector3((i % W - (W - 1) * 0.5) * 1.62, ((H - 1) * 0.5 - i / W) * 1.62, 0)
			var m: MeshInstance3D = G.item_model({"id": ids[k], "n": 1}, n)
			if m == null or m.mesh == null:
				print("нет модели ", ids[k])
				continue
			var a := m.mesh.get_aabb()
			var s := 1.15 / maxf(0.01, (a.size * m.scale).length())
			m.position = -(a.position + a.size * 0.5) * m.scale
			n.scale = Vector3.ONE * s
			n.rotation = Vector3(0.55, 0.6, 0)
			var l := Label3D.new()
			l.text = ids[k]
			l.font_size = 30
			l.pixel_size = 0.0045
			l.position = Vector3(n.position.x, n.position.y - 0.72, 0.4)
			root.add_child(l)
		await t.sec(0.4)
		await t.shot("gal%d" % page)
		root.queue_free()
		page += 1
	print("листов ", page, " вещей ", ids.size())
