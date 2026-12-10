class_name InfData
extends RefCounted
## «Інфраструктура»: the registry of the world's economy — every resource, the 16 classes of enterprises,
## every enterprise's recipe and needs, the settlements' needs by their level, the player's networks and what
## they are built of. Nothing here moves: the generator (InfWorld) and the economic tick (InfSim) read it.
##
## Units: goods in tonnes a day; gas in thousand m³; water and sewage in thousand m³ a day; electricity and heat
## in MW (the day's average); internet in Gbit/s. A price is $ a unit (power and heat: $ a MW for a day).
## A recipe is for one «cycle» of the enterprise: what it takes and gives for a cycle, its capacity is cycles
## a day. Its needs besides the inputs are a thousand cycles' worth: pw — MW, wt — technical water,
## wp — drinking water (thousand m³), wk — workers, mc — tonnes of industrial machinery (the equipment's
## upkeep), tc — modern enterprises lose efficiency without internet.

## the 16 classes: [name, its plants (a line), the SVG icon, the colour]
const CLS := [
	["Видобувна промисловість", "Шахти, рудники та кар'єри", "ore", "#c79a63"],
	["Нафтогазова промисловість", "Нафтовидобуток, газовидобуток, НПЗ", "flame", "#9a7bd0"],
	["Важка промисловість", "Металургійні та мідеплавильні заводи", "beam", "#d0735a"],
	["Машинобудування", "Машинобудівні, автомобільні, суднобудівні заводи", "gear", "#8fa3b8"],
	["Хімічна промисловість", "Хімічні, фармацевтичні заводи, ядерне паливо", "flask", "#c46fb6"],
	["Будівельна промисловість", "Цемент, бетон, скло, труби, асфальт", "crane", "#b5a58c"],
	["Сільське господарство", "Зернові, тваринницькі, рибні господарства", "tractor", "#9cc35a"],
	["Харчова промисловість", "Харчові комбінати, млини", "apple", "#e0a64a"],
	["Деревообробна промисловість", "Лісові господарства, лісопильні, паперові", "tree", "#5fae6e"],
	["Легка промисловість", "Текстильні, швейні, меблеві фабрики", "shirt", "#e38aa0"],
	["Електроніка та електротехніка", "Кремній, компоненти, кабелі, оптоволокно", "cpu", "#4fc3c9"],
	["Енергетика", "АЕС, ТЕС, ГЕС, ТЕЦ, сонячні та вітрові", "bolt", "#f1c453"],
	["Водопостачання", "Водозабірні, водоочисні, опріснювальні", "drop", "#5b9cf0"],
	["Переробка відходів", "Сортувальні, переробні, очисні споруди", "recycle", "#7fb08a"],
	["Телекомунікації", "Дата-центри, шлюзи, вузли зв'язку", "antenna", "#a78bfa"],
	["Торгівля та споживання", "Магазини, лікарні, АЗС у містах", "cart", "#f08a5d"]]

## what a resource travels by: goods — the roads, railways and the sea; the rest by their own networks
const KIND := {"bulk": "Сипучий вантаж", "liq": "Рідкий вантаж", "gas": "Газ", "box": "Штучний вантаж", "pw": "Електромережа",
	"heat": "Тепломережа", "wat": "Водопровід", "sew": "Каналізація", "net": "Інтернет"}
const GOODS := ["bulk", "liq", "gas", "box"]

