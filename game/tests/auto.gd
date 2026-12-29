extends Node
## Автопрогон: сам играет и проверяет механики. godot ... -- --auto <сценарий> [сид]

var _bad := 0
var _n := 0
var game: Game
var P: Player
var guard: Node  # смотрит, чтобы люди не возникали и не таяли на глазах


func _ready() -> void:
	_go.call_deferred()


func ok(v: bool, what: String) -> void:
	_n += 1
	if not v:
		_bad += 1
	print("  ok   " if v else "  FAIL ", what)


func sec(t: float) -> void:
	await get_tree().create_timer(t).timeout


## Ждать, пока не сбудется, но не дольше limit секунд: на слабой машине кадр в секунду, и движение не успевает за часами.
func till(f: Callable, limit := 6.0) -> bool:
	var t := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t > limit * 1000.0:
			return false
		await get_tree().process_frame
	return true


func shot(n: String, k := 1.0) -> void:
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame  # без отрисовки кадров много, а снимать нечего
		return
	await RenderingServer.frame_post_draw
	var im := get_viewport().get_texture().get_image()
	if k != 1.0:
		im.resize(int(im.get_width() * k), int(im.get_height() * k), Image.INTERPOLATE_BILINEAR)
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	im.save_jpg("/tmp/shots/%s.jpg" % n, 0.9)


func begin(seed_v: int, dir := "", rules := Saver.NEW_WORLD) -> void:
	game = Game.new()
	add_child(game)
	game.auto = true
	Slip.anywhere = true  # корпуса в прогонах собирают на ровном месте; само правило «только у воды» смотрит run_slipway
	Options._wait = 1e9  # на снимках картинка всегда полная
	# На слабой машине кадров мало: физика должна догонять часы, иначе проверки не успевают.
	Engine.max_physics_steps_per_frame = 120
	game.start(dir, "Проверка", seed_v, rules)
	P = G.player
	if guard == null:
		guard = load("res://tests/guard.gd").new()
		add_child(guard)
	var t := Time.get_ticks_msec()
	while not P.active:
		await get_tree().process_frame
		if Time.get_ticks_msec() - t > 120000:
			print("загрузка зависла ", G.terrain.progress(), " ", G.flora._queue.size())
			break
	if OS.has_environment("BUILTO_LIGHT"):
		Lens.share = 0.35
		Lens.fit()
		G.sky._shade.setup(false, 512)
	print("загрузка, с: ", (Time.get_ticks_msec() - t) / 1000.0)
	# Соседние деревни достраиваются понемногу, пока игрок идёт. Проверкам нужен мир, где уже всё стоит.
	for v in G.folk.around(P.global_position, 1):
		if G.flat(v.p).distance_to(G.flat(P.global_position)) < 420.0:
			Ages.hurry(v)
	await sec(0.9)


func give(id: String, n := 1) -> void:
	P.bag.gain({"id": id, "n": n})


## Взять в руку: переложить в первую петлю.
func hold(id: String, n := 1) -> void:
	var b := P.bag
	b.sel = 0
	if id == "":
		if not b.slots[0].is_empty():
			for i in range(1, Bag.SIZE):
				if b.slots[i].is_empty():
					b.slots[i] = b.slots[0]
					b.slots[0] = {}
					break
	elif b.slots[0].is_empty() or b.slots[0].id != id:
		var at := -1
		for i in range(1, Bag.SIZE):
			if not b.slots[i].is_empty() and b.slots[i].id == id:
				at = i
		if at < 0:
			for i in range(1, Bag.SIZE):
				if b.slots[i].is_empty():
					b.slots[i] = {"id": id, "n": n}
					at = i
					break
		var x := b.slots[0]
		b.slots[0] = b.slots[at]
		b.slots[at] = x
	b.touch()


func aim(p: Vector3) -> void:
	await get_tree().physics_frame
	# Игрок мог ещё падать после переноса: наводим дважды.
	for i in 2:
		var d := p - (P.global_position + Vector3(0, P._eye, 0))
		P.yaw = atan2(-d.x, -d.z)
		P.pitch = asin(clampf(d.normalized().y, -1, 1))
		await sec(0.35 if i == 0 else 0.12)


