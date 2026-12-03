extends RefCounted

const LEFT = 1
const RIGHT = 2
const UP = 4
const DOWN = 8
const LIGHT = 16
const HEAVY = 32
const KICK = 64
const BLOCK = 128
const SPECIAL = 256
const ULT = 512
const DASH = 1024
const ATTACKS = LIGHT | HEAVY | KICK | SPECIAL | ULT
const FLOOR = 265.0
# Startup, active, recovery, damage, reach, cost, stun, push.
const MOVES = [
	[5,4,12,7,34,0,17,45], [12,4,23,14,43,0,24,105],
	[8,5,17,10,50,0,20,75], [10,8,27,19,87,25,27,125],
	[19,10,38,32,130,100,34,190], [7,8,23,13,62,25,23,90],
	[6,8,15,9,42,0,17,58], [7,4,18,8,43,0,19,66]
]
const POSES = [5,6,7,9,10,9,7,3]
var roster: Array
var fighters: Array = []
var picks := [0,1]
var wins := [0,0]
var phase := "intro"
var ticks := 75
var clock := 5940
var round_no := 1
var winner := -1
var pause_frames := 0
var training := false
var infinite_health := true
var infinite_energy := true
var damage_done := 0
var last_damage := 0
var best_combo := 0
var impact := Vector2.ZERO
var impact_kind := 0
var impact_id := 0

func setup(data: Array, selection: Array, practice := false) -> void:
	roster = data
	picks = selection.duplicate()
	training = practice
	reset_round()

func reset_round() -> void:
	fighters.clear()
	for i in 2:
		fighters.append({"x":205.0+230*i,"y":FLOOR,"vx":0.0,"vy":0.0,"face":1-2*i,
			"hp":100,"energy":0,"stun":0,"move":-1,"age":0,"hit":false,"prev":0,
			"buffer":0,"queued":0,"combo":0,"dash":0,"tap":0,"tap_dir":0,
			"guard":0,"cooldown":0,"pose":0,"land":0,"chain":0,"blocked":false,"blocking_hit":false})
	phase = "fight" if training else "intro"
	ticks = 75
	clock = 5940
	pause_frames = 0

func step(inputs: Array) -> void:
	if phase != "fight":
		ticks -= 1
		if ticks <= 0 and phase == "intro":
			phase = "fight"
		elif ticks <= 0 and phase == "round":
			if wins.max() >= 2:
				phase = "over"
			else:
				round_no += 1
				reset_round()
		return
	for i in 2:
		var fighter: Dictionary = fighters[i]
		var keys: int = inputs[i]
		var pressed: int = keys & ~int(fighter.prev)
		fighter.prev = keys
		if pressed & ATTACKS:
			fighter.queued = pressed & ATTACKS
			fighter.buffer = 9
		fighter["pressed"] = pressed
	if pause_frames > 0:
		pause_frames -= 1
		return
	for i in 2:
		var fighter: Dictionary = fighters[i]
		var rival: Dictionary = fighters[1-i]
		if fighter.move < 0 and fighter.stun == 0:
			fighter.face = 1 if fighter.x < rival.x else -1
		advance(i, inputs[i])
	if absf(fighters[0].x-fighters[1].x) < 26 and absf(fighters[0].y-fighters[1].y) < 35:
		var direction := 1 if fighters[0].x <= fighters[1].x else -1
		var center := clampf((fighters[0].x+fighters[1].x)*0.5, 53, 587)
		fighters[0].x = center-13*direction
		fighters[1].x = center+13*direction
	var hits := [can_hit(0),can_hit(1)]
	var moves := [fighters[0].move,fighters[1].move]
	for i in 2:
		if hits[i]:
			strike(i, inputs[1-i], moves[i])
	if training:
		if infinite_energy:
			fighters[0].energy = 100
		if fighters[1].hp <= 0 or fighters[0].hp <= 0:
			reset_round()
		return
	clock -= 1
	if fighters[0].hp <= 0 or fighters[1].hp <= 0 or clock <= 0:
		winner = -1
		if fighters[0].hp != fighters[1].hp:
			winner = 0 if fighters[0].hp > fighters[1].hp else 1
			wins[winner] += 1
		phase = "round"
		ticks = 105

