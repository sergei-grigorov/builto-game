class_name Angler
extends Node3D
## Рыбалка: заброс, ожидание, поклёвка, подсечка и борьба.

var state := ""  # "", fly, wait, bite, fight
var _float: MeshInstance3D
var _line: MeshInstance3D
var _pos := Vector3.ZERO
var _vel := Vector3.ZERO
var _t := 0.0
var _kind := "fish_perch"
var _tension := 0.0
var _far := 0.0
var _pull := false


func _ready() -> void:
	top_level = true
	_line = MeshInstance3D.new()
	_line.mesh = ImmediateMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.92, 0.92, 0.88)
	_line.material_override = m
	Shade.cast(_line, false)
	add_child(_line)


func busy() -> bool:
	return state != ""


func cast() -> void:
	var p := G.player
	state = "fly"
	if _float == null:
		_float = G.model("float", self, false)
	_float.visible = true
	_pos = p.eye() + p.look() * 0.8
	_vel = p.look() * 11.0 + Vector3(0, 3.0, 0)
	G.snd.ui("swing", -4.0)


func stop() -> void:
	state = ""
	if _float:
		_float.visible = false
	(_line.mesh as ImmediateMesh).clear_surfaces()


func options(a: Acts) -> void:
	match state:
		"wait":
			a.label = Lang.t("Жди поклёвки")
			a.list.append(Acts.act(Lang.t("Смотать"), "rod", "", 0.0, stop))
		"bite":
			a.label = Lang.t("Клюёт!")
			a.list.append(Acts.act(Lang.t("Подсекай!"), "rod", "cast", 0.25, hook))
		"fight":
			a.label = Lang.t("Тяни, но не порви леску")
			a.bar = _tension
			var q := Acts.act(Lang.t("Тянуть"), _kind, "", 0.0, func() -> void: _pull = true)
			q.pull = false
			a.list.append(q)
			_pull = a.held
	if a.hand_kind() != "rod":
		stop()


func let_go() -> void:
	_pull = false


func hook() -> void:
	if state != "bite":
		return
	state = "fight"
	_tension = 0.35
	_far = _pos.distance_to(G.player.global_position)
	G.snd.at("splash2", _pos)


func _process(dt: float) -> void:
	if state == "":
		return
	var p := G.player
	match state:
		"fly":
			_vel.y -= 9.8 * dt
			_pos += _vel * dt
			var l := G.water.level(_pos)
			if l > -900.0 and _pos.y <= l and G.water.covers(_pos - Vector3(0, 0.1, 0)):
				state = "wait"
				_t = _bite_time()
				Fx.splash(_pos, 0.3)
			elif _pos.y < G.world.surface(_pos.x, _pos.z, _pos.y + 1.0):
				stop()
				G.say(Lang.t("Нужно забросить в воду"))
				return
		"wait", "bite":
			_pos.y = G.water.level(_pos) + sin(Time.get_ticks_msec() * 0.003) * 0.015
			_t -= dt
			if state == "bite":
				_pos.y -= 0.12 + 0.06 * sin(Time.get_ticks_msec() * 0.03)
				if _t < 0.0:
					state = "wait"
					_t = _bite_time()
					G.say(Lang.t("Сорвалась: подсекай быстрее"))
			elif _t < 0.0:
				state = "bite"
				_t = 1.5
				_kind = _what()
				G.snd.at("splash1", _pos, -2.0)
				G.snd.ui("ui_ok", -10.0)
			elif _t < 1.2 and fmod(_t, 0.5) < 0.1:
				_pos.y -= 0.05
		"fight":
			_pull = G.player.acts.held
			var fight := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.0023)
			var big := float(Items.get_def(_kind).w) / 1.6
			if _pull:
				_tension += dt * (0.34 + fight * 0.5 * (0.5 + big))
				_far -= dt * (3.4 - fight * 1.6)
			else:
				_tension -= dt * 0.75
				_far += dt * fight * 0.9
			var d := (_pos - p.global_position) * Vector3(1, 0, 1)
			var q := p.global_position + d.normalized() * _far
			_pos = Vector3(q.x + sin(Time.get_ticks_msec() * 0.004) * 0.5, _pos.y, q.z)
			var l := G.water.level(_pos)
			_pos.y = l - 0.05 if l > -900.0 else p.global_position.y + 0.4
			if G.rng.randf() < dt * 3.0:
				Fx.splash(_pos, 0.35)
			if _tension >= 1.0:
				G.say(Lang.t("Леска лопнула"), "bad")
				G.snd.ui("ui_no")
				p.bag.wear_hand(6.0)
				stop()
				return
			if _tension < -0.35:
				G.say(Lang.t("Сорвалась: ослабил леску"))
				stop()
				return
			if _far < 2.0:
				p.bag.gain({"id": _kind, "n": 1}, p.global_position)
				p.bag.wear_hand()
				G.say(Lang.t("Поймал: ") + Lang.low(Items.title(_kind)), "ok")
				G.snd.ui("ui_ok")
				G.hud.tips.did("fish")
				stop()
				return
	if p.global_position.distance_to(_pos) > 32.0:
		stop()
		return
	_float.global_position = _pos
	var im := _line.mesh as ImmediateMesh
	im.clear_surfaces()
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	var a := p.camera.global_transform * Vector3(0.12, 0.16, -0.75)
	for i in 13:
		var t := i / 12.0
		var sag := 0.0 if state == "fight" else 1.0
		im.surface_add_vertex(a.lerp(_pos, t) - Vector3(0, sin(t * PI) * 0.45 * sag, 0))
	im.surface_end()


func _bite_time() -> float:
	var h := G.sky.hour()
	var k := 0.6 if h < 8.0 and h > 4.5 or h > 18.0 and h < 21.5 else 1.0
	return G.rng.randf_range(5.0, 17.0) * k * (0.7 if G.sky.rain > 0.2 else 1.0)


func _what() -> String:
	var b := G.world.biome(_pos.x, _pos.z)
	if G.water.is_sea(_pos):
		return "fish_tropic" if G.sky.temperature(_pos) > 25.0 and G.rng.randf() < 0.6 else "fish_cod"
	if b in [4, 5, 9] and G.rng.randf() < 0.6:
		return "fish_salmon"
	return "fish_perch" if G.rng.randf() < 0.8 else "fish_salmon"
