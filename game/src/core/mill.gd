class_name Mill
extends RefCounted
## Свои рабочие потоки. Общие потоки движка (WorkerThreadPool) для наших дел не годятся: в них живёт и отдельный поток отрисовки. Когда
## ему нечего рисовать, он берётся за чужое дело, и кадр стоит, пока он лепит дом. А отпуская законченное дело, движок держит замок,
## который нужен и отрисовке: уйди с делом последняя ссылка на сетку - игра встала бы навсегда. Поэтому в общие потоки ничего не отдаём.

enum {PLAIN, LONG, RUSH, QUICK}  # земля с травой; судно целиком; то, что у самых глаз; короткое, чего ждут люди, - дорога
static var _lines: Array[Array] = [[], [], [], []]
static var _bells: Array[Semaphore] = [Semaphore.new(), Semaphore.new(), Semaphore.new(), Semaphore.new()]
static var _lock := Mutex.new()
static var _hands: Array[Thread] = []
static var _left := 0  # сколько дел в очереди и в работе
static var _over := false


## Быстрых ядер на телефоне два, и оба заняты кадром: на обычные дела два потока, на слабой машине один.
static func add(fn: Callable, line: int) -> void:
	if _hands.is_empty():
		_over = false
		var alone := DisplayServer.get_name() == "headless"  # запасной рисовальщик движка не терпит, когда сетки заводят сразу несколько потоков
		for q: int in [PLAIN, LONG, RUSH, QUICK]:
			for i in 1 if q == QUICK or q == PLAIN and OS.get_processor_count() < 6 or alone else 2:
				var t := Thread.new()
				t.start(_work.bind(q))
				_hands.append(t)
	_lock.lock()
	_lines[line].append([fn])
	_left += 1
	_lock.unlock()
	_bells[line].post()


static func _work(line: int) -> void:
	while true:
		_bells[line].wait()
		_lock.lock()
		var box: Array = [] if _lines[line].is_empty() else _lines[line].pop_front()
		var over := _over
		_lock.unlock()
		if not box.is_empty():
			_do(box)
			box.clear()  # всё, что дело держало, уходит здесь, без замка: сетка при этом зовёт видеосервер
			_lock.lock()
			_left -= 1
			_lock.unlock()
		elif over:
			return


## Отдельной функцией, чтобы и в черновых ячейках потока от дела ничего не осталось: оно держит мир.
static func _do(box: Array) -> void:
	(box[0] as Callable).call()


static func busy() -> bool:
	_lock.lock()
	var n := _left
	_lock.unlock()
	return n > 0


## Перед выходом. Чего не начали - бросаем, начатое ждём; пока ждём, отвечаем за видеосервер, иначе поток простоял бы в ожидании ответа.
static func close() -> void:
	if _hands.is_empty():
		return
	var rest := []
	_lock.lock()
	for l: Array in _lines:
		rest.append_array(l)
		_left -= l.size()
		l.clear()
	_lock.unlock()
	rest.clear()
	while busy():
		RenderingServer.force_sync()
		OS.delay_msec(1)
	_over = true
	for i in _bells.size():
		_bells[i].post(2)
	for t in _hands:
		t.wait_to_finish()
	_hands.clear()
