class_name DateText
extends RefCounted
## Dates on screen (HPA-1271). CalendarRules turns the day counter into
## numbers and English names; these build the translated text. Templates use
## named placeholders, so each language orders day and month its own way
## ("5 Mar" in English, "3月5日" in Japanese and Traditional Chinese).

## "5 Mar"
static func short(day: int) -> String:
	var date := CalendarRules.date(day)
	return _t("{day} {month}").format({
		"day": date["day"],
		"month": _t(CalendarRules.month_short_name(date["month"])),
	})

## "5 March"
static func long(day: int) -> String:
	var date := CalendarRules.date(day)
	return _t("{day} {month}").format({
		"day": date["day"],
		"month": _t(CalendarRules.month_name(date["month"])),
	})

## "Mon 5 Mar"
static func with_weekday(day: int) -> String:
	var date := CalendarRules.date(day)
	return _t("{weekday} {date}").format({
		"weekday": _t(CalendarRules.weekday_name(date["weekday"])),
		"date": short(day),
	})

## "March, Year 1"
static func month_year(day: int) -> String:
	var date := CalendarRules.date(day)
	return _t("{month}, Year {year}").format({
		"month": _t(CalendarRules.month_name(date["month"])),
		"year": date["year"],
	})

## "Spring · Year 1"
static func season_year(day: int) -> String:
	var date := CalendarRules.date(day)
	return _t("{season} · Year {year}").format({
		"season": _t(CalendarRules.season_name(date["season"])),
		"year": date["year"],
	})

## "Spring"
static func season(day: int) -> String:
	return _t(CalendarRules.season_name(CalendarRules.date(day)["season"]))

## "spring", "spring and summer", "spring, autumn and winter": seasons as
## words inside a sentence, in CalendarRules.Season order.
static func season_list(seasons: Array) -> String:
	var words: Array[String] = []
	for season in seasons:
		words.append(_t(CalendarRules.season_name(season).to_lower()))
	match words.size():
		1:
			return words[0]
		2:
			return _t("{a} and {b}").format({"a": words[0], "b": words[1]})
		3:
			return _t("{a}, {b} and {c}").format({"a": words[0], "b": words[1], "c": words[2]})
	return _t("every season")

## "Turnip grows in spring." The refusal for planting a seed out of season.
static func grows_in(kind: int) -> String:
	return _t("{crop} grows in {seasons}.").format({
		"crop": _t(GameRules.crop_display_name(kind)),
		"seasons": season_list(GameRules.crop_seasons(kind)),
	})

static func _t(text: String) -> String:
	return String(TranslationServer.translate(text))
