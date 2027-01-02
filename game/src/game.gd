class_name Game
extends Node3D
## Открытый мир: собирает части вместе, ведёт загрузку, сон, автосохранение.

signal left

var vehicles: Node3D
var sacks: Array[Sack] = []
var known: Dictionary = {}  # какие вещи уже держал в руках
var marks: Array = []
const CELL := 48.0  # клетка исследованной земли на карте, м
var seen: Dictionary = {}  # где побывал: Vector2i -> true
var _seen_at := Vector2.INF
var spawn := Vector3.ZERO
var auto := false  # автопрогон
var _load: ColorRect
var _mask := 0  # что обычно видят глаза
var _shown := 0  # сколько кадров мир уже рисуется под дощечкой
var board: CanvasLayer = null
var veiled := false  # мир закрыт дощечкой: спешим, но по частям, чтобы шкала шла. В прогонах её нет, там всё разом
var _bar: Fence
var _figures: Label
var _figures_t := 0.0
var _save_t := 90.0
var _upd := 0.0
var _data: Dictionary = {}


## Под дощечкой - кадр на вдох между тяжёлыми шагами, чтобы шкала шла. Без неё (прогоны) всё в один приём.
## what - что делали с прошлого вдоха: долгое попадёт в журнал загрузки по имени.
func _breathe(what := "", now := false) -> void:
	Pace.step(what, Time.get_ticks_msec() - _step_at)
	if board:
		Pace.guess("сборка")
		(board.get_child(0).get_meta("bar") as Fence).value = Pace.value()
		if now or Time.get_ticks_msec() - _breath > 14:  # мелкие шаги идут подряд: иначе каждый стоил бы целого кадра ожидания
			await get_tree().process_frame
			_breath = Time.get_ticks_msec()
	_step_at = Time.get_ticks_msec()


var _step_at := 0
var _breath := 0


## Долгое дело, которое не трогает узлов: за дощечкой его делает рабочий поток, а шкала тем временем идёт.
func _aside(fn: Callable) -> Variant:
	if board == null:
		var got: Variant = fn.call()
		_step_at = Time.get_ticks_msec()
		return got
	var t := Thread.new()
	t.start(fn)
	while t.is_alive():
		Pace.guess("сборка")
		(board.get_child(0).get_meta("bar") as Fence).value = Pace.value()
		await get_tree().process_frame
	_breath = Time.get_ticks_msec()
	_step_at = _breath
	return t.wait_to_finish()


