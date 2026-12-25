class_name Person
extends CharacterBody3D
## Житель деревни: работает днём, сидит у огня вечером, спит ночью. Скелет двигается кодом.

var village: Dictionary
var index := 0  # номер среди жителей: по нему узнают обиженного
var brain: Brain = null
var guest := false  # пришлый: воин, путник, вредитель
var pname := Lang.t("Иван")
var role := "farmer"
var woman := false
var hp := 60.0
var dead := false
var home := Vector3.ZERO
var job := Vector3.ZERO
var state := "idle"
var seed_v := 0
var _sk: Limbs
var _goal := Vector3.ZERO
var _t := 0.0
var _walk := 0.0
var _yaw := 0.0
var _stuck := 0.0
var _work := 0.0
var _tool: MeshInstance3D
var _angry := 0.0
var _bite := 0.0
var _talk := 0.0
var _odd := false  # какой ногой ступил последний раз
var _wave := 0.0
var _meet := 0.0
var kid := false
var _steps: Array = []  # что делает по поручению артели: см. Crew
var _on := false  # дошёл и работает
var _left := 0.0
var _beat_t := 0.0
var _load: MeshInstance3D
var _scare := 0.0


## Одежда по ремеслу: [рубаха, штаны]. Цвета - из рендеров-образцов.
const UNIFORM: Dictionary = {"smith": ["b9835a", "4a4038"], "guard": ["35557f", "5c4a3c"], "captain": ["a63f35", "e9dcc2"], "sailor": ["c94f3a", "35557f"]}
const LEGS: Array[String] = ["35557f", "5c4a3c", "4a4038", "6b7f4a"]
const SKIRTS: Array[String] = ["b5583f", "4f8f8a", "35557f", "6b7f4a"]
const HAIR: Array[String] = ["5b3a25", "2f2622", "a35a2c", "c9a05a", "8e8b88"]

var wear := ""  # особая одежда: стражник, матрос, капитан


## Рубаха; у молодой женщины этой краской идёт юбка, а светлая слилась бы с передником.
static func top(s: int, body: String, pal: Array) -> Color:
	return legwear(s, true) if body == "woman0" else pal[(s / 11) % pal.size()]


static func legwear(s: int, lady: bool) -> Color:
	var list := SKIRTS if lady else LEGS
	return Color(list[(s / 13) % list.size()])


static func mane(s: int, v: Dictionary, young := false) -> Color:
	return Color(HAIR[(s / 17) % (2 if (Folk.STYLE[v.style].skin as Color).r < 0.85 else HAIR.size() - int(young))])  # седых детей не бывает


## Имя жителя номер i, когда самого человека ещё нет.
static func name_of(v: Dictionary, i: int) -> String:
	var s := hash([v.id, i])
	var names: Array = Folk.NAMES_F if s % 2 == 0 else Folk.NAMES_M
	return names[(s / 7) % names.size()]


func setup(v: Dictionary, i: int) -> void:
	village = v
	index = i
	seed_v = hash([v.id, i])
	woman = seed_v % 2 == 0 and wear == ""
	var names: Array = Folk.NAMES_F if woman else Folk.NAMES_M
	pname = names[(seed_v / 7) % names.size()]
	collision_layer = G.LAYER_BODY
	collision_mask = G.SOLID
	platform_floor_layers = 0
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(55)
	var cs := CollisionShape3D.new()
	var c := CapsuleShape3D.new()
	c.radius = 0.26
	c.height = 1.7
	cs.shape = c
	cs.position.y = 0.85
	add_child(cs)
	_sk = Limbs.new()
	add_child(_sk)
	var look: Array = ["woman0", "woman1", "woman0"] if woman else ["man0", "man1", "man2"]
	var body: String = look[(seed_v / 23) % 3]
	if not woman:
		body = wear if wear != "" else {"farmer": "man2", "smith": "smith", "fisher": "sailor"}.get(role, body)
	_sk.setup(body, G.meta.rig, G.meta.parent, "person")
	var pal: Array = Folk.STYLE[v.style].cloth
	var mi := _sk.mi
	mi.set_instance_shader_parameter("shirt", Color(UNIFORM[body][0]) if UNIFORM.has(body) else top(seed_v, body, pal))
	mi.set_instance_shader_parameter("pants", Color(UNIFORM[body][1]) if UNIFORM.has(body) else legwear(seed_v, woman))
	mi.set_instance_shader_parameter("skin", Folk.STYLE[v.style].skin * lerpf(0.92, 1.0, float(seed_v % 100) / 100.0))
	mi.set_instance_shader_parameter("hair", mane(seed_v, v))
	scale = Vector3.ONE * lerpf(0.94, 1.04, float((seed_v / 19) % 100) / 100.0)
	var at := BoneAttachment3D.new()
	_sk.add_child(at)
	at.bone_name = "handR"
	_tool = MeshInstance3D.new()
	Shade.cast(_tool, true)
	_tool.material_override = G.mat("solid")
	_tool.position = Vector3(0, -0.02, -0.06)
	_tool.rotation = Vector3(deg_to_rad(-80), 0, 0)
	at.add_child(_tool)
	_yaw = float(seed_v % 628) / 100.0
	_load = G.model("p_log1", self)
	_load.visible = false


var _dine := 0.0
var _dish: Node3D = null
var cup := false  # вместо миски кружка: в таверне


## Сесть за еду: миска в левой руке, правой подносит ко рту. В голодной деревне мисок не видно.
func dine(t: float) -> void:
	if brain == null and Larder.hungry(village):
		return
	_dine = t


