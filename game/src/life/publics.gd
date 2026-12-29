class_name Publics
## Общественные постройки 16-18 века: храм, ратуша, рынок, мельницы, мастерские, склады, порт, укрепления. Каждая - строка таблицы:
## размеры и список приёмов («короб», «скат», «труба»...), а приёмы общие, см. Kit_. Детали те же, что у домов: их ломают и чинят.
## Ключ участка: "p<вид>.<стиль деревни>". Начало - середина пола, фасад в -z.

## Из чего строят в местах разного достатка: стены, верх, краска, кровля.
const MAKE: Dictionary = {
	"wood": {"wall": "log", "paint": "", "roof": "shingle", "end": "log", "win": {"lat": "cross", "cap": "carved"}, "door": {"style": "plank"}},
	"stone": {"wall": "ashlar", "paint": "f1e3c6", "roof": "tiles", "end": "plaster", "win": {"lat": "grid"}, "door": {"style": "panel", "leaf": "4f7350"}},
	"adobe": {"wall": "plaster", "paint": "e6c08e", "roof": "tiles", "end": "plaster", "win": {"lat": "cross"}, "door": {"style": "plank", "leaf": "4a6f9a"}},
	"thatch": {"wall": "log", "paint": "", "roof": "thatch", "end": "log", "win": {"lat": "cross"}, "door": {"style": "plank"}}}

const IRON := "4a4650"
const GOLD := "e0b04a"
const LIME := "f4ecdc"
const WAYS: Dictionary = {"wood": "wood", "stone": "town", "adobe": "adobe", "thatch": "wood"}  # чьим укладом обставлено внутри, см. Rooms
const DOOR := 2.02
const O := Vector3.ZERO

