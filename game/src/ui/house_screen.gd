class_name HouseScreen
extends Control
## Заказ дома отряду: вид из каталога (Houses) или простой, стены, крыша, размер, этажи, сколько в ряд. Справа картинка, сколько надо материала и что уже есть, сколько
## людей и времени. Вторая страница - обставить готовый дом.

const LEFT := 700.0
const RIGHT := 540.0

## Полки каталога: [название, виды].
static var SHELVES: Array = Lang.rows([
	{"n": "Срубы и хаты", "ids": ["kurna", "izba", "five", "mezon", "hata", "fisher"]},
	{"n": "Деревня", "ids": ["cottage", "cruck", "cape", "farm", "chalet", "creole"]},
	{"n": "Город", "ids": ["timber", "guild", "dutch", "brick", "burgher", "shop", "master", "rent", "trade"]},
	{"n": "Юг и усадьбы", "ids": ["mud", "terrace", "court", "pile", "longpile", "gallery", "manor"]},
	{"n": "Простые", "ids": ["hut", "barrack", "stone", "flat"]},
])
static var COLOURS: Array = Lang.deep([["f4efe2", "белёный"], ["f2d58c", "охристый"], ["e9b98c", "персиковый"], ["d6ab74", "глиняный"], ["b5523c", "красный"], ["bcd3c4", "зелёный"], ["b9cfd2", "голубой"], ["c9c0ae", "серый"]])
static var LEAVES: Array = Lang.deep([["4f7f7a", "морской"], ["9e3f2e", "красный"], ["3f5f8a", "синий"], ["5f7a48", "зелёный"], ["d9a83a", "жёлтый"], ["f1e6d0", "белый"], ["6e4a30", "бурый"], ["3d4046", "чёрный"]])
var _shelf := -1

static var last: Dictionary = {}  # прошлый заказ: в следующий раз начинают с него

var s: Squad
var o: Dictionary = {}
var fit := false  # страница обстановки
var _house := -1
var _set := 1
var _box: VBoxContainer
var _side: VBoxContainer
var _foot: VBoxContainer  # главная кнопка: всегда на виду
var _view: HouseView
var _room := -1  # какую комнату обставить, -1 - весь дом
var _plan_key := ""
var _parts: Array = []
var _title: Label


## arg: {s - отряд, o - заказ, fit - обставить}.
func setup(arg: Variant) -> void:
	var q: Dictionary = arg if arg is Dictionary else {}
	s = q.get("s", G.folk.squad)
	o = CabinPlan.tidy((q.get("o", last) as Dictionary).duplicate())
	fit = q.get("fit", false)
	if fit:
		_house = s.cabins.fit.adopt(G.player.global_position, G.player.acts.hit.get("position", Vector3.INF))


func _ready() -> void:
	if s == null:
		setup(null)
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(c)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(LEFT + RIGHT + 90.0, 676)
	c.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	v.add_child(top)
	_title = Kit.label("", 24, Kit.IV, true)
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(_title)
	for q: Array in [[Lang.t("Построить"), false], [Lang.t("Обставить"), true]]:
		var b := chip(q[0], func() -> void:
			fit = q[1]
			if fit and _house < 0:
				_house = s.cabins.fit.adopt(G.player.global_position, G.player.acts.hit.get("position", Vector3.INF))
			_show(), 170.0, fit == q[1])
		b.set_meta("fit", q[1])
		top.add_child(b)
	top.add_child(chip(Lang.t("Закрыть"), G.hud.close, 150.0, false))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	h.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(h)
	var sc := Kit.scroll()
	sc.custom_minimum_size = Vector2(LEFT + 14.0, 0)
	h.add_child(sc)
	_box = VBoxContainer.new()
	_box.custom_minimum_size = Vector2(LEFT, 0)
	_box.add_theme_constant_override("separation", 7)
	sc.add_child(_box)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(RIGHT, 0)
	right.size_flags_horizontal = SIZE_FILL
	right.add_theme_constant_override("separation", 8)
	h.add_child(right)
	_view = HouseView.new()
	_view.custom_minimum_size = Vector2(RIGHT, 250)
	right.add_child(_view)
	var rs := Kit.scroll()
	right.add_child(rs)
	_side = VBoxContainer.new()
	_side.custom_minimum_size = Vector2(RIGHT - 14.0, 0)
	_side.size_flags_horizontal = SIZE_EXPAND_FILL
	_side.add_theme_constant_override("separation", 6)
	rs.add_child(_side)
	_foot = VBoxContainer.new()
	right.add_child(_foot)
	_show()


