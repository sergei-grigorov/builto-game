extends Node
## BUILTO_METER=1: сколько процессор тратит на один шаг физики и один кадр сценариев. Всё дольше 100 мс печатается сразу: на телефоне это
## уже рывок, а секунды - зависание. Ставятся два таких узла: первый идёт раньше всех, второй - позже.

var head := false
var box: Dictionary


static func put(t: Node) -> void:
	var b := {"at": Time.get_ticks_usec(), "last": Time.get_ticks_usec()}
	for h: bool in [true, false]:
		var m: Node = load("res://tests/meter.gd").new()
		m.box = b
		m.head = h
		m.process_priority = -100000 if h else 100000
		m.process_physics_priority = -100000 if h else 100000
		t.add_child(m)


func _physics_process(_d: float) -> void:
	_mark("шаг физики")


func _process(_d: float) -> void:
	_mark("кадр")


func _mark(k: String) -> void:
	var now := Time.get_ticks_usec()
	# Между шагами идут отложенные вызовы, ожидания и сам движок.
	_count(k if not head else "между", (now - int(box.last)) / 1000.0, now)
	box.last = now
	if head or k != "кадр" or now - int(box.at) < 20000000:
		return
	box.at = now
	var out := []
	for n: String in ["шаг физики", "кадр", "между"]:
		var s: Array = box.get(n, [0, 0.0, 0.0])
		out.append("%s: %d, средн %.1f, худш %.0f" % [n, s[0], s[1] / maxi(1, s[0]), s[2]])
		box.erase(n)
	print("## %.0f с, мс: %s" % [now / 1e6, "; ".join(out)])


func _count(k: String, ms: float, now: int) -> void:
	var s: Array = box.get_or_add(k, [0, 0.0, 0.0])
	s[0] += 1
	s[1] += ms
	s[2] = maxf(s[2], ms)
	if ms > 100.0:
		print("## ДОЛГО: %s %.0f мс, на %.1f с" % [k, ms, now / 1e6])
