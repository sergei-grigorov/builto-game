class_name Shade
extends SubViewport
## Тени: вид со стороны солнца на всё, что их бросает. Один дешёвый кадр силуэтов вместо карты глубины движка; земля берёт из него
## одну выборку на точку. Неподвижное (слой 10: дома, деревья, суда) снимаем редко, в свою карту _still. Живое (слой 11: люди, звери,
## падающее дерево, вещь в полёте) - каждый кадр поверх неё, поэтому тени людей идут плавно, а стоят как десяток лёгких фигур.

const LAYER := 1 << 9
const LIVE := 1 << 10
const SPAN := 84.0  # метров по стороне
const REACH := 33.0  # дальше тени не видно: она растаяла, см. shade_left в toon.gdshaderinc
const SLACK := 2.5  # на сколько метров можно отойти, прежде чем снимок неподвижного понадобится заново

var _still := SubViewport.new()
var _cam: Camera3D  # снимает неподвижное
var _eye: Camera3D  # и живое, с того же места
var _under: MeshInstance3D  # подложка: снимок неподвижного
var _tick := 0.0
var _on := true
var _was := Vector3.INF  # где были глаза при снимке неподвижного
var _shot := Transform3D()  # откуда он снят
var _y0 := 0.0
var _deck: Vehicle = null  # на чьей палубе стояли: вместе с ней едет и снимок
var _deck_was := Transform3D()
var _odd := false
var _waits := 0  # сколько кадров снимок уже ждёт
var _at := {}  # судно -> где оно было при прошлом снимке


func _init() -> void:
	_cam = _dress(_still, LAYER)
	_still.msaa_3d = Viewport.MSAA_2X
	add_child(_still)
	_eye = _dress(self, LIVE)
	mesh_lod_threshold = 1.7  # точка карты - одиннадцать сантиметров: тела людей берём с погрешностью до девяти, меньше неё. Граней вдвое меньше
	_under = MeshInstance3D.new()
	_under.mesh = QuadMesh.new()
	_under.material_override = G.mat("shade_base")
	_under.material_override.render_priority = Material.RENDER_PRIORITY_MIN  # сперва подложка, потом живое
	_under.extra_cull_margin = 16000.0
	cast(_under, true, true, true)
	_eye.add_child(_under)
	_under.position.z = -2.0


static func _dress(v: SubViewport, layer: int) -> Camera3D:
	v.size = Vector2i(1024, 1024)
	v.render_target_update_mode = SubViewport.UPDATE_DISABLED
	v.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	v.positional_shadow_atlas_size = 0
	# Общая чёткость картинки (scaling_3d) относилась и к картам: их рисовали мельче и растягивали лишним проходом.
	RenderingServer.viewport_set_scaling_3d_scale(v.get_viewport_rid(), 1.0)
	var c := Camera3D.new()
	c.projection = Camera3D.PROJECTION_ORTHOGONAL
	c.size = SPAN
	c.near = 1.0
	c.far = 260.0
	c.cull_mask = layer
	# Снимок делается в том же кадре, где сдвинута камера: со сглаживанием движения она отставала бы, и тени на ходу дрожали.
	c.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	c.environment = env
	v.add_child(c)
	return c


func _ready() -> void:
	_cam.make_current()
	_eye.make_current()
	G.mat("shade_base").set_shader_parameter("base", _still.get_texture())
	for m: String in Terrain.PAINTED + ["multi:built", "house", "melt", "built", "clean", "lite"]:
		G.mat(m).set_shader_parameter("shade_map", get_texture())


func setup(on: bool, side: int) -> void:
	_on = on
	if size.x != side:
		size = Vector2i(side, side)
		_still.size = size
	_tick = 0.0
	_calm = TAIL
	_under.visible = on
	_eye.cull_mask = LIVE if on else 0
	if not on:
		# Пустая карта: тени нигде нет.
		RenderingServer.global_shader_parameter_set("shade_x", Vector4(0, 0, 0, -9.0))
		RenderingServer.global_shader_parameter_set("shade_y", Vector4(0, 0, 0, -9.0))
		render_target_update_mode = SubViewport.UPDATE_ONCE


