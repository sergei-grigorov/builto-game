class_name Fire
extends StaticBody3D
## Один огонь: дрова, жар, то, что на нём готовится. Обложи камнем - станет печью.

var kind := "pile"  # pile - просто дрова, hearth - очаг из камней, stove - печь с трубой
var on := ""  # spit, tripod
var lit := false
var fuel := 0.0  # секунды
var hot := 0.0  # жар топлива, если уголь
var temp := 20.0
var closed := 0.0  # насколько обложен 0..1
var coals := 0.0  # секунды, сколько ещё тлеют угли
var flue := 0.0  # очаг под кожухом: дым выходит над крышей на этой высоте
var lot := false  # очаг городского дома: пока рядом никого, его нет, и в запись он не идёт
var folk := false  # деревенская печь: топят сами
var camp := false  # развёл повар отряда: уйдёт вместе с лагерем
var heat := 0.0  # разгорание от трения
var blow := 0.0
var ash := 0  # зола на дне, выгребают руками
var _soak := 0.0  # секунды под грозой
var slots: Array[Dictionary] = []  # {st, p, over, bad}
var pot: Dictionary = {}  # {water, ing, p, ready}
var _nodes: Array[Node3D] = []
var _flame: MeshInstance3D
var _light: Glow
var _smoke: CPUParticles3D
var _hum: AudioStreamPlayer3D
var _wood: MeshInstance3D
var _more: Array[MeshInstance3D] = []  # поленья, подкинутые сверху
var _embers: MeshInstance3D
var _ember_mat: StandardMaterial3D
var _ash: MeshInstance3D
var _look: Array[MeshInstance3D] = []
var hole: Dictionary = {}  # проём в стене, в который вставлена печь
var _pipe: MeshInstance3D
var _pipe_h := 0.0
var _pipe_to := 0.0
var _collar := 0.0
var _healed := false
var _tick := 0.0
var _slow := 0.0
var _gap := 0.25  # с какого запаса пошёл отсчёт _tick
var _even := false  # первый обход уже был
const SOAK := 75.0  # столько открытый огонь держится под грозой
var made := ""  # из чего сложена, если печь бывает разной
var host: Vehicle = null  # плот или лодка, на которой стоит огонь
var _seat := Transform3D.IDENTITY


func _init() -> void:
	collision_layer = G.LAYER_BUILD
	collision_mask = 0
	set_meta("fire", true)
	var cs := CollisionShape3D.new()
	var c := CylinderShape3D.new()
	c.radius = 0.46
	c.height = 0.34
	cs.shape = c
	cs.position.y = 0.17
	add_child(cs)


## Встать на судно и ехать с ним; null - остаться на месте.
func ride(v: Vehicle) -> void:
	if is_instance_valid(host):
		host.remove_collision_exception_with(self)
	host = v
	set_physics_process(v != null)
	if v:
		v.add_collision_exception_with(self)
		_seat = (v.global_transform.affine_inverse() * global_transform).orthonormalized()


func _physics_process(_dt: float) -> void:
	if host == null:
		set_physics_process(false)
		return
	if not is_instance_valid(host) or host.lost:
		host = null
		G.fires.drop(self)
		return
	global_transform = host.global_transform * _seat
	if lit and Engine.get_physics_frames() % 30 == 0 and G.water.level(global_position) > global_position.y + 0.12:
		put_out()


## Печь с топкой и трубой, а не открытый огонь.
func boxed() -> bool:
	return kind == "stove" or Oven.built(kind)


## Где труба выходит из печи. В проёме она идёт снаружи, вдоль стены.
func _flue() -> Vector3:
	var d := Oven.of(kind)
	var body: Vector3 = d.body
	var at: Vector2 = d.pipe
	return Vector3(at.x, body.y, at.y if hole.is_empty() else body.z * 0.5 - 0.15)


func _draw_pipe() -> void:
	if _pipe == null:
		_pipe = MeshInstance3D.new()
		_pipe.material_override = G.mat("solid")
		Shade.cast(_pipe, true)
		add_child(_pipe)
	_pipe.position = _flue() - Vector3(0, 0.03, 0)
	_pipe.mesh = Oven.pipe(_pipe_h, 0.30, _collar)
	if _smoke:
		_smoke.position = _flue() + Vector3(0, _pipe_h + 0.1, 0)