## size - тело, plot - участок с двором и крыльцом, tall - высота с коньком, apart - стоит отдельно от улицы, floors - этажи.
static var T: Dictionary = {
	"chapel": {"n": "Часовня", "size": Vector2(4.2, 5.4), "plot": Vector2(8, 9), "tall": 7.2, "floors": 1, "do": [
		["box", Vector3(0, 0, 0.6), 3.8, 3.9, 2.7, "wall", {"f": [["door", 0, 0, 1.0, 2.0]], "l": [["win", 0, 1.2, 0.6, 0.9]], "r": [["win", 0, 1.2, 0.6, 0.9]]}],
		["ground", Vector3(0, 0, 0.6), 3.34, 3.44],
		["gable", Vector3(0, 2.7, 0.6), 3.8, 3.9, 2.5, "roof", "end"],
		["porch", Vector3(0, 0, -1.35), 2.2, 1.3, 2.25],
		["cupola", Vector3(0, 4.9, 0.9), 0.95, 0.9, 1.3, true],
		["altar", Vector3(0, 0.06, 2.0), 1.1],
		["row", "bench", Vector3(-1.05, 0.29, 0.3), Vector3(0, 0, -0.95), 2, Vector3(1.1, 0.46, 0.34)], ["row", "bench", Vector3(1.05, 0.29, 0.3), Vector3(0, 0, -0.95), 2, Vector3(1.1, 0.46, 0.34)]],
		"spots": [["pray", Vector3(0.9, 0.1, 1.0), PI]]},
	"church_wood": {"n": "Деревянная церковь", "size": Vector2(6.9, 13.8), "plot": Vector2(12, 20), "tall": 15.0, "floors": 1, "do": [
		["box", Vector3(0, 0, -5.0), 3.4, 3.2, 5.7, "log", {"f": [["door", 0, 0, 1.0, 2.0]], "l": [["win", 0, 3.6, 0.6, 0.9]], "r": [["win", 0, 3.6, 0.6, 0.9]], "skip": "b"}],
		["box", Vector3(0, 0, 0.2), 6.4, 7.2, 3.9, "log", {"f": [["open", 0, 0, 1.5, 2.4]], "b": [["open", 0, 0, 1.8, 2.4]], "l": [["win", -2, 1.5, 0.7, 1.2], ["win", 0.4, 1.5, 0.7, 1.2]], "r": [["win", -2, 1.5, 0.7, 1.2], ["win", 0.4, 1.5, 0.7, 1.2]]}],
		["box", Vector3(0, 0, 5.2), 4.4, 2.8, 2.7, "log", {"l": [["win", 0, 1.2, 0.6, 0.9]], "r": [["win", 0, 1.2, 0.6, 0.9]], "skip": "f"}],
		["ground", Vector3(0, 0, -5.0), 3.1, 3.2], ["ground", Vector3(0, 0, 0.2), 6.1, 7.0], ["ground", Vector3(0, 0, 5.2), 4.1, 2.6],
		["gable", Vector3(0, 3.9, 0.2), 6.4, 7.2, 4.4, "shingle", "log"],
		["gable", Vector3(0, 2.7, 5.2), 4.4, 2.8, 2.6, "shingle", "log"],
		["ties", Vector3(0, 3.75, 0.2), 6.4, 7.2, 2],
		["belfry", Vector3(0, 5.85, -5.0), 3.3, 2.0, 5.0, "shingle"],
		["cupola", Vector3(0, 7.8, 1.0), 1.1, 1.1, 1.7, true],
		["porch", Vector3(0, 0, -6.65), 2.6, 1.4, 2.4],
		["altar", Vector3(0, 0.06, 5.2), 1.4], ["iconwall", Vector3(0, 0.06, 3.79), 4.6],
		["row", "bench", Vector3(-1.7, 0.29, -2.0), Vector3(0, 0, 1.1), 4, Vector3(1.4, 0.46, 0.34)],
		["row", "bench", Vector3(1.7, 0.29, -2.0), Vector3(0, 0, 1.1), 4, Vector3(1.4, 0.46, 0.34)],
		["lamp", "chandelier_wheel", "hang", Vector3(0, 3.65, 0.2), 0.5]],
		"spots": [["pray", Vector3(0, 0.1, 2.4), PI]]},
	"church": {"n": "Церковь", "size": Vector2(11.4, 25.0), "plot": Vector2(16, 32), "tall": 23.0, "floors": 1, "do": [
		["box", Vector3(0, 0, -9.9), 4.6, 4.6, 5.0, "ashlar", {"f": [["portal", 0, 0, 1.7, 2.9]], "b": [["open", 0, 0, 1.6, 2.6]]}, "", 0.5],
		["box", Vector3(0, 5.0, -9.9), 4.4, 4.4, 4.4, "ashlar", {"f": [["arch", 0, 0.7, 0.9, 1.6]], "l": [["slit", 0, 1.2, 0.5, 1.4]], "r": [["slit", 0, 1.2, 0.5, 1.4]]}, "", 0.45],
		["box", Vector3(0, 9.4, -9.9), 4.4, 4.4, 4.0, "ashlar", {"f": [["bell", 0, 1.0, 1.3, 2.3]], "b": [["bell", 0, 1.0, 1.3, 2.3]], "l": [["bell", 0, 1.0, 1.3, 2.3]], "r": [["bell", 0, 1.0, 1.3, 2.3]]}, "", 0.45],
		["band", Vector3(0, 5.0, -9.9), 4.6, 4.6], ["band", Vector3(0, 9.4, -9.9), 4.4, 4.4], ["band", Vector3(0, 13.35, -9.9), 4.5, 4.5],
		["deck", Vector3(0, 5.0, -9.9), 4.0, 4.0, 1.0], ["deck", Vector3(0, 9.6, -9.9), 3.9, 3.9, 1.0],
		["rungs", Vector3(1.3, 0.06, -8.2), 5.0], ["rungs", Vector3(1.3, 5.0, -8.2), 4.6],
		["corners", Vector3(0, 0, -9.9), 4.6, 4.6, 4.8], ["corners", Vector3(0, 5.1, -9.9), 4.4, 4.4, 4.1], ["corners", Vector3(0, 9.5, -9.9), 4.4, 4.4, 3.7],
		["hip", Vector3(0, 13.45, -9.9), 4.5, 4.5, 6.4, "tiles", 0.28], ["cross", Vector3(0, 19.7, -9.9), 1.5],
		["bellset", Vector3(0, 12.6, -9.9), 3.8],
		["clock", Vector3(0, 8.35, -12.38), 0.85, 0.0],
		["box", Vector3(0, 0, -0.3), 9.0, 14.6, 5.8, "ashlar", {"f": [["open", 0, 0, 1.6, 2.6]], "b": [["open", 0, 0, 3.2, 4.4]],
			"l": [["arch", -5.2, 1.6, 1.1, 3.0], ["arch", -1.75, 1.6, 1.1, 3.0], ["arch", 1.75, 1.6, 1.1, 3.0], ["arch", 5.2, 1.6, 1.1, 3.0]],
			"r": [["arch", -5.2, 1.6, 1.1, 3.0], ["arch", -1.75, 1.6, 1.1, 3.0], ["arch", 1.75, 1.6, 1.1, 3.0], ["arch", 5.2, 1.6, 1.1, 3.0]]}, "", 0.45],
		["box", Vector3(0, 0, 9.35), 6.0, 4.8, 4.8, "ashlar", {"b": [["arch", 0, 1.6, 1.3, 2.7]], "l": [["arch", 0, 1.6, 0.9, 2.5]], "r": [["arch", 0, 1.6, 0.9, 2.5]], "skip": "f"}, "", 0.4],
		["ground", Vector3(0, 0, -9.9), 4.1, 4.6, "ashlar"], ["ground", Vector3(0, 0, -0.3), 8.5, 14.4, "ashlar"], ["ground", Vector3(0, 0, 9.35), 5.6, 4.6, "ashlar"],
		["buttress", 4.72, 4.4, [-6.6, -3.75, -0.3, 3.15, 6.6]],
		["band", Vector3(0, 5.7, -0.3), 9.0, 14.6],
		["gable", Vector3(0, 5.8, -0.3), 9.0, 14.6, 5.4, "tiles", "ashlar"],
		["ties", Vector3(0, 5.65, -0.3), 9.0, 14.6, 4],
		["hip", Vector3(0, 4.8, 9.35), 6.0, 4.8, 3.0, "tiles", 0.35],
		["altar", Vector3(0, 0.06, 9.9), 2.0],
		["row", "bench", Vector3(-2.3, 0.29, -5.0), Vector3(0, 0, 1.25), 7, Vector3(2.4, 0.46, 0.34)],
		["row", "bench", Vector3(2.3, 0.29, -5.0), Vector3(0, 0, 1.25), 7, Vector3(2.4, 0.46, 0.34)],
		["lamp", "chandelier_wheel", "hang", Vector3(0, 5.5, -2.125), 1.6], ["lamp", "chandelier_wheel", "hang", Vector3(0, 5.5, 1.525), 1.6]],
		"spots": [["pray", Vector3(0, 0.1, 6.0), PI], ["pray", Vector3(1.2, 0.1, 5.6), PI]]},
	"townhall": {"n": "Ратуша", "size": Vector2(11.0, 9.0), "plot": Vector2(14, 13), "tall": 16.0, "floors": 2, "do": [
		["box", O, 11.0, 9.0, 3.5, "ashlar", {"f": [["oarch", -3.4, 0, 2.2, 2.9], ["oarch", 0, 0, 2.2, 2.9], ["oarch", 3.4, 0, 2.2, 2.9]], "l": [["oarch", 3.1, 0, 1.5, 2.7], ["win", -1.6, 1.0, 0.9, 1.4]], "r": [["oarch", 3.1, 0, 1.5, 2.7]], "b": [["win", -3.2, 1.0, 0.9, 1.4], ["win", 0, 1.0, 0.9, 1.4]]}, "", 0.5],
		["wall", Vector3(0, 0, -2.0), 10.5, 3.3, "plaster", [["door", 0, 0, 1.1, 2.0], ["win", -3.4, 0.9, 1.0, 1.5], ["win", 3.4, 0.9, 1.0, 1.5]], -1, LIME, 0.34],
		["ground", O, 10.5, 8.6, "ashlar"],
		["story", Vector3(0, 3.5, 0), 10.4, 8.4, "r", 3.5],
		["band", Vector3(0, 3.5, 0), 11.0, 9.0],
		["box", Vector3(0, 3.6, 0), 10.8, 8.8, 3.4, "plaster", {"f": [["win", -4.0, 0.7, 1.0, 1.9], ["win", -2.0, 0.7, 1.0, 1.9], ["door", 0, 0, 1.1, 2.0], ["win", 2.0, 0.7, 1.0, 1.9], ["win", 4.0, 0.7, 1.0, 1.9]],
			"b": [["win", -3.6, 0.7, 1.0, 1.9], ["win", 0, 0.7, 1.0, 1.9], ["win", 3.6, 0.7, 1.0, 1.9]], "l": [["win", -2.2, 0.7, 1.0, 1.9], ["win", 2.2, 0.7, 1.0, 1.9]], "r": [["win", -2.2, 0.7, 1.0, 1.9], ["win", 2.2, 0.7, 1.0, 1.9]]}, "f0cf9a", 0.4],
		["corners", O, 11.0, 9.0, 3.3], ["corners", Vector3(0, 3.7, 0), 10.8, 8.8, 3.1],
		["balcony", Vector3(0, 3.6, -4.6), 3.2, 1.0],
		["band", Vector3(0, 6.95, 0), 10.8, 8.8], ["beams", Vector3(0, 7.0, 0), 10.4, 8.6, 4],
		["hip", Vector3(0, 7.0, 0), 10.8, 8.8, 3.4, "tiles", 0.45],
		["turret", Vector3(0, 7.0, 0), 2.4, 5.4, 2.6, LIME],
		["clock", Vector3(0, 11.55, -1.42), 0.72, 0.0], ["clock", Vector3(0, 11.55, 1.42), 0.72, PI],
		["chimney", Vector3(-4.75, 0.06, 3.85), 10.0],
		["lampwall", Vector3(-1.75, 2.0, -4.9)], ["lampwall", Vector3(1.75, 2.0, -4.9)]],
		"spots": [["talk", Vector3(1.7, 0.1, -3.2), 0.0], ["talk", Vector3(-1.7, 0.1, -3.2), 0.0]]},
	"market_hall": {"n": "Торговые ряды", "size": Vector2(14.0, 8.0), "plot": Vector2(18, 12), "tall": 9.0, "floors": 1, "do": [
		["ground", O, 13.8, 7.8, "ashlar"],
		["columns", O, 13.0, 7.0, 5, 3, 3.1],
		["hip", Vector3(0, 3.4, 0), 13.6, 7.6, 3.4, "roof", 0.6],
		["cupola", Vector3(0, 6.7, 0), 1.2, 1.1, 1.4, false],
		["counter", Vector3(-4.9, 0.06, -2.3), 0], ["counter", Vector3(-1.6, 0.06, -2.3), 1], ["counter", Vector3(1.6, 0.06, -2.3), 2], ["counter", Vector3(4.9, 0.06, -2.3), 3],
		["counter", Vector3(-4.9, 0.06, 2.3), 4, PI], ["counter", Vector3(4.9, 0.06, 2.3), 5, PI], ["counter", Vector3(1.6, 0.06, 2.3), 1, PI],
		["goods", Vector3(-1.6, 0.06, 1.9), 1]],
		"spots": [["sell", Vector3(-4.9, 0.1, -1.4), 0.0], ["sell", Vector3(1.6, 0.1, -1.4), 0.0], ["sell", Vector3(4.9, 0.1, 1.4), PI]]},
	"tavern": {"n": "Таверна", "size": Vector2(8.0, 6.2), "plot": Vector2(11, 11), "tall": 9.2, "floors": 2, "do": [
		["box", O, 7.6, 5.8, 2.7, "wall", {"f": [["door", -0.05, 0, 1.0, 2.0], ["win", -2.3, 1.05, 1.1, 0.9], ["win", 2.3, 1.05, 1.1, 0.9]], "l": [["win", 0.1, 1.05, 0.9, 0.9]], "r": [["win", 0.0, 1.05, 0.9, 0.9]]}],
		["ground", O, 7.4, 5.6], ["pub", O],
		["story", Vector3(0, 2.7, 0), 7.3, 5.5, "", 2.7], ["ring", Vector3(0, 2.76, 0), 7.7, 5.9],
		["box", Vector3(0, 2.82, 0), 7.8, 6.0, 2.4, "plaster", {"f": [["win", -2.4, 0.95, 0.85, 1.0], ["win", 0, 0.95, 0.85, 1.0], ["win", 2.4, 0.95, 0.85, 1.0]], "b": [["win", 0, 0.95, 0.85, 1.0]], "l": [["win", 0, 0.95, 0.85, 1.0]], "r": [["win", 0, 0.95, 0.85, 1.0]]}, "f1e3c6", 0.32],
		["frames", Vector3(0, 2.82, 0), 7.8, 6.0, 2.4],
		["gable", Vector3(0, 5.22, 0), 7.8, 6.0, 3.2, "roof", "plaster", "f1e3c6"],
		["chimney", Vector3(1.6, 5.22, 3.05), 3.9],
		["hangsign", Vector3(1.0, 2.35, -3.15), "e0a83c"]],
		"spots": [["host", Vector3(1.7, 0.1, 1.62), PI]]},
	"inn": {"n": "Постоялый двор", "size": Vector2(11.6, 6.6), "plot": Vector2(14, 16), "tall": 10.5, "floors": 2, "do": [
		["box", O, 11.0, 5.8, 2.7, "wall", {"f": [["door", -1.75, 0, 1.0, 2.0], ["win", -4.0, 1.05, 1.1, 0.9], ["win", 0.6, 1.05, 1.1, 0.9], ["gate", 3.9, 0, 2.0, 2.3]], "b": [["door", 3.4, 0, 1.0, 2.0]], "l": [["win", 0.1, 1.05, 0.9, 0.9]], "r": [["win", 1.8, 1.05, 0.9, 0.9]]}],
		["wall", Vector3(2.3, 0, 0), 5.5, 2.6, "plaster", [["door", 1.9, 0, 1.0, 2.0]], 1, LIME, 0.2, PI * 0.5],
		["ground", O, 10.8, 5.6], ["pub", Vector3(-1.7, 0, 0)],
		["story", Vector3(0, 2.7, 0), 10.7, 5.5, "r", 2.7], ["ring", Vector3(0, 2.76, 0), 11.1, 5.9],
		["box", Vector3(0, 2.82, 0), 11.2, 6.0, 2.5, "plaster", {"f": [["win", -4.2, 0.95, 0.85, 1.1], ["win", -1.4, 0.95, 0.85, 1.1], ["win", 1.4, 0.95, 0.85, 1.1], ["win", 4.2, 0.95, 0.85, 1.1]], "b": [["win", -4.2, 0.95, 0.85, 1.1], ["win", -1.4, 0.95, 0.85, 1.1], ["win", 1.4, 0.95, 0.85, 1.1]], "l": [["win", 0, 0.95, 0.85, 1.1]], "r": [["win", 0, 0.95, 0.85, 1.1]]}, "f0cdb4", 0.32],
		["frames", Vector3(0, 2.82, 0), 11.2, 6.0, 2.5],
		["screen", Vector3(-2.8, 2.88, 0.75), 5.2, 2.3, [-1.6, 1.3], 0.0], ["screen", Vector3(-2.8, 2.88, -0.75), 5.2, 2.3, [-1.6, 1.3], 0.0],
		["screen", Vector3(-2.8, 2.88, 1.8), 2.0, 2.3, [], PI * 0.5], ["screen", Vector3(-2.8, 2.88, -1.8), 2.0, 2.3, [], PI * 0.5],
		["gable", Vector3(0, 5.32, 0), 6.0, 11.2, 3.0, "roof", "plaster", "f0cdb4", 0.4, true],
		["chimney", Vector3(5.65, 5.32, 0.9), 3.7], ["chimney", Vector3(-5.65, 5.32, 0.9), 3.7],
		["hangsign", Vector3(-0.6, 2.35, -3.15), "4a6f9a"], ["trough", Vector3(5.0, 0.19, -3.6)]],
		"spots": [["host", Vector3(0.0, 0.1, 1.62), PI]]},
	"windmill": {"n": "Ветряная мельница", "size": Vector2(6.6, 6.6), "plot": Vector2(14, 14), "tall": 11.5, "floors": 3, "apart": true, "wind": [Vector3(0, 8.95, -3.35), 5.0], "do": [
		["drum", O, 3.05, 2.15, 3, 2.7], ["ground", O, 4.0, 4.0],
		["deck", Vector3(0, 2.76, 0), 3.6, 4.0, 1.1, 5.6], ["deck", Vector3(0, 5.45, 0), 3.2, 3.4, 1.0, 5.0],
		["rungs", Vector3(1.2, 0.06, 1.85), 2.9], ["rungs", Vector3(1.05, 2.85, 1.55), 2.8],
		["ringbeam", Vector3(0, 8.1, 0), 2.2],
		["cap", Vector3(0, 8.2, 0), 4.7, 5.0, 2.5],
		["stones", Vector3(-0.5, 5.5, -0.2)], ["sacks", Vector3(-1.1, 0.06, 0.9)], ["sacks", Vector3(-1.0, 2.85, 0.6)]],
		"spots": [["mill", Vector3(0.6, 0.1, -0.4), 1.5]]},
	"windmill_post": {"n": "Мельница-столбовка", "size": Vector2(5.0, 5.2), "plot": Vector2(12, 13), "tall": 11.0, "floors": 2, "apart": true, "wind": [Vector3(0, 6.95, -2.75), 4.35], "do": [
		["crib", O, 4.6, 2.4], ["trunk", Vector3(0, -0.4, 0), 3.0],
		["ground", Vector3(0, 2.86, 0), 3.4, 3.8],
		["box", Vector3(0, 2.90, 0), 3.4, 3.8, 5.1, "plank", {"b": [["door", 0, 0, 1.0, 2.0], ["win", 1.05, 3.3, 0.6, 0.6]], "l": [["win", 0, 1.2, 0.6, 0.6]], "r": [["win", 0, 3.3, 0.6, 0.6]]}, "", 0.12],
		["deck", Vector3(0, 5.3, 0), 3.2, 3.4, 0.95], ["rungs", Vector3(1.15, 2.95, 1.6), 2.5],
		["gable", Vector3(0, 8.0, 0), 3.4, 3.8, 1.9, "shingle", "plank"],
		["steps", Vector3(0, -0.2, 5.1), Vector3(0, 2.92, 2.0), 1.5],
		["stones", Vector3(-0.5, 5.4, -0.6)], ["sacks", Vector3(-1.0, 2.92, -0.9)]],
		"spots": [["mill", Vector3(0.5, 2.98, 0.2), 0.4]]},
	"watermill": {"n": "Водяная мельница", "size": Vector2(6.4, 8.0), "plot": Vector2(11, 11), "tall": 8.8, "floors": 2, "apart": true, "water": [Vector3(4.15, 0.95, 0.6), 1.95], "do": [
		["box", O, 6.0, 7.6, 2.8, "ashlar", {"f": [["door", -1.2, 0, 1.1, 2.0], ["win", 1.4, 1.0, 0.8, 1.0]], "b": [["win", 0, 1.0, 0.8, 1.0]], "l": [["win", -1.8, 1.0, 0.8, 1.0], ["win", 1.8, 1.0, 0.8, 1.0]], "r": [["win", 2.4, 1.2, 0.7, 0.8]]}, "", 0.42],
		["ground", O, 5.6, 7.2], ["story", Vector3(0, 2.8, 0), 5.6, 7.2, "l", 2.8], ["band", Vector3(0, 2.8, 0), 5.9, 7.5], ["ring", Vector3(0, 2.86, 0), 6.0, 7.6],
		["box", Vector3(0, 2.9, 0), 6.1, 7.7, 1.8, "up2", {"f": [["win", 0, 0.6, 0.8, 0.9]], "b": [["win", 0, 0.6, 0.8, 0.9]]}],
		["gable", Vector3(0, 4.7, 0), 6.1, 7.7, 3.4, "roof", "plank"],
		["hoist", Vector3(0, 6.9, -4.0), 1.0, true],
		["shaft2", Vector3(3.4, 0.95, 0.6), 3.8], ["pier2", Vector3(5.0, -1.6, 0.6), 2.4],
		["stones", Vector3(1.0, 0.06, 0.6)], ["sacks", Vector3(0.6, 0.06, 2.6)], ["sacks", Vector3(1.6, 0.06, -2.2)]],
		"spots": [["mill", Vector3(0.0, 0.1, -0.4), -2.2]]},
	"forge": {"n": "Кузница", "size": Vector2(6.8, 5.8), "plot": Vector2(9, 9), "tall": 5.8, "floors": 1, "do": [
		["box", O, 6.4, 5.4, 2.7, "wall", {"l": [["shut", 0, 1.05, 0.9, 0.9]], "r": [["shut", 0.4, 1.05, 0.9, 0.9]], "b": [["shut", 1.9, 1.05, 0.9, 0.9]], "skip": "f"}],
		["front", Vector3(0, 0, -2.7), 6.4, 2.7, [-3.05, -1.05, 1.05, 3.05]],
		["ground", O, 6.1, 5.2, "ashlar"],
		["gable", Vector3(0, 2.7, 0), 5.4, 6.4, 2.4, "roof", "end", "", 0.55, true],
		["ties", Vector3(0, 2.6, 0), 6.4, 5.4, 2],
		["hearth", Vector3(-1.2, 0.06, 1.75), 5.2],
		["thing", "anvil", Vector3(-0.9, 0.44, -0.1), Vector3(0.6, 0.76, 0.42), 0.0], ["thing", "workbench", Vector3(2.2, 0.49, 1.9), Vector3(1.4, 0.86, 0.7), PI],
		["thing", "barrel", Vector3(0.6, 0.51, 1.9), Vector3(0.66, 0.9, 0.66), 0.3], ["thing", "barrel", Vector3(2.6, 0.51, 0.2), Vector3(0.66, 0.9, 0.66), 1.1],
		["hangsign", Vector3(2.4, 2.15, -2.85), IRON]],
		"spots": [["forge", Vector3(-0.9, 0.1, -1.05), PI]]},
	"bakery": {"n": "Пекарня", "size": Vector2(6.4, 7.4), "plot": Vector2(9, 11), "tall": 7.4, "floors": 1, "do": [
		["box", O, 6.0, 7.0, 2.7, "wall", {"f": [["door", -1.5, 0, 1.0, 2.0], ["win", 1.2, 0.9, 1.6, 1.1]], "l": [["win", 1.4, 1.05, 0.9, 0.9]], "r": [["win", 1.4, 1.05, 0.9, 0.9]]}],
		["ground", O, 5.7, 6.7, "ashlar"], ["ties", Vector3(0, 2.6, 0), 6.0, 7.0, 2],
		["gable", Vector3(0, 2.7, 0), 6.0, 7.0, 3.2, "roof", "end"],
		["oven", Vector3(1.1, 0.06, 2.0)],
		["thing", "table", Vector3(-1.7, 0.44, 0.7), Vector3(1.3, 0.76, 0.8), PI * 0.5], ["thing", "shelf", Vector3(-1.4, 1.5, 3.18), Vector3(1.2, 0.8, 0.28), PI],
		["sacks", Vector3(-2.2, 0.06, 2.4)], ["flap", Vector3(1.2, 0.9, -3.72), 1.7],
		["hangsign", Vector3(-0.55, 2.2, -3.65), "d9a45a"]],
		"spots": [["bake", Vector3(1.1, 0.1, 0.35), PI]]},
	"brewery": {"n": "Пивоварня", "size": Vector2(8.8, 9.4), "plot": Vector2(12, 12), "tall": 10.4, "floors": 1, "do": [
		["box", O, 8.4, 9.0, 3.0, "ashlar", {"f": [["gate", 0, 0, 2.0, 2.4], ["win", -2.8, 1.1, 0.9, 1.1], ["win", 2.8, 1.1, 0.9, 1.1]], "b": [["win", -2.2, 1.1, 0.9, 1.1], ["win", 0.6, 1.1, 0.9, 1.1]], "l": [["win", -2.4, 1.1, 0.9, 1.1], ["win", 2.4, 1.1, 0.9, 1.1]], "r": [["win", -1.4, 1.1, 0.9, 1.1], ["win", 2.4, 1.1, 0.9, 1.1]]}, "", 0.4],
		["ground", O, 8.0, 8.6, "ashlar"], ["band", Vector3(0, 2.95, 0), 8.4, 9.0],
		["gable", Vector3(0, 3.0, 0), 8.4, 9.0, 4.4, "roof", "up2"],
		["cupola", Vector3(0, 7.2, 0.6), 1.4, 1.2, 1.1, false, "slats"],
		["vat", Vector3(-2.7, 0.06, 2.8), 0.95, 1.5], ["vat", Vector3(-2.7, 0.06, 0.4), 0.95, 1.5], ["vat", Vector3(-0.3, 0.06, 3.0), 0.85, 1.3],
		["hearth", Vector3(2.8, 0.06, 3.3), 6.4],
		["row", "barrel", Vector3(3.5, 0.51, -3.2), Vector3(0, 0, 0.8), 5, Vector3(0.66, 0.9, 0.66)], ["row", "barrel", Vector3(-3.6, 0.51, -3.6), Vector3(0, 0, 0.8), 3, Vector3(0.66, 0.9, 0.66)],
		["hangsign", Vector3(1.5, 2.3, -4.72), "e0a83c"]],
		"spots": [["brew", Vector3(-1.3, 0.1, 1.2), 1.0]]},
	"granary": {"n": "Амбар", "size": Vector2(5.0, 6.0), "plot": Vector2(8, 9), "tall": 6.6, "floors": 1, "do": [
		["staddles", O, 4.2, 5.2, 0.75],
		["ground", Vector3(0, 0.75, 0.4), 3.6, 4.0], ["ground", Vector3(0, 0.75, -2.38), 4.4, 1.1],
		["box", Vector3(0, 0.75, 0.4), 4.0, 4.4, 2.4, "crib", {"f": [["door", 0, 0, 1.0, 2.0]]}],
		["gable", Vector3(0, 3.15, 0.0), 4.0, 5.2, 2.1, "roof", "end", "", 0.5],
		["porchposts", Vector3(0, 0.80, -2.45), 3.7, 2.42],
		["steps", Vector3(0, -0.3, -3.95), Vector3(0, 0.80, -2.8), 1.1],
		["bins", Vector3(0, 0.81, 1.9), 3.2], ["sacks", Vector3(-1.2, 0.81, -0.4)]],
		"spots": [["store", Vector3(0.4, 0.86, 0.6), PI]]},
	"threshing": {"n": "Гумно", "size": Vector2(12.4, 8.0), "plot": Vector2(16, 14), "tall": 9.0, "floors": 1, "do": [
		["box", O, 12.0, 7.6, 3.0, "boards", {"f": [["gate", 0, 0, 2.8, 2.7]], "b": [["gate", 0, 0, 2.8, 2.7]]}, "", 0.14],
		["studs", O, 12.0, 7.6, 3.0, [-6.0, -3.6, -1.6, 1.6, 3.6, 6.0]],
		["ground", O, 2.9, 7.4], ["ties", Vector3(0, 2.95, 0), 12.0, 7.6, 5],
		["hip", Vector3(0, 3.0, 0), 12.0, 7.6, 4.4, "thatch", 0.6],
		["sheaves", Vector3(-4.0, 0.0, 0.0), 3.6, 5.4], ["sheaves", Vector3(4.6, 0.0, 1.2), 2.0, 3.2]],
		"spots": [["thresh", Vector3(0.6, 0.1, 0.6), 0.5], ["thresh", Vector3(-0.7, 0.1, -0.7), 3.6]]},
	"stable": {"n": "Конюшня", "size": Vector2(11.4, 6.4), "plot": Vector2(14, 12), "tall": 7.4, "floors": 1, "do": [
		["box", O, 11.0, 6.0, 2.7, "wall", {"f": [["gate", 0, 0, 2.2, 2.4], ["win", -3.6, 1.35, 0.8, 0.6], ["win", 3.6, 1.35, 0.8, 0.6]], "b": [["win", -3.6, 1.35, 0.8, 0.6], ["win", 0, 1.35, 0.8, 0.6], ["win", 3.6, 1.35, 0.8, 0.6]], "l": [["door", 0.8, 0, 1.0, 2.0]]}],
		["ground", O, 10.7, 5.7], ["ties", Vector3(0, 2.6, 0), 11.0, 6.0, 4],
		["gable", Vector3(0, 2.7, 0), 6.0, 11.0, 3.0, "roof", "end", "", 0.5, true],
		["dormer", Vector3(0, 2.9, -3.0), 1.6, 1.5],
		["stalls", Vector3(0, 0.06, 1.7), [-5.3, -3.2, -1.1, 1.1, 3.2, 5.3]], ["sheaves", Vector3(4.2, 0.06, -1.9), 1.6, 1.2]],
		"spots": [["groom", Vector3(-2.1, 0.1, -0.6), PI]]},
	"dovecote": {"n": "Голубятня", "size": Vector2(3.6, 3.6), "plot": Vector2(6, 6), "tall": 7.4, "floors": 2, "do": [
		["box", O, 2.8, 2.8, 2.5, "ashlar", {"f": [["door", 0, 0, 0.9, 2.0]]}, "", 0.34], ["ground", O, 2.5, 2.5],
		["deck", Vector3(0, 2.62, 0), 3.4, 3.4, 1.0], ["rungs", Vector3(1.0, 0.06, 1.05), 2.7],
		["box", Vector3(0, 2.70, 0), 3.4, 3.4, 1.9, "plank", {"f": [["shut", 0, 0.6, 0.7, 0.8]]}, "c9a072", 0.12],
		["holes", Vector3(0, 3.9, 0), 3.4],
		["hip", Vector3(0, 4.58, 0), 3.4, 3.4, 2.1, "roof", 0.4], ["flagpole", Vector3(0, 6.5, 0), 1.2]],
		"spots": []},
	"warehouse": {"n": "Пакгауз", "size": Vector2(8.4, 11.4), "plot": Vector2(10, 15), "tall": 13.0, "floors": 3, "do": [
		["box", O, 8.0, 11.0, 3.2, "ashlar", {"f": [["gate", 0, 0, 2.4, 2.6], ["grille", -2.8, 1.3, 0.8, 0.9], ["grille", 2.8, 1.3, 0.8, 0.9]], "b": [["door", -1.0, 0, 1.1, 2.0]], "l": [["grille", -3, 1.6, 0.8, 0.8], ["grille", 3, 1.6, 0.8, 0.8]], "r": [["grille", -3, 1.6, 0.8, 0.8], ["grille", 3, 1.6, 0.8, 0.8]]}, "", 0.45],
		["ground", O, 7.6, 10.6, "ashlar"], ["story", Vector3(0, 3.2, 0), 7.6, 10.6, "r", 3.2], ["band", Vector3(0, 3.2, 0), 8.0, 11.0],
		["box", Vector3(0, 3.3, 0), 7.9, 10.9, 2.9, "plaster", {"f": [["gate", 0, 0, 1.8, 2.2], ["shut", -2.6, 0.9, 0.9, 1.2], ["shut", 2.6, 0.9, 0.9, 1.2]], "b": [["shut", 0, 0.9, 0.9, 1.2]], "l": [["shut", -3, 0.9, 0.9, 1.2], ["shut", 0, 0.9, 0.9, 1.2], ["shut", 3, 0.9, 0.9, 1.2]], "r": [["shut", -3, 0.9, 0.9, 1.2], ["shut", 0, 0.9, 0.9, 1.2], ["shut", 3, 0.9, 0.9, 1.2]]}, "brick_red", 0.36],
		["corners", O, 8.0, 11.0, 3.0], ["corners", Vector3(0, 3.35, 0), 7.9, 10.9, 2.7],
		["story", Vector3(0, 6.2, 0), 7.5, 10.5, "l", 2.95], ["band", Vector3(0, 6.2, 0), 7.9, 10.9],
		["gable", Vector3(0, 6.3, 0), 7.9, 10.9, 5.6, "tiles", "plaster", "brick_red", 0.35, false, [1.8, 2.2]],
		["hoist", Vector3(0, 10.35, -6.0), 7.2, true],
		["row", "barrel", Vector3(-3.2, 0.51, 4.4), Vector3(0.8, 0, 0), 2, Vector3(0.66, 0.9, 0.66)], ["goods", Vector3(-2.8, 0.06, 0.0), 1], ["goods", Vector3(-2.4, 0.06, -3.2), 2], ["goods", Vector3(1.2, 3.36, 1.5), 1], ["goods", Vector3(1.4, 6.36, 2.0), 1]],
		"spots": [["load", Vector3(1.0, 0.1, -2.0), 0.0]]},
	"port_office": {"n": "Контора порта", "size": Vector2(7.2, 7.2), "plot": Vector2(9, 11), "tall": 10.0, "floors": 2, "do": [
		["box", O, 6.8, 6.8, 3.0, "ashlar", {"f": [["door", 0, 0, 1.1, 2.0], ["win", -2.1, 0.95, 0.9, 1.3], ["win", 2.1, 0.95, 0.9, 1.3]], "b": [["win", -1.8, 0.95, 0.9, 1.3]], "l": [["win", 1.5, 0.95, 0.9, 1.3], ["win", -1.2, 0.95, 0.9, 1.3]], "r": [["win", 1.9, 0.95, 0.9, 1.3]]}, "", 0.4],
		["ground", O, 6.4, 6.4], ["story", Vector3(0, 3.0, 0), 6.4, 6.4, "r", 3.0], ["band", Vector3(0, 3.0, 0), 6.8, 6.8],
		["box", Vector3(0, 3.1, 0), 6.7, 6.7, 2.7, "plaster", {"f": [["win", -2.1, 0.8, 0.9, 1.3], ["door", 0, 0, 1.0, 2.0], ["win", 2.1, 0.8, 0.9, 1.3]], "b": [["win", -1.8, 0.8, 0.9, 1.3], ["win", 1.0, 0.8, 0.9, 1.3]], "l": [["win", 0, 0.8, 0.9, 1.3]], "r": [["win", 0, 0.8, 0.9, 1.3]]}, "bcd3c4", 0.34],
		["corners", O, 6.8, 6.8, 2.8], ["corners", Vector3(0, 3.15, 0), 6.7, 6.7, 2.5],
		["balcony", Vector3(0, 3.1, -3.55), 2.6, 1.0], ["band", Vector3(0, 5.75, 0), 6.7, 6.7], ["beams", Vector3(0, 5.8, 0), 6.4, 6.5, 3],
		["hip", Vector3(0, 5.8, 0), 6.7, 6.7, 2.7, "tiles", 0.4], ["flagpole", Vector3(0, 8.0, 0), 3.0, "4a6f9a"],
		["chimney", Vector3(-2.75, 0.06, 2.8), 8.4], ["lampwall", Vector3(-0.95, 2.1, -3.74)]],
		"spots": [["clerk", Vector3(-1.6, 0.1, 1.7), 0.0]]},
	"customs": {"n": "Таможня", "size": Vector2(10.8, 8.4), "plot": Vector2(13, 13), "tall": 12.5, "floors": 2, "do": [
		["box", O, 10.4, 8.0, 3.4, "ashlar", {"f": [["oarch", -3.3, 0, 1.9, 2.8], ["oarch", 0, 0, 2.1, 2.8], ["oarch", 3.3, 0, 1.9, 2.8]], "b": [["win", -3, 1.0, 0.9, 1.4], ["door", 0, 0, 1.1, 2.0]], "l": [["win", -1.6, 1.0, 0.9, 1.4]]}, "", 0.45],
		["wall", Vector3(0, 0, -1.9), 9.9, 3.2, "plaster", [["gate", 0, 0, 2.0, 2.3], ["win", -3.3, 0.9, 1.0, 1.4], ["win", 3.3, 0.9, 1.0, 1.4]], -1, LIME, 0.34],
		["ground", O, 10.0, 7.6, "ashlar"], ["story", Vector3(0, 3.4, 0), 9.9, 7.5, "r", 3.4], ["band", Vector3(0, 3.4, 0), 10.4, 8.0],
		["box", Vector3(0, 3.5, 0), 10.3, 7.9, 3.0, "plaster", {"f": [["win", -4.0, 0.8, 0.95, 1.6], ["win", -2.0, 0.8, 0.95, 1.6], ["win", 0, 0.8, 0.95, 1.6], ["win", 2.0, 0.8, 0.95, 1.6], ["win", 4.0, 0.8, 0.95, 1.6]], "b": [["win", -3, 0.8, 0.95, 1.6], ["win", 0, 0.8, 0.95, 1.6]], "l": [["win", -1.8, 0.8, 0.95, 1.6], ["win", 1.8, 0.8, 0.95, 1.6]], "r": [["win", -1.8, 0.8, 0.95, 1.6], ["win", 1.8, 0.8, 0.95, 1.6]]}, "f3bb9b", 0.36],
		["corners", O, 10.4, 8.0, 3.2], ["corners", Vector3(0, 3.55, 0), 10.3, 7.9, 2.8], ["band", Vector3(0, 6.45, 0), 10.3, 7.9], ["beams", Vector3(0, 6.5, 0), 9.9, 7.7, 4],
		["hip", Vector3(0, 6.5, 0), 10.3, 7.9, 3.0, "tiles", 0.45], ["cupola", Vector3(0, 9.4, 0), 1.5, 1.4, 1.3, false], ["flagpole", Vector3(0, 11.9, 0), 1.8, "c94f3a"],
		["pediment", Vector3(0, 6.5, -4.05), 4.4, 1.3],
		["scales", Vector3(-3.2, 0.06, 1.4)], ["goods", Vector3(1.6, 0.06, 2.4), 1], ["goods", Vector3(-3.6, 0.06, -3.0), 2]],
		"spots": [["clerk", Vector3(-2.0, 0.1, 1.4), 1.57]]},
	"boatshed": {"n": "Лодочный сарай", "size": Vector2(7.8, 13.4), "plot": Vector2(10, 17), "tall": 8.0, "floors": 1, "do": [
		["studs", O, 7.4, 13.0, 3.2, []], ["siding", O, 7.4, 13.0, 3.2, "lrb"],
		["ties", Vector3(0, 3.2, 0), 7.4, 13.0, 4],
		["gable", Vector3(0, 3.3, 0), 7.4, 13.0, 3.6, "roof", "boards", "", 0.5],
		["slip", Vector3(0, 0, -0.5), 6.4], ["thing", "workbench", Vector3(-2.9, 0.43, 4.6), Vector3(1.4, 0.86, 0.7), PI * 0.5], ["pile", Vector3(2.9, 0, 3.2), 4.5]],
		"spots": [["build", Vector3(-1.75, 0.05, 0.6), -1.57], ["build", Vector3(1.75, 0.05, -2.0), 1.57]]},
	"ropewalk": {"n": "Канатный двор", "size": Vector2(32.4, 5.0), "plot": Vector2(34, 8), "tall": 5.4, "floors": 1, "do": [
		["studs", O, 32.0, 4.6, 2.5, [-16.0, -12.0, -8.0, -4.0, 0.0, 4.0, 8.0, 12.0, 16.0]], ["siding", O, 32.0, 4.6, 2.5, "lrb"], ["rail2", Vector3(0, 0, -2.3), 32.0, [-14.0, 14.0]],
		["ties", Vector3(0, 2.5, 0), 32.0, 4.6, 7],
		["gable", Vector3(0, 2.6, 0), 4.6, 32.0, 1.9, "roof", "boards", "", 0.5, true],
		["strands", Vector3(0, 0, 0.4), 28.0], ["thing", "barrel", Vector3(-15.0, 0.45, 1.5), Vector3(0.66, 0.9, 0.66), 0.2], ["coils", Vector3(15.0, 0.0, 1.4)]],
		"spots": [["rope", Vector3(-9.0, 0.05, -0.6), PI], ["rope", Vector3(6.0, 0.05, -0.6), PI]]},
	"barracks": {"n": "Казарма", "size": Vector2(16.4, 7.4), "plot": Vector2(19, 11), "tall": 10.4, "floors": 2, "do": [
		["box", O, 16.0, 7.0, 2.9, "ashlar", {"f": [["win", -6.4, 0.95, 0.85, 1.2], ["win", -4.4, 0.95, 0.85, 1.2], ["win", -2.4, 0.95, 0.85, 1.2], ["door", 0, 0, 1.2, 2.0], ["win", 2.4, 0.95, 0.85, 1.2], ["win", 4.4, 0.95, 0.85, 1.2], ["win", 6.4, 0.95, 0.85, 1.2]], "b": [["win", -6, 0.95, 0.85, 1.2], ["win", -2, 0.95, 0.85, 1.2], ["win", 2, 0.95, 0.85, 1.2]], "l": [["win", 0, 0.95, 0.85, 1.2]], "r": [["win", 2.3, 0.95, 0.85, 1.2]]}, "", 0.42],
		["ground", O, 15.6, 6.6], ["story", Vector3(0, 2.9, 0), 15.6, 6.6, "r", 2.9], ["band", Vector3(0, 2.9, 0), 16.0, 7.0],
		["wall", Vector3(-3.4, 0, 0), 6.6, 2.75, "plaster", [["door", 1.2, 0, 1.0, 2.0]], 1, LIME, 0.2, PI * 0.5], ["wall", Vector3(3.4, 0, 0), 6.6, 2.75, "plaster", [["door", 1.2, 0, 1.0, 2.0]], 1, LIME, 0.2, PI * 0.5],
		["box", Vector3(0, 3.0, 0), 15.9, 6.9, 2.6, "plaster", {"f": [["win", -6.4, 0.85, 0.85, 1.2], ["win", -4.4, 0.85, 0.85, 1.2], ["win", -2.4, 0.85, 0.85, 1.2], ["win", 0, 0.85, 0.85, 1.2], ["win", 2.4, 0.85, 0.85, 1.2], ["win", 4.4, 0.85, 0.85, 1.2], ["win", 6.4, 0.85, 0.85, 1.2]], "b": [["win", -6, 0.85, 0.85, 1.2], ["win", -2, 0.85, 0.85, 1.2], ["win", 2, 0.85, 0.85, 1.2]], "l": [["win", 0, 0.85, 0.85, 1.2]], "r": [["win", 0, 0.85, 0.85, 1.2]]}, "ecd27c", 0.36],
		["corners", O, 16.0, 7.0, 2.7], ["corners", Vector3(0, 3.05, 0), 15.9, 6.9, 2.4], ["band", Vector3(0, 5.55, 0), 15.9, 6.9], ["beams", Vector3(0, 5.6, 0), 15.5, 6.7, 6],
		["hip", Vector3(0, 5.6, 0), 15.9, 6.9, 3.0, "tiles", 0.45], ["chimney", Vector3(-4.0, 0.06, 2.9), 8.7], ["chimney", Vector3(4.0, 0.06, 2.9), 8.7],
		["porch", Vector3(0, 0, -3.72), 2.6, 1.3, 2.3], ["pikes", Vector3(-3.4, 0.0, -4.05)]],
		"spots": [["guard", Vector3(-1.7, -0.05, -4.5), 0.0]]},
	"guardhouse": {"n": "Караульня", "size": Vector2(6.8, 6.4), "plot": Vector2(9, 9), "tall": 6.4, "floors": 1, "do": [
		["box", Vector3(0, 0, 0.8), 6.4, 4.4, 2.7, "ashlar", {"f": [["door", 0, 0, 1.0, 2.0], ["grille", -2.0, 1.05, 0.8, 0.9], ["grille", 2.0, 1.05, 0.8, 0.9]], "l": [["grille", 0, 1.05, 0.8, 0.9]], "r": [["grille", 0, 1.05, 0.8, 0.9]], "b": [["grille", 0, 1.3, 0.8, 0.7]]}, "", 0.4],
		["ground", Vector3(0, 0, 0.8), 6.0, 4.0], ["ground", Vector3(0, 0, -2.2), 6.4, 1.6, "ashlar"],
		["arcade", Vector3(0, 0, -2.8), 6.4, 2.7, 3],
		["ties", Vector3(0, 2.65, 0), 6.4, 6.0, 1], ["hip", Vector3(0, 2.75, 0), 6.4, 6.0, 2.3, "roof2", 0.4], ["chimney", Vector3(2.55, 0.06, 2.4), 5.6],
		["pikes", Vector3(-2.2, 0.06, -1.85)], ["lampwall", Vector3(0.95, 2.0, -1.76)], ["thing", "bench", Vector3(1.9, 0.29, -1.95), Vector3(1.4, 0.46, 0.34), 0.0], ["flagpole", Vector3(0, 4.8, 0), 1.8, "c94f3a"]],
		"spots": [["guard", Vector3(-1.0, 0.1, -3.4), 0.0]]},
	"gate": {"n": "Городские ворота", "size": Vector2(9.4, 5.4), "plot": Vector2(9.4, 8), "tall": 11.5, "floors": 2, "do": [
		["turrets", 3.1, 2.9, 5.0, 7.2],
		["box", Vector3(0, 3.9, 0), 3.4, 4.2, 3.0, "ashlar", {"f": [["slit", -0.8, 1.0, 0.4, 1.1], ["slit", 0.8, 1.0, 0.4, 1.1]], "b": [["win", 0, 1.0, 0.9, 1.1]], "skip": "lr"}, "", 0.6],
		["span", Vector3(0, 3.1, -2.1), 3.6, 0.8, 0.6], ["span", Vector3(0, 3.1, 2.1), 3.6, 0.8, 0.6], ["deck", Vector3(0, 3.9, 0), 3.5, 3.6, 0.0],
		["leaves", Vector3(0, 0, -1.7), 3.5, 3.0], ["ground", O, 3.5, 5.0, "ashlar"],
		["hip", Vector3(0, 6.9, 0), 3.5, 4.4, 1.9, "tiles", 0.2],
		["lampwall", Vector3(-1.95, 2.3, -2.62)], ["lampwall", Vector3(1.95, 2.3, -2.62)], ["flagpole", Vector3(-3.1, 10.0, 0), 1.8, "c94f3a"], ["flagpole", Vector3(3.1, 10.0, 0), 1.8, "c94f3a"]],
		"spots": [["guard", Vector3(-1.25, 0.1, -3.2), 0.0], ["guard", Vector3(1.25, 0.1, -3.2), 0.0]]},
	"tower": {"n": "Башня", "size": Vector2(SLOT, 5.6), "plot": Vector2(SLOT, 7), "tall": 14.0, "floors": 3, "do": [
		["box", O, 5.4, 5.4, 4.6, "ashlar", {"f": [["door", 0, 0, 1.0, 2.0]], "b": [["slit", 0, 1.6, 0.4, 1.2]]}, "", 0.7], ["wings", 2.76],
		["box", Vector3(0, 4.6, 0), 5.2, 5.2, 4.2, "ashlar", {"f": [["slit", 0, 1.0, 0.4, 1.3]], "b": [["slit", 0, 1.0, 0.4, 1.3]], "l": [["slit", 0, 1.0, 0.4, 1.3]], "r": [["slit", 0, 1.0, 0.4, 1.3]]}, "", 0.6],
		["ground", O, 4.6, 4.6, "ashlar"], ["deck", Vector3(0, 4.5, 0), 4.6, 4.6, 1.2], ["rungs", Vector3(1.6, 0.06, 1.95), 4.5], ["rungs", Vector3(1.6, 4.5, 1.95), 4.4],
		["corners", O, 5.7, 5.7, 4.65], ["corners", Vector3(0, 4.65, 0), 5.5, 5.5, 4.0],
		["parapet", Vector3(0, 8.8, 0), 6.0], ["posts4", Vector3(0, 8.9, 0), 4.6, 2.5], ["hip", Vector3(0, 11.4, 0), 5.0, 5.0, 2.8, "tiles", 0.35], ["flagpole", Vector3(0, 13.9, 0), 1.6, "c94f3a"]],
		"spots": [["guard", Vector3(1.4, 0.1, -3.4), 0.0]]},
	"wall": {"n": "Городская стена", "size": Vector2(8.0, 2.4), "plot": Vector2(8, 4), "tall": 5.6, "floors": 1, "do": [["curtain", 8.0, 2.4, 4.3]], "spots": []},
	"rampart": {"n": "Вал", "size": Vector2(8.0, 4.6), "plot": Vector2(8, 6), "tall": 3.6, "floors": 1, "do": [["bank", 8.0, 4.6, 2.0]], "spots": []},
	"school": {"n": "Школа", "size": Vector2(8.8, 6.8), "plot": Vector2(11, 11), "tall": 8.0, "floors": 1, "do": [
		["box", O, 8.4, 6.4, 3.0, "wall", {"f": [["door", -2.9, 0, 1.0, 2.0], ["win", -0.6, 0.9, 1.0, 1.2], ["win", 1.2, 0.9, 1.0, 1.2], ["win", 3.0, 0.9, 1.0, 1.2]], "b": [["win", -0.6, 0.9, 1.0, 1.2], ["win", 1.2, 0.9, 1.0, 1.2]], "r": [["win", -0.9, 0.9, 1.0, 1.2]], "l": [["win", -1.4, 1.05, 0.7, 0.9]]}],
		["ground", O, 8.1, 6.1], ["wall", Vector3(-1.75, 0, 0), 6.0, 2.8, "plaster", [["door", 1.4, 0, 1.0, 2.0]], 1, LIME, 0.2, PI * 0.5],
		["gable", Vector3(0, 3.0, 0), 6.4, 8.4, 2.9, "roof", "end", "", 0.45, true], ["cupola", Vector3(-2.6, 5.7, 0), 0.95, 1.0, 1.0, false, "bell"], ["chimney", Vector3(4.25, 3.0, 0.9), 3.6],
		["porch", Vector3(-2.9, 0, -3.42), 2.0, 1.2, 2.3],
		["board", Vector3(3.96, 1.6, -1.0)]],
		"spots": [["teach", Vector3(3.4, 0.1, 0.4), 1.57]]},
	"infirmary": {"n": "Лечебница", "size": Vector2(13.4, 8.6), "plot": Vector2(16, 13), "tall": 8.6, "floors": 1, "do": [
		["box", Vector3(0, 0, 0.8), 13.0, 6.2, 3.0, "wall", {"f": [["win", -5.2, 0.9, 0.9, 1.2], ["win", -2.7, 0.9, 0.9, 1.2], ["door", 0, 0, 1.2, 2.0], ["win", 2.7, 0.9, 0.9, 1.2], ["win", 5.2, 0.9, 0.9, 1.2]], "b": [["win", -5.2, 0.9, 0.9, 1.2], ["win", -2.7, 0.9, 0.9, 1.2], ["win", 0, 0.9, 0.9, 1.2], ["win", 2.7, 0.9, 0.9, 1.2], ["win", 5.2, 0.9, 0.9, 1.2]], "l": [["win", 0, 0.9, 0.9, 1.2]], "r": [["win", 0, 0.9, 0.9, 1.2]]}],
		["ground", Vector3(0, 0, 0.8), 12.7, 5.9], ["ground", Vector3(0, 0, -3.2), 13.0, 1.6],
		["wall", Vector3(-1.5, 0, 0.8), 5.9, 2.85, "plaster", [["door", 1.4, 0, 1.0, 2.0]], 1, LIME, 0.2, PI * 0.5], ["wall", Vector3(1.5, 0, 0.8), 5.9, 2.85, "plaster", [["door", 1.4, 0, 1.0, 2.0]], 1, LIME, 0.2, PI * 0.5],
		["ties", Vector3(0, 2.9, 0.8), 13.0, 6.2, 5],
		["gable", Vector3(0, 3.0, 0.8), 6.2, 13.0, 2.9, "roof", "end", "", 0.3, true], ["veranda", Vector3(0, 0, -2.3), 13.0, 1.8, 2.75, 2.3],
		["cupola", Vector3(0, 5.7, 0.8), 1.1, 1.1, 1.2, true], ["chimney", Vector3(-6.55, 3.0, 1.6), 3.7], ["chimney", Vector3(6.55, 3.0, 1.6), 3.7],
["thing", "table", Vector3(0, 0.44, 2.6), Vector3(1.3, 0.76, 0.8), 0.0]],
		"spots": [["heal", Vector3(-0.3, 0.1, 1.7), PI]]}}

