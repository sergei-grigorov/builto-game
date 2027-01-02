extends RefCounted
## Прокрутка окон пальцем: с чего бы ни начал - с кнопки, строки, ячейки, бегунка, - список едет, а нажатия не случается; простое касание
## по-прежнему нажимает. Каждое окно со списком проходят целиком: по одному месту каждого вида. s - свой список, w - окна игры.

var T: Node
var seen := 0
var bad: Array[String] = []


func run(t: Node, seed_v: int) -> void:
	T = t
	await t.begin(seed_v)
	G.opt.tips = false
	G.sky.set_weather("clear", 9.0)
	G.sky.time = 3.42
	var a := OS.get_cmdline_user_args()
	var only: String = a[3] if a.size() > 3 else "sw"
	if only.contains("s"):
		await _own()
	if only.contains("w"):
		await _windows()


func _mouse(p: Vector2, kind: int, rel := Vector2.ZERO) -> void:
	var v := T.get_viewport()
	var x := v.get_final_transform()
	var e: InputEventMouse
	if kind == 1:
		var m := InputEventMouseMotion.new()
		m.relative = x.basis_xform(rel)
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		e = m
	else:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = kind == 0
		e = b
	e.position = x * p
	e.global_position = e.position
	v.push_input(e)


func _swipe(from: Vector2, by: Vector2, hold := 0.0) -> void:
	_mouse(from, 0)
	await T.get_tree().process_frame
	if hold > 0.0:
		await T.sec(hold)
	for i in 10:
		_mouse(from + by * (i + 1) / 10.0, 1, by / 10.0)
		await T.get_tree().process_frame
	_mouse(from + by, 2)
	await T.get_tree().process_frame


func _tap(p: Vector2) -> void:
	_mouse(p, 0)
	await T.get_tree().process_frame
	_mouse(p + Vector2(3, 5), 1, Vector2(3, 5))
	await T.get_tree().process_frame
	_mouse(p + Vector2(3, 5), 2)
	await T.get_tree().process_frame


## Список из всего, что бывает: кнопка, выключенная кнопка, ячейка с вещью, плитка рецепта, бегунок, карточка с кнопкой внутри.
func _own() -> void:
	var back := Control.new()
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.theme = Kit.theme()
	G.hud.add_child(back)
	var r := Kit.scroll()
	r.position = Vector2(400, 100)
	r.size = Vector2(500, 400)
	back.add_child(r)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(v)
	var hits := {}
	var hit := func(k: String) -> void: hits[k] = int(hits.get(k, 0)) + 1
	var b := Kit.button("Кнопка", hit.bind("кнопка"))
	var off := Kit.button("Выключена", hit.bind("выключенная"))
	off.disabled = true
	var thing := {"id": "stone", "n": 3}
	var s := Slot.make(func() -> Dictionary: return thing, func(_x: Dictionary) -> void: pass, 84)
	s.tapped.connect(func(_q: Slot) -> void: hit.call("ячейка"))
	var c := RecipeCell.new()
	c.recipe = {"out": "rope", "n": 1}
	c.custom_minimum_size = Vector2(90, 100)
	c.tapped.connect(func(_q: Dictionary) -> void: hit.call("рецепт"))
	var h := HSlider.new()
	h.custom_minimum_size = Vector2(0, 50)
	h.max_value = 100
	h.value = 20
	var p := PanelContainer.new()
	var inner := Kit.button("В карточке", hit.bind("карточка"))
	p.add_child(inner)
	for q: Control in [b, off, s, c, h, p]:
		v.add_child(q)
	for i in 14:
		v.add_child(Kit.button("Ещё %d" % i, hit.bind("ещё")))
	await T.sec(0.2)
	T.ok(r.over(), "список длиннее окна")
	var wrong := []
	for q: Control in [b, off, s, c, h, inner]:
		r.scroll_vertical = 0
		await T.get_tree().process_frame
		r.ensure_control_visible(q)
		await T.get_tree().process_frame
		var was := r.scroll_vertical
		await _swipe(q.get_global_rect().get_center(), Vector2(4, -130))
		if r.scroll_vertical < was + 60:
			wrong.append("%s: %d -> %d" % [q.get_class(), was, r.scroll_vertical])
		await T.sec(0.5)
	T.ok(wrong.is_empty() and hits.is_empty(), "список едет с чего ни начни, лишних нажатий нет: %s %s" % [wrong, hits])
	T.ok(is_equal_approx(h.value, 20.0) and h.editable, "бегунок остался где был: %.0f" % h.value)
	r.scroll_vertical = 0
	await T.sec(0.3)
	await _swipe(h.get_global_rect().get_center(), Vector2(120, 6))
	T.ok(h.value > 60.0 and r.scroll_vertical < 10, "вбок бегунок двигается: %.0f, список %d" % [h.value, r.scroll_vertical])
	for q: Control in [b, off, s, c, inner]:
		r.scroll_vertical = 0
		await T.get_tree().process_frame
		r.ensure_control_visible(q)
		await T.get_tree().process_frame
		await _tap(q.get_global_rect().get_center())
	T.ok(hits == {"кнопка": 1, "ячейка": 1, "рецепт": 1, "карточка": 1}, "касание нажимает: %s" % hits)
	r.scroll_vertical = 0
	await T.get_tree().process_frame
	var at := s.get_global_rect().get_center()
	for q: Array in [[Vector2(80, 10), 0.0, true, "вбок"], [Vector2(6, -60), 0.4, true, "подержал"], [Vector2(6, -60), 0.0, false, "сразу вверх"]]:
		r.scroll_vertical = 0
		await T.sec(0.3)
		_mouse(at, 0)
		await T.sec(maxf(0.02, q[1]))
		for i in 6:
			_mouse(at + (q[0] as Vector2) * (i + 1) / 6.0, 1, (q[0] as Vector2) / 6.0)
			await T.get_tree().process_frame
		T.ok(T.get_viewport().gui_is_dragging() == q[2], "ячейку повели %s: вещь %s" % [q[3], "в руке" if T.get_viewport().gui_is_dragging() else "на месте"])
		_mouse(at + q[0], 2)
		await T.get_tree().process_frame
	back.queue_free()