func rebuild() -> void:
	for n in _nodes:
		n.queue_free()
	_nodes.clear()
	if kind != "pile":
		_nodes.append(G.model("f_" + kind, self))
	if kind == "stove":
		# Печь - это куб с топкой, а не низкая кладка.
		var box := BoxShape3D.new()
		box.size = Vector3(0.98, 0.94, 0.98)
		var cs := get_child(0) as CollisionShape3D
		cs.shape = box
		cs.position.y = 0.47
	if Oven.built(kind):
		var body: Vector3 = Oven.of(kind).body
		var box := BoxShape3D.new()
		box.size = body
		var cs := get_child(0) as CollisionShape3D
		cs.shape = box
		cs.position.y = body.y * 0.5
		_draw_pipe()
		if not hole.is_empty():
			var p := MeshInstance3D.new()
			p.mesh = Oven.patch(body, hole)
			p.material_override = G.mat("solid")
			Shade.cast(p, true)
			add_child(p)
			_nodes.append(p)
	_wood = G.model("f_fire_wood", self)
	_nodes.append(_wood)
	_more.clear()
	for i in 2:
		var m := G.model("f_fire_more", self)
		m.position.y = 0.05 + i * 0.11
		m.rotation.y = i * 0.7
		_more.append(m)
		_nodes.append(m)
	_ash = G.model("ash", self)
	_nodes.append(_ash)
	_embers = MeshInstance3D.new()
	_embers.mesh = G.mesh("f_coals")
	_ember_mat = StandardMaterial3D.new()
	_ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_embers.material_override = _ember_mat
	Shade.cast(_embers, false)
	add_child(_embers)
	_nodes.append(_embers)
	var mouth := Vector3(0, 0.13, -0.40) if kind == "stove" else Oven.of(kind).get("fire", Vector3.ZERO) as Vector3
	if boxed():
		# Огонь внутри топки: видно в проёме.
		for m: Node3D in [_wood, _embers, _ash]:
			m.scale = Vector3.ONE * 0.42
			m.position = mouth
	# Дрова, угли и зола мельче самой печи: издали в топке их не разобрать, а в городе очагов десятки.
	if boxed():
		for m: GeometryInstance3D in [_wood, _ash, _embers] + _more:
			Shaped.ranged(m, 0.0, 22.0)
	if on != "":
		_nodes.append(G.model("f_" + on, self))
	_flame = G.model("flame", self, false)
	_flame.position = Vector3(0, 0.06, 0) if not boxed() else mouth + Vector3(0, 0.01, -0.02)
	_flame.visible = lit
	_nodes.append(_flame)
	# Дома дальше сотни метров спят, а очаги деревни рисовались до самого горизонта. Ближе нельзя: по этой же дальности судит и снимок теней.
	for m: Node in _nodes:
		if m is GeometryInstance3D and m != _flame and (m as GeometryInstance3D).visibility_range_end == 0.0:
			Shaped.ranged(m, 0.0, 190.0)
	_draw_slots()
	_draw_wood()


## Дрова на виду: чем больше подкинули, тем выше куча; прогорают - оседает, снизу проступают угли.
func _draw_wood() -> void:
	var k := clampf(fuel / 420.0, 0.0, 1.0)
	var stove := boxed()
	_wood.visible = fuel > 0.0
	if not stove:
		_wood.scale = Vector3(lerpf(0.78, 1.0, k), lerpf(0.45, 1.0, k), lerpf(0.78, 1.0, k))
	for i in 2:
		_more[i].visible = not stove and fuel > 420.0 + 420.0 * i
	_embers.visible = coals > 0.0
	_ash.visible = ash > 0 and coals <= 0.0
	if ash > 0 and not stove:
		_ash.scale = Vector3(1.0, 0.55, 1.0) * lerpf(1.1, 1.6, clampf((ash - 1) / 4.0, 0.0, 1.0))
	if coals > 0.0:
		# Жар сходит от рыжего к тёмно-красному, потом остаётся серая зола.
		var hot_k := clampf(coals / 240.0, 0.0, 1.0)
		var c := Color("4a4244").lerp(Color("b8301a"), clampf(hot_k * 2.5, 0.0, 1.0)).lerp(Color("ff8a2c"), clampf(hot_k * 2.0 - 0.9, 0.0, 1.0))
		_ember_mat.albedo_color = c * (0.92 + 0.08 * sin(Time.get_ticks_msec() * 0.004))
		if not stove:
			_embers.scale = Vector3.ONE * lerpf(0.75, 1.25, clampf(coals / 500.0, 0.0, 1.0))