func _bowl(on: bool) -> void:
	if on == (_dish != null):
		return
	if not on:
		_dish.queue_free()
		_dish = null
		return
	_dish = BoneAttachment3D.new()
	_sk.add_child(_dish)
	(_dish as BoneAttachment3D).bone_name = "handR" if cup else "handL"
	if cup:
		var c := G.model("", _dish)
		c.mesh = Tavern.mug()
		c.position = Vector3(0, -0.04, -0.09)
		c.rotation.x = deg_to_rad(-75.0)
		return
	var m := G.model("stew" if seed_v % 2 else "soup", _dish)
	m.position = Vector3(0, -0.02, -0.10)
	m.rotation.x = deg_to_rad(-75.0)
	m.scale = Vector3.ONE * 1.25


## Ребёнок: ростом меньше, работать не ходит, бегает по деревне.
func make_kid(k: float) -> void:
	kid = true
	role = "child"
	scale *= lerpf(0.50, 0.85, k)
	_sk.become("girl" if woman else "boy")
	_sk.mi.set_instance_shader_parameter("hair", mane(seed_v, village, true))
	if woman:
		_sk.mi.set_instance_shader_parameter("shirt", top(seed_v, "woman0", []))


func flee(from: Vector3) -> void:
	_drop_steps()
	_scare = 3.5
	_goal = global_position + ((global_position - from) * Vector3(1, 0, 1)).normalized() * 14.0


func title() -> String:
	if kid:
		return pname + (Lang.t(", девочка") if woman else Lang.t(", мальчик"))
	return "%s, %s" % [pname, {"farmer": Lang.t("земледелец"), "builder": Lang.t("строитель"), "trader": Lang.t("торговец"), "smith": Lang.t("кузнец"), "hunter": Lang.t("охотник"), "fisher": Lang.t("рыбак"), "weaver": Lang.t("ткач")}.get(role, Lang.t("житель")) if not woman else {"farmer": Lang.t("земледелица"), "builder": Lang.t("строитель"), "trader": Lang.t("торговка"), "smith": Lang.t("кузнец"), "hunter": Lang.t("охотница"), "fisher": Lang.t("рыбачка"), "weaver": Lang.t("ткачиха")}.get(role, Lang.t("жительница"))]


func _want_tool() -> String:
	if brain and _steps.is_empty():
		return brain.tool
	if not _steps.is_empty():
		return Folk.arm(village, {"chop": "axe", "cut": "axe", "dig": "pick", "ore": "pick", "saw": "saw", "build": "hammer", "forge": "hammer"}.get(_steps[0].do, "")) if _on and _steps[0].do != "aim" else "bow" if _steps[0].has("track") else ""
	if state != "work":
		return "torch" if G.sky.is_night() and state == "walk" else ""
	return "rod" if role == "fisher" else Folk.arm(village, {"farmer": "hoe", "builder": "hammer", "smith": "hammer", "hunter": "axe"}.get(role, ""))


var _acc := 0.0
var _dodge := 0.0
var _hand := 1.0
var _look_t := 0.0
var _aimed := Vector3.INF  # к какой цели шёл и как близко к ней подходил
var _best := 0.0
var _vain := 0.0
var _trod := 0.0  # сколько прошёл с прошлой отметки на тропе