func advance(i: int, keys: int) -> void:
	var f: Dictionary = fighters[i]
	var data: Resource = roster[picks[i]]
	var ground: bool = f.y >= FLOOR
	var direction := int(bool(keys & RIGHT))-int(bool(keys & LEFT))
	for field in ["buffer","stun","dash","tap","guard","cooldown","land"]:
		f[field] = maxi(0, f[field]-1)
	if f.stun == 0:
		f.combo = 0
	var pressed: int = f.pressed
	if f.stun > 0:
		f.pose = 4 if f.blocking_hit else 11
	elif f.move >= 0:
		f.age += 1
		var move: Array = MOVES[f.move]
		f.pose = POSES[f.move]
		if f.age >= move[0]+move[1]+move[2]:
			f.move = -1
			f.chain = 0
		elif f.hit and not f.blocked and f.chain < 4 and f.move in [0,2,6,7] and f.age >= move[0]+2 and f.buffer > 0 and not (keys & BLOCK):
			if begin_move(i, keys):
				f.chain += 1
	elif f.buffer > 0 and not (keys & BLOCK):
		begin_move(i, keys)
	elif ground and (pressed & DASH or (pressed & (LEFT | RIGHT) and f.tap > 0 and f.tap_dir == direction)):
		f.dash = 9
		f.vx = (direction if direction != 0 else int(f.face))*data.speed*2.3
	elif f.dash > 0:
		f.pose = 8
	else:
		f.vx = direction*data.speed
		f.pose = 1 if direction*f.face > 0 else (14 if direction else 0)
		if keys & BLOCK:
			f.pose = 4
			f.vx *= 0.24
		elif ground and keys & DOWN:
			f.pose = 3
			f.vx = 0
		elif ground and pressed & UP:
			f.vy = -290.0
		if not ground:
			f.pose = 2
		elif f.land > 0 and f.pose == 0:
			f.pose = 15
	if pressed & (LEFT | RIGHT):
		f.tap = 13
		f.tap_dir = direction
	if f.stun > 0:
		f.vx *= 0.91
	f.x = clampf(f.x+f.vx/60.0,40,600)
	f.vy += 790.0/60
	f.y = minf(FLOOR,f.y+f.vy/60)
	if f.y >= FLOOR:
		if not ground:
			f.land = 6
		f.vy = 0.0

func begin_move(i: int, keys: int) -> bool:
	var f: Dictionary = fighters[i]
	var data: Resource = roster[picks[i]]
	var queued: int = f.queued
	var index := 0
	if queued & ULT:
		index = 4
	elif queued & SPECIAL:
		index = 5 if keys & DOWN else 3
	elif queued & KICK:
		index = 2
	elif queued & HEAVY:
		index = 1
	if index <= 2:
		if f.y < FLOOR:
			index = 6
		elif keys & DOWN:
			index = 7
	var cost: int = MOVES[index][5]
	f.buffer = 0
	if f.energy < cost or (cost > 0 and f.cooldown > 0):
		return false
	f.energy -= cost
	if cost > 0:
		f.cooldown = 60 if index == 4 else 35
	if index == 5:
		if data.secondary_guard > 0:
			f.guard = data.secondary_guard
		elif data.secondary_lift > 0 and f.y >= FLOOR:
			f.vy = -data.secondary_lift
	f.move = index
	f.age = 0
	f.hit = false
	f.blocked = false
	f.vx = f.face * (data.special_lunge if index == 3 else 0.0)
	f.pose = POSES[index]
	return true

func can_hit(i: int) -> bool:
	var a: Dictionary = fighters[i]
	var b: Dictionary = fighters[1-i]
	if a.move < 0 or a.hit:
		return false
	var data: Resource = roster[picks[i]]
	if a.move == 5 and data.secondary_guard > 0:
		return false
	var move: Array = MOVES[a.move]
	var distance: float = (b.x-a.x)*a.face
	var height := 29 if b.pose == 3 else 43
	var reach: int = move[4]
	if a.move == 3:
		reach = data.special_reach
	elif a.move == 5:
		reach = data.secondary_reach
		if data.secondary_lift > 0:
			height = 55
	return a.age >= move[0] and a.age < move[0]+move[1] and distance >= -4 and distance <= reach and absf(b.y-a.y) < height

func strike(i: int, defense: int, move_id: int) -> void:
	var a: Dictionary = fighters[i]
	var b: Dictionary = fighters[1-i]
	var move: Array = MOVES[move_id]
	var blocked: bool = b.guard > 0 or (defense & BLOCK and b.move < 0 and (b.stun == 0 or b.pose == 4))
	var scaling := maxf(0.38,1.0-b.combo*0.14)
	var damage := maxi(1,roundi(move[3]*roster[picks[i]].power*roster[picks[1-i]].armor*scaling*(0.16 if blocked else 1.0)))
	if not (training and infinite_health and i == 0):
		b.hp = maxi(0,b.hp-damage)
	if training and i == 0:
		damage_done += damage
		last_damage = damage
	a.hit = true
	a.blocked = blocked
	b.move = -1
	b.chain = 0
	b.blocking_hit = blocked
	b.stun = 10 if blocked else maxi(9,move[6]-b.combo*2)
	b.combo = 0 if blocked else b.combo+1
	if training and i == 0:
		best_combo = maxi(best_combo,b.combo)
	b.vx = a.face*move[7]*(0.62 if move_id == 0 and not blocked else 1.0)
	if move_id == 3 and not blocked:
		b.stun += roster[picks[i]].special_stun
	b.pose = 4 if blocked else 11
	a.energy = mini(100,a.energy+(6 if blocked else 13))
	b.energy = mini(100,b.energy+8)
	pause_frames = 3 if blocked else 5
	impact = Vector2(b.x-a.face*11,b.y-34)
	impact_kind = 1 if blocked else (3 if move_id == 4 else 2)
	impact_id += 1
