class_name HouseView
extends Control
## Картинка дома: модель из тех же деталей, какие положат люди. Кадр снимается, только когда дом сменился или его повернули пальцем.
## Ту же модель показывает призрак на месте: см. HouseGhost.

const KEEP := 8  # сколько последних моделей помнить

static var _made: Dictionary = {}  # заказ -> [сетка, чертёж, обвод: см. _outline, сетка для картинки: см. _trim]
static var _cooking := ""

var o: Dictionary = {}
var _port: SubViewport
var _cam: Camera3D
var _house: MeshInstance3D
var _floor: MeshInstance3D  # лужайка
var _man: MeshInstance3D  # рядом с домом - для роста
var _soil: MeshInstance3D  # земля под ней
var _line := PackedVector2Array()
var _wait: Label
var _key := ""
var _turn := 0.62
var _again := 0  # сколько кадров ещё снимать: в первом материал может быть не готов


static func key_of(q: Dictionary) -> String:
	return "%s %s %s %d %d %s %s %s %s %s" % [q.kind, q.wall, q.roof, q.size, q.floors, q.porch, q.cellar, q.get("tone", 0), q.get("paint", ""), q.get("leaf", "")]


## Модель и чертёж этого дома на ровном месте. Лепит рабочий поток; пока не готово - пусто.
static func cook(q: Dictionary) -> Array:
	var key := key_of(q)
	if _made.has(key):
		return _made[key]
	if _cooking != "":
		return []
	var h := CabinPlan.make(q)
	var parts: Array = (h.parts as Array).filter(func(e: Array) -> bool: return not str(e[0]).begins_with("@") and e[4] != "base")
	for i in 40:
		if Quarter._ready_for(parts):
			break
	_cooking = key
	var foot := Vector2(float(h.hx) + CabinPlan.RIM, float(h.hz) + CabinPlan.RIM) * 2.0
	G.job(func() -> void:
		var m := Quarter.bake(parts, false, foot)
		var flat := _trim(m)
		var line := _outline(flat)
		(func() -> void:
			_cooking = ""
			while _made.size() >= KEEP:
				_made.erase(_made.keys()[0])
			_made[key] = [m, h, line, flat]).call_deferred())
	return []


## Фундамент уходит в землю почти на два метра: на склоне он нужен, а на картинке торчал бы из-под лужайки. Подрезан по землю.
static func _trim(m: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for i in m.get_surface_count():
		var a := m.surface_get_arrays(i)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for k in v.size():
			v[k].y = maxf(v[k].y, LAWN - 0.10)
		a[Mesh.ARRAY_VERTEX] = v
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, m.surface_get_format(i))
	return out


## Обвод дома, как если бы он крутился на гончарном круге: [высота, самый большой радиус] по слоям. По нему кадр подбирают один раз на
## все повороты, и крыша с крыльцом не вылезают за край, каким боком ни поверни.
static func _outline(m: Mesh) -> PackedVector2Array:
	var box := m.get_aabb()
	var c := box.get_center()
	const N := 14
	var far := PackedFloat32Array()
	far.resize(N)
	far.fill(-1.0)
	for i in m.get_surface_count():
		for p: Vector3 in m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			var k := clampi(int((p.y - box.position.y) / maxf(box.size.y, 0.01) * N), 0, N - 1)
			far[k] = maxf(far[k], Vector2(p.x - c.x, p.z - c.z).length_squared())
	var out := PackedVector2Array()
	for k in N:
		if far[k] >= 0.0:
			# Слой берут с обоих краёв: точка могла быть и под ним, и над ним.
			out.append(Vector2(box.position.y + box.size.y * k / N, sqrt(far[k])))
			out.append(Vector2(box.position.y + box.size.y * (k + 1) / N, sqrt(far[k])))
	return out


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
	_cam.fov = 32.0
	_cam.far = 200.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	_cam.environment = env
	_port.add_child(_cam)
	_cam.make_current()
	# Высоко над миром: сюда не достают ни тени, ни свет его костров.
	_house = MeshInstance3D.new()
	_house.material_override = G.mat("multi:built")
	_house.position = Vector3(0, 900.0, 0)
	_port.add_child(_house)
	# Человек у двери: по нему видно, велик ли дом.
	_man = MeshInstance3D.new()
	_man.mesh = Figures.body_mesh("man1")
	var skin := StandardMaterial3D.new()
	skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	skin.vertex_color_use_as_albedo = true
	_man.material_override = skin
	_man.visible = false
	_port.add_child(_man)
	_floor = _disc(1.0, 0.985, 0.12, Color("93b35e"))
	_soil = _disc(0.985, 0.88, 0.42, Color("5c4128"))
	var t := TextureRect.new()
	t.texture = _port.get_texture()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	t.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(t)
	_wait = Kit.label(Lang.t("Рисуем дом..."), 17, Color(Kit.IV, 0.8))
	_wait.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wait.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_wait)


