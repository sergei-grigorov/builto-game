class_name ShopScreen
extends Control
## Лавка: слева товар с прилавка, справа то, что здесь возьмут из рюкзака. Касание плитки кладёт в сделку, внизу итог: сдал сырое -
## взял готовое, разница монетами. Купленное забирают сразу или просят доставить.

const TILE := Vector2(172, 118)

var v: Dictionary
var i := 0
var page := ""  # "order" - сразу к заказам
var _shop: Dictionary
var _get := {}
var _give := {}
var _grids: Array[GridContainer] = []
var _sum: Label
var _now: Button
var _send: Button
var _by: Array[Button] = []
var _box: VBoxContainer
var _to: Variant = null
var _pack := "bale"
var _sending := false
var _purse: Squad = null  # платит казна этого отряда; пусто - игрок своими


func _ready() -> void:
	_shop = v.shops[i]
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(c)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(1480, 650)  # в шапке рядом название, счёт, казна и заказ
	c.add_child(p)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 8)
	p.add_child(_box)
	if page == "order":
		_orders()
	else:
		_trade()


func _head(text: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	_box.add_child(h)
	var l := Kit.label(text, 22, Kit.IV, true)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(l)
	return h


func _close(h: HBoxContainer) -> void:
	var b := Kit.button(Lang.t("Закрыть"), G.hud.close)
	b.custom_minimum_size = Vector2(130, 44)
	h.add_child(b)


# --- прилавок


func _trade() -> void:
	Kit.clear(_box)
	_grids.clear()
	_by.clear()
	_sending = false
	var h := _head(Shops.title(v, _shop))
	var no := G.folk.shops.refuse(v, _shop)
	if no != "":
		_close(h)
		_box.add_child(Kit.wrap(no, 18))
		return
	for k in 3:
		var b := Kit.button([Lang.t("Стопкой"), Lang.t("Половиной"), Lang.t("По одной")][k], _how.bind(k), k == ChestScreen.by)
		b.custom_minimum_size = Vector2(130, 44)
		_by.append(b)
		h.add_child(b)
	_payer(h)
	if _shop.has("order") or not Bespoke.offers(v, _shop).is_empty():
		var o := Kit.button(Lang.t("Заказать..."), _orders, _shop.has("order"))
		o.custom_minimum_size = Vector2(150, 44)
		h.add_child(o)
	_close(h)
	var two := HBoxContainer.new()
	two.add_theme_constant_override("separation", 18)
	two.size_flags_vertical = SIZE_EXPAND_FILL
	_box.add_child(two)
	for s in 2:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 6)
		two.add_child(col)
		col.add_child(Kit.label(Lang.t("Купить") if s == 0 else Lang.t("Продать: здесь берут"), 18, Kit.IV, true))
		var sc := Kit.scroll()
		col.add_child(sc)
		var g := GridContainer.new()
		g.columns = 3
		g.size_flags_horizontal = SIZE_EXPAND_FILL
		g.add_theme_constant_override("h_separation", 8)
		g.add_theme_constant_override("v_separation", 8)
		sc.add_child(g)
		_grids.append(g)
	var low := HBoxContainer.new()
	low.add_theme_constant_override("separation", 12)
	_box.add_child(low)
	_sum = Kit.wrap("", 17)
	_sum.custom_minimum_size = Vector2(0, 74)
	low.add_child(_sum)
	_now = _big(low, "", _agree)
	Kit.mark(_now, true)
	_send = _big(low, Lang.t("Доставить..."), _where)
	_fill()


## Чем платят: своими монетами или казной отряда, где игрок старший. Купленное на казну - общее, его только доставляют.
func _payer(h: HBoxContainer) -> void:
	var list := Errand.purses(G.player.global_position)
	if _purse and not _purse in list:
		_purse = null
	if list.is_empty():
		return
	var i := list.find(_purse)
	var b := Kit.button(Lang.t("Плачу своими") if _purse == null else Lang.t("Из казны: %d") % _purse.count("coin"), func() -> void:
		_purse = list[i + 1] if i + 1 < list.size() else null
		_get.clear()
		_give.clear()
		_to = null
		_trade(), _purse != null)
	b.custom_minimum_size = Vector2(190, 44)
	h.add_child(b)


## Сколько этого у того, кто торгует.
func _own(id: String) -> int:
	return _purse.count(id) if _purse else G.player.bag.count(id)


func _big(to: Container, text: String, fn: Callable) -> Button:
	var b := Kit.button(text, fn)
	b.custom_minimum_size = Vector2(240, 64)
	b.size_flags_vertical = SIZE_SHRINK_CENTER
	to.add_child(b)
	return b