func _physics_process(dt: float) -> void:
	var off := global_position.distance_squared_to(G.player.global_position) > Creature.FAR_OFF * Creature.FAR_OFF
	if off:
		_acc += dt
		if Creature.ration(self, _acc):
			return
		dt = _acc
		_acc = 0.0
	if not G.terrain.loaded(global_position):
		if brain:
			# Земля здесь ещё не построена, но путь известен: идёт по высоте рельефа.
			var o := brain.drive(self, dt)
			_yaw = Creature.glide(self, (o[0] as Vector3).normalized(), o[1], _yaw, dt)
			state = "walk" if float(o[1]) > 0.0 else state
			if brain.done:
				_free_will()
		return
	_t -= dt
	if collision_mask == 0 and not brain is Tavern.Guest:
		collision_mask = G.SOLID  # встал из-за стола
	Creature._unstick(self)
	_bite -= dt
	_angry = maxf(0.0, _angry - dt)
	_talk = maxf(0.0, _talk - dt)
	_wave = maxf(0.0, _wave - dt)
	_meet -= dt
	var dir := Vector3.ZERO
	var sp := 0.0
	var p := G.player
	var d := global_position.distance_to(p.global_position)
	if not _way.is_empty():
		if brain == null and not dead:
			_tread(dt, d)
			return
		_way.clear()
	if _talk > 0.0:
		dir = p.global_position - global_position
		_yaw = lerp_angle(_yaw, atan2(-dir.x, -dir.z), dt * 5.0)
		dir = Vector3.ZERO
	elif brain:
		_angry = 0.0
		var o := brain.drive(self, dt)
		dir = o[0]
		sp = o[1]
		if brain is Mate and (brain as Mate).riding():
			rotation.y = _yaw
			if state == "sleep":
				if not _lying:
					_lying = true
					_sk.rotation.x = -PI * 0.5
					_sk.position = Vector3(0, 0.16, 0.86)
					_tool.mesh = null
					for q: String in ["hips", "chest", "head", "armL", "armR", "legL", "legR"]:
						_pose(q, Vector3.ZERO, 1.0)
					_sk.shift("hips", Vector3.ZERO, 1.0)
				return
			if _lying:
				_get_up()
			_animate(dt, (brain as Mate).stride, d)
			return
		if brain is Mate:
			state = "work" if brain.task != "" and sp <= 0.0 else state
		elif state != "sit" or sp > 0.0:
			state = "work" if brain.task != "" and sp <= 0.0 else "walk" if sp > 0.0 else state if state in ["sit", "sleep"] else "idle"
		if brain.done:
			_free_will()
			if is_queued_for_deletion():
				return
	elif _angry > 0.0:
		dir = (p.global_position - global_position) * Vector3(1, 0, 1)
		sp = 5.0 if dir.length() > 1.5 else 0.0
		if role == "farmer" or woman:
			dir = -dir
			sp = 4.4
		elif d < 1.9 and _bite < 0.0:
			_bite = 1.2
			_work = 0.0
			p.hurt(10.0, Lang.t("побили жители"))
	elif _scare > 0.0:
		_scare -= dt
		dir = (_goal - global_position) * Vector3(1, 0, 1)
		sp = 4.6 if dir.length() > 1.0 else 0.0
		state = "walk"
	elif not _steps.is_empty() and _crew_ok():
		dir = _follow(dt)
		if dir == Vector3.INF:
			rotation.y = _yaw
			_animate(dt, 0.0, d)
			return
		sp = (1.25 if _load.visible else 3.3 if not _steps.is_empty() and _steps[0].has("track") and dir.length() > 15.0 else 1.6) if dir != Vector3.ZERO else 0.0
	else:
		_plan()
		dir = (_goal - global_position) * Vector3(1, 0, 1)
		if state == "walk" and dir.length() < 3.0 and _stuck > 0.8:
			_stuck = 0.0
			_arrive()  # к самому месту не подойти: обломки
		if state == "walk" and dir.length() > 0.7:
			sp = 1.45 if not kid else 3.2
		elif state == "walk":
			_arrive()
		if d < 6.0 and _meet < 0.0 and int(village.rep) > -20 and state != "sleep":
			_meet = 60.0
			_wave = 1.6
			G.snd.say(self, "hi", -5.0)
			_yaw = atan2(-(p.global_position.x - global_position.x), -(p.global_position.z - global_position.z))
	if state == "sleep":
		if not _lying:
			_lie_down()
		var tm := Time.get_ticks_msec() * 0.001 + float(seed_v % 50)
		if d < 40.0 and not Creature.unseen(self):
			_pose("chest", Vector3(sin(tm * 1.3) * 0.02, 0, 0), 0.2)
		return
	if _lying:
		_get_up()
	if sp > 0.0 and brain == null:
		dir = _doorway(dir)
		if not _way.is_empty():
			return
	if off:
		var y := global_position.y
		var up := not _gate.is_empty() and _gate_home == home and Doorway.inside(_gate, global_position)
		_yaw = Creature.glide(self, dir.normalized(), sp, _yaw, dt)
		if up:
			global_position.y = y  # под ногами пол, а не земля под домом
		_animate(dt, sp, d)
		return
	if Creature.rests(self, sp):
		rotation.y = _yaw
		_animate(dt, 0.0, d)
		return
	if sp > 0.0:
		dir = _past_pens(dir)
		var q := dir.normalized().rotated(Vector3.UP, _dodge)
		_look_t -= dt
		var c := global_position + Vector3(0, 0.6, 0)
		for a: float in [] if _look_t > 0.0 else ([0.0, 0.6, 1.2, 1.9, -0.6, -1.2, -1.9] if _hand > 0.0 else [0.0, -0.6, -1.2, -1.9, 0.6, 1.2, 1.9]):
			_look_t = 0.12
			var w := dir.normalized().rotated(Vector3.UP, a)
			if G.ray(c, c + w * 1.1, collision_mask, [get_rid()]).is_empty():
				q = w
				_dodge = a
				# Обходит с одной стороны, а не мечется: сторона держится, пока путь прямо закрыт.
				if a != 0.0:
					_hand = signf(a)
				break
		_yaw = lerp_angle(_yaw, atan2(-q.x, -q.z), 1.0 - exp(-dt * 7.0))
	var f := Vector3(-sin(_yaw), 0, -cos(_yaw)) * sp
	velocity = Vector3(lerpf(velocity.x, f.x, dt * 8.0), velocity.y - 13.0 * dt, lerpf(velocity.z, f.z, dt * 8.0))
	var l := G.water.level(global_position)
	if l > -900.0 and global_position.y + 1.2 < l:
		velocity.y = 1.6
	rotation.y = _yaw
	var was := global_position
	move_and_slide()
	if is_on_wall() and sp > 0.0 and is_on_floor():
		velocity.y = 3.9
	_trod += Vector2(was.x - global_position.x, was.z - global_position.z).length()
	if _trod > 1.4:
		_trod = 0.0
		if is_on_floor():
			G.trails.step(global_position)
	# Топчется в тупике: шагает, а к цели не ближе.
	if sp <= 0.0 or _goal != _aimed or dir.length() < _best - 0.4:
		_aimed = _goal
		_best = dir.length()
		_vain = 0.0
	else:
		_vain += dt
	if sp > 0.0 and _vain > 6.0 and d <= 25.0:
		_vain = 0.0
		_hand = -_hand
		_goal = global_position + dir.normalized().rotated(Vector3.UP, _hand * G.rng.randf_range(1.2, 2.2)) * G.rng.randf_range(5.0, 9.0)
	elif sp > 0.0 and was.distance_to(global_position) < sp * dt * 0.3:
		_stuck += dt
		if _stuck > 2.5:
			_stuck = 0.0
			# Застрял: выбирает другое место, а если далеко от чужих глаз - просто оказывается у цели.
			if _goal == home and global_position.distance_to(home) < 7.5:
				state = "sleep"  # дошёл до двери и вошёл
			elif d > 25.0:
				global_position = _goal + Vector3(0, 0.5, 0)
			else:
				_goal = global_position + Vector3(G.rng.randf_range(-4, 4), 0, G.rng.randf_range(-4, 4))
	else:
		_stuck = maxf(0.0, _stuck - dt)
	_animate(dt, 0.0 if sp <= 0.0 and state == "sit" else was.distance_to(global_position) / dt, d)


var _gate: Dictionary = {}  # дорога из своей комнаты на улицу, см. Doorway
var _gate_t := 0.0
var _way := PackedVector3Array()  # отрезок через дверь и по лестнице: идёт по точкам
var _held := false  # дверь открыл сам - сам и закроет
var _pause := 0.0


