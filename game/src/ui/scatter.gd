class_name Scatter
## Малые действия - круглые кнопки россыпью вокруг больших. Гнёзда постоянные: действие занимает своё и держится его, пока оно есть,
## поэтому кнопки не перепрыгивают. Чем важнее действие, тем ближе гнездо к большому пальцу. Не поместились в первое кольцо -
## последняя кнопка с тремя точками раскрывает второе.

const R := 31.0  # рисунок
const TOUCH := 42.0  # палец попадает и чуть мимо
const RING := 6  # гнёзд в первом кольце, последнее отдаёт место кнопке «ещё»
const OPEN := 4.0  # сколько второе кольцо стоит раскрытым, с
const FONT := 12
const LINE := 13.0  # шаг строк подписи
## Места от центра главной кнопки: столбцами слева от больших в шахматном порядке и двумя гнёздами у правого края.
const NESTS: Array[Vector2] = [Vector2(-140, -198), Vector2(108, -160), Vector2(-238, -156), Vector2(-140, -299), Vector2(108, -314), Vector2(-238, -257),
	Vector2(-140, -400), Vector2(-238, -358), Vector2(-336, -198), Vector2(-336, -299), Vector2(-336, -400), Vector2(-238, -459)]

var pad: Pad
var open := 0.0  # сколько ещё стоит второе кольцо
var at: Dictionary = {}  # гнездо -> {i - место в Acts.face, key, a - действие, k - рост 0..1, go - уходит, new - до какого времени новая}
static var _tags: Dictionary = {}  # подпись -> [строки, размер]


func _init(p: Pad) -> void:
	pad = p


func place(n: int) -> Vector2:
	return pad.main_at() + NESTS[n]


## Сколько места подписи по ширине: у правого края меньше.
func _room(n: int) -> float:
	return minf(100.0, 2.0 * (pad.size.x - pad._safe.z - place(n).x - 2.0))


## Опознаёт действие, пока оно в списке: у настроек подпись меняется вместе с состоянием, а кнопка та же.
static func key(a: Dictionary) -> String:
	return str(a.ic).get_slice(":", 0) if a.get("knob", false) else str(a.n)


func step(dt: float) -> void:
	open = maxf(0.0, open - dt)
	var face := G.player.acts.face
	var count := maxi(0, face.size() - Rank.BIG)
	if count <= RING:
		open = 0.0
	var many := count > RING
	var show := count if not many else count if open > 0.0 else RING - 1
	show = mini(show, NESTS.size() - (1 if many else 0))
	var near := RING - (1 if many else 0)  # сколько действий садится в первое кольцо
	var want := {}
	for j in show:
		var a := pad.spot(Rank.BIG + j)
		if not a.is_empty():
			want[key(a) if not want.has(key(a)) else str(a.n)] = [Rank.BIG + j, a, j]
	if many:
		want["..."] = [-1, {"n": "", "ic": "@more"}, RING - 1]
	# Кто уже сидит - остаётся, если гнездо по-прежнему его кольца.
	var taken := {}
	for n: int in at.keys():
		var e: Dictionary = at[n]
		if not e.go and want.has(e.key) and (n < near) == (int(want[e.key][2]) < near) and (e.key == "...") == (many and n == RING - 1):
			e.i = want[e.key][0]
			e.a = want[e.key][1]
			taken[n] = true
			want.erase(e.key)
		elif not e.go:
			e.go = true
	for k: String in want:
		var q: Array = want[k]
		var from := 0 if int(q[2]) < near else RING
		var spots: Array = [RING - 1] if k == "..." else range(from, near if from == 0 else NESTS.size())
		for n: int in spots:
			if taken.has(n):
				continue
			taken[n] = true
			var was: bool = at.has(n)
			at[n] = {"i": q[0], "key": k, "a": q[1], "k": at[n].k if was else 0.0, "go": false, "new": Time.get_ticks_msec() + (250 if was else 0)}
			break
	for n: int in at.keys():
		var e: Dictionary = at[n]
		e.k = move_toward(e.k, 0.0 if e.go else 1.0, dt * 10.0)
		if e.go and e.k <= 0.0:
			at.erase(n)


