class_name SquadScreen
extends Control
## Приказы отряду: слева люди, справа поручения. На судне вместо поручений - должности.

var who: Person
var _m: Dictionary
var _all := false
var _box: VBoxContainer
var _men: VBoxContainer
var _note: Label


func _ready() -> void:
	_m = (who.brain as Mate).m
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(c)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(1040, 560)
	c.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	top.add_child(Kit.label("Отряд", 24, Kit.IV, true))
	top.add_child(Kit.spacer())
	var x := Kit.button("Закрыть", G.hud.close, true)
	x.custom_minimum_size = Vector2(120, 42)
	top.add_child(x)
	_note = Kit.wrap("", 15, Color(Kit.IV, 0.8))
	v.add_child(_note)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 18)
	h.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(h)
	_men = VBoxContainer.new()
	_men.custom_minimum_size = Vector2(330, 0)
	_men.add_theme_constant_override("separation", 6)
	h.add_child(_men)
	var sc := Kit.scroll()
	sc.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(sc)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 8)
	sc.add_child(_box)
	_show()


func _show() -> void:
	var s := G.folk.squad
	_note.text = s.note()
	Kit.clear(_men)
	Kit.clear(_box)
	var all := Kit.button("Весь отряд", func() -> void:
		_all = true
		_show(), _all)
	_men.add_child(all)
	for m: Dictionary in s.mates:
		var b := Kit.button("%s: %s" % [m.name, Squad.ROLES[m.role] if m.role != "" else str(Squad.JOBS.get(m.job, ""))], func() -> void:
			_all = false
			_m = m
			_show(), not _all and m == _m)
		b.add_theme_font_size_override("font_size", 15)
		_men.add_child(b)
	var ship := G.player.deck if G.player.deck else G.player.vehicle
	if ship == null:
		for n: Node in G.game.vehicles.get_children():
			if n is Vehicle and not (n as Vehicle).lost and (n as Vehicle)._len > 5.0 and (n as Vehicle).global_position.distance_to(G.player.global_position) < (n as Vehicle)._len * 0.5 + 6.0:
				ship = n
	_row("Идти", [["За мной", func() -> void: _order("follow")], ["Ждать здесь", func() -> void: _order("stay")], ["Охранять", func() -> void: _order("guard")]])
	_row("Добывать", [["Брёвна", func() -> void: _order("log")], ["Доски", func() -> void: _order("plank")], ["Камень", func() -> void: _order("stone")]])
	_row("Собирать", [["Еду", func() -> void: _order("food")], ["Волокно", func() -> void: _order("fiber")], ["Всё в запас", func() -> void: _order("stock")]])
	_row("Лес", [["Сажать лес", func() -> void: _order("plant")]])
	_row("Строить", [["Дом здесь", func() -> void: _lay(s.lay_house(), "house")], ["Киль 9 м", func() -> void: _lay(s.lay_keel(9.0), "keel")], ["Киль 14 м", func() -> void: _lay(s.lay_keel(14.0), "keel")]])
	_row("Корпус", [["Шпангоуты", func() -> void: _order("ribs")], ["Обшивка", func() -> void: _order("skin")], ["Палуба", func() -> void: _order("deck")]])
	if ship:
		_row("Должность", [["Рулевой", _role.bind("helm", ship)], ["Матрос", _role.bind("sail", ship)], ["Кок", _role.bind("cook", ship)]])
		_row("", [["Стрелок", _role.bind("guard", ship)], ["Артиллерист", _role.bind("gun", ship)], ["Снять с поста", _role.bind("", ship)]])
		_row("Ход", [["Полный вперёд" if not s.go else "Стоп", func() -> void:
			s.go = not s.go
			s.course = _aim_yaw()
			_say("Идём, куда ты смотришь" if s.go else "Убираем паруса")], ["Курс по взгляду", func() -> void:
			s.course = _aim_yaw()
			_say("Новый курс принят")], ["Огонь!", _fire]])
	_row("Прочее", [["Забрать запас", _take], ["Отдать рюкзак в запас", _give], ["Отпустить домой", func() -> void:
		var q := s.person(_m)
		if q:
			s.dismiss(q)
		G.hud.close()]])


func _row(name: String, list: Array) -> void:
	if name != "":
		_box.add_child(Kit.label(name, 15, Color(Kit.IV, 0.75), true))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	_box.add_child(h)
	for q: Array in list:
		var b := Kit.button(q[0], q[1])
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(190, 46)
		b.add_theme_font_size_override("font_size", 15)
		h.add_child(b)


static func _aim_yaw() -> float:
	return G.player.yaw


func _order(job: String) -> void:
	G.folk.squad.order(_m, job, _all)
	_say("%s: %s" % ["Отряд" if _all else str(_m.name), Squad.JOBS[job]])


func _lay(bad: String, job: String) -> void:
	if bad != "":
		_say(bad, "bad")
		return
	_order(job)


func _role(role: String, v: Vehicle) -> void:
	var s := G.folk.squad
	for m: Dictionary in s.mates if _all else [_m]:
		s.set_role(m, role, v)
	_say("%s: %s" % ["Отряд" if _all else str(_m.name), Squad.ROLES[role]])


func _fire() -> void:
	for m: Dictionary in G.folk.squad.mates:
		var q := G.folk.squad.person(m)
		if q and m.role == "gun" and is_instance_valid((q.brain as Mate).ship):
			var n := (q.brain as Mate).fire_all()
			_say("Залп: %d" % n if n > 0 else "С этого борта заряженных пушек нет", "" if n > 0 else "bad")
			return
	_say("Нет артиллериста", "bad")


func _take() -> void:
	var s := G.folk.squad
	for id: String in s.store.keys():
		var n := s.count(id)
		if n > 0 and Items.has(id):
			var k := mini(n, G.player.bag.room_for({"id": id, "n": 1}))
			var w := Items.weight({"id": id, "n": 1})
			k = mini(k, int(maxf(0.0, Bag.LIMIT - 4.0 - G.player.bag.weight()) / maxf(w, 0.01)))
			if k > 0:
				G.player.bag.gain({"id": id, "n": k})
				s.store[id] = n - k
	_say("Забрал, сколько поместилось")


func _give() -> void:
	var s := G.folk.squad
	var b := G.player.bag
	for i in range(Bag.BELT, Bag.SIZE):
		var q := b.slots[i]
		if not q.is_empty() and Items.get_def(q.id).c in ["raw", "food", "build"] and not q.has("l"):
			s.add(q.id, int(q.n))
			b.slots[i] = {}
	b.touch()
	_say("Сырьё и еда из рюкзака теперь в запасе отряда")


func _say(text: String, kind := "ok") -> void:
	G.say(text, kind)
	G.hud.close()


func _process(_dt: float) -> void:
	if not is_instance_valid(who) or not who.brain is Mate:
		G.hud.close()