## Кнопка, в которую подпись влезает всегда: длинная идёт в две строки, а не помогло - мельче.
static func chip(text: String, fn: Callable, wide: float, on := false, tall := 52.0) -> Button:
	var b := Kit.button(text, fn, on)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var f := Kit.font()
	var size := 18
	var room := wide - 30.0
	var need := Vector2.ZERO
	while true:
		need = f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, room, size)
		var word := 0.0
		for w in text.split(" "):
			word = maxf(word, f.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
		if size <= 12 or word <= room and need.y <= size * 2.9:
			break
		size -= 6 if size > 12 else 1
		size = maxi(size, 12)
	b.add_theme_font_size_override("font_size", size)
	b.custom_minimum_size = Vector2(wide, maxf(tall, need.y + 18.0))
	return b


func _rows(name: String, list: Array, per := 3) -> void:
	if name != "":
		_box.add_child(Kit.label(name, 18, Color(Kit.IV, 0.85), true))
	var wide := (LEFT - 8.0 * (per - 1)) / per
	var h: HBoxContainer = null
	for i in list.size():
		if i % per == 0:
			h = HBoxContainer.new()
			h.add_theme_constant_override("separation", 8)
			_box.add_child(h)
		var q: Array = list[i]
		var b := chip(q[0], q[1], wide, q.size() > 2 and q[2])
		b.disabled = q.size() > 3 and q[3]
		b.size_flags_vertical = SIZE_FILL
		h.add_child(b)


## Два коротких ряда чисел рядом: экономят высоту.
func _pair(a: String, la: Array, b: String, lb: Array) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 26)
	_box.add_child(h)
	for q: Array in [[a, la], [b, lb]]:
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 7)
		v.size_flags_horizontal = SIZE_EXPAND_FILL
		h.add_child(v)
		var l := Kit.label(q[0], 18, Color(Kit.IV, 0.85), true)
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		v.add_child(l)
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 8)
		v.add_child(r)
		for e: Array in q[1]:
			var c := chip(e[0], e[1], 60.0, e[2])
			c.size_flags_horizontal = SIZE_EXPAND_FILL
			r.add_child(c)


func _pick(key: String, v: Variant) -> void:
	o[key] = v
	if key == "floors" and int(v) > 1 and o.wall == "plank":
		o.wall = "log"
	o = CabinPlan.tidy(o)
	_show()


func _show() -> void:
	Kit.clear(_box)
	Kit.clear(_side)
	Kit.clear(_foot)
	for b: Node in _title.get_parent().get_children():
		if b.has_meta("fit"):
			Kit.mark(b, bool(b.get_meta("fit")) == fit)
	if fit:
		_fit_page()
	else:
		_build_page()


# --- построить


func _build_page() -> void:
	_title.text = Lang.t("Построить дом")
	last = o.duplicate()
	var k := CabinPlan.kind(o.kind)
	if _shelf < 0:
		_shelf = maxi(0, range(SHELVES.size()).filter(func(i: int) -> bool: return o.kind in SHELVES[i].ids).front())
	_rows("", range(SHELVES.size()).map(func(i: int) -> Array: return [SHELVES[i].n, func() -> void:
		_shelf = i
		if not o.kind in SHELVES[i].ids:
			_take(SHELVES[i].ids[0])
		else:
			_show(), i == _shelf]), 5)
	_rows("", (SHELVES[_shelf].ids as Array).map(func(id: String) -> Array: return [CabinPlan.kind(id).n, _take.bind(id), id == o.kind]), 3 if (SHELVES[_shelf].ids as Array).size() > 4 else 4)
	_box.add_child(Kit.wrap(str(k.about), 17, Color(Kit.IV, 0.8)))
	if k.has("book"):
		_colours()
	else:
		_rows(Lang.t("Стены"), (k.walls as Array).map(func(id: String) -> Array: return [CabinPlan.WALLS[id], _pick.bind("wall", id), id == o.wall]), 5 if (k.walls as Array).size() > 3 else 3)
	if (k.roofs as Array).size() > 1:
		_rows(Lang.t("Крыша"), (k.roofs as Array).map(func(id: String) -> Array: return [CabinPlan.ROOFS[id], _pick.bind("roof", id), id == o.roof]), maxi(3, (k.roofs as Array).size()))
	var sizes := []
	for i in 3:
		var q := o.duplicate()
		q.size = i
		sizes.append([Lang.t("%s, мест: %d") % [CabinPlan.SIZES[i], CabinPlan.berths(q)], _pick.bind("size", i), i == int(o.size)])
	_rows(Lang.t("Размер"), sizes)
	var row := range(1, 6).map(func(n: int) -> Array: return [str(n), _pick.bind("n", n), n == int(o.n)])
	if int(k.floors) > int(k.low):
		_pair(Lang.t("Этажей"), range(int(k.low), int(k.floors) + 1).map(func(n: int) -> Array: return [str(n), _pick.bind("floors", n), n == int(o.floors)]), Lang.t("Домов в ряд"), row)
	else:
		_rows(Lang.t("Домов в ряд"), row, 5)
	var more := []
	if CabinPlan.can_porch(o):
		more.append([Lang.t("Крыльцо с навесом"), _pick.bind("porch", not o.porch), o.porch])
	more.append([Lang.t("Погреб сбоку"), _pick.bind("cellar", not o.cellar), o.cellar])
	_rows(Lang.t("Добавить"), more, 2)
	_view.visible = true
	_view.show_house(o)
	var key := HouseView.key_of(o)
	if key != _plan_key:
		_plan_key = key
		_parts = CabinPlan.make(o).parts
	var n := int(o.n)
	var men := maxi(1, (s.only if not s.only.is_empty() else s.mates).size())
	var need := CabinPlan.bill(_parts)
	for id: String in need:
		need[id] = int(need[id]) * n
	_side.add_child(Kit.wrap(Lang.t("Спальных мест: %d. Людей: %d, времени уйдёт около %d мин") % [CabinPlan.berths(o) * n, men, CabinPlan.minutes(_parts, n, need, s.count, men)], 18))
	_needs(need)
	if s.cabins.busy():
		_side.add_child(Kit.wrap(Lang.t("Сейчас строят: %s. Новый дом начнут следом") % s.cabins.note(), 16, Color(Kit.IV, 0.8)))
	var go := chip(Lang.t("Выбрать место"), func() -> void:
		if s.mates.is_empty():
			G.say(Lang.t("Строить некому: набери людей в деревнях"), "bad")
			return
		HouseGhost.begin(s, o)
		G.hud.close(), RIGHT, true, 60.0)
	_foot.add_child(go)


