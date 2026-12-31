extends Control
## Живой знак студии. Музыка у него короткая, и каждое движение приходится на свой звук (см. знак студии в tools/audio/build.py):
## хлопнула пробка - выскочило солнце; струны - распускаются листья; три ноты - буквы M, a, x; аккорд - на песок падает лежак и
## вылетает Chill; ещё две ноты - Game и Studio; звякнул лёд - блики. Чужих имён тут нет, как и во всём, что зовёт launch.gd.

const PAPER := Color("eef4f7")
const SHEET := Vector2(2400, 1080)  # под такой экран рисован лист, см. tools/make_studio.gd
const MARK := Vector2(1500, 480)
const WIDE := 1380.0  # ширина знака на листе
const HIGH := 540.0  # и высота его середины
const FINE := 1.2  # точек картинки на единицу рисунка
const ROW := 1100  # ширина картинки с частями
## Части знака на рисунке tools/brand/maxchill.svg. На картинке они лежат в том же порядке, см. cells.
const PARTS: Dictionary = {
	"sun": Rect2(41, 63, 398, 398),
	"sea": Rect2(41, 63, 398, 398),
	"trunk": Rect2(247, 129, 85, 240),
	"chair": Rect2(61, 239, 212, 136),
	"M": Rect2(503, 128, 182, 169),
	"h": Rect2(1146, 120, 124, 178),
	"l0": Rect2(1336, 119, 70, 179),
	"l1": Rect2(1408, 119, 70, 179),
	"C": Rect2(996, 127, 147, 173),
	"a": Rect2(688, 173, 125, 124),
	"x": Rect2(816, 171, 127, 128),
	"i": Rect2(1278, 173, 49, 125),
	"leaf6": Rect2(251, 13, 46, 124),
	"leaf7": Rect2(214, 17, 51, 120),
	"leaf4": Rect2(257, 126, 125, 116),
	"leaf5": Rect2(138, 126, 125, 116),
	"leaf0": Rect2(257, 104, 192, 90),
	"leaf1": Rect2(71, 104, 192, 90),
	"leaf2": Rect2(257, 53, 149, 84),
	"leaf3": Rect2(114, 53, 149, 84),
	"game": Rect2(510, 326, 279, 81),
	"studio": Rect2(821, 326, 304, 82),
	"sand": Rect2(65, 331, 350, 66),
	"dot": Rect2(1278, 120, 49, 49),
	"nut0": Rect2(234, 130, 32, 32),
	"nut1": Rect2(256, 134, 32, 32),
}
## Музыка знака, с: пробка, струны, три ноты, аккорд, две ноты, лёд.
const POP := 0.10
const STRUM := 0.42
const NOTES: Array[float] = [0.74, 0.92, 1.10]
const CHORD := 1.32
const LAST: Array[float] = [1.68, 1.86]
const ICE: Array[float] = [2.32, 2.39, 2.49]
const LEAD := 0.055  # вылетают чуть раньше звука: глаз отмечает не начало, а миг, когда буква встала во весь рост

const SUN := Vector2(240, 262)
const TOP := Vector2(260, 134)  # отсюда растут листья
const ROOT := Vector2(305, 366)
const LEGS := Vector2(160, 366)
const BASE := 294.0  # строка больших букв
const LEAVES: Array[String] = ["leaf0", "leaf1", "leaf4", "leaf5", "leaf2", "leaf3", "leaf6", "leaf7"]  # от дальних к ближним, парами на струну

var clock := 0.0  # сколько знак уже живёт, с
var running := false
var player: AudioStreamPlayer  # по нему и сверяем ход: картинка не убежит от звука, как бы телефон ни задумался
var _tex: Texture2D
var _late := 0.0  # через сколько звук доходит до уха, с
var _at := Transform2D.IDENTITY
var _cell: Dictionary = {}


