class_name ShipView
extends Control
## Картинка судна: та же постройка, что и по заказу Draft, со всеми мачтами и парусами. Считает рабочий поток, пока не готово -
## стоит силуэт по обводам. Поворачивается пальцем; кадр снимается, только когда что-то сменилось. Рядом человек - для размера.

const KEEP := 4  # сколько последних моделей помнить
const HIDE: Array[String] = ["ballast", "bag", "bulk", "inner"]  # этого снаружи не видно
const INSIDE: Array[String] = ["bed", "table", "chair", "chest", "stone", "pump", "galley_stone", "galley_clay", "galley_iron"]

static var _made: Dictionary = {}  # ключ заказа -> Model
static var _cooking := ""
static var spent := []  # сколько ушло на расчёт и на сетки, мс: смотрят проверки


## Готовая модель: детали с их сетками врозь, чтобы новую краску клали только на те, что её сменили.
class Model:
	var d: Draft
	var list := []  # [деталь, суп или пусто]
	var rig := []  # [[вид сетки, место, краска ли это паруса]]
	var soup: Shaped.Soup  # всё судно без парусов
	var from := PackedInt32Array()  # с какой вершины идёт деталь
	var hull: ArrayMesh
	var sails: ArrayMesh
	var tone := ""  # какой краской покрыта
	var box := AABB()
	var line := PackedVector2Array()  # обвод на гончарном круге, см. HouseView._outline
	var deep := 0.0  # осадка
	var need := {}  # что уйдёт на постройку
	var guns := 0
	var man := 0.0  # где на палубе стоит человек


var o: Dictionary = {}
var turn := 0.62
var _port: SubViewport
var _cam: Camera3D
var _hull: MeshInstance3D
var _sails: MeshInstance3D
var _ghost: MeshInstance3D
var _man: MeshInstance3D
var _sea: MeshInstance3D
var _wait: Label
var _key := ""
var _tone := ""
var _again := 0
var _m: Model = null

signal ready_(m: Model)  # модель готова: пора показать осадку и лес


## Всё, от чего зависит форма. Краски - отдельно.
static func key_of(q: Dictionary) -> String:
	var k := q.duplicate()
	for e: String in ["paint", "rid", "model", "kind", "on", "off", "redo", "sew", "holes", "some", "skip", "yes", "v"]:
		k.erase(e)
	return var_to_str(k)


static func tone_of(q: Dictionary) -> String:
	return var_to_str(q.paint)


## Модель этого заказа или пусто, пока готовится.
static func cook(q: Dictionary) -> Model:
	var key := key_of(q)
	var tone := tone_of(q)
	var had: Model = _made.get(key)
	if had and had.tone == tone or _cooking != "":
		return had
	if had == null and not _prime():
		return null
	_cooking = key
	var o_ := q.duplicate(true)
	G.job(func() -> void:
		var t0 := Time.get_ticks_msec()
		var m := had
		if m == null:
			m = build(o_)
		var t1 := Time.get_ticks_msec()
		var pics := coat(m, o_.paint)
		spent = [t1 - t0, Time.get_ticks_msec() - t1]
		(func() -> void:
			_cooking = ""
			m.hull = pics[0]
			m.sails = pics[1]
			m.tone = tone
			if not _made.has(key):
				while _made.size() >= KEEP:
					_made.erase(_made.keys()[0])
				_made[key] = m).call_deferred(), true)
	return had


## Сетки обычных вещей спрашивают у видеочипа только в главном потоке, понемногу за кадр.
static func _prime() -> bool:
	var got := 0
	for id: String in ["helm", "cannon", "ladder", "lamp_deck", "lamp_mast", "lamp_stern", "lamp_cabin"]:
		if Items.has(id) and Items.get_def(id).has("part"):
			var name := Build.far_mesh(id, Items.get_def(id).part.mesh)
			if G.has_mesh(name):
				got += int(Quarter._prime(G.mesh(name), name))
	for k: String in ["spar", "tube", "square", "course", "topsail", "gaff", "slant", "lateen", "lug", "mast"]:
		got += int(Quarter._prime(Rig._mesh_of(k), "rig_" + k))
	return got < 3


