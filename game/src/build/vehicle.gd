class_name Vehicle
extends RigidBody3D
## Судно или повозка, собранные из обычных деталей. Держится на воде по настоящему объёму корпуса,
## набирает воду через пробоины и тонет; затонувшее остаётся лежать на дне.

const CELL := 0.4
const GUN_BAY := 6.0  # м борта на одну кучку пушек

var parts: Array[Build.Piece] = []  # xf - местное положение
var water := 0.0  # кубометры в трюме
var moored := false
var led := false  # идёт в строю эскадры
var _grip := 1.0  # держат ли якоря
var berth_by: Array[Vector3] = []  # через какие места туда идти: вокруг конца причала, а не сквозь него
var _haul_best := 1e9  # ближе всего к месту за последнее время и сколько уже не приближается
var _haul_idle := 0.0
var _aground := 0.0
var berth := Vector3.INF  # деревенское: сойдёт на воду - его подтянут сюда, к причалу, и поставят на якорь
var sunk := false
var struck := -9.0  # когда в него последний раз попали ядром
var folk := ""  # чьё судно: номер деревни, пусто - игрока
var tow: Array = []  # путь, по которому судно ведут канатами
var tow_slip := -1
var helpers: Squad = null  # чья артель его спускает, если не отряд игрока
var hands_on: Haulers = null  # люди у канатов: без них судно на берегу и у стапеля не сдвинется
var _down := 0  # спуск не кончен: 1 - толкают, 2 - стоит на полозьях
var _led := false  # только что сошло со стапеля: к причалу его ведут канатами с берега
var hauled := 0.0  # м/с, с которой его сейчас толкают
var foul := 0.0  # как обросло днище, от 0 до 1
var lost := false
var driven := false
var throttle := 0.0
var _cols := PackedFloat32Array()
var _solid: Array[Vector4] = []  # x, y, z, объём; снизу вверх
var _solid_sum := 0.0
var _solid_reach := Vector2.ZERO  # докуда дерево тянется вбок и вдоль от начала осей
var _owner: Dictionary = {}  # владелец формы -> деталь
var _mm: Dictionary = {}
var battery := Battery.new(self)  # пушечные люки и пушки у них
var _hewn: Dictionary = {}
var _forms: Dictionary = {}
var _look := 0.0
var _guns := AABB()  # где стоят пушки большого судна
var bilge := Bilge.new()
var surge := Surge.new()  # волна в открытые пушечные люки
var _dirty := true
var _hull_dirty := true
var _area := 0.0
var _room := 0.0
var _sail := 0.0
var _wheels: Array[Build.Piece] = []
var team: Array[Creature] = []  # запряжённые звери
var _team_say := 0
var _anchor := false
var _steer := 0.0
var rows: Array[Rowing] = []  # пары вёсел
var held := false  # вытащили на берег
var row_power := 0.0  # -1..1: как гребут сейчас
var rowed := 0.0  # сколько секунд ещё машут вёслами гребцы деревни
var _paddle := 0.0
var _paddle_dir := Vector3.ZERO
var _paddle_n := 420.0  # с какой силой, Н
var _tick := 0.0
var _leak_say := 0.0
var _forward := Vector3(0, 0, -1)
var _len := 2.0
var _wide := 1.0
var _speed_in := Vector3.ZERO
var _afloat := false
var _calm := 0.0
var _had := 0.0  # сколько воздуха вмещал целый корпус
var _soak := 0.0  # насколько набухло дерево
var rig := Rig.new()
var _strain := 0.0
var _stones := 0.0
var _slip := 0.0
var _slip_dir := Vector3.ZERO
var _hurt_t := 0
var climbs: Array[Build.Piece] = []  # трапы, верёвки и ванты
var deck_line: DeckLine = null  # канат или шесты, за которыми стоит палубная команда
var pilot: Pilot = null  # кто выводит его из гавани
var kedge: Kedge = null  # завозят верп
var weigh := {}  # якорь выбирают или отдают: см. Weigh
var side_ladder: SideLadder = null  # верёвочный трап за бортом
var falls := {}  # шлюпку спускают или поднимают: см. Falls
var trap := false  # на своём судне трап велено держать спущенным
var _rudder: Build.Piece = null
var _fin: MeshInstance3D
var _tie: MeshInstance3D  # вязка плота
var _keeled := false
var deck_kg := 0.0  # груз на палубе у люка, который ещё не опустили в трюм
var _hull_kg := 0.0  # вес судна без груза и сумма моментов: груз кладут часто, а обмерять корпус заново дорого
var _hull_c := Vector3.ZERO
var _load_dirty := false
var adrift: Adrift = null  # незакреплённый груз в качку: ползёт, катится, бьёт
var abode: Abode = null  # обжитая палуба и трюм: рисуются, только когда смотрят изнутри
var rev := 0  # растёт, когда меняется само судно, а не груз на нём: по нему помнят настилы, места в трюме, люк


static func launch(q: Build.Piece) -> void:
	if Scaffold.holds(q):
		return
	var rails := Slip.survey(q.id)
	var slip: bool = not rails.is_empty() and not (rails.rails as Array).is_empty()
	var keel := 0.0
	var ids := G.build.structure.cluster(q.id, Slip.LIMIT)
	for id in ids:
		if (G.build.parts[id] as Build.Piece).data.get("form", "") == "keel":
			keel = maxf(keel, (G.build.parts[id] as Build.Piece).size.x)
	# Доска судна, которая к соседним не приросла, осталась бы висеть над берегом: своё уходит всё.
	var own := Yard.ship_of(q) if q.data.get("form", "") == "keel" or q.data.has("keel") else null
	if own != null and own.host == null:
		var had := {}
		for id in ids:
			had[id] = true
		for p in Yard._kin(own.keel.xf.origin, own.rid):
			if not had.has(p.id) and not p.data.has("scaf"):
				ids.append(p.id)
	if keel > BOAT and not slip:
		G.say(Lang.t("Киль %s м: такое судно спускают только со стапеля. Уложи секции под киль до самой воды: они делаются из кучи в 3 бревна") % G.fmt(keel), "bad")
		return
	if ids.size() >= Slip.LIMIT:
		G.say(Lang.t("Слишком большая постройка: она срослась с чем-то рядом"), "bad")
		return
	# Стапели остаются на берегу: это опоры на земле, без которых корпус не теряет объёма.
	var up: Array[int] = []
	var down: Array[int] = []
	for id in ids:
		var p: Build.Piece = G.build.parts[id]
		if p.data.has("scaf"):
			continue  # леса остаются на берегу
		if G.build._grounded(p) and p.item != q.item and (not Shaped.of(p.data) or p.data.form == "slipway"):
			down.append(id)
		else:
			up.append(id)
	var use: Array[int] = up + down
	if not down.is_empty() and up.size() > 3:
		var all := _volume(use)
		var top := _volume(up)
		if all > 0.05 and top > all * 0.92:
			use = up
	var v := from_pieces(use, q)
	if v == null:
		return
	var c := v.global_position
	G.snd.any("creak", 3, c, 2.0)
	G.folk.saw_ship(v)
	if v._wheels.is_empty():
		v.go_water(slip)
	else:
		G.say(Lang.t("Готово: садись за штурвал"), "ok")
	G.game.taught("ship", q.item, c)
	G.hud.tips.did("launch")


## Собрать судно из деталей постройки: они уходят из неё целиком. q - штурвал, если он известен.
static func from_pieces(use: Array[int], q: Build.Piece) -> Vehicle:
	var c := Vector3.ZERO
	var m := 0.0
	for id in use:
		var p: Build.Piece = G.build.parts[id]
		if p.data.has("poly") or p.folk > 0:
			continue
		if p.data.get("form", "") == "keel":
			var sh := G.build.get_node_or_null("Shells%d" % int(p.data.get("rid", 0)))
			if sh:
				sh.queue_free()
			p.data.erase("scaf_plan")
		var w := G.build._props(p).x
		c += p.xf.origin * w
		m += w
	if m <= 0.0:
		return null
	c /= m
	var v := Vehicle.new()
	for id in use:
		if G.build.parts[id].fix == "helm":
			q = G.build.parts[id]
	# Где нос, скажет штурвал, а нет его - киль; у плота нос там, куда смотрит длинное бревно.
	var yaw := _long_yaw(use)
	if q and q.fix == "helm":
		yaw = q.xf.basis.get_euler().y
	else:
		for id in use:
			if G.build.parts[id].data.get("form", "") == "keel":
				var x: Vector3 = G.build.parts[id].xf.basis.x
				yaw = atan2(-x.x, -x.z)
	var base := Transform3D(Basis(Vector3.UP, yaw), c)
	var inv := base.affine_inverse()
	var hot := G.fires.standing(use)
	var list: Array[Build.Piece] = []
	# Реи и канаты уходят вместе с теми деталями, к которым привязаны.
	var rids := {}
	for id in use:
		var p: Build.Piece = G.build.parts[id]
		if p.data.has("poly") or p.folk > 0:
			continue
		list.append(p)
		if p.data.has("rid"):
			rids[int(p.data.rid)] = true
	for p in G.build.rig.spars:
		if rids.has(int(p.data.mast)):
			list.append(p)
			rids[int(p.data.get("rid", 0))] = true
	for p in G.build.rig.lines:
		if rids.has(int(p.data.a[0])) and rids.has(int(p.data.b[0])):
			list.append(p)
	G.build.lifting = true
	for p in list:
		G.build.remove(p.id)
		if SideLadder.stale(p.item, p.data):
			continue
		var n := v._take(p, inv * p.xf)
		v.parts.append(n)
	G.build.lifting = false
	G.game.vehicles.add_child(v)
	v.global_transform = base
	v.reset_physics_interpolation()
	v._setup()
	Dinghy.dress(v, Dinghy.stock(v))
	for f in hot:
		f.ride(v)
	return v


## Съезд со стапеля: дерево по дереву, полозья скользкие. Как поплыло - трение обычное.
func slide(down: Vector3) -> void:
	_slip = 40.0
	var m := PhysicsMaterial.new()
	m.friction = 0.03
	m.rough = false
	physics_material_override = m
	global_position.y += 0.04
	reset_physics_interpolation()
	linear_velocity = down * 0.5
	_slip_dir = down


static func _volume(ids: Array[int]) -> float:
	var xf: Array[Transform3D] = []
	var sz := PackedVector3Array()
	for id in ids:
		var p: Build.Piece = G.build.parts[id]
		if _planky(p):
			xf.append(p.xf)
			sz.append(p.size)
	var h := BuiltoStructure.scan_hull(xf, sz, CELL)
	var v := 0.0
	for i in h.size() / 5:
		v += maxf(0.0, h[i * 5 + 3] - h[i * 5 + 2]) * h[i * 5 + 4]
	return v


static func _planky(p: Build.Piece) -> bool:
	return p.fix == "" and p.stuff != "thatch" and p.item not in ["mast", "trestle"] and p.data.get("form", "skin") in ["skin", "deck", "inner", "keel", "port", "bulk"]


static func _long_yaw(ids: Array[int]) -> float:
	var best := 0.0
	var yaw := 0.0
	for id in ids:
		var p: Build.Piece = G.build.parts[id]
		if p.size.x > best:
			best = p.size.x
			yaw = atan2(p.xf.basis.x.x, p.xf.basis.x.z)
	return yaw


func _take(p: Build.Piece, local: Transform3D) -> Build.Piece:
	p.xf = local
	if p.data.get("form", "") == "port":
		p.view = null  # крышка люка на судне подвижная и рисуется отдельно
		p.away = null
	p.v = self
	p.id = -1
	p.node = null
	p.owner_id = -1
	return p


func _init() -> void:
	collision_layer = G.LAYER_VEHICLE
	collision_mask = G.LAYER_TERRAIN | G.LAYER_BUILD | G.LAYER_TREE | G.LAYER_VEHICLE
	linear_damp = 0.05  # у судна с килем - ноль: воду считаем сами
	angular_damp = 0.5
	contact_monitor = true
	max_contacts_reported = 24  # матросы на палубе тоже касания: при шести удар о камень или таран среди них терялся
	can_sleep = true
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	add_child(rig)


var guise: Node3D = null  # временный вид целиком, пока корпус лепят


## Корпус слеплен и стоит: его можно показывать и копировать.
func formed() -> bool:
	return not _dirty and not _moulding


## Судно вошло в мир, а его ещё не видно: корпус лепят, и временного вида вместо него нет. Людям на нём стоять пока не на чем.
func bare() -> bool:
	return not visible and guise == null and has_meta("raw")


var _moulding := false  # хотя бы один корпус ещё в рабочем потоке


## Только что вошло в мир: пока корпус не слеплен и не поставлен, судна не видно, иначе на кадр показались бы одни снасти.
func _ready() -> void:
	if visible and not parts.is_empty():
		visible = false
		set_meta("raw", true)


func _setup() -> void:
	for p in parts:
		_shape(p)
	_measure()


func _shape(p: Build.Piece) -> void:
	if Rig.soft(p):
		rig.dirty = true
		return
	p.owner_id = create_shape_owner(self)
	for s in G.build.solids(p):
		shape_owner_add_shape(p.owner_id, s)
	shape_owner_set_transform(p.owner_id, p.xf)
	_owner[p.owner_id] = p
	if p.data.get("form", "") == "mech":
		p.node = Machine.make(p)
		add_child(p.node)
	elif p.data.get("form", "") == "oars":
		p.node = Rowing.make(p)
		add_child(p.node)
		rows.append(p.node)
	elif p.data.get("form", "") == "boat":
		p.node = Boats.make(p)
		add_child(p.node)
	if p.fix in ["lamp", "lashed", "sling"]:
		p.node = Fixture.make(p)
		add_child(p.node)


func piece_at(shape: int) -> Build.Piece:
	var p: Build.Piece = _owner.get(shape_find_owner(shape))
	if p == null:
		return null
	# Наружу отдаём копию в мировых координатах, правим по ссылке real.
	var q := Build.Piece.new()
	q.id = -1
	q.item = p.item
	q.xf = global_transform * p.xf
	q.size = p.size
	q.stuff = p.stuff
	q.mesh = p.mesh
	q.fix = p.fix
	q.data = p.data
	q.hp = p.hp
	q.nailed = p.nailed
	q.v = self
	q.owner_id = p.owner_id
	return q


func _real(q: Build.Piece) -> Build.Piece:
	return _owner.get(q.owner_id)


## Плот из связки: на нём обживаются, как на земле.
func is_raft() -> bool:
	for p in parts:
		if p.data.has("raft"):
			return true
	return false


## Есть ли под точкой (в осях судна) пол: бревно плота, настил, палуба. pad - насколько можно свеситься.
func has_floor(p: Vector3, pad: float) -> bool:
	return _floor(p, pad) > -900.0


## Верх пола под точкой, а мимо него - верх самого высокого настила ниже точки.
func floor_at(p: Vector3) -> float:
	var y := _floor(p, 0.02)
	return y if y > -900.0 else _floor(p, 99.0)


func _floor(p: Vector3, pad: float) -> float:
	var best := -999.0
	for q in parts:
		if q.fix != "" or q.data.has("camp") or q.item in ["trestle", "mast"] or Rig.soft(q) or absf(q.xf.basis.x.y) > 0.4:
			continue
		if q.data.get("form", "") in ["turret", "balcony"]:
			# Коробка у них больше пола: смотрим сам пол.
			var o := q.xf.affine_inverse() * p
			var y := Turret.floor_at(q.data, o, pad) if q.data.form == "turret" else Balcony.floor_at(q.data, o, pad)
			if y > -900.0:
				best = maxf(best, q.xf.origin.y + y)
			continue
		var top := q.xf.origin.y + (absf(q.xf.basis.y.y) * q.size.y + absf(q.xf.basis.z.y) * q.size.z) * 0.5
		if top < best or top > p.y + 0.12:
			continue
		var o := q.xf.affine_inverse() * p
		var w := q.size.z if absf(q.xf.basis.y.y) > 0.5 else q.size.y
		var s := o.z if absf(q.xf.basis.y.y) > 0.5 else o.y
		if absf(o.x) < q.size.x * 0.5 + pad and absf(s) < w * 0.5 + pad:
			best = top
	return best


## Что стоит на связке, кроме самих брёвен.
func laden() -> bool:
	return parts.any(func(p: Build.Piece) -> bool: return not p.data.has("raft")) or not G.fires.aboard(self).is_empty()


func hurt_piece(q: Build.Piece) -> void:
	var p := _real(q)
	if p == null:
		return
	p.hp = q.hp
	if p.hp <= 0.0:
		_burst(p)


func _burst(p: Build.Piece) -> void:
	var at := global_transform * p.xf.origin
	G.snd.at("crack", at, 2.0)
	Fx.burst(at, Color("b98a58"), 14, 3.0)
	_free_part(p)
	if G.rng.randf() < 0.7:
		G.loose.spawn({"id": p.item, "n": 1} if p.fix != "" and not p.fix in ["lamp", "lashed"] else G.build.stack_of(p), global_transform * p.xf, linear_velocity + Vector3(0, 1, 0))