func _draw_slots() -> void:
	for m in _look:
		m.queue_free()
	_look.clear()
	if is_instance_valid(_beast):
		_beast.queue_free()
	_beast = null
	var spit := on == "spit"
	for i in slots.size():
		if slots[i].st.has("kind"):
			_draw_beast(slots[i].st)
			continue
		var m := G.item_model(slots[i].st, self)
		var a := m.mesh.get_aabb()
		if spit and i < 4:
			# Висит на верёвочке под перекладиной, выше языков пламени.
			var x := -0.42 + i * 0.28
			m.position = Vector3(x, 0.93 - a.end.z * 0.8, 0)
			m.rotation = Vector3(PI * 0.5, 0, 0)
			m.scale *= 0.8
			var t := MeshInstance3D.new()
			t.mesh = _string()
			t.position = Vector3(x, 1.035, 0)
			Shade.cast(t, false)
			add_child(t)
			_look.append(t)
		elif boxed():
			var y := 0.96 if kind == "stove" else (Oven.of(kind).body as Vector3).y + 0.04
			m.position = Vector3(-0.30 + (i % 2) * 0.34, y, -0.24 + (i / 2) * 0.30)
			m.rotation.y = i * 1.7
		else:
			var an := i * 1.7 + 0.5
			m.position = Vector3(cos(an) * 0.24, 0.20, sin(an) * 0.24)
			m.rotation.y = an
			m.scale *= 0.75 if a.size.length() > 0.2 else 1.0
		_look.append(m)


const BAR := 1.15  # высота перекладины вертела, см. tools/art/items.py
var _beast: Node3D


## Туша на вертеле: насажена вдоль, медленно поворачивается, по мере еды худеет.
func _draw_beast(st: Dictionary) -> void:
	var left := float(st.meat) / maxf(1.0, float(Remains.full(st.kind)))
	_beast = Creature.prop(st.kind, true, left)
	add_child(_beast)
	var m: Dictionary = G.meta.animals[st.kind]
	var k := minf(1.0, 0.98 / float(m.len)) * float(st.get("grown", 1.0))
	_beast.scale = Vector3.ONE * k
	_beast.position = Vector3(0, BAR, 0)
	var sk := _beast.get_child(0) as Node3D
	sk.position = -Creature.trunk(st.kind)  # палка проходит сквозь середину туловища
	_beast.rotation = Vector3(0, PI * 0.5, 0)
	if st.id == "roast":
		(sk as Limbs).mi.set_instance_shader_parameter("tint", Color(0.62, 0.36, 0.20))


static var _thread: CylinderMesh


static func _string() -> CylinderMesh:
	if _thread == null:
		_thread = CylinderMesh.new()
		_thread.top_radius = 0.007
		_thread.bottom_radius = 0.007
		_thread.height = 0.23
		_thread.radial_segments = 5
		_thread.rings = 0
		_thread.material = Fx._flat(Color("cdb681"))
	return _thread


## Видимая кладка: [[грани, где]]. Камни очага и труба печурки торчат из тела, а смотрят и на них.
func look() -> Array:
	var m: MeshInstance3D = _nodes[0] if kind != "pile" and not _nodes.is_empty() else null
	return [[Sight.faces(m.mesh), m.global_transform]] if m else []


func capacity() -> int:
	return 6 if on == "spit" else int(Oven.of(kind).slots) if boxed() else 3


func add_fuel(st_id: String) -> void:
	var d: Dictionary = Items.get_def(st_id)
	fuel += float(d.fuel)
	hot = maxf(hot, float(d.get("hot", 0.0)))
	if d.get("tinder", false) and not lit:
		heat = minf(heat + 0.12, 0.6)
	if _wood:
		_draw_wood()
	if coals > 20.0 and not lit:
		ignite()  # на живых углях дрова занимаются сами
	if lit:
		G.snd.at("spark", global_position, -4.0)
		Fx.burst(global_position + Vector3(0, 0.4, 0), Color("ffb040"), 8, 1.8, 0.02, 1.6)


func ignite() -> bool:
	if fuel <= 0.0 or lit:
		return false
	lit = true
	heat = 0.0
	temp = 200.0
	_flame.visible = true
	G.snd.at("ignite", global_position)
	return true


func put_out() -> void:
	lit = false
	_flame.visible = false
	G.snd.at("hiss", global_position, -4.0)


