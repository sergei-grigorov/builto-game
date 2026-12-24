extends RefCounted
## Лут в мягком стиле: разложен на земле с высоты глаз и в руке. Арг: g - на земле, h - в руке, s - шалаш из веток.

const SETS: Array = [
	["stick", "firewood", "dirt", "sand", "gravel", "clay", "mud", "snow", "stone", "flint", "charcoal", "pyrite", "crystal", "ore_iron", "fiber", "rope", "thread", "feather", "bone", "hide", "wool", "cloth", "leather", "bark", "nails", "wire", "resin", "wax", "rag", "limestone", "basalt", "rot"],
	["berries", "mushroom", "carrot", "potato", "corn", "cabbage", "pumpkin", "melon", "banana", "coconut", "egg", "pie", "bread", "cheese", "egg_fried", "meat", "poultry", "fish_salmon", "soup", "stew", "porridge", "water_bowl", "jam", "salt", "flour", "grain", "tea", "herb"],
	["book", "map", "paper", "compass", "spyglass", "waterskin", "medicine", "bandage", "candle", "lamp", "hook", "bullet", "coin", "gear", "pipe", "ingot_gold", "ingot_iron", "hat", "hat_fur", "shirt", "coat_leather", "coat_fur", "boots", "saddle", "pan", "pot", "bucket_water", "seed_wheat", "shell", "beads"],
	["axe_iron", "pick_iron", "shovel_iron", "knife_iron", "hammer_iron", "bow", "arrow", "musket", "paddle", "bellows", "sandbag", "bough", "bough_fir", "plank", "brick", "thatch", "torch", "lantern", "log", "crate", "bale", "pulley", "brush", "trestle"],
]


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "gh"
	var P := G.player
	var f := (P.look() * Vector3(1, 0, 1)).normalized()
	var s := f.cross(Vector3.UP).normalized()
	var o: Vector3 = P.global_position
	if only.contains("g"):
		for k in SETS.size():
			var n := 0
			for id: String in SETS[k]:
				if Items.get_def(id).is_empty():
					print("    нет ", id)
					continue
				var step := 0.42 if k < 3 else 0.62
				var per := 7
				var p := o + f * (1.0 + step * 0.95 * (n / per)) + s * step * (n % per - 3)
				p.y = G.world.top(p.x, p.z) + (0.22 if k < 3 else 0.75)
				G.loose.spawn({"id": id, "n": 1}, Transform3D(Basis(Vector3.UP, 0.4 + n * 0.7), p), Vector3.ZERO)
				n += 1
			await t.sec(3.0)
			await t.aim(o + f * (1.75 if k < 3 else 2.1) + Vector3(0, 0.0, 0))
			await t.sec(0.3)
			await t.shot("lo_g%d" % k)
			for c: Node in G.loose.get_children():
				c.queue_free()
			await t.sec(0.3)
		t.ok(true, "разложено")
	if only.contains("h"):
		var i := 0
		for id: String in ["stone", "ore_copper", "apple", "bough", "sand", "bark"]:
			P.bag.slots[0] = {"id": id, "n": 1}
			P.bag.sel = 0
			P.bag.touch()
			await t.aim(o + f * 9.0 + Vector3(0, 1.0, 0))
			await t.sec(0.8)
			await t.shot("lo_h%d" % i, 0.5)
			i += 1
