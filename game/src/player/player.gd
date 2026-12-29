class_name Player
extends CharacterBody3D
## Игрок: движение, силы, холод и жара, дыхание, корабль под ногами.

const WALK := 3.7
const RUN := 6.1
const CROUCH := 1.7
const SWIM := 2.6
const JUMP := 5.2
const G9 := 13.5

var active := false
var asleep := false
var dead := false
var bag := Bag.new()
var hands: Hands
var body: Body
var acts: Acts
var camera: Camera3D
var yaw := 0.0
var pitch := 0.0
var stick := Vector2.ZERO
var want_jump := false
var want_crouch := false
var want_run := false

var health := 100.0
var food := 85.0
var thirst := 85.0
var energy := 100.0
var warmth := 100.0  # 0 замёрз, 100 тепло
var air := 100.0
var ill := 0.0
var fed_warm := 0.0  # тепло от горячей еды, секунды
var drunk := 0.0  # хмель: 0 трезв, 1 еле стоит
var fresh := 100.0  # бодрость: тает за день, возвращает её только сон
var rested := 0.0  # сколько ещё секунд ты «выспался»
var doze := 0.0  # веки: 0 открыты, 1 слиплись
var _nod := 0.0
var _sleepy := 0

var underwater := false
var eye_water := -1000.0  # высота воды у глаз, -1000 - сухо
var in_water := false
var deep := 0.0
var closed_in := 0.0  # 1 - вокруг только порода, неба не видно
var vehicle: Vehicle = null  # чем управляем
var deck: Vehicle = null:  # на чём стоим; отсчёт хода палубы - с этой минуты, иначе прежнее место судна унесло бы игрока
	set(v):
		if v != null and v != deck and v.is_inside_tree():
			_was_deck = v.global_transform
		deck = v
var mount: Creature = null
var climbing := false
var _let_go := 0.0
var _held: Dictionary = {}  # за что держались в прошлом кадре, см. Climb
var turn_rate := Vector2.ZERO
var lean := 0.0  # наклон корпуса: 1 - откинулся с верёвкой, -1 - навалился на шест
var rest := ""  # sit - сидит, lie - лежит
var _tip := 0.0
var home := Vector3.INF

var _shape: CollisionShape3D
var _cap: CapsuleShape3D
var _crouch := 0.0
var _crawl := 0.0  # ползком: в шалаш и под низкое
var _crawl_t := 0.0
var _low := false
var _crept := false  # выползает из шалаша: снаружи встанет сам
var _shake := 0.0
var _vy_was := 0.0
var _sank := 0.0  # м/с, с которой он и правда опускался в прошлом шаге
var _step := 0.0
var _slow := 0.0
var _roof_t := 0.0
var _roof_load := 0.0
const SIT := 1.10  # глаза сидящего над тем, на чём он сидит
var _eye := 1.62
var _sit_eye := SIT
var _seat := Transform3D.IDENTITY
var _was_deck := Transform3D.IDENTITY
var _hurt_say := 0.0
var _drip := 0.0
var _zoom := 72.0
var _bob := 0.0


func _ready() -> void:
	collision_layer = G.LAYER_BODY
	collision_mask = G.SOLID | G.LAYER_WARD
	_cap = CapsuleShape3D.new()
	_cap.radius = 0.30
	_cap.height = 1.76
	_shape = CollisionShape3D.new()
	_shape.shape = _cap
	_shape.position.y = 0.88
	add_child(_shape)
	floor_max_angle = deg_to_rad(52)
	floor_snap_length = 0.35
	platform_floor_layers = 0
	safe_margin = 0.02
	camera = Camera3D.new()
	camera.top_level = true
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.near = 0.04
	camera.cull_mask = 0xFFFFF & ~(Shade.LAYER | Shade.LIVE)
	camera.far = 2400.0
	camera.fov = 72.0
	add_child(camera)
	camera.current = true
	hands = Hands.new()
	camera.add_child(hands)
	body = Body.new()
	add_child(body)
	acts = Acts.new()
	add_child(acts)
	bag.changed.connect(func() -> void:
		hands.refresh()
		acts.dirty = true)


func eye() -> Vector3:
	return camera.global_position


func look() -> Vector3:
	return -camera.global_basis.z


func ground_speed() -> float:
	return Vector2(velocity.x, velocity.z).length() if is_on_floor() and vehicle == null else 0.0


func aim_by(d: Vector2) -> void:
	var s: float = G.opt.get("sens", 1.0) * 0.0042 * (_zoom / 72.0)
	yaw -= d.x * s
	pitch = clampf(pitch - d.y * s * (-1.0 if G.opt.get("invert", false) else 1.0), -1.52, 1.52)
	turn_rate = turn_rate.lerp(d, 0.5)


## Сесть или лечь: p - место на поверхности. Годится всё, что держит: земля, бревно, стул, кровать, палуба.
## to - куда лежать ногами (угол), если место само это задаёт.
func settle(how: String, p: Vector3, to := INF) -> void:
	rest = how
	velocity = Vector3.ZERO
	global_position = p
	# Глаза сидящего вровень с другими сидящими, а в шалаше - ниже перекладины.
	var top := G.ray(p + Vector3(0, 0.25, 0), p + Vector3(0, 1.35, 0), G.SOLID, [get_rid()])
	_sit_eye = SIT if top.is_empty() else clampf((top.position as Vector3).y - p.y - 0.14, 0.55, SIT)
	if to != INF:
		yaw = to
	body.face(yaw)
	reset_physics_interpolation()
	G.snd.ui("take", -10.0, 0.0, 0.7)
	if how == "lie":
		pitch = maxf(pitch, 0.25)  # лёжа смотрят вверх


func stand_up() -> void:
	if rest == "":
		return
	rest = ""
	global_position.y += 0.12
	if Camp.low_near(global_position):
		# Из шалаша выползают.
		_crept = true
		_crouch = 1.0
		_crawl = 1.0
		_low = true
		_cap.radius = 0.18
		_cap.height = 0.58
		_shape.position.y = 0.29
	reset_physics_interpolation()


func _supported() -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.3, 0), global_position - Vector3(0, 0.35, 0), G.SOLID | G.LAYER_LOOSE, [get_rid()])
	q.hit_from_inside = true  # спинка стула и край кровати
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Отдых: силы возвращаются быстрее, а у огня и под крышей ещё и подлечивает. Шагнул или прыгнул - встал.
func _resting(dt: float) -> void:
	velocity = Vector3.ZERO
	if stick.length() > 0.35 or want_jump:
		want_jump = false
		stand_up()
		return
	if deck == null and not _supported():
		stand_up()  # опору выбили
		return
	refill(dt * (4.0 if rest == "sit" else 7.0))
	if food > 25.0 and thirst > 25.0 and fresh >= 25.0:
		health = minf(100.0, health + dt * (0.25 if rest == "sit" else 0.45))


# --- бодрость


const AWAKE := 20.0  # игровых часов спокойной ходьбы от полной бодрости до нуля; в беготне и работе - меньше
const PEP := 60.0  # ниже этого усталость уже отъедает полоску сил


## Выше этого силы не наберёшь, пока не поспишь.
func top_energy() -> float:
	return lerpf(35.0, 100.0, clampf(fresh / PEP, 0.0, 1.0))


## Силы прибавляются: выспавшемуся быстрее, сонному медленнее.
func refill(v: float) -> void:
	energy = minf(top_energy(), energy + v * (1.5 if rested > 0.0 else 1.0 if fresh >= 50.0 else 0.65 if fresh >= 25.0 else 0.4))