func start(dir: String, name: String, seed_v: int, rules := Saver.NEW_WORLD) -> void:
	G.game = self
	veiled = board != null
	_step_at = Time.get_ticks_msec()
	if board == null:
		Pace.begin("run", ["сборка", "земля", "сетки", "краски", "лес", "дома", "показ"] as Array[String])  # прогоны: одни часы
	if board:
		process_mode = Node.PROCESS_MODE_DISABLED  # мир собирается по частям, а жить начнёт, когда соберётся весь
	G.world_name = name
	G.seed_value = seed_v
	G.rng.randomize()
	G.saver = Saver.new()
	G.saver.path = "" if dir == "" else "%s/%s" % [Saver.DIR, dir]
	if dir != "":
		_data = await _aside(G.saver.read)
	G.world = BuiltoWorld.new()
	G.rules = rules
	var world := G.world
	var data := _data
	await _aside(func() -> void:
		world.setup(seed_v, rules)
		world.set_soft(true)
		if data.has("chunks"):
			for k: Vector3i in data.chunks:
				world.load_chunk(k, data.chunks[k])
			world.load_water(data.water))
	Ores.restore(_data.get("ores", []))
	await _breathe("руды")
	G.snd = Snd.new()
	add_child(G.snd)
	await _breathe("звук")
	G.terrain = Terrain.new()
	G.terrain.radius = [2, 2, 3][int(G.opt.get("quality", 1))]
	G.flora = Flora.new()
	G.water = Water.new()
	G.sky = Sky3D.new()
	G.build = Build.new()
	G.loose = Loose.new()
	G.fires = Fires.new()
	G.fauna = Fauna.new()
	G.snares = Snares.new()
	G.folk = Folk.new()
	G.trails = Trails.new()
	G.treasure = Treasure.new()
	vehicles = Node3D.new()
	await _breathe("земля, лес, люди: заведены")
	G.player = Player.new()
	G.hud = Hud.new()
	await _breathe("игрок и экран")
	spawn = await _aside(_find_spawn)
	var face: float = await _aside(_nice_yaw.bind(spawn))
	await _breathe("начало пути")
	if board:
		# Первый объёмный кадр движок собирает долго, даже пустой. Пусть это будет отдельный кадр, а не довесок к игроку и небу.
		var eye := Camera3D.new()
		eye.cull_mask = 0
		add_child(eye)
		eye.make_current()
		await _breathe("первый объёмный кадр", true)
		await _breathe("первый объёмный кадр", true)
		eye.queue_free()
	for n: Node in [G.terrain, G.flora, G.water, G.build, G.loose, G.fires, vehicles, G.player, G.sky, G.fauna, G.snares, G.folk, G.treasure]:
		if n != G.player and n != vehicles and n != G.loose and n != G.fauna and n != G.folk:
			n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(n)
		if n == G.player and board:
			# За дощечкой мира не видно. Иначе первый же кадр с глазами собирал краски всего, что уже стоит, разом: шкала замирала
			# на первой дощечке секунд на пять. По одной их покажет Warm.
			_mask = G.player.camera.cull_mask
			G.player.camera.cull_mask = 0
		# Каждой части - свой кадр: сама она заводится мигом, а краски и сетки её принимает поток отрисовки, и вместе с соседями выходило
		# несколько секунд одним кадром.
		await _breathe((n.get_script() as Script).resource_path.get_file() if n.get_script() else "суда", true)
	add_child(G.hud)
	await _breathe("экран")
	G.player.global_position = spawn
	G.player.yaw = face
	if not _data.is_empty():
		await _restore()
	else:
		G.sky.time = 3.36  # поздняя весна, утро
		G.sky.set_weather("clear", 0.6)
	G.player.reset_physics_interpolation()
	Options.apply()
	await _breathe("настройки")
	process_mode = Node.PROCESS_MODE_INHERIT
	_loading()


func _find_spawn() -> Vector3:
	# Начинаем на лугу или опушке недалеко от воды и деревни.
	var best := Vector3.ZERO
	var bs := -1e9
	var r := RandomNumberGenerator.new()
	r.seed = G.seed_value
	for i in 260:
		var a := r.randf() * TAU
		var d := sqrt(r.randf()) * 700.0
		var x := cos(a) * d
		var z := sin(a) * d
		var c: Dictionary = G.world.column(x, z)
		if c.height < 1.5 or c.height > 40.0 or not c.biome in [2, 3] or c.river > 0.2:
			continue
		var s := -d * 0.004
		s += 2.0 if c.biome == 3 else 1.5
		var e := 0.0
		for q in 8:
			e = maxf(e, absf(G.world.height(x + cos(q) * 9.0, z + sin(q) * 9.0) - float(c.height)))
		s -= e * 0.5
		for q in 12:
			var p := Vector2(x, z) + Vector2.from_angle(q * TAU / 12.0) * 45.0
			if G.world.water_level(p.x, p.y) > -900.0:
				s += 1.5
				break
		if s > bs:
			bs = s
			best = Vector3(x, c.height, z)
	if bs < -1e8:
		best = Vector3(0, maxf(0.5, G.world.height(0, 0)), 0)
	best.y = G.world.top(best.x, best.z) + 0.4
	return best


func _nice_yaw(p: Vector3) -> float:
	var best := 0.0
	var bs := -1e9
	for i in 16:
		var a := i * TAU / 16.0
		var f := Vector3(-sin(a), 0, -cos(a))
		var s := 0.0
		for d: float in [15.0, 40.0, 90.0]:
			var q := p + f * d
			s -= maxf(0.0, G.world.height(q.x, q.z) - p.y - 1.0) * 0.4
			if G.world.water_level(q.x, q.z) > -900.0:
				s += 1.0
		if s > bs:
			bs = s
			best = a
	return best