## the resources: id → [name, class, unit, price, kind]
const RES := {
	"coal_e": ["Енергетичне вугілля", 0, "т", 90.0, "bulk"],
	"coal_k": ["Коксівне вугілля", 0, "т", 180.0, "bulk"],
	"iron_ore": ["Залізна руда", 0, "т", 110.0, "bulk"],
	"copper_ore": ["Мідна руда", 0, "т", 600.0, "bulk"],
	"uranium": ["Уранова руда", 0, "т", 100000.0, "box"],
	"stone": ["Камінь", 0, "т", 15.0, "bulk"],
	"sand": ["Пісок", 0, "т", 12.0, "bulk"],
	"limestone": ["Вапняк", 0, "т", 20.0, "bulk"],
	"quartz": ["Кварц", 0, "т", 60.0, "bulk"],
	"salt": ["Сіль", 0, "т", 70.0, "bulk"],
	"phosphate": ["Фосфатна руда", 0, "т", 150.0, "bulk"],
	"potash": ["Калійні солі", 0, "т", 300.0, "bulk"],
	"cement_add": ["Цементні добавки", 0, "т", 25.0, "bulk"],
	"oil": ["Нафта", 1, "т", 550.0, "liq"],
	"gas": ["Природний газ", 1, "тис. м³", 350.0, "gas"],
	"fuel": ["Паливо", 1, "т", 900.0, "liq"],
	"bitumen": ["Бітум", 1, "т", 450.0, "liq"],
	"petrochem": ["Нафтохімічна сировина", 1, "т", 600.0, "liq"],
	"steel": ["Сталь", 2, "т", 700.0, "box"],
	"copper": ["Мідь", 2, "т", 9000.0, "box"],
	"machinery": ["Промислова техніка", 3, "т", 15000.0, "box"],
	"vehicles": ["Транспортні засоби", 3, "т", 20000.0, "box"],
	"fertilizer": ["Добрива", 4, "т", 400.0, "bulk"],
	"plastic": ["Пластик", 4, "т", 1300.0, "box"],
	"reagents": ["Хімічні реагенти", 4, "т", 800.0, "liq"],
	"medicine": ["Медикаменти", 4, "т", 60000.0, "box"],
	"nuclear_fuel": ["Ядерне паливо", 4, "т", 1500000.0, "box"],
	"cement": ["Цемент", 5, "т", 110.0, "bulk"],
	"concrete": ["Бетон", 5, "т", 70.0, "bulk"],
	"glass": ["Скло", 5, "т", 600.0, "box"],
	"pipes": ["Труби", 5, "т", 1100.0, "box"],
	"asphalt": ["Асфальт", 5, "т", 80.0, "bulk"],
	"grain": ["Зерно", 6, "т", 230.0, "bulk"],
	"produce": ["Сільгосппродукція", 6, "т", 500.0, "box"],
	"fiber": ["Натуральні волокна", 6, "т", 1800.0, "bulk"],
	"food": ["Продовольство", 7, "т", 1500.0, "box"],
	"timber": ["Деревина", 8, "т", 80.0, "bulk"],
	"lumber": ["Пиломатеріали", 8, "т", 300.0, "box"],
	"paper": ["Папір і картон", 8, "т", 800.0, "box"],
	"fabric": ["Тканини", 9, "т", 4000.0, "box"],
	"clothing": ["Одяг", 9, "т", 15000.0, "box"],
	"household": ["Побутові товари", 9, "т", 5000.0, "box"],
	"silicon": ["Очищений кремній", 10, "т", 20000.0, "box"],
	"components": ["Електронні компоненти", 10, "т", 200000.0, "box"],
	"electronics": ["Електроніка", 10, "т", 60000.0, "box"],
	"el_equip": ["Електрообладнання", 10, "т", 12000.0, "box"],
	"cable": ["Електричні кабелі", 10, "т", 9000.0, "box"],
	"optic": ["Оптоволокно", 10, "т", 30000.0, "box"],
	"power": ["Електроенергія", 11, "МВт", 1440.0, "pw"],
	"heat": ["Теплова енергія", 11, "МВт", 600.0, "heat"],
	"water_t": ["Технічна вода", 12, "тис. м³", 400.0, "wat"],
	"water_p": ["Питна вода", 12, "тис. м³", 1200.0, "wat"],
	"scrap": ["Металобрухт", 13, "т", 350.0, "bulk"],
	"rplastic": ["Відсортована пластикова фракція", 13, "т", 300.0, "bulk"],
	"rpaper": ["Відсортована паперова фракція", 13, "т", 120.0, "bulk"],
	"internet": ["Інтернет-послуги", 14, "Гбіт/с", 300.0, "net"],
	"waste": ["Тверді відходи", 15, "т", 0.0, "bulk"],
	"sewage": ["Стічні води", 15, "тис. м³", 0.0, "sew"]}

## the sorted fractions are the waste complexes' own stock: they go no further than the complex next door
const LOCAL := ["rplastic", "rpaper"]

## the deposits a generator places (an extraction plant stands only on one): id → [name, the icon]
const DEP := {"coal": ["Вугілля", "coal"], "coal_k": ["Коксівне вугілля", "coal"], "iron": ["Залізна руда", "ore"], "copper": ["Мідна руда", "ore"],
	"uranium": ["Уран", "atom"], "stone": ["Камінь", "ore"], "sand": ["Пісок", "ore"], "limestone": ["Вапняк", "ore"], "quartz": ["Кварц", "gem"],
	"salt": ["Сіль", "ore"], "phosphate": ["Фосфати", "ore"], "potash": ["Калійні солі", "ore"], "clay": ["Глина й гіпс", "ore"],
	"oil": ["Нафта", "barrel"], "gas": ["Газ", "gas"], "forest": ["Ліс", "tree"], "fertile": ["Родючі ґрунти", "wheat"]}