## Во сколько раз дольше взмах у того, кто валится с ног.
func slack() -> float:
	return 1.0 if fresh >= 25.0 else 1.35


func _tire_out(dt: float) -> void:
	var work := 1.0 + (0.3 if ground_speed() > 4.5 else 0.0) + (0.35 if hands.busy else 0.0)
	if rest != "":
		work = 0.5 if rest == "sit" else 0.3
	fresh = maxf(0.0, fresh - dt / Sky3D.DAY * 24.0 / AWAKE * 100.0 * work)
	rested = maxf(0.0, rested - dt)
	energy = minf(energy, top_energy())
	var now := 3 if fresh <= 0.0 else 2 if fresh < 25.0 else 1 if fresh < 45.0 else 0
	if now > _sleepy:
		G.say([Lang.t("Хочется спать"), Lang.t("Хочется спать: силы возвращаются плохо, раны не заживают"), Lang.t("Глаза слипаются. Поспи хоть на земле")][now - 1], "" if now < 3 else "bad")
	_sleepy = now


## Валится с ног: раз в четверть минуты зевает, и веки на миг тяжелеют.
func _yawn(dt: float) -> void:
	if fresh > 0.0 or asleep or dead or not active:
		_nod = 4.0
		doze = move_toward(doze, 0.0, dt * 2.0)
		return
	_nod -= dt
	if _nod < 0.0:
		_nod = G.rng.randf_range(13.0, 20.0)
		G.snd.ui("sigh_m", -7.0, 0.0, 0.78)
	# Веки ползут вниз в начале и поднимаются за две секунды.
	doze = move_toward(doze, 1.0 if _nod > 0.0 and _nod < 1.6 else 0.0, dt * 1.3)


func shake(k: float) -> void:
	_shake = maxf(_shake, k)


func _process(dt: float) -> void:
	if not Laps.on:
		_each_frame(dt)
		return
	var since := Laps.open()
	_each_frame(dt)
	Laps.shut(&"игрок", since)


func _each_frame(dt: float) -> void:
	turn_rate = turn_rate.lerp(Vector2.ZERO, 1.0 - exp(-dt * 8.0))
	_shake = move_toward(_shake, 0.0, dt * 1.6)
	_yawn(dt)
	var o := get_global_transform_interpolated().origin
	var eye_want := 1.62 - _crouch * 0.72 - _crawl * 0.38
	if rest != "":
		eye_want = _sit_eye if rest == "sit" else 0.44
	_eye = lerpf(_eye, eye_want, 1.0 - exp(-dt * 12.0))
	var sp := ground_speed()
	_bob += dt * sp * 2.1
	var bob := sin(_bob * 2.0) * clampf(sp / 6.0, 0, 1) * 0.022
	_tip = lerpf(_tip, 0.10 if rest == "lie" else 0.0, 1.0 - exp(-dt * 5.0))
	var roll := _tip
	var base_yaw := 0.0
	var base := Basis.IDENTITY
	if vehicle and is_instance_valid(vehicle):
		var t := vehicle.get_global_transform_interpolated() * _seat
		o = t.origin
		base = t.basis.orthonormalized()
		base_yaw = 0.0
	elif mount and is_instance_valid(mount):
		o = mount.saddle()
	elif deck and is_instance_valid(deck):
		# На палубе видно, как качает.
		var up := deck.global_basis.y
		roll += up.dot(camera.global_basis.x) * -0.35
	var nod := 0.0
	if drunk > 0.02:
		# Хмель: взгляд плавно ведёт из стороны в сторону, без рывков.
		var k := smoothstep(0.1, 1.1, drunk)
		var w := Time.get_ticks_msec() * 0.001
		roll += sin(w * 0.9) * 0.075 * k
		base_yaw += sin(w * 0.53) * 0.045 * k
		nod = sin(w * 0.7 + 1.0) * 0.025 * k
	var b := base * Basis.from_euler(Vector3(pitch + nod, yaw + base_yaw, 0)) * Basis(Vector3.BACK, roll)
	if _shake > 0.0:
		var q := Time.get_ticks_msec() * 0.03
		b = b * Basis.from_euler(Vector3(sin(q * 1.7), sin(q * 2.3), sin(q * 1.3)) * _shake * 0.035)
	if absf(lean) > 0.01:
		b = b * Basis(Vector3.RIGHT, lean * 0.030)
		o += Vector3(sin(yaw), 0, cos(yaw)) * lean * 0.10 - Vector3(0, absf(lean) * 0.05, 0)
	camera.global_transform = Transform3D(b.orthonormalized(), o + Vector3(0, _eye + bob, 0))
	body.follow(self, o, _eye, dt)
	var z := 72.0 + (6.0 if want_run and sp > 4.5 else 0.0)
	z = acts.zoom(z)
	_zoom = lerpf(_zoom, z, 1.0 - exp(-dt * 8.0))
	camera.fov = _zoom


func _physics_process(dt: float) -> void:
	if not Laps.on:
		_each_step(dt)
		return
	var since := Laps.open()
	_each_step(dt)
	Laps.shut(&"шаг игрока", since)


func _each_step(dt: float) -> void:
	if not active or dead:
		return
	if _landing > 0.0 and not _land(dt):
		return
	if vehicle == null and mount == null and not G.terrain.loaded(global_position):
		return  # земли ещё нет: ни голод, ни вода его пока не трогают
	if _slipped():
		_rescue()
		return
	_seen_at = global_position
	_slow -= dt
	if _slow < 0.0:
		_slow = 0.5
		_needs(0.5)
	_water(dt)
	if vehicle:
		if not is_instance_valid(vehicle) or vehicle.lost:
			leave_vehicle()
		else:
			global_position = (vehicle.global_transform * _seat).origin
			velocity = vehicle.linear_velocity
			vehicle.drive(stick, dt)
		return
	if mount:
		if not is_instance_valid(mount) or mount.dead:
			mount = null
		else:
			mount.ride(stick, yaw, want_run, want_jump)
			global_position = mount.global_position + Vector3(0, 0.2, 0)
			velocity = Vector3.ZERO
			if want_crouch:
				dismount()
		return
	if not G.terrain.loaded(global_position):
		return
	_ride_deck()
	if rest != "":
		_resting(dt)
		return
	G.folk.culprit.curb(self)
	G.folk.jail.curb(self)
	_move(dt)
	G.folk.culprit.pin(self)
	_unbury(dt)
	_roof_t -= dt
	if _roof_t < 0.0:
		_roof_t = 0.7
		check_roof(global_position + Vector3(0, 1.0, 0), 0.7)


## Землёй засыпало по пояс - выбираемся наверх, а не проваливаемся под мир.
func _unbury(dt: float) -> void:
	if deck == null and G.world.density(global_position + Vector3(0, 0.55, 0)) > 0.12:
		if _sunk <= 0.0:
			_hale = health
		_sunk = _sunk + dt if G.world.density(global_position + Vector3(0, 1.4, 0)) > 0.12 else 0.0
		if _sunk > 0.15:
			_rescue()
			return
		var y := G.world.surface(global_position.x, global_position.z, global_position.y + 2.6)
		if y > global_position.y and y < global_position.y + 2.7:
			global_position.y = minf(y + 0.03, global_position.y + 0.25)
			velocity.y = maxf(velocity.y, 0.0)
	else:
		_sunk = 0.0
		if deck == null and not in_water and is_on_floor():
			_firm = global_position