func _how(k: int) -> void:
	ChestScreen.by = k
	for n in _by.size():
		Kit.mark(_by[n], n == k)


func _most(s: int, id: String) -> int:
	return Shops.on_shelf(_shop, id) if s == 0 else mini(_own(id), Shops.need(v, _shop, id))


func _fill() -> void:
	var mine := {}
	if _purse:
		for id: String in _purse.store:
			if _purse.count(id) > 0 and Shops.takes(_shop.k, id):
				mine[id] = true
	for st: Dictionary in G.player.bag.slots + [G.player.bag.left] if _purse == null else []:
		if not st.is_empty() and Shops.takes(_shop.k, st.id):
			mine[st.id] = true
	for s in 2:
		var g := _grids[s]
		Kit.clear(g)
		var ids: Array = Shops.sells(_shop) if s == 0 else mine.keys()
		for id: String in ids:
			g.add_child(_tile(s, id))
		if ids.is_empty():
			var w := Kit.wrap(Lang.t("Прилавок пуст: товар ещё несут") if s == 0 else (Lang.t("В запасе отряда нет того, что здесь берут: %s") if _purse else Lang.t("В рюкзаке нет того, что здесь берут: %s")) % _wants(), 16, Color(Kit.IV, 0.75))
			w.custom_minimum_size = Vector2(560, 0)
			g.add_child(w)
	_total()


func _wants() -> String:
	return {"food": Lang.t("мясо, рыба, зерно, овощи, соль, дрова"), "craft": Lang.t("палки, камень, брёвна, доски, руда, слитки, кожа"), "goods": Lang.t("ткань, шерсть, светильники, посуда, тара, семена")}[_shop.k]


## Плитка: значок, название, сколько есть, цена следующей штуки; взятое в сделку - числом в углу, там же «убрать».
func _tile(s: int, id: String) -> Control:
	var of := _get if s == 0 else _give
	var n := int(of.get(id, 0))
	var most := _most(s, id)
	var one := Shops.ask(v, _shop, id, n + 1) - Shops.ask(v, _shop, id, n) if s == 0 else Shops.bid(v, _shop, id, n + 1) - Shops.bid(v, _shop, id, n)
	var b := Kit.button("", _add.bind(s, id, 1), n > 0)
	b.custom_minimum_size = TILE
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.mouse_filter = MOUSE_FILTER_PASS
	b.disabled = most <= 0
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 8)
	box.add_theme_constant_override("separation", 0)
	b.add_child(box)
	var row := HBoxContainer.new()
	box.add_child(row)
	var ic := TextureRect.new()
	ic.texture = G.icon(id)
	ic.custom_minimum_size = Vector2(52, 52)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(ic)
	var dark := Kit.BROWN if most > 0 else Color(Kit.IV, 0.75)
	var cost := Kit.label(str(maxi(1, one)), 22, Color("a3541a") if most > 0 else dark, true)
	cost.size_flags_horizontal = SIZE_EXPAND_FILL
	cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(cost)
	if n > 0:
		var less := Kit.button("−", _add.bind(s, id, -1))
		less.custom_minimum_size = Vector2(46, 46)
		row.add_child(less)
	for q: Array in [[Items.title(id), 15], [Lang.t("есть %d") % (Shops.on_shelf(_shop, id) if s == 0 else _own(id)) + (Lang.t(", берёшь %d") % n if n > 0 and s == 0 else Lang.t(", отдаёшь %d") % n if n > 0 else Lang.t(", возьмут %d") % most if s == 1 and most < _own(id) else ""), 13]]:
		var t := Kit.label(q[0], q[1], dark if q[1] == 15 else Color(dark, 0.8))
		t.clip_text = true
		t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		box.add_child(t)
	for c: Node in [box, row, ic, cost] + box.get_children().slice(1):
		(c as Control).mouse_filter = MOUSE_FILTER_IGNORE
	return b


func _add(s: int, id: String, k: int) -> void:
	var of := _get if s == 0 else _give
	var n := int(of.get(id, 0))
	var left := _most(s, id) - n if k > 0 else n
	var d := maxi(1, [left, ceili(left * 0.5), 1][ChestScreen.by])
	n = clampi(n + mini(d, left) * k, 0, _most(s, id))
	if n > 0:
		of[id] = n
	else:
		of.erase(id)
	_fill()


