class_name Fire
extends StaticBody3D
## Один огонь: дрова, жар, то, что на нём готовится. Обложи камнем - станет печью.

var kind := "pile"  # pile - просто дрова, hearth - очаг из камней
var on := ""  # spit, tripod
var lit := false
var fuel := 0.0  # секунды
var hot := 0.0  # жар топлива, если уголь
var temp := 20.0
var closed := 0.0  # насколько обложен 0..1
var heat := 0.0  # разгорание от трения
var blow := 0.0
var slots: Array[Dictionary] = []  # {st, p, over, bad}
var pot: Dictionary = {}  # {water, ing, p, ready}
var _nodes: Array[Node3D] = []
var _flame: MeshInstance3D
var _light: OmniLight3D
var _smoke: CPUParticles3D
var _hum: AudioStreamPlayer3D
var _wood: MeshInstance3D
var _look: Array[MeshInstance3D] = []
var _tick := 0.0
var _slow := 0.0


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


func rebuild() -> void:
	for n in _nodes:
		n.queue_free()
	_nodes.clear()
	if kind == "hearth":
		_nodes.append(G.model("f_hearth", self))
	_wood = G.model("f_fire_wood", self)
	_wood.visible = fuel > 0.0
	_nodes.append(_wood)
	if on != "":
		_nodes.append(G.model("f_" + on, self))
	_flame = G.model("flame", self, false)
	_flame.position.y = 0.06
	_flame.visible = lit
	_nodes.append(_flame)
	_draw_slots()


func _draw_slots() -> void:
	for m in _look:
		m.queue_free()
	_look.clear()
	var spit := on == "spit"
	for i in slots.size():
		var m := G.item_model(slots[i].st, self)
		var a := m.mesh.get_aabb()
		if spit and i < 4:
			m.position = Vector3(-0.42 + i * 0.28, 0.80 - a.end.z * 0.8, 0)
			m.rotation = Vector3(PI * 0.5, 0, 0)
			m.scale *= 0.8
		else:
			var an := i * 1.7 + 0.5
			m.position = Vector3(cos(an) * 0.24, 0.20, sin(an) * 0.24)
			m.rotation.y = an
			m.scale *= 0.75 if a.size.length() > 0.2 else 1.0
		_look.append(m)


func capacity() -> int:
	return 6 if on == "spit" else 3


func add_fuel(st_id: String) -> void:
	var d: Dictionary = Items.get_def(st_id)
	fuel += float(d.fuel)
	hot = maxf(hot, float(d.get("hot", 0.0)))
	if d.get("tinder", false) and not lit:
		heat = minf(heat + 0.12, 0.6)
	if _wood:
		_wood.visible = true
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


func _process(dt: float) -> void:
	_tick -= dt
	if _tick > 0.0:
		return
	var step := 0.25 - _tick
	_tick = 0.25
	var near := G.player.global_position.distance_to(global_position) < 48.0
	_slow -= step
	if _slow < 0.0:
		_slow = 3.0
		_survey()
	blow = maxf(0.0, blow - step * 0.25)
	if not lit:
		temp = move_toward(temp, 20.0, step * 14.0)
		if heat > 0.0:
			heat = maxf(0.0, heat - step * 0.05)
	else:
		fuel -= step * (1.0 + closed * 0.25 + blow)
		var base := 620.0
		var top := maxf(hot, 1000.0) if hot > 0.0 else 1000.0
		if hot > 0.0:
			base = 780.0
		var goal := lerpf(base, top, closed) + blow * 160.0
		temp = move_toward(temp, goal, step * 26.0)
		if fuel <= 0.0:
			fuel = 0.0
			hot = 0.0
			lit = false
			_flame.visible = false
			_wood.visible = false
			G.loose.drop({"id": "ash", "n": 1}, global_position + Vector3(0, 0.3, 0))
	_work(step)
	_show(near)
	if lit and G.player.global_position.distance_to(global_position + Vector3(0, 0.2, 0)) < 0.55:
		G.player.hurt(5.0 * step, "обожгло огнём")