## Залили или засыпали: угли гаснут сразу, пар столбом, остаются головешки и зола. Разжечь можно снова.
func quench() -> void:
	if not lit and coals <= 0.0:
		return
	ash = mini(ash + 1, 6)
	put_out()
	coals = 0.0
	temp = minf(temp, 60.0)
	_draw_wood()
	for i in 3:
		Fx.dust(global_position + Vector3(0, 0.35 + i * 0.35, 0), 1.0 + 0.25 * i, Color("e6e4e0"))


func _process(dt: float) -> void:
	if is_instance_valid(_beast) and temp > 80.0:
		(_beast as Node3D).rotate_object_local(Vector3.FORWARD, dt * 0.35)
	_tick -= dt
	if _tick > 0.0:
		return
	var since := Laps.open()
	var step := _gap - _tick
	# Очаги деревни загораются в один миг: с одинаковым шагом они и дальше считали бы все в одном кадре.
	_gap = 0.25 if _even else 0.05 + randf() * 0.2
	_tick = _gap
	var near := G.player.global_position.distance_to(global_position) < 48.0
	_slow -= step
	if _slow < 0.0:
		_slow = 3.0 if _even else 0.5 + randf() * 2.5
		_survey()
	_even = true
	blow = maxf(0.0, blow - step * 0.25)
	if not lit and coals > 0.0:
		# Угли: жара меньше, зато ровный. Под дождём гаснут быстро.
		coals -= step * (1.0 + 2.0 * _wet())
		temp = move_toward(temp, 180.0 + 200.0 * clampf(coals / 240.0, 0.0, 1.0) + blow * 120.0, step * 22.0)
		if coals <= 0.0:
			coals = 0.0
			ash = mini(ash + 1, 6)
			_draw_wood()
	elif not lit:
		temp = move_toward(temp, 20.0, step * 14.0)
		if heat > 0.0:
			heat = maxf(0.0, heat - step * 0.05)
	else:
		fuel -= step * (1.0 + closed * 0.25 + blow + 0.6 * _wet())
		coals = minf(coals + step * 0.8 * float(Oven.of(kind).get("keep", 1.0)), 420.0 * float(Oven.of(kind).get("keep", 1.0)))
		var base := 620.0
		var top := maxf(hot, 1000.0) if hot > 0.0 else 1000.0
		if hot > 0.0:
			base = 780.0
		var goal := lerpf(base, top, closed) + blow * 160.0 + float(Oven.of(kind).get("hot", 0.0))
		temp = move_toward(temp, goal, step * 26.0)
		if fuel <= 0.0:
			fuel = 0.0
			hot = 0.0
			lit = false
			_flame.visible = false
	if _pipe and absf(_pipe_h - _pipe_to) > 0.02:
		# Труба сама вытягивается до крыши и выше.
		_pipe_h = move_toward(_pipe_h, _pipe_to, step * 3.0)
		_draw_pipe()
		if near and G.rng.randf() < 0.5:
			G.snd.at("place_stone", global_position + Vector3(0, _pipe_h, 0), -8.0)
	_work(step)
	if near and (lit or coals > 0.0):
		_draw_wood()
	_show(near)
	if lit and G.player.global_position.distance_to(global_position + Vector3(0, 0.2, 0)) < 0.55:
		G.player.hurt(5.0 * step, Lang.t("обожгло огнём"))
	Laps.shut(&"очаги", since)


## Прежние записи: дерево у камина успело обуглиться, хотя огонь стоит в кладке.
func _heal() -> void:
	for id in G.build.structure.near(global_position + Vector3(0, 0.4, 0), 0.6):
		var p: Build.Piece = G.build.parts.get(id)
		if p and p.data.has("char"):
			p.data.erase("char")


## Сколько на огонь льёт: 0 - сухо или под крышей, 0,6 - дождь, 1 - гроза.
func _wet() -> float:
	return G.sky.rain if G.sky.rain > 0.3 and not boxed() and G.fires._open_sky(global_position) else 0.0