func _ride_deck() -> void:
	if deck and is_instance_valid(deck) and global_position.distance_to(_was_deck.origin) > deck._len + 30.0:
		# Он сам уже далеко от палубы: её качка его больше не носит. Меряем от того места, где она была в прошлом шаге: судно могло
		# пройти свой путь разом, пока игрок на нём спал, и тогда он едет с ним, а не остаётся в море.
		deck = null
	if deck and is_instance_valid(deck):
		var now := deck.global_transform
		var d := now * _was_deck.affine_inverse()
		global_position = d * global_position
		var y := d.basis.get_euler().y
		if absf(y) < 0.3:
			yaw += y
		_was_deck = now
	else:
		deck = null


## Перелезть через борт: на свободное место внутри, и дальше стоишь, пока сам не шагнёшь.
func come_aboard(v: Vehicle) -> bool:
	var at := Climb.berth(v)
	if at == Vector3.INF:
		return false
	global_position = at + Vector3(0, 0.04, 0)
	velocity = Vector3.ZERO  # ход палубы он получает от неё самой, см. _ride_deck
	want_jump = false
	in_water = false
	deck = v
	_was_deck = v.global_transform
	reset_physics_interpolation()
	G.snd.at("step_wood1", at, -2.0)
	return true


func _find_deck() -> void:
	var v: Vehicle = null
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y > 0.5 and c.get_collider() is Vehicle:
			v = c.get_collider()
	if v == null and deck and is_instance_valid(deck):
		var r := G.ray(global_position + Vector3(0, 0.3, 0), global_position - Vector3(0, 1.6, 0), G.LAYER_VEHICLE)
		if not r.is_empty() and r.collider == deck:
			v = deck
	if v != deck and v:
		_was_deck = v.global_transform
	deck = v


func _move(dt: float) -> void:
	var can_stand := true
	var down := want_crouch or _crept
	if _crouch > 0.3 and not down:
		can_stand = not test_move(global_transform, Vector3(0, 1.72 - _cap.height, 0))
	_crouch = move_toward(_crouch, 1.0 if down and not in_water or not can_stand else 0.0, dt * 6.0)
	_crawl_t -= dt
	if _crawl_t < 0.0:
		_crawl_t = 0.25
		_low = _crouch > 0.5 and Camp.low_near(global_position)
		_crept = _crept and _low
	_crawl = move_toward(_crawl, 1.0 if _low and _crouch > 0.5 else 0.0, dt * 6.0)
	var wide := 0.30 - _crawl * 0.12
	var tall := 1.76 - _crouch * 0.66 - _crawl * 0.52
	if not (is_equal_approx(_cap.radius, wide) and is_equal_approx(_cap.height, tall)):
		_cap.radius = wide  # на каждую запись физика лепит тело заново, даже если число прежнее
		_cap.height = tall
	if not is_equal_approx(_shape.position.y, _cap.height * 0.5):
		_shape.position.y = _cap.height * 0.5
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	var s := Vector3(cos(yaw), 0, -sin(yaw))
	var dir := f * -stick.y + s * stick.x
	if dir.length() > 1.0:
		dir = dir.normalized()
	if drunk > 0.15:
		dir = dir.rotated(Vector3.UP, sin(Time.get_ticks_msec() * 0.0011) * 0.42 * smoothstep(0.1, 1.1, drunk))
	var over := clampf((bag.weight() - Bag.COMFORT) / (Bag.LIMIT - Bag.COMFORT), 0.0, 1.0)
	if acts.hand_id() == "boulder":
		over = maxf(over, 0.5)
	var loaded := Hands.on_shoulder(bag.hand())
	if in_water and acts.tug.busy():
		over = maxf(over, 0.12)
	if loaded:
		over = maxf(over, 0.28)
	var tug: bool = Haul.busy() and not Haul.now._wet
	if acts.pole.on():
		dir = Vector3.ZERO  # джойстик ведёт плот
	var run: bool = not loaded and not tug and want_run and energy > 3.0 and stick.y < -0.4 and _crouch < 0.3
	var sp := (RUN if run else WALK) * (1.0 - over * 0.65)
	sp = lerpf(sp, CROUCH, _crouch)
	if tug:
		sp = minf(sp, Haul.pace(Haul.now) * 1.12) * (1.0 - Haul.holds(self, dir))
	elif acts.tug.busy():
		sp *= 1.0 - acts.tug.holds(self, dir)
	if acts.tug.hauling:
		sp *= 0.35
	sp *= G.folk.jail.drag()
	if food < 5.0 or thirst < 5.0:
		sp *= 0.7
	# Лестница.
	climbing = false
	_let_go -= dt
	var grip := {}
	if _let_go <= 0.0:
		# Уставший пловец сидит в воде глубже, а рука у него та же: тянется от поверхности, а не от того места, куда осел.
		var sunk := _level - global_position.y - 1.45
		grip = Climb.next(global_position + Vector3(0, 0.9 + (sunk if in_water and sunk > 0.0 and sunk < 0.6 else 0.0), 0), _held, stick, not is_on_floor() or deck != null, in_water)
		# С земли или палубы - только если идём к опоре, иначе мимо неё не пройти.
		if not grip.is_empty() and is_on_floor() and (dir.dot(-(grip.n as Vector3)) < 0.3 or grip.has("along")):
			grip = {}
		# Перевалился через борт и ещё в воздухе: тот же трап, теперь за спиной, снова не хватают - иначе бросало бы назад за борт.
		if not grip.is_empty() and not is_on_floor() and _held.is_empty() and _ashore > 0.7 and deck != null and grip.get("v") == deck and not grip.has("along"):
			grip = {}
		# Со сходни на палубу идут мимо вант, а не на них.
		if is_on_floor():
			_ashore = 0.7 if _held.is_empty() and _on_plank() else minf(_ashore, 0.7)
		_ashore -= dt
		if grip.get("net", false) and _held.is_empty() and _ashore > 0.0:
			grip = {}
		# Плывя мимо, за ванты не цепляются: тоже только если плыть прямо на них.
		if in_water and _held.is_empty() and grip.get("net", false) and dir.dot(-(grip.n as Vector3)) < 0.3:
			grip = {}
	if _pass.is_empty() and grip.has("p"):
		_pass = grip  # с реи на ванты
		_pass_t = 2.0
	if not _pass.is_empty():
		# С марса на нижние ванты: пока не дотянулся до них, держится за оба конца, а не падает между.
		_pass_t -= dt
		var v: Variant = _pass.v
		var q := Climb._try(_pass.p, (v as Vehicle).global_transform * (_pass.p as Build.Piece).xf, global_position + Vector3(0, 0.9, 0), Climb.DOWN) if is_instance_valid(v) and _pass.p in (v as Vehicle).climbs else {}
		if q.is_empty() or _pass_t < 0.0 or want_jump or want_crouch or stick.y < -0.2:
			_pass = {}
		else:
			var there: bool = float(q.d) < 0.5
			grip = q
			grip.v = v
			if there:
				_pass = {}
			else:
				grip.p = _pass.p
	if grip.is_empty() and not _held.is_empty() and not _held.get("net", false) and not _held.has("along") and stick.y < -0.2:
		_let_go = maxf(_let_go, 0.35)  # сошёл с лестницы: за снасти рядом сразу не хватается
		_ashore = 2.0  # а за ванты - пока не встанет на палубу
	_held = grip
	if not grip.is_empty():
		climbing = true
		_climb(grip, dir, s)
	elif in_water:
		_swim(dir, dt, over)
	else:
		var acc := 22.0 if is_on_floor() else 5.0
		var ice := is_on_floor() and G.world.material(global_position - Vector3(0, 0.3, 0)) == 17
		if ice:
			acc = 3.0
		var v := Vector3(velocity.x, 0, velocity.z).move_toward(dir * sp, acc * dt)
		velocity.x = v.x
		velocity.z = v.z
		velocity.y -= G9 * dt
		if G.terrain.magma and G.terrain.magma.visible and Magma.covers(global_position + Vector3(0, 0.3, 0)):
			# В лаве вязнут, но выбраться можно.
			velocity = Vector3(velocity.x, 0, velocity.z).limit_length(1.1) + Vector3(0, 1.4 if want_jump else maxf(velocity.y, -0.5), 0)
		if is_on_floor() and want_jump and over < 0.95 and _crouch < 0.5:
			velocity.y = JUMP * (1.0 - over * 0.3)
			energy -= 1.5
	if run and dir.length() > 0.5:
		energy = maxf(0.0, energy - dt * (3.6 + over * 5.0))
	_vy_was = velocity.y
	var fly := not is_on_floor()
	_stair(dt)
	# Судно на ходу для пловца - не стена, и он для судна не камень: корпус отодвигает его, а сам идёт дальше.
	# Борт толкает стоящего по пояс, и ноги на миг отрываются от дна: стань корпус в этот миг снова твёрдым, он оказался бы внутри лодки. И кого вытолкали на сухое, того ведёт дальше.
	_waded = 0.25 if in_water or is_on_floor() and (_wading() or _free_swim) else 0.0 if want_jump or velocity.y > 1.0 else _waded - dt
	var afloat := _waded > 0.0 and not climbing and deck == null and _rammed()
	if afloat != _free_swim:
		_free_swim = afloat
		collision_mask = (collision_mask & ~G.LAYER_VEHICLE) if afloat else (collision_mask | G.LAYER_VEHICLE)
	if afloat:
		_shove()
	var y := global_position.y
	move_and_slide()
	var sank := (y - global_position.y) / maxf(dt, 0.001)
	_find_deck()
	if is_on_floor() and fly and not in_water:
		var hit := minf(-_vy_was, _sank + G9 * dt * 2.0)  # бьёт та скорость, с которой падал, а не та, что набежала на месте
		if hit > 3.5:
			_foot(2.0)
		if hit > 11.5:
			hurt((hit - 11.0) * 8.0, Lang.t("разбился при падении"))
			shake(0.8)
		if hit > 3.0 and want_crouch == false:
			acts.trample(global_position)
	_sank = sank
	if is_on_floor():
		_step += Vector2(velocity.x, velocity.z).length() * dt
		if _step > (1.9 if run else 1.55):
			_step = 0.0
			_foot(0.0)
			G.trails.step(global_position, 3.0)
	if global_position.y < -90.0:
		_rescue()