## Из своей комнаты на улицу и обратно - через дверь, а с верхнего этажа ещё и по лестнице. Возвращает, куда идти сейчас.
func _doorway(dir: Vector3) -> Vector3:
	var me := G.flat(global_position - home).length()
	var aim := global_position + dir
	var own := G.flat(_goal - aim).length() < 0.5  # идёт к месту, а не гонится и не убегает
	if me > 9.0 and (not own or G.flat(_goal - home).length() > 4.0):
		return dir
	if _gate_t < Ages.now() or _gate_home != home:
		_gate_t = Ages.now() + 0.01
		_gate_home = home
		_gate = Doorway.of(village, home)
	if _gate.is_empty():
		return dir
	aim.y = _goal.y if own else global_position.y
	var here := Doorway.inside(_gate, global_position)
	var there := Doorway.inside(_gate, aim)
	if here and there:
		return dir
	if there:
		var foot: Vector3 = _gate.way[-1]
		if G.flat(foot - global_position).length() > 0.8:
			return (foot - global_position) * Vector3(1, 0, 1)
		_way = Doorway.back(_gate)
	else:
		_way = Doorway.out(_gate, global_position)
	_pause = 0.0
	return dir


var _gate_home := Vector3.INF


## Шаг по дорожке через дверь: дверь открывает и закрывает за собой, игрока не толкает, а ждёт.
func _tread(dt: float, d: float) -> void:
	state = "walk"
	var to := _way[0] - global_position
	var flat := G.flat(to)
	var near := (G.player.global_position - global_position)
	_pause += dt
	if _talk > 0.0 or d < 0.9 and near.dot(to) > 0.0 and _pause < 5.0:
		_yaw = lerp_angle(_yaw, atan2(-near.x, -near.z), 1.0 - exp(-dt * 5.0))
		rotation.y = _yaw
		_animate(dt, 0.0, d)
		return
	var door: Vector3 = (_gate.f as Transform3D).origin if not _gate.is_empty() else Vector3.INF
	var by := door.distance_to(global_position)
	if by < 1.5 and not _held and _through(door):
		_held = Doorway.swing(_gate.door, true)
	elif by > 1.3 and _held and not _through(door):
		_shut()
	var sp := (0.8 if flat.length() < absf(to.y) * 0.3 else 3.0 if _angry > 0.0 or _scare > 0.0 else 1.35) * dt
	if flat.length() > 0.12:
		_yaw = lerp_angle(_yaw, atan2(-to.x, -to.z), 1.0 - exp(-dt * 9.0))
	rotation.y = _yaw
	velocity = Vector3.ZERO
	if to.length() > sp:
		global_position += to.normalized() * sp
	else:
		global_position = _way[0]
		_way.remove_at(0)
		if _way.is_empty() and _goal == home:
			_t = 0.0  # пришёл домой: дальше по распорядку
		if _way.is_empty() and _held:
			get_tree().create_timer(0.6).timeout.connect(_shut)
	_animate(dt, sp / dt, d)


## Впереди ли ещё порог.
func _through(door: Vector3) -> bool:
	var a := global_position
	for q in _way:
		if Geometry3D.get_closest_point_to_segment(door, a, q).distance_to(door) < 0.4:
			return true
		a = q
	return false


func _shut() -> void:
	if _held and not _gate.is_empty():
		Doorway.swing(_gate.door, false)
	_held = false


## Загон обходят стороной, а не тычутся в жерди. Кому надо внутрь или наружу, перелезает.
func _past_pens(dir: Vector3) -> Vector3:
	var done_: Array = village.get("done", [])
	var climb := false
	for i in mini(done_.size(), (village.get("plots", []) as Array).size()):
		if done_[i] != "pen":
			continue
		var me := (global_position - G.vec(village.plots[i])) * Vector3(1, 0, 1)
		var go := me + dir * Vector3(1, 0, 1)
		if me.length() > 30.0:
			continue
		if me.length() < 2.9 or go.length() < 2.9 or collision_mask != G.SOLID and me.length() < 4.3:
			climb = climb or me.length() < 4.4 and (go.distance_to(me) > 0.5 or collision_mask != G.SOLID)
			continue
		var way := go - me
		var mid := me + way * clampf(-me.dot(way) / maxf(way.length_squared(), 0.01), 0.0, 1.0)
		if mid.length() < 4.0 and me.dot(way) < 0.0:
			var side := way.cross(Vector3.UP).normalized()
			if side.dot(mid) < 0.0 or absf(side.dot(mid)) < 0.05 and seed_v % 2:
				side = -side
			dir = side * 4.7 - me
	if climb and collision_mask == G.SOLID and is_on_floor():
		velocity.y = 3.4
	collision_mask = G.SOLID & ~G.LAYER_BUILD if climb else G.SOLID
	return dir


## Пока идёт работа днём и в сухую погоду, поручение выполняется до конца.
func _crew_ok() -> bool:
	var h := G.sky.hour()
	if h > 5.8 and h < 20.0 and G.sky.rain < 0.45 and village.get("crew") != null:
		return true
	_drop_steps()
	return false


## Дело сделано: свой возвращается к распорядку, пришлый исчезает.
func _free_will() -> void:
	var b := brain
	brain = null
	state = "idle"
	_t = 0.0
	if b.ghost:
		G.folk.people.erase(self)
		queue_free()


func _drop_steps() -> void:
	for s: Dictionary in _steps:
		if s.has("undo"):
			(s.undo as Callable).call()
	_steps.clear()
	_on = false
	_load.visible = false
	state = "idle"
	_t = 0.0