## the enterprises: id → {n name, c class, in, out, pw, wt, wp, wk, mc, tc, site, cap (a plant's usual cycles a day),
## alt (other inputs it can run on instead), d (what it is)}
const FAC := {
	# 1. extraction: only on a deposit
	"coal_mine": {"n": "Вугільна шахта", "c": 0, "in": {}, "out": {"coal_e": 1.0}, "pw": 2.0, "wt": .1, "wk": 500.0, "mc": .4, "site": "coal", "cap": 6000.0},
	"coal_k_mine": {"n": "Шахта коксівного вугілля", "c": 0, "in": {}, "out": {"coal_k": 1.0}, "pw": 2.5, "wt": .1, "wk": 600.0, "mc": .4, "site": "coal_k", "cap": 4000.0},
	"iron_mine": {"n": "Залізорудна шахта", "c": 0, "in": {}, "out": {"iron_ore": 1.0}, "pw": 3.0, "wk": 250.0, "mc": .4, "site": "iron", "cap": 8000.0},
	"copper_mine": {"n": "Мідна шахта", "c": 0, "in": {}, "out": {"copper_ore": 1.0}, "pw": 4.0, "wt": .3, "wk": 400.0, "mc": .5, "site": "copper", "cap": 3000.0},
	"uranium_mine": {"n": "Урановий рудник", "c": 0, "in": {}, "out": {"uranium": 1.0}, "pw": 500.0, "wk": 40000.0, "mc": 20.0, "site": "uranium", "cap": 20.0},
	"stone_q": {"n": "Кам'яний кар'єр", "c": 0, "in": {"fuel": .002}, "out": {"stone": 1.0}, "pw": .5, "wk": 100.0, "mc": .3, "site": "stone", "cap": 6000.0},
	"sand_q": {"n": "Піщаний кар'єр", "c": 0, "in": {"fuel": .0015}, "out": {"sand": 1.0}, "pw": .3, "wk": 60.0, "mc": .2, "site": "sand", "cap": 6000.0},
	"lime_q": {"n": "Вапняковий кар'єр", "c": 0, "in": {"fuel": .002}, "out": {"limestone": 1.0}, "pw": .5, "wk": 90.0, "mc": .3, "site": "limestone", "cap": 5000.0},
	"quartz_q": {"n": "Кварцовий кар'єр", "c": 0, "in": {"fuel": .003}, "out": {"quartz": 1.0}, "pw": .8, "wk": 200.0, "mc": .4, "site": "quartz", "cap": 1500.0},
	"salt_mine": {"n": "Соляний рудник", "c": 0, "in": {}, "out": {"salt": 1.0}, "pw": 3.0, "wk": 300.0, "mc": .3, "site": "salt", "cap": 2000.0},
	"phos_mine": {"n": "Фосфатний рудник", "c": 0, "in": {}, "out": {"phosphate": 1.0}, "pw": 3.0, "wk": 250.0, "mc": .3, "site": "phosphate", "cap": 4000.0},
	"potash_mine": {"n": "Калійний рудник", "c": 0, "in": {}, "out": {"potash": 1.0}, "pw": 4.0, "wk": 300.0, "mc": .3, "site": "potash", "cap": 3000.0},
	"clay_q": {"n": "Кар'єр мінеральної сировини", "c": 0, "in": {"fuel": .002}, "out": {"cement_add": 1.0}, "pw": .4, "wk": 80.0, "mc": .2, "site": "clay", "cap": 3000.0,
		"d": "Глина, гіпс та інша допоміжна мінеральна сировина для цементу"},
	# 2. oil and gas
	"oil_well": {"n": "Нафтовидобувна станція", "c": 1, "in": {}, "out": {"oil": 1.0}, "pw": 3.0, "wk": 30.0, "mc": .3, "site": "oil", "cap": 15000.0},
	"oil_rig": {"n": "Нафтова платформа", "c": 1, "in": {}, "out": {"oil": 1.0}, "pw": 3.0, "wk": 40.0, "mc": .4, "site": "sea", "cap": 15000.0,
		"d": "Морський видобуток нафти: нафта йде на берег нафтопроводом по дну, люди — вертольотом і судном"},
	"gas_field": {"n": "Газовидобувний комплекс", "c": 1, "in": {}, "out": {"gas": 1.0}, "pw": 1.0, "wk": 15.0, "mc": .2, "site": "gas", "cap": 30000.0,
		"d": "Видобуток і очищення природного газу"},
	"refinery": {"n": "НПЗ", "c": 1, "in": {"oil": 1.0}, "out": {"fuel": .78, "bitumen": .05, "petrochem": .12}, "pw": 4.0, "wt": .6, "wk": 60.0, "mc": .2, "cap": 20000.0,
		"d": "Нафтопереробний завод: з тонни нафти — паливо, бітум і нафтохімічна сировина"},
	# 3. heavy industry
	"steel_bf": {"n": "Металургійний комбінат", "c": 2, "in": {"iron_ore": 1.6, "coal_k": .75, "limestone": .25}, "out": {"steel": 1.0}, "pw": 25.0, "wt": 4.0, "wk": 1200.0, "mc": 1.0, "cap": 6000.0,
		"d": "Коксування, доменний чавун і прокат сталі в одному комбінаті"},
	"steel_eaf": {"n": "Електрометалургійний завод", "c": 2, "in": {"scrap": 1.1}, "out": {"steel": 1.0}, "pw": 19.0, "wt": 2.0, "wk": 400.0, "mc": .8, "cap": 2000.0,
		"d": "Сталь із металобрухту в електродугових печах"},
	"copper_smelter": {"n": "Мідеплавильний завод", "c": 2, "in": {"copper_ore": 4.0, "reagents": .05}, "out": {"copper": 1.0}, "pw": 146.0, "wt": 10.0, "wk": 1500.0, "mc": 2.0, "cap": 400.0},
	# 4. machinery
	"mach_plant": {"n": "Машинобудівний завод", "c": 3, "in": {"steel": 1.1, "el_equip": .15, "components": .01}, "out": {"machinery": 1.0}, "pw": 400.0, "wt": 10.0, "wk": 20000.0, "mc": 5.0, "tc": 1, "cap": 150.0},
	"auto_plant": {"n": "Автомобільний завод", "c": 3, "in": {"steel": .8, "plastic": .15, "electronics": .02, "glass": .04}, "out": {"vehicles": 1.0}, "pw": 300.0, "wt": 8.0, "wk": 15000.0, "mc": 5.0, "tc": 1, "cap": 300.0,
		"d": "Вантажівки та автобуси"},
	"rail_plant": {"n": "Завод залізничного транспорту", "c": 3, "in": {"steel": 1.0, "el_equip": .1, "electronics": .01}, "out": {"vehicles": 1.0}, "pw": 300.0, "wt": 8.0, "wk": 18000.0, "mc": 5.0, "tc": 1, "cap": 60.0,
		"d": "Локомотиви й вагони"},
	"ship_plant": {"n": "Суднобудівний завод", "c": 3, "in": {"steel": 1.1, "el_equip": .06, "electronics": .005}, "out": {"vehicles": 1.0}, "pw": 200.0, "wt": 6.0, "wk": 12000.0, "mc": 4.0, "tc": 1, "site": "coast", "cap": 150.0,
		"d": "Судна: стоїть лише на узбережжі"},
	"air_plant": {"n": "Авіабудівний завод", "c": 3, "in": {"steel": .6, "electronics": .06, "machinery": .1}, "out": {"vehicles": 1.0}, "pw": 600.0, "wt": 10.0, "wk": 60000.0, "mc": 8.0, "tc": 1, "cap": 10.0,
		"d": "Літаки (спрощено: без алюмінію й композитів)"},
	# 5. chemistry
	"fert_n": {"n": "Завод азотних добрив", "c": 4, "in": {"gas": .9}, "out": {"fertilizer": 1.0}, "pw": 60.0, "wt": 5.0, "wk": 300.0, "mc": .5, "cap": 2000.0},
	"fert_p": {"n": "Завод фосфорних добрив", "c": 4, "in": {"phosphate": 2.2, "reagents": .3}, "out": {"fertilizer": 1.0}, "pw": 30.0, "wt": 3.0, "wk": 400.0, "mc": .5, "cap": 1500.0},
	"fert_k": {"n": "Завод калійних добрив", "c": 4, "in": {"potash": 1.6}, "out": {"fertilizer": 1.0}, "pw": 30.0, "wt": 2.0, "wk": 300.0, "mc": .5, "cap": 1500.0},
	"petrochem_plant": {"n": "Нафтохімічний завод", "c": 4, "in": {"petrochem": 1.25}, "out": {"plastic": 1.0}, "pw": 150.0, "wt": 4.0, "wk": 500.0, "mc": 1.0, "tc": 1, "cap": 1500.0},
	"chem_plant": {"n": "Хімічний завод", "c": 4, "in": {"salt": 1.2, "petrochem": .3}, "out": {"reagents": 1.0}, "pw": 104.0, "wt": 6.0, "wk": 700.0, "mc": 1.0, "tc": 1, "cap": 800.0},
	"pharma": {"n": "Фармацевтичний завод", "c": 4, "in": {"reagents": 2.0, "petrochem": .5}, "out": {"medicine": 1.0}, "pw": 1500.0, "wp": 40.0, "wk": 150000.0, "mc": 20.0, "tc": 1, "cap": 20.0},
	"nfuel_plant": {"n": "Завод ядерного палива", "c": 4, "in": {"uranium": 8.0, "reagents": 2.0}, "out": {"nuclear_fuel": 1.0}, "pw": 20000.0, "wt": 50.0, "wk": 2000000.0, "mc": 100.0, "tc": 1, "cap": .5},
	# 6. construction
	"cement_plant": {"n": "Цементний завод", "c": 5, "in": {"limestone": 1.25, "cement_add": .3, "fuel": .08}, "out": {"cement": 1.0}, "pw": 4.6, "wt": .5, "wk": 150.0, "mc": .4, "cap": 5000.0},
	"concrete_plant": {"n": "Бетонний завод", "c": 5, "in": {"cement": .13, "stone": .5, "sand": .32}, "out": {"concrete": 1.0}, "pw": .5, "wt": .15, "wk": 40.0, "mc": .1, "cap": 4000.0,
		"d": "Свіжий бетон далеко не возять: завод стоїть біля будівництва"},
	"glass_plant": {"n": "Скляний завод", "c": 5, "in": {"sand": .75, "reagents": .2, "limestone": .2, "fuel": .12}, "out": {"glass": 1.0}, "pw": 15.0, "wt": 1.0, "wk": 300.0, "mc": .5, "cap": 600.0},
	"pipe_steel": {"n": "Завод сталевих труб", "c": 5, "in": {"steel": 1.05}, "out": {"pipes": 1.0}, "pw": 15.0, "wk": 400.0, "mc": .6, "cap": 800.0},
	"pipe_plastic": {"n": "Завод пластикових труб", "c": 5, "in": {"plastic": 1.02}, "out": {"pipes": 1.0}, "pw": 30.0, "wk": 300.0, "mc": .5, "cap": 300.0},
	"asphalt_plant": {"n": "Асфальтний завод", "c": 5, "in": {"stone": .65, "sand": .3, "bitumen": .055, "fuel": .008}, "out": {"asphalt": 1.0}, "pw": 1.0, "wk": 30.0, "mc": .1, "cap": 3000.0,
		"d": "Гарячу суміш возять недалеко: завод стоїть біля доріг, що будуються"},
	# 7. farming: by the climate and the season
	"grain_farm": {"n": "Зернова ферма", "c": 6, "in": {"fertilizer": .05, "fuel": .02}, "out": {"grain": 1.0}, "pw": .5, "wt": 50.0, "wk": 30.0, "mc": .5, "site": "fertile", "cap": 3000.0, "season": true},
	"veg_farm": {"n": "Овочева ферма", "c": 6, "in": {"fertilizer": .03, "fuel": .01}, "out": {"produce": 1.0}, "pw": 2.0, "wt": 100.0, "wk": 150.0, "mc": .5, "site": "fertile", "cap": 1500.0, "season": true},
	"livestock": {"n": "Тваринницька ферма", "c": 6, "in": {"grain": 3.0}, "out": {"produce": 1.0}, "pw": 10.0, "wt": 20.0, "wk": 200.0, "mc": .4, "cap": 800.0,
		"d": "М'ясо й молоко: корм — зерно"},
	"fish_farm": {"n": "Рибне господарство", "c": 6, "in": {"grain": 1.2}, "out": {"produce": 1.0}, "pw": 5.0, "wk": 300.0, "mc": .4, "site": "coast", "cap": 300.0},
	"fiber_farm": {"n": "Волоконне господарство", "c": 6, "in": {"fertilizer": .1, "fuel": .03}, "out": {"fiber": 1.0}, "pw": 1.0, "wt": 200.0, "wk": 200.0, "mc": .5, "site": "fertile", "cap": 500.0, "season": true},
	# 8. food
	"grain_mill": {"n": "Зернопереробний комбінат", "c": 7, "in": {"grain": 1.3, "paper": .01}, "out": {"food": 1.0}, "pw": 20.0, "wp": 2.0, "wk": 200.0, "mc": .3, "cap": 3000.0,
		"d": "Борошно, крупи, хліб"},
	"food_plant": {"n": "Харчовий комбінат", "c": 7, "in": {"produce": 1.1, "paper": .02, "plastic": .005, "salt": .005}, "out": {"food": 1.0}, "pw": 40.0, "wp": 3.0, "wk": 600.0, "mc": .4, "cap": 2000.0,
		"d": "Молочні, м'ясні продукти, консерви"},
	# 9. wood
	"forestry": {"n": "Лісове господарство", "c": 8, "in": {"fuel": .004}, "out": {"timber": 1.0}, "pw": .2, "wk": 100.0, "mc": .2, "site": "forest", "cap": 4000.0},
	"sawmill": {"n": "Лісопильний завод", "c": 8, "in": {"timber": 1.8}, "out": {"lumber": 1.0}, "pw": 15.0, "wk": 300.0, "mc": .3, "cap": 1500.0},
	"paper_mill": {"n": "Паперовий комбінат", "c": 8, "in": {"timber": 2.5, "reagents": .08}, "out": {"paper": 1.0}, "pw": 30.0, "wt": 30.0, "wk": 300.0, "mc": .5, "cap": 1000.0},
	# 10. light industry
	"textile": {"n": "Текстильна фабрика", "c": 9, "in": {"fiber": .7, "plastic": .35}, "out": {"fabric": 1.0}, "pw": 100.0, "wt": 100.0, "wk": 4000.0, "mc": 1.0, "cap": 300.0,
		"d": "Натуральні волокна й синтетика з пластику"},
	"garment": {"n": "Швейна фабрика", "c": 9, "in": {"fabric": 1.1}, "out": {"clothing": 1.0}, "pw": 50.0, "wk": 30000.0, "mc": 2.0, "cap": 40.0},
	"furniture": {"n": "Меблева фабрика", "c": 9, "in": {"lumber": 1.2, "fabric": .1, "steel": .1}, "out": {"household": 1.0}, "pw": 40.0, "wk": 5000.0, "mc": 1.0, "cap": 200.0},
	"goods_plant": {"n": "Фабрика побутових товарів", "c": 9, "in": {"plastic": .5, "steel": .3, "glass": .15, "paper": .1}, "out": {"household": 1.0}, "pw": 80.0, "wk": 4000.0, "mc": 1.5, "tc": 1, "cap": 300.0},
	# 11. electronics
	"silicon_plant": {"n": "Кремнієвий завод", "c": 10, "in": {"quartz": 3.0, "coal_e": 1.5, "reagents": .2}, "out": {"silicon": 1.0}, "pw": 500.0, "wt": 20.0, "wk": 30000.0, "mc": 5.0, "tc": 1, "cap": 15.0,
		"d": "Від кварцу до високочистого кремнію"},
	"comp_plant": {"n": "Завод електронних компонентів", "c": 10, "in": {"silicon": .3, "copper": .3, "reagents": 2.0}, "out": {"components": 1.0}, "pw": 20000.0, "wp": 200.0, "wk": 1500000.0, "mc": 50.0, "tc": 1, "cap": 2.0,
		"d": "Пластини й мікросхеми: потрібна дуже чиста вода"},
	"elec_plant": {"n": "Завод електроніки", "c": 10, "in": {"components": .15, "plastic": .4, "copper": .1}, "out": {"electronics": 1.0}, "pw": 500.0, "wk": 60000.0, "mc": 5.0, "tc": 1, "cap": 50.0},
	"eleq_plant": {"n": "Завод електрообладнання", "c": 10, "in": {"steel": .6, "copper": .25, "components": .01}, "out": {"el_equip": 1.0}, "pw": 200.0, "wk": 15000.0, "mc": 3.0, "tc": 1, "cap": 200.0},
	"cable_plant": {"n": "Кабельний завод", "c": 10, "in": {"copper": .7, "plastic": .35}, "out": {"cable": 1.0}, "pw": 80.0, "wk": 3000.0, "mc": 1.0, "cap": 300.0},
	"optic_plant": {"n": "Завод оптоволокна", "c": 10, "in": {"quartz": 2.0, "reagents": .5, "plastic": .5}, "out": {"optic": 1.0}, "pw": 1000.0, "wk": 50000.0, "mc": 5.0, "tc": 1, "cap": 10.0},
	# 12. energy: a cycle is a MW of the day's average
	"coal_tpp": {"n": "Вугільна ТЕС", "c": 11, "in": {"coal_e": 9.6}, "out": {"power": 1.0}, "wt": 60.0, "wk": 400.0, "mc": .5, "cap": 1500.0},
	"gas_tpp": {"n": "Газова ЕС", "c": 11, "in": {"gas": 4.6}, "out": {"power": 1.0}, "wt": 20.0, "wk": 150.0, "mc": .4, "cap": 800.0},
	"npp": {"n": "АЕС", "c": 11, "in": {"nuclear_fuel": .00008}, "out": {"power": 1.0}, "wt": 120.0, "wk": 800.0, "mc": 1.0, "tc": 1, "site": "water", "cap": 2000.0},
	"hpp": {"n": "ГЕС", "c": 11, "in": {}, "out": {"power": 1.0}, "wk": 50.0, "mc": .2, "site": "hydro", "cap": 1500.0, "nature": "hydro",
		"d": "Працює на природному потоці річки, не на воді з водопроводу: менше влітку й у посуху"},
	"solar": {"n": "Сонячна ЕС", "c": 11, "in": {}, "out": {"power": 1.0}, "wk": 30.0, "mc": .1, "site": "sun", "cap": 300.0, "nature": "sun",
		"d": "Дає енергію вдень і більше влітку"},
	"wind": {"n": "Вітрова ЕС", "c": 11, "in": {}, "out": {"power": 1.0}, "wk": 30.0, "mc": .2, "site": "wind", "cap": 400.0, "nature": "wind",
		"d": "Залежить від вітру: то більше, то менше"},
	"chp": {"n": "ТЕЦ", "c": 11, "in": {"gas": 5.0}, "alt": [{"coal_e": 10.5}], "out": {"power": 1.0, "heat": 1.3}, "wt": 40.0, "wk": 400.0, "mc": .5, "cap": 600.0,
		"d": "Електроенергія й тепло для міста: на газі або вугіллі"},
	"boiler": {"n": "Котельня", "c": 11, "in": {"gas": 2.4}, "alt": [{"fuel": 2.1}], "out": {"heat": 1.0}, "wt": 5.0, "wk": 300.0, "mc": .2, "cap": 300.0},
	# 13. water: a cycle is a thousand m³
	# a pumping station with its own treatment: drinking water straight into a town's water main (one in every
	# state at the world's start, by its biggest town)
	"pump": {"n": "Насосна станція", "c": 12, "in": {}, "out": {"water_p": 1.0}, "pw": 25.0, "wk": 20.0, "mc": .05, "cap": 600.0},
	"intake": {"n": "Водозабірна станція", "c": 12, "in": {}, "out": {"water_t": 1.0}, "pw": 20.0, "wk": 15.0, "mc": .05, "site": "fresh", "cap": 3000.0, "nature": "fresh"},
	"treatment": {"n": "Водоочисна станція", "c": 12, "in": {"water_t": 1.05, "reagents": .005}, "out": {"water_p": 1.0}, "pw": 15.0, "wk": 30.0, "mc": .05, "cap": 2000.0},
	"desal": {"n": "Опріснювальна станція", "c": 12, "in": {}, "out": {"water_t": 1.0}, "pw": 150.0, "wk": 30.0, "mc": .1, "site": "coast", "cap": 800.0, "nature": "sea"},
	# 14. waste
	"sorting": {"n": "Сортувальний комплекс", "c": 13, "in": {"waste": 1.0}, "out": {"scrap": .05, "rplastic": .08, "rpaper": .15}, "pw": 2.0, "wk": 60.0, "mc": .2, "cap": 3000.0,
		"d": "Сміття має склад: із тонни — трохи металобрухту й фракцій, решта на полігон"},
	"plastic_rec": {"n": "Комплекс переробки пластику", "c": 13, "in": {"rplastic": 1.25}, "out": {"plastic": 1.0}, "pw": 40.0, "wt": 3.0, "wk": 300.0, "mc": .5, "cap": 200.0},
	"paper_rec": {"n": "Комплекс переробки паперу", "c": 13, "in": {"rpaper": 1.2}, "out": {"paper": 1.0}, "pw": 25.0, "wt": 10.0, "wk": 200.0, "mc": .4, "cap": 300.0},
	"sewage_plant": {"n": "Очисні споруди", "c": 13, "in": {"sewage": 1.0, "reagents": .003}, "out": {"water_t": .9}, "pw": 25.0, "wk": 20.0, "mc": .1, "cap": 3000.0},
	# 15. telecom: a cycle is a Gbit/s
	"telecom_node": {"n": "Вузол зв'язку", "c": 14, "in": {}, "out": {"internet": 1.0}, "pw": 8.0, "wk": 30.0, "mc": .05, "cap": 300.0,
		"d": "Мобільний і провідний зв'язок для міста: менше, ніж дата-центр, зате будується з першого дня"},
	"datacenter": {"n": "Дата-центр", "c": 14, "in": {"electronics": .0001}, "out": {"internet": 1.0}, "pw": 50.0, "wt": 1.0, "wk": 50.0, "mc": .1, "cap": 2000.0,
		"d": "Цифрові послуги: електрика, електроніка й охолодження"}}