var _waded := 0.0  # столько секунд ещё считается, что стоит в воде
var _pass := {}  # нижние ванты, на которые переступают с верхних, см. Climb.lower
var _pass_t := 0.0
var _ashore := 0.0  # столько секунд после сходни или трапа руки за ванты не хватаются


## Под ногами сходня или трап к ней, см. Wares.footing.
func _on_plank() -> bool:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		if c.get_normal().y > 0.5 and c.get_collider() is AnimatableBody3D and (c.get_collider() as AnimatableBody3D).collision_layer == G.LAYER_WARD:
			return true
	return false


const TREAD := 0.15  # настолько пловец с прыжком держится выше обычного
const PULL := 1.8  # м/с, так подтягиваются на руках
const HAUL_UP := 0.6  # и во столько медленнее лезут, пока висят за бортом мокрые


## Лезем: вверх и вниз по опоре, вбок по сети или вдоль реи. Прыжок - отпустить.
func _climb(g: Dictionary, dir: Vector3, side: Vector3) -> void:
	var c := global_position + Vector3(0, 0.9, 0)
	var n: Vector3 = g.n
	var hold: Vector3 = (g.at as Vector3) + n * 0.34 - c
	if want_jump:
		want_jump = false
		_let_go = 0.55
		velocity = n * 2.2 + Vector3(0, 3.2, 0)
		return
	if g.has("along"):
		var al: Vector3 = g.along
		velocity = al * float(g.get("to", dir.dot(al))) * 1.7 + hold * 6.0
		if want_crouch:
			_let_go = 0.4
		return
	var up := -stick.y * (1.0 if pitch > -0.6 else -1.0)
	if want_crouch:
		up = -1.0
	var pull := (hold - (g.up as Vector3) * hold.dot(g.up)) * 7.0
	if g.get("out", false):
		# Из воды до вант под русленем тянутся издалека: сперва подтягивается к ним, потом лезет. Без меры взлетал бы на палубу.
		up *= HAUL_UP * clampf(2.0 - pull.length() / 3.5, 0.0, 1.0) if up > 0.0 else 1.0
		pull = pull.limit_length(PULL)
	velocity = (g.up as Vector3) * up * 2.3 + pull
	if g.get("net", false):
		velocity += side * stick.x * 1.2
	if float(g.t) > 0.94 and up > 0.2 and not g.get("net", false):
		# Верх: переваливаемся через край.
		var over := (n * Vector3(1, 0, 1)).normalized() if absf(n.y) < 0.9 else n  # у наклонной лестницы край так же высок, как у прямой
		velocity = Vector3(0, 2.6, 0) - over * 2.4
	if g.has("p"):
		velocity = hold.limit_length(0.4) * 5.0  # переступает с верхних вант на нижние
	elif not is_on_floor() and up < -0.2 and g.get("net", false) and float(g.t) < 0.2 and _pass.is_empty():
		_pass = Climb.lower(c, g)
		_pass_t = 2.0
	if _pass.is_empty() and float(g.t) < (0.12 if g.get("net", false) else 0.04) and up < -0.2:
		_let_go = 0.4
		if g.get("net", false):
			velocity = n * 2.4 + Vector3(0, 1.8, 0)  # с руслени - шаг через планширь на палубу
	energy = maxf(0.0, energy - absf(up) * 0.02)
	if g.has("v"):
		if deck != g.v:
			deck = g.v
			_was_deck = deck.global_transform


## Кирпич и порог не должны останавливать: поднимаемся на ступень до полуметра.
func _stair(dt: float) -> void:
	if not is_on_floor() or velocity.y > 0.5:
		return
	var m := Vector3(velocity.x, 0, velocity.z) * dt
	if m.length() < 0.004:
		return
	var to := m.normalized()
	if not test_move(global_transform, to * maxf(m.length(), 0.06)):
		return
	# Место на ступени ищем в глубине, а не у самого края: на ребро круглый низ тела ложится косо, и лестница казалась бы стеной.
	for far: float in [0.20, 0.06]:
		for h: float in [0.22, 0.30, 0.42, 0.56]:
			var t := global_transform.translated(Vector3(0, h, 0))
			if test_move(global_transform, Vector3(0, h, 0)):
				continue
			var k := KinematicCollision3D.new()
			var by := to * far
			if test_move(t, by, k):
				# Над ступенью мешают перила, косяк или стена: у лестницы, на которую идут наискось, плечо всегда в перилах. Скользят вдоль них.
				var n := k.get_normal() * Vector3(1, 0, 1)
				if n.length() < 0.3:
					continue
				by = to.slide(n.normalized())
				if by.length() < 0.2:
					continue  # это уже стена, а не край входа
				by = by.normalized() * far
				if test_move(t, by):
					continue
			if test_move(t.translated(by), Vector3(0, -h, 0), k) and k.get_normal().y > 0.7 and k.get_travel().length() < h - 0.01:
				global_position.y += h - k.get_travel().length() + 0.02
				if m.length() < dt * 1.6:
					global_position += by.normalized() * minf(far, 0.09)  # упёрся вплотную, разгона нет: без этого подскакивал бы на месте
				return