func _survey() -> void:
	if flue > 0.0 and not _healed:
		_healed = true
		_heal()
	if Oven.built(kind):
		var up := Oven.reach_up(global_transform * _flue(), [get_rid()])
		_pipe_to = up[0]
		if absf(_collar - float(up[1])) > 0.05:
			_collar = up[1]
			_draw_pipe()
	if boxed():
		closed = 1.0  # тяга через трубу, жар внутри, стены не занимаются
		return
	# Насколько обложен стенками и есть ли тяга.
	var n := 0
	var open := 0
	var c := global_position + Vector3(0, 0.12, 0)
	for i in 21:
		var a := i * TAU / 8.0
		var d := Vector3(cos(a), 0.02, sin(a)) * 1.5
		var o := c
		if i >= 16:
			d = Vector3([0.0, 0.5, -0.5, 0.0, 0.0][i - 16], 1.0, [0.0, 0.0, 0.0, 0.5, -0.5][i - 16]).normalized() * 1.9
			o = c + Vector3(0, 0.3, 0)
		elif i >= 8:
			o = c + Vector3(0, 0.38, 0)
		if G.ray(o, o + d, G.LAYER_BUILD | G.LAYER_TERRAIN, [get_rid()]).is_empty():
			open += 1
		else:
			n += 1
	closed = clampf((n - 7) / 11.0, 0.0, 1.0) if open > 0 else 0.0
	if lit and open == 0:
		put_out()
		if G.player.global_position.distance_to(global_position) < 8.0:
			G.say(Lang.t("Огонь задохнулся: оставь щель для воздуха"))
	# Дождь только сбивает жар, и дрова уходят быстрее. Гасит гроза, и то не сразу.
	var wet := _wet()
	if lit and wet > 0.0:
		temp -= 70.0 * wet
	_soak = maxf(0.0, _soak + (3.0 if wet > 0.8 else -6.0))
	if lit and _soak > SOAK:
		_soak = 0.0
		put_out()
	if lit and temp > 450.0 and flue <= 0.0:  # у камина кладка и дымоход: дом от него не занимается
		for id in G.build.structure.near(global_position + Vector3(0, 0.4, 0), 0.95 if kind == "pile" else 0.35):
			var p: Build.Piece = G.build.parts.get(id)
			if p and Items.STUFF[p.stuff].burn:
				var ch: float = p.data.get("char", 0.0) + (0.12 if kind == "pile" else 0.05)
				p.data.char = ch
				if ch > 0.5 and ch < 0.63 and G.player.global_position.distance_to(global_position) < 10.0:
					G.say(Lang.t("Дерево у огня тлеет: отодвинь костёр или обложи камнем"), "bad")
				if ch > 1.0:
					G.fires.ignite_part(p, "очаг вплотную: " + kind)


func _work(dt: float) -> void:
	var redraw := false
	for i in range(slots.size() - 1, -1, -1):
		var q: Dictionary = slots[i]
		var d: Dictionary = Items.get_def(q.st.id)
		if q.has("bad") and temp > 100.0 and lit:  # на углях не сгорает
			q.over -= dt * (temp / 620.0)
			if q.over <= 0.0:
				q.st = {"id": q.bad, "n": q.st.n}
				q.erase("bad")
				q.p = 0.0
				redraw = true
				Fx.dust(global_position + Vector3(0, 0.8, 0), 0.8, Color("3a3634"))
				if G.player.global_position.distance_to(global_position) < 14.0 and not q.has("who"):
					G.say(Lang.t("Сгорело"), "bad")
				continue
		if not d.has("heat"):
			continue
		var h: Dictionary = d.heat[0]
		if not lit and (str(h.to).ends_with("burnt") or h.to == "ash"):
			continue
		if temp < float(h.at) or h.get("closed", false) and closed < 0.5:
			continue
		q.p += dt * (0.45 if not lit else 1.0) * (1.0 + clampf((temp - float(h.at)) / 1600.0, 0.0, 0.6))
		var need: float = float(h.t) * (1.0 + (int(q.st.n) - 1) * 0.22)
		if q.p >= need:
			var old: Dictionary = q.st
			q.st = {"id": h.to, "n": q.st.n}
			if h.to == "roast":
				q.st.merge({"kind": old.kind, "meat": old.meat, "full": old.meat, "kg": float(old.kg) * 0.7, "grown": old.get("grown", 1.0)})
			q.p = 0.0
			if h.has("bad"):
				q.bad = h.bad
				q.over = h.over
			redraw = true
			G.snd.at("hiss", global_position, -12.0)
			if G.player.global_position.distance_to(global_position) < 14.0 and not q.has("who"):
				G.say(Lang.t("Готово: ") + Lang.low(Items.title(h.to)), "ok")
	if not pot.is_empty() and temp > 150.0 and not pot.get("ready", false) and pot.get("water", false):
		pot.p += dt * clampf(temp / 620.0, 0.5, 1.4)
		if pot.p > 26.0 + 5.0 * (pot.ing as Array).size():
			pot.ready = true
			pot.dish = Food.dish(pot.ing)
			G.say(Lang.t("В котле готово: ") + Lang.low(Items.title(pot.dish.id)), "ok")
	if redraw:
		_draw_slots()