## Судно целиком по заказу, как если бы его уже построили.
static func build(q: Dictionary) -> Model:
	var m := Model.new()
	var full := q.duplicate(true)
	full.on = {}
	for st in Draft.STAGES:
		if not st in full.get("none", []) and not st in ["scaf", "slip", "inner"] and not (q.get("skip", {}) as Dictionary).has(st):
			full.on[st] = true
	for e: String in ["off", "redo", "sew", "holes", "some"]:
		full.erase(e)
	var y := Yard.Ship.new()
	y.rid = 1
	var data := Yard.default_data({"id": "keel", "l": float(q.l)})
	data.hull = int(q.hull)
	data.rid = 1
	y.keel = Shipwright._piece("keel", Transform3D.IDENTITY, Vector3(float(q.l), Shaped.KEEL.x, Shaped.KEEL.y), data)
	var d := Draft.new(y, full, [])
	d.run()
	m.d = d
	m.deep = d.waterline() if not d.s.stations.is_empty() else 0.0
	for st: String in d.out:
		for e: Dictionary in d.out[st]:
			for id: String in e.need:
				m.need[id] = int(m.need.get(id, 0)) + int(e.need[id])
	var s := d.s
	for p: Build.Piece in s.skins:
		m.guns += int(p.data.form == "port" and not p.data.has("pane"))
	m.guns = m.guns if full.on.has("guns") else 0
	var all: Array = [s.keel]
	for l: Array in [s.ribs, s.skins, s.decks, s.trims, s.other, s.masts, d.more]:
		all.append_array(l)
	# Снасти - теми же правилами, что у готовых судов.
	var gear := []
	var deck := func(x: float) -> float: return d.deck(x)
	var masts := s.masts.filter(func(p: Build.Piece) -> bool: return p.item == "mast" and p.data.get("step", "") != "bow")
	if full.on.has("masts") and not masts.is_empty() and not s.decks.is_empty():
		for p: Build.Piece in masts:
			Shipwright._dress(gear, s, p, deck)
			var top := p.xf.origin.y + p.size.x * 0.5
			gear.append(Shipwright._piece("plank", Transform3D(Basis.IDENTITY, Vector3(p.xf.origin.x, top + 0.45, 0)), Vector3(2.2, 0.8, 0.05), {"form": "flag", "keel": s.rid, "long": true, "n": 1, "paint": "b9502f"}))
			Shipwright._nets(gear, s, p)
			var dk: float = d.deck(p.xf.origin.x)
			if full.on.has("nest") and top - dk > 5.6 and float(q.l) > 16.0:
				gear.append(Shipwright._piece("nest", Transform3D(Basis.IDENTITY, Vector3(p.xf.origin.x, dk + Rigging.nest_at(p, str(p.data.get("rig", "")), top - dk), 0)), Vector3(2.1, 1.0, 2.1), {"form": "nest", "keel": s.rid, "r": p.size.y * 0.5}))
		if q.boom:
			Shipwright._booms(gear, s, deck, masts.size() > 1 and float(q.l) > 12.0)
		_jibs(gear, s, masts, d, q)
		var st := s.stations[0]
		var edge := minf(float(st.top[0]), float(st.top[1])) + Shaped.KEEL.x * 0.5 if st.has("top") else float(q.h)
		if float(q.l) > 12.0:
			gear.append(Shipwright._piece("plank", Transform3D(Basis.IDENTITY, Vector3(float(st.x) + Shaped.fore(st, edge) - 0.05, edge + 1.2, 0)), Vector3(2.2, 2.4, 0.05), {"form": "flag", "keel": s.rid, "n": 1, "paint": "7a8045"}))
	if not q.square:
		gear = gear.filter(func(p: Build.Piece) -> bool: return p.item != "yard")
	for p: Build.Piece in gear:
		if p.item in ["yard", "boom"]:
			_spar(m, p, p.data.has("sail"))
		elif p.item == "line":
			_cable(m, p, gear, s)
		else:
			all.append(p)
	for p: Build.Piece in all:
		if str(p.data.get("form", "")) in HIDE or p.item in INSIDE or p.data.has("oar"):
			continue
		m.list.append([p, null])
	m.man = clampf(float(masts[0].xf.origin.x) - 1.6, -float(q.l) * 0.2, float(q.l) * 0.3) if not masts.is_empty() else 0.0
	return m