## Где какая часть на картинке. Одной и той же укладкой пользуются и make_studio.gd, и показ.
static func cells() -> Dictionary:
	var got := {}
	var p := Vector2i.ZERO
	var tall := 0
	for n: String in PARTS:
		var s := Vector2i(((PARTS[n] as Rect2).size * FINE).ceil())
		if p.x + s.x > ROW:
			p = Vector2i(0, p.y + tall + 2)
			tall = 0
		got[n] = Rect2i(p, s)
		p.x += s.x + 2
		tall = maxi(tall, s.y)
	return got


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cell = cells()


func _ready() -> void:
	_tex = load("res://assets/studio.png")


func begin(a: AudioStreamPlayer) -> void:
	player = a
	running = true
	_late = minf(AudioServer.get_output_latency(), 0.3)


func _process(dt: float) -> void:
	if not running:
		return
	clock += minf(dt, 0.1)
	if is_instance_valid(player) and player.playing:
		var heard := player.get_playback_position() + AudioServer.get_time_since_last_mix() - _late
		# Мелкая разница сходит плавно, а после долгого кадра знак сразу догоняет музыку.
		clock = maxf(clock, heard) if heard > clock + 0.10 else lerpf(clock, heard, 0.15)
	queue_redraw()


## Пружинка: из нуля в единицу, перелетает и успокаивается.
static func spring(x: float, stiff := 9.0, beat := 2.4) -> float:
	return 0.0 if x <= 0.0 else 1.0 - exp(-stiff * x) * cos(TAU * beat * x)


## Толчок: качнуло и отпустило.
static func shake(x: float, soft := 4.5, beat := 2.0) -> float:
	return 0.0 if x <= 0.0 else exp(-soft * x) * sin(TAU * beat * x)


static func about(c: Vector2, size_: Vector2, turn := 0.0, move := Vector2.ZERO) -> Transform2D:
	return Transform2D(turn, size_, 0.0, c + move) * Transform2D(0.0, -c)


func _part(n: String, how: Transform2D, tint := Color.WHITE) -> void:
	if absf(how.determinant()) < 0.0004:
		return
	draw_set_transform_matrix(_at * how)
	draw_texture_rect_region(_tex, PARTS[n], _cell[n], tint)


## Бублик, брызги, песок: кружок на рисунке.
func _drop(p: Vector2, r: float, c: Color) -> void:
	if r > 0.3:
		draw_set_transform_matrix(_at)
		draw_circle(p, r, c, true, -1.0, true)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	if clock < 0.02:
		return
	var t := clock
	var k := maxf(size.x / SHEET.x, size.y / SHEET.y) * WIDE / MARK.x
	var mid := size * 0.5 + Vector2(0, (HIGH - SHEET.y * 0.5) * k * MARK.x / WIDE)
	# На аккорде весь знак вздрагивает.
	var kick := 1.0 + 0.045 * shake(t - CHORD, 7.0, 3.0)
	_at = Transform2D(0.0, Vector2(k, k) * kick, 0.0, mid) * Transform2D(0.0, -MARK * 0.5)
	_shore(t)
	_palm(t)
	_chair(t)
	_words(t)
	for i in 3:
		_glint([Vector2(118, 158), Vector2(655, 140), Vector2(1442, 126)][i], t - ICE[i] + LEAD, [34.0, 30.0, 40.0][i])
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _shore(t: float) -> void:
	var s := spring(t - POP + 0.03, 9.0, 2.2) + 0.03 * shake(t - CHORD, 6.0, 2.5)
	# Пробка хлопнула - во все стороны летят брызги.
	var f := (t - POP) / 0.50
	if f > 0.0 and f < 1.0:
		for i in 14:
			var a := TAU * (i + 0.35 * (i % 3)) / 14.0
			var far := 150.0 + (150.0 + 34.0 * (i % 4)) * (1.0 - pow(1.0 - f, 3.0))
			_drop(SUN + Vector2.from_angle(a) * far + Vector2(0, 90.0 * f * f), (15.0 - 3.0 * (i % 3)) * (1.0 - f), [Color("ffb648"), Color("2aa9bd"), Color("f26a52"), Color("27b489")][i % 4])
	var big := about(SUN, Vector2(s, s))
	_part("sun", big)
	# Вода прибывает с первой волной и ещё плещется.
	var level := lerpf(462.0, 352.0, spring(t - 0.22, 6.0, 1.7)) + 5.0 * shake(t - CHORD, 3.0, 2.2)
	var r: Rect2 = PARTS.sea
	var cell := Rect2(_cell.sea)
	var cut := clampf((level - r.position.y) / r.size.y, 0.0, 1.0)
	if cut < 1.0 and s > 0.02:
		draw_set_transform_matrix(_at * big)
		draw_texture_rect_region(_tex, Rect2(r.position + Vector2(0, r.size.y * cut), Vector2(r.size.x, r.size.y * (1.0 - cut))), Rect2(cell.position + Vector2(0, cell.size.y * cut), Vector2(cell.size.x, cell.size.y * (1.0 - cut))))
		var y := level + 62.0
		var wide := 196.0 * 196.0 - (y - SUN.y) * (y - SUN.y)
		if wide > 900.0:
			wide = sqrt(wide) - 9.0
			var line := PackedVector2Array()
			for i in 41:
				var x := lerpf(-wide, wide, i / 40.0)
				line.append(Vector2(SUN.x + x, y - 9.0 * sin((x + t * 70.0) * PI / 52.0) * minf(1.0, (wide - absf(x)) / 20.0 + 0.3)))
			draw_polyline(line, Color.WHITE, 10.0, true)
			draw_circle(line[0], 5.0, Color.WHITE, true, -1.0, true)
			draw_circle(line[40], 5.0, Color.WHITE, true, -1.0, true)
	var bed := spring(t - 0.30, 9.0, 2.0)
	_part("sand", about(Vector2(240, 380), Vector2(bed, bed * (1.0 - 0.18 * shake(t - CHORD, 8.0, 3.0)))))