## the settlements: [name, from (millions of people), the icon]; a level's needs come from NEED below
const LVL := [["Село", 0.0, "home"], ["Містечко", .05, "house"], ["Місто", .3, "building"], ["Велике місто", 1.0, "building"], ["Мегаполіс", 3.0, "mega"]]

## what a settlement needs, a million people a day: id → [the amount, the levels it is basic from (earlier: for development
## only, O in the table), the group of what a shortage does]; heat by the climate; asphalt — the upkeep of its streets and roads
const NEED := {
	"water_p": [150.0, 0, "base"], "food": [1500.0, 0, "base"], "power": [600.0, 0, "energy"], "fuel": [900.0, 0, "fuel"],
	"clothing": [40.0, 0, "life"], "medicine": [3.0, 0, "health"], "household": [150.0, 0, "life"],
	"concrete": [1200.0, 0, "build"], "lumber": [250.0, 0, "build"], "glass": [30.0, 0, "build"], "steel": [100.0, 0, "build"],
	"asphalt": [80.0, 0, "fuel"], "internet": [150.0, 2, "tech"], "electronics": [12.0, 2, "tech"], "heat": [700.0, 0, "energy"]}
## a level's consumption a head (the bigger the city, the more it uses)
const LVL_K := [.6, .8, 1.0, 1.15, 1.3]
## what a settlement gives off, a million people a day
const OUT_CITY := {"waste": 1100.0, "sewage": 120.0}
## what a shortage does (the table of deficits)
const SHORT := {"base": "Погіршення базових умов життя", "energy": "Зниження життєзабезпечення та продуктивності", "health": "Погіршення здоров'я населення",
	"fuel": "Обмеження транспорту", "build": "Сповільнення будівництва", "life": "Зниження рівня життя", "tech": "Сповільнення технологічного розвитку",
	"waste": "Зростання забруднення"}