## Штаги с кливерами и стакселями.
static func _jibs(gear: Array, s: Yard.Ship, masts: Array, d: Draft, q: Dictionary) -> void:
	var list := masts.duplicate()
	list.sort_custom(func(a: Build.Piece, b: Build.Piece) -> bool: return a.xf.origin.x > b.xf.origin.x)
	var bow: Build.Piece = null
	for p in s.masts:
		if p.data.get("step", "") == "bow":
			bow = p
	for p: Build.Piece in list + ([bow] if bow else []):
		if not p.data.has("rid"):
			p.data.rid = Rig.fresh()
	Shipwright._stays(gear, list, bow, func(x: float) -> float: return d.deck(x), q.jibs)


static func _long(a: Vector3, b: Vector3, w: float) -> Transform3D:
	var x := b - a
	var len := maxf(x.length(), 0.01)
	x /= len
	var z := x.cross(Vector3.UP if absf(x.y) < 0.95 else Vector3.RIGHT).normalized()
	return Transform3D(Basis(x * len, z.cross(x) * w, z * w), (a + b) * 0.5)


## Рей или гик с парусом, как их ставит Rig._pose_spar, при ровном попутном ветре.
static func _spar(m: Model, p: Build.Piece, sail: bool) -> void:
	var t := p.xf
	var L := p.size.x
	var d := t.basis.x
	var out := d.cross(Vector3.UP).normalized()
	if out.x < 0.0:
		out = -out
	var h := float(p.data.sail.h) if sail else 0.0
	var swell := minf(L, 9.0) * 0.15
	if p.fix == "yard" or p.item == "yard":
		t.origin.y += float(p.data.get("lift", 0.0))
		m.rig.append(["spar", Transform3D(t.basis * Basis.from_scale(p.size), t.origin), false])
		if sail:
			m.rig.append([Rig.cloth(p), Transform3D(Basis(Vector3.FORWARD * -L * 0.92, Vector3.UP * h, Vector3.RIGHT * swell), t.origin - Vector3(0, p.size.y * 0.5, 0)), true])
		return
	var o_ := t.origin - d * L * 0.5
	if sail and p.data.sail.has("cut"):
		var q := Rig.oblique_at(p, o_, d, 1.0, swell)
		m.rig.append([str(p.data.sail.cut), q.sail, true])
		m.rig.append(["spar", _long(q.a, q.b, q.w), false])
		return
	m.rig.append(["spar", Transform3D(t.basis * Basis.from_scale(p.size), t.origin), false])
	if sail:
		o_ += d * 0.10 + Vector3(0, p.size.y * 0.5, 0)
		m.rig.append(["gaff", Transform3D(Basis(d * L * 0.94, Vector3.UP * h, d.cross(Vector3.UP).normalized() * swell * 0.6), o_), true])
		m.rig.append(["spar", _long(o_ + Vector3.UP * (h * 0.70 + 0.06), o_ + d * L * 0.70 + Vector3.UP * (h + 0.10), 0.10), false])


## Канат нитью, а у штага - ещё и кливер на нём.
static func _cable(m: Model, p: Build.Piece, gear: Array, s: Yard.Ship) -> void:
	var by := {}
	for k: Build.Piece in s.masts + s.ribs + s.decks + gear:
		if k.data.has("rid"):
			by[int(k.data.rid)] = k
	var a: Build.Piece = by.get(int(p.data.a[0]))
	var b: Build.Piece = by.get(int(p.data.b[0]))
	if a == null or b == null:
		return
	var u := a.xf * Vector3(p.data.a[1], p.data.a[2], p.data.a[3])
	var v := b.xf * Vector3(p.data.b[1], p.data.b[2], p.data.b[3])
	m.rig.append(["tube", _long(u, v, 0.05), false])
	if p.data.has("sail"):
		# Как в Rig.jib.
		var lo := v if v.y < u.y else u
		var hi := u if v.y < u.y else v
		var luff := (hi - lo) * 0.84
		var foot := luff * Vector3(1, 0, 1) * 0.92 + Vector3(0, luff.y * 0.10, 0)
		m.rig.append(["slant", Transform3D(Basis(foot, luff, foot.cross(luff).normalized() * foot.length() * 0.14), lo.lerp(hi, 0.06)), true])


