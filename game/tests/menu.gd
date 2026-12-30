extends Node
## Пройти меню пальцем: новый мир, игра, выход, продолжить, удалить.


var _worst := 0.0  # самый долгий кадр с прошлого вопроса, мс
var _was := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_go.call_deferred()


func _process(_dt: float) -> void:
	var now := Time.get_ticks_usec()
	if _was > 0:
		_worst = maxf(_worst, (now - _was) / 1000.0)
	_was = now


## Не стояло ли меню: сколько длился самый долгий кадр.
func lag(what: String) -> void:
	print("    %s: самый долгий кадр %.0f мс" % [what, _worst])
	_worst = 0.0


func sec(t: float) -> void:
	await get_tree().create_timer(t).timeout


func shot(n: String) -> void:
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("/tmp/shots/%s.jpg" % n, 0.9)


func find(text: String, n: Node = null) -> Button:
	text = Lang.t(text)  # меню говорит на языке телефона
	for c in (n if n else get_tree().root).find_children("*", "Button", true, false):
		if (c as Button).text.begins_with(text) and (c as Button).is_visible_in_tree():
			return c
	return null


func till(fn: Callable, most := 20.0) -> void:
	var from := Time.get_ticks_msec()
	while not fn.call() and Time.get_ticks_msec() - from < most * 1000.0:
		await get_tree().process_frame


func tap(text: String) -> bool:
	var b := find(text)
	if b == null:
		print("  FAIL нет кнопки ", text)
		return false
	touch(b.get_global_rect().get_center(), true)
	await get_tree().process_frame
	await get_tree().process_frame
	touch(b.get_global_rect().get_center() if is_instance_valid(b) else Vector2.ZERO, false)
	await sec(0.3)
	return true


func touch(p: Vector2, down: bool, _i := 0) -> void:
	finger(p, down, 0)