const SHORT_N := {"base": "Базові потреби", "energy": "Енергія й тепло", "health": "Медицина", "fuel": "Паливо", "build": "Будматеріали",
	"life": "Товари", "tech": "Технології", "waste": "Відходи"}

## the five categories of an enterprise's needs (and the sixth, telecom, for the modern ones)
const NEEDS := [["raw", "Сировина", "box"], ["pw", "Електроенергія", "bolt"], ["wt", "Водопостачання", "drop"], ["wk", "Робоча сила", "users"],
	["mc", "Обладнання", "gear"], ["tc", "Телекомунікації", "antenna"]]

## an enterprise's state: [name, the ring's colour]
const STATE := {"ok": ["Працює", "#5bd492"], "short": ["Дефіцит", "#f1c453"], "stop": ["Зупинено", "#f0625f"], "off": ["Не підключено", "#8a97a5"]}

## the enterprises that stand inside a settlement (shown only in its card): the factories of the finished goods,
## the town's own utilities and services. The mines, farms, the plants that process raw materials or waste and
## the power stations stand out of town, each a mark on the map
const IN_CITY := {"mach_plant": true, "auto_plant": true, "rail_plant": true, "air_plant": true, "pharma": true,
	"concrete_plant": true, "grain_mill": true, "food_plant": true,
	"textile": true, "garment": true, "furniture": true, "goods_plant": true, "comp_plant": true, "elec_plant": true,
	"eleq_plant": true, "cable_plant": true, "optic_plant": true, "boiler": true, "chp": true, "treatment": true,
	"datacenter": true, "telecom_node": true}


