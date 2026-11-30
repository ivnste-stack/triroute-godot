// Syllables for town names. The first sets came from legacy/src/086-logistics.js (CITY_A, CITY_M, CITY_B, VIL_B);
// they are wider now: every state takes its own share of them (gen_towns), so neighbours sound different and
// every world has towns of its own.
#pragma once
#include <vector>
#include <string>
namespace tr {
static const std::vector<std::string> CITY_A = {"Нов", "Бер", "Гран", "Сол", "Віл", "Мар", "Кор", "Тал", "Ост", "Дар", "Лім", "Сен", "Ар", "Вест", "Річ", "Зал",
	"Бор", "Вер", "Глин", "Дуб", "Жит", "Зор", "Кам", "Кал", "Лев", "Луг", "Мир", "Озер", "Пол", "Рад", "Сок", "Тер", "Хол", "Чер", "Яс", "Біл",
	"Вол", "Гор", "Дол", "Злат", "Крем", "Лис", "Мост", "Ніж", "Обол", "Пер", "Роз", "Свят", "Сив", "Тур", "Ус", "Хмел", "Цвіт", "Шир", "Яр",
	"Ал", "Ерм", "Кар", "Мон", "Нар", "Ор", "Сар", "Тар", "Вал", "Кин", "Лун", "Рен", "Брод", "Ган", "Фел", "Мел", "Вин", "Бал", "Кас", "Рів",
	"Лан", "Сал", "Тор", "Дор", "Мал", "Бред", "Ліб", "Ном", "Ків", "Ас", "Ель", "Іл", "Ом", "Ул"};
static const std::vector<std::string> CITY_M = {"о", "е", "ан", "ор", "ел", "ар", "ін", "ос", "ур", "ив", "ес", "ал", "ен", "и", "ер", "ол", "ав", "ат", "ем", "ун",
	"ір", "ас", "от", "ил"};
static const std::vector<std::string> CITY_B = {"град", "порт", "бург", "ополь", "ен", "ія", "ов", "ар", "іс", "мир", "ськ", "віль", "анда", "ехт",
	"ів", "ець", "ин", "иця", "ород", "гай", "слав", "бір", "брід", "ум", "ера", "ета", "она", "ріг", "вал", "тин", "стан", "ава", "ада", "ель",
	"ант", "ова", "ин", "еш", "ея", "ор", "ак", "ан", "ія", "оль", "енбург", "ерт", "іца", "ад"};
static const std::vector<std::string> VIL_B = {"івка", "ичі", "ине", "ове", "ка", "ці", "ин", "енки", "ище", "ани", "ок", "енці", "ята", "ина", "ївка", "иця"};
// the sets of the first version: the towns' places are drawn by the same generator as their names were, so
// gen_towns still draws those names (and throws them away) to keep every world as it was
static const std::vector<std::string> OLD_A = {"Нов", "Бер", "Гран", "Сол", "Віл", "Мар", "Кор", "Тал", "Ост", "Дар", "Лім", "Сен", "Ар", "Вест", "Річ", "Зал"};
static const std::vector<std::string> OLD_M = {"о", "е", "ан", "ор", "ел", "ар", "ін", "ос", "ур", "ив", "ес", "ал"};
static const std::vector<std::string> OLD_B = {"град", "порт", "бург", "ополь", "ен", "ія", "ов", "ар", "іс", "мир", "ськ", "віль", "анда", "ехт"};
static const std::vector<std::string> OLD_V = {"івка", "ичі", "ине", "ове", "ка", "ці", "ин", "енки"};
} // namespace tr