## Каждый кадр. Карта неподвижного привязана к месту, поэтому тени деревьев и домов не дрожат, сколько бы кадров она ни простояла.
func follow(eye: Vector3, sun: Vector3) -> void:
	if not _on:
		return
	var dt := get_process_delta_time()
	_tick -= dt
	shot = false
	var ride := _ride()
	var seen := ride.affine_inverse() * eye  # на ходу судна снимок едет вместе с палубой, и отошли мы от него, только если идём по ней
	var moved: bool = G.player != null and G.player.deck != _deck
	if _tick <= 0.0 or seen.distance_squared_to(_was) > SLACK * SLACK or moved:
		# Снимок - самый тяжёлый проход теней. В кадре, где и без него встала новая земля или дом, он ждёт следующего, но не дольше трёх.
		if not moved and _waits < 3 and _was != Vector3.INF and G.spare(G.SHARE, 0) < G.us(G.SHARE) / 2:
			_waits += 1
		else:
			_waits = 0
			_shoot(eye, sun)
			ride = Transform3D()
	_eye.global_transform = ride * _shot
	_aim()
	# При частом кадре живое снимаем через один: тридцати раз в секунду теням хватает.
	_odd = not _odd
	drawn = (_odd or dt > 0.024 or shot) and (_stirred(eye) or shot)
	if drawn:
		render_target_update_mode = SubViewport.UPDATE_ONCE


static var _lives: Dictionary = {}  # номер узла, чья тень живая
static var stir := 0  # в каком кадре у кого-то рядом двинулась кость, см. Limbs
var _melted: Dictionary = {}  # кого убрали из снимка: тень растаяла
var _seen_as := 0  # где все стояли в прошлом снимке живого
var _seen_from := Transform3D()
var _drew := -1  # в каком кадре он сделан
var _calm := 0  # сколько ещё снимать после последнего движения: сглаживание доводит узлы до места кадр-другой
const TAIL := 3


var _sizes: Dictionary = {}  # сетка -> поперечник


## Поперечник вещи. Спрашиваем раз на сетку: рамку знает видеосервер, и на отдельном потоке каждый такой вопрос останавливает главный.
func _long(n: MeshInstance3D) -> float:
	var m := n.mesh
	if m == null:
		return 0.0
	var id := m.get_instance_id()
	if not _sizes.has(id):
		if _sizes.size() > 400:
			_sizes.clear()
		_sizes[id] = m.get_aabb().size.length()
	return _sizes[id]


## Изменилось ли в живых тенях хоть что-то с прошлого снимка. Заодно те, чья тень уже растаяла, в снимок больше не идут.
func _stirred(eye: Vector3) -> bool:
	var sum := 0
	var restless := false
	for id: int in _lives.keys():
		var n := instance_from_id(id) as GeometryInstance3D
		if n == null:
			_lives.erase(id)
			_melted.erase(id)
			continue
		if not n.layers & LIVE and not _melted.has(id) or not n.is_visible_in_tree():
			continue
		var at := n.global_transform
		var up := n.get_parent()
		if n is MeshInstance3D and not up is Limbs and not up is LooseItem:  # эти, как и множества, решают за себя сами
			var far := Vector2(at.origin.x - eye.x, at.origin.z - eye.z).length() > REACH + 6.0 + _long(n) * at.basis.get_scale().x
			if far != _melted.has(id):
				if far:
					_melted[id] = true
					n.layers &= ~LIVE
				else:
					_melted.erase(id)
					n.layers |= LIVE
		if not n.layers & LIVE:
			continue
		if n is MultiMeshInstance3D:
			restless = true  # что внутри множества, отсюда не видно
		sum = hash([sum, id, at, (n as MeshInstance3D).mesh if n is MeshInstance3D else null])
	if sum != _seen_as or restless or stir >= _drew or not _eye.global_transform.is_equal_approx(_seen_from):
		_calm = TAIL
	_seen_as = sum
	_seen_from = _eye.global_transform
	if _calm <= 0:
		return false
	_calm -= 1
	_drew = Engine.get_process_frames()
	return true


