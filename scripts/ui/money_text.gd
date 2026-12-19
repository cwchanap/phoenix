class_name MoneyText
extends RefCounted
## "¥15,000": every amount on screen (HPA-955). The same in en, zh_TW and ja.

## "¥15,000", "-¥500": whole yen, digits grouped in threes with commas.
static func yen(amount: int) -> String:
	var digits := str(amount)
	var negative := digits.begins_with("-")
	if negative:
		digits = digits.substr(1)
	var groups: Array[String] = []
	while digits.length() > 3:
		groups.push_front(digits.substr(digits.length() - 3))
		digits = digits.substr(0, digits.length() - 3)
	groups.push_front(digits)
	var text := "¥" + ",".join(groups)
	return "-" + text if negative else text

## "+¥7,000": a payout still to come.
static func gain(amount: int) -> String:
	return "+" + yen(amount) if amount >= 0 else yen(amount)