## the networks: [name, what it carries, the unit of its capacity, the scale, the icon, what it is built of]
const NET := {
	"road": ["Автомобільні дороги", "Універсальні вантажі та пасажири", "т/добу", "Місцеві та міжнародні", "truck", ["stone", "sand", "asphalt"]],
	"rail": ["Залізниця", "Масові вантажі та пасажири", "т/добу", "Місцеві та міжнародні", "train", ["steel", "concrete", "stone"]],
	"sea": ["Морські маршрути", "Міжконтинентальні вантажі", "т/добу", "Глобальні", "ship", ["steel", "concrete", "machinery"]],
	"air": ["Авіамаршрути", "Термінові вантажі та пасажири", "т/добу", "Глобальні", "plane", ["concrete", "steel", "electronics"]],
	"power": ["Лінії електропередач", "Електроенергія", "МВт", "Національні та міжнародні", "bolt", ["steel", "cable"]],
	"water": ["Водопроводи", "Питна або технічна вода", "м³/добу", "Місцеві та регіональні", "drop", ["pipes", "concrete"]],
	"oil": ["Нафтопроводи", "Нафта або нафтопродукти", "т/добу", "Національні та міжнародні", "fuel", ["pipes", "machinery"]],
	"gas": ["Газопроводи", "Природний газ", "м³/добу", "Національні та міжнародні", "flame", ["pipes", "machinery"]],
	"heat": ["Тепломережі", "Теплова енергія", "МВт", "Місцеві", "spark", ["pipes"]],
	"sewer": ["Каналізація", "Стічні води", "м³/добу", "Місцеві", "wave", ["pipes", "concrete"]],
	"net": ["Телекомунікації", "Інтернет і цифрові послуги", "Гбіт/с", "Глобальні", "antenna", ["optic", "electronics"]]}