func _foot(db: float) -> void:
	var p := global_position
	var n := "water" if in_water else "wood" if deck else Snd.ground(p)
	G.snd.at("step_" + n, p, -14.0 + db * 3.0 - _crouch * 8.0)


# --- вода


func _water(dt: float) -> void:
	# В корпусе своя вода, а не море за бортом: в сухой трюм через пробоину падают, в залитом плывут на её уровне.
	var hull := _within(global_position + Vector3(0, 0.6, 0)) if vehicle == null else null
	var l := hull.pool(global_position) if hull else G.water.level(global_position)
	_level = l
	var dry := vehicle != null and not vehicle.sunk
	var was := in_water
	in_water = not dry and l > -900.0 and global_position.y + 0.95 < l and (hull != null or G.water.covers(global_position + Vector3(0, 0.4, 0)))
	var e := camera.global_position
	# Вода у самых глаз: с волной и там, где стоит камера, а не ноги.
	var eyes := _within(e) if vehicle == null else null
	if dry:
		eye_water = -1000.0
	elif eyes:
		eye_water = eyes.pool(e)
	else:
		var s := G.water.level(e)
		eye_water = s if s > -900.0 and G.water.covers(Vector3(e.x, minf(e.y, s - 0.1), e.z)) else -1000.0
	if not underwater and eye_water > -900.0 and e.y < eye_water:
		Fx.duck()
	underwater = eye_water > -900.0 and e.y < eye_water
	if in_water and not was and velocity.y < -2.5:
		Fx.splash(Vector3(global_position.x, l, global_position.z), 1.2)
	if underwater:
		air -= dt * 3.4
		if G.rng.randf() < dt * 0.6:
			G.snd.at("bubble", e, -10.0)
		if air <= 0.0:
			air = 0.0
			hurt(9.0 * dt, Lang.t("захлебнулся"))
	else:
		air = minf(100.0, air + dt * 28.0)


var _level := -1000.0  # вода там, где стоит или плывёт: море или то, что набралось в трюме


## В чьём корпусе эта точка.
func _within(p: Vector3) -> Vehicle:
	if deck and is_instance_valid(deck) and deck.inside(p):
		return deck
	for n: Node in G.game.vehicles.get_children():
		var v := n as Vehicle
		if v and v != deck and not v.lost and v.bilge.held and v.global_position.distance_to(p) < v._len * 0.5 + 3.0 and v.inside(p):
			return v
	return null


func _swim(dir: Vector3, dt: float, over: float) -> void:
	var l := _level
	var v := dir * SWIM * (1.35 if want_run and energy > 3.0 else 1.0)
	var depth := l - (global_position.y + 1.45)
	var vy := clampf(depth * 2.4, -1.2, 1.4) - over * 2.2
	if want_jump:
		vy = clampf((depth + TREAD) * 6.0, -1.2, 2.3)  # всплывает и держится повыше, а не выскакивает по пояс раз за разом
		if depth < 0.12 and _wall_ahead():
			vy = 4.4  # выбраться на берег или борт
			velocity.y = maxf(velocity.y, 3.0)
	if want_crouch:
		vy = -2.2
	elif underwater and pitch < -0.4 and stick.y < -0.3:
		vy = -1.9
	velocity = velocity.lerp(Vector3(v.x, vy, v.z), 1.0 - exp(-dt * 5.0))
	energy = maxf(0.0, energy - dt * (0.9 if dir.length() > 0.2 else 0.25))
	if energy <= 0.0:
		velocity.y -= dt * 4.0
	_step += dir.length() * dt
	if _step > 1.1:
		_step = 0.0
		G.snd.at("swim", global_position, -8.0)


const DRIFT := 0.6  # м/с: медленнее судно не идёт, а покачивается на якоре
var _free_swim := false
var _hull: Vehicle = null  # чей борт сейчас отодвигает


## Стоит на дне по колено и глубже.
func _wading() -> bool:
	var l := G.water.level(global_position)
	return l > global_position.y + 0.2 and G.water.covers(global_position + Vector3(0, 0.1, 0))


## Идёт ли на пловца судно. Кто внутри обводов - стоит в лодке или в залитом трюме, того борт и дно держат как всегда.
func _rammed() -> bool:
	for n: Node in G.game.vehicles.get_children():
		var v := n as Vehicle
		if v == null or not v._afloat or v._len < 2.4:
			continue
		# Идёт - это по воде, а не вверх и вниз: на волне корпус ходит всегда, и пловца держало бы в двух метрах от трапа.
		var go := Vector3(v.linear_velocity.x, 0, v.linear_velocity.z)
		if go.length() < (0.1 if v == _hull else 0.3):
			continue
		if go.length() < DRIFT and go.dot((global_position - v.global_position) * Vector3(1, 0, 1)) <= 0.0:
			continue  # еле дрейфует, и не на него: к трапу такого судна подплывают
		var o := v.global_transform.affine_inverse() * global_position
		var hl := v._len * 0.5
		if absf(o.z) > hl + 2.0 or absf(o.x) > v._wide * 0.5 + 2.0:
			continue
		if _hull_k(v, o) > (0.6 if v == _hull else 0.95):
			_hull = v
			return true
	_hull = null
	return false


## Насколько далеко место от середины судна: 1 - на обводах.
func _hull_k(v: Vehicle, o: Vector3) -> float:
	return absf(o.x) / maxf(v._wide * 0.5, 0.1) + pow(minf(absf(o.z) / (v._len * 0.5), 1.2), 4.0)


## Корпус рядом отодвигает и ведёт перед собой, но только наружу. Доска борта тоньше человека: ближний выход из неё бывает и внутрь
## лодки, поэтому такой толчок заменяется толчком от судна.
func _shove() -> void:
	var o := _hull.global_transform.affine_inverse() * global_position
	var hl := _hull._len * 0.5
	var away := _hull.global_basis * Vector3(signf(o.x) / maxf(_hull._wide * 0.5, 0.1), 0, signf(o.z) * 4.0 * pow(minf(absf(o.z) / hl, 1.2), 3.0) / hl)
	away = Vector3(away.x, 0, away.z).normalized()
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _cap
	q.transform = _shape.global_transform
	q.collision_mask = G.LAYER_VEHICLE
	q.margin = 0.02
	var push := Vector3.ZERO
	for i in 6:
		var pts := get_world_3d().direct_space_state.collide_shape(q, 8)
		if pts.is_empty():
			break
		var best := Vector3.ZERO
		for k in range(0, pts.size(), 2):
			var d := pts[k + 1] - pts[k]
			if d.length() > best.length():
				best = d
		if best.length() < 0.001:
			break
		# Вниз из-под днища - можно, а вверх нельзя: по развалу борта пловца поднимало бы через планширь.
		if best.y > 0.0:
			best = Vector3(best.x, 0, best.z)
		if best.dot(away) < best.length() * 0.2 and best.y > -best.length() * 0.8 or best.length() < 0.02:
			best = away * maxf(best.length(), 0.12)
		push += best
		q.transform.origin += best
	if push != Vector3.ZERO:
		# Сдвигают, а не переставляют: под днищем бывает мелко, и сквозь дно пловца не вдавит. Вниз некуда - выталкивает вбок.
		var hit := move_and_collide(push.limit_length(0.7))
		if hit and push.y < 0.0:
			move_and_collide(away * maxf(hit.get_remainder().length(), 0.12))
		elif hit:
			# Спиной к камню или крутому берегу: наружу некуда, и борт накрыл бы его. Протискивается вдоль борта к ближнему концу.
			move_and_collide(hit.get_remainder().slide(hit.get_normal()))
			move_and_collide(_hull.global_basis.z * (signf(o.z) if o.z != 0.0 else 1.0) * 0.06)
		var n := push.normalized()
		velocity -= n * minf(0.0, velocity.dot(n) - _hull.linear_velocity.dot(n))