## Один шаг: дойти, поработать, закончить. Возвращает, куда идти.
func _follow(dt: float) -> Vector3:
	var s: Dictionary = _steps[0]
	if s.has("track") and not is_instance_valid(s.track):
		_drop_steps()  # зверь ушёл совсем
		return Vector3.ZERO
	if s.has("track"):
		s.go = (s.track as Node3D).global_position  # зверь на месте не стоит
		s.face = s.go
		if s.do == "aim" and (s.track as Creature).dead:
			_steps.pop_front()  # уже лежит, второй стрелы не нужно
			_on = false
			return Vector3.ZERO
	if s.has("ride"):
		_carry("")
		state = "idle"
		_left = 1.0
		if (s.ride as Callable).call(self, dt):
			_steps.pop_front()
			_on = false
			_left = 0.0
		return Vector3.INF
	if not _on:
		_carry(s.get("carry", ""))
		state = "walk"
		var to: Vector3 = (s.go - global_position) * Vector3(1, 0, 1) if s.go != Vector3.INF else Vector3.ZERO
		if s.go != Vector3.INF:
			_goal = s.go
			if to.length() > float(s.r):
				_left += dt
				if _left < float(s.get("wait", 45.0)):
					return to
				# Не пробиться: вырастает у цели, если на него не смотрят.
				if not s.has("wait") and global_position.distance_to(G.player.global_position) > 22.0:
					global_position = s.go + Vector3(0, 0.4, 0)
		_on = true
		_left = float(s.t)
		_work = 0.0
		_beat_t = 0.0
		return Vector3.ZERO
	state = "work"
	if s.has("face"):
		var f: Vector3 = s.face - global_position
		_yaw = lerp_angle(_yaw, atan2(-f.x, -f.z), 1.0 - exp(-dt * 8.0))
	_left -= dt
	var end := _left <= 0.0
	if s.has("each"):
		_beat_t += dt
		if _beat_t > 1.15:
			_beat_t = 0.0
			end = end or (s.each as Callable).call()
	if end:
		_steps.pop_front()
		_on = false
		_left = 0.0
		if (s.fn as Callable).is_valid():
			(s.fn as Callable).call()
		if _steps.is_empty():
			_carry("")
			state = "idle"
			_t = 0.0
	return Vector3.ZERO


## Ноша на плече или в руках.
func _carry(kind: String) -> void:
	_load.visible = kind != ""
	if kind == "":
		return
	if kind in Beach.CARRY:
		Beach.bear(self, kind)
		return
	if kind == "carcass":
		_load.mesh = G.mesh("meat")
		_load.transform = Transform3D(Basis.from_scale(Vector3.ONE * 2.2), Vector3(0.05, 1.42, 0.12))
		return
	# Несёт ровно то, что взял: длинное на плече, остальное перед собой.
	var s := SitePile.size_of(kind)
	var as_ := SitePile.look(kind)
	_load.mesh = as_[0]
	if s.x > 1.2:
		var k := Vector3(minf(1.0, 2.9 / s.x), 0.85, 0.85)
		_load.transform = Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis.from_scale(k) * (as_[1] as Transform3D).basis, Vector3(0.27, 1.50, 0.0))
	else:
		var k := minf(1.0, 0.62 / maxf(s.x, s.z))
		_load.transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.0, -0.26 - s.z * k * 0.5)) * Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3.ZERO) * (as_[1] as Transform3D)


## Поручение артели: бросить своё и взяться.
func assign(steps: Array) -> void:
	_drop_steps()
	_get_up()
	_steps = steps
	_left = 0.0


## Помахать рукой.
func wave() -> void:
	_wave = 1.6


func _plan() -> void:
	if _t > 0.0:
		return
	_t = G.rng.randf_range(6.0, 14.0)
	var h := G.sky.hour() + float(seed_v % 10) * 0.08
	if h > 22.0 or h < 5.8:
		if state == "sleep":
			return
		if global_position.distance_to(home) < 2.5 or global_position.distance_to(G.player.global_position) > 30.0:
			state = "sleep"
		else:
			_go(home)
		return
	if state == "sleep":
		state = "idle"
		_get_up()
	if G.sky.rain > 0.45:
		if global_position.distance_to(home) > 2.0:
			_go(home)
		else:
			state = "idle"
		return
	if _steps.is_empty():
		_steps = Kitchen.village(self)
		if not _steps.is_empty():
			if _lying:
				_get_up()
			_on = false
			_left = 0.0
			return
	# Дома: завтрак, обед и вечер после костра. Кто-то у печи, кто-то за столом, остальные на половике.
	if (h < 7.4 or h > 20.2 or h > 12.0 and h < 13.0 and seed_v % 3 != 0) and str(village.style) != "tent":
		var spot := _at_home()
		if spot.is_empty():
			pass
		elif global_position.distance_to(spot.p) > 0.9 and global_position.distance_to(home) > 1.9:
			_go(spot.p)
			return
		else:
			if global_position.distance_to(spot.p) > 0.25:
				global_position = spot.p
				reset_physics_interpolation()
			_yaw = spot.yaw
			state = spot.do
			if spot.do == "sit":
				dine(14.0)
			_t = G.rng.randf_range(9.0, 20.0)
			return
	if h > 18.6:
		var a := float(seed_v % 628) / 100.0
		var c: Vector3 = village.fire + Vector3(cos(a), 0, sin(a)) * 2.2
		if global_position.distance_to(c) > 1.6:
			_go(c)
		else:
			if state != "sit" and h < 20.0:
				dine(20.0)  # ужинают у общего огня
			state = "sit"
			_yaw = atan2(-(village.fire.x - global_position.x), -(village.fire.z - global_position.z))
		return
	var crew: Crew = village.get("crew")
	if crew and role in ["builder", "hunter", "smith", "farmer"] and (role != "farmer" or not (village.queue as Array).is_empty() and G.rng.randf() < 0.5):
		_steps = crew.next(self)
		if not _steps.is_empty():
			_on = false
			_left = 0.0
			return
		_t = minf(_t, 4.0)
	_steps = G.folk.beach.next(village, self)
	if not _steps.is_empty():
		_on = false
		_left = 0.0
		return
	if kid or G.rng.randf() < 0.22:
		var a := G.rng.randf() * TAU
		_go(village.fire + Vector3(cos(a), 0, sin(a)) * G.rng.randf_range(3.0, 10.0))
		return
	var site: Vector3 = village.get("site", Vector3.INF)
	var j := site if role == "builder" and site != Vector3.INF else job
	var r := 1.8 if role != "farmer" else 3.0
	_go(j + Vector3(G.rng.randf_range(-r, r), 0, G.rng.randf_range(-r, r)))


