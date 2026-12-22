class_name Bag
extends RefCounted
## Мешок с землёй. Считает в тех же целых долях, что и ядро, поэтому земля не теряется.

signal changed

## Примерно земля с двух метров тоннеля.
const CAPACITY_CUBIC_METRES := 3.2
const CAPACITY := int(CAPACITY_CUBIC_METRES * BuiltoWorld.FILL_PER_CUBIC_METRE)

var amount := 0


func room() -> int:
	return CAPACITY - amount


## Полнота от 0 до 1.
func fullness() -> float:
	return float(amount) / CAPACITY


func cubic_metres() -> float:
	return float(amount) / BuiltoWorld.FILL_PER_CUBIC_METRE


func add(portion: int) -> void:
	amount += portion
	changed.emit()


func take(portion: int) -> void:
	amount -= portion
	changed.emit()


func empty() -> void:
	amount = 0
	changed.emit()