func _disc(top: float, low: float, high: float, tone: Color) -> MeshInstance3D:
	var disc := CylinderMesh.new()
	disc.top_radius = top
	disc.bottom_radius = low
	disc.height = high
	disc.radial_segments = 56
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = tone
	var out := MeshInstance3D.new()
	out.mesh = disc
	out.material_override = m
	_port.add_child(out)
	return out


func show_house(q: Dictionary) -> void:
	o = q.duplicate()
	_inside = []


var _inside: Array = []  # обстановка комнаты вместо дома: [детали, комната]


## Комната изнутри, как в кукольном доме: пол, две дальние стены и вся обстановка. key - чтобы не лепить её заново.
func show_room(list: Array, room: Dictionary, key: String) -> void:
	o = {"room": key}
	_inside = [list, room]


static func _doll(list: Array, room: Dictionary) -> ArrayMesh:
	var s := Shaped.Soup.new()
	var c: Vector3 = room.c
	var h: Vector2 = room.half
	Nooks._b(s, c - Vector3(0, 0.05, 0), Vector3(h.x * 2.0 + 0.2, 0.10, h.y * 2.0 + 0.2), Color("e3bd88"))
	# Стена у двери и правая сняты: с той стороны и смотрят.
	Nooks._b(s, c + Vector3(0, 1.15, h.y + 0.06), Vector3(h.x * 2.0 + 0.2, 2.30, 0.10), Color("ece0c8"), 0.0)
	Nooks._b(s, c + Vector3(h.x + 0.06, 1.15, 0), Vector3(0.10, 2.30, h.y * 2.0 + 0.2), Color("e4d5b8"), 0.0)
	for q: Array in list:
		var x: Transform3D = q[1]
		var size: Vector3 = q[2]
		var low := x * Transform3D(Basis.IDENTITY, Vector3(0, -size.y * 0.5, 0))
		if (q[3] as Dictionary).has("nook"):
			s.v.append_array(low * Nooks.soup(q[3].nook).v)
			s.n.append_array(Transform3D(x.basis, Vector3.ZERO) * Nooks.soup(q[3].nook).n)
			s.c.append_array(Nooks.soup(q[3].nook).c)
			s.uv.append_array(Nooks.soup(q[3].nook).uv)
		elif (q[3] as Dictionary).has("fire"):
			if q[0] == "stove":
				Nooks._b(s, x.origin + Vector3(0, 0.47, 0), Vector3(0.98, 0.94, 0.98), Nooks.LIME, 0.0)
				Nooks._b(s, x * Vector3(0, 0.30, -0.48), Vector3(0.40, 0.36, 0.08), Color("4b3a34"), 0.0)
			else:
				Nooks._egg(s, x.origin + Vector3(0, 0.08, 0), Vector3(0.34, 0.12, 0.30), Color("d9722e"))
		elif size.y > 0.2:
			Nooks._b(s, x.origin, size, Color("a9693a"))
	s.uv2.clear()
	return Shaped._welded(s)


