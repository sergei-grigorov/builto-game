class_name Species
## Звери: где живут, как себя ведут, что с них взять.
## b биомы, hp, w и r скорости шага и бега, mood: flee убегает, wild нападает, calm мирный, feed чем кормить.
## burst - на сколько секунд рывка хватает дыхания, tired - скорость выдохшегося; у кого их нет, тот не устаёт.
## warn - сколько секунд рычит, прежде чем броситься; quit и chase - на скольких метрах и через сколько секунд бросает погоню.

static var ALL: Dictionary = Lang.deep({
	"deer": {"n": "Олень", "b": [2, 3], "hp": 54, "w": 1.3, "r": 8.2, "mood": "flee", "herd": 4, "meat": 7, "hide": 2, "bone": 3, "fat": 1, "rad": 0.34, "cry": "deer", "rare": 0.05, "burst": 7.0, "tired": 4.7},
	"doe": {"n": "Косуля", "b": [2, 3, 4], "hp": 45, "w": 1.3, "r": 8.0, "mood": "flee", "herd": 5, "meat": 5, "hide": 2, "bone": 2, "fat": 1, "rad": 0.32, "burst": 6.5, "tired": 4.6},
	"boar": {"n": "Кабан", "b": [3, 10, 8], "hp": 70, "w": 1.1, "r": 6.2, "mood": "angry", "dmg": 13, "herd": 3, "meat": 7, "hide": 2, "bone": 2, "fat": 4, "rad": 0.36, "s": "boar", "burst": 5.0, "tired": 4.6, "warn": 1.1, "quit": 18.0, "chase": 15.0},
	"rabbit": {"n": "Заяц", "b": [2, 3, 4, 7], "hp": 10, "w": 1.5, "r": 7.2, "mood": "flee", "herd": 3, "meat": 1, "hide": 1, "rad": 0.16, "hop": true, "burst": 4.5, "tired": 4.1, "zig": true},
	"wolf": {"n": "Волк", "b": [3, 4, 5], "hp": 60, "w": 1.6, "r": 6.9, "mood": "wild", "dmg": 11, "herd": 3, "meat": 3, "hide": 2, "bone": 2, "rad": 0.30, "s": "growl", "cry": "howl", "night": true, "feed": ["meat", "poultry", "bone"], "tame": 5, "to": "dog", "burst": 10.0, "tired": 5.2, "quit": 26.0, "chase": 24.0},
	"fox": {"n": "Лиса", "b": [2, 3, 4], "hp": 22, "w": 1.6, "r": 7.4, "mood": "flee", "herd": 1, "meat": 1, "hide": 2, "bone": 1, "rad": 0.20, "s": "yap", "burst": 6.5, "tired": 4.6},
	"dog": {"n": "Собака", "b": [], "hp": 60, "w": 1.7, "r": 7.0, "mood": "pet", "dmg": 12, "herd": 1, "meat": 0, "hide": 0, "rad": 0.26, "s": "bark", "feed": ["meat", "meat_cooked", "bone"], "tame": 2},
	"bear": {"n": "Медведь", "b": [3, 4, 9], "hp": 180, "w": 1.2, "r": 6.4, "mood": "angry", "dmg": 30, "herd": 1, "meat": 12, "hide": 5, "bone": 4, "fat": 8, "rad": 0.55, "s": "bear", "burst": 5.0, "tired": 4.8, "warn": 1.3, "quit": 19.0, "chase": 15.0},
	"polar": {"n": "Белый медведь", "b": [5], "hp": 200, "w": 1.2, "r": 6.4, "mood": "wild", "dmg": 32, "herd": 1, "meat": 12, "hide": 6, "bone": 4, "fat": 10, "rad": 0.55, "s": "bear", "tone": -0.16, "burst": 5.0, "tired": 4.8, "warn": 1.3, "quit": 19.0, "chase": 15.0},
	"tiger": {"n": "Тигр", "b": [8], "hp": 125, "w": 1.5, "r": 7.6, "mood": "wild", "dmg": 26, "herd": 1, "meat": 6, "hide": 4, "bone": 3, "fat": 2, "rad": 0.36, "s": "tiger", "night": true, "burst": 4.5, "tired": 4.6, "quit": 24.0, "chase": 14.0},
	"cow": {"n": "Корова", "b": [2], "hp": 86, "w": 0.9, "r": 4.6, "mood": "calm", "herd": 4, "meat": 12, "hide": 4, "bone": 4, "fat": 4, "rad": 0.46, "s": "cow", "feed": ["grain", "fiber", "carrot", "corn", "cabbage"], "tame": 3},
	"sheep": {"n": "Овца", "b": [2, 9], "hp": 35, "w": 0.9, "r": 4.6, "mood": "calm", "herd": 6, "meat": 4, "hide": 1, "bone": 2, "fat": 2, "rad": 0.32, "s": "sheep", "feed": ["grain", "fiber", "carrot", "cabbage"], "tame": 2, "wool": 3},
	"goat": {"n": "Коза", "b": [9, 7, 6], "hp": 38, "w": 1.0, "r": 5.2, "mood": "calm", "herd": 5, "meat": 4, "hide": 2, "bone": 2, "rad": 0.30, "s": "goat", "feed": ["grain", "fiber", "carrot", "cabbage", "berries"], "tame": 2},
	"horse": {"n": "Лошадь", "b": [2, 7], "hp": 110, "w": 1.5, "r": 10.5, "mood": "flee", "herd": 5, "meat": 10, "hide": 4, "bone": 4, "rad": 0.44, "s": "snort", "cry": "horse", "feed": ["apple", "carrot", "grain"], "tame": 5, "ride": true, "burst": 14.0, "tired": 6.8},
	"camel": {"n": "Верблюд", "b": [6], "hp": 112, "w": 1.2, "r": 8.0, "mood": "calm", "herd": 3, "meat": 10, "hide": 4, "bone": 4, "fat": 6, "rad": 0.46, "s": "camel", "feed": ["grain", "fiber", "apple"], "tame": 4, "ride": true},
	"chicken": {"n": "Курица", "b": [2, 8], "hp": 7, "w": 0.8, "r": 3.8, "mood": "calm", "herd": 4, "poultry": 1, "feather": 4, "rad": 0.14, "s": "chicken", "feed": ["grain", "rice", "corn", "seeds"], "tame": 1},
	"monkey": {"n": "Обезьяна", "b": [8], "hp": 24, "w": 1.6, "r": 6.6, "mood": "flee", "herd": 4, "meat": 2, "hide": 1, "bone": 1, "rad": 0.22, "s": "monkey", "burst": 5.0, "tired": 4.2},
	"croc": {"n": "Крокодил", "b": [10, 8], "hp": 120, "w": 0.7, "r": 4.6, "mood": "wild", "dmg": 28, "herd": 1, "meat": 7, "hide": 4, "bone": 2, "rad": 0.40, "s": "croc", "burst": 3.5, "tired": 2.4, "quit": 14.0, "chase": 8.0},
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