var shot := false  # в этом кадре переснято неподвижное
var drawn := false  # и живое


## Насколько уехала палуба с тех пор, как сделан снимок.
func _ride() -> Transform3D:
	return _deck.get_global_transform_interpolated() * _deck_was.affine_inverse() if is_instance_valid(_deck) and _deck.is_inside_tree() else Transform3D()


## Снять неподвижное заново.
func _shoot(eye: Vector3, sun: Vector3) -> void:
	Laps.made(&"снимок теней")
	# Солнце идёт, и длинная тень едет быстрее короткой: снимаем так часто, чтобы её край сдвигался меньше чем на полточки карты.
	_tick = 0.2 if _busy(eye) else clampf(0.88 * sun.y * sun.y, 0.2, 0.7)
	_was = eye
	_deck = G.player.deck if G.player else null
	if _deck:
		_deck_was = _deck.get_global_transform_interpolated()
	var b := Basis.looking_at(-sun, Vector3.UP if absf(sun.y) < 0.99 else Vector3.RIGHT)
	# Середина держится за сетку точек карты, иначе края теней дрожат на ходу.
	var texel := SPAN / size.x
	var c := b.inverse() * eye
	c = b * Vector3(snappedf(c.x, texel), snappedf(c.y, texel), c.z)
	_shot = Transform3D(b, c + sun * 130.0)
	_cam.global_transform = _shot
	# Вдоль луча берём только то, чья тень ещё не растаяла: при низком солнце в снимок попадала половина города.
	var flat := (REACH + SLACK + 1.0) * sqrt(maxf(0.0, 1.0 - sun.y * sun.y)) + 2.0
	for k: Camera3D in [_cam, _eye]:
		k.near = maxf(1.0, 130.0 - flat - 60.0 * absf(sun.y))  # мачты и деревья выше 60 м не бывают
		k.far = 130.0 + flat + 40.0 * absf(sun.y)
	_y0 = eye.y
	shot = true
	_still.render_target_update_mode = SubViewport.UPDATE_ONCE


## Рассказать шейдерам, где на карте какое место.
func _aim() -> void:
	var t := _eye.global_transform
	var c := t.origin
	var bx := t.basis.x / SPAN
	var by := -t.basis.y / SPAN
	RenderingServer.global_shader_parameter_set("shade_x", Vector4(bx.x, bx.y, bx.z, 0.5 - bx.dot(c)))
	RenderingServer.global_shader_parameter_set("shade_y", Vector4(by.x, by.y, by.z, 0.5 - by.dot(c)))
	var lift := (_ride() * _was).y - _was.y if _deck else 0.0
	RenderingServer.global_shader_parameter_set("shade_y0", _y0 + lift)
	G.mat("shade_base").set_shader_parameter("feet", _y0 + lift - 1.6)


## Рядом что-то неподвижное меняется: строят, рубят, проходит судно.
func _busy(eye: Vector3) -> bool:
	if G.player == null or G.player.hands.busy or G.flora.parting(eye):
		return true
	var go := false
	for v: Node in G.game.vehicles.get_children():
		# По месту, а не по скорости: суда города водят по часам, скорости у них нет.
		if v is Vehicle and v != G.player.deck and (v as Vehicle).global_position.distance_squared_to(eye) < 3600.0:
			var id := v.get_instance_id()
			var p := (v as Vehicle).global_position
			go = go or p.distance_squared_to(_at.get(id, p)) > 0.0025
			_at[id] = p
	return go


## Снять всё сейчас же: замерам и проверкам.
func fresh() -> void:
	_calm = TAIL
	_still.render_target_update_mode = SubViewport.UPDATE_ONCE
	render_target_update_mode = SubViewport.UPDATE_ONCE


## Бросает ли предмет тень. only - сам не виден, видна только тень. live - движется: его тень снимаем каждый кадр.
static func cast(n: GeometryInstance3D, on: bool, only := false, live := false) -> void:
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var own := LIVE if live else LAYER
	n.layers = own if only else 1 | (own if on else 0)
	if live and on:
		_lives[n.get_instance_id()] = true
