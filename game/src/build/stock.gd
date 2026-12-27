class_name Stock
## Припас на палубе: ядра в кранцах у пушек, порох в закрытых бочонках, пресная вода в открытых бочках. Стоит на любой палубе,
## крепится верёвкой к рымам. Кранец и бочонок - обычная тара (Cargo) с одним видом содержимого, у бочки вода считается в литрах:
## st.water, а если в неё попала морская - st.salt.

## что держат: своя вещь, сколько влезает штук, предел веса, кг
const KIND: Dictionary = {
	"shotbox": {"id": "stone", "most": 40, "kg": 260.0},
	"powderkeg": {"id": "gunpowder", "most": 150, "kg": 60.0},
}
const SIZE: Dictionary = {"shotbox": Vector3(0.86, 0.46, 0.50), "powderkeg": Vector3(0.46, 0.62, 0.46), "waterbutt": Vector3(0.70, 0.84, 0.70)}
const BUTT := 160.0  # литров в открытой бочке
const PAIL := 10.0  # литров в ведре
const SIP := 1.0
const WATER := Color("5fb0c9")
const BRINE := Color("4b8f8a")

static var _meshes: Dictionary = {}


static func has(id: String) -> bool:
	return SIZE.has(id)


## Пускает ли эта тара такую вещь: ядра к ядрам, порох к пороху.
static func takes(box: String, id: String) -> bool:
	return not KIND.has(box) or KIND[box].id == id


static func count(st: Dictionary) -> int:
	var n := 0
	for q: Dictionary in st.get("load", []):
		n += int(q.get("n", 1))
	return n


## Сколько ещё войдёт.
static func space(st: Dictionary) -> int:
	return int(KIND[st.id].most) - count(st) if KIND.has(st.id) else 0


static func fill(st: Dictionary, n: int) -> int:
	n = clampi(n, 0, space(st))
	if n <= 0:
		return 0
	var load: Array = st.get("load", [])
	st.load = load
	for q: Dictionary in load:
		if q.id == KIND[st.id].id:
			q.n = int(q.n) + n
			return n
	load.append({"id": KIND[st.id].id, "n": n})
	return n


static func draw(st: Dictionary, n: int) -> int:
	var load: Array = st.get("load", [])
	var got := 0
	for q: Dictionary in load.duplicate():
		var k := mini(n - got, int(q.get("n", 1)))
		q.n = int(q.get("n", 1)) - k
		got += k
		if int(q.n) <= 0:
			load.erase(q)
	return got


# --- вид


## Заготовки пустой тары - под своими именами среди прочих сеток: их показывают в руках, в сумке и на земле.
static func keep() -> void:
	for id: String in SIZE:
		G.keep_mesh(id, mesh({"id": id}))


static func mesh(st: Dictionary) -> ArrayMesh:
	var full := 0
	match str(st.id):
		"shotbox":
			full = ceili(clampf(float(count(st)) / float(KIND.shotbox.most), 0.0, 1.0) * 18.0)
		"waterbutt":
			full = ceili(clampf(float(st.get("water", 0.0)) / BUTT, 0.0, 1.0) * 12.0)
	var key := "%s:%d:%s" % [st.id, full, st.get("salt", false)]
	var had: Variant = G.peek(_meshes, key)
	if had == null:
		var s := Shaped.Soup.new()
		match str(st.id):
			"shotbox":
				_rack(s, full)
			"powderkeg":
				_keg(s)
			"waterbutt":
				_butt(s, full / 12.0, BRINE if st.get("salt", false) else WATER)
		had = G.keep(_meshes, key, Shaped.to_mesh(s))
	return had


