class_name Mill
extends RefCounted
## Свои рабочие потоки. Общие потоки движка (WorkerThreadPool) для наших дел не годятся: в них живёт и отдельный поток отрисовки. Когда
## ему нечего рисовать, он берётся за чужое дело, и кадр стоит, пока он лепит дом. А отпуская законченное дело, движок держит замок,
## который нужен и отрисовке: уйди с делом последняя ссылка на сетку - игра встала бы навсегда. Поэтому в общие потоки ничего не отдаём.

enum {PLAIN, LONG, RUSH, QUICK}  # земля с травой, дома; судно целиком, фарватер; то, что у самых глаз; короткое, чего ждут люди, - дорога
const NEAR: Array[float] = [20.0, 50.0, 110.0, 250.0]  # чем ближе к игроку, тем раньше возьмут, м
static var _pot: Array[Array] = [[], [], [], [], [], [], []]  # один котёл на все потоки, по нужде: срочное, четыре дали, за ними и долгое
static var _slow := 0  # сколько потоков сейчас заняты долгим
static var _half := 1  # и сколько можно
static var _eye := Vector3.INF
static var _bell := Semaphore.new()
static var _lock := Mutex.new()
static var _hands: Array[Thread] = []
static var _left := 0  # сколько дел в котле и в работе
static var _over := false
static var _at := 0  # сколько потоков сейчас с делом в руках
static var _halt := false  # новых дел не брать
static var _alone := false  # игра без экрана, см. _step
static var lending := false  # сейчас он делает чужую работу: на телефоне это были бы рабочие потоки
static var lone := 0  # и сколько мкс это у него отняло: прогоны вычитают, на телефоне это рабочие потоки
static var _own: Array[Array] = []  # что тогда делает главный поток: [нужда, дело...]
static var tally: Variant = null  # словарь - считать, что сколько занимает: место в коде -> [раз, мкс, самое долгое, ждали]; только для проверок


## Поток на каждое ядро, кроме двух, занятых кадром.
static func _hire() -> void:
	_over = false
	_alone = DisplayServer.get_name() == "headless"
	if _alone:
		(Engine.get_main_loop() as SceneTree).process_frame.connect(_step)
	var n := 2 if _alone else clampi(OS.get_processor_count() - 2, 3, 6)
	_half = n / 2
	for i in n:
		var t := Thread.new()
		t.start(_work)
		_hands.append(t)


## at - где это в мире, если известно. draws - заводит ли дело сетки, картинки или материалы.
static func add(fn: Callable, kind: int, at := Vector3.INF, draws := true) -> void:
	if _hands.is_empty():
		_hire()
	var from := ""
	if tally != null:
		for q: Dictionary in get_stack():
			if not q.source.ends_with("mill.gd") and q.function != "job" and not q.function in ["rush", "_race", "_raced"]:
				from = "%s:%d" % [q.source.get_file(), q.line]
				break
	_lock.lock()
	if not _over:  # закрываемся - новых не берём: дело может само звать следующее
		var box := [fn, kind == LONG, from, Time.get_ticks_usec()]
		if _alone and draws:
			_own.append([_need(kind, at), box])
		else:
			_pot[_need(kind, at)].append(box)
		_left += 1
	_lock.unlock()
	_bell.post()


static func _need(kind: int, at: Vector3) -> int:
	if kind in [RUSH, QUICK]:
		return 0
	if at == Vector3.INF or _eye == Vector3.INF:
		return 6 if kind == LONG else 3
	var d := G.flat(at).distance_to(G.flat(_eye))
	for i in NEAR.size():
		if d < NEAR[i]:
			return i + 1
	return 5


## Где игрок.
static func look(eye: Vector3) -> void:
	_lock.lock()
	_eye = eye
	_lock.unlock()


## Самое нужное из котла, пусто - взять нечего. Под замком. Пока есть неделимые дела на секунды, они занимают не больше половины потоков.
static func _take() -> Array:
	if _halt:
		return []
	for q in _pot:
		if q.is_empty():
			continue
		if not q[0][1]:
			return q.pop_front()
		if _slow < _half:
			return q.pop_front()
		for i in range(1, q.size()):
			if not q[i][1]:
				return q.pop_at(i)
	return []


