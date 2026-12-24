class_name BagMenu
extends Control
## Рюкзак, ремесло, карта и подсказки - одно окно с вкладками.

static var TABS: Dictionary = Lang.deep({"bag": "Рюкзак", "craft": "Ремесло", "map": "Карта", "guide": "Как это делать"})
static var PLACE: Dictionary = Lang.deep({"": "В руках", "workbench": "Верстак", "loom": "Ткацкий станок", "rack": "Сушильня", "quern": "Жернова", "anvil": "Наковальня", "fire": "Огонь"})

var tab := "bag"
var station := ""
var _body: Control
var _tabs: HBoxContainer
var _sel: Slot = null
var _info: VBoxContainer
var _slots: Array[Slot] = []
var _recipe: Dictionary = {}
var _group := ""
var _list: GridContainer
var _busy := 0.0
var _busy_max := 0.0
var _bar: ProgressBar
var _go: Button
var _map: MapView
var _stats: Control


func _ready() -> void:
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for s: String in ["left", "right"]:
		m.add_theme_constant_override("margin_" + s, 56)
	m.add_theme_constant_override("margin_top", 18)
	m.add_theme_constant_override("margin_bottom", 18)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	m.add_child(v)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 8)
	v.add_child(_tabs)
	_body = Control.new()
	_body.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(_body)
	_show(tab)


func _show(t: String) -> void:
	tab = t
	_recipe = {}
	_busy = 0.0
	Kit.clear(_tabs)
	for k: String in TABS:
		if k == "map" and not _has_map():
			continue
		var b := Kit.button(TABS[k] if k != "craft" or station == "" else PLACE[station], _show.bind(k), k == t)
		b.custom_minimum_size = Vector2(150, 48)
		_tabs.add_child(b)
	_tabs.add_child(Kit.spacer())
	var x := Kit.button(Lang.t("Закрыть"), G.hud.close)
	x.custom_minimum_size = Vector2(130, 48)
	_tabs.add_child(x)
	Kit.clear(_body)
	_slots.clear()
	_sel = null
	match t:
		"bag":
			_bag()
		"craft":
			_craft()
		"map":
			_map = MapView.new()
			_map.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
			_body.add_child(_map)
		"guide":
			_guide()


static func _has_map() -> bool:
	return true


func _panel(l: float, r: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.anchor_left = l
	p.anchor_right = r
	p.anchor_bottom = 1.0
	p.offset_left = 6 if l > 0.0 else 0
	p.offset_right = -6 if r < 1.0 else 0
	_body.add_child(p)
	return p


# --- рюкзак


func _bag() -> void:
	var b := G.player.bag
	var p := _panel(0.0, 0.235)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(Kit.label(Lang.t("На себе"), 18, Kit.IV, true))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	v.add_child(h)
	for q: Array in [["head", Lang.t("Голова"), "hat"], ["body", Lang.t("Тело"), "shirt"], ["feet", Lang.t("Ноги"), "boots"]]:
		var k: String = q[0]
		var s := Slot.make(func() -> Dictionary: return b.wear[k], func(x: Dictionary) -> void: b.wear[k] = x, 80)
		s.allow = func(x: Dictionary) -> bool: return x.is_empty() or Items.get_def(x.id).get("wear", {}).get("slot", "") == k
		s.hint = q[1]
		s.ghost = q[2]
		_wire(s)
		h.add_child(s)
	_stats = StatsView.new()
	_stats.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(_stats)
	var mid := _panel(0.235, 0.70)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 8)
	mid.add_child(mv)
	var top := HBoxContainer.new()
	mv.add_child(top)
	top.add_child(Kit.label(Lang.t("Карманы"), 18, Kit.IV, true))
	top.add_child(Kit.spacer())
	var sort := Kit.button(Lang.t("Разложить"), _sort)
	sort.custom_minimum_size = Vector2(120, 40)
	top.add_child(sort)
	var g := GridContainer.new()
	g.columns = 6
	g.add_theme_constant_override("h_separation", 9)
	g.add_theme_constant_override("v_separation", 9)
	mv.add_child(g)
	for i in range(Bag.BELT, Bag.SIZE):
		g.add_child(_cell(i))
	mv.add_child(Kit.label(Lang.t("Пояс и левая рука"), 15, Color(Kit.IV, 0.7), true))
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 9)
	mv.add_child(bh)
	for i in Bag.BELT:
		var s := _cell(i)
		s.mark = true
		bh.add_child(s)
	var l := Slot.make(func() -> Dictionary: return b.left, func(x: Dictionary) -> void: b.left = x, 80)
	l.mark = true
	l.ghost = "@hand"
	_wire(l)
	bh.add_child(l)
	var r := _panel(0.70, 1.0)
	_info = VBoxContainer.new()
	_info.add_theme_constant_override("separation", 8)
	r.add_child(_info)
	_describe()