## Кранец: низкий ящик на полозьях, ядра горкой - видно, сколько осталось.
static func _rack(s: Shaped.Soup, balls: int) -> void:
	var h: Vector3 = SIZE.shotbox * 0.5
	for z: float in [-1.0, 1.0]:
		Props.bar(s, Vector3(-h.x + 0.02, 0.035, z * 0.17), Vector3(h.x - 0.02, 0.035, z * 0.17), 0.035, 0.035, Shaped.DARK, 12.0)
		for y: float in [0.13, 0.245]:
			Props.bar(s, Vector3(-h.x, y, z * (h.z - 0.025)), Vector3(h.x, y, z * (h.z - 0.025)), 0.022, 0.054, Shaped.BOARD * (1.0 if y < 0.2 else 0.95), 12.0)
	for x: float in [-1.0, 1.0]:
		for y: float in [0.13, 0.245]:
			Props.bar(s, Vector3(x * (h.x - 0.03), y, -h.z + 0.03), Vector3(x * (h.x - 0.03), y, h.z - 0.03), 0.022, 0.054, Shaped.BOARD * 0.92, 12.0)
		for z: float in [-1.0, 1.0]:
			Props.bar(s, Vector3(x * (h.x - 0.06), 0.03, z * (h.z - 0.055)), Vector3(x * (h.x - 0.06), 0.335, z * (h.z - 0.055)), 0.028, 0.028, Shaped.DARK, 12.0)
	for z: float in [-0.13, 0.0, 0.13]:
		Props.bar(s, Vector3(-h.x + 0.04, 0.075, z), Vector3(h.x - 0.04, 0.075, z), 0.060, 0.012, Shaped.BOARD * 0.86, 12.0)
	var r := 0.076
	var n := 0
	for q: Array in [[4, 2, 0.0], [3, 2, 0.0], [4, 1, 0.0]]:
		var tall: float = [0.165, 0.285, 0.390][n]
		n += 1
		for i in int(q[0]):
			for k in int(q[1]):
				if balls <= 0:
					return
				balls -= 1
				var at := Vector3((i - (int(q[0]) - 1) * 0.5) * r * 2.14, tall, (k - (int(q[1]) - 1) * 0.5) * r * 2.14)
				var c := Color("6d6a68") * (0.90 + 0.12 * fposmod(sin((i * 7 + k * 13 + n * 5) * 12.9898) * 43758.5, 1.0))
				Shaped.ball(s, at, Vector3(r, 0, 0), Vector3(0, r, 0), Vector3(0, 0, r), c, 0.0, 10)


## Клёпки по кругу с пузом: у закрытого бочонка их не видно изнутри, у открытого видно.
static func _staves(s: Shaped.Soup, r: float, h: float, n: int, thick: float) -> void:
	for i in n:
		var a := TAU * i / n
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-sin(a), 0, cos(a))
		var path := PackedVector3Array()
		var sides := []
		var ups := []
		for k in 5:
			var t := k / 4.0
			var rr := r * (0.86 + 0.14 * sin(t * PI))
			path.append(out * rr + Vector3(0, 0.02 + t * (h - 0.02), 0))
			sides.append(side * rr * PI / n * 1.02)
			ups.append(out * thick)
		Shaped._beam(s, path, sides, ups, Shaped.BOARD * (0.90 + 0.10 * ((i * 5) % 3) / 2.0), 12.0)


static func _hoops(s: Shaped.Soup, r: float, h: float, col: Color, list: Array) -> void:
	for t: float in list:
		Props.hoop(s, Vector3(0, 0.02 + t * (h - 0.02), 0), Vector3.UP, r * (0.86 + 0.14 * sin(t * PI)) + 0.018, 0.016, col, 0.0, 18)


static func _keg(s: Shaped.Soup) -> void:
	var r: float = SIZE.powderkeg.x * 0.5 - 0.02
	var h: float = SIZE.powderkeg.y - 0.02
	_staves(s, r, h, 12, 0.020)
	# Медные обручи не искрят, красный пояс - чтобы никто не сел сверху с трубкой.
	_hoops(s, r, h, Color("b9713c"), [0.10, 0.27, 0.73, 0.90])
	Props.hoop(s, Vector3(0, h * 0.5, 0), Vector3.UP, r + 0.006, 0.030, Color("a8332a"), 0.0, 18)
	Shaped.ball(s, Vector3(0, h - 0.03, 0), Vector3(r * 0.86, 0, 0), Vector3(0, 0.022, 0), Vector3(0, 0, r * 0.86), Shaped.BOARD * 0.88, 12.0, 14)
	Shaped.ball(s, Vector3(r * 0.35, h - 0.005, 0), Vector3(0.035, 0, 0), Vector3(0, 0.025, 0), Vector3(0, 0, 0.035), Shaped.DARK, 0.0, 8)


