class_name Fouling
## Обрастание: за дни в воде днище покрывается ракушками и водорослями, судно теряет ход. Чистят посуху, на стапеле.

const DAYS := 10.0  # за столько суток днище обрастает целиком
const MOST := 260

static var _mesh: ArrayMesh


static func grow(v: Vehicle, dt: float) -> void:
	var k := v.bilge.keel_piece
	if not v._afloat or k == null:
		return
	# В тёплой воде быстрее, на ходу медленнее.
	var warm := clampf(1.0 + 0.5 * float(G.world.column(v.global_position.x, v.global_position.z).temp), 0.5, 1.5)
	k.data.foul = minf(1.0, float(k.data.get("foul", 0.0)) + dt / Sky3D.DAY * G.sky.speed / DAYS * warm * (0.6 if v.linear_velocity.length() > 2.0 else 1.0))
	v.foul = k.data.foul
	show(v, k.xf, v.bilge.ship, v.foul)


## Судно на стапеле - постройка: ракушки остаются на нём, пока не соскребут.
static func ashore(q: Build.Piece) -> void:
	var s := Yard.ship_of(q)
	if s and s.host == null:
		show(G.build, s.keel.xf, s, float(s.keel.data.get("foul", 0.0)))


static func mesh() -> ArrayMesh:
	if _mesh == null:
		var s := Shaped.Soup.new()
		# Гроздь: три конуса-балянуса и пучок водорослей.
		for q: Array in [[Vector3(0, 0, 0), 0.075, Color(0.86, 0.84, 0.78)], [Vector3(0.10, 0, 0.05), 0.055, Color(0.78, 0.78, 0.74)], [Vector3(-0.06, 0, 0.09), 0.05, Color(0.90, 0.87, 0.80)]]:
			var c: Vector3 = q[0]
			var r: float = q[1]
			for i in 6:
				var a := i * TAU / 6.0
				var b := (i + 1) * TAU / 6.0
				var p0 := c + Vector3(cos(a) * r, 0, sin(a) * r)
				var p1 := c + Vector3(cos(b) * r, 0, sin(b) * r)
				var p2 := c + Vector3(cos(b) * r * 0.45, r * 1.1, sin(b) * r * 0.45)
				var p3 := c + Vector3(cos(a) * r * 0.45, r * 1.1, sin(a) * r * 0.45)
				s.quad(p0, p1, p2, p3, Vector3(cos(a + 0.5), 0.4, sin(a + 0.5)), q[2], 0.0, c)
				s.tri(c + Vector3(0, r * 0.8, 0), p3, p2, Vector3.UP, Color(0.28, 0.25, 0.24), 0.0, c)
		for i in 3:
			var a := i * 2.1
			var p := Vector3(cos(a) * 0.09, 0, sin(a) * 0.09)
			s.quad(p, p + Vector3(0.03, 0, 0), p + Vector3(0.10, 0.09, 0.10), p + Vector3(0.05, 0.10, 0.12), Vector3.UP, Color(0.33, 0.45, 0.24), 0.0, Vector3.ZERO)
		_mesh = Shaped.to_mesh(s)
	return _mesh


static func show(host: Node3D, at: Transform3D, s: Yard.Ship, foul: float) -> void:
	if s == null:
		return
	var n := int(foul * 12.0) * MOST / 12
	var name := "Shells%d" % s.rid
	var node := host.get_node_or_null(name) as MultiMeshInstance3D
	if node == null:
		if n == 0:
			return
		node = G.many()
		node.name = name
		node.multimesh = MultiMesh.new()
		node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		node.multimesh.mesh = mesh()
		node.material_override = G.mat("multi:built")
		node.visibility_range_end = 60.0
		Shade.cast(node, false)
		host.add_child(node)
	# Доску сняли или пробили - ракушки ушли вместе с ней, а не висят в дыре.
	var skins: Array = s.skins if s.host == null else s.host.sort("form:skin")
	var key := hash([n, s.host._counted if s.host else hash(skins.map(func(p: Build.Piece) -> Array: return [p.data.get("row"), p.data.get("side"), p.data.get("at")]))])
	if int(node.get_meta("key", 0)) == key:
		return
	node.set_meta("key", key)
	var all := spots(s, n, skins)
	node.multimesh.instance_count = all.size()
	for i in all.size():
		node.multimesh.set_instance_transform(i, at * all[i])