func _cell(i: int) -> Slot:
	var b := G.player.bag
	var s := Slot.make(func() -> Dictionary: return b.slots[i], func(x: Dictionary) -> void: b.slots[i] = x, 80)
	_wire(s)
	return s


func _wire(s: Slot) -> void:
	_slots.append(s)
	s.tapped.connect(_tap)


func _tap(s: Slot) -> void:
	# Второе касание другой ячейки переносит выбранное.
	if _sel and _sel != s and not _sel.st().is_empty() and s.st().is_empty() and s._can_drop_data(Vector2.ZERO, _sel):
		Slot.swap(_sel, s)
	if _sel:
		_sel.picked = false
	_sel = s
	s.picked = true
	G.snd.ui("ui", -14.0)
	_describe()


func _sort() -> void:
	var b := G.player.bag
	var all: Array[Dictionary] = []
	for i in range(Bag.BELT, Bag.SIZE):
		var s := b.slots[i]
		if s.is_empty():
			continue
		for q in all:
			if Bag.same(q, s) and int(s.n) > 0:
				s.n = Bag.merge(q, s)
		if int(s.n) > 0:
			all.append(s)
	var ord := ["tool", "gear", "food", "build", "home", "machine", "wear", "raw"]
	all.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		var a := ord.find(Items.get_def(x.id).c)
		var c := ord.find(Items.get_def(y.id).c)
		return a < c if a != c else str(x.id) < str(y.id))
	for i in range(Bag.BELT, Bag.SIZE):
		b.slots[i] = all[i - Bag.BELT] if i - Bag.BELT < all.size() else {}
	b.touch()


func _describe() -> void:
	Kit.clear(_info)
	if _sel == null or _sel.st().is_empty():
		_info.add_child(Kit.label(Lang.t("Вещь"), 18, Kit.IV, true))
		_info.add_child(Kit.wrap(Lang.t("Коснись вещи, чтобы узнать о ней больше. Перетаскивай пальцем: на пояс - чтобы была под рукой, в левую руку - факел или фонарь."), 16, Color(Kit.IV, 0.7)))
		return
	var st := _sel.st()
	var d := Items.get_def(st.id)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	_info.add_child(h)
	var t := TextureRect.new()
	t.texture = G.icon(st.id)
	t.custom_minimum_size = Vector2(96, 96)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	h.add_child(t)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(v)
	var n := Kit.wrap(d.n, 21)
	n.add_theme_font_override("font", Kit.font())
	v.add_child(n)
	v.add_child(Kit.label(Lang.t("%s кг%s") % [G.fmt(Items.weight(st)), Lang.t(" (%d шт.)") % int(st.n) if int(st.n) > 1 else ""], 15, Color(Kit.IV, 0.65)))
	_info.add_child(Kit.wrap(Tips.about(st), 16, Color(Kit.IV, 0.86)))
	_info.add_child(Kit.spacer())
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	_info.add_child(g)
	var b := G.player.bag
	var add := func(text: String, fn: Callable, main := false) -> void:
		var q := Kit.button(text, func() -> void:
			fn.call()
			b.touch()
			_describe(), main)
		q.size_flags_horizontal = SIZE_EXPAND_FILL
		g.add_child(q)
	var sl := _sel
	add.call(Lang.t("В руку"), func() -> void:
		var i := b.sel
		if sl.st() == b.slots[i]:
			return
		var x := b.slots[i]
		b.slots[i] = sl.st()
		sl.set_st.call(x), true)
	if d.has("wear"):
		add.call(Lang.t("Надеть"), func() -> void:
			var k: String = d.wear.slot
			var x: Dictionary = b.wear[k]
			b.wear[k] = sl.st()
			sl.set_st.call(x))
	if int(st.n) > 1:
		add.call(Lang.t("Разделить"), func() -> void:
			for i in Bag.SIZE:
				if b.slots[i].is_empty():
					var x := st.duplicate()
					x.n = int(st.n) / 2
					st.n = int(st.n) - int(x.n)
					b.slots[i] = x
					return)
	add.call(Lang.t("Выбросить") if int(st.n) < 2 else Lang.t("Выбросить всё"), func() -> void:
		sl.set_st.call({})
		var p := G.player
		var f := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
		if d.has("part") and not d.part.get("real", false) and int(st.n) <= 6 or int(st.n) == 1:
			for i in int(st.n):
				var x := st.duplicate()
				x.n = 1
				G.loose.spawn(x, Transform3D(Basis(Vector3.UP, p.yaw), p.global_position + f * 1.3 + Vector3(0, 0.9 + i * 0.35, 0)), f * 1.2)
		else:
			G.loose.drop(st, p.global_position + f * 1.1 + Vector3(0, 1.0, 0), f * 1.6))