## Есть ли впереди край, на который можно выбраться рывком из воды: берег, мостки, плот, низкий борт. Высокий борт гладок, и рывок у
## него только выбрасывал по пояс, раз за разом: на него лезут по трапу или по вантам.
func _wall_ahead() -> bool:
	var f := Vector3(-sin(yaw), 0, -cos(yaw))
	for h: float in [1.75, 1.4, 1.0, 0.4]:  # от ног: край у самой воды, под ней и дно
		var c := global_position + Vector3(0, h, 0)
		var hit := G.ray(c, c + f * 0.8, G.SOLID)
		if not hit.is_empty():
			return not hit.collider is Vehicle or Climb.rise(hit.collider, hit.position) <= Climb.LOW
	return false


# --- силы


func _needs(dt: float) -> void:
	var top := G.world.top(global_position.x, global_position.z)
	deep = maxf(0.0, top - (global_position.y + 1.6))
	closed_in = _enclosed() if deep > 2.0 else 0.0
	if asleep:
		return
	_tire_out(dt)
	var d := dt / Sky3D.DAY
	var work := 1.0 + (0.8 if ground_speed() > 4.5 else 0.0) + (0.6 if hands.busy else 0.0)
	food = maxf(0.0, food - d * 62.0 * work)
	# Воздух и одежда. Комфорт от +10 до +28.
	var t := G.sky.temperature(global_position)
	if deep > 3.0:
		t = lerpf(t, 12.0 + maxf(0.0, -30.0 - global_position.y) * 1.6, clampf(deep / 10.0, 0.0, 1.0))
	if G.sky.sheltered():
		t = lerpf(t, 16.0, 0.4)
	t += G.fires.warmth(global_position)
	var w := bag.warm()
	if in_water:
		t = t * 0.7 - 6.0
	elif G.sky.rain > 0.2 and not G.sky.sheltered():
		t -= 4.0
	fed_warm = maxf(0.0, fed_warm - dt)
	if drunk > 0.0:
		drunk = maxf(0.0, drunk - dt / 160.0)
		t += 3.0
	if hands.lit() and bag.left.get("id", "") == "torch":
		t += 3.0
	var felt := t + (w.x if t < 20.0 else 0.0) + (6.0 if fed_warm > 0.0 else 0.0)
	var hot := t - w.y * (0.4 if t > 24.0 else 0.0) + maxf(0.0, w.x - 6.0) * (0.6 if t > 22.0 else 0.0)
	if felt < 9.0:
		warmth = maxf(0.0, warmth - dt * (9.0 - felt) * 0.075)
	else:
		warmth = minf(100.0, warmth + dt * 3.0)
	var dry := 88.0 * (1.0 + clampf((hot - 28.0) / 12.0, 0.0, 1.8))
	thirst = maxf(0.0, thirst - d * dry * work)
	if warmth <= 0.0:
		hurt(1.1 * dt, Lang.t("замёрз"))
	if food <= 0.0:
		hurt(0.5 * dt, Lang.t("умер от голода"))
	if thirst <= 0.0:
		hurt(0.8 * dt, Lang.t("умер от жажды"))
	if ill > 0.0:
		ill = maxf(0.0, ill - dt)
		thirst = maxf(0.0, thirst - dt * 0.15)
		if G.rng.randf() < dt * 0.05:
			hurt(3.0, Lang.t("отравился"))
	var lava := G.world.column(global_position.x, global_position.z) if global_position.y < -38.0 or top > 60.0 else {}
	if not lava.is_empty():
		var lv := maxf(-44.0, lava.lava)
		if global_position.y < lv + 0.1:
			hurt(60.0 * dt, Lang.t("сгорел в лаве"))
			Fx.burst(Vector3(global_position.x, lv + 0.2, global_position.z), Color("ffa030"), 10, 2.4, 0.06, 1.6)
			G.snd.at("hiss", global_position, -4.0)
	if not hands.busy and ground_speed() < 4.5 and not in_water:
		refill(dt * (7.0 if food > 20.0 and thirst > 20.0 else 2.5))
	if health < 100.0 and food > 40.0 and thirst > 40.0 and ill <= 0.0 and warmth > 20.0 and fresh >= 25.0:
		health = minf(100.0, health + dt * (0.35 if rested <= 0.0 else 0.9))
	bag.age(dt, global_position)
	_burn_lights(dt)
	G.hud.tips.watch()


## Видно ли откуда-нибудь небо: лучи сквозь саму породу, а не через построенные куски.
func _enclosed() -> float:
	var o := camera.global_position
	var open := 0
	for i in 10:
		var a := i * TAU / 8.0
		var d := Vector3(cos(a), 0.10, sin(a)) if i < 8 else Vector3(0.35 * (i - 8.5), 1.0, 0.2)
		d = d.normalized()
		var p := o
		for k in 24:
			p += d * 1.6
			if G.world.density(p) > 0.0:
				break
			if p.y > G.world.top(p.x, p.z):
				open += 1
				break
	return clampf(1.0 - open * 0.34, 0.0, 1.0)


func _burn_lights(dt: float) -> void:
	for s: Dictionary in [bag.left, bag.hand()]:
		if s.is_empty() or not s.get("lit", false):
			continue
		var d := Items.get_def(s.id)
		if underwater and Lamps.has(s.id) or d.get("light", {}).get("flame", false) and (underwater or in_water or G.sky.rain > 0.5 and not G.sky.sheltered() and G.rng.randf() < 0.03):
			s.lit = false
			if s.id == "brand":
				s.id = "stick"
				s.erase("x")
				s.erase("lit")
				bag.touch()
			G.snd.ui("hiss", -8.0)
			hands.redraw()
			continue
		s.x = float(s.get("x", d.burn)) - dt
		if s.x <= 0.0:
			G.say(Items.title(s.id) + Lang.t(" догорел"))
			s.lit = false
			if s.id in ["torch", "brand"]:
				if s == bag.left:
					bag.left = {}
				else:
					bag.use_hand(1)
			bag.touch()


func drink(v: float) -> void:
	thirst = minf(100.0, thirst + v)
	G.snd.ui("drink", -4.0)


const VITAL: Array[String] = ["health", "food", "thirst", "energy", "fresh", "rested", "warmth", "ill", "air"]
var spared := false  # идёт замер скорости: игроком правит он, и ранить его за это время нельзя
var _kept: Array = []


## Замер начался или кончился. Голод, холод и усталость считаются как всегда - иначе и расчёты были бы не те, - а в конце всё как было.
func spare(on: bool) -> void:
	if spared == on:
		return
	spared = on
	if on:
		_kept = VITAL.map(func(k: String) -> Variant: return get(k))
		return
	for i in VITAL.size():
		set(VITAL[i], _kept[i])


