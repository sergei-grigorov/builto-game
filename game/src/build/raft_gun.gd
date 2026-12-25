class_name RaftGun
## Пушка на воде: на какое судно её можно поставить, сколько их держит плот и как отдача его толкает.

const LOGS := 5  # столько брёвен держат одну пушку
const MOST := 2
const KG := 600.0  # на плоту она весит по-настоящему: связка заметно садится
const KICK := 1500.0  # отдача, Н·с


## Почему сюда пушку не поставить. q - на что наведена. Пусто - можно.
static func refuse(q: Build.Piece) -> String:
	if q == null:
		return ""
	var v := q.v as Vehicle
	if v and v.is_raft():
		var logs := v.parts.filter(func(p: Build.Piece) -> bool: return p.data.has("raft")).size()
		var room := mini(MOST, logs / LOGS)
		if room < 1:
			return Lang.t("Связка мала: под пушку нужно брёвен %d, а здесь %d") % [LOGS, logs]
		if guns(v).size() >= room:
			return Lang.t("Больше пушек плоту не удержать: свяжи два плота вместе") if room < MOST else Lang.t("Две пушки на плот - предел: третья его утопит")
		return ""
	var s := Yard.ship_of(q)
	if (s.len() if s else v._len if v else INF) < Dinghy.SHORT:
		return Lang.t("На лодку пушку не ставят: отдача проломит борт и опрокинет её. Ставь на плот или на судно побольше")
	return ""


static func guns(v: Vehicle) -> Array[Build.Piece]:
	return v.parts.filter(func(p: Build.Piece) -> bool: return p.item == "cannon")


## Поставить на настил плота: at - место в осях плота, yaw - куда глядит ствол.
static func mount(v: Vehicle, at: Vector3, yaw: float) -> void:
	var size: Vector3 = Items.get_def("cannon").part.size
	v.attach("cannon", v.global_transform * Transform3D(Basis(Vector3.UP, yaw), at + Vector3(0, size.y * 0.5, 0)), size, {"kg": KG})


## Выстрел толкает судно назад и кренит: лёгкий плот отъезжает, корабль едва вздрагивает. f - куда ушло ядро.
static func recoil(v: Vehicle, at: Vector3, f: Vector3) -> void:
	v.sleeping = false
	v.apply_impulse(-f * KICK, (at - v.global_position) * Vector3(1, 0.4, 1))