## Другой вид: размер и цвета начинают с книжных.
func _take(id: String) -> void:
	o.kind = id
	for q: String in ["paint", "leaf", "floors", "tone"]:
		o.erase(q)
	if Houses.BOOK.has(id):
		o.size = 1
	o = CabinPlan.tidy(o)
	_show()


## Расцветка целиком и по частям: стены, ставни с дверью.
func _colours() -> void:
	var q: Dictionary = Houses.BOOK[o.kind]
	_rows(Lang.t("Расцветка"), range(4).map(func(i: int) -> Array: return [str(i + 1), func() -> void:
		o.erase("paint")
		o.erase("leaf")
		_pick("tone", i), int(o.get("tone", 0)) == i and not o.has("paint") and not o.has("leaf")]), 4)
	if q.has("tones"):
		_spots(Lang.t("Цвет стен"), COLOURS, "paint")
	if str(q.skin[0]) != "log":
		_spots(Lang.t("Дверь") if q.has("bare") else Lang.t("Ставни и дверь"), LEAVES, "leaf")


func _spots(name: String, list: Array, key: String) -> void:
	_box.add_child(Kit.label(name, 18, Color(Kit.IV, 0.85), true))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	_box.add_child(h)
	for q: Array in list:
		var b := Kit.button("", _pick.bind(key, q[0]), str(o.get(key, "")) == q[0])
		b.custom_minimum_size = Vector2((LEFT - 8.0 * (list.size() - 1)) / list.size(), 48)
		b.tooltip_text = q[1]
		var spot := Panel.new()
		spot.add_theme_stylebox_override("panel", Kit.box(Color(str(q[0])), 7, 0, 2, Kit.BROWN))
		spot.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		for e: Array in [["offset_left", 14.0], ["offset_top", 11.0], ["offset_right", -14.0], ["offset_bottom", -11.0]]:
			spot.set(e[0], e[1])
		spot.mouse_filter = MOUSE_FILTER_IGNORE
		b.add_child(spot)
		h.add_child(b)


## Сырьё: сколько нужно и сколько уже лежит в запасе.
func _needs(need: Dictionary) -> void:
	if need.is_empty():
		return
	_side.add_child(Kit.label(Lang.t("Нужно и уже есть"), 17, Color(Kit.IV, 0.85), true))
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 6)
	_side.add_child(g)
	var ids := need.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return int(need[a]) > int(need[b]))
	for id: String in ids:
		var r := Need.new()
		r.id = id
		r.need = int(need[id])
		r.have = s.count(id)
		r.custom_minimum_size = Vector2((RIGHT - 30.0) * 0.5, 46)
		g.add_child(r)
	if ids.any(func(id: String) -> bool: return s.count(id) < int(need[id])):
		_side.add_child(Kit.wrap(Lang.t("Чего не хватает, отряд добудет сам: сперва возьмёт из запаса и с земли рядом"), 16, Color(Kit.IV, 0.75)))