func _bill() -> Array:
	var a := 0
	var b := 0
	for id: String in _get:
		a += Shops.ask(v, _shop, id, int(_get[id]))
	for id: String in _give:
		b += Shops.bid(v, _shop, id, int(_give[id]))
	return [a, b]


func _items() -> Array:
	return _get.keys().map(func(id: String) -> Dictionary: return {"id": id, "n": int(_get[id])})


func _total() -> void:
	var q := _bill()
	var net: int = q[0] - q[1]
	var coins := Errand.coins(_purse)
	var bad := ""
	if _get.is_empty() and _give.is_empty():
		_sum.text = (Lang.t("Платит казна отряда: %d монет, у деревни %d. Купленное общее: его доставят в лагерь или на судно") if _purse else Lang.t("Коснись товара. Монет у тебя: %d, в казне: %d")) % [coins, int(v.coins)]
	else:
		_sum.text = Lang.t("Берёшь на %d, отдаёшь на %d: ") % q + (Lang.t("доплатишь %d из %d") % [net, coins] if net > 0 else Lang.t("получишь %d монет") % -net if net < 0 else Lang.t("мена ровно"))
	if net > coins:
		bad = Lang.t("Не хватает монет: %d") % (net - coins)
	elif -net > int(v.coins):
		bad = Lang.t("Столько монет в казне нет, только %d. Возьми разницу товаром") % int(v.coins)
	if bad != "":
		_sum.text += "\n" + bad
	_sum.add_theme_color_override("font_color", Kit.BAD if bad != "" else Kit.IV)
	_now.text = Lang.t("Забрать сейчас") if not _get.is_empty() and _give.is_empty() else Lang.t("Продать") if _get.is_empty() and not _give.is_empty() else Lang.t("Обменять")
	_now.disabled = bad != "" or _get.is_empty() and _give.is_empty() or _purse != null and not _get.is_empty()
	_send.disabled = bad != "" or _get.is_empty()


func _agree() -> void:
	var no := G.folk.shops.deal(v, _shop, _get, _give, true, 0, _purse)
	if no != "":
		G.say(no, "bad")
		_fill()
		return
	_get.clear()
	_give.clear()
	_fill()


# --- тяжёлое на заказ


func _orders() -> void:
	_sending = true
	Kit.clear(_box)
	var h := _head(Lang.t("На заказ: %s") % Shops.title(v, _shop))
	_close(h)
	var sc := Kit.scroll()
	_box.add_child(sc)
	var l := VBoxContainer.new()
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	l.add_theme_constant_override("separation", 8)
	sc.add_child(l)
	var B := G.folk.shops.bespoke
	if _shop.has("order"):
		var o: Dictionary = _shop.order
		l.add_child(Kit.wrap(Bespoke.say(v, o), 20))
		if o.st == "ready":
			var rest := int(o.cost) - int(o.paid)
			l.add_child(_deal(Lang.t("Заплатить %d и забрать самому") % rest, func() -> String: return B.collect(v, _shop), rest))
			for q: Dictionary in Parcel.places(v):
				if q.get("box", false) or q.get("why", "") != "":
					continue
				var fee := G.folk.shops.fee(v, [{"id": o.what, "n": 1}], q.to)
				l.add_child(_deal(Lang.t("Доставить, %s: %d с дорогой") % [Lang.low(q.n), rest + fee], func() -> String: return B.send(v, _shop, q.to), rest + fee))
		else:
			l.add_child(Kit.wrap(Lang.t("Заплачено %d из %d. Уплывёшь, снимешь лагерь или попадёшь под стражу раньше срока - заказ пропадёт вместе с задатком.") % [int(o.paid), int(o.cost)], 17))
	else:
		l.add_child(Kit.wrap(Lang.t("Такое на прилавке не лежит. Задаток половина, остальное - когда будет готово. Уплывёшь, снимешь лагерь или попадёшь под стражу раньше срока - заказ пропадёт вместе с задатком. В больших городах то же стоит готовым и дешевле."), 17))
		for id: String in Bespoke.offers(v, _shop):
			var q := Bespoke.terms(v, id)
			if q.has("no"):
				l.add_child(Kit.wrap("%s: %s" % [Items.title(id), q.no], 17))
				continue
			var by := Lang.t("куют здесь") if q.by == "forge" else Lang.t("привезут из поселения %s") % G.folk.villages[q.from].name
			l.add_child(_deal(Lang.t("%s: %d, задаток %d, суток %d, %s") % [Items.title(id), q.cost, q.down, ceili(q.days), by], func() -> String: return B.place(v, _shop, id), q.down, id))
	var low := HBoxContainer.new()
	low.add_theme_constant_override("separation", 12)
	_box.add_child(low)
	low.add_child(Kit.wrap(Lang.t("Монет у тебя: %d") % G.player.bag.count("coin"), 17))
	_big(low, Lang.t("К прилавку"), _trade)