func _survey() -> void:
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
			G.say("Огонь задохнулся: оставь щель для воздуха")
	if lit and G.sky.rain > 0.35 and G.fires._open_sky(global_position):
		temp -= 160.0
		if temp < 260.0 or G.sky.rain > 0.8 and G.rng.randf() < 0.4:
			put_out()
	if lit and temp > 450.0:
		for id in G.build.structure.near(global_position + Vector3(0, 0.4, 0), 0.95 if kind == "pile" else 0.35):
			var p: Build.Piece = G.build.parts.get(id)
			if p and Items.STUFF[p.stuff].burn:
				var ch: float = p.data.get("char", 0.0) + (0.12 if kind == "pile" else 0.05)
				p.data.char = ch
				if ch > 0.5 and ch < 0.63 and G.player.global_position.distance_to(global_position) < 10.0:
					G.say("Дерево у огня тлеет: отодвинь костёр или обложи камнем", "bad")
				if ch > 1.0:
					G.fires.ignite_part(p)


func _work(dt: float) -> void:
	var redraw := false
	for i in range(slots.size() - 1, -1, -1):
		var q: Dictionary = slots[i]
		var d: Dictionary = Items.get_def(q.st.id)
		if q.has("bad") and temp > 100.0:
			q.over -= dt * (temp / 620.0)
			if q.over <= 0.0:
				q.st = {"id": q.bad, "n": q.st.n}
				q.erase("bad")
				q.p = 0.0
				redraw = true
				Fx.dust(global_position + Vector3(0, 0.8, 0), 0.8, Color("3a3634"))
				if G.player.global_position.distance_to(global_position) < 14.0:
					G.say("Сгорело", "bad")
				continue
		if not d.has("heat"):
			continue
		var h: Dictionary = d.heat[0]
		if temp < float(h.at) or h.get("closed", false) and closed < 0.5:
			continue
		q.p += dt * (1.0 + clampf((temp - float(h.at)) / 1600.0, 0.0, 0.6))
		var need: float = float(h.t) * (1.0 + (int(q.st.n) - 1) * 0.22)
		if q.p >= need:
			q.st = {"id": h.to, "n": q.st.n}
			q.p = 0.0
			if h.has("bad"):
				q.bad = h.bad
				q.over = h.over
			redraw = true
			G.snd.at("hiss", global_position, -12.0)
			if G.player.global_position.distance_to(global_position) < 14.0:
				G.say("Готово: " + Items.title(h.to).to_lower(), "ok")
	if not pot.is_empty() and temp > 150.0 and not pot.get("ready", false) and pot.get("water", false):
		pot.p += dt * clampf(temp / 620.0, 0.5, 1.4)
		if pot.p > 26.0 + 5.0 * (pot.ing as Array).size():
			pot.ready = true
			pot.dish = Food.dish(pot.ing)
			G.say("В котле готово: " + Items.title(pot.dish.id).to_lower(), "ok")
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
	if slots.size() >= capacity():
		return false
	slots.append({"st": st, "p": 0.0})
	_draw_slots()
	return true


func take(i: int) -> Dictionary:
	var st: Dictionary = slots[i].st
	slots.remove_at(i)
	_draw_slots()
	return st


func _show(near: bool) -> void:
	if lit and near:
		var k := clampf(0.55 + fuel / 500.0, 0.55, 1.25) * (0.8 + temp / 1400.0)
		_flame.scale = Vector3(1, 1, 1) * k * 1.25
		if _light == null:
			_light = OmniLight3D.new()
			_light.position.y = 0.75
			_light.light_color = Color(1.0, 0.56, 0.24)
			_light.omni_attenuation = 1.2
			add_child(_light)
			_smoke = Fx.smoke(self, Vector3(0, 0.75, 0))
			_hum = AudioStreamPlayer3D.new()
			_hum.stream = G.snd.stream("loop_fire")
			(_hum.stream as AudioStreamOggVorbis).loop = true
			_hum.unit_size = 4.0
			_hum.max_distance = 22.0
			_hum.volume_db = -4.0
			_hum.bus = "World"
			add_child(_hum)
			_hum.play()
		_light.light_energy = lerpf(1.2, 2.1, G.sky.night) * k * randf_range(0.88, 1.08)
		_light.omni_range = lerpf(6.0, 12.0, G.sky.night)
	elif _light:
		_light.queue_free()
		_light = null
		_smoke.queue_free()
		_hum.queue_free()


func save() -> Dictionary:
	return {"p": G.arr(global_position), "yaw": rotation.y, "kind": kind, "on": on, "lit": lit, "fuel": fuel, "hot": hot, "temp": temp, "slots": slots, "pot": pot}


func restore(q: Dictionary) -> void:
	on = q.on
	fuel = q.fuel
	hot = q.hot
	temp = q.temp
	pot = q.pot
	slots.assign(q.slots)
	lit = q.lit
	rebuild()