## Комнаты, которые обставляет Rooms: [назначение, середина пола, половина размера внутри стен, потолок, вход: door - порог, hatch - лаз, без огня].
const ROOMS: Dictionary = {
	"tavern": [["live", Vector3(-0.62, 2.80, 0), Vector2(3.12, 2.84), 2.4, "hatch", Vector2(3.1, 2.3), true]],
	"inn": [["bed", Vector3(-4.145, 2.80, 1.82), Vector2(1.295, 1.02), 2.4, "door", Vector3(-4.4, 2.80, 0.75), true], ["bed", Vector3(-1.475, 2.80, 1.82), Vector2(1.275, 1.02), 2.4, "door", Vector3(-1.5, 2.80, 0.75), true],
		["bed", Vector3(-4.145, 2.80, -1.82), Vector2(1.295, 1.02), 2.4, "door", Vector3(-4.4, 2.80, -0.75), true], ["bed", Vector3(-1.475, 2.80, -1.82), Vector2(1.275, 1.02), 2.4, "door", Vector3(-1.5, 2.80, -0.75), true]],
	"townhall": [["office", Vector3(-0.6, 0.06, 1.21), Vector2(4.65, 3.04), 3.2, "door", Vector3(0, 0.06, -2.0)], ["hall", Vector3(-0.575, 3.60, 0), Vector2(4.625, 4.2), 3.1, "hatch", Vector2(4.6, 3.0), true]],
	"port_office": [["office", Vector3(-0.575, 0.06, 0), Vector2(2.625, 3.2), 2.7, "door", Vector3(0, 0.06, -3.4)], ["parlour", Vector3(-0.565, 3.10, 0), Vector2(2.615, 3.18), 2.4, "hatch", Vector2(2.6, 2.0), true]],
	"customs": [["store", Vector3(-0.5875, 0.06, 1.0225), Vector2(4.3875, 2.7525), 3.1, "door", Vector3(0, 0.06, -1.9), true], ["office", Vector3(-0.585, 3.50, 0), Vector2(4.385, 3.77), 2.7, "hatch", Vector2(4.4, 2.6), true]],
	"barracks": [["guard", Vector3(-5.645, 0.06, 0), Vector2(2.145, 3.29), 2.6, "door", Vector3(-3.4, 0.06, -1.2)], ["guard", Vector3(-0.56, 3.0, 0), Vector2(7.21, 3.27), 2.3, "hatch", Vector2(7.2, 2.1), true]],
	"guardhouse": [["guard", Vector3(0, 0.06, 0.8), Vector2(3.0, 2.0), 2.4, "door", Vector3(0, 0.06, -1.4)]],
	"school": [["school", Vector3(1.195, 0.06, 0), Vector2(2.845, 3.04), 2.7, "door", Vector3(-1.75, 0.06, -1.4)]],
	"infirmary": [["ward", Vector3(-3.97, 0.06, 0.8), Vector2(2.37, 2.94), 2.7, "door", Vector3(-1.5, 0.06, -0.6)], ["ward", Vector3(3.97, 0.06, 0.8), Vector2(2.37, 2.94), 2.7, "door", Vector3(1.5, 0.06, -0.6)]]}

## Что в срубном краю строят иначе.
const SLOT := 8.0  # место одного звена городской стены, см. Layout._wall
const TWIN: Dictionary = {"windmill": "windmill_post"}
const TIMBER: Array[String] = ["church_wood", "windmill_post"]  # рубленые и в каменном городе