## Сколько осталось до готовности самого медленного, 0..1.
func progress(q: Dictionary) -> float:
	var d: Dictionary = Items.get_def(q.st.id)
	if q.has("bad"):
		return 1.0
	if not d.has("heat"):
		return 1.0
	var h: Dictionary = d.heat[0]
	return clampf(q.p / (float(h.t) * (1.0 + (int(q.st.n) - 1) * 0.22)), 0.0, 1.0)


func put(st: Dictionary) -> bool:
	if slots.size() >= capacity() or not slots.is_empty() and (st.has("kind") or slots[0].st.has("kind")):
		return false
	slots.append({"st": st, "p": 0.0})
	_redraw()
	return true


func take(i: int) -> Dictionary:
	var st: Dictionary = slots[i].st
	slots.remove_at(i)
	_redraw()
	return st


var _later := false  # еду на огне перерисуют в конце кадра


## Повар кладёт и снимает по шесть кусков разом: рисуем их один раз, а не после каждого.
func _redraw() -> void:
	if not _later:
		_later = true
		(func() -> void:
			_later = false
			_draw_slots()).call_deferred()


func _show(near: bool) -> void:
	if lit and near:
		var k := clampf(0.55 + fuel / 500.0, 0.55, 1.25) * (0.8 + temp / 1400.0)
		if boxed():
			_flame.scale = Vector3.ONE * 0.55
		else:
			# Под вертелом и котлом языки низкие: лижут снизу, а не выше еды.
			_flame.scale = Vector3(k * 1.25, minf(k * 1.25, 1.18 if on == "spit" else 0.95 if on == "tripod" else 9.0), k * 1.25)
		if _light == null:
			_light = Glow.make(self, Color(1.0, 0.68, 0.40), 8.0, 1.0, Vector3(0, 0.75, 0) if not boxed() else Vector3(0, 0.55, -0.95 if kind == "stove" else -(Oven.of(kind).body as Vector3).z * 0.5 - 0.5))
			_smoke = Fx.smoke(self, Vector3(0, flue if flue > 0.0 else 0.75, 0) if not boxed() else Vector3(0.18, 3.8, 0.20) if kind == "stove" else _flue() + Vector3(0, _pipe_h + 0.1, 0))
			_hum = AudioStreamPlayer3D.new()
			_hum.stream = G.snd.stream("loop_fire")
			(_hum.stream as AudioStreamOggVorbis).loop = true
			_hum.unit_size = 4.0
			_hum.max_distance = 22.0
			_hum.volume_db = -4.0
			_hum.bus = "World"
			add_child(_hum)
			_hum.play()
		_light.power = lerpf(1.2, 2.1, G.sky.night) * k * randf_range(0.88, 1.08) * (0.36 if boxed() else 1.0)
		_light.reach = lerpf(6.0, 12.0, G.sky.night) * (0.62 if boxed() else 1.0)
	elif _light:
		_light.queue_free()
		_light = null
		_smoke.queue_free()
		_hum.queue_free()


func save() -> Dictionary:
	return {"p": G.arr(global_position), "yaw": rotation.y, "kind": kind, "on": on, "lit": lit, "fuel": fuel, "hot": hot, "temp": temp, "slots": slots, "pot": pot, "coals": coals, "ash": ash, "folk": folk, "flue": flue, "camp": camp, "hole": _pack(), "pipe": _pipe_h, "made": made, "on_v": G.arr_seat(host if is_instance_valid(host) else null, _seat)}


func _pack() -> Dictionary:
	return {} if hole.is_empty() else {"prof": hole.prof, "up": hole.up, "thick": hole.thick}


func restore(q: Dictionary) -> void:
	hole = q.get("hole", {})
	_pipe_h = q.get("pipe", 0.0)
	_pipe_to = _pipe_h
	on = q.on
	fuel = q.fuel
	hot = q.hot
	temp = q.temp
	pot = q.pot
	coals = q.get("coals", 0.0)
	ash = int(q.get("ash", 0))
	folk = q.get("folk", false)
	flue = q.get("flue", 0.0)
	camp = q.get("camp", false)
	made = q.get("made", "")
	slots.assign(q.slots)
	lit = q.lit
	rebuild()