static func rn(r: String) -> String:
	return RES[r][0] if RES.has(r) else r


static func unit(r: String) -> String:
	return RES[r][2] if RES.has(r) else ""


static func kind(r: String) -> String:
	return RES[r][4] if RES.has(r) else "box"


static func is_goods(r: String) -> bool:
	return GOODS.has(kind(r))


static func lvl_of(pop: float) -> int:
	var l := 0
	for i in LVL.size():
		if pop >= float(LVL[i][1]):
			l = i
	return l


## the resources an enterprise takes for a cycle (its own variant of the recipe: v 0 — «in», 1… — «alt»)
static func ins(k: String, v: int = 0) -> Dictionary:
	var F: Dictionary = FAC[k]
	if v > 0 and F.has("alt") and v - 1 < F.alt.size():
		return F.alt[v - 1]
	return F.in


## a number as it reads: 1 234, 12.5, 0.08
static func num(x: float) -> String:
	var a := absf(x)
	if a >= 1e6:
		return "%s млн" % str(snappedf(x / 1e6, .01 if a < 1e7 else .1))
	if a >= 1000:
		return Ui.grp(roundi(x))
	if a >= 10:
		return str(roundi(x))
	if a >= 1:
		return str(snappedf(x, .1))
	return str(snappedf(x, .001))