func _process(dt: float) -> void:
	for s in _slots:
		s.queue_redraw()
	if _stats and is_instance_valid(_stats):
		_stats.queue_redraw()
	if _busy > 0.0:
		_busy -= dt
		if _bar and is_instance_valid(_bar):
			_bar.value = 1.0 - _busy / _busy_max
		if _busy <= 0.0:
			_finish()


# --- ремесло


func _at_hand() -> Dictionary:
	# Что стоит рядом: верстак, станок, наковальня, огонь.
	var out := {"": true}
	if station != "":
		out[station] = true
	var p := G.player.global_position + Vector3(0, 0.8, 0)
	for id in G.build.structure.near(p, 2.6):
		var q: Build.Piece = G.build.parts.get(id)
		if q and PLACE.has(q.fix):
			out[q.fix] = true
	if G.fires.near_lit(p, 3.0):
		out["fire"] = true
	return out


func _missing(r: Dictionary, near: Dictionary) -> int:
	var n := 0
	for k: String in r.need:
		if G.player.bag.count(k) < int(r.need[k]):
			n += 1
	if r.has("tool") and G.player.bag.tool_of(r.tool).is_empty():
		n += 1
	if not near.has(r.at):
		n += 1
	if r.get("near_fire", false) and not near.has("fire"):
		n += 1
	if r.get("sea", false) and not _sea_water():
		n += 1
	return n


func _sea_water() -> bool:
	for s in G.player.bag.slots:
		if not s.is_empty() and s.id == "bucket_water" and s.get("sea", false):
			return true
	return false


func _craft() -> void:
	var left := _panel(0.0, 0.60)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	left.add_child(v)
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 6)
	h.add_theme_constant_override("v_separation", 6)
	v.add_child(h)
	for q: Array in [["", Lang.t("Всё")], ["tool", Lang.t("Инструмент")], ["build", Lang.t("Стройка")], ["home", Lang.t("Дом")], ["food", Lang.t("Еда")], ["gear", Lang.t("Снаряжение")], ["raw", Lang.t("Сырьё")], ["machine", Lang.t("Техника")]]:
		var b := Kit.button(q[1], func() -> void:
			_group = q[0]
			_show("craft"), _group == q[0])
		b.custom_minimum_size = Vector2(0, 42)
		b.add_theme_font_size_override("font_size", 15)
		h.add_child(b)
	var sc := Kit.scroll()
	v.add_child(sc)
	_list = GridContainer.new()
	_list.columns = 4
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_list.add_theme_constant_override("h_separation", 8)
	_list.add_theme_constant_override("v_separation", 8)
	sc.add_child(_list)
	var r := _panel(0.60, 1.0)
	_info = VBoxContainer.new()
	_info.add_theme_constant_override("separation", 8)
	r.add_child(_info)
	_fill()
	_recipe_info()