var _warm: Warm = null


func _loading() -> void:
	if board:
		_load = board.get_child(0)
		board.reparent(self)  # та же дощечка, что встала под палец: шкала идёт дальше, а не с начала
	else:
		_load = Kit.loading(G.world_name)
		var cl := G.sheet(20)
		cl.add_child(_load)
		add_child(cl)
	_bar = _load.get_meta("bar")
	# Мир за дощечкой всё равно не виден, а рисовать его дорого: шкала шла рывками. Включим, когда всё готово.
	if G.player.camera.cull_mask != 0:
		_mask = G.player.camera.cull_mask
	G.player.camera.cull_mask = 0


var _again := false  # дощечка легла посреди игры: краски уже показаны, игрок стоит где поставили


## Игрока перенесло далеко: пока вокруг не поднялся новый мир, глаза закрывает та же дощечка, что при входе.
func cover(from: Vector3) -> void:
	var p := G.player.global_position
	if _load or auto or G.flat(from).distance_to(G.flat(p)) < 60.0 and G.terrain.loaded(p) and G.terrain.loaded(p - Vector3(0, 1.5, 0)):
		return
	_again = true
	_shown = 0
	_home = 0
	veiled = true
	Pace.begin("again", ["земля", "сетки", "лес", "дома", "показ"] as Array[String])
	G.player.active = false
	_loading()
	refresh_all()


func _process(dt: float) -> void:
	if not Laps.on:
		_each_frame(dt)
		return
	var since := Laps.open()
	_each_frame(dt)
	Laps.shut(&"игра", since)


var _whose := 0


func _each_frame(dt: float) -> void:
	if G.player == null:
		return
	_upd -= dt
	if _upd < 0.0:
		var p := G.player.global_position
		Mill.look(p)
		# Земля, вода и лес переходят на новые клетки в одних и тех же местах: по очереди, а не в одном кадре.
		_whose = (_whose + 1) % 3
		_upd = 0.05
		if _load or not G.player.active or _whose == 0:
			G.terrain.update_around(p)
		if _load or not G.player.active or _whose == 1:
			G.water.update_around(p)
		if _load or not G.player.active or _whose == 2:
			G.flora.update_around(p)
	if _load:
		G.deliver()
		G.snd.warm()
		Rig.coil()
		var k := G.terrain.progress()
		if _warm == null and not _again and not Warm.shown:
			_warm = Warm.new()
			G.player.camera.add_child(_warm)
			G.player.camera.cull_mask = Warm.LAYER
		# Каждый кадр, где сетку спрашивают у видеосервера, главный поток ждёт поток рисования. Поэтому помногу за раз. Но не в тех
		# кадрах, где показывают краски: те по длине кадра судят, дорого ли это видеочипу, и из-за сеток шли по одной сотни кадров.
		var got := Quarter.warm(28000)
		var ready_: bool = got and (_warm == null or _warm.step(8000))
		var grown: bool = k >= 1.0 and G.flora.settled() and not G.waits()
		Pace.put("сборка", 1.0)
		Pace.put("земля", k)
		Pace.put("сетки", 1.0 if got else minf(0.99, Quarter.warmed()))
		if got:
			Pace.put("краски", 1.0 if ready_ else minf(0.99, _warm.done()))
		if grown:
			Pace.put("лес", 1.0)
		elif k >= 1.0:
			Pace.guess("лес")
		# Готово один раз - готово: мир под дощечкой уже живёт, новое ставят в нём всё время, и если спрашивать на каждом кадре показа,
		# то каждая мелочь отодвигала его, а забор уже стоял целый.
		var settled_: bool = _shown > 0 or ready_ and grown and _at_home(dt)
		if settled_:
			Pace.put("дома", 1.0)
			Pace.put("показ", _shown / 7.0)
		elif ready_ and grown:
			Pace.guess("дома")
		_bar.value = Pace.value()
		if settled_:
			# Несколько кадров мир рисуется ещё под дощечкой: телефон готовит краски, и первый шаг выйдет без запинки.
			G.player.camera.cull_mask = _mask
			_shown += 1
			if _shown == 1:
				G.player.hands.refresh()  # одежда игрока складывается ещё под дощечкой
			if _shown > 6:
				_begin()
		return
	Options.tune(dt)
	G.sweep()
	var since := Laps.open()
	G.deliver()
	Laps.shut(&"игра: готовое от потоков", since)
	_show_stats(dt)
	if not G.player.active:
		return
	_save_t -= dt
	if not G.player.dead:
		if _save_t < 0.0:
			_save_t = 120.0
			G.saver.soon()
		G.saver.step()