## keep - деталь тут же вернут в другом виде, судно не пропадёт.
func _free_part(p: Build.Piece, keep := false) -> void:
	G.build.spill(_world(p))
	parts.erase(p)
	_sorts_n = -1
	if p.data.has("rid") or Rig.soft(p):
		rig.dirty = true
	if p.owner_id >= 0:
		_owner.erase(p.owner_id)
		remove_shape_owner(p.owner_id)
	if p.node:
		p.node.queue_free()
	if not p.fix in UNDRAWN:
		_dirty = true
		_drop_heaps()
	if p.fix == "lashed":
		_load_dirty = true
	else:
		_hull_dirty = true
		rev += 1
		if not _homely(p):
			deck_rev += 1
	if parts.is_empty() and not keep:
		lost = true
		queue_free()


func _world(p: Build.Piece) -> Build.Piece:
	var q := Build.Piece.new()
	q.data = p.data
	q.xf = global_transform * p.xf
	return q


func detach(q: Build.Piece) -> void:
	var p := _real(q)
	if p:
		_free_part(p)


func attach(item: String, xf: Transform3D, size: Vector3, data: Dictionary) -> void:
	_shape(_join(item, (global_transform.affine_inverse() * xf).orthonormalized(), size, data))


## Записать деталь за судном, пока без формы для столкновений. xf - в осях судна.
func _join(item: String, xf: Transform3D, size: Vector3, data: Dictionary) -> Build.Piece:
	var d := Items.get_def(item)
	var p := Build.Piece.new()
	p.id = -1
	p.v = self
	p.item = item
	p.xf = xf
	p.size = size
	p.stuff = d.part.stuff
	p.mesh = d.part.mesh + ("0" if d.part.has("vary") else "")
	p.fix = d.part.get("fix", "")
	p.data = data
	if data.get("form", "") == "keel" and not data.has("rid"):
		data.rid = Rig.fresh()
	p.nailed = data.get("nail", false)
	p.hp = _tough(p)
	parts.append(p)
	if _sorts_n == parts.size() - 1:
		_sort(p)
	if p.fix == "lashed":
		_load_dirty = true  # груз не меняет обводов, только осадку
	else:
		var light := _add_light(p)
		if not light:
			_hull_dirty = true
		if not p.fix in UNDRAWN and not (light and _draw_light(p)):
			_dirty = true
			_drop_heaps()
		rev += 1
		if not _homely(p):
			deck_rev += 1
	return p


var _sorts := {}  # вид детали -> детали этого вида
var _sorts_n := -1  # сколько деталей разложено


## Детали одного вида: "form:port", "fix:lashed", "item:cannon". Раскладывают один раз, а не ищут по двум тысячам деталей на каждый
## вопрос каждого матроса. Список общий: менять его нельзя.
func sort(key: String) -> Array[Build.Piece]:
	if _sorts_n != parts.size():
		_sorts.clear()
		_sorts_n = 0
		for p in parts:
			_sort(p)
	if not _sorts.has(key):
		var none: Array[Build.Piece] = []
		_sorts[key] = none
	return _sorts[key]


func _sort(p: Build.Piece) -> void:
	_sorts_n += 1
	for key: String in ["item:" + p.item, "fix:" + p.fix, "form:" + str(p.data.get("form", ""))]:
		if not _sorts.has(key):
			var none: Array[Build.Piece] = []
			_sorts[key] = none
		(_sorts[key] as Array[Build.Piece]).append(p)


const UNDRAWN: Array[String] = ["lashed", "sling"]  # у этих свой узел, в общий рисунок судна они не входят
var deck_rev := 0  # правка палуб, переборок, трапов: быт команды её не сдвигает


## Гамаки, столы и лавки команды: ни палуб, ни проходов, ни кроватей они не меняют.
static func _homely(p: Build.Piece) -> bool:
	return p.data.has("berth") and p.data.get("form", "") == "" and p.item in ["hammock", "bedroll", "table", "bench"]


## Мебель на судне на киле обводов не меняет: прибавляем её к уже обмеренному, а не меряем две тысячи деталей заново.
func _add_light(p: Build.Piece) -> bool:
	if _hull_dirty or not _by_keel or not _homely(p):
		return false
	var w := G.build._props(p).x
	_hull_c += p.xf.origin * w
	_hull_kg += w
	_soak_in(p, w)
	_lo = _lo.min(p.xf.origin)
	_hi = _hi.max(p.xf.origin)
	_len = maxf(1.5, _hi.z - _lo.z)
	_wide = maxf(1.0, _hi.x - _lo.x)
	_pile_up()
	_load_dirty = true
	return true


## В каком множестве рисуется деталь. У большого судна пушки лежат кучками по ряду и куску борта, обстановка - по палубам:
## обстановка каюты видна только изнутри и в окна кормы.
func _batch_of(p: Build.Piece) -> String:
	if p.fix == "cannon" and parts.size() > 600:
		return p.mesh + "@%d:%d" % [roundi(p.xf.origin.y * 2.0), floori(p.xf.origin.z / GUN_BAY)]
	return p.mesh + "#%d" % floori(p.xf.origin.y / 2.35) if p.data.get("cabin", false) or p.data.has("berth") else p.mesh


## Стол или лавка: перекладывают только множество с такими же, а не весь рисунок судна.
func _draw_light(p: Build.Piece) -> bool:
	if _dirty or _mm.is_empty():
		return false
	var key := _batch_of(p)
	var xfs := []
	var tints := PackedColorArray()
	for q in parts:
		if q.mesh != p.mesh or Rig.soft(q) or q.fix in UNDRAWN or Shaped.of(q.data) or _batch_of(q) != key:
			continue
		if q.item == "cannon" or q.fix == "lamp" or Notch.of(q.data):
			return false
		xfs.append(G.build.visual_xf(q))
		tints.append(Paint.tint(q, q.mesh))
	if _mm.has(key):
		_mm[key].queue_free()
	_batch(key, xfs, tints, not key.contains("#"))
	if abode:
		abode._state = -1
	return true


var _laid := {}  # множество -> [места, краски]
var boxes := {}  # множество пушек или утвари кают -> его короб: у видеосервера его не спрашиваем, ответа ждали бы до конца кадра


func _batch(m: String, xfs: Array, tints: PackedColorArray, shadow: bool) -> void:
	_laid[m] = [xfs, tints]
	var got := _pile(m, xfs, tints, shadow)
	_mm[m] = got[0]
	if got.size() > 1:
		boxes[m] = got[1]


## Множество узлом: [узел, короб - у пушек и утвари кают].
func _pile(m: String, xfs: Array, tints: PackedColorArray, shadow: bool) -> Array:
	var out := []
	var n := G.many()
	out.append(n)
	n.material_override = G.mat("multi:ship")
	Shade.cast(n, shadow)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = G.mesh(m.get_slice("@", 0).get_slice("#", 0))
	mm.use_colors = tints.count(Color.WHITE) < xfs.size()
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
		if mm.use_colors:
			mm.set_instance_color(i, tints[i])
	n.multimesh = mm
	if m.contains("#") or m.contains("@"):
		var one := mm.mesh.get_aabb() if mm.mesh else AABB()
		var box: AABB = (xfs[0] as Transform3D) * one
		for t: Transform3D in xfs:
			box = box.merge(t * one)
		out.append(box)
		if m.contains("#"):
			n.visibility_range_end = maxf(18.0, box.get_longest_axis_size() * 0.5 + 10.0)  # меряют от середины сетки
	add_child(n)
	return out


var _grain := 1.1  # клетка дерева
var _cells := {}  # клетка -> дерево в ней: место, умноженное на объём, и объём
var _lo := Vector3.INF
var _hi := -Vector3.INF
var _by_keel := false  # трюм снят по обводам киля


## Дерево детали - в клетки, по которым считают плавучесть.
func _soak_in(p: Build.Piece, w: float) -> void:
	var d := Items.get_def(p.item)
	var vol: float = p.size.x * p.size.y * p.size.z if not p.data.has("st") and p.fix != "pulley" else 0.0
	if d.part.get("real", false):
		vol = w / 700.0
	elif Shaped.of(p.data):
		vol = Shaped.volume(p.size, p.data) * (0.4 if p.data.form == "keel" else 0.0 if p.data.form in ["ballast", "bag"] else 1.0)  # камни не плавают
	vol *= float(d.part.get("fill", 1.0))
	if p.size.x > 1.6:
		# Длинное бревно держит воду по всей длине.
		for i in 3:
			var o := p.xf.origin + p.xf.basis.x * p.size.x * (i - 1) * 0.33
			var kk := Vector3i((o / _grain).floor())
			var part := o * vol / 3.0
			_cells[kk] = (_cells.get(kk, Vector4.ZERO) as Vector4) + Vector4(part.x, part.y, part.z, vol / 3.0)
	else:
		var k := Vector3i((p.xf.origin / _grain).floor())
		var part := p.xf.origin * vol
		_cells[k] = (_cells.get(k, Vector4.ZERO) as Vector4) + Vector4(part.x, part.y, part.z, vol)


func _pile_up() -> void:
	_solid.clear()
	for k: Vector3i in _cells:
		var a: Vector4 = _cells[k]
		var o := Vector3(a.x, a.y, a.z) / maxf(a.w, 0.0001)
		_solid.append(Vector4(o.x, o.y, o.z, a.w))
	_solid.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.y < b.y)
	_solid_sum = 0.0
	_solid_reach = Vector2.ZERO
	for q in _solid:
		_solid_sum += q.w
		_solid_reach = Vector2(maxf(_solid_reach.x, absf(q.x)), maxf(_solid_reach.y, absf(q.z)))


static func _tough(p: Build.Piece) -> float:
	return clampf(p.size.x * p.size.y * p.size.z * float(Items.STUFF[p.stuff].rho) * 0.9, 18.0, 260.0)


## Все выпуклые формы судна.
func solids() -> Array[Shape3D]:
	var out: Array[Shape3D] = []
	for o in get_shape_owners():
		for i in shape_owner_get_shape_count(o):
			if shape_owner_get_shape(o, i) is ConvexPolygonShape3D:
				out.append(shape_owner_get_shape(o, i))
	return out


## Собрать судно в рабочем потоке, пока его нет в мире: детали, формы и обмер трюма. list - Shipwright.parts, turn - из осей киля
## в оси судна. Возвращает детали, чьи формы и узлы (мачты, якоря, фонари) надо доделать в главном потоке через _shape.
func assemble(list: Array, turn: Transform3D) -> Array[Build.Piece]:
	var later: Array[Build.Piece] = []
	for q: Build.Piece in list:
		var p := _join(q.item, (turn * q.xf).orthonormalized(), q.size, q.data)
		if Rig.soft(p):
			rig.dirty = true
		elif Shaped.of(p.data) and not p.data.form in ["mech", "oars", "boat"] and not p.fix in ["lamp", "lashed", "sling"]:
			_shape(p)
		else:
			later.append(p)
	_measure()
	return later


func cut(q: Build.Piece, at: Vector3) -> void:
	var p := _real(q)
	if p == null:
		return
	if Shaped.of(p.data):
		Yard.breach(p, self, at, 0.16)
		return
	var x := clampf((q.xf.affine_inverse() * at).x, -p.size.x * 0.5, p.size.x * 0.5)
	var old := q.xf
	var two := Notch.halves(p.data, x, p.size)
	_free_part(p)
	for h: Dictionary in two:
		if h.len > 0.16:
			h.data.nail = p.nailed
			attach(q.item, old * Transform3D(Basis.IDENTITY, Vector3(h.mid, 0, 0)), Vector3(h.len - 0.012, p.size.y, p.size.z), h.data)


func smash(shape: int, dmg: float, at: Vector3) -> void:
	struck = G.sky.time
	breach(at, clampf(dmg / 420.0, 0.2, 0.75))
	for p in parts.duplicate():
		var d: float = (global_transform * p.xf.origin).distance_to(at)
		if d < 1.3 and p.data.get("form", "") != "skin":
			p.hp -= dmg * (1.2 - d / 1.3)
			if p.hp <= 0.0 and not lost:
				_burst(p)
	if shape < 0:
		return


## Проломить обшивку и палубу вокруг точки.
func breach(at: Vector3, r: float) -> bool:
	var any := false
	for p in parts.duplicate():
		if p.data.get("form", "") in ["skin", "deck"] and (global_transform * p.xf.origin).distance_to(at) < p.size.x * 0.5 + r:
			any = Yard.breach(p, self, at, r) or any
	for q in rig.lines.duplicate():
		if q.data.get("role", "") != "steer" or q.data.get("iron", false) and r < 0.5:
			continue
		var a := global_transform * rig.end(q, "a")
		var b := global_transform * rig.end(q, "b")
		if Geometry3D.get_closest_point_to_segment(at, a, b).distance_to(at) < r + 0.35:
			rig._remove(q)
			rig.dirty = true
			if G.player.deck == self or G.player.vehicle == self:
				G.say(Lang.t("Перебило привод руля: судно не слушается"), "bad")
	if any:
		G.snd.at("crack", at, 4.0)
		Fx.burst(at, Color("d7a868"), 22, 3.4, 0.07)
	return any


## Вычерпать v кубометров из того отсека, где стоят.
func bail(v: float, at := Vector3.INF) -> void:
	var r := bilge.room_of(self, G.player.global_position if at == Vector3.INF else at)
	if r.is_empty():
		water = maxf(0.0, water - v)
		return
	r.water = maxf(0.0, float(r.water) - v)
	bilge.total(self)


## Сразу задать, сколько воды в трюме: поровну по отсекам.
func flood(k: float) -> void:
	for r in bilge.rooms:
		r.water = float(r.room) * k
	bilge.total(self)


## Шлюпка на палубе большого судна: стоит на своём месте и едет вместе с ним.
var stowed: Vehicle = null
var kept := -1  # сколько мест в лодке держат под людей: груз туда не ставят. Меньше нуля - не держат, см. Manifest
var _berth := Transform3D.IDENTITY


func stow(on: Vehicle, quiet := false) -> void:
	if on == null:
		if stowed:
			remove_collision_exception_with(stowed)
			stowed = null
			freeze = false
		return
	stowed = on
	_berth = on.global_transform.affine_inverse() * global_transform
	add_collision_exception_with(on)
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	if not quiet:
		G.say(Lang.t("Лодка закреплена на палубе. Снять её можно тем же гаком"), "ok")


func still() -> bool:
	return linear_velocity.length() < 1.2


const BOAT := 9.0  # до такой длины киля корпус скатывают руками, дальше - только стапель
const HAUL := 45.0  # дальше этого судно по берегу не катят
var hauling := false


## Осадка: сколько воды нужно под килем, чтобы судно всплыло.
func draft() -> float:
	var d := clampf(mass / 1000.0 / maxf(1.0, _len * _wide * 0.55), 0.25, 5.5) + 0.25
	d = maxf(d, float(bilge.keel_piece.data.draw) + 0.35) if bilge.keel_piece and bilge.keel_piece.data.has("draw") else d
	return maxf(d, _keel_down())  # остродонное сидит глубже, чем выходит по весу


var _sits := 0.0
var _sits_for := Vector2.INF


## Насколько низ киля глубже воды у судна этих обводов с этим весом: ищут уровень, при котором корпус вытесняет столько же, сколько весит
## вместе с водой в трюме. Считает и для того, что ещё стоит на берегу. 0 - судно без киля. Меряют заново, когда вес заметно другой.
func _keel_down() -> float:
	var k := bilge.keel_piece
	if k == null or _cols.is_empty():
		return 0.0
	var key := Vector2(roundf(log(maxf(mass, 1.0)) * 40.0), snappedf(water, 0.5))
	if key == _sits_for:
		return _sits
	_sits_for = key
	var want := mass / 1000.0 + water
	var lo := INF
	var hi := -INF
	for i in _cols.size() / 5:
		lo = minf(lo, _cols[i * 5 + 2])
		hi = maxf(hi, _cols[i * 5 + 3])
	for n in 12:
		var mid := (lo + hi) * 0.5
		var out := 0.0
		for i in _cols.size() / 5:
			out += clampf(mid - _cols[i * 5 + 2], 0.0, _cols[i * 5 + 3] - _cols[i * 5 + 2]) * _cols[i * 5 + 4]
		for q in _solid:  # само дерево тоже держит, см. _buoy
			out += q.w * clampf((mid - q.y) / 0.34 + 0.5, 0.0, 1.0)
		if out < want:
			lo = mid
		else:
			hi = mid
	_sits = maxf(0.0, lo - (k.xf * Vector3(0, -Shaped.KEEL.x * 0.5 - Shaped.deep(k.data, k.size.x), 0)).y)
	return _sits