class Need extends Control:
	var id := ""
	var need := 0
	var have := 0

	func _ready() -> void:
		var l := Kit.label(Items.title(id), 16)
		l.position = Vector2(48, 2)
		l.size = Vector2(custom_minimum_size.x - 150.0, 22)
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		add_child(l)
		var n := Kit.label("%d / %d" % [mini(have, need), need], 16, Kit.GREEN if have >= need else Kit.IV, true)
		n.position = Vector2(custom_minimum_size.x - 100.0, 2)
		n.size = Vector2(98, 22)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		add_child(n)

	func _draw() -> void:
		Kit.icon(self, id, Vector2(22, 22), 40.0)
		Kit.gauge(self, Rect2(48, 30, size.x - 50.0, 10), float(have) / maxf(1.0, need), Kit.GREEN if have >= need else Kit.AC)


# --- обставить


func _fit_page() -> void:
	_title.text = Lang.t("Обставить дом")
	var c := s.cabins
	if _house < 0 or _house >= c.houses.size():
		_view.visible = false
		_box.add_child(Kit.wrap(Lang.t("Дома рядом нет. Подойди к двери или войди внутрь: отряд обставит и свой дом, и тот, что ты построил сам. Нужны пол, крыша и дверь."), 18))
		return
	var own := range(c.houses.size()).filter(func(i: int) -> bool: return c.houses[i].built)
	if own.size() > 1:
		_rows(Lang.t("Какой дом"), own.map(func(i: int) -> Array: return [Lang.t("%s, до него %d м") % [CabinPlan.title(c.houses[i].o), int((c.houses[i].t as Transform3D).origin.distance_to(G.player.global_position))], func() -> void:
			_house = i
			_show(), i == _house]), 2)
	var h: Dictionary = c.houses[_house]
	if not h.built:
		_view.visible = false
		_box.add_child(Kit.wrap(Lang.t("%s ещё строят. Обставлять можно, когда закончат") % CabinPlan.title(h.o), 18))
		return
	var many := (h.rooms as Array).size()
	if many < 2 or _room >= many:
		_room = -1
	if many > 1:
		var pick := [[Lang.t("Все"), func() -> void:
			_room = -1
			_show(), _room < 0]]
		for i in many:
			pick.append([str(i + 1), func() -> void:
				_room = i
				_show(), i == _room])
		_rows(Lang.t("Какая комната"), pick, 6)
	_box.add_child(Kit.label(Lang.t("Что поставить"), 18, Color(Kit.IV, 0.85), true))
	for i in Furnish.SETS.size():
		var q: Dictionary = Furnish.SETS[i]
		_box.add_child(chip(str(q.n), func() -> void:
			_set = i
			_show(), LEFT, i == _set, 58.0))
		_box.add_child(Kit.wrap(str(q.about), 16, Color(Kit.IV, 0.8)))
	if Furnish.SETS[_set].has("style"):
		var one := maxi(0, _room)
		_view.visible = true
		_view.show_room(c.fit.sample(_house, _set, one), h.rooms[one], "%d %d %d %d" % [_house, _set, one, s.mates.size()])
	else:
		_view.visible = h.o.kind != "own"
		if h.o.kind != "own":
			_view.show_house(h.o)
	var list := c.fit.guess(_house, _set, _room)
	var places := 0
	for n in c.fit.share(_house):
		places += n
	_side.add_child(Kit.wrap(Lang.t("Комнат: %d. Людей вместе с тобой: %d, спальных мест будет: %d. Двери и проходы останутся свободны") % [(h.rooms as Array).size(), s.mates.size() + 1, maxi(places, c.spots(h).size())], 18))
	var names: Array[String] = []
	for id: String in list:
		names.append("%s %d" % [Furnish.title_of(id), int(list[id])])
	_side.add_child(Kit.wrap(Lang.t("Сделают: ") + ", ".join(names), 16, Color(Kit.IV, 0.85)))
	_needs(Furnish.price(list))
	_foot.add_child(chip(Lang.t("Обставить"), func() -> void:
		if s.mates.is_empty():
			G.say(Lang.t("Обставлять некому: набери людей в деревнях"), "bad")
			return
		var bad := c.fit.order(_house, _set, _room)
		if bad == "":
			s.order({}, "furnish", true)
			bad = ""
			G.say(Lang.t("%s: мастерим мебель и заносим в дом") % s.word(), "ok")
		else:
			G.say(bad, "bad")
		G.hud.close(), RIGHT, true, 60.0))