func finger(p: Vector2, down: bool, i := 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = get_tree().root.get_final_transform() * p  # окно может быть любого размера
	e.pressed = down
	Input.parse_input_event(e)


func drag(p: Vector2, d: Vector2, i := 0) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = get_tree().root.get_final_transform() * p
	e.relative = d
	Input.parse_input_event(e)


func _go() -> void:
	await sec(0.6)
	await shot("n_home")
	await sec(3.0)
	lag("меню, пока под ним готовятся модели")
	await tap("Настройки")
	await shot("n_set")
	# Язык включается сразу, как коснёшься, и окно тут же на нём.
	var was := Lang.code
	lag("настройки")
	await tap("Язык")
	lag("открыли языки")
	await tap("Deutsch")
	await till(func() -> bool: return Lang.code == "de")
	await sec(0.2)
	lag("сменили язык")
	await shot("n_lang")
	print("  ", "ok  " if Lang.code == "de" and find("Назад").text == "Zurück" and G.opt.lang == "de" else "FAIL", " язык сменился на ходу")
	await tap(Lang.all().filter(func(q: Array) -> bool: return q[0] == was)[0][1])
	await till(func() -> bool: return Lang.code == was)
	await sec(0.2)
	print("  ", "ok  " if Lang.code == was else "FAIL", " и обратно: ", Lang.code)
	await tap("Назад")
	await tap("Новый мир")
	await shot("n_new")
	await tap("Начать")
	await shot("n_load")
	while G.player == null or not G.player.active:
		await get_tree().process_frame
	await sec(1.2)
	# Два пальца сразу: идём и смотрим.
	var a := G.player.global_position
	var y := G.player.yaw
	finger(Vector2(170, 560), true, 0)
	for i in 10:
		drag(Vector2(170, 560 - i * 9), Vector2(0, -9), 0)
	await get_tree().process_frame
	finger(Vector2(1000, 300), true, 1)
	for i in 20:
		drag(Vector2(1000 + i * 12, 300), Vector2(12, 0), 1)
		await get_tree().process_frame
	await sec(1.2)
	await shot("n_walk")
	print("  ", "ok  " if G.player.global_position.distance_to(a) > 2.0 else "FAIL", " идёт от пальца: ", G.player.global_position.distance_to(a), " бег ", G.player.want_run)
	print("  ", "ok  " if absf(G.player.yaw - y) > 0.5 else "FAIL", " поворот вторым пальцем: ", G.player.yaw - y)
	finger(Vector2(1000, 300), false, 1)
	finger(Vector2(170, 480), false, 0)
	await sec(0.3)
	print("  ", "ok  " if G.player.stick == Vector2.ZERO else "FAIL", " отпустил - стоит")
	var m := G.hud.pad._jump_at()
	finger(m, true, 0)
	await sec(0.12)
	print("  ", "ok  " if G.player.velocity.y > 1.0 else "FAIL", " прыжок кнопкой ", G.player.velocity.y)
	finger(m, false, 0)
	await sec(0.8)
	finger(G.hud.pad._bag_at(), true, 0)
	await sec(0.1)
	finger(G.hud.pad._bag_at(), false, 0)
	await sec(0.4)
	print("  ", "ok  " if G.hud.name_open == "bag" else "FAIL", " рюкзак открыт: ", G.hud.name_open)
	# Перетащить палку пальцем в первую ячейку пояса.
	G.player.bag.gain({"id": "stick", "n": 4})
	await sec(0.2)
	var sl: Array[Slot] = (G.hud.screen as BagMenu)._slots
	var from: Slot = null
	var to: Slot = null
	for q in sl:
		if not q.st().is_empty() and q.st().id == "stick":
			from = q
		elif to == null and q.st().is_empty() and not q.allow.is_valid():
			to = q
	var p0 := from.get_global_rect().get_center()
	var p1 := to.get_global_rect().get_center()
	finger(p0, true)
	await get_tree().process_frame
	for i in 12:
		drag(p0.lerp(p1, (i + 1) / 12.0), (p1 - p0) / 12.0)
		await get_tree().process_frame
	finger(p1, false)
	await sec(0.2)
	print("  ", "ok  " if not to.st().is_empty() else "FAIL", " вещь перетащена пальцем")
	await tap("Ремесло")
	await tap("Закрыть")
	finger(Vector2(332, 50), true, 0)
	await sec(0.1)
	finger(Vector2(332, 50), false, 0)
	await sec(0.4)
	print("  ", "ok  " if G.hud.name_open == "pause" else "FAIL", " пауза: ", G.hud.name_open)
	await tap("Сохранить и выйти")
	_worst = 0.0
	await sec(2.5)
	lag("вышли из мира")
	await till(func() -> bool: return not G.tree.root.find_children("*", "Game", true, false).size() > 0, 60.0)
	lag("мир за меню разобран")
	await shot("n_back")
	print("  ", "ok  " if G.player == null and find("Продолжить") else "FAIL", " вернулись в меню")
	await tap("Мои миры")
	lag("список миров")
	await shot("n_worlds")
	await tap("Назад")
	await tap("Продолжить")
	var t := 0.0
	while (G.player == null or not G.player.active) and t < 60.0:
		await sec(0.2)
		t += 0.2
	print("  ", "ok  " if G.player and G.player.active else "FAIL", " мир открыт снова")
	await sec(1.0)
	# Снова выйти и удалить мир двумя касаниями подряд: второе приходится на кнопку, что уже спрашивает «Точно?».
	finger(Vector2(332, 50), true, 0)
	await sec(0.1)
	finger(Vector2(332, 50), false, 0)
	await sec(0.4)
	await tap("Сохранить и выйти")
	await till(func() -> bool: return find("Мои миры") != null)
	_worst = 0.0
	await tap("Мои миры")
	var many := Saver.worlds().size()
	await tap("Удалить")
	var sure := find("Точно?") != null
	await tap("Точно?")
	print("  ", "ok  " if sure and Saver.worlds().size() == many - 1 else "FAIL", " мир удалён со второго касания: было %d, стало %d" % [many, Saver.worlds().size()])
	lag("удалили мир")
	await till(func() -> bool: return not G.tree.root.find_children("*", "Game", true, false).size() > 0, 60.0)
	G.bye()