## Ближайшая вода, где судно всплывёт: {d - направление, r - метров, clear - путь свободен}. Пусто - воды рядом нет.
func water_near(reach: float, need := draft()) -> Dictionary:
	var c := global_position
	var best := {}
	for i in 48:
		var d := Vector3(cos(i * TAU / 48.0), 0, sin(i * TAU / 48.0))
		var r := 0.0
		while r < reach:
			r += 1.5
			var p := c + d * r
			var l := G.world.water_level(p.x, p.z)
			if l < -900.0 or l - G.world.surface(p.x, p.z, l + 0.5) < need:
				continue
			# Нужна вода и дальше: лужа не годится.
			var q := c + d * (r + _len * 0.45)
			if G.world.water_level(q.x, q.z) < -900.0:
				continue
			var clear := true
			var side := d.cross(Vector3.UP) * _wide * 0.42
			for k: float in [-1.0, 0.0, 1.0]:
				var h := G.ray(c + side * k + Vector3(0, 0.8, 0), p + side * k + Vector3(0, 0.8 + maxf(0.0, l - c.y), 0), G.LAYER_BUILD | G.LAYER_TREE, [get_rid()])
				if not h.is_empty() and (h.position as Vector3).distance_to(c) > 1.0:
					clear = false
					break
			if best.is_empty() or clear and not best.clear or clear == best.clear and r < float(best.r):
				best = {"d": d, "r": r, "clear": clear, "y": l}
			break
	return best


static func side_of(d: Vector3) -> String:
	return [Lang.t("на восток"), Lang.t("на юго-восток"), Lang.t("на юг"), Lang.t("на юго-запад"), Lang.t("на запад"), Lang.t("на северо-запад"), Lang.t("на север"), Lang.t("на северо-восток")][posmod(roundi(atan2(d.z, d.x) / (PI * 0.25)), 8)]


## Подпорки деревенского судна на берегу: брёвна, что стоят под бортами.
static func shores_at(c: Vector3, r: float) -> Array:
	var out := []
	for id in G.build.structure.near(c, r):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.folk > 0 and p.data.has("prop"):
			out.append(id)
	return out


const CLEAR := 12.0  # ближе к мели судно без нужды не ставят, м


func deep_at(p: Vector3, need: float) -> bool:
	var l := G.world.water_level(p.x, p.z)
	return l > -900.0 and l - G.world.top(p.x, p.z) >= need


## Сколько метров отсюда в эту сторону до мели, дальше CLEAR от борта не смотрят.
func run_of(p: Vector3, d: Vector3) -> float:
	var r := 0.0
	while r < _len * 0.5 + CLEAR and deep_at(p + d * (r + 1.0), draft() + 0.3):
		r += 1.0
	return r


## Чисто ли кругом этого места: до мели во все стороны не ближе CLEAR от борта.
func roomy_at(p: Vector3) -> bool:
	for i in 12:
		if not deep_at(p + Vector3(cos(i * TAU / 12.0), 0, sin(i * TAU / 12.0)) * (_len * 0.5 + CLEAR), draft() + 0.3):
			return false
	return true


## Спустить судно на воду. Со стапеля - выбивают подпорки, и оно съезжает по полозьям; лодку толкают руками. shores - подпорки под ним.
func go_water(slip := false, shores: Array = []) -> void:
	held = false
	if hauling or _afloat:
		return
	var rails := slip and (_len > BOAT or near_slip() != null)
	var w := water_near(HAUL + _len * 0.5, minf(draft(), Fittings.deep_for(_len)))
	if w.is_empty():
		var far := water_near(240.0)
		G.say(Lang.t("Судно готово, но вода далеко") + ("" if far.is_empty() else Lang.t(": %d м %s") % [int(far.r), side_of(far.d)]) + Lang.t(". Скатить его можно с %d м") % int(HAUL), "bad")
		return
	if not w.clear and not slip:
		G.say(Lang.t("Путь к воде закрыт: убери деревья и постройки %s, воды там %d м") % [side_of(w.d), int(w.r)], "bad")
		return
	hauling = true
	_speed_in = Vector3.ZERO
	_down = 2 if rails else 1
	_led = folk != "" and berth != Vector3.INF
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	set_physics_process(false)
	freeze = true
	moored = false
	var d: Vector3 = w.d
	var low := 1e9
	for p in parts:
		if not Rig.soft(p) and p.fix != "rudder" and p.item != "rudder":
			low = minf(low, p.xf.origin.y - (p.size.y * 0.5 + (Shaped.deep(p.data, p.size.x) if p.item == "keel" else 0.0) if Shaped.of(p.data) else absf(p.xf.basis.x.y) * p.size.x * 0.5 + absf(p.xf.basis.y.y) * p.size.y * 0.5 + absf(p.xf.basis.z.y) * p.size.z * 0.5))
	var at := global_position
	var knock := rails or not shores.is_empty()
	var t := Haulers.call_to(self, "knock" if knock else "push", at, d)
	t.shores = shores
	while knock and is_instance_valid(t) and not t.cleared(folk == ""):
		await get_tree().physics_frame
		if not is_instance_valid(self) or lost:
			return
	if knock and not rails:
		t = Haulers.call_to(self, "push", at, d)
	G.say(Lang.t("Судно пошло на воду"), "ok")
	var idle := 0.0
	var swims := false
	var fw := (-global_basis.z * Vector3(1, 0, 1)).normalized()
	var sp := 0.0
	var gone := 0.0
	var tick := 0.0
	var tilt := global_basis
	# Большому судну мало всплыть у берега: киль тут же сел бы на мель. Его ведёт дальше, пока под килем не станет метр
	# или дно не пойдёт вверх.
	# Шлюпу и тендеру тоже: у самого берега они скребут дно и под всеми парусами не сходят с места.
	# Лодка тоже: столкнутая на мелководье, она вертелась бы на киле. Ей хватает полуметра под килем.
	var far := (_len >= 10.0 or _keeled) and folk == "" and berth == Vector3.INF
	var spare := 1.0 if _len > 6.6 else 0.45
	var deep := 1e9
	var since := 0.0  # на каком метре дно последний раз было глубже
	# Не всплыло там, где мерили, - катят ещё: бросить у кромки с пустой водой под килем нельзя, канатом его потом не сдёрнуть.
	while gone < float(w.r) + _len + (150.0 if far and _len > 6.6 else 45.0 if far else 0.0 if swims else 14.0):
		await get_tree().physics_frame
		if not is_instance_valid(self) or lost:
			return
		var dt := get_physics_process_delta_time()
		var hands := 1.0 if rails or swims else t.pace() if is_instance_valid(t) else 0.0
		sp = move_toward(sp, (1.4 + minf(2.2, gone * 0.12)) * (hands if hands >= 1.0 or gone > 3.0 else hands * 0.7), dt * (1.2 if hands > 0.0 else 3.0))
		hauled = sp
		idle = idle + dt if hands <= 0.0 else 0.0
		if driven and not rails and not swims and idle > 0.4:
			break  # толкал сам и сел в неё: дальше она лежит, где бросил, своим весом
		if idle > 20.0:
			# Все ушли: лодка осталась лежать, где бросили. Своей - сказать, иначе хозяин ждёт её на воде.
			if folk == "":
				G.say(Lang.t("Судно стоит: тянуть его некому. Подойди сам или позови людей на берег"), "bad")
			break
		gone += sp * dt
		at += d * sp * dt
		# Земля под килем: по ней и высота, и наклон.
		var ys: Array[float] = []
		for i in 5:
			var p := at + fw * _len * (i / 4.0 - 0.5) * 0.8
			ys.append(G.world.surface(p.x, p.z, at.y + 3.0))
		var slope := clampf((ys[4] - ys[0]) / (_len * 0.8), -0.45, 0.45)
		var y := -1e9
		for i in 5:
			y = maxf(y, ys[i] - slope * _len * (i / 4.0 - 0.5) * 0.8)
		var f := (fw + Vector3(0, slope, 0)).normalized()
		tilt = tilt.slerp(Basis.looking_at(f, Vector3.UP), 1.0 - exp(-dt * 2.5)).orthonormalized()
		var want := y - low + 0.08
		var l := G.world.water_level(at.x, at.z)
		if l > -900.0:
			want = maxf(want, l - draft() + 0.2 - low)
		at.y = lerpf(at.y, want, 1.0 - exp(-dt * 5.0))
		global_transform = Transform3D(tilt, at)
		tick -= dt
		if tick < 0.0:
			tick = 0.8
			G.snd.any("creak", 3, at, 3.0)
			if l < -900.0:
				Fx.dust(at + d * _len * 0.3 - Vector3(0, 0.3, 0), 1.2, Color("cdbb9d"))
			else:
				G.snd.any("splash", 3, at, -2.0)
		var bed := y - l if l > -900.0 else 1e9
		if far and l > -900.0:
			bed = (ys.max() as float) - l  # на воде оно выпрямится: глубина нужна и под кормой, что ещё у самого берега
		if bed < deep - 0.02:
			deep = bed
			since = gone
		if bed < -draft():
			if not swims:
				swims = true  # всплыло: дальше идёт с разгона, люди отпустили борта
				if is_instance_valid(t):
					t.finish()
			# Под килем уже глубоко, а мель ещё в двух шагах за кормой, и первый же ветер вынес бы судно обратно на неё: отводят
			# дальше, пока кругом не станет чисто, а в узкой воде - до её середины.
			if not far or gone - since > 3.0 and bed >= -draft() - spare or bed < -draft() - spare and (_len <= 6.6 or roomy_at(at) or run_of(at, d) <= maxf(run_of(at, -d), _len * 0.5 + 2.0)):
				break
			var bow := Vector3(at.x, l + 0.5, at.z)
			if not G.ray(bow, bow + d * (_len * 0.5 + 5.0), G.LAYER_BUILD | G.LAYER_VEHICLE, [get_rid()]).is_empty():
				break  # впереди причал или чужое судно
		elif far and gone > float(w.r) + _len and gone - since > maxf(6.0, _len * 0.8):
			break
	hauling = false
	_slid = swims and G.world.water_level(at.x, at.z) > -900.0
	_down = 0
	hauled = 0.0
	if is_instance_valid(t):
		t.finish()
	set_physics_process(true)
	freeze = false
	reset_physics_interpolation()
	linear_velocity = d * minf(sp, 2.0)
	if folk == "" and _len >= 6.5 and bilge.keel_piece:
		# Упал за борт - влезть обратно можно только по трапу, а спустить его с воды некому.
		trap = true
		SideLadder.of(self).first = true
	if has_meta("tie"):
		moored = true  # построили для себя: привязали у берега
		linear_velocity = Vector3.ZERO
	if idle <= 0.0:
		G.hud.tips.did("launch")