## Своё место в доме: {p, yaw, do}. Пусто - дома нет или он пустой.
func _at_home() -> Dictionary:
	var me := 0
	for q in G.folk.people:
		if q == self:
			break
		if q.village == village and q.home == home:
			me += 1
	var floor_y := home.y - 0.34
	if me == 1:
		for f in G.fires.list:
			if f.kind == "stove" and f.global_position.distance_to(home) < 4.5 and absf(f.global_position.y - home.y) < 1.7:
				var out := -f.global_basis.z
				return {"p": Vector3(f.global_position.x, f.global_position.y + 0.02, f.global_position.z) + out * 1.05, "yaw": atan2(out.x, out.z), "do": "work"}
	for id in G.build.structure.near(home, 4.0):
		var q: Build.Piece = G.build.parts.get(id)
		if q == null or absf(q.xf.origin.y - home.y) > 1.7:
			continue
		if me == 0 and q.item == "chair":
			var f := q.xf.basis.z
			return {"p": q.xf.origin - Vector3(0, q.size.y * 0.5 - 0.10, 0), "yaw": atan2(f.x, f.z), "do": "sit"}
		if me > 1 and q.item == "rug":
			var a := me * 2.1
			return {"p": q.xf.origin + Vector3(cos(a), 0.02, sin(a)) * 0.45, "yaw": a, "do": "sit"}
	return {} if me == 0 and home.y < floor_y else {}


var _lying := false
var lodging: Variant = null  # своё место для сна, если оно не дома: шалаш, гамак


## Где спать: своя кровать, пол рядом с ней, а если дома больше нет - у общего огня.
func _bunk() -> Transform3D:
	if lodging != null:
		return lodging
	var lost: Dictionary = village.get("lost", {})
	for k: String in lost:
		var r: Dictionary = lost[k]
		if r.has("beds") and G.flat(home - G.vec(r.at)).length() < 1.2:
			var i := 0
			for q in G.folk.people:
				if q == self:
					break
				if is_instance_valid(q) and q.village == village and q.home == home:
					i += 1
			var beds: Array = r.beds
			var b := G.arr_xf(beds[i % beds.size()])
			return b if i < beds.size() else b.translated(b.basis.x * 0.9 * (i / beds.size()))
	var beds: Array[Build.Piece] = []
	var walls := 0
	for id in G.build.structure.near(home, 4.5):
		var q: Build.Piece = G.build.parts.get(id)
		if q == null:
			continue
		if q.fix == "bed":
			if absf(q.xf.origin.y - home.y) < 1.7:
				beds.append(q)  # своего этажа: у соседей снизу и сверху кровать на том же месте
		elif q.xf.origin.y > home.y + 0.6:
			walls += 1
	var me := 0
	for q in G.folk.people:
		if q == self:
			break
		if q.village == village and q.home == home:
			me += 1
	if walls < 12 and str(village.style) != "tent":
		var a := float(seed_v % 628) / 100.0
		var p: Vector3 = village.fire + Vector3(cos(a), 0, sin(a)) * 2.7
		p.y = G.world.top(p.x, p.z)
		return Transform3D(Basis(Vector3.UP, a + PI * 0.5), p)
	if not beds.is_empty():
		var b := beds[0].xf
		if me == 0:
			return Transform3D(Basis(Vector3.UP, b.basis.get_euler().y), b.origin + Vector3(0, beds[0].size.y * 0.5, 0))
		return Transform3D(Basis(Vector3.UP, b.basis.get_euler().y), Vector3(b.origin.x, b.origin.y - beds[0].size.y * 0.5, b.origin.z) + b.basis.x.normalized() * 1.0 * me)
	return Transform3D(Basis(Vector3.UP, float(seed_v % 6)), home + Vector3(0.7 * me, -0.3, 0))


func _lie_down() -> void:
	_lying = true
	collision_layer = 0
	velocity = Vector3.ZERO
	var t := _bunk()
	global_position = t.origin
	rotation.y = t.basis.get_euler().y
	_yaw = rotation.y
	_sk.rotation.x = -PI * 0.5
	_sk.position = Vector3(0, 0.16, 0.86)
	_tool.mesh = null
	for q: String in ["hips", "chest", "head", "armL", "armR", "legL", "legR"]:
		_pose(q, Vector3.ZERO, 1.0)
	_sk.shift("hips", Vector3.ZERO, 1.0)
	reset_physics_interpolation()


func _get_up() -> void:
	if not _lying:
		return
	_lying = false
	lodging = null
	collision_layer = G.LAYER_BODY
	_sk.rotation.x = 0.0
	_sk.position = Vector3.ZERO
	global_position.y += 0.3
	reset_physics_interpolation()


func _go(p: Vector3) -> void:
	_goal = p
	state = "walk"
	_t = 26.0


func _arrive() -> void:
	var h := G.sky.hour()
	var at_job := _goal.distance_to(job) < 5.0 or role == "builder"
	# С топором и молотком просто так не машут: рубят дерево и бьют по стройке шаги артели.
	state = "work" if at_job and h > 5.8 and h < 18.6 and not role in ["trader", "hunter", "builder"] else "idle"
	_t = G.rng.randf_range(7.0, 16.0)