# --- ключи


static func is_key(key: String) -> bool:
	return key.length() > 2 and key[0] == "p" and key.contains(".")


## Вид постройки по ключу, с учётом развалин и строек (Ruins пишет "p~2forge.wood").
static func kind(key: String) -> String:
	var k := Ruins.plain(key).substr(1).get_slice(".", 0)
	return TWIN.get(k, k) if make_of(key) in ["wood", "thatch"] else k


static func make_of(key: String) -> String:
	var s := key.get_slice(".", 1)
	return s if MAKE.has(s) else "thatch"


static func key_of(k: String, style: String) -> String:
	return "p%s.%s" % [k, "thatch" if style in ["tent", "stilt"] else style]


static func size_of(key: String) -> Vector2:
	return T[kind(key)].size


## Участок целиком: ширина вдоль улицы и глубина со ступенями, двором и размахом крыльев.
static func plot(key: String) -> Vector2:
	return T[kind(key)].plot


## Не в ряд с домами: мельница на ветру или у воды.
static func apart(key: String) -> bool:
	return T[kind(key)].get("apart", false)


static func tall_of(key: String) -> float:
	return T[kind(key)].tall


static func floors(key: String) -> int:
	return T[kind(key)].floors


static func title(key: String) -> String:
	return Lang.t(T[kind(key)].n)


## Рабочие места в осях постройки: [{do, at, yaw}].
static func spots(key: String) -> Array:
	return (T[kind(key)].spots as Array).map(func(q: Array) -> Dictionary: return {"do": q[0], "at": q[1], "yaw": q[2]})


## Где у таверны и постоялого двора зал: по этой точке живёт Tavern. INF - зала нет.
static func pub(key: String) -> Vector3:
	for q: Array in T[kind(key)].do:
		if q[0] == "pub":
			return q[1]
	return Vector3.INF


## Детали постройки, каждый раз своей копией: вызвавший их двигает и помечает.
static func pieces(key: String) -> Array:
	key = Ruins.plain(key)
	_lock.lock()
	var got: Array = _kept.get(key, [])
	_lock.unlock()
	if got.is_empty():
		got = _draft(key)
		_lock.lock()
		_kept[key] = got
		_lock.unlock()
	return got.map(func(q: Array) -> Array: return [q[0], q[1], q[2], (q[3] as Dictionary).duplicate()])


static var _kept := {}
static var _lock := Mutex.new()
static var _busy := false


## Сложен ли чертёж: обставить большой дом - полсекунды, в главном потоке это рывок. Нет - складывает рабочий поток, спросят ещё раз.
static func ready(key: String) -> bool:
	key = Ruins.plain(key)
	_lock.lock()
	var has := _kept.has(key)
	_lock.unlock()
	if not has and not _busy:
		_busy = true
		G.job(func() -> void:
			pieces(key)
			(func() -> void: _busy = false).call_deferred(), false, Vector3.INF, false)
	return has


static func _draft(key: String) -> Array:
	var k := Kit_.new("wood" if kind(key) in TIMBER else make_of(key))
	for q: Array in T[kind(key)].do:
		k.callv(q[0], q.slice(1))
	var rooms := []
	for r: Array in ROOMS.get(kind(key), []):
		rooms.append({"use": r[0], "c": r[1], "half": r[2], "high": r[3], r[4]: r[5], "cold": r.size() > 6})
	if not rooms.is_empty():
		var free := spots(key).map(func(s: Dictionary) -> Vector3: return s.at)
		var pipes := (T[kind(key)].do as Array).filter(func(q: Array) -> bool: return q[0] == "chimney")
		for r: Dictionary in rooms:
			# Очаг ставят к той трубе, что приходится на эту комнату.
			for q: Array in pipes:
				var at := Vector2(q[1].x, q[1].z)
				if Rect2(Vector2(r.c.x, r.c.z) - r.half, (r.half as Vector2) * 2.0).grow(0.45).has_point(at):
					r.at_fire = at
		var fit := Rooms.fill(k.out, rooms, WAYS[make_of(key)], 1, absi(hash(key)), free)
		var top := 0.0
		for q: Array in pipes:
			top = maxf(top, float(q[1].y) + float(q[2]))
		for e: Array in fit:
			if not (e[3] as Dictionary).has("fire") or WAYS[make_of(key)] == "stilt":
				continue
			var t: Transform3D = e[1]
			var at := t.origin + (t.basis.z * 0.20 + t.basis.x * 0.18 if e[0] == "stove" else t.basis.z * 0.27)
			if not pipes.any(func(q: Array) -> bool: return Vector2(q[1].x - at.x, q[1].z - at.z).length() < 1.05):
				var from := (HouseBuild.STOVE if e[0] == "stove" else HouseBuild.HOOD) + t.origin.y - 0.04
				k.stack(Vector3(at.x, from, at.z), 0.62, 0.62 if e[0] == "stove" else 0.50, maxf(top if top > 0.0 else _peak(k.out) + 0.6, from + 1.0) - from, "c98a68")
		k.out.append_array(fit)
	return k.out


## Верх самой высокой детали.
static func _peak(list: Array) -> float:
	var y := 0.0
	for q: Array in list:
		y = maxf(y, (q[1] as Transform3D).origin.y + (q[2] as Vector3).y * 0.5)
	return y


## Цоколь плитами не длиннее шести метров: одной большой плиты соседи издалека не «чувствуют», см. Structure.near. Верх на нуле.
static func plinth(s: Vector2, h: float, z := 0.0) -> Array:
	var out := []
	var nx := maxi(1, ceili(s.x / 6.0))
	var nz := maxi(1, ceili(s.y / 6.0))
	for i in nx:
		for j in nz:
			out.append(["ashlar", Transform3D(Basis.IDENTITY, Vector3(((i + 0.5) / nx - 0.5) * s.x, -h * 0.5, z + ((j + 0.5) / nz - 0.5) * s.y)), Vector3(s.x / nx, h, s.y / nz), {}])
	return out


## Поставить постройку в мир целиком: для кадров и проверок. {ids, box - габарит в мире, inside - точка внутри, look - куда оттуда смотреть}.
static func stand(k: String, t: Transform3D, style := "stone") -> Dictionary:
	var key := key_of(k, style)
	var s := size_of(key)
	var ids := []
	for q: Array in plinth(Vector2(s.x + 0.3, s.y + 1.8), 1.2, -0.75) + pieces(key):
		var data: Dictionary = (q[3] as Dictionary).duplicate()
		data.folk = 1
		if q[0] in ["barrel", "shelf", "chest"]:
			data.items = []
		G.build.aloft = (q[1] as Transform3D).origin.y > 0.4
		ids.append(G.build.add(q[0], t * (q[1] as Transform3D), q[2], data, true))
	G.build.aloft = false
	var box := t * AABB(Vector3(-s.x * 0.5, 0, -s.y * 0.5), Vector3(s.x, tall_of(key), s.y))
	# Внутрь заглядываем от входа: на полтора шага за самой передней дверью.
	var door := Vector3(0, 0, -s.y * 0.5)
	var far := 1e9
	for q: Array in pieces(key):
		var o := (q[1] as Transform3D).origin
		if q[0] == "door" and absf((q[1] as Transform3D).basis.x.x) > 0.9 and o.y - (q[2] as Vector3).y * 0.5 < 3.2 and o.z < far and o.z < s.y * 0.3 and o.y < 4.2:
			far = o.z
			door = o - Vector3(0, (q[2] as Vector3).y * 0.5, 0)
	return {"ids": ids, "box": box, "inside": t * (door + Vector3(0, 1.62, 0.75)), "look": t * Vector3(lerpf(door.x, 0.0, 0.8), door.y + 0.9, s.y * 0.42)}


# --- приёмы