var _home := 0  # когда мир был готов, а дома рядом ещё нет


## Дома вокруг игрока настоящие, а не модели. Дольше восьми секунд за дощечкой их не ждём.
func _at_home(dt: float) -> bool:
	if _home == 0:
		_home = Time.get_ticks_msec()
	var built := G.folk.settled(12000)
	return G.folk.quarter.arrived(dt) and built or Time.get_ticks_msec() - _home > 8000


## Показатели прямо в игре: по ним видно, кто тормозит - видеочип или процессор.
func _show_stats(dt: float) -> void:
	if not bool(G.opt.get("stats", false)):
		if _figures:
			_figures.get_parent().queue_free()
			_figures = null
		return
	if _figures == null:
		var cl := G.sheet(15)
		_figures = Kit.label("", 13, Color(Kit.IV, 0.9))
		_figures.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_figures.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_figures.offset_top = 4
		_figures.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cl.add_child(_figures)
		add_child(cl)
	_figures_t -= dt
	if _figures_t < 0.0:
		_figures_t = 0.5
		_figures.text = Options.stats()


func _begin() -> void:
	var p := G.player
	if not _again and (_data.is_empty() or p.vehicle == null and p.global_position.y < G.world.surface(p.global_position.x, p.global_position.z, p.global_position.y + 2.0)):
		p.global_position.y = G.world.surface(p.global_position.x, p.global_position.z, p.global_position.y + 2.5) + 0.3
		p.reset_physics_interpolation()
	if _warm:
		_warm.queue_free()
		_warm = null
	_again = false
	veiled = false
	Pace.put("показ", 1.0)
	Pace.finish()
	p.active = true
	p.hands.refresh()
	board = null
	var l := _load.get_parent()
	var w := create_tween()
	var r := _load
	_load = null
	w.tween_property(r, "modulate:a", 0.0, 0.7)
	w.tween_callback(l.queue_free)


func refresh_all() -> void:
	G.terrain._center = Vector3i(99999, 0, 0)
	G.water._center = Vector2i(99999, 0)
	G.flora._center = Vector2i(99999, 0)
	_upd = 0.0


func learn_item(id: String) -> void:
	if not known.has(id):
		known[id] = true


## Игрок что-то смастерил или поставил: деревня рядом учится.
func taught(kind: String, item: String, p: Vector3) -> void:
	G.folk.watched(kind, item, p)


func drop_sack(p: Vector3, items: Array) -> void:
	var s := Sack.new()
	s.setup(items)
	add_child(s)
	p.y = G.world.surface(p.x, p.z, p.y + 1.5)
	s.global_position = p
	sacks.append(s)


