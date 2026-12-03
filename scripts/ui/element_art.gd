extends RefCounted

const ATLAS = preload("res://assets/effects/elemental.png")
const FRAME_SIZE := Vector2(160,84)
const FIGHT = preload("res://scripts/combat/match.gd")

static func attack(canvas: CanvasItem, feet: Vector2, facing: int, theme: int, move: int,
		age: int, reach: float, reduced_flash: bool) -> void:
	var timing: Array = FIGHT.MOVES[move]
	var ultimate := move == 4
	var start: int = maxi(0,timing[0]-4)
	var duration: int = timing[1]+18
	if age < start or age >= start+duration:
		return
	var frame := mini(7,(age-start)*8/duration)
	var row := theme*2+int(ultimate)
	var source := Rect2(Vector2(frame,row)*FRAME_SIZE,FRAME_SIZE)
	var effect_width := clampf(reach*1.04,56,150)
	var height := 84.0 if ultimate else 72.0
	var strength := .77 if reduced_flash else 1.0
	canvas.draw_set_transform(feet.round(),0,Vector2(facing,1))
	canvas.draw_texture_rect_region(ATLAS,Rect2(8,-height+8,effect_width,height),
		source,Color(1,1,1,strength))
	canvas.draw_set_transform(Vector2.ZERO)

static func guard(canvas: CanvasItem, feet: Vector2, color: Color, icy: bool, remaining: int) -> void:
	var center := feet.round()-Vector2(0,34)
	var opacity := clampf(remaining/14.0,0,.69)
	var vertices := PackedVector2Array()
	var radius := 37.0 if icy else 33.0
	for i in 7:
		var angle := -PI/2+i*TAU/6
		vertices.append((center+Vector2.from_angle(angle)*radius).round())
	canvas.draw_colored_polygon(vertices.slice(0,6),Color(color,opacity*.15))
	canvas.draw_polyline(vertices,Color(color,opacity),2)
	for i in 6:
		var point := vertices[i]
		if icy:
			canvas.draw_line(point,point.lerp(center,.22).round(),Color(color.lightened(.4),opacity),2)
		else:
			canvas.draw_rect(Rect2(point-Vector2(2,2),Vector2(5,5)),Color(color.darkened(.25),opacity))