## Хищников и кабанов у дороги от a до b убираем и пишем об этом: бой со зверем проверяет run_defend, а в других проверках зверь заслоняет
## собой то, на что глядят, или убивает игрока.
func calm(a: Vector3, b := Vector3.INF) -> void:
	b = a if b == Vector3.INF else b
	for q: Variant in G.fauna.list.duplicate():
		if is_instance_valid(q) and q is Creature and not q is Person and not (q as Creature).dead and (q as Creature).d.get("mood", "") in ["wild", "angry"]:
			var o := (q as Creature).global_position
			if G.flat(Geometry3D.get_closest_point_to_segment(o, a, b) - o).length() < 45.0:
				print("    рядом %s, до места %.0f м: убран" % [(q as Creature).d.n, G.flat(o - b).length()])
				G.fauna.list.erase(q)
				(q as Creature).queue_free()


func put(p: Vector3) -> void:
	P.global_position = p
	P._seen_at = Vector3.INF  # перенесла проверка, а не занесло: см. Player._slipped
	P.velocity = Vector3.ZERO
	P.reset_physics_interpolation()
	await get_tree().physics_frame
	await get_tree().physics_frame


## Перенести и дождаться, пока земля под ногами станет твёрдой: до этого можно уйти в неё.
func stand(p: Vector3, limit := 40.0) -> bool:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < limit * 1000.0:
		await put(p)
		if not G.ray(p + Vector3(0, 0.8, 0), p - Vector3(0, 2.5, 0), G.LAYER_TERRAIN).is_empty():
			return true
		await sec(0.2)
	return false


## Ближайшее к p место под открытым небом, где игрок стоит в рост: деревни растут, и там, где была улица, бывает дом.
func open(p: Vector3, far := 18.0) -> Vector3:
	var r := 0.0
	while r <= far:
		for i in 1 if r == 0.0 else 16:
			var a := i * TAU / 16.0
			var o := ground(p.x + cos(a) * r, p.z + sin(a) * r) + Vector3(0, 0.05, 0)
			if Person.fits(o) and _unwarded(o) and G.ray(o + Vector3(0, 0.6, 0), o + Vector3(0, 16.0, 0), G.LAYER_BUILD).is_empty() and G.world.water_level(o.x, o.z) < -900.0:
				return o + Vector3(0, 0.3, 0)
		r += 0.8
	return p


## Не внутри ли короба дома, который ещё не разложен на детали, и не на изгороди.
func _unwarded(o: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = SphereShape3D.new()
	q.shape.radius = 0.45
	q.transform.origin = o + Vector3(0, 0.9, 0)
	q.collision_mask = G.LAYER_WARD
	return P.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Что за тело: чьё, какие коробки и где - чтобы по журналу было видно, во что упёрлись.
func tell(n: Object) -> String:
	if not n is CollisionObject3D:
		return str(n)
	var s := "%s < %s < %s слой %d" % [n, (n as Node).get_parent(), (n as Node).get_parent().get_parent(), (n as CollisionObject3D).collision_layer]
	for c: Node in (n as Node).get_children():
		if c is CollisionShape3D and G.flat((c as CollisionShape3D).global_position - P.global_position).length() < 5.0:
			var h: Shape3D = (c as CollisionShape3D).shape
			s += " [%s %s в %s]" % [h.get_class(), (h as BoxShape3D).size.snappedf(0.01) if h is BoxShape3D else "", (c as CollisionShape3D).global_position.snappedf(0.1)]
	return s.left(1200)


## Все, кто вплотную к игроку.
func touch() -> Array:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = SphereShape3D.new()
	q.shape.radius = 0.7
	q.transform.origin = P.global_position + Vector3(0, 0.9, 0)
	q.exclude = [P.get_rid()]
	return P.get_world_3d().direct_space_state.intersect_shape(q, 8).map(func(h: Dictionary) -> String: return tell(h.collider))


func names() -> String:
	var s := PackedStringArray()
	for a in P.acts.list:
		s.append(a.n)
	return "%s | %s" % [P.acts.label, ", ".join(s)]


func has_act(n: String) -> int:
	for i in P.acts.list.size():
		if (P.acts.list[i].n as String).begins_with(Lang.t(n)):
			return i
	return -1


## Нажать действие с таким названием и дождаться конца взмаха.
func do(n: String, times := 1) -> bool:
	for i in times:
		P.energy = 100.0
		await sec(0.1)
		var k := has_act(n)
		if k < 0:
			var scr := G.hud.screen as Node
			print("    нет действия ", n, " среди: ", names(), " [экран ", scr.name if scr else "-", ", умер ", ", ".join(scr.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)) if P.dead and scr else P.dead, ", спит ", P.asleep, ", сидит ", P.rest, ", едет ", P.vehicle != null, ", в прицеле ", P.acts.hit.has("position"), ", кадров ", int(Engine.get_frames_per_second()), "]")
			return false
		P.acts.press(k)
		P.acts.release()
		while P.hands.busy:
			await get_tree().process_frame
		await get_tree().process_frame
	return true