## Что под пальцем: «act5», «more» или пусто. Между соседними гнёздами решает ближний центр.
func what(p: Vector2) -> String:
	var best := ""
	var near := TOUCH
	for n: int in at:
		var e: Dictionary = at[n]
		var d := p.distance_to(place(n))
		if not e.go and d < near:
			near = d
			best = "more" if e.key == "..." else "act%d" % int(e.i)
	return best


## Действие с этим местом только что заняло чужое гнездо: палец мог лететь к прежнему.
func sudden(i: int) -> bool:
	for n: int in at:
		if int(at[n].i) == i and not at[n].go:
			return Time.get_ticks_msec() < int(at[n].new)
	return false


func toggle() -> void:
	open = 0.0 if open > 0.0 else OPEN


## Одно-два слова под кружком: у настройки - её состояние, у дела - само дело без подробностей. [строки, размер].
static func tag(a: Dictionary, room: float) -> Array:
	var id := "%s|%d|%d" % [a.n, int(room), int(a.get("knob", false))]
	if _tags.has(id):
		return _tags[id]
	if _tags.size() > 400:
		_tags.clear()
	var f := Kit.font()
	var s: String = a.n
	if s.contains(":"):
		var head := s.get_slice(":", 0).strip_edges()
		var tail := s.substr(s.find(":") + 1).strip_edges()
		s = head if not a.get("knob", false) or tail == "" else tail if tail.length() > 4 and not tail.left(1).is_valid_int() else s
		s = Lang.up(s)
	s = s.trim_suffix("...").get_slice(" (", 0).strip_edges()
	var lines: Array[String] = []
	var wide := 0.0
	for w in s.split(" ", false):
		var next: String = w if lines.is_empty() else lines[-1] + " " + w
		if lines.is_empty() or f.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT).x > room:
			if lines.size() == 2:
				break
			lines.append(w)
		else:
			lines[-1] = next
	# Обрезок фразы не кончается предлогом.
	while lines.size() == 2 and lines[1].length() < 3 and not lines[1].is_valid_int():
		lines.pop_back()
	var sz := FONT
	for l in lines:
		wide = maxf(wide, f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT).x)
	if wide > room:
		sz = maxi(8, int(FONT * room / wide))
	_tags[id] = [lines, sz]
	return _tags[id]


## Место подписи: под кружком, по центру гнезда.
func tag_rect(n: int) -> Rect2:
	var t := tag(at[n].a, _room(n))
	var w := 0.0
	for l: String in t[0]:
		w = maxf(w, Kit.font().get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, t[1]).x)
	return Rect2(place(n).x - w * 0.5, place(n).y + R + 2.0, w, LINE * (t[0] as Array).size()) if w > 0.0 else Rect2(place(n), Vector2.ZERO)


func seen() -> Array:
	var q := []
	for n: int in at:
		var e: Dictionary = at[n]
		q.append([n, e.a.n, e.a.ic, e.a.has("off"), snappedf(e.k, 0.05), pad._hold.has("act%d" % int(e.i)) or e.key == "..." and open > 0.0])
	return q


func draw(c: CanvasItem) -> void:
	for n: int in at:
		var e: Dictionary = at[n]
		var p := place(n)
		var on: bool = pad._hold.has("act%d" % int(e.i)) and not e.go or e.key == "..." and open > 0.0
		var k := smoothstep(0.0, 1.0, float(e.k)) * (0.93 if on else 1.0)
		if k < 0.05:
			continue
		var fade: float = 0.5 if e.a.has("off") else 1.0
		Kit.put(c, "round_on" if on else "round", p, R * k / 92.0, Color(1, 1, 1, 0.97 if fade == 1.0 else 0.62))
		Kit.icon(c, e.a.ic, p + Vector2(0, -1), 36.0 * k, Color(Kit.BROWN, fade), fade)
		if e.go or float(e.k) < 0.6:
			continue
		var t := tag(e.a, _room(n))
		var y := p.y + R + 2.0 + LINE - 3.0
		for l: String in t[0]:
			var w := Kit.font().get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, t[1]).x
			c.draw_string_outline(Kit.font(), Vector2(p.x - w * 0.5, y), l, HORIZONTAL_ALIGNMENT_LEFT, -1, t[1], 5, Color(0.10, 0.05, 0.02, 0.62 * fade))
			c.draw_string(Kit.font(), Vector2(p.x - w * 0.5, y), l, HORIZONTAL_ALIGNMENT_LEFT, -1, t[1], Color(Kit.IV, fade))
			y += LINE