## Собрать сетки в новых красках. Первый раз лепятся все детали, потом - лишь те, у кого цвет сменился.
static func coat(m: Model, paint: Dictionary) -> Array:
	var d := m.d
	d.o.paint = paint.duplicate()
	d.o.on.paint = true
	var crown_line := d.crowns()
	if m.soup == null:
		m.soup = Shaped.Soup.new()
	var all := m.soup
	var fresh := all.v.is_empty()
	for i in m.list.size():
		var p: Build.Piece = m.list[i][0]
		var want := d.coat(p, crown_line[0], crown_line[1])
		var now := {}
		for k: String in ["paint", "lining", "paints"]:
			if want.has(k):
				now[k] = want[k]
		var flag := str(p.data.get("form", "")) == "flag"
		var stamp := var_to_str(now)
		if not fresh and str(m.list[i][1]) == stamp or not fresh and flag:
			continue
		m.list[i][1] = stamp
		if not flag:
			for k: String in ["paint", "lining", "paints"]:
				p.data.erase(k)
			p.data.merge(now, true)
		var one := _soup_of(p)
		if fresh:
			m.from.append(all.v.size())
			all.v.append_array(one[0])
			all.n.append_array(one[1])
			all.c.append_array(one[2])
			all.uv.append_array(one[3])
		else:
			var at := m.from[i]
			var c: PackedColorArray = one[2]
			for k in c.size():
				all.c[at + k] = c[k]
	var hull := Shaped.to_mesh(all)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var linen := Color(Rig.LINEN if str(paint.get("sail", "")) == "" else str(paint.sail))
	for q: Array in m.rig:
		Quarter._add(v, n, c, uv, Rig._mesh_of(q[0]), q[1], Basis.IDENTITY, linen if q[2] else Rig.HEMP if q[0] == "tube" else Color.WHITE)
	for i in uv.size():
		uv[i].x = 0.0 if uv[i].x > 14.5 and uv[i].x < 15.5 else uv[i].x
	var sails := ArrayMesh.new()
	if not v.is_empty():
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = uv
		sails.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if fresh:
		m.box = hull.get_aabb().merge(sails.get_aabb()) if not v.is_empty() else hull.get_aabb()
		m.line = _outline(m.box, [all.v, v])
	return [hull, sails]


## Сетка одной детали в осях киля: [вершины, нормали, цвета, рисунок].
static func _soup_of(p: Build.Piece) -> Array:
	if p.data.has("form"):
		var g := Shaped._gather([p], Transform3D.IDENTITY, 1, {p: [null, Shaped.soup(p.item, p.size, p.data, false, true)]})
		return [g.v, g.n, g.c, g.uv]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var def: Dictionary = Items.get_def(p.item)
	if p.item == "mast":
		Quarter._add(v, n, c, uv, Rig._mesh_of("mast"), Spars.shown(p), p.xf.basis, Paint.over(Color(str(p.data.paint)), Rig._mesh_of("mast"), "rig_mast") if p.data.has("paint") else Color.WHITE)
		var up := Shaped.Soup.new()
		Spars.carve(up, p, Vector3.RIGHT)
		v.append_array(up.v)
		n.append_array(up.n)
		c.append_array(up.c)
		uv.append_array(up.uv)
	elif def.has("part"):
		var mesh := Build.far_mesh(p.item, def.part.mesh)
		if G.has_mesh(mesh) and Quarter._arrays.has(G.mesh(mesh)):
			var real: bool = def.part.get("real", false)
			Quarter._add(v, n, c, uv, G.mesh(mesh), p.xf * Transform3D(Basis.IDENTITY if real else Basis.from_scale(p.size), Vector3(0, -p.size.y * 0.5, 0) if real else Vector3.ZERO), p.xf.basis, Color.WHITE)
	return [v, n, c, uv]


static func _outline(box: AABB, lists: Array) -> PackedVector2Array:
	var c := box.get_center()
	const N := 14
	var far := PackedFloat32Array()
	far.resize(N)
	far.fill(-1.0)
	for l: PackedVector3Array in lists:
		for i in range(0, l.size(), 2):
			var p := l[i]
			var k := clampi(int((p.y - box.position.y) / maxf(box.size.y, 0.01) * N), 0, N - 1)
			far[k] = maxf(far[k], Vector2(p.x - c.x, p.z - c.z).length_squared())
	var out := PackedVector2Array()
	for k in N:
		if far[k] >= 0.0:
			out.append(Vector2(box.position.y + box.size.y * k / N, sqrt(far[k])))
			out.append(Vector2(box.position.y + box.size.y * (k + 1) / N, sqrt(far[k])))
	return out


# --- окно


