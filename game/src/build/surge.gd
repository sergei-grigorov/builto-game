class_name Surge
extends RefCounted
## Волна в открытые пушечные люки. Пока нижняя кромка люка над водой, он сух; высокая волна у борта встаёт ещё выше и хлещет
## внутрь, а качка опускает борт ей навстречу. Закрытая крышка воду не пускает. У своего борта вода уходит тем же путём назад.

const RISE := 1.0  # на столько гребень у борта выше, чем в открытом море: отражённая от стенки волна встаёт вдвое
const SPILL := 1.1  # водослив: м3/с с метра ширины при метре напора, пушка занимает часть проёма

var _list: Array = []  # открытые люки: [нижняя кромка, наружу, ширина, высота] в осях судна и место вдоль киля
var _wait := 0.0
var _say := 0.0
var _wash := 0.0
var rate := 0.0  # сколько хлещет сейчас, м3/с


func flow(v: Vehicle, dt: float) -> void:
	_wait -= dt
	_say -= dt
	_wash -= dt
	if _wait <= 0.0:
		_wait = 0.6
		_survey(v)
	rate = 0.0
	if _list.is_empty() or v.bilge.rooms.is_empty():
		return
	var t := v.global_transform
	var worst := 0.0
	var where := Vector3.ZERO
	for q: Array in _list:
		var p := t * (q[0] as Vector3)
		var l := G.water.level(p)
		if l < -900.0:
			continue
		var calm := G.world.water_level(p.x, p.z)
		var out := t.basis * (q[1] as Vector3)
		# Борт валится на волну - она поднимается по нему ещё выше.
		var meet := maxf(0.0, (v.linear_velocity + v.angular_velocity.cross(p - t * v.center_of_mass)).dot(out))
		# Рябь и свежая погода люкам не страшны, захлёстывает большая волна.
		var top := calm + ((l - calm) * (1.0 + RISE if l > calm else 1.0) + meet * meet / 19.6) * smoothstep(0.30, 0.60, G.water.amp)
		var r := v.bilge.room_at(q[4])
		var inner: float = r.level
		if top > p.y and top > inner and float(r.water) < float(r.room):
			var h := minf(top - maxf(p.y, inner), float(q[3]))
			var k := SPILL * float(q[2]) * h * sqrt(h)
			r.water += k * dt
			rate += k
			if k > worst:
				worst = k
				where = p
		elif inner > p.y and inner > l:
			var h := minf(inner - maxf(p.y, l), float(q[3]))
			r.water = maxf(0.0, float(r.water) - SPILL * float(q[2]) * h * sqrt(h) * dt)
	if worst > 0.004:
		_tell(v, where, worst)


func _survey(v: Vehicle) -> void:
	_list.clear()
	var keel := v.bilge.keel_piece
	if v._len < Dinghy.SHORT or not v.bilge.keel or keel == null or v.folk != "":  # чужая команда задраивает их сама
		return
	var side := keel.xf.basis.z.normalized()
	for p in Battery.open_ports(v):
		var e: Array = p.data.get("e", [])
		if e.size() < 6:
			continue
		var lo := Vector3(0, INF, 0)
		var hi := -INF
		var c := Vector3.ZERO
		var pts := []
		for i in range(0, e.size() - 2, 3):
			var o := p.xf * Vector3(e[i], e[i + 1], e[i + 2])
			pts.append(o)
			c += o * 3.0 / e.size()
			lo.y = minf(lo.y, o.y)
			hi = maxf(hi, o.y)
		var wide := 0.0
		for a: Vector3 in pts:
			for b: Vector3 in pts:
				wide = maxf(wide, G.flat(a - b).length())
		var at := keel.xf.affine_inverse() * c
		_list.append([Vector3(c.x, lo.y, c.z), side * signf(at.z), clampf(wide, 0.3, 0.9), clampf(hi - lo.y, 0.2, 0.8), at.x])


func _tell(v: Vehicle, at: Vector3, k: float) -> void:
	var near := at.distance_to(G.player.global_position)
	if near < 45.0 and _wash <= 0.0:
		_wash = 0.5
		Fx.splash(at, clampf(k * 6.0, 0.4, 1.4))
		G.snd.any("splash", 3, at, clampf(-14.0 + k * 40.0, -14.0, -2.0))
	if _say > 0.0 or G.player.deck != v and G.player.vehicle != v:
		return
	_say = 25.0
	var s := G.folk.squad
	var who := s.mates.filter(func(m: Dictionary) -> bool: return s.vessel == v and s.person(m) != null)
	G.say(Lang.t("%s: волна хлещет в открытые люки, прикажи их задраить") % who[0].name if not who.is_empty() else Lang.t("Волна хлещет в открытые пушечные люки. Задрай их"), "bad")