## Секция стапеля рядом, на которую можно вытянуть судно.
func near_slip() -> Build.Piece:
	var best: Build.Piece = null
	for id in G.build.structure.near(global_position, _len * 0.5 + 9.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.get("form", "") == "slipway" and (best == null or p.xf.origin.y > best.xf.origin.y):
			best = p
	return best


## Вытянуть из воды на стапель: судно тянут канатами по полозьям кормой или носом вверх, наверху оно становится постройкой.
func haul_out() -> void:
	held = false
	if hauling:
		return
	var s := near_slip()
	if s == null:
		return
	var x := s.xf.basis.x * Vector3(1, 0, 1)
	x = x.normalized()
	var fw := -global_basis.z
	if x.dot(fw) < 0.0:
		x = -x
	var low := 0.0
	for p in parts:
		if p.data.get("form", "") == "keel":
			low = p.xf.origin.y - Shaped.KEEL.x * 0.5 - Shaped.deep(p.data, p.size.x)
		elif not _keeled and not Rig.soft(p):
			low = minf(low, p.xf.origin.y - p.size.y * 0.5)
	var up := 0.0
	var on := Slip.berth(Slip.line(s), _len)
	for id in G.build.structure.near(on, _len * 0.5 + 3.0):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.get("form", "") == "slipway" and G.flat(p.xf.origin - on).length() < _len * 0.5 + 1.5:
			up = maxf(up, p.xf.origin.y + absf(p.xf.basis.x.y) * p.size.x * 0.5 + p.size.y * 0.5 + 0.02)
	var from := global_transform.orthonormalized()
	var to := Transform3D(Basis.looking_at(x, Vector3.UP).orthonormalized(), Vector3(on.x, up - low, on.z))
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	set_physics_process(false)
	freeze = true
	moored = false
	hauling = true
	_speed_in = Vector3.ZERO
	var rise := (on - from.origin) * Vector3(1, 0, 1)
	rise = rise.normalized() if rise.length() > 0.5 else x
	if rise.dot(x) * rise.dot(x) < 0.5:
		rise = x if x.dot(rise) > 0.0 else -x
	var t := Haulers.call_to(self, "warp", on + rise * (_len * 0.5 + 1.0), rise)
	var way := maxf(1.0, from.origin.distance_to(to.origin))
	var gone := 0.0
	var tick := 0.0
	while gone < way:
		await get_tree().physics_frame
		if not is_instance_valid(self) or lost:
			return
		if not is_instance_valid(t) or t.gone:
			t = Haulers.call_to(self, "warp", on + rise * (_len * 0.5 + 1.0), rise)
		# Раз-два, взяли: рывками, и тем быстрее, чем больше рук.
		var dt := get_physics_process_delta_time()
		var beat := maxf(0.0, sin(Time.get_ticks_msec() * 0.003))
		var pace := t.pace()
		gone += (0.25 + 0.9 * beat) * pace * dt
		var k := smoothstep(0.0, 1.0, minf(1.0, gone / way))
		global_transform = Transform3D(from.basis.slerp(to.basis, k), from.origin.lerp(to.origin, k))
		tick -= dt * pace
		if tick < 0.0:
			tick = 1.6
			G.snd.any("creak", 3, global_position, 2.0)
	hauling = false
	t.finish()
	for r in bilge.rooms:
		r.water = 0.0
	for p in parts:
		if p.data.get("form", "") == "keel":
			p.data.legs = maxf(0.3, up - G.world.top(to.origin.x, to.origin.z))
	dock()
	G.say(Lang.t("Судно на стапеле. Починишь - снова спускай"), "ok")


## Снова сделать неподвижной постройкой - на верфи так удобнее чинить.
func dock() -> void:
	held = false
	if absf(global_basis.y.y) < 0.9:
		G.say(Lang.t("Судно лежит на боку"), "bad")
		return
	var t := global_transform
	if G.player.deck == self:
		G.player.deck = null
	var keel := -1
	for p in parts:
		var id := G.build.add(p.item, t * p.xf, p.size, p.data, true)
		if p.data.get("form", "") == "keel":
			keel = id
	for f in G.fires.aboard(self):
		f.ride(null)
	if keel >= 0:
		Yard.touch()
		Fouling.ashore(G.build.parts[keel])
	docked = true
	lost = true
	queue_free()


# --- обмер


const MARKED := {"net": 1, "hang": 1, "turret": 1, "rudder": 1, "keel": 1, "ballast": 1}  # детали, о которых судно помнит отдельно


func _measure() -> void:
	_hull_dirty = false
	_sized = Engine.get_process_frames()
	_counted += 1
	var c := Vector3.ZERO
	var m := 0.0
	_sail = 0.0
	_wheels.clear()
	_anchor = false
	climbs.clear()
	_rudder = null
	_keeled = false
	_stones = 0.0
	var xf: Array[Transform3D] = []
	var sz := PackedVector3Array()
	_cells.clear()
	var cell := 1.1  # дерево считают кучками такого размера: у большого корабля кучки крупнее, иначе их тысячи на каждый шаг физики
	for p in sort("form:keel"):
		if p.data.has("draw"):
			cell = 1.1 * maxf(1.0, p.size.x / 20.0)
	_grain = cell
	_lo = Vector3.INF
	_hi = -Vector3.INF
	for p in parts:
		var w := G.build._props(p).x if p.fix != "lashed" else 0.0
		c += p.xf.origin * w
		m += w
		var form := str(p.data.get("form", ""))
		match form if MARKED.has(form) else "":
			"net", "hang":
				climbs.append(p)
			"turret":
				if p.data.has("climb"):
					climbs.append(p)
			"rudder":
				_rudder = p
			"keel":
				_keeled = true
				linear_damp = 0.0
			"ballast":
				_stones += w
		if p.item == "ladder":
			climbs.append(p)
		_soak_in(p, w)
		if not Rig.soft(p) and p.data.get("form", "") != "boat":  # вывешенная за борт шлюпка судна не шире и не длиннее
			_lo = _lo.min(p.xf.origin)
			_hi = _hi.max(p.xf.origin)
		match p.item:
			"sail":
				_sail += 9.0
			"wheel":
				_wheels.append(p)
			"anchor":
				_anchor = true
	if side_ladder:
		climbs.append_array(side_ladder.pieces)
	_pile_up()
	_hull_kg = m
	_hull_c = c
	_len = maxf(1.5, _hi.z - _lo.z)
	_wide = maxf(1.0, _hi.x - _lo.x)
	_cols = bilge.columns(self)
	_sits_for = Vector2.INF
	_by_keel = not _cols.is_empty()
	if _cols.is_empty():
		for p in parts:
			if _planky(p):
				xf.append(p.xf)
				sz.append(p.size)
		_cols = BuiltoStructure.scan_hull(xf, sz, CELL)
	_area = 0.0
	_room = 0.0
	for i in _cols.size() / 5:
		_area += _cols[i * 5 + 4]
		_room += maxf(0.0, _cols[i * 5 + 3] - _cols[i * 5 + 2]) * _cols[i * 5 + 4]
	_weigh()
	bilge.measure(self)
	_had = maxf(_had, _room)


## Вес с грузом: корпус уже обмерен, добавляем тару с её содержимым и то, что лежит на палубе.
func _weigh() -> void:
	_load_dirty = false
	var c := _hull_c
	var m := _hull_kg
	for p in parts:
		if p.fix == "lashed":
			var w := G.build._props(p).x
			c += p.xf.origin * w
			m += w
	if deck_kg > 0.0:
		c += Vector3(0, 1.0, 0) * deck_kg
		m += deck_kg
	c /= maxf(m, 1.0)
	mass = maxf(20.0, m)
	center_of_mass = c - Vector3(0, 0.12, 0)
	inertia = Vector3(mass * (_len * _len + 2.0) / 12.0, mass * (_len * _len + _wide * _wide) / 12.0, mass * (_wide * _wide + 2.0) / 9.0)
	_load_ballast(c)


## Судно на киле сидит в воде по-настоящему: камни в трюме весят под стать объёму. С пробоиной они и тянут на дно.
func _load_ballast(c: Vector3) -> void:
	for p in parts:
		if p.data.get("form", "") != "keel":
			continue
		var want := 200.0 * _room
		if p.data.has("draw"):
			# Большой корабль грузят до его ватерлинии: нижние порты над водой на столько, на сколько стояли у настоящего.
			want = 0.0
			var line := p.xf.origin.y + Shaped.KEEL.x * 0.5 + float(p.data.draw)
			for i in _cols.size() / 5:
				want += clampf(line - _cols[i * 5 + 2], 0.0, _cols[i * 5 + 3] - _cols[i * 5 + 2]) * _cols[i * 5 + 4] * 1000.0
		var b := maxf(float(p.data.get("ballast", 0.0)), want - (mass - _stones))
		p.data.ballast = snappedf(b, 1.0)
		if b > 0.0:
			var low := p.xf.origin + Vector3(0, 0.35, 0)
			center_of_mass = (c * mass + low * b) / (mass + b)
			mass += b
			inertia = Vector3(mass * (_len * _len + 2.0) / 12.0, mass * (_len * _len + _wide * _wide) / 12.0, mass * (_wide * _wide + 2.0) / 9.0)
		return


## Сухо ли в этой точке: внутри корпуса выше воды в трюме.
func keeps_dry(p: Vector3) -> bool:
	var q := global_transform.affine_inverse() * p
	for i in _cols.size() / 5:
		if absf(_cols[i * 5] - q.x) < CELL and absf(_cols[i * 5 + 1] - q.z) < CELL and q.y > _cols[i * 5 + 2] - 0.4 and q.y < _cols[i * 5 + 3] + 2.5:
			return water < _room * 0.85
	return false


## Внутри ли обводов эта точка мира. Ближний столбик корпуса - не дальше половины шага сетки: снаружи у самой обшивки уже не внутри.
func inside(p: Vector3) -> bool:
	var q := global_transform.affine_inverse() * p
	if bilge.ship and bilge.keel_piece:
		# У набранного на киле обвод известен точно: столбики сетки у скулы дают ступеньки.
		var k := bilge.keel_piece.xf.affine_inverse() * q
		var s := bilge.ship
		var y := k.y - Shaped.KEEL.x * 0.5
		if y < 0.0 or s.stations.size() < 2 or k.x < float(s.stations[0].x) or k.x > float(s.stations[-1].x):
			return false
		var i := Yard._segment(s, k.x)
		var a := s.stations[i]
		var b := s.stations[i + 1]
		if not a.has("h") or not b.has("h"):
			return false
		var t := clampf((k.x - float(a.x)) / maxf(float(b.x) - float(a.x), 0.01), 0.0, 1.0)
		if y > lerpf(a.h, b.h, t) + 0.3:
			return false
		return absf(k.z) < lerpf(Shaped.breadth(a, minf(y, a.h)), Shaped.breadth(b, minf(y, b.h)), t)
	for i in range(0, _cols.size(), 5):
		var half := sqrt(_cols[i + 4]) * 0.5 + 0.01
		if absf(_cols[i] - q.x) <= half and absf(_cols[i + 1] - q.z) <= half:
			return q.y > _cols[i + 2] - 0.05 and q.y < _cols[i + 3] + 0.3
	return false


## До какой высоты вода внутри корпуса в этом месте. Меньше -900 - сухо.
func pool(p: Vector3) -> float:
	if sunk or bilge.full:
		return G.water.level(p)
	var r := bilge.room_of(self, p)
	return float(r.level) if not r.is_empty() and float(r.water) > 0.02 and float(r.level) > -1e5 else -1000.0


## Большое судно уходит совсем: детали и формы держим ещё немного, см. G.scrap.
func _exit_tree() -> void:
	if parts.size() > 300 and is_queued_for_deletion() and G.game:
		G.scrap(parts)
		G.scrap(solids())


func _process(dt: float) -> void:
	if not Laps.on:
		_each_frame(dt)
		return
	var since := Laps.open()
	_each_frame(dt)
	Laps.shut(&"суда", since)


func _each_frame(dt: float) -> void:
	var drawn := false
	if rig.dirty and parts.size() > 600 and has_meta("raw") and _mm.is_empty():
		var c := Laps.open()
		rig.refresh(_aside(80.0))  # большое судно ещё не показано: снасти разбираем кадром раньше корпуса
		Laps.shut(&"суда: снасти", c)
		return
	if not rig.unveiled():
		var c := Laps.open()
		rig.unveil(not _aside(80.0))
		Laps.shut(&"суда: снасти", c)
		return
	if _dirty:
		# Обмер и перерисовка большого судна в одном кадре складывались в рывок: рисуем кадром позже.
		if _sized == Engine.get_process_frames() and not _late and parts.size() > 600 and not _mm.is_empty():
			_late = true
		else:
			_late = false
			var since := Laps.open()
			if _redraw(true):
				_dirty = false
				Laps.made(&"судно")
			drawn = true
			Laps.shut(&"суда: перерисовка", since)
	if guise and formed():
		guise.queue_free()
		guise = null
	bilge.show(self, dt)
	if not drawn or not battery._moves.is_empty():
		battery.tick(dt)
	_look -= dt
	if _look < 0.0 and not _forms.is_empty() and not drawn:  # перерисовка и обход палуб в одном кадре - рывок
		_look = 0.25
		var cam := get_viewport().get_camera_3d()
		if cam:
			var eye := global_transform.affine_inverse() * cam.global_position
			Shaped.focus(_forms, eye)
			var over := _guns.grow(0.2).has_point(Vector3(eye.x, _guns.get_center().y, eye.z))
			for m: String in _mm:
				if m.contains("@"):
					var n: MultiMeshInstance3D = _mm[m]
					n.visible = not over or eye.y < (boxes[m] as AABB).end.y + 2.2
			if _len > 11.0:
				var since := Laps.open()
				Abode.look(self, eye)
				Laps.shut(&"суда: каюты", since)
	if _fin:
		_fin.visible = _rudder != null
		if _rudder:
			_fin.transform = _rudder.xf * Transform3D(Basis(Vector3.UP, _steer * 0.55 if helm_link() == "" else 0.25), Vector3.ZERO)


var _sized := -1  # в каком кадре обмерен корпус
var _late := false
var _counted := 0  # сколько раз корпус обмерен


const HEAP := 120  # деталей за кадр у далёкого судна
const SLICE := 5000  # мкс телефона на кадр: столько раскладывают и ставят далёкое судно
var _heaps := {}  # недоложенные кучи: {at, of, g, ...}


## Дальше ли судно от игрока, чем столько метров от борта. Невидимое ближе 80 м ставят сразу: к пустому месту подплывать нельзя.
func _aside(d: float) -> bool:
	return G.player != null and G.player.active and G.player.deck != self and global_position.distance_to(G.player.global_position) > _len * 0.5 + d


## Судно изменилось: начатое новое убирают, раскладывают заново.
func _drop_heaps() -> void:
	for m: String in _heaps.get("new", {}):
		(_heaps.new[m][0] as Node).queue_free()
	_heaps = {}


## Правда - нарисовано. Большое далёкое судно раскладывается по кучам за несколько кадров, а прежний вид тем временем стоит: у трёхпалубного
## полторы тысячи деталей. Рядом с игроком - сразу: свою работу видят в тот же миг. Новые сетки ставят скрытыми, по скольку успеют, и меняют
## на них прежние разом. slow - по частям можно: так рисует само судно, а кто зовёт со стороны, ждёт готового.
func _redraw(slow := false) -> bool:
	var far: bool = slow and parts.size() > HEAP * 2 and G.player != null and G.player.active and G.player.deck != self and _aside(80.0 if _mm.is_empty() else 25.0)
	var until := Time.get_ticks_usec() + G.us(SLICE)
	if _heaps.is_empty() or int(_heaps.rev) != rev or int(_heaps.n) != parts.size():
		_drop_heaps()
		_heaps = {"at": 0, "rev": rev, "n": parts.size(), "g": {}, "tints": {}, "hewn": {}, "forms": {}, "guns": [], "new": {}}
	var g: Dictionary = _heaps.g
	var tints: Dictionary = _heaps.tints
	var hewn: Dictionary = _heaps.hewn
	var forms: Dictionary = _heaps.forms
	var from: int = _heaps.at
	var to := mini(parts.size(), from + HEAP) if far else parts.size()
	for i in range(from, to):
		if far and i & 15 == 15 and Time.get_ticks_usec() > until:
			to = i
			break
		var p: Build.Piece = parts[i]
		if Rig.soft(p) or p.fix in ["lashed", "sling"] or p.fix == "lamp" and p.data.has("how"):
			continue
		if Shaped.of(p.data):
			if p.data.form == "rudder":
				_draw_rudder(p)
				continue
			var k := int(p.data.get("keel", p.data.get("rid", 0)))
			if not forms.has(k):
				forms[k] = []
			forms[k].append(p)
			continue
		if Notch.of(p.data):
			hewn[p] = p
			continue
		# У большого судна пушки лежат кучками по ряду и куску борта: ближняя кучка подробная, дальние проще, а с верхней палубы нижних
		# не видно вовсе. По одной они стоили бы стопушечному кораблю сотни вызовов.
		# Обстановка каюты видна только изнутри и в окна кормы.
		var key := _batch_of(p)
		if not g.has(key):
			g[key] = []
			tints[key] = PackedColorArray()
		if p.item == "cannon":
			_heaps.guns.append([p, key, (g[key] as Array).size()])
		g[key].append(Build.visual_xf(p))
		tints[key].append(Paint.tint(p, p.mesh))
	_heaps.at = to
	if to < parts.size():
		return false
	if not _heaps.has("todo"):
		_heaps.todo = _steps_of(g, tints, hewn, forms)
	var todo: Array[Callable] = _heaps.todo
	while not todo.is_empty():
		if far and Time.get_ticks_usec() > until:
			return false
		(todo.pop_front() as Callable).call()
	_heaps = {}
	return true


func _steps_of(g: Dictionary, tints: Dictionary, hewn: Dictionary, forms: Dictionary) -> Array[Callable]:
	var out: Array[Callable] = []
	var high := -INF  # где верхний ряд пушек: только он под открытым небом и отбрасывает тень
	for m: String in g:
		if m.contains("@"):
			high = maxf(high, (g[m][0] as Transform3D).origin.y)
	for m: String in g:
		out.append(func() -> void:
			var got := _pile(m, g[m], tints[m], not m.contains("#") and (not m.contains("@") or (g[m][0] as Transform3D).origin.y > high - 1.0))
			(got[0] as Node3D).visible = false
			_heaps.new[m] = got)
	for k: int in forms:
		out.append(func() -> void:
			_forms.merge(Shaped.show(self, {k: _forms[k]} if _forms.has(k) else {}, {k: forms[k]}, true), true))
	out.append(func() -> void: _hewn = Build.show_hewn(self, _hewn, hewn))
	out.append(_swap.bind(g, tints))
	out.append(func() -> void: battery.dress())
	out.append(func() -> void:
		var was := {}  # чего в судне больше нет
		for k: int in _forms:
			if not forms.has(k):
				was[k] = _forms[k]
		Shaped.show(self, was, {}, true)
		for k: int in was:
			_forms.erase(k)
		_moulding = forms.keys().any(func(k: int) -> bool: return not _forms.has(k))
		if not _moulding:
			Shaped.unveil(self))
	return out


## Новые сетки готовы: показать их вместо прежних.
func _swap(g: Dictionary, tints: Dictionary) -> void:
	battery.place.clear()
	for q: Array in _heaps.guns:
		battery.place[q[0]] = [q[1], q[2]]
	if _tie:
		_tie.queue_free()
		_tie = null
	if is_raft():
		_tie = MeshInstance3D.new()
		_tie.mesh = Rafting.ropes(self)
		_tie.material_override = G.mat("solid")
		Shade.cast(_tie, false)
		add_child(_tie)
	for m: String in _mm.keys():
		_mm[m].queue_free()
	_mm.clear()
	_laid.clear()
	boxes.clear()
	_guns = AABB()
	for m: String in _heaps.new:
		var got: Array = _heaps.new[m]
		_laid[m] = [g[m], tints[m]]
		_mm[m] = got[0]
		(got[0] as Node3D).visible = true
		if got.size() > 1:
			boxes[m] = got[1]
		if m.contains("@"):
			var box: AABB = boxes[m]
			_guns = box if _guns.size == Vector3.ZERO else _guns.merge(box)
	_heaps.new = {}
	if abode:
		abode._state = -1  # сетки новые: погасить те, что не видны


## Перо руля рисуется само по себе: за штурвалом видно, как оно поворачивается.
func _draw_rudder(p: Build.Piece) -> void:
	if _fin == null:
		_fin = MeshInstance3D.new()
		_fin.material_override = G.mat("solid")
		Shade.cast(_fin, true)
		add_child(_fin)
	_fin.mesh = Shaped.mesh(p.item, p.size, p.data)
	_fin.transform = p.xf


## Привод от штурвала к рулю: два каната или железные тяги.
func link_rudder(q: Build.Piece, iron: bool) -> void:
	var helm := _real(q)
	if helm == null or _rudder == null:
		return
	var a := Vector3(0, -q.size.y * 0.3, 0)
	var b := Vector3(-0.05, _rudder.size.y * 0.55, 0)
	var pa := helm.xf * a
	var pb := _rudder.xf * b
	rig.put("line", Transform3D(Basis.IDENTITY, (pa + pb) * 0.5), Vector3(pa.distance_to(pb), 0.04, 0.04), {"a": [Rig.rid_of(helm), a.x, a.y, a.z], "b": [Rig.rid_of(_rudder), b.x, b.y, b.z], "ropes": 0 if iron else 4, "iron": iron})
	G.snd.at("metal" if iron else "place_wood2", global_transform * pa)


## Слушается ли судно штурвала. Маленькой лодке хватает весла, судну на киле нужны руль и целый привод к нему.
func helm_link() -> String:
	if not _keeled:
		return ""
	if _rudder != null and _rudder.data.get("tiller", false):
		return ""
	if _rudder == null and not rows.is_empty():
		return ""
	if _rudder == null:
		return Lang.t("нет руля")
	for q in rig.lines:
		if q.data.get("role", "") == "steer":
			return ""
	return Lang.t("привод руля не проведён")


# --- физика


static func wind_dir() -> Vector3:
	var a := G.sky.time * 2.3 + sin(G.sky.time * 7.0) * 0.8 + G.seed_value % 7
	return Vector3(cos(a), 0, sin(a))


const NAP := 34.0  # дальше от игрока лодка на якоре дремлет: покачивается на волне, но не считается
var _nap := false


## Пустая лодка деревни у берега далеко от игрока. Ближе или в деле - обычное судно.
func _dozing() -> bool:
	if not bilge.holes.is_empty() or folk == "" or not moored or _len > Dinghy.SHORT or driven or held or sunk or hauling or stowed or not _afloat or not tow.is_empty() or berth != Vector3.INF or water > 0.01 or _grip < 1.0:
		return false
	if _nap and _stance.size() > 6 and int(_stance[6]) > 0 and G.player.deck != self and G.player.vehicle != self:
		return true  # сидит на дне у берега: пока на неё не ступили, ей незачем шевелиться и вблизи
	return global_position.distance_to(G.player.global_position) > (NAP - 6.0 if _nap else NAP)


## Земля вокруг ещё не готова, а стоящее судно уже видно: пусть стоит так, как встанет, когда к нему подойдут. Прежде оно замирало там,
## где его поставили, и подпрыгивало, стоило земле подгрузиться.
func _blind() -> bool:
	return folk != "" and moored and not held and not sunk and not hauling and not driven and stowed == null and tow.is_empty() and berth == Vector3.INF and water <= 0.01 and _wheels.is_empty() and not G.terrain.loaded(global_position)


## Столбики отсека, по которым считают силу воды: соседние слиты в один крупный, по пять чисел, как в _cols. Раньше брали каждый n-й:
## подъёмная сила уходила вбок на ладонь-другую, и ожившее судно на тихой воде валилось на 5-7 градусов, а осадка врала до полуметра.
func thin(r: Dictionary) -> PackedFloat32Array:
	var all: PackedInt32Array = r.cols
	if int(r.get("thin_n", -1)) == all.size():
		return r.thin
	r.thin_n = all.size()
	var step := float(all.size()) / maxi(12, (70 if _len > Dinghy.SHORT else 26) / maxi(1, bilge.rooms.size()))
	var wide := 1.0 if step < 3.0 else 2.0
	var far := maxf(1.0, ceilf(step / wide))
	var from := INF
	for i in all:
		from = minf(from, _cols[i * 5 + 1])
	var sum := {}  # клетка -> [x, z, низ, верх, площадь], всё с весом площади
	for i in all:
		var a := _cols[i * 5 + 4]
		var d := sqrt(a)
		var x := _cols[i * 5]
		var key := Vector2i(int(signf(x)) * (1 + int(absf(x) / (d * wide))) if absf(x) > 0.02 else 0, int((_cols[i * 5 + 1] - from + d * 0.5) / (d * far)))
		var q: Array = sum.get_or_add(key, [0.0, 0.0, 0.0, 0.0, 0.0])
		for k in 4:
			q[k] += _cols[i * 5 + k] * a
		q[4] += a
	var out := PackedFloat32Array()
	for q: Array in sum.values():
		out.append_array([q[0] / q[4], q[1] / q[4], q[2] / q[4], q[3] / q[4], q[4]])
	r.thin = out
	return out


## Как судно стоит на тихой воде: [начало судна над водой, наклон носа вверх, крен, остаток силы и момента в долях веса, шагов].
## Силы те же, что в _buoy: столбики корпуса, дерево, вода в трюме, запас остойчивости. at - место на воде: там, где мелко, судно
## опирается ещё и о дно. Нужно, чтобы дремлющее и настоящее судно стояли одинаково и оно не подскакивало, когда к нему подошли.
func poise(at := Transform3D.IDENTITY, sea := 0.0, shoal := false) -> Array:
	if _cols.is_empty() and _solid.is_empty():
		return [0.0, 0.0, 0.0, 1.0, 1.0, 0, 0]
	var lo := INF
	var area := 0.0
	var sum := _cols.size() / 5
	for i in sum:
		lo = minf(lo, _cols[i * 5 + 2])
		area += _cols[i * 5 + 4]
	if sum == 0:
		lo = _solid[0].y
	# Дно под килем: нос, корма и середина. Поворот и место не меняются, поэтому меряем один раз.
	var feet := []
	if shoal and bilge.keel_piece:
		var kp := bilge.keel_piece
		var low := -Shaped.KEEL.x * 0.5 - Shaped.deep(kp.data, kp.size.x)
		for i in 7:
			var a := kp.xf * Vector3(kp.size.x * (i / 6.0 - 0.5) * 0.92, low, 0)
			var w := at * a
			feet.append([a, G.world.surface(w.x, w.z, sea + 0.5) - sea])
		# И скулы: на отмели лодка ложится на бок, пока не обопрётся днищем.
		for r in bilge.rooms:
			var c := thin(r)
			for i in range(0, c.size(), 5):
				var a := Vector3(c[i], c[i + 2] - Shaped.THICK, c[i + 1])
				var w := at * a
				feet.append([a, G.world.surface(w.x, w.z, sea + 0.5) - sea])
	var yaw := Basis(Vector3.UP, at.basis.get_euler().y)
	var hard := _wide * _len * 4.0  # дно держит вчетверо жёстче воды
	var kh := maxf(area, _len * _wide * 0.25)
	var weight := mass / 1000.0  # всё в тоннах воды
	var y := -lerpf(lo, 0.0, 0.5)
	var pitch := 0.0
	var roll := 0.0
	var f := 0.0
	var tq := Vector3.ZERO
	var n := 0
	var on := 0
	var shaken := feet.is_empty()
	while n < (90 if shaken and feet.is_empty() else 220):
		n += 1
		var b := Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll)
		var com := b * center_of_mass
		f = -weight
		tq = Vector3.ZERO
		for q in _solid:
			var p := b * Vector3(q.x, q.y, q.z)
			var k := clampf(0.5 - (p.y + y) / 0.34, 0.0, 1.0) * q.w * (1.0 - 0.62 * _soak)
			f += k
			tq += (p - com).cross(Vector3(0, k, 0))
		for r in bilge.rooms:
			var c := thin(r)
			for i in range(0, c.size(), 5):
				var p := b * Vector3(c[i], c[i + 2], c[i + 1])
				var h := clampf(-(p.y + y), 0.0, c[i + 3] - c[i + 2])
				if h > 0.0:
					var up := h * c[i + 4]
					f += up
					tq += (p + b.y * h * 0.5 - com).cross(Vector3(0, up, 0))
		if bilge.keel:
			tq += b.y.cross(Vector3.UP) * weight * _wide * 0.34
		on = 0
		for q: Array in feet:
			var p := b * (q[0] as Vector3)
			var press := float(q[1]) - (p.y + y)
			if press > 0.0:
				on += 1
				f += press * hard
				tq += (p - com).cross(Vector3(0, press * hard, 0))
		var soft := kh + on * hard
		y += clampf(f / soft * 0.7, -0.4, 0.4)
		pitch = clampf(pitch + clampf(tq.x / (soft * _len * _len * 0.08 + weight * _len * 0.1) * 0.6, -0.05, 0.05), -0.5, 0.5)
		roll = clampf(roll + clampf(tq.z / (kh * _wide * _wide * 0.08 + weight * _wide * 0.40) * 0.6, -0.05, 0.05), -0.6, 0.6)
		if absf(f) < weight * 0.002 and absf(tq.x) < weight * _len * 0.0005 and absf(tq.z) < weight * _wide * 0.0005:
			if shaken or on == 0:
				break
			# На одном киле лодка не стоит: чуть качнуть, и она либо вернётся, либо ляжет на скулу.
			shaken = true
			roll += 0.04 if roll >= 0.0 else -0.04
	return [y, pitch, roll, absf(f) / weight, Vector2(tq.x, tq.z).length() / weight, n, on]