func _process(_dt: float) -> void:
	if o.is_empty():
		return
	if not _inside.is_empty():
		if _key != o.room:
			_key = o.room
			_wait.visible = false
			_house.material_override = G.mat("solid")
			_house.mesh = _doll(_inside[0], _inside[1])
			_line = _outline(_house.mesh)
			_floor.visible = false
			_soil.visible = false
			_again = 3
		if _again > 0 and size.x > 1.0:
			_again -= 1
			_shoot()
		return
	if _key == key_of(o):
		if _again > 0 and size.x > 1.0:
			_again -= 1
			_shoot()
		return
	var got := cook(o)
	_wait.visible = got.is_empty()
	if got.is_empty():
		return
	_key = key_of(o)
	_house.material_override = G.mat("multi:built")
	_floor.visible = true
	_soil.visible = true
	_house.mesh = got[3]
	var r: Rect2 = got[1].foot
	var door := (got[1].rooms[0].door as Vector3).x if not (got[1].rooms as Array).is_empty() else 0.0
	_man.position = _house.position + Vector3(door - 1.5 if door > -1.0 else door + 1.5, LAWN, maxf(r.position.y, -float(got[1].hz) - maxf(float(got[1].front), 0.6) - 0.9))
	_man.rotation.y = 0.3
	_man.visible = true
	_line = got[2]
	_again = 2
	_shoot()


const LAWN := -0.16  # где земля у дома на картинке, от его пола
const FREE := 0.93  # какую долю окна занимает картинка: остальное - поля


func _shoot() -> void:
	var box := _house.mesh.get_aabb()
	var c := box.get_center()
	var r := Vector2(size.x, size.y)
	_port.size = Vector2i((r * 1.5).clamp(Vector2(64, 64), Vector2(960, 640)))
	# Лужайка шире самого широкого места дома, вместе с крыльцом и галереей.
	var wide := 0.0
	for q in _line:
		wide = maxf(wide, q.y)
	wide = wide * 1.08 + 0.55
	var pts := _line.duplicate()
	pts.append(Vector2(LAWN, wide))
	pts.append(Vector2(LAWN - 0.45, wide * 0.93))
	# Камера смотрит чуть сверху; ищем, насколько отойти и куда целить, чтобы весь обвод лёг в окно.
	var tilt := atan(0.42)
	var ty := tan(deg_to_rad(_cam.fov * 0.5)) * FREE
	var tx := ty * float(_port.size.x) / float(_port.size.y)
	var aim := c.y
	var far := 6.0
	for n in 12:
		far = 1.0
		for q in pts:
			var y := (q.x - aim) * cos(tilt)
			var z := (q.x - aim) * sin(tilt)  # чем выше точка, тем она ближе к камере
			for k in 13:
				var a := PI * k / 12.0
				var u := absf(y + q.y * cos(a) * sin(tilt))
				far = maxf(far, maxf(u / ty, q.y * sin(a) / tx) + z - q.y * cos(a) * cos(tilt))
		var top := -9.0
		var low := 9.0
		for q in pts:
			var y := (q.x - aim) * cos(tilt)
			var z := (q.x - aim) * sin(tilt)
			for e: float in [-1.0, 1.0]:
				var v := (y + q.y * e * sin(tilt)) / (far - z + q.y * e * cos(tilt))
				top = maxf(top, v)
				low = minf(low, v)
		aim += (top + low) * 0.5 * far / cos(tilt)
	var to := _house.position + Vector3(c.x, aim, c.z)
	_cam.look_at_from_position(to + Basis(Vector3.UP, _turn) * Vector3(0, sin(tilt), -cos(tilt)) * far, to)
	_floor.position = _house.position + Vector3(c.x, LAWN - 0.06, c.z)
	_soil.position = _house.position + Vector3(c.x, LAWN - 0.12 - 0.21, c.z)
	_floor.scale = Vector3(wide, 1.0, wide)
	_soil.scale = _floor.scale
	_port.render_target_update_mode = SubViewport.UPDATE_ONCE


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and (e as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT or e is InputEventScreenDrag:
		_turn -= float(e.relative.x) * 0.008
		if _house.mesh:
			_shoot()
		accept_event()