func _palm(t: float) -> void:
	var up := spring(t - 0.32, 8.0, 2.0)
	# Ствол пружинит от каждой ноты, на аккорде сильнее всего.
	var lean := 0.16 * shake(t - 0.36, 4.0, 1.7) + 0.045 * shake(t - CHORD, 3.0, 2.0) + 0.010 * sin(t * 2.1)
	for q in NOTES + LAST:
		lean += 0.020 * shake(t - q, 6.0, 2.6)
	var trunk := about(ROOT, Vector2(clampf(up * 1.3, 0.0, 1.0) * (2.0 - clampf(up, 0.8, 1.2)), up), lean)
	_part("trunk", trunk)
	var tip := trunk * TOP - TOP
	for i in LEAVES.size():
		var pair := i >> 1
		var side := 1.0 if i % 2 == 0 else -1.0
		var open := spring(t - STRUM + LEAD - 0.028 * pair, 7.0, 2.3)
		# Свёрнутые листья висят вниз, раскрылись - и дальше их колышет ветер.
		var turn := side * (1.0 - open) * 0.9 + lean * 0.8 + 0.028 * sin(t * 2.6 + pair * 0.9 + side)
		for q in NOTES + LAST:
			turn += side * 0.055 * shake(t - q, 5.5, 3.0)
		turn += side * 0.13 * shake(t - CHORD, 4.0, 2.6)
		_part(LEAVES[i], about(TOP, Vector2(open, open), turn, tip))
	for i in 2:
		var s := spring(t - STRUM - 0.084 - 0.03 * i, 8.0, 3.0)
		_part("nut%d" % i, about(TOP + Vector2(-10 + 22 * i, 14), Vector2(s, s), 0.0, tip + Vector2(3.0 * shake(t - CHORD, 3.0, 3.0), 0)))