func hurt(dmg: float, why: String) -> void:
	if dead or not active or dmg <= 0.0 or _landing > 0.0 or spared:
		return
	dmg *= 1.0 - bag.armor()
	health -= dmg
	if dmg > 2.0:
		shake(clampf(dmg / 30.0, 0.15, 1.0))
		G.hud.flash(dmg)
		if _hurt_say < Time.get_ticks_msec():
			_hurt_say = Time.get_ticks_msec() + 500
			G.snd.ui("hurt_m", -3.0)
	if dmg > 2.0:
		fresh = maxf(0.0, fresh - dmg * 0.15)  # рана выматывает
		stand_up()
	if asleep and dmg > 1.0:
		asleep = false
	if health <= 0.0:
		_die(why)


var died_of := ""  # от чего погиб в последний раз


func _die(why: String) -> void:
	died_of = why
	health = 0.0
	dead = true
	rest = ""
	leave_vehicle()
	mount = null
	# Вещи остаются на месте гибели в мешке.
	var items := []
	for i in Bag.SIZE:
		if not bag.slots[i].is_empty() and i >= Bag.BELT:
			items.append(bag.slots[i])
			bag.slots[i] = {}
	if not items.is_empty():
		var p := global_position
		G.game.drop_sack(p, items)
	bag.touch()
	G.hud.death(why)


func respawn() -> void:
	rest = ""
	# Палуба, на которой погиб, ехала дальше: её качку переносило на очнувшегося за сотни метров, и он оказывался под землёй.
	deck = null
	vehicle = null
	mount = null
	climbing = false
	_held = {}
	_pass = {}
	in_water = false
	_sunk = 0.0
	_firm = Vector3.INF
	set_physics_process(true)
	if home != Vector3.INF and home == _home_for and not _berth_lives():
		home = Vector3.INF  # судна с его койкой больше нет
	_aim = _home_ship.global_transform * _home_at if _berth_lives() else Perch.ground(home if home != Vector3.INF else G.game.spawn)
	_landing = 0.001
	global_position = _aim
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	health = 60.0
	food = maxf(food, 45.0)
	thirst = maxf(thirst, 45.0)
	warmth = 100.0
	fresh = maxf(fresh, PEP)
	energy = 100.0
	air = 100.0
	ill = 0.0
	drunk = 0.0
	dead = false


var _home_ship: Variant = null  # судно, на котором его койка
var _home_at := Vector3.ZERO  # и где она на нём
var _home_for := Vector3.INF  # для какого home это записано: дом могли сменить
var _landing := 0.0  # с: очнулся, но под ногами ещё не всё встало. Больше нуля - ждёт, и ничто его не ранит
var _aim := Vector3.INF
var _firm := Vector3.INF  # где последний раз твёрдо стоял
var _sunk := 0.0  # с: сколько уже весь в толще земли
var _hale := 0.0  # и сколько было здоровья, когда туда попал


var _seen_at := Vector3.INF  # где был в прошлый шаг


## Разом оказался глубоко под землёй: сам за один шаг туда не попадают, значит, его занесло. Проверяем раньше всякого урона: внизу
## бывает и лава, и он умирал в ней прежде, чем его находили в толще.
func _slipped() -> bool:
	if _seen_at == Vector3.INF or global_position.distance_squared_to(_seen_at) < 144.0 or vehicle != null or mount != null or deck != null or rest != "":
		return false
	return G.world.top(global_position.x, global_position.z) - global_position.y > 6.0


func _berth_lives() -> bool:
	return home != Vector3.INF and home == _home_for and is_instance_valid(_home_ship) and not (_home_ship as Vehicle).lost and not (_home_ship as Vehicle).sunk


## Где просыпаться: у этой постели. ship - судно, если она на нём.
func settle_home(q: Build.Piece, ship: Vehicle = null) -> void:
	home = q.xf.origin + Vector3(0, 0.6, 0) + q.xf.basis.x * 0.9
	_home_ship = ship
	_home_for = home if ship else Vector3.INF
	_home_at = ship.global_transform.affine_inverse() * home if ship else Vector3.ZERO


## Очнулся: ждёт, пока под ним появится опора, и только тогда встаёт. true - стоит, живёт дальше.
func _land(dt: float) -> bool:
	_landing += dt
	velocity = Vector3.ZERO
	var on := _berth_lives()
	if on:
		_aim = _home_ship.global_transform * _home_at
	global_position = _aim
	if not G.terrain.loaded(_aim) or not on and not G.terrain.loaded(_aim - Vector3(0, 1.5, 0)):
		return false
	var p := Perch.stand(_aim)
	if p == Vector3.INF:
		if _landing < 6.0:
			return false  # земля есть, а пол дома или палуба ещё встают
		_landing = 0.001
		if on:
			_home_ship = null
			home = Vector3.INF
		# Здесь встать негде: под открытым небом рядом, а нет и там - у начала пути.
		var up := Perch.ground(Vector3(_aim.x, G.world.top(_aim.x, _aim.z) + 0.05, _aim.z))
		_aim = up if up.distance_to(_aim) > 0.5 else Perch.ground(G.game.spawn)
		return false
	global_position = p
	if on:
		deck = _home_ship
		_was_deck = deck.global_transform
	_firm = p
	_seen_at = p
	_landing = 0.0
	reset_physics_interpolation()
	return true


## Весь в толще земли и сам не выбрался: снова там, где стоял, а нельзя - наверху. Не ранит: виноват мир, а не он.
func _rescue() -> void:
	if _sunk > 0.0:
		health = maxf(health, _hale)
	_sunk = 0.0
	deck = null
	climbing = false
	_aim = _firm if _firm != Vector3.INF and _firm.distance_to(global_position) < 60.0 and G.world.density(_firm + Vector3(0, 0.9, 0)) < 0.0 else Perch.ground(Vector3(global_position.x, G.world.top(global_position.x, global_position.z) + 0.05, global_position.z))
	_firm = Vector3.INF
	_landing = 0.001
	global_position = _aim
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	if G.game.auto:
		print("    провалился под землю: поднят к ", _aim.snappedf(0.1))


## Везут: тело замирает, место каждый кадр ставит тот, кто везёт. Вода считается в физике, а она стоит, поэтому «в воде» снимаем сами:
## иначе выловленного из воды всю дорогу кусали бы акулы.
func carried() -> void:
	in_water = false
	eye_water = -1000.0
	set_physics_process(false)


func sit(v: Vehicle, seat: Transform3D) -> void:
	vehicle = v
	_seat = seat
	yaw = 0.0
	pitch = -0.1
	deck = null


func leave_vehicle() -> void:
	if vehicle == null:
		return
	var v := vehicle
	vehicle = null
	if is_instance_valid(v):
		yaw += v.global_basis.get_euler().y
		v.release()
		global_position = (v.global_transform * _seat).origin + Vector3(0, 0.25, 0)
		deck = v
		_was_deck = v.global_transform
	# С палубой он едет и так, см. _ride_deck: дай ему ещё и скорость судна - и он ударился бы о доски, на которых стоит.
	velocity = Vector3.ZERO
	_sank = 0.0
	reset_physics_interpolation()


func dismount() -> void:
	if mount:
		global_position = mount.global_position + mount.global_basis.x * 1.1 + Vector3(0, 0.5, 0)
		mount.rider = false
		mount = null
		reset_physics_interpolation()


# --- своды


