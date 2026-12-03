extends RefCounted

const Fight = preload("res://scripts/combat/match.gd")
var wait := 0
var hold := 0
var keys := 0

func decide(state, level: int) -> int:
	wait -= 1
	if wait > 0:
		return keys if wait > hold else keys & (Fight.LEFT | Fight.RIGHT | Fight.BLOCK)
	var me: Dictionary = state.fighters[1]
	var foe: Dictionary = state.fighters[0]
	var gap: float = absf(foe.x-me.x)
	var toward := Fight.RIGHT if foe.x > me.x else Fight.LEFT
	var away := Fight.LEFT if toward == Fight.RIGHT else Fight.RIGHT
	wait = [25,17,12][level]+randi_range(0,6)
	hold = wait-4
	keys = toward
	if gap < 62 and foe.move >= 0 and randf() < [0.26,0.55,0.76][level]:
		keys = Fight.BLOCK
	elif gap < 120 and me.energy >= 100 and randf() < .65:
		keys = Fight.ULT
	elif gap < 80 and me.energy >= 25 and randf() < .46:
		keys = Fight.SPECIAL
	elif gap < 48:
		keys = [Fight.LIGHT | toward,Fight.KICK,Fight.HEAVY][randi_range(0,2)]
		if level > 0 and foe.stun > 0:
			keys = Fight.LIGHT if gap < 34 else Fight.KICK
	elif gap < 80 and randf() < .13:
		keys = away
	elif randf() < .14:
		keys = toward | Fight.UP
	return keys