## Где сидят грозди, в осях киля: каждая на своей доске, корнем в обшивке.
static func spots(s: Yard.Ship, n: int, skins: Array) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	if s.stations.size() < 3:
		return out
	var belts := {}  # [пояс, борт] -> отрезки по длине
	for p: Build.Piece in skins:
		if int(p.data.get("side", 0)) == 0 or not p.data.has("row") or not p.data.has("at"):
			continue
		for j in range(int(p.data.row), int(p.data.row) + int(p.data.get("rows", 1))):
			(belts.get_or_add([j, int(p.data.side)], []) as Array).append(Vector2(p.data.at[0], p.data.at[1]))
	var r := RandomNumberGenerator.new()
	r.seed = 77
	var rows := s.rows()
	for i in n:
		var x := lerpf(float(s.stations[0].x) + 0.2, float(s.stations[-1].x) - 0.4, r.randf())
		var k := Yard._segment(s, x)
		var a := s.stations[k]
		var b := s.stations[k + 1]
		var t := (x - float(a.x)) / maxf(float(b.x) - float(a.x), 0.05)
		var j := r.randf_range(0.5, rows * 0.52)
		var side := 1.0 if r.randf() < 0.5 else -1.0
		var turn := r.randf() * TAU
		var big := r.randf_range(0.7, 1.7)
		if not (belts.get([int(j), int(side)], []) as Array).any(func(q: Vector2) -> bool: return x > q.x + 0.06 and x < q.y - 0.06):
			continue
		var low := floorf(j)
		# Доска между швами прямая, поэтому точку берём на ней самой, а не на дуге обвода.
		var p0 := Yard._bend(s, k, t, func(st: Dictionary) -> Vector3: return Shaped.spot(st, low, rows))
		var p1 := Yard._bend(s, k, t, func(st: Dictionary) -> Vector3: return Shaped.spot(st, low + 1.0, rows))
		var w := (p1 - p0).normalized()
		var face := Vector3(0, -w.z, w.y).normalized() if Vector2(w.y, w.z).length() > 0.05 else Vector3.DOWN
		var p := p0.lerp(p1, j - low) + face * Shaped.THICK * 0.5
		var z := Vector3.RIGHT.cross(face).normalized()
		var o := Transform3D(Basis(Vector3.RIGHT, face, z).rotated(face, turn).scaled(Vector3.ONE * big), p)
		if side < 0.0:
			o = Transform3D(Basis(Vector3(o.basis.x.x, o.basis.x.y, -o.basis.x.z), Vector3(o.basis.y.x, o.basis.y.y, -o.basis.y.z), Vector3(-o.basis.z.x, -o.basis.z.y, o.basis.z.z)), Vector3(p.x, p.y, -p.z))
		out.append(o)
	return out


## Посуху скребут ножом, топором, лопатой или киркой.
static func options(a: Acts, q: Build.Piece) -> void:
	if not q.data.get("form", "") in ["skin", "keel"]:
		return
	var s := Yard.ship_of(q)
	if s == null:
		return
	var foul := float(s.keel.data.get("foul", 0.0))
	if foul < 0.02:
		return
	a.label += Lang.t("\nДнище обросло на %d%%, ход слабее на %d%%") % [int(foul * 100.0), int(foul * 38.0)]
	if q.v and q.v._afloat:
		a.label += Lang.t(". Чистят посуху, на стапеле")
		return
	if a.hand_kind() in ["knife", "axe", "pick", "shovel"]:
		a.list.push_front(Acts.act(Lang.t("Скоблить днище"), a.hand_id(), "chop", 0.7, func() -> void:
			G.player.bag.wear_hand()
			scrape(s, 0.05, a.hit.get("position", q.xf.origin))
			if float(s.keel.data.foul) <= 0.0:
				G.say(Lang.t("Днище чистое: судно снова пойдёт в полную силу"), "ok"), true))


static func scrape(s: Yard.Ship, k: float, at: Vector3) -> void:
	s.keel.data.foul = maxf(0.0, float(s.keel.data.get("foul", 0.0)) - k)
	if s.host:
		s.host.foul = s.keel.data.foul
		show(s.host, s.keel.xf, s, s.host.foul)
	else:
		show(G.build, s.keel.xf, s, s.keel.data.foul)
	G.snd.any("pick", 3, at, -6.0)
	Fx.burst(at, Color("d8d2c2"), 8, 1.4, 0.03)