## Без экрана видеосервер - заглушка движка: список сеток в ней без замка, и две сетки, заведённые разом в двух потоках, портят ей
## память (servers/rendering/dummy/storage, RID_Owner без THREAD_SAFE). Прогоны падали бы на ровном месте и прятали настоящие
## падения, поэтому там всё, что лепит, делает главный поток, понемногу каждый кадр. На телефоне и в окне так не бывает.
static func _step() -> void:
	var from := BuiltoStructure.cpu_time()
	lending = true
	_stint()
	lending = false
	lone += BuiltoStructure.cpu_time() - from


static func _stint() -> void:
	var until := Time.get_ticks_usec() + 12000
	while Time.get_ticks_usec() < until and not _halt:
		_lock.lock()
		var best := -1
		for i in _own.size():
			if best < 0 or _own[i][0] < _own[best][0]:
				best = i
		var box: Array = _own.pop_at(best)[1] if best >= 0 else []
		_lock.unlock()
		if box.is_empty():
			return
		_do(box)
		box.clear()
		_lock.lock()
		_left -= 1
		_lock.unlock()


## Закончив, поток сразу смотрит, нет ли ещё дела, и спит, только когда взять нечего.
static func _work() -> void:
	while true:
		_lock.lock()
		var box := _take()
		var long: bool = not box.is_empty() and box[1]
		_slow += int(long)
		_at += int(not box.is_empty())
		var over := _over
		_lock.unlock()
		if not box.is_empty():
			_do(box)
			box.clear()  # всё, что дело держало, уходит здесь, без замка: сетка при этом зовёт видеосервер
			_lock.lock()
			_slow -= int(long)
			_at -= 1
			_left -= 1
			_lock.unlock()
		elif over:
			return
		else:
			_bell.wait()


## Отдельной функцией, чтобы и в черновых ячейках потока от дела ничего не осталось: оно держит мир.
static func _do(box: Array) -> void:
	var t := Time.get_ticks_usec()
	(box[0] as Callable).call()
	if tally != null:
		var us := Time.get_ticks_usec() - t
		_lock.lock()
		var q: Array = tally.get_or_add(box[2], [0, 0, 0, 0])
		q[0] += 1
		q[1] += us
		q[2] = maxi(q[2], us)
		q[3] = maxi(q[3], t - int(box[3]))
		_lock.unlock()


static func busy() -> bool:
	_lock.lock()
	var n := _left
	_lock.unlock()
	return n > 0


## Сделать что-то, пока все потоки стоят: взятое доводят, нового не берут. Только из главного потока.
static func pause(fn: Callable) -> void:
	if _hands.is_empty() or OS.get_thread_caller_id() != OS.get_main_thread_id():
		fn.call()
		return
	_lock.lock()
	_halt = true
	_lock.unlock()
	while _taken() > 0:
		RenderingServer.force_sync()  # потоку может быть нужен ответ видеосервера
		OS.delay_msec(1)
	fn.call()
	_lock.lock()
	_halt = false
	_lock.unlock()
	_bell.post(_hands.size())


## То же, но кадры идут: ждём, пока потоки доделают начатое, не останавливая игры.
static func lull(fn: Callable) -> void:
	if _hands.is_empty():
		fn.call()
		return
	_lock.lock()
	_halt = true
	_lock.unlock()
	while _taken() > 0:
		await G.tree.process_frame
	fn.call()
	_lock.lock()
	_halt = false
	_lock.unlock()
	_bell.post(_hands.size())


static func _taken() -> int:
	_lock.lock()
	var n := _at
	_lock.unlock()
	return n


## Перед выходом. Чего не начали - бросаем, начатое ждём; пока ждём, отвечаем за видеосервер, иначе поток простоял бы в ожидании ответа.
static func close() -> void:
	if _hands.is_empty():
		return
	var rest := []
	_lock.lock()
	rest.append_array(_own)
	_left -= _own.size()
	_own.clear()
	for l in _pot:
		rest.append_array(l)
		_left -= l.size()
		l.clear()
	_over = true
	_lock.unlock()
	rest.clear()
	while busy():
		RenderingServer.force_sync()
		OS.delay_msec(1)
	_bell.post(_hands.size())
	for t in _hands:
		t.wait_to_finish()
	_hands.clear()
