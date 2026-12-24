extends RefCounted
## Лом: всё, что делается из кучи, разбивают обратно на части - поставленное и лежащее.


func run(t: Node, seed_v: int) -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.time = 3.36
	var P := G.player
	for st: Dictionary in [{"id": "trestle", "k": 5}, {"id": "well"}, {"id": "helm"}, {"id": "davit"}, {"id": "pallet"}, {"id": "slipway"}, {"id": "mast", "l": 8.0}, {"id": "hearth"}, {"id": "oven_big"}, {"id": "mech_winch"}, {"id": "nest"}, {"id": "crate"}, {"id": "chest"}, {"id": "table"}]:
		var w := Scrap.of(st)
		print("    ", st.id, " ", w)
		t.ok(not w.is_empty() and w.keys().all(func(k: String) -> bool: return Items.has(k)), "%s: есть лом" % st.id)
	t.ok(Scrap.of({"id": "axe_stone"}).is_empty() and Scrap.of({"id": "plank"}).is_empty() and Scrap.of({"id": "log"}).is_empty(), "топор, доску и бревно не ломают")
	t.ok(Scrap.of({"id": "stove"}).has("brick") and Scrap.of({"id": "stove", "of": "stone"}).has("stone"), "кирпичная печь - кирпичи, каменная - камни")
	t.ok(Scrap.of({"id": "galley_iron"}).has("ingot_iron"), "железный камбуз - железо")
	var o: Vector3 = await Y._flat(t)
	await t.put(o + Vector3(0, 0.3, 1.8))
	await t.sec(1.0)
	for i in Bag.SIZE:
		P.bag.slots[i] = {}
	P.bag.slots[0] = {"id": "trestle", "n": 1, "k": 4}
	P.bag.sel = 0
	P.bag.touch()
	await t.aim(o)
	await t.do("Поставить")
	await t.sec(0.5)
	for tool: String in ["axe_stone", "hammer_stone", "pick_stone"]:
		P.bag.slots[0] = {"id": tool, "n": 1}
		P.bag.touch()
		var tr: Array = G.build.parts.values().filter(func(p: Build.Piece) -> bool: return p.item == "trestle")
		if not tr.is_empty():
			await t.aim(Camp.fork(tr[0]))
		print("    ", t.names())
		t.ok(t.has_act("Разбить на части") >= 0, "%s: можно разбить" % tool)
	for i in 8:
		if G.build.parts.values().any(func(p: Build.Piece) -> bool: return p.item == "trestle"):
			await t.do("Разбить на части")
			await t.sec(0.2)
	await t.sec(1.0)
	var sticks := 0
	for c: Node in G.loose.get_children():
		if c is LooseItem and (c as LooseItem).st.id == "stick" and (c as LooseItem).global_position.distance_to(o) < 4.0:
			sticks += int((c as LooseItem).st.n)
	t.ok(not G.build.parts.values().any(func(p: Build.Piece) -> bool: return p.item == "trestle") and sticks >= 3, "козелки разбиты, палок %d" % sticks)
	# Каменная печь под киркой.
	var f := G.fires.make(o + Vector3(1.6, 0, 0), "stove", 0.0)
	f.made = "stone"
	P.bag.slots[0] = {"id": "pick_copper", "n": 1}
	P.bag.touch()
	await t.aim(f.global_position + Vector3(0, 0.5, 0))
	print("    ", t.names())
	for i in 12:
		if is_instance_valid(f) and not f.is_queued_for_deletion():
			await t.do("Разбить на части")
			await t.sec(0.2)
	await t.sec(1.0)
	var rocks := 0
	for c: Node in G.loose.get_children():
		if c is LooseItem and (c as LooseItem).st.id == "stone" and (c as LooseItem).global_position.distance_to(o) < 5.0:
			rocks += int((c as LooseItem).st.n)
	t.ok(rocks >= 10, "печь разбита киркой, камней %d" % rocks)