func _fill() -> void:
	Kit.clear(_list)
	var near := _at_hand()
	var rows := []
	for r: Dictionary in Recipes.list:
		var d := Items.get_def(r.out)
		var c: String = d.get("c", "raw")
		if c == "wear":
			c = "gear"
		if _group != "" and c != _group:
			continue
		if station != "" and r.at != station and not (station == "workbench" and r.has("bench")) and _group == "":
			continue
		var miss := _missing(r, near)
		var have := false
		for k: String in r.need:
			have = have or G.game.known.has(k)
		if not have and station == "":
			continue
		rows.append([miss, r])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for q: Array in rows:
		var r: Dictionary = q[1]
		var b := RecipeCell.new()
		b.recipe = r
		b.ready_now = q[0] == 0
		b.picked = r == _recipe
		b.custom_minimum_size = Vector2(0, 92)
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.tapped.connect(func(x: Dictionary) -> void:
			if _busy > 0.0:
				return
			_recipe = x
			for c: Node in _list.get_children():
				(c as RecipeCell).picked = (c as RecipeCell).recipe == x
				(c as RecipeCell).queue_redraw()
			_recipe_info())
		_list.add_child(b)
	if rows.is_empty():
		_list.add_child(Kit.label(Lang.t("Пока ничего: собери палки, камни, траву"), 16, Color(Kit.IV, 0.7)))


func _recipe_info() -> void:
	Kit.clear(_info)
	if _recipe.is_empty():
		_info.add_child(Kit.label(Lang.t("Что сделать"), 18, Kit.IV, true))
		_info.add_child(Kit.wrap(Lang.t("Ярким отмечено то, что можно сделать сейчас. Остальное подскажет, чего не хватает. Новые вещи открываются, когда находишь новое сырьё."), 16, Color(Kit.IV, 0.7)))
		return
	var r := _recipe
	var d := Items.get_def(r.out)
	var near := _at_hand()
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	_info.add_child(h)
	var t := TextureRect.new()
	t.texture = G.icon(r.out)
	t.custom_minimum_size = Vector2(84, 84)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	h.add_child(t)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	h.add_child(v)
	var n := Kit.wrap(str(d.n) + (" ×%d" % int(r.n) if int(r.n) > 1 else ""), 21)
	n.add_theme_font_override("font", Kit.font())
	v.add_child(n)
	var place: String = PLACE[r.at]
	if r.has("bench"):
		place = Lang.t("На верстаке, быстро") if near.has("workbench") else Lang.t("В руках. На верстаке втрое быстрее")
	v.add_child(Kit.wrap(Lang.t("%s. Есть: %d") % [place, G.player.bag.count(r.out)], 15, Kit.GREEN if near.has(r.at) else Kit.BAD))
	_info.add_child(Kit.wrap(Tips.about({"id": r.out, "n": 1}), 15, Color(Kit.IV, 0.8)))
	for k: String in r.need:
		var c := G.player.bag.count(k)
		var need := int(r.need[k])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_info.add_child(row)
		var ic := TextureRect.new()
		ic.texture = G.icon(k)
		ic.custom_minimum_size = Vector2(38, 38)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		row.add_child(ic)
		var nm := Kit.label(Items.title(k), 17)
		nm.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(nm)
		row.add_child(Kit.label("%d / %d" % [c, need], 17, Kit.GREEN if c >= need else Kit.BAD, true))
	if r.has("tool"):
		var ok := not G.player.bag.tool_of(r.tool).is_empty()
		_info.add_child(Kit.label(Lang.t("Инструмент: ") + {"axe": Lang.t("топор"), "saw": Lang.t("пила"), "knife": Lang.t("нож"), "pick": Lang.t("кирка"), "hammer": Lang.t("молоток")}.get(r.tool, r.tool), 16, Kit.GREEN if ok else Kit.BAD))
	if r.get("near_fire", false):
		_info.add_child(Kit.label(Lang.t("Рядом с горящим огнём"), 16, Kit.GREEN if near.has("fire") else Kit.BAD))
	if r.get("sea", false):
		_info.add_child(Kit.label(Lang.t("Вода нужна морская"), 16, Kit.GREEN if _sea_water() else Kit.BAD))
	_info.add_child(Kit.spacer())
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.custom_minimum_size = Vector2(0, 8)
	_bar.add_theme_stylebox_override("background", Kit.box(Kit.DARK, 4, 0))
	_bar.add_theme_stylebox_override("fill", Kit.box(Kit.AC, 4, 0))
	_info.add_child(_bar)
	_go = Kit.button(Lang.t("Сделать"), _start, true)
	_go.custom_minimum_size = Vector2(0, 62)
	_go.disabled = _missing(r, near) > 0
	_info.add_child(_go)