class Kit_:
	var out: Array = []
	var m: Dictionary

	func _init(style: String) -> void:
		m = MAKE[style]

	## Название материала из таблицы - в настоящий: "wall", "roof", "end" у каждого края свои.
	func mat(s: String) -> String:
		match s:
			"wall", "roof", "end":
				return m[s]
			"up2":
				return "log" if m.wall == "log" else "plaster"
			"crib":
				return "log" if m.wall == "log" else "plank"
			"roof2":
				return "tiles" if m.roof == "tiles" else "shingle"
			"boards":
				return "plank"
		return s

	func hue(s: String, paint: String) -> String:
		return paint if paint != "" else str(m.paint) if s in ["wall", "end", "up2"] and mat(s) == "plaster" else ""

	func put(item: String, at: Vector3, s: Vector3, yaw := 0.0, data: Dictionary = {}) -> void:
		out.append([item, Transform3D(Basis(Vector3.UP, yaw), at), s, data.duplicate()])

	func post(at: Vector3, h: float, w: float, item := "beam", data: Dictionary = {}) -> void:
		out.append([item, Transform3D(Basis(Vector3.BACK, PI * 0.5), at + Vector3(0, h * 0.5, 0)), Vector3(h, w, w), data.duplicate()])

	## Брус из точки в точку.
	func bar(a: Vector3, b: Vector3, w: float, data: Dictionary = {}, item := "beam") -> void:
		var x := (b - a).normalized()
		var z := x.cross(Vector3.UP if absf(x.y) < 0.95 else Vector3.BACK).normalized()
		out.append([item, Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5), Vector3(a.distance_to(b), w, w), data.duplicate()])

	func tint(c: String, more: Dictionary = {}) -> Dictionary:
		var d := more.duplicate()
		if c != "":
			d.paint = c
		return d

	func lay(at: Vector3, list: Array) -> void:
		for q: Array in list:
			q[1] = Transform3D(Basis.IDENTITY, at) * (q[1] as Transform3D)
			out.append(q)

	# --- стены

	## Короб из четырёх стен: середины стен на сторонах w x d. holes: сторона -> [вид, x, низ, ширина, высота]; "skip" - каких стен нет.
	## f фасад, b зад, l и r бока: у боков x идёт к фасаду.
	func box(at: Vector3, w: float, d: float, h: float, s: String, holes: Dictionary = {}, paint := "", th := 0.32) -> void:
		var no: String = holes.get("skip", "")
		for side: String in ["f", "b", "l", "r"]:
			if side in no:
				continue
			var e := -1.0 if side in ["f", "l"] else 1.0
			var flank := side in ["l", "r"]
			var t := Transform3D(Basis(Vector3.UP, PI * 0.5) if flank else Basis.IDENTITY, at + (Vector3(e * w * 0.5, 0, 0) if flank else Vector3(0, 0, e * d * 0.5)))
			_side(t, d if flank else w, h, s, holes.get(side, []), int(e), hue(s, paint), th, flank)

	## Одна стена сама по себе: перегородка или отступивший фасад.
	func wall(at: Vector3, w: float, h: float, s: String, holes: Array, face: int, paint: String, th: float, yaw := 0.0) -> void:
		_side(Transform3D(Basis(Vector3.UP, yaw), at), w, h, s, holes, face, paint, th, false, false)

	func _side(t: Transform3D, w: float, h: float, s: String, holes: Array, face: int, paint: String, th: float, flank: bool, corner := true) -> void:
		var item := mat(s)
		var cut := []
		var logs := item == "log"
		var off := 0.15 if logs and flank else 0.0
		for q: Array in holes:
			var y0: float = q[2]
			var y1 := y0 + (DOOR + 0.03 if q[0] == "door" else float(q[4]))
			if logs and y0 > 0.1:
				y0 = off + roundf((y0 - off) / 0.3) * 0.3
				y1 = off + roundf((y1 - off) / 0.3) * 0.3
			cut.append([float(q[1]) - float(q[3]) * 0.5, float(q[1]) + float(q[3]) * 0.5, y0, y1])
		var wide := w + ((th if not flank else -th) if corner else 0.0)
		var list: Array
		if logs:
			th = 0.32
			list = Blueprint._wall("log", w + (0.44 if corner else 0.0), h, cut, off)
			if off > 0.0:
				# Полбревна внизу боковых стен: венцы сходятся в углах вперевязку. Под дверью его нет.
				for sp: Array in _spans(w + 0.44, cut):
					list.append(Blueprint._p("log", Vector3((sp[0] + sp[1]) * 0.5, off * 0.5, 0), Vector3(sp[1] - sp[0], off, 0.32)))
		elif item == "plank":
			list = _planks(wide, h, cut, paint)
		else:
			list = _courses(item, wide, h, th, cut, paint)
		for q: Array in list:
			q[1] = t * (q[1] as Transform3D)
			if q[0] in ["ashlar", "plaster"]:
				q[3].out = face
			_brick(q)
		out.append_array(list)
		for i in holes.size():
			_fill(t, holes[i], cut[i], face, th, item, paint)

	## Кладка поясами: ряд идёт во всю стену, между проёмами - простенки. Камень выше своей ширины не стоит, его кладут в два ряда.
	func _courses(item: String, w: float, h: float, th: float, cut: Array, paint: String) -> Array:
		var list := []
		var ys := [0.0, h]
		for o: Array in cut:
			for y: float in [o[2], o[3]]:
				if y > 0.05 and y < h - 0.05 and not ys.any(func(q: float) -> bool: return absf(q - y) < 0.05):
					ys.append(y)
		ys.sort()
		for i in ys.size() - 1:
			var a: float = ys[i]
			var b: float = ys[i + 1]
			var spans := [[-w * 0.5, w * 0.5]]
			for o: Array in cut:
				if float(o[2]) > (a + b) * 0.5 or float(o[3]) < (a + b) * 0.5:
					continue
				var next := []
				for q: Array in spans:
					if o[1] <= q[0] or o[0] >= q[1]:
						next.append(q)
						continue
					if float(o[0]) - float(q[0]) > 0.03:
						next.append([q[0], o[0]])
					if float(q[1]) - float(o[1]) > 0.03:
						next.append([o[1], q[1]])
				spans = next
			for q: Array in spans:
				var l: float = q[1] - q[0]
				var nx := maxi(1, ceili(l / 6.0))
				var ny := maxi(1, ceili((b - a) / maxf(0.45, l / nx * 0.96)))
				for x in nx:
					for y in ny:
						list.append(Port._p(item, Vector3(q[0] + (x + 0.5) * l / nx, a + (y + 0.5) * (b - a) / ny, 0), Vector3(l / nx, (b - a) / ny, th), 0.0, Port._tint(paint)))
		return list

	## Длинное - кусками: at - середина, l - вся длина вдоль оси x поворота yaw.
	func long(item: String, at: Vector3, s: Vector3, yaw := 0.0, data: Dictionary = {}) -> void:
		var n := maxi(1, ceili(s.x / 6.5))
		for i in n:
			put(item, at + Basis(Vector3.UP, yaw) * Vector3(((i + 0.5) / n - 0.5) * s.x, 0, 0), Vector3(s.x / n, s.y, s.z), yaw, data)

	## Краска «brick_red» - не краска, а кирпичное лицо, см. Trims.
	func _brick(q: Array) -> void:
		if str(q[3].get("paint", "")).begins_with("brick_"):
			q[3].skin = str(q[3].paint).get_slice("_", 1)
			q[3].erase("paint")

	## Куски стены длиной w вне проёмов, что идут от пола.
	func _spans(w: float, cut: Array) -> Array:
		var list := [[-w * 0.5, w * 0.5]]
		for o: Array in cut:
			if float(o[2]) > 0.05:
				continue
			var next := []
			for s: Array in list:
				if o[1] <= s[0] or o[0] >= s[1]:
					next.append(s)
				else:
					next.append_array([[s[0], o[0]], [o[1], s[1]]])
			list = next
		return list

	## Дощатая стена: полосы досок по брусьям каркаса, с проёмами.
	const LAP := Vector2(0.012, 0.075)  # нахлёст в долях доски: столько срезает круглый угол, с запасом
	func _planks(w: float, h: float, cut: Array, paint: String) -> Array:
		var list := []
		# Углы у доски круглые, и где сходятся четыре, светился бы просвет: доски заходят друг за друга, а чтобы грани не
		# спорили, соседние чуть разной толщины. К проёмам и краям стены не тянутся.
		var solid := func(x: float, y: float) -> bool:
			return absf(x) < w * 0.5 and y > 0.0 and y < h and not cut.any(func(o: Array) -> bool: return x > float(o[0]) and x < float(o[1]) and y > float(o[2]) and y < float(o[3]))
		var no := 0
		var last := INF
		for q: Array in Port.wall("plank", w, h, 0.07, cut, paint):
			var s: Vector3 = q[2]
			var o: Vector3 = (q[1] as Transform3D).origin
			if o.x != last:
				last = o.x
				no += 1
			var n := maxi(1, roundi(s.y / 0.55))
			var tall := s.y / n
			for i in n:
				var y := o.y + ((i + 0.5) / n - 0.5) * s.y
				var lap := Vector2(s.x * LAP.x, tall * LAP.y)
				var a := o.x - s.x * 0.5 - (lap.x if solid.call(o.x - s.x * 0.5 - 0.01, y) else 0.0)
				var b := o.x + s.x * 0.5 + (lap.x if solid.call(o.x + s.x * 0.5 + 0.01, y) else 0.0)
				var c := y - tall * 0.5 - (lap.y if solid.call(o.x, y - tall * 0.5 - 0.01) else 0.0)
				var d := y + tall * 0.5 + (lap.y if solid.call(o.x, y + tall * 0.5 + 0.01) else 0.0)
				list.append(["plank", Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3((a + b) * 0.5, (c + d) * 0.5, 0)), Vector3(b - a, 0.07 + 0.006 * (i % 2 + 2 * (no % 2)), d - c), tint(paint, {"nail": true})])
		for x: float in [-w * 0.5 + 0.06, w * 0.5 - 0.06]:
			list.append(["beam", Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x, h * 0.5, 0)), Vector3(h, 0.17, 0.17), {"nail": true}])
		return list

	## Что в проёме: дверь, окно, арка, створки ворот, решётка, бойница.
	func _fill(t: Transform3D, q: Array, c: Array, face: int, th: float, item: String, paint: String) -> void:
		var x: float = q[1]
		var w: float = q[3]
		var y0: float = c[2]
		var h: float = float(c[3]) - y0
		var thick := th + 0.14 if th > 0.2 else 0.30
		var add := func(q_: Array) -> void:
			q_[1] = t * (q_[1] as Transform3D)
			out.append(q_)
		var own: Dictionary = q[5] if q.size() > 5 else {}
		match str(q[0]):
			"door", "gate", "portal":
				var plain := {"style": "plank"} if q[0] != "door" or face > 0 and th < 0.3 else m.door as Dictionary
				for e: Array in Arch.door(Vector3(x, y0, 0), w - 0.02, DOOR if q[0] == "door" else h - 0.04, 0.0 if face < 0 else PI, plain.merged(own, true), thick):
					add.call(e)
				if q[0] == "portal":
					_haunch(t, x, y0 + h, w, item, paint, th, 0.24 * w)
					for s: float in [-1.0, 1.0]:
						out.append(["ashlar", t * Transform3D(Basis.IDENTITY, Vector3(x + s * (w * 0.5 + 0.26), h * 0.5, face * th * 0.62)), Vector3(0.30, h, 0.30), {"paint": LIME, "pipe": true}])
					out.append(["ashlar", t * Transform3D(Basis.IDENTITY, Vector3(x, h + 0.20, face * th * 0.62)), Vector3(w + 1.0, 0.34, 0.36), {"paint": LIME, "pipe": true}])
			"win":
				add.call(Arch.window(Vector3(x, y0 + h * 0.5, 0), w, h, 0.0, face, (m.win as Dictionary).merged(own, true), thick))
			"arch":
				add.call(Arch.window(Vector3(x, y0 + h * 0.5, 0), w, h, 0.0, face, {"lat": "lead", "cap": "arch"}, thick))
			"shut":
				var e := Blueprint._out(Blueprint._fit("shutter", x, y0 + h * 0.5, 0, w, h, 0.0), face)
				e[3].thick = thick
				add.call(e)
			"oarch", "bell":
				_haunch(t, x, y0 + h, w, item, paint, th, 0.27 * w)
			"grille":
				for i in 3:
					out.append(["beam", t * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x + (i - 1) * w * 0.27, y0 + h * 0.5, 0)), Vector3(h + 0.1, 0.05, 0.05), {"paint": IRON, "nail": true}])
				_sill(t, x, y0, w, face, th)

	## Скошенные углы проёма: из прямой перемычки получается арка.
	func _haunch(t: Transform3D, x: float, top: float, w: float, item: String, paint: String, th: float, cut: float) -> void:
		for s: float in [-1.0, 1.0]:
			out.append([item if item != "log" else "beam", t * Transform3D(Basis(Vector3.BACK, PI * 0.25), Vector3(x + s * w * 0.5, top, 0)), Vector3(cut * 1.42, cut * 1.42, th - 0.03), tint(paint, {"nail": true, "pipe": true})])

	func _sill(t: Transform3D, x: float, y: float, w: float, face: int, th: float) -> void:
		out.append(["ashlar", t * Transform3D(Basis.IDENTITY, Vector3(x, y - 0.06, face * (th * 0.5 + 0.03))), Vector3(w + 0.3, 0.12, 0.16), {"paint": LIME, "nail": true}])

	func band(at: Vector3, w: float, d: float) -> void:
		for k in 4:
			var b := Basis(Vector3.UP, k * PI * 0.5)
			var l := (w if k % 2 == 0 else d) + 0.56
			var n := maxi(1, ceili(l / 5.0))
			for i in n:
				out.append(["ashlar", Transform3D(b, at + b * Vector3(((i + 0.5) / n - 0.5) * l, 0, (d if k % 2 == 0 else w) * 0.5 + 0.22)), Vector3(l / n, 0.22, 0.24), {"belt": 1, "nail": true}])

	func corners(at: Vector3, w: float, d: float, h: float) -> void:
		var n := maxi(1, roundi(h / 1.0))
		for i in n:
			for q: Array in Port.quoins(w + 0.36, d + 0.36, i * h / n, h / n, 0.04):
				q[3].nail = true
				q[1] = Transform3D(Basis.IDENTITY, at) * (q[1] as Transform3D)
				out.append(q)

	func frames(at: Vector3, w: float, d: float, h: float) -> void:
		var list := Port.timbers(w + 0.30, d + 0.30, 0.0, h) + Port.girdle(w + 0.30, d + 0.30, 0.0, true)
		for q: Array in list:
			q[3].nail = true
		lay(at, list)

	func buttress(x: float, h: float, zs: Array) -> void:
		for z: float in zs:
			for s: float in [-1.0, 1.0]:
				for i in 6:
					put("ashlar", Vector3(s * (x + 0.38), (i + 0.5) * h / 6.0, z), Vector3(0.8, h / 6.0, 0.7), 0.0, {"pipe": true, "nail": true})
				put("ashlar", Vector3(s * (x + 0.30), h + 0.22, z), Vector3(0.62, 0.44, 0.62), 0.0, {"pipe": true})

	# --- полы и перекрытия

	## Обвязка по верху стен, на которой стоит следующий ярус.
	func ring(at: Vector3, w: float, d: float) -> void:
		for s: float in [-1.0, 1.0]:
			long("beam", at + Vector3(0, 0, s * d * 0.5), Vector3(w + 0.3, 0.13, 0.32), 0.0, {"nail": true})
			long("beam", at + Vector3(s * w * 0.5, 0, 0), Vector3(d - 0.3, 0.13, 0.32), PI * 0.5, {"nail": true})

	func ground(at: Vector3, w: float, d: float, item := "plank") -> void:
		var n := maxi(1, roundi(d / 3.0))
		var nx := maxi(1, roundi(w / 5.0))
		for i in n:
			for j in nx:
				put(item, at + Vector3(((j + 0.5) / nx - 0.5) * w, 0.03, ((i + 0.5) / n - 0.5) * d), Vector3(w / nx - 0.004, 0.06, d / n - 0.004), 0.0, {"cab": 2} if item == "plank" else {"pipe": true})

	func beams(at: Vector3, w: float, d: float, n: int, girth := 0.22) -> void:
		for i in n:
			put("beam", at + Vector3(((i + 0.5) / n - 0.5) * w, -0.01 - girth * 0.5, 0), Vector3(d + 0.2, girth, girth - 0.02), PI * 0.5, {"nail": true})

	func ties(at: Vector3, w: float, d: float, n: int) -> void:
		var long := w > d
		for i in n:
			var k := (i + 0.5) / n - 0.5
			put("beam", at + (Vector3(k * w, 0, 0) if long else Vector3(0, 0, k * d)), Vector3((d if long else w) + 0.1, 0.22, 0.2), PI * 0.5 if long else 0.0, {"nail": true})

	## Перекрытие этажа и лестница у стены: at - верх нижних стен, high - высота этажа. side: у какой стены лестница, пусто - стремянка в углу.
	func story(at: Vector3, w: float, d: float, side: String, high: float) -> void:
		var joists := maxi(3, roundi(w / 1.9))
		beams(at, w, d, joists, 0.32 if d > 8.0 else 0.22)
		if d > 9.0:
			for i in joists:
				post(Vector3(at.x + ((i + 0.5) / joists - 0.5) * w, at.y - high + 0.06, at.z - 0.6), high - 0.37, 0.24)
		var e := -1.0 if side == "l" else 1.0
		var wide := 1.15
		var y := at.y + 0.05
		var edge := at.x + e * (w * 0.5 - wide)  # край проёма
		var mid := edge + e * wide * 0.5
		var n := maxi(1, roundi(d / 3.0))
		for i in n:
			long("plank", Vector3(at.x - e * wide * 0.5, y, at.z + ((i + 0.5) / n - 0.5) * d), Vector3(w - wide, 0.09, d / n - 0.004), 0.0, {"nail": true})
		var back := at.z + d * 0.5
		var top := back - (1.15 if side != "" else 0.0)  # сюда приходит лестница
		var from := top - (high * 1.05 if side != "" else 0.85)
		put("plank", Vector3(mid, y, (at.z - d * 0.5 + from) * 0.5), Vector3(wide, 0.09, from - at.z + d * 0.5), 0.0, {"nail": true})
		if side == "":
			rungs(Vector3(at.x + w * 0.5 - 0.55, at.y - high + 0.06, back - 0.12), high)
			return
		put("plank", Vector3(mid, y, (top + back) * 0.5), Vector3(wide, 0.09, back - top), 0.0, {"nail": true})
		out.append_array(Blueprint.stairs(Vector3(mid, at.y - high + 0.06, from + 0.05), Vector3(mid, at.y + 0.09, top), wide - 0.12))
		rails(Vector3(edge, y + 0.05, from), Vector3(edge, y + 0.05, top), "slat", 3)

	## Площадка с лазом у правого заднего угла: gap - ширина лаза, 0 - сплошная.
	func deck(at: Vector3, w: float, d: float, gap: float, reach := 0.0) -> void:
		var n := 3 if d < 3.6 else 5
		for i in n:
			put("beam", at + Vector3(lerpf(-0.42, 0.5, i / (n - 1.0)) * (w - gap) - gap * 0.5, -0.14 if d < 3.6 else -0.24, 0), Vector3(reach if reach > 0.0 else d + 0.04, 0.28 if d < 3.6 else 0.36, 0.26 if d < 3.6 else 0.32), PI * 0.5, {"nail": true, "cab": 6 if reach > 0.0 else 1})
		if gap <= 0.0:
			put("plank", at + Vector3(0, 0.04, 0), Vector3(w, 0.09, d), 0.0, {"nail": true})
			return
		put("plank", at + Vector3(-gap * 0.5, 0.04, 0), Vector3(w - gap, 0.09, d), 0.0, {"nail": true})
		put("plank", at + Vector3((w - gap) * 0.5, 0.04, -gap * 0.5), Vector3(gap, 0.09, d - gap), 0.0, {"nail": true})

	func rungs(at: Vector3, h: float) -> void:
		var n := ceili(h)
		for i in n:
			put("ladder", at + Vector3(0, (i + 0.5) * h / n, 0), Vector3(0.56, 1.0, 0.08))

	func steps(a: Vector3, b: Vector3, wide: float) -> void:
		out.append_array(Blueprint.stairs(a, b, wide))

	# --- крыши

	## Двускатная: at - середина на верху стен, конёк вдоль z (across - вдоль x), w поперёк конька, l вдоль. hatch - проём [ширина, высота] во фронтоне.
	func gable(at: Vector3, w: float, l: float, rise: float, roof: String, end: String, paint := "", eave := 0.5, across := false, hatch: Array = []) -> void:
		var f := Transform3D(Basis(Vector3.UP, PI * 0.5) if across else Basis.IDENTITY, at)
		var list := []
		var item := mat(end)
		var c := hue(end, paint)
		var rows := maxi(2, roundi(rise / (0.30 if item in ["log", "plank"] else 0.42)))
		var tall := rise / rows
		for z: float in [-l * 0.5, l * 0.5]:
			for i in rows:
				var wide := w * (1.0 - (i + 0.35) / rows)
				if wide < 0.3:
					continue
				var y := (i + 0.5) * tall
				var spans := [[-wide * 0.5, wide * 0.5]]
				if not hatch.is_empty() and z < 0.0 and y < float(hatch[1]):
					spans = [[-wide * 0.5, -float(hatch[0]) * 0.5], [float(hatch[0]) * 0.5, wide * 0.5]]
				for s: Array in spans:
					var o := Vector3((s[0] + s[1]) * 0.5, y, z)
					if item == "plank":
						list.append([item, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), o), Vector3(s[1] - s[0], 0.08, tall), tint(c, {"nail": true})])
					else:
						list.append([item, Transform3D(Basis.IDENTITY, o), Vector3(s[1] - s[0], tall, 0.30 if item == "log" else 0.32), tint(c, {"nail": true, "out": 1 if z > 0.0 else -1})])
						_brick(list[-1])
			if not hatch.is_empty() and z < 0.0:
				list.append_array(Arch.door(Vector3(0, 0.02, z), float(hatch[0]) - 0.02, float(hatch[1]) - 0.06, 0.0, {"style": "plank"}, 0.44))
		# Прогоны не длиннее шести метров: под стыками стоят фермы - затяжка, бабка и стойки.
		var bays := maxi(1, ceili(l / 5.2))
		for i in bays:
			var a := (float(i) / bays - 0.5) * l - (0.35 if i == 0 else 0.0)
			var b := ((i + 1.0) / bays - 0.5) * l + (0.35 if i == bays - 1 else 0.0)
			list.append(Blueprint._p("beam", Vector3(0, rise - 0.10, (a + b) * 0.5), Vector3(b - a, 0.2, 0.2), PI * 0.5, 0.0, {"nail": true}))
			for s: float in [-1.0, 1.0]:
				list.append(Blueprint._p("beam", Vector3(s * w * 0.26, rise * 0.48 - 0.10, (a + b) * 0.5), Vector3(b - a, 0.22 if w < 8.0 else 0.25, 0.22 if w < 8.0 else 0.25), PI * 0.5, 0.0, {"nail": true}))
			if i > 0:
				var z := (float(i) / bays - 0.5) * l
				list.append(Blueprint._p("beam", Vector3(0, 0.02, z), Vector3(w + 0.1, 0.26 if w < 8.0 else 0.38, 0.24 if w < 8.0 else 0.30), 0.0, 0.0, {"nail": true}))
				for s: float in [-1.0, 1.0]:
					# Стропильная нога: несёт конёк и прогон, затяжка держит её пяту.
					var a_ := Vector3(s * (w * 0.5 - 0.05), 0.02, z)
					var b_ := Vector3(s * 0.04, rise - 0.22, z)
					var x_ := (b_ - a_).normalized()
					list.append(["beam", Transform3D(Basis(x_, Vector3.BACK.cross(x_), Vector3.BACK), (a_ + b_) * 0.5), Vector3(a_.distance_to(b_), 0.22, 0.22), {"nail": true}])
		var ang := atan2(rise, w * 0.5)
		var long := sqrt(rise * rise + w * w * 0.25) + eave
		var cover := mat(roof)
		var n := maxi(1, ceili((l + 0.8) / 6.5))
		for s: float in [-1.0, 1.0]:
			var u := long * 0.5
			for i in n:
				list.append([cover, Transform3D(Basis(Vector3.BACK, -s * ang), Vector3(s * u * cos(ang), rise + 0.10 - u * sin(ang), ((i + 0.5) / n - 0.5) * (l + 0.8))), Vector3(long, 0.14, (l + 0.8) / n), {}])
		# Конёк: у черепицы - коньковая, у дранки и соломы - тёсаное бревно охлупень.
		if cover == "tiles":
			for i in n:
				list.append(Blueprint._p("beam", Vector3(0, rise + 0.13, ((i + 0.5) / n - 0.5) * (l + 0.84)), Vector3((l + 0.84) / n, 0.18, 0.30), PI * 0.5, 0.0, {"nail": true, "paint": "b0522f"}))
		else:
			for i in n:
				list.append(Blueprint._p("log", Vector3(0, rise + 0.20, ((i + 0.5) / n - 0.5) * (l + 1.0)), Vector3((l + 1.0) / n, 0.24, 0.24), PI * 0.5, 0.0, {"nail": true}))
		for q: Array in list:
			q[1] = f * (q[1] as Transform3D)
		out.append_array(list)

	## Вальмовая, она же шатёр у квадратной постройки: четыре ската полосами, чем выше, тем короче.
	func hip(at: Vector3, w: float, d: float, rise: float, roof: String, eave := 0.4) -> void:
		var cover := mat(roof)
		var long := maxf(w, d)
		var wide := minf(w, d)
		var f := Transform3D(Basis(Vector3.UP, PI * 0.5) if w < d else Basis.IDENTITY, at)
		var ridge := (long - wide) * 0.5  # половина конька
		var ang := atan2(rise, wide * 0.5)
		var len_ := sqrt(rise * rise + wide * wide * 0.25)
		var full := 1.0 + eave / len_
		var n := maxi(3, roundi(len_ / 1.35))
		var edge := {"nail": true, "paint": "b0522f"} if cover == "tiles" else {"nail": true}
		for a in 4:
			var side := a % 2 == 0  # скаты вдоль длинной стороны
			var b := f * Transform3D(Basis(Vector3.UP, a * PI * 0.5), Vector3.ZERO)
			var half := ridge if side else 0.0  # половина верхнего края ската
			var set_ := 0.0 if side else ridge  # на сколько верх ската отстоит от середины
			for i in n:
				var k := (i + 0.5) / n * full
				var run := full / n * len_ + 0.08
				var span_ := wide * k + half * 2.0 + 0.10
				var nx := maxi(1, ceili(span_ / 6.0))
				for e in nx:
					out.append([cover, b * Transform3D(Basis(Vector3.RIGHT, ang), Vector3(((e + 0.5) / nx - 0.5) * span_, rise * (1.0 - k) + 0.08, wide * 0.5 * k + set_)), Vector3(span_ / nx, 0.13, run), {"nail": true}])
			var ribs := roundi(half * 2.0 / 2.4)
			for i in ribs:
				var x := ((i + 0.5) / ribs - 0.5) * half * 2.0
				bar(b * Vector3(x, rise - 0.08, set_), b * Vector3(x, -0.06, set_ + wide * 0.5), 0.17, {"nail": true})
			# Ряды прямые, а край ската косой: у каждого ряда по углу остаётся треугольник неба. Вдоль ребра под ряды ложится своя полоса.
			var up := Vector3(0, cos(ang), sin(ang))
			for e: float in [-1.0, 1.0]:
				var top := Vector3(e * half, rise, set_)
				var low := Vector3(e * (half + wide * 0.5 * full), rise * (1.0 - full), set_ + wide * 0.5 * full)
				var u := (low - top).normalized()
				var into := u.cross(up) * e
				var gap := Vector2(wide * 0.25 * full / n, len_ * 0.5 * full / n)
				var fat := gap.x * gap.y / gap.length() + 0.10
				var l := top.distance_to(low) - fat * gap.x / gap.y
				out.append([cover, b * Transform3D(Basis(u, up, u.cross(up)), top + u * l * 0.5 + into * fat * 0.5 + up * 0.005), Vector3(l, 0.07, fat), {"nail": true}])
			# Ребро: гребень черепицы или жердь по стыку скатов, под ним стропило.
			bar(b * Vector3(half, rise + 0.10, set_), b * Vector3(half + wide * 0.5 * full, rise * (1.0 - full) + 0.10, set_ + wide * 0.5 * full), 0.17, edge)
			bar(b * Vector3(half, rise - 0.10, set_), b * Vector3(half + wide * 0.5, -0.08, set_ + wide * 0.5), 0.18, {"nail": true})
		if ridge > 0.05:
			bar(f * Vector3(-ridge - 0.1, rise + 0.12, 0), f * Vector3(ridge + 0.1, rise + 0.12, 0), 0.22, edge)
			bar(f * Vector3(-ridge - 0.1, rise - 0.10, 0), f * Vector3(ridge + 0.1, rise - 0.10, 0), 0.20, {"nail": true})
		else:
			post(at + Vector3(0, rise * 0.6, 0), rise * 0.4 + 0.35, 0.14, "beam", {"nail": true})

	## Крыльцо под своей двускатной крышей: at - у стены.
	func porch(at: Vector3, w: float, deep: float, h: float) -> void:
		var rise := 0.40 * w
		for s: float in [-1.0, 1.0]:
			post(at + Vector3(s * (w * 0.5 - 0.12), -0.3, -deep + 0.12), 0.5, 0.20)
			out.append(Arch.pillar(at.x + s * (w * 0.5 - 0.12), at.y + 0.18, at.y + h, at.z - deep + 0.12, "post", "", 0.18))
			put("beam", at + Vector3(s * (w * 0.5 - 0.12), h + 0.08, -deep * 0.5), Vector3(deep + 0.1, 0.16, 0.16), PI * 0.5, {"nail": true})
		put("beam", at + Vector3(0, h + 0.08, -deep + 0.12), Vector3(w + 0.1, 0.16, 0.16), 0.0, {"nail": true})
		var ang := atan2(rise, w * 0.5)
		var long := w * 0.5 / cos(ang) + 0.28
		for s: float in [-1.0, 1.0]:
			out.append([mat("roof2"), Transform3D(Basis(Vector3.BACK, -s * ang), at + Vector3(s * long * 0.5 * cos(ang), h + 0.20 + rise - long * 0.5 * sin(ang), -deep * 0.5 - 0.1)), Vector3(long, 0.11, deep + 0.3), {"nail": true}])
		bar(at + Vector3(0, h + 0.08 + rise, 0.05), at + Vector3(0, h + 0.08 + rise, -deep - 0.2), 0.15, {"nail": true})
		post(at + Vector3(0, h + 0.1, -deep + 0.12), rise, 0.12, "beam", {"nail": true})

	func porchposts(at: Vector3, w: float, h: float) -> void:
		for x: float in [-0.5, -0.22, 0.22, 0.5]:
			post(at + Vector3(x * w, 0, 0), h - 0.1, 0.18)
		put("beam", at + Vector3(0, h - 0.08, 0), Vector3(w + 0.4, 0.22, 0.22), 0.0, {"nail": true})

	func veranda(at: Vector3, w: float, deep: float, hi: float, lo: float) -> void:
		var n := roundi(w / 2.6)
		for i in n + 1:
			out.append(Arch.pillar(at.x + (float(i) / n - 0.5) * (w - 0.2), at.y, at.y + lo, at.z - deep + 0.1, "post", "", 0.18))
		put("beam", at + Vector3(0, lo + 0.08, -deep + 0.1), Vector3(w + 0.2, 0.17, 0.17), 0.0, {"nail": true})
		var ang := atan2(hi - lo, deep)
		var long := deep / cos(ang) + 0.35
		var k := maxi(1, ceili(w / 7.0))
		for i in k:
			out.append([mat("roof"), Transform3D(Basis(Vector3.RIGHT, -ang), at + Vector3(((i + 0.5) / k - 0.5) * (w + 0.5), hi + 0.20 - long * 0.5 * sin(ang), -long * 0.5 * cos(ang) + 0.05)), Vector3((w + 0.5) / k, 0.12, long), {"nail": true}])
		for i in n:
			if absf((i + 0.5) / n - 0.5) * w > 0.8:
				var a := at + Vector3((float(i) / n - 0.5) * (w - 0.2), 0.06, -deep + 0.1)
				rails(a, a + Vector3((w - 0.2) / n, 0, 0), "slat", 0)

	# --- верхи

	func cross(at: Vector3, h: float) -> void:
		post(at, h, 0.11, "beam", {"paint": GOLD, "nail": true})
		put("beam", at + Vector3(0, h * 0.68, 0), Vector3(h * 0.55, 0.11, 0.11), 0.0, {"paint": GOLD, "nail": true})

	func flagpole(at: Vector3, h: float, c := "") -> void:
		post(at, h, 0.10, "beam", {"nail": true})
		if c == "":
			put("beam", at + Vector3(0.12, h - 0.15, 0), Vector3(0.7, 0.05, 0.14), 0.0, {"paint": IRON, "nail": true})
		else:
			out.append(["sailcloth", Transform3D(Basis(Vector3.UP, 0.4), at + Vector3(0.62, h - 0.42, -0.26)), Vector3(1.25, 0.7, 0.05), {"paint": c, "nail": true}])

	## Главка на коньке: столбики, проёмы или жалюзи, шатёр, крест или шпиль.
	func cupola(at: Vector3, w: float, h: float, rise: float, holy: bool, what := "") -> void:
		for x: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				post(at + Vector3(x * (w - 0.1), -0.75, z * (w - 0.1)), h + 0.75, 0.13, "beam", {"nail": true})
		var boards: Array = [0.5] if what == "" and holy else [0.18, 0.40, 0.62, 0.84] if what == "slats" else [0.05]
		for a in 4:
			var t := Transform3D(Basis(Vector3.UP, a * PI * 0.5), at)
			for y: float in boards:
				out.append(["plank", t * Transform3D(Basis(Vector3.RIGHT, PI * 0.5 if what != "slats" else 0.9), Vector3(0, y * h, -w * 0.5 + 0.06)), Vector3(w - 0.1, 0.05, h + 0.3 if holy and what == "" else 0.40 if what != "slats" else 0.26), {"nail": true}])
			out.append(["beam", t * Transform3D(Basis.IDENTITY, Vector3(0, h - 0.05, -w * 0.5 + 0.05)), Vector3(w + 0.1, 0.13, 0.13), {"nail": true}])
		if what == "bell":
			bellset(at + Vector3(0, h - 0.05, 0), w - 0.1, 0.5)
		hip(at + Vector3(0, h, 0), w + 0.1, w + 0.1, rise, "roof2", 0.18)
		if holy:
			cross(at + Vector3(0, h + rise + 0.2, 0), 0.9)

	## Звон деревянной церкви: столбы, перила, колокола и шатёр.
	func belfry(at: Vector3, w: float, h: float, rise: float, roof: String) -> void:
		beams(at, w - 0.4, w + 0.2, 3)
		put("plank", at + Vector3(0, 0.04, 0), Vector3(w + 0.5, 0.1, w + 0.5), 0.0, {"nail": true})
		var r := (w - 0.1) * 0.5
		for a in 4:
			var b := Basis(Vector3.UP, a * PI * 0.5)
			post(at + b * Vector3(-r, 0.05, -r), h, 0.22, "log")
			post(at + b * Vector3(0, 0.05, -r), h, 0.16)
			rails(at + b * Vector3(-r, 0.09, -r), at + b * Vector3(r, 0.09, -r), "slat", 0)
			out.append(["beam", Transform3D(b, at + b * Vector3(0, h - 0.04, -r)), Vector3(w + 0.2, 0.18, 0.18), {"nail": true}])
		bellset(at + Vector3(0, h - 0.04, 0), w - 0.2)
		hip(at + Vector3(0, h, 0), w + 0.3, w + 0.3, rise, roof, 0.4)
		cross(at + Vector3(0, h + rise + 0.2, 0), 1.2)

	## Балка со звоном: большой колокол и малый. at - верх.
	func bellset(at: Vector3, span_: float, k := 1.0) -> void:
		put("beam", at, Vector3(span_ + 0.2, 0.2 * k, 0.2 * k), 0.0, {"nail": true})
		for q: Array in ([[0.0, 1.0]] if k < 0.9 else [[-span_ * 0.12, 1.0], [span_ * 0.28, 0.6]]):
			var s: float = float(q[1]) * k
			for r: Array in [[0.10, 0.20, 0.20], [0.30, 0.44, 0.34], [0.58, 0.62, 0.30], [0.76, 0.80, 0.13]]:
				for a in 4:  # четыре бруска под углом - гранёная чаша
					put("beam", at + Vector3(q[0], -0.12 * k - float(r[0]) * s, 0), Vector3(float(r[1]) * s, float(r[2]) * s - a * 0.002, float(r[1]) * s * 0.42), a * PI * 0.25, {"paint": "c9963c", "nail": true})

	## Циферблат: светлый круг в тёмном ободе с отметками. Стрелки идут по игровому времени, см. Vanes.
	func clock(at: Vector3, r: float, yaw: float) -> void:
		var t := Transform3D(Basis(Vector3.UP, yaw), at)
		for q: Array in [[r + 0.10, 0.10, IRON, 0.0], [r, 0.12, "f8f2e2", -0.02]]:
			for a in 4:
				out.append(["beam", t * Transform3D(Basis(Vector3.BACK, a * PI * 0.25), Vector3(0, 0, q[3])), Vector3(float(q[0]) * 2.0, float(q[0]) * 0.828, float(q[1]) - a * 0.004), {"paint": q[2], "nail": true}])
		for i in 12:
			var b := Basis(Vector3.BACK, i * TAU / 12.0)
			out.append(["beam", t * Transform3D(b, b * Vector3(r * 0.80, 0, 0) + Vector3(0, 0, -0.085)), Vector3(r * (0.24 if i % 3 == 0 else 0.14), 0.05, 0.03), {"paint": IRON, "nail": true}])

	func turret(at: Vector3, w: float, h: float, rise: float, paint: String) -> void:
		for a in 4:
			var t := Transform3D(Basis(Vector3.UP, a * PI * 0.5), at)
			for i in 3:
				out.append(["plank", t * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, (i + 0.5) * h / 3.0, -w * 0.5)), Vector3(w + (0.12 if a % 2 == 0 else -0.12), 0.12, h / 3.0), {"paint": paint, "nail": true}])
		# Башенка стоит на четырёх балках чердака, а не на черепице.
		for s: float in [-1.0, 1.0]:
			put("beam", at + Vector3(0, -0.10, s * w * 0.5), Vector3(10.6, 0.34, 0.30), 0.0, {"nail": true})
		put("plank", at + Vector3(0, h + 0.05, 0), Vector3(w + 0.4, 0.12, w + 0.4), 0.0, {"paint": paint, "nail": true})
		for a in 4:
			post(at + Basis(Vector3.UP, a * PI * 0.5) * Vector3(w * 0.5, 0, w * 0.5), h, 0.22, "beam", {"nail": true, "paint": paint})
		for x: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				post(at + Vector3(x * (w - 0.2), h + 0.1, z * (w - 0.2)), 1.3, 0.18, "beam", {"nail": true})
		for a in 4:
			var b := Basis(Vector3.UP, a * PI * 0.5)
			out.append(["beam", Transform3D(b, at + b * Vector3(0, h + 1.35, -w * 0.5 + 0.1)), Vector3(w, 0.16, 0.16), {"nail": true}])
		bellset(at + Vector3(0, h + 1.30, 0), w - 0.3, 0.8)
		hip(at + Vector3(0, h + 1.4, 0), w, w, rise, "tiles", 0.25)
		flagpole(at + Vector3(0, h + 1.4 + rise, 0), 1.0)

	func chimney(at: Vector3, h: float) -> void:
		stack(at, 0.72, 0.62, h, "c98a68")

	## Труба кусками не выше своей ширины: высокий камень стоймя не держится.
	func stack(at: Vector3, w: float, d: float, h: float, paint := "") -> void:
		var n := maxi(1, ceili(h / (minf(w, d) * 0.98)))
		for i in n:
			put("ashlar", at + Vector3(0, (i + 0.5) * h / n, 0), Vector3(w, h / n, d), 0.0, tint(paint, {"pipe": true}))
		put("ashlar", at + Vector3(0, h + 0.09, 0), Vector3(w + 0.2, 0.18, d + 0.2), 0.0, {"pipe": true})

	func pediment(at: Vector3, w: float, rise: float) -> void:
		for i in 4:
			put("plaster", at + Vector3(0, (i + 0.5) * rise / 4.0, 0), Vector3(w * (1.0 - (i + 0.3) / 4.0), rise / 4.0, 0.5), 0.0, {"paint": LIME})
		for s: float in [-1.0, 1.0]:
			bar(at + Vector3(s * (w * 0.5 + 0.15), 0.02, -0.12), at + Vector3(0, rise + 0.16, -0.12), 0.24, {"paint": "e6dcc8", "nail": true})
		put("ashlar", at + Vector3(0, 0.0, -0.12), Vector3(w + 0.4, 0.2, 0.7), 0.0, {"pipe": true})

	## Слуховое окно над воротами: в него подают сено.
	func dormer(at: Vector3, w: float, h: float) -> void:
		for s: float in [-1.0, 1.0]:
			post(at + Vector3(s * w * 0.5, -0.2, 0), h + 0.2, 0.15, "beam", {"nail": true})
			out.append(["plank", Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5), at + Vector3(s * w * 0.5, h * 0.5, 0.75)), Vector3(1.5, 0.07, h), {"nail": true}])
			out.append([mat("roof2"), Transform3D(Basis(Vector3.BACK, -s * 0.7), at + Vector3(s * 0.52, h + 0.32, 0.75)), Vector3(1.4, 0.1, 2.3), {"nail": true}])
		out.append_array(Arch.door(at + Vector3(0, 0.05, 0), w * 0.92, h - 0.1, 0.0, {"style": "plank", "two": true}, 0.2))
		put("beam", at + Vector3(0, h + 0.05, 0), Vector3(w + 0.3, 0.16, 0.16), 0.0, {"nail": true})
		out.append(["plank", Transform3D(Basis(Vector3.RIGHT, PI * 0.5), at + Vector3(0, h + 0.36, 0)), Vector3(w * 0.6, 0.06, 0.5), {"nail": true}])
		bar(at + Vector3(0, h + 0.7, -0.5), at + Vector3(0, h + 0.7, 2.2), 0.14, {"nail": true})

	## Перила одной деталью: kind - turned, slat, cross. ends: 1 - столбик в начале, 2 - в конце.
	func rails(a: Vector3, b: Vector3, kind: String, ends := 0) -> void:
		var n := maxi(1, ceili(a.distance_to(b) / 4.2))
		for i in n:
			out.append(Arch.rail(a.lerp(b, float(i) / n), a.lerp(b, (i + 1.0) / n), kind))
		for e in 2:
			if ends & (e + 1):
				post((a if e == 0 else b) - Vector3(0, 0.05, 0), 1.12, 0.13, "beam", {"nail": true})

	# --- снаружи

	func balcony(at: Vector3, w: float, deep: float) -> void:
		put("ashlar", at + Vector3(0, -0.05, -deep * 0.5), Vector3(w, 0.18, deep), 0.0, {"pipe": true})
		for s: float in [-1.0, 1.0]:
			bar(at + Vector3(s * (w * 0.5 - 0.3), -0.75, 0.05), at + Vector3(s * (w * 0.5 - 0.3), -0.10, -deep * 0.7), 0.18, {"nail": true})
			rails(at + Vector3(s * (w * 0.5 - 0.08), 0.04, -0.15), at + Vector3(s * (w * 0.5 - 0.08), 0.04, -deep + 0.08), "turned", 2)
		rails(at + Vector3(-w * 0.5 + 0.08, 0.04, -deep + 0.08), at + Vector3(w * 0.5 - 0.08, 0.04, -deep + 0.08), "turned", 0)

	func column(at: Vector3, h: float, w: float, paint := "cfc6b6") -> void:
		put("ashlar", at + Vector3(0, 0.15, 0), Vector3(w + 0.24, 0.30, w + 0.24), 0.0, {"pipe": true, "nail": true})
		out.append(Arch.pillar(at.x, at.y + 0.28, at.y + h, at.z, "column", paint, w))

	func columns(at: Vector3, w: float, d: float, nx: int, nz: int, h: float) -> void:
		for i in nx:
			for j in nz:
				var p := at + Vector3((i / (nx - 1.0) - 0.5) * w, 0.04, (j / (nz - 1.0) - 0.5) * d)
				if m.wall == "log":
					put("ashlar", p + Vector3(0, 0.14, 0), Vector3(0.58, 0.3, 0.58), 0.0, {"pipe": true, "nail": true})
					post(p + Vector3(0, 0.28, 0), h - 0.28, 0.28, "beam", {"nail": true})
				else:
					column(p, h, 0.34)
				# Подкосы держат обвязку и рисуют арку между столбами.
				for s in [-1, 1]:
					if i + s >= 0 and i + s < nx and j != 1:
						bar(p + Vector3(0, h - 0.85, 0), p + Vector3(s * 0.85, h + 0.05, 0), 0.15, {"nail": true})
		for j in nz:
			for i in nx - 1:
				put("beam", at + Vector3(((i + 0.5) / (nx - 1.0) - 0.5) * w, h + 0.17, (j / (nz - 1.0) - 0.5) * d), Vector3(w / (nx - 1.0) + 0.2, 0.26, 0.26), 0.0, {"nail": true})
		for i in nx:
			put("beam", at + Vector3((i / (nx - 1.0) - 0.5) * w, h + 0.38, 0), Vector3(d + 0.5, 0.18, 0.2), PI * 0.5, {"nail": true})

	func arcade(at: Vector3, w: float, h: float, n: int) -> void:
		var step := w / n
		var list := range(n).map(func(i: int) -> Array: return ["oarch", (i + 0.5 - n * 0.5) * step, 0, step - 0.55, h - 0.45])
		_side(Transform3D(Basis.IDENTITY, at), w, h, "ashlar", list, -1, "", 0.4, false)

	func span(at: Vector3, w: float, h: float, th: float) -> void:
		put("ashlar", at + Vector3(0, h * 0.5, 0), Vector3(w, h, th))
		_haunch(Transform3D(Basis.IDENTITY, at), 0.0, 0.0, w, "ashlar", "", th, 0.8)

	func front(at: Vector3, w: float, h: float, xs: Array) -> void:
		for x: float in xs:
			post(at + Vector3(x, -0.2, 0), h, 0.22)
		put("beam", at + Vector3(0, h - 0.1, 0), Vector3(w + 0.4, 0.24, 0.24), 0.0, {"nail": true})
		for i in xs.size() - 1:
			for s in 2:
				var x: float = xs[i + s]
				bar(at + Vector3(x, h - 0.85, 0), at + Vector3(x + (0.65 if s == 0 else -0.65), h - 0.15, 0), 0.14, {"nail": true})

	## Каркас из столбов по длинным сторонам и обвязка. xs - места столбов вдоль x; у вытянутых вглубь - пять рядов.
	func studs(at: Vector3, w: float, d: float, h: float, xs: Array) -> void:
		var deep := w < d
		var ks: Array = xs if not deep else range(5).map(func(i: int) -> float: return (i / 4.0 - 0.5) * d)
		var n := maxi(1, ceili(maxf(w, d) / 8.5))
		for s: float in [-1.0, 1.0]:
			for k: float in ks:
				post(at + (Vector3(s * w * 0.5, -0.2, k) if deep else Vector3(k, -0.2, s * d * 0.5)), h + 0.2, 0.22)
			for i in n:
				var k := (i + 0.5) / n - 0.5
				if deep:
					put("beam", at + Vector3(s * w * 0.5, h + 0.02, k * d), Vector3(d / n + 0.05, 0.22, 0.22), PI * 0.5, {"nail": true})
				else:
					put("beam", at + Vector3(k * w, h + 0.02, s * d * 0.5), Vector3(w / n + 0.05, 0.22, 0.22), 0.0, {"nail": true})

	## Дощатая обшивка каркаса с названных сторон.
	func siding(at: Vector3, w: float, d: float, h: float, where: String) -> void:
		for side in where:
			var flank := side in ["l", "r"]
			var e := -1.0 if side == "l" else 1.0
			var l := d if flank else w
			var t := Transform3D(Basis(Vector3.UP, PI * 0.5) if flank else Basis.IDENTITY, at + (Vector3(e * (w * 0.5 + 0.13), 0, 0) if flank else Vector3(0, 0, d * 0.5 + 0.13)))
			var n := maxi(1, ceili(l / 6.5))
			for i in n:
				for k in 3:
					out.append(["plank", t * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(((i + 0.5) / n - 0.5) * l, (k + 0.5) * h / 3.0, 0)), Vector3(l / n, 0.06, h / 3.0 + 0.02), {"nail": true}])

	func rail2(at: Vector3, w: float, doors: Array) -> void:
		var n := roundi(w / 4.0)
		for i in n:
			var x := (i + 0.5 - n * 0.5) * w / n
			if not doors.any(func(q: float) -> bool: return absf(q - x) < 1.2):
				for k in 2:
					out.append(["plank", Transform3D(Basis(Vector3.RIGHT, PI * 0.5), at + Vector3(x, 0.25 + k * 0.45, -0.02)), Vector3(w / n, 0.06, 0.42), {"nail": true}])

	## Боевая площадка башни: настил с лазом в правом заднем углу и зубцы кругом.
	func parapet(at: Vector3, w: float) -> void:
		put("ashlar", at + Vector3(-0.8, 0.02, 0), Vector3(w - 1.6, 0.24, w), 0.0, {"pipe": true})
		put("ashlar", at + Vector3(w * 0.5 - 0.8, 0.02, -0.8), Vector3(1.6, 0.24, w - 1.6), 0.0, {"pipe": true})
		put("ashlar", at + Vector3(w * 0.5 - 0.35, 0.02, w * 0.5 - 0.8), Vector3(0.7, 0.24, 1.6), 0.0, {"pipe": true})
		put("ashlar", at + Vector3(w * 0.5 - 1.15, 0.02, w * 0.5 - 0.35), Vector3(0.9, 0.24, 0.7), 0.0, {"pipe": true})
		for a in 4:
			var t := Transform3D(Basis(Vector3.UP, a * PI * 0.5), at + Vector3(0, 0.14, 0))
			out.append(["ashlar", t * Transform3D(Basis.IDENTITY, Vector3(0, 0.30, -w * 0.5 + 0.2)), Vector3(w - (0.0 if a % 2 == 0 else 0.8), 0.6, 0.4), {"out": -1}])
			for q: Array in Port._merlons(Vector3(-w * 0.5 + 0.2, 0.55, -w * 0.5 + 0.2), Vector3(w * 0.5 - 0.2, 0.55, -w * 0.5 + 0.2), 0.4):
				q[1] = t * (q[1] as Transform3D)
				out.append(q)

	func posts4(at: Vector3, w: float, h: float) -> void:
		for x: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				post(at + Vector3(x * w, 0.04, z * w), h - 0.1, 0.2)
			put("beam", at + Vector3(0, h - 0.06, x * w), Vector3(w + 0.3, 0.18, 0.18), 0.0, {"nail": true})
			put("beam", at + Vector3(x * w, h + 0.02, 0), Vector3(w + 0.3, 0.18, 0.18), PI * 0.5, {"nail": true})

	func turrets(x: float, w: float, d: float, h: float) -> void:
		for s: float in [-1.0, 1.0]:
			var c := Vector3(s * x, 0, 0)
			box(c, w - 0.5, d - 0.5, h, "ashlar", {"f": [["slit", 0, 2.0, 0.4, 1.2]], "b": [["door", 0, 0, 1.0, 2.0]], "r" if s < 0.0 else "l": [["door", 0, 3.95, 1.0, 2.0]]}, "", 0.5)
			corners(c, w - 0.4, d - 0.4, h - 0.2)
			ground(c, w - 1.0, d - 1.0, "ashlar")
			deck(c + Vector3(0, 3.86, 0), w - 1.0, d - 1.0, 0.9)
			rungs(c + Vector3(0.45, 0.06, 1.75), 3.9)
			band(c + Vector3(0, h, 0), w - 0.4, d - 0.4)
			hip(c + Vector3(0, h + 0.1, 0), w - 0.3, d - 0.3, 2.9, "tiles", 0.25)

	## Створки распахнуты к стенам прохода.
	func leaves(at: Vector3, w: float, h: float) -> void:
		for s: float in [-1.0, 1.0]:
			out.append(["plank", Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5), at + Vector3(s * (w * 0.5 - 0.10), h * 0.5 + 0.06, 0.85)), Vector3(1.6, 0.10, h), {"nail": true}])
			for y: float in [0.5, h * 0.5, h - 0.5]:
				put("beam", at + Vector3(s * (w * 0.5 - 0.17), y + 0.06, 0.85), Vector3(1.5, 0.12, 0.05), PI * 0.5, {"paint": IRON, "nail": true})

	func curtain(w: float, d: float, h: float) -> void:
		# Две облицовки: с улицы и изнутри, у подошвы - скос. Камень лежит, а не стоит торчком: узкое звено - в один камень шириной и
		# рядами пониже, иначе высокие камни считались бы столбиками, которым одной подошвы мало.
		var wide := 2 if w > 2.6 else 1
		var rows := 3 if w > 2.6 else 4
		var one := w / wide
		var row := h / rows
		for i in wide:
			var x := (i + 0.5) * one - w * 0.5
			for k in rows:
				for s: float in [-1.0, 1.0]:
					var how := {"out": int(s)}
					if wide == 1:
						how.nail = true  # узкое звено стоит на скобах: на метр подошвы у него давит столько же, а делиться грузом не с кем
					put("ashlar", Vector3(x, (k + 0.5) * row, s * (d - 0.5) * 0.25), Vector3(one, row, (d - 0.5) * 0.5), 0.0, how)
			put("ashlar", Vector3(x, row * 0.5, -d * 0.5 + 0.10), Vector3(one, row, 0.5), 0.0, {"out": -1})
			for s: float in [-1.0, 1.0]:
				put("ashlar", Vector3(x, h + 0.12, s * d * 0.25), Vector3(one, 0.24, d * 0.5))
		put("ashlar", Vector3(0, h + 0.52, -d * 0.5 + 0.25), Vector3(w, 0.56, 0.42), 0.0, {"out": -1})
		out.append_array(Port._merlons(Vector3(-w * 0.5, h + 0.78, -d * 0.5 + 0.25), Vector3(w * 0.5, h + 0.78, -d * 0.5 + 0.25), 0.42))
		rails(Vector3(-w * 0.5 + 0.06, h + 0.24, d * 0.5 - 0.1), Vector3(w * 0.5 - 0.06, h + 0.24, d * 0.5 - 0.1), "slat", 0)

	## Крылья башни: такая же стена или вал до самых соседей. Место в кольце у всех звеньев одно, SLOT, а башня уже него, и по бокам
	## оставались проходы в метр с лишним. from - от середины башни, где начинается крыло: на шов в шесть сантиметров от её стены, иначе
	## четырнадцать метров башни опирались бы и на него, и нижний камень трескался.
	func wings(from: float) -> void:
		var w := SLOT * 0.5 - from
		for s: float in [-1.0, 1.0]:
			var at := out.size()
			if m.wall == "log":
				bank(w, 4.6, 2.0)
			else:
				curtain(w, 2.4, 4.3)
			for i in range(at, out.size()):
				out[i][1] = Transform3D(Basis.IDENTITY, Vector3(s * (from + w * 0.5), 0, 0)) * (out[i][1] as Transform3D)

	## Звено земляного вала: дёрн по откосам, внутри земля, по гребню частокол. Земля лежит ступенями под самым дёрном: с торца между ними
	## не должно быть щелей.
	func bank(w: float, d: float, h: float) -> void:
		const ROWS := 6
		var ang := atan2(h, d * 0.31)
		var turf := {"trim": "sod:%d" % maxi(1, roundi(w / Trims.SPAN)), "paint": Trims.TURF.to_html(false)}
		for i in ROWS:
			var half := d * 0.345 + 0.05 - (i * h / ROWS - 0.10 - h * 0.5) / tan(ang) - 0.135
			put("adobe", Vector3(0, (i + 0.5) * h / ROWS - 0.05, 0), Vector3(w - 0.04, h / ROWS, half * 2.0), 0.0, {"paint": "8a6a45"})
		for s: float in [-1.0, 1.0]:
			out.append(["adobe", Transform3D(Basis(Vector3.RIGHT, s * ang), Vector3(0, h * 0.5 + 0.05, s * (d * 0.345 + 0.05))), Vector3(w, 0.22, h / sin(ang) + 0.3), turf.duplicate()])
		put("adobe", Vector3(0, h + 0.02, 0), Vector3(w, 0.16, d * 0.42), 0.0, turf.duplicate())
		var n := roundi(w / 0.4)
		for i in n:
			post(Vector3((i + 0.5 - n * 0.5) * w / n, h - 0.5, -d * 0.15), 1.75 + (0.08 if i % 3 == 0 else 0.0), 0.26, "log", {"tips": [0.0, 1.0]})
		for y: float in [0.35, 0.85]:
			put("log", Vector3(0, h + y, -d * 0.15 + 0.2), Vector3(w, 0.14, 0.14), 0.0, {"nail": true})

	func hangsign(at: Vector3, c: String) -> void:
		put("beam", at + Vector3(0, 0.42, -0.35), Vector3(0.95, 0.07, 0.07), PI * 0.5, {"paint": IRON, "nail": true})
		var t := Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5)
		out.append(["plank", Transform3D(t, at + Vector3(0, 0.12, -0.42)), Vector3(0.72, 0.05, 0.5), {"paint": "6e3b2a", "nail": true}])
		for s: float in [-1.0, 1.0]:
			out.append(["plank", Transform3D(t, at + Vector3(s * 0.035, 0.12, -0.42)), Vector3(0.36, 0.05, 0.26), {"paint": c, "nail": true}])

	func lampwall(at: Vector3) -> void:
		put("lantern_wall", at, Vector3(0.14, 0.4, 0.26), 0.0, {"on": true, "watch": true})

	func lamp(id: String, how: String, at: Vector3, drop: float) -> void:
		out.append(Lamps.seat(id, how, at, Vector3.FORWARD, drop, {"on": true}))

	func flap(at: Vector3, w: float) -> void:
		put("plank", at + Vector3(0, -0.02, -0.28), Vector3(w, 0.07, 0.6), 0.0, {"wares": 3, "nail": true})
		for s: float in [-1.0, 1.0]:
			bar(at + Vector3(s * w * 0.4, -0.55, 0.12), at + Vector3(s * w * 0.4, -0.05, -0.42), 0.08, {"nail": true})
		out.append(["sailcloth", Transform3D(Basis(Vector3.RIGHT, -0.34), at + Vector3(0, 1.30, -0.60)), Vector3(w + 0.3, 0.05, 1.3), {"paint": "e0a93c", "awn": 2, "nail": true}])

	# --- мельницы

	## Круглая башня: ярусы граней с выпуклой облицовкой. r0 низ, r1 верх, n ярусов по h.
	func drum(at: Vector3, r0: float, r1: float, n: int, h: float) -> void:
		for k in n:
			var r := lerpf(r0, r1, (k + 0.5) / n)
			var wide := 2.0 * (r + 0.17) * tan(PI / 8.0)
			for i in 8:
				var a := i * TAU / 8.0 - PI * 0.5  # грань 0 смотрит в -z
				var b := Basis(Vector3.UP, -a + PI * 0.5)
				var c := at + Vector3(cos(a) * r, k * h, sin(a) * r)
				if k == 0 and i == 0:
					for s: float in [-1.0, 1.0]:
						for e in 3:
							out.append(["ashlar", Transform3D(b, c + b * Vector3(s * (wide * 0.25 + 0.26), (e + 0.5) * 2.06 / 3.0, 0)), Vector3(wide * 0.5 - 0.52, 2.06 / 3.0, 0.42), {"out": 1, "nail": true}])
					out.append(["ashlar", Transform3D(b, c + Vector3(0, (h + 2.06) * 0.5, 0)), Vector3(wide, h - 2.06, 0.42), {"out": 1}])
					for q: Array in Arch.door(Vector3.ZERO, 1.0, DOOR, PI, {"style": "plank"}, 0.5):
						out.append([q[0], Transform3D(b, c) * (q[1] as Transform3D), q[2], q[3]])
				elif (k == 1 and i % 4 == 2) or (k == 2 and i == 0):
					for q: Array in [[0.17, 0.34], [0.84, 0.32]]:
						out.append(["plaster", Transform3D(b, c + Vector3(0, float(q[0]) * h, 0)), Vector3(wide, float(q[1]) * h, 0.36), {"paint": LIME}])
					for s: float in [-1.0, 1.0]:
						out.append(["plaster", Transform3D(b, c + b * Vector3(s * (wide * 0.25 + 0.2), h * 0.51, 0)), Vector3(wide * 0.5 - 0.4, h * 0.34, 0.36), {"paint": LIME, "nail": true}])
					var g := Arch.window(Vector3.ZERO, 0.8, h * 0.34, 0.0, 1, {"lat": "cross"}, 0.46)
					g[1] = Transform3D(b, c + Vector3(0, h * 0.51, 0))
					out.append(g)
				else:
					for e in 2:
						out.append(["plaster", Transform3D(b, c + Vector3(0, (e + 0.5) * h * 0.5, 0)), Vector3(wide, h * 0.5, 0.34), {"paint": LIME, "arc": r}])

	func ringbeam(at: Vector3, r: float) -> void:
		var k := (r + 0.12) / cos(PI / 8.0)
		for i in 8:
			var a := (i + 0.5) * TAU / 8.0
			var b := (i + 1.5) * TAU / 8.0
			bar(at + Vector3(cos(a) * k, 0.02, sin(a) * k), at + Vector3(cos(b) * k, 0.02, sin(b) * k), 0.24, {"nail": true})
		for x: float in [-1.6, 1.6]:
			put("beam", at + Vector3(x, 0.05, 0), Vector3(r * 2.0, 0.24, 0.24), PI * 0.5, {"nail": true})

	## Шапка мельницы: крыша с валом крыльев.
	func cap(at: Vector3, w: float, d: float, rise: float) -> void:
		for s: float in [-1.0, 1.0]:
			put("beam", at + Vector3(s * (w * 0.5 - 0.15), 0.05, 0), Vector3(d - 0.4, 0.22, 0.22), PI * 0.5, {"nail": true})
			put("beam", at + Vector3(0, -0.02, s * (d * 0.5 - 0.3)), Vector3(w - 0.1, 0.22, 0.22), 0.0, {"nail": true})
			put("beam", at + Vector3(0, 0.47, -0.65 + s * 0.95), Vector3(w - 1.0, 0.22, 0.22), 0.0, {"nail": true})
		gable(at + Vector3(0, 0.12, 0), w - 0.3, d - 0.6, rise, "roof2", "plank", "", 0.35)
		put("log", at + Vector3(0, 0.75, -1.3), Vector3(3.9, 0.36, 0.36), PI * 0.5, {"nail": true, "hub": true})

	## Ряж под столбовкой: рубленая клеть уступами.
	func crib(at: Vector3, w: float, h: float) -> void:
		var n := roundi(h / 0.3)
		for x: float in [-0.5, 0.5]:
			for z: float in [-0.9, 0.0, 0.9]:
				put("ashlar", at + Vector3(x * w, 0.07, z), Vector3(0.6, 0.16, 0.5), 0.0, {"pipe": true})
		for i in n:
			var k := lerpf(w, w * 0.74, i / (n - 1.0))
			for s: float in [-1.0, 1.0]:
				for e in 2:
					put("log", at + (Vector3(0, (i + 0.5) * 0.3, s * k * 0.5) if e == 0 else Vector3(s * k * 0.5, (i + 1.0) * 0.3, 0)), Vector3(k + 0.5, 0.32, 0.32), 0.0 if e == 0 else PI * 0.5)

	## Столб, на котором поворачивается вся мельница, балки под полом и вал крыльев.
	func trunk(at: Vector3, h: float) -> void:
		post(at + Vector3(0, 0.38, 0), h - 0.12, 0.62, "log", {"nail": true})  # от цоколя до самого пола
		# Крестовина с подкосами: одним торцом толстый столб не устоит.
		for a in 4:
			var d := Vector3(cos(a * PI * 0.5), 0, sin(a * PI * 0.5))
			bar(at + d * 1.25 + Vector3(0, 0.50, 0), at + d * 0.24 + Vector3(0, 1.75, 0), 0.24, {"nail": true})
		for s: float in [-1.0, 1.0]:
			put("beam", at + Vector3(s * 1.5, 3.10, 0), Vector3(3.8, 0.30, 0.28), PI * 0.5, {"nail": true})
			put("beam", at + Vector3(0, 3.0, s * 1.2), Vector3(3.5, 0.26, 0.26), 0.0, {"nail": true})
			put("beam", at + Vector3(0, 7.05, -0.85 + s * 0.7), Vector3(3.4, 0.22, 0.22), 0.0, {"nail": true})
		put("log", at + Vector3(0, 7.35, -1.1), Vector3(3.2, 0.34, 0.34), PI * 0.5, {"nail": true, "hub": true})

	func shaft2(at: Vector3, l: float) -> void:
		put("log", at, Vector3(l, 0.34, 0.34), 0.0, {"nail": true, "hub": true})

	func pier2(at: Vector3, h: float) -> void:
		for z: float in [-0.3, 0.3]:
			post(at + Vector3(0, -0.6, z), h + 0.95, 0.24, "log")
		put("beam", at + Vector3(0, h - 0.05, 0), Vector3(1.0, 0.24, 0.24), PI * 0.5, {"nail": true})

	## Жернова: лежняк, бегун и ковш над ними.
	func stones(at: Vector3) -> void:
		for a in 4:
			put("ashlar", at + Vector3(0, 0.25, 0), Vector3(1.5, 0.5 - a * 0.004, 0.621), a * PI * 0.25, {"pipe": true})
			put("ashlar", at + Vector3(0, 0.62, 0), Vector3(1.3, 0.22 - a * 0.004, 0.538), a * PI * 0.25, {"pipe": true, "paint": "d8d0c2"})
		for s: float in [-1.0, 1.0]:
			for e in 2:
				var b := Basis(Vector3.UP, e * PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5 + s * 0.35)
				out.append(["plank", Transform3D(b, at + Vector3(0, 0.98, 0) + Basis(Vector3.UP, e * PI * 0.5) * Vector3(0, 0, s * 0.24)), Vector3(0.6, 0.05, 0.5), {"nail": true}])

	## Мешки с зерном и мукой, как в домах: стоят на полу кучкой.
	func sacks(at: Vector3) -> void:
		var s := Nooks.size("sacks")
		put(Nooks.item("sacks"), at + Vector3(0.2, s.y * 0.5, 0), s, 0.3, {"nook": "sacks", "room": 1})

	# --- мастерские и склады

	## Очаг с колпаком и трубой высотой up: горн кузнеца, топка под котлом.
	func hearth(at: Vector3, up: float) -> void:
		put("ashlar", at + Vector3(0, 0.40, 0), Vector3(1.5, 0.8, 1.1), 0.0, {"pipe": true})
		for s: float in [-1.0, 1.0]:
			for e in 2:
				put("ashlar", at + Vector3(s * 0.60, 1.025 + e * 0.45, 0.25), Vector3(0.30, 0.45, 0.6), 0.0, {"pipe": true})
		put("ashlar", at + Vector3(0, 1.9, 0.15), Vector3(1.5, 0.42, 0.8), 0.0, {"pipe": true})
		stack(at + Vector3(0, 2.1, 0.25), 0.75, 0.62, up - 2.1)
		out.append(Lamps.seat("brazier", "stand", at + Vector3(0, 0.80, -0.1), Vector3.FORWARD, 0.0, {"on": true}))

	func oven(at: Vector3) -> void:
		put("ashlar", at + Vector3(0, 0.45, 0.2), Vector3(2.4, 0.9, 2.2), 0.0, {"pipe": true})
		for s: float in [-1.0, 1.0]:
			put("ashlar", at + Vector3(s * 0.85, 1.25, 0.2), Vector3(0.7, 0.7, 2.2), 0.0, {"pipe": true, "paint": "c98a68"})
		put("ashlar", at + Vector3(0, 1.25, 0.9), Vector3(1.0, 0.7, 0.8), 0.0, {"pipe": true})
		put("ashlar", at + Vector3(0, 1.80, 0.2), Vector3(2.4, 0.4, 2.2), 0.0, {"pipe": true, "paint": "c98a68"})
		stack(at + Vector3(0, 2.0, 0.7), 0.8, 0.7, 4.4, "c98a68")
		out.append(Lamps.seat("brazier", "stand", at + Vector3(0, 0.90, 0.1), Vector3.FORWARD, 0.0, {"on": true}))

	## Чан из клёпок с обручами, в нём сусло.
	func vat(at: Vector3, r: float, h: float) -> void:
		const N := 10
		var w := 2.0 * r * tan(PI / N) + 0.03
		for i in N:
			var a := i * TAU / N
			var b := Basis(Vector3.UP, -a + PI * 0.5)
			out.append(["plank", Transform3D(b * Basis(Vector3.RIGHT, PI * 0.5), at + Vector3(cos(a) * r, h * 0.5, sin(a) * r)), Vector3(w, 0.07, h), {"nail": true}])
			for y: float in [0.2, h - 0.25]:
				put("beam", at + Vector3(cos(a) * (r + 0.05), y, sin(a) * (r + 0.05)), Vector3(w + 0.03, 0.08, 0.04), -a + PI * 0.5, {"paint": IRON, "nail": true})
		for a in 3:
			put("plank", at + Vector3(0, h - 0.22, 0), Vector3(r * 1.85, 0.05 - a * 0.003, r * 1.0), a * PI / 3.0, {"paint": "e2b256", "nail": true})

	## Каменные ножки со шляпками: мышам не забраться.
	func staddles(at: Vector3, w: float, d: float, h: float) -> void:
		for x: float in [-0.5, -0.25, 0.0, 0.25, 0.5]:
			for z: float in [-0.5, 0.0, 0.5]:
				put("ashlar", at + Vector3(x * w, h * 0.5 - 0.32, z * d), Vector3(0.34, h - 0.1, 0.34), 0.0, {"pipe": true})
				put("ashlar", at + Vector3(x * w, h - 0.30, z * d), Vector3(0.62, 0.14, 0.62), 0.0, {"pipe": true})
			put("beam", at + Vector3(x * w, h - 0.12, 0), Vector3(d + 0.4, 0.22, 0.24), PI * 0.5)

	func bins(at: Vector3, w: float) -> void:
		out.append(["plank", Transform3D(Basis(Vector3.RIGHT, PI * 0.5), at + Vector3(0, 0.45, -0.55)), Vector3(w, 0.07, 0.9), {"nail": true}])
		for x: float in [-0.5, 0.0, 0.5]:
			out.append(["plank", Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5), at + Vector3(x * w, 0.45, 0)), Vector3(1.0, 0.07, 0.9), {"nail": true}])
		put("thatch", at + Vector3(0, 0.30, 0), Vector3(w - 0.2, 0.6, 1.0), 0.0, {"paint": "e6bf5c"})

	func sheaves(at: Vector3, w: float, d: float) -> void:
		var nx := maxi(1, roundi(w / 1.8))
		var nz := maxi(1, roundi(d / 1.8))
		for i in nx:
			for j in nz:
				var h := minf(1.5 if (i + j) % 2 == 0 else 1.05, minf(w / nx, d / nz) * 0.8)
				put("thatch", at + Vector3((i + 0.5 - nx * 0.5) * w / nx, h * 0.5, (j + 0.5 - nz * 0.5) * d / nz), Vector3(w / nx - 0.05, h, d / nz - 0.05), 0.04 * ((i + j) % 3 - 1), {"paint": "e3bb58"})

	func stalls(at: Vector3, xs: Array) -> void:
		for i in xs.size():
			if i > 0 and i < xs.size() - 1:
				for k in 2:
					out.append(["plank", Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5), at + Vector3(xs[i], 0.32 + k * 0.62, 0)), Vector3(2.3, 0.07, 0.6), {"nail": true}])
				post(at + Vector3(xs[i], 0, -1.15), 2.40, 0.17)
			if i < xs.size() - 1:
				var x: float = (float(xs[i]) + float(xs[i + 1])) * 0.5
				trough(at + Vector3(x, 0.19, 0.85))
				put("thatch", at + Vector3(x, 0.05, -0.25), Vector3(1.7, 0.1, 1.5), 0.0, {"paint": "e3bb58"})

	func trough(at: Vector3) -> void:
		put("trough", at, Vector3(1.32, 0.38, 0.46), 0.0, {"full": true})

	## Летки голубятни с полочками.
	func holes(at: Vector3, w: float) -> void:
		for a in range(1, 4):
			var t := Transform3D(Basis(Vector3.UP, a * PI * 0.5), at)
			for i in 6:
				out.append(["plank", t * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3((i % 3 - 1) * 0.75, 0.22 - (i / 3) * 0.6, -w * 0.5 - 0.05)), Vector3(0.24, 0.03, 0.28), {"paint": "3a2a20", "nail": true}])
			for k in 2:
				out.append(["plank", t * Transform3D(Basis.IDENTITY, Vector3(0, 0.02 - k * 0.6, -w * 0.5 - 0.15)), Vector3(2.1, 0.05, 0.24), {"nail": true}])

	## Балка с блоком над грузовыми дверями: под ней канат и груз на весу.
	func hoist(at: Vector3, drop: float, load_: bool) -> void:
		put("beam", at + Vector3(0, 0, 0.9), Vector3(2.9, 0.26, 0.24), PI * 0.5, {"nail": true})
		put("beam", at + Vector3(0, -0.26, -0.3), Vector3(0.16, 0.30, 0.24), 0.0, {"paint": "8f5a34", "nail": true})
		if load_:
			post(at + Vector3(0, -0.4 - drop, -0.3), drop, 0.05, "beam", {"paint": "b99a63", "nail": true})
			put("barrel", at + Vector3(0, -0.4 - drop - 0.45, -0.3), Vector3(0.66, 0.9, 0.66), 0.0, {"nail": true})

	func goods(at: Vector3, k: int) -> void:
		out.append_array(Port.cargo(at, k))

	func counter(at: Vector3, k: int, yaw := 0.0) -> void:
		var t := Transform3D(Basis(Vector3.UP, yaw), at)
		var long := 2.5 if k < 3 else 1.75
		out.append(["plank", t * Transform3D(Basis.IDENTITY, Vector3(0, 0.85, 0)), Vector3(long, 0.08, 0.7), {"wares": k % 6}])
		for x: float in [-0.4, 0.4]:
			out.append(["plank", t * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x * long, 0.40, 0)), Vector3(0.6, 0.82, 0.08), {}])

	func scales(at: Vector3) -> void:
		post(at, 2.1, 0.16)
		put("ashlar", at + Vector3(0, 0.08, 0), Vector3(0.7, 0.16, 0.7), 0.0, {"pipe": true})
		put("beam", at + Vector3(0, 2.0, 0), Vector3(1.9, 0.09, 0.09), 0.0, {"nail": true, "paint": IRON})
		for s: float in [-1.0, 1.0]:
			post(at + Vector3(s * 0.85, 0.62, 0), 1.36, 0.035, "beam", {"nail": true, "paint": IRON})
			put("plank", at + Vector3(s * 0.85, 0.60, 0), Vector3(0.7, 0.05, 0.7), 0.0, {"nail": true})

	# --- верфь

	## Лодка на стапеле: килевые брусья, шпангоуты, начатая обшивка.
	func slip(at: Vector3, l: float) -> void:
		for i in 5:
			put("log", at + Vector3(0, 0.12, (i / 4.0 - 0.5) * l), Vector3(2.2, 0.24, 0.24))
		put("beam", at + Vector3(0, 0.36, 0), Vector3(l, 0.24, 0.2), PI * 0.5)
		var half := func(i: float) -> float: return 1.05 - 0.13 * (i - 2.0) * (i - 2.0)
		for i in 5:
			var z := (i - 2) * l * 0.19
			var r: float = half.call(i)
			for s: float in [-1.0, 1.0]:
				bar(at + Vector3(0, 0.50, z), at + Vector3(s * r * 0.75, 0.72, z), 0.12, {"nail": true})
				bar(at + Vector3(s * r * 0.72, 0.68, z), at + Vector3(s * r, 1.35, z), 0.12, {"nail": true})
				if i < 4:
					for k in 2:
						var a := at + Vector3(s * (r + 0.05 - k * 0.10), 1.15 - k * 0.25, z)
						bar(a, at + Vector3(s * (float(half.call(i + 1)) + 0.05 - k * 0.10), 1.15 - k * 0.25, z + l * 0.19), 0.09, {"nail": true})
		bar(at + Vector3(0, 0.42, -l * 0.5 + 0.05), at + Vector3(0, 1.75, -l * 0.5 - 0.45), 0.18, {"nail": true})
		bar(at + Vector3(0, 0.42, l * 0.5 - 0.05), at + Vector3(0, 1.5, l * 0.5 + 0.15), 0.18, {"nail": true})

	func pile(at: Vector3, l: float) -> void:
		for i in 5:
			var r := i if i < 3 else i - 3
			put("log", at + Vector3((r - 1) * 0.31 + (0.15 if i > 2 else 0.0), 0.15 + (0.27 if i > 2 else 0.0), 0), Vector3(l, 0.3, 0.3), PI * 0.5)

	## Пряди вдоль всего сарая на козлах, с одного конца вьюшка.
	func strands(at: Vector3, l: float) -> void:
		const N := 8
		for i in N:
			var x := (i / (N - 1.0) - 0.5) * l
			post(at + Vector3(x, 0, 0), 1.05, 0.12)
			put("beam", at + Vector3(x, 1.08, 0), Vector3(1.0, 0.10, 0.10), PI * 0.5, {"nail": true})
			if i < N - 1:
				for z: float in [-0.3, 0.0, 0.3]:
					put("beam", at + Vector3(x + l / (N - 1.0) * 0.5, 1.15, z), Vector3(l / (N - 1.0), 0.05, 0.05), 0.0, {"paint": "c9ab74", "nail": true})
		put("wheel", at + Vector3(-l * 0.5 - 0.3, 1.2, 0), Vector3(0.94, 0.94, 0.14), PI * 0.5, {"nail": true})
		post(at + Vector3(-l * 0.5 - 0.45, 0, 0), 1.3, 0.18)

	func coils(at: Vector3) -> void:
		for k in 3:
			for i in 8:
				var a := i * TAU / 8.0
				put("beam", at + Vector3(cos(a) * 0.42, 0.07 + k * 0.13, sin(a) * 0.42), Vector3(0.38, 0.13, 0.15), -a + PI * 0.5, {"paint": "c9ab74", "nail": true})

	# --- внутри

	## Зал таверны: столы, стойка и бочки там же, где у прежних, по ним живёт Tavern.
	func pub(at: Vector3) -> void:
		for q: Array in Blueprint.pub("log", "none"):
			var o := (q[1] as Transform3D).origin
			if q[0] in ["log", "door", "window", "shutter", "lamp_tin", "lantern_wall"] or q[0] == "plank" and o.y < 0.05 or q[0] == "beam" and (q[2] as Vector3).x > 5.0:
				continue
			if q[3].has("paint"):
				q[3].nail = true
			out.append([q[0], Transform3D(Basis.IDENTITY, at) * (q[1] as Transform3D), q[2], q[3]])
		put("beam", at + Vector3(-0.35, 2.60, 0), Vector3(5.7, 0.2, 0.2), PI * 0.5, {"nail": true})
		lampwall(at + Vector3(-0.95, 1.95, -3.2))

	func altar(at: Vector3, w: float) -> void:
		put("beam", at + Vector3(0, 0.45, 0), Vector3(w, 0.9, 0.7), 0.0, {"paint": LIME, "nail": true})
		for s: float in [-1.0, 1.0]:
			out.append(Lamps.seat("candlestick", "stand", at + Vector3(s * w * 0.32, 0.90, 0), Vector3.FORWARD, 0.0, {"on": true}))
		cross(at + Vector3(0, 0.90, 0.15), 0.8)

	## Стенка с образами по сторонам прохода к алтарю.
	func iconwall(at: Vector3, w: float) -> void:
		for s: float in [-1.0, 1.0]:
			for i in 4:
				var p := at + Vector3(s * (w * 0.256 + (i % 2) * 0.62), 0.95 + (i / 2) * 0.95, -0.2)
				var b := Basis(Vector3.RIGHT, PI * 0.5)
				out.append(["plank", Transform3D(b, p), Vector3(0.56, 0.06, 0.86), {"paint": GOLD, "nail": true}])
				out.append(["plank", Transform3D(b, p + Vector3(0, 0, -0.035)), Vector3(0.40, 0.04, 0.68), {"paint": ["8c3b2e", "3f5f86", "4f7350", "7a4a6a"][i], "nail": true}])

	func row(item: String, at: Vector3, step: Vector3, n: int, s: Vector3) -> void:
		for i in n:
			put(item, at + step * i, s, i * 0.7 if item == "barrel" else 0.0)

	func thing(item: String, at: Vector3, s: Vector3, yaw: float) -> void:
		put(item, at, s, yaw)

	func board(at: Vector3) -> void:
		out.append(["plank", Transform3D(Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5), at), Vector3(1.7, 0.06, 1.0), {"paint": "3f4f48", "nail": true}])

	func pikes(at: Vector3) -> void:
		put("beam", at + Vector3(0, 1.1, 0), Vector3(1.3, 0.1, 0.1), 0.0, {"nail": true})
		for s: float in [-1.0, 1.0]:
			post(at + Vector3(s * 0.6, 0, 0), 1.15, 0.1)
		for i in 5:
			bar(at + Vector3((i - 2) * 0.24, 0.02, -0.14), at + Vector3((i - 2) * 0.24, 2.3, 0.06), 0.045, {"nail": true})

	## Дощатая перегородка с дверными проёмами.
	func screen(at: Vector3, w: float, h: float, doors: Array, yaw: float) -> void:
		var cut := doors.map(func(x: float) -> Array: return [x - 0.45, x + 0.45, 0.0, DOOR + 0.03])
		for q: Array in _planks(w, h, cut, ""):
			q[1] = Transform3D(Basis(Vector3.UP, yaw), at) * (q[1] as Transform3D)
			out.append(q)


