extends RefCounted
## Звуки: у каждого имени есть запись, шаги по поверхностям, голоса жителей, предел голосов и цена фона.

const ASK := ["step_grass", "step_leaves", "step_dirt", "step_gravel", "step_stone", "step_wood", "step_sand", "step_snow", "step_mud", "step_water", "chop", "pick", "dig", "pour", "saw", "nail", "anvil", "crack", "treefall", "collapse", "rumble", "place_wood", "place_stone", "thud", "creak", "door_open", "door_close", "chest", "rummage", "ignite", "hiss", "spark", "rub", "steam", "splash", "swim", "bubble", "drip", "eat", "drink", "coin", "bag", "take", "equip", "page", "swing", "bow", "shot", "boom", "glass", "glass_break", "pot", "metal", "knife", "rope", "sail", "clink", "cheer", "thunder", "whistle", "hurt_m", "hurt_f", "laugh_m", "laugh_f", "laugh_k", "sigh_m", "sigh_f", "cough_m", "cough_f", "snore", "bee", "rooster", "crow", "owl", "frog", "gull", "bird", "dove", "cuckoo", "woodpecker", "duck", "wings", "ui", "ui_ok", "ui_no", "learn"]
const LOOPS := ["fire", "river", "sea", "rain", "forest", "jungle", "frogs", "crickets", "wind", "leaves", "storm", "cave", "under", "harbour", "tavern", "market"]


func run(t: Node, seed_v: int) -> void:
	await t.begin(seed_v)
	var s := G.snd
	var none: Array[String] = []
	for n: String in ASK + LOOPS.map(func(q: String) -> String: return "loop_" + q):
		if s.stream(n) == null:
			none.append(n)
	for k: String in Species.ALL:
		var d: Dictionary = Species.ALL[k]
		for w: String in ["s", "cry"]:
			if d.has(w) and s.stream(d[w]) == null:
				none.append(k + ":" + d[w])
	for all: Array in Snd.VOICES.values():
		for who: String in all:
			for what: String in ["hi", "talk", "ask", "mm"]:
				if s.stream("say_%s_%s" % [who, what]) == null:
					none.append(who + what)
	t.ok(none.is_empty(), "у каждого звука есть запись %s" % [none])
	var same := 0
	var was: AudioStream = null
	for i in 40:
		var q := s.stream("step_wood")
		same += 1 if q == was else 0
		was = q
	t.ok(same == 0, "записи не повторяются подряд")
	# Поверхности.
	var seen := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var o := G.player.global_position
	for i in 400:
		var p := o + Vector3(rng.randf_range(-60, 60), 0, rng.randf_range(-60, 60))
		p.y = G.world.top(p.x, p.z)
		var g := Snd.ground(p)
		seen[g] = int(seen.get(g, 0)) + 1
	t.ok(seen.size() >= 2 and seen.keys().all(func(q: String) -> bool: return s._many.has("step_" + q)), "под ногами: %s" % [seen])
	# Предел голосов.
	for i in 200:
		s.at("splash", o + Vector3(i % 9, 0, 3), 0.0)
	t.ok(s._live <= Snd.MOST, "голосов сразу %d" % s._live)
	await t.sec(6.0)
	t.ok(s._live < 12, "отзвучавшие убраны: осталось %d" % s._live)
	# Жители.
	var f: Vector3 = await t.village() if t.has_method("village") else Vector3.INF
	if f == Vector3.INF:
		for v: Dictionary in G.folk.villages.values():
			f = v.fire
			break
	if f != Vector3.INF:
		await t.put(f + Vector3(3, 0.5, 3))
		await t.sec(12.0)
	var folk := G.folk.people.filter(func(q: Variant) -> bool: return is_instance_valid(q) and (q as Person).global_position.distance_to(G.player.global_position) < 40.0)
	print("    жителей рядом ", folk.size())
	if not folk.is_empty():
		var q: Person = folk[0]
		G.player.global_position = q.global_position + Vector3(2, 0.4, 0)
		await t.sec(0.5)
		for what: String in ["hi", "talk", "ask", "mm", "laugh", "sigh", "cough", "hurt", "snore"]:
			var n0: int = s._live  # отзвучавшие голоса берут снова, новых узлов может и не быть
			s.say(q, what)
			t.ok(s._live == n0 + 1, "говорит: " + what)
			await t.sec(0.3)
	var t0 := Time.get_ticks_usec()
	for i in 20:
		s._ambient()
	var t1 := Time.get_ticks_usec()
	for i in 20:
		s._people()
	var t2 := Time.get_ticks_usec()
	print("    фон ", (t1 - t0) / 20, " мкс, жители ", (t2 - t1) / 20, " мкс, людей ", G.folk.people.size())
	t.ok((t1 - t0) / 20 < 4000 and (t2 - t1) / 20 < 4000, "фон не тормозит кадр")
	print("    петли ", s._loops.keys())