func hurt(dmg: float, _from: Vector3, who: Node3D) -> void:
	hp -= dmg
	G.snd.say(self, "hurt", 2.0)
	Fx.burst(global_position + Vector3(0, 1.2, 0), Color("a8332a"), 6, 1.6, 0.03)
	if brain:
		brain.hurt(self, who)
	if who == G.player and not guest:
		Feud.add(self, 1)
	if who == G.player and brain == null:
		village.rep = int(village.rep) - 15
		G.folk.gossip.bad(village, "hit", 15, true)
		_angry = 14.0
		for q in G.folk.people:
			if q.village == village and q.global_position.distance_to(global_position) < 18.0:
				q._angry = 12.0
		G.say(Lang.t("Жители это запомнят"), "bad")
	if hp <= 0.0:
		dead = true
		if not guest:
			village.pop = maxi(1, int(village.pop) - 1)
		if who == G.player and not brain is Harbor.Hand:  # на судне свои счёты: там узнают, только если останутся свидетели
			village.rep = int(village.rep) - 30
			G.folk.gossip.bad(village, "kill", 40, true)
		Fx.dust(global_position + Vector3(0, 0.8, 0), 1.6)
		G.folk.people.erase(self)
		queue_free()


func listen() -> void:
	if state == "sleep":
		_get_up()
		state = "idle"
		_t = 12.0
	_talk = 1.2


# --- движение тела


func _pose(b: String, r: Vector3, k: float) -> void:
	_sk.pose(b, r, k)


func _animate(dt: float, sp: float, dist: float) -> void:
	_sk.near(dist < 11.0)
	if dist > 60.0 or Creature.unseen(self):
		return
	var w := _want_tool()
	if w == "":
		_tool.mesh = null
	elif G.mesh(Items.get_def(w).get("m", w)) != _tool.mesh:
		_tool.mesh = G.mesh(Items.get_def(w).get("m", w))
	_work += dt
	var a := clampf(sp / 0.9, 0.0, 1.0)
	var run := clampf((sp - 2.2) / 2.2, 0.0, 1.0)
	var k := 1.0 - exp(-dt * 14.0)
	var tm := Time.get_ticks_msec() * 0.001 + float(seed_v % 50)
	var leg := 0.65
	var swing := lerpf(0.55, 0.95, run) * lerpf(0.6, 1.0, a)
	_walk = fmod(_walk + Limbs.turn(sp * dt, leg, swing), TAU)
	var s := sin(_walk)
	if sp > 0.3 and dist < 14.0 and (s > 0.0) != _odd:
		_odd = s > 0.0
		G.snd.step(global_position, lerpf(-21.0, -16.0, run))
	var look := sin(tm * 0.37) * 0.4
	if dist < 7.0:
		var to := G.player.global_position - global_position
		look = clampf(angle_difference(_yaw, atan2(-to.x, -to.z)), -1.1, 1.1)
	_dine = maxf(0.0, _dine - dt) if state == "sit" else 0.0
	_bowl(_dine > 0.0 and dist < 30.0)
	if state == "sit" and sp < 0.2:
		# Сидит у огня: ноги вперёд, руки на коленях.
		_sk.shift("hips", Vector3(0, -0.53, 0), k)
		_pose("hips", Vector3.ZERO, k)
		_pose("chest", Vector3(sin(tm * 1.1) * 0.015, 0, sin(tm * 0.5) * 0.02), k)
		for q: String in ["L", "R"]:
			var o := 1.0 if q == "R" else -1.0
			_pose("leg" + q, Vector3(1.50, -0.18 * o, 0), k)
			if brain and brain.task == "row":
				# Все гребут в один такт: наклон вперёд, потянули на себя.
				var f := cos(Rowing.phase())
				_pose("arm" + q, Vector3(1.25 - 0.35 * f, 0, 0.12 * o), 1.0)
				_pose("chest", Vector3(0.22 * f, 0, 0), 1.0)
				continue
			if _dine > 0.0:
				var up := smoothstep(0.35, 0.95, sin(tm * 1.9))
				_pose("arm" + q, Vector3(1.20 + (0.85 * up if q == "R" else 0.0), 0, -0.22 * o - (0.12 * up if q == "R" else 0.0)), k)
				continue
			_pose("arm" + q, Vector3(0.85, 0, 0.05 * o), k)
		_pose("head", Vector3(-0.10 + sin(tm * 0.6) * 0.06, look * 0.8, 0), 1.0 - exp(-dt * 4.0))
		return
	# Ноги и руки - цельные бруски: качаются от бедра и плеча крест-накрест, тело подпрыгивает в такт.
	_sk.shift("hips", Vector3(0, -leg * (1.0 - cos(s * swing)) * a, 0), k)
	_pose("hips", Vector3(-run * 0.08, -s * 0.06 * a, 0), k)
	for q: String in ["L", "R"]:
		_pose("leg" + q, Vector3(s * swing * a * (-1.0 if q == "R" else 1.0), 0, 0), k)
	if state == "work" and sp < 0.2:
		_labour(dt, k, dist)
		return
	_pose("chest", Vector3(0, s * 0.09 * a, 0), k)
	var calm := sin(tm * 1.7)
	for q: String in ["L", "R"]:
		var o := 1.0 if q == "R" else -1.0
		if q == "R" and _wave > 0.0:
			_pose("armR", Vector3(0.15, 0, 2.60 + sin(tm * 10.0) * 0.28), k)
			continue
		if _load.visible:
			# Бревно держит на плече, камень - перед собой.
			var long := _load.transform.origin.y > 1.2
			_pose("arm" + q, Vector3(2.35 if long and q == "R" else 0.5 if long else 1.15, 0, 0.10 * o), k)
			continue
		_pose("arm" + q, Vector3(s * o * swing * 0.95 * a + calm * 0.03, 0, (0.05 + calm * 0.025 + 0.06 * run) * o), k)
	_pose("head", Vector3(sin(tm * 0.7) * 0.05 + run * 0.06, look - s * 0.06 * a, sin(tm * 0.43) * 0.03), 1.0 - exp(-dt * 5.0))


