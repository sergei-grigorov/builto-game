class_name ChestScreen
extends Control
## Сундук: слева его ячейки, справа рюкзак. Касание перекладывает стопку целиком.

const N := 24
var piece: Build.Piece
var _slots: Array[Slot] = []
var _had := 0  # сколько лежало, когда открыли


func _items() -> Array:
	var a: Array = piece.data.items
	while a.size() < N:
		a.append({})
	return a


func _ready() -> void:
	G.snd.ui("rummage", -10.0)
	_had = _sum(piece.data.items)
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(c)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	c.add_child(h)
	var b := G.player.bag
	for side in 2:
		var p := PanelContainer.new()
		h.add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 10)
		p.add_child(v)
		var top := HBoxContainer.new()
		v.add_child(top)
		top.add_child(Kit.label(Items.title(piece.item) if side == 0 else Lang.t("Рюкзак"), 20, Kit.IV, true))
		top.add_child(Kit.spacer())
		var q := Kit.button(Lang.t("Забрать всё") if side == 0 else Lang.t("Закрыть"), _take_all if side == 0 else G.hud.close, side == 1)
		q.custom_minimum_size = Vector2(130, 44)
		top.add_child(q)
		var g := GridContainer.new()
		g.columns = 6
		g.add_theme_constant_override("h_separation", 8)
		g.add_theme_constant_override("v_separation", 8)
		v.add_child(g)
		for i in N:
			var s := Slot.make(func() -> Dictionary: return _items()[i], func(x: Dictionary) -> void: _items()[i] = x, 84) if side == 0 else Slot.make(func() -> Dictionary: return b.slots[i], func(x: Dictionary) -> void: b.slots[i] = x, 84)
			s.mark = side == 1 and i < Bag.BELT
			s.tapped.connect(_move.bind(side))
			_slots.append(s)
			g.add_child(s)


func _move(s: Slot, side: int) -> void:
	var st := s.st()
	if st.is_empty():
		return
	var to: Array = G.player.bag.slots if side == 0 else _items()
	for pass_i in 2:
		for i in to.size():
			if int(st.n) <= 0:
				break
			var q: Dictionary = to[i]
			if pass_i == 0 and not q.is_empty() and Bag.same(q, st) and Bag.limit_of(st) > 1:
				st.n = Bag.merge(q, st)
			elif pass_i == 1 and q.is_empty():
				to[i] = st.duplicate()
				st.n = 0
	if int(st.n) <= 0:
		s.set_st.call({})
	G.snd.ui("take", -10.0)
	G.player.bag.touch()


func _take_all() -> void:
	for i in N:
		_move(_slots[i], 0)


func _process(_dt: float) -> void:
	for s in _slots:
		s.queue_redraw()


static func _sum(a: Array) -> int:
	return a.reduce(func(n: int, q: Dictionary) -> int: return n + int(q.get("n", 1)) if not q.is_empty() else n, 0)


func _exit_tree() -> void:
	var a: Array = piece.data.items
	if piece.folk > 0 and _sum(a) < _had:
		G.folk.gossip.spoil(piece.xf.origin, "steal", clampi(2 + (_had - _sum(a)) / 3, 3, 10))
	while not a.is_empty() and (a[-1] as Dictionary).is_empty():
		a.pop_back()