func _windows() -> void:
	var Y: RefCounted = load("res://tests/run_yard.gd").new()
	var s := G.folk.squad
	var at: Vector3 = await Y._flat(T)
	await T.put(at + Vector3(0, 0.4, 0))
	load("res://tests/run_shipyard.gd").new()._hire(s, 9, at)
	s.depot = at + Vector3(5, 0, 5)
	for id: String in ["log", "plank", "stone", "meat", "bread", "rope", "cloth", "nails", "fiber", "stick", "hide", "ingot_iron", "flint", "berries"]:
		s.store[id] = 40
		T.give(id, 6)
	await T.sec(2.0)
	var v: Dictionary = {}
	for q in G.folk.around(G.player.global_position, 3):
		if v.is_empty() or not (q.get("shops", []) as Array).is_empty() and (v.get("shops", []) as Array).is_empty():
			v = q
	var M := G.folk.elder
	v.rep = 40
	M.join(v)
	M.me.head = true
	for i in 12:
		M.note("достроили погреб %d" % i, "ok")
		M.feel("люди голодают %d" % i, -2.0)
	v.stock.merge({"log": 34, "block": 60, "rope": 12, "honey": 5, "hide": 9, "bread": 14, "cloth": 6, "plank": 40, "nails": 90, "stone": 50, "clay": 9, "meat": 4, "salt": 3, "fiber": 20, "wool": 5, "milk": 3}, true)
	var q0 := s.person(s.mates[0])
	var list: Array = [["bag", null], ["craft", null], ["craft", "workbench"], ["guide", null], ["pause", null], ["squad", null], ["squad", q0], ["order", {"s": s, "who": [q0]}], ["dress", {"s": s}],
		["kinds", {"n": 4, "opt": {"n": "", "st": {"id": "keel", "l": 15.0}, "about": "", "items": [], "no": ""}}], ["kinds", s], ["talk", q0]]
	for k: String in VillageScreen.PAGES:
		list.append(["village", [v, k]])
	for i in (v.get("shops", []) as Array).size():
		list.append(["shop", [v, i]])
	for e: Array in list:
		G.hud.open(e[0], e[1])
		await T.sec(0.7)
		if G.hud.screen == null:
			print("    окно %s не открылось" % e[0])
			continue
		await _all("%s %s" % [e[0], e[1] if e[1] is String else e[1][1] if e[1] is Array else ""], e)
	G.hud.close()
	T.ok(seen > 30, "пройдено мест: %d" % seen)
	T.ok(bad.is_empty(), "везде листается и ничего не нажимается: %s" % "; ".join(bad.slice(0, 14)))


## Каждый список окна: по месту каждого вида, на что можно положить палец.
func _all(what: String, e: Array) -> void:
	var n := 0
	for k in G.hud.screen.find_children("*", "ScrollContainer", true, false).size():
		var kinds := {}
		for turn in 14:
			var all := G.hud.screen.find_children("*", "ScrollContainer", true, false)
			if k >= all.size():
				break
			if not all[k] is Roll:
				bad.append("%s: список не Roll" % what)
				break
			var r := all[k] as Roll
			if not r.is_visible_in_tree() or not r.over():
				break
			r.scroll_vertical = 0
			await T.get_tree().process_frame
			await T.get_tree().process_frame
			var box := r.get_global_rect()
			var on: Control = null
			for q: Control in r.find_children("*", "Control", true, false):
				var id := "%s %s %s" % [q.get_class(), (q.get_script() as Script).resource_path.get_file() if q.get_script() else "", q.get_parent().get_class()]
				if q.is_visible_in_tree() and q.size.x > 8 and q.size.y > 8 and q.mouse_filter != Control.MOUSE_FILTER_IGNORE and not kinds.has(id) and not q is ScrollBar and box.has_point(q.get_global_rect().get_center()):
					kinds[id] = true
					on = q
					break
			if on == null:
				break
			n += 1
			seen += 1
			var from := on.get_global_rect().get_center()
			var far := minf(120.0, r.get_v_scroll_bar().max_value - r.get_v_scroll_bar().page)
			var scr := G.hud.screen
			var tag: String = kinds.keys()[-1]
			await _swipe(from, Vector2(3, -far - 20.0))
			if G.hud.screen != scr or not is_instance_valid(r):
				bad.append("%s, %s: нажалось" % [what, tag])
				G.hud.open(e[0], e[1])
				await T.sec(0.5)
			elif r.scroll_vertical < far * 0.4:
				bad.append("%s, %s: проехало %d из %d" % [what, tag, r.scroll_vertical, far])
			await T.sec(0.25)
	print("    %s: мест %d" % [what, n])