## Поспать. q - кровать или лежанка; без неё спят прямо на земле: мёрзнут сильнее и встают не такими бодрыми.
## room - комната в таверне: за неё заплачено, но домом она не станет.
func sleep(q: Build.Piece, room := false) -> void:
	var p := G.player
	if q:
		if q.fix == "bed":
			Berth.claim(q)
		var on: Vehicle = p.deck if p.deck and is_instance_valid(p.deck) and q.id <= 0 else null
		p.settle_home(q, on)
	var h := G.sky.hour()
	var night := h > 18.5 or h < 5.5
	if not night and p.fresh > 70.0:
		G.say((Lang.t("Место для сна запомнено. Спать пока не хочется") if q else Lang.t("Спать пока не хочется")) + ". " + Lang.t("Бодрости хватит ещё часов на %d") % roundi((p.fresh - 25.0) / 100.0 * Player.AWAKE), "ok")
		return
	if G.folk.jail.on.has("go"):
		G.say(Lang.t("Стражник ждёт, не до сна"), "bad")
		return
	if G.folk.report.alarm() != "":
		G.say(G.folk.report.alarm(), "bad")
		return
	for c in G.fauna.list:
		if not c.dead and c.state in ["hunt", "warn"] and c.global_position.distance_to(p.global_position) < 25.0:
			G.say(Lang.t("Рядом опасно, не уснуть"), "bad")
			return
	p.asleep = true
	if q == null and not room:
		p.settle("lie", p.global_position)
	var warm := room or (0.0 if q else -4.0) + G.sky.temperature(p.global_position) + G.fires.warmth(p.global_position) + p.bag.warm().x + (8.0 if G.sky.sheltered() else 0.0) > 6.0
	var s := slumber(p.fresh, h, room or q != null, warm, p.food < 15.0 or p.thirst < 15.0, not room and G.sky.rain > 0.2 and not G.sky.sheltered())
	var hours: float = s.hours
	var meal := minf(G.folk.jail.till_meal(), G.folk.culprit.penance.till_meal())
	if hours > meal:
		# В остроге к миске будят, хоть ночь, хоть только лёг.
		s.fresh = lerpf(p.fresh, s.fresh, meal / hours)
		s.good = false
		s.why = Lang.t("Стражник стучит в дверь: подъём, еда!") if not G.folk.jail.on.is_empty() else Lang.t("Толкают в плечо: подъём, еда!")
		hours = meal
	G.hud.fade(Lang.t("Сон"), func() -> void:
		G.sky.skip(hours)
		G.flora.skip(hours / 24.0)
		p.bag.age(hours / 24.0 * Sky3D.DAY, p.global_position)
		p.fresh = s.fresh
		p.rested = REST if s.good else 0.0
		p.energy = p.top_energy()
		p.drunk = 0.0
		p.stand_up()
		p.food = maxf(8.0, p.food - hours * 1.8)
		p.thirst = maxf(8.0, p.thirst - hours * 2.2)
		p.health = minf(100.0, p.health + hours * (5.0 if room or q else 3.0) * (1.0 if warm else 0.5))
		p.warmth = 100.0 if warm else 45.0
		p.ill = 0.0
		for f in G.fires.list:
			f.fuel = maxf(0.0, f.fuel - hours * 60.0)
		p.asleep = false
		G.saver.save()
		if warm:
			G.say((Lang.t("Утро. ") if absf(G.sky.hour() - 7.5) < 2.0 else "") + G.sky.date_text(), "ok")
		if s.why != "":
			G.say(s.why, "bad" if s.fresh < 75.0 else "")
		elif s.good:
			G.say(Lang.t("Выспался: силы прибывают быстрее, раны заживают"), "ok"))


const REST := 250.0  # пять игровых часов после хорошего сна


## Чем кончится сон: сколько часов, какая бодрость и что помешало. soft - кровать, лежанка, гамак.
static func slumber(fresh: float, h: float, soft: bool, warm: bool, hungry: bool, wet: bool) -> Dictionary:
	var rate := (14.0 if soft else 8.5) * (1.0 if warm else 0.6) * (0.75 if hungry else 1.0) * (0.8 if wet else 1.0)
	var top := 100.0 if soft else 80.0
	var need := maxf(0.0, top - fresh) / rate
	var till := fposmod(7.0 - h, 24.0)
	var hours := maxf(till, minf(need, 6.0)) if h > 18.5 or h < 5.5 else clampf(need, 2.0, 9.0)
	if h > 5.5 and h < 18.6 and h + hours > 19.5:
		hours = till if h > 14.5 else 19.5 - h  # лёг под вечер - спит до утра, а не до полуночи; лёг днём - встанет вечером
	var out := maxf(fresh, minf(top, fresh + hours * rate))
	var why := ""
	if not warm:
		why = Lang.t("Ночь была холодной: разведи огонь")
	elif wet:
		why = Lang.t("Спал плохо: промок под дождём")
	elif hungry:
		why = Lang.t("Спал плохо: мешали голод и жажда")
	elif not soft:
		why = Lang.t("Отоспался кое-как: на земле жёстко, нужна лежанка или гамак")
	return {"hours": hours, "fresh": out, "good": why == "" and out >= 90.0 and hours >= 4.0, "why": why}