## Держится ли свод над точкой: широкий пролёт без опор сыплется, потом рушится.
func check_roof(p: Vector3, dt: float) -> void:
	if deep < 1.0:
		_roof_load = 0.0
		return
	var r: Dictionary = G.world.roof(p)
	if not r.found:
		_roof_load = 0.0
		return
	var span: float = r.span
	var at: Vector3 = r.pos
	var held := 0
	for id in G.build.structure.near(at - Vector3(0, 0.3, 0), 1.9):
		var q: Build.Piece = G.build.parts.get(id)
		if q and q.stuff in ["wood", "stone", "brick", "metal"]:
			var top: float = q.xf.origin.y + absf(q.xf.basis.y.y) * q.size.y * 0.5 + absf(q.xf.basis.x.y) * q.size.x * 0.5
			if top > at.y - 0.45:
				held += 1
	var load: float = span / maxf(0.5, float(r.limit)) / (1.0 + 0.75 * mini(held, 4))
	if load < 0.82:
		_roof_load = maxf(0.0, _roof_load - dt)
		return
	Fx.dust(at - Vector3(0, 0.1, 0), 0.6, BuiltoWorld.material_color(r.mat))
	if load < 1.0:
		if _drip < Time.get_ticks_msec():
			_drip = Time.get_ticks_msec() + 9000
			G.say(Lang.t("Свод сыплется: поставь подпорку"))
			G.snd.at("pour1", at, -4.0)
		return
	_roof_load += dt * (0.4 + (load - 1.0) * 2.0)
	G.snd.at("creak%d" % (1 + randi() % 3), at, -2.0, -0.3)
	if _roof_load < 1.6:
		if _drip < Time.get_ticks_msec():
			_drip = Time.get_ticks_msec() + 5000
			G.say(Lang.t("Свод трещит! Уходи или подопри"), "bad")
		return
	_roof_load = 0.0
	collapse(at, span, r.floor, r.mat)


## Свод рухнул. Земля и песок сыплются кучей, а скала ломается на глыбы: они падают, катятся и лежат, пока не расколешь.
func collapse(at: Vector3, span: float, floor_y: float, m: int) -> void:
	var rr := clampf(span * 0.42, 0.9, 2.6)
	G.snd.at("collapse", at, 6.0)
	G.snd.at("rumble", at, 4.0)
	shake(1.0)
	Fx.burst(at, BuiltoWorld.material_color(m), 40, 3.0, 0.10)
	Fx.dust(Vector3(at.x, floor_y + 1.0, at.z), 3.0)
	G.terrain.dig_soon(at + Vector3(0, rr * 0.35, 0), rr, 0.98, func(d: Dictionary) -> void:
		var vol := 0.0
		for v: float in d.removed:
			vol += v
		if G.game:
			_crumble(at, rr, floor_y, m, vol))


func _crumble(at: Vector3, rr: float, floor_y: float, m: int, vol: float) -> void:
	if BuiltoWorld.material_hardness(m) >= 0.35:
		_boulders(at, rr, vol)
		return
	for i in 3:
		var a := G.rng.randf() * TAU
		var to := Vector3(at.x + cos(a) * rr * 0.4, floor_y + 0.3, at.z + sin(a) * rr * 0.4)
		G.terrain.soon(func() -> void: G.terrain.pour(to, minf(vol, 9.0) * 0.38, m))
	# Горсть земли только пугает, засыпает по-настоящему большой обвал.
	if G.flat(global_position - at).length() < rr and global_position.y < at.y:
		crushed(minf(vol, 9.0) * 3.2)


func _boulders(at: Vector3, rr: float, vol: float) -> void:
	var left := vol * 0.55
	var n := 0
	var sizes: Array[float] = []
	var ripe := {}  # какие глыбы уже вылеплены вместе со своими осколками: пока нет, глыба держится
	while left > 0.03 and n < 9:
		var s := clampf(pow(left / 0.11, 0.34) * G.rng.randf_range(0.45, 0.95), 0.55, 2.4)
		left -= 0.11 * s * s * s
		n += 1
		sizes.append(s)
		var a := G.rng.randf() * TAU
		var r := G.rng.randf() * maxf(0.1, rr - s * 0.35)
		var p := at + Vector3(cos(a) * r, G.rng.randf_range(-0.1, 0.35) * rr, sin(a) * r)
		G.tree.create_timer(0.06 + G.rng.randf() * 0.5).timeout.connect(func() -> void:
			if G.game:
				G.loose.next(func() -> void:
					var b := G.loose.spawn({"id": "boulder", "n": 1, "s": snappedf(s, 0.01)}, Transform3D(Basis.from_euler(Vector3(G.rng.randf(), G.rng.randf(), G.rng.randf()) * TAU), p), Vector3(0, -1.5, 0))
					b.angular_velocity = Vector3(G.rng.randf_range(-2, 2), 0, G.rng.randf_range(-2, 2)), func() -> bool: return ripe.has(s)))
	# Формы глыб лепит рабочий поток, пока они ещё держатся, и формы осколков, на какие они расколются, ударившись.
	var rock := G.mesh(Items.get_def("boulder").get("m", "boulder"))
	G.job(func() -> void:
		for s in sizes:
			var all: Array[float] = [s]
			all.append_array(LooseItem.shards(snappedf(s, 0.01)))
			G.ripen(all.map(func(k: float) -> Shape3D: return LooseItem.hull(rock, k)))
			(func() -> void: ripe[s] = true).call_deferred(), false, at, G.noted(rock, "hull") == null)
	for i in clampi(int(vol * 2.0), 2, 8):
		G.loose.later({"id": "stone", "n": 1}, at + Vector3(G.rng.randf_range(-0.5, 0.5) * rr, 0, G.rng.randf_range(-0.5, 0.5) * rr), Vector3(0, -1, 0), false, true)


var _crush_t := 0


## Придавило: глыбы бьют по очереди, а не все в одну долю секунды.
func crushed(dmg: float) -> void:
	if Time.get_ticks_msec() < _crush_t:
		return
	_crush_t = Time.get_ticks_msec() + 450
	hurt(clampf(dmg, 2.0, 30.0), Lang.t("завалило в шахте") if deep > 1.0 else Lang.t("придавило"))


## Ударило по ногам: толкнуло, а с разгона и сбило с ног.
func felled(dmg: float, push: Vector3, why: String) -> void:
	hurt(dmg, why)
	if dead or not active:
		return
	velocity += push * 0.8
	if dmg > 10.0 and is_on_floor() and not in_water and rest == "" and deck == null and not climbing:
		settle("lie", global_position)


func save() -> Dictionary:
	var out := {"p": G.arr(global_position), "yaw": yaw, "pitch": pitch, "health": health, "food": food, "thirst": thirst, "energy": energy, "fresh": fresh, "rested": rested, "warmth": warmth, "ill": ill, "home": null if home == Vector3.INF else G.arr(home), "bag": bag.save()}
	if _berth_lives():
		var i: int = G.game.hulls().find(_home_ship as Vehicle)
		if i >= 0:
			out.home_on = [i, G.arr(_home_at), G.arr((_home_ship as Vehicle).global_transform * _home_at)]
	return out


func restore(d: Dictionary) -> void:
	global_position = G.vec(d.p)
	yaw = d.yaw
	pitch = d.pitch
	health = maxf(5.0, d.health)
	food = d.food
	thirst = d.thirst
	energy = d.energy
	fresh = float(d.get("fresh", 100.0))
	rested = float(d.get("rested", 0.0))
	_sleepy = 1 if fresh < 45.0 else 0
	warmth = d.warmth
	ill = d.ill
	home = Vector3.INF if d.home == null else G.vec(d.home)
	var on: Array = d.get("home_on", [])
	if home != Vector3.INF and not on.is_empty():
		_home_at = G.vec(on[1])
		_home_ship = G.game.host_of(int(on[0]), _home_at, G.vec(on[2]))
		_home_for = home if _home_ship != null else Vector3.INF
	bag.restore(d.bag)