var _stance := []  # как стоит на этом месте, см. poise
var _stance_at := Vector3.INF
var _stood := false  # уже жило настоящей физикой: дальше только плавно
static var _poised := -1  # в каком кадре уже считали: на лодку уходит миллисекунда-другая, считаем по одной


## Волна под корпусом: [насколько поднята вода в среднем, уклон к носу, уклон к правому борту]. Настоящее судно ложится на волну
## именно так, поэтому и то, что ведут без сил, стоит на той же воде: иначе в миг, когда оно оживает, его подбрасывало бы к волне.
func swell(p := global_position, yaw := global_rotation.y) -> Vector3:
	var w := G.water
	if absf(G.world.water_level(p.x, p.z)) > 0.01:
		return Vector3.ZERO  # на реке и озере волны нет
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	var r := Vector3(cos(yaw), 0, -sin(yaw))
	var a := _len * 0.30
	var b := _wide * 0.30
	var up := w.wave(p.x + f.x * a, p.z + f.z * a)
	var back := w.wave(p.x - f.x * a, p.z - f.z * a)
	var right := w.wave(p.x + r.x * b, p.z + r.z * b)
	var left := w.wave(p.x - r.x * b, p.z - r.z * b)
	return Vector3((up + back + right + left + w.wave(p.x, p.z)) * 0.2, (up - back) / (a * 2.0), (right - left) / (b * 2.0))


## Качание на волне без счёта сил, true - качается: высота, дифферент и крен те же, что у настоящего судна на этом месте, и к ним волна.
func _sway(dt: float) -> bool:
	var p := global_position
	var l := G.world.water_level(p.x, p.z)
	if l < -900.0:
		return false
	var first := not _nap
	if first or _stance.is_empty() or G.flat(p - _stance_at).length() > 0.5:
		if _poised == Engine.get_process_frames():
			return _nap  # не дождалась счёта - пока живёт как обычно
		_poised = Engine.get_process_frames()
		_stance = poise(global_transform, l, true)
		_stance_at = p
	if first:
		_nap = true
		_speed_in = Vector3.ZERO  # дремлет - хода нет, и удара по старому ходу не считают
		_kept[3] = 0.0  # сила, что держала до дремоты, к пробуждению уже чужая
		_owed = 0.0
		freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		freeze = true
	if has_meta("swing"):
		var w := -wind_dir()
		var off := angle_difference(global_rotation.y, atan2(-w.x, -w.z))
		global_rotate(Vector3.UP, clampf(off * 0.25, -0.05, 0.05) * dt)
		if absf(off) < 0.05:
			remove_meta("swing")
	# Севшая на дно лежит на дне, а не ходит вместе с волной.
	var s := swell() if int(_stance[6]) == 0 else Vector3.ZERO
	var k := 1.0 - exp(-dt * 9.0)
	var turn := Basis(Vector3.UP, global_rotation.y) * Basis(Vector3.RIGHT, float(_stance[1]) + atan(s.y)) * Basis(Vector3.BACK, float(_stance[2]) + atan(s.z))
	if first and not _stood:
		_stood = true
		_afloat = true
		k = 1.0  # только что встала в мир: сразу так, как будет стоять
	p.y = lerpf(p.y, l + s.x + float(_stance[0]), k)
	global_transform = Transform3D(global_basis.slerp(turn, k).orthonormalized(), p)
	return true


var _to := Vector3.ZERO  # куда и как быстро судно ведёт тот, кто считает не в шаге физики
var _to_k := 0.0
var _yaw_to := 0.0
var _yaw_k := 0.0
var _led_at := -10  # в каком кадре вели


## Вести судно из кадра, а не из шага физики: to - желаемый ход, k - как настойчиво, yaw - желаемый поворот, рад/с. Действует до
## следующего кадра. Скорость тела из кадра не пишут: там она известна с прошлого шага, и запись отменяет в последнем шаге всё -
## и вес, и воду. Судно, которое так «держали» каждый кадр, ровно всплывало в небо и потом падало.
func lead(to: Vector3, k: float, yaw := 0.0, yaw_k := 0.0) -> void:
	_to = to
	_to_k = k
	_yaw_to = yaw
	_yaw_k = yaw_k
	_led_at = Engine.get_process_frames()


func _physics_process(dt: float) -> void:
	if not Laps.on:
		_each_step(dt)
		return
	var since := Laps.open()
	_each_step(dt)
	Laps.shut(&"шаг судов", since)


var _lay_at := Vector3.INF  # где судно стояло


## Стояло и двинулось: кто лежал на нём или был к нему прислонён, просыпается и падает. Иначе доска, что стояла у борта шлюпки на
## стапеле, так и висела над песком, когда шлюпку спустили.
func _uncover() -> void:
	if _lay_at == Vector3.INF:
		if linear_velocity.length_squared() < 0.0025:
			_lay_at = global_position
		return
	if _lay_at.distance_squared_to(global_position) < 0.16:
		return
	var half := Vector3(_len * 0.5 + 0.4, _len * 0.3 + 1.0, _len * 0.5 + 0.4)
	for q in G.loose.lying(AABB(_lay_at - half, half * 2.0)):
		q.wake()
	_lay_at = Vector3.INF


func _each_step(dt: float) -> void:
	if parts.is_empty():
		return
	if _hull_dirty:
		_measure()
	elif _load_dirty:
		_weigh()
	if (_dozing() or _blind()) and (_nap and global_position.distance_squared_to(G.player.global_position) > 22500.0 or _sway(dt)):
		return
	if _nap:
		_nap = false
		linear_velocity = Vector3.ZERO  # покачивание, пока её вели, телу толчком не достаётся
		angular_velocity = Vector3.ZERO
	if (Engine.get_physics_frames() + get_instance_id()) % 16 == 0:
		_uncover()
	if adrift == null and Battery.rough():
		adrift = Adrift.new(self)
	if adrift:
		adrift.step(dt)
	if stowed:
		if is_instance_valid(stowed) and not stowed.lost and not stowed.sunk:
			global_transform = stowed.global_transform * _berth
			linear_velocity = stowed.linear_velocity
			return
		stowed = null
		freeze = false
	if not rows.is_empty() and (freeze or not driven and rowed <= 0.0):
		for r in rows:
			if is_instance_valid(r):
				r.active = false  # судно замерло или встало: вёсла укладывают вдоль борта
	if not G.terrain.loaded(global_position) and not (coxed > Time.get_ticks_msec() and Pilot.depth(global_position) > 1.0):  # на глубине гребцам дно не нужно
		freeze = true
		if not tow.is_empty():
			_slide_in(dt)
		elif berth != Vector3.INF and folk != "" and not held and not sunk:
			_ease_in(dt)
		elif _slid:
			_settle(dt)
		return
	_slid = false
	if held:
		# Вытащена на берег: стоит ровно на подпорках, пока не потянут в воду.
		freeze = true
		_afloat = false
		return
	if freeze and not sunk:
		freeze = false
	_stood = true
	_speed_in = linear_velocity
	var up := global_basis.y
	var sub_k := _buoy(dt)
	_afloat = sub_k > 0.02
	if Engine.get_process_frames() - _led_at <= 1:
		apply_central_force(((_to - linear_velocity) * Vector3(1, 0, 1) * _to_k).limit_length(2.5) * mass)
		if _yaw_k > 0.0:
			angular_velocity.y = lerpf(angular_velocity.y, _yaw_to, minf(1.0, dt * _yaw_k))
	if _slip > 0.0:
		_slip -= dt
		if sub_k > 0.25 or _slip <= 0.0:
			_slip = 0.0
			physics_material_override = null
		elif linear_velocity.length() < 0.6 and _slip > 25.0:
			apply_central_force(_slip_dir * mass * 1.6)  # первые секунды подталкивает собственный вес, осевший на полозья
	if not rows.is_empty():
		_rowing(dt)
	if _paddle > 0.0:
		_paddle -= dt
		if _afloat:
			apply_central_force(_paddle_dir * _paddle_n)
			var turn := global_basis.x.dot(_paddle_dir)
			apply_torque(Vector3.UP * -turn * 260.0 * _len)
	if _afloat and not moored:
		if _sail > 0.0:
			_sailing()
		if not rig.spars.is_empty():
			_under_canvas()
	if moored:
		linear_velocity *= 1.0 - dt * 3.0 * maxf(0.12, _grip)
		angular_velocity.y *= 1.0 - dt * 3.0
		if has_meta("swing"):
			# На рейде судно само встаёт носом к ветру.
			var w := -wind_dir()
			var off := angle_difference(global_rotation.y, atan2(-w.x, -w.z))
			angular_velocity.y = clampf(off * 0.25, -0.05, 0.05)
			if absf(off) < 0.05:
				remove_meta("swing")
		if _grip < 1.0 and _afloat:
			apply_central_force(wind_dir() * (0.3 + G.sky.wind) * mass * 0.35 * (1.0 - _grip))
	if not _wheels.is_empty() and not _afloat:
		_rolling(dt)
	if not driven:
		throttle = move_toward(throttle, 0.0, dt * 0.4)
		_steer = 0.0
	# Разбитый корпус набухает и через минуту уходит на дно; плот из цельных брёвен - нет.
	if _had > 0.3 and _afloat and (_room < _had * 0.2 or water > _room * 0.9):
		_soak = minf(1.0, _soak + dt / 45.0)
	else:
		_soak = maxf(0.0, _soak - dt / 60.0)
	_tick -= dt
	if _tick < 0.0:
		_tick = 1.0
		_storm()
		_shoal()
		_held_fast()
		_grip = Machine.grip(self)
		Fouling.grow(self, 1.0)
		_mast_strain()
		_pressure()
		_check_sunk()
	if not tow.is_empty():
		_warp_in(dt)
	if _heave_t > 0.0:
		# Волоком: по дну корпус сам не скользит, его подают руками, пока под килем не станет свободно.
		_heave_t -= dt
		if _touch():
			global_position += _heave * dt * 1.5 * minf(1.0, _heave_t * 3.0)
			linear_velocity = Vector3(_heave.x * 0.6, maxf(linear_velocity.y, 0.0), _heave.z * 0.6)
	if berth != Vector3.INF and (_afloat or _aground > 0.0):
		var goal := berth if berth_by.is_empty() else berth_by[0]
		var to := (goal - global_position) * Vector3(1, 0, 1)
		var left := to.length()
		var pace := 1.0
		if _led and global_position.distance_to(G.player.global_position) < Haulers.FAR_OFF:
			pace = _led_by()
		_haul_idle += dt * pace
		if left < _haul_best - 0.3:
			_haul_best = left
			_haul_idle = 0.0
		if driven or berth_by.is_empty() and left < 1.2:
			berth = Vector3.INF
			moored = not driven
		elif not berth_by.is_empty() and (left < 2.0 or _haul_idle > 9.0):
			berth_by.pop_front()
			_haul_best = 1e9
			_haul_idle = 0.0
		else:
			apply_central_force((to.normalized() * 1.5 * pace - linear_velocity * Vector3(1, 0, 1)) * mass * 0.9 * clampf(up.y * 5.0 - 4.0, 0.0, 1.0))  # кренится - не тянут
			# Село на мель у берега: артель сталкивает его на глубину.
			_aground = _aground + dt * pace if linear_velocity.length() < 0.25 else 0.0
			if _aground > 2.5:
				global_position += to.normalized() * dt * 1.1 * pace
				global_position.y = maxf(global_position.y, berth.y - 0.1)
				linear_velocity.y = 0.0
			# Упёрлось в причал уже на воде - тут и стоять, иначе канатом перевернёт.
			if (_aground > 8.0 or _haul_idle > 12.0) and _afloat and G.water.level(global_position) > -900.0:
				berth = Vector3.INF
				moored = true
	if berth == Vector3.INF and _led:
		_led = false
		if is_instance_valid(hands_on):
			hands_on.finish()
	if berth == Vector3.INF and _haul_best < 1e8:
		berth_by.clear()
		_haul_best = 1e9
		_haul_idle = 0.0
	if up.y < 0.2 and _afloat and water < _room and _room > 0.05:
		for r in bilge.rooms:
			r.water += dt * 0.8 * float(r.room) / _room
		bilge.total(self)