## Работа: замах медленный, удар быстрый, отдача короткая. У каждого ремесла свой ход.
func _labour(_dt: float, k: float, dist: float) -> void:
	var tm := Time.get_ticks_msec() * 0.001
	var what: String = brain.task if brain and _steps.is_empty() else str(_steps[0].do) if not _steps.is_empty() else ""
	if what == "aim":
		# Лук или ружьё наготове: левая рука вперёд, правая у щеки.
		_pose("chest", Vector3(0, -0.45, 0), k)
		_pose("armL", Vector3(1.50, 0.10, 0.30), k)
		_pose("armR", Vector3(1.45, 0.0, -0.55), k)
		_pose("head", Vector3(0, 0.35, 0), k)
		return
	if what == "helm":
		var turn := sin(tm * 0.6) * 0.18
		_pose("chest", Vector3(-0.08, 0, 0), k)
		_pose("armR", Vector3(1.20 + turn, 0, -0.18), k)
		_pose("armL", Vector3(1.20 - turn, 0, 0.18), k)
		_pose("head", Vector3(0.02, sin(tm * 0.3) * 0.4, 0), k)
		return
	if what == "haul":
		# Тянут канат: руки вперёд, тело откидывается назад рывком.
		var f := maxf(0.0, sin(Time.get_ticks_msec() * 0.003))
		_pose("chest", Vector3(-0.10 - 0.28 * f, 0, 0), k)
		_pose("armL", Vector3(1.35 - 0.3 * f, 0, 0.10), k)
		_pose("armR", Vector3(1.50 - 0.3 * f, 0, -0.10), k)
		return
	if what == "bail":
		var mv := sin(tm * 2.6)
		_pose("chest", Vector3(-0.30 - mv * 0.25, 0, 0), k)
		_pose("armR", Vector3(0.95 - mv * 0.55, 0, 0.0), k)
		_pose("armL", Vector3(0.95 - mv * 0.55, 0, 0.1), k)
		_pose("head", Vector3(-0.1, 0, 0), k)
		return
	if what == "cook":
		_pose("chest", Vector3(-0.18, 0, 0), k)
		_pose("armR", Vector3(1.05, sin(tm * 3.0) * 0.25, sin(tm * 3.0 + 1.5) * 0.15), k)
		_pose("armL", Vector3(0.75, 0, 0.2), k)
		_pose("head", Vector3(-0.25, 0, 0), k)
		return
	if what in ["stab", "hew"]:
		var u := clampf(_work / 0.75, 0.0, 1.0)
		var go := smoothstep(0.0, 0.25, u) * (1.0 - smoothstep(0.35, 1.0, u))
		_pose("chest", Vector3(-0.10 - go * 0.25, 0.25 - go * 0.55, 0), k)
		_pose("armR", Vector3(1.05 + go * 0.45, 0, 0.02) if what == "stab" else Vector3(2.5 - go * 1.7, 0, 0.05), k)
		_pose("armL", Vector3(0.95, 0, 0.35), k)
		_pose("head", Vector3(-0.05, 0, 0), k)
		return
	if what in ["lift", "drop"]:
		# Нагибается к земле и поднимает.
		_pose("chest", Vector3(-0.85, 0, 0), k)
		_pose("armR", Vector3(1.25, 0, 0.05), k)
		_pose("armL", Vector3(1.25, 0, -0.05), k)
		_pose("head", Vector3(0.25, 0, 0), k)
		return
	if what == "saw":
		var mv := sin(tm * 7.0)
		_pose("chest", Vector3(-0.35, mv * 0.10, 0), k)
		_pose("armR", Vector3(0.95 + mv * 0.40, 0, 0.0), k)
		_pose("armL", Vector3(0.85, 0, 0.25), k)
		_pose("head", Vector3(-0.15, 0, 0), k)
		if dist < 26.0 and mv > 0.97 and G.rng.randf() < 0.3:
			G.snd.at("saw", global_position, -10.0)
		return
	if role in ["fisher", "weaver", "trader"]:
		var sway := sin(tm * 1.9) * (0.05 if role == "fisher" else 0.25)
		_pose("chest", Vector3(-0.05, 0, 0), k)
		_pose("armR", Vector3(1.15 + sway, 0, -0.06), k)
		_pose("armL", Vector3(1.15 - (0.0 if role == "fisher" else sway), 0, 0.06), k)
		_pose("head", Vector3(-0.22, sin(tm * 0.6) * 0.15, 0), k)
		return
	var period := 1.5 if role == "farmer" and brain == null else 1.15
	var was := _work - _dt
	var u := fmod(_work, period) / period
	var up := smoothstep(0.0, 0.52, u) * (1.0 - smoothstep(0.56, 0.68, u))
	var hit := smoothstep(0.60, 0.68, u) * (1.0 - smoothstep(0.72, 1.0, u))
	_pose("chest", Vector3(-0.10 + up * 0.20 - hit * 0.18, up * -0.20 + hit * 0.14, 0), k)
	_pose("armR", Vector3(1.0 + up * 1.55 - hit * 0.25, 0, 0.04), k)
	_pose("armL", Vector3(1.0 + (up * 1.45 - hit * 0.2 if role == "farmer" else 0.0), 0, 0.16), k)
	_pose("head", Vector3(-0.24 + up * 0.22, 0, 0), k)
	if fmod(was, period) / period < 0.64 and u >= 0.64 and dist < 26.0:
		G.snd.at({"chop": "chop", "cut": "chop", "dig": "pick", "build": "nail"}.get(what, {"farmer": "dig", "builder": "nail", "smith": "anvil", "hunter": "chop"}.get(role, "step_grass")), global_position, -9.0)