## Лежак падает сверху ровно к аккорду, приседает и подскакивает. Из-под ножек - песок.
func _chair(t: float) -> void:
	var f := (t - CHORD + 0.30) / 0.30
	if f <= 0.0:
		return
	var x := t - CHORD
	if x < 0.0:
		_part("chair", about(LEGS, Vector2(0.94, 1.08), -0.22 * (1.0 - f), Vector2(-30.0 * (1.0 - f), -520.0 * (1.0 - f * f))))
		return
	var flat := exp(-8.0 * x) * cos(TAU * 3.0 * x)
	var hop := 26.0 * maxf(0.0, sin(PI * clampf((x - 0.08) / 0.22, 0.0, 1.0)))
	_part("chair", about(LEGS, Vector2(1.0 + 0.16 * flat, 1.0 - 0.30 * flat), 0.05 * shake(x, 6.0, 3.0), Vector2(0, -hop)))
	var d := x / 0.42
	if d < 1.0:
		for i in 10:
			var side := -1.0 if i < 5 else 1.0
			var n := i % 5
			_drop(Vector2(160.0 + side * (70.0 + (40.0 + 26.0 * n) * d), 366.0 - (150.0 + 50.0 * (n % 3)) * d * (1.0 - d) * 1.6), (11.0 - 1.4 * n) * (1.0 - d), Color("ffe6ae").darkened(0.06 * (n % 3)))


func _words(t: float) -> void:
	for i in 3:
		_letter(["M", "a", "x"][i], t - NOTES[i] + LEAD, -0.35 + 0.35 * i)
	for i in 4:
		_letter(["C", "h", "i", "l0"][i], t - CHORD + LEAD - 0.022 * i, 0.30 * (1.0 if i % 2 == 0 else -1.0))
	_letter("l1", t - CHORD + LEAD - 0.088, 0.30)
	# Точка над i подпрыгивает с одной последней ноты на другую.
	var s := spring(t - CHORD + LEAD - 0.044, 8.0, 2.4)
	var leap := clampf((t - LAST[0]) / (LAST[1] - LAST[0]), 0.0, 1.0)
	var y := -95.0 * sin(PI * leap)
	var land := t - LAST[1]
	var press := exp(-9.0 * land) * cos(TAU * 3.0 * land) * 0.35 if land > 0.0 else 0.0
	_part("dot", about(Vector2(1302, 166), Vector2(s * (1.0 + press), s * (1.0 - press)), 0.0, Vector2(0, y)))
	for i in 2:
		var n: String = ["game", "studio"][i]
		var r: Rect2 = PARTS[n]
		var q := spring(t - LAST[i] + LEAD, 9.0, 2.4)
		_part(n, about(r.get_center() + Vector2(0, 20), Vector2(lerpf(0.6, 1.0, q), q), 0.0, Vector2(0, 26.0 * (1.0 - minf(q, 1.0)))), Color(1, 1, 1, clampf((t - LAST[i] + LEAD) * 14.0, 0.0, 1.0)))


## Буква выскакивает из строки, качнувшись. На последних нотах слово ещё раз пружинит.
func _letter(n: String, x: float, turn: float) -> void:
	if x <= 0.0:
		return
	var r: Rect2 = PARTS[n]
	var s := spring(x, 8.5, 2.5)
	var hop := 46.0 * exp(-5.0 * x) * absf(sin(TAU * 1.6 * x))
	_part(n, about(Vector2(r.get_center().x, BASE), Vector2(lerpf(1.25, 1.0, minf(s, 1.0)) * minf(s * 1.4, 1.0), s), turn * exp(-6.0 * x) * cos(TAU * 2.0 * x), Vector2(0, -hop)))


## Блик: четыре острых луча, вспыхнул и погас.
func _glint(p: Vector2, x: float, r: float) -> void:
	var f := x / 0.55
	if f <= 0.0 or f >= 1.0:
		return
	var s := r * sin(PI * pow(f, 0.6))
	if s < 2.0:
		return  # меньше точки: рисовать нечего, а движок ругается на такой многоугольник
	for q: Array in [[1.35, Color("ffd36b")], [0.85, Color.WHITE]]:
		var star := PackedVector2Array()
		for i in 8:
			star.append(p + Vector2.from_angle(PI * 0.25 * i + 0.5 * f) * s * float(q[0]) * (1.0 if i % 2 == 0 else 0.26))
		draw_set_transform_matrix(_at)
		draw_colored_polygon(star, q[1])
		star.append(star[0])
		draw_polyline(star, q[1], 1.5, true)