## Стапель далеко от игрока: там мир не считается, судно просто скользит по тому же пути.
func _slide_in(dt: float) -> void:
	var to := ((tow[0] as Vector3) - global_position) * Vector3(1, 0, 1)
	if to.length() < 1.5:
		tow.pop_front()
		if tow.is_empty():
			haul_out()
		return
	var d := to.normalized()
	global_position += d * 2.0 * dt
	global_rotation = Vector3(0, lerp_angle(global_rotation.y, atan2(-d.x, -d.z), 1.0 - exp(-dt * 0.6)), 0)


## Спущенное деревней судно ведут к причалу с берега. Доля полного хода: никого у канатов - ноль.
func _led_by() -> float:
	if not is_instance_valid(hands_on) or hands_on.gone:
		var land := Exodus.shore_near(berth, 45.0)
		if land != Vector3.INF:
			Haulers.call_to(self, "warp", land, land - berth)
	return hands_on.pace() if is_instance_valid(hands_on) else 1.0


## То же, когда земля под судном ещё не загружена, а видно его и отсюда: физика там не считается, но и посреди спуска оно не застывает.
func _ease_in(dt: float) -> void:
	var to := ((berth if berth_by.is_empty() else berth_by[0]) - global_position) * Vector3(1, 0, 1)
	if to.length() < 1.2:
		if berth_by.is_empty():
			berth = Vector3.INF
			moored = true
			_led = false
			if is_instance_valid(hands_on):
				hands_on.finish()
		else:
			berth_by.pop_front()
		return
	var pace := _led_by() if _led and global_position.distance_to(G.player.global_position) < Haulers.FAR_OFF else 1.0
	global_position += to.limit_length(1.2 * pace * dt)
	var l := G.world.water_level(global_position.x, global_position.z)
	if l > -900.0:
		global_position.y = move_toward(global_position.y, maxf(berth.y - 0.1, l - 0.1), dt * 0.3)
	global_basis = global_basis.slerp(Basis(Vector3.UP, global_rotation.y), 1.0 - exp(-dt)).orthonormalized()


var _over := -10000  # когда вода последний раз шла через планширь
var _slid := false  # съехало в воду, а на плаву ещё не считалось


## Судно скатили туда, где земля ещё не готова или уже убрана: силы там не считают, и оно висело бы над водой, как сошло с берега.
## Оседает до той высоты, на какой плавает, и числится на плаву.
func _settle(dt: float) -> void:
	var l := G.world.water_level(global_position.x, global_position.z)
	if l < -900.0:
		_slid = false
		return
	if _stance.is_empty() or G.flat(global_position - _stance_at).length() > 0.5:
		_stance = poise(global_transform, l, true)
		_stance_at = global_position
	var y := l + float(_stance[0])
	global_position.y = move_toward(global_position.y, y, dt * 0.8)
	var level := Basis(Vector3.UP, global_rotation.y) * Basis(Vector3.RIGHT, float(_stance[1])) * Basis(Vector3.BACK, float(_stance[2]))
	global_basis = global_basis.slerp(level, 1.0 - exp(-dt * 3.0)).orthonormalized()
	if absf(global_position.y - y) < 0.01 and global_basis.y.dot(level.y) > 0.9999:
		_slid = false
		_afloat = true


## Команда тянет судно канатами по фарватеру, а у стапеля - на полозья. Никого у канатов - судно стоит.
func _warp_in(dt: float) -> void:
	if not is_instance_valid(hands_on) or hands_on.gone:
		var s := G.build.parts.get(tow_slip) as Build.Piece
		s = s if s else near_slip()
		var l := Slip.line(s) if s else {}
		var in_ := -(l.dir as Vector3) if s else -global_basis.z
		Haulers.call_to(self, "warp", Slip.berth(l, _len) + in_ * (_len * 0.5 + 1.0) if s else tow[-1], in_)
	var pace := hands_on.pace()
	var to := ((tow[0] as Vector3) - global_position) * Vector3(1, 0, 1)
	if to.length() < maxf(3.0, _len * 0.55):  # у мелкого места длинный корпус кружил бы вокруг точки
		tow.pop_front()
		if tow.is_empty():
			G.say(Lang.t("Раз-два, взяли! Судно пошло на стапель"), "ok")
			haul_out()
		return
	var d := to.normalized()
	moored = false
	driven = false
	apply_central_force((d * 2.4 * pace - linear_velocity * Vector3(1, 0, 1)) * mass * 1.2)
	if pace <= 0.0:
		return
	# Днище цепляет дно: артель проволакивает судно.
	_drag = _drag + dt if linear_velocity.length() < 0.35 else maxf(0.0, _drag - dt)
	if _drag > 2.0:
		global_position += d * dt * 1.4 * pace
		if _drag > 14.0 / pace or tow.size() == 1 and to.length() < _len * 0.5 + 4.0:
			_drag = 0.0
			tow.clear()
			G.say(Lang.t("Раз-два, взяли! Судно пошло на стапель"), "ok")
			haul_out()
			return
	var turn := (-global_basis.z * Vector3(1, 0, 1)).normalized().signed_angle_to(d, Vector3.UP)
	angular_velocity.y = lerpf(angular_velocity.y, clampf(turn, -1.0, 1.0) * 0.5, dt * 2.0)
	_creak -= dt
	if _creak < 0.0:
		_creak = 2.4
		G.snd.any("creak", 3, global_position, -2.0)


var _creak := 0.0
var _drag := 0.0


var _kept := [Vector3.ZERO, Vector3.ZERO, 1.0, 0.0]  # сила воды, её момент, торможение поворота и доля под водой с прошлого счёта
var _owed := 0.0  # сколько времени прошло без счёта; 0 - считали в прошлом шаге физики


## Стоит на якоре сухое, не на нём игрок и он не рядом: воду под таким считаем через шаг, а между ними держим прежнюю силу.
func _easy() -> bool:
	return moored and not driven and not sunk and not stuck and water <= 0.01 and tow.is_empty() and berth == Vector3.INF and G.player.deck != self and G.player.vehicle != self and linear_velocity.length_squared() < 0.25 and global_basis.y.y > 0.9 and global_position.distance_squared_to(G.player.global_position) > (_len + 8.0) * (_len + 8.0)


## Выталкивание по столбикам корпуса и по самому дереву. Возвращает долю погружения.
func _buoy(dt: float) -> float:
	if _owed <= 0.0 and float(_kept[3]) > 0.0 and _easy():
		_owed = dt
		apply_central_force(_kept[0])
		apply_torque(_kept[1])
		angular_velocity *= float(_kept[2])
		return _kept[3]
	dt += _owed
	_owed = 0.0
	_kept[3] = 0.0
	var t := global_transform
	var o := t.origin
	var world := G.world
	var half := _len * 0.5
	var l0 := world.water_level(o.x, o.z)
	var l1 := world.water_level(o.x + half, o.z)
	var l2 := world.water_level(o.x - half, o.z)
	var l3 := world.water_level(o.x, o.z + half)
	var l4 := world.water_level(o.x, o.z - half)
	var most := maxf(maxf(maxf(l0, l1), maxf(l2, l3)), l4)
	if most < -900.0:
		return 0.0
	# Рангоут и надстройку вода не достаёт: выше гребня с запасом её уровень не спрашивают. Дерево лежит снизу вверх, дальше не идём.
	var crest := most + G.water.amp + 1.2
	var lean := absf(t.basis.x.y) * _solid_reach.x + absf(t.basis.z.y) * _solid_reach.y
	var rise := t.basis.y.y
	var deep := G.water.amp + 0.2
	if rise < 0.3:
		crest = INF  # лежит на боку: считаем всё
	var f := Vector3.ZERO
	var tq := Vector3.ZERO
	var wet := 0.0
	var total := _solid_sum
	var com := t * center_of_mass
	var sea := G.water
	for s in _solid:
		if o.y + rise * s.y - lean > crest:
			break
		var p := t * Vector3(s.x, s.y, s.z)
		if p.y > crest:
			continue
		# То же, что Water.level, но у самого дна гребни волн не считают: там дерево под водой целиком при любой волне.
		var l := world.water_level(p.x, p.z)
		if absf(l) < 0.01 and p.y > l - deep:
			l += sea.wave(p.x, p.z)
		if l < -900.0:
			continue
		var k := clampf((l - p.y) / 0.34 + 0.5, 0.0, 1.0)
		if k > 0.0:
			var q := Vector3(0, 9800.0 * s.w * k * (1.0 - 0.62 * _soak), 0)
			f += q
			tq += (p - com).cross(q)
			wet += s.w * k
	# Столбики корпуса: снаружи давит море, изнутри - вода отсека, у каждого свой уровень. Отсюда сами выходят и осадка,
	# и крен к затопленному борту, и то, как вода в трюме раскачивает судно.
	surge.flow(self, dt)
	bilge.flow(self, dt)
	for r in bilge.rooms:
		var cols := thin(r)
		var inner: float = r.level
		for i in range(0, cols.size(), 5):
			var p := t * Vector3(cols[i], cols[i + 2], cols[i + 1])
			var l := G.water.level(p)
			var side: float = cols[i + 3] - cols[i + 2]
			var a: float = cols[i + 4]
			var depth := l - p.y if l > -900.0 else 0.0
			var h := clampf(depth, 0.0, side)
			var fill := clampf(inner - p.y, 0.0, side)
			if h <= 0.0 and fill <= 0.0:
				continue
			var up := Vector3(0, 9800.0 * a * (h - fill), 0)
			f += up
			# Середина столба воды выше его дна: при крене она уходит вбок и держит высокое судно.
			var mid := t.basis.y * (h + fill) * 0.5
			tq += (p + mid - com).cross(up)
			wet += a * h
			if depth > side and float(r.water) < float(r.room):
				r.water += a * sqrt(depth - side) * 0.55 * dt
				bilge.leaking = 1.0
				_over = Time.get_ticks_msec()
	if bilge.leaking > 0.0 and water < _room * 0.98 and _leak_say < Time.get_ticks_msec() and (G.player.deck == self or G.player.vehicle == self):
		_leak_say = Time.get_ticks_msec() + 9000
		if Time.get_ticks_msec() - _over < 1000 and bilge.inrush <= 0.0:
			G.say(Lang.t("Вода идёт через борт: судно завалило или придавило. Выровняй его и вычерпывай"), "bad")
		else:
			G.say(Lang.t("Течь! Черпай ведром и заделывай дыру"), "bad")
		G.snd.at("bubble", o)
	if wet > 0.0:
		if bilge.keel:
			# Запас остойчивости: сухое судно без лишних камней валкое, но само на борт не ложится. Вода в трюме его съедает.
			tq += t.basis.y.cross(Vector3.UP) * mass * 9.8 * _wide * 0.34 * (1.0 - clampf(water / maxf(0.1, _room * 0.3), 0.0, 1.0))
		tq += bilge.heap.cross(Vector3(0, -9800.0, 0))  # сперва судно валится к пробоине: вода там, где вошла
		# Вода тормозит: поперёк сильно, вдоль слабо.
		var v := linear_velocity
		var fw := t.basis * _forward
		var side_v := t.basis.x * v.dot(t.basis.x)
		var fwd_v := fw * v.dot(fw)
		var k := clampf(wet / maxf(0.2, mass / 1000.0), 0.0, 1.4)
		f += (-side_v * mass * 1.5 * k - fwd_v * (mass * 0.10 * sqrt(4000.0 / maxf(mass, 4000.0)) + absf(v.dot(fw)) * 26.0 * _wide) * k - Vector3(0, v.y, 0) * mass * 1.9 * k)
		var slow := 1.0 - minf(0.9, get_physics_process_delta_time() * 1.3 * k)
		angular_velocity *= slow
		# Полный трюм: судно тяжелее на ходу и хуже слушается руля.
		var heavy := clampf(water * 1000.0 / maxf(mass, 1.0), 0.0, 2.0)
		f += -fwd_v * mass * 0.10 * heavy * k
		apply_central_force(f)
		apply_torque(tq)
		_kept = [f, tq, slow, wet / maxf(total, 0.01)]
		if stuck and not (pilot and pilot.leads()):  # увязший киль держит, но шестами и верпом его как раз и выдёргивают
			linear_velocity *= 1.0 - minf(0.9, dt * 5.0)
			angular_velocity.y *= 1.0 - minf(0.9, dt * 5.0)
		if driven and not moored:
			var sp := v.dot(fw)
			# Без хода руль почти не слушается: нос отводят обстененным стакселем.
			apply_torque(Vector3.UP * -_steer * mass * _len * (0.10 + (0.16 * (1.0 - clampf(absf(sp), 0.0, 1.0)) if not rig.spars.is_empty() else 0.0) + clampf(absf(sp), 0.0, 6.0) * 0.12) * signf(sp + 0.3) / (1.0 + heavy) * (1.0 if helm_link() == "" else 0.08))
	return wet / maxf(total, 0.01)


func _sailing() -> void:
	var w := wind_dir() * (2.0 + G.sky.wind * 5.5)
	var fw := -global_basis.z
	var rel := w - linear_velocity
	# Парус ловит и боковой ветер; прямо против ветра не идёт.
	var a := fw.dot(w.normalized())
	var k := clampf(0.52 + a * 0.6, 0.14, 1.0) * (1.0 if driven else 0.15)
	apply_central_force(fw * k * _sail * rel.length_squared() * 3.6 * (1.0 if throttle >= -0.1 else 0.0))
	apply_torque(global_basis.z * w.dot(global_basis.x) * _sail * -9.0)


## Настоящие паруса: сила со всех полотен, крен и то, как держится мачта.
func _under_canvas() -> void:
	var q := rig.force()
	var f: Vector3 = q[0]
	# Мало людей - паруса стоят хуже, обросло днище - вязнет ход.
	if led:
		return  # ход держит капитан в строю
	var c := G.folk.fleet.of(self)
	var k := (lerpf(0.45 if hands() <= 12.0 else 0.22, 1.0, (c if c else G.folk.crew).pace(self)) if folk == "" else 1.0) * (1.0 - 0.38 * foul)
	# У больших судов полотна тянут сильнее: иначе тридцать тонн под всеми парусами еле ползут.
	k *= lerpf(1.0, 2.1, smoothstep(3000.0, 30000.0, mass))
	# Малым тоже помогаем: вода держит их сильнее, чем при таком весе должна.
	k *= lerpf(4.4, 3.0, smoothstep(3000.0, 14000.0, mass)) if mass < 40000.0 else lerpf(3.0, 1.0, smoothstep(40000.0, 200000.0, mass))
	if mass < 200000.0:
		k /= 1.0 + pow(maxf(0.0, linear_velocity.length() - 2.6) / 2.2, 2.0)  # в свежий ветер малое судно не глиссирует
	apply_central_force(Vector3(f.x, 0, f.z) * k)
	apply_torque(global_basis.z * -float(q[1]) * 0.55)