# --- мост


## Мост через воду: настил вдоль z длиной l, deep - глубина под ним. Каменный - на быках с арками, деревянный - на сваях.
static func bridge(l: float, deep: float, style: String) -> Array:
	var k := Kit_.new(style if MAKE.has(style) else "thatch")
	var stone: bool = k.m.wall != "log"
	const W := 4.0
	var n := maxi(2, roundi(l / (5.0 if stone else 3.2)))
	var step := l / n
	for i in n:
		var z := (i + 0.5) * step - l * 0.5
		if not stone:
			k.put("plank", Vector3(0, -0.04, z), Vector3(W, 0.09, step - 0.004), 0.0, {"nail": true})
			continue
		k.put("ashlar", Vector3(0, -0.10, z), Vector3(W, 0.28, step - 0.004))
		for s: float in [-1.0, 1.0]:
			k.put("ashlar", Vector3(s * (W * 0.5 - 0.15), 0.42, z), Vector3(0.3, 0.8, step), 0.0, {"pipe": true})
			k.put("ashlar", Vector3(s * (W * 0.5 - 0.15), 0.87, z), Vector3(0.44, 0.14, step), 0.0, {"pipe": true})
			k.put("ashlar", Vector3(s * (W * 0.5 - 0.2), -0.45, z), Vector3(0.4, 0.5, step), 0.0, {"pipe": true})
			k._haunch(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(s * (W * 0.5 - 0.2), 0, z)), 0.0, -0.7, step - 1.0, "ashlar", "", 0.4, 1.1)
	for i in n + 1:
		var z := i * step - l * 0.5
		if stone:
			k.put("ashlar", Vector3(0, -deep * 0.5 - 0.45, z), Vector3(W + 0.2, deep + 0.5, 1.0), 0.0, {"pipe": true})
			k.put("ashlar", Vector3(0, -deep * 0.5 - 0.75, z), Vector3(W + 1.3, deep - 0.1, 0.6), 0.0, {"pipe": true})
			continue
		for s: float in [-1.0, 1.0]:
			k.post(Vector3(s * (W * 0.5 - 0.15), -deep - 0.7, z), deep + 1.65, 0.28, "log")
		k.put("log", Vector3(0, -0.22, z), Vector3(W + 0.5, 0.26, 0.26), 0.0, {"nail": true})
		if deep > 1.2 and i > 0 and i < n:
			k.bar(Vector3(-W * 0.5 + 0.15, -deep, z), Vector3(W * 0.5 - 0.15, -0.4, z), 0.15, {"nail": true})
	if not stone:
		for s: float in [-1.0, 1.0]:
			k.out.append_array(Blueprint.rail(Vector3(s * (W * 0.5 - 0.15), 0.02, -l * 0.5), Vector3(s * (W * 0.5 - 0.15), 0.02, l * 0.5), 0))
	return k.out


