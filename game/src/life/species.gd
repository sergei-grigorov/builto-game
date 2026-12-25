class_name Species
## Звери: где живут, как себя ведут, что с них взять.
## b биомы, hp, w и r скорости шага и бега, mood: flee убегает, wild нападает, calm мирный, feed чем кормить.

static var ALL: Dictionary = Lang.deep({
	"deer": {"n": "Олень", "b": [2, 3], "hp": 54, "w": 1.3, "r": 8.2, "mood": "flee", "herd": 4, "meat": 7, "hide": 2, "bone": 3, "fat": 1, "rad": 0.34, "cry": "deer", "rare": 0.05},
	"doe": {"n": "Косуля", "b": [2, 3, 4], "hp": 45, "w": 1.3, "r": 8.0, "mood": "flee", "herd": 5, "meat": 5, "hide": 2, "bone": 2, "fat": 1, "rad": 0.32},
	"boar": {"n": "Кабан", "b": [3, 10, 8], "hp": 70, "w": 1.1, "r": 6.2, "mood": "angry", "dmg": 13, "herd": 3, "meat": 7, "hide": 2, "bone": 2, "fat": 4, "rad": 0.36, "s": "boar"},
	"rabbit": {"n": "Заяц", "b": [2, 3, 4, 7], "hp": 10, "w": 1.5, "r": 7.2, "mood": "flee", "herd": 3, "meat": 1, "hide": 1, "rad": 0.16, "hop": true},
	"wolf": {"n": "Волк", "b": [3, 4, 5], "hp": 60, "w": 1.6, "r": 6.9, "mood": "wild", "dmg": 11, "herd": 3, "meat": 3, "hide": 2, "bone": 2, "rad": 0.30, "s": "growl", "cry": "howl", "night": true, "feed": ["meat", "poultry", "bone"], "tame": 5, "to": "dog"},
	"fox": {"n": "Лиса", "b": [2, 3, 4], "hp": 22, "w": 1.6, "r": 7.4, "mood": "flee", "herd": 1, "meat": 1, "hide": 2, "bone": 1, "rad": 0.20, "s": "yap"},
	"dog": {"n": "Собака", "b": [], "hp": 60, "w": 1.7, "r": 7.0, "mood": "pet", "dmg": 12, "herd": 1, "meat": 0, "hide": 0, "rad": 0.26, "s": "bark", "feed": ["meat", "meat_cooked", "bone"], "tame": 2},
	"bear": {"n": "Медведь", "b": [3, 4, 9], "hp": 180, "w": 1.2, "r": 6.4, "mood": "angry", "dmg": 30, "herd": 1, "meat": 12, "hide": 5, "bone": 4, "fat": 8, "rad": 0.55, "s": "bear"},
	"polar": {"n": "Белый медведь", "b": [5], "hp": 200, "w": 1.2, "r": 6.4, "mood": "wild", "dmg": 32, "herd": 1, "meat": 12, "hide": 6, "bone": 4, "fat": 10, "rad": 0.55, "s": "bear", "tone": -0.16},
	"tiger": {"n": "Тигр", "b": [8], "hp": 125, "w": 1.5, "r": 7.6, "mood": "wild", "dmg": 26, "herd": 1, "meat": 6, "hide": 4, "bone": 3, "fat": 2, "rad": 0.36, "s": "tiger", "night": true},
	"cow": {"n": "Корова", "b": [2], "hp": 86, "w": 0.9, "r": 4.6, "mood": "calm", "herd": 4, "meat": 12, "hide": 4, "bone": 4, "fat": 4, "rad": 0.46, "s": "cow", "feed": ["grain", "fiber", "carrot", "corn", "cabbage"], "tame": 3},
	"sheep": {"n": "Овца", "b": [2, 9], "hp": 35, "w": 0.9, "r": 4.6, "mood": "calm", "herd": 6, "meat": 4, "hide": 1, "bone": 2, "fat": 2, "rad": 0.32, "s": "sheep", "feed": ["grain", "fiber", "carrot", "cabbage"], "tame": 2, "wool": 3},
	"goat": {"n": "Коза", "b": [9, 7, 6], "hp": 38, "w": 1.0, "r": 5.2, "mood": "calm", "herd": 5, "meat": 4, "hide": 2, "bone": 2, "rad": 0.30, "s": "goat", "feed": ["grain", "fiber", "carrot", "cabbage", "berries"], "tame": 2},
	"horse": {"n": "Лошадь", "b": [2, 7], "hp": 110, "w": 1.5, "r": 10.5, "mood": "flee", "herd": 5, "meat": 10, "hide": 4, "bone": 4, "rad": 0.44, "s": "snort", "cry": "horse", "feed": ["apple", "carrot", "grain"], "tame": 5, "ride": true},
	"camel": {"n": "Верблюд", "b": [6], "hp": 112, "w": 1.2, "r": 8.0, "mood": "calm", "herd": 3, "meat": 10, "hide": 4, "bone": 4, "fat": 6, "rad": 0.46, "s": "camel", "feed": ["grain", "fiber", "apple"], "tame": 4, "ride": true},
	"chicken": {"n": "Курица", "b": [2, 8], "hp": 7, "w": 0.8, "r": 3.8, "mood": "calm", "herd": 4, "poultry": 1, "feather": 4, "rad": 0.14, "s": "chicken", "feed": ["grain", "rice", "corn", "seeds"], "tame": 1},
	"monkey": {"n": "Обезьяна", "b": [8], "hp": 24, "w": 1.6, "r": 6.6, "mood": "flee", "herd": 4, "meat": 2, "hide": 1, "bone": 1, "rad": 0.22, "s": "monkey"},
	"croc": {"n": "Крокодил", "b": [10, 8], "hp": 120, "w": 0.7, "r": 4.6, "mood": "wild", "dmg": 28, "herd": 1, "meat": 7, "hide": 4, "bone": 2, "rad": 0.40, "s": "croc"},
})


static func pick(biome: int, night: bool) -> String:
	var pool: Array[String] = []
	for id: String in ALL:
		var d: Dictionary = ALL[id]
		if not (d.b as Array).has(biome):
			continue
		var n := 3
		if d.mood == "wild":
			n = 3 if night else 1
			if d.get("night", false) and not night:
				n = 1 if id != "wolf" else 0
		elif d.mood == "angry":
			n = 1
		for i in n:
			pool.append(id)
	return "" if pool.is_empty() else pool[G.rng.randi() % pool.size()]