var _weak: Array = []  # [доска без опоры, сколько шпангоутов её держит]
var _weak_at := -1


## Доски, которым не хватает шпангоутов. Меняется это только вместе с корпусом, поэтому ищут после обмера, а не каждую секунду.
func _find_weak(s: Yard.Ship) -> void:
	_weak.clear()
	var xs: Array[float] = [-s.len() * 0.5, s.len() * 0.5]
	for p in sort("form:rib"):
		xs.append(float(p.data.x))
	for st in s.stations:
		if not st.has("p"):
			xs.append(float(st.x))  # полный нос держит сам штевень
	xs.sort()
	for p in sort("form:skin"):
		if int(p.data.side) == 0:
			continue
		var hold := maxi(0, xs.bsearch(float(p.data.at[1]) + 0.2) - xs.bsearch(float(p.data.at[0]) - 0.2, false))
		# Обломок у пробоины держится одним концом - так и задумано, его срывает не сразу.
		if hold >= 2 or hold == 1 and p.size.x < 0.8:
			continue
		_weak.append([p, hold])


## Вода давит на борт. Доску держат шпангоуты с обоих концов: перерубили один - она трещит и вдавливается внутрь.
func _pressure() -> void:
	var s := bilge.ship
	if s == null or not _afloat or not bilge.keel:
		return
	if _weak_at != _counted:
		_weak_at = _counted
		_find_weak(s)
	for e: Array in _weak:
		var p: Build.Piece = e[0]
		var hold: int = e[1]
		if not p in parts:
			continue
		var at: Vector3 = global_transform * p.xf.origin
		var deep: float = G.water.level(at) - at.y
		if deep < 0.15 or deep > 900.0:
			continue
		p.hp -= (2.0 + deep * 9.0) * (2 - hold)
		if G.rng.randf() < 0.3:
			G.snd.any("creak", 3, at, 2.0)
		if p.hp <= 0.0:
			if breach(at, 0.34) and (G.player.deck == self or G.player.vehicle == self):
				G.say(Lang.t("Доску без шпангоута выдавило водой"), "bad")
			return


## Крепкий ветер ломает мачту, если её не держат ванты: по одной с каждого борта хватает в любой шторм.
func _mast_strain() -> void:
	for p in rig.spars:
		var pull: float = p.data.get("load", 0.0)
		p.data.load = 0.0
		var mast := rig.mast_of(p)
		if mast == null or pull < 1100.0:
			continue
		var stays := rig.shrouds(mast)
		var step := {"keel": 1.7, "deck": 0.42}.get(mast.data.get("step", ""), 1.0) as float
		var hold := 1450.0 * step * (1.0 + stays * 1.6) * clampf(maxf(mast.size.y, mast.size.z) / 0.2, 0.5, 2.0) * maxf(1.0, pow(maxf(mast.size.y, mast.size.z) / 0.4, 2.0))
		if pull < hold:
			continue
		mast.hp -= (pull / hold - 0.8) * 40.0
		G.snd.any("creak", 3, global_transform * mast.xf.origin, 3.0)
		if mast.hp <= 0.0:
			_burst(mast)
			if G.player.deck == self or G.player.vehicle == self:
				G.player.shake(0.5)
				G.say(Lang.t("Мачту сломало ветром: её держат ванты - канаты от верха к бортам"), "bad")
			return
		if (G.player.deck == self or G.player.vehicle == self) and _strain < Time.get_ticks_msec():
			_strain = Time.get_ticks_msec() + 12000.0
			G.say(Lang.t("Мачта трещит. Убери парус или натяни ванты к бортам"), "bad")


## Сколько рук нужно, чтобы судно шло в полную силу.
func hands() -> float:
	return float(Complement.of(self).work)


## Сила упряжки: повозку тянут запряжённые звери, по две верёвки на каждого.
func _power() -> float:
	var f := 0.0
	for c: Creature in team.duplicate():
		if not is_instance_valid(c) or c.dead or c.yoke != self:
			team.erase(c)
			continue
		f += 1500.0 + 900.0 * c.height()
	return f


## Где идёт зверь номер i: парами перед повозкой.
func shaft(i: int) -> Vector3:
	var row := i / 2
	var x := 0.0 if team.size() == 1 else (-0.75 if i % 2 == 0 else 0.75)
	return global_transform * Vector3(x, 0, -_len * 0.5 - 1.5 - row * 2.4)


## Запрячь или распрячь ближнего прирученного зверя.
func _harness(a: Acts) -> void:
	if _wheels.is_empty() or _afloat:
		return
	if not team.is_empty():
		a.list.append(Acts.act(Lang.t("Распрячь"), "rope", "take", 0.8, func() -> void:
			for c in team:
				if is_instance_valid(c):
					c.yoke = null
					G.player.bag.gain({"id": "rope", "n": 2}, c.global_position)
			team.clear()))
	if team.size() >= 4:
		return
	for c: Node in G.fauna.get_children():
		var q := c as Creature
		if q == null or not q.tame or q.dead or q.grown < 1.0 or q.yoke != null or not q.kind in ["horse", "cow", "camel", "deer"] or q.global_position.distance_to(global_position) > _len * 0.5 + 6.0:
			continue
		a.list.append(Acts.act(Lang.t("Запрячь: %s") % Lang.low(q.title()).get_slice(",", 0), "rope", "put", 1.0, func() -> void:
			if not G.player.bag.spend("rope", 2):
				G.say(Lang.t("На упряжь нужны две верёвки"), "bad")
				return
			team.append(q)
			q.yoke = self
			freeze = false
			sleeping = false
			G.snd.at("equip", q.global_position)))
		return


func _rolling(dt: float) -> void:
	var fw := -global_basis.z
	var touch := 0
	var com := global_transform * center_of_mass
	for w in _wheels:
		var at := global_transform * w.xf.origin
		var r := w.size.y * 0.5
		var up := global_basis.y
		var h := G.ray(at + up * 0.3, at - up * (r + 0.22), G.LAYER_TERRAIN | G.LAYER_BUILD)
		if h.is_empty():
			continue
		touch += 1
		var gap: float = (at - (h.position as Vector3)).dot(up)
		var press := clampf((r + 0.18 - gap) / 0.3, 0.0, 1.6)
		var pv := linear_velocity + angular_velocity.cross(at - com)
		var spring := mass * 9.8 / _wheels.size() * 1.9 * press - pv.dot(up) * mass * 2.4 / _wheels.size()
		apply_force(up * maxf(0.0, spring), at - global_position)
		var side := global_basis.x * pv.dot(global_basis.x)
		apply_force(-side * mass * 3.6 / _wheels.size(), at - global_position)
	if touch == 0:
		return
	var drag := 0.25 if driven and absf(throttle) > 0.05 else 1.3
	if moored:
		drag = 8.0
	apply_central_force(-fw * linear_velocity.dot(fw) * mass * drag)
	if driven and touch > 1:
		var sp := linear_velocity.dot(fw)
		angular_velocity.y = lerpf(angular_velocity.y, -_steer * clampf(sp / 4.0, -1.0, 1.0) * 1.1, dt * 5.0)
		# Звери тянут, пока не разогнались до рыси.
		var pw := _power()
		if pw > 0.0 and sp < 7.5:
			apply_central_force(fw * minf(pw, mass * 6.0) * throttle)


var docked := false  # поставлено на стапель: это не гибель
var stuck := false  # сидит на мели
var _clear_n := 0  # сколько секунд подряд под килем чисто
var _shallow := 0.0


var _tug_t := 0.0  # сколько секунд игрок гребёт, а лодка ни с места


## Игрок налегает на вёсла, а лодка стоит: сказать, что её держит.
func _held_fast() -> void:
	if G.player.vehicle != self or not at_oars() or absf(throttle) < 0.3 or G.flat(linear_velocity).length() > 0.35:
		_tug_t = 0.0
		return
	_tug_t += 1.0
	if _tug_t != 3.0:
		return
	if moored:
		G.say(Lang.t("Гребём, а якорь на дне: сперва подними его"), "bad")
	elif Seaway.depth(global_position) < draft() + 0.12:
		G.say(Lang.t("Лодка сидит на мели: греби назад или выйди и столкни её"), "bad")
	else:
		G.say(Lang.t("Лодка упёрлась: греби назад и обойди"), "bad")


## Мель: у большого судна запас воды под килем считаем сами. Мелеет - предупреждаем, и есть время отвернуть; потом киль садится
## в грунт, и ход пропадает, пока дно не подкопать.
func _shoal() -> void:
	if not _afloat and not beached() or bilge.keel_piece == null or hauling or not tow.is_empty():
		stuck = false
		return
	var k := bilge.keel_piece
	var low := (global_transform * k.xf * Vector3(0, -Shaped.KEEL.x * 0.5 - Shaped.deep(k.data, k.size.x), 0)).y
	var room := 99.0
	for x: float in [-0.42, -0.2, 0.0, 0.2, 0.42]:
		var p := global_transform * k.xf * Vector3(k.size.x * x, 0, 0)
		room = minf(room, low - (G.world.surface(p.x, p.z, low + 3.0) if G.terrain.loaded(p) else G.world.height(p.x, p.z)))
	var mine := G.player.deck == self or G.player.vehicle == self
	var c := G.folk.fleet.of(self) if folk == "" else null
	var men := c != null and c.go and not c.ashore and not c.mates.is_empty()
	# Лодка к берегу подходит вплотную нарочно: о мелкой воде ей не кричат, а сидящей считают ту, что с командой и не идёт.
	var small := _len < 10.0
	if small and not men:
		stuck = false
		_shallow = 0.0
		return
	if room > 0.12:
		# Волна то поднимает судно над дном, то сажает обратно: снялось, когда под килем чисто и на подошве волны.
		_clear_n += 1
		if stuck and (_clear_n > 4 or room > 0.9):
			stuck = false
			if mine:
				G.say(Lang.t("Снялись с мели!"), "ok")
		if room > 0.9:
			_shallow = 0.0
			return
	else:
		_clear_n = 0
	if small and room > 0.05:
		return
	if _shallow == 0.0 and mine and not moored and not small:
		G.say(Lang.t("Мелко! Под килем %s м. Отворачивай на глубину") % G.fmt(maxf(0.0, room)), "bad")
		G.snd.any("creak", 3, global_position, 2.0)
	_shallow += 1.0
	if room < 0.05 and _shallow > (3.0 if small else 9.0) and not stuck and not moored and (not small or G.flat(linear_velocity).length() < 0.3):
		stuck = true
		if mine:
			G.say(Lang.t("Сели на мель. Команда стаскивает судно на глубину") if men else Lang.t("Сели на мель. Нырни и подкопай грунт под килем лопатой, судно всплывёт само"), "bad")


## Сидит на берегу у самой воды, но уже не плавает: корпус почти весь над ней.
func beached() -> bool:
	return not _afloat and not held and not hauling and stowed == null and _wheels.is_empty() and G.world.water_level(global_position.x, global_position.z) > -900.0


func _storm() -> void:
	if not _afloat or lost:
		return
	var rough := G.water.amp
	if rough > 1.05 and not moored:
		# В шторм ходят ходуном неприбитые доски.
		for i in 2:
			var p := parts[G.rng.randi() % parts.size()]
			# Обшивка и палуба на клиньях и всё, что стоит на остове, скреплено: их срывает разве что с плота из одних досок.
			if p.fix == "" and not p.nailed and not p.data.has("pegs") and not p.data.has("keel") and not p.data.has("rid") and G.rng.randf() < 0.05 * rough:
				p.hp -= 45.0
				G.snd.at("creak%d" % (1 + randi() % 3), global_transform * p.xf.origin)
				if p.hp <= 0.0:
					_burst(p)
					if G.player.deck == self or G.player.vehicle == self:
						G.say(Lang.t("Волной сорвало доску: прибивай обшивку гвоздями"), "bad")
					return


func _check_sunk() -> void:
	var o := global_position
	var l := G.water.level(o)
	var tall := maxf(3.0, 1.0 / maxf(bilge.box.w, 0.01)) if bilge.keel else 3.0
	var under := l > -900.0 and o.y + 1.2 < l and _room > 0.05 and water >= _room * 0.95 or l > -900.0 and o.y + tall < l
	if under and not sunk:
		sunk = true
		if G.player.vehicle == self:
			G.player.leave_vehicle()
			G.say(Lang.t("Судно пошло ко дну. Оно останется лежать здесь"), "bad")
	elif not under and sunk:
		sunk = false
	if linear_velocity.length() < 0.05 and angular_velocity.length() < 0.05 and not driven:
		_calm += 1.0
		if sunk and _calm > 4.0:
			freeze = true
	else:
		_calm = 0.0


## Колесо катится: кочку ниже своей оси оно переезжает, а не бьётся о неё. Удар - это камень или стена вровень с осью и выше.
func _rolls_over(shape: int, where: Vector3) -> bool:
	if _wheels.is_empty() or shape >= get_shape_owners().size() * 2:
		return false
	var p: Build.Piece = _owner.get(shape_find_owner(shape))
	return p != null and p.item == "wheel" and where.y < (global_transform * p.xf.origin).y - p.size.y * 0.1


## Сколько встречной скорости два судна потеряли друг о друга за этот шаг.
func _lost(s: PhysicsDirectBodyState3D, o: Vehicle) -> float:
	var was := _speed_in
	var now := s.linear_velocity
	if not o.freeze:
		was -= o._speed_in
		now -= PhysicsServer3D.body_get_direct_state(o.get_rid()).linear_velocity
	return (was - now).length()


func _integrate_forces(s: PhysicsDirectBodyState3D) -> void:
	var other: Vehicle = null
	var lost_v := 0.0
	var told := false
	for i in s.get_contact_count():
		if s.get_contact_collider_object(i) is CharacterBody3D:
			continue  # возница и люди на палубе едут вместе с ней, а человек на пути - не скала: доски от него не ломаются
		var n := s.get_contact_local_normal(i)
		var o := s.get_contact_collider_object(i) as Vehicle
		# Бьёт встречная скорость: стоящему судну достаётся от того, кто в него пришёл.
		var v := -(_speed_in - (o._speed_in if o and not o.freeze else Vector3.ZERO)).dot(n)
		if o and o != other:
			other = o
			told = false
			lost_v = _lost(s, o)
		if maxf(v, lost_v if o else 0.0) <= 3.4:
			continue
		var sh := s.get_contact_local_shape(i)
		if _rolls_over(sh, s.get_contact_collider_position(i)):
			continue
		# Нос входит меж досок, и касание приходится на торцы и кромки, поперёк хода: что таранят, люди судят и по потерянному ходу.
		# А доски ломает лишь удар в борт: иначе суда, что трутся бортами на волне, дырявили бы друг друга.
		if o and not told:
			told = true
			if folk != "" and (G.player.vehicle == o or o.folk == "" and G.player.deck == o):
				G.folk.hole.struck.call_deferred(self, s.get_contact_local_position(i), true)  # таранят судном игрока
			if o.freeze and o.folk != "" and (G.player.vehicle == self or folk == "" and G.player.deck == self):
				G.folk.hole.struck.call_deferred(o, s.get_contact_collider_position(i), true)
		if v <= 3.4:
			continue
		_crash.call_deferred(sh, v, s.get_contact_local_position(i))
		if o and o.freeze:
			# Судно в рейсе ведут по месту, и само удара оно не чует: считаем его за него.
			o._crash.call_deferred(s.get_contact_collider_shape(i), v, s.get_contact_collider_position(i))
		break


func _crash(shape: int, v: float, where: Vector3) -> void:
	if lost or shape >= get_shape_owners().size() * 2:
		return
	var p: Build.Piece = _owner.get(shape_find_owner(shape))
	if p == null:
		return
	if p.data.get("form", "") in ["skin", "rib", "keel"]:
		# О камни и мель: борт проламывает там, где ударило, и тем шире, чем быстрее шли.
		if _hurt_t > Time.get_ticks_msec():
			return
		_hurt_t = Time.get_ticks_msec() + 700
		G.snd.at("thud", where, 5.0)
		if G.player.deck == self or G.player.vehicle == self:
			G.player.shake(clampf(v * 0.12, 0.2, 1.0))
		if breach(where, clampf(0.12 + (v - 3.4) * 0.10, 0.15, 1.2)) and (G.player.deck == self or G.player.vehicle == self):
			G.say(Lang.t("Пробоина! Заделай доской или вычерпывай воду"), "bad")
		return
	var at := global_transform * p.xf.origin
	p.hp -= (v - 2.6) * 34.0 * (0.6 if p.nailed else 1.0)
	G.snd.at("thud", at, 3.0)
	G.player.shake(clampf(v * 0.1, 0.1, 0.9) if G.player.deck == self or G.player.vehicle == self else 0.0)
	if v > 11.0 and G.player.vehicle == self:
		G.player.hurt((v - 10.0) * 7.0, Lang.t("разбился"))
	if p.hp <= 0.0:
		_burst(p)