func _ready() -> void:
	resized.connect(func() -> void: _again = 2)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_port = SubViewport.new()
	_port.own_world_3d = true
	_port.transparent_bg = true
	_port.msaa_3d = Viewport.MSAA_4X
	_port.positional_shadow_atlas_size = 0
	_port.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_port)
	_cam = Camera3D.new()
	_cam.fov = 26.0
	_cam.far = 600.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	_cam.environment = env
	_port.add_child(_cam)
	_cam.make_current()
	# Высоко над миром: сюда не достают ни тени, ни свет его костров.
	_hull = _node(G.mat("view"))
	_sails = _node(G.mat("view"))
	var pale := StandardMaterial3D.new()
	pale.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pale.albedo_color = Color(0.98, 0.96, 0.90, 0.30)
	pale.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pale.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ghost = _node(pale)
	var sea := StandardMaterial3D.new()
	sea.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sea.albedo_color = Color(0.36, 0.66, 0.72, 0.55)
	sea.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sea = _node(sea)
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.02
	disc.radial_segments = 64
	_sea.mesh = disc
	_man = _node(G.mat("view"))
	_man.mesh = person()
	var t := TextureRect.new()
	t.texture = _port.get_texture()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	t.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(t)
	_wait = Kit.label(Lang.t("Чертим судно..."), 17, Color(Kit.IV, 0.85))
	_wait.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	_wait.offset_top = -30
	_wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wait.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_wait)


func _exit_tree() -> void:
	# Память после закрытия вернуть: остаётся только последняя модель, чтобы открыть страницу снова без ожидания.
	while _made.size() > 1:
		_made.erase(_made.keys()[0])


func _node(m: Material) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.material_override = m
	out.position = Vector3(0, 900.0, 0)
	_port.add_child(out)
	return out


static var _person: ArrayMesh


## Матрос в полный рост, 1,75 м: голова, тулово, руки и ноги округлыми брусками.
static func person() -> ArrayMesh:
	if _person:
		return _person
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q: Array in [[Vector3(0, 1.58, 0), Vector3(0.24, 0.30, 0.26), Color("e2b48c")], [Vector3(0, 1.74, 0), Vector3(0.30, 0.10, 0.32), Color("35566e")], [Vector3(0, 1.12, 0), Vector3(0.28, 0.58, 0.46), Color("f2ecdf")], [Vector3(0, 1.10, 0.31), Vector3(0.17, 0.60, 0.15), Color("f2ecdf")], [Vector3(0, 1.10, -0.31), Vector3(0.17, 0.60, 0.15), Color("f2ecdf")], [Vector3(0, 0.44, 0.12), Vector3(0.21, 0.86, 0.19), Color("35566e")], [Vector3(0, 0.44, -0.12), Vector3(0.21, 0.86, 0.19), Color("35566e")]]:
		Fitted.puff(st, Transform3D(Basis.IDENTITY, q[0]), q[1], q[2], 0.0, 0.05)
	_person = st.commit()
	return _person


func show_ship(q: Dictionary) -> void:
	o = q.duplicate(true)
	if _key != key_of(o):
		_draw_ghost()


func set_paint(p: Dictionary) -> void:
	o.paint = p.duplicate()


## Силуэт по обводам будущего корпуса: борт, штевни и мачты линиями. Готов сразу.
func _draw_ghost() -> void:
	_m = null
	var im := ImmediateMesh.new()
	var y := Yard.Ship.new()
	y.rid = 1
	var data := Yard.default_data({"id": "keel", "l": float(o.l)})
	data.hull = int(o.hull)
	y.keel = Shipwright._piece("keel", Transform3D.IDENTITY, Vector3(float(o.l), Shaped.KEEL.x, Shaped.KEEL.y), data)
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var L := float(o.l)
	var was := []
	for i in 21:
		var x := lerpf(-L * 0.5, L * 0.5, i / 20.0)
		var d := Yard.design(y, clampf(x, -L * 0.49, L * 0.46), float(o.w), float(o.h))
		var now := [Vector3(x, 0.1 if i < 18 else 0.1 + (i - 17) * float(d.h) * 0.12, 0), Vector3(x, float(d.h) * 0.55, float(d.w) * 0.92), Vector3(x, float(d.h), float(d.w))]
		if not was.is_empty():
			for e: float in [-1.0, 1.0]:
				for k in 2:
					for v: Vector3 in [was[k], was[k + 1], now[k], now[k], was[k + 1], now[k + 1]]:
						im.surface_add_vertex(v * Vector3(1, 1, e))
		was = now
	for q: Array in o.masts if not "masts" in o.get("none", []) else []:
		var x := float(q[0]) * L
		for v: Vector3 in [Vector3(-0.18, 0, 0), Vector3(0.18, 0, 0), Vector3(0.0, float(q[1]), 0), Vector3(0, 0, -0.18), Vector3(0, 0, 0.18), Vector3(0.0, float(q[1]), 0)]:
			im.surface_add_vertex(v + Vector3(x, 0, 0))
	im.surface_end()
	_ghost.mesh = im
	_ghost.visible = true
	_hull.visible = false
	_sails.visible = false
	_wait.visible = true
	_again = 2


