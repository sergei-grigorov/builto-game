class_name Options
## Настройки игрока: хранение и применение. Чёткость «Сама» подстраивается под частоту кадров.

const PATH := Lang.SAVED
const BASE: Dictionary = {"quality": 1, "scale": 0.0, "grass": 1, "fps": 60, "shadows": true, "ink": false, "stats": false, "tips": true, "tap": true, "sens": 1.0, "sound": 0.9, "music": 0.55, "invert": false, "auto60": 0, "lang": ""}

## Чем жертвовать, когда телефон не успевает. Замер 2.275.631 на Adreno 619: с 75% до 50% видеочип легче на 7-9 мс из 33, а тени не
## стоят и половины миллисекунды - их и не трогаем. Чёткость, доля травы, тени.
const LADDER: Array = [[1.00, 1.0, true], [0.92, 1.0, true], [0.85, 1.0, true], [0.80, 1.0, true], [0.78, 0.8, true], [0.75, 0.6, true], [0.70, 0.6, true], [0.65, 0.5, true]]
const START := 3

static var shadows_fit := true
static var grass_fit := 1.0
static var _step := START
static var _acc := 0.0
static var _n := 0
static var _wait := 4.0
static var _good := 0
static var _gpu := 0.0
static var _asked := 0  # сколько ответов видеочипа в _gpu
static var _chip := 0.0  # последний ответ: сколько кадр занял у видеочипа, мс
static var _hand := 0.0  # и у процессора на его подготовку
static var _until := 0  # до какого кадра ответ кому-нибудь нужен
static var _next := 0  # в каком кадре спросить снова
static var _block := 0.0
static var _was := -1.0  # сколько брал видеочип до последней ступени вниз
static var _from := START
static var _deaf := 0.0  # столько секунд ступени вниз под запретом: от них нет толку


static func load_all() -> void:
	G.opt = BASE.duplicate()
	if FileAccess.file_exists(PATH):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if d is Dictionary:
			for k: String in d:
				if BASE.has(k):
					G.opt[k] = int(d[k]) if BASE[k] is int else d[k]
	if int(G.opt.auto60) == 0:
		# До 1.3.0 чёткость приходилось подбирать руками; теперь игра держит кадры сама.
		G.opt.auto60 = 1
		G.opt.scale = 0.0


static func save() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(G.opt))


## Выбран язык: запомнить и сразу заговорить на нём.
static func speak(k: String) -> void:
	G.opt.lang = k
	save()
	if _turning:  # коснулись другого, пока меняется первый: возьмут последний, а мы его дождёмся
		while _turning:
			await G.tree.process_frame
		return
	_turning = true
	while Lang.code != G.opt.lang:
		var next: String = G.opt.lang
		await Lang.turn(next, Items.rename)  # названия тех же предметов читают и рабочие потоки
		if Lang.code != next:
			break  # такого перевода нет
	_turning = false
	Kit.refont()


static var _turning := false


## Кадр, что не успел к обновлению экрана, при обычной синхронизации ждёт следующего: 22 мс работы превращаются в 33, и вместо 45
## кадров выходит ровно 30. С очередью из свежего кадра ждать нечего, а разрывов картинки по-прежнему нет.
static func pace() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_MAILBOX)


static func apply() -> void:
	Engine.max_fps = int(G.opt.fps)
	pace()
	var s: float = G.opt.scale
	_fit(s <= 0.0)
	if s > 0.0:
		Lens.share = s
	Lens.fine = Lens.even()
	Lens.fit()
	Snd.apply_volume()
	if G.sky:
		G.sky.apply_quality()
	if G.terrain:
		var r: int = [2, 2, 3][int(G.opt.quality)]
		if G.terrain.radius != r:
			G.terrain.radius = r
			G.game.refresh_all()
	if G.flora and G.flora.has_method("reset_grass") and G.world and G.player:
		G.flora.reset_grass()


## Применить ступень лестницы; при ручной чёткости всё остаётся полным.
static func _fit(auto: bool) -> void:
	var q: Array = LADDER[_step] if auto else LADDER[0]
	if auto:
		Lens.share = q[0]
	var was := shadows_fit
	grass_fit = q[1]
	shadows_fit = q[2]
	smooth(int(G.opt.quality))
	G.ink(bool(G.opt.get("ink", false)))
	if was != shadows_fit and G.sky:
		G.sky.apply_quality()