func ground(x: float, z: float) -> Vector3:
	return Vector3(x, G.world.top(x, z), z)


func stats() -> void:
	print("треуг ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " вызовов ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " узлов ", Performance.get_monitor(Performance.OBJECT_NODE_COUNT), " память МБ ", int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0), " кадр мс ", snappedf(1000.0 / maxf(1.0, Engine.get_frames_per_second()), 0.1))


## Что попало в запись: узлы и вызовы в неё не пишутся, на их месте после загрузки окажется пустышка.
func _record() -> void:
	var t := Time.get_ticks_usec()
	var bad: Array[String] = []
	for q: Array in [["folk", G.folk.save()], ["game", G.game.save()], ["build", G.build.save()], ["loose", G.loose.save()], ["fires", G.fires.save()], ["fauna", G.fauna.save()], ["snares", G.snares.save()], ["player", G.player.save()]]:
		_dig(q[1], q[0], bad)
	ok(bad.is_empty(), "в записи только данные, мс %d%s" % [(Time.get_ticks_usec() - t) / 1000, "" if bad.is_empty() else ": " + ", ".join(bad.slice(0, 6))])


func _dig(v: Variant, at: String, bad: Array[String]) -> void:
	match typeof(v):
		TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			if v != null and bad.size() < 40:
				bad.append(at)
		TYPE_DICTIONARY:
			for k: Variant in v:
				_dig(k, at + ".(ключ)", bad)
				_dig(v[k], "%s.%s" % [at, k], bad)
		TYPE_ARRAY:
			for i in (v as Array).size():
				_dig(v[i], "%s[]" % at, bad)


## BUILTO_RELOAD=1: то, что осталось после прогона, сохранить, открыть заново и пожить в нём. Ошибки покажет сам движок.
func _again(seed_v: int) -> void:
	var dir := Saver.create("Повтор", seed_v)
	G.saver.path = "%s/%s" % [Saver.DIR, dir]
	G.saver.save()
	var rules := G.rules
	var men := G.folk.squad.mates.size() + G.folk.crew.mates.size()
	var ships := (G.game.save().vehicles as Array).size()
	Engine.time_scale = 1.0
	P = null
	await game.dispose()
	await sec(0.3)
	await begin(seed_v, dir, rules)
	await sec(12.0)
	ok(G.folk.squad.mates.size() + G.folk.crew.mates.size() == men, "после загрузки люди те же: %d из %d" % [G.folk.squad.mates.size() + G.folk.crew.mates.size(), men])
	ok(G.game.vehicles.get_child_count() >= ships, "суда на месте: %d из %d" % [G.game.vehicles.get_child_count(), ships])
	G.saver.save()
	G.saver.path = ""
	Saver.erase(dir)


func _go() -> void:
	var a := OS.get_cmdline_user_args()
	var i := a.find("--auto")
	if a.has("nothing"):
		get_tree().quit()
		return
	var what: String = a[i + 1] if a.size() > i + 1 else "look"
	var seed_v := int(a[i + 2]) if a.size() > i + 2 else 7
	var s: GDScript = load("res://tests/run_%s.gd" % what)
	if s == null:
		print("нет такого прогона: ", what)
		get_tree().quit()
		return
	if OS.has_environment("BUILTO_METER"):
		load("res://tests/meter.gd").put(self)
	var r: RefCounted = s.new()
	await r.run(self, seed_v)
	if is_instance_valid(game) and is_instance_valid(G.player) and not G.player.dead:
		_record()
		if OS.has_environment("BUILTO_RELOAD"):
			await _again(seed_v)
	if guard:
		guard.report()
		guard.on = false
		ok(guard.near.is_empty(), "никого не переставили на глазах ближе 60 м: %d %s" % [guard.near.size(), guard.near.slice(0, 6)])
	print("итог ", what, ": проверок ", _n, ", провалов ", _bad)
	P = null
	if game:
		await game.dispose()
	await get_tree().process_frame
	await get_tree().process_frame
	G.bye()