static func _butt(s: Shaped.Soup, k: float, col: Color) -> void:
	var r: float = SIZE.waterbutt.x * 0.5 - 0.02
	var h: float = SIZE.waterbutt.y
	_staves(s, r, h, 16, 0.024)
	_hoops(s, r, h, Shaped.IRON, [0.08, 0.30, 0.70, 0.92])
	Shaped.ball(s, Vector3(0, 0.07, 0), Vector3(r * 0.84, 0, 0), Vector3(0, 0.02, 0), Vector3(0, 0, r * 0.84), Shaped.DARK, 12.0, 14)
	if k > 0.0:
		var t := 0.10 + 0.80 * k
		Shaped.ball(s, Vector3(0, t * h, 0), Vector3(r * (0.84 + 0.14 * sin(t * PI)), 0, 0), Vector3(0, 0.010, 0), Vector3(0, 0, r * (0.84 + 0.14 * sin(t * PI))), col, 0.0, 16)


## Привязанный припас: сама тара и верёвка от рымов в палубе. Ящик - петлями поверх, бочку - поясом с растяжками.
static func view(p: Build.Piece, parent: Node3D) -> void:
	var m := MeshInstance3D.new()
	m.mesh = mesh(p.data.st)
	m.material_override = G.mat("solid")
	Shade.cast(m, true)
	parent.add_child(m)
	var low := -p.size.y * 0.5
	m.position = Vector3(0, low, 0)
	if int(p.data.get("ropes", 1)) == 0:
		return
	var s := Shaped.Soup.new()
	var h := p.size * 0.5
	if p.data.st.id == "shotbox":
		for x: float in [-0.22, 0.22]:
			var q := PackedVector3Array([Vector3(x * 1.3, low + 0.02, -h.z - 0.16), Vector3(x, low + 0.33, -h.z + 0.01), Vector3(x, h.y - 0.01, -0.08), Vector3(x, h.y - 0.01, 0.08), Vector3(x, low + 0.33, h.z - 0.01), Vector3(x * 1.3, low + 0.02, h.z + 0.16)])
			for i in q.size() - 1:
				Shaped._cord(s, q[i], q[i + 1], 0.017)
			_ring(s, q[0])
			_ring(s, q[-1])
	else:
		var y := low + p.size.y * 0.62
		var r := h.x + 0.012
		Props.hoop(s, Vector3(0, y, 0), Vector3.UP, r, 0.018, Shaped.ROPE, 0.0, 18)
		for i in 4:
			var a := PI * 0.25 + PI * 0.5 * i
			var d := Vector3(cos(a), 0, sin(a))
			Shaped._cord(s, d * r + Vector3(0, y, 0), d * (r + 0.22) + Vector3(0, low + 0.03, 0), 0.016)
			_ring(s, d * (r + 0.22) + Vector3(0, low + 0.02, 0))
	var n := MeshInstance3D.new()
	n.mesh = Shaped.to_mesh(s)
	n.material_override = G.mat("solid")
	Shade.cast(n, false)
	parent.add_child(n)


static func _ring(s: Shaped.Soup, at: Vector3) -> void:
	Shaped.ball(s, at, Vector3(0.036, 0, 0), Vector3(0, 0.026, 0), Vector3(0, 0, 0.036), Shaped.IRON, 0.0, 8)


## Содержимое или верёвка поменялись: перерисовать, где стоит.
static func redraw(v: Vehicle, p: Build.Piece) -> void:
	if p == null:
		return
	var by: Node = v
	if is_instance_valid(p.node):
		by = p.node.get_parent()
		p.node.queue_free()
	if by == null:
		return
	p.node = Fixture.make(p)
	by.add_child(p.node)
	if v:
		v._load_dirty = true


# --- привязать и отвязать


static func ropes(st: Dictionary) -> int:
	return maxi(1, ceili(Cargo.weight(st) / 120.0))


