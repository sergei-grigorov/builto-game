class_name Laps
## Кто сколько занял в кадре. Включают только прогоны: в игре от всего этого остаётся одна проверка on на часть. Время - самого главного
## потока. Часть с двоеточием в имени лежит внутри той, что до двоеточия, и в общий счёт не идёт.

static var on := false
static var _sum: Dictionary = {}  # часть -> мкс
static var _made: Dictionary = {}  # что вставлено -> сколько


static func open() -> int:
	return BuiltoStructure.cpu_time() if on else 0


static func shut(part: StringName, since: int) -> void:
	if on:
		_sum[part] = int(_sum.get(part, 0)) + BuiltoStructure.cpu_time() - since


static func made(what: StringName, n := 1) -> void:
	if on:
		_made[what] = int(_made.get(what, 0)) + n


## Забрать накопленное за кадр: [части, вставленное].
static func take() -> Array:
	var out := [_sum, _made]
	_sum = {}
	_made = {}
	return out


## Самые долгие кадры словами. frames - [[мс, [части, вставленное], ещё слова]...].
static func told(name: String, frames: Array, most := 4) -> void:
	var order := frames.duplicate()
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for f: Array in order.slice(0, most):
		var parts: Dictionary = f[1][0]
		var left: float = f[0]
		for k: StringName in parts:
			left -= 0.0 if ":" in String(k) else parts[k] / 1000.0
		var keys := parts.keys().filter(func(k: StringName) -> bool: return parts[k] >= 100)
		keys.sort_custom(func(a: StringName, b: StringName) -> bool: return parts[a] > parts[b])
		var made_: Dictionary = f[1][1]
		print("ДОЛГИЙ %s: %.1f мс = %s; движок и отложенное %.1f; вставлено: %s%s" % [name, f[0], ", ".join(keys.map(func(k: StringName) -> String: return "%s %.1f" % [k, parts[k] / 1000.0])), left, ", ".join(made_.keys().map(func(k: StringName) -> String: return "%s %d" % [k, made_[k]])), f[2] if f.size() > 2 else ""])