# --- управление


func board(q: Build.Piece) -> void:
	held = false
	driven = true
	# Пока его катят или везут, место ему каждый шаг ставят, а воду и силы не считают. Отпусти тело здесь - вес разгонял бы его на
	# месте: лодка стоит, а скорость растёт на десять метров в секунду за секунду.
	if is_physics_processing() and stowed == null:
		freeze = false
	_went = 0.0
	_went_at = global_position
	var link := helm_link()
	if link != "":
		G.say(Lang.t("Штурвал крутится впустую: %s") % link, "bad")
	sleeping = false
	var local := global_transform.affine_inverse() * q.xf
	var seat := Transform3D(Basis.IDENTITY, local.origin + Vector3(0, -q.size.y * 0.5, 0) + Vector3(0, 0.0, 0.72))
	if q.data.get("form", "") == "rudder":
		# У румпеля сидят на кормовой банке, лицом к носу.
		var aft: Build.Piece = null
		for p in parts:
			if p.data.get("form", "") == "thwart" and (aft == null or p.xf.origin.z > aft.xf.origin.z):
				aft = p
		if aft:
			seat.origin = aft.xf.origin + Vector3(float(aft.data.half) * 0.62 if aft.data.has("leg") else 0.0, 0, 0)
	_mine = -1
	if q.data.get("form", "") in ["thwart", "oars"] and not rows.is_empty():
		_mine = _pair_at(local.origin.z)
		if rows[_mine].piece.data.has("lay"):
			for p in parts:
				if p.data.get("form", "") == "thwart" and absf(float(p.data.x) - float(rows[_mine].piece.data.at)) < 0.1:
					seat.origin = p.xf.origin
		seat.origin += Vector3(0, 0, 0.95 if rows[_mine].piece.data.has("lay") else 0.23)  # чуть дальше в корму: рукояти перед глазами
	elif not rows.is_empty() and q.fix != "helm" and not rows[0].piece.data.has("lay"):
		_mine = 0  # в шлюпке от румпеля до вёсел рукой подать
	G.player.sit(self, seat)
	G.snd.ui("equip")
	if _mine >= 0 and rows[_mine].piece.data.has("lay"):
		G.say(Lang.t("За вёслами. Стик вперёд - грести, в стороны - поворот"))
		return
	if not rig.spars.is_empty() and helm_link() == "" and _rudder and _rudder.data.get("tiller", false):
		G.say(Lang.t("За румпелем. Парус поднимают фалом, ветер сделает остальное"))
	if _power() > 0.0 or _sail > 0.0 or not rig.spars.is_empty():
		return
	if _mine >= 0:
		G.say(Lang.t("За вёслами. Стик вперёд - грести, в стороны - поворот"))
		return
	if not _wheels.is_empty() and not _afloat:
		G.say(Lang.t("Повозку некому тянуть: запряги лошадь или корову"))
		return
	G.say(Lang.t("Вёсла в уключинах: сядь на банку и греби") if not rows.is_empty() else Lang.t("Паруса нет: можно грести веслом"))


func release() -> void:
	driven = false
	_mine = -1


## Ближняя к этому месту пара вёсел.
func _pair_at(z: float) -> int:
	var best := 0
	for i in rows.size():
		if absf(rows[i].position.z - 0.32 - z) < absf(rows[best].position.z - 0.32 - z):
			best = i
	return best


var _went := 0.0  # м/с, с которой судно и правда идёт: по пройденному месту
var _went_at := Vector3.ZERO


## Ход для глаз, м/с: не больше того, что судно прошло на самом деле.
func headway() -> float:
	return _went if freeze else minf(_went, G.flat(linear_velocity).length())


func drive(stick: Vector2, dt: float) -> void:
	_went = lerpf(_went, G.flat(global_position - _went_at).length() / maxf(dt, 0.001), 1.0 - exp(-dt * 5.0))
	_went_at = global_position
	if coxed > Time.get_ticks_msec() and stick.length() < 0.3:
		return  # правит и гребёт отряд, а игрок сидит
	_steer = move_toward(_steer, stick.x, dt * 3.0)
	throttle = move_toward(throttle, clampf(-stick.y, -0.5, 1.0), dt * 0.8)


var _mine := -1  # пара вёсел, за которой сидит игрок
var _hands := {}  # пара -> сколько секунд за ней ещё гребёт команда
var _call := 0.0  # сколько ещё звать людей на вёсла
var _ask := 0.0


## Человек команды гребёт этой парой: напоминает о себе каждый кадр.
func man(i: int) -> void:
	_hands[i] = 0.3


## Сидит ли игрок за вёслами.
func at_oars() -> bool:
	return _mine >= 0


## Какими парами грести команде: все, кроме той, что взял игрок. Пусто - на вёсла не зовут.
func oar_call() -> Array:
	return range(rows.size()).filter(func(i: int) -> bool: return i != _mine) if _call > 0.0 else []


var coxed := 0  # до какого мига лодку ведёт отряд: см. Rowers
var oars_till := 0  # до какого мига команда идёт на вёслах, убрав паруса


## Зовут на вёсла, когда гребёт сам игрок, когда парусов нет или когда они подняты, а ветер от них толку не даёт.
func _need_oars() -> bool:
	if not _afloat or moored or sunk or not driven or led:
		return false
	if _mine >= 0:
		return absf(throttle) > 0.1
	if throttle < 0.1:
		return false
	if oars_till > Time.get_ticks_msec():
		return true
	var up := 0.0
	var cloth := false
	for p: Build.Piece in rig.spars + rig.lines:
		if p.data.has("sail"):
			cloth = true
			up = maxf(up, float(p.data.get("up", 0.0)))
	return not cloth or up > 0.3 and (rig.force()[0] as Vector3).dot(-global_basis.z) < mass * 0.035


## Гребут: каждая занятая пара толкает лодку, поворачивают разной силой бортов и румпелем.
func _rowing(dt: float) -> void:
	for i in range(rows.size() - 1, -1, -1):
		if not is_instance_valid(rows[i]) or rows[i].is_queued_for_deletion():
			rows.remove_at(i)
	rowed = maxf(0.0, rowed - dt)
	if rowed > 0.0 and not driven:
		for i in rows.size():
			rows[i].active = i == 0
		return
	var mine := driven and _afloat and not moored and G.player.vehicle == self and _mine >= 0 and coxed <= Time.get_ticks_msec()
	_ask -= dt
	_call = maxf(0.0, _call - dt)
	if _ask < 0.0:
		_ask = 0.5
		if _need_oars():
			_call = 8.0
	for i: int in _hands.keys():
		_hands[i] = float(_hands[i]) - dt
		if float(_hands[i]) <= 0.0:
			_hands.erase(i)
	var crew := _hands.size() if driven and _afloat and not moored else 0
	if mine and G.player.energy <= 1.0:
		mine = false
	var on := mine or crew > 0
	row_power = move_toward(row_power, throttle if on else 0.0, dt * 2.0)
	var turning := absf(_steer) > 0.15 and on
	var going := absf(row_power) > 0.08 or turning
	for i in rows.size():
		rows[i].active = going and (i == _mine and mine or crew > 0 and _hands.has(i))
	if not on or not going:
		return
	if mine:
		G.player.energy = maxf(0.0, G.player.energy - dt * 0.35)
	var beat := 0.55 + 0.9 * maxf(0.0, -cos(Rowing.phase()))
	var k := 0.65 + 0.35 * (crew + int(mine))
	apply_central_force(-global_basis.z * row_power * (250.0 + mass * 0.42) * beat * k)
	apply_torque(Vector3.UP * -_steer * (mass * _len * 0.55 + 160.0) * beat)
	# Гребёт, а лодка ни с места: сидит на дне, и вёслами отталкиваются от грунта.
	_scrape = _scrape + dt if mine and absf(row_power) > 0.3 and linear_velocity.length() < 0.2 and _touch() else 0.0
	if _scrape > 1.0:
		_scrape = 0.0
		heave(-global_basis.z * signf(row_power))
	if sin(Rowing.phase()) > 0.97 and _splash <= 0.0:
		_splash = 1.0
		G.snd.any("splash", 3, global_position, -13.0)
	_splash -= dt


var _splash := 0.0
var _scrape := 0.0
var _heave := Vector3.ZERO
var _heave_t := 0.0


## Лежит ли судно килем на дне: воды под ним меньше, чем оно сидит.
func _touch() -> bool:
	var p := global_position
	for x: float in [-0.35, 0.0, 0.35]:
		var q := p - global_basis.z * _len * x
		var l := G.world.water_level(q.x, q.z)
		if l < -900.0 or l - G.world.surface(q.x, q.z, p.y + 2.0) < draft() + 0.12:
			return true
	return false


## Небольшую лодку сдвигают с мели руками или веслом: приподняли и подали вперёд.
func heave(dir: Vector3) -> void:
	sleeping = false
	var d := Vector3(dir.x, 0, dir.z).normalized()
	_heave = d
	_heave_t = 0.9
	if not _touch():
		linear_velocity = d * maxf(1.3, linear_velocity.dot(d))
	G.snd.any("creak", 3, global_position, 1.0)
	G.snd.any("splash", 3, global_position, -8.0)


func paddle(dir: Vector3) -> void:
	_paddle = 0.7
	_paddle_n = 420.0
	_paddle_dir = Vector3(dir.x, 0, dir.z).normalized()
	G.snd.any("splash", 3, G.player.global_position, -9.0)
	G.player.energy = maxf(0.0, G.player.energy - 1.2)


## Толчок шестом от дна или от берега: крепче, чем веслом. Севшее краем на песок сдвигает с места.
func punt(dir: Vector3) -> void:
	_paddle = 0.55
	_paddle_n = clampf(330.0 + mass * 1.1, 420.0, 1500.0)
	_paddle_dir = Vector3(dir.x, 0, dir.z).normalized()
	sleeping = false
	if _afloat and linear_velocity.length() < 0.25:
		linear_velocity += _paddle_dir * 0.35 + Vector3(0, 0.25, 0)


func options(a: Acts) -> void:
	if a.angler.busy():
		a.angler.options(a)
		return
	if a.hand_kind() == "rod":
		a.list.append(Acts.act(Lang.t("Забросить"), "rod", "cast", 0.7, func() -> void: a.angler.cast()))
	a.list.append(Rank.low(Acts.act(Lang.t("Встать"), "@up", "", 0.0, G.player.leave_vehicle)))
	a._o_kit(G.player.bag.hand())
	a.snack()
	if a.hand_kind() == "paddle" and _afloat:
		a.list.push_front(Acts.act(Lang.t("Грести"), a.hand_id(), "paddle", 0.9, func() -> void: paddle(-global_basis.z), true))
	rig.helm_acts(a, global_transform.affine_inverse() * G.player.global_position)
	a.list.append(Rank.low(Acts.act(Lang.t("На якорь") if not moored else Lang.t("Поднять якорь"), "anchor", "", 0.0, func() -> void:
		if not G.folk.seize.stops(self):
			var w := Weigh.order(self, moored)
			if w != "":
				G.say(w))))
	if G.folk.seas.open:
		a.list.append(Rank.low(Acts.act(Lang.t("Обычный ход") if G.folk.seas.long else Lang.t("Дальний ход"), "compass", "", 0.0, func() -> void: G.folk.seas.toggle())))
	var s := Lang.t("%d км/ч") % int(headway() * 3.6)
	if _sail > 0.0 or not rig.spars.is_empty():
		var d := -global_basis.z
		var k := d.dot(wind_dir())
		s += Lang.t(", ветер ") + (Lang.t("попутный") if k > 0.5 else Lang.t("встречный") if k < -0.5 else Lang.t("боковой"))
	if water > 0.02:
		s += Lang.t(". В трюме вода: %d%%") % int(water / maxf(_room, 0.01) * 100.0)
	a.label = s


func save() -> Dictionary:
	var out := []
	var kind := Dinghy.stock(self) if parts.all(func(p: Build.Piece) -> bool: return p.hp > _tough(p) - 0.5) else ""
	for p in parts if kind == "" else []:
		var x := p.data.duplicate()
		if p.nailed:
			x.nail = true
		out.append([p.item, G.xf_arr(p.xf), G.arr(p.size), x, snappedf(p.hp, 0.1)])
	var d := {"xf": G.xf_arr(global_transform), "water": water, "rooms": bilge.rooms.map(func(r: Dictionary) -> float: return snappedf(r.water, 0.001)), "moored": moored, "trap": trap, "held": held, "sunk": sunk, "folk": folk,  "on": [G.game.hulls().find(stowed), G.xf_arr(_berth)] if stowed and is_instance_valid(stowed) else [], "parts": out}
	if _down > 0:
		d.down = [_down, G.arr(berth) if berth != Vector3.INF else [], berth_by.map(func(p: Vector3) -> Array: return G.arr(p))]
	if kind != "":
		var keel := Dinghy.keel_of(self)
		d.boat = kind
		d.kit = 1
		d.key = int(keel.data.rid)
		d.xf = G.xf_arr(global_transform * keel.xf * Dinghy.TURN.affine_inverse())
		d.foul = foul
	return d


static func restore(d: Dictionary) -> void:
	var kind := Dinghy.legacy(d)
	if kind != "":
		# Дощатый ящик со штурвалом из прежних версий: на его месте встаёт настоящая лодка.
		var n := Dinghy.launch(Dinghy.fresh(kind), G.arr_xf(d.xf), d.folk)
		n.freeze = true
		n.moored = d.moored
		n.trap = d.get("trap", false)
		n.held = d.get("held", false)
		return
	if d.has("boat"):
		# Лодка по чертежу без переделок: записан только её номер.
		# Своя лодка из прежней записи остаётся какой была, деревенские - уже по новому чертежу.
		var n := Dinghy.launch(Dinghy.fresh(str(d.boat) + ("" if d.has("kit") or str(d.get("folk", "")) != "" else "_1"), int(d.key)), G.arr_xf(d.xf), d.get("folk", ""))
		n.freeze = true
		Dinghy.keel_of(n).data.foul = float(d.get("foul", 0.0))
		n.foul = float(d.get("foul", 0.0))
		n._wake(d)
		return
	var v := Vehicle.new()
	v.transform = G.arr_xf(d.xf)
	v.freeze = true
	Shaped.tuck(d.parts)
	for q: Array in d.parts:
		if not Items.has(q[0]):
			continue  # деталь прежней версии, которой в игре больше нет
		if SideLadder.stale(q[0], q[3]):
			v.trap = true
			continue
		var at := Items.refit(q[0], G.arr_xf(q[1]), G.vec(q[2]))
		v._shape(v._join(q[0], at[0], at[1], q[3]))
		v.parts[-1].hp = q[4]
	# До 2.223 готовым судам каталога забывали провести привод руля: один раз проводим, дальше перебитый - значит перебитый.
	if not v.parts.any(func(p: Build.Piece) -> bool: return p.item == "helm" and p.data.has("wired")):
		var line := Whole.steering(v.parts)
		if line:
			v._shape(v._join(line.item, line.xf, line.size, line.data))
		for p in v.parts:
			if p.item == "helm":
				p.data.wired = 1
	G.game.vehicles.add_child(v)
	v.reset_physics_interpolation()
	Yard.rearm(v)
	Turret.mend(v.parts)
	v._measure()
	Dinghy.dress(v, Dinghy.stock(v))
	v._wake(d)


## Что было с судном на минуту записи: вода по отсекам, якорь, хозяин.
func _wake(d: Dictionary) -> void:
	water = d.water
	var wet: Array = d.get("rooms", [])
	for i in bilge.rooms.size():
		bilge.rooms[i].water = float(wet[i]) if i < wet.size() else float(d.water) * float(bilge.rooms[i].room) / maxf(_room, 0.01) if wet.is_empty() else 0.0
	bilge.total(self)
	moored = d.moored
	held = d.get("held", false)
	sunk = d.sunk
	folk = d.get("folk", "")
	trap = trap or d.get("trap", false)
	if d.has("down"):
		# Записали посреди спуска: люди подойдут и докончат.
		if not (d.down[1] as Array).is_empty():
			berth = G.vec(d.down[1])
			berth_by.assign((d.down[2] as Array).map(func(p: Array) -> Vector3: return G.vec(p)))
		get_tree().create_timer(2.0).timeout.connect(func() -> void:
			if is_instance_valid(self) and not lost:
				go_water(int(d.down[0]) > 1, Vehicle.shores_at(global_position, _len * 0.6 + 4.0) if folk != "" else []))
