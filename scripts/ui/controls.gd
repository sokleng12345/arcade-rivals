extends RefCounted

const Fight = preload("res://scripts/combat/match.gd")
const KEYS = [KEY_A,KEY_D,KEY_W,KEY_S,KEY_J,KEY_K,KEY_L,KEY_I,KEY_U,KEY_O,KEY_SHIFT]
const PLAYER_TWO_KEYS = [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_Z,KEY_X,KEY_C,KEY_V,KEY_B,KEY_N,KEY_CTRL]
const JOY = [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN,
	JOY_BUTTON_X,JOY_BUTTON_Y,JOY_BUTTON_B,JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_A,JOY_BUTTON_RIGHT_SHOULDER,JOY_BUTTON_LEFT_STICK]
const LABELS = ["L","H","K","G","S","U"]
const DEFAULTS = [[68,304],[519,307],[567,284],[613,307],[476,326],[563,328],[609,268]]
const SHARED = [[51,307],[145,319],[185,285],[224,319],[185,329],[269,287],[278,330]]
const TRAVEL := 33.0
const DEAD_ZONE := .29

var fingers := {}
var stick_finger: Variant = null
var stick := Vector2.ZERO
var positions: Array = []
var size := 1.0
var opacity := .68
var edit := false

func _init() -> void:
	reset()

func reset() -> void:
	positions = DEFAULTS.duplicate(true)
	release_all()

func release_all() -> void:
	fingers.clear()
	stick_finger = null
	stick = Vector2.ZERO

func use_shared_layout(right_half: bool) -> void:
	positions = SHARED.duplicate(true)
	if right_half:
		for point: Array in positions:
			point[0] = 640-point[0]
	release_all()

func restore_layout(saved: Array) -> void:
	# The old layout contained four direction buttons before the attacks.
	if saved.size() == 10 and saved.slice(0,4).all(valid_position):
		var midpoint := Vector2.ZERO
		for point: Array in saved.slice(0,4):
			midpoint += Vector2(point[0],point[1])*.25
		saved = [[midpoint.x,midpoint.y]] + saved.slice(4)
	if saved.size() != DEFAULTS.size() or not saved.all(valid_position):
		return
	for i in positions.size():
		set_center(i,Vector2(saved[i][0],saved[i][1]))

func valid_position(point: Variant) -> bool:
	return point is Array and point.size()==2 and (point[0] is int or point[0] is float) \
		and (point[1] is int or point[1] is float) and is_finite(point[0]) and is_finite(point[1])

func center(index: int) -> Vector2:
	return Vector2(positions[index][0],positions[index][1])

func set_center(index: int, at: Vector2) -> void:
	var margin := 40.0 if index==0 else 24.0
	positions[index] = [clampf(at.x,margin,640-margin),clampf(at.y,80+margin,minf(334,360-margin))]

func chosen(at: Vector2) -> int:
	var nearest := -1
	var ratio := 1.0
	for i in positions.size():
		var radius := 41.0 if i==0 else 21.0
		var candidate := center(i).distance_to(at)/(radius*size)
		if candidate < ratio:
			ratio = candidate
			nearest = i
	return nearest

func pointer(id: int, at: Vector2, down: bool, drag: bool) -> void:
	if not down:
		fingers.erase(id)
		if stick_finger == id:
			stick_finger = null
			stick = Vector2.ZERO
		return
	if drag:
		var target: int = fingers.get(id,-1)
		if edit and target >= 0:
			set_center(target,at)
		elif stick_finger == id:
			update_stick(at)
		return
	var index := chosen(at)
	if index < 0:
		return
	if index == 0 and not edit:
		if stick_finger == null:
			stick_finger = id
			update_stick(at)
	else:
		fingers[id] = index

func update_stick(at: Vector2) -> void:
	stick = ((at-center(0))/(TRAVEL*size)).limit_length()

func read(player := -1) -> int:
	var mask := 0
	for index: int in fingers.values():
		if index > 0 and not edit:
			mask |= 1 << (index+3)
	if stick_finger != null:
		mask |= direction(stick,DEAD_ZONE)
	var keyboard := PLAYER_TWO_KEYS if player == 1 else KEYS
	for i in keyboard.size():
		if Input.is_physical_key_pressed(keyboard[i]) \
				or (player < 0 and i < 4 and Input.is_physical_key_pressed(PLAYER_TWO_KEYS[i])):
			mask |= 1 << i
	var devices := Input.get_connected_joypads()
	for index in devices.size():
		if player >= 0 and player != index:
			continue
		var device: int = devices[index]
		for i in JOY.size():
			if Input.is_joy_button_pressed(device,JOY[i]):
				mask |= 1 << i
		var axis := Vector2(Input.get_joy_axis(device,JOY_AXIS_LEFT_X),Input.get_joy_axis(device,JOY_AXIS_LEFT_Y))
		mask |= direction(axis,.45)
	return mask

func direction(value: Vector2, threshold: float) -> int:
	var mask := 0
	if absf(value.x) > threshold:
		mask |= Fight.LEFT if value.x<0 else Fight.RIGHT
	if absf(value.y) > threshold+.08:
		mask |= Fight.UP if value.y<0 else Fight.DOWN
	return mask

static func label(bit: int) -> String:
	if bit < 4:
		return ["◀","▶","▲","▼"][bit]
	if bit < 10:
		return LABELS[bit-4]
	return "DASH"