## Привязать то, что просто стоит на палубе. Верёвка берётся у игрока.
static func tie(q: Build.Piece) -> void:
	var need := ropes(q.data.st)
	var p: Build.Piece = q.v._real(q) if is_instance_valid(q.v) else null
	if p == null:
		return  # уже сорвалось
	if not G.player.bag.spend("rope", need):
		G.say(Lang.t("Нужно верёвок: %d") % need, "bad")
		return
	bind(q.v, p, need)


static func bind(v: Vehicle, p: Build.Piece, need: int) -> void:
	if p == null or v == null:
		return
	p.data.ropes = need
	redraw(v, p)
	if v.adrift:
		v.adrift.forget(p)
	G.snd.any("creak", 3, v.global_transform * p.xf.origin, -8.0)


## Перед тем как нести: упавшую бочку ставят стоймя, воду выплёскивают.
static func lighten(p: Build.Piece) -> void:
	if p.data.get("down", false):
		p.data.erase("down")
		p.xf = Transform3D(Basis.IDENTITY, p.xf.origin + Vector3(0, p.size.y * 0.5 - p.size.x * 0.5, 0))
	if p.data.st.id == "waterbutt" and float(p.data.st.get("water", 0.0)) > 0.0:
		if p.v:
			var at := p.v.global_transform * p.xf.origin
			G.snd.at("splash1", at, -4.0)
			Fx.burst(at, Color("9fc4d4"), 20, 1.8, 0.06)
		spill(p.data.st)


# --- у кого брать


## Весь припас судна: [деталь, запись]. id - какая тара.
static func all(v: Vehicle, id := "") -> Array[Build.Piece]:
	var out: Array[Build.Piece] = []
	for p in v.sort("fix:lashed"):
		if p.data.has("st") and (has(p.data.st.id) if id == "" else p.data.st.id == id):
			out.append(p)
	return out


## Ближайшая тара с этим: своя палуба вперёд, с чужой носят дольше. at - в осях судна.
static func near(v: Vehicle, id: String, at: Vector3, n := 1) -> Build.Piece:
	var best: Build.Piece = null
	var bd := 1e9
	for p in all(v):
		var ok: bool = float(p.data.st.get("water", 0.0)) >= n and not p.data.st.get("salt", false) if id == "water" else KIND.has(p.data.st.id) and KIND[p.data.st.id].id == id and count(p.data.st) >= n
		if not ok:
			continue
		var d := far(at, p.xf.origin)
		if d < bd:
			bd = d
			best = p
	return best