func _deal(text: String, fn: Callable, cost: int, id := "") -> Button:
	var b := Kit.button(text, func() -> void:
		var no: String = fn.call()
		if no != "":
			G.say(no, "bad")
		_orders())
	b.custom_minimum_size = Vector2(0, 60)
	if id != "":
		b.icon = G.icon(id)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 48)
	b.disabled = cost > G.player.bag.count("coin")
	return b


# --- доставка


## Куда везти: на судно, в свою тару на нём, в лагерь или к своему дому.
func _places() -> Array:
	return Parcel.places(v).filter(func(q: Dictionary) -> bool: return q.why == "" and (_purse == null or not q.box and not (q.to is Dictionary and q.to.has("p")))).map(func(q: Dictionary) -> Array: return [q.n, q.to])


func _where() -> void:
	_sending = true
	Kit.clear(_box)
	var h := _head(Lang.t("Доставка: куда и во что уложить"))
	_close(h)
	var list := _places()
	if list.is_empty():
		var none := Kit.wrap(Lang.t("Везти некуда: рядом нет ни твоего судна, ни лагеря отряда."), 18)
		none.size_flags_vertical = SIZE_EXPAND_FILL
		none.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		_box.add_child(none)
	else:
		if _to == null:
			_to = list[0][1]
		var sc := Kit.scroll()
		_box.add_child(sc)
		var l := VBoxContainer.new()
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		l.add_theme_constant_override("separation", 8)
		sc.add_child(l)
		l.add_child(Kit.label(Lang.t("Куда"), 18, Kit.IV, true))
		for q: Array in list:
			l.add_child(Kit.button(q[0], func() -> void:
				_to = q[1]
				_where(), typeof(_to) == typeof(q[1]) and _to == q[1]))
		l.add_child(Kit.wrap(Parcel.caution(), 15))
		l.add_child(Kit.label(Lang.t("Во что уложить: тара останется твоей"), 18, Kit.IV, true))
		for q: Array in [["bale", Lang.t("Тюк")], ["barrel", Lang.t("Бочонок")], ["chest", Lang.t("Сундук")]]:
			l.add_child(Kit.button(Lang.t("%s: доставка %d монет") % [q[1], G.folk.shops.fee(v, _items(), _to, q[0])], func() -> void:
				_pack = q[0]
				_where(), _pack == q[0]))
	var low := HBoxContainer.new()
	low.add_theme_constant_override("separation", 12)
	_box.add_child(low)
	var b := _bill()
	var cost: int = b[0] - b[1] + (G.folk.shops.fee(v, _items(), _to, _pack) if _to != null else 0)
	low.add_child(Kit.wrap((Lang.t("С доставкой: заплатить %d, есть %d") if cost >= 0 else Lang.t("С доставкой: получишь %d, есть %d")) % [absi(cost), Errand.coins(_purse)], 17))
	_big(low, Lang.t("Назад"), _trade)
	var go := _big(low, Lang.t("Доставить"), _ship)
	Kit.mark(go, true)
	go.disabled = list.is_empty() or cost > Errand.coins(_purse)


func _ship() -> void:
	var S := G.folk.shops
	var items := _items()
	var fee := S.fee(v, items, _to, _pack)
	var had := _bill()
	var no := S.deal(v, _shop, _get, _give, false, fee, _purse)
	if no != "":
		G.say(no, "bad")
		_trade()
		return
	no = S.deliver(v, items, _to, _pack, _purse != null)
	if no != "":
		# Не взялись: товар на прилавок, деньги за него и за дорогу назад.
		for st: Dictionary in items:
			_shop.shelf[st.id] = Shops.on_shelf(_shop, st.id) + int(st.n)
		var back: int = int(had[0]) + fee
		v.coins = int(v.coins) - back
		Errand.gain(_purse, back)
		G.say(no, "bad")
		_get.clear()
		_give.clear()
		_trade()
		return
	G.say(Lang.t("Уложим и привезём. Заплачено: %d") % (int(had[0]) + fee), "ok")
	G.hud.close()


func _process(_dt: float) -> void:
	if not is_instance_valid(G.folk.shops.keeper(v, _shop)) and not _sending and _sum != null and is_instance_valid(_sum) and _now.disabled == false:
		_now.disabled = true
