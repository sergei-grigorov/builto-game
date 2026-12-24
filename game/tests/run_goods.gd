extends RefCounted
## Предметы в мягком стиле: разложены на земле, в руке, руда. Арг: g - разложены, h - в руке.


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "gh"
	var P := G.player
	var o: Vector3 = P.global_position + P.look() * Vector3(1, 0, 1) * 0.5
	var f := (P.look() * Vector3(1, 0, 1)).normalized()
	var s := f.cross(Vector3.UP).normalized()
	if only.contains("g"):
		var ids: Array = ["axe_iron", "pick_iron", "shovel_iron", "hammer_iron", "saw_iron", "knife_iron", "bow", "musket", "torch", "lantern", "bucket_water", "basket", "cauldron", "bread", "fish_salmon", "meat", "apple", "cloth", "rope", "coin", "ore_copper", "ore_iron", "ore_gold", "coal", "sulfur", "crystal", "ingot_gold", "ingot_copper", "brick", "stone", "pumpkin", "carrot"]
		var n := 0
		for id: String in ids:
			if Items.get_def(id).is_empty():
				print("    нет ", id)
				continue
			var p := o + f * (1.2 + 0.42 * (n / 8)) + s * (-1.55 + 0.44 * (n % 8))
			p.y = G.world.top(p.x, p.z) + 0.25
			G.loose.spawn({"id": id, "n": 1}, Transform3D(Basis(Vector3.UP, 0.4 + n), p), Vector3.ZERO)
			n += 1
		await t.sec(3.0)
		await t.aim(o + f * 1.9)
		await t.sec(0.3)
		await t.shot("gd_ground")
		t.ok(n > 25, "разложено %d" % n)
	if only.contains("h"):
		var i := 0
		for id: String in ["axe_iron", "pick_copper", "lantern", "musket", "bucket_water", "apple"]:
			P.bag.slots[0] = {"id": id, "n": 1}
			P.bag.sel = 0
			P.bag.touch()
			await t.aim(o + f * 9.0 + Vector3(0, 1.0, 0))
			await t.sec(0.8)
			await t.shot("gd_hand%d" % i, 0.5)
			i += 1