## Дорога по судну на глаз: по палубе прямо, каждый трап - как десяток шагов.
static func far(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length() + (absf(a.y - b.y) * 4.0 if absf(a.y - b.y) > 0.9 else 0.0)


## Зарядить пушку: ядро и порох из ближнего кранца и бочонка, а нет их - из трюма. Возвращает, сколько секунд на это уйдёт, -1 - нечем.
static func charge(v: Vehicle, gun: Build.Piece) -> float:
	var at := gun.xf.origin
	var t := 1.8
	var shot := near(v, "stone", at)
	var dust := near(v, "gunpowder", at, 2)
	if shot == null and Hold.count(v, "stone") < 1 or dust == null and Hold.count(v, "gunpowder") < 2:
		return -1.0
	if shot:
		draw(shot.data.st, 1)
		redraw(v, shot)
		t += far(at, shot.xf.origin) / 3.0
	else:
		Hold.take(v, "stone")
		t += deep(v, at)
	if dust:
		draw(dust.data.st, 2)
		v._load_dirty = true
		t += far(at, dust.xf.origin) / 4.0
	else:
		Hold.take(v, "gunpowder", 2)
		t += deep(v, at)
	return clampf(t, 2.2, 14.0)


## Сходить в трюм и обратно.
static func deep(v: Vehicle, at: Vector3) -> float:
	var all_ := Berth.levels(v)
	return 2.6 if all_.is_empty() else clampf(2.6 + absf(at.y - float(all_[0].y)) * 1.6, 2.6, 7.0)


# --- вода


static func note(st: Dictionary) -> String:
	if st.id == "waterbutt":
		var n := int(float(st.get("water", 0.0)) / PAIL)
		if n <= 0:
			return Lang.t("пусто: налей ведром пресной воды")
		return Lang.t("солёная вода, пить нельзя: выплесни") if st.get("salt", false) else Lang.t("пресная вода, вёдер: %d из %d") % [n, int(BUTT / PAIL)]
	return Lang.t("%s: %d из %d") % [Lang.low(Items.title(KIND[st.id].id)), count(st), int(KIND[st.id].most)]


static func pour(st: Dictionary, l: float, sea := false) -> float:
	var k := minf(l, BUTT - float(st.get("water", 0.0)))
	if k > 0.0:
		st.water = float(st.get("water", 0.0)) + k
		if sea:
			st.salt = true
	return k


## Сколько вёдер пресной воды стоит в открытых бочках.
static func pails(v: Vehicle) -> int:
	var n := 0
	for p in all(v, "waterbutt"):
		if not p.data.st.get("salt", false):
			n += int(float(p.data.st.get("water", 0.0)) / PAIL)
	return n


## Зачерпнуть столько вёдер.
static func scoop(v: Vehicle, n: int) -> void:
	for p in all(v, "waterbutt"):
		while n > 0 and not p.data.st.get("salt", false) and float(p.data.st.get("water", 0.0)) >= PAIL:
			p.data.st.water = float(p.data.st.water) - PAIL
			n -= 1
		redraw(v, p)


static func spill(st: Dictionary) -> void:
	st.water = 0.0
	st.erase("salt")


## Кнопки у открытой бочки. at - где она в мире, after - перерисовать.
static func acts(a: Acts, st: Dictionary, at: Vector3, after: Callable) -> void:
	var b := G.player.bag
	var id := a.hand_id()
	var have := float(st.get("water", 0.0))
	var salt: bool = st.get("salt", false)
	a.label = "%s\n%s" % [Items.title(st.id), note(st)]
	if id == "bucket_water" and have < BUTT - 1.0:
		a.list.append(Acts.act(Lang.t("Вылить в бочку"), "bucket_water", "scoop", 0.6, func() -> void:
			var sea: bool = b.hand().get("sea", false)
			b.use_hand()
			b.gain({"id": "bucket", "n": 1})
			pour(st, PAIL, sea)
			G.snd.at("splash1", at, -5.0)
			Fx.burst(at + Vector3(0, 0.5, 0), Color("9fc4d4"), 8, 1.0, 0.04)
			if sea:
				G.say(Lang.t("Вода морская: теперь из бочки не попить, её только выплеснуть"), "bad")
			after.call()))
	if id == "bucket" and have >= PAIL:
		a.list.append(Acts.act(Lang.t("Набрать ведро"), "bucket_water", "take", 0.8, func() -> void:
			b.use_hand()
			b.gain({"id": "bucket_water", "n": 1, "sea": true} if salt else {"id": "bucket_water", "n": 1})
			st.water = have - PAIL
			if float(st.water) < 1.0:
				spill(st)
			G.snd.at("splash1", at, -6.0)
			after.call()))
	if have >= SIP and not salt:
		if id == "bowl":
			a.list.append(Acts.act(Lang.t("Набрать миску"), "water_bowl", "take", 0.6, func() -> void:
				b.use_hand()
				b.gain({"id": "water_bowl", "n": 1})
				st.water = have - SIP
				G.snd.at("splash1", at, -9.0)
				after.call()))
		elif id == "waterskin":
			a.list.append(Acts.act(Lang.t("Набрать"), "waterskin", "scoop", 0.8, func() -> void:
				b.hand().x = 4.0
				b.touch()
				st.water = maxf(0.0, have - 2.0)
				G.snd.at("bubble", at, -4.0)
				after.call()))
		a.list.append(Acts.act(Lang.t("Попить"), "@drop", "take", 0.8, func() -> void:
			G.player.drink(24.0)
			st.water = maxf(0.0, have - SIP)
			after.call(), true))
	if have > 0.0 and (salt or id == ""):
		a.list.append(Acts.act(Lang.t("Выплеснуть"), "bucket_water", "scoop", 0.9, func() -> void:
			spill(st)
			G.snd.at("splash1", at, -1.0)
			Fx.burst(at + Vector3(0, 0.3, 0), Color("9fc4d4"), 24, 1.8, 0.06)
			after.call()))