## Сглаживание краёв. По готовой картинке (1) края ровнее, даль при повороте дрожит вдвое меньше, а стоит это одного прохода;
## двойные точки (2) заставляют видеочип рисовать каждый край дважды.
static func smooth(kind: int) -> void:
	Lens.kind = kind
	Lens.fit()


## Держит частоту. Решает по времени видеочипа: если не успевает он - меньше точек, сразу на сколько нужно.
## Если задержался процессор (подгрузка, стройка) - чёткость ни при чём и не страдает.
static func tune(dt: float) -> void:
	if float(G.opt.get("scale", 0.0)) > 0.0:
		_gpu = 0.0
		_asked = 0
		return
	_heed(3)
	_wait -= dt
	_block -= dt
	_acc += dt
	_n += 1
	if _wait > 0.0 or _asked == 0:
		return
	_wait = 1.2
	var fps := _n / maxf(_acc, 0.001)
	var gpu := _gpu / _asked
	_acc = 0.0
	_n = 0
	_gpu = 0.0
	_asked = 0
	var goal := float(G.opt.fps)
	var room := 1000.0 / goal * 0.86
	# Ступень вниз не помогла: видеочип ждал процессор и сам сбавил ход. Возвращаем картинку и больше её не трогаем.
	if _was > 0.0:
		if gpu > _was * 0.94 and _step > 0 and fps < goal * 0.95:
			_was = -1.0
			_step = _from
			_block = 90.0
			_deaf = 90.0
			_good = 0
			_fit(true)
			return
		_was = -1.0
	_deaf -= 1.2
	if fps < goal * 0.95 and _step < LADDER.size() - 1 and (gpu > room or gpu < 0.01) and _deaf <= 0.0:
		_was = gpu if gpu > 0.01 else -1.0
		_from = _step
		if _good < 0:
			_block = 60.0  # только что поднялись и не потянули - больше не дёргаемся
		var want: float = LADDER[_step][0] * sqrt(room / maxf(gpu, room * 1.02))
		_step += 1
		while _step < LADDER.size() - 1 and LADDER[_step][0] > want:
			_step += 1
		_good = 0
		_fit(true)
	elif fps > goal * 0.97 and _block <= 0.0 and _step > 0 and gpu * pow(LADDER[_step - 1][0] / LADDER[_step][0], 2.0) < room * (1.0 if _good > 8 else 0.86):
		_good += 1
		if _good >= 4:
			_step -= 1
			_good = -5
			_fit(true)
	else:
		_good = mini(_good + 1, 0) if _good < 0 else 0


static var _measured := false
const ASK := 7  # раз во столько кадров спрашиваем видеочип; простое число, чтобы не попадать в такт теням


## Ближайшие n кадров время видеочипа кому-то нужно.
static func _heed(n: int) -> void:
	_until = Engine.get_process_frames() + n
	if not _measured:
		_measured = true
		RenderingServer.viewport_set_measure_render_time(G.tree.root.get_viewport_rid(), true)
		RenderingServer.frame_pre_draw.connect(_ask)


## Спрашиваем перед самой отрисовкой: прошлый кадр к этому мигу дорисован, и ответ готов сразу. В любое другое время отдельный поток
## отрисовки занят, и ради одного числа расчёты стояли бы до конца кадра.
static func _ask() -> void:
	var f := Engine.get_process_frames()
	if f > _until or f < _next:
		return
	_next = f + ASK
	_chip = Lens.gpu()
	_hand = Lens.cpu()
	_gpu += _chip
	_asked += 1


## Рисует ли отдельный поток, пока главный считает следующий кадр (rendering/driver/threads/thread_model).
static func apart() -> bool:
	return not RenderingServer.is_on_render_thread()


## Строка показателей для настроек и отчётов.
static func stats() -> String:
	var tris := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	_heed(120)
	var logic := (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	return Lang.t("%d к/с · видеочип %.1f мс · процессор %.1f + %.1f мс · чёткость %d%% · %d тыс. треугольников · %d вызовов · %s") % [Engine.get_frames_per_second(), _chip, logic, _hand, roundi(Lens.share * 100.0), tris / 1000, calls, RenderingServer.get_video_adapter_name()]