## Открывать карту вокруг себя: на суше шагов на сто пятьдесят, с палубы и с высоты дальше.
func explore() -> void:
	var p := G.flat(G.player.global_position)
	if p.distance_to(_seen_at) < 16.0:
		return
	_seen_at = p
	var r := 150.0
	if G.player.deck or G.player.vehicle:
		r = 230.0
	r += clampf(G.player.global_position.y - 6.0, 0.0, 60.0) * 2.0
	var c := Vector2i((p / CELL).floor())
	var n := ceili(r / CELL)
	for x in range(-n, n + 1):
		for y in range(-n, n + 1):
			if Vector2(x, y).length() * CELL < r:
				seen[c + Vector2i(x, y)] = true


func been(p: Vector2) -> bool:
	return seen.has(Vector2i((p / CELL).floor()))


func _pack_seen() -> Array:
	var out := []
	for k: Vector2i in seen:
		out.append(k.x)
		out.append(k.y)
	return out


## Суда, что ложатся в запись деталями, по порядку. Номер в этом списке и есть номер судна в записи. Торговые бродяги здесь
## не значатся: их пишет Dockside строкой рейса, и каждое судно должно попасть ровно в одно из двух мест.
func hulls() -> Array[Vehicle]:
	var out: Array[Vehicle] = []
	for c: Node in vehicles.get_children():
		if c is Vehicle and not (c as Vehicle).lost and not (c as Vehicle).parts.is_empty() and not G.folk.dockside.by_plan(c):
			out.append(c)
	return out


## На каком судне стояло то, что лежит в точке p: i - номер из записи, at - место в осях судна. Раньше номер считали вместе с
## торговыми судами, которых в записи нет, и он указывал на чужое судно: такое узнаём по месту.
func host_of(i: int, at: Vector3, p: Vector3, but: Vehicle = null) -> Vehicle:
	var best: Vehicle = null
	var near := 3.0
	for n: Node in vehicles.get_children():
		if not n is Vehicle or n == but or (n as Vehicle).lost:
			continue
		var d := ((n as Vehicle).global_transform * at).distance_to(p)
		if d < 3.0 and n.get_index() == i:
			return n
		if d < near:
			near = d
			best = n
	return best


## Лодки, что стояли на палубах, снова на своих местах.
func _settle(rows: Array) -> void:
	for i in rows.size():
		var on: Array = rows[i].get("on", [])
		if on.is_empty() or i >= vehicles.get_child_count():
			continue
		var v := vehicles.get_child(i) as Vehicle
		if v == null or v.stowed != null:
			continue
		var at := G.arr_xf(on[1])
		var host := host_of(int(on[0]), at.origin, v.global_position, v)
		if host:
			v.stow(host, true)
			v._berth = at


func save() -> Dictionary:
	var v := hulls().map(func(c: Vehicle) -> Dictionary: return c.save())
	var s := []
	for q in sacks:
		if is_instance_valid(q):
			s.append([G.arr(q.global_position), q.items])
	return {"known": known, "marks": marks, "seen": _pack_seen(), "vehicles": v, "sacks": s, "spawn": G.arr(spawn), "treasure": G.treasure.save()}