# --- что крутится


## Крылья: крест из двух махов, на каждом решётка с парусиной. Плоскость x-y, вал вдоль z.
static func sails(r: float) -> Array:
	var k := Kit_.new("wood")
	for a in 4:
		var b := Basis(Vector3.BACK, a * PI * 0.5)
		k.bar(b * Vector3(0, 0, 0), b * Vector3(r, 0, 0), 0.17)
		k.bar(b * Vector3(r * 0.22, 0.95, -0.10), b * Vector3(r * 0.98, 0.95, -0.10), 0.07)
		k.bar(b * Vector3(r * 0.22, 0.50, -0.05), b * Vector3(r * 0.98, 0.50, -0.05), 0.06)
		for i in 8:
			var x := r * lerpf(0.23, 0.97, i / 7.0)
			k.bar(b * Vector3(x, -0.16, 0.02), b * Vector3(x, 1.0, -0.11), 0.055)
		k.out.append(["sailcloth", Transform3D(b * Basis(Vector3.RIGHT, PI * 0.5 - 0.10), b * Vector3(r * 0.61, 0.52, -0.10)), Vector3(r * 0.70, 0.03, 0.86), {"paint": "f2e8d0"}])
	k.put("log", Vector3(0, 0, -0.05), Vector3(0.55, 0.42, 0.42), PI * 0.5)
	return k.out


