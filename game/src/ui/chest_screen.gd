class_name ChestScreen
extends Control
## Слева вместилище (сундук, тюк, бочонок, запас отряда), справа пояс и рюкзак. Касание перекладывает: стопку, половину или по одной.

static var by := 0  # 0 - стопку, 1 - половину, 2 - по одной

var keep: Keep
var _slots: Array[Slot] = []  # сперва ячейки вместилища, потом рюкзак
var _cells := 0
var _note: Label
var _by: Array[Button] = []


func _ready() -> void:
	G.snd.ui("rummage", -10.0)
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(c)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	c.add_child(h)
	var b := G.player.bag
	_cells = keep.cells()
	for side in 2:
		var p := PanelContainer.new()
		h.add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 10)
		p.add_child(v)
		var top := HBoxContainer.new()
		v.add_child(top)
		var names := VBoxContainer.new()
		names.add_theme_constant_override("separation", -2)
		names.size_flags_horizontal = SIZE_EXPAND_FILL
		top.add_child(names)
		names.add_child(Kit.label(keep.title() if side == 0 else Lang.t("Рюкзак"), 20, Kit.IV, true))
		var l := Kit.label("", 16, Color(Kit.IV, 0.8))
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		names.add_child(l)
		if side == 0:
			_note = l
		else:
			l.text = Lang.t("Верхний ряд - пояс")
		var q := Kit.button((Lang.t("Стащить всё") if keep.foreign() else Lang.t("Забрать всё")) if side == 0 else Lang.t("Закрыть"), _take_all if side == 0 else G.hud.close, side == 1)
		q.custom_minimum_size = Vector2(130, 44)
		top.add_child(q)
		var g := GridContainer.new()
		g.columns = 6
		g.add_theme_constant_override("h_separation", 8)
		g.add_theme_constant_override("v_separation", 8)
		if side == 0 and _cells > 24:
			var s := ScrollContainer.new()
			s.custom_minimum_size = Vector2(6 * 92, 4 * 92 - 8)
			s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			s.add_child(g)
			v.add_child(s)
		else:
			v.add_child(g)
		for i in _cells if side == 0 else Bag.SIZE:
			var s: Slot
			if side == 0:
				s = Slot.make(func() -> Dictionary: return _at(i), func(x: Dictionary) -> void: keep.replace(i, x), 84)
				s.allow = func(x: Dictionary) -> bool: return keep.refuse(x) == ""
			else:
				s = Slot.make(func() -> Dictionary: return b.slots[i], func(x: Dictionary) -> void: b.slots[i] = x, 84)
				s.mark = i < Bag.BELT
			s.tapped.connect(_move.bind(side))
			_slots.append(s)
			g.add_child(s)
		var low := HBoxContainer.new()
		low.add_theme_constant_override("separation", 8)
		v.add_child(low)
		if side == 0:
			for i in 3:
				var t := Kit.button([Lang.t("Стопку"), Lang.t("Половину"), Lang.t("По одной")][i], _how.bind(i), i == by)
				t.custom_minimum_size = Vector2(0, 44)
				t.size_flags_horizontal = SIZE_EXPAND_FILL
				_by.append(t)
				low.add_child(t)
		else:
			for s: Array in Cargo.SORTS:
				var t := Kit.button(Lang.t("Сложить: %s") % Lang.low(s[0]) if s == Cargo.SORTS[0] else s[0], _fill.bind(s[1]))
				t.custom_minimum_size = Vector2(0, 44)
				t.size_flags_horizontal = SIZE_EXPAND_FILL
				low.add_child(t)
	_tell()


func _at(i: int) -> Dictionary:
	var a := keep.list()
	return a[i] if i < a.size() else {}


func _tell() -> void:
	_note.text = keep.note()


func _how(i: int) -> void:
	by = i
	for k in _by.size():
		Kit.mark(_by[k], k == i)


func _part(n: int) -> int:
	return [n, ceili(n * 0.5), 1][by]


func _move(s: Slot, side: int) -> void:
	var st := s.st()
	if st.is_empty():
		return
	if side == 0:
		_out(_slots.find(s), _part(int(st.get("n", 1))), true)
	else:
		_in(s, _part(int(st.get("n", 1))), true)
	G.snd.ui("take", -10.0)
	G.player.bag.touch()
	_tell()


## Из рюкзака внутрь.
func _in(s: Slot, n: int, say: bool) -> int:
	var st := s.st()
	var why := keep.refuse(st)
	if why != "":
		if say:
			G.say(why, "bad")
		return 0
	var c := st.duplicate(true)
	c.n = n
	var left := keep.put(c)
	var went := n - left
	st.n = int(st.get("n", 1)) - went
	if int(st.n) <= 0:
		s.set_st.call({})
	if left > 0 and say:
		G.say(Lang.t("Больше не влезает"), "bad")
	return went


var _sure := 0  # когда предупредили, что это чужое


## Чужое общее: первое касание только предупреждает.
func _warn() -> bool:
	if not keep.foreign():
		return false
	var now := Time.get_ticks_msec()
	if _sure > 0 and now - _sure < 20000:
		_sure = now
		return false
	_sure = now
	G.say(Lang.t("Это общее, не твоё. Возьмёшь - это кража. Нажми ещё раз, если решился"), "bad")
	return true


## Изнутри в рюкзак. Сколько не унести, остаётся на месте.
func _out(i: int, n: int, say: bool) -> int:
	var st := _at(i)
	if st.is_empty() or say and _warn():
		return 0
	var b := G.player.bag
	var one := Items.weight(st) / maxf(float(st.get("n", 1)), 1.0)
	var k := mini(n, b.room_for(st))
	var light := mini(k, int(maxf(0.0, Bag.LIMIT - b.weight()) / maxf(one, 0.001)))
	if light <= 0:
		if say:
			G.say(Lang.t("Рюкзак полон") if k <= 0 else Lang.t("Слишком тяжело: выложи что-нибудь"), "bad")
		return 0
	b.gain(keep.take(i, light), keep.at())
	return light


func _take_all() -> void:
	if _warn():
		return
	var i := 0
	var got := 0
	while i < _cells and i < 400:
		var was := _at(i)
		var n := int(was.get("n", 1))
		if was.is_empty():
			i += 1
			continue
		var went := _out(i, n, false)
		got += went
		if went < n or _at(i) == was:
			i += 1
	if got == 0 and not keep.list().all(func(q: Dictionary) -> bool: return q.is_empty()):
		G.say(Lang.t("Рюкзак полон"), "bad")
	G.snd.ui("take", -8.0)
	_tell()


## Всё такого рода из рюкзака внутрь. То, что на поясе, под рукой не просто так: его кладут касанием.
func _fill(sorts: Array) -> void:
	var n := 0
	var why := ""
	for i in range(Bag.BELT, Bag.SIZE):
		var s := _slots[_cells + i]
		var st := s.st()
		if st.is_empty() or not Items.get_def(st.id).c in sorts or Cargo.is_cargo(st.id):
			continue
		if keep.refuse(st) != "":
			why = keep.refuse(st)
			continue
		n += _in(s, int(st.get("n", 1)), false)
	G.say(Lang.t("Уложено: %d") % n if n > 0 else why if why != "" else Lang.t("В рюкзаке такого нет"), "ok" if n > 0 else "bad")
	G.snd.ui("take", -8.0)
	G.player.bag.touch()
	_tell()


func _process(_dt: float) -> void:
	for s in _slots:
		s.queue_redraw()


func _exit_tree() -> void:
	keep.close()
