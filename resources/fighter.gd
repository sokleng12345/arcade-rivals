extends Resource

@export var title: String
@export var style: String
@export var speed: float
@export var power: float
@export var armor: float
@export var moves: PackedStringArray
@export var color: Color
@export var sprite: Texture2D

@export var portrait: Texture2D
@export var descriptions: PackedStringArray
@export var special_reach: int = 87
@export var special_lunge: float
@export var special_stun: int
@export var secondary_reach: int = 62
@export var secondary_lift: float
@export var secondary_guard: int
@export_enum("Flame","Thunder","Earth","Frost") var element: int