## Водяное колесо: два обода, спицы, лопасти. Плоскость y-z, вал вдоль x.
static func wheel(r: float) -> Array:
	var k := Kit_.new("wood")
	const N := 12
	for i in N:
		var a := Basis(Vector3.RIGHT, i * TAU / N)
		var b := Basis(Vector3.RIGHT, (i + 1) * TAU / N)
		for x: float in [-0.42, 0.42]:
			k.bar(a * Vector3(x, r * 0.86, 0), b * Vector3(x, r * 0.86, 0), 0.15)
			if i % 2 == 0:
				k.bar(Vector3(x, 0, 0), a * Vector3(x, r * 0.86, 0), 0.11)
		k.out.append(["plank", Transform3D(a * Basis(Vector3.RIGHT, PI * 0.5), a * Vector3(0, r * 0.86, 0)), Vector3(0.96, 0.06, r * 0.28), {}])
	k.put("log", Vector3.ZERO, Vector3(1.1, 0.40, 0.40))
	return k.out


## Стрелка часов: от середины вверх.
static func hand(r: float, w: float) -> Array:
	var k := Kit_.new("wood")
	k.bar(Vector3(0, -r * 0.16, 0), Vector3(0, r, 0), w, {"paint": IRON})
	return k.out


## Вертушки постройки: [{what, at, r}] в её осях. what: sails, wheel, clock.
static func vanes(key: String) -> Array:
	var q: Dictionary = T[kind(key)]
	var list := []
	if q.has("wind"):
		list.append({"what": "sails", "at": Transform3D(Basis.IDENTITY, q.wind[0]), "r": q.wind[1]})
	if q.has("water"):
		list.append({"what": "wheel", "at": Transform3D(Basis.IDENTITY, q.water[0]), "r": q.water[1]})
	for e: Array in q.do:
		if e[0] == "clock":
			list.append({"what": "clock", "at": Transform3D(Basis(Vector3.UP, e[3]), e[1]) * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.13)), "r": e[2]})
	return list


# --- издали


const FAR: Dictionary = {"ashlar": "cfc6b8", "plaster": "ecdcc0", "log": "a86d40", "beam": "b17c4a", "plank": "c08a55", "adobe": "d0a46c", "sailcloth": "efe6d2"}


## Простая модель: крупные детали коробками, кровля листами, окна и двери картинкой. bare_ - самая простая, для домов за десятки метров.
static func shell(list: Array, bare_ := false) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	for q: Array in list:
		var s: Vector3 = q[2]
		var t: Transform3D = q[1]
		var d: Dictionary = q[3]
		if q[0] in ["window", "door", "shutter"]:
			if not bare_ or s.x * s.y > 0.9:
				Quarter._pane(v, n, c, uv, q if q[0] != "shutter" else ["door", t, s, d], true)
			continue
		var big := maxf(s.x, maxf(s.y, s.z))
		var mid := s.x + s.y + s.z - big - minf(s.x, minf(s.y, s.z))
		if Items.get_def(q[0]).get("part", {}).get("fix", "") != "" or q[0] == "sandbag" or big < (1.4 if bare_ else 0.7) or mid < (0.24 if bare_ else 0.14):
			continue
		if str(d.get("trim", "")).begins_with("rail"):
			if not bare_:
				Quarter._box(v, n, c, uv, t * Transform3D(Basis.IDENTITY, Vector3(0, s.y * 0.45, 0)), Vector3(s.x, 0.1, s.z), Color("b17c4a"), 12.0)
			continue
		if q[0] in ["plank", "thatch", "ashlar"] and absf(t.basis.y.y) > 0.9 and t.origin.y < 0.6 and s.y < 0.5:
			continue  # полы и солома внутри
		if q[0] in ["tiles", "thatch", "shingle"]:
			var m: Mesh = G.mesh(Build.far_mesh(q[0], Items.get_def(q[0]).part.mesh))
			Quarter._add(v, n, c, uv, m, t * Transform3D(Basis.from_scale(s), Vector3.ZERO), t.basis, Quarter._dye(d.paint, m, q[0]) if d.has("paint") else Color.WHITE)
			continue
		Quarter._box(v, n, c, uv, t, s, Color("b8603f") if d.has("skin") else Color(str(d.get("paint", FAR.get(q[0], "a86d40")))), {"ashlar": 28.0, "plaster": 30.0, "adobe": 30.0, "sailcloth": 0.0}.get(q[0], 12.0))
	Quarter._nook(v, n, c, Quarter._eave(list))
	return Quarter._done(v, n, c, uv, true)