func _process(_dt: float) -> void:
	if o.is_empty():
		return
	var key := key_of(o)
	var tone := tone_of(o)
	if _key != key or _tone != tone or _m == null:
		var got := cook(o)
		if got and got.hull and (_m != got or _tone != got.tone):
			var first := _m != got
			_m = got
			_key = key
			_tone = got.tone
			_hull.mesh = got.hull
			_sails.mesh = got.sails
			_hull.visible = true
			_sails.visible = true
			_ghost.visible = false
			_ghost.mesh = null
			_wait.visible = false
			_again = 2
			if first:
				ready_.emit(got)
	if _again > 0 and size.x > 1.0:
		_again -= 1
		_shoot()


const FREE := 0.94  # какую долю окна занимает картинка


func _shoot() -> void:
	var box := _m.box if _m else _ghost.get_aabb()
	var c := box.get_center()
	var pts := _m.line.duplicate() if _m else PackedVector2Array([Vector2(box.position.y, box.size.x * 0.5), Vector2(box.end.y, box.size.x * 0.2)])
	_port.size = Vector2i((size * 1.5).clamp(Vector2(64, 64), Vector2(1100, 760)))
	var wide := 0.0
	for q in pts:
		wide = maxf(wide, q.y)
	var sea := (_m.deep if _m else float(o.h) * 0.45) + Shaped.KEEL.x * 0.5
	# Камера чуть сверху; ищем, насколько отойти и куда целить, чтобы весь обвод лёг в окно каким боком ни поверни.
	var tilt := 0.20
	var ty := tan(deg_to_rad(_cam.fov * 0.5)) * FREE
	var tx := ty * float(_port.size.x) / float(_port.size.y)
	var aim := c.y
	var far := 6.0
	for n in 12:
		far = 1.0
		var top := -9.0
		var low := 9.0
		for q in pts:
			var y := (q.x - aim) * cos(tilt)
			var z := (q.x - aim) * sin(tilt)
			for k in 13:
				var a := PI * k / 12.0
				var u := absf(y + q.y * cos(a) * sin(tilt))
				far = maxf(far, maxf(u / ty, q.y * sin(a) / tx) + z - q.y * cos(a) * cos(tilt))
		for q in pts:
			var y := (q.x - aim) * cos(tilt)
			var z := (q.x - aim) * sin(tilt)
			for e: float in [-1.0, 1.0]:
				var v := (y + q.y * e * sin(tilt)) / (far - z + q.y * e * cos(tilt))
				top = maxf(top, v)
				low = minf(low, v)
		aim += (top + low) * 0.5 * far / cos(tilt)
	var to := _hull.position + Vector3(c.x, aim, c.z)
	_cam.look_at_from_position(to + Basis(Vector3.UP, turn) * Vector3(0, sin(tilt), cos(tilt)) * far, to)
	_sea.position = _hull.position + Vector3(c.x, sea, c.z)
	_sea.scale = Vector3(wide * 0.99, 1.0, wide * 0.99)
	# Человек стоит на плотике у борта, лицом к нам: по нему и видно, насколько судно велико.
	var side := Basis(Vector3.UP, turn) * Vector3(0, 0, 1)
	var by := float(o.w) + 1.4
	_man.position = _hull.position + Vector3(c.x + float(o.l) * 0.30 * signf(side.z if absf(side.z) > 0.01 else 1.0), sea + 0.05, by * signf(side.z if absf(side.z) > 0.01 else 1.0))
	_man.rotation.y = turn - PI * 0.5
	_port.render_target_update_mode = SubViewport.UPDATE_ONCE


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and (e as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT or e is InputEventScreenDrag:
		turn -= float(e.relative.x) * 0.008
		_again = maxi(_again, 1)
		accept_event()