func _restore() -> void:
	var d := _data
	G.sky.restore(d.sky)
	known = d.game.known
	marks = d.game.marks
	var sv: Array = d.game.get("seen", [])
	for i in range(0, sv.size() - 1, 2):
		seen[Vector2i(int(sv[i]), int(sv[i + 1]))] = true
	spawn = G.vec(d.game.spawn)
	G.treasure.restore(d.game.get("treasure", {}))
	await _breathe("карта")
	G.flora.restore(d.flora)
	G.trails.restore(d.get("trails", []))
	await _breathe("запись: лес и тропы")
	var near := Folk.named(d.folk)
	for q: Dictionary in d.game.vehicles:
		Folk.named(q.get("folk", ""), near)
	G.folk.restore(d.folk)
	await _breathe("запись: люди")
	for id: String in near:
		if not G.folk.villages.has(id):
			G.folk.knows(id)
			await _breathe("запись: соседи")
	var ids := {}
	for i in range(0, (d.build as Array).size(), 24):
		ids.merge(G.build.restore((d.build as Array).slice(i, i + 24)))
		await _breathe("запись: 24 детали")
	G.folk.retear(ids)
	Turret.mend(G.build.parts.values())
	await _breathe("запись: башни")
	G.fires.restore(d.fires)
	Trek.clean()
	Tents.clean()
	await _breathe("запись: огни")
	for i in range(0, (d.loose as Array).size(), 80):
		G.loose.restore((d.loose as Array).slice(i, i + 80))
		await _breathe("запись: 80 вещей")
	await _breathe("запись: вещи")
	G.fauna.restore(d.fauna)
	G.snares.restore(d.get("snares", []))
	for q: Dictionary in d.game.vehicles:
		Vehicle.restore(q)
		await _breathe("запись: судно")
	_settle(d.game.vehicles)
	await _breathe("запись: лодки")
	Dinghy.renew()
	G.folk.harbor.reunite()
	G.folk.seas.reunite(G.vec(d.player.p))
	_settle(d.game.vehicles)  # и те, что стояли на торговых судах: эти в мире только теперь
	await _breathe("запись: порт")
	G.fires.reseat()
	for q: Array in d.game.sacks:
		drop_sack(G.vec(q[0]), q[1])
	G.hud.tips.restore(d.tips)
	G.player.restore(d.player)
	_data = {"v": 1}


func leave() -> void:
	G.hud.close()
	G.hud.pad.visible = false
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	G.saver.shot()
	G.saver.save()
	left.emit()


## Разобрать мир: рабочие потоки могут ещё считать куски, поэтому ждём их.
## soft - меню уже на экране: мир уходит понемногу, не мешая пальцу.
func dispose(soft := false) -> void:
	G.player.active = false
	set_process(false)
	for n: Node in get_children():
		if n != G.terrain:
			n.process_mode = Node.PROCESS_MODE_DISABLED
	G.terrain._want.clear()
	G.terrain._again.clear()
	while G.terrain._running > 0:
		G.terrain._process(0.0)
		G.terrain._want.clear()
		G.terrain._again.clear()
		await get_tree().process_frame
	G.terrain.set_process(false)  # иначе за оставшиеся кадры земля найдёт себе новую работу, и та доживёт до разобранного мира
	# Готовая работа, вернувшись в кадр, может завести новую. Забираем всё до последней: каждая держит мир, а он должен
	# уйти раньше, чем выгрузится ядро, иначе игра падает на выходе.
	var calm := 0
	while calm < 2:
		calm = 0 if G.finish_jobs() or Dress.busy() else calm + 1
		await get_tree().process_frame
		await get_tree().process_frame
	G.clear()
	if soft:
		await _melt(self)
	queue_free()


var hurry := false  # ждут под дощечкой: разбирать быстрее
var _till := 0


## Разобрать мир по кусочку: в нём десятки тысяч узлов, и разом они уходили бы секунду-другую, а меню всё это время не слышало пальца.
func _melt(n: Node) -> void:
	while n.get_child_count() > 0:
		var c := n.get_child(n.get_child_count() - 1)
		if c.get_child_count() > 4:
			await _melt(c)
		if is_instance_valid(c):
			c.free()
		if Time.get_ticks_usec() > _till:
			await get_tree().process_frame
			_till = Time.get_ticks_usec() + (30000 if hurry else 5000)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST] and G.player and G.player.active and not G.player.dead:
		G.saver.save()
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and G.hud and G.player and G.player.active:
		if G.hud.is_open():
			if G.hud.name_open != "death":
				G.hud.close()
		else:
			G.hud.open("pause")