func _start() -> void:
	if _busy > 0.0 or _missing(_recipe, _at_hand()) > 0:
		return
	_busy_max = float(_recipe.t) * 0.55
	if _recipe.has("bench") and not _at_hand().has("workbench"):
		_busy_max *= Recipes.BENCH
	_busy = _busy_max
	_go.text = Lang.t("Делаю...")
	var s: String = {"workbench": "saw", "anvil": "anvil1", "loom": "bag", "quern": "rub", "rack": "bag"}.get(_recipe.at, "rub")
	G.snd.ui(s, -6.0)
	if _busy_max > 1.5:
		G.snd.ui(s, -6.0, 1.1)


func _finish() -> void:
	var r := _recipe
	if _missing(r, _at_hand()) > 0:
		_recipe_info()
		return
	var b := G.player.bag
	for k: String in r.need:
		b.take(k, int(r.need[k]))
	if r.has("tool"):
		var t := b.tool_of(r.tool)
		if t.has("d") or Items.get_def(t.id).has("dur"):
			t.d = float(t.get("d", Items.get_def(t.id).dur)) - 2.0
			if t.d <= 0.0:
				t.d = 1.0
	var got := {"id": r.out, "n": int(r.n)}
	if Scrap.mark(r) != "":
		got.of = Scrap.mark(r)  # кирпичная печь и на лом пойдёт кирпичами
	b.gain(got)
	if r.has("back"):
		for k: String in r.back:
			b.gain({"id": k, "n": int(r.back[k])})
	var nd := Items.get_def(r.out)
	if nd.has("part"):
		G.game.taught("make", r.out, G.player.global_position)
	G.player.energy = maxf(0.0, G.player.energy - 1.5)
	G.hud.tips.did("make_" + str(r.out))
	G.snd.ui("ui_ok", -6.0)
	_fill()
	_recipe_info()


# --- справочник


func _guide() -> void:
	var left := _panel(0.0, 0.30)
	var sc := Kit.scroll()
	left.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	sc.add_child(v)
	var r := _panel(0.30, 1.0)
	var rs := Kit.scroll()
	r.add_child(rs)
	var rv := VBoxContainer.new()
	rv.size_flags_horizontal = SIZE_EXPAND_FILL
	rv.add_theme_constant_override("separation", 10)
	rs.add_child(rv)
	for q: Array in Tips.GUIDE:
		var b := Kit.button(q[0], func() -> void:
			Kit.clear(rv)
			rv.add_child(Kit.label(q[0], 24, Kit.IV, true))
			for s: String in q[1]:
				rv.add_child(Kit.wrap(s, 18, Color(Kit.IV, 0.92)))
			rs.scroll_vertical = 0
			G.snd.ui("page", -10.0))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 46)
		b.mouse_filter = MOUSE_FILTER_PASS
		v.add_child(b)
	rv.add_child(Kit.label(Tips.GUIDE[0][0], 24, Kit.IV, true))
	for s: String in Tips.GUIDE[0][1]:
		rv.add_child(Kit.wrap(s, 18, Color(Kit.IV, 0.92)))
